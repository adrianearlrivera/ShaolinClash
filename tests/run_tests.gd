extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	call_deferred("_run_all_tests")


func _assert_true(condition: bool, message: String) -> bool:
	if not condition:
		printerr("    ASSERT FAILED: %s" % message)
		return false
	return true


func _record(test_name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("[PASS] %s%s" % [test_name, (" — " + detail) if not detail.is_empty() else ""])
	else:
		_failed += 1
		printerr("[FAIL] %s%s" % [test_name, (" — " + detail) if not detail.is_empty() else ""])


func _count_nodes_of_type(root: Node, target_class: String) -> int:
	var count: int = 0
	if root.is_class(target_class):
		count += 1
	for child in root.get_children():
		count += _count_nodes_of_type(child, target_class)
	return count


func _find_first_node_of_type(root: Node, target_class: String) -> Node:
	if root.is_class(target_class):
		return root
	for child in root.get_children():
		var found := _find_first_node_of_type(child, target_class)
		if found != null:
			return found
	return null


func _await_physics_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _await_process_frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _run_all_tests() -> void:
	print("=== Shaolin Clash Headless Test Suite ===")

	var main_packed := load("res://scenes/Main.tscn") as PackedScene
	if main_packed == null:
		_record("Test 1 — Scene Instantiation & Wiring", false, "Failed to load res://scenes/Main.tscn")
		_finish()
		return

	var main := main_packed.instantiate()
	root.add_child(main)
	await _await_process_frames(2)
	await _await_physics_frames(2)

	# --- Test 1: Scene Instantiation & Wiring ---
	var arena := main.get_node_or_null("TempleArena")
	var p1 := main.get_node_or_null("Player1") as ShaolinFighter
	var p2 := main.get_node_or_null("Player2") as ShaolinFighter
	var cam := main.get_node_or_null("FightCamera")
	var ai := main.get_node_or_null("FighterAI")
	var audio := main.get_node_or_null("FightAudio")
	var hud := main.get_node_or_null("FightHUD")

	var t1_ok := true
	t1_ok = _assert_true(is_instance_valid(arena), "TempleArena missing or invalid") and t1_ok
	t1_ok = _assert_true(is_instance_valid(p1), "Player1 missing or invalid") and t1_ok
	t1_ok = _assert_true(is_instance_valid(p2), "Player2 missing or invalid") and t1_ok
	t1_ok = _assert_true(is_instance_valid(cam), "FightCamera missing or invalid") and t1_ok
	t1_ok = _assert_true(is_instance_valid(ai), "FighterAI missing or invalid") and t1_ok
	t1_ok = _assert_true(is_instance_valid(audio), "FightAudio missing or invalid") and t1_ok
	t1_ok = _assert_true(is_instance_valid(hud), "FightHUD missing or invalid") and t1_ok
	_record("Test 1 — Scene Instantiation & Wiring", t1_ok, "All 7 core Main.tscn nodes present")

	if not t1_ok:
		main.queue_free()
		_finish()
		return

	# --- Test 2: Low-Poly Arena & Physics Floor ---
	var floor_body := _find_first_node_of_type(arena, "StaticBody3D")
	var mesh_count := _count_nodes_of_type(arena, "MeshInstance3D")
	var t2_ok := true
	t2_ok = _assert_true(floor_body != null, "TempleArena missing StaticBody3D floor") and t2_ok
	t2_ok = _assert_true(mesh_count >= 20, "Expected >= 20 MeshInstance3D nodes in TempleArena, got %d" % mesh_count) and t2_ok
	_record("Test 2 — Low-Poly Arena & Physics Floor", t2_ok, "StaticBody3D floor ok, %d MeshInstance3D nodes" % mesh_count)

	# Pause FighterAI during deterministic input tests (re-enabled in Test 7)
	ai.set_physics_process(false)

	# --- Test 3: Combat Hit, Chi Gain & Combo ---
	p1.reset_for_round(Vector3(-0.65, 0.0, 0.0), 1)
	p2.reset_for_round(Vector3(0.65, 0.0, 0.0), -1)
	p1.is_ai = true
	p2.is_ai = true
	p1.can_act = true
	p2.can_act = false
	await _await_physics_frames(2)

	var p1_chi_before := p1.chi
	var p2_hp_before := p2.health
	var hit_signal_state := {"fired": false, "attacker_id": -1, "defender_id": -1, "blocked": true, "combo": 0}
	var on_hit := func(attacker_id: int, defender_id: int, _damage: float, blocked: bool, _heavy: bool, _hit_pos: Vector3, combo: int) -> void:
		hit_signal_state["fired"] = true
		hit_signal_state["attacker_id"] = attacker_id
		hit_signal_state["defender_id"] = defender_id
		hit_signal_state["blocked"] = blocked
		hit_signal_state["combo"] = combo

	p2.hit_landed.connect(on_hit)
	p1.set_ai_input(0.0, false, false, true, false, false)
	for _i in range(20):
		await physics_frame
		if hit_signal_state["fired"]:
			break
	p2.hit_landed.disconnect(on_hit)

	var t3_ok := true
	t3_ok = _assert_true(hit_signal_state["fired"], "hit_landed signal did not fire on clean melee hit") and t3_ok
	t3_ok = _assert_true(not hit_signal_state["blocked"], "Clean hit should not be marked blocked") and t3_ok
	t3_ok = _assert_true(p2.health < p2_hp_before, "P2 health did not decrease (before=%.2f, after=%.2f)" % [p2_hp_before, p2.health]) and t3_ok
	t3_ok = _assert_true(p1.chi > p1_chi_before, "P1 chi did not increase (before=%.2f, after=%.2f)" % [p1_chi_before, p1.chi]) and t3_ok
	t3_ok = _assert_true(p1.combo_count >= 1 and hit_signal_state["combo"] >= 1, "Combo did not increment on clean hit") and t3_ok
	_record(
		"Test 3 — Combat Hit, Chi Gain & Combo",
		t3_ok,
		"P2 HP %.1f -> %.1f, P1 Chi %.1f -> %.1f, Combo=%d" % [p2_hp_before, p2.health, p1_chi_before, p1.chi, p1.combo_count]
	)

	# --- Test 4: Block Damage Reduction ---
	p1.reset_for_round(Vector3(-1.4, 0.0, 0.0), 1)
	p2.reset_for_round(Vector3(1.4, 0.0, 0.0), -1)
	p1.is_ai = true
	p2.is_ai = true
	p1.can_act = false
	p2.can_act = true
	p2.set_ai_input(0.0, false, true, false, false, false)
	await _await_physics_frames(3)

	var raw_damage := 20.0
	var block_hp_before := p2.health
	var block_signal_state := {"blocked": false, "damage": -1.0}
	var on_block_hit := func(_attacker_id: int, _defender_id: int, damage: float, blocked: bool, _heavy: bool, _hit_pos: Vector3, _combo: int) -> void:
		block_signal_state["blocked"] = blocked
		block_signal_state["damage"] = damage

	p2.hit_landed.connect(on_block_hit)
	p2.apply_hit(raw_damage, Vector3(3.0, 0.0, 0.0), 0.30, false, p1, p2.global_position + Vector3(0.0, 1.0, 0.0))
	p2.hit_landed.disconnect(on_block_hit)

	var actual_dmg := block_hp_before - p2.health
	var expected_dmg := raw_damage * 0.25
	var t4_ok := true
	t4_ok = _assert_true(p2.is_blocking(), "P2 should be in blocking state") and t4_ok
	t4_ok = _assert_true(block_signal_state["blocked"], "hit_landed should report blocked=true") and t4_ok
	t4_ok = _assert_true(absf(actual_dmg - expected_dmg) < 0.05, "Expected blocked damage ~%.2f, got %.2f" % [expected_dmg, actual_dmg]) and t4_ok
	_record(
		"Test 4 — Block Damage Reduction",
		t4_ok,
		"Raw=%.1f, Blocked=%.1f (%.0f%% reduction)" % [raw_damage, actual_dmg, (1.0 - actual_dmg / raw_damage) * 100.0]
	)

	# --- Test 5: Chi Wave Special Projectile ---
	p1.reset_for_round(Vector3(-4.0, 0.0, 0.0), 1)
	p2.reset_for_round(Vector3(4.0, 0.0, 0.0), -1)
	p1.is_ai = true
	p2.is_ai = true
	p1.can_act = true
	p2.can_act = false
	p1.chi = 60.0
	await _await_physics_frames(2)

	var chi_before_special := p1.chi
	p1.set_ai_input(0.0, false, false, false, false, true)
	var projectile_found: Node = null
	for _i in range(25):
		await physics_frame
		for child in main.get_children():
			if child is ChiProjectile:
				projectile_found = child
				break
		if projectile_found != null:
			break

	var chi_spent := chi_before_special - p1.chi
	var t5_ok := true
	t5_ok = _assert_true(absf(chi_spent - 40.0) < 0.05, "Expected chi drop of 40.0, got %.2f" % chi_spent) and t5_ok
	t5_ok = _assert_true(projectile_found != null, "Expected a ChiProjectile node to spawn in scene tree") and t5_ok
	_record(
		"Test 5 — Chi Wave Special Projectile",
		t5_ok,
		"Chi %.1f -> %.1f (-%.1f), ChiProjectile spawned=%s" % [chi_before_special, p1.chi, chi_spent, str(projectile_found != null)]
	)

	# Clean up spawned projectile before next tests
	for child in main.get_children():
		if child is ChiProjectile and is_instance_valid(child):
			child.queue_free()

	# --- Test 6: K.O. & Round Reset ---
	p1.reset_for_round(Vector3(-2.6, 0.0, 0.0), 1)
	p2.reset_for_round(Vector3(2.6, 0.0, 0.0), -1)
	var ko_state := {"fired": false, "loser_id": -1}
	var on_ko := func(loser_id: int) -> void:
		ko_state["fired"] = true
		ko_state["loser_id"] = loser_id

	p2.ko_occurred.connect(on_ko)
	p2.apply_hit(150.0, Vector3(5.0, 2.5, 0.0), 0.5, true, p1, p2.global_position + Vector3(0.0, 1.0, 0.0))
	p2.ko_occurred.disconnect(on_ko)

	var t6_ok := true
	t6_ok = _assert_true(p2.is_ko(), "P2 should be K.O. after lethal hit") and t6_ok
	t6_ok = _assert_true(ko_state["fired"] and ko_state["loser_id"] == 2, "ko_occurred should fire with loser_id=2") and t6_ok

	p2.reset_for_round(Vector3(2.6, 0.0, 0.0), -1)
	t6_ok = _assert_true(is_equal_approx(p2.health, 100.0), "P2 health should reset to 100.0, got %.2f" % p2.health) and t6_ok
	t6_ok = _assert_true(not p2.is_ko(), "P2 is_ko() should be false after reset_for_round") and t6_ok
	_record("Test 6 — K.O. & Round Reset", t6_ok, "KO fired (loser=2), reset restored HP=%.1f" % p2.health)

	# --- Test 7: AI Controller Stability ---
	ai.set_physics_process(true)
	p1.reset_for_round(Vector3(-2.6, 0.0, 0.0), 1)
	p2.reset_for_round(Vector3(2.6, 0.0, 0.0), -1)
	p1.is_ai = false
	p2.is_ai = true
	p1.can_act = false
	p2.can_act = true
	await _await_physics_frames(15)

	var p2_pos := p2.global_position
	var t7_ok := true
	t7_ok = _assert_true(p2_pos.x >= -7.5 and p2_pos.x <= 7.5, "P2 x=%.3f out of arena bounds [-7.5, 7.5]" % p2_pos.x) and t7_ok
	t7_ok = _assert_true(p2_pos.z >= -2.8 and p2_pos.z <= 3.4, "P2 z=%.3f out of 3D arena bounds [-2.8, 3.4]" % p2_pos.z) and t7_ok
	_record("Test 7 — AI Controller Stability", t7_ok, "15 physics frames ok, P2 pos=(%.2f, %.2f, %.2f)" % [p2_pos.x, p2_pos.y, p2_pos.z])

	# --- Test 8: Weapon Loadout Switching ---
	var weapon_ids := ["staff", "saber", "guandao", "fists"]
	var t8_ok := true
	var t8_has_api := p1.has_method("set_weapon")
	t8_ok = _assert_true(t8_has_api, "Player1 missing set_weapon() method") and t8_ok
	if t8_has_api:
		for wid in weapon_ids:
			p1.call("set_weapon", wid)
			await _await_process_frames(1)
			var active_id: Variant = p1.get("weapon_id")
			t8_ok = _assert_true(str(active_id) == wid, "Expected P1 weapon_id='%s', got '%s'" % [wid, str(active_id)]) and t8_ok
	_record("Test 8 — Weapon Loadout Switching", t8_ok, "Switched staff -> saber -> guandao -> fists cleanly")

	# --- Test 9: 3D Z-Axis Movement & 3rd-Person Camera Toggle ---
	var t9_ok := true
	p1.reset_for_round(Vector3(-2.6, 0.0, 0.0), 1)
	p1.is_ai = true
	p1.can_act = true
	var z_before := p1.global_position.z
	if p1.has_method("set_ai_move_z"):
		p1.call("set_ai_move_z", 1.0)
	elif p1.has_method("set_ai_input"):
		p1.set_ai_input(0.0, false, false, false, false, false)
		p1.velocity.z = 4.0
	await _await_physics_frames(10)
	var z_after := p1.global_position.z
	t9_ok = _assert_true(z_after >= -2.8 and z_after <= 3.4, "P1 z=%.3f out of arena bounds [-2.8, 3.4]" % z_after) and t9_ok
	t9_ok = _assert_true(absf(z_after - z_before) > 0.01, "Expected P1 Z position to change during strafe (before=%.3f, after=%.3f)" % [z_before, z_after]) and t9_ok

	var cam_has_toggle := cam.has_method("toggle_camera_mode")
	t9_ok = _assert_true(cam_has_toggle, "FightCamera missing toggle_camera_mode()") and t9_ok
	if cam_has_toggle:
		var mode_a: Variant = cam.get("cam_mode")
		var label_b: Variant = cam.call("toggle_camera_mode")
		var mode_b: Variant = cam.get("cam_mode")
		t9_ok = _assert_true(mode_a != mode_b and str(label_b).length() > 0, "FightCamera.toggle_camera_mode() did not change cam_mode (%s -> %s)" % [str(mode_a), str(mode_b)]) and t9_ok
		cam.call("toggle_camera_mode")
	_record("Test 9 — 3D Z-Axis Movement & Camera Toggle", t9_ok, "P1 z: %.2f -> %.2f, camera mode toggled ok" % [z_before, z_after])

	# --- Test 10: PS1 Retro Shader Overlay ---
	var ps1 := main.get_node_or_null("PS1Overlay")
	var t10_ok := true
	t10_ok = _assert_true(is_instance_valid(ps1), "PS1Overlay node missing from Main") and t10_ok
	if is_instance_valid(ps1):
		var rect := _find_first_node_of_type(ps1, "ColorRect") as ColorRect
		t10_ok = _assert_true(rect != null, "PS1Overlay missing ColorRect") and t10_ok
		var mat := rect.material as ShaderMaterial if rect != null else null
		t10_ok = _assert_true(mat != null and mat.shader != null, "PS1Overlay missing valid ShaderMaterial") and t10_ok
		if mat != null and mat.shader != null:
			t10_ok = _assert_true(mat.shader.resource_path == "res://shaders/ps1_retro.gdshader", "Expected ps1_retro.gdshader, got '%s'" % mat.shader.resource_path) and t10_ok
		var has_toggle := ps1.has_method("toggle_ps1")
		t10_ok = _assert_true(has_toggle, "PS1Overlay missing toggle_ps1()") and t10_ok
		if has_toggle:
			var before_enabled: Variant = mat.get_shader_parameter("enabled") if mat != null else true
			var after_enabled: Variant = ps1.call("toggle_ps1")
			t10_ok = _assert_true(bool(after_enabled) != bool(before_enabled), "PS1Overlay.toggle_ps1() did not flip shader enabled state") and t10_ok
			ps1.call("toggle_ps1")
	_record("Test 10 — PS1 Retro Shader Overlay", t10_ok, "PS1Overlay shader & toggle verified")

	# --- Test 11: Expanded Martial Arts States (Intro, Victory, Low Sweep, Dragon Uppercut) ---
	ai.set_physics_process(false)
	var t11_ok := true
	p1.reset_for_round(Vector3(-0.75, 0.0, 0.0), 1)
	p2.reset_for_round(Vector3(0.75, 0.0, 0.0), -1)
	p1.is_ai = true
	p2.is_ai = true
	p1.can_act = false
	p2.can_act = false

	t11_ok = _assert_true(p1.has_method("play_intro"), "Player1 missing play_intro()") and t11_ok
	if p1.has_method("play_intro"):
		p1.play_intro()
		await _await_physics_frames(2)
		t11_ok = _assert_true(int(p1.get("_state")) == ShaolinFighter.State.INTRO, "Expected P1 state INTRO, got %s" % str(p1.get("_state"))) and t11_ok

	t11_ok = _assert_true(p1.has_method("play_victory"), "Player1 missing play_victory()") and t11_ok
	if p1.has_method("play_victory"):
		p1.play_victory()
		await _await_physics_frames(2)
		t11_ok = _assert_true(int(p1.get("_state")) == ShaolinFighter.State.VICTORY, "Expected P1 state VICTORY, got %s" % str(p1.get("_state"))) and t11_ok

	# Trigger LOW_SWEEP (Block + Light)
	p1.reset_for_round(Vector3(-0.75, 0.0, 0.0), 1)
	p2.reset_for_round(Vector3(0.75, 0.0, 0.0), -1)
	p1.is_ai = true
	p2.is_ai = true
	p1.can_act = true
	p2.can_act = false
	p1.set_ai_input(0.0, false, true, true, false, false)
	var sweep_attacked := false
	var sweep_state_hit := false
	for _i in range(10):
		await physics_frame
		if p1.is_attacking():
			sweep_attacked = true
			if int(p1.get("_state")) == ShaolinFighter.State.LOW_SWEEP:
				sweep_state_hit = true
			break
	t11_ok = _assert_true(sweep_attacked, "P1 is_attacking() did not activate for LOW_SWEEP") and t11_ok
	t11_ok = _assert_true(sweep_state_hit, "Expected P1 state LOW_SWEEP on Block+Light, got %s" % str(p1.get("_state"))) and t11_ok

	# Trigger UPPERCUT (Block + Heavy)
	p1.reset_for_round(Vector3(-0.75, 0.0, 0.0), 1)
	p2.reset_for_round(Vector3(0.75, 0.0, 0.0), -1)
	p1.is_ai = true
	p2.is_ai = true
	p1.can_act = true
	p2.can_act = false
	p1.set_ai_input(0.0, false, true, false, true, false)
	var uppercut_attacked := false
	var uppercut_state_hit := false
	for _i in range(10):
		await physics_frame
		if p1.is_attacking():
			uppercut_attacked = true
			if int(p1.get("_state")) == ShaolinFighter.State.UPPERCUT:
				uppercut_state_hit = true
			break
	t11_ok = _assert_true(uppercut_attacked, "P1 is_attacking() did not activate for UPPERCUT") and t11_ok
	t11_ok = _assert_true(uppercut_state_hit, "Expected P1 state UPPERCUT on Block+Heavy, got %s" % str(p1.get("_state"))) and t11_ok
	_record(
		"Test 11 — Expanded Martial Arts States",
		t11_ok,
		"Intro, Victory, Low Sweep (%s), Dragon Uppercut (%s)" % [str(sweep_attacked), str(uppercut_attacked)]
	)

	# --- Test 12: PS5 Controller / Keyboard HUD Menu Navigation ---
	var t12_ok := true
	hud.show_title_screen()
	await _await_process_frames(1)
	var idx_start: int = hud.get_focused_menu_index()
	t12_ok = _assert_true(idx_start == 0, "Expected initial focused menu index 0, got %d" % idx_start) and t12_ok
	hud.navigate_menu(1, 0)
	var idx_right: int = hud.get_focused_menu_index()
	t12_ok = _assert_true(idx_right == 1, "Expected focused menu index 1 after navigate_menu(1, 0), got %d" % idx_right) and t12_ok
	hud.navigate_menu(0, 1)
	var idx_down: int = hud.get_focused_menu_index()
	t12_ok = _assert_true(idx_down >= 2, "Expected focused menu index >= 2 after navigate_menu(0, 1), got %d" % idx_down) and t12_ok
	_record(
		"Test 12 — PS5 Controller / Keyboard HUD Menu Navigation",
		t12_ok,
		"Focus indices: start=%d -> right=%d -> down=%d" % [idx_start, idx_right, idx_down]
	)

	# --- Test 13: Blender GLB Model Loading ---
	var glb_paths := [
		"res://assets/models/shaolin_monk.glb",
		"res://assets/models/weapon_bo_staff.glb",
		"res://assets/models/weapon_dao_saber.glb",
		"res://assets/models/weapon_guandao.glb",
		"res://assets/models/prop_guardian_lion.glb",
		"res://assets/models/prop_incense_brazier.glb",
		"res://assets/models/prop_stone_toro.glb",
		"res://assets/models/prop_training_dummy.glb",
	]
	var monk_parts := [
		"HipsMesh",
		"SashFrontMesh",
		"SashTailAMesh",
		"SashTailBMesh",
		"TorsoMesh",
		"HeadMesh",
		"LeftUpperArmMesh",
		"LeftForearmMesh",
		"RightUpperArmMesh",
		"RightForearmMesh",
		"LeftThighMesh",
		"LeftShinMesh",
		"RightThighMesh",
		"RightShinMesh",
	]
	var t13_ok := true
	var loaded_count: int = 0
	for path in glb_paths:
		var meshes := GLTFModelLoader.get_meshes(path)
		var has_meshes := meshes.size() > 0
		if has_meshes:
			loaded_count += 1
		t13_ok = _assert_true(has_meshes, "Expected non-empty meshes from %s" % path) and t13_ok

	var monk_meshes := GLTFModelLoader.get_meshes("res://assets/models/shaolin_monk.glb")
	var missing_parts: Array[String] = []
	for part in monk_parts:
		if not monk_meshes.has(part):
			missing_parts.append(part)
	t13_ok = _assert_true(missing_parts.is_empty(), "shaolin_monk.glb missing parts: %s" % ", ".join(missing_parts)) and t13_ok
	_record(
		"Test 13 — Blender GLB Model Loading",
		t13_ok,
		"%d/%d GLB models loaded, shaolin_monk.glb parts=%d/14" % [loaded_count, glb_paths.size(), monk_parts.size() - missing_parts.size()]
	)

	main.queue_free()
	await _await_process_frames(1)
	_finish()


func _finish() -> void:
	print("=== Results: %d passed, %d failed ===" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		quit(0)
