extends RefCounted
## 双桩元素共鸣通道 2D 矢量渲染器。

const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)

static var _scratch_poly_a: PackedVector2Array = PackedVector2Array()
static var _scratch_poly_b: PackedVector2Array = PackedVector2Array()
static var _scratch_tri: PackedVector2Array = PackedVector2Array()
static var _scratch_tri_loop: PackedVector2Array = PackedVector2Array()
static var _scratch_quad: PackedVector2Array = PackedVector2Array()
static var _scratch_quad_loop: PackedVector2Array = PackedVector2Array()


static func draw_bridge(
	bridge: Node2D,
	pa: ElementalPylon,
	pb: ElementalPylon,
	recipe_id: String,
	remaining_time: float,
	anim_time: float,
	melt_charge_timer: float,
	infused_element: int
) -> void:
	if bridge == null or remaining_time <= 0.0:
		return
	if not is_instance_valid(pa) or not is_instance_valid(pb) or pa.is_queued_for_deletion() or pb.is_queued_for_deletion():
		return

	var a := bridge.to_local(pa.global_position)
	var b := bridge.to_local(pb.global_position)
	var seg := b - a
	var seg_len := seg.length()
	if seg_len < 1.0:
		return
	var dir := seg / seg_len
	var perp := Vector2(-dir.y, dir.x)
	var elem_a := pa.element
	var elem_b := pb.element

	# 持续性双桩通道克制降权（基准透明度 0.58，仅极温融爆蓄力末期自动提亮预警）
	var raw_fade := clampf(remaining_time / 0.8, 0.25, 1.0)
	var fade := raw_fade * (lerpf(0.58, 0.92, clampf(melt_charge_timer / 1.2, 0.0, 1.0)) if recipe_id == "thermal_melt_burst" else 0.58)
	var ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.65 * fade)

	match recipe_id:
		"hyperbloom_line":
			_draw_hyperbloom_line(bridge, a, b, seg_len, perp, fade, ink, anim_time)
		"vaporize_overload":
			_draw_vaporize_overload(bridge, a, b, fade, ink, anim_time)
		"burning_thorns":
			_draw_burning_thorns(bridge, a, b, seg_len, dir, perp, fade, ink, anim_time)
		"permafrost_shatter":
			_draw_permafrost_shatter(bridge, a, b, seg_len, dir, perp, fade, ink)
		"thermal_melt_burst":
			_draw_thermal_melt_burst(bridge, a, b, seg_len, dir, perp, fade, ink, anim_time, melt_charge_timer)
		"rime_spore_array":
			_draw_rime_spore_array(bridge, a, b, seg_len, dir, perp, fade, ink, anim_time)
		"anemo_corridor":
			_draw_anemo_corridor(bridge, a, b, seg_len, dir, perp, fade, ink, anim_time, infused_element)
		"same_element_overclock":
			_draw_same_element_overclock(bridge, a, b, dir, perp, fade, ink, anim_time, infused_element, elem_a)
		_:
			_draw_default_bridge(bridge, a, b, fade, ink, elem_a, elem_b)


static func _draw_hyperbloom_line(bridge: Node2D, a: Vector2, b: Vector2, seg_len: float, perp: Vector2, fade: float, ink: Color, anim_time: float) -> void:
	var segs := clampi(int(seg_len / 14.0), 12, 32)
	var pt_count := segs + 1
	if _scratch_poly_a.size() != pt_count:
		_scratch_poly_a.resize(pt_count)
	if _scratch_poly_b.size() != pt_count:
		_scratch_poly_b.resize(pt_count)
	for i in range(pt_count):
		var u := float(i) / float(segs)
		var base_pt := a.lerp(b, u)
		var env := sin(u * PI)
		var wave := sin(u * TAU * 2.5 - anim_time * 4.2) * (6.8 * (0.35 + 0.65 * env))
		var offset := perp * wave
		_scratch_poly_a[i] = base_pt + offset
		_scratch_poly_b[i] = base_pt - offset

	var dendro_col := Color(0.32, 0.88, 0.28, 0.94 * fade)
	var electro_col := Color(0.70, 0.34, 1.0, 0.94 * fade)
	bridge.draw_polyline(_scratch_poly_a, ink, 4.4, true)
	bridge.draw_polyline(_scratch_poly_a, dendro_col, 2.4, true)
	bridge.draw_polyline(_scratch_poly_b, ink, 4.4, true)
	bridge.draw_polyline(_scratch_poly_b, electro_col, 2.4, true)

	var bud_fill := Color(0.42, 0.96, 0.38, 0.96 * fade)
	var bud_core := Color(1.0, 0.94, 0.62, 0.96 * fade)
	for k in range(3):
		var u := 0.25 * float(k + 1)
		var bud_pos := a.lerp(b, u)
		var pulse := 0.5 + 0.5 * sin(anim_time * 6.5 + u * 9.0)
		var bud_r := lerpf(3.6, 5.4, pulse)
		bridge.draw_circle(bud_pos, bud_r + 1.4, ink)
		bridge.draw_circle(bud_pos, bud_r, bud_fill)
		bridge.draw_circle(bud_pos, bud_r * 0.48, bud_core)


