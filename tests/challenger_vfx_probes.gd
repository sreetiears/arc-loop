extends SceneTree
## Gate 2 Empirical Challenger Probes & Regression Tests for P1 - P5 VFX Optimization
## Run strictly serially:
## d:\pr_g\fresh\anliqun\game\tools\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path "d:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/challenger_vfx_probes.gd

const STEP_DT: float = 0.05

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	print("============================================================")
	print("[ChallengerVfxProbes] Running Gate 2 P1-P5 empirical probes...")
	print("============================================================")

	await _probe_1_mid_flight_scene_destruction_and_pool_recovery()
	await _probe_2_mixed_ring_buffer_eviction_and_vignette_clamping()
	await _probe_3_pause_draft_timer_freeze_vs_result_cleanup()
	await _probe_4_enemy_pool_bounce_and_immediate_death_release()
	await _probe_5_arc_rope_fifo_shift_and_superconduct_gap_edge()
	await _probe_6_concurrent_rope_and_perfect_zones_budget_starvation()
	await _probe_7_isolated_lightning_zone_and_stage1_arena_sandbox()
	await _probe_8_pylon_bridge_endpoint_invalidation_and_recipe_switch()
	await _probe_9_hazard_zone_add_child_before_setup_and_switching()
	await _probe_10_p3_p4_budget_saturation_and_pool_release()
	await _probe_11_lethal_hit_aim_locked_and_boss_pool_invariants()
	await _probe_12_elemental_pylon_ult_flash_vs_cooldown()
	await _probe_13_lunar_storm_cloud_crit_glow_and_free_cleanup()
	await _probe_14_p5_boss_projectile_120hz_60hz_and_distant_pool_recycle()
	await _probe_15_p5_multi_room_transitions_and_ambient_leaks()
	await _probe_16_p5_room_portal_edge_cases_and_fallback()
	await _probe_17_p5_vfx_peak_overflow_external_sync_and_f3_toggles()

	await _cleanup_scene()
	_reset_all(true)

	print("============================================================")
	print("[ChallengerVfxProbes] Summary: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  [FAIL] ", msg)
		quit(1)
	else:
		print("[ChallengerVfxProbes] ALL PROBES PASSED")
		quit(0)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		var msg := "%s%s" % [label, (" -> " + detail) if not detail.is_empty() else ""]
		_failures.append(msg)
		printerr("[FAIL] ", msg)


func _gm() -> Node:
	return root.get_node_or_null("GameManager")


func _eb() -> Node:
	return root.get_node_or_null("EventBus")


func _vfx() -> Node:
	return root.get_node_or_null("VFXManager")


func _reset_all(reset_upgrades: bool = true) -> void:
	Engine.time_scale = 1.0
	paused = false
	var gm := _gm()
	if gm != null:
		gm.set("is_paused", false)
		gm.set("god_mode", false)
		gm.set("_slowmo_active", false)
		gm.set("_slowmo_scale", 1.0)
		gm.set("_hitstop_active", false)
		gm.set("_hitstop_token", int(gm.get("_hitstop_token")) + 1)
		if reset_upgrades:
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
		gm.call("set_game_state", 1)
	var am := root.get_node_or_null("AudioManager")
	if am != null and am.has_method("reset_state"):
		am.call("reset_state", true)
	var vfx := _vfx()
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")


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


func _cleanup_scene() -> void:
	for act in [
		"move_up", "move_down", "move_left", "move_right",
		"rope_hold", "dash", "wind_skill", "pause_game",
		"mute_audio", "ui_confirm"
	]:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			_send_action(act, false)
	var vfx := _vfx()
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")
	if current_scene != null and is_instance_valid(current_scene):
		var s := current_scene
		current_scene = null
		s.queue_free()
	await physics_frame
	await process_frame
	_reset_all(true)


func _create_host(host_name: String = "ChallengerVfxHost") -> Node2D:
	await _cleanup_scene()
	var host := Node2D.new()
	host.name = host_name
	root.add_child(host)
	current_scene = host
	return host


func _wait_scene(frames: int = 4) -> void:
	for _i in range(frames):
		await process_frame
	await physics_frame


static func _has_script_method(scr: Script, method_name: String) -> bool:
	for m in scr.get_script_method_list():
		if str(m.get("name", "")) == method_name:
			return true
	return false


func _collect(n: Node, out: Array[Node]) -> void:
	if n == null or not is_instance_valid(n) or n.is_queued_for_deletion():
		return
	if n.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	if paused and n.process_mode != Node.PROCESS_MODE_ALWAYS and not n.can_process():
		return
	out.append(n)
	for c in n.get_children():
		_collect(c, out)


func _step_node(node: Node, total_sec: float, dt: float = STEP_DT) -> void:
	if node == null or not is_instance_valid(node):
		return
	var steps := maxi(1, int(ceil(total_sec / dt)))
	var s_dt := total_sec / float(steps)
	for _i in range(steps):
		var list: Array[Node] = []
		_collect(node, list)
		for n in list:
			if not is_instance_valid(n) or n.is_queued_for_deletion():
				continue
			if n.process_mode == Node.PROCESS_MODE_DISABLED:
				continue
			if paused and n.process_mode != Node.PROCESS_MODE_ALWAYS:
				continue
			var scr := n.get_script() as Script
			if scr != null:
				if _has_script_method(scr, "_process"):
					n.call("_process", s_dt)
				if _has_script_method(scr, "_physics_process"):
					n.call("_physics_process", s_dt)


func _make_loop_polygon(center: Vector2, radius: float = 90.0, sides: int = 8) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for i in range(sides):
		var ang := TAU * float(i) / float(sides)
		poly.append(center + Vector2(cos(ang), sin(ang)) * radius)
	return poly


# ------------------------------------------------------------------------------
# Probe 1: Mid-flight Scene Destruction & Pool Recovery
# ------------------------------------------------------------------------------
func _probe_1_mid_flight_scene_destruction_and_pool_recovery() -> void:
	print("[Probe 1] Mid-flight Scene Destruction & Pool Recovery...")
	var vfx := _vfx()
	var eb := _eb()
	_check(vfx != null and eb != null, "VFX-P1-setup: VFXManager & EventBus present")
	if vfx == null or eb == null:
		return

	var host1 := await _create_host("Probe1Host1")

	# Pre-populate idle pool partially by spawning and stepping one burst/dash cycle
	vfx.call("spawn_burst_ring", Vector2(-30, -30), 8.0, 32.0, Color.CYAN, 0.12)
	eb.emit_signal("player_dashed", Vector2(-50, 0), Vector2.RIGHT)
	_step_node(vfx, 0.30, 0.05)

	# Trigger all 5 VFX categories mid-flight
	vfx.call("spawn_enemy_death", Vector2(20, 10), Color(0.9, 0.3, 0.35, 1.0), 20.0, false)
	vfx.call("spawn_scorch_decal", Vector2(60, 10), 34.0)
	vfx.call("spawn_summon_ring", Vector2(-40, 40), 32.0)
	vfx.call("spawn_burst_ring", Vector2(0, -40), 10.0, 44.0, Color.CYAN, 0.30, 0.55, 7, true)
	eb.emit_signal("shield_broken", Vector2(40, -40), null, "probe1")
	eb.emit_signal("rope_cut", Vector2(-20, 60), 1.0)
	eb.emit_signal("player_dashed", Vector2(10, 80), Vector2.UP)
	vfx.call("spawn_screen_vignette_pulse", 0.40, 0.25)

	var lz_script := load("res://scenes/world/LightningZone.gd") as Script
	var zone1 := lz_script.new() as Node2D
	zone1.setup(_make_loop_polygon(Vector2.ZERO, 85.0, 8), 0.95, 0.95, "PERFECT", 2.0, 1.0, 0.4)
	host1.add_child(zone1)
	await process_frame

	var st_before: Dictionary = vfx.call("get_debug_stats")
	_check(
		int(st_before.get("active_decals", 0)) > 0
		and int(st_before.get("active_burst_rings", 0)) > 0
		and int(st_before.get("active_shards", 0)) > 0
		and int(st_before.get("active_dash_ghosts", 0)) > 0
		and int(st_before.get("active_fractal_arcs", 0)) > 0
		and bool(st_before.get("world_layer_valid", false)),
		"VFX-P1a: All 5 VFX categories active before mid-flight queue_free()",
		str(st_before)
	)

	var layer1 := host1.get_node_or_null("VFXWorldLayer")
	_check(layer1 != null, "VFX-P1a-layer: VFXWorldLayer mounted on host1")
	var layer1_ref: WeakRef = weakref(layer1)
	var child_refs: Array[WeakRef] = []
	if layer1 != null:
		for ch in layer1.get_children():
			child_refs.append(weakref(ch))
	layer1 = null

	# Destroy current_scene directly WITHOUT room_loaded or clear_all_active
	current_scene.queue_free()

	# Attempting to spawn while scene is queued for deletion must not crash or attach orphans
	vfx.call("spawn_burst_ring", Vector2.ZERO, 10.0, 30.0, Color.WHITE, 0.2)

	await _wait_scene(3)

	var orphan_layers := 0
	for ch in root.get_children():
		if ch.name == "VFXWorldLayer":
			orphan_layers += 1

	var idle_pool := vfx.get("_idle_pool") as Node
	var all_clean := (layer1_ref.get_ref() == null)
	var bad_refs: Array[String] = []
	if layer1_ref.get_ref() != null:
		bad_refs.append("layer1=" + str(layer1_ref.get_ref()))
	for wr in child_refs:
		var obj = wr.get_ref()
		if obj != null:
			var n := obj as Node
			var in_idle := (n != null and idle_pool != null and n.get_parent() == idle_pool and not (n as CanvasItem).visible)
			if not in_idle:
				all_clean = false
				bad_refs.append(str(obj) + "(parent=" + str(n.get_parent() if n != null else null) + ")")

	var st_after_free: Dictionary = vfx.call("get_debug_stats")
	var vig_layer := vfx.get("_vignette_layer") as CanvasLayer
	_check(
		all_clean and orphan_layers == 0
		and int(st_after_free.get("active_decals", -1)) == 0
		and int(st_after_free.get("active_burst_rings", -1)) == 0
		and int(st_after_free.get("active_shards", -1)) == 0
		and int(st_after_free.get("active_dash_ghosts", -1)) == 0
		and int(st_after_free.get("active_fractal_arcs", -1)) == 0
		and not bool(st_after_free.get("world_layer_valid", true))
		and int(st_after_free.get("world_layer_children", -1)) == 0
		and (vig_layer == null or not vig_layer.visible),
		"VFX-P1b: Direct current_scene.queue_free() leaves 0 orphans, 0 active counts, hidden vignette",
		"all_clean=%s bad_refs=%s orphans=%d stats=%s" % [str(all_clean), str(bad_refs), orphan_layers, str(st_after_free)]
	)

	# Attach a brand-new current_scene and trigger all 5 VFX categories again
	var host2 := Node2D.new()
	host2.name = "Probe1Host2"
	root.add_child(host2)
	current_scene = host2

	vfx.call("spawn_enemy_death", Vector2(20, 10), Color(0.2, 0.8, 0.5, 1.0), 22.0, true)
	vfx.call("spawn_scorch_decal", Vector2(-30, -20), 36.0)
	vfx.call("spawn_summon_ring", Vector2(40, 40), 34.0)
	vfx.call("spawn_burst_ring", Vector2(0, 0), 12.0, 50.0, Color.GOLD, 0.28)
	eb.emit_signal("shield_broken", Vector2(-50, 20), null, "boss_elemental_shield")
	eb.emit_signal("rope_cut", Vector2(50, -20), 1.0)
	eb.emit_signal("player_dashed", Vector2(0, -60), Vector2.LEFT)
	vfx.call("spawn_screen_vignette_pulse", 0.20, 0.30)

	var zone2 := lz_script.new() as Node2D
	zone2.setup(_make_loop_polygon(Vector2.ZERO, 90.0, 8), 0.95, 0.95, "PERFECT", 2.0, 0.5, 0.3)
	host2.add_child(zone2)
	await process_frame

	var st_recovered: Dictionary = vfx.call("get_debug_stats")
	_check(
		int(st_recovered.get("active_decals", 0)) > 0
		and int(st_recovered.get("active_burst_rings", 0)) > 0
		and int(st_recovered.get("active_shards", 0)) > 0
		and int(st_recovered.get("active_dash_ghosts", 0)) > 0
		and int(st_recovered.get("active_fractal_arcs", 0)) > 0
		and bool(st_recovered.get("world_layer_valid", false))
		and host2.get_node_or_null("VFXWorldLayer") != null,
		"VFX-P1c: Pool recovers completely on new current_scene for all 5 categories",
		str(st_recovered)
	)

	# Step full lifecycle to verify recovered pooled nodes step & recycle cleanly
	_step_node(host2, 5.0, 0.05)
	_step_node(vfx, 5.0, 0.05)
	await _wait_scene(2)
	var st_done: Dictionary = vfx.call("get_debug_stats")
	_check(
		int(st_done.get("active_decals", -1)) == 0
		and int(st_done.get("active_burst_rings", -1)) == 0
		and int(st_done.get("active_shards", -1)) == 0
		and int(st_done.get("active_dash_ghosts", -1)) == 0
		and int(st_done.get("active_fractal_arcs", -1)) == 0,
		"VFX-P1d: Recovered pooled VFX step & recycle cleanly to 0",
		str(st_done)
	)
	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 2: Mixed Ring-Buffer Eviction & Vignette Clamping
