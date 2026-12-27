class_name VoiceManager
extends Node

## Quản lý Giọng nói 100% offline cho Lumia Desktop Pet:
## - 🎤 Nghe giọng cậu (STT): Ghi âm trực tiếp qua Mic Godot 4 (bus tắt tiếng chống vọng)
##   -> chuyển 16kHz mono bằng ffmpeg -> nhận diện tiếng Việt bằng whisper.cpp (ggml-small-q5_1).
## - 🔊 Lumia nói ra tiếng (TTS): Tổng hợp giọng nữ tiếng Việt tự nhiên bằng Piper TTS
##   (vi_VN-vais1000-medium.onnx) -> phát trực tiếp qua AudioStreamWAV.

signal recording_started()
signal recording_stopped()
signal transcribing_started()
signal transcription_ready(text: String)
signal voice_error(message: String)
signal tts_started()
signal tts_finished()

const RECORD_BUS_NAME := "LumiaMicRecord"
const TTS_BUS_NAME := "LumiaTTS"
const MAX_RECORD_SEC := 20.0
const RAW_MIC_WAV := "user://tmp_mic_raw.wav"
const NORM_MIC_WAV := "user://tmp_mic_16k.wav"
const TTS_IN_TXT := "user://tmp_tts_in.txt"
const TTS_OUT_WAV := "user://tmp_tts_out.wav"

var tts_enabled: bool = true
var tts_pitch_scale: float = 1.06

var _is_headless: bool = false
var _is_recording: bool = false
var _is_transcribing: bool = false
var _is_synthesizing_tts: bool = false

var _mic_player: AudioStreamPlayer
var _tts_player: AudioStreamPlayer
var _record_effect: AudioEffectRecord
var _max_record_timer: Timer

var _stt_thread: Thread
var _tts_thread: Thread

var _whisper_exe: String = ""
var _whisper_model: String = ""
var _piper_exe: String = ""
var _piper_espeak_data: String = ""
var _piper_model: String = ""


static func _resolve_tool_path(rel_subpath: String) -> String:
	var external := OS.get_executable_path().get_base_dir().path_join(rel_subpath)
	if FileAccess.file_exists(external) or DirAccess.dir_exists_absolute(external):
		return external
	return ProjectSettings.globalize_path("res://" + rel_subpath)


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	_whisper_exe = _resolve_tool_path("tools/whisper/Release/whisper-cli.exe")
	_whisper_model = _resolve_tool_path("tools/whisper/ggml-small-q5_1.bin")
	_piper_exe = _resolve_tool_path("tools/piper/piper/piper.exe")
	_piper_espeak_data = _resolve_tool_path("tools/piper/piper/espeak-ng-data")
	if not FileAccess.file_exists(_piper_exe):
		_piper_exe = _resolve_tool_path("tools/piper/piper.exe")
		_piper_espeak_data = _resolve_tool_path("tools/piper/espeak-ng-data")
	# Ưu tiên giọng riêng đã fine-tune cho Lumia (vi_VN-lumia-medium.onnx), nếu chưa có thì dùng giọng nền vais1000
	var custom_voice := _resolve_tool_path("tools/piper/vi_VN-lumia-medium.onnx")
	if FileAccess.file_exists(custom_voice):
		_piper_model = custom_voice
	else:
		_piper_model = _resolve_tool_path("tools/piper/vi_VN-vais1000-medium.onnx")

	_max_record_timer = Timer.new()
	_max_record_timer.one_shot = true
	_max_record_timer.wait_time = MAX_RECORD_SEC
	_max_record_timer.timeout.connect(func():
		if _is_recording:
			stop_recording_and_transcribe()
	)
	add_child(_max_record_timer)

	_tts_player = AudioStreamPlayer.new()
	_tts_player.name = "LumiaTTSPlayer"
	_tts_player.finished.connect(func(): tts_finished.emit())
	add_child(_tts_player)

	if not _is_headless:
		_setup_tts_bus()
		_setup_mic_bus()


func _exit_tree() -> void:
	if _stt_thread != null and _stt_thread.is_started():
		_stt_thread.wait_to_finish()
	if _tts_thread != null and _tts_thread.is_started():
		_tts_thread.wait_to_finish()


func _setup_tts_bus() -> void:
	var bus_idx := AudioServer.get_bus_index(TTS_BUS_NAME)
	if bus_idx == -1:
		AudioServer.add_bus()
		bus_idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(bus_idx, TTS_BUS_NAME)
		AudioServer.set_bus_send(bus_idx, "Master")
	if _tts_player != null:
		_tts_player.bus = TTS_BUS_NAME


func is_speaking() -> bool:
	return _tts_player != null and _tts_player.playing


