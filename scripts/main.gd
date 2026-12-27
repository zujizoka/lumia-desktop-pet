class_name LumiaMain
extends Node2D

## Scene chính điều phối Lumia Desktop Pet:
## - Cửa sổ không viền, trong suốt per-pixel, luôn nổi trên cùng, không che taskbar.
## - Click xuyên chuột (mouse passthrough) chính xác ngoài nhân vật / bong bóng / khung chat.
## - Kết nối Autonomous AI Brain (Qwen3.5-9B), tương tác chuột tự nhiên & ký ức bền vững.

const HEADPAT_LINES: PackedStringArray = [
	"Hì hì, xoa đầu tớ thích lắm đó~",
	"Ưm~ dễ chịu quá đi!",
	"Cậu rảnh tay rồi à? Tớ ở đây nè~",
	"Đừng xoa rối tóc tớ nhé~",
	"Cảm ơn cậu, tớ vui lắm luôn!",
]

var outfit_manager: OutfitManager
var memory_manager: MemoryManager
var ai_client: AIClient
var window_monitor: WindowMonitor
var desktop_world: DesktopWorldMonitor
var vision_manager: VisionManager
var voice_manager: VoiceManager
var pet: PetBehavior
var speech_bubble: SpeechBubble
var chat_panel: ChatPanel
var floating_chat_bar: FloatingChatBar
var resize_overlay: ResizeOverlay

var _autonomous_timer: Timer
var _screen_check_timer: Timer
var _usable_size: Vector2 = Vector2(1920, 1032)
var _usable_origin: Vector2 = Vector2.ZERO

var _is_headless: bool = false
var _window_hwnd: int = 0
var _cleared_gdi_region: bool = false
var _pointer_down: bool = false
var _is_dragging: bool = false
var _is_bar_dragging: bool = false
var _is_resize_dragging: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _last_interaction_unix: float = 0.0
var _last_passthrough_poly: PackedVector2Array = PackedVector2Array()
var _rgn_cached_pet_rect: Rect2 = Rect2()
var _turns_since_memory_extract: int = 0
var _pending_personal_memory_hint: bool = false
var _pending_explicit_pin_hint: bool = false


func _ready() -> void:
	randomize()
	_is_headless = (DisplayServer.get_name() == "headless")
	_last_interaction_unix = Time.get_unix_time_from_system()

	_setup_overlay_window()
	_bind_nodes()
	_init_systems()
	_connect_signals()
	_spawn_greeting()
	_schedule_next_autonomous()
	_update_mouse_passthrough(true)


func _setup_overlay_window() -> void:
	if _is_headless:
		_usable_size = Vector2(1920, 1032)
		return

	get_viewport().transparent_bg = true
	var screen_idx := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen_idx)
	_usable_origin = Vector2(usable.position)
	_usable_size = Vector2(usable.size)

	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, false)
	DisplayServer.window_set_position(usable.position)
	DisplayServer.window_set_size(usable.size)
	_window_hwnd = DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE)
	_apply_window_icon()


## Nạp trực tiếp res://icon.png (256x256 RGBA8) đặt làm icon cửa sổ & thanh taskbar Windows 11
func _apply_window_icon() -> void:
	if _is_headless:
		return
	var tex := ResourceLoader.load("res://icon.png") as Texture2D
	if tex == null:
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		return
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	if img.get_width() > 256 or img.get_height() > 256:
		img.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	DisplayServer.set_icon(img)


func _bind_nodes() -> void:
	outfit_manager = $OutfitManager as OutfitManager
	memory_manager = $MemoryManager as MemoryManager
	ai_client = $AIClient as AIClient
	window_monitor = get_node_or_null("WindowMonitor") as WindowMonitor
	desktop_world = get_node_or_null("DesktopWorldMonitor") as DesktopWorldMonitor
	vision_manager = get_node_or_null("VisionManager") as VisionManager
	voice_manager = get_node_or_null("VoiceManager") as VoiceManager
	pet = $PetBehavior as PetBehavior
	speech_bubble = $UILayer/SpeechBubble as SpeechBubble
	chat_panel = $UILayer/ChatPanel as ChatPanel
	floating_chat_bar = $UILayer/FloatingChatBar as FloatingChatBar
	resize_overlay = get_node_or_null("UILayer/ResizeOverlay") as ResizeOverlay


func _init_systems() -> void:
	var outfits := outfit_manager.refresh_outfits()
	memory_manager.load_or_init(outfits)

	var saved_outfit := memory_manager.get_current_outfit()
	if not outfit_manager.set_outfit(saved_outfit) and outfits.size() > 0:
		outfit_manager.set_outfit(outfits[0])
		memory_manager.set_current_outfit(outfit_manager.current_outfit)

	ai_client.memory_manager = memory_manager
	ai_client.outfit_manager = outfit_manager
	if window_monitor != null:
		window_monitor.set_enabled(memory_manager.is_window_awareness_enabled())
	if desktop_world != null:
		desktop_world.set_screen_bounds(_usable_origin, _usable_size)
		desktop_world.set_enabled(true)
	if voice_manager != null:
		voice_manager.tts_enabled = memory_manager.is_tts_enabled()

	var saved_mode := memory_manager.get_render_mode()
	pet.desktop_world = desktop_world
	pet.configure_desktop_interactions(
		memory_manager.is_window_climb_enabled(),
		memory_manager.is_cursor_hug_enabled(),
		memory_manager.is_cursor_playful_tug_enabled(),
		memory_manager.is_desktop_icons_enabled(),
		memory_manager.is_do_not_disturb()
	)
	pet.setup(outfit_manager, _usable_size)
	pet.set_render_mode(saved_mode)
	pet.set_pet_scale(memory_manager.get_pet_scale())
	pet.position = Vector2(_usable_size.x * 0.80, _usable_size.y)
	if resize_overlay != null:
		resize_overlay.setup(pet, _usable_size)
	chat_panel.setup(outfit_manager)
	chat_panel.set_render_mode_ui(pet.get_render_mode())
	floating_chat_bar.setup_wardrobe(outfit_manager)
	floating_chat_bar.setup(_usable_size, memory_manager.config, memory_manager.get_recent_display_messages(10))
	floating_chat_bar.set_render_mode_ui(pet.get_render_mode())
	ai_client.notify_outfit_changed(outfit_manager.current_outfit, false)

	_autonomous_timer = Timer.new()
	_autonomous_timer.one_shot = true
	_autonomous_timer.timeout.connect(_on_autonomous_timeout)
	add_child(_autonomous_timer)

	_screen_check_timer = Timer.new()
	_screen_check_timer.wait_time = 2.5
	_screen_check_timer.autostart = true
	_screen_check_timer.timeout.connect(_on_check_usable_area)
	add_child(_screen_check_timer)


