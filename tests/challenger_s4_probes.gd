extends SceneTree
## Gate 2 Stage 4 Empirical Challenger Probes & Regression Tests
## Run (serially only):
## d:\pr_g\fresh\anliqun\game\tools\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path "d:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/challenger_s4_probes.gd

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
	print("[ChallengerS4Probes] Running Stage 4 Gate 2 empirical probes...")
	print("============================================================")

	await _probe_1_audio_stress_voice_stealing_and_hitstop_cooldown()
	await _probe_2_kill_streak_boundaries_pause_and_reset()
	await _probe_3_mute_edge_cases_and_room_hurt_audio()
	await _probe_4_shield_break_non_reentrancy_and_boss_p2_boundary()
	await _probe_5_pool_hit_flash_shader_and_cutter_leakage()
	await _probe_6_pause_exit_grid_clamp_and_run_reset()
	await _probe_7_packaging_and_deliverable_contracts()

	await _cleanup_scene()
	_reset_all(true)

	print("============================================================")
	print("[ChallengerS4Probes] Summary: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  [FAIL] ", msg)
		quit(1)
	else:
		print("[ChallengerS4Probes] ALL PROBES PASSED")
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


func _am() -> Node:
	return root.get_node_or_null("AudioManager")


func _reset_all(reset_audio_settings: bool = true) -> void:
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
	var am := _am()
	if am != null and am.has_method("reset_state"):
		am.call("reset_state", reset_audio_settings)


func _cleanup_scene() -> void:
	for act in [
		"move_up", "move_down", "move_left", "move_right",
		"rope_hold", "dash", "wind_skill", "pause_game",
		"mute_audio", "ui_confirm"
	]:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			Input.action_release(act)
	if current_scene != null and is_instance_valid(current_scene):
		var s := current_scene
		current_scene = null
		s.queue_free()
	await physics_frame
	await process_frame
	_reset_all(true)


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
				if _has_script_method(scr, "_process"):
					n.call("_process", s_dt)
				if _has_script_method(scr, "_physics_process"):
					n.call("_physics_process", s_dt)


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
	out.append(n)
	for c in n.get_children():
		_collect(c, out)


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


# ------------------------------------------------------------------------------
# Probe 1: High-frequency multi-enemy AudioManager stress & hitstop cooldown
# ------------------------------------------------------------------------------
func _probe_1_audio_stress_voice_stealing_and_hitstop_cooldown() -> void:
	_reset_all(true)
	var am := _am()
	var eb := _eb()
	_check(am != null, "S4-Probe1-setup: AudioManager autoload present")
	if am == null:
		return

	# 1a. 80 rapid hits cycling cleanly round-robin across 14 voices
	var expected_cycle_ok := true
	var bad_voice_msg := ""
	var sfx_pool := ["ui_move", "electro_charged", "dash", "loop_ok", "hyperbloom"]
	for i in range(80):
		var sid := str(sfx_pool[i % sfx_pool.size()])
		var ok := bool(am.call("play_sfx", sid, 1.0, 0.0))
		var last: Dictionary = am.call("get_last_played_sfx")
		var v_idx := int(last.get("voice_index", -1))
		if not ok or v_idx != (i % 14):
			expected_cycle_ok = false
			bad_voice_msg = "iter=%d ok=%s v_idx=%d expected=%d" % [i, str(ok), v_idx, i % 14]
			break
	_check(expected_cycle_ok, "S4-Probe1a: 80 rapid SFX calls round-robin across 14 voices cleanly", bad_voice_msg)
	_check(int(am.call("get_play_count", "")) == 80, "S4-Probe1b: Total play count == 80 after 80 rapid hits", "got=%d" % int(am.call("get_play_count", "")))

	var voice_count := 0
	for ch in am.get_children():
		if ch is AudioStreamPlayer and ch.process_mode == Node.PROCESS_MODE_ALWAYS:
			voice_count += 1
	_check(voice_count == 14, "S4-Probe1c: Exactly 14 voice players remain without node leaks", "got=%d" % voice_count)

	# 1b. Unknown sfx_id must fail cleanly without advancing voice cursor or play count
	var cursor_before := int(am.get("_voice_cursor"))
	var bad_play := bool(am.call("play_sfx", "nonexistent_sfx_id_999", 1.0, 0.0))
	_check(
		not bad_play and int(am.call("get_play_count", "")) == 80 and int(am.get("_voice_cursor")) == cursor_before,
		"S4-Probe1d: Unknown sfx_id returns false and preserves voice cursor & play count"
	)

	# 1c. High-frequency multi-enemy ArcRopeSystem tick + 60 rapid rope_tick_hit emissions
	am.call("reset_state", true)
	var host := Node2D.new()
	root.add_child(host)
	current_scene = host
	var player := (load("res://scenes/player/Player.tscn") as PackedScene).instantiate() as Node2D
	player.global_position = Vector2.ZERO
	host.add_child(player)
	for i in range(10):
		var dummy := (load("res://scenes/enemies/TestEnemy.tscn") as PackedScene).instantiate() as Node2D
		dummy.set("is_dummy", true)
		dummy.global_position = Vector2.from_angle(float(i) * (TAU / 10.0)) * 55.0
		host.add_child(dummy)
	await _wait_scene(2)

	var tick_signals := {"n": 0}
	var on_tick := func(_p: Vector2, _hc: int) -> void:
		tick_signals["n"] = int(tick_signals["n"]) + 1
	eb.connect("rope_tick_hit", on_tick)
	Input.action_press("rope_hold")
	await _wait_scene(1)
	_step_node(host, 0.22, 0.05)
	Input.action_release("rope_hold")
	eb.disconnect("rope_tick_hit", on_tick)

	_check(
		int(tick_signals["n"]) >= 10 and int(am.call("get_play_count", "electro_tick")) == 1,
		"S4-Probe1e: Multi-enemy rope tick emits >=10 rope_tick_hit but throttles electro_tick to 1 play",
		"signals=%d plays=%d" % [int(tick_signals["n"]), int(am.call("get_play_count", "electro_tick"))]
	)

	for _k in range(60):
		eb.emit_signal("rope_tick_hit", Vector2.ZERO, 3)
	_check(
		int(am.call("get_play_count", "electro_tick")) == 1,
		"S4-Probe1f: 60 immediate rope_tick_hit bursts remain throttled to 1 play",
		"plays=%d" % int(am.call("get_play_count", "electro_tick"))
	)
	await _cleanup_scene()

	# 1d. Unscaled cooldown decay during hitstop (Engine.time_scale = 0.08 & 0.0) + non-positive advance_timers
	am.call("reset_state", true)
	_check(bool(am.call("play_sfx", "electro_tick", 1.0, 0.0)) == true, "S4-Probe1g-setup: Initial electro_tick succeeds")
	am.call("advance_timers", 0.0)
	am.call("advance_timers", -0.5)
	_check(bool(am.call("play_sfx", "electro_tick", 1.0, 0.0)) == false, "S4-Probe1g: advance_timers(<=0) does not bypass cooldown")

	Engine.time_scale = 0.08
	am.call("_process", 0.08 * 0.04) # unscaled = 0.04s < 0.065s
	var still_cd := bool(am.call("play_sfx", "electro_tick", 1.0, 0.0))
	am.call("_process", 0.08 * 0.03) # unscaled += 0.03s -> total 0.07s > 0.065s
	var after_hitstop_cd := bool(am.call("play_sfx", "electro_tick", 1.0, 0.0))
	_check(
		still_cd == false and after_hitstop_cd == true,
		"S4-Probe1h: _process unscaled cooldown decays cleanly under hitstop time_scale=0.08",
		"still_cd=%s after=%s" % [str(still_cd), str(after_hitstop_cd)]
	)

	Engine.time_scale = 0.0
	am.call("_process", 0.002) # unscaled = 0.002 / 0.02 = 0.10s > 0.065s
	var after_zero_scale := bool(am.call("play_sfx", "electro_tick", 1.0, 0.0))
	Engine.time_scale = 1.0
	_check(after_zero_scale == true, "S4-Probe1i: Engine.time_scale=0.0 division guard decays cooldown safely without NaN")


