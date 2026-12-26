extends RefCounted
## 雷绳双层 Line2D/Shader 初始化、实时线点同步与电珠/电弧/闭合张力预览绘制。


static func setup_lines(rope: Node2D) -> void:
	var tex_img := Image.create(16, 4, false, Image.FORMAT_RGBA8)
	tex_img.fill(Color.WHITE)
	var rope_texture := ImageTexture.create_from_image(tex_img)
	rope._rope_texture = rope_texture

	var rope_shader: Shader = null
	if ResourceLoader.exists("res://shaders/arc_rope.gdshader"):
		rope_shader = load("res://shaders/arc_rope.gdshader") as Shader

	var outer_line := Line2D.new()
	outer_line.width = 6.5
	outer_line.joint_mode = Line2D.LINE_JOINT_ROUND
	outer_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	outer_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	outer_line.default_color = Color(0.28, 0.62, 0.92, 0.16)
	outer_line.texture = rope_texture
	outer_line.texture_mode = Line2D.LINE_TEXTURE_TILE
	outer_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if rope_shader != null:
		var outer_mat := ShaderMaterial.new()
		outer_mat.shader = rope_shader
		outer_mat.set_shader_parameter("is_core", 0.0)
		outer_mat.set_shader_parameter("flow_speed", 3.8)
		outer_mat.set_shader_parameter("pulse_freq", 0.14)
		outer_mat.set_shader_parameter("jitter_amp", 0.10)
		outer_mat.set_shader_parameter("conduit_boost", 0.0)
		outer_line.material = outer_mat
		rope._outer_mat = outer_mat
	rope.add_child(outer_line)
	rope._outer_line = outer_line

	var core_line := Line2D.new()
	core_line.width = 2.5
	core_line.joint_mode = Line2D.LINE_JOINT_ROUND
	core_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	core_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	core_line.default_color = Color(0.55, 0.88, 1.0, 0.96)
	core_line.texture = rope_texture
	core_line.texture_mode = Line2D.LINE_TEXTURE_TILE
	core_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if rope_shader != null:
		var core_mat := ShaderMaterial.new()
		core_mat.shader = rope_shader
		core_mat.set_shader_parameter("is_core", 1.0)
		core_mat.set_shader_parameter("flow_speed", 4.2)
		core_mat.set_shader_parameter("pulse_freq", 0.14)
		core_mat.set_shader_parameter("jitter_amp", 0.08)
		core_mat.set_shader_parameter("conduit_boost", 0.0)
		core_line.material = core_mat
		rope._core_mat = core_mat
	rope.add_child(core_line)
	rope._core_line = core_line

	rope._last_conduit_shader_state = -1
	rope._last_conduit_line_state = -1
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

	if rope._outer_line != null:
		if line_col_dirty:
			rope._outer_line.default_color = (
				Color(0.38, 0.78, 0.96, 0.24)
				if is_conduit
				else Color(0.28, 0.62, 0.92, 0.16)
			)
		rope._outer_line.points = pts
	if rope._core_line != null:
		if line_col_dirty:
			rope._core_line.default_color = (
				Color(0.68, 0.94, 1.0, 0.98)
				if is_conduit
				else Color(0.55, 0.88, 1.0, 0.96)
			)
		rope._core_line.points = pts
	refresh_conduit_shader_params(rope)


static func refresh_conduit_shader_params(rope: Node2D) -> void:
	var is_conduit := float(rope._conduit_timer) > 0.0
	var desired_state := 1 if is_conduit else 0
	if int(rope._last_conduit_shader_state) == desired_state:
		return
	rope._last_conduit_shader_state = desired_state
	var boost := 1.0 if is_conduit else 0.0
	if rope._outer_mat != null:
		rope._outer_mat.set_shader_parameter("flow_speed", 6.8 if is_conduit else 3.8)
		rope._outer_mat.set_shader_parameter("conduit_boost", boost)
	if rope._core_mat != null:
		rope._core_mat.set_shader_parameter("flow_speed", 7.6 if is_conduit else 4.2)
		rope._core_mat.set_shader_parameter("conduit_boost", boost)