# ------------------------------------------------------------------------------
func _probe_2_mixed_ring_buffer_eviction_and_vignette_clamping() -> void:
	print("[Probe 2] Mixed Ring-Buffer Eviction & Vignette Clamping...")
	var vfx := _vfx()
	var eb := _eb()
	if vfx == null or eb == null:
		return

	var host := await _create_host("Probe2Host")

	# 2a. Interleave spawn_enemy_death + spawn_scorch_decal past 24, and check ring-buffer reuse & state reset
	for i in range(20):
		vfx.call("spawn_enemy_death", Vector2(float(i) * 12.0, -40.0), Color(0.85, 0.30, 0.35, 1.0), 18.0, i % 5 == 0)
		vfx.call("spawn_scorch_decal", Vector2(float(i) * 12.0, 40.0), 32.0)

	var st_interleave: Dictionary = vfx.call("get_debug_stats")
	_check(
		int(st_interleave.get("active_decals", -1)) == 24,
		"VFX-P2a: Interleaved death + scorch caps active_decals at exactly 24",
		"got=%s" % str(st_interleave.get("active_decals"))
	)

	# Evict all 24 slots with SCORCH, then overwrite all 24 with DEATH_STAIN, verify no stale crack_lines or z_index
	for i in range(24):
		vfx.call("spawn_scorch_decal", Vector2(float(i) * 10.0, 0.0), 34.0)
	var active_decal_arr := vfx.get("_active_decals") as Array
	var scorch_state_ok := active_decal_arr.size() == 24
	for d in active_decal_arr:
		if int(d.get("kind")) != 1 or int(d.z_index) != -7 or (d.get("crack_lines") as Array).size() != 4:
			scorch_state_ok = false
			break
	_check(scorch_state_ok, "VFX-P2b: 24 SCORCH decals overwrite ring-buffer cleanly with z=-7 and 4 cracks")

	for i in range(24):
		vfx.call("spawn_enemy_death", Vector2(float(i) * 10.0, 10.0), Color.CORAL, 16.0, false)
	active_decal_arr = vfx.get("_active_decals") as Array
	var stain_state_ok := active_decal_arr.size() == 24
	for d in active_decal_arr:
		if int(d.get("kind")) != 0 or int(d.z_index) != -8 or not (d.get("crack_lines") as Array).is_empty():
			stain_state_ok = false
			break
	_check(stain_state_ok, "VFX-P2c: 24 DEATH_STAIN decals evicting SCORCH reset z=-8 and clear crack_lines")

	# 2b. Interleave summon_ring + burst_ring + shield_broken + rope_cut past 18
	for i in range(10):
		var pos := Vector2(float(i) * 20.0, float(i) * 10.0)
		vfx.call("spawn_summon_ring", pos, 32.0)
		vfx.call("spawn_burst_ring", pos, 8.0, 48.0, Color.AQUA, 0.25, 0.55, 7, true)
		eb.emit_signal("shield_broken", pos, null, "probe2")
		eb.emit_signal("rope_cut", pos, 1.0)

	var st_rings: Dictionary = vfx.call("get_debug_stats")
	_check(
		int(st_rings.get("active_burst_rings", -1)) == 18,
		"VFX-P2d: Interleaved summon/burst/shield/rope_cut caps active_burst_rings at 18",
		"got=%s" % str(st_rings.get("active_burst_rings"))
	)

	# Overwrite all 18 burst rings with SUMMON_RUNE and confirm mode/z_index/with_starburst clean reset
	for i in range(18):
		vfx.call("spawn_summon_ring", Vector2(float(i) * 14.0, 0.0), 30.0)
	var active_rings := vfx.get("_active_burst_rings") as Array
	var ring_reset_ok := active_rings.size() == 18
	for r in active_rings:
		if int(r.get("mode")) != VfxBurstRing.Mode.SUMMON_RUNE or int(r.z_index) != 7 or bool(r.get("with_starburst")):
			ring_reset_ok = false
			break
	_check(ring_reset_ok, "VFX-P2e: 18 SUMMON_RUNE evictions cleanly reset mode, z=7, and with_starburst=false")

	# 2c. Shards past 96 & dash ghosts past 16
	for i in range(12):
		eb.emit_signal("player_dashed", Vector2(float(i) * 18.0, 0.0), Vector2.RIGHT.rotated(float(i) * 0.3))
	var st_caps: Dictionary = vfx.call("get_debug_stats")
	_check(
		int(st_caps.get("active_shards", -1)) == 96,
		"VFX-P2f: Shards cap strictly at 96 under mixed death/shield/cut/dash pressure",
		"got=%s" % str(st_caps.get("active_shards"))
	)
	_check(
		int(st_caps.get("active_dash_ghosts", -1)) == 16,
		"VFX-P2g: Dash ghosts cap strictly at 16 under repeated player_dashed",
		"got=%s" % str(st_caps.get("active_dash_ghosts"))
	)

	var world_layer := host.get_node_or_null("VFXWorldLayer")
	var expected_children := 24 + 18 + 96 + 16
	_check(
		world_layer != null and world_layer.get_child_count() == expected_children,
		"VFX-P2h: VFXWorldLayer child count equals exact sum of capped pools (154)",
		"got=%d expected=%d" % [world_layer.get_child_count() if world_layer != null else -1, expected_children]
	)

	# 2d. Vignette clamping at intensity = 1.0 (and > 1.0)
	vfx.call("spawn_screen_vignette_pulse", 0.25, 1.0)
	var vig_rect := vfx.get("_vignette_rect") as TextureRect
	var vig_layer := vfx.get("_vignette_layer") as CanvasLayer
	_check(
		vig_layer != null and vig_layer.visible and vig_layer.layer == 5
		and vig_rect != null and vig_rect.modulate.a <= 0.3501 and is_equal_approx(vig_rect.modulate.a, 0.35),
		"VFX-P2i: spawn_screen_vignette_pulse(0.25, 1.0) clamps modulate.a to 0.35 on CanvasLayer(5)",
		"alpha=%.4f" % (vig_rect.modulate.a if vig_rect != null else -1.0)
	)

	vfx.call("spawn_screen_vignette_pulse", 0.20, 4.5)
	_step_node(vfx, 0.05, 0.05)
	_check(
		vig_rect != null and vig_rect.modulate.a <= 0.3501,
		"VFX-P2j: Intensity 4.5 remains clamped <= 0.35 after _process step",
		"alpha=%.4f" % (vig_rect.modulate.a if vig_rect != null else -1.0)
	)
	_step_node(vfx, 0.25, 0.05)
	_check(vig_layer != null and not vig_layer.visible, "VFX-P2k: Vignette hides cleanly once duration elapses")

	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 3: Pause / Draft Timer Freeze vs Result Cleanup
# ------------------------------------------------------------------------------
func _probe_3_pause_draft_timer_freeze_vs_result_cleanup() -> void:
	print("[Probe 3] Pause / Draft Timer Freeze vs Result Cleanup...")
	var gm := _gm()
	var eb := _eb()
	var vfx := _vfx()
	if gm == null or eb == null or vfx == null:
		return

	var host := await _create_host("Probe3Host")
	gm.call("set_game_state", 1) # PLAYING

	# Spawn short-duration VFX (0.15s) that would expire quickly if timers weren't frozen
	vfx.call("spawn_scorch_decal", Vector2(0, 0), 32.0, Color(0.1, 0.09, 0.12, 0.72), 0.15)
	vfx.call("spawn_burst_ring", Vector2(20, 0), 8.0, 40.0, Color.CYAN, 0.15)
	vfx.call("spawn_enemy_death", Vector2(-20, 0), Color.RED, 18.0, false)
	eb.emit_signal("player_dashed", Vector2(0, 30), Vector2.RIGHT)
	vfx.call("spawn_screen_vignette_pulse", 0.15, 0.28)

	var st0: Dictionary = vfx.call("get_debug_stats")
	var vig_layer := vfx.get("_vignette_layer") as CanvasLayer
	_check(
		int(st0["active_decals"]) == 2
		and int(st0["active_burst_rings"]) == 2
		and int(st0["active_shards"]) > 0
		and int(st0["active_dash_ghosts"]) == 4
		and vig_layer != null and vig_layer.visible,
		"VFX-P3a-setup: Active VFX & vignette spawned in PLAYING",
		str(st0)
	)

	# Enter PAUSED(3) via toggle_pause()
	gm.call("toggle_pause")
	_check(int(gm.get("current_state")) == 3 and bool(gm.get("is_paused")), "VFX-P3b-setup: Entered PAUSED(3)")
	for _i in range(6):
		vfx.call("_process", 0.5)
		await process_frame

	var st_paused: Dictionary = vfx.call("get_debug_stats")
	_check(
		st_paused == st0 and vig_layer.visible,
		"VFX-P3b: PAUSED(3) freezes all VFX timers without wiping or expiring active VFX",
		"before=%s after=%s" % [str(st0), str(st_paused)]
	)

	# Unpause and enter DRAFTING(2)
	gm.call("toggle_pause")
	gm.call("set_game_state", 2) # DRAFTING
	_check(int(gm.get("current_state")) == 2, "VFX-P3c-setup: Entered DRAFTING(2)")
	for _i in range(6):
		vfx.call("_process", 0.5)
		await process_frame

	var st_draft: Dictionary = vfx.call("get_debug_stats")
	_check(
		st_draft == st0 and vig_layer.visible,
		"VFX-P3c: DRAFTING(2) freezes all VFX timers without wiping or expiring active VFX",
		"before=%s after=%s" % [str(st0), str(st_draft)]
	)

	# Transition to RESULT(4) -> immediate clear_all_active()
	gm.call("set_game_state", 4) # RESULT
	var st_result: Dictionary = vfx.call("get_debug_stats")
	_check(
		int(st_result["active_decals"]) == 0
		and int(st_result["active_burst_rings"]) == 0
		and int(st_result["active_shards"]) == 0
		and int(st_result["active_dash_ghosts"]) == 0
		and int(st_result["active_fractal_arcs"]) == 0
		and not bool(st_result["world_layer_valid"])
		and int(st_result["world_layer_children"]) == 0
		and not vig_layer.visible,
		"VFX-P3d: Transition to RESULT(4) zeroes all active counters and clears VFXWorldLayer",
		str(st_result)
	)

	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 4: Enemy Pool Bounce + Immediate Death/Release
# ------------------------------------------------------------------------------
func _probe_4_enemy_pool_bounce_and_immediate_death_release() -> void:
	print("[Probe 4] Enemy Pool Bounce + Immediate Death/Release...")
	var gm := _gm()
	if gm == null:
		return

	await _cleanup_scene()
	gm.call("start_new_run", 1, false)
	await _wait_scene(4)
	var room := current_scene
	_check(room != null and room.has_method("spawn_pooled_enemy"), "VFX-P4-setup: DungeonRoom loaded")
	if room == null:
		return
	var pool := room.get("object_pool") as Node
	_check(pool != null, "VFX-P4-setup: ObjectPool present")
	if pool == null:
		return

	# 4a. Acquire via spawn_pooled_enemy -> immediate release mid-bounce -> wait frames -> re-acquire
	var e1 := room.call("spawn_pooled_enemy", "swarmer", Vector2(220.0, -90.0)) as CharacterBody2D
	var bv1 := e1.get("_body_visual") as Node2D if e1 != null else null
	var col1 := e1.get_node_or_null("CollisionShape2D") as CollisionShape2D if e1 != null else null
	_check(
		e1 != null and bv1 != null and col1 != null
		and bv1.scale.is_equal_approx(Vector2(0.3, 1.4))
		and e1.scale == Vector2.ONE
		and col1.scale == Vector2.ONE,
		"VFX-P4a: spawn_pooled_enemy starts _body_visual bounce (0.3, 1.4) leaving body & CollisionShape2D scale == ONE",
		"e_scale=%s bv_scale=%s col_scale=%s" % [str(e1.scale if e1 else Vector2.ZERO), str(bv1.scale if bv1 else Vector2.ZERO), str(col1.scale if col1 else Vector2.ZERO)]
	)

	# Immediate release mid-bounce Tween
	pool.call("release", "swarmer", e1)
	_check(bv1.scale == Vector2.ONE, "VFX-P4b: Immediate pool.release() mid-bounce resets _body_visual.scale == ONE")

	await _wait_scene(5)
	_check(bv1.scale == Vector2.ONE, "VFX-P4c: Killed bounce tween does not continue mutating _body_visual.scale across frames")

	var e1_re := pool.call("acquire", "swarmer") as CharacterBody2D
	var bv1_re := e1_re.get("_body_visual") as Node2D if e1_re != null else null
	var col1_re := e1_re.get_node_or_null("CollisionShape2D") as CollisionShape2D if e1_re != null else null
	_check(
		e1_re == e1
		and bv1_re.scale == Vector2.ONE
		and e1_re.scale == Vector2.ONE
		and col1_re.scale == Vector2.ONE,
		"VFX-P4d: Re-acquired enemy has _body_visual.scale == ONE, CharacterBody2D.scale == ONE, CollisionShape2D untouched",
		"same=%s bv=%s body=%s col=%s" % [str(e1_re == e1), str(bv1_re.scale), str(e1_re.scale), str(col1_re.scale)]
	)

	# 4b. Acquire via spawn_pooled_enemy -> immediate lethal kill mid-bounce -> wait frames -> re-acquire
	var e2 := room.call("spawn_pooled_enemy", "swarmer", Vector2(-220.0, -90.0)) as CharacterBody2D
	var bv2 := e2.get("_body_visual") as Node2D if e2 != null else null
	var col2 := e2.get_node_or_null("CollisionShape2D") as CollisionShape2D if e2 != null else null
	_check(bv2 != null and bv2.scale.is_equal_approx(Vector2(0.3, 1.4)), "VFX-P4e-setup: Second enemy mid-bounce")

	e2.call("apply_lightning_strike", 99999.0, "OK")
	_check(bv2.scale == Vector2.ONE, "VFX-P4e: Immediate death mid-bounce resets _body_visual.scale == ONE")
	await _wait_scene(5)

	var e2_re := pool.call("acquire", "swarmer") as CharacterBody2D
	var bv2_re := e2_re.get("_body_visual") as Node2D if e2_re != null else null
	var col2_re := e2_re.get_node_or_null("CollisionShape2D") as CollisionShape2D if e2_re != null else null
	_check(
		e2_re == e2
		and bv2_re.scale == Vector2.ONE
		and e2_re.scale == Vector2.ONE
		and col2_re.scale == Vector2.ONE
		and col2_re.shape is CircleShape2D
		and is_equal_approx((col2_re.shape as CircleShape2D).radius, float(e2_re.get("hit_radius"))),
		"VFX-P4f: Re-acquire after mid-bounce death has _body_visual.scale == ONE and CollisionShape2D untouched",
		"same=%s bv=%s body=%s col=%s" % [str(e2_re == e2), str(bv2_re.scale), str(e2_re.scale), str(col2_re.scale)]
	)

	# Next play_spawn_bounce() still works cleanly
	e2_re.call("play_spawn_bounce")
	_check(bv2_re.scale.is_equal_approx(Vector2(0.3, 1.4)), "VFX-P4g: Subsequent play_spawn_bounce() re-triggers bounce")
	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 5: ArcRopeSystem FIFO Shift & Superconduct Gap Edge
