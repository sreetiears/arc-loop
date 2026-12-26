extends Node
## 全局游戏管理器：负责运行时 InputMap 注册、全局状态机、Run/无尽/肉鸽升级管理、安全顿帧/慢放调度与调试热键。

const TITLE_SCENE_PATH: String = "res://scenes/main/TitleScreen.tscn"
const DUNGEON_SCENE_PATH: String = "res://scenes/main/DungeonRoom.tscn"
const RESULT_SCENE_PATH: String = "res://scenes/main/ResultScreen.tscn"
const SANDBOX_SCENE_PATH: String = "res://scenes/main/Stage1Arena.tscn"
const TUTORIAL_SCENE_PATH: String = "res://scenes/main/TutorialLevel.tscn"
const SETTINGS_PATH: String = "user://settings.cfg"
const KeybindConfigScript := preload("res://autoload/KeybindConfig.gd")
const CURTAIN_COLOR_NORMAL: Color = Color(0.035, 0.030, 0.040, 1.0)
const CURTAIN_COLOR_VICTORY: Color = Color(0.84, 0.67, 0.38, 0.85)
const CURTAIN_COLOR_DEFEAT: Color = Color(0.64, 0.14, 0.16, 0.85)
const CURTAIN_FADE_DURATION: float = 0.24

const ROOM_CONFIG_PATHS: Dictionary = {
	1: "res://resources/data/rooms/room_1.tres",
	2: "res://resources/data/rooms/room_2.tres",
	3: "res://resources/data/rooms/room_3.tres",
	4: "res://resources/data/rooms/room_4.tres",
	5: "res://resources/data/rooms/room_5.tres",
}

const UPGRADE_DATA_PATHS: Array[String] = [
	"res://resources/data/upgrades/rope_superconduct_extend.tres",
	"res://resources/data/upgrades/rope_high_voltage.tres",
	"res://resources/data/upgrades/rope_ember_grid.tres",
	"res://resources/data/upgrades/rope_rapid_recharge.tres",
	"res://resources/data/upgrades/wind_twin_vortex.tres",
	"res://resources/data/upgrades/wind_thunder_conduit.tres",
	"res://resources/data/upgrades/wind_viridescent_shred.tres",
	"res://resources/data/upgrades/elem_chain_pyro.tres",
	"res://resources/data/upgrades/elem_lunar_resonance.tres",
	"res://resources/data/upgrades/elem_lush_frenzy.tres",
]

const ENEMY_DATA_PATHS: Dictionary = {
	"swarmer": "res://resources/data/enemies/swarmer.tres",
	"charger": "res://resources/data/enemies/charger.tres",
	"cutter": "res://resources/data/enemies/cutter.tres",
	"tank": "res://resources/data/enemies/tank.tres",
	"boss_resonant_core": "res://resources/data/enemies/boss_resonant_core.tres",
}

const ENEMY_SCENE_PATHS: Dictionary = {
	"swarmer": "res://scenes/enemies/SwarmerEnemy.tscn",
	"charger": "res://scenes/enemies/ChargerEnemy.tscn",
	"cutter": "res://scenes/enemies/CutterEnemy.tscn",
	"tank": "res://scenes/enemies/TankEnemy.tscn",
	"boss_resonant_core": "res://scenes/enemies/BossResonantCore.tscn",
}

enum GameState {
	TITLE = 0,
	PLAYING = 1,
	DRAFTING = 2,
	PAUSED = 3,
	RESULT = 4,
}

enum ImpactTier {
	LIGHT = 0,
	MEDIUM = 1,
	HEAVY = 2,
	CLIMAX = 3,
}

enum CinematicPriority {
	NONE = 0,
	BURST = 1,
	BOSS_MILESTONE = 2,
	FINISHER = 3,
}

const IMPACT_TIER_CONFIG: Dictionary = {
	ImpactTier.LIGHT: {"scale": 0.18, "freeze_dur": 0.030, "recover_dur": 0.035, "cooldown": 0.14},
	ImpactTier.MEDIUM: {"scale": 0.09, "freeze_dur": 0.050, "recover_dur": 0.048, "cooldown": 0.14},
	ImpactTier.HEAVY: {"scale": 0.045, "freeze_dur": 0.072, "recover_dur": 0.065, "cooldown": 0.10},
	ImpactTier.CLIMAX: {"scale": 0.03, "freeze_dur": 0.092, "recover_dur": 0.085, "cooldown": 0.0},
}

const CINEMATIC_BURST_COOLDOWN: float = 4.5
const CINEMATIC_BOSS_COOLDOWN: float = 1.8

var current_state: GameState = GameState.PLAYING
var god_mode: bool = false
var is_paused: bool = false

