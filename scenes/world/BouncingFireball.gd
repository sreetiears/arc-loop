class_name BouncingFireball
extends Node2D
## 弹跳火球（火桩常规反应生成）：沿抛物线弧弹跳推进，每次落地/碰撞造成 24.0 火伤（70px）并无 ICD 附着 1U 火，支持风场牵引。

const AOE_RADIUS: float = 70.0
const AOE_DAMAGE: float = 24.0
const CHAIN_PYRO_RADIUS: float = 95.0
const CHAIN_PYRO_DAMAGE: float = 32.0
const BOUNCE_INTERVAL: float = 0.42
const MAX_LIFETIME: float = 4.0
const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const VFXManagerScript := preload("res://autoload/VFXManager.gd")

@export var arena_bounds: Vector2 = Vector2(890.0, 590.0)

var _velocity: Vector2 = Vector2.RIGHT * 240.0
var _bounces_left: int = 2
var _bounce_timer: float = 0.0
var _contact_cooldown: float = 0.0
var _age: float = 0.0
var _done: bool = false
var _trail: Array[Vector2] = []
var _burst_rings: Array[Dictionary] = []


func reset_for_pool() -> void:
	_velocity = Vector2.RIGHT * 240.0
	_bounces_left = 2
	_bounce_timer = 0.0
	_contact_cooldown = 0.0
	_age = 0.0
	_done = false
	_trail.clear()
	_burst_rings.clear()
	rotation = 0.0
	scale = Vector2.ONE
	modulate = Color.WHITE
	queue_redraw()


func on_pool_acquire() -> void:
	reset_for_pool()
	if is_inside_tree():
		add_to_group("fireballs")
		_resolve_arena_bounds()


func on_pool_release() -> void:
	reset_for_pool()
	if is_in_group("fireballs"):
		remove_from_group("fireballs")


func _release_or_free() -> void:
	if has_meta("_pool_owner") and has_meta("_pool_key"):
		var pool := get_meta("_pool_owner") as ObjectPool
		if pool != null and is_instance_valid(pool):
			pool.release(str(get_meta("_pool_key")), self)
			return
	queue_free()


func setup(origin: Vector2, initial_vel: Vector2, bounces_left: int = 2) -> void:
	z_index = 9
	rotation = 0.0
	scale = Vector2.ONE
	modulate = Color.WHITE
	global_position = origin
	_velocity = initial_vel if initial_vel.length_squared() > 1.0 else Vector2.RIGHT * 240.0
	_bounces_left = maxi(0, bounces_left)
	_bounce_timer = 0.0
	_contact_cooldown = 0.06
	_age = 0.0
	_done = false
	_trail.clear()
	_trail.append(origin)
	_burst_rings.clear()
	if is_inside_tree():
		add_to_group("fireballs")
		_resolve_arena_bounds()
	queue_redraw()


func _ready() -> void:
	z_index = 9
	if has_meta("_pool_prewarming"):
		return
	add_to_group("fireballs")
	_resolve_arena_bounds()


func _resolve_arena_bounds() -> void:
	var tree := get_tree()
	if tree != null and tree.current_scene != null and tree.current_scene.has_method("get_arena_bounds"):
		var b: Variant = tree.current_scene.call("get_arena_bounds")
		if b is Vector2:
			arena_bounds = b as Vector2


func apply_pull(target_pos: Vector2, pull_speed: float, delta: float) -> void:
	if _done or delta <= 0.0 or pull_speed <= 0.0:
		return
	var to_target := target_pos - global_position
	if to_target.length_squared() <= 1.0:
		return
	var desired_vel := to_target.normalized() * maxf(_velocity.length(), pull_speed)
	_velocity = _velocity.lerp(desired_vel, minf(1.0, delta * 7.0))
	global_position = global_position.move_toward(target_pos, pull_speed * 0.45 * delta)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return

	for i in range(_burst_rings.size() - 1, -1, -1):
		var ring := _burst_rings[i]
		var ttl := float(ring["ttl"]) - delta
		ring["ttl"] = ttl
		if ttl <= 0.0:
			_burst_rings.remove_at(i)

	if _done:
		if _burst_rings.is_empty():
			_release_or_free()
		else:
			queue_redraw()
		return

	_age += delta
	if _contact_cooldown > 0.0:
		_contact_cooldown = maxf(0.0, _contact_cooldown - delta)

	global_position += _velocity * delta
	_trail.append(global_position)
	if _trail.size() > 6:
		_trail.remove_at(0)

	var bounced_wall := false
	if global_position.x < -arena_bounds.x:
		global_position.x = -arena_bounds.x
		_velocity.x = absf(_velocity.x)
		bounced_wall = true
	elif global_position.x > arena_bounds.x:
		global_position.x = arena_bounds.x
		_velocity.x = -absf(_velocity.x)
		bounced_wall = true

	if global_position.y < -arena_bounds.y:
		global_position.y = -arena_bounds.y
		_velocity.y = absf(_velocity.y)
		bounced_wall = true
	elif global_position.y > arena_bounds.y:
		global_position.y = arena_bounds.y
		_velocity.y = -absf(_velocity.y)
		bounced_wall = true

	if bounced_wall and _contact_cooldown <= 0.0:
		_trigger_bounce_impact()
		queue_redraw()
		return

	if _contact_cooldown <= 0.0 and _touches_any_enemy():
		_trigger_bounce_impact()
		queue_redraw()
		return

	_bounce_timer += delta
	if _bounce_timer >= BOUNCE_INTERVAL:
		_bounce_timer = 0.0
		_trigger_bounce_impact()
		queue_redraw()
		return

	if _age >= MAX_LIFETIME:
		_trigger_bounce_impact()
		_finish_fireball()

	queue_redraw()


