extends SceneTree
## 元素反应系统无头性能压测脚本
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "D:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/bench_reactions.gd

const SWARMER_SCENE_PATH: String = "res://scenes/enemies/SwarmerEnemy.tscn"
const PLAYER_SCENE_PATH: String = "res://scenes/player/Player.tscn"
const PYLON_SCENE_PATH: String = "res://scenes/world/ElementalPylon.tscn"
const HAZARD_ZONE_SCENE_PATH: String = "res://scenes/world/ElementalHazardZone.tscn"
const WIND_FIELD_SCENE_PATH: String = "res://scenes/world/WindField.tscn"
const GRASS_SEED_SCENE_PATH: String = "res://scenes/world/GrassSeed.tscn"

const ELEM_NONE: int = 0
const ELEM_ELECTRO: int = 1
const ELEM_PYRO: int = 2
const ELEM_HYDRO: int = 3
const ELEM_CRYO: int = 4
const ELEM_DENDRO: int = 5
const ELEM_ANEMO: int = 6

const ZONE_FIRE_FIELD: String = "FIRE_FIELD"
const ZONE_WATER_PUDDLE: String = "WATER_PUDDLE"
const ZONE_TORNADO: String = "TORNADO"

const SIM_DT: float = 1.0 / 60.0

var _reaction_counter: int = 0
var _swarmer_packed: PackedScene = null
var _player_packed: PackedScene = null
var _pylon_packed: PackedScene = null
var _hazard_packed: PackedScene = null
var _wind_packed: PackedScene = null
var _seed_packed: PackedScene = null


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	_preload_scenes()

	var eb := _get_autoload("EventBus")
	if eb != null and not eb.reaction_triggered.is_connected(_on_reaction_triggered):
		eb.reaction_triggered.connect(_on_reaction_triggered)

	var mem_start_mb := float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)
	var nodes_start := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orphans_start := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	print("====================================================================================")
	print("[BenchReactions] Godot %s | Starting Elemental Reaction Performance Benchmark" % Engine.get_version_info().get("string", "unknown"))
	print("====================================================================================")

	var results: Array[Dictionary] = []
	results.append(await _bench_s1a_idle_process())
	results.append(await _bench_s1b_loaded_process())
	results.append(await _bench_s2_apply_element_micro())
	results.append(await _bench_s3_chain_swirl_overload())
	results.append(await _bench_s4_bloom_hyperbloom_storm())
	results.append(await _bench_s5_combat_frame_stress())
	results.append(await _bench_s6_mixed_polygon_wave())

	await _cleanup_current_scene()
	_reset_global_state()

	if eb != null and eb.reaction_triggered.is_connected(_on_reaction_triggered):
		eb.reaction_triggered.disconnect(_on_reaction_triggered)

	var mem_end_mb := float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)
	var nodes_end := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orphans_end := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	_print_summary_table(results)
	print("------------------------------------------------------------------------------------")
	print("Memory(MB): start=%.2f -> end=%.2f (delta=%+.2f)" % [mem_start_mb, mem_end_mb, mem_end_mb - mem_start_mb])
	print("Nodes:      start=%d -> end=%d (delta=%+d) | Orphans: start=%d -> end=%d" % [
		nodes_start, nodes_end, nodes_end - nodes_start, orphans_start, orphans_end
	])
	print("------------------------------------------------------------------------------------")

	var json_payload := {
		"godot": Engine.get_version_info().get("string", "unknown"),
		"memory_start_mb": snappedf(mem_start_mb, 0.01),
		"memory_end_mb": snappedf(mem_end_mb, 0.01),
		"nodes_start": nodes_start,
		"nodes_end": nodes_end,
		"orphans_start": orphans_start,
		"orphans_end": orphans_end,
		"scenarios": results,
	}
	print("BENCH_JSON:" + JSON.stringify(json_payload))
	quit(0)


func _preload_scenes() -> void:
	_swarmer_packed = load(SWARMER_SCENE_PATH) as PackedScene
	_player_packed = load(PLAYER_SCENE_PATH) as PackedScene
	_pylon_packed = load(PYLON_SCENE_PATH) as PackedScene
	_hazard_packed = load(HAZARD_ZONE_SCENE_PATH) as PackedScene
	_wind_packed = load(WIND_FIELD_SCENE_PATH) as PackedScene
	_seed_packed = load(GRASS_SEED_SCENE_PATH) as PackedScene


