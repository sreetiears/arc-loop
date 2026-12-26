extends RefCounted
## 雷绳三层电浆 Line2D/Shader（深墨描边 + 电紫护套 + 白金高能内芯）、伴随编织电丝与高张力封口靶标绘制。

const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const ELECTRO_VIOLET: Color = Color(0.68, 0.34, 0.98, 1.0)
const ELECTRO_GOLD: Color = Color(1.00, 0.92, 0.56, 1.0)
const CONDUIT_MINT: Color = Color(0.24, 0.94, 0.78, 1.0)


static func setup_lines(rope: Node2D) -> void:
	var tex_img := Image.create(16, 4, false, Image.FORMAT_RGBA8)
	tex_img.fill(Color.WHITE)
	var rope_texture := ImageTexture.create_from_image(tex_img)
	rope._rope_texture = rope_texture

	var rope_shader: Shader = null
	if ResourceLoader.exists("res://shaders/arc_rope.gdshader"):
		rope_shader = load("res://shaders/arc_rope.gdshader") as Shader

	# 0. 深墨描边底层（瘦身降噪：细轮廓不抢主体戏）
	var ink_line := Line2D.new()
	ink_line.width = 5.2
	ink_line.joint_mode = Line2D.LINE_JOINT_ROUND
	ink_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	ink_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	ink_line.default_color = Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.44)
	rope.add_child(ink_line)
	rope._ink_line = ink_line

	# 1. 电光紫高压护套（克制收细，常态通透不遮人）
	var outer_line := Line2D.new()
	outer_line.width = 5.0
	outer_line.joint_mode = Line2D.LINE_JOINT_ROUND
	outer_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	outer_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	outer_line.default_color = Color(0.62, 0.30, 0.94, 0.24)
	outer_line.texture = rope_texture
	outer_line.texture_mode = Line2D.LINE_TEXTURE_TILE
	outer_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if rope_shader != null:
		var outer_mat := ShaderMaterial.new()
		outer_mat.shader = rope_shader
		outer_mat.set_shader_parameter("is_core", 0.0)
		outer_mat.set_shader_parameter("flow_speed", 4.2)
		outer_mat.set_shader_parameter("pulse_freq", 0.16)
		outer_mat.set_shader_parameter("jitter_amp", 0.10)
		outer_mat.set_shader_parameter("conduit_boost", 0.0)
		outer_mat.set_shader_parameter("tension_level", 0.0)
		outer_line.material = outer_mat
		rope._outer_mat = outer_mat
	rope.add_child(outer_line)
	rope._outer_line = outer_line

	# 2. 纤细电紫+白金核心丝（常态沉稳，闭合/命中瞬间提亮）
	var core_line := Line2D.new()
	core_line.width = 2.0
	core_line.joint_mode = Line2D.LINE_JOINT_ROUND
	core_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	core_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	core_line.default_color = Color(0.74, 0.50, 0.96, 0.80)
	core_line.texture = rope_texture
	core_line.texture_mode = Line2D.LINE_TEXTURE_TILE
	core_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if rope_shader != null:
		var core_mat := ShaderMaterial.new()
		core_mat.shader = rope_shader
		core_mat.set_shader_parameter("is_core", 1.0)
		core_mat.set_shader_parameter("flow_speed", 4.8)
		core_mat.set_shader_parameter("pulse_freq", 0.16)
		core_mat.set_shader_parameter("jitter_amp", 0.10)
		core_mat.set_shader_parameter("conduit_boost", 0.0)
		core_mat.set_shader_parameter("tension_level", 0.0)
		core_line.material = core_mat
		rope._core_mat = core_mat
	rope.add_child(core_line)
	rope._core_line = core_line

	rope._last_conduit_shader_state = -1
	rope._last_conduit_line_state = -1
	rope._last_tension_sent = -1.0
	rope._diamond_scratch.resize(4)
	rope._diamond_loop_scratch.resize(5)
	refresh_conduit_shader_params(rope)


