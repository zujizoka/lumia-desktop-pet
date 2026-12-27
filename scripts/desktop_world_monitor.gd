class_name DesktopWorldMonitor
extends Node

## Cảm biến không gian màn hình Windows 11 theo thời gian thực (~12 Hz qua UDP cục bộ):
## - Chạy tiến trình nền siêu nhẹ `res://tools/desktop_sensor.exe` (Win32 DWM + Microsoft UI Automation).
## - Tự tắt sạch cùng Godot (theo parent PID + gói tin `quit`) -> không bao giờ để lại tiến trình mồ côi.
## - Tính toán chính xác các "mép cửa sổ đứng được" (trừ phần bị cửa sổ Z cao hơn che khuất),
##   tọa độ con trỏ chuột toàn cục, trạng thái game/video toàn màn hình và các icon thư mục lộ trên Desktop.

signal snapshot_updated()

const MIN_LEDGE_WIDTH := 96.0
const MIN_LEDGE_TOP_Y := 115.0
const LEDGE_EDGE_PAD := 26.0
const NUDGE_COOLDOWN_SEC := 0.045

var enabled: bool = true
var window_origin: Vector2 = Vector2.ZERO
var usable_size: Vector2 = Vector2(1920, 1032)

var cursor_pos: Vector2 = Vector2.ZERO
var cursor_vel: Vector2 = Vector2.ZERO
var cursor_lmb_down: bool = false
var cursor_rmb_down: bool = false
var user_key_active: bool = false
var fullscreen_busy: bool = false
var has_live_cursor: bool = false

# Mảng cửa sổ theo thứ tự Z (0 = trên cùng): [{hwnd, process, title, rect: Rect2, z, is_maximized, is_fullscreen, is_active}]
var windows: Array[Dictionary] = []
# Các đoạn mép trên cửa sổ lộ thiên có thể đứng/đi/ngồi: [{kind:"window", hwnd, title, process, y, min_x, max_x, rect}]
var walkable_ledges: Array[Dictionary] = []
# Tất cả icon ngoài Desktop lấy qua Microsoft UIA: [{name, rect: Rect2}]
var all_desktop_icons: Array[Dictionary] = []
# Icon ngoài Desktop hiện KHÔNG bị cửa sổ nào che khuất
var visible_desktop_icons: Array[Dictionary] = []

var _is_headless: bool = false
var _udp: PacketPeerUDP
var _cmd_udp: PacketPeerUDP
var _recv_port: int = 0
var _cmd_port: int = 0
var _daemon_pid: int = -1
var _last_cursor_sample_sec: float = 0.0
var _last_nudge_sec: float = 0.0
var _native_clickthrough_state: int = -1


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	if not _is_headless and OS.get_name() == "Windows":
		_start_daemon()


func _exit_tree() -> void:
	_stop_daemon()


func set_screen_bounds(origin: Vector2, size_px: Vector2) -> void:
	window_origin = origin
	usable_size = size_px
	_rebuild_surfaces()


func set_enabled(is_enabled: bool) -> void:
	enabled = is_enabled
	if not enabled:
		walkable_ledges.clear()
		visible_desktop_icons.clear()


static func _resolve_tool_path(rel_subpath: String) -> String:
	var external := OS.get_executable_path().get_base_dir().path_join(rel_subpath)
	if FileAccess.file_exists(external):
		return external
	return ProjectSettings.globalize_path("res://" + rel_subpath)


func _start_daemon() -> void:
	var exe_path := _resolve_tool_path("tools/desktop_sensor.exe")
	if not FileAccess.file_exists(exe_path):
		push_warning("DesktopWorldMonitor: Không tìm thấy %s" % exe_path)
		return

	_udp = PacketPeerUDP.new()
	if _udp.bind(0, "127.0.0.1") != OK:
		push_warning("DesktopWorldMonitor: Không thể mở cổng UDP cục bộ.")
		_udp = null
		return
	_recv_port = _udp.get_local_port()

	# Chọn cổng lệnh riêng (nhường OS kiểm tra rảnh bằng bind tạm rồi đóng ngay)
	var probe := PacketPeerUDP.new()
	if probe.bind(0, "127.0.0.1") == OK:
		_cmd_port = probe.get_local_port()
		probe.close()
	else:
		_cmd_port = _recv_port + 1

	_cmd_udp = PacketPeerUDP.new()
	_cmd_udp.set_dest_address("127.0.0.1", _cmd_port)

	var pet_hwnd := DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE)
	var args := PackedStringArray([
		"--port", str(_recv_port),
		"--cmd-port", str(_cmd_port),
		"--parent-pid", str(OS.get_process_id()),
		"--pet-hwnd", str(pet_hwnd),
		"--interval", "80",
	])
	_daemon_pid = OS.create_process(exe_path, args, false)
	_native_clickthrough_state = -1


