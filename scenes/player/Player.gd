class_name Player
extends CharacterBody2D
## 主角控制：高响应 8 向移动 + Shift 相位冲刺（带无敌帧，冲刺中不断线）。

@export var move_speed: float = 360.0
@export var dash_speed: float = 920.0
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 0.65

var _dash_timer: float = 0.0
var _dash_cd_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _facing_dir: Vector2 = Vector2.RIGHT
var _aim_locked: bool = false
var is_invulnerable: bool = false


func get_facing_dir() -> Vector2:
	return _facing_dir


func get_dash_cooldown_ratio() -> float:
	return clampf(_dash_cd_timer / maxf(0.01, dash_cooldown), 0.0, 1.0)


func set_aim_lock(locked: bool) -> void:
	_aim_locked = locked
	if locked:
		velocity = Vector2.ZERO


func refund_dash_cooldown(seconds: float) -> void:
	if seconds > 0.0:
		_dash_cd_timer = maxf(0.0, _dash_cd_timer - seconds)


func is_effectively_invulnerable() -> bool:
	return is_invulnerable or GameManager.god_mode


func _physics_process(delta: float) -> void:
	if _dash_cd_timer > 0.0:
		_dash_cd_timer = maxf(0.0, _dash_cd_timer - delta)

	if _aim_locked:
		if _dash_timer > 0.0:
			_dash_timer = 0.0
			is_invulnerable = false
		velocity = Vector2.ZERO
		move_and_slide()
		queue_redraw()
		return

	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_dir.length_squared() > 0.01:
		_facing_dir = input_dir.normalized()

	if Input.is_action_just_pressed("dash") and _dash_cd_timer <= 0.0 and _dash_timer <= 0.0:
		_dash_dir = _facing_dir
		_dash_timer = dash_duration
		_dash_cd_timer = dash_cooldown
		is_invulnerable = true

	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity = _dash_dir * dash_speed
		if _dash_timer <= 0.0:
			is_invulnerable = false
	else:
		velocity = input_dir * move_speed

	move_and_slide()
	queue_redraw()


func _draw() -> void:
	# 主角青白菱形核心
	var angle := _facing_dir.angle()
	var pts := PackedVector2Array([
		Vector2(18, 0).rotated(angle),
		Vector2(-10, 12).rotated(angle),
		Vector2(-5, 0).rotated(angle),
		Vector2(-10, -12).rotated(angle),
	])
	var body_col := Color(2.0, 2.8, 3.6, 1.0) if is_effectively_invulnerable() else Color(0.55, 1.85, 3.0, 1.0)
	draw_colored_polygon(pts, body_col)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(2.2, 2.6, 3.5, 1.0), 2.0)

	# 冲刺冷却环
	if _dash_cd_timer > 0.0:
		var ratio := 1.0 - (_dash_cd_timer / dash_cooldown)
		draw_arc(Vector2.ZERO, 24.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color(0.5, 1.5, 2.8, 0.7), 2.2)
	else:
		draw_arc(Vector2.ZERO, 24.0, 0.0, TAU, 24, Color(0.6, 1.9, 3.0, 0.3), 1.5)
