class_name GrassSeed
extends Node2D
## 草种子（Dendro Core）：6s 自动消散、全场上限 24 颗、支持风场吸附、受雷击转化为超绽放追踪雷弹（支持繁茂强化与凛冬冰冻）。

const MAX_WORLD_CORES: int = 24
const MAX_LIFETIME: float = 6.0
const BASE_HYPERBLOOM_DMG: float = 58.0
const BASE_RADIUS: float = 75.0
const ENHANCED_DMG_MULT: float = 1.35
const ENHANCED_RADIUS: float = 110.0
const FROST_FREEZE_DURATION: float = 1.2
const HOMING_SPEED: float = 560.0

static var _next_seq: int = 0

var is_enhanced: bool = false
var is_frost: bool = false

var _spawn_seq: int = 0
var _age: float = 0.0
var _auto_hyperbloom_delay: float = -1.0
var _auto_hyperbloom_timer: float = -1.0
var _is_homing: bool = false
var _exploded: bool = false
var _explode_fx_ttl: float = 0.0
var _homing_elapsed: float = 0.0
var _target: Node2D = null
var _flight_dir: Vector2 = Vector2.UP
var _trail_points: Array[Vector2] = []
var _ricochets_left: int = 0
var _hit_target_ids: Dictionary = {}
var _ricochet_fx: Array[Dictionary] = []


func _init() -> void:
	_next_seq += 1
	_spawn_seq = _next_seq


func setup(origin: Vector2, p_is_enhanced: bool = false, p_is_frost: bool = false, auto_hyperbloom_delay: float = -1.0) -> void:
	global_position = origin
	is_enhanced = p_is_enhanced
	is_frost = p_is_frost
	_auto_hyperbloom_delay = auto_hyperbloom_delay
	_auto_hyperbloom_timer = auto_hyperbloom_delay
	_age = 0.0
	_is_homing = false
	_exploded = false
	_homing_elapsed = 0.0
	_ricochets_left = 1 if (GameManager != null and GameManager.has_upgrade("elem_lush_frenzy")) else 0
	_hit_target_ids.clear()
	_ricochet_fx.clear()
	_trail_points.clear()
	if is_inside_tree():
		add_to_group("dendro_cores")
		_enforce_world_cap()


func _ready() -> void:
	z_index = 6
	add_to_group("dendro_cores")
	_enforce_world_cap()


func _enforce_world_cap() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var cores := tree.get_nodes_in_group("dendro_cores")
	if cores.size() <= MAX_WORLD_CORES:
		return
	var candidates: Array[Node] = []
	for c in cores:
		if c != self and is_instance_valid(c) and not c.is_queued_for_deletion():
			candidates.append(c)
	candidates.sort_custom(func(a: Node, b: Node) -> bool:
		var seq_a := int(a.get("_spawn_seq")) if a.get("_spawn_seq") != null else 0
		var seq_b := int(b.get("_spawn_seq")) if b.get("_spawn_seq") != null else 0
		return seq_a < seq_b
	)
	var excess := cores.size() - MAX_WORLD_CORES
	for i in range(mini(excess, candidates.size())):
		var oldest := candidates[i]
		oldest.remove_from_group("dendro_cores")
		oldest.queue_free()


func apply_pull(target_pos: Vector2, pull_speed: float, delta: float) -> void:
	if _is_homing or _exploded or delta <= 0.0 or pull_speed <= 0.0:
		return
	global_position = global_position.move_toward(target_pos, pull_speed * delta)


func get_explosion_radius() -> float:
	var r := ENHANCED_RADIUS if is_enhanced else BASE_RADIUS
	if GameManager != null and GameManager.has_upgrade("elem_lush_frenzy"):
		r *= 1.5
	return r


