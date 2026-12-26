class_name BaseEnemy
extends CharacterBody2D
## 敌人通用基类：封装 EnemyData 配置应用、ObjectPool 生命周期、组件重置、接触伤害与元素光环/血条绘制。

const HIT_FLASH_SHADER: Shader = preload("res://shaders/hit_flash.gdshader")
const SHADOW_COLOR: Color = Color(0.03, 0.02, 0.04, 0.36)
const QUICKEN_DOT_COLOR: Color = Color(0.42, 0.96, 0.36, 0.98)
const ICE_FILL_COLOR: Color = Color(0.76, 0.95, 1.0, 0.34)
const ICE_HIGHLIGHT_A: Color = Color(0.98, 1.0, 1.0, 0.88)
const ICE_HIGHLIGHT_B: Color = Color(0.88, 0.98, 1.0, 0.68)
const ICE_OUTLINE_DARK: Color = Color(0.07, 0.06, 0.09, 0.90)
const ICE_OUTLINE_LIGHT: Color = Color(0.84, 0.97, 1.0, 0.96)
const FLAME_OUTER_COLOR: Color = Color(1.0, 0.32, 0.14, 0.96)
const FLAME_CORE_COLOR: Color = Color(1.0, 0.90, 0.40, 0.98)
const FLAME_INK_COLOR: Color = Color(0.07, 0.06, 0.09, 0.96)
const BADGE_BG_COLOR: Color = Color(0.07, 0.06, 0.09, 0.92)
const HP_BG_COLOR: Color = Color(0.08, 0.07, 0.10, 0.92)
const HP_BORDER_COLOR: Color = Color(0.03, 0.02, 0.04, 1.0)


class BodyVisualNode extends Node2D:
	func _draw() -> void:
		var p := get_parent() as BaseEnemy
		if p != null:
			p._draw_body(self)


@export var enemy_data: EnemyData

var enemy_id: String = "base"
var display_name: String = "Enemy"
var move_speed: float = 78.0
var hit_radius: float = 18.0
var contact_damage: float = 12.0
var knockback_resistance: float = 0.0
var body_color: Color = Color(0.88, 0.26, 0.34, 0.95)
var outline_color: Color = Color(0.07, 0.06, 0.09, 1.0)
var score_value: int = 100
var is_boss: bool = false
var is_dummy: bool = false

var health_comp: HealthComponent
var icd_tracker: IcdTracker
var elemental_comp: ElementalComponent
var state_machine: StateMachine
var collision_shape: CollisionShape2D

var _target_player: Node2D = null
var _hit_flash_timer: float = 0.0
var _hit_flash_max: float = 0.14
var _knockback_vel: Vector2 = Vector2.ZERO
var _contact_cd_timer: float = 0.0
var _electro_stun_timer: float = 0.0
var _is_dying: bool = false
var _initialized_signals: bool = false
var _grid_registered: bool = false
var _facing_angle: float = -PI * 0.5
var _body_visual: Node2D = null
var _hit_flash_mat: ShaderMaterial = null
var _spawn_bounce_tween: Tween = null
var _visual_scale: Vector2 = Vector2.ONE
var _breath_phase: float = randf() * TAU
var _last_flash_amount: float = -1.0
var _last_rim_electric: float = -1.0
var _last_impact_frame: float = -1.0
var _shudder_timer: float = 0.0
var _shudder_duration: float = 0.0
var _shudder_amp: float = 0.0
var _shudder_dir: Vector2 = Vector2.RIGHT
var _shudder_phase: float = 0.0
var _impact_frame_timer: float = 0.0
var _impact_frame_max: float = 0.034
var _last_overlay_sig: int = -1
var _last_body_sig: int = -1
var _last_body_facing: float = NAN
var _overlay_dirty: bool = false

var _dot_colors_scratch: PackedColorArray = PackedColorArray()
var _badge_elems_scratch: PackedInt32Array = PackedInt32Array()
var _ice_pts_scratch: PackedVector2Array = PackedVector2Array()
var _ice_loop_scratch: PackedVector2Array = PackedVector2Array()
var _flame_pts_scratch: PackedVector2Array = PackedVector2Array()
var _flame_core_scratch: PackedVector2Array = PackedVector2Array()
var _flame_loop_scratch: PackedVector2Array = PackedVector2Array()
var _arc_pts_scratch: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	_dot_colors_scratch.resize(ElementalComponent.ELEMENT_COUNT + 1)
	_badge_elems_scratch.resize(ElementalComponent.ELEMENT_COUNT + 2)
	_ice_pts_scratch.resize(7)
	_ice_loop_scratch.resize(8)
	_flame_pts_scratch.resize(3)
	_flame_core_scratch.resize(3)
	_flame_loop_scratch.resize(4)
	_arc_pts_scratch.resize(4)


func _ready() -> void:
	z_index = 6
	collision_layer = 4
	collision_mask = 1
	add_to_group("enemies")
	set_notify_transform(true)
	_ensure_components()
	_connect_component_signals()
	setup(enemy_data)
	set_process(false)
	if not has_meta("_pool_prewarming") and process_mode != Node.PROCESS_MODE_DISABLED and not _is_dying:
		if EnemySpatialGrid != null:
			EnemySpatialGrid.register_enemy(self)
		_grid_registered = true


