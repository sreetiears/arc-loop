class_name WindField
extends Node2D
## 移动风场实体：推进 320px 后驻留聚怪，吸附草种子/火球，按 火>水>雷>冰 优先级染色并触发无 ICD 扩散。

const INFUSION_PRIORITY: Array[int] = [
	ElementalComponent.Element.PYRO,
	ElementalComponent.Element.HYDRO,
	ElementalComponent.Element.ELECTRO,
	ElementalComponent.Element.CRYO,
]

@export var travel_distance: float = 320.0
@export var travel_speed: float = 580.0
@export var linger_duration: float = 0.35
@export var vortex_radius: float = 135.0
@export var pull_strength: float = 440.0

var direction: Vector2 = Vector2.RIGHT
var infused_element: int = ElementalComponent.Element.NONE

var _traveled: float = 0.0
var _linger_timer: float = 0.0
var _is_lingering: bool = false
var _anim_time: float = 0.0
var _base_vortex_radius: float = -1.0
var _swirled_enemies: Dictionary = {}
var _hit_pylons: Dictionary = {}


func _ready() -> void:
	z_index = 12


func setup(origin: Vector2, dir: Vector2, p_travel_distance: float = 320.0) -> void:
	if _base_vortex_radius < 0.0:
		_base_vortex_radius = vortex_radius
	vortex_radius = _base_vortex_radius * (1.4 if GameManager != null and GameManager.has_upgrade("wind_twin_vortex") else 1.0)
	global_position = origin
	direction = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	travel_distance = p_travel_distance
	_traveled = 0.0
	_linger_timer = 0.0
	_is_lingering = false
	infused_element = ElementalComponent.Element.NONE
	_swirled_enemies.clear()
	_hit_pylons.clear()
	queue_redraw()


func _physics_process(delta: float) -> void:
	_anim_time += delta

	if not _is_lingering:
		var step := minf(travel_speed * delta, travel_distance - _traveled)
		global_position += direction * step
		_traveled += step
		if _traveled >= travel_distance - 0.01:
			_is_lingering = true
			_linger_timer = linger_duration
	else:
		_linger_timer -= delta
		if _linger_timer <= 0.0:
			queue_free()
			return

	_tick_enemy_swirl_cooldowns(delta)
	_process_vortex_interactions(delta)
	queue_redraw()


func _tick_enemy_swirl_cooldowns(delta: float) -> void:
	if _swirled_enemies.is_empty():
		return
	var expired: Array[int] = []
	for key in _swirled_enemies.keys():
		var t := float(_swirled_enemies[key]) - delta
		if t <= 0.0:
			expired.append(int(key))
		else:
			_swirled_enemies[key] = t
	for key in expired:
		_swirled_enemies.erase(key)


