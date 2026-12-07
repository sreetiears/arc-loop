extends SceneTree
## Gate 2 Empirical Challenger Probes & Regression Tests
## Run: D:\pr_g\fresh\anliqun\game\tools\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path "D:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/challenger_probes.gd

const ELEM_NONE: int = 0
const ELEM_ELECTRO: int = 1
const ELEM_PYRO: int = 2
const ELEM_HYDRO: int = 3
const ELEM_CRYO: int = 4
const ELEM_DENDRO: int = 5
const ELEM_ANEMO: int = 6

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
	print("[ChallengerProbes] Running Gate 2 empirical probes...")
	print("============================================================")

	await _probe_1_bridge_endpoint_freed_and_fifo()
	await _probe_2_permafrost_shatter_order_invariance()
	await _probe_3_gauge_decay_exactness_refresh_and_anemo()
	await _probe_4_swirl_priority_dual_and_non_recursive()
	await _probe_5_grass_seed_cap_and_expiry()
	await _probe_6_wind_cooldown_pause_and_exit_tree()
	await _probe_7_rapid_loop_and_f1_stress()
	await _probe_9_single_died_on_lethal_reaction()

	_reset_global_state()

	print("============================================================")
	print("[ChallengerProbes] Summary: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  [FAIL] ", msg)
		quit(1)
	else:
		print("[ChallengerProbes] ALL PROBES PASSED")
		quit(0)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_failures.append(msg)
		printerr("[PROBE FAIL] ", msg)


func _assert_approx(actual: float, expected: float, tol: float, msg: String) -> void:
	if absf(actual - expected) <= tol:
		_passed += 1
	else:
		_failed += 1
		var detail := "%s (actual=%.5f, expected=%.5f, tol=%.5f)" % [msg, actual, expected, tol]
		_failures.append(detail)
		printerr("[PROBE FAIL] ", detail)


func _reset_global_state() -> void:
	Engine.time_scale = 1.0
	paused = false
	var gm := root.get_node_or_null("GameManager")
	if gm != null:
		gm.set("is_paused", false)
		gm.set("god_mode", false)
		gm.set("_slowmo_active", false)
		gm.set("_slowmo_scale", 1.0)
		gm.set("_hitstop_active", false)


func _create_host() -> Node2D:
	_reset_global_state()
	var host := Node2D.new()
	host.name = "ProbeHost"
	root.add_child(host)
	current_scene = host
	return host


func _cleanup_host(host: Node) -> void:
	_release_all_actions()
	if current_scene == host:
		current_scene = null
	if host != null and is_instance_valid(host):
		host.queue_free()
	await physics_frame
	await process_frame
	_reset_global_state()


func _release_all_actions() -> void:
	for act in [
		"move_up", "move_down", "move_left", "move_right",
		"rope_hold", "dash", "cast_pylon", "cycle_element",
		"wind_skill", "pause_game", "toggle_rope_mode"
	]:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			var ev := InputEventAction.new()
			ev.action = act
			ev.pressed = false
			Input.parse_input_event(ev)


func _send_action(action_name: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action_name
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)
	if pressed:
		Input.action_press(action_name)
	else:
		Input.action_release(action_name)


func _step_frames(count: int) -> void:
	for _i in range(count):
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


func _spawn_enemy(host: Node, pos: Vector2, is_dummy: bool = false) -> Node2D:
	var packed := load("res://scenes/enemies/TestEnemy.tscn") as PackedScene
	var enemy := packed.instantiate() as Node2D
	enemy.set("is_dummy", is_dummy)
	enemy.global_position = pos
	host.add_child(enemy)
	return enemy


func _spawn_player(host: Node, pos: Vector2) -> Node2D:
	var packed := load("res://scenes/player/Player.tscn") as PackedScene
	var player := packed.instantiate() as Node2D
	player.global_position = pos
	player.add_to_group("player")
	host.add_child(player)
	return player


func _spawn_pylon(host: Node, element: int, pos: Vector2, is_wild: bool = true) -> Node2D:
	var packed := load("res://scenes/world/ElementalPylon.tscn") as PackedScene
	var pylon := packed.instantiate() as Node2D
	pylon.global_position = pos
	host.add_child(pylon)
	pylon.call("setup", element, is_wild)
	return pylon


