extends RefCounted
## 五大元素桩的常规充能与满格终极爆发技能实现。

const FIREBALL_SCENE_PATH: String = "res://scenes/world/BouncingFireball.tscn"
const HAZARD_ZONE_SCENE_PATH: String = "res://scenes/world/ElementalHazardZone.tscn"
const LUNAR_CLOUD_SCENE_PATH: String = "res://scenes/world/LunarStormCloud.tscn"
const GRASS_SEED_SCENE_PATH: String = "res://scenes/world/GrassSeed.tscn"

const BOUNCING_FIREBALL_SCENE: PackedScene = preload("res://scenes/world/BouncingFireball.tscn")
const HAZARD_ZONE_SCENE: PackedScene = preload("res://scenes/world/ElementalHazardZone.tscn")
const LUNAR_CLOUD_SCENE: PackedScene = preload("res://scenes/world/LunarStormCloud.tscn")
const GRASS_SEED_SCENE: PackedScene = preload("res://scenes/world/GrassSeed.tscn")

const MAX_PYRO_TARGETS: int = 5
const PYRO_LOCK_RANGE: float = 360.0
const PYRO_NORMAL_BLAST_RADIUS: float = 72.0
const PYRO_NORMAL_CHAIN_RADIUS: float = 95.0
const PYRO_NORMAL_DAMAGE: float = 48.0
const PYRO_NORMAL_CHAIN_DAMAGE: float = 62.0
const PYRO_NORMAL_SELF_DAMAGE: float = 4.0
const PYRO_ULT_RADIUS: float = 320.0
const PYRO_ULT_DAMAGE: float = 135.0
const PYRO_ULT_SELF_DAMAGE: float = 8.0

var _top_pos: PackedVector2Array = PackedVector2Array()
var _top_dist_sq: PackedFloat64Array = PackedFloat64Array()


func _init() -> void:
	_top_pos.resize(MAX_PYRO_TARGETS)
	_top_dist_sq.resize(MAX_PYRO_TARGETS)


func execute_normal(pylon: Node2D, elem_override: int = -1) -> void:
	var elem := elem_override if elem_override >= 0 else int(pylon.get("element"))
	match elem:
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


