extends RefCounted
## 教学关卡地面动态引导绘制器：使用与地下城一致的暖金羊皮纸/元素色矢量风格与深墨轮廓。


static func draw_step_guide(canvas: CanvasItem, step_idx: int, anim_time: float, state: Dictionary) -> void:
	var ink_col := Color(0.07, 0.06, 0.09, 0.85)
	var gold_col := Color(0.88, 0.72, 0.36, 1.0)
	var parchment_col := Color(0.86, 0.80, 0.66, 0.45)

	var tutorial_finished := bool(state.get("tutorial_finished", false))
	if tutorial_finished:
		var left_portal_pos: Vector2 = state.get("left_portal_pos", Vector2(-260.0, -340.0))
		var right_portal_pos: Vector2 = state.get("right_portal_pos", Vector2(260.0, -340.0))
		_draw_portal_chevrons(canvas, left_portal_pos, gold_col, anim_time, ink_col)
		_draw_portal_chevrons(canvas, right_portal_pos, Color(0.36, 0.78, 0.62, 1.0), anim_time + 1.2, ink_col)
		return

	match step_idx:
		0:
			var dummy_pos: Vector2 = state.get("dummy_pos", Vector2(0.0, -40.0))
			var player_pos: Vector2 = state.get("player_pos", Vector2(0.0, 200.0))
			var pulse := 0.5 + 0.5 * sin(anim_time * 4.0)
			_draw_dashed_ring(canvas, dummy_pos, 58.0 + pulse * 6.0, 20, Color(gold_col.r, gold_col.g, gold_col.b, 0.55 + pulse * 0.25), 2.2)
			_draw_dashed_ring(canvas, dummy_pos, 108.0, 28, Color(parchment_col.r, parchment_col.g, parchment_col.b, 0.25), 1.4)
			if player_pos.distance_to(dummy_pos) > 120.0:
				_draw_animated_path_arrow(canvas, player_pos, dummy_pos, gold_col, anim_time, 56.0, 66.0)

		1:
			var center_pos: Vector2 = state.get("center_pos", Vector2(0.0, -40.0))
			var guide_r := 155.0
			_draw_dashed_ring(canvas, center_pos, guide_r, 36, Color(gold_col.r, gold_col.g, gold_col.b, 0.42), 2.0)
			var orbit_angle := anim_time * 1.95
			var spark_pos := center_pos + Vector2(cos(orbit_angle), sin(orbit_angle)) * guide_r
			# 切线方向小箭头
			var tangent := Vector2(-sin(orbit_angle), cos(orbit_angle))
			var tip := spark_pos + tangent * 12.0
			var side := Vector2(-tangent.y, tangent.x)
			var arrow_pts := PackedVector2Array([
				tip,
				spark_pos - tangent * 4.0 + side * 6.0,
				spark_pos - tangent * 4.0 - side * 6.0,
			])
			canvas.draw_colored_polygon(arrow_pts, ink_col)
			canvas.draw_colored_polygon(PackedVector2Array([
				tip - tangent * 1.5,
				spark_pos - tangent * 3.0 + side * 4.2,
				spark_pos - tangent * 3.0 - side * 4.2,
			]), gold_col)
			# 尾迹光点
			for k in range(1, 5):
				var ta := orbit_angle - float(k) * 0.14
				var tp := center_pos + Vector2(cos(ta), sin(ta)) * guide_r
				var fade := 1.0 - float(k) * 0.20
				canvas.draw_circle(tp, 3.2 * fade, Color(0.76, 0.62, 0.96, 0.55 * fade))
			canvas.draw_circle(spark_pos, 5.5, ink_col)
			canvas.draw_circle(spark_pos, 3.8, Color(0.95, 0.88, 0.68, 0.95))

		2:
			var pyro_pos: Vector2 = state.get("pyro_pos", Vector2(-210.0, -30.0))
			var hydro_pos: Vector2 = state.get("hydro_pos", Vector2(210.0, -30.0))
			var pyro_col := ElementalComponent.get_element_color(ElementalComponent.Element.PYRO)
			var hydro_col := ElementalComponent.get_element_color(ElementalComponent.Element.HYDRO)
			var pulse := 0.5 + 0.5 * sin(anim_time * 4.2)
			_draw_dashed_ring(canvas, pyro_pos, 56.0 + pulse * 4.0, 20, Color(pyro_col.r, pyro_col.g, pyro_col.b, 0.50), 2.0)
			# 水桩外圈更明亮，引导玩家触发月感电·雷暴云
			_draw_dashed_ring(canvas, hydro_pos, 60.0 + pulse * 8.0, 22, Color(hydro_col.r, hydro_col.g, hydro_col.b, 0.72 + pulse * 0.22), 2.6)
			canvas.draw_arc(hydro_pos, 82.0 + pulse * 10.0, 0.0, TAU, 36, Color(0.70, 0.88, 1.0, 0.18 + pulse * 0.12), 1.4)

		3:
			var wild_pos: Vector2 = state.get("wild_pylon_pos", Vector2(-180.0, -40.0))
			var target_pos: Vector2 = state.get("target_place_pos", Vector2(180.0, -40.0))
			var placed_pos: Vector2 = state.get("placed_pylon_pos", target_pos)
			var pylon_placed := bool(state.get("pylon_placed", false))
			var hydro_col := ElementalComponent.get_element_color(ElementalComponent.Element.HYDRO)
			var dendro_col := ElementalComponent.get_element_color(ElementalComponent.Element.DENDRO)
			var electro_col := ElementalComponent.get_element_color(ElementalComponent.Element.ELECTRO)
			var pulse := 0.5 + 0.5 * sin(anim_time * 4.6)

			_draw_dashed_ring(canvas, wild_pos, 54.0, 18, Color(hydro_col.r, hydro_col.g, hydro_col.b, 0.48), 1.8)

			if not pylon_placed:
				# 菱形插桩落点提示
				var d_r := 32.0 + pulse * 5.0
				var diamond := PackedVector2Array([
					target_pos + Vector2(0.0, -d_r),
					target_pos + Vector2(d_r, 0.0),
					target_pos + Vector2(0.0, d_r),
					target_pos + Vector2(-d_r, 0.0),
				])
				canvas.draw_colored_polygon(diamond, Color(dendro_col.r, dendro_col.g, dendro_col.b, 0.12 + pulse * 0.08))
				var loop := PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]])
				canvas.draw_polyline(loop, Color(dendro_col.r, dendro_col.g, dendro_col.b, 0.72 + pulse * 0.22), 2.2)
				canvas.draw_dashed_line(wild_pos, target_pos, Color(gold_col.r, gold_col.g, gold_col.b, 0.28), 1.8, 12.0)
			else:
				# 已插桩：高亮连线与游动电珠提示拖线连通
				_draw_dashed_ring(canvas, placed_pos, 54.0 + pulse * 4.0, 18, Color(dendro_col.r, dendro_col.g, dendro_col.b, 0.58), 2.0)
				canvas.draw_dashed_line(wild_pos, placed_pos, Color(electro_col.r, electro_col.g, electro_col.b, 0.72), 2.8, 12.0)
				var t := fmod(anim_time * 0.75, 1.0)
				var dot_pos := wild_pos.lerp(placed_pos, t)
				canvas.draw_circle(dot_pos, 7.5, ink_col)
				canvas.draw_circle(dot_pos, 5.2, Color(0.86, 0.74, 1.0, 0.96))

		4:
			var player_pos: Vector2 = state.get("player_pos", Vector2(0.0, 200.0))
			var wind_target_pos: Vector2 = state.get("wind_target_pos", Vector2(0.0, -100.0))
			var anemo_col := ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO)
			var pulse := 0.5 + 0.5 * sin(anim_time * 4.0)
			_draw_dashed_ring(canvas, wind_target_pos, 96.0 + pulse * 6.0, 28, Color(anemo_col.r, anemo_col.g, anemo_col.b, 0.42), 2.0)
			if player_pos.distance_to(wind_target_pos) > 85.0:
				_draw_wind_cone(canvas, player_pos, wind_target_pos, anemo_col, anim_time)

		5:
			var cryo_pos: Vector2 = state.get("cryo_pos", Vector2(-220.0, -40.0))
			var pyro_pos: Vector2 = state.get("pyro_pos", Vector2(220.0, -40.0))
			var cryo_col := ElementalComponent.get_element_color(ElementalComponent.Element.CRYO)
			var pyro_col := ElementalComponent.get_element_color(ElementalComponent.Element.PYRO)
			var pulse := 0.5 + 0.5 * sin(anim_time * 3.5)
			_draw_dashed_ring(canvas, cryo_pos, 56.0 + pulse * 3.0, 20, Color(cryo_col.r, cryo_col.g, cryo_col.b, 0.40), 1.8)
			_draw_dashed_ring(canvas, pyro_pos, 56.0 + pulse * 3.0, 20, Color(pyro_col.r, pyro_col.g, pyro_col.b, 0.40), 1.8)