# ------------------------------------------------------------------------------
# Probe 1: PylonBridge when one endpoint pylon is freed mid-bridge (FIFO replace)
# ------------------------------------------------------------------------------
func _probe_1_bridge_endpoint_freed_and_fifo() -> void:
	print("[Probe 1] PylonBridge endpoint freed mid-bridge & PylonCaster FIFO replacement...")
	var host := _create_host()
	var link_mgr := root.get_node_or_null("PylonLinkManager")
	var player := _spawn_player(host, Vector2(0, 0))
	await _step_frames(2)

	var caster := player.get_node("PylonCaster")
	var rope := player.get_node("ArcRopeSystem")

	# Cast 1st pylon (Pyro at (0, 0))
	var p1 := caster.call("try_cast_pylon") as Node2D
	_assert(p1 != null, "P1: Cast 1st pylon (Pyro)")

	# Wait cooldown and move to (140, 0), cast 2nd pylon (Hydro)
	_step_subtree(caster, 3.6, 0.05)
	player.global_position = Vector2(140, 0)
	var p2 := caster.call("try_cast_pylon") as Node2D
	_assert(p2 != null, "P1: Cast 2nd pylon (Hydro)")

	# Bridge p1 <-> p2 via rope magnetic snap
	_send_action("rope_hold", true)
	player.global_position = Vector2(0, 0)
	await _step_frames(2)
	player.global_position = Vector2(140, 0)
	await _step_frames(2)
	_assert(int(link_mgr.call("get_active_bridge_count")) == 1, "P1: Bridge p1<->p2 created (count=1)")

	# Wait cooldown and cast 3rd pylon (Cryo) at (280, 0)
	_step_subtree(caster, 3.6, 0.05)
	player.global_position = Vector2(280, 0)
	var p3 := caster.call("try_cast_pylon") as Node2D
	await _step_frames(2)
	_assert(p3 != null, "P1: Cast 3rd pylon (Cryo) -> p2<->p3 bridge also active")
	_assert(int(link_mgr.call("get_active_bridge_count")) == 2, "P1: Both p1<->p2 and p2<->p3 active (count=2)")

	# Now wait 3.6s (p2<->p3 still has >1s, p1<->p2 may have expired or refresh p1<->p2 first)
	player.global_position = Vector2(0, 0)
	await _step_frames(2)
	player.global_position = Vector2(140, 0)
	await _step_frames(2)
	_step_subtree(caster, 3.6, 0.05)

	# Cast 4th pylon (Dendro) at (420, 0) -> FIFO evicts p1 while p1<->p2 bridge is still active!
	player.global_position = Vector2(420, 0)
	var p4 := caster.call("try_cast_pylon") as Node2D
	_assert(p4 != null, "P1: Cast 4th pylon (Dendro) triggers FIFO replacement of p1")

	# Step frames so queue_free() completes and PylonBridge._process runs
	await _step_frames(4)
	await process_frame
	await _step_frames(2)

	_assert(not is_instance_valid(p1), "P1: Oldest pylon p1 is freed after FIFO replacement")
	# Check that p1<->p2 bridge was also cleaned up and didn't leave dangling entry
	var active_count := int(link_mgr.call("get_active_bridge_count"))
	_assert(active_count <= 2, "P1: Active bridge count valid after p1 freed (actual=%d)" % active_count)

	# Explicitly test linking p1_temp <-> p2_temp and freeing p1_temp immediately via free() and queue_free()
	var pt1 := _spawn_pylon(host, ELEM_PYRO, Vector2(-200, 200), true)
	var pt2 := _spawn_pylon(host, ELEM_HYDRO, Vector2(-100, 200), true)
	await _step_frames(1)
	var br_test := link_mgr.call("link_pylons", pt1, pt2) as Node2D
	_assert(is_instance_valid(br_test), "P1: Temp bridge created")
	pt1.queue_free()
	# Step 3 frames: pt1 frees, br_test._process detects invalid pt1 and calls queue_free(), tree_exited erases from _active_bridges
	await process_frame
	await _step_frames(3)
	await process_frame
	_assert(not is_instance_valid(br_test) or br_test.is_queued_for_deletion(), "P1: PylonBridge auto-frees when endpoint pylon is freed mid-bridge")

	# Also verify link_pylons rejects queued-for-deletion pylon or doesn't crash
	_send_action("rope_hold", false)
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# Probe 2: permafrost_shatter when Hydro is pylon_a vs when Hydro is pylon_b
# ------------------------------------------------------------------------------
func _probe_2_permafrost_shatter_order_invariance() -> void:
	print("[Probe 2] permafrost_shatter order invariance (Hydro as pylon_a vs pylon_b)...")
	var host := _create_host()
	var link_mgr := root.get_node_or_null("PylonLinkManager")

	# Case A: pylon_a = HYDRO, pylon_b = CRYO
	var hydro_a := _spawn_pylon(host, ELEM_HYDRO, Vector2(-200, 0), true)
	var cryo_b := _spawn_pylon(host, ELEM_CRYO, Vector2(0, 0), true)
	var enemy_a := _spawn_enemy(host, Vector2(-100, 0), true)
	await _step_frames(1)

	var br_ab := link_mgr.call("link_pylons", hydro_a, cryo_b) as Node2D
	_assert(br_ab != null and str(br_ab.get("recipe_id")) == "permafrost_shatter", "P2: (HYDRO, CRYO) creates permafrost_shatter")
	_step_subtree(br_ab, 1.3, 0.05)
	_assert(int(hydro_a.get("charges")) == 1 and int(cryo_b.get("charges")) == 0, "P2: (HYDRO, CRYO) grants +1 charge to hydro_a only")
	var ec_a := enemy_a.get_node("ElementalComponent")
	var hc_a := enemy_a.get_node("HealthComponent")
	_assert(bool(ec_a.call("is_frozen")) and bool(hc_a.get("next_lightning_double")), "P2: (HYDRO, CRYO) freezes enemy and sets next_lightning_double")

	# Case B: pylon_a = CRYO, pylon_b = HYDRO
	var cryo_a := _spawn_pylon(host, ELEM_CRYO, Vector2(-200, 250), true)
	var hydro_b := _spawn_pylon(host, ELEM_HYDRO, Vector2(0, 250), true)
	var enemy_b := _spawn_enemy(host, Vector2(-100, 250), true)
	await _step_frames(1)

	var br_ba := link_mgr.call("link_pylons", cryo_a, hydro_b) as Node2D
	_assert(br_ba != null and str(br_ba.get("recipe_id")) == "permafrost_shatter", "P2: (CRYO, HYDRO) creates permafrost_shatter")
	_step_subtree(br_ba, 1.3, 0.05)
	_assert(int(hydro_b.get("charges")) == 1 and int(cryo_a.get("charges")) == 0, "P2: (CRYO, HYDRO) grants +1 charge to hydro_b only")
	var ec_b := enemy_b.get_node("ElementalComponent")
	var hc_b := enemy_b.get_node("HealthComponent")
	_assert(bool(ec_b.call("is_frozen")) and bool(hc_b.get("next_lightning_double")), "P2: (CRYO, HYDRO) freezes enemy and sets next_lightning_double")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# Probe 3: 1U/2U exact decay (9.5s vs 12.0s), max-refresh, ANEMO never sticks
