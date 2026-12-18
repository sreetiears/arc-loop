class_name ArcRopeSystem
extends Node2D
## 底层雷绳引擎：固定间距判定点持续电击 + 距离衰减叠加 + 准闭合等周商圆度落雷。

@export_group("采样与线长")
@export var visual_sample_step: float = 18.0
@export var node_spacing: float = 40.0
@export var max_nodes: int = 30
@export var max_rope_length: float = 1200.0

@export_group("判定点电击")
@export var tick_interval: float = 0.20
@export var attack_radius: float = 130.0
@export var base_node_damage: float = 12.0
@export var soft_cap_nodes: int = 4

@export_group("准闭合与圆度判定")
@export var min_loop_arc_length: float = 240.0
@export var max_closure_gap: float = 90.0
@export var max_gap_arc_ratio: float = 0.20
@export var min_turning_deg: float = 250.0
@export var preview_turning_deg: float = 200.0
@export var preview_max_gap: float = 140.0
@export var min_loop_area: float = 800.0

var hold_mode: bool = true
var is_emitting: bool = false

var trail_points: Array[Vector2] = []
var arc_nodes: Array[Vector2] = []
var _visited_pylons: Array[ElementalPylon] = []

var _tick_timer: float = 0.0
var _overheat_timer: float = 0.0
var _conduit_timer: float = 0.0
var _conduit_bonus_nodes: int = 6
var _conduit_bonus_length: float = 240.0
var _preview_active: bool = false
var _preview_from: Vector2 = Vector2.ZERO
var _preview_to: Vector2 = Vector2.ZERO
var _last_turning_deg: float = 0.0
var _last_min_gap: float = -1.0
var _last_cut_pos: Vector2 = Vector2.ZERO
var _cut_fx_timer: float = 0.0

const MAX_LOCAL_ZAPS: int = 10
const HIT_NODE_PULSE_TTL: float = 0.14
const HIT_NODE_MATCH_RADIUS_SQ: float = 64.0
const MAX_HIT_NODE_PULSES: int = 64

# 细碎电弧视觉反馈：{ "from": Vector2, "to": Vector2, "ttl": float }
var _active_zaps: Array[Dictionary] = []
# 判定点命中膨胀反馈：{ "pos": Vector2, "ttl": float, "max_ttl": float }
var _node_hit_pulses: Array[Dictionary] = []

var _outer_line: Line2D
var _core_line: Line2D
var _rope_texture: ImageTexture
var _outer_mat: ShaderMaterial
var _core_mat: ShaderMaterial
var _cached_vfx_manager: Node
var _top_dists: PackedFloat64Array = PackedFloat64Array()
var _hit_pos_buf: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = 10

	var tex_img := Image.create(16, 4, false, Image.FORMAT_RGBA8)
	tex_img.fill(Color.WHITE)
	_rope_texture = ImageTexture.create_from_image(tex_img)

	var rope_shader: Shader = null
	if ResourceLoader.exists("res://shaders/arc_rope.gdshader"):
		rope_shader = load("res://shaders/arc_rope.gdshader") as Shader

	_outer_line = Line2D.new()
	_outer_line.width = 6.5
	_outer_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_outer_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_outer_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_outer_line.default_color = Color(0.28, 0.62, 0.92, 0.16)
	_outer_line.texture = _rope_texture
	_outer_line.texture_mode = Line2D.LINE_TEXTURE_TILE
	_outer_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if rope_shader != null:
		_outer_mat = ShaderMaterial.new()
		_outer_mat.shader = rope_shader
		_outer_mat.set_shader_parameter("is_core", 0.0)
		_outer_mat.set_shader_parameter("flow_speed", 3.8)
		_outer_mat.set_shader_parameter("pulse_freq", 0.14)
		_outer_mat.set_shader_parameter("jitter_amp", 0.10)
		_outer_mat.set_shader_parameter("conduit_boost", 0.0)
		_outer_line.material = _outer_mat
	add_child(_outer_line)

	_core_line = Line2D.new()
	_core_line.width = 2.5
	_core_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_core_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_core_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_core_line.default_color = Color(0.55, 0.88, 1.0, 0.96)
	_core_line.texture = _rope_texture
	_core_line.texture_mode = Line2D.LINE_TEXTURE_TILE
	_core_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if rope_shader != null:
		_core_mat = ShaderMaterial.new()
		_core_mat.shader = rope_shader
		_core_mat.set_shader_parameter("is_core", 1.0)
		_core_mat.set_shader_parameter("flow_speed", 4.2)
		_core_mat.set_shader_parameter("pulse_freq", 0.14)
		_core_mat.set_shader_parameter("jitter_amp", 0.08)
		_core_mat.set_shader_parameter("conduit_boost", 0.0)
		_core_line.material = _core_mat
	add_child(_core_line)

	_refresh_conduit_shader_params()

	if GameManager != null:
		hold_mode = GameManager.rope_hold_mode
	EventBus.rope_mode_changed.emit(hold_mode)


