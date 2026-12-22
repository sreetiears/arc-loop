extends Control
## HUD 左下元素菱形晶格指示器：暗石底座 + 双切面棱晶 + 粗墨描边 + 激活金框与缩放弹跳 + 底部数字键标。

const UI := preload("res://scenes/ui/UITheme.gd")

var element_color: Color = UI.GOLD:
	set(v):
		if not element_color.is_equal_approx(v):
			element_color = v
			queue_redraw()

var key_hint: String = "":
	set(v):
		if key_hint != v:
			key_hint = v
			queue_redraw()

var active: bool = false:
	set(v):
		if active != v:
			active = v
			if active:
				_pop = 1.0
			queue_redraw()

var _pop: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(32.0, 48.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


func set_active(v: bool) -> void:
	active = v


func _process(delta: float) -> void:
	if _pop > 0.0:
		_pop = maxf(0.0, _pop - delta * 4.5)
		queue_redraw()


func _draw() -> void:
	var center := Vector2(16.0, 16.0)

	# ① 暗石菱形凹槽底座（确保非激活元素在暗色地牢底上也清晰可见）
	var sock_r := 12.5
	var sock_pts := PackedVector2Array([
		center + Vector2(0.0, -sock_r),
		center + Vector2(sock_r, 0.0),
		center + Vector2(0.0, sock_r),
		center + Vector2(-sock_r, 0.0),
	])
	var sock_loop := PackedVector2Array([sock_pts[0], sock_pts[1], sock_pts[2], sock_pts[3], sock_pts[0]])
	draw_colored_polygon(sock_pts, Color(0.08, 0.072, 0.092, 0.92))
	draw_polyline(sock_loop, UI.FRAME if active else UI.FRAME_DIM, 1.3, true)

	# ② 棱晶主体（激活时放大 + 弹跳）
	var r := (10.2 + _pop * 2.2) if active else 7.6
	var pts := PackedVector2Array([
		center + Vector2(0.0, -r),
		center + Vector2(r, 0.0),
		center + Vector2(0.0, r),
		center + Vector2(-r, 0.0),
	])
	var shadow_pts := PackedVector2Array([
		pts[0] + Vector2(0.0, 2.0),
		pts[1] + Vector2(0.0, 2.0),
		pts[2] + Vector2(0.0, 2.0),
		pts[3] + Vector2(0.0, 2.0),
	])
	draw_colored_polygon(shadow_pts, Color(0.0, 0.0, 0.0, 0.42))

	var base_fill := element_color if active else element_color.darkened(0.28)
	draw_colored_polygon(pts, base_fill)

	# 上半切面微高光，打造立体宝石质感
	var top_facet := PackedVector2Array([pts[0], pts[1], center, pts[3]])
	draw_colored_polygon(top_facet, base_fill.lightened(0.22 if active else 0.12))

	var outline_pts := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
	draw_polyline(outline_pts, UI.INK, 2.0, true)

	if active:
		draw_circle(center + Vector2(0.0, -r * 0.25), 2.0, Color(1.0, 0.98, 0.92, 0.85))
		var r2 := r + 4.0
		var gold_pts := PackedVector2Array([
			center + Vector2(0.0, -r2),
			center + Vector2(r2, 0.0),
			center + Vector2(0.0, r2),
			center + Vector2(-r2, 0.0),
			center + Vector2(0.0, -r2),
		])
		draw_polyline(gold_pts, UI.GOLD_BRIGHT, 1.8, true)

	# ③ 底部数字快切键标 [1-4]
	if not key_hint.is_empty():
		var f := get_theme_default_font()
		if f != null:
			var col := UI.GOLD_BRIGHT if active else UI.TEXT_DIM
			var base_y := 45.0
			draw_string_outline(f, Vector2(0.0, base_y), key_hint, HORIZONTAL_ALIGNMENT_CENTER, 32.0, 10, 3, UI.INK)
			draw_string(f, Vector2(0.0, base_y), key_hint, HORIZONTAL_ALIGNMENT_CENTER, 32.0, 10, col)