static func sync_visual_lines(rope: Node2D, live_tip = null) -> void:
	var pts: PackedVector2Array = rope._line_pts_scratch
	var trail: Array[Vector2] = rope.trail_points
	var base_count := trail.size()
	var has_live := (live_tip != null and base_count > 0)
	var total_count := base_count + (1 if has_live else 0)
	if pts.size() != total_count:
		pts.resize(total_count)
	for i in range(base_count):
		pts[i] = trail[i]
	if has_live:
		pts[base_count] = live_tip as Vector2

	var is_conduit := float(rope._conduit_timer) > 0.0
	var line_state := 1 if is_conduit else 0
	var line_col_dirty := (int(rope._last_conduit_line_state) != line_state)
	if line_col_dirty:
		rope._last_conduit_line_state = line_state

	if rope._ink_line != null:
		rope._ink_line.points = pts
	if rope._outer_line != null:
		if line_col_dirty:
			rope._outer_line.default_color = (
				Color(0.28, 0.82, 0.76, 0.26)
				if is_conduit
				else Color(0.62, 0.30, 0.94, 0.24)
			)
		rope._outer_line.points = pts
	if rope._core_line != null:
		if line_col_dirty:
			rope._core_line.default_color = (
				Color(0.64, 0.94, 0.86, 0.86)
				if is_conduit
				else Color(0.74, 0.50, 0.96, 0.80)
			)
		rope._core_line.points = pts
	refresh_conduit_shader_params(rope)


static func refresh_conduit_shader_params(rope: Node2D) -> void:
	var is_conduit := float(rope._conduit_timer) > 0.0
	var desired_state := 1 if is_conduit else 0
	var tension := float(rope.get_closure_progress()) if bool(rope._preview_active) else 0.0
	var state_dirty := (int(rope._last_conduit_shader_state) != desired_state)
	var tension_dirty := (absf(tension - float(rope._last_tension_sent)) > 0.02)
	if not state_dirty and not tension_dirty:
		return

	rope._last_conduit_shader_state = desired_state
	rope._last_tension_sent = tension
	var boost := 1.0 if is_conduit else 0.0
	if rope._outer_mat != null:
		if state_dirty:
			rope._outer_mat.set_shader_parameter("flow_speed", 7.0 if is_conduit else 4.2)
			rope._outer_mat.set_shader_parameter("conduit_boost", boost)
		rope._outer_mat.set_shader_parameter("tension_level", tension)
	if rope._core_mat != null:
		if state_dirty:
			rope._core_mat.set_shader_parameter("flow_speed", 7.8 if is_conduit else 4.8)
			rope._core_mat.set_shader_parameter("conduit_boost", boost)
		rope._core_mat.set_shader_parameter("tension_level", tension)


