extends Node2D
## 对象池化分形电弧节点。

var _vfx_in_idle: bool = false

var elapsed: float = 0.0
var duration: float = 0.14
var width: float = 1.8
var arc_color: Color = Color(0.74, 0.54, 1.0, 0.96)
var points: PackedVector2Array = PackedVector2Array()


func setup(
	from_pos: Vector2,
	to_pos: Vector2,
	p_color: Color,
	p_duration: float = 0.14,
	p_width: float = 1.8,
	p_displace: float = 12.0,
	p_z_index: int = 8
) -> void:
	global_position = from_pos
	arc_color = p_color
	duration = maxf(0.04, p_duration)
	width = maxf(0.8, p_width)
	z_index = p_z_index
	elapsed = 0.0

	var delta := to_pos - from_pos
	if delta.length_squared() < 1.0:
		delta = Vector2.RIGHT * 14.0
	var dir := delta.normalized()
	var perp := Vector2(-dir.y, dir.x)
	var p0 := Vector2.ZERO
	var p4 := delta
	var p2 := delta * 0.5 + perp * randf_range(-p_displace, p_displace)
	var sub_disp := p_displace * 0.55
	var p1 := (p0 + p2) * 0.5 + perp * randf_range(-sub_disp, sub_disp)
	var p3 := (p2 + p4) * 0.5 + perp * randf_range(-sub_disp, sub_disp)
	points = PackedVector2Array([p0, p1, p2, p3, p4])
	queue_redraw()


func reset_pool_state() -> void:
	elapsed = 0.0
	duration = 0.14
	width = 1.8
	z_index = 8
	position = Vector2.ZERO
	rotation = 0.0
	scale = Vector2.ONE
	points.clear()


func step(dt: float) -> bool:
	elapsed += dt
	if elapsed >= duration:
		return false
	queue_redraw()
	return true


func _draw() -> void:
	if points.size() < 2:
		return
	var t := clampf(elapsed / maxf(0.001, duration), 0.0, 1.0)
	var alpha := clampf((1.0 - pow(t, 1.45)) * arc_color.a, 0.0, 1.0)
	if alpha <= 0.005:
		return

	var ink := Color(0.07, 0.06, 0.09, alpha * 0.78)
	var sheath := Color(arc_color.r, arc_color.g, arc_color.b, alpha)
	var core := Color(
		minf(1.0, arc_color.r + 0.36),
		minf(1.0, arc_color.g + 0.36),
		minf(1.0, arc_color.b + 0.36),
		alpha * 0.94
	)
	draw_polyline(points, ink, width + 2.2, true)
	draw_polyline(points, sheath, width + 0.6, true)
	draw_polyline(points, core, maxf(0.9, width * 0.52), true)
