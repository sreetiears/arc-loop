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

const INFUSED_ELEM_MASK: int = 7
const REACT_SWIRL: int = 1 << 3
const REACT_SHATTER: int = 1 << 4
const REACT_ELECTRO_CHARGED: int = 1 << 5
const REACT_OVERLOAD: int = 1 << 6
const REACT_SUPERCONDUCT: int = 1 << 7
const REACT_VAPORIZE: int = 1 << 8
const REACT_MELT: int = 1 << 9
const REACT_FREEZE: int = 1 << 10
const REACT_AGGRAVATE: int = 1 << 11
const REACT_BURNING: int = 1 << 12
const REACT_BLOOM: int = 1 << 13

const SWIRL_PRIORITY: Array[int] = [
	ElementalComponent.Element.PYRO,
	ElementalComponent.Element.HYDRO,
	ElementalComponent.Element.ELECTRO,
	ElementalComponent.Element.CRYO,
]

const _SWIRL_NAME_BY_ELEM: Array[String] = [
	"swirl_无",
	"swirl_雷",
	"swirl_火",
	"swirl_水",
	"swirl_冰",
	"swirl_草",
	"swirl_风",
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
	var packed := _resolve_reactions_core(
		target,
		elem_comp,
		incoming_elem,
		incoming_gauge,
		source_node,
		allow_swirl_chain,
		reactions
	)
	if packed < 0:
		return {
			"applied": false,
			"reactions": reactions,
			"infused_element": ElementalComponent.Element.NONE,
		}
	return {
		"applied": true,
		"reactions": reactions,
		"infused_element": packed & INFUSED_ELEM_MASK,
	}


## 零分配反应结算快路径：返回 -1 表示未附着；>= 0 时低 3 位为 infused_element，高位为 REACT_* 掩码。
func apply_and_resolve_fast(
	target: Node,
	elem_comp: ElementalComponent,
	incoming_elem: int,
	incoming_gauge: float,
	source_node: Node = null,
	allow_swirl_chain: bool = true
) -> int:
	return _resolve_reactions_core(
		target,
		elem_comp,
		incoming_elem,
		incoming_gauge,
		source_node,
		allow_swirl_chain,
		null
	)


func _resolve_reactions_core(
	target: Node,
	elem_comp: ElementalComponent,
	incoming_elem: int,
	incoming_gauge: float,
	source_node: Node,
	allow_swirl_chain: bool,
	out_reactions: Variant
) -> int:
	if elem_comp == null or incoming_elem == ElementalComponent.Element.NONE or incoming_gauge <= ElementalComponent.AURA_EPSILON:
		return -1

	var target_pos := _get_node_pos(target)

	# 1. 风元素：永不常驻，触发扩散（按 火 > 水 > 雷 > 冰 优先级并支持水雷双扩散）
	if incoming_elem == ElementalComponent.Element.ANEMO:
		if not allow_swirl_chain:
			return -1
		var swirl_mask: int = 0
		var infused_elem: int = ElementalComponent.Element.NONE
		for e in SWIRL_PRIORITY:
			if elem_comp.has_aura(e):
				swirl_mask |= (1 << e)
				if infused_elem == ElementalComponent.Element.NONE:
					infused_elem = e

		if swirl_mask == 0:
			return -1

		for e in SWIRL_PRIORITY:
			if (swirl_mask & (1 << e)) != 0:
				elem_comp.consume_aura(e, SWIRL_CONSUME)
				trigger_swirl_at_point(target_pos, e, SWIRL_RADIUS, SWIRL_DAMAGE, target)
				if out_reactions != null:
					out_reactions.append(_SWIRL_NAME_BY_ELEM[e])

		return infused_elem | REACT_SWIRL

	var remaining := incoming_gauge
	var reaction_mask: int = 0

	# 2. 碎冰校验：雷或强冲击命中已冻结目标（同步结算冰雷消耗，避免同帧叠加重复触发超导飘字）
	if incoming_elem == ElementalComponent.Element.ELECTRO and elem_comp.is_frozen():
		elem_comp.freeze_timer = 0.0
		if elem_comp.has_aura(ElementalComponent.Element.CRYO):
			var shatter_consumed := minf(remaining, elem_comp.get_aura_gauge(ElementalComponent.Element.CRYO))
			elem_comp.consume_aura(ElementalComponent.Element.CRYO, shatter_consumed)
			remaining -= shatter_consumed
		_apply_superconduct_to_node(target, elem_comp)
		_deal_damage(target, SHATTER_DAMAGE, ElementalComponent.Element.ELECTRO, true, "shatter")
		EventBus.reaction_triggered.emit(
			target_pos,
			"shatter",
			"碎冰",
			ElementalComponent.get_element_color(ElementalComponent.Element.CRYO),
			target
		)
		EventBus.impact_hitstop_requested.emit(
			target_pos,
			0,
			ElementalComponent.get_element_color(ElementalComponent.Element.CRYO),
			72.0,
			Vector2.ZERO
		)
		reaction_mask |= REACT_SHATTER
		if out_reactions != null:
			out_reactions.append("shatter")

	# 3. 水雷共存（感电）：不立即互消，两者共存并立即跳电一次（含 0.15s 节流）
	var is_ec_pair := (
		(incoming_elem == ElementalComponent.Element.ELECTRO and elem_comp.has_aura(ElementalComponent.Element.HYDRO))
		or (incoming_elem == ElementalComponent.Element.HYDRO and elem_comp.has_aura(ElementalComponent.Element.ELECTRO))
	)
	if is_ec_pair:
		elem_comp.set_or_refresh_aura(incoming_elem, remaining)
		if elem_comp.can_trigger_immediate_ec():
			process_electro_charged_tick(target, elem_comp)
		reaction_mask |= REACT_ELECTRO_CHARGED
		if out_reactions != null:
			out_reactions.append("electro_charged")
		return incoming_elem | reaction_mask

	# 4. 超载（火 + 雷）：1:1 消耗 + 115px 爆炸与击退
	if remaining > ElementalComponent.AURA_EPSILON and _has_pair(elem_comp, incoming_elem, ElementalComponent.Element.PYRO, ElementalComponent.Element.ELECTRO):
		var other := ElementalComponent.Element.ELECTRO if incoming_elem == ElementalComponent.Element.PYRO else ElementalComponent.Element.PYRO
		var consumed := minf(remaining, elem_comp.get_aura_gauge(other))
		elem_comp.consume_aura(other, consumed)
		remaining -= consumed
		_trigger_overload(target, target_pos, source_node)
		reaction_mask |= REACT_OVERLOAD
		if out_reactions != null:
			out_reactions.append("overload")

	# 5. 超导（冰 + 雷）：1:1 消耗 + 125px 寒雾破甲 + 40% 减速
	if remaining > ElementalComponent.AURA_EPSILON and _has_pair(elem_comp, incoming_elem, ElementalComponent.Element.CRYO, ElementalComponent.Element.ELECTRO):
		var other := ElementalComponent.Element.ELECTRO if incoming_elem == ElementalComponent.Element.CRYO else ElementalComponent.Element.CRYO
		var consumed := minf(remaining, elem_comp.get_aura_gauge(other))
		elem_comp.consume_aura(other, consumed)
		remaining -= consumed
		_trigger_superconduct(target, target_pos)
		reaction_mask |= REACT_SUPERCONDUCT
		if out_reactions != null:
			out_reactions.append("superconduct")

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
		reaction_mask |= REACT_VAPORIZE
		if out_reactions != null:
			out_reactions.append("vaporize")

	# 7. 融化（火 + 冰）：1:1 消耗 + 破盾高倍率爆发
	if remaining > ElementalComponent.AURA_EPSILON and _has_pair(elem_comp, incoming_elem, ElementalComponent.Element.PYRO, ElementalComponent.Element.CRYO):
		var other := ElementalComponent.Element.CRYO if incoming_elem == ElementalComponent.Element.PYRO else ElementalComponent.Element.PYRO
		var consumed := minf(remaining, elem_comp.get_aura_gauge(other))
		elem_comp.consume_aura(other, consumed)
		remaining -= consumed
		if target != null and is_instance_valid(target) and not (target is BaseEnemy and (target as BaseEnemy)._is_dying):
			var melt_hc := _get_health_comp(target)
			if melt_hc != null:
				melt_hc.crack_shield(4.0)
				melt_hc.apply_elemental_damage(MELT_DAMAGE, incoming_elem, false, false, false, false, true, "melt")
		EventBus.reaction_triggered.emit(
			target_pos,
			"melt",
			"融化",
			Color(1.0, 0.48, 0.35, 1.0),
			target
		)
		EventBus.impact_hitstop_requested.emit(
			target_pos,
			0,
			Color(1.0, 0.68, 0.28, 1.0),
			72.0,
			Vector2.ZERO
		)
		reaction_mask |= REACT_MELT
		if out_reactions != null:
			out_reactions.append("melt")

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
		reaction_mask |= REACT_FREEZE
		if out_reactions != null:
			out_reactions.append("freeze")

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
		reaction_mask |= REACT_AGGRAVATE
		if out_reactions != null:
			out_reactions.append("aggravate")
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
		reaction_mask |= REACT_AGGRAVATE
		if out_reactions != null:
			out_reactions.append("aggravate")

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
		reaction_mask |= REACT_BURNING
		if out_reactions != null:
			out_reactions.append("burning")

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
		reaction_mask |= REACT_BLOOM
		if out_reactions != null:
			out_reactions.append("bloom")

	# 12. 剩余元素量附着/刷新
	if remaining > ElementalComponent.AURA_EPSILON:
		elem_comp.set_or_refresh_aura(incoming_elem, remaining)

	return incoming_elem | reaction_mask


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
	var use_grid := EnemySpatialGrid != null
	var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if use_grid else ([] as Array[Node2D])
	var candidates: Array = query_buf if use_grid else _get_enemies()
	var cand_count: int = EnemySpatialGrid.query_radius_into(origin, radius, query_buf) if use_grid else candidates.size()

	for idx in range(cand_count):
		var enemy_node := candidates[idx] as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		if not use_grid and enemy_node.global_position.distance_squared_to(origin) > r_sq:
			continue

		var hc: HealthComponent = null
		var ec: ElementalComponent = null
		var enemy_base := enemy_node as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			hc = enemy_base.health_comp
			ec = enemy_base.elemental_comp
		else:
			var test_enemy := enemy_node as TestEnemy
			if test_enemy != null:
				hc = test_enemy.health_comp
				ec = test_enemy.elemental_comp
			else:
				hc = enemy_node.get_node_or_null("HealthComponent") as HealthComponent
				ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent

		if hc != null:
			if shred_active:
				hc.apply_all_res_shred(6.0)
			hc.apply_elemental_damage(damage, element, false, false, false, false, false, "swirl")
		if enemy_node == exclude_aura_target:
			hit_exclude = true
			continue
		if ec != null:
			ec.apply_element_direct_fast(element, ElementalComponent.GAUGE_WEAK, false, null)

	if use_grid:
		EnemySpatialGrid.release_query_buffer(query_buf)

	if exclude_aura_target != null and is_instance_valid(exclude_aura_target) and not hit_exclude:
		if not (exclude_aura_target is BaseEnemy and (exclude_aura_target as BaseEnemy)._is_dying):
			var ex_hc := _get_health_comp(exclude_aura_target)
			if ex_hc != null:
				if shred_active:
					ex_hc.apply_all_res_shred(6.0)
				ex_hc.apply_elemental_damage(damage, element, false, false, false, false, false, "swirl")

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
		var pylon := p as ElementalPylon
		var elem_val: int = pylon.element if pylon != null else int(p.get("element"))
		if elem_val != ElementalComponent.Element.NONE and not unique_elems.has(elem_val):
			unique_elems.append(elem_val)

	if unique_elems.size() < 2:
		return

	var use_grid := EnemySpatialGrid != null
	var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if use_grid else ([] as Array[Node2D])
	var candidates: Array = query_buf if use_grid else _get_enemies()
	var cand_count: int = 0
	if use_grid:
		var min_pt := polygon[0]
		var max_pt := polygon[0]
		for i in range(1, polygon.size()):
			var pt := polygon[i]
			min_pt.x = minf(min_pt.x, pt.x)
			min_pt.y = minf(min_pt.y, pt.y)
			max_pt.x = maxf(max_pt.x, pt.x)
			max_pt.y = maxf(max_pt.y, pt.y)
		var pad: float = 24.0 + EnemySpatialGrid.get_max_hit_radius()
		var aabb := Rect2(min_pt, max_pt - min_pt).grow(pad)
		cand_count = EnemySpatialGrid.query_aabb_into(aabb, query_buf)
	else:
		cand_count = candidates.size()

	for idx in range(cand_count):
		var enemy_node := candidates[idx] as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		var ec: ElementalComponent = null
		var enemy_base := enemy_node as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			ec = enemy_base.elemental_comp
		else:
			var test_enemy := enemy_node as TestEnemy
			if test_enemy != null:
				ec = test_enemy.elemental_comp
			else:
				ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
		if ec == null:
			continue
		if not _is_point_in_or_near_polygon(enemy_node.global_position, polygon, 24.0):
			continue
		for elem in unique_elems:
			ec.apply_element_fast(elem, ElementalComponent.GAUGE_WEAK, "polygon_mixed_wave", true, null)

	if use_grid:
		EnemySpatialGrid.release_query_buffer(query_buf)


func _trigger_overload(target: Node, origin: Vector2, source_node: Node) -> void:
	var r_sq := OVERLOAD_RADIUS * OVERLOAD_RADIUS
	var hit_target := false
	var hit_count := 0
	var hit_boss := false
	var last_push_dir := Vector2.ZERO
	var use_grid := EnemySpatialGrid != null
	var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if use_grid else ([] as Array[Node2D])
	var candidates: Array = query_buf if use_grid else _get_enemies()
	var cand_count: int = EnemySpatialGrid.query_radius_into(origin, OVERLOAD_RADIUS, query_buf) if use_grid else candidates.size()
	var source_pos := _get_node_pos(source_node) if source_node != null else origin

	for idx in range(cand_count):
		var enemy_node := candidates[idx] as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		if not use_grid and enemy_node.global_position.distance_squared_to(origin) > r_sq:
			continue

		var hc: HealthComponent = null
		var enemy_base := enemy_node as BaseEnemy
		var test_enemy: TestEnemy = null
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			hc = enemy_base.health_comp
			if enemy_base.is_boss:
				hit_boss = true
		else:
			test_enemy = enemy_node as TestEnemy
			if test_enemy != null:
				hc = test_enemy.health_comp
			else:
				hc = enemy_node.get_node_or_null("HealthComponent") as HealthComponent

		hit_count += 1
		if enemy_node == target:
			hit_target = true
		if hc != null:
			hc.crack_shield(4.0)
			hc.apply_elemental_damage(OVERLOAD_DAMAGE, ElementalComponent.Element.PYRO, false, false, false, false, false, "overload")

		var can_kb := enemy_base != null or test_enemy != null or (is_instance_valid(enemy_node) and enemy_node.has_method("apply_knockback"))
		if can_kb and is_instance_valid(enemy_node):
			var push_origin := source_pos if (source_node != null and enemy_node == target) else origin
			var delta_vec := enemy_node.global_position - push_origin
			var push_dir := delta_vec.normalized() if delta_vec.length_squared() > 0.01 else Vector2.RIGHT
			last_push_dir = push_dir
			var impulse := push_dir * 320.0
			if enemy_base != null:
				enemy_base.apply_knockback(impulse)
			elif test_enemy != null:
				test_enemy.apply_knockback(impulse)
			else:
				enemy_node.call("apply_knockback", impulse)

	if use_grid:
		EnemySpatialGrid.release_query_buffer(query_buf)

	if target != null and is_instance_valid(target) and not hit_target:
		if not (target is BaseEnemy and (target as BaseEnemy)._is_dying):
			hit_count += 1
			if target is BaseEnemy and (target as BaseEnemy).is_boss:
				hit_boss = true
			var target_hc := _get_health_comp(target)
			if target_hc != null:
				target_hc.crack_shield(4.0)
				target_hc.apply_elemental_damage(OVERLOAD_DAMAGE, ElementalComponent.Element.PYRO, false, false, false, false, false, "overload")

	EventBus.reaction_triggered.emit(
		origin,
		"overload",
		"超载",
		ElementalComponent.get_element_color(ElementalComponent.Element.PYRO),
		target
	)
	var tier := 1 if (hit_count >= 2 or hit_boss) else 0
	EventBus.impact_hitstop_requested.emit(
		origin,
		tier,
		Color(1.0, 0.48, 0.16, 1.0),
		OVERLOAD_RADIUS,
		last_push_dir
	)


func _trigger_superconduct(target: Node, origin: Vector2) -> void:
	var r_sq := SUPERCONDUCT_RADIUS * SUPERCONDUCT_RADIUS
	var hit_target := false
	var use_grid := EnemySpatialGrid != null
	var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if use_grid else ([] as Array[Node2D])
	var candidates: Array = query_buf if use_grid else _get_enemies()
	var cand_count: int = EnemySpatialGrid.query_radius_into(origin, SUPERCONDUCT_RADIUS, query_buf) if use_grid else candidates.size()

	for idx in range(cand_count):
		var enemy_node := candidates[idx] as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		if not use_grid and enemy_node.global_position.distance_squared_to(origin) > r_sq:
			continue

		var hc: HealthComponent = null
		var ec: ElementalComponent = null
		var enemy_base := enemy_node as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			hc = enemy_base.health_comp
			ec = enemy_base.elemental_comp
		else:
			var test_enemy := enemy_node as TestEnemy
			if test_enemy != null:
				hc = test_enemy.health_comp
				ec = test_enemy.elemental_comp
			else:
				hc = enemy_node.get_node_or_null("HealthComponent") as HealthComponent
				ec = enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent

		if enemy_node == target:
			hit_target = true
		if hc != null:
			hc.apply_elemental_damage(SUPERCONDUCT_DAMAGE, ElementalComponent.Element.CRYO, false, false, false, false, false, "superconduct")
			if is_instance_valid(hc):
				hc.apply_superconduct_debuff(6.0)
		if ec != null and is_instance_valid(ec):
			ec.apply_slow(0.40, 3.5)

	if use_grid:
		EnemySpatialGrid.release_query_buffer(query_buf)

	if target != null and is_instance_valid(target) and not hit_target:
		if not (target is BaseEnemy and (target as BaseEnemy)._is_dying):
			var target_hc := _get_health_comp(target)
			if target_hc != null:
				target_hc.apply_elemental_damage(SUPERCONDUCT_DAMAGE, ElementalComponent.Element.CRYO, false, false, false, false, false, "superconduct")
				if is_instance_valid(target_hc):
					target_hc.apply_superconduct_debuff(6.0)
			var target_ec := _get_elemental_comp(target)
			if target_ec != null:
				target_ec.apply_slow(0.40, 3.5)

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
	var hc := _get_health_comp(node)
	if hc != null:
		hc.apply_superconduct_debuff(6.0)
	if elem_comp != null:
		elem_comp.apply_slow(0.40, 3.5)


func acquire_grass_seed(parent_host: Node = null) -> Node2D:
	var tree := get_tree()
	var scene: Node = tree.current_scene if tree != null else null
	if scene != null and is_instance_valid(scene):
		var pool := scene.get_node_or_null("ObjectPool") as ObjectPool
		if pool == null:
			pool = scene.get_node_or_null("_ReactionObjectPool") as ObjectPool
			if pool == null:
				pool = ObjectPool.new()
				pool.name = "_ReactionObjectPool"
				scene.add_child(pool)
				pool.register_pool("grass_seed", GRASS_SEED_SCENE_PATH, 8, scene)
		if not pool.has_pool("grass_seed"):
			pool.register_pool("grass_seed", GRASS_SEED_SCENE_PATH, 8, scene)
		var pooled_seed := pool.acquire("grass_seed") as Node2D
		if pooled_seed != null:
			return pooled_seed

	if not ResourceLoader.exists(GRASS_SEED_SCENE_PATH):
		return null
	var packed := load(GRASS_SEED_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	var seed_node := packed.instantiate() as Node2D
	if seed_node == null:
		return null
	var host := parent_host
	if host == null or not is_instance_valid(host):
		if scene != null and is_instance_valid(scene):
			host = scene
		elif tree != null and tree.root != null:
			host = tree.root
	if host != null and is_instance_valid(host):
		host.add_child(seed_node)
	return seed_node


func _spawn_grass_seed_near(target: Node, origin: Vector2) -> void:
	var parent_host: Node = target.get_parent() if (target != null and is_instance_valid(target)) else null
	var seed_node := acquire_grass_seed(parent_host)
	if seed_node == null:
		return

	var angle := randf() * TAU
	var spawn_pos := origin + Vector2(cos(angle), sin(angle)) * 24.0
	if seed_node is GrassSeed:
		(seed_node as GrassSeed).setup(spawn_pos, false, false, -1.0)
	elif seed_node.has_method("setup"):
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
	if target is BaseEnemy and (target as BaseEnemy)._is_dying:
		return 0.0
	var hc := _get_health_comp(target)
	if hc == null:
		return 0.0
	return hc.apply_elemental_damage(raw_dmg, element, false, false, false, false, bypass_shield, reaction_tag)


func _get_health_comp(target: Node) -> HealthComponent:
	if target == null or not is_instance_valid(target):
		return null
	var enemy_base := target as BaseEnemy
	if enemy_base != null:
		if enemy_base.health_comp != null:
			return enemy_base.health_comp
		return target.get_node_or_null("HealthComponent") as HealthComponent
	var test_enemy := target as TestEnemy
	if test_enemy != null:
		if test_enemy.health_comp != null:
			return test_enemy.health_comp
		return target.get_node_or_null("HealthComponent") as HealthComponent
	return target.get_node_or_null("HealthComponent") as HealthComponent


func _get_elemental_comp(target: Node) -> ElementalComponent:
	if target == null or not is_instance_valid(target):
		return null
	var enemy_base := target as BaseEnemy
	if enemy_base != null:
		if enemy_base.elemental_comp != null:
			return enemy_base.elemental_comp
		return target.get_node_or_null("ElementalComponent") as ElementalComponent
	var test_enemy := target as TestEnemy
	if test_enemy != null:
		if test_enemy.elemental_comp != null:
			return test_enemy.elemental_comp
		return target.get_node_or_null("ElementalComponent") as ElementalComponent
	return target.get_node_or_null("ElementalComponent") as ElementalComponent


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