func _connect_signals() -> void:
	pet.outfit_changed_by_ai.connect(func(new_outfit: String):
		memory_manager.set_current_outfit(new_outfit)
		ai_client.notify_outfit_changed(new_outfit, false)
	)
	pet.desktop_comment_requested.connect(func(msg: String, dur: float):
		if not ai_client.is_waiting_for_user() and msg.strip_edges() != "":
			speech_bubble.show_message(msg, dur)
			speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
			_update_mouse_passthrough(true)
	)
	# Hỗ trợ kéo-thả trực tiếp file / ảnh / thư mục từ Windows vào Lumia!
	if not _is_headless and get_window() != null:
		if not get_window().files_dropped.is_connected(_on_files_dropped):
			get_window().files_dropped.connect(_on_files_dropped)
	ai_client.request_started.connect(_on_ai_request_started)
	ai_client.response_received.connect(_on_ai_response_received)
	ai_client.request_failed.connect(_on_ai_request_failed)
	ai_client.memory_facts_extracted.connect(_on_memory_facts_extracted)
	ai_client.connection_tested.connect(func(ok: bool, models: PackedStringArray, msg: String):
		floating_chat_bar.show_connection_test_result(ok, models, msg)
	)

	chat_panel.message_submitted.connect(_on_user_message_submitted)
	chat_panel.outfit_selected.connect(_on_manual_outfit_selected)
	chat_panel.wardrobe_refresh_requested.connect(_on_wardrobe_refresh)
	chat_panel.render_mode_toggled.connect(_on_render_mode_toggled)
	chat_panel.resize_requested.connect(_on_resize_requested)
	chat_panel.quit_requested.connect(_on_quit_requested)
	chat_panel.panel_toggled.connect(func(_open: bool):
		_update_mouse_passthrough(true)
	)

	# Kết nối tín hiệu tách biệt UI <-> AI từ Thanh Chat nổi độc lập
	floating_chat_bar.message_submitted.connect(_on_user_message_submitted)
	floating_chat_bar.settings_updated.connect(_on_settings_updated)
	floating_chat_bar.outfit_selected.connect(_on_manual_outfit_selected)
	floating_chat_bar.wardrobe_refresh_requested.connect(_on_wardrobe_refresh)
	floating_chat_bar.clear_history_requested.connect(_on_clear_temp_history)
	floating_chat_bar.test_connection_requested.connect(func(api_url: String):
		ai_client.test_connection(api_url)
	)
	floating_chat_bar.rect_changed.connect(func():
		_update_mouse_passthrough(true)
	)
	floating_chat_bar.drag_state_changed.connect(func(dragging: bool):
		_is_bar_dragging = dragging
		_update_mouse_passthrough(true)
	)
	floating_chat_bar.capture_screen_requested.connect(_on_capture_screen_requested)
	floating_chat_bar.pick_image_requested.connect(_on_pick_image_requested)
	floating_chat_bar.clear_attachment_requested.connect(func():
		if vision_manager != null:
			vision_manager.clear_pending_image()
	)
	floating_chat_bar.mic_toggle_requested.connect(_on_mic_toggle_requested)
	floating_chat_bar.render_mode_toggled.connect(_on_render_mode_toggled)
	floating_chat_bar.resize_requested.connect(_on_resize_requested)
	floating_chat_bar.tts_toggled.connect(func(enabled: bool):
		memory_manager.apply_settings({ "tts_enabled": enabled })
		if voice_manager != null:
			voice_manager.tts_enabled = enabled
			if not enabled:
				voice_manager.stop_speaking()
	)

	if resize_overlay != null:
		resize_overlay.resize_confirmed.connect(_on_resize_confirmed)
		resize_overlay.resize_cancelled.connect(_on_resize_cancelled)
		resize_overlay.drag_state_changed.connect(func(dragging: bool):
			_is_resize_dragging = dragging
			_update_mouse_passthrough(true)
		)
		resize_overlay.rect_changed.connect(func():
			_update_mouse_passthrough(true)
		)

	if vision_manager != null:
		vision_manager.capture_started.connect(func():
			pet.start_listening()
			speech_bubble.show_message("Để tớ liếc xem màn hình của cậu một chút nhé...", 4.0)
			speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
		)
		vision_manager.image_ready.connect(func(_b64: String, label: String, _sz: Vector2i):
			pet.stop_listening()
			if floating_chat_bar != null:
				floating_chat_bar.set_attached_image(label)
			speech_bubble.show_message("Tớ nhận ảnh rồi nè! Cậu gõ câu hỏi hoặc bấm Gửi luôn nhé.", 5.5)
			speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
			_update_mouse_passthrough(true)
		)
		vision_manager.capture_failed.connect(func(reason: String):
			pet.stop_listening()
			speech_bubble.show_message(reason, 7.0)
			speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
		)

	if voice_manager != null:
		voice_manager.recording_started.connect(func():
			_last_interaction_unix = Time.get_unix_time_from_system()
			pet.start_listening()
			if floating_chat_bar != null:
				floating_chat_bar.set_mic_state("recording")
			speech_bubble.show_message("Tớ đang lắng nghe cậu nói nè... (bấm ⏹ khi nói xong)", 20.0)
			speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
		)
		voice_manager.recording_stopped.connect(func():
			pet.stop_listening()
			if floating_chat_bar != null:
				floating_chat_bar.set_mic_state("idle")
		)
		voice_manager.transcribing_started.connect(func():
			if floating_chat_bar != null:
				floating_chat_bar.set_mic_state("transcribing")
			speech_bubble.show_thinking()
			speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
		)
		voice_manager.transcription_ready.connect(func(transcript: String):
			if floating_chat_bar != null:
				floating_chat_bar.set_mic_state("idle")
			_on_user_message_submitted(transcript)
		)
		voice_manager.voice_error.connect(func(msg: String):
			if floating_chat_bar != null:
				floating_chat_bar.set_mic_state("idle")
			speech_bubble.show_message(msg, 7.0)
			speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
		)


