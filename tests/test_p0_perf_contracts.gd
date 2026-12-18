extends SceneTree
## P0 性能优化黑盒回归与契约自动化验收测试套件 (R1 / R2 / R4 / R5)
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "d:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/test_p0_perf_contracts.gd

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

const SWARMER_SCENE_PATH: String = "res://scenes/enemies/SwarmerEnemy.tscn"
const TEST_ENEMY_SCENE_PATH: String = "res://scenes/enemies/TestEnemy.tscn"
const BOSS_SCENE_PATH: String = "res://scenes/enemies/BossResonantCore.tscn"
const OBJECT_POOL_SCRIPT_PATH: String = "res://components/ObjectPool.gd"
const DAMAGE_POPUP_SCRIPT_PATH: String = "res://scenes/world/DamagePopup.gd"
const GRASS_SEED_SCENE_PATH: String = "res://scenes/world/GrassSeed.tscn"
const BOUNCING_FIREBALL_SCENE_PATH: String = "res://scenes/world/BouncingFireball.tscn"
const ELEMENTAL_COMP_SCRIPT_PATH: String = "res://components/ElementalComponent.gd"
const ICD_TRACKER_SCRIPT_PATH: String = "res://components/IcdTracker.gd"

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	print("============================================================")
	print("[P0PerfContracts] 开始执行 P0 性能契约与回归验收测试...")
	print("============================================================")

	var orphans_start := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	await _test_r1_enemy_spatial_grid_contracts()
	await _test_r2_damage_popup_pooling_cap_and_coalescing()
	await _test_r2_grass_seed_and_fireball_pooling()
	await _test_r2_audio_and_vfx_throttling()
	await _test_r4_idle_process_and_lazy_icd()

	await _cleanup_current_scene()
	_reset_global_state(true)
	await physics_frame
	await process_frame

	var orphans_end := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_assert(
		orphans_end <= orphans_start,
		"Suite: 全部测试结束后无新增孤儿节点泄漏 (start=%d, end=%d)" % [orphans_start, orphans_end]
	)

	print("============================================================")
	print("[P0PerfContracts] 总结: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  FAILED: ", msg)
		quit(1)
	else:
		print("[P0PerfContracts] ALL TESTS PASSED")
		quit(0)


# ------------------------------------------------------------------------------
# 通用断言与场景隔离辅助工具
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
	var plm := _get_autoload("PylonLinkManager")
	if plm != null and plm.has_method("prune_invalid_bridges"):
		plm.call("prune_invalid_bridges")


func _create_host(host_name: String = "P0TestHost") -> Node2D:
	await _cleanup_current_scene()
	_reset_global_state(true)
	var host := Node2D.new()
	host.name = host_name
	root.add_child(host)
	current_scene = host
	return host


func _cleanup_host(host: Node) -> void:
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


func _cleanup_current_scene() -> void:
	var vfx := _get_autoload("VFXManager")
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")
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


func _find_first_label_child(node: Node) -> Label:
	if node == null or not is_instance_valid(node):
		return null
	for ch in node.get_children():
		if ch is Label:
			return ch as Label
	return null


func _count_polygon2d_children(node: Node) -> int:
	if node == null or not is_instance_valid(node):
		return 0
	var count := 0
	for ch in node.get_children():
		if ch is Polygon2D and not ch.is_queued_for_deletion():
			count += 1
	return count


func _get_active_popups(scene: Node, popup_script: Script) -> Array[Node2D]:
	var out: Array[Node2D] = []
	if scene == null or not is_instance_valid(scene):
		return out
	for ch in scene.get_children():
		if ch is Node2D and ch.get_script() == popup_script:
			var n := ch as Node2D
			if not n.is_queued_for_deletion() and n.visible and n.process_mode != Node.PROCESS_MODE_DISABLED:
				out.append(n)
	return out


func _drain_active_popups(scene: Node, popup_script: Script) -> void:
	for _step in range(25):
		var active := _get_active_popups(scene, popup_script)
		if active.is_empty():
			break
		for p in active:
			if is_instance_valid(p) and p.has_method("_process"):
				p.call("_process", 0.1)


# ------------------------------------------------------------------------------
# 1. R1 EnemySpatialGrid 契约测试
# ------------------------------------------------------------------------------