func _touches_any_enemy() -> bool:
	if EnemySpatialGrid == null:
		return false
	var touched := false
	var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
	var cand_count: int = EnemySpatialGrid.query_radius_into(global_position, 14.0 + EnemySpatialGrid.get_max_hit_radius(), query_buf)
	for i in range(cand_count):
		var enemy := query_buf[i]
		var hit_r := 18.0
		var enemy_base := enemy as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			hit_r = enemy_base.hit_radius
		elif enemy is TestEnemy:
			hit_r = (enemy as TestEnemy).hit_radius
		elif enemy.has_method("get_hit_radius"):
			hit_r = float(enemy.call("get_hit_radius"))
		var thresh := hit_r + 14.0
		if enemy.global_position.distance_squared_to(global_position) <= thresh * thresh:
			touched = true
			break
	EnemySpatialGrid.release_query_buffer(query_buf)
	return touched


func _trigger_bounce_impact() -> void:
	_contact_cooldown = 0.20
	var r_sq := AOE_RADIUS * AOE_RADIUS
	if EnemySpatialGrid != null:
		var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var cand_count: int = EnemySpatialGrid.query_radius_into(global_position, AOE_RADIUS, query_buf)
		for i in range(cand_count):
			var enemy := query_buf[i]
			if enemy.global_position.distance_squared_to(global_position) > r_sq:
				continue
			var ec: ElementalComponent = null
			var hc: HealthComponent = null
			var enemy_base := enemy as BaseEnemy
			if enemy_base != null:
				if enemy_base._is_dying:
					continue
				ec = enemy_base.elemental_comp
				hc = enemy_base.health_comp
			elif enemy is TestEnemy:
				var te := enemy as TestEnemy
				ec = te.elemental_comp
				hc = te.health_comp
			else:
				ec = enemy.get_node_or_null("ElementalComponent") as ElementalComponent
				hc = enemy.get_node_or_null("HealthComponent") as HealthComponent

			if ec != null:
				ec.apply_element_fast(
					ElementalComponent.Element.PYRO,
					ElementalComponent.GAUGE_WEAK,
					"fireball",
					true,
					self
				)
			if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
				if hc != null:
					hc.apply_elemental_damage(
						AOE_DAMAGE,
						ElementalComponent.Element.PYRO,
						false,
						true,
						false,
						false,
						false,
						"fireball"
					)
		EnemySpatialGrid.release_query_buffer(query_buf)

	var ring_radius := AOE_RADIUS
	if GameManager != null and GameManager.has_upgrade("elem_chain_pyro"):
		ring_radius = CHAIN_PYRO_RADIUS
		var mini_r_sq := CHAIN_PYRO_RADIUS * CHAIN_PYRO_RADIUS
		if EnemySpatialGrid != null:
			var chain_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
			var chain_count: int = EnemySpatialGrid.query_radius_into(global_position, CHAIN_PYRO_RADIUS, chain_buf)
			for i in range(chain_count):
				var enemy := chain_buf[i]
				if enemy.global_position.distance_squared_to(global_position) > mini_r_sq:
					continue
				var hc: HealthComponent = null
				var enemy_base := enemy as BaseEnemy
				if enemy_base != null:
					if enemy_base._is_dying:
						continue
					hc = enemy_base.health_comp
				elif enemy is TestEnemy:
					hc = (enemy as TestEnemy).health_comp
				else:
					hc = enemy.get_node_or_null("HealthComponent") as HealthComponent

				if hc != null:
					hc.crack_shield(4.0)
					hc.apply_elemental_damage(
						CHAIN_PYRO_DAMAGE,
						ElementalComponent.Element.PYRO,
						false,
						false,
						false,
						false,
						false,
						"chain_pyro_overload"
					)
				if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
					var delta_vec := enemy.global_position - global_position
					var push_dir := delta_vec.normalized() if delta_vec.length_squared() > 0.01 else Vector2.RIGHT
					if enemy_base != null:
						if not enemy_base._is_dying:
							enemy_base.apply_knockback(push_dir * 240.0)
					elif enemy is TestEnemy:
						(enemy as TestEnemy).apply_knockback(push_dir * 240.0)
					elif enemy.has_method("apply_knockback"):
						enemy.call("apply_knockback", push_dir * 240.0)
			EnemySpatialGrid.release_query_buffer(chain_buf)

	_burst_rings.append({
		"world_pos": global_position,
		"radius": ring_radius,
		"ttl": 0.22,
		"max_ttl": 0.22,
	})

	if VFXManager != null and is_inside_tree():
		var shard_count := randi_range(4, 5)
		var base_ang := randf_range(0.0, TAU)
		for i in range(shard_count):
			var ang := base_ang + (TAU / float(shard_count)) * float(i) + randf_range(-0.32, 0.32)
			var is_flame := (i % 2 == 0)
			var shape_kind := VFXManagerScript.VfxShardNode.Shape.FLAME if is_flame else VFXManagerScript.VfxShardNode.Shape.SPARK
			var shard_col := Color(1.0, 0.44, 0.16, 0.96) if is_flame else Color(1.0, 0.84, 0.34, 0.96)
			VFXManager.spawn_shard(
				global_position + Vector2.from_angle(ang) * 6.0,
				Vector2.from_angle(ang) * randf_range(115.0, 210.0),
				randf_range(4.2, 6.2),
				shard_col,
				randf_range(0.24, 0.36),
				shape_kind,
				6.0,
				randf_range(-6.0, 6.0) if is_flame else 0.0,
				9
			)

	_bounces_left -= 1
	_velocity *= 0.86
	if _bounces_left < 0:
		_finish_fireball()


