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
const _SWIRL_ARC_SEGMENTS: int = 10
const _SWIRL_LAYER_COUNT: int = 3
const _SWIRL_LAYER_R_MIN_FIXED: Array[float] = [14.0, 0.0, 0.0]
const _SWIRL_LAYER_R_MIN_SCALE: Array[float] = [0.0, 0.34, 0.60]
const _SWIRL_LAYER_R_MAX_SCALE: Array[float] = [0.44, 0.72, 0.94]
const _SWIRL_LAYER_SPEED: Array[float] = [13.0, 9.2, 6.4]
const _SWIRL_LAYER_BLADES: Array[int] = [2, 3, 3]
const _SWIRL_LAYER_SWEEP: Array[float] = [2.35, 2.05, 1.80]
const _SWIRL_LAYER_WIDTH: Array[float] = [2.2, 2.6, 2.8]
const _SWIRL_LAYER_PHASE: Array[float] = [0.0, 0.9, 1.8]
const _SWIRL_LAYER_ALPHA: Array[float] = [0.84, 0.76, 0.70]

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
var _ribbon_poly_scratch: PackedVector2Array = PackedVector2Array()
var _ribbon_loop_scratch: PackedVector2Array = PackedVector2Array()
var _inner_arc_scratch: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	_ribbon_poly_scratch.resize(_SWIRL_ARC_SEGMENTS * 2)
	_ribbon_loop_scratch.resize(_SWIRL_ARC_SEGMENTS * 2 + 1)
	_inner_arc_scratch.resize(_SWIRL_ARC_SEGMENTS)


func _ready() -> void:
	z_index = 12
	if has_meta("_pool_prewarming"):
		return
	add_to_group("wind_fields")


func reset_for_pool() -> void:
	if _base_vortex_radius >= 0.0:
		vortex_radius = _base_vortex_radius
	direction = Vector2.RIGHT
	travel_distance = 320.0
	infused_element = ElementalComponent.Element.NONE
	_traveled = 0.0
	_linger_timer = 0.0
	_is_lingering = false
	_anim_time = 0.0
	_elapsed_time = 0.0
	_swirled_enemies.clear()
	_hit_pylons.clear()
	rotation = 0.0
	scale = Vector2.ONE
	modulate = Color.WHITE
	queue_redraw()


func on_pool_acquire() -> void:
	reset_for_pool()
	if is_inside_tree() and not has_meta("_pool_prewarming"):
		add_to_group("wind_fields")


func on_pool_release() -> void:
	reset_for_pool()
	if is_in_group("wind_fields"):
		remove_from_group("wind_fields")


func _release_or_free() -> void:
	if has_meta("_pool_owner") and has_meta("_pool_key"):
		var pool := get_meta("_pool_owner") as ObjectPool
		if pool != null and is_instance_valid(pool):
			pool.release(str(get_meta("_pool_key")), self)
			return
	queue_free()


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
	if is_inside_tree() and not has_meta("_pool_prewarming"):
		add_to_group("wind_fields")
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
			if is_in_group("wind_fields"):
				remove_from_group("wind_fields")
			_release_or_free()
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

					var fast_res := ec.apply_element_fast(ElementalComponent.Element.ANEMO, 2.0, "wind_swirl", true, self)
					var res_infused := ElementalComponent.unpack_infused_element(fast_res)
					if res_infused != ElementalComponent.Element.NONE:
						_try_infuse_element(res_infused)
					elif infused_element != ElementalComponent.Element.NONE:
						ec.apply_element_fast(infused_element, 1.0, "wind_swirl", true, self)
						if hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
							hc.apply_elemental_damage(20.0, infused_element, false, true, false, false, false, "wind_infused")
		EnemySpatialGrid.release_query_buffer(query_buf)

	# 2. 吸附草种子
	if tree.get_node_count_in_group("dendro_cores") > 0:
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
	if tree.get_node_count_in_group("fireballs") > 0:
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
	if tree.get_node_count_in_group("pylons") > 0:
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
	if GameManager != null and GameManager.has_upgrade("wind_thunder_conduit") and tree.get_node_count_in_group("player") > 0:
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
		var inf_col := ElementalComponent.get_element_color(infused_element)
		var inf_core := ElementalComponent.get_element_core_color(infused_element)
		VFXManager.spawn_burst_ring(
			global_position,
			18.0,
			vortex_radius * 1.15,
			inf_col,
			0.30,
			1.0,
			12,
			false
		)
		VFXManager.spawn_shader_burst(
			global_position,
			3,
			vortex_radius * 1.15,
			inf_col,
			inf_core,
			0.36,
			12,
			0.84
		)


