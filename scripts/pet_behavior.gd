class_name PetBehavior
extends Node2D

## Bộ điều khiển hành vi, vật lý mượt 60 FPS & 20 hoạt ảnh 24 frame cho Lumia.
## Dùng PetAnimator (2 lớp AnimatedSprite2D crossfade + lò xo giảm chấn bậc 2):
## - Đi bộ / chạy có gia tốc & giảm tốc êm, tốc độ animation đồng bộ vận tốc (chống trượt chân).
## - Tự động phát `talk` (mấp máy môi khi nói), `listen` (khi nghe mic/xem màn hình/cậu code),
##   `vibe` (nhún nhạc + nốt nhạc ♪♫), `yawn` (ngáp buồn ngủ), `shy` (đỏ mặt khi xoa đầu nhiều),
##   `pout` (dỗi phồng má), `drag` (vẫy chân khi bị nhấc), `fall` (tóc váy bay khi rơi),
##   `dizzy` (chóng mặt nếu bị lắc mạnh lúc kéo thả!).

signal outfit_changed_by_ai(new_outfit: String)
signal desktop_comment_requested(text: String, duration_sec: float)

enum State {
	IDLE,
	WALK,
	RUN,
	SIT,
	SLEEP,
	STRETCH,
	WAVE,
	VIBE,
	LISTEN,
	YAWN,
	TALK,
	DIZZY,
	THINK,
	DRAG,
	FALL,
	CLIMB_WINDOW,
	LEDGE_SIT,
	CHASE_CURSOR,
	HUG_CURSOR,
	INSPECT_ICON,
}

const WALK_SPEED := 92.0
const RUN_SPEED := 195.0
const CLIMB_SPEED := 170.0
const FLY_SPEED := 385.0
const WALK_ACCEL := 380.0
const RUN_ACCEL := 680.0
const GRAVITY := 1750.0
const JUMP_GRAVITY := 1550.0
# Ngưỡng độ cao con trỏ chuột so với CHIỀU CAO HIỆN TẠI của Lumia:
# - <= 0.95x chiều cao thân: trong tầm với -> chạy bộ tới ôm
# - 0.95x .. 2.15x chiều cao thân: cao vừa -> chạy đà tới gần rồi bật nhảy vòng cung
# - > 2.15x chiều cao thân: trên cao quá -> cất cánh bay tới chỗ chuột
const CHASE_LOW_HEIGHT_MULT := 0.95
const CHASE_JUMP_MAX_HEIGHT_MULT := 2.15
const SCREEN_MARGIN_X := 96.0
const EMOTION_HOLD_SEC := 4.8

enum ChaseMode {
	RUN_GROUND,
	RUN_THEN_JUMP,
	JUMPING,
	FLYING,
}

var outfit_manager: OutfitManager
var desktop_world: DesktopWorldMonitor
var usable_size: Vector2 = Vector2(1920, 1032)
var ground_y: float = 1032.0

# Tùy chọn tương tác màn hình Windows 11 (đọc từ character_config.json)
var allow_window_climb: bool = true
var allow_cursor_hug: bool = true
var allow_cursor_playful_tug: bool = false
var allow_desktop_icons: bool = true
var do_not_disturb: bool = false

# Bề mặt hiện tại Lumia đang đứng/ngồi ("taskbar" | "window" | "icon")
var anchored_kind: String = "taskbar"
var anchored_hwnd: int = 0
var anchored_title: String = ""
var _anchored_win_x: float = 0.0
var _anchored_min_x: float = SCREEN_MARGIN_X
var _anchored_max_x: float = 1824.0

# Trạng thái leo cửa sổ / ôm chuột / soi icon Desktop
var _climb_target_ledge: Dictionary = {}
var _climb_phase: int = 0  # 0 = chạy tới chân cửa sổ, 1 = bám mép leo lên
var _climb_target_x: float = 0.0
var _hug_side: float = 1.0
var _hug_timer: float = 0.0
var _hug_shake_energy: float = 0.0
var _hug_last_dir: float = 0.0
var _chase_timer: float = 0.0
var _chase_mode: ChaseMode = ChaseMode.RUN_GROUND
var _chase_vel: Vector2 = Vector2.ZERO
var _fly_time: float = 0.0
var _fly_trail_timer: float = 0.0
var _icon_target: Dictionary = {}
var _icon_phase: int = 0  # 0 = đi/leo tới icon, 1 = ngồi/ngắm trên icon
var _desktop_antics_timer: float = 34.0

var current_state: State = State.IDLE
var current_emotion: String = "idle"

var lumia_3d: Lumia3DController
var preferred_render_mode: String = "3d"
var use_3d_mode: bool = true
var pet_scale: float = 1.0
var is_resizing: bool = false
var animator: PetAnimator
# Giữ thuộc tính _sprite tương thích ngược với kiểm thử & script ngoài
var _sprite: AnimatedSprite2D
var _effects: Node2D
var _ui_font: SystemFont

var _walk_target_x: float = 1200.0
var _vel_x: float = 0.0
var _action_timer: float = 0.0
var _emotion_timer: float = 0.0
var _talk_timer: float = 0.0
var _ambient_fx_timer: float = 0.0
var _fall_velocity: float = 0.0
var _drag_offset: Vector2 = Vector2.ZERO
var _last_drag_x: float = 0.0
var _last_drag_dir: float = 0.0
var _drag_shake_energy: float = 0.0
var _hop_offset_y: float = 0.0
var _ledge_seat_offset_y: float = 0.0
var _hop_tween: Tween

# Đếm chuỗi xoa đầu nhanh -> 3 lần liên tiếp làm Lumia ngại đỏ mặt (`shy`)!
var _headpat_combo: int = 0
var _headpat_combo_timer: float = 0.0


func _ready() -> void:
	_ui_font = SystemFont.new()
	_ui_font.font_names = PackedStringArray(["Segoe UI Symbol", "Segoe UI", "Arial"])

	# Nếu scene cũ vẫn còn LumiaSprite đơn lẻ thì thu gọn để dùng PetAnimator 2 lớp crossfade
	var legacy := get_node_or_null("LumiaSprite")
	if legacy != null:
		legacy.queue_free()

	animator = get_node_or_null("PetAnimator") as PetAnimator
	if animator == null:
		animator = PetAnimator.new()
		animator.name = "PetAnimator"
		add_child(animator)
	_sprite = animator.get_primary_sprite()

	lumia_3d = get_node_or_null("Lumia3DView") as Lumia3DController
	if lumia_3d == null:
		var packed_3d := ResourceLoader.load("res://scenes/lumia_3d_view.tscn") as PackedScene
		if packed_3d != null:
			lumia_3d = packed_3d.instantiate() as Lumia3DController
			add_child(lumia_3d)
	_sync_render_mode()

	_effects = get_node_or_null("EffectsLayer") as Node2D
	if _effects == null:
		_effects = Node2D.new()
		_effects.name = "EffectsLayer"
		add_child(_effects)


## Khởi tạo tham chiếu OutfitManager và kích thước vùng làm việc trừ taskbar
func setup(mgr: OutfitManager, area_size: Vector2) -> void:
	outfit_manager = mgr
	update_usable_size(area_size, true)
	if not outfit_manager.outfit_changed.is_connected(_on_outfit_changed):
		outfit_manager.outfit_changed.connect(_on_outfit_changed)
	_reload_sprite_frames(0.0)
	_apply_3d_outfit(outfit_manager.current_outfit)
	_refresh_sprite_pose(true, 0.0)


## Chuyển đổi tức thì giữa hiển thị 3D và 2D ảnh tĩnh ("3d" | "2d")
func set_render_mode(mode: String) -> void:
	preferred_render_mode = "2d" if mode.strip_edges().to_lower() == "2d" else "3d"
	if outfit_manager != null:
		_apply_3d_outfit(outfit_manager.current_outfit)
	else:
		use_3d_mode = (preferred_render_mode == "3d") and lumia_3d != null and lumia_3d.is_model_ready
		_sync_render_mode()
	set_pet_scale(pet_scale)


## Đặt tỷ lệ thu phóng trực tiếp cho cả chế độ 3D và 2D (0.50 .. 2.20)
func set_pet_scale(scale_val: float) -> void:
	pet_scale = snappedf(clampf(scale_val, 0.50, 2.20), 0.01)
	if lumia_3d != null:
		lumia_3d.set_user_scale(pet_scale)
	if animator != null:
		animator.set_user_scale(pet_scale)


func get_pet_scale() -> float:
	return pet_scale


## Bật/tắt chế độ đứng yên để người dùng kéo khung thu phóng trực tiếp
func set_resizing(active: bool) -> void:
	is_resizing = active
	if active:
		if current_state in [State.CHASE_CURSOR, State.HUG_CURSOR, State.CLIMB_WINDOW, State.INSPECT_ICON, State.WALK, State.RUN]:
			_hug_timer = 0.0
			_chase_timer = 0.0
			_climb_target_ledge = {}
			_icon_target = {}
		_vel_x = 0.0
		current_emotion = "idle"
		_emotion_timer = 0.0
		set_state(State.IDLE, 0.14)
		animator.set_facing_left(false, false)
		if lumia_3d != null:
			lumia_3d.set_facing_yaw_deg(0.0)
			lumia_3d.set_body_roll_rad(0.0)
	_refresh_sprite_pose(true, 0.0)