func _finish_fireball() -> void:
	if _done:
		return
	_done = true
	remove_from_group("fireballs")


func _draw() -> void:
	for ring in _burst_rings:
		var local_pos := to_local(ring["world_pos"] as Vector2)
		var max_ttl := float(ring["max_ttl"])
		var ttl := float(ring["ttl"])
		var ring_r := float(ring.get("radius", AOE_RADIUS))
		var progress := clampf(1.0 - (ttl / max_ttl), 0.0, 1.0)
		var alpha := clampf(ttl / max_ttl, 0.0, 1.0)
		draw_arc(local_pos, lerpf(14.0, ring_r, progress), 0.0, TAU, 24, Color(1.0, 0.50, 0.22, alpha * 0.55), 1.6, true)

	if _done:
		return

	if _trail.size() >= 2:
		var trail_n := _trail.size()
		var tail_col := Color(0.95, 0.34, 0.14, 0.28)
		var head_col := Color(1.0, 0.82, 0.38, 0.94)
		for i in range(trail_n - 1):
			var frac := float(i + 1) / float(trail_n - 1)
			var p0 := to_local(_trail[i])
			var p1 := to_local(_trail[i + 1])
			var seg_w := lerpf(2.0, 6.8, frac)
			var ink_seg := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, lerpf(0.26, 0.86, frac))
			draw_line(p0, p1, ink_seg, seg_w + 2.4, true)
		for i in range(trail_n - 1):
			var frac := float(i + 1) / float(trail_n - 1)
			var p0 := to_local(_trail[i])
			var p1 := to_local(_trail[i + 1])
			var seg_w := lerpf(2.0, 6.8, frac)
			draw_line(p0, p1, tail_col.lerp(head_col, frac), seg_w, true)

	var hop_phase := clampf(_bounce_timer / BOUNCE_INTERVAL, 0.0, 1.0)
	var hop_y := -sin(hop_phase * PI) * 20.0
	# 地面投影阴影
	draw_circle(Vector2.ZERO, 6.5, Color(0.12, 0.04, 0.02, 0.40))
	# 弹跳火球本体（深墨外框 + 橙红主体 + 暖金内芯）
	var orb_pos := Vector2(0.0, hop_y)
	draw_circle(orb_pos, 9.6, INK_COLOR)
	draw_circle(orb_pos, 8.0, Color(1.0, 0.42, 0.16, 0.95))
	draw_circle(orb_pos, 4.0, Color(1.0, 0.85, 0.48, 1.0))
