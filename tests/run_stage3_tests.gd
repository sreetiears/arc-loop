extends SceneTree
## Stage 3 全量无头黑盒自动化验收测试套件 (S1 - S5)
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "D:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/run_stage3_tests.gd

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

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


class MockPoolItem:
	extends Node2D
	var acquire_count: int = 0
	var release_count: int = 0

	func on_pool_acquire() -> void:
		acquire_count += 1

	func on_pool_release() -> void:
		release_count += 1


class MockFsmState:
	extends State
	var log_ref: Array = []
	var state_tag: String = ""
	var last_msg: Dictionary = {}

	func enter(msg: Dictionary = {}) -> void:
		last_msg = msg
		log_ref.append("enter:%s" % state_tag)

	func exit() -> void:
		log_ref.append("exit:%s" % state_tag)


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	print("============================================================")
	print("[Stage3Tests] 开始执行 S1 - S5 全量无头黑盒验收测试...")
	print("============================================================")

	await _test_s1_object_pool_and_fsm()
	await _test_s2_resources_and_manifests()
	await _test_s3_enemies_boss_and_player_survival()
	await _test_s4_rooms_portals_draft_and_all_10_upgrades()
	await _test_s5_full_loop_ui_and_debug_hotkeys()

	await _cleanup_current_scene()
	_reset_global_state(true)

	print("============================================================")
	print("[Stage3Tests] 总结: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  FAILED: ", msg)
		quit(1)
	else:
		print("[Stage3Tests] ALL TESTS PASSED")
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


func _get_autoload(autoload_name: String) -> Node:
	return root.get_node_or_null(autoload_name)


func _reset_global_state(reset_run_fields: bool = false) -> void:
	Engine.time_scale = 1.0
	paused = false
	var gm := _get_autoload("GameManager")
	if gm != null:
		gm.set("is_paused", false)
		gm.set("god_mode", false)
		gm.set("_slowmo_active", false)
		gm.set("_slowmo_scale", 1.0)
		gm.set("_hitstop_active", false)
		gm.call("set_game_state", 1) # GameState.PLAYING
		if reset_run_fields:
			gm.call("reset_run_upgrades")
			gm.set("current_room_index", 1)
			gm.set("start_room_index", 1)
			gm.set("is_endless_mode", false)
			gm.set("endless_unlocked", false)
			gm.set("run_victory", false)
			gm.set("run_elapsed_sec", 0.0)
			gm.set("run_kills", 0)
			gm.set("run_reactions", 0)
			gm.set("run_player_hp", -1.0)


func _create_host() -> Node2D:
	await _cleanup_current_scene()
	_reset_global_state(true)
	var host := Node2D.new()
	host.name = "Stage3TestHost"
	root.add_child(host)
	current_scene = host
	return host


func _cleanup_host(host: Node) -> void:
	_release_all_test_actions()
	if current_scene == host:
		current_scene = null
	if host != null and is_instance_valid(host):
		host.queue_free()
	await physics_frame
	await process_frame
	_reset_global_state(true)


func _cleanup_current_scene() -> void:
	_release_all_test_actions()
	if current_scene != null and is_instance_valid(current_scene):
		var prev := current_scene
		current_scene = null
		prev.queue_free()
	await physics_frame
	await process_frame


func _wait_for_scene_change(frames: int = 4) -> void:
	for _i in range(frames):
		await process_frame
	await physics_frame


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


static func _script_global_name(obj: Object) -> String:
	if obj == null or not is_instance_valid(obj):
		return ""
	var scr := obj.get_script() as Script
	if scr == null:
		return ""
	return str(scr.get_global_name())


func _collect_subtree(node: Node, out: Array[Node]) -> void:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if node.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	if paused and node.process_mode != Node.PROCESS_MODE_ALWAYS and not node.can_process():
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
			if n.process_mode == Node.PROCESS_MODE_DISABLED:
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


func _tap_action(action_name: String) -> void:
	_send_action(action_name, true)
	await _step_frames(1)
	_send_action(action_name, false)
	await _step_frames(1)


func _tap_key(keycode: Key) -> void:
	var ev_down := InputEventKey.new()
	ev_down.keycode = keycode
	ev_down.physical_keycode = keycode
	ev_down.pressed = true
	Input.parse_input_event(ev_down)
	await process_frame

	var ev_up := InputEventKey.new()
	ev_up.keycode = keycode
	ev_up.physical_keycode = keycode
	ev_up.pressed = false
	Input.parse_input_event(ev_up)
	await process_frame


func _release_all_test_actions() -> void:
	for act in [
		"move_up", "move_down", "move_left", "move_right",
		"rope_hold", "dash", "cast_pylon", "cycle_element",
		"wind_skill", "pause_game", "toggle_rope_mode",
		"debug_skip_room", "debug_god_mode", "toggle_debug", "ui_confirm"
	]:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			_send_action(act, false)


func _spawn_player(host: Node, pos: Vector2) -> Node2D:
	var packed := load("res://scenes/player/Player.tscn") as PackedScene
	var player := packed.instantiate() as Node2D
	player.global_position = pos
	player.add_to_group("player")
	host.add_child(player)
	return player


func _spawn_enemy_scene(host: Node, enemy_id: String, pos: Vector2) -> Node2D:
	var gm := _get_autoload("GameManager")
	var scene_path := str(gm.get("ENEMY_SCENE_PATHS").get(enemy_id, ""))
	var packed := load(scene_path) as PackedScene
	var enemy := packed.instantiate() as Node2D
	enemy.global_position = pos
	host.add_child(enemy)
	var data: Resource = gm.call("load_enemy_data", enemy_id)
	if enemy.has_method("setup") and data != null:
		enemy.call("setup", data)
	return enemy


func _spawn_dummy_enemy(host: Node, pos: Vector2) -> Node2D:
	var packed := load("res://scenes/enemies/TestEnemy.tscn") as PackedScene
	var enemy := packed.instantiate() as Node2D
	enemy.set("is_dummy", true)
	enemy.global_position = pos
	host.add_child(enemy)
	return enemy


func _spawn_pylon(host: Node, element: int, pos: Vector2, is_wild: bool = true) -> Node2D:
	var packed := load("res://scenes/world/ElementalPylon.tscn") as PackedScene
	var pylon := packed.instantiate() as Node2D
	pylon.global_position = pos
	host.add_child(pylon)
	pylon.call("setup", element, is_wild)
	return pylon


func _apply_upgrade_by_id(upgrade_id: String) -> void:
	var gm := _get_autoload("GameManager")
	var path := "res://resources/data/upgrades/%s.tres" % upgrade_id
	var res := ResourceLoader.load(path)
	gm.call("apply_upgrade", res)