func _draw() -> void:
	var elem_id := infused_element if infused_element != ElementalComponent.Element.NONE else ElementalComponent.Element.ANEMO
	var base_col := ElementalComponent.get_element_color(elem_id)
	var hi_src := ElementalComponent.get_element_core_color(elem_id)
	var fade := clampf(_linger_timer / maxf(0.01, linger_duration), 0.0, 1.0) if _is_lingering else 1.0
	var hi_col := Color(hi_src.r, hi_src.g, hi_src.b, 0.92 * fade)

	# 中心真空暗核 + 旋涡吸力边界圈
	draw_circle(Vector2.ZERO, vortex_radius * 0.24, Color(0.06, 0.05, 0.09, 0.30 * fade))
	draw_circle(Vector2.ZERO, vortex_radius * 0.38, Color(base_col.r, base_col.g, base_col.b, 0.12 * fade))
	draw_arc(Vector2.ZERO, vortex_radius, 0.0, TAU, 36, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.36 * fade), 3.0, true)
	draw_arc(Vector2.ZERO, vortex_radius, 0.0, TAU, 36, Color(base_col.r, base_col.g, base_col.b, 0.46 * fade), 1.6, true)

	# 3 层错速锥度弯月多边形风带（头粗尾尖 + 深墨轮廓 + 亮白前缘）
	if _ribbon_poly_scratch.size() != _SWIRL_ARC_SEGMENTS * 2:
		_ribbon_poly_scratch.resize(_SWIRL_ARC_SEGMENTS * 2)
	if _ribbon_loop_scratch.size() != _SWIRL_ARC_SEGMENTS * 2 + 1:
		_ribbon_loop_scratch.resize(_SWIRL_ARC_SEGMENTS * 2 + 1)
	if _inner_arc_scratch.size() != _SWIRL_ARC_SEGMENTS:
		_inner_arc_scratch.resize(_SWIRL_ARC_SEGMENTS)

	for layer_idx in range(_SWIRL_LAYER_COUNT):
		var r_min_fixed := _SWIRL_LAYER_R_MIN_FIXED[layer_idx]
		var r_min := r_min_fixed if r_min_fixed > 0.0 else vortex_radius * _SWIRL_LAYER_R_MIN_SCALE[layer_idx]
		var r_max := vortex_radius * _SWIRL_LAYER_R_MAX_SCALE[layer_idx]
		var speed := _SWIRL_LAYER_SPEED[layer_idx]
		var blade_count := _SWIRL_LAYER_BLADES[layer_idx]
		var sweep := _SWIRL_LAYER_SWEEP[layer_idx]
		var max_hw := _SWIRL_LAYER_WIDTH[layer_idx] * 1.45
		var phase := _SWIRL_LAYER_PHASE[layer_idx]
		var layer_alpha := _SWIRL_LAYER_ALPHA[layer_idx] * fade

		var outer_col := Color(base_col.r, base_col.g, base_col.b, layer_alpha * 0.90)
		var layer_ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, layer_alpha * 0.80)
		var layer_hi := Color(hi_col.r, hi_col.g, hi_col.b, layer_alpha * 0.94)

		for b in range(blade_count):
			var start_ang := _anim_time * speed + phase + (TAU / float(blade_count)) * float(b)
			for s in range(_SWIRL_ARC_SEGMENTS):
				var t := float(s) / float(_SWIRL_ARC_SEGMENTS - 1)
				var r := lerpf(r_min, r_max, t)
				var ang := start_ang + t * sweep
				var hw := max_hw * sin(t * PI) * (0.45 + 0.55 * t)
				var dir_v := Vector2.from_angle(ang)
				var out_p := dir_v * (r + hw)
				var in_p := dir_v * maxf(6.0, r - hw)
				_ribbon_poly_scratch[s] = out_p
				_ribbon_poly_scratch[_SWIRL_ARC_SEGMENTS * 2 - 1 - s] = in_p
				_ribbon_loop_scratch[s] = out_p
				_ribbon_loop_scratch[_SWIRL_ARC_SEGMENTS * 2 - 1 - s] = in_p
				_inner_arc_scratch[s] = dir_v * (r + hw * 0.35)
			_ribbon_loop_scratch[_SWIRL_ARC_SEGMENTS * 2] = _ribbon_poly_scratch[0]
			draw_colored_polygon(_ribbon_poly_scratch, outer_col)
			draw_polyline(_ribbon_loop_scratch, layer_ink, 1.5, true)
			draw_polyline(_inner_arc_scratch, layer_hi, maxf(1.0, max_hw * 0.32), true)
