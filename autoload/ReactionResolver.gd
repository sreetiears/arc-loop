extends Node
## 高等元素论反应裁决器：水雷共存、1:1 消耗、激化/燃烧/绽放/超绽放、风系扩散（火>水>雷>冰）及多桩大阵混合反应波。

const SWIRL_CONSUME: float = 0.5
const SWIRL_RADIUS: float = 140.0
const SWIRL_DAMAGE: float = 30.0
const OVERLOAD_RADIUS: float = 115.0
const OVERLOAD_DAMAGE: float = 48.0
const SUPERCONDUCT_RADIUS: float = 125.0
const SUPERCONDUCT_DAMAGE: float = 28.0
const EC_DAMAGE: float = 26.0
const VAPORIZE_DAMAGE: float = 52.0
const MELT_DAMAGE: float = 64.0
const AGGRAVATE_DAMAGE: float = 22.0
const SHATTER_DAMAGE: float = 35.0
const GRASS_SEED_SCENE_PATH: String = "res://scenes/world/GrassSeed.tscn"

const SWIRL_PRIORITY: Array[int] = [
	ElementalComponent.Element.PYRO,
	ElementalComponent.Element.HYDRO,
	ElementalComponent.Element.ELECTRO,
	ElementalComponent.Element.CRYO,
]

var sim_time: float = 0.0


func _process(delta: float) -> void:
	sim_time += delta


