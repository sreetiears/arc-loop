class_name PylonBridge
extends Node2D
## 双桩元素共鸣通道（独立 5s 存续，不占用玩家雷绳长度）：支持全部 7 组跨属性通道与同频超频通道。

const GRASS_SEED_SCENE_PATH: String = "res://scenes/world/GrassSeed.tscn"
const LINE_HIT_WIDTH: float = 34.0
const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const SHARD_SHAPE_SPARK: int = 1
const SHARD_SHAPE_FLAME: int = 4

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
var _melt_glow_sprite: Sprite2D = null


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
	_sync_melt_glow_sprite()
	queue_redraw()


func _sync_melt_glow_sprite() -> void:
	if recipe_id == "thermal_melt_burst":
		if (_melt_glow_sprite == null or not is_instance_valid(_melt_glow_sprite)) and VFXManager != null:
			_melt_glow_sprite = VFXManager.create_soft_glow_sprite(Color(1.0, 0.56, 0.24, 1.0), 78.0, 0.12)
			if _melt_glow_sprite != null:
				_melt_glow_sprite.name = "MeltGlowSprite"
				_melt_glow_sprite.show_behind_parent = true
				add_child(_melt_glow_sprite)
		if _melt_glow_sprite != null and is_instance_valid(_melt_glow_sprite):
			_melt_glow_sprite.visible = true
			_melt_glow_sprite.modulate = Color(1.0, 0.64, 0.28, 0.12)
			if is_instance_valid(pylon_a) and is_instance_valid(pylon_b):
				_melt_glow_sprite.position = to_local((pylon_a.global_position + pylon_b.global_position) * 0.5)
	elif _melt_glow_sprite != null and is_instance_valid(_melt_glow_sprite):
		_melt_glow_sprite.visible = false


func refresh(new_duration: float = 5.0) -> void:
	remaining_time = maxf(remaining_time, new_duration)
	duration = maxf(duration, new_duration)


func _process(delta: float) -> void:
	if not is_instance_valid(pylon_a) or not is_instance_valid(pylon_b) or pylon_a.is_queued_for_deletion() or pylon_b.is_queued_for_deletion():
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
			if _melt_glow_sprite != null and is_instance_valid(_melt_glow_sprite):
				var charge_ratio := clampf(_melt_charge_timer / 1.2, 0.0, 1.0)
				_melt_glow_sprite.visible = true
				_melt_glow_sprite.position = to_local((pos_a + pos_b) * 0.5)
				var glow_alpha := clampf(lerpf(0.08, 0.28, charge_ratio), 0.0, 0.28)
				_melt_glow_sprite.modulate = Color(1.0, lerpf(0.68, 0.44, charge_ratio), lerpf(0.28, 0.18, charge_ratio), glow_alpha)
				var pulse := 1.0 + 0.08 * sin(_anim_time * 22.0)
				_melt_glow_sprite.scale = Vector2.ONE * (lerpf(62.0, 114.0, charge_ratio) / 64.0) * pulse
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
		if enemy_pos.distance_to(closest) > hit_r:
			continue

		if ec != null:
			ec.apply_element(ElementalComponent.Element.HYDRO, 1.0, "pylon_bridge", true, self)
			ec.apply_element(ElementalComponent.Element.ELECTRO, 1.0, "pylon_bridge", true, self)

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


func _tick_burning_thorns(a: Vector2, b: Vector2) -> void:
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
		if enemy_node.global_position.distance_to(closest) > hit_r:
			continue

		if ec != null:
			ec.apply_element(ElementalComponent.Element.DENDRO, 1.0, "pylon_bridge", true, self)
			if is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
				ec.apply_element(ElementalComponent.Element.PYRO, 1.0, "pylon_bridge", true, self)
			if is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
				ec.apply_element(ElementalComponent.Element.ELECTRO, 1.0, "pylon_bridge", true, self)
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)


func _tick_permafrost_shatter(a: Vector2, b: Vector2) -> void:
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
		if enemy_pos.distance_to(closest) > hit_r:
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


