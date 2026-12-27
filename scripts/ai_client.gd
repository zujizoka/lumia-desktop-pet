class_name AIClient
extends Node

## Kết nối LM Studio (OpenAI-compatible API) bằng HTTPRequest.
## Xử lý cả hội thoại người dùng và vòng lặp tự suy nghĩ (Autonomous Brain).
## Tự cắt bỏ khối <think>...</think> của Qwen3.5 và parse tag [action] [emotion] [outfit].

signal request_started(is_autonomous: bool)
signal response_received(result: Dictionary, is_autonomous: bool)
signal request_failed(error_message: String, is_autonomous: bool)
signal connection_tested(ok: bool, models: PackedStringArray, message: String)
signal memory_facts_extracted(facts: PackedStringArray)

const VALID_ACTIONS: PackedStringArray = [
	"idle", "walk", "run", "sit", "sleep", "stretch", "wave",
	"vibe", "listen", "yawn", "talk", "dizzy", "point_up",
	"climb_window", "hug_cursor", "inspect_icon", "none",
]
const VALID_EMOTIONS: PackedStringArray = [
	"idle", "happy", "think", "sad", "surprised", "shy", "pout",
]

const ACTION_ALIASES: Dictionary = {
	"dance": "vibe",
	"music": "vibe",
	"cheer": "vibe",
	"sing": "vibe",
	"dash": "run",
	"jog": "run",
	"watch": "listen",
	"read": "listen",
	"study": "listen",
	"work": "listen",
	"sleepy": "yawn",
	"speak": "talk",
	"point": "point_up",
	"climb": "climb_window",
	"perch": "climb_window",
	"ledge": "climb_window",
	"hug": "hug_cursor",
	"cursor": "hug_cursor",
	"mouse": "hug_cursor",
	"icon": "inspect_icon",
	"folder": "inspect_icon",
}

const EMOTION_ALIASES: Dictionary = {
	"blush": "shy",
	"embarrassed": "shy",
	"flustered": "shy",
	"angry": "pout",
	"grumpy": "pout",
	"annoyed": "pout",
	"smile": "happy",
	"excited": "happy",
}

const USER_TIMEOUT_SEC := 120.0
const VISION_TIMEOUT_SEC := 180.0
const AUTO_TIMEOUT_SEC := 35.0
const TEST_TIMEOUT_SEC := 8.0
const MEMORY_TIMEOUT_SEC := 45.0

var memory_manager: MemoryManager
var outfit_manager: OutfitManager

var _http: HTTPRequest
var _models_http: HTTPRequest
var _memory_http: HTTPRequest
var _is_busy: bool = false
var _is_extracting_memory: bool = false
var _current_is_autonomous: bool = false
var last_known_outfit: String = "casual"
var _outfit_change_note: String = ""


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.name = "LMStudioHTTP"
	_http.timeout = USER_TIMEOUT_SEC
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)

	# Node HTTP riêng cho nút "Kiểm tra kết nối" (/v1/models) để không cắt ngang hội thoại
	_models_http = HTTPRequest.new()
	_models_http.name = "LMStudioModelsHTTP"
	_models_http.timeout = TEST_TIMEOUT_SEC
	add_child(_models_http)
	_models_http.request_completed.connect(_on_models_request_completed)

	# Node HTTP riêng cho Auto-Memory (rút trích ký ức ngầm, không bao giờ chặn chat người dùng)
	_memory_http = HTTPRequest.new()
	_memory_http.name = "LMStudioMemoryHTTP"
	_memory_http.timeout = MEMORY_TIMEOUT_SEC
	add_child(_memory_http)
	_memory_http.request_completed.connect(_on_memory_request_completed)


func is_busy() -> bool:
	return _is_busy


func is_waiting_for_user() -> bool:
	return _is_busy and not _current_is_autonomous


## Cập nhật ngữ cảnh trang phục ngay khi người dùng hoặc AI đổi đồ cho Lumia
func notify_outfit_changed(new_outfit: String, changed_by_user: bool = true) -> void:
	var clean := new_outfit.strip_edges()
	if clean == "":
		return
	last_known_outfit = clean
	if changed_by_user:
		_outfit_change_note = "Người dùng vừa chọn giúp bạn đổi sang trang phục '%s' (%s)." % [
			clean, OutfitManager.get_outfit_display_name(clean)
		]
	else:
		_outfit_change_note = ""


