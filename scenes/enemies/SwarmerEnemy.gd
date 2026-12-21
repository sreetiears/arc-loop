class_name SwarmerEnemy
extends BaseEnemy
## 追逐者敌人：红小三角，含 Chase / Stunned 状态，轻微侧翼包抄并造成接触伤害。

const DEFAULT_DATA: EnemyData = preload("res://resources/data/enemies/swarmer.tres")
const HORN_COLOR: Color = Color(0.32, 0.26, 0.30, 1.0)
const HIGHLIGHT_COLOR: Color = Color(0.96, 0.78, 0.72, 0.42)
const FROZEN_FILL_COLOR: Color = Color(0.48, 0.78, 0.92, 0.96)
const FROZEN_LINE_COLOR: Color = Color(0.28, 0.56, 0.72, 1.0)
const EYE_NORMAL_COLOR: Color = Color(0.96, 0.92, 0.56, 1.0)
const EYE_FROZEN_COLOR: Color = Color(0.86, 0.96, 1.0, 1.0)


class ChaseState extends State:
	func physics_update(_delta: float) -> void:
		var swarmer := actor as SwarmerEnemy
		if swarmer == null:
			return
		if swarmer.elemental_comp != null and swarmer.elemental_comp.is_frozen():
			state_machine.transition_to("Stunned")
			return
		var player := swarmer.get_target_player()
		var desired_vel := Vector2.ZERO
		if player != null and is_instance_valid(player):
			var to_player := player.global_position - swarmer.global_position
			var dist_sq := to_player.length_squared()
			if dist_sq > 36.0:
				var dir := to_player / sqrt(dist_sq)
				if dist_sq > 7225.0:
					dir = dir.rotated(swarmer.flank_angle)
				desired_vel = dir * swarmer.move_speed
		swarmer.apply_movement_and_knockback(desired_vel)


class StunnedState extends State:
	var _stun_timer: float = 0.0

	func enter(msg: Dictionary = {}) -> void:
		_stun_timer = float(msg.get("duration", 0.0))

	func physics_update(delta: float) -> void:
		var swarmer := actor as SwarmerEnemy
		if swarmer == null:
			return
		swarmer.apply_movement_and_knockback(Vector2.ZERO)
		if _stun_timer > 0.0:
			_stun_timer = maxf(0.0, _stun_timer - delta)
		var is_frozen := swarmer.elemental_comp != null and swarmer.elemental_comp.is_frozen()
		if not is_frozen and _stun_timer <= 0.0:
			state_machine.transition_to("Chase")


var flank_angle: float = 0.0
var _horn_l_scratch: PackedVector2Array = PackedVector2Array()
var _horn_l_loop_scratch: PackedVector2Array = PackedVector2Array()
var _horn_r_scratch: PackedVector2Array = PackedVector2Array()
var _horn_r_loop_scratch: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	super._init()
	_horn_l_scratch.resize(3)
	_horn_l_loop_scratch.resize(4)
	_horn_r_scratch.resize(3)
	_horn_r_loop_scratch.resize(4)


func _ensure_components() -> void:
	super._ensure_components()
	if enemy_data == null:
		enemy_data = DEFAULT_DATA
	flank_angle = sin(float(get_instance_id() % 9) * 1.1) * 0.35
	if state_machine != null and state_machine.get_node_or_null("Chase") == null:
		var chase := ChaseState.new()
		chase.name = "Chase"
		state_machine.add_child(chase)
		var stunned := StunnedState.new()
		stunned.name = "Stunned"
		state_machine.add_child(stunned)
		state_machine.initial_state = NodePath("Chase")


func _draw_body(canvas: Node2D = self) -> void:
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	var r := hit_radius
	_draw_ground_shadow(canvas, r * 0.95, r * 0.72)

	var fill_col := FROZEN_FILL_COLOR if frozen else body_color
	var line_col := FROZEN_LINE_COLOR if frozen else outline_color

	var c := cos(_facing_angle)
	var s := sin(_facing_angle)
	var hl0 := Vector2((r * 0.25) * c - (-r * 0.65) * s, (r * 0.25) * s + (-r * 0.65) * c)
	var hl1 := Vector2((r * 0.72) * c - (-r * 1.15) * s, (r * 0.72) * s + (-r * 1.15) * c)
	var hl2 := Vector2((-r * 0.25) * c - (-r * 0.80) * s, (-r * 0.25) * s + (-r * 0.80) * c)
	_horn_l_scratch[0] = hl0
	_horn_l_scratch[1] = hl1
	_horn_l_scratch[2] = hl2
	_horn_l_loop_scratch[0] = hl0
	_horn_l_loop_scratch[1] = hl1
	_horn_l_loop_scratch[2] = hl2
	_horn_l_loop_scratch[3] = hl0

	var hr0 := Vector2((r * 0.25) * c - (r * 0.65) * s, (r * 0.25) * s + (r * 0.65) * c)
	var hr1 := Vector2((r * 0.72) * c - (r * 1.15) * s, (r * 0.72) * s + (r * 1.15) * c)
	var hr2 := Vector2((-r * 0.25) * c - (r * 0.80) * s, (-r * 0.25) * s + (r * 0.80) * c)
	_horn_r_scratch[0] = hr0
	_horn_r_scratch[1] = hr1
	_horn_r_scratch[2] = hr2
	_horn_r_loop_scratch[0] = hr0
	_horn_r_loop_scratch[1] = hr1
	_horn_r_loop_scratch[2] = hr2
	_horn_r_loop_scratch[3] = hr0

	canvas.draw_colored_polygon(_horn_l_scratch, HORN_COLOR)
	canvas.draw_polyline(_horn_l_loop_scratch, line_col, 2.0)
	canvas.draw_colored_polygon(_horn_r_scratch, HORN_COLOR)
	canvas.draw_polyline(_horn_r_loop_scratch, line_col, 2.0)

	# 圆润身体 + 顶部微高光 + 2.4px 深墨描边
	canvas.draw_circle(Vector2.ZERO, r * 0.95, fill_col)
	canvas.draw_arc(Vector2(0.0, -r * 0.22), r * 0.58, PI * 1.15, PI * 1.85, 10, HIGHLIGHT_COLOR, 2.2)
	canvas.draw_arc(Vector2.ZERO, r * 0.95, 0.0, TAU, 20, line_col, 2.4)

	# 凶萌暖黄小眼睛
	var eye_col := EYE_FROZEN_COLOR if frozen else EYE_NORMAL_COLOR
	var eye_l := Vector2((r * 0.42) * c - (-r * 0.30) * s, (r * 0.42) * s + (-r * 0.30) * c)
	var eye_r := Vector2((r * 0.42) * c - (r * 0.30) * s, (r * 0.42) * s + (r * 0.30) * c)
	canvas.draw_circle(eye_l, 2.5, line_col)
	canvas.draw_circle(eye_r, 2.5, line_col)
	canvas.draw_circle(eye_l, 1.6, eye_col)
	canvas.draw_circle(eye_r, 1.6, eye_col)
