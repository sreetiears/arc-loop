extends Node
## 全局游戏管理器：负责运行时 InputMap 注册、全局状态机、Run/无尽/肉鸽升级管理、安全顿帧/慢放调度与调试热键。

const TITLE_SCENE_PATH: String = "res://scenes/main/TitleScreen.tscn"
const DUNGEON_SCENE_PATH: String = "res://scenes/main/DungeonRoom.tscn"
const RESULT_SCENE_PATH: String = "res://scenes/main/ResultScreen.tscn"
const SANDBOX_SCENE_PATH: String = "res://scenes/main/Stage1Arena.tscn"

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

var current_state: GameState = GameState.PLAYING
var god_mode: bool = false
var is_paused: bool = false

var current_room_index: int = 1
var start_room_index: int = 1
var is_endless_mode: bool = false
var endless_unlocked: bool = false
var run_victory: bool = false
var run_elapsed_sec: float = 0.0
var run_kills: int = 0
var run_reactions: int = 0
var active_upgrades: Dictionary = {}
var acquired_upgrade_list: Array[UpgradeData] = []
var run_player_hp: float = -1.0
var suppress_next_room_heal: bool = false

var _hitstop_token: int = 0
var _slowmo_active: bool = false
var _slowmo_scale: float = 1.0
var _hitstop_active: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_input_actions()
	EventBus.hitstop_requested.connect(_on_hitstop_requested)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.reaction_triggered.connect(_on_reaction_triggered)


func _process(delta: float) -> void:
	if current_state == GameState.PLAYING and not is_paused:
		run_elapsed_sec += delta


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_game"):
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
	if current_state == new_state:
		return
	current_state = new_state
	EventBus.game_state_changed.emit(int(current_state))


func start_new_run(start_room: int = 1, endless: bool = false) -> void:
	_reset_runtime_flags()
	reset_run_upgrades()
	suppress_next_room_heal = false
	start_room_index = maxi(1, start_room)
	current_room_index = start_room_index
	is_endless_mode = endless or current_room_index > 5
	run_victory = false
	run_elapsed_sec = 0.0
	run_kills = 0
	run_reactions = 0
	run_player_hp = -1.0
	set_game_state(GameState.PLAYING)
	_change_scene(DUNGEON_SCENE_PATH)


func advance_to_next_room() -> void:
	_reset_runtime_flags()
	suppress_next_room_heal = false
	current_room_index += 1
	if not is_endless_mode and current_room_index > 5:
		finish_run(true)
		return
	set_game_state(GameState.PLAYING)
	_change_scene(DUNGEON_SCENE_PATH)


func enter_endless_mode() -> void:
	start_new_run(6, true)


func enter_sandbox() -> void:
	_reset_runtime_flags()
	reset_run_upgrades()
	run_player_hp = -1.0
	suppress_next_room_heal = false
	set_game_state(GameState.PLAYING)
	_change_scene(SANDBOX_SCENE_PATH)


func finish_run(victory: bool) -> void:
	_reset_runtime_flags()
	suppress_next_room_heal = false
	run_victory = victory
	if victory:
		endless_unlocked = true
	set_game_state(GameState.RESULT)
	_change_scene(RESULT_SCENE_PATH)


func return_to_title() -> void:
	_reset_runtime_flags()
	reset_run_upgrades()
	run_player_hp = -1.0
	suppress_next_room_heal = false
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
	if not _hitstop_active:
		Engine.time_scale = _slowmo_scale if _slowmo_active else 1.0


func toggle_pause() -> void:
	if current_state != GameState.PLAYING and current_state != GameState.PAUSED:
		return
	is_paused = not is_paused
	if get_tree() != null:
		get_tree().paused = is_paused
	set_game_state(GameState.PAUSED if is_paused else GameState.PLAYING)
	EventBus.pause_toggled.emit(is_paused)


func toggle_god_mode() -> void:
	god_mode = not god_mode
	EventBus.god_mode_changed.emit(god_mode)


func reset_scene() -> void:
	_reset_runtime_flags()
	if current_state == GameState.PAUSED:
		set_game_state(GameState.PLAYING)
	EventBus.pause_toggled.emit(false)
	var tree := get_tree()
	if tree != null:
		var cur_scene := tree.current_scene
		if cur_scene != null and cur_scene.scene_file_path == DUNGEON_SCENE_PATH:
			suppress_next_room_heal = true
		tree.reload_current_scene()


func _reset_runtime_flags() -> void:
	Engine.time_scale = 1.0
	is_paused = false
	_slowmo_active = false
	_slowmo_scale = 1.0
	_hitstop_active = false
	_hitstop_token += 1
	if get_tree() != null:
		get_tree().paused = false


func _change_scene(scene_path: String) -> void:
	var tree := get_tree()
	if tree == null:
		return
	if ResourceLoader.exists(scene_path):
		tree.change_scene_to_file(scene_path)
	else:
		push_warning("[GameManager] Scene not found: %s" % scene_path)


func _on_enemy_killed(_world_pos: Vector2) -> void:
	if current_state == GameState.PLAYING:
		run_kills += 1


func _on_reaction_triggered(_world_pos: Vector2, _reaction_id: String, _display_name: String, _color: Color, _target: Node) -> void:
	if current_state == GameState.PLAYING:
		run_reactions += 1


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


func _on_hitstop_requested(time_scale: float, duration: float) -> void:
	_hitstop_token += 1
	var my_token := _hitstop_token
	_hitstop_active = true
	Engine.time_scale = clampf(time_scale, 0.02, 1.0)
	await get_tree().create_timer(duration, true, false, true).timeout
	if my_token == _hitstop_token:
		_hitstop_active = false
		Engine.time_scale = _slowmo_scale if _slowmo_active else 1.0