# ------------------------------------------------------------------------------
# Probe 2: kill_streak 2.2s boundary, pause/state freeze, pitch clamp, reset
# ------------------------------------------------------------------------------
func _probe_2_kill_streak_boundaries_pause_and_reset() -> void:
	_reset_all(true)
	var gm := _gm()
	var eb := _eb()
	var am := _am()
	if am == null or gm == null:
		_check(false, "S4-Probe2-setup: Autoloads missing")
		return

	# 2a. Exact < 2.2s vs >= 2.2s window boundary
	gm.call("set_game_state", 1) # PLAYING
	eb.emit_signal("enemy_killed", Vector2.ZERO)
	_check(int(am.call("get_kill_streak")) == 1, "S4-Probe2a-setup: 1 kill sets streak=1")
	am.call("advance_timers", 2.15)
	_check(int(am.call("get_kill_streak")) == 1, "S4-Probe2a: At 2.15s (< 2.2s) kill_streak stays 1", "got=%d" % int(am.call("get_kill_streak")))
	am.call("advance_timers", 0.06) # 2.21s >= 2.20s (avoids IEEE-754 2.2 - 2.15 - 0.05 = 2.66e-16)
	_check(
		int(am.call("get_kill_streak")) == 0 and is_equal_approx(float(am.call("get_current_kill_pitch")), 1.0),
		"S4-Probe2b: At >= 2.2s kill_streak resets to 0 and pitch resets to 1.0",
		"streak=%d pitch=%.3f" % [int(am.call("get_kill_streak")), float(am.call("get_current_kill_pitch"))]
	)

	# 2b. Pause and non-PLAYING states freeze decay and block new kill_streak increments
	for _i in range(5):
		eb.emit_signal("enemy_killed", Vector2.ZERO)
	_check(int(am.call("get_kill_streak")) == 5 and absf(float(am.call("get_current_kill_pitch")) - 1.20) < 0.005, "S4-Probe2c-setup: 5 kills -> pitch 1.20")

	gm.set("is_paused", true)
	am.call("advance_timers", 5.0)
	am.call("_process", 5.0)
	_check(int(am.call("get_kill_streak")) == 5, "S4-Probe2c: is_paused == true freezes 2.2s kill_streak decay", "got=%d" % int(am.call("get_kill_streak")))
	gm.set("is_paused", false)

	var non_playing_ok := true
	var plays_before_non_playing := int(am.call("get_play_count", "kill_chime"))
	for st in [0, 2, 3, 4]: # TITLE, DRAFTING, PAUSED, RESULT
		gm.call("set_game_state", st)
		am.call("advance_timers", 5.0)
		eb.emit_signal("enemy_killed", Vector2.ZERO)
		if int(am.call("get_kill_streak")) != 5 or int(am.call("get_play_count", "kill_chime")) != plays_before_non_playing:
			non_playing_ok = false
			break
	_check(non_playing_ok, "S4-Probe2d: Non-PLAYING states (TITLE/DRAFTING/PAUSED/RESULT) freeze decay & block kill_chime")

	gm.call("set_game_state", 1)
	am.call("advance_timers", 2.2)
	_check(int(am.call("get_kill_streak")) == 0, "S4-Probe2e: Direct advance_timers(2.2) resets streak to 0")

	# 2c. Pitch clamps cleanly at 1.45 even at 25 kills
	for _k in range(25):
		eb.emit_signal("enemy_killed", Vector2.ZERO)
	var last_k: Dictionary = am.call("get_last_played_sfx")
	_check(
		int(am.call("get_kill_streak")) == 25
		and absf(float(am.call("get_current_kill_pitch")) - 1.45) < 0.002
		and absf(float(last_k.get("pitch", 0.0)) - 1.45) < 0.002,
		"S4-Probe2f: 25 kills clamp kill pitch cleanly at 1.45",
		"streak=%d pitch=%.4f last=%.4f" % [int(am.call("get_kill_streak")), float(am.call("get_current_kill_pitch")), float(last_k.get("pitch", 0.0))]
	)

	# 2d. reset_run_audio() and run resets clear kill_streak
	am.call("reset_run_audio")
	_check(
		int(am.call("get_kill_streak")) == 0 and is_equal_approx(float(am.call("get_current_kill_pitch")), 1.0),
		"S4-Probe2g: reset_run_audio() resets kill_streak to 0 and pitch to 1.0"
	)