func execute_ultimate(pylon: Node2D, elem_override: int = -1) -> void:
	var elem := elem_override if elem_override >= 0 else int(pylon.get("element"))
	match elem:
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

	var pylon_pos := pylon.global_position
	var found_count := 0
	var range_sq := PYRO_LOCK_RANGE * PYRO_LOCK_RANGE
	if EnemySpatialGrid != null:
		var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var cand_count: int = EnemySpatialGrid.query_radius_into(pylon_pos, PYRO_LOCK_RANGE, query_buf)
		for idx in range(cand_count):
			var enemy_node := query_buf[idx]
			if not _is_valid_blast_enemy(enemy_node):
				continue
			var enemy_pos := enemy_node.global_position
			var d_sq := enemy_pos.distance_squared_to(pylon_pos)
			if d_sq > range_sq:
				continue
			if found_count < max_targets or d_sq < _top_dist_sq[found_count - 1]:
				var insert_idx := found_count if found_count < max_targets else max_targets - 1
				while insert_idx > 0 and d_sq < _top_dist_sq[insert_idx - 1]:
					if insert_idx < max_targets:
						_top_dist_sq[insert_idx] = _top_dist_sq[insert_idx - 1]
						_top_pos[insert_idx] = _top_pos[insert_idx - 1]
					insert_idx -= 1
				_top_dist_sq[insert_idx] = d_sq
				_top_pos[insert_idx] = enemy_pos
				if found_count < max_targets:
					found_count += 1
		EnemySpatialGrid.release_query_buffer(query_buf)

	if found_count == 0:
		pylon.set("_last_normal_blast_count", 1)
		_detonate_pyro_blast(
			pylon,
			pylon_pos,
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
		pylon.set("_last_normal_blast_count", found_count)
		for i in range(found_count):
			_detonate_pyro_blast(
				pylon,
				_top_pos[i],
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
	var pyro_normal_tier := 1 if found_count >= 3 else 0
	EventBus.impact_hitstop_requested.emit(
		pylon_pos,
		pyro_normal_tier,
		Color(1.0, 0.50, 0.18, 1.0),
		blast_radius + 36.0,
		Vector2.ZERO
	)
	EventBus.reaction_triggered.emit(
		pylon_pos,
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
	EventBus.impact_hitstop_requested.emit(
		pylon.global_position,
		3,
		Color(1.0, 0.52, 0.18, 1.0),
		PYRO_ULT_RADIUS,
		Vector2.ZERO
	)
	EventBus.cinematic_closeup_requested.emit(
		pylon.global_position,
		1.06,
		0.45,
		0.24,
		1,
		Color(1.0, 0.52, 0.18, 1.0),
		"核爆超载"
	)
	EventBus.hitstop_requested.emit(0.08, 0.06)
	EventBus.camera_shake_requested.emit(12.0, 0.30)
	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_pyro_ult",
		"核爆超载",
		ElementalComponent.get_element_color(ElementalComponent.Element.PYRO),
		pylon
	)
	var zone := _acquire_pooled_scene(pylon, "hazard_zone", HAZARD_ZONE_SCENE)
	if zone != null:
		zone.global_position = pylon.global_position
		if zone is ElementalHazardZone:
			(zone as ElementalHazardZone).setup("FIRE_FIELD", 185.0, 4.0)
		elif zone.has_method("setup"):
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
				ec.apply_element_fast(ElementalComponent.Element.PYRO, gauge, "pylon_pulse", true, pylon)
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
	if tree != null and player_self_dmg > 0.0 and tree.get_node_count_in_group("player") > 0:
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
	if not is_ult and VFXManager != null and pylon.is_inside_tree():
		VFXManager.spawn_shader_burst(
			center,
			0,
			radius * 0.88,
			Color(0.96, 0.34, 0.14, 1.0),
			Color(1.0, 0.86, 0.42, 1.0),
			0.26,
			8,
			0.46
		)


func _hydro_normal(pylon: Node2D) -> void:
	_aoe_damage_and_element(pylon, 145.0, 0.0, ElementalComponent.Element.HYDRO, 1.0, false, "hydro_puddle", 0.0)
	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_hydro_normal",
		"水桩·导电水洼",
		ElementalComponent.get_element_color(ElementalComponent.Element.HYDRO),
		pylon
	)
	var zone := _acquire_pooled_scene(pylon, "hazard_zone", HAZARD_ZONE_SCENE)
	if zone != null:
		zone.global_position = pylon.global_position
		if zone is ElementalHazardZone:
			(zone as ElementalHazardZone).setup("WATER_PUDDLE", 145.0, 4.0)
		elif zone.has_method("setup"):
			zone.call("setup", "WATER_PUDDLE", 145.0, 4.0)


func _hydro_ultimate(pylon: Node2D) -> void:
	var target := _find_lunar_storm_target(pylon)
	EventBus.impact_hitstop_requested.emit(
		pylon.global_position,
		2,
		Color(0.65, 0.90, 1.0, 1.0),
		180.0,
		Vector2.ZERO
	)
	EventBus.hitstop_requested.emit(0.08, 0.055)
	EventBus.camera_shake_requested.emit(8.0, 0.22)
	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_hydro_ult",
		"月感电·雷暴云",
		Color(0.65, 0.90, 1.0, 1.0),
		pylon
	)
	var cloud := _instantiate_scene(pylon, LUNAR_CLOUD_SCENE)
	if cloud != null:
		cloud.global_position = pylon.global_position + Vector2(0.0, -42.0)
		if cloud is LunarStormCloud:
			(cloud as LunarStormCloud).setup(target, pylon.global_position, 6.0, 1.5)
		elif cloud.has_method("setup"):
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
				ec.apply_element_fast(ElementalComponent.Element.CRYO, 1.0, "pylon_pulse", true, pylon)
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
				ec.apply_element_fast(ElementalComponent.Element.CRYO, 2.0, "pylon_pulse", true, pylon)
				ec.apply_freeze(2.5)
			if hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
				hc.next_lightning_double = true
				hc.apply_elemental_damage(75.0, ElementalComponent.Element.CRYO, false, true, false, false, false, "absolute_zero")
		EnemySpatialGrid.release_query_buffer(ult_buf)

	EventBus.impact_hitstop_requested.emit(
		pylon.global_position,
		2,
		Color(0.45, 0.92, 1.0, 1.0),
		220.0,
		Vector2.ZERO
	)
	EventBus.cinematic_closeup_requested.emit(
		pylon.global_position,
		1.05,
		0.48,
		0.22,
		1,
		Color(0.45, 0.92, 1.0, 1.0),
		"绝对零度"
	)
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
		var seed_node := _acquire_grass_seed(pylon)
		if seed_node is GrassSeed:
			(seed_node as GrassSeed).setup(spawn_pos, is_enhanced, is_frost, -1.0)
		elif seed_node != null and seed_node.has_method("setup"):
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
		var seed_node := _acquire_grass_seed(pylon)
		if seed_node is GrassSeed:
			(seed_node as GrassSeed).setup(spawn_pos, true, is_frost, -1.0)
		elif seed_node != null and seed_node.has_method("setup"):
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
					ec.apply_element_fast(ElementalComponent.Element.ANEMO, 1.0, "pylon_pulse", true, pylon)
			EnemySpatialGrid.release_query_buffer(anemo_buf)

		if tree.get_node_count_in_group("dendro_cores") > 0:
			for seed_node in tree.get_nodes_in_group("dendro_cores"):
				var s := seed_node as Node2D
				if s != null and is_instance_valid(s) and s.global_position.distance_squared_to(pylon.global_position) <= pull_r_sq:
					if s is GrassSeed:
						(s as GrassSeed).apply_pull(pylon.global_position, 420.0, 0.25)
					elif s.has_method("apply_pull"):
						s.call("apply_pull", pylon.global_position, 420.0, 0.25)

		if tree.get_node_count_in_group("fireballs") > 0:
			for fb_node in tree.get_nodes_in_group("fireballs"):
				var fb := fb_node as Node2D
				if fb != null and is_instance_valid(fb) and fb.global_position.distance_squared_to(pylon.global_position) <= pull_r_sq:
					if fb is BouncingFireball:
						(fb as BouncingFireball).apply_pull(pylon.global_position, 420.0, 0.25)
					elif fb.has_method("apply_pull"):
						fb.call("apply_pull", pylon.global_position, 420.0, 0.25)

	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_anemo_normal",
		"风桩·聚风扩散",
		ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO),
		pylon
	)