static func _draw_dashed_ring(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	segments: int,
	color: Color,
	width: float
) -> void:
	for i in range(segments):
		if i % 2 == 1:
			continue
		var a1 := (TAU / float(segments)) * float(i)
		var a2 := (TAU / float(segments)) * float(i + 1)
		canvas.draw_arc(center, radius, a1, a2, 4, color, width)


static func _draw_animated_path_arrow(
	canvas: CanvasItem,
	from_pos: Vector2,
	to_pos: Vector2,
	color: Color,
	anim_time: float,
	start_pad: float,
	end_pad: float
) -> void:
	var vec := to_pos - from_pos
	var dist := vec.length()
	if dist <= start_pad + end_pad + 10.0:
		return
	var dir := vec / dist
	var start_pt := from_pos + dir * start_pad
	var end_pt := to_pos - dir * end_pad
	canvas.draw_dashed_line(start_pt, end_pt, Color(color.r, color.g, color.b, 0.48), 2.0, 12.0)

	var t := fmod(anim_time * 0.9, 1.0)
	var chevron_pos := start_pt.lerp(end_pt, t)
	var perp := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([
		chevron_pos + dir * 9.0,
		chevron_pos - dir * 5.0 + perp * 7.0,
		chevron_pos - dir * 5.0 - perp * 7.0,
	])
	canvas.draw_colored_polygon(pts, Color(color.r, color.g, color.b, 0.85))