func _spawn_greeting() -> void:
	var period := _get_time_period_label()
	pet.apply_ai_decision("wave", "happy", "none")
	speech_bubble.show_message("Chào buổi %s! Lumia tới rồi đây~ Chuột phải vào tớ để trò chuyện nhé!" % period, 8.0)


func _process(_delta: float) -> void:
	# Giữ bong bóng thoại bám theo Lumia khi đi dạo hoặc kéo thả
	if speech_bubble.visible:
		speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
	# Truyền biên độ âm thanh thực từ Piper TTS sang BlendShape lip-sync 3D
	if voice_manager != null and pet != null:
		pet.set_tts_lip_amplitude(voice_manager.get_tts_amplitude())
	# Cập nhật vùng hiển thị/xuyên chuột cuối frame (sau khi PetBehavior đã dịch chuyển vị trí mới nhất)
	call_deferred("_update_mouse_passthrough", false)


func _input(event: InputEvent) -> void:
	# Khi đang mở khung kéo thu phóng Lumia, nhường toàn bộ thao tác chuột/phím cho ResizeOverlay
	if resize_overlay != null and resize_overlay.is_active():
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and chat_panel.visible:
			chat_panel.close_panel()
			return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var mpos := mb.position

		# Click chuột trái
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				# Nếu click vào Thanh Chat nổi hoặc khung chat chuột phải thì để UI xử lý
				if floating_chat_bar != null and floating_chat_bar.get_interactive_rect().has_point(mpos):
					return
				if chat_panel.visible and chat_panel.get_interactive_rect().has_point(mpos):
					return
				# Click vào bong bóng thoại để đóng sớm
				if speech_bubble.visible and speech_bubble.get_interactive_rect().has_point(mpos) and not pet.get_hit_rect().has_point(mpos):
					speech_bubble.hide_immediately()
					return
				# Bắt đầu theo dõi click/kéo trên nhân vật Lumia
				if pet.get_hit_rect().has_point(mpos):
					_pointer_down = true
					_is_dragging = false
					_press_pos = mpos
			else:
				if _pointer_down:
					_pointer_down = false
					if _is_dragging:
						_is_dragging = false
						pet.end_drag()
						_update_mouse_passthrough(true)
					else:
						# Click nhẹ nhanh = xoa đầu!
						_handle_headpat()
				elif _is_dragging:
					_is_dragging = false
					pet.end_drag()
					_update_mouse_passthrough(true)

		# Click chuột phải vào Lumia -> mở/đóng khung Tủ đồ & Thoát app
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if floating_chat_bar != null and floating_chat_bar.get_interactive_rect().has_point(mpos):
				return
			if pet.get_hit_rect().has_point(mpos):
				_last_interaction_unix = Time.get_unix_time_from_system()
				if chat_panel.visible:
					chat_panel.close_panel()
				else:
					chat_panel.open_near(pet.position, _usable_size)
					_update_mouse_passthrough(true)

	elif event is InputEventMouseMotion and _pointer_down:
		var mm := event as InputEventMouseMotion
		if not _is_dragging and mm.position.distance_to(_press_pos) > 8.0:
			_is_dragging = true
			_last_interaction_unix = Time.get_unix_time_from_system()
			if chat_panel.visible:
				chat_panel.close_panel()
			pet.start_drag(mm.position)
			# Trong lúc kéo thả, tạm nhận chuột toàn cửa sổ để kéo nhanh không bị rơi nhân vật
			_update_mouse_passthrough(true)
		elif _is_dragging:
			pet.update_drag(mm.position)


func _handle_headpat() -> void:
	_last_interaction_unix = Time.get_unix_time_from_system()
	var is_shy := pet.trigger_headpat()
	var line: String
	if is_shy:
		line = "Áaa cậu xoa đầu tớ nhiều quá, tớ ngại đỏ mặt rồi nè~"
	else:
		line = HEADPAT_LINES[randi() % HEADPAT_LINES.size()]
	speech_bubble.show_message(line, 5.5)
	_schedule_next_autonomous()


