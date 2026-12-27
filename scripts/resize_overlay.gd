class_name ResizeOverlay
extends Control

## Lớp phủ thu phóng tương tác trực tiếp quanh Lumia:
## - Vẽ khung viền sáng + 4 chấm tròn kéo góc (TL, TR, BL, BR) & cạnh trên trực tiếp quanh Lumia.
## - Người dùng giữ chuột kéo to/nhỏ (hoặc cuộn con lăn chuột) xem trực tiếp theo thời gian thực.
## - Thanh nổi nhỏ gọn đi kèm nút [✓ Xác nhận], [↺ 100%], [✕ Hủy] (hỗ trợ phím Enter / Esc).

signal resize_confirmed(new_scale: float)
signal resize_cancelled(original_scale: float)
signal scale_preview_changed(preview_scale: float)
signal drag_state_changed(is_dragging: bool)
signal rect_changed()

const MIN_SCALE := 0.50
const MAX_SCALE := 2.20
const HANDLE_RADIUS := 8.5
const HANDLE_HIT_RADIUS := 20.0
const FRAME_PAD := 4.0

var _pet: PetBehavior
var _usable_size: Vector2 = Vector2(1920, 1032)
var _active: bool = false
var _original_scale: float = 1.0
var _preview_scale: float = 1.0

var _ui_font: SystemFont
var _action_bar: PanelContainer
var _scale_label: Label
var _confirm_btn: Button
var _reset_btn: Button
var _cancel_btn: Button

var _hovered_handle: String = ""
var _dragging_handle: String = ""
var _drag_start_scale: float = 1.0
var _drag_start_metric: float = 100.0
var _last_frame_rect: Rect2 = Rect2()


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2.ZERO
	_ui_font = SystemFont.new()
	_ui_font.font_names = PackedStringArray(["Segoe UI", "Segoe UI Emoji", "Segoe UI Symbol", "Tahoma", "Arial"])
	_build_action_bar()


func setup(pet_node: PetBehavior, area_size: Vector2) -> void:
	_pet = pet_node
	_usable_size = area_size
	size = area_size


func update_usable_size(area_size: Vector2) -> void:
	_usable_size = area_size
	size = area_size
	if _active:
		_reposition_action_bar()
		queue_redraw()
		rect_changed.emit()


func is_active() -> bool:
	return _active


func is_handle_dragging() -> bool:
	return _active and _dragging_handle != ""


func get_preview_scale() -> float:
	return _preview_scale


## Mở chế độ kéo thu phóng trực tiếp quanh Lumia
func open_resize_mode() -> void:
	if _pet == null:
		return
	_original_scale = _pet.get_pet_scale()
	_preview_scale = _original_scale
	_active = true
	_dragging_handle = ""
	_hovered_handle = ""
	visible = true
	_pet.set_resizing(true)
	_update_scale_label()
	_reposition_action_bar()
	queue_redraw()
	rect_changed.emit()


## Xác nhận & lưu kích thước mới
func confirm_resize() -> void:
	if not _active:
		return
	var final_scale := _preview_scale
	_close_internal()
	resize_confirmed.emit(final_scale)


## Hủy & khôi phục lại kích thước trước đó
func cancel_resize() -> void:
	if not _active:
		return
	var orig := _original_scale
	if _pet != null:
		_pet.set_pet_scale(orig)
	_close_internal()
	resize_cancelled.emit(orig)


## Đặt nhanh về kích thước mặc định 100% (vẫn giữ chế độ chỉnh để người dùng xem trước rồi bấm Xác nhận)
func reset_preview_to_default() -> void:
	if not _active:
		return
	_apply_preview_scale(1.0)


func _close_internal() -> void:
	var was_dragging := (_dragging_handle != "")
	_dragging_handle = ""
	_hovered_handle = ""
	_active = false
	visible = false
	if _pet != null:
		_pet.set_resizing(false)
	if was_dragging:
		drag_state_changed.emit(false)
	DisplayServer.cursor_set_shape(DisplayServer.CURSOR_ARROW)
	queue_redraw()
	rect_changed.emit()