func _on_reaction_triggered(_pos: Vector2, _id: String, _name: String, _col: Color, _target: Node) -> void:
	_reaction_counter += 1


# ------------------------------------------------------------------------------
# 场景隔离与公共辅助
# ------------------------------------------------------------------------------

func _get_autoload(autoload_name: String) -> Node:
	return root.get_node_or_null(autoload_name)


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
		gm.call("set_game_state", 1) # GameState.PLAYING
	var vfx := _get_autoload("VFXManager")
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")
	var plm := _get_autoload("PylonLinkManager")
	if plm != null and plm.has_method("prune_invalid_bridges"):
		plm.call("prune_invalid_bridges")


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
	var plm := _get_autoload("PylonLinkManager")
	if plm != null and plm.has_method("prune_invalid_bridges"):
		plm.call("prune_invalid_bridges")


func _create_host(host_name: String) -> Node2D:
	await _cleanup_current_scene()
	_reset_global_state()
	var host := Node2D.new()
	host.name = host_name
	root.add_child(host)
	current_scene = host
	return host


func _cleanup_host(host: Node) -> void:
	if current_scene == host:
		current_scene = null
	if host != null and is_instance_valid(host):
		host.queue_free()
	await physics_frame
	await process_frame
	_reset_global_state()


func _spawn_bench_enemies(host: Node, count: int, cluster_radius: float, disable_physics: bool) -> Array[Node2D]:
	var enemies: Array[Node2D] = []
	var golden_angle := PI * (3.0 - sqrt(5.0))
	for i in range(count):
		var enemy := _swarmer_packed.instantiate() as Node2D
		var r := cluster_radius * sqrt((float(i) + 0.5) / float(maxi(1, count)))
		var theta := float(i) * golden_angle
		enemy.global_position = Vector2(cos(theta), sin(theta)) * r
		host.add_child(enemy)
		var hc := enemy.get_node_or_null("HealthComponent")
		if hc != null:
			hc.set("max_health", 1000000.0)
			hc.set("current_health", 1000000.0)
			hc.set("auto_reset_on_zero", true)
		if disable_physics:
			enemy.set_physics_process(false)
		enemies.append(enemy)
	return enemies


func _extract_elem_comps(enemies: Array[Node2D]) -> Array[Node]:
	var arr: Array[Node] = []
	for e in enemies:
		var ec := e.get_node_or_null("ElementalComponent")
		if ec != null:
			arr.append(ec)
	return arr


func _extract_icd_trackers(enemies: Array[Node2D]) -> Array[Node]:
	var arr: Array[Node] = []
	for e in enemies:
		var icd := e.get_node_or_null("IcdTracker")
		if icd != null:
			arr.append(icd)
	return arr


func _summarize_samples(scenario_name: String, samples_usec: Array[int], reactions: int, extra: Dictionary = {}) -> Dictionary:
	var n := samples_usec.size()
	var sorted := samples_usec.duplicate()
	sorted.sort()

	var total_usec: int = 0
	for v in sorted:
		total_usec += v

	var total_ms := float(total_usec) / 1000.0
	var avg_ms := (total_ms / float(n)) if n > 0 else 0.0
	var p50_ms := (float(sorted[n / 2]) / 1000.0) if n > 0 else 0.0
	var p95_idx := mini(n - 1, int(floor(float(n - 1) * 0.95)))
	var p95_ms := (float(sorted[p95_idx]) / 1000.0) if n > 0 else 0.0
	var max_ms := (float(sorted[n - 1]) / 1000.0) if n > 0 else 0.0

	var result := {
		"scenario": scenario_name,
		"iters": n,
		"total_ms": snappedf(total_ms, 0.001),
		"avg_ms": snappedf(avg_ms, 0.001),
		"p50_ms": snappedf(p50_ms, 0.001),
		"p95_ms": snappedf(p95_ms, 0.001),
		"max_ms": snappedf(max_ms, 0.001),
		"reactions": reactions,
		"node_count": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphan_count": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
	}
	for k in extra.keys():
		result[k] = extra[k]
	return result


# ------------------------------------------------------------------------------
# 六大压测场景
# ------------------------------------------------------------------------------

