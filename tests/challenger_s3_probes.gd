extends SceneTree
## Gate 2 Stage 3 Empirical Challenger Probes & Regression Tests
## Run: d:\pr_g\fresh\anliqun\game\tools\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path "d:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/challenger_s3_probes.gd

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
	print("[ChallengerS3Probes] Running Stage 3 Gate 2 empirical probes...")
	print("============================================================")

	await _probe_1_prewarm_pool_group_leak_and_boss_summon()
	await _probe_2_object_pool_same_frame_release_acquire_collision()
	await _probe_3_multi_room_and_endless_transition_stress()
	await _probe_4_pause_draft_cut_hitstop_interactions()
	await _probe_5_upgrade_draft_and_stacking_boundaries()
	await _probe_6_boss_phase2_shields_projectiles_godmode()
	await _probe_7_room_spawns_and_obstacle_avoidance()
	await _probe_8_sandbox_flow_and_upgrade_isolation()

	await _cleanup_scene()
	_reset_all()

	print("============================================================")
	print("[ChallengerS3Probes] Summary: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  [FAIL] ", msg)
		quit(1)
	else:
		print("[ChallengerS3Probes] ALL PROBES PASSED")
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


func _reset_all() -> void:
	Engine.time_scale = 1.0
	paused = false
	var gm := _gm()
	if gm != null:
		gm.set("is_paused", false)
		gm.set("god_mode", false)
		gm.set("_slowmo_active", false)
		gm.set("_slowmo_scale", 1.0)
		gm.set("_hitstop_active", false)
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
		gm.call("set_game_state", 1)


func _cleanup_scene() -> void:
	for act in ["move_up", "move_down", "move_left", "move_right", "rope_hold", "dash", "wind_skill", "pause_game", "ui_confirm"]:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			Input.action_release(act)
	if current_scene != null and is_instance_valid(current_scene):
		var s := current_scene
		current_scene = null
		s.queue_free()
	await physics_frame
	await process_frame
	_reset_all()


func _wait_scene(frames: int = 5) -> void:
	for _i in range(frames):
		await process_frame
	await physics_frame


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
				if n.has_method("_process"):
					n.call("_process", s_dt)
				if n.has_method("_physics_process"):
					n.call("_physics_process", s_dt)


func _collect(n: Node, out: Array[Node]) -> void:
	if n == null or not is_instance_valid(n) or n.is_queued_for_deletion():
		return
	if n.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	out.append(n)
	for c in n.get_children():
		_collect(c, out)


func _tap_action(action_name: String) -> void:
	Input.action_press(action_name)
	var ev_d := InputEventAction.new()
	ev_d.action = action_name
	ev_d.pressed = true
	ev_d.strength = 1.0
	Input.parse_input_event(ev_d)
	await process_frame
	await physics_frame
	Input.action_release(action_name)
	var ev_u := InputEventAction.new()
	ev_u.action = action_name
	ev_u.pressed = false
	ev_u.strength = 0.0
	Input.parse_input_event(ev_u)
	await process_frame
	await physics_frame


func _tap_key(keycode: Key) -> void:
	var ev_d := InputEventKey.new()
	ev_d.keycode = keycode
	ev_d.physical_keycode = keycode
	ev_d.pressed = true
	Input.parse_input_event(ev_d)
	await process_frame
	var ev_u := InputEventKey.new()
	ev_u.keycode = keycode
	ev_u.physical_keycode = keycode
	ev_u.pressed = false
	Input.parse_input_event(ev_u)
	await process_frame