func apply_and_resolve(
	target: Node,
	elem_comp: ElementalComponent,
	incoming_elem: int,
	incoming_gauge: float,
	source_node: Node = null,
	allow_swirl_chain: bool = true
) -> Dictionary:
	var reactions: Array[String] = []
	var infused_elem: int = ElementalComponent.Element.NONE

	if elem_comp == null or incoming_elem == ElementalComponent.Element.NONE or incoming_gauge <= ElementalComponent.AURA_EPSILON:
		return {
			"applied": false,
			"reactions": reactions,
			"infused_element": infused_elem,
		}

	var target_pos := _get_node_pos(target)

	# 1. 风元素：永不常驻，触发扩散（按 火 > 水 > 雷 > 冰 优先级并支持水雷双扩散）
	if incoming_elem == ElementalComponent.Element.ANEMO:
		if not allow_swirl_chain:
			return {
				"applied": false,
				"reactions": reactions,
				"infused_element": infused_elem,
			}
		var swirled_elems: Array[int] = []
		for e in SWIRL_PRIORITY:
			if elem_comp.has_aura(e):
				swirled_elems.append(e)

		if swirled_elems.is_empty():
			return {
				"applied": false,
				"reactions": reactions,
				"infused_element": ElementalComponent.Element.NONE,
			}

		infused_elem = swirled_elems[0]
		for e in swirled_elems:
			elem_comp.consume_aura(e, SWIRL_CONSUME)
			trigger_swirl_at_point(target_pos, e, SWIRL_RADIUS, SWIRL_DAMAGE, target)
			reactions.append("swirl_%s" % ElementalComponent.get_element_name(e))

		return {
			"applied": true,
			"reactions": reactions,
			"infused_element": infused_elem,
		}

	var remaining := incoming_gauge

	# 2. 碎冰校验：雷或强冲击命中已冻结目标
	if incoming_elem == ElementalComponent.Element.ELECTRO and elem_comp.is_frozen():
		elem_comp.freeze_timer = 0.0
		_apply_superconduct_to_node(target, elem_comp)
		_deal_damage(target, SHATTER_DAMAGE, ElementalComponent.Element.ELECTRO, true, "shatter")
		EventBus.reaction_triggered.emit(
			target_pos,
			"shatter",
			"碎冰",
			ElementalComponent.get_element_color(ElementalComponent.Element.CRYO),
			target
		)
		reactions.append("shatter")

	# 3. 水雷共存（感电）：不立即互消，两者共存并立即跳电一次（含 0.15s 节流）
	var is_ec_pair := (
		(incoming_elem == ElementalComponent.Element.ELECTRO and elem_comp.has_aura(ElementalComponent.Element.HYDRO))
		or (incoming_elem == ElementalComponent.Element.HYDRO and elem_comp.has_aura(ElementalComponent.Element.ELECTRO))
	)
	if is_ec_pair:
		elem_comp.set_or_refresh_aura(incoming_elem, remaining)
		if elem_comp.can_trigger_immediate_ec():
			process_electro_charged_tick(target, elem_comp)
		reactions.append("electro_charged")
		return {
			"applied": true,
			"reactions": reactions,
			"infused_element": incoming_elem,
		}

	# 4. 超载（火 + 雷）：1:1 消耗 + 115px 爆炸与击退
	if remaining > ElementalComponent.AURA_EPSILON and _has_pair(elem_comp, incoming_elem, ElementalComponent.Element.PYRO, ElementalComponent.Element.ELECTRO):
		var other := ElementalComponent.Element.ELECTRO if incoming_elem == ElementalComponent.Element.PYRO else ElementalComponent.Element.PYRO
		var consumed := minf(remaining, elem_comp.get_aura_gauge(other))
		elem_comp.consume_aura(other, consumed)
		remaining -= consumed
		_trigger_overload(target, target_pos, source_node)
		reactions.append("overload")

	# 5. 超导（冰 + 雷）：1:1 消耗 + 125px 寒雾破甲 + 40% 减速
	if remaining > ElementalComponent.AURA_EPSILON and _has_pair(elem_comp, incoming_elem, ElementalComponent.Element.CRYO, ElementalComponent.Element.ELECTRO):
		var other := ElementalComponent.Element.ELECTRO if incoming_elem == ElementalComponent.Element.CRYO else ElementalComponent.Element.CRYO
		var consumed := minf(remaining, elem_comp.get_aura_gauge(other))
		elem_comp.consume_aura(other, consumed)
		remaining -= consumed
		_trigger_superconduct(target, target_pos)
		reactions.append("superconduct")

	# 6. 蒸发（火 + 水）：1:1 消耗 + 增幅爆发伤害
	if remaining > ElementalComponent.AURA_EPSILON and _has_pair(elem_comp, incoming_elem, ElementalComponent.Element.PYRO, ElementalComponent.Element.HYDRO):
		var other := ElementalComponent.Element.HYDRO if incoming_elem == ElementalComponent.Element.PYRO else ElementalComponent.Element.PYRO
		var consumed := minf(remaining, elem_comp.get_aura_gauge(other))
		elem_comp.consume_aura(other, consumed)
		remaining -= consumed
		_deal_damage(target, VAPORIZE_DAMAGE, incoming_elem, false, "vaporize")
		EventBus.reaction_triggered.emit(
			target_pos,
			"vaporize",
			"蒸发",
			Color(1.0, 0.58, 0.28, 1.0),
			target
		)
		reactions.append("vaporize")

	# 7. 融化（火 + 冰）：1:1 消耗 + 破盾高倍率爆发
	if remaining > ElementalComponent.AURA_EPSILON and _has_pair(elem_comp, incoming_elem, ElementalComponent.Element.PYRO, ElementalComponent.Element.CRYO):
		var other := ElementalComponent.Element.CRYO if incoming_elem == ElementalComponent.Element.PYRO else ElementalComponent.Element.PYRO
		var consumed := minf(remaining, elem_comp.get_aura_gauge(other))
		elem_comp.consume_aura(other, consumed)
		remaining -= consumed
		if target != null and is_instance_valid(target):
			var melt_hc := target.get_node_or_null("HealthComponent") as HealthComponent
			if melt_hc != null:
				melt_hc.crack_shield(4.0)
		_deal_damage(target, MELT_DAMAGE, incoming_elem, true, "melt")
		EventBus.reaction_triggered.emit(
			target_pos,
			"melt",
			"融化",
			Color(1.0, 0.48, 0.35, 1.0),
			target
		)
		reactions.append("melt")

	# 8. 冻结（水 + 冰）：1:1 消耗 + 1.8s 冻结定身
	if remaining > ElementalComponent.AURA_EPSILON and _has_pair(elem_comp, incoming_elem, ElementalComponent.Element.HYDRO, ElementalComponent.Element.CRYO):
		var other := ElementalComponent.Element.CRYO if incoming_elem == ElementalComponent.Element.HYDRO else ElementalComponent.Element.HYDRO
		var consumed := minf(remaining, elem_comp.get_aura_gauge(other))
		elem_comp.consume_aura(other, consumed)
		remaining -= consumed
		elem_comp.apply_freeze(1.8)
		EventBus.reaction_triggered.emit(
			target_pos,
			"freeze",
			"冻结",
			ElementalComponent.get_element_color(ElementalComponent.Element.CRYO),
			target
		)
		reactions.append("freeze")

	# 9. 原激化 / 超激化（草 + 雷）
	var quicken_triggered := false
	if remaining > ElementalComponent.AURA_EPSILON and _has_pair(elem_comp, incoming_elem, ElementalComponent.Element.DENDRO, ElementalComponent.Element.ELECTRO):
		var other := ElementalComponent.Element.ELECTRO if incoming_elem == ElementalComponent.Element.DENDRO else ElementalComponent.Element.DENDRO
		var consumed := minf(remaining, elem_comp.get_aura_gauge(other))
		elem_comp.consume_aura(other, consumed)
		remaining -= consumed
		elem_comp.apply_quicken(5.0)
		_deal_damage(target, AGGRAVATE_DAMAGE, ElementalComponent.Element.ELECTRO, false, "aggravate")
		EventBus.reaction_triggered.emit(
			target_pos,
			"aggravate",
			"激化",
			Color(0.45, 0.95, 0.60, 1.0),
			target
		)
		reactions.append("aggravate")
		quicken_triggered = true
	elif incoming_elem == ElementalComponent.Element.ELECTRO and elem_comp.has_quicken() and not quicken_triggered:
		elem_comp.apply_quicken(5.0)
		_deal_damage(target, AGGRAVATE_DAMAGE, ElementalComponent.Element.ELECTRO, false, "aggravate")
		EventBus.reaction_triggered.emit(
			target_pos,
			"aggravate",
			"超激化",
			Color(0.55, 0.98, 0.68, 1.0),
			target
		)
		reactions.append("aggravate")

	# 10. 燃烧（火 + 草）：1:1 消耗 + 2.0s 持续灼烧
	if remaining > ElementalComponent.AURA_EPSILON and _has_pair(elem_comp, incoming_elem, ElementalComponent.Element.PYRO, ElementalComponent.Element.DENDRO):
		var other := ElementalComponent.Element.DENDRO if incoming_elem == ElementalComponent.Element.PYRO else ElementalComponent.Element.PYRO
		var consumed := minf(remaining, elem_comp.get_aura_gauge(other))
		elem_comp.consume_aura(other, consumed)
		remaining -= consumed
		elem_comp.apply_burning(2.0, 18.0)
		EventBus.reaction_triggered.emit(
			target_pos,
			"burning",
			"燃烧",
			ElementalComponent.get_element_color(ElementalComponent.Element.PYRO),
			target
		)
		reactions.append("burning")

	# 11. 绽放（草 + 水）：1:1 消耗 + 生产草种子
	if remaining > ElementalComponent.AURA_EPSILON and _has_pair(elem_comp, incoming_elem, ElementalComponent.Element.DENDRO, ElementalComponent.Element.HYDRO):
		var other := ElementalComponent.Element.HYDRO if incoming_elem == ElementalComponent.Element.DENDRO else ElementalComponent.Element.DENDRO
		var consumed := minf(remaining, elem_comp.get_aura_gauge(other))
		elem_comp.consume_aura(other, consumed)
		remaining -= consumed
		_spawn_grass_seed_near(target, target_pos)
		EventBus.reaction_triggered.emit(
			target_pos,
			"bloom",
			"绽放",
			ElementalComponent.get_element_color(ElementalComponent.Element.DENDRO),
			target
		)
		reactions.append("bloom")

	# 12. 剩余元素量附着/刷新
	if remaining > ElementalComponent.AURA_EPSILON:
		elem_comp.set_or_refresh_aura(incoming_elem, remaining)

	return {
		"applied": true,
		"reactions": reactions,
		"infused_element": incoming_elem,
	}


