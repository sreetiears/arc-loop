extends SceneTree
## Stage 4 全量无头黑盒自动化验收测试套件 (S4-1 ~ S4-5)
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "D:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/run_stage4_tests.gd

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

const REQUIRED_SFX_IDS: Array[String] = [
	"electro_tick",
	"loop_ok",
	"loop_great",
	"loop_perfect",
	"kill_chime",
	"ice_shatter",
	"overload_boom",
	"electro_charged",
	"lunar_bolt",
	"lunar_crit",
	"hyperbloom",
	"wind_cast",
	"pylon_cast",
	"pylon_charge",
	"pylon_ult",
	"bridge_created",
	"dash",
	"rope_cut",
	"player_hurt",
	"portal_unlock",
	"portal_enter",
	"upgrade_pick",
	"boss_spawn",
	"victory",
	"defeat",
	"ui_move",
	"ui_confirm",
]

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	print("============================================================")
	print("[Stage4Tests] 开始执行 S4-1 ~ S4-5 全量黑盒验收测试...")
	print("============================================================")

	await _test_1_audio_manager_and_synth()
	await _test_2_grid_backdrop_shader()
	await _test_3_hit_flash_body_visual()
	await _test_4_combat_juice_and_telegraphs()
	await _test_5_onboarding_ui_and_deliverables()

	await _cleanup_current_scene()
	_reset_global_state(true)

	print("============================================================")
	print("[Stage4Tests] 总结: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  FAILED: ", msg)
		quit(1)
	else:
		print("[Stage4Tests] ALL TESTS PASSED")
		quit(0)


# ------------------------------------------------------------------------------
# 通用断言与场景/输入/步进辅助工具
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


func _create_host() -> Node2D:
	await _cleanup_current_scene()
	_reset_global_state(true)
	var host := Node2D.new()
	host.name = "Stage4TestHost"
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
	_reset_global_state(true)


func _cleanup_current_scene() -> void:
	_release_all_test_actions()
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


func _tap_key(keycode: Key) -> void:
	var ev_down := InputEventKey.new()
	ev_down.keycode = keycode
	ev_down.physical_keycode = keycode
	ev_down.pressed = true
	Input.parse_input_event(ev_down)
	await process_frame

	var ev_up := InputEventKey.new()
	ev_up.keycode = keycode
	ev_up.physical_keycode = keycode
	ev_up.pressed = false
	Input.parse_input_event(ev_up)
	await process_frame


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


func _spawn_player(host: Node, pos: Vector2) -> Node2D:
	var packed := load("res://scenes/player/Player.tscn") as PackedScene
	var player := packed.instantiate() as Node2D
	player.global_position = pos
	player.add_to_group("player")
	host.add_child(player)
	return player


func _spawn_enemy_scene(host: Node, enemy_id: String, pos: Vector2) -> Node2D:
	var gm := _get_autoload("GameManager")
	var scene_path := str(gm.get("ENEMY_SCENE_PATHS").get(enemy_id, ""))
	var packed := load(scene_path) as PackedScene
	var enemy := packed.instantiate() as Node2D
	enemy.global_position = pos
	host.add_child(enemy)
	var data: Resource = gm.call("load_enemy_data", enemy_id)
	if enemy.has_method("setup") and data != null:
		enemy.call("setup", data)
	return enemy


func _spawn_dummy_enemy(host: Node, pos: Vector2, is_dummy: bool = true) -> Node2D:
	var packed := load("res://scenes/enemies/TestEnemy.tscn") as PackedScene
	var enemy := packed.instantiate() as Node2D
	enemy.set("is_dummy", is_dummy)
	enemy.global_position = pos
	host.add_child(enemy)
	return enemy


func _spawn_pylon(host: Node, element: int, pos: Vector2, is_wild: bool = true) -> Node2D:
	var packed := load("res://scenes/world/ElementalPylon.tscn") as PackedScene
	var pylon := packed.instantiate() as Node2D
	pylon.global_position = pos
	host.add_child(pylon)
	pylon.call("setup", element, is_wild)
	return pylon


func _collect_labels(node: Node) -> Array[Label]:
	var out: Array[Label] = []
	var nodes: Array[Node] = []
	_collect_subtree(node, nodes)
	for n in nodes:
		if n is Label:
			out.append(n as Label)
	return out


func _labels_contain(labels: Array[Label], needle: String) -> bool:
	for lbl in labels:
		if is_instance_valid(lbl) and lbl.text.contains(needle):
			return true
	return false


func _labels_joined_text(labels: Array[Label]) -> String:
	var parts: Array[String] = []
	for lbl in labels:
		if is_instance_valid(lbl):
			parts.append(lbl.text)
	return "\n".join(parts)


