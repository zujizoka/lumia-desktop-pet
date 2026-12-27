class_name Lumia3DController
extends Node2D

## Hệ thống nhân vật 3D 3 lớp chuẩn cho Lumia Desktop Pet trên Godot 4.7.2:
##   Lớp 1 — Nền Animation (`AnimationTree` + `AnimationNodeStateMachine` + xương chuẩn Humanoid):
##           Pha trộn mượt 20 động tác từ `lumia_3d.glb` (tương thích Retarget Mixamo / VRMA).
##   Lớp 2 — Ý định AI: nhận thẳng [action], [emotion], [outfit] (+ look_at, head_tilt, point_up).
##           Đổi 3 bộ đồ tức thì bằng bật/tắt `.visible` trên `Outfit_Casual`, `Outfit_Pajama`, `Outfit_Winter`.
##   Lớp 3 — Điều khiển xương & mặt thời gian thực 60 FPS:
##           • SpringBoneSimulator3D (vật lý thật cho 12 chuỗi tóc + 4 chuỗi váy + đuôi khăn đông + collider đầu/ngực)
##           • LookAtModifier3D (cổ + đầu + 2 mắt xanh dõi theo con trỏ chuột mượt mà)
##           • Lip-Sync BlendShapes (`mouth_aa`, `mouth_oh` khớp biên độ giọng Piper TTS & lúc thoại)
##           • Facial BlendShapes + Tự chớp mắt ngẫu nhiên (`blink`, `happy`, `sad`, `surprised`, `think`, `shy`, `pout`)
##           • TwoBoneIK3D (IK 2 xương tay trái/phải để chỉ tay hoặc vươn tay tới điểm đích 3D)

const MODEL_PATH := "res://assets/models/lumia_3d.glb"
const CEL_SHADER_PATH := "res://shaders/anime_cel.gdshader"
const OUTLINE_2D_SHADER_PATH := "res://shaders/pet_2d_outline.gdshader"

# Kích thước SubViewport 3D trong suốt (432x432 MSAA 4x -> đúng tỷ lệ 2:1 SSAA khi scale 0.50 = 216 px, không nhòe khi di chuyển!)
const VIEWPORT_SIZE := Vector2i(432, 432)
# Tỷ lệ hiển thị chính xác 0.50 (2x2 box SSAA sắc nét tuyệt đối ở 100%, vẫn nét 1:1 tới tận 200% zoom!)
const DISPLAY_SCALE := 0.50

# Ánh xạ tên trang phục -> tên Mesh trong lumia_3d.glb
const OUTFIT_MESH_MAP: Dictionary = {
	"casual": "Outfit_Casual",
	"pajama": "Outfit_Pajama",
	"winter": "Outfit_Winter",
}

# Ánh xạ cảm xúc AI -> BlendShape trên `Body_Head`
const EMOTION_SHAPES: PackedStringArray = [
	"happy", "sad", "surprised", "think", "shy", "pout",
]

# Danh sách 15 chuỗi SpringBone chuẩn VRoid Hybrid (1 ahoge + 7 tóc bob + 6 váy xếp ly + 1 đuôi khăn đông)
# [root_bone, end_bone, stiffness, drag, gravity, radius, end_ext_len]
const SPRING_CHAINS: Array = [
	# Cọng ahoge 3D nảy đáng yêu nhất!
	["Hair_Ahoge_01",  "Hair_Ahoge_02",  1.35, 0.22, 0.12, 0.014, 0.045],
	# 7 chuỗi tóc bob bạc mượt từ VRoid Studio 0.14.0
	["Hair_Bob1_01",   "Hair_Bob1_02",   1.65, 0.38, 0.55, 0.020, 0.045],
	["Hair_Bob2_01",   "Hair_Bob2_03",   1.55, 0.38, 0.62, 0.022, 0.045],
	["Hair_Bob3_01",   "Hair_Bob3_04",   1.45, 0.36, 0.68, 0.024, 0.050],
	["Hair_Bob4_01",   "Hair_Bob4_04",   1.45, 0.36, 0.68, 0.024, 0.050],
	["Hair_Bob5_01",   "Hair_Bob5_04",   1.45, 0.36, 0.68, 0.024, 0.050],
	["Hair_Bob6_01",   "Hair_Bob6_03",   1.55, 0.38, 0.62, 0.022, 0.045],
	["Hair_Bob7_01",   "Hair_Bob7_04",   1.45, 0.36, 0.68, 0.024, 0.050],
	# 6 chuỗi chân váy xếp ly 3D thật (F00_001_01_Bottoms) bồng bềnh tự nhiên
	["Skirt_LF_01",    "Skirt_LF_02",    1.85, 0.42, 0.72, 0.024, 0.045],
	["Skirt_RF_01",    "Skirt_RF_02",    1.85, 0.42, 0.72, 0.024, 0.045],
	["Skirt_LB_01",    "Skirt_LB_02",    1.85, 0.42, 0.72, 0.024, 0.045],
	["Skirt_RB_01",    "Skirt_RB_02",    1.85, 0.42, 0.72, 0.024, 0.045],
	["Skirt_LS_01",    "Skirt_LS_02",    1.85, 0.42, 0.72, 0.024, 0.045],
	["Skirt_RS_01",    "Skirt_RS_02",    1.85, 0.42, 0.72, 0.024, 0.045],
	# Đuôi khăn choàng đông 3D phất phơ theo gió
	["Scarf_Tail_01",  "Scarf_Tail_03",  1.15, 0.32, 0.85, 0.018, 0.050],
]

