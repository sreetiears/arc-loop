class_name ElementalPylon
extends Node2D
## 五大元素桩（火/水/冰/草/风）：4 格充能环、0.45s 防抖、满 4 格终极爆发后 8s 重置，支持野生安全点位部署。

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

@export var element: int = ElementalComponent.Element.PYRO
@export var is_wild: bool = true
@export var max_charges: int = 4
@export var charge_debounce: float = 0.45
@export var reset_cooldown: float = 8.0
@export var interact_radius: float = 48.0

var charges: int = 0
var _debounce_timer: float = 0.0
var _cooldown_timer: float = 0.0
var frost_seed_buff_timer: float = 0.0
var lush_buff_timer: float = 0.0

var _anim_time: float = 0.0
var _pulse_timer: float = 0.0
var _ult_flash_timer: float = 0.0
var _last_normal_blast_count: int = 0
var _blast_vfx: Array[Dictionary] = []
var _core_glow_sprite: Sprite2D = null


func _ready() -> void:
	add_to_group("pylons")
	z_index = 6
	_ensure_core_glow_sprite()
	_update_core_glow_sprite()
	queue_redraw()


func _process(delta: float) -> void:
	_anim_time += delta
	if _debounce_timer > 0.0:
		_debounce_timer = maxf(0.0, _debounce_timer - delta)
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
	if frost_seed_buff_timer > 0.0:
		frost_seed_buff_timer = maxf(0.0, frost_seed_buff_timer - delta)
	if lush_buff_timer > 0.0:
		lush_buff_timer = maxf(0.0, lush_buff_timer - delta)
	if _pulse_timer > 0.0:
		_pulse_timer = maxf(0.0, _pulse_timer - delta)
	if _ult_flash_timer > 0.0:
		_ult_flash_timer = maxf(0.0, _ult_flash_timer - delta)
	for i in range(_blast_vfx.size() - 1, -1, -1):
		_blast_vfx[i]["ttl"] = float(_blast_vfx[i]["ttl"]) - delta
		if float(_blast_vfx[i]["ttl"]) <= 0.0:
			_blast_vfx.remove_at(i)
	_update_core_glow_sprite()
	queue_redraw()


func setup(p_element: int, p_is_wild: bool = true) -> void:
	element = p_element
	is_wild = p_is_wild
	charges = 0
	_debounce_timer = 0.0
	_cooldown_timer = 0.0
	frost_seed_buff_timer = 0.0
	lush_buff_timer = 0.0
	_pulse_timer = 0.0
	_ult_flash_timer = 0.0
	_last_normal_blast_count = 0
	_blast_vfx.clear()
	_ensure_core_glow_sprite()
	_update_core_glow_sprite()
	queue_redraw()


func is_on_cooldown() -> bool:
	return _cooldown_timer > 0.0


func receive_electro_hit(_source_id: String, _is_lightning: bool = false) -> bool:
	if not is_inside_tree():
		return false
	if is_on_cooldown() or _debounce_timer > 0.0:
		return false
	_debounce_timer = charge_debounce
	_apply_reaction_charge()
	return true


func receive_anemo_hit(_wind_node: Node = null) -> int:
	if not is_on_cooldown() and _debounce_timer <= 0.0:
		_debounce_timer = charge_debounce
		_apply_reaction_charge()

	if element in [
		ElementalComponent.Element.PYRO,
		ElementalComponent.Element.HYDRO,
		ElementalComponent.Element.CRYO,
		ElementalComponent.Element.ELECTRO,
	]:
		ReactionResolver.trigger_swirl_at_point(global_position, element, 140.0)
		return element
	return ElementalComponent.Element.NONE


func get_effective_max_charges() -> int:
	if element == ElementalComponent.Element.HYDRO and GameManager != null and GameManager.has_upgrade("elem_lunar_resonance"):
		return 3
	return max_charges


