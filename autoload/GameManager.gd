extends Node
## 全局游戏管理器：负责运行时 InputMap 注册、安全顿帧/慢放调度、暂停与调试热键状态。

var god_mode: bool = false
var is_paused: bool = false

var _hitstop_token: int = 0
var _slowmo_active: bool = false
var _slowmo_scale: float = 1.0
var _hitstop_active: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_input_actions()
	EventBus.hitstop_requested.connect(_on_hitstop_requested)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_game"):
		toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_god_mode"):
		toggle_god_mode()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_skip_room"):
		EventBus.debug_skip_requested.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("reset_arena"):
		get_viewport().set_input_as_handled()
		reset_scene()


func set_slow_motion(active: bool, scale: float = 0.35) -> void:
	_slowmo_active = active
	_slowmo_scale = clampf(scale, 0.05, 1.0) if active else 1.0
	if not _hitstop_active:
		Engine.time_scale = _slowmo_scale if _slowmo_active else 1.0


func toggle_pause() -> void:
	is_paused = not is_paused
	get_tree().paused = is_paused
	EventBus.pause_toggled.emit(is_paused)


func toggle_god_mode() -> void:
	god_mode = not god_mode
	EventBus.god_mode_changed.emit(god_mode)


func reset_scene() -> void:
	Engine.time_scale = 1.0
	is_paused = false
	_slowmo_active = false
	_slowmo_scale = 1.0
	_hitstop_active = false
	_hitstop_token += 1
	get_tree().paused = false
	EventBus.pause_toggled.emit(false)
	get_tree().reload_current_scene()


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