func _test_r1_enemy_spatial_grid_contracts() -> void:
	print("[R1] 验证 EnemySpatialGrid 空间索引注册、Transform 同步、对象池、TestEnemy 与 Boss 半径扩展...")
	var grid := _get_autoload("EnemySpatialGrid")
	var gm := _get_autoload("GameManager")
	_assert(grid != null, "R1: EnemySpatialGrid Autoload 已注册")
	if grid == null or gm == null:
		return

	var swarmer_packed := load(SWARMER_SCENE_PATH) as PackedScene
	var test_enemy_packed := load(TEST_ENEMY_SCENE_PATH) as PackedScene
	var boss_packed := load(BOSS_SCENE_PATH) as PackedScene
	var pool_script := load(OBJECT_POOL_SCRIPT_PATH) as Script

	# 1.1 set_physics_process(false) + 同帧 global_position 变更（小规模线性路径 + >40 哈希分桶路径）
	var host := await _create_host("R1Host_Transform")
	var grid_base_count := int(grid.call("get_active_count"))
	_assert(grid_base_count == 0, "R1: 测试前 EnemySpatialGrid 为空 (actual=%d)" % grid_base_count)

	# 铺设 42 个远离原点的静止敌人，确保触发网格分桶分支 (>40)
	for i in range(42):
		var filler := swarmer_packed.instantiate() as Node2D
		filler.global_position = Vector2(-2400.0 - float(i % 6) * 64.0, -2400.0 - float(int(i / 6)) * 64.0)
		host.add_child(filler)
		filler.set_physics_process(false)

	var mover := swarmer_packed.instantiate() as Node2D
	var old_pos := Vector2(64.0, 64.0)
	var new_pos := Vector2(1280.0, -768.0)
	mover.global_position = old_pos
	host.add_child(mover)
	mover.set_physics_process(false)

	var pre_old: Array = grid.call("query_radius", old_pos, 48.0)
	_assert(pre_old.has(mover), "R1: set_physics_process(false) 的敌人在 _ready() 后立即注册于旧位置")

	# 验证 Godot 4 NOTIFICATION_TRANSFORM_CHANGED 在禁用 _physics_process 时于 process_frame 自动同步空间网格
	mover.global_position = new_pos
	await process_frame
	var after_old_r: Array = grid.call("query_radius", old_pos, 48.0)
	var after_new_r: Array = grid.call("query_radius", new_pos, 48.0)
	var after_new_near := grid.call("query_nearest", new_pos, 48.0) as Node2D
	var old_aabb := Rect2(old_pos - Vector2(32.0, 32.0), Vector2(64.0, 64.0))
	var new_aabb := Rect2(new_pos - Vector2(32.0, 32.0), Vector2(64.0, 64.0))
	var after_old_aabb: Array = grid.call("query_aabb", old_aabb)
	var after_new_aabb: Array = grid.call("query_aabb", new_aabb)

	_assert(not after_old_r.has(mover), "R1: _physics_process(false) 瞬移经 process_frame 刷新后旧位置 query_radius 不再包含该敌人")
	_assert(after_new_r.has(mover), "R1: _physics_process(false) 瞬移经 process_frame 刷新后新位置 query_radius 命中该敌人")
	_assert(after_new_near == mover, "R1: _physics_process(false) 瞬移经 process_frame 刷新后 query_nearest 返回该敌人")
	_assert(not after_old_aabb.has(mover), "R1: _physics_process(false) 瞬移经 process_frame 刷新后旧位置 query_aabb 不再包含该敌人")
	_assert(after_new_aabb.has(mover), "R1: _physics_process(false) 瞬移经 process_frame 刷新后新位置 query_aabb 命中该敌人")

	# 验证同帧同步调用 update_enemy_position() 立即生效（不等待 process_frame）
	var third_pos := Vector2(-1536.0, 1024.0)
	mover.global_position = third_pos
	grid.call("update_enemy_position", mover)
	var sync_old_r: Array = grid.call("query_radius", new_pos, 48.0)
	var sync_third_r: Array = grid.call("query_radius", third_pos, 48.0)
	_assert(not sync_old_r.has(mover) and sync_third_r.has(mover), "R1: 同帧调用 update_enemy_position() 立即更新空间网格位置")

	await _cleanup_host(host)
	_assert(int(grid.call("get_active_count")) == 0, "R1: 场景清理后 EnemySpatialGrid 归零")

	# 1.2 ObjectPool 预热不入网、acquire 入网、release 与 _on_died 立即退网
	host = await _create_host("R1Host_Pool")
	var pool := pool_script.new() as Node
	pool.name = "ObjectPool"
	host.add_child(pool)
	pool.call("register_pool", "swarmer", SWARMER_SCENE_PATH, 2, host)

	_assert(
		int(grid.call("get_active_count")) == 0
		and (grid.call("query_radius", Vector2.ZERO, 5000.0) as Array).is_empty(),
		"R1: ObjectPool prewarm=2 预热敌人不进入 EnemySpatialGrid"
	)

	var pe1 := pool.call("acquire", "swarmer") as Node2D
	pe1.global_position = Vector2(320.0, 120.0)
	pe1.call("setup", gm.call("load_enemy_data", "swarmer"))
	_assert(
		int(grid.call("get_active_count")) == 1
		and (grid.call("query_radius", Vector2(320.0, 120.0), 48.0) as Array).has(pe1),
		"R1: pool.acquire() 立即将敌人注册进 EnemySpatialGrid"
	)

	pool.call("release", "swarmer", pe1)
	_assert(
		int(grid.call("get_active_count")) == 0
		and not (grid.call("query_radius", Vector2(320.0, 120.0), 48.0) as Array).has(pe1),
		"R1: pool.release() 立即将敌人从 EnemySpatialGrid 注销"
	)

	var pe2 := pool.call("acquire", "swarmer") as Node2D
	pe2.global_position = Vector2(-320.0, 120.0)
	pe2.call("reset_for_pool", gm.call("load_enemy_data", "swarmer"))
	_assert(
		int(grid.call("get_active_count")) == 1
		and (grid.call("query_radius", Vector2(-320.0, 120.0), 48.0) as Array).has(pe2),
		"R1: 二次 acquire 后敌人重新注册进 EnemySpatialGrid"
	)

	var pe2_hc := pe2.get("health_comp") as Node
	if pe2_hc != null:
		pe2_hc.call("apply_electro_damage", 99999.0, 0, true, true)
	else:
		pe2.call("_on_died")
	_assert(
		int(grid.call("get_active_count")) == 0
		and not (grid.call("query_radius", Vector2(-320.0, 120.0), 48.0) as Array).has(pe2),
		"R1: _on_died() 死亡瞬间立即从 EnemySpatialGrid 注销"
	)

	await _cleanup_host(host)

	# 1.3 TestEnemy 生命周期：_ready 注册、同帧移动更新、非木桩死亡立即注销、退树注销
	host = await _create_host("R1Host_TestEnemy")
	var te := test_enemy_packed.instantiate() as Node2D
	te.set("is_dummy", false)
	te.global_position = Vector2(100.0, 50.0)
	host.add_child(te)

	_assert(
		(grid.call("query_radius", Vector2(100.0, 50.0), 32.0) as Array).has(te),
		"R1: TestEnemy _ready() 立即注册至 EnemySpatialGrid"
	)
	te.global_position = Vector2(780.0, -340.0)
	_assert(
		not (grid.call("query_radius", Vector2(100.0, 50.0), 32.0) as Array).has(te)
		and (grid.call("query_radius", Vector2(780.0, -340.0), 32.0) as Array).has(te),
		"R1: TestEnemy 同帧修改 global_position 即时更新空间网格"
	)
	var te_hc := te.get("health_comp") as Node
	te_hc.call("apply_electro_damage", 99999.0, 0, true, true)
	_assert(
		not (grid.call("query_radius", Vector2(780.0, -340.0), 64.0) as Array).has(te)
		and int(grid.call("get_active_count")) == 0,
		"R1: 非木桩 TestEnemy _on_died() 立即从 EnemySpatialGrid 注销"
	)

	var dummy := test_enemy_packed.instantiate() as Node2D
	dummy.set("is_dummy", true)
	dummy.global_position = Vector2(-120.0, -120.0)
	host.add_child(dummy)
	_assert(int(grid.call("get_active_count")) == 1, "R1: 木桩 TestEnemy 注册进空间网格")
	dummy.queue_free()
	await physics_frame
	await process_frame
	_assert(int(grid.call("get_active_count")) == 0, "R1: TestEnemy 退出场景树后从空间网格注销")

	await _cleanup_host(host)

	# 1.4 BossResonantCore 大半径 (hit_radius >= 42.0) 的 padded 查询覆盖
	host = await _create_host("R1Host_Boss")
	var boss := boss_packed.instantiate() as Node2D
	var boss_pos := Vector2(500.0, 0.0)
	boss.global_position = boss_pos
	host.add_child(boss)
	boss.call("setup", gm.call("load_enemy_data", "boss_resonant_core"))

	var boss_r := float(boss.get("hit_radius"))
	var max_grid_r := float(grid.call("get_max_hit_radius"))
	_assert(boss_r >= 42.0, "R1: BossResonantCore hit_radius >= 42.0 (actual=%.1f)" % boss_r)
	_assert(max_grid_r >= boss_r, "R1: EnemySpatialGrid.get_max_hit_radius() >= Boss hit_radius (max=%.1f, boss=%.1f)" % [max_grid_r, boss_r])

	# 攻击点在 Boss 表面外缘附近（距离中心 boss_r + 4.0，大于 attack_r=16.0，小于 attack_r + max_grid_r）
	var attack_r := 16.0
	var probe_pos := boss_pos - Vector2(boss_r + 4.0, 0.0)
	var unpadded_hits: Array = grid.call("query_radius", probe_pos, attack_r)
	var padded_hits: Array = grid.call("query_radius", probe_pos, attack_r + max_grid_r)
	var padded_aabb: Array = grid.call("query_aabb", Rect2(probe_pos - Vector2(attack_r, attack_r), Vector2(attack_r * 2.0, attack_r * 2.0)).grow(max_grid_r))
	_assert(not unpadded_hits.has(boss), "R1: 未扩展半径时大体积 Boss 中心不在窄攻击半径内")
	_assert(padded_hits.has(boss), "R1: 使用 get_max_hit_radius() 扩展后 query_radius 命中大体积 Boss")
	_assert(padded_aabb.has(boss), "R1: 使用 get_max_hit_radius() 扩展后 query_aabb 命中大体积 Boss")

	await _cleanup_host(host)

	# 1.5 1b 可复用缓冲池：嵌套重入零串扰、缓冲实例与容量复用、真实级联后深度归零
	host = await _create_host("R1Host_ScratchBuffers")
	var pos_a := Vector2(-600.0, 0.0)
	var pos_b := Vector2(600.0, 0.0)
	var enemy_a := swarmer_packed.instantiate() as Node2D
	enemy_a.global_position = pos_a
	host.add_child(enemy_a)
	enemy_a.set_physics_process(false)

	var enemy_b := swarmer_packed.instantiate() as Node2D
	enemy_b.global_position = pos_b
	host.add_child(enemy_b)
	enemy_b.set_physics_process(false)

	grid.call("reset_query_stats")
	var buf1: Array[Node2D] = grid.call("acquire_query_buffer")
	var c1 := int(grid.call("query_radius_into", pos_a, 64.0, buf1))
	_assert(int(grid.call("get_query_depth")) == 1, "R1-1b: 外层 acquire 后 get_query_depth() == 1")
	_assert(c1 == 1 and buf1.size() >= 1 and buf1[0] == enemy_a, "R1-1b: 外层 query_radius_into 正确命中 enemy_a")

	var buf2: Array[Node2D] = grid.call("acquire_query_buffer")
	var c2 := int(grid.call("query_radius_into", pos_b, 64.0, buf2))
	_assert(int(grid.call("get_query_depth")) == 2, "R1-1b: 嵌套 acquire 后 get_query_depth() == 2")
	_assert(int(grid.call("get_peak_query_depth")) >= 2, "R1-1b: get_peak_query_depth() >= 2")
	_assert(c2 == 1 and buf2.size() >= 1 and buf2[0] == enemy_b, "R1-1b: 内层 query_radius_into 正确命中 enemy_b")
	_assert(buf1[0] == enemy_a, "R1-1b: 内层查询不串扰外层缓冲内容 (zero aliasing)")

	var aabb_b := Rect2(pos_b - Vector2(32.0, 32.0), Vector2(64.0, 64.0))
	var c2_aabb := int(grid.call("query_aabb_into", aabb_b, buf2))
	_assert(c2_aabb == 1 and buf2[0] == enemy_b and buf1[0] == enemy_a, "R1-1b: query_aabb_into 内层覆写保持零串扰")

	grid.call("release_query_buffer", buf2)
	grid.call("release_query_buffer", buf1)
	_assert(int(grid.call("get_query_depth")) == 0, "R1-1b: 配对释放后 get_query_depth() == 0")
	_assert(int(grid.call("get_pooled_query_buffer_count")) >= 2, "R1-1b: release 后缓冲回收入池 (count >= 2)")

	var buf3: Array[Node2D] = grid.call("acquire_query_buffer")
	_assert(buf3.size() >= 1, "R1-1b: 再次 acquire 复用保留容量的已有缓冲实例")
	var c3 := int(grid.call("query_radius_into", Vector2(2400.0, 2400.0), 32.0, buf3))
	_assert(c3 == 0 and buf3.size() >= 1, "R1-1b: 空命中 query_radius_into 返回 count=0 且不释放底层容量")
	grid.call("release_query_buffer", buf3)
	_assert(int(grid.call("get_query_depth")) == 0, "R1-1b: buf3 释放后 get_query_depth() == 0")

	# 真实扩散 -> 超载级联反应验证深度统计与归零
	var sw_a := swarmer_packed.instantiate() as Node2D
	sw_a.global_position = Vector2(0.0, 0.0)
	host.add_child(sw_a)
	sw_a.set_physics_process(false)
	var sw_b := swarmer_packed.instantiate() as Node2D
	sw_b.global_position = Vector2(40.0, 0.0)
	host.add_child(sw_b)
	sw_b.set_physics_process(false)

	var sw_a_hc := sw_a.get("health_comp") as Node
	var sw_b_hc := sw_b.get("health_comp") as Node
	if sw_a_hc != null:
		sw_a_hc.set("max_health", 10000.0)
		sw_a_hc.set("current_health", 10000.0)
	if sw_b_hc != null:
		sw_b_hc.set("max_health", 10000.0)
		sw_b_hc.set("current_health", 10000.0)

	var sw_a_ec := sw_a.get("elemental_comp") as Node
	var sw_b_ec := sw_b.get("elemental_comp") as Node
	sw_a_ec.call("set_or_refresh_aura", ELEM["PYRO"], 2.0)
	sw_b_ec.call("set_or_refresh_aura", ELEM["ELECTRO"], 2.0)

	grid.call("reset_query_stats")
	sw_a_ec.call("apply_element", ELEM["ANEMO"], 1.0, "contract_swirl_cascade", true, null)
	_assert(int(grid.call("get_query_depth")) == 0, "R1-1b: 真实扩散连锁超载结束后 get_query_depth() 归零")
	_assert(int(grid.call("get_peak_query_depth")) >= 2, "R1-1b: 真实扩散连锁超载触发 >= 2 层嵌套缓冲查询")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 2. R2 DamagePopup 对象池复用、同屏上限 <= 36 与同帧同格合并
