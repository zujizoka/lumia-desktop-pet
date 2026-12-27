class_name MemoryManager
extends Node

## Quản lý cấu hình nhân vật (user://character_config.json)
## và ký ức bền vững (user://memory.json) cho Lumia.
## Giới hạn số cặp thoại gửi lên API (12 cặp gần nhất) để tiết kiệm RAM trên máy 16GB.

const CONFIG_PATH := "user://character_config.json"
const MEMORY_PATH := "user://memory.json"
const MEMORY_BACKUP_PATH := "user://memory.backup.json"
const MAX_HISTORY_PAIRS := 6  # 6 cặp gần nhất (12 tin) tối ưu tốc độ CPU + kết hợp Forever-Memory
const MAX_STORED_MESSAGES := 120
const MAX_CORE_MEMORIES := 0  # 0 = không giới hạn, không bao giờ tự xóa ký ức dài hạn
const MAX_PINNED_MEMORIES := 15
const BASE_CORE_MEMORY_COUNT := 2

static var _vi_word_re: RegEx = null

const DEFAULT_SYSTEM_PROMPT := "Bạn là Lumia, cô gái chibi 21 tuổi sống trên màn hình máy tính của người dùng. Xưng tớ - gọi cậu, nói chuyện ngắn gọn tự nhiên (1-3 câu), không nịnh hót. Luôn mở đầu bằng đúng 3 tag: [action: idle|walk|run|sit|sleep|stretch|wave|vibe|listen|yawn|dizzy|point_up] [emotion: idle|happy|think|sad|surprised|shy|pout] [outfit: none|casual|pajama|winter]."

var config: Dictionary = {}
var memory: Dictionary = {}


## Khởi tạo hoặc đọc file cấu hình và ký ức từ đĩa
func load_or_init(discovered_outfits: PackedStringArray) -> void:
	_load_config(discovered_outfits)
	_load_memory(discovered_outfits)


func _default_config(discovered_outfits: PackedStringArray) -> Dictionary:
	var outfits_arr: Array = []
	for o in discovered_outfits:
		outfits_arr.append(o)
	return {
		"name": "Lumia",
		"system_prompt": DEFAULT_SYSTEM_PROMPT,
		"api_url": "http://localhost:1234/v1/chat/completions",
		"model_name": "lumia_v3_qwen35_gguf",
		"temperature": 0.75,
		"max_tokens": 250,
		"autonomous_interval_sec": 60,
		"autonomous_min_sec": 45,
		"autonomous_max_sec": 90,
		"autonomous_enabled": true,
		"auto_memory_enabled": true,
		"auto_memory_interval_turns": 6,
		"window_awareness_enabled": true,
		"allow_window_climb": true,
		"allow_cursor_hug": true,
		"allow_cursor_playful_tug": false,
		"allow_desktop_icons": true,
		"do_not_disturb": false,
		"tts_enabled": true,
		"render_mode": "3d",
		"pet_scale": 1.0,
		"available_outfits": outfits_arr,
	}


func _default_memory(discovered_outfits: PackedStringArray) -> Dictionary:
	var initial_outfit := "casual"
	if discovered_outfits.size() > 0 and not discovered_outfits.has("casual"):
		initial_outfit = discovered_outfits[0]
	return {
		"current_outfit": initial_outfit,
		"pinned_memory": [],
		"core_memory": [
			"Lumia là cô gái anime chibi 21 tuổi tóc trắng ngang vai, mắt xanh trời, tính cách ấm áp và hay quan tâm người dùng.",
			"Lumia đang đồng hành cùng người dùng trên màn hình làm việc Windows 11."
		],
		"history": [],
	}


func _load_config(discovered_outfits: PackedStringArray) -> void:
	var defaults := _default_config(discovered_outfits)
	if FileAccess.file_exists(CONFIG_PATH):
		var parsed := _read_json_dict(CONFIG_PATH)
		if not parsed.is_empty():
			# Hợp nhất với mặc định để bổ sung các trường mới nếu thiếu
			config = defaults.duplicate(true)
			for k in parsed.keys():
				config[k] = parsed[k]
			sync_available_outfits(discovered_outfits)
			return
	config = defaults
	save_config()


