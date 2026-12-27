class_name SpeechBubble
extends Control

## Bong bóng thoại phong cách anime bo góc mềm mại, tự co giãn theo độ dài chữ,
## bám theo đầu Lumia và tự ẩn sau 12 giây.

const MIN_WIDTH := 68.0
const MAX_WIDTH := 300.0
const TAIL_HEIGHT := 11.0
const PADDING_X := 14.0
const PADDING_Y := 10.0
const FONT_SIZE := 14
const LINE_SPACING := 3

var _panel: Panel
var _label: Label
var _hide_timer: Timer
var _dot_timer: Timer
var _fade_tween: Tween
var _dot_count: int = 1
var _is_thinking: bool = false
var _tail_offset_x: float = 0.0
var _ui_font: SystemFont


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ui_font = SystemFont.new()
	_ui_font.font_names = PackedStringArray(["Segoe UI", "Tahoma", "Arial"])

	_panel = get_node_or_null("BubblePanel") as Panel
	if _panel == null:
		_panel = Panel.new()
		_panel.name = "BubblePanel"
		add_child(_panel)

	# Giao diện bo góc phong cách anime pastel ấm áp
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 0.985, 0.975, 0.95)
	style.border_color = Color(0.93, 0.67, 0.77, 0.98)
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.shadow_color = Color(0.25, 0.14, 0.22, 0.22)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 2)
	style.content_margin_left = PADDING_X
	style.content_margin_right = PADDING_X
	style.content_margin_top = PADDING_Y
	style.content_margin_bottom = PADDING_Y
	_panel.add_theme_stylebox_override("panel", style)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_label = _panel.get_node_or_null("MessageLabel") as Label
	if _label == null:
		_label = Label.new()
		_label.name = "MessageLabel"
		_panel.add_child(_label)
	_label.add_theme_font_override("font", _ui_font)
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_constant_override("line_spacing", LINE_SPACING)
	_label.add_theme_color_override("font_color", Color(0.22, 0.15, 0.22, 1.0))
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_hide_timer = Timer.new()
	_hide_timer.one_shot = true
	_hide_timer.timeout.connect(_on_hide_timeout)
	add_child(_hide_timer)

	_dot_timer = Timer.new()
	_dot_timer.wait_time = 0.42
	_dot_timer.timeout.connect(_on_dot_tick)
	add_child(_dot_timer)


func _draw() -> void:
	if not visible or _panel == null:
		return
	# Vẽ đuôi bong bóng thoại nhỏ chỉ xuống đầu Lumia
	var base_y := _panel.size.y - 2.0
	var cx := clampf(_panel.size.x * 0.5 + _tail_offset_x, 20.0, maxf(20.0, _panel.size.x - 20.0))
	var pts := PackedVector2Array([
		Vector2(cx - 9.0, base_y),
		Vector2(cx + 9.0, base_y),
		Vector2(cx, base_y + TAIL_HEIGHT),
	])
	draw_colored_polygon(pts, Color(1.0, 0.985, 0.975, 0.95))
	draw_line(Vector2(cx - 9.0, base_y + 1.0), Vector2(cx, base_y + TAIL_HEIGHT), Color(0.93, 0.67, 0.77, 0.98), 2.0, true)
	draw_line(Vector2(cx + 9.0, base_y + 1.0), Vector2(cx, base_y + TAIL_HEIGHT), Color(0.93, 0.67, 0.77, 0.98), 2.0, true)


## Hiện trạng thái chờ "..." động khi đang đợi Qwen3.5-9B trả lời
func show_thinking() -> void:
	_is_thinking = true
	_hide_timer.stop()
	_kill_fade_tween()
	_dot_count = 1
	_set_bubble_text(".")
	visible = true
	modulate.a = 1.0
	_dot_timer.start()
	queue_redraw()


