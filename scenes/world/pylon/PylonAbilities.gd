extends RefCounted
## 五大元素桩的常规充能与满格终极爆发技能实现。

const FIREBALL_SCENE_PATH: String = "res://scenes/world/BouncingFireball.tscn"
const HAZARD_ZONE_SCENE_PATH: String = "res://scenes/world/ElementalHazardZone.tscn"
const LUNAR_CLOUD_SCENE_PATH: String = "res://scenes/world/LunarStormCloud.tscn"
const GRASS_SEED_SCENE_PATH: String = "res://scenes/world/GrassSeed.tscn"

const PYRO_LOCK_RANGE: float = 360.0
const PYRO_NORMAL_BLAST_RADIUS: float = 72.0
const PYRO_NORMAL_CHAIN_RADIUS: float = 95.0
const PYRO_NORMAL_DAMAGE: float = 48.0
const PYRO_NORMAL_CHAIN_DAMAGE: float = 62.0
const PYRO_NORMAL_SELF_DAMAGE: float = 4.0
const PYRO_ULT_RADIUS: float = 320.0
const PYRO_ULT_DAMAGE: float = 135.0
const PYRO_ULT_SELF_DAMAGE: float = 8.0


func execute_normal(pylon: Node2D) -> void:
	match int(pylon.get("element")):
		ElementalComponent.Element.PYRO:
			_pyro_normal(pylon)
		ElementalComponent.Element.HYDRO:
			_hydro_normal(pylon)
		ElementalComponent.Element.CRYO:
			_cryo_normal(pylon)
		ElementalComponent.Element.DENDRO:
			_dendro_normal(pylon)
		ElementalComponent.Element.ANEMO:
			_anemo_normal(pylon)
		_:
			pass


func execute_ultimate(pylon: Node2D) -> void:
	match int(pylon.get("element")):
		ElementalComponent.Element.PYRO:
			_pyro_ultimate(pylon)
		ElementalComponent.Element.HYDRO:
			_hydro_ultimate(pylon)
		ElementalComponent.Element.CRYO:
			_cryo_ultimate(pylon)
		ElementalComponent.Element.DENDRO:
			_dendro_ultimate(pylon)
		ElementalComponent.Element.ANEMO:
			_anemo_ultimate(pylon)
		_:
			pass


func _pyro_normal(pylon: Node2D) -> void:
	var has_chain := GameManager != null and GameManager.has_upgrade("elem_chain_pyro")
	var max_targets := 5 if has_chain else 3
	var blast_radius := PYRO_NORMAL_CHAIN_RADIUS if has_chain else PYRO_NORMAL_BLAST_RADIUS
	var blast_dmg := PYRO_NORMAL_CHAIN_DAMAGE if has_chain else PYRO_NORMAL_DAMAGE

	var candidates: Array[Dictionary] = []
	var range_sq := PYRO_LOCK_RANGE * PYRO_LOCK_RANGE
	if EnemySpatialGrid != null:
		var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var cand_count: int = EnemySpatialGrid.query_radius_into(pylon.global_position, PYRO_LOCK_RANGE, query_buf)
		for idx in range(cand_count):
			var enemy_node := query_buf[idx]
			if not _is_valid_blast_enemy(enemy_node):
				continue
			var d_sq := enemy_node.global_position.distance_squared_to(pylon.global_position)
			if d_sq <= range_sq:
				candidates.append({
					"pos": enemy_node.global_position,
					"dist_sq": d_sq,
				})
		EnemySpatialGrid.release_query_buffer(query_buf)

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist_sq"]) < float(b["dist_sq"])
	)

	var blast_positions: Array[Vector2] = []
	for i in range(mini(max_targets, candidates.size())):
		blast_positions.append(candidates[i]["pos"] as Vector2)

	if blast_positions.is_empty():
		pylon.set("_last_normal_blast_count", 1)
		_detonate_pyro_blast(
			pylon,
			pylon.global_position,
			110.0,
			blast_dmg,
			1.0,
			"overload",
			220.0,
			PYRO_NORMAL_SELF_DAMAGE,
			false
		)
		if not pylon.is_inside_tree():
			return
	else:
		pylon.set("_last_normal_blast_count", blast_positions.size())
		for blast_pos in blast_positions:
			_detonate_pyro_blast(
				pylon,
				blast_pos,
				blast_radius,
				blast_dmg,
				1.0,
				"overload",
				220.0,
				PYRO_NORMAL_SELF_DAMAGE,
				false
			)
			if not pylon.is_inside_tree():
				return

	if not pylon.is_inside_tree():
		return
	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_pyro_normal",
		"火桩·超载",
		ElementalComponent.get_element_color(ElementalComponent.Element.PYRO),
		pylon
	)