# 1. Prewarmed pooled enemies must NOT pollute "enemies" group or block Boss SummonAdds
func _probe_1_prewarm_pool_group_leak_and_boss_summon() -> void:
	_reset_all()
	var gm := _gm()
	var eb := _eb()

	gm.call("start_new_run", 1, false)
	await _wait_scene(5)
	var room1 := current_scene

	var all_in_group := get_nodes_in_group("enemies")
	var disabled_in_group := 0
	for n in all_in_group:
		if n.process_mode == Node.PROCESS_MODE_DISABLED:
			disabled_in_group += 1

	_check(
		disabled_in_group == 0,
		"S3-Probe1a: Prewarmed disabled pooled enemies must NOT remain in 'enemies' group",
		"disabled_in_group=%d total=%d" % [disabled_in_group, all_in_group.size()]
	)

	var dmg_events := {"count": 0}
	var on_dmg := func(pos: Vector2, _amt: float, _l: bool, _i: bool) -> void:
		if pos.length() < 10.0:
			dmg_events["count"] = int(dmg_events["count"]) + 1
	eb.connect("enemy_damaged", on_dmg)

	for n in all_in_group:
		if n.process_mode != Node.PROCESS_MODE_DISABLED:
			(n as Node2D).global_position = Vector2(500.0, 300.0)

	var lz_script := load("res://scenes/world/LightningZone.gd") as Script
	var lz := lz_script.new() as Node2D
	var poly := PackedVector2Array([Vector2(-60, -60), Vector2(60, -60), Vector2(60, 60), Vector2(-60, 60)])
	lz.call("setup", poly, 0.9, 0.85, "PERFECT", 2.0, 1.0, 0.4)
	room1.add_child(lz)
	await _wait_scene(2)
	eb.disconnect("enemy_damaged", on_dmg)

	_check(
		int(dmg_events["count"]) == 0,
		"S3-Probe1b: LightningZone at empty origin (0,0) must NOT damage disabled pooled enemies",
		"phantom_hits=%d" % int(dmg_events["count"])
	)
	await _cleanup_scene()

	# Room 5 Boss SummonAdds with < 4 active non-boss enemies
	_reset_all()
	gm.call("start_new_run", 5, false)
	await _wait_scene(5)
	var boss: Node2D = null
	for n in get_nodes_in_group("enemies"):
		if n.process_mode != Node.PROCESS_MODE_DISABLED:
			if bool(n.get("is_boss")):
				boss = n as Node2D
			else:
				var hc := n.get_node_or_null("HealthComponent")
				if hc != null:
					hc.call("apply_electro_damage", 9999.0, 0, true, true)
	await _wait_scene(2)
	_check(boss != null, "S3-Probe1c-setup: Boss found in Room 5")
	if boss != null:
		var counted := int(boss.call("count_active_non_boss_enemies"))
		_check(
			counted == 0,
			"S3-Probe1c: Boss.count_active_non_boss_enemies() == 0 after clearing initial adds",
			"got %d" % counted
		)
		boss.set("summon_cooldown_timer", 0.0)
		var fsm := boss.get_node("StateMachine")
		fsm.call("transition_to", "SummonAdds")
		_step_node(boss, 0.2, 0.05)
		await _wait_scene(2)
		var active_adds := 0
		for n in get_nodes_in_group("enemies"):
			if n.process_mode != Node.PROCESS_MODE_DISABLED and not bool(n.get("is_boss")):
				active_adds += 1
		_check(
			active_adds == 2,
			"S3-Probe1d: Boss SummonAdds summons 2 adds when < 4 non-boss enemies are active",
			"active_adds=%d" % active_adds
		)
	await _cleanup_scene()


# 2. ObjectPool same-frame release() -> acquire() must not leave CollisionShape2D disabled
func _probe_2_object_pool_same_frame_release_acquire_collision() -> void:
	_reset_all()
	var host := Node2D.new()
	root.add_child(host)
	current_scene = host

	var pool_script := load("res://components/ObjectPool.gd") as Script
	var pool := pool_script.new() as Node
	host.add_child(pool)
	pool.call("register_pool", "proj", "res://scenes/enemies/EnemyProjectile.tscn", 1, host)

	var p1 := pool.call("acquire", "proj") as Node2D
	await _wait_scene(2)
	pool.call("release", "proj", p1)
	var p2 := pool.call("acquire", "proj") as Node2D
	_check(p1 == p2, "S3-Probe2-setup: Reacquired same pooled projectile")
	var col := p2.get_node("CollisionShape2D") as CollisionShape2D
	await process_frame
	await physics_frame
	_check(
		col.disabled == false,
		"S3-Probe2: Same-frame release() then acquire() keeps CollisionShape2D enabled",
		"col.disabled=%s" % str(col.disabled)
	)
	await _cleanup_scene()