# ------------------------------------------------------------------------------
# S1: ObjectPool & StateMachine 验证
# ------------------------------------------------------------------------------
func _test_s1_object_pool_and_fsm() -> void:
	print("[S1] 验证 ObjectPool 对象池与 StateMachine 状态机...")
	var host := await _create_host()

	# 1. ObjectPool 测试
	var pool_script := load("res://components/ObjectPool.gd") as Script
	var pool := pool_script.new() as Node
	host.add_child(pool)
	var item_host := Node2D.new()
	host.add_child(item_host)

	pool.call("register_pool", "mock", MockPoolItem, 2, item_host)
	var st0: Dictionary = pool.call("get_stats")
	_assert(int(st0["total_pooled"]) == 2 and int(st0["total_active"]) == 0, "S1: ObjectPool 预热 2 个对象")
	_assert(int(st0["hits"]) == 0 and int(st0["misses"]) == 0, "S1: 初始 hits/misses 为 0")
	_assert((st0["by_key"] as Dictionary).has("mock"), "S1: get_stats().by_key 包含已注册池键")

	var a1 := pool.call("acquire", "mock") as MockPoolItem
	var a2 := pool.call("acquire", "mock") as MockPoolItem
	var st1: Dictionary = pool.call("get_stats")
	_assert(a1 != null and a2 != null and a1 != a2, "S1: acquire() 返回有效独立对象")
	_assert(int(st1["hits"]) == 2 and int(st1["misses"]) == 0, "S1: 预热命中 hits == 2")
	_assert(int(st1["total_active"]) == 2 and int(st1["total_pooled"]) == 0, "S1: active=2, pooled=0")
	_assert(a1.visible and a1.process_mode == Node.PROCESS_MODE_INHERIT and a1.acquire_count == 1, "S1: acquire 激活节点并调用 on_pool_acquire")

	var a3 := pool.call("acquire", "mock") as MockPoolItem
	var st2: Dictionary = pool.call("get_stats")
	_assert(a3 != null and int(st2["misses"]) == 1 and int(st2["total_active"]) == 3, "S1: 池耗尽扩容递增 misses==1")

	pool.call("release", "mock", a1)
	pool.call("release", "mock", a1) # 重复 release 幂等性校验
	var st3: Dictionary = pool.call("get_stats")
	_assert(int(st3["total_active"]) == 2 and int(st3["total_pooled"]) == 1, "S1: release() 及重复 release 幂等性正确")
	_assert(not a1.visible and a1.process_mode == Node.PROCESS_MODE_DISABLED and a1.release_count == 1, "S1: release 停用节点且仅调用一次 on_pool_release")

	var reused := pool.call("acquire", "mock") as MockPoolItem
	_assert(reused == a1 and int((pool.call("get_stats") as Dictionary)["hits"]) == 3, "S1: 再次 acquire 复用已归还对象且 hits 递增")

	pool.call("release_all", "mock")
	var st4: Dictionary = pool.call("get_stats")
	_assert(int(st4["total_active"]) == 0 and int(st4["total_pooled"]) == 3, "S1: release_all() 回收全部活跃对象")

	# 池化敌人死亡回收到池中而非 queue_free
	var gm := _get_autoload("GameManager")
	pool.call("register_pool", "swarmer", str(gm.get("ENEMY_SCENE_PATHS")["swarmer"]), 1, item_host)
	var pooled_swarmer := pool.call("acquire", "swarmer") as Node2D
	pooled_swarmer.call("setup", gm.call("load_enemy_data", "swarmer"))
	await _step_frames(1)
	var hc_ps := pooled_swarmer.get_node("HealthComponent")
	hc_ps.call("apply_electro_damage", 9999.0, 0, true, true)
	await _step_frames(2)
	var st_sw: Dictionary = ((pool.call("get_stats") as Dictionary)["by_key"] as Dictionary)["swarmer"]
	_assert(is_instance_valid(pooled_swarmer) and not pooled_swarmer.is_queued_for_deletion(), "S1: 池化敌人死亡时不销毁节点")
	_assert(int(st_sw["active"]) == 0 and int(st_sw["pooled"]) == 1, "S1: 池化敌人死亡后自动回收入池")

	# 2. StateMachine 测试
	var fsm_actor := Node2D.new()
	host.add_child(fsm_actor)
	var fsm := StateMachine.new()
	fsm_actor.add_child(fsm)

	var fsm_log: Array = []
	var st_a := MockFsmState.new()
	st_a.name = "StateA"
	st_a.state_tag = "A"
	st_a.log_ref = fsm_log
	fsm.add_child(st_a)

	var st_b := MockFsmState.new()
	st_b.name = "StateB"
	st_b.state_tag = "B"
	st_b.log_ref = fsm_log
	fsm.add_child(st_b)

	fsm.initial_state = NodePath("StateA")
	var transitions: Array[String] = []
	fsm.state_changed.connect(func(p: String, n: String) -> void:
		transitions.append("%s->%s" % [p, n])
	)
	fsm._ready()
	_assert(fsm.get_current_state_name() == "StateA", "S1: StateMachine 初始状态进入 StateA")
	_assert(fsm_log.size() == 1 and fsm_log[0] == "enter:A", "S1: StateMachine 触发初始 enter()")

	var ok_trans := fsm.transition_to("StateB", {"payload": 42})
	_assert(ok_trans and fsm.get_current_state_name() == "StateB", "S1: transition_to('StateB') 成功")
	_assert(fsm_log == ["enter:A", "exit:A", "enter:B"], "S1: transition_to 严格保持 exit() -> enter() 顺序")
	_assert(int(st_b.last_msg.get("payload", 0)) == 42, "S1: transition_to 正确传递 msg 字典")
	_assert(not fsm.transition_to("UnknownState") and fsm.get_current_state_name() == "StateB", "S1: 无效状态切换返回 false 且保持当前状态")

	fsm.reset_to_initial()
	_assert(fsm.get_current_state_name() == "StateA", "S1: reset_to_initial() 重置回 StateA")
	_assert(fsm_log == ["enter:A", "exit:A", "enter:B", "exit:B", "enter:A"], "S1: reset_to_initial 执行 exit(B)->enter(A)")
	_assert(transitions.size() == 3, "S1: state_changed 信号按每次切换准确发射")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# S2: Custom Resources (.tres) & Manifests 验证
# ------------------------------------------------------------------------------
func _test_s2_resources_and_manifests() -> void:
	print("[S2] 验证全部 .tres 资源与 GameManager 清单...")
	var gm := _get_autoload("GameManager")
	_assert(gm != null, "S2: GameManager Autoload 存在")

	var expected_enemies := ["swarmer", "charger", "cutter", "tank", "boss_resonant_core"]
	var scene_paths: Dictionary = gm.get("ENEMY_SCENE_PATHS")
	for eid in expected_enemies:
		var edata := gm.call("load_enemy_data", eid) as Resource
		_assert(edata != null and str(edata.get("id")) == eid, "S2: EnemyData %s 加载且 id 匹配" % eid)
		if edata != null:
			_assert(
				not str(edata.get("display_name")).is_empty()
				and float(edata.get("max_health")) > 0.0
				and float(edata.get("move_speed")) > 0.0
				and float(edata.get("hit_radius")) > 0.0,
				"S2: EnemyData %s 数值边界合法" % eid
			)
			_assert(bool(edata.get("is_boss")) == (eid == "boss_resonant_core"), "S2: EnemyData %s is_boss 标识正确" % eid)
		var spath := str(scene_paths.get(eid, ""))
		_assert(ResourceLoader.exists(spath) and load(spath) is PackedScene, "S2: 敌人场景 %s 存在且可加载" % spath)

	var expected_upgrades := {
		"rope_superconduct_extend": ["rope", "rope"],
		"rope_high_voltage": ["rope", "rope"],
		"rope_ember_grid": ["rope", "rope"],
		"rope_rapid_recharge": ["rope", "rope"],
		"wind_twin_vortex": ["element_wind", "wind"],
		"wind_thunder_conduit": ["element_wind", "wind"],
		"wind_viridescent_shred": ["element_wind", "wind"],
		"elem_chain_pyro": ["element_wind", "element"],
		"elem_lunar_resonance": ["element_wind", "element"],
		"elem_lush_frenzy": ["element_wind", "element"],
	}
	var all_upgrades: Array = gm.call("load_all_upgrades")
	_assert(all_upgrades.size() == 10, "S2: load_all_upgrades() 返回全部 10 个升级资源")
	var seen_ids: Dictionary = {}
	for u in all_upgrades:
		var upg := u as Resource
		var uid := str(upg.get("id")) if upg != null else ""
		_assert(upg != null and not uid.is_empty(), "S2: UpgradeData 有效且 id 非空")
		if upg != null:
			seen_ids[uid] = true
			_assert(expected_upgrades.has(uid), "S2: UpgradeData %s 在预期清单中" % uid)
			if expected_upgrades.has(uid):
				var exp_cats: Array = expected_upgrades[uid]
				_assert(str(upg.get("portal_category")) == str(exp_cats[0]) and str(upg.get("sub_branch")) == str(exp_cats[1]), "S2: UpgradeData %s 分支归属正确" % uid)
			_assert(not str(upg.get("title")).is_empty() and not str(upg.get("description")).is_empty(), "S2: UpgradeData %s 文案非空" % uid)
	_assert(seen_ids.size() == 10, "S2: 10 个 UpgradeData ID 互不重复")

	for r_idx in range(1, 6):
		var rcfg := gm.call("load_room_config", r_idx) as Resource
		_assert(rcfg != null and int(rcfg.get("room_index")) == r_idx, "S2: RoomConfig room_%d 加载且索引正确" % r_idx)
		if rcfg != null:
			var half_sz: Vector2 = rcfg.get("arena_half_size")
			var waves: Array = rcfg.get("waves")
			_assert(not str(rcfg.get("room_name")).is_empty() and half_sz.x > 0.0 and half_sz.y > 0.0, "S2: room_%d 尺寸与名称合法" % r_idx)
			_assert(waves.size() >= 1, "S2: room_%d 至少包含 1 个波次" % r_idx)
			_assert(bool(rcfg.get("show_floor_guide")) == (r_idx == 1), "S2: room_%d show_floor_guide 仅 Room 1 开启" % r_idx)
			_assert(bool(rcfg.get("is_boss_room")) == (r_idx == 5), "S2: room_%d is_boss_room 仅 Room 5 开启" % r_idx)