func _exit_tree() -> void:
	_grid_registered = false
	if EnemySpatialGrid != null:
		EnemySpatialGrid.unregister_enemy(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		if _grid_registered and not _is_dying and process_mode != Node.PROCESS_MODE_DISABLED and EnemySpatialGrid != null:
			EnemySpatialGrid.update_enemy_position(self)


func _ensure_components() -> void:
	if health_comp == null:
		health_comp = get_node_or_null("HealthComponent") as HealthComponent
	if icd_tracker == null:
		icd_tracker = get_node_or_null("IcdTracker") as IcdTracker
	if elemental_comp == null:
		elemental_comp = get_node_or_null("ElementalComponent") as ElementalComponent
	if state_machine == null:
		state_machine = get_node_or_null("StateMachine") as StateMachine
	if collision_shape == null:
		collision_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	_ensure_body_visual()


func _ensure_body_visual() -> void:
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
		_hit_flash_mat.shader = HIT_FLASH_SHADER
		_body_visual.material = _hit_flash_mat

	if _hit_flash_mat != null:
		_last_flash_amount = -1.0
		_last_rim_electric = -1.0
		_last_impact_frame = -1.0
		_hit_flash_mat.set_shader_parameter("flash_amount", 0.0)
		_hit_flash_mat.set_shader_parameter("rim_electric", 0.0)
		_hit_flash_mat.set_shader_parameter("impact_frame", 0.0)
		_last_flash_amount = 0.0
		_last_rim_electric = 0.0
		_last_impact_frame = 0.0


func _reset_impact_shudder() -> void:
	_shudder_timer = 0.0
	_shudder_duration = 0.0
	_shudder_amp = 0.0
	_shudder_dir = Vector2.RIGHT
	_shudder_phase = 0.0
	_impact_frame_timer = 0.0
	_impact_frame_max = 0.034
	_last_impact_frame = -1.0
	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("impact_frame", 0.0)
		_last_impact_frame = 0.0
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.position = Vector2.ZERO
	set_process(false)


func _reset_hit_flash_visuals() -> void:
	_hit_flash_timer = 0.0
	_hit_flash_max = 0.14
	_last_flash_amount = -1.0
	_last_rim_electric = -1.0
	_reset_impact_shudder()
	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("flash_amount", 0.0)
		_hit_flash_mat.set_shader_parameter("rim_electric", 0.0)
		_hit_flash_mat.set_shader_parameter("impact_frame", 0.0)
		_last_flash_amount = 0.0
		_last_rim_electric = 0.0
		_last_impact_frame = 0.0
	_last_body_sig = -1
	_last_body_facing = NAN
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.position = Vector2.ZERO
		_body_visual.queue_redraw()


func apply_impact_shudder(
	epicenter: Vector2,
	intensity: float,
	duration: float,
	accent_color: Color = Color(1.0, 0.86, 0.42, 1.0),
	with_impact_frame: bool = false
) -> void:
	if _is_dying or process_mode == Node.PROCESS_MODE_DISABLED:
		return
	var diff := global_position - epicenter
	var dir := diff.normalized() if diff.length_squared() > 0.01 else Vector2.RIGHT
	_shudder_dir = dir
	_shudder_amp = maxf(_shudder_amp, clampf(intensity, 2.0, 12.0))
	var clamped_dur := clampf(duration, 0.03, 0.18)
	_shudder_duration = maxf(_shudder_duration, clamped_dur)
	_shudder_timer = maxf(_shudder_timer, clamped_dur)
	trigger_squash_stretch(Vector2(1.28, 0.74))
	if with_impact_frame:
		_impact_frame_max = 0.034
		_impact_frame_timer = 0.034
		if _hit_flash_mat != null:
			_hit_flash_mat.set_shader_parameter("impact_tint", accent_color)
			_hit_flash_mat.set_shader_parameter("impact_frame", 1.0)
			_last_impact_frame = 1.0
		_update_body_redraw_if_needed(true)
	set_process(true)


func _process(delta: float) -> void:
	if _is_dying:
		_reset_impact_shudder()
		return
	if GameManager != null and (GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING):
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.position = Vector2.ZERO
		return

	var unscaled_dt := clampf(delta / maxf(Engine.time_scale, 0.02), 0.0, 0.05)
	if unscaled_dt <= 0.0:
		return

	if _shudder_timer > 0.0:
		_shudder_timer = maxf(0.0, _shudder_timer - unscaled_dt)
		_shudder_phase += unscaled_dt * 115.0
		var decay := clampf(_shudder_timer / maxf(0.001, _shudder_duration), 0.0, 1.0)
		var perp := Vector2(-_shudder_dir.y, _shudder_dir.x)
		var axial := sin(_shudder_phase) * _shudder_amp * decay
		var lateral := cos(_shudder_phase * 1.43) * _shudder_amp * 0.35 * decay
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.position = _shudder_dir * axial + perp * lateral
		if _shudder_timer <= 0.0:
			_shudder_amp = 0.0
			_shudder_duration = 0.0
			if _body_visual != null and is_instance_valid(_body_visual):
				_body_visual.position = Vector2.ZERO

	if _impact_frame_timer > 0.0:
		_impact_frame_timer = maxf(0.0, _impact_frame_timer - unscaled_dt)
		var imp := clampf(_impact_frame_timer / maxf(0.001, _impact_frame_max), 0.0, 1.0) if _impact_frame_timer > 0.0 else 0.0
		if _hit_flash_mat != null and absf(imp - _last_impact_frame) > 0.001:
			_hit_flash_mat.set_shader_parameter("impact_frame", imp)
			_last_impact_frame = imp
			_update_body_redraw_if_needed(true)

	if _shudder_timer <= 0.0 and _impact_frame_timer <= 0.0:
		_shudder_amp = 0.0
		_shudder_duration = 0.0
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.position = Vector2.ZERO
		if _hit_flash_mat != null and _last_impact_frame != 0.0:
			_hit_flash_mat.set_shader_parameter("impact_frame", 0.0)
			_last_impact_frame = 0.0
			_update_body_redraw_if_needed(true)
		set_process(false)


func _kill_spawn_bounce_tween() -> void:
	if _spawn_bounce_tween != null and is_instance_valid(_spawn_bounce_tween):
		_spawn_bounce_tween.kill()
	_spawn_bounce_tween = null
	_visual_scale = Vector2.ONE
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.scale = Vector2.ONE


func trigger_squash_stretch(target_scale: Vector2) -> void:
	if _is_dying:
		return
	_visual_scale = target_scale
	var bounce_running := _spawn_bounce_tween != null and is_instance_valid(_spawn_bounce_tween) and _spawn_bounce_tween.is_running()
	if not bounce_running and _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.scale = _visual_scale


func play_spawn_bounce() -> void:
	_ensure_body_visual()
	_kill_spawn_bounce_tween()
	if _body_visual == null or not is_instance_valid(_body_visual) or not is_inside_tree():
		return
	_body_visual.scale = Vector2(0.3, 1.4)
	_spawn_bounce_tween = _body_visual.create_tween()
	_spawn_bounce_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spawn_bounce_tween.tween_property(_body_visual, "scale", Vector2.ONE, 0.28)


func _update_hit_flash_shader() -> void:
	var shader_changed := false
	if _hit_flash_mat != null:
		var amt := clampf(_hit_flash_timer / maxf(0.01, _hit_flash_max), 0.0, 1.0) if _hit_flash_timer > 0.0 else 0.0
		if absf(amt - _last_flash_amount) > 0.0005:
			_hit_flash_mat.set_shader_parameter("flash_amount", amt)
			_last_flash_amount = amt
			shader_changed = true
		var rim := 0.0
		if not _is_dying:
			if elemental_comp != null and elemental_comp.has_aura(ElementalComponent.Element.ELECTRO):
				rim = 0.45
			if health_comp != null and health_comp.shock_stacks > 0:
				rim = maxf(rim, clampf(float(health_comp.shock_stacks) * 0.035, 0.0, 0.65))
		if absf(rim - _last_rim_electric) > 0.0005:
			_hit_flash_mat.set_shader_parameter("rim_electric", rim)
			_last_rim_electric = rim
			shader_changed = true
	if shader_changed:
		_update_body_redraw_if_needed(true)


func _needs_continuous_overlay_redraw() -> bool:
	if _is_dying:
		return true
	if elemental_comp != null and elemental_comp.needs_animated_aura_redraw():
		return true
	return false


func _get_overlay_visual_sig() -> int:
	return 0


func _compute_overlay_visual_sig() -> int:
	var sig := 0
	if elemental_comp != null:
		sig = elemental_comp.get_aura_mask() & 0xFF
		if elemental_comp.is_frozen():
			sig |= (1 << 8)
		if elemental_comp.has_quicken():
			sig |= (1 << 9)
		if elemental_comp.slow_timer > 0.0:
			sig |= (1 << 10)
		if elemental_comp.burning_timer > 0.0:
			sig |= (1 << 11)
	if health_comp != null:
		if health_comp.is_shield_cracked():
			sig |= (1 << 12)
		if health_comp.all_res_shred_timer > 0.0:
			sig |= (1 << 13)
		if health_comp.shock_stacks > 0:
			sig |= (1 << 14)
		var hp_q := int(round(health_comp.current_health * 10.0)) & 0xFFFFFFFF
		sig |= (hp_q << 24)
	if _is_dying:
		sig |= (1 << 15)
	sig |= ((_get_overlay_visual_sig() & 0xFF) << 16)
	return sig


func _update_overlay_redraw_if_needed(force_redraw: bool = false) -> void:
	var cur_sig := _compute_overlay_visual_sig()
	if force_redraw or _needs_continuous_overlay_redraw() or cur_sig != _last_overlay_sig:
		_last_overlay_sig = cur_sig
		queue_redraw()


func _needs_continuous_body_redraw() -> bool:
	return false


func _get_body_visual_sig() -> int:
	return 0


func _compute_body_visual_sig() -> int:
	var frozen := 1 if (elemental_comp != null and elemental_comp.is_frozen()) else 0
	var cracked := 1 if (health_comp != null and health_comp.is_shield_cracked()) else 0
	var dying := 1 if _is_dying else 0
	var flash_on := 1 if _hit_flash_timer > 0.0 else 0
	var imp_on := 1 if _impact_frame_timer > 0.0 else 0
	var rim_q := clampi(int(round(_last_rim_electric * 1000.0)), 0, 2047) if _last_rim_electric >= 0.0 else 0
	var sig := frozen | (cracked << 1) | (dying << 2) | (flash_on << 3) | (imp_on << 4) | (rim_q << 5)
	sig |= ((_get_body_visual_sig() & 0xFF) << 16)
	return sig


func _update_body_redraw_if_needed(force_redraw: bool = false) -> void:
	if _body_visual == null or not is_instance_valid(_body_visual):
		return
	var cur_sig := _compute_body_visual_sig()
	var facing_changed := is_nan(_last_body_facing) or absf(_facing_angle - _last_body_facing) > 0.002
	if force_redraw or _needs_continuous_body_redraw() or cur_sig != _last_body_sig or facing_changed:
		_last_body_sig = cur_sig
		_last_body_facing = _facing_angle
		_body_visual.queue_redraw()


func _connect_component_signals() -> void:
	if _initialized_signals:
		return
	_initialized_signals = true
	if health_comp != null:
		if not health_comp.died.is_connected(_on_died):
			health_comp.died.connect(_on_died)
		if not health_comp.health_changed.is_connected(_on_health_changed):
			health_comp.health_changed.connect(_on_health_changed)


func setup(p_data: EnemyData = null) -> void:
	_ensure_components()
	_connect_component_signals()
	if p_data != null:
		enemy_data = p_data

	_is_dying = false
	_knockback_vel = Vector2.ZERO
	_contact_cd_timer = 0.0
	_electro_stun_timer = 0.0
	velocity = Vector2.ZERO
	_visual_scale = Vector2.ONE
	_kill_spawn_bounce_tween()
	_last_overlay_sig = -1
	_last_body_sig = -1
	_last_body_facing = NAN
	_overlay_dirty = false
	_reset_hit_flash_visuals()

	if health_comp != null:
		health_comp.reset_for_pool()

	if enemy_data != null:
		enemy_id = enemy_data.id
		display_name = enemy_data.display_name
		move_speed = enemy_data.move_speed
		hit_radius = enemy_data.hit_radius
		contact_damage = enemy_data.contact_damage
		knockback_resistance = enemy_data.knockback_resistance
		body_color = enemy_data.body_color
		outline_color = enemy_data.outline_color
		score_value = enemy_data.score_value
		is_boss = enemy_data.is_boss

		if _grid_registered and EnemySpatialGrid != null:
			EnemySpatialGrid.update_enemy_radius(self)

		if health_comp != null:
			health_comp.max_health = enemy_data.max_health
			health_comp.current_health = enemy_data.max_health
			health_comp.shield_damage_reduction = enemy_data.shield_damage_reduction
			health_comp.base_electro_res = enemy_data.base_electro_res
			health_comp.health_changed.emit(health_comp.current_health, health_comp.max_health)
			health_comp.stacks_changed.emit(health_comp.shock_stacks, health_comp.get_effective_electro_res())

	if elemental_comp != null:
		elemental_comp.reset_for_pool()
	if icd_tracker != null:
		icd_tracker.reset_for_pool()

	if collision_shape != null:
		if collision_shape.shape is CircleShape2D:
			(collision_shape.shape as CircleShape2D).radius = hit_radius
		else:
			var circle := CircleShape2D.new()
			circle.radius = hit_radius
			collision_shape.shape = circle

	if state_machine != null:
		state_machine.reset_to_initial()

	_on_setup_complete()
	_last_overlay_sig = -1
	_last_body_sig = -1
	_last_body_facing = NAN
	_overlay_dirty = false
	_reset_hit_flash_visuals()
	_update_body_redraw_if_needed(true)
	_update_overlay_redraw_if_needed(true)


func reset_for_pool(p_data: EnemyData = null) -> void:
	_last_overlay_sig = -1
	_last_body_sig = -1
	_last_body_facing = NAN
	_last_flash_amount = -1.0
	_last_rim_electric = -1.0
	setup(p_data)


func on_pool_acquire() -> void:
	_is_dying = false
	_knockback_vel = Vector2.ZERO
	_contact_cd_timer = 0.0
	_electro_stun_timer = 0.0
	velocity = Vector2.ZERO
	_visual_scale = Vector2.ONE
	_kill_spawn_bounce_tween()
	if not is_in_group("enemies"):
		add_to_group("enemies")
	_grid_registered = true
	if EnemySpatialGrid != null:
		EnemySpatialGrid.register_enemy(self)
	_last_overlay_sig = -1
	_last_body_sig = -1
	_last_body_facing = NAN
	_overlay_dirty = false
	_on_acquired()
	_reset_hit_flash_visuals()
	_update_body_redraw_if_needed(true)
	_update_overlay_redraw_if_needed(true)


func on_pool_release() -> void:
	if _grid_registered:
		_grid_registered = false
		if EnemySpatialGrid != null:
			EnemySpatialGrid.unregister_enemy(self)
	_visual_scale = Vector2.ONE
	_kill_spawn_bounce_tween()
	_reset_impact_shudder()
	if is_in_group("enemies"):
		remove_from_group("enemies")
	velocity = Vector2.ZERO
	_knockback_vel = Vector2.ZERO
	_electro_stun_timer = 0.0
	_last_overlay_sig = -1
	_overlay_dirty = false
	_reset_hit_flash_visuals()
	if state_machine != null and state_machine.current_state != null:
		state_machine.current_state.exit()
		state_machine.current_state = null
	_on_released()


func _on_setup_complete() -> void:
	pass


func _on_acquired() -> void:
	pass


func _on_released() -> void:
	pass


func _on_enemy_dying() -> void:
	pass


func _on_health_changed(_current: float, _maximum: float) -> void:
	_overlay_dirty = true


func _physics_process(delta: float) -> void:
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
	_update_hit_flash_shader()
	if _contact_cd_timer > 0.0:
		_contact_cd_timer = maxf(0.0, _contact_cd_timer - delta)
	if _electro_stun_timer > 0.0:
		_electro_stun_timer = maxf(0.0, _electro_stun_timer - delta)

	if _knockback_vel.length_squared() > 1.0:
		_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, 960.0 * delta)
	else:
		_knockback_vel = Vector2.ZERO

	var bounce_running := _spawn_bounce_tween != null and is_instance_valid(_spawn_bounce_tween) and _spawn_bounce_tween.is_running()
	if not bounce_running:
		_visual_scale = _visual_scale.lerp(Vector2.ONE, 1.0 - exp(-16.0 * delta))
		if _visual_scale.distance_squared_to(Vector2.ONE) < 0.000001:
			_visual_scale = Vector2.ONE
		var final_scale := _visual_scale
		var is_frozen := elemental_comp != null and elemental_comp.is_frozen()
		if not _is_dying and not is_frozen and velocity.length_squared() > 4.0:
			_breath_phase += delta * 7.5
			var breath := sin(_breath_phase) * 0.04
			final_scale = Vector2(_visual_scale.x * (1.0 + breath), _visual_scale.y * (1.0 - breath))
		if _body_visual != null and is_instance_valid(_body_visual) and _body_visual.scale != final_scale:
			_body_visual.scale = final_scale

	_try_deal_contact_damage()
	_update_body_redraw_if_needed(false)
	_update_overlay_redraw_if_needed(_overlay_dirty)
	_overlay_dirty = false


