class_name FloatingChatBar
extends PanelContainer

## Thanh Chat nổi (Floating Chat Bar) hoàn toàn tách rời vị trí của nhân vật Lumia:
## - Kéo thả tự do trên màn hình (nhớ vị trí qua user://ui_state.json).
## - Tự động thu gọn thành nút tròn nhỏ gọn (~52x52) sau 25 giây không tương tác.
## - Tích hợp sẵn ngăn lịch sử chat ngắn gọn và bảng Cài đặt AI (⚙ Settings).
## - Tách biệt rõ UI với AI bằng signals: message_submitted, settings_updated, rect_changed.

signal message_submitted(text: String)
signal settings_updated(config_dict: Dictionary)
signal outfit_selected(outfit_name: String)
signal wardrobe_refresh_requested()
signal rect_changed()
signal clear_history_requested()
signal test_connection_requested(api_url: String)
signal drag_state_changed(is_dragging: bool)
signal capture_screen_requested()
signal pick_image_requested()
signal clear_attachment_requested()
signal mic_toggle_requested()
signal tts_toggled(enabled: bool)
signal render_mode_toggled(mode: String)
signal resize_requested()

const UI_STATE_PATH := "user://ui_state.json"
const AUTO_COLLAPSE_SEC := 25.0
const EXPANDED_WIDTH := 424.0
const COLLAPSED_SIZE := Vector2(52.0, 52.0)
const MAX_VISIBLE_HISTORY := 10
const DRAG_THRESHOLD_PX := 8.0

var _usable_size: Vector2 = Vector2(1920, 1032)
var _ui_font: SystemFont
var _outfit_manager: OutfitManager

var _style_expanded: StyleBoxFlat
var _style_collapsed: StyleBoxFlat

var _root_vbox: VBoxContainer
var _expanded_box: VBoxContainer
var _collapsed_btn: Button

# Thanh tiêu đề (tay cầm kéo)
var _header_bar: HBoxContainer
var _status_dot: Label
var _render_mode_btn: Button
var _resize_btn: Button
var _tts_toggle_btn: Button
var _history_toggle_btn: Button
var _wardrobe_toggle_btn: Button
var _settings_toggle_btn: Button
var _collapse_btn: Button

# Bảng Tủ đồ (Wardrobe) mở nhanh ngay phía trên thanh chat
var _wardrobe_box: VBoxContainer
var _wardrobe_grid: GridContainer
var _wardrobe_status_lbl: Label

# Bảng Cài đặt AI tích hợp
var _settings_box: VBoxContainer
var _api_url_edit: LineEdit
var _model_name_edit: LineEdit
var _test_conn_btn: Button
var _conn_status_lbl: Label
var _system_prompt_edit: TextEdit
var _temp_slider: HSlider
var _temp_val_lbl: Label
var _max_tokens_spin: SpinBox
var _auto_interval_spin: SpinBox
var _auto_enabled_check: CheckButton
var _auto_memory_check: CheckButton
var _window_aware_check: CheckButton
var _window_climb_check: CheckButton
var _cursor_hug_check: CheckButton
var _desktop_icons_check: CheckButton
var _dnd_check: CheckButton
var _tts_enabled_check: CheckButton
var _render_mode_3d_check: CheckButton
var _settings_feedback_lbl: Label

# Thanh đính kèm ảnh (Vision) + Lịch sử chat ngắn & thanh nhập liệu
var _attach_bar: HBoxContainer
var _attach_label: Label
var _attach_clear_btn: Button
var _history_scroll: ScrollContainer
var _history_list: VBoxContainer
var _mic_btn: Button
var _screen_btn: Button
var _image_btn: Button
var _input_edit: LineEdit
var _send_btn: Button

var _is_collapsed: bool = false
var _show_history: bool = true
var _wardrobe_open: bool = false
var _settings_open: bool = false
var _is_busy: bool = false
var _has_attachment: bool = false
var _mic_state: String = "idle"
var _tts_enabled: bool = true
var _render_mode: String = "3d"
var _idle_elapsed: float = 0.0

# Kéo thả tự do (cho cả thanh tiêu đề khi mở lẫn nút bong bóng khi thu gọn)
var _drag_candidate: bool = false
var _is_dragging: bool = false
var _drag_press_global: Vector2 = Vector2.ZERO
var _drag_start_pos: Vector2 = Vector2.ZERO
var _dragging_from_collapsed: bool = false

var _history_entries: Array[Dictionary] = []
var _last_emitted_rect: Rect2 = Rect2()


func _ready() -> void:
	_ui_font = SystemFont.new()
	_ui_font.font_names = PackedStringArray(["Segoe UI", "Segoe UI Emoji", "Segoe UI Symbol", "Tahoma", "Arial"])
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_styles()
	_build_ui()


## Gắn OutfitManager để Tủ đồ (Wardrobe) tự quét danh sách bộ đồ & cập nhật dấu ✓ đồng bộ
func setup_wardrobe(outfit_mgr: OutfitManager) -> void:
	_outfit_manager = outfit_mgr
	if _outfit_manager != null:
		if not _outfit_manager.outfits_reloaded.is_connected(_on_outfits_reloaded):
			_outfit_manager.outfits_reloaded.connect(_on_outfits_reloaded)
		if not _outfit_manager.outfit_changed.is_connected(_on_active_outfit_changed):
			_outfit_manager.outfit_changed.connect(_on_active_outfit_changed)
	_rebuild_wardrobe_grid()


## Khởi tạo thanh chat độc lập với kích thước màn hình, cấu hình AI và lịch sử gần nhất
func setup(area_size: Vector2, config: Dictionary, initial_history: Array[Dictionary]) -> void:
	_usable_size = area_size
	load_config_into_ui(config)
	_history_entries.clear()
	for item in initial_history:
		if item is Dictionary:
			_history_entries.append({
				"role": String(item.get("role", "")),
				"content": String(item.get("content", "")),
			})
	_rebuild_history_list()

	# Nạp tọa độ & trạng thái thu gọn đã lưu từ user://ui_state.json
	var loaded := _load_ui_state()
	_show_history = bool(loaded.get("show_history", true))
	_history_scroll.visible = _show_history and not _history_entries.is_empty()
	_update_history_btn_style()

	_apply_collapsed_state(bool(loaded.get("collapsed", false)), false)

	if loaded.has("pos_x") and loaded.has("pos_y"):
		position = Vector2(float(loaded["pos_x"]), float(loaded["pos_y"]))
	else:
		# Mặc định đặt gọn ở góc giữa-dưới lệch trái để không che Lumia ở bên phải
		position = Vector2(
			clampf(_usable_size.x * 0.5 - size.x * 0.5, 24.0, maxf(24.0, _usable_size.x - size.x - 24.0)),
			maxf(24.0, _usable_size.y - size.y - 24.0)
		)
	_clamp_to_screen()
	_emit_rect_changed_if_needed(true)


func update_usable_size(area_size: Vector2) -> void:
	_usable_size = area_size
	_clamp_to_screen()
	_emit_rect_changed_if_needed(true)


