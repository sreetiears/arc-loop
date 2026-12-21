extends SceneTree
## P0-cleanup + P1 性能优化黑盒回归与契约自动化验收测试套件
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "d:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/test_p1_perf_contracts.gd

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
const OBJECT_POOL_SCRIPT_PATH: String = "res://components/ObjectPool.gd"
const DAMAGE_POPUP_SCRIPT_PATH: String = "res://scenes/world/DamagePopup.gd"
const WIND_FIELD_SCENE_PATH: String = "res://scenes/world/WindField.tscn"
const HAZARD_ZONE_SCENE_PATH: String = "res://scenes/world/ElementalHazardZone.tscn"
const HUD_SCENE_PATH: String = "res://scenes/ui/HUD.tscn"
const DEBUG_OVERLAY_SCRIPT_PATH: String = "res://scenes/ui/DebugOverlay.gd"

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	print("============================================================")
	print("[P1PerfContracts] 开始执行 P0-cleanup & P1 性能契约验收测试...")
	print("============================================================")

	var orphans_start := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	await _test_p0_enemy_spatial_grid_cleanup()
	await _test_p0_audio_lazy_cooldown_and_snapshot()
	await _test_p0_damage_popup_style_cache_reuse()
	await _test_p0_vfx_pool_fifo_and_zero_leak()

	await _test_p1_elemental_fast_paths_and_unpack()
	await _test_p1_object_pool_swap_and_pop_contracts()
	await _test_p1_wind_field_pooling_contracts()
	await _test_p1_hazard_zone_pooling_contracts()
	await _test_p1_enemy_wall_mask_and_soft_separation()
	await _test_p1_debug_overlay_and_hud_immediate_populate()
	await _test_p1_object_pool_external_queue_free_tail()
	await _test_p1_enemy_boss_and_swarm_soft_separation()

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
	print("[P1PerfContracts] 总结: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  FAILED: ", msg)
		quit(1)
	else:
		print("[P1PerfContracts] ALL TESTS PASSED")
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


func _create_host(host_name: String = "P1TestHost") -> Node2D:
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


# ------------------------------------------------------------------------------
# P0-cleanup 1: EnemySpatialGrid 常量与只读引用一致性
# ------------------------------------------------------------------------------

func _test_p0_enemy_spatial_grid_cleanup() -> void:
	print("[P0-Grid] 验证 EnemySpatialGrid 常量与 get_active_enemies_ref() 一致性...")
	var grid := _get_autoload("EnemySpatialGrid")
	_assert(grid != null, "P0-Grid: EnemySpatialGrid 已挂载")
	if grid == null:
		return

	_assert_approx(float(grid.get("CELL_SIZE")), 128.0, 0.001, "P0-Grid: CELL_SIZE == 128.0")
	_assert(int(grid.get("MAX_GRID_CELLS_FAST")) == 16, "P0-Grid: MAX_GRID_CELLS_FAST == 16")

	var host := await _create_host("P0GridHost")
	var swarmer_packed := load(SWARMER_SCENE_PATH) as PackedScene
	var spawned: Array[Node2D] = []
	for i in range(4):
		var e := swarmer_packed.instantiate() as Node2D
		e.global_position = Vector2(float(i) * 160.0, 80.0)
		host.add_child(e)
		e.set_physics_process(false)
		spawned.append(e)
	await physics_frame

	var ref_list: Array[Node2D] = grid.call("get_active_enemies_ref")
	var dup_list: Array[Node2D] = grid.call("get_active_enemies")
	_assert(ref_list.size() == 4 and dup_list.size() == 4, "P0-Grid: get_active_enemies_ref 与副本数量一致 (4)")
	var all_match := true
	for e in spawned:
		if not ref_list.has(e) or not dup_list.has(e):
			all_match = false
	_assert(all_match, "P0-Grid: get_active_enemies_ref 与 get_active_enemies 内容完全一致")

	grid.call("unregister_enemy", spawned[1])
	_assert(ref_list.size() == 3 and not ref_list.has(spawned[1]), "P0-Grid: 注销后 get_active_enemies_ref 同步移除")
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# P0-cleanup 2: AudioManager 惰性冷却 (time_scale = 0.0) 与快照隔离
# ------------------------------------------------------------------------------