func _pyro_ultimate(pylon: Node2D) -> void:
	_detonate_pyro_blast(
		pylon,
		pylon.global_position,
		PYRO_ULT_RADIUS,
		PYRO_ULT_DAMAGE,
		2.0,
		"nuclear_overload",
		480.0,
		PYRO_ULT_SELF_DAMAGE,
		true
	)
	if not pylon.is_inside_tree():
		return
	EventBus.hitstop_requested.emit(0.08, 0.06)
	EventBus.camera_shake_requested.emit(12.0, 0.30)
	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_pyro_ult",
		"核爆超载",
		ElementalComponent.get_element_color(ElementalComponent.Element.PYRO),
		pylon
	)
	var zone := _spawn_m2_scene(pylon, HAZARD_ZONE_SCENE_PATH)
	if zone != null:
		zone.global_position = pylon.global_position
		if zone.has_method("setup"):
			zone.call("setup", "FIRE_FIELD", 185.0, 4.0)


func _is_valid_blast_enemy(enemy_node: Node2D) -> bool:
	if enemy_node == null or not is_instance_valid(enemy_node):
		return false
	var enemy_base := enemy_node as BaseEnemy
	if enemy_base != null:
		return (
			not enemy_base.is_queued_for_deletion()
			and enemy_base.process_mode != Node.PROCESS_MODE_DISABLED
			and not enemy_base._is_dying
		)
	if enemy_node is TestEnemy:
		return (
			not enemy_node.is_queued_for_deletion()
			and enemy_node.process_mode != Node.PROCESS_MODE_DISABLED
		)
	return (
		not enemy_node.is_queued_for_deletion()
		and enemy_node.process_mode != Node.PROCESS_MODE_DISABLED
		and enemy_node.get("_is_dying") != true
	)


func _detonate_pyro_blast(
	pylon: Node2D,
	center: Vector2,
	radius: float,
	dmg: float,
	gauge: float,
	reaction_tag: String,
	knockback_strength: float,
	player_self_dmg: float,
	is_ult: bool
) -> void:
	var r_sq := radius * radius
	if EnemySpatialGrid != null:
		var left_tree := false
		var blast_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var blast_count: int = EnemySpatialGrid.query_radius_into(center, radius, blast_buf)
		for idx in range(blast_count):
			var enemy_node := blast_buf[idx]
			if not _is_valid_blast_enemy(enemy_node):
				continue
			if enemy_node.global_position.distance_squared_to(center) > r_sq:
				continue
			var ec: ElementalComponent = null
			var hc: HealthComponent = null
			var enemy_base := enemy_node as BaseEnemy
			if enemy_base != null:
				ec = enemy_base.elemental_comp
				hc = enemy_base.health_comp
			elif enemy_node is TestEnemy:
				var te := enemy_node as TestEnemy
				ec = te.elemental_comp
				hc = te.health_comp
			else:
				ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
				hc = enemy_node.get_node_or_null("HealthComponent") as HealthComponent

			if ec != null:
				ec.apply_element(ElementalComponent.Element.PYRO, gauge, "pylon_pulse", true, pylon)
			if knockback_strength > 0.0 and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion():
				var delta_vec := enemy_node.global_position - center
				var dir := delta_vec.normalized() if delta_vec.length_squared() > 0.01 else Vector2.RIGHT
				if enemy_base != null:
					if not enemy_base._is_dying:
						enemy_base.apply_knockback(dir * knockback_strength)
				elif enemy_node is TestEnemy:
					(enemy_node as TestEnemy).apply_knockback(dir * knockback_strength)
				elif enemy_node.has_method("apply_knockback"):
					enemy_node.call("apply_knockback", dir * knockback_strength)
			if dmg > 0.0 and hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
				hc.apply_elemental_damage(dmg, ElementalComponent.Element.PYRO, false, true, false, false, false, reaction_tag)
				if not pylon.is_inside_tree():
					left_tree = true
					break
		EnemySpatialGrid.release_query_buffer(blast_buf)
		if left_tree:
			return

	if not pylon.is_inside_tree():
		return
	var tree := pylon.get_tree()
	if tree != null and player_self_dmg > 0.0:
		for player_node in tree.get_nodes_in_group("player"):
			var p := player_node as Node2D
			if p == null or not is_instance_valid(p):
				continue
			if p.global_position.distance_squared_to(center) <= r_sq and p.has_method("take_damage"):
				p.call("take_damage", player_self_dmg, center)
				if not pylon.is_inside_tree():
					return

	var vfx_life := 0.42 if is_ult else 0.30
	var blast_vfx := pylon.get("_blast_vfx") as Array[Dictionary]
	blast_vfx.append({
		"world_pos": center,
		"radius": radius,
		"ttl": vfx_life,
		"max_ttl": vfx_life,
		"is_ult": is_ult,
	})


