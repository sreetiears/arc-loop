class_name ElementalHazardZone
extends Node2D
## 场地元素危险域：支持火域（FIRE_FIELD）、导电水洼（WATER_PUDDLE）与染色龙卷风暴（TORNADO）。

const ZONE_FIRE_FIELD: String = "FIRE_FIELD"
const ZONE_WATER_PUDDLE: String = "WATER_PUDDLE"
const ZONE_TORNADO: String = "TORNADO"
const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const SHARD_SHAPE_FLAME: int = 4

const SWIRL_PRIORITY: Array[int] = [
	ElementalComponent.Element.PYRO,
	ElementalComponent.Element.HYDRO,
	ElementalComponent.Element.ELECTRO,
	ElementalComponent.Element.CRYO,
]
const _TORNADO_LAYER_SCALES: Array[float] = [0.35, 0.62, 0.90]
const _TORNADO_LAYER_SPEEDS: Array[float] = [6.2, 4.3, 2.8]
const _TORNADO_ARC_SEGS: int = 12

var zone_type: String = ZONE_FIRE_FIELD
var radius: float = 150.0
var duration: float = 4.0

var _elapsed: float = 0.0
var _tick_timer: float = 0.0
var _tick_interval: float = 0.5
var _infused_element: int = ElementalComponent.Element.NONE
var _prev_infused_element: int = ElementalComponent.Element.NONE
var _spark_timer: float = 0.0
var _arc_lines: Array[PackedVector2Array] = []
var _had_arc_lines: bool = false
var _ec_targets_buf: Array[Vector2] = []
var _shader_rect: ColorRect = null
var _tornado_ribbon_poly: PackedVector2Array = PackedVector2Array()
var _tornado_ribbon_loop: PackedVector2Array = PackedVector2Array()
var _tornado_core_pts: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	_tornado_ribbon_poly.resize((_TORNADO_ARC_SEGS + 1) * 2)
	_tornado_ribbon_loop.resize((_TORNADO_ARC_SEGS + 1) * 2 + 1)
	_tornado_core_pts.resize(_TORNADO_ARC_SEGS + 1)


func reset_for_pool() -> void:
	zone_type = ZONE_FIRE_FIELD
	radius = 150.0
	duration = 4.0
	_elapsed = 0.0
	_tick_timer = 0.0
	_tick_interval = 0.5
	_infused_element = ElementalComponent.Element.NONE
	_prev_infused_element = ElementalComponent.Element.NONE
	_spark_timer = 0.0
	_arc_lines.clear()
	_had_arc_lines = false
	_ec_targets_buf.clear()
	z_index = 4
	rotation = 0.0
	scale = Vector2.ONE
	modulate = Color.WHITE
	if _shader_rect != null and is_instance_valid(_shader_rect):
		_shader_rect.visible = false
		_shader_rect.modulate.a = 1.0
	queue_redraw()


func on_pool_acquire() -> void:
	reset_for_pool()
	if is_inside_tree() and not has_meta("_pool_prewarming"):
		add_to_group("hazard_zones")


func on_pool_release() -> void:
	reset_for_pool()
	if is_in_group("hazard_zones"):
		remove_from_group("hazard_zones")


func _release_or_free() -> void:
	if has_meta("_pool_owner") and has_meta("_pool_key"):
		var pool := get_meta("_pool_owner") as ObjectPool
		if pool != null and is_instance_valid(pool):
			pool.release(str(get_meta("_pool_key")), self)
			return
	queue_free()


func setup(p_zone_type: String, p_radius: float, p_duration: float) -> void:
	zone_type = p_zone_type
	radius = maxf(24.0, p_radius)
	duration = maxf(0.25, p_duration)
	_elapsed = 0.0
	_spark_timer = 0.0
	_infused_element = ElementalComponent.Element.NONE
	_prev_infused_element = ElementalComponent.Element.NONE
	_arc_lines.clear()
	_had_arc_lines = false
	_ec_targets_buf.clear()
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
	if is_inside_tree() and not has_meta("_pool_prewarming"):
		add_to_group("hazard_zones")
	_sync_zone_visuals()
	queue_redraw()