func _test_p0_audio_lazy_cooldown_and_snapshot() -> void:
	print("[P0-Audio] 验证 AudioManager 惰性冷却 (time_scale=0.0) 与 get_last_played_sfx 快照隔离...")
	var am := _get_autoload("AudioManager")
	_assert(am != null, "P0-Audio: AudioManager 已挂载")
	if am == null:
		return

	_reset_global_state(true)
	Engine.time_scale = 0.0
	var played_first := bool(am.call("play_sfx", "electro_tick", 1.0, 0.0))
	var blocked_second := bool(am.call("play_sfx", "electro_tick", 1.0, 0.0))
	_assert(played_first, "P0-Audio: 首次 play_sfx(electro_tick) 成功")
	_assert(not blocked_second, "P0-Audio: 冷却期内连续 play_sfx(electro_tick) 被拦截")

	# Engine.time_scale == 0.0 时 unscaled_dt = 0.002 / maxf(0.0, 0.02) = 0.1 > 0.065
	am.call("_process", 0.002)
	var unlocked_after_process := bool(am.call("play_sfx", "electro_tick", 1.0, 0.0))
	_assert(unlocked_after_process, "P0-Audio: time_scale=0.0 下 _process(0.002) 按非缩放时钟解除冷却")

	var blocked_third := bool(am.call("play_sfx", "electro_tick", 1.0, 0.0))
	_assert(not blocked_third, "P0-Audio: 再次触发后重新进入冷却")
	am.call("advance_timers", 0.2)
	var unlocked_after_advance := bool(am.call("play_sfx", "electro_tick", 1.1, 0.0))
	_assert(unlocked_after_advance, "P0-Audio: advance_timers(0.2) 解除冷却")

	var snap := am.call("get_last_played_sfx") as Dictionary
	_assert(str(snap.get("id", "")) == "electro_tick", "P0-Audio: get_last_played_sfx 返回最近音效 id")
	snap["id"] = "tampered_sfx"
	snap["voice_index"] = 999
	var snap2 := am.call("get_last_played_sfx") as Dictionary
	_assert(
		str(snap2.get("id", "")) == "electro_tick" and int(snap2.get("voice_index", -1)) != 999,
		"P0-Audio: get_last_played_sfx 返回独立副本，外部修改不污染内部状态"
	)
	Engine.time_scale = 1.0


# ------------------------------------------------------------------------------
# P0-cleanup 3: DamagePopup 样式缓存跨池复用
# ------------------------------------------------------------------------------

func _test_p0_damage_popup_style_cache_reuse() -> void:
	print("[P0-Popup] 验证 DamagePopup 样式缓存跨池复用与 Label 零重建...")
	var host := await _create_host("P0PopupHost")
	var pool_script := load(OBJECT_POOL_SCRIPT_PATH) as Script
	var popup_script := load(DAMAGE_POPUP_SCRIPT_PATH) as Script
	var pool := pool_script.new() as Node
	pool.name = "ObjectPool"
	host.add_child(pool)
	pool.call("register_pool", "damage_popup", popup_script, 1, host)

	var popup := pool.call("acquire", "damage_popup") as Node2D
	_assert(popup != null, "P0-Popup: 从池中成功获取 DamagePopup")
	if popup == null:
		await _cleanup_host(host)
		return

	# 1. normal
	popup.call("setup", Vector2(100.0, 100.0), 25.0, false, false)
	var label := _find_first_label_child(popup)
	_assert(label != null and label.text == "25", "P0-Popup: normal 模式文本正确")
	_assert(_count_polygon2d_children(popup) == 0, "P0-Popup: normal 模式无 Polygon2D")

	# 2. lightning
	popup.call("setup", Vector2(100.0, 100.0), 60.0, true, false)
	_assert(_find_first_label_child(popup) == label and label.text == "60", "P0-Popup: lightning 模式复用同一 Label 并更新文本")
	_assert(label.get_theme_font_size("font_size") == 22, "P0-Popup: lightning 模式字号更新为 22")
	_assert(_count_polygon2d_children(popup) == 0, "P0-Popup: lightning 模式无 Polygon2D")

	# 3. lunar_nocrit
	popup.call("setup_lunar", Vector2(100.0, 100.0), 90.0, false)
	_assert(_find_first_label_child(popup) == label and label.text == "90", "P0-Popup: lunar_nocrit 复用同一 Label")
	_assert_approx(popup.rotation_degrees, -7.0, 0.1, "P0-Popup: lunar_nocrit 倾斜 -7°")
	_assert(label.get_theme_font_size("font_size") == 19, "P0-Popup: lunar_nocrit 字号更新为 19")
	_assert(_count_polygon2d_children(popup) == 0, "P0-Popup: lunar_nocrit 无 Polygon2D")

	# 4. lunar_crit
	popup.call("setup_lunar", Vector2(100.0, 100.0), 180.0, true)
	_assert(_find_first_label_child(popup) == label and label.text == "180 ✦", "P0-Popup: lunar_crit 复用同一 Label 并含暴击星号")
	_assert(label.get_theme_font_size("font_size") == 24, "P0-Popup: lunar_crit 字号更新为 24")
	_assert(_count_polygon2d_children(popup) == 1, "P0-Popup: lunar_crit 生成 1 个星芒 Polygon2D")

	# 5. reaction
	popup.call("setup_reaction", Vector2(100.0, 100.0), "超载", Color(1.0, 0.45, 0.2, 1.0))
	await process_frame
	_assert(_find_first_label_child(popup) == label and label.text == "超载", "P0-Popup: reaction 模式复用同一 Label")
	_assert_approx(popup.rotation_degrees, 0.0, 0.01, "P0-Popup: reaction 模式恢复 0° 旋转")
	_assert(label.get_theme_font_size("font_size") == 15, "P0-Popup: reaction 模式字号更新为 15")
	_assert(_count_polygon2d_children(popup) == 0, "P0-Popup: reaction 模式清理 Polygon2D (0)")

	# 6. release + re-acquire
	pool.call("release", "damage_popup", popup)
	var popup_re := pool.call("acquire", "damage_popup") as Node2D
	_assert(popup_re == popup, "P0-Popup: 释放后再获取命中同一实例")
	popup_re.call("setup", Vector2(120.0, 120.0), 42.0, false, false)
	_assert(_find_first_label_child(popup_re) == label and label.text == "42", "P0-Popup: 跨池复用后仍保留同一 Label 且文本样式正常")
	_assert(_count_polygon2d_children(popup_re) == 0, "P0-Popup: 跨池复用后无残留 Polygon2D")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# P0-cleanup 4: VfxPoolOps / VFXManager FIFO 淘汰与零泄漏归池
