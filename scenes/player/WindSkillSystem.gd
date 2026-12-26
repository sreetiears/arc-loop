class_name WindSkillSystem
extends Node2D
## 全键盘风场主动技（E/L）：短按 ±30° 智能微吸附瞬发；按住慢放 + 锁定移动 + WASD/方向键调角松手发射。

const WIND_FIELD_SCENE: PackedScene = preload("res://scenes/world/WindField.tscn")

@export var cooldown: float = 4.0
@export var travel_distance: float = 320.0
@export var snap_angle_deg: float = 30.0
@export var hold_threshold: float = 0.18
@export var aim_time_scale: float = 0.35
@export var aim_rotate_speed: float = 10.0
@export var wind_buffer_duration: float = 0.14

var cooldown_timer: float = 0.0
var max_charges: int = 1
var charges: int = 1

var _synced_max_charges: int = 1
var _is_pressing: bool = false
var _is_aiming: bool = false
var _press_elapsed: float = 0.0
var _aim_dir: Vector2 = Vector2.RIGHT
var _handled_press_frame: int = -1
var _was_wind_pressed: bool = false
var _wait_wind_release: bool = false
var _wind_buffer_timer: float = 0.0
var _depleted_sfx_cd: float = 0.0


func _ready() -> void:
	z_index = 15
	_synced_max_charges = get_max_charges()
	max_charges = _synced_max_charges
	charges = max_charges
	EventBus.pause_toggled.connect(_on_pause_toggled)
	EventBus.game_state_changed.connect(_on_game_state_changed)


func _exit_tree() -> void:
	_cancel_aim_and_restore()


func _on_pause_toggled(paused: bool) -> void:
	if paused:
		_cancel_aim_and_restore()
		_wind_buffer_timer = 0.0
	else:
		var held := Input.is_action_pressed("wind_skill")
		_wait_wind_release = held
		_was_wind_pressed = held


func _on_game_state_changed(new_state: int) -> void:
	if new_state != GameManager.GameState.PLAYING:
		_cancel_aim_and_restore()
		_wind_buffer_timer = 0.0
		_wait_wind_release = false
	else:
		var held := Input.is_action_pressed("wind_skill")
		_wait_wind_release = held
		_was_wind_pressed = held


func cancel_aim_for_dash() -> bool:
	if not _is_pressing and not _is_aiming:
		return false
	_cancel_aim_and_restore()
	var still_held := Input.is_action_pressed("wind_skill")
	_was_wind_pressed = still_held
	_wait_wind_release = still_held
	return true


func get_max_charges() -> int:
	if GameManager != null and GameManager.has_upgrade("wind_twin_vortex"):
		return 2
	return 1


func get_charges() -> int:
	_sync_charges()
	return charges


func _sync_charges() -> void:
	var target_max := get_max_charges()
	if target_max > _synced_max_charges:
		charges = mini(target_max, charges + (target_max - _synced_max_charges))
	elif target_max < _synced_max_charges:
		charges = mini(target_max, charges)
	_synced_max_charges = target_max
	max_charges = target_max
	if charges >= max_charges:
		cooldown_timer = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if (_is_pressing or _is_aiming) and event.is_action_pressed("dash") and not event.is_echo():
		var player := get_parent()
		var can_dash_now := (
			GameManager == null
			or (GameManager.current_state == GameManager.GameState.PLAYING and not GameManager.is_paused)
		)
		if player != null and is_instance_valid(player) and not bool(player.get("_is_dead")) and can_dash_now:
			var cd := float(player.get("_dash_cd_timer"))
			var dash_t := float(player.get("_dash_timer"))
			var buf_dur := float(player.get("dash_buffer_duration"))
			if cd <= buf_dur and dash_t <= 0.0:
				cancel_aim_for_dash()
				return

	if event.is_action_pressed("wind_skill"):
		if event.is_echo():
			return
		var was_pressed := _was_wind_pressed
		_was_wind_pressed = true
		if _wait_wind_release:
			get_viewport().set_input_as_handled()
			return
		if _handled_press_frame >= 0 and (int(Engine.get_process_frames()) - _handled_press_frame) <= 1:
			_handled_press_frame = -1
			return
		_handled_press_frame = -1
		if _is_pressing:
			return
		_sync_charges()
		if GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING:
			return
		if charges <= 0:
			_wind_buffer_timer = wind_buffer_duration
			if not was_pressed and cooldown_timer > wind_buffer_duration:
				_try_play_depleted_sfx()
			get_viewport().set_input_as_handled()
			return
		_is_pressing = true
		_is_aiming = false
		_press_elapsed = 0.0
		_aim_dir = _get_player_facing_dir()
		get_viewport().set_input_as_handled()
	elif event.is_action_released("wind_skill"):
		_was_wind_pressed = false
		_wait_wind_release = false
		if _is_pressing:
			_release_and_launch()
			get_viewport().set_input_as_handled()


