class_name ElementalHazardZone
extends Node2D
## 场地元素危险域：支持火域（FIRE_FIELD）、导电水洼（WATER_PUDDLE）与染色龙卷风暴（TORNADO）。

const ZONE_FIRE_FIELD: String = "FIRE_FIELD"
const ZONE_WATER_PUDDLE: String = "WATER_PUDDLE"
const ZONE_TORNADO: String = "TORNADO"

const SWIRL_PRIORITY: Array[int] = [
	ElementalComponent.Element.PYRO,
	ElementalComponent.Element.HYDRO,
	ElementalComponent.Element.ELECTRO,
	ElementalComponent.Element.CRYO,
]

var zone_type: String = ZONE_FIRE_FIELD
var radius: float = 150.0
var duration: float = 4.0

var _elapsed: float = 0.0
var _tick_timer: float = 0.0
var _tick_interval: float = 0.5
var _infused_element: int = ElementalComponent.Element.NONE
var _arc_lines: Array[PackedVector2Array] = []


func setup(p_zone_type: String, p_radius: float, p_duration: float) -> void:
	zone_type = p_zone_type
	radius = maxf(24.0, p_radius)
	duration = maxf(0.25, p_duration)
	_elapsed = 0.0
	_infused_element = ElementalComponent.Element.NONE
	match zone_type:
		ZONE_FIRE_FIELD:
			_tick_interval = 0.5
		ZONE_WATER_PUDDLE:
			_tick_interval = 0.6
		ZONE_TORNADO:
			_tick_interval = 0.55
		_:
			_tick_interval = 0.5
	_tick_timer = _tick_interval * 0.85


func _ready() -> void:
	z_index = 4
	if zone_type == ZONE_TORNADO:
		z_index = 12
	_execute_tick()


func _process(delta: float) -> void:
	if delta <= 0.0:
		return

	_elapsed += delta
	if _elapsed >= duration:
		queue_free()
		return

	if zone_type == ZONE_TORNADO:
		_pull_tornado_targets(delta)

	_tick_timer += delta
	while _tick_timer >= _tick_interval:
		_tick_timer -= _tick_interval
		_execute_tick()

	queue_redraw()


func _pull_tornado_targets(delta: float) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var r_sq := radius * radius

	for node in tree.get_nodes_in_group("enemies"):
		var enemy := node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		if bool(enemy.get("is_dummy")):
			continue
		var d_sq := enemy.global_position.distance_squared_to(global_position)
		if d_sq > r_sq or d_sq <= 484.0:
			continue
		enemy.global_position = enemy.global_position.move_toward(global_position, 195.0 * delta)

	for node in tree.get_nodes_in_group("dendro_cores"):
		if node == null or not is_instance_valid(node) or not (node is Node2D):
			continue
		var core := node as Node2D
		if core.global_position.distance_squared_to(global_position) <= r_sq and core.has_method("apply_pull"):
			core.call("apply_pull", global_position, 240.0, delta)

	for node in tree.get_nodes_in_group("fireballs"):
		if node == null or not is_instance_valid(node) or not (node is Node2D):
			continue
		var fb := node as Node2D
		if fb.global_position.distance_squared_to(global_position) <= r_sq and fb.has_method("apply_pull"):
			fb.call("apply_pull", global_position, 260.0, delta)


func _execute_tick() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var r_sq := radius * radius
	_arc_lines.clear()

	match zone_type:
		ZONE_FIRE_FIELD:
			for node in tree.get_nodes_in_group("enemies"):
				var enemy := node as Node2D
				if enemy == null or not is_instance_valid(enemy):
					continue
				if enemy.global_position.distance_squared_to(global_position) > r_sq:
					continue
				var ec := enemy.get_node_or_null("ElementalComponent") as ElementalComponent
				if ec != null:
					ec.apply_element(
						ElementalComponent.Element.PYRO,
						ElementalComponent.GAUGE_WEAK,
						"pylon_pulse",
						true,
						self
					)
				if is_instance_valid(enemy):
					var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
					if hc != null:
						hc.apply_elemental_damage(
							18.0,
							ElementalComponent.Element.PYRO,
							false,
							true,
							false,
							false,
							false,
							"fire_field"
						)

		ZONE_WATER_PUDDLE:
			var ec_targets: Array[Vector2] = []
			for node in tree.get_nodes_in_group("enemies"):
				var enemy := node as Node2D
				if enemy == null or not is_instance_valid(enemy):
					continue
				if enemy.global_position.distance_squared_to(global_position) > r_sq:
					continue
				var ec := enemy.get_node_or_null("ElementalComponent") as ElementalComponent
				if ec != null:
					ec.apply_element(
						ElementalComponent.Element.HYDRO,
						ElementalComponent.GAUGE_WEAK,
						"pylon_pulse",
						true,
						self
					)
					if ec.has_aura(ElementalComponent.Element.HYDRO) and ec.has_aura(ElementalComponent.Element.ELECTRO):
						ec_targets.append(enemy.global_position)
						if ec.can_trigger_immediate_ec():
							ReactionResolver.process_electro_charged_tick(enemy, ec)
			for t_pos in ec_targets:
				var local_end := to_local(t_pos)
				var mid := local_end * 0.5 + Vector2(randf_range(-16.0, 16.0), randf_range(-16.0, 16.0))
				_arc_lines.append(PackedVector2Array([Vector2.ZERO, mid, local_end]))

		ZONE_TORNADO:
			_refresh_tornado_infusion(tree, r_sq)
			var swirl_r := minf(radius, 220.0)
			var swirl_r_sq := swirl_r * swirl_r
			var swirled_any := false
			for node in tree.get_nodes_in_group("enemies"):
				var enemy := node as Node2D
				if enemy == null or not is_instance_valid(enemy):
					continue
				if enemy.global_position.distance_squared_to(global_position) > swirl_r_sq:
					continue
				var ec := enemy.get_node_or_null("ElementalComponent") as ElementalComponent
				if ec != null:
					var res := ec.apply_element(
						ElementalComponent.Element.ANEMO,
						ElementalComponent.GAUGE_WEAK,
						"wind_swirl",
						true,
						self
					)
					if bool(res.get("applied", false)):
						swirled_any = true
						var inf := int(res.get("infused_element", ElementalComponent.Element.NONE))
						if inf != ElementalComponent.Element.NONE:
							_infused_element = _pick_higher_priority(_infused_element, inf)
			if not swirled_any and _infused_element != ElementalComponent.Element.NONE:
				ReactionResolver.trigger_swirl_at_point(global_position, _infused_element, 160.0, 24.0, null)


