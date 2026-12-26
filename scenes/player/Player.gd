class_name Player
extends CharacterBody2D
## 主角控制：高响应 8 向移动 + Shift 相位冲刺（带无敌帧，冲刺中不断线）+ 受伤无敌帧与生命管理。

@export var move_speed: float = 280.0
@export var move_accel_time: float = 0.035
@export var move_decel_time: float = 0.035
@export var turn_smooth_speed: float = 22.0
@export var dash_speed: float = 740.0
@export var dash_duration: float = 0.16
@export var dash_tail_duration: float = 0.05
@export var dash_cooldown: float = 0.65
@export var dash_buffer_duration: float = 0.12
@export var max_health: float = 100.0
@export var hit_invuln_duration: float = 0.65

const HIT_FLASH_SHADER_PATH: String = "res://shaders/hit_flash.gdshader"
const AIM_MOVE_SPEED_RATIO: float = 0.22
const GRAZE_RADIUS: float = 24.0
const OVERLOAD_HASTE_DURATION: float = 1.5
const OVERLOAD_HASTE_MULT: float = 1.18
const CAPE_NODE_COUNT: int = 4
const CAPE_SEG_LENGTH: float = 7.5
const CAPE_HALF_WIDTHS: Array[float] = [6.8, 5.4, 3.8, 1.5]
const OVERHEAT_PUFF_SLOTS: int = 3


class BodyVisualNode extends Node2D:
	func _draw() -> void:
		var p := get_parent()
		if p != null and p.has_method("_draw_body"):
			p.call("_draw_body", self)


class CapeVisualNode extends Node2D:
	func _draw() -> void:
		var p := get_parent()
		if p != null and p.has_method("_draw_cape"):
			p.call("_draw_cape", self)


var current_health: float = 100.0
var _dash_timer: float = 0.0
var _dash_tail_timer: float = 0.0
var _dash_cd_timer: float = 0.0
var _dash_buffer_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _facing_dir: Vector2 = Vector2.RIGHT
var _move_vel: Vector2 = Vector2.ZERO
var _aim_locked: bool = false
var _hit_invuln_timer: float = 0.0
var _hit_flash_timer: float = 0.0
var _hit_flash_max: float = 0.18
var _knockback_vel: Vector2 = Vector2.ZERO
var _is_dead: bool = false
var is_invulnerable: bool = false
var _dash_overload_triggered: bool = false
var _overload_haste_timer: float = 0.0
var _body_visual: Node2D = null
var _cape_visual: Node2D = null
var _hit_flash_mat: ShaderMaterial = null
var _visual_scale: Vector2 = Vector2.ONE
var _visual_stretch_rot: float = 0.0
var _move_breath_phase: float = 0.0
var _cape_nodes: Array[Vector2] = []
var _cape_flutter_phase: float = 0.0
var _cape_local_scratch: PackedVector2Array = PackedVector2Array()
var _cape_poly_scratch: PackedVector2Array = PackedVector2Array()
var _cape_outline_scratch: PackedVector2Array = PackedVector2Array()
var _spine_ring_active: bool = false
var _spine_ring_angle: float = 0.0
var _spine_ring_fill: float = 0.0
var _overheat_puffs: Array[Dictionary] = []
var _cached_rope: Node = null
var _loaded_pylon_element: int = ElementalComponent.Element.PYRO
var _elem_fx_time: float = 0.0
var _elem_switch_pulse: float = 0.0


func _ready() -> void:
	z_index = 10
	add_to_group("player")
	_ensure_body_visual()
	_init_visual_buffers()
	_visual_scale = Vector2.ONE
	_visual_stretch_rot = 0.0
	_move_breath_phase = 0.0
	_move_vel = Vector2.ZERO
	_dash_tail_timer = 0.0
	_dash_overload_triggered = false
	_overload_haste_timer = 0.0
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.scale = Vector2.ONE
		_body_visual.rotation = 0.0
	_hit_flash_timer = 0.0
	_hit_flash_max = 0.18
	_update_hit_flash_shader()
	_is_dead = false
	_dash_buffer_timer = 0.0
	current_health = max_health
	if _is_in_dungeon_run() and GameManager != null and GameManager.run_player_hp >= 0.0:
		current_health = clampf(GameManager.run_player_hp, 1.0, max_health)
	_sync_run_hp_if_dungeon()
	EventBus.player_health_changed.emit(current_health, max_health)
	var caster := get_node_or_null("PylonCaster")
	if caster != null and caster.has_method("get_current_element"):
		_loaded_pylon_element = int(caster.call("get_current_element"))
	if EventBus != null and not EventBus.pylon_element_changed.is_connected(_on_pylon_element_changed):
		EventBus.pylon_element_changed.connect(_on_pylon_element_changed)


func _on_pylon_element_changed(element: int) -> void:
	if _loaded_pylon_element != element:
		_loaded_pylon_element = element
		_elem_switch_pulse = 1.0
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.queue_redraw()
		if _cape_visual != null and is_instance_valid(_cape_visual):
			_cape_visual.queue_redraw()
		queue_redraw()


func get_loaded_pylon_element() -> int:
	return _loaded_pylon_element


