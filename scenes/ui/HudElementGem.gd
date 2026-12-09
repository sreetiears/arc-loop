extends Control
## HUD 左下元素菱形指示器：扁平色块 + 墨线描边 + 激活金框，无发光。

const UI := preload("res://scenes/ui/UITheme.gd")

var element_color: Color = UI.GOLD:
	set(v):
		if not element_color.is_equal_approx(v):
			element_color = v
			queue_redraw()

var active: bool = false:
	set(v):
		if active != v:
			active = v
			queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(26.0, 30.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


func set_active(v: bool) -> void:
	active = v


func _draw() -> void:
	var center := Vector2(13.0, 14.0)
	var r := 10.0 if active else 7.0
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
	draw_colored_polygon(shadow_pts, Color(0.0, 0.0, 0.0, 0.40))

	var fill := element_color if active else element_color.darkened(0.50)
	draw_colored_polygon(pts, fill)

	var outline_pts := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
	draw_polyline(outline_pts, UI.INK, 2.0)

	if active:
		var r2 := r + 4.0
		var gold_pts := PackedVector2Array([
			center + Vector2(0.0, -r2),
			center + Vector2(r2, 0.0),
			center + Vector2(0.0, r2),
			center + Vector2(-r2, 0.0),
			center + Vector2(0.0, -r2),
		])
		draw_polyline(gold_pts, UI.GOLD, 1.5)