func get_render_mode() -> String:
	if use_3d_mode and lumia_3d != null and lumia_3d.is_model_ready:
		return "3d"
	return "2d"


func _apply_3d_outfit(outfit_name: String) -> void:
	var has_3d := lumia_3d != null and lumia_3d.is_model_ready and lumia_3d.has_3d_outfit(outfit_name)
	if has_3d:
		lumia_3d.set_outfit(outfit_name)
	use_3d_mode = (preferred_render_mode == "3d") and has_3d
	_sync_render_mode()


func _sync_render_mode() -> void:
	var show_3d := use_3d_mode and lumia_3d != null and lumia_3d.is_model_ready
	if lumia_3d != null:
		lumia_3d.set_3d_active(show_3d)
	if animator != null:
		animator.visible = not show_3d


func _reload_sprite_frames(crossfade_sec: float = 0.18) -> void:
	if outfit_manager == null or animator == null:
		return
	var sf := outfit_manager.build_sprite_frames()
	animator.set_sprite_frames(sf, crossfade_sec)
	_sprite = animator.get_primary_sprite()


func update_usable_size(area_size: Vector2, snap_to_ground: bool = false) -> void:
	usable_size = area_size
	ground_y = area_size.y
	position.x = clampf(position.x, SCREEN_MARGIN_X, maxf(SCREEN_MARGIN_X, area_size.x - SCREEN_MARGIN_X))
	if snap_to_ground or position.y > ground_y:
		position.y = ground_y
	elif position.y < ground_y - 1.0 and current_state != State.DRAG:
		set_state(State.FALL, 0.10)


func _on_outfit_changed(new_outfit: String) -> void:
	_spawn_sparkle_burst(6)
	animator.impulse_squash(Vector2(1.10, 0.90))
	_reload_sprite_frames(0.20)
	_apply_3d_outfit(new_outfit)
	_refresh_sprite_pose(true, 0.14)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)

	if _headpat_combo_timer > 0.0:
		_headpat_combo_timer -= dt
		if _headpat_combo_timer <= 0.0:
			_headpat_combo = 0

	if _talk_timer > 0.0:
		_talk_timer -= dt
		if _talk_timer <= 0.0 and current_state == State.TALK:
			set_state(State.IDLE, 0.18)

	# Tự quay lại biểu cảm trung tính sau khi hết thời gian giữ cảm xúc
	if _emotion_timer > 0.0:
		_emotion_timer -= dt
		if _emotion_timer <= 0.0:
			current_emotion = "idle"
			_refresh_sprite_pose(false, 0.22)

	# Đồng bộ bề mặt cửa sổ/icon đang bám (trượt theo cửa sổ khi bạn kéo; rơi nhẹ nếu bạn đóng/thu nhỏ!)
	if anchored_kind != "taskbar" and not (current_state in [State.DRAG, State.FALL, State.CLIMB_WINDOW, State.CHASE_CURSOR, State.HUG_CURSOR]):
		_sync_anchored_surface()

	# Nếu đang bật DND hoặc game fullscreen thì dừng ngay trò ôm chuột
	if (do_not_disturb or (desktop_world != null and desktop_world.is_fullscreen_busy())) and current_state in [State.CHASE_CURSOR, State.HUG_CURSOR]:
		_release_cursor_hug(false)

	match current_state:
		State.IDLE, State.SIT, State.LISTEN:
			_vel_x = move_toward(_vel_x, 0.0, WALK_ACCEL * dt)
			animator.set_speed_scale(1.0)
			animator.set_idle_sway_enabled(true)
			_apply_subtle_cursor_gaze()
			_tick_desktop_antics(dt)
		State.LEDGE_SIT:
			_vel_x = 0.0
			animator.set_speed_scale(1.0)
			animator.set_idle_sway_enabled(true)
			_apply_subtle_cursor_gaze()
			if _action_timer > 0.0:
				_action_timer -= dt
				if _action_timer <= 0.0:
					# Sau khi ngồi hóng trên cửa sổ một lúc -> tự đi dạo trên mép cửa sổ hoặc nhảy xuống nhẹ nhàng
					if anchored_kind == "window" and (_anchored_max_x - _anchored_min_x) >= 180.0 and randf() < 0.45:
						_start_random_move(false)
					else:
						_hop_off_ledge()
		State.CLIMB_WINDOW:
			_process_climb_window(dt)
		State.CHASE_CURSOR:
			_process_chase_cursor(dt)
		State.HUG_CURSOR:
			_process_hug_cursor(dt)
		State.INSPECT_ICON:
			_process_inspect_icon(dt)
		State.SLEEP:
			_vel_x = 0.0
			animator.set_speed_scale(1.0)
			animator.set_target_rotation(0.0)
			animator.set_idle_sway_enabled(true)
			_ambient_fx_timer -= dt
			if _ambient_fx_timer <= 0.0:
				_ambient_fx_timer = 2.1
				_spawn_floating_symbol("Zzz", Vector2(22.0 * pet_scale, -86.0 * pet_scale), Color(0.76, 0.86, 1.0, 0.95), 18, -38.0, 1.9)
		State.VIBE:
			_vel_x = 0.0
			animator.set_speed_scale(1.0)
			animator.set_target_rotation(0.0)
			animator.set_idle_sway_enabled(false)
			_ambient_fx_timer -= dt
			if _ambient_fx_timer <= 0.0:
				_ambient_fx_timer = 1.15
				var note := "♪" if randf() < 0.55 else "♫"
				var col := Color(0.98, 0.62, 0.85, 0.96) if note == "♪" else Color(0.62, 0.88, 1.0, 0.96)
				_spawn_floating_symbol(note, Vector2(randf_range(-34.0, 34.0), -138.0), col, randi_range(16, 21), -48.0, 1.45)
			if _action_timer > 0.0:
				_action_timer -= dt
				if _action_timer <= 0.0:
					set_state(State.IDLE, 0.22)
		State.WALK:
			_process_locomotion(dt, WALK_SPEED, WALK_ACCEL)
		State.RUN:
			_process_locomotion(dt, RUN_SPEED, RUN_ACCEL)
		State.STRETCH, State.WAVE, State.YAWN:
			_vel_x = 0.0
			animator.set_speed_scale(1.0)
			animator.set_target_rotation(0.0)
			animator.set_idle_sway_enabled(false)
			_action_timer -= dt
			if _action_timer <= 0.0:
				if current_state == State.YAWN and _is_late_night():
					set_state(State.SLEEP, 0.26)
				else:
					set_state(State.IDLE, 0.22)
		State.DIZZY:
			_vel_x = 0.0
			animator.set_speed_scale(1.0)
			animator.set_target_rotation(0.0)
			animator.set_idle_sway_enabled(false)
			_ambient_fx_timer -= dt
			if _ambient_fx_timer <= 0.0:
				_ambient_fx_timer = 0.65
				_spawn_floating_symbol("★", Vector2(randf_range(-32.0, 32.0), -148.0), Color(1.0, 0.86, 0.35, 0.95), 16, -26.0, 0.95)
			_action_timer -= dt
			if _action_timer <= 0.0:
				set_state(State.IDLE, 0.25)
		State.TALK:
			_vel_x = 0.0
			animator.set_speed_scale(1.0)
			animator.set_target_rotation(0.0)
			animator.set_idle_sway_enabled(true)
		State.THINK:
			_vel_x = 0.0
			animator.set_speed_scale(1.0)
			animator.set_target_rotation(0.0)
			animator.set_idle_sway_enabled(true)
		State.DRAG:
			_process_drag_physics(dt)
		State.FALL:
			_process_fall(dt)

	# Khi ngồi vắt vẻo trên mép cửa sổ / icon Desktop, hạ hông & hai tay tỳ sát đúng mép trên cửa sổ để hai chân thõng tự nhiên!
	var is_seated_on_ledge := (current_state == State.LEDGE_SIT) or (current_state == State.INSPECT_ICON and _icon_phase == 1)
	var target_seat_y := 0.0
	if is_seated_on_ledge:
		var is_3d_seat := use_3d_mode and lumia_3d != null and lumia_3d.is_model_ready
		target_seat_y = 80.0 if is_3d_seat else 26.0
	_ledge_seat_offset_y = lerpf(_ledge_seat_offset_y, target_seat_y, minf(1.0, dt * 16.0))
	if absf(_ledge_seat_offset_y - target_seat_y) < 0.25:
		_ledge_seat_offset_y = target_seat_y

	var total_offset_y := _hop_offset_y + _ledge_seat_offset_y
	animator.set_offset_y(total_offset_y)
	if use_3d_mode and lumia_3d != null and lumia_3d.is_model_ready:
		lumia_3d.set_offset_y(total_offset_y)
		var v2 := Vector2(_vel_x, _fall_velocity if current_state == State.FALL else 0.0)
		if current_state == State.DRAG:
			v2 = Vector2((position.x - _last_drag_x) / maxf(dt, 0.001), 0.0)
		elif current_state == State.HUG_CURSOR and desktop_world != null:
			v2 = desktop_world.cursor_vel * 0.42
		elif current_state == State.CHASE_CURSOR and (_chase_mode == ChaseMode.FLYING or _chase_mode == ChaseMode.JUMPING):
			v2 = _chase_vel * 0.65
		lumia_3d.set_velocity_2d(v2)
		lumia_3d.set_talking_synth(_talk_timer > 0.0 or current_state == State.TALK)