func _execute_thermal_melt_burst(a: Vector2, b: Vector2) -> void:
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
		if enemy_node.global_position.distance_to(closest) > hit_r:
			continue
		if hc != null:
			hc.apply_elemental_damage(135.0, ElementalComponent.Element.PYRO, true, true, true, false, true, "thermal_melt_burst")
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)

	var mid := (a + b) * 0.5
	if is_inside_tree() and VFXManager != null:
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
		if enemy_node.global_position.distance_to(closest) > hit_r:
			continue

		if ec != null:
			ec.apply_element(ElementalComponent.Element.CRYO, 1.0, "pylon_bridge", true, self)
			ec.apply_slow(0.50, 3.5)

		if is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
			if hc != null:
				hc.apply_superconduct_debuff(6.0)
				hc.apply_elemental_damage(24.0, ElementalComponent.Element.CRYO, false, true, false, false, false, "rime_spore")
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)

	var spawn_pos := a.lerp(b, randf_range(0.25, 0.75)) + Vector2(randf_range(-20.0, 20.0), randf_range(-20.0, 20.0))
	var seed_node := _spawn_grass_seed()
	if seed_node != null and seed_node.has_method("setup"):
		seed_node.call("setup", spawn_pos, false, true, 0.45)


func _pull_toward_corridor(a: Vector2, b: Vector2, pull_radius: float, delta: float) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var pull_speed := 320.0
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
		var dist := delta_vec.length()
		if dist > 12.0 and dist <= pull_radius:
			enemy_node.global_position += (delta_vec / dist) * minf(dist - 8.0, pull_speed * delta)
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)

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
	elif infused_element != ElementalComponent.Element.NONE and EnemySpatialGrid != null:
		var seg_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var seg_count: int = _query_enemies_in_segment_into(a, b, 140.0, seg_buf, false)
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
			if enemy_node.global_position.distance_to(closest) <= 140.0:
				if ec != null:
					ec.apply_element(infused_element, 1.0, "pylon_bridge", true, self)
				if hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
					hc.apply_elemental_damage(24.0, infused_element, false, true, false, false, false, "anemo_corridor")
		EnemySpatialGrid.release_query_buffer(seg_buf)


func _tick_same_element_overclock(a: Vector2, b: Vector2) -> void:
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
		if enemy_node.global_position.distance_to(closest) > hit_r:
			continue

		if ec != null and infused_element != ElementalComponent.Element.NONE:
			ec.apply_element(infused_element, 1.0, "pylon_bridge", true, self)
		if hc != null and is_instance_valid(enemy_node) and not enemy_node.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
			hc.apply_elemental_damage(24.0, infused_element, false, true, false, false, false, "same_element_overclock")
	if has_grid:
		EnemySpatialGrid.release_query_buffer(seg_buf)


func _spawn_grass_seed() -> Node2D:
	if ReactionResolver != null:
		return ReactionResolver.acquire_grass_seed(get_parent())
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


func _get_enemies_in_segment(a: Vector2, b: Vector2, bridge_radius: float, include_hit_radius: bool = true) -> Array[Node2D]:
	var out: Array[Node2D] = []
	_query_enemies_in_segment_into(a, b, bridge_radius, out, include_hit_radius)
	return out


func _get_enemies() -> Array:
	if EnemySpatialGrid == null:
		return []
	return EnemySpatialGrid.get_active_enemies()


func _get_enemy_radius(enemy_node: Node2D) -> float:
	if enemy_node is BaseEnemy:
		return (enemy_node as BaseEnemy).hit_radius
	if enemy_node is TestEnemy:
		return (enemy_node as TestEnemy).hit_radius
	if enemy_node.has_method("get_hit_radius"):
		return float(enemy_node.call("get_hit_radius"))
	return 18.0