## Kiểm tra chế độ xuyên chuột Win32 WS_EX_LAYERED | WS_EX_TRANSPARENT (0 cắt hình, 0 nhòe, 0 SetWindowRgn!)
func is_native_clickthrough_ready() -> bool:
	return (not _is_headless) and OS.get_name() == "Windows" and _cmd_udp != null and _daemon_pid > 0


## Bật/tắt xuyên chuột Win32 thuần qua cờ WS_EX_TRANSPARENT (chỉ gửi gói tin khi trạng thái thực sự đổi!)
func set_window_clickthrough(hwnd: int, clickthrough: bool, force: bool = false) -> bool:
	if not is_native_clickthrough_ready() or hwnd == 0:
		return false
	var target_state := 1 if clickthrough else 0
	if not force and target_state == _native_clickthrough_state:
		return false
	_native_clickthrough_state = target_state
	_cmd_udp.put_packet(("clickthrough %d %d" % [hwnd, target_state]).to_utf8_buffer())
	return true


func _stop_daemon() -> void:
	if _cmd_udp != null and _cmd_port > 0:
		_cmd_udp.put_packet("quit".to_utf8_buffer())
		_cmd_udp.close()
		_cmd_udp = null
	if _udp != null:
		_udp.close()
		_udp = null
	if _daemon_pid > 0 and OS.is_process_running(_daemon_pid):
		OS.kill(_daemon_pid)
	_daemon_pid = -1


func _process(delta: float) -> void:
	if not enabled:
		return

	# Đọc trực tiếp tọa độ chuột Win32 ở tốc độ 60 FPS gốc của Godot (0ms độ trễ, mượt tuyệt đối không giật 12Hz!)
	if not _is_headless and OS.get_name() == "Windows":
		var dt := clampf(delta, 0.004, 0.05)
		var raw_pt := Vector2(DisplayServer.mouse_get_position()) - window_origin
		if has_live_cursor:
			var inst_vel := (raw_pt - cursor_pos) / dt
			cursor_vel = cursor_vel.lerp(inst_vel, minf(1.0, dt * 18.0))
		else:
			cursor_vel = Vector2.ZERO
		cursor_pos = raw_pt
		has_live_cursor = true

	if _udp == null:
		return
	# Chỉ lấy gói tin mới nhất trong hàng đợi để luôn đồng bộ thời gian thực (0 độ trễ)
	var latest_raw := ""
	var guard := 0
	while _udp.get_available_packet_count() > 0 and guard < 32:
		var pkt := _udp.get_packet()
		if not pkt.is_empty():
			latest_raw = pkt.get_string_from_utf8()
		guard += 1
	if latest_raw != "":
		var j := JSON.new()
		if j.parse(latest_raw) == OK and j.data is Dictionary:
			apply_snapshot(j.data)


## Nạp 1 gói snapshot JSON (tách public để kiểm thử headless 100% ổn định!)
func apply_snapshot(data: Dictionary) -> void:
	if not enabled:
		return

	# 1. Con trỏ chuột toàn cục + vận tốc thực (chỉ ghi đè tọa độ khi headless/chưa có nguồn 60 FPS gốc)
	var c = data.get("c", null)
	if c is Dictionary:
		if _is_headless or OS.get_name() != "Windows" or not has_live_cursor:
			var raw_pt := Vector2(float(c.get("x", 0.0)), float(c.get("y", 0.0))) - window_origin
			var now_sec := Time.get_ticks_msec() / 1000.0
			if has_live_cursor and _last_cursor_sample_sec > 0.0:
				var dt := maxf(0.015, now_sec - _last_cursor_sample_sec)
				cursor_vel = (raw_pt - cursor_pos) / dt
			else:
				cursor_vel = Vector2.ZERO
			cursor_pos = raw_pt
			_last_cursor_sample_sec = now_sec
			has_live_cursor = true
		cursor_lmb_down = bool(c.get("l", false))
		cursor_rmb_down = bool(c.get("r", false))
		user_key_active = bool(c.get("k", false))

	fullscreen_busy = bool(data.get("fs", false))

	# 2. Danh sách cửa sổ theo thứ tự Z (0 = trên cùng)
	windows.clear()
	var w_arr = data.get("w", [])
	if w_arr is Array:
		for item in w_arr:
			if item is Dictionary:
				var rx := float(item.get("x", 0.0)) - window_origin.x
				var ry := float(item.get("y", 0.0)) - window_origin.y
				var rw := float(item.get("w", 0.0))
				var rh := float(item.get("h", 0.0))
				if rw < 100.0 or rh < 60.0:
					continue
				windows.append({
					"hwnd": int(item.get("id", 0)),
					"process": String(item.get("p", "")),
					"title": String(item.get("t", "")),
					"rect": Rect2(rx, ry, rw, rh),
					"z": int(item.get("z", windows.size())),
					"is_maximized": bool(item.get("m", false)),
					"is_fullscreen": bool(item.get("f", false)),
					"is_active": bool(item.get("a", false)),
				})

	# 3. Icon ngoài Desktop (chỉ gửi định kỳ ~1.2s; khi gói tin có trường "i" thì cập nhật bộ đệm)
	if data.has("i") and data["i"] is Array:
		all_desktop_icons.clear()
		for ic in data["i"]:
			if ic is Dictionary:
				var ix := float(ic.get("x", 0.0)) - window_origin.x
				var iy := float(ic.get("y", 0.0)) - window_origin.y
				var iw := float(ic.get("w", 0.0))
				var ih := float(ic.get("h", 0.0))
				if iw < 16.0 or ih < 16.0:
					continue
				all_desktop_icons.append({
					"name": String(ic.get("n", "")),
					"rect": Rect2(ix, iy, iw, ih),
				})

	_rebuild_surfaces()
	snapshot_updated.emit()