func _exit_tree() -> void:
	_active_zaps.clear()
	_node_hit_pulses.clear()
	_sync_vfx_fractal_budget(0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_rope_mode"):
		hold_mode = not hold_mode
		if GameManager != null:
			GameManager.set_rope_hold_mode(hold_mode)
		EventBus.rope_mode_changed.emit(hold_mode)
		if not hold_mode and not is_emitting and _overheat_timer <= 0.0:
			_start_rope()


func _physics_process(delta: float) -> void:
	var owner_player := get_parent() as Node2D
	if owner_player == null:
		return

	if _overheat_timer > 0.0:
		_overheat_timer = maxf(0.0, _overheat_timer - delta)
	if _cut_fx_timer > 0.0:
		_cut_fx_timer = maxf(0.0, _cut_fx_timer - delta)
	if _conduit_timer > 0.0:
		_conduit_timer = maxf(0.0, _conduit_timer - delta)

	# 先衰减既有电弧与命中脉冲寿命，确保本帧 _process_node_tick() 新生成的特效必能存活至 _draw()
	var zaps_changed := false
	for i in range(_active_zaps.size() - 1, -1, -1):
		_active_zaps[i]["ttl"] = float(_active_zaps[i]["ttl"]) - delta
		if float(_active_zaps[i]["ttl"]) <= 0.0:
			_active_zaps.remove_at(i)
			zaps_changed = true
	if zaps_changed:
		_sync_vfx_fractal_budget()

	for i in range(_node_hit_pulses.size() - 1, -1, -1):
		_node_hit_pulses[i]["ttl"] = float(_node_hit_pulses[i]["ttl"]) - delta
		if float(_node_hit_pulses[i]["ttl"]) <= 0.0:
			_node_hit_pulses.remove_at(i)

	if _overheat_timer > 0.0:
		if is_emitting:
			clear_rope()
	elif hold_mode:
		var want_emit := Input.is_action_pressed("rope_hold")
		if want_emit and not is_emitting:
			_start_rope()
		elif not want_emit and is_emitting:
			clear_rope()
	else:
		if not is_emitting:
			_start_rope()

	if is_emitting:
		_update_trail_with_player(owner_player.global_position)
		_tick_timer += delta
		if _tick_timer >= tick_interval:
			_tick_timer -= tick_interval
			_process_node_tick()

	_refresh_conduit_shader_params()
	queue_redraw()


func is_overheated() -> bool:
	return _overheat_timer > 0.0


func get_overheat_remaining() -> float:
	return _overheat_timer


func is_rope_active() -> bool:
	return is_emitting and arc_nodes.size() >= 2


func activate_thunder_conduit(duration: float = 4.0) -> void:
	_conduit_timer = maxf(_conduit_timer, duration)
	if _outer_line != null:
		_outer_line.default_color = Color(0.38, 0.78, 0.96, 0.24)
	_refresh_conduit_shader_params()
	_emit_rope_debug()


func get_effective_max_nodes() -> int:
	var n := max_nodes
	if GameManager != null and GameManager.has_upgrade("rope_superconduct_extend"):
		n = roundi(float(n) * 1.35)
	if _conduit_timer > 0.0:
		n += _conduit_bonus_nodes
	return maxi(4, n)


func get_effective_max_rope_length() -> float:
	var l := max_rope_length
	if GameManager != null and GameManager.has_upgrade("rope_superconduct_extend"):
		l *= 1.35
	if _conduit_timer > 0.0:
		l += _conduit_bonus_length
	return l


func get_effective_node_spacing() -> float:
	var s := node_spacing
	if GameManager != null and GameManager.has_upgrade("rope_superconduct_extend"):
		s *= 0.85
	return maxf(10.0, s)


func get_effective_max_closure_gap() -> float:
	var g := max_closure_gap
	if GameManager != null and GameManager.has_upgrade("rope_high_voltage"):
		g *= 1.30
	return g


func get_effective_max_gap_arc_ratio() -> float:
	if GameManager != null and GameManager.has_upgrade("rope_high_voltage"):
		return 0.25
	return max_gap_arc_ratio


func cut_rope(overheat_duration: float = 1.0) -> void:
	var cut_pos := Vector2.ZERO
	if not arc_nodes.is_empty():
		cut_pos = arc_nodes[arc_nodes.size() / 2]
	elif get_parent() is Node2D:
		cut_pos = (get_parent() as Node2D).global_position
	_last_cut_pos = cut_pos
	_cut_fx_timer = 0.45
	_overheat_timer = maxf(_overheat_timer, overheat_duration)
	clear_rope()
	EventBus.rope_cut.emit(cut_pos, overheat_duration)
	EventBus.camera_shake_requested.emit(6.5, 0.16)
	queue_redraw()


func _start_rope() -> void:
	if _overheat_timer > 0.0:
		return
	var owner_player := get_parent() as Node2D
	if owner_player == null:
		return
	is_emitting = true
	_tick_timer = 0.0
	trail_points.clear()
	_visited_pylons.clear()
	trail_points.append(owner_player.global_position)
	_check_pylon_magnetic_snap(owner_player.global_position)
	_rebuild_arc_nodes()
	_sync_visual_lines()
	_emit_rope_debug()


func clear_rope() -> void:
	is_emitting = false
	trail_points.clear()
	arc_nodes.clear()
	_visited_pylons.clear()
	_active_zaps.clear()
	_node_hit_pulses.clear()
	_sync_vfx_fractal_budget(0)
	_preview_active = false
	_last_turning_deg = 0.0
	_last_min_gap = -1.0
	_sync_visual_lines()
	_emit_rope_debug()


func _update_trail_with_player(player_pos: Vector2) -> void:
	if trail_points.is_empty():
		trail_points.append(player_pos)
		_check_pylon_magnetic_snap(player_pos)
		_rebuild_arc_nodes()
		_sync_visual_lines()
		return

	_check_pylon_magnetic_snap(player_pos)

	var dist_from_last := trail_points[trail_points.size() - 1].distance_to(player_pos)
	if dist_from_last < visual_sample_step:
		_sync_visual_lines(player_pos)
		return

	trail_points.append(player_pos)
	_trim_excess_rope_length()
	_rebuild_arc_nodes()
	_sync_visual_lines()

	if _check_and_trigger_closure():
		return

	_emit_rope_debug()


func _trim_excess_rope_length() -> void:
	var eff_max_len := get_effective_max_rope_length()
	var total_len := _compute_polyline_length(trail_points, 0, trail_points.size() - 1)
	while total_len > eff_max_len and trail_points.size() > 2:
		var seg_len := trail_points[0].distance_to(trail_points[1])
		trail_points.remove_at(0)
		total_len -= seg_len


func _rebuild_arc_nodes() -> void:
	arc_nodes.clear()
	if trail_points.is_empty():
		return

	var eff_spacing := get_effective_node_spacing()
	var eff_max_nodes := get_effective_max_nodes()
	arc_nodes.append(trail_points[0])
	var accumulated := 0.0
	for i in range(trail_points.size() - 1):
		var a := trail_points[i]
		var b := trail_points[i + 1]
		var seg_len := a.distance_to(b)
		if seg_len <= 0.001:
			continue
		var dir := (b - a) / seg_len
		var offset := 0.0
		while accumulated + (seg_len - offset) >= eff_spacing:
			var step_need := eff_spacing - accumulated
			offset += step_need
			arc_nodes.append(a + dir * offset)
			accumulated = 0.0
			if arc_nodes.size() >= eff_max_nodes:
				arc_nodes.remove_at(0)
		accumulated += (seg_len - offset)


func _process_node_tick() -> void:
	if arc_nodes.is_empty() or not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return

	var use_grid := EnemySpatialGrid != null
	var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if use_grid else ([] as Array[Node2D])
	var enemies: Array = query_buf if use_grid else tree.get_nodes_in_group("enemies")
	var enemy_count: int = 0
	if use_grid:
		var first_pos: Vector2 = arc_nodes[0]
		var min_x: float = first_pos.x
		var max_x: float = first_pos.x
		var min_y: float = first_pos.y
		var max_y: float = first_pos.y
		for i in range(1, arc_nodes.size()):
			var p: Vector2 = arc_nodes[i]
			if p.x < min_x:
				min_x = p.x
			elif p.x > max_x:
				max_x = p.x
			if p.y < min_y:
				min_y = p.y
			elif p.y > max_y:
				max_y = p.y
		var pad: float = maxf(0.0, attack_radius)
		var query_rect := Rect2(min_x - pad, min_y - pad, (max_x - min_x) + pad * 2.0, (max_y - min_y) + pad * 2.0)
		enemy_count = EnemySpatialGrid.query_aabb_into(query_rect, query_buf)
	else:
		enemy_count = enemies.size()

	var r_sq := attack_radius * attack_radius
	var cap := maxi(0, soft_cap_nodes)
	if cap > _top_dists.size():
		_top_dists.resize(cap)

	for enemy_idx in range(enemy_count):
		var enemy := enemies[enemy_idx] as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		var enemy_base := enemy as BaseEnemy
		var enemy_test: TestEnemy = null
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
		else:
			enemy_test = enemy as TestEnemy
			if enemy_test == null and enemy.get("_is_dying") == true:
				continue

		var enemy_pos := enemy.global_position
		var hit_count := 0
		var top_count := 0
		var extra_raw := 0.0
		var closest_pos := Vector2.ZERO
		var closest_d_sq := INF

		for arc_pos in arc_nodes:
			var d_sq := enemy_pos.distance_squared_to(arc_pos)
			if d_sq < r_sq:
				if hit_count >= _hit_pos_buf.size():
					_hit_pos_buf.resize(maxi(16, maxi(_hit_pos_buf.size() * 2, arc_nodes.size())))
				_hit_pos_buf[hit_count] = arc_pos
				hit_count += 1

				if d_sq < closest_d_sq:
					closest_d_sq = d_sq
					closest_pos = arc_pos

				var d := sqrt(d_sq)
				if cap <= 0:
					var falloff := maxf(0.0, 1.0 - pow(d / attack_radius, 1.8))
					extra_raw += base_node_damage * falloff * 0.5
				elif top_count < cap:
					var ins := top_count
					while ins > 0 and d < _top_dists[ins - 1]:
						_top_dists[ins] = _top_dists[ins - 1]
						ins -= 1
					_top_dists[ins] = d
					top_count += 1
				elif d < _top_dists[cap - 1]:
					var evicted_d := _top_dists[cap - 1]
					var falloff_ev := maxf(0.0, 1.0 - pow(evicted_d / attack_radius, 1.8))
					extra_raw += base_node_damage * falloff_ev * 0.5
					var ins := cap - 1
					while ins > 0 and d < _top_dists[ins - 1]:
						_top_dists[ins] = _top_dists[ins - 1]
						ins -= 1
					_top_dists[ins] = d
				else:
					var falloff := maxf(0.0, 1.0 - pow(d / attack_radius, 1.8))
					extra_raw += base_node_damage * falloff * 0.5

		if hit_count == 0:
			continue

		# 距离越近优先级越高，超过软上限的节点按 50% 衰减
		var total_raw := extra_raw
		for idx in range(top_count):
			var d := _top_dists[idx]
			var falloff := maxf(0.0, 1.0 - pow(d / attack_radius, 1.8))
			total_raw += base_node_damage * falloff

		if total_raw > 0.1:
			if enemy_base != null:
				for i in range(hit_count):
					_record_hit_node_pulse(_hit_pos_buf[i], HIT_NODE_PULSE_TTL)
				enemy_base.apply_rope_tick(total_raw, hit_count)
				if not is_inside_tree():
					break
				EventBus.rope_tick_hit.emit(enemy_pos, hit_count)
			elif enemy_test != null:
				for i in range(hit_count):
					_record_hit_node_pulse(_hit_pos_buf[i], HIT_NODE_PULSE_TTL)
				enemy_test.apply_rope_tick(total_raw, hit_count)
				if not is_inside_tree():
					break
				EventBus.rope_tick_hit.emit(enemy_pos, hit_count)
			elif enemy.has_method("apply_rope_tick"):
				for i in range(hit_count):
					_record_hit_node_pulse(_hit_pos_buf[i], HIT_NODE_PULSE_TTL)
				enemy.call("apply_rope_tick", total_raw, hit_count)
				if not is_inside_tree():
					break
				EventBus.rope_tick_hit.emit(enemy_pos, hit_count)

		# 向最近 1 个判定点闪现细碎电弧反馈，受本地 <= 10 与 VFXManager <= 24 预算约束
		if _can_spawn_zap():
			_active_zaps.append({
				"from": closest_pos,
				"to": enemy_pos + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)),
				"ttl": 0.09,
			})
			_sync_vfx_fractal_budget()

	if use_grid:
		EnemySpatialGrid.release_query_buffer(query_buf)

	# 检查元素桩充能触发
	if not is_inside_tree():
		return
	tree = get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("pylons"):
		var pylon := node as ElementalPylon
		if pylon == null or not is_instance_valid(pylon) or not pylon.is_inside_tree():
			continue
		var closest_pos := Vector2.ZERO
		var closest_d_sq := INF
		var pylon_r := maxf(attack_radius, pylon.interact_radius + 42.0)
		var pylon_r_sq := pylon_r * pylon_r
		for arc_pos in arc_nodes:
			var d_sq := pylon.global_position.distance_squared_to(arc_pos)
			if d_sq <= pylon_r_sq and d_sq < closest_d_sq:
				closest_d_sq = d_sq
				closest_pos = arc_pos
		if closest_d_sq < INF:
			var triggered := pylon.receive_electro_hit("arc_rope", false)
			if not is_inside_tree():
				return
			if triggered:
				_record_hit_node_pulse(closest_pos, HIT_NODE_PULSE_TTL)
				if _can_spawn_zap():
					_active_zaps.append({
						"from": closest_pos,
						"to": pylon.global_position,
						"ttl": 0.10,
					})
					_sync_vfx_fractal_budget()

	# 检查草种子超绽放引爆（80px）
	if not is_inside_tree():
		return
	tree = get_tree()
	if tree == null:
		return
	var core_r_sq := 80.0 * 80.0
	for node in tree.get_nodes_in_group("dendro_cores"):
		var seed_node := node as Node2D
		if seed_node == null or not is_instance_valid(seed_node):
			continue
		var closest_pos := Vector2.ZERO
		var hit_core := false
		for arc_pos in arc_nodes:
			if seed_node.global_position.distance_squared_to(arc_pos) <= core_r_sq:
				hit_core = true
				closest_pos = arc_pos
				break
		if hit_core:
			var grass_seed := seed_node as GrassSeed
			if grass_seed != null:
				_record_hit_node_pulse(closest_pos, HIT_NODE_PULSE_TTL)
				grass_seed.trigger_hyperbloom(false)
			elif seed_node.has_method("trigger_hyperbloom"):
				_record_hit_node_pulse(closest_pos, HIT_NODE_PULSE_TTL)
				seed_node.call("trigger_hyperbloom", false)
			else:
				continue
			if not is_inside_tree():
				return
			if _can_spawn_zap():
				_active_zaps.append({
					"from": closest_pos,
					"to": seed_node.global_position,
					"ttl": 0.09,
				})
				_sync_vfx_fractal_budget()


