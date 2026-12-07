class_name BossResonantCore
extends BaseEnemy
## 第五关 Boss「元素谐振核」：双环八边形 + 4 颗公转卫星（2400 HP），二阶段转换，弹幕/元素护盾/召怪/虚弱循环。

const DEFAULT_DATA_PATH: String = "res://resources/data/enemies/boss_resonant_core.tres"
const PROJECTILE_SCENE_PATH: String = "res://scenes/enemies/EnemyProjectile.tscn"
const SWARMER_SCENE_PATH: String = "res://scenes/enemies/SwarmerEnemy.tscn"

const SHIELD_ELEMENTS: Array[int] = [
	ElementalComponent.Element.PYRO,
	ElementalComponent.Element.HYDRO,
	ElementalComponent.Element.CRYO,
	ElementalComponent.Element.DENDRO,
]


class OrbitBarrageState extends State:
	var _duration_timer: float = 4.5
	var _fire_timer: float = 0.6
	var _spiral_angle: float = 0.0
	var _orbit_angle: float = 0.0

	func enter(_msg: Dictionary = {}) -> void:
		var boss := actor as BossResonantCore
		if boss == null:
			return
		boss.set_shield_state(0.0, ElementalComponent.Element.NONE)
		var p2 := boss.is_phase_2()
		_duration_timer = 3.6 if p2 else 4.5
		_fire_timer = 0.55

	func physics_update(delta: float) -> void:
		var boss := actor as BossResonantCore
		if boss == null:
			return

		var p2 := boss.is_phase_2()
		_orbit_angle += delta * (0.95 if p2 else 0.65)
		var desired_pos := Vector2(cos(_orbit_angle) * 180.0, sin(_orbit_angle * 0.7) * 110.0)
		var to_desired := desired_pos - boss.global_position
		var desired_vel := to_desired.normalized() * boss.move_speed if to_desired.length() > 14.0 else Vector2.ZERO
		boss.apply_movement_and_knockback(desired_vel)

		_fire_timer -= delta
		if _fire_timer <= 0.0:
			_fire_timer = 0.85 if p2 else 1.15
			var count := 10 if p2 else 8
			var spd := 215.0 if p2 else 180.0
			boss.fire_radial_barrage(count, spd, _spiral_angle, 14.0)
			_spiral_angle += 0.35 if p2 else 0.22

		_duration_timer -= delta
		if _duration_timer <= 0.0:
			if boss.summon_cooldown_timer <= 0.0 and boss.count_active_non_boss_enemies() < 4:
				state_machine.transition_to("SummonAdds")
			else:
				state_machine.transition_to("ElementalShield")


class ElementalShieldState extends State:
	var _timer: float = 6.5
	var _fire_timer: float = 1.2

	func enter(_msg: Dictionary = {}) -> void:
		var boss := actor as BossResonantCore
		if boss == null:
			return
		_timer = 6.5
		_fire_timer = 1.1
		boss.activate_elemental_shield()

	func exit() -> void:
		var boss := actor as BossResonantCore
		if boss != null:
			boss.set_shield_state(0.0, ElementalComponent.Element.NONE)

	func physics_update(delta: float) -> void:
		var boss := actor as BossResonantCore
		if boss == null:
			return

		boss.apply_movement_and_knockback(Vector2.ZERO)

		if boss.check_shield_broken():
			state_machine.transition_to("Staggered")
			return

		_fire_timer -= delta
		if _fire_timer <= 0.0:
			_fire_timer = 1.35 if not boss.is_phase_2() else 1.05
			boss.fire_aimed_burst(3 if not boss.is_phase_2() else 5, 210.0, 14.0)

		_timer -= delta
		if _timer <= 0.0:
			state_machine.transition_to("OrbitBarrage")


class SummonAddsState extends State:
	var _timer: float = 0.8
	var _summoned: bool = false

	func enter(_msg: Dictionary = {}) -> void:
		_timer = 0.8
		_summoned = false
		var boss := actor as BossResonantCore
		if boss != null:
			boss.set_shield_state(0.0, ElementalComponent.Element.NONE)

	func physics_update(delta: float) -> void:
		var boss := actor as BossResonantCore
		if boss == null:
			return
		boss.apply_movement_and_knockback(Vector2.ZERO)
		if not _summoned:
			_summoned = true
			boss.summon_swarmer_adds(2)
			boss.summon_cooldown_timer = 9.0
		_timer -= delta
		if _timer <= 0.0:
			state_machine.transition_to("ElementalShield")


