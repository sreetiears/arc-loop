extends Node2D
## 对象池化几何碎屑/火花/冰晶/火苗粒子节点。

enum Shape {
	POLYGON_SHARD,
	SPARK,
	DUST,
	CRYSTAL,
	FLAME,
}

var _vfx_in_idle: bool = false

var shape_kind: int = Shape.POLYGON_SHARD
var elapsed: float = 0.0
var duration: float = 0.38
var vel: Vector2 = Vector2.ZERO
var damping: float = 5.5
var ang_vel: float = 0.0
var shard_color: Color = Color(0.88, 0.28, 0.34, 1.0)
var poly: PackedVector2Array = PackedVector2Array()
var poly_loop: PackedVector2Array = PackedVector2Array()
var inner_poly: PackedVector2Array = PackedVector2Array()


func setup(
	p_shape: int,
	world_pos: Vector2,
	p_vel: Vector2,
	p_size: float,
	p_color: Color,
	p_duration: float,
	p_damping: float,
	p_ang_vel: float,
	p_z_index: int
) -> void:
	shape_kind = p_shape
	global_position = world_pos
	vel = p_vel
	shard_color = p_color
	duration = maxf(0.06, p_duration)
	damping = maxf(0.0, p_damping)
	ang_vel = p_ang_vel
	z_index = p_z_index
	elapsed = 0.0
	if p_shape == Shape.SPARK:
		rotation = p_vel.angle() if p_vel.length_squared() > 0.001 else randf_range(0.0, TAU)
	elif p_shape == Shape.FLAME:
		rotation = p_vel.angle() if p_vel.length_squared() > 0.001 else (-PI * 0.5)
	else:
		rotation = randf_range(0.0, TAU)
	_build_shape(maxf(2.0, p_size))
	queue_redraw()


func _build_shape(sz: float) -> void:
	poly.clear()
	poly_loop.clear()
	inner_poly.clear()
	match shape_kind:
		Shape.SPARK:
			poly = PackedVector2Array([
				Vector2(sz * 1.45, 0.0),
				Vector2(0.0, sz * 0.42),
				Vector2(-sz * 1.10, 0.0),
				Vector2(0.0, -sz * 0.42),
			])
		Shape.CRYSTAL:
			poly = PackedVector2Array([
				Vector2(sz * 1.38, 0.0),
				Vector2(0.0, sz * 0.62),
				Vector2(-sz * 1.18, 0.0),
				Vector2(0.0, -sz * 0.62),
			])
			inner_poly = PackedVector2Array([
				Vector2(sz * 0.78, 0.0),
				Vector2(0.0, sz * 0.28),
				Vector2(-sz * 0.65, 0.0),
				Vector2(0.0, -sz * 0.28),
			])
		Shape.FLAME:
			poly = PackedVector2Array([
				Vector2(sz * 1.42, 0.0),
				Vector2(-sz * 0.58, sz * 0.62),
				Vector2(-sz * 0.96, 0.0),
				Vector2(-sz * 0.58, -sz * 0.62),
			])
			inner_poly = PackedVector2Array([
				Vector2(sz * 0.75, 0.0),
				Vector2(-sz * 0.35, sz * 0.30),
				Vector2(-sz * 0.55, 0.0),
				Vector2(-sz * 0.35, -sz * 0.30),
			])
		Shape.DUST:
			var sides := 5
			for i in range(sides):
				var ang := (TAU / float(sides)) * float(i) + randf_range(-0.18, 0.18)
				poly.append(Vector2.from_angle(ang) * (sz * randf_range(0.75, 1.15)))
		_:
			var verts := randi_range(4, 5)
			for i in range(verts):
				var ang := (TAU / float(verts)) * float(i) + randf_range(-0.22, 0.22)
				poly.append(Vector2.from_angle(ang) * (sz * randf_range(0.68, 1.18)))
	poly_loop = PackedVector2Array(poly)
	if not poly.is_empty():
		poly_loop.append(poly[0])


func reset_pool_state() -> void:
	elapsed = 0.0
	duration = 0.38
	vel = Vector2.ZERO
	ang_vel = 0.0
	position = Vector2.ZERO
	rotation = 0.0
	scale = Vector2.ONE
	poly.clear()
	poly_loop.clear()
	inner_poly.clear()


func step(dt: float) -> bool:
	elapsed += dt
	if elapsed >= duration:
		return false
	position += vel * dt
	if damping > 0.0:
		vel *= exp(-damping * dt)
	rotation += ang_vel * dt
	queue_redraw()
	return true


func _draw() -> void:
	if poly.size() < 3:
		return
	var t := clampf(elapsed / maxf(0.001, duration), 0.0, 1.0)
	var fade := 1.0 if t < 0.45 else clampf(1.0 - ((t - 0.45) / 0.55), 0.0, 1.0)
	var a := clampf(shard_color.a * fade, 0.0, 1.0)
	if a <= 0.005:
		return
	var fill := Color(shard_color.r, shard_color.g, shard_color.b, a)
	var ink := Color(0.07, 0.06, 0.09, a)
	draw_colored_polygon(poly, fill)
	if shape_kind == Shape.CRYSTAL and inner_poly.size() >= 3:
		draw_colored_polygon(inner_poly, Color(0.92, 0.98, 1.0, a * 0.85))
	elif shape_kind == Shape.FLAME and inner_poly.size() >= 3:
		draw_colored_polygon(inner_poly, Color(1.0, 0.90, 0.42, a * 0.90))
	draw_polyline(poly_loop, ink, 1.6 if (shape_kind == Shape.POLYGON_SHARD or shape_kind == Shape.CRYSTAL) else 1.4)
