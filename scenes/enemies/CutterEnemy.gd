class_name CutterEnemy
extends BaseEnemy
## 剪线者敌人：紫红色锯齿六边形，侦测玩家未闭合雷绳并加速拦截中段节点，触碰 <=28px 时切断雷绳触发 1.0s 过热锁死并进入 Recover。

const DEFAULT_DATA_PATH: String = "res://resources/data/enemies/cutter.tres"
const CUT_RADIUS: float = 28.0
const RECOVER_DURATION: float = 1.2


class ChaseState extends State:
	func physics_update(_delta: float) -> void:
		var cutter := actor as CutterEnemy
		if cutter == null:
			return
		var rope := cutter.get_player_rope()
		if cutter.can_intercept_rope(rope):
			state_machine.transition_to("InterceptRope")
			return
		var player := cutter.get_target_player()
		var desired_vel := Vector2.ZERO
		if player != null and is_instance_valid(player):
			var to_player := player.global_position - cutter.global_position
			var dist := to_player.length()
			if dist > 6.0:
				desired_vel = (to_player / dist) * cutter.move_speed
		cutter.apply_movement_and_knockback(desired_vel)


class InterceptRopeState extends State:
	func enter(_msg: Dictionary = {}) -> void:
		var cutter := actor as CutterEnemy
		if cutter != null:
			cutter.is_intercepting = true

	func exit() -> void:
		var cutter := actor as CutterEnemy
		if cutter != null:
			cutter.is_intercepting = false
			cutter.target_rope_pos = Vector2.ZERO

	func physics_update(_delta: float) -> void:
		var cutter := actor as CutterEnemy
		if cutter == null:
			return
		var rope := cutter.get_player_rope()
		if not cutter.can_intercept_rope(rope):
			state_machine.transition_to("Chase")
			return

		var nodes := rope.arc_nodes
		var start_idx := 1 if nodes.size() >= 3 else 0
		var end_idx := nodes.size() - 1 if nodes.size() >= 3 else nodes.size()

		# 判定是否触及任意内部电珠节点
		for i in range(start_idx, end_idx):
			if cutter.global_position.distance_to(nodes[i]) <= CUT_RADIUS:
				rope.cut_rope(1.0)
				state_machine.transition_to("Recover", {"duration": RECOVER_DURATION})
				return

		# 优先锁定中段节点
		var mid_idx := clampi(nodes.size() / 2, start_idx, end_idx - 1)
		var target_pos := nodes[mid_idx]
		cutter.target_rope_pos = target_pos
		var to_target := target_pos - cutter.global_position
		var dist := to_target.length()
		var desired_vel := (to_target / dist) * (cutter.move_speed * 1.25) if dist > 1.0 else Vector2.ZERO
		cutter.apply_movement_and_knockback(desired_vel)


class RecoverState extends State:
	var _timer: float = RECOVER_DURATION

	func enter(msg: Dictionary = {}) -> void:
		_timer = float(msg.get("duration", RECOVER_DURATION))

	func physics_update(delta: float) -> void:
		var cutter := actor as CutterEnemy
		if cutter == null:
			return
		cutter.apply_movement_and_knockback(Vector2.ZERO)
		_timer -= delta
		if _timer <= 0.0:
			state_machine.transition_to("Chase")


var is_intercepting: bool = false
var target_rope_pos: Vector2 = Vector2.ZERO
var _spin_angle: float = 0.0


func _ensure_components() -> void:
	super._ensure_components()
	if enemy_data == null and ResourceLoader.exists(DEFAULT_DATA_PATH):
		enemy_data = ResourceLoader.load(DEFAULT_DATA_PATH) as EnemyData
	if state_machine != null and state_machine.get_node_or_null("Chase") == null:
		var chase := ChaseState.new()
		chase.name = "Chase"
		state_machine.add_child(chase)
		var intercept := InterceptRopeState.new()
		intercept.name = "InterceptRope"
		state_machine.add_child(intercept)
		var recover := RecoverState.new()
		recover.name = "Recover"
		state_machine.add_child(recover)
		state_machine.initial_state = NodePath("Chase")