var current_room_index: int = 1
var start_room_index: int = 1
var is_endless_mode: bool = false
var is_tutorial_mode: bool = false
var endless_unlocked: bool = false
var run_victory: bool = false
var run_elapsed_sec: float = 0.0
var run_kills: int = 0
var run_reactions: int = 0
var run_loops: int = 0
var best_room_reached: int = 1
var best_endless_room: int = 0
var active_upgrades: Dictionary = {}
var acquired_upgrade_list: Array[UpgradeData] = []
var run_player_hp: float = -1.0
var suppress_next_room_heal: bool = false
var rope_hold_mode: bool = true
var screen_shake_scale: float = 1.0
var cinematic_zoom_enabled: bool = true
var hud_compact_mode: bool = false
var audio_muted_pref: bool = false
var master_volume_pref: float = 1.0

var _hitstop_token: int = 0
var _slowmo_active: bool = false
var _slowmo_scale: float = 1.0
var _hitstop_active: bool = false
var _hitstop_tier: int = -1
var _hitstop_elapsed: float = 0.0
var _hitstop_freeze_dur: float = 0.0
var _hitstop_recover_dur: float = 0.0
var _hitstop_target_scale: float = 1.0
var _hitstop_current_scale: float = 1.0
var _hitstop_cooldown_timer: float = 0.0
var _hitstop_impact_frame_id: int = -1

var _cinematic_active: bool = false
var _cinematic_priority: int = CinematicPriority.NONE
var _cinematic_elapsed: float = 0.0
var _cinematic_duration: float = 0.0
var _cinematic_target_scale: float = 1.0
var _cinematic_current_scale: float = 1.0
var _cinematic_cooldown_timer: float = 0.0
var _boss_cinematic_cd_timer: float = 0.0
var _cinematic_label: String = ""
var _tracked_scene_id: int = 0

var _transition_layer: CanvasLayer = null
var _transition_curtain: ColorRect = null
var _transition_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_input_actions()
	_load_user_settings()
	_ensure_transition_curtain()
	EventBus.hitstop_requested.connect(_on_hitstop_requested)
	EventBus.impact_hitstop_requested.connect(_on_impact_hitstop_requested)
	EventBus.cinematic_closeup_requested.connect(_on_cinematic_closeup_requested)
	EventBus.room_loaded.connect(_on_room_loaded_reset_time)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.reaction_triggered.connect(_on_reaction_triggered)
	EventBus.loop_triggered.connect(_on_loop_triggered)
	EventBus.audio_mute_changed.connect(_on_audio_mute_synced)


func _process(delta: float) -> void:
	var tree := get_tree()
	var cur_scene := tree.current_scene if tree != null else null
	var cur_scene_id := cur_scene.get_instance_id() if (cur_scene != null and is_instance_valid(cur_scene)) else 0
	if cur_scene_id != _tracked_scene_id:
		_tracked_scene_id = cur_scene_id
		if _hitstop_active or _cinematic_active or _hitstop_freeze_dur > 0.0:
			_clear_impact_and_cinematic(true)

	# 兼容外部测试直接写 _hitstop_active = false
	if not _hitstop_active and (_hitstop_freeze_dur > 0.0 or _hitstop_recover_dur > 0.0 or _hitstop_current_scale < 0.999):
		_reset_hitstop_curve()
		_apply_effective_time_scale()

	if is_paused or current_state != GameState.PLAYING:
		if _hitstop_active or _cinematic_active or _hitstop_freeze_dur > 0.0:
			_clear_impact_and_cinematic(true)
		elif absf(Engine.time_scale - 1.0) > 0.001:
			Engine.time_scale = 1.0
		return

	run_elapsed_sec += delta

	var unscaled_dt := clampf(delta / maxf(Engine.time_scale, 0.02), 0.0, 0.1)
	if unscaled_dt <= 0.0:
		return

	if _hitstop_cooldown_timer > 0.0:
		_hitstop_cooldown_timer = maxf(0.0, _hitstop_cooldown_timer - unscaled_dt)
		if _hitstop_cooldown_timer <= 0.0 and not _hitstop_active:
			_hitstop_tier = -1

	if _cinematic_cooldown_timer > 0.0:
		_cinematic_cooldown_timer = maxf(0.0, _cinematic_cooldown_timer - unscaled_dt)
	if _boss_cinematic_cd_timer > 0.0:
		_boss_cinematic_cd_timer = maxf(0.0, _boss_cinematic_cd_timer - unscaled_dt)

	var ts_changed := false
	if _hitstop_active:
		_hitstop_elapsed += unscaled_dt
		var total_hs := _hitstop_freeze_dur + _hitstop_recover_dur
		if _hitstop_elapsed < _hitstop_freeze_dur:
			_hitstop_current_scale = _hitstop_target_scale
			ts_changed = true
		elif _hitstop_elapsed < total_hs and _hitstop_recover_dur > 0.0:
			var t := clampf((_hitstop_elapsed - _hitstop_freeze_dur) / _hitstop_recover_dur, 0.0, 1.0)
			# 弹性缓出回弹（Cubic Ease-Out）
			var eased := 1.0 - pow(1.0 - t, 3.0)
			_hitstop_current_scale = lerpf(_hitstop_target_scale, 1.0, eased)
			ts_changed = true
		else:
			_reset_hitstop_curve()
			ts_changed = true

	if _cinematic_active:
		_cinematic_elapsed += unscaled_dt
		if _cinematic_duration <= 0.0 or _cinematic_elapsed >= _cinematic_duration:
			_reset_cinematic_state()
			ts_changed = true
		else:
			var p := clampf(_cinematic_elapsed / _cinematic_duration, 0.0, 1.0)
			if p < 0.15:
				var tin := p / 0.15
				var eased_in := 1.0 - pow(1.0 - tin, 2.0)
				_cinematic_current_scale = lerpf(1.0, _cinematic_target_scale, eased_in)
			elif p < 0.62:
				_cinematic_current_scale = _cinematic_target_scale
			else:
				var tout := (p - 0.62) / 0.38
				var eased_out := tout * tout * tout
				_cinematic_current_scale = lerpf(_cinematic_target_scale, 1.0, eased_out)
			ts_changed = true

	if ts_changed:
		_apply_effective_time_scale()


