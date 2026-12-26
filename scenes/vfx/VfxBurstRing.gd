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
	FREEZE_COFFIN,
	SHATTER_CRACK,
	ABSOLUTE_ZERO_SPIKES,
	STEAM_PLUME,
	HYPERBLOOM_LOCK,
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


func setup_freeze_coffin(
	world_pos: Vector2,
	p_radius: float = 42.0,
	p_color: Color = Color(0.74, 0.94, 1.0, 0.96),
	p_duration: float = 0.36,
	p_z_index: int = 8
) -> void:
	mode = Mode.FREEZE_COFFIN
	global_position = world_pos
	start_radius = maxf(10.0, p_radius * 0.45)
	end_radius = maxf(18.0, p_radius)
	ring_color = p_color
	secondary_color = Color(0.98, 1.0, 1.0, 0.98)
	detail_count = 6
	duration = maxf(0.10, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(-0.2, 0.2)
	elapsed = 0.0
	queue_redraw()


func setup_shatter_crack(
	world_pos: Vector2,
	p_radius: float = 78.0,
	p_color: Color = Color(0.80, 0.96, 1.0, 0.96),
	p_duration: float = 0.34,
	p_z_index: int = 8
) -> void:
	mode = Mode.SHATTER_CRACK
	global_position = world_pos
	start_radius = maxf(12.0, p_radius * 0.22)
	end_radius = maxf(28.0, p_radius)
	ring_color = p_color
	secondary_color = Color(0.98, 1.0, 1.0, 0.98)
	detail_count = 7
	duration = maxf(0.10, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(0.0, TAU)
	elapsed = 0.0
	queue_redraw()


func setup_absolute_zero_spikes(
	world_pos: Vector2,
	p_radius: float = 210.0,
	p_color: Color = Color(0.74, 0.94, 1.0, 0.96),
	p_duration: float = 0.54,
	p_z_index: int = 8
) -> void:
	mode = Mode.ABSOLUTE_ZERO_SPIKES
	global_position = world_pos
	start_radius = maxf(24.0, p_radius * 0.20)
	end_radius = maxf(48.0, p_radius)
	ring_color = p_color
	secondary_color = Color(0.98, 1.0, 1.0, 0.98)
	detail_count = 8
	duration = maxf(0.15, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(0.0, PI * 0.25)
	elapsed = 0.0
	queue_redraw()


func setup_steam_plume(
	world_pos: Vector2,
	p_radius: float = 54.0,
	p_primary: Color = Color(1.0, 0.56, 0.26, 0.92),
	p_secondary: Color = Color(0.24, 0.64, 1.0, 0.92),
	p_duration: float = 0.42,
	p_z_index: int = 8
) -> void:
	mode = Mode.STEAM_PLUME
	global_position = world_pos
	start_radius = maxf(10.0, p_radius * 0.35)
	end_radius = maxf(24.0, p_radius)
	ring_color = p_primary
	secondary_color = p_secondary
	accent_color = Color(0.96, 0.97, 0.98, 0.94)
	detail_count = 5
	duration = maxf(0.12, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = randf_range(-0.35, 0.35)
	elapsed = 0.0
	queue_redraw()


func setup_hyperbloom_lock(
	world_pos: Vector2,
	p_radius: float = 68.0,
	p_primary: Color = Color(0.32, 0.92, 0.36, 0.96),
	p_accent: Color = Color(0.72, 0.36, 1.0, 0.98),
	p_duration: float = 0.32,
	p_z_index: int = 9
) -> void:
	mode = Mode.HYPERBLOOM_LOCK
	global_position = world_pos
	start_radius = maxf(14.0, p_radius * 0.28)
	end_radius = maxf(28.0, p_radius)
	ring_color = p_primary
	accent_color = p_accent
	secondary_color = Color(0.96, 1.0, 0.72, 0.98)
	detail_count = 4
	duration = maxf(0.10, p_duration)
	ring_scale_y = 1.0
	z_index = p_z_index
	with_starburst = false
	base_rotation = PI * 0.25 + randf_range(-0.15, 0.15)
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
		Mode.FREEZE_COFFIN:
			_draw_freeze_coffin_mode(t, ease_out, alpha, ink, col)
		Mode.SHATTER_CRACK:
			_draw_shatter_crack_mode(t, ease_out, alpha, ink, col)
		Mode.ABSOLUTE_ZERO_SPIKES:
			_draw_absolute_zero_spikes_mode(t, ease_out, alpha, ink, col)
		Mode.STEAM_PLUME:
			_draw_steam_plume_mode(t, ease_out, alpha, ink, col)
		Mode.HYPERBLOOM_LOCK:
			_draw_hyperbloom_lock_mode(t, ease_out, alpha, ink, col)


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


func _draw_freeze_coffin_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	# 瞬间从脚底向上合拢锁紧的 3 枚立体冰棱柱 + 顶部高光切面
	var clamp_in := 1.0 - pow(1.0 - minf(1.0, t * 2.4), 3.0)
	var r := lerpf(end_radius * 1.15, end_radius * 0.62, clamp_in)
	var rise := lerpf(4.0, end_radius * 0.92, clamp_in)
	var ice_white := Color(secondary_color.r, secondary_color.g, secondary_color.b, alpha * 0.94)
	var ice_fill := Color(col.r, col.g, col.b, alpha * 0.58)

	# 地面六角霜环快速收缩锁住目标
	var hex_pts := PackedVector2Array()
	for i in range(6):
		var a := base_rotation + float(i) * (TAU / 6.0)
		hex_pts.append(Vector2(cos(a) * r, sin(a) * r * 0.56 + end_radius * 0.25))
	hex_pts.append(hex_pts[0])
	draw_polyline(hex_pts, ink, 3.6, true)
	draw_polyline(hex_pts, ice_white, 1.8, true)

	# 3 根斜向上刺出的棱角冰棺尖刺
	var spike_xs: Array[float] = [-r * 0.62, 0.0, r * 0.62]
	var spike_hs: Array[float] = [rise * 0.82, rise * 1.15, rise * 0.82]
	for idx in range(3):
		var bx: float = spike_xs[idx]
		var h: float = spike_hs[idx]
		var w := maxf(5.0, end_radius * (0.24 if idx == 1 else 0.18))
		var base_y := end_radius * 0.34
		var tilt := (-5.0 if idx == 0 else (5.0 if idx == 2 else 0.0))
		var poly := PackedVector2Array([
			Vector2(bx - w, base_y),
			Vector2(bx - w * 0.65 + tilt * 0.5, base_y - h * 0.62),
			Vector2(bx + tilt, base_y - h),
			Vector2(bx + w * 0.65 + tilt * 0.5, base_y - h * 0.62),
			Vector2(bx + w, base_y),
		])
		var loop := PackedVector2Array(poly)
		loop.append(poly[0])
		draw_colored_polygon(poly, ice_fill)
		draw_line(Vector2(bx + tilt, base_y - h), Vector2(bx - w * 0.2, base_y - h * 0.25), ice_white, 1.6)
		draw_polyline(loop, ink, 2.0, true)


func _draw_shatter_crack_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	# 碎冰爆发：多条锐利锯齿冰裂射线 + 中心棱镜闪爆
	var r := lerpf(start_radius, end_radius, ease_out)
	var ice_white := Color(secondary_color.r, secondary_color.g, secondary_color.b, alpha)
	var rays := clampi(detail_count, 5, 9)
	for i in range(rays):
		var ang := base_rotation + (TAU / float(rays)) * float(i)
		var dir := Vector2.from_angle(ang)
		var perp := Vector2(-dir.y, dir.x)
		var seg_r := r * (1.05 if (i % 2 == 0) else 0.78)
		var p0 := dir * (seg_r * 0.16)
		var p1 := dir * (seg_r * 0.54) + perp * (6.5 if (i % 2 == 0) else -6.5)
		var p2 := dir * seg_r
		var pts := PackedVector2Array([p0, p1, p2])
		draw_polyline(pts, ink, lerpf(4.4, 1.8, t), true)
		draw_polyline(pts, col, lerpf(2.6, 1.0, t), true)
		draw_polyline(pts, ice_white, lerpf(1.2, 0.5, t), true)

	if t < 0.35:
		var ft := 1.0 - (t / 0.35)
		var cr := end_radius * 0.30 * ft
		var flash_poly := PackedVector2Array([
			Vector2(0.0, -cr),
			Vector2(cr * 0.85, 0.0),
			Vector2(0.0, cr),
			Vector2(-cr * 0.85, 0.0),
		])
		var flash_loop := PackedVector2Array(flash_poly)
		flash_loop.append(flash_poly[0])
		draw_colored_polygon(flash_poly, Color(0.98, 1.0, 1.0, ft))
		draw_polyline(flash_loop, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, ft), 2.0, true)


func _draw_absolute_zero_spikes_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	# 冰桩终极「绝对零度」：沿圆周破土升起的 8 根巨型冰锥阵列 + 外扩冰霜法阵
	var wave_r := lerpf(start_radius, end_radius, ease_out)
	var ice_white := Color(secondary_color.r, secondary_color.g, secondary_color.b, alpha)
	var fill_col := Color(col.r, col.g, col.b, alpha * 0.80)

	# 地面六角扩展法阵线
	var hex_ring := PackedVector2Array()
	for i in range(6):
		var ang := base_rotation + float(i) * (TAU / 6.0) + t * 0.18
		hex_ring.append(Vector2.from_angle(ang) * wave_r)
	hex_ring.append(hex_ring[0])
	draw_polyline(hex_ring, ink, 4.4, true)
	draw_polyline(hex_ring, col, 2.4, true)

	# 8 根沿波前破土升起再碎散的立体冰锥
	var spike_n := clampi(detail_count, 6, 10)
	var grow := sin(minf(1.0, t * 1.45) * PI)
	var spike_len := clampf(end_radius * 0.24, 18.0, 52.0) * maxf(0.2, grow)
	var spike_w := spike_len * 0.34
	var ring_pos_r := lerpf(end_radius * 0.38, end_radius * 0.92, ease_out)
	for i in range(spike_n):
		var ang := base_rotation + (TAU / float(spike_n)) * float(i)
		var out_dir := Vector2.from_angle(ang)
		var base_c := out_dir * ring_pos_r
		var up_dir := (Vector2.UP * 0.72 + out_dir * 0.28).normalized()
		var side := Vector2(-up_dir.y, up_dir.x)
		var tip := base_c + up_dir * spike_len
		var left := base_c - side * spike_w
		var right := base_c + side * spike_w
		var poly := PackedVector2Array([left, tip, right, base_c - up_dir * (spike_len * 0.15)])
		var loop := PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]])
		draw_colored_polygon(poly, fill_col)
		draw_line(base_c, tip, ice_white, 1.6)
		draw_polyline(loop, ink, 2.0, true)