func apply_movement_and_knockback(desired_vel: Vector2, respect_element_speed: bool = true) -> void:
	var speed_mult := 1.0
	if respect_element_speed and elemental_comp != null:
		speed_mult = elemental_comp.get_move_speed_multiplier()
	var move_v := desired_vel * speed_mult
	if _electro_stun_timer > 0.0:
		move_v = Vector2.ZERO
	if move_v.length_squared() > 1.0:
		_facing_angle = move_v.angle()

	var sep_vel := Vector2.ZERO
	if not is_dummy and not is_boss and not _is_dying and EnemySpatialGrid != null:
		var query_r := maxf(hit_radius * 2.2, hit_radius + EnemySpatialGrid.get_max_hit_radius())
		var buf := EnemySpatialGrid.acquire_query_buffer()
		var hit_count := EnemySpatialGrid.query_radius_into(global_position, query_r, buf, self)
		if hit_count > 0:
			var max_checks := mini(hit_count, 32)
			var start_idx := (get_instance_id() & 0x7FFFFFFF) % hit_count
			for step in range(max_checks):
				var other := buf[(start_idx + step) % hit_count]
				if other == null or not is_instance_valid(other):
					continue
				var other_r := 18.0
				if other is BaseEnemy:
					other_r = (other as BaseEnemy).hit_radius
				elif other is TestEnemy:
					other_r = (other as TestEnemy).hit_radius
				var min_sep := (hit_radius + other_r) * 0.92
				var diff := global_position - other.global_position
				var dist_sq := diff.length_squared()
				if dist_sq < min_sep * min_sep:
					if dist_sq > 0.0001:
						var dist := sqrt(dist_sq)
						var overlap := (min_sep - dist) / maxf(min_sep, 1.0)
						sep_vel += (diff / dist) * (overlap * 280.0)
					else:
						var angle := float((get_instance_id() + other.get_instance_id() * 13) & 15) * (TAU / 16.0)
						sep_vel += Vector2.from_angle(angle) * 180.0
		EnemySpatialGrid.release_query_buffer(buf)
		if sep_vel.length_squared() > 78400.0:
			sep_vel = sep_vel.limit_length(280.0)

	velocity = move_v + _knockback_vel + sep_vel
	if velocity.length_squared() > 0.01:
		move_and_slide()
		if _grid_registered and EnemySpatialGrid != null:
			EnemySpatialGrid.update_enemy_position(self)