# ------------------------------------------------------------------------------
# Probe 3: M mute edge cases, multi-state M key handling, & room-entry hurt bug
# ------------------------------------------------------------------------------
func _probe_3_mute_edge_cases_and_room_hurt_audio() -> void:
	_reset_all(true)
	var gm := _gm()
	var eb := _eb()
	var am := _am()
	if am == null or gm == null:
		_check(false, "S4-Probe3-setup: Autoloads missing")
		return

	var mute_log: Array[bool] = []
	var on_mute := func(m: bool) -> void:
		mute_log.append(m)
	eb.connect("audio_mute_changed", on_mute)

	# 3a. Idempotent set_muted does not emit duplicate signals
	am.call("set_muted", false)
	_check(mute_log.is_empty(), "S4-Probe3a: set_muted(false) when already unmuted emits 0 signals")

	var t1 := bool(am.call("toggle_mute"))
	am.call("set_muted", true)
	_check(t1 == true and mute_log == [true], "S4-Probe3b: toggle_mute() emits audio_mute_changed(true); redundant set_muted(true) emits nothing")

	# 3b. While muted, play_sfx returns false and increments 0 play counts
	var prev_total := int(am.call("get_play_count", ""))
	var prev_last: Dictionary = am.call("get_last_played_sfx")
	var r1 := bool(am.call("play_sfx", "ui_confirm", 1.0, 0.0))
	var r2 := bool(am.call("play_sfx", "loop_perfect", 1.0, 0.0))
	var r3 := bool(am.call("play_sfx", "victory", 1.0, 0.0))
	_check(
		not r1 and not r2 and not r3
		and int(am.call("get_play_count", "")) == prev_total
		and int(am.call("get_play_count", "victory")) == 0
		and am.call("get_last_played_sfx") == prev_last,
		"S4-Probe3c: Muted play_sfx() returns false, increments 0 counts, and does not overwrite last_played_sfx"
	)
	if AudioServer.get_bus_count() > 0:
		_check(AudioServer.is_bus_mute(0) == true, "S4-Probe3d: AudioServer bus 0 muted == true")

	# 3c. reset_run_audio(), reset_state(false), and run transitions preserve user mute & volume
	am.call("set_master_volume", 0.42)
	am.call("reset_run_audio")
	_check(bool(am.call("is_muted")) == true and absf(float(am.call("get_master_volume")) - 0.42) < 0.01, "S4-Probe3e: reset_run_audio() preserves mute & master volume")
	am.call("reset_state", false)
	_check(bool(am.call("is_muted")) == true and absf(float(am.call("get_master_volume")) - 0.42) < 0.01, "S4-Probe3f: reset_state(false) preserves mute & master volume")

	gm.call("start_new_run", 1, false)
	await _wait_scene(4)
	_check(bool(am.call("is_muted")) == true, "S4-Probe3g: start_new_run preserves user mute preference")

	# 3d. M key toggles mute across PLAYING, PAUSED, DRAFTING, RESULT, TITLE
	await _tap_key(KEY_M) # unmute during PLAYING
	_check(bool(am.call("is_muted")) == false, "S4-Probe3h-PLAYING: M unmutes during PLAYING")
	await _tap_key(KEY_ESCAPE) # enter PAUSED
	await _tap_key(KEY_M)
	_check(bool(am.call("is_muted")) == true, "S4-Probe3h-PAUSED: M mutes during PauseOverlay")
	await _tap_key(KEY_ESCAPE) # unpause

	var draft_ui := current_scene.get_node("UpgradeDraftUI")
	draft_ui.call("open_draft", "rope")
	await _wait_scene(1)
	await _tap_key(KEY_M)
	_check(bool(am.call("is_muted")) == false, "S4-Probe3h-DRAFTING: M unmutes during UpgradeDraftUI")
	draft_ui.call("confirm_selection")
	await _wait_scene(4)

	gm.call("finish_run", true)
	await _wait_scene(4)
	await _tap_key(KEY_M)
	_check(bool(am.call("is_muted")) == true, "S4-Probe3h-RESULT: M mutes during ResultScreen")

	gm.call("return_to_title")
	await _wait_scene(4)
	_check(bool(am.call("is_muted")) == true, "S4-Probe3h-return_title: return_to_title preserves mute preference")
	await _tap_key(KEY_M)
	_check(bool(am.call("is_muted")) == false, "S4-Probe3h-TITLE: M unmutes during TitleScreen")
	eb.disconnect("audio_mute_changed", on_mute)
	await _cleanup_scene()

	# 3e. Real DungeonRoom first-hit player_hurt audio & Room 2 +20 HP heal non-false-positive
	_reset_all(true)
	gm.call("start_new_run", 1, false)
	await _wait_scene(4)
	var p1 := current_scene.get_node_or_null("Player")
	_check(p1 != null, "S4-Probe3i-setup: Player spawned in Room 1")
	if p1 != null:
		var hurt_before := int(am.call("get_play_count", "player_hurt"))
		var took := bool(p1.call("take_damage", 15.0, Vector2(100, 0)))
		var hurt_after := int(am.call("get_play_count", "player_hurt"))
		_check(
			took and hurt_after == hurt_before + 1,
			"S4-Probe3i: First real player damage in DungeonRoom Room 1 plays 'player_hurt' SFX",
			"took=%s before=%d after=%d _last_player_hp=%s" % [str(took), hurt_before, hurt_after, str(am.get("_last_player_hp"))]
		)

	# Room 2 entry with damaged HP (55 -> 75 via +20 heal) must NOT trigger player_hurt, then taking damage MUST trigger player_hurt
	await _cleanup_scene()
	_reset_all(true)
	gm.set("run_player_hp", 55.0)
	gm.set("current_room_index", 1)
	gm.call("advance_to_next_room")
	await _wait_scene(4)
	var p2 := current_scene.get_node_or_null("Player")
	_check(
		p2 != null and absf(float(p2.get("current_health")) - 75.0) < 0.1 and int(am.call("get_play_count", "player_hurt")) == 0,
		"S4-Probe3j: Entering Room 2 with +20 HP heal does NOT false-trigger player_hurt",
		"hp=%.1f hurt_count=%d" % [float(p2.get("current_health")) if p2 != null else -1.0, int(am.call("get_play_count", "player_hurt"))]
	)
	if p2 != null:
		p2.call("take_damage", 15.0, Vector2(100, 0))
		_check(
			int(am.call("get_play_count", "player_hurt")) == 1,
			"S4-Probe3k: First real player damage in Room 2 after +20 HP heal plays 'player_hurt' SFX",
			"hurt_count=%d" % int(am.call("get_play_count", "player_hurt"))
		)
	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 4: TankEnemy & BossResonantCore shield-break non-reentrancy + Boss P2 exact boundary