# ------------------------------------------------------------------------------

func _test_p0_vfx_pool_fifo_and_zero_leak() -> void:
	print("[P0-VFX] 验证 VFXManager / VfxPoolOps FIFO 淘汰、_vfx_in_idle 与 clear_all_active...")
	var vfx := _get_autoload("VFXManager")
	_assert(vfx != null, "P0-VFX: VFXManager 已挂载")
	if vfx == null:
		return

	var host := await _create_host("P0VfxHost")
	var max_decals := int(vfx.get("MAX_DECALS"))
	for i in range(max_decals):
		vfx.call("spawn_scorch_decal", Vector2(float(i) * 10.0, 0.0), 20.0, Color.CYAN, 1.0)

	var active_decals := vfx.get("_active_decals") as Array
	var oldest_ref: Node2D = active_decals[0] as Node2D
	_assert(active_decals.size() == max_decals, "P0-VFX: 达到 MAX_DECALS (%d) 上限" % max_decals)
	_assert(not bool(oldest_ref.get("_vfx_in_idle")), "P0-VFX: 活跃节点 _vfx_in_idle == false")

	# 触发 FIFO 溢出淘汰：应直接原地复用最旧节点并移至队尾
	vfx.call("spawn_scorch_decal", Vector2(999.0, 0.0), 24.0, Color.MAGENTA, 1.0)
	_assert(active_decals.size() == max_decals, "P0-VFX: 溢出后活跃数量维持 MAX_DECALS (%d)" % max_decals)
	_assert(active_decals[active_decals.size() - 1] == oldest_ref, "P0-VFX: FIFO 淘汰复用最旧节点至队尾")
	_assert(not bool(oldest_ref.get("_vfx_in_idle")), "P0-VFX: 原地复用后 _vfx_in_idle == false")

	vfx.call("clear_all_active")
	var idle_pool := vfx.get("_idle_pool") as Node2D
	var idle_decals := vfx.get("_idle_decals") as Array
	var stats := vfx.call("get_debug_stats") as Dictionary
	_assert(int(stats.get("active_fx", -1)) == 0, "P0-VFX: clear_all_active 后 active_fx == 0")
	_assert(active_decals.is_empty() and idle_decals.size() == max_decals, "P0-VFX: 全部活跃 Decal 回收至 _idle_decals")
	_assert(
		bool(oldest_ref.get("_vfx_in_idle")) and oldest_ref.get_parent() == idle_pool and not oldest_ref.visible,
		"P0-VFX: 回收节点 _vfx_in_idle==true、挂载于 _idle_pool 且不可见"
	)

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# P1-1: ElementalComponent fast paths & unpack_infused_element
# ------------------------------------------------------------------------------

