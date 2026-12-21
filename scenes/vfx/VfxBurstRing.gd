class_name VfxBurstRing
extends Node2D
## 纯 2D _draw() 爆发特效节点：支持圆环/透视椭圆波、4向星芒、收缩符文召唤环、六边形破盾晶格、断线火花与回缩双电丝。

enum Mode {
	RING,
	SUMMON_RUNE,
	SHIELD_HEX,
	ROPE_CUT,
	STAR_BURST,
	ICE_HEX,
	VAPOR_RINGS,
	MELT_SLASH,
	SWIRL_BLADES,
	LEAF_VEIN,
	BLOOM_PETALS,
	IMPACT_FLARE,
}

const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)

var _vfx_in_idle: bool = false

var mode: int = Mode.RING
var elapsed: float = 0.0
var duration: float = 0.28
var start_radius: float = 12.0
var end_radius: float = 48.0
var ring_color: Color = Color(0.65, 0.90, 1.0, 0.90)
var accent_color: Color = Color(1.0, 0.88, 0.45, 1.0)
var secondary_color: Color = Color(0.92, 0.98, 1.0, 1.0)
var ring_scale_y: float = 1.0
var with_starburst: bool = false
var base_rotation: float = 0.0
var cut_dir: Vector2 = Vector2.RIGHT
var detail_count: int = 8


func setup_ring(
	world_pos: Vector2,
	p_start_r: float,
	p_end_r: float,
	p_color: Color,
	p_duration: float = 0.28,
	p_scale_y: float = 1.0,
	p_z_index: int = 7,
	p_starburst: bool = false
) -> void:
	mode = Mode.RING
	global_position = world_pos
	start_radius = maxf(2.0, p_start_r)
	end_radius = maxf(2.0, p_end_r)
	ring_color = p_color
	duration = maxf(0.05, p_duration)
	ring_scale_y = clampf(p_scale_y, 0.25, 2.0)
	z_index = p_z_index
	with_starburst = p_starburst
	base_rotation = randf_range(0.0, TAU)
	elapsed = 0.0
	queue_redraw()


