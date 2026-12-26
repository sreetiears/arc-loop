extends SceneTree
## ARC LOOP 正式发布手感、爽感与视觉/听觉优化专项无头黑盒验收测试套件 (R1 ~ R3)
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "d:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/run_release_polish_tests.gd

const STEP_DT: float = 0.05
const ELEM := {
	"NONE": 0,
	"ELECTRO": 1,
	"PYRO": 2,
	"HYDRO": 3,
	"CRYO": 4,
	"DENDRO": 5,
	"ANEMO": 6,
}
const AUDIO_SFX_SYNTH_PATH: String = "res://autoload/AudioSfxSynthesizer.gd"
const PLAYER_SCENE_PATH: String = "res://scenes/player/Player.tscn"
const TEST_ENEMY_SCENE_PATH: String = "res://scenes/enemies/TestEnemy.tscn"
const CHARGER_SCENE_PATH: String = "res://scenes/enemies/ChargerEnemy.tscn"
const CUTTER_SCENE_PATH: String = "res://scenes/enemies/CutterEnemy.tscn"
const SWARMER_SCENE_PATH: String = "res://scenes/enemies/SwarmerEnemy.tscn"
const PYLON_SCENE_PATH: String = "res://scenes/world/ElementalPylon.tscn"
const PROJECTILE_SCENE_PATH: String = "res://scenes/enemies/EnemyProjectile.tscn"
const LIGHTNING_ZONE_SCRIPT_PATH: String = "res://scenes/world/LightningZone.gd"
const DAMAGE_POPUP_SCRIPT_PATH: String = "res://scenes/world/DamagePopup.gd"
const DUNGEON_ROOM_SCENE_PATH: String = "res://scenes/main/DungeonRoom.tscn"
const STAGE1_ARENA_SCENE_PATH: String = "res://scenes/main/Stage1Arena.tscn"

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	print("============================================================")
	print("[ReleasePolishTests] 开始执行 R1 ~ R3 手感/爽感/视听优化验收测试...")
	print("============================================================")

	var orphans_start := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	await _test_r1_1_wind_aim_dash_cancel_and_micro_move()
	await _test_r1_2_rope_release_quasi_closure()
	await _test_r1_3_movement_inertia_dash_tail_and_skill_buffers()
	await _test_r1_4_first_pylon_latch_feedback()
	await _test_r2_1_phase_overload_graze()
	await _test_r2_2_lightning_progressive_and_finisher()
	await _test_r2_3_shock_overcap_breakdown()
	await _test_r2_4_multi_bead_paralysis_and_cutter_counter()
	await _test_r2_5_procedural_ambient_loops()
	await _test_r3_visuals_and_shader_pulse()
	await _test_r4_audit_rework_regressions()
	await _test_r5_shake_and_keybind_customization()

	await _cleanup_current_scene()
	_reset_global_state(true)
	var gm_end := _gm()
	if gm_end != null:
		gm_end.call("set_game_state", 0)
	var am_end := _am()
	if am_end != null:
		am_end.call("set_muted", true)
	await physics_frame
	await process_frame

	var orphans_end := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_assert(
		orphans_end <= orphans_start,
		"Suite: 全部测试结束后无新增孤儿节点泄漏 (start=%d, end=%d)" % [orphans_start, orphans_end]
	)

	print("============================================================")
	print("[ReleasePolishTests] 总结: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  FAILED: ", msg)
		quit(1)
	else:
		print("[ReleasePolishTests] ALL TESTS PASSED")
		quit(0)


# ------------------------------------------------------------------------------
# 通用断言与场景/输入/步进辅助工具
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


func _am() -> Node:
	return root.get_node_or_null("AudioManager")


func _reset_global_state(reset_run_fields: bool = false) -> void:
	_release_all_test_actions()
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
		gm.call("set_game_state", 1) # PLAYING
		if reset_run_fields:
			gm.call("reset_run_upgrades")
			gm.set("current_room_index", 1)
			gm.set("start_room_index", 1)
			gm.set("is_endless_mode", false)
			gm.set("endless_unlocked", false)
			gm.set("run_victory", false)
			gm.set("run_player_hp", -1.0)
			gm.set("suppress_next_room_heal", false)
			gm.call("set_rope_hold_mode", true)
	var vfx := _vfx()
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")
	var am := _am()
	if am != null and am.has_method("reset_state"):
		am.call("reset_state", true)


func _create_host(host_name: String = "RPTestHost") -> Node2D:
	await _cleanup_current_scene()
	_reset_global_state(true)
	var host := Node2D.new()
	host.name = host_name
	root.add_child(host)
	current_scene = host
	return host


func _cleanup_host(host: Node) -> void:
	_release_all_test_actions()
	var vfx := _vfx()
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")
	if current_scene == host:
		current_scene = null
	if host != null and is_instance_valid(host):
		host.queue_free()
	await physics_frame
	await process_frame
	Input.flush_buffered_events()
	_reset_global_state(true)


func _cleanup_current_scene() -> void:
	_release_all_test_actions()
	var vfx := _vfx()
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")
	if current_scene != null and is_instance_valid(current_scene):
		var prev := current_scene
		current_scene = null
		prev.queue_free()
	await physics_frame
	await process_frame
	Input.flush_buffered_events()


func _send_action(action_name: String, pressed: bool) -> void:
	if pressed:
		Input.action_press(action_name)
	else:
		Input.action_release(action_name)
	var ev := InputEventAction.new()
	ev.action = action_name
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)


func _release_all_test_actions() -> void:
	for act in [
		"move_up", "move_down", "move_left", "move_right",
		"rope_hold", "dash", "cast_pylon", "cycle_element",
		"wind_skill", "pause_game", "toggle_rope_mode",
		"debug_skip_room", "debug_god_mode", "toggle_debug",
		"mute_audio", "ui_confirm"
	]:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			_send_action(act, false)


static func _script_has_method(obj: Object, method_name: String) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	var scr := obj.get_script() as Script
	if scr == null:
		return false
	for m in scr.get_script_method_list():
		if str(m.get("name", "")) == method_name:
			return true
	return false


func _collect_subtree(node: Node, out: Array[Node]) -> void:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	out.append(node)
	for child in node.get_children():
		_collect_subtree(child, out)


func _step_subtree(root_node: Node, total_seconds: float, dt: float = STEP_DT) -> void:
	if root_node == null or not is_instance_valid(root_node):
		return
	var steps := maxi(1, int(ceil(total_seconds / dt)))
	var step_dt := total_seconds / float(steps)
	for _i in range(steps):
		var nodes: Array[Node] = []
		_collect_subtree(root_node, nodes)
		for n in nodes:
			if not is_instance_valid(n) or n.is_queued_for_deletion():
				continue
			if paused and n.process_mode != Node.PROCESS_MODE_ALWAYS:
				continue
			if _script_has_method(n, "_process"):
				n.call("_process", step_dt)
			if _script_has_method(n, "_physics_process"):
				n.call("_physics_process", step_dt)


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _spawn_player(host: Node, pos: Vector2) -> Node2D:
	var packed := load(PLAYER_SCENE_PATH) as PackedScene
	var player := packed.instantiate() as Node2D
	player.global_position = pos
	player.add_to_group("player")
	host.add_child(player)
	return player


func _spawn_test_enemy(host: Node, pos: Vector2, is_dummy: bool = false, hp: float = 2000.0) -> Node2D:
	var packed := load(TEST_ENEMY_SCENE_PATH) as PackedScene
	var enemy := packed.instantiate() as Node2D
	enemy.set("is_dummy", is_dummy)
	enemy.global_position = pos
	host.add_child(enemy)
	var hc := enemy.get_node_or_null("HealthComponent")
	if hc != null:
		hc.set("max_health", hp)
		hc.set("current_health", hp)
	return enemy


func _spawn_enemy_by_id(host: Node, enemy_id: String, pos: Vector2) -> Node2D:
	var gm := _gm()
	var paths: Dictionary = gm.get("ENEMY_SCENE_PATHS")
	var packed := load(str(paths.get(enemy_id, ""))) as PackedScene
	var enemy := packed.instantiate() as Node2D
	enemy.global_position = pos
	host.add_child(enemy)
	var data: Resource = gm.call("load_enemy_data", enemy_id)
	if enemy.has_method("setup") and data != null:
		enemy.call("setup", data)
	return enemy


func _spawn_pylon(host: Node, element: int, pos: Vector2, is_wild: bool = true) -> Node2D:
	var packed := load(PYLON_SCENE_PATH) as PackedScene
	var pylon := packed.instantiate() as Node2D
	pylon.global_position = pos
	host.add_child(pylon)
	pylon.call("setup", element, is_wild)
	return pylon