static func _draw_wind_cone(
	canvas: CanvasItem,
	from_pos: Vector2,
	to_pos: Vector2,
	color: Color,
	anim_time: float
) -> void:
	var vec := to_pos - from_pos
	var dist := vec.length()
	if dist < 20.0:
		return
	var dir := vec / dist
	var perp := Vector2(-dir.y, dir.x)
	var cone_len := minf(dist - 40.0, 260.0)
	var p0 := from_pos + dir * 28.0
	var p1 := p0 + dir * cone_len + perp * 52.0
	var p2 := p0 + dir * cone_len - perp * 52.0
	var pulse := 0.5 + 0.5 * sin(anim_time * 4.5)
	canvas.draw_colored_polygon(
		PackedVector2Array([p0, p1, p2]),
		Color(color.r, color.g, color.b, 0.08 + pulse * 0.05)
	)
	_draw_animated_path_arrow(canvas, from_pos, to_pos, color, anim_time * 1.1, 32.0, 56.0)


static func _draw_portal_chevrons(
	canvas: CanvasItem,
	portal_pos: Vector2,
	color: Color,
	anim_time: float,
	ink_col: Color
) -> void:
	for i in range(3):
		var phase := fmod(anim_time * 1.4 + float(i) * 0.33, 1.0)
		var y_off := lerpf(160.0, 68.0, phase)
		var alpha := sin(phase * PI) * 0.90
		var center := portal_pos + Vector2(0.0, y_off)
		var pts := PackedVector2Array([
			center + Vector2(-18.0, 8.0),
			center + Vector2(0.0, -8.0),
			center + Vector2(18.0, 8.0),
		])
		canvas.draw_polyline(pts, Color(ink_col.r, ink_col.g, ink_col.b, alpha), 5.0)
		canvas.draw_polyline(pts, Color(color.r, color.g, color.b, alpha), 2.6)