func _process(delta: float) -> void:
	if _is_collapsed:
		_idle_elapsed = 0.0
		return

	# Tạm dừng tự động thu gọn khi di chuột vào thanh, đang mở Tủ đồ / Cài đặt, đang kéo thả, đang chờ AI
	var mouse_pos := get_viewport().get_mouse_position()
	var hovered := get_interactive_rect().has_point(mouse_pos)
	if hovered or _wardrobe_open or _settings_open or _is_dragging or _is_busy:
		_idle_elapsed = 0.0
		return

	_idle_elapsed += delta
	if _idle_elapsed >= AUTO_COLLAPSE_SEC:
		_idle_elapsed = 0.0
		set_collapsed(true, false)


## Đổ cấu hình từ user://character_config.json vào các ô trong bảng ⚙ Cài đặt
func load_config_into_ui(config: Dictionary) -> void:
	if _api_url_edit == null:
		return
	_api_url_edit.text = String(config.get("api_url", "http://localhost:1234/v1/chat/completions"))
	_model_name_edit.text = String(config.get("model_name", "qwen3.5-9b"))
	_system_prompt_edit.text = String(config.get("system_prompt", ""))
	var temp := clampf(float(config.get("temperature", 0.75)), 0.1, 1.2)
	_temp_slider.value = temp
	_temp_val_lbl.text = "%.2f" % temp
	_max_tokens_spin.value = clampi(int(config.get("max_tokens", 250)), 64, 1024)
	_auto_interval_spin.value = clampi(int(config.get("autonomous_interval_sec", 60)), 15, 600)
	_auto_enabled_check.button_pressed = bool(config.get("autonomous_enabled", true))
	if _auto_memory_check != null:
		_auto_memory_check.button_pressed = bool(config.get("auto_memory_enabled", true))
	if _window_aware_check != null:
		_window_aware_check.button_pressed = bool(config.get("window_awareness_enabled", true))
	if _window_climb_check != null:
		_window_climb_check.button_pressed = bool(config.get("allow_window_climb", true))
	if _cursor_hug_check != null:
		_cursor_hug_check.button_pressed = bool(config.get("allow_cursor_hug", true))
	if _desktop_icons_check != null:
		_desktop_icons_check.button_pressed = bool(config.get("allow_desktop_icons", true))
	if _dnd_check != null:
		_dnd_check.button_pressed = bool(config.get("do_not_disturb", false))
	_tts_enabled = bool(config.get("tts_enabled", true))
	if _tts_enabled_check != null:
		_tts_enabled_check.button_pressed = _tts_enabled
	_update_tts_btn_ui()
	var rm := String(config.get("render_mode", "3d")).strip_edges().to_lower()
	set_render_mode_ui("2d" if rm == "2d" else "3d")


## Thêm 1 dòng tin nhắn vào khung lịch sử ngắn (giữ tối đa 10 dòng gần nhất)
func append_history_message(role: String, text: String) -> void:
	var clean := text.strip_edges()
	if clean == "":
		return
	_history_entries.append({ "role": role, "content": clean })
	while _history_entries.size() > MAX_VISIBLE_HISTORY:
		_history_entries.pop_front()
	_rebuild_history_list()
	if not _is_collapsed:
		_history_scroll.visible = _show_history and not _history_entries.is_empty()
		_refresh_panel_layout(true)


func clear_history_display() -> void:
	_history_entries.clear()
	_rebuild_history_list()
	if not _is_collapsed:
		_history_scroll.visible = false
		_refresh_panel_layout(true)


func set_busy(busy: bool) -> void:
	_is_busy = busy
	_send_btn.disabled = busy
	if _mic_btn != null and _mic_state == "idle":
		_mic_btn.disabled = busy
	_status_dot.text = "● Đang nghĩ..." if busy else "● Sẵn sàng"
	_status_dot.add_theme_color_override("font_color", Color(0.98, 0.78, 0.45) if busy else Color(0.52, 0.90, 0.72))
	if busy:
		_idle_elapsed = 0.0


## Cập nhật trạng thái nút 🎤 Micro: "idle" | "recording" | "transcribing"
func set_mic_state(state: String) -> void:
	_mic_state = state
	_idle_elapsed = 0.0
	if _mic_btn == null:
		return
	match state:
		"recording":
			_mic_btn.text = "⏹"
			_mic_btn.disabled = false
			_mic_btn.tooltip_text = "Đang thu âm... Bấm lần nữa để dừng và gửi cho Lumia"
			_status_dot.text = "● Đang nghe..."
			_status_dot.add_theme_color_override("font_color", Color(1.0, 0.45, 0.48))
		"transcribing":
			_mic_btn.text = "…"
			_mic_btn.disabled = true
			_mic_btn.tooltip_text = "Whisper đang nhận diện giọng nói tiếng Việt..."
			_status_dot.text = "● Đang nghe hiểu..."
			_status_dot.add_theme_color_override("font_color", Color(0.98, 0.82, 0.45))
		_:
			_mic_btn.text = "🎤"
			_mic_btn.disabled = _is_busy
			_mic_btn.tooltip_text = "Nói chuyện qua Micro (Whisper tiếng Việt offline)"
			if not _is_busy:
				_status_dot.text = "● Sẵn sàng"
				_status_dot.add_theme_color_override("font_color", Color(0.52, 0.90, 0.72))


## Hiển thị hoặc ẩn huy hiệu đính kèm ảnh/màn hình phía trên ô nhập liệu
func set_attached_image(label_text: String) -> void:
	var clean := label_text.strip_edges()
	_has_attachment = (clean != "")
	_idle_elapsed = 0.0
	if _attach_bar == null:
		return
	if _has_attachment:
		if _is_collapsed:
			_apply_collapsed_state(false, false)
		_attach_label.text = "📷 Đính kèm: %s" % clean
		_attach_bar.visible = true
	else:
		_attach_bar.visible = false
	_refresh_panel_layout(true)


func has_attached_image() -> bool:
	return _has_attachment


func _update_tts_btn_ui() -> void:
	if _tts_toggle_btn == null:
		return
	_tts_toggle_btn.text = "🔊" if _tts_enabled else "🔇"
	_tts_toggle_btn.tooltip_text = "Giọng nói Lumia: ĐANG BẬT (bấm để tắt)" if _tts_enabled else "Giọng nói Lumia: ĐANG TẮT (bấm để bật)"


## Đồng bộ hiển thị nút 3D/2D trên thanh tiêu đề và công tắc trong bảng Cài đặt
func set_render_mode_ui(mode: String) -> void:
	_render_mode = "2d" if mode.strip_edges().to_lower() == "2d" else "3d"
	if _render_mode_3d_check != null:
		_render_mode_3d_check.button_pressed = (_render_mode == "3d")
	_update_render_mode_btn_ui()


