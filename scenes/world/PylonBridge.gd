class_name PylonBridge
extends Node2D
## 双桩元素共鸣通道（独立 5s 存续，不占用玩家雷绳长度）：支持全部 7 组跨属性通道与同频超频通道。

const GRASS_SEED_SCENE_PATH: String = "res://scenes/world/GrassSeed.tscn"
const LINE_HIT_WIDTH: float = 34.0

var pylon_a: ElementalPylon = null
var pylon_b: ElementalPylon = null
var recipe: Dictionary = {}
var recipe_id: String = ""
var display_name: String = ""
var duration: float = 5.0
var remaining_time: float = 5.0
var infused_element: int = ElementalComponent.Element.NONE

var _tick_timer: float = 0.0
var _hydro_charge_timer: float = 0.0
var _melt_charge_timer: float = 0.0
var _melt_fired: bool = false
var _anim_time: float = 0.0


func _ready() -> void:
	z_index = 4


func setup(p_a: ElementalPylon, p_b: ElementalPylon, p_recipe: Dictionary) -> void:
	pylon_a = p_a
	pylon_b = p_b
	recipe = p_recipe.duplicate()
	recipe_id = str(recipe.get("id", ""))
	display_name = str(recipe.get("name", ""))
	duration = float(recipe.get("duration", 5.0))
	remaining_time = duration

	if recipe_id == "anemo_corridor" and is_instance_valid(pylon_a) and is_instance_valid(pylon_b):
		infused_element = pylon_b.element if pylon_a.element == ElementalComponent.Element.ANEMO else pylon_a.element
	elif recipe_id == "same_element_overclock" and is_instance_valid(pylon_a):
		infused_element = pylon_a.element
	else:
		infused_element = ElementalComponent.Element.NONE

	_tick_timer = 0.0
	_hydro_charge_timer = 0.0
	_melt_charge_timer = 0.0
	_melt_fired = false
	queue_redraw()


func refresh(new_duration: float = 5.0) -> void:
	remaining_time = maxf(remaining_time, new_duration)
	duration = maxf(duration, new_duration)


func _process(delta: float) -> void:
	if not is_instance_valid(pylon_a) or not is_instance_valid(pylon_b):
		queue_free()
		return

	_anim_time += delta
	remaining_time -= delta
	if remaining_time <= 0.0:
		queue_free()
		return

	var pos_a := pylon_a.global_position
	var pos_b := pylon_b.global_position

	match recipe_id:
		"hyperbloom_line":
			_tick_timer += delta
			if _tick_timer >= 0.6:
				_tick_timer -= 0.6
				_tick_hyperbloom_line(pos_a, pos_b)
		"vaporize_overload":
			_tick_timer += delta
			if _tick_timer >= 0.35:
				_tick_timer -= 0.35
				_tick_vaporize_overload(pos_a, pos_b)
		"burning_thorns":
			_tick_timer += delta
			if _tick_timer >= 0.35:
				_tick_timer -= 0.35
				_tick_burning_thorns(pos_a, pos_b)
		"permafrost_shatter":
			_tick_timer += delta
			if _tick_timer >= 0.50:
				_tick_timer -= 0.50
				_tick_permafrost_shatter(pos_a, pos_b)
			_hydro_charge_timer += delta
			if _hydro_charge_timer >= 1.2:
				_hydro_charge_timer -= 1.2
				var hydro_pylon := pylon_a if pylon_a.element == ElementalComponent.Element.HYDRO else pylon_b
				if is_instance_valid(hydro_pylon):
					hydro_pylon.add_charge(1)
		"thermal_melt_burst":
			_melt_charge_timer += delta
			if not _melt_fired and _melt_charge_timer >= 1.2:
				_melt_fired = true
				_execute_thermal_melt_burst(pos_a, pos_b)
				return
		"rime_spore_array":
			_tick_timer += delta
			if _tick_timer >= 0.75:
				_tick_timer -= 0.75
				_tick_rime_spore_array(pos_a, pos_b)
		"anemo_corridor":
			_pull_toward_corridor(pos_a, pos_b, 165.0, delta)
			_tick_timer += delta
			if _tick_timer >= 0.65:
				_tick_timer -= 0.65
				_tick_anemo_corridor(pos_a, pos_b)
		"same_element_overclock":
			_tick_timer += delta
			if _tick_timer >= 0.45:
				_tick_timer -= 0.45
				_tick_same_element_overclock(pos_a, pos_b)
		_:
			pass

	queue_redraw()