func _bench_s1a_idle_process() -> Dictionary:
	seed(20261218 + 1)
	var host := await _create_host("BenchS1a")
	var enemies := _spawn_bench_enemies(host, 120, 240.0, true)
	var ecs := _extract_elem_comps(enemies)
	var icds := _extract_icd_trackers(enemies)
	await process_frame

	_reaction_counter = 0
	var samples: Array[int] = []
	var steps := 300
	for _s in range(steps):
		var t0 := Time.get_ticks_usec()
		for ec in ecs:
			ec._process(SIM_DT)
		for icd in icds:
			icd._process(SIM_DT)
		var t1 := Time.get_ticks_usec()
		samples.append(t1 - t0)

	var summary := _summarize_samples("S1a_IdleProcess(120x300)", samples, _reaction_counter)
	await _cleanup_host(host)
	return summary


func _bench_s1b_loaded_process() -> Dictionary:
	seed(20261218 + 2)
	var host := await _create_host("BenchS1b")
	var enemies := _spawn_bench_enemies(host, 120, 240.0, true)
	var ecs := _extract_elem_comps(enemies)
	var icds := _extract_icd_trackers(enemies)
	await process_frame

	var apply_loaded := func() -> void:
		for ec in ecs:
			ec.set_or_refresh_aura(ELEM_HYDRO, 2.0)
			ec.set_or_refresh_aura(ELEM_ELECTRO, 2.0)
			ec.apply_burning(4.0, 18.0)
			ec.apply_freeze(4.0)
			ec.apply_slow(0.35, 4.0)
			ec.apply_quicken(5.0)
		for icd in icds:
			icd.check_and_consume("src_rope")
			icd.check_and_consume("src_pylon")
			icd.check_and_consume("src_wind")

	apply_loaded.call()
	_reaction_counter = 0
	var samples: Array[int] = []
	var steps := 300
	for s in range(steps):
		if s > 0 and s % 60 == 0:
			apply_loaded.call()
		var t0 := Time.get_ticks_usec()
		for ec in ecs:
			ec._process(SIM_DT)
		for icd in icds:
			icd._process(SIM_DT)
		var t1 := Time.get_ticks_usec()
		samples.append(t1 - t0)

	var summary := _summarize_samples("S1b_LoadedProcess(120x300)", samples, _reaction_counter)
	await _cleanup_host(host)
	return summary


func _bench_s2_apply_element_micro() -> Dictionary:
	seed(20261218 + 3)
	var host := await _create_host("BenchS2")
	var enemies := _spawn_bench_enemies(host, 100, 360.0, true)
	var ecs := _extract_elem_comps(enemies)
	await process_frame

	var base_elems: Array[int] = [
		ELEM_PYRO,
		ELEM_HYDRO,
		ELEM_ELECTRO,
		ELEM_CRYO,
		ELEM_DENDRO,
	]
	var react_elems: Array[int] = [
		ELEM_HYDRO,   # 蒸发
		ELEM_CRYO,    # 冻结
		ELEM_DENDRO,  # 激化
		ELEM_PYRO,    # 融化
		ELEM_ELECTRO, # 激化/超导
	]

	_reaction_counter = 0
	var samples: Array[int] = []
	var rounds := 30
	for r in range(rounds):
		var t0 := Time.get_ticks_usec()
		for i in range(ecs.size()):
			var ec := ecs[i]
			var idx := (i + r) % base_elems.size()
			ec.apply_element(base_elems[idx], 1.0, "bench_icd_src", false, null)
			ec.apply_element(react_elems[idx], 1.0, "bench_bypass_src", true, null)
		var t1 := Time.get_ticks_usec()
		samples.append(t1 - t0)

	var summary := _summarize_samples("S2_ApplyElement(100x30)", samples, _reaction_counter)
	await _cleanup_host(host)
	return summary


func _bench_s3_chain_swirl_overload() -> Dictionary:
	seed(20261218 + 4)
	var host := await _create_host("BenchS3")
	var enemies := _spawn_bench_enemies(host, 80, 150.0, true)
	var ecs := _extract_elem_comps(enemies)
	await process_frame

	var aura_cycle: Array[int] = [
		ELEM_PYRO,
		ELEM_HYDRO,
		ELEM_ELECTRO,
		ELEM_CRYO,
	]

	_reaction_counter = 0
	var samples: Array[int] = []
	var rounds := 25
	for r in range(rounds):
		# 预先按模 4 挂火/水/雷/冰附着
		for i in range(ecs.size()):
			ecs[i].set_or_refresh_aura(aura_cycle[(i + r) % 4], 2.0)

		var t0 := Time.get_ticks_usec()
		for k in range(10):
			var target_idx := (k * 8 + r) % ecs.size()
			ecs[target_idx].apply_element(ELEM_ANEMO, 1.0, "bench_swirl", true, null)
		var t1 := Time.get_ticks_usec()
		samples.append(t1 - t0)

	var summary := _summarize_samples("S3_ChainSwirl(80x25)", samples, _reaction_counter)
	await _cleanup_host(host)
	return summary