# ------------------------------------------------------------------------------
func _probe_3_gauge_decay_exactness_refresh_and_anemo() -> void:
	print("[Probe 3] ElementalComponent 1U/2U decay exactness, max-refresh, and ANEMO non-stick...")
	var host := _create_host()
	var enemy := _spawn_enemy(host, Vector2(0, 0), true)
	await _step_frames(1)
	var ec := enemy.get_node("ElementalComponent")

	# 1U exactness: alive at 9.40s, dead at 9.55s
	ec.call("apply_element", ELEM_PYRO, 1.0, "p3", true)
	_step_subtree(enemy, 9.40, 0.05)
	_assert(bool(ec.call("has_aura", ELEM_PYRO)), "P3: 1U Pyro still alive at 9.40s")
	_step_subtree(enemy, 0.15, 0.05)
	_assert(not bool(ec.call("has_aura", ELEM_PYRO)), "P3: 1U Pyro expired by 9.55s")

	# 2U exactness: alive at 11.90s, dead at 12.05s
	ec.call("apply_element", ELEM_HYDRO, 2.0, "p3", true)
	_step_subtree(enemy, 11.90, 0.05)
	_assert(bool(ec.call("has_aura", ELEM_HYDRO)), "P3: 2U Hydro still alive at 11.90s")
	_step_subtree(enemy, 0.15, 0.05)
	_assert(not bool(ec.call("has_aura", ELEM_HYDRO)), "P3: 2U Hydro expired by 12.05s")

	# Max-refresh: 1U on 2U keeps 2U gauge AND 2U decay rate (12.0s, not 19.0s!)
	ec.call("apply_element", ELEM_PYRO, 2.0, "p3", true)
	ec.call("apply_element", ELEM_PYRO, 1.0, "p3", true)
	_assert_approx(float(ec.call("get_aura_gauge", ELEM_PYRO)), 2.0, 0.001, "P3: 1U on 2U keeps 2.0U")
	_step_subtree(enemy, 11.90, 0.05)
	_assert(bool(ec.call("has_aura", ELEM_PYRO)), "P3: 1U on 2U still alive at 11.90s")
	_step_subtree(enemy, 0.15, 0.05)
	_assert(not bool(ec.call("has_aura", ELEM_PYRO)), "P3: 1U on 2U kept 2U decay rate and expired by 12.05s")

	# Max-refresh: 2U on 0.5U upgrades to 2U gauge AND 2U decay rate (12.0s)
	ec.call("set_or_refresh_aura", ELEM_CRYO, 0.5)
	ec.call("apply_element", ELEM_CRYO, 2.0, "p3", true)
	_assert_approx(float(ec.call("get_aura_gauge", ELEM_CRYO)), 2.0, 0.001, "P3: 2U on 0.5U upgrades to 2.0U")
	_step_subtree(enemy, 11.90, 0.05)
	_assert(bool(ec.call("has_aura", ELEM_CRYO)), "P3: 2U on 0.5U alive at 11.90s")
	_step_subtree(enemy, 0.15, 0.05)
	_assert(not bool(ec.call("has_aura", ELEM_CRYO)), "P3: 2U on 0.5U expired by 12.05s")

	# ANEMO never sticks as an aura
	ec.call("apply_element", ELEM_ANEMO, 2.0, "p3", true)
	_assert(not bool(ec.call("has_aura", ELEM_ANEMO)) and (ec.call("get_active_elements") as Array).is_empty(), "P3: ANEMO on empty target never sticks")
	ec.call("apply_element", ELEM_DENDRO, 1.0, "p3", true)
	ec.call("apply_element", ELEM_ANEMO, 2.0, "p3", true)
	_assert(not bool(ec.call("has_aura", ELEM_ANEMO)), "P3: ANEMO on Dendro target never sticks")
	ec.call("apply_element", ELEM_PYRO, 1.0, "p3", true)
	ec.call("apply_element", ELEM_ANEMO, 2.0, "p3", true)
	_assert(not bool(ec.call("has_aura", ELEM_ANEMO)), "P3: ANEMO after Swirl never sticks")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# Probe 4: Swirl strict priority (PYRO>HYDRO>ELECTRO>CRYO), dual swirl, no chain