func _on_user_message_submitted(user_text: String) -> void:
	_last_interaction_unix = Time.get_unix_time_from_system()
	var img_b64 := ""
	var img_label := ""
	if vision_manager != null and vision_manager.has_pending_image():
		var pending := vision_manager.take_pending_image()
		img_b64 = String(pending.get("base64", ""))
		img_label = String(pending.get("label", "Ảnh"))
		if floating_chat_bar != null:
			floating_chat_bar.set_attached_image("")

	var clean_prompt := user_text.strip_edges()
	if clean_prompt == "" and img_b64 != "":
		clean_prompt = "Cậu nhìn ảnh này xem có gì thú vị hoặc cần chú ý không?"
	if clean_prompt == "":
		return

	var stored_user := ("[📷 %s] %s" % [img_label, clean_prompt]) if img_b64 != "" else clean_prompt
	memory_manager.add_chat_message("user", stored_user)
	if MemoryManager.has_personal_memory_trigger(clean_prompt):
		_pending_personal_memory_hint = true
	if MemoryManager.has_explicit_pin_request(clean_prompt):
		_pending_explicit_pin_hint = true
	if floating_chat_bar != null:
		floating_chat_bar.append_history_message("user", stored_user)
	_schedule_next_autonomous()
	ai_client.send_user_message(clean_prompt, _build_runtime_context(), img_b64)


func _on_capture_screen_requested() -> void:
	_last_interaction_unix = Time.get_unix_time_from_system()
	if vision_manager != null:
		vision_manager.capture_screen_async()


func _on_pick_image_requested() -> void:
	_last_interaction_unix = Time.get_unix_time_from_system()
	if vision_manager == null or _is_headless:
		return
	var filters := PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp,*.bmp ; Hình ảnh (PNG/JPG/WebP/BMP)"])
	DisplayServer.file_dialog_show(
		"Chọn ảnh gửi cho Lumia xem",
		OS.get_system_dir(OS.SYSTEM_DIR_PICTURES),
		"",
		false,
		DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
		filters,
		func(status: bool, selected_paths: PackedStringArray, _filter_idx: int):
			if status and not selected_paths.is_empty():
				vision_manager.load_image_file(selected_paths[0])
	)


func _on_mic_toggle_requested() -> void:
	_last_interaction_unix = Time.get_unix_time_from_system()
	if voice_manager != null:
		voice_manager.toggle_recording()


func _on_settings_updated(config_dict: Dictionary) -> void:
	memory_manager.apply_settings(config_dict)
	if window_monitor != null:
		window_monitor.set_enabled(memory_manager.is_window_awareness_enabled())
	pet.configure_desktop_interactions(
		memory_manager.is_window_climb_enabled(),
		memory_manager.is_cursor_hug_enabled(),
		memory_manager.is_cursor_playful_tug_enabled(),
		memory_manager.is_desktop_icons_enabled(),
		memory_manager.is_do_not_disturb()
	)
	if voice_manager != null:
		voice_manager.tts_enabled = memory_manager.is_tts_enabled()
		if not voice_manager.tts_enabled:
			voice_manager.stop_speaking()
	pet.set_render_mode(memory_manager.get_render_mode())
	var active_mode := pet.get_render_mode()
	if chat_panel != null:
		chat_panel.set_render_mode_ui(active_mode)
	if floating_chat_bar != null:
		floating_chat_bar.load_config_into_ui(memory_manager.config)
		floating_chat_bar.set_render_mode_ui(active_mode)
	if speech_bubble.visible:
		speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
	_update_mouse_passthrough(true)
	# Áp dụng ngay lập tức chế độ bật/tắt & chu kỳ AI tự hành động không cần khởi động lại
	if memory_manager.is_autonomous_enabled():
		_schedule_next_autonomous()
	elif _autonomous_timer != null:
		_autonomous_timer.stop()


## Chuyển đổi tức thì giữa Lumia 3D và Lumia 2D ảnh tĩnh (lưu vào character_config.json)
func _on_render_mode_toggled(mode: String) -> void:
	_last_interaction_unix = Time.get_unix_time_from_system()
	var target := "2d" if mode.strip_edges().to_lower() == "2d" else "3d"
	memory_manager.apply_settings({ "render_mode": target })
	pet.set_render_mode(target)
	var actual := pet.get_render_mode()
	if floating_chat_bar != null:
		floating_chat_bar.set_render_mode_ui(actual)
	if chat_panel != null:
		chat_panel.set_render_mode_ui(actual)
	speech_bubble.show_message(
		"Đã chuyển sang chế độ 2D ảnh tĩnh gọn nhẹ nè~" if actual == "2d" else "Đã chuyển sang chế độ 3D sống động rồi nè~",
		3.5
	)
	speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
	_update_mouse_passthrough(true)


func _on_clear_temp_history() -> void:
	memory_manager.clear_temp_history()
	if floating_chat_bar != null:
		floating_chat_bar.clear_history_display()
	speech_bubble.show_message("Tớ vừa làm mới cuộc trò chuyện rồi nè, bắt đầu chủ đề mới nhé~", 5.5)


## Xử lý khi người dùng chọn trang phục từ nút Tủ đồ (👗) trên Thanh Chat nổi hoặc menu chuột phải
func _on_manual_outfit_selected(outfit_name: String) -> void:
	_last_interaction_unix = Time.get_unix_time_from_system()
	var resolved := outfit_manager.resolve_outfit_name(outfit_name)
	if resolved == "":
		return
	var changed := (resolved != outfit_manager.current_outfit)
	if outfit_manager.set_outfit(resolved):
		memory_manager.set_current_outfit(outfit_manager.current_outfit)
		# Cập nhật ngay ngữ cảnh trang phục mới cho AIClient để Qwen3.5-9B biết Lumia vừa thay đồ
		ai_client.notify_outfit_changed(outfit_manager.current_outfit, true)
		pet.apply_ai_decision("none", "happy", "none")
		var reaction := OutfitManager.get_outfit_reaction_line(outfit_manager.current_outfit)
		if not changed:
			reaction = "Tớ đang mặc sẵn bộ %s rồi nè~" % OutfitManager.get_outfit_display_name(outfit_manager.current_outfit)
		speech_bubble.show_message(reaction, 6.5)
		_update_mouse_passthrough(true)