func _update_render_mode_btn_ui() -> void:
	if _render_mode_btn == null:
		return
	var is_3d := (_render_mode == "3d")
	_render_mode_btn.text = "3D" if is_3d else "2D"
	_render_mode_btn.tooltip_text = (
		"Đang hiển thị Lumia 3D (bấm để chuyển sang 2D ảnh tĩnh)"
		if is_3d else
		"Đang hiển thị Lumia 2D ảnh tĩnh (bấm để chuyển sang 3D)"
	)
	var bg_col := Color(0.18, 0.30, 0.44) if is_3d else Color(0.38, 0.22, 0.36)
	var fg_col := Color(0.82, 0.95, 1.0) if is_3d else Color(1.0, 0.88, 0.96)
	_render_mode_btn.add_theme_color_override("font_color", fg_col)
	_render_mode_btn.add_theme_color_override("font_hover_color", fg_col)
	_render_mode_btn.add_theme_color_override("font_pressed_color", fg_col)
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_col
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 7
	normal.content_margin_right = 7
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg_col.lightened(0.12)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_col.darkened(0.14)
	_render_mode_btn.add_theme_stylebox_override("normal", normal)
	_render_mode_btn.add_theme_stylebox_override("hover", hover)
	_render_mode_btn.add_theme_stylebox_override("pressed", pressed)
	_render_mode_btn.add_theme_stylebox_override("focus", normal)


## Nhận kết quả từ nút "Kiểm tra kết nối" (/v1/models)
func show_connection_test_result(ok: bool, models: PackedStringArray, msg: String) -> void:
	_test_conn_btn.disabled = false
	_test_conn_btn.text = "Kiểm tra kết nối"
	if ok:
		var current_m := _model_name_edit.text.strip_edges()
		if models.size() > 0:
			if current_m == "" or not models.has(current_m):
				# Tự điền model đầu tiên đang load nếu ô trống hoặc chưa khớp
				_model_name_edit.text = models[0]
				_set_conn_status("✓ Kết nối OK! Tự điền: %s" % models[0], Color(0.52, 0.92, 0.72))
			else:
				_set_conn_status("✓ Kết nối OK! Model '%s' sẵn sàng." % current_m, Color(0.52, 0.92, 0.72))
		else:
			_set_conn_status("⚠ %s" % msg, Color(0.98, 0.82, 0.45))
	else:
		_set_conn_status("✕ %s" % msg, Color(0.98, 0.55, 0.58))
	_refresh_panel_layout(true)


## Thu gọn / Mở rộng thanh chat (giữ neo góc dưới để không nhảy loạn trên màn hình)
func set_collapsed(collapsed: bool, focus_input: bool = false) -> void:
	if _is_collapsed == collapsed:
		if not collapsed and focus_input:
			_input_edit.grab_focus()
		return
	_apply_collapsed_state(collapsed, focus_input)
	_save_ui_state()


func is_collapsed() -> bool:
	return _is_collapsed


## Cho main.gd biết người dùng đang gõ chữ, kéo thanh hoặc mở Tủ đồ/Cài đặt để tránh AI tự chen ngang
func is_user_actively_editing() -> bool:
	if _is_dragging or _wardrobe_open or _settings_open or _mic_state != "idle" or _has_attachment:
		return true
	if not _is_collapsed and _input_edit != null:
		if _input_edit.has_focus() and _input_edit.text.strip_edges() != "":
			return true
	return false


func is_wardrobe_open() -> bool:
	return _wardrobe_open


func is_settings_open() -> bool:
	return _settings_open


## Mở hoặc đóng bảng Tủ đồ (tự đóng bảng Settings nếu đang mở để tránh chồng chéo UI)
func set_wardrobe_open(open: bool) -> void:
	_idle_elapsed = 0.0
	if open and _is_collapsed:
		_apply_collapsed_state(false, false)
	_wardrobe_open = open
	if _wardrobe_open:
		_settings_open = false
		_settings_box.visible = false
		_settings_feedback_lbl.visible = false
		_rebuild_wardrobe_grid()
	_wardrobe_box.visible = _wardrobe_open
	_refresh_panel_layout(true)


## Mở hoặc đóng bảng Cài đặt AI (tự đóng bảng Tủ đồ nếu đang mở)
func set_settings_open(open: bool) -> void:
	_idle_elapsed = 0.0
	if open and _is_collapsed:
		_apply_collapsed_state(false, false)
	_settings_open = open
	if _settings_open:
		_wardrobe_open = false
		_wardrobe_box.visible = false
	else:
		_settings_feedback_lbl.visible = false
	_settings_box.visible = _settings_open
	_refresh_panel_layout(true)


## Trả về Rect2 hiện tại của thanh chat (khi mở, mở Settings, hoặc khi thu gọn 52x52)
func get_interactive_rect() -> Rect2:
	if not visible:
		return Rect2()
	return Rect2(position, size)


func _apply_collapsed_state(collapsed: bool, focus_input: bool) -> void:
	var old_bottom := position.y + size.y
	var old_right := position.x + size.x
	_is_collapsed = collapsed
	_idle_elapsed = 0.0

	if collapsed:
		_wardrobe_open = false
		_wardrobe_box.visible = false
		_settings_open = false
		_settings_box.visible = false
		_expanded_box.visible = false
		_collapsed_btn.visible = true
		add_theme_stylebox_override("panel", _style_collapsed)
		custom_minimum_size = COLLAPSED_SIZE
		reset_size()
		size = COLLAPSED_SIZE
		# Giữ bong bóng gọn ở góc gần vị trí cũ của thanh
		if old_right > _usable_size.x * 0.5:
			position.x = old_right - size.x
		position.y = old_bottom - size.y
	else:
		_collapsed_btn.visible = false
		_expanded_box.visible = true
		_history_scroll.visible = _show_history and not _history_entries.is_empty()
		add_theme_stylebox_override("panel", _style_expanded)
		custom_minimum_size = Vector2(EXPANDED_WIDTH, 0.0)
		reset_size()
		var sz := get_combined_minimum_size()
		sz.x = maxf(EXPANDED_WIDTH, sz.x)
		size = sz
		# Mở rộng ngược lên trên và hướng vào trong màn hình
		if old_right > _usable_size.x * 0.5:
			position.x = old_right - size.x
		position.y = old_bottom - size.y

	_clamp_to_screen()
	if not collapsed and focus_input:
		_input_edit.grab_focus()
	_emit_rect_changed_if_needed(true)


func _refresh_panel_layout(keep_bottom_anchor: bool) -> void:
	if _is_collapsed:
		return
	var old_bottom := position.y + size.y
	reset_size()
	var sz := get_combined_minimum_size()
	sz.x = maxf(EXPANDED_WIDTH, sz.x)
	size = sz
	if keep_bottom_anchor:
		var target_y := old_bottom - size.y
		# Nếu phía trên không đủ chỗ (thanh đang đặt gần mép trên), bung xuống dưới
		if target_y < 12.0:
			position.y = 12.0
		else:
			position.y = target_y
	_clamp_to_screen()
	_emit_rect_changed_if_needed(true)


func _clamp_to_screen() -> void:
	var pad := 10.0
	position.x = clampf(position.x, pad, maxf(pad, _usable_size.x - size.x - pad))
	position.y = clampf(position.y, pad, maxf(pad, _usable_size.y - size.y - pad))


func _emit_rect_changed_if_needed(force: bool = false) -> void:
	var cur := get_interactive_rect()
	if force or cur != _last_emitted_rect:
		_last_emitted_rect = cur
		rect_changed.emit()


# ==============================================================================
# XỬ LÝ KÉO THẢ TỰ DO (HEADER KHI MỞ + BONG BÓNG KHI THU GỌN)
# ==============================================================================