# ------------------------------------------------------------------------------
# R1.1: 风场长按瞄准冲刺取消、转向提速与 20%~25% 微移
# ------------------------------------------------------------------------------
func _test_r1_1_wind_aim_dash_cancel_and_micro_move() -> void:
	print("[R1.1] 验证风场瞄准冲刺取消、aim_rotate_speed >= 9.5 与 20%~25% 微移...")
	var host := await _create_host("R1_1Host")
	var eb := _eb()
	var player := _spawn_player(host, Vector2.ZERO)
	await _step_frames(2)

	var wind := player.get_node_or_null("WindSkillSystem")
	_assert(wind != null, "R1.1: Player 包含 WindSkillSystem")
	if wind == null:
		await _cleanup_host(host)
		return

	var rot_spd := float(wind.get("aim_rotate_speed"))
	_assert(rot_spd >= 9.5 and rot_spd <= 11.0, "R1.1: aim_rotate_speed 在 9.5~11.0 rad/s 区间 (actual=%.2f)" % rot_spd)
	_assert(bool(wind.call("cancel_aim_for_dash")) == false, "R1.1: 非瞄准态调用 cancel_aim_for_dash() 返回 false")

	var dash_count := {"n": 0}
	var wind_count := {"n": 0}
	var on_dash := func(_p: Vector2, _d: Vector2) -> void:
		dash_count["n"] = int(dash_count["n"]) + 1
	var on_wind := func(_o: Vector2, _d: Vector2, _e: int) -> void:
		wind_count["n"] = int(wind_count["n"]) + 1
	eb.connect("player_dashed", on_dash)
	eb.connect("wind_cast", on_wind)

	# 1. 长按进入瞄准态 -> 验证慢放、_aim_locked 与 20%~25% 微移
	_send_action("wind_skill", true)
	await _step_frames(1)
	_step_subtree(player, 0.22, 0.05)
	_assert(bool(player.get("_aim_locked")) == true, "R1.1: 长按风场后 _aim_locked == true")
	_assert(Engine.time_scale < 0.85, "R1.1: 长按风场进入慢放 (time_scale=%.2f)" % Engine.time_scale)

	var pos_before := player.global_position
	_send_action("move_right", true)
	_step_subtree(player, 0.10, 0.05)
	_send_action("move_right", false)
	var micro_dist := player.global_position.distance_to(pos_before)
	_assert(micro_dist > 0.5 and micro_dist <= 8.5, "R1.1: 瞄准期间保留 20%%~25%% 惯性微移 (dist=%.2f vs 28.0)" % micro_dist)

	# 2. 按住 wind_skill 期间按 dash -> 立即取消瞄准、恢复 time_scale == 1.0 并触发冲刺，且不立刻重进瞄准
	_send_action("dash", true)
	await _step_frames(1)
	_send_action("dash", false)
	_step_subtree(player, 0.05, 0.025)
	_assert(bool(player.get("_aim_locked")) == false, "R1.1: 瞄准期间按 dash 后立即清除 _aim_locked")
	_assert_approx(Engine.time_scale, 1.0, 0.05, "R1.1: 冲刺取消瞄准后立即恢复 Engine.time_scale == 1.0")
	_assert(int(dash_count["n"]) == 1, "R1.1: 冲刺取消瞄准后发射 player_dashed")
	_assert(int(wind_count["n"]) == 0, "R1.1: 冲刺取消瞄准不误发射风场")

	# 持续按住 wind_skill 步进也不应立即重新进入瞄准
	_step_subtree(player, 0.25, 0.05)
	_assert(bool(player.get("_aim_locked")) == false and not bool(wind.get("_is_pressing")), "R1.1: 松开 wind_skill 前不会立刻重入瞄准")
	_send_action("wind_skill", false)
	await _step_frames(1)

	# 3. 验证直接调用 cancel_aim_for_dash() 公共接口恢复时间流速与锁态
	_send_action("wind_skill", true)
	await _step_frames(1)
	_step_subtree(player, 0.22, 0.05)
	_assert(bool(player.get("_aim_locked")) == true, "R1.1: 再次长按重新进入瞄准")
	var canceled := bool(wind.call("cancel_aim_for_dash"))
	_assert(canceled == true, "R1.1: 瞄准中调用 cancel_aim_for_dash() 返回 true")
	_assert(bool(player.get("_aim_locked")) == false, "R1.1: cancel_aim_for_dash() 解除 _aim_locked")
	_assert_approx(Engine.time_scale, 1.0, 0.05, "R1.1: cancel_aim_for_dash() 恢复 Engine.time_scale == 1.0")
	_send_action("wind_skill", false)

	eb.disconnect("player_dashed", on_dash)
	eb.disconnect("wind_cast", on_wind)
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# R1.2: 雷绳松手“准闭合宽容” (_preview_active && get_closure_progress() >= 0.72)
# ------------------------------------------------------------------------------
func _test_r1_2_rope_release_quasi_closure() -> void:
	print("[R1.2] 验证雷绳按住模式松手准闭合宽容 (closure_progress >= 0.72 自动封口落雷)...")
	var host := await _create_host("R1_2Host")
	var eb := _eb()
	var player := _spawn_player(host, Vector2(105.0, 0.0))
	await _step_frames(2)

	var rope := player.get_node_or_null("ArcRopeSystem") as Node2D
	_assert(rope != null, "R1.2: Player 包含 ArcRopeSystem")
	if rope == null:
		await _cleanup_host(host)
		return
	rope.set("hold_mode", true)

	var loops := {"count": 0, "grade": ""}
	var on_loop := func(_poly: PackedVector2Array, _q: float, _c: float, _cr: float, grade: String, _m: float, _d: float) -> void:
		loops["count"] = int(loops["count"]) + 1
		loops["grade"] = grade
	eb.connect("loop_triggered", on_loop)

	_send_action("rope_hold", true)
	_step_subtree(player, 0.05, 0.05)
	_assert(bool(rope.get("is_emitting")) == true, "R1.2: 按住 rope_hold 开始出线")

	# 沿半径 105px 圆弧走 0°..300°（16 点，缺口 ~105px > 90px 不自动闭合，但 _preview_active == true 且 progress >= 0.72）
	var radius := 105.0
	for step_idx in range(1, 16):
		var ang := deg_to_rad(float(step_idx) * 20.0)
		player.global_position = Vector2(cos(ang), sin(ang)) * radius
		_step_subtree(rope, 0.05, 0.05)

	var prog := float(rope.call("get_closure_progress"))
	_assert(bool(rope.get("_preview_active")) == true, "R1.2: 松手前处于闭合预览状态 (_preview_active == true)")
	_assert(prog >= 0.72, "R1.2: 闭合接近度 get_closure_progress() >= 0.72 (actual=%.3f)" % prog)
	_assert(int(loops["count"]) == 0, "R1.2: 缺口大于 max_closure_gap 时未提前自动封口")

	# 松开 Space/J 瞬间自动吸附封口触发落雷
	_send_action("rope_hold", false)
	_step_subtree(rope, 0.05, 0.05)
	_assert(int(loops["count"]) == 1, "R1.2: 松手瞬间自动吸附封口并触发 loop_triggered")
	_assert(bool(rope.get("is_emitting")) == false, "R1.2: 松手封口后雷绳停止发射 (is_emitting == false)")

	# 回归测试 (935bd87): 60 Hz 真实步行采样 (~18.7 px/点) 沿 R=105 圆弧走至 305°，不被 i=n-5 劫持
	loops["count"] = 0
	player.global_position = Vector2(105.0, 0.0)
	_send_action("rope_hold", true)
	var dt_60hz: float = 1.0 / 60.0
	_step_subtree(player, dt_60hz, dt_60hz)
	var walk_speed: float = 280.0
	var r_60: float = 105.0
	var d_ang: float = (walk_speed * dt_60hz) / r_60
	var target_rad: float = deg_to_rad(305.0)
	var ticks_60hz: int = int(round(target_rad / d_ang))
	for tick in range(1, ticks_60hz + 1):
		var ang_60: float = minf(target_rad, float(tick) * d_ang)
		player.global_position = Vector2(cos(ang_60), sin(ang_60)) * r_60
		_step_subtree(rope, dt_60hz, dt_60hz)

	var trail_60: Array = rope.get("trail_points")
	var prog_60 := float(rope.call("get_closure_progress"))
	var start_idx_60 := int(rope.get("_preview_start_idx"))
	_assert(trail_60.size() >= 25, "R1.2 回归(60Hz): 密集采样点数 >= 25 (actual=%d)" % trail_60.size())
	_assert(int(loops["count"]) == 0, "R1.2 回归(60Hz): 缺口 ~97px > 90px 未提前触发闭合")
	_assert(bool(rope.get("_preview_active")) == true, "R1.2 回归(60Hz): 60Hz 步行至 305° 保持 _preview_active == true")
	_assert(start_idx_60 >= 0 and start_idx_60 < trail_60.size() - 5, "R1.2 回归(60Hz): 候选起点未被近邻 i=n-5 劫持 (start_idx=%d, size=%d)" % [start_idx_60, trail_60.size()])
	_assert(prog_60 >= 0.72, "R1.2 回归(60Hz): get_closure_progress() >= 0.72 (actual=%.3f)" % prog_60)

	_send_action("rope_hold", false)
	_step_subtree(rope, dt_60hz, dt_60hz)
	_assert(int(loops["count"]) == 1, "R1.2 回归(60Hz): 松开 rope_hold 自动封口触发一次 loop_triggered")
	_assert(bool(rope.get("is_emitting")) == false, "R1.2 回归(60Hz): 松手封口后停止发射")

	eb.disconnect("loop_triggered", on_loop)
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# R1.3: 0.035s 起步急停/转向插值、0.05s 冲刺尾段滑步与 Q/E 0.14s 预输入缓冲
# ------------------------------------------------------------------------------
func _test_r1_3_movement_inertia_dash_tail_and_skill_buffers() -> void:
	print("[R1.3] 验证移动微惯性/转向平滑、0.05s 冲刺尾段滑步与 0.14s Q/E 输入缓冲...")
	var host := await _create_host("R1_3Host")
	var eb := _eb()
	var player := _spawn_player(host, Vector2.ZERO)
	await _step_frames(2)

	var caster := player.get_node_or_null("PylonCaster")
	var wind := player.get_node_or_null("WindSkillSystem")
	_assert_approx(float(player.get("move_accel_time")), 0.035, 0.001, "R1.3: Player.move_accel_time == 0.035")
	_assert_approx(float(player.get("move_decel_time")), 0.035, 0.001, "R1.3: Player.move_decel_time == 0.035")
	_assert_approx(float(player.get("dash_tail_duration")), 0.05, 0.001, "R1.3: Player.dash_tail_duration == 0.05")
	_assert(caster != null and is_equal_approx(float(caster.get("cast_buffer_duration")), 0.14), "R1.3: PylonCaster.cast_buffer_duration == 0.14")
	_assert(wind != null and is_equal_approx(float(wind.get("wind_buffer_duration")), 0.14), "R1.3: WindSkillSystem.wind_buffer_duration == 0.14")

	# 1. 起步 0.015s 渐变加速 -> 0.04s 达满速 -> 松手 0.015s 渐变减速 -> 0.05s 归零
	_send_action("move_right", true)
	_step_subtree(player, 0.015, 0.015)
	var spd_ramp := (player.get("velocity") as Vector2).length()
	_assert(spd_ramp > 20.0 and spd_ramp < float(player.get("move_speed")) - 10.0, "R1.3: 起步 0.015s 处于 0.035s 平滑加速阶段 (spd=%.1f)" % spd_ramp)
	_step_subtree(player, 0.04, 0.02)
	_assert_approx((player.get("velocity") as Vector2).length(), float(player.get("move_speed")), 5.0, "R1.3: 超过 0.035s 后达到额定移速")

	# 保持移速的转向角平滑插值（向右转向上，速度不归零且夹角逐步收敛）
	_send_action("move_right", false)
	_send_action("move_up", true)
	_step_subtree(player, 0.02, 0.02)
	var turn_vel := player.get("velocity") as Vector2
	_assert(turn_vel.length() >= float(player.get("move_speed")) * 0.9, "R1.3: 转向过程中保持标量移速 (spd=%.1f)" % turn_vel.length())
	_assert(turn_vel.x > 10.0 and turn_vel.y < -10.0, "R1.3: 转向 0.02s 处于方向平滑插值过渡中")
	_step_subtree(player, 0.08, 0.02)
	_assert((player.get("velocity") as Vector2).y < -250.0, "R1.3: 0.10s 内完成 90° 平滑转向")
	_send_action("move_up", false)

	_step_subtree(player, 0.015, 0.015)
	var decel_spd := (player.get("velocity") as Vector2).length()
	_assert(decel_spd > 20.0 and decel_spd < float(player.get("move_speed")) - 10.0, "R1.3: 松手 0.015s 处于 0.035s 急停过渡中 (spd=%.1f)" % decel_spd)
	_step_subtree(player, 0.04, 0.02)
	_assert((player.get("velocity") as Vector2).length() < 1.0, "R1.3: 急停过渡完成后速度归零")

	# 2. 冲刺尾段 0.05s 柔化滑步（无敌帧结束后速度平滑回落至 move_speed）
	_send_action("move_right", true)
	_send_action("dash", true)
	await _step_frames(1)
	_send_action("dash", false)
	_step_subtree(player, 0.17, 0.02)
	_assert(bool(player.get("is_invulnerable")) == false, "R1.3: 0.16s 冲刺无敌帧结束后 is_invulnerable == false")
	var tail_timer := float(player.get("_dash_tail_timer"))
	var tail_spd := (player.get("velocity") as Vector2).length()
	_assert(tail_timer > 0.0, "R1.3: 冲刺结束后进入 0.05s 尾段滑步 (_dash_tail_timer=%.3f)" % tail_timer)
	_assert(tail_spd > float(player.get("move_speed")) + 20.0, "R1.3: 尾段滑步期间保持衰减高速滑行 (spd=%.1f)" % tail_spd)
	_step_subtree(player, 0.08, 0.02)
	_assert_approx(float(player.get("_dash_tail_timer")), 0.0, 0.001, "R1.3: 尾段滑步计时自然归零")
	_send_action("move_right", false)

	# 3. Q (cast_pylon) 0.14s 预输入缓冲：CD 剩余 0.08s 时按下，CD 归零时自动释放
	var pylon_hits := {"n": 0}
	var on_pylon := func(_p: Node, _e: int, _c: int, _m: int) -> void:
		pylon_hits["n"] = int(pylon_hits["n"]) + 1
	eb.connect("pylon_cast", on_pylon)

	caster.set("cooldown_timer", 0.08)
	_send_action("cast_pylon", true)
	await _step_frames(1)
	_send_action("cast_pylon", false)
	_assert(int(pylon_hits["n"]) == 0, "R1.3: Q 冷却中按下写入缓冲而非立刻插桩")
	_step_subtree(player, 0.10, 0.025)
	_assert(int(pylon_hits["n"]) == 1, "R1.3: Q 冷却在 0.14s 内转好后自动触发插桩")
	eb.disconnect("pylon_cast", on_pylon)

	# 4. E (wind_skill) 0.14s 预输入缓冲：CD 剩余 0.08s 时短按，CD 归零时自动发射风场
	var wind_hits := {"n": 0}
	var on_wind := func(_o: Vector2, _d: Vector2, _e: int) -> void:
		wind_hits["n"] = int(wind_hits["n"]) + 1
	eb.connect("wind_cast", on_wind)

	wind.set("charges", 0)
	wind.set("cooldown_timer", 0.08)
	_send_action("wind_skill", true)
	await _step_frames(1)
	_send_action("wind_skill", false)
	_assert(int(wind_hits["n"]) == 0, "R1.3: E 冷却中短按写入缓冲而非立刻发射")
	_step_subtree(player, 0.10, 0.025)
	_assert(int(wind_hits["n"]) == 1, "R1.3: E 冷却在 0.14s 内转好后自动发射风场")
	eb.disconnect("wind_cast", on_wind)

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# R1.4: 首根元素桩“挂钩锁扣”即时反馈
# ------------------------------------------------------------------------------
func _test_r1_4_first_pylon_latch_feedback() -> void:
	print("[R1.4] 验证首根元素桩挂钩锁扣音效、脉冲环与待连通导引状态...")
	var host := await _create_host("R1_4Host")
	var am := _am()
	var player := _spawn_player(host, Vector2.ZERO)
	var pylon := _spawn_pylon(host, ELEM["PYRO"], Vector2(24.0, 0.0), true)
	await _step_frames(2)

	am.call("reset_state", true)
	var rope := player.get_node_or_null("ArcRopeSystem") as Node2D
	_assert(rope != null, "R1.4: Player 包含 ArcRopeSystem")
	if rope == null:
		await _cleanup_host(host)
		return

	_send_action("rope_hold", true)
	_step_subtree(player, 0.05, 0.05)
	await _step_frames(1)

	var visited: Array = rope.get("_visited_pylons")
	_assert(visited.size() == 1 and visited[0] == pylon, "R1.4: 首根元素桩磁吸进入 _visited_pylons")
	_assert(int(am.call("get_play_count", "pylon_latch")) == 1, "R1.4: 首桩锁扣触发一次 pylon_latch 音效")
	_assert(bool(rope.get("is_emitting")) and visited.size() == 1, "R1.4: 已锚定首桩与玩家之间处于待连通导引虚线激活态")

	# 再次移动仍在同一桩附近不应重复播放首桩锁扣音效
	player.global_position = Vector2(28.0, 6.0)
	_step_subtree(player, 0.05, 0.05)
	_assert(int(am.call("get_play_count", "pylon_latch")) == 1, "R1.4: 停留在首桩内不重复触发 pylon_latch")

	_send_action("rope_hold", false)
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# R2.1: 相位擦弹 / 极限闪避奖励「相位过载」
# ------------------------------------------------------------------------------
func _test_r2_1_phase_overload_graze() -> void:
	print("[R2.1] 验证相位擦弹（弹幕 / Charger / Cutter）触发相位过载、LIGHT 卡肉、40% 返还与 1.5s 加速...")
	var host := await _create_host("R2_1Host")
	var eb := _eb()
	var am := _am()
	var gm := _gm()
	var player := _spawn_player(host, Vector2.ZERO)
	await _step_frames(2)

	var overload_events := {"n": 0}
	var hitstop_tiers: Array[int] = []
	var on_overload := func(_p: Vector2, _d: Vector2) -> void:
		overload_events["n"] = int(overload_events["n"]) + 1
	var on_hitstop := func(_p: Vector2, tier: int, _c: Color, _r: float, _d: Vector2, _f: float, _rec: float) -> void:
		hitstop_tiers.append(tier)
	eb.connect("phase_overload_triggered", on_overload)
	eb.connect("impact_hitstop_triggered", on_hitstop)

	# 1. 弹幕擦弹 (24px + 9px = 33px 内，放于侧方 (0, 26) 避免正撞碰撞体被销毁)
	var proj_packed := load(PROJECTILE_SCENE_PATH) as PackedScene
	var proj := proj_packed.instantiate() as Node2D
	host.add_child(proj)
	proj.call("setup", Vector2(0.0, 26.0), Vector2.ZERO, 14.0, Color.MAGENTA, 9.0, 5.0)
	await _step_frames(1)

	am.call("reset_state", true)
	_send_action("dash", true)
	await _step_frames(1)
	_send_action("dash", false)
	await _step_frames(1)
	_step_subtree(player, 0.04, 0.02)

	_assert(int(overload_events["n"]) == 1, "R2.1: 冲刺无敌帧擦过弹幕触发 phase_overload_triggered")
	_assert(int(am.call("get_play_count", "phase_overload")) == 1, "R2.1: 播放 phase_overload 闪避音效")
	_assert(hitstop_tiers.has(int(gm.get("ImpactTier").LIGHT)), "R2.1: 触发 ImpactTier.LIGHT 微卡肉")
	var expected_max_cd := float(player.get("dash_cooldown")) * 0.60
	_assert(float(player.get("_dash_cd_timer")) <= expected_max_cd + 0.005, "R2.1: 返还 40%% 冲刺冷却 (cd=%.3f <= %.3f)" % [float(player.get("_dash_cd_timer")), expected_max_cd])
	_assert(float(player.get("_overload_haste_timer")) >= 1.4, "R2.1: 激活 1.5s 引雷增速 (_overload_haste_timer=%.2f)" % float(player.get("_overload_haste_timer")))

	# 同一段冲刺内不重复触发
	_step_subtree(player, 0.04, 0.02)
	_assert(int(overload_events["n"]) == 1, "R2.1: 单次冲刺最多触发一次相位过载")
	if is_instance_valid(proj):
		proj.queue_free()

	# 2. 冲锋中的 ChargerEnemy 擦弹触发
	_reset_global_state(false)
	_step_subtree(player, 0.8, 0.05)
	player.global_position = Vector2.ZERO
	var charger := _spawn_enemy_by_id(host, "charger", Vector2(22.0, 0.0))
	await _step_frames(1)
	charger.set("is_charging", true)
	_send_action("dash", true)
	await _step_frames(1)
	_send_action("dash", false)
	await _step_frames(1)
	_step_subtree(player, 0.04, 0.02)
	_assert(int(overload_events["n"]) == 2, "R2.1: 擦过冲锋中的 ChargerEnemy 触发 phase_overload_triggered")
	if is_instance_valid(charger):
		charger.queue_free()

	# 3. 拦截中的 CutterEnemy 擦弹触发
	_reset_global_state(false)
	_step_subtree(player, 0.8, 0.05)
	player.global_position = Vector2.ZERO
	var cutter := _spawn_enemy_by_id(host, "cutter", Vector2(22.0, 0.0))
	await _step_frames(1)
	var c_fsm := cutter.get_node_or_null("StateMachine")
	if c_fsm != null:
		c_fsm.set_physics_process(false)
	cutter.set("is_intercepting", true)
	_send_action("dash", true)
	await _step_frames(1)
	_send_action("dash", false)
	await _step_frames(1)
	_step_subtree(player, 0.04, 0.02)
	_assert(int(overload_events["n"]) == 3, "R2.1: 擦过拦截中的 CutterEnemy 触发 phase_overload_triggered")

	eb.disconnect("phase_overload_triggered", on_overload)
	eb.disconnect("impact_hitstop_triggered", on_hitstop)
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# R2.2: 闭合落雷递进连劈音效与压轴 1.35x 重雷
# ------------------------------------------------------------------------------
func _test_r2_2_lightning_progressive_and_finisher() -> void:
	print("[R2.2] 验证 GREAT/PERFECT 第 2~N-1 道升调 thunder_crack 与末道 1.35x thunder_finisher...")
	var host := await _create_host("R2_2Host")
	var eb := _eb()
	var am := _am()
	var enemy := _spawn_test_enemy(host, Vector2.ZERO, true, 5000.0)
	await _step_frames(2)

	var strike_dmgs: Array[float] = []
	var on_dmg := func(_pos: Vector2, amt: float, is_l: bool, _icd: bool) -> void:
		if is_l:
			strike_dmgs.append(amt)
	eb.connect("enemy_damaged", on_dmg)

	am.call("reset_state", true)
	var lz_script := load(LIGHTNING_ZONE_SCRIPT_PATH) as Script
	var zone := lz_script.new() as Node2D
	var poly := PackedVector2Array([
		Vector2(-80, -80), Vector2(80, -80), Vector2(80, 80), Vector2(-80, 80)
	])
	# 4 次落雷：t=0.0, t=0.30, t=0.60, t=0.90 (duration=1.0 -> 第4道满足 _elapsed + 0.30 >= 0.92 成为压轴重雷)
	zone.call("setup", poly, 0.92, 0.92, "PERFECT", 2.0, 1.0, 0.30)
	host.add_child(zone)

	# Strike 1 在 _ready 立即执行
	_assert(strike_dmgs.size() == 1, "R2.2: 第 1 道天雷在 _ready 触发")
	_assert(int(am.call("get_play_count", "thunder_crack")) == 0, "R2.2: 第 1 道天雷不播 thunder_crack")

	# Strike 2 (t = 0.30)
	_step_subtree(zone, 0.30, 0.05)
	_assert(strike_dmgs.size() == 2, "R2.2: 第 2 道天雷触发")
	_assert(int(am.call("get_play_count", "thunder_crack")) == 1, "R2.2: 第 2 道天雷播放 thunder_crack")
	var pitch_2 := float(am.call("get_last_played_sfx").get("pitch", 0.0))

	# Strike 3 (t = 0.60)
	_step_subtree(zone, 0.30, 0.05)
	_assert(strike_dmgs.size() == 3, "R2.2: 第 3 道天雷触发")
	_assert(int(am.call("get_play_count", "thunder_crack")) == 2, "R2.2: 第 3 道天雷播放 thunder_crack")
	var pitch_3 := float(am.call("get_last_played_sfx").get("pitch", 0.0))
	_assert(pitch_3 > pitch_2, "R2.2: 第 3 道 thunder_crack 音调高于第 2 道 (p2=%.3f, p3=%.3f)" % [pitch_2, pitch_3])

	# Strike 4 (t = 0.90 -> 末道收束重击)
	_step_subtree(zone, 0.30, 0.05)
	_assert(strike_dmgs.size() == 4, "R2.2: 第 4 道压轴重雷触发")
	_assert(int(am.call("get_play_count", "thunder_finisher")) == 1, "R2.2: 末道天雷播放 thunder_finisher")
	_assert(strike_dmgs[3] >= strike_dmgs[2] * 1.30, "R2.2: 末道天雷造成约 1.35x 收束重击伤害 (s3=%.2f, s4=%.2f)" % [strike_dmgs[2], strike_dmgs[3]])

	eb.disconnect("enemy_damaged", on_dmg)
	var hc := enemy.get_node_or_null("HealthComponent")
	_assert(hc != null, "R2.2: TestEnemy 仍存活")
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# R2.3: 20 层满导电降抗「感抗击穿」破防高光
# ------------------------------------------------------------------------------
func _test_r2_3_shock_overcap_breakdown() -> void:
	print("[R2.3] 验证 HealthComponent 20 层感抗击穿信号、飘字提示与 15%% 放大金紫字效...")
	var host := await _create_host("R2_3Host")
	var eb := _eb()
	var am := _am()

	var overcap_events := {"n": 0}
	var on_overcap := func(_pos: Vector2, _node: Node) -> void:
		overcap_events["n"] = int(overcap_events["n"]) + 1
	eb.connect("shock_overcapped", on_overcap)

	var enemy := _spawn_test_enemy(host, Vector2(120, 0), true, 5000.0)
	await _step_frames(2)
	var hc := enemy.get_node_or_null("HealthComponent")
	_assert(hc != null, "R2.3: TestEnemy 包含 HealthComponent")

	am.call("reset_state", true)
	hc.call("apply_electro_damage", 10.0, 19, false, false)
	_assert(int(overcap_events["n"]) == 0, "R2.3: 19 层时未触发 shock_overcapped")

	# 叠满 20 层
	var max_shock_seen := {"val": false}
	var on_dmg := func(_pos: Vector2, _amt: float, _is_l: bool, _icd: bool) -> void:
		max_shock_seen["val"] = bool(eb.get("_next_damage_is_max_shock"))
	eb.connect("enemy_damaged", on_dmg)

	hc.call("apply_electro_damage", 10.0, 1, false, false)
	_assert(int(overcap_events["n"]) == 1, "R2.3: 首次叠满 20 层触发 shock_overcapped 一次")
	_assert(int(am.call("get_play_count", "shock_overcap")) == 1, "R2.3: 触发 shock_overcap 音效")
	_assert(bool(max_shock_seen["val"]) == true, "R2.3: 满层伤害发射前 _next_damage_is_max_shock == true")
	_assert(bool(eb.get("_next_damage_is_max_shock")) == false, "R2.3: 发射后立即复位 _next_damage_is_max_shock == false")

	# 再次满层受击不重复触发 shock_overcapped
	hc.call("apply_electro_damage", 10.0, 2, false, false)
	_assert(int(overcap_events["n"]) == 1, "R2.3: 持续满层受击不重复触发 shock_overcapped")

	# 验证 DamagePopup 对 is_max_shock 的 +15% 字号放大 (14->16, 16->18, 22->25) 与金紫着色
	var dp_script := load(DAMAGE_POPUP_SCRIPT_PATH) as Script
	var p_norm := dp_script.new() as Node2D
	host.add_child(p_norm)
	p_norm.call("setup", Vector2(0, 0), 25.0, false, false, true)
	_assert(int(p_norm.get("_applied_font_size")) == 16, "R2.3: 满层普通伤害字号放大至 16 (+15%%)")

	var p_icd := dp_script.new() as Node2D
	host.add_child(p_icd)
	p_icd.call("setup", Vector2(0, 0), 25.0, false, true, true)
	_assert(int(p_icd.get("_applied_font_size")) == 18, "R2.3: 满层 ICD 伤害字号放大至 18 (+15%%)")

	var p_bolt := dp_script.new() as Node2D
	host.add_child(p_bolt)
	p_bolt.call("setup", Vector2(0, 0), 80.0, true, false, true)
	_assert(int(p_bolt.get("_applied_font_size")) == 25, "R2.3: 满层天雷伤害字号放大至 25 (+15%%)")
	_assert((p_bolt.get("_applied_color") as Color).r > 0.95 and (p_bolt.get("_applied_color") as Color).g > 0.75, "R2.3: 满层天雷飘字切换为亮金紫配色")

	eb.disconnect("enemy_damaged", on_dmg)
	eb.disconnect("shock_overcapped", on_overcap)
	await _cleanup_host(host)

	# 在真实 DungeonRoom 中验证 shock_overcapped 生成「感抗击穿!」飘字
	_reset_global_state(true)
	_gm().call("start_new_run", 1, false)
	for _f in range(4):
		await process_frame
	await physics_frame
	var room := current_scene
	_assert(room != null and room.name == "DungeonRoom", "R2.3: 加载真实 DungeonRoom 验证感抗击穿飘字")
	if room != null:
		_eb().emit_signal("shock_overcapped", Vector2(50, 50), null)
		await _step_frames(1)
		var found_popup := false
		for ch in room.get_children():
			if ch.get_script() == dp_script:
				var lbl := ch.get("_label") as Label
				if lbl != null and lbl.visible and lbl.text == "感抗击穿!":
					found_popup = true
					break
		_assert(found_popup, "R2.3: DungeonRoom 收到 shock_overcapped 后生成「感抗击穿!」飘字")
	await _cleanup_current_scene()