func _test_p1_elemental_fast_paths_and_unpack() -> void:
	print("[P1-Elem] 验证 apply_element_fast / apply_element_direct_fast / unpack_infused_element...")
	var host := await _create_host("P1ElemHost")
	var eb := _get_autoload("EventBus")
	var test_enemy_packed := load(TEST_ENEMY_SCENE_PATH) as PackedScene
	var elem_script := load("res://components/ElementalComponent.gd") as Script

	var target := test_enemy_packed.instantiate() as Node2D
	target.global_position = Vector2(300.0, 200.0)
	host.add_child(target)
	await physics_frame

	var ec := target.get_node("ElementalComponent") as Node
	var hc := target.get_node("HealthComponent") as Node
	hc.set("max_health", 99999.0)
	hc.set("current_health", 99999.0)

	var orphans_before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# 1. ICD 拦截返回 -1 且 unpack 为 NONE
	var first_fast := int(ec.call("apply_element_fast", ELEM.PYRO, 1.0, "icd_src_p1", false))
	var blocked_fast := int(ec.call("apply_element_fast", ELEM.PYRO, 1.0, "icd_src_p1", false))
	_assert(first_fast >= 0, "P1-Elem: 首次 apply_element_fast 返回 >= 0 (ret=%d)" % first_fast)
	_assert(blocked_fast == -1, "P1-Elem: ICD 拦截返回 -1 (ret=%d)" % blocked_fast)
	_assert(int(elem_script.call("unpack_infused_element", -1)) == ELEM.NONE, "P1-Elem: unpack_infused_element(-1) == NONE")

	# 2. 扩散优先级 PYRO > HYDRO > ELECTRO > CRYO
	ec.call("reset_for_pool")
	ec.call("set_or_refresh_aura", ELEM.HYDRO, 1.0)
	ec.call("set_or_refresh_aura", ELEM.PYRO, 1.0)
	var swirl_pyro := int(ec.call("apply_element_fast", ELEM.ANEMO, 2.0, "swirl_p1", true))
	_assert(swirl_pyro >= 0 and int(elem_script.call("unpack_infused_element", swirl_pyro)) == ELEM.PYRO, "P1-Elem: 火水共存扩散优先染色 PYRO")

	ec.call("reset_for_pool")
	ec.call("set_or_refresh_aura", ELEM.ELECTRO, 1.0)
	ec.call("set_or_refresh_aura", ELEM.HYDRO, 1.0)
	var swirl_hydro := int(ec.call("apply_element_fast", ELEM.ANEMO, 2.0, "swirl_p1", true))
	_assert(swirl_hydro >= 0 and int(elem_script.call("unpack_infused_element", swirl_hydro)) == ELEM.HYDRO, "P1-Elem: 水雷共存扩散优先染色 HYDRO")

	ec.call("reset_for_pool")
	ec.call("set_or_refresh_aura", ELEM.CRYO, 1.0)
	ec.call("set_or_refresh_aura", ELEM.ELECTRO, 1.0)
	var swirl_electro := int(ec.call("apply_element_direct_fast", ELEM.ANEMO, 2.0, true))
	_assert(swirl_electro >= 0 and int(elem_script.call("unpack_infused_element", swirl_electro)) == ELEM.ELECTRO, "P1-Elem: 雷冰扩散优先染色 ELECTRO")

	ec.call("reset_for_pool")
	ec.call("set_or_refresh_aura", ELEM.CRYO, 1.0)
	var swirl_cryo := int(ec.call("apply_element_direct_fast", ELEM.ANEMO, 2.0, true))
	_assert(swirl_cryo >= 0 and int(elem_script.call("unpack_infused_element", swirl_cryo)) == ELEM.CRYO, "P1-Elem: 单冰扩散染色 CRYO")

	ec.call("reset_for_pool")
	var swirl_none := int(ec.call("apply_element_direct_fast", ELEM.ANEMO, 2.0, true))
	_assert(swirl_none == -1, "P1-Elem: 无底元素时风扩散返回 -1")

	# 3. 反应一致性：overload / superconduct / vaporize
	var fired_reactions: Array[String] = []
	var on_react := func(_pos: Vector2, rid: String, _dname: String, _col: Color, _tgt: Node) -> void:
		fired_reactions.append(rid)
	eb.connect("reaction_triggered", on_react)

	ec.call("reset_for_pool")
	ec.call("set_or_refresh_aura", ELEM.PYRO, 1.0)
	var r_overload := int(ec.call("apply_element_direct_fast", ELEM.ELECTRO, 1.0))
	_assert(r_overload >= 0 and fired_reactions.has("overload"), "P1-Elem: fast path 正常触发 overload")

	fired_reactions.clear()
	ec.call("reset_for_pool")
	ec.call("set_or_refresh_aura", ELEM.CRYO, 1.0)
	var r_superconduct := int(ec.call("apply_element_direct_fast", ELEM.ELECTRO, 1.0))
	_assert(r_superconduct >= 0 and fired_reactions.has("superconduct"), "P1-Elem: fast path 正常触发 superconduct")

	fired_reactions.clear()
	ec.call("reset_for_pool")
	ec.call("set_or_refresh_aura", ELEM.HYDRO, 1.0)
	var r_vaporize := int(ec.call("apply_element_direct_fast", ELEM.PYRO, 1.0))
	_assert(r_vaporize >= 0 and fired_reactions.has("vaporize"), "P1-Elem: fast path 正常触发 vaporize")

	eb.disconnect("reaction_triggered", on_react)

	var orphans_after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_assert(orphans_after <= orphans_before, "P1-Elem: fast path 全程零孤儿节点产生")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# P1-2: ObjectPool swap-and-pop 乱序归还与元数据契约
# ------------------------------------------------------------------------------