# ------------------------------------------------------------------------------
func _probe_4_shield_break_non_reentrancy_and_boss_p2_boundary() -> void:
	_reset_all(true)
	var gm := _gm()
	var eb := _eb()
	var am := _am()

	var host := Node2D.new()
	root.add_child(host)
	current_scene = host

	var pool_script := load("res://components/ObjectPool.gd") as Script
	var pool := pool_script.new() as Node
	host.add_child(pool)
	var container := Node2D.new()
	host.add_child(container)
	pool.call("register_pool", "tank", str(gm.get("ENEMY_SCENE_PATHS")["tank"]), 1, container)
	pool.call("register_pool", "boss_resonant_core", str(gm.get("ENEMY_SCENE_PATHS")["boss_resonant_core"]), 1, container)

	var sb_log := {"count": 0, "rx_count": 0, "hs_count": 0, "shake_max": 0.0}
	var on_sb := func(_p: Vector2, _e: Node, _t: String) -> void:
		sb_log["count"] = int(sb_log["count"]) + 1
	var on_rx := func(_p: Vector2, _id: String, _d: String, _c: Color, _t: Node) -> void:
		sb_log["rx_count"] = int(sb_log["rx_count"]) + 1
	var on_hs := func(_ts: float, _dur: float) -> void:
		sb_log["hs_count"] = int(sb_log["hs_count"]) + 1
	var on_sh := func(intensity: float, _dur: float) -> void:
		sb_log["shake_max"] = maxf(float(sb_log["shake_max"]), intensity)

	eb.connect("shield_broken", on_sb)
	eb.connect("reaction_triggered", on_rx)
	eb.connect("hitstop_requested", on_hs)
	eb.connect("camera_shake_requested", on_sh)

	# 4a. TankEnemy non-reentrancy, expiration recovery, and pool reuse
	var tank := pool.call("acquire", "tank") as Node2D
	tank.call("setup", gm.call("load_enemy_data", "tank"))
	await _wait_scene(1)

	tank.call("apply_lightning_strike", 10.0, "PERFECT")
	_step_node(tank, 0.05, 0.05)
	tank.call("crack_shield", 4.0)
	tank.call("apply_lightning_strike", 10.0, "PERFECT")
	_step_node(tank, 0.10, 0.05)
	_check(int(sb_log["count"]) == 1, "S4-Probe4a: TankEnemy repeated crack/PERFECT within ShieldBroken emits shield_broken once", "count=%d" % int(sb_log["count"]))

	_step_node(tank, 4.2, 0.05)
	tank.call("apply_lightning_strike", 10.0, "PERFECT")
	_step_node(tank, 0.05, 0.05)
	_check(int(sb_log["count"]) == 2, "S4-Probe4b: TankEnemy shield recovery allows fresh shield_broken emission", "count=%d" % int(sb_log["count"]))

	pool.call("release", "tank", tank)
	var tank2 := pool.call("acquire", "tank") as Node2D
	tank2.call("setup", gm.call("load_enemy_data", "tank"))
	sb_log["count"] = 0
	tank2.call("apply_lightning_strike", 10.0, "PERFECT")
	_step_node(tank2, 0.05, 0.05)
	_check(int(sb_log["count"]) == 1, "S4-Probe4c: Pooled TankEnemy re-acquire resets _was_shield_cracked cleanly", "count=%d" % int(sb_log["count"]))

	# 4b. BossResonantCore exact HP == 50% boundary (1200 / 2400), heal-above non-repeat, lethal 1-shot, and pool reuse
	var boss := pool.call("acquire", "boss_resonant_core") as Node2D
	boss.call("setup", gm.call("load_enemy_data", "boss_resonant_core"))
	await _wait_scene(1)

	var b_hc := boss.get_node("HealthComponent")
	var b_fsm := boss.get_node("StateMachine")
	boss.call("activate_elemental_shield")
	b_fsm.call("transition_to", "ElementalShield")
	var shield_elem_init := int(boss.get("shield_element"))

	# Reduce to half_hp + 1.0 (just above 50%)
	var boss_max: float = float(b_hc.get("max_health"))
	var half_hp: float = boss_max * 0.5
	sb_log["count"] = 0
	sb_log["rx_count"] = 0
	sb_log["hs_count"] = 0
	sb_log["shake_max"] = 0.0
	var boss_sfx_0 := int(am.call("get_play_count", "boss_spawn")) if am != null else 0

	b_hc.set("current_health", half_hp + 1.0)
	b_hc.emit_signal("health_changed", half_hp + 1.0, boss_max)
	_check(
		not bool(boss.call("is_phase_2"))
		and int(sb_log["hs_count"]) == 0
		and (int(am.call("get_play_count", "boss_spawn")) == boss_sfx_0 if am != null else true),
		"S4-Probe4d: Boss at HP=%.0f (>50%%) has NOT entered Phase 2" % (half_hp + 1.0)
	)

	# Drop by 1.0 to exact HP == half_hp (50.0% boundary)
	var run_rx_before := int(gm.get("run_reactions"))
	b_hc.set("current_health", half_hp)
	b_hc.emit_signal("health_changed", half_hp, boss_max)
	_step_node(boss, 0.05, 0.05)

	_check(
		bool(boss.call("is_phase_2")) == true
		and int(sb_log["hs_count"]) >= 1
		and float(sb_log["shake_max"]) >= 10.0
		and int(sb_log["rx_count"]) == 0
		and int(gm.get("run_reactions")) == run_rx_before
		and int(sb_log["count"]) == 0
		and int(boss.get("shield_element")) == shield_elem_init
		and str(b_fsm.call("get_current_state_name")) == "ElementalShield"
		and (int(am.call("get_play_count", "boss_spawn")) == boss_sfx_0 + 1 if am != null else true),
		"S4-Probe4e: Exact HP==50%% (%.0f/%.0f) triggers P2 once without shattering shield or emitting reaction_triggered" % [half_hp, boss_max]
	)

	# Heal above 50% and drop back below 50%: P2 must NOT fire a second time
	sb_log["hs_count"] = 0
	var boss_sfx_1 := int(am.call("get_play_count", "boss_spawn")) if am != null else 0
	b_hc.set("current_health", boss_max * 0.75)
	b_hc.emit_signal("health_changed", boss_max * 0.75, boss_max)
	b_hc.set("current_health", boss_max * 0.35)
	b_hc.emit_signal("health_changed", boss_max * 0.35, boss_max)
	_check(
		int(sb_log["hs_count"]) == 0
		and (int(am.call("get_play_count", "boss_spawn")) == boss_sfx_1 if am != null else true),
		"S4-Probe4f: Healing Boss above 50% and re-crossing threshold does NOT re-trigger Phase 2"
	)

	# Same-frame simultaneous shield break (PERFECT + reaction_triggered) only emits shield_broken once
	sb_log["count"] = 0
	boss.call("apply_lightning_strike", 50.0, "PERFECT")
	eb.emit_signal("reaction_triggered", boss.global_position, "overload", "超载", Color.ORANGE, boss)
	_step_node(boss, 0.05, 0.05)
	_check(int(sb_log["count"]) == 1, "S4-Probe4g: Simultaneous PERFECT + reaction_triggered on shielded Boss emits shield_broken once", "count=%d" % int(sb_log["count"]))

	# Pool release -> acquire -> setup resets _phase2_announced and shield state; lethal 1-shot does NOT fire P2
	pool.call("release", "boss_resonant_core", boss)
	var boss2 := pool.call("acquire", "boss_resonant_core") as Node2D
	boss2.call("setup", gm.call("load_enemy_data", "boss_resonant_core"))
	await _wait_scene(1)
	_check(
		not bool(boss2.call("is_phase_2"))
		and not bool(boss2.get("_phase2_announced"))
		and int(boss2.get("shield_element")) == 0
		and not bool(boss2.get("is_staggered")),
		"S4-Probe4h: Pooled Boss re-acquire + setup resets Phase 2, shield, and stagger flags"
	)

	sb_log["hs_count"] = 0
	var boss_sfx_2 := int(am.call("get_play_count", "boss_spawn")) if am != null else 0
	var b2_hc := boss2.get_node("HealthComponent")
	var boss2_max: float = float(b2_hc.get("max_health"))
	b2_hc.set("current_health", 0.0)
	b2_hc.emit_signal("health_changed", 0.0, boss2_max)
	_check(
		int(sb_log["hs_count"]) == 0
		and (int(am.call("get_play_count", "boss_spawn")) == boss_sfx_2 if am != null else true),
		"S4-Probe4i: Lethal hit (current <= 0) does NOT fire Phase 2 announcement"
	)

	eb.disconnect("shield_broken", on_sb)
	eb.disconnect("reaction_triggered", on_rx)
	eb.disconnect("hitstop_requested", on_hs)
	eb.disconnect("camera_shake_requested", on_sh)
	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 5: ObjectPool + hit_flash.gdshader + CutterEnemy state leakage