## Suy ra endpoint /v1/models từ API URL (hỗ trợ cả /v1/chat/completions lẫn URL gốc)
static func derive_models_url(chat_url: String) -> String:
	var u := chat_url.strip_edges()
	if u == "":
		return "http://localhost:1234/v1/models"
	while u.ends_with("/"):
		u = u.substr(0, u.length() - 1)
	if u.ends_with("/v1/chat/completions"):
		return u.substr(0, u.length() - "/v1/chat/completions".length()) + "/v1/models"
	if u.ends_with("/chat/completions"):
		return u.substr(0, u.length() - "/chat/completions".length()) + "/models"
	if u.ends_with("/v1"):
		return u + "/models"
	if u.ends_with("/v1/models") or u.ends_with("/models"):
		return u
	return u + "/v1/models"


## Gọi GET /v1/models để kiểm tra LM Studio và lấy danh sách model đang load
func test_connection(api_url: String) -> void:
	if _models_http == null:
		connection_tested.emit(false, PackedStringArray(), "HTTP client chưa sẵn sàng.")
		return
	_models_http.cancel_request()
	var models_url := derive_models_url(api_url)
	var err := _models_http.request(models_url, PackedStringArray(["Accept: application/json"]), HTTPClient.METHOD_GET)
	if err != OK:
		connection_tested.emit(false, PackedStringArray(), "Không thể gọi %s (lỗi %d)." % [models_url, err])


func _on_models_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		var reason := "Không kết nối được LM Studio (hãy bật Local Server)."
		if result == HTTPRequest.RESULT_TIMEOUT:
			reason = "Quá thời gian chờ phản hồi từ server."
		connection_tested.emit(false, PackedStringArray(), reason)
		return

	if response_code < 200 or response_code >= 300:
		connection_tested.emit(false, PackedStringArray(), "Server trả lỗi HTTP %d." % response_code)
		return

	var json := JSON.new()
	var text := body.get_string_from_utf8()
	if json.parse(text) != OK or not (json.data is Dictionary):
		connection_tested.emit(false, PackedStringArray(), "Phản hồi /v1/models không đúng định dạng JSON.")
		return

	var data: Dictionary = json.data
	var arr = data.get("data", [])
	var ids: Array[String] = []
	if arr is Array:
		for entry in arr:
			if entry is Dictionary:
				var id_str := String(entry.get("id", "")).strip_edges()
				if id_str != "":
					ids.append(id_str)
	var packed := PackedStringArray(ids)
	if packed.is_empty():
		connection_tested.emit(true, packed, "Kết nối OK nhưng chưa thấy model nào được load trong LM Studio.")
	else:
		connection_tested.emit(true, packed, "Kết nối thành công! Đã tìm thấy %d model." % packed.size())


## Gửi tin nhắn người dùng tới LM Studio (ưu tiên cao: hủy suy nghĩ tự động nếu đang chạy)
## Hỗ trợ đính kèm ảnh JPEG base64 (Vision multimodal cho Qwen3.5-9B + mmproj).
func send_user_message(user_text: String, context: Dictionary, image_b64: String = "") -> void:
	if memory_manager == null or outfit_manager == null:
		request_failed.emit("Chưa khởi tạo MemoryManager hoặc OutfitManager.", false)
		return

	if _is_busy:
		if _current_is_autonomous:
			_http.cancel_request()
			_is_busy = false
		else:
			return

	var available := outfit_manager.get_available_outfits()
	var system_text := _build_system_prompt(available, user_text)
	var live_ctx_tag := _build_live_context_tag(context)
	# Gửi tối đa 6 cặp thoại gần nhất + giữ system prompt tĩnh để tận dụng 95% KV-cache của LM Studio!
	var recent := memory_manager.get_recent_api_messages()
	var messages := build_chat_messages(system_text, recent, user_text, image_b64, live_ctx_tag)

	var payload := {
		"model": memory_manager.get_model_name(),
		"messages": messages,
		"temperature": memory_manager.get_temperature(),
		"max_tokens": memory_manager.get_max_tokens(),
		"repeat_penalty": 1.12,
		"reasoning_effort": "none",
		"stream": false,
	}
	var timeout_sec := VISION_TIMEOUT_SEC if image_b64.strip_edges() != "" else USER_TIMEOUT_SEC
	_start_request(payload, false, timeout_sec)