func _anemo_ultimate(pylon: Node2D) -> void:
	EventBus.impact_hitstop_requested.emit(
		pylon.global_position,
		2,
		Color(0.38, 0.95, 0.78, 1.0),
		220.0,
		Vector2.ZERO
	)
	EventBus.cinematic_closeup_requested.emit(
		pylon.global_position,
		1.05,
		0.50,
		0.22,
		1,
		Color(0.38, 0.95, 0.78, 1.0),
		"染色风暴"
	)
	EventBus.hitstop_requested.emit(0.08, 0.055)
	EventBus.camera_shake_requested.emit(11.0, 0.30)
	EventBus.reaction_triggered.emit(
		pylon.global_position,
		"pylon_anemo_ult",
		"染色风暴",
		ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO),
		pylon
	)
	var zone := _acquire_pooled_scene(pylon, "hazard_zone", HAZARD_ZONE_SCENE)
	if zone != null:
		zone.global_position = pylon.global_position
		if zone is ElementalHazardZone:
			(zone as ElementalHazardZone).setup("TORNADO", 420.0, 5.0)
		elif zone.has_method("setup"):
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
			ec.apply_element_fast(elem, gauge, "pylon_pulse", true, pylon)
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
	var pylon_pos := pylon.global_position
	for enemy_node in EnemySpatialGrid.get_active_enemies_ref():
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		var enemy_base := enemy_node as BaseEnemy
		if enemy_base != null and enemy_base._is_dying:
			continue
		var d := enemy_node.global_position.distance_squared_to(pylon_pos)
		if d < closest_dist:
			closest_dist = d
			closest_target = enemy_node
		var ec: ElementalComponent = null
		if enemy_base != null:
			ec = enemy_base.elemental_comp
		elif enemy_node is TestEnemy:
			ec = (enemy_node as TestEnemy).elemental_comp
		else:
			ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
		if ec != null and (ec.has_aura(ElementalComponent.Element.HYDRO) or ec.has_aura(ElementalComponent.Element.ELECTRO)):
			if d < best_ec_dist:
				best_ec_dist = d
				best_ec_target = enemy_node
	return best_ec_target if best_ec_target != null else closest_target


