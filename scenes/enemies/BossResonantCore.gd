class_name BossResonantCore
extends BaseEnemy
## 第五关 Boss「元素谐振核」：双环八边形 + 4 颗公转卫星（3600 HP），二阶段转换，弹幕/元素护盾/召怪/虚弱循环。

const DEFAULT_DATA: EnemyData = preload("res://resources/data/enemies/boss_resonant_core.tres")
const PROJECTILE_SCENE: PackedScene = preload("res://scenes/enemies/EnemyProjectile.tscn")
const SWARMER_SCENE: PackedScene = preload("res://scenes/enemies/SwarmerEnemy.tscn")
const SHARD_SHAPE_SPARK: int = 1
const FROZEN_FILL_COLOR: Color = Color(0.48, 0.78, 0.92, 0.96)
const STAGGER_FILL_COLOR: Color = Color(0.56, 0.48, 0.70, 0.90)
const P2_FILL_COLOR: Color = Color(0.70, 0.24, 0.68, 0.96)
const FROZEN_LINE_COLOR: Color = Color(0.28, 0.56, 0.72, 1.0)
const INNER_FRAME_BASE_COLOR: Color = Color(0.88, 0.72, 0.38, 0.90)
const PUPIL_P1_COLOR: Color = Color(0.92, 0.78, 0.42, 1.0)
const PUPIL_P2_COLOR: Color = Color(0.94, 0.42, 0.52, 1.0)
const CORE_IRIS_COLOR: Color = Color(0.10, 0.08, 0.14, 1.0)
const SAT_FILL_COLOR: Color = Color(0.72, 0.48, 0.86, 0.95)
const SAT_LINE_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const STAGGER_RING_COLOR: Color = Color(0.92, 0.78, 0.38, 0.80)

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
			_fire_timer = 1.05 if p2 else 1.38
			var count := 10 if p2 else 8
			var spd := 170.0 if p2 else 142.0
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
		boss._spawn_shield_telegraph()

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
			_fire_timer = 1.60 if not boss.is_phase_2() else 1.25
			boss.fire_aimed_burst(3 if not boss.is_phase_2() else 5, 165.0, 14.0)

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
	var _timer: float = 2.5

	func enter(msg: Dictionary = {}) -> void:
		_timer = float(msg.get("duration", 2.5))
		var boss := actor as BossResonantCore
		if boss != null:
			boss.notify_shield_shattered("boss_elemental_shield")
			boss.set_shield_state(0.0, ElementalComponent.Element.NONE)
			boss.is_staggered = true
			boss._stagger_arc_timer = 0.0
			boss._spawn_stagger_callout()

	func exit() -> void:
		var boss := actor as BossResonantCore
		if boss != null:
			boss.is_staggered = false
			boss._stagger_arc_timer = 0.0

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
var _shield_shatter_emitted: bool = false
var _phase2_announced: bool = false
var _base_shield_dr: float = 0.65
var _outer_rot: float = 0.0
var _inner_rot: float = 0.0
var _sat_rot: float = 0.0
var _boss_spawned_emitted: bool = false
var _p2_flash_timer: float = 0.0
var _stagger_arc_timer: float = 0.0
var _sat_trails: Array = [[], [], [], []]
var _outer_oct_pts: PackedVector2Array = PackedVector2Array()
var _outer_oct_loop: PackedVector2Array = PackedVector2Array()
var _inner_oct_pts: PackedVector2Array = PackedVector2Array()
var _inner_oct_loop: PackedVector2Array = PackedVector2Array()
var _shield_oct_pts: PackedVector2Array = PackedVector2Array()
var _shield_oct_loop: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	super._init()
	_outer_oct_pts.resize(8)
	_outer_oct_loop.resize(9)
	_inner_oct_pts.resize(8)
	_inner_oct_loop.resize(9)
	_shield_oct_pts.resize(8)
	_shield_oct_loop.resize(9)


func _ready() -> void:
	super._ready()
	if not has_meta("_pool_prewarming"):
		_emit_boss_spawned_once()