static func _draw_vaporize_overload(bridge: Node2D, a: Vector2, b: Vector2, fade: float, ink: Color, anim_time: float) -> void:
	# 粗实半透明蒸腾白雾底带 (width=14.0, alpha=0.22)
	bridge.draw_line(a, b, Color(0.92, 0.90, 0.94, 0.22 * fade), 14.0)
	bridge.draw_line(a, b, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.62 * fade), 4.0)
	bridge.draw_line(a, b, Color(0.95, 0.93, 0.90, 0.74 * fade), 2.0)

	var orange_col := Color(1.0, 0.36, 0.14, 0.96 * fade)
	var blue_col := Color(0.14, 0.48, 1.0, 0.96 * fade)
	var dot_count := 5
	for i in range(dot_count):
		var u := fmod((float(i) / float(dot_count)) + anim_time * 1.45, 1.0)
		var pos := a.lerp(b, u)
		var flash := 0.5 + 0.5 * sin(anim_time * 18.0 + float(i) * 2.1)
		var r := lerpf(3.0, 5.2, flash)
		var dot_col := orange_col if (i % 2 == 0) else blue_col
		bridge.draw_circle(pos, r + 1.5, ink)
		bridge.draw_circle(pos, r, dot_col)
		bridge.draw_circle(pos, r * 0.42, Color(0.98, 0.97, 0.94, 0.95 * fade))


static func _draw_burning_thorns(bridge: Node2D, a: Vector2, b: Vector2, seg_len: float, dir: Vector2, perp: Vector2, fade: float, ink: Color, anim_time: float) -> void:
	var segs := clampi(int(seg_len / 14.0), 12, 32)
	var pt_count := segs + 1
	if _scratch_poly_a.size() != pt_count:
		_scratch_poly_a.resize(pt_count)
	if _scratch_poly_b.size() != pt_count:
		_scratch_poly_b.resize(pt_count)
	for i in range(pt_count):
		var u := float(i) / float(segs)
		var base_pt := a.lerp(b, u)
		var phase := u * TAU * 3.0 - anim_time * 5.0
		_scratch_poly_a[i] = base_pt + perp * (sin(phase) * 6.6)
		_scratch_poly_b[i] = base_pt + perp * (sin(phase + PI) * 6.6)

	var pyro_col := Color(0.96, 0.42, 0.16, 0.94 * fade)
	var thorn_green := Color(0.24, 0.58, 0.28, 0.92 * fade)
	bridge.draw_polyline(_scratch_poly_b, ink, 4.0, true)
	bridge.draw_polyline(_scratch_poly_b, thorn_green, 2.2, true)
	bridge.draw_polyline(_scratch_poly_a, ink, 4.0, true)
	bridge.draw_polyline(_scratch_poly_a, pyro_col, 2.2, true)

	if _scratch_tri.size() != 3:
		_scratch_tri.resize(3)
	if _scratch_tri_loop.size() != 4:
		_scratch_tri_loop.resize(4)
	var fang_col := Color(1.0, 0.62, 0.22, 0.95 * fade)
	var thorn_count := clampi(int(seg_len / 28.0), 4, 14)
	for i in range(1, thorn_count):
		var u := float(i) / float(thorn_count)
		var base_c := a.lerp(b, u)
		var side := 1.0 if (i % 2 == 0) else -1.0
		var tip := base_c + perp * (side * 10.0)
		var p_l := base_c - dir * 3.8 + perp * (side * 2.0)
		var p_r := base_c + dir * 3.8 + perp * (side * 2.0)
		_scratch_tri[0] = p_l
		_scratch_tri[1] = tip
		_scratch_tri[2] = p_r
		_scratch_tri_loop[0] = p_l
		_scratch_tri_loop[1] = tip
		_scratch_tri_loop[2] = p_r
		_scratch_tri_loop[3] = p_l
		bridge.draw_colored_polygon(_scratch_tri, fang_col)
		bridge.draw_polyline(_scratch_tri_loop, ink, 1.5, true)