class StaggeredState extends State:
	var _timer: float = 2.2

	func enter(msg: Dictionary = {}) -> void:
		_timer = float(msg.get("duration", 2.2))
		var boss := actor as BossResonantCore
		if boss != null:
			boss.set_shield_state(0.0, ElementalComponent.Element.NONE)
			boss.is_staggered = true

	func exit() -> void:
		var boss := actor as BossResonantCore
		if boss != null:
			boss.is_staggered = false

	func physics_update(delta: float) -> void:
		var boss := actor as BossResonantCore
		if boss == null:
			return
		boss.apply_movement_and_knockback(Vector2.ZERO)
		_timer -= delta
		if _timer <= 0.0:
			state_machine.transition_to("OrbitBarrage")


var shield_element: int = ElementalComponent.Element.NONE
var is_staggered: bool = false
var summon_cooldown_timer: float = 3.0

var _shield_index: int = 0
var _shield_broken_flag: bool = false
var _base_shield_dr: float = 0.65
var _outer_rot: float = 0.0
var _inner_rot: float = 0.0
var _sat_rot: float = 0.0
var _boss_spawned_emitted: bool = false


func _ready() -> void:
	super._ready()
	if not has_meta("_pool_prewarming"):
		_emit_boss_spawned_once()


func _ensure_components() -> void:
	super._ensure_components()
	if enemy_data == null and ResourceLoader.exists(DEFAULT_DATA_PATH):
		enemy_data = ResourceLoader.load(DEFAULT_DATA_PATH) as EnemyData
	if state_machine != null and state_machine.get_node_or_null("OrbitBarrage") == null:
		var barrage := OrbitBarrageState.new()
		barrage.name = "OrbitBarrage"
		state_machine.add_child(barrage)
		var shield := ElementalShieldState.new()
		shield.name = "ElementalShield"
		state_machine.add_child(shield)
		var summon := SummonAddsState.new()
		summon.name = "SummonAdds"
		state_machine.add_child(summon)
		var stagger := StaggeredState.new()
		stagger.name = "Staggered"
		state_machine.add_child(stagger)
		state_machine.initial_state = NodePath("OrbitBarrage")


func _connect_component_signals() -> void:
	super._connect_component_signals()
	if not EventBus.reaction_triggered.is_connected(_on_reaction_triggered):
		EventBus.reaction_triggered.connect(_on_reaction_triggered)


func _on_setup_complete() -> void:
	_base_shield_dr = enemy_data.shield_damage_reduction if enemy_data != null else 0.65
	shield_element = ElementalComponent.Element.NONE
	if health_comp != null:
		health_comp.shield_damage_reduction = 0.0
	is_staggered = false
	summon_cooldown_timer = 3.0
	_shield_broken_flag = false
	if is_inside_tree() and not has_meta("_pool_prewarming"):
		_emit_boss_spawned_once()


func _on_acquired() -> void:
	_on_setup_complete()


func _on_released() -> void:
	_boss_spawned_emitted = false


func _emit_boss_spawned_once() -> void:
	if _boss_spawned_emitted or not is_inside_tree() or health_comp == null or has_meta("_pool_prewarming"):
		return
	_boss_spawned_emitted = true
	EventBus.boss_spawned.emit(self, display_name, health_comp.max_health)
	EventBus.boss_health_changed.emit(health_comp.current_health, health_comp.max_health, shield_element)


func _on_health_changed(current: float, maximum: float) -> void:
	super._on_health_changed(current, maximum)
	if not has_meta("_pool_prewarming"):
		EventBus.boss_health_changed.emit(current, maximum, shield_element)


func _on_enemy_dying() -> void:
	EventBus.boss_defeated.emit()


func is_phase_2() -> bool:
	return health_comp != null and health_comp.current_health <= health_comp.max_health * 0.5