func get_target_player() -> Node2D:
	if _target_player != null and is_instance_valid(_target_player) and not _target_player.is_queued_for_deletion():
		return _target_player
	var tree := get_tree()
	if tree == null:
		return null
	_target_player = tree.get_first_node_in_group("player") as Node2D
	return _target_player


func _try_deal_contact_damage() -> void:
	if _is_dying or is_dummy or contact_damage <= 0.0 or _contact_cd_timer > 0.0:
		return
	if elemental_comp != null and elemental_comp.is_frozen():
		return
	var player := get_target_player()
	if player == null or not is_instance_valid(player):
		return
	var thresh := hit_radius + 14.0
	if global_position.distance_squared_to(player.global_position) <= thresh * thresh:
		if player.has_method("take_damage"):
			var took := bool(player.call("take_damage", contact_damage, global_position))
			if took:
				_contact_cd_timer = 0.55


func get_hit_radius() -> float:
	return hit_radius


func apply_knockback(impulse: Vector2) -> void:
	if is_dummy or _is_dying:
		return
	var resist := clampf(knockback_resistance, 0.0, 0.98)
	_knockback_vel += impulse * (1.0 - resist)
	if impulse.length_squared() >= 19600.0:
		trigger_squash_stretch(Vector2(1.24, 0.78))


