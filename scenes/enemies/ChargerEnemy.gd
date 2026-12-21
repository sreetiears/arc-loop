class_name ChargerEnemy
extends BaseEnemy
## 冲锋者敌人：橙色菱形，Chase -> Windup (0.7s 红色预警线) -> Charge (0.42s, 620 px/s) -> Recover，冻结或超导可打断蓄力/冲锋。

const DEFAULT_DATA: EnemyData = preload("res://resources/data/enemies/charger.tres")
const WINDUP_DURATION: float = 0.7
const CHARGE_DURATION: float = 0.42
const CHARGE_SPEED: float = 480.0
const RECOVER_DURATION: float = 0.9
const CHARGE_TRIGGER_RANGE: float = 340.0
const CHARGE_TRIGGER_RANGE_SQ: float = CHARGE_TRIGGER_RANGE * CHARGE_TRIGGER_RANGE
const FROZEN_FILL_COLOR: Color = Color(0.48, 0.78, 0.92, 0.96)
const CHARGING_FILL_COLOR: Color = Color(0.92, 0.56, 0.22, 1.0)
const FROZEN_LINE_COLOR: Color = Color(0.28, 0.56, 0.72, 1.0)
const HORN_COLOR: Color = Color(0.92, 0.88, 0.76, 1.0)
const EYE_ACTIVE_COLOR: Color = Color(0.98, 0.84, 0.36, 1.0)
const EYE_IDLE_COLOR: Color = Color(0.90, 0.68, 0.32, 0.95)
const CHARGE_TRAIL_COLOR: Color = Color(1.0, 0.55, 0.22, 0.30)


class ChaseState extends State:
	func physics_update(_delta: float) -> void:
		var charger := actor as ChargerEnemy
		if charger == null:
			return
		if charger.elemental_comp != null and charger.elemental_comp.is_frozen():
			state_machine.transition_to("Stunned")
			return
		var player := charger.get_target_player()
		var desired_vel := Vector2.ZERO
		if player != null and is_instance_valid(player):
			var to_player := player.global_position - charger.global_position
			var dist_sq := to_player.length_squared()
			if charger.charge_cooldown_timer <= 0.0 and dist_sq <= CHARGE_TRIGGER_RANGE_SQ and dist_sq >= 1024.0:
				charger.charge_dir = to_player / sqrt(dist_sq)
				state_machine.transition_to("Windup")
				return
			if dist_sq > 36.0:
				desired_vel = (to_player / sqrt(dist_sq)) * charger.move_speed
		charger.apply_movement_and_knockback(desired_vel)


class WindupState extends State:
	var _timer: float = 0.0

	func enter(_msg: Dictionary = {}) -> void:
		_timer = WINDUP_DURATION
		var charger := actor as ChargerEnemy
		if charger != null:
			charger._sc_interrupted = false
			charger._prev_sc_timer = charger.health_comp._superconduct_timer if charger.health_comp != null else 0.0
			var player := charger.get_target_player()
			if player != null and is_instance_valid(player):
				var diff := player.global_position - charger.global_position
				if diff.length_squared() > 1.0:
					charger.charge_dir = diff.normalized()
			charger._facing_angle = charger.charge_dir.angle()
			charger.is_winding_up = true
			charger.windup_progress = 0.0

	func exit() -> void:
		var charger := actor as ChargerEnemy
		if charger != null:
			charger.is_winding_up = false

	func physics_update(delta: float) -> void:
		var charger := actor as ChargerEnemy
		if charger == null:
			return
		charger.apply_movement_and_knockback(Vector2.ZERO)
		if charger.elemental_comp != null and charger.elemental_comp.is_frozen():
			charger.consume_superconduct_interrupt()
			state_machine.transition_to("Stunned")
			return
		if charger.consume_superconduct_interrupt():
			state_machine.transition_to("Recover", {"duration": 1.1})
			return

		_timer -= delta
		charger.windup_progress = clampf(1.0 - (_timer / WINDUP_DURATION), 0.0, 1.0)
		if _timer <= 0.0:
			state_machine.transition_to("Charge")


class ChargeState extends State:
	var _timer: float = 0.0

	func enter(_msg: Dictionary = {}) -> void:
		_timer = CHARGE_DURATION
		var charger := actor as ChargerEnemy
		if charger != null:
			charger.is_charging = true
			charger._facing_angle = charger.charge_dir.angle()

	func exit() -> void:
		var charger := actor as ChargerEnemy
		if charger != null:
			charger.is_charging = false

	func physics_update(delta: float) -> void:
		var charger := actor as ChargerEnemy
		if charger == null:
			return
		if charger.elemental_comp != null and charger.elemental_comp.is_frozen():
			charger.consume_superconduct_interrupt()
			state_machine.transition_to("Stunned")
			return
		if charger.consume_superconduct_interrupt():
			state_machine.transition_to("Recover", {"duration": 1.1})
			return

		charger.apply_movement_and_knockback(charger.charge_dir * CHARGE_SPEED, false)
		_timer -= delta
		if _timer <= 0.0:
			state_machine.transition_to("Recover", {"duration": RECOVER_DURATION})