func _ensure_components() -> void:
	super._ensure_components()
	if enemy_data == null:
		enemy_data = DEFAULT_DATA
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
	_shield_shatter_emitted = false
	_phase2_announced = false
	_p2_flash_timer = 0.0
	_stagger_arc_timer = 0.0
	_clear_satellite_trails()
	if is_inside_tree() and not has_meta("_pool_prewarming"):
		_emit_boss_spawned_once()


func _on_acquired() -> void:
	_on_setup_complete()


func _on_released() -> void:
	_boss_spawned_emitted = false
	_p2_flash_timer = 0.0
	_stagger_arc_timer = 0.0
	_clear_satellite_trails()


func _clear_satellite_trails() -> void:
	if _sat_trails.size() != 4:
		_sat_trails = [[], [], [], []]
		return
	for t in _sat_trails:
		t.clear()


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
		if not _phase2_announced and not _is_dying and current > 0.0 and maximum > 0.0 and current <= maximum * 0.5:
			_phase2_announced = true
			_trigger_phase_2_announcement()


func _trigger_phase_2_announcement() -> void:
	_p2_flash_timer = 0.65
	EventBus.impact_hitstop_requested.emit(
		global_position,
		3,
		Color(0.92, 0.28, 0.46, 1.0),
		260.0,
		Vector2.ZERO
	)
	EventBus.cinematic_closeup_requested.emit(
		global_position,
		1.26,
		0.22,
		0.56,
		2,
		Color(0.92, 0.28, 0.46, 1.0),
		"相位过载 · II"
	)
	EventBus.hitstop_requested.emit(0.08, 0.07)
	EventBus.camera_shake_requested.emit(11.0, 0.30)
	var vfx_mgr := get_node_or_null("/root/VFXManager")
	if vfx_mgr != null and vfx_mgr.has_method("spawn_burst_ring"):
		vfx_mgr.call("spawn_burst_ring", global_position, hit_radius * 0.8, 380.0, Color(0.76, 0.16, 0.28, 0.88), 0.42, 1.0, 8, false)
	var audio_mgr := get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_sfx"):
		audio_mgr.call("play_sfx", "boss_spawn", 1.18)
	_spawn_phase_2_popup()


func _spawn_phase_2_popup() -> void:
	_spawn_callout_popup("相位过载 · II", Color(0.92, 0.45, 1.0, 1.0), Vector2(0.0, -32.0))


func _spawn_shield_telegraph() -> void:
	if not is_inside_tree() or has_meta("_pool_prewarming") or shield_element == ElementalComponent.Element.NONE:
		return
	var elem_col := ElementalComponent.get_element_color(shield_element)
	var elem_name := ElementalComponent.get_element_name(shield_element)
	var vfx_mgr := get_node_or_null("/root/VFXManager")
	if vfx_mgr != null and vfx_mgr.has_method("spawn_burst_ring"):
		vfx_mgr.call("spawn_burst_ring", global_position, hit_radius * 0.9, hit_radius + 110.0, Color(elem_col.r, elem_col.g, elem_col.b, 0.88), 0.36, 1.0, 8, false)
	_spawn_callout_popup("%s元素护盾 · 反应/PERFECT破盾" % elem_name, elem_col, Vector2(0.0, -40.0))


func _spawn_stagger_callout() -> void:
	_spawn_callout_popup("护盾击破 · 虚弱输出!", Color(0.96, 0.84, 0.36, 1.0), Vector2(0.0, -42.0))


func _spawn_callout_popup(text: String, color: Color, offset: Vector2 = Vector2(0.0, -32.0)) -> void:
	if not is_inside_tree() or has_meta("_pool_prewarming"):
		return
	var tree := get_tree()
	var scene := tree.current_scene if tree != null else null
	var popup: DamagePopup = null
	if scene != null and scene.has_method("_acquire_popup"):
		popup = scene.call("_acquire_popup") as DamagePopup
		if popup != null:
			popup.setup_reaction(global_position + offset, text, color)
			if scene.has_method("_register_active_popup"):
				scene.call("_register_active_popup", popup)
			return
	popup = DamagePopup.new()
	var host := scene if scene != null else get_parent()
	if host != null and is_instance_valid(host):
		host.add_child(popup)
		popup.setup_reaction(global_position + offset, text, color)
	else:
		popup.queue_free()