func crack_shield(duration: float = 4.0) -> void:
	if health_comp != null:
		health_comp.crack_shield(duration)
	_update_body_redraw_if_needed(true)
	_update_overlay_redraw_if_needed(true)


func apply_rope_tick(raw_dmg: float, hit_nodes: int) -> void:
	if _is_dying:
		return
	var icd_ok := false
	if elemental_comp != null:
		var fast_res := elemental_comp.apply_element_fast(ElementalComponent.Element.ELECTRO, 1.0, "arc_rope", false, self)
		icd_ok = (fast_res >= 0)
	elif icd_tracker != null:
		icd_ok = icd_tracker.check_and_consume("arc_rope")
	_hit_flash_timer = 0.08
	_hit_flash_max = 0.08
	_update_hit_flash_shader()
	trigger_squash_stretch(Vector2(1.08, 0.93))
	if hit_nodes >= 3 and not is_boss and not _is_dying:
		_electro_stun_timer = maxf(_electro_stun_timer, 0.08)
	if health_comp != null and not _is_dying:
		health_comp.apply_electro_damage(raw_dmg, mini(2, hit_nodes), false, icd_ok)


func apply_lightning_strike(raw_dmg: float, grade: String = "OK") -> void:
	if _is_dying:
		return
	if grade == "PERFECT":
		crack_shield(4.0)
	if elemental_comp != null:
		elemental_comp.apply_element_fast(ElementalComponent.Element.ELECTRO, 2.0, "lightning_zone", true, self)
	_hit_flash_timer = 0.14
	_hit_flash_max = 0.14
	_update_hit_flash_shader()
	trigger_squash_stretch(Vector2(1.24, 0.78))
	if health_comp != null and not _is_dying:
		health_comp.apply_electro_damage(raw_dmg, 2, true, true)