class RecoverState extends State:
	var _timer: float = 0.0

	func enter(msg: Dictionary = {}) -> void:
		_timer = float(msg.get("duration", RECOVER_DURATION))
		var charger := actor as ChargerEnemy
		if charger != null:
			charger.charge_cooldown_timer = 1.4

	func physics_update(delta: float) -> void:
		var charger := actor as ChargerEnemy
		if charger == null:
			return
		charger.apply_movement_and_knockback(Vector2.ZERO)
		if charger.elemental_comp != null and charger.elemental_comp.is_frozen():
			state_machine.transition_to("Stunned")
			return
		_timer -= delta
		if _timer <= 0.0:
			state_machine.transition_to("Chase")


class StunnedState extends State:
	func physics_update(_delta: float) -> void:
		var charger := actor as ChargerEnemy
		if charger == null:
			return
		charger.apply_movement_and_knockback(Vector2.ZERO)
		if charger.elemental_comp == null or not charger.elemental_comp.is_frozen():
			state_machine.transition_to("Recover", {"duration": 0.45})


var charge_dir: Vector2 = Vector2.RIGHT
var charge_cooldown_timer: float = 0.0
var is_winding_up: bool = false
var is_charging: bool = false
var windup_progress: float = 0.0

var _prev_sc_timer: float = 0.0
var _sc_interrupted: bool = false
var _tusk_l_scratch: PackedVector2Array = PackedVector2Array()
var _tusk_l_loop_scratch: PackedVector2Array = PackedVector2Array()
var _tusk_r_scratch: PackedVector2Array = PackedVector2Array()
var _tusk_r_loop_scratch: PackedVector2Array = PackedVector2Array()
var _body_pts_scratch: PackedVector2Array = PackedVector2Array()
var _body_loop_scratch: PackedVector2Array = PackedVector2Array()
var _trail_pts_scratch: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	super._init()
	_tusk_l_scratch.resize(3)
	_tusk_l_loop_scratch.resize(4)
	_tusk_r_scratch.resize(3)
	_tusk_r_loop_scratch.resize(4)
	_body_pts_scratch.resize(4)
	_body_loop_scratch.resize(5)
	_trail_pts_scratch.resize(3)


func _ensure_components() -> void:
	super._ensure_components()
	if enemy_data == null:
		enemy_data = DEFAULT_DATA
	if state_machine != null and state_machine.get_node_or_null("Chase") == null:
		var chase := ChaseState.new()
		chase.name = "Chase"
		state_machine.add_child(chase)
		var windup := WindupState.new()
		windup.name = "Windup"
		state_machine.add_child(windup)
		var charge := ChargeState.new()
		charge.name = "Charge"
		state_machine.add_child(charge)
		var recover := RecoverState.new()
		recover.name = "Recover"
		state_machine.add_child(recover)
		var stunned := StunnedState.new()
		stunned.name = "Stunned"
		state_machine.add_child(stunned)
		state_machine.initial_state = NodePath("Chase")


func _on_setup_complete() -> void:
	charge_cooldown_timer = 0.0
	is_winding_up = false
	is_charging = false
	windup_progress = 0.0
	_prev_sc_timer = 0.0
	_sc_interrupted = false


func _on_acquired() -> void:
	_on_setup_complete()


func _physics_process(delta: float) -> void:
	if charge_cooldown_timer > 0.0:
		charge_cooldown_timer = maxf(0.0, charge_cooldown_timer - delta)
	if health_comp != null:
		var cur_sc := health_comp._superconduct_timer
		var cur_state := state_machine.get_current_state_name() if state_machine != null else ""
		if cur_sc > _prev_sc_timer + 0.05 and (cur_state == "Windup" or cur_state == "Charge"):
			_sc_interrupted = true
		_prev_sc_timer = maxf(0.0, cur_sc - delta)
	super._physics_process(delta)


func consume_superconduct_interrupt() -> bool:
	if _sc_interrupted:
		_sc_interrupted = false
		return true
	return false


func _needs_continuous_overlay_redraw() -> bool:
	return is_winding_up or is_charging or super._needs_continuous_overlay_redraw()


func _get_overlay_visual_sig() -> int:
	return (1 if is_winding_up else 0) | ((1 if is_charging else 0) << 1)


func _get_body_visual_sig() -> int:
	return (1 if is_winding_up else 0) | ((1 if is_charging else 0) << 1)