static func _draw_permafrost_shatter(bridge: Node2D, a: Vector2, b: Vector2, seg_len: float, dir: Vector2, perp: Vector2, fade: float, ink: Color) -> void:
	var segs := clampi(int(seg_len / 18.0), 8, 22)
	var pt_count := segs + 1
	if _scratch_poly_a.size() != pt_count:
		_scratch_poly_a.resize(pt_count)
	for i in range(pt_count):
		var u := float(i) / float(segs)
		var pt := a.lerp(b, u)
		if i > 0 and i < segs:
			var jitter := sin(float(i) * 19.37 + 1.7) * 5.6
			pt += perp * jitter
		_scratch_poly_a[i] = pt

	var ice_cyan := Color(0.74, 0.94, 1.0, 0.96 * fade)
	var frost_white := Color(0.98, 1.0, 1.0, 0.98 * fade)
	bridge.draw_polyline(_scratch_poly_a, ink, 5.2, true)
	bridge.draw_polyline(_scratch_poly_a, ice_cyan, 3.0, true)
	bridge.draw_polyline(_scratch_poly_a, frost_white, 1.2, true)

	if _scratch_tri.size() != 3:
		_scratch_tri.resize(3)
	if _scratch_tri_loop.size() != 4:
		_scratch_tri_loop.resize(4)
	for i in range(1, pt_count - 1):
		var v := _scratch_poly_a[i]
		var side := 1.0 if (i % 2 == 0) else -1.0
		var spike_len := 8.5 + 3.0 * absf(sin(float(i) * 7.13))
		var tip := v + perp * (side * spike_len)
		var bl := v - dir * 2.8
		var br := v + dir * 2.8
		_scratch_tri[0] = bl
		_scratch_tri[1] = tip
		_scratch_tri[2] = br
		_scratch_tri_loop[0] = bl
		_scratch_tri_loop[1] = tip
		_scratch_tri_loop[2] = br
		_scratch_tri_loop[3] = bl
		bridge.draw_colored_polygon(_scratch_tri, ice_cyan)
		bridge.draw_polyline(_scratch_tri_loop, ink, 1.4, true)


static func _draw_thermal_melt_burst(bridge: Node2D, a: Vector2, b: Vector2, seg_len: float, dir: Vector2, perp: Vector2, fade: float, ink: Color, anim_time: float, melt_charge_timer: float) -> void:
	var charge_ratio := clampf(melt_charge_timer / 1.2, 0.0, 1.0)
	var jitter_amp := lerpf(1.2, 6.8, charge_ratio)
	var segs := clampi(int(seg_len / 16.0), 10, 24)
	var pt_count := segs + 1
	if _scratch_poly_a.size() != pt_count:
		_scratch_poly_a.resize(pt_count)
	for i in range(pt_count):
		var u := float(i) / float(segs)
		var pt := a.lerp(b, u)
		if i > 0 and i < segs:
			var wave := sin(anim_time * 42.0 + float(i) * 2.9) * jitter_amp
			pt += perp * wave
		_scratch_poly_a[i] = pt

	var body_w := lerpf(4.2, 10.5, charge_ratio)
	var outer_col := Color(0.96, 0.36, 0.22, 0.94 * fade).lerp(Color(1.0, 0.72, 0.28, 0.96 * fade), charge_ratio)
	var core_col := Color(1.0, 0.92, 0.64, 0.96 * fade)
	bridge.draw_polyline(_scratch_poly_a, ink, body_w + 2.4, true)
	bridge.draw_polyline(_scratch_poly_a, outer_col, body_w, true)
	bridge.draw_polyline(_scratch_poly_a, core_col, maxf(1.4, body_w * 0.38), true)

	var mid := (a + b) * 0.5
	var speed := lerpf(1.8, 3.6, charge_ratio)
	var orb_col_a := Color(1.0, 0.34, 0.14, 0.98 * fade)
	var orb_col_b := Color(0.74, 0.94, 1.0, 0.98 * fade)
	for k in range(3):
		var t_stream := fmod(anim_time * speed + float(k) / 3.0, 1.0)
		var p_from_a := a.lerp(mid, t_stream)
		var p_from_b := b.lerp(mid, t_stream)
		var orb_r := lerpf(3.2, 5.4, charge_ratio) * (1.0 - t_stream * 0.25)
		bridge.draw_circle(p_from_a, orb_r + 1.4, ink)
		bridge.draw_circle(p_from_a, orb_r, orb_col_a)
		bridge.draw_circle(p_from_b, orb_r + 1.4, ink)
		bridge.draw_circle(p_from_b, orb_r, orb_col_b)

	var core_r := lerpf(5.5, 11.5, charge_ratio)
	if _scratch_quad.size() != 4:
		_scratch_quad.resize(4)
	if _scratch_quad_loop.size() != 5:
		_scratch_quad_loop.resize(5)
	_scratch_quad[0] = mid + dir * core_r
	_scratch_quad[1] = mid + perp * (core_r * 0.68)
	_scratch_quad[2] = mid - dir * core_r
	_scratch_quad[3] = mid - perp * (core_r * 0.68)
	_scratch_quad_loop[0] = _scratch_quad[0]
	_scratch_quad_loop[1] = _scratch_quad[1]
	_scratch_quad_loop[2] = _scratch_quad[2]
	_scratch_quad_loop[3] = _scratch_quad[3]
	_scratch_quad_loop[4] = _scratch_quad[0]
	bridge.draw_colored_polygon(_scratch_quad, Color(1.0, 0.76, 0.28, 0.96 * fade))
	bridge.draw_polyline(_scratch_quad_loop, ink, 1.8, true)


