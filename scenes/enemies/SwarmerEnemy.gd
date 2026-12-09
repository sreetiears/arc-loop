class_name SwarmerEnemy
extends BaseEnemy
## 追逐者敌人：红小三角，含 Chase / Stunned 状态，轻微侧翼包抄并造成接触伤害。

const DEFAULT_DATA_PATH: String = "res://resources/data/enemies/swarmer.tres"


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
			var dist := to_player.length()
			if dist > 6.0:
				var dir := to_player / dist
				if dist > 85.0:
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


func _ensure_components() -> void:
	super._ensure_components()
	if enemy_data == null and ResourceLoader.exists(DEFAULT_DATA_PATH):
		enemy_data = ResourceLoader.load(DEFAULT_DATA_PATH) as EnemyData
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

	var fill_col := Color(0.48, 0.78, 0.92, 0.96) if frozen else body_color
	var line_col := Color(0.28, 0.56, 0.72, 1.0) if frozen else outline_color

	# 小恶魔尖角耳（朝向 _facing_angle）
	var horn_l := PackedVector2Array([
		Vector2(r * 0.25, -r * 0.65).rotated(_facing_angle),
		Vector2(r * 0.72, -r * 1.15).rotated(_facing_angle),
		Vector2(-r * 0.25, -r * 0.80).rotated(_facing_angle),
	])
	var horn_r := PackedVector2Array([
		Vector2(r * 0.25, r * 0.65).rotated(_facing_angle),
		Vector2(r * 0.72, r * 1.15).rotated(_facing_angle),
		Vector2(-r * 0.25, r * 0.80).rotated(_facing_angle),
	])
	var horn_col := Color(0.32, 0.26, 0.30, 1.0)
	canvas.draw_colored_polygon(horn_l, horn_col)
	canvas.draw_polyline(PackedVector2Array([horn_l[0], horn_l[1], horn_l[2], horn_l[0]]), line_col, 2.0)
	canvas.draw_colored_polygon(horn_r, horn_col)
	canvas.draw_polyline(PackedVector2Array([horn_r[0], horn_r[1], horn_r[2], horn_r[0]]), line_col, 2.0)

	# 圆润身体 + 顶部微高光 + 2.4px 深墨描边
	canvas.draw_circle(Vector2.ZERO, r * 0.95, fill_col)
	canvas.draw_arc(Vector2(0.0, -r * 0.22), r * 0.58, PI * 1.15, PI * 1.85, 10, Color(0.96, 0.78, 0.72, 0.42), 2.2)
	canvas.draw_arc(Vector2.ZERO, r * 0.95, 0.0, TAU, 20, line_col, 2.4)

	# 凶萌暖黄小眼睛
	var eye_col := Color(0.96, 0.92, 0.56, 1.0) if not frozen else Color(0.86, 0.96, 1.0, 1.0)
	var eye_l := Vector2(r * 0.42, -r * 0.30).rotated(_facing_angle)
	var eye_r := Vector2(r * 0.42, r * 0.30).rotated(_facing_angle)
	canvas.draw_circle(eye_l, 2.5, line_col)
	canvas.draw_circle(eye_r, 2.5, line_col)
	canvas.draw_circle(eye_l, 1.6, eye_col)
	canvas.draw_circle(eye_r, 1.6, eye_col)
