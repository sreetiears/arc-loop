class_name HealthComponent
extends Node
## 通用生命与导电降抗组件：实现叠层减雷抗、脱战衰减、护盾减伤、超导破甲、激化增伤与分段抗性乘区。

signal health_changed(current: float, maximum: float)
signal stacks_changed(stacks: int, current_res: float)
signal died

@export var max_health: float = 200.0
@export var base_electro_res: float = 0.10
@export var max_shock_stacks: int = 20
@export var res_drop_per_stack: float = 0.03
@export var decay_delay: float = 1.5
@export var decay_rate_per_sec: float = 6.0
@export var auto_reset_on_zero: bool = false
@export var shield_damage_reduction: float = 0.0

var current_health: float = 200.0
var shock_stacks: int = 0
var next_lightning_double: bool = false

var _stack_float: float = 0.0
var _time_since_last_hit: float = 999.0
var _superconduct_timer: float = 0.0
var _shield_cracked_timer: float = 0.0
var all_res_shred_timer: float = 0.0
var _is_dead: bool = false
var _max_stacks_announced: bool = false
var _cached_elem_comp: ElementalComponent = null
var _cached_icd_tracker: IcdTracker = null
var _cached_parent: Node = null
var _process_active: bool = false


func _ready() -> void:
	_is_dead = false
	_max_stacks_announced = false
	current_health = max_health
	_refresh_sibling_caches()
	_process_active = false
	set_process(false)
	health_changed.emit(current_health, max_health)
	stacks_changed.emit(shock_stacks, get_effective_electro_res())


func _set_process_active(want: bool) -> void:
	if want != _process_active:
		_process_active = want
		set_process(want)


func _process(delta: float) -> void:
	if shock_stacks > 0:
		_time_since_last_hit += delta
		if _time_since_last_hit >= decay_delay:
			_stack_float = maxf(0.0, _stack_float - decay_rate_per_sec * delta)
			var new_stacks := int(ceil(_stack_float))
			if new_stacks != shock_stacks:
				shock_stacks = new_stacks
				stacks_changed.emit(shock_stacks, get_effective_electro_res())

	if _superconduct_timer > 0.0:
		_superconduct_timer = maxf(0.0, _superconduct_timer - delta)
		if _superconduct_timer <= 0.0:
			stacks_changed.emit(shock_stacks, get_effective_electro_res())

	if _shield_cracked_timer > 0.0:
		_shield_cracked_timer = maxf(0.0, _shield_cracked_timer - delta)

	if all_res_shred_timer > 0.0:
		all_res_shred_timer = maxf(0.0, all_res_shred_timer - delta)
		if all_res_shred_timer <= 0.0:
			stacks_changed.emit(shock_stacks, get_effective_electro_res())

	if shock_stacks <= 0 and _superconduct_timer <= 0.0 and _shield_cracked_timer <= 0.0 and all_res_shred_timer <= 0.0:
		if _process_active:
			_process_active = false
			set_process(false)


func get_effective_electro_res() -> float:
	var sc_drop := 0.25 if _superconduct_timer > 0.0 else 0.0
	var per_stack := 0.04 if _has_high_voltage_upgrade() else res_drop_per_stack
	var all_shred := 0.30 if all_res_shred_timer > 0.0 else 0.0
	return base_electro_res - float(shock_stacks) * per_stack - sc_drop - all_shred


func apply_superconduct_debuff(duration: float = 6.0) -> void:
	_superconduct_timer = maxf(_superconduct_timer, duration)
	if _superconduct_timer > 0.0:
		_set_process_active(true)
	stacks_changed.emit(shock_stacks, get_effective_electro_res())


func crack_shield(duration: float = 4.0) -> void:
	_shield_cracked_timer = maxf(_shield_cracked_timer, duration)
	if _shield_cracked_timer > 0.0:
		_set_process_active(true)


func is_shield_cracked() -> bool:
	return _superconduct_timer > 0.0 or _shield_cracked_timer > 0.0


