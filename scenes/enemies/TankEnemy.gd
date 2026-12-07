class_name TankEnemy
extends BaseEnemy
## 护盾守卫敌人：黄色粗框方块，自带 70% 护盾减伤；超导/碎冰/超载/融化或 PERFECT 落雷可击碎护盾进入 ShieldBroken。

const DEFAULT_DATA_PATH: String = "res://resources/data/enemies/tank.tres"


class AdvanceState extends State:
	func physics_update(_delta: float) -> void:
		var tank := actor as TankEnemy
		if tank == null:
			return
		if tank.health_comp != null and tank.health_comp.is_shield_cracked():
			state_machine.transition_to("ShieldBroken")
			return
		var player := tank.get_target_player()
		var desired_vel := Vector2.ZERO
		if player != null and is_instance_valid(player):
			var to_player := player.global_position - tank.global_position
			var dist := to_player.length()
			if dist > 8.0:
				desired_vel = (to_player / dist) * tank.move_speed
		tank.apply_movement_and_knockback(desired_vel)


class ShieldBrokenState extends State:
	func physics_update(_delta: float) -> void:
		var tank := actor as TankEnemy
		if tank == null:
			return
		if tank.health_comp != null and not tank.health_comp.is_shield_cracked():
			state_machine.transition_to("Advance")
			return
		var player := tank.get_target_player()
		var desired_vel := Vector2.ZERO
		if player != null and is_instance_valid(player):
			var to_player := player.global_position - tank.global_position
			var dist := to_player.length()
			if dist > 8.0:
				desired_vel = (to_player / dist) * (tank.move_speed * 0.85)
		tank.apply_movement_and_knockback(desired_vel)


func _ensure_components() -> void:
	super._ensure_components()
	if enemy_data == null and ResourceLoader.exists(DEFAULT_DATA_PATH):
		enemy_data = ResourceLoader.load(DEFAULT_DATA_PATH) as EnemyData
	if state_machine != null and state_machine.get_node_or_null("Advance") == null:
		var adv := AdvanceState.new()
		adv.name = "Advance"
		state_machine.add_child(adv)
		var brk := ShieldBrokenState.new()
		brk.name = "ShieldBroken"
		state_machine.add_child(brk)
		state_machine.initial_state = NodePath("Advance")


func _draw_body() -> void:
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	var cracked := health_comp != null and health_comp.is_shield_cracked()
	var r := hit_radius
	var rect := Rect2(Vector2(-r, -r), Vector2(r * 2.0, r * 2.0))

	var fill_col := body_color
	if _hit_flash_timer > 0.0:
		fill_col = Color(2.8, 2.8, 2.8, 1.0)
	elif frozen:
		fill_col = Color(0.7, 2.0, 2.9, 0.95)
	elif cracked:
		fill_col = Color(body_color.r * 0.6, body_color.g * 0.6, body_color.b * 0.6, 0.9)

	draw_rect(rect, fill_col, true)
	if not cracked:
		draw_rect(rect, outline_color, false, 5.0)
		draw_rect(Rect2(Vector2(-r - 5.0, -r - 5.0), Vector2((r + 5.0) * 2.0, (r + 5.0) * 2.0)), Color(2.9, 2.4, 0.7, 0.55), false, 2.0)
	else:
		draw_rect(rect, Color(1.2, 1.4, 1.8, 0.7), false, 2.0)
		draw_line(Vector2(-r, -r), Vector2(r * 0.6, r * 0.6), Color(0.2, 0.25, 0.35, 0.9), 2.5)
		draw_line(Vector2(r, -r * 0.6), Vector2(-r * 0.5, r), Color(0.2, 0.25, 0.35, 0.9), 2.5)