func _get_loaded_element_palette(elem: int) -> Dictionary:
	match elem:
		ElementalComponent.Element.PYRO:
			return {
				"cloak": Color(0.80, 0.28, 0.18, 1.0),
				"hood_hi": Color(0.96, 0.50, 0.28, 1.0),
				"cape": Color(0.62, 0.19, 0.14, 1.0),
				"cape_hi": Color(0.86, 0.36, 0.22, 1.0),
				"accent": Color(1.0, 0.62, 0.24, 1.0),
				"eye": Color(1.0, 0.93, 0.68, 1.0),
			}
		ElementalComponent.Element.HYDRO:
			return {
				"cloak": Color(0.18, 0.44, 0.80, 1.0),
				"hood_hi": Color(0.32, 0.64, 0.96, 1.0),
				"cape": Color(0.13, 0.31, 0.62, 1.0),
				"cape_hi": Color(0.26, 0.54, 0.86, 1.0),
				"accent": Color(0.34, 0.78, 1.0, 1.0),
				"eye": Color(0.84, 0.96, 1.0, 1.0),
			}
		ElementalComponent.Element.CRYO:
			return {
				"cloak": Color(0.66, 0.86, 0.95, 1.0),
				"hood_hi": Color(0.88, 0.97, 1.0, 1.0),
				"cape": Color(0.48, 0.72, 0.86, 1.0),
				"cape_hi": Color(0.76, 0.93, 0.99, 1.0),
				"accent": Color(0.82, 0.97, 1.0, 1.0),
				"eye": Color(0.96, 0.99, 1.0, 1.0),
			}
		ElementalComponent.Element.DENDRO:
			return {
				"cloak": Color(0.24, 0.62, 0.32, 1.0),
				"hood_hi": Color(0.44, 0.82, 0.46, 1.0),
				"cape": Color(0.18, 0.48, 0.24, 1.0),
				"cape_hi": Color(0.34, 0.70, 0.36, 1.0),
				"accent": Color(0.56, 0.92, 0.42, 1.0),
				"eye": Color(0.92, 0.99, 0.76, 1.0),
			}
		_:
			return {
				"cloak": Color(0.30, 0.56, 0.80, 1.0),
				"hood_hi": Color(0.45, 0.70, 0.90, 1.0),
				"cape": Color(0.22, 0.42, 0.66, 1.0),
				"cape_hi": Color(0.32, 0.56, 0.78, 1.0),
				"accent": Color(0.88, 0.72, 0.36, 1.0),
				"eye": Color(0.96, 0.93, 0.84, 1.0),
			}


func _init_visual_buffers() -> void:
	_cape_local_scratch.resize(CAPE_NODE_COUNT)
	_cape_poly_scratch.resize(CAPE_NODE_COUNT * 2)
	_cape_outline_scratch.resize(CAPE_NODE_COUNT * 2 + 1)
	_reset_cape_nodes()
	_overheat_puffs.clear()
	for i in range(OVERHEAT_PUFF_SLOTS):
		_overheat_puffs.append({
			"offset": Vector2.ZERO,
			"age": 0.0,
			"life": 0.55,
			"radius": 4.2,
			"drift_x": 0.0,
			"active": false,
		})


func _reset_cape_nodes() -> void:
	_cape_nodes.clear()
	var back_dir := -_facing_dir.normalized() if _facing_dir.length_squared() > 0.001 else Vector2.LEFT
	var anchor := global_position + back_dir * 6.0
	for i in range(CAPE_NODE_COUNT):
		_cape_nodes.append(anchor + back_dir * (float(i) * CAPE_SEG_LENGTH))


func _ensure_body_visual() -> void:
	if _cape_visual == null or not is_instance_valid(_cape_visual):
		_cape_visual = get_node_or_null("CapeVisual") as Node2D
	if _cape_visual == null:
		_cape_visual = CapeVisualNode.new()
		_cape_visual.name = "CapeVisual"
		_cape_visual.show_behind_parent = true
		_cape_visual.z_index = -1
		add_child(_cape_visual)
	else:
		_cape_visual.show_behind_parent = true
		_cape_visual.z_index = -1

	if _body_visual == null or not is_instance_valid(_body_visual):
		_body_visual = get_node_or_null("BodyVisual") as Node2D
	if _body_visual == null:
		_body_visual = BodyVisualNode.new()
		_body_visual.name = "BodyVisual"
		_body_visual.show_behind_parent = true
		add_child(_body_visual)
	else:
		_body_visual.show_behind_parent = true

	if _body_visual.material is ShaderMaterial:
		_hit_flash_mat = _body_visual.material as ShaderMaterial
	else:
		_hit_flash_mat = ShaderMaterial.new()
		if ResourceLoader.exists(HIT_FLASH_SHADER_PATH):
			_hit_flash_mat.shader = load(HIT_FLASH_SHADER_PATH) as Shader
		_body_visual.material = _hit_flash_mat

	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("flash_amount", 0.0)
		_hit_flash_mat.set_shader_parameter("rim_electric", 0.0)


func _update_hit_flash_shader() -> void:
	if _hit_flash_mat != null:
		var amt := clampf(_hit_flash_timer / maxf(0.01, _hit_flash_max), 0.0, 1.0) if _hit_flash_timer > 0.0 else 0.0
		_hit_flash_mat.set_shader_parameter("flash_amount", amt)
		_hit_flash_mat.set_shader_parameter("rim_electric", 0.0)
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.queue_redraw()


func get_facing_dir() -> Vector2:
	return _facing_dir


func get_dash_cooldown_ratio() -> float:
	return clampf(_dash_cd_timer / maxf(0.01, dash_cooldown), 0.0, 1.0)


func set_aim_lock(locked: bool) -> void:
	_aim_locked = locked
	if locked:
		var max_aim_spd := move_speed * AIM_MOVE_SPEED_RATIO
		_move_vel = _move_vel.limit_length(max_aim_spd)
		velocity = velocity.limit_length(max_aim_spd)


func refund_dash_cooldown(seconds: float) -> void:
	if seconds > 0.0:
		_dash_cd_timer = maxf(0.0, _dash_cd_timer - seconds)


func is_effectively_invulnerable() -> bool:
	return is_invulnerable or _hit_invuln_timer > 0.0 or GameManager.god_mode