# Các thành phần Viewport & 3D
var viewport: SubViewport
var display_sprite: Sprite2D
var world_root: Node3D
var character_pivot: Node3D
var model_root: Node3D
var camera: Camera3D
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var anim_tree: AnimationTree
var state_machine: AnimationNodeStateMachinePlayback

# Các node Mesh quan trọng
var head_mesh: MeshInstance3D
var outfit_meshes: Dictionary = {}  # "casual" -> MeshInstance3D

# Lớp 3: Modifiers thời gian thực
var spring_sim: SpringBoneSimulator3D
var look_target: Marker3D
var look_modifiers: Array[LookAtModifier3D] = []
var arm_ik: TwoBoneIK3D
var ik_target_l: Marker3D
var ik_target_r: Marker3D
var ik_pole_l: Marker3D
var ik_pole_r: Marker3D

# Trạng thái hiện tại
var is_model_ready: bool = false
var current_outfit: String = "casual"
var current_action: String = "idle"
var current_emotion: String = "idle"
var look_mode: String = "cursor"  # "cursor" | "user" | "left" | "right"
var head_tilt_mode: String = "none"  # "none" | "left" | "right"

# Vật lý & biểu cảm mượt 60 FPS
var user_scale: float = 1.0
var _target_yaw: float = 0.0
var _cur_yaw: float = 0.0
var _target_roll: float = 0.0
var _cur_roll: float = 0.0
var _offset_y_px: float = 0.0
var _vel_world_2d: Vector2 = Vector2.ZERO
var _spring_scale: Vector2 = Vector2.ONE
var _spring_scale_vel: Vector2 = Vector2.ZERO

# Auto-blink & Lip-sync
var _blink_timer: float = 2.4
var _blink_phase: float = -1.0
var _blink_double: bool = false
var _lip_level: float = 0.0
var _lip_oh_level: float = 0.0
var _talk_synth_active: bool = false
var _talk_synth_phase: float = 0.0
var _breeze_time: float = 0.0

# Arm IK blending
var _ik_timer: float = 0.0
var _ik_blend: float = 0.0
var _ik_desired_target: Vector3 = Vector3(-0.22, 0.88, 0.25)

# Bộ đệm tên BlendShape trên Body_Head
var _blend_indices: Dictionary = {}
var _blend_values: Dictionary = {}


func _ready() -> void:
	_setup_viewport_and_stage()
	_load_lumia_model()


func _setup_viewport_and_stage() -> void:
	viewport = get_node_or_null("SubViewport") as SubViewport
	if viewport == null:
		viewport = SubViewport.new()
		viewport.name = "SubViewport"
		add_child(viewport)

	viewport.size = VIEWPORT_SIZE
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_4X

	display_sprite = get_node_or_null("DisplaySprite") as Sprite2D
	if display_sprite == null:
		display_sprite = Sprite2D.new()
		display_sprite.name = "DisplaySprite"
		add_child(display_sprite)
	display_sprite.texture = viewport.get_texture()
	display_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	display_sprite.centered = false
	display_sprite.scale = Vector2(DISPLAY_SCALE, DISPLAY_SCALE)
	# Neo chính giữa đáy bàn chân tại gốc (0, 0) của PetBehavior (402 * 0.50 = 201 px chẵn từng pixel!)
	display_sprite.offset = Vector2(-float(VIEWPORT_SIZE.x) * 0.5, -float(VIEWPORT_SIZE.y) + 30.0)
	var ol2d := ResourceLoader.load(OUTLINE_2D_SHADER_PATH) as Shader
	if ol2d != null:
		var ol_mat := ShaderMaterial.new()
		ol_mat.shader = ol2d
		ol_mat.set_shader_parameter("outline_color", Color(0.30, 0.21, 0.19, 0.90))
		ol_mat.set_shader_parameter("outline_px", 1.35)
		display_sprite.material = ol_mat

	world_root = Node3D.new()
	world_root.name = "World3D"
	viewport.add_child(world_root)

	# Môi trường ánh sáng trung tính anime (tắt ambient mặc định vì anime_cel.gdshader tự pha bóng ấm!)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.0, 0.0, 0.0, 1.0)
	env.ambient_light_energy = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_env := WorldEnvironment.new()
	world_env.name = "AnimeEnvironment"
	world_env.environment = env
	world_root.add_child(world_env)

	# Đèn chính anime cel (chiếu từ trước-trên-trái tạo khối 2 bậc dịu mắt không bóng bẩn)
	var key_light := DirectionalLight3D.new()
	key_light.name = "AnimeKeyLight"
	key_light.light_energy = 1.0
	key_light.light_color = Color(1.0, 0.99, 0.98)
	key_light.shadow_enabled = false
	key_light.rotation_degrees = Vector3(-28.0, 20.0, 0.0)
	world_root.add_child(key_light)

	# Camera ôm trọn chuẩn chiều cao 1.68m của mô hình VRoid Hybrid (+ dư lề trên cho ahoge & nhảy happy!)
	camera = Camera3D.new()
	camera.name = "PetCamera"
	camera.fov = 26.0
	camera.near = 0.1
	camera.far = 25.0
	world_root.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 0.90, 4.25), Vector3(0.0, 0.87, 0.0), Vector3.UP)

	character_pivot = Node3D.new()
	character_pivot.name = "CharacterPivot"
	world_root.add_child(character_pivot)