func set_shield_state(dr: float, elem: int) -> void:
	shield_element = elem
	if health_comp != null:
		health_comp.shield_damage_reduction = dr
		EventBus.boss_health_changed.emit(health_comp.current_health, health_comp.max_health, shield_element)
	queue_redraw()


func activate_elemental_shield() -> void:
	_shield_broken_flag = false
	var elem := SHIELD_ELEMENTS[_shield_index % SHIELD_ELEMENTS.size()]
	_shield_index += 1
	if health_comp != null:
		health_comp._shield_cracked_timer = 0.0
		health_comp._superconduct_timer = 0.0
	set_shield_state(_base_shield_dr, elem)
	if elemental_comp != null:
		elemental_comp.set_or_refresh_aura(elem, ElementalComponent.GAUGE_STRONG)


func check_shield_broken() -> bool:
	if _shield_broken_flag:
		_shield_broken_flag = false
		return true
	if health_comp != null and health_comp.is_shield_cracked():
		return true
	return false


func apply_lightning_strike(raw_dmg: float, grade: String = "OK") -> void:
	if grade == "PERFECT" and shield_element != ElementalComponent.Element.NONE:
		_shield_broken_flag = true
	super.apply_lightning_strike(raw_dmg, grade)


func _on_reaction_triggered(world_pos: Vector2, _reaction_id: String, _disp: String, _col: Color, target: Node) -> void:
	if _is_dying or shield_element == ElementalComponent.Element.NONE:
		return
	if target == self or world_pos.distance_to(global_position) <= hit_radius + 48.0:
		_shield_broken_flag = true


func _physics_process(delta: float) -> void:
	if summon_cooldown_timer > 0.0:
		summon_cooldown_timer = maxf(0.0, summon_cooldown_timer - delta)
	var rot_mult := 1.6 if is_phase_2() else 1.0
	if is_staggered:
		rot_mult = 0.2
	_outer_rot += delta * 0.7 * rot_mult
	_inner_rot -= delta * 1.15 * rot_mult
	_sat_rot += delta * 1.8 * rot_mult
	super._physics_process(delta)


func fire_radial_barrage(count: int, speed: float, angle_offset: float, dmg: float) -> void:
	var col := Color(2.5, 0.75, 2.8, 1.0) if is_phase_2() else Color(2.2, 0.55, 2.4, 1.0)
	for i in range(count):
		var ang := angle_offset + (TAU / float(count)) * float(i)
		var dir := Vector2.from_angle(ang)
		_spawn_projectile(global_position + dir * (hit_radius + 8.0), dir * speed, dmg, col)


func fire_aimed_burst(count: int, speed: float, dmg: float) -> void:
	var player := get_target_player()
	var base_ang := 0.0
	if player != null and is_instance_valid(player):
		base_ang = (player.global_position - global_position).angle()
	var col := ElementalComponent.get_element_color(shield_element) if shield_element != ElementalComponent.Element.NONE else Color(2.4, 0.65, 2.4, 1.0)
	var half := float(count - 1) * 0.5
	for i in range(count):
		var ang := base_ang + (float(i) - half) * 0.24
		var dir := Vector2.from_angle(ang)
		_spawn_projectile(global_position + dir * (hit_radius + 8.0), dir * speed, dmg, col)


func _spawn_projectile(pos: Vector2, vel: Vector2, dmg: float, color: Color) -> void:
	var tree := get_tree()
	var scene := tree.current_scene if tree != null else null
	if scene != null and scene.has_method("spawn_pooled_projectile"):
		scene.call("spawn_pooled_projectile", pos, vel, dmg, color)
		return
	if not ResourceLoader.exists(PROJECTILE_SCENE_PATH):
		return
	var packed := ResourceLoader.load(PROJECTILE_SCENE_PATH) as PackedScene
	if packed == null:
		return
	var proj := packed.instantiate() as EnemyProjectile
	if proj == null:
		return
	var host := scene if scene != null else get_parent()
	if host == null:
		proj.queue_free()
		return
	host.add_child(proj)
	proj.setup(pos, vel, dmg, color)