func _check_and_trigger_closure() -> bool:
	_preview_active = false
	var n := trail_points.size()
	if n < 5:
		_last_turning_deg = 0.0
		_last_min_gap = -1.0
		return false

	var tip_prev := trail_points[n - 2]
	var tip_curr := trail_points[n - 1]

	# 1. 优先检测严格自交（跳过最后 4 条相邻点段，避免共享端点误触发）
	for i in range(n - 4):
		var hit = Geometry2D.segment_intersects_segment(tip_prev, tip_curr, trail_points[i], trail_points[i + 1])
		if hit != null:
			var inter := hit as Vector2
			var strict_poly := PackedVector2Array()
			strict_poly.append(inter)
			for j in range(i + 1, n - 1):
				strict_poly.append(trail_points[j])

			var arc_len := _compute_polyline_length(trail_points, i + 1, n - 2) + inter.distance_to(trail_points[i + 1]) + trail_points[n - 2].distance_to(inter)
			var area := _calc_polygon_area(strict_poly)
			if arc_len >= min_loop_arc_length * 0.85 and area >= min_loop_area:
				_trigger_loop_with_polygon(strict_poly, 0.0, area)
				_reset_trail_after_closure(tip_curr)
				return true

	# 2. 准闭合检测：寻找最小回环历史点（跳过最近 4 个点）
	var best_idx := -1
	var min_gap := INF
	for i in range(n - 4):
		var gap := tip_curr.distance_to(trail_points[i])
		if gap < min_gap:
			min_gap = gap
			best_idx = i

	if best_idx < 0:
		return false

	var sub_arc_len := _compute_polyline_length(trail_points, best_idx, n - 1)
	var turning_deg := _compute_turning_angle_deg(trail_points, best_idx, n - 1)
	_last_turning_deg = turning_deg
	_last_min_gap = min_gap

	# 预测封口虚线提前视觉引导
	if turning_deg >= preview_turning_deg and min_gap <= preview_max_gap and sub_arc_len >= min_loop_arc_length * 0.8:
		_preview_active = true
		_preview_from = tip_curr
		_preview_to = trail_points[best_idx]

	# 准闭合三条件校验
	var eff_max_gap := get_effective_max_closure_gap()
	var eff_max_gap_ratio := get_effective_max_gap_arc_ratio()
	if min_gap <= eff_max_gap and sub_arc_len >= min_loop_arc_length:
		var gap_ratio := min_gap / sub_arc_len
		if gap_ratio <= eff_max_gap_ratio and turning_deg >= min_turning_deg:
			var quasi_poly := PackedVector2Array()
			for j in range(best_idx, n):
				quasi_poly.append(trail_points[j])
			var area := _calc_polygon_area(quasi_poly)
			if area >= min_loop_area:
				_trigger_loop_with_polygon(quasi_poly, min_gap, area)
				_reset_trail_after_closure(tip_curr)
				return true

	return false