## Trả về biên độ giọng nói Piper TTS theo thời gian thực (0.0..1.0) để nhép miệng BlendShape 3D
func get_tts_amplitude() -> float:
	if _is_headless or not is_speaking():
		return 0.0
	var bus_idx := AudioServer.get_bus_index(TTS_BUS_NAME)
	if bus_idx == -1:
		bus_idx = 0
	var peak_db := maxf(
		AudioServer.get_bus_peak_volume_left_db(bus_idx, 0),
		AudioServer.get_bus_peak_volume_right_db(bus_idx, 0)
	)
	if peak_db <= -52.0:
		return 0.0
	return clampf(inverse_lerp(-42.0, -6.0, peak_db), 0.0, 1.0)


func _setup_mic_bus() -> void:
	var bus_idx := AudioServer.get_bus_index(RECORD_BUS_NAME)
	if bus_idx == -1:
		AudioServer.add_bus()
		bus_idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(bus_idx, RECORD_BUS_NAME)
	# Tắt tiếng bus ghi âm để người dùng không bị vọng tiếng mic ra loa
	AudioServer.set_bus_mute(bus_idx, true)

	_record_effect = null
	for i in range(AudioServer.get_bus_effect_count(bus_idx)):
		var eff := AudioServer.get_bus_effect(bus_idx, i)
		if eff is AudioEffectRecord:
			_record_effect = eff as AudioEffectRecord
			break
	if _record_effect == null:
		_record_effect = AudioEffectRecord.new()
		AudioServer.add_bus_effect(bus_idx, _record_effect)

	_mic_player = AudioStreamPlayer.new()
	_mic_player.name = "LumiaMicInput"
	_mic_player.stream = AudioStreamMicrophone.new()
	_mic_player.bus = RECORD_BUS_NAME
	add_child(_mic_player)


func is_recording() -> bool:
	return _is_recording


func is_transcribing() -> bool:
	return _is_transcribing


func has_stt_ready() -> bool:
	return FileAccess.file_exists(_whisper_exe) and FileAccess.file_exists(_whisper_model)


func has_tts_ready() -> bool:
	return FileAccess.file_exists(_piper_exe) and FileAccess.file_exists(_piper_model)


func toggle_recording() -> void:
	if _is_recording:
		stop_recording_and_transcribe()
	else:
		start_recording()


func start_recording() -> void:
	if _is_recording or _is_transcribing:
		return
	if _is_headless:
		voice_error.emit("Không thể ghi âm ở chế độ headless.")
		return
	if not has_stt_ready():
		voice_error.emit("Thiếu Whisper offline (tools/whisper/Release/whisper-cli.exe hoặc ggml-small-q5_1.bin).")
		return
	if _record_effect == null or _mic_player == null:
		_setup_mic_bus()
	if _record_effect == null:
		voice_error.emit("Không khởi tạo được micro trên hệ thống.")
		return

	# Ngắt giọng nói Lumia nếu đang nói dở để không lọt vào mic
	stop_speaking()

	if not _mic_player.playing:
		_mic_player.play()
	_record_effect.set_recording_active(true)
	_is_recording = true
	_max_record_timer.start()
	recording_started.emit()


func stop_recording_and_transcribe() -> void:
	if not _is_recording:
		return
	_is_recording = false
	_max_record_timer.stop()
	recording_stopped.emit()

	var recording: AudioStreamWAV = null
	if _record_effect != null:
		recording = _record_effect.get_recording()
		_record_effect.set_recording_active(false)
	if _mic_player != null and _mic_player.playing:
		_mic_player.stop()

	if recording == null or recording.data.is_empty():
		voice_error.emit("Không thu được âm thanh từ micro. Cậu thử nói rõ hơn chút nhé!")
		return

	var save_err := recording.save_to_wav(RAW_MIC_WAV)
	if save_err != OK:
		voice_error.emit("Không lưu được file ghi âm tạm (mã %d)." % save_err)
		return

	if _stt_thread != null and _stt_thread.is_started():
		_stt_thread.wait_to_finish()

	_is_transcribing = true
	transcribing_started.emit()
	var abs_raw := ProjectSettings.globalize_path(RAW_MIC_WAV)
	var abs_norm := ProjectSettings.globalize_path(NORM_MIC_WAV)
	_stt_thread = Thread.new()
	_stt_thread.start(_stt_worker.bind(abs_raw, abs_norm))


func _stt_worker(abs_raw: String, abs_norm: String) -> void:
	# Bước 1: Chuẩn hóa về 16kHz mono 16-bit PCM bằng ffmpeg (chuẩn bắt buộc của whisper.cpp)
	var ff_out: Array = []
	var ff_code := OS.execute(
		"ffmpeg",
		PackedStringArray(["-y", "-loglevel", "error", "-i", abs_raw, "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", abs_norm]),
		ff_out,
		true
	)
	var wav_for_whisper := abs_norm if (ff_code == 0 and FileAccess.file_exists(abs_norm)) else abs_raw

	# Bước 2: Nhận diện tiếng Việt offline bằng whisper-cli.exe (kèm prompt gợi ý từ khóa Lumia)
	var w_out: Array = []
	var w_code := OS.execute(
		_whisper_exe,
		PackedStringArray([
			"-m", _whisper_model,
			"-f", wav_for_whisper,
			"-l", "vi",
			"--prompt", "Lumia, tớ, cậu, Windows, Godot, VS Code",
			"-nt", "-np", "-t", "4",
		]),
		w_out,
		false
	)
	var raw_text := ""
	if w_code == 0 and not w_out.is_empty():
		raw_text = String(w_out[0])
	var clean := clean_transcript(raw_text)
	call_deferred("_on_stt_finished", w_code == 0, clean)