func _load_lumia_model() -> void:
	model_root = null
	if ResourceLoader.exists(MODEL_PATH):
		var packed := ResourceLoader.load(MODEL_PATH) as PackedScene
		if packed != null:
			model_root = packed.instantiate() as Node3D

	# Dự phòng runtime trực tiếp bằng GLTFDocument nếu chưa qua bước Editor --import
	if model_root == null:
		var abs_glb := ProjectSettings.globalize_path(MODEL_PATH)
		if FileAccess.file_exists(abs_glb):
			var gltf := GLTFDocument.new()
			var state := GLTFState.new()
			if gltf.append_from_file(abs_glb, state) == OK:
				model_root = gltf.generate_scene(state) as Node3D

	if model_root == null:
		push_warning("Lumia3DController: Không load được model 3D tại %s" % MODEL_PATH)
		return
	model_root.name = "LumiaModel"
	character_pivot.add_child(model_root)

	# Tìm các thành phần quan trọng bên trong cây scene glTF
	skeleton = _find_node_by_class(model_root, "Skeleton3D") as Skeleton3D
	anim_player = _find_node_by_class(model_root, "AnimationPlayer") as AnimationPlayer
	head_mesh = _find_mesh_by_name(model_root, "Body_Head")

	for key in OUTFIT_MESH_MAP.keys():
		var m_node := _find_mesh_by_name(model_root, String(OUTFIT_MESH_MAP[key]))
		if m_node != null:
			outfit_meshes[key] = m_node

	# Nâng cấp vật liệu sang Anime Cel-Shading + Viền nét vẽ nâu ấm/xám ấm!
	_apply_anime_cel_materials(model_root)

	# Lập chỉ mục Shape Keys (BlendShapes) trên Body_Head
	_index_head_blend_shapes()

	# Lớp 1: Xây dựng AnimationTree (AnimationNodeStateMachine) pha trộn mượt 20 động tác!
	_setup_animation_tree()

	# Lớp 3: Gắn LookAtModifier3D, TwoBoneIK3D, và SpringBoneSimulator3D + Colliders!
	_setup_look_at_modifiers()
	_setup_arm_ik()
	_setup_spring_bones()

	is_model_ready = (skeleton != null and head_mesh != null)
	set_outfit(current_outfit)
	play_action("idle", true)


func _apply_anime_cel_materials(root_node: Node) -> void:
	var cel_shader := ResourceLoader.load(CEL_SHADER_PATH) as Shader
	if cel_shader == null:
		return

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_node, meshes)

	for mi in meshes:
		if mi.mesh == null:
			continue
		var mname := mi.name
		var is_eye := (mname.begins_with("Eye_"))
		var is_hair := (mname == "Hair_Lumia")
		var is_head := (mname == "Body_Head")
		var scount := mi.mesh.get_surface_count()

		for s_idx in range(scount):
			var src_mat := mi.get_active_material(s_idx)
			var mat_name := src_mat.resource_name if src_mat != null else ""
			var is_unlit := is_eye or mat_name.contains("EyeIris") or mat_name.contains("EyeWhite") or mat_name.contains("EyeHighlight") or mat_name.contains("Eyeline") or mat_name.contains("Eyelash") or mat_name.contains("FaceBrow") or mat_name.contains("FaceMouth") or mat_name.contains("EyeExtra")
			var use_cutout := mat_name.contains("Eyeline") or mat_name.contains("Eyelash") or mat_name.contains("FaceBrow") or mat_name.contains("EyeIris") or mat_name.contains("EyeHighlight") or mat_name.contains("EyeExtra") or mat_name.contains("PajamaTop")

			var sm := ShaderMaterial.new()
			sm.shader = cel_shader
			sm.set_shader_parameter("unlit_mode", is_unlit)
			sm.set_shader_parameter("use_alpha_scissor", use_cutout)
			sm.set_shader_parameter("alpha_scissor", 0.50 if mat_name.contains("EyeHighlight") else 0.20)
			sm.set_shader_parameter("cel_threshold", -0.04)
			sm.set_shader_parameter("cel_softness", 0.09)
			sm.set_shader_parameter("rim_strength", 0.09 if is_hair else (0.04 if is_head else 0.06))

			# Áp bảng bóng màu ấm (shadow_tint) khớp chuẩn anime VRoid + 2D Nano Banana
			var sh_tint := Color(0.89, 0.85, 0.87)
			if mat_name.contains("SKIN") or mat_name.contains("Skin"):
				sh_tint = Color(0.95, 0.85, 0.83)
			elif mat_name.contains("Hair") or mat_name.contains("HAIR"):
				sh_tint = Color(0.86, 0.87, 0.94)
			elif mat_name.contains("F00_002_01_Tops") or mat_name.contains("Sweater"):
				sh_tint = Color(0.91, 0.86, 0.83)
			elif mat_name.contains("Pajama") or mat_name.contains("F00_008_01_Bottoms"):
				sh_tint = Color(0.92, 0.84, 0.82)
			elif mat_name.contains("F00_008_01_Tops") or mat_name.contains("Winter") or mat_name.contains("Cardigan"):
				sh_tint = Color(0.90, 0.84, 0.86)
			elif mat_name.contains("F00_001_01_Bottoms") or mat_name.contains("Skirt"):
				sh_tint = Color(0.80, 0.81, 0.87)
			sm.set_shader_parameter("shadow_tint", sh_tint)

			if src_mat is StandardMaterial3D:
				var std := src_mat as StandardMaterial3D
				sm.set_shader_parameter("albedo_color", std.albedo_color)
				if std.albedo_texture != null:
					sm.set_shader_parameter("albedo_tex", std.albedo_texture)
					sm.set_shader_parameter("use_texture", true)
				else:
					sm.set_shader_parameter("use_texture", false)

			mi.set_surface_override_material(s_idx, sm)


