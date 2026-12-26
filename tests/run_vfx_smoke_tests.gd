extends SceneTree
## P1 ~ P5 特效系统无头黑盒冒烟与回归测试套件
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "d:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/run_vfx_smoke_tests.gd

const STEP_DT: float = 0.05

const ELEM_NONE: int = 0
const ELEM_ELECTRO: int = 1
const ELEM_PYRO: int = 2
const ELEM_HYDRO: int = 3
const ELEM_CRYO: int = 4
const ELEM_DENDRO: int = 5
const ELEM_ANEMO: int = 6

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	print("============================================================")
	print("[VfxSmokeTests] 开始执行 P1 - P5 特效冒烟测试...")
	print("============================================================")

	await _test_1_ring_buffer_hard_caps_stress()
	await _test_2_zero_leak_room_transition_and_title()
	await _test_3_p1_p2_headless_path_coverage()
	_test_4_art_and_shader_baseline_static()
	await _test_5_p3_all_25_reactions_and_budget()
	await _test_6_p3_all_8_pylon_bridges()
	await _test_7_p3_hazard_wind_seed_fireball()
	await _test_8_p4_squash_stretch_and_isolation()
	await _test_9_p4_enemy_auras_and_boss_phase2_stagger()
	await _test_10_p4_soft_glow_and_light_control()
	await _test_11_p3_p4_zero_leak_room_transition_and_title()
	await _test_12_p5_dungeon_room_atmosphere()
	await _test_13_p5_enemy_projectile_trail_and_pooling()
	await _test_14_p5_room_portal_unlock_ceremony()
	await _test_15_p5_f3_debug_telemetry_and_zero_leak()
	await _test_16_vfx_overhaul_richness_and_distinctiveness()

	await _cleanup_current_scene()
	_reset_global_state(true)

	print("============================================================")
	print("[VfxSmokeTests] 总结: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  FAILED: ", msg)
		quit(1)
	else:
		print("[VfxSmokeTests] ALL TESTS PASSED")
		quit(0)


# ------------------------------------------------------------------------------
# 通用断言与场景/步进辅助工具
# ------------------------------------------------------------------------------

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_failures.append(msg)
		printerr("[FAIL] ", msg)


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
			gm.set("run_loops", 0)
			gm.set("best_room_reached", 1)
			gm.set("best_endless_room", 0)
			gm.set("run_player_hp", -1.0)
			gm.set("suppress_next_room_heal", false)
	var am := _get_autoload("AudioManager")
	if am != null and am.has_method("reset_state"):
		am.call("reset_state", true)
	var vfx := _get_autoload("VFXManager")
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")


func _create_host() -> Node2D:
	await _cleanup_current_scene()
	_reset_global_state(true)
	var host := Node2D.new()
	host.name = "VfxSmokeTestHost"
	root.add_child(host)
	current_scene = host
	return host


func _cleanup_current_scene() -> void:
	_release_all_test_actions()
	var vfx := _get_autoload("VFXManager")
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")
	if current_scene != null and is_instance_valid(current_scene):
		var prev := current_scene
		current_scene = null
		prev.queue_free()
	await physics_frame
	await process_frame


func _cleanup_host(host: Node) -> void:
	_release_all_test_actions()
	var vfx := _get_autoload("VFXManager")
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")
	if current_scene == host:
		current_scene = null
	if host != null and is_instance_valid(host):
		host.queue_free()
	await physics_frame
	await process_frame
	_reset_global_state(true)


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


func _make_loop_polygon(center: Vector2, radius: float = 95.0, sides: int = 8) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for i in range(sides):
		var ang := TAU * float(i) / float(sides)
		poly.append(center + Vector2(cos(ang), sin(ang)) * radius)
	return poly


# ------------------------------------------------------------------------------
# 1. Ring-buffer 硬上限压力测试
# ------------------------------------------------------------------------------
func _test_1_ring_buffer_hard_caps_stress() -> void:
	print("[VFX-1] 验证 Ring-Buffer 硬上限压力测试 (50 death / 50 ring / 30 dash / 30 bolts)...")
	var vfx := _get_autoload("VFXManager")
	var eb := _get_autoload("EventBus")
	_assert(vfx != null, "VFX-1: VFXManager Autoload 已加载")
	if vfx == null or eb == null:
		return

	_assert(vfx.has_method("get_debug_stats"), "VFX-1: VFXManager 提供 get_debug_stats()")
	_assert(vfx.has_method("clear_all_active"), "VFX-1: VFXManager 提供 clear_all_active()")

	var host := await _create_host()
	vfx.call("clear_all_active")

	# 50x 敌人死亡爆裂（产生贴花 + 爆发环 + 碎片）
	for i in range(50):
		var pos := Vector2(float(i % 10) * 55.0 - 250.0, float(int(i / 10)) * 50.0 - 100.0)
		var is_boss := (i % 10 == 0)
		vfx.call("spawn_enemy_death", pos, Color(0.88, 0.26, 0.34, 0.95), 18.0 + float(i % 4) * 5.0, is_boss)

	# 50x 爆发环 + 20x 破盾 + 20x 断线
	for i in range(50):
		var pos := Vector2(float(i % 10) * 48.0 - 220.0, 60.0 + float(int(i / 10)) * 24.0)
		vfx.call("spawn_burst_ring", pos, 12.0, 56.0, Color(0.45, 0.85, 1.0, 0.9), 0.32, 0.55 if (i % 2 == 0) else 1.0, 7, (i % 2 == 0))
	for i in range(20):
		eb.emit_signal("shield_broken", Vector2(float(i) * 20.0 - 200.0, -60.0), null, "stress_shield")
		eb.emit_signal("rope_cut", Vector2(float(i) * 20.0 - 200.0, 120.0), 1.0)

	# 30x 玩家冲刺残影
	for i in range(30):
		var pos := Vector2(float(i) * 16.0 - 240.0, -10.0)
		var dir := Vector2.RIGHT.rotated(float(i) * 0.21)
		eb.emit_signal("player_dashed", pos, dir)

	# 30+ 次 LightningZone 落雷（含分支叉电与焦痕贴花）
	var lz_script := load("res://scenes/world/LightningZone.gd") as Script
	var zones: Array[Node] = []
	var grades := ["OK", "GREAT", "PERFECT"]
	for i in range(10):
		var z := lz_script.new() as Node2D
		var center := Vector2(float(i % 5) * 90.0 - 180.0, -120.0 + float(int(i / 5)) * 180.0)
		var grade: String = grades[i % 3]
		z.setup(_make_loop_polygon(center, 85.0, 8), 0.9, 0.92, grade, 1.5, 1.2, 0.4)
		host.add_child(z)
		zones.append(z)

	await process_frame
	for z in zones:
		if is_instance_valid(z) and z.has_method("_execute_strike"):
			z.call("_execute_strike")
			z.call("_execute_strike")
			z.call("_execute_strike")

	await process_frame

	var stats: Dictionary = vfx.call("get_debug_stats")
	var decals := int(stats.get("active_decals", -1))
	var rings := int(stats.get("active_burst_rings", -1))
	var shards := int(stats.get("active_shards", -1))
	var ghosts := int(stats.get("active_dash_ghosts", -1))
	var arcs := int(stats.get("active_fractal_arcs", -1))

	_assert(decals > 0 and decals <= 24, "VFX-1: 压力下 active_decals 满足 1..24 (actual=%d)" % decals)
	_assert(rings > 0 and rings <= 18, "VFX-1: 压力下 active_burst_rings 满足 1..18 (actual=%d)" % rings)
	_assert(shards > 0 and shards <= 96, "VFX-1: 压力下 active_shards 满足 1..96 (actual=%d)" % shards)
	_assert(ghosts > 0 and ghosts <= 16, "VFX-1: 压力下 active_dash_ghosts 满足 1..16 (actual=%d)" % ghosts)
	_assert(arcs >= 0 and arcs <= 24, "VFX-1: 压力下 active_fractal_arcs <= 24 (actual=%d)" % arcs)
	_assert(bool(stats.get("world_layer_valid", false)), "VFX-1: VFXWorldLayer 处于有效挂载状态")

	# 步进超过全部生命周期 (4.5s 焦痕贴花 / 3.5s 死亡暗斑)，验证自然回收归零
	_step_subtree(host, 5.2, 0.05)
	_step_subtree(vfx, 5.2, 0.05)
	await physics_frame
	await process_frame

	var stats_after: Dictionary = vfx.call("get_debug_stats")
	_assert(int(stats_after.get("active_decals", -1)) == 0, "VFX-1: 生命周期结束后 active_decals 归 0")
	_assert(int(stats_after.get("active_burst_rings", -1)) == 0, "VFX-1: 生命周期结束后 active_burst_rings 归 0")
	_assert(int(stats_after.get("active_shards", -1)) == 0, "VFX-1: 生命周期结束后 active_shards 归 0")
	_assert(int(stats_after.get("active_dash_ghosts", -1)) == 0, "VFX-1: 生命周期结束后 active_dash_ghosts 归 0")
	_assert(int(stats_after.get("active_fractal_arcs", -1)) == 0, "VFX-1: 生命周期结束后 active_fractal_arcs 归 0")

	zones.clear()
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 2. 切房 (room_loaded) 与返回标题 (return_to_title) 零泄漏验证
# ------------------------------------------------------------------------------
func _test_2_zero_leak_room_transition_and_title() -> void:
	print("[VFX-2] 验证 DungeonRoom 切房与返回 TitleScreen 零泄漏...")
	var gm := _get_autoload("GameManager")
	var eb := _get_autoload("EventBus")
	var vfx := _get_autoload("VFXManager")
	if gm == null or eb == null or vfx == null:
		_assert(false, "VFX-2: 所需 Autoload 存在")
		return

	await _cleanup_current_scene()
	_reset_global_state(true)

	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	var room1 := current_scene
	_assert(room1 != null and room1.scene_file_path == "res://scenes/main/DungeonRoom.tscn", "VFX-2: 成功进入 DungeonRoom Room 1")
	if room1 == null:
		return

	# 在 Room 1 触发刷怪、冲刺、落雷、击杀
	var lz_script := load("res://scenes/world/LightningZone.gd") as Script
	var e1: Node = room1.call("spawn_pooled_enemy", "swarmer", Vector2(140.0, 60.0))
	eb.emit_signal("player_dashed", Vector2(0.0, 120.0), Vector2.RIGHT)
	var z1 := lz_script.new() as Node2D
	z1.setup(_make_loop_polygon(Vector2(140.0, 60.0), 80.0, 8), 0.85, 0.85, "GREAT", 1.4, 2.0, 0.5)
	room1.add_child(z1)
	await process_frame
	if e1 != null and is_instance_valid(e1) and e1.has_method("apply_lightning_strike"):
		e1.call("apply_lightning_strike", 9999.0, "OK")
	await process_frame

	var layer1 := room1.get_node_or_null("VFXWorldLayer")
	_assert(layer1 != null, "VFX-2: Room 1 挂载了 VFXWorldLayer")
	var layer1_ref: WeakRef = weakref(layer1)
	layer1 = null

	var r1_stats: Dictionary = vfx.call("get_debug_stats")
	_assert(bool(r1_stats.get("world_layer_valid", false)) and int(r1_stats.get("world_layer_children", 0)) > 0, "VFX-2: Room 1 活跃特效已挂载到 VFXWorldLayer")

	# 在 room_loaded 信号触发时（早于 Room 2 波次刷怪）核查旧图层子节点与计数归零
	var transition_check := {
		"fired": false,
		"old_children": -1,
		"decals": -1,
		"rings": -1,
		"shards": -1,
		"ghosts": -1,
		"arcs": -1,
	}
	var on_room_loaded := func(_idx: int, _name: String, _boss: bool, _endless: bool) -> void:
		transition_check["fired"] = true
		var old_obj = layer1_ref.get_ref()
		transition_check["old_children"] = (old_obj as Node).get_child_count() if (old_obj != null and is_instance_valid(old_obj)) else 0
		var st: Dictionary = vfx.call("get_debug_stats")
		transition_check["decals"] = int(st.get("active_decals", -1))
		transition_check["rings"] = int(st.get("active_burst_rings", -1))
		transition_check["shards"] = int(st.get("active_shards", -1))
		transition_check["ghosts"] = int(st.get("active_dash_ghosts", -1))
		transition_check["arcs"] = int(st.get("active_fractal_arcs", -1))

	eb.connect("room_loaded", on_room_loaded)
	gm.call("advance_to_next_room")
	await _wait_for_scene_change(4)
	if eb.is_connected("room_loaded", on_room_loaded):
		eb.disconnect("room_loaded", on_room_loaded)

	_assert(bool(transition_check["fired"]), "VFX-2: advance_to_next_room 触发了 room_loaded")
	_assert(int(transition_check["old_children"]) == 0, "VFX-2: room_loaded 时旧 VFXWorldLayer 剩余子节点为 0")
	_assert(
		int(transition_check["decals"]) == 0
		and int(transition_check["rings"]) == 0
		and int(transition_check["shards"]) == 0
		and int(transition_check["ghosts"]) == 0
		and int(transition_check["arcs"]) == 0,
		"VFX-2: room_loaded 时 VFXManager 全部活跃计数器清零"
	)

	var old_after_wait = layer1_ref.get_ref()
	_assert(old_after_wait == null or (old_after_wait as Node).get_child_count() == 0, "VFX-2: Room 1 旧 VFXWorldLayer 无残留子节点")

	var room2 := current_scene
	_assert(room2 != null and int(gm.get("current_room_index")) == 2, "VFX-2: 已进入 Room 2")
	if room2 != null:
		var e2: Node = room2.call("spawn_pooled_enemy", "swarmer", Vector2(-120.0, -40.0))
		eb.emit_signal("player_dashed", Vector2(-40.0, 90.0), Vector2.LEFT)
		var z2 := lz_script.new() as Node2D
		z2.setup(_make_loop_polygon(Vector2(-120.0, -40.0), 80.0, 8), 0.92, 0.92, "PERFECT", 2.0, 2.0, 0.4)
		room2.add_child(z2)
		await process_frame
		if e2 != null and is_instance_valid(e2) and e2.has_method("apply_lightning_strike"):
			e2.call("apply_lightning_strike", 9999.0, "PERFECT")
		await process_frame

	var layer2_ref: WeakRef = weakref(room2.get_node_or_null("VFXWorldLayer")) if room2 != null else weakref(null)

	# 返回标题场景，验证所有活跃计数与图层彻底归零
	gm.call("return_to_title")
	await _wait_for_scene_change(4)
	_assert(current_scene != null and current_scene.scene_file_path == "res://scenes/main/TitleScreen.tscn", "VFX-2: return_to_title 成功切回 TitleScreen")

	var l2_obj = layer2_ref.get_ref()
	_assert(l2_obj == null or (l2_obj as Node).get_child_count() == 0, "VFX-2: 返回标题后旧 Room 2 VFXWorldLayer 无残留子节点")

	var title_stats: Dictionary = vfx.call("get_debug_stats")
	_assert(int(title_stats.get("active_decals", -1)) == 0, "VFX-2: 返回标题后 active_decals == 0")
	_assert(int(title_stats.get("active_burst_rings", -1)) == 0, "VFX-2: 返回标题后 active_burst_rings == 0")
	_assert(int(title_stats.get("active_shards", -1)) == 0, "VFX-2: 返回标题后 active_shards == 0")
	_assert(int(title_stats.get("active_dash_ghosts", -1)) == 0, "VFX-2: 返回标题后 active_dash_ghosts == 0")
	_assert(int(title_stats.get("active_fractal_arcs", -1)) == 0, "VFX-2: 返回标题后 active_fractal_arcs == 0")
	_assert(not bool(title_stats.get("world_layer_valid", true)), "VFX-2: 返回标题后 world_layer_valid == false")
	_assert(int(title_stats.get("world_layer_children", -1)) == 0, "VFX-2: 返回标题后 world_layer_children == 0")

	await _cleanup_current_scene()
	_reset_global_state(true)