# 3. Multi-room transition stress: R1..R5 -> Victory -> Endless R6..R7 -> Defeat -> Title -> New Run
func _probe_3_multi_room_and_endless_transition_stress() -> void:
	_reset_all()
	var gm := _gm()

	gm.call("start_new_run", 1, false)
	await _wait_scene(5)

	for expected_room in range(1, 5):
		_check(int(gm.get("current_room_index")) == expected_room, "S3-Probe3: At Room %d" % expected_room)
		var room := current_scene
		var player := room.get_node_or_null("Player")
		if expected_room == 1 and player != null:
			player.call("take_damage", 40.0, Vector2(20, 0))
		var hp_before_exit := float(player.get("current_health"))
		await _tap_action("debug_skip_room")
		await _wait_scene(2)
		var draft_ui := room.get_node("UpgradeDraftUI")
		_check(draft_ui.visible and paused == true, "S3-Probe3: Room %d draft opened" % expected_room)
		draft_ui.call("confirm_selection")
		await _wait_scene(5)

		_check(absf(Engine.time_scale - 1.0) < 0.01, "S3-Probe3: Room %d->%d time_scale == 1.0" % [expected_room, expected_room + 1])
		_check(paused == false and not bool(gm.get("is_paused")), "S3-Probe3: Room %d->%d unpaused" % [expected_room, expected_room + 1])
		var next_player := current_scene.get_node_or_null("Player")
		var expected_hp := minf(100.0, hp_before_exit + 20.0)
		_check(
			absf(float(next_player.get("current_health")) - expected_hp) < 0.1,
			"S3-Probe3: Room %d->%d HP persisted & healed +20" % [expected_room, expected_room + 1]
		)

	_check(int(gm.get("current_room_index")) == 5, "S3-Probe3: Reached Room 5")
	var boss: Node = null
	for n in get_nodes_in_group("enemies"):
		if n.process_mode != Node.PROCESS_MODE_DISABLED and bool(n.get("is_boss")):
			boss = n
			break
	if boss != null:
		boss.get_node("HealthComponent").call("apply_electro_damage", 9999.0, 0, true, true)
		await _wait_scene(5)

	_check(current_scene.name == "ResultScreen" and bool(gm.get("run_victory")), "S3-Probe3: Victory ResultScreen reached")
	gm.call("enter_endless_mode")
	await _wait_scene(5)
	_check(int(gm.get("current_room_index")) == 6 and bool(gm.get("is_endless_mode")), "S3-Probe3: Endless Room 6 entered")

	await _tap_action("debug_skip_room")
	await _wait_scene(2)
	current_scene.get_node("UpgradeDraftUI").call("confirm_selection")
	await _wait_scene(5)
	_check(int(gm.get("current_room_index")) == 7, "S3-Probe3: Endless Room 7 reached")

	current_scene.get_node("Player").call("take_damage", 999.0, Vector2.ZERO)
	await _wait_scene(5)
	_check(current_scene.name == "ResultScreen" and not bool(gm.get("run_victory")), "S3-Probe3: Defeat ResultScreen reached")

	gm.call("return_to_title")
	await _wait_scene(5)
	_check(current_scene.name == "TitleScreen" and int(gm.get("current_state")) == 0, "S3-Probe3: TitleScreen reached")

	gm.call("start_new_run", 1, false)
	await _wait_scene(5)
	_check(
		(gm.get("active_upgrades") as Dictionary).is_empty()
		and (gm.get("acquired_upgrade_list") as Array).is_empty()
		and is_equal_approx(float(gm.get("run_player_hp")), 100.0)
		and not bool(gm.get("is_endless_mode"))
		and absf(Engine.time_scale - 1.0) < 0.01
		and paused == false,
		"S3-Probe3: New Run cleanly resets run state"
	)
	await _cleanup_scene()


