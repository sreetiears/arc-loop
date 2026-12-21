class_name Player
extends CharacterBody2D
## 主角控制：高响应 8 向移动 + Shift 相位冲刺（带无敌帧，冲刺中不断线）+ 受伤无敌帧与生命管理。

@export var move_speed: float = 280.0
@export var dash_speed: float = 740.0
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 0.65
@export var dash_buffer_duration: float = 0.12
@export var max_health: float = 100.0
@export var hit_invuln_duration: float = 0.65

const HIT_FLASH_SHADER_PATH: String = "res://shaders/hit_flash.gdshader"


class BodyVisualNode extends Node2D:
	func _draw() -> void:
		var p := get_parent()
		if p != null and p.has_method("_draw_body"):
			p.call("_draw_body", self)


var current_health: float = 100.0
var _dash_timer: float = 0.0
var _dash_cd_timer: float = 0.0
var _dash_buffer_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _facing_dir: Vector2 = Vector2.RIGHT
var _aim_locked: bool = false
var _hit_invuln_timer: float = 0.0
var _hit_flash_timer: float = 0.0
var _hit_flash_max: float = 0.18
var _knockback_vel: Vector2 = Vector2.ZERO
var _is_dead: bool = false
var is_invulnerable: bool = false
var _body_visual: Node2D = null
var _hit_flash_mat: ShaderMaterial = null
var _visual_scale: Vector2 = Vector2.ONE
var _visual_stretch_rot: float = 0.0
var _move_breath_phase: float = 0.0


func _ready() -> void:
	add_to_group("player")
	_ensure_body_visual()
	_visual_scale = Vector2.ONE
	_visual_stretch_rot = 0.0
	_move_breath_phase = 0.0
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.scale = Vector2.ONE
		_body_visual.rotation = 0.0
	_hit_flash_timer = 0.0
	_hit_flash_max = 0.18
	_update_hit_flash_shader()
	_is_dead = false
	_dash_buffer_timer = 0.0
	current_health = max_health
	if _is_in_dungeon_run() and GameManager != null and GameManager.run_player_hp >= 0.0:
		current_health = clampf(GameManager.run_player_hp, 1.0, max_health)
	_sync_run_hp_if_dungeon()
	EventBus.player_health_changed.emit(current_health, max_health)


func _ensure_body_visual() -> void:
	if _body_visual == null or not is_instance_valid(_body_visual):
		_body_visual = get_node_or_null("BodyVisual") as Node2D
	if _body_visual == null:
		_body_visual = BodyVisualNode.new()
		_body_visual.name = "BodyVisual"
		_body_visual.show_behind_parent = true
		add_child(_body_visual)
	else:
		_body_visual.show_behind_parent = true

	if _body_visual.material is ShaderMaterial:
		_hit_flash_mat = _body_visual.material as ShaderMaterial
	else:
		_hit_flash_mat = ShaderMaterial.new()
		if ResourceLoader.exists(HIT_FLASH_SHADER_PATH):
			_hit_flash_mat.shader = load(HIT_FLASH_SHADER_PATH) as Shader
		_body_visual.material = _hit_flash_mat

	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("flash_amount", 0.0)
		_hit_flash_mat.set_shader_parameter("rim_electric", 0.0)


func _update_hit_flash_shader() -> void:
	if _hit_flash_mat != null:
		var amt := clampf(_hit_flash_timer / maxf(0.01, _hit_flash_max), 0.0, 1.0) if _hit_flash_timer > 0.0 else 0.0
		_hit_flash_mat.set_shader_parameter("flash_amount", amt)
		_hit_flash_mat.set_shader_parameter("rim_electric", 0.0)
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.queue_redraw()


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
	_hit_flash_max = 0.18
	_update_hit_flash_shader()

	var away := global_position - source_pos
	if away.length_squared() > 0.01:
		_knockback_vel = away.normalized() * 240.0

	_sync_run_hp_if_dungeon()
	EventBus.player_health_changed.emit(current_health, max_health)
	EventBus.camera_shake_requested.emit(6.5, 0.16)

	if current_health <= 0.0:
		_is_dead = true
		_visual_scale = Vector2.ONE
		_visual_stretch_rot = 0.0
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.scale = Vector2.ONE
			_body_visual.rotation = 0.0
		EventBus.player_died.emit()
	else:
		_visual_scale = Vector2(0.82, 1.22)
		_visual_stretch_rot = 0.0
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.scale = _visual_scale
			_body_visual.rotation = 0.0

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