func _on_wardrobe_refresh() -> void:
	var outfits := outfit_manager.refresh_outfits()
	memory_manager.sync_available_outfits(outfits)
	speech_bubble.show_message("Tớ vừa kiểm tra lại tủ đồ: đang có %d bộ nhé!" % outfits.size(), 5.0)


func _on_quit_requested() -> void:
	memory_manager.save_memory()
	get_tree().quit()


func _on_ai_request_started(is_autonomous: bool) -> void:
	if not is_autonomous:
		chat_panel.set_busy(true)
		if floating_chat_bar != null:
			floating_chat_bar.set_busy(true)
		pet.start_thinking()
		speech_bubble.show_thinking()
		speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
		_update_mouse_passthrough(true)


func _on_ai_response_received(result: Dictionary, is_autonomous: bool) -> void:
	if not is_autonomous:
		chat_panel.set_busy(false)
		if floating_chat_bar != null:
			floating_chat_bar.set_busy(false)

	var action := String(result.get("action", "none"))
	var emotion := String(result.get("emotion", "idle"))
	var outfit := String(result.get("outfit", "none"))
	var look_at := String(result.get("look_at", ""))
	var head_tilt := String(result.get("head_tilt", ""))
	var text := String(result.get("text", "")).strip_edges()

	pet.apply_ai_decision(action, emotion, outfit)
	if look_at != "" or head_tilt != "":
		pet.apply_ai_look_intent(look_at, head_tilt)

	if not is_autonomous:
		if text != "":
			var hist_action := action if action != "none" else "idle"
			var api_line := "[action: %s] [emotion: %s] [outfit: %s] %s" % [hist_action, emotion, outfit, text]
			memory_manager.add_chat_message("assistant", text, api_line)
			if floating_chat_bar != null:
				floating_chat_bar.append_history_message("assistant", text)
			speech_bubble.show_message(text, 12.0)
			speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
			# Kích hoạt hoạt ảnh mấp máy môi (`talk`) tương ứng độ dài câu thoại
			var talk_sec := clampf(float(text.length()) * 0.055, 2.0, 6.5)
			pet.start_talking(talk_sec)
			if voice_manager != null and memory_manager.is_tts_enabled():
				voice_manager.speak_async(text)
			_maybe_trigger_auto_memory()
		else:
			speech_bubble.hide_immediately()
		_schedule_next_autonomous()
	else:
		if text != "":
			speech_bubble.show_message(text, 12.0)
			speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
		_schedule_next_autonomous()

	_update_mouse_passthrough(true)


func _on_ai_request_failed(error_message: String, is_autonomous: bool) -> void:
	if not is_autonomous:
		chat_panel.set_busy(false)
		if floating_chat_bar != null:
			floating_chat_bar.set_busy(false)
		pet.stop_thinking()
		speech_bubble.show_message(error_message, 12.0)
	else:
		# Khi LM Studio tắt hoặc phản hồi chậm: chạy State Machine cục bộ theo ngữ cảnh ứng dụng đang mở
		var app_cat := ""
		if window_monitor != null and memory_manager.is_window_awareness_enabled():
			app_cat = String(window_monitor.get_context_snapshot().get("category", ""))
		pet.trigger_fallback_action(app_cat)
	_schedule_next_autonomous()


func _on_autonomous_timeout() -> void:
	if not memory_manager.is_autonomous_enabled():
		return
	# Không tự làm phiền khi người dùng đang gõ chat/mở Cài đặt, đang thu phóng, đang kéo thả, hoặc AI đang bận
	var bar_editing := (floating_chat_bar != null and floating_chat_bar.is_user_actively_editing())
	if chat_panel.visible or bar_editing or ai_client.is_busy() or _is_dragging or _is_bar_dragging or _is_resize_dragging or pet.is_resizing:
		_schedule_next_autonomous(20.0)
		return
	ai_client.send_autonomous_thought(_build_runtime_context())


func _schedule_next_autonomous(override_sec: float = -1.0) -> void:
	if _autonomous_timer == null:
		return
	if not memory_manager.is_autonomous_enabled():
		_autonomous_timer.stop()
		return
	if override_sec > 0.0:
		_autonomous_timer.start(override_sec)
		return
	var r := memory_manager.get_autonomous_range()
	_autonomous_timer.start(randf_range(r.x, r.y))


func _maybe_trigger_auto_memory() -> void:
	if not memory_manager.is_auto_memory_enabled():
		return
	_turns_since_memory_extract += 1
	var interval := memory_manager.get_auto_memory_interval_turns()
	if _pending_personal_memory_hint or _turns_since_memory_extract >= interval:
		_turns_since_memory_extract = 0
		_pending_personal_memory_hint = false
		ai_client.request_memory_extraction(
			memory_manager.get_recent_display_messages(6),
			memory_manager.get_core_memory_list()
		)


func _on_memory_facts_extracted(facts: PackedStringArray) -> void:
	var force_pin := _pending_explicit_pin_hint
	_pending_explicit_pin_hint = false
	for f in facts:
		memory_manager.add_core_memory(f, force_pin)