# ------------------------------------------------------------------------------
func _probe_5_arc_rope_fifo_shift_and_superconduct_gap_edge() -> void:
	print("[Probe 5] ArcRopeSystem FIFO Shift & Superconduct Gap Edge...")
	var gm := _gm()
	var vfx := _vfx()
	if gm == null or vfx == null:
		return

	var host := await _create_host("Probe5Host")
	var sc_upg := ResourceLoader.load("res://resources/data/upgrades/rope_superconduct_extend.tres") as UpgradeData
	var hv_upg := ResourceLoader.load("res://resources/data/upgrades/rope_high_voltage.tres") as UpgradeData
	_check(sc_upg != null, "VFX-P5-setup: rope_superconduct_extend.tres loaded")
	if sc_upg != null:
		gm.call("apply_upgrade", sc_upg)
	if hv_upg != null:
		gm.call("apply_upgrade", hv_upg)

	var player := (load("res://scenes/player/Player.tscn") as PackedScene).instantiate() as Node2D
	player.global_position = Vector2(140.0, 0.0)
	player.add_to_group("player")
	host.add_child(player)
	await process_frame

	var rope := player.get_node_or_null("ArcRopeSystem") as Node2D
	_check(rope != null, "VFX-P5-setup: ArcRopeSystem found on Player")
	if rope == null:
		await _cleanup_scene()
		return

	# 5a. Exercise get_effective_max_closure_gap() >= preview_max_gap zero-division guard in _draw()
	rope.set("hold_mode", false)
	var orig_gap := float(rope.get("max_closure_gap"))
	# Force effective_max_closure_gap >= preview_max_gap (140.0 * 1.30 = 182.0 >= 140.0)
	rope.set("max_closure_gap", float(rope.get("preview_max_gap")))
	_check(
		float(rope.call("get_effective_max_closure_gap")) >= float(rope.get("preview_max_gap")),
		"VFX-P5a-setup: get_effective_max_closure_gap() >= preview_max_gap"
	)

	# Walk an arc of radius 45 over 270 deg (9 steps of 30 deg -> chord ~23.3 > 18, turning ~240 in [200,250),
	# best_idx=0, min_gap ~63.6 <= 140, sub_arc_len ~209.6 in [192, 240)) so _preview_active triggers BEFORE closure!
	player.global_position = Vector2(45.0, 0.0)
	rope.call("_start_rope")
	var steps := 9
	for s in range(1, steps + 1):
		var ang := deg_to_rad(float(s) * (270.0 / float(steps)))
		player.global_position = Vector2(cos(ang), sin(ang)) * 45.0
		rope.call("_physics_process", 0.01)
		if bool(rope.get("_preview_active")):
			break
	await process_frame
	_check(
		bool(rope.get("_preview_active")),
		"VFX-P5a: _preview_active draws cleanly when get_effective_max_closure_gap() >= preview_max_gap (no div-by-zero)",
		"turning=%.1f gap=%.1f" % [float(rope.get("_last_turning_deg")), float(rope.get("_last_min_gap"))]
	)
	rope.set("max_closure_gap", orig_gap)
	rope.call("clear_rope")

	# 5b. Trigger hit-node pulses, shift arc_nodes via remove_at(0), confirm pulse matches world coordinates
	player.global_position = Vector2(0.0, 0.0)
	rope.call("_start_rope")
	# Build straight rope up to x = 1100 (~33 nodes < eff_max_nodes=41, length 1100 < eff_max_len=1620)
	for x_step in range(1, 45):
		player.global_position = Vector2(float(x_step) * 25.0, 0.0)
		rope.call("_update_trail_with_player", player.global_position)

	var nodes_before := (rope.get("arc_nodes") as Array).duplicate()
	var eff_max_nodes := int(rope.call("get_effective_max_nodes"))
	_check(
		nodes_before.size() >= 25 and nodes_before.size() < eff_max_nodes,
		"VFX-P5b-setup: Built rope before FIFO cap",
		"size=%d eff_max=%d" % [nodes_before.size(), eff_max_nodes]
	)

	# Place high-HP enemy near x = 750 (far from x = 0 node so cold nodes stay un-pulsed)
	var dummy := (load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene).instantiate() as Node2D
	dummy.global_position = Vector2(750.0, 0.0)
	host.add_child(dummy)
	if dummy.get("health_comp") != null:
		dummy.get("health_comp").set("max_health", 50000.0)
		dummy.get("health_comp").set("current_health", 50000.0)
	await process_frame

	rope.call("_process_node_tick")
	var hot_world_pos := Vector2.ZERO
	var hot_old_idx := -1
	for idx in range(nodes_before.size()):
		var p: Vector2 = nodes_before[idx]
		var str_val := float(rope.call("_get_hit_pulse_strength_at", p))
		if str_val > 0.5:
			hot_world_pos = p
			hot_old_idx = idx
			break

	var cold_world_pos: Vector2 = nodes_before[0]
	var cold_strength := float(rope.call("_get_hit_pulse_strength_at", cold_world_pos))
	_check(
		hot_old_idx >= 10 and is_equal_approx(cold_strength, 0.0),
		"VFX-P5b: Hit-node pulse recorded at target world coordinate, cold start node == 0.0",
		"hot_idx=%d hot_pos=%s cold_str=%.2f" % [hot_old_idx, str(hot_world_pos), cold_strength]
	)

	# Remove dummy so new forward nodes do not acquire pulses, then extend up to x = 1575 (< eff_max_len=1620)
	# so _rebuild_arc_nodes() triggers arc_nodes.remove_at(0) multiple times without trimming trail_points[0]
	dummy.queue_free()
	await process_frame

	for x_step in range(45, 64):
		player.global_position = Vector2(float(x_step) * 25.0, 0.0)
		rope.call("_physics_process", 0.001)

	var nodes_after := (rope.get("arc_nodes") as Array).duplicate()
	var shifted_idx := -1
	for idx in range(nodes_after.size()):
		if (nodes_after[idx] as Vector2).distance_to(hot_world_pos) <= 8.0:
			shifted_idx = idx
			break

	var pulse_at_matched_node := float(rope.call("_get_hit_pulse_strength_at", nodes_after[shifted_idx])) if shifted_idx >= 0 else 0.0
	var old_idx_new_pos: Vector2 = nodes_after[hot_old_idx] if hot_old_idx < nodes_after.size() else Vector2(99999, 99999)
	var pulse_at_old_idx := float(rope.call("_get_hit_pulse_strength_at", old_idx_new_pos))
	_check(
		shifted_idx >= 0 and shifted_idx < hot_old_idx
		and pulse_at_matched_node > 0.3
		and is_equal_approx(pulse_at_old_idx, 0.0),
		"VFX-P5c: After FIFO remove_at(0) shift, pulse stays locked to world coordinate (not array index)",
		"old_idx=%d shifted_idx=%d matched_str=%.3f old_idx_new_pos_str=%.3f" % [hot_old_idx, shifted_idx, pulse_at_matched_node, pulse_at_old_idx]
	)

	# 5c. Trigger cut_rope(), clear_rope(), and _exit_tree() verifying active_fractal_arcs returns to 0
	var zaps := rope.get("_active_zaps") as Array
	_check(zaps.size() > 0 and int(vfx.call("get_active_fractal_arc_count")) > 0, "VFX-P5d-setup: Active zaps present before cut_rope()")

	rope.call("cut_rope", 0.2)
	_check(
		(rope.get("_active_zaps") as Array).is_empty()
		and (rope.get("_node_hit_pulses") as Array).is_empty()
		and int(vfx.call("get_active_fractal_arc_count")) == 0,
		"VFX-P5d: cut_rope() clears pulses/zaps and returns active_fractal_arcs to 0",
		"arcs=%d" % int(vfx.call("get_active_fractal_arc_count"))
	)

	# Re-arm rope, spawn zaps again, test clear_rope()
	rope.set("_overheat_timer", 0.0)
	rope.call("_start_rope")
	var dummy2 := (load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene).instantiate() as Node2D
	dummy2.global_position = player.global_position
	host.add_child(dummy2)
	if dummy2.get("health_comp") != null:
		dummy2.get("health_comp").set("max_health", 50000.0)
		dummy2.get("health_comp").set("current_health", 50000.0)
	await process_frame
	rope.call("_process_node_tick")
	_check(int(vfx.call("get_active_fractal_arc_count")) > 0, "VFX-P5e-setup: Active zaps present before clear_rope()")

	rope.call("clear_rope")
	_check(
		int(vfx.call("get_active_fractal_arc_count")) == 0,
		"VFX-P5e: clear_rope() returns active_fractal_arcs to 0",
		"arcs=%d" % int(vfx.call("get_active_fractal_arc_count"))
	)

	# Re-arm rope, spawn zaps again, test _exit_tree()
	rope.call("_start_rope")
	rope.call("_process_node_tick")
	_check(int(vfx.call("get_active_fractal_arc_count")) > 0, "VFX-P5f-setup: Active zaps present before _exit_tree()")

	player.queue_free()
	await _wait_scene(2)
	_check(
		int(vfx.call("get_active_fractal_arc_count")) == 0,
		"VFX-P5f: _exit_tree() returns active_fractal_arcs to 0",
		"arcs=%d" % int(vfx.call("get_active_fractal_arc_count"))
	)

	# 5d. Same-frame tick + large-delta TTL preservation (reproduces run_vfx_smoke_tests.gd:534 flakiness)
	var host5d := await _create_host("Probe5dHost")
	var player5d := (load("res://scenes/player/Player.tscn") as PackedScene).instantiate() as Node2D
	player5d.global_position = Vector2.ZERO
	player5d.add_to_group("player")
	host5d.add_child(player5d)
	var dummy5d := (load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene).instantiate() as Node2D
	dummy5d.global_position = Vector2(30.0, 0.0)
	host5d.add_child(dummy5d)
	if dummy5d.get("health_comp") != null:
		dummy5d.get("health_comp").set("max_health", 50000.0)
		dummy5d.get("health_comp").set("current_health", 50000.0)
	await process_frame
	var rope5d := player5d.get_node_or_null("ArcRopeSystem") as Node2D
	rope5d.set("hold_mode", false)
	rope5d.call("_start_rope")
	rope5d.set("_tick_timer", 0.0)
	rope5d.call("_physics_process", 0.25)
	var zaps5d := rope5d.get("_active_zaps") as Array
	var pulses5d := rope5d.get("_node_hit_pulses") as Array
	_check(
		zaps5d != null and zaps5d.size() >= 1 and pulses5d != null and pulses5d.size() >= 1,
		"VFX-P5g: _physics_process(0.25) triggering _process_node_tick() preserves newly spawned zaps & hit pulses for next _draw()",
		"zaps=%d pulses=%d" % [zaps5d.size() if zaps5d != null else -1, pulses5d.size() if pulses5d != null else -1]
	)

	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 6: Concurrent ArcRope + Multiple PERFECT LightningZones Budget Starvation
# ------------------------------------------------------------------------------
func _probe_6_concurrent_rope_and_perfect_zones_budget_starvation() -> void:
	print("[Probe 6] Concurrent ArcRope + Multiple PERFECT LightningZones Budget Starvation...")
	var gm := _gm()
	var vfx := _vfx()
	if gm == null or vfx == null:
		return

	var host := await _create_host("Probe6Host")
	var ember_upg := ResourceLoader.load("res://resources/data/upgrades/rope_ember_grid.tres") as UpgradeData
	if ember_upg != null:
		gm.call("apply_upgrade", ember_upg)

	var player := (load("res://scenes/player/Player.tscn") as PackedScene).instantiate() as Node2D
	player.global_position = Vector2.ZERO
	player.add_to_group("player")
	host.add_child(player)

	# Spawn 12 high-HP enemies near origin so ArcRopeSystem saturates its MAX_LOCAL_ZAPS = 10
	var swarmer_packed := load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene
	for i in range(12):
		var dummy := swarmer_packed.instantiate() as Node2D
		dummy.global_position = Vector2.from_angle(float(i) * (TAU / 12.0)) * 45.0
		host.add_child(dummy)
		if dummy.get("health_comp") != null:
			dummy.get("health_comp").set("max_health", 50000.0)
			dummy.get("health_comp").set("current_health", 50000.0)
	await process_frame

	var rope := player.get_node_or_null("ArcRopeSystem") as Node2D
	rope.set("hold_mode", false)
	rope.call("_start_rope")
	rope.call("_process_node_tick")

	var rope_arcs := int(vfx.call("get_active_fractal_arc_count"))
	_check(rope_arcs == 10, "VFX-P6a: ArcRopeSystem saturated to MAX_LOCAL_ZAPS=10", "arcs=%d" % rope_arcs)

	# Spawn multiple PERFECT LightningZones covering the enemies until global 24 cap is reached
	var lz_script := load("res://scenes/world/LightningZone.gd") as Script
	var zones: Array[Node2D] = []
	var max_seen_arcs := rope_arcs
	var all_main_bolts_spawned := true

	for i in range(6):
		var z := lz_script.new() as Node2D
		z.setup(_make_loop_polygon(Vector2.ZERO, 120.0, 8), 0.96, 0.96, "PERFECT", 2.0, 0.35, 0.25)
		host.add_child(z)
		zones.append(z)
		var bolts := z.get("_active_bolts") as Array
		if bolts == null or bolts.is_empty():
			all_main_bolts_spawned = false
		var cur_arcs := int(vfx.call("get_active_fractal_arc_count"))
		if cur_arcs > max_seen_arcs:
			max_seen_arcs = cur_arcs

	_check(
		max_seen_arcs == 24,
		"VFX-P6b: Concurrent ArcRope + PERFECT zones reach exact cap 24 without exceeding",
		"max_seen=%d" % max_seen_arcs
	)
	_check(
		all_main_bolts_spawned,
		"VFX-P6c: Main bolts spawned on all PERFECT LightningZones without starvation"
	)

	# With budget completely saturated at 24, spawn a fresh PERFECT zone and verify main bolt STILL spawns!
	var saturated_zone := lz_script.new() as Node2D
	saturated_zone.setup(_make_loop_polygon(Vector2(20.0, 0.0), 120.0, 8), 0.98, 0.98, "PERFECT", 2.0, 0.45, 0.25)
	host.add_child(saturated_zone)
	zones.append(saturated_zone)

	var sat_bolts := saturated_zone.get("_active_bolts") as Array
	var sat_branches_count := 0
	if sat_bolts != null:
		for b in sat_bolts:
			sat_branches_count += (b.get("branches", []) as Array).size()

	var arcs_after_sat := int(vfx.call("get_active_fractal_arc_count"))
	_check(
		sat_bolts != null and sat_bolts.size() > 0,
		"VFX-P6d: Fresh PERFECT zone at 24/24 budget STILL spawns main bolt(s) (_active_bolts.size()=%d)" % (sat_bolts.size() if sat_bolts != null else -1)
	)
	_check(
		sat_branches_count == 0 and arcs_after_sat <= 24,
		"VFX-P6e: Saturated budget truncates extra branches (branches=%d) and keeps active_fractal_arcs <= 24 (actual=%d)" % [sat_branches_count, arcs_after_sat]
	)

	# Step into ember phase across all zones and verify ember arcs never push budget > 24
	for _step in range(12):
		_step_node(host, 0.05, 0.05)
		var step_arcs := int(vfx.call("get_active_fractal_arc_count"))
		if step_arcs > 24:
			max_seen_arcs = step_arcs
	_check(max_seen_arcs <= 24, "VFX-P6f: Ember phase across multiple PERFECT zones stays <= 24 (max=%d)" % max_seen_arcs)

	await _cleanup_scene()
	_check(int(vfx.call("get_active_fractal_arc_count")) == 0, "VFX-P6g: Cleanup returns active_fractal_arcs to 0")