func _draw() -> void:
	if not is_instance_valid(pylon_a) or not is_instance_valid(pylon_b) or pylon_a.is_queued_for_deletion() or pylon_b.is_queued_for_deletion():
		return

	var a := to_local(pylon_a.global_position)
	var b := to_local(pylon_b.global_position)
	var seg := b - a
	var seg_len := seg.length()
	if seg_len < 1.0:
		return
	var dir := seg / seg_len
	var perp := Vector2(-dir.y, dir.x)
	var fade := clampf(remaining_time / 0.8, 0.25, 1.0)
	var ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.90 * fade)

	match recipe_id:
		"hyperbloom_line":
			_draw_hyperbloom_line(a, b, seg_len, perp, fade, ink)
		"vaporize_overload":
			_draw_vaporize_overload(a, b, fade, ink)
		"burning_thorns":
			_draw_burning_thorns(a, b, seg_len, dir, perp, fade, ink)
		"permafrost_shatter":
			_draw_permafrost_shatter(a, b, seg_len, dir, perp, fade, ink)
		"thermal_melt_burst":
			_draw_thermal_melt_burst(a, b, seg_len, dir, perp, fade, ink)
		"rime_spore_array":
			_draw_rime_spore_array(a, b, seg_len, dir, perp, fade, ink)
		"anemo_corridor":
			_draw_anemo_corridor(a, b, seg_len, dir, perp, fade, ink)
		"same_element_overclock":
			_draw_same_element_overclock(a, b, dir, perp, fade, ink)
		_:
			_draw_default_bridge(a, b, fade, ink)


func _draw_hyperbloom_line(a: Vector2, b: Vector2, seg_len: float, perp: Vector2, fade: float, ink: Color) -> void:
	var segs := clampi(int(seg_len / 14.0), 12, 32)
	var vine_a := PackedVector2Array()
	var vine_b := PackedVector2Array()
	for i in range(segs + 1):
		var u := float(i) / float(segs)
		var base_pt := a.lerp(b, u)
		var env := sin(u * PI)
		var wave := sin(u * TAU * 2.5 - _anim_time * 4.2) * (6.8 * (0.35 + 0.65 * env))
		vine_a.append(base_pt + perp * wave)
		vine_b.append(base_pt - perp * wave)

	var dendro_col := Color(0.36, 0.84, 0.44, 0.92 * fade)
	var electro_col := Color(0.68, 0.48, 0.96, 0.90 * fade)
	draw_polyline(vine_a, ink, 4.0, true)
	draw_polyline(vine_a, dendro_col, 2.2, true)
	draw_polyline(vine_b, ink, 4.0, true)
	draw_polyline(vine_b, electro_col, 2.2, true)

	for u in [0.25, 0.5, 0.75]:
		var bud_pos := a.lerp(b, u)
		var pulse := 0.5 + 0.5 * sin(_anim_time * 6.5 + u * 9.0)
		var bud_r := lerpf(3.6, 5.4, pulse)
		draw_circle(bud_pos, bud_r + 1.4, ink)
		draw_circle(bud_pos, bud_r, Color(0.46, 0.92, 0.54, 0.95 * fade))
		draw_circle(bud_pos, bud_r * 0.48, Color(0.84, 0.72, 1.0, 0.95 * fade))


func _draw_vaporize_overload(a: Vector2, b: Vector2, fade: float, ink: Color) -> void:
	# 粗实半透明蒸腾白雾底带 (width=14.0, alpha=0.22)
	draw_line(a, b, Color(0.92, 0.90, 0.94, 0.22 * fade), 14.0)
	draw_line(a, b, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.62 * fade), 4.0)
	draw_line(a, b, Color(0.95, 0.93, 0.90, 0.74 * fade), 2.0)

	var orange_col := Color(0.98, 0.52, 0.22, 0.95 * fade)
	var blue_col := Color(0.32, 0.74, 0.98, 0.95 * fade)
	var dot_count := 5
	for i in range(dot_count):
		var u := fmod((float(i) / float(dot_count)) + _anim_time * 1.45, 1.0)
		var pos := a.lerp(b, u)
		var flash := 0.5 + 0.5 * sin(_anim_time * 18.0 + float(i) * 2.1)
		var r := lerpf(3.0, 5.2, flash)
		var dot_col := orange_col if (i % 2 == 0) else blue_col
		draw_circle(pos, r + 1.5, ink)
		draw_circle(pos, r, dot_col)
		draw_circle(pos, r * 0.42, Color(0.98, 0.97, 0.94, 0.95 * fade))