func _index_head_blend_shapes() -> void:
	_blend_indices.clear()
	_blend_values.clear()
	if head_mesh == null or head_mesh.mesh == null:
		return
	var count := head_mesh.get_blend_shape_count()
	for i in range(count):
		var bname := String(head_mesh.mesh.get_blend_shape_name(i))
		_blend_indices[bname] = i
		_blend_values[bname] = 0.0
		head_mesh.set_blend_shape_value(i, 0.0)


# ==============================================================================
# LỚP 1: ANIMATION TREE (PHA TRỘN MƯỢT 20 ĐỘNG TÁC + SẴN SÀNG RETARGET HUMANOID)
# ==============================================================================

func _setup_animation_tree() -> void:
	if anim_player == null:
		return

	# Đảm bảo toàn bộ 20 animation trong lumia_3d.glb đều bật lặp (LOOP_LINEAR)
	var anim_list := anim_player.get_animation_list()
	for aname in anim_list:
		var a := anim_player.get_animation(aname)
		if a != null:
			a.loop_mode = Animation.LOOP_LINEAR

	anim_tree = AnimationTree.new()
	anim_tree.name = "LumiaAnimationTree"
	model_root.add_child(anim_tree)
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)

	var sm := AnimationNodeStateMachine.new()
	var added_states: PackedStringArray = PackedStringArray()
	var idx := 0
	for aname in anim_list:
		var st_name := String(aname)
		var anim_node := AnimationNodeAnimation.new()
		anim_node.animation = st_name
		sm.add_node(st_name, anim_node, Vector2((idx % 5) * 180.0, int(idx / 5) * 90.0))
		added_states.append(st_name)
		idx += 1

	# Kết nối Start -> idle
	if added_states.has("idle"):
		var start_tr := AnimationNodeStateMachineTransition.new()
		start_tr.xfade_time = 0.15
		sm.add_transition("Start", "idle", start_tr)

	# Cho phép chuyển mượt hai chiều giữa mọi trạng thái chính với xfade_time êm 0.24s!
	for a_name in added_states:
		for b_name in added_states:
			if a_name == b_name:
				continue
			var tr := AnimationNodeStateMachineTransition.new()
			tr.xfade_time = 0.18 if (b_name in ["drag", "fall", "surprised"]) else 0.26
			tr.xfade_curve = null
			sm.add_transition(a_name, b_name, tr)

	anim_tree.tree_root = sm
	anim_tree.active = true
	state_machine = anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback


## Hỗ trợ nạp thêm animation ngoài (Mixamo / VRMA đã Retarget sang SkeletonProfileHumanoid)
func register_external_animation(anim_name: String, animation_res: Animation) -> bool:
	if anim_player == null or anim_tree == null or animation_res == null:
		return false
	var lib := anim_player.get_animation_library("")
	if lib == null:
		lib = AnimationLibrary.new()
		anim_player.add_animation_library("", lib)
	animation_res.loop_mode = Animation.LOOP_LINEAR
	if lib.has_animation(anim_name):
		lib.remove_animation(anim_name)
	lib.add_animation(anim_name, animation_res)
	# Bổ sung node mới vào StateMachine ngay tại runtime
	var sm := anim_tree.tree_root as AnimationNodeStateMachine
	if sm != null and not sm.has_node(anim_name):
		var an := AnimationNodeAnimation.new()
		an.animation = anim_name
		sm.add_node(anim_name, an, Vector2(0, -140))
		if sm.has_node("idle"):
			var tr1 := AnimationNodeStateMachineTransition.new()
			tr1.xfade_time = 0.24
			sm.add_transition("idle", anim_name, tr1)
			var tr2 := AnimationNodeStateMachineTransition.new()
			tr2.xfade_time = 0.24
			sm.add_transition(anim_name, "idle", tr2)
	return true


# ==============================================================================
# LỚP 3.1: NATIVE LOOKATMODIFIER3D (CỔ + ĐẦU + 2 MẮT DÕI THEO CHUỘT)
# ==============================================================================