## Di chuyển mượt có gia tốc + giảm tốc mềm và đồng bộ speed_scale theo vận tốc thực (không trượt chân!)
func _process_locomotion(dt: float, max_speed: float, accel: float) -> void:
	animator.set_idle_sway_enabled(false)
	var dx := _walk_target_x - position.x
	var dist := absf(dx)
	var dir := signf(dx)
	if dist > 4.0:
		animator.set_facing_left(dir < 0.0, true)
		if lumia_3d != null:
			lumia_3d.set_facing_yaw_deg(-58.0 if dir < 0.0 else 58.0)

	# Giảm tốc êm trong 55 px cuối trước khi dừng hẳn
	var slow_zone := 75.0 if current_state == State.RUN else 48.0
	var desired_speed := max_speed * clampf(dist / slow_zone, 0.25, 1.0) * dir
	_vel_x = move_toward(_vel_x, desired_speed, accel * dt)

	# Đồng bộ tốc độ phát animation theo vận tốc bước thật
	var ratio := clampf(absf(_vel_x) / maxf(max_speed, 1.0), 0.55, 1.25)
	animator.set_speed_scale(ratio)
	# Nghiêng nhẹ theo hướng di chuyển tạo cảm giác quán tính thật
	animator.set_target_rotation(clampf(_vel_x * 0.00022, -0.055, 0.055))

	if dist <= maxf(4.0, absf(_vel_x) * dt * 1.15):
		position.x = _walk_target_x
		_vel_x = 0.0
		animator.set_speed_scale(1.0)
		animator.set_target_rotation(0.0)
		animator.impulse_squash(Vector2(1.05, 0.95))
		if anchored_kind == "window":
			_action_timer = randf_range(9.0, 16.0)
			set_state(State.LEDGE_SIT, 0.22)
		else:
			set_state(State.IDLE, 0.20)
	else:
		position.x += _vel_x * dt
		if anchored_kind == "window":
			position.x = clampf(position.x, _anchored_min_x, _anchored_max_x)
		else:
			position.x = clampf(position.x, SCREEN_MARGIN_X, maxf(SCREEN_MARGIN_X, usable_size.x - SCREEN_MARGIN_X))


## Nghiêng nhẹ tự nhiên về phía con trỏ chuột khi chuột lại gần Lumia
func _apply_subtle_cursor_gaze() -> void:
	if DisplayServer.get_name() == "headless":
		animator.set_target_rotation(0.0)
		return
	var mpos := get_viewport().get_mouse_position()
	var head := get_head_anchor()
	var delta_v := mpos - head
	if delta_v.length() < 240.0:
		var lean := clampf(delta_v.x / 240.0 * 0.042, -0.042, 0.042)
		animator.set_target_rotation(lean)
	else:
		animator.set_target_rotation(0.0)


func _process_drag_physics(dt: float) -> void:
	animator.set_idle_sway_enabled(false)
	var vx := (position.x - _last_drag_x) / maxf(dt, 0.001)
	_last_drag_x = position.x
	var target_rot := clampf(-vx * 0.00048, -0.26, 0.26)
	animator.set_target_rotation(target_rot)
	if lumia_3d != null:
		lumia_3d.set_body_roll_rad(target_rot)

	# Phát hiện lắc mạnh qua lại -> tích năng lượng để Lumia chóng mặt (`dizzy`) lúc thả ra!
	var cur_dir := signf(vx)
	if absf(vx) > 620.0 and cur_dir != 0.0 and _last_drag_dir != 0.0 and cur_dir != _last_drag_dir:
		_drag_shake_energy += 1.0
	if absf(vx) > 200.0:
		_last_drag_dir = cur_dir
	_drag_shake_energy = maxf(0.0, _drag_shake_energy - dt * 1.15)


func _process_fall(dt: float) -> void:
	animator.set_idle_sway_enabled(false)
	var prev_y := position.y
	_fall_velocity += GRAVITY * dt
	position.y += _fall_velocity * dt
	animator.set_target_rotation(0.0)

	# Kiểm tra xem có đáp trúng mép trên 1 cửa sổ lộ thiên (hoặc icon Desktop) khi rơi/thả chuột không!
	if desktop_world != null and not do_not_disturb and _fall_velocity >= 0.0:
		var surface := desktop_world.find_landing_surface(
			position.x,
			prev_y,
			position.y,
			allow_window_climb,
			allow_desktop_icons
		)
		if not surface.is_empty():
			_land_on_surface(surface)
			return

	if position.y >= ground_y:
		position.y = ground_y
		_clear_surface_anchor()
		var impact := clampf(_fall_velocity / 900.0, 0.4, 1.0)
		_fall_velocity = 0.0
		animator.impulse_squash(Vector2(1.0 + 0.16 * impact, 1.0 - 0.16 * impact))
		if lumia_3d != null:
			lumia_3d.impulse_squash(Vector2(1.0 + 0.14 * impact, 1.0 - 0.14 * impact))
		if _drag_shake_energy >= 3.0:
			_drag_shake_energy = 0.0
			_action_timer = 3.2
			set_state(State.DIZZY, 0.12)
		else:
			set_state(State.IDLE, 0.16)


## Cập nhật cấu hình tương tác cửa sổ / chuột / icon từ MemoryManager
func configure_desktop_interactions(win_climb: bool, cursor_hug: bool, cursor_tug: bool, desk_icons: bool, dnd: bool) -> void:
	allow_window_climb = win_climb
	allow_cursor_hug = cursor_hug
	allow_cursor_playful_tug = cursor_tug
	allow_desktop_icons = desk_icons
	do_not_disturb = dnd
	if dnd or not allow_cursor_hug:
		if current_state in [State.CHASE_CURSOR, State.HUG_CURSOR]:
			_release_cursor_hug(false)
	if dnd or not allow_window_climb:
		if current_state == State.CLIMB_WINDOW or (anchored_kind == "window" and current_state in [State.LEDGE_SIT, State.IDLE, State.SIT, State.WALK]):
			_hop_off_ledge()
	if dnd or not allow_desktop_icons:
		if current_state == State.INSPECT_ICON or anchored_kind == "icon":
			_hop_off_ledge()


func _clear_surface_anchor() -> void:
	anchored_kind = "taskbar"
	anchored_hwnd = 0
	anchored_title = ""
	_anchored_min_x = SCREEN_MARGIN_X
	_anchored_max_x = maxf(SCREEN_MARGIN_X, usable_size.x - SCREEN_MARGIN_X)


func _land_on_surface(surface: Dictionary) -> void:
	var kind := String(surface.get("kind", "window"))
	position.y = float(surface.get("y", ground_y))
	var impact := clampf(_fall_velocity / 900.0, 0.35, 1.0)
	_fall_velocity = 0.0
	animator.impulse_squash(Vector2(1.0 + 0.14 * impact, 1.0 - 0.14 * impact))
	if lumia_3d != null:
		lumia_3d.impulse_squash(Vector2(1.0 + 0.12 * impact, 1.0 - 0.12 * impact))

	anchored_kind = kind
	anchored_hwnd = int(surface.get("hwnd", 0))
	anchored_title = String(surface.get("title", surface.get("name", "")))
	_anchored_min_x = float(surface.get("min_x", SCREEN_MARGIN_X))
	_anchored_max_x = float(surface.get("max_x", usable_size.x - SCREEN_MARGIN_X))
	var sr: Rect2 = surface.get("rect", Rect2())
	_anchored_win_x = sr.position.x
	position.x = clampf(position.x, _anchored_min_x, _anchored_max_x)

	if _drag_shake_energy >= 3.0:
		_drag_shake_energy = 0.0
		_action_timer = 3.2
		set_state(State.DIZZY, 0.12)
	else:
		_action_timer = randf_range(12.0, 22.0)
		var is_3d_land := use_3d_mode and lumia_3d != null and lumia_3d.is_model_ready
		_ledge_seat_offset_y = 80.0 if is_3d_land else 26.0
		set_state(State.LEDGE_SIT, 0.16)
		if anchored_title != "":
			var short_t := anchored_title.substr(0, 26)
			if kind == "icon":
				desktop_comment_requested.emit("Tớ đáp gọn lên icon \"%s\" luôn nè~" % short_t, 4.2)
			else:
				desktop_comment_requested.emit("Hì hì, ngồi vắt vẻo trên \"%s\" êm ghê~" % short_t, 4.5)


