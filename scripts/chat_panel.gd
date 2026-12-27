class_name ChatPanel
extends PanelContainer

## Khung chat gọn gàng + Ngăn kéo Tủ đồ (Wardrobe) + nút Thoát app.
## Chỉ mở khi click chuột phải vào Lumia. Đặt Wardrobe ngay bên trong khung
## để đảm bảo vùng bấm chuột liền mạch, không bị lọt click-through.

signal message_submitted(text: String)
signal outfit_selected(outfit_name: String)
signal wardrobe_refresh_requested()
signal render_mode_toggled(mode: String)
signal resize_requested()
signal quit_requested()
signal panel_toggled(is_open: bool)

const PANEL_WIDTH := 348.0

var outfit_manager: OutfitManager

var _ui_font: SystemFont
var _outfit_badge: Label
var _mode_btn: Button
var _wardrobe_btn: Button
var _wardrobe_box: VBoxContainer
var _outfit_grid: GridContainer
var _input: LineEdit
var _send_btn: Button
var _status_label: Label
var _wardrobe_open: bool = false
var _render_mode: String = "3d"


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	_ui_font = SystemFont.new()
	_ui_font.font_names = PackedStringArray(["Segoe UI", "Tahoma", "Arial"])
	_build_ui()


func setup(mgr: OutfitManager) -> void:
	outfit_manager = mgr
	if not outfit_manager.outfits_reloaded.is_connected(_on_outfits_changed):
		outfit_manager.outfits_reloaded.connect(_on_outfits_changed)
	if not outfit_manager.outfit_changed.is_connected(_on_active_outfit_changed):
		outfit_manager.outfit_changed.connect(_on_active_outfit_changed)
	_rebuild_wardrobe_cards()
	_update_outfit_badge()