# ------------------------------------------------------------------------------
# S4-1: AudioManager Autoload、程序化 WAV 合成、节流、连杀升调、静音与严判映射
# ------------------------------------------------------------------------------
func _test_1_audio_manager_and_synth() -> void:
	print("[S4-1] 验证 AudioManager 程序化音频引擎、节流、连杀升调与静音...")
	_reset_global_state(true)
	var am := _get_autoload("AudioManager")
	var eb := _get_autoload("EventBus")
	var gm := _get_autoload("GameManager")

	_assert(am != null, "S4-1: AudioManager Autoload 已注册并加载")
	if am == null:
		return
	_assert(am.process_mode == Node.PROCESS_MODE_ALWAYS, "S4-1: AudioManager process_mode == PROCESS_MODE_ALWAYS")

	# mute_audio InputMap
	_assert(InputMap.has_action("mute_audio"), "S4-1: InputMap 包含 mute_audio 动作")
	var has_m_key := false
	if InputMap.has_action("mute_audio"):
		for ev in InputMap.action_get_events("mute_audio"):
			if ev is InputEventKey and ((ev as InputEventKey).keycode == KEY_M or (ev as InputEventKey).physical_keycode == KEY_M):
				has_m_key = true
	_assert(has_m_key, "S4-1: mute_audio 绑定 KEY_M")

	# 14 路语音池
	var voice_players := 0
	for ch in am.get_children():
		if ch is AudioStreamPlayer and ch.process_mode == Node.PROCESS_MODE_ALWAYS:
			voice_players += 1
	_assert(voice_players >= 14, "S4-1: AudioManager 预置 >=14 个 PROCESS_MODE_ALWAYS AudioStreamPlayer 语音槽 (actual=%d)" % voice_players)

	# 全部 27 个必须音效 ID 已注册且 WAV 合法
	var reg_ids: Array = am.call("get_registered_sfx_ids")
	var all_ids_ok := true
	var missing_ids: Array[String] = []
	for req_id in REQUIRED_SFX_IDS:
		if not reg_ids.has(req_id):
			all_ids_ok = false
			missing_ids.append(req_id)
	_assert(all_ids_ok, "S4-1: 全部 27 个 S4 必需 SFX ID 已注册 (missing=%s)" % str(missing_ids))

	var all_wavs_valid := true
	var bad_wav_ids: Array[String] = []
	for req_id in REQUIRED_SFX_IDS:
		am.call("advance_timers", 0.2)
		var played := bool(am.call("play_sfx", req_id, 1.0, 0.0))
		var last: Dictionary = am.call("get_last_played_sfx")
		var v_idx := int(last.get("voice_index", -1))
		var wav_ok := false
		if played and str(last.get("id", "")) == req_id and v_idx >= 0 and v_idx < am.get_child_count():
			var vp := am.get_child(v_idx) as AudioStreamPlayer
			if vp != null and vp.stream is AudioStreamWAV:
				var wav := vp.stream as AudioStreamWAV
				if wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.mix_rate == 22050 and not wav.stereo and wav.data.size() > 0:
					wav_ok = true
		if not wav_ok:
			all_wavs_valid = false
			bad_wav_ids.append(req_id)
	_assert(all_wavs_valid, "S4-1: 全部 27 个音效合成有效 16-bit 22050Hz Mono AudioStreamWAV (bad=%s)" % str(bad_wav_ids))
	_assert(int(am.call("get_play_count", "")) == REQUIRED_SFX_IDS.size(), "S4-1: get_play_count('') 准确统计总播放次数")

	# electro_tick 0.065s 冷却节流
	am.call("reset_state", true)
	var tick_1 := bool(am.call("play_sfx", "electro_tick", 1.0, 0.0))
	var tick_2 := bool(am.call("play_sfx", "electro_tick", 1.0, 0.0))
	am.call("advance_timers", 0.08)
	var tick_3 := bool(am.call("play_sfx", "electro_tick", 1.0, 0.0))
	_assert(tick_1 == true and tick_2 == false and tick_3 == true, "S4-1: electro_tick 在 0.065s 冷却内节流，advance_timers(0.08) 后解锁")

	# kill_streak 升调 (1.0 -> 1.45) 与 2.2s 衰减及非 PLAYING 防误触
	am.call("reset_state", true)
	gm.call("set_game_state", 0) # TITLE
	eb.emit_signal("enemy_killed", Vector2.ZERO)
	_assert(int(am.call("get_kill_streak")) == 0 and int(am.call("get_play_count", "kill_chime")) == 0, "S4-1: 非 PLAYING 状态 enemy_killed 不触发 kill_chime")

	gm.call("set_game_state", 1) # PLAYING
	var pitch_1 := 0.0
	var pitch_2 := 0.0
	var pitch_10 := 0.0
	var pitch_12 := 0.0
	for k in range(1, 13):
		eb.emit_signal("enemy_killed", Vector2.ZERO)
		var last_k: Dictionary = am.call("get_last_played_sfx")
		var cur_p := float(last_k.get("pitch", 0.0))
		if k == 1:
			pitch_1 = cur_p
		elif k == 2:
			pitch_2 = cur_p
		elif k == 10:
			pitch_10 = cur_p
		elif k == 12:
			pitch_12 = cur_p
	_assert_approx(pitch_1, 1.0, 0.005, "S4-1: 第 1 击 kill_chime pitch_scale == 1.0")
	_assert_approx(pitch_2, 1.05, 0.005, "S4-1: 第 2 击 kill_chime pitch_scale == 1.05")
	_assert_approx(pitch_10, 1.45, 0.005, "S4-1: 第 10 击 kill_chime pitch_scale 升至 1.45")
	_assert_approx(pitch_12, 1.45, 0.005, "S4-1: 第 12 击 kill_chime pitch_scale 上限钳制于 1.45")

	am.call("advance_timers", 2.3)
	_assert(int(am.call("get_kill_streak")) == 0 and is_equal_approx(float(am.call("get_current_kill_pitch")), 1.0), "S4-1: 超过 2.2s 连杀窗口后 kill_streak 归零")

	# M 键静音与 toggle_mute() + audio_mute_changed 信号
	am.call("reset_state", true)
	var mute_events: Array[bool] = []
	var on_mute_changed := func(m: bool) -> void:
		mute_events.append(m)
	eb.connect("audio_mute_changed", on_mute_changed)

	await _tap_key(KEY_M)
	_assert(bool(am.call("is_muted")) == true and mute_events == [true], "S4-1: 按 M 键开启全局静音并发射 audio_mute_changed(true)")
	var count_before_muted := int(am.call("get_play_count", ""))
	var muted_play := bool(am.call("play_sfx", "ui_confirm", 1.0, 0.0))
	_assert(muted_play == false and int(am.call("get_play_count", "")) == count_before_muted, "S4-1: 静音状态下 play_sfx 返回 false 且不增加播放计数")

	var toggled_back := bool(am.call("toggle_mute"))
	_assert(toggled_back == false and bool(am.call("is_muted")) == false and mute_events == [true, false], "S4-1: toggle_mute() 解除静音并发射 audio_mute_changed(false)")
	_assert(bool(am.call("play_sfx", "ui_confirm", 1.0, 0.0)) == true, "S4-1: 解除静音后 play_sfx 恢复正常播放")
	eb.disconnect("audio_mute_changed", on_mute_changed)

	# rope_tick_hit vs 通用 enemy_damaged
	am.call("reset_state", true)
	eb.emit_signal("enemy_damaged", Vector2.ZERO, 35.0, false, false)
	_assert(int(am.call("get_play_count", "electro_tick")) == 0, "S4-1: 普通 enemy_damaged 不误触发 electro_tick")

	var rope_host := await _create_host()
	var _r_player := _spawn_player(rope_host, Vector2.ZERO)
	var _r_dummy := _spawn_dummy_enemy(rope_host, Vector2(40, 0), true)
	await _step_frames(2)
	var rope_hits := {"count": 0}
	var on_rope_tick := func(_pos: Vector2, _hc: int) -> void:
		rope_hits["count"] = int(rope_hits["count"]) + 1
	eb.connect("rope_tick_hit", on_rope_tick)
	_send_action("rope_hold", true)
	await _step_frames(1)
	_step_subtree(rope_host, 0.25, 0.05)
	_send_action("rope_hold", false)
	eb.disconnect("rope_tick_hit", on_rope_tick)
	_assert(int(rope_hits["count"]) >= 1 and int(am.call("get_play_count", "electro_tick")) >= 1, "S4-1: ArcRopeSystem 节点跳伤发射 rope_tick_hit 并触发 electro_tick")
	await _cleanup_host(rope_host)

	# player_hurt 严格减血判伤（忽略进房初始化与回血）
	am.call("reset_state", true)
	eb.emit_signal("player_health_changed", 100.0, 100.0) # 初始化同步
	eb.emit_signal("player_health_changed", 100.0, 100.0) # 无变化
	eb.emit_signal("player_health_changed", 120.0, 120.0) # 回血/提升
	_assert(int(am.call("get_play_count", "player_hurt")) == 0, "S4-1: 初始化与回血不误触 player_hurt")
	eb.emit_signal("player_health_changed", 85.0, 120.0) # 实际掉血
	_assert(int(am.call("get_play_count", "player_hurt")) == 1, "S4-1: 血量实际下降时触发 player_hurt")
	eb.emit_signal("room_loaded", 2, "Room 2", false, false)
	eb.emit_signal("player_health_changed", 60.0, 100.0) # 进房后首帧同步
	_assert(int(am.call("get_play_count", "player_hurt")) == 1, "S4-1: room_loaded 后首帧血量同步不误触 player_hurt")

	# 真实 DungeonRoom 场景回归：room_loaded 后发射 player_health_changed，保证进房后首次受击必定播放 player_hurt
	_reset_global_state(true)
	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	_step_subtree(current_scene, 0.05, 0.05)
	_assert(int(am.call("get_play_count", "player_hurt")) == 0, "S4-1 回归: 真实 DungeonRoom 进房初始化不误触 player_hurt")
	var dr_player := current_scene.get_node_or_null("Player")
	_assert(dr_player != null, "S4-1 回归: DungeonRoom 存在 Player 节点")
	if dr_player != null:
		var took_first_hit := bool(dr_player.call("take_damage", 15.0, Vector2(40.0, 0.0)))
		_assert(
			took_first_hit and int(am.call("get_play_count", "player_hurt")) == 1,
			"S4-1 回归: 真实 DungeonRoom 进房后首次受击立即播放 player_hurt"
		)
	await _cleanup_current_scene()
	_reset_global_state(true)

	# RESULT victory / defeat 触发及 boss_defeated 不误触 victory
	am.call("reset_state", true)
	gm.call("set_game_state", 1) # PLAYING
	eb.emit_signal("boss_defeated")
	_assert(int(am.call("get_play_count", "victory")) == 0, "S4-1: boss_defeated 本身不误播 victory（保障无尽模式）")

	gm.set("run_victory", true)
	gm.call("set_game_state", 4) # RESULT
	_assert(int(am.call("get_play_count", "victory")) == 1 and int(am.call("get_play_count", "defeat")) == 0, "S4-1: 胜利进入 RESULT 播放 victory")

	gm.call("set_game_state", 1)
	gm.set("run_victory", false)
	gm.call("set_game_state", 4) # RESULT
	_assert(int(am.call("get_play_count", "defeat")) == 1, "S4-1: 战败进入 RESULT 播放 defeat")

	# 其余核心信号映射验证 (dash / shield_broken / loop grades)
	am.call("reset_state", true)
	eb.emit_signal("player_dashed", Vector2.ZERO, Vector2.RIGHT)
	eb.emit_signal("shield_broken", Vector2.ZERO, null, "test")
	eb.emit_signal("loop_triggered", PackedVector2Array(), 0.9, 0.9, 1.0, "PERFECT", 2.0, 3.0)
	eb.emit_signal("loop_triggered", PackedVector2Array(), 0.7, 0.7, 1.0, "GREAT", 1.4, 2.0)
	eb.emit_signal("loop_triggered", PackedVector2Array(), 0.4, 0.4, 1.0, "OK", 1.0, 0.6)
	_assert(
		int(am.call("get_play_count", "dash")) == 1
		and int(am.call("get_play_count", "ice_shatter")) == 1
		and int(am.call("get_play_count", "loop_perfect")) == 1
		and int(am.call("get_play_count", "loop_great")) == 1
		and int(am.call("get_play_count", "loop_ok")) == 1,
		"S4-1: player_dashed / shield_broken / loop_triggered(PERFECT/GREAT/OK) 准确映射至对应音效"
	)