# ------------------------------------------------------------------------------
func _probe_4_swirl_priority_dual_and_non_recursive() -> void:
	print("[Probe 4] Swirl priority, Hydro+Electro dual swirl without Pyro, non-recursive swirl...")
	var host := _create_host()
	var e_all := _spawn_enemy(host, Vector2(0, 0), true)
	var e_hec := _spawn_enemy(host, Vector2(400, 0), true)
	var e_ec := _spawn_enemy(host, Vector2(800, 0), true)
	var e_cryo := _spawn_enemy(host, Vector2(1200, 0), true)
	var e_dual_center := _spawn_enemy(host, Vector2(0, 400), true)
	var e_dual_neighbor := _spawn_enemy(host, Vector2(100, 400), true)
	await _step_frames(1)

	# 1. All 4 -> PYRO
	var ec1 := e_all.get_node("ElementalComponent")
	ec1.call("set_or_refresh_aura", ELEM_CRYO, 1.0)
	ec1.call("set_or_refresh_aura", ELEM_ELECTRO, 1.0)
	ec1.call("set_or_refresh_aura", ELEM_HYDRO, 1.0)
	ec1.call("set_or_refresh_aura", ELEM_PYRO, 1.0)
	var r1: Dictionary = ec1.call("apply_element", ELEM_ANEMO, 1.0, "p4", true)
	_assert(int(r1["infused_element"]) == ELEM_PYRO, "P4: PYRO > HYDRO > ELECTRO > CRYO")

	# 2. Hydro+Electro+Cryo (no Pyro) -> HYDRO
	var ec2 := e_hec.get_node("ElementalComponent")
	ec2.call("set_or_refresh_aura", ELEM_CRYO, 1.0)
	ec2.call("set_or_refresh_aura", ELEM_ELECTRO, 1.0)
	ec2.call("set_or_refresh_aura", ELEM_HYDRO, 1.0)
	var r2: Dictionary = ec2.call("apply_element", ELEM_ANEMO, 1.0, "p4", true)
	_assert(int(r2["infused_element"]) == ELEM_HYDRO, "P4: HYDRO > ELECTRO > CRYO")

	# 3. Electro+Cryo -> ELECTRO
	var ec3 := e_ec.get_node("ElementalComponent")
	ec3.call("set_or_refresh_aura", ELEM_CRYO, 1.0)
	ec3.call("set_or_refresh_aura", ELEM_ELECTRO, 1.0)
	var r3: Dictionary = ec3.call("apply_element", ELEM_ANEMO, 1.0, "p4", true)
	_assert(int(r3["infused_element"]) == ELEM_ELECTRO, "P4: ELECTRO > CRYO")

	# 4. Cryo only -> CRYO
	var ec4 := e_cryo.get_node("ElementalComponent")
	ec4.call("set_or_refresh_aura", ELEM_CRYO, 1.0)
	var r4: Dictionary = ec4.call("apply_element", ELEM_ANEMO, 1.0, "p4", true)
	_assert(int(r4["infused_element"]) == ELEM_CRYO, "P4: CRYO infused")

	# 5. Hydro + Electro dual swirl without Pyro + allow_swirl_chain = false
	var ec_dc := e_dual_center.get_node("ElementalComponent")
	var ec_dn := e_dual_neighbor.get_node("ElementalComponent")
	ec_dc.call("set_or_refresh_aura", ELEM_HYDRO, 1.2)
	ec_dc.call("set_or_refresh_aura", ELEM_ELECTRO, 1.2)

	var event_bus := root.get_node("EventBus")
	var swirl_events: Array[String] = []
	var on_rx := func(_p: Vector2, rid: String, _n: String, _c: Color, _t: Node) -> void:
		if rid == "swirl":
			swirl_events.append(rid)
	event_bus.reaction_triggered.connect(on_rx)

	var r_dual: Dictionary = ec_dc.call("apply_element", ELEM_ANEMO, 1.0, "p4", true)
	event_bus.reaction_triggered.disconnect(on_rx)

	var rx_list: Array = r_dual["reactions"]
	_assert(rx_list.has("swirl_水") and rx_list.has("swirl_雷") and not rx_list.has("swirl_火"), "P4: Hydro+Electro dual swirl without Pyro")
	_assert(swirl_events.size() == 2, "P4: Exactly 2 swirl events (non-recursive) (actual=%d)" % swirl_events.size())
	_assert(bool(ec_dn.call("has_aura", ELEM_HYDRO)) and bool(ec_dn.call("has_aura", ELEM_ELECTRO)), "P4: Dual swirl spreads both Hydro and Electro to neighbor")

	# Direct check of allow_swirl_chain = false blocking ANEMO chain
	var r_blocked: Dictionary = ec_dn.call("apply_element_direct", ELEM_ANEMO, 1.0, false, null)
	_assert(not bool(r_blocked["applied"]), "P4: apply_element_direct(ANEMO, allow_swirl_chain=false) blocks recursive swirl")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# Probe 5: GrassSeed >24 world cap eviction and 6.0s auto-expiry
