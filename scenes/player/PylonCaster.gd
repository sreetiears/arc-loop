class_name PylonCaster
extends Node
## 玩家元素桩投掷器（Q/U 原地插桩，Tab/I 与 1~4 切换装填，上限替换最旧与自动轮转）。

const PYLON_SCENE_PATH: String = "res://scenes/world/ElementalPylon.tscn"

@export var cast_cooldown: float = 3.0
@export var max_player_pylons: int = 3
@export var cast_buffer_duration: float = 0.14

var unlocked_elements: Array[int] = [
	ElementalComponent.Element.PYRO,
	ElementalComponent.Element.HYDRO,
	ElementalComponent.Element.CRYO,
	ElementalComponent.Element.DENDRO,
]
var current_index: int = 0
var cooldown_timer: float = 0.0
var placed_pylons: Array[ElementalPylon] = []
var _cast_buffer_timer: float = 0.0
var _depleted_sfx_cd: float = 0.0


func _ready() -> void:
	EventBus.pylon_element_changed.emit(get_current_element())
	EventBus.pause_toggled.connect(_on_pause_toggled)
	EventBus.game_state_changed.connect(_on_game_state_changed)


func _on_pause_toggled(paused: bool) -> void:
	if paused:
		_cast_buffer_timer = 0.0


func _on_game_state_changed(new_state: int) -> void:
	if GameManager != null and new_state != GameManager.GameState.PLAYING:
		_cast_buffer_timer = 0.0


func _physics_process(delta: float) -> void:
	if cooldown_timer > 0.0:
		cooldown_timer = maxf(0.0, cooldown_timer - delta)
	if _depleted_sfx_cd > 0.0:
		_depleted_sfx_cd = maxf(0.0, _depleted_sfx_cd - delta)
	if _cast_buffer_timer > 0.0:
		_cast_buffer_timer = maxf(0.0, _cast_buffer_timer - delta)
		if cooldown_timer <= 0.0 and try_cast_pylon() != null:
			_cast_buffer_timer = 0.0
	if not placed_pylons.is_empty():
		var prev_size := placed_pylons.size()
		_prune_placed_pylons()
		if placed_pylons.size() != prev_size:
			_refresh_replace_markers()


func _unhandled_input(event: InputEvent) -> void:
	if GameManager != null and (GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING):
		return
	var owner_player := get_parent()
	if owner_player != null and bool(owner_player.get("_is_dead")):
		return

	if event.is_action_pressed("cycle_element"):
		cycle_element()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("select_element_pyro"):
		select_element_index(0)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("select_element_hydro"):
		select_element_index(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("select_element_cryo"):
		select_element_index(2)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("select_element_dendro"):
		select_element_index(3)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cast_pylon"):
		if event.is_echo():
			return
		if cooldown_timer > 0.0:
			_cast_buffer_timer = cast_buffer_duration
			if cooldown_timer > cast_buffer_duration:
				_try_play_depleted_sfx()
		else:
			if try_cast_pylon() != null:
				_cast_buffer_timer = 0.0
		get_viewport().set_input_as_handled()


func get_current_element() -> int:
	if unlocked_elements.is_empty():
		return ElementalComponent.Element.PYRO
	return unlocked_elements[current_index % unlocked_elements.size()]


func get_active_pylon_count() -> int:
	_prune_placed_pylons()
	return placed_pylons.size()


func get_cooldown_ratio() -> float:
	return clampf(cooldown_timer / maxf(0.01, cast_cooldown), 0.0, 1.0)


func cycle_element() -> void:
	if unlocked_elements.is_empty():
		return
	current_index = (current_index + 1) % unlocked_elements.size()
	EventBus.pylon_element_changed.emit(get_current_element())


func select_element_index(index: int) -> void:
	if index < 0 or index >= unlocked_elements.size():
		return
	current_index = index
	EventBus.pylon_element_changed.emit(get_current_element())


func try_cast_pylon() -> ElementalPylon:
	if cooldown_timer > 0.0:
		return null
	if GameManager != null and (GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING):
		return null
	var owner_player := get_parent()
	if owner_player != null and bool(owner_player.get("_is_dead")):
		return null

	_prune_placed_pylons()
	while placed_pylons.size() >= max_player_pylons:
		var oldest := placed_pylons.pop_front() as ElementalPylon
		if is_instance_valid(oldest):
			oldest.queue_free()

	var elem := get_current_element()
	var pylon: ElementalPylon = null
	var packed := load(PYLON_SCENE_PATH) as PackedScene
	if packed != null:
		pylon = packed.instantiate() as ElementalPylon
	if pylon == null:
		pylon = ElementalPylon.new()

	var host := _resolve_spawn_host()
	if host == null:
		pylon.queue_free()
		return null

	var parent_node2d := get_parent() as Node2D
	var place_pos := parent_node2d.global_position if parent_node2d != null else Vector2.ZERO

	host.add_child(pylon)
	pylon.global_position = place_pos
	pylon.setup(elem, false)
	placed_pylons.append(pylon)
	_refresh_replace_markers()

	cooldown_timer = cast_cooldown
	if not unlocked_elements.is_empty():
		current_index = (current_index + 1) % unlocked_elements.size()

	EventBus.pylon_cast.emit(pylon, elem, placed_pylons.size(), max_player_pylons)
	EventBus.pylon_element_changed.emit(get_current_element())
	return pylon


func _try_play_depleted_sfx() -> void:
	if _depleted_sfx_cd > 0.0:
		return
	if GameManager == null or GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING:
		return
	if not is_inside_tree():
		return
	_depleted_sfx_cd = 0.25
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var am := tree.root.get_node_or_null("AudioManager")
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", "ui_move", 0.68, -6.0)


func _prune_placed_pylons() -> void:
	var kept: Array[ElementalPylon] = []
	for p in placed_pylons:
		if is_instance_valid(p) and not p.is_queued_for_deletion():
			kept.append(p)
	placed_pylons = kept


func _refresh_replace_markers() -> void:
	var at_cap := placed_pylons.size() >= max_player_pylons
	for idx in range(placed_pylons.size()):
		var pylon := placed_pylons[idx]
		if is_instance_valid(pylon) and "is_marked_for_replace" in pylon:
			pylon.set("is_marked_for_replace", at_cap and idx == 0)


func _resolve_spawn_host() -> Node:
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		return tree.current_scene
	var p := get_parent()
	if p != null and p.get_parent() != null:
		return p.get_parent()
	return p