## Ghép system + lịch sử + user_text chuẩn ChatML, tránh lặp 2 tin nhắn user liên tiếp,
## giữ system prompt tĩnh tối đa KV-cache (chỉ đính kèm live_ctx_tag vào lượt user cuối)
## và hỗ trợ định dạng OpenAI multimodal `image_url` khi có đính kèm ảnh base64.
static func build_chat_messages(system_text: String, recent: Array[Dictionary], user_text: String, image_b64: String = "", live_ctx_tag: String = "") -> Array[Dictionary]:
	var messages: Array[Dictionary] = [{ "role": "system", "content": system_text }]
	for m in recent:
		messages.append(m)
	var clean_user := user_text.strip_edges()
	var clean_img := image_b64.strip_edges()
	var already_last := false
	if messages.size() > 1:
		var last_m: Dictionary = messages[messages.size() - 1]
		if String(last_m.get("role", "")) == "user":
			var last_txt := String(last_m.get("content", "")).strip_edges()
			if last_txt == clean_user or (clean_img != "" and last_txt.ends_with(clean_user)):
				already_last = true

	var final_user_text := clean_user if clean_user != "" else "Cậu nhìn ảnh này xem có gì thú vị hoặc cần chú ý không?"
	if live_ctx_tag.strip_edges() != "":
		final_user_text = "%s\n%s" % [live_ctx_tag.strip_edges(), final_user_text]

	if clean_img != "":
		var multimodal_content: Array = [
			{ "type": "text", "text": final_user_text },
			{ "type": "image_url", "image_url": { "url": "data:image/jpeg;base64," + clean_img } },
		]
		if already_last:
			messages[messages.size() - 1] = { "role": "user", "content": multimodal_content }
		else:
			messages.append({ "role": "user", "content": multimodal_content })
	elif final_user_text != "":
		if already_last:
			messages[messages.size() - 1] = { "role": "user", "content": final_user_text }
		else:
			messages.append({ "role": "user", "content": final_user_text })
	return messages


## Gửi prompt ẩn gọn nhẹ để Qwen3.5-9B tự quyết định hành động & trang phục của Lumia
func send_autonomous_thought(context: Dictionary) -> void:
	if memory_manager == null or outfit_manager == null:
		return
	# Không chen ngang nếu đang có request khác chạy
	if _is_busy:
		return

	var available := outfit_manager.get_available_outfits()
	var outfit_list_str := ", ".join(Array(available))
	var time_label := String(context.get("time_label", "chiều"))
	var clock_str := String(context.get("clock_str", "15:00"))
	var cur_state := String(context.get("current_state", "idle"))
	var cur_outfit := String(context.get("current_outfit", "casual"))
	var idle_desc := String(context.get("idle_duration_text", "vài phút"))
	var active_app_line := String(context.get("active_app_line", "")).strip_edges()
	var active_cat := String(context.get("active_app_category", ""))
	var active_dur_sec := float(context.get("active_app_duration_sec", 0.0))

	var system_text := (
		memory_manager.get_system_prompt()
		+ "\n\nĐây là lượt TỰ SUY NGHĨ ngầm của bạn (người dùng không vừa nhắn tin). "
		+ "Hãy tự chọn một hành động tự nhiên (walk, run, sit, stretch, sleep, wave, vibe, listen, yawn, climb_window, hug_cursor, inspect_icon, idle), cảm xúc phù hợp (idle, happy, think, sad, surprised, shy, pout), "
		+ "và quyết định xem có muốn tự thay bộ quần áo khác không. "
		+ "Chỉ trả về ĐÚNG 1 dòng ngắn dạng: [action: ...] [emotion: ...] [outfit: ...] <1 câu lẩm bẩm đáng yêu ngắn gọn, có thể để trống>."
	)

	var app_section := ""
	if active_app_line != "":
		app_section = "- Ứng dụng cậu đang mở: %s\n" % active_app_line
	var desktop_hint := String(context.get("desktop_interaction_hint", "")).strip_edges()
	if desktop_hint != "":
		app_section += "- Không gian màn hình: %s\n" % desktop_hint

	var extra_hint := ""
	if active_cat == "coding" and active_dur_sec >= 2400.0:
		extra_hint = " Cậu đã code liên tục khá lâu, có thể nhắc nhẹ nghỉ mắt, vươn vai hoặc nhớ Ctrl+S."
	elif active_cat == "gaming" and time_label == "đêm khuya":
		extra_hint = " Khuya rồi mà cậu vẫn đang chơi game, có thể nhắc đi ngủ nhẹ nhàng."
	elif active_cat == "browser_video":
		extra_hint = " Cậu đang xem video/YouTube, có thể bình luận tự nhiên hoặc cà khịa nhẹ nếu đang giờ làm."

	var prompt := (
		"Ngữ cảnh hiện tại:\n"
		+ "- Giờ: %s (%s)\n" % [clock_str, time_label]
		+ "- Trạng thái hiện tại: %s\n" % cur_state
		+ "- Trang phục đang mặc: %s\n" % cur_outfit
		+ "- Danh sách trang phục có sẵn: %s\n" % outfit_list_str
		+ app_section
		+ "- Lần cuối người dùng tương tác: %s trước\n\n" % idle_desc
		+ "Gợi ý nhẹ: Nếu đêm khuya (22h–04h) bạn có thể tự đổi sang pajama hoặc đi sleep; "
		+ "nếu đang ngủ mà trời sáng có thể vươn vai (stretch) và đổi sang casual; "
		+ "nếu trời chiều/tối se lạnh có thể cân nhắc winter." + extra_hint
		+ " Hãy hành động tự nhiên như một cô gái chibi đang sống trên màn hình!"
	)

	var payload := {
		"model": memory_manager.get_model_name(),
		"messages": [
			{ "role": "system", "content": system_text },
			{ "role": "user", "content": prompt },
		],
		"temperature": minf(memory_manager.get_temperature() + 0.1, 1.0),
		"max_tokens": memory_manager.get_max_tokens(),
		"repeat_penalty": 1.12,
		"reasoning_effort": "none",
		"stream": false,
	}
	_start_request(payload, true, AUTO_TIMEOUT_SEC)


