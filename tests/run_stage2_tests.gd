extends SceneTree
## Stage 1 全键盘副键位 + Stage 2 全量无头黑盒自动化验收测试套件 (T1 - T7)
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "D:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/run_stage2_tests.gd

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


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	# 等待一帧确保所有 Autoload (_ready) 初始化完成
	await physics_frame
	await process_frame

	print("============================================================")
	print("[Stage2Tests] 开始执行 T1 - T7 黑盒验收测试...")
	print("============================================================")

	await _test_t1_input_map()
	await _test_t2_gauge_decay_and_refresh()
	await _test_t3_icd_and_bypass()
	await _test_t4_reactions_and_swirl()
	await _test_t5_pylons_caster_and_7_bridges()
	await _test_t6_lunar_vfx_and_wind_skill()
	await _test_t7_stage1_arena_integration()

	_reset_global_state()

	print("============================================================")
	print("[Stage2Tests] 总结: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  FAILED: ", msg)
		quit(1)
	else:
		print("[Stage2Tests] ALL TESTS PASSED")
		quit(0)


# ------------------------------------------------------------------------------
# 通用断言与场景/时间辅助工具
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


func _create_host() -> Node2D:
	_reset_global_state()
	var host := Node2D.new()
	host.name = "TestHost"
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
	Input.flush_buffered_events()
	_reset_global_state()


func _reset_global_state() -> void:
	Engine.time_scale = 1.0
	paused = false
	var gm := _get_autoload("GameManager")
	if gm != null:
		gm.set("is_paused", false)
		gm.set("god_mode", false)
		gm.set("_slowmo_active", false)
		gm.set("_slowmo_scale", 1.0)
		gm.set("_hitstop_active", false)


func _get_autoload(autoload_name: String) -> Node:
	return root.get_node_or_null(autoload_name)


func _spawn_enemy(host: Node, pos: Vector2, is_dummy: bool = false) -> Node2D:
	var packed := load("res://scenes/enemies/TestEnemy.tscn") as PackedScene
	if packed == null:
		return null
	var enemy := packed.instantiate() as Node2D
	enemy.set("is_dummy", is_dummy)
	enemy.global_position = pos
	host.add_child(enemy)
	return enemy


func _spawn_player(host: Node, pos: Vector2) -> Node2D:
	var packed := load("res://scenes/player/Player.tscn") as PackedScene
	if packed == null:
		return null
	var player := packed.instantiate() as Node2D
	player.global_position = pos
	player.add_to_group("player")
	host.add_child(player)
	return player


func _spawn_pylon(host: Node, element: int, pos: Vector2, is_wild: bool = true) -> Node2D:
	var packed := load("res://scenes/world/ElementalPylon.tscn") as PackedScene
	if packed == null:
		return null
	var pylon := packed.instantiate() as Node2D
	pylon.global_position = pos
	host.add_child(pylon)
	if pylon.has_method("setup"):
		pylon.call("setup", element, is_wild)
	return pylon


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


func _release_all_test_actions() -> void:
	for act in [
		"move_up", "move_down", "move_left", "move_right",
		"rope_hold", "dash", "cast_pylon", "cycle_element",
		"wind_skill", "pause_game", "toggle_rope_mode"
	]:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			_send_action(act, false)


func _action_has_key(action_name: String, key: Key) -> bool:
	if not InputMap.has_action(action_name):
		return false
	for ev in InputMap.action_get_events(action_name):
		if ev is InputEventKey:
			var kev := ev as InputEventKey
			if kev.keycode == key or kev.physical_keycode == key:
				return true
	return false


func _action_has_mouse_button(action_name: String, btn: MouseButton) -> bool:
	if not InputMap.has_action(action_name):
		return false
	for ev in InputMap.action_get_events(action_name):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == btn:
			return true
	return false


# ------------------------------------------------------------------------------
# T1: 全键盘主副键位 InputMap 与默认出线模式验证
# ------------------------------------------------------------------------------
func _test_t1_input_map() -> void:
	print("[T1] 验证全键盘主副键位与 Stage 1 默认出线手感...")
	var expected_keys := {
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"rope_hold": [KEY_SPACE, KEY_J],
		"toggle_rope_mode": [KEY_T],
		"dash": [KEY_SHIFT, KEY_K],
		"cast_pylon": [KEY_Q, KEY_U],
		"cycle_element": [KEY_TAB, KEY_I],
		"select_element_pyro": [KEY_1],
		"select_element_hydro": [KEY_2],
		"select_element_cryo": [KEY_3],
		"select_element_dendro": [KEY_4],
		"wind_skill": [KEY_E, KEY_L],
		"pause_game": [KEY_ESCAPE],
		"reset_arena": [KEY_R],
		"spawn_wave": [KEY_G],
		"debug_skip_room": [KEY_F1],
		"debug_god_mode": [KEY_F2],
		"toggle_debug": [KEY_F3],
	}
	for action_name in expected_keys.keys():
		_assert(InputMap.has_action(action_name), "T1: InputMap 包含动作 %s" % action_name)
		for key in expected_keys[action_name]:
			_assert(_action_has_key(action_name, key), "T1: 动作 %s 绑定按键 %s" % [action_name, OS.get_keycode_string(key)])
	_assert(_action_has_mouse_button("rope_hold", MOUSE_BUTTON_RIGHT), "T1: rope_hold 保留鼠标右键")

	# 验证默认按住 Space/J 出线、松开收线，T 键切换常驻自动拖线
	var host := _create_host()
	var player := _spawn_player(host, Vector2.ZERO)
	await _step_frames(2)
	var rope := player.get_node_or_null("ArcRopeSystem")
	_assert(rope != null, "T1: Player 包含 ArcRopeSystem 子节点")
	if rope != null:
		_assert(bool(rope.get("hold_mode")) == true, "T1: 默认 hold_mode == true")
		_send_action("rope_hold", true)
		await _step_frames(2)
		_assert(bool(rope.get("is_emitting")) == true, "T1: 按住 rope_hold 后出线")
		_send_action("rope_hold", false)
		await _step_frames(2)
		_assert(bool(rope.get("is_emitting")) == false, "T1: 松开 rope_hold 后收线")
		await _tap_action("toggle_rope_mode")
		await _step_frames(1)
		_assert(bool(rope.get("hold_mode")) == false and bool(rope.get("is_emitting")) == true, "T1: T 键切换常驻自动拖线")
		var gm_t1 := _get_autoload("GameManager")
		if gm_t1 != null and gm_t1.has_method("set_rope_hold_mode"):
			gm_t1.call("set_rope_hold_mode", true)
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# T2: 1U (9.5s) / 2U (12.0s) 线性衰减与同元素取高值刷新
# ------------------------------------------------------------------------------
func _test_t2_gauge_decay_and_refresh() -> void:
	print("[T2] 验证 1U / 2U 元素量线性衰减与高值刷新...")
	var host := _create_host()
	var enemy := _spawn_enemy(host, Vector2(200, 0), true)
	await _step_frames(1)

	var ec := enemy.get_node_or_null("ElementalComponent") as Node
	_assert(ec != null, "T2: TestEnemy 挂载了 ElementalComponent")
	if ec == null:
		await _cleanup_host(host)
		return

	# 1. 弱元素 1U (9.5s, ~0.105U/s)
	ec.apply_element(ELEM.PYRO, 1.0, "test_t2", true)
	_assert_approx(ec.get_aura_gauge(ELEM.PYRO), 1.0, 0.01, "T2: 施加 1U 火元素")
	_step_subtree(enemy, 9.0, 0.05)
	_assert(ec.has_aura(ELEM.PYRO), "T2: 1U 火在 9.0s 时仍存活")
	_assert_approx(ec.get_aura_gauge(ELEM.PYRO), 1.0 - (9.0 / 9.5), 0.02, "T2: 1U 火在 9.0s 时剩余 ~0.053U")
	_step_subtree(enemy, 0.7, 0.05)
	_assert(not ec.has_aura(ELEM.PYRO), "T2: 1U 火在 9.7s 时已衰减消失")

	# 2. 强元素 2U (12.0s, ~0.167U/s)
	ec.apply_element(ELEM.HYDRO, 2.0, "test_t2", true)
	_assert_approx(ec.get_aura_gauge(ELEM.HYDRO), 2.0, 0.01, "T2: 施加 2U 水元素")
	_step_subtree(enemy, 11.5, 0.05)
	_assert(ec.has_aura(ELEM.HYDRO), "T2: 2U 水在 11.5s 时仍存活")
	_assert_approx(ec.get_aura_gauge(ELEM.HYDRO), 2.0 - (11.5 * (2.0 / 12.0)), 0.02, "T2: 2U 水在 11.5s 时剩余 ~0.083U")
	_step_subtree(enemy, 0.7, 0.05)
	_assert(not ec.has_aura(ELEM.HYDRO), "T2: 2U 水在 12.2s 时已衰减消失")

	# 3. 同元素取高值刷新（低不覆高、高刷新低）
	ec.apply_element(ELEM.PYRO, 2.0, "test_t2", true)
	ec.apply_element(ELEM.PYRO, 1.0, "test_t2", true)
	_assert_approx(ec.get_aura_gauge(ELEM.PYRO), 2.0, 0.02, "T2: 2U 上施加 1U 保持 ~2U")

	_step_subtree(enemy, 9.0, 0.05) # 剩余 ~0.5U
	_assert(ec.get_aura_gauge(ELEM.PYRO) < 0.7, "T2: 2U 经过 9.0s 后低于 0.7U")
	ec.apply_element(ELEM.PYRO, 2.0, "test_t2", true)
	_assert_approx(ec.get_aura_gauge(ELEM.PYRO), 2.0, 0.02, "T2: 低余量上重新施加 2U 刷新至 2U")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# T3: 独立 2.5s / 3-hit ICD 与无 ICD 特权验证