func _hydro_normal(pylon: Node2D) -> void:
	_aoe_damage_and_element(pylon, 145.0, 0.0, ElementalComponent.Element.HYDRO, 1.0, false, "hydro_puddle", 0.0)
	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_hydro_normal",
		"水桩·导电水洼",
		ElementalComponent.get_element_color(ElementalComponent.Element.HYDRO),
		pylon
	)
	var zone := _spawn_m2_scene(pylon, HAZARD_ZONE_SCENE_PATH)
	if zone != null:
		zone.global_position = pylon.global_position
		if zone.has_method("setup"):
			zone.call("setup", "WATER_PUDDLE", 145.0, 4.0)


func _hydro_ultimate(pylon: Node2D) -> void:
	var target := _find_lunar_storm_target(pylon)
	EventBus.hitstop_requested.emit(0.08, 0.055)
	EventBus.camera_shake_requested.emit(8.0, 0.22)
	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_hydro_ult",
		"月感电·雷暴云",
		Color(0.65, 0.90, 1.0, 1.0),
		pylon
	)
	var cloud := _spawn_m2_scene(pylon, LUNAR_CLOUD_SCENE_PATH)
	if cloud != null:
		cloud.global_position = pylon.global_position + Vector2(0.0, -42.0)
		if cloud.has_method("setup"):
			cloud.call("setup", target, pylon.global_position, 6.0, 1.5)


func _cryo_normal(pylon: Node2D) -> void:
	var r_sq := 160.0 * 160.0
	if EnemySpatialGrid != null:
		var cryo_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var cryo_count: int = EnemySpatialGrid.query_radius_into(pylon.global_position, 160.0, cryo_buf)
		for idx in range(cryo_count):
			var enemy_node := cryo_buf[idx]
			if enemy_node.global_position.distance_squared_to(pylon.global_position) > r_sq:
				continue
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

			if ec != null:
				ec.apply_element(ElementalComponent.Element.CRYO, 1.0, "pylon_pulse", true, pylon)
				ec.apply_slow(0.40, 3.5)
			if hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
				hc.apply_superconduct_debuff(6.0)
				hc.apply_elemental_damage(30.0, ElementalComponent.Element.CRYO, false, true, false, false, false, "pylon_cryo")
		EnemySpatialGrid.release_query_buffer(cryo_buf)

	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_cryo_normal",
		"冰桩·超导寒雾",
		ElementalComponent.get_element_color(ElementalComponent.Element.CRYO),
		pylon
	)


func _cryo_ultimate(pylon: Node2D) -> void:
	var r_sq := 220.0 * 220.0
	if EnemySpatialGrid != null:
		var ult_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var ult_count: int = EnemySpatialGrid.query_radius_into(pylon.global_position, 220.0, ult_buf)
		for idx in range(ult_count):
			var enemy_node := ult_buf[idx]
			if enemy_node.global_position.distance_squared_to(pylon.global_position) > r_sq:
				continue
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

			if ec != null:
				ec.apply_element(ElementalComponent.Element.CRYO, 2.0, "pylon_pulse", true, pylon)
				ec.apply_freeze(2.5)
			if hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
				hc.next_lightning_double = true
				hc.apply_elemental_damage(75.0, ElementalComponent.Element.CRYO, false, true, false, false, false, "absolute_zero")
		EnemySpatialGrid.release_query_buffer(ult_buf)

	EventBus.hitstop_requested.emit(0.08, 0.055)
	EventBus.camera_shake_requested.emit(10.0, 0.25)
	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_cryo_ult",
		"绝对零度",
		ElementalComponent.get_element_color(ElementalComponent.Element.CRYO),
		pylon
	)