func _on_header_gui_input(event: InputEvent) -> void:
	_handle_drag_event(event, false)


func _on_collapsed_gui_input(event: InputEvent) -> void:
	_handle_drag_event(event, true)


func _handle_drag_event(event: InputEvent, from_collapsed: bool) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag_candidate = true
				_is_dragging = false
				_dragging_from_collapsed = from_collapsed
				_drag_press_global = mb.global_position
				_drag_start_pos = position
				_idle_elapsed = 0.0
			else:
				if _drag_candidate or _is_dragging:
					var was_dragging := _is_dragging
					_drag_candidate = false
					_is_dragging = false
					if was_dragging:
						drag_state_changed.emit(false)
						_save_ui_state()
						_emit_rect_changed_if_needed(true)
					elif from_collapsed:
						# Click nhẹ vào nút thu gọn -> mở rộng & focus ô nhập chữ
						set_collapsed(false, true)
					accept_event()
	elif event is InputEventMouseMotion and _drag_candidate:
		var mm := event as InputEventMouseMotion
		var delta := mm.global_position - _drag_press_global
		if not _is_dragging and delta.length() > DRAG_THRESHOLD_PX:
			_is_dragging = true
			drag_state_changed.emit(true)
		if _is_dragging:
			position = _drag_start_pos + delta
			_clamp_to_screen()
			_emit_rect_changed_if_needed(false)
			accept_event()


func _input(event: InputEvent) -> void:
	# Đảm bảo nếu nhả chuột ngoài vùng control khi đang kéo thì vẫn kết thúc kéo mượt mà
	if _is_dragging and event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		position = _drag_start_pos + (mm.global_position - _drag_press_global)
		_clamp_to_screen()
		_emit_rect_changed_if_needed(false)
	elif (_drag_candidate or _is_dragging) and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			var was_dragging := _is_dragging
			var from_col := _dragging_from_collapsed
			_drag_candidate = false
			_is_dragging = false
			if was_dragging:
				drag_state_changed.emit(false)
				_save_ui_state()
				_emit_rect_changed_if_needed(true)
			elif from_col and get_interactive_rect().has_point(mb.position):
				set_collapsed(false, true)


# ==============================================================================
# DỰNG GIAO DIỆN TONE TỐI BÁN TRONG SUỐT HIỆN ĐẠI
# ==============================================================================

func _build_styles() -> void:
	_style_expanded = StyleBoxFlat.new()
	_style_expanded.bg_color = Color(0.09, 0.10, 0.15, 0.89)
	_style_expanded.border_color = Color(0.72, 0.58, 0.86, 0.56)
	_style_expanded.set_border_width_all(2)
	_style_expanded.set_corner_radius_all(16)
	_style_expanded.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	_style_expanded.shadow_size = 12
	_style_expanded.shadow_offset = Vector2(0, 4)
	_style_expanded.content_margin_left = 12
	_style_expanded.content_margin_right = 12
	_style_expanded.content_margin_top = 8
	_style_expanded.content_margin_bottom = 10

	_style_collapsed = StyleBoxFlat.new()
	_style_collapsed.bg_color = Color(0.11, 0.12, 0.19, 0.92)
	_style_collapsed.border_color = Color(0.84, 0.62, 0.90, 0.82)
	_style_collapsed.set_border_width_all(2)
	_style_collapsed.set_corner_radius_all(26)
	_style_collapsed.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	_style_collapsed.shadow_size = 10
	_style_collapsed.shadow_offset = Vector2(0, 3)
	_style_collapsed.content_margin_left = 0
	_style_collapsed.content_margin_right = 0
	_style_collapsed.content_margin_top = 0
	_style_collapsed.content_margin_bottom = 0

	add_theme_stylebox_override("panel", _style_expanded)


