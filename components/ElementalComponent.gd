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
const ELEMENT_COUNT: int = 7
const EC_AURA_MASK: int = (1 << Element.HYDRO) | (1 << Element.ELECTRO)

var _aura_gauges: PackedFloat32Array = PackedFloat32Array()
var _aura_decay_rates: PackedFloat32Array = PackedFloat32Array()
var _aura_mask: int = 0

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
var _cached_health_comp: HealthComponent = null
var _cached_health_parent: Node = null
var _process_active: bool = false


func _init() -> void:
	_aura_gauges.resize(ELEMENT_COUNT)
	_aura_decay_rates.resize(ELEMENT_COUNT)
	for i in range(ELEMENT_COUNT):
		_aura_gauges[i] = 0.0
		_aura_decay_rates[i] = 0.0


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
			return Color(0.68, 0.34, 0.98, 1.0)
		Element.PYRO:
			return Color(1.00, 0.32, 0.14, 1.0)
		Element.HYDRO:
			return Color(0.14, 0.46, 0.98, 1.0)
		Element.CRYO:
			return Color(0.74, 0.94, 1.00, 1.0)
		Element.DENDRO:
			return Color(0.32, 0.88, 0.28, 1.0)
		Element.ANEMO:
			return Color(0.18, 0.90, 0.72, 1.0)
		_:
			return Color(0.86, 0.82, 0.74, 1.0)


static func get_element_core_color(elem: int) -> Color:
	match elem:
		Element.ELECTRO:
			return Color(1.00, 0.96, 0.72, 1.0)
		Element.PYRO:
			return Color(1.00, 0.90, 0.44, 1.0)
		Element.HYDRO:
			return Color(0.84, 0.96, 1.00, 1.0)
		Element.CRYO:
			return Color(0.98, 1.00, 1.00, 1.0)
		Element.DENDRO:
			return Color(0.92, 1.00, 0.48, 1.0)
		Element.ANEMO:
			return Color(0.90, 1.00, 0.97, 1.0)
		_:
			return Color(0.98, 0.96, 0.92, 1.0)


func _ready() -> void:
	_resolve_icd_tracker()
	_resolve_health_component()
	_process_active = false
	set_process(false)
	_sync_process_state()


func _has_active_state() -> bool:
	return (
		_aura_mask != 0
		or quicken_timer > 0.0
		or freeze_timer > 0.0
		or slow_timer > 0.0
		or burning_timer > 0.0
		or _ec_recent_timer > 0.0
	)


func _sync_process_state() -> void:
	var want := _has_active_state()
	if want != _process_active:
		_process_active = want
		set_process(want)


func _process(delta: float) -> void:
	if (
		_aura_mask == 0
		and quicken_timer <= 0.0
		and freeze_timer <= 0.0
		and slow_timer <= 0.0
		and burning_timer <= 0.0
		and _ec_recent_timer <= 0.0
	):
		if _process_active:
			_process_active = false
			set_process(false)
		return
	if delta <= 0.0:
		return

	if _aura_mask != 0:
		for elem in range(1, ELEMENT_COUNT):
			var bit := 1 << elem
			if (_aura_mask & bit) != 0:
				var next_gauge := _aura_gauges[elem] - _aura_decay_rates[elem] * delta
				if next_gauge <= AURA_EPSILON:
					_aura_gauges[elem] = 0.0
					_aura_decay_rates[elem] = 0.0
					_aura_mask &= ~bit
				else:
					_aura_gauges[elem] = next_gauge

	if _ec_recent_timer > 0.0:
		_ec_recent_timer = maxf(0.0, _ec_recent_timer - delta)

	if (_aura_mask & EC_AURA_MASK) == EC_AURA_MASK:
		_ec_timer += delta
		while _ec_timer >= EC_TICK_INTERVAL and (_aura_mask & EC_AURA_MASK) == EC_AURA_MASK:
			_ec_timer -= EC_TICK_INTERVAL
			if ReactionResolver != null:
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
			var hc := _resolve_health_component()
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

	if not _has_active_state() and _process_active:
		_process_active = false
		set_process(false)


func _resolve_health_component() -> HealthComponent:
	var parent_node := get_parent()
	if _cached_health_comp != null and is_instance_valid(_cached_health_comp) and _cached_health_parent == parent_node:
		return _cached_health_comp
	_cached_health_parent = parent_node
	_cached_health_comp = parent_node.get_node_or_null("HealthComponent") as HealthComponent if parent_node != null else null
	return _cached_health_comp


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
	_sync_process_state()
	return res


## 零分配快速元素附着：返回 -1 表示未附着（无效/ICD拦截/风无扩散）；
## 返回 >= 0 表示已附着：低 3 位 (ret & 7) 为 infused_element，高位 (ret >> 3) 为反应位掩码。
func apply_element_fast(
	element: int,
	gauge_u: float,
	source_key: String,
	bypass_icd: bool = false,
	source_node: Node = null
) -> int:
	if element == Element.NONE or gauge_u <= AURA_EPSILON:
		return -1

	if not bypass_icd:
		var tracker := _resolve_icd_tracker()
		if not tracker.check_and_consume(source_key):
			return -1

	var res_mask := ReactionResolver.apply_and_resolve_fast(get_parent(), self, element, gauge_u, source_node, true)
	_sync_process_state()
	return res_mask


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
	_sync_process_state()
	return res