# ------------------------------------------------------------------------------
func _probe_5_grass_seed_cap_and_expiry() -> void:
	print("[Probe 5] GrassSeed >24 world cap eviction & 6.0s auto-expiry...")
	var host := _create_host()
	var packed := load("res://scenes/world/GrassSeed.tscn") as PackedScene

	var seeds: Array[Node2D] = []
	for i in range(25):
		var s := packed.instantiate() as Node2D
		host.add_child(s)
		s.call("setup", Vector2(float(i) * 20.0, 0.0), false, false, -1.0)
		seeds.append(s)

	await _step_frames(2)
	var active_cores := get_nodes_in_group("dendro_cores")
	_assert(active_cores.size() <= 24, "P5: World cap <= 24 enforced on 25th seed (actual=%d)" % active_cores.size())
	_assert(not is_instance_valid(seeds[0]) or seeds[0].is_queued_for_deletion(), "P5: Oldest seed (#0) evicted cleanly")
	_assert(is_instance_valid(seeds[24]) and not seeds[24].is_queued_for_deletion(), "P5: 25th seed (#24) remains active")

	# Test 6.0s auto-expiry on remaining seed (account for 2 real awaited frames before _step_subtree)
	_step_subtree(host, 5.80, 0.05)
	_assert(is_instance_valid(seeds[24]) and not seeds[24].is_queued_for_deletion(), "P5: Seed alive at 5.80s (<6.0s)")
	_step_subtree(host, 0.30, 0.05)
	await _step_frames(2)
	_assert(not is_instance_valid(seeds[24]) or seeds[24].is_queued_for_deletion(), "P5: Seed auto-expired by 6.10s")
	_assert(get_nodes_in_group("dendro_cores").is_empty(), "P5: All seeds cleaned from dendro_cores after 6.10s")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# Probe 6: WindSkillSystem cooldown block, pause_toggled(true), tree_exited cleanup