func _draw_burning_thorns(a: Vector2, b: Vector2, seg_len: float, dir: Vector2, perp: Vector2, fade: float, ink: Color) -> void:
	var segs := clampi(int(seg_len / 14.0), 12, 32)
	var helix_a := PackedVector2Array()
	var helix_b := PackedVector2Array()
	for i in range(segs + 1):
		var u := float(i) / float(segs)
		var base_pt := a.lerp(b, u)
		var phase := u * TAU * 3.0 - _anim_time * 5.0
		helix_a.append(base_pt + perp * (sin(phase) * 6.6))
		helix_b.append(base_pt + perp * (sin(phase + PI) * 6.6))

	var pyro_col := Color(0.96, 0.42, 0.16, 0.94 * fade)
	var thorn_green := Color(0.24, 0.58, 0.28, 0.92 * fade)
	draw_polyline(helix_b, ink, 4.0, true)
	draw_polyline(helix_b, thorn_green, 2.2, true)
	draw_polyline(helix_a, ink, 4.0, true)
	draw_polyline(helix_a, pyro_col, 2.2, true)

	var thorn_count := clampi(int(seg_len / 28.0), 4, 14)
	for i in range(1, thorn_count):
		var u := float(i) / float(thorn_count)
		var base_c := a.lerp(b, u)
		var side := 1.0 if (i % 2 == 0) else -1.0
		var tip := base_c + perp * (side * 10.0)
		var p_l := base_c - dir * 3.8 + perp * (side * 2.0)
		var p_r := base_c + dir * 3.8 + perp * (side * 2.0)
		var fang := PackedVector2Array([p_l, tip, p_r])
		var fang_loop := PackedVector2Array([p_l, tip, p_r, p_l])
		draw_colored_polygon(fang, Color(1.0, 0.62, 0.22, 0.95 * fade))
		draw_polyline(fang_loop, ink, 1.5, true)


func _draw_permafrost_shatter(a: Vector2, b: Vector2, seg_len: float, dir: Vector2, perp: Vector2, fade: float, ink: Color) -> void:
	var segs := clampi(int(seg_len / 18.0), 8, 22)
	var ridge := PackedVector2Array()
	for i in range(segs + 1):
		var u := float(i) / float(segs)
		var pt := a.lerp(b, u)
		if i > 0 and i < segs:
			var jitter := sin(float(i) * 19.37 + 1.7) * 5.6
			pt += perp * jitter
		ridge.append(pt)

	var ice_cyan := Color(0.42, 0.84, 0.96, 0.94 * fade)
	var frost_white := Color(0.92, 0.98, 1.0, 0.95 * fade)
	draw_polyline(ridge, ink, 5.2, true)
	draw_polyline(ridge, ice_cyan, 3.0, true)
	draw_polyline(ridge, frost_white, 1.2, true)

	for i in range(1, ridge.size() - 1):
		var v := ridge[i]
		var side := 1.0 if (i % 2 == 0) else -1.0
		var spike_len := 8.5 + 3.0 * absf(sin(float(i) * 7.13))
		var tip := v + perp * (side * spike_len)
		var bl := v - dir * 2.8
		var br := v + dir * 2.8
		var icicle := PackedVector2Array([bl, tip, br])
		var icicle_loop := PackedVector2Array([bl, tip, br, bl])
		draw_colored_polygon(icicle, ice_cyan)
		draw_polyline(icicle_loop, ink, 1.4, true)