# ------------------------------------------------------------------------------
# R2.4: 多电珠缠绕 0.08s 麻痹顿挫与剪线者 0.14s 咬线反杀博弈
# ------------------------------------------------------------------------------
func _test_r2_4_multi_bead_paralysis_and_cutter_counter() -> void:
	print("[R2.4] 验证多电珠 (>=3) 0.08s 麻痹顿挫与剪线者 0.14s BiteWarn 反杀/反拉博弈...")
	var host := await _create_host("R2_4Host")
	var eb := _eb()
	var am := _am()

	# 1. BaseEnemy 多电珠麻痹顿挫
	var swarmer := _spawn_enemy_by_id(host, "swarmer", Vector2.ZERO)
	await _step_frames(2)
	swarmer.call("apply_rope_tick", 10.0, 2)
	_assert_approx(float(swarmer.get("_electro_stun_timer")), 0.0, 0.001, "R2.4: hit_nodes == 2 不触发电流麻痹")

	swarmer.call("apply_rope_tick", 10.0, 3)
	_assert(float(swarmer.get("_electro_stun_timer")) >= 0.075, "R2.4: hit_nodes >= 3 触发 >=0.08s 电流麻痹 (_electro_stun_timer=%.3f)" % float(swarmer.get("_electro_stun_timer")))
	swarmer.call("apply_movement_and_knockback", Vector2(200.0, 0.0), false)
	_assert_approx((swarmer.get("velocity") as Vector2).length(), 0.0, 0.1, "R2.4: 麻痹期间移动速度被冻结为 0")
	_step_subtree(swarmer, 0.10, 0.05)
	swarmer.call("apply_movement_and_knockback", Vector2(200.0, 0.0), false)
	_assert((swarmer.get("velocity") as Vector2).length() > 150.0, "R2.4: 0.08s 麻痹结束后恢复正常移动")
	swarmer.queue_free()
	await _step_frames(1)

	# 2. CutterEnemy 0.14s BiteWarn + Counter A (闭合反杀) & Counter B (冲刺拉开反拉)
	var player := _spawn_player(host, Vector2.ZERO)
	var rope := player.get_node_or_null("ArcRopeSystem") as Node2D
	rope.set("hold_mode", true)
	await _step_frames(2)

	var broken_tags: Array[String] = []
	var on_broken := func(_pos: Vector2, _node: Node, tag: String) -> void:
		broken_tags.append(tag)
	eb.connect("shield_broken", on_broken)

	# 铺设一段多节点雷绳
	_send_action("rope_hold", true)
	for i in range(5):
		player.global_position = Vector2(float(i) * 45.0, 0.0)
		_step_subtree(player, 0.05, 0.05)
	var arc_nodes: Array = rope.get("arc_nodes")
	_assert(bool(rope.call("is_rope_active")) and arc_nodes.size() >= 4, "R2.4: 铺设多节点雷绳供剪线者拦截")

	var mid_node: Vector2 = arc_nodes[arc_nodes.size() / 2]
	var cutter := _spawn_enemy_by_id(host, "cutter", mid_node + Vector2(0.0, 12.0))
	await _step_frames(1)

	am.call("reset_state", true)
	_step_subtree(cutter, 0.04, 0.02)
	_step_subtree(cutter, 0.04, 0.02)
	_assert(bool(cutter.get("is_biting_rope")) == true, "R2.4: CutterEnemy 触线进入 0.14s BiteWarn 窗口 (is_biting_rope == true)")
	_assert(bool(rope.call("is_rope_active")) == true, "R2.4: 预警窗口期内雷绳尚未被切断")
	_assert(int(am.call("get_play_count", "cutter_spark")) == 1, "R2.4: 进入 BiteWarn 播放 cutter_spark 音效")

	# Counter A: 窗口内闭合回路反杀
	var cutter_hc := cutter.get_node_or_null("HealthComponent")
	var hp_before_counter := float(cutter_hc.get("current_health"))
	var loop_poly := PackedVector2Array([
		cutter.global_position + Vector2(-50, -50),
		cutter.global_position + Vector2(50, -50),
		cutter.global_position + Vector2(50, 50),
		cutter.global_position + Vector2(-50, 50),
	])
	eb.emit_signal("loop_triggered", loop_poly, 0.85, 0.85, 1.0, "GREAT", 1.5, 0.8)
	_step_subtree(cutter, 0.02, 0.02)
	_assert(bool(cutter.get("is_blade_broken")) == true, "R2.4 Counter A: 闭合反杀置位 is_blade_broken == true")
	_assert(bool(cutter.get("is_biting_rope")) == false and bool(rope.call("is_rope_active")) == true, "R2.4 Counter A: 反杀取消切线，雷绳保持激活")
	_assert(float(cutter_hc.get("current_health")) < hp_before_counter - 60.0, "R2.4 Counter A: 触发破刃额外爆伤")
	_assert(broken_tags.has("cutter_counter"), "R2.4 Counter A: 发射 shield_broken(..., 'cutter_counter')")

	# 等待 Recover 结束回到 Chase，再测试 Counter B (无敌冲刺拉开)
	_step_subtree(cutter, 1.7, 0.1)
	_assert(bool(cutter.get("is_blade_broken")) == false, "R2.4: Recover 结束后重置 is_blade_broken")
	arc_nodes = rope.get("arc_nodes")
	mid_node = arc_nodes[arc_nodes.size() / 2]
	cutter.global_position = mid_node + Vector2(0.0, 12.0)
	_step_subtree(cutter, 0.04, 0.02)
	_step_subtree(cutter, 0.04, 0.02)
	_assert(bool(cutter.get("is_biting_rope")) == true, "R2.4 Counter B: 再次进入 BiteWarn 窗口")

	var hp_before_yank := float(cutter_hc.get("current_health"))
	player.set("is_invulnerable", true)
	player.global_position = Vector2(900.0, 900.0)
	rope.call("clear_rope")
	_step_subtree(cutter, 0.02, 0.02)
	_assert(bool(cutter.get("is_blade_broken")) == true, "R2.4 Counter B: 无敌冲刺拉开后触发破刃反拉")
	_assert(float(cutter_hc.get("current_health")) < hp_before_yank - 40.0, "R2.4 Counter B: 破刃反拉造成额外爆伤")
	_assert(broken_tags.has("cutter_yank"), "R2.4 Counter B: 发射 shield_broken(..., 'cutter_yank')")

	_send_action("rope_hold", false)
	eb.disconnect("shield_broken", on_broken)
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# R2.5: 程序化双轨无缝 LOOP_FORWARD 环境脉冲与动态混音/压暗
# ------------------------------------------------------------------------------
func _test_r2_5_procedural_ambient_loops() -> void:
	print("[R2.5] 验证程序化双轨无缝 LOOP_FORWARD 环境脉冲、Voice_0..13 索引与动态混音/压暗...")
	var synth := load(AUDIO_SFX_SYNTH_PATH) as Script
	var ambient: Dictionary = synth.call("build_ambient_loops")
	_assert(ambient.has("ambient_explore") and ambient.has("ambient_intense"), "R2.5: build_ambient_loops() 返回双轨 WAV")

	for key in ["ambient_explore", "ambient_intense"]:
		var wav := ambient.get(key) as AudioStreamWAV
		_assert(wav != null, "R2.5: %s 为有效 AudioStreamWAV" % key)
		if wav != null:
			_assert(wav.format == AudioStreamWAV.FORMAT_16_BITS, "R2.5: %s 为 16-bit PCM" % key)
			_assert(wav.mix_rate == 22050, "R2.5: %s 采样率为 22050 Hz" % key)
			_assert(wav.stereo == false, "R2.5: %s 为单声道" % key)
			_assert(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "R2.5: %s loop_mode == LOOP_FORWARD" % key)
			_assert(wav.loop_begin == 0 and wav.loop_end == 88200, "R2.5: %s loop_begin=0, loop_end=88200 (4s)" % key)
			_assert(wav.data.size() == 88200 * 2, "R2.5: %s PCM 字节长度为 176400" % key)
			# 验证首尾采样衔接无明显跳变/归零断崖
			var s0 := wav.data.decode_s16(0)
			var s_last := wav.data.decode_s16(wav.data.size() - 2)
			_assert(absi(s0 - s_last) < 2500, "R2.5: %s 首尾采样无缝衔接 (s0=%d, s_last=%d)" % [key, s0, s_last])

	var am := _am()
	var gm := _gm()
	var eb := _eb()
	am.call("reset_state", true)

	# 严格保持 Voice_0..13 在子索引 0..13
	var voice_order_ok := am.get_child_count() >= 15
	for i in range(14):
		if i >= am.get_child_count() or am.get_child(i).name != "Voice_%d" % i:
			voice_order_ok = false
			break
	_assert(voice_order_ok, "R2.5: Voice_0..13 严格位于 AudioManager 子节点索引 0..13")
	_assert(am.get_node_or_null("AmbientLoopContainer") != null, "R2.5: AmbientLoopContainer 挂载于语音池之后")

	# 敌群与 Boss P2 推高混音强度，且不污染 SFX play_count
	var sfx_before := int(am.call("get_play_count", ""))
	var host := await _create_host("R2_5Host")
	gm.call("set_game_state", 1) # PLAYING
	for i in range(6):
		_spawn_test_enemy(host, Vector2(float(i) * 40.0, 0.0), true, 500.0)
	await _step_frames(2)
	am.call("advance_timers", 1.2)
	var mid_intensity := float(am.call("get_ambient_intensity"))
	_assert(mid_intensity > 0.25, "R2.5: 场上敌群推高环境脉冲混音强度 (intensity=%.3f)" % mid_intensity)

	eb.emit_signal("boss_health_changed", 450.0, 1000.0, 0)
	_assert(bool(am.call("is_boss_phase2_active")) == true, "R2.5: Boss 血量 <= 50%% 激活二阶段环境状态")
	am.call("advance_timers", 1.5)
	var p2_intensity := float(am.call("get_ambient_intensity"))
	_assert(p2_intensity >= 0.85, "R2.5: Boss 二阶段将环境心跳强度推至 >= 0.85 (intensity=%.3f)" % p2_intensity)

	# 选卡与暂停自动压暗 -12 dB
	gm.call("set_game_state", 2) # DRAFTING
	am.call("advance_timers", 1.0)
	_assert(float(am.call("get_ambient_duck_db")) <= -11.5, "R2.5: DRAFTING 状态自动压暗至 -12 dB (duck=%.2f)" % float(am.call("get_ambient_duck_db")))

	gm.call("set_game_state", 1) # PLAYING
	gm.set("is_paused", true)
	am.call("advance_timers", 1.0)
	_assert(float(am.call("get_ambient_duck_db")) <= -11.5, "R2.5: PAUSED 状态自动压暗至 -12 dB (duck=%.2f)" % float(am.call("get_ambient_duck_db")))

	gm.set("is_paused", false)
	am.call("advance_timers", 1.0)
	_assert(float(am.call("get_ambient_duck_db")) > -1.0, "R2.5: 恢复 PLAYING 后解除压暗")
	_assert(int(am.call("get_play_count", "")) == sfx_before, "R2.5: 环境音混音与压暗不污染 SFX _total_play_count")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# R3.1 ~ R3.4: 视觉实体状态化、多桩连线、自建桩铆钉/提示、抛物线飘字与地板染色脉冲