func take_damage(amount: float, source_pos: Vector2 = Vector2.ZERO) -> bool:
	if _is_dead or amount <= 0.0:
		return false
	if is_effectively_invulnerable() or _hit_invuln_timer > 0.0:
		return false

	current_health = maxf(0.0, current_health - amount)
	_hit_invuln_timer = hit_invuln_duration
	_hit_flash_timer = 0.18
	_hit_flash_max = 0.18
	_update_hit_flash_shader()

	var away := global_position - source_pos
	if away.length_squared() > 0.01:
		_knockback_vel = away.normalized() * 240.0

	_sync_run_hp_if_dungeon()
	EventBus.player_health_changed.emit(current_health, max_health)
	EventBus.camera_shake_requested.emit(6.5, 0.16)

	if current_health <= 0.0:
		_is_dead = true
		_visual_scale = Vector2.ONE
		_visual_stretch_rot = 0.0
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.scale = Vector2.ONE
			_body_visual.rotation = 0.0
		EventBus.player_died.emit()
	else:
		_visual_scale = Vector2(0.82, 1.22)
		_visual_stretch_rot = 0.0
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.scale = _visual_scale
			_body_visual.rotation = 0.0

	queue_redraw()
	return true


func heal(amount: float) -> void:
	if _is_dead or amount <= 0.0:
		return
	current_health = minf(max_health, current_health + amount)
	_sync_run_hp_if_dungeon()
	EventBus.player_health_changed.emit(current_health, max_health)
	queue_redraw()


func sync_run_hp() -> void:
	if GameManager != null:
		GameManager.run_player_hp = current_health


func _is_in_dungeon_run() -> bool:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return false
	return tree.current_scene.name == "DungeonRoom" or tree.current_scene.has_method("is_dungeon_room")


func _sync_run_hp_if_dungeon() -> void:
	if _is_in_dungeon_run() and GameManager != null:
		GameManager.run_player_hp = current_health


func _unhandled_input(event: InputEvent) -> void:
	if _is_dead:
		return
	if GameManager != null and (GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING):
		return
	if event.is_action_pressed("dash") and not event.is_echo():
		_dash_buffer_timer = dash_buffer_duration