func _trigger_loop_with_polygon(loop_poly: PackedVector2Array, gap_dist: float, area: float) -> void:
	var perimeter := _calc_closed_perimeter(loop_poly)
	if perimeter <= 1.0:
		return

	# 等周商圆度 Q = 4πA / P^2 ∈ (0, 1]
	var circularity := clampf((4.0 * PI * area) / (perimeter * perimeter), 0.0, 1.0)
	var closure_ratio := clampf(1.0 - (gap_dist / perimeter), 0.0, 1.0)
	var quality := circularity * closure_ratio

	var grade := "OK"
	var mult := 1.0
	var dur := 0.60
	var interval := 0.50

	if quality >= 0.85:
		grade = "PERFECT"
		mult = 2.0
		dur = 3.0
		interval = 0.35
		EventBus.hitstop_requested.emit(0.08, 0.06)
	elif quality >= 0.65:
		grade = "GREAT"
		mult = 1.4
		dur = 2.0
		interval = 0.50
		EventBus.hitstop_requested.emit(0.18, 0.04)

	var zone := LightningZone.new()
	zone.setup(loop_poly, quality, circularity, grade, mult, dur, interval)
	get_tree().current_scene.add_child(zone)

	# 多桩闭合大阵：收集圈内/边缘 48px 内或本次连过的桩体，>= 2 桩全员 +1 充能并释放混合元素反应波
	_prune_visited_pylons()
	var enclosed_pylons: Array[ElementalPylon] = []
	for p in _visited_pylons:
		if not enclosed_pylons.has(p):
			enclosed_pylons.append(p)
	for node in get_tree().get_nodes_in_group("pylons"):
		var pylon := node as ElementalPylon
		if pylon == null or not is_instance_valid(pylon) or pylon.is_queued_for_deletion():
			continue
		if enclosed_pylons.has(pylon):
			continue
		if _is_point_in_or_near_polygon(pylon.global_position, loop_poly, 48.0):
			enclosed_pylons.append(pylon)

	if enclosed_pylons.size() >= 2:
		for pylon in enclosed_pylons:
			pylon.add_charge(1)
		ReactionResolver.trigger_mixed_polygon_wave(loop_poly, enclosed_pylons)

	EventBus.loop_triggered.emit(loop_poly, quality, circularity, closure_ratio, grade, mult, dur)


