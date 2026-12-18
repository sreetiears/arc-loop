class_name WindField
extends Node2D
## 移动风场实体：推进 320px 后驻留聚怪，吸附草种子/火球，按 火>水>雷>冰 优先级染色并触发无 ICD 扩散。

const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const INFUSION_PRIORITY: Array[int] = [
	ElementalComponent.Element.PYRO,
	ElementalComponent.Element.HYDRO,
	ElementalComponent.Element.ELECTRO,
	ElementalComponent.Element.CRYO,
]

@export var travel_distance: float = 320.0
@export var travel_speed: float = 460.0
@export var linger_duration: float = 0.35
@export var vortex_radius: float = 135.0
@export var pull_strength: float = 440.0

var direction: Vector2 = Vector2.RIGHT
var infused_element: int = ElementalComponent.Element.NONE

var _traveled: float = 0.0
var _linger_timer: float = 0.0
var _is_lingering: bool = false
var _anim_time: float = 0.0
var _elapsed_time: float = 0.0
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
	_elapsed_time = 0.0
	infused_element = ElementalComponent.Element.NONE
	_swirled_enemies.clear()
	_hit_pylons.clear()
	queue_redraw()


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_elapsed_time += delta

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

	_process_vortex_interactions(delta)
	queue_redraw()


func _process_vortex_interactions(delta: float) -> void:
	var tree := get_tree()
	if tree == null:
		return

	var r_sq := vortex_radius * vortex_radius

	# 1. 牵引非木桩敌人并触发扩散/染色
	if EnemySpatialGrid != null:
		var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var cand_count: int = EnemySpatialGrid.query_radius_into(global_position, vortex_radius, query_buf)
		for i in range(cand_count):
			var enemy_node := query_buf[i]
			if enemy_node.global_position.distance_squared_to(global_position) > r_sq:
				continue

			var is_dummy_target := false
			var ec: ElementalComponent = null
			var hc: HealthComponent = null
			var enemy_base := enemy_node as BaseEnemy
			if enemy_base != null:
				if enemy_base._is_dying:
					continue
				is_dummy_target = enemy_base.is_dummy
				ec = enemy_base.elemental_comp
				hc = enemy_base.health_comp
			elif enemy_node is TestEnemy:
				var te := enemy_node as TestEnemy
				is_dummy_target = te.is_dummy
				ec = te.elemental_comp
				hc = te.health_comp
			else:
				is_dummy_target = bool(enemy_node.get("is_dummy"))
				ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
				hc = enemy_node.get_node_or_null("HealthComponent") as HealthComponent

			if not is_dummy_target:
				var delta_vec := global_position - enemy_node.global_position
				var dist := delta_vec.length()
				if dist > 14.0:
					enemy_node.global_position += (delta_vec / dist) * minf(dist - 12.0, pull_strength * delta)

			var eid := enemy_node.get_instance_id()
			var expire_at := float(_swirled_enemies.get(eid, -1.0))
			if _elapsed_time >= expire_at:
				_swirled_enemies[eid] = _elapsed_time + 0.30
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
						if hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
							hc.apply_elemental_damage(20.0, infused_element, false, true, false, false, false, "wind_infused")
		EnemySpatialGrid.release_query_buffer(query_buf)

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
	var changed := false
	if infused_element == ElementalComponent.Element.NONE:
		infused_element = candidate
		changed = true
	else:
		var cur_idx := INFUSION_PRIORITY.find(infused_element)
		if cur_idx == -1 or new_idx < cur_idx:
			if infused_element != candidate:
				infused_element = candidate
				changed = true
	if changed and VFXManager != null:
		VFXManager.spawn_burst_ring(
			global_position,
			18.0,
			vortex_radius * 1.15,
			ElementalComponent.get_element_color(infused_element),
			0.30,
			1.0,
			12,
			false
		)


func _draw() -> void:
	var base_col := (
		ElementalComponent.get_element_color(infused_element)
		if infused_element != ElementalComponent.Element.NONE
		else ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO)
	)
	var fade := clampf(_linger_timer / maxf(0.01, linger_duration), 0.0, 1.0) if _is_lingering else 1.0
	var hi_col := Color(0.95, 0.99, 1.0, 0.84 * fade)

	draw_circle(Vector2.ZERO, vortex_radius * 0.40, Color(base_col.r, base_col.g, base_col.b, 0.08 * fade))
	draw_arc(Vector2.ZERO, vortex_radius, 0.0, TAU, 36, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.34 * fade), 2.8, true)
	draw_arc(Vector2.ZERO, vortex_radius, 0.0, TAU, 36, Color(base_col.r, base_col.g, base_col.b, 0.42 * fade), 1.5, true)

	# 3 层错速螺旋风刃（内/中/外不同半径区间与角速度倍率），含深墨底衬 + 主色外刃 + 浅白高光细刃
	var layers := [
		{"r_min": 14.0, "r_max": vortex_radius * 0.44, "speed": 13.0, "blades": 2, "sweep": 2.35, "width": 2.2, "phase": 0.0, "alpha": 0.84},
		{"r_min": vortex_radius * 0.34, "r_max": vortex_radius * 0.72, "speed": 9.2, "blades": 3, "sweep": 2.05, "width": 2.6, "phase": 0.9, "alpha": 0.76},
		{"r_min": vortex_radius * 0.60, "r_max": vortex_radius * 0.94, "speed": 6.4, "blades": 3, "sweep": 1.80, "width": 2.8, "phase": 1.8, "alpha": 0.70},
	]
	for layer_data in layers:
		var r_min := float(layer_data["r_min"])
		var r_max := float(layer_data["r_max"])
		var speed := float(layer_data["speed"])
		var blade_count := int(layer_data["blades"])
		var sweep := float(layer_data["sweep"])
		var stroke := float(layer_data["width"])
		var phase := float(layer_data["phase"])
		var layer_alpha := float(layer_data["alpha"]) * fade

		var outer_col := Color(base_col.r, base_col.g, base_col.b, layer_alpha)
		var layer_ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, layer_alpha * 0.72)
		var layer_hi := Color(hi_col.r, hi_col.g, hi_col.b, layer_alpha * 0.92)

		for b in range(blade_count):
			var start_ang := _anim_time * speed + phase + (TAU / float(blade_count)) * float(b)
			var outer_pts := PackedVector2Array()
			var inner_pts := PackedVector2Array()
			for s in range(10):
				var t := float(s) / 9.0
				var r := lerpf(r_min, r_max, t)
				var ang := start_ang + t * sweep
				var dir_v := Vector2.from_angle(ang)
				outer_pts.append(dir_v * r)
				inner_pts.append(dir_v * maxf(8.0, r - 2.2))
			draw_polyline(outer_pts, layer_ink, stroke + 1.8, true)
			draw_polyline(outer_pts, outer_col, stroke, true)
			draw_polyline(inner_pts, layer_hi, maxf(1.0, stroke * 0.44), true)
