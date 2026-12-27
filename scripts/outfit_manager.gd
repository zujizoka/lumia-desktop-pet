class_name OutfitManager
extends Node

## Quản lý trang phục động cho Lumia.
## Tự động quét mọi thư mục con trong `res://assets/outfits/<ten_outfit>/`
## để khi người dùng thêm bộ quần áo mới, ứng dụng tự nhận diện ngay.

signal outfits_reloaded(outfits: PackedStringArray)
signal outfit_changed(outfit_name: String)

const OUTFITS_ROOT := "res://assets/outfits"
const KNOWN_POSES: PackedStringArray = [
	"idle", "happy", "think", "sad", "surprised",
	"walk_1", "walk_2", "sit", "sleep", "stretch", "wave"
]

const FRAME_SIZE := 320

const ANIMATION_NAMES: PackedStringArray = [
	"idle", "happy", "think", "sad", "surprised", "talk", "shy", "pout",
	"walk", "run", "drag", "fall", "dizzy",
	"sit", "sleep", "stretch", "wave", "vibe", "listen", "yawn",
]

# Bảng dự phòng thông minh cho chế độ 2D ảnh tĩnh:
# ánh xạ toàn bộ trạng thái về đúng ảnh PNG tĩnh gốc của bộ đồ đó rồi về idle.png.
const POSE_FALLBACKS: Dictionary = {
	"walk": ["walk_1", "idle"],
	"walk_2": ["walk_1", "idle"],
	"run": ["walk_1", "idle"],
	"drag": ["surprised", "idle"],
	"fall": ["surprised", "idle"],
	"dizzy": ["surprised", "sad", "idle"],
	"talk": ["happy", "idle"],
	"shy": ["happy", "idle"],
	"pout": ["sad", "idle"],
	"vibe": ["happy", "idle"],
	"listen": ["think", "idle"],
	"yawn": ["stretch", "sleep", "idle"],
	"stretch": ["happy", "idle"],
	"wave": ["happy", "idle"],
	"sleep": ["sit", "idle"],
	"fly": ["happy", "surprised", "idle"],
	"jump": ["happy", "surprised", "idle"],
}

# Tên tiếng Việt thân thiện cho các bộ đồ mặc định (bộ đồ mới tự sinh tên theo thư mục)
const OUTFIT_DISPLAY_NAMES: Dictionary = {
	"casual": "Thường ngày (casual)",
	"pajama": "Đồ ngủ (pajama)",
	"winter": "Đồ đông (winter)",
}

# Câu phản ứng dễ thương khi Lumia đổi sang từng bộ trang phục
const OUTFIT_REACTION_LINES: Dictionary = {
	"casual": "Bộ đồ thường ngày này thoải mái ghê~",
	"pajama": "Đồ ngủ này êm ghê~ mặc vô chỉ muốn nghỉ ngơi thôi!",
	"winter": "Trời lạnh mặc áo khoác với khăn choàng ấm quá đi!",
}

var current_outfit: String = "casual"
var _available_outfits: PackedStringArray = PackedStringArray()
# Bộ nhớ đệm texture theo dạng: _cache[outfit_name][pose_name] = Texture2D
var _cache: Dictionary = {}
# Bộ nhớ đệm SpriteFrames động cho AnimatedSprite2D: _frames_cache[outfit_name] = SpriteFrames
var _frames_cache: Dictionary = {}


func _ready() -> void:
	refresh_outfits()


## Thư mục tùy chỉnh bên cạnh file .exe khi xuất bản độc lập (cho phép người dùng tự thêm outfit ngoài .pck)
static func _get_external_outfits_root() -> String:
	return OS.get_executable_path().get_base_dir().path_join("assets/outfits")