static func draw_rope_effects(rope: Node2D) -> void:
	var is_conduit := float(rope._conduit_timer) > 0.0
	var tension := float(rope.get_closure_progress()) if bool(rope._preview_active) else 0.0
	var now_sec := float(Time.get_ticks_msec()) * 0.001

	# 0. 编织伴随细电丝仅在“即将闭合 (tension > 0.25)”或“引雷风道”重点状态下浮现，平时保持画面干净
	var trail: Array[Vector2] = rope.trail_points
	if bool(rope.is_emitting) and (tension > 0.25 or is_conduit) and trail.size() >= 4:
		var braid_pts: PackedVector2Array = rope._braid_pts_scratch
		var step_i := 2 if trail.size() > 28 else 1
		var sample_n := 0
		for idx in range(0, trail.size(), step_i):
			sample_n += 1
		if sample_n >= 3:
			if braid_pts.size() != sample_n:
				braid_pts.resize(sample_n)
			var w_idx := 0
			var amp := lerpf(2.4, 4.8, tension) + (1.0 if is_conduit else 0.0)
			var freq := 0.85
			var speed := lerpf(16.0, 26.0, tension)
			for idx in range(0, trail.size(), step_i):
				var p := trail[idx]
				var next_i := mini(trail.size() - 1, idx + 1)
				var prev_i := maxi(0, idx - 1)
				var tangent := trail[next_i] - trail[prev_i]
				var t_len := tangent.length()
				var perp := Vector2(-tangent.y, tangent.x) / t_len if t_len > 0.001 else Vector2.UP
				var s_val := sin(float(idx) * freq - now_sec * speed)
				var env := 0.0 if (idx == 0 or idx == trail.size() - 1) else 1.0
				braid_pts[w_idx] = p + perp * (s_val * amp * env)
				w_idx += 1
			var braid_col := ELECTRO_VIOLET.lerp(ELECTRO_GOLD, tension * 0.72)
			if is_conduit:
				braid_col = braid_col.lerp(CONDUIT_MINT, 0.45)
			braid_col.a = lerpf(0.28, 0.68, tension)
			rope.draw_polyline(braid_pts, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, braid_col.a * 0.50), 1.8, true)
			rope.draw_polyline(braid_pts, braid_col, 1.0, true)

	# 1. 菱形电珠判定点（常态低调 2.3px，仅在命中敌人瞬间膨胀为白金星芒）
	var base_node_col := CONDUIT_MINT.lerp(ELECTRO_GOLD, 0.30) if is_conduit else ELECTRO_VIOLET.lerp(ELECTRO_GOLD, tension * 0.50)
	var arc_nodes: Array[Vector2] = rope.arc_nodes
	var d_poly: PackedVector2Array = rope._diamond_scratch
	var d_loop: PackedVector2Array = rope._diamond_loop_scratch
	if d_poly.size() != 4:
		d_poly.resize(4)
	if d_loop.size() != 5:
		d_loop.resize(5)
	for i in range(arc_nodes.size()):
		var p := arc_nodes[i]
		var pulse_t := float(rope._get_hit_pulse_strength_at(p))
		var r := lerpf(2.3, 4.8, pulse_t)
		var fill_col := base_node_col.lerp(ELECTRO_GOLD, pulse_t)
		fill_col.a = lerpf(0.46, 0.94, pulse_t)
		d_poly[0] = p + Vector2(0.0, -r)
		d_poly[1] = p + Vector2(r * 0.82, 0.0)
		d_poly[2] = p + Vector2(0.0, r)
		d_poly[3] = p + Vector2(-r * 0.82, 0.0)
		d_loop[0] = d_poly[0]
		d_loop[1] = d_poly[1]
		d_loop[2] = d_poly[2]
		d_loop[3] = d_poly[3]
		d_loop[4] = d_poly[0]
		rope.draw_colored_polygon(d_poly, fill_col)
		rope.draw_polyline(d_loop, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, lerpf(0.40, 0.82, pulse_t)), 1.0, true)
		if pulse_t > 0.08:
			var spark_r := lerpf(3.5, 8.0, pulse_t)
			var core_col := Color(1.0, 0.98, 0.86, 0.90 * pulse_t)
			rope.draw_line(p + Vector2(-spark_r, 0.0), p + Vector2(spark_r, 0.0), core_col, 1.3, true)
			rope.draw_line(p + Vector2(0.0, -spark_r), p + Vector2(0.0, spark_r), core_col, 1.3, true)

	# 2. 深墨描边 5 点分形跳跃电弧（电紫鞘 + 白金核心）
	var active_zaps: Array[Dictionary] = rope._active_zaps
	if not active_zaps.is_empty():
		var zap_pts: PackedVector2Array = rope._zap_pts_scratch
		if zap_pts.size() != 5:
			zap_pts.resize(5)
		for zap in active_zaps:
			var a: Vector2 = zap["from"]
			var b: Vector2 = zap["to"]
			var ttl_ratio := clampf(float(zap["ttl"]) / 0.10, 0.25, 1.0)
			var zap_ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.82 * ttl_ratio)
			var zap_col := Color(0.76, 0.44, 1.0, 0.92 * ttl_ratio)
			var zap_core := Color(1.0, 0.96, 0.78, 0.96 * ttl_ratio)
			var diff := b - a
			var dist := diff.length()
			if dist < 4.0:
				rope.draw_line(a, b, zap_ink, 3.4, true)
				rope.draw_line(a, b, zap_col, 1.8, true)
			else:
				var perp := Vector2(-diff.y, diff.x) / dist
				var jitter_scale := clampf(dist * 0.16, 4.5, 12.0)
				zap_pts[0] = a
				for s in range(1, 4):
					var frac := float(s) * 0.25
					var env := sin(frac * PI)
					zap_pts[s] = a.lerp(b, frac) + perp * randf_range(-jitter_scale, jitter_scale) * env
				zap_pts[4] = b
				rope.draw_polyline(zap_pts, zap_ink, 3.6, true)
				rope.draw_polyline(zap_pts, zap_col, 2.0, true)
				rope.draw_polyline(zap_pts, zap_core, 0.95, true)

	# 3. 准闭合高张力磁吸导引与旋转锁扣准星（>=0.72 达到松手自动封口阈值时额外跃出金色磁吸电弧）
	if bool(rope._preview_active):
		var preview_from: Vector2 = rope._preview_from
		if bool(rope.is_emitting) and rope.get_parent() is Node2D:
			var p_node := rope.get_parent() as Node2D
			if is_instance_valid(p_node):
				preview_from = p_node.global_position
		var preview_to: Vector2 = rope._preview_to
		var closure_progress := tension
		var dash_spacing := lerpf(11.0, 4.2, closure_progress)
		var line_w := lerpf(2.2, 3.4, closure_progress)
		var preview_alpha := lerpf(0.54, 0.98, closure_progress)
		var preview_col := ELECTRO_VIOLET.lerp(ELECTRO_GOLD, closure_progress)
		preview_col.a = preview_alpha
		var preview_ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, preview_alpha * 0.85)

		rope.draw_dashed_line(preview_from, preview_to, preview_ink, line_w + 2.2, dash_spacing)
		rope.draw_dashed_line(preview_from, preview_to, preview_col, line_w, dash_spacing)

		# 达到松手可自动闭合阈值（0.72）时，追加实时的分形磁吸锁扣电弧，手感极其明确
		if closure_progress >= 0.72:
			var z_pts: PackedVector2Array = rope._zap_pts_scratch
			if z_pts.size() != 5:
				z_pts.resize(5)
			var seg := preview_to - preview_from
			var seg_len := seg.length()
			if seg_len > 6.0:
				var p_perp := Vector2(-seg.y, seg.x) / seg_len
				z_pts[0] = preview_from
				for s in range(1, 4):
					var f := float(s) * 0.25
					var j := sin(now_sec * 42.0 + float(s) * 2.4) * clampf(seg_len * 0.08, 3.0, 9.0) * sin(f * PI)
					z_pts[s] = preview_from.lerp(preview_to, f) + p_perp * j
				z_pts[4] = preview_to
				rope.draw_polyline(z_pts, Color(1.0, 0.96, 0.74, preview_alpha), 1.5, true)

		# 旋转四象限收缩磁吸准星
		var pulse_wave := 0.5 + 0.5 * sin(now_sec * 16.0)
		var ring_r := lerpf(16.0, 6.2, closure_progress) + (1.0 - closure_progress) * 2.2 * pulse_wave
		var rot_base := now_sec * lerpf(2.4, 6.5, closure_progress)
		for q in range(4):
			var a0 := rot_base + float(q) * (PI * 0.5)
			var a1 := a0 + 0.62
			rope.draw_arc(preview_to, ring_r, a0, a1, 6, preview_ink, 3.6)
			rope.draw_arc(preview_to, ring_r, a0, a1, 6, preview_col, 2.0)
		rope.draw_circle(preview_to, lerpf(3.2, 4.8, closure_progress), preview_ink)
		rope.draw_circle(preview_to, lerpf(2.0, 3.4, closure_progress), Color(1.0, 0.98, 0.84, preview_alpha))

	# 3.5 首根元素桩挂钩待连通导引虚线与旋转锚定环
	if bool(rope.is_emitting) and rope._visited_pylons.size() == 1 and rope.get_parent() is Node2D:
		var p0 := rope._visited_pylons[0] as ElementalPylon
		if p0 != null and is_instance_valid(p0) and not p0.is_queued_for_deletion():
			var owner_player := rope.get_parent() as Node2D
			var link_col := ElementalComponent.get_element_color(p0.element)
			var link_ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.72)
			link_col.a = 0.82
			rope.draw_dashed_line(p0.global_position, owner_player.global_position, link_ink, 3.6, 8.0)
			rope.draw_dashed_line(p0.global_position, owner_player.global_position, link_col, 1.8, 8.0)
			for k in range(2):
				var sa := now_sec * 2.8 + float(k) * PI
				rope.draw_arc(p0.global_position, 20.0, sa, sa + PI * 0.65, 12, link_ink, 3.2)
				rope.draw_arc(p0.global_position, 20.0, sa, sa + PI * 0.65, 12, link_col, 1.8)

	# 4. 断线过热警报提示
	var cut_fx_timer := float(rope._cut_fx_timer)
	if cut_fx_timer > 0.0:
		var t := clampf(cut_fx_timer / 0.45, 0.0, 1.0)
		rope.draw_arc(rope._last_cut_pos, lerpf(12.0, 52.0, 1.0 - t), 0.0, TAU, 24, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, t * 0.75), 4.0)
		rope.draw_arc(rope._last_cut_pos, lerpf(12.0, 52.0, 1.0 - t), 0.0, TAU, 24, Color(1.0, 0.28, 0.40, t * 0.92), 2.2)
	var overheat_timer := float(rope._overheat_timer)
	if overheat_timer > 0.0 and rope.get_parent() is Node2D:
		var p_pos := (rope.get_parent() as Node2D).global_position
		rope.draw_arc(p_pos, 28.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(overheat_timer, 0.0, 1.0), 20, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.80), 4.2)
		rope.draw_arc(p_pos, 28.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(overheat_timer, 0.0, 1.0), 20, Color(1.0, 0.30, 0.38, 0.92), 2.4)