## 零分配直附元素快路径（跳过 ICD）：返回约定同 apply_element_fast。
func apply_element_direct_fast(
	element: int,
	gauge_u: float,
	allow_swirl_chain: bool = true,
	source_node: Node = null
) -> int:
	if element == Element.NONE or gauge_u <= AURA_EPSILON:
		return -1
	var res_mask := ReactionResolver.apply_and_resolve_fast(get_parent(), self, element, gauge_u, source_node, allow_swirl_chain)
	_sync_process_state()
	return res_mask


static func unpack_infused_element(fast_result: int) -> int:
	return (fast_result & 7) if fast_result >= 0 else Element.NONE


func set_or_refresh_aura(elem: int, gauge: float) -> void:
	# 风元素永不作为常驻元素附着
	if elem <= Element.NONE or elem >= ELEMENT_COUNT or elem == Element.ANEMO or gauge <= AURA_EPSILON:
		return

	var incoming_rate := DECAY_RATE_STRONG if gauge >= 1.5 else DECAY_RATE_WEAK
	var bit := 1 << elem
	if (_aura_mask & bit) != 0:
		var cur_gauge := _aura_gauges[elem]
		if gauge >= cur_gauge:
			_aura_gauges[elem] = gauge
			_aura_decay_rates[elem] = incoming_rate
	else:
		_aura_mask |= bit
		_aura_gauges[elem] = gauge
		_aura_decay_rates[elem] = incoming_rate
	_sync_process_state()


func has_aura(elem: int) -> bool:
	if elem <= Element.NONE or elem >= ELEMENT_COUNT:
		return false
	return (_aura_mask & (1 << elem)) != 0 and _aura_gauges[elem] > AURA_EPSILON


func get_aura_gauge(elem: int) -> float:
	if elem <= Element.NONE or elem >= ELEMENT_COUNT:
		return 0.0
	if (_aura_mask & (1 << elem)) == 0:
		return 0.0
	return _aura_gauges[elem]


func get_aura_mask() -> int:
	return _aura_mask


func needs_animated_aura_redraw() -> bool:
	return (
		burning_timer > 0.0
		or quicken_timer > 0.0
		or (_aura_mask & EC_AURA_MASK) == EC_AURA_MASK
	)


func consume_aura(elem: int, amount: float) -> float:
	if elem <= Element.NONE or elem >= ELEMENT_COUNT or amount <= 0.0:
		return 0.0
	var bit := 1 << elem
	if (_aura_mask & bit) == 0:
		return 0.0
	var cur := _aura_gauges[elem]
	var consumed := minf(cur, amount)
	var remaining := cur - consumed
	if remaining <= AURA_EPSILON:
		_aura_gauges[elem] = 0.0
		_aura_decay_rates[elem] = 0.0
		_aura_mask &= ~bit
		_sync_process_state()
	else:
		_aura_gauges[elem] = remaining
	return consumed


func get_active_elements() -> Array[int]:
	var result: Array[int] = []
	if _aura_mask == 0:
		return result
	for elem in range(1, ELEMENT_COUNT):
		if (_aura_mask & (1 << elem)) != 0 and _aura_gauges[elem] > AURA_EPSILON:
			result.append(elem)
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
		_sync_process_state()


func apply_slow(amount: float, duration: float) -> void:
	if duration > 0.0 and amount > 0.0:
		slow_amount = maxf(slow_amount, clampf(amount, 0.0, 0.95))
		slow_timer = maxf(slow_timer, duration)
		_sync_process_state()


func apply_quicken(duration: float) -> void:
	if duration > 0.0:
		quicken_timer = maxf(quicken_timer, duration)
		_sync_process_state()


func apply_burning(duration: float, tick_dmg: float = 18.0) -> void:
	if duration > 0.0:
		burning_timer = maxf(burning_timer, duration)
		_burning_tick_dmg = tick_dmg
		_sync_process_state()


func can_trigger_immediate_ec() -> bool:
	return _ec_recent_timer <= 0.0


func mark_ec_triggered() -> void:
	_ec_recent_timer = 0.15
	_ec_timer = 0.0
	_sync_process_state()


func reset_for_pool() -> void:
	_aura_mask = 0
	for i in range(ELEMENT_COUNT):
		_aura_gauges[i] = 0.0
		_aura_decay_rates[i] = 0.0
	quicken_timer = 0.0
	freeze_timer = 0.0
	slow_timer = 0.0
	slow_amount = 0.0
	burning_timer = 0.0
	_ec_timer = 0.0
	_ec_recent_timer = 0.0
	_burning_tick_timer = 0.0
	_burning_tick_dmg = 18.0
	_process_active = false
	set_process(false)
	if _icd_tracker != null and is_instance_valid(_icd_tracker):
		_icd_tracker.reset_for_pool()