func _refresh_tornado_infusion(tree: SceneTree, r_sq: float) -> void:
	for elem in SWIRL_PRIORITY:
		for node in tree.get_nodes_in_group("enemies"):
			var enemy := node as Node2D
			if enemy == null or not is_instance_valid(enemy):
				continue
			if enemy.global_position.distance_squared_to(global_position) > r_sq:
				continue
			var ec := enemy.get_node_or_null("ElementalComponent") as ElementalComponent
			if ec != null and ec.has_aura(elem):
				_infused_element = _pick_higher_priority(_infused_element, elem)
				return
		for p_node in tree.get_nodes_in_group("pylons"):
			var pylon := p_node as Node2D
			if pylon == null or not is_instance_valid(pylon):
				continue
			if pylon.global_position.distance_squared_to(global_position) > r_sq:
				continue
			var p_elem := int(pylon.get("element"))
			if p_elem == elem:
				_infused_element = _pick_higher_priority(_infused_element, elem)
				return


static func _pick_higher_priority(current_elem: int, candidate: int) -> int:
	if candidate == ElementalComponent.Element.NONE:
		return current_elem
	if current_elem == ElementalComponent.Element.NONE:
		return candidate
	var idx_cur := SWIRL_PRIORITY.find(current_elem)
	var idx_cand := SWIRL_PRIORITY.find(candidate)
	if idx_cand != -1 and (idx_cur == -1 or idx_cand < idx_cur):
		return candidate
	return current_elem


func _draw() -> void:
	var remain := clampf(1.0 - (_elapsed / maxf(0.01, duration)), 0.0, 1.0)
	var fade := clampf(minf(_elapsed / 0.15, remain / 0.25), 0.0, 1.0)

	match zone_type:
		ZONE_FIRE_FIELD:
			var pulse := 0.94 + 0.06 * sin(_elapsed * 7.0)
			draw_circle(Vector2.ZERO, radius * pulse, Color(2.2, 0.45, 0.15, 0.16 * fade))
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(2.6, 0.72, 0.25, 0.78 * fade), 2.8, true)
			draw_arc(Vector2.ZERO, radius * 0.62, 0.0, TAU, 36, Color(2.8, 1.15, 0.35, 0.50 * fade), 1.8, true)
			for i in range(8):
				var ang := _elapsed * 1.4 + float(i) * (TAU / 8.0)
				var dist := radius * (0.28 + 0.55 * fmod(float(i) * 0.37 + _elapsed * 0.4, 1.0))
				draw_circle(Vector2(cos(ang), sin(ang)) * dist, 3.6, Color(2.9, 1.35, 0.35, 0.85 * fade))

		ZONE_WATER_PUDDLE:
			draw_circle(Vector2.ZERO, radius, Color(0.22, 0.95, 2.4, 0.18 * fade))
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(0.35, 1.45, 3.0, 0.78 * fade), 2.5, true)
			var ripple_r := fmod(_elapsed * 110.0, radius)
			var ripple_a := clampf(1.0 - (ripple_r / radius), 0.0, 1.0) * fade
			draw_arc(Vector2.ZERO, ripple_r, 0.0, TAU, 36, Color(0.85, 1.85, 3.2, 0.65 * ripple_a), 2.0, true)
			for pts in _arc_lines:
				draw_polyline(pts, Color(1.1, 0.75, 2.9, 0.9 * fade), 2.2, true)

		ZONE_TORNADO:
			var tint := ElementalComponent.get_element_color(_infused_element) if _infused_element != ElementalComponent.Element.NONE else ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO)
			draw_circle(Vector2.ZERO, radius * 0.35, Color(tint.r, tint.g, tint.b, 0.10 * fade))
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 56, Color(tint.r, tint.g, tint.b, 0.35 * fade), 1.8, true)
			for ring in range(4):
				var r := lerpf(36.0, radius * 0.78, float(ring) / 3.0)
				var start_a := _elapsed * (4.5 - float(ring) * 0.6) + float(ring) * 1.1
				draw_arc(Vector2.ZERO, r, start_a, start_a + PI * 1.35, 28, Color(tint.r, tint.g, tint.b, (0.85 - float(ring) * 0.15) * fade), 3.0 - float(ring) * 0.4, true)