func _on_setup_complete() -> void:
	is_intercepting = false
	target_rope_pos = Vector2.ZERO
	_spin_angle = 0.0


func _on_acquired() -> void:
	_on_setup_complete()


func _physics_process(delta: float) -> void:
	_spin_angle += delta * (6.5 if is_intercepting else 2.2)
	super._physics_process(delta)


func get_player_rope() -> ArcRopeSystem:
	var player := get_target_player()
	if player == null or not is_instance_valid(player):
		return null
	return player.get_node_or_null("ArcRopeSystem") as ArcRopeSystem


func can_intercept_rope(rope: ArcRopeSystem) -> bool:
	if rope == null or not is_instance_valid(rope):
		return false
	return rope.is_rope_active() or rope.arc_nodes.size() >= 2


func _needs_continuous_overlay_redraw() -> bool:
	return (is_intercepting and target_rope_pos != Vector2.ZERO) or super._needs_continuous_overlay_redraw()


func _get_overlay_visual_sig() -> int:
	return 1 if (is_intercepting and target_rope_pos != Vector2.ZERO) else 0


func _needs_continuous_body_redraw() -> bool:
	return true


func _get_body_visual_sig() -> int:
	return 1 if is_intercepting else 0


func _draw_body(canvas: Node2D = self) -> void:
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	_draw_ground_shadow(canvas, hit_radius * 0.96, hit_radius * 0.72)

	var pts := PackedVector2Array()
	var spikes := 6
	for i in range(spikes * 2):
		var ang := _spin_angle + (TAU / float(spikes * 2)) * float(i)
		var r := hit_radius * 1.16 if (i % 2 == 0) else hit_radius * 0.74
		pts.append(Vector2.from_angle(ang) * r)

	var fill_col := Color(0.48, 0.78, 0.92, 0.96) if frozen else body_color
	canvas.draw_colored_polygon(pts, fill_col)

	var loop_pts := PackedVector2Array(pts)
	loop_pts.append(pts[0])
	var line_col := Color(0.28, 0.56, 0.72, 1.0) if frozen else (Color(0.55, 0.14, 0.30, 1.0) if is_intercepting else outline_color)
	canvas.draw_polyline(loop_pts, line_col, 2.4)

	# 暗钢齿轮内轮毂 + 洋红核心独眼
	var hub_col := Color(0.24, 0.22, 0.28, 1.0) if not frozen else Color(0.36, 0.62, 0.78, 1.0)
	canvas.draw_circle(Vector2.ZERO, hit_radius * 0.48, hub_col)
	canvas.draw_arc(Vector2.ZERO, hit_radius * 0.48, 0.0, TAU, 16, line_col, 1.8)
	var eye_col := Color(0.92, 0.34, 0.56, 1.0) if is_intercepting else Color(0.86, 0.48, 0.68, 1.0)
	canvas.draw_circle(Vector2.ZERO, hit_radius * 0.20, eye_col)


func _draw_combat_overlays() -> void:
	if is_intercepting and target_rope_pos != Vector2.ZERO:
		var local_target := to_local(target_rope_pos)
		var pulse := 0.55 + 0.45 * sin(_spin_angle * 4.0)
		var warn_col := Color(1.0, 0.32, 0.68, 0.80 * pulse)
		draw_dashed_line(Vector2.ZERO, local_target, warn_col, 1.8, 8.0)
		draw_arc(local_target, 10.0, 0.0, TAU, 16, Color(1.0, 0.36, 0.72, 0.85 * pulse), 1.8)
		draw_line(local_target + Vector2(-6.0, 0.0), local_target + Vector2(6.0, 0.0), warn_col, 1.5)
		draw_line(local_target + Vector2(0.0, -6.0), local_target + Vector2(0.0, 6.0), warn_col, 1.5)