func _apply_preview_scale(new_scale: float) -> void:
	var clamped := snappedf(clampf(new_scale, MIN_SCALE, MAX_SCALE), 0.01)
	if absf(clamped - _preview_scale) < 0.001:
		return
	_preview_scale = clamped
	if _pet != null:
		_pet.set_pet_scale(_preview_scale)
	_update_scale_label()
	_reposition_action_bar()
	queue_redraw()
	scale_preview_changed.emit(_preview_scale)
	rect_changed.emit()


## Danh sách Rect2 cho Win32 SetWindowRgn (gồm khung + 4 tay nắm kéo + thanh nút Xác nhận/Hủy)
func get_interactive_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not _active or _pet == null:
		return out
	var frame := _get_frame_rect()
	# Chừa dư đủ quanh 4 tay nắm tròn ở 4 góc để luôn hiển thị sắc nét và bấm kéo cực dễ
	out.append(frame.grow(HANDLE_HIT_RADIUS + 4.0))
	if _action_bar != null and _action_bar.visible:
		var bar_r := Rect2(_action_bar.position, _action_bar.size)
		if bar_r.size.x > 0.0 and bar_r.size.y > 0.0:
			out.append(bar_r.grow(6.0))
	return out


func _get_frame_rect() -> Rect2:
	if _pet == null:
		return Rect2()
	return _pet.get_hit_rect().grow(FRAME_PAD)


func _get_handle_points(r: Rect2) -> Dictionary:
	return {
		"tl": r.position,
		"tr": Vector2(r.end.x, r.position.y),
		"bl": Vector2(r.position.x, r.end.y),
		"br": r.end,
		"top": Vector2(r.get_center().x, r.position.y),
	}


func _hit_test_handle(pos: Vector2) -> String:
	var r := _get_frame_rect()
	var pts := _get_handle_points(r)
	# Ưu tiên 4 góc trước rồi mới tới tay nắm đỉnh trên
	for k in ["tl", "tr", "bl", "br", "top"]:
		if pos.distance_to(pts[k]) <= HANDLE_HIT_RADIUS:
			return k
	# Cho phép kéo trực tiếp trên viền cạnh trên
	if absf(pos.y - r.position.y) <= 12.0 and pos.x >= r.position.x and pos.x <= r.end.x:
		return "top"
	return ""


func _compute_drag_metric(handle: String, pos: Vector2) -> float:
	var anchor := _pet.position
	if handle == "tl" or handle == "tr":
		return maxf(28.0, pos.distance_to(anchor))
	elif handle == "bl" or handle == "br":
		return maxf(22.0, absf(pos.x - anchor.x))
	else:
		return maxf(32.0, anchor.y - pos.y)


func _process(_delta: float) -> void:
	if not _active or _pet == null:
		return
	var cur := _get_frame_rect()
	if cur != _last_frame_rect:
		_last_frame_rect = cur
		_reposition_action_bar()
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not _active or _pet == null:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_ESCAPE:
			cancel_resize()
			get_viewport().set_input_as_handled()
			return
		elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
			confirm_resize()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var mpos := mb.position

		# Nếu bấm trên thanh nút Xác nhận / 100% / Hủy -> nhường UI nút xử lý
		if _action_bar != null and _action_bar.visible and Rect2(_action_bar.position, _action_bar.size).has_point(mpos):
			return

		# Cuộn con lăn chuột trên khung Lumia để tinh chỉnh từng nấc 5% cực mượt
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if _get_frame_rect().grow(HANDLE_HIT_RADIUS).has_point(mpos):
				var step := 0.05 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -0.05
				_apply_preview_scale(_preview_scale + step)
				get_viewport().set_input_as_handled()
				return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var hit := _hit_test_handle(mpos)
				# Nếu bấm ngay trong thân khung Lumia cũng cho kéo lên/xuống để thu phóng nhanh!
				if hit == "" and _get_frame_rect().has_point(mpos):
					hit = "top"
				if hit != "":
					_dragging_handle = hit
					_drag_start_scale = _preview_scale
					_drag_start_metric = _compute_drag_metric(hit, mpos)
					drag_state_changed.emit(true)
					queue_redraw()
					get_viewport().set_input_as_handled()
					return
			else:
				if _dragging_handle != "":
					_dragging_handle = ""
					drag_state_changed.emit(false)
					queue_redraw()
					rect_changed.emit()
					get_viewport().set_input_as_handled()
					return

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging_handle != "":
			var cur_metric := _compute_drag_metric(_dragging_handle, mm.position)
			var ratio := cur_metric / maxf(16.0, _drag_start_metric)
			_apply_preview_scale(_drag_start_scale * ratio)
			get_viewport().set_input_as_handled()
			return

		var prev_hover := _hovered_handle
		if _action_bar != null and _action_bar.visible and Rect2(_action_bar.position, _action_bar.size).has_point(mm.position):
			_hovered_handle = ""
		else:
			_hovered_handle = _hit_test_handle(mm.position)
		if _hovered_handle != prev_hover:
			_update_cursor_shape()
			queue_redraw()