func add_charge(amount: int) -> void:
	if amount <= 0 or is_on_cooldown():
		return
	var eff_max := get_effective_max_charges()
	charges += amount
	_pulse_timer = 0.25
	if charges >= eff_max:
		_trigger_ultimate_and_reset()
	else:
		EventBus.pylon_charged.emit(self, charges, eff_max, false)
	_update_core_glow_sprite()
	queue_redraw()


func _apply_reaction_charge() -> void:
	var eff_max := get_effective_max_charges()
	charges += 1
	_pulse_timer = 0.30
	if charges >= eff_max:
		_trigger_ultimate_and_reset()
	else:
		EventBus.pylon_charged.emit(self, charges, eff_max, false)
		_execute_normal()
	_update_core_glow_sprite()
	queue_redraw()


func _trigger_ultimate_and_reset() -> void:
	var eff_max := get_effective_max_charges()
	EventBus.pylon_charged.emit(self, eff_max, eff_max, true)
	_ult_flash_timer = 0.55
	_execute_ultimate()
	charges = 0
	_cooldown_timer = reset_cooldown
	_update_core_glow_sprite()


func _ensure_core_glow_sprite() -> void:
	if _core_glow_sprite == null or not is_instance_valid(_core_glow_sprite):
		_core_glow_sprite = get_node_or_null("CoreGlowSprite") as Sprite2D
	if _core_glow_sprite == null:
		var elem_col := ElementalComponent.get_element_color(element)
		if VFXManager != null and VFXManager.has_method("create_soft_glow_sprite"):
			_core_glow_sprite = VFXManager.create_soft_glow_sprite(elem_col, 58.0, 0.18)
		else:
			_core_glow_sprite = Sprite2D.new()
			var mat := CanvasItemMaterial.new()
			mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			_core_glow_sprite.material = mat
			_core_glow_sprite.modulate = Color(elem_col.r, elem_col.g, elem_col.b, 0.18)
		_core_glow_sprite.name = "CoreGlowSprite"
		_core_glow_sprite.position = Vector2.ZERO
		_core_glow_sprite.show_behind_parent = true
		add_child(_core_glow_sprite)
	else:
		_core_glow_sprite.show_behind_parent = true


func _update_core_glow_sprite() -> void:
	if _core_glow_sprite == null or not is_instance_valid(_core_glow_sprite):
		return
	var elem_col := ElementalComponent.get_element_color(element)
	var base_scale := 58.0 / 64.0
	if _ult_flash_timer > 0.0:
		var ratio := clampf(_ult_flash_timer / 0.55, 0.0, 1.0)
		var alpha := clampf(0.28 * ratio, 0.0, 0.30)
		var pulse := 1.24 + (1.0 - ratio) * 0.36 + sin(_anim_time * 18.0) * 0.05
		_core_glow_sprite.visible = true
		_core_glow_sprite.modulate = Color(elem_col.r, elem_col.g, elem_col.b, alpha)
		_core_glow_sprite.scale = Vector2.ONE * (base_scale * pulse)
	elif is_on_cooldown() or charges <= 0:
		_core_glow_sprite.visible = false
	else:
		var eff_max := maxi(1, get_effective_max_charges())
		var fill_t := 1.0 if eff_max <= 1 else clampf(float(charges - 1) / float(eff_max - 1), 0.0, 1.0)
		var alpha := clampf(lerpf(0.12, 0.24, fill_t), 0.12, 0.24)
		var pulse := 1.0 + sin(_anim_time * 4.5) * 0.08
		var size_mult := 0.88 + 0.28 * fill_t
		_core_glow_sprite.visible = true
		_core_glow_sprite.modulate = Color(elem_col.r, elem_col.g, elem_col.b, alpha)
		_core_glow_sprite.scale = Vector2.ONE * (base_scale * size_mult * pulse)


func _execute_normal() -> void:
	match element:
		ElementalComponent.Element.PYRO:
			_pyro_normal()
		ElementalComponent.Element.HYDRO:
			_hydro_normal()
		ElementalComponent.Element.CRYO:
			_cryo_normal()
		ElementalComponent.Element.DENDRO:
			_dendro_normal()
		ElementalComponent.Element.ANEMO:
			_anemo_normal()
		_:
			pass