func _poll_wind_input() -> void:
	var pressed_now := Input.is_action_pressed("wind_skill")
	if not pressed_now:
		_was_wind_pressed = false
		_wait_wind_release = false
		if _is_pressing:
			_release_and_launch()
		return

	if _wait_wind_release:
		_was_wind_pressed = true
		return

	if not _was_wind_pressed:
		_was_wind_pressed = true
		if not _is_pressing and not GameManager.is_paused and GameManager.current_state == GameManager.GameState.PLAYING:
			if charges > 0:
				_is_pressing = true
				_is_aiming = false
				_press_elapsed = 0.0
				_aim_dir = _get_player_facing_dir()
				_handled_press_frame = int(Engine.get_process_frames())
			else:
				_wind_buffer_timer = wind_buffer_duration
				if cooldown_timer > wind_buffer_duration:
					_try_play_depleted_sfx()
				_handled_press_frame = int(Engine.get_process_frames())


func _physics_process(_delta: float) -> void:
	if GameManager.is_paused:
		return
	_sync_charges()
	_poll_wind_input()


func _process(delta: float) -> void:
	if GameManager.is_paused:
		if _is_pressing or _is_aiming:
			_cancel_aim_and_restore()
		return

	var unscaled_delta := delta / maxf(0.05, Engine.time_scale)
	if _depleted_sfx_cd > 0.0:
		_depleted_sfx_cd = maxf(0.0, _depleted_sfx_cd - unscaled_delta)
	var in_hitstop := GameManager != null and GameManager.has_method("is_hitstop_active") and bool(GameManager.call("is_hitstop_active"))
	if _wind_buffer_timer > 0.0 and not in_hitstop:
		_wind_buffer_timer = maxf(0.0, _wind_buffer_timer - delta)

	_sync_charges()
	_poll_wind_input()

	if charges < max_charges:
		if cooldown_timer <= 0.0:
			cooldown_timer = cooldown
		cooldown_timer = maxf(0.0, cooldown_timer - delta)
		if cooldown_timer <= 0.0:
			charges = mini(max_charges, charges + 1)
			if charges < max_charges:
				cooldown_timer = cooldown
	else:
		cooldown_timer = 0.0

	if (
		_wind_buffer_timer > 0.0
		and charges > 0
		and not _is_pressing
		and not _wait_wind_release
		and GameManager.current_state == GameManager.GameState.PLAYING
	):
		_wind_buffer_timer = 0.0
		if Input.is_action_pressed("wind_skill"):
			_is_pressing = true
			_is_aiming = false
			_press_elapsed = 0.0
			_aim_dir = _get_player_facing_dir()
			_was_wind_pressed = true
		else:
			launch_wind_field(compute_smart_snap_dir(_get_player_facing_dir()))

	if _is_pressing:
		_press_elapsed += unscaled_delta
		if not _is_aiming and _press_elapsed >= hold_threshold:
			_enter_hold_aim()
		if _is_aiming:
			var aim_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
			if aim_input.length_squared() > 0.01:
				var target_angle := aim_input.angle()
				var cur_angle := _aim_dir.angle()
				var diff := wrapf(target_angle - cur_angle, -PI, PI)
				var step := aim_rotate_speed * unscaled_delta
				var new_angle := target_angle if absf(diff) <= step else cur_angle + signf(diff) * step
				_aim_dir = Vector2.from_angle(new_angle)
				var owner_player := get_parent()
				if owner_player != null and is_instance_valid(owner_player) and "_facing_dir" in owner_player:
					owner_player.set("_facing_dir", _aim_dir)
			queue_redraw()


func _enter_hold_aim() -> void:
	_is_aiming = true
	GameManager.set_slow_motion(true, aim_time_scale)
	var player := get_parent()
	if player != null and is_instance_valid(player) and player.has_method("set_aim_lock"):
		player.call("set_aim_lock", true)
	queue_redraw()