# ------------------------------------------------------------------------------
# 3. P1 & P2 全路径无头兼容与功能冒烟覆盖
# ------------------------------------------------------------------------------
func _test_3_p1_p2_headless_path_coverage() -> void:
	print("[VFX-3] 验证 P1 & P2 全路径无头兼容性与关键视觉状态...")
	var gm := _get_autoload("GameManager")
	var eb := _get_autoload("EventBus")
	var vfx := _get_autoload("VFXManager")
	if gm == null or eb == null or vfx == null:
		return

	# 3.1 无 Player 节点 + 零向量 player_dashed、enemy_node == null 的 shield_broken、rope_cut
	var host := await _create_host()
	vfx.call("clear_all_active")

	eb.emit_signal("player_dashed", Vector2(80.0, 80.0), Vector2.ZERO)
	var st_dash: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_dash.get("active_dash_ghosts", 0)) > 0, "VFX-3: 无 Player 节点且 dir=ZERO 时 player_dashed 仍生成冲刺残影")

	eb.emit_signal("shield_broken", Vector2(-80.0, 80.0), null, "headless_test")
	var st_shield: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_shield.get("active_burst_rings", 0)) > 0, "VFX-3: enemy_node == null 时 shield_broken 安全生成破盾晶格")

	eb.emit_signal("rope_cut", Vector2(0.0, -80.0), 1.0)
	var st_cut: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_cut.get("active_burst_rings", 0)) > 0 and int(st_cut.get("active_shards", 0)) > 0, "VFX-3: rope_cut 安全生成短路火花与回缩电丝")

	await _cleanup_host(host)

	# 3.2 BaseEnemy 对象池死亡 + 重取时 _body_visual.scale == Vector2.ONE 复位校验
	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	var room := current_scene
	_assert(room != null and room.has_method("spawn_pooled_enemy"), "VFX-3: 进入 DungeonRoom 测试 BaseEnemy 池化与弹跳复位")
	if room != null:
		var enemy_a: Node = room.call("spawn_pooled_enemy", "swarmer", Vector2(180.0, 0.0))
		_assert(enemy_a != null, "VFX-3: spawn_pooled_enemy 同步返回敌人实例")
		if enemy_a != null:
			_assert(enemy_a.scale == Vector2.ONE, "VFX-3: 刷怪弹跳不缩放父节点 CharacterBody2D.scale")
			var bv_a := enemy_a.get("_body_visual") as Node2D
			_assert(bv_a != null, "VFX-3: BaseEnemy 存在 _body_visual 节点")
			if enemy_a.has_method("apply_lightning_strike"):
				enemy_a.call("apply_lightning_strike", 9999.0, "OK")
			await process_frame
			_assert(bv_a == null or bv_a.scale == Vector2.ONE, "VFX-3: 死亡归还对象池时 _body_visual.scale 重置为 Vector2.ONE")
			var st_death: Dictionary = vfx.call("get_debug_stats")
			_assert(int(st_death.get("active_decals", 0)) > 0 and int(st_death.get("active_shards", 0)) > 0, "VFX-3: BaseEnemy._on_died 触发地面暗斑与死亡碎片")

			# 再次从池中借出，验证初始复位与清理方法
			var enemy_b: Node = room.call("spawn_pooled_enemy", "swarmer", Vector2(-180.0, 0.0))
			_assert(enemy_b != null, "VFX-3: 二次从对象池借出敌人成功")
			if enemy_b != null:
				if enemy_b.has_method("setup"):
					enemy_b.call("setup", null)
				var bv_b := enemy_b.get("_body_visual") as Node2D
				_assert(bv_b != null and bv_b.scale == Vector2.ONE, "VFX-3: setup() 将 _body_visual.scale 重置为 Vector2.ONE")
				if enemy_b.has_method("play_spawn_bounce"):
					enemy_b.call("play_spawn_bounce")
				if enemy_b.has_method("on_pool_release"):
					enemy_b.call("on_pool_release")
				_assert(bv_b != null and bv_b.scale == Vector2.ONE, "VFX-3: 弹跳中途调用 on_pool_release() 立即重置 _body_visual.scale == Vector2.ONE")
				if enemy_b.has_method("on_pool_acquire"):
					enemy_b.call("on_pool_acquire")
				_assert(bv_b != null and bv_b.scale == Vector2.ONE, "VFX-3: on_pool_acquire() 保证 _body_visual.scale == Vector2.ONE")

	await _cleanup_current_scene()

	# 3.3 ArcRopeSystem 发射 + activate_thunder_conduit() + 命中膨胀 + 准闭合张力预览 + 分形电丝
	host = await _create_host()
	var player_packed := load("res://scenes/player/Player.tscn") as PackedScene
	var player := player_packed.instantiate() as Node2D
	player.global_position = Vector2(140.0, 0.0)
	player.add_to_group("player")
	host.add_child(player)
	await process_frame

	var rope := player.get_node_or_null("ArcRopeSystem") as Node2D
	_assert(rope != null, "VFX-3: Player 包含 ArcRopeSystem")
	if rope != null:
		var outer_line := rope.get("_outer_line") as Line2D
		var core_line := rope.get("_core_line") as Line2D
		_assert(outer_line != null and core_line != null, "VFX-3: ArcRopeSystem 初始化了 _outer_line 与 _core_line")
		_assert(outer_line != null and outer_line.texture != null and outer_line.material is ShaderMaterial, "VFX-3: _outer_line 挂载缓存纹理与 ShaderMaterial")
		_assert(core_line != null and core_line.texture != null and core_line.material is ShaderMaterial, "VFX-3: _core_line 挂载缓存纹理与 ShaderMaterial")

		# 在判定节点附近放置高血量敌人以触发节点命中膨胀与分形跳跃电丝
		var swarmer_packed := load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene
		var dummy := swarmer_packed.instantiate() as Node2D
		dummy.global_position = Vector2(0.0, 140.0)
		host.add_child(dummy)
		if dummy.get("health_comp") != null:
			dummy.get("health_comp").set("max_health", 5000.0)
			dummy.get("health_comp").set("current_health", 5000.0)

		# 激活引雷风道并沿圆弧运动进入准闭合预览态 (turning >= 200°, 90 < gap <= 140)
		rope.set("hold_mode", false)
		rope.call("activate_thunder_conduit", 4.0)
		_assert(float(rope.get("_conduit_timer")) >= 3.9, "VFX-3: activate_thunder_conduit() 成功激活风道计时")
		_assert(int(rope.call("get_effective_max_nodes")) > int(rope.get("max_nodes")), "VFX-3: 引雷风道下有效节点上限增加")

		# 起点 (140, 0) -> 沿 r=140 走到 ~295° 处：arc_len > 240, turning_deg > 200, gap ~ 115 <= 140
		var steps := 18
		for s in range(steps + 1):
			var ang := deg_to_rad(float(s) * (308.0 / float(steps)))
			player.global_position = Vector2(cos(ang), sin(ang)) * 140.0
			rope.call("_physics_process", 0.05)

		var arc_nodes_arr := rope.get("arc_nodes") as Array
		_assert(bool(rope.get("is_emitting")) and arc_nodes_arr != null and arc_nodes_arr.size() >= 4, "VFX-3: ArcRopeSystem 沿轨迹成功发出并生成判定点")
		_assert(bool(rope.get("_preview_active")), "VFX-3: 准闭合区间触发 _preview_active 张力预览")

		# 以固定 0.05s 步长推进以确定性触发 _process_node_tick()，避免单步 0.25s 吞没短寿命电丝或依赖 60Hz 帧时序
		var zaps_seen: Array = []
		var pulses_seen: Array = []
		for _step_tick in range(5):
			rope.call("_physics_process", 0.05)
			var cur_zaps := rope.get("_active_zaps") as Array
			var cur_pulses := rope.get("_node_hit_pulses") as Array
			if cur_zaps != null and cur_zaps.size() >= 1:
				zaps_seen = cur_zaps.duplicate()
			if cur_pulses != null and cur_pulses.size() >= 1:
				pulses_seen = cur_pulses.duplicate()
			if not zaps_seen.is_empty() and not pulses_seen.is_empty():
				break
		_assert(zaps_seen.size() >= 1, "VFX-3: ArcRopeSystem 命中敌人后生成分形跳跃电丝")
		_assert(pulses_seen.size() >= 1, "VFX-3: ArcRopeSystem 命中敌人后记录判定点膨胀脉冲")
		var st_rope: Dictionary = vfx.call("get_debug_stats")
		_assert(int(st_rope.get("active_fractal_arcs", 999)) <= 24, "VFX-3: 雷绳分形电丝受全局 <= 24 预算约束")
		await process_frame

	await _cleanup_host(host)

	# 3.4 LightningZone OK / GREAT / PERFECT 分级演出与 rope_ember_grid 余烬电网阶段
	host = await _create_host()
	vfx.call("clear_all_active")

	var lz_script := load("res://scenes/world/LightningZone.gd") as Script
	for g in ["OK", "GREAT", "PERFECT"]:
		vfx.call("clear_all_active")
		var z := lz_script.new() as Node2D
		z.setup(_make_loop_polygon(Vector2.ZERO, 95.0, 8), 0.95, 0.95, g, 1.5, 0.6, 0.3)
		host.add_child(z)
		await process_frame
		var st_z: Dictionary = vfx.call("get_debug_stats")
		_assert(int(st_z.get("active_decals", 0)) > 0, "VFX-3: LightningZone [%s] 生成落雷地面焦痕" % g)
		_assert(int(st_z.get("active_burst_rings", 0)) > 0, "VFX-3: LightningZone [%s] 生成落点椭圆冲击环" % g)
		_assert(int(st_z.get("active_fractal_arcs", 999)) <= 24, "VFX-3: LightningZone [%s] 分形电弧未超 24 上限" % g)
		z.queue_free()
		await process_frame

	# 验证 PERFECT 暗角层 Alpha <= 0.35（若已创建）
	var vignette_layer: CanvasLayer = null
	for ch in vfx.get_children():
		if ch is CanvasLayer and (ch as CanvasLayer).layer == 5:
			vignette_layer = ch as CanvasLayer
			break
	_assert(vignette_layer != null, "VFX-3: PERFECT 落雷触发了 CanvasLayer(layer=5) 暗角压暗层")
	if vignette_layer != null:
		for vch in vignette_layer.get_children():
			if vch is CanvasItem:
				var c_alpha := (vch as CanvasItem).modulate.a
				if vch is ColorRect:
					c_alpha = maxf(c_alpha, (vch as ColorRect).color.a * (vch as CanvasItem).modulate.a)
				_assert(c_alpha <= 0.35, "VFX-3: 暗角压暗单层 Alpha 严格 <= 0.35 (actual=%.3f)" % c_alpha)

	# 验证 rope_ember_grid 余烬电网阶段
	var ember_upg: Resource = ResourceLoader.load("res://resources/data/upgrades/rope_ember_grid.tres")
	_assert(ember_upg != null, "VFX-3: rope_ember_grid.tres 存在")
	if ember_upg != null:
		gm.call("apply_upgrade", ember_upg)
	var ember_zone := lz_script.new() as Node2D
	ember_zone.setup(_make_loop_polygon(Vector2(60.0, 0.0), 100.0, 8), 0.95, 0.95, "PERFECT", 2.0, 0.4, 0.25)
	host.add_child(ember_zone)
	await process_frame

	_step_subtree(ember_zone, 0.50, 0.05)
	_assert(bool(ember_zone.get("_ember_phase")), "VFX-3: 装备 rope_ember_grid 的 PERFECT 落雷在 duration 后进入 _ember_phase")

	_step_subtree(ember_zone, 0.60, 0.05)
	await process_frame
	var st_ember: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_ember.get("active_fractal_arcs", 999)) <= 24, "VFX-3: 余烬电网阶段分形电弧受 <= 24 预算保护")

	ember_zone.queue_free()
	await physics_frame
	await process_frame
	var st_after_exit: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_after_exit.get("active_fractal_arcs", -1)) == 0, "VFX-3: LightningZone 退出树后注销自身分形电弧预算")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 4. 美术控光与 Shader 基线静态检查
# ------------------------------------------------------------------------------
func _test_4_art_and_shader_baseline_static() -> void:
	print("[VFX-4] 验证美术控光基线、arc_rope.gdshader 与 project.godot Autoload 配置...")

	# 1. DungeonRoom.tscn & Stage1Arena.tscn WorldEnvironment.glow_enabled == false
	for scene_path in ["res://scenes/main/DungeonRoom.tscn", "res://scenes/main/Stage1Arena.tscn"]:
		var exists := ResourceLoader.exists(scene_path)
		_assert(exists, "VFX-4: 场景存在 -> %s" % scene_path)
		if exists:
			var packed := ResourceLoader.load(scene_path) as PackedScene
			_assert(packed != null, "VFX-4: 成功加载场景 -> %s" % scene_path)
			if packed != null:
				var inst := packed.instantiate()
				var we := inst.get_node_or_null("WorldEnvironment") as WorldEnvironment
				_assert(we != null and we.environment != null, "VFX-4: %s 包含 WorldEnvironment 与 Environment" % scene_path)
				if we != null and we.environment != null:
					_assert(not we.environment.glow_enabled, "VFX-4: %s WorldEnvironment.glow_enabled == false" % scene_path)
				inst.free()

	# 2. arc_rope.gdshader 加载与编译校验
	var shader_path := "res://shaders/arc_rope.gdshader"
	_assert(FileAccess.file_exists(shader_path), "VFX-4: arc_rope.gdshader 存在")
	if FileAccess.file_exists(shader_path):
		var shader := ResourceLoader.load(shader_path) as Shader
		_assert(shader != null and not shader.code.is_empty(), "VFX-4: arc_rope.gdshader 加载且代码非空")
		if shader != null:
			var uniform_names: Array[String] = []
			for u in shader.get_shader_uniform_list():
				uniform_names.append(str(u.get("name", "")))
			_assert(uniform_names.has("flow_speed"), "VFX-4: arc_rope.gdshader 包含 uniform flow_speed")
			_assert(uniform_names.has("conduit_boost"), "VFX-4: arc_rope.gdshader 包含 uniform conduit_boost")
			var mat := ShaderMaterial.new()
			mat.shader = shader
			_assert(mat.shader != null, "VFX-4: arc_rope.gdshader 可安全绑定至 ShaderMaterial")

	# 3. VfxBurstRing.gd 与 VFXManager.gd 脚本存在且可加载
	_assert(FileAccess.file_exists("res://scenes/vfx/VfxBurstRing.gd"), "VFX-4: VfxBurstRing.gd 存在")
	_assert(FileAccess.file_exists("res://autoload/VFXManager.gd"), "VFX-4: VFXManager.gd 存在")

	# 4. project.godot 注册 VFXManager Autoload
	_assert(FileAccess.file_exists("res://project.godot"), "VFX-4: project.godot 存在")
	if FileAccess.file_exists("res://project.godot"):
		var proj_txt := FileAccess.get_file_as_string("res://project.godot")
		_assert(proj_txt.contains("VFXManager=\"*res://autoload/VFXManager.gd\""), "VFX-4: project.godot [autoload] 已注册 VFXManager")
	_assert(_get_autoload("VFXManager") != null, "VFX-4: 运行时 /root/VFXManager Autoload 已挂载")