func _ready() -> void:
	if has_meta("_pool_prewarming"):
		return
	add_to_group("hazard_zones")
	_sync_zone_visuals()
	_execute_tick()


func _sync_zone_visuals() -> void:
	z_index = 12 if zone_type == ZONE_TORNADO else 4

	if zone_type == ZONE_TORNADO:
		if _shader_rect != null and is_instance_valid(_shader_rect):
			_shader_rect.visible = false
		return

	if _shader_rect == null or not is_instance_valid(_shader_rect):
		_shader_rect = ColorRect.new()
		_shader_rect.name = "HazardShaderRect"
		add_child(_shader_rect)

	_shader_rect.position = -Vector2(radius, radius)
	_shader_rect.size = Vector2(radius * 2.0, radius * 2.0)
	_shader_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shader_rect.focus_mode = Control.FOCUS_NONE
	_shader_rect.show_behind_parent = true
	_shader_rect.visible = true
	_shader_rect.modulate.a = 1.0

	var mat := _shader_rect.material as ShaderMaterial
	if mat == null:
		mat = ShaderMaterial.new()
		_shader_rect.material = mat
	if VFXManager != null:
		var sh: Shader = VFXManager.get_hazard_zone_shader()
		if sh != null and mat.shader != sh:
			mat.shader = sh
		var noise_tex: NoiseTexture2D = VFXManager.get_shared_noise_texture(0)
		if noise_tex != null:
			mat.set_shader_parameter("noise_tex", noise_tex)

	if zone_type == ZONE_FIRE_FIELD:
		mat.set_shader_parameter("zone_mode", 0)
		mat.set_shader_parameter("primary_color", Color(1.0, 0.32, 0.14, 1.0))
		mat.set_shader_parameter("secondary_color", Color(1.0, 0.88, 0.42, 1.0))
	else:
		mat.set_shader_parameter("zone_mode", 1)
		mat.set_shader_parameter("primary_color", Color(0.14, 0.46, 0.98, 1.0))
		mat.set_shader_parameter("secondary_color", Color(0.84, 0.96, 1.0, 1.0))
	mat.set_shader_parameter("alpha_scale", 1.0)


func _get_fade() -> float:
	var remain := clampf(1.0 - (_elapsed / maxf(0.01, duration)), 0.0, 1.0)
	return clampf(minf(_elapsed / 0.15, remain / 0.25), 0.0, 1.0)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return

	_elapsed += delta
	if _elapsed >= duration:
		if is_in_group("hazard_zones"):
			remove_from_group("hazard_zones")
		_release_or_free()
		return

	var shader_visible := _shader_rect != null and is_instance_valid(_shader_rect) and _shader_rect.visible
	if shader_visible:
		_shader_rect.modulate.a = _get_fade()

	if zone_type == ZONE_FIRE_FIELD:
		_spark_timer += delta
		if _spark_timer >= 0.18:
			_spark_timer -= 0.18
			if is_inside_tree() and VFXManager != null:
				var spark_count := 1 if randf() < 0.55 else 2
				for _i in range(spark_count):
					var ang := randf_range(0.0, TAU)
					var dist := sqrt(randf()) * (radius * 0.82)
					var s_pos := global_position + Vector2.from_angle(ang) * dist
					var s_vel := Vector2(randf_range(-18.0, 18.0), -randf_range(46.0, 88.0))
					var s_col := Color(1.0, 0.56, 0.18, 0.92) if randf() < 0.5 else Color(1.0, 0.82, 0.30, 0.92)
					VFXManager.spawn_shard(s_pos, s_vel, randf_range(3.2, 4.8), s_col, randf_range(0.28, 0.42), SHARD_SHAPE_FLAME, 3.2, 0.0, 7)
	elif zone_type == ZONE_TORNADO:
		_pull_tornado_targets(delta)
		_check_tornado_infusion_burst()
		_spark_timer += delta
		if _spark_timer >= 0.20:
			_spark_timer -= 0.20
			_spawn_tornado_debris_particle()

	_tick_timer += delta
	while _tick_timer >= _tick_interval:
		_tick_timer -= _tick_interval
		_execute_tick()

	if zone_type == ZONE_FIRE_FIELD:
		if not shader_visible:
			queue_redraw()
	elif zone_type == ZONE_WATER_PUDDLE:
		if not shader_visible:
			queue_redraw()
		elif not _arc_lines.is_empty():
			_had_arc_lines = true
			queue_redraw()
		elif _had_arc_lines:
			_had_arc_lines = false
			queue_redraw()
	else:
		queue_redraw()