func _unhandled_input(event: InputEvent) -> void:
	if _is_dead or _aim_locked:
		return
	if GameManager != null and (GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING):
		return
	if event.is_action_pressed("dash") and not event.is_echo():
		_dash_buffer_timer = dash_buffer_duration


func _physics_process(delta: float) -> void:
	if _dash_cd_timer > 0.0:
		_dash_cd_timer = maxf(0.0, _dash_cd_timer - delta)
	if _dash_buffer_timer > 0.0:
		_dash_buffer_timer = maxf(0.0, _dash_buffer_timer - delta)
	if _hit_invuln_timer > 0.0:
		_hit_invuln_timer = maxf(0.0, _hit_invuln_timer - delta)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
	_update_hit_flash_shader()
	if _knockback_vel.length_squared() > 1.0:
		_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, 960.0 * delta)
	else:
		_knockback_vel = Vector2.ZERO

	if _is_dead:
		_dash_buffer_timer = 0.0
		_visual_scale = Vector2.ONE
		_visual_stretch_rot = 0.0
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.scale = Vector2.ONE
			_body_visual.rotation = 0.0
		velocity = Vector2.ZERO
		move_and_slide()
		queue_redraw()
		return

	_visual_scale = _visual_scale.lerp(Vector2.ONE, 1.0 - exp(-18.0 * delta))
	if _visual_scale.distance_squared_to(Vector2.ONE) < 0.0002:
		_visual_scale = Vector2.ONE
		_visual_stretch_rot = 0.0

	if _aim_locked:
		_dash_buffer_timer = 0.0
		if _dash_timer > 0.0:
			_dash_timer = 0.0
			is_invulnerable = false
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.scale = _visual_scale
			_body_visual.rotation = _visual_stretch_rot
			_body_visual.queue_redraw()
		velocity = _knockback_vel
		move_and_slide()
		queue_redraw()
		return

	var can_dash_now := (
		GameManager == null
		or (GameManager.current_state == GameManager.GameState.PLAYING and not GameManager.is_paused)
	)
	if not can_dash_now:
		_dash_buffer_timer = 0.0

	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_dir.length_squared() > 0.01:
		_facing_dir = input_dir.normalized()

	if Input.is_action_just_pressed("dash") and can_dash_now:
		_dash_buffer_timer = dash_buffer_duration

	if _dash_buffer_timer > 0.0 and can_dash_now and _dash_cd_timer <= 0.0 and _dash_timer <= 0.0:
		_dash_buffer_timer = 0.0
		_dash_dir = _facing_dir
		_dash_timer = dash_duration
		_dash_cd_timer = dash_cooldown
		is_invulnerable = true
		_visual_scale = Vector2(1.30, 0.75)
		_visual_stretch_rot = _dash_dir.angle()
		EventBus.player_dashed.emit(global_position, _dash_dir)

	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity = _dash_dir * dash_speed
		if _dash_timer <= 0.0:
			is_invulnerable = false
	else:
		velocity = input_dir * move_speed + _knockback_vel

	var final_scale := _visual_scale
	if _dash_timer <= 0.0 and input_dir.length_squared() > 0.01:
		_move_breath_phase += delta * 8.0
		var breath := sin(_move_breath_phase) * 0.04
		final_scale = Vector2(_visual_scale.x * (1.0 + breath), _visual_scale.y * (1.0 - breath))
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.scale = final_scale
		_body_visual.rotation = 0.0 if _visual_scale.distance_squared_to(Vector2.ONE) < 0.0002 else _visual_stretch_rot
		_body_visual.queue_redraw()

	move_and_slide()
	queue_redraw()