# ------------------------------------------------------------------------------
func _test_t3_icd_and_bypass() -> void:
	print("[T3] 验证 2.5s / 3-hit 独立 ICD 与无 ICD 特权...")
	var host := _create_host()
	var enemy_a := _spawn_enemy(host, Vector2(200, 0), true)
	var enemy_b := _spawn_enemy(host, Vector2(360, 0), true)
	var enemy_c := _spawn_enemy(host, Vector2(520, 0), true)
	await _step_frames(1)

	var ec_a := enemy_a.get_node("ElementalComponent") as Node
	var ec_b := enemy_b.get_node("ElementalComponent") as Node
	var ec_c := enemy_c.get_node("ElementalComponent") as Node

	# 1. 目标 A 先挂 1U 火，arc_rope 连续 4 次命中 (bypass_icd=false)
	ec_a.apply_element(ELEM.PYRO, 1.0, "setup", true)
	var r1: Dictionary = ec_a.apply_element(ELEM.ELECTRO, 1.0, "arc_rope", false)
	var r2: Dictionary = ec_a.apply_element(ELEM.ELECTRO, 1.0, "arc_rope", false)
	var r3: Dictionary = ec_a.apply_element(ELEM.ELECTRO, 1.0, "arc_rope", false)
	var r4: Dictionary = ec_a.apply_element(ELEM.ELECTRO, 1.0, "arc_rope", false)

	_assert(bool(r1["icd_passed"]) == true and (r1["reactions"] as Array).has("overload"), "T3: arc_rope 第1击通过 ICD 并触发超载")
	_assert(bool(r2["icd_passed"]) == false and bool(r2["applied"]) == false, "T3: arc_rope 第2击被 ICD 阻断")
	_assert(bool(r3["icd_passed"]) == false and bool(r3["applied"]) == false, "T3: arc_rope 第3击被 ICD 阻断")
	_assert(bool(r4["icd_passed"]) == true and ec_a.has_aura(ELEM.ELECTRO), "T3: arc_rope 第4击重置计数并成功挂雷")

	# 2. 同目标不同 source_key、同 source_key 不同目标均独立计数
	var r_other_src: Dictionary = ec_a.apply_element(ELEM.CRYO, 1.0, "other_source", false)
	var r_other_tgt: Dictionary = ec_b.apply_element(ELEM.ELECTRO, 1.0, "arc_rope", false)
	_assert(bool(r_other_src["icd_passed"]) == true, "T3: 同目标不同 source_key 独立 ICD 通过")
	_assert(bool(r_other_tgt["icd_passed"]) == true, "T3: 同 source_key 不同目标独立 ICD 通过")

	# 3. 2.5s 时间窗口到期后重置
	var c1: Dictionary = ec_c.apply_element(ELEM.ELECTRO, 1.0, "arc_rope", false)
	var c2: Dictionary = ec_c.apply_element(ELEM.ELECTRO, 1.0, "arc_rope", false)
	_assert(bool(c1["icd_passed"]) == true and bool(c2["icd_passed"]) == false, "T3: 目标 C 第1击通过、第2击受阻")
	_step_subtree(enemy_c, 2.6, 0.05)
	var c_after: Dictionary = ec_c.apply_element(ELEM.ELECTRO, 1.0, "arc_rope", false)
	_assert(bool(c_after["icd_passed"]) == true, "T3: 2.5s 超时后 arc_rope 重新通过 ICD")

	# 4. bypass_icd = true 连续命中 100% 附着
	for src in ["lightning_zone", "wind_swirl", "pylon_pulse"]:
		var enemy_bp := _spawn_enemy(host, Vector2(680, 0), true)
		await _step_frames(1)
		var ec_bp := enemy_bp.get_node("ElementalComponent") as Node
		var all_passed := true
		for _hit in range(4):
			ec_bp.set_or_refresh_aura(ELEM.PYRO, 1.0)
			var elem_to_apply := ELEM.ANEMO if src == "wind_swirl" else ELEM.ELECTRO
			var rb: Dictionary = ec_bp.apply_element(elem_to_apply, 1.0, src, true)
			if not bool(rb["icd_passed"]) or not bool(rb["applied"]):
				all_passed = false
		_assert(all_passed, "T3: %s (bypass_icd=true) 连续 4 次 100%% 生效" % src)

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# T4: 反应消耗、水雷共存、激化/燃烧/超绽放与风扩散
# ------------------------------------------------------------------------------
func _test_t4_reactions_and_swirl() -> void:
	print("[T4] 验证 1:1 超载、水雷共存、激化、燃烧、绽放超绽放与风扩散优先级...")
	var host := _create_host()
	var e1 := _spawn_enemy(host, Vector2(0, 0), true)
	var e2 := _spawn_enemy(host, Vector2(200, 0), true)
	var e3 := _spawn_enemy(host, Vector2(400, 0), true)
	var e4 := _spawn_enemy(host, Vector2(600, 0), true)
	await _step_frames(1)

	# 1. 1:1 超载 (2U Pyro + 1U Electro -> 1U Pyro 剩余)
	var ec1 := e1.get_node("ElementalComponent") as Node
	ec1.apply_element(ELEM.PYRO, 2.0, "t4", true)
	var ov_res: Dictionary = ec1.apply_element(ELEM.ELECTRO, 1.0, "t4", true)
	_assert((ov_res["reactions"] as Array).has("overload"), "T4: 2U火 + 1U雷触发超载")
	_assert_approx(ec1.get_aura_gauge(ELEM.PYRO), 1.0, 0.05, "T4: 超载 1:1 消耗后剩余 1U 火")
	_assert(not ec1.has_aura(ELEM.ELECTRO), "T4: 超载后雷元素耗尽")

	# 2. 水雷共存 (1.2U 水 + 1.2U 雷 -> 两者共存，首跳各扣 0.4U -> ~0.8U，3跳后归零)
	var ec2 := e2.get_node("ElementalComponent") as Node
	ec2.apply_element(ELEM.HYDRO, 1.2, "t4", true)
	var ec_res: Dictionary = ec2.apply_element(ELEM.ELECTRO, 1.2, "t4", true)
	_assert((ec_res["reactions"] as Array).has("electro_charged"), "T4: 水+雷触发感电")
	_assert(ec2.has_aura(ELEM.HYDRO) and ec2.has_aura(ELEM.ELECTRO), "T4: 水雷共存")
	_assert_approx(ec2.get_aura_gauge(ELEM.HYDRO), 0.8, 0.05, "T4: 首跳后水余 ~0.8U")
	_assert_approx(ec2.get_aura_gauge(ELEM.ELECTRO), 0.8, 0.05, "T4: 首跳后雷余 ~0.8U")
	_step_subtree(e2, 2.2, 0.05) # 完成后续 2 次 1.0s 跳电（共 3 跳）
	_assert(not ec2.has_aura(ELEM.HYDRO) and not ec2.has_aura(ELEM.ELECTRO), "T4: 3 次感电跳电后水雷归零")

	# 3. 草+雷激化 +35% 雷伤校验
	var hc_base := e3.get_node("HealthComponent") as Node
	var base_dmg := float(hc_base.apply_electro_damage(100.0, 0, false, true))
	var ec4 := e4.get_node("ElementalComponent") as Node
	var hc4 := e4.get_node("HealthComponent") as Node
	ec4.apply_element(ELEM.DENDRO, 1.0, "t4", true)
	var q_res: Dictionary = ec4.apply_element(ELEM.ELECTRO, 1.0, "t4", true)
	_assert((q_res["reactions"] as Array).has("aggravate") and ec4.has_quicken(), "T4: 草+雷触发原激化状态")
	var quicken_dmg := float(hc4.apply_electro_damage(100.0, 0, false, true))
	_assert_approx(quicken_dmg / maxf(1.0, base_dmg), 1.35, 0.05, "T4: 激化状态提供 +35%% 雷伤乘区")

	# 4. 燃烧（火+草）
	var e_burn := _spawn_enemy(host, Vector2(800, 0), false)
	await _step_frames(1)
	var ec_burn := e_burn.get_node("ElementalComponent") as Node
	var hc_burn := e_burn.get_node("HealthComponent") as Node
	var hp_before_burn := float(hc_burn.get("current_health"))
	ec_burn.apply_element(ELEM.DENDRO, 1.0, "t4", true)
	var burn_res: Dictionary = ec_burn.apply_element(ELEM.PYRO, 1.0, "t4", true)
	_assert((burn_res["reactions"] as Array).has("burning") and float(ec_burn.get("burning_timer")) > 0.0, "T4: 火+草触发燃烧")
	_step_subtree(e_burn, 0.6, 0.05)
	_assert(float(hc_burn.get("current_health")) < hp_before_burn, "T4: 燃烧持续跳伤生效")

	# 5. 草+水生成 GrassSeed，再触发超绽放追踪导弹
	var e_bloom := _spawn_enemy(host, Vector2(0, 300), true)
	var e_target := _spawn_enemy(host, Vector2(45, 300), false)
	await _step_frames(1)
	var ec_bloom := e_bloom.get_node("ElementalComponent") as Node
	var hc_target := e_target.get_node("HealthComponent") as Node
	var hp_before_hb := float(hc_target.get("current_health"))
	ec_bloom.apply_element(ELEM.DENDRO, 1.0, "t4", true)
	var bloom_res: Dictionary = ec_bloom.apply_element(ELEM.HYDRO, 1.0, "t4", true)
	await _step_frames(2)
	var cores := get_nodes_in_group("dendro_cores")
	_assert((bloom_res["reactions"] as Array).has("bloom") and cores.size() >= 1, "T4: 草+水生成 GrassSeed")
	if cores.size() >= 1:
		var seed_node := cores[cores.size() - 1]
		if seed_node.has_method("trigger_hyperbloom"):
			seed_node.call("trigger_hyperbloom", false)
		_step_subtree(host, 1.2, 0.03)
		await _step_frames(2)
		_assert(float(hc_target.get("current_health")) < hp_before_hb, "T4: GrassSeed 超绽放追踪并命中目标")

	# 6. 风扩散：0.5U 消耗、140px 范围、火>水>雷>冰 优先级、水雷双扩散
	var swirl_center := _spawn_enemy(host, Vector2(0, -350), true)
	var swirl_near := _spawn_enemy(host, Vector2(130, -350), true) # <= 140px
	var swirl_far := _spawn_enemy(host, Vector2(160, -350), true)  # > 140px
	await _step_frames(1)
	var ec_sc := swirl_center.get_node("ElementalComponent") as Node
	var ec_sn := swirl_near.get_node("ElementalComponent") as Node
	var ec_sf := swirl_far.get_node("ElementalComponent") as Node
	ec_sc.set_or_refresh_aura(ELEM.HYDRO, 1.0)
	ec_sc.set_or_refresh_aura(ELEM.ELECTRO, 1.0)
	ec_sc.set_or_refresh_aura(ELEM.PYRO, 1.0)
	var sw_res: Dictionary = ec_sc.apply_element(ELEM.ANEMO, 1.0, "wind_swirl", true)
	_assert(int(sw_res["infused_element"]) == ELEM.PYRO, "T4: 风扩散染色优先级 火 > 水 > 雷 > 冰")
	_assert_approx(ec_sc.get_aura_gauge(ELEM.PYRO), 0.5, 0.05, "T4: 风扩散消耗 0.5U")
	_assert(ec_sn.get_active_elements().size() > 0 or float(swirl_near.get_node("HealthComponent").get("current_health")) < 1000.0, "T4: 130px 邻居受到风扩散传播")
	_assert(ec_sf.get_active_elements().is_empty() and is_equal_approx(float(swirl_far.get_node("HealthComponent").get("current_health")), 1000.0), "T4: 160px (>140px) 邻居不受风扩散影响")

	# 水雷共存双扩散校验
	var dual_center := _spawn_enemy(host, Vector2(0, -550), true)
	var dual_near := _spawn_enemy(host, Vector2(100, -550), true)
	await _step_frames(1)
	var ec_dc := dual_center.get_node("ElementalComponent") as Node
	var ec_dn := dual_near.get_node("ElementalComponent") as Node
	ec_dc.apply_element(ELEM.HYDRO, 1.2, "t4", true)
	ec_dc.apply_element(ELEM.ELECTRO, 1.2, "t4", true)
	var dual_res: Dictionary = ec_dc.apply_element(ELEM.ANEMO, 1.0, "wind_swirl", true)
	var dual_rx: Array = dual_res["reactions"]
	_assert(dual_rx.has("swirl_水") and dual_rx.has("swirl_雷"), "T4: 水雷共存下风触发双扩散")
	_assert(int(dual_res["infused_element"]) == ELEM.HYDRO, "T4: 水雷双扩散返回更高优先级 HYDRO")
	_assert(ec_dn.has_aura(ELEM.HYDRO) and ec_dn.has_aura(ELEM.ELECTRO), "T4: 邻居同时获得水雷双扩散附着")

	# 7. 回归测试：低血量非木桩敌人在同帧遭受致死超载 + 直伤雷击时，died 与 enemy_killed 仅发射一次
	var eb_t4 := _get_autoload("EventBus")
	var dd_rope := _spawn_enemy(host, Vector2(-700, 450), false)
	var dd_bolt := _spawn_enemy(host, Vector2(-700, -450), false)
	await _step_frames(1)

	var rope_death_state := {"died": 0, "killed": 0}
	var hc_dd_rope := dd_rope.get_node("HealthComponent") as Node
	var ec_dd_rope := dd_rope.get_node("ElementalComponent") as Node
	hc_dd_rope.set("current_health", 20.0)
	ec_dd_rope.apply_element(ELEM.PYRO, 1.0, "t4_dd", true)
	var on_dd_rope_died := func() -> void:
		rope_death_state["died"] = int(rope_death_state["died"]) + 1
	var on_dd_rope_killed := func(_pos: Vector2) -> void:
		rope_death_state["killed"] = int(rope_death_state["killed"]) + 1
	hc_dd_rope.connect("died", on_dd_rope_died)
	eb_t4.connect("enemy_killed", on_dd_rope_killed)
	dd_rope.call("apply_rope_tick", 30.0, 2)
	await _step_frames(1)
	eb_t4.disconnect("enemy_killed", on_dd_rope_killed)
	_assert(int(rope_death_state["died"]) == 1 and int(rope_death_state["killed"]) == 1, "T4 回归: apply_rope_tick 同帧致死超载+直伤仅触发一次 died 与 enemy_killed")

	var bolt_death_state := {"died": 0, "killed": 0}
	var hc_dd_bolt := dd_bolt.get_node("HealthComponent") as Node
	var ec_dd_bolt := dd_bolt.get_node("ElementalComponent") as Node
	hc_dd_bolt.set("current_health", 20.0)
	ec_dd_bolt.apply_element(ELEM.PYRO, 1.0, "t4_dd", true)
	var on_dd_bolt_died := func() -> void:
		bolt_death_state["died"] = int(bolt_death_state["died"]) + 1
	var on_dd_bolt_killed := func(_pos: Vector2) -> void:
		bolt_death_state["killed"] = int(bolt_death_state["killed"]) + 1
	hc_dd_bolt.connect("died", on_dd_bolt_died)
	eb_t4.connect("enemy_killed", on_dd_bolt_killed)
	dd_bolt.call("apply_lightning_strike", 55.0)
	await _step_frames(1)
	eb_t4.disconnect("enemy_killed", on_dd_bolt_killed)
	_assert(int(bolt_death_state["died"]) == 1 and int(bolt_death_state["killed"]) == 1, "T4 回归: apply_lightning_strike 同帧致死超载+直伤仅触发一次 died 与 enemy_killed")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# T5: ElementalPylon (0.45s 防抖/8s CD/5大终极)、PylonCaster 与 7 组双桩共鸣通道