# ------------------------------------------------------------------------------
# S4-2: shaders/grid_bg.gdshader & 4 大场景 GridBackdrop 挂载与脉冲响应
# ------------------------------------------------------------------------------
func _test_2_grid_backdrop_shader() -> void:
	print("[S4-2] 验证 grid_bg.gdshader 与 4 大场景 GridBackdrop Z 序/脉冲响应...")
	_reset_global_state(true)
	var gm := _get_autoload("GameManager")
	var eb := _get_autoload("EventBus")

	_assert(ResourceLoader.exists("res://shaders/grid_bg.gdshader"), "S4-2: shaders/grid_bg.gdshader 文件存在")
	var grid_shader := load("res://shaders/grid_bg.gdshader") as Shader
	_assert(grid_shader != null, "S4-2: grid_bg.gdshader 可正常编译加载为 Shader")

	# 1. TitleScreen (Control UI: show_behind_parent = true, index = 0)
	gm.call("return_to_title")
	await _wait_for_scene_change(4)
	var title := current_scene
	var title_bg := title.get_node_or_null("GridBackdrop") as ColorRect
	_assert(
		title_bg != null
		and title_bg.material is ShaderMaterial
		and (title_bg.material as ShaderMaterial).shader == grid_shader,
		"S4-2: TitleScreen 挂载 GridBackdrop ColorRect 并绑定 grid_bg.gdshader"
	)
	if title_bg != null:
		_assert(
			title_bg.show_behind_parent == true
			and title_bg.get_index() == 0
			and title_bg.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and title_bg.focus_mode == Control.FOCUS_NONE,
			"S4-2: TitleScreen GridBackdrop 设置 show_behind_parent=true、位于索引 0 且忽略鼠标/焦点"
		)

	# 2. ResultScreen (Control UI: show_behind_parent = true, index = 0)
	gm.call("finish_run", true)
	await _wait_for_scene_change(4)
	var result := current_scene
	var result_bg := result.get_node_or_null("GridBackdrop") as ColorRect
	_assert(
		result_bg != null
		and result_bg.material is ShaderMaterial
		and (result_bg.material as ShaderMaterial).shader == grid_shader,
		"S4-2: ResultScreen 挂载 GridBackdrop ColorRect 并绑定 grid_bg.gdshader"
	)
	if result_bg != null:
		_assert(
			result_bg.show_behind_parent == true
			and result_bg.get_index() == 0
			and result_bg.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and result_bg.focus_mode == Control.FOCUS_NONE,
			"S4-2: ResultScreen GridBackdrop 设置 show_behind_parent=true、位于索引 0 且忽略鼠标/焦点"
		)

	# 3. DungeonRoom (2D 世界场景: z_index = -10, pulse_uv/pulse_strength 响应与衰减)
	_reset_global_state(true)
	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	var room1 := current_scene
	var room_bg := room1.get_node_or_null("GridBackdrop") as ColorRect
	var half_sz: Vector2 = room1.get("arena_half_size")
	_assert(
		room_bg != null
		and room_bg.material is ShaderMaterial
		and (room_bg.material as ShaderMaterial).shader == grid_shader,
		"S4-2: DungeonRoom 挂载 GridBackdrop ColorRect 并绑定 grid_bg.gdshader"
	)
	if room_bg != null:
		_assert(
			room_bg.z_index == -10
			and room_bg.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and room_bg.focus_mode == Control.FOCUS_NONE
			and room_bg.position.is_equal_approx(-half_sz)
			and room_bg.size.is_equal_approx(half_sz * 2.0),
			"S4-2: DungeonRoom GridBackdrop z_index=-10 且覆盖完整竞技场尺寸"
		)
		var rmat := room_bg.material as ShaderMaterial
		# 触发一个质心为 (380, -215) 的多边形闭环
		var poly := PackedVector2Array([
			Vector2(330, -265), Vector2(430, -265), Vector2(430, -165), Vector2(330, -165)
		])
		eb.emit_signal("loop_triggered", poly, 0.9, 0.9, 1.0, "PERFECT", 2.0, 3.0)
		var expected_uv := Vector2(
			clampf((380.0 + half_sz.x) / (2.0 * half_sz.x), 0.0, 1.0),
			clampf((-215.0 + half_sz.y) / (2.0 * half_sz.y), 0.0, 1.0)
		)
		var actual_uv: Vector2 = rmat.get_shader_parameter("pulse_uv")
		var ps_after := float(rmat.get_shader_parameter("pulse_strength"))
		_assert_approx(ps_after, 1.0, 0.05, "S4-2: DungeonRoom loop_triggered 将 pulse_strength 置为 1.0")
		_assert(actual_uv.distance_to(expected_uv) <= 0.02, "S4-2: DungeonRoom pulse_uv 世界坐标映射正确 (actual=%s, expected=%s)" % [str(actual_uv), str(expected_uv)])
		_step_subtree(room1, 0.30, 0.05)
		var ps_decayed := float(rmat.get_shader_parameter("pulse_strength"))
		_assert(ps_decayed < 0.5 and ps_decayed >= 0.0, "S4-2: DungeonRoom pulse_strength 随时间平滑衰减")

	# Room 5 boss_spawned 触发 pulse 与 tension_level
	_reset_global_state(true)
	gm.call("start_new_run", 5, false)
	await _wait_for_scene_change(4)
	var room5 := current_scene
	var room5_bg := room5.get_node_or_null("GridBackdrop") as ColorRect
	if room5_bg != null and room5_bg.material is ShaderMaterial:
		var r5mat := room5_bg.material as ShaderMaterial
		_assert(float(r5mat.get_shader_parameter("tension_level")) >= 0.5, "S4-2: Room 5 Boss 战提升 GridBackdrop tension_level")
		eb.emit_signal("boss_spawned", null, "TestBoss", 2400.0)
		_assert_approx(float(r5mat.get_shader_parameter("pulse_strength")), 1.0, 0.05, "S4-2: boss_spawned 触发 GridBackdrop pulse_strength == 1.0")

	# 4. Stage1Arena (2D 世界场景: z_index = -10, pulse_uv/pulse_strength)
	_reset_global_state(true)
	gm.call("enter_sandbox")
	await _wait_for_scene_change(4)
	var arena := current_scene
	var arena_bg := arena.get_node_or_null("GridBackdrop") as ColorRect
	_assert(
		arena_bg != null
		and arena_bg.material is ShaderMaterial
		and (arena_bg.material as ShaderMaterial).shader == grid_shader,
		"S4-2: Stage1Arena 挂载 GridBackdrop ColorRect 并绑定 grid_bg.gdshader"
	)
	if arena_bg != null:
		_assert(
			arena_bg.z_index == -10
			and arena_bg.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and arena_bg.focus_mode == Control.FOCUS_NONE,
			"S4-2: Stage1Arena GridBackdrop z_index=-10 且忽略鼠标/焦点"
		)
		var amat := arena_bg.material as ShaderMaterial
		var poly_a := PackedVector2Array([
			Vector2(400, -350), Vector2(500, -350), Vector2(500, -250), Vector2(400, -250)
		])
		eb.emit_signal("loop_triggered", poly_a, 0.9, 0.9, 1.0, "GREAT", 1.4, 2.0)
		var exp_uv_a := Vector2(
			clampf((450.0 + 900.0) / 1800.0, 0.0, 1.0),
			clampf((-300.0 + 600.0) / 1200.0, 0.0, 1.0)
		)
		var act_uv_a: Vector2 = amat.get_shader_parameter("pulse_uv")
		_assert_approx(float(amat.get_shader_parameter("pulse_strength")), 1.0, 0.05, "S4-2: Stage1Arena loop_triggered 触发 pulse_strength == 1.0")
		_assert(act_uv_a.distance_to(exp_uv_a) <= 0.02, "S4-2: Stage1Arena pulse_uv 世界坐标映射正确")
		_step_subtree(arena, 0.30, 0.05)
		_assert(float(amat.get_shader_parameter("pulse_strength")) < 0.5, "S4-2: Stage1Arena pulse_strength 随时间平滑衰减")

	await _cleanup_current_scene()