# ------------------------------------------------------------------------------
func _test_r3_visuals_and_shader_pulse() -> void:
	print("[R3.1-R3.4] 验证主角披风/导电环/烟泡、闭合连线、自建桩铆钉/替换/配对、抛物线飘字与地板染色脉冲...")
	var host := await _create_host("R3Host")
	var player := _spawn_player(host, Vector2.ZERO)
	await _step_frames(2)

	# R3.1: 动态披风 4 点 + 背脊导电环 + 过热烟泡
	var cape_nodes: Array = player.get("_cape_nodes")
	_assert(cape_nodes.size() == 4, "R3.1: Player 维护 4 点动态披风坐标 (_cape_nodes.size() == 4)")
	var rope := player.get_node_or_null("ArcRopeSystem") as Node2D
	var caster := player.get_node_or_null("PylonCaster")

	_send_action("rope_hold", true)
	_step_subtree(player, 0.10, 0.05)
	_assert(bool(player.get("_spine_ring_active")) == true, "R3.1: 拖线期间激活背脊奥术导电环")
	var fill_short := float(player.get("_spine_ring_fill"))
	for i in range(1, 6):
		player.global_position = Vector2(float(i) * 100.0, 0.0)
		_step_subtree(player, 0.05, 0.05)
	var fill_long := float(player.get("_spine_ring_fill"))
	_assert(fill_long > fill_short, "R3.1: 线长接近上限时 _spine_ring_fill 递增以渐变颜色 (%.3f -> %.3f)" % [fill_short, fill_long])

	rope.call("cut_rope", 1.0)
	_step_subtree(player, 0.05, 0.05)
	var puffs: Array = player.get("_overheat_puffs")
	var active_puffs := 0
	for puff in puffs:
		if bool(puff.get("active", false)):
			active_puffs += 1
	_assert(active_puffs >= 2, "R3.1: 断线过热期间激活 >= 2 颗短路烟泡 (active=%d)" % active_puffs)
	_send_action("rope_hold", false)

	# R3.2: LightningZone.configure_closure_fx() 与 OK 等级多桩共鸣束重绘保活
	var lz_script := load(LIGHTNING_ZONE_SCRIPT_PATH) as Script
	var zone := lz_script.new() as Node2D
	var poly := PackedVector2Array([
		Vector2(-90, -90), Vector2(90, -90), Vector2(90, 90), Vector2(-90, 90)
	])
	var p_positions: Array[Vector2] = [Vector2(-40, 0), Vector2(40, 0)]
	zone.call("setup", poly, 0.65, 0.72, "OK", 1.0, 0.6, 0.5)
	zone.set("enclosed_pylon_count", 2)
	zone.call("configure_closure_fx", true, Vector2(90, 0), Vector2(90, 40), p_positions)
	host.add_child(zone)
	_assert(bool(zone.get("_has_closure_gap")) == true and (zone.get("_enclosed_pylon_positions") as Array).size() == 2, "R3.2: configure_closure_fx 正确写入缺口弧与入阵桩位置")
	_step_subtree(zone, 0.25, 0.05)
	_assert(bool(zone.get("_had_canvas_draw")) == true, "R3.2: OK 等级含 >=2 桩闭合时在 0.45s 内保持共鸣束重绘 (_had_canvas_draw == true)")
	zone.queue_free()

	# R3.3: 自建桩上限替换标记 (is_marked_for_replace) 与首桩配对波纹 (is_pair_preview)
	player.global_position = Vector2.ZERO
	caster.set("cooldown_timer", 0.0)
	var p1 := caster.call("try_cast_pylon") as Node2D
	caster.set("cooldown_timer", 0.0)
	player.global_position = Vector2(180, 0)
	var p2 := caster.call("try_cast_pylon") as Node2D
	caster.set("cooldown_timer", 0.0)
	player.global_position = Vector2(360, 0)
	var p3 := caster.call("try_cast_pylon") as Node2D
	var placed: Array = caster.get("placed_pylons")
	_assert(p1 != null and p2 != null and p3 != null and placed.size() == 3, "R3.3: 铸造第 3 根自建桩达到上限")
	_assert(p1 != null and bool(p1.get("is_marked_for_replace")) == true and bool(p2.get("is_marked_for_replace")) == false and bool(p3.get("is_marked_for_replace")) == false, "R3.3: 满 3 根时仅最旧桩标记 is_marked_for_replace == true")

	rope.set("_overheat_timer", 0.0)
	player.global_position = p1.global_position
	_send_action("rope_hold", true)
	_step_subtree(player, 0.05, 0.05)
	_assert(bool(p2.get("is_pair_preview")) == true and bool(p1.get("is_pair_preview")) == false, "R3.3: 挂上首桩 p1 时可配对邻桩 p2 亮起 is_pair_preview")
	_send_action("rope_hold", false)
	_step_subtree(player, 0.05, 0.05)
	_assert(bool(p2.get("is_pair_preview")) == false, "R3.3: 收线后清除 is_pair_preview")

	# R3.4 (Part A): DamagePopup 重击抛物线弹射与池化复位
	var dp_script := load(DAMAGE_POPUP_SCRIPT_PATH) as Script
	var dp_heavy := dp_script.new() as Node2D
	host.add_child(dp_heavy)
	dp_heavy.call("setup", Vector2(100, 100), 120.0, true, false)
	_assert(bool(dp_heavy.get("_use_parabolic")) == true and (dp_heavy.get("_vel") as Vector2).y < -100.0 and float(dp_heavy.get("_gravity")) > 300.0, "R3.4: 天雷重击飘字启用抛物线弹射")
	var dp_react := dp_script.new() as Node2D
	host.add_child(dp_react)
	dp_react.call("setup_reaction", Vector2(100, 100), "overload", Color.ORANGE, false)
	_assert(bool(dp_react.get("_use_parabolic")) == true, "R3.4: 重反应飘字 (overload) 启用抛物线弹射")
	dp_heavy.call("reset_for_pool")
	_assert(bool(dp_heavy.get("_use_parabolic")) == false and (dp_heavy.get("_vel") as Vector2) == Vector2.ZERO and float(dp_heavy.get("_gravity")) == 0.0, "R3.4: reset_for_pool() 清零抛物线状态")

	await _cleanup_host(host)

	# R3.4 (Part B): DungeonRoom & Stage1Arena 石砖地板 pulse_color 动态染色与 Boss 二阶段 tension_level == 0.95
	for scene_path in [DUNGEON_ROOM_SCENE_PATH, STAGE1_ARENA_SCENE_PATH]:
		_reset_global_state(true)
		var packed := load(scene_path) as PackedScene
		var scene := packed.instantiate() as Node2D
		root.add_child(scene)
		current_scene = scene
		await _step_frames(3)

		var world_env := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
		_assert(world_env != null and world_env.environment != null and world_env.environment.glow_enabled == false, "R3.4 (%s): 全局 Bloom (glow_enabled) 保持禁用" % scene.name)

		var backdrop := scene.get_node_or_null("GridBackdrop") as ColorRect
		var mat := backdrop.material as ShaderMaterial if backdrop != null else null
		_assert(mat != null, "R3.4 (%s): GridBackdrop 绑定 ShaderMaterial" % scene.name)
		if mat != null:
			var def_col := mat.get_shader_parameter("pulse_color") as Color
			# PERFECT 落雷染色
			_eb().emit_signal("loop_triggered", PackedVector2Array([Vector2.ZERO, Vector2(60, 0), Vector2(0, 60)]), 0.95, 0.95, 1.0, "PERFECT", 2.0, 1.0)
			var perf_col := mat.get_shader_parameter("pulse_color") as Color
			_assert(perf_col.is_equal_approx(Color(0.86, 0.66, 0.98, 1.0)), "R3.4 (%s): PERFECT 落雷传入亮紫金色 pulse_color" % scene.name)

			# GREAT 落雷染色
			_eb().emit_signal("loop_triggered", PackedVector2Array([Vector2.ZERO, Vector2(60, 0), Vector2(0, 60)]), 0.78, 0.78, 1.0, "GREAT", 1.4, 1.0)
			var great_col := mat.get_shader_parameter("pulse_color") as Color
			_assert(great_col.is_equal_approx(Color(0.36, 0.88, 1.0, 1.0)), "R3.4 (%s): GREAT 落雷传入清冽电青色 pulse_color" % scene.name)

			# 普通落雷复原默认暖石色
			_eb().emit_signal("loop_triggered", PackedVector2Array([Vector2.ZERO, Vector2(60, 0), Vector2(0, 60)]), 0.65, 0.65, 1.0, "OK", 1.0, 0.6)
			var ok_col := mat.get_shader_parameter("pulse_color") as Color
			_assert(ok_col.is_equal_approx(def_col), "R3.4 (%s): 普通脉冲将 pulse_color 恢复默认暖石色" % scene.name)

			# Boss 二阶段 tension_level == 0.95 + 猩红脉动色
			_eb().emit_signal("boss_spawned", null, "TestBoss", 1000.0)
			_eb().emit_signal("boss_health_changed", 450.0, 1000.0, 0)
			var p2_tension := float(mat.get_shader_parameter("tension_level"))
			var p2_col := mat.get_shader_parameter("pulse_color") as Color
			_assert_approx(p2_tension, 0.95, 0.005, "R3.4 (%s): Boss 二阶段将 tension_level 推至 0.95" % scene.name)
			_assert(p2_col.is_equal_approx(Color(0.92, 0.28, 0.46, 1.0)), "R3.4 (%s): Boss 二阶段传入猩红 pulse_color" % scene.name)

			scene.call("_reset_visual_feedback")
			_assert((mat.get_shader_parameter("pulse_color") as Color).is_equal_approx(def_col), "R3.4 (%s): _reset_visual_feedback() 恢复默认 pulse_color" % scene.name)

		await _cleanup_current_scene()