# 4. Pause / Draft / Cut / Hitstop / R-reset interactions
func _probe_4_pause_draft_cut_hitstop_interactions() -> void:
	_reset_all()
	var gm := _gm()
	var eb := _eb()

	# 4a: CutterEnemy cuts rope during wind_thunder_conduit + Shift dash
	var host := Node2D.new()
	root.add_child(host)
	current_scene = host
	var player := (load("res://scenes/player/Player.tscn") as PackedScene).instantiate() as Node2D
	player.global_position = Vector2.ZERO
	host.add_child(player)
	await _wait_scene(2)

	var rope := player.get_node("ArcRopeSystem")
	rope.call("activate_thunder_conduit", 4.0)
	Input.action_press("rope_hold")
	await _wait_scene(1)
	for x in [45.0, 90.0, 135.0, 180.0]:
		player.global_position = Vector2(x, 0.0)
		await _wait_scene(1)
	Input.action_press("dash")
	await _wait_scene(1)
	Input.action_release("dash")

	var cutter := (load("res://scenes/enemies/CutterEnemy.tscn") as PackedScene).instantiate() as Node2D
	var mid_node: Vector2 = (rope.get("arc_nodes") as Array)[1]
	cutter.global_position = mid_node + Vector2(0.0, 20.0)
	host.add_child(cutter)
	await _wait_scene(1)
	_step_node(host, 0.4, 0.05)
	_check(bool(rope.call("is_overheated")) and not bool(rope.get("is_emitting")), "S3-Probe4a: Cutter cuts rope cleanly during thunder_conduit + dash")
	Input.action_release("rope_hold")
	await _cleanup_scene()

	# 4b: Esc pause during WindSkillSystem aim slowmo + hitstop
	_reset_all()
	gm.call("start_new_run", 1, false)
	await _wait_scene(5)
	var p := current_scene.get_node("Player")
	var wind := p.get_node("WindSkillSystem")
	wind.call("_enter_hold_aim")
	eb.emit_signal("hitstop_requested", 0.08, 0.15)
	await _tap_action("pause_game")
	_check(paused == true and bool(gm.get("is_paused")) and not bool(wind.call("is_aiming")), "S3-Probe4b: Esc cancels wind aim and pauses")
	await create_timer(0.22, true, false, true).timeout
	_check(absf(Engine.time_scale - 1.0) < 0.01, "S3-Probe4b: Engine.time_scale restored to 1.0 after hitstop while paused")
	await _tap_action("pause_game")
	_check(paused == false and absf(Engine.time_scale - 1.0) < 0.01, "S3-Probe4b: Resumed cleanly")
	await _cleanup_scene()

	# 4c: F1 while paused must not leave GameManager.is_paused == true during DRAFTING
	_reset_all()
	gm.call("start_new_run", 1, false)
	await _wait_scene(5)
	await _tap_action("pause_game")
	await _tap_action("debug_skip_room")
	await _wait_scene(2)
	var draft := current_scene.get_node("UpgradeDraftUI")
	_check(
		not (draft.visible and bool(gm.get("is_paused"))),
		"S3-Probe4c: F1 while paused must NOT leave GameManager.is_paused == true during DRAFTING",
		"draft.visible=%s is_paused=%s state=%d" % [str(draft.visible), str(gm.get("is_paused")), int(gm.get("current_state"))]
	)
	await _cleanup_scene()

	# 4d: Opening UpgradeDraftUI while aiming must cancel wind aim & restore time_scale == 1.0
	_reset_all()
	gm.call("start_new_run", 1, false)
	await _wait_scene(5)
	var pd := current_scene.get_node("Player")
	var wd := pd.get_node("WindSkillSystem")
	wd.call("_enter_hold_aim")
	await _tap_action("debug_skip_room")
	await _wait_scene(2)
	_check(
		absf(Engine.time_scale - 1.0) < 0.01 and not bool(wd.call("is_aiming")) and not bool(pd.get("_aim_locked")),
		"S3-Probe4d: Opening UpgradeDraftUI while aiming cancels aim & restores Engine.time_scale == 1.0",
		"time_scale=%.2f is_aiming=%s aim_locked=%s" % [Engine.time_scale, str(wd.call("is_aiming")), str(pd.get("_aim_locked"))]
	)
	await _cleanup_scene()

	# 4e: Pressing R in DungeonRoom must NOT grant free +20 HP heal exploit
	_reset_all()
	gm.call("start_new_run", 2, false)
	await _wait_scene(5)
	var p2 := current_scene.get_node("Player")
	p2.call("take_damage", 60.0, Vector2(20, 0))
	var hp_damaged := float(p2.get("current_health"))
	await _tap_action("reset_arena")
	await _wait_scene(5)
	var p2_after := current_scene.get_node("Player")
	var hp_after_r := float(p2_after.get("current_health"))
	_check(
		hp_after_r <= hp_damaged + 0.01,
		"S3-Probe4e: Pressing R in DungeonRoom must NOT grant free +20 HP heal",
		"before_R=%.1f after_R=%.1f" % [hp_damaged, hp_after_r]
	)
	await _cleanup_scene()