static func draw_rope_effects(rope: Node2D) -> void:
	# 1. 绘制固定步长电珠判定点（近期命中目标时膨胀至 4.2px 并点亮纯白内芯）
	var is_conduit := float(rope._conduit_timer) > 0.0
	var node_col := Color(0.75, 0.98, 1.0, 0.60) if is_conduit else Color(0.62, 0.90, 1.0, 0.45)
	var arc_nodes: Array[Vector2] = rope.arc_nodes
	for i in range(arc_nodes.size()):
		var p := arc_nodes[i]
		var pulse_t := float(rope._get_hit_pulse_strength_at(p))
		var radius := lerpf(2.2, 4.2, pulse_t)
		var draw_col := node_col.lerp(Color(0.84, 0.97, 1.0, 0.92), pulse_t)
		rope.draw_circle(p, radius, draw_col)
		if pulse_t > 0.02:
			rope.draw_circle(p, lerpf(1.0, 2.1, pulse_t), Color(0.97, 0.99, 1.0, 0.95 * pulse_t))

	# 2. 绘制 4~5 点分形细碎电弧跳跃线（复用预分配 scratch 缓冲）
	var active_zaps: Array[Dictionary] = rope._active_zaps
	if not active_zaps.is_empty():
		var zap_pts: PackedVector2Array = rope._zap_pts_scratch
		if zap_pts.size() != 5:
			zap_pts.resize(5)
		for zap in active_zaps:
			var a: Vector2 = zap["from"]
			var b: Vector2 = zap["to"]
			var ttl_ratio := clampf(float(zap["ttl"]) / 0.10, 0.25, 1.0)
			var zap_col := Color(0.64, 0.91, 1.0, 0.72 * ttl_ratio)
			var diff := b - a
			var dist := diff.length()
			if dist < 4.0:
				rope.draw_line(a, b, zap_col, 1.4, true)
			else:
				var perp := Vector2(-diff.y, diff.x) / dist
				var jitter_scale := clampf(dist * 0.14, 4.0, 11.0)
				zap_pts[0] = a
				for s in range(1, 4):
					var frac := float(s) * 0.25
					var env := sin(frac * PI)
					zap_pts[s] = a.lerp(b, frac) + perp * randf_range(-jitter_scale, jitter_scale) * env
				zap_pts[4] = b
				rope.draw_polyline(zap_pts, zap_col, 1.4, true)

	# 3. 绘制准闭合张力预告虚线与收缩磁吸靶点环（起点实时锚定玩家位置，消除 18px 滞后脱节）
	if bool(rope._preview_active):
		var preview_from: Vector2 = rope._preview_from
		if bool(rope.is_emitting) and rope.get_parent() is Node2D:
			var p_node := rope.get_parent() as Node2D
			if is_instance_valid(p_node):
				preview_from = p_node.global_position
		var preview_to: Vector2 = rope._preview_to
		var closure_progress := float(rope.get_closure_progress())
		var dash_spacing := lerpf(12.0, 4.5, closure_progress)
		var line_w := lerpf(2.0, 3.0, closure_progress)
		var preview_alpha := lerpf(0.45, 0.95, closure_progress)
		var preview_col := Color(0.68, 0.52, 1.0, preview_alpha).lerp(Color(0.76, 0.97, 1.0, preview_alpha), closure_progress)
		rope.draw_dashed_line(preview_from, preview_to, preview_col, line_w, dash_spacing)
		var pulse_wave := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.016)
		var ring_r := lerpf(14.0, 5.5, closure_progress) + (1.0 - closure_progress) * 2.0 * pulse_wave
		rope.draw_arc(preview_to, ring_r, 0.0, TAU, 20, preview_col, lerpf(1.4, 2.2, closure_progress))
		rope.draw_circle(preview_to, lerpf(2.0, 3.6, closure_progress), Color(0.92, 0.98, 1.0, preview_alpha))

	# 3.5 首根元素桩挂钩待连通导引虚线与锚定环
	if bool(rope.is_emitting) and rope._visited_pylons.size() == 1 and rope.get_parent() is Node2D:
		var p0 := rope._visited_pylons[0] as ElementalPylon
		if p0 != null and is_instance_valid(p0) and not p0.is_queued_for_deletion():
			var owner_player := rope.get_parent() as Node2D
			var link_col := ElementalComponent.get_element_color(p0.element)
			link_col.a = 0.58
			rope.draw_dashed_line(p0.global_position, owner_player.global_position, link_col, 1.6, 6.0)
			rope.draw_arc(p0.global_position, 18.0, 0.0, TAU, 24, Color(link_col.r, link_col.g, link_col.b, 0.72), 1.6)

	# 4. 断线过热警报提示
	var cut_fx_timer := float(rope._cut_fx_timer)
	if cut_fx_timer > 0.0:
		var t := clampf(cut_fx_timer / 0.45, 0.0, 1.0)
		rope.draw_arc(rope._last_cut_pos, lerpf(12.0, 48.0, 1.0 - t), 0.0, TAU, 24, Color(1.0, 0.36, 0.42, t * 0.75), 2.0)
	var overheat_timer := float(rope._overheat_timer)
	if overheat_timer > 0.0 and rope.get_parent() is Node2D:
		var p_pos := (rope.get_parent() as Node2D).global_position
		rope.draw_arc(p_pos, 28.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(overheat_timer, 0.0, 1.0), 20, Color(1.0, 0.34, 0.40, 0.80), 2.2)