func _setup_look_at_modifiers() -> void:
	if skeleton == null:
		return

	look_target = Marker3D.new()
	look_target.name = "CursorLookTarget"
	look_target.position = Vector3(0.0, 1.42, 2.20)
	character_pivot.add_child(look_target)

	# Xếp đúng thứ tự phân cấp: Neck -> Head -> LeftEye -> RightEye (trên SpringBone để tóc vung theo!)
	var look_configs := [
		["LookAt_Neck",     "Neck",     0.28, deg_to_rad(14.0), deg_to_rad(10.0), 0.22],
		["LookAt_Head",     "Head",     0.55, deg_to_rad(22.0), deg_to_rad(15.0), 0.18],
		["LookAt_LeftEye",  "LeftEye",  0.65, deg_to_rad(11.0), deg_to_rad(8.0),  0.08],
		["LookAt_RightEye", "RightEye", 0.65, deg_to_rad(11.0), deg_to_rad(8.0),  0.08],
	]

	for cfg in look_configs:
		var b_idx := skeleton.find_bone(String(cfg[1]))
		if b_idx == -1:
			continue
		var lm := LookAtModifier3D.new()
		lm.name = String(cfg[0])
		skeleton.add_child(lm)
		lm.bone_name = String(cfg[1])
		lm.target_node = lm.get_path_to(look_target)
		# VRoid Armature xoay 180° quanh Y để hướng mặt về +Z -> trục mặt cục bộ của xương là -Z!
		lm.forward_axis = SkeletonModifier3D.BONE_AXIS_MINUS_Z
		lm.primary_rotation_axis = Vector3.AXIS_Y
		lm.use_secondary_rotation = true
		lm.use_angle_limitation = true
		lm.symmetry_limitation = true
		lm.primary_limit_angle = float(cfg[3])
		lm.secondary_limit_angle = float(cfg[4])
		lm.duration = float(cfg[5])
		lm.influence = float(cfg[2])
		look_modifiers.append(lm)


# ==============================================================================
# LỚP 3.2: NATIVE TWOBONEIK3D (IK 2 XƯƠNG TAY ĐỂ CHỈ TAY / VƯƠN TAY TỚI ĐIỂM ĐÍCH)
# ==============================================================================

func _setup_arm_ik() -> void:
	if skeleton == null:
		return

	ik_target_l = Marker3D.new()
	ik_target_l.name = "IKTargetLeft"
	ik_target_l.position = Vector3(0.24, 0.72, 0.22)
	character_pivot.add_child(ik_target_l)

	ik_target_r = Marker3D.new()
	ik_target_r.name = "IKTargetRight"
	ik_target_r.position = Vector3(-0.24, 0.86, 0.25)
	character_pivot.add_child(ik_target_r)

	ik_pole_l = Marker3D.new()
	ik_pole_l.name = "IKPoleLeft"
	ik_pole_l.position = Vector3(0.32, 0.45, -0.35)
	character_pivot.add_child(ik_pole_l)

	ik_pole_r = Marker3D.new()
	ik_pole_r.name = "IKPoleRight"
	ik_pole_r.position = Vector3(-0.32, 0.45, -0.35)
	character_pivot.add_child(ik_pole_r)

	if skeleton.find_bone("RightUpperArm") == -1 or skeleton.find_bone("RightHand") == -1:
		return

	arm_ik = TwoBoneIK3D.new()
	arm_ik.name = "ArmTwoBoneIK"
	skeleton.add_child(arm_ik)
	arm_ik.setting_count = 1
	arm_ik.set_root_bone_name(0, "RightUpperArm")
	arm_ik.set_middle_bone_name(0, "RightLowerArm")
	arm_ik.set_end_bone_name(0, "RightHand")
	arm_ik.set_target_node(0, arm_ik.get_path_to(ik_target_r))
	arm_ik.set_pole_node(0, arm_ik.get_path_to(ik_pole_r))
	arm_ik.influence = 0.0


# ==============================================================================
# LỚP 3.3: NATIVE SPRINGBONESIMULATOR3D (VẬT LÝ THẬT CHO 12 TÓC + 4 VÁY + KHĂN ĐÔNG)
# ==============================================================================

func _setup_spring_bones() -> void:
	if skeleton == null:
		return

	spring_sim = SpringBoneSimulator3D.new()
	spring_sim.name = "LumiaSpringBoneSimulator"
	skeleton.add_child(spring_sim)

	# Gắn các Collider hình cầu vào Đầu & Ngực theo tỷ lệ mét thật của mô hình VRoid Hybrid!
	var col_head := SpringBoneCollisionSphere3D.new()
	col_head.name = "Col_Head"
	spring_sim.add_child(col_head)
	col_head.bone_name = "Head"
	col_head.position_offset = Vector3(0.0, 0.095, 0.0)
	col_head.radius = 0.132

	var col_neck := SpringBoneCollisionSphere3D.new()
	col_neck.name = "Col_Chest"
	spring_sim.add_child(col_neck)
	col_neck.bone_name = "UpperChest"
	col_neck.position_offset = Vector3(0.0, 0.0, 0.0)
	col_neck.radius = 0.112

	# Lọc những chuỗi tồn tại trong Skeleton3D và cấu hình vật lý riêng từng chuỗi
	var valid_chains: Array = []
	for ch in SPRING_CHAINS:
		if skeleton.find_bone(String(ch[0])) != -1 and skeleton.find_bone(String(ch[1])) != -1:
			valid_chains.append(ch)

	spring_sim.setting_count = valid_chains.size()
	for i in range(valid_chains.size()):
		var ch: Array = valid_chains[i]
		spring_sim.set_root_bone_name(i, String(ch[0]))
		spring_sim.set_end_bone_name(i, String(ch[1]))
		spring_sim.set_extend_end_bone(i, true)
		spring_sim.set_end_bone_length(i, float(ch[6]))
		spring_sim.set_stiffness(i, float(ch[2]))
		spring_sim.set_drag(i, float(ch[3]))
		spring_sim.set_gravity(i, float(ch[4]))
		spring_sim.set_gravity_direction(i, Vector3(0.0, -1.0, 0.0))
		spring_sim.set_radius(i, float(ch[5]))
		spring_sim.set_enable_all_child_collisions(i, true)