func _draw_steam_plume_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	# 蒸发专属：向上翻涌膨胀的冷热双色高压蒸汽漫画云柱
	var count := clampi(detail_count, 4, 6)
	var steam_white := Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.90)
	var sec_col := Color(secondary_color.r, secondary_color.g, secondary_color.b, alpha * 0.78)
	var warm_col := Color(col.r, col.g, col.b, alpha * 0.78)

	# 底部冷热撞击椭圆波
	var base_r := lerpf(start_radius * 0.7, end_radius * 0.95, ease_out)
	draw_set_transform(Vector2(0.0, 6.0), 0.0, Vector2(1.0, 0.52))
	draw_arc(Vector2.ZERO, base_r, 0.0, TAU, 24, ink, 3.8)
	draw_arc(Vector2.ZERO, base_r, -PI, 0.0, 12, warm_col, 2.2)
	draw_arc(Vector2.ZERO, base_r, 0.0, PI, 12, sec_col, 2.2)
	draw_set_transform(Vector2.ZERO)

	# 5 团错位升腾的漫画风蒸汽云球
	for i in range(count):
		var frac := float(i) / float(maxi(1, count - 1))
		var lt := clampf(t * 1.15 - frac * 0.12, 0.0, 1.0)
		var le := 1.0 - pow(1.0 - lt, 2.0)
		var sway_x := sin(base_rotation + float(i) * 1.9) * lerpf(4.0, end_radius * 0.42, le)
		var rise_y := -lerpf(4.0, end_radius * 0.95, le) - float(i) * 4.5
		var puff_r := lerpf(6.5, end_radius * (0.28 + 0.08 * (1.0 - frac)), le) * (1.0 - lt * 0.25)
		var pos := Vector2(sway_x, rise_y)
		var tint_col := steam_white.lerp(warm_col if (i % 2 == 0) else sec_col, 0.28)
		draw_circle(pos, puff_r + 1.8, ink)
		draw_circle(pos, puff_r, tint_col)
		draw_circle(pos + Vector2(-puff_r * 0.25, -puff_r * 0.25), puff_r * 0.42, steam_white)