# ------------------------------------------------------------------------------
# S4-3: shaders/hit_flash.gdshader & BodyVisual 分层与峰值归一化/对象池重置
# ------------------------------------------------------------------------------
func _test_3_hit_flash_body_visual() -> void:
	print("[S4-3] 验证 hit_flash.gdshader、BodyVisual 分层与闪白峰值/衰减/对象池清零...")
	_assert(ResourceLoader.exists("res://shaders/hit_flash.gdshader"), "S4-3: shaders/hit_flash.gdshader 文件存在")
	var hf_shader := load("res://shaders/hit_flash.gdshader") as Shader
	_assert(hf_shader != null, "S4-3: hit_flash.gdshader 可正常编译加载为 Shader")

	var host := await _create_host()
	var player := _spawn_player(host, Vector2(-400, 0))
	var dummy := _spawn_dummy_enemy(host, Vector2(0, 0), true)
	var chaser := _spawn_dummy_enemy(host, Vector2(0, 140), false)
	var swarmer := _spawn_enemy_scene(host, "swarmer", Vector2(180, -120))
	var charger := _spawn_enemy_scene(host, "charger", Vector2(180, 0))
	var cutter := _spawn_enemy_scene(host, "cutter", Vector2(180, 120))
	var tank := _spawn_enemy_scene(host, "tank", Vector2(320, -60))
	var boss := _spawn_enemy_scene(host, "boss_resonant_core", Vector2(360, 120))
	await _step_frames(2)

	var entities: Array = [
		["Player", player],
		["TestEnemy(Dummy)", dummy],
		["TestEnemy(Chaser)", chaser],
		["SwarmerEnemy", swarmer],
		["ChargerEnemy", charger],
		["CutterEnemy", cutter],
		["TankEnemy", tank],
		["BossResonantCore", boss],
	]
	for pair in entities:
		var label_name := str(pair[0])
		var ent := pair[1] as Node2D
		var bv := ent.get_node_or_null("BodyVisual") as Node2D if ent != null else null
		var smat := bv.material as ShaderMaterial if bv != null else null
		_assert(
			bv != null and smat != null and smat.shader == hf_shader,
			"S4-3: %s 挂载 BodyVisual 并绑定 hit_flash.gdshader ShaderMaterial" % label_name
		)
		if smat != null:
			_assert_approx(float(smat.get_shader_parameter("flash_amount")), 0.0, 0.005, "S4-3: %s 初始 flash_amount == 0.0" % label_name)

	# 验证 Player 受伤闪白峰值 (~1.0) 与衰减 (0.0)
	var p_bv := player.get_node_or_null("BodyVisual") as Node2D
	var p_mat := p_bv.material as ShaderMaterial if p_bv != null else null
	if p_mat != null:
		player.call("take_damage", 15.0, Vector2(-350, 0))
		var imm_p := float(p_mat.get_shader_parameter("flash_amount"))
		_step_subtree(player, 0.005, 0.005)
		var peak_p := maxf(imm_p, float(p_mat.get_shader_parameter("flash_amount")))
		_assert(peak_p >= 0.90, "S4-3: Player 受击后 flash_amount 峰值接近 1.0 (actual=%.3f)" % peak_p)
		_step_subtree(player, 0.25, 0.05)
		_assert_approx(float(p_mat.get_shader_parameter("flash_amount")), 0.0, 0.005, "S4-3: Player 受击闪白在 0.25s 后衰减至 0.0")

	# 验证 BaseEnemy (Swarmer) 0.08s rope tick 峰值归一化 (~1.0) 与 0.14s 落雷衰减
	var sw_bv := swarmer.get_node_or_null("BodyVisual") as Node2D
	var sw_mat := sw_bv.material as ShaderMaterial if sw_bv != null else null
	if sw_mat != null:
		swarmer.call("apply_rope_tick", 5.0, 1)
		var imm_sw := float(sw_mat.get_shader_parameter("flash_amount"))
		_step_subtree(swarmer, 0.005, 0.005)
		var peak_sw := maxf(imm_sw, float(sw_mat.get_shader_parameter("flash_amount")))
		_assert(peak_sw >= 0.85, "S4-3: BaseEnemy 0.08s 短脉冲 rope_tick 峰值归一化达到 ~1.0 (actual=%.3f)" % peak_sw)
		_step_subtree(swarmer, 0.15, 0.05)
		_assert_approx(float(sw_mat.get_shader_parameter("flash_amount")), 0.0, 0.005, "S4-3: BaseEnemy rope_tick 闪白干净衰减至 0.0")

		swarmer.call("apply_lightning_strike", 5.0, "OK")
		var imm_l := float(sw_mat.get_shader_parameter("flash_amount"))
		_step_subtree(swarmer, 0.005, 0.005)
		var peak_l := maxf(imm_l, float(sw_mat.get_shader_parameter("flash_amount")))
		_assert(peak_l >= 0.90, "S4-3: BaseEnemy 落雷闪白峰值达到 ~1.0 (actual=%.3f)" % peak_l)
		_step_subtree(swarmer, 0.22, 0.05)
		_assert_approx(float(sw_mat.get_shader_parameter("flash_amount")), 0.0, 0.005, "S4-3: BaseEnemy 落雷闪白干净衰减至 0.0")

	# 验证 TestEnemy (Dummy) 0.08s rope tick 峰值归一化与衰减
	var du_bv := dummy.get_node_or_null("BodyVisual") as Node2D
	var du_mat := du_bv.material as ShaderMaterial if du_bv != null else null
	if du_mat != null:
		dummy.call("apply_rope_tick", 10.0, 1)
		var imm_du := float(du_mat.get_shader_parameter("flash_amount"))
		_step_subtree(dummy, 0.005, 0.005)
		var peak_du := maxf(imm_du, float(du_mat.get_shader_parameter("flash_amount")))
		_assert(peak_du >= 0.85, "S4-3: TestEnemy 0.08s rope_tick 峰值归一化达到 ~1.0 (actual=%.3f)" % peak_du)
		_step_subtree(dummy, 0.15, 0.05)
		_assert_approx(float(du_mat.get_shader_parameter("flash_amount")), 0.0, 0.005, "S4-3: TestEnemy 闪白干净衰减至 0.0")

	# 验证 ObjectPool release / acquire 强制清零 flash_amount
	var gm := _get_autoload("GameManager")
	var pool_script := load("res://components/ObjectPool.gd") as Script
	var pool := pool_script.new() as Node
	host.add_child(pool)
	var pool_container := Node2D.new()
	host.add_child(pool_container)
	pool.call("register_pool", "swarmer", str(gm.get("ENEMY_SCENE_PATHS")["swarmer"]), 1, pool_container)
	var p_sw := pool.call("acquire", "swarmer") as Node2D
	p_sw.call("setup", gm.call("load_enemy_data", "swarmer"))
	await _step_frames(1)
	var pool_bv := p_sw.get_node_or_null("BodyVisual") as Node2D
	var p_smat := pool_bv.material as ShaderMaterial if pool_bv != null else null
	if p_smat != null:
		p_sw.call("apply_rope_tick", 1.0, 1)
		_step_subtree(p_sw, 0.005, 0.005)
		_assert(float(p_smat.get_shader_parameter("flash_amount")) >= 0.85, "S4-3: 池化敌人受击后 flash_amount 激活")
		pool.call("release", "swarmer", p_sw)
		_assert_approx(float(p_smat.get_shader_parameter("flash_amount")), 0.0, 0.001, "S4-3: on_pool_release 立即将 flash_amount 清零")
		var p_sw2 := pool.call("acquire", "swarmer") as Node2D
		p_sw2.call("setup", gm.call("load_enemy_data", "swarmer"))
		_assert_approx(float(p_smat.get_shader_parameter("flash_amount")), 0.0, 0.001, "S4-3: 再次 acquire/setup 时无残留闪白")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# S4-4: 打击感与敌方视觉信号 (Cutter 预警、Tank/Boss 破盾、Boss P2、水桩/月雷顿帧)