func setup_summon(
	world_pos: Vector2,
	p_radius: float = 34.0,
	p_color: Color = Color(0.86, 0.54, 0.94, 0.92),
	p_duration: float = 0.32,
	p_z_index: int = 7
) -> void:
	mode = Mode.SUMMON_RUNE
	global_position = world_pos
	start_radius = maxf(12.0, p_radius)
	end_radius = maxf(4.0, p_radius * 0.16)
	ring_color = p_color
	duration = maxf(0.05, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(0.0, TAU)
	elapsed = 0.0
	queue_redraw()


func setup_shield_hex(
	world_pos: Vector2,
	p_radius: float = 24.0,
	p_color: Color = Color(0.94, 0.76, 0.34, 0.95),
	p_duration: float = 0.30,
	p_z_index: int = 9
) -> void:
	mode = Mode.SHIELD_HEX
	global_position = world_pos
	start_radius = maxf(10.0, p_radius * 0.85)
	end_radius = maxf(24.0, p_radius * 2.25)
	ring_color = p_color
	duration = maxf(0.05, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(0.0, PI / 3.0)
	elapsed = 0.0
	queue_redraw()


func setup_rope_cut(
	world_pos: Vector2,
	p_duration: float = 0.28,
	p_z_index: int = 9
) -> void:
	mode = Mode.ROPE_CUT
	global_position = world_pos
	start_radius = 8.0
	end_radius = 44.0
	ring_color = Color(1.0, 0.34, 0.52, 0.95)
	duration = maxf(0.05, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(0.0, PI)
	cut_dir = Vector2.from_angle(base_rotation)
	elapsed = 0.0
	queue_redraw()


func setup_star_burst(
	world_pos: Vector2,
	p_start_r: float,
	p_end_r: float,
	p_color: Color,
	p_core_color: Color = Color(1.0, 0.88, 0.38, 0.98),
	p_points: int = 9,
	p_duration: float = 0.30,
	p_z_index: int = 8
) -> void:
	mode = Mode.STAR_BURST
	global_position = world_pos
	start_radius = maxf(4.0, p_start_r)
	end_radius = maxf(8.0, p_end_r)
	ring_color = p_color
	accent_color = p_core_color
	detail_count = clampi(p_points, 6, 12)
	duration = maxf(0.05, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(0.0, TAU)
	elapsed = 0.0
	queue_redraw()


func setup_ice_hex(
	world_pos: Vector2,
	p_start_r: float,
	p_end_r: float,
	p_color: Color = Color(0.56, 0.90, 1.0, 0.95),
	p_duration: float = 0.32,
	p_z_index: int = 8
) -> void:
	mode = Mode.ICE_HEX
	global_position = world_pos
	start_radius = maxf(4.0, p_start_r)
	end_radius = maxf(8.0, p_end_r)
	ring_color = p_color
	secondary_color = Color(0.92, 0.98, 1.0, 0.96)
	duration = maxf(0.05, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(0.0, PI / 3.0)
	elapsed = 0.0
	queue_redraw()


func setup_vapor_rings(
	world_pos: Vector2,
	p_start_r: float,
	p_end_r: float,
	p_color: Color = Color(1.0, 0.62, 0.32, 0.90),
	p_secondary_color: Color = Color(0.45, 0.84, 1.0, 0.90),
	p_duration: float = 0.36,
	p_z_index: int = 8
) -> void:
	mode = Mode.VAPOR_RINGS
	global_position = world_pos
	start_radius = maxf(4.0, p_start_r)
	end_radius = maxf(8.0, p_end_r)
	ring_color = p_color
	secondary_color = p_secondary_color
	accent_color = Color(0.98, 0.96, 0.92, 0.92)
	detail_count = 3
	duration = maxf(0.05, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(-0.4, 0.4)
	elapsed = 0.0
	queue_redraw()


func setup_melt_slash(
	world_pos: Vector2,
	p_start_r: float,
	p_end_r: float,
	p_color: Color = Color(1.0, 0.40, 0.24, 0.96),
	p_core_color: Color = Color(1.0, 0.88, 0.42, 0.98),
	p_duration: float = 0.28,
	p_z_index: int = 8
) -> void:
	mode = Mode.MELT_SLASH
	global_position = world_pos
	start_radius = maxf(4.0, p_start_r)
	end_radius = maxf(8.0, p_end_r)
	ring_color = p_color
	accent_color = p_core_color
	duration = maxf(0.05, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(-0.35, 0.35) + (PI * 0.25)
	elapsed = 0.0
	queue_redraw()


func setup_swirl_blades(
	world_pos: Vector2,
	p_start_r: float,
	p_end_r: float,
	p_color: Color = Color(0.42, 0.94, 0.78, 0.95),
	p_duration: float = 0.34,
	p_z_index: int = 8
) -> void:
	mode = Mode.SWIRL_BLADES
	global_position = world_pos
	start_radius = maxf(4.0, p_start_r)
	end_radius = maxf(8.0, p_end_r)
	ring_color = p_color
	secondary_color = Color(0.95, 0.99, 1.0, 0.95)
	detail_count = 3
	duration = maxf(0.05, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(0.0, TAU)
	elapsed = 0.0
	queue_redraw()


func setup_leaf_vein(
	world_pos: Vector2,
	p_radius: float = 40.0,
	p_color: Color = Color(0.45, 0.96, 0.56, 0.96),
	p_duration: float = 0.28,
	p_z_index: int = 8
) -> void:
	mode = Mode.LEAF_VEIN
	global_position = world_pos
	start_radius = maxf(6.0, p_radius * 0.35)
	end_radius = maxf(14.0, p_radius)
	ring_color = p_color
	accent_color = Color(0.84, 1.0, 0.62, 0.98)
	duration = maxf(0.05, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(-PI * 0.35, PI * 0.35) - PI * 0.5
	elapsed = 0.0
	queue_redraw()


func setup_bloom_petals(
	world_pos: Vector2,
	p_start_r: float,
	p_end_r: float,
	p_color: Color = Color(0.42, 0.92, 0.48, 0.95),
	p_secondary_color: Color = Color(0.76, 0.98, 0.52, 0.95),
	p_duration: float = 0.34,
	p_z_index: int = 8
) -> void:
	mode = Mode.BLOOM_PETALS
	global_position = world_pos
	start_radius = maxf(4.0, p_start_r)
	end_radius = maxf(8.0, p_end_r)
	ring_color = p_color
	secondary_color = p_secondary_color
	detail_count = 6
	duration = maxf(0.05, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(0.0, TAU)
	elapsed = 0.0
	queue_redraw()


func setup_impact_flare(
	world_pos: Vector2,
	p_radius: float = 58.0,
	p_color: Color = Color(1.0, 0.72, 0.28, 0.96),
	p_duration: float = 0.22,
	p_z_index: int = 9
) -> void:
	mode = Mode.IMPACT_FLARE
	global_position = world_pos
	start_radius = maxf(10.0, p_radius * 0.28)
	end_radius = maxf(24.0, p_radius)
	ring_color = p_color
	accent_color = Color(minf(1.0, p_color.r + 0.30), minf(1.0, p_color.g + 0.30), minf(1.0, p_color.b + 0.30), 0.98)
	secondary_color = Color(0.98, 0.95, 0.88, 0.96)
	detail_count = 8
	duration = maxf(0.08, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(0.0, PI * 0.5)
	elapsed = 0.0
	queue_redraw()


func reset_pool_state() -> void:
	mode = Mode.RING
	elapsed = 0.0
	duration = 0.28
	start_radius = 12.0
	end_radius = 48.0
	ring_color = Color(0.65, 0.90, 1.0, 0.90)
	accent_color = Color(1.0, 0.88, 0.45, 1.0)
	secondary_color = Color(0.92, 0.98, 1.0, 1.0)
	ring_scale_y = 1.0
	with_starburst = false
	base_rotation = 0.0
	cut_dir = Vector2.RIGHT
	detail_count = 8
	z_index = 7
	position = Vector2.ZERO
	rotation = 0.0
	scale = Vector2.ONE


func step(dt: float) -> bool:
	elapsed += dt
	if elapsed >= duration:
		return false
	queue_redraw()
	return true


func _draw() -> void:
	var t := clampf(elapsed / maxf(0.001, duration), 0.0, 1.0)
	var ease_out := 1.0 - pow(1.0 - t, 2.2)
	var alpha := clampf((1.0 - pow(t, 1.75)) * ring_color.a, 0.0, 1.0)
	if alpha <= 0.005:
		return

	var ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, alpha)
	var col := Color(ring_color.r, ring_color.g, ring_color.b, alpha)

	match mode:
		Mode.RING:
			_draw_ring_mode(t, ease_out, alpha, ink, col)
		Mode.SUMMON_RUNE:
			_draw_summon_mode(t, ease_out, alpha, ink, col)
		Mode.SHIELD_HEX:
			_draw_shield_hex_mode(t, ease_out, alpha, ink, col)
		Mode.ROPE_CUT:
			_draw_rope_cut_mode(t, ease_out, alpha, ink, col)
		Mode.STAR_BURST:
			_draw_star_burst_mode(t, ease_out, alpha, ink, col)
		Mode.ICE_HEX:
			_draw_ice_hex_mode(t, ease_out, alpha, ink, col)
		Mode.VAPOR_RINGS:
			_draw_vapor_rings_mode(t, ease_out, alpha, ink, col)
		Mode.MELT_SLASH:
			_draw_melt_slash_mode(t, ease_out, alpha, ink, col)
		Mode.SWIRL_BLADES:
			_draw_swirl_blades_mode(t, ease_out, alpha, ink, col)
		Mode.LEAF_VEIN:
			_draw_leaf_vein_mode(t, ease_out, alpha, ink, col)
		Mode.BLOOM_PETALS:
			_draw_bloom_petals_mode(t, ease_out, alpha, ink, col)
		Mode.IMPACT_FLARE:
			_draw_impact_flare_mode(t, ease_out, alpha, ink, col)


func _draw_ring_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	var r := lerpf(start_radius, end_radius, ease_out)
	var stroke := lerpf(4.2, 1.2, t)
	var use_scale := absf(ring_scale_y - 1.0) > 0.001
	if use_scale:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, ring_scale_y))

	draw_arc(Vector2.ZERO, r, 0.0, TAU, 28, ink, stroke + 2.0)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 28, col, stroke)
	if r > 10.0:
		var inner_col := Color(col.r, col.g, col.b, alpha * 0.52)
		draw_arc(Vector2.ZERO, r * 0.74, 0.0, TAU, 22, inner_col, maxf(1.0, stroke * 0.5))

	if use_scale:
		draw_set_transform(Vector2.ZERO)

	if with_starburst:
		var ray_len := maxf(12.0, end_radius * 0.58) * (1.0 - t * 0.55)
		var star_alpha := clampf(alpha * 1.05, 0.0, 1.0)
		var star_ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, star_alpha)
		var star_core := Color(
			minf(1.0, col.r + 0.25),
			minf(1.0, col.g + 0.25),
			minf(1.0, col.b + 0.25),
			star_alpha
		)
		for i in range(4):
			var ang := float(i) * (PI * 0.5)
			var tip := Vector2.from_angle(ang) * ray_len
			draw_line(Vector2.ZERO, tip, star_ink, 3.6)
			draw_line(Vector2.ZERO, tip, star_core, 1.8)
		var c_r := maxf(2.2, 5.2 * (1.0 - t * 0.6))
		var core_poly := PackedVector2Array([
			Vector2(0.0, -c_r),
			Vector2(c_r, 0.0),
			Vector2(0.0, c_r),
			Vector2(-c_r, 0.0),
		])
		draw_colored_polygon(core_poly, star_core)
		draw_polyline(PackedVector2Array([core_poly[0], core_poly[1], core_poly[2], core_poly[3], core_poly[0]]), star_ink, 1.4)


func _draw_summon_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	var r := lerpf(start_radius, end_radius, ease_out)
	var rot := base_rotation + t * PI * 1.15
	var stroke := lerpf(3.0, 1.6, t)

	# 外收缩符文环（深墨描边 + 紫霓色环）
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, ink, stroke + 2.0)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, col, stroke)

	# 旋转内框八角/菱形与 4 向符文刻度
	var diamond := PackedVector2Array()
	for i in range(4):
		var ang := rot + float(i) * (PI * 0.5)
		var p := Vector2.from_angle(ang)
		diamond.append(p * (r * 0.78))
		draw_line(p * (r * 0.66), p * (r * 1.12), ink, 3.2)
		draw_line(p * (r * 0.66), p * (r * 1.12), Color(col.r, col.g, col.b, alpha * 0.92), 1.6)
	diamond.append(diamond[0])
	draw_polyline(diamond, ink, 2.6)
	draw_polyline(diamond, Color(minf(1.0, col.r + 0.1), minf(1.0, col.g + 0.18), minf(1.0, col.b + 0.05), alpha * 0.85), 1.3)


func _draw_shield_hex_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	var r := lerpf(start_radius, end_radius, ease_out)
	var rot := base_rotation + t * 0.45
	var gap_shift := t * 7.5
	var stroke := lerpf(3.8, 1.4, t)

	for i in range(6):
		var a0 := rot + float(i) * (TAU / 6.0)
		var a1 := rot + float(i + 1) * (TAU / 6.0)
		var mid_dir := Vector2.from_angle((a0 + a1) * 0.5)
		var p0 := Vector2.from_angle(a0) * r + mid_dir * gap_shift
		var p1 := Vector2.from_angle(a1) * r + mid_dir * gap_shift
		draw_line(p0, p1, ink, stroke + 2.2)
		draw_line(p0, p1, col, stroke)

		# 晶格内部短裂纹辐条
		var inner_p := mid_dir * (r * 0.55 + gap_shift * 0.6)
		var outer_p := mid_dir * (r * 0.95 + gap_shift)
		draw_line(inner_p, outer_p, ink, 2.4)
		draw_line(inner_p, outer_p, Color(1.0, 0.94, 0.72, alpha * 0.85), 1.2)


func _draw_rope_cut_mode(t: float, ease_out: float, alpha: float, ink: Color, _col: Color) -> void:
	var red_flash := Color(1.0, 0.34, 0.48, alpha)
	var violet_arc := Color(0.84, 0.38, 0.96, alpha)

	# 1. 短路爆闪星芒（前段明亮，随后快速收敛）
	var flash_r := lerpf(6.0, 26.0, ease_out) * (1.0 - t * 0.45)
	if flash_r > 2.0:
		for i in range(6):
			var ang := base_rotation + float(i) * (TAU / 6.0)
			var len_scale := 1.0 if i % 2 == 0 else 0.68
			var tip := Vector2.from_angle(ang) * (flash_r * len_scale)
			draw_line(Vector2.ZERO, tip, ink, 3.6)
			draw_line(Vector2.ZERO, tip, red_flash if i % 2 == 0 else violet_arc, 1.8)
		draw_circle(Vector2.ZERO, maxf(2.5, 6.5 * (1.0 - t)), ink)
		draw_circle(Vector2.ZERO, maxf(1.5, 4.2 * (1.0 - t)), Color(1.0, 0.86, 0.92, alpha))

	# 2. 两段反向回缩电丝
	var gap := lerpf(5.0, 24.0, ease_out)
	var wire_len := lerpf(30.0, 6.0, ease_out)
	for sign_val: float in [-1.0, 1.0]:
		var dir: Vector2 = cut_dir * sign_val
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var p0: Vector2 = dir * gap
		var p1: Vector2 = dir * (gap + wire_len * 0.35) + perp * (5.5 * sign_val * (1.0 - t * 0.5))
		var p2: Vector2 = dir * (gap + wire_len * 0.70) - perp * (4.5 * sign_val * (1.0 - t * 0.5))
		var p3: Vector2 = dir * (gap + wire_len)
		var pts := PackedVector2Array([p0, p1, p2, p3])
		draw_polyline(pts, ink, 4.0)
		draw_polyline(pts, violet_arc, 2.2)
		draw_polyline(pts, Color(1.0, 0.78, 0.90, alpha * 0.85), 1.0)


func _draw_star_burst_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	var pts_n := clampi(detail_count, 6, 12)
	var outer_r := lerpf(start_radius * 0.75, end_radius * 0.90, ease_out) * (1.0 - t * 0.25)
	var inner_r := outer_r * 0.42
	var core_outer_r := outer_r * 0.56
	var core_inner_r := outer_r * 0.22

	var star_poly := PackedVector2Array()
	var core_poly := PackedVector2Array()
	var total_verts := pts_n * 2
	for i in range(total_verts):
		var ang := base_rotation + (TAU / float(total_verts)) * float(i)
		var is_tip := (i % 2 == 0)
		var r_v := outer_r if is_tip else inner_r
		var c_v := core_outer_r if is_tip else core_inner_r
		var dir := Vector2.from_angle(ang)
		star_poly.append(dir * r_v)
		core_poly.append(dir * c_v)

	if star_poly.size() >= 3:
		var loop_star := PackedVector2Array(star_poly)
		loop_star.append(star_poly[0])
		draw_colored_polygon(star_poly, col)
		draw_polyline(loop_star, ink, 2.2)

	if core_poly.size() >= 3:
		var core_col := Color(accent_color.r, accent_color.g, accent_color.b, alpha)
		var loop_core := PackedVector2Array(core_poly)
		loop_core.append(core_poly[0])
		draw_colored_polygon(core_poly, core_col)
		draw_polyline(loop_core, ink, 1.4)


func _draw_ice_hex_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	var r := lerpf(start_radius, end_radius, ease_out)
	var rot := base_rotation + t * 0.28
	var stroke := lerpf(3.4, 1.4, t)
	var frost_col := Color(secondary_color.r, secondary_color.g, secondary_color.b, alpha * 0.95)

	var outer_hex := PackedVector2Array()
	var inner_hex := PackedVector2Array()
	for i in range(6):
		var ang := rot + float(i) * (TAU / 6.0)
		var dir := Vector2.from_angle(ang)
		var p_out := dir * r
		outer_hex.append(p_out)
		inner_hex.append(dir * (r * 0.72))
		# 顶点小冰晶棱刺
		var tip := dir * (r + lerpf(8.0, 3.0, t))
		draw_line(p_out * 0.85, tip, ink, 3.2)
		draw_line(p_out * 0.85, tip, frost_col, 1.6)

	outer_hex.append(outer_hex[0])
	inner_hex.append(inner_hex[0])
	draw_polyline(outer_hex, ink, stroke + 2.2)
	draw_polyline(outer_hex, col, stroke)
	draw_polyline(inner_hex, ink, 2.0)
	draw_polyline(inner_hex, frost_col, maxf(1.0, stroke * 0.55))


func _draw_vapor_rings_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	var steam_col := Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.88)
	var sec_col := Color(secondary_color.r, secondary_color.g, secondary_color.b, alpha * 0.86)
	var count := clampi(detail_count, 2, 3)

	for i in range(count):
		var frac := float(i) / float(maxi(1, count - 1))
		var local_t := clampf(t * (1.0 + 0.15 * float(i)) - 0.06 * float(i), 0.0, 1.0)
		var local_ease := 1.0 - pow(1.0 - local_t, 2.0)
		var r := lerpf(start_radius * (0.7 + 0.25 * frac), end_radius * (0.68 + 0.22 * frac), local_ease)
		var rise_y := -lerpf(4.0, 26.0, local_ease) - float(i) * 5.0
		var shift_x := sin(base_rotation + float(i) * 2.1) * (5.0 + 4.0 * float(i))
		var center := Vector2(shift_x, rise_y)
		var stroke := lerpf(3.2, 1.3, local_t)

		draw_set_transform(center, 0.0, Vector2(1.0, 0.76))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, ink, stroke + 1.8)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, steam_col, stroke)
		var accent_ring := col if (i % 2 == 0) else sec_col
		draw_arc(Vector2.ZERO, r * 0.88, -PI * 0.85, -PI * 0.15, 12, accent_ring, maxf(1.0, stroke * 0.72))
		draw_set_transform(Vector2.ZERO)


func _draw_melt_slash_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	var shock_r := lerpf(start_radius, end_radius * 0.92, ease_out)
	var ring_stroke := lerpf(3.2, 1.1, t)
	draw_arc(Vector2.ZERO, shock_r, 0.0, TAU, 24, ink, ring_stroke + 1.8)
	draw_arc(Vector2.ZERO, shock_r, 0.0, TAU, 24, col, ring_stroke)

	var blade_len := lerpf(start_radius * 0.85, end_radius * 1.12, ease_out) * (1.0 - t * 0.30)
	var blade_w := maxf(2.5, blade_len * 0.18 * (1.0 - t * 0.45))
	var core_col := Color(accent_color.r, accent_color.g, accent_color.b, alpha)

	for i in range(2):
		var ang := base_rotation + float(i) * (PI * 0.5)
		var fwd := Vector2.from_angle(ang)
		var side := Vector2(-fwd.y, fwd.x)

		var outer_blade := PackedVector2Array([
			fwd * blade_len,
			side * blade_w,
			-fwd * blade_len,
			-side * blade_w,
		])
		var loop_blade := PackedVector2Array([outer_blade[0], outer_blade[1], outer_blade[2], outer_blade[3], outer_blade[0]])
		draw_colored_polygon(outer_blade, col)
		draw_polyline(loop_blade, ink, 2.0)

		var inner_blade := PackedVector2Array([
			fwd * (blade_len * 0.72),
			side * (blade_w * 0.46),
			-fwd * (blade_len * 0.72),
			-side * (blade_w * 0.46),
		])
		draw_colored_polygon(inner_blade, core_col)


func _draw_swirl_blades_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	var r := lerpf(start_radius, end_radius, ease_out)
	var rot := base_rotation + t * TAU * 1.15
	var blade_count := clampi(detail_count, 3, 4)
	var span := deg_to_rad(68.0)
	var white_core := Color(secondary_color.r, secondary_color.g, secondary_color.b, alpha * 0.92)

	for i in range(blade_count):
		var start_a := rot + (TAU / float(blade_count)) * float(i)
		var end_a := start_a + span
		var segs := 10
		var outer_pts := PackedVector2Array()
		var core_pts := PackedVector2Array()
		for s in range(segs + 1):
			var u := float(s) / float(segs)
			var ang := lerpf(start_a, end_a, u)
			var r_mod := r * (0.86 + 0.18 * u)
			outer_pts.append(Vector2.from_angle(ang) * r_mod)
			core_pts.append(Vector2.from_angle(ang) * (r_mod * 0.94))

		var stroke := lerpf(4.4, 1.8, t)
		draw_polyline(outer_pts, ink, stroke + 2.2, true)
		draw_polyline(outer_pts, col, stroke, true)
		draw_polyline(core_pts, white_core, maxf(1.0, stroke * 0.45), true)


func _draw_leaf_vein_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	var r := lerpf(start_radius, end_radius, ease_out)
	var dir := Vector2.from_angle(base_rotation)
	var perp := Vector2(-dir.y, dir.x)
	var core_col := Color(accent_color.r, accent_color.g, accent_color.b, alpha)
	var stroke := lerpf(3.2, 1.5, t)

	# 起源微脉冲环
	draw_arc(Vector2.ZERO, r * 0.48, 0.0, TAU, 18, ink, 2.8)
	draw_arc(Vector2.ZERO, r * 0.48, 0.0, TAU, 18, col, 1.5)

	# 主叶脉折线
	var p0 := -dir * (r * 0.55)
	var p1 := -dir * (r * 0.10) + perp * (r * 0.08)
	var p2 := dir * (r * 0.35) - perp * (r * 0.07)
	var p3 := dir * (r * 0.92)
	var spine := PackedVector2Array([p0, p1, p2, p3])
	draw_polyline(spine, ink, stroke + 2.2, true)
	draw_polyline(spine, col, stroke, true)
	draw_polyline(spine, core_col, maxf(1.0, stroke * 0.48), true)

	# 2 组对称侧叶脉分支
	for s_idx in range(2):
		var anchor := p1 if s_idx == 0 else p2
		var branch_len := r * (0.48 if s_idx == 0 else 0.36)
		for side_sign: float in [-1.0, 1.0]:
			var b_mid := anchor + (dir * 0.55 + perp * (side_sign * 0.65)).normalized() * (branch_len * 0.55)
			var b_tip := anchor + (dir * 0.75 + perp * (side_sign * 0.85)).normalized() * branch_len
			var b_pts := PackedVector2Array([anchor, b_mid, b_tip])
			draw_polyline(b_pts, ink, stroke + 1.6, true)
			draw_polyline(b_pts, col, maxf(1.1, stroke * 0.82), true)
			draw_polyline(b_pts, core_col, maxf(0.8, stroke * 0.38), true)


func _draw_bloom_petals_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	var r := lerpf(start_radius, end_radius, ease_out)
	var ring_stroke := lerpf(2.8, 1.0, t)
	draw_arc(Vector2.ZERO, r * 0.82, 0.0, TAU, 24, ink, ring_stroke + 1.6)
	draw_arc(Vector2.ZERO, r * 0.82, 0.0, TAU, 24, col, ring_stroke)

	var count := clampi(detail_count, 4, 8)
	var sec_col := Color(secondary_color.r, secondary_color.g, secondary_color.b, alpha)
	var petal_len := lerpf(8.5, 5.2, t)
	var petal_w := petal_len * 0.58

	for i in range(count):
		var ang := base_rotation + (TAU / float(count)) * float(i) + t * 0.35
		var fwd := Vector2.from_angle(ang)
		var side := Vector2(-fwd.y, fwd.x)
		var center := fwd * r
		var p_fill := col if (i % 2 == 0) else sec_col

		var petal := PackedVector2Array([
			center + fwd * (petal_len * 0.85),
			center + fwd * (petal_len * 0.25) + side * petal_w,
			center - fwd * (petal_len * 0.45) + side * (petal_w * 0.55),
			center - fwd * (petal_len * 0.72),
			center - fwd * (petal_len * 0.45) - side * (petal_w * 0.55),
			center + fwd * (petal_len * 0.25) - side * petal_w,
		])
		var petal_loop := PackedVector2Array(petal)
		petal_loop.append(petal[0])
		draw_colored_polygon(petal, p_fill)
		draw_polyline(petal_loop, ink, 1.6)
		draw_line(center - fwd * (petal_len * 0.45), center + fwd * (petal_len * 0.50), Color(0.95, 1.0, 0.88, alpha * 0.75), 1.1)


func _draw_impact_flare_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	# 1. 高速膨胀粗细双环（深墨衬边）
	var r := lerpf(start_radius, end_radius * 0.96, ease_out)
	var stroke := lerpf(4.6, 1.2, t)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 28, ink, stroke + 2.2)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 28, col, stroke)
	if r > 12.0:
		draw_arc(Vector2.ZERO, r * 0.68, 0.0, TAU, 22, Color(secondary_color.r, secondary_color.g, secondary_color.b, alpha * 0.55), maxf(1.0, stroke * 0.45))

	# 2. 8 根放射状深墨/亮色速度刺（全生命周期高速冲刺后渐隐）
	var spike_count := clampi(detail_count, 6, 8)
	var inner_dist := lerpf(4.0, end_radius * 0.72, ease_out)
	var outer_dist := inner_dist + lerpf(end_radius * 0.55, 6.0, t)
	var spike_col := Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.92)
	for i in range(spike_count):
		var ang := base_rotation + (TAU / float(spike_count)) * float(i) + (0.14 if i % 2 == 0 else -0.09)
		var dir := Vector2.from_angle(ang)
		var p0 := dir * inner_dist
		var p1 := dir * outer_dist
		draw_line(p0, p1, ink, lerpf(3.4, 1.8, t))
		draw_line(p0, p1, spike_col, lerpf(1.7, 0.8, t))

	# 3. 阶段 0..45%：不对称 4 向星芒十字斩（经典冲击帧几何体，哑光实色 + 深墨描边）
	if t < 0.45:
		var ct := clampf(t / 0.45, 0.0, 1.0)
		var c_alpha := clampf(1.0 - ct * ct, 0.0, 1.0)
		var c_ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, c_alpha)
		var c_fill := Color(accent_color.r, accent_color.g, accent_color.b, c_alpha)
		var c_core := Color(secondary_color.r, secondary_color.g, secondary_color.b, c_alpha)
		var major_len := end_radius * lerpf(1.18, 0.38, ct)
		var minor_len := end_radius * lerpf(0.76, 0.24, ct)
		var half_w := maxf(2.0, end_radius * lerpf(0.14, 0.03, ct))
		for axis_idx in range(2):
			var ang := base_rotation + 0.22 + float(axis_idx) * (PI * 0.5)
			var fwd := Vector2.from_angle(ang)
			var side := Vector2(-fwd.y, fwd.x)
			var arm_len := major_len if axis_idx == 0 else minor_len
			var poly := PackedVector2Array([
				fwd * arm_len,
				side * half_w,
				-fwd * (arm_len * 0.86),
				-side * half_w,
			])
			var loop := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]])
			draw_colored_polygon(poly, c_fill)
			draw_polyline(loop, c_ink, 2.2)
			var inner_poly := PackedVector2Array([
				fwd * (arm_len * 0.65),
				side * (half_w * 0.42),
				-fwd * (arm_len * 0.55),
				-side * (half_w * 0.42),
			])
			draw_colored_polygon(inner_poly, c_core)