func _draw_hyperbloom_lock_mode(t: float, ease_out: float, alpha: float, ink: Color, col: Color) -> void:
	# 超绽放专属：紫绿收束十字锁星 + 旋转四象限准星环
	var r := lerpf(end_radius * 0.95, end_radius * 0.36, ease_out)
	var rot := base_rotation + t * 2.2
	var vio := Color(accent_color.r, accent_color.g, accent_color.b, alpha)
	var bright := Color(secondary_color.r, secondary_color.g, secondary_color.b, alpha)

	# 外圈 4 段紫绿交错锁定弧
	for i in range(4):
		var a0 := rot + float(i) * (PI * 0.5) + 0.14
		var a1 := a0 + (PI * 0.5) - 0.28
		var seg_col := col if (i % 2 == 0) else vio
		draw_arc(Vector2.ZERO, r, a0, a1, 8, ink, 4.2)
		draw_arc(Vector2.ZERO, r, a0, a1, 8, seg_col, 2.4)

	# 4 向锋利追踪交叉斩星
	var arm_len := lerpf(end_radius * 0.35, end_radius * 1.05, ease_out) * (1.0 - t * 0.35)
	var arm_w := maxf(2.2, end_radius * 0.12 * (1.0 - t * 0.45))
	for axis in range(2):
		var a := base_rotation + float(axis) * (PI * 0.5)
		var fwd := Vector2.from_angle(a)
		var side := Vector2(-fwd.y, fwd.x)
		var blade := PackedVector2Array([fwd * arm_len, side * arm_w, -fwd * arm_len, -side * arm_w])
		var loop := PackedVector2Array([blade[0], blade[1], blade[2], blade[3], blade[0]])
		draw_colored_polygon(blade, col if axis == 0 else vio)
		draw_polyline(loop, ink, 1.8, true)
	draw_circle(Vector2.ZERO, maxf(3.0, 8.5 * (1.0 - t * 0.6)), bright)