func _on_died() -> void:
	if _is_dying:
		return
	_is_dying = true
	if _grid_registered:
		_grid_registered = false
		if EnemySpatialGrid != null:
			EnemySpatialGrid.unregister_enemy(self)
	_visual_scale = Vector2.ONE
	_kill_spawn_bounce_tween()
	_reset_impact_shudder()
	if is_in_group("enemies"):
		remove_from_group("enemies")
	EventBus.enemy_killed.emit(global_position)
	var vfx_mgr := get_node_or_null("/root/VFXManager")
	if vfx_mgr != null and vfx_mgr.has_method("spawn_enemy_death"):
		vfx_mgr.call("spawn_enemy_death", global_position, body_color, hit_radius, is_boss)
	_on_enemy_dying()

	if has_meta("_pool_owner") and has_meta("_pool_key"):
		var pool := get_meta("_pool_owner") as ObjectPool
		if pool != null and is_instance_valid(pool):
			pool.release(str(get_meta("_pool_key")), self)
			return
	queue_free()


func _draw() -> void:
	_draw_elemental_auras()
	_draw_combat_overlays()
	_draw_health_bar()


func _draw_combat_overlays() -> void:
	pass


func _draw_elemental_auras() -> void:
	if elemental_comp == null:
		return
	var aura_mask := elemental_comp.get_aura_mask()
	var quickened := elemental_comp.has_quicken()
	var frozen := elemental_comp.is_frozen()
	var burning := elemental_comp.burning_timer > 0.0
	var superconducted := health_comp != null and health_comp._superconduct_timer > 0.0
	var electro_charged := (aura_mask & ElementalComponent.EC_AURA_MASK) == ElementalComponent.EC_AURA_MASK
	if aura_mask == 0 and not quickened and not frozen and not burning and not superconducted:
		return

	if superconducted and not frozen:
		# 超导破甲态：外圈 4 段冰紫裂甲锯齿环，清晰标示 -25% 雷抗易伤目标
		var sc_r := hit_radius + 8.0
		var sc_col := Color(0.76, 0.94, 1.0, 0.86)
		var sc_accent := Color(0.72, 0.38, 1.0, 0.84)
		for seg_i in range(4):
			var a0 := float(seg_i) * (PI * 0.5) + 0.16
			var a1 := a0 + (PI * 0.5) - 0.32
			draw_arc(Vector2.ZERO, sc_r, a0, a1, 8, BADGE_BG_COLOR, 3.2)
			draw_arc(Vector2.ZERO, sc_r, a0, a1, 8, sc_col if (seg_i % 2 == 0) else sc_accent, 1.9)

	var primary_elem := 0
	var badge_count := 0
	if aura_mask != 0:
		for elem in range(1, ElementalComponent.ELEMENT_COUNT):
			if (aura_mask & (1 << elem)) != 0 and elemental_comp.get_aura_gauge(elem) > ElementalComponent.AURA_EPSILON:
				if primary_elem == 0:
					primary_elem = elem
				if badge_count < _badge_elems_scratch.size():
					_badge_elems_scratch[badge_count] = elem
					badge_count += 1

	if quickened and badge_count < _badge_elems_scratch.size():
		_badge_elems_scratch[badge_count] = 99
		badge_count += 1

	# 0. 脚底半透明元素底盘环（地面强辨识，一眼识别群怪附着状态）
	if primary_elem != 0 or quickened:
		var disc_col := ElementalComponent.get_element_color(primary_elem) if primary_elem != 0 else QUICKEN_DOT_COLOR
		var disc_core := ElementalComponent.get_element_core_color(primary_elem) if primary_elem != 0 else Color(0.92, 1.0, 0.48, 1.0)
		var disc_r := hit_radius + 6.0
		draw_set_transform(Vector2(0.0, hit_radius * 0.46), 0.0, Vector2(1.0, 0.52))
		draw_circle(Vector2.ZERO, disc_r, Color(disc_col.r, disc_col.g, disc_col.b, 0.18))
		draw_arc(Vector2.ZERO, disc_r, 0.0, TAU, 24, Color(0.07, 0.06, 0.09, 0.72), 3.0)
		draw_arc(Vector2.ZERO, disc_r, 0.0, TAU, 24, Color(disc_col.r, disc_col.g, disc_col.b, 0.82), 1.8)
		draw_arc(Vector2.ZERO, disc_r * 0.84, 0.0, TAU, 20, Color(disc_core.r, disc_core.g, disc_core.b, 0.36), 1.0)
		draw_set_transform(Vector2.ZERO)

	# 0.5 头顶血条上方紧凑矢量元素小徽标（火苗/水滴/雪晶/叶芽/雷符/激化，群怪中 0.1s 盲辨）
	if badge_count > 0:
		var spacing := 13.5
		var start_x := -0.5 * float(badge_count - 1) * spacing
		var badge_y := (-hit_radius - 23.0) if not is_boss else (-hit_radius - 18.0)
		for i in range(badge_count):
			var center := Vector2(start_x + float(i) * spacing, badge_y)
			_draw_element_badge(center, _badge_elems_scratch[i])

	# 1. 冻结多面体冰晶罩（半透明冰蓝多边形 + 内部高光斜线 + 深墨/冰青外轮廓）
	if frozen:
		var shell_r := hit_radius + 4.5
		var sides := 7
		for i in range(sides):
			var ang := -PI * 0.5 + (TAU / float(sides)) * float(i)
			var r_mod := shell_r * (1.06 if (i % 2 == 0) else 0.94)
			var pt := Vector2.from_angle(ang) * r_mod
			_ice_pts_scratch[i] = pt
			_ice_loop_scratch[i] = pt
		_ice_loop_scratch[7] = _ice_pts_scratch[0]
		draw_colored_polygon(_ice_pts_scratch, ICE_FILL_COLOR)
		draw_line(_ice_pts_scratch[0] * 0.72, _ice_pts_scratch[2] * 0.62, ICE_HIGHLIGHT_A, 1.3)
		draw_line(_ice_pts_scratch[5] * 0.68, _ice_pts_scratch[3] * 0.58, ICE_HIGHLIGHT_B, 1.1)
		draw_polyline(_ice_loop_scratch, ICE_OUTLINE_DARK, 2.8)
		draw_polyline(_ice_loop_scratch, ICE_OUTLINE_LIGHT, 1.6)

	if not burning and not quickened and not electro_charged:
		return

	var t := float(Time.get_ticks_msec()) * 0.001 + float(get_instance_id() % 37) * 0.17

	# 2. 燃烧：头顶上方周期摆动 1~2 个带深墨描边的炽橙红/暖金火舌
	if burning:
		var base_y := -hit_radius + 1.0
		for i in range(2):
			var fx := -hit_radius * 0.38 if i == 0 else hit_radius * 0.34
			var sway := sin(t * 10.5 + float(i) * 2.2) * 2.8
			var height := (9.5 if i == 0 else 7.5) + cos(t * 12.0 + float(i) * 1.7) * 1.8
			var half_w := 3.6 if i == 0 else 3.0
			var p0 := Vector2(fx - half_w, base_y)
			var p1 := Vector2(fx + sway, base_y - height)
			var p2 := Vector2(fx + half_w, base_y)
			_flame_pts_scratch[0] = p0
			_flame_pts_scratch[1] = p1
			_flame_pts_scratch[2] = p2
			_flame_core_scratch[0] = Vector2(fx - half_w * 0.5, base_y - 0.5)
			_flame_core_scratch[1] = Vector2(fx + sway * 0.8, base_y - height * 0.58)
			_flame_core_scratch[2] = Vector2(fx + half_w * 0.5, base_y - 0.5)
			_flame_loop_scratch[0] = p0
			_flame_loop_scratch[1] = p1
			_flame_loop_scratch[2] = p2
			_flame_loop_scratch[3] = p0
			draw_colored_polygon(_flame_pts_scratch, FLAME_OUTER_COLOR)
			draw_colored_polygon(_flame_core_scratch, FLAME_CORE_COLOR)
			draw_polyline(_flame_loop_scratch, FLAME_INK_COLOR, 1.4)

	# 3. 原激化：周身闪烁 2 条翠绿 Y 字分支小电弧
	if quickened:
		for i in range(2):
			var flicker := 0.45 + 0.55 * absf(sin(t * 7.5 + float(i) * 1.57))
			var base_ang := t * 1.4 + float(i) * PI + sin(t * 5.0 + float(i)) * 0.25
			var p0 := Vector2.from_angle(base_ang) * (hit_radius + 2.0)
			var p_fork := Vector2.from_angle(base_ang + 0.12 * sin(t * 13.0 + float(i))) * (hit_radius + 8.5)
			var p_left := Vector2.from_angle(base_ang - 0.38) * (hit_radius + 14.5)
			var p_right := Vector2.from_angle(base_ang + 0.38) * (hit_radius + 14.5)
			var ink_q := Color(0.07, 0.06, 0.09, flicker * 0.85)
			var em_q := Color(0.32, 0.92, 0.48, flicker)
			var core_q := Color(0.76, 1.0, 0.62, flicker * 0.95)
			draw_line(p0, p_fork, ink_q, 2.8, true)
			draw_line(p_fork, p_left, ink_q, 2.8, true)
			draw_line(p_fork, p_right, ink_q, 2.8, true)
			draw_line(p0, p_fork, em_q, 1.7, true)
			draw_line(p_fork, p_left, em_q, 1.7, true)
			draw_line(p_fork, p_right, em_q, 1.7, true)
			draw_line(p0, p_fork, core_q, 0.85, true)
			draw_line(p_fork, p_left, core_q, 0.85, true)
			draw_line(p_fork, p_right, core_q, 0.85, true)

	# 4. 水雷共存感电：外圈间歇跳动 2 条微型紫电丝折线（雷紫 + 亮白芯）
	if electro_charged:
		var step_idx := int(Time.get_ticks_msec() / 90)
		var r_base := hit_radius + 5.5
		for i in range(2):
			var phase_a := 0.48 + 0.52 * absf(sin(t * 9.0 + float(i) * 1.8))
			var seed_ang := float(step_idx + i * 7 + (get_instance_id() % 19)) * 1.93
			var a0 := fmod(seed_ang, TAU)
			var a3 := a0 + (0.65 if i == 0 else -0.65)
			_arc_pts_scratch[0] = Vector2.from_angle(a0) * r_base
			_arc_pts_scratch[1] = Vector2.from_angle(lerpf(a0, a3, 0.33)) * (r_base + 4.5 * sin(seed_ang * 2.1))
			_arc_pts_scratch[2] = Vector2.from_angle(lerpf(a0, a3, 0.67)) * (r_base - 3.5 * cos(seed_ang * 3.3))
			_arc_pts_scratch[3] = Vector2.from_angle(a3) * r_base
			draw_polyline(_arc_pts_scratch, Color(0.07, 0.06, 0.09, phase_a * 0.85), 3.0, true)
			draw_polyline(_arc_pts_scratch, Color(0.72, 0.36, 1.0, phase_a), 1.9, true)
			draw_polyline(_arc_pts_scratch, Color(1.0, 0.96, 0.78, phase_a * 0.95), 0.95, true)