func _on_stt_finished(ok: bool, transcript: String) -> void:
	_is_transcribing = false
	if _stt_thread != null and _stt_thread.is_started():
		_stt_thread.wait_to_finish()
	if not ok:
		voice_error.emit("Whisper nhận diện giọng nói gặp lỗi, cậu thử lại nhé.")
		return
	if transcript == "":
		voice_error.emit("Tớ chưa nghe rõ cậu nói gì, cậu bấm 🎤 thử lại nhé!")
		return
	transcription_ready.emit(transcript)


## Phát giọng nói tiếng Việt offline cho lời thoại của Lumia bằng Piper TTS
func speak_async(text: String) -> void:
	if not tts_enabled or _is_headless or _is_recording:
		return
	if not has_tts_ready():
		return
	var clean := clean_tts_text(text)
	if clean == "":
		return
	if _is_synthesizing_tts:
		return

	if _tts_thread != null and _tts_thread.is_started():
		_tts_thread.wait_to_finish()

	var f := FileAccess.open(TTS_IN_TXT, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(clean)
	f.close()

	_is_synthesizing_tts = true
	var abs_txt := ProjectSettings.globalize_path(TTS_IN_TXT)
	var abs_wav := ProjectSettings.globalize_path(TTS_OUT_WAV)
	_tts_thread = Thread.new()
	_tts_thread.start(_tts_worker.bind(abs_txt, abs_wav))


func stop_speaking() -> void:
	if _tts_player != null and _tts_player.playing:
		_tts_player.stop()


func _tts_worker(abs_txt: String, abs_wav: String) -> void:
	var out: Array = []
	var espeak_arg := ""
	if DirAccess.dir_exists_absolute(_piper_espeak_data):
		espeak_arg = " --espeak_data \"%s\"" % _piper_espeak_data
	# Pipe UTF-8 trực tiếp qua cmd (chcp 65001) tới piper.exe (~0.9s tổng, giữ trọn dấu tiếng Việt)
	var cmd_line := "chcp 65001 >nul && type \"%s\" | \"%s\" --model \"%s\"%s --output_file \"%s\"" % [
		abs_txt, _piper_exe, _piper_model, espeak_arg, abs_wav
	]
	var code := OS.execute("cmd.exe", PackedStringArray(["/c", cmd_line]), out, true)
	var ok := (code == 0 and FileAccess.file_exists(abs_wav) and FileAccess.get_file_as_bytes(abs_wav).size() > 128)
	call_deferred("_on_tts_finished", ok, abs_wav)


func _on_tts_finished(ok: bool, abs_wav: String) -> void:
	_is_synthesizing_tts = false
	if _tts_thread != null and _tts_thread.is_started():
		_tts_thread.wait_to_finish()
	if not ok or not tts_enabled or _is_recording:
		return
	var stream := AudioStreamWAV.load_from_file(abs_wav)
	if stream != null and _tts_player != null:
		_tts_player.stream = stream
		_tts_player.pitch_scale = tts_pitch_scale
		_tts_player.play()
		tts_started.emit()


## Làm sạch kết quả Whisper (bỏ [BLANK_AUDIO], ghi chú tiếng động ngoặc vuông/ngoặc đơn)
static func clean_transcript(raw: String) -> String:
	var s := raw.strip_edges()
	var br_re := RegEx.new()
	if br_re.compile("\\[[^\\]]*\\]|\\([^\\)]*\\)") == OK:
		s = br_re.sub(s, " ", true)
	var ws_re := RegEx.new()
	if ws_re.compile("\\s+") == OK:
		s = ws_re.sub(s, " ", true)
	s = s.strip_edges()
	# Loại bỏ dấu chấm/phẩy thừa nếu whisper chỉ ra dấu câu khi im lặng
	if s in [".", ",", "...", "?", "!", "-"]:
		return ""
	return s


## Làm sạch câu thoại trước khi đưa vào Piper TTS (bỏ *hành động*, ký tự ~, khoảng trắng thừa)
static func clean_tts_text(raw: String) -> String:
	var s := raw.strip_edges()
	var star_re := RegEx.new()
	if star_re.compile("\\*[^*]+\\*") == OK:
		s = star_re.sub(s, " ", true)
	s = s.replace("~", "")
	var ws_re := RegEx.new()
	if ws_re.compile("\\s+") == OK:
		s = ws_re.sub(s, " ", true)
	return s.strip_edges()