func _build_runtime_context() -> Dictionary:
	var dt := Time.get_datetime_dict_from_system()
	var clock_str := "%02d:%02d" % [dt.hour, dt.minute]
	var elapsed := maxf(0.0, Time.get_unix_time_from_system() - _last_interaction_unix)
	var ctx := {
		"clock_str": clock_str,
		"time_label": _get_time_period_label(),
		"current_state": pet.get_state_name(),
		"current_outfit": outfit_manager.current_outfit,
		"idle_duration_text": _format_duration_vi(elapsed),
	}
	if window_monitor != null and memory_manager.is_window_awareness_enabled():
		var app_snap := window_monitor.get_context_snapshot()
		var app_line := window_monitor.format_context_line()
		if app_line != "":
			ctx["active_app_line"] = app_line
			ctx["active_app_name"] = String(app_snap.get("app_name", ""))
			ctx["active_app_category"] = String(app_snap.get("category", ""))
			ctx["active_app_duration_sec"] = float(app_snap.get("duration_sec", 0.0))
	if desktop_world != null:
		var hints: Array[String] = []
		if pet.anchored_kind == "window" and pet.anchored_title != "":
			hints.append("Bạn đang ngồi trên mép cửa sổ '%s'" % pet.anchored_title.substr(0, 32))
		elif pet.anchored_kind == "icon" and pet.anchored_title != "":
			hints.append("Bạn đang ngồi trên icon Desktop '%s'" % pet.anchored_title.substr(0, 28))
		if not desktop_world.walkable_ledges.is_empty() and memory_manager.is_window_climb_enabled() and not memory_manager.is_do_not_disturb():
			var top_w: Dictionary = desktop_world.walkable_ledges[0]
			hints.append("có thể leo lên cửa sổ '%s' (climb_window)" % String(top_w.get("title", "")).substr(0, 28))
		if not desktop_world.visible_desktop_icons.is_empty() and memory_manager.is_desktop_icons_enabled() and not memory_manager.is_do_not_disturb():
			var ic0: Dictionary = desktop_world.visible_desktop_icons[0]
			hints.append("thấy icon Desktop '%s' (inspect_icon)" % String(ic0.get("name", "")).substr(0, 24))
		if not hints.is_empty():
			ctx["desktop_interaction_hint"] = "; ".join(hints)
	return ctx


## Xử lý khi người dùng kéo-thả trực tiếp ảnh, file hoặc thư mục vào Lumia Desktop Pet!
func handle_dropped_paths(paths: PackedStringArray) -> Dictionary:
	if paths.is_empty():
		return {}
	_last_interaction_unix = Time.get_unix_time_from_system()
	var first_path := String(paths[0]).strip_edges()
	if first_path == "":
		return {}
	var base_name := first_path.get_file()
	if base_name == "":
		base_name = first_path
	pet.react_to_dropped_file()

	# 1. File ảnh -> nạp thẳng vào VisionManager để gửi Qwen3.5 xem ngay!
	var ext := first_path.get_extension().to_lower()
	if ext in ["png", "jpg", "jpeg", "webp", "bmp"]:
		if vision_manager != null:
			vision_manager.load_image_file(first_path)
		speech_bubble.show_message("Cậu vừa thả ảnh \"%s\" cho tớ xem nè! Nhắn câu hỏi hoặc bấm Gửi nhé~" % base_name, 6.0)
		speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
		_update_mouse_passthrough(true)
		return { "kind": "image", "name": base_name }

	# 2. Thư mục -> đọc nhanh số mục & vài tên file bên trong để Lumia bình luận!
	if DirAccess.dir_exists_absolute(first_path):
		var d := DirAccess.open(first_path)
		var items: Array[String] = []
		if d != null:
			d.list_dir_begin()
			var fn := d.get_next()
			while fn != "":
				if not fn.begins_with("."):
					items.append(fn)
				fn = d.get_next()
			d.list_dir_end()
		var preview := ", ".join(items.slice(0, mini(items.size(), 4)))
		var msg := "Tớ thấy thư mục \"%s\" có %d mục nè%s!" % [
			base_name,
			items.size(),
			(" (%s...)" % preview) if preview != "" else ""
		]
		speech_bubble.show_message(msg, 7.5)
		speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
		if floating_chat_bar != null:
			floating_chat_bar.append_history_message("assistant", msg)
		_update_mouse_passthrough(true)
		return { "kind": "folder", "name": base_name, "count": items.size() }

	# 3. File văn bản / mã nguồn hoặc file thường -> chào nhận file gọn gàng
	var msg_f := "Cậu vừa đưa tớ file \"%s\" (.%s) nè! Muốn tớ xem hay giúp gì với file này thì nhắn nhé~" % [
		base_name,
		ext if ext != "" else "file"
	]
	speech_bubble.show_message(msg_f, 6.5)
	speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
	_update_mouse_passthrough(true)
	return { "kind": "file", "name": base_name, "ext": ext }


func _on_files_dropped(paths: PackedStringArray) -> void:
	handle_dropped_paths(paths)


func _get_time_period_label() -> String:
	var h: int = int(Time.get_datetime_dict_from_system().get("hour", 12))
	if h >= 5 and h <= 10:
		return "sáng"
	elif h >= 11 and h <= 13:
		return "trưa"
	elif h >= 14 and h <= 17:
		return "chiều"
	elif h >= 18 and h <= 21:
		return "tối"
	return "đêm khuya"


func _format_duration_vi(sec: float) -> String:
	if sec < 60.0:
		return "%d giây" % int(sec)
	var mins := int(sec / 60.0)
	if mins < 60:
		return "%d phút" % mins
	var hrs := int(mins / 60.0)
	return "%d giờ %d phút" % [hrs, mins % 60]