func _draw_body(canvas: Node2D = self) -> void:
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	var ang := charge_dir.angle() if (is_winding_up or is_charging) else _facing_angle
	var r := hit_radius
	_draw_ground_shadow(canvas, r * 1.0, r * 0.72)

	var fill_col := body_color
	if frozen:
		fill_col = FROZEN_FILL_COLOR
	elif is_charging:
		fill_col = CHARGING_FILL_COLOR
	var line_col := FROZEN_LINE_COLOR if frozen else outline_color

	var c := cos(ang)
	var s := sin(ang)
	var tl0 := Vector2((r * 0.55) * c - (-r * 0.48) * s, (r * 0.55) * s + (-r * 0.48) * c)
	var tl1 := Vector2((r * 1.48) * c - (-r * 0.28) * s, (r * 1.48) * s + (-r * 0.28) * c)
	var tl2 := Vector2((r * 0.85) * c - (-r * 0.14) * s, (r * 0.85) * s + (-r * 0.14) * c)
	_tusk_l_scratch[0] = tl0
	_tusk_l_scratch[1] = tl1
	_tusk_l_scratch[2] = tl2
	_tusk_l_loop_scratch[0] = tl0
	_tusk_l_loop_scratch[1] = tl1
	_tusk_l_loop_scratch[2] = tl2
	_tusk_l_loop_scratch[3] = tl0

	var tr0 := Vector2((r * 0.55) * c - (r * 0.48) * s, (r * 0.55) * s + (r * 0.48) * c)
	var tr1 := Vector2((r * 1.48) * c - (r * 0.28) * s, (r * 1.48) * s + (r * 0.28) * c)
	var tr2 := Vector2((r * 0.85) * c - (r * 0.14) * s, (r * 0.85) * s + (r * 0.14) * c)
	_tusk_r_scratch[0] = tr0
	_tusk_r_scratch[1] = tr1
	_tusk_r_scratch[2] = tr2
	_tusk_r_loop_scratch[0] = tr0
	_tusk_r_loop_scratch[1] = tr1
	_tusk_r_loop_scratch[2] = tr2
	_tusk_r_loop_scratch[3] = tr0

	canvas.draw_colored_polygon(_tusk_l_scratch, HORN_COLOR)
	canvas.draw_polyline(_tusk_l_loop_scratch, line_col, 1.8)
	canvas.draw_colored_polygon(_tusk_r_scratch, HORN_COLOR)
	canvas.draw_polyline(_tusk_r_loop_scratch, line_col, 1.8)

	# 重甲冲锋兽菱形躯体 + 2.4px 深墨描边
	var bp0 := Vector2((r * 1.15) * c, (r * 1.15) * s)
	var bp1 := Vector2(-(r * 0.90) * s, (r * 0.90) * c)
	var bp2 := Vector2((-r * 1.05) * c, (-r * 1.05) * s)
	var bp3 := Vector2(-(-r * 0.90) * s, (-r * 0.90) * c)
	_body_pts_scratch[0] = bp0
	_body_pts_scratch[1] = bp1
	_body_pts_scratch[2] = bp2
	_body_pts_scratch[3] = bp3
	_body_loop_scratch[0] = bp0
	_body_loop_scratch[1] = bp1
	_body_loop_scratch[2] = bp2
	_body_loop_scratch[3] = bp3
	_body_loop_scratch[4] = bp0
	canvas.draw_colored_polygon(_body_pts_scratch, fill_col)
	canvas.draw_polyline(_body_loop_scratch, line_col, 2.4)

	# 琥珀双眼（蓄力/冲锋时更亮）
	var eye_col := EYE_ACTIVE_COLOR if (is_winding_up or is_charging) else EYE_IDLE_COLOR
	var eye_l := Vector2((r * 0.46) * c - (-r * 0.28) * s, (r * 0.46) * s + (-r * 0.28) * c)
	var eye_r := Vector2((r * 0.46) * c - (r * 0.28) * s, (r * 0.46) * s + (r * 0.28) * c)
	canvas.draw_circle(eye_l, 2.4, line_col)
	canvas.draw_circle(eye_r, 2.4, line_col)
	canvas.draw_circle(eye_l, 1.5, eye_col)
	canvas.draw_circle(eye_r, 1.5, eye_col)


func _draw_combat_overlays() -> void:
	if is_winding_up:
		var line_len := 380.0
		var warn_alpha := lerpf(0.45, 0.92, windup_progress)
		draw_line(Vector2.ZERO, charge_dir * line_len, Color(1.0, 0.30, 0.34, warn_alpha), 2.2)
		draw_circle(charge_dir * line_len, 4.5, Color(1.0, 0.32, 0.36, warn_alpha))

	if is_charging:
		var ang := charge_dir.angle()
		var c := cos(ang)
		var s := sin(ang)
		var r := hit_radius
		_trail_pts_scratch[0] = Vector2((-r * 0.5) * c, (-r * 0.5) * s)
		_trail_pts_scratch[1] = Vector2((-r * 2.2) * c - (r * 0.55) * s, (-r * 2.2) * s + (r * 0.55) * c)
		_trail_pts_scratch[2] = Vector2((-r * 2.2) * c - (-r * 0.55) * s, (-r * 2.2) * s + (-r * 0.55) * c)
		draw_colored_polygon(_trail_pts_scratch, CHARGE_TRAIL_COLOR)
