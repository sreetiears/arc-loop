extends Node2D
## 对象池化地面贴花节点：死亡暗斑与焦痕裂纹。

enum Kind {
	DEATH_STAIN,
	SCORCH,
}

var _vfx_in_idle: bool = false

var kind: int = Kind.DEATH_STAIN
var elapsed: float = 0.0
var duration: float = 3.5
var radius: float = 24.0
var tint: Color = Color(0.08, 0.07, 0.10, 0.58)
var outer_poly: PackedVector2Array = PackedVector2Array()
var inner_poly: PackedVector2Array = PackedVector2Array()
var crack_lines: Array[PackedVector2Array] = []


func setup(p_kind: int, world_pos: Vector2, p_radius: float, p_tint: Color, p_duration: float, p_z_index: int) -> void:
	kind = p_kind
	global_position = world_pos
	radius = maxf(8.0, p_radius)
	tint = p_tint
	duration = maxf(0.1, p_duration)
	z_index = p_z_index
	elapsed = 0.0
	rotation = randf_range(0.0, TAU)
	_build_geometry()
	queue_redraw()


func _build_geometry() -> void:
	outer_poly.clear()
	inner_poly.clear()
	crack_lines.clear()

	var pts := 8 if kind == Kind.SCORCH else 7
	for i in range(pts):
		var ang := (TAU / float(pts)) * float(i) + randf_range(-0.14, 0.14)
		var jitter := randf_range(0.76, 1.12) if kind == Kind.SCORCH else randf_range(0.72, 1.06)
		var r_out := radius * jitter
		outer_poly.append(Vector2.from_angle(ang) * r_out)
		inner_poly.append(Vector2.from_angle(ang) * (r_out * 0.56))

	if kind == Kind.SCORCH:
		var crack_count := 4
		for c in range(crack_count):
			var c_ang := (TAU / float(crack_count)) * float(c) + randf_range(-0.35, 0.35)
			var p0 := Vector2.from_angle(c_ang) * (radius * 0.22)
			var p1 := Vector2.from_angle(c_ang + randf_range(-0.2, 0.2)) * (radius * 0.62)
			var p2 := Vector2.from_angle(c_ang + randf_range(-0.25, 0.25)) * (radius * 0.96)
			crack_lines.append(PackedVector2Array([p0, p1, p2]))


func reset_pool_state() -> void:
	elapsed = 0.0
	duration = 3.5
	position = Vector2.ZERO
	rotation = 0.0
	scale = Vector2.ONE
	outer_poly.clear()
	inner_poly.clear()
	crack_lines.clear()


func step(dt: float) -> bool:
	elapsed += dt
	if elapsed >= duration:
		return false
	queue_redraw()
	return true


func _draw() -> void:
	if outer_poly.size() < 3:
		return
	var t := clampf(elapsed / maxf(0.001, duration), 0.0, 1.0)
	var fade := 1.0 - pow(t, 1.45)
	var a := clampf(tint.a * fade, 0.0, 1.0)
	if a <= 0.005:
		return

	var fill_col := Color(tint.r, tint.g, tint.b, a)
	var inner_col := Color(tint.r * 0.68, tint.g * 0.68, tint.b * 0.72, clampf(a * 0.88, 0.0, 1.0))
	var ink_col := Color(0.07, 0.06, 0.09, clampf(a * 0.82, 0.0, 1.0))

	draw_colored_polygon(outer_poly, fill_col)
	var loop_pts := PackedVector2Array(outer_poly)
	loop_pts.append(outer_poly[0])
	draw_polyline(loop_pts, ink_col, 1.6)
	if inner_poly.size() >= 3:
		draw_colored_polygon(inner_poly, inner_col)

	if kind == Kind.SCORCH:
		var crack_col := Color(0.04, 0.04, 0.06, clampf(a * 0.9, 0.0, 1.0))
		for line_pts in crack_lines:
			draw_polyline(line_pts, crack_col, 1.4)