# ==============================================================================
# GIAO DIỆN CÔNG KHAI (KẾT NỐI TỪ PET_BEHAVIOR & AI LỚP 2)
# ==============================================================================

## Đổi bộ trang phục tức thì bằng bật/tắt visible (trả về true nếu có mesh 3D tương ứng)
func set_outfit(outfit_name: String) -> bool:
	var key := outfit_name.strip_edges().to_lower()
	if not outfit_meshes.has(key):
		return false
	current_outfit = key
	for k in outfit_meshes.keys():
		var mi := outfit_meshes[k] as MeshInstance3D
		if mi != null:
			mi.visible = (k == key)
	impulse_squash(Vector2(1.08, 0.92))
	return true


func has_3d_outfit(outfit_name: String) -> bool:
	return outfit_meshes.has(outfit_name.strip_edges().to_lower())


## Chuyển động tác mượt qua AnimationTree (Lớp 1)
func play_action(action_name: String, force: bool = false) -> void:
	var clean := action_name.strip_edges().to_lower()
	if clean == "point_up":
		trigger_point_up()
		clean = "idle"
	if not force and clean == current_action:
		return
	current_action = clean
	if state_machine != null and anim_player != null:
		if anim_player.has_animation(clean):
			state_machine.travel(clean)
		elif anim_player.has_animation("idle"):
			state_machine.travel("idle")


## Đặt cảm xúc khuôn mặt (Lớp 3 BlendShapes)
func set_emotion(emotion_name: String) -> void:
	current_emotion = emotion_name.strip_edges().to_lower()


## Đặt ý định hướng nhìn & nghiêng đầu từ AI (ví dụ look_at: cursor, head_tilt: left)
func set_look_intent(mode: String, tilt: String = "none") -> void:
	if mode != "":
		look_mode = mode.strip_edges().to_lower()
	if tilt != "":
		head_tilt_mode = tilt.strip_edges().to_lower()


## Kích hoạt TwoBoneIK3D để Lumia giơ tay chỉ lên cửa sổ / điểm đích 3D!
func trigger_point_up(duration_sec: float = 2.8) -> void:
	_ik_desired_target = Vector3(-0.18, 0.88, 0.28)
	_ik_timer = duration_sec


func point_at_screen_pos(screen_pos: Vector2, pet_screen_pos: Vector2, duration_sec: float = 2.6) -> void:
	var rel := (screen_pos - pet_screen_pos) / 420.0
	_ik_desired_target = Vector3(
		clampf(rel.x * 0.45, -0.34, 0.12),
		clampf(0.55 - rel.y * 0.42, 0.35, 0.95),
		0.28
	)
	_ik_timer = duration_sec


## Xoay mượt góc quay 3D khi Lumia đi trái / phải trên thanh taskbar
func set_facing_yaw_deg(yaw_deg: float) -> void:
	_target_yaw = deg_to_rad(yaw_deg)


func set_body_roll_rad(roll_rad: float) -> void:
	_target_roll = clampf(roll_rad, -0.28, 0.28)


func set_offset_y(offset_y_px: float) -> void:
	_offset_y_px = offset_y_px


## Cập nhật tỷ lệ thu phóng do người dùng chọn (0.50 .. 2.20)
func set_user_scale(scale_val: float) -> void:
	user_scale = clampf(scale_val, 0.5, 2.2)
	if display_sprite != null:
		display_sprite.position = Vector2(0.0, round(_offset_y_px * user_scale))
		display_sprite.scale = Vector2(DISPLAY_SCALE * user_scale * _spring_scale.x, DISPLAY_SCALE * user_scale * _spring_scale.y)


func set_velocity_2d(vel_px_per_sec: Vector2) -> void:
	_vel_world_2d = vel_px_per_sec


func set_talking_synth(active: bool) -> void:
	_talk_synth_active = active


## Truyền biên độ âm thanh thực từ Piper TTS (0.0..1.0) để nhép miệng chính xác!
func set_tts_lip_amplitude(amp: float) -> void:
	_lip_level = clampf(amp, 0.0, 1.0)


func impulse_squash(squash_vec: Vector2) -> void:
	_spring_scale = squash_vec
	_spring_scale_vel = Vector2.ZERO


func get_bone_count() -> int:
	return skeleton.get_bone_count() if skeleton != null else 0


func get_blend_shape_names() -> PackedStringArray:
	return PackedStringArray(_blend_indices.keys())