# ------------------------------------------------------------------------------

func _test_r2_damage_popup_pooling_cap_and_coalescing() -> void:
	print("[R2-Popup] 验证 DamagePopup 真池化 (零 Label 销毁重建/零 Polygon2D 残留/零孤儿) 及 36 上限与 48px 同帧合并...")
	var gm := _get_autoload("GameManager")
	var eb := _get_autoload("EventBus")
	var pool_script := load(OBJECT_POOL_SCRIPT_PATH) as Script
	var popup_script := load(DAMAGE_POPUP_SCRIPT_PATH) as Script

	# 2.1 DamagePopup 池化复用与零孤儿节点验证
	var host := await _create_host("R2Host_PopupPool")
	var orphans_before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var pool := pool_script.new() as Node
	pool.name = "ObjectPool"
	host.add_child(pool)
	pool.call("register_pool", "damage_popup", DAMAGE_POPUP_SCRIPT_PATH, 1, host)

	var p1 := pool.call("acquire", "damage_popup") as Node2D
	_assert(p1 != null and p1.get_script() == popup_script, "R2-Popup: ObjectPool 成功取出 DamagePopup")
	var label_1 := _find_first_label_child(p1)
	_assert(label_1 != null, "R2-Popup: DamagePopup 预挂载持久化 Label 子节点")

	p1.call("setup", Vector2(100.0, 100.0), 45.0, false, false)
	_assert(
		_find_first_label_child(p1) == label_1
		and label_1.visible == true
		and label_1.text == "45",
		"R2-Popup: setup() 复用原 Label 实例并正确显示伤害"
	)

	pool.call("release", "damage_popup", p1)
	_assert(
		is_instance_valid(label_1)
		and not label_1.is_queued_for_deletion()
		and label_1.visible == false
		and not p1.is_processing(),
		"R2-Popup: release() 不销毁 Label（仅隐藏并停用 _process）"
	)

	var p2 := pool.call("acquire", "damage_popup") as Node2D
	var label_2 := _find_first_label_child(p2)
	_assert(p2 == p1 and label_2 == label_1, "R2-Popup: 二次 acquire() 复用同一 DamagePopup 与同一 Label 实例")

	# 非暴击月感电：零 Polygon2D 子节点（T6 兼容契约）
	p2.call("setup_lunar", Vector2(120.0, 120.0), 78.0, false)
	_assert(_count_polygon2d_children(p2) == 0, "R2-Popup: setup_lunar(..., false) 无 Polygon2D 子节点")

	# 暴击月感电创建星芒 Polygon2D，reset_for_pool() 后彻底清理且无孤儿泄漏
	p2.call("setup_lunar", Vector2(120.0, 120.0), 150.0, true)
	_assert(_count_polygon2d_children(p2) == 1, "R2-Popup: setup_lunar(..., true) 懒创建 1 个 Polygon2D 星芒底框")

	p2.call("reset_for_pool")
	pool.call("release", "damage_popup", p2)
	await physics_frame
	await process_frame

	var orphans_after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_assert(_count_polygon2d_children(p2) == 0, "R2-Popup: reset_for_pool() 后不再残留 Polygon2D 子节点")
	_assert(orphans_after <= orphans_before, "R2-Popup: 暴击/非暴击交替回收后无孤儿节点泄漏 (before=%d, after=%d)" % [orphans_before, orphans_after])

	await _cleanup_host(host)

	# 2.2 DungeonRoom & Stage1Arena 的 MAX_ACTIVE_POPUPS <= 36 与 48px 同帧合并
	for mode in ["DungeonRoom", "Stage1Arena"]:
		await _cleanup_current_scene()
		_reset_global_state(true)
		if mode == "DungeonRoom":
			gm.call("start_new_run", 1, false)
		else:
			gm.call("enter_sandbox")
		await _wait_for_scene_change(4)

		var scene := current_scene
		_assert(scene != null, "R2-Popup [%s]: 成功加载场景" % mode)
		if scene == null:
			continue

		_drain_active_popups(scene, popup_script)
		await process_frame

		# 发射 50 个分散在不同网格的 enemy_damaged（间距 120px > 48px，不触发合并）
		for i in range(50):
			var pos := Vector2(float(i % 10) * 120.0 - 500.0, float(int(i / 10)) * 120.0 - 200.0)
			eb.emit_signal("enemy_damaged", pos, 10.0 + float(i), false, false)

		var cap_popups := _get_active_popups(scene, popup_script)
		_assert(
			cap_popups.size() > 0 and cap_popups.size() <= 36,
			"R2-Popup [%s]: 50 次分散伤害后活跃飘字受 MAX_ACTIVE_POPUPS <= 36 约束 (actual=%d)" % [mode, cap_popups.size()]
		)

		# 排空活跃飘字并进入全新一帧，验证同帧同 48px 格子内的 5 次伤害合并为 1 个总和飘字
		_drain_active_popups(scene, popup_script)
		await process_frame
		_assert(_get_active_popups(scene, popup_script).is_empty(), "R2-Popup [%s]: 排空后活跃飘字归零" % mode)

		var cell_positions: Array[Vector2] = [
			Vector2(12.0, 12.0),
			Vector2(16.0, 14.0),
			Vector2(20.0, 16.0),
			Vector2(14.0, 18.0),
			Vector2(18.0, 20.0),
		]
		var amounts: Array[float] = [10.0, 20.0, 30.0, 40.0, 50.0] # sum = 150
		for j in range(5):
			eb.emit_signal("enemy_damaged", cell_positions[j], amounts[j], false, false)

		var coalesced_popups := _get_active_popups(scene, popup_script)
		_assert(
			coalesced_popups.size() == 1,
			"R2-Popup [%s]: 同帧同 48px 格内 5 次 enemy_damaged 合并为 1 个飘字 (actual=%d)" % [mode, coalesced_popups.size()]
		)
		if coalesced_popups.size() == 1:
			var c_lbl := _find_first_label_child(coalesced_popups[0])
			_assert(
				c_lbl != null and c_lbl.text == "150",
				"R2-Popup [%s]: 合并飘字显示累计伤害总和 150 (actual='%s')" % [mode, c_lbl.text if c_lbl != null else "<null>"]
			)

		await _cleanup_current_scene()
		_reset_global_state(true)