## Tính các đoạn mép cửa sổ & icon thực sự lộ thiên (trừ mọi phần bị cửa sổ Z cao hơn che)
func _rebuild_surfaces() -> void:
	walkable_ledges.clear()
	visible_desktop_icons.clear()

	for idx in range(windows.size()):
		var w: Dictionary = windows[idx]
		if bool(w["is_maximized"]) or bool(w["is_fullscreen"]):
			continue
		var r: Rect2 = w["rect"]
		# Cạnh trên phải nằm đủ thấp dưới mép trên màn hình để không cắt đầu Lumia, và đủ cao trên taskbar
		if r.position.y < MIN_LEDGE_TOP_Y or r.position.y > usable_size.y - 44.0:
			continue

		var segs: Array[Vector2] = [Vector2(
			maxf(32.0, r.position.x + LEDGE_EDGE_PAD),
			minf(usable_size.x - 32.0, r.end.x - LEDGE_EDGE_PAD)
		)]
		if segs[0].y - segs[0].x < MIN_LEDGE_WIDTH:
			continue

		# Trừ toàn bộ vùng bị các cửa sổ đứng trên (z nhỏ hơn) che mất mép trên
		for higher_idx in range(idx):
			var hr: Rect2 = windows[higher_idx]["rect"]
			# Nếu cửa sổ trên cắt qua vùng thân đứng của Lumia ngay trên mép y
			if hr.position.y <= r.position.y + 8.0 and hr.end.y >= r.position.y - 54.0:
				segs = _subtract_interval(segs, hr.position.x - 10.0, hr.end.x + 10.0)
				if segs.is_empty():
					break

		for s in segs:
			if s.y - s.x >= MIN_LEDGE_WIDTH:
				walkable_ledges.append({
					"kind": "window",
					"hwnd": int(w["hwnd"]),
					"title": String(w["title"]),
					"process": String(w["process"]),
					"y": r.position.y,
					"min_x": s.x,
					"max_x": s.y,
					"rect": r,
					"z": int(w["z"]),
				})

	# Lọc icon ngoài Desktop KHÔNG bị bất kỳ cửa sổ nào che khuất
	for ic in all_desktop_icons:
		var ir: Rect2 = ic["rect"]
		if ir.position.y < MIN_LEDGE_TOP_Y or ir.position.y > usable_size.y - 24.0:
			continue
		if ir.position.x < 0.0 or ir.end.x > usable_size.x:
			continue
		var center := ir.get_center()
		var covered := false
		for w in windows:
			var wr: Rect2 = w["rect"]
			if wr.grow(4.0).has_point(center):
				covered = true
				break
		if not covered:
			visible_desktop_icons.append(ic)