# ------------------------------------------------------------------------------
# R4 Audit 回归：180°折返无侧漂、披风不穿脸不畸变、压轴震屏曲线、不断线冲刺反拉与飘字高点悬停
# ------------------------------------------------------------------------------
func _test_r4_audit_rework_regressions() -> void:
	print("[R4-Audit] 验证视觉与手感重做专项回归断言...")
	var host := await _create_host("R4AuditHost")
	var eb := _eb()
	var player := _spawn_player(host, Vector2.ZERO)
	await _step_frames(2)

	# 1. 180° 急折返直线制动，绝无侧漂 (abs(vel.y) < 0.5)
	_send_action("move_right", true)
	_step_subtree(player, 0.06, 0.02)
	_send_action("move_right", false)
	_send_action("move_left", true)
	var max_lat_drift := 0.0
	for _step in range(5):
		_step_subtree(player, 0.015, 0.015)
		max_lat_drift = maxf(max_lat_drift, absf((player.get("velocity") as Vector2).y))
	_send_action("move_left", false)
	_assert(max_lat_drift < 0.5, "R4-Audit: 180° 急折返零侧漂 (max_lat_drift=%.3f)" % max_lat_drift)
	_assert((player.get("velocity") as Vector2).x < -200.0, "R4-Audit: 180° 折返迅速转为向左满速")

	# 2. 披风 180° 转身后自动绕回背后（绝不穿脸），且冲刺期间 CapeVisual 保持等比无畸变
	player.set("_facing_dir", Vector2.RIGHT)
	_step_subtree(player, 0.30, 0.03)
	var cape_nodes: Array = player.get("_cape_nodes")
	var tail_vec := (cape_nodes[cape_nodes.size() - 1] as Vector2) - player.global_position
	_assert(tail_vec.dot(Vector2.RIGHT) < 0.0, "R4-Audit: 180° 转身后披风尾端自然绕回骑士背后 (dot=%.2f)" % tail_vec.dot(Vector2.RIGHT))

	var cape_vis := player.get_node_or_null("CapeVisual") as Node2D
	_assert(cape_vis != null, "R4-Audit: Player 包含独立 CapeVisual 节点避免冲刺非等比畸变")
	_send_action("dash", true)
	await _step_frames(1)
	_send_action("dash", false)
	_step_subtree(player, 0.02, 0.02)
	if cape_vis != null:
		_assert(cape_vis.scale.is_equal_approx(Vector2.ONE) and absf(cape_vis.rotation) < 0.001, "R4-Audit: 冲刺拉伸期间 CapeVisual 保持 scale=(1,1), rot=0")

	# 3. 暂停清理 PylonCaster 缓冲
	var caster := player.get_node_or_null("PylonCaster")
	if caster != null:
		caster.set("_cast_buffer_timer", 0.14)
		eb.emit_signal("pause_toggled", true)
		_assert_approx(float(caster.get("_cast_buffer_timer")), 0.0, 0.001, "R4-Audit: 暂停时清零 PylonCaster 预输入缓冲")
		eb.emit_signal("pause_toggled", false)

	# 4. LightningZone 分形缺口电弧、真实元素色共鸣束与渐强震屏曲线（中段轻震 < 首击 < 压轴重雷）
	var shakes: Array[float] = []
	var on_shake := func(power: float, _dur: float) -> void:
		shakes.append(power)
	eb.connect("camera_shake_requested", on_shake)
	var lz_script := load(LIGHTNING_ZONE_SCRIPT_PATH) as Script
	var zone := lz_script.new() as Node2D
	var poly := PackedVector2Array([Vector2(-80, -80), Vector2(80, -80), Vector2(80, 80), Vector2(-80, 80)])
	var p_pos: Array[Vector2] = [Vector2(-40, 0), Vector2(40, 0)]
	var p_elems: Array[int] = [ELEM["PYRO"], ELEM["HYDRO"]]
	zone.call("setup", poly, 0.92, 0.92, "PERFECT", 2.0, 1.0, 0.30)
	zone.set("enclosed_pylon_count", 2)
	zone.call("configure_closure_fx", true, Vector2(80, 0), Vector2(80, 50), p_pos, p_elems)
	host.add_child(zone)
	_assert((zone.get("_closure_gap_arc_pts") as PackedVector2Array).size() >= 3, "R4-Audit: 闭环缺口生成分形电弧折线")
	_assert((zone.get("_enclosed_pylon_elements") as Array).size() == 2, "R4-Audit: 多桩共鸣束保存各入阵桩真实元素属性")
	_step_subtree(zone, 0.90, 0.05)
	_assert(shakes.size() >= 4 and shakes[1] < shakes[0] and shakes[shakes.size() - 1] > shakes[0], "R4-Audit: 落雷震屏呈 首击→轻中段→最强压轴 曲线 (%s)" % [str(shakes)])
	eb.disconnect("camera_shake_requested", on_shake)
	zone.queue_free()

	# 5. CutterEnemy 不断线相位冲刺拉开即可触发破刃反拉 (Counter B)
	_step_subtree(player, 0.8, 0.05)
	var rope := player.get_node_or_null("ArcRopeSystem") as Node2D
	rope.set("hold_mode", true)
	player.global_position = Vector2.ZERO
	_send_action("rope_hold", true)
	for i in range(5):
		player.global_position = Vector2(float(i) * 45.0, 0.0)
		_step_subtree(player, 0.05, 0.05)
	var arc_nodes: Array = rope.get("arc_nodes")
	var mid_node: Vector2 = arc_nodes[arc_nodes.size() / 2]
	var cutter := _spawn_enemy_by_id(host, "cutter", mid_node + Vector2(0.0, 12.0))
	await _step_frames(1)
	_step_subtree(cutter, 0.04, 0.02)
	_step_subtree(cutter, 0.04, 0.02)
	_assert(bool(cutter.get("is_biting_rope")) == true, "R4-Audit: Cutter 进入 BiteWarn 窗口")
	player.set("is_invulnerable", true)
	player.global_position += Vector2(65.0, 0.0) # 保持雷绳激活，仅冲刺拉开 >=42px
	_step_subtree(cutter, 0.02, 0.02)
	_assert(bool(cutter.get("is_blade_broken")) == true and bool(rope.call("is_rope_active")) == true, "R4-Audit: 不断线冲刺拉开即触发破刃反拉且保住雷绳")
	_send_action("rope_hold", false)

	# 6. DamagePopup 重击抛物线确保横向发散且全程不跌落至起点下方
	var dp_script := load(DAMAGE_POPUP_SCRIPT_PATH) as Script
	var dp := dp_script.new() as Node2D
	host.add_child(dp)
	dp.call("setup_lunar", Vector2(200, 200), 180.0, true)
	var start_y := dp.position.y
	var vx0 := absf((dp.get("_vel") as Vector2).x)
	_assert(vx0 >= 32.0, "R4-Audit: 重击抛物线保证明显横向发散 (|vx|=%.1f)" % vx0)
	_step_subtree(dp, 0.70, 0.05)
	_assert(dp.position.y < start_y, "R4-Audit: 月感电暴击 0.70s 后仍悬停于起点上方 (y=%.1f < %.1f)" % [dp.position.y, start_y])

	await _cleanup_host(host)

	# 7. DungeonRoom 收到 cutter_counter 的 shield_broken 时不误弹「护盾击破!」
	_reset_global_state(true)
	_gm().call("start_new_run", 1, false)
	for _f in range(4):
		await process_frame
	await physics_frame
	var room := current_scene
	if room != null:
		_eb().emit_signal("shield_broken", Vector2(80, 80), null, "cutter_counter")
		await _step_frames(1)
		var spurious_shield_popup := false
		for ch in room.get_children():
			if ch.get_script() == dp_script:
				var lbl := ch.get("_label") as Label
				if lbl != null and lbl.visible and lbl.text == "护盾击破!":
					spurious_shield_popup = true
					break
		_assert(not spurious_shield_popup, "R4-Audit: cutter_counter 不在无盾剪线者头上误弹「护盾击破!」")
	await _cleanup_current_scene()


