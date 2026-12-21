extends SceneTree
## 直接游玩体验 (Gameplay UX) 专项回归测试套件 (UX-1 ~ UX-8)
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "d:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/run_gameplay_ux_tests.gd

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	print("============================================================")
	print("[GameplayUXTests] 开始执行 UX-1 ~ UX-8 直接游玩体验回归测试...")
	print("============================================================")

	var orphans_start := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	await _test_ux1_hud_room_label_no_nul()
	await _test_ux2_pause_clears_camera_and_post_fx()
	await _test_ux3_sandbox_pause_menu_navigation()
	await _test_ux4_sandbox_player_auto_revive()
	await _test_ux5_space_confirm_rope_bleed_guard()
	await _test_ux6_dash_buffer_during_hitstop()
	await _test_ux7_portal_unlock_entry_grace()
	await _test_ux8_tutorial_step_cancels_wind_aim()

	await _cleanup_current_scene()
	_release_all_test_actions()
	_reset_global_state(true)
	await physics_frame
	await process_frame

	var orphans_end := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_assert(
		orphans_end <= orphans_start,
		"Suite: 全部测试结束后无新增孤儿节点泄漏 (start=%d, end=%d)" % [orphans_start, orphans_end]
	)

	print("============================================================")
	print("[GameplayUXTests] 总结: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  FAILED: ", msg)
		quit(1)
	else:
		print("[GameplayUXTests] ALL TESTS PASSED")
		quit(0)


# ------------------------------------------------------------------------------
# 辅助函数
# ------------------------------------------------------------------------------

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_failures.append(msg)
		printerr("[FAIL] ", msg)


func _assert_approx(actual: float, expected: float, tol: float, msg: String) -> void:
	if absf(actual - expected) <= tol:
		_passed += 1
	else:
		_failed += 1
		var detail := "%s (actual=%.4f, expected=%.4f, tol=%.4f)" % [msg, actual, expected, tol]
		_failures.append(detail)
		printerr("[FAIL] ", detail)


func _gm() -> Node:
	return root.get_node_or_null("GameManager")


func _eb() -> Node:
	return root.get_node_or_null("EventBus")


func _vfx() -> Node:
	return root.get_node_or_null("VFXManager")


func _release_all_test_actions() -> void:
	for act in ["rope_hold", "dash", "wind_skill", "move_up", "move_down", "move_left", "move_right", "ui_confirm"]:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			Input.action_release(act)


func _reset_global_state(reset_run_fields: bool = false) -> void:
	Engine.time_scale = 1.0
	paused = false
	var gm := _gm()
	if gm != null:
		gm.set("is_paused", false)
		gm.set("god_mode", false)
		gm.set("_slowmo_active", false)
		gm.set("_slowmo_scale", 1.0)
		gm.set("_hitstop_active", false)
		if gm.has_method("_clear_impact_and_cinematic"):
			gm.call("_clear_impact_and_cinematic", true)
		gm.call("set_game_state", 1)
		if gm.has_method("set_rope_hold_mode"):
			gm.call("set_rope_hold_mode", true)
		if reset_run_fields:
			gm.call("reset_run_upgrades")
			gm.set("current_room_index", 1)
			gm.set("start_room_index", 1)
			gm.set("is_endless_mode", false)
			gm.set("is_tutorial_mode", false)
			gm.set("run_victory", false)
			gm.set("run_player_hp", -1.0)
			gm.set("suppress_next_room_heal", false)
	var vfx := _vfx()
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")


func _wait_frames(count: int = 3) -> void:
	for _i in range(count):
		await physics_frame
		await process_frame


func _cleanup_current_scene() -> void:
	_release_all_test_actions()
	Engine.time_scale = 1.0
	paused = false
	var gm := _gm()
	if gm != null:
		gm.set("is_paused", false)
	if current_scene != null and is_instance_valid(current_scene):
		var old := current_scene
		current_scene = null
		old.queue_free()
	await _wait_frames(2)


