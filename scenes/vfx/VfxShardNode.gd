extends Node2D
## 对象池化几何碎屑/火花/冰晶/火苗/水滴/叶瓣/月刃/烟团粒子节点（支持速度拉伸、生命周期变色与伪 3D 抛物线弹跳）。

enum Shape {
	POLYGON_SHARD = 0,
	SPARK = 1,
	DUST = 2,
	CRYSTAL = 3,
	FLAME = 4,
	DROPLET = 5,
	LEAF = 6,
	CRESCENT = 7,
	PUFF = 8,
}

var _vfx_in_idle: bool = false

var shape_kind: int = Shape.POLYGON_SHARD
var elapsed: float = 0.0
var duration: float = 0.38
var vel: Vector2 = Vector2.ZERO
var damping: float = 5.5
var ang_vel: float = 0.0
var shard_color: Color = Color(0.88, 0.28, 0.34, 1.0)
var base_size: float = 5.0
var z_height: float = 0.0
var z_vel: float = 0.0
var z_gravity: float = 420.0
var _has_bounce: bool = false
var _bounced_once: bool = false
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
	p_z_index: int,
	p_bounce_vz: float = 0.0
) -> void:
	shape_kind = p_shape
	global_position = world_pos
	vel = p_vel
	shard_color = p_color
	base_size = maxf(2.0, p_size)
	duration = maxf(0.06, p_duration)
	damping = maxf(0.0, p_damping)
	ang_vel = p_ang_vel
	z_index = p_z_index
	elapsed = 0.0
	z_height = 0.0
	z_vel = p_bounce_vz
	_has_bounce = p_bounce_vz > 1.0
	_bounced_once = false
	if _has_bounce:
		z_height = 2.0
	if p_shape == Shape.SPARK or p_shape == Shape.DROPLET:
		rotation = p_vel.angle() if p_vel.length_squared() > 0.001 else randf_range(0.0, TAU)
	elif p_shape == Shape.FLAME:
		rotation = p_vel.angle() if p_vel.length_squared() > 0.001 else (-PI * 0.5)
	else:
		rotation = randf_range(0.0, TAU)
	_build_shape(base_size)
	queue_redraw()


func _build_shape(sz: float) -> void:
	poly.clear()
	poly_loop.clear()
	inner_poly.clear()
	match shape_kind:
		Shape.SPARK:
			poly = PackedVector2Array([
				Vector2(sz * 1.65, 0.0),
				Vector2(0.0, sz * 0.38),
				Vector2(-sz * 1.25, 0.0),
				Vector2(0.0, -sz * 0.38),
			])
			inner_poly = PackedVector2Array([
				Vector2(sz * 1.05, 0.0),
				Vector2(0.0, sz * 0.18),
				Vector2(-sz * 0.72, 0.0),
				Vector2(0.0, -sz * 0.18),
			])
		Shape.CRYSTAL:
			poly = PackedVector2Array([
				Vector2(sz * 1.48, 0.0),
				Vector2(sz * 0.18, sz * 0.64),
				Vector2(-sz * 1.24, 0.0),
				Vector2(sz * 0.18, -sz * 0.64),
			])
			inner_poly = PackedVector2Array([
				Vector2(sz * 0.88, 0.0),
				Vector2(sz * 0.10, sz * 0.28),
				Vector2(-sz * 0.68, 0.0),
				Vector2(sz * 0.10, -sz * 0.28),
			])
		Shape.FLAME:
			poly = PackedVector2Array([
				Vector2(sz * 1.50, 0.0),
				Vector2(-sz * 0.55, sz * 0.66),
				Vector2(-sz * 1.00, 0.0),
				Vector2(-sz * 0.55, -sz * 0.66),
			])
			inner_poly = PackedVector2Array([
				Vector2(sz * 0.82, 0.0),
				Vector2(-sz * 0.32, sz * 0.32),
				Vector2(-sz * 0.55, 0.0),
				Vector2(-sz * 0.32, -sz * 0.32),
			])
		Shape.DROPLET:
			poly = PackedVector2Array([
				Vector2(sz * 1.35, 0.0),
				Vector2(sz * 0.20, sz * 0.62),
				Vector2(-sz * 0.72, sz * 0.52),
				Vector2(-sz * 1.05, 0.0),
				Vector2(-sz * 0.72, -sz * 0.52),
				Vector2(sz * 0.20, -sz * 0.62),
			])
			inner_poly = PackedVector2Array([
				Vector2(sz * 0.45, -sz * 0.14),
				Vector2(-sz * 0.15, sz * 0.14),
				Vector2(-sz * 0.45, -sz * 0.12),
			])
		Shape.LEAF:
			poly = PackedVector2Array([
				Vector2(sz * 1.38, 0.0),
				Vector2(sz * 0.28, sz * 0.66),
				Vector2(-sz * 0.62, sz * 0.42),
				Vector2(-sz * 1.10, 0.0),
				Vector2(-sz * 0.62, -sz * 0.42),
				Vector2(sz * 0.28, -sz * 0.66),
			])
		Shape.CRESCENT:
			poly = PackedVector2Array([
				Vector2(sz * 0.90, -sz * 1.15),
				Vector2(sz * 1.30, 0.0),
				Vector2(sz * 0.90, sz * 1.15),
				Vector2(sz * 0.35, sz * 0.42),
				Vector2(sz * 0.55, 0.0),
				Vector2(sz * 0.35, -sz * 0.42),
			])
		Shape.PUFF:
			var p_sides := 8
			for i in range(p_sides):
				var ang := (TAU / float(p_sides)) * float(i)
				var r_m := sz * (1.08 if (i % 2 == 0) else 0.88)
				poly.append(Vector2.from_angle(ang) * r_m)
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
	z_height = 0.0
	z_vel = 0.0
	_has_bounce = false
	_bounced_once = false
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
	if _has_bounce:
		z_vel -= z_gravity * dt
		z_height += z_vel * dt
		if z_height <= 0.0:
			z_height = 0.0
			if not _bounced_once and absf(z_vel) > 35.0:
				_bounced_once = true
				z_vel = -z_vel * 0.44
				vel *= 0.62
				ang_vel *= 0.55
			else:
				z_vel = 0.0
				vel *= 0.72
				ang_vel *= 0.35
	if shape_kind == Shape.SPARK or shape_kind == Shape.DROPLET:
		if vel.length_squared() > 9.0:
			rotation = vel.angle()
	else:
		rotation += ang_vel * dt
	queue_redraw()
	return true