func apply_all_res_shred(duration: float = 6.0) -> void:
	all_res_shred_timer = maxf(all_res_shred_timer, duration)
	if all_res_shred_timer > 0.0:
		_set_process_active(true)
	stacks_changed.emit(shock_stacks, get_effective_electro_res())


func reset_for_pool() -> void:
	_is_dead = false
	_max_stacks_announced = false
	current_health = max_health
	shock_stacks = 0
	_stack_float = 0.0
	_time_since_last_hit = 999.0
	_superconduct_timer = 0.0
	_shield_cracked_timer = 0.0
	all_res_shred_timer = 0.0
	next_lightning_double = false
	shield_damage_reduction = 0.0
	_process_active = false
	set_process(false)
	health_changed.emit(current_health, max_health)
	stacks_changed.emit(shock_stacks, get_effective_electro_res())


static func get_res_multiplier(res: float) -> float:
	## 分段抗性乘区公式：负抗性收益减半，超高抗性做双曲线平滑。
	if res < 0.0:
		return 1.0 - res * 0.5
	if res < 0.75:
		return 1.0 - res
	return 1.0 / (1.0 + 4.0 * res)


func apply_electro_damage(raw_dmg: float, add_stacks: int, is_lightning: bool, icd_applied: bool) -> float:
	if _is_dead and not auto_reset_on_zero:
		return 0.0
	_time_since_last_hit = 0.0

	if add_stacks > 0:
		shock_stacks = mini(max_shock_stacks, shock_stacks + add_stacks)
		_stack_float = float(shock_stacks)
		stacks_changed.emit(shock_stacks, get_effective_electro_res())
	if shock_stacks > 0:
		_set_process_active(true)

	var res := get_effective_electro_res()
	var quicken_mult := 1.0
	var elem_comp := _get_sibling_elemental_component()
	if elem_comp != null and elem_comp.has_quicken():
		quicken_mult = 1.35

	var shield_mult := 1.0
	if shield_damage_reduction > 0.0 and not is_shield_cracked():
		shield_mult = 1.0 - clampf(shield_damage_reduction, 0.0, 0.95)

	var double_mult := 1.0
	if is_lightning and next_lightning_double:
		double_mult = 2.0
		next_lightning_double = false

	var final_dmg := raw_dmg * get_res_multiplier(res) * quicken_mult * shield_mult * double_mult
	current_health = maxf(0.0, current_health - final_dmg)
	health_changed.emit(current_health, max_health)

	var parent_node := get_parent() as Node2D
	var hit_pos := parent_node.global_position if parent_node else Vector2.ZERO
	var is_max_shock := shock_stacks >= max_shock_stacks
	if is_max_shock and not _max_stacks_announced:
		_max_stacks_announced = true
		if EventBus != null:
			EventBus.shock_overcapped.emit(hit_pos, get_parent())
		if is_inside_tree():
			var vfx_mgr := get_node_or_null("/root/VFXManager")
			if vfx_mgr != null:
				if vfx_mgr.has_method("spawn_burst_ring"):
					vfx_mgr.call("spawn_burst_ring", hit_pos, 10.0, 48.0, Color(1.0, 0.84, 0.38, 0.96), 0.28, 1.0, 8, true)
				if vfx_mgr.has_method("spawn_fractal_arc"):
					for i in range(4):
						var ang := (TAU * 0.25) * float(i) + randf_range(-0.28, 0.28)
						var dir := Vector2.from_angle(ang)
						var arc_col := Color(0.84, 0.54, 1.0, 0.96) if (i % 2 == 0) else Color(1.0, 0.86, 0.42, 0.96)
						vfx_mgr.call("spawn_fractal_arc", hit_pos + dir * 8.0, hit_pos + dir * 34.0, arc_col, 0.18, 2.0, 10.0, 8)

	if EventBus != null:
		EventBus._next_damage_is_max_shock = is_max_shock
		EventBus.enemy_damaged.emit(hit_pos, final_dmg, is_lightning, icd_applied)
		EventBus._next_damage_is_max_shock = false

	if current_health <= 0.0:
		if auto_reset_on_zero:
			current_health = max_health
			health_changed.emit(current_health, max_health)
		else:
			_is_dead = true
			died.emit()

	return final_dmg