func trigger_hyperbloom(is_frost_override: bool = false) -> void:
	if is_frost_override:
		is_frost = true
	if _is_homing or _exploded:
		return
	_is_homing = true
	_homing_elapsed = 0.0
	_ricochets_left = 1 if (GameManager != null and GameManager.has_upgrade("elem_lush_frenzy")) else 0
	_hit_target_ids.clear()
	_target = _find_nearest_enemy()
	if _target != null and is_instance_valid(_target):
		var delta_vec := _target.global_position - global_position
		if delta_vec.length_squared() > 0.01:
			_flight_dir = delta_vec.normalized()
	_trail_points.clear()
	_trail_points.append(global_position)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return

	for i in range(_ricochet_fx.size() - 1, -1, -1):
		var fx := _ricochet_fx[i]
		fx["ttl"] = float(fx["ttl"]) - delta
		if float(fx["ttl"]) <= 0.0:
			_ricochet_fx.remove_at(i)

	if _exploded:
		_explode_fx_ttl -= delta
		queue_redraw()
		if _explode_fx_ttl <= 0.0 and _ricochet_fx.is_empty():
			queue_free()
		return

	if not _is_homing:
		_age += delta
		if _auto_hyperbloom_delay >= 0.0:
			_auto_hyperbloom_timer -= delta
			if _auto_hyperbloom_timer <= 0.0:
				trigger_hyperbloom(false)
				queue_redraw()
				return
		if _age >= MAX_LIFETIME:
			remove_from_group("dendro_cores")
			queue_free()
			return
	else:
		_homing_elapsed += delta
		if not _is_valid_target_enemy(_target):
			_target = _find_nearest_enemy()

		if _is_valid_target_enemy(_target):
			var to_target := _target.global_position - global_position
			var dist := to_target.length()
			var hit_thresh := 20.0
			if _target.has_method("get_hit_radius"):
				hit_thresh = maxf(16.0, float(_target.call("get_hit_radius")) + 6.0)
			if dist <= hit_thresh:
				_explode()
				queue_redraw()
				return
			_flight_dir = to_target / dist
			global_position += _flight_dir * HOMING_SPEED * delta
		else:
			global_position += _flight_dir * HOMING_SPEED * delta
			if _homing_elapsed >= 0.35:
				_explode()
				queue_redraw()
				return

		_trail_points.append(global_position)
		if _trail_points.size() > 10:
			_trail_points.remove_at(0)

		if _homing_elapsed >= 3.0:
			_explode()
			queue_redraw()
			return

	queue_redraw()


func _explode() -> void:
	if _exploded:
		return

	var dmg := BASE_HYPERBLOOM_DMG * (ENHANCED_DMG_MULT if is_enhanced else 1.0)
	var radius := get_explosion_radius()
	var r_sq := radius * radius
	var hit_target: Node = null
	if _is_valid_target_enemy(_target):
		_hit_target_ids[_target.get_instance_id()] = true

	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("enemies"):
			if not _is_valid_target_enemy(node):
				continue
			var enemy := node as Node2D
			if enemy == null:
				continue
			if enemy.global_position.distance_squared_to(global_position) > r_sq:
				continue
			if hit_target == null:
				hit_target = enemy
			_hit_target_ids[enemy.get_instance_id()] = true
			var ec := enemy.get_node_or_null("ElementalComponent") as ElementalComponent
			if is_frost and ec != null:
				ec.apply_freeze(FROST_FREEZE_DURATION)
			var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
			if hc != null:
				hc.apply_elemental_damage(
					dmg,
					ElementalComponent.Element.ELECTRO,
					false,
					true,
					false,
					false,
					false,
					"hyperbloom"
				)
			if is_instance_valid(enemy) and ec != null:
				ec.apply_element(
					ElementalComponent.Element.ELECTRO,
					ElementalComponent.GAUGE_WEAK,
					"hyperbloom",
					true,
					self
				)

	EventBus.reaction_triggered.emit(
		global_position,
		"hyperbloom",
		"超绽放",
		Color(0.55, 2.5, 1.15, 1.0),
		hit_target
	)

	if _ricochets_left > 0:
		var next_target := _find_nearest_enemy(_hit_target_ids, 420.0)
		if next_target != null:
			_ricochets_left -= 1
			_ricochet_fx.append({
				"world_pos": global_position,
				"radius": radius,
				"ttl": 0.24,
				"max_ttl": 0.24,
			})
			_target = next_target
			_homing_elapsed = 0.0
			var delta_vec := _target.global_position - global_position
			if delta_vec.length_squared() > 0.01:
				_flight_dir = delta_vec.normalized()
			return

	_exploded = true
	_explode_fx_ttl = 0.24
	remove_from_group("dendro_cores")