func _on_enemy_dying() -> void:
	EventBus.boss_defeated.emit()


func is_phase_2() -> bool:
	return health_comp != null and health_comp.current_health <= health_comp.max_health * 0.5


func _needs_continuous_overlay_redraw() -> bool:
	return true


func _get_overlay_visual_sig() -> int:
	return (shield_element & 0x7) | ((1 if is_staggered else 0) << 3)


func _needs_continuous_body_redraw() -> bool:
	return true


func _get_body_visual_sig() -> int:
	var sig := 1 if is_staggered else 0
	if is_phase_2():
		sig |= 2
	if _p2_flash_timer > 0.0:
		sig |= 4
	return sig


func set_shield_state(dr: float, elem: int) -> void:
	shield_element = elem
	if health_comp != null:
		health_comp.shield_damage_reduction = dr
		EventBus.boss_health_changed.emit(health_comp.current_health, health_comp.max_health, shield_element)
	queue_redraw()


func activate_elemental_shield() -> void:
	_shield_broken_flag = false
	_shield_shatter_emitted = false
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


func notify_shield_shattered(tag: String = "boss_elemental_shield") -> void:
	if _shield_shatter_emitted or _is_dying:
		return
	_shield_shatter_emitted = true
	var shield_col := ElementalComponent.get_element_color(shield_element) if shield_element != ElementalComponent.Element.NONE else Color(0.96, 0.80, 0.36, 1.0)
	EventBus.shield_broken.emit(global_position, self, tag)
	EventBus.impact_hitstop_requested.emit(
		global_position,
		2,
		shield_col,
		180.0,
		Vector2.ZERO
	)
	EventBus.cinematic_closeup_requested.emit(
		global_position,
		1.28,
		0.22,
		0.52,
		2,
		shield_col,
		"护盾击破"
	)
	EventBus.hitstop_requested.emit(0.10, 0.05)
	EventBus.camera_shake_requested.emit(8.5, 0.22)


func crack_shield(duration: float = 4.0) -> void:
	super.crack_shield(duration)
	if shield_element != ElementalComponent.Element.NONE:
		_shield_broken_flag = true
		notify_shield_shattered("crack_shield")


func apply_lightning_strike(raw_dmg: float, grade: String = "OK") -> void:
	if grade == "PERFECT" and shield_element != ElementalComponent.Element.NONE:
		_shield_broken_flag = true
		notify_shield_shattered("perfect_lightning")
	super.apply_lightning_strike(raw_dmg, grade)


func _on_reaction_triggered(world_pos: Vector2, _reaction_id: String, _disp: String, _col: Color, target: Node) -> void:
	if _is_dying or shield_element == ElementalComponent.Element.NONE:
		return
	var hit_r := hit_radius + 48.0
	if target == self or world_pos.distance_squared_to(global_position) <= hit_r * hit_r:
		_shield_broken_flag = true
		notify_shield_shattered("elemental_reaction")


func _physics_process(delta: float) -> void:
	if summon_cooldown_timer > 0.0:
		summon_cooldown_timer = maxf(0.0, summon_cooldown_timer - delta)
	if _p2_flash_timer > 0.0:
		_p2_flash_timer = maxf(0.0, _p2_flash_timer - delta)

	var rot_mult := 1.6 if is_phase_2() else 1.0
	if is_staggered:
		rot_mult = 0.2
	_outer_rot += delta * 0.7 * rot_mult
	_inner_rot -= delta * 1.15 * rot_mult
	_sat_rot += delta * 1.8 * rot_mult

	if _sat_trails.size() != 4:
		_sat_trails = [[], [], [], []]
	for i in range(4):
		var ang := _sat_rot + float(i) * (PI * 0.5)
		var sat_pos := Vector2.from_angle(ang) * (hit_radius + 18.0)
		var trail: Array = _sat_trails[i]
		trail.append(sat_pos)
		while trail.size() > 4:
			trail.pop_front()

	if is_staggered and not _is_dying:
		_stagger_arc_timer -= delta
		if _stagger_arc_timer <= 0.0:
			_stagger_arc_timer = 0.18
			_emit_stagger_shatter_arcs()
	else:
		_stagger_arc_timer = 0.0

	super._physics_process(delta)