func _test_p1_object_pool_swap_and_pop_contracts() -> void:
	print("[P1-Pool] 验证 ObjectPool has_pool、乱序 release swap-and-pop 与 _pool_is_pooled 精确性...")
	var host := await _create_host("P1PoolHost")
	var pool_script := load(OBJECT_POOL_SCRIPT_PATH) as Script
	var pool := pool_script.new() as Node
	pool.name = "ObjectPool"
	host.add_child(pool)

	_assert(not bool(pool.call("has_pool", "swap_test")), "P1-Pool: 注册前 has_pool == false")
	pool.call("register_pool", "swap_test", DAMAGE_POPUP_SCRIPT_PATH, 2, host)
	_assert(bool(pool.call("has_pool", "swap_test")), "P1-Pool: 注册后 has_pool == true")

	var n0 := pool.call("acquire", "swap_test") as Node
	var n1 := pool.call("acquire", "swap_test") as Node
	var n2 := pool.call("acquire", "swap_test") as Node
	var n3 := pool.call("acquire", "swap_test") as Node

	var s_acq := (pool.call("get_stats") as Dictionary)["by_key"]["swap_test"] as Dictionary
	_assert(
		int(s_acq["active"]) == 4 and int(s_acq["pooled"]) == 0 and int(s_acq["hits"]) == 2 and int(s_acq["misses"]) == 2,
		"P1-Pool: acquire 4 次 (2 prewarm hits + 2 misses) 统计准确"
	)

	# 乱序归还：n1 (index 1) -> n0 (index 0) -> n3 (tail) -> 重复归还 n1
	pool.call("release", "swap_test", n1)
	pool.call("release", "swap_test", n0)
	pool.call("release", "swap_test", n3)
	pool.call("release", "swap_test", n1) # 重复 release 应被忽略

	var s_rel := (pool.call("get_stats") as Dictionary)["by_key"]["swap_test"] as Dictionary
	_assert(
		int(s_rel["active"]) == 1 and int(s_rel["pooled"]) == 3,
		"P1-Pool: 乱序 release 与重复 release 保护后 active=1, pooled=3 (actual=%s)" % [str(s_rel)]
	)
	_assert(
		bool(n0.get_meta("_pool_is_pooled", false))
		and bool(n1.get_meta("_pool_is_pooled", false))
		and not bool(n2.get_meta("_pool_is_pooled", true))
		and bool(n3.get_meta("_pool_is_pooled", false)),
		"P1-Pool: _pool_is_pooled 元数据精确区分已入池与活跃节点"
	)

	var re_a := pool.call("acquire", "swap_test") as Node
	_assert(not bool(re_a.get_meta("_pool_is_pooled", true)), "P1-Pool: 再次 acquire 后 _pool_is_pooled == false")
	var s_re := (pool.call("get_stats") as Dictionary)["by_key"]["swap_test"] as Dictionary
	_assert(int(s_re["hits"]) == 3 and int(s_re["active"]) == 2 and int(s_re["pooled"]) == 2, "P1-Pool: 复用归还实例后 hits/active/pooled 精确")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# P1-3: WindField 池化、_base_vortex_radius 保持与到期回池
# ------------------------------------------------------------------------------

func _test_p1_wind_field_pooling_contracts() -> void:
	print("[P1-Wind] 验证 WindField 池化复用、_base_vortex_radius 保持 1.4x 缩放与到期自动归池...")
	var host := await _create_host("P1WindHost")
	var gm := _get_autoload("GameManager")
	var pool_script := load(OBJECT_POOL_SCRIPT_PATH) as Script
	var wind_packed := load(WIND_FIELD_SCENE_PATH) as PackedScene
	var pool := pool_script.new() as Node
	pool.name = "ObjectPool"
	host.add_child(pool)
	pool.call("register_pool", "wind_field", wind_packed, 1, host)

	var wf := pool.call("acquire", "wind_field") as Node2D
	_assert(wf != null, "P1-Wind: 从对象池获取 WindField 成功")
	wf.call("setup", Vector2.ZERO, Vector2.RIGHT, 80.0)
	var base_r := float(wf.get("_base_vortex_radius"))
	_assert(base_r > 0.0, "P1-Wind: _base_vortex_radius 已记录 (>0)")
	_assert_approx(float(wf.get("vortex_radius")), base_r, 0.01, "P1-Wind: 无双风旋升级时 vortex_radius == _base_vortex_radius")

	pool.call("release", "wind_field", wf)
	_assert(not wf.is_in_group("wind_fields"), "P1-Wind: release 后移出 wind_fields 组")
	_assert_approx(float(wf.get("vortex_radius")), base_r, 0.01, "P1-Wind: release 后恢复基础半径")

	var upg_script := load("res://resources/scripts/UpgradeData.gd") as Script
	var upg := upg_script.new() as Resource
	upg.set("id", "wind_twin_vortex")
	gm.call("apply_upgrade", upg)

	var wf2 := pool.call("acquire", "wind_field") as Node2D
	_assert(wf2 == wf, "P1-Wind: 再次 acquire 命中同一池化 WindField")
	wf2.call("setup", Vector2(20.0, 20.0), Vector2.RIGHT, 40.0)
	_assert_approx(float(wf2.get("_base_vortex_radius")), base_r, 0.01, "P1-Wind: _base_vortex_radius 保持原值不被累乘")
	_assert_approx(float(wf2.get("vortex_radius")), base_r * 1.4, 0.05, "P1-Wind: wind_twin_vortex 升级后严格为 1.4x 缩放")

	# 步进至行进 + 驻留到期，验证自动回池而非 queue_free()
	for _i in range(15):
		if bool(wf2.get_meta("_pool_is_pooled", false)):
			break
		wf2.call("_physics_process", 0.08)

	var stats := (pool.call("get_stats") as Dictionary)["by_key"]["wind_field"] as Dictionary
	_assert(
		is_instance_valid(wf2) and not wf2.is_queued_for_deletion()
		and bool(wf2.get_meta("_pool_is_pooled", false))
		and int(stats["active"]) == 0 and int(stats["pooled"]) == 1,
		"P1-Wind: 到期后自动归池而非 queue_free()"
	)

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# P1-4: ElementalHazardZone 预热抑制、跨类型活切换与到期归池
# ------------------------------------------------------------------------------