func _find_nearest_enemy(exclude_ids: Dictionary = {}, max_radius: float = INF) -> Node2D:
	var tree := get_tree()
	if tree == null:
		return null
	var best: Node2D = null
	var best_d_sq := INF
	var max_r_sq := max_radius * max_radius if max_radius < INF else INF
	for node in tree.get_nodes_in_group("enemies"):
		if not _is_valid_target_enemy(node):
			continue
		var enemy := node as Node2D
		if enemy == null:
			continue
		if exclude_ids.has(enemy.get_instance_id()):
			continue
		var d_sq := enemy.global_position.distance_squared_to(global_position)
		if d_sq <= max_r_sq and d_sq < best_d_sq:
			best_d_sq = d_sq
			best = enemy
	return best


static func _is_valid_target_enemy(node: Variant) -> bool:
	if node == null or not is_instance_valid(node) or not (node is Node):
		return false
	var n := node as Node
	return (
		not n.is_queued_for_deletion()
		and n.process_mode != Node.PROCESS_MODE_DISABLED
		and n.is_in_group("enemies")
		and n.get("_is_dying") != true
	)


func _draw() -> void:
	for fx in _ricochet_fx:
		var local_pos := to_local(fx["world_pos"] as Vector2)
		var r := float(fx["radius"])
		var max_ttl := float(fx["max_ttl"])
		var ttl := float(fx["ttl"])
		var progress := clampf(1.0 - (ttl / max_ttl), 0.0, 1.0)
		var alpha := clampf(ttl / max_ttl, 0.0, 1.0)
		var fx_col := Color(0.75, 2.4, 1.35, alpha * 0.9)
		draw_arc(local_pos, lerpf(14.0, r, progress), 0.0, TAU, 32, fx_col, 2.4, true)

	if _exploded:
		var radius := get_explosion_radius()
		var progress := clampf(1.0 - (_explode_fx_ttl / 0.24), 0.0, 1.0)
		var alpha := clampf(_explode_fx_ttl / 0.24, 0.0, 1.0)
		var ring_col := Color(0.65, 2.2, 2.9, alpha * 0.9) if is_frost else Color(0.75, 2.4, 1.35, alpha * 0.9)
		draw_circle(Vector2.ZERO, lerpf(10.0, radius * 0.65, progress), Color(ring_col.r, ring_col.g, ring_col.b, alpha * 0.22))
		draw_arc(Vector2.ZERO, lerpf(14.0, radius, progress), 0.0, TAU, 32, ring_col, 2.6, true)
		return

	if _is_homing:
		if _trail_points.size() >= 2:
			var local_pts := PackedVector2Array()
			for p in _trail_points:
				local_pts.append(to_local(p))
			var trail_col := Color(0.7, 2.0, 3.0, 0.85) if is_frost else Color(0.8, 2.2, 1.4, 0.85)
			draw_polyline(local_pts, trail_col, 4.5 if is_enhanced else 3.0, true)
		var core_col := Color(0.95, 2.3, 3.2, 1.0) if is_frost else Color(1.1, 2.6, 1.6, 1.0)
		draw_circle(Vector2.ZERO, 9.0 if is_enhanced else 6.5, core_col)
		draw_arc(Vector2.ZERO, 13.0 if is_enhanced else 9.5, 0.0, TAU, 16, Color(1.2, 0.75, 2.9, 0.95), 2.0)
		return

	var pulse := 1.0 + 0.14 * sin(_age * 5.5)
	var base_r := (15.0 if is_enhanced else 10.0) * pulse
	var fill_col := Color(0.55, 2.3, 2.6, 0.9) if is_frost else (Color(0.85, 2.7, 0.85, 0.92) if is_enhanced else Color(0.45, 2.2, 0.75, 0.88))
	var rim_col := Color(1.1, 2.7, 3.1, 1.0) if is_frost else Color(1.1, 2.8, 1.2, 1.0)
	draw_circle(Vector2.ZERO, base_r, fill_col)
	draw_arc(Vector2.ZERO, base_r + 3.0, 0.0, TAU, 20, rim_col, 1.8, true)

	# 小草芽/冰晶装饰点
	for k in range(3):
		var ang := _age * 2.2 + float(k) * (TAU / 3.0)
		var orbit := Vector2(cos(ang), sin(ang)) * (base_r + 5.5)
		draw_circle(orbit, 2.4, rim_col)