## Hiện lời thoại sạch trên bong bóng, tự ẩn sau duration giây (mặc định 12s)
func show_message(text: String, duration: float = 12.0) -> void:
	var clean := text.strip_edges()
	if clean == "":
		return
	_is_thinking = false
	_dot_timer.stop()
	_kill_fade_tween()
	_set_bubble_text(clean)
	visible = true
	modulate.a = 0.0
	scale = Vector2(0.92, 0.92)
	pivot_offset = Vector2(size.x * 0.5, size.y)

	_fade_tween = create_tween()
	_fade_tween.set_parallel(true)
	_fade_tween.tween_property(self, "modulate:a", 1.0, 0.16)
	_fade_tween.tween_property(self, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_hide_timer.start(maxf(2.0, duration))
	queue_redraw()


func hide_immediately() -> void:
	_is_thinking = false
	_dot_timer.stop()
	_hide_timer.stop()
	_kill_fade_tween()
	visible = false
	scale = Vector2.ONE
	modulate.a = 1.0


## Bám theo đỉnh đầu Lumia và giữ trọn trong màn hình
func update_anchor(head_pos: Vector2, screen_size: Vector2) -> void:
	if not visible:
		return
	var desired_x := head_pos.x - size.x * 0.5
	var clamped_x := clampf(desired_x, 12.0, maxf(12.0, screen_size.x - size.x - 12.0))
	var desired_y := head_pos.y - size.y - 10.0
	var clamped_y := clampf(desired_y, 12.0, maxf(12.0, screen_size.y - size.y - 12.0))
	position = Vector2(clamped_x, clamped_y)
	var new_tail := head_pos.x - (clamped_x + size.x * 0.5)
	if absf(new_tail - _tail_offset_x) > 1.0:
		_tail_offset_x = new_tail
		queue_redraw()


## Trả về vùng tương tác để tính click-through passthrough
func get_interactive_rect() -> Rect2:
	if not visible or modulate.a < 0.08:
		return Rect2()
	return Rect2(position, size)


func _set_bubble_text(txt: String) -> void:
	# 1. Đo chiều rộng tự nhiên (không ép wrap) để câu ngắn gọn ôm sát chữ
	var unwrapped := _ui_font.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE)
	var min_inner_w := MIN_WIDTH - PADDING_X * 2.0
	var max_inner_w := MAX_WIDTH - PADDING_X * 2.0
	var target_inner_w := clampf(ceilf(unwrapped.x) + 10.0, min_inner_w, max_inner_w)

	# 2. Tính chiều cao chính xác tại đúng `target_inner_w` bằng TextParagraph
	var para := TextParagraph.new()
	para.width = target_inner_w
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_GRAPHEME_BOUND
	para.alignment = HORIZONTAL_ALIGNMENT_CENTER
	para.add_string(txt, _ui_font, FONT_SIZE)
	var line_cnt := maxi(1, para.get_line_count())
	var content_h := 0.0
	for i in range(line_cnt):
		content_h += para.get_line_size(i).y
	if line_cnt > 1:
		content_h += float(line_cnt - 1) * float(LINE_SPACING)
	var font_h := _ui_font.get_height(FONT_SIZE)
	var target_inner_h := ceilf(maxf(content_h, font_h)) + 2.0

	# 3. Đặt chiều rộng Label TRƯỚC khi gán text để Label wrap theo đúng `target_inner_w`
	#    (dùng Panel thường thay vì PanelContainer nên Godot KHÔNG BAO GIỜ tự phình khung ở frame sau!)
	_label.custom_minimum_size = Vector2.ZERO
	_label.position = Vector2(PADDING_X, PADDING_Y)
	_label.size = Vector2(target_inner_w, target_inner_h)
	_label.text = txt

	# Đối chiếu số dòng thực tế của Label (phòng smart-wrap lệch 1 dòng so với TextParagraph)
	var label_lines := maxi(1, _label.get_line_count())
	var label_h := ceilf(float(label_lines) * font_h + float(maxi(0, label_lines - 1)) * float(LINE_SPACING)) + 4.0
	target_inner_h = maxf(target_inner_h, label_h)
	_label.size = Vector2(target_inner_w, target_inner_h)

	var panel_w := clampf(target_inner_w + PADDING_X * 2.0, MIN_WIDTH, MAX_WIDTH)
	var panel_h := target_inner_h + PADDING_Y * 2.0
	_panel.position = Vector2.ZERO
	_panel.custom_minimum_size = Vector2.ZERO
	_panel.size = Vector2(panel_w, panel_h)
	size = Vector2(panel_w, panel_h + TAIL_HEIGHT)
	pivot_offset = Vector2(size.x * 0.5, size.y)
	queue_redraw()


func _on_dot_tick() -> void:
	if not _is_thinking:
		_dot_timer.stop()
		return
	_dot_count = (_dot_count % 3) + 1
	_set_bubble_text(".".repeat(_dot_count))


func _on_hide_timeout() -> void:
	_kill_fade_tween()
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "modulate:a", 0.0, 0.28)
	_fade_tween.tween_callback(func():
		visible = false
		modulate.a = 1.0
	)


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
