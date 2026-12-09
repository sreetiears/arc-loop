class_name ElementalComponent
extends Node
## 高等元素论核心组件：1U/2U 元素量与线性衰减、同元素取高值刷新、水雷共存、燃烧/冻结/激化状态及独立 ICD 接入。

enum Element {
	NONE = 0,
	ELECTRO = 1,
	PYRO = 2,
	HYDRO = 3,
	CRYO = 4,
	DENDRO = 5,
	ANEMO = 6,
}

const GAUGE_WEAK: float = 1.0
const GAUGE_STRONG: float = 2.0
const DECAY_RATE_WEAK: float = 1.0 / 9.5
const DECAY_RATE_STRONG: float = 2.0 / 12.0
const EC_TICK_INTERVAL: float = 1.0
const EC_TICK_CONSUMPTION: float = 0.4
const BURN_TICK_INTERVAL: float = 0.5
const AURA_EPSILON: float = 0.0001

# elem: int -> { "gauge": float, "decay_rate": float }
var auras: Dictionary = {}

var quicken_timer: float = 0.0
var freeze_timer: float = 0.0
var slow_timer: float = 0.0
var slow_amount: float = 0.0
var burning_timer: float = 0.0

var _ec_timer: float = 0.0
var _ec_recent_timer: float = 0.0
var _burning_tick_timer: float = 0.0
var _burning_tick_dmg: float = 18.0
var _icd_tracker: IcdTracker = null


static func get_element_name(elem: int) -> String:
	match elem:
		Element.ELECTRO:
			return "雷"
		Element.PYRO:
			return "火"
		Element.HYDRO:
			return "水"
		Element.CRYO:
			return "冰"
		Element.DENDRO:
			return "草"
		Element.ANEMO:
			return "风"
		_:
			return "无"


static func get_element_color(elem: int) -> Color:
	match elem:
		Element.ELECTRO:
			return Color(0.60, 0.44, 0.88, 1.0)
		Element.PYRO:
			return Color(0.90, 0.40, 0.22, 1.0)
		Element.HYDRO:
			return Color(0.26, 0.58, 0.86, 1.0)
		Element.CRYO:
			return Color(0.48, 0.78, 0.88, 1.0)
		Element.DENDRO:
			return Color(0.34, 0.72, 0.40, 1.0)
		Element.ANEMO:
			return Color(0.32, 0.76, 0.66, 1.0)
		_:
			return Color(0.84, 0.80, 0.72, 1.0)


func _ready() -> void:
	_resolve_icd_tracker()


func _process(delta: float) -> void:
	if delta <= 0.0:
		return

	if not auras.is_empty():
		var expired: Array[int] = []
		for elem_key in auras.keys():
			var entry: Dictionary = auras[elem_key]
			var next_gauge := float(entry["gauge"]) - float(entry["decay_rate"]) * delta
			if next_gauge <= AURA_EPSILON:
				expired.append(int(elem_key))
			else:
				entry["gauge"] = next_gauge
		for elem_id in expired:
			auras.erase(elem_id)

	if _ec_recent_timer > 0.0:
		_ec_recent_timer = maxf(0.0, _ec_recent_timer - delta)

	if has_aura(Element.HYDRO) and has_aura(Element.ELECTRO):
		_ec_timer += delta
		while _ec_timer >= EC_TICK_INTERVAL and has_aura(Element.HYDRO) and has_aura(Element.ELECTRO):
			_ec_timer -= EC_TICK_INTERVAL
			ReactionResolver.process_electro_charged_tick(get_parent(), self)
	else:
		_ec_timer = 0.0

	if quicken_timer > 0.0:
		quicken_timer = maxf(0.0, quicken_timer - delta)
	if freeze_timer > 0.0:
		freeze_timer = maxf(0.0, freeze_timer - delta)
	if slow_timer > 0.0:
		slow_timer = maxf(0.0, slow_timer - delta)
		if slow_timer <= 0.0:
			slow_amount = 0.0

	if burning_timer > 0.0:
		burning_timer = maxf(0.0, burning_timer - delta)
		_burning_tick_timer += delta
		while _burning_tick_timer >= BURN_TICK_INTERVAL:
			_burning_tick_timer -= BURN_TICK_INTERVAL
			set_or_refresh_aura(Element.PYRO, 0.5)
			var parent_node := get_parent()
			if parent_node != null:
				var hc := parent_node.get_node_or_null("HealthComponent") as HealthComponent
				if hc != null:
					hc.apply_elemental_damage(
						_burning_tick_dmg,
						Element.PYRO,
						false,
						false,
						false,
						false,
						false,
						"burning"
					)
		if burning_timer <= 0.0:
			_burning_tick_timer = 0.0


func _resolve_icd_tracker() -> IcdTracker:
	if _icd_tracker != null and is_instance_valid(_icd_tracker):
		return _icd_tracker
	var parent_node := get_parent()
	if parent_node != null:
		var sibling := parent_node.get_node_or_null("IcdTracker") as IcdTracker
		if sibling != null:
			_icd_tracker = sibling
			return _icd_tracker
	var child := get_node_or_null("IcdTracker") as IcdTracker
	if child != null:
		_icd_tracker = child
		return _icd_tracker
	var created := IcdTracker.new()
	created.name = "IcdTracker"
	add_child(created)
	_icd_tracker = created
	return _icd_tracker