func _execute_ultimate() -> void:
	match element:
		ElementalComponent.Element.PYRO:
			_pyro_ultimate()
		ElementalComponent.Element.HYDRO:
			_hydro_ultimate()
		ElementalComponent.Element.CRYO:
			_cryo_ultimate()
		ElementalComponent.Element.DENDRO:
			_dendro_ultimate()
		ElementalComponent.Element.ANEMO:
			_anemo_ultimate()
		_:
			pass


func _pyro_normal() -> void:
	var has_chain := GameManager != null and GameManager.has_upgrade("elem_chain_pyro")
	var max_targets := 5 if has_chain else 3
	var blast_radius := PYRO_NORMAL_CHAIN_RADIUS if has_chain else PYRO_NORMAL_BLAST_RADIUS
	var blast_dmg := PYRO_NORMAL_CHAIN_DAMAGE if has_chain else PYRO_NORMAL_DAMAGE

	var candidates: Array[Dictionary] = []
	var range_sq := PYRO_LOCK_RANGE * PYRO_LOCK_RANGE
	if EnemySpatialGrid != null:
		var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var cand_count: int = EnemySpatialGrid.query_radius_into(global_position, PYRO_LOCK_RANGE, query_buf)
		for idx in range(cand_count):
			var enemy_node := query_buf[idx]
			if not _is_valid_blast_enemy(enemy_node):
				continue
			var d_sq := enemy_node.global_position.distance_squared_to(global_position)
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
		_last_normal_blast_count = 1
		_detonate_pyro_blast(
			global_position,
			110.0,
			blast_dmg,
			1.0,
			"overload",
			220.0,
			PYRO_NORMAL_SELF_DAMAGE,
			false
		)
		if not is_inside_tree():
			return
	else:
		_last_normal_blast_count = blast_positions.size()
		for blast_pos in blast_positions:
			_detonate_pyro_blast(
				blast_pos,
				blast_radius,
				blast_dmg,
				1.0,
				"overload",
				220.0,
				PYRO_NORMAL_SELF_DAMAGE,
				false
			)
			if not is_inside_tree():
				return

	if not is_inside_tree():
		return
	EventBus.reaction_triggered.emit(
		global_position,
		"pylon_pyro_normal",
		"火桩·超载",
		ElementalComponent.get_element_color(ElementalComponent.Element.PYRO),
		self
	)


func _pyro_ultimate() -> void:
	_detonate_pyro_blast(
		global_position,
		PYRO_ULT_RADIUS,
		PYRO_ULT_DAMAGE,
		2.0,
		"nuclear_overload",
		480.0,
		PYRO_ULT_SELF_DAMAGE,
		true
	)
	if not is_inside_tree():
		return
	EventBus.hitstop_requested.emit(0.08, 0.06)
	EventBus.camera_shake_requested.emit(12.0, 0.30)
	EventBus.reaction_triggered.emit(
		global_position,
		"pylon_pyro_ult",
		"核爆超载",
		ElementalComponent.get_element_color(ElementalComponent.Element.PYRO),
		self
	)
	var zone := _spawn_m2_scene(HAZARD_ZONE_SCENE_PATH)
	if zone != null:
		zone.global_position = global_position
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
				ec.apply_element(ElementalComponent.Element.PYRO, gauge, "pylon_pulse", true, self)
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
				if not is_inside_tree():
					left_tree = true
					break
		EnemySpatialGrid.release_query_buffer(blast_buf)
		if left_tree:
			return

	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree != null and player_self_dmg > 0.0:
		for player_node in tree.get_nodes_in_group("player"):
			var p := player_node as Node2D
			if p == null or not is_instance_valid(p):
				continue
			if p.global_position.distance_squared_to(center) <= r_sq and p.has_method("take_damage"):
				p.call("take_damage", player_self_dmg, center)
				if not is_inside_tree():
					return

	var vfx_life := 0.42 if is_ult else 0.30
	_blast_vfx.append({
		"world_pos": center,
		"radius": radius,
		"ttl": vfx_life,
		"max_ttl": vfx_life,
		"is_ult": is_ult,
	})