func _tick_hyperbloom_line(a: Vector2, b: Vector2) -> void:
	var seg_dir := (b - a).normalized()
	var perp := Vector2(-seg_dir.y, seg_dir.x)
	for t in [0.33, 0.67]:
		var spawn_pos := a.lerp(b, t) + perp * randf_range(-16.0, 16.0)
		var seed_node := _spawn_grass_seed()
		if seed_node != null and seed_node.has_method("setup"):
			seed_node.call("setup", spawn_pos, false, false, 0.08)


func _tick_vaporize_overload(a: Vector2, b: Vector2) -> void:
	var seg_vec := b - a
	var seg_dir := seg_vec.normalized() if seg_vec.length_squared() > 0.01 else Vector2.RIGHT
	var perp := Vector2(-seg_dir.y, seg_dir.x)
	for enemy in _get_enemies():
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var hit_r := LINE_HIT_WIDTH + _get_enemy_radius(enemy_node)
		if enemy_node.global_position.distance_to(closest) > hit_r:
			continue

		var ec := enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
		if ec != null:
			ec.apply_element(ElementalComponent.Element.HYDRO, 1.0, "pylon_bridge", true, self)
			ec.apply_element(ElementalComponent.Element.ELECTRO, 1.0, "pylon_bridge", true, self)

		if enemy_node.has_method("apply_knockback"):
			var away := enemy_node.global_position - closest
			var push_dir := away.normalized() if away.length_squared() > 0.01 else perp
			enemy_node.call("apply_knockback", push_dir * 360.0)

		var hc := enemy_node.get_node_or_null("HealthComponent") as HealthComponent
		if hc != null:
			hc.apply_elemental_damage(45.0 * 1.5, ElementalComponent.Element.PYRO, false, true, false, false, false, "vaporize_overload")

		EventBus.reaction_triggered.emit(
			enemy_node.global_position,
			"vaporize_overload",
			"蒸汽过载",
			Color(2.4, 1.25, 0.65, 1.0),
			enemy_node
		)


func _tick_burning_thorns(a: Vector2, b: Vector2) -> void:
	for enemy in _get_enemies():
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var hit_r := LINE_HIT_WIDTH + _get_enemy_radius(enemy_node)
		if enemy_node.global_position.distance_to(closest) > hit_r:
			continue

		var ec := enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
		if ec != null:
			ec.apply_element(ElementalComponent.Element.DENDRO, 1.0, "pylon_bridge", true, self)
			ec.apply_element(ElementalComponent.Element.PYRO, 1.0, "pylon_bridge", true, self)
			ec.apply_element(ElementalComponent.Element.ELECTRO, 1.0, "pylon_bridge", true, self)


func _tick_permafrost_shatter(a: Vector2, b: Vector2) -> void:
	for enemy in _get_enemies():
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var hit_r := LINE_HIT_WIDTH + _get_enemy_radius(enemy_node)
		if enemy_node.global_position.distance_to(closest) > hit_r:
			continue

		var ec := enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
		if ec != null:
			ec.apply_freeze(1.8)
			ec.apply_slow(0.40, 3.5)

		var hc := enemy_node.get_node_or_null("HealthComponent") as HealthComponent
		if hc != null:
			hc.apply_superconduct_debuff(6.0)
			hc.next_lightning_double = true
			hc.apply_elemental_damage(42.0, ElementalComponent.Element.CRYO, false, true, false, false, true, "permafrost_shatter")

		EventBus.reaction_triggered.emit(
			enemy_node.global_position,
			"permafrost_shatter",
			"永冻碎冰",
			ElementalComponent.get_element_color(ElementalComponent.Element.CRYO),
			enemy_node
		)