func count_active_non_boss_enemies() -> int:
	var tree := get_tree()
	if tree == null:
		return 0
	var count := 0
	for n in tree.get_nodes_in_group("enemies"):
		if (
			n != null
			and is_instance_valid(n)
			and not n.is_queued_for_deletion()
			and n.process_mode != Node.PROCESS_MODE_DISABLED
			and n.get("_is_dying") != true
			and n.get("is_boss") != true
			and n.get("is_dummy") != true
		):
			count += 1
	return count


func summon_swarmer_adds(max_spawn: int = 2) -> void:
	var active := count_active_non_boss_enemies()
	var to_spawn := mini(max_spawn, maxi(0, 4 - active))
	if to_spawn <= 0:
		return

	var tree := get_tree()
	var scene := tree.current_scene if tree != null else null
	var swarmer_data := GameManager.load_enemy_data("swarmer") if GameManager != null else null

	for i in range(to_spawn):
		var ang := randf() * TAU + float(i) * PI
		var spawn_pos := global_position + Vector2.from_angle(ang) * (hit_radius + 54.0)
		if scene != null and scene.has_method("spawn_pooled_enemy"):
			scene.call("spawn_pooled_enemy", "swarmer", spawn_pos)
			continue
		if ResourceLoader.exists(SWARMER_SCENE_PATH):
			var packed := ResourceLoader.load(SWARMER_SCENE_PATH) as PackedScene
			if packed != null:
				var add := packed.instantiate() as BaseEnemy
				var host := scene if scene != null else get_parent()
				if add != null and host != null:
					host.add_child(add)
					add.global_position = spawn_pos
					add.setup(swarmer_data)


func _draw_body() -> void:
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	var p2 := is_phase_2()

	# 外层旋转八边形
	var outer_pts := _make_octagon_points(hit_radius, _outer_rot)
	var fill_col := body_color
	if _hit_flash_timer > 0.0:
		fill_col = Color(2.8, 2.8, 2.8, 1.0)
	elif frozen:
		fill_col = Color(0.7, 2.0, 2.9, 0.95)
	elif is_staggered:
		fill_col = Color(0.8, 0.65, 1.2, 0.85)
	elif p2:
		fill_col = Color(2.1, 0.35, 2.8, 0.95)

	draw_colored_polygon(outer_pts, fill_col)
	var outer_loop := PackedVector2Array(outer_pts)
	outer_loop.append(outer_pts[0])
	draw_polyline(outer_loop, outline_color, 3.0)

	# 内层反向旋转八边形
	var inner_pts := _make_octagon_points(hit_radius * 0.56, _inner_rot)
	var inner_loop := PackedVector2Array(inner_pts)
	inner_loop.append(inner_pts[0])
	draw_polyline(inner_loop, Color(2.4, 1.9, 3.5, 0.95), 2.2)

	# 4 颗公转卫星
	for i in range(4):
		var ang := _sat_rot + float(i) * (PI * 0.5)
		var sat_pos := Vector2.from_angle(ang) * (hit_radius + 18.0)
		draw_circle(sat_pos, 7.0, Color(1.8, 1.1, 3.2, 0.95))
		draw_arc(sat_pos, 9.5, 0.0, TAU, 16, outline_color, 1.5)

	# 元素护盾外环
	if shield_element != ElementalComponent.Element.NONE:
		var s_col := ElementalComponent.get_element_color(shield_element)
		var shield_pts := _make_octagon_points(hit_radius + 13.0, -_outer_rot * 0.5)
		var shield_loop := PackedVector2Array(shield_pts)
		shield_loop.append(shield_pts[0])
		draw_polyline(shield_loop, Color(s_col.r, s_col.g, s_col.b, 0.95), 4.0)

	# 虚弱提示裂纹
	if is_staggered:
		draw_arc(Vector2.ZERO, hit_radius + 10.0, 0.0, TAU, 16, Color(2.8, 2.8, 1.1, 0.8), 2.0)


static func _make_octagon_points(radius: float, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(8):
		var ang := rot + (TAU / 8.0) * float(i)
		pts.append(Vector2.from_angle(ang) * radius)
	return pts