# ------------------------------------------------------------------------------
# Probe 7: Isolated LightningZone.new() Without Full Scene & Stage1Arena Sandbox Loop
# ------------------------------------------------------------------------------
func _probe_7_isolated_lightning_zone_and_stage1_arena_sandbox() -> void:
	print("[Probe 7] Isolated LightningZone.new() & Stage1Arena Sandbox Loop...")
	var gm := _gm()
	var vfx := _vfx()
	if gm == null or vfx == null:
		return

	# 7a. Standalone LightningZone.new() when current_scene == null (extreme headless edge)
	await _cleanup_scene()
	_check(current_scene == null, "VFX-P7a-setup: current_scene == null")

	var lz_script := load("res://scenes/world/LightningZone.gd") as Script
	var lone_zone := lz_script.new() as Node2D
	lone_zone.setup(_make_loop_polygon(Vector2.ZERO, 80.0, 8), 0.95, 0.95, "PERFECT", 2.0, 0.35, 0.25)
	root.add_child(lone_zone)
	await process_frame

	_check(
		is_instance_valid(lone_zone)
		and (lone_zone.get("_active_bolts") as Array).size() > 0
		and not bool(vfx.call("get_debug_stats")["world_layer_valid"]),
		"VFX-P7a: Standalone LightningZone.new() with current_scene==null runs cleanly without VFXWorldLayer"
	)

	# Step until self-free
	for _i in range(20):
		if not is_instance_valid(lone_zone):
			break
		_step_node(lone_zone, 0.05, 0.05)
		await process_frame
	await _wait_scene(2)
	_check(
		not is_instance_valid(lone_zone) and int(vfx.call("get_active_fractal_arc_count")) == 0,
		"VFX-P7b: Standalone LightningZone self-frees cleanly and unregisters fractal arc budget"
	)

	# 7b. Stage1Arena.tscn Sandbox Loop (no room_loaded signal, enter_sandbox re-entry while PLAYING)
	gm.call("enter_sandbox")
	await _wait_scene(4)
	var arena1 := current_scene
	_check(
		arena1 != null and arena1.scene_file_path == "res://scenes/main/Stage1Arena.tscn",
		"VFX-P7c: Loaded Stage1Arena.tscn via enter_sandbox()"
	)
	if arena1 == null:
		await _cleanup_scene()
		return

	var player := arena1.get_node_or_null("Player") as Node2D
	var rope := player.get_node_or_null("ArcRopeSystem") as Node2D if player != null else null
	_check(player != null and rope != null, "VFX-P7d-setup: Stage1Arena has Player & ArcRopeSystem")

	# Trigger dash in Stage1Arena
	if player != null and player.has_method("_try_dash"):
		player.call("_try_dash", Vector2.RIGHT)
	else:
		_eb().emit_signal("player_dashed", player.global_position if player else Vector2.ZERO, Vector2.RIGHT)
	await process_frame
	_check(int(vfx.call("get_debug_stats")["active_dash_ghosts"]) > 0, "VFX-P7d: Dash in Stage1Arena spawns dash ghosts")

	# Draw a real loop with Player + ArcRopeSystem to trigger a real LightningZone in Stage1Arena
	if player != null and rope != null:
		rope.set("hold_mode", false)
		rope.call("_start_rope")
		var loop_triggered := false
		for step_i in range(28):
			var ang := TAU * float(step_i) / 24.0
			player.global_position = Vector2(cos(ang), sin(ang)) * 110.0
			rope.call("_physics_process", 0.04)
			for ch in arena1.get_children():
				if ch.get_script() == lz_script:
					loop_triggered = true
					break
			if loop_triggered:
				break
		await process_frame
		_check(loop_triggered and int(vfx.call("get_debug_stats")["active_decals"]) > 0, "VFX-P7e: Real ArcRope loop in Stage1Arena spawns LightningZone & scorch decal")

	# Kill a TestEnemy in Stage1Arena (TestEnemy.apply_lightning_strike takes 1 arg)
	var killed_test_enemy := false
	for e in get_nodes_in_group("enemies"):
		if e != null and is_instance_valid(e) and not bool(e.get("is_dummy")) and e.has_method("apply_lightning_strike"):
			e.call("apply_lightning_strike", 99999.0)
			killed_test_enemy = true
			break
	await process_frame
	_check(killed_test_enemy, "VFX-P7f: Killed TestEnemy in Stage1Arena cleanly")

	var layer_arena1_ref: WeakRef = weakref(arena1.get_node_or_null("VFXWorldLayer"))

	# Re-enter sandbox WHILE ALREADY in PLAYING (no game_state_changed, no room_loaded!)
	gm.call("enter_sandbox")
	await _wait_scene(4)
	var arena2 := current_scene
	_check(
		arena2 != null and arena2 != arena1 and arena2.scene_file_path == "res://scenes/main/Stage1Arena.tscn",
		"VFX-P7g: Re-entering Stage1Arena while PLAYING transitions scene"
	)
	_check(
		layer_arena1_ref.get_ref() == null
		and int(vfx.call("get_debug_stats")["active_decals"]) == 0
		and int(vfx.call("get_debug_stats")["active_burst_rings"]) == 0
		and int(vfx.call("get_debug_stats")["active_shards"]) == 0
		and int(vfx.call("get_debug_stats")["active_dash_ghosts"]) == 0
		and int(vfx.call("get_debug_stats")["active_fractal_arcs"]) == 0,
		"VFX-P7h: Old Stage1Arena VFXWorldLayer freed & active stats zeroed without room_loaded or game_state_changed",
		str(vfx.call("get_debug_stats"))
	)

	# Exit sandbox to TitleScreen
	gm.call("return_to_title")
	await _wait_scene(4)
	var st_title: Dictionary = vfx.call("get_debug_stats")
	_check(
		current_scene != null and current_scene.scene_file_path == "res://scenes/main/TitleScreen.tscn"
		and not bool(st_title["world_layer_valid"])
		and int(st_title["world_layer_children"]) == 0
		and int(st_title["active_fractal_arcs"]) == 0,
		"VFX-P7i: Exiting Stage1Arena to TitleScreen leaves 0 leaks",
		str(st_title)
	)
	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 8: PylonBridge Endpoint Invalidation & Mid-Charge Recipe Switch
# ------------------------------------------------------------------------------
func _probe_8_pylon_bridge_endpoint_invalidation_and_recipe_switch() -> void:
	print("[Probe 8] PylonBridge Endpoint Invalidation & Mid-Charge Recipe Switch...")
	var plm := root.get_node_or_null("PylonLinkManager")
	var eb := _eb()
	var vfx := _vfx()
	_check(plm != null and eb != null and vfx != null, "VFX-P8-setup: PylonLinkManager, EventBus & VFXManager present")
	if plm == null or eb == null or vfx == null:
		return

	var host := await _create_host("Probe8Host")
	var pylon_packed := load("res://scenes/world/ElementalPylon.tscn") as PackedScene
	var bridge_packed := load("res://scenes/world/PylonBridge.tscn") as PackedScene
	_check(pylon_packed != null and bridge_packed != null, "VFX-P8-setup: Pylon & PylonBridge scenes loaded")
	if pylon_packed == null or bridge_packed == null:
		await _cleanup_scene()
		return

	var melt_count := {"n": 0}
	var on_react := func(_pos: Vector2, rid: String, _dn: String, _col: Color, _tgt: Node) -> void:
		if rid == "thermal_melt_burst":
			melt_count["n"] = int(melt_count["n"]) + 1
	eb.connect("reaction_triggered", on_react)

	# 8a. thermal_melt_burst: queue_free() pylon_a mid-charge (0.6s) -> cancels burst & frees glow sprite
	var pa1 := pylon_packed.instantiate() as Node2D
	var pb1 := pylon_packed.instantiate() as Node2D
	pa1.global_position = Vector2(-120.0, 0.0)
	pb1.global_position = Vector2(120.0, 0.0)
	host.add_child(pa1)
	host.add_child(pb1)
	pa1.call("setup", 2, true) # PYRO
	pb1.call("setup", 4, true) # CRYO

	var br1 := bridge_packed.instantiate() as Node2D
	host.add_child(br1)
	br1.call("setup", pa1, pb1, plm.call("get_recipe", 2, 4)) # thermal_melt_burst
	_step_node(br1, 0.60, 0.05)
	await process_frame

	var glow1 := br1.get("_melt_glow_sprite") as Sprite2D
	_check(
		glow1 != null and glow1.visible and glow1.show_behind_parent and glow1.modulate.a <= 0.30,
		"VFX-P8a: thermal_melt_burst mid-charge (0.6s) has visible behind-parent glow alpha <= 0.30",
		"alpha=%.3f" % (glow1.modulate.a if glow1 != null else -1.0)
	)

	var br1_ref: WeakRef = weakref(br1)
	var glow1_ref: WeakRef = weakref(glow1)
	pa1.queue_free()
	# Immediate _process while pylon_a is_queued_for_deletion() must cancel safely without firing melt burst
	br1.call("_process", 0.05)
	await _wait_scene(3)

	_check(
		br1_ref.get_ref() == null and glow1_ref.get_ref() == null and int(melt_count["n"]) == 0,
		"VFX-P8b: queue_free(pylon_a) at 0.6s frees thermal_melt_burst & MeltGlowSprite without firing burst",
		"br=%s glow=%s melt=%d" % [str(br1_ref.get_ref()), str(glow1_ref.get_ref()), int(melt_count["n"])]
	)
	pb1.queue_free()
	await _wait_scene(2)

	# 8b. queue_free() pylon_b mid-stream on anemo_corridor
	var pa2 := pylon_packed.instantiate() as Node2D
	var pb2 := pylon_packed.instantiate() as Node2D
	pa2.global_position = Vector2(-100.0, 50.0)
	pb2.global_position = Vector2(100.0, 50.0)
	host.add_child(pa2)
	host.add_child(pb2)
	pa2.call("setup", 6, true) # ANEMO
	pb2.call("setup", 2, true) # PYRO
	var br2 := bridge_packed.instantiate() as Node2D
	host.add_child(br2)
	br2.call("setup", pa2, pb2, plm.call("get_recipe", 6, 2))
	_step_node(br2, 0.25, 0.05)
	var br2_ref: WeakRef = weakref(br2)
	pb2.queue_free()
	br2.call("_process", 0.05)
	await _wait_scene(3)
	_check(br2_ref.get_ref() == null, "VFX-P8c: queue_free(pylon_b) frees anemo_corridor cleanly")
	pa2.queue_free()
	await _wait_scene(2)

	# 8c. PylonBridge.setup() reused/switched from thermal_melt_burst to hyperbloom_line & back
	var pa3 := pylon_packed.instantiate() as Node2D
	var pb3 := pylon_packed.instantiate() as Node2D
	pa3.global_position = Vector2(-130.0, -40.0)
	pb3.global_position = Vector2(130.0, -40.0)
	host.add_child(pa3)
	host.add_child(pb3)
	pa3.call("setup", 2, true)
	pb3.call("setup", 4, true)
	var br3 := bridge_packed.instantiate() as Node2D
	host.add_child(br3)
	br3.call("setup", pa3, pb3, plm.call("get_recipe", 2, 4)) # thermal_melt_burst
	_step_node(br3, 0.60, 0.05)
	var glow3 := br3.get("_melt_glow_sprite") as Sprite2D
	_check(glow3 != null and glow3.visible, "VFX-P8d-setup: MeltGlowSprite visible before recipe switch")

	# Switch same PylonBridge to hyperbloom_line
	br3.call("setup", pa3, pb3, plm.call("get_recipe", 3, 5)) # HYDRO + DENDRO -> hyperbloom_line
	_check(
		str(br3.get("recipe_id")) == "hyperbloom_line"
		and glow3 != null and not glow3.visible
		and is_equal_approx(float(br3.get("_melt_charge_timer")), 0.0)
		and not bool(br3.get("_melt_fired")),
		"VFX-P8d: Switching PylonBridge.setup() off thermal_melt_burst hides MeltGlowSprite and resets melt timer"
	)

	# Step 0.90s (would exceed 1.2s total if melt timer had leaked)
	_step_node(br3, 0.90, 0.05)
	await process_frame
	_check(
		is_instance_valid(br3) and not br3.is_queued_for_deletion()
		and glow3 != null and not glow3.visible
		and int(melt_count["n"]) == 0,
		"VFX-P8e: Switched hyperbloom_line stays alive past 1.2s with MeltGlowSprite hidden and no melt burst"
	)

	# Switch back to thermal_melt_burst and verify full re-arm + detonation
	br3.call("setup", pa3, pb3, plm.call("get_recipe", 2, 4))
	_check(glow3 != null and glow3.visible and glow3.modulate.a <= 0.30, "VFX-P8f: Switching back to thermal_melt_burst re-shows MeltGlowSprite")
	_step_node(br3, 1.30, 0.05)
	await _wait_scene(2)
	_check(int(melt_count["n"]) == 1, "VFX-P8g: Re-armed thermal_melt_burst detonates cleanly after 1.2s")

	if eb.is_connected("reaction_triggered", on_react):
		eb.disconnect("reaction_triggered", on_react)
	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 9: ElementalHazardZone add_child-before-setup Ordering & Zone Switching
