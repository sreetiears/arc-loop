extends RefCounted
## 双桩元素共鸣通道效果逻辑：8 种共鸣通道的定时判定、牵引、草种子生成与融化震爆。

const GRASS_SEED_SCENE_PATH: String = "res://scenes/world/GrassSeed.tscn"
const GRASS_SEED_SCENE: PackedScene = preload("res://scenes/world/GrassSeed.tscn")
const LINE_HIT_WIDTH: float = 34.0
const SHARD_SHAPE_SPARK: int = 1
const SHARD_SHAPE_FLAME: int = 4


func tick_hyperbloom_line(bridge: Node2D, a: Vector2, b: Vector2) -> void:
	var seg_dir := (b - a).normalized()
	var perp := Vector2(-seg_dir.y, seg_dir.x)
	var has_enemies := EnemySpatialGrid != null and EnemySpatialGrid.get_active_count() > 0
	var auto_delay := 0.08 if has_enemies else -1.0
	for i in range(2):
		var t := 0.33 if i == 0 else 0.67
		var spawn_pos := a.lerp(b, t) + perp * randf_range(-16.0, 16.0)
		var seed_node := _spawn_grass_seed(bridge)
		if seed_node is GrassSeed:
			(seed_node as GrassSeed).setup(spawn_pos, false, false, auto_delay)
		elif seed_node != null and seed_node.has_method("setup"):
			seed_node.call("setup", spawn_pos, false, false, auto_delay)


func tick_vaporize_overload(bridge: Node2D, a: Vector2, b: Vector2) -> void:
	var seg_vec := b - a
	var seg_dir := seg_vec.normalized() if seg_vec.length_squared() > 0.01 else Vector2.RIGHT
	var perp := Vector2(-seg_dir.y, seg_dir.x)
	var has_grid := EnemySpatialGrid != null
	var seg_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if has_grid else ([] as Array[Node2D])
	var seg_count: int = _query_enemies_in_segment_into(a, b, LINE_HIT_WIDTH, seg_buf, true) if has_grid else 0
	for idx in range(seg_count):
		var enemy_node := seg_buf[idx]
		var enemy_radius := 18.0
		var ec: ElementalComponent = null
		var hc: HealthComponent = null
		var enemy_base := enemy_node as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			enemy_radius = enemy_base.hit_radius
			ec = enemy_base.elemental_comp
			hc = enemy_base.health_comp
		elif enemy_node is TestEnemy:
			var te := enemy_node as TestEnemy
			enemy_radius = te.hit_radius
			ec = te.elemental_comp
			hc = te.health_comp
		else:
			enemy_radius = _get_enemy_radius(enemy_node)
			ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
			hc = enemy_node.get_node_or_null("HealthComponent") as HealthComponent

		var enemy_pos := enemy_node.global_position
		var closest := Geometry2D.get_closest_point_to_segment(enemy_pos, a, b)
		var hit_r := LINE_HIT_WIDTH + enemy_radius
		if enemy_pos.distance_squared_to(closest) > hit_r * hit_r:
			continue

		if ec != null:
			ec.apply_element_fast(ElementalComponent.Element.HYDRO, 1.0, "pylon_bridge", true, bridge)
			ec.apply_element_fast(ElementalComponent.Element.ELECTRO, 1.0, "pylon_bridge", true, bridge)

		if is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
			var away := enemy_node.global_position - closest
			var push_dir := away.normalized() if away.length_squared() > 0.01 else perp
			if enemy_base != null:
				enemy_base.apply_knockback(push_dir * 360.0)
			elif enemy_node is TestEnemy:
				(enemy_node as TestEnemy).apply_knockback(push_dir * 360.0)
			elif enemy_node.has_method("apply_knockback"):
				enemy_node.call("apply_knockback", push_dir * 360.0)

			if hc != null:
				hc.apply_elemental_damage(45.0 * 1.5, ElementalComponent.Element.PYRO, false, true, false, false, false, "vaporize_overload")

		EventBus.reaction_triggered.emit(
			enemy_pos,
			"vaporize_overload",
			"蒸汽过载",
			Color(1.0, 0.62, 0.35, 1.0),
			enemy_node
		)
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)