func _update_cursor_shape() -> void:
	if DisplayServer.get_name() == "headless":
		return
	match _hovered_handle:
		"tl", "br":
			DisplayServer.cursor_set_shape(DisplayServer.CURSOR_FDIAGSIZE)
		"tr", "bl":
			DisplayServer.cursor_set_shape(DisplayServer.CURSOR_BDIAGSIZE)
		"top":
			DisplayServer.cursor_set_shape(DisplayServer.CURSOR_VSIZE)
		_:
			DisplayServer.cursor_set_shape(DisplayServer.CURSOR_ARROW)


func _draw() -> void:
	if not _active or _pet == null:
		return
	var r := _get_frame_rect()
	if r.size.x <= 2.0 or r.size.y <= 2.0:
		return

	# Nền kính mờ dịu bên trong khung giúp nhìn rõ biên nhân vật trên mọi hình nền
	draw_rect(r, Color(0.95, 0.72, 0.88, 0.08), true)
	# Viền sáng kép pastel
	draw_rect(r.grow(1.0), Color(0.16, 0.12, 0.24, 0.55), false, 3.0)
	draw_rect(r, Color(0.96, 0.68, 0.86, 0.96), false, 2.0)

	# Dấu móc góc kiểu công cụ thiết kế chuyên nghiệp
	var c_len := minf(16.0, r.size.x * 0.22)
	var accent := Color(0.55, 0.90, 1.0, 0.98)
	draw_line(r.position, r.position + Vector2(c_len, 0), accent, 3.0)
	draw_line(r.position, r.position + Vector2(0, c_len), accent, 3.0)
	draw_line(Vector2(r.end.x, r.position.y), Vector2(r.end.x - c_len, r.position.y), accent, 3.0)
	draw_line(Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y + c_len), accent, 3.0)
	draw_line(Vector2(r.position.x, r.end.y), Vector2(r.position.x + c_len, r.end.y), accent, 3.0)
	draw_line(Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.end.y - c_len), accent, 3.0)
	draw_line(r.end, r.end - Vector2(c_len, 0), accent, 3.0)
	draw_line(r.end, r.end - Vector2(0, c_len), accent, 3.0)

	# 5 tay nắm kéo (4 góc + đỉnh trên)
	var pts := _get_handle_points(r)
	for k in pts.keys():
		var k_str := String(k)
		var pt: Vector2 = pts[k]
		var is_active_h: bool = (k_str == _dragging_handle or k_str == _hovered_handle)
		var rad := HANDLE_RADIUS + (2.5 if is_active_h else 0.0)
		var ring_col := Color(0.45, 0.95, 0.82, 1.0) if k_str == _dragging_handle else (Color(0.60, 0.90, 1.0, 1.0) if is_active_h else Color(0.96, 0.56, 0.78, 1.0))
		draw_circle(pt, rad + 1.8, Color(0.10, 0.11, 0.17, 0.92))
		draw_circle(pt, rad, ring_col)
		draw_circle(pt, rad * 0.48, Color(1.0, 0.99, 1.0, 0.98))