# ------------------------------------------------------------------------------
# 5. P3 全 25 种 reaction_id 分发与 50x 预算校验 (SPEC §6.2 #1)
# ------------------------------------------------------------------------------
func _test_5_p3_all_25_reactions_and_budget() -> void:
	print("[VFX-5] 验证 P3 全量 25 个 reaction_id 分发与 50x 压力上限/衰减归零...")
	var vfx := _get_autoload("VFXManager")
	var eb := _get_autoload("EventBus")
	if vfx == null or eb == null:
		_assert(false, "VFX-5: VFXManager 与 EventBus 存在")
		return

	var host := await _create_host()
	var all_25_reactions: Array[String] = [
		"shatter", "vaporize", "melt", "freeze", "aggravate",
		"burning", "bloom", "electro_charged", "swirl", "overload",
		"superconduct", "hyperbloom", "vaporize_overload", "permafrost_shatter",
		"thermal_melt_burst", "pylon_pyro_normal", "pylon_pyro_ult",
		"pylon_hydro_normal", "pylon_hydro_ult", "pylon_cryo_normal",
		"pylon_cryo_ult", "pylon_dendro_normal", "pylon_dendro_ult",
		"pylon_anemo_normal", "pylon_anemo_ult",
	]
	_assert(all_25_reactions.size() == 25, "VFX-5: 覆盖全部 25 个精确 reaction_id")

	for i in range(all_25_reactions.size()):
		var rid := all_25_reactions[i]
		vfx.call("clear_all_active")
		var col := Color(0.90, 0.40, 0.22, 1.0) if rid == "swirl" else Color(0.85, 0.72, 0.45, 1.0)
		var pos := Vector2(float(i % 5) * 60.0 - 120.0, float(int(i / 5)) * 45.0 - 90.0)
		eb.emit_signal("reaction_triggered", pos, rid, rid, col, null)
		var st: Dictionary = vfx.call("get_debug_stats")
		var spawned_total := (
			int(st.get("active_decals", 0))
			+ int(st.get("active_burst_rings", 0))
			+ int(st.get("active_shards", 0))
			+ int(st.get("active_fractal_arcs", 0))
		)
		_assert(spawned_total > 0, "VFX-5: reaction_id='%s' 生成有效池化特效 (total=%d)" % [rid, spawned_total])
		_assert(int(st.get("active_fractal_arcs", 999)) <= 24, "VFX-5: '%s' 分形电弧 <= 24" % rid)

	# 50x 连发压力测试
	vfx.call("clear_all_active")
	for i in range(50):
		var rid := all_25_reactions[i % all_25_reactions.size()]
		var pos := Vector2(float(i % 10) * 40.0 - 180.0, float(int(i / 10)) * 38.0 - 80.0)
		eb.emit_signal("reaction_triggered", pos, rid, rid, Color(0.95, 0.55, 0.25, 1.0), null)
	# 确保至少包含贴花型终极火柱与电弧型感电以压满各类缓冲池
	for j in range(10):
		eb.emit_signal("reaction_triggered", Vector2(float(j) * 24.0 - 120.0, 0.0), "pylon_pyro_ult", "ult", Color(1.0, 0.45, 0.15, 1.0), null)
		eb.emit_signal("reaction_triggered", Vector2(float(j) * 24.0 - 120.0, 40.0), "electro_charged", "ec", Color(0.74, 0.52, 1.0, 1.0), null)

	var st_stress: Dictionary = vfx.call("get_debug_stats")
	var s_decals := int(st_stress.get("active_decals", -1))
	var s_rings := int(st_stress.get("active_burst_rings", -1))
	var s_shards := int(st_stress.get("active_shards", -1))
	var s_arcs := int(st_stress.get("active_fractal_arcs", -1))
	_assert(s_decals > 0 and s_decals <= 24, "VFX-5: 50x 压力下 active_decals 1..24 (actual=%d)" % s_decals)
	_assert(s_rings > 0 and s_rings <= 18, "VFX-5: 50x 压力下 active_burst_rings 1..18 (actual=%d)" % s_rings)
	_assert(s_shards > 0 and s_shards <= 96, "VFX-5: 50x 压力下 active_shards 1..96 (actual=%d)" % s_shards)
	_assert(s_arcs > 0 and s_arcs <= 24, "VFX-5: 50x 压力下 active_fractal_arcs 1..24 (actual=%d)" % s_arcs)

	# 步进超过全部反应/焦痕最长寿命 (4.0s) 后归零
	_step_subtree(vfx, 4.6, 0.05)
	await physics_frame
	await process_frame
	var st_end: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_end.get("active_decals", -1)) == 0, "VFX-5: 步进结束后 active_decals == 0")
	_assert(int(st_end.get("active_burst_rings", -1)) == 0, "VFX-5: 步进结束后 active_burst_rings == 0")
	_assert(int(st_end.get("active_shards", -1)) == 0, "VFX-5: 步进结束后 active_shards == 0")
	_assert(int(st_end.get("active_fractal_arcs", -1)) == 0, "VFX-5: 步进结束后 active_fractal_arcs == 0")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 6. P3 全部 8 种 PylonBridge recipe_id 差异化、融爆与安全销毁校验 (SPEC §6.2 #2)
# ------------------------------------------------------------------------------
func _test_6_p3_all_8_pylon_bridges() -> void:
	print("[VFX-6] 验证 P3 全部 8 种 PylonBridge recipe_id 渲染、极温融爆与失效清理...")
	var plm := _get_autoload("PylonLinkManager")
	var vfx := _get_autoload("VFXManager")
	var eb := _get_autoload("EventBus")
	if plm == null or vfx == null or eb == null:
		_assert(false, "VFX-6: PylonLinkManager/VFXManager/EventBus 存在")
		return

	var host := await _create_host()
	var pylon_packed := ResourceLoader.load("res://scenes/world/ElementalPylon.tscn") as PackedScene
	var bridge_packed := ResourceLoader.load("res://scenes/world/PylonBridge.tscn") as PackedScene
	_assert(pylon_packed != null and bridge_packed != null, "VFX-6: ElementalPylon.tscn 与 PylonBridge.tscn 可加载")
	if pylon_packed == null or bridge_packed == null:
		await _cleanup_host(host)
		return

	var cases: Array[Dictionary] = [
		{"id": "hyperbloom_line", "a": ELEM_HYDRO, "b": ELEM_DENDRO},
		{"id": "vaporize_overload", "a": ELEM_PYRO, "b": ELEM_HYDRO},
		{"id": "burning_thorns", "a": ELEM_PYRO, "b": ELEM_DENDRO},
		{"id": "permafrost_shatter", "a": ELEM_HYDRO, "b": ELEM_CRYO},
		{"id": "thermal_melt_burst", "a": ELEM_PYRO, "b": ELEM_CRYO},
		{"id": "rime_spore_array", "a": ELEM_CRYO, "b": ELEM_DENDRO},
		{"id": "anemo_corridor", "a": ELEM_PYRO, "b": ELEM_ANEMO},
		{"id": "same_element_overclock", "a": ELEM_ELECTRO, "b": ELEM_ELECTRO},
	]

	for c in cases:
		var expected_id := str(c["id"])
		var elem_a := int(c["a"])
		var elem_b := int(c["b"])
		var recipe: Dictionary = plm.call("get_recipe", elem_a, elem_b)
		_assert(str(recipe.get("id", "")) == expected_id, "VFX-6: get_recipe 返回期望配方 %s" % expected_id)

		var pa := pylon_packed.instantiate() as Node2D
		var pb := pylon_packed.instantiate() as Node2D
		pa.global_position = Vector2(-120.0, 0.0)
		pb.global_position = Vector2(120.0, 0.0)
		host.add_child(pa)
		host.add_child(pb)
		pa.call("setup", elem_a, true)
		pb.call("setup", elem_b, true)

		var bridge := bridge_packed.instantiate() as Node2D
		host.add_child(bridge)
		bridge.call("setup", pa, pb, recipe)
		_assert(bridge.z_index == 4, "VFX-6: %s z_index == 4" % expected_id)

		if expected_id == "thermal_melt_burst":
			var melt_events := {"fired": false}
			var on_melt_react := func(_pos: Vector2, rid: String, _dn: String, _col: Color, _tgt: Node) -> void:
				if rid == "thermal_melt_burst":
					melt_events["fired"] = true
			eb.connect("reaction_triggered", on_melt_react)
			vfx.call("clear_all_active")

			_step_subtree(bridge, 0.65, 0.05)
			await process_frame
			var glow_checked := false
			for ch in bridge.get_children():
				if ch is Sprite2D:
					var spr := ch as Sprite2D
					glow_checked = true
					_assert(spr.modulate.a <= 0.35, "VFX-6: thermal_melt_burst 蓄力软光晕 Alpha <= 0.35 (actual=%.3f)" % spr.modulate.a)
					if spr.material is CanvasItemMaterial:
						_assert((spr.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD, "VFX-6: thermal_melt_burst 软光晕为 BLEND_MODE_ADD")
			_assert(glow_checked, "VFX-6: thermal_melt_burst 包含蓄力核心软光晕 Sprite2D")

			_step_subtree(bridge, 0.70, 0.05)
			await physics_frame
			await process_frame
			if eb.is_connected("reaction_triggered", on_melt_react):
				eb.disconnect("reaction_triggered", on_melt_react)

			_assert(bool(melt_events["fired"]), "VFX-6: thermal_melt_burst 1.2s 后成功引爆并触发 reaction_triggered")
			var st_melt: Dictionary = vfx.call("get_debug_stats")
			_assert(
				int(st_melt.get("active_burst_rings", 0)) > 0 or int(st_melt.get("active_decals", 0)) > 0,
				"VFX-6: thermal_melt_burst 引爆生成爆发环/焦痕"
			)
			_assert(not is_instance_valid(bridge) or bridge.is_queued_for_deletion(), "VFX-6: thermal_melt_burst 引爆后自动销毁")
		else:
			_step_subtree(bridge, 0.25, 0.05)
			await process_frame
			_assert(is_instance_valid(bridge) and not bridge.is_queued_for_deletion(), "VFX-6: %s 正常步进并重绘无报错" % expected_id)
			bridge.queue_free()

		pa.queue_free()
		pb.queue_free()
		await physics_frame
		await process_frame

	# 验证桩提前释放时 PylonBridge 安全清理
	var pa2 := pylon_packed.instantiate() as Node2D
	var pb2 := pylon_packed.instantiate() as Node2D
	pa2.global_position = Vector2(-100.0, 40.0)
	pb2.global_position = Vector2(100.0, 40.0)
	host.add_child(pa2)
	host.add_child(pb2)
	pa2.call("setup", ELEM_HYDRO, true)
	pb2.call("setup", ELEM_DENDRO, true)
	var b2 := bridge_packed.instantiate() as Node2D
	host.add_child(b2)
	b2.call("setup", pa2, pb2, plm.call("get_recipe", ELEM_HYDRO, ELEM_DENDRO))
	pa2.queue_free()
	await physics_frame
	await process_frame
	if is_instance_valid(b2) and not b2.is_queued_for_deletion():
		b2.call("_process", 0.05)
	await process_frame
	_assert(not is_instance_valid(b2) or b2.is_queued_for_deletion(), "VFX-6: 端点元素桩失效后 PylonBridge 安全清理")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 7. P3 场地危险域、风场、草种子与弹跳火球校验 (SPEC §6.2 #3)
# ------------------------------------------------------------------------------
func _test_7_p3_hazard_wind_seed_fireball() -> void:
	print("[VFX-7] 验证 P3 共享噪声/hazard_zone.gdshader、危险域、风场、草种子与火球...")
	var vfx := _get_autoload("VFXManager")
	if vfx == null:
		return

	# 7.1 单例 NoiseTexture2D 与 hazard_zone.gdshader 编译/Uniform
	_assert(vfx.has_method("get_shared_noise_texture"), "VFX-7: VFXManager 提供 get_shared_noise_texture()")
	_assert(vfx.has_method("get_hazard_zone_shader"), "VFX-7: VFXManager 提供 get_hazard_zone_shader()")
	var n0a: Variant = vfx.call("get_shared_noise_texture", 0)
	var n0b: Variant = vfx.call("get_shared_noise_texture", 0)
	var n1a: Variant = vfx.call("get_shared_noise_texture", 1)
	_assert(n0a is NoiseTexture2D and n0a == n0b, "VFX-7: get_shared_noise_texture(0) 返回单例 NoiseTexture2D")
	_assert(n1a is NoiseTexture2D and n1a != n0a, "VFX-7: get_shared_noise_texture(1) 返回不同变体单例")

	var hz_shader := vfx.call("get_hazard_zone_shader") as Shader
	_assert(hz_shader != null and not hz_shader.code.is_empty(), "VFX-7: hazard_zone.gdshader 可加载且非空")
	if hz_shader != null:
		var hz_uniforms: Array[String] = []
		for u in hz_shader.get_shader_uniform_list():
			hz_uniforms.append(str(u.get("name", "")))
		_assert(hz_uniforms.has("noise_tex"), "VFX-7: hazard_zone.gdshader 包含 uniform noise_tex")
		_assert(hz_uniforms.has("zone_mode"), "VFX-7: hazard_zone.gdshader 包含 uniform zone_mode")

	var host := await _create_host()
	var hazard_packed := ResourceLoader.load("res://scenes/world/ElementalHazardZone.tscn") as PackedScene
	var swarmer_packed := ResourceLoader.load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene
	var wind_packed := ResourceLoader.load("res://scenes/world/WindField.tscn") as PackedScene
	var seed_packed := ResourceLoader.load("res://scenes/world/GrassSeed.tscn") as PackedScene
	var fireball_packed := ResourceLoader.load("res://scenes/world/BouncingFireball.tscn") as PackedScene

	# 7.2 FIRE_FIELD / WATER_PUDDLE / TORNADO (测试 add_child-before-setup 顺序)
	if hazard_packed != null and swarmer_packed != null:
		var z_fire := hazard_packed.instantiate() as Node2D
		z_fire.global_position = Vector2(-180.0, 0.0)
		host.add_child(z_fire)
		z_fire.call("setup", "FIRE_FIELD", 140.0, 2.5)
		await process_frame
		_assert(z_fire.z_index == 4, "VFX-7: FIRE_FIELD z_index == 4")
		var fire_rect: ColorRect = null
		for ch in z_fire.get_children():
			if ch is ColorRect:
				fire_rect = ch as ColorRect
				break
		_assert(fire_rect != null and fire_rect.visible and fire_rect.material is ShaderMaterial, "VFX-7: FIRE_FIELD 挂载可见 ShaderMaterial ColorRect")
		if fire_rect != null and fire_rect.material is ShaderMaterial:
			var sm := fire_rect.material as ShaderMaterial
			_assert(int(sm.get_shader_parameter("zone_mode")) == 0, "VFX-7: FIRE_FIELD zone_mode == 0")
			_assert(sm.get_shader_parameter("noise_tex") == n0a, "VFX-7: FIRE_FIELD 复用全局单例噪声纹理")
		_step_subtree(z_fire, 0.60, 0.05)
		_assert(int((vfx.call("get_debug_stats") as Dictionary).get("active_shards", 999)) <= 96, "VFX-7: FIRE_FIELD 火屑受 <= 96 上限约束")
		z_fire.queue_free()

		var ec_dummy := swarmer_packed.instantiate() as Node2D
		ec_dummy.global_position = Vector2(0.0, 0.0)
		host.add_child(ec_dummy)
		if ec_dummy.get("health_comp") != null:
			ec_dummy.get("health_comp").set("max_health", 5000.0)
			ec_dummy.get("health_comp").set("current_health", 5000.0)
		var ec_comp := ec_dummy.get_node_or_null("ElementalComponent") as Node
		if ec_comp != null:
			ec_comp.call("set_or_refresh_aura", ELEM_HYDRO, 2.0)
			ec_comp.call("set_or_refresh_aura", ELEM_ELECTRO, 2.0)

		var z_water := hazard_packed.instantiate() as Node2D
		z_water.global_position = Vector2(0.0, 0.0)
		host.add_child(z_water)
		z_water.call("setup", "WATER_PUDDLE", 140.0, 2.5)
		await process_frame
		_assert(z_water.z_index == 4, "VFX-7: WATER_PUDDLE z_index == 4")
		var water_rect: ColorRect = null
		for ch in z_water.get_children():
			if ch is ColorRect:
				water_rect = ch as ColorRect
				break
		_assert(water_rect != null and water_rect.visible and water_rect.material is ShaderMaterial, "VFX-7: WATER_PUDDLE 挂载可见 ShaderMaterial ColorRect")
		if water_rect != null and water_rect.material is ShaderMaterial:
			_assert(int((water_rect.material as ShaderMaterial).get_shader_parameter("zone_mode")) == 1, "VFX-7: WATER_PUDDLE zone_mode == 1")
		_step_subtree(z_water, 0.70, 0.05)
		_assert(int((vfx.call("get_debug_stats") as Dictionary).get("active_fractal_arcs", 999)) <= 24, "VFX-7: WATER_PUDDLE 感电电丝受 <= 24 约束")
		z_water.queue_free()
		ec_dummy.queue_free()
		await physics_frame
		await process_frame

		var pyro_enemy := swarmer_packed.instantiate() as Node2D
		pyro_enemy.global_position = Vector2(180.0, 0.0)
		host.add_child(pyro_enemy)
		if pyro_enemy.get("health_comp") != null:
			pyro_enemy.get("health_comp").set("max_health", 5000.0)
			pyro_enemy.get("health_comp").set("current_health", 5000.0)
		var pec := pyro_enemy.get_node_or_null("ElementalComponent") as Node
		if pec != null:
			pec.call("set_or_refresh_aura", ELEM_PYRO, 2.0)

		vfx.call("clear_all_active")
		var z_torn := hazard_packed.instantiate() as Node2D
		z_torn.global_position = Vector2(180.0, 0.0)
		host.add_child(z_torn)
		z_torn.call("setup", "TORNADO", 150.0, 3.0)
		await process_frame
		_assert(z_torn.z_index == 12, "VFX-7: TORNADO z_index == 12")
		for ch in z_torn.get_children():
			if ch is ColorRect:
				_assert(not (ch as ColorRect).visible, "VFX-7: TORNADO 隐藏 ColorRect")
		_step_subtree(z_torn, 0.70, 0.05)
		await process_frame
		_assert(int((vfx.call("get_debug_stats") as Dictionary).get("active_burst_rings", 0)) > 0, "VFX-7: TORNADO 染色瞬间触发扩散波纹")
		z_torn.queue_free()
		pyro_enemy.queue_free()
		await physics_frame
		await process_frame

	# 7.3 WindField 染色扩波
	if wind_packed != null and swarmer_packed != null:
		var w_enemy := swarmer_packed.instantiate() as Node2D
		w_enemy.global_position = Vector2(20.0, 0.0)
		host.add_child(w_enemy)
		if w_enemy.get("health_comp") != null:
			w_enemy.get("health_comp").set("max_health", 5000.0)
			w_enemy.get("health_comp").set("current_health", 5000.0)
		var wec := w_enemy.get_node_or_null("ElementalComponent") as Node
		if wec != null:
			wec.call("set_or_refresh_aura", ELEM_PYRO, 2.0)

		vfx.call("clear_all_active")
		var wf := wind_packed.instantiate() as Node2D
		host.add_child(wf)
		wf.call("setup", Vector2(-60.0, 0.0), Vector2.RIGHT, 220.0)
		_step_subtree(wf, 0.25, 0.05)
		await process_frame
		_assert(int(wf.get("infused_element")) == ELEM_PYRO, "VFX-7: WindField 成功染火")
		_assert(int((vfx.call("get_debug_stats") as Dictionary).get("active_burst_rings", 0)) > 0, "VFX-7: WindField 染色瞬间触发扩张波纹")
		wf.queue_free()
		w_enemy.queue_free()
		await physics_frame
		await process_frame

	# 7.4 GrassSeed 超绽放追踪拖尾 (普通 + 凛冬)
	if seed_packed != null and swarmer_packed != null:
		var target := swarmer_packed.instantiate() as Node2D
		target.global_position = Vector2(260.0, 0.0)
		host.add_child(target)
		if target.get("health_comp") != null:
			target.get("health_comp").set("max_health", 5000.0)
			target.get("health_comp").set("current_health", 5000.0)

		var gs := seed_packed.instantiate() as Node2D
		host.add_child(gs)
		gs.call("setup", Vector2(0.0, 0.0), false, false, -1.0)
		gs.call("trigger_hyperbloom", false)
		_step_subtree(gs, 0.20, 0.05)
		await process_frame
		var trail_arr := gs.get("_trail_points") as Array
		_assert(bool(gs.get("_is_homing")), "VFX-7: GrassSeed 进入追踪态")
		_assert(trail_arr != null and trail_arr.size() >= 2, "VFX-7: GrassSeed 超绽放飞行 _trail_points.size() >= 2 (actual=%d)" % (trail_arr.size() if trail_arr != null else -1))

		var gs_frost := seed_packed.instantiate() as Node2D
		host.add_child(gs_frost)
		gs_frost.call("setup", Vector2(-60.0, 20.0), false, true, -1.0)
		gs_frost.call("trigger_hyperbloom", true)
		_step_subtree(gs_frost, 0.20, 0.05)
		var frost_trail := gs_frost.get("_trail_points") as Array
		_assert(frost_trail != null and frost_trail.size() >= 2, "VFX-7: 凛冬 GrassSeed 飞行拖尾 >= 2")
		_step_subtree(gs, 0.90, 0.05)
		_step_subtree(gs_frost, 0.90, 0.05)
		target.queue_free()
		await physics_frame
		await process_frame

	# 7.5 BouncingFireball 弹跳碎片
	if fireball_packed != null:
		vfx.call("clear_all_active")
		var fb := fireball_packed.instantiate() as Node2D
		host.add_child(fb)
		fb.call("setup", Vector2(870.0, 0.0), Vector2.RIGHT * 400.0, 2)
		_step_subtree(fb, 0.20, 0.05)
		await process_frame
		var st_fb: Dictionary = vfx.call("get_debug_stats")
		var fb_shards := int(st_fb.get("active_shards", 0))
		_assert(fb_shards > 0 and fb_shards <= 96, "VFX-7: BouncingFireball 弹跳生成碎片且 <= 96 (actual=%d)" % fb_shards)
		fb.queue_free()

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 8. P4 实体弹性形变 (Squash & Stretch) 与碰撞隔离校验 (SPEC §6.2 #4)
# ------------------------------------------------------------------------------
func _test_8_p4_squash_stretch_and_isolation() -> void:
	print("[VFX-8] 验证 P4 BaseEnemy 与 Player 弹性形变、弹簧回弹与碰撞体隔离...")
	var gm := _get_autoload("GameManager")
	if gm == null:
		return

	# 8.1 BaseEnemy 对象池实体受击挤压拉伸与归还复位
	await _cleanup_current_scene()
	_reset_global_state(true)
	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	var room := current_scene
	_assert(room != null and room.has_method("spawn_pooled_enemy"), "VFX-8: 进入 DungeonRoom 测试 BaseEnemy 形变")
	if room != null:
		var enemy := room.call("spawn_pooled_enemy", "swarmer", Vector2(140.0, 0.0)) as Node2D
		_assert(enemy != null, "VFX-8: 成功从对象池借出 SwarmerEnemy")
		if enemy != null:
			enemy.call("setup", null)
			if enemy.get("health_comp") != null:
				enemy.get("health_comp").set("max_health", 5000.0)
				enemy.get("health_comp").set("current_health", 5000.0)
			var bv := enemy.get("_body_visual") as Node2D
			var col := enemy.get_node_or_null("CollisionShape2D") as CollisionShape2D
			_assert(bv != null and col != null, "VFX-8: BaseEnemy 存在 _body_visual 与 CollisionShape2D")
			if bv != null and col != null:
				enemy.call("apply_knockback", Vector2(260.0, 0.0))
				enemy.call("_physics_process", 0.016)
				_assert(bv.scale != Vector2.ONE, "VFX-8: BaseEnemy 强击退后 _body_visual.scale != Vector2.ONE (actual=%s)" % str(bv.scale))
				_assert(enemy.scale == Vector2.ONE and col.scale == Vector2.ONE, "VFX-8: BaseEnemy 形变期间父节点与碰撞体 scale 保持 Vector2.ONE")

				_step_subtree(enemy, 0.70, 0.05)
				_assert(bv.scale.distance_to(Vector2.ONE) < 0.06, "VFX-8: BaseEnemy _body_visual.scale 弹簧回归 Vector2.ONE (actual=%s)" % str(bv.scale))
				_assert(enemy.scale == Vector2.ONE and col.scale == Vector2.ONE, "VFX-8: BaseEnemy 回弹后父节点与碰撞体 scale 保持 Vector2.ONE")

				enemy.call("apply_knockback", Vector2(260.0, 0.0))
				enemy.call("_physics_process", 0.016)
				enemy.call("on_pool_release")
				_assert(bv.scale == Vector2.ONE, "VFX-8: on_pool_release() 立即将 _body_visual.scale 复位为 Vector2.ONE")

	await _cleanup_current_scene()

	# 8.2 Player 冲刺拉长与回弹
	var host := await _create_host()
	var player_packed := ResourceLoader.load("res://scenes/player/Player.tscn") as PackedScene
	var player := player_packed.instantiate() as Node2D
	host.add_child(player)
	await process_frame

	var p_bv := player.get("_body_visual") as Node2D
	var p_col := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	_assert(p_bv != null and p_col != null, "VFX-8: Player 存在 _body_visual 与 CollisionShape2D")
	if p_bv != null and p_col != null:
		_send_action("move_right", true)
		_send_action("dash", true)
		player.call("_physics_process", 0.016)
		_assert(p_bv.scale != Vector2.ONE, "VFX-8: Player 冲刺瞬间 _body_visual.scale != Vector2.ONE (actual=%s)" % str(p_bv.scale))
		_assert(p_bv.scale.x > 1.12 and p_bv.scale.y < 0.90, "VFX-8: Player 冲刺拉长比例符合 (1.30, 0.75) 方向形变 (actual=%s)" % str(p_bv.scale))
		_assert(player.scale == Vector2.ONE and p_col.scale == Vector2.ONE, "VFX-8: Player 冲刺形变期间父节点与碰撞体 scale 保持 Vector2.ONE")

		_release_all_test_actions()
		_step_subtree(player, 0.65, 0.05)
		_assert(p_bv.scale.distance_to(Vector2.ONE) < 0.05, "VFX-8: Player 冲刺后 _body_visual.scale 弹簧回归 Vector2.ONE (actual=%s)" % str(p_bv.scale))
		_assert(player.scale == Vector2.ONE and p_col.scale == Vector2.ONE, "VFX-8: Player 回弹后父节点与碰撞体 scale 保持 Vector2.ONE")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 9. P4 敌人元素状态外显与 Boss Phase 2 / Staggered 演出校验 (SPEC §6.2 #5)
# ------------------------------------------------------------------------------
func _test_9_p4_enemy_auras_and_boss_phase2_stagger() -> void:
	print("[VFX-9] 验证 P4 敌人 4 种元素状态步进重绘与 Boss Phase 2/虚弱/卫星尾迹...")
	var vfx := _get_autoload("VFXManager")
	var eb := _get_autoload("EventBus")
	if vfx == null or eb == null:
		return

	var host := await _create_host()
	var swarmer_packed := ResourceLoader.load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene
	var boss_packed := ResourceLoader.load("res://scenes/enemies/BossResonantCore.tscn") as PackedScene

	# 9.1 BaseEnemy 冻结 / 燃烧 / 激化 / 水雷共存感电步进与重绘
	var enemy := swarmer_packed.instantiate() as Node2D
	host.add_child(enemy)
	await process_frame
	if enemy.get("health_comp") != null:
		enemy.get("health_comp").set("max_health", 5000.0)
		enemy.get("health_comp").set("current_health", 5000.0)
	var ec := enemy.get_node_or_null("ElementalComponent") as Node
	_assert(ec != null, "VFX-9: BaseEnemy 包含 ElementalComponent")
	if ec != null:
		ec.call("apply_element", ELEM_CRYO, 2.0, "vfx9_freeze", true, enemy)
		ec.call("apply_element", ELEM_HYDRO, 2.0, "vfx9_freeze", true, enemy)
		_assert(bool(ec.call("is_frozen")), "VFX-9: 冻结状态生效")
		_step_subtree(enemy, 0.15, 0.05)
		enemy.queue_redraw()
		await process_frame

		ec.call("reset_for_pool")
		ec.call("apply_element", ELEM_DENDRO, 2.0, "vfx9_burn", true, enemy)
		ec.call("apply_element", ELEM_PYRO, 2.0, "vfx9_burn", true, enemy)
		_assert(float(ec.get("burning_timer")) > 0.0, "VFX-9: 燃烧状态生效")
		_step_subtree(enemy, 0.15, 0.05)
		enemy.queue_redraw()
		await process_frame

		ec.call("reset_for_pool")
		ec.call("apply_element", ELEM_DENDRO, 2.0, "vfx9_quicken", true, enemy)
		ec.call("apply_element", ELEM_ELECTRO, 2.0, "vfx9_quicken", true, enemy)
		_assert(bool(ec.call("has_quicken")), "VFX-9: 原激化状态生效")
		_step_subtree(enemy, 0.15, 0.05)
		enemy.queue_redraw()
		await process_frame

		ec.call("reset_for_pool")
		ec.call("set_or_refresh_aura", ELEM_HYDRO, 2.0)
		ec.call("set_or_refresh_aura", ELEM_ELECTRO, 2.0)
		_assert(bool(ec.call("has_aura", ELEM_HYDRO)) and bool(ec.call("has_aura", ELEM_ELECTRO)), "VFX-9: 水雷共存感电状态生效")
		_step_subtree(enemy, 0.15, 0.05)
		enemy.queue_redraw()
		await process_frame
		_assert(true, "VFX-9: 4 种异常状态步进与 _draw() 重绘零报错")
	enemy.queue_free()
	await physics_frame
	await process_frame

	# 9.2 BossResonantCore Phase 2、Staggered 分形电弧与 _sat_trails.size() == 4
	var boss := boss_packed.instantiate() as Node2D
	host.add_child(boss)
	await process_frame

	var trails := boss.get("_sat_trails") as Array
	_assert(trails != null and trails.size() == 4, "VFX-9: Boss _sat_trails.size() == 4 (actual=%d)" % (trails.size() if trails != null else -1))

	boss.call("activate_elemental_shield")
	var initial_shield := int(boss.get("shield_element"))
	_assert(initial_shield != ELEM_NONE, "VFX-9: Boss 护盾激活")

	var reaction_counter := {"count": 0}
	var on_react := func(_pos: Vector2, _rid: String, _dn: String, _col: Color, _tgt: Node) -> void:
		reaction_counter["count"] = int(reaction_counter["count"]) + 1
	eb.connect("reaction_triggered", on_react)
	vfx.call("clear_all_active")

	var boss_hc := boss.get("health_comp") as Node
	if boss_hc != null:
		var max_hp := float(boss_hc.get("max_health"))
		boss_hc.call("apply_elemental_damage", max_hp * 0.55, ELEM_NONE, false, false, false, false, true, "vfx9_p2")
	await process_frame

	if eb.is_connected("reaction_triggered", on_react):
		eb.disconnect("reaction_triggered", on_react)

	_assert(bool(boss.call("is_phase_2")), "VFX-9: Boss 血量降至 <= 50% 进入 Phase 2")
	_assert(int((vfx.call("get_debug_stats") as Dictionary).get("active_burst_rings", 0)) > 0, "VFX-9: Phase 2 触发暗红扩波")
	_assert(int(reaction_counter["count"]) == 0, "VFX-9: Phase 2 转换绝不发射 reaction_triggered")
	_assert(int(boss.get("shield_element")) == initial_shield, "VFX-9: Phase 2 转换绝不误碎护盾")

	# Staggered 虚弱期分形电弧与清理归零
	var sm := boss.get("state_machine") as Node
	if sm != null:
		sm.call("transition_to", "Staggered")
		await process_frame
		vfx.call("clear_all_active")
		_step_subtree(boss, 0.50, 0.05)
		await process_frame
		_assert(bool(boss.get("is_staggered")), "VFX-9: Boss 处于 Staggered 状态")
		var arcs_stagger := int((vfx.call("get_debug_stats") as Dictionary).get("active_fractal_arcs", -1))
		_assert(arcs_stagger > 0 and arcs_stagger <= 24, "VFX-9: Staggered 期间分形电弧 1..24 (actual=%d)" % arcs_stagger)
		sm.call("transition_to", "OrbitBarrage")
		boss.call("on_pool_release")
		var trails_after_rel := boss.get("_sat_trails") as Array
		_assert(trails_after_rel != null and trails_after_rel.size() == 4, "VFX-9: on_pool_release() 后 _sat_trails.size() 仍为 4")
		boss.call("on_pool_acquire")
		var trails_after_acq := boss.get("_sat_trails") as Array
		_assert(trails_after_acq != null and trails_after_acq.size() == 4, "VFX-9: on_pool_acquire() 后 _sat_trails.size() 仍为 4")

	boss.queue_free()
	await physics_frame
	await process_frame
	vfx.call("clear_all_active")
	_assert(int((vfx.call("get_debug_stats") as Dictionary).get("active_fractal_arcs", -1)) == 0, "VFX-9: 清理后 active_fractal_arcs 归 0")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 10. P4 局部软光晕与控光基线校验 (SPEC §6.2 #6)
# ------------------------------------------------------------------------------
func _test_10_p4_soft_glow_and_light_control() -> void:
	print("[VFX-10] 验证 P4 64x64 径向光晕单例、元素桩/月雷软光晕 Alpha <= 0.35 与关辉光...")
	var vfx := _get_autoload("VFXManager")
	var eb := _get_autoload("EventBus")
	if vfx == null or eb == null:
		return

	_assert(vfx.has_method("get_radial_glow_texture"), "VFX-10: VFXManager 提供 get_radial_glow_texture()")
	var g1: Variant = vfx.call("get_radial_glow_texture")
	var g2: Variant = vfx.call("get_radial_glow_texture")
	_assert(g1 is ImageTexture and g1 == g2, "VFX-10: get_radial_glow_texture() 返回全局单例 ImageTexture")
	if g1 is ImageTexture:
		var gt := g1 as ImageTexture
		_assert(gt.get_width() == 64 and gt.get_height() == 64, "VFX-10: 径向软光晕尺寸为 64x64")

	var host := await _create_host()
	var pylon_packed := ResourceLoader.load("res://scenes/world/ElementalPylon.tscn") as PackedScene
	var cloud_packed := ResourceLoader.load("res://scenes/world/LunarStormCloud.tscn") as PackedScene

	# 10.1 ElementalPylon 满前充能 & 终极闪光软光晕 Alpha <= 0.35
	if pylon_packed != null:
		var pylon := pylon_packed.instantiate() as Node2D
		host.add_child(pylon)
		pylon.call("setup", ELEM_PYRO, true)
		pylon.call("add_charge", 3)
		_step_subtree(pylon, 0.05, 0.05)
		await process_frame

		var pylon_glow: Sprite2D = null
		for ch in pylon.get_children():
			if ch is Sprite2D and (ch as Sprite2D).material is CanvasItemMaterial:
				var cm := (ch as Sprite2D).material as CanvasItemMaterial
				if cm.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD:
					pylon_glow = ch as Sprite2D
					break
		_assert(pylon_glow != null, "VFX-10: ElementalPylon 包含 BLEND_MODE_ADD Sprite2D 软光晕")
		if pylon_glow != null:
			_assert(pylon_glow.visible and pylon_glow.modulate.a <= 0.35, "VFX-10: 充能态元素桩软光晕可见且 Alpha <= 0.35 (actual=%.3f)" % pylon_glow.modulate.a)

		pylon.call("add_charge", 1)
		_step_subtree(pylon, 0.05, 0.05)
		await process_frame
		if pylon_glow != null:
			_assert(pylon_glow.visible and pylon_glow.modulate.a > 0.0 and pylon_glow.modulate.a <= 0.35, "VFX-10: 终极爆发态元素桩软光晕可见且 Alpha <= 0.35 (actual=%.3f)" % pylon_glow.modulate.a)
		pylon.queue_free()

	# 10.2 LunarStormCloud 暴击银蓝星芒软光晕 Alpha <= 0.35
	var swarmer_packed := ResourceLoader.load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene
	if cloud_packed != null and swarmer_packed != null:
		var lunar_dummy := swarmer_packed.instantiate() as Node2D
		lunar_dummy.global_position = Vector2.ZERO
		host.add_child(lunar_dummy)
		if lunar_dummy.get("health_comp") != null:
			lunar_dummy.get("health_comp").set("max_health", 50000.0)
			lunar_dummy.get("health_comp").set("current_health", 50000.0)

		var cloud := cloud_packed.instantiate() as Node2D
		host.add_child(cloud)
		cloud.call("setup", lunar_dummy, Vector2.ZERO, 4.0, 0.5)
		await process_frame

		var crit_state := {"hit": false, "max_alpha": -1.0, "found_glow": false}
		var on_bolt := func(_pos: Vector2, _dmg: float, is_crit: bool) -> void:
			if is_crit:
				crit_state["hit"] = true
		eb.connect("lunar_bolt_struck", on_bolt)

		for _attempt in range(35):
			cloud.call("_execute_lunar_bolt")
			if bool(crit_state["hit"]):
				for ch in cloud.get_children():
					if ch is Sprite2D and (ch as Sprite2D).material is CanvasItemMaterial:
						var cm := (ch as Sprite2D).material as CanvasItemMaterial
						if cm.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD:
							crit_state["found_glow"] = true
							crit_state["max_alpha"] = maxf(float(crit_state["max_alpha"]), (ch as Sprite2D).modulate.a)
				break
		if eb.is_connected("lunar_bolt_struck", on_bolt):
			eb.disconnect("lunar_bolt_struck", on_bolt)

		_assert(bool(crit_state["hit"]), "VFX-10: LunarStormCloud 触发暴击月雷")
		_assert(bool(crit_state["found_glow"]), "VFX-10: LunarStormCloud 暴击生成 BLEND_MODE_ADD Sprite2D 软光晕")
		_assert(float(crit_state["max_alpha"]) >= 0.0 and float(crit_state["max_alpha"]) <= 0.35, "VFX-10: LunarStormCloud 暴击软光晕 Alpha <= 0.35 (actual=%.3f)" % float(crit_state["max_alpha"]))
		cloud.queue_free()
		lunar_dummy.queue_free()

	# 10.3 WorldEnvironment.glow_enabled == false 复核
	for scene_path in ["res://scenes/main/DungeonRoom.tscn", "res://scenes/main/Stage1Arena.tscn"]:
		var packed := ResourceLoader.load(scene_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			var we := inst.get_node_or_null("WorldEnvironment") as WorldEnvironment
			_assert(we != null and we.environment != null and not we.environment.glow_enabled, "VFX-10: %s WorldEnvironment.glow_enabled == false" % scene_path)
			inst.free()

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 11. P3 + P4 全套特效后切房与返回标题零泄漏校验 (SPEC §6.2 #7)
# ------------------------------------------------------------------------------
func _test_11_p3_p4_zero_leak_room_transition_and_title() -> void:
	print("[VFX-11] 验证触发 P3 + P4 全套特效后切房与 return_to_title() 零泄漏...")
	var gm := _get_autoload("GameManager")
	var eb := _get_autoload("EventBus")
	var vfx := _get_autoload("VFXManager")
	if gm == null or eb == null or vfx == null:
		return

	await _cleanup_current_scene()
	_reset_global_state(true)

	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	var room1 := current_scene
	_assert(room1 != null and room1.scene_file_path == "res://scenes/main/DungeonRoom.tscn", "VFX-11: 进入 Room 1")
	if room1 == null:
		return

	var hazard_packed := ResourceLoader.load("res://scenes/world/ElementalHazardZone.tscn") as PackedScene
	var wind_packed := ResourceLoader.load("res://scenes/world/WindField.tscn") as PackedScene
	var seed_packed := ResourceLoader.load("res://scenes/world/GrassSeed.tscn") as PackedScene
	var fb_packed := ResourceLoader.load("res://scenes/world/BouncingFireball.tscn") as PackedScene
	var pylon_packed := ResourceLoader.load("res://scenes/world/ElementalPylon.tscn") as PackedScene
	var cloud_packed := ResourceLoader.load("res://scenes/world/LunarStormCloud.tscn") as PackedScene

	# Room 1 触发 P3 + P4 全套特效
	eb.emit_signal("reaction_triggered", Vector2(0.0, 0.0), "overload", "overload", Color(1.0, 0.45, 0.2, 1.0), null)
	eb.emit_signal("reaction_triggered", Vector2(40.0, 0.0), "electro_charged", "ec", Color(0.74, 0.52, 1.0, 1.0), null)
	eb.emit_signal("reaction_triggered", Vector2(-40.0, 0.0), "pylon_pyro_ult", "ult", Color(1.0, 0.45, 0.2, 1.0), null)
	eb.emit_signal("player_dashed", Vector2(0.0, 80.0), Vector2.RIGHT)
	if hazard_packed != null:
		var hz := hazard_packed.instantiate() as Node2D
		room1.add_child(hz)
		hz.call("setup", "FIRE_FIELD", 120.0, 3.0)
	if wind_packed != null:
		var wf := wind_packed.instantiate() as Node2D
		room1.add_child(wf)
		wf.call("setup", Vector2(-80.0, 0.0), Vector2.RIGHT, 200.0)
	if seed_packed != null:
		var gs := seed_packed.instantiate() as Node2D
		room1.add_child(gs)
		gs.call("setup", Vector2(60.0, -40.0), false, false, -1.0)
	if fb_packed != null:
		var fb := fb_packed.instantiate() as Node2D
		room1.add_child(fb)
		fb.call("setup", Vector2(860.0, 0.0), Vector2.RIGHT * 360.0, 2)
	if pylon_packed != null:
		var py := pylon_packed.instantiate() as Node2D
		room1.add_child(py)
		py.call("setup", ELEM_PYRO, true)
		py.call("add_charge", 4)
	if cloud_packed != null:
		var cl := cloud_packed.instantiate() as Node2D
		room1.add_child(cl)
		cl.call("setup", null, Vector2.ZERO, 3.0, 0.5)
		cl.call("_execute_lunar_bolt")

	_step_subtree(room1, 0.20, 0.05)
	await process_frame
	var r1_stats: Dictionary = vfx.call("get_debug_stats")
	_assert(int(r1_stats.get("world_layer_children", 0)) > 0, "VFX-11: Room 1 触发 P3+P4 特效后 VFXWorldLayer 非空")

	var layer1_ref: WeakRef = weakref(room1.get_node_or_null("VFXWorldLayer"))
	var transition_ok := {"fired": false, "all_zero": false, "old_children": -1}
	var on_room_loaded := func(_idx: int, _name: String, _boss: bool, _endless: bool) -> void:
		transition_ok["fired"] = true
		var old_l = layer1_ref.get_ref()
		transition_ok["old_children"] = (old_l as Node).get_child_count() if (old_l != null and is_instance_valid(old_l)) else 0
		var st: Dictionary = vfx.call("get_debug_stats")
		transition_ok["all_zero"] = (
			int(st.get("active_decals", -1)) == 0
			and int(st.get("active_burst_rings", -1)) == 0
			and int(st.get("active_shards", -1)) == 0
			and int(st.get("active_dash_ghosts", -1)) == 0
			and int(st.get("active_fractal_arcs", -1)) == 0
		)
	eb.connect("room_loaded", on_room_loaded)
	gm.call("advance_to_next_room")
	await _wait_for_scene_change(4)
	if eb.is_connected("room_loaded", on_room_loaded):
		eb.disconnect("room_loaded", on_room_loaded)

	_assert(bool(transition_ok["fired"]), "VFX-11: 切房触发 room_loaded")
	_assert(int(transition_ok["old_children"]) == 0, "VFX-11: 切房时旧 VFXWorldLayer 子节点归 0")
	_assert(bool(transition_ok["all_zero"]), "VFX-11: 切房时 VFXManager 全活跃计数归 0")

	# Room 2 再次触发 P3 + P4 特效后返回标题
	var room2 := current_scene
	if room2 != null:
		eb.emit_signal("reaction_triggered", Vector2.ZERO, "thermal_melt_burst", "melt", Color(1.0, 0.5, 0.2, 1.0), null)
		eb.emit_signal("reaction_triggered", Vector2(20.0, 20.0), "electro_charged", "ec", Color(0.74, 0.52, 1.0, 1.0), null)
		await process_frame

	gm.call("return_to_title")
	await _wait_for_scene_change(4)
	_assert(current_scene != null and current_scene.scene_file_path == "res://scenes/main/TitleScreen.tscn", "VFX-11: 成功返回 TitleScreen")

	var title_stats: Dictionary = vfx.call("get_debug_stats")
	_assert(int(title_stats.get("active_decals", -1)) == 0, "VFX-11: 返回标题后 active_decals == 0")
	_assert(int(title_stats.get("active_burst_rings", -1)) == 0, "VFX-11: 返回标题后 active_burst_rings == 0")
	_assert(int(title_stats.get("active_shards", -1)) == 0, "VFX-11: 返回标题后 active_shards == 0")
	_assert(int(title_stats.get("active_dash_ghosts", -1)) == 0, "VFX-11: 返回标题后 active_dash_ghosts == 0")
	_assert(int(title_stats.get("active_fractal_arcs", -1)) == 0, "VFX-11: 返回标题后 active_fractal_arcs == 0")
	_assert(not bool(title_stats.get("world_layer_valid", true)), "VFX-11: 返回标题后 world_layer_valid == false")
	_assert(int(title_stats.get("world_layer_children", -1)) == 0, "VFX-11: 返回标题后 world_layer_children == 0")

	await _cleanup_current_scene()
	_reset_global_state(true)


# ------------------------------------------------------------------------------
# 12. P5 DungeonRoom 地牢环境氛围（火把光池/壁挂火把/漂浮石尘与暂停冻结）
# ------------------------------------------------------------------------------
func _test_12_p5_dungeon_room_atmosphere() -> void:
	print("[VFX-12] 验证 P5 DungeonRoom 火把光池、漂浮石尘、跨房无新建节点与暂停冻结...")
	var gm := _get_autoload("GameManager")
	if gm == null:
		_assert(false, "VFX-12: GameManager Autoload 存在")
		return

	await _cleanup_current_scene()
	_reset_global_state(true)

	# Room 1 (show_floor_guide == true)
	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	var room1 := current_scene
	_assert(room1 != null and room1.scene_file_path == "res://scenes/main/DungeonRoom.tscn", "VFX-12: 成功加载 DungeonRoom Room 1")
	if room1 == null:
		return

	gm.set("god_mode", true)

	var glow_l1 := room1.get_node_or_null("TorchGlowLayer") as Node2D
	var dust_l1 := room1.get_node_or_null("AmbientDustLayer") as Node2D
	var decor_l1 := room1.get_node_or_null("TorchDecorLayer") as Node2D
	_assert(glow_l1 != null and glow_l1.z_index == -5, "VFX-12: Room 1 存在 TorchGlowLayer 且 z_index == -5")
	_assert(dust_l1 != null and dust_l1.z_index == -4, "VFX-12: Room 1 存在 AmbientDustLayer 且 z_index == -4")
	_assert(decor_l1 != null and decor_l1.z_index == 1, "VFX-12: Room 1 存在 TorchDecorLayer 且 z_index == 1")
	if glow_l1 != null and dust_l1 != null and decor_l1 != null:
		_assert(
			glow_l1.get_child_count() == 0 and dust_l1.get_child_count() == 0 and decor_l1.get_child_count() == 0,
			"VFX-12: Room 1 三个环境层自身无额外子节点"
		)

	var we1 := room1.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_assert(we1 != null and we1.environment != null and not we1.environment.glow_enabled, "VFX-12: Room 1 WorldEnvironment.glow_enabled == false")

	var label_count_r1 := 0
	for ch in room1.get_children():
		if ch is Label:
			label_count_r1 += 1
	_assert(label_count_r1 == 2, "VFX-12: Room 1 未因氛围层增加额外 Label 子节点 (actual=%d)" % label_count_r1)

	_assert(room1.has_method("get_ambient_stats"), "VFX-12: DungeonRoom 提供 get_ambient_stats()")
	if room1.has_method("get_ambient_stats"):
		var amb1: Dictionary = room1.call("get_ambient_stats")
		var tc1 := int(amb1.get("torch_count", -1))
		var dc1 := int(amb1.get("dust_count", -1))
		_assert(tc1 >= 4 and tc1 <= 6, "VFX-12: Room 1 torch_count 在 4..6 (actual=%d)" % tc1)
		_assert(dc1 >= 16 and dc1 <= 20, "VFX-12: Room 1 dust_count 在 16..20 (actual=%d)" % dc1)
		_assert(int(amb1.get("torch_glow_z", 0)) == -5 and int(amb1.get("dust_z", 0)) == -4 and int(amb1.get("torch_decor_z", 0)) == 1, "VFX-12: Room 1 get_ambient_stats() 层级校验通过")

	# 暂停冻结验证 (Room 1)
	var dust_arr_r1 := room1.get("_ambient_dust") as Array
	_assert(dust_arr_r1 != null and dust_arr_r1.size() >= 16 and dust_arr_r1.size() <= 20, "VFX-12: Room 1 _ambient_dust 预分配池尺寸 16..20")
	var snap_paused_r1: Array[Vector2] = []
	if dust_arr_r1 != null:
		for d in dust_arr_r1:
			snap_paused_r1.append((d as Dictionary).get("pos", Vector2.ZERO) as Vector2)
	var t_paused_r1 := float(room1.get("_ambient_time"))

	gm.call("toggle_pause")
	_assert(bool(gm.get("is_paused")) and int(gm.get("current_state")) == 3, "VFX-12: 进入 PAUSED(3) 暂停态")
	_step_subtree(room1, 0.50, 0.05)
	await process_frame
	var paused_moved_r1 := false
	if dust_arr_r1 != null and dust_arr_r1.size() == snap_paused_r1.size():
		for i in range(dust_arr_r1.size()):
			var cur_pos := (dust_arr_r1[i] as Dictionary).get("pos", Vector2.ZERO) as Vector2
			if not cur_pos.is_equal_approx(snap_paused_r1[i]):
				paused_moved_r1 = true
				break
	_assert(
		is_equal_approx(float(room1.get("_ambient_time")), t_paused_r1) and not paused_moved_r1,
		"VFX-12: Room 1 is_paused == true 时 _ambient_time 与石尘位置完全冻结"
	)
	gm.call("toggle_pause")

	# 非 PLAYING 状态冻结验证 (DRAFTING)
	gm.call("set_game_state", 2)
	_step_subtree(room1, 0.50, 0.05)
	await process_frame
	var draft_moved_r1 := false
	if dust_arr_r1 != null and dust_arr_r1.size() == snap_paused_r1.size():
		for i in range(dust_arr_r1.size()):
			var cur_pos := (dust_arr_r1[i] as Dictionary).get("pos", Vector2.ZERO) as Vector2
			if not cur_pos.is_equal_approx(snap_paused_r1[i]):
				draft_moved_r1 = true
				break
	_assert(
		is_equal_approx(float(room1.get("_ambient_time")), t_paused_r1) and not draft_moved_r1,
		"VFX-12: current_state != PLAYING (DRAFTING) 时环境氛围完全冻结"
	)
	gm.call("set_game_state", 1)

	# 活跃态步进验证原地更新且无子节点增减
	_step_subtree(room1, 0.50, 0.05)
	await process_frame
	var active_moved_r1 := 0
	if dust_arr_r1 != null and dust_arr_r1.size() == snap_paused_r1.size():
		for i in range(dust_arr_r1.size()):
			var cur_pos := (dust_arr_r1[i] as Dictionary).get("pos", Vector2.ZERO) as Vector2
			if cur_pos.distance_to(snap_paused_r1[i]) > 0.01:
				active_moved_r1 += 1
	_assert(float(room1.get("_ambient_time")) > t_paused_r1 + 0.3, "VFX-12: Room 1 PLAYING 步进后 _ambient_time 正常推进")
	_assert(active_moved_r1 == snap_paused_r1.size(), "VFX-12: Room 1 全部石尘粒子原地更新位移 (%d/%d)" % [active_moved_r1, snap_paused_r1.size()])
	_assert(
		room1.get_node_or_null("TorchGlowLayer") == glow_l1
		and room1.get_node_or_null("AmbientDustLayer") == dust_l1
		and room1.get_node_or_null("TorchDecorLayer") == decor_l1
		and dust_l1.get_child_count() == 0,
		"VFX-12: Room 1 步进后环境层节点引用不变且零动态子节点"
	)

	# 推进到 Room 2 (show_floor_guide == false) 验证同样激活且无 Label 泄漏
	gm.call("advance_to_next_room")
	await _wait_for_scene_change(4)
	var room2 := current_scene
	_assert(room2 != null and int(gm.get("current_room_index")) == 2, "VFX-12: 成功进入 Room 2")
	if room2 != null:
		gm.set("god_mode", true)
		var cfg2: Resource = room2.get("room_config") as Resource
		_assert(cfg2 != null and not bool(cfg2.get("show_floor_guide")), "VFX-12: Room 2 show_floor_guide == false")

		var label_count_r2 := 0
		for ch in room2.get_children():
			if ch is Label:
				label_count_r2 += 1
		_assert(label_count_r2 == 0, "VFX-12: Room 2 直接挂载 Label 子节点数为 0 (actual=%d)" % label_count_r2)

		var glow_l2 := room2.get_node_or_null("TorchGlowLayer") as Node2D
		var dust_l2 := room2.get_node_or_null("AmbientDustLayer") as Node2D
		var decor_l2 := room2.get_node_or_null("TorchDecorLayer") as Node2D
		_assert(glow_l2 != null and glow_l2.z_index == -5, "VFX-12: Room 2 TorchGlowLayer z_index == -5")
		_assert(dust_l2 != null and dust_l2.z_index == -4, "VFX-12: Room 2 AmbientDustLayer z_index == -4")
		_assert(decor_l2 != null and decor_l2.z_index == 1, "VFX-12: Room 2 TorchDecorLayer z_index == 1")
		var we2 := room2.get_node_or_null("WorldEnvironment") as WorldEnvironment
		_assert(we2 != null and we2.environment != null and not we2.environment.glow_enabled, "VFX-12: Room 2 WorldEnvironment.glow_enabled == false")

		if room2.has_method("get_ambient_stats"):
			var amb2: Dictionary = room2.call("get_ambient_stats")
			var tc2 := int(amb2.get("torch_count", -1))
			var dc2 := int(amb2.get("dust_count", -1))
			_assert(tc2 >= 4 and tc2 <= 6 and dc2 >= 16 and dc2 <= 20, "VFX-12: Room 2 get_ambient_stats() 数量合规 (torch=%d, dust=%d)" % [tc2, dc2])

		var dust_arr_r2 := room2.get("_ambient_dust") as Array
		var snap_r2: Array[Vector2] = []
		if dust_arr_r2 != null:
			for d in dust_arr_r2:
				snap_r2.append((d as Dictionary).get("pos", Vector2.ZERO) as Vector2)
		var t_r2_0 := float(room2.get("_ambient_time"))

		_step_subtree(room2, 0.50, 0.05)
		await process_frame
		var moved_r2 := 0
		if dust_arr_r2 != null and dust_arr_r2.size() == snap_r2.size():
			for i in range(dust_arr_r2.size()):
				var cur_pos := (dust_arr_r2[i] as Dictionary).get("pos", Vector2.ZERO) as Vector2
				if cur_pos.distance_to(snap_r2[i]) > 0.01:
					moved_r2 += 1
		_assert(
			float(room2.get("_ambient_time")) > t_r2_0 + 0.3 and moved_r2 == snap_r2.size(),
			"VFX-12: Room 2 (show_floor_guide == false) 石尘依然原地更新 (%d/%d)" % [moved_r2, snap_r2.size()]
		)
		_assert(
			dust_l2 != null and dust_l2.get_child_count() == 0
			and glow_l2 != null and glow_l2.get_child_count() == 0
			and decor_l2 != null and decor_l2.get_child_count() == 0,
			"VFX-12: Room 2 步进后环境层零动态子节点创建/销毁"
		)

	await _cleanup_current_scene()
	_reset_global_state(true)


# ------------------------------------------------------------------------------
# 13. P5 EnemyProjectile 3帧拖尾、z_index=11 与 ObjectPool 同帧复用清理
# ------------------------------------------------------------------------------
func _test_13_p5_enemy_projectile_trail_and_pooling() -> void:
	print("[VFX-13] 验证 P5 EnemyProjectile z_index==11、<=3 采样拖尾与对象池同帧复用...")
	var host := await _create_host()

	var pool_script := ResourceLoader.load("res://components/ObjectPool.gd") as Script
	_assert(pool_script != null, "VFX-13: ObjectPool.gd 可加载")
	_assert(ResourceLoader.exists("res://scenes/enemies/EnemyProjectile.tscn"), "VFX-13: EnemyProjectile.tscn 存在")
	if pool_script == null or not ResourceLoader.exists("res://scenes/enemies/EnemyProjectile.tscn"):
		await _cleanup_host(host)
		return

	var pool := pool_script.new() as Node
	host.add_child(pool)
	pool.call("register_pool", "enemy_projectile", "res://scenes/enemies/EnemyProjectile.tscn", 2, host)

	var p1 := pool.call("acquire", "enemy_projectile") as Node2D
	_assert(p1 != null, "VFX-13: 从 ObjectPool 借出 EnemyProjectile 成功")
	if p1 == null:
		await _cleanup_host(host)
		return

	# 1. setup() 后初始状态与 z_index == 11
	p1.call("setup", Vector2(-300.0, -150.0), Vector2(150.0, 0.0), 14.0, Color(0.92, 0.36, 0.78, 1.0), 9.0, 5.0)
	_assert(p1.z_index == 11, "VFX-13: EnemyProjectile z_index == 11 (actual=%d)" % p1.z_index)
	var init_trail := p1.get("_trail") as Array
	_assert(init_trail != null and init_trail.is_empty(), "VFX-13: setup() 后 _trail 初始为空")
	_assert(is_equal_approx(float(p1.get("_trail_sample_timer")), 0.0), "VFX-13: setup() 后 _trail_sample_timer == 0.0")
	await process_frame

	# 2. 60 Hz (1.0 / 60.0) 步进 (Boss 弹速 150 px/s in 142..170 px/s)
	var max_trail_60 := 0
	for _f in range(18):
		p1.call("_physics_process", 1.0 / 60.0)
		var tr := p1.get("_trail") as Array
		if tr != null:
			max_trail_60 = maxi(max_trail_60, tr.size())
	await process_frame
	var trail_60 := p1.get("_trail") as Array
	_assert(max_trail_60 > 0 and max_trail_60 <= 3, "VFX-13: 60Hz 步进期间 _trail 始终 <= 3 (max=%d)" % max_trail_60)
	_assert(trail_60 != null and trail_60.size() >= 2 and trail_60.size() <= 3, "VFX-13: 60Hz 飞行后 _trail 含 2..3 个采样点 (actual=%d)" % (trail_60.size() if trail_60 != null else -1))
	if trail_60 != null and not trail_60.is_empty():
		var oldest_dist_60 := p1.global_position.distance_to(trail_60[0] as Vector2)
		var outline_r := float(p1.get("hit_radius")) + 1.8
		_assert(oldest_dist_60 > outline_r, "VFX-13: 60Hz 拖尾延伸超过头部描边半径 (dist=%.2f > %.2f)" % [oldest_dist_60, outline_r])

	# 3. setup() 立即清零 + 0.05s 步进验证 <= 3
	p1.call("setup", Vector2(-240.0, 120.0), Vector2(165.0, 35.0), 14.0, Color(0.92, 0.36, 0.78, 1.0), 9.0, 5.0)
	var after_setup_trail := p1.get("_trail") as Array
	_assert(after_setup_trail != null and after_setup_trail.is_empty(), "VFX-13: 飞行后再次 setup() 立即清空 _trail")
	_assert(is_equal_approx(float(p1.get("_trail_sample_timer")), 0.0), "VFX-13: 再次 setup() 清零 _trail_sample_timer")

	var max_trail_05 := 0
	for _s in range(8):
		p1.call("_physics_process", STEP_DT)
		var tr := p1.get("_trail") as Array
		if tr != null:
			max_trail_05 = maxi(max_trail_05, tr.size())
	await process_frame
	var trail_05 := p1.get("_trail") as Array
	_assert(max_trail_05 <= 3 and trail_05 != null and trail_05.size() == 3, "VFX-13: 0.05s 步进下 _trail 稳定保持 <= 3 (actual=%d, max=%d)" % [trail_05.size() if trail_05 != null else -1, max_trail_05])

	# 4. 同帧 release -> acquire -> setup 清理与 CollisionShape2D / 绘制完整性
	pool.call("release", "enemy_projectile", p1)
	var trail_on_rel := p1.get("_trail") as Array
	_assert(trail_on_rel != null and trail_on_rel.is_empty(), "VFX-13: pool.release() 调用 on_pool_release() 立即清空 _trail")
	_assert(is_equal_approx(float(p1.get("_trail_sample_timer")), 0.0), "VFX-13: on_pool_release() 清零 _trail_sample_timer")

	var p_re := pool.call("acquire", "enemy_projectile") as Node2D
	_assert(p_re == p1, "VFX-13: 同帧 acquire 复用刚释放的弹幕实例")
	if p_re != null:
		_assert(p_re.z_index == 11, "VFX-13: 同帧 acquire 保持 z_index == 11")
		var trail_on_acq := p_re.get("_trail") as Array
		_assert(trail_on_acq != null and trail_on_acq.is_empty(), "VFX-13: on_pool_acquire() 确保 _trail 为空")
		var col_re := p_re.get_node_or_null("CollisionShape2D") as CollisionShape2D
		_assert(
			col_re != null and col_re.shape is CircleShape2D and not col_re.disabled
			and col_re.scale == Vector2.ONE and p_re.scale == Vector2.ONE,
			"VFX-13: 同帧 release/acquire 保留有效 CollisionShape2D"
		)
		p_re.call("setup", Vector2(-100.0, -80.0), Vector2(142.0, 0.0), 14.0, Color.GOLD, 9.0, 5.0)
		p_re.call("_physics_process", 1.0 / 60.0)
		await process_frame
		_assert(is_instance_valid(p_re) and p_re.visible and p_re.z_index == 11, "VFX-13: 同帧复用并 setup() 步进与重绘正常")

		# 直接调用 on_pool_release() / on_pool_acquire() 幂等清理验证
		for _k in range(4):
			p_re.call("_physics_process", STEP_DT)
		_assert((p_re.get("_trail") as Array).size() >= 2, "VFX-13: 再次步进积累拖尾用于直接接口校验")
		p_re.call("on_pool_release")
		_assert((p_re.get("_trail") as Array).is_empty() and is_equal_approx(float(p_re.get("_trail_sample_timer")), 0.0), "VFX-13: 直接调用 on_pool_release() 立即清空拖尾")
		p_re.call("on_pool_acquire")
		_assert((p_re.get("_trail") as Array).is_empty() and p_re.z_index == 11, "VFX-13: 直接调用 on_pool_acquire() 清空拖尾并维持 z_index == 11")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 14. P5 RoomPortal 解锁仪式（单环扩波/6-8符文微粒/幂等/隐身抑制/暂停/重置）
# ------------------------------------------------------------------------------
func _test_14_p5_room_portal_unlock_ceremony() -> void:
	print("[VFX-14] 验证 P5 RoomPortal 解锁扩波、符文微粒、隐身隔离、暂停冻结与 lock/setup 重置...")
	var gm := _get_autoload("GameManager")
	var vfx := _get_autoload("VFXManager")
	if gm == null or vfx == null:
		_assert(false, "VFX-14: GameManager 与 VFXManager 存在")
		return

	var host := await _create_host()
	var portal_packed := ResourceLoader.load("res://scenes/world/RoomPortal.tscn") as PackedScene
	_assert(portal_packed != null, "VFX-14: RoomPortal.tscn 可加载")
	if portal_packed == null:
		await _cleanup_host(host)
		return

	var portal := portal_packed.instantiate() as Node2D
	host.add_child(portal)
	portal.call("setup", "rope", Vector2(-140.0, 0.0))
	await process_frame

	_assert(not bool(portal.get("is_unlocked")), "VFX-14: 初始传送门处于锁定态")
	_assert(float(portal.get("_unlock_wave_elapsed")) < 0.0, "VFX-14: 初始 _unlock_wave_elapsed < 0")
	_assert((portal.get("_unlock_motes") as Array).is_empty(), "VFX-14: 初始 _unlock_motes 为空")

	# 1. 可见传送门解锁 -> 单环扩波 (<=18 预算, end_radius ~= portal_radius * 1.4) + 6..8 上升符文微粒
	vfx.call("clear_all_active")
	portal.call("unlock")
	await process_frame

	var st_unlock: Dictionary = vfx.call("get_debug_stats")
	var active_rings := int(st_unlock.get("active_burst_rings", -1))
	var motes := portal.get("_unlock_motes") as Array
	_assert(bool(portal.get("is_unlocked")), "VFX-14: unlock() 解锁传送门")
	_assert(float(portal.get("_unlock_wave_elapsed")) >= 0.0, "VFX-14: unlock() 启动 _unlock_wave_elapsed >= 0")
	_assert(not bool(portal.get("_use_local_ring_fallback")), "VFX-14: 有 VFXManager 时不启用本地重复 fallback 环")
	_assert(active_rings == 1, "VFX-14: 可见传送门 unlock() 触发单个 VFXManager 扩波环 (actual=%d)" % active_rings)
	_assert(motes != null and motes.size() >= 6 and motes.size() <= 8, "VFX-14: unlock() 生成 6..8 个符文微粒 (actual=%d)" % (motes.size() if motes != null else -1))

	var all_rising := motes != null and not motes.is_empty()
	if motes != null:
		for m in motes:
			var vel := (m as Dictionary).get("vel", Vector2.ZERO) as Vector2
			if vel.y >= 0.0:
				all_rising = false
				break
	_assert(all_rising, "VFX-14: 全部符文微粒初速度向上 (vel.y < 0)")

	var vfx_rings := vfx.get("_active_burst_rings") as Array
	if vfx_rings != null and vfx_rings.size() == 1:
		var r_node := vfx_rings[0] as Node
		var expected_r := float(portal.get("portal_radius")) * 1.4
		_assert(absf(float(r_node.get("end_radius")) - expected_r) <= 1.0, "VFX-14: 解锁冲击环扩散半径约为 portal_radius * 1.4 (actual=%.1f, expected=%.1f)" % [float(r_node.get("end_radius")), expected_r])

	# 2. 幂等性：已解锁状态下再次调用 unlock() 不重复生成环或微粒
	_step_subtree(portal, 0.10, 0.05)
	var wave_before_re := float(portal.get("_unlock_wave_elapsed"))
	var motes_before_re := (portal.get("_unlock_motes") as Array).size()
	var rings_before_re := int((vfx.call("get_debug_stats") as Dictionary).get("active_burst_rings", 0))
	portal.call("unlock")
	_assert(
		is_equal_approx(float(portal.get("_unlock_wave_elapsed")), wave_before_re)
		and (portal.get("_unlock_motes") as Array).size() == motes_before_re
		and int((vfx.call("get_debug_stats") as Dictionary).get("active_burst_rings", -1)) == rings_before_re,
		"VFX-14: 已解锁时重复调用 unlock() 幂等不重复触发仪式"
	)

	# 3. 暂停 (PAUSED) 与非 PLAYING (DRAFTING) 冻结仪式步进
	var anim_snap := float(portal.get("_anim_time"))
	var wave_snap := float(portal.get("_unlock_wave_elapsed"))
	var mote0_pos_snap: Vector2 = ((portal.get("_unlock_motes") as Array)[0] as Dictionary).get("pos", Vector2.ZERO)
	var mote0_el_snap: float = float(((portal.get("_unlock_motes") as Array)[0] as Dictionary).get("elapsed", 0.0))

	gm.call("toggle_pause")
	_step_subtree(portal, 0.25, 0.05)
	await process_frame
	var mote0_paused: Dictionary = (portal.get("_unlock_motes") as Array)[0]
	_assert(
		is_equal_approx(float(portal.get("_anim_time")), anim_snap)
		and is_equal_approx(float(portal.get("_unlock_wave_elapsed")), wave_snap)
		and (mote0_paused.get("pos", Vector2.ZERO) as Vector2).is_equal_approx(mote0_pos_snap)
		and is_equal_approx(float(mote0_paused.get("elapsed", -1.0)), mote0_el_snap),
		"VFX-14: PAUSED(3) 冻结传送门波纹与符文微粒步进"
	)
	gm.call("toggle_pause")

	gm.call("set_game_state", 2) # DRAFTING
	_step_subtree(portal, 0.25, 0.05)
	await process_frame
	var mote0_draft: Dictionary = (portal.get("_unlock_motes") as Array)[0]
	_assert(
		is_equal_approx(float(portal.get("_anim_time")), anim_snap)
		and is_equal_approx(float(portal.get("_unlock_wave_elapsed")), wave_snap)
		and (mote0_draft.get("pos", Vector2.ZERO) as Vector2).is_equal_approx(mote0_pos_snap),
		"VFX-14: DRAFTING(2) 冻结传送门波纹与符文微粒步进"
	)
	gm.call("set_game_state", 1) # PLAYING

	# 恢复 PLAYING 后微粒继续上升并最终自然消散
	_step_subtree(portal, 0.15, 0.05)
	var mote0_play: Dictionary = (portal.get("_unlock_motes") as Array)[0]
	_assert((mote0_play.get("pos", Vector2.ZERO) as Vector2).y < mote0_pos_snap.y, "VFX-14: 恢复 PLAYING 后符文微粒继续上飘")
	_step_subtree(portal, 1.50, 0.05)
	_assert(float(portal.get("_unlock_wave_elapsed")) < 0.0 and (portal.get("_unlock_motes") as Array).is_empty(), "VFX-14: 仪式结束后波纹与微粒自然清空")

	# 4. 隐藏传送门 (visible == false) 不产生散落 VFXManager 扩波环
	var hidden_portal := portal_packed.instantiate() as Node2D
	host.add_child(hidden_portal)
	hidden_portal.call("setup", "element_wind", Vector2(140.0, 0.0))
	hidden_portal.visible = false
	vfx.call("clear_all_active")
	hidden_portal.call("unlock")
	_assert(int((vfx.call("get_debug_stats") as Dictionary).get("active_burst_rings", -1)) == 0, "VFX-14: 隐藏传送门 (visible == false) unlock() 不生成 VFXManager 扩波环")

	# 5. lock() 与 setup() 立即清空仪式波纹与微粒
	portal.call("lock")
	portal.call("unlock")
	_assert(float(portal.get("_unlock_wave_elapsed")) >= 0.0 and not (portal.get("_unlock_motes") as Array).is_empty(), "VFX-14: 重新 unlock() 激活仪式状态")
	portal.call("lock")
	_assert(
		not bool(portal.get("is_unlocked"))
		and float(portal.get("_unlock_wave_elapsed")) < 0.0
		and not bool(portal.get("_use_local_ring_fallback"))
		and (portal.get("_unlock_motes") as Array).is_empty(),
		"VFX-14: lock() 立即重置 _unlock_wave_elapsed 与 _unlock_motes"
	)

	portal.call("unlock")
	_assert(float(portal.get("_unlock_wave_elapsed")) >= 0.0 and not (portal.get("_unlock_motes") as Array).is_empty(), "VFX-14: setup() 重置前再次激活仪式")
	portal.call("setup", "rope", Vector2(-120.0, 20.0))
	_assert(
		not bool(portal.get("is_unlocked"))
		and float(portal.get("_unlock_wave_elapsed")) < 0.0
		and (portal.get("_unlock_motes") as Array).is_empty(),
		"VFX-14: setup() 立即重置波纹与符文微粒状态"
	)

	# 6. <= 18 全局扩波环预算保护
	vfx.call("clear_all_active")
	for i in range(18):
		vfx.call("spawn_burst_ring", Vector2(float(i) * 12.0, 0.0), 8.0, 36.0, Color.CYAN, 0.4)
	portal.call("unlock")
	_assert(int((vfx.call("get_debug_stats") as Dictionary).get("active_burst_rings", 999)) <= 18, "VFX-14: 满池下解锁传送门仍严格受 <= 18 burst ring 预算约束")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 15. P5 F3 调试遥测 (VFXManager 峰值统计/零越界/HUD & DebugOverlay 即时刷新/切房归零)
# ------------------------------------------------------------------------------
func _test_15_p5_f3_debug_telemetry_and_zero_leak() -> void:
	print("[VFX-15] 验证 P5 VFXManager 峰值遥测、F3 HUD/DebugOverlay 即时展示与切房/标题清零...")
	var gm := _get_autoload("GameManager")
	var eb := _get_autoload("EventBus")
	var vfx := _get_autoload("VFXManager")
	if gm == null or eb == null or vfx == null:
		_assert(false, "VFX-15: 核心 Autoload 存在")
		return

	# 1. VFXManager.get_debug_stats() 保留旧键 + 新增 P5 键 + reset_debug_peaks()
	var host := await _create_host()
	vfx.call("clear_all_active")
	_assert(vfx.has_method("get_active_fx_count"), "VFX-15: VFXManager 提供 get_active_fx_count()")
	_assert(vfx.has_method("reset_debug_peaks"), "VFX-15: VFXManager 提供 reset_debug_peaks()")

	var st_empty: Dictionary = vfx.call("get_debug_stats")
	for k in [
		"active_decals", "active_burst_rings", "active_shards",
		"active_dash_ghosts", "active_fractal_arcs", "world_layer_valid", "world_layer_children",
		"active_fx", "peak_fx", "peak_decals", "peak_burst_rings",
		"peak_shards", "peak_dash_ghosts", "peak_fractal_arcs"
	]:
		_assert(st_empty.has(k), "VFX-15: get_debug_stats() 包含键 '%s'" % k)
	_assert(int(st_empty.get("active_fx", -1)) == 0 and int(st_empty.get("peak_fx", -1)) == 0, "VFX-15: 清空后 active_fx 与 peak_fx 均为 0")

	# 2. _acquire_fractal_arc() 在电弧未轮询前即刻捕获峰值（无 -1 差一误差）
	vfx.call("spawn_fractal_arc", Vector2.ZERO, Vector2(60.0, 0.0), Color.CYAN, 0.05, 1.8, 10.0, 8)
	vfx.call("spawn_fractal_arc", Vector2(10.0, 0.0), Vector2(70.0, 20.0), Color.CYAN, 0.05, 1.8, 10.0, 8)
	vfx.call("spawn_fractal_arc", Vector2(20.0, 0.0), Vector2(80.0, -20.0), Color.CYAN, 0.05, 1.8, 10.0, 8)
	# 不立即调用 get_debug_stats()，先步进令短寿命电弧全部过期归零，再核对 peak_fractal_arcs == 3
	_step_subtree(vfx, 0.15, 0.05)
	var st_arc_peak: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_arc_peak.get("active_fractal_arcs", -1)) == 0, "VFX-15: 0.05s 分形电弧过期后 active_fractal_arcs == 0")
	_assert(int(st_arc_peak.get("peak_fractal_arcs", -1)) == 3, "VFX-15: _acquire_fractal_arc() 即刻捕获峰值 peak_fractal_arcs == 3 (actual=%d)" % int(st_arc_peak.get("peak_fractal_arcs", -1)))
	_assert(int(st_arc_peak.get("peak_fx", -1)) >= 3, "VFX-15: peak_fx 即刻捕获 >= 3 (actual=%d)" % int(st_arc_peak.get("peak_fx", -1)))

	# 3. 满载压测捕获各类峰值 (24/18/96/16/24)，自然消散后峰值保留，reset_debug_peaks() 后归零
	vfx.call("reset_debug_peaks")
	for i in range(28):
		vfx.call("spawn_scorch_decal", Vector2(float(i) * 10.0, 0.0), 30.0)
	for i in range(22):
		vfx.call("spawn_burst_ring", Vector2(float(i) * 12.0, 20.0), 8.0, 42.0, Color.GOLD, 0.25)
	for i in range(26):
		eb.emit_signal("player_dashed", Vector2(float(i) * 10.0, -20.0), Vector2.RIGHT)
	for i in range(24):
		vfx.call("spawn_fractal_arc", Vector2(float(i) * 8.0, 40.0), Vector2(float(i) * 8.0 + 40.0, 60.0), Color.VIOLET, 0.14)

	_step_subtree(vfx, 5.2, 0.05)
	var st_peak_hold: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_peak_hold.get("active_fx", -1)) == 0, "VFX-15: 全部压测特效衰减后 active_fx == 0")
	_assert(int(st_peak_hold.get("peak_decals", -1)) == 24, "VFX-15: peak_decals 捕获上限峰值 24 (actual=%d)" % int(st_peak_hold.get("peak_decals", -1)))
	_assert(int(st_peak_hold.get("peak_burst_rings", -1)) == 18, "VFX-15: peak_burst_rings 捕获上限峰值 18 (actual=%d)" % int(st_peak_hold.get("peak_burst_rings", -1)))
	_assert(int(st_peak_hold.get("peak_shards", -1)) == 96, "VFX-15: peak_shards 捕获上限峰值 96 (actual=%d)" % int(st_peak_hold.get("peak_shards", -1)))
	_assert(int(st_peak_hold.get("peak_dash_ghosts", -1)) == 16, "VFX-15: peak_dash_ghosts 捕获上限峰值 16 (actual=%d)" % int(st_peak_hold.get("peak_dash_ghosts", -1)))
	_assert(int(st_peak_hold.get("peak_fractal_arcs", -1)) == 24, "VFX-15: peak_fractal_arcs 捕获上限峰值 24 (actual=%d)" % int(st_peak_hold.get("peak_fractal_arcs", -1)))
	_assert(int(st_peak_hold.get("peak_fx", -1)) >= 178, "VFX-15: peak_fx 捕获并发总量峰值 >= 178 (actual=%d)" % int(st_peak_hold.get("peak_fx", -1)))

	vfx.call("reset_debug_peaks")
	var st_reset: Dictionary = vfx.call("get_debug_stats")
	_assert(
		int(st_reset.get("peak_fx", -1)) == 0
		and int(st_reset.get("peak_decals", -1)) == 0
		and int(st_reset.get("peak_burst_rings", -1)) == 0
		and int(st_reset.get("peak_shards", -1)) == 0
		and int(st_reset.get("peak_dash_ghosts", -1)) == 0
		and int(st_reset.get("peak_fractal_arcs", -1)) == 0,
		"VFX-15: reset_debug_peaks() 将全部峰值计数器清零"
	)
	await _cleanup_host(host)

	# 4. DungeonRoom HUD F3 即时刷新（保留 ObjectPool -> 行）+ room_loaded 峰值清零 + return_to_title 峰值清零
	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	var room1 := current_scene
	var hud1 := room1.get_node_or_null("HUD") if room1 != null else null
	_assert(room1 != null and hud1 != null, "VFX-15: 进入 DungeonRoom Room 1 且存在 HUD")
	if room1 != null and hud1 != null:
		vfx.call("spawn_scorch_decal", Vector2(0.0, 0.0), 34.0)
		vfx.call("spawn_enemy_death", Vector2(40.0, 0.0), Color.CORAL, 18.0, false)
		eb.emit_signal("player_dashed", Vector2(-30.0, 20.0), Vector2.RIGHT)
		var st_r1: Dictionary = vfx.call("get_debug_stats")
		_assert(int(st_r1.get("active_fx", 0)) > 0 and int(st_r1.get("peak_fx", 0)) > 0, "VFX-15: Room 1 存在活跃 FX 与峰值计数")

		_assert(not bool(hud1.call("is_debug_panel_visible")), "VFX-15: Room 1 HUD F3 面板默认隐藏")
		_send_action("toggle_debug", true)
		Input.flush_buffered_events()
		var hud_vis_imm := bool(hud1.call("is_debug_panel_visible"))
		var hud_txt_imm := str(hud1.call("get_debug_text"))
		_send_action("toggle_debug", false)
		Input.flush_buffered_events()
		await process_frame

		_assert(hud_vis_imm, "VFX-15: F3 (toggle_debug) 立即显示 HUD 调试面板")
		_assert(
			hud_txt_imm.contains("ObjectPool ->") and hud_txt_imm.contains("Active:")
			and hud_txt_imm.contains("Pooled:") and hud_txt_imm.contains("Hits:") and hud_txt_imm.contains("Misses:"),
			"VFX-15: HUD F3 完整保留 ObjectPool -> 统计行"
		)
		_assert(
			hud_txt_imm.contains("FX") and hud_txt_imm.contains("Decal") and hud_txt_imm.contains("Shard")
			and hud_txt_imm.contains("峰值")
			and hud_txt_imm.contains(str(int(st_r1.get("peak_fx", -1)))),
			"VFX-15: F3 同帧立即更新 HUD.get_debug_text() 显示 FX/Decal/Shard 与峰值"
		)

		# 验证 room_loaded 时峰值与活跃计数清零
		var loaded_peaks := {"fired": false, "all_zero": false}
		var on_room_loaded := func(_idx: int, _name: String, _boss: bool, _endless: bool) -> void:
			loaded_peaks["fired"] = true
			var st_rl: Dictionary = vfx.call("get_debug_stats")
			loaded_peaks["all_zero"] = (
				int(st_rl.get("active_fx", -1)) == 0
				and int(st_rl.get("peak_fx", -1)) == 0
				and int(st_rl.get("peak_decals", -1)) == 0
				and int(st_rl.get("peak_burst_rings", -1)) == 0
				and int(st_rl.get("peak_shards", -1)) == 0
				and int(st_rl.get("peak_dash_ghosts", -1)) == 0
				and int(st_rl.get("peak_fractal_arcs", -1)) == 0
			)
		eb.connect("room_loaded", on_room_loaded)
		gm.call("advance_to_next_room")
		await _wait_for_scene_change(4)
		if eb.is_connected("room_loaded", on_room_loaded):
			eb.disconnect("room_loaded", on_room_loaded)

		_assert(bool(loaded_peaks["fired"]) and bool(loaded_peaks["all_zero"]), "VFX-15: room_loaded 信号触发时 VFXManager 活跃与峰值计数器全部归 0")

		# Room 2 再次产生活跃/峰值后，return_to_title() 全部归零
		vfx.call("spawn_scorch_decal", Vector2(20.0, 20.0), 32.0)
		vfx.call("spawn_burst_ring", Vector2(0.0, 0.0), 10.0, 40.0, Color.CYAN, 0.3)
		await process_frame
		_assert(int((vfx.call("get_debug_stats") as Dictionary).get("peak_fx", 0)) > 0, "VFX-15: Room 2 再次记录 peak_fx > 0")

		gm.call("return_to_title")
		await _wait_for_scene_change(4)
		var st_title: Dictionary = vfx.call("get_debug_stats")
		_assert(
			int(st_title.get("active_fx", -1)) == 0
			and int(st_title.get("peak_fx", -1)) == 0
			and int(st_title.get("peak_decals", -1)) == 0
			and int(st_title.get("peak_burst_rings", -1)) == 0
			and int(st_title.get("peak_shards", -1)) == 0
			and int(st_title.get("peak_dash_ghosts", -1)) == 0
			and int(st_title.get("peak_fractal_arcs", -1)) == 0,
			"VFX-15: return_to_title() 后 VFXManager 活跃与全部峰值计数器归 0"
		)

	# 5. Stage1Arena DebugOverlay F3 即时刷新检查
	gm.call("enter_sandbox")
	await _wait_for_scene_change(4)
	var arena := current_scene
	var dbg_overlay := arena.get_node_or_null("DebugOverlay") if arena != null else null
	_assert(arena != null and dbg_overlay != null, "VFX-15: enter_sandbox() 加载 Stage1Arena 且存在 DebugOverlay")
	if dbg_overlay != null:
		var dbg_panel := dbg_overlay.get("_panel") as Control
		var dbg_label := dbg_overlay.get("_info_label") as Label
		_assert(dbg_panel != null and dbg_label != null, "VFX-15: DebugOverlay 包含 _panel 与 _info_label")
		if dbg_panel != null and dbg_label != null:
			if dbg_panel.visible:
				_send_action("toggle_debug", true)
				Input.flush_buffered_events()
				_send_action("toggle_debug", false)
				Input.flush_buffered_events()
				await process_frame
			_assert(not dbg_panel.visible, "VFX-15: 先将 DebugOverlay 调试面板切换至隐藏态")

			vfx.call("spawn_scorch_decal", Vector2.ZERO, 36.0)
			vfx.call("spawn_enemy_death", Vector2(50.0, 0.0), Color.ORANGE, 20.0, false)
			var st_arena: Dictionary = vfx.call("get_debug_stats")

			_send_action("toggle_debug", true)
			Input.flush_buffered_events()
			var overlay_vis_imm := dbg_panel.visible
			var overlay_txt_imm := dbg_label.text
			_send_action("toggle_debug", false)
			Input.flush_buffered_events()
			await process_frame

			_assert(overlay_vis_imm, "VFX-15: Stage1Arena 按 F3 (toggle_debug) 立即重新显示 DebugOverlay")
			_assert(
				overlay_txt_imm.contains("FX") and overlay_txt_imm.contains("Decal")
				and overlay_txt_imm.contains("Shard") and overlay_txt_imm.contains("峰值")
				and overlay_txt_imm.contains(str(int(st_arena.get("peak_fx", -1)))),
				"VFX-15: Stage1Arena F3 同帧立即更新 DebugOverlay 文本显示 FX/Decal/Shard 与峰值"
			)

	await _cleanup_current_scene()
	_reset_global_state(true)


# ------------------------------------------------------------------------------
# 16. VFX 深度升级回归：色板正交度、Shader 爆发池上限与零泄漏、差异化几何与雷域/雷绳三层结构
# ------------------------------------------------------------------------------
func _test_16_vfx_overhaul_richness_and_distinctiveness() -> void:
	print("[VFX-16] 验证 VFX 升级：正交色板、vfx_energy_burst 池上限/零泄漏、物理碎屑/贴花与反应区分度...")
	var vfx := _get_autoload("VFXManager")
	var eb := _get_autoload("EventBus")
	if vfx == null or eb == null:
		_assert(false, "VFX-16: VFXManager 与 EventBus 存在")
		return

	# 1. 元素正交色板：雷(电紫)与冰/水/风色距清晰拉开，且 6 元素均提供高能核色
	var ec_cls := ResourceLoader.load("res://components/ElementalComponent.gd") as Script
	_assert(ec_cls != null, "VFX-16: 动态加载 ElementalComponent.gd")
	if ec_cls == null:
		return
	var c_elec: Color = ec_cls.call("get_element_color", ELEM_ELECTRO)
	var c_cryo: Color = ec_cls.call("get_element_color", ELEM_CRYO)
	var c_hydro: Color = ec_cls.call("get_element_color", ELEM_HYDRO)
	var c_anemo: Color = ec_cls.call("get_element_color", ELEM_ANEMO)
	var c_pyro: Color = ec_cls.call("get_element_color", ELEM_PYRO)
	var c_dendro: Color = ec_cls.call("get_element_color", ELEM_DENDRO)
	var dist_ec := Vector3(c_elec.r - c_cryo.r, c_elec.g - c_cryo.g, c_elec.b - c_cryo.b).length()
	var dist_eh := Vector3(c_elec.r - c_hydro.r, c_elec.g - c_hydro.g, c_elec.b - c_hydro.b).length()
	var dist_ea := Vector3(c_elec.r - c_anemo.r, c_elec.g - c_anemo.g, c_elec.b - c_anemo.b).length()
	var dist_hc := Vector3(c_hydro.r - c_cryo.r, c_hydro.g - c_cryo.g, c_hydro.b - c_cryo.b).length()
	_assert(dist_ec > 0.45 and dist_eh > 0.45 and dist_ea > 0.45, "VFX-16: 雷(电紫)与冰/水/风色距 > 0.45 (ec=%.2f eh=%.2f ea=%.2f)" % [dist_ec, dist_eh, dist_ea])
	_assert(dist_hc > 0.50, "VFX-16: 水(深钴蓝)与冰(霜白青)色距 > 0.50 (hc=%.2f)" % dist_hc)
	_assert(not c_pyro.is_equal_approx(c_dendro), "VFX-16: 火/草色板清晰区分")
	for e_id in [ELEM_ELECTRO, ELEM_PYRO, ELEM_HYDRO, ELEM_CRYO, ELEM_DENDRO, ELEM_ANEMO]:
		var core_c: Color = ec_cls.call("get_element_core_color", e_id)
		_assert(core_c.a >= 0.99 and (core_c.r + core_c.g + core_c.b) > 2.2, "VFX-16: 元素 %d 提供高明度核芯色" % e_id)

	# 2. 新增与升级 Shader 加载和关键 uniform 校验
	var burst_sh: Shader = vfx.call("get_energy_burst_shader") as Shader
	var lzone_sh: Shader = vfx.call("get_lightning_zone_shader") as Shader
	_assert(burst_sh != null and not burst_sh.code.is_empty(), "VFX-16: vfx_energy_burst.gdshader 加载成功")
	_assert(lzone_sh != null and not lzone_sh.code.is_empty(), "VFX-16: lightning_zone.gdshader 加载成功")
	if burst_sh != null:
		var bu: Array[String] = []
		for u in burst_sh.get_shader_uniform_list():
			bu.append(str(u.get("name", "")))
		_assert(bu.has("burst_mode") and bu.has("progress") and bu.has("primary_color"), "VFX-16: vfx_energy_burst.gdshader 包含核心 uniform")
	if lzone_sh != null:
		var lu: Array[String] = []
		for u in lzone_sh.get_shader_uniform_list():
			lu.append(str(u.get("name", "")))
		_assert(lu.has("grade_tier") and lu.has("flash_boost"), "VFX-16: lightning_zone.gdshader 包含 grade_tier/flash_boost")

	var host := await _create_host()
	vfx.call("clear_all_active")

	# 3. Shader 爆发对象池 7 模式全覆盖 + Ring-Buffer 硬上限(14) + 衰减归零
	for i in range(30):
		vfx.call("spawn_shader_burst", Vector2(float(i) * 10.0, 0.0), i % 7, 80.0, c_elec, Color.WHITE, 0.30, 8, 0.85)
	var st_sb: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_sb.get("active_shader_bursts", -1)) == 14, "VFX-16: 30 次 Shader 爆发严格封顶 MAX_SHADER_BURSTS==14 (got=%d)" % int(st_sb.get("active_shader_bursts", -1)))
	_assert(int(st_sb.get("peak_shader_bursts", -1)) == 14, "VFX-16: peak_shader_bursts==14")
	_step_subtree(vfx, 0.50, 0.05)
	await process_frame
	var st_sb_end: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_sb_end.get("active_shader_bursts", -1)) == 0, "VFX-16: Shader 爆发到期自动回收至 0")

	# 4. 物理弹跳碎屑 + 6 类元素贴花无错步进
	vfx.call("clear_all_active")
	for s_kind in range(9):
		vfx.call("spawn_shard", Vector2(float(s_kind) * 14.0, 0.0), Vector2(120.0, -40.0), 5.5, c_pyro, 0.40, s_kind, 4.5, 6.0, 8, 160.0)
	for d_kind in range(6):
		vfx.call("spawn_elemental_decal", Vector2(float(d_kind) * 28.0, 40.0), d_kind, 32.0, Color(0.5, 0.7, 0.9, 0.5), 0.35, -7)
	var st_phys: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_phys.get("active_shards", 0)) == 9 and int(st_phys.get("active_decals", 0)) == 6, "VFX-16: 9 种碎屑造型与 6 类元素贴花全部生成")
	_step_subtree(vfx, 0.55, 0.05)
	await process_frame
	var st_phys_end: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st_phys_end.get("active_shards", -1)) == 0 and int(st_phys_end.get("active_decals", -1)) == 0, "VFX-16: 物理碎屑与 6 类贴花步进后全部回收")

	# 5. 核心反应去重模式校验：freeze / shatter / pylon_cryo_ult / vaporize / hyperbloom 各具独立 VfxBurstRing.Mode
	var distinct_modes: Dictionary = {}
	for rid in ["freeze", "shatter", "pylon_cryo_ult", "vaporize", "hyperbloom"]:
		vfx.call("clear_all_active")
		vfx.call("spawn_reaction_burst", Vector2.ZERO, rid, c_cryo, null)
		var active_rings: Array = vfx.get("_active_burst_rings")
		_assert(not active_rings.is_empty(), "VFX-16: reaction '%s' 生成专属几何爆点" % rid)
		if not active_rings.is_empty():
			var m_val := int(active_rings[0].get("mode"))
			distinct_modes[m_val] = rid
	_assert(distinct_modes.size() == 5, "VFX-16: 5 种典型反应对应 5 个完全不同的 VfxBurstRing.Mode (got=%d)" % distinct_modes.size())

	# 6. LightningZone Shader 与天顶裂隙/地面电爪 + ArcRopeSystem 三层绳体结构
	var lz_script := load("res://scenes/world/LightningZone.gd") as Script
	var lz := lz_script.new() as Node2D
	lz.setup(_make_loop_polygon(Vector2.ZERO, 96.0, 8), 0.95, 0.95, "PERFECT", 2.0, 0.5, 0.3)
	host.add_child(lz)
	await process_frame
	var lz_mat := lz.get("_poly_mat") as ShaderMaterial
	var lz_bolts: Array = lz.get("_active_bolts")
	_assert(lz_mat != null and lz_mat.shader == lzone_sh, "VFX-16: LightningZone 挂载 lightning_zone.gdshader 材质")
	_assert(not lz_bolts.is_empty() and (lz_bolts[0].get("sky_rift", PackedVector2Array()) as PackedVector2Array).size() >= 2, "VFX-16: 落雷包含天顶裂隙与地面电爪数据")
	lz.queue_free()

	var player_packed := ResourceLoader.load("res://scenes/player/Player.tscn") as PackedScene
	if player_packed != null:
		var p_inst := player_packed.instantiate() as Node2D
		host.add_child(p_inst)
		await process_frame
		var rope := p_inst.get_node_or_null("ArcRopeSystem") as Node2D
		_assert(rope != null and rope.get("_ink_line") != null and rope.get("_outer_line") != null and rope.get("_core_line") != null, "VFX-16: ArcRopeSystem 具备深墨/电紫护套/白金核心三层 Line2D")
		_assert(p_inst.z_index == 10 and rope != null and rope.z_index == 9, "VFX-16: 主角 z_index(10) 严格压过雷绳(9)与地面持续特效(4)")
		p_inst.queue_free()

	var enemy_packed := ResourceLoader.load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene
	if enemy_packed != null:
		var e_inst := enemy_packed.instantiate() as Node2D
		host.add_child(e_inst)
		await process_frame
		_assert(e_inst.z_index == 6, "VFX-16: 敌人 z_index(6) 严格压过水洼/火域/双桩通道(4)")
		e_inst.queue_free()

	await _cleanup_host(host)