func _send_key_to_overlay(overlay: Node, keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	ev.echo = false
	overlay.call("_input", ev)


# ------------------------------------------------------------------------------
# UX-1: HUD.gd 移除 NUL 哨兵后，房间名正常初始化与更新
# ------------------------------------------------------------------------------
func _test_ux1_hud_room_label_no_nul() -> void:
	print("[UX-1] 验证 HUD.gd 无 NUL 哨兵且房间标题正确初始化与更新...")
	await _cleanup_current_scene()
	_reset_global_state(true)
	var gm := _gm()
	var hud_packed := ResourceLoader.load("res://scenes/ui/HUD.tscn") as PackedScene
	_assert(hud_packed != null, "UX-1: HUD.tscn 可正常加载")
	if hud_packed == null:
		return

	var hud := hud_packed.instantiate()
	root.add_child(hud)
	await _wait_frames(2)

	var sentinel := str(hud.get("_last_room_name_shown"))
	var has_nul := false
	for i in range(sentinel.length()):
		if sentinel.unicode_at(i) == 0:
			has_nul = true
			break
	_assert(not has_nul, "UX-1: _last_room_name_shown 不包含 NUL 字符")
	_assert(bool(hud.get("_room_label_inited")), "UX-1: HUD 初始化后 _room_label_inited == true")

	var eb := _eb()
	eb.emit_signal("room_loaded", 1, "前厅回廊", false, false)
	await _wait_frames(2)
	var room_lbl := hud.get("_room_label") as Label
	_assert(room_lbl != null and room_lbl.text == "前厅回廊",
		"UX-1: 房间标题更新为 '前厅回廊' (got='%s')" % (room_lbl.text if room_lbl != null else ""))

	hud.queue_free()
	await _wait_frames(2)
	if gm != null:
		gm.call("set_game_state", 1)


# ------------------------------------------------------------------------------
# UX-2: 卡肉与爆发特写期间暂停，立即清零相机与 Post-FX，恢复后不回弹
# ------------------------------------------------------------------------------
func _test_ux2_pause_clears_camera_and_post_fx() -> void:
	print("[UX-2] 验证 DungeonRoom 与 Stage1Arena 在卡肉/特写期间暂停并恢复的状态一致性...")
	var gm := _gm()
	var eb := _eb()
	var vfx := _vfx()
	if gm == null or eb == null or vfx == null:
		_assert(false, "UX-2: Autoloads missing")
		return

	for mode in ["dungeon", "sandbox"]:
		await _cleanup_current_scene()
		_reset_global_state(true)
		if mode == "dungeon":
			gm.call("start_new_run", 1, false)
		else:
			gm.call("enter_sandbox")
		await _wait_frames(5)

		var scene := current_scene
		_assert(scene != null, "UX-2(%s): 场景加载成功" % mode)
		if scene == null:
			continue
		var cam := scene.get_node_or_null("Camera2D") as Camera2D
		var director: Variant = scene.call("get_camera_director") if scene.has_method("get_camera_director") else null
		_assert(cam != null and director != null, "UX-2(%s): 存在 Camera2D 与 CameraDirector" % mode)
		if cam == null or director == null:
			continue

		eb.emit_signal("impact_hitstop_requested", Vector2(180.0, -90.0), 3, Color.GOLD, 220.0, Vector2.RIGHT)
		eb.emit_signal("cinematic_closeup_requested", Vector2(180.0, -90.0), 1.30, 0.20, 0.55, 3, Color.GOLD, "UX2_CLOSEUP")
		await _wait_frames(2)

		var post_fx_layer := vfx.get("_post_fx_layer") as CanvasLayer
		_assert(post_fx_layer != null and post_fx_layer.visible, "UX-2(%s): 暂停前 Post-FX 层可见" % mode)
		_assert(bool(director.call("is_closeup_active")), "UX-2(%s): 暂停前特写处于激活状态" % mode)

		gm.call("toggle_pause")
		await _wait_frames(2)

		_assert(post_fx_layer != null and not post_fx_layer.visible, "UX-2(%s): 暂停时 Post-FX 层立即隐藏清零" % mode)
		_assert(not bool(director.call("is_closeup_active")), "UX-2(%s): 暂停时 CameraDirector 清除特写状态" % mode)
		_assert(cam.offset == Vector2.ZERO, "UX-2(%s): 暂停时 camera.offset == ZERO" % mode)
		_assert_approx(float(director.call("get_effective_zoom_mult")), 1.0, 0.005, "UX-2(%s): 暂停时缩放复位为 1.0" % mode)

		# 恢复运行后不应回弹到已取消的特写或震屏
		gm.call("toggle_pause")
		await _wait_frames(3)
		_assert(not bool(director.call("is_closeup_active")), "UX-2(%s): 恢复后特写不重新激活" % mode)
		_assert_approx(float(director.call("get_effective_zoom_mult")), 1.0, 0.005, "UX-2(%s): 恢复后缩放保持 1.0 不突跳" % mode)
		_assert(cam.offset == Vector2.ZERO, "UX-2(%s): 恢复后 camera.offset 保持 ZERO" % mode)
		_assert(post_fx_layer != null and not post_fx_layer.visible, "UX-2(%s): 恢复后 Post-FX 保持隐藏" % mode)


# ------------------------------------------------------------------------------
# UX-3: 自由训练场暂停菜单导航（继续训练 / 重置训练场 / 返回主菜单）
# ------------------------------------------------------------------------------
func _test_ux3_sandbox_pause_menu_navigation() -> void:
	print("[UX-3] 验证自由训练场 DebugOverlay 暂停菜单导航与返回主菜单...")
	var gm := _gm()
	if gm == null:
		return

	await _cleanup_current_scene()
	_reset_global_state(true)
	gm.call("enter_sandbox")
	await _wait_frames(5)

	var dbg := current_scene.get_node_or_null("DebugOverlay")
	_assert(dbg != null, "UX-3: Stage1Arena 包含 DebugOverlay")
	if dbg == null:
		return

	# 1. 继续训练
	gm.call("toggle_pause")
	await _wait_frames(2)
	var banner := dbg.get("_pause_banner") as Control
	var backdrop := dbg.get("_pause_backdrop") as Control
	_assert(banner != null and banner.visible and backdrop != null and backdrop.visible, "UX-3: 暂停时暂停菜单与遮罩显示")
	_assert(int(dbg.get("_pause_selected_idx")) == 0, "UX-3: 默认选中项为 0 (继续训练)")
	_send_key_to_overlay(dbg, KEY_SPACE)
	await _wait_frames(2)
	_assert(not paused and not bool(gm.get("is_paused")) and not banner.visible, "UX-3: 确认「继续训练」恢复运行并隐藏菜单")

	# 2. 重置训练场
	gm.call("toggle_pause")
	await _wait_frames(2)
	_send_key_to_overlay(dbg, KEY_S)
	_assert(int(dbg.get("_pause_selected_idx")) == 1, "UX-3: 按 S 移动至选项 1 (重置训练场)")
	_send_key_to_overlay(dbg, KEY_ENTER)
	await _wait_frames(5)
	_assert(current_scene != null and current_scene.name == "Stage1Arena" and not paused,
		"UX-3: 确认「重置训练场」重载 Stage1Arena 且未暂停")

	# 3. 返回主菜单
	dbg = current_scene.get_node_or_null("DebugOverlay")
	gm.call("toggle_pause")
	await _wait_frames(2)
	_send_key_to_overlay(dbg, KEY_DOWN)
	_send_key_to_overlay(dbg, KEY_DOWN)
	_assert(int(dbg.get("_pause_selected_idx")) == 2, "UX-3: 按下键两次移动至选项 2 (返回主菜单)")
	_send_key_to_overlay(dbg, KEY_SPACE)
	await _wait_frames(6)
	_assert(current_scene != null and current_scene.name == "TitleScreen",
		"UX-3: 确认「返回主菜单」跳转至 TitleScreen (got='%s')" % (current_scene.name if current_scene != null else "null"))
	_assert(int(gm.get("current_state")) == 0 and not paused and not bool(gm.get("is_paused")),
		"UX-3: 返回主菜单后状态为 TITLE 且未暂停")


# ------------------------------------------------------------------------------
# UX-4: 自由训练场玩家致命伤害后自动复活防卡死
# ------------------------------------------------------------------------------
func _test_ux4_sandbox_player_auto_revive() -> void:
	print("[UX-4] 验证自由训练场玩家受到致命伤害后自动满血复活...")
	var gm := _gm()
	if gm == null:
		return

	await _cleanup_current_scene()
	_reset_global_state(true)
	gm.call("enter_sandbox")
	await _wait_frames(5)

	var player := current_scene.get_node_or_null("Player")
	_assert(player != null, "UX-4: Stage1Arena 包含 Player")
	if player == null:
		return

	gm.set("god_mode", false)
	player.set("_hit_invuln_timer", 0.0)
	player.set("is_invulnerable", false)
	var took := bool(player.call("take_damage", 999.0, Vector2.ZERO))
	_assert(took, "UX-4: 致命伤害成功结算")
	_assert(not bool(player.get("_is_dead")), "UX-4: 玩家未陷入 _is_dead 软锁")
	_assert_approx(float(player.get("current_health")), float(player.get("max_health")), 0.01, "UX-4: 玩家自动恢复至满血")
	_assert(float(player.get("_hit_invuln_timer")) > 0.0, "UX-4: 复活后获得保护无敌帧")


# ------------------------------------------------------------------------------
# UX-5: Space 确认进入游戏或恢复暂停时，未松开前不误出雷绳
# ------------------------------------------------------------------------------
func _test_ux5_space_confirm_rope_bleed_guard() -> void:
	print("[UX-5] 验证 Space 确认进入/恢复游戏期间的雷绳防串键保护...")
	var gm := _gm()
	if gm == null:
		return

	await _cleanup_current_scene()
	_reset_global_state(true)

	# 模拟玩家在标题页按下 Space 进入游戏且尚未松开
	Input.action_press("rope_hold")
	gm.call("start_new_run", 1, false)
	await _wait_frames(5)

	var player := current_scene.get_node_or_null("Player")
	var rope := player.get_node_or_null("ArcRopeSystem") if player != null else null
	_assert(rope != null, "UX-5: DungeonRoom 存在 ArcRopeSystem")
	if rope == null:
		Input.action_release("rope_hold")
		return

	_assert(not bool(rope.get("is_emitting")), "UX-5: 进入关卡时若 rope_hold 仍按住，不误出雷绳")

	# 松开后再次按下应正常出线
	Input.action_release("rope_hold")
	await _wait_frames(2)
	Input.action_press("rope_hold")
	await _wait_frames(3)
	_assert(bool(rope.get("is_emitting")), "UX-5: 松开后重新按住 rope_hold 正常出线")

	# 暂停期间保持按住并恢复，也不应立刻重新出线
	gm.call("toggle_pause")
	await _wait_frames(2)
	_assert(not bool(rope.get("is_emitting")), "UX-5: 暂停时自动收回雷绳")
	gm.call("toggle_pause")
	await _wait_frames(3)
	_assert(not bool(rope.get("is_emitting")), "UX-5: 恢复暂停时若 rope_hold 仍按住，不误出雷绳")

	Input.action_release("rope_hold")
	await _wait_frames(2)
	Input.action_press("rope_hold")
	await _wait_frames(3)
	_assert(bool(rope.get("is_emitting")), "UX-5: 恢复后松开重按 rope_hold 正常出线")
	Input.action_release("rope_hold")


# ------------------------------------------------------------------------------
# UX-6: 0.03x 极慢卡肉期间按下 dash 可写入输入缓冲并在恢复后执行
# ------------------------------------------------------------------------------
func _test_ux6_dash_buffer_during_hitstop() -> void:
	print("[UX-6] 验证 0.03x 卡肉慢放期间 dash 事件写入缓冲并在恢复后触发...")
	var gm := _gm()
	if gm == null:
		return

	await _cleanup_current_scene()
	_reset_global_state(true)
	gm.call("start_new_run", 1, false)
	await _wait_frames(5)

	var player := current_scene.get_node_or_null("Player")
	_assert(player != null, "UX-6: DungeonRoom 存在 Player")
	if player == null:
		return

	Engine.time_scale = 0.03
	var dash_ev := InputEventAction.new()
	dash_ev.action = "dash"
	dash_ev.pressed = true
	player.call("_unhandled_input", dash_ev)
	_assert(float(player.get("_dash_buffer_timer")) > 0.0, "UX-6: 0.03x 卡肉期间 dash 事件成功写入 _dash_buffer_timer")

	Engine.time_scale = 1.0
	await _wait_frames(3)
	_assert(
		float(player.get("_dash_timer")) > 0.0 or float(player.get("_dash_cd_timer")) > 0.0,
		"UX-6: 恢复时间流速后缓冲的 dash 成功执行"
	)


# ------------------------------------------------------------------------------
# UX-7: RoomPortal 解锁后具有 0.55s 防误触物理碰撞宽限期，lock() 可取消
# ------------------------------------------------------------------------------
func _test_ux7_portal_unlock_entry_grace() -> void:
	print("[UX-7] 验证 RoomPortal 解锁宽限期 (is_unlocked 立即置真，物理监测延迟启用)...")
	await _cleanup_current_scene()
	_reset_global_state(true)

	var portal_packed := ResourceLoader.load("res://scenes/world/RoomPortal.tscn") as PackedScene
	_assert(portal_packed != null, "UX-7: RoomPortal.tscn 可加载")
	if portal_packed == null:
		return

	var portal := portal_packed.instantiate() as Area2D
	root.add_child(portal)
	await _wait_frames(2)

	portal.call("unlock")
	await _wait_frames(1)
	_assert(bool(portal.get("is_unlocked")), "UX-7: unlock() 后 is_unlocked 立即为 true")
	_assert(not bool(portal.get("_monitoring_armed")), "UX-7: unlock() 后宽限期内 _monitoring_armed == false")
	_assert(not portal.monitoring, "UX-7: unlock() 后宽限期内 monitoring == false")

	# 推进 0.25s（不足 0.55s）
	for _i in range(5):
		portal.call("_process", 0.05)
	await process_frame
	_assert(not bool(portal.get("_monitoring_armed")) and not portal.monitoring,
		"UX-7: 经过 0.25s 后仍处于宽限期，未开启碰撞监测")

	# 再推进 0.40s（合计 0.65s > 0.55s）
	for _i in range(8):
		portal.call("_process", 0.05)
	await process_frame
	_assert(bool(portal.get("_monitoring_armed")) and portal.monitoring,
		"UX-7: 宽限期结束后自动开启 monitoring")

	# 验证 lock() 清理宽限期状态
	portal.call("lock")
	await _wait_frames(1)
	portal.call("unlock")
	portal.call("lock")
	await _wait_frames(1)
	_assert(not bool(portal.get("is_unlocked")) and not bool(portal.get("_monitoring_armed")) and not portal.monitoring,
		"UX-7: unlock 后立即 lock() 清空宽限期与监测状态")

	portal.queue_free()
	await _wait_frames(2)


# ------------------------------------------------------------------------------
# UX-8: 教学关切换步骤时自动取消进行中的风场长按瞄准
# ------------------------------------------------------------------------------
func _test_ux8_tutorial_step_cancels_wind_aim() -> void:
	print("[UX-8] 验证 TutorialLevel 切换步骤时取消风场长按瞄准并恢复时间流速...")
	var gm := _gm()
	if gm == null:
		return

	await _cleanup_current_scene()
	_reset_global_state(true)
	gm.call("enter_tutorial")
	await _wait_frames(5)

	var player := current_scene.get_node_or_null("Player")
	var wind := player.get_node_or_null("WindSkillSystem") if player != null else null
	_assert(player != null and wind != null, "UX-8: TutorialLevel 包含 Player 与 WindSkillSystem")
	if player == null or wind == null:
		return

	wind.call("_enter_hold_aim")
	_assert(bool(wind.call("is_aiming")) and bool(player.get("_aim_locked")), "UX-8: 进入风场长按瞄准态成功")

	current_scene.call("_enter_step", 1)
	await _wait_frames(2)
	_assert(not bool(wind.call("is_aiming")), "UX-8: 切换步骤后风场瞄准被取消")
	_assert(not bool(player.get("_aim_locked")), "UX-8: 切换步骤后玩家 _aim_locked 解除")
	_assert_approx(Engine.time_scale, 1.0, 0.005, "UX-8: 切换步骤后时间流速恢复 1.0")