static func _draw_rime_spore_array(bridge: Node2D, a: Vector2, b: Vector2, seg_len: float, dir: Vector2, perp: Vector2, fade: float, ink: Color, anim_time: float) -> void:
	var rail_offset := perp * 6.0
	var ice_col := Color(0.74, 0.94, 1.0, 0.94 * fade)
	var green_col := Color(0.34, 0.90, 0.30, 0.94 * fade)

	# 冰蓝实线轨
	bridge.draw_line(a + rail_offset, b + rail_offset, ink, 3.8)
	bridge.draw_line(a + rail_offset, b + rail_offset, ice_col, 2.0)

	# 嫩绿虚线轨
	var dash_len := 14.0
	var gap_len := 10.0
	var step_len := dash_len + gap_len
	var shift := fmod(anim_time * 24.0, step_len)
	var cursor := -shift
	var green_origin := a - rail_offset
	while cursor < seg_len:
		var d0 := maxf(0.0, cursor)
		var d1 := minf(seg_len, cursor + dash_len)
		if d1 > d0 + 1.0:
			var p0 := green_origin + dir * d0
			var p1 := green_origin + dir * d1
			bridge.draw_line(p0, p1, ink, 3.8)
			bridge.draw_line(p0, p1, green_col, 2.0)
		cursor += step_len

	# 沿线缓速漂浮微孢子点
	for i in range(6):
		var u := fmod((float(i) / 6.0) + anim_time * 0.16, 1.0)
		var drift := sin(anim_time * 2.4 + float(i) * 1.9) * 5.0
		var sp_pos := a.lerp(b, u) + perp * drift
		var sp_col := ice_col if (i % 2 == 0) else green_col
		bridge.draw_circle(sp_pos, 3.4, ink)
		bridge.draw_circle(sp_pos, 2.2, sp_col)


static func _draw_anemo_corridor(bridge: Node2D, a: Vector2, b: Vector2, seg_len: float, dir: Vector2, perp: Vector2, fade: float, ink: Color, anim_time: float, infused_element: int) -> void:
	var tint := ElementalComponent.get_element_color(infused_element) if infused_element != ElementalComponent.Element.NONE else ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO)
	var main_col := Color(tint.r, tint.g, tint.b, 0.92 * fade)
	var light_col := Color(minf(1.0, tint.r + 0.30), minf(1.0, tint.g + 0.30), minf(1.0, tint.b + 0.30), 0.92 * fade)

	# 中轴线
	bridge.draw_line(a, b, ink, 4.0)
	bridge.draw_line(a, b, Color(tint.r, tint.g, tint.b, 0.72 * fade), 2.0)

	# 两侧向中轴线斜向内吸的流动风纹 `>` 箭头虚线动画
	if _scratch_tri.size() != 3:
		_scratch_tri.resize(3)
	var step := 32.0
	var count := clampi(int(seg_len / step), 3, 14)
	var phase := fmod(anim_time * 2.2, 1.0)
	var back_dir := -dir * 10.0
	var wing_perp := perp * 12.0
	var tip_dir := dir * 2.0
	for i in range(count):
		var u := (float(i) + phase) / float(count)
		if u > 0.96 or u < 0.04:
			continue
		var center_pt := a.lerp(b, u)
		_scratch_tri[0] = center_pt + back_dir + wing_perp
		_scratch_tri[1] = center_pt + tip_dir
		_scratch_tri[2] = center_pt + back_dir - wing_perp
		bridge.draw_polyline(_scratch_tri, ink, 3.6, true)
		bridge.draw_polyline(_scratch_tri, main_col, 2.0, true)
		bridge.draw_polyline(_scratch_tri, light_col, 0.9, true)