# ------------------------------------------------------------------------------
# 3. R2 GrassSeed & BouncingFireball 对象池复用与 O(1) 上限 24
# ------------------------------------------------------------------------------

func _test_r2_grass_seed_and_fireball_pooling() -> void:
	print("[R2-Pool] 验证 GrassSeed 对象池复用 / O(1) 上限 24 淘汰与 BouncingFireball 全状态重置...")
	var rr := _get_autoload("ReactionResolver")
	var pool_script := load(OBJECT_POOL_SCRIPT_PATH) as Script
	_assert(rr != null, "R2-Pool: ReactionResolver Autoload 已注册")
	if rr == null:
		return

	# 3.1 GrassSeed: ReactionResolver.acquire_grass_seed() 复用 + >24 淘汰回池 + 零孤儿
	var host := await _create_host("R2Host_GrassSeed")
	var orphans_before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var first_seed := rr.call("acquire_grass_seed", host) as Node2D
	_assert(first_seed != null and first_seed.has_meta("_pool_owner"), "R2-Pool: acquire_grass_seed() 返回带 _pool_owner 元数据的池化实例")
	if first_seed != null:
		first_seed.call("setup", Vector2(10.0, 10.0), false, false, -1.0)
		_assert(first_seed.is_in_group("dendro_cores"), "R2-Pool: 首颗 GrassSeed 加入 dendro_cores 组")

	for i in range(23):
		var s := rr.call("acquire_grass_seed", host) as Node2D
		if s != null:
			s.call("setup", Vector2(float(i + 1) * 20.0, 40.0), false, false, -1.0)

	_assert(
		get_nodes_in_group("dendro_cores").size() == 24,
		"R2-Pool: 生成 24 颗 GrassSeed 后 dendro_cores 组数量 == 24 (actual=%d)" % get_nodes_in_group("dendro_cores").size()
	)

	# 生成第 25 颗：立即验证第 1 颗被淘汰回池（尚未被第 26+ 颗从 LIFO 池中重新取出）
	var seed_25 := rr.call("acquire_grass_seed", host) as Node2D
	if seed_25 != null:
		seed_25.call("setup", Vector2(500.0, 40.0), false, false, -1.0)

	_assert(
		get_nodes_in_group("dendro_cores").size() == 24,
		"R2-Pool: 生成第 25 颗 GrassSeed 后 dendro_cores 组数量严格维持 == 24 (actual=%d)" % get_nodes_in_group("dendro_cores").size()
	)
	_assert(
		is_instance_valid(first_seed)
		and not first_seed.is_queued_for_deletion()
		and bool(first_seed.get_meta("_pool_is_pooled", false)) == true
		and not first_seed.is_in_group("dendro_cores"),
		"R2-Pool: 第 25 颗生成时最旧 GrassSeed 立即被退回对象池而非销毁"
	)

	# 继续生成第 26..30 颗，验证淘汰回池的种子被 LIFO 缓存复用
	var reaction_pool := host.get_node_or_null("_ReactionObjectPool")
	var hits_before := 0
	if reaction_pool != null:
		var stats_before: Dictionary = reaction_pool.call("get_stats")
		hits_before = int((stats_before.get("by_key", {}) as Dictionary).get("grass_seed", {}).get("hits", 0))

	for j in range(5):
		var s_extra := rr.call("acquire_grass_seed", host) as Node2D
		if s_extra != null:
			s_extra.call("setup", Vector2(-100.0 - float(j) * 20.0, -100.0), false, false, -1.0)

	_assert(
		get_nodes_in_group("dendro_cores").size() == 24,
		"R2-Pool: 生成至 30 颗 GrassSeed 后 dendro_cores 组数量仍严格 <= 24 (actual=%d)" % get_nodes_in_group("dendro_cores").size()
	)
	if reaction_pool != null:
		var stats_after: Dictionary = reaction_pool.call("get_stats")
		var hits_after := int((stats_after.get("by_key", {}) as Dictionary).get("grass_seed", {}).get("hits", 0))
		_assert(hits_after > hits_before, "R2-Pool: 超上限淘汰回池后第 26..30 颗直接命中对象池复用 (hits: %d -> %d)" % [hits_before, hits_after])

	await _cleanup_host(host)
	await physics_frame
	await process_frame
	var orphans_after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_assert(get_nodes_in_group("dendro_cores").is_empty(), "R2-Pool: 场景清理后 dendro_cores 组清空")
	_assert(orphans_after <= orphans_before, "R2-Pool: GrassSeed 池化压测后无孤儿节点泄漏 (before=%d, after=%d)" % [orphans_before, orphans_after])

	# 3.2 BouncingFireball: acquire -> release -> acquire 重置 velocity / _done / _burst_rings / _trail / fireballs 组
	host = await _create_host("R2Host_Fireball")
	var fb_pool := pool_script.new() as Node
	fb_pool.name = "ObjectPool"
	host.add_child(fb_pool)
	fb_pool.call("register_pool", "bouncing_fireball", BOUNCING_FIREBALL_SCENE_PATH, 1, host)

	_assert(get_nodes_in_group("fireballs").is_empty(), "R2-Pool: BouncingFireball prewarm=1 不加入 fireballs 组")

	var fb1 := fb_pool.call("acquire", "bouncing_fireball") as Node2D
	_assert(fb1 != null, "R2-Pool: 成功 acquire BouncingFireball")
	fb1.call("setup", Vector2(0.0, 0.0), Vector2(360.0, -140.0), 1)
	_assert(fb1.is_in_group("fireballs") and bool(fb1.get("_done")) == false, "R2-Pool: BouncingFireball setup 后加入 fireballs 组且 _done == false")

	# 推进至产生轨迹与至少一次弹跳冲击环，且 _done 置为 true
	for _s in range(10):
		fb1.call("_process", 0.06)

	var trail_mid := fb1.get("_trail") as Array
	var rings_mid := fb1.get("_burst_rings") as Array
	_assert(
		trail_mid != null and not trail_mid.is_empty()
		and rings_mid != null and not rings_mid.is_empty(),
		"R2-Pool: BouncingFireball 运行中产生 _trail 与 _burst_rings"
	)

	# 强制释放并验证所有字段在 release 时及二次 acquire 后彻底重置
	fb_pool.call("release", "bouncing_fireball", fb1)
	_assert(not fb1.is_in_group("fireballs"), "R2-Pool: BouncingFireball release 后移出 fireballs 组")
	_assert(bool(fb1.get("_done")) == false, "R2-Pool: BouncingFireball release 后 _done 重置为 false")
	_assert((fb1.get("_burst_rings") as Array).is_empty(), "R2-Pool: BouncingFireball release 后 _burst_rings 清空")
	_assert((fb1.get("_trail") as Array).is_empty(), "R2-Pool: BouncingFireball release 后 _trail 清空")
	_assert((fb1.get("_velocity") as Vector2).is_equal_approx(Vector2.RIGHT * 240.0), "R2-Pool: BouncingFireball release 后 _velocity 重置为默认值")

	var fb2 := fb_pool.call("acquire", "bouncing_fireball") as Node2D
	_assert(fb2 == fb1, "R2-Pool: 二次 acquire 复用同一 BouncingFireball 实例")
	_assert(
		fb2.is_in_group("fireballs")
		and bool(fb2.get("_done")) == false
		and (fb2.get("_burst_rings") as Array).is_empty()
		and (fb2.get("_trail") as Array).is_empty()
		and (fb2.get("_velocity") as Vector2).is_equal_approx(Vector2.RIGHT * 240.0),
		"R2-Pool: 二次 acquire 后 velocity/_done/_burst_rings/_trail/fireballs 处于干净初始态"
	)

	# 自然生命周期结束（_done && _burst_rings.is_empty()）自动回池而非 queue_free()
	fb2.call("setup", Vector2.ZERO, Vector2(180.0, 0.0), 0)
	for _k in range(25):
		if bool(fb2.get_meta("_pool_is_pooled", false)):
			break
		fb2.call("_process", 0.05)
	_assert(
		is_instance_valid(fb2)
		and not fb2.is_queued_for_deletion()
		and bool(fb2.get_meta("_pool_is_pooled", false)) == true
		and not fb2.is_in_group("fireballs"),
		"R2-Pool: BouncingFireball 结束后自动回收至对象池"
	)

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 4. R2 AudioManager & VFXManager 反应风暴节流（不阻塞直调 play_sfx 与连杀音效）
# ------------------------------------------------------------------------------