# ------------------------------------------------------------------------------
func _probe_5_pool_hit_flash_shader_and_cutter_leakage() -> void:
	_reset_all(true)
	var gm := _gm()

	var host := Node2D.new()
	root.add_child(host)
	current_scene = host

	var pool_script := load("res://components/ObjectPool.gd") as Script
	var pool := pool_script.new() as Node
	host.add_child(pool)
	var container := Node2D.new()
	host.add_child(container)

	var keys := ["swarmer", "charger", "cutter", "tank", "boss_resonant_core"]
	for k in keys:
		pool.call("register_pool", k, str(gm.get("ENEMY_SCENE_PATHS")[k]), 1, container)

	# 5a. For all 5 pooled enemy types: acquire -> hit flash + rim_electric -> release -> re-acquire clean
	for k in keys:
		var ent := pool.call("acquire", k) as Node2D
		ent.call("setup", gm.call("load_enemy_data", k))
		await _wait_scene(1)

		ent.call("apply_rope_tick", 1.0, 1)
		var ec := ent.get_node_or_null("ElementalComponent")
		if ec != null:
			ec.call("apply_element", 1, 2.0, "probe_rim", true, ent)
		_step_node(ent, 0.005, 0.005)

		var bv := ent.get_node_or_null("BodyVisual") as Node2D
		var smat := bv.material as ShaderMaterial if bv != null else null
		var active_flash := float(smat.get_shader_parameter("flash_amount")) if smat != null else -1.0
		var active_rim := float(smat.get_shader_parameter("rim_electric")) if smat != null else -1.0
		_check(
			active_flash >= 0.80 and active_rim > 0.0,
			"S4-Probe5a-%s: Flash & rim_electric activate on rope_tick + electro" % k,
			"flash=%.3f rim=%.3f" % [active_flash, active_rim]
		)

		pool.call("release", k, ent)
		var rel_flash := float(smat.get_shader_parameter("flash_amount")) if smat != null else -1.0
		var rel_rim := float(smat.get_shader_parameter("rim_electric")) if smat != null else -1.0
		_check(
			absf(rel_flash) < 0.001 and absf(rel_rim) < 0.001,
			"S4-Probe5b-%s: on_pool_release zeroes both flash_amount & rim_electric" % k,
			"flash=%.3f rim=%.3f" % [rel_flash, rel_rim]
		)

		var ent2 := pool.call("acquire", k) as Node2D
		var acq_flash := float(smat.get_shader_parameter("flash_amount")) if smat != null else -1.0
		var acq_rim := float(smat.get_shader_parameter("rim_electric")) if smat != null else -1.0
		ent2.call("setup", gm.call("load_enemy_data", k))
		var post_setup_flash := float(smat.get_shader_parameter("flash_amount")) if smat != null else -1.0
		var post_setup_rim := float(smat.get_shader_parameter("rim_electric")) if smat != null else -1.0

		var bv_count := 0
		for ch in ent2.get_children():
			if ch.name == "BodyVisual":
				bv_count += 1
		_check(
			absf(acq_flash) < 0.001 and absf(acq_rim) < 0.001
			and absf(post_setup_flash) < 0.001 and absf(post_setup_rim) < 0.001
			and bv_count == 1,
			"S4-Probe5c-%s: Re-acquire starts with 0.0 flash & rim and exactly 1 BodyVisual" % k,
			"bv_count=%d" % bv_count
		)
		pool.call("release", k, ent2)

	# 5b. Lethal apply_rope_tick auto-releases pooled enemy with 0.0 flash_amount & rim_electric
	var lethal_sw := pool.call("acquire", "swarmer") as Node2D
	lethal_sw.call("setup", gm.call("load_enemy_data", "swarmer"))
	await _wait_scene(1)
	lethal_sw.call("apply_rope_tick", 9999.0, 2)
	var l_bv := lethal_sw.get_node_or_null("BodyVisual") as Node2D
	var l_mat := l_bv.material as ShaderMaterial if l_bv != null else null
	_check(
		l_mat != null
		and absf(float(l_mat.get_shader_parameter("flash_amount"))) < 0.001
		and absf(float(l_mat.get_shader_parameter("rim_electric"))) < 0.001,
		"S4-Probe5d: Lethal rope_tick auto-releases pooled enemy with flash_amount=0.0 & rim_electric=0.0"
	)

	# 5c. CutterEnemy released/exited mid-intercept clears is_intercepting & target_rope_pos
	var player := (load("res://scenes/player/Player.tscn") as PackedScene).instantiate() as Node2D
	player.global_position = Vector2.ZERO
	host.add_child(player)
	await _wait_scene(1)
	var rope := player.get_node("ArcRopeSystem")
	Input.action_press("rope_hold")
	await _wait_scene(1)
	for x in [45.0, 90.0, 135.0, 180.0]:
		player.global_position = Vector2(x, 0.0)
		await _wait_scene(1)

	var cutter := pool.call("acquire", "cutter") as Node2D
	cutter.call("setup", gm.call("load_enemy_data", "cutter"))
	cutter.global_position = Vector2(90.0, 220.0)
	await _wait_scene(1)
	_step_node(cutter, 0.10, 0.05)
	_check(
		bool(cutter.get("is_intercepting")) == true and (cutter.get("target_rope_pos") as Vector2) != Vector2.ZERO,
		"S4-Probe5e-setup: CutterEnemy entered InterceptRope with non-zero target_rope_pos"
	)

	# Release directly while mid-InterceptRope
	pool.call("release", "cutter", cutter)
	_check(
		bool(cutter.get("is_intercepting")) == false and (cutter.get("target_rope_pos") as Vector2) == Vector2.ZERO,
		"S4-Probe5e: Releasing CutterEnemy mid-InterceptRope clears is_intercepting & target_rope_pos"
	)

	var cutter2 := pool.call("acquire", "cutter") as Node2D
	cutter2.call("setup", gm.call("load_enemy_data", "cutter"))
	cutter2.global_position = Vector2(90.0, 220.0)
	await _wait_scene(1)
	_step_node(cutter2, 0.10, 0.05)
	_check(bool(cutter2.get("is_intercepting")) == true, "S4-Probe5f-setup: Re-acquired CutterEnemy intercepts active rope")

	# Clear rope mid-intercept -> Cutter transitions to Chase & clears target_rope_pos
	rope.call("clear_rope")
	_step_node(cutter2, 0.10, 0.05)
	_check(
		bool(cutter2.get("is_intercepting")) == false and (cutter2.get("target_rope_pos") as Vector2) == Vector2.ZERO,
		"S4-Probe5f: Clearing rope mid-intercept transitions Cutter to Chase & clears target_rope_pos"
	)
	Input.action_release("rope_hold")
	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 6: Pause / exit cleanup, GridBackdrop out-of-bounds clamp, & run_loops/time_scale reset