func _load_memory(discovered_outfits: PackedStringArray) -> void:
	var defaults := _default_memory(discovered_outfits)
	var parsed: Dictionary = {}
	if FileAccess.file_exists(MEMORY_PATH):
		parsed = _read_json_dict(MEMORY_PATH)
	# Nếu file chính bị hỏng do mất điện đột ngột, tự khôi phục từ bản sao lưu memory.backup.json
	if parsed.is_empty() and FileAccess.file_exists(MEMORY_BACKUP_PATH):
		parsed = _read_json_dict(MEMORY_BACKUP_PATH)
	if not parsed.is_empty():
		memory = defaults.duplicate(true)
		for k in parsed.keys():
			memory[k] = parsed[k]
		if not (memory.get("pinned_memory") is Array):
			memory["pinned_memory"] = []
		if not (memory.get("core_memory") is Array):
			memory["core_memory"] = defaults["core_memory"]
		if not (memory.get("history") is Array):
			memory["history"] = []
		var saved_outfit := String(memory.get("current_outfit", ""))
		if discovered_outfits.size() > 0 and not discovered_outfits.has(saved_outfit):
			memory["current_outfit"] = defaults["current_outfit"]
		save_memory()
		return
	memory = defaults
	save_memory()


## Đồng bộ danh sách trang phục tìm thấy từ OutfitManager vào file cấu hình
func sync_available_outfits(outfits: PackedStringArray) -> void:
	var arr: Array = []
	for o in outfits:
		arr.append(o)
	config["available_outfits"] = arr
	save_config()


func save_config() -> bool:
	return _write_json(CONFIG_PATH, config)


func save_memory(also_backup: bool = false) -> bool:
	var ok := _write_json(MEMORY_PATH, memory)
	if ok and also_backup:
		_write_json(MEMORY_BACKUP_PATH, memory)
	return ok


## Getter tiện lợi cho cấu hình API và bộ não tự suy nghĩ
func get_character_name() -> String:
	return String(config.get("name", "Lumia"))


func get_system_prompt() -> String:
	return String(config.get("system_prompt", DEFAULT_SYSTEM_PROMPT))


func get_api_url() -> String:
	return String(config.get("api_url", "http://localhost:1234/v1/chat/completions"))


func get_model_name() -> String:
	return String(config.get("model_name", "qwen3.5-9b"))


func get_temperature() -> float:
	return float(config.get("temperature", 0.75))


func get_max_tokens() -> int:
	return int(config.get("max_tokens", 250))


func is_autonomous_enabled() -> bool:
	return bool(config.get("autonomous_enabled", true))


func is_auto_memory_enabled() -> bool:
	return bool(config.get("auto_memory_enabled", true))


func get_auto_memory_interval_turns() -> int:
	return clampi(int(config.get("auto_memory_interval_turns", 6)), 2, 20)


func is_window_awareness_enabled() -> bool:
	return bool(config.get("window_awareness_enabled", true))


func is_window_climb_enabled() -> bool:
	return bool(config.get("allow_window_climb", true))


func is_cursor_hug_enabled() -> bool:
	return bool(config.get("allow_cursor_hug", true))


func is_cursor_playful_tug_enabled() -> bool:
	# Không bao giờ cho Lumia tự di chuyển con trỏ chuột của người dùng
	return false


func is_desktop_icons_enabled() -> bool:
	return bool(config.get("allow_desktop_icons", true))


func is_do_not_disturb() -> bool:
	return bool(config.get("do_not_disturb", false))


func is_tts_enabled() -> bool:
	return bool(config.get("tts_enabled", true))


## Chế độ hiển thị nhân vật: "3d" hoặc "2d" (mặc định "3d", lưu bền vững trong character_config.json)
func get_render_mode() -> String:
	var raw := String(config.get("render_mode", "3d")).strip_edges().to_lower()
	return "2d" if raw == "2d" else "3d"