func _dendro_normal(pylon: Node2D) -> void:
	var is_enhanced := float(pylon.get("lush_buff_timer")) > 0.0
	var is_frost := float(pylon.get("frost_seed_buff_timer")) > 0.0
	var base_angle := randf() * TAU
	for i in range(2):
		var angle := base_angle + float(i) * PI + randf_range(-0.35, 0.35)
		var dist := randf_range(45.0, 65.0)
		var spawn_pos := pylon.global_position + Vector2.from_angle(angle) * dist
		var seed_node := _spawn_m2_scene(pylon, GRASS_SEED_SCENE_PATH)
		if seed_node != null and seed_node.has_method("setup"):
			seed_node.call("setup", spawn_pos, is_enhanced, is_frost, -1.0)

	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_dendro_normal",
		"草桩·结种",
		ElementalComponent.get_element_color(ElementalComponent.Element.DENDRO),
		pylon
	)


func _dendro_ultimate(pylon: Node2D) -> void:
	pylon.set("lush_buff_timer", 6.0)
	var is_frost := float(pylon.get("frost_seed_buff_timer")) > 0.0
	var seed_count := 8
	for i in range(seed_count):
		var angle := (TAU / float(seed_count)) * float(i)
		var spawn_pos := pylon.global_position + Vector2.from_angle(angle) * 85.0
		var seed_node := _spawn_m2_scene(pylon, GRASS_SEED_SCENE_PATH)
		if seed_node != null and seed_node.has_method("setup"):
			seed_node.call("setup", spawn_pos, true, is_frost, -1.0)

	EventBus.camera_shake_requested.emit(9.0, 0.24)
	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_dendro_ult",
		"繁茂喷发",
		ElementalComponent.get_element_color(ElementalComponent.Element.DENDRO),
		pylon
	)


func _anemo_normal(pylon: Node2D) -> void:
	var pull_r := 185.0
	var pull_r_sq := pull_r * pull_r
	var tree := pylon.get_tree()
	if tree != null:
		if EnemySpatialGrid != null:
			var anemo_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
			var anemo_count: int = EnemySpatialGrid.query_radius_into(pylon.global_position, pull_r, anemo_buf)
			for idx in range(anemo_count):
				var enemy_node := anemo_buf[idx]
				if enemy_node.global_position.distance_squared_to(pylon.global_position) > pull_r_sq:
					continue
				var is_dummy_target := false
				var ec: ElementalComponent = null
				var enemy_base := enemy_node as BaseEnemy
				if enemy_base != null:
					if enemy_base._is_dying:
						continue
					is_dummy_target = enemy_base.is_dummy
					ec = enemy_base.elemental_comp
				elif enemy_node is TestEnemy:
					var te := enemy_node as TestEnemy
					is_dummy_target = te.is_dummy
					ec = te.elemental_comp
				else:
					is_dummy_target = bool(enemy_node.get("is_dummy"))
					ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent

				if not is_dummy_target:
					var delta_vec := pylon.global_position - enemy_node.global_position
					var dist := delta_vec.length()
					if dist > 20.0:
						enemy_node.global_position += (delta_vec / dist) * minf(dist - 16.0, 72.0)
				if ec != null:
					ec.apply_element(ElementalComponent.Element.ANEMO, 1.0, "pylon_pulse", true, pylon)
			EnemySpatialGrid.release_query_buffer(anemo_buf)

		for seed_node in tree.get_nodes_in_group("dendro_cores"):
			var s := seed_node as Node2D
			if s != null and is_instance_valid(s) and s.global_position.distance_squared_to(pylon.global_position) <= pull_r_sq:
				if s.has_method("apply_pull"):
					s.call("apply_pull", pylon.global_position, 420.0, 0.25)

		for fb_node in tree.get_nodes_in_group("fireballs"):
			var fb := fb_node as Node2D
			if fb != null and is_instance_valid(fb) and fb.global_position.distance_squared_to(pylon.global_position) <= pull_r_sq:
				if fb.has_method("apply_pull"):
					fb.call("apply_pull", pylon.global_position, 420.0, 0.25)

	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_anemo_normal",
		"风桩·聚风扩散",
		ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO),
		pylon
	)