func _build_ui() -> void:
	_root_vbox = VBoxContainer.new()
	_root_vbox.add_theme_constant_override("separation", 0)
	add_child(_root_vbox)

	# --- 1. Nút bong bóng thu gọn (~52x52) ---
	_collapsed_btn = Button.new()
	_collapsed_btn.text = "✦\nChat"
	_collapsed_btn.visible = false
	_collapsed_btn.custom_minimum_size = COLLAPSED_SIZE
	_collapsed_btn.tooltip_text = "Bấm để mở Chat Lumia · Giữ kéo để di chuyển"
	_collapsed_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_collapsed_btn.add_theme_font_override("font", _ui_font)
	_collapsed_btn.add_theme_font_size_override("font_size", 11)
	_collapsed_btn.add_theme_color_override("font_color", Color(0.96, 0.90, 1.0))
	_collapsed_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 1.0))
	var empty_sb := StyleBoxEmpty.new()
	_collapsed_btn.add_theme_stylebox_override("normal", empty_sb)
	_collapsed_btn.add_theme_stylebox_override("hover", empty_sb)
	_collapsed_btn.add_theme_stylebox_override("pressed", empty_sb)
	_collapsed_btn.add_theme_stylebox_override("focus", empty_sb)
	_collapsed_btn.gui_input.connect(_on_collapsed_gui_input)
	_root_vbox.add_child(_collapsed_btn)

	# --- 2. Khung mở rộng ---
	_expanded_box = VBoxContainer.new()
	_expanded_box.add_theme_constant_override("separation", 8)
	_root_vbox.add_child(_expanded_box)

	# Thanh tiêu đề / Tay cầm kéo thả
	_header_bar = HBoxContainer.new()
	_header_bar.add_theme_constant_override("separation", 4)
	_header_bar.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_header_bar.tooltip_text = "Giữ chuột trái để kéo thanh chat tới bất kỳ đâu"
	_header_bar.gui_input.connect(_on_header_gui_input)
	_expanded_box.add_child(_header_bar)

	var grip := Label.new()
	grip.text = "⋮⋮ ✦ Lumia"
	grip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grip.add_theme_font_override("font", _ui_font)
	grip.add_theme_font_size_override("font_size", 13)
	grip.add_theme_color_override("font_color", Color(0.95, 0.89, 1.0))
	_header_bar.add_child(grip)

	_status_dot = Label.new()
	_status_dot.text = "● Sẵn sàng"
	_status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_dot.add_theme_font_override("font", _ui_font)
	_status_dot.add_theme_font_size_override("font_size", 11)
	_status_dot.add_theme_color_override("font_color", Color(0.52, 0.90, 0.72))
	_header_bar.add_child(_status_dot)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_bar.add_child(spacer)

	_render_mode_btn = _make_dark_button("3D", Color(0.18, 0.30, 0.44), Color(0.82, 0.95, 1.0))
	_render_mode_btn.custom_minimum_size = Vector2(34, 26)
	_render_mode_btn.pressed.connect(func():
		_idle_elapsed = 0.0
		var next_mode := "2d" if _render_mode == "3d" else "3d"
		set_render_mode_ui(next_mode)
		render_mode_toggled.emit(_render_mode)
	)
	_header_bar.add_child(_render_mode_btn)
	_update_render_mode_btn_ui()

	_resize_btn = _make_dark_button("⤢", Color(0.22, 0.24, 0.36), Color(0.84, 0.94, 1.0))
	_resize_btn.custom_minimum_size = Vector2(30, 26)
	_resize_btn.tooltip_text = "Thu phóng Lumia (kéo góc to/nhỏ trực tiếp rồi Xác nhận)"
	_resize_btn.pressed.connect(func():
		_idle_elapsed = 0.0
		resize_requested.emit()
	)
	_header_bar.add_child(_resize_btn)

	_tts_toggle_btn = _make_dark_button("🔊", Color(0.18, 0.26, 0.30), Color(0.76, 0.96, 0.90))
	_tts_toggle_btn.custom_minimum_size = Vector2(30, 26)
	_tts_toggle_btn.tooltip_text = "Bật/tắt giọng nói tiếng Việt của Lumia (Piper TTS offline)"
	_tts_toggle_btn.pressed.connect(func():
		_idle_elapsed = 0.0
		_tts_enabled = not _tts_enabled
		if _tts_enabled_check != null:
			_tts_enabled_check.button_pressed = _tts_enabled
		_update_tts_btn_ui()
		tts_toggled.emit(_tts_enabled)
	)
	_header_bar.add_child(_tts_toggle_btn)

	_history_toggle_btn = _make_dark_button("Lịch sử", Color(0.18, 0.20, 0.29), Color(0.84, 0.87, 0.96))
	_history_toggle_btn.tooltip_text = "Bật/tắt khung xem lại 5–10 tin nhắn gần nhất"
	_history_toggle_btn.pressed.connect(_on_toggle_history)
	_header_bar.add_child(_history_toggle_btn)

	_wardrobe_toggle_btn = _make_dark_button("👗", Color(0.26, 0.19, 0.32), Color(1.0, 0.88, 0.96))
	_wardrobe_toggle_btn.custom_minimum_size = Vector2(32, 26)
	_wardrobe_toggle_btn.tooltip_text = "Mở nhanh Tủ đồ (Wardrobe) đổi trang phục Lumia"
	_wardrobe_toggle_btn.pressed.connect(_on_toggle_wardrobe)
	_header_bar.add_child(_wardrobe_toggle_btn)

	_settings_toggle_btn = _make_dark_button("⚙", Color(0.20, 0.20, 0.30), Color(0.95, 0.86, 1.0))
	_settings_toggle_btn.custom_minimum_size = Vector2(30, 26)
	_settings_toggle_btn.tooltip_text = "Cài đặt AI (LM Studio, Prompt, Temperature, Timer)"
	_settings_toggle_btn.pressed.connect(_on_toggle_settings)
	_header_bar.add_child(_settings_toggle_btn)

	_collapse_btn = _make_dark_button("−", Color(0.20, 0.20, 0.28), Color(0.90, 0.90, 0.96))
	_collapse_btn.custom_minimum_size = Vector2(28, 26)
	_collapse_btn.tooltip_text = "Thu gọn thành nút bong bóng nhỏ"
	_collapse_btn.pressed.connect(func(): set_collapsed(true, false))
	_header_bar.add_child(_collapse_btn)

	# --- 2a0. Ngăn Tủ đồ mở nhanh (ẩn mặc định, bật khi bấm 👗) ---
	_build_wardrobe_section()

	# --- 2a. Ngăn Cài đặt AI (ẩn mặc định, bật khi bấm ⚙) ---
	_build_settings_section()

	# --- 2b. Vùng lịch sử chat ngắn gọn (5–10 tin gần nhất) ---
	_history_scroll = ScrollContainer.new()
	_history_scroll.custom_minimum_size = Vector2(0, 128)
	_history_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_history_scroll.visible = false
	var hist_panel_style := StyleBoxFlat.new()
	hist_panel_style.bg_color = Color(0.05, 0.06, 0.10, 0.72)
	hist_panel_style.border_color = Color(0.32, 0.30, 0.45, 0.50)
	hist_panel_style.set_border_width_all(1)
	hist_panel_style.set_corner_radius_all(10)
	hist_panel_style.content_margin_left = 8
	hist_panel_style.content_margin_right = 8
	hist_panel_style.content_margin_top = 6
	hist_panel_style.content_margin_bottom = 6
	_history_scroll.add_theme_stylebox_override("panel", hist_panel_style)
	_expanded_box.add_child(_history_scroll)

	_history_list = VBoxContainer.new()
	_history_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history_list.add_theme_constant_override("separation", 5)
	_history_scroll.add_child(_history_list)

	# --- 2b2. Huy hiệu đính kèm ảnh/chụp màn hình (ẩn mặc định) ---
	_attach_bar = HBoxContainer.new()
	_attach_bar.visible = false
	_attach_bar.add_theme_constant_override("separation", 6)
	_expanded_box.add_child(_attach_bar)

	_attach_label = _make_label("", 11, Color(0.98, 0.84, 0.96))
	_attach_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_attach_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_attach_bar.add_child(_attach_label)

	_attach_clear_btn = _make_dark_button("✕ Bỏ ảnh", Color(0.42, 0.20, 0.26), Color(1.0, 0.88, 0.90))
	_attach_clear_btn.custom_minimum_size = Vector2(72, 24)
	_attach_clear_btn.pressed.connect(func():
		set_attached_image("")
		clear_attachment_requested.emit()
	)
	_attach_bar.add_child(_attach_clear_btn)

	# --- 2c. Thanh nhập liệu + nút Mic / Chụp màn hình / Chọn ảnh / Gửi ---
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 5)
	_expanded_box.add_child(input_row)

	_mic_btn = _make_dark_button("🎤", Color(0.24, 0.22, 0.36), Color(1.0, 0.88, 0.96))
	_mic_btn.custom_minimum_size = Vector2(34, 34)
	_mic_btn.tooltip_text = "Nói chuyện qua Micro (Whisper tiếng Việt offline)"
	_mic_btn.pressed.connect(func():
		_idle_elapsed = 0.0
		mic_toggle_requested.emit()
	)
	input_row.add_child(_mic_btn)

	_screen_btn = _make_dark_button("📷", Color(0.20, 0.26, 0.36), Color(0.84, 0.94, 1.0))
	_screen_btn.custom_minimum_size = Vector2(34, 34)
	_screen_btn.tooltip_text = "Chụp màn hình gửi cho Lumia nhìn (Vision)"
	_screen_btn.pressed.connect(func():
		_idle_elapsed = 0.0
		capture_screen_requested.emit()
	)
	input_row.add_child(_screen_btn)

	_image_btn = _make_dark_button("🖼", Color(0.22, 0.25, 0.34), Color(0.92, 0.92, 1.0))
	_image_btn.custom_minimum_size = Vector2(34, 34)
	_image_btn.tooltip_text = "Chọn file ảnh từ máy tính gửi cho Lumia xem"
	_image_btn.pressed.connect(func():
		_idle_elapsed = 0.0
		pick_image_requested.emit()
	)
	input_row.add_child(_image_btn)

	_input_edit = _make_dark_line_edit("Nhắn, nói 🎤 hoặc gửi ảnh 📷...")
	_input_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input_edit.custom_minimum_size = Vector2(0, 34)
	_input_edit.text_submitted.connect(_on_submit_message)
	_input_edit.text_changed.connect(func(_t: String): _idle_elapsed = 0.0)
	input_row.add_child(_input_edit)

	_send_btn = _make_dark_button("Gửi", Color(0.76, 0.44, 0.78), Color(1.0, 1.0, 1.0))
	_send_btn.custom_minimum_size = Vector2(54, 34)
	_send_btn.pressed.connect(func(): _on_submit_message(_input_edit.text))
	input_row.add_child(_send_btn)