func _draw_element_badge(center: Vector2, elem_code: int) -> void:
	var is_quicken := (elem_code == 99)
	var col := QUICKEN_DOT_COLOR if is_quicken else ElementalComponent.get_element_color(elem_code)
	var core := Color(0.96, 1.0, 0.58, 1.0) if is_quicken else ElementalComponent.get_element_core_color(elem_code)
	draw_circle(center, 6.2, BADGE_BG_COLOR)
	draw_arc(center, 6.2, 0.0, TAU, 16, Color(col.r, col.g, col.b, 0.82), 1.1)

	if is_quicken:
		# 原激化：翠绿+金双翼叶脉闪电
		draw_line(center + Vector2(0.0, 3.8), center + Vector2(0.0, -3.8), col, 1.8)
		draw_line(center + Vector2(0.0, 0.2), center + Vector2(-3.2, -2.6), col, 1.5)
		draw_line(center + Vector2(0.0, 0.2), center + Vector2(3.2, -2.6), core, 1.5)
		return

	match elem_code:
		ElementalComponent.Element.PYRO:
			var flame := PackedVector2Array([
				center + Vector2(0.0, -4.4),
				center + Vector2(3.4, 0.6),
				center + Vector2(1.8, 3.8),
				center + Vector2(-1.8, 3.8),
				center + Vector2(-3.4, 0.6),
			])
			draw_colored_polygon(flame, col)
			draw_circle(center + Vector2(0.0, 1.2), 1.6, core)
		ElementalComponent.Element.HYDRO:
			var drop := PackedVector2Array([
				center + Vector2(0.0, -4.2),
				center + Vector2(3.2, 0.8),
				center + Vector2(2.0, 3.6),
				center + Vector2(-2.0, 3.6),
				center + Vector2(-3.2, 0.8),
			])
			draw_colored_polygon(drop, col)
			draw_circle(center + Vector2(-1.1, 0.6), 1.1, core)
		ElementalComponent.Element.CRYO:
			for k in range(3):
				var ang := float(k) * (PI / 3.0) + PI * 0.5
				var d := Vector2.from_angle(ang) * 4.2
				draw_line(center - d, center + d, col, 1.6)
			draw_circle(center, 1.5, core)
		ElementalComponent.Element.DENDRO:
			var leaf := PackedVector2Array([
				center + Vector2(0.0, -4.2),
				center + Vector2(3.5, -0.4),
				center + Vector2(0.0, 4.0),
				center + Vector2(-3.5, -0.4),
			])
			draw_colored_polygon(leaf, col)
			draw_line(center + Vector2(0.0, 3.2), center + Vector2(0.0, -2.8), core, 1.2)
		ElementalComponent.Element.ELECTRO:
			var bolt := PackedVector2Array([
				center + Vector2(1.4, -4.2),
				center + Vector2(-2.2, -0.2),
				center + Vector2(0.8, 0.2),
				center + Vector2(-1.4, 4.2),
			])
			draw_polyline(bolt, col, 2.2, true)
			draw_polyline(bolt, core, 1.0, true)
		ElementalComponent.Element.ANEMO:
			draw_arc(center, 3.4, -PI * 0.85, PI * 0.15, 8, col, 1.6)
			draw_arc(center, 2.2, PI * 0.20, PI * 1.25, 8, core, 1.3)
		_:
			draw_circle(center, 2.6, col)


