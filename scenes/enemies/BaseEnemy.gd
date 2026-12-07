class_name BaseEnemy
extends CharacterBody2D
## 敌人通用基类：封装 EnemyData 配置应用、ObjectPool 生命周期、组件重置、接触伤害与元素光环/血条绘制。

@export var enemy_data: EnemyData

var enemy_id: String = "base"
var display_name: String = "Enemy"
var move_speed: float = 100.0
var hit_radius: float = 18.0
var contact_damage: float = 12.0
var knockback_resistance: float = 0.0
var body_color: Color = Color(2.2, 0.32, 0.42, 0.95)
var outline_color: Color = Color(2.8, 0.75, 0.85, 1.0)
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
var _knockback_vel: Vector2 = Vector2.ZERO
var _contact_cd_timer: float = 0.0
var _is_dying: bool = false
var _initialized_signals: bool = false
var _facing_angle: float = -PI * 0.5


func _ready() -> void:
	collision_layer = 4
	collision_mask = 5
	add_to_group("enemies")
	_ensure_components()
	_connect_component_signals()
	setup(enemy_data)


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
	_hit_flash_timer = 0.0
	_contact_cd_timer = 0.0
	velocity = Vector2.ZERO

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
	queue_redraw()


func reset_for_pool(p_data: EnemyData = null) -> void:
	setup(p_data)


func on_pool_acquire() -> void:
	_is_dying = false
	_knockback_vel = Vector2.ZERO
	_hit_flash_timer = 0.0
	_contact_cd_timer = 0.0
	velocity = Vector2.ZERO
	if not is_in_group("enemies"):
		add_to_group("enemies")
	_on_acquired()
	queue_redraw()


func on_pool_release() -> void:
	if is_in_group("enemies"):
		remove_from_group("enemies")
	velocity = Vector2.ZERO
	_knockback_vel = Vector2.ZERO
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
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
	if _contact_cd_timer > 0.0:
		_contact_cd_timer = maxf(0.0, _contact_cd_timer - delta)

	if _knockback_vel.length_squared() > 1.0:
		_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, 960.0 * delta)
	else:
		_knockback_vel = Vector2.ZERO

	_try_deal_contact_damage()
	queue_redraw()


func apply_movement_and_knockback(desired_vel: Vector2, respect_element_speed: bool = true) -> void:
	var speed_mult := 1.0
	if respect_element_speed and elemental_comp != null:
		speed_mult = elemental_comp.get_move_speed_multiplier()
	var move_v := desired_vel * speed_mult
	if move_v.length_squared() > 1.0:
		_facing_angle = move_v.angle()
	velocity = move_v + _knockback_vel
	move_and_slide()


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


func crack_shield(duration: float = 4.0) -> void:
	if health_comp != null:
		health_comp.crack_shield(duration)
	queue_redraw()


func apply_rope_tick(raw_dmg: float, hit_nodes: int) -> void:
	if _is_dying:
		return
	var icd_ok := false
	if elemental_comp != null:
		var res := elemental_comp.apply_element(ElementalComponent.Element.ELECTRO, 1.0, "arc_rope", false, self)
		icd_ok = bool(res.get("icd_passed", false))
	elif icd_tracker != null:
		icd_ok = icd_tracker.check_and_consume("arc_rope")
	_hit_flash_timer = 0.08
	if health_comp != null and not _is_dying:
		health_comp.apply_electro_damage(raw_dmg, mini(2, hit_nodes), false, icd_ok)


func apply_lightning_strike(raw_dmg: float, grade: String = "OK") -> void:
	if _is_dying:
		return
	if grade == "PERFECT":
		crack_shield(4.0)
	if elemental_comp != null:
		elemental_comp.apply_element(ElementalComponent.Element.ELECTRO, 2.0, "lightning_zone", true, self)
	_hit_flash_timer = 0.14
	if health_comp != null and not _is_dying:
		health_comp.apply_electro_damage(raw_dmg, 2, true, true)


func _on_died() -> void:
	if _is_dying:
		return
	_is_dying = true
	if is_in_group("enemies"):
		remove_from_group("enemies")
	EventBus.enemy_killed.emit(global_position)
	_on_enemy_dying()

	if has_meta("_pool_owner") and has_meta("_pool_key"):
		var pool := get_meta("_pool_owner") as ObjectPool
		if pool != null and is_instance_valid(pool):
			pool.release(str(get_meta("_pool_key")), self)
			return
	queue_free()


func _draw() -> void:
	_draw_elemental_auras()
	_draw_body()
	_draw_health_bar()


func _draw_elemental_auras() -> void:
	if elemental_comp == null:
		return
	var active_elems := elemental_comp.get_active_elements()
	for i in range(active_elems.size()):
		var elem := active_elems[i]
		var col := ElementalComponent.get_element_color(elem)
		col.a = 0.80
		draw_arc(Vector2.ZERO, hit_radius + 7.0 + float(i) * 4.5, 0.0, TAU, 26, col, 2.0)

	if elemental_comp.has_quicken():
		draw_arc(Vector2.ZERO, hit_radius + 7.0 + float(active_elems.size()) * 4.5, 0.0, TAU, 20, Color(0.55, 2.4, 0.85, 0.72), 1.6)

	if elemental_comp.is_frozen():
		draw_arc(Vector2.ZERO, hit_radius + 3.0, 0.0, TAU, 6, Color(0.85, 2.4, 3.2, 0.9), 2.2)


func _draw_body() -> void:
	var fill_col := Color(2.8, 2.8, 2.8, 1.0) if _hit_flash_timer > 0.0 else body_color
	draw_circle(Vector2.ZERO, hit_radius, fill_col)
	draw_arc(Vector2.ZERO, hit_radius, 0.0, TAU, 20, outline_color, 2.0)


func _draw_health_bar() -> void:
	if health_comp == null or is_boss:
		return
	var bar_w := maxf(36.0, hit_radius * 2.0)
	var bar_h := 5.0
	var bar_pos := Vector2(-bar_w * 0.5, -hit_radius - 14.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.1, 0.12, 0.18, 0.9), true)
	var hp_ratio := clampf(health_comp.current_health / maxf(1.0, health_comp.max_health), 0.0, 1.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)), Color(body_color.r, body_color.g, body_color.b, 1.0), true)
