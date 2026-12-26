extends RefCounted
## 雷绳战斗判定与闭合天雷触发：定距电珠软上限电击、元素桩充能、草种子超绽放与多桩闭合大阵。

const ArcRopeGeometry := preload("res://scenes/player/rope/ArcRopeGeometry.gd")
const HIT_NODE_PULSE_TTL: float = 0.14

var _top_dists: PackedFloat64Array = PackedFloat64Array()
var _hit_pos_buf: PackedVector2Array = PackedVector2Array()


func process_node_tick(rope_node: Node2D) -> void:
	var rope := rope_node as ArcRopeSystem
	if rope == null:
		return
	var arc_nodes: Array[Vector2] = rope.arc_nodes
	if arc_nodes.is_empty() or not rope.is_inside_tree():
		return
	var tree := rope.get_tree()
	if tree == null:
		return

	var attack_radius := rope.attack_radius
	var base_node_damage := rope.base_node_damage
	var soft_cap_nodes := rope.soft_cap_nodes
	var active_zaps: Array[Dictionary] = rope._active_zaps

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
					rope._record_hit_node_pulse(_hit_pos_buf[i], HIT_NODE_PULSE_TTL)
				enemy_base.apply_rope_tick(total_raw, hit_count)
				if not rope.is_inside_tree():
					break
				EventBus.rope_tick_hit.emit(enemy_pos, hit_count)
			elif enemy_test != null:
				for i in range(hit_count):
					rope._record_hit_node_pulse(_hit_pos_buf[i], HIT_NODE_PULSE_TTL)
				enemy_test.apply_rope_tick(total_raw, hit_count)
				if not rope.is_inside_tree():
					break
				EventBus.rope_tick_hit.emit(enemy_pos, hit_count)
			elif enemy.has_method("apply_rope_tick"):
				for i in range(hit_count):
					rope._record_hit_node_pulse(_hit_pos_buf[i], HIT_NODE_PULSE_TTL)
				enemy.call("apply_rope_tick", total_raw, hit_count)
				if not rope.is_inside_tree():
					break
				EventBus.rope_tick_hit.emit(enemy_pos, hit_count)

		# 向最近 1 个判定点闪现细碎电弧反馈，受本地 <= 10 与 VFXManager <= 24 预算约束
		if rope._can_spawn_zap():
			active_zaps.append({
				"from": closest_pos,
				"to": enemy_pos + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)),
				"ttl": 0.09,
			})
			rope._sync_vfx_fractal_budget()

	if use_grid:
		EnemySpatialGrid.release_query_buffer(query_buf)

	# 检查元素桩充能触发
	if not rope.is_inside_tree():
		return
	tree = rope.get_tree()
	if tree == null:
		return
	if tree.get_node_count_in_group("pylons") > 0:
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
				if not rope.is_inside_tree():
					return
				if triggered:
					rope._record_hit_node_pulse(closest_pos, HIT_NODE_PULSE_TTL)
					if rope._can_spawn_zap():
						active_zaps.append({
							"from": closest_pos,
							"to": pylon.global_position,
							"ttl": 0.10,
						})
						rope._sync_vfx_fractal_budget()

	# 检查草种子超绽放引爆（80px）
	if not rope.is_inside_tree():
		return
	tree = rope.get_tree()
	if tree == null:
		return
	if tree.get_node_count_in_group("dendro_cores") > 0:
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
					rope._record_hit_node_pulse(closest_pos, HIT_NODE_PULSE_TTL)
					grass_seed.trigger_hyperbloom(false)
				elif seed_node.has_method("trigger_hyperbloom"):
					rope._record_hit_node_pulse(closest_pos, HIT_NODE_PULSE_TTL)
					seed_node.call("trigger_hyperbloom", false)
				else:
					continue
				if not rope.is_inside_tree():
					return
				if rope._can_spawn_zap():
					active_zaps.append({
						"from": closest_pos,
						"to": seed_node.global_position,
						"ttl": 0.09,
					})
					rope._sync_vfx_fractal_budget()


func trigger_loop_with_polygon(rope_node: Node2D, loop_poly: PackedVector2Array, gap_dist: float, area: float) -> void:
	var rope := rope_node as ArcRopeSystem
	if rope == null:
		return
	var perimeter := ArcRopeGeometry.calc_closed_perimeter(loop_poly)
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

	# 多桩闭合大阵：先收集圈内/边缘 48px 内或本次连过的桩体，便于首道落雷感知 enclosed_pylon_count
	rope._prune_visited_pylons()
	var enclosed_pylons: Array[ElementalPylon] = []
	for p in rope._visited_pylons:
		if not enclosed_pylons.has(p):
			enclosed_pylons.append(p)
	var tree := rope.get_tree()
	if tree != null and tree.get_node_count_in_group("pylons") > 0:
		for node in tree.get_nodes_in_group("pylons"):
			var pylon := node as ElementalPylon
			if pylon == null or not is_instance_valid(pylon) or pylon.is_queued_for_deletion():
				continue
			if enclosed_pylons.has(pylon):
				continue
			if ArcRopeGeometry.is_point_in_or_near_polygon(pylon.global_position, loop_poly, 48.0):
				enclosed_pylons.append(pylon)

	var pylon_positions: Array[Vector2] = []
	var pylon_elements: Array[int] = []
	for p in enclosed_pylons:
		if p != null and is_instance_valid(p):
			pylon_positions.append(p.global_position)
			pylon_elements.append(p.element)

	var zone := LightningZone.new()
	zone.enclosed_pylon_count = enclosed_pylons.size()
	zone.setup(loop_poly, quality, circularity, grade, mult, dur, interval)
	zone.configure_closure_fx(
		bool(rope._pending_has_closure_gap),
		rope._pending_closure_gap_from,
		rope._pending_closure_gap_to,
		pylon_positions,
		pylon_elements
	)
	rope.get_tree().current_scene.add_child(zone)

	if enclosed_pylons.size() >= 2:
		for pylon in enclosed_pylons:
			pylon.add_charge(1)
		ReactionResolver.trigger_mixed_polygon_wave(loop_poly, enclosed_pylons)

	EventBus.loop_triggered.emit(loop_poly, quality, circularity, closure_ratio, grade, mult, dur)