func get_spring_chain_count() -> int:
	return spring_sim.setting_count if spring_sim != null else 0


# ==============================================================================
# VÒNG LẶP 60 FPS: LOOK-AT, SPRINGBONE WIND+INERTIA, LIP-SYNC, BLINK, IK!
# ==============================================================================

func _process(delta: float) -> void:
	if not is_model_ready:
		return
	var dt := minf(delta, 0.05)
	_breeze_time += dt

	# 1. Xoay thân 3D mượt + lò xo squash/stretch khi nhảy/rơi/đổi đồ
	_cur_yaw = lerp_angle(_cur_yaw, _target_yaw, minf(1.0, dt * 8.5))
	_cur_roll = lerpf(_cur_roll, _target_roll, minf(1.0, dt * 10.0))
	var f_s := (Vector2.ONE - _spring_scale) * 195.0 - _spring_scale_vel * 16.0
	_spring_scale_vel += f_s * dt
	_spring_scale += _spring_scale_vel * dt
	_spring_scale.x = clampf(_spring_scale.x, 0.80, 1.24)
	_spring_scale.y = clampf(_spring_scale.y, 0.80, 1.24)

	if character_pivot != null:
		var tilt_z := 0.0
		if head_tilt_mode == "left":
			tilt_z = 0.08
		elif head_tilt_mode == "right":
			tilt_z = -0.08
		character_pivot.rotation = Vector3(0.0, _cur_yaw, _cur_roll + tilt_z)
	if display_sprite != null:
		display_sprite.position = Vector2(0.0, round(_offset_y_px * user_scale))
		display_sprite.scale = Vector2(DISPLAY_SCALE * user_scale * _spring_scale.x, DISPLAY_SCALE * user_scale * _spring_scale.y)

	# 2. Look-At IK: Cổ + Đầu + 2 Mắt tự dõi theo con trỏ chuột (tắt nhẹ lúc ngủ/chóng mặt)
	_update_look_at_target(dt)

	# 3. SpringBone: Gió tự nhiên + lực quán tính khi Lumia đi dạo / kéo thả chuột!
	_update_spring_external_force()

	# 4. Facial BlendShapes: Biểu cảm cảm xúc + Tự chớp mắt + Lip-Sync Piper TTS!
	_update_facial_blend_shapes(dt)

	# 5. Arm TwoBoneIK3D: Pha trộn mượt khi chỉ tay / vươn tay
	_update_arm_ik(dt)


func _update_look_at_target(dt: float) -> void:
	if look_target == null:
		return
	var allow_look := not (current_action in ["sleep", "dizzy", "stretch", "climb"])
	var eye_y := 1.42
	var head_2d_off := -148.0
	if current_action in ["sit", "sleep"]:
		eye_y = 0.72
		head_2d_off = -82.0
	elif current_action == "ledge_sit":
		eye_y = 1.08
		head_2d_off = -112.0
	var desired_pos := Vector3(0.0, eye_y, 2.25)

	if look_mode == "left":
		desired_pos = Vector3(0.95, eye_y, 1.95)
	elif look_mode == "right":
		desired_pos = Vector3(-0.95, eye_y, 1.95)
	elif look_mode == "cursor" and DisplayServer.get_name() != "headless":
		var mpos := get_viewport().get_mouse_position()
		var p_node := get_parent()
		if p_node != null and p_node.get("desktop_world") != null:
			var dw: DesktopWorldMonitor = p_node.get("desktop_world")
			if dw != null and dw.has_live_cursor:
				mpos = dw.cursor_pos
		var head_2d := global_position + Vector2(0.0, head_2d_off * user_scale)
		var d2 := mpos - head_2d
		if d2.length() < 680.0:
			var nx := clampf(d2.x / 420.0, -1.0, 1.0)
			var ny := clampf(-d2.y / 360.0, -0.75, 0.85)
			desired_pos = Vector3(nx * 1.15, eye_y + ny * 0.70, 2.10)

	look_target.position = look_target.position.lerp(desired_pos, minf(1.0, dt * 8.0))

	var base_infs := [0.28, 0.55, 0.65, 0.65]
	var mult := 1.0 if allow_look else 0.0
	for i in range(mini(look_modifiers.size(), base_infs.size())):
		look_modifiers[i].influence = lerpf(look_modifiers[i].influence, base_infs[i] * mult, minf(1.0, dt * 6.0))


func _update_spring_external_force() -> void:
	if spring_sim == null:
		return
	# Gió nhẹ tự nhiên 2 sóng hài giúp tóc trắng, cọng ahoge & đuôi khăn đông luôn sống động!
	var wind_x := sin(_breeze_time * 1.35) * 0.12 + sin(_breeze_time * 2.85 + 0.9) * 0.05
	var wind_z := cos(_breeze_time * 1.05) * 0.06
	# Lực quán tính ngược hướng vận tốc đi bộ/chạy/kéo thả trên desktop (mềm mại, không bay tạt che mặt!)
	var inertia_x := clampf(-_vel_world_2d.x * 0.0024, -0.62, 0.62)
	var inertia_y := clampf(_vel_world_2d.y * 0.0018, -0.55, 0.65)
	if current_action == "fall":
		inertia_y = 0.85  # Gió thổi ngược từ dưới lên khi rơi!
	spring_sim.external_force = Vector3(wind_x + inertia_x, inertia_y, wind_z)