## System prompt tĩnh (không chèn đồng hồ biến đổi từng phút vào đầu prompt)
## để LM Studio / llama.cpp tái sử dụng ~95% KV-cache giữa các lượt chat -> nhanh gấp 3-4 lần!
func _build_system_prompt(available: PackedStringArray, query_text: String = "") -> String:
	var core := memory_manager.get_relevant_core_memory_block(query_text, 8)
	var outfit_list_str := ", ".join(Array(available))
	var extra := "\n\nTủ đồ hiện có: %s" % outfit_list_str
	if core != "":
		extra += "\n\nKý ức cốt lõi:\n%s" % core
	return memory_manager.get_system_prompt() + extra


## Tạo dòng ngữ cảnh tức thời (giờ, đồ đang mặc, ứng dụng đang mở) gắn vào lượt user hiện tại
func _build_live_context_tag(context: Dictionary) -> String:
	var parts: Array[String] = []
	var clock_str := String(context.get("clock_str", ""))
	var time_label := String(context.get("time_label", ""))
	if clock_str != "":
		parts.append("Giờ: %s (%s)" % [clock_str, time_label])
	var cur_outfit := String(context.get("current_outfit", "casual"))
	parts.append("Đang mặc: %s" % cur_outfit)
	var active_app_line := String(context.get("active_app_line", "")).strip_edges()
	if active_app_line != "":
		parts.append("App đang mở: %s" % active_app_line)
	if _outfit_change_note != "":
		parts.append(_outfit_change_note)
	if parts.is_empty():
		return ""
	return "[Ngữ cảnh hiện tại: %s]" % " | ".join(parts)