func _sync_anchored_surface() -> void:
	if desktop_world == null:
		return
	if anchored_kind == "window":
		var ledge := desktop_world.get_ledge_for_hwnd(anchored_hwnd, position.x)
		if ledge.is_empty():
			# Cửa sổ vừa bị đóng, thu nhỏ hoặc che khuất -> Lumia giật mình rơi nhẹ xuống!
			_clear_surface_anchor()
			current_emotion = "surprised"
			_emotion_timer = 2.6
			_fall_velocity = 0.0
			set_state(State.FALL, 0.10)
			desktop_comment_requested.emit("Áa! Cửa sổ vừa biến mất rồi~", 3.5)
			return
		var sr: Rect2 = ledge.get("rect", Rect2())
		var dx_win := sr.position.x - _anchored_win_x
		_anchored_win_x = sr.position.x
		_anchored_min_x = float(ledge["min_x"])
		_anchored_max_x = float(ledge["max_x"])
		position.y = float(ledge["y"])
		if absf(dx_win) > 0.5 and absf(dx_win) < 500.0:
			position.x += dx_win
			_walk_target_x += dx_win
		position.x = clampf(position.x, _anchored_min_x, _anchored_max_x)
	elif anchored_kind == "icon":
		var still_there := false
		for ic in desktop_world.visible_desktop_icons:
			if String(ic.get("name", "")) == anchored_title:
				var ir: Rect2 = ic["rect"]
				position.y = ir.position.y + 6.0
				still_there = true
				break
		if not still_there:
			_clear_surface_anchor()
			_fall_velocity = 0.0
			set_state(State.FALL, 0.12)


func _hop_off_ledge() -> void:
	_clear_surface_anchor()
	if position.y < ground_y - 4.0:
		_fall_velocity = -140.0  # Nhảy bật nhẹ lên trước khi thả mình xuống
		set_state(State.FALL, 0.12)
	else:
		set_state(State.IDLE, 0.18)


## Chủ động leo lên mép trên một cửa sổ đang mở trên Windows 11
func start_climb_window(override_ledge: Dictionary = {}) -> bool:
	if not allow_window_climb or do_not_disturb or desktop_world == null:
		return false
	if desktop_world.is_fullscreen_busy():
		return false
	if current_state in [State.DRAG, State.FALL, State.THINK, State.DIZZY]:
		return false
	var target := override_ledge if not override_ledge.is_empty() else desktop_world.pick_climbable_ledge(position)
	if target.is_empty():
		return false
	_clear_surface_anchor()
	_climb_target_ledge = target
	var min_x := float(target["min_x"])
	var max_x := float(target["max_x"])
	# Chọn leo gần mép trái hoặc phải của cửa sổ cho tự nhiên
	var edge_l := minf(max_x, min_x + 36.0)
	var edge_r := maxf(min_x, max_x - 36.0)
	_climb_target_x = edge_l if absf(position.x - edge_l) <= absf(position.x - edge_r) else edge_r
	_climb_phase = 0
	set_state(State.CLIMB_WINDOW, 0.15)
	return true


func _process_climb_window(dt: float) -> void:
	if desktop_world == null or _climb_target_ledge.is_empty():
		_hop_off_ledge()
		return
	var hwnd := int(_climb_target_ledge.get("hwnd", 0))
	var live_ledge := desktop_world.get_ledge_for_hwnd(hwnd, _climb_target_x)
	if live_ledge.is_empty():
		_climb_target_ledge = {}
		_hop_off_ledge()
		return
	_climb_target_ledge = live_ledge
	var target_y := float(live_ledge["y"])
	_climb_target_x = clampf(_climb_target_x, float(live_ledge["min_x"]), float(live_ledge["max_x"]))

	if _climb_phase == 0:
		# Pha 0: Chạy tới đúng hoành độ chân cửa sổ
		var dx := _climb_target_x - position.x
		var dir := signf(dx)
		if absf(dx) > 10.0:
			animator.set_facing_left(dir < 0.0, true)
			if lumia_3d != null:
				lumia_3d.set_facing_yaw_deg(-58.0 if dir < 0.0 else 58.0)
				lumia_3d.play_action("run", false)
			_vel_x = move_toward(_vel_x, dir * RUN_SPEED, RUN_ACCEL * dt)
			position.x += _vel_x * dt
		else:
			position.x = _climb_target_x
			_vel_x = 0.0
			_climb_phase = 1
			if lumia_3d != null:
				var mid_x := (float(live_ledge["min_x"]) + float(live_ledge["max_x"])) * 0.5
				lumia_3d.set_facing_yaw_deg(24.0 if _climb_target_x < mid_x else -24.0)
				lumia_3d.play_action("climb", true)
	else:
		# Pha 1: Bám mép leo mượt lên tới mép trên cửa sổ!
		if lumia_3d != null:
			var mid_x := (float(live_ledge["min_x"]) + float(live_ledge["max_x"])) * 0.5
			lumia_3d.set_facing_yaw_deg(24.0 if _climb_target_x < mid_x else -24.0)
			lumia_3d.play_action("climb", false)
		var dy := target_y - position.y
		if absf(dy) <= CLIMB_SPEED * dt + 3.0:
			position.y = target_y
			_climb_target_ledge = {}
			_fall_velocity = 0.0
			_land_on_surface(live_ledge)
		else:
			position.y += signf(dy) * CLIMB_SPEED * dt


## Chiều cao hiển thị thực tế hiện tại của Lumia theo chế độ 3D/2D và mức thu phóng `pet_scale`
func get_current_pet_height() -> float:
	var is_3d := use_3d_mode and lumia_3d != null and lumia_3d.is_model_ready
	return (214.0 if is_3d else 162.0) * pet_scale


## Chủ động chạy tới và ôm con trỏ chuột (an toàn 100%, không khóa click, lắc mạnh là tự thả!)
func start_hug_cursor() -> bool:
	if not allow_cursor_hug or do_not_disturb or desktop_world == null:
		return false
	if desktop_world.is_fullscreen_busy():
		return false
	if current_state in [State.DRAG, State.FALL, State.THINK, State.DIZZY]:
		return false
	_clear_surface_anchor()
	_chase_timer = 7.5
	_hug_shake_energy = 0.0
	_hug_last_dir = 0.0
	_chase_vel = Vector2.ZERO
	_fly_time = 0.0
	_fly_trail_timer = 0.0
	# Chọn chiến thuật đuổi chuột tự nhiên theo độ cao con trỏ SO VỚI CHIỀU CAO HIỆN TẠI của Lumia:
	# - Trên cao quá (> 2.15x chiều cao Lumia): BAY thẳng tới chỗ chuột kèm vệt sao lấp lánh!
	# - Cao vừa (0.95x .. 2.15x chiều cao Lumia): CHẠY đà tới gần rồi BẬT NHẢY vòng cung chộp chuột!
	# - Trong tầm với (<= 0.95x chiều cao Lumia): CHẠY bộ mượt tới ôm chuột!
	var cpos := desktop_world.get_cursor_pos_or_viewport(get_viewport().get_mouse_position())
	var edge_guard := maxf(96.0, 96.0 * pet_scale)
	if cpos.x > usable_size.x - edge_guard:
		_hug_side = -1.0
	elif cpos.x < edge_guard:
		_hug_side = 1.0
	else:
		_hug_side = 1.0 if position.x >= cpos.x else -1.0
	var pet_h := get_current_pet_height()
	var cursor_h := maxf(0.0, position.y - cpos.y)
	if cursor_h > pet_h * CHASE_JUMP_MAX_HEIGHT_MULT:
		_chase_mode = ChaseMode.FLYING
		_spawn_sparkle_burst(4)
		if lumia_3d != null:
			lumia_3d.impulse_squash(Vector2(0.88, 1.14))
	elif cursor_h > pet_h * CHASE_LOW_HEIGHT_MULT:
		_chase_mode = ChaseMode.RUN_THEN_JUMP
	else:
		_chase_mode = ChaseMode.RUN_GROUND
	set_state(State.CHASE_CURSOR, 0.14)
	return true


## Tọa độ lệch chuẩn vật lý tách riêng tỷ lệ bàn tay Lumia (`pet_scale`) và kích thước cố định mũi tên Windows 11 (+5, +10)
## để ở mọi mức thu phóng (50%..220%), HAI BÀN TAY LUMIA ĐỀU ÔM ĐÚNG KHÍT TÂM MŨI TÊN CHUỘT!
func _get_hug_offset(side: float) -> Vector2:
	var is_3d := use_3d_mode and lumia_3d != null and lumia_3d.is_model_ready
	if is_3d:
		if side > 0.0:
			return Vector2(33.0 * pet_scale + 7.0, 124.0 * pet_scale + 10.0)
		return Vector2(-32.0 * pet_scale + 3.0, 124.0 * pet_scale + 10.0)
	return Vector2(side * (42.0 * pet_scale + 4.0), 86.0 * pet_scale + 8.0)


func _compute_hug_target(cpos: Vector2) -> Vector2:
	var off := _get_hug_offset(_hug_side)
	var margin_x := maxf(44.0, 44.0 * pet_scale)
	var min_y := clampf(205.0 * pet_scale, 110.0, maxf(120.0, ground_y - 24.0))
	return Vector2(
		round(clampf(cpos.x + off.x, margin_x, usable_size.x - margin_x)),
		round(clampf(cpos.y + off.y, min_y, ground_y))
	)