func _pull_tornado_targets(delta: float) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var r_sq := radius * radius

	if EnemySpatialGrid != null:
		var pull_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var pull_count: int = EnemySpatialGrid.query_radius_into(global_position, radius, pull_buf)
		for i in range(pull_count):
			var enemy := pull_buf[i]
			var is_dummy_target := false
			var enemy_base := enemy as BaseEnemy
			if enemy_base != null:
				if enemy_base._is_dying:
					continue
				is_dummy_target = enemy_base.is_dummy
			elif enemy is TestEnemy:
				is_dummy_target = (enemy as TestEnemy).is_dummy
			else:
				is_dummy_target = bool(enemy.get("is_dummy"))
			if is_dummy_target:
				continue
			var d_sq := enemy.global_position.distance_squared_to(global_position)
			if d_sq > r_sq or d_sq <= 484.0:
				continue
			enemy.global_position = enemy.global_position.move_toward(global_position, 195.0 * delta)
		EnemySpatialGrid.release_query_buffer(pull_buf)

	if tree.get_node_count_in_group("dendro_cores") > 0:
		for node in tree.get_nodes_in_group("dendro_cores"):
			if node == null or not is_instance_valid(node) or not (node is Node2D):
				continue
			var core := node as Node2D
			if core.global_position.distance_squared_to(global_position) <= r_sq and core.has_method("apply_pull"):
				core.call("apply_pull", global_position, 240.0, delta)

	if tree.get_node_count_in_group("fireballs") > 0:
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
			if EnemySpatialGrid != null:
				var fire_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
				var fire_count: int = EnemySpatialGrid.query_radius_into(global_position, radius, fire_buf)
				for i in range(fire_count):
					var enemy := fire_buf[i]
					if enemy.global_position.distance_squared_to(global_position) > r_sq:
						continue
					var ec: ElementalComponent = null
					var hc: HealthComponent = null
					var enemy_base := enemy as BaseEnemy
					if enemy_base != null:
						if enemy_base._is_dying:
							continue
						ec = enemy_base.elemental_comp
						hc = enemy_base.health_comp
					elif enemy is TestEnemy:
						var te := enemy as TestEnemy
						ec = te.elemental_comp
						hc = te.health_comp
					else:
						ec = enemy.get_node_or_null("ElementalComponent") as ElementalComponent
						hc = enemy.get_node_or_null("HealthComponent") as HealthComponent

					if ec != null:
						ec.apply_element_fast(
							ElementalComponent.Element.PYRO,
							ElementalComponent.GAUGE_WEAK,
							"pylon_pulse",
							true,
							self
						)
					if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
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
				EnemySpatialGrid.release_query_buffer(fire_buf)

		ZONE_WATER_PUDDLE:
			_ec_targets_buf.clear()
			var ec_tick_fired := false
			if EnemySpatialGrid != null:
				var water_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
				var water_count: int = EnemySpatialGrid.query_radius_into(global_position, radius, water_buf)
				for i in range(water_count):
					var enemy := water_buf[i]
					if enemy.global_position.distance_squared_to(global_position) > r_sq:
						continue
					var ec: ElementalComponent = null
					var enemy_base := enemy as BaseEnemy
					if enemy_base != null:
						if enemy_base._is_dying:
							continue
						ec = enemy_base.elemental_comp
					elif enemy is TestEnemy:
						ec = (enemy as TestEnemy).elemental_comp
					else:
						ec = enemy.get_node_or_null("ElementalComponent") as ElementalComponent

					if ec != null:
						ec.apply_element_fast(
							ElementalComponent.Element.HYDRO,
							ElementalComponent.GAUGE_WEAK,
							"pylon_pulse",
							true,
							self
						)
						if ec.has_aura(ElementalComponent.Element.HYDRO) and ec.has_aura(ElementalComponent.Element.ELECTRO):
							_ec_targets_buf.append(enemy.global_position)
							if ec.can_trigger_immediate_ec():
								ec_tick_fired = true
								ReactionResolver.process_electro_charged_tick(enemy, ec)
				EnemySpatialGrid.release_query_buffer(water_buf)
			for t_pos in _ec_targets_buf:
				var local_end := to_local(t_pos)
				var seg_dir := local_end.normalized() if local_end.length_squared() > 0.01 else Vector2.RIGHT
				var perp := Vector2(-seg_dir.y, seg_dir.x)
				var p1 := local_end * 0.33 + perp * randf_range(-14.0, 14.0)
				var p2 := local_end * 0.67 + perp * randf_range(-14.0, 14.0)
				_arc_lines.append(PackedVector2Array([Vector2.ZERO, p1, p2, local_end]))
			if ec_tick_fired and not _ec_targets_buf.is_empty() and is_inside_tree() and VFXManager != null and VFXManager.can_spawn_fractal_arc():
				var arc_origin := _ec_targets_buf[0]
				var ang := randf_range(0.0, TAU)
				var p_from := arc_origin + Vector2.from_angle(ang) * randf_range(6.0, 16.0)
				var p_to := arc_origin + Vector2.from_angle(ang + randf_range(0.8, 2.2)) * randf_range(22.0, 44.0)
				VFXManager.spawn_fractal_arc(p_from, p_to, Color(0.74, 0.52, 1.0, 0.94), 0.14, 1.8, 9.0, 7)

		ZONE_TORNADO:
			_refresh_tornado_infusion(tree, r_sq)
			var swirl_r := minf(radius, 220.0)
			var swirl_r_sq := swirl_r * swirl_r
			var swirled_any := false
			if EnemySpatialGrid != null:
				var tornado_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
				var tornado_count: int = EnemySpatialGrid.query_radius_into(global_position, swirl_r, tornado_buf)
				for i in range(tornado_count):
					var enemy := tornado_buf[i]
					if enemy.global_position.distance_squared_to(global_position) > swirl_r_sq:
						continue
					var ec: ElementalComponent = null
					var enemy_base := enemy as BaseEnemy
					if enemy_base != null:
						if enemy_base._is_dying:
							continue
						ec = enemy_base.elemental_comp
					elif enemy is TestEnemy:
						ec = (enemy as TestEnemy).elemental_comp
					else:
						ec = enemy.get_node_or_null("ElementalComponent") as ElementalComponent

					if ec != null:
						var fast_res := ec.apply_element_fast(
							ElementalComponent.Element.ANEMO,
							ElementalComponent.GAUGE_WEAK,
							"wind_swirl",
							true,
							self
						)
						if fast_res >= 0:
							swirled_any = true
							var inf := ElementalComponent.unpack_infused_element(fast_res)
							if inf != ElementalComponent.Element.NONE:
								_infused_element = _pick_higher_priority(_infused_element, inf)
				EnemySpatialGrid.release_query_buffer(tornado_buf)
			if not swirled_any and _infused_element != ElementalComponent.Element.NONE:
				ReactionResolver.trigger_swirl_at_point(global_position, _infused_element, 160.0, 24.0, null)
			_check_tornado_infusion_burst()