## Chạy ngầm rút trích 0–2 sự kiện bền vững mới về người dùng (tên, sở thích, dự án, thói quen...)
## để tự động bổ sung vào core_memory mà không làm gián đoạn cuộc trò chuyện.
func request_memory_extraction(recent_messages: Array[Dictionary], existing_core: Array) -> void:
	if memory_manager == null or _memory_http == null or _is_extracting_memory:
		return
	if recent_messages.is_empty():
		return

	var convo_lines: Array[String] = []
	var start_idx := maxi(0, recent_messages.size() - 6)
	for i in range(start_idx, recent_messages.size()):
		var m := recent_messages[i]
		var r := "Người dùng" if String(m.get("role", "")) == "user" else "Lumia"
		var c := _strip_all_tags(String(m.get("content", ""))).strip_edges()
		if c != "":
			convo_lines.append("%s: %s" % [r, c])
	if convo_lines.is_empty():
		return

	# Giới hạn tối đa 25 ký ức liên quan/gần nhất gửi vào prompt rút trích để tránh tràn context
	# khi kho core_memory không giới hạn phình lớn qua nhiều năm (bộ lọc trùng cục bộ vẫn quét 100%).
	var convo_text := "\n".join(convo_lines)
	var known_block := memory_manager.get_relevant_core_memory_block(convo_text, 25)
	if known_block == "" and not existing_core.is_empty():
		var fallback_lines: Array[String] = []
		var k_start := maxi(0, existing_core.size() - 25)
		for idx in range(k_start, existing_core.size()):
			fallback_lines.append("- %s" % String(existing_core[idx]))
		known_block = "\n".join(fallback_lines)

	var sys_prompt := (
		"Bạn là bộ trích xuất ký ức ngắn gọn. Từ đoạn hội thoại, hãy rút ra TỐI ĐA 2 thông tin cá nhân "
		+ "BỀN VỮNG và MỚI về người dùng (ví dụ: tên, nghề nghiệp/ngành học, dự án đang làm, sở thích ăn uống/game, "
		+ "thói quen ngủ, mục tiêu quan trọng). BỎ QUA lời chào xã giao, tâm trạng thoáng qua hoặc thông tin đã có sẵn. "
		+ "KHÔNG dùng tag [action]/[emotion]/[outfit]. "
		+ "CHỈ trả về một mảng JSON hợp lệ gồm các chuỗi tiếng Việt ngắn (1 câu bắt đầu bằng 'Cậu ...'), "
		+ "hoặc [] nếu không có thông tin mới đáng nhớ."
	)
	var user_prompt := (
		"Ký ức đã biết:\n%s\n\nĐoạn hội thoại gần đây:\n%s\n\nChỉ trả về mảng JSON:"
		% [known_block, convo_text]
	)

	var payload := {
		"model": memory_manager.get_model_name(),
		"messages": [
			{ "role": "system", "content": sys_prompt },
			{ "role": "user", "content": user_prompt },
		],
		"temperature": 0.15,
		"max_tokens": 180,
		"reasoning_effort": "none",
		"stream": false,
	}

	_is_extracting_memory = true
	var url := memory_manager.get_api_url()
	var headers := PackedStringArray(["Content-Type: application/json"])
	var err := _memory_http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		_is_extracting_memory = false


func _on_memory_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_is_extracting_memory = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		return
	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK or not (json.data is Dictionary):
		return
	var choices = (json.data as Dictionary).get("choices", [])
	if not (choices is Array) or choices.is_empty():
		return
	var first = choices[0]
	var message: Dictionary = first.get("message", {}) if first is Dictionary else {}
	var raw_content := String(message.get("content", ""))
	var facts := parse_memory_facts(raw_content)
	if not facts.is_empty():
		memory_facts_extracted.emit(facts)


## Parse mảng JSON các ký ức bền vững rút trích từ LLM (static để unit-test headless)
static func parse_memory_facts(raw_text: String) -> PackedStringArray:
	var out: Array[String] = []
	var cleaned := raw_text

	# Xóa <think>...</think> nếu có
	var think_re := RegEx.new()
	if think_re.compile("(?is)<think>.*?</think>") == OK:
		cleaned = think_re.sub(cleaned, "", true)
	cleaned = _strip_all_tags(cleaned).strip_edges()

	# Thử tìm mảng JSON [...] (kể cả bọc trong ```json ... ```)
	var arr_re := RegEx.new()
	if arr_re.compile("(?s)\\[.*?\\]") == OK:
		var m := arr_re.search(cleaned)
		if m != null:
			var j := JSON.new()
			if j.parse(m.get_string(0)) == OK and j.data is Array:
				for item in (j.data as Array):
					var s := MemoryManager._sanitize_core_fact(String(item))
					if s != "" and not out.has(s) and out.size() < 2:
						out.append(s)
				return PackedStringArray(out)

	return PackedStringArray(out)