# ------------------------------------------------------------------------------
func _probe_6_pause_exit_grid_clamp_and_run_reset() -> void:
	_reset_all(true)
	var gm := _gm()
	var eb := _eb()

	# 6a. DungeonRoom pause + out-of-bounds GridBackdrop clamp + exit cleanup
	gm.call("start_new_run", 1, false)
	await _wait_scene(4)
	var room1 := current_scene
	var cam := room1.get_node("Camera2D") as Camera2D
	var bg := room1.get_node("GridBackdrop") as ColorRect
	var rmat := bg.material as ShaderMaterial

	eb.emit_signal("camera_shake_requested", 24.0, 1.0)
	_step_node(room1, 0.05, 0.05)
	_check(cam.offset != Vector2.ZERO, "S4-Probe6a-setup: Camera shake moves camera.offset != ZERO")

	gm.call("toggle_pause")
	_check(cam.offset == Vector2.ZERO, "S4-Probe6a: DungeonRoom pause immediately zeroes camera.offset", "offset=%s" % str(cam.offset))
	_step_node(room1, 0.05, 0.05)
	_check(cam.offset == Vector2.ZERO, "S4-Probe6b: camera.offset stays ZERO while paused")
	gm.call("toggle_pause")

	# Out-of-bounds world coordinates clamp pulse_uv to [0, 1], pulse_strength & tension_level to [0, 1]
	eb.emit_signal("loop_triggered", PackedVector2Array([Vector2(-50000, -50000), Vector2(-49000, -50000), Vector2(-49000, -49000)]), 0.9, 0.9, 1.0, "OK", 1.0, 0.6)
	var uv_min: Vector2 = rmat.get_shader_parameter("pulse_uv")
	eb.emit_signal("loop_triggered", PackedVector2Array([Vector2(50000, 50000), Vector2(51000, 50000), Vector2(51000, 51000)]), 0.9, 0.9, 1.0, "OK", 1.0, 0.6)
	var uv_max: Vector2 = rmat.get_shader_parameter("pulse_uv")
	_check(
		uv_min.is_equal_approx(Vector2(0.0, 0.0)) and uv_max.is_equal_approx(Vector2(1.0, 1.0)) and not is_nan(uv_min.x) and not is_nan(uv_max.y),
		"S4-Probe6c: DungeonRoom GridBackdrop clamps out-of-bounds pulse_uv cleanly to [0,1]",
		"min=%s max=%s" % [str(uv_min), str(uv_max)]
	)

	room1.call("_trigger_grid_pulse", Vector2(99999, -99999), 50.0, 50.0)
	var ps_hi := float(rmat.get_shader_parameter("pulse_strength"))
	var tl_hi := float(rmat.get_shader_parameter("tension_level"))
	room1.call("_trigger_grid_pulse", Vector2.ZERO, -5.0, 0.0)
	var ps_lo := float(rmat.get_shader_parameter("pulse_strength"))
	var tl_lo := float(rmat.get_shader_parameter("tension_level"))
	_check(
		is_equal_approx(ps_hi, 1.0) and is_equal_approx(tl_hi, 1.0)
		and is_equal_approx(ps_lo, 0.0) and is_equal_approx(tl_lo, 0.0),
		"S4-Probe6d: DungeonRoom pulse_strength & tension_level clamp strictly within [0.0, 1.0]"
	)

	# Scene exit cleanup zeroes camera.offset, pulse_strength, tension_level
	eb.emit_signal("camera_shake_requested", 24.0, 1.0)
	room1.call("_trigger_grid_pulse", Vector2.ZERO, 1.0, 0.75)
	_step_node(room1, 0.05, 0.05)
	room1.call("_reset_visual_feedback")
	_check(
		cam.offset == Vector2.ZERO
		and is_equal_approx(float(rmat.get_shader_parameter("pulse_strength")), 0.0)
		and is_equal_approx(float(rmat.get_shader_parameter("tension_level")), 0.0),
		"S4-Probe6e: DungeonRoom exit cleanup zeroes camera.offset, pulse_strength, and tension_level"
	)

	# 6b. Stage1Arena pause + out-of-bounds clamp + exit cleanup
	gm.call("enter_sandbox")
	await _wait_scene(4)
	var arena := current_scene
	var a_cam := arena.get_node("Camera2D") as Camera2D
	var a_bg := arena.get_node("GridBackdrop") as ColorRect
	var a_mat := a_bg.material as ShaderMaterial

	eb.emit_signal("camera_shake_requested", 24.0, 1.0)
	_step_node(arena, 0.05, 0.05)
	_check(a_cam.offset != Vector2.ZERO, "S4-Probe6f-setup: Stage1Arena camera shake moves offset")
	gm.call("toggle_pause")
	_check(a_cam.offset == Vector2.ZERO, "S4-Probe6f: Stage1Arena pause zeroes camera.offset")
	gm.call("toggle_pause")

	eb.emit_signal("loop_triggered", PackedVector2Array([Vector2(-50000, 50000), Vector2(-49000, 50000), Vector2(-49000, 51000)]), 0.9, 0.9, 1.0, "OK", 1.0, 0.6)
	var a_uv: Vector2 = a_mat.get_shader_parameter("pulse_uv")
	_check(a_uv.is_equal_approx(Vector2(0.0, 1.0)), "S4-Probe6g: Stage1Arena out-of-bounds pulse_uv clamps cleanly to (0, 1)", "got=%s" % str(a_uv))

	arena.call("_trigger_grid_pulse", Vector2.ZERO, 99.0)
	_check(is_equal_approx(float(a_mat.get_shader_parameter("pulse_strength")), 1.0), "S4-Probe6h: Stage1Arena pulse_strength clamps to 1.0")
	arena.call("_reset_visual_feedback")
	_check(a_cam.offset == Vector2.ZERO and is_equal_approx(float(a_mat.get_shader_parameter("pulse_strength")), 0.0), "S4-Probe6i: Stage1Arena exit cleanup zeroes offset & pulse_strength")
	await _cleanup_scene()

	# 6c. Engine.time_scale & GameManager.run_loops reset across runs and non-PLAYING states
	_reset_all(true)
	var poly_ok := PackedVector2Array([Vector2(-60, -60), Vector2(60, -60), Vector2(60, 60), Vector2(-60, 60)])
	for st in [0, 2, 3, 4]:
		gm.call("set_game_state", st)
		eb.emit_signal("loop_triggered", poly_ok, 0.9, 0.9, 1.0, "OK", 1.0, 0.6)
	gm.call("set_game_state", 1)
	gm.set("is_paused", true)
	eb.emit_signal("loop_triggered", poly_ok, 0.9, 0.9, 1.0, "OK", 1.0, 0.6)
	_check(int(gm.get("run_loops")) == 0, "S4-Probe6j: loop_triggered while paused or non-PLAYING does NOT increment run_loops", "got=%d" % int(gm.get("run_loops")))

	gm.set("is_paused", false)
	eb.emit_signal("loop_triggered", poly_ok, 0.9, 0.9, 1.0, "OK", 1.0, 0.6)
	eb.emit_signal("loop_triggered", poly_ok, 0.9, 0.9, 1.0, "OK", 1.0, 0.6)
	_check(int(gm.get("run_loops")) == 2, "S4-Probe6k: loop_triggered in PLAYING increments run_loops to 2")

	eb.emit_signal("hitstop_requested", 0.08, 0.5)
	gm.call("set_slow_motion", true, 0.25)
	gm.call("start_new_run", 1, false)
	await _wait_scene(4)
	var guide_labels := ""
	for ch in current_scene.get_children():
		if ch is Label:
			guide_labels += (ch as Label).text + "\n"
	_check(
		int(gm.get("run_loops")) == 0
		and absf(Engine.time_scale - 1.0) < 0.01
		and not bool(gm.get("is_paused"))
		and guide_labels.contains("画圈")
		and not guide_labels.contains("干得好"),
		"S4-Probe6l: start_new_run resets run_loops, Engine.time_scale==1.0, and Room 1 guide text"
	)

	eb.emit_signal("loop_triggered", poly_ok, 0.9, 0.9, 1.0, "OK", 1.0, 0.6)
	gm.call("enter_sandbox")
	await _wait_scene(4)
	_check(int(gm.get("run_loops")) == 0 and absf(Engine.time_scale - 1.0) < 0.01, "S4-Probe6m: enter_sandbox resets run_loops & Engine.time_scale")

	eb.emit_signal("loop_triggered", poly_ok, 0.9, 0.9, 1.0, "OK", 1.0, 0.6)
	gm.call("return_to_title")
	await _wait_scene(4)
	_check(int(gm.get("run_loops")) == 0 and absf(Engine.time_scale - 1.0) < 0.01, "S4-Probe6n: return_to_title resets run_loops & Engine.time_scale")
	await _cleanup_scene()