func _process_vortex_interactions(delta: float) -> void:
	var tree := get_tree()
	if tree == null:
		return

	var r_sq := vortex_radius * vortex_radius

	# 1. 牵引非木桩敌人并触发扩散/染色
	for enemy in tree.get_nodes_in_group("enemies"):
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		if enemy_node.global_position.distance_squared_to(global_position) > r_sq:
			continue

		if not bool(enemy_node.get("is_dummy")):
			var delta_vec := global_position - enemy_node.global_position
			var dist := delta_vec.length()
			if dist > 14.0:
				enemy_node.global_position += (delta_vec / dist) * minf(dist - 12.0, pull_strength * delta)

		var eid := enemy_node.get_instance_id()
		if not _swirled_enemies.has(eid):
			_swirled_enemies[eid] = 0.30
			var ec := enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
			if ec != null:
				for p_elem in INFUSION_PRIORITY:
					if ec.has_aura(p_elem):
						_try_infuse_element(p_elem)
						break

				var res := ec.apply_element(ElementalComponent.Element.ANEMO, 2.0, "wind_swirl", true, self)
				var res_infused := int(res.get("infused_element", ElementalComponent.Element.NONE))
				if res_infused != ElementalComponent.Element.NONE:
					_try_infuse_element(res_infused)
				elif infused_element != ElementalComponent.Element.NONE:
					ec.apply_element(infused_element, 1.0, "wind_swirl", true, self)
					var hc := enemy_node.get_node_or_null("HealthComponent") as HealthComponent
					if hc != null:
						hc.apply_elemental_damage(20.0, infused_element, false, true, false, false, false, "wind_infused")

	# 2. 吸附草种子
	for seed_node in tree.get_nodes_in_group("dendro_cores"):
		var s := seed_node as Node2D
		if s == null or not is_instance_valid(s):
			continue
		if s.global_position.distance_squared_to(global_position) > r_sq:
			continue
		if s.has_method("apply_pull"):
			s.call("apply_pull", global_position, pull_strength, delta)
		if infused_element == ElementalComponent.Element.ELECTRO and s.has_method("trigger_hyperbloom"):
			s.call("trigger_hyperbloom", false)

	# 3. 吸附弹跳火球并染火
	for fb_node in tree.get_nodes_in_group("fireballs"):
		var fb := fb_node as Node2D
		if fb == null or not is_instance_valid(fb):
			continue
		if fb.global_position.distance_squared_to(global_position) > r_sq:
			continue
		if fb.has_method("apply_pull"):
			fb.call("apply_pull", global_position, pull_strength, delta)
		_try_infuse_element(ElementalComponent.Element.PYRO)

	# 4. 触发路径上的元素桩充能与扩散染色
	for pylon_node in tree.get_nodes_in_group("pylons"):
		var pylon := pylon_node as Node2D
		if pylon == null or not is_instance_valid(pylon):
			continue
		var pid := pylon.get_instance_id()
		if _hit_pylons.has(pid):
			continue
		var p_rad := float(pylon.get("interact_radius")) if pylon.get("interact_radius") != null else 48.0
		var hit_r := vortex_radius + p_rad * 0.4
		if pylon.global_position.distance_squared_to(global_position) <= hit_r * hit_r:
			_hit_pylons[pid] = true
			if pylon.has_method("receive_anemo_hit"):
				var swirled := int(pylon.call("receive_anemo_hit", self))
				_try_infuse_element(swirled)

	# 5. 引雷风道：触碰玩家雷绳节点时染雷并延长雷绳上限
	if GameManager != null and GameManager.has_upgrade("wind_thunder_conduit"):
		for player_node in tree.get_nodes_in_group("player"):
			if player_node == null or not is_instance_valid(player_node):
				continue
			var rope := player_node.get_node_or_null("ArcRopeSystem") as ArcRopeSystem
			if rope == null or rope.arc_nodes.is_empty():
				continue
			var touched := false
			for arc_pos in rope.arc_nodes:
				if arc_pos.distance_squared_to(global_position) <= r_sq:
					touched = true
					break
			if touched:
				_try_infuse_element(ElementalComponent.Element.ELECTRO)
				rope.activate_thunder_conduit(4.0)


func _try_infuse_element(candidate: int) -> void:
	var new_idx := INFUSION_PRIORITY.find(candidate)
	if new_idx == -1:
		return
	if infused_element == ElementalComponent.Element.NONE:
		infused_element = candidate
		return
	var cur_idx := INFUSION_PRIORITY.find(infused_element)
	if cur_idx == -1 or new_idx < cur_idx:
		infused_element = candidate


func _draw() -> void:
	var base_col := (
		ElementalComponent.get_element_color(infused_element)
		if infused_element != ElementalComponent.Element.NONE
		else ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO)
	)
	var fade := clampf(_linger_timer / maxf(0.01, linger_duration), 0.0, 1.0) if _is_lingering else 1.0

	draw_circle(Vector2.ZERO, vortex_radius * 0.45, Color(base_col.r, base_col.g, base_col.b, 0.14 * fade))
	draw_arc(Vector2.ZERO, vortex_radius, 0.0, TAU, 36, Color(base_col.r, base_col.g, base_col.b, 0.48 * fade), 2.2)

	var blade_count := 4
	for b in range(blade_count):
		var start_ang := _anim_time * 9.0 + (TAU / float(blade_count)) * float(b)
		var pts := PackedVector2Array()
		for s in range(10):
			var t := float(s) / 9.0
			var r := lerpf(16.0, vortex_radius * 0.92, t)
			var ang := start_ang + t * 2.2
			pts.append(Vector2.from_angle(ang) * r)
		draw_polyline(pts, Color(base_col.r, base_col.g, base_col.b, 0.85 * fade), 2.8)