func _release_and_launch() -> void:
	var was_aiming := _is_aiming
	_is_pressing = false
	_is_aiming = false
	_press_elapsed = 0.0

	GameManager.set_slow_motion(false)
	var player := get_parent()
	if player != null and is_instance_valid(player) and player.has_method("set_aim_lock"):
		player.call("set_aim_lock", false)

	var launch_dir := _aim_dir if was_aiming else compute_smart_snap_dir(_get_player_facing_dir())
	launch_wind_field(launch_dir)
	queue_redraw()


func _cancel_aim_and_restore() -> void:
	_is_pressing = false
	_is_aiming = false
	_press_elapsed = 0.0
	_handled_press_frame = -1
	var player := get_parent()
	if player != null and is_instance_valid(player) and player.has_method("set_aim_lock"):
		player.call("set_aim_lock", false)
	if is_inside_tree():
		GameManager.set_slow_motion(false)
	queue_redraw()


func compute_smart_snap_dir(base_dir: Vector2) -> Vector2:
	var dir := base_dir.normalized() if base_dir.length_squared() > 0.001 else Vector2.RIGHT
	var tree := get_tree()
	if tree == null:
		return dir

	var player_pos := _get_player_global_position()
	var max_dist := 400.0
	var max_dist_sq := max_dist * max_dist
	var max_angle_rad := deg_to_rad(snap_angle_deg)

	var best_dir := dir
	var best_dist_sq := INF

	if EnemySpatialGrid != null:
		var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var cand_count: int = EnemySpatialGrid.query_radius_into(player_pos, max_dist, query_buf)
		for i in range(cand_count):
			var node := query_buf[i]
			if node == null or not is_instance_valid(node):
				continue
			if node is BaseEnemy and (node as BaseEnemy)._is_dying:
				continue
			var delta_vec := node.global_position - player_pos
			var dist_sq := delta_vec.length_squared()
			if dist_sq < 4.0 or dist_sq > max_dist_sq:
				continue
			var angle_diff := absf(dir.angle_to(delta_vec.normalized()))
			if angle_diff <= max_angle_rad and dist_sq < best_dist_sq:
				best_dist_sq = dist_sq
				best_dir = delta_vec.normalized()
		EnemySpatialGrid.release_query_buffer(query_buf)
	else:
		for candidate in tree.get_nodes_in_group("enemies"):
			var node := candidate as Node2D
			if node == null or not is_instance_valid(node):
				continue
			if node is BaseEnemy and (node as BaseEnemy)._is_dying:
				continue
			var delta_vec := node.global_position - player_pos
			var dist_sq := delta_vec.length_squared()
			if dist_sq < 4.0 or dist_sq > max_dist_sq:
				continue
			var angle_diff := absf(dir.angle_to(delta_vec.normalized()))
			if angle_diff <= max_angle_rad and dist_sq < best_dist_sq:
				best_dist_sq = dist_sq
				best_dir = delta_vec.normalized()

	if tree.get_node_count_in_group("pylons") > 0:
		for candidate in tree.get_nodes_in_group("pylons"):
			var node := candidate as Node2D
			if node == null or not is_instance_valid(node):
				continue
			var delta_vec := node.global_position - player_pos
			var dist_sq := delta_vec.length_squared()
			if dist_sq < 4.0 or dist_sq > max_dist_sq:
				continue
			var angle_diff := absf(dir.angle_to(delta_vec.normalized()))
			if angle_diff <= max_angle_rad and dist_sq < best_dist_sq:
				best_dist_sq = dist_sq
				best_dir = delta_vec.normalized()

	return best_dir


