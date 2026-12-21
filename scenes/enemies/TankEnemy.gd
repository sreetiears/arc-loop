class_name TankEnemy
extends BaseEnemy
## 护盾守卫敌人：黄色粗框方块，自带 70% 护盾减伤；超导/碎冰/超载/融化或 PERFECT 落雷可击碎护盾进入 ShieldBroken。

const DEFAULT_DATA: EnemyData = preload("res://resources/data/enemies/tank.tres")
const FROZEN_FILL_COLOR: Color = Color(0.48, 0.78, 0.92, 0.96)
const FROZEN_LINE_COLOR: Color = Color(0.28, 0.56, 0.72, 1.0)
const RIVET_COLOR: Color = Color(0.22, 0.20, 0.25, 1.0)
const SHIELD_INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const SHIELD_GOLD_COLOR: Color = Color(0.90, 0.74, 0.36, 0.95)
const CRACKED_BORDER_COLOR: Color = Color(0.45, 0.42, 0.48, 0.75)
const CRACK_LINE_COLOR: Color = Color(0.14, 0.12, 0.18, 0.92)


class AdvanceState extends State:
	func enter(_msg: Dictionary = {}) -> void:
		var tank := actor as TankEnemy
		if tank != null:
			tank._was_shield_cracked = false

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
			var dist_sq := to_player.length_squared()
			if dist_sq > 64.0:
				desired_vel = (to_player / sqrt(dist_sq)) * tank.move_speed
		tank.apply_movement_and_knockback(desired_vel)


class ShieldBrokenState extends State:
	func enter(_msg: Dictionary = {}) -> void:
		var tank := actor as TankEnemy
		if tank != null:
			tank._notify_shield_broken("shield_cracked")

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
			var dist_sq := to_player.length_squared()
			if dist_sq > 64.0:
				desired_vel = (to_player / sqrt(dist_sq)) * (tank.move_speed * 0.85)
		tank.apply_movement_and_knockback(desired_vel)


var _was_shield_cracked: bool = false


func _ensure_components() -> void:
	super._ensure_components()
	if enemy_data == null:
		enemy_data = DEFAULT_DATA
	if state_machine != null and state_machine.get_node_or_null("Advance") == null:
		var adv := AdvanceState.new()
		adv.name = "Advance"
		state_machine.add_child(adv)
		var brk := ShieldBrokenState.new()
		brk.name = "ShieldBroken"
		state_machine.add_child(brk)
		state_machine.initial_state = NodePath("Advance")


func _on_setup_complete() -> void:
	_was_shield_cracked = false


func _on_acquired() -> void:
	_on_setup_complete()


func crack_shield(duration: float = 4.0) -> void:
	var was_cracked := health_comp != null and health_comp.is_shield_cracked()
	super.crack_shield(duration)
	if not was_cracked and health_comp != null and health_comp.is_shield_cracked():
		_notify_shield_broken("perfect_lightning")


func _notify_shield_broken(tag: String) -> void:
	if _was_shield_cracked or _is_dying:
		return
	_was_shield_cracked = true
	EventBus.shield_broken.emit(global_position, self, tag)
	EventBus.impact_hitstop_requested.emit(
		global_position,
		1,
		Color(0.96, 0.80, 0.36, 1.0),
		92.0,
		Vector2.ZERO
	)
	EventBus.hitstop_requested.emit(0.10, 0.05)
	EventBus.camera_shake_requested.emit(8.5, 0.22)


func _draw_body(canvas: Node2D = self) -> void:
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	var cracked := health_comp != null and health_comp.is_shield_cracked()
	var r := hit_radius
	_draw_ground_shadow(canvas, r * 1.05, r * 0.76)
	var rect := Rect2(Vector2(-r, -r), Vector2(r * 2.0, r * 2.0))

	var fill_col := body_color
	if frozen:
		fill_col = FROZEN_FILL_COLOR
	elif cracked:
		fill_col = Color(body_color.r * 0.62, body_color.g * 0.60, body_color.b * 0.58, 0.95)

	canvas.draw_rect(rect, fill_col, true)
	# 内层石甲斜角块与四角铆钉
	var inner_rect := Rect2(Vector2(-r * 0.62, -r * 0.62), Vector2(r * 1.24, r * 1.24))
	canvas.draw_rect(inner_rect, Color(fill_col.r * 0.82, fill_col.g * 0.80, fill_col.b * 0.76, 1.0), true)
	var line_col := FROZEN_LINE_COLOR if frozen else outline_color
	canvas.draw_rect(rect, line_col, false, 2.5)
	var rr := r * 0.76
	canvas.draw_circle(Vector2(-rr, -rr), 2.2, RIVET_COLOR)
	canvas.draw_circle(Vector2(rr, -rr), 2.2, RIVET_COLOR)
	canvas.draw_circle(Vector2(-rr, rr), 2.2, RIVET_COLOR)
	canvas.draw_circle(Vector2(rr, rr), 2.2, RIVET_COLOR)


func _draw_combat_overlays() -> void:
	var cracked := health_comp != null and health_comp.is_shield_cracked()
	var r := hit_radius
	if not cracked:
		var shield_rect := Rect2(Vector2(-r - 3.0, -r - 3.0), Vector2((r + 3.0) * 2.0, (r + 3.0) * 2.0))
		draw_rect(shield_rect, SHIELD_INK_COLOR, false, 4.8)
		draw_rect(shield_rect, SHIELD_GOLD_COLOR, false, 2.8)
	else:
		var rect := Rect2(Vector2(-r, -r), Vector2(r * 2.0, r * 2.0))
		draw_rect(rect, CRACKED_BORDER_COLOR, false, 2.0)
		draw_line(Vector2(-r, -r), Vector2(r * 0.6, r * 0.6), CRACK_LINE_COLOR, 2.5)
		draw_line(Vector2(r, -r * 0.6), Vector2(-r * 0.5, r), CRACK_LINE_COLOR, 2.5)