# 5. UpgradeDraftUI (0, 8, 9, 10 owned) & 5x upgrade stacking
func _probe_5_upgrade_draft_and_stacking_boundaries() -> void:
	_reset_all()
	var gm := _gm()
	var all_upgs: Array = gm.call("load_all_upgrades")
	var draft := (load("res://scenes/ui/UpgradeDraftUI.tscn") as PackedScene).instantiate() as CanvasLayer
	draft.set("auto_advance_on_confirm", false)
	root.add_child(draft)
	await _wait_scene(2)

	for owned_count in [0, 8, 9, 10]:
		gm.call("reset_run_upgrades")
		for i in range(owned_count):
			gm.call("apply_upgrade", all_upgs[i])
		draft.call("open_draft", "rope")
		var cards: Array = draft.get("current_cards")
		_check(cards.size() == 3, "S3-Probe5: %d owned still presents 3 valid cards" % owned_count)
		draft.call("confirm_selection")

	draft.queue_free()
	await _wait_scene(2)

	for _s in range(5):
		for u in all_upgs:
			gm.call("apply_upgrade", u)
	var host := Node2D.new()
	root.add_child(host)
	current_scene = host
	var player := (load("res://scenes/player/Player.tscn") as PackedScene).instantiate() as Node2D
	host.add_child(player)
	await _wait_scene(2)
	var rope := player.get_node("ArcRopeSystem")
	var wind := player.get_node("WindSkillSystem")
	_check(
		int(rope.call("get_effective_max_nodes")) > 0
		and float(rope.call("get_effective_max_rope_length")) > 0.0
		and float(rope.call("get_effective_node_spacing")) > 0.0
		and int(wind.call("get_charges")) > 0,
		"S3-Probe5: 5x stacked upgrades retain positive bounded rope/wind stats"
	)
	await _cleanup_scene()