func _draw_thermal_melt_burst(a: Vector2, b: Vector2, seg_len: float, dir: Vector2, perp: Vector2, fade: float, ink: Color) -> void:
	var charge_ratio := clampf(_melt_charge_timer / 1.2, 0.0, 1.0)
	var jitter_amp := lerpf(1.2, 6.8, charge_ratio)
	var segs := clampi(int(seg_len / 16.0), 10, 24)
	var pts := PackedVector2Array()
	for i in range(segs + 1):
		var u := float(i) / float(segs)
		var pt := a.lerp(b, u)
		if i > 0 and i < segs:
			var wave := sin(_anim_time * 42.0 + float(i) * 2.9) * jitter_amp
			pt += perp * wave
		pts.append(pt)

	var body_w := lerpf(4.2, 10.5, charge_ratio)
	var outer_col := Color(0.96, 0.36, 0.22, 0.94 * fade).lerp(Color(1.0, 0.72, 0.28, 0.96 * fade), charge_ratio)
	var core_col := Color(1.0, 0.92, 0.64, 0.96 * fade)
	draw_polyline(pts, ink, body_w + 2.4, true)
	draw_polyline(pts, outer_col, body_w, true)
	draw_polyline(pts, core_col, maxf(1.4, body_w * 0.38), true)

	var mid := (a + b) * 0.5
	var speed := lerpf(1.8, 3.6, charge_ratio)
	for k in range(3):
		var t_stream := fmod(_anim_time * speed + float(k) / 3.0, 1.0)
		var p_from_a := a.lerp(mid, t_stream)
		var p_from_b := b.lerp(mid, t_stream)
		var orb_r := lerpf(3.2, 5.4, charge_ratio) * (1.0 - t_stream * 0.25)
		draw_circle(p_from_a, orb_r + 1.4, ink)
		draw_circle(p_from_a, orb_r, Color(1.0, 0.52, 0.24, 0.96 * fade))
		draw_circle(p_from_b, orb_r + 1.4, ink)
		draw_circle(p_from_b, orb_r, Color(0.56, 0.88, 1.0, 0.96 * fade))

	var core_r := lerpf(5.5, 11.5, charge_ratio)
	var diamond := PackedVector2Array([
		mid + dir * core_r,
		mid + perp * (core_r * 0.68),
		mid - dir * core_r,
		mid - perp * (core_r * 0.68),
	])
	var diamond_loop := PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]])
	draw_colored_polygon(diamond, Color(1.0, 0.76, 0.28, 0.96 * fade))
	draw_polyline(diamond_loop, ink, 1.8, true)


func _draw_rime_spore_array(a: Vector2, b: Vector2, seg_len: float, dir: Vector2, perp: Vector2, fade: float, ink: Color) -> void:
	var rail_offset := perp * 6.0
	var ice_col := Color(0.48, 0.84, 0.96, 0.92 * fade)
	var green_col := Color(0.46, 0.90, 0.50, 0.92 * fade)

	# 冰蓝实线轨
	draw_line(a + rail_offset, b + rail_offset, ink, 3.8)
	draw_line(a + rail_offset, b + rail_offset, ice_col, 2.0)

	# 嫩绿虚线轨
	var dash_len := 14.0
	var gap_len := 10.0
	var step_len := dash_len + gap_len
	var shift := fmod(_anim_time * 24.0, step_len)
	var cursor := -shift
	while cursor < seg_len:
		var d0 := maxf(0.0, cursor)
		var d1 := minf(seg_len, cursor + dash_len)
		if d1 > d0 + 1.0:
			var p0 := a - rail_offset + dir * d0
			var p1 := a - rail_offset + dir * d1
			draw_line(p0, p1, ink, 3.8)
			draw_line(p0, p1, green_col, 2.0)
		cursor += step_len

	# 沿线缓速漂浮微孢子点
	for i in range(6):
		var u := fmod((float(i) / 6.0) + _anim_time * 0.16, 1.0)
		var drift := sin(_anim_time * 2.4 + float(i) * 1.9) * 5.0
		var sp_pos := a.lerp(b, u) + perp * drift
		var sp_col := ice_col if (i % 2 == 0) else green_col
		draw_circle(sp_pos, 3.4, ink)
		draw_circle(sp_pos, 2.2, sp_col)