func _physics_process(delta: float) -> void:
	if _dash_cd_timer > 0.0:
		_dash_cd_timer = maxf(0.0, _dash_cd_timer - delta)
	if _dash_buffer_timer > 0.0:
		_dash_buffer_timer = maxf(0.0, _dash_buffer_timer - delta)
	if _hit_invuln_timer > 0.0:
		_hit_invuln_timer = maxf(0.0, _hit_invuln_timer - delta)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
	if _overload_haste_timer > 0.0:
		_overload_haste_timer = maxf(0.0, _overload_haste_timer - delta)
	_elem_fx_time = wrapf(_elem_fx_time + delta, 0.0, TAU * 16.0)
	if _elem_switch_pulse > 0.0:
		_elem_switch_pulse = maxf(0.0, _elem_switch_pulse - delta / 0.24)
	_update_hit_flash_shader()
	if _knockback_vel.length_squared() > 1.0:
		_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, 960.0 * delta)
	else:
		_knockback_vel = Vector2.ZERO

	if _is_dead:
		_dash_buffer_timer = 0.0
		_dash_tail_timer = 0.0
		_move_vel = Vector2.ZERO
		_spine_ring_active = false
		_visual_scale = Vector2.ONE
		_visual_stretch_rot = 0.0
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.scale = Vector2.ONE
			_body_visual.rotation = 0.0
		velocity = Vector2.ZERO
		move_and_slide()
		_update_cape_and_spine_fx(delta)
		queue_redraw()
		return

	_visual_scale = _visual_scale.lerp(Vector2.ONE, 1.0 - exp(-18.0 * delta))
	if _visual_scale.distance_squared_to(Vector2.ONE) < 0.0002:
		_visual_scale = Vector2.ONE
		_visual_stretch_rot = 0.0

	var can_dash_now := (
		GameManager == null
		or (GameManager.current_state == GameManager.GameState.PLAYING and not GameManager.is_paused)
	)
	if not can_dash_now:
		_dash_buffer_timer = 0.0

	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if Input.is_action_just_pressed("dash") and can_dash_now:
		_dash_buffer_timer = dash_buffer_duration

	if _dash_buffer_timer > 0.0 and can_dash_now and _dash_cd_timer <= 0.0 and _dash_timer <= 0.0:
		if _aim_locked:
			var wind := get_node_or_null("WindSkillSystem")
			if wind != null and wind.has_method("cancel_aim_for_dash"):
				wind.call("cancel_aim_for_dash")
			else:
				set_aim_lock(false)
				if GameManager != null:
					GameManager.set_slow_motion(false)
		_dash_buffer_timer = 0.0
		var dash_target_dir := input_dir.normalized() if input_dir.length_squared() > 0.01 else _facing_dir
		_facing_dir = dash_target_dir
		_start_dash(dash_target_dir)

	if _aim_locked:
		if _dash_timer > 0.0:
			_dash_timer = 0.0
			is_invulnerable = false
		_dash_tail_timer = 0.0
		var max_aim_spd := move_speed * AIM_MOVE_SPEED_RATIO
		if input_dir.length_squared() > 0.01:
			var accel_step := (move_speed / maxf(0.001, move_accel_time)) * delta
			_move_vel = _move_vel.move_toward(input_dir.normalized() * max_aim_spd, accel_step)
		else:
			var decel_step := (move_speed / maxf(0.001, move_decel_time)) * delta
			_move_vel = _move_vel.move_toward(Vector2.ZERO, decel_step)
		velocity = _move_vel + _knockback_vel
		move_and_slide()
		_update_cape_and_spine_fx(delta)
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.scale = _visual_scale
			_body_visual.rotation = _visual_stretch_rot
			_body_visual.queue_redraw()
		queue_redraw()
		return

	var prev_dash_pos := global_position
	var check_graze_after_move := false
	var eff_move_speed := move_speed * (OVERLOAD_HASTE_MULT if _overload_haste_timer > 0.0 else 1.0)
	if _dash_timer > 0.0:
		check_graze_after_move = is_invulnerable and not _dash_overload_triggered
		_dash_timer -= delta
		velocity = _dash_dir * dash_speed
		if _dash_timer <= 0.0:
			is_invulnerable = false
			_dash_tail_timer = dash_tail_duration
			_move_vel = _dash_dir * eff_move_speed
	elif _dash_tail_timer > 0.0:
		_dash_tail_timer = maxf(0.0, _dash_tail_timer - delta)
		var tail_t := _dash_tail_timer / maxf(0.001, dash_tail_duration)
		var glide_spd := lerpf(eff_move_speed, dash_speed * 0.85, tail_t)
		var tail_dir := _dash_dir
		if input_dir.length_squared() > 0.01:
			var norm_in := input_dir.normalized()
			_facing_dir = norm_in
			tail_dir = _dash_dir.lerp(norm_in, 0.35 * (1.0 - tail_t)).normalized()
		_move_vel = tail_dir * eff_move_speed
		velocity = tail_dir * glide_spd + _knockback_vel
	else:
		if input_dir.length_squared() > 0.01:
			var d_target := input_dir.normalized()
			_facing_dir = d_target
			var accel_step := (eff_move_speed / maxf(0.001, move_accel_time)) * delta
			if _move_vel.length_squared() > 1.0:
				var cur_spd := _move_vel.length()
				var cur_dir := _move_vel / cur_spd
				var angle_diff := wrapf(d_target.angle() - cur_dir.angle(), -PI, PI)
				if absf(angle_diff) > deg_to_rad(115.0):
					var rev_step := (eff_move_speed / maxf(0.001, move_decel_time)) * 2.0 * delta
					_move_vel = _move_vel.move_toward(d_target * eff_move_speed, rev_step)
				else:
					var max_turn := turn_smooth_speed * delta
					var new_dir := d_target if absf(angle_diff) <= max_turn else Vector2.from_angle(cur_dir.angle() + signf(angle_diff) * max_turn)
					var next_spd := move_toward(cur_spd, eff_move_speed, accel_step)
					_move_vel = new_dir * next_spd
			else:
				_move_vel = d_target * minf(eff_move_speed, accel_step)
		else:
			var decel_step := (eff_move_speed / maxf(0.001, move_decel_time)) * delta
			_move_vel = _move_vel.move_toward(Vector2.ZERO, decel_step)
		velocity = _move_vel + _knockback_vel

	move_and_slide()
	if check_graze_after_move and not _dash_overload_triggered:
		_check_phase_overload_graze(prev_dash_pos, global_position)
	_update_cape_and_spine_fx(delta)

	var final_scale := _visual_scale
	if _dash_timer <= 0.0 and input_dir.length_squared() > 0.01:
		_move_breath_phase += delta * 8.0
		var breath := sin(_move_breath_phase) * 0.04
		final_scale = Vector2(_visual_scale.x * (1.0 + breath), _visual_scale.y * (1.0 - breath))
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.scale = final_scale
		_body_visual.rotation = 0.0 if _visual_scale.distance_squared_to(Vector2.ONE) < 0.0002 else _visual_stretch_rot
		_body_visual.queue_redraw()

	queue_redraw()


func _start_dash(dir: Vector2) -> void:
	_dash_dir = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	_dash_timer = dash_duration
	_dash_tail_timer = 0.0
	_dash_cd_timer = dash_cooldown
	_dash_overload_triggered = false
	is_invulnerable = true
	_visual_scale = Vector2(1.30, 0.75)
	_visual_stretch_rot = _dash_dir.angle()
	EventBus.player_dashed.emit(global_position, _dash_dir)


func _check_phase_overload_graze(seg_a: Vector2 = global_position, seg_b: Vector2 = global_position) -> void:
	var seg_mid := (seg_a + seg_b) * 0.5
	var seg_half_len := seg_a.distance_to(seg_b) * 0.5
	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("enemy_projectiles"):
			if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if not bool(node.get("_active")) or bool(node.get("_done")):
				continue
			var proj := node as Node2D
			if proj == null:
				continue
			var proj_r := maxf(0.0, float(node.get("hit_radius")))
			var thresh := GRAZE_RADIUS + proj_r
			var closest := Geometry2D.get_closest_point_to_segment(proj.global_position, seg_a, seg_b)
			if closest.distance_squared_to(proj.global_position) <= thresh * thresh:
				_trigger_phase_overload()
				return

	if EnemySpatialGrid != null:
		var query_r := GRAZE_RADIUS + seg_half_len + EnemySpatialGrid.get_max_hit_radius()
		var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var count: int = EnemySpatialGrid.query_radius_into(seg_mid, query_r, query_buf)
		var grazed := false
		for i in range(count):
			var enemy := query_buf[i]
			if enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
				continue
			var is_charging_charger := (enemy is ChargerEnemy and bool(enemy.get("is_charging")))
			var is_intercepting_cutter := (enemy is CutterEnemy and bool(enemy.get("is_intercepting")))
			if not is_charging_charger and not is_intercepting_cutter:
				continue
			var e_r := maxf(0.0, float(enemy.get("hit_radius")))
			var thresh := GRAZE_RADIUS + e_r
			var closest := Geometry2D.get_closest_point_to_segment(enemy.global_position, seg_a, seg_b)
			if closest.distance_squared_to(enemy.global_position) <= thresh * thresh:
				grazed = true
				break
		EnemySpatialGrid.release_query_buffer(query_buf)
		if grazed:
			_trigger_phase_overload()