func process_electro_charged_tick(target: Node, elem_comp: ElementalComponent) -> void:
	if elem_comp == null:
		return
	if not elem_comp.has_aura(ElementalComponent.Element.HYDRO) or not elem_comp.has_aura(ElementalComponent.Element.ELECTRO):
		return

	elem_comp.consume_aura(ElementalComponent.Element.HYDRO, ElementalComponent.EC_TICK_CONSUMPTION)
	elem_comp.consume_aura(ElementalComponent.Element.ELECTRO, ElementalComponent.EC_TICK_CONSUMPTION)
	elem_comp.mark_ec_triggered()

	var pos := _get_node_pos(target)
	_deal_damage(target, EC_DAMAGE, ElementalComponent.Element.ELECTRO, false, "electro_charged")
	EventBus.reaction_triggered.emit(
		pos,
		"electro_charged",
		"感电",
		Color(0.72, 0.56, 1.0, 1.0),
		target
	)


func trigger_swirl_at_point(
	origin: Vector2,
	element: int,
	radius: float = SWIRL_RADIUS,
	damage: float = SWIRL_DAMAGE,
	exclude_aura_target: Node = null
) -> void:
	var r_sq := radius * radius
	var hit_exclude := false
	var shred_active := GameManager != null and GameManager.has_upgrade("wind_viridescent_shred")
	for enemy in _get_enemies():
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		if enemy_node.global_position.distance_squared_to(origin) > r_sq:
			continue
		if shred_active:
			var hc := enemy_node.get_node_or_null("HealthComponent") as HealthComponent
			if hc != null:
				hc.apply_all_res_shred(6.0)
		_deal_damage(enemy_node, damage, element, false, "swirl")
		if enemy_node == exclude_aura_target:
			hit_exclude = true
			continue
		var ec := enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
		if ec != null:
			ec.apply_element_direct(element, ElementalComponent.GAUGE_WEAK, false, null)

	if exclude_aura_target != null and is_instance_valid(exclude_aura_target) and not hit_exclude:
		if shred_active:
			var ex_hc := exclude_aura_target.get_node_or_null("HealthComponent") as HealthComponent
			if ex_hc != null:
				ex_hc.apply_all_res_shred(6.0)
		_deal_damage(exclude_aura_target, damage, element, false, "swirl")

	EventBus.reaction_triggered.emit(
		origin,
		"swirl",
		"扩散",
		ElementalComponent.get_element_color(element),
		exclude_aura_target
	)