static func _draw_same_element_overclock(bridge: Node2D, a: Vector2, b: Vector2, dir: Vector2, perp: Vector2, fade: float, ink: Color, anim_time: float, infused_element: int, elem_a: int) -> void:
	var elem_id := infused_element if infused_element != ElementalComponent.Element.NONE else elem_a
	var elem_col := ElementalComponent.get_element_color(elem_id)
	var track_col := Color(elem_col.r, elem_col.g, elem_col.b, 0.92 * fade)
	var core_col := Color(minf(1.0, elem_col.r + 0.35), minf(1.0, elem_col.g + 0.35), minf(1.0, elem_col.b + 0.35), 0.96 * fade)

	bridge.draw_line(a, b, ink, 7.2)
	bridge.draw_line(a, b, track_col, 4.4)
	bridge.draw_line(a, b, core_col, 1.6)

	# 双向高频对流粗脉冲流光
	for k in range(3):
		var base_phase := anim_time * 2.35 + float(k) / 3.0
		var p_fwd := a.lerp(b, fmod(base_phase, 1.0))
		bridge.draw_circle(p_fwd, 4.8, ink)
		bridge.draw_circle(p_fwd, 3.3, track_col)
		bridge.draw_circle(p_fwd, 1.6, core_col)

		var p_rev := a.lerp(b, 1.0 - fmod(base_phase + 0.16, 1.0))
		bridge.draw_circle(p_rev, 4.8, ink)
		bridge.draw_circle(p_rev, 3.3, track_col)
		bridge.draw_circle(p_rev, 1.6, core_col)

	# 中心菱形谐振节点
	var mid := (a + b) * 0.5
	var node_r := 10.5 + 1.8 * sin(anim_time * 8.0)
	if _scratch_quad.size() != 4:
		_scratch_quad.resize(4)
	if _scratch_quad_loop.size() != 5:
		_scratch_quad_loop.resize(5)
	_scratch_quad[0] = mid + dir * node_r
	_scratch_quad[1] = mid + perp * (node_r * 0.72)
	_scratch_quad[2] = mid - dir * node_r
	_scratch_quad[3] = mid - perp * (node_r * 0.72)
	_scratch_quad_loop[0] = _scratch_quad[0]
	_scratch_quad_loop[1] = _scratch_quad[1]
	_scratch_quad_loop[2] = _scratch_quad[2]
	_scratch_quad_loop[3] = _scratch_quad[3]
	_scratch_quad_loop[4] = _scratch_quad[0]
	bridge.draw_colored_polygon(_scratch_quad, track_col)
	bridge.draw_polyline(_scratch_quad_loop, ink, 2.0, true)

	_scratch_quad[0] = mid + dir * (node_r * 0.50)
	_scratch_quad[1] = mid + perp * (node_r * 0.36)
	_scratch_quad[2] = mid - dir * (node_r * 0.50)
	_scratch_quad[3] = mid - perp * (node_r * 0.36)
	bridge.draw_colored_polygon(_scratch_quad, core_col)


static func _draw_default_bridge(bridge: Node2D, a: Vector2, b: Vector2, fade: float, ink: Color, elem_a: int, elem_b: int) -> void:
	var col_a := ElementalComponent.get_element_color(elem_a)
	var col_b := ElementalComponent.get_element_color(elem_b)
	var mid_pt := (a + b) * 0.5
	bridge.draw_line(a, b, ink, 4.8)
	bridge.draw_line(a, mid_pt, Color(col_a.r, col_a.g, col_a.b, 0.88 * fade), 2.6)
	bridge.draw_line(mid_pt, b, Color(col_b.r, col_b.g, col_b.b, 0.88 * fade), 2.6)
