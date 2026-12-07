class_name LightningZone
extends Node2D
## 闭合回路落雷区域：显示多边形光域、品质评级，并按品质映射频率与倍率降下无 ICD 落雷。

@export var base_lightning_damage: float = 55.0

var _polygon: PackedVector2Array = PackedVector2Array()
var _centroid: Vector2 = Vector2.ZERO
var _quality: float = 0.0
var _circularity: float = 0.0
var _grade: String = "OK"
var _multiplier: float = 1.0
var _duration: float = 0.6
var _strike_interval: float = 0.5
var _elapsed: float = 0.0
var _strike_timer: float = 0.0
var _ember_phase: bool = false
var _ember_remaining: float = 0.0
var _ember_duration: float = 2.5
var _ember_tick_timer: float = 0.0
var _ember_tick_interval: float = 0.5
var _accent_color: Color = Color(0.5, 1.4, 3.0, 1.0)

# 每条闪电表现记录：{ "points": PackedVector2Array, "impact": Vector2, "ttl": float, "max_ttl": float }
var _active_bolts: Array[Dictionary] = []
var _poly_node: Polygon2D
var _border_line: Line2D
var _grade_label: Label


func setup(
	loop_poly: PackedVector2Array,
	quality: float,
	circularity: float,
	grade: String,
	multiplier: float,
	duration: float,
	strike_interval: float
) -> void:
	_polygon = loop_poly
	_quality = quality
	_circularity = circularity
	_grade = grade
	_multiplier = multiplier
	_duration = maxf(0.35, duration)
	_strike_interval = maxf(0.15, strike_interval)
	_centroid = _compute_centroid(_polygon)

	match _grade:
		"PERFECT":
			_accent_color = Color(1.9, 1.35, 3.4, 1.0)
		"GREAT":
			_accent_color = Color(0.75, 1.35, 3.1, 1.0)
		_:
			_accent_color = Color(0.45, 1.05, 2.2, 1.0)


func _ready() -> void:
	z_index = 5
	_build_visuals()
	_execute_strike()


func _build_visuals() -> void:
	_poly_node = Polygon2D.new()
	_poly_node.polygon = _polygon
	_poly_node.color = Color(_accent_color.r * 0.14, _accent_color.g * 0.14, _accent_color.b * 0.16, 0.34)
	add_child(_poly_node)

	_border_line = Line2D.new()
	_border_line.closed = true
	_border_line.width = 4.0 if _grade == "PERFECT" else 3.0
	_border_line.default_color = _accent_color
	_border_line.points = _polygon
	add_child(_border_line)

	_grade_label = Label.new()
	_grade_label.text = "%s ×%.1f  (Q=%.2f)" % [_grade, _multiplier, _circularity]
	_grade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_grade_label.position = _centroid + Vector2(-110.0, -16.0)
	_grade_label.size = Vector2(220.0, 28.0)
	_grade_label.add_theme_font_size_override("font_size", 18 if _grade == "PERFECT" else 15)
	_grade_label.add_theme_color_override("font_color", _accent_color)
	_grade_label.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.08, 1.0))
	_grade_label.add_theme_constant_override("outline_size", 4)
	add_child(_grade_label)


func _process(delta: float) -> void:
	if not _ember_phase:
		_elapsed += delta
		_strike_timer += delta

		if _elapsed < _duration - 0.08 and _strike_timer >= _strike_interval:
			_strike_timer = 0.0
			_execute_strike()

		# 淡出边框与区域填充
		var has_ember := (
			(_grade == "PERFECT" or _grade == "GREAT")
			and GameManager != null
			and GameManager.has_upgrade("rope_ember_grid")
		)
		var remain_ratio := clampf(1.0 - (_elapsed / _duration), 0.0, 1.0)
		if _poly_node:
			_poly_node.modulate.a = maxf(0.35, remain_ratio) if has_ember else remain_ratio
		if _border_line:
			_border_line.modulate.a = maxf(0.45, remain_ratio) if has_ember else remain_ratio
		if _grade_label:
			_grade_label.modulate.a = minf(1.0, remain_ratio * 1.8)

		if _elapsed >= _duration:
			if has_ember:
				_ember_phase = true
				_ember_remaining = _ember_duration
				_ember_tick_timer = 0.0
				_execute_ember_tick()
			elif _active_bolts.is_empty():
				queue_free()
				return
	else:
		_ember_remaining -= delta
		_ember_tick_timer += delta
		if _ember_remaining > 0.05 and _ember_tick_timer >= _ember_tick_interval:
			_ember_tick_timer -= _ember_tick_interval
			_execute_ember_tick()

		var ember_ratio := clampf(_ember_remaining / maxf(0.01, _ember_duration), 0.0, 1.0)
		if _poly_node:
			_poly_node.modulate.a = 0.35 * ember_ratio
		if _border_line:
			_border_line.modulate.a = 0.55 * ember_ratio
		if _grade_label:
			_grade_label.modulate.a = 0.0

		if _ember_remaining <= 0.0 and _active_bolts.is_empty():
			queue_free()
			return

	# 更新落雷分形闪电生命周期
	for i in range(_active_bolts.size() - 1, -1, -1):
		_active_bolts[i]["ttl"] = float(_active_bolts[i]["ttl"]) - delta
		if float(_active_bolts[i]["ttl"]) <= 0.0:
			_active_bolts.remove_at(i)

	queue_redraw()