func apply_element(
	element: int,
	gauge_u: float,
	source_key: String,
	bypass_icd: bool = false,
	source_node: Node = null
) -> Dictionary:
	var empty_reactions: Array[String] = []
	if element == Element.NONE or gauge_u <= AURA_EPSILON:
		return {
			"applied": false,
			"icd_passed": false,
			"reactions": empty_reactions,
			"infused_element": Element.NONE,
		}

	var icd_passed := true
	if not bypass_icd:
		var tracker := _resolve_icd_tracker()
		icd_passed = tracker.check_and_consume(source_key)

	if not icd_passed:
		return {
			"applied": false,
			"icd_passed": false,
			"reactions": empty_reactions,
			"infused_element": Element.NONE,
		}

	var res := ReactionResolver.apply_and_resolve(get_parent(), self, element, gauge_u, source_node, true)
	res["icd_passed"] = true
	return res


func apply_element_direct(
	element: int,
	gauge_u: float,
	allow_swirl_chain: bool = true,
	source_node: Node = null
) -> Dictionary:
	if element == Element.NONE or gauge_u <= AURA_EPSILON:
		var empty_reactions: Array[String] = []
		return {
			"applied": false,
			"icd_passed": true,
			"reactions": empty_reactions,
			"infused_element": Element.NONE,
		}
	var res := ReactionResolver.apply_and_resolve(get_parent(), self, element, gauge_u, source_node, allow_swirl_chain)
	res["icd_passed"] = true
	return res


func set_or_refresh_aura(elem: int, gauge: float) -> void:
	# 风元素永不作为常驻元素附着
	if elem == Element.NONE or elem == Element.ANEMO or gauge <= AURA_EPSILON:
		return

	var incoming_rate := DECAY_RATE_STRONG if gauge >= 1.5 else DECAY_RATE_WEAK
	if auras.has(elem):
		var entry: Dictionary = auras[elem]
		var cur_gauge := float(entry["gauge"])
		if gauge >= cur_gauge:
			entry["gauge"] = gauge
			entry["decay_rate"] = incoming_rate
	else:
		auras[elem] = {
			"gauge": gauge,
			"decay_rate": incoming_rate,
		}


func has_aura(elem: int) -> bool:
	return auras.has(elem) and float(auras[elem]["gauge"]) > AURA_EPSILON


func get_aura_gauge(elem: int) -> float:
	if not auras.has(elem):
		return 0.0
	return float(auras[elem]["gauge"])


func consume_aura(elem: int, amount: float) -> float:
	if not auras.has(elem) or amount <= 0.0:
		return 0.0
	var entry: Dictionary = auras[elem]
	var cur := float(entry["gauge"])
	var consumed := minf(cur, amount)
	var remaining := cur - consumed
	if remaining <= AURA_EPSILON:
		auras.erase(elem)
	else:
		entry["gauge"] = remaining
	return consumed


func get_active_elements() -> Array[int]:
	var result: Array[int] = []
	for elem_key in auras.keys():
		if float(auras[elem_key]["gauge"]) > AURA_EPSILON:
			result.append(int(elem_key))
	return result


func is_frozen() -> bool:
	return freeze_timer > 0.0


func has_quicken() -> bool:
	return quicken_timer > 0.0


func get_move_speed_multiplier() -> float:
	if freeze_timer > 0.0:
		return 0.0
	if slow_timer > 0.0:
		return clampf(1.0 - slow_amount, 0.0, 1.0)
	return 1.0


func apply_freeze(duration: float) -> void:
	if duration > 0.0:
		freeze_timer = maxf(freeze_timer, duration)


func apply_slow(amount: float, duration: float) -> void:
	if duration > 0.0 and amount > 0.0:
		slow_amount = maxf(slow_amount, clampf(amount, 0.0, 0.95))
		slow_timer = maxf(slow_timer, duration)


func apply_quicken(duration: float) -> void:
	if duration > 0.0:
		quicken_timer = maxf(quicken_timer, duration)


func apply_burning(duration: float, tick_dmg: float = 18.0) -> void:
	if duration > 0.0:
		burning_timer = maxf(burning_timer, duration)
		_burning_tick_dmg = tick_dmg


func can_trigger_immediate_ec() -> bool:
	return _ec_recent_timer <= 0.0


func mark_ec_triggered() -> void:
	_ec_recent_timer = 0.15
	_ec_timer = 0.0


func reset_for_pool() -> void:
	auras.clear()
	quicken_timer = 0.0
	freeze_timer = 0.0
	slow_timer = 0.0
	slow_amount = 0.0
	burning_timer = 0.0
	_ec_timer = 0.0
	_ec_recent_timer = 0.0
	_burning_tick_timer = 0.0
	_burning_tick_dmg = 18.0
	if _icd_tracker != null and is_instance_valid(_icd_tracker):
		_icd_tracker.reset_for_pool()