func _draw_anemo_corridor(a: Vector2, b: Vector2, seg_len: float, dir: Vector2, perp: Vector2, fade: float, ink: Color) -> void:
	var tint := ElementalComponent.get_element_color(infused_element) if infused_element != ElementalComponent.Element.NONE else ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO)
	var main_col := Color(tint.r, tint.g, tint.b, 0.92 * fade)
	var light_col := Color(minf(1.0, tint.r + 0.30), minf(1.0, tint.g + 0.30), minf(1.0, tint.b + 0.30), 0.92 * fade)

	# 中轴线
	draw_line(a, b, ink, 4.0)
	draw_line(a, b, Color(tint.r, tint.g, tint.b, 0.72 * fade), 2.0)

	# 两侧向中轴线斜向内吸的流动风纹 `>` 箭头虚线动画
	var step := 32.0
	var count := clampi(int(seg_len / step), 3, 14)
	var phase := fmod(_anim_time * 2.2, 1.0)
	for i in range(count):
		var u := (float(i) + phase) / float(count)
		if u > 0.96 or u < 0.04:
			continue
		var center_pt := a.lerp(b, u)
		var wing_top := center_pt - dir * 10.0 + perp * 12.0
		var wing_bot := center_pt - dir * 10.0 - perp * 12.0
		var chevron := PackedVector2Array([wing_top, center_pt + dir * 2.0, wing_bot])
		draw_polyline(chevron, ink, 3.6, true)
		draw_polyline(chevron, main_col, 2.0, true)
		draw_polyline(chevron, light_col, 0.9, true)


func _draw_same_element_overclock(a: Vector2, b: Vector2, dir: Vector2, perp: Vector2, fade: float, ink: Color) -> void:
	var elem_id := infused_element if infused_element != ElementalComponent.Element.NONE else pylon_a.element
	var elem_col := ElementalComponent.get_element_color(elem_id)
	var track_col := Color(elem_col.r, elem_col.g, elem_col.b, 0.92 * fade)
	var core_col := Color(minf(1.0, elem_col.r + 0.35), minf(1.0, elem_col.g + 0.35), minf(1.0, elem_col.b + 0.35), 0.96 * fade)

	draw_line(a, b, ink, 7.2)
	draw_line(a, b, track_col, 4.4)
	draw_line(a, b, core_col, 1.6)

	# 双向高频对流粗脉冲流光
	for k in range(3):
		var u_fwd := fmod(_anim_time * 2.35 + float(k) / 3.0, 1.0)
		var u_rev := 1.0 - fmod(_anim_time * 2.35 + float(k) / 3.0 + 0.16, 1.0)
		for u in [u_fwd, u_rev]:
			var p := a.lerp(b, u)
			draw_circle(p, 4.8, ink)
			draw_circle(p, 3.3, track_col)
			draw_circle(p, 1.6, core_col)

	# 中心菱形谐振节点
	var mid := (a + b) * 0.5
	var node_r := 10.5 + 1.8 * sin(_anim_time * 8.0)
	var outer_d := PackedVector2Array([
		mid + dir * node_r,
		mid + perp * (node_r * 0.72),
		mid - dir * node_r,
		mid - perp * (node_r * 0.72),
	])
	var outer_loop := PackedVector2Array([outer_d[0], outer_d[1], outer_d[2], outer_d[3], outer_d[0]])
	draw_colored_polygon(outer_d, track_col)
	draw_polyline(outer_loop, ink, 2.0, true)
	var inner_d := PackedVector2Array([
		mid + dir * (node_r * 0.50),
		mid + perp * (node_r * 0.36),
		mid - dir * (node_r * 0.50),
		mid - perp * (node_r * 0.36),
	])
	draw_colored_polygon(inner_d, core_col)


func _draw_default_bridge(a: Vector2, b: Vector2, fade: float, ink: Color) -> void:
	var col_a := ElementalComponent.get_element_color(pylon_a.element)
	var col_b := ElementalComponent.get_element_color(pylon_b.element)
	var mid_pt := (a + b) * 0.5
	draw_line(a, b, ink, 4.8)
	draw_line(a, mid_pt, Color(col_a.r, col_a.g, col_a.b, 0.88 * fade), 2.6)
	draw_line(mid_pt, b, Color(col_b.r, col_b.g, col_b.b, 0.88 * fade), 2.6)