# 6. Boss Phase 2, ElementalShield reactions, pooled projectiles & F2 god mode kill
func _probe_6_boss_phase2_shields_projectiles_godmode() -> void:
	_reset_all()
	var gm := _gm()
	gm.call("start_new_run", 5, false)
	await _wait_scene(5)
	var room5 := current_scene
	var boss: Node2D = null
	for n in get_nodes_in_group("enemies"):
		if n.process_mode != Node.PROCESS_MODE_DISABLED and bool(n.get("is_boss")):
			boss = n as Node2D
			break
	_check(boss != null, "S3-Probe6-setup: Boss found")
	if boss != null:
		var hc := boss.get_node("HealthComponent")
		var ec := boss.get_node("ElementalComponent")
		var fsm := boss.get_node("StateMachine")
		hc.call("apply_electro_damage", float(hc.get("max_health")) * 0.70, 0, true, true)
		_check(bool(boss.call("is_phase_2")), "S3-Probe6a: Boss enters Phase 2 at <= 50% HP")

		for elem_to_apply in [3, 4, 6]:
			fsm.call("transition_to", "ElementalShield")
			await _wait_scene(1)
			var s_elem := int(boss.get("shield_element"))
			if elem_to_apply == 6:
				ec.call("apply_element", 6, 2.0, "test_swirl", true, boss)
			else:
				ec.call("apply_element", 2 if s_elem != 2 else 3, 1.0, "test_react", true, boss)
			_step_node(boss, 0.1, 0.05)
			_check(str(fsm.call("get_current_state_name")) == "Staggered", "S3-Probe6b: Reaction breaks Boss ElementalShield -> Staggered")

		boss.call("fire_radial_barrage", 8, 600.0, 0.0, 14.0)
		await _wait_scene(1)
		_step_node(room5, 2.5, 0.05)
		await _wait_scene(2)
		var pool := room5.get_node("ObjectPool")
		var st_after: Dictionary = ((pool.call("get_stats") as Dictionary)["by_key"] as Dictionary)["enemy_projectile"]
		_check(int(st_after["active"]) == 0, "S3-Probe6c: Boss barrage projectiles cleanly return to pool")

		gm.set("god_mode", true)
		hc.call("apply_electro_damage", 9999.0, 0, true, true)
		await _wait_scene(5)
		_check(current_scene.name == "ResultScreen" and bool(gm.get("run_victory")), "S3-Probe6d: Boss killed during F2 god mode triggers Victory")
	await _cleanup_scene()


# 7. Wild pylon & enemy spawns never overlap StaticBody2D obstacles across Rooms 1-10
func _probe_7_room_spawns_and_obstacle_avoidance() -> void:
	_reset_all()
	var gm := _gm()
	var overlap_errors := 0
	for _iter in range(2):
		for r_idx in range(1, 11):
			_reset_all()
			gm.call("start_new_run", r_idx, r_idx >= 6)
			await _wait_scene(4)
			var obs_rects: Array = current_scene.get("_obstacle_rects")
			for p_node in get_nodes_in_group("pylons"):
				var p := p_node as Node2D
				for rect_v in obs_rects:
					if (rect_v as Rect2).grow(20.0).has_point(p.global_position):
						overlap_errors += 1
			for e_node in get_nodes_in_group("enemies"):
				if e_node.process_mode == Node.PROCESS_MODE_DISABLED:
					continue
				var e := e_node as Node2D
				var er := float(e.call("get_hit_radius")) if e.has_method("get_hit_radius") else 18.0
				for rect_v in obs_rects:
					if (rect_v as Rect2).grow(er * 0.5).has_point(e.global_position):
						overlap_errors += 1
			await _cleanup_scene()
	_check(overlap_errors == 0, "S3-Probe7: Zero pylon/enemy overlaps with obstacle pillars across Rooms 1..10", "overlaps=%d" % overlap_errors)


# 8. Sandbox flow from TitleScreen + upgrade isolation
func _probe_8_sandbox_flow_and_upgrade_isolation() -> void:
	_reset_all()
	var gm := _gm()
	var all_upgs: Array = gm.call("load_all_upgrades")
	gm.call("apply_upgrade", all_upgs[0])
	gm.call("return_to_title")
	await _wait_scene(4)
	current_scene.set("selected_menu_idx", 2)
	current_scene.call("confirm_current")
	await _wait_scene(5)
	_check(current_scene.name == "Stage1Arena", "S3-Probe8a: Entered Stage1Arena Sandbox from TitleScreen")
	_check(
		(gm.get("active_upgrades") as Dictionary).is_empty(),
		"S3-Probe8b: Entering Sandbox from TitleScreen must NOT leak prior run upgrades",
		"active_upgrades=%s" % str(gm.get("active_upgrades"))
	)
	await _tap_action("pause_game")
	_check(paused == true and bool(gm.get("is_paused")), "S3-Probe8c: Esc pauses Sandbox")
	await _tap_action("pause_game")
	_check(paused == false and not bool(gm.get("is_paused")), "S3-Probe8d: Esc resumes Sandbox")
	await _tap_action("reset_arena")
	await _wait_scene(5)
	_check(current_scene.name == "Stage1Arena" and paused == false, "S3-Probe8e: R resets Sandbox cleanly")
	await _cleanup_scene()