func _refresh_tornado_infusion(tree: SceneTree, r_sq: float) -> void:
	var present_mask: int = 0
	var pyro_bit := 1 << ElementalComponent.Element.PYRO

	if EnemySpatialGrid != null:
		var found_pyro := false
		var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var cand_count: int = EnemySpatialGrid.query_radius_into(global_position, radius, query_buf)
		for i in range(cand_count):
			var enemy := query_buf[i]
			var ec: ElementalComponent = null
			var enemy_base := enemy as BaseEnemy
			if enemy_base != null:
				if enemy_base._is_dying:
					continue
				ec = enemy_base.elemental_comp
			elif enemy is TestEnemy:
				ec = (enemy as TestEnemy).elemental_comp
			else:
				ec = enemy.get_node_or_null("ElementalComponent") as ElementalComponent

			if ec != null:
				present_mask |= ec.get_aura_mask()
				if (present_mask & pyro_bit) != 0:
					_infused_element = _pick_higher_priority(_infused_element, ElementalComponent.Element.PYRO)
					found_pyro = true
					break
		EnemySpatialGrid.release_query_buffer(query_buf)
		if found_pyro:
			return

	if tree.get_node_count_in_group("pylons") > 0:
		for p_node in tree.get_nodes_in_group("pylons"):
			var pylon := p_node as Node2D
			if pylon == null or not is_instance_valid(pylon):
				continue
			if pylon.global_position.distance_squared_to(global_position) > r_sq:
				continue
			var p_elem := (pylon as ElementalPylon).element if pylon is ElementalPylon else int(pylon.get("element"))
			if p_elem > ElementalComponent.Element.NONE and p_elem < ElementalComponent.ELEMENT_COUNT:
				present_mask |= (1 << p_elem)
				if p_elem == ElementalComponent.Element.PYRO:
					_infused_element = _pick_higher_priority(_infused_element, ElementalComponent.Element.PYRO)
					return

	for elem in SWIRL_PRIORITY:
		if (present_mask & (1 << elem)) != 0:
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