func _test_r2_audio_and_vfx_throttling() -> void:
	print("[R2-Throttle] 验证同帧 30 次同类型 reaction_triggered 的 VFX/Audio 节流与直调/击杀零阻塞...")
	var eb := _get_autoload("EventBus")
	var gm := _get_autoload("GameManager")
	var am := _get_autoload("AudioManager")
	var vfx := _get_autoload("VFXManager")
	_assert(eb != null and gm != null and am != null and vfx != null, "R2-Throttle: 核心 Autoload 就绪")
	if eb == null or gm == null or am == null or vfx == null:
		return

	var host := await _create_host("R2Host_Throttle")
	gm.call("set_game_state", 1) # PLAYING
	am.call("reset_state", true)
	vfx.call("clear_all_active")

	# 同帧在分散位置发射 30 次相同的 "overload" 反应信号
	# 每次 overload burst 生成 2 个 burst_ring 与 4 个 shard；若节流到 <= 6 次/reaction_id，则 rings <= 12、shards <= 24
	for i in range(30):
		var pos := Vector2(float(i % 6) * 80.0 - 200.0, float(int(i / 6)) * 80.0 - 160.0)
		eb.emit_signal("reaction_triggered", pos, "overload", "超载", Color(1.0, 0.44, 0.16, 1.0), null)

	var vfx_stats: Dictionary = vfx.call("get_debug_stats")
	var active_rings := int(vfx_stats.get("active_burst_rings", -1))
	var active_shards := int(vfx_stats.get("active_shards", -1))
	_assert(
		active_rings > 0 and active_rings <= 12,
		"R2-Throttle: 30 次同帧 overload 后 VFXManager 爆发环受 <= 6 次反应预算约束 (rings=%d, expected 1..12)" % active_rings
	)
	_assert(
		active_shards > 0 and active_shards <= 24,
		"R2-Throttle: 30 次同帧 overload 后 VFXManager 碎片受 <= 6 次反应预算约束 (shards=%d, expected 1..24)" % active_shards
	)

	var overload_sfx_count := int(am.call("get_play_count", "overload_boom"))
	_assert(
		overload_sfx_count >= 1 and overload_sfx_count < 30,
		"R2-Throttle: 30 次同帧 overload 后 AudioManager 反应音效被冷却节流 (count=%d)" % overload_sfx_count
	)

	# 验证反应冷却期间：1) 直接调用 AudioManager.play_sfx() 永不阻塞；2) enemy_killed 连杀音效永不阻塞
	var direct_ok_count := 0
	for _d in range(15):
		if bool(am.call("play_sfx", "overload_boom", 1.0, 0.0)):
			direct_ok_count += 1
	_assert(direct_ok_count == 15, "R2-Throttle: 反应音效冷却期间直接调用 AudioManager.play_sfx() 15 次全部成功 (actual=%d)" % direct_ok_count)

	var kill_before := int(am.call("get_play_count", "kill_chime"))
	for k in range(10):
		eb.emit_signal("enemy_killed", Vector2(float(k) * 30.0, 0.0))
	var kill_after := int(am.call("get_play_count", "kill_chime"))
	_assert(
		(kill_after - kill_before) == 10,
		"R2-Throttle: 同帧 10 次 enemy_killed 击杀音效完全不被节流阻塞 (delta=%d)" % (kill_after - kill_before)
	)

	# 推进计时器后，反应信号再次恢复播放；clear_all_active() 后同帧重置 VFX 反应计数
	am.call("advance_timers", 0.2)
	var before_resume := int(am.call("get_play_count", "overload_boom"))
	vfx.call("clear_all_active")
	eb.emit_signal("reaction_triggered", Vector2(400.0, 400.0), "overload", "超载", Color(1.0, 0.44, 0.16, 1.0), null)
	var after_resume := int(am.call("get_play_count", "overload_boom"))
	var vfx_after_clear: Dictionary = vfx.call("get_debug_stats")
	_assert(after_resume == before_resume + 1, "R2-Throttle: advance_timers(0.2) 后 reaction_triggered 恢复播放反应音效")
	_assert(int(vfx_after_clear.get("active_burst_rings", 0)) > 0, "R2-Throttle: clear_all_active() 重置同帧 VFX 反应限流状态")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# 5. R4 ElementalComponent 空闲 _process(false) 与 IcdTracker 惰性时间戳对比