## Dựng bảng chọn nhanh Tủ đồ (Wardrobe) nằm gọn phía trên thanh chat
func _build_wardrobe_section() -> void:
	_wardrobe_box = VBoxContainer.new()
	_wardrobe_box.visible = false
	_wardrobe_box.add_theme_constant_override("separation", 6)
	_expanded_box.add_child(_wardrobe_box)

	var sep_top := HSeparator.new()
	_wardrobe_box.add_child(sep_top)

	var w_header := HBoxContainer.new()
	w_header.add_theme_constant_override("separation", 6)
	_wardrobe_box.add_child(w_header)

	var w_title := _make_label("👗 Tủ đồ của Lumia", 12, Color(0.98, 0.82, 0.94))
	w_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_header.add_child(w_title)

	var refresh_btn := _make_dark_button("↻ Quét lại", Color(0.19, 0.24, 0.36), Color(0.84, 0.92, 1.0))
	refresh_btn.tooltip_text = "Quét lại thư mục res://assets/outfits/ để nhận bộ đồ mới"
	refresh_btn.pressed.connect(func():
		_idle_elapsed = 0.0
		wardrobe_refresh_requested.emit()
	)
	w_header.add_child(refresh_btn)

	_wardrobe_grid = GridContainer.new()
	_wardrobe_grid.columns = 3
	_wardrobe_grid.add_theme_constant_override("h_separation", 8)
	_wardrobe_grid.add_theme_constant_override("v_separation", 8)
	_wardrobe_box.add_child(_wardrobe_grid)

	_wardrobe_status_lbl = _make_label("", 11, Color(0.68, 0.88, 0.80))
	_wardrobe_status_lbl.visible = false
	_wardrobe_box.add_child(_wardrobe_status_lbl)

	var sep_bot := HSeparator.new()
	_wardrobe_box.add_child(sep_bot)


## Tự động sinh danh sách nút trang phục kèm ảnh thumbnail idle.png & làm nổi bật bộ đang mặc
func _rebuild_wardrobe_grid() -> void:
	if _wardrobe_grid == null or _outfit_manager == null:
		return
	for ch in _wardrobe_grid.get_children():
		_wardrobe_grid.remove_child(ch)
		ch.queue_free()

	var outfits := _outfit_manager.get_available_outfits()
	for o_name in outfits:
		var is_active := (o_name == _outfit_manager.current_outfit)
		var card := Button.new()
		card.custom_minimum_size = Vector2(114, 98)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.tooltip_text = "Đổi sang bộ %s" % OutfitManager.get_outfit_display_name(o_name)

		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.28, 0.19, 0.34, 0.96) if is_active else Color(0.13, 0.14, 0.21, 0.92)
		s.border_color = Color(0.95, 0.64, 0.86, 1.0) if is_active else Color(0.36, 0.34, 0.48, 0.72)
		s.set_border_width_all(2 if is_active else 1)
		s.set_corner_radius_all(12)
		s.content_margin_left = 4
		s.content_margin_right = 4
		s.content_margin_top = 4
		s.content_margin_bottom = 4
		var sh := s.duplicate() as StyleBoxFlat
		sh.bg_color = s.bg_color.lightened(0.10)
		sh.border_color = Color(0.96, 0.74, 0.90, 0.95)
		card.add_theme_stylebox_override("normal", s)
		card.add_theme_stylebox_override("hover", sh)
		card.add_theme_stylebox_override("pressed", s)
		card.add_theme_stylebox_override("focus", s)

		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.add_theme_constant_override("separation", 3)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(vb)

		var thumb := TextureRect.new()
		thumb.texture = _outfit_manager.get_preview_texture(o_name)
		thumb.custom_minimum_size = Vector2(54, 54)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(thumb)

		var name_lbl := Label.new()
		var display := OutfitManager.get_outfit_display_name(o_name)
		name_lbl.text = ("✓ " if is_active else "") + display
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.add_theme_font_override("font", _ui_font)
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.98) if is_active else Color(0.84, 0.86, 0.94))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(name_lbl)

		var captured := o_name
		card.pressed.connect(func():
			_idle_elapsed = 0.0
			outfit_selected.emit(captured)
		)
		_wardrobe_grid.add_child(card)

	if _wardrobe_status_lbl != null:
		_wardrobe_status_lbl.text = "Đang mặc: %s · Tổng %d bộ đồ" % [
			OutfitManager.get_outfit_display_name(_outfit_manager.current_outfit),
			outfits.size()
		]
		_wardrobe_status_lbl.visible = true


func _on_outfits_reloaded(_outfits: PackedStringArray) -> void:
	_rebuild_wardrobe_grid()
	if _wardrobe_open:
		_refresh_panel_layout(true)


func _on_active_outfit_changed(_new_outfit: String) -> void:
	_rebuild_wardrobe_grid()