## Quét lại toàn bộ thư mục con hợp lệ (có ít nhất ảnh idle.png) trong res://assets/outfits/ và thư mục ngoài cạnh .exe
func refresh_outfits() -> PackedStringArray:
	var found: Array[String] = []
	var dir := DirAccess.open(OUTFITS_ROOT)
	if dir == null:
		# Thử dùng đường dẫn thực tế nếu chạy từ filesystem ngoài
		var abs_root := ProjectSettings.globalize_path(OUTFITS_ROOT)
		dir = DirAccess.open(abs_root)

	if dir != null:
		dir.list_dir_begin()
		var entry := dir.get_next()
		while entry != "":
			if dir.current_is_dir() and not entry.begins_with("."):
				var idle_path := "%s/%s/idle.png" % [OUTFITS_ROOT, entry]
				if _file_exists(idle_path) and not found.has(entry):
					found.append(entry)
			entry = dir.get_next()
		dir.list_dir_end()

	# Hỗ trợ quét thêm thư mục assets/outfits/ đặt cạnh file .exe sau khi build Release
	var ext_root := _get_external_outfits_root()
	if DirAccess.dir_exists_absolute(ext_root):
		var ext_dir := DirAccess.open(ext_root)
		if ext_dir != null:
			ext_dir.list_dir_begin()
			var e2 := ext_dir.get_next()
			while e2 != "":
				if ext_dir.current_is_dir() and not e2.begins_with("."):
					var idle_ext := ext_root.path_join(e2).path_join("idle.png")
					if FileAccess.file_exists(idle_ext) and not found.has(e2):
						found.append(e2)
				e2 = ext_dir.get_next()
			ext_dir.list_dir_end()

	# Sắp xếp ưu tiên "casual" đứng đầu, sau đó theo bảng chữ cái
	found.sort_custom(func(a: String, b: String) -> bool:
		if a.to_lower() == "casual":
			return true
		if b.to_lower() == "casual":
			return false
		return a.to_lower() < b.to_lower()
	)

	_available_outfits = PackedStringArray(found)
	# Xóa cache của những bộ đồ không còn tồn tại
	for cached_key in _cache.keys():
		if not found.has(cached_key):
			_cache.erase(cached_key)
	for f_key in _frames_cache.keys():
		if not found.has(f_key):
			_frames_cache.erase(f_key)

	# Đảm bảo current_outfit luôn hợp lệ
	if _available_outfits.size() > 0:
		var resolved := resolve_outfit_name(current_outfit)
		if resolved == "":
			current_outfit = _available_outfits[0]
		else:
			current_outfit = resolved

	outfits_reloaded.emit(_available_outfits)
	return _available_outfits


## Trả về danh sách tên các bộ trang phục hiện có
func get_available_outfits() -> PackedStringArray:
	return _available_outfits.duplicate()


## Tìm tên thư mục outfit khớp không phân biệt hoa/thường; trả về "" nếu không có
func resolve_outfit_name(outfit_name: String) -> String:
	var needle := outfit_name.strip_edges().to_lower()
	if needle == "" or needle == "none":
		return ""
	for name in _available_outfits:
		if name.to_lower() == needle:
			return name
	return ""


## Kiểm tra xem outfit có tồn tại hay không
func has_outfit(outfit_name: String) -> bool:
	return resolve_outfit_name(outfit_name) != ""


## Chuyển sang bộ trang phục mới và nạp trước toàn bộ pose của bộ đó
func set_outfit(outfit_name: String) -> bool:
	var resolved := resolve_outfit_name(outfit_name)
	if resolved == "":
		return false
	var changed := resolved != current_outfit
	current_outfit = resolved
	_preload_outfit(resolved)
	if changed:
		outfit_changed.emit(current_outfit)
	return true


## Kiểm tra xem outfit hiện tại có file ảnh riêng đúng tên pose (không qua fallback) hay không
func has_exact_pose(pose_name: String, outfit_override: String = "") -> bool:
	var target_outfit := current_outfit
	if outfit_override != "":
		var resolved := resolve_outfit_name(outfit_override)
		if resolved != "":
			target_outfit = resolved
	if target_outfit == "":
		return false
	var clean_pose := pose_name.strip_edges().to_lower()
	return _file_exists("%s/%s/%s.png" % [OUTFITS_ROOT, target_outfit, clean_pose])


## Lấy Texture2D của một pose thuộc outfit hiện tại (hoặc outfit chỉ định).
## Nếu thư mục outfit thiếu pose phụ, tự fallback thông minh theo POSE_FALLBACKS rồi về idle.png.
func get_pose_texture(pose_name: String, outfit_override: String = "") -> Texture2D:
	var target_outfit := current_outfit
	if outfit_override != "":
		var resolved := resolve_outfit_name(outfit_override)
		if resolved != "":
			target_outfit = resolved
	if target_outfit == "":
		return null

	if not _cache.has(target_outfit):
		_cache[target_outfit] = {}

	var outfit_cache: Dictionary = _cache[target_outfit]
	var clean_pose := pose_name.strip_edges().to_lower()
	if outfit_cache.has(clean_pose):
		return outfit_cache[clean_pose]

	var pose_path := "%s/%s/%s.png" % [OUTFITS_ROOT, target_outfit, clean_pose]
	var tex := _load_texture(pose_path)
	if tex != null:
		outfit_cache[clean_pose] = tex
		return tex

	# Fallback thông minh theo thứ tự ưu tiên (ví dụ: walk_2 -> walk_1 -> idle)
	if POSE_FALLBACKS.has(clean_pose):
		var chain: Array = POSE_FALLBACKS[clean_pose]
		for fb_pose in chain:
			var fb_name := String(fb_pose)
			if fb_name == clean_pose:
				continue
			if has_exact_pose(fb_name, target_outfit):
				return get_pose_texture(fb_name, target_outfit)

	# Fallback cuối cùng về idle
	if clean_pose != "idle":
		return get_pose_texture("idle", target_outfit)
	return null