func _check_tornado_infusion_burst() -> void:
	if _infused_element != ElementalComponent.Element.NONE and _infused_element != _prev_infused_element:
		_prev_infused_element = _infused_element
		if is_inside_tree() and VFXManager != null:
			var inf_col := ElementalComponent.get_element_color(_infused_element)
			var inf_core := ElementalComponent.get_element_core_color(_infused_element)
			VFXManager.spawn_burst_ring(
				global_position,
				radius * 0.25,
				radius * 1.05,
				inf_col,
				0.34,
				1.0,
				12,
				false
			)
			VFXManager.spawn_shader_burst(
				global_position,
				3,
				minf(radius * 0.85, 240.0),
				inf_col,
				inf_core,
				0.42,
				12,
				0.82
			)


func _spawn_tornado_debris_particle() -> void:
	if not is_inside_tree() or VFXManager == null:
		return
	var ang := randf_range(0.0, TAU)
	var dist := randf_range(radius * 0.25, radius * 0.85)
	var pos := global_position + Vector2.from_angle(ang) * dist
	var tangent := Vector2(-sin(ang), cos(ang)) * randf_range(125.0, 215.0)
	var elem := _infused_element if _infused_element != ElementalComponent.Element.NONE else ElementalComponent.Element.ANEMO
	var col := ElementalComponent.get_element_color(elem)
	var shape_k := 7 # CRESCENT
	match elem:
		ElementalComponent.Element.PYRO:
			shape_k = 4 # FLAME
		ElementalComponent.Element.CRYO:
			shape_k = 3 # CRYSTAL
		ElementalComponent.Element.HYDRO:
			shape_k = 5 # DROPLET
		ElementalComponent.Element.ELECTRO:
			shape_k = 1 # SPARK
		_:
			shape_k = 7 # CRESCENT
	VFXManager.spawn_shard(pos, tangent, randf_range(3.8, 5.8), col, 0.30, shape_k, 3.2, randf_range(-9.0, 9.0), 12)