# ------------------------------------------------------------------------------
func _test_t5_pylons_caster_and_7_bridges() -> void:
	print("[T5] 验证五大元素桩、PylonCaster、PylonLinkManager 与 7 组共鸣通道...")
	var host := _create_host()
	var link_mgr := _get_autoload("PylonLinkManager")
	_assert(link_mgr != null, "T5: PylonLinkManager Autoload 已注册")

	# 1. 0.45s 防抖、1-3 常规、4 终极爆发、8s 冷却
	var p_pyro := _spawn_pylon(host, ELEM.PYRO, Vector2(0, 0), true)
	var enemy_pyro := _spawn_enemy(host, Vector2(180, 0), true)
	await _step_frames(2)
	var pyro_hc := enemy_pyro.get_node("HealthComponent")
	var pyro_hp_before := float(pyro_hc.get("current_health"))

	var eb := _get_autoload("EventBus")
	var ult_state := {"count": 0}
	var on_charged := func(p: Node, _c: int, _mc: int, is_ult: bool) -> void:
		if p == p_pyro and is_ult:
			ult_state["count"] = int(ult_state["count"]) + 1
	eb.connect("pylon_charged", on_charged)

	var h1 := bool(p_pyro.call("receive_electro_hit", "arc_rope", false))
	_step_subtree(p_pyro, 0.10, 0.05)
	var h2_fast := bool(p_pyro.call("receive_electro_hit", "arc_rope", false))
	_assert(h1 == true and h2_fast == false and int(p_pyro.get("charges")) == 1, "T5: 0.45s 防抖阻断 0.1s 内重复受击")

	_step_subtree(p_pyro, 0.45, 0.05)
	var h2_ok := bool(p_pyro.call("receive_electro_hit", "arc_rope", false))
	_assert(h2_ok == true and int(p_pyro.get("charges")) == 2, "T5: 0.55s (>0.45s) 后充能至 2")
	_assert(
		get_nodes_in_group("fireballs").size() == 0
		and int(p_pyro.get("_last_normal_blast_count")) >= 1
		and float(pyro_hc.get("current_health")) < pyro_hp_before - 40.0,
		"T5: 火桩常规脉冲改为大范围锁敌小爆炸（不再抛射火球）"
	)

	_step_subtree(p_pyro, 0.50, 0.05)
	p_pyro.call("receive_electro_hit", "arc_rope", false) # 3
	_step_subtree(p_pyro, 0.50, 0.05)
	p_pyro.call("receive_electro_hit", "arc_rope", false) # 4 -> 终极
	await _step_frames(2)
	_assert(int(ult_state["count"]) == 1 and bool(p_pyro.call("is_on_cooldown")) == true, "T5: 火桩满 4 层触发终极爆发并进入 8s 冷却")

	_step_subtree(p_pyro, 0.60, 0.05)
	_assert(bool(p_pyro.call("receive_electro_hit", "arc_rope", false)) == false, "T5: 冷却期内禁止充能")
	_step_subtree(p_pyro, 7.60, 0.05) # 累计 > 8.0s
	_assert(bool(p_pyro.call("is_on_cooldown")) == false, "T5: 8.0s 后冷却结束")
	eb.disconnect("pylon_charged", on_charged)

	# 2. 其余 4 大元素桩终极爆发验证
	# 水桩 -> LunarStormCloud
	var p_hydro := _spawn_pylon(host, ELEM.HYDRO, Vector2(300, 0), true)
	var enemy_hydro := _spawn_enemy(host, Vector2(380, 0), true)
	await _step_frames(1)
	p_hydro.call("add_charge", 4)
	await _step_frames(2)
	var has_lunar_cloud := false
	var hydro_nodes: Array[Node] = []
	_collect_subtree(host, hydro_nodes)
	for child in hydro_nodes:
		if child.get_script() != null and str(child.get_script().get_global_name()) == "LunarStormCloud":
			has_lunar_cloud = true
	_assert(has_lunar_cloud, "T5: 水桩满 4 层召唤 LunarStormCloud")

	# 冰桩 -> 绝对零度冻结 + next_lightning_double
	var p_cryo := _spawn_pylon(host, ELEM.CRYO, Vector2(-300, 0), true)
	var enemy_cryo := _spawn_enemy(host, Vector2(-220, 0), true)
	await _step_frames(1)
	p_cryo.call("add_charge", 4)
	await _step_frames(2)
	var ec_cryo := enemy_cryo.get_node("ElementalComponent") as Node
	var hc_cryo := enemy_cryo.get_node("HealthComponent") as Node
	_assert(ec_cryo.is_frozen() and bool(hc_cryo.get("next_lightning_double")) == true, "T5: 冰桩满 4 层触发冻结与下次落雷翻倍易伤")

	# 草桩 -> 繁茂喷发 8+ 巨大强化草种子
	for c in get_nodes_in_group("dendro_cores"):
		c.queue_free()
	await _step_frames(1)
	var p_dendro := _spawn_pylon(host, ELEM.DENDRO, Vector2(0, 300), true)
	await _step_frames(1)
	p_dendro.call("add_charge", 4)
	await _step_frames(2)
	_assert(get_nodes_in_group("dendro_cores").size() >= 8 and float(p_dendro.get("lush_buff_timer")) > 0.0, "T5: 草桩满 4 层繁茂喷发生成 >=8 草种子并开启 6s 强化光环")

	# 风桩 -> 龙卷风暴聚怪
	var p_anemo := _spawn_pylon(host, ELEM.ANEMO, Vector2(0, -300), true)
	var enemy_anemo := _spawn_enemy(host, Vector2(220, -300), false)
	await _step_frames(1)
	var hc_anemo := enemy_anemo.get_node("HealthComponent") as Node
	hc_anemo.set("max_health", 2000.0)
	hc_anemo.set("current_health", 2000.0)
	var dist_before := enemy_anemo.global_position.distance_to(p_anemo.global_position)
	p_anemo.call("add_charge", 4)
	_step_subtree(host, 0.8, 0.05)
	await _step_frames(2)
	var dist_after := enemy_anemo.global_position.distance_to(p_anemo.global_position) if is_instance_valid(enemy_anemo) else 9999.0
	_assert(is_instance_valid(enemy_anemo) and dist_after < dist_before - 10.0, "T5: 风桩满 4 层生成龙卷风并牵引非木桩敌人")
	await _cleanup_host(host)

	# 3. PylonCaster: Q/U 脚下插桩、3.5s CD、轮转、超上限 FIFO 替换
	var caster_host := _create_host()
	var player := _spawn_player(caster_host, Vector2(100, 100))
	await _step_frames(2)
	var caster := player.get_node_or_null("PylonCaster")
	_assert(caster != null, "T5: Player 包含 PylonCaster")
	if caster != null:
		var max_pylons := int(caster.get("max_player_pylons"))
		await _tap_action("cast_pylon")
		await _step_frames(1)
		var placed: Array = caster.get("placed_pylons")
		_assert(placed.size() == 1 and placed[0].global_position.distance_to(player.global_position) < 5.0, "T5: Q/U 在玩家脚下插桩")
		var first_elem := int(placed[0].get("element"))

		# CD 期内再次施放被阻断
		await _tap_action("cast_pylon")
		_assert((caster.get("placed_pylons") as Array).size() == 1, "T5: 3.5s CD 内阻止再次插桩")

		var oldest_pylon: Node = placed[0]
		for step_i in range(max_pylons):
			_step_subtree(caster, 3.6, 0.05)
			player.global_position = Vector2(100 + (step_i + 1) * 120, 100)
			await _tap_action("cast_pylon")
			await _step_frames(1)

		var placed_after: Array = caster.get("placed_pylons")
		_assert(placed_after.size() == max_pylons, "T5: 自建桩数量受上限 (%d) 约束" % max_pylons)
		_assert(not is_instance_valid(oldest_pylon) or oldest_pylon.is_queued_for_deletion(), "T5: 超上限后替换最旧自建桩")
		_assert(int(placed_after[1].get("element")) != first_elem, "T5: 插桩后自动轮转装填元素")

		# 1-4 直接切元素
		await _tap_action("select_element_cryo")
		_assert(int(caster.call("get_current_element")) == ELEM.CRYO, "T5: 数字键 3 直接切至冰元素")

	await _cleanup_host(caster_host)

	# 3.5 多桩大阵闭环：圈住 >=2 桩时入阵桩体 +1 充能
	var loop_host := _create_host()
	var loop_player := _spawn_player(loop_host, Vector2(155.0, 0.0))
	var lp_a := _spawn_pylon(loop_host, ELEM.PYRO, Vector2(0.0, -20.0), true)
	var lp_b := _spawn_pylon(loop_host, ELEM.HYDRO, Vector2(0.0, 20.0), true)
	await _step_frames(2)
	var multi_loop_state := {"fired": false}
	var on_multi_loop := func(_poly: PackedVector2Array, _q: float, _c: float, _cr: float, _g: String, _m: float, _dur: float) -> void:
		multi_loop_state["fired"] = true
	eb.connect("loop_triggered", on_multi_loop)
	_send_action("rope_hold", true)
	await _step_frames(2)
	for step_i in range(1, 30):
		var ang := (TAU / 26.0) * float(step_i)
		loop_player.global_position = Vector2(cos(ang), sin(ang)) * 155.0
		await _step_frames(1)
		if bool(multi_loop_state["fired"]):
			break
	_send_action("rope_hold", false)
	await _step_frames(2)
	eb.disconnect("loop_triggered", on_multi_loop)
	_assert(bool(multi_loop_state["fired"]), "T5: 绕多桩画圈成功触发闭环")
	_assert(int(lp_a.get("charges")) >= 1 and int(lp_b.get("charges")) >= 1, "T5: 多桩闭合大阵使入阵桩体 +1 充能")
	await _cleanup_host(loop_host)

	# 4. PylonLinkManager 无序规范化 + 全部 7 组跨属性通道 + 同属性 +1 + 多桩闭合 +1
	var bridge_host := _create_host()
	if link_mgr != null:
		var norm_ab: Vector2i = link_mgr.call("normalize_elements", ELEM.PYRO, ELEM.HYDRO)
		var norm_ba: Vector2i = link_mgr.call("normalize_elements", ELEM.HYDRO, ELEM.PYRO)
		_assert(norm_ab == norm_ba, "T5: PylonLinkManager 无序规范化对称")

		var created_recipes: Array[String] = []
		var on_bridge := func(_b: Node, _ea: int, _eb: int, rid: String) -> void:
			created_recipes.append(rid)
		eb.connect("bridge_created", on_bridge)

		var pairs := [
			[ELEM.HYDRO, ELEM.DENDRO, "hyperbloom_line"],
			[ELEM.PYRO, ELEM.HYDRO, "vaporize_overload"],
			[ELEM.PYRO, ELEM.DENDRO, "burning_thorns"],
			[ELEM.HYDRO, ELEM.CRYO, "permafrost_shatter"],
			[ELEM.PYRO, ELEM.CRYO, "thermal_melt_burst"],
			[ELEM.CRYO, ELEM.DENDRO, "rime_spore_array"],
			[ELEM.ANEMO, ELEM.PYRO, "anemo_corridor"],
		]
		for idx in range(pairs.size()):
			var pair: Array = pairs[idx]
			var pa := _spawn_pylon(bridge_host, int(pair[0]), Vector2(-400 + idx * 120, -100), true)
			var pb := _spawn_pylon(bridge_host, int(pair[1]), Vector2(-400 + idx * 120, 100), true)
			await _step_frames(1)
			var br := link_mgr.call("link_pylons", pa, pb) as Node
			_assert(br != null and str(br.get("recipe_id")) == str(pair[2]), "T5: 双桩共鸣通道 %s 创建成功" % str(pair[2]))
			# 反向顺序查表返回同一通道
			var br_rev := link_mgr.call("link_pylons", pb, pa) as Node
			_assert(br_rev == br, "T5: 反向顺序 (%d, %d) 规范化复用同一桥接" % [int(pair[1]), int(pair[0])])

		for pair in pairs:
			_assert(created_recipes.has(str(pair[2])), "T5: EventBus.bridge_created 广播了 %s" % str(pair[2]))

		# 同属性直连双端 +1 充能
		var sp_a := _spawn_pylon(bridge_host, ELEM.PYRO, Vector2(550, -100), true)
		var sp_b := _spawn_pylon(bridge_host, ELEM.PYRO, Vector2(550, 100), true)
		await _step_frames(1)
		var sp_bridge := link_mgr.call("link_pylons", sp_a, sp_b) as Node
		_assert(sp_bridge != null and int(sp_a.get("charges")) == 1 and int(sp_b.get("charges")) == 1, "T5: 同属性直连双端 +1 充能")

		# 5s 独立生命周期校验 (以 hyperbloom_line 验证)
		var dur_a := _spawn_pylon(bridge_host, ELEM.HYDRO, Vector2(-550, -100), true)
		var dur_b := _spawn_pylon(bridge_host, ELEM.DENDRO, Vector2(-550, 100), true)
		await _step_frames(1)
		var dur_bridge := link_mgr.call("link_pylons", dur_a, dur_b) as Node
		_step_subtree(dur_bridge, 4.4, 0.1)
		_assert(is_instance_valid(dur_bridge) and not dur_bridge.is_queued_for_deletion(), "T5: 共鸣通道在 4.4s 时仍存活")
		_step_subtree(dur_bridge, 0.9, 0.1)
		await _step_frames(1)
		_assert(not is_instance_valid(dur_bridge) or dur_bridge.is_queued_for_deletion(), "T5: 共鸣通道在 5.3s (>5.0s) 后自动销毁")

		eb.disconnect("bridge_created", on_bridge)

	await _cleanup_host(bridge_host)