func _exit_tree() -> void:
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
		_transition_tween = null
	_clear_impact_and_cinematic(true)
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("mute_audio"):
		var am := _get_audio_manager()
		if am != null and am.has_method("toggle_mute"):
			am.call("toggle_mute")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause_game"):
		if current_state == GameState.PLAYING or current_state == GameState.PAUSED:
			toggle_pause()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_god_mode"):
		toggle_god_mode()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_skip_room"):
		EventBus.debug_skip_requested.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("reset_arena"):
		if current_state == GameState.PLAYING or current_state == GameState.PAUSED:
			get_viewport().set_input_as_handled()
			reset_scene()


func set_game_state(new_state: GameState) -> void:
	if new_state == GameState.DRAFTING:
		is_paused = false
		set_slow_motion(false)
		_clear_impact_and_cinematic(true)
	elif new_state != GameState.PLAYING:
		_clear_impact_and_cinematic(true)
	if current_state == new_state:
		return
	current_state = new_state
	EventBus.game_state_changed.emit(int(current_state))


func start_new_run(start_room: int = 1, endless: bool = false) -> void:
	_reset_runtime_flags()
	reset_run_upgrades()
	is_tutorial_mode = false
	suppress_next_room_heal = false
	start_room_index = maxi(1, start_room)
	current_room_index = start_room_index
	is_endless_mode = endless or current_room_index > 5
	best_room_reached = maxi(best_room_reached, current_room_index)
	if is_endless_mode:
		best_endless_room = maxi(best_endless_room, current_room_index)
	run_victory = false
	run_elapsed_sec = 0.0
	run_kills = 0
	run_reactions = 0
	run_loops = 0
	run_player_hp = -1.0
	_reset_audio_run_state()
	set_game_state(GameState.PLAYING)
	_change_scene(DUNGEON_SCENE_PATH)


func advance_to_next_room() -> void:
	_reset_runtime_flags()
	suppress_next_room_heal = false
	current_room_index += 1
	if not is_endless_mode and current_room_index > 5:
		finish_run(true)
		return
	best_room_reached = maxi(best_room_reached, current_room_index)
	if is_endless_mode:
		best_endless_room = maxi(best_endless_room, current_room_index)
	set_game_state(GameState.PLAYING)
	_change_scene(DUNGEON_SCENE_PATH)


func enter_endless_mode() -> void:
	start_new_run(6, true)


func enter_sandbox() -> void:
	_reset_runtime_flags()
	reset_run_upgrades()
	is_tutorial_mode = false
	run_loops = 0
	run_player_hp = -1.0
	suppress_next_room_heal = false
	_reset_audio_run_state()
	set_game_state(GameState.PLAYING)
	_change_scene(SANDBOX_SCENE_PATH)


func enter_tutorial() -> void:
	_reset_runtime_flags()
	reset_run_upgrades()
	is_tutorial_mode = true
	is_endless_mode = false
	suppress_next_room_heal = false
	run_loops = 0
	run_kills = 0
	run_reactions = 0
	run_elapsed_sec = 0.0
	run_player_hp = -1.0
	_reset_audio_run_state()
	set_game_state(GameState.PLAYING)
	_change_scene(TUTORIAL_SCENE_PATH)