func _process_chase_cursor(dt: float) -> void:
	if desktop_world == null or do_not_disturb or desktop_world.is_fullscreen_busy():
		_hop_off_ledge()
		return
	_chase_timer -= dt
	if _chase_timer <= 0.0:
		_hop_off_ledge()
		return

	var cpos := desktop_world.get_cursor_pos_or_viewport(get_viewport().get_mouse_position())
	var edge_guard := maxf(96.0, 96.0 * pet_scale)
	if cpos.x > usable_size.x - edge_guard:
		_hug_side = -1.0
	elif cpos.x < edge_guard:
		_hug_side = 1.0
	else:
		_hug_side = 1.0 if position.x >= cpos.x else -1.0
	var target := _compute_hug_target(cpos)
	var catch_radius := 34.0 * pet_scale
	if position.distance_to(target) <= catch_radius:
		_enter_cursor_hug(target)
		return

	var pet_h := get_current_pet_height()
	var low_h := pet_h * CHASE_LOW_HEIGHT_MULT
	var max_jump_h := pet_h * CHASE_JUMP_MAX_HEIGHT_MULT
	var cursor_h := maxf(0.0, position.y - cpos.y)

	match _chase_mode:
		ChaseMode.RUN_GROUND:
			# Nếu chuột đột ngột kéo lên cao trong lúc đang chạy -> chuyển sang chạy-bật nhảy hoặc bay!
			if cursor_h > max_jump_h:
				_switch_to_fly_chase()
				return
			elif cursor_h > low_h:
				_chase_mode = ChaseMode.RUN_THEN_JUMP
				return
			var dx := target.x - position.x
			var dir := signf(dx)
			var run_spd := RUN_SPEED * 1.35
			_vel_x = move_toward(_vel_x, dir * run_spd, RUN_ACCEL * 1.4 * dt)
			position.x += _vel_x * dt
			position.y = move_toward(position.y, target.y, 240.0 * dt)
			_chase_vel = Vector2(_vel_x, 0.0)
			animator.set_facing_left(dir < 0.0, true)
			if lumia_3d != null:
				lumia_3d.set_facing_yaw_deg(-56.0 if dir < 0.0 else 56.0)
				lumia_3d.set_body_roll_rad(0.0)
				lumia_3d.play_action("run", false)

		ChaseMode.RUN_THEN_JUMP:
			# Nếu chuột bay lên cao quá tầm nhảy -> cất cánh bay thẳng tới luôn!
			if cursor_h > max_jump_h * 1.12:
				_switch_to_fly_chase()
				return
			elif cursor_h <= low_h * 0.80:
				_chase_mode = ChaseMode.RUN_GROUND
				return
			var dx := target.x - position.x
			var take_off_dist := pet_h * 0.68
			if absf(dx) <= take_off_dist:
				# Đã chạy tới đúng tầm lấy đà -> BẬT NHẢY hình vòng cung chộp lấy con trỏ!
				_launch_cursor_jump(target)
				return
			var dir := signf(dx)
			var run_spd := RUN_SPEED * 1.45
			_vel_x = move_toward(_vel_x, dir * run_spd, RUN_ACCEL * 1.5 * dt)
			position.x += _vel_x * dt
			_chase_vel = Vector2(_vel_x, 0.0)
			animator.set_facing_left(dir < 0.0, true)
			if lumia_3d != null:
				lumia_3d.set_facing_yaw_deg(-58.0 if dir < 0.0 else 58.0)
				lumia_3d.set_body_roll_rad(0.0)
				lumia_3d.play_action("run", false)

		ChaseMode.JUMPING:
			# Quỹ đạo bật nhảy parabol có trọng lực thật + chỉnh nhẹ hướng ngang bám theo chuột đang di chuyển
			_chase_vel.y += JUMP_GRAVITY * dt
			var desired_vx := clampf((target.x - position.x) * 3.2, -460.0, 460.0)
			_chase_vel.x = lerpf(_chase_vel.x, desired_vx, minf(1.0, dt * 4.2))
			position += _chase_vel * dt
			_vel_x = _chase_vel.x
			animator.set_facing_left(_chase_vel.x < 0.0, true)
			if lumia_3d != null:
				lumia_3d.set_facing_yaw_deg(-46.0 if _chase_vel.x < 0.0 else 46.0)
				lumia_3d.set_body_roll_rad(clampf(_chase_vel.x * 0.00032, -0.14, 0.14))
				lumia_3d.play_action("jump", false)

			if position.distance_to(target) <= catch_radius * 1.15:
				_enter_cursor_hug(target)
				return
			# Nếu giữa lúc đang nhảy mà bạn kéo chuột vọt lên cao -> tự bung bay đuổi theo mượt mà!
			if _chase_vel.y > 0.0 and (position.y - cpos.y) > max_jump_h * 0.82:
				_switch_to_fly_chase()
				return
			# Nếu lỡ trớn rơi chạm đất (do bạn né chuột) -> tiếp đất êm rồi chọn lại chạy-nhảy / bay
			if position.y >= ground_y:
				position.y = ground_y
				_chase_vel = Vector2.ZERO
				if lumia_3d != null:
					lumia_3d.impulse_squash(Vector2(1.14, 0.86))
					lumia_3d.set_body_roll_rad(0.0)
				var h_now := maxf(0.0, position.y - cpos.y)
				if h_now > max_jump_h:
					_switch_to_fly_chase()
				elif h_now > low_h:
					_chase_mode = ChaseMode.RUN_THEN_JUMP
				else:
					_chase_mode = ChaseMode.RUN_GROUND

		ChaseMode.FLYING:
			# Bay lượn nhẹ nhàng trên không trung kèm vệt sao lấp lánh hướng thẳng tới con trỏ trên cao!
			_fly_time += dt
			var to_t := target - position
			var dist := to_t.length()
			var fly_spd := clampf(FLY_SPEED + dist * 0.25, FLY_SPEED, 480.0)
			var dir_v := to_t.normalized()
			var desired_v := dir_v * minf(fly_spd, dist / maxf(dt, 0.016))
			# Gợn sóng nhẹ mềm mại khi còn ở xa, gom êm lại khi sắp chạm chuột
			var hover_amp := clampf(dist / 160.0, 0.0, 1.0) * 26.0
			desired_v.y += cos(_fly_time * 7.2) * hover_amp
			_chase_vel = _chase_vel.lerp(desired_v, minf(1.0, dt * 8.5))
			position += _chase_vel * dt
			_vel_x = _chase_vel.x
			animator.set_facing_left(to_t.x < 0.0, true)
			if lumia_3d != null:
				lumia_3d.set_facing_yaw_deg(-52.0 if to_t.x < 0.0 else 52.0)
				lumia_3d.set_body_roll_rad(clampf(_chase_vel.x * 0.00048, -0.22, 0.22))
				lumia_3d.play_action("fly", false)
			_fly_trail_timer -= dt
			if _fly_trail_timer <= 0.0:
				_fly_trail_timer = 0.14
				var glyph := "✦" if randf() < 0.6 else "✧"
				var col := Color(0.66, 0.92, 1.0, 0.92) if glyph == "✦" else Color(1.0, 0.90, 0.56, 0.92)
				_spawn_floating_symbol(glyph, Vector2(randf_range(-18.0, 18.0) * pet_scale, randf_range(-42.0, -14.0) * pet_scale), col, randi_range(12, 16), 24.0, 0.55)


func _switch_to_fly_chase() -> void:
	_chase_mode = ChaseMode.FLYING
	_fly_time = 0.0
	_fly_trail_timer = 0.0
	_chase_vel = Vector2(_vel_x * 0.5, -180.0)
	_spawn_sparkle_burst(4)
	if lumia_3d != null:
		lumia_3d.impulse_squash(Vector2(0.88, 1.14))
		lumia_3d.play_action("fly", true)


func _launch_cursor_jump(target: Vector2) -> void:
	_chase_mode = ChaseMode.JUMPING
	var dist := position.distance_to(target)
	var t_flight := clampf(dist / 360.0, 0.34, 0.62)
	var vx := (target.x - position.x) / t_flight
	var vy := (target.y - position.y - 0.5 * JUMP_GRAVITY * t_flight * t_flight) / t_flight - 42.0
	_chase_vel = Vector2(clampf(vx, -460.0, 460.0), clampf(vy, -1080.0, -240.0))
	_vel_x = _chase_vel.x
	animator.impulse_squash(Vector2(0.86, 1.18))
	if lumia_3d != null:
		lumia_3d.impulse_squash(Vector2(0.86, 1.18))
		lumia_3d.play_action("jump", true)
	# Hạt sao bật lên dưới chân lúc lấy đà nhảy!
	for i in range(3):
		_spawn_floating_symbol("✦", Vector2(randf_range(-20.0, 20.0) * pet_scale, -8.0), Color(1.0, 0.90, 0.52, 0.95), 14, -22.0, 0.45)