func _reset_trail_after_closure(anchor_pos: Vector2) -> void:
	trail_points.clear()
	_visited_pylons.clear()
	_node_hit_pulses.clear()
	trail_points.append(anchor_pos)
	_preview_active = false
	_last_turning_deg = 0.0
	_last_min_gap = -1.0
	_rebuild_arc_nodes()
	_sync_visual_lines()
	_emit_rope_debug()


func _prune_visited_pylons() -> void:
	var kept: Array[ElementalPylon] = []
	for p in _visited_pylons:
		if is_instance_valid(p) and not p.is_queued_for_deletion():
			kept.append(p)
	_visited_pylons = kept


func _check_pylon_magnetic_snap(player_pos: Vector2) -> void:
	var tree := get_tree()
	if tree == null:
		return
	_prune_visited_pylons()

	var closest_pylon: ElementalPylon = null
	var closest_d_sq := INF
	for node in tree.get_nodes_in_group("pylons"):
		var pylon := node as ElementalPylon
		if pylon == null or not is_instance_valid(pylon) or pylon.is_queued_for_deletion():
			continue
		var snap_r := pylon.interact_radius
		var d_sq := player_pos.distance_squared_to(pylon.global_position)
		if d_sq <= snap_r * snap_r and d_sq < closest_d_sq:
			closest_d_sq = d_sq
			closest_pylon = pylon

	if closest_pylon == null:
		return
	if not _visited_pylons.is_empty() and _visited_pylons.back() == closest_pylon:
		return

	if not _visited_pylons.is_empty():
		PylonLinkManager.link_pylons(_visited_pylons.back(), closest_pylon)
	_visited_pylons.append(closest_pylon)


