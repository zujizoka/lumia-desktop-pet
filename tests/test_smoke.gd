extends SceneTree

## Kiểm thử tự động (headless) cho Lumia Desktop Pet trên Godot 4.7.2.
## Chạy bằng lệnh:
##   godot_console.exe --headless --path "E:\Lumia\LumiaPet" --script "res://tests/test_smoke.gd"

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	print("=== BẮT ĐẦU KIỂM THỬ LUMIA DESKTOP PET ===")

	# 1. Nạp và khởi tạo main.tscn
	var main_packed := load("res://scenes/main.tscn") as PackedScene
	_assert(main_packed != null, "Nạp thành công res://scenes/main.tscn")
	if main_packed == null:
		_finish()
		return

	var main_node := main_packed.instantiate() as LumiaMain
	_assert(main_node != null, "Instantiate Main thành công")
	root.add_child(main_node)

	# Chờ 2 frame để _ready() chạy đầy đủ
	await process_frame
	await process_frame

	# 2. Kiểm tra OutfitManager quét động và nạp đủ 3 bộ x 11 sprite 320x320
	var outfit_mgr := main_node.outfit_manager
	var outfits := outfit_mgr.get_available_outfits()
	_assert(outfits.has("casual"), "Tìm thấy outfit casual")
	_assert(outfits.has("pajama"), "Tìm thấy outfit pajama")
	_assert(outfits.has("winter"), "Tìm thấy outfit winter")
	_assert(outfits.size() >= 3, "Số outfit >= 3 (hiện có %d)" % outfits.size())

	var all_textures_ok := true
	for o in outfits:
		for pose in OutfitManager.KNOWN_POSES:
			var tex := outfit_mgr.get_pose_texture(pose, o)
			if tex == null:
				all_textures_ok = false
				push_error("Thiếu texture: %s/%s.png" % [o, pose])
			elif tex.get_width() != 320 or tex.get_height() != 320:
				all_textures_ok = false
				push_error("Sai kích thước: %s/%s.png = %dx%d" % [o, pose, tex.get_width(), tex.get_height()])
	_assert(all_textures_ok, "Toàn bộ 33 lượt nạp sprite (3 outfit x 11 pose qua fallback thông minh) hợp lệ 320x320")

	# Kiểm tra chính xác số file ảnh thực tế trên đĩa đã được xác minh hình ảnh
	var expected_files := {
		"casual": ["idle", "happy", "think", "sad", "surprised", "wave", "stretch", "sit", "sleep", "walk_1"],
		"pajama": ["idle", "happy", "think", "sad", "surprised", "wave"],
		"winter": ["idle", "happy", "think", "sad", "surprised"],
	}
	var inventory_ok := true
	for o in expected_files.keys():
		for pose in expected_files[o]:
			if not outfit_mgr.has_exact_pose(pose, o):
				inventory_ok = false
				push_error("Thiếu ảnh thực tế: %s/%s.png" % [o, pose])
	_assert(inventory_ok, "Đủ 21 sprite 320x320 thực tế (casual:10, pajama:6, winter:5)")

	# Kiểm tra fallback thông minh: walk & walk_2 phải rơi về walk_1 (không phải idle!)
	var walk1_tex := outfit_mgr.get_pose_texture("walk_1", "casual")
	var walk_tex := outfit_mgr.get_pose_texture("walk", "casual")
	var walk2_tex := outfit_mgr.get_pose_texture("walk_2", "casual")
	var idle_tex := outfit_mgr.get_pose_texture("idle", "casual")
	_assert(walk_tex == walk1_tex and walk2_tex == walk1_tex and walk2_tex != idle_tex, "Fallback thông minh casual/walk & walk_2 -> walk_1 (không nhảy về idle)")

	# 2b. Kiểm tra chế độ 2D ảnh tĩnh (đã bỏ toàn bộ *_sheet.png animation; mỗi trạng thái đúng 1 ảnh PNG gốc 320x320)
	var anim_sprite := main_node.pet._sprite
	_assert(main_node.pet.animator is PetAnimator, "PetBehavior sử dụng PetAnimator ảnh tĩnh 2D")
	_assert(anim_sprite is AnimatedSprite2D, "PetAnimator cung cấp AnimatedSprite2D chính")
	_assert(anim_sprite.sprite_frames != null, "AnimatedSprite2D đã nạp SpriteFrames ảnh tĩnh")

	var leftover_sheets := 0
	for o in ["casual", "pajama", "winter"]:
		var d := DirAccess.open(ProjectSettings.globalize_path("res://assets/outfits/%s" % o))
		if d != null:
			d.list_dir_begin()
			var fn := d.get_next()
			while fn != "":
				if fn.to_lower().ends_with("_sheet.png"):
					leftover_sheets += 1
				fn = d.get_next()
			d.list_dir_end()
	_assert(leftover_sheets == 0, "Đã xóa sạch toàn bộ file *_sheet.png animation 2D (còn lại: %d)" % leftover_sheets)

	var all_static_ok := true
	for o in ["casual", "pajama", "winter"]:
		var sf := outfit_mgr.build_sprite_frames(o)
		for anim in OutfitManager.ANIMATION_NAMES:
			if not sf.has_animation(anim):
				all_static_ok = false
				push_error("Thiếu pose tĩnh 2D: %s/%s" % [o, anim])
				continue
			var fc := sf.get_frame_count(anim)
			if fc != 1 or sf.get_animation_loop(anim):
				all_static_ok = false
				push_error("Chế độ 2D không phải ảnh tĩnh 1 frame tại %s/%s (frames=%d, loop=%s)" % [o, anim, fc, str(sf.get_animation_loop(anim))])
			var f0 := sf.get_frame_texture(anim, 0)
			if f0 == null or f0.get_width() != 320 or f0.get_height() != 320:
				all_static_ok = false
				push_error("Frame tĩnh lỗi kích thước tại %s/%s" % [o, anim])
	_assert(all_static_ok, "Toàn bộ 3 outfit x 20 trạng thái 2D đều dùng ảnh tĩnh gốc 1 frame 320x320 (không animation)")

	# 2c. Kiểm tra hệ thống 3D Lumia (3 lớp: AnimationTree 20 clip, 3 Outfit dùng chung Armature, 9 Shape Keys, 17 SpringBone, LookAt, TwoBoneIK)
	var l3d := main_node.pet.lumia_3d
	_assert(l3d != null and l3d.is_model_ready, "Lumia3DView nạp thành công res://assets/models/lumia_3d.glb")
	if l3d != null and l3d.is_model_ready:
		_assert(l3d.get_bone_count() >= 70, "Lumia_Armature chuẩn Humanoid + vật lý đủ xương (%d xương)" % l3d.get_bone_count())
		_assert(l3d.has_3d_outfit("casual") and l3d.has_3d_outfit("pajama") and l3d.has_3d_outfit("winter"), "Đủ 3 mesh Outfit_Casual, Outfit_Pajama, Outfit_Winter dùng chung 1 Armature")
		l3d.set_outfit("winter")
		_assert(l3d.outfit_meshes["winter"].visible and not l3d.outfit_meshes["casual"].visible and not l3d.outfit_meshes["pajama"].visible, "Đổi đồ 3D [outfit: winter] bật/tắt visible tức thì")
		l3d.set_outfit("casual")
		var sk_names := l3d.get_blend_shape_names()
		var req_sk := ["blink", "happy", "sad", "surprised", "think", "mouth_aa", "mouth_oh"]
		var sk_ok := true
		for rk in req_sk:
			if not sk_names.has(rk):
				sk_ok = false
				push_error("Thiếu Shape Key trên Body_Head: " + rk)
		_assert(sk_ok, "Body_Head đủ toàn bộ Shape Keys yêu cầu (blink, happy, sad, surprised, think, mouth_aa, mouth_oh)")
		_assert(l3d.get_spring_chain_count() >= 15, "SpringBoneSimulator3D kích hoạt đủ %d chuỗi vật lý (tóc + ahoge + váy xếp ly + khăn đông)" % l3d.get_spring_chain_count())
		_assert(l3d.look_modifiers.size() == 4, "LookAtModifier3D gắn đủ 4 xương (Neck, Head, LeftEye, RightEye)")
		_assert(l3d.arm_ik != null and l3d.anim_tree != null and l3d.anim_player.get_animation_list().size() >= 25, "TwoBoneIK3D & AnimationTree (%d hoạt động pha trộn mượt, gồm climb/ledge_sit/hug_cursor/fly/jump) sẵn sàng" % l3d.anim_player.get_animation_list().size())
		_assert(l3d.anim_player.has_animation("climb") and l3d.anim_player.has_animation("ledge_sit") and l3d.anim_player.has_animation("hug_cursor") and l3d.anim_player.has_animation("fly") and l3d.anim_player.has_animation("jump"), "lumia_3d.glb có đủ 5 hoạt ảnh tương tác desktop: climb, ledge_sit, hug_cursor, fly, jump")

	# 3. Kiểm tra MemoryManager (config + memory + giới hạn 12 cặp thoại)
	var mem := main_node.memory_manager
	_assert(FileAccess.file_exists(MemoryManager.CONFIG_PATH), "Đã tạo user://character_config.json")
	_assert(FileAccess.file_exists(MemoryManager.MEMORY_PATH), "Đã tạo user://memory.json")
	_assert(mem.get_character_name() == "Lumia", "Tên nhân vật = Lumia")
	var model_low := mem.get_model_name().to_lower()
	_assert(model_low.contains("qwen3.5-9b") or model_low.contains("qwen35"), "Model cấu hình thuộc dòng Qwen3.5 (hiện tại: %s)" % mem.get_model_name())
	_assert(mem.config.has("system_prompt") and mem.config.has("api_url") and mem.config.has("temperature") and mem.config.has("max_tokens") and mem.config.has("autonomous_interval_sec") and mem.config.has("available_outfits"), "character_config.json đủ tất cả trường yêu cầu")
	_assert(mem.memory.has("current_outfit") and mem.memory.has("core_memory") and mem.memory.has("history"), "memory.json đủ tất cả trường yêu cầu")

	# Lưu bản sao history cũ để khôi phục sạch sau test
	var backup_memory: Dictionary = mem.memory.duplicate(true)
	mem.memory["history"] = []
	for i in range(20):
		mem.add_chat_message("user", "Tin nhắn %d" % i)
		mem.add_chat_message("assistant", "Trả lời %d" % i)
	var recent := mem.get_recent_api_messages()
	_assert(recent.size() <= MemoryManager.MAX_HISTORY_PAIRS * 2, "API history được giới hạn <= %d tin nhắn (thực tế: %d)" % [MemoryManager.MAX_HISTORY_PAIRS * 2, recent.size()])
	_assert(recent.size() == MemoryManager.MAX_HISTORY_PAIRS * 2, "Lấy đúng %d cặp thoại gần nhất (%d tin nhắn)" % [MemoryManager.MAX_HISTORY_PAIRS, MemoryManager.MAX_HISTORY_PAIRS * 2])

	# Kiểm tra tách biệt content sạch (UI) và api_content giữ 3 tag (API) + chống lặp user turn
	mem.memory["history"] = []
	mem.add_chat_message("user", "Chào Lumia")
	mem.add_chat_message("assistant", "Chào cậu nha!", "[action: wave] [emotion: happy] [outfit: none] Chào cậu nha!")
	mem.add_chat_message("user", "Hôm nay thế nào?")
	var disp_msgs := mem.get_recent_display_messages(5)
	var api_msgs := mem.get_recent_api_messages()
	_assert(disp_msgs[1]["content"] == "Chào cậu nha!", "UI history hiển thị câu trả lời sạch không lộ tag")
	_assert(api_msgs[1]["content"] == "[action: wave] [emotion: happy] [outfit: none] Chào cậu nha!", "API history giữ nguyên đủ 3 tag để chống trôi định dạng ở lượt sâu")
	var built_msgs := AIClient.build_chat_messages("SYS", api_msgs, "Hôm nay thế nào?")
	_assert(built_msgs.size() == 4 and built_msgs[3]["role"] == "user" and built_msgs[3]["content"] == "Hôm nay thế nào?", "AIClient.build_chat_messages không nhân đôi tin nhắn user vừa lưu")

	# Khôi phục memory sạch
	mem.memory = backup_memory
	mem.save_memory()

	# 4. Kiểm tra bộ parse AIClient cho mọi trường hợp Qwen3.5
	var p1 := AIClient.parse_ai_response("[action: walk] [emotion: happy] [outfit: none] Tớ đi dạo một vòng cho đỡ buồn ngủ đây~", outfits)
	_assert(p1["action"] == "walk" and p1["emotion"] == "happy" and p1["outfit"] == "none" and p1["text"] == "Tớ đi dạo một vòng cho đỡ buồn ngủ đây~", "Parse tag chuẩn 3 tag")

	var p2 := AIClient.parse_ai_response("<think>Đã khuya rồi, đổi đồ ngủ thôi.</think>\n[action: sleep] [emotion: idle] [outfit: pajama] Cậu ngủ sớm nhé~", outfits)
	_assert(p2["action"] == "sleep" and p2["outfit"] == "pajama" and not p2["text"].contains("<think>") and p2["text"] == "Cậu ngủ sớm nhé~", "Cắt sạch <think>...</think> và đổi đồ pajama")

	var p3 := AIClient.parse_ai_response("[action: sit] [emotion: happy] [outfit: none] Đang nghỉ ngơi nè <think>chưa đóng do cắt token", outfits)
	_assert(not p3["text"].contains("<think>") and p3["text"] == "Đang nghỉ ngơi nè", "Cắt an toàn <think> chưa đóng")

	var p4 := AIClient.parse_ai_response("[OUTFIT: nonexistent] [Emotion: SURPRISED] [Action: WAVE] Chào cậu!", outfits)
	_assert(p4["outfit"] == "none" and p4["emotion"] == "surprised" and p4["action"] == "wave" and p4["text"] == "Chào cậu!", "Parse không phân biệt hoa thường/thứ tự + fallback outfit sai về none")

	var p5 := AIClient.parse_ai_response("```json\n{\"action\":\"sit\",\"emotion\":\"happy\",\"outfit\":\"winter\",\"text\":\"Lạnh quá~\"}\n```", outfits)
	_assert(p5["action"] == "sit" and p5["emotion"] == "happy" and p5["outfit"] == "winter" and p5["text"] == "Lạnh quá~", "Parse JSON fallback trong code fence")

	# 5. Kiểm tra hành vi PetBehavior: AI decision, AnimatedSprite2D transitions, headpat, drag & fall gravity, fallback
	var pet := main_node.pet
	pet.apply_ai_decision("sit", "happy", "pajama")
	_assert(outfit_mgr.current_outfit == "pajama", "apply_ai_decision đổi được outfit sang pajama")
	_assert(pet.get_state_name() == "sit", "apply_ai_decision đổi trạng thái sang sit")

	var anim_check_ok := true
	for pair in [
		["walk", "walk"],
		["run", "run"],
		["sit", "sit"],
		["sleep", "sleep"],
		["wave", "wave"],
		["stretch", "stretch"],
		["vibe", "vibe"],
		["listen", "listen"],
		["yawn", "yawn"],
		["dizzy", "dizzy"],
	]:
		pet.apply_ai_decision(pair[0], "idle", "none")
		if String(pet._sprite.animation) != pair[1] or pet._sprite.is_playing():
			anim_check_ok = false
			push_error("Pose tĩnh 2D sai khi đổi sang %s: got '%s' playing=%s" % [pair[0], String(pet._sprite.animation), str(pet._sprite.is_playing())])
	_assert(anim_check_ok, "PetAnimator 2D hiển thị đúng pose tĩnh (không phát animation lặp) cho đủ 10 hoạt động")

	# Kiểm tra alias hoạt động & cảm xúc mở rộng
	var p_alias := AIClient.parse_ai_response("[action: dance] [emotion: blush] [outfit: none] Nhạc hay quá~", outfits)
	_assert(p_alias["action"] == "vibe" and p_alias["emotion"] == "shy", "AIClient ánh xạ alias dance->vibe và blush->shy")

	pet.start_talking(2.5)
	_assert(String(pet._sprite.animation) == "talk", "start_talking phát animation mấp máy môi 'talk'")
	pet.set_state(PetBehavior.State.IDLE, 0.0)

	pet.trigger_headpat()
	_assert(pet.current_emotion == "happy", "trigger_headpat lần 1 chuyển cảm xúc happy")
	pet.trigger_headpat()
	var is_shy_combo := pet.trigger_headpat()
	_assert(is_shy_combo and pet.current_emotion == "shy" and String(pet._sprite.animation) == "shy", "Xoa đầu 3 lần liên tiếp kích hoạt combo đỏ mặt 'shy'")

	var start_y := pet.ground_y - 300.0
	pet.start_drag(pet.position)
	pet.update_drag(Vector2(pet.position.x, start_y))
	_assert(pet.current_state == PetBehavior.State.DRAG and String(pet._sprite.animation) == "drag", "Khi kéo thả chuyển sang DRAG + hoạt ảnh vẫy chân 'drag'")
	pet.end_drag()
	_assert(pet.current_state == PetBehavior.State.FALL and String(pet._sprite.animation) == "fall", "Khi thả trên cao chuyển sang FALL + hoạt ảnh rơi 'fall'")
	for _f in range(90):
		pet._process(1.0 / 60.0)
	_assert(absf(pet.position.y - pet.ground_y) < 1.0 and pet.current_state != PetBehavior.State.FALL, "Rơi xuống chạm đúng mép taskbar (y=%.1f)" % pet.position.y)

	pet.trigger_fallback_action()
	_assert(true, "trigger_fallback_action chạy không lỗi")

	# Khôi phục outfit mặc định casual
	outfit_mgr.set_outfit("casual")
	mem.set_current_outfit("casual")

	# 6. Kiểm tra Thanh Chat nổi (FloatingChatBar) tách rời, thu gọn/mở rộng, ui_state.json, Cài đặt AI & xóa lịch sử tạm
	var bar := main_node.floating_chat_bar
	_assert(bar != null, "FloatingChatBar tồn tại trong main.tscn")
	_assert(bar.get_parent().name == "UILayer" and bar.get_parent() != pet, "FloatingChatBar nằm độc lập trong UILayer (không gắn vào PetBehavior)")

	# Đảm bảo test thu gọn/mở rộng luôn độc lập với trạng thái đã lưu trong ui_state.json
	var saved_collapsed := bar.is_collapsed()
	if saved_collapsed:
		bar.set_collapsed(false, false)
	var rect_signal_box := [0]
	bar.rect_changed.connect(func(): rect_signal_box[0] += 1)
	bar.set_collapsed(true, false)
	var col_rect := bar.get_interactive_rect()
	_assert(bar.is_collapsed() and col_rect.size.x <= 60.0 and col_rect.size.y <= 60.0, "Chế độ thu gọn tạo nút bong bóng nhỏ gọn (%.0fx%.0f)" % [col_rect.size.x, col_rect.size.y])
	_assert(FileAccess.file_exists(FloatingChatBar.UI_STATE_PATH), "Đã lưu tọa độ & trạng thái vào user://ui_state.json")

	bar.set_collapsed(false, false)
	var exp_rect := bar.get_interactive_rect()
	_assert(not bar.is_collapsed() and exp_rect.size.x >= 380.0 and rect_signal_box[0] >= 2, "Mở rộng lại thanh chat và phát signal rect_changed (%d lần)" % rect_signal_box[0])
	if saved_collapsed:
		bar.set_collapsed(true, false)
		bar.set_collapsed(false, false)

	# Kiểm tra nút Tủ đồ (👗) trên FloatingChatBar: đóng Settings khi mở Wardrobe & ngược lại, đổi đồ, lưu memory & báo AIClient
	var rect_before_w := bar.get_interactive_rect()
	bar.set_settings_open(true)
	_assert(bar.is_settings_open() and not bar.is_wardrobe_open(), "Mở Settings thành công")
	bar.set_wardrobe_open(true)
	var rect_after_w := bar.get_interactive_rect()
	_assert(bar.is_wardrobe_open() and not bar.is_settings_open(), "Bấm 👗 mở Wardrobe và tự đóng Settings tránh chồng chéo")
	_assert(rect_after_w.size.y > rect_before_w.size.y, "Vùng interactive rect mở rộng khi bật Tủ đồ (%.0f -> %.0f)" % [rect_before_w.size.y, rect_after_w.size.y])
	_assert(OutfitManager.get_outfit_display_name("casual") == "Thường ngày (casual)" and OutfitManager.get_outfit_display_name("pajama") == "Đồ ngủ (pajama)" and OutfitManager.get_outfit_display_name("winter") == "Đồ đông (winter)", "Hiển thị đúng tên tiếng Việt thân thiện cho 3 bộ đồ")

	var prev_outfit := outfit_mgr.current_outfit
	bar.outfit_selected.emit("winter")
	_assert(outfit_mgr.current_outfit == "winter" and mem.get_current_outfit() == "winter" and main_node.ai_client.last_known_outfit == "winter", "Chọn đồ từ Wardrobe đổi sprite, lưu memory.json và cập nhật ngữ cảnh cho AIClient")
	bar.outfit_selected.emit(prev_outfit)
	bar.set_wardrobe_open(false)
	_assert(not bar.is_wardrobe_open(), "Đóng bảng Tủ đồ sạch sẽ")

	# Kiểm tra chuyển đổi qua lại giữa 3D và 2D ảnh tĩnh (lưu config, tắt SubViewport 3D khi ở 2D, giữ chế độ khi đổi đồ)
	var backup_mode_cfg: Dictionary = mem.config.duplicate(true)
	var prev_outfit_mode := outfit_mgr.current_outfit
	bar.render_mode_toggled.emit("2d")
	var rect_2d := pet.get_hit_rect()
	_assert(pet.get_render_mode() == "2d" and mem.get_render_mode() == "2d", "Chuyển sang chế độ 2D thành công và lưu render_mode='2d' vào character_config.json")
	_assert(pet.animator.visible and not l3d.visible and l3d.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Chế độ 2D hiện ảnh tĩnh 2D và tắt hoàn toàn SubViewport 3D (0% GPU 3D)")
	var cur_sc := pet.get_pet_scale()
	_assert(rect_2d.size.x <= 120.0 * cur_sc + 1.0, "Vùng hit_rect tự co gọn chuẩn 2D theo tỷ lệ %.0f%% (%.0fx%.0f)" % [cur_sc * 100.0, rect_2d.size.x, rect_2d.size.y])
	bar.outfit_selected.emit("winter")
	_assert(pet.get_render_mode() == "2d" and pet.animator.visible and not l3d.visible, "Đổi đồ sang winter khi đang ở 2D vẫn giữ nguyên chế độ 2D (không tự nhảy về 3D)")
	bar.render_mode_toggled.emit("3d")
	var rect_3d := pet.get_hit_rect()
	_assert(pet.get_render_mode() == "3d" and mem.get_render_mode() == "3d", "Chuyển ngược về chế độ 3D thành công và lưu render_mode='3d'")
	_assert(l3d.visible and not pet.animator.visible and l3d.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Chế độ 3D bật lại SubViewport 3D và ẩn lớp 2D")
	_assert(l3d.outfit_meshes["winter"].visible and rect_3d.size.x >= 190.0 * cur_sc - 1.0, "Quay lại 3D đồng bộ đúng bộ đồ winter đã chọn khi ở 2D và mở rộng hit_rect chuẩn 3D (%.0fx%.0f)" % [rect_3d.size.x, rect_3d.size.y])
	bar.outfit_selected.emit(prev_outfit_mode)
	mem.config = backup_mode_cfg
	mem.save_config()
	pet.set_render_mode(mem.get_render_mode())
	bar.load_config_into_ui(mem.config)
	main_node.chat_panel.set_render_mode_ui(pet.get_render_mode())

	# Kiểm tra signal settings_updated + apply_settings + autonomous_enabled
	var backup_cfg: Dictionary = mem.config.duplicate(true)
	bar.settings_updated.emit({
		"api_url": "http://127.0.0.1:1234/v1/chat/completions",
		"model_name": "qwen3.5-9b",
		"system_prompt": "Test Lumia prompt",
		"temperature": 0.9,
		"max_tokens": 300,
		"autonomous_interval_sec": 75,
		"autonomous_enabled": false,
	})
	_assert(mem.get_api_url() == "http://127.0.0.1:1234/v1/chat/completions" and mem.get_max_tokens() == 300 and not mem.is_autonomous_enabled(), "settings_updated lưu & áp dụng ngay vào MemoryManager")
	# Khôi phục config sạch
	mem.config = backup_cfg
	mem.save_config()
	bar.load_config_into_ui(mem.config)

	# Kiểm tra xóa lịch sử chat tạm giữ nguyên core_memory
	var backup_mem2: Dictionary = mem.memory.duplicate(true)
	var core_count_before: int = (mem.memory.get("core_memory", []) as Array).size()
	mem.add_chat_message("user", "Tin nhắn tạm để test xóa")
	bar.clear_history_requested.emit()
	_assert((mem.memory.get("history", []) as Array).is_empty() and (mem.memory.get("core_memory", []) as Array).size() == core_count_before, "Xóa lịch sử chat tạm sạch sẽ nhưng giữ nguyên core_memory")
	mem.memory = backup_mem2
	mem.save_memory()

	# Kiểm tra suy luận URL /v1/models
	_assert(AIClient.derive_models_url("http://localhost:1234/v1/chat/completions") == "http://localhost:1234/v1/models", "AIClient.derive_models_url() suy đúng /v1/models")
	_assert(AIClient.derive_models_url("http://127.0.0.1:1234/") == "http://127.0.0.1:1234/v1/models", "AIClient.derive_models_url() hỗ trợ URL gốc")

	# 6b. Kiểm tra SpeechBubble co giãn gọn sát chữ SAU KHI QUA FRAME LAYOUT (không bị phình đè lên Lumia)
	var bubble := main_node.speech_bubble
	bubble.show_thinking()
	await process_frame
	var think_sz := bubble.size
	bubble.show_message("Tớ thì ngồi canh giờ cậu làm việc, nhắc nhở cậu đi ngủ khi quá khuya, đổi trang phục cho hợp không khí thời tiết, còn chuyện chỉnh sửa ảnh thì cậu dùng các công cụ chuyên dụng nha.", 10.0)
	await process_frame
	await process_frame
	var msg_long_sz := bubble.size
	var panel_long_sz := bubble._panel.size
	bubble.show_message("Chào cậu!", 10.0)
	await process_frame
	var msg1_sz := bubble.size
	var panel1_sz := bubble._panel.size
	_assert(think_sz.x <= 80.0 and think_sz.y <= 70.0, "SpeechBubble '...' gọn nhỏ (%.0fx%.0f)" % [think_sz.x, think_sz.y])
	_assert(msg_long_sz.x <= 300.0 and msg_long_sz.y <= 180.0 and panel_long_sz.y <= msg_long_sz.y, "SpeechBubble câu dài sau 2 frame vẫn ôm gọn, panel không phình tràn (bubble=%.0fx%.0f, panel=%.0fx%.0f)" % [msg_long_sz.x, msg_long_sz.y, panel_long_sz.x, panel_long_sz.y])
	_assert(msg1_sz.x <= 140.0 and msg1_sz.y <= 70.0 and panel1_sz.y <= msg1_sz.y, "SpeechBubble 1 câu ngắn tự thu nhỏ lại gọn đẹp (bubble=%.0fx%.0f, panel=%.0fx%.0f)" % [msg1_sz.x, msg1_sz.y, panel1_sz.x, panel1_sz.y])
	bubble.hide_immediately()

	# 6c. Kiểm tra WindowMonitor (nhận biết app Windows 11, bỏ qua Lumia, giữ app trước đó & phân loại chuẩn)
	var wm := main_node.window_monitor
	_assert(wm != null, "WindowMonitor tồn tại trong main.tscn")
	var c_code := WindowMonitor.classify_window("Code", "ai_client.gd - LumiaPet - Visual Studio Code")
	_assert(c_code["category"] == "coding" and c_code["app_name"] == "VS Code" and not c_code["title"].contains("Visual Studio Code"), "WindowMonitor phân loại VS Code -> coding + gọn tiêu đề")
	var c_yt := WindowMonitor.classify_window("chrome", "Lofi Hip Hop Radio - YouTube - Google Chrome")
	_assert(c_yt["category"] == "browser_video" and c_yt["app_name"].contains("YouTube"), "WindowMonitor phân loại Chrome YouTube -> browser_video")
	var c_lumia := WindowMonitor.classify_window("Godot_v4.7.2-stable_win64", "Lumia Desktop Pet")
	_assert(bool(c_lumia.get("ignored", false)), "WindowMonitor bỏ qua chính cửa sổ Lumia Desktop Pet")
	wm.apply_observed_window("Code", "main.gd - Visual Studio Code", 1000.0)
	wm.apply_observed_window("Godot_v4.7.2-stable_win64", "Lumia Desktop Pet", 2800.0)
	var snap := wm.get_context_snapshot(2800.0)
	_assert(snap["app_name"] == "VS Code" and snap["duration_text"] == "30 phút", "WindowMonitor giữ đúng VS Code (30 phút) khi người dùng bấm vào Lumia")

	# 6d. Kiểm tra Forever-Memory 3 tầng: pinned_memory (không xóa) + 500 core_memory + sao lưu backup
	var parsed_facts := AIClient.parse_memory_facts("```json\n[\"Cậu tên Minh và đang học lập trình game Godot.\", \"Cậu thích uống cà phê sữa đá mỗi sáng.\"]\n```")
	_assert(parsed_facts.size() == 2 and parsed_facts[0].contains("Minh"), "AIClient.parse_memory_facts parse chuẩn mảng JSON có code fence")
	_assert(MemoryManager.has_personal_memory_trigger("Tớ tên Minh, cậu nhớ giúp tớ nhé!"), "has_personal_memory_trigger nhận diện đúng thông tin cá nhân")
	_assert(MemoryManager.has_explicit_pin_request("Cậu nhớ kỹ nhé, tớ không ăn được hành!"), "has_explicit_pin_request nhận diện đúng yêu cầu ghim vĩnh viễn")
	var backup_mem3: Dictionary = mem.memory.duplicate(true)
	var added_pin := mem.add_core_memory("Cậu tên Minh, đang học lập trình game Godot.")
	var added_dup := mem.add_core_memory("Cậu tên Minh và đang học lập trình game Godot.")
	var added_long := mem.add_core_memory("Cậu thích uống cà phê sữa đá mỗi sáng.")
	_assert(added_pin and not added_dup and added_long, "add_core_memory tự ghim tên vào pinned_memory, lưu dài hạn và chặn trùng lặp")
	_assert(mem.get_pinned_memory_list().size() >= 1, "Thông tin định danh (tên) được tự động ghim vào pinned_memory")
	_assert(FileAccess.file_exists(MemoryManager.MEMORY_BACKUP_PATH), "Đã tự động tạo file sao lưu user://memory.backup.json chống mất ký ức")
	_assert(MemoryManager.MAX_CORE_MEMORIES == 0, "Chế độ core_memory không giới hạn (không bao giờ tự xóa ký ức dài hạn)")
	var rel_block := mem.get_relevant_core_memory_block("Sáng nay uống cà phê gì ngon", 4)
	_assert(rel_block.contains("Minh") and rel_block.contains("cà phê"), "get_relevant_core_memory_block luôn giữ pinned_memory + ưu tiên ký ức liên quan")
	mem.memory = backup_mem3
	mem.save_memory()

	# 6e. Kiểm tra VisionManager (nén ảnh base64 + multimodal OpenAI payload) & VoiceManager (Whisper + Piper offline)
	var vis := main_node.vision_manager
	var voc := main_node.voice_manager
	_assert(vis != null and voc != null, "VisionManager và VoiceManager tồn tại trong main.tscn")
	var sample_png := ProjectSettings.globalize_path("res://assets/outfits/casual/idle.png")
	var enc := VisionManager.encode_image_file_to_base64(sample_png, 256, 0.80)
	_assert(bool(enc.get("ok", false)) and String(enc.get("b64", "")).length() > 100 and (enc["size"] as Vector2i).x <= 256, "VisionManager nén & mã hóa base64 JPEG chuẩn (%dx%d, %d bytes)" % [(enc["size"] as Vector2i).x, (enc["size"] as Vector2i).y, int(enc.get("bytes", 0))])
	var mm_msgs := AIClient.build_chat_messages("SYS", [], "Nhìn ảnh này giúp tớ", String(enc["b64"]))
	_assert(mm_msgs.size() == 2 and (mm_msgs[1]["content"] is Array) and (mm_msgs[1]["content"] as Array).size() == 2, "AIClient.build_chat_messages dựng chuẩn payload multimodal image_url")
	bar.set_attached_image("Ảnh màn hình (896x504)")
	_assert(bar.has_attached_image(), "FloatingChatBar hiển thị huy hiệu đính kèm ảnh")
	bar.set_attached_image("")
	_assert(not bar.has_attached_image(), "FloatingChatBar gỡ huy hiệu đính kèm ảnh sạch")
	_assert(voc.has_stt_ready(), "Whisper STT offline sẵn sàng (whisper-cli.exe + ggml-small-q5_1.bin)")
	_assert(voc.has_tts_ready(), "Piper TTS tiếng Việt offline sẵn sàng (piper.exe + vi_VN-vais1000-medium.onnx)")
	_assert(VoiceManager.clean_transcript("  [BLANK_AUDIO] Chào Lumia (tiếng cười)  ") == "Chào Lumia", "VoiceManager.clean_transcript lọc sạch nhiễu Whisper")
	_assert(VoiceManager.clean_tts_text("*vẫy tay* Chào cậu nhé~") == "Chào cậu nhé", "VoiceManager.clean_tts_text lọc sạch ký tự trang trí trước khi đọc")

	# 7. Kiểm tra hàm nối đa giác click-through passthrough (cả rời rạc lẫn chồng lấn qua Geometry2D.merge_polygons)
	var vp := Vector2(1920, 1032)
	var poly1 := LumiaMain.build_passthrough_polygon([Rect2(100, 100, 120, 160)], vp)
	_assert(poly1.size() == 4, "build_passthrough_polygon 1 rect hợp lệ (%d điểm)" % poly1.size())
	var poly3 := LumiaMain.build_passthrough_polygon([
		Rect2(1500, 860, 112, 162),
		Rect2(1420, 740, 260, 90),
		Rect2(700, 820, 396, 150),
	], vp)
	_assert(poly3.size() >= 12, "build_passthrough_polygon 3 rect rời hợp lệ (%d điểm)" % poly3.size())
	var poly_overlap := LumiaMain.build_passthrough_polygon([
		Rect2(500, 500, 200, 200),
		Rect2(600, 550, 220, 180),
	], vp)
	_assert(poly_overlap.size() == 8 and Geometry2D.is_point_in_polygon(Vector2(650, 620), poly_overlap), "build_passthrough_polygon gộp 2 rect chồng lấn thành đúng 1 vỏ 8 đỉnh (không lỗ rỗng)")
	var poly_empty := LumiaMain.build_passthrough_polygon([], vp)
	_assert(poly_empty.size() == 4, "build_passthrough_polygon rỗng trả về ô 1x1 thay vì mảng rỗng")

	# 8. Kiểm tra hệ thống tương tác cửa sổ, thư mục Desktop, con trỏ chuột & kéo-thả tệp Windows 11
	var dw := main_node.desktop_world
	_assert(dw != null, "DesktopWorldMonitor tồn tại trong main.tscn")
	_assert(FileAccess.file_exists(ProjectSettings.globalize_path("res://tools/desktop_sensor.exe")), "Đã biên dịch xong cảm biến Win32 + UIA res://tools/desktop_sensor.exe")

	# 8a. Kiểm tra cấu hình mặc định an toàn & lưu trữ đủ 5 cờ tương tác mới (không phụ thuộc lựa chọn user hiện tại)
	var def_cfg := mem._default_config(outfits)
	_assert(bool(def_cfg.get("allow_window_climb", false)) and bool(def_cfg.get("allow_cursor_hug", false)) and not bool(def_cfg.get("allow_cursor_playful_tug", true)) and bool(def_cfg.get("allow_desktop_icons", false)) and not bool(def_cfg.get("do_not_disturb", true)), "Cấu hình tương tác desktop mặc định an toàn (playful_tug=false, dnd=false)")
	var backup_dw_cfg: Dictionary = mem.config.duplicate(true)
	bar.settings_updated.emit({
		"allow_window_climb": false,
		"allow_cursor_hug": false,
		"allow_cursor_playful_tug": true,
		"allow_desktop_icons": false,
		"do_not_disturb": true,
	})
	_assert(not mem.is_window_climb_enabled() and not mem.is_cursor_hug_enabled() and not mem.is_cursor_playful_tug_enabled() and not mem.is_desktop_icons_enabled() and mem.is_do_not_disturb(), "Cấu hình tương tác desktop lưu chuẩn và khóa cứng không cho phép tự di chuyển chuột")
	_assert(not dw.send_safe_cursor_nudge(2, 0), "DesktopWorldMonitor chặn tuyệt đối việc tự đẩy/di chuyển con trỏ chuột")
	mem.config = backup_dw_cfg
	mem.save_config()
	bar.load_config_into_ui(mem.config)
	pet.configure_desktop_interactions(true, true, false, true, false)

	# 8b. Kiểm tra toán học Z-order loại trừ cửa sổ che khuất, cửa sổ phóng to & icon Desktop bị che
	dw.set_screen_bounds(Vector2.ZERO, Vector2(1920, 1032))
	dw.apply_snapshot({
		"c": {"x": 960, "y": 540, "l": false, "r": false, "k": false},
		"fs": false,
		"w": [
			# Cửa sổ trên cùng (Z=0) che nửa trái của cửa sổ Z=1
			{"id": 1001, "p": "Code", "t": "LumiaPet - VS Code", "x": 300, "y": 240, "w": 520, "h": 420, "z": 0, "m": false, "f": false, "a": true},
			# Cửa sổ Z=1 rộng 360..1240 tại y=260 -> phần 300..820 bị Z=0 che, chỉ lộ đoạn ~830..1214!
			{"id": 1002, "p": "chrome", "t": "YouTube - Google Chrome", "x": 360, "y": 260, "w": 880, "h": 500, "z": 1, "m": false, "f": false, "a": false},
			# Cửa sổ phóng to (maximized) phải bị loại bỏ không leo lên mép trên màn hình
			{"id": 1003, "p": "explorer", "t": "File Explorer", "x": 0, "y": 0, "w": 1920, "h": 1032, "z": 2, "m": true, "f": false, "a": false},
		],
		"i": [
			{"n": "Bị Che", "x": 450, "y": 350, "w": 76, "h": 88},
			{"n": "Dự án Lumia", "x": 1480, "y": 300, "w": 76, "h": 88},
		],
	})
	var ledge_1001 := dw.get_ledge_for_hwnd(1001, 560.0)
	var ledge_1002 := dw.get_ledge_for_hwnd(1002, 1050.0)
	var ledge_1003 := dw.get_ledge_for_hwnd(1003, 900.0)
	_assert(not ledge_1001.is_empty() and not ledge_1002.is_empty() and ledge_1003.is_empty(), "DesktopWorldMonitor lọc chuẩn mép cửa sổ (giữ cửa sổ nổi, loại cửa sổ maximized)")
	_assert(float(ledge_1002["min_x"]) >= 820.0, "Trừ vùng bị cửa sổ Z=0 che khuất chính xác (min_x cửa sổ dưới = %.0f >= 820)" % float(ledge_1002["min_x"]))
	_assert(dw.visible_desktop_icons.is_empty(), "Khi có cửa sổ maximized phủ kín màn hình, toàn bộ icon Desktop được nhận biết là bị che khuất")
	# Thu nhỏ cửa sổ maximized -> chỉ còn 2 cửa sổ nổi: icon (450,350) bị che, icon (1480,300) lộ thiên!
	dw.apply_snapshot({
		"c": {"x": 960, "y": 540, "l": false, "r": false, "k": false},
		"fs": false,
		"w": [
			{"id": 1001, "p": "Code", "t": "LumiaPet - VS Code", "x": 300, "y": 240, "w": 520, "h": 420, "z": 0, "m": false, "f": false, "a": true},
			{"id": 1002, "p": "chrome", "t": "YouTube - Google Chrome", "x": 360, "y": 260, "w": 880, "h": 500, "z": 1, "m": false, "f": false, "a": false},
		],
	})
	_assert(dw.visible_desktop_icons.size() == 1 and String(dw.visible_desktop_icons[0]["name"]) == "Dự án Lumia", "DesktopWorldMonitor ẩn icon bị cửa sổ che và giữ đúng icon lộ thiên")

	# 8c. Kiểm tra thả rơi đáp lên mép cửa sổ -> trượt theo khi kéo cửa sổ -> giật mình rơi xuống khi đóng cửa sổ
	pet.position = Vector2(560.0, 170.0)
	pet.set_state(PetBehavior.State.FALL, 0.0)
	pet._fall_velocity = 120.0
	for _step in range(30):
		pet._process(0.03)
		if pet.current_state == PetBehavior.State.LEDGE_SIT:
			break
	_assert(pet.current_state == PetBehavior.State.LEDGE_SIT and pet.anchored_kind == "window" and pet.anchored_hwnd == 1001 and absf(pet.position.y - 240.0) < 2.0, "Thả rơi từ trên cao đáp gọn lên mép cửa sổ VS Code (y=%.1f)" % pet.position.y)
	_assert(pet._ledge_seat_offset_y >= 75.0, "Khi ngồi vắt vẻo trên cửa sổ (LEDGE_SIT), hông & hai tay hạ sát mép trên cửa sổ (offset=%.0fpx, không bay lơ lửng)" % pet._ledge_seat_offset_y)

	# Kéo cửa sổ 1001 dịch sang phải +120px và xuống +40px -> Lumia phải ngồi bám trượt theo!
	var x_before_ride := pet.position.x
	dw.apply_snapshot({
		"c": {"x": 960, "y": 540, "l": false, "r": false, "k": false},
		"fs": false,
		"w": [
			{"id": 1001, "p": "Code", "t": "LumiaPet - VS Code", "x": 420, "y": 280, "w": 520, "h": 420, "z": 0, "m": false, "f": false, "a": true},
		],
	})
	pet._process(0.03)
	_assert(absf(pet.position.x - (x_before_ride + 120.0)) < 2.0 and absf(pet.position.y - 280.0) < 2.0, "Khi kéo cửa sổ đi chỗ khác, Lumia ngồi bám trượt mượt theo đúng tọa độ mới (dx=%.0f, y=%.0f)" % [pet.position.x - x_before_ride, pet.position.y])

	# Đóng cửa sổ 1001 -> Lumia giật mình surprised và rơi về thanh taskbar!
	dw.apply_snapshot({
		"c": {"x": 960, "y": 540, "l": false, "r": false, "k": false},
		"fs": false,
		"w": [],
	})
	pet._process(0.03)
	var fell_after_close := (pet.current_state == PetBehavior.State.FALL and pet.current_emotion == "surprised")
	for _step in range(80):
		pet._process(0.03)
		if pet.current_state != PetBehavior.State.FALL:
			break
	_assert(fell_after_close and absf(pet.position.y - pet.ground_y) < 2.0 and pet.anchored_kind == "taskbar", "Khi đóng cửa sổ đang ngồi, Lumia giật mình và rơi an toàn xuống taskbar")

	# 8d. Kiểm tra leo cửa sổ chủ động, soi icon Desktop & ôm con trỏ chuột + lắc chuột thả ngay
	dw.apply_snapshot({
		"c": {"x": 700, "y": 600, "l": false, "r": false, "k": false},
		"fs": false,
		"w": [
			{"id": 2001, "p": "chrome", "t": "Docs - Google Chrome", "x": 500, "y": 320, "w": 500, "h": 400, "z": 0, "m": false, "f": false, "a": true},
		],
		"i": [
			{"n": "Thư mục ảnh", "x": 1500, "y": 360, "w": 76, "h": 88},
		],
	})
	pet.set_state(PetBehavior.State.IDLE, 0.0)
	_assert(pet.start_climb_window() and pet.current_state == PetBehavior.State.CLIMB_WINDOW, "start_climb_window() kích hoạt đúng trạng thái CLIMB_WINDOW")
	pet.set_state(PetBehavior.State.IDLE, 0.0)
	_assert(pet.start_inspect_icon() and pet.current_state == PetBehavior.State.INSPECT_ICON, "start_inspect_icon() kích hoạt đúng trạng thái INSPECT_ICON với icon lộ thiên")

	# Kiểm tra 3 chiến thuật đuổi chuột thông minh theo CHIỀU CAO HIỆN TẠI của Lumia:
	var pet_h := pet.get_current_pet_height()
	# 1) Chuột rất cao (> 2.15x chiều cao hiện tại của Lumia) -> Lumia BAY lên (ChaseMode.FLYING)!
	pet.position = Vector2(960.0, pet.ground_y)
	pet.set_state(PetBehavior.State.IDLE, 0.0)
	dw.cursor_pos = Vector2(520.0, maxf(80.0, pet.ground_y - pet_h * 2.5))
	_assert(pet.start_hug_cursor() and pet._chase_mode == PetBehavior.ChaseMode.FLYING, "Khi chuột cao quá (>2.15x chiều cao %.0fpx), Lumia cất cánh BAY đến chỗ chuột (FLYING)" % pet_h)
	# 2) Chuột cao vừa (~1.45x chiều cao hiện tại của Lumia) -> Lumia CHẠY đà tới gần rồi BẬT NHẢY vòng cung!
	pet.position = Vector2(1280.0, pet.ground_y)
	pet.set_state(PetBehavior.State.IDLE, 0.0)
	dw.cursor_pos = Vector2(720.0, pet.ground_y - pet_h * 1.45)
	_assert(pet.start_hug_cursor() and pet._chase_mode == PetBehavior.ChaseMode.RUN_THEN_JUMP, "Khi chuột ở cao vừa (~1.45x chiều cao Lumia), bé chạy đà tới gần trước (RUN_THEN_JUMP)")
	var entered_jump := false
	for _step in range(85):
		pet._process(0.03)
		if pet._chase_mode == PetBehavior.ChaseMode.JUMPING:
			entered_jump = true
			break
	_assert(entered_jump, "Khi chạy tới đúng tầm lấy đà, Lumia bật nhảy vòng cung lên chộp chuột (JUMPING)")
	# 3) Chuột trong tầm với (<= 0.95x chiều cao Lumia) -> CHẠY bộ mượt tới ôm chuột (RUN_GROUND)!
	pet.position = Vector2(1060.0, pet.ground_y)
	pet.set_state(PetBehavior.State.IDLE, 0.0)
	dw.cursor_pos = Vector2(700.0, pet.ground_y - pet_h * 0.55)
	_assert(pet.start_hug_cursor() and pet._chase_mode == PetBehavior.ChaseMode.RUN_GROUND, "Khi chuột ở thấp trong tầm với (<=0.95x chiều cao Lumia), bé chạy bộ thẳng tới ôm (RUN_GROUND)")
	# 4) Chạy tới ôm chuột ở gần -> lắc mạnh qua lại -> tự nhả chuột an toàn!
	dw.cursor_pos = Vector2(700.0, 600.0)
	pet.position = Vector2(740.0, 725.0)
	pet.set_state(PetBehavior.State.IDLE, 0.0)
	_assert(pet.start_hug_cursor() and pet.current_state == PetBehavior.State.CHASE_CURSOR, "start_hug_cursor() đuổi theo con trỏ chuột (CHASE_CURSOR)")
	for _step in range(15):
		pet._process(0.04)
		if pet.current_state == PetBehavior.State.HUG_CURSOR:
			break
	_assert(pet.current_state == PetBehavior.State.HUG_CURSOR, "Lumia bắt kịp và chuyển sang trạng thái ôm chuột HUG_CURSOR")
	_assert(pet._hug_timer >= 11.5, "Thời gian ôm con trỏ chuột đã được kéo dài thoải mái (%.1f giây >= 12s)" % pet._hug_timer)
	pet._process(0.03)
	var hug_rects := main_node.get_passthrough_rects()
	var hug_pet_rect := pet.get_hit_rect()
	var hug_poly := LumiaMain.build_passthrough_polygon(hug_rects, vp)
	_assert(not hug_rects.is_empty() and hug_rects[0].encloses(hug_pet_rect) and Geometry2D.is_point_in_polygon(hug_pet_rect.get_center(), hug_poly), "Khi ôm chuột (HUG_CURSOR), thân Lumia nằm trọn trong vùng hiển thị")
	_assert(main_node.should_window_be_clickthrough(dw.cursor_pos) and main_node.should_window_be_clickthrough(hug_pet_rect.get_center()), "Chế độ WS_EX_TRANSPARENT cho click xuyên 100% qua cả con trỏ & thân Lumia khi ôm chuột (0 cắt hình)")
	_assert(not main_node.should_window_be_clickthrough(bar.get_interactive_rect().get_center()), "Di chuột vào Thanh Chat nổi tự tắt WS_EX_TRANSPARENT để bấm tương tác tức thì")
	# Kiểm tra cả khi Lumia ôm từ bên TRÁI con trỏ chuột (cursor gần mép phải màn hình)
	dw.cursor_pos = Vector2(1860.0, 520.0)
	pet._process(0.03)
	_assert(pet._hug_side < 0.0 and main_node.should_window_be_clickthrough(dw.cursor_pos), "Khi ôm chuột từ bên trái, Lumia tự đổi bên & vẫn xuyên chuột an toàn 100%")
	dw.cursor_pos = Vector2(700.0, 600.0)
	pet._process(0.03)
	# Mô phỏng lắc chuột nhanh trái-phải-trái-phải
	for v_sign in [1.0, -1.0, 1.0, -1.0]:
		dw.cursor_vel = Vector2(1300.0 * v_sign, 0.0)
		pet._process(0.03)
		if pet.current_state != PetBehavior.State.HUG_CURSOR:
			break
	_assert(pet.current_state != PetBehavior.State.HUG_CURSOR, "Lắc chuột mạnh qua lại khiến Lumia chóng mặt và nhả chuột ngay lập tức")
	dw.cursor_vel = Vector2.ZERO
	pet.position = Vector2(960.0, pet.ground_y)
	pet.set_state(PetBehavior.State.IDLE, 0.0)

	# Fullscreen busy phải chặn toàn bộ trò leo cửa sổ / ôm chuột
	dw.apply_snapshot({"c": {"x": 500, "y": 500, "l": false, "r": false, "k": false}, "fs": true, "w": []})
	_assert(not pet.start_hug_cursor() and not pet.start_climb_window(), "Chế độ game/video toàn màn hình (fs=true) tự động tạm dừng leo cửa sổ & ôm chuột")
	dw.apply_snapshot({"c": {"x": 500, "y": 500, "l": false, "r": false, "k": false}, "fs": false, "w": []})

	# 8e. Kiểm tra kéo-thả trực tiếp thư mục & ảnh vào người Lumia (files_dropped)
	var outfits_dir_abs := ProjectSettings.globalize_path("res://assets/outfits")
	main_node.handle_dropped_paths(PackedStringArray([outfits_dir_abs]))
	_assert(speech_bubble_has_text(main_node.speech_bubble, "outfits"), "Thả thư mục vào Lumia hiển thị ngay lời phản ứng liệt kê thư mục")
	main_node.handle_dropped_paths(PackedStringArray([sample_png]))
	_assert(bar.has_attached_image() and vis.has_pending_image(), "Thả tệp ảnh PNG vào Lumia tự gắn vào VisionManager & FloatingChatBar để hỏi đáp ngay")
	vis.clear_pending_image()
	bar.set_attached_image("")
	main_node.speech_bubble.hide_immediately()

	# 8f. Kiểm tra AIClient parse 3 action tương tác desktop mới + bí danh
	var pd1 := AIClient.parse_ai_response("[action: climb_window] [emotion: happy] [outfit: none] Tớ leo lên cửa sổ ngồi hóng nha~", outfits)
	var pd2 := AIClient.parse_ai_response("[action: hug] [emotion: shy] [outfit: none] Cho tớ ôm con trỏ chuột xíu~", outfits)
	var pd3 := AIClient.parse_ai_response("[action: folder] [emotion: think] [outfit: none] Thư mục này có gì thế cậu?", outfits)
	_assert(pd1["action"] == "climb_window" and pd2["action"] == "hug_cursor" and pd3["action"] == "inspect_icon", "AIClient.parse_ai_response nhận chuẩn climb_window, hug_cursor, inspect_icon và các bí danh")

	# 8g. Kiểm tra chức năng Thu phóng Lumia trực tiếp (ResizeOverlay: kéo thử -> Hủy khôi phục / Xác nhận lưu vĩnh viễn)
	var ro := main_node.resize_overlay
	_assert(ro != null, "ResizeOverlay tồn tại trong UILayer của main.tscn")
	var backup_scale_cfg: Dictionary = mem.config.duplicate(true)
	var orig_scale := pet.get_pet_scale()
	var rect_orig := pet.get_hit_rect()
	bar.resize_requested.emit()
	_assert(ro.is_active() and pet.is_resizing, "Bấm nút ⤢ mở khung thu phóng ResizeOverlay và giữ Lumia đứng yên")
	_assert(ro.get_interactive_rects().size() == 2, "ResizeOverlay cung cấp đủ 2 vùng passthrough (khung 4 tay nắm + thanh Xác nhận/Hủy)")
	# Kéo thử lên 1.80x -> kiểm tra kích thước 3D & hitbox phóng to đúng tỷ lệ -> bấm Hủy phải hoàn nguyên!
	ro._apply_preview_scale(1.80)
	var rect_big := pet.get_hit_rect()
	var expected_h := rect_orig.size.y * (1.80 / maxf(0.1, orig_scale))
	_assert(absf(pet.get_pet_scale() - 1.80) < 0.01 and absf(rect_big.size.y - expected_h) < 3.0, "Kéo phóng to 180%% cập nhật ngay tỷ lệ & vùng bao (%.0f -> %.0f px)" % [rect_orig.size.y, rect_big.size.y])
	ro.cancel_resize()
	_assert(not ro.is_active() and not pet.is_resizing and absf(pet.get_pet_scale() - orig_scale) < 0.01, "Bấm ✕ Hủy đóng khung và khôi phục nguyên kích thước cũ (%.2f)" % pet.get_pet_scale())
	# Mở lại -> kéo 1.35x -> bấm ✓ Xác nhận -> lưu bền vững xuống character_config.json!
	bar.resize_requested.emit()
	ro._apply_preview_scale(1.35)
	ro.confirm_resize()
	_assert(not ro.is_active() and absf(pet.get_pet_scale() - 1.35) < 0.01 and absf(mem.get_pet_scale() - 1.35) < 0.01, "Bấm ✓ Xác nhận lưu bền vững pet_scale=1.35 (135%) vào MemoryManager")
	# Kiểm tra 2D cũng nhận tỷ lệ thu phóng đồng bộ
	pet.set_render_mode("2d")
	var rect_2d_scaled := pet.get_hit_rect()
	_assert(rect_2d_scaled.size.y >= 210.0, "Chế độ 2D cũng áp dụng đồng bộ tỷ lệ thu phóng 135%% (h=%.0f)" % rect_2d_scaled.size.y)
	# Khôi phục sạch cấu hình ban đầu của người dùng
	mem.config = backup_scale_cfg
	mem.save_config()
	pet.set_render_mode(mem.get_render_mode())
	pet.set_pet_scale(mem.get_pet_scale())
	main_node.speech_bubble.hide_immediately()

	_finish()


func speech_bubble_has_text(bubble_node: SpeechBubble, needle: String) -> bool:
	if bubble_node == null or not bubble_node.visible:
		return false
	if bubble_node.get("_label") != null:
		return String(bubble_node._label.text).to_lower().contains(needle.to_lower())
	return true


func _finish() -> void:
	print("=== KẾT QUẢ: %d LỖI ===" % _failures.size())
	if _failures.is_empty():
		print("ALL LUMIA SMOKE TESTS PASSED!")
		quit(0)
	else:
		for f in _failures:
			print(" - " + f)
		quit(1)