func _trigger_phase_overload() -> void:
	if _dash_overload_triggered:
		return
	_dash_overload_triggered = true
	refund_dash_cooldown(dash_cooldown * 0.40)
	_overload_haste_timer = OVERLOAD_HASTE_DURATION
	if GameManager != null:
		EventBus.impact_hitstop_requested.emit(
			global_position,
			GameManager.ImpactTier.LIGHT,
			Color(0.55, 0.94, 1.0, 1.0),
			72.0,
			_dash_dir
		)
	if VFXManager != null and VFXManager.has_method("spawn_burst_ring"):
		VFXManager.spawn_burst_ring(global_position, 16.0, 56.0, Color(0.55, 0.95, 1.0, 0.92), 0.24, 1.0, 8, false)
	EventBus.phase_overload_triggered.emit(global_position, _dash_dir)


func _update_cape_and_spine_fx(delta: float) -> void:
	if _cape_nodes.size() != CAPE_NODE_COUNT:
		_reset_cape_nodes()
	var back_dir := -_facing_dir.normalized() if _facing_dir.length_squared() > 0.001 else Vector2.LEFT
	var anchor := global_position + back_dir * 6.0
	if _cape_nodes[0].distance_squared_to(anchor) > 2500.0:
		_reset_cape_nodes()
	else:
		_cape_nodes[0] = anchor
		var moving := velocity.length_squared() > 400.0
		var back_bias := clampf(delta * (5.2 if moving else 12.0), 0.0, 1.0)
		var facing_side := Vector2(-_facing_dir.y, _facing_dir.x)
		_cape_flutter_phase = wrapf(_cape_flutter_phase + delta * (11.0 if moving else 4.2), 0.0, TAU)
		for i in range(1, CAPE_NODE_COUNT):
			var prev := _cape_nodes[i - 1]
			var cur := _cape_nodes[i]
			var seg_dir := cur - prev
			if seg_dir.length_squared() < 0.001:
				seg_dir = back_dir
			else:
				seg_dir = seg_dir.normalized()
			if seg_dir.dot(_facing_dir) > 0.12:
				var side_sign := 1.0 if seg_dir.dot(facing_side) >= 0.0 else -1.0
				var wrap_dir := (back_dir + facing_side * (side_sign * 0.60)).normalized()
				seg_dir = seg_dir.lerp(wrap_dir, clampf(delta * 18.0, 0.0, 1.0)).normalized()
			else:
				seg_dir = seg_dir.lerp(back_dir, back_bias).normalized()
			var perp := Vector2(-seg_dir.y, seg_dir.x)
			var flutter_amp := (1.35 + float(i) * 0.45) if moving else (0.55 + float(i) * 0.18)
			var flutter := perp * (sin(_cape_flutter_phase - float(i) * 1.1) * flutter_amp * delta * 12.0)
			var target := prev + seg_dir * CAPE_SEG_LENGTH + flutter
			cur = cur.lerp(target, 1.0 - exp(-22.0 * delta))
			var diff := cur - prev
			if diff.length_squared() > 0.0001:
				cur = prev + diff.normalized() * CAPE_SEG_LENGTH
			_cape_nodes[i] = cur
	if _cape_visual != null and is_instance_valid(_cape_visual):
		_cape_visual.queue_redraw()

	if _cached_rope == null or not is_instance_valid(_cached_rope):
		_cached_rope = get_node_or_null("ArcRopeSystem")
	var rope := _cached_rope
	var emitting := (rope != null and bool(rope.get("is_emitting")))
	var overheated := (rope != null and rope.has_method("is_overheated") and bool(rope.call("is_overheated")))

	if emitting:
		_spine_ring_active = true
		var fill := 0.0
		if rope.has_method("get_cached_rope_length"):
			var cached_len := float(rope.call("get_cached_rope_length"))
			var max_len := float(rope.call("get_effective_max_rope_length")) if rope.has_method("get_effective_max_rope_length") else 1200.0
			fill = clampf(cached_len / maxf(1.0, max_len), 0.0, 1.0)
		else:
			var nodes_var: Variant = rope.get("arc_nodes")
			if nodes_var is Array:
				var max_n := float(rope.call("get_effective_max_nodes")) if rope.has_method("get_effective_max_nodes") else 30.0
				fill = clampf(float((nodes_var as Array).size()) / maxf(1.0, max_n), 0.0, 1.0)
		_spine_ring_fill = fill
		_spine_ring_angle = wrapf(_spine_ring_angle + delta * (3.8 + 3.4 * fill), 0.0, TAU)
	else:
		_spine_ring_active = false
		_spine_ring_fill = 0.0

	if _overheat_puffs.size() != OVERHEAT_PUFF_SLOTS:
		_init_visual_buffers()
	for i in range(OVERHEAT_PUFF_SLOTS):
		var puff: Dictionary = _overheat_puffs[i]
		var active := bool(puff["active"])
		if overheated and not active:
			puff["active"] = true
			puff["age"] = -float(i) * 0.16
			puff["life"] = 0.54
			puff["radius"] = 3.8 + float(i % 2) * 0.8
			puff["drift_x"] = (float(i) - 1.0) * 10.0
			puff["offset"] = back_dir * 4.0 + Vector2((float(i) - 1.0) * 3.0, -5.0)
		elif bool(puff["active"]):
			var age := float(puff["age"]) + delta
			var life := float(puff["life"])
			if age >= life:
				if overheated:
					puff["age"] = 0.0
					puff["life"] = 0.54
					puff["radius"] = randf_range(3.6, 5.2)
					puff["drift_x"] = randf_range(-14.0, 14.0)
					puff["offset"] = back_dir * 4.0 + Vector2(randf_range(-4.5, 4.5), -5.0)
				else:
					puff["active"] = false
			else:
				puff["age"] = age
				if age >= 0.0:
					var off: Vector2 = puff["offset"]
					puff["offset"] = off + Vector2(float(puff["drift_x"]) * delta, -28.0 * delta)