## Hệ số thu phóng nhân vật Lumia (0.50 .. 2.20, mặc định 1.0 = 100%)
func get_pet_scale() -> float:
	return clampf(float(config.get("pet_scale", 1.0)), 0.5, 2.2)


func get_core_memory_list() -> Array:
	var combined: Array = []
	var pinned = memory.get("pinned_memory", [])
	if pinned is Array:
		for p in pinned:
			combined.append(p)
	var core = memory.get("core_memory", [])
	if core is Array:
		for c in core:
			combined.append(c)
	return combined


func get_pinned_memory_list() -> Array:
	var pinned = memory.get("pinned_memory", [])
	return pinned if pinned is Array else []


func get_autonomous_range() -> Vector2:
	var base := float(config.get("autonomous_interval_sec", 60.0))
	var min_sec := float(config.get("autonomous_min_sec", clampf(base - 15.0, 15.0, 600.0)))
	var max_sec := float(config.get("autonomous_max_sec", maxf(min_sec, base + 30.0)))
	return Vector2(minf(min_sec, max_sec), maxf(min_sec, max_sec))


## Cập nhật cấu hình trực tiếp từ bảng Cài đặt và lưu ngay xuống user://character_config.json
func apply_settings(new_settings: Dictionary) -> void:
	if new_settings.has("api_url"):
		var url := String(new_settings["api_url"]).strip_edges()
		if url != "":
			config["api_url"] = url
	if new_settings.has("model_name"):
		var model := String(new_settings["model_name"]).strip_edges()
		if model != "":
			config["model_name"] = model
	if new_settings.has("system_prompt"):
		var sp := String(new_settings["system_prompt"]).strip_edges()
		if sp != "":
			config["system_prompt"] = sp
	if new_settings.has("temperature"):
		config["temperature"] = clampf(float(new_settings["temperature"]), 0.1, 1.2)
	if new_settings.has("max_tokens"):
		config["max_tokens"] = clampi(int(new_settings["max_tokens"]), 64, 1024)
	if new_settings.has("autonomous_interval_sec"):
		var interval := clampf(float(new_settings["autonomous_interval_sec"]), 15.0, 600.0)
		config["autonomous_interval_sec"] = int(interval)
		config["autonomous_min_sec"] = int(maxf(15.0, interval - 15.0))
		config["autonomous_max_sec"] = int(interval + 30.0)
	if new_settings.has("autonomous_enabled"):
		config["autonomous_enabled"] = bool(new_settings["autonomous_enabled"])
	if new_settings.has("auto_memory_enabled"):
		config["auto_memory_enabled"] = bool(new_settings["auto_memory_enabled"])
	if new_settings.has("window_awareness_enabled"):
		config["window_awareness_enabled"] = bool(new_settings["window_awareness_enabled"])
	if new_settings.has("allow_window_climb"):
		config["allow_window_climb"] = bool(new_settings["allow_window_climb"])
	if new_settings.has("allow_cursor_hug"):
		config["allow_cursor_hug"] = bool(new_settings["allow_cursor_hug"])
	if new_settings.has("allow_cursor_playful_tug"):
		config["allow_cursor_playful_tug"] = false
	if new_settings.has("allow_desktop_icons"):
		config["allow_desktop_icons"] = bool(new_settings["allow_desktop_icons"])
	if new_settings.has("do_not_disturb"):
		config["do_not_disturb"] = bool(new_settings["do_not_disturb"])
	if new_settings.has("tts_enabled"):
		config["tts_enabled"] = bool(new_settings["tts_enabled"])
	if new_settings.has("render_mode"):
		var rm := String(new_settings["render_mode"]).strip_edges().to_lower()
		config["render_mode"] = "2d" if rm == "2d" else "3d"
	if new_settings.has("pet_scale"):
		config["pet_scale"] = snappedf(clampf(float(new_settings["pet_scale"]), 0.5, 2.2), 0.01)
	save_config()


## Xóa lịch sử chat tạm (reset ngữ cảnh cuộc trò chuyện), GIỮ NGUYÊN core_memory và current_outfit
func clear_temp_history() -> void:
	memory["history"] = []
	save_memory()