# ------------------------------------------------------------------------------
# T6: 月感电三层特效 & WindSkillSystem / WindField
# ------------------------------------------------------------------------------
func _test_t6_lunar_vfx_and_wind_skill() -> void:
	print("[T6] 验证月感电三层特效与全键盘风场技能...")
	var eb := _get_autoload("EventBus")
	var host := _create_host()

	# 1. LunarStormCloud 三层表现校验
	var target := _spawn_enemy(host, Vector2(200, 100), true)
	var cloud_packed := load("res://scenes/world/LunarStormCloud.tscn") as PackedScene
	_assert(cloud_packed != null, "T6: LunarStormCloud.tscn 可动态加载")
	if cloud_packed != null:
		var cloud := cloud_packed.instantiate() as Node2D
		host.add_child(cloud)
		cloud.call("setup", target, target.global_position, 6.0, 1.5)
		await _step_frames(2)

		# Layer 1: ColorRect + ShaderMaterial + NoiseTexture2D + 42px 悬停偏移
		var color_rect: ColorRect = null
		var nodes: Array[Node] = []
		_collect_subtree(cloud, nodes)
		for n in nodes:
			if n is ColorRect:
				color_rect = n as ColorRect
				break
		_assert(color_rect != null and color_rect.material is ShaderMaterial, "T6: LunarStormCloud 包含带 ShaderMaterial 的 ColorRect")
		if color_rect != null and color_rect.material is ShaderMaterial:
			var smat := color_rect.material as ShaderMaterial
			var tex_a: Variant = smat.get_shader_parameter("noise_tex_a")
			var tex_b: Variant = smat.get_shader_parameter("noise_tex_b")
			_assert(tex_a is NoiseTexture2D and tex_b is NoiseTexture2D, "T6: Shader 绑定双层 NoiseTexture2D")

		_step_subtree(cloud, 0.6, 0.05)
		_assert_approx(cloud.global_position.y, target.global_position.y - 42.0, 4.0, "T6: 云朵悬浮在目标上方 42px")

		# Layer 2: 1.5s 降落月雷并广播 lunar_bolt_struck
		var lunar_state := {"hits": 0}
		var on_lunar := func(_pos: Vector2, _dmg: float, _crit: bool) -> void:
			lunar_state["hits"] = int(lunar_state["hits"]) + 1
		eb.connect("lunar_bolt_struck", on_lunar)
		var hp_before := float(target.get_node("HealthComponent").get("current_health"))
		_step_subtree(cloud, 1.1, 0.05) # 累计 ~1.7s > 1.5s
		await _step_frames(2)
		_assert(int(lunar_state["hits"]) >= 1 and float(target.get_node("HealthComponent").get("current_health")) < hp_before, "T6: 1.5s 后月雷命中并广播 lunar_bolt_struck")
		eb.disconnect("lunar_bolt_struck", on_lunar)

	# Layer 3: DamagePopup.setup_lunar (-7°, 暴击星芒底框)
	var popup_crit: Node2D = (load("res://scenes/world/DamagePopup.gd") as Script).new()
	host.add_child(popup_crit)
	popup_crit.setup_lunar(Vector2(100, 100), 140.0, true)
	var has_crit_poly := false
	for ch in popup_crit.get_children():
		if ch is Polygon2D:
			has_crit_poly = true
	_assert_approx(popup_crit.rotation_degrees, -7.0, 0.1, "T6: 月感电飘字倾斜 -7°")
	_assert(has_crit_poly, "T6: 月感电暴击飘字附带星芒/菱形底框 Polygon2D")

	var popup_nocrit: Node2D = (load("res://scenes/world/DamagePopup.gd") as Script).new()
	host.add_child(popup_nocrit)
	popup_nocrit.setup_lunar(Vector2(100, 100), 78.0, false)
	var has_nocrit_poly := false
	for ch in popup_nocrit.get_children():
		if ch is Polygon2D:
			has_nocrit_poly = true
	_assert(not has_nocrit_poly, "T6: 非暴击月感电飘字不附带暴击底框")

	await _cleanup_host(host)

	# 2. WindSkillSystem & WindField: ±30° 智能微吸附、长按慢放锁角、320px 推进聚怪+吸附物+优先级扩散
	var wind_host := _create_host()
	var player := _spawn_player(wind_host, Vector2.ZERO)
	var snap_enemy := _spawn_enemy(wind_host, Vector2(220, 90), true) # atan2(90, 220) ≈ 22.25° <= 30°
	await _step_frames(2)

	var wind_events: Array[Dictionary] = []
	var on_wind := func(orig: Vector2, d: Vector2, inf: int) -> void:
		wind_events.append({"origin": orig, "dir": d, "infused": inf})
	eb.connect("wind_cast", on_wind)

	# 短按 (< 0.18s) ±30° 吸附
	_send_action("wind_skill", true)
	_step_subtree(player, 0.05, 0.025)
	_send_action("wind_skill", false)
	await _step_frames(2)

	_assert(wind_events.size() == 1, "T6: 短按 E/L 发射 WindField")
	if wind_events.size() >= 1:
		var expected_dir := (snap_enemy.global_position - player.global_position).normalized()
		var actual_dir: Vector2 = wind_events[0]["dir"]
		_assert(absf(actual_dir.angle_to(expected_dir)) < deg_to_rad(5.0), "T6: 短按自动 ±30° 微吸附至最近目标")

	# 清理已发出的风场并等待 CD
	var wind_sys := player.get_node_or_null("WindSkillSystem")
	_assert(wind_sys != null, "T6: Player 包含 WindSkillSystem")
	_step_subtree(wind_host, 4.2, 0.1)

	# 长按 (>= 0.18s) 慢放 + 锁移动 + 松手发射
	_send_action("wind_skill", true)
	await _step_frames(1)
	_step_subtree(player, 0.25, 0.05)
	await _step_frames(1)
	_assert(Engine.time_scale < 0.85, "T6: 长按风场进入慢放 (time_scale < 0.85)")
	var pos_before_move := player.global_position
	_send_action("move_up", true)
	_step_subtree(player, 0.1, 0.05)
	_send_action("move_up", false)
	var aim_move_dist := player.global_position.distance_to(pos_before_move)
	_assert(aim_move_dist > 0.5 and aim_move_dist <= 8.5, "T6: 长按瞄准期间保留约 22%% 惯性微移 (dist=%.2f)" % aim_move_dist)
	_send_action("wind_skill", false)
	await _step_frames(2)
	_assert_approx(Engine.time_scale, 1.0, 0.05, "T6: 松开风场立即恢复正常时间流速")
	_assert(wind_events.size() == 2, "T6: 松开风场立即发射")

	# 验证 WindField 推进 320px、牵引非木桩怪 + 草种子 + 火球 并按优先级扩散
	_step_subtree(wind_host, 4.2, 0.1)
	snap_enemy.queue_free()
	await _step_frames(1)

	player.global_position = Vector2.ZERO
	player.set("_facing_dir", Vector2.RIGHT)
	var pull_enemy := _spawn_enemy(wind_host, Vector2(180, 60), false)
	var swirl_carrier := _spawn_enemy(wind_host, Vector2(120, 0), true)
	var swirl_neighbor := _spawn_enemy(wind_host, Vector2(210, 0), true)

	var seed_packed := load("res://scenes/world/GrassSeed.tscn") as PackedScene
	var seed_node := seed_packed.instantiate() as Node2D
	wind_host.add_child(seed_node)
	seed_node.call("setup", Vector2(160, -70), false, false, -1.0)

	var fb_packed := load("res://scenes/world/BouncingFireball.tscn") as PackedScene
	var fb_node := fb_packed.instantiate() as Node2D
	wind_host.add_child(fb_node)
	fb_node.call("setup", Vector2(170, 70), Vector2.ZERO, 2)

	await _step_frames(1)
	var hc_pull := pull_enemy.get_node("HealthComponent") as Node
	hc_pull.set("max_health", 2000.0)
	hc_pull.set("current_health", 2000.0)
	var ec_carrier := swirl_carrier.get_node("ElementalComponent") as Node
	ec_carrier.set_or_refresh_aura(ELEM.HYDRO, 1.0)
	ec_carrier.set_or_refresh_aura(ELEM.PYRO, 1.0)

	var enemy_y0 := absf(pull_enemy.global_position.y)
	var seed_y0 := absf(seed_node.global_position.y)
	var fb_y0 := absf(fb_node.global_position.y)

	_send_action("wind_skill", true)
	_step_subtree(player, 0.04, 0.02)
	_send_action("wind_skill", false)
	await _step_frames(2)

	_step_subtree(wind_host, 0.65, 0.03)
	await _step_frames(2)

	_assert(is_instance_valid(pull_enemy) and absf(pull_enemy.global_position.y) < enemy_y0 - 5.0, "T6: WindField 牵引非木桩敌人向风道聚拢")
	_assert(not is_instance_valid(seed_node) or absf(seed_node.global_position.y) < seed_y0 - 5.0, "T6: WindField 吸附草种子")
	_assert(not is_instance_valid(fb_node) or absf(fb_node.global_position.y) < fb_y0 - 5.0, "T6: WindField 吸附弹跳火球")
	var ec_neighbor := swirl_neighbor.get_node("ElementalComponent") as Node
	_assert(ec_neighbor.has_aura(ELEM.PYRO), "T6: WindField 推进后按 火>水>雷>冰 扩散至下游目标")

	eb.disconnect("wind_cast", on_wind)
	await _cleanup_host(wind_host)