# ------------------------------------------------------------------------------
# S3: 4 种普通敌人、Boss 与 Player 生存契约验证
# ------------------------------------------------------------------------------
func _test_s3_enemies_boss_and_player_survival() -> void:
	print("[S3] 验证 Player 生存、4 种敌人机制与 Boss 战斗流...")
	var eb := _get_autoload("EventBus")
	var gm := _get_autoload("GameManager")

	# 1. Player 生存、受伤无敌帧、F2 无敌、Dash 无敌帧、治疗与死亡信号
	var p_host := await _create_host()
	var player := _spawn_player(p_host, Vector2.ZERO)
	await _step_frames(2)

	var p_events := {"hp_changes": 0, "died": 0}
	var on_hp := func(_c: float, _m: float) -> void:
		p_events["hp_changes"] = int(p_events["hp_changes"]) + 1
	var on_died := func() -> void:
		p_events["died"] = int(p_events["died"]) + 1
	eb.connect("player_health_changed", on_hp)
	eb.connect("player_died", on_died)

	var hit1 := bool(player.call("take_damage", 25.0, Vector2(50, 0)))
	var hit2 := bool(player.call("take_damage", 25.0, Vector2(50, 0)))
	_assert(hit1 == true and hit2 == false, "S3: Player 受伤后触发 hit_invuln_duration 阻断连续受击")
	_assert_approx(float(player.get("current_health")), 75.0, 0.01, "S3: Player 扣除 25 HP 至 75")

	_step_subtree(player, 0.70, 0.05)
	gm.set("god_mode", true)
	var hit_god := bool(player.call("take_damage", 25.0, Vector2(50, 0)))
	_assert(hit_god == false and is_equal_approx(float(player.get("current_health")), 75.0), "S3: F2 god_mode 阻断玩家伤害")
	gm.set("god_mode", false)

	_send_action("dash", true)
	await _step_frames(2)
	_send_action("dash", false)
	var hit_dash := bool(player.call("take_damage", 25.0, Vector2(50, 0)))
	_assert(hit_dash == false and is_equal_approx(float(player.get("current_health")), 75.0), "S3: 相位冲刺 i-frames 阻断伤害")
	_step_subtree(player, 0.25, 0.05)

	player.call("heal", 15.0)
	_assert_approx(float(player.get("current_health")), 90.0, 0.01, "S3: heal(15) 恢复血量至 90")
	player.call("heal", 50.0)
	_assert_approx(float(player.get("current_health")), 100.0, 0.01, "S3: heal 不超过 max_health")

	var hit_lethal := bool(player.call("take_damage", 150.0, Vector2(50, 0)))
	_assert(hit_lethal == true and is_equal_approx(float(player.get("current_health")), 0.0), "S3: 致命伤害使 HP 归零")
	_assert(int(p_events["died"]) == 1 and int(p_events["hp_changes"]) >= 3, "S3: 发射 player_died 与 player_health_changed 信号")
	eb.disconnect("player_health_changed", on_hp)
	eb.disconnect("player_died", on_died)
	await _cleanup_host(p_host)

	# 2. SwarmerEnemy: 追击 + 接触伤害 + 无敌阻断
	var sw_host := await _create_host()
	var sw_player := _spawn_player(sw_host, Vector2.ZERO)
	var swarmer := _spawn_enemy_scene(sw_host, "swarmer", Vector2(180, 0))
	await _step_frames(2)
	var sw_dist0 := swarmer.global_position.distance_to(sw_player.global_position)
	_step_subtree(sw_host, 0.75, 0.05)
	_assert(swarmer.global_position.distance_to(sw_player.global_position) < sw_dist0 - 20.0, "S3: SwarmerEnemy 主动追击玩家")

	swarmer.global_position = Vector2(12, 0)
	_step_subtree(sw_host, 0.10, 0.05)
	_assert(float(sw_player.get("current_health")) < 100.0, "S3: SwarmerEnemy 近身造成接触伤害")
	await _cleanup_host(sw_host)

	# 3. ChargerEnemy: Chase -> Windup -> Charge -> Recover 及冻结/超导打断
	var ch_host := await _create_host()
	var ch_player := _spawn_player(ch_host, Vector2.ZERO)
	var charger := _spawn_enemy_scene(ch_host, "charger", Vector2(240, 0))
	await _step_frames(1)
	var ch_fsm := charger.get_node("StateMachine")
	_assert(str(ch_fsm.call("get_current_state_name")) == "Chase", "S3: ChargerEnemy 初始状态为 Chase")

	_step_subtree(ch_host, 0.10, 0.05)
	_assert(str(ch_fsm.call("get_current_state_name")) == "Windup" and bool(charger.get("is_winding_up")), "S3: ChargerEnemy 进入 Windup 蓄力预警")
	_step_subtree(ch_host, 0.75, 0.05)
	_assert(str(ch_fsm.call("get_current_state_name")) == "Charge" and bool(charger.get("is_charging")), "S3: ChargerEnemy 0.7s 后进入 Charge 冲锋")
	_step_subtree(ch_host, 0.45, 0.05)
	_assert(str(ch_fsm.call("get_current_state_name")) == "Recover", "S3: ChargerEnemy 冲锋结束后进入 Recover")

	# 冻结打断 Windup
	ch_player.global_position = Vector2(200, 0)
	charger.set("charge_cooldown_timer", 0.0)
	ch_fsm.call("transition_to", "Windup")
	var ch_ec := charger.get_node("ElementalComponent")
	ch_ec.call("apply_freeze", 1.5)
	_step_subtree(charger, 0.10, 0.05)
	_assert(str(ch_fsm.call("get_current_state_name")) == "Stunned" and not bool(charger.get("is_winding_up")), "S3: 冻结打断 ChargerEnemy Windup")
	ch_ec.set("freeze_timer", 0.0)

	# 超导打断 Charge
	ch_fsm.call("transition_to", "Charge")
	var ch_hc := charger.get_node("HealthComponent")
	ch_hc.call("apply_superconduct_debuff", 4.0)
	_step_subtree(charger, 0.10, 0.05)
	_assert(str(ch_fsm.call("get_current_state_name")) == "Recover" and not bool(charger.get("is_charging")), "S3: 超导打断 ChargerEnemy Charge")
	await _cleanup_host(ch_host)

	# 4. CutterEnemy: 锁定未闭合雷绳中段并切断 (1.0s 过热锁死)
	var cu_host := await _create_host()
	var cu_player := _spawn_player(cu_host, Vector2.ZERO)
	await _step_frames(2)
	var rope := cu_player.get_node("ArcRopeSystem")
	_send_action("rope_hold", true)
	await _step_frames(2)
	for x_pos in [45.0, 90.0, 135.0, 180.0, 225.0]:
		cu_player.global_position = Vector2(x_pos, 0.0)
		await _step_frames(1)
	var arc_nodes: Array = rope.get("arc_nodes")
	_assert(arc_nodes.size() >= 4, "S3: 玩家拖出包含 >=4 个电珠节点的未闭合雷绳")

	var cut_state := {"count": 0, "dur": 0.0}
	var on_rope_cut := func(_pos: Vector2, dur: float) -> void:
		cut_state["count"] = int(cut_state["count"]) + 1
		cut_state["dur"] = dur
	eb.connect("rope_cut", on_rope_cut)

	var mid_pt: Vector2 = arc_nodes[arc_nodes.size() / 2]
	var cutter := _spawn_enemy_scene(cu_host, "cutter", Vector2(mid_pt.x, 42.0))
	await _step_frames(1)
	var cu_fsm := cutter.get_node("StateMachine")
	_step_subtree(cu_host, 0.60, 0.05)
	await _step_frames(1)
	_assert(int(cut_state["count"]) == 1 and is_equal_approx(float(cut_state["dur"]), 1.0), "S3: CutterEnemy 切断雷绳并发射 rope_cut (1.0s)")
	_assert(bool(rope.call("is_overheated")) and not bool(rope.get("is_emitting")) and str(cu_fsm.call("get_current_state_name")) == "Recover", "S3: 断线后雷绳过热清空且 Cutter 进入 Recover")

	rope.call("_start_rope")
	_assert(not bool(rope.get("is_emitting")), "S3: 1.0s 过热锁死期间阻止 _start_rope() 重新出线")
	_step_subtree(cu_host, 1.10, 0.05)
	_assert(not bool(rope.call("is_overheated")), "S3: 1.0s 后过热锁死解除")
	_send_action("rope_hold", false)
	eb.disconnect("rope_cut", on_rope_cut)
	await _cleanup_host(cu_host)

	# 5. TankEnemy: 70% 减伤 & 超导/超载/融化/PERFECT 破盾
	var tk_host := await _create_host()
	var _tk_player := _spawn_player(tk_host, Vector2(-400, 0))
	var tank := _spawn_enemy_scene(tk_host, "tank", Vector2.ZERO)
	await _step_frames(1)
	var tk_hc := tank.get_node("HealthComponent")
	var tk_ec := tank.get_node("ElementalComponent")
	var tk_fsm := tank.get_node("StateMachine")
	_assert_approx(float(tk_hc.get("shield_damage_reduction")), 0.70, 0.01, "S3: TankEnemy 默认具备 70% 护盾减伤")

	var dmg_shielded := float(tk_hc.call("apply_electro_damage", 100.0, 0, false, true))
	_assert_approx(dmg_shielded, 24.0, 0.5, "S3: 护盾激活时 70% 减伤生效 (100 * 0.8 * 0.3 = 24)")

	# 超载破盾
	tk_ec.call("apply_element", ELEM.PYRO, 1.0, "test", true, tank)
	tk_ec.call("apply_element", ELEM.ELECTRO, 1.0, "test", true, tank)
	_step_subtree(tank, 0.05, 0.05)
	_assert(bool(tk_hc.call("is_shield_cracked")) and str(tk_fsm.call("get_current_state_name")) == "ShieldBroken", "S3: 超载击碎 TankEnemy 护盾并切换至 ShieldBroken")
	var dmg_broken := float(tk_hc.call("apply_electro_damage", 100.0, 0, false, true))
	_assert_approx(dmg_broken, 80.0, 0.5, "S3: 破盾后不再受 70% 减伤 (100 * 0.8 = 80)")

	# PERFECT 落雷破盾
	tk_hc.call("reset_for_pool")
	tank.call("setup", gm.call("load_enemy_data", "tank"))
	_step_subtree(tank, 0.05, 0.05)
	_assert(not bool(tk_hc.call("is_shield_cracked")) and str(tk_fsm.call("get_current_state_name")) == "Advance", "S3: 重置后 Tank 恢复 Advance 护盾态")
	tank.call("apply_lightning_strike", 100.0, "PERFECT")
	_step_subtree(tank, 0.05, 0.05)
	_assert(bool(tk_hc.call("is_shield_cracked")) and str(tk_fsm.call("get_current_state_name")) == "ShieldBroken", "S3: PERFECT 落雷直接击碎 TankEnemy 护盾")
	await _cleanup_host(tk_host)

	# 6. BossResonantCore 在 Room 5 生成、弹幕/护盾/反应破盾 -> Staggered、击杀触发 Victory & 解锁无尽
	_reset_global_state(true)
	var boss_events := {"spawned": 0, "defeated": 0, "max_hp": 0.0}
	var on_b_spawn := func(_b: Node, _n: String, mhp: float) -> void:
		boss_events["spawned"] = int(boss_events["spawned"]) + 1
		boss_events["max_hp"] = mhp
	var on_b_defeat := func() -> void:
		boss_events["defeated"] = int(boss_events["defeated"]) + 1
	eb.connect("boss_spawned", on_b_spawn)
	eb.connect("boss_defeated", on_b_defeat)

	gm.call("start_new_run", 5, false)
	await _wait_for_scene_change(5)
	var room5 := current_scene
	_assert(room5 != null and room5.name == "DungeonRoom", "S3: start_new_run(5) 加载 DungeonRoom")
	var boss_res: Resource = gm.call("load_enemy_data", "boss_resonant_core") as Resource
	var expected_boss_hp: float = float(boss_res.get("max_health")) if boss_res != null else 3600.0
	_assert(int(boss_events["spawned"]) == 1 and is_equal_approx(float(boss_events["max_hp"]), expected_boss_hp), "S3: Room 5 生成 BossResonantCore (%.0f HP) 并发射 1 次 boss_spawned (actual=%d, max_hp=%.1f)" % [expected_boss_hp, int(boss_events["spawned"]), float(boss_events["max_hp"])])

	var boss: Node2D = null
	for n in get_nodes_in_group("enemies"):
		if _script_global_name(n) == "BossResonantCore":
			boss = n as Node2D
			break
	_assert(boss != null, "S3: 场景存在 BossResonantCore 实例")
	if boss != null:
		var b_fsm := boss.get_node("StateMachine")
		_assert(str(b_fsm.call("get_current_state_name")) == "OrbitBarrage", "S3: Boss 初始进入 OrbitBarrage")
		_step_subtree(room5, 1.3, 0.05)
		_assert(get_nodes_in_group("enemy_projectiles").size() >= 1, "S3: Boss OrbitBarrage 发射几何弹幕 EnemyProjectile")

		_step_subtree(room5, 4.5, 0.05)
		if str(b_fsm.call("get_current_state_name")) == "SummonAdds":
			_step_subtree(room5, 0.9, 0.05)
		_assert(str(b_fsm.call("get_current_state_name")) == "ElementalShield" and int(boss.get("shield_element")) != ELEM.NONE, "S3: Boss 切换至 ElementalShield 并激活元素护盾")

		var b_ec := boss.get_node("ElementalComponent")
		b_ec.call("apply_element", ELEM.ELECTRO, 1.0, "test_break", true, boss)
		_step_subtree(boss, 0.1, 0.05)
		_assert(str(b_fsm.call("get_current_state_name")) == "Staggered" and bool(boss.get("is_staggered")) and int(boss.get("shield_element")) == ELEM.NONE, "S3: 元素反应破除 Boss 护盾并进入 Staggered")

		var b_hc := boss.get_node("HealthComponent")
		b_hc.call("apply_electro_damage", 5000.0, 0, true, true)
		await _wait_for_scene_change(5)
		_assert(int(boss_events["defeated"]) == 1, "S3: 击杀 Boss 发射 boss_defeated")
		_assert(int(gm.get("current_state")) == 4 and bool(gm.get("run_victory")) == true and bool(gm.get("endless_unlocked")) == true, "S3: 非无尽 Room 5 击杀 Boss 触发 Victory 并解锁 endless_unlocked")

	eb.disconnect("boss_spawned", on_b_spawn)
	eb.disconnect("boss_defeated", on_b_defeat)
	await _cleanup_current_scene()