func trigger_mixed_polygon_wave(polygon: PackedVector2Array, pylons: Array) -> void:
	if polygon.size() < 3:
		return
	var unique_elems: Array[int] = []
	for p in pylons:
		if p == null or not is_instance_valid(p):
			continue
		var elem_val := int(p.get("element"))
		if elem_val != ElementalComponent.Element.NONE and not unique_elems.has(elem_val):
			unique_elems.append(elem_val)

	if unique_elems.size() < 2:
		return

	for enemy in _get_enemies():
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		if not _is_point_in_or_near_polygon(enemy_node.global_position, polygon, 24.0):
			continue
		var ec := enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
		if ec == null:
			continue
		for elem in unique_elems:
			ec.apply_element(elem, ElementalComponent.GAUGE_WEAK, "polygon_mixed_wave", true, null)


func _trigger_overload(target: Node, origin: Vector2, source_node: Node) -> void:
	var r_sq := OVERLOAD_RADIUS * OVERLOAD_RADIUS
	var hit_target := false
	for enemy in _get_enemies():
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		if enemy_node.global_position.distance_squared_to(origin) > r_sq:
			continue
		if enemy_node == target:
			hit_target = true
		var hc := enemy_node.get_node_or_null("HealthComponent") as HealthComponent
		if hc != null:
			hc.crack_shield(4.0)
		_deal_damage(enemy_node, OVERLOAD_DAMAGE, ElementalComponent.Element.PYRO, false, "overload")
		if enemy_node.has_method("apply_knockback"):
			var push_origin := _get_node_pos(source_node) if (source_node != null and enemy_node == target) else origin
			var delta_vec := enemy_node.global_position - push_origin
			var push_dir := delta_vec.normalized() if delta_vec.length_squared() > 0.01 else Vector2.RIGHT
			enemy_node.call("apply_knockback", push_dir * 320.0)

	if target != null and is_instance_valid(target) and not hit_target:
		var target_hc := target.get_node_or_null("HealthComponent") as HealthComponent
		if target_hc != null:
			target_hc.crack_shield(4.0)
		_deal_damage(target, OVERLOAD_DAMAGE, ElementalComponent.Element.PYRO, false, "overload")

	EventBus.reaction_triggered.emit(
		origin,
		"overload",
		"超载",
		ElementalComponent.get_element_color(ElementalComponent.Element.PYRO),
		target
	)