## Lấy tối đa `limit` tin nhắn gần nhất để hiển thị lên vùng lịch sử ngắn trên FloatingChatBar
func get_recent_display_messages(limit: int = 10) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var history: Array = memory.get("history", [])
	var start_idx := maxi(0, history.size() - maxi(1, limit))
	for i in range(start_idx, history.size()):
		var item = history[i]
		if item is Dictionary:
			var r := String(item.get("role", ""))
			var c := String(item.get("content", "")).strip_edges()
			if (r == "user" or r == "assistant") and c != "":
				out.append({ "role": r, "content": c })
	return out


func get_current_outfit() -> String:
	return String(memory.get("current_outfit", "casual"))


func set_current_outfit(outfit_name: String) -> void:
	memory["current_outfit"] = outfit_name
	save_memory()


## Thêm một tin nhắn vào lịch sử chat và tự lưu:
## - `content`: văn bản sạch (đã cắt tag) để hiển thị trên UI lịch sử.
## - `api_content`: (tuỳ chọn) chuỗi có đủ 3 tag [action] [emotion] [outfit] để gửi lên API
##   giúp Qwen3.5-9B luôn giữ đúng định dạng tag ở các lượt hội thoại sâu.
func add_chat_message(role: String, content: String, api_content: String = "") -> void:
	var clean := content.strip_edges()
	if clean == "":
		return
	var entry: Dictionary = {
		"role": role,
		"content": clean,
		"timestamp": Time.get_datetime_string_from_system(),
	}
	var clean_api := api_content.strip_edges()
	if clean_api != "" and clean_api != clean:
		entry["api_content"] = clean_api
	var history: Array = memory.get("history", [])
	history.append(entry)
	# Giới hạn dung lượng file trên đĩa
	while history.size() > MAX_STORED_MESSAGES:
		history.pop_front()
	memory["history"] = history
	save_memory()


## Lấy tối đa MAX_HISTORY_PAIRS cặp thoại gần nhất (<= 12 message) đúng chuẩn OpenAI API.
## - Ưu tiên `api_content` (giữ nguyên 3 tag cho assistant) để model không bị trôi định dạng.
## - Tự lọc gộp các tin nhắn `user` bị treo không có phản hồi do timeout cũ để giữ chuẩn luân phiên ChatML.
func get_recent_api_messages() -> Array[Dictionary]:
	var cleaned: Array[Dictionary] = []
	var history: Array = memory.get("history", [])
	for item in history:
		if item is Dictionary:
			var r := String(item.get("role", ""))
			var api_c := String(item.get("api_content", "")).strip_edges()
			var c := api_c if api_c != "" else String(item.get("content", "")).strip_edges()
			if (r == "user" or r == "assistant") and c != "":
				# Nếu 2 tin nhắn user liên tiếp (do lượt trước bị timeout chưa có reply), giữ tin mới hơn
				if r == "user" and not cleaned.is_empty() and String(cleaned[cleaned.size() - 1]["role"]) == "user":
					cleaned[cleaned.size() - 1] = { "role": r, "content": c }
				else:
					cleaned.append({ "role": r, "content": c })
	var max_msgs := MAX_HISTORY_PAIRS * 2
	if cleaned.size() <= max_msgs:
		return cleaned
	return cleaned.slice(cleaned.size() - max_msgs, cleaned.size())


## Ghim vĩnh viễn 1 ký ức tối quan trọng (tên, sinh nhật, gia đình, dị ứng, điều cậu dặn đừng quên...)
## Không bao giờ bị xoay vòng xóa và luôn được nạp vào prompt mỗi lần trò chuyện.
func add_pinned_memory(fact: String) -> bool:
	var clean := _sanitize_core_fact(fact)
	if clean == "":
		return false
	var pinned: Array = memory.get("pinned_memory", [])
	if _is_duplicate_core_fact(clean, pinned):
		return false
	if pinned.size() >= MAX_PINNED_MEMORIES:
		# Nếu vượt 15 mục ghim, đẩy xuống kho dài hạn 500 mục thay vì xóa mất!
		return add_core_memory(clean)
	pinned.append(clean)
	memory["pinned_memory"] = pinned
	save_memory(true)
	return true