# ------------------------------------------------------------------------------

func _test_r4_idle_process_and_lazy_icd() -> void:
	print("[R4] 验证 ElementalComponent 空闲 set_process(false) 休眠唤醒与 IcdTracker 零逐帧 _process 惰性过期...")
	var ec_script := load(ELEMENTAL_COMP_SCRIPT_PATH) as Script
	var icd_script := load(ICD_TRACKER_SCRIPT_PATH) as Script

	var host := await _create_host("R4Host")
	var unit := Node2D.new()
	unit.name = "R4Unit"
	host.add_child(unit)

	var icd := icd_script.new() as Node
	icd.name = "IcdTracker"
	unit.add_child(icd)

	var ec := ec_script.new() as Node
	ec.name = "ElementalComponent"
	unit.add_child(ec)

	await physics_frame
	await process_frame

	# 5.1 ElementalComponent 空闲休眠、激活唤醒、自然衰减/重置回休眠
	_assert(not ec.is_processing(), "R4: 全新空闲 ElementalComponent.is_processing() == false")

	ec.call("set_or_refresh_aura", ELEM.PYRO, 1.0)
	_assert(ec.is_processing() and bool(ec.call("has_aura", ELEM.PYRO)), "R4: set_or_refresh_aura 后 ElementalComponent 唤醒至 is_processing() == true")

	ec.call("_process", 10.0) # 1U 衰减周期 9.5s
	_assert(not bool(ec.call("has_aura", ELEM.PYRO)) and not ec.is_processing(), "R4: 元素附着衰减归零后 ElementalComponent 自动返回 is_processing() == false")

	ec.call("apply_freeze", 1.2)
	_assert(ec.is_processing() and bool(ec.call("is_frozen")), "R4: apply_freeze 后 ElementalComponent 唤醒至 is_processing() == true")

	ec.call("_process", 1.3)
	_assert(not bool(ec.call("is_frozen")) and not ec.is_processing(), "R4: 冻结到期后 ElementalComponent 自动返回 is_processing() == false")

	ec.call("apply_quicken", 1.0)
	_assert(ec.is_processing(), "R4: apply_quicken 唤醒 is_processing() == true")
	ec.call("reset_for_pool")
	_assert(not ec.is_processing(), "R4: reset_for_pool() 后 ElementalComponent 恢复 is_processing() == false")

	# 5.2 IcdTracker 始终不开启引擎自动 _process，且手动 _process(2.6) 准确推进惰性 2.5s/3-hit 时钟
	_assert(not icd.is_processing(), "R4: 初始 IcdTracker.is_processing() == false")

	var h1 := bool(icd.call("check_and_consume", "test_source"))
	_assert(not icd.is_processing(), "R4: check_and_consume 命中后 IcdTracker 仍保持 is_processing() == false")
	var h2 := bool(icd.call("check_and_consume", "test_source"))
	var h3 := bool(icd.call("check_and_consume", "test_source"))
	var h4 := bool(icd.call("check_and_consume", "test_source"))
	var h5 := bool(icd.call("check_and_consume", "test_source"))
	_assert(
		h1 == true and h2 == false and h3 == false and h4 == true and h5 == false,
		"R4: IcdTracker 严格保持 3-hit 间隔契约 (1:true, 2:false, 3:false, 4:true, 5:false)"
	)

	icd.call("_process", 2.6)
	_assert(not icd.is_processing(), "R4: 手动推进 _process(2.6) 后 IcdTracker 依然保持 is_processing() == false")
	var dbg_after: Dictionary = icd.call("get_debug_info", "test_source")
	_assert(bool(dbg_after.get("ready", false)) == true, "R4: 手动 _process(2.6) 跨越 2.5s 窗口后惰性查询 ready == true")
	var h_after_expire := bool(icd.call("check_and_consume", "test_source"))
	_assert(h_after_expire == true and not icd.is_processing(), "R4: 2.5s 惰性过期后首次 check_and_consume 返回 true 且不启用自动 _process")

	await _cleanup_host(host)