func _enter_cursor_hug(target: Vector2) -> void:
	position = target
	_vel_x = 0.0
	_chase_vel = Vector2.ZERO
	_hug_timer = randf_range(12.0, 18.0)
	_hug_shake_energy = 0.0
	_hug_last_dir = 0.0
	current_emotion = "happy" if randf() < 0.65 else "shy"
	_emotion_timer = _hug_timer
	if lumia_3d != null:
		lumia_3d.set_body_roll_rad(0.0)
	set_state(State.HUG_CURSOR, 0.12)
	_spawn_heart_star_burst(4)
	desktop_comment_requested.emit("Bắt được con trỏ chuột rồi nè~ Cho tớ ôm lâu xíu nha!", 4.5)


func _process_hug_cursor(dt: float) -> void:
	if desktop_world == null or do_not_disturb or desktop_world.is_fullscreen_busy():
		_release_cursor_hug(false)
		return
	_hug_timer -= dt
	if _hug_timer <= 0.0:
		_release_cursor_hug(false)
		return

	var cpos := desktop_world.get_cursor_pos_or_viewport(get_viewport().get_mouse_position())
	var cvel := desktop_world.cursor_vel
	var edge_guard := maxf(96.0, 96.0 * pet_scale)
	# Tự đổi bên nếu chuột áp sát mép trái/phải màn hình để Lumia luôn ôm khít bên cạnh mũi tên chuột
	if cpos.x > usable_size.x - edge_guard:
		_hug_side = -1.0
	elif cpos.x < edge_guard:
		_hug_side = 1.0
	# Bám dính 1:1 theo con trỏ 60 FPS, làm tròn từng pixel chẵn để KHÔNG bị trễ và KHÔNG bị nhòe khi kéo chuột!
	position = _compute_hug_target(cpos)
	animator.set_facing_left(_hug_side > 0.0, true)
	if lumia_3d != null:
		lumia_3d.set_facing_yaw_deg(-28.0 if _hug_side > 0.0 else 28.0)

	# Phát hiện bạn lắc chuột mạnh qua lại -> Lumia chóng mặt và thả chuột ngay lập tức!
	var cur_dir := signf(cvel.x)
	if absf(cvel.x) > 850.0 and cur_dir != 0.0 and _hug_last_dir != 0.0 and cur_dir != _hug_last_dir:
		_hug_shake_energy += 1.0
	if absf(cvel.x) > 260.0:
		_hug_last_dir = cur_dir
	_hug_shake_energy = maxf(0.0, _hug_shake_energy - dt * 1.4)
	if _hug_shake_energy >= 2.5:
		_release_cursor_hug(true)
		return

	# Tim bay đáng yêu khi ôm chuột (Lumia chỉ bám theo con trỏ, KHÔNG BAO GIỜ tự di chuyển chuột của bạn!)
	_ambient_fx_timer -= dt
	if _ambient_fx_timer <= 0.0:
		_ambient_fx_timer = 1.05
		_spawn_floating_symbol("♥", Vector2(randf_range(-24.0, 24.0), -145.0), Color(1.0, 0.50, 0.70, 0.95), 16, -40.0, 1.1)


func _release_cursor_hug(from_shake: bool) -> void:
	_hug_timer = 0.0
	_hug_shake_energy = 0.0
	_clear_surface_anchor()
	if from_shake:
		_drag_shake_energy = 3.5
		desktop_comment_requested.emit("Áaa cậu lắc nhanh quá chóng mặt rồi, tớ thả chuột đây~", 3.8)
	if position.y < ground_y - 4.0:
		_fall_velocity = 0.0
		set_state(State.FALL, 0.12)
	elif from_shake:
		_drag_shake_energy = 0.0
		_action_timer = 3.0
		set_state(State.DIZZY, 0.12)
	else:
		set_state(State.IDLE, 0.18)


## Tương tác với icon thư mục / file đang lộ trên màn hình nền Desktop (qua UI Automation)
func start_inspect_icon(override_icon: Dictionary = {}) -> bool:
	if not allow_desktop_icons or do_not_disturb or desktop_world == null:
		return false
	if desktop_world.is_fullscreen_busy():
		return false
	if current_state in [State.DRAG, State.FALL, State.THINK, State.DIZZY]:
		return false
	var ic := override_icon if not override_icon.is_empty() else desktop_world.pick_visible_icon(position)
	if ic.is_empty():
		return false
	_clear_surface_anchor()
	_icon_target = ic
	_icon_phase = 0
	set_state(State.INSPECT_ICON, 0.16)
	return true


func _process_inspect_icon(dt: float) -> void:
	if desktop_world == null or _icon_target.is_empty() or do_not_disturb:
		_hop_off_ledge()
		return
	var ir: Rect2 = _icon_target["rect"]
	var iname := String(_icon_target.get("name", "Thư mục"))
	var target_pos := Vector2(
		clampf(ir.get_center().x, 60.0, usable_size.x - 60.0),
		clampf(ir.position.y + 6.0, 140.0, ground_y)
	)
	if _icon_phase == 0:
		var to_ic := target_pos - position
		var dist := to_ic.length()
		if dist <= 16.0:
			position = target_pos
			_icon_phase = 1
			anchored_kind = "icon"
			anchored_hwnd = 0
			anchored_title = iname
			_action_timer = randf_range(7.0, 13.0)
			if lumia_3d != null:
				lumia_3d.set_facing_yaw_deg(0.0)
				lumia_3d.play_action("ledge_sit", true)
				lumia_3d.trigger_point_up(2.5)
			var short_n := iname.substr(0, 24)
			desktop_comment_requested.emit("Ủa, \"%s\" ngoài màn hình này có gì hay thế cậu?" % short_n, 5.0)
		else:
			var step_v := to_ic.normalized() * minf(dist, CLIMB_SPEED * dt)
			position += step_v
			animator.set_facing_left(step_v.x < 0.0, true)
			if lumia_3d != null:
				if absf(to_ic.y) > absf(to_ic.x) * 0.8:
					lumia_3d.set_facing_yaw_deg(0.0)
					lumia_3d.play_action("climb", false)
				else:
					lumia_3d.set_facing_yaw_deg(-54.0 if step_v.x < 0.0 else 54.0)
					lumia_3d.play_action("walk", false)
	else:
		_action_timer -= dt
		if _action_timer <= 0.0:
			_icon_target = {}
			_hop_off_ledge()


## Nhịp tò mò tự nhiên: thỉnh thoảng tự leo cửa sổ, soi icon Desktop hoặc ôm con trỏ chuột (chỉ khi rảnh & không DND!)
func _tick_desktop_antics(dt: float) -> void:
	if is_resizing or do_not_disturb or desktop_world == null or desktop_world.is_fullscreen_busy():
		return
	if _is_late_night() or anchored_kind != "taskbar":
		return
	_desktop_antics_timer -= dt
	if _desktop_antics_timer > 0.0:
		return
	_desktop_antics_timer = randf_range(38.0, 72.0)

	var roll := randf()
	if allow_window_climb and not desktop_world.walkable_ledges.is_empty() and roll < 0.50:
		start_climb_window()
	elif allow_cursor_hug and desktop_world.has_live_cursor and not desktop_world.is_user_input_active() and roll < 0.78:
		start_hug_cursor()
	elif allow_desktop_icons and not desktop_world.visible_desktop_icons.is_empty():
		start_inspect_icon()


## Phản ứng vui vẻ khi người dùng kéo-thả trực tiếp file/ảnh/thư mục vào người Lumia!
func react_to_dropped_file() -> void:
	if current_state in [State.DRAG, State.FALL]:
		return
	current_emotion = "happy"
	_emotion_timer = 4.5
	_play_hop()
	_spawn_sparkle_burst(6)
	_refresh_sprite_pose(true, 0.14)