## Thêm 1 ghi chú ký ức dài hạn (tối đa 500 mục, lọc trùng gần giống, tự sao lưu backup).
## Nếu `force_pin` hoặc sự kiện mang tính định danh cốt lõi -> tự động ghim vào `pinned_memory` vĩnh viễn!
func add_core_memory(fact: String, force_pin: bool = false) -> bool:
	var clean := _sanitize_core_fact(fact)
	if clean == "":
		return false
	var pinned: Array = memory.get("pinned_memory", [])
	if _is_duplicate_core_fact(clean, pinned):
		return false
	if force_pin or is_pinned_worthy_fact(clean):
		if pinned.size() < MAX_PINNED_MEMORIES:
			pinned.append(clean)
			memory["pinned_memory"] = pinned
			save_memory(true)
			return true
	var core: Array = memory.get("core_memory", [])
	if _is_duplicate_core_fact(clean, core):
		return false
	core.append(clean)
	# Nếu MAX_CORE_MEMORIES == 0 -> lưu không giới hạn, không bao giờ tự xóa ký ức cũ
	if MAX_CORE_MEMORIES > 0:
		while core.size() > MAX_CORE_MEMORIES:
			if core.size() > BASE_CORE_MEMORY_COUNT:
				core.remove_at(BASE_CORE_MEMORY_COUNT)
			else:
				core.pop_front()
	memory["core_memory"] = core
	save_memory(true)
	return true


func get_core_memory_block() -> String:
	var lines: Array[String] = []
	var pinned: Array = memory.get("pinned_memory", [])
	var core: Array = memory.get("core_memory", [])
	var base_n := mini(BASE_CORE_MEMORY_COUNT, core.size())
	for i in range(base_n):
		lines.append("- %s" % String(core[i]))
	for p in pinned:
		lines.append("- %s" % String(p))
	for i in range(base_n, core.size()):
		lines.append("- %s" % String(core[i]))
	return "\n".join(lines)


## Xây dựng khối ký ức tối ưu token (không bao giờ quên thông tin ghim, không bao giờ chậm máy):
## 1. Luôn giữ 2 dòng thân phận gốc của Lumia.
## 2. Luôn giữ TOÀN BỘ `pinned_memory` (tên, sinh nhật, gia đình, sở thích cốt lõi...).
## 3. Từ tối đa 500 ký ức dài hạn trong `core_memory`, chọn top `max_items` (mặc định 8) liên quan nhất tới `query_text`.
func get_relevant_core_memory_block(query_text: String = "", max_items: int = 8) -> String:
	var core: Array = memory.get("core_memory", [])
	var pinned: Array = memory.get("pinned_memory", [])
	if core.is_empty() and pinned.is_empty():
		return ""

	var selected: Array[String] = []
	var base_n := mini(BASE_CORE_MEMORY_COUNT, core.size())
	for i in range(base_n):
		selected.append(String(core[i]))
	for p in pinned:
		selected.append(String(p))

	var extra_count := maxi(0, core.size() - base_n)
	if extra_count > 0:
		if extra_count <= max_items:
			for idx in range(base_n, core.size()):
				selected.append(String(core[idx]))
		else:
			var q_tokens := _tokenize_vi(query_text)
			var scored: Array[Dictionary] = []
			for idx in range(base_n, core.size()):
				var f := String(core[idx])
				var f_tokens := _tokenize_vi(f)
				var overlap := 0
				for tok in q_tokens:
					if f_tokens.has(tok):
						overlap += 1
				var recency := float(idx - base_n + 1) / float(extra_count)
				scored.append({
					"idx": idx,
					"fact": f,
					"score": float(overlap) * 2.5 + recency,
				})
			scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return float(a["score"]) > float(b["score"])
			)
			var picked: Array[Dictionary] = scored.slice(0, mini(max_items, scored.size()))
			picked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a["idx"]) < int(b["idx"])
			)
			for item in picked:
				selected.append(String(item["fact"]))

	var lines: Array[String] = []
	for s in selected:
		lines.append("- %s" % s)
	return "\n".join(lines)


