extends SceneTree
## 教学关卡全量无头自动化验收测试套件
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "D:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/run_tutorial_tests.gd

const ELEM := {
	"NONE": 0,
	"ELECTRO": 1,
	"PYRO": 2,
	"HYDRO": 3,
	"CRYO": 4,
	"DENDRO": 5,
	"ANEMO": 6,
}

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	print("============================================================")
	print("[TutorialTests] 开始执行教学关卡全量无头验收测试...")
	print("============================================================")

	await _test_1_title_screen_entry_and_indices()
	await _test_2_six_step_signal_progression()
	await _test_3_safety_net_no_game_over()
	await _test_4_f1_skip_and_r_reset()
	await _test_5_pause_restart_and_portal_transitions()

	await _cleanup_scene()
	_reset_global_state()

	print("============================================================")
	print("[TutorialTests] 总结: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for f in _failures:
			print("  [FAIL] %s" % f)
		quit(1)
	else:
		print("[TutorialTests] ALL TESTS PASSED")
		quit(0)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_failures.append(msg)
		print("  [FAIL] %s" % msg)


func _gm() -> Node:
	return root.get_node("GameManager")


func _eb() -> Node:
	return root.get_node("EventBus")


func _plm() -> Node:
	return root.get_node("PylonLinkManager")


func _reset_global_state() -> void:
	var gm := _gm()
	gm.call("_reset_runtime_flags")
	gm.call("reset_run_upgrades")
	gm.set("is_tutorial_mode", false)
	gm.set("is_endless_mode", false)
	gm.set("god_mode", false)
	gm.set("run_player_hp", -1.0)
	_plm().call("prune_invalid_bridges")


func _cleanup_scene() -> void:
	if current_scene != null:
		current_scene.queue_free()
		current_scene = null
	await process_frame
	await process_frame


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame
		await process_frame


func _wait_seconds(sec: float) -> void:
	var elapsed := 0.0
	while elapsed < sec:
		await process_frame
		elapsed += 1.0 / 60.0
		if elapsed >= sec:
			break


func _wait_until_step(tut: Node, target_step: int, max_frames: int = 180) -> bool:
	for _i in range(max_frames):
		if tut == null or not is_instance_valid(tut):
			return false
		if int(tut.call("get_current_step_index")) == target_step:
			return true
		await process_frame
	return false


func _wait_until_finished(tut: Node, max_frames: int = 180) -> bool:
	for _i in range(max_frames):
		if tut == null or not is_instance_valid(tut):
			return false
		if bool(tut.call("is_tutorial_finished")):
			return true
		await process_frame
	return false


func _tap_key(keycode: Key) -> void:
	var ev_down := InputEventKey.new()
	ev_down.keycode = keycode
	ev_down.pressed = true
	ev_down.echo = false
	root.push_input(ev_down)
	await process_frame
	var ev_up := InputEventKey.new()
	ev_up.keycode = keycode
	ev_up.pressed = false
	ev_up.echo = false
	root.push_input(ev_up)
	await process_frame


func _tap_action(action_name: String) -> void:
	var ev_down := InputEventAction.new()
	ev_down.action = action_name
	ev_down.pressed = true
	root.push_input(ev_down)
	await process_frame
	var ev_up := InputEventAction.new()
	ev_up.action = action_name
	ev_up.pressed = false
	root.push_input(ev_up)
	await process_frame


func _test_1_title_screen_entry_and_indices() -> void:
	print("[T1] 验证 TitleScreen 菜单索引兼容与新手教学入口...")
	_reset_global_state()
	var gm := _gm()
	gm.call("return_to_title")
	await _wait_frames(5)

	_assert(current_scene != null and current_scene.name == "TitleScreen", "T1: 成功加载 TitleScreen")
	var panels: Array = current_scene.get("_menu_panels")
	_assert(panels.size() == 4, "T1: TitleScreen 包含 4 个菜单项 (actual=%d)" % panels.size())

	# 验证索引 0/1/2 保持不变，索引 3 进入 TutorialLevel
	await _tap_key(KEY_S)
	await _tap_key(KEY_S)
	_assert(int(current_scene.get("selected_menu_idx")) == 2, "T1: 按 S 两次仍选中索引 2 (Sandbox)")
	await _tap_key(KEY_S)
	_assert(int(current_scene.get("selected_menu_idx")) == 3, "T1: 按 S 三次选中索引 3 (新手教学)")

	await _tap_key(KEY_ENTER)
	await _wait_frames(6)

	_assert(current_scene != null and current_scene.name == "TutorialLevel", "T1: 确认索引 3 进入 TutorialLevel")
	_assert(bool(gm.get("is_tutorial_mode")) == true, "T1: GameManager.is_tutorial_mode == true")
	_assert(int(gm.get("current_state")) == 1, "T1: GameState == PLAYING")
	_assert(int(current_scene.call("get_current_step_index")) == 0, "T1: 初始步骤为 Step 1 (index 0)")
	_assert(int(current_scene.call("get_step_count")) == 6, "T1: 总步骤数为 6")


func _test_2_six_step_signal_progression() -> void:
	print("[T2] 验证 6 步教学信号驱动推进...")
	_reset_global_state()
	var gm := _gm()
	var eb := _eb()
	gm.call("enter_tutorial")
	await _wait_frames(6)
	var tut := current_scene
	_assert(tut != null and tut.name == "TutorialLevel", "T2: 重新进入 TutorialLevel")

	var left_portal := tut.get_node_or_null("LeftPortal")
	var right_portal := tut.get_node_or_null("RightPortal")
	_assert(left_portal != null and not bool(left_portal.get("is_unlocked")), "T2: Step 1 时左传送门处于锁定状态")
	_assert(right_portal != null and not bool(right_portal.get("is_unlocked")), "T2: Step 1 时右传送门处于锁定状态")

	# Step 1: 3 次 rope_tick_hit
	eb.emit_signal("rope_tick_hit", Vector2(0, -40), 1)
	eb.emit_signal("rope_tick_hit", Vector2(0, -40), 1)
	_assert(not bool(tut.get("_step_completed")), "T2-S1: 2 次电击尚未完成 Step 1")
	eb.emit_signal("rope_tick_hit", Vector2(0, -40), 1)
	_assert(bool(tut.get("_step_completed")), "T2-S1: 3 次电击完成 Step 1")
	_assert(await _wait_until_step(tut, 1, 200), "T2-S1: 自动过渡到 Step 2 (index 1)")
	await _wait_frames(3)

	# Step 2: 必须同时完成 player_dashed 和 loop_triggered
	eb.emit_signal("player_dashed", Vector2.ZERO, Vector2.RIGHT)
	await _wait_frames(2)
	_assert(not bool(tut.get("_step_completed")), "T2-S2: 仅冲刺不得提前完成 Step 2")
	var dummy_poly := PackedVector2Array([Vector2(-60, -60), Vector2(60, -60), Vector2(60, 60), Vector2(-60, 60)])
	eb.emit_signal("loop_triggered", dummy_poly, 0.9, 0.9, 1.0, "PERFECT", 2.0, 3.0)
	_assert(bool(tut.get("_step_completed")), "T2-S2: 冲刺 + 画圈后完成 Step 2")
	_assert(await _wait_until_step(tut, 2, 200), "T2-S2: 自动过渡到 Step 3 (index 2)")
	await _wait_frames(3)

	# Step 3: 验证火桩 + 水桩存在，且水桩静默预充能为 2/4
	var found_pyro := false
	var found_hydro := false
	var hydro_charges := -1
	for n in get_nodes_in_group("pylons"):
		if n == null or not is_instance_valid(n) or n.is_queued_for_deletion():
			continue
		var el := int(n.get("element"))
		if el == ELEM["PYRO"]:
			found_pyro = true
		elif el == ELEM["HYDRO"]:
			found_hydro = true
			hydro_charges = int(n.get("charges"))
	_assert(found_pyro and found_hydro, "T2-S3: 火桩与水桩均已部署")
	_assert(hydro_charges == 2, "T2-S3: 水桩预充能为 2/4 (actual=%d)" % hydro_charges)
	_assert(not bool(tut.get("_step_completed")), "T2-S3: 预充能未触发 pylon_charged 完成本步")

	eb.emit_signal("pylon_charged", null, 3, 4, false)
	_assert(not bool(tut.get("_step_completed")), "T2-S3: 1 次充能尚未完成 Step 3")
	eb.emit_signal("pylon_charged", null, 4, 4, true)
	_assert(bool(tut.get("_step_completed")), "T2-S3: 2 次充能完成 Step 3")
	_assert(await _wait_until_step(tut, 3, 200), "T2-S3: 自动过渡到 Step 4 (index 3)")
	await _wait_frames(3)

	# Step 4: pylon_cast 不完成，直到 bridge_created 才完成
	eb.emit_signal("pylon_cast", null, ELEM["DENDRO"], 1, 3)
	await _wait_frames(2)
	_assert(not bool(tut.get("_step_completed")), "T2-S4: 仅插桩不提前完成 Step 4")
	eb.emit_signal("bridge_created", null, ELEM["HYDRO"], ELEM["DENDRO"], "hyperbloom_line")
	_assert(bool(tut.get("_step_completed")), "T2-S4: 建立共鸣通道后完成 Step 4")
	_assert(await _wait_until_step(tut, 4, 200), "T2-S4: 自动过渡到 Step 5 (index 4)")
	await _wait_frames(3)

	# Step 5: wind_cast 完成
	eb.emit_signal("wind_cast", Vector2(0, 200), Vector2.UP, ELEM["NONE"])
	_assert(bool(tut.get("_step_completed")), "T2-S5: 释放风场后完成 Step 5")
	_assert(await _wait_until_step(tut, 5, 200), "T2-S5: 自动过渡到 Step 6 (index 5)")
	await _wait_frames(4)

	# Step 6: 检查 Tank + Cutter + 2 Swarmer 及 Cryo + Pyro 桩
	var counts := {"tank": 0, "cutter": 0, "swarmer": 0}
	for e in get_nodes_in_group("enemies"):
		if e == null or not is_instance_valid(e) or e.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		var eid := str(e.get("enemy_id"))
		if counts.has(eid):
			counts[eid] = int(counts[eid]) + 1
	_assert(int(counts["tank"]) == 1 and int(counts["cutter"]) == 1 and int(counts["swarmer"]) == 2, "T2-S6: 实战小队组成正确 (got=%s)" % str(counts))

	var has_cryo := false
	var has_pyro_s6 := false
	for p in get_nodes_in_group("pylons"):
		if p == null or not is_instance_valid(p) or p.is_queued_for_deletion():
			continue
		var el := int(p.get("element"))
		if el == ELEM["CRYO"]:
			has_cryo = true
		elif el == ELEM["PYRO"]:
			has_pyro_s6 = true
	_assert(has_cryo and has_pyro_s6, "T2-S6: 冰桩与火桩辅助已部署")

	# 通过对象池清空敌人触发通关
	var pool := tut.get_node_or_null("ObjectPool")
	_assert(pool != null, "T2-S6: ObjectPool 存在")
	if pool != null:
		for eid in ["swarmer", "charger", "cutter", "tank"]:
			pool.call("release_all", eid)
	_assert(await _wait_until_finished(tut, 200), "T2-S6: 清空敌人后教学顺利通关")
	_assert(bool(left_portal.get("is_unlocked")) and bool(right_portal.get("is_unlocked")), "T2-S6: 通关后左右两扇传送门均已解锁")


func _test_3_safety_net_no_game_over() -> void:
	print("[T3] 验证教学防暴毙保护网...")
	_reset_global_state()
	var gm := _gm()
	gm.call("enter_tutorial")
	await _wait_frames(5)
	var tut := current_scene
	var player := tut.get_node_or_null("Player")
	_assert(player != null, "T3: Player 存在")

	if player != null:
		player.call("take_damage", 999.0, Vector2.ZERO)
		await _wait_frames(4)
		_assert(current_scene != null and current_scene.name == "TutorialLevel", "T3: 受到致命伤害不跳转 ResultScreen")
		_assert(not bool(player.get("_is_dead")) and float(player.get("current_health")) >= 40.0, "T3: 教学护盾自动复活并恢复生命 (hp=%.1f)" % float(player.get("current_health")))


func _test_4_f1_skip_and_r_reset() -> void:
	print("[T4] 验证 F1 跳步与 R 键重置...")
	_reset_global_state()
	var gm := _gm()
	gm.call("enter_tutorial")
	await _wait_frames(5)
	var tut := current_scene

	for expected in [1, 2, 3, 4, 5]:
		await _tap_action("debug_skip_room")
		await _wait_frames(3)
		_assert(int(tut.call("get_current_step_index")) == expected, "T4: F1 跳转至 step index %d" % expected)

	await _tap_action("debug_skip_room")
	await _wait_frames(3)
	_assert(bool(tut.call("is_tutorial_finished")) == true, "T4: 第 6 步按 F1 完成全部教学")

	await _tap_action("reset_arena")
	await _wait_frames(6)
	_assert(current_scene != null and current_scene.name == "TutorialLevel", "T4: R 重置后仍在 TutorialLevel")
	_assert(int(current_scene.call("get_current_step_index")) == 0, "T4: R 重置后回到 Step 1")
	_assert(bool(current_scene.call("is_tutorial_finished")) == false, "T4: R 重置后 finished == false")


func _test_5_pause_restart_and_portal_transitions() -> void:
	print("[T5] 验证暂停重启与双传送门跳转...")
	_reset_global_state()
	var gm := _gm()
	gm.call("enter_tutorial")
	await _wait_frames(5)
	var tut := current_scene
	await _tap_action("debug_skip_room")
	await _wait_frames(3)
	_assert(int(tut.call("get_current_step_index")) == 1, "T5: 已进入 Step 2")

	# 暂停菜单选 "重新开始本局" -> 应重启教学关卡而非进入 Room 1
	await _tap_action("pause_game")
	await _wait_frames(2)
	await _tap_key(KEY_S)
	await _tap_key(KEY_ENTER)
	await _wait_frames(6)
	_assert(current_scene != null and current_scene.name == "TutorialLevel", "T5: 暂停重启仍留在 TutorialLevel")
	_assert(bool(gm.get("is_tutorial_mode")) == true, "T5: 暂停重启后保持 is_tutorial_mode == true")
	_assert(int(current_scene.call("get_current_step_index")) == 0, "T5: 暂停重启后回到 Step 1")

	# 测试左传送门 -> 正式冒险 Room 1
	current_scene.call("_on_portal_entered", "tutorial_start_run")
	await _wait_frames(6)
	_assert(current_scene != null and current_scene.name == "DungeonRoom", "T5: 左传送门进入 DungeonRoom")
	_assert(bool(gm.get("is_tutorial_mode")) == false, "T5: 进入正式冒险后 is_tutorial_mode == false")
	_assert(int(gm.get("current_room_index")) == 1, "T5: 进入 Room 1")

	# 回到教学关卡再测试右传送门 -> TitleScreen
	gm.call("enter_tutorial")
	await _wait_frames(6)
	current_scene.call("_on_portal_entered", "tutorial_title")
	await _wait_frames(6)
	_assert(current_scene != null and current_scene.name == "TitleScreen", "T5: 右传送门返回 TitleScreen")
	_assert(bool(gm.get("is_tutorial_mode")) == false, "T5: 返回主菜单后 is_tutorial_mode == false")
	_assert(int(_plm().call("get_active_bridge_count")) == 0, "T5: 返回主菜单后无残留共鸣通道")