func _update_facial_blend_shapes(dt: float) -> void:
	if head_mesh == null:
		return

	# A. Cảm xúc chính (smooth lerp)
	for emo in EMOTION_SHAPES:
		var target := 1.0 if (current_emotion == emo or current_action == emo) else 0.0
		if current_action == "vibe" and emo == "happy":
			target = 0.85
		elif current_action == "drag" and emo == "surprised":
			target = 1.0
		_lerp_blend(emo, target, dt * 10.0)

	# B. Chớp mắt tự nhiên (tự nhắm kín khi ngủ; nhường happy khi cười tít mắt ^ ^)
	var blink_target := 0.0
	if current_action == "sleep":
		blink_target = 1.0
		_blink_phase = -1.0
	elif _blend_values.get("happy", 0.0) > 0.45:
		blink_target = 0.0
		_blink_phase = -1.0
	else:
		if _blink_phase >= 0.0:
			_blink_phase += dt * 7.8
			if _blink_phase >= 1.0:
				_blink_phase = -1.0
				if _blink_double:
					_blink_double = false
					_blink_timer = 0.14
				else:
					_blink_timer = randf_range(2.6, 5.4)
			else:
				blink_target = sin(_blink_phase * PI)
		else:
			_blink_timer -= dt
			if _blink_timer <= 0.0:
				_blink_phase = 0.0
				_blink_double = (randf() < 0.22)
	_lerp_blend("blink", blink_target, dt * 28.0)

	# C. Lip-Sync: ưu tiên biên độ thực từ Piper TTS; dự phòng sóng âm tiết khi chat chữ
	var aa_target := 0.0
	var oh_target := 0.0
	if current_action == "yawn":
		oh_target = 0.88
	elif _lip_level > 0.04:
		_talk_synth_phase += dt * 14.0
		var v_mix := 0.5 + 0.5 * sin(_talk_synth_phase)
		aa_target = clampf(_lip_level * (0.45 + 0.65 * v_mix), 0.0, 1.0)
		oh_target = clampf(_lip_level * (0.65 * (1.0 - v_mix)), 0.0, 0.85)
	elif _talk_synth_active or current_action == "talk":
		_talk_synth_phase += dt * 11.5
		var env_a := maxf(0.0, sin(_talk_synth_phase) * 0.72 + sin(_talk_synth_phase * 2.3 + 0.7) * 0.35)
		var env_o := maxf(0.0, cos(_talk_synth_phase * 1.45) * 0.55)
		aa_target = clampf(env_a * 0.85, 0.0, 0.90)
		oh_target = clampf(env_o * 0.55, 0.0, 0.60)

	# Tránh chồng 2 miệng mở cùng lúc khi happy / surprised đang ở mức 1.0
	var mouth_busy := maxf(float(_blend_values.get("happy", 0.0)), float(_blend_values.get("surprised", 0.0)))
	var mouth_scale := clampf(1.0 - mouth_busy * 0.85, 0.15, 1.0)
	_lerp_blend("mouth_aa", aa_target * mouth_scale, dt * 22.0)
	_lerp_blend("mouth_oh", oh_target * mouth_scale, dt * 22.0)


func _lerp_blend(shape_name: String, target: float, speed: float) -> void:
	if not _blend_indices.has(shape_name):
		return
	var cur := float(_blend_values.get(shape_name, 0.0))
	var nxt := lerpf(cur, clampf(target, 0.0, 1.0), minf(1.0, speed))
	_blend_values[shape_name] = nxt
	head_mesh.set_blend_shape_value(int(_blend_indices[shape_name]), nxt)


func _update_arm_ik(dt: float) -> void:
	if arm_ik == null or ik_target_r == null:
		return
	if _ik_timer > 0.0:
		_ik_timer -= dt
		_ik_blend = lerpf(_ik_blend, 1.0, minf(1.0, dt * 7.0))
	else:
		_ik_blend = lerpf(_ik_blend, 0.0, minf(1.0, dt * 5.0))
	ik_target_r.position = ik_target_r.position.lerp(_ik_desired_target, minf(1.0, dt * 9.0))
	arm_ik.influence = _ik_blend


## Bật/tắt hoàn toàn SubViewport 3D và tiến trình cập nhật xương để chế độ 2D không tốn GPU/CPU
func set_3d_active(active: bool) -> void:
	visible = active
	set_process(active)
	if viewport != null:
		viewport.render_target_update_mode = (
			SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
		)


# ==============================================================================
# HÀM TIỆN ÍCH TÌM NODE TRONG CÂY GLTF
# ==============================================================================

func _find_node_by_class(node: Node, cls_name: String) -> Node:
	if node.get_class() == cls_name:
		return node
	for ch in node.get_children():
		var found := _find_node_by_class(ch, cls_name)
		if found != null:
			return found
	return null


func _find_mesh_by_name(node: Node, target_name: String) -> MeshInstance3D:
	if node is MeshInstance3D and node.name == target_name:
		return node as MeshInstance3D
	for ch in node.get_children():
		var found := _find_mesh_by_name(ch, target_name)
		if found != null:
			return found
	return null


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for ch in node.get_children():
		_collect_meshes(ch, out)