func _anemo_ultimate(pylon: Node2D) -> void:
	EventBus.hitstop_requested.emit(0.08, 0.055)
	EventBus.camera_shake_requested.emit(11.0, 0.30)
	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_anemo_ult",
		"染色风暴",
		ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO),
		pylon
	)
	var zone := _spawn_m2_scene(pylon, HAZARD_ZONE_SCENE_PATH)
	if zone != null:
		zone.global_position = pylon.global_position
		if zone.has_method("setup"):
			zone.call("setup", "TORNADO", 420.0, 5.0)


func _aoe_damage_and_element(
	pylon: Node2D,
	radius: float,
	dmg: float,
	elem: int,
	gauge: float,
	is_lightning: bool,
	reaction_tag: String,
	knockback_strength: float
) -> void:
	var r_sq := radius * radius
	if EnemySpatialGrid == null:
		return
	var aoe_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
	var aoe_count: int = EnemySpatialGrid.query_radius_into(pylon.global_position, radius, aoe_buf)
	for idx in range(aoe_count):
		var enemy_node := aoe_buf[idx]
		if enemy_node.global_position.distance_squared_to(pylon.global_position) > r_sq:
			continue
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

		if ec != null:
			ec.apply_element(elem, gauge, "pylon_pulse", true, pylon)
		if knockback_strength > 0.0 and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion():
			var delta_vec := enemy_node.global_position - pylon.global_position
			var dir := delta_vec.normalized() if delta_vec.length_squared() > 0.01 else Vector2.RIGHT
			if enemy_base != null:
				if not enemy_base._is_dying:
					enemy_base.apply_knockback(dir * knockback_strength)
			elif enemy_node is TestEnemy:
				(enemy_node as TestEnemy).apply_knockback(dir * knockback_strength)
			elif enemy_node.has_method("apply_knockback"):
				enemy_node.call("apply_knockback", dir * knockback_strength)
		if dmg > 0.0 and hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
			hc.apply_elemental_damage(dmg, elem, is_lightning, true, false, false, false, reaction_tag)
	EnemySpatialGrid.release_query_buffer(aoe_buf)


func _find_lunar_storm_target(pylon: Node2D) -> Node2D:
	if EnemySpatialGrid == null:
		return null
	var best_ec_target: Node2D = null
	var best_ec_dist := INF
	var closest_target: Node2D = null
	var closest_dist := INF
	for enemy_node in EnemySpatialGrid.get_active_enemies():
		var d := enemy_node.global_position.distance_squared_to(pylon.global_position)
		if d < closest_dist:
			closest_dist = d
			closest_target = enemy_node
		var ec: ElementalComponent = null
		if enemy_node is BaseEnemy:
			ec = (enemy_node as BaseEnemy).elemental_comp
		elif enemy_node is TestEnemy:
			ec = (enemy_node as TestEnemy).elemental_comp
		else:
			ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
		if ec != null and (ec.has_aura(ElementalComponent.Element.HYDRO) or ec.has_aura(ElementalComponent.Element.ELECTRO)):
			if d < best_ec_dist:
				best_ec_dist = d
				best_ec_target = enemy_node
	return best_ec_target if best_ec_target != null else closest_target


func _spawn_m2_scene(pylon: Node2D, scene_path: String) -> Node2D:
	if not pylon.is_inside_tree():
		return null
	if scene_path == GRASS_SEED_SCENE_PATH and ReactionResolver != null:
		return ReactionResolver.acquire_grass_seed(pylon.get_parent())
	if not ResourceLoader.exists(scene_path):
		return null
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate() as Node2D
	if inst == null:
		return null
	var host := _get_spawn_host(pylon)
	if host != null:
		host.add_child(inst)
	return inst


func _get_spawn_host(pylon: Node2D) -> Node:
	if not pylon.is_inside_tree():
		return null
	var tree := pylon.get_tree()
	if tree != null and tree.current_scene != null:
		return tree.current_scene
	if pylon.get_parent() != null:
		return pylon.get_parent()
	return pylon