func _emit_stagger_shatter_arcs() -> void:
	var vfx_mgr := get_node_or_null("/root/VFXManager")
	if vfx_mgr == null:
		return
	var base_ang := randf_range(0.0, TAU)
	for i in range(2):
		var ang := base_ang + float(i) * PI + randf_range(-0.45, 0.45)
		var from_p := global_position + Vector2.from_angle(ang) * (hit_radius * 0.45)
		var to_p := global_position + Vector2.from_angle(ang + randf_range(-0.35, 0.35)) * (hit_radius + randf_range(14.0, 30.0))
		var arc_col := Color(0.95, 0.78, 0.36, 0.96) if (i % 2 == 0) else Color(0.76, 0.50, 1.0, 0.95)
		if vfx_mgr.has_method("spawn_fractal_arc"):
			vfx_mgr.call("spawn_fractal_arc", from_p, to_p, arc_col, 0.16, 1.9, 9.0, 8)
	if vfx_mgr.has_method("spawn_shard"):
		var sp_ang := randf_range(0.0, TAU)
		var sp_col := Color(0.96, 0.80, 0.38, 0.95) if randf() < 0.5 else Color(0.78, 0.54, 1.0, 0.94)
		vfx_mgr.call(
			"spawn_shard",
			global_position + Vector2.from_angle(sp_ang) * (hit_radius * 0.65),
			Vector2.from_angle(sp_ang) * randf_range(90.0, 155.0),
			randf_range(3.6, 5.2),
			sp_col,
			0.24,
			SHARD_SHAPE_SPARK,
			6.0,
			0.0,
			8
		)


func fire_radial_barrage(count: int, speed: float, angle_offset: float, dmg: float) -> void:
	var col := Color(0.96, 0.42, 0.96, 1.0) if is_phase_2() else Color(0.90, 0.34, 0.88, 1.0)
	for i in range(count):
		var ang := angle_offset + (TAU / float(count)) * float(i)
		var dir := Vector2.from_angle(ang)
		_spawn_projectile(global_position + dir * (hit_radius + 8.0), dir * speed, dmg, col)


func fire_aimed_burst(count: int, speed: float, dmg: float) -> void:
	var player := get_target_player()
	var base_ang := 0.0
	if player != null and is_instance_valid(player):
		base_ang = (player.global_position - global_position).angle()
	var col := ElementalComponent.get_element_color(shield_element) if shield_element != ElementalComponent.Element.NONE else Color(0.92, 0.38, 0.90, 1.0)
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
	var proj := PROJECTILE_SCENE.instantiate() as EnemyProjectile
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
		if n == null or not is_instance_valid(n) or n.is_queued_for_deletion():
			continue
		if n.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		var be := n as BaseEnemy
		if be != null:
			if not be._is_dying and not be.is_boss and not be.is_dummy:
				count += 1
		else:
			var te := n as TestEnemy
			if te != null:
				if not te.is_dummy:
					count += 1
			elif n.get("_is_dying") != true and n.get("is_boss") != true and n.get("is_dummy") != true:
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
		var add := SWARMER_SCENE.instantiate() as BaseEnemy
		var host := scene if scene != null else get_parent()
		if add != null and host != null:
			host.add_child(add)
			add.global_position = spawn_pos
			add.setup(swarmer_data)
		elif add != null:
			add.queue_free()