static func _is_point_in_or_near_polygon(point: Vector2, poly: PackedVector2Array, edge_tolerance: float) -> bool:
	if poly.size() < 3:
		return false
	if Geometry2D.is_point_in_polygon(point, poly):
		return true
	var tol_sq := edge_tolerance * edge_tolerance
	var count := poly.size()
	for i in range(count):
		var a := poly[i]
		var b := poly[(i + 1) % count]
		var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
		if point.distance_squared_to(closest) <= tol_sq:
			return true
	return false


func _sync_visual_lines(live_tip = null) -> void:
	var pts := PackedVector2Array(trail_points)
	if live_tip != null and not pts.is_empty():
		pts.append(live_tip as Vector2)
	var is_conduit := _conduit_timer > 0.0
	if _outer_line != null:
		_outer_line.default_color = (
			Color(0.38, 0.78, 0.96, 0.24)
			if is_conduit
			else Color(0.28, 0.62, 0.92, 0.16)
		)
		_outer_line.points = pts
	if _core_line != null:
		_core_line.default_color = (
			Color(0.68, 0.94, 1.0, 0.98)
			if is_conduit
			else Color(0.55, 0.88, 1.0, 0.96)
		)
		_core_line.points = pts
	_refresh_conduit_shader_params()


func _refresh_conduit_shader_params() -> void:
	var is_conduit := _conduit_timer > 0.0
	var boost := 1.0 if is_conduit else 0.0
	if _outer_mat != null:
		_outer_mat.set_shader_parameter("flow_speed", 6.8 if is_conduit else 3.8)
		_outer_mat.set_shader_parameter("conduit_boost", boost)
	if _core_mat != null:
		_core_mat.set_shader_parameter("flow_speed", 7.6 if is_conduit else 4.2)
		_core_mat.set_shader_parameter("conduit_boost", boost)