func _execute_thermal_melt_burst(a: Vector2, b: Vector2) -> void:
	for enemy in _get_enemies():
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var hit_r := 65.0 + _get_enemy_radius(enemy_node)
		if enemy_node.global_position.distance_to(closest) > hit_r:
			continue
		var hc := enemy_node.get_node_or_null("HealthComponent") as HealthComponent
		if hc != null:
			hc.apply_elemental_damage(135.0, ElementalComponent.Element.PYRO, true, true, true, false, true, "thermal_melt_burst")

	var mid := (a + b) * 0.5
	EventBus.reaction_triggered.emit(
		mid,
		"thermal_melt_burst",
		"极温融化震爆",
		Color(2.6, 1.05, 0.75, 1.0),
		self
	)
	EventBus.camera_shake_requested.emit(11.0, 0.25)
	EventBus.hitstop_requested.emit(0.08, 0.05)

	if is_instance_valid(pylon_a):
		pylon_a.add_charge(2)
	if is_instance_valid(pylon_b):
		pylon_b.add_charge(2)
	queue_free()


func _tick_rime_spore_array(a: Vector2, b: Vector2) -> void:
	for enemy in _get_enemies():
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var hit_r := 120.0 + _get_enemy_radius(enemy_node)
		if enemy_node.global_position.distance_to(closest) > hit_r:
			continue

		var ec := enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
		if ec != null:
			ec.apply_element(ElementalComponent.Element.CRYO, 1.0, "pylon_bridge", true, self)
			ec.apply_slow(0.50, 3.5)

		var hc := enemy_node.get_node_or_null("HealthComponent") as HealthComponent
		if hc != null:
			hc.apply_superconduct_debuff(6.0)
			hc.apply_elemental_damage(24.0, ElementalComponent.Element.CRYO, false, true, false, false, false, "rime_spore")

	var spawn_pos := a.lerp(b, randf_range(0.25, 0.75)) + Vector2(randf_range(-20.0, 20.0), randf_range(-20.0, 20.0))
	var seed_node := _spawn_grass_seed()
	if seed_node != null and seed_node.has_method("setup"):
		seed_node.call("setup", spawn_pos, false, true, 0.45)


func _pull_toward_corridor(a: Vector2, b: Vector2, pull_radius: float, delta: float) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var pull_speed := 320.0

	for enemy in tree.get_nodes_in_group("enemies"):
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		if bool(enemy_node.get("is_dummy")):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var delta_vec := closest - enemy_node.global_position
		var dist := delta_vec.length()
		if dist > 12.0 and dist <= pull_radius:
			enemy_node.global_position += (delta_vec / dist) * minf(dist - 8.0, pull_speed * delta)

	for seed_node in tree.get_nodes_in_group("dendro_cores"):
		var s := seed_node as Node2D
		if s == null or not is_instance_valid(s):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(s.global_position, a, b)
		if s.global_position.distance_to(closest) <= pull_radius and s.has_method("apply_pull"):
			s.call("apply_pull", closest, pull_speed, delta)

	for fb_node in tree.get_nodes_in_group("fireballs"):
		var fb := fb_node as Node2D
		if fb == null or not is_instance_valid(fb):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(fb.global_position, a, b)
		if fb.global_position.distance_to(closest) <= pull_radius and fb.has_method("apply_pull"):
			fb.call("apply_pull", closest, pull_speed, delta)


func _tick_anemo_corridor(a: Vector2, b: Vector2) -> void:
	if infused_element in [
		ElementalComponent.Element.PYRO,
		ElementalComponent.Element.HYDRO,
		ElementalComponent.Element.ELECTRO,
		ElementalComponent.Element.CRYO,
	]:
		for t in [0.25, 0.5, 0.75]:
			ReactionResolver.trigger_swirl_at_point(a.lerp(b, t), infused_element, 140.0)
	elif infused_element != ElementalComponent.Element.NONE:
		for enemy in _get_enemies():
			var enemy_node := enemy as Node2D
			if enemy_node == null or not is_instance_valid(enemy_node):
				continue
			var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
			if enemy_node.global_position.distance_to(closest) <= 140.0:
				var ec := enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
				if ec != null:
					ec.apply_element(infused_element, 1.0, "pylon_bridge", true, self)
				var hc := enemy_node.get_node_or_null("HealthComponent") as HealthComponent
				if hc != null:
					hc.apply_elemental_damage(24.0, infused_element, false, true, false, false, false, "anemo_corridor")