func _build_settings_section() -> void:
	_settings_box = VBoxContainer.new()
	_settings_box.visible = false
	_settings_box.add_theme_constant_override("separation", 6)
	_expanded_box.add_child(_settings_box)

	var sep_top := HSeparator.new()
	_settings_box.add_child(sep_top)

	var hdr := _make_label("⚙ Cài đặt AI (lưu trực tiếp vào character_config.json)", 12, Color(0.92, 0.78, 1.0))
	_settings_box.add_child(hdr)

	# API URL
	_settings_box.add_child(_make_label("API URL:", 11, Color(0.76, 0.80, 0.90)))
	_api_url_edit = _make_dark_line_edit("http://localhost:1234/v1/chat/completions")
	_settings_box.add_child(_api_url_edit)

	# Model Name + nút Kiểm tra kết nối
	_settings_box.add_child(_make_label("Model Name:", 11, Color(0.76, 0.80, 0.90)))
	var model_row := HBoxContainer.new()
	model_row.add_theme_constant_override("separation", 6)
	_settings_box.add_child(model_row)

	_model_name_edit = _make_dark_line_edit("qwen3.5-9b")
	_model_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	model_row.add_child(_model_name_edit)

	_test_conn_btn = _make_dark_button("Kiểm tra kết nối", Color(0.20, 0.34, 0.48), Color(0.92, 0.97, 1.0))
	_test_conn_btn.pressed.connect(_on_test_connection_pressed)
	model_row.add_child(_test_conn_btn)

	_conn_status_lbl = _make_label("", 11, Color(0.72, 0.84, 0.96))
	_conn_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_conn_status_lbl.visible = false
	_settings_box.add_child(_conn_status_lbl)

	# System Prompt nhiều dòng
	_settings_box.add_child(_make_label("System Prompt (Tính cách & cách xưng hô Lumia):", 11, Color(0.76, 0.80, 0.90)))
	_system_prompt_edit = TextEdit.new()
	_system_prompt_edit.custom_minimum_size = Vector2(0, 92)
	_system_prompt_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_system_prompt_edit.add_theme_font_override("font", _ui_font)
	_system_prompt_edit.add_theme_font_size_override("font_size", 12)
	_system_prompt_edit.add_theme_color_override("font_color", Color(0.93, 0.94, 0.98))
	var te_style := StyleBoxFlat.new()
	te_style.bg_color = Color(0.05, 0.06, 0.10, 0.95)
	te_style.border_color = Color(0.38, 0.36, 0.52, 0.8)
	te_style.set_border_width_all(1)
	te_style.set_corner_radius_all(8)
	te_style.content_margin_left = 8
	te_style.content_margin_right = 8
	te_style.content_margin_top = 6
	te_style.content_margin_bottom = 6
	_system_prompt_edit.add_theme_stylebox_override("normal", te_style)
	_settings_box.add_child(_system_prompt_edit)

	# Temperature Slider (0.1 - 1.2) + số trực tiếp
	var temp_row := HBoxContainer.new()
	temp_row.add_theme_constant_override("separation", 8)
	_settings_box.add_child(temp_row)

	temp_row.add_child(_make_label("Temperature:", 11, Color(0.76, 0.80, 0.90)))
	_temp_slider = HSlider.new()
	_temp_slider.min_value = 0.1
	_temp_slider.max_value = 1.2
	_temp_slider.step = 0.05
	_temp_slider.value = 0.75
	_temp_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_temp_slider.value_changed.connect(func(v: float):
		_temp_val_lbl.text = "%.2f" % v
	)
	temp_row.add_child(_temp_slider)

	_temp_val_lbl = _make_label("0.75", 12, Color(0.98, 0.86, 0.62))
	_temp_val_lbl.custom_minimum_size = Vector2(36, 0)
	_temp_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	temp_row.add_child(_temp_val_lbl)

	# Max Tokens (64 - 1024, mặc định 250) + Chu kỳ tự suy nghĩ (giây, mặc định 60)
	var num_row := HBoxContainer.new()
	num_row.add_theme_constant_override("separation", 8)
	_settings_box.add_child(num_row)

	num_row.add_child(_make_label("Max Tokens:", 11, Color(0.76, 0.80, 0.90)))
	_max_tokens_spin = SpinBox.new()
	_max_tokens_spin.min_value = 64
	_max_tokens_spin.max_value = 1024
	_max_tokens_spin.step = 16
	_max_tokens_spin.value = 250
	_max_tokens_spin.tooltip_text = "Số token tối đa mỗi câu trả lời (64–1024). Nếu bật thinking của Qwen3.5 nên đặt 300–512."
	_max_tokens_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	num_row.add_child(_max_tokens_spin)

	num_row.add_child(_make_label("Chu kỳ (s):", 11, Color(0.76, 0.80, 0.90)))
	_auto_interval_spin = SpinBox.new()
	_auto_interval_spin.min_value = 15
	_auto_interval_spin.max_value = 600
	_auto_interval_spin.step = 5
	_auto_interval_spin.value = 60
	_auto_interval_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	num_row.add_child(_auto_interval_spin)

	# Công tắc Bật/Tắt AI tự hành động
	_auto_enabled_check = CheckButton.new()
	_auto_enabled_check.text = "Bật AI tự hành động (Autonomous Brain)"
	_auto_enabled_check.button_pressed = true
	_auto_enabled_check.add_theme_font_override("font", _ui_font)
	_auto_enabled_check.add_theme_font_size_override("font_size", 12)
	_auto_enabled_check.add_theme_color_override("font_color", Color(0.88, 0.90, 0.98))
	_settings_box.add_child(_auto_enabled_check)

	# Công tắc Bật/Tắt Tự ghi nhớ ký ức dài hạn (Auto-Memory)
	_auto_memory_check = CheckButton.new()
	_auto_memory_check.text = "Tự ghi nhớ ký ức dài hạn (Auto-Memory)"
	_auto_memory_check.button_pressed = true
	_auto_memory_check.add_theme_font_override("font", _ui_font)
	_auto_memory_check.add_theme_font_size_override("font_size", 12)
	_auto_memory_check.add_theme_color_override("font_color", Color(0.88, 0.90, 0.98))
	_settings_box.add_child(_auto_memory_check)

	# Công tắc Bật/Tắt Nhận biết ứng dụng đang mở (Windows 11)
	_window_aware_check = CheckButton.new()
	_window_aware_check.text = "Nhận biết ứng dụng đang mở (Windows 11)"
	_window_aware_check.button_pressed = true
	_window_aware_check.add_theme_font_override("font", _ui_font)
	_window_aware_check.add_theme_font_size_override("font_size", 12)
	_window_aware_check.add_theme_color_override("font_color", Color(0.88, 0.90, 0.98))
	_settings_box.add_child(_window_aware_check)

	# Công tắc Bật/Tắt Giọng nói tiếng Việt offline (Piper TTS)
	_tts_enabled_check = CheckButton.new()
	_tts_enabled_check.text = "Bật giọng nói tiếng Việt offline (Piper TTS)"
	_tts_enabled_check.button_pressed = true
	_tts_enabled_check.add_theme_font_override("font", _ui_font)
	_tts_enabled_check.add_theme_font_size_override("font_size", 12)
	_tts_enabled_check.add_theme_color_override("font_color", Color(0.88, 0.90, 0.98))
	_settings_box.add_child(_tts_enabled_check)

	# Công tắc chuyển đổi chế độ hiển thị 3D / 2D ảnh tĩnh
	_render_mode_3d_check = CheckButton.new()
	_render_mode_3d_check.text = "Hiển thị nhân vật 3D (tắt = 2D ảnh tĩnh)"
	_render_mode_3d_check.button_pressed = true
	_render_mode_3d_check.add_theme_font_override("font", _ui_font)
	_render_mode_3d_check.add_theme_font_size_override("font_size", 12)
	_render_mode_3d_check.add_theme_color_override("font_color", Color(0.88, 0.90, 0.98))
	_settings_box.add_child(_render_mode_3d_check)

	# Nhóm tương tác màn hình Windows 11 (leo cửa sổ, ôm chuột, icon Desktop & DND)
	var desk_hdr := _make_label("🖥 Tương tác cửa sổ, thư mục & con trỏ chuột:", 11, Color(0.82, 0.92, 1.0))
	_settings_box.add_child(desk_hdr)

	var desk_scroll := ScrollContainer.new()
	desk_scroll.custom_minimum_size = Vector2(0, 124)
	desk_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings_box.add_child(desk_scroll)

	var desk_vb := VBoxContainer.new()
	desk_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desk_vb.add_theme_constant_override("separation", 2)
	desk_scroll.add_child(desk_vb)

	_window_climb_check = _make_setting_check("Cho phép leo & ngồi lên mép cửa sổ", true)
	desk_vb.add_child(_window_climb_check)

	_cursor_hug_check = _make_setting_check("Cho phép đuổi & ôm con trỏ chuột (chỉ bám theo, không kéo chuột)", true)
	desk_vb.add_child(_cursor_hug_check)

	_desktop_icons_check = _make_setting_check("Tương tác icon thư mục ngoài Desktop", true)
	desk_vb.add_child(_desktop_icons_check)

	_dnd_check = _make_setting_check("Đừng làm phiền (tạm dừng quậy màn hình)", false)
	desk_vb.add_child(_dnd_check)

	# Hai nút hành động nhanh: Lưu & Áp dụng + Xóa lịch sử chat tạm
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	_settings_box.add_child(btn_row)

	var save_btn := _make_dark_button("Lưu & Áp dụng", Color(0.24, 0.52, 0.42), Color(1.0, 1.0, 1.0))
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.pressed.connect(_on_save_settings_pressed)
	btn_row.add_child(save_btn)

	var clear_btn := _make_dark_button("Xóa lịch sử chat tạm", Color(0.46, 0.24, 0.28), Color(1.0, 0.92, 0.94))
	clear_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_btn.pressed.connect(_on_clear_history_pressed)
	btn_row.add_child(clear_btn)

	_settings_feedback_lbl = _make_label("", 11, Color(0.55, 0.92, 0.72))
	_settings_feedback_lbl.visible = false
	_settings_box.add_child(_settings_feedback_lbl)

	var sep_bot := HSeparator.new()
	_settings_box.add_child(sep_bot)