func _test_p1_hazard_zone_pooling_contracts() -> void:
	print("[P1-Hazard] 验证 ElementalHazardZone 预热抑制 _ready()、三态切换与到期归池...")
	var host := await _create_host("P1HazardHost")
	var test_enemy_packed := load(TEST_ENEMY_SCENE_PATH) as PackedScene
	var dummy := test_enemy_packed.instantiate() as Node2D
	dummy.global_position = Vector2.ZERO
	host.add_child(dummy)
	await physics_frame

	var hc := dummy.get_node("HealthComponent") as Node
	var hp_before := float(hc.get("current_health"))

	var pool_script := load(OBJECT_POOL_SCRIPT_PATH) as Script
	var hz_packed := load(HAZARD_ZONE_SCENE_PATH) as PackedScene
	var pool := pool_script.new() as Node
	pool.name = "ObjectPool"
	host.add_child(pool)
	pool.call("register_pool", "hazard_zone", hz_packed, 1, host)

	_assert_approx(float(hc.get("current_health")), hp_before, 0.01, "P1-Hazard: 预热入池期间 _ready() 不提前触发伤害 tick")
	_assert(get_nodes_in_group("hazard_zones").is_empty(), "P1-Hazard: 预热入池期间不在 hazard_zones 组内")

	var hz := pool.call("acquire", "hazard_zone") as Node2D
	_assert(hz != null, "P1-Hazard: acquire ElementalHazardZone 成功")

	# FIRE_FIELD -> WATER_PUDDLE -> TORNADO -> FIRE_FIELD 活切换
	hz.call("setup", "FIRE_FIELD", 120.0, 0.5)
	var shader_rect := hz.get("_shader_rect") as ColorRect
	_assert(hz.get("zone_type") == "FIRE_FIELD" and hz.z_index == 4 and shader_rect != null and shader_rect.visible, "P1-Hazard: FIRE_FIELD 视觉状态正确")
	hz.call("_process", 0.05)

	hz.call("setup", "WATER_PUDDLE", 130.0, 0.5)
	_assert(hz.get("zone_type") == "WATER_PUDDLE" and hz.z_index == 4 and shader_rect != null and shader_rect.visible, "P1-Hazard: 切为 WATER_PUDDLE 状态正确")
	hz.call("_process", 0.05)

	hz.call("setup", "TORNADO", 140.0, 0.4)
	_assert(hz.get("zone_type") == "TORNADO" and hz.z_index == 12 and shader_rect != null and not shader_rect.visible, "P1-Hazard: 切为 TORNADO 状态与隐藏 shader_rect 正确")
	hz.call("_process", 0.05)

	hz.call("setup", "FIRE_FIELD", 110.0, 0.35)
	_assert(hz.get("zone_type") == "FIRE_FIELD" and hz.z_index == 4 and shader_rect != null and shader_rect.visible, "P1-Hazard: 切回 FIRE_FIELD 状态正确")

	# 步进到期自动回池
	for _i in range(10):
		if bool(hz.get_meta("_pool_is_pooled", false)):
			break
		hz.call("_process", 0.08)

	var stats := (pool.call("get_stats") as Dictionary)["by_key"]["hazard_zone"] as Dictionary
	_assert(
		is_instance_valid(hz) and not hz.is_queued_for_deletion()
		and bool(hz.get_meta("_pool_is_pooled", false))
		and not hz.is_in_group("hazard_zones")
		and int(stats["active"]) == 0 and int(stats["pooled"]) == 1,
		"P1-Hazard: 到期后干净归池且移出 hazard_zones"
	)

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# P1-5: BaseEnemy wall-only collision_mask & SpatialGrid 软分离
# ------------------------------------------------------------------------------

func _test_p1_enemy_wall_mask_and_soft_separation() -> void:
	print("[P1-Enemy] 验证 BaseEnemy collision_mask==1 与 SpatialGrid 软分离 (dummy 静止)...")
	var host := await _create_host("P1EnemyHost")
	var swarmer_packed := load(SWARMER_SCENE_PATH) as PackedScene
	var test_enemy_packed := load(TEST_ENEMY_SCENE_PATH) as PackedScene

	var e1 := swarmer_packed.instantiate() as CharacterBody2D
	var e2 := swarmer_packed.instantiate() as CharacterBody2D
	var overlap_pos := Vector2(200.0, 200.0)
	e1.global_position = overlap_pos
	e2.global_position = overlap_pos
	host.add_child(e1)
	host.add_child(e2)
	e1.set_physics_process(false)
	e2.set_physics_process(false)
	await physics_frame

	_assert(e1.collision_mask == 1 and e2.collision_mask == 1, "P1-Enemy: BaseEnemy collision_mask == 1 (仅碰撞墙壁)")

	for _step in range(4):
		e1.call("apply_movement_and_knockback", Vector2.ZERO)
		e2.call("apply_movement_and_knockback", Vector2.ZERO)
		await physics_frame

	var sep_dist := e1.global_position.distance_to(e2.global_position)
	_assert(sep_dist > 1.0, "P1-Enemy: 重叠非木桩敌人通过 SpatialGrid 软分离推开 (dist=%.2f)" % sep_dist)

	var dummy_pos := Vector2(500.0, 200.0)
	var dummy := swarmer_packed.instantiate() as CharacterBody2D
	dummy.set("is_dummy", true)
	dummy.global_position = dummy_pos
	var blocker := swarmer_packed.instantiate() as CharacterBody2D
	blocker.global_position = dummy_pos
	host.add_child(dummy)
	host.add_child(blocker)
	dummy.set_physics_process(false)
	blocker.set_physics_process(false)
	await physics_frame

	dummy.call("apply_movement_and_knockback", Vector2.ZERO)
	_assert(dummy.velocity == Vector2.ZERO, "P1-Enemy: is_dummy 敌人不应用软分离速度")
	_assert(dummy.global_position.distance_to(dummy_pos) < 0.01, "P1-Enemy: is_dummy 敌人保持静止不动")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# P1-6: DebugOverlay & HUD F3 切换同帧即时刷新
