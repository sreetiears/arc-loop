class_name EnemyProjectile
extends Area2D
## 敌方几何弹幕：支持 ObjectPool 复用、碰撞墙体/玩家销毁与极简发光菱形渲染。

var velocity: Vector2 = Vector2.ZERO
var damage: float = 14.0
var proj_color: Color = Color(2.4, 0.55, 1.8, 1.0)
var hit_radius: float = 9.0
var max_lifetime: float = 5.0
var arena_bounds: Vector2 = Vector2(960.0, 640.0)

var _age: float = 0.0
var _done: bool = false
var _active: bool = true
var _col_shape: CollisionShape2D = null


func _ready() -> void:
	z_index = 11
	collision_layer = 8
	collision_mask = 3
	add_to_group("enemy_projectiles")
	_col_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	_resolve_arena_bounds()


func setup(
	pos: Vector2,
	vel: Vector2,
	dmg: float = 14.0,
	color: Color = Color(2.4, 0.55, 1.8, 1.0),
	radius: float = 9.0,
	max_life: float = 5.0
) -> void:
	global_position = pos
	velocity = vel
	damage = dmg
	proj_color = color
	hit_radius = radius
	max_lifetime = max_life
	_age = 0.0
	_done = false
	_active = true
	if is_inside_tree():
		add_to_group("enemy_projectiles")
		_resolve_arena_bounds()
	if _col_shape == null:
		_col_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _col_shape != null and _col_shape.shape is CircleShape2D:
		(_col_shape.shape as CircleShape2D).radius = hit_radius
	queue_redraw()


func reset_for_pool() -> void:
	velocity = Vector2.ZERO
	_age = 0.0
	_done = false
	_active = false


func on_pool_acquire() -> void:
	reset_for_pool()
	_active = true
	if not is_in_group("enemy_projectiles"):
		add_to_group("enemy_projectiles")
	_resolve_arena_bounds()
	queue_redraw()


func on_pool_release() -> void:
	_active = false
	if is_in_group("enemy_projectiles"):
		remove_from_group("enemy_projectiles")
	reset_for_pool()


func _resolve_arena_bounds() -> void:
	var tree := get_tree()
	if tree != null and tree.current_scene != null and tree.current_scene.has_method("get_arena_bounds"):
		var b: Variant = tree.current_scene.call("get_arena_bounds")
		if b is Vector2:
			arena_bounds = (b as Vector2) + Vector2(60.0, 60.0)


func _physics_process(delta: float) -> void:
	if not _active or _done:
		return
	_age += delta
	global_position += velocity * delta

	if _age >= max_lifetime:
		_finish_projectile()
		return

	if absf(global_position.x) > arena_bounds.x or absf(global_position.y) > arena_bounds.y:
		_finish_projectile()
		return

	var tree := get_tree()
	if tree != null:
		var thresh_sq := (hit_radius + 14.0) * (hit_radius + 14.0)
		for p in tree.get_nodes_in_group("player"):
			var player := p as Node2D
			if player == null or not is_instance_valid(player):
				continue
			if player.global_position.distance_squared_to(global_position) <= thresh_sq:
				if player.has_method("take_damage"):
					player.call("take_damage", damage, global_position)
				_finish_projectile()
				return

	queue_redraw()


func _on_body_entered(body: Node) -> void:
	if not _active or _done or body == null:
		return
	if body.is_in_group("player"):
		if body.has_method("take_damage"):
			body.call("take_damage", damage, global_position)
		_finish_projectile()
	elif body is StaticBody2D:
		_finish_projectile()


func _finish_projectile() -> void:
	if _done:
		return
	_done = true
	_active = false
	if is_in_group("enemy_projectiles"):
		remove_from_group("enemy_projectiles")
	if has_meta("_pool_owner") and has_meta("_pool_key"):
		var pool := get_meta("_pool_owner") as ObjectPool
		if pool != null and is_instance_valid(pool):
			pool.release(str(get_meta("_pool_key")), self)
			return
	queue_free()


func _draw() -> void:
	var angle := velocity.angle() if velocity.length_squared() > 0.1 else 0.0
	var pts := PackedVector2Array([
		Vector2(hit_radius * 1.35, 0.0).rotated(angle),
		Vector2(0.0, hit_radius * 0.85).rotated(angle),
		Vector2(-hit_radius * 1.1, 0.0).rotated(angle),
		Vector2(0.0, -hit_radius * 0.85).rotated(angle),
	])
	draw_circle(Vector2.ZERO, hit_radius * 1.25, Color(proj_color.r, proj_color.g, proj_color.b, 0.22))
	draw_colored_polygon(pts, proj_color)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(3.0, 2.5, 3.2, 0.95), 1.6)