func _acquire_grass_seed(pylon: Node2D) -> Node2D:
	if not pylon.is_inside_tree():
		return null
	if ReactionResolver != null:
		return ReactionResolver.acquire_grass_seed(pylon.get_parent())
	return _instantiate_scene(pylon, GRASS_SEED_SCENE)


func _acquire_pooled_scene(pylon: Node2D, pool_key: String, packed_scene: PackedScene) -> Node2D:
	if not pylon.is_inside_tree() or packed_scene == null:
		return null
	var host := _get_spawn_host(pylon)
	if host == null:
		return null
	var pool := _resolve_object_pool(pylon, host)
	if pool != null:
		if not pool.has_pool(pool_key):
			pool.register_pool(pool_key, packed_scene, 0, host)
		return pool.acquire(pool_key) as Node2D
	return _instantiate_scene(pylon, packed_scene)


func _instantiate_scene(pylon: Node2D, packed_scene: PackedScene) -> Node2D:
	if not pylon.is_inside_tree() or packed_scene == null:
		return null
	var inst := packed_scene.instantiate() as Node2D
	if inst == null:
		return null
	var host := _get_spawn_host(pylon)
	if host != null:
		host.add_child(inst)
	return inst


func _resolve_object_pool(pylon: Node2D, host: Node) -> ObjectPool:
	var tree := pylon.get_tree()
	if tree != null and tree.current_scene != null and is_instance_valid(tree.current_scene):
		var scene_pool := tree.current_scene.get_node_or_null("ObjectPool") as ObjectPool
		if scene_pool != null:
			return scene_pool
	if host != null and is_instance_valid(host):
		var host_pool := host.get_node_or_null("ObjectPool") as ObjectPool
		if host_pool != null:
			return host_pool
	return null


func _spawn_m2_scene(pylon: Node2D, scene_path: String) -> Node2D:
	if scene_path == GRASS_SEED_SCENE_PATH:
		return _acquire_grass_seed(pylon)
	if scene_path == HAZARD_ZONE_SCENE_PATH:
		return _acquire_pooled_scene(pylon, "hazard_zone", HAZARD_ZONE_SCENE)
	if scene_path == FIREBALL_SCENE_PATH:
		return _acquire_pooled_scene(pylon, "bouncing_fireball", BOUNCING_FIREBALL_SCENE)
	if scene_path == LUNAR_CLOUD_SCENE_PATH:
		return _instantiate_scene(pylon, LUNAR_CLOUD_SCENE)
	if not pylon.is_inside_tree() or not ResourceLoader.exists(scene_path):
		return null
	var packed := load(scene_path) as PackedScene
	return _instantiate_scene(pylon, packed)


func _get_spawn_host(pylon: Node2D) -> Node:
	if not pylon.is_inside_tree():
		return null
	var tree := pylon.get_tree()
	if tree != null and tree.current_scene != null:
		return tree.current_scene
	if pylon.get_parent() != null:
		return pylon.get_parent()
	return pylon