func tick_burning_thorns(bridge: Node2D, a: Vector2, b: Vector2) -> void:
	var has_grid := EnemySpatialGrid != null
	var seg_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if has_grid else ([] as Array[Node2D])
	var seg_count: int = _query_enemies_in_segment_into(a, b, LINE_HIT_WIDTH, seg_buf, true) if has_grid else 0
	for idx in range(seg_count):
		var enemy_node := seg_buf[idx]
		var enemy_radius := 18.0
		var ec: ElementalComponent = null
		var enemy_base := enemy_node as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			enemy_radius = enemy_base.hit_radius
			ec = enemy_base.elemental_comp
		elif enemy_node is TestEnemy:
			var te := enemy_node as TestEnemy
			enemy_radius = te.hit_radius
			ec = te.elemental_comp
		else:
			enemy_radius = _get_enemy_radius(enemy_node)
			ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent

		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var hit_r := LINE_HIT_WIDTH + enemy_radius
		if enemy_node.global_position.distance_squared_to(closest) > hit_r * hit_r:
			continue

		if ec != null:
			ec.apply_element_fast(ElementalComponent.Element.DENDRO, 1.0, "pylon_bridge", true, bridge)
			if is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
				ec.apply_element_fast(ElementalComponent.Element.PYRO, 1.0, "pylon_bridge", true, bridge)
			if is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
				ec.apply_element_fast(ElementalComponent.Element.ELECTRO, 1.0, "pylon_bridge", true, bridge)
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)


func tick_permafrost_shatter(_bridge: Node2D, a: Vector2, b: Vector2) -> void:
	var has_grid := EnemySpatialGrid != null
	var seg_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if has_grid else ([] as Array[Node2D])
	var seg_count: int = _query_enemies_in_segment_into(a, b, LINE_HIT_WIDTH, seg_buf, true) if has_grid else 0
	for idx in range(seg_count):
		var enemy_node := seg_buf[idx]
		var enemy_radius := 18.0
		var ec: ElementalComponent = null
		var hc: HealthComponent = null
		var enemy_base := enemy_node as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			enemy_radius = enemy_base.hit_radius
			ec = enemy_base.elemental_comp
			hc = enemy_base.health_comp
		elif enemy_node is TestEnemy:
			var te := enemy_node as TestEnemy
			enemy_radius = te.hit_radius
			ec = te.elemental_comp
			hc = te.health_comp
		else:
			enemy_radius = _get_enemy_radius(enemy_node)
			ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
			hc = enemy_node.get_node_or_null("HealthComponent") as HealthComponent

		var enemy_pos := enemy_node.global_position
		var closest := Geometry2D.get_closest_point_to_segment(enemy_pos, a, b)
		var hit_r := LINE_HIT_WIDTH + enemy_radius
		if enemy_pos.distance_squared_to(closest) > hit_r * hit_r:
			continue

		if ec != null:
			ec.apply_freeze(1.8)
			ec.apply_slow(0.40, 3.5)

		if hc != null:
			hc.apply_superconduct_debuff(6.0)
			hc.next_lightning_double = true
			hc.apply_elemental_damage(42.0, ElementalComponent.Element.CRYO, false, true, false, false, true, "permafrost_shatter")

		EventBus.reaction_triggered.emit(
			enemy_pos,
			"permafrost_shatter",
			"永冻碎冰",
			ElementalComponent.get_element_color(ElementalComponent.Element.CRYO),
			enemy_node
		)
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)


