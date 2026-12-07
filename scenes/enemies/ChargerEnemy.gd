class_name ChargerEnemy
extends BaseEnemy
## 冲锋者敌人：橙色菱形，Chase -> Windup (0.7s 红色预警线) -> Charge (0.42s, 620 px/s) -> Recover，冻结或超导可打断蓄力/冲锋。

const DEFAULT_DATA_PATH: String = "res://resources/data/enemies/charger.tres"
const WINDUP_DURATION: float = 0.7
const CHARGE_DURATION: float = 0.42
const CHARGE_SPEED: float = 620.0
const RECOVER_DURATION: float = 0.9
const CHARGE_TRIGGER_RANGE: float = 340.0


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
			var dist := to_player.length()
			if charger.charge_cooldown_timer <= 0.0 and dist <= CHARGE_TRIGGER_RANGE and dist >= 32.0:
				charger.charge_dir = to_player / dist
				state_machine.transition_to("Windup")
				return
			if dist > 6.0:
				desired_vel = (to_player / dist) * charger.move_speed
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


func _ensure_components() -> void:
	super._ensure_components()
	if enemy_data == null and ResourceLoader.exists(DEFAULT_DATA_PATH):
		enemy_data = ResourceLoader.load(DEFAULT_DATA_PATH) as EnemyData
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


func _draw_body() -> void:
	if is_winding_up:
		var line_len := 380.0
		var warn_alpha := lerpf(0.45, 0.95, windup_progress)
		draw_line(Vector2.ZERO, charge_dir * line_len, Color(3.0, 0.25, 0.35, warn_alpha * 0.45), 10.0)
		draw_line(Vector2.ZERO, charge_dir * line_len, Color(3.4, 0.4, 0.45, warn_alpha), 2.5)
		draw_circle(charge_dir * line_len, 6.0, Color(3.2, 0.35, 0.45, warn_alpha))

	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	var ang := charge_dir.angle() if (is_winding_up or is_charging) else _facing_angle
	var r := hit_radius
	var pts := PackedVector2Array([
		Vector2(r * 1.25, 0.0).rotated(ang),
		Vector2(0.0, r * 0.85).rotated(ang),
		Vector2(-r * 1.15, 0.0).rotated(ang),
		Vector2(0.0, -r * 0.85).rotated(ang),
	])
	var fill_col := body_color
	if _hit_flash_timer > 0.0:
		fill_col = Color(2.8, 2.8, 2.8, 1.0)
	elif frozen:
		fill_col = Color(0.7, 2.0, 2.9, 0.95)
	elif is_charging:
		fill_col = Color(3.2, 1.35, 0.35, 1.0)

	if is_charging:
		var trail_pts := PackedVector2Array([
			Vector2(-r * 0.5, 0.0).rotated(ang),
			Vector2(-r * 2.2, r * 0.55).rotated(ang),
			Vector2(-r * 2.2, -r * 0.55).rotated(ang),
		])
		draw_colored_polygon(trail_pts, Color(3.0, 1.1, 0.3, 0.45))

	draw_colored_polygon(pts, fill_col)
	var line_col := Color(1.1, 2.5, 3.2, 1.0) if frozen else outline_color
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), line_col, 2.2)