func _hydro_normal() -> void:
	_aoe_damage_and_element(145.0, 0.0, ElementalComponent.Element.HYDRO, 1.0, false, "hydro_puddle", 0.0)
	EventBus.reaction_triggered.emit(
		global_position,
		"pylon_hydro_normal",
		"水桩·导电水洼",
		ElementalComponent.get_element_color(ElementalComponent.Element.HYDRO),
		self
	)
	var zone := _spawn_m2_scene(HAZARD_ZONE_SCENE_PATH)
	if zone != null:
		zone.global_position = global_position
		if zone.has_method("setup"):
			zone.call("setup", "WATER_PUDDLE", 145.0, 4.0)


func _hydro_ultimate() -> void:
	var target := _find_lunar_storm_target()
	EventBus.hitstop_requested.emit(0.08, 0.055)
	EventBus.camera_shake_requested.emit(8.0, 0.22)
	EventBus.reaction_triggered.emit(
		global_position,
		"pylon_hydro_ult",
		"月感电·雷暴云",
		Color(0.65, 0.90, 1.0, 1.0),
		self
	)
	var cloud := _spawn_m2_scene(LUNAR_CLOUD_SCENE_PATH)
	if cloud != null:
		cloud.global_position = global_position + Vector2(0.0, -42.0)
		if cloud.has_method("setup"):
			cloud.call("setup", target, global_position, 6.0, 1.5)


func _cryo_normal() -> void:
	var r_sq := 160.0 * 160.0
	if EnemySpatialGrid != null:
		var cryo_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var cryo_count: int = EnemySpatialGrid.query_radius_into(global_position, 160.0, cryo_buf)
		for idx in range(cryo_count):
			var enemy_node := cryo_buf[idx]
			if enemy_node.global_position.distance_squared_to(global_position) > r_sq:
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
				ec.apply_element(ElementalComponent.Element.CRYO, 1.0, "pylon_pulse", true, self)
				ec.apply_slow(0.40, 3.5)
			if hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
				hc.apply_superconduct_debuff(6.0)
				hc.apply_elemental_damage(30.0, ElementalComponent.Element.CRYO, false, true, false, false, false, "pylon_cryo")
		EnemySpatialGrid.release_query_buffer(cryo_buf)

	EventBus.reaction_triggered.emit(
		global_position,
		"pylon_cryo_normal",
		"冰桩·超导寒雾",
		ElementalComponent.get_element_color(ElementalComponent.Element.CRYO),
		self
	)


func _cryo_ultimate() -> void:
	var r_sq := 220.0 * 220.0
	if EnemySpatialGrid != null:
		var ult_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var ult_count: int = EnemySpatialGrid.query_radius_into(global_position, 220.0, ult_buf)
		for idx in range(ult_count):
			var enemy_node := ult_buf[idx]
			if enemy_node.global_position.distance_squared_to(global_position) > r_sq:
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
				ec.apply_element(ElementalComponent.Element.CRYO, 2.0, "pylon_pulse", true, self)
				ec.apply_freeze(2.5)
			if hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
				hc.next_lightning_double = true
				hc.apply_elemental_damage(75.0, ElementalComponent.Element.CRYO, false, true, false, false, false, "absolute_zero")
		EnemySpatialGrid.release_query_buffer(ult_buf)

	EventBus.hitstop_requested.emit(0.08, 0.055)
	EventBus.camera_shake_requested.emit(10.0, 0.25)
	EventBus.reaction_triggered.emit(
		global_position,
		"pylon_cryo_ult",
		"绝对零度",
		ElementalComponent.get_element_color(ElementalComponent.Element.CRYO),
		self
	)