func _on_check_usable_area() -> void:
	if _is_headless:
		return
	var screen_idx := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen_idx)
	var new_size := Vector2(usable.size)
	if new_size != _usable_size or Vector2(usable.position) != _usable_origin:
		_usable_origin = Vector2(usable.position)
		_usable_size = new_size
		DisplayServer.window_set_position(usable.position)
		DisplayServer.window_set_size(usable.size)
		if desktop_world != null:
			desktop_world.set_screen_bounds(_usable_origin, _usable_size)
		pet.update_usable_size(_usable_size, true)
		if floating_chat_bar != null:
			floating_chat_bar.update_usable_size(_usable_size)
		if resize_overlay != null:
			resize_overlay.update_usable_size(_usable_size)
		_update_mouse_passthrough(true)


func _on_resize_requested() -> void:
	_last_interaction_unix = Time.get_unix_time_from_system()
	if resize_overlay == null:
		return
	if resize_overlay.is_active():
		resize_overlay.cancel_resize()
		return
	if chat_panel != null and chat_panel.visible:
		chat_panel.close_panel()
	if speech_bubble != null:
		speech_bubble.hide_immediately()
	resize_overlay.open_resize_mode()
	_update_mouse_passthrough(true)


func _on_resize_confirmed(new_scale: float) -> void:
	_last_interaction_unix = Time.get_unix_time_from_system()
	_is_resize_dragging = false
	pet.set_pet_scale(new_scale)
	memory_manager.apply_settings({ "pet_scale": new_scale })
	pet.react_to_dropped_file()
	speech_bubble.show_message("Xong rồi nè! Kích thước %d%% này hợp mắt cậu chưa~" % int(round(new_scale * 100.0)), 4.5)
	speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
	_update_mouse_passthrough(true)


func _on_resize_cancelled(_original_scale: float) -> void:
	_is_resize_dragging = false
	speech_bubble.show_message("Tớ giữ nguyên kích thước cũ nhé~", 3.2)
	speech_bubble.update_anchor(pet.get_head_anchor(), _usable_size)
	_update_mouse_passthrough(true)


## Xác định tại vị trí con trỏ `cursor_pos`, cửa sổ Lumia có nên xuyên chuột (WS_EX_TRANSPARENT = true) hay nhận tương tác (false).
## Dùng trên Windows 11 với WS_EX_LAYERED | WS_EX_TRANSPARENT để KHÔNG BAO GIỜ dùng SetWindowRgn cắt hình / xé khung / nhòe!
func should_window_be_clickthrough(cursor_pos: Vector2) -> bool:
	if _is_dragging or _is_bar_dragging or _is_resize_dragging or _pointer_down:
		return false
	if resize_overlay != null and resize_overlay.is_active():
		for rr in resize_overlay.get_interactive_rects():
			if rr.grow(12.0).has_point(cursor_pos):
				return false
	if floating_chat_bar != null:
		var f_rect := floating_chat_bar.get_interactive_rect()
		if f_rect.size.x > 0.0 and f_rect.size.y > 0.0 and f_rect.grow(12.0).has_point(cursor_pos):
			return false
	if chat_panel != null and chat_panel.visible:
		var c_rect := chat_panel.get_interactive_rect()
		if c_rect.size.x > 0.0 and c_rect.size.y > 0.0 and c_rect.grow(12.0).has_point(cursor_pos):
			return false
	if speech_bubble != null and speech_bubble.visible:
		var b_rect := speech_bubble.get_interactive_rect()
		if b_rect.size.x > 0.0 and b_rect.size.y > 0.0 and b_rect.grow(8.0).has_point(cursor_pos):
			return false
	# Khi Lumia đang ôm con trỏ chuột (HUG_CURSOR): luôn cho click xuyên 100% qua thân bé mà KHÔNG cắt mất 1 pixel hình nào!
	if pet.current_state != PetBehavior.State.HUG_CURSOR:
		if pet.get_hit_rect().grow(10.0).has_point(cursor_pos):
			return false
	return true


## Trả về danh sách các vùng hiển thị & nhận chuột (dùng cho fallback nếu không có desktop_sensor.exe)
func get_passthrough_rects(force_tight: bool = false) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if pet.current_state == PetBehavior.State.HUG_CURSOR:
		# Khi ôm chuột: giữ mép sát con trỏ cách đầu mũi tên >= 2px (không khóa click), nhưng mở rộng 3 cạnh còn lại
		# để Windows DWM không bao giờ cắt bóng/nhòe lưng & tóc khi kéo chuột nhanh!
		_rgn_cached_pet_rect = Rect2()
		var hr := pet.get_hit_rect()
		var padded := hr
		padded.position.y -= 18.0
		padded.size.y += 36.0
		if pet._hug_side > 0.0:
			padded.size.x += 26.0
		else:
			padded.position.x -= 26.0
			padded.size.x += 26.0
		rects.append(padded)
	else:
		# Dùng bộ đệm vùng (hysteresis +36px) khi Lumia đi dạo/leo/rơi -> giảm gọi Win32 SetWindowRgn từ 60 lần/giây
		# xuống ~3 lần/giây, triệt tiêu hoàn toàn hiện tượng xé khung / nhòe hình của DWM khi di chuyển!
		var req := pet.get_hit_rect().grow(8.0)
		var too_big := _rgn_cached_pet_rect.size.x > req.size.x + 110.0 or _rgn_cached_pet_rect.size.y > req.size.y + 110.0
		if force_tight or _rgn_cached_pet_rect.size.x <= 0.0 or not _rgn_cached_pet_rect.encloses(req) or too_big:
			_rgn_cached_pet_rect = pet.get_hit_rect().grow(36.0)
		rects.append(_rgn_cached_pet_rect)
	if resize_overlay != null and resize_overlay.is_active():
		for rr in resize_overlay.get_interactive_rects():
			rects.append(rr)
	var b_rect := speech_bubble.get_interactive_rect()
	if b_rect.size.x > 0.0 and b_rect.size.y > 0.0:
		rects.append(b_rect.grow(4.0))
	var c_rect := chat_panel.get_interactive_rect()
	if c_rect.size.x > 0.0 and c_rect.size.y > 0.0:
		rects.append(c_rect.grow(4.0))
	if floating_chat_bar != null:
		var f_rect := floating_chat_bar.get_interactive_rect()
		if f_rect.size.x > 0.0 and f_rect.size.y > 0.0:
			rects.append(f_rect.grow(4.0))
	return rects