func _start_request(payload: Dictionary, is_autonomous: bool, timeout_sec: float) -> void:
	_http.timeout = timeout_sec
	_is_busy = true
	_current_is_autonomous = is_autonomous
	request_started.emit(is_autonomous)

	var url := memory_manager.get_api_url()
	var headers := PackedStringArray(["Content-Type: application/json"])
	var body := JSON.stringify(payload)
	var err := _http.request(url, headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		_is_busy = false
		var msg := "Không thể gửi yêu cầu tới %s (mã lỗi Godot %d)." % [url, err]
		request_failed.emit(msg, is_autonomous)


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var was_auto := _current_is_autonomous
	_is_busy = false

	if result != HTTPRequest.RESULT_SUCCESS:
		var reason := _describe_http_result(result)
		request_failed.emit(reason, was_auto)
		return

	var text_body := body.get_string_from_utf8()
	if response_code < 200 or response_code >= 300:
		var short_err := text_body.substr(0, 160).strip_edges()
		var low_err := text_body.to_lower()
		if low_err.contains("image") or low_err.contains("vision") or low_err.contains("mmproj") or low_err.contains("multimodal"):
			request_failed.emit(
				"Model trong LM Studio chưa bật Vision (thiếu file *mmproj*.gguf). Cậu chép file mmproj vào cùng thư mục model rồi reload nhé!",
				was_auto
			)
			return
		request_failed.emit(
			"LM Studio trả lỗi HTTP %d. Hãy kiểm tra đã load model %s chưa. %s"
			% [response_code, memory_manager.get_model_name(), short_err],
			was_auto
		)
		return

	var json := JSON.new()
	if json.parse(text_body) != OK or not (json.data is Dictionary):
		request_failed.emit("Phản hồi JSON từ LM Studio không hợp lệ.", was_auto)
		return

	var data: Dictionary = json.data
	var choices = data.get("choices", [])
	if not (choices is Array) or choices.is_empty():
		request_failed.emit("LM Studio không trả về choices hợp lệ.", was_auto)
		return

	var first = choices[0]
	var message: Dictionary = first.get("message", {}) if first is Dictionary else {}
	var raw_content := String(message.get("content", ""))

	var valid_outfits := outfit_manager.get_available_outfits()
	var parsed := parse_ai_response(raw_content, valid_outfits)
	response_received.emit(parsed, was_auto)


func _describe_http_result(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE:
			return "Chưa kết nối được LM Studio (localhost:1234). Hãy bật Local Server trong LM Studio và load model %s nhé!" % memory_manager.get_model_name()
		HTTPRequest.RESULT_TIMEOUT:
			return "LM Studio phản hồi hơi chậm (hết thời gian chờ). Cậu thử nhắn lại nhé~"
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Kết nối tới LM Studio bị ngắt giữa chừng. Hãy kiểm tra lại server nhé."
		_:
			return "Lỗi kết nối LM Studio (mã %d)." % result


## Bộ parse phản hồi cực kỳ an toàn (static để test headless dễ dàng):
## 1. Xóa sạch khối <think>...</think> (kể cả chưa đóng do cắt token) của Qwen3.5.
## 2. Hỗ trợ cả định dạng JSON lẫn tag [action: ...] [emotion: ...] [outfit: ...].
## 3. Cắt bỏ MỌI tag trước khi trả về text hiển thị trên bong bóng thoại.
static func parse_ai_response(raw_text: String, valid_outfits: PackedStringArray) -> Dictionary:
	var action := "none"
	var emotion := "idle"
	var outfit := "none"
	var cleaned := raw_text

	# 1. Loại bỏ toàn bộ khối <think>...</think>
	var think_closed := RegEx.new()
	if think_closed.compile("(?is)<think>.*?</think>") == OK:
		cleaned = think_closed.sub(cleaned, "", true)

	# Nếu có <think> mở mà chưa đóng (trường hợp chạm max_tokens), cắt từ <think> đến hết
	var think_open_idx := cleaned.to_lower().find("<think>")
	if think_open_idx != -1:
		cleaned = cleaned.substr(0, think_open_idx)

	cleaned = cleaned.strip_edges()

	# 2. Nếu AI trả JSON (có thể bọc trong ```json ... ```)
	var json_candidate := cleaned
	var fence_re := RegEx.new()
	if fence_re.compile("(?is)```(?:json)?\\s*(\\{.*?\\})\\s*```") == OK:
		var fence_m := fence_re.search(cleaned)
		if fence_m != null:
			json_candidate = fence_m.get_string(1).strip_edges()

	if json_candidate.begins_with("{") and json_candidate.ends_with("}"):
		var j := JSON.new()
		if j.parse(json_candidate) == OK and j.data is Dictionary:
			var d: Dictionary = j.data
			action = _normalize_action(String(d.get("action", "none")))
			emotion = _normalize_emotion(String(d.get("emotion", "idle")))
			outfit = _normalize_outfit(String(d.get("outfit", "none")), valid_outfits)
			var msg := String(d.get("text", d.get("message", d.get("reply", "")))).strip_edges()
			msg = _strip_all_tags(msg)
			return {
				"action": action,
				"emotion": emotion,
				"outfit": outfit,
				"text": msg,
				"raw": raw_text,
			}

	# 3. Parse các tag [action: ...], [emotion: ...], [outfit: ...] không phân biệt thứ tự/hoa thường
	var action_re := RegEx.new()
	if action_re.compile("(?i)\\[\\s*action\\s*:\\s*([^\\]]+)\\]") == OK:
		var am := action_re.search(cleaned)
		if am != null:
			action = _normalize_action(am.get_string(1))

	var emotion_re := RegEx.new()
	if emotion_re.compile("(?i)\\[\\s*emotion\\s*:\\s*([^\\]]+)\\]") == OK:
		var em := emotion_re.search(cleaned)
		if em != null:
			emotion = _normalize_emotion(em.get_string(1))

	var outfit_re := RegEx.new()
	if outfit_re.compile("(?i)\\[\\s*outfit\\s*:\\s*([^\\]]+)\\]") == OK:
		var om := outfit_re.search(cleaned)
		if om != null:
			outfit = _normalize_outfit(om.get_string(1), valid_outfits)

	var look_at := ""
	var look_re := RegEx.new()
	if look_re.compile("(?i)\\[\\s*(?:look_at|look)\\s*:\\s*([^\\]]+)\\]") == OK:
		var lm := look_re.search(cleaned)
		if lm != null:
			look_at = lm.get_string(1).strip_edges().to_lower()

	var head_tilt := ""
	var tilt_re := RegEx.new()
	if tilt_re.compile("(?i)\\[\\s*(?:head_tilt|tilt)\\s*:\\s*([^\\]]+)\\]") == OK:
		var tm := tilt_re.search(cleaned)
		if tm != null:
			head_tilt = tm.get_string(1).strip_edges().to_lower()

	# 4. Cắt sạch mọi tag khỏi chuỗi thoại hiển thị
	var display_text := _strip_all_tags(cleaned)

	# Bỏ dấu ngoặc kép thừa bọc toàn câu nếu có
	if display_text.length() >= 2:
		if (display_text.begins_with("\"") and display_text.ends_with("\"")) or (display_text.begins_with("“") and display_text.ends_with("”")):
			display_text = display_text.substr(1, display_text.length() - 2).strip_edges()

	return {
		"action": action,
		"emotion": emotion,
		"outfit": outfit,
		"look_at": look_at,
		"head_tilt": head_tilt,
		"text": display_text,
		"raw": raw_text,
	}


static func _strip_all_tags(s: String) -> String:
	var out := s
	var tag_re := RegEx.new()
	if tag_re.compile("(?i)\\[\\s*(?:action|emotion|outfit|state|mood|look_at|look|head_tilt|tilt)\\s*:\\s*[^\\]]*\\]") == OK:
		out = tag_re.sub(out, "", true)
	# Thu gọn khoảng trắng và dòng trống thừa
	var ws_re := RegEx.new()
	if ws_re.compile("[ \\t]{2,}") == OK:
		out = ws_re.sub(out, " ", true)
	var nl_re := RegEx.new()
	if nl_re.compile("\\n{3,}") == OK:
		out = nl_re.sub(out, "\n\n", true)
	return out.strip_edges()


static func _normalize_action(val: String) -> String:
	var v := val.strip_edges().to_lower()
	if VALID_ACTIONS.has(v):
		return v
	if ACTION_ALIASES.has(v):
		return String(ACTION_ALIASES[v])
	return "none"


static func _normalize_emotion(val: String) -> String:
	var v := val.strip_edges().to_lower()
	if VALID_EMOTIONS.has(v):
		return v
	if EMOTION_ALIASES.has(v):
		return String(EMOTION_ALIASES[v])
	return "idle"


static func _normalize_outfit(val: String, valid_outfits: PackedStringArray) -> String:
	var v := val.strip_edges().to_lower()
	if v == "" or v == "none" or v == "null" or v == "keep":
		return "none"
	for o in valid_outfits:
		if o.to_lower() == v:
			return o
	return "none"
