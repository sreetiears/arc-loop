class_name Player
extends CharacterBody2D
## 主角控制：高响应 8 向移动 + Shift 相位冲刺（带无敌帧，冲刺中不断线）+ 受伤无敌帧与生命管理。

@export var move_speed: float = 360.0
@export var dash_speed: float = 920.0
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 0.65
@export var max_health: float = 100.0
@export var hit_invuln_duration: float = 0.65

var current_health: float = 100.0
var _dash_timer: float = 0.0
var _dash_cd_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _facing_dir: Vector2 = Vector2.RIGHT
var _aim_locked: bool = false
var _hit_invuln_timer: float = 0.0
var _hit_flash_timer: float = 0.0
var _knockback_vel: Vector2 = Vector2.ZERO
var _is_dead: bool = false
var is_invulnerable: bool = false


func _ready() -> void:
	add_to_group("player")
	_is_dead = false
	current_health = max_health
	if _is_in_dungeon_run() and GameManager != null and GameManager.run_player_hp >= 0.0:
		current_health = clampf(GameManager.run_player_hp, 1.0, max_health)
	_sync_run_hp_if_dungeon()
	EventBus.player_health_changed.emit(current_health, max_health)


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
	return is_invulnerable or _hit_invuln_timer > 0.0 or GameManager.god_mode


func take_damage(amount: float, source_pos: Vector2 = Vector2.ZERO) -> bool:
	if _is_dead or amount <= 0.0:
		return false
	if is_effectively_invulnerable() or _hit_invuln_timer > 0.0:
		return false

	current_health = maxf(0.0, current_health - amount)
	_hit_invuln_timer = hit_invuln_duration
	_hit_flash_timer = 0.18

	var away := global_position - source_pos
	if away.length_squared() > 0.01:
		_knockback_vel = away.normalized() * 240.0

	_sync_run_hp_if_dungeon()
	EventBus.player_health_changed.emit(current_health, max_health)
	EventBus.camera_shake_requested.emit(6.5, 0.16)

	if current_health <= 0.0:
		_is_dead = true
		EventBus.player_died.emit()

	queue_redraw()
	return true


func heal(amount: float) -> void:
	if _is_dead or amount <= 0.0:
		return
	current_health = minf(max_health, current_health + amount)
	_sync_run_hp_if_dungeon()
	EventBus.player_health_changed.emit(current_health, max_health)
	queue_redraw()


func sync_run_hp() -> void:
	if GameManager != null:
		GameManager.run_player_hp = current_health


func _is_in_dungeon_run() -> bool:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return false
	return tree.current_scene.name == "DungeonRoom" or tree.current_scene.has_method("is_dungeon_room")


func _sync_run_hp_if_dungeon() -> void:
	if _is_in_dungeon_run() and GameManager != null:
		GameManager.run_player_hp = current_health


func _physics_process(delta: float) -> void:
	if _dash_cd_timer > 0.0:
		_dash_cd_timer = maxf(0.0, _dash_cd_timer - delta)
	if _hit_invuln_timer > 0.0:
		_hit_invuln_timer = maxf(0.0, _hit_invuln_timer - delta)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
	if _knockback_vel.length_squared() > 1.0:
		_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, 960.0 * delta)
	else:
		_knockback_vel = Vector2.ZERO

	if _is_dead:
		velocity = Vector2.ZERO
		move_and_slide()
		queue_redraw()
		return

	if _aim_locked:
		if _dash_timer > 0.0:
			_dash_timer = 0.0
			is_invulnerable = false
		velocity = _knockback_vel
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
		velocity = input_dir * move_speed + _knockback_vel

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
	var body_col := Color(0.55, 1.85, 3.0, 1.0)
	if _hit_flash_timer > 0.0:
		body_col = Color(3.2, 0.7, 0.8, 1.0)
	elif is_effectively_invulnerable():
		body_col = Color(2.0, 2.8, 3.6, 0.75 if _hit_invuln_timer > 0.0 and int(_hit_invuln_timer * 18.0) % 2 == 0 else 1.0)
	draw_colored_polygon(pts, body_col)
	var border_col := Color(3.2, 1.1, 1.2, 1.0) if _hit_flash_timer > 0.0 else Color(2.2, 2.6, 3.5, 1.0)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), border_col, 2.0)

	# 受伤无敌保护环
	if _hit_invuln_timer > 0.0:
		draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 24, Color(2.8, 1.4, 1.6, 0.65), 1.8)

	# 冲刺冷却环
	if _dash_cd_timer > 0.0:
		var ratio := 1.0 - (_dash_cd_timer / dash_cooldown)
		draw_arc(Vector2.ZERO, 24.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color(0.5, 1.5, 2.8, 0.7), 2.2)
	else:
		draw_arc(Vector2.ZERO, 24.0, 0.0, TAU, 24, Color(0.6, 1.9, 3.0, 0.3), 1.5)