# ------------------------------------------------------------------------------
# S4: 5 房间、障碍物、传送门、肉鸽 Draft 与全部 10 个升级词条实效验证
# ------------------------------------------------------------------------------
func _test_s4_rooms_portals_draft_and_all_10_upgrades() -> void:
	print("[S4] 验证 5 房间布局/安全桩/传送门/Draft 与全部 10 个升级实效...")
	var gm := _get_autoload("GameManager")
	var eb := _get_autoload("EventBus")

	# 1. Rooms 1..5 布局、障碍碰撞体、安全野生桩、Room 1 地面引导
	for r_idx in range(1, 6):
		_reset_global_state(true)
		gm.call("start_new_run", r_idx, false)
		await _wait_for_scene_change(4)
		var room := current_scene
		var rcfg := gm.call("load_room_config", r_idx) as Resource
		var obs_layer := room.get_node_or_null("ObstaclesLayer")
		_assert(obs_layer != null and obs_layer.get_node_or_null("ArenaWalls") is StaticBody2D, "S4: Room %d 构建 ArenaWalls StaticBody2D" % r_idx)
		var pillar_count := 0
		for child in obs_layer.get_children():
			if child is StaticBody2D and str(child.name).begins_with("ObstaclePillar_"):
				pillar_count += 1
		var cfg_obstacles: Array = rcfg.get("obstacles")
		_assert(pillar_count == cfg_obstacles.size(), "S4: Room %d 对称障碍柱体数量 (%d) 与配置一致" % [r_idx, pillar_count])

		var guide_labels: Array = room.get("_floor_guide_labels")
		_assert((guide_labels.size() > 0) == (r_idx == 1), "S4: Room %d 地面引导标签显隐正确" % r_idx)

		var obs_rects: Array = room.get("_obstacle_rects")
		var player := room.get_node_or_null("Player") as Node2D
		var pylons := get_nodes_in_group("pylons")
		_assert(pylons.size() == int(rcfg.get("wild_pylon_count")), "S4: Room %d 部署 %d 座野生元素桩" % [r_idx, int(rcfg.get("wild_pylon_count"))])
		var safe_ok := true
		for p_node in pylons:
			var p := p_node as Node2D
			if player != null and p.global_position.distance_to(player.global_position) < 120.0:
				safe_ok = false
			for rect_v in obs_rects:
				if (rect_v as Rect2).grow(24.0).has_point(p.global_position):
					safe_ok = false
		_assert(safe_ok, "S4: Room %d 野生桩未与障碍柱体或玩家出生点重叠" % r_idx)
		await _cleanup_current_scene()

	# 2. 清怪解锁左右传送门 + 步入传送门打开 UpgradeDraftUI (暂停树) + A/D + Space 选卡推进房间
	_reset_global_state(true)
	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	var room1 := current_scene
	var left_portal := room1.get_node("LeftPortal") as Area2D
	var right_portal := room1.get_node("RightPortal") as Area2D
	var draft_ui := room1.get_node("UpgradeDraftUI") as CanvasLayer
	_assert(not bool(left_portal.get("is_unlocked")) and not bool(right_portal.get("is_unlocked")), "S4: 初始未清场时左右传送门锁定")
	_assert(str(left_portal.get("portal_type")) == "rope" and str(right_portal.get("portal_type")) == "element_wind", "S4: 左右传送门分支分别为 rope / element_wind")

	var cleared_flag := {"ok": false}
	var on_cleared := func(idx: int) -> void:
		if idx == 1:
			cleared_flag["ok"] = true
	eb.connect("room_cleared", on_cleared)
	for _wave in range(4):
		for en in get_nodes_in_group("enemies"):
			if is_instance_valid(en) and en.process_mode != Node.PROCESS_MODE_DISABLED:
				var hc := en.get_node_or_null("HealthComponent")
				if hc != null:
					hc.call("apply_electro_damage", 9999.0, 0, true, true)
		_step_subtree(room1, 3.2, 0.1)
		await _step_frames(2)
		if bool(cleared_flag["ok"]):
			break
	eb.disconnect("room_cleared", on_cleared)
	_assert(bool(cleared_flag["ok"]) and bool(left_portal.get("is_unlocked")) and bool(right_portal.get("is_unlocked")), "S4: 清空波次后发射 room_cleared 并解锁双传送门")

	var r1_player := room1.get_node("Player") as Node2D
	left_portal.call("_on_body_entered", r1_player)
	await _step_frames(2)
	_assert(draft_ui.visible and paused == true and int(gm.get("current_state")) == 2, "S4: 步入传送门打开 UpgradeDraftUI、暂停场景树并进入 DRAFTING")
	var cards: Array = draft_ui.get("current_cards")
	_assert(cards.size() == 3 and int(draft_ui.get("selected_index")) == 0, "S4: UpgradeDraftUI 展示 3 张候选卡")

	await _tap_key(KEY_D)
	_assert(int(draft_ui.get("selected_index")) == 1, "S4: 按 D 键切换高亮至第 2 张卡")
	var expected_upg: Resource = cards[1]
	await _tap_key(KEY_SPACE)
	await _wait_for_scene_change(4)
	_assert(bool(gm.call("has_upgrade", str(expected_upg.get("id")))), "S4: 按 Space 确认并应用所选强化 %s" % str(expected_upg.get("id")))
	_assert(int(gm.get("current_room_index")) == 2 and paused == false and current_scene.name == "DungeonRoom", "S4: 选卡后取消暂停并推进至 Room 2")
	await _cleanup_current_scene()

	# 3. 逐一验证全部 10 个肉鸽词条的具体机制实效
	await _verify_all_10_upgrade_mechanics()