func _draw_ground_shadow(canvas: Node2D, radius: float, y_offset: float) -> void:
	canvas.draw_set_transform(Vector2(0.0, y_offset), 0.0, Vector2(1.0, 0.52))
	canvas.draw_circle(Vector2.ZERO, radius, SHADOW_COLOR)
	canvas.draw_set_transform(Vector2.ZERO)


func _draw_body(canvas: Node2D = self) -> void:
	_draw_ground_shadow(canvas, hit_radius * 0.92, hit_radius * 0.72)
	canvas.draw_circle(Vector2.ZERO, hit_radius, body_color)
	canvas.draw_arc(Vector2.ZERO, hit_radius, 0.0, TAU, 20, outline_color, 2.2)


func _draw_health_bar() -> void:
	if health_comp == null or is_boss:
		return
	var bar_w := maxf(36.0, hit_radius * 2.0)
	var bar_h := 5.0
	var bar_pos := Vector2(-bar_w * 0.5, -hit_radius - 14.0)
	var bg_rect := Rect2(bar_pos, Vector2(bar_w, bar_h))
	draw_rect(bg_rect, HP_BG_COLOR, true)
	var hp_ratio := clampf(health_comp.current_health / maxf(1.0, health_comp.max_health), 0.0, 1.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)), Color(body_color.r, body_color.g, body_color.b, 1.0), true)
	draw_rect(bg_rect, HP_BORDER_COLOR, false, 1.2)