func _draw() -> void:
	if poly.size() < 3:
		return
	var t := clampf(elapsed / maxf(0.001, duration), 0.0, 1.0)
	var fade := 1.0 if t < 0.42 else clampf(1.0 - ((t - 0.42) / 0.58), 0.0, 1.0)
	var a := clampf(shard_color.a * fade, 0.0, 1.0)
	if a <= 0.005:
		return

	# 伪 3D 弹跳落地投影（贴地绘于节点原点，本体按 z_height 向上抬升）
	var y_off := Vector2.ZERO
	if _has_bounce:
		var shadow_scale := clampf(1.0 - (z_height / 48.0), 0.45, 1.0)
		draw_circle(Vector2.ZERO, maxf(1.8, base_size * 0.65 * shadow_scale), Color(0.04, 0.03, 0.06, a * 0.34))
		y_off = Vector2(0.0, -z_height).rotated(-rotation)

	# 速度拉伸与烟团微膨胀缩放
	var sx := 1.0
	var sy := 1.0
	if shape_kind == Shape.SPARK:
		var spd := vel.length()
		sx = clampf(1.0 + spd / 165.0, 0.85, 2.35)
		sy = clampf(1.0 / sqrt(sx), 0.60, 1.0)
	elif shape_kind == Shape.DROPLET:
		var spd_d := vel.length()
		sx = clampf(1.0 + spd_d / 240.0, 0.90, 1.75)
		sy = clampf(1.0 / sqrt(sx), 0.72, 1.0)
	elif shape_kind == Shape.PUFF:
		var puff_s := lerpf(0.62, 1.52, 1.0 - pow(1.0 - t, 2.0))
		sx = puff_s
		sy = puff_s
	elif shape_kind == Shape.FLAME:
		var fl_s := lerpf(1.12, 0.58, t)
		sx = fl_s
		sy = fl_s

	# 生命周期色彩演进：前 20% 白热初闪，后段向深炭/本色沉降
	var draw_rgb := Color(shard_color.r, shard_color.g, shard_color.b, a)
	if shape_kind == Shape.SPARK or shape_kind == Shape.FLAME:
		if t < 0.20:
			var ht := 1.0 - (t / 0.20)
			draw_rgb = draw_rgb.lerp(Color(1.0, 0.98, 0.88, a), ht * 0.65)
		elif t > 0.65:
			var ct := (t - 0.65) / 0.35
			draw_rgb = draw_rgb.lerp(Color(0.28, 0.14, 0.14, a), ct * 0.50)

	var ink := Color(0.07, 0.06, 0.09, a * (0.72 if shape_kind == Shape.PUFF else 0.94))
	var need_xform := (y_off.length_squared() > 0.0001 or absf(sx - 1.0) > 0.001 or absf(sy - 1.0) > 0.001)
	if need_xform:
		draw_set_transform(y_off, 0.0, Vector2(sx, sy))

	draw_colored_polygon(poly, draw_rgb)
	if shape_kind == Shape.CRYSTAL and inner_poly.size() >= 3:
		draw_colored_polygon(inner_poly, Color(0.98, 1.0, 1.0, a * 0.92))
	elif shape_kind == Shape.FLAME and inner_poly.size() >= 3:
		draw_colored_polygon(inner_poly, Color(1.0, 0.94, 0.52, a * 0.94))
	elif shape_kind == Shape.SPARK and inner_poly.size() >= 3:
		draw_colored_polygon(inner_poly, Color(1.0, 0.99, 0.92, a * 0.94))
	elif shape_kind == Shape.DROPLET and inner_poly.size() >= 3:
		draw_colored_polygon(inner_poly, Color(0.90, 0.98, 1.0, a * 0.90))
	elif shape_kind == Shape.LEAF:
		draw_line(Vector2(-base_size * 0.72, 0.0), Vector2(base_size * 0.85, 0.0), Color(0.94, 1.0, 0.58, a * 0.88), 1.2)

	var stroke_w := 1.7 if (shape_kind == Shape.POLYGON_SHARD or shape_kind == Shape.CRYSTAL) else 1.4
	draw_polyline(poly_loop, ink, stroke_w)

	if need_xform:
		draw_set_transform(Vector2.ZERO)