# ------------------------------------------------------------------------------

func _test_p1_debug_overlay_and_hud_immediate_populate() -> void:
	print("[P1-DebugUI] 验证 DebugOverlay 与 HUD F3 显隐切换同帧即时填充数据...")
	var host := await _create_host("P1DebugUIHost")
	var pool_script := load(OBJECT_POOL_SCRIPT_PATH) as Script
	var pool := pool_script.new() as Node
	pool.name = "ObjectPool"
	host.add_child(pool)

	# 1. DebugOverlay.toggle_debug() 同帧立即填充 "VFX池 -> FX:"
	var overlay_script := load(DEBUG_OVERLAY_SCRIPT_PATH) as Script
	var overlay := overlay_script.new() as CanvasLayer
	host.add_child(overlay)
	await process_frame

	var ov_panel := overlay.get("_panel") as Control
	var ov_label := overlay.get("_info_label") as Label
	_assert(ov_panel != null and ov_label != null, "P1-DebugUI: DebugOverlay 面板与标签就绪")
	if ov_panel != null and ov_label != null:
		ov_panel.visible = false
		ov_label.text = ""
		overlay.call("toggle_debug")
		_assert(ov_panel.visible, "P1-DebugUI: DebugOverlay.toggle_debug() 使面板立即变为可见")
		_assert(ov_label.text.contains("VFX池 -> FX:"), "P1-DebugUI: DebugOverlay 同帧立即填充 'VFX池 -> FX:'")

	# 2. HUD F3 toggle_debug 同帧立即填充 "ObjectPool ->" 与 "VFX池 -> FX:"
	var hud_packed := load(HUD_SCENE_PATH) as PackedScene
	var hud := hud_packed.instantiate() as CanvasLayer
	host.add_child(hud)
	await process_frame

	var hud_panel := hud.get("_debug_panel") as Control
	var hud_label := hud.get("_debug_label") as Label
	_assert(hud_panel != null and not hud_panel.visible, "P1-DebugUI: HUD 调试面板初始不可见")
	if hud_panel != null and hud_label != null:
		hud_label.text = ""
		var ev := InputEventAction.new()
		ev.action = "toggle_debug"
		ev.pressed = true
		hud.call("_input", ev)
		_assert(hud_panel.visible, "P1-DebugUI: HUD 响应 toggle_debug 立即显示调试面板")
		_assert(
			hud_label.text.contains("ObjectPool ->") and hud_label.text.contains("VFX池 -> FX:"),
			"P1-DebugUI: HUD 调试面板同帧立即填充 'ObjectPool ->' 与 'VFX池 -> FX:'"
		)

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# Gate 2 回归 1: ObjectPool 尾部活跃节点外部 queue_free() 后的乱序归还与统计契约
# ------------------------------------------------------------------------------

func _test_p1_object_pool_external_queue_free_tail() -> void:
	print("[P1-PoolFree] 验证 ObjectPool 尾部活跃节点外部 queue_free() 后的乱序 release / release_all...")
	var host := await _create_host("P1PoolFreeHost")
	var pool_script := load(OBJECT_POOL_SCRIPT_PATH) as Script
	var proj_packed := load("res://scenes/enemies/EnemyProjectile.tscn") as PackedScene
	var pool := pool_script.new() as Node
	pool.name = "ObjectPool"
	host.add_child(pool)
	pool.call("register_pool", "proj", proj_packed, 0, host)

	var items: Array[Node] = []
	for _i in range(10):
		items.append(pool.call("acquire", "proj") as Node)

	# 外部 queue_free() 尾节点 items[9] 并等待其真实释放
	items[9].queue_free()
	await process_frame
	_assert(not is_instance_valid(items[9]), "P1-PoolFree: 尾部活跃节点 items[9] 已真实释放")

	# 跨帧乱序 release 早期节点
	pool.call("release", "proj", items[0])
	await process_frame
	pool.call("release", "proj", items[3])
	await process_frame
	pool.call("release", "proj", items[6])
	await process_frame

	var s_mid := (pool.call("get_stats") as Dictionary)["by_key"]["proj"] as Dictionary
	_assert(
		int(s_mid["active"]) == 6 and int(s_mid["pooled"]) == 3,
		"P1-PoolFree: 尾节点外部释放后乱序归还 3 个节点 (expected active=6, pooled=3, got=%s)" % [str(s_mid)]
	)

	# 归还剩余有效节点
	for idx in [1, 2, 4, 5, 7, 8]:
		pool.call("release", "proj", items[idx])
		await process_frame

	var s_all := (pool.call("get_stats") as Dictionary)["by_key"]["proj"] as Dictionary
	_assert(
		int(s_all["active"]) == 0 and int(s_all["pooled"]) == 9,
		"P1-PoolFree: 其余 9 个有效节点全部归还后 active=0, pooled=9 (got=%s)" % [str(s_all)]
	)

	# 再次 acquire 并外部释放，随后验证 release_all() 不崩溃
	var extra := pool.call("acquire", "proj") as Node
	var keep := pool.call("acquire", "proj") as Node
	keep.queue_free()
	await process_frame
	pool.call("release_all", "proj")
	await process_frame
	var s_after_rel_all := (pool.call("get_stats") as Dictionary)["by_key"]["proj"] as Dictionary
	_assert(
		is_instance_valid(extra) and int(s_after_rel_all["active"]) == 0 and int(s_after_rel_all["pooled"]) == 8,
		"P1-PoolFree: 含已释放节点时 release_all() 不中断且正确回收有效节点 (got=%s)" % [str(s_after_rel_all)]
	)

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# Gate 2 回归 2: BaseEnemy 密集集群 + BossResonantCore + 墙壁边界软分离契约
# ------------------------------------------------------------------------------