func _draw() -> void:
	var fade := _get_fade()

	match zone_type:
		ZONE_FIRE_FIELD:
			if _shader_rect == null or not is_instance_valid(_shader_rect) or not _shader_rect.visible:
				draw_circle(Vector2.ZERO, radius, Color(0.95, 0.32, 0.14, 0.10 * fade))
				draw_arc(Vector2.ZERO, radius, 0.0, TAU, 44, Color(1.0, 0.44, 0.20, 0.55 * fade), 2.0, true)

		ZONE_WATER_PUDDLE:
			if _shader_rect == null or not is_instance_valid(_shader_rect) or not _shader_rect.visible:
				draw_circle(Vector2.ZERO, radius, Color(0.18, 0.56, 0.95, 0.11 * fade))
				draw_arc(Vector2.ZERO, radius, 0.0, TAU, 44, Color(0.28, 0.72, 1.0, 0.55 * fade), 1.8, true)
			for i in range(mini(4, _arc_lines.size())):
				var pts := _arc_lines[i]
				draw_polyline(pts, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.78 * fade), 4.0, true)
				draw_polyline(pts, Color(0.70, 0.44, 1.0, 0.94 * fade), 2.3, true)
				draw_polyline(pts, Color(0.95, 0.92, 1.0, 0.96 * fade), 1.0, true)

		ZONE_TORNADO:
			var elem_id := _infused_element if _infused_element != ElementalComponent.Element.NONE else ElementalComponent.Element.ANEMO
			var tint := ElementalComponent.get_element_color(elem_id)
			var light_tint := ElementalComponent.get_element_core_color(elem_id)
			# 中心低气压暗核 + 边界吸风虚环
			draw_circle(Vector2.ZERO, radius * 0.24, Color(0.06, 0.05, 0.09, 0.34 * fade))
			draw_circle(Vector2.ZERO, radius * 0.14, Color(tint.r, tint.g, tint.b, 0.22 * fade))
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.28 * fade), 2.8, true)
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(tint.r, tint.g, tint.b, 0.32 * fade), 1.4, true)

			var pt_n := _TORNADO_ARC_SEGS + 1
			if _tornado_ribbon_poly.size() != pt_n * 2:
				_tornado_ribbon_poly.resize(pt_n * 2)
			if _tornado_ribbon_loop.size() != pt_n * 2 + 1:
				_tornado_ribbon_loop.resize(pt_n * 2 + 1)
			if _tornado_core_pts.size() != pt_n:
				_tornado_core_pts.resize(pt_n)

			# 3 层锥度弯月多边形风带（头粗尾尖 + 深墨轮廓 + 亮白前缘高光）
			for layer_idx in range(3):
				var base_r := radius * _TORNADO_LAYER_SCALES[layer_idx]
				var omega := _TORNADO_LAYER_SPEEDS[layer_idx]
				var base_ang := _elapsed * omega + float(layer_idx) * 2.094
				var layer_alpha := (0.82 - float(layer_idx) * 0.14) * fade
				var max_half_w := 5.8 - float(layer_idx) * 0.9
				var ink_col := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, layer_alpha * 0.85)
				var main_col := Color(tint.r, tint.g, tint.b, layer_alpha * 0.88)
				var core_col := Color(light_tint.r, light_tint.g, light_tint.b, layer_alpha * 0.92)

				for arm in range(2):
					var start_a := base_ang + float(arm) * PI
					for s in range(pt_n):
						var u := float(s) / float(_TORNADO_ARC_SEGS)
						var a := start_a + u * (PI * 0.92)
						var r_u := base_r * (0.88 + 0.18 * u)
						var half_w := max_half_w * sin(u * PI) * (0.45 + 0.55 * u)
						var dir_v := Vector2.from_angle(a)
						var outer_p := dir_v * (r_u + half_w)
						var inner_p := dir_v * maxf(6.0, r_u - half_w)
						_tornado_ribbon_poly[s] = outer_p
						_tornado_ribbon_poly[pt_n * 2 - 1 - s] = inner_p
						_tornado_ribbon_loop[s] = outer_p
						_tornado_ribbon_loop[pt_n * 2 - 1 - s] = inner_p
						_tornado_core_pts[s] = dir_v * (r_u + half_w * 0.35)
					_tornado_ribbon_loop[pt_n * 2] = _tornado_ribbon_poly[0]
					draw_colored_polygon(_tornado_ribbon_poly, main_col)
					draw_polyline(_tornado_ribbon_loop, ink_col, 1.6, true)
					draw_polyline(_tornado_core_pts, core_col, maxf(1.1, max_half_w * 0.34), true)
