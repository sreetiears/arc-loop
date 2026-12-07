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


func trigger_hyperbloom(is_frost_override: bool = false) -> void:
	if is_frost_override:
		is_frost = true
	if _is_homing or _exploded:
		return
	_is_homing = true
	_homing_elapsed = 0.0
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

	if _exploded:
		_explode_fx_ttl -= delta
		queue_redraw()
		if _explode_fx_ttl <= 0.0:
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
		if _target == null or not is_instance_valid(_target):
			_target = _find_nearest_enemy()

		if _target != null and is_instance_valid(_target):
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
	_exploded = true
	_explode_fx_ttl = 0.24
	remove_from_group("dendro_cores")

	var dmg := BASE_HYPERBLOOM_DMG * (ENHANCED_DMG_MULT if is_enhanced else 1.0)
	var radius := ENHANCED_RADIUS if is_enhanced else BASE_RADIUS
	var r_sq := radius * radius
	var hit_target: Node = null

	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("enemies"):
			var enemy := node as Node2D
			if enemy == null or not is_instance_valid(enemy):
				continue
			if enemy.global_position.distance_squared_to(global_position) > r_sq:
				continue
			if hit_target == null:
				hit_target = enemy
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


func _find_nearest_enemy() -> Node2D:
	var tree := get_tree()
	if tree == null:
		return null
	var best: Node2D = null
	var best_d_sq := INF
	for node in tree.get_nodes_in_group("enemies"):
		var enemy := node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		var d_sq := enemy.global_position.distance_squared_to(global_position)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best = enemy
	return best


func _draw() -> void:
	if _exploded:
		var radius := ENHANCED_RADIUS if is_enhanced else BASE_RADIUS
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