# ------------------------------------------------------------------------------
func _probe_9_hazard_zone_add_child_before_setup_and_switching() -> void:
	print("[Probe 9] ElementalHazardZone add_child-before-setup Ordering...")
	var vfx := _vfx()
	if vfx == null:
		return

	var host := await _create_host("Probe9Host")
	var hazard_packed := load("res://scenes/world/ElementalHazardZone.tscn") as PackedScene
	var swarmer_packed := load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene
	_check(hazard_packed != null and swarmer_packed != null, "VFX-P9-setup: HazardZone & SwarmerEnemy loaded")
	if hazard_packed == null or swarmer_packed == null:
		await _cleanup_scene()
		return

	# 9a. TORNADO spawned via add_child() THEN setup()
	var pyro_dummy := swarmer_packed.instantiate() as Node2D
	pyro_dummy.global_position = Vector2(220.0, 0.0)
	host.add_child(pyro_dummy)
	if pyro_dummy.get("health_comp") != null:
		pyro_dummy.get("health_comp").set("max_health", 50000.0)
		pyro_dummy.get("health_comp").set("current_health", 50000.0)
	var ec_p := pyro_dummy.get_node_or_null("ElementalComponent") as Node
	if ec_p != null:
		ec_p.call("set_or_refresh_aura", 2, 2.0) # PYRO

	vfx.call("clear_all_active")
	var z_torn := hazard_packed.instantiate() as Node2D
	z_torn.global_position = Vector2(220.0, 0.0)
	host.add_child(z_torn) # add_child BEFORE setup!
	z_torn.call("setup", "TORNADO", 160.0, 3.0)
	await process_frame

	var torn_rect: ColorRect = null
	for ch in z_torn.get_children():
		if ch is ColorRect:
			torn_rect = ch as ColorRect
			break
	_check(
		z_torn.z_index == 12 and (torn_rect == null or not torn_rect.visible),
		"VFX-P9a: TORNADO via add_child()-then-setup() ends up with z_index == 12 and hidden ColorRect",
		"z_index=%d rect_visible=%s" % [z_torn.z_index, str(torn_rect.visible if torn_rect != null else "null")]
	)

	_step_node(z_torn, 0.65, 0.05)
	await process_frame
	_check(
		int(z_torn.get("_infused_element")) == 2
		and int((vfx.call("get_debug_stats") as Dictionary).get("active_burst_rings", 0)) > 0
		and (torn_rect == null or not torn_rect.visible),
		"VFX-P9b: TORNADO infuses PYRO, spawns burst ring, and keeps ColorRect hidden"
	)

	# 9b. WATER_PUDDLE spawned via add_child() THEN setup()
	var puddle_r := 175.0
	var z_water := hazard_packed.instantiate() as Node2D
	z_water.global_position = Vector2(-220.0, 0.0)
	host.add_child(z_water) # add_child BEFORE setup!
	z_water.call("setup", "WATER_PUDDLE", puddle_r, 3.0)
	await process_frame

	var water_rect: ColorRect = null
	for ch in z_water.get_children():
		if ch is ColorRect:
			water_rect = ch as ColorRect
			break
	var water_mat := water_rect.material as ShaderMaterial if water_rect != null else null
	_check(
		z_water.z_index == 4
		and water_rect != null and water_rect.visible
		and water_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and water_rect.show_behind_parent
		and water_rect.size.is_equal_approx(Vector2(puddle_r * 2.0, puddle_r * 2.0))
		and water_rect.position.is_equal_approx(Vector2(-puddle_r, -puddle_r))
		and water_mat != null and int(water_mat.get_shader_parameter("zone_mode")) == 1,
		"VFX-P9c: WATER_PUDDLE via add_child()-then-setup() has z_index=4, zone_mode=1, size=2*radius",
		"z=%d vis=%s size=%s pos=%s mode=%s" % [
			z_water.z_index,
			str(water_rect.visible if water_rect != null else false),
			str(water_rect.size if water_rect != null else Vector2.ZERO),
			str(water_rect.position if water_rect != null else Vector2.ZERO),
			str(water_mat.get_shader_parameter("zone_mode") if water_mat != null else "null"),
		]
	)

	# 9c. Re-setup switching between TORNADO / FIRE_FIELD / WATER_PUDDLE on the same instance
	z_water.call("setup", "TORNADO", 140.0, 3.0)
	_check(z_water.z_index == 12 and not water_rect.visible, "VFX-P9d: Re-setup WATER_PUDDLE -> TORNADO sets z=12 & hides ColorRect")
	z_water.call("setup", "FIRE_FIELD", 130.0, 3.0)
	_check(
		z_water.z_index == 4 and water_rect.visible
		and int(water_mat.get_shader_parameter("zone_mode")) == 0
		and water_rect.size.is_equal_approx(Vector2(260.0, 260.0)),
		"VFX-P9e: Re-setup TORNADO -> FIRE_FIELD sets z=4, zone_mode=0, size=(260,260)"
	)
	z_water.call("setup", "WATER_PUDDLE", 195.0, 3.0)
	_check(
		z_water.z_index == 4 and water_rect.visible
		and int(water_mat.get_shader_parameter("zone_mode")) == 1
		and water_rect.size.is_equal_approx(Vector2(390.0, 390.0)),
		"VFX-P9f: Re-setup FIRE_FIELD -> WATER_PUDDLE sets z=4, zone_mode=1, size=(390,390)"
	)

	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 10: Budget Saturation & Pool Release (Reactions + Staggered Boss + Puddle)
# ------------------------------------------------------------------------------
func _probe_10_p3_p4_budget_saturation_and_pool_release() -> void:
	print("[Probe 10] Budget Saturation & Pool Release...")
	var vfx := _vfx()
	var gm := _gm()
	if vfx == null or gm == null:
		return

	var host := await _create_host("Probe10Host")
	var boss_packed := load("res://scenes/enemies/BossResonantCore.tscn") as PackedScene
	var swarmer_packed := load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene
	var hazard_packed := load("res://scenes/world/ElementalHazardZone.tscn") as PackedScene
	var lz_script := load("res://scenes/world/LightningZone.gd") as Script
	_check(boss_packed != null and swarmer_packed != null and hazard_packed != null, "VFX-P10-setup: Assets loaded")
	if boss_packed == null or swarmer_packed == null or hazard_packed == null:
		await _cleanup_scene()
		return

	var boss := boss_packed.instantiate() as Node2D
	boss.global_position = Vector2(0.0, 0.0)
	host.add_child(boss)
	await process_frame
	var boss_hc := boss.get("health_comp") as Node
	if boss_hc != null:
		boss_hc.set("max_health", 50000.0)
		boss_hc.set("current_health", 50000.0)
	var sm := boss.get("state_machine") as Node
	if sm != null:
		sm.call("transition_to", "Staggered")

	var dummies: Array[Node2D] = []
	for i in range(4):
		var d := swarmer_packed.instantiate() as Node2D
		d.global_position = Vector2(float(i - 1) * 32.0, 20.0)
		host.add_child(d)
		if d.get("health_comp") != null:
			d.get("health_comp").set("max_health", 50000.0)
			d.get("health_comp").set("current_health", 50000.0)
		dummies.append(d)

	var z_water := hazard_packed.instantiate() as Node2D
	z_water.global_position = Vector2.ZERO
	host.add_child(z_water)
	z_water.call("setup", "WATER_PUDDLE", 200.0, 5.0)

	var lz := lz_script.new() as Node2D
	lz.setup(_make_loop_polygon(Vector2.ZERO, 95.0, 8), 0.95, 0.95, "PERFECT", 2.0, 0.6, 0.3)
	host.add_child(lz)

	var max_arcs := 0
	var max_shards := 0
	var max_rings := 0
	var max_decals := 0

	var flood_ids := ["electro_charged", "overload", "superconduct", "pylon_pyro_ult", "melt", "aggravate", "hyperbloom", "swirl"]
	for round_i in range(14):
		for rid in flood_ids:
			var pos := Vector2(float(round_i % 5) * 30.0 - 60.0, float(int(round_i / 5)) * 25.0)
			vfx.call("spawn_reaction_burst", pos, rid, Color(0.74, 0.52, 1.0, 1.0), null)
		# Staggered boss fractal arcs
		if is_instance_valid(boss):
			boss.call("_emit_stagger_shatter_arcs")
			boss.call("_emit_stagger_shatter_arcs")
		# WATER_PUDDLE electro-charged ticks
		for d in dummies:
			var ec := d.get_node_or_null("ElementalComponent") as Node
			if ec != null:
				ec.call("set_or_refresh_aura", 3, 2.0) # HYDRO
				ec.call("set_or_refresh_aura", 1, 2.0) # ELECTRO
		z_water.call("_execute_tick")
		# Check caps on every round
		var st: Dictionary = vfx.call("get_debug_stats")
		max_arcs = maxi(max_arcs, int(st.get("active_fractal_arcs", 0)))
		max_shards = maxi(max_shards, int(st.get("active_shards", 0)))
		max_rings = maxi(max_rings, int(st.get("active_burst_rings", 0)))
		max_decals = maxi(max_decals, int(st.get("active_decals", 0)))

	_check(
		max_arcs > 0 and max_arcs <= 24
		and max_shards > 0 and max_shards <= 96
		and max_rings > 0 and max_rings <= 18
		and max_decals > 0 and max_decals <= 24,
		"VFX-P10a: Simultaneous flood respects all hard caps (arcs<=24, shards<=96, rings<=18, decals<=24)",
		"max_arcs=%d max_shards=%d max_rings=%d max_decals=%d" % [max_arcs, max_shards, max_rings, max_decals]
	)

	# Collect WeakRefs to Boss, Zone, VFXWorldLayer, and every active VfxFractalArcNode
	var boss_ref: WeakRef = weakref(boss)
	var zone_ref: WeakRef = weakref(z_water)
	var lz_ref: WeakRef = weakref(lz)
	var layer_ref: WeakRef = weakref(host.get_node_or_null("VFXWorldLayer"))
	var arc_refs: Array[WeakRef] = []
	var active_arcs_arr := vfx.get("_active_fractal_arcs") as Array
	if active_arcs_arr != null:
		for a in active_arcs_arr:
			arc_refs.append(weakref(a))

	# Free Boss, Zone, LightningZone, and whole room directly (no manual clear_all_active)
	boss.queue_free()
	z_water.queue_free()
	lz.queue_free()
	current_scene.queue_free()
	await _wait_scene(3)

	var dangling_arcs := 0
	for ar in arc_refs:
		if ar.get_ref() != null:
			dangling_arcs += 1

	var orphan_layers := 0
	for ch in root.get_children():
		if ch.name == "VFXWorldLayer":
			orphan_layers += 1

	var st_after: Dictionary = vfx.call("get_debug_stats")
	_check(
		boss_ref.get_ref() == null
		and zone_ref.get_ref() == null
		and lz_ref.get_ref() == null
		and layer_ref.get_ref() == null
		and dangling_arcs == 0
		and orphan_layers == 0
		and int(st_after.get("active_fractal_arcs", -1)) == 0
		and int(st_after.get("active_shards", -1)) == 0
		and int(st_after.get("active_burst_rings", -1)) == 0
		and int(st_after.get("active_decals", -1)) == 0
		and not bool(st_after.get("world_layer_valid", true))
		and int(st_after.get("world_layer_children", -1)) == 0,
		"VFX-P10b: Freeing Boss/Zone/Room leaves 0 dangling VfxFractalArcNodes, 0 leaks, all counters == 0",
		"dangling_arcs=%d orphans=%d stats=%s" % [dangling_arcs, orphan_layers, str(st_after)]
	)

	# 10c. Also verify pool-release path when Boss/Zone freed while scene stays alive and VFX steps to expiry
	var host2 := await _create_host("Probe10Host2")
	var boss2 := boss_packed.instantiate() as Node2D
	host2.add_child(boss2)
	await process_frame
	var sm2 := boss2.get("state_machine") as Node
	if sm2 != null:
		sm2.call("transition_to", "Staggered")
	boss2.call("_emit_stagger_shatter_arcs")
	vfx.call("spawn_reaction_burst", Vector2.ZERO, "electro_charged", Color.VIOLET, null)
	_check(int(vfx.call("get_active_fractal_arc_count")) > 0, "VFX-P10c-setup: Active fractal arcs spawned")

	var active_arcs2 := (vfx.get("_active_fractal_arcs") as Array).duplicate()
	boss2.queue_free()
	await _wait_scene(2)
	_step_node(vfx, 0.30, 0.05)
	var idle_arcs := vfx.get("_idle_fractal_arcs") as Array
	var idle_pool := vfx.get("_idle_pool") as Node
	var recycled_ok := true
	for a in active_arcs2:
		if not is_instance_valid(a) or not idle_arcs.has(a) or (a as Node).get_parent() != idle_pool or (a as CanvasItem).visible:
			recycled_ok = false
			break
	_check(
		recycled_ok and int(vfx.call("get_active_fractal_arc_count")) == 0,
		"VFX-P10c: Expired VfxFractalArcNodes recycle cleanly into _idle_pool with active_fractal_arcs == 0"
	)

	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 11: Lethal Hit / _aim_locked / Boss Pool Reuse Invariants
