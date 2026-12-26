extends Node2D
## 对象池化元素地面贴花节点：死亡暗斑、雷击焦痕、熔岩余烬弹坑、冰霜霜裂、反光水渍、草藤苔纹。

enum Kind {
	DEATH_STAIN = 0,
	SCORCH = 1,
	EMBER_CRATER = 2,
	FROST_CRACK = 3,
	WATER_SLICK = 4,
	MOSS_BLOOM = 5,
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
var extra_dots: Array[Vector2] = []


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
	extra_dots.clear()

	var pts := 8 if (kind == Kind.SCORCH or kind == Kind.EMBER_CRATER) else (6 if kind == Kind.FROST_CRACK else 7)
	for i in range(pts):
		var ang := (TAU / float(pts)) * float(i) + randf_range(-0.14, 0.14)
		var jitter := randf_range(0.76, 1.14)
		if kind == Kind.FROST_CRACK:
			jitter = 1.08 if (i % 2 == 0) else 0.78
		elif kind == Kind.WATER_SLICK:
			jitter = randf_range(0.84, 1.12)
		var r_out := radius * jitter
		outer_poly.append(Vector2.from_angle(ang) * r_out)
		inner_poly.append(Vector2.from_angle(ang) * (r_out * 0.56))

	match kind:
		Kind.SCORCH, Kind.EMBER_CRATER:
			var crack_count := 6 if kind == Kind.EMBER_CRATER else 5
			for c in range(crack_count):
				var c_ang := (TAU / float(crack_count)) * float(c) + randf_range(-0.28, 0.28)
				var p0 := Vector2.from_angle(c_ang) * (radius * 0.16)
				var p1 := Vector2.from_angle(c_ang + randf_range(-0.22, 0.22)) * (radius * 0.58)
				var p2 := Vector2.from_angle(c_ang + randf_range(-0.28, 0.28)) * (radius * 1.04)
				crack_lines.append(PackedVector2Array([p0, p1, p2]))
		Kind.FROST_CRACK:
			# 6 放射雪晶冰裂纹 + 侧枝
			for c in range(6):
				var c_ang := (TAU / 6.0) * float(c)
				var d := Vector2.from_angle(c_ang)
				var p0 := d * (radius * 0.12)
				var p1 := d * (radius * 0.62)
				var p2 := d * (radius * 1.08)
				crack_lines.append(PackedVector2Array([p0, p1, p2]))
				var side_l := p1 + Vector2.from_angle(c_ang + 0.58) * (radius * 0.30)
				var side_r := p1 + Vector2.from_angle(c_ang - 0.58) * (radius * 0.30)
				crack_lines.append(PackedVector2Array([side_l, p1, side_r]))
		Kind.WATER_SLICK, Kind.MOSS_BLOOM:
			for d_i in range(4):
				var a := (TAU / 4.0) * float(d_i) + randf_range(-0.4, 0.4)
				extra_dots.append(Vector2.from_angle(a) * (radius * randf_range(0.65, 1.18)))


func reset_pool_state() -> void:
	elapsed = 0.0
	duration = 3.5
	position = Vector2.ZERO
	rotation = 0.0
	scale = Vector2.ONE
	outer_poly.clear()
	inner_poly.clear()
	crack_lines.clear()
	extra_dots.clear()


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

	match kind:
		Kind.SCORCH:
			var crack_col := Color(0.04, 0.04, 0.06, clampf(a * 0.92, 0.0, 1.0))
			var spark_heat := clampf(1.0 - (elapsed / 0.65), 0.0, 1.0)
			for line_pts in crack_lines:
				draw_polyline(line_pts, crack_col, 1.7)
				if spark_heat > 0.02:
					draw_polyline(line_pts, Color(0.76, 0.44, 1.0, spark_heat * a * 0.90), 1.0)
		Kind.EMBER_CRATER:
			# 前 1.8s 裂纹呈红热余烬缓慢冷却为焦炭黑
			var heat := clampf(1.0 - (elapsed / 1.8), 0.0, 1.0)
			var pulse := 0.82 + 0.18 * sin(elapsed * 8.0)
			var crack_dark := Color(0.06, 0.04, 0.05, clampf(a * 0.92, 0.0, 1.0))
			var ember_col := Color(1.0, 0.44, 0.14, clampf(heat * pulse * a * 1.15, 0.0, 0.92))
			var ember_core := Color(1.0, 0.86, 0.36, clampf(heat * heat * a * 1.1, 0.0, 0.92))
			for line_pts in crack_lines:
				draw_polyline(line_pts, crack_dark, 2.2)
				if heat > 0.02:
					draw_polyline(line_pts, ember_col, 1.5)
					draw_polyline(line_pts, ember_core, 0.75)
		Kind.FROST_CRACK:
			var frost_rim := Color(0.90, 0.98, 1.0, clampf(a * 0.95, 0.0, 0.92))
			var frost_ink := Color(0.14, 0.24, 0.34, clampf(a * 0.78, 0.0, 0.80))
			for line_pts in crack_lines:
				draw_polyline(line_pts, frost_ink, 2.4)
				draw_polyline(line_pts, frost_rim, 1.3)
		Kind.WATER_SLICK:
			var sheen := Color(0.76, 0.94, 1.0, clampf(a * 0.75, 0.0, 0.72))
			draw_arc(Vector2.ZERO, radius * 0.62, -PI * 0.80, -PI * 0.20, 10, sheen, 1.6)
			for dp in extra_dots:
				draw_circle(dp, maxf(2.2, radius * 0.12), fill_col)
				draw_arc(dp, maxf(2.2, radius * 0.12), 0.0, TAU, 10, ink_col, 1.0)
		Kind.MOSS_BLOOM:
			var leaf_hi := Color(0.76, 1.0, 0.48, clampf(a * 0.88, 0.0, 0.85))
			for dp in extra_dots:
				draw_circle(dp, maxf(2.4, radius * 0.13), ink_col)
				draw_circle(dp, maxf(1.5, radius * 0.09), leaf_hi)