func _bench_s4_bloom_hyperbloom_storm() -> Dictionary:
	seed(20261218 + 5)
	var host := await _create_host("BenchS4")
	var enemies := _spawn_bench_enemies(host, 60, 180.0, true)
	var ecs := _extract_elem_comps(enemies)
	await process_frame

	_reaction_counter = 0
	var samples: Array[int] = []
	var rounds := 20
	for r in range(rounds):
		var t0 := Time.get_ticks_usec()

		# 1. 水+草绽放生成 6 颗草种子
		for i in range(6):
			var idx := (r * 6 + i) % ecs.size()
			var ec := ecs[idx]
			ec.set_or_refresh_aura(ELEM_DENDRO, 1.0)
			ec.apply_element(ELEM_HYDRO, 1.0, "bench_bloom", true, null)

		# 2. 模拟 ElementalPylon 方式生成 6 颗草种子
		for i in range(6):
			if _seed_packed != null:
				var seed_node := _seed_packed.instantiate() as Node2D
				host.add_child(seed_node)
				var ang := (TAU / 6.0) * float(i) + float(r) * 0.2
				var spawn_pos := Vector2.from_angle(ang) * 75.0
				if seed_node.has_method("setup"):
					seed_node.call("setup", spawn_pos, false, false, -1.0)

		# 3. 对所有在场草种子触发超绽放并步进 8 次引爆
		var cores := get_nodes_in_group("dendro_cores")
		for c in cores:
			if c != null and is_instance_valid(c) and c.has_method("trigger_hyperbloom"):
				c.call("trigger_hyperbloom", false)

		for _step in range(8):
			for c in cores:
				if c != null and is_instance_valid(c) and not c.is_queued_for_deletion():
					c._process(0.05)

		var t1 := Time.get_ticks_usec()
		samples.append(t1 - t0)

	var summary := _summarize_samples("S4_BloomStorm(60x20)", samples, _reaction_counter)
	await _cleanup_host(host)
	return summary


func _bench_s5_combat_frame_stress() -> Dictionary:
	seed(20261218 + 6)
	var host := await _create_host("BenchS5")
	var gm := _get_autoload("GameManager")
	if gm != null:
		gm.set("god_mode", true)

	# 1. Player + 80 物理启用敌人
	var player := _player_packed.instantiate() as Node2D
	player.global_position = Vector2.ZERO
	host.add_child(player)
	_spawn_bench_enemies(host, 80, 260.0, false)

	# 2. 5 个不同属性 ElementalPylon
	var pylon_elems: Array[int] = [
		ELEM_PYRO,
		ELEM_HYDRO,
		ELEM_DENDRO,
		ELEM_ANEMO,
		ELEM_CRYO,
	]
	var pylons: Array[Node2D] = []
	for i in range(pylon_elems.size()):
		var ang := (TAU / float(pylon_elems.size())) * float(i)
		var pylon := _pylon_packed.instantiate() as Node2D
		pylon.global_position = Vector2.from_angle(ang) * 160.0
		host.add_child(pylon)
		pylon.call("setup", pylon_elems[i], true)
		pylons.append(pylon)

	# 3. 3 条共鸣通道（火水蒸汽过载、火草烈焰雷棘、风火染色飓风走廊）
	var plm := _get_autoload("PylonLinkManager")
	if plm != null:
		plm.call("link_pylons", pylons[0], pylons[1]) # PYRO + HYDRO
		plm.call("link_pylons", pylons[0], pylons[2]) # PYRO + DENDRO
		plm.call("link_pylons", pylons[0], pylons[3]) # PYRO + ANEMO

	# 4. 3 个危险域（火域、导电水洼、龙卷风）
	var zone_types: Array[String] = [
		ZONE_FIRE_FIELD,
		ZONE_WATER_PUDDLE,
		ZONE_TORNADO,
	]
	var zone_positions: Array[Vector2] = [
		Vector2(-110.0, 0.0),
		Vector2(110.0, 0.0),
		Vector2(0.0, -90.0),
	]
	for i in range(zone_types.size()):
		var zone := _hazard_packed.instantiate() as Node2D
		zone.global_position = zone_positions[i]
		host.add_child(zone)
		zone.call("setup", zone_types[i], 170.0, 12.0)

	# 初始等待两帧确保场景节点完成 _ready()
	await physics_frame
	await process_frame

	_reaction_counter = 0
	var samples: Array[int] = []
	var peak_nodes: int = 0
	var total_frames := 120

	for frame in range(total_frames):
		var t0 := Time.get_ticks_usec()

		if frame % 30 == 0:
			for w_idx in range(2):
				var wf := _wind_packed.instantiate() as Node2D
				var origin := Vector2(-220.0, -70.0 + float(w_idx) * 140.0)
				host.add_child(wf)
				wf.call("setup", origin, Vector2.RIGHT, 340.0)

		if frame % 20 == 0:
			for p in pylons:
				if is_instance_valid(p):
					p.set("_debounce_timer", 0.0)
					p.call("receive_electro_hit", "bench_rope", true)
			if plm != null:
				plm.call("link_pylons", pylons[0], pylons[1])
				plm.call("link_pylons", pylons[0], pylons[2])
				plm.call("link_pylons", pylons[0], pylons[3])

		await process_frame
		var t1 := Time.get_ticks_usec()
		samples.append(t1 - t0)

		# 防止 hitstop / slowmo 拉慢引擎模拟节奏
		Engine.time_scale = 1.0
		if gm != null:
			gm.set("_hitstop_active", false)
			gm.set("_slowmo_active", false)
			gm.set("_slowmo_scale", 1.0)

		var cur_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		if cur_nodes > peak_nodes:
			peak_nodes = cur_nodes

	var summary := _summarize_samples("S5_CombatFrames(80en/120f)", samples, _reaction_counter, {"peak_nodes": peak_nodes})
	await _cleanup_host(host)
	return summary