func _trigger_superconduct(target: Node, origin: Vector2) -> void:
	var r_sq := SUPERCONDUCT_RADIUS * SUPERCONDUCT_RADIUS
	var hit_target := false
	for enemy in _get_enemies():
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		if enemy_node.global_position.distance_squared_to(origin) > r_sq:
			continue
		if enemy_node == target:
			hit_target = true
		_deal_damage(enemy_node, SUPERCONDUCT_DAMAGE, ElementalComponent.Element.CRYO, false, "superconduct")
		var ec := enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
		_apply_superconduct_to_node(enemy_node, ec)

	if target != null and is_instance_valid(target) and not hit_target:
		_deal_damage(target, SUPERCONDUCT_DAMAGE, ElementalComponent.Element.CRYO, false, "superconduct")
		var target_ec := target.get_node_or_null("ElementalComponent") as ElementalComponent
		_apply_superconduct_to_node(target, target_ec)

	EventBus.reaction_triggered.emit(
		origin,
		"superconduct",
		"超导",
		ElementalComponent.get_element_color(ElementalComponent.Element.CRYO),
		target
	)


func _apply_superconduct_to_node(node: Node, elem_comp: ElementalComponent) -> void:
	if node == null or not is_instance_valid(node):
		return
	var hc := node.get_node_or_null("HealthComponent") as HealthComponent
	if hc != null:
		hc.apply_superconduct_debuff(6.0)
	if elem_comp != null:
		elem_comp.apply_slow(0.40, 3.5)


func _spawn_grass_seed_near(target: Node, origin: Vector2) -> void:
	if not ResourceLoader.exists(GRASS_SEED_SCENE_PATH):
		return
	var packed := load(GRASS_SEED_SCENE_PATH) as PackedScene
	if packed == null:
		return

	var host: Node = null
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		host = tree.current_scene
	elif target != null and target.get_parent() != null:
		host = target.get_parent()
	elif tree != null and tree.root != null:
		host = tree.root
	if host == null:
		return

	var angle := randf() * TAU
	var spawn_pos := origin + Vector2(cos(angle), sin(angle)) * 24.0
	var seed_node := packed.instantiate()
	host.add_child(seed_node)
	if seed_node.has_method("setup"):
		seed_node.call("setup", spawn_pos, false, false, -1.0)


func _deal_damage(
	target: Node,
	raw_dmg: float,
	element: int,
	bypass_shield: bool = false,
	reaction_tag: String = ""
) -> float:
	if target == null or not is_instance_valid(target):
		return 0.0
	var hc := target.get_node_or_null("HealthComponent") as HealthComponent
	if hc == null:
		return 0.0
	return hc.apply_elemental_damage(raw_dmg, element, false, false, false, false, bypass_shield, reaction_tag)


func _has_pair(elem_comp: ElementalComponent, incoming: int, a: int, b: int) -> bool:
	return (incoming == a and elem_comp.has_aura(b)) or (incoming == b and elem_comp.has_aura(a))


func _get_node_pos(node: Node) -> Vector2:
	if node != null and is_instance_valid(node) and node is Node2D:
		return (node as Node2D).global_position
	return Vector2.ZERO


func _get_enemies() -> Array:
	var tree := get_tree()
	if tree == null:
		return []
	return tree.get_nodes_in_group("enemies")


static func _is_point_in_or_near_polygon(point: Vector2, polygon: PackedVector2Array, edge_tolerance: float) -> bool:
	if Geometry2D.is_point_in_polygon(point, polygon):
		return true
	var tol_sq := edge_tolerance * edge_tolerance
	var count := polygon.size()
	for i in range(count):
		var a := polygon[i]
		var b := polygon[(i + 1) % count]
		var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
		if point.distance_squared_to(closest) <= tol_sq:
			return true
	return false