# ------------------------------------------------------------------------------
func _probe_11_lethal_hit_aim_locked_and_boss_pool_invariants() -> void:
	print("[Probe 11] Lethal Hit / _aim_locked / Boss Pool Reuse Invariants...")
	var gm := _gm()
	var eb := _eb()
	var vfx := _vfx()
	if gm == null or eb == null or vfx == null:
		return

	# 11a. BaseEnemy lethal apply_lightning_strike + on_pool_release()
	await _cleanup_scene()
	gm.call("start_new_run", 1, false)
	await _wait_scene(4)
	var room := current_scene
	_check(room != null and room.has_method("spawn_pooled_enemy"), "VFX-P11a-setup: DungeonRoom loaded")
	if room != null:
		var pool := room.get("object_pool") as Node
		var e1 := room.call("spawn_pooled_enemy", "swarmer", Vector2(180.0, 0.0)) as CharacterBody2D
		var bv1 := e1.get("_body_visual") as Node2D if e1 != null else null
		var col1 := e1.get_node_or_null("CollisionShape2D") as CollisionShape2D if e1 != null else null
		_check(e1 != null and bv1 != null and col1 != null, "VFX-P11a-setup: Swarmer acquired")
		if e1 != null and bv1 != null and col1 != null:
			# Step past bounce, apply strong knockback to deform _body_visual, then lethal lightning strike
			_step_node(e1, 0.35, 0.05)
			e1.call("apply_knockback", Vector2(360.0, 0.0))
			e1.call("_physics_process", 0.016)
			_check(bv1.scale != Vector2.ONE, "VFX-P11a-setup: Knockback deformed _body_visual.scale")
			e1.call("apply_lightning_strike", 99999.0, "PERFECT")
			e1.call("on_pool_release")
			await _wait_scene(3)
			_check(
				bv1.scale == Vector2.ONE and col1.scale == Vector2.ONE and e1.scale == Vector2.ONE,
				"VFX-P11a: BaseEnemy lethal apply_lightning_strike + on_pool_release() leaves _body_visual.scale == ONE and CollisionShape2D.scale == ONE",
				"bv=%s col=%s body=%s" % [str(bv1.scale), str(col1.scale), str(e1.scale)]
			)
			if pool != null:
				var e1_re := pool.call("acquire", "swarmer") as CharacterBody2D
				e1_re.call("_physics_process", 0.016)
				_check(
					(e1_re.get("_body_visual") as Node2D).scale == Vector2.ONE
					and (e1_re.get_node_or_null("CollisionShape2D") as CollisionShape2D).scale == Vector2.ONE,
					"VFX-P11b: Re-acquired enemy keeps _body_visual.scale == ONE and CollisionShape2D.scale == ONE"
				)

	# 11b. Player dashed (diagonally!) then immediately _aim_locked = true
	var host := await _create_host("Probe11Host")
	var player := (load("res://scenes/player/Player.tscn") as PackedScene).instantiate() as CharacterBody2D
	host.add_child(player)
	await process_frame

	var p_bv := player.get("_body_visual") as Node2D
	var p_col := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	_check(p_bv != null and p_col != null, "VFX-P11c-setup: Player has _body_visual & CollisionShape2D")
	if p_bv != null and p_col != null:
		_send_action("move_right", true)
		_send_action("move_down", true)
		_send_action("dash", true)
		player.call("_physics_process", 0.016)
		var dash_scale := p_bv.scale
		var dash_rot := p_bv.rotation
		_check(
			dash_scale.x > 1.12 and dash_scale.y < 0.90 and absf(dash_rot) > 0.2,
			"VFX-P11c-setup: Diagonal dash stretched & rotated _body_visual",
			"scale=%s rot=%.3f" % [str(dash_scale), dash_rot]
		)
		_send_action("dash", false)
		_send_action("move_right", false)
		_send_action("move_down", false)

		# Immediately lock aim!
		player.call("set_aim_lock", true)
		_check(bool(player.get("_aim_locked")), "VFX-P11c-setup: _aim_locked == true")

		# Step a single frame and confirm smooth partial recovery (not frozen at dash_scale)
		player.call("_physics_process", 0.03)
		var mid_dist := p_bv.scale.distance_to(Vector2.ONE)
		var init_dist := dash_scale.distance_to(Vector2.ONE)
		_check(
			mid_dist < init_dist and mid_dist > 0.01,
			"VFX-P11c: While _aim_locked == true, _body_visual.scale recovers smoothly toward Vector2.ONE",
			"init_dist=%.3f mid_dist=%.3f" % [init_dist, mid_dist]
		)

		# Step to full recovery while _aim_locked remains true
		for _i in range(20):
			player.call("_physics_process", 0.016)
		_check(
			p_bv.scale == Vector2.ONE and is_equal_approx(p_bv.rotation, 0.0)
			and player.scale == Vector2.ONE and p_col.scale == Vector2.ONE,
			"VFX-P11d: After recovery under _aim_locked == true, _body_visual.scale == ONE & rotation == 0.0",
			"bv_scale=%s bv_rot=%.4f p_scale=%s col_scale=%s" % [str(p_bv.scale), p_bv.rotation, str(player.scale), str(p_col.scale)]
		)

	# 11c. BossResonantCore Phase 2 <= 50% HP with active shield + pool release/acquire invariants
	var boss := (load("res://scenes/enemies/BossResonantCore.tscn") as PackedScene).instantiate() as Node2D
	host.add_child(boss)
	await process_frame
	for _i in range(6):
		boss.call("_physics_process", 0.03)
	boss.call("activate_elemental_shield")
	var initial_shield := int(boss.get("shield_element"))
	_check(initial_shield != 0, "VFX-P11e-setup: Boss shield active (%d)" % initial_shield)

	var react_hits := {"n": 0}
	var on_react := func(_pos: Vector2, _rid: String, _dn: String, _col: Color, _tgt: Node) -> void:
		react_hits["n"] = int(react_hits["n"]) + 1
	eb.connect("reaction_triggered", on_react)

	var boss_hc := boss.get("health_comp") as Node
	var max_hp := float(boss_hc.get("max_health"))
	boss_hc.call("apply_elemental_damage", max_hp * 0.55, 0, false, false, false, false, true, "p11_p2")
	await process_frame
	if eb.is_connected("reaction_triggered", on_react):
		eb.disconnect("reaction_triggered", on_react)

	var trails_p2 := boss.get("_sat_trails") as Array
	_check(
		bool(boss.call("is_phase_2"))
		and int(boss.get("shield_element")) == initial_shield
		and int(react_hits["n"]) == 0
		and trails_p2 != null and trails_p2.size() == 4,
		"VFX-P11e: Boss Phase 2 at <=50% HP keeps shield intact, emits 0 reaction_triggered, preserves _sat_trails.size()==4",
		"p2=%s shield=%d/%d reacts=%d trails=%d" % [
			str(boss.call("is_phase_2")), int(boss.get("shield_element")), initial_shield, int(react_hits["n"]),
			trails_p2.size() if trails_p2 != null else -1
		]
	)

	boss.call("on_pool_release")
	var trails_rel := boss.get("_sat_trails") as Array
	var rel_inner_empty := trails_rel != null and trails_rel.size() == 4
	if rel_inner_empty:
		for t in trails_rel:
			if not (t as Array).is_empty():
				rel_inner_empty = false
				break
	_check(
		rel_inner_empty
		and (boss.get("_body_visual") as Node2D).scale == Vector2.ONE
		and is_equal_approx(float(boss.get("_p2_flash_timer")), 0.0),
		"VFX-P11f: Boss on_pool_release() preserves _sat_trails.size()==4 (inner cleared) and resets visual state"
	)

	boss.call("on_pool_acquire")
	var trails_acq := boss.get("_sat_trails") as Array
	_check(
		trails_acq != null and trails_acq.size() == 4
		and int(boss.get("shield_element")) == 0
		and not bool(boss.get("is_staggered")),
		"VFX-P11g: Boss on_pool_acquire() preserves _sat_trails.size()==4 and resets shield/stagger"
	)

	for _i in range(5):
		boss.call("_physics_process", 0.03)
	var trails_refill := boss.get("_sat_trails") as Array
	var refilled_ok := trails_refill != null and trails_refill.size() == 4
	if refilled_ok:
		for t in trails_refill:
			if (t as Array).size() != 4:
				refilled_ok = false
				break
	_check(refilled_ok, "VFX-P11h: Re-acquired Boss cleanly refills all 4 satellite trails to length 4")

	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 12: ElementalPylon Ultimate Flash vs Cooldown
# ------------------------------------------------------------------------------
func _probe_12_elemental_pylon_ult_flash_vs_cooldown() -> void:
	print("[Probe 12] ElementalPylon Ultimate Flash vs Cooldown...")
	var host := await _create_host("Probe12Host")
	var pylon := (load("res://scenes/world/ElementalPylon.tscn") as PackedScene).instantiate() as Node2D
	host.add_child(pylon)
	pylon.call("setup", 2, true) # PYRO
	await process_frame

	var glow := pylon.get_node_or_null("CoreGlowSprite") as Sprite2D
	_check(
		glow != null and glow.show_behind_parent and not glow.visible,
		"VFX-P12a: Fresh pylon has CoreGlowSprite behind parent and initially hidden"
	)
	if glow == null:
		await _cleanup_scene()
		return

	# Charge up to 3/4
	pylon.call("add_charge", 3)
	_check(
		glow.visible and glow.modulate.a >= 0.11 and glow.modulate.a <= 0.25,
		"VFX-P12b: Charged (3/4) pylon shows glow with alpha in [0.12, 0.24] (actual=%.3f)" % glow.modulate.a
	)

	# Trigger ultimate: charges == 0 AND is_on_cooldown() == true AND _ult_flash_timer > 0
	pylon.call("add_charge", 1)
	_check(
		int(pylon.get("charges")) == 0
		and bool(pylon.call("is_on_cooldown"))
		and float(pylon.get("_ult_flash_timer")) > 0.0
		and glow.visible
		and glow.modulate.a > 0.0 and glow.modulate.a <= 0.30,
		"VFX-P12c: Immediately after _trigger_ultimate_and_reset(), CoreGlowSprite.visible==true and alpha<=0.30 despite charges==0 & cooldown",
		"charges=%d cd=%s flash=%.3f vis=%s alpha=%.3f" % [
			int(pylon.get("charges")), str(pylon.call("is_on_cooldown")),
			float(pylon.get("_ult_flash_timer")), str(glow.visible), glow.modulate.a
		]
	)

	# Mid-flash (0.25s < 0.55s)
	_step_node(pylon, 0.25, 0.05)
	_check(glow.visible and glow.modulate.a > 0.0 and glow.modulate.a <= 0.30, "VFX-P12d: Mid-ult-flash keeps CoreGlowSprite visible and <= 0.30")

	# Past flash expiry (additional 0.35s -> 0.60s > 0.55s), still on 8s cooldown
	_step_node(pylon, 0.35, 0.05)
	_check(
		is_equal_approx(float(pylon.get("_ult_flash_timer")), 0.0)
		and bool(pylon.call("is_on_cooldown"))
		and not glow.visible,
		"VFX-P12e: After _ult_flash_timer expires while still on cooldown, CoreGlowSprite.visible == false",
		"flash=%.3f cd=%s vis=%s" % [float(pylon.get("_ult_flash_timer")), str(pylon.call("is_on_cooldown")), str(glow.visible)]
	)

	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 13: LunarStormCloud Crit Glow & Mid-Impact Free Cleanup