func _get_vfx_manager() -> Node:
	if _cached_vfx_manager != null and is_instance_valid(_cached_vfx_manager):
		return _cached_vfx_manager
	if is_inside_tree():
		var tree := get_tree()
		if tree != null and tree.root != null:
			_cached_vfx_manager = tree.root.get_node_or_null("VFXManager")
			return _cached_vfx_manager
	return null


func _can_spawn_zap() -> bool:
	if _active_zaps.size() >= MAX_LOCAL_ZAPS:
		return false
	var vfx := _get_vfx_manager()
	if vfx != null and vfx.has_method("can_spawn_fractal_arc"):
		return bool(vfx.call("can_spawn_fractal_arc"))
	return true


func _sync_vfx_fractal_budget(override_count: int = -1) -> void:
	var vfx := _get_vfx_manager()
	if vfx != null and vfx.has_method("set_external_fractal_arc_count"):
		var count := override_count if override_count >= 0 else _active_zaps.size()
		vfx.call("set_external_fractal_arc_count", "arc_rope_" + str(get_instance_id()), count)


func _record_hit_node_pulse(world_pos: Vector2, duration: float) -> void:
	for i in range(_node_hit_pulses.size()):
		var p: Vector2 = _node_hit_pulses[i]["pos"]
		if p.distance_squared_to(world_pos) <= 16.0:
			_node_hit_pulses[i]["pos"] = world_pos
			_node_hit_pulses[i]["ttl"] = maxf(float(_node_hit_pulses[i]["ttl"]), duration)
			_node_hit_pulses[i]["max_ttl"] = maxf(float(_node_hit_pulses[i]["max_ttl"]), duration)
			return
	if _node_hit_pulses.size() >= MAX_HIT_NODE_PULSES:
		_node_hit_pulses.remove_at(0)
	_node_hit_pulses.append({
		"pos": world_pos,
		"ttl": duration,
		"max_ttl": duration,
	})


func _get_hit_pulse_strength_at(node_pos: Vector2) -> float:
	var best_t := 0.0
	for pulse in _node_hit_pulses:
		var p: Vector2 = pulse["pos"]
		if node_pos.distance_squared_to(p) <= HIT_NODE_MATCH_RADIUS_SQ:
			var max_ttl := maxf(0.01, float(pulse["max_ttl"]))
			var t := clampf(float(pulse["ttl"]) / max_ttl, 0.0, 1.0)
			if t > best_t:
				best_t = t
	return best_t


static func _build_jittered_zap_points(a: Vector2, b: Vector2, segs: int = 4) -> PackedVector2Array:
	var diff := b - a
	var dist := diff.length()
	if dist < 4.0:
		return PackedVector2Array([a, b])
	var perp := Vector2(-diff.y, diff.x) / dist
	var jitter_scale := clampf(dist * 0.14, 4.0, 11.0)
	var pts := PackedVector2Array()
	pts.append(a)
	for s in range(1, segs):
		var frac := float(s) / float(segs)
		var env := sin(frac * PI)
		var pt := a.lerp(b, frac) + perp * randf_range(-jitter_scale, jitter_scale) * env
		pts.append(pt)
	pts.append(b)
	return pts


func _emit_rope_debug() -> void:
	EventBus.rope_updated.emit(arc_nodes.size(), get_effective_max_nodes(), _last_turning_deg, _last_min_gap)