func execute_thermal_melt_burst(bridge: Node2D, a: Vector2, b: Vector2, pylon_a: ElementalPylon = null, pylon_b: ElementalPylon = null) -> void:
	var has_grid := EnemySpatialGrid != null
	var seg_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if has_grid else ([] as Array[Node2D])
	var seg_count: int = _query_enemies_in_segment_into(a, b, 65.0, seg_buf, true) if has_grid else 0
	for idx in range(seg_count):
		var enemy_node := seg_buf[idx]
		var enemy_radius := 18.0
		var hc: HealthComponent = null
		var enemy_base := enemy_node as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			enemy_radius = enemy_base.hit_radius
			hc = enemy_base.health_comp
		elif enemy_node is TestEnemy:
			var te := enemy_node as TestEnemy
			enemy_radius = te.hit_radius
			hc = te.health_comp
		else:
			enemy_radius = _get_enemy_radius(enemy_node)
			hc = enemy_node.get_node_or_null("HealthComponent") as HealthComponent

		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var hit_r := 65.0 + enemy_radius
		if enemy_node.global_position.distance_squared_to(closest) > hit_r * hit_r:
			continue
		if hc != null:
			hc.apply_elemental_damage(135.0, ElementalComponent.Element.PYRO, true, true, true, false, true, "thermal_melt_burst")
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)

	var mid := (a + b) * 0.5
	if bridge.is_inside_tree() and VFXManager != null:
		VFXManager.spawn_burst_ring(mid, 16.0, 118.0, Color(1.0, 0.52, 0.24, 0.94), 0.36, 1.0, 8, true)
		VFXManager.spawn_burst_ring(a.lerp(b, 0.22), 10.0, 64.0, Color(1.0, 0.72, 0.34, 0.88), 0.30, 1.0, 7, false)
		VFXManager.spawn_burst_ring(a.lerp(b, 0.78), 10.0, 64.0, Color(1.0, 0.72, 0.34, 0.88), 0.30, 1.0, 7, false)
		VFXManager.spawn_scorch_decal(mid, 46.0, Color(0.11, 0.08, 0.10, 0.74), 4.2)
		var seg_vec := b - a
		var seg_dir := seg_vec.normalized() if seg_vec.length_squared() > 0.01 else Vector2.RIGHT
		var perp := Vector2(-seg_dir.y, seg_dir.x)
		for i in range(6):
			var u := (float(i) + 0.5) / 6.0
			var spawn_pos := a.lerp(b, u)
			var side_sign := 1.0 if (i % 2 == 0) else -1.0
			var burst_vel := (perp * side_sign + seg_dir * randf_range(-0.4, 0.4)).normalized() * randf_range(130.0, 210.0)
			var sp_col := Color(1.0, 0.82, 0.34, 0.96) if (i % 2 == 0) else Color(1.0, 0.46, 0.20, 0.95)
			var shape := SHARD_SHAPE_SPARK if (i % 2 == 0) else SHARD_SHAPE_FLAME
			VFXManager.spawn_shard(spawn_pos, burst_vel, randf_range(4.4, 6.2), sp_col, 0.30, shape, 5.8, 0.0, 8)

	EventBus.reaction_triggered.emit(
		mid,
		"thermal_melt_burst",
		"极温融化震爆",
		Color(1.0, 0.52, 0.42, 1.0),
		bridge
	)
	EventBus.camera_shake_requested.emit(11.0, 0.25)
	EventBus.impact_hitstop_requested.emit(
		mid,
		2,
		Color(1.0, 0.54, 0.28, 1.0),
		140.0,
		Vector2.ZERO
	)
	EventBus.cinematic_closeup_requested.emit(
		mid,
		1.22,
		0.26,
		0.44,
		1,
		Color(1.0, 0.54, 0.28, 1.0),
		"极温融化震爆"
	)
	EventBus.hitstop_requested.emit(0.08, 0.05)

	var pa: Node2D = pylon_a if pylon_a != null else (bridge.get("pylon_a") as Node2D)
	var pb: Node2D = pylon_b if pylon_b != null else (bridge.get("pylon_b") as Node2D)
	if is_instance_valid(pa):
		if pa is ElementalPylon:
			(pa as ElementalPylon).add_charge(2)
		elif pa.has_method("add_charge"):
			pa.call("add_charge", 2)
	if is_instance_valid(pb):
		if pb is ElementalPylon:
			(pb as ElementalPylon).add_charge(2)
		elif pb.has_method("add_charge"):
			pb.call("add_charge", 2)
	bridge.queue_free()


func tick_rime_spore_array(bridge: Node2D, a: Vector2, b: Vector2) -> void:
	var has_grid := EnemySpatialGrid != null
	var seg_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if has_grid else ([] as Array[Node2D])
	var seg_count: int = _query_enemies_in_segment_into(a, b, 120.0, seg_buf, true) if has_grid else 0
	for idx in range(seg_count):
		var enemy_node := seg_buf[idx]
		var enemy_radius := 18.0
		var ec: ElementalComponent = null
		var hc: HealthComponent = null
		var enemy_base := enemy_node as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			enemy_radius = enemy_base.hit_radius
			ec = enemy_base.elemental_comp
			hc = enemy_base.health_comp
		elif enemy_node is TestEnemy:
			var te := enemy_node as TestEnemy
			enemy_radius = te.hit_radius
			ec = te.elemental_comp
			hc = te.health_comp
		else:
			enemy_radius = _get_enemy_radius(enemy_node)
			ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
			hc = enemy_node.get_node_or_null("HealthComponent") as HealthComponent

		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var hit_r := 120.0 + enemy_radius
		if enemy_node.global_position.distance_squared_to(closest) > hit_r * hit_r:
			continue

		if ec != null:
			ec.apply_element_fast(ElementalComponent.Element.CRYO, 1.0, "pylon_bridge", true, bridge)
			ec.apply_slow(0.50, 3.5)

		if is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
			if hc != null:
				hc.apply_superconduct_debuff(6.0)
				hc.apply_elemental_damage(24.0, ElementalComponent.Element.CRYO, false, true, false, false, false, "rime_spore")
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)

	var has_enemies := EnemySpatialGrid != null and EnemySpatialGrid.get_active_count() > 0
	var auto_delay := 0.45 if has_enemies else -1.0
	var spawn_pos := a.lerp(b, randf_range(0.25, 0.75)) + Vector2(randf_range(-20.0, 20.0), randf_range(-20.0, 20.0))
	var seed_node := _spawn_grass_seed(bridge)
	if seed_node is GrassSeed:
		(seed_node as GrassSeed).setup(spawn_pos, false, true, auto_delay)
	elif seed_node != null and seed_node.has_method("setup"):
		seed_node.call("setup", spawn_pos, false, true, auto_delay)


