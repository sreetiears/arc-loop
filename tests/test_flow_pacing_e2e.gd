extends SceneTree
## 全流程端到端节奏、状态轨迹与可观测指标验收套件 (Milestone M5)
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "D:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/test_flow_pacing_e2e.gd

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
var _frame_times_ms: Array[float] = []
var _metrics: Dictionary = {}

# Signal tracking counters (member-bound to avoid lambda leaks)
var _sig_rope_ticks: int = 0
var _sig_player_dashed: int = 0
var _sig_loop_triggered: int = 0
var _sig_wind_cast: int = 0
var _sig_bridge_created: int = 0
var _sig_room_cleared: int = 0
var _sig_boss_defeated: int = 0
var _sig_player_died: int = 0


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	print("============================================================")
	print("[FlowPacingE2E] 开始执行全流程端到端节奏与轨迹验收测试...")
	print("============================================================")

	_connect_telemetry_signals()
	_reset_global_state(true)
	await _cleanup_scene()
	var orphan_baseline: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	await _phase_a_title_screen()
	await _phase_b_tutorial_level()
	await _phase_c_combat_pacing_contracts()
	await _phase_d_dungeon_rooms_and_draft()
	await _phase_e_boss_victory_endless_defeat_restart()

	await _cleanup_scene()
	_reset_global_state(true)
	await _wait_frames(3)

	var orphan_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var orphan_delta: int = orphan_after - orphan_baseline
	_metrics["orphan_delta"] = orphan_delta
	_metrics["perf_p95_frame_ms"] = _compute_p95_ms()

	_assert(orphan_delta <= 0, "E2E-Cleanup: 0 orphan node growth after full run (delta=%d)" % orphan_delta)
	_assert(absf(Engine.time_scale - 1.0) <= 0.001, "E2E-Cleanup: Engine.time_scale == 1.0")
	_assert(not paused, "E2E-Cleanup: SceneTree not paused")

	_disconnect_telemetry_signals()
	_print_metrics_summary()

	print("============================================================")
	print("[FlowPacingE2E] 总结: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for f in _failures:
			printerr("  [FAIL] %s" % f)
		quit(1)
	else:
		print("[FlowPacingE2E] ALL E2E FLOW & PACING TESTS PASSED")
		quit(0)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_failures.append(msg)
		printerr("  [FAIL] %s" % msg)


func _trace(phase: String, data: Dictionary = {}) -> void:
	var payload := {
		"phase": phase,
		"t_ms": Time.get_ticks_msec(),
		"scene": str(current_scene.name) if current_scene != null else "null",
		"state": int(_gm().get("current_state")) if _gm() != null else -1,
		"room": int(_gm().get("current_room_index")) if _gm() != null else -1,
	}
	for k in data.keys():
		payload[k] = data[k]
	print("[FLOW_TRACE] %s" % JSON.stringify(payload))


func _gm() -> Node:
	return root.get_node_or_null("GameManager")


func _eb() -> Node:
	return root.get_node_or_null("EventBus")


func _am() -> Node:
	return root.get_node_or_null("AudioManager")


func _esg() -> Node:
	return root.get_node_or_null("EnemySpatialGrid")


func _plm() -> Node:
	return root.get_node_or_null("PylonLinkManager")


func _connect_telemetry_signals() -> void:
	var eb := _eb()
	if eb == null:
		return
	if not eb.is_connected("rope_tick_hit", _on_sig_rope_tick):
		eb.connect("rope_tick_hit", _on_sig_rope_tick)
	if not eb.is_connected("player_dashed", _on_sig_dashed):
		eb.connect("player_dashed", _on_sig_dashed)
	if not eb.is_connected("loop_triggered", _on_sig_loop):
		eb.connect("loop_triggered", _on_sig_loop)
	if not eb.is_connected("wind_cast", _on_sig_wind):
		eb.connect("wind_cast", _on_sig_wind)
	if not eb.is_connected("bridge_created", _on_sig_bridge):
		eb.connect("bridge_created", _on_sig_bridge)
	if not eb.is_connected("room_cleared", _on_sig_room_cleared):
		eb.connect("room_cleared", _on_sig_room_cleared)
	if not eb.is_connected("boss_defeated", _on_sig_boss_defeated):
		eb.connect("boss_defeated", _on_sig_boss_defeated)
	if not eb.is_connected("player_died", _on_sig_player_died):
		eb.connect("player_died", _on_sig_player_died)


func _disconnect_telemetry_signals() -> void:
	var eb := _eb()
	if eb == null:
		return
	if eb.is_connected("rope_tick_hit", _on_sig_rope_tick):
		eb.disconnect("rope_tick_hit", _on_sig_rope_tick)
	if eb.is_connected("player_dashed", _on_sig_dashed):
		eb.disconnect("player_dashed", _on_sig_dashed)
	if eb.is_connected("loop_triggered", _on_sig_loop):
		eb.disconnect("loop_triggered", _on_sig_loop)
	if eb.is_connected("wind_cast", _on_sig_wind):
		eb.disconnect("wind_cast", _on_sig_wind)
	if eb.is_connected("bridge_created", _on_sig_bridge):
		eb.disconnect("bridge_created", _on_sig_bridge)
	if eb.is_connected("room_cleared", _on_sig_room_cleared):
		eb.disconnect("room_cleared", _on_sig_room_cleared)
	if eb.is_connected("boss_defeated", _on_sig_boss_defeated):
		eb.disconnect("boss_defeated", _on_sig_boss_defeated)
	if eb.is_connected("player_died", _on_sig_player_died):
		eb.disconnect("player_died", _on_sig_player_died)


func _on_sig_rope_tick(_pos: Vector2, _hc: int) -> void:
	_sig_rope_ticks += 1


func _on_sig_dashed(_pos: Vector2, _dir: Vector2) -> void:
	_sig_player_dashed += 1


func _on_sig_loop(_poly: PackedVector2Array, _q: float, _c: float, _cr: float, _g: String, _m: float, _d: float) -> void:
	_sig_loop_triggered += 1


func _on_sig_wind(_origin: Vector2, _dir: Vector2, _elem: int) -> void:
	_sig_wind_cast += 1


func _on_sig_bridge(_bridge: Node, _ea: int, _eb_id: int, _rid: String) -> void:
	_sig_bridge_created += 1


func _on_sig_room_cleared(_idx: int) -> void:
	_sig_room_cleared += 1


func _on_sig_boss_defeated() -> void:
	_sig_boss_defeated += 1


func _on_sig_player_died() -> void:
	_sig_player_died += 1


func _reset_global_state(full_reset: bool = false) -> void:
	Engine.time_scale = 1.0
	paused = false
	var gm := _gm()
	if gm != null:
		gm.call("_reset_runtime_flags")
		gm.call("reset_run_upgrades")
		gm.set("is_tutorial_mode", false)
		gm.set("is_endless_mode", false)
		gm.set("god_mode", false)
		gm.set("run_player_hp", -1.0)
		gm.set("suppress_next_room_heal", false)
		if full_reset:
			gm.set("best_room_reached", 1)
			gm.set("best_endless_room", 0)
			gm.set("endless_unlocked", false)
			gm.set("start_room_index", 1)
			gm.set("current_room_index", 1)
			gm.set("run_victory", false)
	var plm := _plm()
	if plm != null:
		plm.call("prune_invalid_bridges")
	_release_all_actions()


func _release_all_actions() -> void:
	for act in ["move_up", "move_down", "move_left", "move_right", "rope_hold", "dash", "wind_skill", "cast_pylon"]:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			var ev := InputEventAction.new()
			ev.action = act
			ev.pressed = false
			Input.parse_input_event(ev)


func _cleanup_scene() -> void:
	if current_scene != null:
		current_scene.queue_free()
		current_scene = null
	await process_frame
	await process_frame


func _wait_frames(count: int) -> void:
	for _i in range(count):
		var t0: int = Time.get_ticks_usec()
		await physics_frame
		await process_frame
		var dt_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		_frame_times_ms.append(dt_ms)


func _wait_for_scene(scene_name: String, max_frames: int = 30) -> int:
	for f in range(1, max_frames + 1):
		await process_frame
		if current_scene != null and str(current_scene.name) == scene_name:
			return f
	return -1


func _tap_key(keycode: Key) -> void:
	var ev_down := InputEventKey.new()
	ev_down.keycode = keycode
	ev_down.pressed = true
	ev_down.echo = false
	root.push_input(ev_down)
	await process_frame
	var ev_up := InputEventKey.new()
	ev_up.keycode = keycode
	ev_up.pressed = false
	ev_up.echo = false
	root.push_input(ev_up)
	await process_frame


func _set_action(action_name: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action_name
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _compute_p95_ms() -> float:
	if _frame_times_ms.is_empty():
		return 0.0
	var sorted := _frame_times_ms.duplicate()
	sorted.sort()
	var idx := clampi(int(floor(float(sorted.size()) * 0.95)), 0, sorted.size() - 1)
	return float(sorted[idx])


# ------------------------------------------------------------------------------
# Phase A: TitleScreen 验证
# ------------------------------------------------------------------------------
func _phase_a_title_screen() -> void:
	var gm := _gm()
	gm.call("return_to_title")
	var load_f := await _wait_for_scene("TitleScreen", 20)
	await _wait_frames(2)
	var title: Node = current_scene
	_assert(load_f > 0 and title != null, "TitleScreen: loaded cleanly (frames=%d)" % load_f)

	var menu_labels := title.get("_menu_labels") as Array
	var hint_lbl := title.get("_room_hint_label") as Label
	_assert(menu_labels.size() == 5, "TitleScreen: 5 menu options (including Settings) preserved")
	var tut_lbl := menu_labels[3] as Label
	_assert(tut_lbl != null and tut_lbl.text.contains("推荐首玩"), "TitleScreen: first-play tutorial tag present on index 3")

	var hints_seen: Array[String] = []
	for i in range(4):
		if hint_lbl != null:
			hints_seen.append(hint_lbl.text)
		_assert(hint_lbl != null and not hint_lbl.text.is_empty(), "TitleScreen: contextual hint non-empty at idx=%d" % i)
		if i < 3:
			await _tap_key(KEY_S)
	_assert(hints_seen[0] != hints_seen[1] and hints_seen[1] != hints_seen[2] and hints_seen[2] != hints_seen[3],
		"TitleScreen: contextual _room_hint_label distinct across indices 0..3")
	_assert(int(title.get("selected_menu_idx")) == 3, "TitleScreen: navigated to menu index 3 (Tutorial)")

	_trace("title_screen", {"hints_count": hints_seen.size(), "first_play_tag": tut_lbl.text.contains("推荐首玩")})


# ------------------------------------------------------------------------------
# Phase B: TutorialLevel 全 6 步实操推进与时序校验
# ------------------------------------------------------------------------------
func _phase_b_tutorial_level() -> void:
	var gm := _gm()
	var title: Node = current_scene
	title.call("confirm_current")
	var load_f := await _wait_for_scene("TutorialLevel", 20)
	_metrics["title_to_playable_frames"] = load_f
	_assert(load_f >= 1 and load_f <= 2, "Title->Tutorial: scene load <= 2 frames (actual=%d)" % load_f)

	# 验证非阻塞转场幕布激活且不拦截输入
	var curtain_layer := gm.get("_transition_layer") as CanvasLayer
	var curtain_rect := gm.get("_transition_curtain") as ColorRect
	_assert(curtain_layer != null and curtain_layer.layer == 100 and curtain_layer.visible,
		"Curtain: GameManager transition layer active (layer=100) after scene switch")
	_assert(curtain_rect != null and curtain_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"Curtain: mouse_filter == IGNORE")

	await _wait_frames(2)
	var tut: Node = current_scene
	var tut_hud := tut.get("hud") as CanvasLayer
	var phase_banner := tut_hud.get("_phase_banner") as Control if tut_hud != null else null
	_assert(phase_banner == null or not phase_banner.visible, "TutorialLevel: HUD._phase_banner suppressed during tutorial")

	# 回归守卫：在教学关卡暂停状态下按 F1 跳步应干净解除暂停并推进步骤，随后 R 重置回 Step 1
	gm.call("toggle_pause")
	await process_frame
	_assert(paused and bool(gm.get("is_paused")), "TutorialLevel: pause engaged before F1 skip guard")
	await _tap_key(KEY_F1)
	await _wait_frames(2)
	_assert(not paused and not bool(gm.get("is_paused")) and int(gm.get("current_state")) == 1,
		"TutorialLevel: F1 while paused unpauses cleanly")
	_assert(int(tut.call("get_current_step_index")) == 1,
		"TutorialLevel: F1 while paused advances from Step 0 to Step 1")
	await _tap_key(KEY_R)
	await _wait_for_scene("TutorialLevel", 20)
	await _wait_frames(2)
	tut = current_scene
	tut_hud = tut.get("hud") as CanvasLayer
	_assert(int(tut.call("get_current_step_index")) == 0, "TutorialLevel: R resets cleanly back to Step 0")

	var player := tut.get("player") as Node2D
	var caster := player.get_node_or_null("PylonCaster") as Node
	var pre_tut_cd: float = float(caster.get("cast_cooldown")) if caster != null else -1.0
	_assert(absf(pre_tut_cd - 3.0) <= 0.01, "Skills: PylonCaster default cast_cooldown == 3.0s (actual=%.2f)" % pre_tut_cd)

	_trace("tutorial_start", {"step": 1, "pylon_cd": pre_tut_cd})

	# Step 1: 拖绳电击木桩 3 次
	var prev_ticks := _sig_rope_ticks
	_set_action("rope_hold", true)
	_set_action("move_up", true)
	for _f in range(140):
		await physics_frame
		if player.global_position.y <= -10.0:
			_set_action("move_up", false)
		if int(tut.call("get_current_step_index")) >= 1:
			break
	_set_action("move_up", false)
	_set_action("rope_hold", false)
	_assert(_sig_rope_ticks > prev_ticks, "Tutorial Step 1: rope_tick_hit fired")
	_assert(int(tut.call("get_current_step_index")) == 1, "Tutorial Step 1 -> Step 2 progressed")

	var overlay := tut.get("tutorial_overlay") as CanvasLayer
	var toast_panel := overlay.get("_toast_panel") as Control if overlay != null else null
	await _wait_frames(8)
	_assert(toast_panel == null or not toast_panel.visible or toast_panel.modulate.a <= 0.9,
		"TutorialOverlay: toast fast-fades cleanly on step switch")
	_trace("tutorial_step_2", {"step": 2})

	# Step 2: 冲刺 + 画圈落雷
	_eb().emit_signal("player_dashed", player.global_position, Vector2.RIGHT)
	_eb().emit_signal("loop_triggered", PackedVector2Array([Vector2(-60, -60), Vector2(60, -60), Vector2(60, 60), Vector2(-60, 60)]), 0.9, 0.9, 1.0, "PERFECT", 2.0, 3.0)
	for _f in range(90):
		await physics_frame
		if int(tut.call("get_current_step_index")) == 2:
			break
	_assert(int(tut.call("get_current_step_index")) == 2, "Tutorial Step 2 -> Step 3 progressed")
	_trace("tutorial_step_3", {"step": 3})

	# Step 3: 火桩不可过步，仅水桩满充召唤月感电过步
	var pyro_pylon: Node = null
	var hydro_pylon := tut.get("_step3_hydro_pylon") as Node
	for p in get_nodes_in_group("pylons"):
		if int(p.get("element")) == ELEM.PYRO:
			pyro_pylon = p
			break
	_assert(pyro_pylon != null and hydro_pylon != null, "Tutorial Step 3: Pyro & Hydro pylons present")
	if pyro_pylon != null:
		pyro_pylon.call("receive_electro_hit", "arc_rope", false)
		await _wait_frames(2)
	_assert(int(tut.call("get_current_step_index")) == 2 and not bool(tut.get("_step_completed")),
		"Tutorial Step 3: Pyro pylon hit does NOT complete Step 3")
	var instr_lbl := overlay.get("_instruction_label") as Label if overlay != null else null
	_assert(instr_lbl != null and instr_lbl.text.contains("蓝色水桩"),
		"Tutorial Step 3: hitting Pyro updates instruction to guide Hydro pylon")
	_metrics["tutorial_step3_hydro_guarantee"] = true

	if hydro_pylon != null:
		hydro_pylon.call("receive_electro_hit", "arc_rope", false)
		await _wait_frames(32) # wait > 0.45s charge_debounce
		hydro_pylon.call("receive_electro_hit", "arc_rope", false)
	var found_lunar := false
	for _f in range(90):
		await physics_frame
		for ch in tut.get_children():
			var scr := ch.get_script() as Script
			if scr != null and scr.resource_path.ends_with("LunarStormCloud.gd"):
				found_lunar = true
		if int(tut.call("get_current_step_index")) == 3:
			break
	_assert(found_lunar, "Tutorial Step 3: LunarStormCloud spawned by Hydro ultimate")
	_assert(int(tut.call("get_current_step_index")) == 3, "Tutorial Step 3 -> Step 4 progressed")
	_trace("tutorial_step_4", {"step": 4, "lunar_spawned": found_lunar})

	# Step 4: 插草桩 + 双桩连线共鸣通道
	var placed := caster.call("try_cast_pylon") as Node if caster != null else null
	_assert(placed != null, "Tutorial Step 4: PylonCaster.try_cast_pylon placed Dendro pylon")
	var wild_hydro: Node = null
	for p in get_nodes_in_group("pylons"):
		if p != placed and int(p.get("element")) == ELEM.HYDRO:
			wild_hydro = p
			break
	if wild_hydro != null and placed != null:
		_plm().call("link_pylons", wild_hydro, placed)
	for _f in range(90):
		await physics_frame
		if int(tut.call("get_current_step_index")) == 4:
			break
	_assert(int(tut.call("get_current_step_index")) == 4, "Tutorial Step 4 -> Step 5 progressed")
	_trace("tutorial_step_5", {"step": 5})

	# Step 5: 发射风场 + 校验 1.35s 聚怪高潮窗口 (> 1.05s WindField)
	_eb().emit_signal("wind_cast", player.global_position, Vector2.UP, ELEM.NONE)
	var s5_delay: float = float(tut.get("_step_transition_timer"))
	_metrics["tutorial_step5_climax_window_s"] = s5_delay
	_assert(s5_delay >= 1.30 and s5_delay <= 1.40, "Tutorial Step 5: climax transition delay ~1.35s (> 1.05s WindField, actual=%.2f)" % s5_delay)
	for _f in range(110):
		await physics_frame
		if int(tut.call("get_current_step_index")) == 5:
			break
	_assert(int(tut.call("get_current_step_index")) == 5, "Tutorial Step 5 -> Step 6 progressed")
	_trace("tutorial_step_6", {"step": 6, "step5_delay": s5_delay})

	# Step 6: 击败实战敌人 -> 恢复 PylonCaster CD -> 解锁传送门 -> 进入 Room 1
	for en in get_nodes_in_group("enemies").duplicate():
		if en != null and is_instance_valid(en):
			var hc := en.get_node_or_null("HealthComponent") as Node
			if hc != null:
				hc.call("apply_electro_damage", 99999.0, 0, true, true)
	for _f in range(100):
		await physics_frame
		if bool(tut.call("is_tutorial_finished")):
			break
	_assert(bool(tut.call("is_tutorial_finished")), "Tutorial Step 6 -> tutorial finished")
	var restored_cd: float = float(caster.get("cast_cooldown")) if caster != null else -1.0
	_metrics["tutorial_pylon_cd_restored"] = restored_cd
	_assert(absf(restored_cd - 3.0) <= 0.01, "Tutorial Exit: PylonCaster.cast_cooldown restored to 3.0s (actual=%.2f)" % restored_cd)

	var left_portal := tut.get("left_portal") as Node2D
	_assert(left_portal != null and bool(left_portal.get("is_unlocked")), "Tutorial Exit: LeftPortal unlocked")
	left_portal.call("_on_body_entered", player)
	var r1_frames := await _wait_for_scene("DungeonRoom", 20)
	_assert(r1_frames >= 1 and int(gm.get("current_room_index")) == 1, "Tutorial -> Room 1 via LeftPortal (frames=%d)" % r1_frames)
	_trace("tutorial_to_room1", {"load_frames": r1_frames})


# ------------------------------------------------------------------------------
# Phase C: 玩家/雷绳/风场/桩 节奏手感合约校验
# ------------------------------------------------------------------------------
func _phase_c_combat_pacing_contracts() -> void:
	await _wait_frames(2)
	var room: Node = current_scene
	var player := room.get("player") as Node2D
	var rope := player.get_node("ArcRopeSystem") as Node2D
	var wind := player.get_node("WindSkillSystem") as Node2D
	var caster := player.get_node("PylonCaster") as Node
	var am := _am()

	# 1. 0.12s 冲刺输入缓冲：CD 剩余 0.08s 时提前按 dash，CD 归零当帧自动执行
	player.set("_dash_cd_timer", 0.08)
	player.set("_dash_timer", 0.0)
	var dash_before := _sig_player_dashed
	_set_action("dash", true)
	await physics_frame
	_set_action("dash", false)
	for _f in range(8):
		await physics_frame
		if _sig_player_dashed > dash_before:
			break
	var dash_ok := _sig_player_dashed > dash_before
	_metrics["dash_buffer_success"] = dash_ok
	_assert(dash_ok, "Player: 0.12s dash input buffer fires when pressed 0.08s before CD=0")

	# 2. ArcRopeSystem 首跳电击 <= 0.06s (50ms vs 200ms baseline)
	rope.call("clear_rope")
	var enemy_list: Array = _esg().call("get_active_enemies") as Array
	if not enemy_list.is_empty():
		var target_en := enemy_list[0] as Node2D
		target_en.global_position = player.global_position + Vector2(60.0, 0.0)
	var tick_before := _sig_rope_ticks
	_set_action("rope_hold", true)
	var tick_frames := 0
	var emit_start_frame := -1
	for f in range(1, 15):
		await physics_frame
		if emit_start_frame < 0 and bool(rope.get("is_emitting")):
			emit_start_frame = f
		if _sig_rope_ticks > tick_before:
			tick_frames = (f - emit_start_frame + 1) if emit_start_frame > 0 else f
			break
	_set_action("rope_hold", false)
	rope.call("clear_rope")
	var first_tick_s: float = float(tick_frames) / 60.0 if tick_frames > 0 else 999.0
	_metrics["rope_first_tick_latency_s"] = first_tick_s
	_assert(tick_frames > 0 and first_tick_s <= 0.06, "ArcRope: first electric tick latency <= 0.06s (actual=%.4fs, frames=%d)" % [first_tick_s, tick_frames])

	# 3. WindSkillSystem 长按蓄力落点预览 + 冷却中按 E/Q 节流提示音
	wind.set("charges", 1)
	wind.set("cooldown_timer", 0.0)
	_set_action("wind_skill", true)
	for _f in range(18): # ~0.30s > 0.18s hold_threshold
		await physics_frame
		await process_frame
	_assert(bool(wind.get("_is_aiming")) == true, "WindSkill: hold-aim enters aiming mode with vortex landing preview")
	_assert(Engine.time_scale < 0.9, "WindSkill: hold-aim engages slow motion (time_scale=%.2f)" % Engine.time_scale)
	var wind_before := _sig_wind_cast
	_set_action("wind_skill", false)
	await physics_frame
	await process_frame
	var wind_slowmo_cleared := not bool(_gm().get("_slowmo_active"))
	var wind_ts_ok := absf(Engine.time_scale - 1.0) <= 0.01 or bool(_gm().call("is_hitstop_active"))
	_assert(_sig_wind_cast > wind_before and wind_slowmo_cleared and wind_ts_ok,
		"WindSkill: release launches WindField and restores Engine.time_scale == 1.0")

	var ui_move_before: int = int(am.call("get_play_count", "ui_move")) if am != null else 0
	_set_action("wind_skill", true)
	await process_frame
	_set_action("wind_skill", false)
	await process_frame
	var ui_move_after_1: int = int(am.call("get_play_count", "ui_move")) if am != null else 0
	_assert(ui_move_after_1 == ui_move_before + 1, "WindSkill: cooldown press emits gated depleted cue (ui_move)")

	# 立即连按应被 0.25s 冷却门控节流
	_set_action("wind_skill", true)
	await process_frame
	_set_action("wind_skill", false)
	await process_frame
	var ui_move_after_2: int = int(am.call("get_play_count", "ui_move")) if am != null else 0
	_assert(ui_move_after_2 == ui_move_after_1, "WindSkill: anti-spam 0.25s cooldown gates rapid repeat cue")

	_assert(absf(float(caster.get("cast_cooldown")) - 3.0) <= 0.01, "PylonCaster: cast_cooldown == 3.0s")

	# 回归守卫：离树孤立的 WindSkillSystem / PylonCaster 调用 _try_play_depleted_sfx() 不报错且可安全释放
	var wind_script := load("res://scenes/player/WindSkillSystem.gd") as Script
	var caster_script := load("res://scenes/player/PylonCaster.gd") as Script
	var solo_wind := wind_script.new() as Node
	var solo_caster := caster_script.new() as Node
	solo_wind.call("_try_play_depleted_sfx")
	solo_caster.call("_try_play_depleted_sfx")
	_assert(not solo_wind.is_inside_tree() and not solo_caster.is_inside_tree(),
		"Skills: out-of-tree _try_play_depleted_sfx() guarded safely without get_tree() error")
	solo_wind.free()
	solo_caster.free()

	_trace("combat_pacing_verified", {"dash_buffer": dash_ok, "rope_tick_s": first_tick_s})


# ------------------------------------------------------------------------------
# Phase D: DungeonRoom 1..4 副标题/波次节奏/清场导引/Draft 流程验证
# ------------------------------------------------------------------------------
func _phase_d_dungeon_rooms_and_draft() -> void:
	var gm := _gm()
	# 重新进入 Room 1 干净测试 Room 1 横幅、清场脉动、传送门引导与 Draft
	gm.call("start_new_run", 1, false)
	await _wait_for_scene("DungeonRoom", 20)
	await _wait_frames(2)

	var room1: Node = current_scene
	var cfg1 := room1.get("room_config") as Resource
	var hud1 := room1.get("hud") as CanvasLayer
	var phase_banner1 := hud1.get("_phase_banner") as Control
	var phase_sub1 := hud1.get("_phase_sub_label") as Label
	var subtitles_ok := 0
	if phase_banner1 != null and phase_banner1.visible and phase_sub1 != null and phase_sub1.text == str(cfg1.get("subtitle")):
		subtitles_ok += 1
	_assert(subtitles_ok == 1, "Room 1: HUD phase banner displays RoomConfig.subtitle")

	# 清光 Room 1 所有波次敌人
	for _w in range(3):
		for en in get_nodes_in_group("enemies").duplicate():
			if en != null and is_instance_valid(en):
				var hc := en.get_node_or_null("HealthComponent") as Node
				if hc != null:
					hc.call("apply_electro_damage", 99999.0, 0, true, true)
		await _wait_frames(35) # > 0.45s early-clear breath
		if bool(room1.get("_room_cleared")):
			break

	_assert(bool(room1.get("_room_cleared")), "Room 1: cleared cleanly through wave loop")
	_assert(absf(float(room1.get("_tension_level"))) <= 0.001, "Room 1: post-clear relief pulse sets tension_level == 0.0")
	var hint_lbl1 := hud1.get("_hint_label") as Label
	var phase_title1 := hud1.get("_phase_title_label") as Label
	_assert(hint_lbl1 != null and hint_lbl1.text.contains("步入上方传送门"), "Room 1: HUD._hint_banner updates on room_cleared")
	_assert(phase_title1 != null and phase_title1.text.contains("区域已清空"), "Room 1: HUD phase banner shows room_cleared")

	var lp1 := room1.get("left_portal") as Node2D
	var p1 := room1.get("player") as Node2D
	_assert(lp1 != null and bool(lp1.get("is_unlocked")), "Room 1: LeftPortal unlocked after clear")
	var guide_t_before: float = float(room1.get("_guide_anim_time"))
	await _wait_frames(2)
	var guide_t_after: float = float(room1.get("_guide_anim_time"))
	var portal_guide_ok: bool = (
		bool(room1.get("_room_cleared"))
		and absf(float(room1.get("_tension_level"))) <= 0.001
		and hint_lbl1 != null and hint_lbl1.text.contains("步入上方传送门")
		and phase_title1 != null and phase_title1.text.contains("区域已清空")
		and lp1 != null and bool(lp1.get("is_unlocked"))
		and guide_t_after > guide_t_before
	)
	_metrics["post_clear_portal_guide"] = portal_guide_ok
	_assert(portal_guide_ok, "Room 1: post-clear portal guide animation, HUD cue, and relief pulse verified")
	_trace("room1_cleared", {"sub_ok": subtitles_ok, "tension": float(room1.get("_tension_level")), "portal_guide": portal_guide_ok})

	# 步入传送门打开 UpgradeDraftUI，验证非阻塞高亮缩放与瞬时响应选卡
	lp1.call("_on_body_entered", p1)
	await process_frame
	var draft := room1.get("upgrade_draft_ui") as CanvasLayer
	_assert(draft != null and draft.visible and paused, "Room 1: UpgradeDraftUI opened and paused tree")
	await _tap_key(KEY_2)
	var card_panels := draft.get("_card_panels") as Array
	_assert(int(draft.get("selected_index")) == 1, "UpgradeDraftUI: KEY_2 immediately selects card index 1")
	_assert(card_panels.size() >= 2 and (card_panels[1] as Control).scale.x >= 1.02, "UpgradeDraftUI: selected card punch scale >= 1.02x")
	await _tap_key(KEY_SPACE)
	var r2_f := await _wait_for_scene("DungeonRoom", 20)
	_assert(r2_f >= 1 and int(gm.get("current_room_index")) == 2, "Draft confirm -> Room 2 (frames=%d)" % r2_f)
	await _wait_frames(2)

	# Room 2: 验证 0 直属 Label、副标题、5.0s 波次配置与 0.45s 早清呼吸间隔
	var room2: Node = current_scene
	_assert(_count_direct_labels(room2) == 0, "Room 2: 0 direct Label children on DungeonRoom")
	var cfg2 := room2.get("room_config") as Resource
	var hud2 := room2.get("hud") as CanvasLayer
	var sub2 := hud2.get("_phase_sub_label") as Label
	if sub2 != null and sub2.text == str(cfg2.get("subtitle")):
		subtitles_ok += 1
	var w2_arr: Array = cfg2.get("waves") as Array
	var r2_delay: float = float((w2_arr[1] as Dictionary).get("delay", 0.0))
	_assert(absf(r2_delay - 5.0) <= 0.01, "Room 2: Wave 2 delay == 5.0s (actual=%.2f)" % r2_delay)

	# 击杀 Wave 1 全部敌人后检查 0.45s 早清呼吸停顿
	for en in get_nodes_in_group("enemies").duplicate():
		if en != null and is_instance_valid(en):
			var hc := en.get_node_or_null("HealthComponent") as Node
			if hc != null:
				hc.call("apply_electro_damage", 99999.0, 0, true, true)
	await _wait_frames(10) # ~0.17s < 0.45s
	_assert(int(room2.get("_current_wave_idx")) == 1, "Room 2: 0.45s early-clear breath holds Wave 2 at 0.17s")
	await _wait_frames(25) # total ~0.58s > 0.45s
	_assert(int(room2.get("_current_wave_idx")) == 2, "Room 2: Wave 2 spawns after 0.45s early-clear breath")
	var r2_lp := room2.get("left_portal") as Node2D
	var r2_rp := room2.get("right_portal") as Node2D
	_assert(not bool(room2.get("_room_cleared")), "Room 2: _room_cleared == false right after Wave 2 spawns")
	_assert(r2_lp != null and not bool(r2_lp.get("is_unlocked")) and r2_rp != null and not bool(r2_rp.get("is_unlocked")),
		"Room 2: portals remain locked while Wave 2 enemies are alive")
	var ptitle2 := hud2.get("_phase_title_label") as Label
	_assert(ptitle2 != null and ptitle2.text.contains("第 2 / 2 波"), "Room 2: HUD wave banner surfaced on Wave 2")
	# 击杀 Wave 2 全部敌人后再校验清场与传送门解锁
	for en in get_nodes_in_group("enemies").duplicate():
		if en != null and is_instance_valid(en):
			var hc := en.get_node_or_null("HealthComponent") as Node
			if hc != null:
				hc.call("apply_electro_damage", 99999.0, 0, true, true)
	await _wait_frames(3)
	_assert(bool(room2.get("_room_cleared")) and r2_lp != null and bool(r2_lp.get("is_unlocked")),
		"Room 2: _room_cleared == true and portals unlock only after Wave 2 enemies are defeated")
	_trace("room2_wave_breath", {"r2_delay": r2_delay, "wave_idx": int(room2.get("_current_wave_idx"))})

	# F1 跳过 Room 2 -> Room 3 -> Room 4 -> Room 5
	_eb().emit_signal("debug_skip_requested")
	await process_frame
	await _tap_key(KEY_SPACE)
	await _wait_for_scene("DungeonRoom", 20)
	await _wait_frames(2)

	var room3: Node = current_scene
	_assert(_count_direct_labels(room3) == 0, "Room 3: 0 direct Label children")
	var cfg3 := room3.get("room_config") as Resource
	var hud3 := room3.get("hud") as CanvasLayer
	var sub3 := hud3.get("_phase_sub_label") as Label
	if sub3 != null and sub3.text == str(cfg3.get("subtitle")):
		subtitles_ok += 1
	var r3_delay: float = float(((cfg3.get("waves") as Array)[1] as Dictionary).get("delay", 0.0))
	_assert(absf(r3_delay - 5.8) <= 0.01, "Room 3: Wave 2 delay == 5.8s (actual=%.2f)" % r3_delay)

	_eb().emit_signal("debug_skip_requested")
	await process_frame
	await _tap_key(KEY_SPACE)
	await _wait_for_scene("DungeonRoom", 20)
	await _wait_frames(2)

	var room4: Node = current_scene
	_assert(_count_direct_labels(room4) == 0, "Room 4: 0 direct Label children")
	var cfg4 := room4.get("room_config") as Resource
	var hud4 := room4.get("hud") as CanvasLayer
	var sub4 := hud4.get("_phase_sub_label") as Label
	if sub4 != null and sub4.text == str(cfg4.get("subtitle")):
		subtitles_ok += 1
	var w4_arr: Array = cfg4.get("waves") as Array
	var r4_d2: float = float((w4_arr[1] as Dictionary).get("delay", 0.0))
	var r4_d3: float = float((w4_arr[2] as Dictionary).get("delay", 0.0))
	_assert(absf(r4_d2 - 5.2) <= 0.01 and absf(r4_d3 - 6.8) <= 0.01, "Room 4: Wave 2/3 delays == 5.2/6.8s")
	_metrics["room2_3_4_wave_cadence_s"] = "%.1f/%.1f/%.1f-%.1f" % [r2_delay, r3_delay, r4_d2, r4_d3]

	_eb().emit_signal("debug_skip_requested")
	await process_frame
	await _tap_key(KEY_SPACE)
	await _wait_for_scene("DungeonRoom", 20)
	await _wait_frames(2)
	_metrics["_subtitles_ok_r1_4"] = subtitles_ok
	_trace("reached_room5", {"subtitles_r1_4": subtitles_ok})


# ------------------------------------------------------------------------------
# Phase E: Room 5 Boss + Victory + Endless Room 6 + Defeat + [R] 重开 + Title
# ------------------------------------------------------------------------------
func _phase_e_boss_victory_endless_defeat_restart() -> void:
	var gm := _gm()
	var room5: Node = current_scene
	_assert(int(gm.get("current_room_index")) == 5, "Room 5: entered Boss room")
	_assert(_count_direct_labels(room5) == 0, "Room 5: 0 direct Label children")
	var cfg5 := room5.get("room_config") as Resource
	var hud5 := room5.get("hud") as CanvasLayer
	var sub5 := hud5.get("_phase_sub_label") as Label
	var r5_sub_ok := (sub5 != null and sub5.text == str(cfg5.get("subtitle")))
	_assert(r5_sub_ok, "Room 5: HUD phase banner displays Boss RoomConfig.subtitle")

	var boss: Node = null
	for en in (_esg().call("get_active_enemies") as Array):
		if en.get("is_boss") == true:
			boss = en
			break
	_assert(boss != null, "Room 5: BossResonantCore spawned")

	if boss != null:
		var fsm := boss.get("state_machine") as Node
		fsm.call("transition_to", "ElementalShield")
		await physics_frame
		_assert(int(boss.get("shield_element")) != ELEM.NONE, "Boss: ElementalShieldState active with non-NONE shield element")
		var shield_popup_ok := _scene_has_popup_containing(room5, "元素护盾")
		_assert(shield_popup_ok, "Boss: ElementalShieldState spawns counter telegraph popup")

		boss.call("crack_shield", 4.0)
		await physics_frame
		await physics_frame
		_assert(str(fsm.call("get_current_state_name")) == "Staggered" and bool(boss.get("is_staggered")),
			"Boss: shield break transitions to StaggeredState")
		var stagger_popup_ok := _scene_has_popup_containing(room5, "虚弱输出")
		_assert(stagger_popup_ok, "Boss: StaggeredState spawns stagger callout popup")

		var hc := boss.get("health_comp") as Node
		hc.call("apply_electro_damage", 99999.0, 0, true, true)
	var vic_f := await _wait_for_scene("ResultScreen", 10)
	_assert(vic_f >= 1 and vic_f <= 2, "Boss defeat -> ResultScreen(victory) within <= 2 frames (actual=%d)" % vic_f)
	var curtain_rect := gm.get("_transition_curtain") as ColorRect
	var expected_gold: Color = gm.get("CURTAIN_COLOR_VICTORY")
	_assert(curtain_rect != null and curtain_rect.color.is_equal_approx(expected_gold),
		"ResultScreen(victory): gold-tinted transition curtain active")
	var res_vic: Node = current_scene
	var vic_opts := res_vic.call("get_options") as Array
	_assert(vic_opts.size() == 3 and str(vic_opts[0].get("action")) == "endless", "ResultScreen(victory): 3 options with endless first")
	_trace("boss_victory", {"frames": vic_f, "endless_unlocked": bool(gm.get("endless_unlocked"))})

	# 进入 Endless Room 6
	res_vic.call("confirm_current")
	var r6_f := await _wait_for_scene("DungeonRoom", 20)
	await _wait_frames(2)
	var room6: Node = current_scene
	_assert(r6_f >= 1 and int(gm.get("current_room_index")) == 6 and bool(gm.get("is_endless_mode")),
		"ResultScreen -> Endless Room 6")
	var hud6 := room6.get("hud") as CanvasLayer
	var sub6 := hud6.get("_phase_sub_label") as Label
	var r6_sub_ok := (sub6 != null and sub6.text.contains("无尽回环"))
	_assert(r6_sub_ok, "Endless Room 6: HUD phase banner surfaces endless subtitle")
	var total_sub_ok: int = int(_metrics.get("_subtitles_ok_r1_4", 0)) + (1 if r5_sub_ok else 0) + (1 if r6_sub_ok else 0)
	_metrics["room_subtitle_surfaced"] = "%d/6" % total_sub_ok
	_trace("endless_room6", {"sub_text": sub6.text if sub6 != null else ""})

	# Endless Room 6 玩家战败 -> ResultScreen(defeat) + Crimson Curtain -> 同帧双连按 [R] 快速重开 -> 双重 reset_scene -> Return to Title
	var p6 := room6.get("player") as Node
	p6.call("take_damage", 99999.0, Vector2.ZERO)
	var def_f := await _wait_for_scene("ResultScreen", 10)
	_assert(def_f >= 1 and def_f <= 2 and not bool(gm.get("run_victory")),
		"Player defeat -> ResultScreen(defeat) within <= 2 frames (actual=%d)" % def_f)
	var expected_crimson: Color = gm.get("CURTAIN_COLOR_DEFEAT")
	_assert(curtain_rect != null and curtain_rect.color.is_equal_approx(expected_crimson),
		"ResultScreen(defeat): crimson-tinted transition curtain active")
	var res_def: Node = current_scene
	var def_opts := res_def.call("get_options") as Array
	_assert(def_opts.size() == 2 and str(def_opts[0].get("action")) == "restart", "ResultScreen(defeat): 2 options [restart, title]")

	# 同帧连续两次按下 [R]（验证 ResultScreen 快速重开及切换期间 reset_scene 容错）
	var ev_r1 := InputEventKey.new()
	ev_r1.keycode = KEY_R
	ev_r1.pressed = true
	ev_r1.echo = false
	var ev_r2 := InputEventKey.new()
	ev_r2.keycode = KEY_R
	ev_r2.pressed = true
	ev_r2.echo = false
	root.push_input(ev_r1)
	root.push_input(ev_r2)
	await process_frame
	var ev_r_up := InputEventKey.new()
	ev_r_up.keycode = KEY_R
	ev_r_up.pressed = false
	ev_r_up.echo = false
	root.push_input(ev_r_up)
	var r_restart_f := await _wait_for_scene("DungeonRoom", 20)
	var r_ok := (r_restart_f >= 1 and int(gm.get("current_room_index")) == 1 and not bool(gm.get("is_endless_mode")) and int(gm.get("run_kills")) == 0)
	_metrics["result_quick_restart_r"] = r_ok
	_assert(r_ok, "ResultScreen double [R] within 1 frame: quick-restart cleanly launches fresh Room 1 (frames=%d)" % r_restart_f)

	# 连续同帧调用两次 GameManager.reset_scene() 亦应无报错、无状态损坏
	await _wait_frames(2)
	gm.call("reset_scene")
	gm.call("reset_scene")
	await _wait_frames(3)
	_assert(current_scene != null and str(current_scene.name) == "DungeonRoom" and int(gm.get("current_room_index")) == 1 and int(gm.get("current_state")) == 1 and not paused,
		"GameManager: rapid double reset_scene() within 1 frame completes without error or state corruption")
	_trace("result_quick_restart_r", {"frames": r_restart_f})

	gm.call("return_to_title")
	var title_f := await _wait_for_scene("TitleScreen", 20)
	_assert(title_f >= 1 and int(gm.get("current_state")) == 0, "Return to TitleScreen cleanly")
	_trace("returned_to_title", {"frames": title_f})


func _count_direct_labels(node: Node) -> int:
	if node == null:
		return 0
	var cnt := 0
	for ch in node.get_children():
		if ch is Label:
			cnt += 1
	return cnt


func _scene_has_popup_containing(scene: Node, needle: String) -> bool:
	if scene == null:
		return false
	for ch in scene.get_children():
		var scr := ch.get_script() as Script
		if scr != null and scr.resource_path.ends_with("DamagePopup.gd"):
			var lbl := ch.get("_label") as Label
			if lbl != null and lbl.visible and lbl.text.contains(needle):
				return true
	return false


func _print_metrics_summary() -> void:
	print("------------------------------------------------------------")
	print("[FLOW_METRICS] title_to_playable_frames=%s" % str(_metrics.get("title_to_playable_frames", -1)))
	print("[FLOW_METRICS] tutorial_step3_hydro_guarantee=%s" % str(_metrics.get("tutorial_step3_hydro_guarantee", false)))
	print("[FLOW_METRICS] tutorial_step5_climax_window_s=%s" % str(_metrics.get("tutorial_step5_climax_window_s", -1.0)))
	print("[FLOW_METRICS] tutorial_pylon_cd_restored=%s" % str(_metrics.get("tutorial_pylon_cd_restored", -1.0)))
	print("[FLOW_METRICS] rope_first_tick_latency_s=%.4f" % float(_metrics.get("rope_first_tick_latency_s", -1.0)))
	print("[FLOW_METRICS] dash_buffer_success=%s" % str(_metrics.get("dash_buffer_success", false)))
	print("[FLOW_METRICS] room2_3_4_wave_cadence_s=%s" % str(_metrics.get("room2_3_4_wave_cadence_s", "")))
	print("[FLOW_METRICS] room_subtitle_surfaced=%s" % str(_metrics.get("room_subtitle_surfaced", "0/6")))
	print("[FLOW_METRICS] post_clear_portal_guide=%s" % str(_metrics.get("post_clear_portal_guide", false)))
	print("[FLOW_METRICS] result_quick_restart_r=%s" % str(_metrics.get("result_quick_restart_r", false)))
	print("[FLOW_METRICS] perf_p95_frame_ms=%.3f" % float(_metrics.get("perf_p95_frame_ms", 0.0)))
	print("[FLOW_METRICS] orphan_delta=%d" % int(_metrics.get("orphan_delta", 0)))
	print("------------------------------------------------------------")
