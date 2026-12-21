extends Node2D
## 对象池化冲刺残影节点。

var _vfx_in_idle: bool = false

var elapsed: float = 0.0
var duration: float = 0.20
var base_alpha: float = 0.68
var facing_angle: float = 0.0


func setup(world_pos: Vector2, dir: Vector2, p_duration: float = 0.20, p_alpha: float = 0.68) -> void:
	global_position = world_pos
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	facing_angle = d.angle()
	duration = maxf(0.06, p_duration)
	base_alpha = clampf(p_alpha, 0.1, 0.9)
	z_index = 8
	elapsed = 0.0
	queue_redraw()


func reset_pool_state() -> void:
	elapsed = 0.0
	duration = 0.20
	base_alpha = 0.68
	facing_angle = 0.0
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
	var a := clampf((1.0 - pow(t, 1.4)) * base_alpha, 0.0, 1.0)
	if a <= 0.005:
		return

	# 低饱和青蓝斗篷剪影 + 深墨描边（对齐 Player.gd 几何比例）
	var cloak_col := Color(0.42, 0.66, 0.84, a)
	var hood_col := Color(0.56, 0.78, 0.92, a * 0.82)
	var ink_col := Color(0.07, 0.06, 0.09, a)
	var tip_col := Color(0.68, 0.84, 0.94, a * 0.9)

	draw_circle(Vector2.ZERO, 13.0, cloak_col)
	draw_arc(Vector2(0.0, -2.5), 8.5, PI * 1.1, PI * 1.9, 12, hood_col, 2.6)
	draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 20, ink_col, 2.2)

	var tip_pts := PackedVector2Array([
		Vector2(18.0, 0.0).rotated(facing_angle),
		Vector2(12.5, 3.6).rotated(facing_angle),
		Vector2(12.5, -3.6).rotated(facing_angle),
	])
	draw_colored_polygon(tip_pts, tip_col)
	draw_polyline(PackedVector2Array([tip_pts[0], tip_pts[1], tip_pts[2], tip_pts[0]]), ink_col, 1.4)