func pull_toward_corridor(bridge: Node2D, a: Vector2, b: Vector2, pull_radius: float, delta: float) -> void:
	var tree := bridge.get_tree()
	if tree == null:
		return
	var pull_speed := 320.0
	var pull_radius_sq := pull_radius * pull_radius
	var has_grid := EnemySpatialGrid != null
	var seg_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if has_grid else ([] as Array[Node2D])
	var seg_count: int = _query_enemies_in_segment_into(a, b, pull_radius, seg_buf, false) if has_grid else 0
	for idx in range(seg_count):
		var enemy_node := seg_buf[idx]
		var is_dummy_target := false
		var enemy_base := enemy_node as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			is_dummy_target = enemy_base.is_dummy
		elif enemy_node is TestEnemy:
			is_dummy_target = (enemy_node as TestEnemy).is_dummy
		else:
			is_dummy_target = bool(enemy_node.get("is_dummy"))
		if is_dummy_target:
			continue
		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var delta_vec := closest - enemy_node.global_position
		var dist_sq := delta_vec.length_squared()
		if dist_sq > 144.0 and dist_sq <= pull_radius_sq:
			var dist := sqrt(dist_sq)
			enemy_node.global_position += (delta_vec / dist) * minf(dist - 8.0, pull_speed * delta)
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)

	if tree.get_node_count_in_group("dendro_cores") > 0:
		for seed_node in tree.get_nodes_in_group("dendro_cores"):
			var s := seed_node as Node2D
			if s == null or not is_instance_valid(s):
				continue
			var closest := Geometry2D.get_closest_point_to_segment(s.global_position, a, b)
			if s.global_position.distance_squared_to(closest) <= pull_radius_sq:
				if s is GrassSeed:
					(s as GrassSeed).apply_pull(closest, pull_speed, delta)
				elif s.has_method("apply_pull"):
					s.call("apply_pull", closest, pull_speed, delta)

	if tree.get_node_count_in_group("fireballs") > 0:
		for fb_node in tree.get_nodes_in_group("fireballs"):
			var fb := fb_node as Node2D
			if fb == null or not is_instance_valid(fb):
				continue
			var closest := Geometry2D.get_closest_point_to_segment(fb.global_position, a, b)
			if fb.global_position.distance_squared_to(closest) <= pull_radius_sq:
				if fb is BouncingFireball:
					(fb as BouncingFireball).apply_pull(closest, pull_speed, delta)
				elif fb.has_method("apply_pull"):
					fb.call("apply_pull", closest, pull_speed, delta)