func _dendro_normal() -> void:
	var is_enhanced := lush_buff_timer > 0.0
	var is_frost := frost_seed_buff_timer > 0.0
	var base_angle := randf() * TAU
	for i in range(2):
		var angle := base_angle + float(i) * PI + randf_range(-0.35, 0.35)
		var dist := randf_range(45.0, 65.0)
		var spawn_pos := global_position + Vector2.from_angle(angle) * dist
		var seed_node := _spawn_m2_scene(GRASS_SEED_SCENE_PATH)
		if seed_node != null and seed_node.has_method("setup"):
			seed_node.call("setup", spawn_pos, is_enhanced, is_frost, -1.0)

	EventBus.reaction_triggered.emit(
		global_position,
		"pylon_dendro_normal",
		"草桩·结种",
		ElementalComponent.get_element_color(ElementalComponent.Element.DENDRO),
		self
	)


func _dendro_ultimate() -> void:
	lush_buff_timer = 6.0
	var is_frost := frost_seed_buff_timer > 0.0
	var seed_count := 8
	for i in range(seed_count):
		var angle := (TAU / float(seed_count)) * float(i)
		var spawn_pos := global_position + Vector2.from_angle(angle) * 85.0
		var seed_node := _spawn_m2_scene(GRASS_SEED_SCENE_PATH)
		if seed_node != null and seed_node.has_method("setup"):
			seed_node.call("setup", spawn_pos, true, is_frost, -1.0)

	EventBus.camera_shake_requested.emit(9.0, 0.24)
	EventBus.reaction_triggered.emit(
		global_position,
		"pylon_dendro_ult",
		"繁茂喷发",
		ElementalComponent.get_element_color(ElementalComponent.Element.DENDRO),
		self
	)


func _anemo_normal() -> void:
	var pull_r := 185.0
	var pull_r_sq := pull_r * pull_r
	var tree := get_tree()
	if tree != null:
		if EnemySpatialGrid != null:
			var anemo_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
			var anemo_count: int = EnemySpatialGrid.query_radius_into(global_position, pull_r, anemo_buf)
			for idx in range(anemo_count):
				var enemy_node := anemo_buf[idx]
				if enemy_node.global_position.distance_squared_to(global_position) > pull_r_sq:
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
					var delta_vec := global_position - enemy_node.global_position
					var dist := delta_vec.length()
					if dist > 20.0:
						enemy_node.global_position += (delta_vec / dist) * minf(dist - 16.0, 72.0)
				if ec != null:
					ec.apply_element(ElementalComponent.Element.ANEMO, 1.0, "pylon_pulse", true, self)
			EnemySpatialGrid.release_query_buffer(anemo_buf)

		for seed_node in tree.get_nodes_in_group("dendro_cores"):
			var s := seed_node as Node2D
			if s != null and is_instance_valid(s) and s.global_position.distance_squared_to(global_position) <= pull_r_sq:
				if s.has_method("apply_pull"):
					s.call("apply_pull", global_position, 420.0, 0.25)

		for fb_node in tree.get_nodes_in_group("fireballs"):
			var fb := fb_node as Node2D
			if fb != null and is_instance_valid(fb) and fb.global_position.distance_squared_to(global_position) <= pull_r_sq:
				if fb.has_method("apply_pull"):
					fb.call("apply_pull", global_position, 420.0, 0.25)

	EventBus.reaction_triggered.emit(
		global_position,
		"pylon_anemo_normal",
		"风桩·聚风扩散",
		ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO),
		self
	)


func _anemo_ultimate() -> void:
	EventBus.hitstop_requested.emit(0.08, 0.055)
	EventBus.camera_shake_requested.emit(11.0, 0.30)
	EventBus.reaction_triggered.emit(
		global_position,
		"pylon_anemo_ult",
		"染色风暴",
		ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO),
		self
	)
	var zone := _spawn_m2_scene(HAZARD_ZONE_SCENE_PATH)
	if zone != null:
		zone.global_position = global_position
		if zone.has_method("setup"):
			zone.call("setup", "TORNADO", 420.0, 5.0)