## Cập nhật trạng thái xuyên chuột của cửa sổ:
## - Ưu tiên chế độ Windows 11 thuần WS_EX_LAYERED | WS_EX_TRANSPARENT (0 SetWindowRgn -> 0 cắt hình, 0 vệt dọc, 0 nhòe!).
## - Chỉ rơi về fallback `window_set_mouse_passthrough` nếu chạy trên hệ điều hành khác hoặc thiếu desktop_sensor.exe.
func _update_mouse_passthrough(force: bool) -> void:
	if _is_headless:
		return

	if desktop_world != null and desktop_world.is_native_clickthrough_ready() and _window_hwnd != 0:
		if not _cleared_gdi_region:
			_cleared_gdi_region = true
			DisplayServer.window_set_mouse_passthrough(PackedVector2Array())
		var cpos := desktop_world.get_cursor_pos_or_viewport(get_viewport().get_mouse_position())
		var want_ct := should_window_be_clickthrough(cpos)
		desktop_world.set_window_clickthrough(_window_hwnd, want_ct, force)
		return

	var poly: PackedVector2Array
	if _is_dragging or _is_bar_dragging or _is_resize_dragging:
		# Khi đang kéo Lumia, kéo Thanh Chat nổi hoặc kéo góc thu phóng, tạm tắt passthrough để kéo nhanh không bị rơi
		poly = PackedVector2Array()
	else:
		poly = build_passthrough_polygon(get_passthrough_rects(force), _usable_size)

	if force or poly != _last_passthrough_poly:
		_last_passthrough_poly = poly
		DisplayServer.window_set_mouse_passthrough(poly)


## Hợp nhất mọi Rect2 thành một đa giác passthrough duy nhất chuẩn Windows 11:
## 1. Dùng Geometry2D.merge_polygons() gộp tất cả các vùng giao/chồng lên nhau
##    (tránh lỗ rỗng click-through theo quy tắc even-odd của Win32 CreatePolygonRgn).
## 2. Nối các đa giác rời nhau bằng cầu nối mảnh 0px để cả Lumia và Thanh Chat nổi
##    đều bấm/kéo được đồng thời, còn nền trống xung quanh xuyên chuột hoàn toàn.
static func build_passthrough_polygon(rects: Array[Rect2], viewport_size: Vector2) -> PackedVector2Array:
	var shells: Array[PackedVector2Array] = []
	var vp := Rect2(Vector2.ZERO, viewport_size)
	for r in rects:
		var snapped_r := Rect2(
			Vector2(floor(r.position.x), floor(r.position.y)),
			Vector2(ceil(r.end.x) - floor(r.position.x), ceil(r.end.y) - floor(r.position.y))
		)
		var clipped := snapped_r.intersection(vp)
		if clipped.size.x >= 2.0 and clipped.size.y >= 2.0:
			# Đỉnh ngược chiều kim đồng hồ chuẩn cho Geometry2D.merge_polygons (outer shell)
			var p := PackedVector2Array([
				clipped.position,
				Vector2(clipped.end.x, clipped.position.y),
				clipped.end,
				Vector2(clipped.position.x, clipped.end.y),
			])
			shells.append(p)

	if shells.is_empty():
		# Trả về ô 1x1 góc trên trái thay vì mảng rỗng (vì mảng rỗng sẽ tắt click-through!)
		return PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])

	# Bước 1: Gộp lặp toàn bộ các đa giác giao nhau bằng Geometry2D.merge_polygons()
	var merged: Array[PackedVector2Array] = shells.duplicate()
	var changed := true
	var guard := 0
	while changed and guard < 16:
		changed = false
		guard += 1
		var i := 0
		while i < merged.size():
			var j := i + 1
			while j < merged.size():
				var union_res := Geometry2D.merge_polygons(merged[i], merged[j])
				# Lọc giữ lại các vỏ ngoài (bỏ lỗ nếu vô tình tạo vòng)
				var outer_shells: Array[PackedVector2Array] = []
				for u in union_res:
					if u.size() >= 3 and not Geometry2D.is_polygon_clockwise(u):
						outer_shells.append(u)
				# Nếu kết quả gộp còn 1 vỏ ngoài duy nhất nghĩa là 2 hình thực sự giao/chạm nhau
				if outer_shells.size() == 1:
					merged[i] = outer_shells[0]
					merged.remove_at(j)
					changed = true
				else:
					j += 1
			i += 1

	# Bước 2: Nếu chỉ còn 1 đa giác duy nhất (hoặc nối các đa giác rời nhau bằng cầu nối 0px)
	if merged.size() == 1:
		return merged[0]

	var poly := PackedVector2Array()
	var anchor := merged[0][0]
	for idx in range(merged.size()):
		var ring := merged[idx]
		if ring.size() < 3:
			continue
		if idx > 0:
			poly.append(ring[0])
		for pt in ring:
			poly.append(pt)
		poly.append(ring[0])
		if idx > 0:
			poly.append(anchor)
	return poly