# ------------------------------------------------------------------------------
# R5: 爆发震屏舒适上限、震屏倍率调节、自定义按键与持久化/UI 同步回归验收
# ------------------------------------------------------------------------------
func _test_r5_shake_and_keybind_customization() -> void:
	print("[R5] 验证爆发震屏受控幅值、震屏倍率开关、自定义按键冲突处理、持久化与 UI 同步...")
	var gm := _gm()
	var host := await _create_host("R5Host")

	# 1. CameraDirector 爆发震屏与后坐力总幅值受控（不再叠出 30px+ 剧烈抖动），且响应 screen_shake_scale
	var cam := Camera2D.new()
	host.add_child(cam)
	var cam_dir_script := load("res://scenes/main/CameraDirector.gd") as Script
	var director: Variant = cam_dir_script.new()
	director.bind(cam, Vector2.ONE, Vector2(760.0, 430.0), false)

	gm.call("set_screen_shake_scale", 1.0)
	director.request_shake(12.0, 0.30, Vector2.RIGHT)
	director.on_impact_hitstop(Vector2.ZERO, 3, Vector2.RIGHT)
	var max_offset_100 := 0.0
	for _i in range(12):
		director.update(0.016, Vector2.ZERO, false)
		max_offset_100 = maxf(max_offset_100, cam.offset.length())
	_assert(
		max_offset_100 > 1.5 and max_offset_100 <= 7.85,
		"R5-Shake: 标准 100%% 爆发震屏+后坐力合力控制在舒适上限 <=7.8px (max=%.2f)" % max_offset_100
	)

	director.reset()
	gm.call("set_screen_shake_scale", 0.0)
	director.request_shake(12.0, 0.30, Vector2.RIGHT)
	director.on_impact_hitstop(Vector2.ZERO, 3, Vector2.RIGHT)
	director.update(0.016, Vector2.ZERO, false)
	_assert_approx(cam.offset.length(), 0.0, 0.001, "R5-Shake: 震屏强度 0%% 时相机偏移严格归零")
	gm.call("set_screen_shake_scale", 1.0)

	# 1b. 火桩爆炸镜头拉近控制在轻幅 <= 1.08x，且关闭 cinematic_zoom_enabled 时完全锁定 1.0x 视野
	var eb := _eb()
	var pyro_zoom_rec := {"zoom": 0.0}
	var on_pyro_cin := func(_p: Vector2, z: float, _ts: float, _d: float, _pr: int, _c: Color, label: String) -> void:
		if label == "核爆超载":
			pyro_zoom_rec["zoom"] = z
	eb.connect("cinematic_closeup_started", on_pyro_cin)
	gm.call("_clear_impact_and_cinematic", true)
	var pyro_p := (load(PYLON_SCENE_PATH) as PackedScene).instantiate() as Node2D
	pyro_p.call("setup", ELEM["PYRO"], true)
	host.add_child(pyro_p)
	await _step_frames(1)
	pyro_p.call("_trigger_ultimate_and_reset")
	eb.disconnect("cinematic_closeup_started", on_pyro_cin)
	_assert(
		float(pyro_zoom_rec["zoom"]) >= 1.02 and float(pyro_zoom_rec["zoom"]) <= 1.08,
		"R5-Closeup: 火桩核爆镜头拉近收窄至克制轻幅 <=1.08x (got=%.3f)" % float(pyro_zoom_rec["zoom"])
	)
	pyro_p.queue_free()
	gm.call("_clear_impact_and_cinematic", true)

	# 1c. 角色外观随装填元素桩同步切换颜色与环身特效，4 元素色调彼此区分
	var elem_player := _spawn_player(host, Vector2.ZERO)
	await _step_frames(1)
	var p_caster := elem_player.get_node_or_null("PylonCaster")
	_assert(p_caster != null, "R5-PlayerElem: Player 包含 PylonCaster")
	if p_caster != null:
		var cloak_colors: Array[Color] = []
		var expected_elems := [ELEM["PYRO"], ELEM["HYDRO"], ELEM["CRYO"], ELEM["DENDRO"]]
		for idx in range(4):
			p_caster.call("select_element_index", idx)
			_assert(int(elem_player.call("get_loaded_pylon_element")) == expected_elems[idx],
				"R5-PlayerElem: 切换至索引 %d 后角色装填元素同步" % idx)
			var pal: Dictionary = elem_player.call("_get_loaded_element_palette", expected_elems[idx])
			cloak_colors.append(pal["cloak"] as Color)
		_assert(
			not cloak_colors[0].is_equal_approx(cloak_colors[1])
			and not cloak_colors[1].is_equal_approx(cloak_colors[2])
			and not cloak_colors[2].is_equal_approx(cloak_colors[3]),
			"R5-PlayerElem: 火/水/冰/草四种装填状态角色主色清晰区分"
		)
		_assert(float(elem_player.get("_elem_switch_pulse")) > 0.5, "R5-PlayerElem: 切元素时触发轻量扩散提示脉冲")
	elem_player.queue_free()

	director.reset()
	gm.call("set_cinematic_zoom_enabled", false)
	director.on_cinematic_closeup(Vector2(200.0, 0.0), 1.24, 0.40)
	director.on_impact_hitstop(Vector2.ZERO, 3, Vector2.RIGHT)
	director.update(0.02, Vector2.ZERO, true)
	_assert_approx(float(director.get_effective_zoom_mult()), 1.0, 0.001, "R5-Closeup: 关闭爆发镜头拉近后缩放严格保持 1.0x")
	gm.call("set_cinematic_zoom_enabled", true)

	# 2. 自定义按键：主键/副键改键、保留键拒绝、冲突处理与清空副键
	gm.call("reset_keybinds_to_defaults")
	var ev_esc := InputEventKey.new()
	ev_esc.keycode = KEY_ESCAPE
	var res_esc: Dictionary = gm.call("rebind_action_slot", "dash", 0, ev_esc)
	_assert(not bool(res_esc.get("ok", true)), "R5-Keybind: 系统保留键 Esc 被拒绝绑定")

	var ev_f := InputEventKey.new()
	ev_f.keycode = KEY_F
	var res_f: Dictionary = gm.call("rebind_action_slot", "dash", 0, ev_f)
	_assert(bool(res_f.get("ok", false)) and str(gm.call("get_action_key_label", "dash", true)) == "F",
		"R5-Keybind: dash 主键成功改为 F (got='%s')" % str(gm.call("get_action_key_label", "dash", true)))

	var ev_rmb := InputEventMouseButton.new()
	ev_rmb.button_index = MOUSE_BUTTON_MIDDLE
	var res_mb: Dictionary = gm.call("rebind_action_slot", "cast_pylon", 1, ev_rmb)
	_assert(bool(res_mb.get("ok", false)), "R5-Keybind: cast_pylon 副键支持绑定鼠标中键")

	# 冲突测试：将 F (当前 dash 主键) 绑定到 wind_skill 主键，应自动移除/互换不产生双动作冲突
	var res_conflict: Dictionary = gm.call("rebind_action_slot", "wind_skill", 0, ev_f)
	_assert(bool(res_conflict.get("ok", false)) and str(gm.call("get_action_key_label", "wind_skill", true)) == "F",
		"R5-Keybind: 冲突改键成功将 F 分配给 wind_skill")
	var dash_has_f := false
	for ev in InputMap.action_get_events("dash"):
		if ev is InputEventKey and (ev as InputEventKey).keycode == KEY_F:
			dash_has_f = true
	_assert(not dash_has_f and InputMap.action_get_events("dash").size() >= 1,
		"R5-Keybind: 冲突解决后 dash 不再持有 F 且仍保留可用按键")

	# 3. 持久化读写往返验证（使用临时路径，不污染用户真实配置）
	var tmp_cfg_path := "user://test_r5_keybinds_tmp.cfg"
	gm.call("set_screen_shake_scale", 0.35)
	gm.call("set_hud_compact_mode", true)
	gm.call("set_master_volume_pref", 0.60)
	gm.call("save_user_settings", tmp_cfg_path, true)
	gm.call("reset_keybinds_to_defaults")
	gm.call("reset_gameplay_settings_to_defaults")
	gm.call("reset_audio_settings_to_defaults")
	_assert(str(gm.call("get_action_key_label", "wind_skill", true)) == "E", "R5-Keybind: 恢复默认后 wind_skill 回到 E")
	gm.call("_load_user_settings", tmp_cfg_path, true)
	_assert(str(gm.call("get_action_key_label", "wind_skill", true)) == "F", "R5-Keybind: 配置文件重新加载后恢复自定义键 F")
	_assert_approx(float(gm.get("screen_shake_scale")), 0.35, 0.005, "R5-Keybind: 配置文件重新加载后恢复震屏强度 0.35")
	_assert(bool(gm.get("hud_compact_mode")) == true, "R5-Settings: 配置文件重新加载后恢复 HUD 精简模式")
	_assert_approx(float(gm.get("master_volume_pref")), 0.60, 0.01, "R5-Settings: 配置文件重新加载后恢复主音量 0.60")
	if FileAccess.file_exists(tmp_cfg_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_cfg_path))
	gm.call("reset_keybinds_to_defaults")
	gm.call("reset_gameplay_settings_to_defaults")
	gm.call("reset_audio_settings_to_defaults")

	# 4. HUD 技能键帽实时同步 + KeybindSettingsModal 在 CanvasLayer 中严格居中且不越界 + 三标签切换
	var hud_packed := ResourceLoader.load("res://scenes/ui/HUD.tscn") as PackedScene
	var hud := hud_packed.instantiate()
	host.add_child(hud)
	await _step_frames(2)
	var ev_v := InputEventKey.new()
	ev_v.keycode = KEY_V
	gm.call("rebind_action_slot", "cast_pylon", 0, ev_v)
	await _step_frames(1)
	var slot_pylon: Control = hud.get("_slot_pylon")
	_assert(slot_pylon != null and str(slot_pylon.get("key_text")) == "V",
		"R5-UI: 改键后 HUD 插桩技能槽键帽实时同步为 V (got='%s')" % (str(slot_pylon.get("key_text")) if slot_pylon != null else "null"))
	var modal: Control = hud.get("_settings_modal")
	_assert(modal != null and not modal.visible, "R5-UI: HUD 挂载统一设置弹窗且默认隐藏")
	if modal != null:
		hud.call("open_keybind_settings")
		await _step_frames(2)
		var vp_rect := root.get_visible_rect()
		var card := modal.get("_card") as Control
		var card_rect := card.get_global_rect() if card != null else Rect2()
		_assert(modal.visible and modal.size.x >= vp_rect.size.x - 1.0 and modal.size.y >= vp_rect.size.y - 1.0,
			"R5-Layout: HUD 设置弹窗铺满视口而非 0x0 塌缩 (modal=%s, vp=%s)" % [str(modal.size), str(vp_rect.size)])
		_assert(
			card != null and card_rect.position.x >= 0.0 and card_rect.position.y >= 0.0
			and card_rect.end.x <= vp_rect.size.x + 1.0 and card_rect.end.y <= vp_rect.size.y + 1.0
			and card_rect.get_center().distance_to(vp_rect.size * 0.5) <= 2.5,
			"R5-Layout: HUD 设置弹窗卡片严格居中且完整位于屏幕内 (card=%s, vp=%s)" % [str(card_rect), str(vp_rect.size)]
		)
		modal.call("set_active_tab", 1)
		_assert(int(modal.call("get_active_tab")) == 1, "R5-UI: 设置弹窗可切换至「音频」标签页")
		modal.call("set_active_tab", 2)
		_assert(int(modal.call("get_active_tab")) == 2, "R5-UI: 设置弹窗可切换至「按键」标签页")
		modal.call("close_modal")
		_assert(not modal.visible, "R5-UI: 设置弹窗可正常关闭")
	gm.call("reset_keybinds_to_defaults")
	await _cleanup_host(host)

	# 5. TitleScreen 主菜单第 5 项整合「设置」、右侧操作指南精简纯净且弹窗严格居中
	_reset_global_state(true)
	gm.call("return_to_title")
	await _step_frames(4)
	var title := current_scene
	if title != null:
		var t_panels: Array = title.get("_menu_panels")
		var t_modal: Control = title.get("_settings_modal")
		_assert(t_panels.size() == 5, "R5-UI: TitleScreen 主菜单整合 5 项含「设置」 (actual=%d)" % t_panels.size())
		_assert(t_modal != null and not t_modal.visible, "R5-UI: TitleScreen 挂载统一设置弹窗")
		var has_redundant_rebind_badge := false
		var stack_nodes: Array[Node] = [title]
		while not stack_nodes.is_empty():
			var cur_n: Node = stack_nodes.pop_back()
			if cur_n is Label and (cur_n as Label).text.contains("支持自定义改键"):
				has_redundant_rebind_badge = true
			for ch in cur_n.get_children():
				stack_nodes.append(ch)
		_assert(not has_redundant_rebind_badge, "R5-UI: TitleScreen 右侧操作指南不包含冗余的「支持自定义改键」标签")
		if t_modal != null:
			title.set("selected_menu_idx", 4)
			title.call("confirm_current")
			await _step_frames(2)
			var vp_t := root.get_visible_rect()
			var t_card := t_modal.get("_card") as Control
			var t_card_rect := t_card.get_global_rect() if t_card != null else Rect2()
			_assert(t_modal.visible, "R5-UI: TitleScreen 选中主菜单第 5 项「设置」打开设置弹窗")
			_assert(
				t_card != null and t_card_rect.position.x >= 0.0 and t_card_rect.position.y >= 0.0
				and t_card_rect.end.x <= vp_t.size.x + 1.0 and t_card_rect.end.y <= vp_t.size.y + 1.0
				and t_card_rect.get_center().distance_to(vp_t.size * 0.5) <= 2.5,
				"R5-Layout: TitleScreen 设置弹窗严格居中且完整位于屏幕内 (card=%s, vp=%s)" % [str(t_card_rect), str(vp_t.size)]
			)
			t_modal.call("close_modal")
			_assert(not t_modal.visible, "R5-UI: TitleScreen 设置弹窗正常关闭")
	await _cleanup_current_scene()