func _tick_same_element_overclock(a: Vector2, b: Vector2) -> void:
	for enemy in _get_enemies():
		var enemy_node := enemy as Node2D
		if enemy_node == null or not is_instance_valid(enemy_node):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(enemy_node.global_position, a, b)
		var hit_r := LINE_HIT_WIDTH + _get_enemy_radius(enemy_node)
		if enemy_node.global_position.distance_to(closest) > hit_r:
			continue

		var ec := enemy_node.get_node_or_null("ElementalComponent") as ElementalComponent
		if ec != null and infused_element != ElementalComponent.Element.NONE:
			ec.apply_element(infused_element, 1.0, "pylon_bridge", true, self)
		var hc := enemy_node.get_node_or_null("HealthComponent") as HealthComponent
		if hc != null:
			hc.apply_elemental_damage(24.0, infused_element, false, true, false, false, false, "same_element_overclock")


func _spawn_grass_seed() -> Node2D:
	if not ResourceLoader.exists(GRASS_SEED_SCENE_PATH):
		return null
	var packed := load(GRASS_SEED_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	var seed_node := packed.instantiate() as Node2D
	if seed_node == null:
		return null
	var host := get_tree().current_scene if (get_tree() != null and get_tree().current_scene != null) else get_parent()
	if host != null:
		host.add_child(seed_node)
	return seed_node


func _get_enemies() -> Array:
	var tree := get_tree()
	if tree == null:
		return []
	return tree.get_nodes_in_group("enemies")


func _get_enemy_radius(enemy_node: Node2D) -> float:
	if enemy_node.has_method("get_hit_radius"):
		return float(enemy_node.call("get_hit_radius"))
	return 18.0


func _draw() -> void:
	if not is_instance_valid(pylon_a) or not is_instance_valid(pylon_b):
		return

	var a := to_local(pylon_a.global_position)
	var b := to_local(pylon_b.global_position)
	var col_a := ElementalComponent.get_element_color(pylon_a.element)
	var col_b := ElementalComponent.get_element_color(pylon_b.element)
	var fade := clampf(remaining_time / 0.8, 0.25, 1.0)

	var mid_col := col_a.lerp(col_b, 0.5)
	if infused_element != ElementalComponent.Element.NONE:
		mid_col = ElementalComponent.get_element_color(infused_element)

	var pulse_w := 10.0 + sin(_anim_time * 10.0) * 2.5
	if recipe_id == "thermal_melt_burst":
		var charge_ratio := clampf(_melt_charge_timer / 1.2, 0.0, 1.0)
		pulse_w = 8.0 + charge_ratio * 22.0

	draw_line(a, b, Color(mid_col.r, mid_col.g, mid_col.b, 0.28 * fade), pulse_w + 8.0)

	var steps := 12
	var seg_dir := (b - a).normalized() if a.distance_squared_to(b) > 1.0 else Vector2.RIGHT
	var perp := Vector2(-seg_dir.y, seg_dir.x)
	var prev_pt := a
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var base_pt := a.lerp(b, t)
		var wave := sin(_anim_time * 12.0 + t * TAU * 2.0) * 6.0 if (i < steps) else 0.0
		var pt := base_pt + perp * wave
		var seg_col := col_a.lerp(col_b, t)
		seg_col.a = 0.9 * fade
		draw_line(prev_pt, pt, seg_col, 3.2)
		prev_pt = pt

	# 沿线流动光点
	for k in range(3):
		var flow_t := fmod(_anim_time * 0.85 + float(k) / 3.0, 1.0)
		var orb_pos := a.lerp(b, flow_t)
		var orb_col := col_a.lerp(col_b, flow_t)
		orb_col.a = 0.95 * fade
		draw_circle(orb_pos, 4.5, orb_col)
