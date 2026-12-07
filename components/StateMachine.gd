class_name StateMachine
extends Node
## 节点式有限状态机：自动注册子节点 State、驱动 update/physics_update 并安全执行状态切换。

signal state_changed(previous_state: String, new_state: String)

@export var initial_state: NodePath

var current_state: State = null
var states: Dictionary = {}


func _ready() -> void:
	_collect_states()
	var start_state := _resolve_initial_state()
	if start_state != null:
		current_state = start_state
		current_state.enter({})
		state_changed.emit("", str(current_state.name))


func _process(delta: float) -> void:
	if current_state != null:
		current_state.update(delta)


func _physics_process(delta: float) -> void:
	if current_state != null:
		current_state.physics_update(delta)


func transition_to(target_state_name: String, msg: Dictionary = {}) -> bool:
	var target := _find_state(target_state_name)
	if target == null:
		return false

	var prev_name := str(current_state.name) if current_state != null else ""
	if current_state != null:
		current_state.exit()

	current_state = target
	current_state.enter(msg)
	state_changed.emit(prev_name, str(current_state.name))
	return true


func get_current_state_name() -> String:
	if current_state == null:
		return ""
	return str(current_state.name)


func reset_to_initial() -> void:
	_collect_states()
	var start_state := _resolve_initial_state()
	if start_state == null:
		if current_state != null:
			current_state.exit()
		current_state = null
		return

	var prev_name := str(current_state.name) if current_state != null else ""
	if current_state != null:
		current_state.exit()
	current_state = start_state
	current_state.enter({})
	state_changed.emit(prev_name, str(current_state.name))


func _collect_states() -> void:
	states.clear()
	var owner_actor := get_parent()
	for child in get_children():
		if child is State:
			var st := child as State
			st.state_machine = self
			st.actor = owner_actor
			states[str(st.name)] = st


func _resolve_initial_state() -> State:
	if not initial_state.is_empty():
		var node := get_node_or_null(initial_state) as State
		if node != null:
			return node
	for child in get_children():
		if child is State:
			return child as State
	return null


func _find_state(target_state_name: String) -> State:
	if states.has(target_state_name):
		return states[target_state_name] as State
	var target_lower := target_state_name.to_lower()
	for key in states.keys():
		if str(key).to_lower() == target_lower:
			return states[key] as State
	return null