func launch_wind_field(dir: Vector2) -> WindField:
	var launch_dir := dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	var host := _resolve_spawn_host()
	if host == null:
		return null

	var wind_field: WindField = null
	var tree := get_tree()
	var scene: Node = tree.current_scene if tree != null else null
	if scene != null and is_instance_valid(scene):
		var pool := scene.get_node_or_null("ObjectPool") as ObjectPool
		if pool == null:
			pool = scene.get_node_or_null("_ReactionObjectPool") as ObjectPool
		if pool != null and is_instance_valid(pool):
			if not pool.has_pool("wind_field"):
				pool.register_pool("wind_field", WIND_FIELD_SCENE, 2, scene)
			wind_field = pool.acquire("wind_field") as WindField

	if wind_field == null:
		wind_field = WIND_FIELD_SCENE.instantiate() as WindField
		if wind_field == null:
			wind_field = WindField.new()
		host.add_child(wind_field)
	elif wind_field.get_parent() == null:
		host.add_child(wind_field)

	_sync_charges()
	var origin := _get_player_global_position()
	wind_field.setup(origin, launch_dir, travel_distance)

	charges = maxi(0, charges - 1)
	if charges < max_charges and cooldown_timer <= 0.0:
		cooldown_timer = cooldown
	EventBus.wind_cast.emit(origin, launch_dir, ElementalComponent.Element.NONE)
	return wind_field


func get_cooldown_ratio() -> float:
	return clampf(cooldown_timer / maxf(0.01, cooldown), 0.0, 1.0)


func is_aiming() -> bool:
	return _is_aiming


func _get_player_facing_dir() -> Vector2:
	var player := get_parent()
	if player != null and is_instance_valid(player):
		if player.has_method("get_facing_dir"):
			var d: Variant = player.call("get_facing_dir")
			if d is Vector2 and (d as Vector2).length_squared() > 0.001:
				return (d as Vector2).normalized()
		if "_facing_dir" in player:
			var raw: Variant = player.get("_facing_dir")
			if raw is Vector2 and (raw as Vector2).length_squared() > 0.001:
				return (raw as Vector2).normalized()
	return Vector2.RIGHT


func _get_player_global_position() -> Vector2:
	var player := get_parent() as Node2D
	if player != null and is_instance_valid(player):
		return player.global_position
	return global_position


func _resolve_spawn_host() -> Node:
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		return tree.current_scene
	var p := get_parent()
	if p != null and p.get_parent() != null:
		return p.get_parent()
	return p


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


func _draw() -> void:
	if not _is_aiming:
		return

	var anemo_col := ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO)
	var arrow_len := 140.0
	var tip := _aim_dir * arrow_len
	var perp := Vector2(-_aim_dir.y, _aim_dir.x)

	draw_line(Vector2.ZERO, tip, Color(anemo_col.r, anemo_col.g, anemo_col.b, 0.92), 2.4)

	var head_pts := PackedVector2Array([
		tip + _aim_dir * 14.0,
		tip - _aim_dir * 10.0 + perp * 10.0,
		tip - _aim_dir * 10.0 - perp * 10.0,
	])
	draw_colored_polygon(head_pts, anemo_col)

	var base_ang := _aim_dir.angle()
	var snap_rad := deg_to_rad(snap_angle_deg)
	draw_arc(Vector2.ZERO, 95.0, base_ang - snap_rad, base_ang + snap_rad, 16, Color(anemo_col.r, anemo_col.g, anemo_col.b, 0.28), 1.2)

	# 预测飓风落点范围与路径引导箭标（匹配 WindField.vortex_radius）
	var preview_radius := 135.0 * (1.4 if GameManager != null and GameManager.has_upgrade("wind_twin_vortex") else 1.0)
	var target_center := _aim_dir * travel_distance
	for frac: float in [0.54, 0.68, 0.82, 0.94]:
		var c_pos: Vector2 = _aim_dir * (travel_distance * frac)
		var chev := PackedVector2Array([
			c_pos - _aim_dir * 7.0 + perp * 8.0,
			c_pos + _aim_dir * 6.0,
			c_pos - _aim_dir * 7.0 - perp * 8.0,
		])
		draw_polyline(chev, Color(anemo_col.r, anemo_col.g, anemo_col.b, 0.62), 2.0, true)

	draw_circle(target_center, preview_radius, Color(anemo_col.r, anemo_col.g, anemo_col.b, 0.08))
	draw_arc(target_center, preview_radius, 0.0, TAU, 40, Color(0.07, 0.06, 0.09, 0.35), 3.0, true)
	draw_arc(target_center, preview_radius, 0.0, TAU, 40, Color(anemo_col.r, anemo_col.g, anemo_col.b, 0.65), 1.8, true)
	draw_arc(target_center, preview_radius * 0.45, 0.0, TAU, 24, Color(anemo_col.r, anemo_col.g, anemo_col.b, 0.32), 1.2, true)
	draw_circle(target_center, 4.0, Color(anemo_col.r, anemo_col.g, anemo_col.b, 0.85))