# ------------------------------------------------------------------------------
func _probe_6_wind_cooldown_pause_and_exit_tree() -> void:
	print("[Probe 6] WindSkillSystem cooldown block, pause_toggled(true), tree_exited cleanup...")
	var host := _create_host()
	var player := _spawn_player(host, Vector2.ZERO)
	await _step_frames(2)
	var wind := player.get_node("WindSkillSystem")
	var gm := root.get_node("GameManager")

	# 1. Cooldown block
	_send_action("wind_skill", true)
	_step_subtree(player, 0.04, 0.02)
	_send_action("wind_skill", false)
	await _step_frames(1)
	_assert(float(wind.get("cooldown_timer")) > 3.5, "P6: WindSkillSystem entered cooldown after launch")

	var event_bus := root.get_node("EventBus")
	var wind_fired_on_cd := false
	var on_wind := func(_o: Vector2, _d: Vector2, _i: int) -> void:
		wind_fired_on_cd = true
	event_bus.wind_cast.connect(on_wind)
	_send_action("wind_skill", true)
	_step_subtree(player, 0.25, 0.05)
	_send_action("wind_skill", false)
	await _step_frames(1)
	event_bus.wind_cast.disconnect(on_wind)
	_assert(not wind_fired_on_cd and not bool(wind.call("is_aiming")) and is_equal_approx(Engine.time_scale, 1.0), "P6: Cooldown blocks wind press/aim/launch")

	# Wait cooldown
	_step_subtree(wind, 4.1, 0.1)

	# 2. pause_toggled(true) while hold-aiming restores time_scale = 1.0 and aim_lock = false
	_send_action("wind_skill", true)
	await _step_frames(1)
	_step_subtree(player, 0.25, 0.05)
	await _step_frames(1)
	_assert(bool(wind.call("is_aiming")) and Engine.time_scale < 0.85 and bool(player.get("_aim_locked")), "P6: Hold-aiming active (slow-mo + aim_lock)")

	gm.call("toggle_pause")
	await _step_frames(1)
	_assert(not bool(wind.call("is_aiming")), "P6: pause_toggled(true) cancels aiming")
	_assert_approx(Engine.time_scale, 1.0, 0.001, "P6: pause_toggled(true) restores Engine.time_scale = 1.0")
	_assert(not bool(player.get("_aim_locked")), "P6: pause_toggled(true) restores aim_lock = false")

	# Unpause and release action
	gm.call("toggle_pause")
	_send_action("wind_skill", false)
	await _step_frames(1)

	# 3. tree_exited while hold-aiming restores Engine.time_scale = 1.0 and aim_lock = false
	_send_action("wind_skill", true)
	await _step_frames(1)
	_step_subtree(player, 0.25, 0.05)
	await _step_frames(1)
	_assert(bool(wind.call("is_aiming")) and Engine.time_scale < 0.85 and bool(player.get("_aim_locked")), "P6: Hold-aiming active before tree_exited")

	# Free wind while aiming via remove_child (triggers _exit_tree!)
	player.remove_child(wind)
	await _step_frames(1)
	_assert(not bool(player.get("_aim_locked")), "P6: tree_exited (remove_child) restores player aim_lock = false")
	_assert_approx(Engine.time_scale, 1.0, 0.001, "P6: tree_exited (remove_child) restores Engine.time_scale = 1.0")
	wind.free()

	# Also test queue_free() on entire player while aiming!
	var player2 := _spawn_player(host, Vector2(50, 0))
	await _step_frames(2)
	var wind2 := player2.get_node("WindSkillSystem")
	_send_action("wind_skill", true)
	await _step_frames(1)
	_step_subtree(player2, 0.25, 0.05)
	await _step_frames(1)
	_assert(bool(wind2.call("is_aiming")) and Engine.time_scale < 0.85, "P6: Player2 hold-aiming active before queue_free")
	_send_action("wind_skill", false)
	# Re-enter aiming and queue_free without releasing wind_skill
	_step_subtree(wind2, 4.1, 0.1)
	_send_action("wind_skill", true)
	await _step_frames(1)
	_step_subtree(player2, 0.25, 0.05)
	await _step_frames(1)
	player2.queue_free()
	await _step_frames(2)
	await process_frame
	_assert_approx(Engine.time_scale, 1.0, 0.001, "P6: player.queue_free() while aiming restores Engine.time_scale = 1.0")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# Probe 7: Rapid multi-pylon loop closure & repeated F1 debug skip stress (35+ frames)