# ------------------------------------------------------------------------------
# Probe 7: package_release.ps1 / README.txt / export_presets.cfg sanity checks
# ------------------------------------------------------------------------------
func _probe_7_packaging_and_deliverable_contracts() -> void:
	_check(FileAccess.file_exists("res://export_presets.cfg"), "S4-Probe7a: export_presets.cfg exists")
	if FileAccess.file_exists("res://export_presets.cfg"):
		var preset_txt := FileAccess.get_file_as_string("res://export_presets.cfg")
		_check(
			preset_txt.contains("Stage 4")
			and preset_txt.contains("v1.0")
			and preset_txt.contains("build/arc_loop.exe")
			and not preset_txt.to_lower().contains("stage 3"),
			"S4-Probe7b: export_presets.cfg updated to Stage 4 / v1.0 with no stale Stage 3 string"
		)

	if FileAccess.file_exists("res://scenes/main/TitleScreen.gd"):
		var title_src := FileAccess.get_file_as_string("res://scenes/main/TitleScreen.gd")
		_check(
			title_src.contains("V1.0 FINAL") and not title_src.to_upper().contains("STAGE 3"),
			"S4-Probe7c: TitleScreen.gd has V1.0 FINAL and no stale STAGE 3 string"
		)

	_check(FileAccess.file_exists("res://README.txt"), "S4-Probe7d: README.txt exists")
	if FileAccess.file_exists("res://README.txt"):
		var readme := FileAccess.get_file_as_string("res://README.txt")
		_check(
			readme.contains("[M]")
			and readme.contains("F1") and readme.contains("F2") and readme.contains("F3")
			and readme.contains("AudioStreamWAV") and readme.contains("22050")
			and readme.contains("grid_bg.gdshader") and readme.contains("hit_flash.gdshader")
			and readme.contains("生成式 AI")
			and readme.contains("bgp35415188l@163.com")
			and readme.contains("package_release.ps1")
			and not readme.contains("TODO")
			and not readme.contains("FIXME"),
			"S4-Probe7e: README.txt satisfies S4 submission, AI disclosure, controls, and clean-text contract"
		)

	_check(FileAccess.file_exists("res://tools/package_release.ps1"), "S4-Probe7f: tools/package_release.ps1 exists")
	if FileAccess.file_exists("res://tools/package_release.ps1"):
		var ps1 := FileAccess.get_file_as_string("res://tools/package_release.ps1")
		_check(
			ps1.contains("--import")
			and ps1.contains("--quit-after")
			and ps1.contains("run_stage2_tests.gd")
			and ps1.contains("challenger_probes.gd")
			and ps1.contains("run_stage3_tests.gd")
			and ps1.contains("challenger_s3_probes.gd")
			and ps1.contains("run_stage4_tests.gd")
			and ps1.contains("challenger_s4_probes.gd")
			and ps1.contains("--export-pack")
			and ps1.contains("LASTEXITCODE")
			and ps1.contains("Test-Path $TemplateExe")
			and not ps1.contains("Start-Sleep"),
			"S4-Probe7g: package_release.ps1 sequentially checks all 6 suites + export-pack + template guard without sleep"
		)

	# Verify no fabricated build/arc_loop.exe exists when official export template is absent
	var proj_dir := ProjectSettings.globalize_path("res://")
	var repo_dir := proj_dir.path_join("..").simplify_path()
	var template_exe := repo_dir.path_join("tools/godot/editor_data/export_templates/4.7.2.stable/windows_release_x86_64.exe")
	var built_exe := proj_dir.path_join("build/arc_loop.exe")
	if not FileAccess.file_exists(template_exe):
		_check(
			not FileAccess.file_exists(built_exe),
			"S4-Probe7h: No fabricated build/arc_loop.exe exists without official 4.7.2 export template"
		)
	else:
		_check(true, "S4-Probe7h: Official 4.7.2 export template present on disk")