# ------------------------------------------------------------------------------
# T7: Stage1Arena.tscn 完整无头集成、画圈闭合、快捷键 F1/F2/F3/Esc
# ------------------------------------------------------------------------------
func _test_t7_stage1_arena_integration() -> void:
	print("[T7] 验证 Stage1Arena.tscn 全景无头加载、野生桩部署与热键交互...")
	_reset_global_state()

	var arena_packed := load("res://scenes/main/Stage1Arena.tscn") as PackedScene
	_assert(arena_packed != null, "T7: Stage1Arena.tscn 可动态加载")
	if arena_packed == null:
		return

	var arena := arena_packed.instantiate() as Node2D
	root.add_child(arena)
	current_scene = arena
	await _step_frames(10)

	var players := get_nodes_in_group("player")
	var enemies := get_nodes_in_group("enemies")
	var pylons := get_nodes_in_group("pylons")

	_assert(players.size() == 1, "T7: 场景中存在唯一 player 节点")
	_assert(enemies.size() >= 7, "T7: 场景生成 >=7 个测试目标（1 木桩 + 6 追逐者）")
	_assert(pylons.size() >= 3, "T7: 场景部署 >=3 座野生元素桩")

	# 校验野生桩安全点位
	var safe_ok := true
	for i in range(pylons.size()):
		var p := pylons[i] as Node2D
		if absf(p.global_position.x) > 820.0 or absf(p.global_position.y) > 520.0:
			safe_ok = false
		if p.global_position.distance_to(Vector2.ZERO) < 140.0 or p.global_position.distance_to(Vector2(220.0, 0.0)) < 140.0:
			safe_ok = false
		for j in range(i + 1, pylons.size()):
			var p2 := pylons[j] as Node2D
			if p.global_position.distance_to(p2.global_position) < 180.0:
				safe_ok = false
	_assert(safe_ok, "T7: 所有野生桩均位于安全间距点位")

	# 按 Q 插桩
	var pylon_count_before := pylons.size()
	await _tap_action("cast_pylon")
	await _step_frames(2)
	_assert(get_nodes_in_group("pylons").size() == pylon_count_before + 1, "T7: 按 Q/U 成功插桩")

	# 按 E 短按释放风场
	var eb := _get_autoload("EventBus")
	var wind_state := {"fired": false}
	var on_wind := func(_o: Vector2, _d: Vector2, _i: int) -> void:
		wind_state["fired"] = true
	eb.connect("wind_cast", on_wind)
	_send_action("wind_skill", true)
	_step_subtree(arena, 0.04, 0.02)
	_send_action("wind_skill", false)
	await _step_frames(3)
	_assert(bool(wind_state["fired"]), "T7: 按 E/L 成功释放风场")
	eb.disconnect("wind_cast", on_wind)

	# 按住 Space 拖线画圈触发闭合落雷
	var player := players[0] as Node2D
	var rope := player.get_node_or_null("ArcRopeSystem")
	var loop_state := {"fired": false}
	var on_loop := func(_poly: PackedVector2Array, _q: float, _c: float, _cr: float, _g: String, _m: float, _dur: float) -> void:
		loop_state["fired"] = true
	eb.connect("loop_triggered", on_loop)

	var center := Vector2(-240.0, 0.0)
	var radius := 105.0
	player.global_position = center + Vector2(radius, 0.0)
	_send_action("rope_hold", true)
	await _step_frames(2)
	for step_i in range(1, 28):
		var ang := (TAU / 24.0) * float(step_i)
		player.global_position = center + Vector2(cos(ang), sin(ang)) * radius
		await _step_frames(1)
		if bool(loop_state["fired"]):
			break
	_send_action("rope_hold", false)
	await _step_frames(2)
	_assert(bool(loop_state["fired"]), "T7: 按住 Space 拖线画圈触发闭环落雷")
	if rope != null:
		_assert(bool(rope.get("is_emitting")) == false, "T7: 松开 Space 后正常收线")
	eb.disconnect("loop_triggered", on_loop)

	# F2 无敌开关
	var gm := _get_autoload("GameManager")
	await _tap_action("debug_god_mode")
	_assert(gm != null and bool(gm.get("god_mode")) == true, "T7: F2 开启无敌调试模式")
	await _tap_action("debug_god_mode")
	_assert(gm != null and bool(gm.get("god_mode")) == false, "T7: 再次按 F2 关闭无敌调试模式")

	# F3 调试面板开关
	var overlay := arena.get_node_or_null("DebugOverlay")
	if overlay != null:
		var panel := overlay.get("_panel") as Control
		if panel != null:
			var vis0 := panel.visible
			await _tap_action("toggle_debug")
			_assert(panel.visible != vis0, "T7: F3 切换 DebugOverlay 面板可见性")

	# F1 跳过波次/重随测试要素
	var skip_state := {"fired": false}
	var on_skip := func() -> void:
		skip_state["fired"] = true
	eb.connect("debug_skip_requested", on_skip)
	await _tap_action("debug_skip_room")
	await _step_frames(2)
	_assert(bool(skip_state["fired"]), "T7: F1 触发 debug_skip_requested")
	eb.disconnect("debug_skip_requested", on_skip)

	# Esc 暂停/恢复
	await _tap_action("pause_game")
	_assert(paused == true and gm != null and bool(gm.get("is_paused")) == true, "T7: Esc 暂停游戏")
	await _tap_action("pause_game")
	_assert(paused == false and gm != null and bool(gm.get("is_paused")) == false, "T7: 再次按 Esc 恢复游戏")

	await _cleanup_host(arena)