## Lấy ảnh xem trước (idle.png) cho giao diện Tủ đồ (Wardrobe)
func get_preview_texture(outfit_name: String) -> Texture2D:
	var resolved := resolve_outfit_name(outfit_name)
	if resolved == "":
		return null
	return get_pose_texture("idle", resolved)


## Trả về tên tiếng Việt thân thiện cho từng bộ trang phục (hỗ trợ cả thư mục mới thêm)
static func get_outfit_display_name(outfit_name: String) -> String:
	var key := outfit_name.strip_edges().to_lower()
	if OUTFIT_DISPLAY_NAMES.has(key):
		return String(OUTFIT_DISPLAY_NAMES[key])
	return "%s (%s)" % [outfit_name.capitalize(), outfit_name]


## Trả về 1 câu phản ứng vui vẻ ngắn gọn khi Lumia thay sang bộ trang phục mới
static func get_outfit_reaction_line(outfit_name: String) -> String:
	var key := outfit_name.strip_edges().to_lower()
	if OUTFIT_REACTION_LINES.has(key):
		return String(OUTFIT_REACTION_LINES[key])
	return "Tớ vừa đổi sang bộ %s rồi nè! Trông dễ thương chứ?" % outfit_name


## Làm mới cache ảnh và SpriteFrames cho tất cả outfit
func clear_cache() -> void:
	_cache.clear()
	_frames_cache.clear()


## Dựng SpriteFrames ở chế độ 2D ảnh tĩnh: mỗi trạng thái/biểu cảm dùng đúng 1 ảnh PNG gốc
## (không nạp sprite-sheet animation, không lặp khung hình, hình ảnh luôn sắc nét).
func build_sprite_frames(outfit_name: String = "") -> SpriteFrames:
	var target_outfit := current_outfit
	if outfit_name != "":
		var resolved := resolve_outfit_name(outfit_name)
		if resolved != "":
			target_outfit = resolved
	if target_outfit == "":
		return SpriteFrames.new()

	if _frames_cache.has(target_outfit):
		return _frames_cache[target_outfit]

	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")

	for anim in ANIMATION_NAMES:
		var static_tex := get_pose_texture(anim, target_outfit)
		if static_tex == null:
			continue
		sf.add_animation(anim)
		sf.set_animation_loop(anim, false)
		sf.set_animation_speed(anim, 1.0)
		sf.add_frame(anim, static_tex)

	_frames_cache[target_outfit] = sf
	return sf


## Trả về số frame thực tế của một pose trong SpriteFrames (luôn là 1 ở chế độ 2D tĩnh)
func get_animation_frame_count(anim_name: String, outfit_override: String = "") -> int:
	var sf := build_sprite_frames(outfit_override)
	if sf.has_animation(anim_name):
		return sf.get_frame_count(anim_name)
	return 0


func _preload_outfit(outfit_name: String) -> void:
	for pose in KNOWN_POSES:
		get_pose_texture(pose, outfit_name)


func _resolve_external_path(res_path: String) -> String:
	if res_path.begins_with(OUTFITS_ROOT + "/"):
		var rel := res_path.substr((OUTFITS_ROOT + "/").length())
		var ext := _get_external_outfits_root().path_join(rel)
		if FileAccess.file_exists(ext):
			return ext
	return ""


func _file_exists(res_path: String) -> bool:
	if ResourceLoader.exists(res_path):
		return true
	if _resolve_external_path(res_path) != "":
		return true
	var abs_path := ProjectSettings.globalize_path(res_path)
	return FileAccess.file_exists(abs_path)


## Ưu tiên ResourceLoader (khi đã import trong Godot / nằm trong .pck).
## Nếu là thư mục quần áo mới thêm vào lúc runtime chưa import (hoặc cạnh file .exe), tự nạp trực tiếp qua Image.
func _load_texture(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded := ResourceLoader.load(res_path)
		if loaded is Texture2D:
			return loaded

	var ext_path := _resolve_external_path(res_path)
	if ext_path != "":
		var img_ext := Image.load_from_file(ext_path)
		if img_ext != null and not img_ext.is_empty():
			return ImageTexture.create_from_image(img_ext)

	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null