func _draw_body(canvas: Node2D = self) -> void:
	var comp_rot := -canvas.rotation
	# 1. 椭圆落地投影（alpha=0.36 < 0.45，受击闪白掩码会自动忽略）
	canvas.draw_set_transform(Vector2(0.0, 11.0).rotated(comp_rot), comp_rot, Vector2(1.0, 0.52))
	canvas.draw_circle(Vector2.ZERO, 13.0, Color(0.03, 0.02, 0.04, 0.36))
	canvas.draw_set_transform(Vector2.ZERO)

	# 2. 俯视角地牢小骑士 / 奥术旅者（深墨描边 + 圆润斗篷 + 古铜肩饰 + 面罩双眼 + 方向三角）
	var local_facing := _facing_dir.rotated(comp_rot)
	var angle := local_facing.angle()
	var a := 0.65 if (_hit_invuln_timer > 0.0 and int(_hit_invuln_timer * 18.0) % 2 == 0) else 1.0
	if is_effectively_invulnerable() and _hit_invuln_timer <= 0.0:
		a = 0.92
	var ink_col := Color(0.07, 0.06, 0.09, a)
	var cloak_col := Color(0.70, 0.86, 0.96, a) if (is_effectively_invulnerable() and _hit_invuln_timer <= 0.0) else Color(0.30, 0.56, 0.80, a)
	var hood_hi := Color(0.45, 0.70, 0.90, a)
	var gold_col := Color(0.88, 0.72, 0.36, a)

	# 斗篷主体圆身与深墨描边
	canvas.draw_circle(Vector2.ZERO, 13.0, cloak_col)
	canvas.draw_arc(Vector2(0.0, -2.5).rotated(comp_rot), 8.5, PI * 1.1 + comp_rot, PI * 1.9 + comp_rot, 12, hood_hi, 3.0)
	canvas.draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 24, ink_col, 2.4)

	# 古铜金肩饰边
	var side := Vector2(-local_facing.y, local_facing.x)
	canvas.draw_circle(side * 9.5 - local_facing * 2.0, 3.2, gold_col)
	canvas.draw_circle(-side * 9.5 - local_facing * 2.0, 3.2, gold_col)

	# 朝向面罩与元气骑士风暖白双眼
	var visor_center := local_facing * 4.5
	var visor_pts := PackedVector2Array([
		visor_center + Vector2(3.8, -6.2).rotated(angle),
		visor_center + Vector2(3.8, 6.2).rotated(angle),
		visor_center + Vector2(-2.6, 5.2).rotated(angle),
		visor_center + Vector2(-2.6, -5.2).rotated(angle),
	])
	canvas.draw_colored_polygon(visor_pts, Color(0.11, 0.10, 0.14, a))
	var eye_col := Color(0.96, 0.93, 0.84, a)
	canvas.draw_circle(visor_center + Vector2(0.8, -2.6).rotated(angle), 1.6, eye_col)
	canvas.draw_circle(visor_center + Vector2(0.8, 2.6).rotated(angle), 1.6, eye_col)

	# 前方精致小金三角指向标（确保风场/冲刺朝向一目了然）
	var tip_pts := PackedVector2Array([
		Vector2(18.5, 0.0).rotated(angle),
		Vector2(13.0, 3.8).rotated(angle),
		Vector2(13.0, -3.8).rotated(angle),
	])
	canvas.draw_colored_polygon(tip_pts, gold_col)
	canvas.draw_polyline(PackedVector2Array([tip_pts[0], tip_pts[1], tip_pts[2], tip_pts[0]]), ink_col, 1.5)


func _draw() -> void:
	# 受伤无敌保护环
	if _hit_invuln_timer > 0.0:
		draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 24, Color(0.90, 0.38, 0.38, 0.58), 1.6)

	# 冲刺冷却环
	if _dash_cd_timer > 0.0:
		var ratio := 1.0 - (_dash_cd_timer / dash_cooldown)
		draw_arc(Vector2.ZERO, 24.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color(0.90, 0.76, 0.44, 0.58), 1.8)