func _verify_all_10_upgrade_mechanics() -> void:
	var eb := _get_autoload("EventBus")
	var lz_script := load("res://scenes/world/LightningZone.gd") as Script
	var wf_script := load("res://scenes/world/WindField.gd") as Script

	# (1) rope_superconduct_extend
	var h1 := await _create_host()
	var p1 := _spawn_player(h1, Vector2.ZERO)
	await _step_frames(1)
	var rope1 := p1.get_node("ArcRopeSystem")
	var base_nodes := int(rope1.call("get_effective_max_nodes"))
	var base_len := float(rope1.call("get_effective_max_rope_length"))
	var base_space := float(rope1.call("get_effective_node_spacing"))
	_apply_upgrade_by_id("rope_superconduct_extend")
	_assert(int(rope1.call("get_effective_max_nodes")) == roundi(float(base_nodes) * 1.35), "S4-U1: rope_superconduct_extend 提升 max_nodes +35%")
	_assert_approx(float(rope1.call("get_effective_max_rope_length")), base_len * 1.35, 0.1, "S4-U1: rope_superconduct_extend 提升 max_rope_length +35%")
	_assert_approx(float(rope1.call("get_effective_node_spacing")), base_space * 0.85, 0.05, "S4-U1: rope_superconduct_extend 缩减 node_spacing ×0.85")
	await _cleanup_host(h1)

	# (2) rope_high_voltage
	var h2 := await _create_host()
	var p2 := _spawn_player(h2, Vector2.ZERO)
	var e2 := _spawn_dummy_enemy(h2, Vector2(200, 0))
	await _step_frames(1)
	var hc2 := e2.get_node("HealthComponent")
	var rope2 := p2.get_node("ArcRopeSystem")
	hc2.set("shock_stacks", 10)
	var res_before := float(hc2.call("get_effective_electro_res"))
	var gap_before := float(rope2.call("get_effective_max_closure_gap"))
	_apply_upgrade_by_id("rope_high_voltage")
	var res_after := float(hc2.call("get_effective_electro_res"))
	_assert_approx(res_before - res_after, 0.10, 0.005, "S4-U2: rope_high_voltage 使 10 层导电额外降低 10% 雷抗 (4%/层)")
	_assert_approx(float(rope2.call("get_effective_max_closure_gap")), gap_before * 1.30, 0.1, "S4-U2: rope_high_voltage 提升 max_closure_gap +30%")
	_assert_approx(float(rope2.call("get_effective_max_gap_arc_ratio")), 0.25, 0.001, "S4-U2: rope_high_voltage 放宽 gap_arc_ratio 至 0.25")
	await _cleanup_host(h2)

	# (3) rope_ember_grid
	var h3 := await _create_host()
	var e3 := _spawn_dummy_enemy(h3, Vector2.ZERO)
	await _step_frames(1)
	var hc3 := e3.get_node("HealthComponent")
	_apply_upgrade_by_id("rope_ember_grid")
	var zone3 := lz_script.new() as Node2D
	var sq_poly := PackedVector2Array([Vector2(-90, -90), Vector2(90, -90), Vector2(90, 90), Vector2(-90, 90)])
	zone3.call("setup", sq_poly, 0.9, 0.9, "PERFECT", 2.0, 1.0, 0.5)
	h3.add_child(zone3)
	await _step_frames(1)
	_step_subtree(zone3, 1.05, 0.05)
	_assert(is_instance_valid(zone3) and not zone3.is_queued_for_deletion() and bool(zone3.get("_ember_phase")), "S4-U3: rope_ember_grid 在主落雷结束后进入 2.5s 余烬电域")
	var hp_ember_start := float(hc3.get("current_health"))
	_step_subtree(zone3, 0.60, 0.05)
	_assert(float(hc3.get("current_health")) < hp_ember_start, "S4-U3: 余烬电域持续电击范围内敌人")
	await _cleanup_host(h3)

	# (4) rope_rapid_recharge
	var h4 := await _create_host()
	var p4 := _spawn_player(h4, Vector2(-300, 0))
	var _e4a := _spawn_dummy_enemy(h4, Vector2(-10, 0))
	var _e4b := _spawn_dummy_enemy(h4, Vector2(10, 0))
	await _step_frames(1)
	_apply_upgrade_by_id("rope_rapid_recharge")
	p4.set("_dash_cd_timer", 0.65)
	var zone4 := lz_script.new() as Node2D
	zone4.call("setup", PackedVector2Array([Vector2(-80, -80), Vector2(80, -80), Vector2(80, 80), Vector2(-80, 80)]), 0.8, 0.8, "OK", 1.0, 0.6, 0.5)
	h4.add_child(zone4)
	await _step_frames(1)
	_assert_approx(float(p4.get("_dash_cd_timer")), 0.05, 0.02, "S4-U4: rope_rapid_recharge 命中 2 名敌人返还 0.6s 冲刺冷却")
	await _cleanup_host(h4)

	# (5) wind_twin_vortex
	var h5 := await _create_host()
	var p5 := _spawn_player(h5, Vector2.ZERO)
	await _step_frames(1)
	var wind5 := p5.get_node("WindSkillSystem")
	_assert(int(wind5.call("get_max_charges")) == 1, "S4-U5: 无升级时 WindSkillSystem 默认 1 层充能")
	_apply_upgrade_by_id("wind_twin_vortex")
	_assert(int(wind5.call("get_max_charges")) == 2 and int(wind5.call("get_charges")) == 2, "S4-U5: wind_twin_vortex 提供 2 层风场充能")
	var wf5 := wind5.call("launch_wind_field", Vector2.RIGHT) as Node2D
	_assert(int(wind5.call("get_charges")) == 1, "S4-U5: 释放一次后剩余 1 层充能并可立即二连发")
	_assert_approx(float(wf5.get("vortex_radius")), 135.0 * 1.4, 0.5, "S4-U5: wind_twin_vortex 使 WindField.vortex_radius +40%")
	var wf5b := wind5.call("launch_wind_field", Vector2.RIGHT) as Node2D
	_assert(wf5b != null and int(wind5.call("get_charges")) == 0, "S4-U5: 连续释放第 2 发风场成功")
	await _cleanup_host(h5)

	# (6) wind_thunder_conduit
	var h6 := await _create_host()
	var p6 := _spawn_player(h6, Vector2.ZERO)
	await _step_frames(1)
	var rope6 := p6.get_node("ArcRopeSystem")
	var base_nodes6 := int(rope6.call("get_effective_max_nodes"))
	_send_action("rope_hold", true)
	await _step_frames(2)
	p6.global_position = Vector2(90, 0)
	await _step_frames(1)
	_apply_upgrade_by_id("wind_thunder_conduit")
	var wf6 := wf_script.new() as Node2D
	h6.add_child(wf6)
	wf6.call("setup", Vector2(45, 0), Vector2.RIGHT, 320.0)
	_step_subtree(h6, 0.10, 0.05)
	_assert(int(wf6.get("infused_element")) == ELEM.ELECTRO, "S4-U6: wind_thunder_conduit 使穿线风场染色为 ELECTRO")
	_assert(int(rope6.call("get_effective_max_nodes")) == base_nodes6 + 6, "S4-U6: wind_thunder_conduit 激活雷绳 +6 节点上限")
	_assert_approx(float(rope6.call("get_effective_max_rope_length")), 1200.0 + 240.0, 0.5, "S4-U6: wind_thunder_conduit 激活雷绳 +240px 长度上限")
	_send_action("rope_hold", false)
	await _cleanup_host(h6)

	# (7) wind_viridescent_shred
	var h7 := await _create_host()
	var e7 := _spawn_dummy_enemy(h7, Vector2(0, 0))
	await _step_frames(1)
	var hc7 := e7.get_node("HealthComponent")
	var pyro_base := float(hc7.call("apply_elemental_damage", 100.0, ELEM.PYRO, false, false))
	var electro_res_base := float(hc7.call("get_effective_electro_res"))
	_apply_upgrade_by_id("wind_viridescent_shred")
	var rr := _get_autoload("ReactionResolver")
	rr.call("trigger_swirl_at_point", Vector2.ZERO, ELEM.PYRO, 140.0, 30.0, null)
	_assert_approx(float(hc7.get("all_res_shred_timer")), 6.0, 0.1, "S4-U7: wind_viridescent_shred 施加 6.0s all_res_shred_timer")
	_assert_approx(electro_res_base - float(hc7.call("get_effective_electro_res")), 0.30, 0.005, "S4-U7: 翠绿减抗降低 30% 雷抗")
	var pyro_shredded := float(hc7.call("apply_elemental_damage", 100.0, ELEM.PYRO, false, false))
	_assert_approx(pyro_shredded / maxf(1.0, pyro_base), 1.30, 0.02, "S4-U7: 翠绿减抗使非雷元素伤害提升至 1.30x")
	await _cleanup_host(h7)

	# (8) elem_chain_pyro（大范围锁敌小爆炸 + 满层大范围爆炸 + 玩家较小自伤）
	var h8 := await _create_host()
	var pylon8 := _spawn_pylon(h8, ELEM.PYRO, Vector2.ZERO, true)
	var player8 := _spawn_player(h8, Vector2(290.0, 0.0))
	var enemies8: Array[Node2D] = []
	for idx8 in range(6):
		var ang8 := (TAU / 6.0) * float(idx8)
		enemies8.append(_spawn_dummy_enemy(h8, Vector2.from_angle(ang8) * 180.0))
	var splash_e8 := _spawn_dummy_enemy(h8, Vector2(180.0, 82.0))
	await _step_frames(1)

	pylon8.call("receive_electro_hit", "test", false)
	await _step_frames(1)
	_assert(
		get_nodes_in_group("fireballs").size() == 0 and int(pylon8.get("_last_normal_blast_count")) == 3,
		"S4-U8: 无升级时火桩常规反应大范围锁敌小爆炸 3 次"
	)

	_apply_upgrade_by_id("elem_chain_pyro")
	var splash_hc8 := splash_e8.get_node("HealthComponent")
	var splash_hp_before := float(splash_hc8.get("current_health"))
	_step_subtree(pylon8, 0.55, 0.05)
	pylon8.call("receive_electro_hit", "test", false)
	await _step_frames(1)
	_assert(int(pylon8.get("_last_normal_blast_count")) == 5, "S4-U8: elem_chain_pyro 使火桩常规反应锁敌小爆炸提升至 5 次")
	_assert(float(splash_hc8.get("current_health")) < splash_hp_before - 40.0, "S4-U8: elem_chain_pyro 扩大单次小爆炸半径至 95px 命中附近敌人")

	# 满层大范围爆炸：300px 内敌人掉血，且 200px 处玩家受到较小自伤 (8.0)
	var p8_hp_before := float(player8.get("current_health"))
	var ult_e8 := _spawn_dummy_enemy(h8, Vector2(-280.0, 0.0))
	await _step_frames(1)
	var ult_hc8 := ult_e8.get_node("HealthComponent")
	var ult_hp_before := float(ult_hc8.get("current_health"))
	pylon8.call("add_charge", 4)
	await _step_frames(1)
	_assert(float(ult_hc8.get("current_health")) < ult_hp_before - 100.0, "S4-U8: 火桩满层触发 320px 大范围爆炸")
	_assert_approx(p8_hp_before - float(player8.get("current_health")), 8.0, 0.1, "S4-U8: 火桩满层爆炸对范围内玩家仅造成较小自伤 (8 HP)")
	await _cleanup_host(h8)

	# (9) elem_lunar_resonance
	var h9 := await _create_host()
	var p_hydro := _spawn_pylon(h9, ELEM.HYDRO, Vector2.ZERO, true)
	var _e9 := _spawn_dummy_enemy(h9, Vector2(60, 0))
	await _step_frames(1)
	_assert(int(p_hydro.call("get_effective_max_charges")) == 4, "S4-U9: 无升级时水桩需要 4 层充能")
	_apply_upgrade_by_id("elem_lunar_resonance")
	_assert(int(p_hydro.call("get_effective_max_charges")) == 3, "S4-U9: elem_lunar_resonance 使水桩仅需 3 层充能")

	var lunar_hits := {"count": 0}
	var on_lunar9 := func(_pos: Vector2, _dmg: float, _crit: bool) -> void:
		lunar_hits["count"] = int(lunar_hits["count"]) + 1
	eb.connect("lunar_bolt_struck", on_lunar9)
	p_hydro.call("add_charge", 3)
	await _step_frames(2)
	_assert(bool(p_hydro.call("is_on_cooldown")), "S4-U9: 水桩满 3 层即触发终极召唤雷暴云")

	var cloud9: Node2D = null
	for ch in h9.get_children():
		if _script_global_name(ch) == "LunarStormCloud":
			cloud9 = ch as Node2D
			break
	_assert(cloud9 != null and int(cloud9.get("_max_expected_strikes")) == 5, "S4-U9: LunarStormCloud 预期落雷次数 +1 (4 -> 5)")
	_step_subtree(h9, 8.0, 0.05)
	_assert(int(lunar_hits["count"]) == 5, "S4-U9: 雷暴云实际降下 5 道月雷 (原始 4 + 额外 1)")
	eb.disconnect("lunar_bolt_struck", on_lunar9)
	await _cleanup_host(h9)

	# (10) elem_lush_frenzy
	var h10 := await _create_host()
	var e10_a := _spawn_dummy_enemy(h10, Vector2(0, 0))
	var e10_b := _spawn_dummy_enemy(h10, Vector2(220, 0))
	var e10_splash := _spawn_dummy_enemy(h10, Vector2(0, 95))
	await _step_frames(1)

	var seed_packed := load("res://scenes/world/GrassSeed.tscn") as PackedScene
	var seed_base := seed_packed.instantiate() as Node2D
	h10.add_child(seed_base)
	seed_base.call("setup", Vector2.ZERO, false, false, -1.0)
	_assert_approx(float(seed_base.call("get_explosion_radius")), 75.0, 0.1, "S4-U10: 无升级时普通草种子半径 75px")
	seed_base.queue_free()
	await _step_frames(1)

	_apply_upgrade_by_id("elem_lush_frenzy")
	var seed_up := seed_packed.instantiate() as Node2D
	h10.add_child(seed_up)
	seed_up.call("setup", Vector2(0, 0), false, false, -1.0)
	_assert_approx(float(seed_up.call("get_explosion_radius")), 112.5, 0.1, "S4-U10: elem_lush_frenzy 使草种子爆炸半径 +50% (112.5px)")

	var hc10_a := e10_a.get_node("HealthComponent")
	var hc10_b := e10_b.get_node("HealthComponent")
	var hc10_s := e10_splash.get_node("HealthComponent")
	var hp_a0 := float(hc10_a.get("current_health"))
	var hp_b0 := float(hc10_b.get("current_health"))
	var hp_s0 := float(hc10_s.get("current_health"))

	seed_up.call("trigger_hyperbloom", false)
	_step_subtree(h10, 1.2, 0.03)
	await _step_frames(2)
	_assert(float(hc10_a.get("current_health")) < hp_a0 and float(hc10_s.get("current_health")) < hp_s0, "S4-U10: +50% 半径爆炸命中 95px 外目标")
	_assert(float(hc10_b.get("current_health")) < hp_b0, "S4-U10: 超绽放命中首个目标后弹射 1 次并命中第二目标")
	await _cleanup_host(h10)