func tick_anemo_corridor(bridge: Node2D, a: Vector2, b: Vector2, infused_override: int = -1) -> void:
	var infused := infused_override if infused_override >= 0 else int(bridge.get("infused_element"))
	if (
		infused == ElementalComponent.Element.PYRO
		or infused == ElementalComponent.Element.HYDRO
		or infused == ElementalComponent.Element.ELECTRO
		or infused == ElementalComponent.Element.CRYO
	):
		for i in range(3):
			var t := 0.25 * float(i + 1)
			ReactionResolver.trigger_swirl_at_point(a.lerp(b, t), infused, 140.0)
	elif infused != ElementalComponent.Element.NONE and EnemySpatialGrid != null:
		var seg_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var seg_count: int = _query_enemies_in_segment_into(a, b, 140.0, seg_buf, false)
		const ANEMO_R_SQ: float = 140.0 * 140.0
		for idx in range(seg_count):
			var enemy_node := seg_buf[idx]
			var ec: ElementalComponent = null
			var hc: HealthComponent = null
			var enemy_base := enemy_node as BaseEnemy
			if enemy_base != null:
				if enemy_base._is_dying:
					continue
				ec = enemy_base.elemental_comp
				hc = enemy_base.health_comp
			elif enemy_node is TestEnemy:
				var te := enemy_node as TestEnemy
				ec = te.elemental_comp
				hc = te.health_comp
			else:
				ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
				hc = enemy_node.get_node_or_null("HealthComponent") as HealthComponent

			var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
			if enemy_node.global_position.distance_squared_to(closest) <= ANEMO_R_SQ:
				if ec != null:
					ec.apply_element_fast(infused, 1.0, "pylon_bridge", true, bridge)
				if hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
					hc.apply_elemental_damage(24.0, infused, false, true, false, false, false, "anemo_corridor")
		EnemySpatialGrid.release_query_buffer(seg_buf)


func tick_same_element_overclock(bridge: Node2D, a: Vector2, b: Vector2, infused_override: int = -1) -> void:
	var infused := infused_override if infused_override >= 0 else int(bridge.get("infused_element"))
	var has_grid := EnemySpatialGrid != null
	var seg_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if has_grid else ([] as Array[Node2D])
	var seg_count: int = _query_enemies_in_segment_into(a, b, LINE_HIT_WIDTH, seg_buf, true) if has_grid else 0
	for idx in range(seg_count):
		var enemy_node := seg_buf[idx]
		var enemy_radius := 18.0
		var ec: ElementalComponent = null
		var hc: HealthComponent = null
		var enemy_base := enemy_node as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			enemy_radius = enemy_base.hit_radius
			ec = enemy_base.elemental_comp
			hc = enemy_base.health_comp
		elif enemy_node is TestEnemy:
			var te := enemy_node as TestEnemy
			enemy_radius = te.hit_radius
			ec = te.elemental_comp
			hc = te.health_comp
		else:
			enemy_radius = _get_enemy_radius(enemy_node)
			ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
			hc = enemy_node.get_node_or_null("HealthComponent") as HealthComponent

		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var hit_r := LINE_HIT_WIDTH + enemy_radius
		if enemy_node.global_position.distance_squared_to(closest) > hit_r * hit_r:
			continue

		if ec != null and infused != ElementalComponent.Element.NONE:
			ec.apply_element_fast(infused, 1.0, "pylon_bridge", true, bridge)
		if hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
			hc.apply_elemental_damage(24.0, infused, false, true, false, false, false, "same_element_overclock")
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)


func _spawn_grass_seed(bridge: Node2D) -> Node2D:
	if ReactionResolver != null:
		return ReactionResolver.acquire_grass_seed(bridge.get_parent())
	var seed_node := GRASS_SEED_SCENE.instantiate() as Node2D
	if seed_node == null:
		return null
	var host := bridge.get_tree().current_scene if (bridge.get_tree() != null and bridge.get_tree().current_scene != null) else bridge.get_parent()
	if host != null:
		host.add_child(seed_node)
	return seed_node


static func _segment_aabb(a: Vector2, b: Vector2, expand: float) -> Rect2:
	var min_x := minf(a.x, b.x) - expand
	var min_y := minf(a.y, b.y) - expand
	var max_x := maxf(a.x, b.x) + expand
	var max_y := maxf(a.y, b.y) + expand
	return Rect2(min_x, min_y, max_x - min_x, max_y - min_y)


func _query_enemies_in_segment_into(a: Vector2, b: Vector2, bridge_radius: float, out: Array[Node2D], include_hit_radius: bool = true) -> int:
	if EnemySpatialGrid == null:
		return 0
	var expand := bridge_radius + (EnemySpatialGrid.get_max_hit_radius() if include_hit_radius else 0.0)
	return EnemySpatialGrid.query_aabb_into(_segment_aabb(a, b, expand), out)


func _get_enemy_radius(enemy_node: Node2D) -> float:
	if enemy_node is BaseEnemy:
		return (enemy_node as BaseEnemy).hit_radius
	if enemy_node is TestEnemy:
		return (enemy_node as TestEnemy).hit_radius
	if enemy_node.has_method("get_hit_radius"):
		return float(enemy_node.call("get_hit_radius"))
	return 18.0