# ------------------------------------------------------------------------------
func _test_4_combat_juice_and_telegraphs() -> void:
	print("[S4-4] 验证 Cutter 切线预警、Tank/Boss 破盾信号、Boss P2 与水桩/月雷顿帧...")
	var eb := _get_autoload("EventBus")
	var gm := _get_autoload("GameManager")
	var am := _get_autoload("AudioManager")

	# 1. CutterEnemy target_rope_pos 实时刷新与 exit()/setup() 清零
	var cu_host := await _create_host()
	var cu_player := _spawn_player(cu_host, Vector2.ZERO)
	await _step_frames(2)
	var _rope := cu_player.get_node("ArcRopeSystem")
	_send_action("rope_hold", true)
	await _step_frames(2)
	for x_pos in [45.0, 90.0, 135.0, 180.0, 225.0]:
		cu_player.global_position = Vector2(x_pos, 0.0)
		await _step_frames(1)

	var cutter := _spawn_enemy_scene(cu_host, "cutter", Vector2(110.0, 220.0))
	await _step_frames(1)
	var cu_fsm := cutter.get_node("StateMachine")
	_step_subtree(cu_host, 0.10, 0.05)
	var pos_t1 := cutter.get("target_rope_pos") as Vector2
	_assert(
		str(cu_fsm.call("get_current_state_name")) == "InterceptRope"
		and bool(cutter.get("is_intercepting")) == true
		and pos_t1 != Vector2.ZERO,
		"S4-4: CutterEnemy 进入 InterceptRope 后实时锁定 target_rope_pos"
	)

	# 延长雷绳使中段节点位置变化，验证 target_rope_pos 实时跟随刷新
	for x_pos in [270.0, 315.0, 360.0]:
		cu_player.global_position = Vector2(x_pos, 0.0)
		await _step_frames(1)
	_step_subtree(cu_host, 0.05, 0.05)
	var pos_t2 := cutter.get("target_rope_pos") as Vector2
	_assert(pos_t2 != Vector2.ZERO and pos_t2.distance_to(pos_t1) > 15.0, "S4-4: CutterEnemy target_rope_pos 每物理帧实时更新")

	cu_fsm.call("transition_to", "Recover")
	_assert(
		bool(cutter.get("is_intercepting")) == false
		and (cutter.get("target_rope_pos") as Vector2) == Vector2.ZERO,
		"S4-4: InterceptRopeState.exit() 显式清零 is_intercepting 与 target_rope_pos"
	)

	cutter.set("target_rope_pos", Vector2(123.0, 456.0))
	cutter.set("is_intercepting", true)
	cutter.call("setup", gm.call("load_enemy_data", "cutter"))
	_assert(
		bool(cutter.get("is_intercepting")) == false
		and (cutter.get("target_rope_pos") as Vector2) == Vector2.ZERO,
		"S4-4: CutterEnemy.setup() 显式清零 is_intercepting 与 target_rope_pos"
	)
	_send_action("rope_hold", false)
	await _cleanup_host(cu_host)

	# 2. TankEnemy & BossResonantCore 破盾 shield_broken 信号 + hitstop/shake + Boss P2 安全转换
	var sh_host := await _create_host()
	var _sh_player := _spawn_player(sh_host, Vector2(-500, 0))
	var tank := _spawn_enemy_scene(sh_host, "tank", Vector2.ZERO)
	await _step_frames(1)

	var fx_log := {"sb_count": 0, "sb_enemy": null, "hs_count": 0, "hs_last": [], "shake_count": 0, "shake_max": 0.0, "rx_count": 0}
	var on_sb := func(_pos: Vector2, enemy_node: Node, _tag: String) -> void:
		fx_log["sb_count"] = int(fx_log["sb_count"]) + 1
		fx_log["sb_enemy"] = enemy_node
	var on_hs := func(ts: float, dur: float) -> void:
		fx_log["hs_count"] = int(fx_log["hs_count"]) + 1
		fx_log["hs_last"] = [ts, dur]
	var on_shake := func(intensity: float, _dur: float) -> void:
		fx_log["shake_count"] = int(fx_log["shake_count"]) + 1
		fx_log["shake_max"] = maxf(float(fx_log["shake_max"]), intensity)
	var on_rx := func(_p: Vector2, _id: String, _d: String, _c: Color, _t: Node) -> void:
		fx_log["rx_count"] = int(fx_log["rx_count"]) + 1

	eb.connect("shield_broken", on_sb)
	eb.connect("hitstop_requested", on_hs)
	eb.connect("camera_shake_requested", on_shake)
	eb.connect("reaction_triggered", on_rx)

	tank.call("apply_lightning_strike", 80.0, "PERFECT")
	_step_subtree(tank, 0.05, 0.05)
	_assert(
		int(fx_log["sb_count"]) == 1
		and fx_log["sb_enemy"] == tank
		and int(fx_log["hs_count"]) >= 1
		and float(fx_log["shake_max"]) >= 8.0,
		"S4-4: TankEnemy 首次破盾发射 1 次 shield_broken 并触发顿帧与震屏"
	)
	_step_subtree(tank, 0.25, 0.05)
	_assert(int(fx_log["sb_count"]) == 1, "S4-4: TankEnemy 在 ShieldBroken 窗口内不重复发射 shield_broken")

	# Boss 破盾测试
	fx_log["sb_count"] = 0
	fx_log["sb_enemy"] = null
	fx_log["hs_count"] = 0
	fx_log["shake_max"] = 0.0
	var boss := _spawn_enemy_scene(sh_host, "boss_resonant_core", Vector2(260, 0))
	await _step_frames(1)
	var b_fsm := boss.get_node("StateMachine")
	boss.call("activate_elemental_shield")
	b_fsm.call("transition_to", "ElementalShield")
	_assert(int(boss.get("shield_element")) != ELEM.NONE, "S4-4: Boss 激活元素护盾")

	boss.call("apply_lightning_strike", 80.0, "PERFECT")
	_step_subtree(boss, 0.05, 0.05)
	_assert(
		int(fx_log["sb_count"]) == 1
		and fx_log["sb_enemy"] == boss
		and str(b_fsm.call("get_current_state_name")) == "Staggered"
		and int(fx_log["hs_count"]) >= 1
		and float(fx_log["shake_max"]) >= 8.0,
		"S4-4: Boss 破盾发射 shield_broken、触发顿帧震屏并进入 Staggered"
	)

	# Boss Phase 2 转换：重置 Boss -> 开启元素护盾 -> 直接打入 <=50% HP -> 不发 reaction_triggered、不自碎护盾、触发 P2 顿帧震屏与音效
	boss.call("setup", gm.call("load_enemy_data", "boss_resonant_core"))
	boss.call("activate_elemental_shield")
	b_fsm.call("transition_to", "ElementalShield")
	var shield_before_p2 := int(boss.get("shield_element"))

	fx_log["sb_count"] = 0
	fx_log["hs_count"] = 0
	fx_log["shake_max"] = 0.0
	fx_log["rx_count"] = 0
	var run_rx_before := int(gm.get("run_reactions"))
	var boss_sfx_before := int(am.call("get_play_count", "boss_spawn")) if am != null else 0

	var b_hc := boss.get_node("HealthComponent")
	var p2_raw_dmg: float = float(b_hc.get("max_health")) * 1.90 # max_hp * 1.90 * 0.35 * 0.85 ≈ 56.5% max_hp -> 稳定进入 <=50% HP
	b_hc.call("apply_electro_damage", p2_raw_dmg, 0, false, false)
	_step_subtree(boss, 0.05, 0.05)
	var boss_sfx_after := int(am.call("get_play_count", "boss_spawn")) if am != null else 0

	_assert(bool(boss.call("is_phase_2")) == true, "S4-4: Boss 生命值降至 <=50% 进入 Phase 2")
	_assert(
		int(fx_log["hs_count"]) >= 1 and float(fx_log["shake_max"]) >= 10.0,
		"S4-4: Boss Phase 2 触发顿帧与强震屏"
	)
	_assert(
		int(fx_log["rx_count"]) == 0 and int(gm.get("run_reactions")) == run_rx_before,
		"S4-4: Boss Phase 2 转换绝不发射 EventBus.reaction_triggered 且不虚增 run_reactions"
	)
	_assert(
		int(fx_log["sb_count"]) == 0 and int(boss.get("shield_element")) == shield_before_p2,
		"S4-4: Boss Phase 2 转换不误碎自身当前激活的元素护盾"
	)
	_assert(boss_sfx_after == boss_sfx_before + 1, "S4-4: Boss Phase 2 触发 boss_spawn 警报音效")

	# 再次受击不重复触发 P2 宣告
	fx_log["hs_count"] = 0
	b_hc.call("apply_electro_damage", 100.0, 0, false, false)
	_step_subtree(boss, 0.05, 0.05)
	var boss_sfx_after2 := int(am.call("get_play_count", "boss_spawn")) if am != null else 0
	_assert(int(fx_log["hs_count"]) == 0 and boss_sfx_after2 == boss_sfx_after, "S4-4: Boss Phase 2 整场仅宣告一次")

	# 3. ElementalPylon 水桩终极顿帧 + LunarStormCloud 暴击月雷顿帧
	var p_hydro := _spawn_pylon(sh_host, ELEM.HYDRO, Vector2(-180, -180), true)
	var lunar_dummy := _spawn_dummy_enemy(sh_host, Vector2(-100, -180), true)
	await _step_frames(1)

	fx_log["hs_count"] = 0
	fx_log["hs_last"] = []
	p_hydro.call("add_charge", 4)
	_assert(int(fx_log["hs_count"]) >= 1, "S4-4: ElementalPylon 水桩终极触发 hitstop_requested")
	if (fx_log["hs_last"] as Array).size() == 2:
		_assert_approx(float(fx_log["hs_last"][0]), 0.08, 0.02, "S4-4: 水桩终极顿帧 time_scale == 0.08")
		_assert_approx(float(fx_log["hs_last"][1]), 0.055, 0.015, "S4-4: 水桩终极顿帧 duration == 0.055")

	# 验证 LunarStormCloud 暴击月雷顿帧与强化震屏
	var crit_state := {"seen": false, "hs_during_crit": false, "shake_during_crit": 0.0}
	var on_lunar := func(_p: Vector2, _dmg: float, is_crit: bool) -> void:
		if is_crit:
			crit_state["seen"] = true
	eb.connect("lunar_bolt_struck", on_lunar)

	var cloud_packed := load("res://scenes/world/LunarStormCloud.tscn") as PackedScene
	var cloud := cloud_packed.instantiate() as Node2D
	sh_host.add_child(cloud)
	cloud.call("setup", lunar_dummy, lunar_dummy.global_position, 24.0, 0.5)
	for _step_i in range(40):
		fx_log["hs_count"] = 0
		fx_log["hs_last"] = []
		fx_log["shake_max"] = 0.0
		var before_crit := bool(crit_state["seen"])
		_step_subtree(cloud, 0.50, 0.05)
		if not before_crit and bool(crit_state["seen"]):
			crit_state["hs_during_crit"] = int(fx_log["hs_count"]) >= 1
			crit_state["shake_during_crit"] = float(fx_log["shake_max"])
			break
	eb.disconnect("lunar_bolt_struck", on_lunar)
	_assert(bool(crit_state["seen"]), "S4-4: LunarStormCloud 触发暴击月雷")
	_assert(bool(crit_state["hs_during_crit"]) and float(crit_state["shake_during_crit"]) >= 6.0, "S4-4: 月雷暴击触发轻顿帧与 >=6.0 强化震屏")

	eb.disconnect("shield_broken", on_sb)
	eb.disconnect("hitstop_requested", on_hs)
	eb.disconnect("camera_shake_requested", on_shake)
	eb.disconnect("reaction_triggered", on_rx)
	await _cleanup_host(sh_host)


