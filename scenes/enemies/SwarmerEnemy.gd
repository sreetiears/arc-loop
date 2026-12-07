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


func _draw_body() -> void:
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	var pts := PackedVector2Array([
		Vector2(hit_radius + 4.0, 0.0).rotated(_facing_angle),
		Vector2(-hit_radius, hit_radius * 0.85).rotated(_facing_angle),
		Vector2(-hit_radius, -hit_radius * 0.85).rotated(_facing_angle),
	])
	var fill_col := body_color
	if _hit_flash_timer > 0.0:
		fill_col = Color(2.8, 2.8, 2.8, 1.0)
	elif frozen:
		fill_col = Color(0.7, 2.0, 2.9, 0.95)
	draw_colored_polygon(pts, fill_col)
	var line_col := Color(1.1, 2.5, 3.2, 1.0) if frozen else outline_color
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), line_col, 2.0)