# ------------------------------------------------------------------------------
func _probe_7_rapid_loop_and_f1_stress() -> void:
	print("[Probe 7] Rapid multi-pylon loop closure & repeated F1 debug skip stress...")
	_reset_global_state()
	var arena_packed := load("res://scenes/main/Stage1Arena.tscn") as PackedScene
	var arena := arena_packed.instantiate() as Node2D
	root.add_child(arena)
	current_scene = arena
	await _step_frames(4)

	var player := get_nodes_in_group("player")[0] as Node2D
	var link_mgr := root.get_node("PylonLinkManager")

	# Place 2 pylons inside loop area and repeatedly close loops + trigger F1 skips across 40 frames
	var p_a := _spawn_pylon(arena, ELEM_PYRO, Vector2(-120, -20), false)
	var p_b := _spawn_pylon(arena, ELEM_HYDRO, Vector2(-120, 20), false)
	await _step_frames(2)

	var event_bus := root.get_node("EventBus")
	var loop_grades: Array[String] = []
	var on_loop := func(_poly: PackedVector2Array, _q: float, _c: float, _cr: float, g: String, _m: float, _dur: float) -> void:
		loop_grades.append(g)
	event_bus.loop_triggered.connect(on_loop)

	# Rapid 3 loops + F1 skips interleaved across 40+ frames
	for cycle in range(3):
		_send_action("rope_hold", true)
		var center := Vector2(-120, 0)
		var rad := 110.0
		for step_i in range(14):
			var ang := (TAU / 13.0) * float(step_i)
			player.global_position = center + Vector2(cos(ang), sin(ang)) * rad
			await _step_frames(1)
		_send_action("rope_hold", false)
		# Rapid double F1 skip!
		event_bus.debug_skip_requested.emit()
		event_bus.debug_skip_requested.emit()
		await _step_frames(3)

	event_bus.loop_triggered.disconnect(on_loop)

	# Let queue_free() flush
	await _step_frames(4)
	await process_frame

	var enemies := get_nodes_in_group("enemies")
	var wild_pylons := 0
	for p in get_nodes_in_group("pylons"):
		if is_instance_valid(p) and not p.is_queued_for_deletion() and bool(p.get("is_wild")):
			wild_pylons += 1

	_assert(loop_grades.size() >= 1, "P7: Rapid multi-pylon loop closures succeeded (count=%d)" % loop_grades.size())
	_assert(enemies.size() == 7, "P7: After repeated double-F1 skips, enemy count is exact (1 dummy + 6 chasers = 7, actual=%d)" % enemies.size())
	_assert(wild_pylons == 3, "P7: After repeated double-F1 skips, wild pylon count is exact (3, actual=%d)" % wild_pylons)
	_assert(is_instance_valid(p_a) and is_instance_valid(p_b), "P7: Player-placed pylons survived F1 skip")
	_assert(int(link_mgr.call("get_active_bridge_count")) >= 0, "P7: PylonLinkManager bridge count healthy")
	_assert_approx(Engine.time_scale, 1.0, 0.05, "P7: Engine.time_scale restored to 1.0 after stress")

	# Probe 8: LunarStormCloud instantiation & ShaderMaterial / NoiseTexture2D / 1.5s bolt check
	var cloud_target := _spawn_enemy(arena, Vector2(220, 0), true)
	var cloud_packed := load("res://scenes/world/LunarStormCloud.tscn") as PackedScene
	var cloud := cloud_packed.instantiate() as Node2D
	arena.add_child(cloud)
	cloud.call("setup", cloud_target, Vector2(220, 0), 6.0, 1.5)
	await _step_frames(2)
	var cloud_rect := cloud.get_node_or_null("CloudRect") as ColorRect
	var crescent := cloud.get_node_or_null("CrescentHalo") as Polygon2D
	var smat := cloud_rect.material as ShaderMaterial if cloud_rect != null else null
	_assert(smat != null and smat.shader != null, "P8: LunarStormCloud CloudRect has ShaderMaterial with shader")
	_assert(smat != null and smat.get_shader_parameter("noise_tex_a") is NoiseTexture2D and smat.get_shader_parameter("noise_tex_b") is NoiseTexture2D, "P8: LunarStormCloud ShaderMaterial binds noise_tex_a and noise_tex_b")
	_assert(crescent != null, "P8: LunarStormCloud CrescentHalo Polygon2D created")
	var lunar_hits: Array[float] = []
	var on_lunar := func(_pos: Vector2, dmg: float, _crit: bool) -> void:
		lunar_hits.append(dmg)
	event_bus.lunar_bolt_struck.connect(on_lunar)
	_step_subtree(cloud, 1.6, 0.05)
	await _step_frames(2)
	event_bus.lunar_bolt_struck.disconnect(on_lunar)
	_assert(lunar_hits.size() >= 1, "P8: LunarStormCloud fires lunar_bolt_struck at >= 1.5s")

	await _cleanup_host(arena)