func _execute_strike() -> void:
	var enemies := get_tree().get_nodes_in_group("enemies")
	var hit_any := false
	var hit_enemy_count := 0
	var dmg := base_lightning_damage * _multiplier

	for node in enemies:
		var enemy := node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		var enemy_radius := 18.0
		if enemy.has_method("get_hit_radius"):
			enemy_radius = float(enemy.call("get_hit_radius"))

		if _is_point_covered_by_loop(enemy.global_position, enemy_radius + 8.0):
			hit_any = true
			hit_enemy_count += 1
			if enemy is BaseEnemy:
				enemy.call("apply_lightning_strike", dmg, _grade)
			elif enemy.has_method("apply_lightning_strike"):
				enemy.call("apply_lightning_strike", dmg)
			_spawn_bolt_visual(enemy.global_position)

	if hit_enemy_count > 0 and GameManager != null and GameManager.has_upgrade("rope_rapid_recharge"):
		for player_node in get_tree().get_nodes_in_group("player"):
			if player_node != null and is_instance_valid(player_node) and player_node.has_method("refund_dash_cooldown"):
				player_node.call("refund_dash_cooldown", 0.3 * float(hit_enemy_count))

	for node in get_tree().get_nodes_in_group("pylons"):
		var pylon := node as ElementalPylon
		if pylon == null or not is_instance_valid(pylon):
			continue
		if _is_point_covered_by_loop(pylon.global_position, pylon.interact_radius):
			hit_any = true
			pylon.receive_electro_hit("lightning_zone", true)
			_spawn_bolt_visual(pylon.global_position)

	for node in get_tree().get_nodes_in_group("dendro_cores"):
		var seed_node := node as Node2D
		if seed_node == null or not is_instance_valid(seed_node):
			continue
		if _is_point_covered_by_loop(seed_node.global_position, 24.0):
			if seed_node.has_method("trigger_hyperbloom"):
				seed_node.call("trigger_hyperbloom", false)

	# 空圈也劈一道质心天雷，保证视觉正反馈不断档
	if not hit_any:
		_spawn_bolt_visual(_centroid)

	var shake_power := 9.0 if _grade == "PERFECT" else (5.5 if _grade == "GREAT" else 3.0)
	EventBus.camera_shake_requested.emit(shake_power, 0.16)


func _execute_ember_tick() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var ember_dmg := base_lightning_damage * 0.45
	for node in tree.get_nodes_in_group("enemies"):
		var enemy := node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		var enemy_radius := 18.0
		if enemy.has_method("get_hit_radius"):
			enemy_radius = float(enemy.call("get_hit_radius"))
		if not _is_point_covered_by_loop(enemy.global_position, enemy_radius + 8.0):
			continue
		var ec := enemy.get_node_or_null("ElementalComponent") as ElementalComponent
		var icd_ok := false
		if ec != null:
			var res := ec.apply_element(ElementalComponent.Element.ELECTRO, 1.0, "ember_grid", false, self)
			icd_ok = bool(res.get("icd_passed", false))
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc != null:
			hc.apply_electro_damage(ember_dmg, 1, false, icd_ok)
		_spawn_bolt_visual(enemy.global_position)


func _is_point_covered_by_loop(point: Vector2, edge_tolerance: float) -> bool:
	if Geometry2D.is_point_in_polygon(point, _polygon):
		return true
	var tol_sq := edge_tolerance * edge_tolerance
	var count := _polygon.size()
	for i in range(count):
		var a := _polygon[i]
		var b := _polygon[(i + 1) % count]
		var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
		if point.distance_squared_to(closest) <= tol_sq:
			return true
	return false


func _spawn_bolt_visual(target_pos: Vector2) -> void:
	var start_pos := target_pos + Vector2(randf_range(-55.0, 55.0), -340.0)
	var bolt_pts := _generate_fractal_bolt(start_pos, target_pos, 4, 28.0)
	_active_bolts.append({
		"points": bolt_pts,
		"impact": target_pos,
		"ttl": 0.20,
		"max_ttl": 0.20,
	})


func _generate_fractal_bolt(from_pos: Vector2, to_pos: Vector2, subdivisions: int, displace: float) -> PackedVector2Array:
	var pts: Array[Vector2] = [from_pos, to_pos]
	var cur_displace := displace
	for _step in range(subdivisions):
		var next_pts: Array[Vector2] = [pts[0]]
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var mid := (a + b) * 0.5
			var dir := (b - a).normalized()
			var perp := Vector2(-dir.y, dir.x)
			mid += perp * randf_range(-cur_displace, cur_displace)
			next_pts.append(mid)
			next_pts.append(b)
		pts = next_pts
		cur_displace *= 0.52
	return PackedVector2Array(pts)


func _draw() -> void:
	for bolt in _active_bolts:
		var pts: PackedVector2Array = bolt["points"]
		var impact: Vector2 = bolt["impact"]
		var alpha := clampf(float(bolt["ttl"]) / float(bolt["max_ttl"]), 0.0, 1.0)

		var outer_col := Color(_accent_color.r, _accent_color.g, _accent_color.b, alpha * 0.55)
		var core_col := Color(2.2, 2.4, 3.2, alpha)
		draw_polyline(pts, outer_col, 9.0, true)
		draw_polyline(pts, core_col, 2.8, true)

		var ring_radius := lerpf(12.0, 52.0, 1.0 - alpha)
		draw_arc(impact, ring_radius, 0.0, TAU, 28, Color(_accent_color.r, _accent_color.g, _accent_color.b, alpha * 0.85), 2.5)


static func _compute_centroid(poly: PackedVector2Array) -> Vector2:
	if poly.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for p in poly:
		sum += p
	return sum / float(poly.size())