## Áp dụng quyết định từ Qwen3.5-9B (hỗ trợ đủ 20 hoạt động & cảm xúc mở rộng)
func apply_ai_decision(action: String, emotion: String, outfit: String) -> void:
	# 1. Đổi trang phục nếu AI chọn bộ đồ hợp lệ
	if outfit != "" and outfit != "none" and outfit_manager != null:
		if outfit != outfit_manager.current_outfit and outfit_manager.set_outfit(outfit):
			outfit_changed_by_ai.emit(outfit_manager.current_outfit)

	# 2. Đang bị kéo thả hoặc rơi thì không ghi đè vật lý
	if current_state == State.DRAG or current_state == State.FALL:
		return

	# 3. Đặt cảm xúc tạm thời
	var clean_emo := emotion.strip_edges().to_lower()
	if clean_emo == "":
		clean_emo = "idle"
	current_emotion = clean_emo
	if clean_emo in ["happy", "sad", "surprised", "think", "shy", "pout"]:
		_emotion_timer = EMOTION_HOLD_SEC
	else:
		_emotion_timer = 0.0

	# 4. Áp dụng hành động
	var clean_act := action.strip_edges().to_lower()
	match clean_act:
		"walk":
			_start_random_move(false)
		"run":
			_start_random_move(true)
		"sit":
			if anchored_kind == "window":
				_action_timer = randf_range(12.0, 22.0)
				set_state(State.LEDGE_SIT, 0.22)
			else:
				set_state(State.SIT, 0.22)
		"sleep":
			set_state(State.SLEEP, 0.28)
		"stretch":
			_action_timer = 3.8
			set_state(State.STRETCH, 0.18)
		"wave":
			_action_timer = 3.6
			set_state(State.WAVE, 0.16)
		"vibe":
			_action_timer = 7.5
			_ambient_fx_timer = 0.4
			set_state(State.VIBE, 0.18)
		"listen":
			set_state(State.LISTEN, 0.18)
		"yawn":
			_action_timer = 3.2
			set_state(State.YAWN, 0.20)
		"talk":
			start_talking(3.5)
		"dizzy":
			_action_timer = 3.2
			set_state(State.DIZZY, 0.15)
		"point_up":
			if lumia_3d != null:
				lumia_3d.trigger_point_up(2.8)
			set_state(State.IDLE, 0.18)
		"climb_window":
			if not start_climb_window():
				_start_random_move(false)
		"hug_cursor":
			if not start_hug_cursor():
				set_state(State.WAVE, 0.18)
		"inspect_icon":
			if not start_inspect_icon():
				_start_random_move(false)
		"idle":
			set_state(State.IDLE, 0.20)
		_:
			if current_state == State.THINK:
				set_state(State.IDLE, 0.18)

	if clean_emo == "happy":
		_play_hop()
		_spawn_heart_star_burst(3)
	elif clean_emo == "shy":
		_spawn_heart_star_burst(4)

	_refresh_sprite_pose(false, 0.16)


func set_state(new_state: State, crossfade_sec: float = 0.18) -> void:
	current_state = new_state
	_hop_offset_y = 0.0
	if new_state != State.WALK and new_state != State.RUN:
		_vel_x = 0.0
		animator.set_facing_left(false, true)
		animator.set_speed_scale(1.0)
		if lumia_3d != null:
			lumia_3d.set_facing_yaw_deg(0.0)
			lumia_3d.set_body_roll_rad(0.0)
	if new_state == State.SLEEP:
		_ambient_fx_timer = 0.9
	elif new_state == State.VIBE or new_state == State.DIZZY:
		_ambient_fx_timer = 0.45
	_refresh_sprite_pose(false, crossfade_sec)


## Phát hoạt ảnh mấp máy môi (`talk`) trong khoảng thời gian đọc câu trả lời
func start_talking(duration_sec: float = 3.0) -> void:
	if current_state in [State.DRAG, State.FALL, State.WALK, State.RUN, State.SLEEP, State.WAVE, State.STRETCH]:
		return
	if current_emotion in ["happy", "shy", "pout", "sad", "surprised"]:
		return
	_talk_timer = clampf(duration_sec, 1.6, 8.0)
	set_state(State.TALK, 0.14)


## Chuyển sang tư thế chăm chú lắng nghe (`listen`) khi bật micro / chụp màn hình
func start_listening() -> void:
	if current_state == State.DRAG or current_state == State.FALL:
		return
	current_emotion = "idle"
	_emotion_timer = 0.0
	set_state(State.LISTEN, 0.16)


func stop_listening() -> void:
	if current_state == State.LISTEN:
		set_state(State.IDLE, 0.20)


## Tạm dừng đi dạo và chuyển sang tư thế suy nghĩ trong lúc chờ LM Studio
func start_thinking() -> void:
	if current_state == State.DRAG or current_state == State.FALL:
		return
	current_emotion = "think"
	_emotion_timer = 0.0
	set_state(State.THINK, 0.16)


func stop_thinking() -> void:
	if current_state == State.THINK:
		current_emotion = "idle"
		set_state(State.IDLE, 0.18)


## Xoa đầu / click trái nhanh: xoa 1–2 cái -> cười vui (`happy`), xoa 3+ cái liên tiếp -> đỏ mặt (`shy`)!
## Trả về true nếu đang kích hoạt combo ngại ngùng (`shy`).
func trigger_headpat() -> bool:
	if current_state == State.DRAG or current_state == State.FALL:
		return false
	_headpat_combo += 1
	_headpat_combo_timer = 3.2
	var is_shy_combo := (_headpat_combo >= 3)
	current_state = State.IDLE
	current_emotion = "shy" if is_shy_combo else "happy"
	_emotion_timer = 4.2 if is_shy_combo else 3.4
	animator.set_facing_left(false, true)
	_play_hop()
	animator.impulse_squash(Vector2(1.12, 0.88))
	if lumia_3d != null:
		lumia_3d.impulse_squash(Vector2(1.10, 0.90))
	_spawn_heart_star_burst(6 if is_shy_combo else 5)
	_refresh_sprite_pose(true, 0.12)
	return is_shy_combo


## Kéo thả chuột trái (dùng hoạt ảnh `drag` vẫy chân sống động + con lắc + phát hiện lắc chóng mặt)
func start_drag(mouse_pos: Vector2) -> void:
	_clear_surface_anchor()
	current_state = State.DRAG
	current_emotion = "surprised"
	_emotion_timer = 0.0
	_hop_offset_y = 0.0
	_ledge_seat_offset_y = 0.0
	_fall_velocity = 0.0
	_vel_x = 0.0
	_drag_offset = position - mouse_pos
	_last_drag_x = position.x
	_last_drag_dir = 0.0
	_drag_shake_energy = 0.0
	animator.set_facing_left(false, false)
	animator.impulse_squash(Vector2(0.92, 1.09))
	_refresh_sprite_pose(true, 0.10)


func update_drag(mouse_pos: Vector2) -> void:
	if current_state != State.DRAG:
		return
	var target := mouse_pos + _drag_offset
	var is_3d := use_3d_mode and lumia_3d != null and lumia_3d.is_model_ready
	var half_w := (94.0 if is_3d else 60.0) * pet_scale
	var min_y := clampf((224.0 if is_3d else 172.0) * pet_scale, 90.0, maxf(100.0, ground_y - 20.0))
	position.x = clampf(target.x, half_w, maxf(half_w, usable_size.x - half_w))
	position.y = clampf(target.y, min_y, ground_y)


func end_drag() -> void:
	if current_state != State.DRAG:
		return
	animator.set_target_rotation(0.0)
	current_emotion = "idle"
	if position.y < ground_y - 2.0:
		_fall_velocity = 0.0
		set_state(State.FALL, 0.10)
	else:
		position.y = ground_y
		animator.impulse_squash(Vector2(1.12, 0.88))
		if _drag_shake_energy >= 3.0:
			_drag_shake_energy = 0.0
			_action_timer = 3.2
			set_state(State.DIZZY, 0.12)
		else:
			set_state(State.IDLE, 0.16)


## Cơ chế dự phòng cục bộ đa dạng theo ngữ cảnh giờ giấc & ứng dụng đang mở
func trigger_fallback_action(app_category: String = "") -> void:
	if current_state in [State.DRAG, State.FALL, State.THINK, State.DIZZY]:
		return
	var roll := randf()
	if _is_late_night():
		if roll < 0.35:
			_action_timer = 3.2
			set_state(State.YAWN, 0.22)
		elif roll < 0.72:
			set_state(State.SLEEP, 0.28)
		else:
			set_state(State.SIT, 0.22)
		return

	if app_category == "browser_video" or app_category == "music":
		if roll < 0.45:
			_action_timer = 7.5
			set_state(State.VIBE, 0.20)
			return
	elif app_category == "coding" or app_category == "study":
		if roll < 0.35:
			set_state(State.LISTEN, 0.22)
			return

	if roll < 0.24:
		_start_random_move(false)
	elif roll < 0.34:
		_start_random_move(true)
	elif roll < 0.48 and allow_window_climb and not do_not_disturb and desktop_world != null and not desktop_world.walkable_ledges.is_empty():
		start_climb_window()
	elif roll < 0.56 and allow_cursor_hug and not do_not_disturb and desktop_world != null and desktop_world.has_live_cursor and not desktop_world.is_fullscreen_busy():
		start_hug_cursor()
	elif roll < 0.64 and allow_desktop_icons and not do_not_disturb and desktop_world != null and not desktop_world.visible_desktop_icons.is_empty():
		start_inspect_icon()
	elif roll < 0.72:
		set_state(State.SIT, 0.22)
	elif roll < 0.80:
		_action_timer = 6.5
		set_state(State.VIBE, 0.20)
	elif roll < 0.88:
		_action_timer = 3.8
		set_state(State.STRETCH, 0.20)
	elif roll < 0.94:
		_action_timer = 3.6
		set_state(State.WAVE, 0.18)
	else:
		set_state(State.IDLE, 0.22)