# ------------------------------------------------------------------------------
# S4-5: Room 1 动态引导、HUD/Title/Result UI 强化与 S4 合规交付物文件检查
# ------------------------------------------------------------------------------
func _test_5_onboarding_ui_and_deliverables() -> void:
	print("[S4-5] 验证 Room 1 动态引导、HUD/Title/Result/Draft UI 与 S4 交付物...")
	var gm := _get_autoload("GameManager")
	var eb := _get_autoload("EventBus")
	var am := _get_autoload("AudioManager")
	var plm := _get_autoload("PylonLinkManager")

	# 1. Room 1 动态引导切换 + HUD 静音/连杀/激活通道 + PauseOverlay 音效
	_reset_global_state(true)
	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(4)
	var room1 := current_scene

	var direct_labels_before: Array[Label] = []
	for ch in room1.get_children():
		if ch is Label:
			direct_labels_before.append(ch as Label)
	_assert(
		_labels_contain(direct_labels_before, "画圈") and not _labels_contain(direct_labels_before, "干得好"),
		"S4-5: Room 1 初始地面引导展示画圈提示"
	)

	eb.emit_signal("loop_triggered", PackedVector2Array([Vector2(-80, -80), Vector2(80, -80), Vector2(80, 80), Vector2(-80, 80)]), 0.9, 0.9, 1.0, "PERFECT", 2.0, 3.0)
	await _step_frames(1)
	var direct_labels_after: Array[Label] = []
	for ch in room1.get_children():
		if ch is Label:
			direct_labels_after.append(ch as Label)
	_assert(
		_labels_contain(direct_labels_after, "干得好") and _labels_contain(direct_labels_after, "元素共鸣通道"),
		"S4-5: Room 1 首次触发 loop_triggered 后动态切换为双桩共鸣通道引导"
	)
	_assert(int(gm.get("run_loops")) == 1, "S4-5: loop_triggered 递增 GameManager.run_loops")

	var hud := room1.get_node("HUD") as CanvasLayer
	_step_subtree(hud, 0.05, 0.05)
	var hud_labels := _collect_labels(hud)
	var hud_text := _labels_joined_text(hud_labels)
	_assert(hud_text.contains("[M]") and hud_text.contains("音效: 开"), "S4-5: HUD 显示 [M] 音效: 开 与底部 [M] 静音提示")

	await _tap_key(KEY_M)
	_step_subtree(hud, 0.05, 0.05)
	var hud_text_muted := _labels_joined_text(_collect_labels(hud))
	_assert(hud_text_muted.contains("静音"), "S4-5: 按 M 静音后 HUD 实时刷新为静音状态")
	await _tap_key(KEY_M)
	_step_subtree(hud, 0.05, 0.05)

	# 连杀 >= 2 显示连杀 ×N
	eb.emit_signal("enemy_killed", Vector2.ZERO)
	eb.emit_signal("enemy_killed", Vector2.ZERO)
	_step_subtree(hud, 0.05, 0.05)
	var hud_text_streak := _labels_joined_text(_collect_labels(hud))
	_assert(hud_text_streak.contains("连杀") and hud_text_streak.contains("×2"), "S4-5: HUD 在连杀 >=2 时显示 连杀 ×2")

	# 存在激活共鸣通道时显示 激活通道: N
	var hp_a := _spawn_pylon(room1, ELEM.PYRO, Vector2(-120, 0), true)
	var hp_b := _spawn_pylon(room1, ELEM.HYDRO, Vector2(120, 0), true)
	await _step_frames(1)
	plm.call("link_pylons", hp_a, hp_b)
	_step_subtree(hud, 0.05, 0.05)
	var hud_text_bridge := _labels_joined_text(_collect_labels(hud))
	_assert(hud_text_bridge.contains("激活通道: 1"), "S4-5: HUD 在存在激活共鸣通道时显示 激活通道: 1")

	# PauseOverlay 键盘导航触发 ui_move / ui_confirm
	var ui_move_before := int(am.call("get_play_count", "ui_move"))
	var ui_conf_before := int(am.call("get_play_count", "ui_confirm"))
	await _tap_key(KEY_ESCAPE)
	await _tap_key(KEY_S)
	_assert(int(am.call("get_play_count", "ui_move")) > ui_move_before, "S4-5: PauseOverlay 按 S 切换选项播放 ui_move")
	await _tap_key(KEY_W)
	await _tap_key(KEY_ENTER)
	_assert(int(am.call("get_play_count", "ui_confirm")) > ui_conf_before and not paused, "S4-5: PauseOverlay 确认选项播放 ui_confirm 并恢复游戏")

	# UpgradeDraftUI 切换与确认播放 ui_move / ui_confirm
	var draft_ui := room1.get_node("UpgradeDraftUI") as CanvasLayer
	draft_ui.call("open_draft", "rope")
	await _step_frames(1)
	var d_move_before := int(am.call("get_play_count", "ui_move"))
	var d_conf_before := int(am.call("get_play_count", "ui_confirm"))
	await _tap_key(KEY_D)
	_assert(int(am.call("get_play_count", "ui_move")) > d_move_before, "S4-5: UpgradeDraftUI 按 D 切换卡片播放 ui_move")
	await _tap_key(KEY_SPACE)
	await _wait_for_scene_change(4)
	_assert(int(am.call("get_play_count", "ui_confirm")) > d_conf_before, "S4-5: UpgradeDraftUI 按 Space 确认选卡播放 ui_confirm")

	# 2. ResultScreen 显示 GameManager.run_loops 与导航音效
	eb.emit_signal("loop_triggered", PackedVector2Array([Vector2(-60, -60), Vector2(60, -60), Vector2(60, 60), Vector2(-60, 60)]), 0.8, 0.8, 1.0, "GREAT", 1.4, 2.0)
	_assert(int(gm.get("run_loops")) == 2, "S4-5: 跨房累计 run_loops == 2")
	gm.call("finish_run", true)
	await _wait_for_scene_change(4)
	var res_screen := current_scene
	var res_text := _labels_joined_text(_collect_labels(res_screen))
	_assert(res_text.contains("闭合回路: 2 次"), "S4-5: ResultScreen 展示 闭合回路: 2 次")

	var r_move_before := int(am.call("get_play_count", "ui_move"))
	var r_conf_before := int(am.call("get_play_count", "ui_confirm"))
	await _tap_key(KEY_S)
	_assert(int(am.call("get_play_count", "ui_move")) > r_move_before, "S4-5: ResultScreen 切换选项播放 ui_move")
	await _tap_key(KEY_W)
	await _tap_key(KEY_ENTER)
	await _wait_for_scene_change(4)
	_assert(int(am.call("get_play_count", "ui_confirm")) > r_conf_before, "S4-5: ResultScreen 确认选项播放 ui_confirm")

	# 3. TitleScreen v1.0 标签、[M] 键位图例、会话战绩徽章与导航音效
	_reset_global_state(true)
	gm.set("best_room_reached", 4)
	gm.set("endless_unlocked", true)
	gm.set("best_endless_room", 9)
	gm.call("return_to_title")
	await _wait_for_scene_change(4)
	var title := current_scene
	var title_text := _labels_joined_text(_collect_labels(title))
	_assert(title_text.contains("V1.0 FINAL") and not title_text.contains("STAGE 3"), "S4-5: TitleScreen 更新版本标签为 V1.0 FINAL")
	_assert(title_text.contains("[M]") or title_text.contains("静音"), "S4-5: TitleScreen 右侧键位说明包含 [M] 全局静音开关")
	_assert(
		(title_text.contains("Room 4") or title_text.contains("4"))
		and title_text.contains("9")
		and title_text.contains("已通关解锁"),
		"S4-5: TitleScreen 展示会话内最高抵达房间、无尽层数与解锁徽章"
	)

	var t_move_before := int(am.call("get_play_count", "ui_move"))
	var t_conf_before := int(am.call("get_play_count", "ui_confirm"))
	await _tap_key(KEY_S)
	_assert(int(am.call("get_play_count", "ui_move")) > t_move_before, "S4-5: TitleScreen 切换选项播放 ui_move")
	await _tap_key(KEY_W)
	await _tap_key(KEY_ENTER)
	await _wait_for_scene_change(4)
	_assert(int(am.call("get_play_count", "ui_confirm")) > t_conf_before, "S4-5: TitleScreen 确认选项播放 ui_confirm")

	# 4. S4 合规交付物文件检查 (export_presets.cfg / README.txt / README.md / tools/package_release.ps1)
	_assert(FileAccess.file_exists("res://export_presets.cfg"), "S4-5: export_presets.cfg 存在")
	if FileAccess.file_exists("res://export_presets.cfg"):
		var preset_txt := FileAccess.get_file_as_string("res://export_presets.cfg")
		_assert(preset_txt.contains("v1.0") and preset_txt.contains("Stage 4"), "S4-5: export_presets.cfg 描述已升级为 v1.0 (Stage 4)")

	_assert(FileAccess.file_exists("res://README.txt"), "S4-5: README.txt 存在")
	if FileAccess.file_exists("res://README.txt"):
		var readme_txt := FileAccess.get_file_as_string("res://README.txt")
		_assert(
			readme_txt.contains("[M]")
			and (readme_txt.contains("生成式 AI") or readme_txt.contains("AI"))
			and (readme_txt.contains("对照") or readme_txt.contains("迭代"))
			and readme_txt.contains("游戏部考核"),
			"S4-5: README.txt 包含 [M] 按键、AI 合规声明、迭代对照记录与考核提交规范"
		)

	_assert(FileAccess.file_exists("res://README.md"), "S4-5: README.md 存在")
	if FileAccess.file_exists("res://README.md"):
		var readme_md := FileAccess.get_file_as_string("res://README.md")
		_assert(readme_md.contains("run_stage4_tests.gd") and readme_md.contains("Stage 4"), "S4-5: README.md 包含 Stage 4 演进与测试说明")

	_assert(FileAccess.file_exists("res://tools/package_release.ps1"), "S4-5: tools/package_release.ps1 存在")
	if FileAccess.file_exists("res://tools/package_release.ps1"):
		var ps1_txt := FileAccess.get_file_as_string("res://tools/package_release.ps1")
		_assert(
			ps1_txt.contains("run_stage4_tests.gd")
			and ps1_txt.contains("challenger_s4_probes.gd")
			and ps1_txt.contains("--export-pack"),
			"S4-5: tools/package_release.ps1 包含 S4 全量测试与 --export-pack 校验逻辑"
		)

	await _cleanup_current_scene()