func apply_elemental_damage(
	raw_dmg: float,
	element: int,
	is_lightning: bool = false,
	icd_applied: bool = false,
	is_crit: bool = false,
	is_lunar: bool = false,
	bypass_shield: bool = false,
	reaction_tag: String = ""
) -> float:
	if _is_dead and not auto_reset_on_zero:
		return 0.0
	var _unused_tag := reaction_tag
	_time_since_last_hit = 0.0

	var shield_mult := 1.0
	if not bypass_shield and not is_shield_cracked() and shield_damage_reduction > 0.0:
		shield_mult = 1.0 - clampf(shield_damage_reduction, 0.0, 0.95)

	var res_mult := 1.0
	var quicken_mult := 1.0
	if element == ElementalComponent.Element.ELECTRO:
		res_mult = get_res_multiplier(get_effective_electro_res())
		var elem_comp := _get_sibling_elemental_component()
		if elem_comp != null and elem_comp.has_quicken():
			quicken_mult = 1.35
	elif all_res_shred_timer > 0.0:
		res_mult *= 1.30

	var double_mult := 1.0
	if (is_lightning or is_lunar) and next_lightning_double:
		double_mult = 2.0
		next_lightning_double = false

	var final_dmg := raw_dmg * shield_mult * res_mult * quicken_mult * double_mult
	current_health = maxf(0.0, current_health - final_dmg)
	health_changed.emit(current_health, max_health)

	var parent_node := get_parent() as Node2D
	var hit_pos := parent_node.global_position if parent_node else Vector2.ZERO
	# 月感电信号去重：is_lunar 时仅发射 lunar_bolt_struck，避免与 enemy_damaged 双重飘字
	if is_lunar:
		if EventBus != null:
			EventBus.lunar_bolt_struck.emit(hit_pos, final_dmg, is_crit)
	else:
		var is_max_shock := (element == ElementalComponent.Element.ELECTRO) and (shock_stacks >= max_shock_stacks)
		if EventBus != null:
			EventBus._next_damage_is_max_shock = is_max_shock
			EventBus.enemy_damaged.emit(hit_pos, final_dmg, is_lightning, icd_applied)
			EventBus._next_damage_is_max_shock = false

	if current_health <= 0.0:
		if auto_reset_on_zero:
			current_health = max_health
			health_changed.emit(current_health, max_health)
		else:
			_is_dead = true
			died.emit()

	return final_dmg


func _refresh_sibling_caches() -> void:
	var parent_node := get_parent()
	_cached_parent = parent_node
	if parent_node != null:
		_cached_elem_comp = parent_node.get_node_or_null("ElementalComponent") as ElementalComponent
		_cached_icd_tracker = parent_node.get_node_or_null("IcdTracker") as IcdTracker
	else:
		_cached_elem_comp = null
		_cached_icd_tracker = null


func _get_sibling_elemental_component() -> ElementalComponent:
	var parent_node := get_parent()
	if parent_node == null:
		_cached_parent = null
		_cached_elem_comp = null
		return null
	if _cached_parent != parent_node:
		_refresh_sibling_caches()
	elif _cached_elem_comp == null or not is_instance_valid(_cached_elem_comp):
		_cached_elem_comp = parent_node.get_node_or_null("ElementalComponent") as ElementalComponent
	return _cached_elem_comp


func _get_sibling_icd_tracker() -> IcdTracker:
	var parent_node := get_parent()
	if parent_node == null:
		_cached_parent = null
		_cached_icd_tracker = null
		return null
	if _cached_parent != parent_node:
		_refresh_sibling_caches()
	elif _cached_icd_tracker == null or not is_instance_valid(_cached_icd_tracker):
		_cached_icd_tracker = parent_node.get_node_or_null("IcdTracker") as IcdTracker
	return _cached_icd_tracker


func _has_high_voltage_upgrade() -> bool:
	return GameManager != null and GameManager.has_upgrade("rope_high_voltage")