func finish_run(victory: bool) -> void:
	_reset_runtime_flags()
	is_tutorial_mode = false
	suppress_next_room_heal = false
	run_victory = victory
	if victory:
		endless_unlocked = true
	set_game_state(GameState.RESULT)
	_change_scene(RESULT_SCENE_PATH, CURTAIN_COLOR_VICTORY if victory else CURTAIN_COLOR_DEFEAT)


func return_to_title() -> void:
	_reset_runtime_flags()
	reset_run_upgrades()
	is_tutorial_mode = false
	run_loops = 0
	run_player_hp = -1.0
	suppress_next_room_heal = false
	_reset_audio_run_state()
	set_game_state(GameState.TITLE)
	_change_scene(TITLE_SCENE_PATH)


func apply_upgrade(upgrade: UpgradeData) -> void:
	if upgrade == null or upgrade.id.is_empty():
		return
	active_upgrades[upgrade.id] = int(active_upgrades.get(upgrade.id, 0)) + 1
	acquired_upgrade_list.append(upgrade)
	EventBus.upgrade_chosen.emit(upgrade)


func has_upgrade(upgrade_id: String) -> bool:
	return int(active_upgrades.get(upgrade_id, 0)) > 0


func get_upgrade_stacks(upgrade_id: String) -> int:
	return int(active_upgrades.get(upgrade_id, 0))


func reset_run_upgrades() -> void:
	active_upgrades.clear()
	acquired_upgrade_list.clear()


