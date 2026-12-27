class_name VisionManager
extends Node

## Quản lý khả năng "nhìn" hình ảnh & chụp màn hình của Lumia (tương thích Qwen3.5-9B + mmproj):
## - Chụp toàn màn hình Windows 11 trên luồng nền qua `tools/screen_capture.exe` (~0.3s, không giật UI).
## - Hoặc nạp bất kỳ file ảnh (.png, .jpg, .webp, .bmp) người dùng chọn, tự thu gọn <= 896px + nén JPEG base64.
## - Không bao giờ lưu chuỗi base64 khổng lồ vào memory.json.

signal capture_started()
signal image_ready(base64_jpg: String, label: String, pixel_size: Vector2i)
signal capture_failed(reason: String)

const MAX_EDGE_PX := 896
const JPEG_QUALITY := 0.82
const TMP_CAPTURE_PATH := "user://tmp_screen_capture.jpg"

var _is_headless: bool = false
var _capture_exe_path: String = ""
var _worker_thread: Thread
var _is_busy: bool = false

var pending_image_b64: String = ""
var pending_image_label: String = ""
var pending_image_size: Vector2i = Vector2i.ZERO


static func _resolve_tool_path(rel_subpath: String) -> String:
	var external := OS.get_executable_path().get_base_dir().path_join(rel_subpath)
	if FileAccess.file_exists(external):
		return external
	return ProjectSettings.globalize_path("res://" + rel_subpath)


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	_capture_exe_path = _resolve_tool_path("tools/screen_capture.exe")


func _exit_tree() -> void:
	if _worker_thread != null and _worker_thread.is_started():
		_worker_thread.wait_to_finish()


func is_busy() -> bool:
	return _is_busy


func has_pending_image() -> bool:
	return pending_image_b64 != ""


func clear_pending_image() -> void:
	pending_image_b64 = ""
	pending_image_label = ""
	pending_image_size = Vector2i.ZERO


func take_pending_image() -> Dictionary:
	var out := {
		"base64": pending_image_b64,
		"label": pending_image_label,
		"size": pending_image_size,
	}
	clear_pending_image()
	return out


## Chụp màn hình Windows 11 bất đồng bộ ở luồng nền
func capture_screen_async() -> void:
	if _is_busy:
		return
	if _is_headless or OS.get_name() != "Windows":
		capture_failed.emit("Chụp màn hình chỉ hỗ trợ trên Windows desktop.")
		return
	if not FileAccess.file_exists(_capture_exe_path):
		capture_failed.emit("Thiếu công cụ tools/screen_capture.exe.")
		return

	if _worker_thread != null and _worker_thread.is_started():
		_worker_thread.wait_to_finish()
	_is_busy = true
	capture_started.emit()
	var abs_out := ProjectSettings.globalize_path(TMP_CAPTURE_PATH)
	_worker_thread = Thread.new()
	_worker_thread.start(_capture_worker.bind(abs_out))


func _capture_worker(abs_out: String) -> void:
	var output: Array = []
	var code := OS.execute(
		_capture_exe_path,
		PackedStringArray([abs_out, str(MAX_EDGE_PX), str(int(JPEG_QUALITY * 100.0))]),
		output,
		true
	)
	var result: Dictionary = { "ok": false, "reason": "Không chụp được màn hình (mã %d)." % code }
	if code == 0 and FileAccess.file_exists(abs_out):
		var bytes := FileAccess.get_file_as_bytes(abs_out)
		if bytes.size() > 64:
			var w := MAX_EDGE_PX
			var h := int(MAX_EDGE_PX * 9.0 / 16.0)
			if not output.is_empty():
				var j := JSON.new()
				if j.parse(String(output[0]).strip_edges()) == OK and j.data is Dictionary:
					w = int((j.data as Dictionary).get("width", w))
					h = int((j.data as Dictionary).get("height", h))
			result = {
				"ok": true,
				"b64": Marshalls.raw_to_base64(bytes),
				"label": "Ảnh màn hình (%dx%d)" % [w, h],
				"size": Vector2i(w, h),
			}
	call_deferred("_on_capture_finished", result)


func _on_capture_finished(res: Dictionary) -> void:
	_is_busy = false
	if _worker_thread != null and _worker_thread.is_started():
		_worker_thread.wait_to_finish()
	if bool(res.get("ok", false)):
		pending_image_b64 = String(res.get("b64", ""))
		pending_image_label = String(res.get("label", "Ảnh màn hình"))
		pending_image_size = res.get("size", Vector2i.ZERO)
		image_ready.emit(pending_image_b64, pending_image_label, pending_image_size)
	else:
		capture_failed.emit(String(res.get("reason", "Lỗi chụp màn hình.")))


## Nạp một file ảnh cục bộ (.png/.jpg/.webp/.bmp), tự thu gọn <= 896px và nén JPEG base64
func load_image_file(file_path: String) -> bool:
	var encoded := encode_image_file_to_base64(file_path, MAX_EDGE_PX, JPEG_QUALITY)
	if not bool(encoded.get("ok", false)):
		capture_failed.emit(String(encoded.get("reason", "Không đọc được file ảnh.")))
		return false
	pending_image_b64 = String(encoded["b64"])
	pending_image_size = encoded["size"]
	var fname := file_path.get_file()
	pending_image_label = "%s (%dx%d)" % [fname, pending_image_size.x, pending_image_size.y]
	image_ready.emit(pending_image_b64, pending_image_label, pending_image_size)
	return true


## Hàm tĩnh dễ kiểm thử headless: đọc ảnh -> resize tối đa `max_edge` -> JPEG base64
static func encode_image_file_to_base64(file_path: String, max_edge: int = MAX_EDGE_PX, quality: float = JPEG_QUALITY) -> Dictionary:
	var clean_path := file_path.strip_edges()
	if clean_path == "" or not FileAccess.file_exists(clean_path):
		return { "ok": false, "reason": "Không tìm thấy file ảnh: %s" % clean_path }

	var img := Image.new()
	var err := img.load(clean_path)
	if err != OK or img.is_empty():
		return { "ok": false, "reason": "Định dạng ảnh không hợp lệ (hỗ trợ PNG/JPG/WebP/BMP)." }

	var w := img.get_width()
	var h := img.get_height()
	var longest := maxi(w, h)
	if longest > max_edge:
		var scale := float(max_edge) / float(longest)
		w = maxi(1, int(round(float(w) * scale)))
		h = maxi(1, int(round(float(h) * scale)))
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)

	var jpg_buf := img.save_jpg_to_buffer(clampf(quality, 0.4, 0.95))
	if jpg_buf.is_empty():
		return { "ok": false, "reason": "Không thể nén ảnh sang JPEG." }

	return {
		"ok": true,
		"b64": Marshalls.raw_to_base64(jpg_buf),
		"size": Vector2i(w, h),
		"bytes": jpg_buf.size(),
	}