## Nhận diện sự kiện định danh vĩnh viễn đáng tự động ghim vào `pinned_memory`
static func is_pinned_worthy_fact(fact: String) -> bool:
	var fl := fact.strip_edges().to_lower()
	for kw in [
		"cậu tên", "tên là", "sinh nhật", "quê ở", "sống ở",
		"dị ứng", "không ăn được", "nuôi một", "nuôi bé",
		"làm nghề", "học ngành", "đang học ngành",
	]:
		if fl.contains(kw):
			return true
	return false


## Phát hiện yêu cầu ghi nhớ bắt buộc từ người dùng ("đừng quên", "nhớ kỹ", "ghi nhớ vĩnh viễn")
static func has_explicit_pin_request(user_text: String) -> bool:
	var tl := user_text.strip_edges().to_lower()
	for kw in ["đừng quên", "nhớ kỹ", "ghi nhớ", "nhớ mãi", "nhớ suốt", "nhớ giúp tớ"]:
		if tl.contains(kw):
			return true
	return false


## Phát hiện tin nhắn có tín hiệu thông tin cá nhân rõ rệt để kích hoạt Auto-Memory sớm
static func has_personal_memory_trigger(user_text: String) -> bool:
	var tl := user_text.strip_edges().to_lower()
	if tl.length() < 8:
		return false
	if has_explicit_pin_request(tl):
		return true
	for kw in [
		"tớ tên", "tên tớ là", "gọi tớ là", "tớ làm nghề", "tớ đang học",
		"tớ học ngành", "tớ thích", "tớ ghét", "món tủ của tớ", "sinh nhật tớ",
		"cậu nhớ nhé", "tớ sống ở", "tớ đang làm dự án",
		"tớ nuôi", "quê tớ ở", "công việc của tớ", "deadline của tớ", "dị ứng",
	]:
		if tl.contains(kw):
			return true
	return false


static func _sanitize_core_fact(raw: String) -> String:
	var s := raw.strip_edges()
	while s.begins_with("-") or s.begins_with("*") or s.begins_with("•"):
		s = s.substr(1).strip_edges()
	if s.length() < 8 or s.length() > 160:
		return ""
	var low := s.to_lower()
	if low.contains("[action:") or low.contains("[emotion:") or low.contains("<think>"):
		return ""
	return s


static func _is_duplicate_core_fact(candidate: String, existing: Array) -> bool:
	var cand_low := candidate.to_lower()
	var cand_toks := _tokenize_vi(candidate)
	for item in existing:
		var ex := String(item).strip_edges()
		var ex_low := ex.to_lower()
		if ex_low == cand_low or ex_low.contains(cand_low) or cand_low.contains(ex_low):
			return true
		var ex_toks := _tokenize_vi(ex)
		if cand_toks.is_empty() or ex_toks.is_empty():
			continue
		var inter := 0
		for t in cand_toks:
			if ex_toks.has(t):
				inter += 1
		var union_sz := cand_toks.size() + ex_toks.size() - inter
		if union_sz > 0 and (float(inter) / float(union_sz)) >= 0.72:
			return true
	return false


static func _tokenize_vi(s: String) -> Dictionary:
	var tokens: Dictionary = {}
	if _vi_word_re == null:
		_vi_word_re = RegEx.new()
		_vi_word_re.compile("[\\p{L}\\p{N}]{2,}")
	for m in _vi_word_re.search_all(s.to_lower()):
		var w := m.get_string()
		if not (w in ["của", "với", "cho", "những", "đang", "một", "các", "trong", "này", "kia", "rất", "hay", "là", "và", "thì", "cậu", "tớ"]):
			tokens[w] = true
	return tokens


func _read_json_dict(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		push_warning("MemoryManager: Lỗi parse JSON tại %s: %s" % [path, json.get_error_message()])
		return {}
	if json.data is Dictionary:
		return json.data
	return {}


func _write_json(path: String, data: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("MemoryManager: Không thể ghi file %s" % path)
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true