# ------------------------------------------------------------------------------
# S5: 全闭环 UI (TitleScreen / Pause / ResultScreen / Endless) 与 F1/F2/F3 热键
# ------------------------------------------------------------------------------
func _test_s5_full_loop_ui_and_debug_hotkeys() -> void:
	print("[S5] 验证 TitleScreen、Sandbox Esc、Pause、ResultScreen、Endless 兜底与 F1/F2/F3 热键...")
	var gm := _get_autoload("GameManager")
	var eb := _get_autoload("EventBus")

	# 1. TitleScreen 选关 1..5 -> start_new_run -> return_to_title -> enter_sandbox -> Esc 暂停
	_reset_global_state(true)
	gm.call("return_to_title")
	await _wait_for_scene_change(4)
	var title := current_scene
	_assert(title != null and int(gm.get("current_state")) == 0, "S5: TitleScreen 加载并设置 GameState.TITLE")

	await _tap_key(KEY_D)
	await _tap_key(KEY_D)
	_assert(int(title.get("selected_start_room")) == 3, "S5: TitleScreen 按 D 两次选中 Room 3")
	await _tap_key(KEY_A)
	_assert(int(title.get("selected_start_room")) == 2, "S5: TitleScreen 按 A 返回 Room 2")
	await _tap_key(KEY_SPACE)
	await _wait_for_scene_change(4)
	_assert(current_scene.name == "DungeonRoom" and int(gm.get("current_room_index")) == 2 and int(gm.get("current_state")) == 1, "S5: TitleScreen 回车/空格启动所选 Room 2")

	gm.call("return_to_title")
	await _wait_for_scene_change(4)
	title = current_scene
	await _tap_key(KEY_S)
	await _tap_key(KEY_S)
	_assert(int(title.get("selected_menu_idx")) == 2, "S5: TitleScreen 按 S 两次高亮 Sandbox 选项")
	await _tap_key(KEY_ENTER)
	await _wait_for_scene_change(4)
	_assert(current_scene.name == "Stage1Arena" and int(gm.get("current_state")) == 1, "S5: enter_sandbox() 加载 Stage1Arena 且状态为 PLAYING")
	await _tap_action("pause_game")
	_assert(paused == true and bool(gm.get("is_paused")) and int(gm.get("current_state")) == 3, "S5: Sandbox 中 Esc 正常暂停")
	await _tap_action("pause_game")
	_assert(paused == false and not bool(gm.get("is_paused")) and int(gm.get("current_state")) == 1, "S5: Sandbox 中再次 Esc 恢复")

	# 2. DungeonRoom 中 F1/F2/F3 与 Esc Pause Overlay 导航 (Resume / Restart / Return to Title)
	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	var room1 := current_scene
	var hud1 := room1.get_node("HUD") as CanvasLayer

	await _tap_action("debug_god_mode")
	_assert(bool(gm.get("god_mode")) == true, "S5: F2 开启 god_mode")
	await _tap_action("debug_god_mode")
	_assert(bool(gm.get("god_mode")) == false, "S5: F2 关闭 god_mode")

	_assert(not bool(hud1.call("is_debug_panel_visible")), "S5: HUD 调试面板默认隐藏")
	await _tap_action("toggle_debug")
	await _step_frames(2)
	var dbg_txt := str(hud1.call("get_debug_text"))
	_assert(bool(hud1.call("is_debug_panel_visible")) and dbg_txt.contains("ObjectPool") and dbg_txt.contains("Active:") and dbg_txt.contains("Pooled:") and dbg_txt.contains("Hits:") and dbg_txt.contains("Misses:"), "S5: F3 打开调试面板并展示 ObjectPool 统计")

	await _tap_action("pause_game")
	_assert(paused == true and bool(hud1.call("is_pause_overlay_visible")), "S5: Esc 打开 PauseOverlay 并暂停游戏")
	await _tap_key(KEY_ENTER) # Resume
	_assert(paused == false and not bool(hud1.call("is_pause_overlay_visible")), "S5: PauseOverlay 选择 Resume 恢复游戏")

	await _tap_action("pause_game")
	await _tap_key(KEY_S) # index 1: Restart
	await _tap_key(KEY_ENTER)
	await _wait_for_scene_change(4)
	_assert(current_scene.name == "DungeonRoom" and int(gm.get("current_room_index")) == 1 and paused == false, "S5: PauseOverlay 选择 Restart 重开当前局")

	await _tap_action("pause_game")
	await _tap_key(KEY_S)
	await _tap_key(KEY_S) # index 2: Return to Title
	await _tap_key(KEY_SPACE)
	await _wait_for_scene_change(4)
	_assert(int(gm.get("current_state")) == 0, "S5: PauseOverlay 选择 Return to Title 返回主菜单")

	# 3. F1 跳关 + Draft + Room 5 F1 直接 Victory -> ResultScreen -> Enter Endless Mode & 全满词条兜底
	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	await _tap_action("debug_skip_room")
	await _step_frames(2)
	var draft1 := current_scene.get_node("UpgradeDraftUI") as CanvasLayer
	_assert(draft1.visible and paused == true, "S5: Room 1 按 F1 清场并打开 UpgradeDraftUI")
	await _tap_action("debug_skip_room")
	await _wait_for_scene_change(4)
	_assert(int(gm.get("current_room_index")) == 2 and paused == false, "S5: Draft 中按 F1 自动选卡并推进至 Room 2")

	gm.call("start_new_run", 5, false)
	await _wait_for_scene_change(4)
	await _tap_action("debug_skip_room")
	await _wait_for_scene_change(4)
	var res_vic := current_scene
	_assert(int(gm.get("current_state")) == 4 and bool(gm.get("run_victory")) == true, "S5: 非无尽 Room 5 按 F1 直接进入 Victory ResultScreen")
	var vic_opts: Array = res_vic.call("get_options")
	_assert(vic_opts.size() == 3 and str(vic_opts[0].get("action", "")) == "endless", "S5: Victory ResultScreen 首选项为 Enter Endless Mode")

	await _tap_key(KEY_ENTER)
	await _wait_for_scene_change(4)
	_assert(current_scene.name == "DungeonRoom" and bool(gm.get("is_endless_mode")) == true and int(gm.get("current_room_index")) >= 6, "S5: Victory 进入无尽模式 Room 6+")

	for path in gm.get("UPGRADE_DATA_PATHS"):
		gm.call("apply_upgrade", ResourceLoader.load(str(path)))
	_assert((gm.get("active_upgrades") as Dictionary).size() == 10, "S5: 已持有全部 10 个词条")
	var endless_draft := current_scene.get_node("UpgradeDraftUI") as CanvasLayer
	endless_draft.call("open_draft", "rope")
	await _step_frames(1)
	_assert(endless_draft.visible and (endless_draft.get("current_cards") as Array).size() == 3, "S5: 全满 10 词条时 UpgradeDraftUI 仍返回 3 张有效堆叠卡片")
	await _tap_key(KEY_SPACE)
	await _wait_for_scene_change(4)
	_assert(int(gm.get("current_room_index")) == 7 and paused == false, "S5: 无尽模式全满词条确认选卡后顺利推进至 Room 7")

	# 4. Defeat -> Restart
	eb.emit_signal("player_died")
	await _wait_for_scene_change(4)
	var res_def := current_scene
	_assert(int(gm.get("current_state")) == 4 and bool(gm.get("run_victory")) == false, "S5: player_died 触发 Defeat ResultScreen")
	var def_opts: Array = res_def.call("get_options")
	_assert(def_opts.size() == 2 and str(def_opts[0].get("action", "")) == "restart", "S5: Defeat ResultScreen 首选项为 Restart Run")
	await _tap_key(KEY_ENTER)
	await _wait_for_scene_change(4)
	_assert(current_scene.name == "DungeonRoom" and int(gm.get("current_state")) == 1, "S5: Defeat ResultScreen 按 Enter 成功重开 Run")

	await _cleanup_current_scene()