func _build_ui() -> void:
	# Phong cách kính mờ anime màu kem-hồng nhẹ nhàng
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.99, 0.975, 0.985, 0.96)
	bg.border_color = Color(0.88, 0.63, 0.75, 0.95)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(16)
	bg.shadow_color = Color(0.18, 0.10, 0.18, 0.28)
	bg.shadow_size = 10
	bg.shadow_offset = Vector2(0, 4)
	bg.content_margin_left = 12
	bg.content_margin_right = 12
	bg.content_margin_top = 10
	bg.content_margin_bottom = 12
	add_theme_stylebox_override("panel", bg)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# --- Thanh tiêu đề ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	root.add_child(header)

	var title := Label.new()
	title.text = "✦ Lumia"
	title.add_theme_font_override("font", _ui_font)
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.32, 0.18, 0.28))
	header.add_child(title)

	_outfit_badge = Label.new()
	_outfit_badge.text = "casual"
	_outfit_badge.add_theme_font_override("font", _ui_font)
	_outfit_badge.add_theme_font_size_override("font_size", 11)
	_outfit_badge.add_theme_color_override("font_color", Color(0.55, 0.28, 0.42))
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color = Color(0.96, 0.87, 0.92, 1.0)
	badge_style.set_corner_radius_all(8)
	badge_style.content_margin_left = 7
	badge_style.content_margin_right = 7
	badge_style.content_margin_top = 2
	badge_style.content_margin_bottom = 2
	_outfit_badge.add_theme_stylebox_override("normal", badge_style)
	header.add_child(_outfit_badge)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_mode_btn = _make_button("3D", Color(0.87, 0.93, 0.99), Color(0.18, 0.34, 0.54))
	_mode_btn.tooltip_text = "Chuyển nhanh giữa Lumia 3D và 2D ảnh tĩnh"
	_mode_btn.pressed.connect(func():
		var next_mode := "2d" if _render_mode == "3d" else "3d"
		set_render_mode_ui(next_mode)
		render_mode_toggled.emit(_render_mode)
	)
	header.add_child(_mode_btn)

	var resize_btn := _make_button("⤢", Color(0.89, 0.94, 0.98), Color(0.18, 0.34, 0.54))
	resize_btn.custom_minimum_size = Vector2(28, 26)
	resize_btn.tooltip_text = "Kéo thu phóng kích thước Lumia trực tiếp"
	resize_btn.pressed.connect(func():
		close_panel()
		resize_requested.emit()
	)
	header.add_child(resize_btn)

	_wardrobe_btn = _make_button("Tủ đồ", Color(0.95, 0.89, 0.94), Color(0.34, 0.19, 0.30))
	_wardrobe_btn.pressed.connect(_toggle_wardrobe)
	header.add_child(_wardrobe_btn)

	var quit_btn := _make_button("Thoát app", Color(0.99, 0.87, 0.87), Color(0.62, 0.18, 0.20))
	quit_btn.pressed.connect(func(): quit_requested.emit())
	header.add_child(quit_btn)

	var close_btn := _make_button("✕", Color(0.93, 0.91, 0.93), Color(0.35, 0.30, 0.35))
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	# --- Ngăn kéo Tủ đồ (ẩn/hiện gọn bên trong khung) ---
	_wardrobe_box = VBoxContainer.new()
	_wardrobe_box.visible = false
	_wardrobe_box.add_theme_constant_override("separation", 6)
	root.add_child(_wardrobe_box)

	var w_header := HBoxContainer.new()
	_wardrobe_box.add_child(w_header)

	var w_title := Label.new()
	w_title.text = "Chọn trang phục (thêm thư mục vào assets/outfits/)"
	w_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_title.add_theme_font_override("font", _ui_font)
	w_title.add_theme_font_size_override("font_size", 11)
	w_title.add_theme_color_override("font_color", Color(0.45, 0.34, 0.42))
	w_header.add_child(w_title)

	var refresh_btn := _make_button("↻", Color(0.92, 0.94, 0.98), Color(0.25, 0.36, 0.56))
	refresh_btn.tooltip_text = "Quét lại thư mục trang phục"
	refresh_btn.custom_minimum_size = Vector2(26, 22)
	refresh_btn.pressed.connect(func(): wardrobe_refresh_requested.emit())
	w_header.add_child(refresh_btn)

	_outfit_grid = GridContainer.new()
	_outfit_grid.columns = 3
	_outfit_grid.add_theme_constant_override("h_separation", 6)
	_outfit_grid.add_theme_constant_override("v_separation", 6)
	_wardrobe_box.add_child(_outfit_grid)

	# --- Thanh nhập liệu trò chuyện ---
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 6)
	root.add_child(input_row)

	_input = LineEdit.new()
	_input.placeholder_text = "Nhắn gì với Lumia đi... (Enter để gửi)"
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input.custom_minimum_size = Vector2(0, 34)
	_input.add_theme_font_override("font", _ui_font)
	_input.add_theme_font_size_override("font_size", 13)
	_input.add_theme_color_override("font_color", Color(0.20, 0.14, 0.20))
	_input.add_theme_color_override("font_placeholder_color", Color(0.60, 0.52, 0.58))
	var input_style := StyleBoxFlat.new()
	input_style.bg_color = Color(1.0, 1.0, 1.0, 0.98)
	input_style.border_color = Color(0.86, 0.72, 0.80)
	input_style.set_border_width_all(1)
	input_style.set_corner_radius_all(10)
	input_style.content_margin_left = 10
	input_style.content_margin_right = 10
	_input.add_theme_stylebox_override("normal", input_style)
	var input_focus := input_style.duplicate() as StyleBoxFlat
	input_focus.border_color = Color(0.86, 0.45, 0.64)
	input_focus.set_border_width_all(2)
	_input.add_theme_stylebox_override("focus", input_focus)
	_input.text_submitted.connect(_on_submit)
	input_row.add_child(_input)

	_send_btn = _make_button("Gửi", Color(0.92, 0.53, 0.69), Color(1.0, 1.0, 1.0))
	_send_btn.custom_minimum_size = Vector2(56, 34)
	_send_btn.pressed.connect(func(): _on_submit(_input.text))
	input_row.add_child(_send_btn)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.visible = false
	_status_label.add_theme_font_override("font", _ui_font)
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color(0.60, 0.34, 0.48))
	root.add_child(_status_label)