func _build_action_bar() -> void:
	_action_bar = PanelContainer.new()
	_action_bar.name = "ResizeActionBar"
	_action_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.10, 0.16, 0.94)
	sb.border_color = Color(0.86, 0.62, 0.84, 0.88)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 10
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	_action_bar.add_theme_stylebox_override("panel", sb)
	add_child(_action_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	_action_bar.add_child(hbox)

	_scale_label = Label.new()
	_scale_label.text = "⤢ 100%"
	_scale_label.add_theme_font_override("font", _ui_font)
	_scale_label.add_theme_font_size_override("font_size", 13)
	_scale_label.add_theme_color_override("font_color", Color(0.72, 0.94, 1.0))
	hbox.add_child(_scale_label)

	var hint_lbl := Label.new()
	hint_lbl.text = "(kéo góc / cuộn)"
	hint_lbl.add_theme_font_override("font", _ui_font)
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color(0.76, 0.78, 0.88))
	hbox.add_child(hint_lbl)

	_confirm_btn = _make_pill_button("✓ Xác nhận", Color(0.18, 0.56, 0.38), Color(1.0, 1.0, 1.0))
	_confirm_btn.tooltip_text = "Lưu kích thước hiện tại cho Lumia (Enter)"
	_confirm_btn.pressed.connect(confirm_resize)
	hbox.add_child(_confirm_btn)

	_reset_btn = _make_pill_button("↺ 100%", Color(0.24, 0.25, 0.36), Color(0.92, 0.94, 1.0))
	_reset_btn.tooltip_text = "Đặt lại về kích thước chuẩn 100%"
	_reset_btn.pressed.connect(reset_preview_to_default)
	hbox.add_child(_reset_btn)

	_cancel_btn = _make_pill_button("✕ Hủy", Color(0.42, 0.18, 0.24), Color(1.0, 0.88, 0.90))
	_cancel_btn.tooltip_text = "Hủy thay đổi kích thước (Esc)"
	_cancel_btn.pressed.connect(cancel_resize)
	hbox.add_child(_cancel_btn)


func _make_pill_button(label_text: String, bg_col: Color, fg_col: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", _ui_font)
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", fg_col)
	btn.add_theme_color_override("font_hover_color", fg_col)
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_col
	normal.set_corner_radius_all(9)
	normal.content_margin_left = 9
	normal.content_margin_right = 9
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg_col.lightened(0.14)
	btn.add_theme_stylebox_override("hover", hover)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_col.darkened(0.10)
	btn.add_theme_stylebox_override("pressed", pressed)
	return btn


func _update_scale_label() -> void:
	if _scale_label != null:
		_scale_label.text = "⤢ %d%%" % int(round(_preview_scale * 100.0))


func _reposition_action_bar() -> void:
	if _action_bar == null or _pet == null:
		return
	_action_bar.reset_size()
	var bar_sz := _action_bar.get_combined_minimum_size()
	_action_bar.size = bar_sz

	var r := _get_frame_rect()
	var x := clampf(r.get_center().x - bar_sz.x * 0.5, 12.0, maxf(12.0, _usable_size.x - bar_sz.x - 12.0))
	var y := r.position.y - bar_sz.y - 18.0
	# Nếu Lumia đang sát mép trên màn hình, chuyển thanh xác nhận sang bên cạnh để không bị cắt
	if y < 10.0:
		y = clampf(r.position.y + 8.0, 10.0, maxf(10.0, _usable_size.y - bar_sz.y - 10.0))
		if r.position.x - bar_sz.x - 18.0 >= 12.0:
			x = r.position.x - bar_sz.x - 18.0
		else:
			x = clampf(r.end.x + 18.0, 12.0, maxf(12.0, _usable_size.x - bar_sz.x - 12.0))
	_action_bar.position = Vector2(x, y)