func _draw_cape(canvas: Node2D) -> void:
	if not is_inside_tree() or not canvas.is_inside_tree() or _cape_nodes.size() != CAPE_NODE_COUNT:
		return
	var a := 0.65 if (_hit_invuln_timer > 0.0 and int(_hit_invuln_timer * 18.0) % 2 == 0) else 1.0
	if is_effectively_invulnerable() and _hit_invuln_timer <= 0.0:
		a = 0.92
	var ink_col := Color(0.07, 0.06, 0.09, a)
	var pal := _get_loaded_element_palette(_loaded_pylon_element)
	var base_cape: Color = pal["cape"]
	var base_cape_hi: Color = pal["cape_hi"]
	var base_accent: Color = pal["accent"]
	var dash_invuln := (is_effectively_invulnerable() and _hit_invuln_timer <= 0.0)
	var cape_col := base_cape.lerp(Color(0.82, 0.94, 1.0, 1.0), 0.42) if dash_invuln else base_cape
	cape_col.a = a
	var cape_hi := base_cape_hi
	cape_hi.a = a * 0.82
	var gold_hem := Color(0.86, 0.70, 0.36, 1.0).lerp(base_accent, 0.35)
	gold_hem.a = a * 0.92

	if _cape_local_scratch.size() != CAPE_NODE_COUNT:
		_cape_local_scratch.resize(CAPE_NODE_COUNT)
	if _cape_poly_scratch.size() != CAPE_NODE_COUNT * 2:
		_cape_poly_scratch.resize(CAPE_NODE_COUNT * 2)
	if _cape_outline_scratch.size() != CAPE_NODE_COUNT * 2 + 1:
		_cape_outline_scratch.resize(CAPE_NODE_COUNT * 2 + 1)

	for i in range(CAPE_NODE_COUNT):
		_cape_local_scratch[i] = canvas.to_local(_cape_nodes[i])

	var back_fallback := -_facing_dir.normalized() if _facing_dir.length_squared() > 0.001 else Vector2.LEFT
	for i in range(CAPE_NODE_COUNT):
		var tangent := Vector2.ZERO
		if i == 0:
			tangent = _cape_local_scratch[1] - _cape_local_scratch[0]
		elif i == CAPE_NODE_COUNT - 1:
			tangent = _cape_local_scratch[i] - _cape_local_scratch[i - 1]
		else:
			tangent = _cape_local_scratch[i + 1] - _cape_local_scratch[i - 1]
		var dir := tangent.normalized() if tangent.length_squared() > 0.0001 else back_fallback
		var perp := Vector2(-dir.y, dir.x)
		var hw := CAPE_HALF_WIDTHS[i]
		_cape_poly_scratch[i] = _cape_local_scratch[i] + perp * hw
		_cape_poly_scratch[CAPE_NODE_COUNT * 2 - 1 - i] = _cape_local_scratch[i] - perp * hw

	for i in range(CAPE_NODE_COUNT * 2):
		_cape_outline_scratch[i] = _cape_poly_scratch[i]
	_cape_outline_scratch[CAPE_NODE_COUNT * 2] = _cape_poly_scratch[0]

	canvas.draw_colored_polygon(_cape_poly_scratch, cape_col)
	canvas.draw_polyline(_cape_local_scratch, cape_hi, 2.0, true)
	# 尾端古铜金滚边装饰
	var tail_l := _cape_poly_scratch[CAPE_NODE_COUNT - 2].lerp(_cape_poly_scratch[CAPE_NODE_COUNT - 1], 0.55)
	var tail_r := _cape_poly_scratch[CAPE_NODE_COUNT + 1].lerp(_cape_poly_scratch[CAPE_NODE_COUNT], 0.55)
	canvas.draw_line(tail_l, tail_r, gold_hem, 1.8, true)
	canvas.draw_polyline(_cape_outline_scratch, ink_col, 2.2, true)