func load_room_config(room_idx: int) -> RoomConfig:
	var path := str(ROOM_CONFIG_PATHS.get(room_idx, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path) as RoomConfig


func load_enemy_data(enemy_id: String) -> EnemyData:
	var path := str(ENEMY_DATA_PATHS.get(enemy_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path) as EnemyData


func load_all_upgrades() -> Array[UpgradeData]:
	var result: Array[UpgradeData] = []
	for path in UPGRADE_DATA_PATHS:
		if ResourceLoader.exists(path):
			var res := ResourceLoader.load(path) as UpgradeData
			if res != null:
				result.append(res)
	return result


func set_slow_motion(active: bool, scale: float = 0.35) -> void:
	_slowmo_active = active
	_slowmo_scale = clampf(scale, 0.05, 1.0) if active else 1.0
	_apply_effective_time_scale()


func toggle_pause() -> void:
	if current_state != GameState.PLAYING and current_state != GameState.PAUSED:
		return
	is_paused = not is_paused
	if is_paused:
		_clear_impact_and_cinematic(false)
	if get_tree() != null:
		get_tree().paused = is_paused
	set_game_state(GameState.PAUSED if is_paused else GameState.PLAYING)
	_apply_effective_time_scale()
	EventBus.pause_toggled.emit(is_paused)


func toggle_god_mode() -> void:
	god_mode = not god_mode
	EventBus.god_mode_changed.emit(god_mode)


func reset_scene() -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null or not is_instance_valid(tree.current_scene):
		return
	_reset_runtime_flags()
	if current_state == GameState.PAUSED:
		set_game_state(GameState.PLAYING)
	EventBus.pause_toggled.emit(false)
	var cur_scene := tree.current_scene
	if cur_scene != null and cur_scene.scene_file_path == DUNGEON_SCENE_PATH:
		suppress_next_room_heal = true
	tree.reload_current_scene()
	_play_transition_curtain(CURTAIN_COLOR_NORMAL)


func _reset_runtime_flags() -> void:
	Engine.time_scale = 1.0
	is_paused = false
	_slowmo_active = false
	_slowmo_scale = 1.0
	_clear_impact_and_cinematic(true)
	_hitstop_token += 1
	if get_tree() != null:
		get_tree().paused = false


func _reset_hitstop_curve() -> void:
	_hitstop_active = false
	_hitstop_elapsed = 0.0
	_hitstop_freeze_dur = 0.0
	_hitstop_recover_dur = 0.0
	_hitstop_target_scale = 1.0
	_hitstop_current_scale = 1.0
	if _hitstop_cooldown_timer <= 0.0:
		_hitstop_tier = -1


func _reset_cinematic_state() -> void:
	_cinematic_active = false
	_cinematic_priority = CinematicPriority.NONE
	_cinematic_elapsed = 0.0
	_cinematic_duration = 0.0
	_cinematic_target_scale = 1.0
	_cinematic_current_scale = 1.0
	_cinematic_label = ""


func _clear_impact_and_cinematic(reset_cooldowns: bool = false) -> void:
	_reset_hitstop_curve()
	_reset_cinematic_state()
	_hitstop_impact_frame_id = -1
	if reset_cooldowns:
		_hitstop_cooldown_timer = 0.0
		_hitstop_tier = -1
		_cinematic_cooldown_timer = 0.0
		_boss_cinematic_cd_timer = 0.0
	_apply_effective_time_scale()


func _apply_effective_time_scale() -> void:
	if is_paused or current_state != GameState.PLAYING:
		Engine.time_scale = 1.0
		return
	var ts := 1.0
	if _slowmo_active:
		ts = minf(ts, _slowmo_scale)
	if _cinematic_active:
		ts = minf(ts, _cinematic_current_scale)
	if _hitstop_active:
		ts = minf(ts, _hitstop_current_scale)
	Engine.time_scale = clampf(ts, 0.02, 1.0)


func is_hitstop_active() -> bool:
	return _hitstop_active


func get_hitstop_tier() -> int:
	return _hitstop_tier


func get_hitstop_strength() -> float:
	if not _hitstop_active:
		return 0.0
	var total := _hitstop_freeze_dur + _hitstop_recover_dur
	if total <= 0.0001:
		return 0.0
	if _hitstop_elapsed < _hitstop_freeze_dur:
		return 1.0
	if _hitstop_recover_dur <= 0.0001:
		return 0.0
	var t := clampf((_hitstop_elapsed - _hitstop_freeze_dur) / _hitstop_recover_dur, 0.0, 1.0)
	return clampf(1.0 - t, 0.0, 1.0)


func is_cinematic_active() -> bool:
	return _cinematic_active


func get_cinematic_progress() -> float:
	if not _cinematic_active or _cinematic_duration <= 0.0001:
		return 0.0
	return clampf(_cinematic_elapsed / _cinematic_duration, 0.0, 1.0)


func get_cinematic_cooldown() -> float:
	return _cinematic_cooldown_timer


func get_cinematic_label() -> String:
	return _cinematic_label


func cancel_cinematic() -> void:
	if not _cinematic_active:
		return
	_reset_cinematic_state()
	_apply_effective_time_scale()


func reset_impact_cooldowns() -> void:
	_hitstop_cooldown_timer = 0.0
	_hitstop_tier = -1
	_cinematic_cooldown_timer = 0.0
	_boss_cinematic_cd_timer = 0.0
	_hitstop_impact_frame_id = -1


func _change_scene(scene_path: String, curtain_color: Color = CURTAIN_COLOR_NORMAL) -> void:
	var tree := get_tree()
	if tree == null:
		return
	if ResourceLoader.exists(scene_path):
		tree.change_scene_to_file(scene_path)
		_play_transition_curtain(curtain_color)
	else:
		push_warning("[GameManager] Scene not found: %s" % scene_path)


func _ensure_transition_curtain() -> void:
	if _transition_layer != null and is_instance_valid(_transition_layer) and _transition_curtain != null and is_instance_valid(_transition_curtain):
		return
	_transition_layer = CanvasLayer.new()
	_transition_layer.name = "TransitionCurtainLayer"
	_transition_layer.layer = 100
	_transition_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_transition_layer.visible = false
	add_child(_transition_layer)

	_transition_curtain = ColorRect.new()
	_transition_curtain.name = "TransitionCurtain"
	_transition_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_curtain.focus_mode = Control.FOCUS_NONE
	_transition_curtain.color = CURTAIN_COLOR_NORMAL
	_transition_layer.add_child(_transition_curtain)


func _play_transition_curtain(tint: Color = CURTAIN_COLOR_NORMAL) -> void:
	if not is_inside_tree():
		return
	_ensure_transition_curtain()
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
	_transition_curtain.color = tint
	_transition_curtain.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_transition_layer.visible = true
	_transition_tween = create_tween()
	_transition_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_transition_tween.tween_property(_transition_curtain, "modulate:a", 0.0, CURTAIN_FADE_DURATION).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_transition_tween.tween_callback(_hide_transition_curtain)


func _hide_transition_curtain() -> void:
	if _transition_layer != null and is_instance_valid(_transition_layer):
		_transition_layer.visible = false


func _on_enemy_killed(_world_pos: Vector2) -> void:
	if current_state == GameState.PLAYING:
		run_kills += 1


func _on_reaction_triggered(_world_pos: Vector2, _reaction_id: String, _display_name: String, _color: Color, _target: Node) -> void:
	if current_state == GameState.PLAYING:
		run_reactions += 1


func _on_audio_mute_synced(muted: bool) -> void:
	if audio_muted_pref != muted:
		audio_muted_pref = muted
		save_user_settings()


func _on_loop_triggered(
	_polygon: PackedVector2Array,
	_quality: float,
	_circularity: float,
	_closure_ratio: float,
	_grade: String,
	_multiplier: float,
	_duration: float
) -> void:
	if current_state == GameState.PLAYING and not is_paused:
		run_loops += 1


func _get_audio_manager() -> Node:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("AudioManager")


func _reset_audio_run_state() -> void:
	var am := _get_audio_manager()
	if am != null and am.has_method("reset_run_audio"):
		am.call("reset_run_audio")


func _register_input_actions() -> void:
	_ensure_key_action("move_up", [KEY_W, KEY_UP])
	_ensure_key_action("move_down", [KEY_S, KEY_DOWN])
	_ensure_key_action("move_left", [KEY_A, KEY_LEFT])
	_ensure_key_action("move_right", [KEY_D, KEY_RIGHT])
	_ensure_key_action("dash", [KEY_SHIFT, KEY_K])
	_ensure_key_action("toggle_rope_mode", [KEY_T])
	_ensure_key_action("cast_pylon", [KEY_Q, KEY_U])
	_ensure_key_action("cycle_element", [KEY_TAB, KEY_I])
	_ensure_key_action("select_element_pyro", [KEY_1])
	_ensure_key_action("select_element_hydro", [KEY_2])
	_ensure_key_action("select_element_cryo", [KEY_3])
	_ensure_key_action("select_element_dendro", [KEY_4])
	_ensure_key_action("wind_skill", [KEY_E, KEY_L])
	_ensure_key_action("pause_game", [KEY_ESCAPE])
	_ensure_key_action("spawn_wave", [KEY_G])
	_ensure_key_action("reset_arena", [KEY_R])
	_ensure_key_action("debug_skip_room", [KEY_F1])
	_ensure_key_action("debug_god_mode", [KEY_F2])
	_ensure_key_action("toggle_debug", [KEY_F3])
	_ensure_key_action("mute_audio", [KEY_M])
	_ensure_key_action("ui_confirm", [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE])

	if not InputMap.has_action("rope_hold"):
		InputMap.add_action("rope_hold")
	_add_key_to_action("rope_hold", KEY_SPACE)
	_add_key_to_action("rope_hold", KEY_J)
	_add_mouse_button_to_action("rope_hold", MOUSE_BUTTON_RIGHT)


func _ensure_key_action(action_name: String, keys: Array[Key]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for keycode in keys:
		_add_key_to_action(action_name, keycode)


func _add_key_to_action(action_name: String, keycode: Key) -> void:
	for existing in InputMap.action_get_events(action_name):
		if existing is InputEventKey and existing.keycode == keycode:
			return
	var ev := InputEventKey.new()
	ev.keycode = keycode
	InputMap.action_add_event(action_name, ev)


func _add_mouse_button_to_action(action_name: String, button_index: MouseButton) -> void:
	for existing in InputMap.action_get_events(action_name):
		if existing is InputEventMouseButton and existing.button_index == button_index:
			return
	var ev := InputEventMouseButton.new()
	ev.button_index = button_index
	InputMap.action_add_event(action_name, ev)


func _on_room_loaded_reset_time(_room_index: int, _room_name: String, _is_boss: bool, _is_endless: bool) -> void:
	_clear_impact_and_cinematic(true)
	var tree := get_tree()
	var cur_scene := tree.current_scene if tree != null else null
	_tracked_scene_id = cur_scene.get_instance_id() if (cur_scene != null and is_instance_valid(cur_scene)) else 0


func _on_impact_hitstop_requested(world_pos: Vector2, tier: int, accent_color: Color, radius: float, direction: Vector2) -> void:
	if is_paused or current_state != GameState.PLAYING:
		return
	var clamped_tier := clampi(tier, ImpactTier.LIGHT, ImpactTier.CLIMAX)
	if (_hitstop_active or _hitstop_cooldown_timer > 0.0) and clamped_tier <= _hitstop_tier:
		return

	var cfg: Dictionary = IMPACT_TIER_CONFIG.get(clamped_tier, IMPACT_TIER_CONFIG[ImpactTier.MEDIUM])
	var target_scale := clampf(float(cfg.get("scale", 0.09)), 0.02, 1.0)
	var freeze_dur := maxf(0.01, float(cfg.get("freeze_dur", 0.05)))
	var recover_dur := maxf(0.0, float(cfg.get("recover_dur", 0.048)))
	var cooldown := maxf(0.0, float(cfg.get("cooldown", 0.14)))

	_hitstop_token += 1
	_hitstop_active = true
	_hitstop_tier = clamped_tier
	_hitstop_elapsed = 0.0
	_hitstop_freeze_dur = freeze_dur
	_hitstop_recover_dur = recover_dur
	_hitstop_target_scale = target_scale
	_hitstop_current_scale = target_scale
	_hitstop_cooldown_timer = maxf(_hitstop_cooldown_timer, cooldown)
	_hitstop_impact_frame_id = int(Engine.get_process_frames())

	var tree := get_tree()
	var cur_scene := tree.current_scene if tree != null else null
	_tracked_scene_id = cur_scene.get_instance_id() if (cur_scene != null and is_instance_valid(cur_scene)) else 0

	_apply_effective_time_scale()
	EventBus.impact_hitstop_triggered.emit(world_pos, clamped_tier, accent_color, radius, direction, freeze_dur, recover_dur)


func _on_hitstop_requested(time_scale: float, duration: float) -> void:
	if is_paused or current_state != GameState.PLAYING:
		return
	var clamped_scale := clampf(time_scale, 0.02, 1.0)
	var cur_frame := int(Engine.get_process_frames())
	if _hitstop_impact_frame_id == cur_frame and _hitstop_active and _hitstop_target_scale <= clamped_scale + 0.01:
		return

	var freeze_dur := maxf(0.01, duration)
	var recover_dur := clampf(duration * 0.55, 0.025, 0.055)
	_hitstop_token += 1
	_hitstop_active = true
	_hitstop_elapsed = 0.0
	_hitstop_freeze_dur = freeze_dur
	_hitstop_recover_dur = recover_dur
	_hitstop_target_scale = clamped_scale
	_hitstop_current_scale = clamped_scale
	if _hitstop_tier < 0:
		if clamped_scale <= 0.04:
			_hitstop_tier = ImpactTier.CLIMAX
		elif clamped_scale <= 0.06:
			_hitstop_tier = ImpactTier.HEAVY
		elif clamped_scale <= 0.12:
			_hitstop_tier = ImpactTier.MEDIUM
		else:
			_hitstop_tier = ImpactTier.LIGHT

	var tree := get_tree()
	var cur_scene := tree.current_scene if tree != null else null
	_tracked_scene_id = cur_scene.get_instance_id() if (cur_scene != null and is_instance_valid(cur_scene)) else 0

	_apply_effective_time_scale()


func _on_cinematic_closeup_requested(
	world_pos: Vector2,
	zoom_mult: float,
	time_scale: float,
	duration: float,
	priority: int,
	accent_color: Color,
	label: String
) -> void:
	if is_paused or current_state != GameState.PLAYING:
		return
	var clamped_prio := clampi(priority, CinematicPriority.BURST, CinematicPriority.FINISHER)
	if _cinematic_active and clamped_prio <= _cinematic_priority:
		return
	if not _cinematic_active:
		if clamped_prio == CinematicPriority.BURST and _cinematic_cooldown_timer > 0.0:
			return
		if clamped_prio == CinematicPriority.BOSS_MILESTONE and _boss_cinematic_cd_timer > 0.0:
			return

	var clamped_zoom := clampf(zoom_mult, 1.02, 1.40)
	var clamped_scale := clampf(time_scale, 0.10, 0.85)
	var clamped_dur := clampf(duration, 0.18, 1.20)

	_cinematic_active = true
	_cinematic_priority = clamped_prio
	_cinematic_elapsed = 0.0
	_cinematic_duration = clamped_dur
	_cinematic_target_scale = clamped_scale
	_cinematic_current_scale = 1.0
	_cinematic_label = label

	if clamped_prio == CinematicPriority.BURST:
		_cinematic_cooldown_timer = CINEMATIC_BURST_COOLDOWN
	elif clamped_prio == CinematicPriority.BOSS_MILESTONE:
		_boss_cinematic_cd_timer = CINEMATIC_BOSS_COOLDOWN
		_cinematic_cooldown_timer = maxf(_cinematic_cooldown_timer, CINEMATIC_BOSS_COOLDOWN)

	var tree := get_tree()
	var cur_scene := tree.current_scene if tree != null else null
	_tracked_scene_id = cur_scene.get_instance_id() if (cur_scene != null and is_instance_valid(cur_scene)) else 0

	_apply_effective_time_scale()
	EventBus.cinematic_closeup_started.emit(world_pos, clamped_zoom, clamped_scale, clamped_dur, clamped_prio, accent_color, label)


func _load_user_settings(path: String = SETTINGS_PATH, force_in_headless: bool = false) -> void:
	if DisplayServer.get_name() == "headless" and not force_in_headless:
		return
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		rope_hold_mode = bool(cfg.get_value("controls", "rope_hold_mode", true))
		screen_shake_scale = clampf(float(cfg.get_value("gameplay", "screen_shake_scale", 1.0)), 0.0, 1.5)
		cinematic_zoom_enabled = bool(cfg.get_value("gameplay", "cinematic_zoom_enabled", true))
		hud_compact_mode = bool(cfg.get_value("gameplay", "hud_compact_mode", false))
		audio_muted_pref = bool(cfg.get_value("audio", "muted", false))
		master_volume_pref = clampf(float(cfg.get_value("audio", "master_volume", 1.0)), 0.0, 1.0)
		KeybindConfigScript.load_from_config(cfg)
		var am := _get_audio_manager()
		if am != null:
			if am.has_method("set_master_volume"):
				am.call("set_master_volume", master_volume_pref)
			if am.has_method("set_muted"):
				am.call("set_muted", audio_muted_pref)


func save_user_settings(path: String = SETTINGS_PATH, force_in_headless: bool = false) -> void:
	if DisplayServer.get_name() == "headless" and not force_in_headless:
		return
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("controls", "rope_hold_mode", rope_hold_mode)
	cfg.set_value("gameplay", "screen_shake_scale", screen_shake_scale)
	cfg.set_value("gameplay", "cinematic_zoom_enabled", cinematic_zoom_enabled)
	cfg.set_value("gameplay", "hud_compact_mode", hud_compact_mode)
	cfg.set_value("audio", "muted", audio_muted_pref)
	cfg.set_value("audio", "master_volume", master_volume_pref)
	KeybindConfigScript.save_to_config(cfg)
	cfg.save(path)


func set_rope_hold_mode(hold: bool) -> void:
	rope_hold_mode = hold
	save_user_settings()


func set_screen_shake_scale(scale_val: float) -> void:
	var clamped := clampf(scale_val, 0.0, 1.5)
	if is_equal_approx(screen_shake_scale, clamped):
		return
	screen_shake_scale = clamped
	save_user_settings()
	EventBus.screen_shake_scale_changed.emit(screen_shake_scale)


func set_cinematic_zoom_enabled(enabled: bool) -> void:
	if cinematic_zoom_enabled == enabled:
		return
	cinematic_zoom_enabled = enabled
	save_user_settings()
	EventBus.cinematic_zoom_changed.emit(cinematic_zoom_enabled)


func set_hud_compact_mode(compact: bool) -> void:
	if hud_compact_mode == compact:
		return
	hud_compact_mode = compact
	save_user_settings()
	EventBus.hud_compact_changed.emit(hud_compact_mode)


func set_audio_muted_pref(muted: bool) -> void:
	audio_muted_pref = muted
	var am := _get_audio_manager()
	if am != null and am.has_method("set_muted"):
		am.call("set_muted", muted)
	save_user_settings()


func set_master_volume_pref(vol: float) -> void:
	var clamped := clampf(vol, 0.0, 1.0)
	master_volume_pref = clamped
	var am := _get_audio_manager()
	if am != null and am.has_method("set_master_volume"):
		am.call("set_master_volume", clamped)
	save_user_settings()
	EventBus.master_volume_changed.emit(master_volume_pref)


func reset_gameplay_settings_to_defaults() -> void:
	set_screen_shake_scale(1.0)
	set_cinematic_zoom_enabled(true)
	set_rope_hold_mode(true)
	EventBus.rope_mode_changed.emit(true)
	set_hud_compact_mode(false)


func reset_audio_settings_to_defaults() -> void:
	set_master_volume_pref(1.0)
	set_audio_muted_pref(false)


func rebind_action_slot(action_name: String, slot_idx: int, raw_event: InputEvent) -> Dictionary:
	var res := KeybindConfigScript.rebind_action_slot(action_name, slot_idx, raw_event)
	if bool(res.get("ok", false)) and bool(res.get("changed", false)):
		save_user_settings()
		EventBus.keybinds_changed.emit()
	return res


func clear_action_secondary_slot(action_name: String) -> Dictionary:
	var res := KeybindConfigScript.clear_secondary_slot(action_name)
	if bool(res.get("ok", false)) and bool(res.get("changed", false)):
		save_user_settings()
		EventBus.keybinds_changed.emit()
	return res


func reset_keybinds_to_defaults() -> void:
	KeybindConfigScript.reset_all_to_defaults()
	save_user_settings()
	EventBus.keybinds_changed.emit()


func get_action_key_label(action_name: String, compact: bool = true) -> String:
	return KeybindConfigScript.get_action_primary_label(action_name, compact)


func get_action_keys_joined(action_name: String, compact: bool = true, max_count: int = 2) -> String:
	return KeybindConfigScript.get_action_display_joined(action_name, compact, max_count)


func get_movement_key_label() -> String:
	return KeybindConfigScript.get_movement_compact_label()