func _draw_body(canvas: Node2D = self) -> void:
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	var p2 := is_phase_2()
	_draw_ground_shadow(canvas, hit_radius * 0.92, hit_radius * 0.62)

	# 外层黑曜紫晶旋转八边形
	_fill_octagon_scratch(hit_radius, _outer_rot, _outer_oct_pts, _outer_oct_loop)
	var fill_col := body_color
	if frozen:
		fill_col = FROZEN_FILL_COLOR
	elif is_staggered:
		fill_col = STAGGER_FILL_COLOR
	elif p2:
		fill_col = P2_FILL_COLOR

	var line_col := FROZEN_LINE_COLOR if frozen else outline_color
	var inner_frame_col := INNER_FRAME_BASE_COLOR
	var pupil_col := PUPIL_P2_COLOR if p2 else PUPIL_P1_COLOR
	if _p2_flash_timer > 0.0:
		var flash_pulse := 0.5 + 0.5 * sin(_p2_flash_timer * 42.0)
		var flash_t := clampf(_p2_flash_timer / 0.65, 0.0, 1.0)
		fill_col = fill_col.lerp(Color(0.92, 0.24, 0.38, 0.98), flash_pulse * flash_t * 0.65)
		if not frozen:
			line_col = line_col.lerp(Color(0.98, 0.32, 0.46, 1.0), flash_pulse * flash_t * 0.75)
		inner_frame_col = inner_frame_col.lerp(Color(1.0, 0.88, 0.78, 1.0), flash_pulse * flash_t)
		pupil_col = pupil_col.lerp(Color(1.0, 0.92, 0.86, 1.0), flash_pulse * flash_t)

	canvas.draw_colored_polygon(_outer_oct_pts, fill_col)
	canvas.draw_polyline(_outer_oct_loop, line_col, 3.0)

	# 内层反向旋转古铜金八角符文框 + 中心核心瞳孔
	_fill_octagon_scratch(hit_radius * 0.56, _inner_rot, _inner_oct_pts, _inner_oct_loop)
	canvas.draw_polyline(_inner_oct_loop, inner_frame_col, 2.0)
	canvas.draw_circle(Vector2.ZERO, hit_radius * 0.22, CORE_IRIS_COLOR)
	canvas.draw_circle(Vector2.ZERO, hit_radius * 0.12, pupil_col)


func _draw_combat_overlays() -> void:
	# 4 颗公转卫星渐隐短弧尾迹（带深墨衬边）
	for i in range(mini(4, _sat_trails.size())):
		var trail: Array = _sat_trails[i]
		if trail.size() >= 2:
			var seg_count := trail.size() - 1
			for j in range(seg_count):
				var p0: Vector2 = trail[j]
				var p1: Vector2 = trail[j + 1]
				var frac := float(j + 1) / float(seg_count)
				var w := lerpf(1.4, 4.2, frac)
				var a := lerpf(0.18, 0.68, frac)
				draw_line(p0, p1, Color(0.07, 0.06, 0.09, a * 0.85), w + 1.8, true)
				draw_line(p0, p1, Color(0.76, 0.50, 0.92, a), w, true)

	# 4 颗公转卫星（带深墨描边）
	for i in range(4):
		var ang := _sat_rot + float(i) * (PI * 0.5)
		var sat_pos := Vector2.from_angle(ang) * (hit_radius + 18.0)
		draw_circle(sat_pos, 5.5, SAT_FILL_COLOR)
		draw_arc(sat_pos, 5.5, 0.0, TAU, 14, SAT_LINE_COLOR, 1.8)

	# 元素护盾外环
	if shield_element != ElementalComponent.Element.NONE:
		var s_col := ElementalComponent.get_element_color(shield_element)
		_fill_octagon_scratch(hit_radius + 13.0, -_outer_rot * 0.5, _shield_oct_pts, _shield_oct_loop)
		draw_polyline(_shield_oct_loop, Color(s_col.r, s_col.g, s_col.b, 0.90), 3.0)

	# 虚弱提示裂纹
	if is_staggered:
		draw_arc(Vector2.ZERO, hit_radius + 10.0, 0.0, TAU, 16, STAGGER_RING_COLOR, 2.0)


static func _fill_octagon_scratch(radius: float, rot: float, pts: PackedVector2Array, loop: PackedVector2Array) -> void:
	for i in range(8):
		var ang := rot + (TAU / 8.0) * float(i)
		var pt := Vector2.from_angle(ang) * radius
		pts[i] = pt
		loop[i] = pt
	loop[8] = pts[0]


static func _make_octagon_points(radius: float, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(8):
		var ang := rot + (TAU / 8.0) * float(i)
		pts.append(Vector2.from_angle(ang) * radius)
	return pts