func _make_label(txt: String, font_size: int, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_override("font", _ui_font)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	return lbl


func _make_setting_check(txt: String, default_val: bool) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = txt
	cb.button_pressed = default_val
	cb.add_theme_font_override("font", _ui_font)
	cb.add_theme_font_size_override("font_size", 11)
	cb.add_theme_color_override("font_color", Color(0.88, 0.91, 0.99))
	return cb


func _make_dark_line_edit(placeholder: String) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.add_theme_font_override("font", _ui_font)
	le.add_theme_font_size_override("font_size", 12)
	le.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	le.add_theme_color_override("font_placeholder_color", Color(0.54, 0.56, 0.66))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.05, 0.06, 0.10, 0.95)
	normal.border_color = Color(0.36, 0.34, 0.50, 0.85)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(9)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = Color(0.80, 0.56, 0.90, 0.95)
	focus.set_border_width_all(2)
	le.add_theme_stylebox_override("normal", normal)
	le.add_theme_stylebox_override("focus", focus)
	return le


func _make_dark_button(txt: String, bg_col: Color, fg_col: Color) -> Button:
	var btn := Button.new()
	btn.text = txt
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
	hover.bg_color = bg_col.lightened(0.12)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_col.darkened(0.14)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", normal)
	return btn


func _rebuild_history_list() -> void:
	if _history_list == null:
		return
	for ch in _history_list.get_children():
		_history_list.remove_child(ch)
		ch.queue_free()
	for entry in _history_entries:
		var role := String(entry.get("role", ""))
		var content := String(entry.get("content", ""))
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_override("font", _ui_font)
		lbl.add_theme_font_size_override("font_size", 12)
		if role == "user":
			lbl.text = "Bạn: %s" % content
			lbl.add_theme_color_override("font_color", Color(0.68, 0.87, 1.0))
		else:
			lbl.text = "Lumia: %s" % content
			lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.90))
		_history_list.add_child(lbl)
	# Cuộn xuống dòng mới nhất
	call_deferred("_scroll_history_bottom")


func _scroll_history_bottom() -> void:
	if _history_scroll != null and _history_scroll.visible:
		var sb := _history_scroll.get_v_scroll_bar()
		if sb != null:
			_history_scroll.scroll_vertical = int(sb.max_value)


func _update_history_btn_style() -> void:
	if _history_toggle_btn == null:
		return
	_history_toggle_btn.text = "Lịch sử ▾" if _show_history else "Lịch sử"


func _set_conn_status(msg: String, col: Color) -> void:
	_conn_status_lbl.text = msg
	_conn_status_lbl.add_theme_color_override("font_color", col)
	_conn_status_lbl.visible = (msg != "")


func _on_submit_message(raw_text: String) -> void:
	var txt := raw_text.strip_edges()
	if txt == "" and not _has_attachment:
		return
	_idle_elapsed = 0.0
	_input_edit.clear()
	message_submitted.emit(txt)


func _on_toggle_history() -> void:
	_idle_elapsed = 0.0
	_show_history = not _show_history
	_history_scroll.visible = _show_history and not _history_entries.is_empty()
	_update_history_btn_style()
	_refresh_panel_layout(true)
	_save_ui_state()


func _on_toggle_wardrobe() -> void:
	set_wardrobe_open(not _wardrobe_open)


func _on_toggle_settings() -> void:
	set_settings_open(not _settings_open)


func _on_test_connection_pressed() -> void:
	_idle_elapsed = 0.0
	_test_conn_btn.disabled = true
	_test_conn_btn.text = "Đang thử..."
	_set_conn_status("Đang kiểm tra /v1/models...", Color(0.80, 0.86, 0.98))
	test_connection_requested.emit(_api_url_edit.text.strip_edges())


func _on_save_settings_pressed() -> void:
	_idle_elapsed = 0.0
	var cfg := {
		"api_url": _api_url_edit.text.strip_edges(),
		"model_name": _model_name_edit.text.strip_edges(),
		"system_prompt": _system_prompt_edit.text.strip_edges(),
		"temperature": snappedf(_temp_slider.value, 0.05),
		"max_tokens": int(_max_tokens_spin.value),
		"autonomous_interval_sec": int(_auto_interval_spin.value),
		"autonomous_enabled": _auto_enabled_check.button_pressed,
		"auto_memory_enabled": _auto_memory_check.button_pressed,
		"window_awareness_enabled": _window_aware_check.button_pressed,
		"allow_window_climb": _window_climb_check.button_pressed,
		"allow_cursor_hug": _cursor_hug_check.button_pressed,
		"allow_cursor_playful_tug": false,
		"allow_desktop_icons": _desktop_icons_check.button_pressed,
		"do_not_disturb": _dnd_check.button_pressed,
		"tts_enabled": _tts_enabled_check.button_pressed,
		"render_mode": "3d" if _render_mode_3d_check.button_pressed else "2d",
	}
	set_render_mode_ui(String(cfg["render_mode"]))
	settings_updated.emit(cfg)
	_settings_feedback_lbl.text = "✓ Đã lưu & áp dụng ngay!"
	_settings_feedback_lbl.visible = true
	_refresh_panel_layout(true)


func _on_clear_history_pressed() -> void:
	_idle_elapsed = 0.0
	clear_history_requested.emit()
	_settings_feedback_lbl.text = "✓ Đã xóa lịch sử tạm (giữ nguyên core_memory)."
	_settings_feedback_lbl.visible = true
	_refresh_panel_layout(true)


# ==============================================================================
# LƯU / ĐỌC VỊ TRÍ & TRẠNG THÁI GIAO DIỆN TẠI user://ui_state.json
# ==============================================================================

func _load_ui_state() -> Dictionary:
	if not FileAccess.file_exists(UI_STATE_PATH):
		return {}
	var f := FileAccess.open(UI_STATE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(txt) == OK and j.data is Dictionary:
		return j.data
	return {}


func _save_ui_state() -> void:
	var state := {
		"pos_x": position.x,
		"pos_y": position.y,
		"collapsed": _is_collapsed,
		"show_history": _show_history,
	}
	var f := FileAccess.open(UI_STATE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(state, "\t"))
	f.close()