func _aoe_damage_and_element(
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
	var aoe_count: int = EnemySpatialGrid.query_radius_into(global_position, radius, aoe_buf)
	for idx in range(aoe_count):
		var enemy_node := aoe_buf[idx]
		if enemy_node.global_position.distance_squared_to(global_position) > r_sq:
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
			ec.apply_element(elem, gauge, "pylon_pulse", true, self)
		if knockback_strength > 0.0 and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion():
			var delta_vec := enemy_node.global_position - global_position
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


func _find_lunar_storm_target() -> Node2D:
	if EnemySpatialGrid == null:
		return null
	var best_ec_target: Node2D = null
	var best_ec_dist := INF
	var closest_target: Node2D = null
	var closest_dist := INF
	for enemy_node in EnemySpatialGrid.get_active_enemies():
		var d := enemy_node.global_position.distance_squared_to(global_position)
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


func _spawn_m2_scene(scene_path: String) -> Node2D:
	if not is_inside_tree():
		return null
	if scene_path == GRASS_SEED_SCENE_PATH and ReactionResolver != null:
		return ReactionResolver.acquire_grass_seed(get_parent())
	if not ResourceLoader.exists(scene_path):
		return null
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate() as Node2D
	if inst == null:
		return null
	var host := _get_spawn_host()
	if host != null:
		host.add_child(inst)
	return inst


func _get_spawn_host() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		return tree.current_scene
	if get_parent() != null:
		return get_parent()
	return self


func _get_enemies() -> Array:
	if not is_inside_tree() or EnemySpatialGrid == null:
		return []
	return EnemySpatialGrid.get_active_enemies()


static func spawn_wild_pylons(
	parent: Node,
	count: int,
	half_w: float,
	half_h: float,
	avoid_points: Array[Vector2]
) -> Array[ElementalPylon]:
	return spawn_wild_pylons_with_config(parent, count, half_w, half_h, avoid_points, [], [])


static func spawn_wild_pylons_with_config(
	parent: Node,
	count: int,
	half_w: float,
	half_h: float,
	avoid_points: Array,
	obstacle_rects: Array = [],
	element_pool: Array = []
) -> Array[ElementalPylon]:
	var spawned: Array[ElementalPylon] = []
	if parent == null or count <= 0:
		return spawned

	var typed_avoid: Array[Vector2] = []
	for pt in avoid_points:
		if pt is Vector2:
			typed_avoid.append(pt as Vector2)

	var padded_obstacles: Array[Rect2] = []
	for obs in obstacle_rects:
		if obs is Rect2:
			padded_obstacles.append((obs as Rect2).grow(56.0))
		elif obs is Dictionary:
			var d := obs as Dictionary
			var pos_val: Variant = d.get("pos", Vector2.ZERO)
			var size_val: Variant = d.get("size", Vector2.ZERO)
			if pos_val is Vector2 and size_val is Vector2:
				var p := pos_val as Vector2
				var s := size_val as Vector2
				padded_obstacles.append(Rect2(p - s * 0.5, s).grow(56.0))

	var margin := 120.0
	var min_x := -half_w + margin
	var max_x := half_w - margin
	var min_y := -half_h + margin
	var max_y := half_h - margin
	if min_x >= max_x:
		min_x = -half_w * 0.5
		max_x = half_w * 0.5
	if min_y >= max_y:
		min_y = -half_h * 0.5
		max_y = half_h * 0.5

	var chosen_elements: Array[int] = []
	if not element_pool.is_empty():
		var pool_copy: Array[int] = []
		for e in element_pool:
			pool_copy.append(int(e))
		for i in range(count):
			chosen_elements.append(pool_copy[i % pool_copy.size()])
	else:
		var base_pool: Array[int] = [
			ElementalComponent.Element.PYRO,
			ElementalComponent.Element.HYDRO,
			ElementalComponent.Element.CRYO,
			ElementalComponent.Element.DENDRO,
		]
		base_pool.shuffle()
		if count >= 2:
			chosen_elements.append(ElementalComponent.Element.ANEMO)
		for i in range(count - chosen_elements.size()):
			chosen_elements.append(base_pool[i % base_pool.size()])
		chosen_elements.shuffle()

	var pylon_packed := load("res://scenes/world/ElementalPylon.tscn") as PackedScene
	var placed_positions: Array[Vector2] = []

	for i in range(count):
		var pos := _pick_safe_pylon_position(min_x, max_x, min_y, max_y, typed_avoid, placed_positions, padded_obstacles)
		placed_positions.append(pos)

		var pylon: ElementalPylon = null
		if pylon_packed != null:
			pylon = pylon_packed.instantiate() as ElementalPylon
		if pylon == null:
			pylon = ElementalPylon.new()

		parent.add_child(pylon)
		pylon.global_position = pos
		pylon.setup(chosen_elements[i], true)
		spawned.append(pylon)

	return spawned


static func _pick_safe_pylon_position(
	min_x: float,
	max_x: float,
	min_y: float,
	max_y: float,
	avoid_points: Array[Vector2],
	placed_positions: Array[Vector2],
	padded_obstacles: Array[Rect2] = []
) -> Vector2:
	var best_pos := Vector2(randf_range(min_x, max_x), randf_range(min_y, max_y))
	var best_min_score := -1.0

	for _attempt in range(100):
		var candidate := Vector2(randf_range(min_x, max_x), randf_range(min_y, max_y))
		var valid := true
		var min_dist := INF
		for obs_rect in padded_obstacles:
			if obs_rect.has_point(candidate):
				valid = false
				break
		if not valid:
			continue
		for ap in avoid_points:
			var d := candidate.distance_to(ap)
			min_dist = minf(min_dist, d)
			if d < 180.0:
				valid = false
		for pp in placed_positions:
			var d := candidate.distance_to(pp)
			min_dist = minf(min_dist, d)
			if d < 220.0:
				valid = false
		if valid:
			return candidate
		if min_dist > best_min_score:
			best_min_score = min_dist
			best_pos = candidate

	return best_pos


func _draw() -> void:
	var elem_col := ElementalComponent.get_element_color(element)
	var on_cd := is_on_cooldown()
	var body_col := Color(elem_col.r * 0.40, elem_col.g * 0.40, elem_col.b * 0.40, 0.85) if on_cd else elem_col
	var ink_col := Color(0.07, 0.06, 0.09, 1.0)

	# 1. 椭圆落地投影与八边形深石祭坛底座
	draw_set_transform(Vector2(0.0, 12.0), 0.0, Vector2(1.0, 0.52))
	draw_circle(Vector2.ZERO, 17.0, Color(0.03, 0.02, 0.04, 0.36))
	draw_set_transform(Vector2.ZERO)

	var altar_pts := PackedVector2Array()
	for i in range(8):
		var a := (TAU / 8.0) * float(i) + PI / 8.0
		altar_pts.append(Vector2.from_angle(a) * 18.0)
	draw_colored_polygon(altar_pts, Color(0.20, 0.18, 0.24, 0.96))
	var altar_loop := PackedVector2Array(altar_pts)
	altar_loop.append(altar_pts[0])
	draw_polyline(altar_loop, ink_col, 2.0)

	# 48px 磁吸感应外圈（低透明度不刺眼）
	var snap_alpha := 0.10 if not on_cd else 0.05
	draw_arc(Vector2.ZERO, interact_radius, 0.0, TAU, 36, Color(elem_col.r, elem_col.g, elem_col.b, snap_alpha), 1.0)

	# 4 格充能环（月相共鸣下水桩为 3 格）
	var eff_max := get_effective_max_charges()
	var ring_radius := 28.0
	var gap := 0.16
	var seg_span := (TAU / float(eff_max)) - gap
	for i in range(eff_max):
		var start_ang := -PI * 0.5 + float(i) * (TAU / float(eff_max)) + gap * 0.5
		var end_ang := start_ang + seg_span
		var lit := i < charges and not on_cd
		var seg_col := body_col if lit else Color(0.24, 0.22, 0.28, 0.55)
		var width := 3.5 if lit else 1.8
		draw_arc(Vector2.ZERO, ring_radius, start_ang, end_ang, 12, seg_col, width)

	# 冷却进度内环
	if on_cd:
		var cd_ratio := clampf(1.0 - (_cooldown_timer / maxf(0.01, reset_cooldown)), 0.0, 1.0)
		draw_arc(Vector2.ZERO, 21.0, -PI * 0.5, -PI * 0.5 + TAU * cd_ratio, 24, Color(0.68, 0.72, 0.78, 0.75), 1.8)

	# 终极闪光环
	if _ult_flash_timer > 0.0:
		var ut := 1.0 - (_ult_flash_timer / 0.55)
		draw_arc(Vector2.ZERO, 30.0 + ut * 45.0, 0.0, TAU, 36, Color(elem_col.r, elem_col.g, elem_col.b, (1.0 - ut) * 0.45), 2.0)

	# 繁茂 buff 光环
	if lush_buff_timer > 0.0:
		draw_arc(Vector2.ZERO, 34.0, _anim_time * 2.5, _anim_time * 2.5 + PI * 1.4, 20, Color(0.34, 0.72, 0.42, 0.50), 1.6)

	# 中心符文棱柱晶柱（深墨外轮廓 + 亮元素内芯）
	var pulse := 1.0 + sin(_anim_time * 4.0) * 0.06
	var core_r := 14.5 * pulse
	var pts := PackedVector2Array([
		Vector2(0.0, -core_r),
		Vector2(core_r * 0.76, 0.0),
		Vector2(0.0, core_r),
		Vector2(-core_r * 0.76, 0.0),
	])
	draw_colored_polygon(pts, Color(body_col.r * 0.85, body_col.g * 0.85, body_col.b * 0.85, 0.96))
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), ink_col, 2.2)

	# 野生桩 vs 自建桩底座标识
	if is_wild:
		draw_circle(Vector2.ZERO, 4.5, Color(0.94, 0.90, 0.82, 0.92))
	else:
		draw_rect(Rect2(Vector2(-4.0, -4.0), Vector2(8.0, 8.0)), Color(0.94, 0.90, 0.82, 0.92), false, 1.8)

	# 火桩超载 / 大范围爆炸哑光地牢视觉反馈
	for vfx in _blast_vfx:
		var local_c := to_local(vfx["world_pos"] as Vector2)
		var max_ttl := float(vfx["max_ttl"])
		var ttl := float(vfx["ttl"])
		var progress := clampf(1.0 - (ttl / maxf(0.01, max_ttl)), 0.0, 1.0)
		var alpha := clampf(ttl / maxf(0.01, max_ttl), 0.0, 1.0)
		var target_r := float(vfx["radius"])
		var is_ult := bool(vfx["is_ult"])
		var cur_r := lerpf(target_r * 0.25, target_r, progress)

		if not is_ult and local_c.length_squared() > 16.0:
			draw_line(Vector2.ZERO, local_c, Color(0.88, 0.44, 0.22, alpha * 0.48), 1.8)

		draw_circle(local_c, cur_r * 0.88, Color(0.90, 0.40, 0.20, alpha * (0.16 if is_ult else 0.14)))
		draw_circle(local_c, cur_r * 0.36, Color(0.96, 0.80, 0.42, alpha * 0.36))
		draw_arc(local_c, cur_r, 0.0, TAU, 36, Color(0.07, 0.06, 0.09, alpha * 0.85), 3.6 if is_ult else 2.8)
		draw_arc(local_c, cur_r, 0.0, TAU, 36, Color(0.92, 0.44, 0.22, alpha * 0.92), 2.0 if is_ult else 1.6)