func _start_random_move(prefer_run: bool) -> void:
	var min_x := _anchored_min_x if anchored_kind == "window" else SCREEN_MARGIN_X
	var max_x := _anchored_max_x if anchored_kind == "window" else maxf(SCREEN_MARGIN_X + 60.0, usable_size.x - SCREEN_MARGIN_X)
	if max_x - min_x < 40.0:
		set_state(State.LEDGE_SIT if anchored_kind == "window" else State.IDLE, 0.18)
		return
	var candidate := randf_range(min_x, max_x)
	var min_dist := 120.0 if anchored_kind == "window" else (420.0 if prefer_run else 180.0)
	for _i in range(8):
		if absf(candidate - position.x) >= min_dist:
			break
		candidate = randf_range(min_x, max_x)
	_walk_target_x = candidate
	animator.set_facing_left(_walk_target_x < position.x, true)
	set_state(State.RUN if (prefer_run and anchored_kind != "window") else State.WALK, 0.16)


## Áp dụng ý định nhìn / nghiêng đầu từ AI (Lớp 2 -> Lớp 3)
func apply_ai_look_intent(look_at: String, head_tilt: String) -> void:
	if lumia_3d != null:
		lumia_3d.set_look_intent(look_at, head_tilt)


## Truyền biên độ giọng Piper TTS theo thời gian thực để nhép miệng BlendShape 3D
func set_tts_lip_amplitude(amp: float) -> void:
	if lumia_3d != null:
		lumia_3d.set_tts_lip_amplitude(amp)


func _refresh_sprite_pose(force: bool = false, crossfade_sec: float = 0.16) -> void:
	if outfit_manager == null or animator == null:
		return
	var anim_3d := _resolve_anim_name()
	var anim_2d := anim_3d
	if anim_2d == "climb":
		anim_2d = "stretch"
	elif anim_2d == "ledge_sit":
		anim_2d = "sit"
	elif anim_2d == "hug_cursor":
		anim_2d = "happy"
	animator.play_animation(anim_2d, crossfade_sec, force)
	if lumia_3d != null and lumia_3d.is_model_ready:
		lumia_3d.set_emotion(current_emotion)
		lumia_3d.play_action(anim_3d, force)


func _resolve_anim_name() -> String:
	match current_state:
		State.DRAG:
			return "drag"
		State.FALL:
			return "fall"
		State.DIZZY:
			return "dizzy"
		State.THINK:
			return "think"
		State.CLIMB_WINDOW:
			return "climb" if _climb_phase == 1 else "run"
		State.LEDGE_SIT:
			return "ledge_sit"
		State.CHASE_CURSOR:
			if _chase_mode == ChaseMode.FLYING:
				return "fly"
			elif _chase_mode == ChaseMode.JUMPING:
				return "jump"
			return "run"
		State.HUG_CURSOR:
			return "hug_cursor"
		State.INSPECT_ICON:
			return "ledge_sit" if _icon_phase == 1 else "walk"
		State.WALK:
			return "walk"
		State.RUN:
			return "run"
		State.SLEEP:
			return "sleep"
		State.STRETCH:
			return "stretch"
		State.WAVE:
			return "wave"
		State.VIBE:
			return "vibe"
		State.LISTEN:
			return "listen"
		State.YAWN:
			return "yawn"
		State.TALK:
			return "talk"
		State.SIT:
			if current_emotion in ["happy", "surprised", "sad", "shy", "pout"]:
				return current_emotion
			return "sit"
		_:
			if current_emotion != "idle":
				return current_emotion
			return "idle"


func get_state_name() -> String:
	match current_state:
		State.WALK:
			return "walk"
		State.RUN:
			return "run"
		State.SIT:
			return "sit"
		State.SLEEP:
			return "sleep"
		State.STRETCH:
			return "stretch"
		State.WAVE:
			return "wave"
		State.VIBE:
			return "vibe"
		State.LISTEN:
			return "listen"
		State.YAWN:
			return "yawn"
		State.TALK:
			return "talk"
		State.DIZZY:
			return "dizzy"
		State.CLIMB_WINDOW:
			return "climb_window"
		State.LEDGE_SIT:
			return "ledge_sit"
		State.CHASE_CURSOR:
			return "chase_cursor"
		State.HUG_CURSOR:
			return "hug_cursor"
		State.INSPECT_ICON:
			return "inspect_icon"
		_:
			return "idle"


func _is_late_night() -> bool:
	var hour: int = int(Time.get_datetime_dict_from_system().get("hour", 12))
	return hour >= 23 or hour < 5


## Vùng bao chuột & vùng hiển thị Win32 SetWindowRgn (đủ rộng để không bao giờ cắt đỉnh đầu/ahoge hay tay vẫy!)
func get_hit_rect() -> Rect2:
	var s := pet_scale
	var seat_px := _ledge_seat_offset_y * s
	if use_3d_mode and lumia_3d != null and lumia_3d.is_model_ready:
		if current_state == State.HUG_CURSOR:
			# Khung bất đối xứng ôm trọn 100% thân/tóc/khăn/tay 3D nhưng vẫn chừa sạch đầu mũi tên chuột (cpos.x) cách >= 2px!
			var hh := 208.0 * s
			if _hug_side > 0.0:
				return Rect2(position.x - 38.0 * s, position.y - hh, 86.0 * s, hh)
			else:
				return Rect2(position.x - 48.0 * s, position.y - hh, 82.0 * s, hh)
		var h3d := 228.0 * s
		var w3d := 196.0 * s
		if current_state == State.SIT:
			h3d = 148.0 * s
			w3d = 186.0 * s
		elif current_state == State.LEDGE_SIT:
			h3d = 205.0 * s
		elif current_state == State.SLEEP:
			h3d = 138.0 * s
			w3d = 176.0 * s
		return Rect2(position.x - w3d * 0.5, position.y + seat_px - h3d, w3d, h3d)

	if current_state == State.HUG_CURSOR:
		var hw2 := 45.0 * s
		var hh2 := 162.0 * s
		return Rect2(position.x - hw2, position.y - hh2, hw2 * 2.0, hh2)
	var h := 162.0 * s
	var w := 112.0 * s
	if current_state == State.SIT or current_state == State.LEDGE_SIT:
		h = 136.0 * s
	elif current_state == State.SLEEP:
		h = 122.0 * s
	return Rect2(position.x - w * 0.5, position.y + seat_px - h, w, h)


## Tọa độ đỉnh đầu để đặt bong bóng thoại bám ngay phía trên ahoge của Lumia (không đè lên tóc!)
func get_head_anchor() -> Vector2:
	var s := pet_scale
	var seat_px := _ledge_seat_offset_y * s
	if use_3d_mode and lumia_3d != null and lumia_3d.is_model_ready:
		var h3d := 214.0 * s
		if current_state == State.SIT:
			h3d = 128.0 * s
		elif current_state == State.LEDGE_SIT:
			h3d = 186.0 * s
		elif current_state == State.SLEEP:
			h3d = 120.0 * s
		return Vector2(position.x, position.y + seat_px - h3d)

	var h := 168.0 * s
	if current_state == State.SIT or current_state == State.LEDGE_SIT:
		h = 142.0 * s
	elif current_state == State.SLEEP:
		h = 126.0 * s
	return Vector2(position.x, position.y + seat_px - h)


func _play_hop() -> void:
	if _hop_tween != null and _hop_tween.is_valid():
		_hop_tween.kill()
	_hop_tween = create_tween()
	_hop_tween.tween_property(self, "_hop_offset_y", -22.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hop_tween.tween_property(self, "_hop_offset_y", 0.0, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func _spawn_heart_star_burst(count: int) -> void:
	var glyphs: PackedStringArray = ["♥", "★", "✦", "♪"]
	var colors: Array[Color] = [
		Color(1.0, 0.45, 0.65, 1.0),
		Color(1.0, 0.80, 0.25, 1.0),
		Color(0.55, 0.85, 1.0, 1.0),
	]
	for i in range(count):
		var glyph := glyphs[randi() % glyphs.size()]
		var col := colors[randi() % colors.size()]
		var start := Vector2(randf_range(-42.0, 42.0) * pet_scale, randf_range(-145.0, -95.0) * pet_scale)
		_spawn_floating_symbol(glyph, start, col, randi_range(16, 22), randf_range(-62.0, -40.0), randf_range(0.9, 1.35))


func _spawn_sparkle_burst(count: int) -> void:
	for i in range(count):
		var start := Vector2(randf_range(-52.0, 52.0) * pet_scale, randf_range(-150.0, -40.0) * pet_scale)
		_spawn_floating_symbol("✦", start, Color(1.0, 0.92, 0.55, 1.0), randi_range(14, 22), randf_range(-48.0, -24.0), 0.95)


func _spawn_floating_symbol(glyph: String, start_pos: Vector2, color: Color, font_size: int, rise_y: float, duration: float) -> void:
	if _effects == null:
		return
	var lbl := Label.new()
	lbl.text = glyph
	lbl.position = start_pos
	lbl.add_theme_font_override("font", _ui_font)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.22, 0.14, 0.20, 0.85))
	lbl.add_theme_constant_override("outline_size", 3)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effects.add_child(lbl)

	var drift_x := randf_range(-16.0, 16.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position", start_pos + Vector2(drift_x, rise_y), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, duration).set_delay(duration * 0.35)
	tw.chain().tween_callback(lbl.queue_free)