func _test_p1_enemy_boss_and_swarm_soft_separation() -> void:
	print("[P1-SwarmSep] 验证 30 只 Swarmer + BossResonantCore 临墙集群 30 帧软分离...")
	var host := await _create_host("P1SwarmSepHost")
	var swarmer_packed := load(SWARMER_SCENE_PATH) as PackedScene
	var boss_packed := load("res://scenes/enemies/BossResonantCore.tscn") as PackedScene

	var walls := StaticBody2D.new()
	walls.collision_layer = 1
	walls.collision_mask = 0
	host.add_child(walls)
	var wall_col := CollisionShape2D.new()
	var wall_shape := RectangleShape2D.new()
	wall_shape.size = Vector2(40.0, 800.0)
	wall_col.shape = wall_shape
	wall_col.position = Vector2(240.0, 0.0) # 左墙面 x = 220.0
	walls.add_child(wall_col)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var cluster_pos := Vector2(150.0, 0.0)
	var swarmers: Array[CharacterBody2D] = []
	for _i in range(30):
		var s := swarmer_packed.instantiate() as CharacterBody2D
		s.global_position = cluster_pos + Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0))
		host.add_child(s)
		s.set_physics_process(false)
		swarmers.append(s)

	var boss := boss_packed.instantiate() as CharacterBody2D
	boss.global_position = cluster_pos
	host.add_child(boss)
	boss.set_physics_process(false)
	var sm := boss.get_node_or_null("StateMachine")
	if sm != null:
		sm.set_physics_process(false)

	var dummy := swarmer_packed.instantiate() as CharacterBody2D
	dummy.set("is_dummy", true)
	dummy.global_position = cluster_pos
	host.add_child(dummy)
	dummy.set_physics_process(false)

	await physics_frame

	for _step in range(30):
		for s in swarmers:
			s.call("apply_movement_and_knockback", Vector2.ZERO)
		boss.call("apply_movement_and_knockback", Vector2.ZERO)
		dummy.call("apply_movement_and_knockback", Vector2.ZERO)
		await physics_frame

	var min_boss_dist := INF
	var stuck_on_boss := 0
	var wall_clips := 0
	for s in swarmers:
		var d := s.global_position.distance_to(boss.global_position)
		min_boss_dist = minf(min_boss_dist, d)
		if d < 10.0:
			stuck_on_boss += 1
		var r := float(s.get("hit_radius"))
		if s.global_position.x > 220.0 - r + 2.0:
			wall_clips += 1

	var min_pair_dist := INF
	var overlapping_pairs := 0
	for i in range(swarmers.size()):
		for j in range(i + 1, swarmers.size()):
			var pd := swarmers[i].global_position.distance_to(swarmers[j].global_position)
			min_pair_dist = minf(min_pair_dist, pd)
			if pd < 5.0:
				overlapping_pairs += 1

	_assert(
		stuck_on_boss == 0 and min_boss_dist > 20.0,
		"P1-SwarmSep: 30 只 Swarmer 与 BossResonantCore 分离，不内嵌卡死 (min_boss_dist=%.2f, stuck=%d)" % [min_boss_dist, stuck_on_boss]
	)
	_assert(
		overlapping_pairs == 0 and min_pair_dist > 5.0,
		"P1-SwarmSep: 30 只 Swarmer 彼此充分分离 (min_pair_dist=%.2f, overlapping_pairs=%d)" % [min_pair_dist, overlapping_pairs]
	)
	_assert(wall_clips == 0, "P1-SwarmSep: 无敌人穿透 StaticBody2D 墙壁 (wall_clips=%d)" % wall_clips)
	_assert(dummy.global_position.distance_to(cluster_pos) < 0.01, "P1-SwarmSep: is_dummy 敌人不产生漂移")

	await _cleanup_host(host)