func _draw() -> void:
	# 1. 绘制固定步长电珠判定点（近期命中目标时膨胀至 4.2px 并点亮纯白内芯）
	var is_conduit := _conduit_timer > 0.0
	var node_col := Color(0.75, 0.98, 1.0, 0.60) if is_conduit else Color(0.62, 0.90, 1.0, 0.45)
	for i in range(arc_nodes.size()):
		var p := arc_nodes[i]
		var pulse_t := _get_hit_pulse_strength_at(p)
		var radius := lerpf(2.2, 4.2, pulse_t)
		var draw_col := node_col.lerp(Color(0.84, 0.97, 1.0, 0.92), pulse_t)
		draw_circle(p, radius, draw_col)
		if pulse_t > 0.02:
			draw_circle(p, lerpf(1.0, 2.1, pulse_t), Color(0.97, 0.99, 1.0, 0.95 * pulse_t))

	# 2. 绘制 4~5 点分形细碎电弧跳跃线
	for zap in _active_zaps:
		var a: Vector2 = zap["from"]
		var b: Vector2 = zap["to"]
		var ttl_ratio := clampf(float(zap["ttl"]) / 0.10, 0.25, 1.0)
		var zap_pts := _build_jittered_zap_points(a, b, 4)
		draw_polyline(zap_pts, Color(0.64, 0.91, 1.0, 0.72 * ttl_ratio), 1.4, true)

	# 3. 绘制准闭合张力预告虚线与收缩磁吸靶点环
	if _preview_active:
		var angle_denom := maxf(1.0, min_turning_deg - preview_turning_deg)
		var angle_factor := clampf((_last_turning_deg - preview_turning_deg) / angle_denom, 0.0, 1.0)
		var eff_max_gap := get_effective_max_closure_gap()
		var gap_factor := 1.0
		if eff_max_gap < preview_max_gap:
			gap_factor = clampf((preview_max_gap - _last_min_gap) / maxf(1.0, preview_max_gap - eff_max_gap), 0.0, 1.0)
		var closure_progress := clampf(angle_factor * 0.45 + gap_factor * 0.55, 0.0, 1.0)
		var dash_spacing := lerpf(12.0, 4.5, closure_progress)
		var line_w := lerpf(2.0, 3.0, closure_progress)
		var preview_alpha := lerpf(0.45, 0.95, closure_progress)
		var preview_col := Color(0.68, 0.52, 1.0, preview_alpha).lerp(Color(0.76, 0.97, 1.0, preview_alpha), closure_progress)
		draw_dashed_line(_preview_from, _preview_to, preview_col, line_w, dash_spacing)
		var pulse_wave := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.016)
		var ring_r := lerpf(14.0, 5.5, closure_progress) + (1.0 - closure_progress) * 2.0 * pulse_wave
		draw_arc(_preview_to, ring_r, 0.0, TAU, 20, preview_col, lerpf(1.4, 2.2, closure_progress))
		draw_circle(_preview_to, lerpf(2.0, 3.6, closure_progress), Color(0.92, 0.98, 1.0, preview_alpha))

	# 4. 断线过热警报提示
	if _cut_fx_timer > 0.0:
		var t := clampf(_cut_fx_timer / 0.45, 0.0, 1.0)
		draw_arc(_last_cut_pos, lerpf(12.0, 48.0, 1.0 - t), 0.0, TAU, 24, Color(1.0, 0.36, 0.42, t * 0.75), 2.0)
	if _overheat_timer > 0.0 and get_parent() is Node2D:
		var p_pos := (get_parent() as Node2D).global_position
		draw_arc(p_pos, 28.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(_overheat_timer, 0.0, 1.0), 20, Color(1.0, 0.34, 0.40, 0.80), 2.2)


static func _compute_polyline_length(pts: Array[Vector2], start_idx: int, end_idx: int) -> float:
	var total := 0.0
	for i in range(start_idx, end_idx):
		total += pts[i].distance_to(pts[i + 1])
	return total


static func _compute_turning_angle_deg(pts: Array[Vector2], start_idx: int, end_idx: int) -> float:
	if end_idx - start_idx < 2:
		return 0.0
	var total_rad := 0.0
	for i in range(start_idx, end_idx - 1):
		var v1 := pts[i + 1] - pts[i]
		var v2 := pts[i + 2] - pts[i + 1]
		if v1.length_squared() > 0.001 and v2.length_squared() > 0.001:
			total_rad += v1.angle_to(v2)
	return absf(rad_to_deg(total_rad))


static func _calc_polygon_area(poly: PackedVector2Array) -> float:
	var n := poly.size()
	if n < 3:
		return 0.0
	var area := 0.0
	for i in range(n):
		var p1 := poly[i]
		var p2 := poly[(i + 1) % n]
		area += (p1.x * p2.y) - (p2.x * p1.y)
	return absf(area) * 0.5


static func _calc_closed_perimeter(poly: PackedVector2Array) -> float:
	var n := poly.size()
	if n < 2:
		return 0.0
	var perim := 0.0
	for i in range(n):
		perim += poly[i].distance_to(poly[(i + 1) % n])
	return perim