func _draw_body(canvas: Node2D = self) -> void:
	var comp_rot := -canvas.rotation
	# 1. 椭圆落地投影 + 轻量暖金主角定位脚环（确保高密度特效中 0.05s 锁定自身脚底位置）
	canvas.draw_set_transform(Vector2(0.0, 11.0).rotated(comp_rot), comp_rot, Vector2(1.0, 0.52))
	canvas.draw_circle(Vector2.ZERO, 13.0, Color(0.03, 0.02, 0.04, 0.36))
	canvas.draw_arc(Vector2.ZERO, 15.6, 0.0, TAU, 24, Color(1.0, 0.95, 0.78, 0.40), 1.4)
	canvas.draw_set_transform(Vector2.ZERO)

	# 2. 俯视角地牢小骑士 / 奥术旅者（深墨描边 + 圆润斗篷 + 古铜肩饰 + 面罩双眼 + 方向三角）
	var local_facing := _facing_dir.rotated(comp_rot)
	var angle := local_facing.angle()
	var a := 0.65 if (_hit_invuln_timer > 0.0 and int(_hit_invuln_timer * 18.0) % 2 == 0) else 1.0
	if is_effectively_invulnerable() and _hit_invuln_timer <= 0.0:
		a = 0.92
	var ink_col := Color(0.07, 0.06, 0.09, a)
	var pal := _get_loaded_element_palette(_loaded_pylon_element)
	var base_cloak: Color = pal["cloak"]
	var base_hood_hi: Color = pal["hood_hi"]
	var base_accent: Color = pal["accent"]
	var base_eye: Color = pal["eye"]
	var dash_invuln := (is_effectively_invulnerable() and _hit_invuln_timer <= 0.0)
	var cloak_col := base_cloak.lerp(Color(0.88, 0.96, 1.0, 1.0), 0.45) if dash_invuln else base_cloak
	cloak_col.a = a
	var hood_hi := base_hood_hi
	hood_hi.a = a
	var gold_col := Color(0.88, 0.72, 0.36, a)
	var elem_tip_col := base_accent.lerp(gold_col, 0.30)
	elem_tip_col.a = a

	# 斗篷主体圆身、深墨描边与外层暖白微护边（高对比主角轮廓锚点，压制一切地面与爆发特效）
	canvas.draw_arc(Vector2.ZERO, 14.8, 0.0, TAU, 28, Color(1.0, 0.96, 0.84, 0.78 * a), 1.5)
	canvas.draw_circle(Vector2.ZERO, 13.0, cloak_col)
	canvas.draw_arc(Vector2(0.0, -2.5).rotated(comp_rot), 8.5, PI * 1.1 + comp_rot, PI * 1.9 + comp_rot, 12, hood_hi, 3.0)
	canvas.draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 24, ink_col, 2.4)

	# 古铜金肩饰边
	var side := Vector2(-local_facing.y, local_facing.x)
	canvas.draw_circle(side * 9.5 - local_facing * 2.0, 3.2, gold_col)
	canvas.draw_circle(-side * 9.5 - local_facing * 2.0, 3.2, gold_col)

	# 朝向面罩与元气骑士风暖白双眼
	var visor_center := local_facing * 4.5
	var visor_pts := PackedVector2Array([
		visor_center + Vector2(3.8, -6.2).rotated(angle),
		visor_center + Vector2(3.8, 6.2).rotated(angle),
		visor_center + Vector2(-2.6, 5.2).rotated(angle),
		visor_center + Vector2(-2.6, -5.2).rotated(angle),
	])
	canvas.draw_colored_polygon(visor_pts, Color(0.11, 0.10, 0.14, a))
	var eye_col := base_eye
	eye_col.a = a
	canvas.draw_circle(visor_center + Vector2(0.8, -2.6).rotated(angle), 1.6, eye_col)
	canvas.draw_circle(visor_center + Vector2(0.8, 2.6).rotated(angle), 1.6, eye_col)

	# 前方精致三角指向标（染入当前装填元素色，抬眼即可确认元素与朝向）
	var tip_pts := PackedVector2Array([
		Vector2(18.5, 0.0).rotated(angle),
		Vector2(13.0, 3.8).rotated(angle),
		Vector2(13.0, -3.8).rotated(angle),
	])
	canvas.draw_colored_polygon(tip_pts, elem_tip_col)
	canvas.draw_polyline(PackedVector2Array([tip_pts[0], tip_pts[1], tip_pts[2], tip_pts[0]]), ink_col, 1.5)


func _draw() -> void:
	# 0. 当前装填元素桩对应的轻量角色环身特效（火苗火星 / 水波水珠 / 冰晶菱片 / 草叶孢子）
	if not _is_dead:
		_draw_loaded_element_aura()

	# 拖线时后领/雷绳接出点旋转奥术导电环（随线长占比由电光紫渐变为白金琥珀 + 深墨外框，不压盖头盔）
	if _spine_ring_active:
		var spine_pos := -_facing_dir * 11.5
		var ring_col := Color(0.72, 0.40, 1.0, 0.94).lerp(Color(1.0, 0.86, 0.36, 0.98), _spine_ring_fill)
		var ring_ink := Color(0.07, 0.06, 0.09, 0.94)
		var ring_r := 6.2
		draw_arc(spine_pos, ring_r, 0.0, TAU, 20, ring_ink, 2.8)
		draw_arc(spine_pos, ring_r, _spine_ring_angle, _spine_ring_angle + PI * 0.65, 10, ring_col, 1.8)
		draw_arc(spine_pos, ring_r, _spine_ring_angle + PI, _spine_ring_angle + PI * 1.65, 10, ring_col, 1.8)
		var n0 := spine_pos + Vector2.from_angle(_spine_ring_angle) * ring_r
		var n1 := spine_pos + Vector2.from_angle(_spine_ring_angle + PI) * ring_r
		draw_circle(n0, 2.0, ring_ink)
		draw_circle(n0, 1.2, ring_col)
		draw_circle(n1, 2.0, ring_ink)
		draw_circle(n1, 1.2, ring_col)

	# 断线过热 3 槽位哑光灰黑短路小烟泡（深墨外框）
	for puff in _overheat_puffs:
		if not bool(puff["active"]):
			continue
		var age := float(puff["age"])
		if age < 0.0:
			continue
		var t := clampf(age / maxf(0.01, float(puff["life"])), 0.0, 1.0)
		var alpha := sin(t * PI) * 0.88
		if alpha <= 0.02:
			continue
		var r := lerpf(float(puff["radius"]) * 0.72, float(puff["radius"]) * 1.35, t)
		var pos: Vector2 = puff["offset"]
		draw_circle(pos, r + 1.4, Color(0.07, 0.06, 0.09, alpha))
		draw_circle(pos, r, Color(0.24, 0.22, 0.27, alpha))

	# 相位过载疾速提示环
	if _overload_haste_timer > 0.0:
		var haste_a := clampf(_overload_haste_timer, 0.0, 1.0) * 0.52
		draw_arc(Vector2.ZERO, 18.0, 0.0, TAU, 24, Color(0.55, 0.94, 1.0, haste_a), 1.6)

	# 受伤无敌保护环
	if _hit_invuln_timer > 0.0:
		draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 24, Color(0.90, 0.38, 0.38, 0.58), 1.6)

	# 冲刺冷却环
	if _dash_cd_timer > 0.0:
		var ratio := 1.0 - (_dash_cd_timer / dash_cooldown)
		draw_arc(Vector2.ZERO, 24.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color(0.90, 0.76, 0.44, 0.58), 1.8)