func _make_button(label_text: String, bg_col: Color, fg_col: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", _ui_font)
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", fg_col)
	btn.add_theme_color_override("font_hover_color", fg_col)
	btn.add_theme_color_override("font_pressed_color", fg_col)

	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_col
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg_col.darkened(0.08)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_col.darkened(0.16)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", normal)
	return btn


func open_near(pet_pos: Vector2, screen_size: Vector2) -> void:
	_rebuild_wardrobe_cards()
	_update_outfit_badge()
	visible = true
	reset_size()
	var sz := get_combined_minimum_size()
	sz.x = maxf(PANEL_WIDTH, sz.x)
	size = sz
	_reposition_near(pet_pos, screen_size)
	_input.grab_focus()
	panel_toggled.emit(true)


func close_panel() -> void:
	if not visible:
		return
	visible = false
	panel_toggled.emit(false)


func set_busy(busy: bool) -> void:
	_send_btn.disabled = busy
	_status_label.visible = busy
	_status_label.text = "Lumia đang suy nghĩ..." if busy else ""
	if visible:
		call_deferred("_refresh_size")


## Đồng bộ nhãn nút chuyển đổi 3D / 2D trên menu chuột phải
func set_render_mode_ui(mode: String) -> void:
	_render_mode = "2d" if mode.strip_edges().to_lower() == "2d" else "3d"
	if _mode_btn == null:
		return
	var is_3d := (_render_mode == "3d")
	_mode_btn.text = "3D" if is_3d else "2D"
	_mode_btn.tooltip_text = (
		"Đang ở chế độ 3D (bấm để chuyển sang 2D ảnh tĩnh)"
		if is_3d else
		"Đang ở chế độ 2D ảnh tĩnh (bấm để chuyển sang 3D)"
	)


func get_interactive_rect() -> Rect2:
	if not visible:
		return Rect2()
	return Rect2(position, size)


func _on_submit(raw_text: String) -> void:
	var txt := raw_text.strip_edges()
	if txt == "":
		return
	_input.clear()
	message_submitted.emit(txt)


func _toggle_wardrobe() -> void:
	_wardrobe_open = not _wardrobe_open
	_wardrobe_box.visible = _wardrobe_open
	if _wardrobe_open:
		_rebuild_wardrobe_cards()
	_refresh_size()


func _refresh_size() -> void:
	var old_bottom := position.y + size.y
	reset_size()
	var sz := get_combined_minimum_size()
	sz.x = maxf(PANEL_WIDTH, sz.x)
	size = sz
	position.y = maxf(12.0, old_bottom - size.y)


func _reposition_near(pet_pos: Vector2, screen_size: Vector2) -> void:
	# Ưu tiên đặt gọn bên trái nhân vật nếu gần mép phải, hoặc phía trên nhân vật
	var x := pet_pos.x - size.x * 0.5
	if pet_pos.x > screen_size.x * 0.65:
		x = pet_pos.x - size.x - 68.0
	elif pet_pos.x < screen_size.x * 0.35:
		x = pet_pos.x + 68.0
	var y := pet_pos.y - size.y - 16.0
	x = clampf(x, 12.0, maxf(12.0, screen_size.x - size.x - 12.0))
	y = clampf(y, 12.0, maxf(12.0, screen_size.y - size.y - 12.0))
	position = Vector2(x, y)


func _on_outfits_changed(_outfits: PackedStringArray) -> void:
	_rebuild_wardrobe_cards()
	_update_outfit_badge()


func _on_active_outfit_changed(_name: String) -> void:
	_update_outfit_badge()
	_rebuild_wardrobe_cards()


func _update_outfit_badge() -> void:
	if outfit_manager != null and _outfit_badge != null:
		_outfit_badge.text = outfit_manager.current_outfit


func _rebuild_wardrobe_cards() -> void:
	if _outfit_grid == null or outfit_manager == null:
		return
	for child in _outfit_grid.get_children():
		_outfit_grid.remove_child(child)
		child.queue_free()

	var outfits := outfit_manager.get_available_outfits()
	for o_name in outfits:
		var is_active := (o_name == outfit_manager.current_outfit)
		var card := Button.new()
		card.custom_minimum_size = Vector2(96, 86)
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		var s := StyleBoxFlat.new()
		s.bg_color = Color(1.0, 0.91, 0.95, 1.0) if is_active else Color(1.0, 1.0, 1.0, 0.95)
		s.border_color = Color(0.88, 0.44, 0.64) if is_active else Color(0.88, 0.80, 0.86)
		s.set_border_width_all(2 if is_active else 1)
		s.set_corner_radius_all(10)
		card.add_theme_stylebox_override("normal", s)
		var sh := s.duplicate() as StyleBoxFlat
		sh.bg_color = Color(0.99, 0.94, 0.97, 1.0)
		card.add_theme_stylebox_override("hover", sh)
		card.add_theme_stylebox_override("focus", s)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(vbox)

		var tex_rect := TextureRect.new()
		tex_rect.texture = outfit_manager.get_preview_texture(o_name)
		tex_rect.custom_minimum_size = Vector2(54, 54)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(tex_rect)

		var lbl := Label.new()
		lbl.text = ("✓ " if is_active else "") + o_name
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", _ui_font)
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.42, 0.20, 0.34) if is_active else Color(0.32, 0.26, 0.32))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(lbl)

		var captured := o_name
		card.pressed.connect(func(): outfit_selected.emit(captured))
		_outfit_grid.add_child(card)