# ------------------------------------------------------------------------------
func _probe_13_lunar_storm_cloud_crit_glow_and_free_cleanup() -> void:
	print("[Probe 13] LunarStormCloud Crit Glow & Mid-Impact Free Cleanup...")
	var vfx := _vfx()
	var eb := _eb()
	if vfx == null or eb == null:
		return

	var host := await _create_host("Probe13Host")
	var dummy := (load("res://scenes/enemies/SwarmerEnemy.tscn") as PackedScene).instantiate() as Node2D
	dummy.global_position = Vector2.ZERO
	host.add_child(dummy)
	if dummy.get("health_comp") != null:
		dummy.get("health_comp").set("max_health", 50000.0)
		dummy.get("health_comp").set("current_health", 50000.0)

	var cloud := (load("res://scenes/world/LunarStormCloud.tscn") as PackedScene).instantiate() as Node2D
	host.add_child(cloud)
	cloud.call("setup", dummy, Vector2.ZERO, 4.0, 0.5)
	await process_frame

	# Verify shared NoiseTexture2D reuse on CloudRect
	var rect := cloud.get_node_or_null("CloudRect") as ColorRect
	var smat := rect.material as ShaderMaterial if rect != null else null
	_check(
		smat != null
		and smat.get_shader_parameter("noise_tex_a") == vfx.call("get_shared_noise_texture", 0)
		and smat.get_shader_parameter("noise_tex_b") == vfx.call("get_shared_noise_texture", 1),
		"VFX-P13a: LunarStormCloud reuses VFXManager singleton NoiseTexture2D instances"
	)

	# Trigger crit bolt
	var crit_hit := {"ok": false}
	var on_bolt := func(_pos: Vector2, _dmg: float, is_crit: bool) -> void:
		if is_crit:
			crit_hit["ok"] = true
	eb.connect("lunar_bolt_struck", on_bolt)

	for _i in range(60):
		cloud.call("_execute_lunar_bolt")
		if bool(crit_hit["ok"]):
			break

	var glow1: Sprite2D = null
	for ch in cloud.get_children():
		if ch is Sprite2D and (ch as Sprite2D).material is CanvasItemMaterial:
			if ((ch as Sprite2D).material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD:
				glow1 = ch as Sprite2D
				break

	_check(
		bool(crit_hit["ok"]) and glow1 != null
		and glow1.show_behind_parent
		and glow1.modulate.a > 0.0 and glow1.modulate.a <= 0.30,
		"VFX-P13b: Crit bolt spawns BLEND_MODE_ADD glow Sprite2D with show_behind_parent==true and alpha<=0.30",
		"crit=%s behind=%s alpha=%.3f" % [str(crit_hit["ok"]), str(glow1.show_behind_parent if glow1 else false), glow1.modulate.a if glow1 else -1.0]
	)

	# Step past glow_ttl (0.28s) and verify glow1 is freed
	var glow1_ref: WeakRef = weakref(glow1)
	_step_node(cloud, 0.35, 0.05)
	await _wait_scene(2)
	_check(glow1_ref.get_ref() == null, "VFX-P13c: Crit glow Sprite2D frees cleanly once impact glow TTL expires")

	# Trigger another crit bolt and queue_free() LunarStormCloud mid-impact
	crit_hit["ok"] = false
	for _i in range(60):
		cloud.call("_execute_lunar_bolt")
		if bool(crit_hit["ok"]):
			break

	var glow2: Sprite2D = null
	for ch in cloud.get_children():
		if ch is Sprite2D and (ch as Sprite2D).material is CanvasItemMaterial:
			if ((ch as Sprite2D).material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD:
				glow2 = ch as Sprite2D
				break
	_check(bool(crit_hit["ok"]) and glow2 != null, "VFX-P13d-setup: Second crit glow spawned before mid-impact free")

	var cloud_ref: WeakRef = weakref(cloud)
	var glow2_ref: WeakRef = weakref(glow2)
	var line_refs: Array[WeakRef] = []
	for entry in (cloud.get("_active_bolts") as Array):
		line_refs.append(weakref(entry.get("outer")))
		line_refs.append(weakref(entry.get("inner")))

	cloud.queue_free()
	await _wait_scene(3)
	if eb.is_connected("lunar_bolt_struck", on_bolt):
		eb.disconnect("lunar_bolt_struck", on_bolt)

	var dangling_lines := 0
	for lr in line_refs:
		if lr.get_ref() != null:
			dangling_lines += 1

	_check(
		cloud_ref.get_ref() == null and glow2_ref.get_ref() == null and dangling_lines == 0,
		"VFX-P13d: Freeing LunarStormCloud mid-impact cleans up cloud, crit glow Sprite2D, and bolt Line2Ds with 0 leaks",
		"cloud=%s glow=%s dangling_lines=%d" % [str(cloud_ref.get_ref()), str(glow2_ref.get_ref()), dangling_lines]
	)

	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 14: P5 120Hz & 60Hz Boss Projectile Bursts + Distant ObjectPool Recycling
# ------------------------------------------------------------------------------
func _probe_14_p5_boss_projectile_120hz_60hz_and_distant_pool_recycle() -> void:
	print("[Probe 14] P5 120Hz & 60Hz Boss Projectile Bursts + Distant Pool Recycling...")
	var gm := _gm()
	if gm == null:
		return

	await _cleanup_scene()
	gm.call("start_new_run", 5, false)
	await _wait_scene(4)
	var room := current_scene
	_check(room != null and room.has_method("spawn_pooled_projectile"), "VFX-P14-setup: Room 5 loaded with spawn_pooled_projectile")
	if room == null:
		return

	var pool := room.get("object_pool") as Node
	var boss: Node2D = null
	for n in get_nodes_in_group("enemies"):
		if n != null and is_instance_valid(n) and bool(n.get("is_boss")):
			boss = n as Node2D
			break
	_check(pool != null and boss != null, "VFX-P14-setup: ObjectPool & BossResonantCore present in Room 5")
	if pool == null or boss == null:
		await _cleanup_scene()
		return

	# Fire 10 radial + 5 aimed projectiles through DungeonRoom.spawn_pooled_projectile
	boss.call("fire_radial_barrage", 10, 170.0, 0.0, 14.0)
	boss.call("fire_aimed_burst", 5, 165.0, 14.0)

	var projs: Array[Node2D] = []
	for p in get_nodes_in_group("enemy_projectiles"):
		if p is Node2D and is_instance_valid(p):
			projs.append(p as Node2D)
	_check(projs.size() >= 15, "VFX-P14a: Boss burst spawned >= 15 pooled projectiles", "count=%d" % projs.size())

	# Step at 120 Hz (1.0 / 120.0) for 24 frames (0.20s)
	var max_trail_120 := 0
	var all_z11 := true
	for _f in range(24):
		for p in projs:
			if is_instance_valid(p) and bool(p.get("_active")):
				p.call("_physics_process", 1.0 / 120.0)
				if p.z_index != 11:
					all_z11 = false
				var tr := p.get("_trail") as Array
				if tr != null:
					max_trail_120 = maxi(max_trail_120, tr.size())
	await process_frame

	var min_span_120 := 9999.0
	var active_120 := 0
	for p in projs:
		if is_instance_valid(p) and bool(p.get("_active")):
			active_120 += 1
			var tr := p.get("_trail") as Array
			if tr != null and not tr.is_empty():
				min_span_120 = minf(min_span_120, p.global_position.distance_to(tr[0] as Vector2))
	_check(
		all_z11 and active_120 >= 10 and max_trail_120 >= 2 and max_trail_120 <= 3 and min_span_120 > 12.0,
		"VFX-P14b: 120Hz Boss burst maintains z_index=11, _trail<=3, and trail span > 12px",
		"active=%d max_trail=%d min_span=%.2f" % [active_120, max_trail_120, min_span_120]
	)

	# Release all projectiles and immediately re-acquire in SAME frame at distant opposite coordinates
	var target_proj := projs[0]
	var old_pos := target_proj.global_position
	pool.call("release", "enemy_projectile", target_proj)
	_check(
		(target_proj.get("_trail") as Array).is_empty()
		and is_equal_approx(float(target_proj.get("_trail_sample_timer")), 0.0),
		"VFX-P14c: pool.release() clears _trail and timer immediately"
	)

	var far_pos := Vector2(580.0, 290.0) if old_pos.x < 0.0 else Vector2(-580.0, -290.0)
	var re_proj := room.call("spawn_pooled_projectile", far_pos, Vector2(-142.0, 0.0) if far_pos.x > 0.0 else Vector2(142.0, 0.0), 14.0, Color.CYAN) as Node2D
	_check(re_proj == target_proj, "VFX-P14d-setup: Same-frame acquire reused released projectile")
	_check(
		re_proj != null
		and (re_proj.get("_trail") as Array).is_empty()
		and re_proj.z_index == 11
		and bool(re_proj.get("_active"))
		and not bool(re_proj.get("_done")),
		"VFX-P14d: Same-frame distant reuse clears _trail and preserves z_index=11 & active state"
	)

	# Step across 60Hz (1/60s) for 15 frames + await multiple frames so deferred pool deactivation would expose any race
	var max_trail_60 := 0
	var no_cross_screen_streak := true
	for _f in range(15):
		if is_instance_valid(re_proj):
			re_proj.call("_physics_process", 1.0 / 60.0)
			var tr := re_proj.get("_trail") as Array
			if tr != null:
				max_trail_60 = maxi(max_trail_60, tr.size())
				for pt in tr:
					if (pt as Vector2).distance_to(far_pos) > 120.0:
						no_cross_screen_streak = false
		await process_frame
	var col_re := re_proj.get_node_or_null("CollisionShape2D") as CollisionShape2D if re_proj != null else null
	_check(
		re_proj != null and bool(re_proj.get("_active")) and re_proj.visible
		and col_re != null and not col_re.disabled
		and max_trail_60 >= 2 and max_trail_60 <= 3
		and no_cross_screen_streak,
		"VFX-P14e: After deferred flush + 60Hz flight at 142px/s, recycled projectile stays active, enabled, <=3 trail points, and zero cross-screen points",
		"active=%s vis=%s disabled=%s max_t=%d clean=%s" % [
			str(re_proj.get("_active") if re_proj else false),
			str(re_proj.visible if re_proj else false),
			str(col_re.disabled if col_re else true),
			max_trail_60, str(no_cross_screen_streak)
		]
	)

	# StaticBody2D wall hit triggers _finish_projectile() -> pool.release() -> resets _active/_done/_trail cleanly
	var wall := StaticBody2D.new()
	room.add_child(wall)
	re_proj.call("_on_body_entered", wall)
	_check(
		not bool(re_proj.get("_done")) and not bool(re_proj.get("_active"))
		and not re_proj.visible and not re_proj.is_in_group("enemy_projectiles")
		and (re_proj.get("_trail") as Array).is_empty()
		and is_equal_approx(float(re_proj.get("_trail_sample_timer")), 0.0),
		"VFX-P14f: StaticBody2D impact releases projectile to ObjectPool with empty _trail & reset flags"
	)

	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 15: P5 Multi-Room Transitions (R1 -> R2 -> R5 -> Endless R6/R10 -> Reset -> Title)
# ------------------------------------------------------------------------------
func _probe_15_p5_multi_room_transitions_and_ambient_leaks() -> void:
	print("[Probe 15] P5 Multi-Room Transitions & Ambient / VFX Leak Check...")
	var gm := _gm()
	var eb := _eb()
	var vfx := _vfx()
	if gm == null or eb == null or vfx == null:
		return

	await _cleanup_scene()
	gm.call("start_new_run", 1, false)
	await _wait_scene(4)

	var prev_layer_refs: Array[WeakRef] = []
	var room_sequence := [1, 2, 3, 4, 5]
	var all_rooms_ambient_ok := true
	var all_transitions_zero_leak := true
	var portal_visibility_ok := true
	var detail_err := ""

	for idx in range(room_sequence.size()):
		var expected_r := int(room_sequence[idx])
		var room := current_scene
		if room == null or int(gm.get("current_room_index")) != expected_r:
			all_rooms_ambient_ok = false
			detail_err = "expected room %d got %s" % [expected_r, str(gm.get("current_room_index"))]
			break
		gm.set("god_mode", true)

		var glow_l := room.get_node_or_null("TorchGlowLayer") as Node2D
		var dust_l := room.get_node_or_null("AmbientDustLayer") as Node2D
		var decor_l := room.get_node_or_null("TorchDecorLayer") as Node2D
		var amb: Dictionary = room.call("get_ambient_stats") if room.has_method("get_ambient_stats") else {}
		var we := room.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if (
			glow_l == null or glow_l.z_index != -5 or glow_l.get_child_count() != 0
			or dust_l == null or dust_l.z_index != -4 or dust_l.get_child_count() != 0
			or decor_l == null or decor_l.z_index != 1 or decor_l.get_child_count() != 0
			or int(amb.get("torch_count", -1)) < 4 or int(amb.get("torch_count", -1)) > 6
			or int(amb.get("dust_count", -1)) < 16 or int(amb.get("dust_count", -1)) > 20
			or we == null or we.environment == null or we.environment.glow_enabled
		):
			all_rooms_ambient_ok = false
			detail_err = "room %d ambient invalid: %s" % [expected_r, str(amb)]
			break

		# Verify Room 5 portals hidden vs Room 1..4 visible
		var lp := room.get_node_or_null("LeftPortal") as Node2D
		var rp := room.get_node_or_null("RightPortal") as Node2D
		if expected_r == 5:
			if (lp != null and lp.visible) or (rp != null and rp.visible):
				portal_visibility_ok = false
		else:
			if lp == null or not lp.visible or rp == null or not rp.visible:
				portal_visibility_ok = false

		# Step ambient dust and check bounds & motion in every room (including Room 2..5)
		var dust_arr := room.get("_ambient_dust") as Array
		var snap0: Vector2 = (dust_arr[0] as Dictionary).get("pos", Vector2.ZERO)
		_step_node(room, 0.30, 0.05)
		var hw := float((room.get("arena_half_size") as Vector2).x)
		var hh := float((room.get("arena_half_size") as Vector2).y)
		var snap1: Vector2 = (dust_arr[0] as Dictionary).get("pos", Vector2.ZERO)
		if snap1.is_equal_approx(snap0):
			all_rooms_ambient_ok = false
			detail_err = "room %d dust frozen during PLAYING" % expected_r
			break
		for m in dust_arr:
			var p := (m as Dictionary).get("pos", Vector2.ZERO) as Vector2
			if absf(p.x) > hw - 27.5 or absf(p.y) > hh - 27.5:
				all_rooms_ambient_ok = false
				detail_err = "room %d dust out of bounds: %s" % [expected_r, str(p)]
				break

		# Spawn active VFX in each room so peaks > 0 before transition
		vfx.call("spawn_scorch_decal", Vector2(20.0, 20.0), 32.0)
		vfx.call("spawn_enemy_death", Vector2(-30.0, 10.0), Color.ORANGE, 18.0, false)
		eb.emit_signal("player_dashed", Vector2.ZERO, Vector2.RIGHT)
		vfx.call("spawn_fractal_arc", Vector2.ZERO, Vector2(50.0, 0.0), Color.CYAN, 0.2)

		prev_layer_refs.append(weakref(glow_l))
		prev_layer_refs.append(weakref(dust_l))
		prev_layer_refs.append(weakref(decor_l))
		prev_layer_refs.append(weakref(room.get_node_or_null("VFXWorldLayer")))

		if expected_r < 5:
			var rl_check := {"ok": false}
			var on_rl := func(_ri: int, _rn: String, _ib: bool, _ie: bool) -> void:
				var st: Dictionary = vfx.call("get_debug_stats")
				rl_check["ok"] = (
					int(st.get("active_fx", -1)) == 0
					and int(st.get("peak_fx", -1)) == 0
					and int(st.get("peak_decals", -1)) == 0
					and int(st.get("peak_shards", -1)) == 0
					and int(st.get("peak_fractal_arcs", -1)) == 0
				)
			eb.connect("room_loaded", on_rl)
			gm.call("advance_to_next_room")
			await _wait_scene(4)
			if eb.is_connected("room_loaded", on_rl):
				eb.disconnect("room_loaded", on_rl)
			if not bool(rl_check["ok"]):
				all_transitions_zero_leak = false

	_check(all_rooms_ambient_ok, "VFX-P15a: Rooms 1..5 all initialize valid ambient torch/dust layers, glow_enabled=false, and active dust motion", detail_err)
	_check(portal_visibility_ok, "VFX-P15b: Rooms 1..4 show portals while Room 5 hides portals")
	_check(all_transitions_zero_leak, "VFX-P15c: Every room_loaded transition resets VFXManager active & peak counters to 0")

	# Transition to Endless Room 6 & Endless Boss Room 10
	gm.call("enter_endless_mode")
	await _wait_scene(4)
	var r6 := current_scene
	_check(
		r6 != null and int(gm.get("current_room_index")) == 6 and bool(gm.get("is_endless_mode"))
		and r6.get_node_or_null("TorchGlowLayer") != null
		and r6.get_node_or_null("AmbientDustLayer") != null
		and r6.get_node_or_null("TorchDecorLayer") != null
		and (r6.get_node_or_null("LeftPortal") as Node2D).visible,
		"VFX-P15d: Endless Room 6 has ambient layers and visible portals"
	)

	gm.set("current_room_index", 9)
	gm.call("advance_to_next_room")
	await _wait_scene(4)
	var r10 := current_scene
	_check(
		r10 != null and int(gm.get("current_room_index")) == 10
		and r10.get_node_or_null("TorchGlowLayer") != null
		and (r10.get_node_or_null("LeftPortal") as Node2D).visible,
		"VFX-P15e: Endless Boss Room 10 preserves ambient layers and visible portals"
	)

	# Test GameManager.reset_scene() ('R') resets VFXManager peaks & rebuilds atmosphere cleanly
	vfx.call("spawn_scorch_decal", Vector2.ZERO, 36.0)
	_check(int((vfx.call("get_debug_stats") as Dictionary).get("peak_decals", 0)) > 0, "VFX-P15f-setup: peak_decals > 0 before reset_scene()")
	var reset_rl_check := {"fired": false, "all_zero": false}
	var on_reset_rl := func(_ri: int, _rn: String, _ib: bool, _ie: bool) -> void:
		reset_rl_check["fired"] = true
		var st: Dictionary = vfx.call("get_debug_stats")
		reset_rl_check["all_zero"] = (
			int(st.get("active_fx", -1)) == 0
			and int(st.get("peak_fx", -1)) == 0
			and int(st.get("peak_decals", -1)) == 0
			and int(st.get("peak_burst_rings", -1)) == 0
			and int(st.get("peak_shards", -1)) == 0
			and int(st.get("peak_dash_ghosts", -1)) == 0
			and int(st.get("peak_fractal_arcs", -1)) == 0
		)
	eb.connect("room_loaded", on_reset_rl)
	gm.call("reset_scene")
	await _wait_scene(4)
	if eb.is_connected("room_loaded", on_reset_rl):
		eb.disconnect("room_loaded", on_reset_rl)
	var r10_re := current_scene
	var st_post_reset: Dictionary = vfx.call("get_debug_stats")
	_check(
		r10_re != null and r10_re.get_node_or_null("TorchGlowLayer") != null
		and bool(reset_rl_check["fired"]) and bool(reset_rl_check["all_zero"])
		and int(st_post_reset.get("peak_decals", -1)) == 0,
		"VFX-P15f: GameManager.reset_scene() resets prior VFXManager active/peaks to 0 and rebuilds ambient layers",
		"rl=%s stats=%s" % [str(reset_rl_check), str(st_post_reset)]
	)

	# Return to TitleScreen and verify zero dangling refs from prior rooms
	gm.call("return_to_title")
	await _wait_scene(4)
	var dangling := 0
	for wr in prev_layer_refs:
		if wr.get_ref() != null:
			dangling += 1
	var st_title: Dictionary = vfx.call("get_debug_stats")
	_check(
		dangling == 0
		and int(st_title.get("active_fx", -1)) == 0
		and int(st_title.get("peak_fx", -1)) == 0
		and not bool(st_title.get("world_layer_valid", true)),
		"VFX-P15g: return_to_title() leaves 0 dangling ambient/VFX layers and all stats at 0",
		"dangling=%d stats=%s" % [dangling, str(st_title)]
	)
	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 16: P5 RoomPortal Unlock While Hidden / Paused / Immediate lock() / Fallback
# ------------------------------------------------------------------------------
func _probe_16_p5_room_portal_edge_cases_and_fallback() -> void:
	print("[Probe 16] P5 RoomPortal Unlock Hidden / Paused / Immediate lock() / Fallback...")
	var gm := _gm()
	var vfx := _vfx()
	if gm == null or vfx == null:
		return

	var host := await _create_host("Probe16Host")
	var portal_packed := load("res://scenes/world/RoomPortal.tscn") as PackedScene
	_check(portal_packed != null, "VFX-P16-setup: RoomPortal.tscn loaded")
	if portal_packed == null:
		await _cleanup_scene()
		return

	# 16a. Unlock while hidden -> 0 VFXManager rings; immediate lock() -> cleans wave/motes
	var p_hid := portal_packed.instantiate() as Node2D
	host.add_child(p_hid)
	p_hid.call("setup", "rope", Vector2(-120.0, 0.0))
	p_hid.visible = false
	vfx.call("clear_all_active")
	p_hid.call("unlock")
	_check(
		int((vfx.call("get_debug_stats") as Dictionary).get("active_burst_rings", -1)) == 0
		and bool(p_hid.get("is_unlocked")),
		"VFX-P16a: Hidden portal unlock() spawns 0 VFXManager burst rings"
	)
	p_hid.call("lock")
	_check(
		float(p_hid.get("_unlock_wave_elapsed")) < 0.0
		and (p_hid.get("_unlock_motes") as Array).is_empty()
		and not bool(p_hid.get("_use_local_ring_fallback")),
		"VFX-P16b: lock() after hidden unlock() clears wave & motes"
	)

	# 16b. Visible portal unlock() while PAUSED, followed by immediate lock(), then unlock() while PAUSED
	var p_vis := portal_packed.instantiate() as Node2D
	host.add_child(p_vis)
	p_vis.call("setup", "element_wind", Vector2(120.0, 0.0))
	await process_frame

	gm.call("toggle_pause")
	_check(bool(gm.get("is_paused")), "VFX-P16c-setup: Entered PAUSED")
	vfx.call("clear_all_active")
	p_vis.call("unlock")
	_check(
		int((vfx.call("get_debug_stats") as Dictionary).get("active_burst_rings", -1)) == 1
		and (p_vis.get("_unlock_motes") as Array).size() == 7,
		"VFX-P16c: unlock() spawns 1 burst ring & 7 motes; immediate lock() clears ceremony"
	)
	p_vis.call("lock")
	_check(
		not bool(p_vis.get("is_unlocked"))
		and float(p_vis.get("_unlock_wave_elapsed")) < 0.0
		and (p_vis.get("_unlock_motes") as Array).is_empty(),
		"VFX-P16d: Immediate lock() after unlock() resets ceremony cleanly"
	)

	# Re-unlock while still PAUSED -> ceremony frozen across _process steps
	p_vis.call("unlock")
	var m0_snap: Vector2 = ((p_vis.get("_unlock_motes") as Array)[0] as Dictionary).get("pos", Vector2.ZERO)
	_step_node(p_vis, 0.40, 0.05)
	_step_node(vfx, 0.40, 0.05)
	await process_frame
	_check(
		is_equal_approx(float(p_vis.get("_unlock_wave_elapsed")), 0.0)
		and (((p_vis.get("_unlock_motes") as Array)[0] as Dictionary).get("pos", Vector2.ZERO) as Vector2).is_equal_approx(m0_snap),
		"VFX-P16e: Ceremony launched while PAUSED stays frozen until unpaused"
	)

	# Unpause -> ceremony advances & finishes cleanly
	gm.call("toggle_pause")
	_step_node(p_vis, 1.50, 0.05)
	_step_node(vfx, 1.50, 0.05)
	await process_frame
	_check(
		float(p_vis.get("_unlock_wave_elapsed")) < 0.0
		and (p_vis.get("_unlock_motes") as Array).is_empty(),
		"VFX-P16f: Unpausing lets ceremony progress to clean completion"
	)

	# 16c. Outside-tree unlock() activates _use_local_ring_fallback, and lock() clears it
	var p_out := portal_packed.instantiate() as Node2D
	p_out.call("setup", "rope", Vector2.ZERO)
	p_out.call("unlock")
	_check(bool(p_out.get("_use_local_ring_fallback")), "VFX-P16g: Outside-tree visible unlock() enables _use_local_ring_fallback")
	host.add_child(p_out)
	await process_frame # exercises _draw() with _use_local_ring_fallback == true
	p_out.call("lock")
	_check(not bool(p_out.get("_use_local_ring_fallback")), "VFX-P16h: lock() clears _use_local_ring_fallback")

	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 17: P5 VFXManager Peak Overflow + External Fractal Sync + F3 Rapid Toggles
# ------------------------------------------------------------------------------
func _probe_17_p5_vfx_peak_overflow_external_sync_and_f3_toggles() -> void:
	print("[Probe 17] P5 VFXManager Peak Overflow / External Sync / F3 Rapid Toggles...")
	var gm := _gm()
	var eb := _eb()
	var vfx := _vfx()
	if gm == null or eb == null or vfx == null:
		return

	var host := await _create_host("Probe17Host")
	vfx.call("clear_all_active")

	# 17a. External fractal arc sync + internal spawn_fractal_arc saturation -> clear external BEFORE polling stats
	vfx.call("set_external_fractal_arc_count", "arc_rope_system", 10)
	vfx.call("set_external_fractal_arc_count", "lz_zone_a", 6)
	for i in range(12):
		vfx.call("spawn_fractal_arc", Vector2(float(i) * 5.0, 0.0), Vector2(float(i) * 5.0 + 40.0, 20.0), Color.CYAN, 0.10)
	_check(int(vfx.call("get_active_fractal_arc_count")) == 24, "VFX-P17a: External(16) + internal(8/12) caps strictly at 24")

	# Clear external counts and let internal arcs expire BEFORE calling get_debug_stats()
	vfx.call("set_external_fractal_arc_count", "arc_rope_system", 0)
	vfx.call("set_external_fractal_arc_count", "lz_zone_a", 0)
	vfx.call("set_external_fractal_arc_count", "bad_negative", -50)
	_step_node(vfx, 0.20, 0.05)

	var st_ext: Dictionary = vfx.call("get_debug_stats")
	_check(
		int(st_ext.get("active_fractal_arcs", -1)) == 0
		and int(st_ext.get("peak_fractal_arcs", -1)) == 24
		and int(st_ext.get("peak_fx", -1)) >= 24,
		"VFX-P17b: peak_fractal_arcs captures 24 even after external cleared & internal expired before polling",
		str(st_ext)
	)

	# 17b. Simultaneous overflow across all 5 ring-buffers -> exact peak maxima (24, 18, 96, 16, 24, peak_fx=178)
	vfx.call("reset_debug_peaks")
	for i in range(30):
		vfx.call("spawn_scorch_decal", Vector2(float(i) * 8.0, 0.0), 30.0)
	for i in range(25):
		vfx.call("spawn_burst_ring", Vector2(float(i) * 8.0, 10.0), 8.0, 40.0, Color.GOLD, 0.25)
	for i in range(20):
		vfx.call("spawn_enemy_death", Vector2(float(i) * 8.0, -20.0), Color.RED, 18.0, true)
	for i in range(22):
		eb.emit_signal("player_dashed", Vector2(float(i) * 8.0, 20.0), Vector2.RIGHT)
	for i in range(28):
		vfx.call("spawn_fractal_arc", Vector2(float(i) * 4.0, 30.0), Vector2(float(i) * 4.0 + 30.0, 50.0), Color.VIOLET, 0.14)

	# Freeze check while PAUSED
	var st_full: Dictionary = vfx.call("get_debug_stats")
	gm.call("toggle_pause")
	_step_node(vfx, 1.0, 0.05)
	var st_paused: Dictionary = vfx.call("get_debug_stats")
	gm.call("toggle_pause")
	_check(
		st_paused == st_full
		and int(st_full.get("peak_decals", -1)) == 24
		and int(st_full.get("peak_burst_rings", -1)) == 18
		and int(st_full.get("peak_shards", -1)) == 96
		and int(st_full.get("peak_dash_ghosts", -1)) == 16
		and int(st_full.get("peak_fractal_arcs", -1)) == 24
		and int(st_full.get("peak_fx", -1)) == 178,
		"VFX-P17c: Simultaneous ring-buffer overflow captures exact 178 peak_fx & stays frozen under PAUSED",
		str(st_full)
	)

	# 17c. Standalone HUD without ObjectPool fallback safety
	var hud_standalone := (load("res://scenes/ui/HUD.gd") as Script).new() as CanvasLayer
	host.add_child(hud_standalone)
	await process_frame
	hud_standalone.call("_refresh_debug_panel", self)
	var standalone_txt := str(hud_standalone.call("get_debug_text"))
	_check(
		standalone_txt.contains("未挂载 ObjectPool") and standalone_txt.contains("VFX池 -> FX:"),
		"VFX-P17d: Standalone HUD without ObjectPool falls back safely and still renders VFX池 line"
	)

	await _cleanup_scene()

	# 17d. DungeonRoom/HUD rapid F3 toggles (including while PAUSED!)
	gm.call("start_new_run", 1, false)
	await _wait_scene(4)
	var room := current_scene
	var hud := room.get_node_or_null("HUD")
	_check(room != null and hud != null, "VFX-P17e-setup: DungeonRoom & HUD loaded")
	if hud != null:
		vfx.call("spawn_scorch_decal", Vector2.ZERO, 32.0)
		gm.call("toggle_pause")
		_send_action("toggle_debug", true)
		Input.flush_buffered_events()
		var vis1 := bool(hud.call("is_debug_panel_visible"))
		var txt1 := str(hud.call("get_debug_text"))
		_send_action("toggle_debug", false)
		Input.flush_buffered_events()

		_send_action("toggle_debug", true)
		Input.flush_buffered_events()
		var vis2 := bool(hud.call("is_debug_panel_visible"))
		_send_action("toggle_debug", false)
		Input.flush_buffered_events()

		_send_action("toggle_debug", true)
		Input.flush_buffered_events()
		var vis3 := bool(hud.call("is_debug_panel_visible"))
		var txt3 := str(hud.call("get_debug_text"))
		_send_action("toggle_debug", false)
		Input.flush_buffered_events()
		gm.call("toggle_pause")

		_check(
			vis1 and not vis2 and vis3
			and txt1.contains("ObjectPool -> Active:")
			and txt1.contains("VFX池 -> FX:") and txt3.contains("峰值"),
			"VFX-P17e: Rapid F3 toggles work immediately even while PAUSED in DungeonRoom/HUD"
		)

	# 17e. Stage1Arena/DebugOverlay rapid F3 toggles
	gm.call("enter_sandbox")
	await _wait_scene(4)
	var arena := current_scene
	var dbg := arena.get_node_or_null("DebugOverlay")
	_check(arena != null and dbg != null, "VFX-P17f-setup: Stage1Arena & DebugOverlay loaded")
	if dbg != null:
		var panel := dbg.get("_panel") as Control
		var lbl := dbg.get("_info_label") as Label
		var init_vis := panel.visible
		# Toggle off
		_send_action("toggle_debug", true)
		Input.flush_buffered_events()
		var after_off := panel.visible
		_send_action("toggle_debug", false)
		Input.flush_buffered_events()

		vfx.call("spawn_enemy_death", Vector2(20.0, 20.0), Color.CYAN, 20.0, false)
		var st_a: Dictionary = vfx.call("get_debug_stats")

		# Toggle on while PAUSED
		gm.call("toggle_pause")
		_send_action("toggle_debug", true)
		Input.flush_buffered_events()
		var after_on := panel.visible
		var txt_on := lbl.text
		_send_action("toggle_debug", false)
		Input.flush_buffered_events()
		gm.call("toggle_pause")

		_check(
			init_vis and not after_off and after_on
			and txt_on.contains("VFX池 -> FX:")
			and txt_on.contains(str(int(st_a.get("peak_fx", -1)))),
			"VFX-P17f: Rapid F3 toggles in Stage1Arena/DebugOverlay update VFX池 immediately even while PAUSED"
		)

	await _cleanup_scene()