func _draw_loaded_element_aura() -> void:
	var pal := _get_loaded_element_palette(_loaded_pylon_element)
	var accent: Color = pal["accent"]
	var ink := Color(0.07, 0.06, 0.09, 0.85)
	var t := _elem_fx_time

	# 切元素瞬间轻量扩散环，无需低头看 HUD 即可确认切换成功
	if _elem_switch_pulse > 0.01:
		var p := 1.0 - _elem_switch_pulse
		var pulse_r := lerpf(13.0, 26.0, p)
		var pulse_a := _elem_switch_pulse * 0.75
		draw_arc(Vector2.ZERO, pulse_r, 0.0, TAU, 24, Color(accent.r, accent.g, accent.b, pulse_a), 2.0, true)

	match _loaded_pylon_element:
		ElementalComponent.Element.PYRO:
			# 3 颗缓慢上飘的小火星（火元素辨识）
			for i in range(3):
				var phase := fmod(t * 1.15 + float(i) * 0.333, 1.0)
				var alpha := sin(phase * PI) * 0.90
				if alpha <= 0.04:
					continue
				var base_x := (float(i) - 1.0) * 11.5 + sin(t * 4.0 + float(i) * 2.1) * 3.2
				var base_y := lerpf(9.0, -19.0, phase)
				var r := lerpf(2.5, 1.2, phase)
				var pos := Vector2(base_x, base_y)
				var spark := PackedVector2Array([
					pos + Vector2(0.0, -r * 1.35),
					pos + Vector2(r * 0.85, 0.0),
					pos + Vector2(0.0, r * 1.05),
					pos + Vector2(-r * 0.85, 0.0),
				])
				var spark_loop := PackedVector2Array([spark[0], spark[1], spark[2], spark[3], spark[0]])
				draw_colored_polygon(spark, Color(accent.r, accent.g, accent.b, alpha))
				draw_polyline(spark_loop, Color(ink.r, ink.g, ink.b, alpha * 0.85), 1.1, true)
		ElementalComponent.Element.HYDRO:
			# 脚下柔和环状水波 + 2 颗绕身小水珠（深海蓝水元素辨识）
			var ripple_phase := fmod(t * 0.9, 1.0)
			var ripple_r := lerpf(14.5, 19.5, ripple_phase)
			var ripple_a := sin(ripple_phase * PI) * 0.42
			draw_arc(Vector2(0.0, 2.0), ripple_r, 0.0, TAU, 24, Color(accent.r, accent.g, accent.b, ripple_a), 1.4, true)
			for i in range(2):
				var ang := t * 2.1 + float(i) * PI
				var pos := Vector2.from_angle(ang) * 16.5 + Vector2(0.0, sin(t * 3.0 + float(i)) * 1.5)
				draw_circle(pos, 2.9, Color(ink.r, ink.g, ink.b, 0.82))
				draw_circle(pos, 2.0, Color(accent.r, accent.g, accent.b, 0.90))
				draw_circle(pos + Vector2(-0.5, -0.5), 0.7, Color(0.95, 0.99, 1.0, 0.92))
		ElementalComponent.Element.CRYO:
			# 3 枚绕身慢转的四芒冰晶碎片（银白冰蓝 + 棱角晶形，与水元素一眼区分）
			for i in range(3):
				var ang := -t * 1.45 + float(i) * (TAU / 3.0)
				var pos := Vector2.from_angle(ang) * 17.5
				var r := 3.1
				var crystal := PackedVector2Array([
					pos + Vector2(0.0, -r),
					pos + Vector2(r * 0.72, 0.0),
					pos + Vector2(0.0, r),
					pos + Vector2(-r * 0.72, 0.0),
				])
				var cry_loop := PackedVector2Array([crystal[0], crystal[1], crystal[2], crystal[3], crystal[0]])
				draw_colored_polygon(crystal, Color(0.90, 0.98, 1.0, 0.92))
				draw_polyline(cry_loop, ink, 1.3, true)
		ElementalComponent.Element.DENDRO:
			# 3 枚轻盈摇曳的翠绿叶片/孢子（草元素辨识）
			for i in range(3):
				var ang := t * 1.55 + float(i) * (TAU / 3.0)
				var bob := sin(t * 3.2 + float(i) * 1.9) * 2.4
				var pos := Vector2.from_angle(ang) * 17.0 + Vector2(0.0, bob)
				var leaf_rot := ang + PI * 0.45
				var leaf := PackedVector2Array([
					pos + Vector2(3.6, 0.0).rotated(leaf_rot),
					pos + Vector2(0.0, 1.9).rotated(leaf_rot),
					pos + Vector2(-2.6, 0.0).rotated(leaf_rot),
					pos + Vector2(0.0, -1.9).rotated(leaf_rot),
				])
				var leaf_loop := PackedVector2Array([leaf[0], leaf[1], leaf[2], leaf[3], leaf[0]])
				draw_colored_polygon(leaf, Color(accent.r, accent.g, accent.b, 0.92))
				draw_polyline(leaf_loop, ink, 1.2, true)