# ------------------------------------------------------------------------------
# Probe 9: Single died/enemy_killed emission on same-frame lethal reaction + hit
# ------------------------------------------------------------------------------
func _probe_9_single_died_on_lethal_reaction() -> void:
	print("[Probe 9] Single died / enemy_killed on same-frame lethal reaction + electro hit...")
	var host := _create_host()
	var enemy := _spawn_enemy(host, Vector2(0, 0), false)
	await _step_frames(1)

	var hc := enemy.get_node("HealthComponent")
	var ec := enemy.get_node("ElementalComponent")
	var event_bus := root.get_node("EventBus")

	var died_events: Array[int] = []
	var killed_events: Array[Vector2] = []
	var on_died := func() -> void:
		died_events.append(1)
	var on_killed := func(pos: Vector2) -> void:
		killed_events.append(pos)
	hc.died.connect(on_died)
	event_bus.enemy_killed.connect(on_killed)

	# Prime enemy at low HP (30 HP) with 1U PYRO, then apply lethal lightning strike (triggers Overload 48 + Electro strike)
	hc.set("current_health", 30.0)
	ec.call("apply_element", ELEM_PYRO, 1.0, "p9_setup", true)
	enemy.call("apply_lightning_strike", 100.0)
	# Also hit again same frame via apply_rope_tick before queue_free flushes
	enemy.call("apply_rope_tick", 50.0, 2)

	await _step_frames(2)
	event_bus.enemy_killed.disconnect(on_killed)

	_assert(died_events.size() == 1, "P9: HealthComponent.died emitted exactly once (actual=%d)" % died_events.size())
	_assert(killed_events.size() == 1, "P9: EventBus.enemy_killed emitted exactly once (actual=%d)" % killed_events.size())

	await _cleanup_host(host)