static func _subtract_interval(segs: Array[Vector2], cut_a: float, cut_b: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s in segs:
		if cut_b <= s.x or cut_a >= s.y:
			out.append(s)
		else:
			if cut_a > s.x:
				out.append(Vector2(s.x, cut_a))
			if cut_b < s.y:
				out.append(Vector2(cut_b, s.y))
	return out


func is_fullscreen_busy() -> bool:
	return fullscreen_busy


func is_user_input_active() -> bool:
	return cursor_lmb_down or cursor_rmb_down or user_key_active


func get_cursor_pos_or_viewport(fallback_pos: Vector2) -> Vector2:
	return cursor_pos if has_live_cursor else fallback_pos


## Tìm bề mặt đứng gần nhất ngay bên dưới khi Lumia rơi từ `from_y` xuống `to_y` tại hoành độ `x`
func find_landing_surface(x: float, from_y: float, to_y: float, allow_windows: bool = true, allow_icons: bool = false) -> Dictionary:
	if not enabled or fullscreen_busy:
		return {}
	var best: Dictionary = {}
	var best_y := INF

	if allow_windows:
		for ledge in walkable_ledges:
			var ly := float(ledge["y"])
			if ly >= from_y - 14.0 and ly <= to_y + 2.0:
				if x >= float(ledge["min_x"]) and x <= float(ledge["max_x"]):
					if ly < best_y:
						best_y = ly
						best = ledge

	if allow_icons:
		for ic in visible_desktop_icons:
			var ir: Rect2 = ic["rect"]
			var iy := ir.position.y + 6.0
			if iy >= from_y - 12.0 and iy <= to_y + 2.0:
				if x >= ir.position.x - 10.0 and x <= ir.end.x + 10.0:
					if iy < best_y:
						best_y = iy
						best = {
							"kind": "icon",
							"hwnd": 0,
							"title": String(ic["name"]),
							"name": String(ic["name"]),
							"y": iy,
							"min_x": maxf(36.0, ir.position.x - 12.0),
							"max_x": minf(usable_size.x - 36.0, ir.end.x + 12.0),
							"rect": ir,
						}
	return best


## Tra cứu đoạn mép hiện tại của đúng cửa sổ `hwnd` mà Lumia đang bám lên (dùng để trượt mượt theo khi kéo cửa sổ!)
func get_ledge_for_hwnd(hwnd: int, prefer_x: float) -> Dictionary:
	if hwnd == 0 or not enabled or fullscreen_busy:
		return {}
	var best: Dictionary = {}
	var best_dist := INF
	for ledge in walkable_ledges:
		if int(ledge["hwnd"]) == hwnd:
			var clamped := clampf(prefer_x, float(ledge["min_x"]), float(ledge["max_x"]))
			var d := absf(clamped - prefer_x)
			if d < best_dist:
				best_dist = d
				best = ledge
	return best


## Chọn 1 mép cửa sổ lộ thiên đẹp để Lumia chủ động chạy tới leo lên
func pick_climbable_ledge(pet_pos: Vector2) -> Dictionary:
	if not enabled or fullscreen_busy or walkable_ledges.is_empty():
		return {}
	var candidates: Array[Dictionary] = []
	for ledge in walkable_ledges:
		var w := float(ledge["max_x"]) - float(ledge["min_x"])
		var ly := float(ledge["y"])
		# Ưu tiên cửa sổ rộng >= 170px và cao vừa tầm leo (chừa >= 130px cho đầu Lumia)
		if w >= 170.0 and ly >= 135.0 and ly <= usable_size.y - 60.0:
			candidates.append(ledge)
	if candidates.is_empty():
		candidates = walkable_ledges.duplicate()
	# Ưu tiên 3 cửa sổ gần Z trên cùng / gần vị trí hiện tại
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ax := clampf(pet_pos.x, float(a["min_x"]), float(a["max_x"]))
		var bx := clampf(pet_pos.x, float(b["min_x"]), float(b["max_x"]))
		var sa := absf(ax - pet_pos.x) * 0.4 + float(a.get("z", 0)) * 180.0
		var sb := absf(bx - pet_pos.x) * 0.4 + float(b.get("z", 0)) * 180.0
		return sa < sb
	)
	var top_n := mini(candidates.size(), 3)
	return candidates[randi() % top_n]


## Chọn 1 icon thư mục / file đang lộ rõ trên màn hình nền Desktop
func pick_visible_icon(pet_pos: Vector2) -> Dictionary:
	if not enabled or fullscreen_busy or visible_desktop_icons.is_empty():
		return {}
	var candidates := visible_desktop_icons.duplicate()
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da := (a["rect"] as Rect2).get_center().distance_to(pet_pos)
		var db := (b["rect"] as Rect2).get_center().distance_to(pet_pos)
		return da < db
	)
	var top_n := mini(candidates.size(), 5)
	return candidates[randi() % top_n]


## Đã vô hiệu hóa hoàn toàn việc kéo/di chuyển chuột của người dùng để tránh gây khó chịu.
func send_safe_cursor_nudge(_dx: int, _dy: int) -> bool:
	return false
