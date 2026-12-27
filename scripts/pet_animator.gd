class_name PetAnimator
extends Node2D

## Bộ hiển thị nhân vật 2D ảnh tĩnh cho Lumia:
## - Hiển thị trực tiếp các ảnh PNG gốc (1 frame tĩnh mỗi biểu cảm/tư thế, không phát sprite-sheet animation).
## - Giữ nguyên độ sắc nét tuyệt đối của hình vẽ gốc (không méo hình, không co giãn thở giả).
## - Hỗ trợ lật hướng trái/phải tức thì và chuyển biểu cảm/trang phục mượt mà.

const SPRITE_SIZE := 320.0
const SPRITE_ANCHOR_Y := 316.0
const BASE_SCALE := 0.55  # 320 * 0.55 = 176 px sắc nét trên màn hình Windows 11

var _front_sprite: AnimatedSprite2D
var _current_anim: String = ""
var _facing_left: bool = false
var _offset_y: float = 0.0
var user_scale: float = 1.0


func _ready() -> void:
	_front_sprite = _create_sprite_layer("FrontSprite", 1)
	_front_sprite.modulate.a = 1.0


func _create_sprite_layer(node_name: String, z_ord: int) -> AnimatedSprite2D:
	var existing := get_node_or_null(node_name) as AnimatedSprite2D
	if existing != null:
		return existing
	var s := AnimatedSprite2D.new()
	s.name = node_name
	s.centered = false
	s.offset = Vector2(-SPRITE_SIZE * 0.5, -SPRITE_ANCHOR_Y)
	s.scale = Vector2(BASE_SCALE, BASE_SCALE)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	s.z_index = z_ord
	add_child(s)
	return s


## Truy cập AnimatedSprite2D chính (giữ tương thích với mọi script & kiểm thử)
func get_primary_sprite() -> AnimatedSprite2D:
	return _front_sprite


## Nạp bộ SpriteFrames ảnh tĩnh mới (khi đổi trang phục)
func set_sprite_frames(sf: SpriteFrames, _crossfade_sec: float = 0.0) -> void:
	if sf == null or _front_sprite == null:
		return
	var prev_anim := _current_anim if _current_anim != "" else "idle"
	_front_sprite.sprite_frames = sf
	_show_static_pose(prev_anim)


## Hiển thị đúng ảnh tĩnh của biểu cảm / tư thế (không chạy hoạt ảnh nhiều frame)
func play_animation(anim_name: String, _crossfade_sec: float = 0.0, force_restart: bool = false) -> void:
	if _front_sprite == null or _front_sprite.sprite_frames == null:
		return
	var sf := _front_sprite.sprite_frames
	var target := anim_name if sf.has_animation(anim_name) else "idle"
	if not sf.has_animation(target):
		return
	if not force_restart and target == _current_anim:
		return
	_show_static_pose(target)


func get_current_animation() -> String:
	return _current_anim


func get_current_frame_count() -> int:
	if _front_sprite == null or _front_sprite.sprite_frames == null:
		return 0
	if _current_anim == "" or not _front_sprite.sprite_frames.has_animation(_current_anim):
		return 0
	return _front_sprite.sprite_frames.get_frame_count(_current_anim)


## Lật hướng trái/phải sắc nét không bóp méo ảnh 2D
func set_facing_left(left: bool, _animated: bool = false) -> void:
	_facing_left = left
	if _front_sprite != null:
		_front_sprite.flip_h = left


func set_speed_scale(_spd: float) -> void:
	pass


func set_target_rotation(_rad: float) -> void:
	pass


func set_offset_y(py: float) -> void:
	_offset_y = py
	if _front_sprite != null:
		_front_sprite.position = Vector2(0.0, _offset_y * user_scale)


## Cập nhật tỷ lệ thu phóng cho lớp ảnh tĩnh 2D (0.50 .. 2.20)
func set_user_scale(scale_val: float) -> void:
	user_scale = clampf(scale_val, 0.5, 2.2)
	if _front_sprite != null:
		_front_sprite.scale = Vector2(BASE_SCALE * user_scale, BASE_SCALE * user_scale)
		_front_sprite.position = Vector2(0.0, _offset_y * user_scale)


func set_idle_sway_enabled(_enabled: bool) -> void:
	pass


func impulse_squash(_target_scale: Vector2, _kick_vel: Vector2 = Vector2.ZERO) -> void:
	pass


func _show_static_pose(pose_name: String) -> void:
	var sf := _front_sprite.sprite_frames
	var target := pose_name if sf.has_animation(pose_name) else "idle"
	if not sf.has_animation(target):
		return
	_current_anim = target
	_front_sprite.stop()
	_front_sprite.animation = target
	_front_sprite.frame = 0
	_front_sprite.flip_h = _facing_left
	_front_sprite.scale = Vector2(BASE_SCALE * user_scale, BASE_SCALE * user_scale)
	_front_sprite.rotation = 0.0
	_front_sprite.position = Vector2(0.0, _offset_y * user_scale)
	_front_sprite.modulate.a = 1.0