func _bench_s6_mixed_polygon_wave() -> Dictionary:
	seed(20261218 + 7)
	var host := await _create_host("BenchS6")
	_spawn_bench_enemies(host, 100, 220.0, true)

	var pylon_elems: Array[int] = [
		ELEM_PYRO,
		ELEM_HYDRO,
		ELEM_CRYO,
		ELEM_DENDRO,
	]
	var pylons: Array = []
	for i in range(pylon_elems.size()):
		var ang := (TAU / 4.0) * float(i)
		var pylon := _pylon_packed.instantiate() as Node2D
		pylon.global_position = Vector2.from_angle(ang) * 180.0
		host.add_child(pylon)
		pylon.call("setup", pylon_elems[i], true)
		pylons.append(pylon)

	var poly := PackedVector2Array()
	var verts := 24
	for i in range(verts):
		var ang := (TAU / float(verts)) * float(i)
		poly.append(Vector2.from_angle(ang) * 260.0)

	await process_frame

	var rr := _get_autoload("ReactionResolver")
	_reaction_counter = 0
	var samples: Array[int] = []
	var rounds := 30
	for _r in range(rounds):
		var t0 := Time.get_ticks_usec()
		if rr != null:
			rr.call("trigger_mixed_polygon_wave", poly, pylons)
		var t1 := Time.get_ticks_usec()
		samples.append(t1 - t0)

	var summary := _summarize_samples("S6_MixedPolygon(100x30)", samples, _reaction_counter)
	await _cleanup_host(host)
	return summary


func _print_summary_table(results: Array[Dictionary]) -> void:
	print("")
	print("%-28s | %5s | %9s | %8s | %8s | %8s | %9s" % [
		"Scenario", "Iters", "Total(ms)", "Avg(ms)", "P95(ms)", "Max(ms)", "Reactions"
	])
	print("-----------------------------+-------+-----------+----------+----------+----------+----------")
	for row in results:
		var extra_note := ""
		if row.has("peak_nodes"):
			extra_note = " (peak_nodes=%d)" % int(row["peak_nodes"])
		print("%-28s | %5d | %9.3f | %8.3f | %8.3f | %8.3f | %9d%s" % [
			str(row["scenario"]),
			int(row["iters"]),
			float(row["total_ms"]),
			float(row["avg_ms"]),
			float(row["p95_ms"]),
			float(row["max_ms"]),
			int(row["reactions"]),
			extra_note,
		])
