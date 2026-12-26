extends Node2D
## Stage 1/2 雷绳与元素测试竞技场：科技网格地板、2D HDR Glow、相机震屏、木桩、野生元素桩与追逐者刷怪。

const ARENA_HALF_W: float = 900.0
const ARENA_HALF_H: float = 600.0
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/TestEnemy.tscn")
const DAMAGE_POPUP_SCRIPT_PATH: String = "res://scenes/world/DamagePopup.gd"
const GRID_SHADER_PATH: String = "res://shaders/grid_bg.gdshader"
const DAMAGE_POPUP_SCRIPT: GDScript = preload("res://scenes/world/DamagePopup.gd")
const WIND_FIELD_SCENE: PackedScene = preload("res://scenes/world/WindField.tscn")
const HAZARD_ZONE_SCENE: PackedScene = preload("res://scenes/world/ElementalHazardZone.tscn")
const GRASS_SEED_SCENE: PackedScene = preload("res://scenes/world/GrassSeed.tscn")
const BOUNCING_FIREBALL_SCENE: PackedScene = preload("res://scenes/world/BouncingFireball.tscn")
const GRID_SHADER: Shader = preload("res://shaders/grid_bg.gdshader")
const CameraDirectorScript := preload("res://scenes/main/CameraDirector.gd")
const MAX_ACTIVE_POPUPS: int = 36
const POPUP_COALESCE_CELL_SIZE: float = 48.0
const DEFAULT_PULSE_COLOR := Color(0.78, 0.70, 0.54, 1.0)
const HEAVY_REACTION_IDS := {
	"overload": true,
	"shatter": true,
	"permafrost_shatter": true,
	"thermal_melt_burst": true,
	"melt": true,
	"shock_overcap": true,
	"cutter_counter": true,
	"cutter_yank": true,
}

@onready var player: Player = $Player
@onready var camera: Camera2D = $Camera2D

var _camera_director := CameraDirectorScript.new()

var _grid_backdrop: ColorRect = null
var _grid_material: ShaderMaterial = null
var _pulse_strength: float = 0.0
var _tension_level: float = 0.0
var _boss_p2_pulsed: bool = false
var _boss_node: Node2D = null
var _object_pool: ObjectPool = null

var _active_popups: Array[DamagePopup] = []
var _popup_frame_id: int = -1
var _frame_dmg_popups: Dictionary = {}
var _frame_reaction_cells: Dictionary = {}
var _reaction_id_map: Dictionary = {}
var _next_reaction_id_code: int = 1


func _ready() -> void:
	_boss_p2_pulsed = false
	_boss_node = null
	player.add_to_group("player")
	if camera != null:
		_camera_director.bind(camera, Vector2.ONE, Vector2(ARENA_HALF_W, ARENA_HALF_H), true)
	_setup_grid_backdrop()
	_setup_object_pools()
	_build_arena_walls()
	_spawn_initial_targets()
	_spawn_wild_pylons()

	EventBus.enemy_damaged.connect(_on_enemy_damaged)
	EventBus.reaction_triggered.connect(_on_reaction_triggered)
	EventBus.lunar_bolt_struck.connect(_on_lunar_bolt_struck)
	EventBus.camera_shake_requested.connect(_on_camera_shake_requested)
	EventBus.impact_hitstop_triggered.connect(_on_impact_hitstop_triggered)
	EventBus.cinematic_closeup_started.connect(_on_cinematic_closeup_started)
	EventBus.debug_skip_requested.connect(_on_debug_skip_requested)
	EventBus.loop_triggered.connect(_on_loop_triggered)
	EventBus.pylon_charged.connect(_on_pylon_charged)
	EventBus.boss_spawned.connect(_on_boss_spawned)
	EventBus.boss_health_changed.connect(_on_boss_health_changed)
	EventBus.shock_overcapped.connect(_on_shock_overcapped)
	EventBus.phase_overload_triggered.connect(_on_phase_overload_triggered)
	EventBus.pause_toggled.connect(_on_pause_toggled)
	EventBus.player_died.connect(_on_player_died)
	queue_redraw()


func _exit_tree() -> void:
	_clear_popup_tracking()
	_reset_visual_feedback()
	if _object_pool != null and is_instance_valid(_object_pool):
		_object_pool.release_all()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("spawn_wave"):
		_spawn_chasers(6)


func _process(delta: float) -> void:
	if GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING:
		_camera_director.on_paused()
		return

	if _pulse_strength > 0.0:
		_pulse_strength = maxf(0.0, _pulse_strength - delta * 2.2)
		if _grid_material != null:
			_grid_material.set_shader_parameter("pulse_strength", _pulse_strength)

	var has_p := player != null and is_instance_valid(player)
	var p_pos := player.global_position if has_p else Vector2.ZERO
	_camera_director.update(delta, p_pos, has_p)


func _build_arena_walls() -> void:
	var walls := StaticBody2D.new()
	walls.collision_layer = 1
	walls.collision_mask = 0
	add_child(walls)

	var thickness := 40.0
	var segments := [
		[Vector2(0.0, -ARENA_HALF_H - thickness * 0.5), Vector2(ARENA_HALF_W * 2.0 + thickness * 2.0, thickness)],
		[Vector2(0.0, ARENA_HALF_H + thickness * 0.5), Vector2(ARENA_HALF_W * 2.0 + thickness * 2.0, thickness)],
		[Vector2(-ARENA_HALF_W - thickness * 0.5, 0.0), Vector2(thickness, ARENA_HALF_H * 2.0)],
		[Vector2(ARENA_HALF_W + thickness * 0.5, 0.0), Vector2(thickness, ARENA_HALF_H * 2.0)],
	]
	for seg in segments:
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = seg[1]
		col.shape = shape
		col.position = seg[0]
		walls.add_child(col)


func _spawn_initial_targets() -> void:
	# 1 个固定测试木桩（专门观察 20 层导电降抗与 ICD 节律）
	var dummy := ENEMY_SCENE.instantiate() as TestEnemy
	dummy.is_dummy = true
	dummy.global_position = Vector2(220.0, 0.0)
	add_child(dummy)

	# 6 个追逐者
	_spawn_chasers(6)


func _spawn_chasers(count: int) -> void:
	for i in range(count):
		var angle := (TAU / float(count)) * float(i) + randf_range(-0.2, 0.2)
		var dist := randf_range(260.0, 420.0)
		var pos := Vector2(cos(angle), sin(angle)) * dist
		pos.x = clampf(pos.x, -ARENA_HALF_W + 60.0, ARENA_HALF_W - 60.0)
		pos.y = clampf(pos.y, -ARENA_HALF_H + 60.0, ARENA_HALF_H - 60.0)

		var enemy := ENEMY_SCENE.instantiate() as TestEnemy
		enemy.is_dummy = false
		enemy.global_position = pos
		add_child(enemy)


func _spawn_wild_pylons() -> void:
	var avoid: Array[Vector2] = [Vector2.ZERO, Vector2(220.0, 0.0)]
	if player != null and is_instance_valid(player):
		avoid.append(player.global_position)
	ElementalPylon.spawn_wild_pylons(self, 3, ARENA_HALF_W, ARENA_HALF_H, avoid)


func _on_debug_skip_requested() -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		if node != null and is_instance_valid(node) and not bool(node.get("is_dummy")):
			node.queue_free()
	for node in get_tree().get_nodes_in_group("pylons"):
		if node != null and is_instance_valid(node) and bool(node.get("is_wild")):
			node.queue_free()
	_spawn_chasers(6)
	_spawn_wild_pylons()


func _setup_object_pools() -> void:
	if _object_pool != null and is_instance_valid(_object_pool):
		return
	_object_pool = ObjectPool.new()
	_object_pool.name = "ObjectPool"
	add_child(_object_pool)
	if DAMAGE_POPUP_SCRIPT != null:
		_object_pool.register_pool("damage_popup", DAMAGE_POPUP_SCRIPT, 16, self)
	if WIND_FIELD_SCENE != null:
		_object_pool.register_pool("wind_field", WIND_FIELD_SCENE, 2, self)
	if HAZARD_ZONE_SCENE != null:
		_object_pool.register_pool("hazard_zone", HAZARD_ZONE_SCENE, 4, self)
	if GRASS_SEED_SCENE != null:
		_object_pool.register_pool("grass_seed", GRASS_SEED_SCENE, 4, self)
	if BOUNCING_FIREBALL_SCENE != null:
		_object_pool.register_pool("bouncing_fireball", BOUNCING_FIREBALL_SCENE, 2, self)


func _reset_popup_frame_cache_if_needed() -> void:
	var frame_id: int = int(Engine.get_process_frames())
	if frame_id != _popup_frame_id:
		_popup_frame_id = frame_id
		_frame_dmg_popups.clear()
		_frame_reaction_cells.clear()


func _clear_popup_tracking() -> void:
	for p in _active_popups:
		if p != null and is_instance_valid(p):
			p.on_finished = Callable()
	_active_popups.clear()
	_frame_dmg_popups.clear()
	_frame_reaction_cells.clear()
	_popup_frame_id = -1


func _on_popup_finished(popup: DamagePopup) -> void:
	_active_popups.erase(popup)


func _register_active_popup(popup: DamagePopup) -> void:
	if popup == null or not is_instance_valid(popup) or popup.is_queued_for_deletion():
		return

	var host_in_tree := is_inside_tree()
	var write_idx := 0
	for i in range(_active_popups.size()):
		var p := _active_popups[i]
		if (
			p != null
			and is_instance_valid(p)
			and not p.is_queued_for_deletion()
			and (not host_in_tree or p.is_inside_tree())
			and p.visible
			and not bool(p.get_meta("_pool_is_pooled", false))
		):
			_active_popups[write_idx] = p
			write_idx += 1
	if write_idx >= MAX_ACTIVE_POPUPS:
		var evict_count := write_idx - MAX_ACTIVE_POPUPS + 1
		for i in range(evict_count):
			var oldest := _active_popups[i]
			if oldest == null or not is_instance_valid(oldest) or oldest.is_queued_for_deletion():
				continue
			oldest.on_finished = Callable()
			if oldest.has_meta("_frame_dmg_key"):
				var old_key: Variant = oldest.get_meta("_frame_dmg_key")
				if _frame_dmg_popups.get(old_key, null) == oldest:
					_frame_dmg_popups.erase(old_key)
				oldest.remove_meta("_frame_dmg_key")
			if oldest.has_meta("_pool_owner") and oldest.has_meta("_pool_key"):
				var pool := oldest.get_meta("_pool_owner") as ObjectPool
				if pool != null and is_instance_valid(pool):
					pool.release(str(oldest.get_meta("_pool_key")), oldest)
					continue
			oldest.queue_free()
		var keep_count := write_idx - evict_count
		for i in range(keep_count):
			_active_popups[i] = _active_popups[evict_count + i]
		_active_popups.resize(keep_count)
	elif write_idx < _active_popups.size():
		_active_popups.resize(write_idx)

	if popup.has_meta("_frame_dmg_key"):
		popup.remove_meta("_frame_dmg_key")
	popup.on_finished = _on_popup_finished
	if not _active_popups.has(popup):
		_active_popups.append(popup)


func _make_damage_popup_key(world_pos: Vector2, is_crit: bool, is_lunar: bool) -> int:
	var cx: int = floori(world_pos.x / POPUP_COALESCE_CELL_SIZE)
	var cy: int = floori(world_pos.y / POPUP_COALESCE_CELL_SIZE)
	var flags: int = (1 if is_crit else 0) | (2 if is_lunar else 0)
	return (cx & 0x3FFFFFF) | ((cy & 0x3FFFFFF) << 26) | (flags << 52)


func _acquire_popup() -> DamagePopup:
	if _object_pool != null and is_instance_valid(_object_pool):
		var p := _object_pool.acquire("damage_popup") as DamagePopup
		if p != null:
			return p
	var fallback := DamagePopup.new()
	add_child(fallback)
	return fallback


func _on_enemy_damaged(world_pos: Vector2, amount: float, is_lightning: bool, icd_applied: bool) -> void:
	_reset_popup_frame_cache_if_needed()
	var is_max_shock: bool = bool(EventBus._next_damage_is_max_shock)
	var key: int = _make_damage_popup_key(world_pos, false, false)
	if _frame_dmg_popups.has(key):
		var existing := _frame_dmg_popups[key] as DamagePopup
		if (
			existing != null
			and is_instance_valid(existing)
			and not existing.is_queued_for_deletion()
			and existing.visible
			and existing.is_inside_tree()
			and not bool(existing.get_meta("_pool_is_pooled", false))
		):
			existing.add_coalesced_damage(amount, is_lightning, icd_applied, is_max_shock)
			return

	var popup := _acquire_popup()
	if popup != null:
		popup.setup(world_pos, amount, is_lightning, icd_applied, is_max_shock)
		_register_active_popup(popup)
		popup.set_meta("_frame_dmg_key", key)
		_frame_dmg_popups[key] = popup


func _on_reaction_triggered(world_pos: Vector2, reaction_id: String, display_name: String, color: Color, _target: Node) -> void:
	_reset_popup_frame_cache_if_needed()
	var cx: int = floori(world_pos.x / POPUP_COALESCE_CELL_SIZE)
	var cy: int = floori(world_pos.y / POPUP_COALESCE_CELL_SIZE)
	var rid_code: int = int(_reaction_id_map.get(reaction_id, 0))
	if rid_code == 0:
		rid_code = _next_reaction_id_code
		_next_reaction_id_code += 1
		_reaction_id_map[reaction_id] = rid_code
	var r_key := Vector3i(cx, cy, rid_code)
	if _frame_reaction_cells.has(r_key):
		return
	_frame_reaction_cells[r_key] = true

	var popup := _acquire_popup()
	if popup != null:
		var is_heavy := HEAVY_REACTION_IDS.has(reaction_id)
		popup.setup_reaction(world_pos, display_name, color, is_heavy)
		_register_active_popup(popup)


func _on_lunar_bolt_struck(world_pos: Vector2, damage: float, is_crit: bool) -> void:
	_reset_popup_frame_cache_if_needed()
	var key: int = _make_damage_popup_key(world_pos, is_crit, true)
	if _frame_dmg_popups.has(key):
		var existing := _frame_dmg_popups[key] as DamagePopup
		if (
			existing != null
			and is_instance_valid(existing)
			and not existing.is_queued_for_deletion()
			and existing.visible
			and existing.is_inside_tree()
			and not bool(existing.get_meta("_pool_is_pooled", false))
		):
			existing.add_coalesced_damage(damage, false, false)
			return

	var popup := _acquire_popup()
	if popup != null:
		popup.setup_lunar(world_pos, damage, is_crit)
		_register_active_popup(popup)
		popup.set_meta("_frame_dmg_key", key)
		_frame_dmg_popups[key] = popup


func get_camera_director() -> CameraDirectorScript:
	return _camera_director


func _on_camera_shake_requested(intensity: float, duration: float) -> void:
	_camera_director.request_shake(intensity, duration)


func _on_impact_hitstop_triggered(
	world_pos: Vector2,
	tier: int,
	_accent_color: Color,
	_radius: float,
	direction: Vector2,
	_freeze_dur: float,
	_recover_dur: float
) -> void:
	_camera_director.on_impact_hitstop(world_pos, tier, direction)


func _on_cinematic_closeup_started(
	world_pos: Vector2,
	zoom_mult: float,
	_time_scale: float,
	duration: float,
	_priority: int,
	_accent_color: Color,
	_label: String
) -> void:
	_camera_director.on_cinematic_closeup(world_pos, zoom_mult, duration)


func _on_pause_toggled(paused: bool) -> void:
	if paused:
		_camera_director.on_paused()


func _on_player_died() -> void:
	if player == null or not is_instance_valid(player):
		return
	player._is_dead = false
	player.current_health = player.max_health
	player._hit_invuln_timer = 1.0
	EventBus.player_health_changed.emit(player.current_health, player.max_health)
	var popup := _acquire_popup()
	if popup != null:
		popup.setup_reaction(player.global_position + Vector2(0.0, -36.0), "训练场护盾已重置生命", Color(0.42, 0.94, 0.64, 1.0))
		_register_active_popup(popup)


func _setup_grid_backdrop() -> void:
	if _grid_backdrop != null and is_instance_valid(_grid_backdrop):
		_grid_backdrop.queue_free()

	_grid_backdrop = ColorRect.new()
	_grid_backdrop.name = "GridBackdrop"
	_grid_backdrop.z_index = -10
	_grid_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid_backdrop.focus_mode = Control.FOCUS_NONE
	_grid_backdrop.position = Vector2(-ARENA_HALF_W, -ARENA_HALF_H)
	_grid_backdrop.size = Vector2(ARENA_HALF_W * 2.0, ARENA_HALF_H * 2.0)
	_grid_backdrop.color = Color(0.024, 0.036, 0.070, 1.0)

	_grid_material = null
	if GRID_SHADER != null:
		_grid_material = ShaderMaterial.new()
		_grid_material.shader = GRID_SHADER
		_grid_backdrop.material = _grid_material

	add_child(_grid_backdrop)
	move_child(_grid_backdrop, 0)
	_pulse_strength = 0.0
	_tension_level = 0.0
	if _grid_material != null:
		_grid_material.set_shader_parameter("pulse_uv", Vector2(0.5, 0.5))
		_grid_material.set_shader_parameter("pulse_strength", 0.0)
		_grid_material.set_shader_parameter("tension_level", 0.0)
		_grid_material.set_shader_parameter("pulse_color", DEFAULT_PULSE_COLOR)


func _world_to_pulse_uv(world_pos: Vector2) -> Vector2:
	return Vector2(
		clampf((world_pos.x + ARENA_HALF_W) / (2.0 * ARENA_HALF_W), 0.0, 1.0),
		clampf((world_pos.y + ARENA_HALF_H) / (2.0 * ARENA_HALF_H), 0.0, 1.0)
	)


func _trigger_grid_pulse(world_pos: Vector2, strength: float = 1.0, new_tension: float = -1.0, pulse_col: Color = Color(-1, -1, -1, -1)) -> void:
	_pulse_strength = clampf(strength, 0.0, 1.0)
	if new_tension >= 0.0:
		_tension_level = clampf(new_tension, 0.0, 1.0)
	if _grid_material != null:
		_grid_material.set_shader_parameter("pulse_uv", _world_to_pulse_uv(world_pos))
		_grid_material.set_shader_parameter("pulse_strength", _pulse_strength)
		_grid_material.set_shader_parameter("pulse_color", pulse_col if pulse_col.r >= 0.0 else DEFAULT_PULSE_COLOR)
		if new_tension >= 0.0:
			_grid_material.set_shader_parameter("tension_level", _tension_level)


func _reset_visual_feedback() -> void:
	_camera_director.reset()
	_pulse_strength = 0.0
	_tension_level = 0.0
	if _grid_material != null:
		_grid_material.set_shader_parameter("pulse_strength", 0.0)
		_grid_material.set_shader_parameter("tension_level", 0.0)
		_grid_material.set_shader_parameter("pulse_color", DEFAULT_PULSE_COLOR)


func _on_loop_triggered(
	polygon: PackedVector2Array,
	_quality: float,
	_circularity: float,
	_closure_ratio: float,
	_grade: String,
	_multiplier: float,
	_duration: float
) -> void:
	var centroid := Vector2.ZERO
	if not polygon.is_empty():
		for pt in polygon:
			centroid += pt
		centroid /= float(polygon.size())
	elif player != null and is_instance_valid(player):
		centroid = player.global_position
	if _grade == "PERFECT":
		_trigger_grid_pulse(centroid, 1.0, -1.0, Color(0.86, 0.66, 0.98, 1.0))
	elif _grade == "GREAT":
		_trigger_grid_pulse(centroid, 1.0, -1.0, Color(0.36, 0.88, 1.0, 1.0))
	else:
		_trigger_grid_pulse(centroid, 1.0)


func _on_pylon_charged(pylon: Node, _charges: int, _max_charges: int, is_ultimate: bool) -> void:
	if is_ultimate and pylon is Node2D and is_instance_valid(pylon):
		var elem_col := ElementalComponent.get_element_color(int(pylon.get("element"))) if ("element" in pylon) else DEFAULT_PULSE_COLOR
		_trigger_grid_pulse((pylon as Node2D).global_position, 1.0, -1.0, elem_col)


func _on_boss_spawned(boss: Node, _display_name: String, _max_hp: float) -> void:
	_boss_p2_pulsed = false
	_boss_node = boss as Node2D if (boss is Node2D and is_instance_valid(boss)) else null
	var pos := _boss_node.global_position if _boss_node != null else Vector2.ZERO
	_trigger_grid_pulse(pos, 1.0, 0.55)


func _on_boss_health_changed(current: float, maximum: float, _shield_element: int) -> void:
	if current > 0.0 and maximum > 0.0 and current <= maximum * 0.5 and not _boss_p2_pulsed:
		_boss_p2_pulsed = true
		var boss_pos := Vector2.ZERO
		if _boss_node != null and is_instance_valid(_boss_node):
			boss_pos = _boss_node.global_position
		else:
			var tree := get_tree()
			if tree != null:
				for n in tree.get_nodes_in_group("enemies"):
					if n is Node2D and is_instance_valid(n) and n.get("is_boss") == true:
						boss_pos = (n as Node2D).global_position
						break
		_trigger_grid_pulse(boss_pos, 1.0, 0.95, Color(0.92, 0.28, 0.46, 1.0))


func _on_shock_overcapped(world_pos: Vector2, _enemy_node: Node) -> void:
	var popup := _acquire_popup()
	if popup != null:
		popup.setup_reaction(world_pos + Vector2(0.0, -16.0), "感抗击穿!", Color(1.0, 0.84, 0.38, 1.0), true)
		_register_active_popup(popup)


func _on_phase_overload_triggered(world_pos: Vector2, _dir: Vector2) -> void:
	var popup := _acquire_popup()
	if popup != null:
		popup.setup_reaction(world_pos + Vector2(0.0, -24.0), "相位过载!", Color(0.55, 0.95, 1.0, 1.0), false)
		_register_active_popup(popup)


func _draw() -> void:
	# 2.5D 地牢石墙围栏（内墙地面投影 + 等距砖缝 + 顶墙亮沿）
	var hw := ARENA_HALF_W
	var hh := ARENA_HALF_H
	draw_rect(Rect2(Vector2(-hw, -hh), Vector2(hw * 2.0, 12.0)), Color(0.03, 0.02, 0.04, 0.34), true)
	var wall_t := 22.0
	var arena_rect := Rect2(Vector2(-hw, -hh), Vector2(hw * 2.0, hh * 2.0))
	var wall_col := Color(0.19, 0.17, 0.22, 1.0)
	var seam_col := Color(0.08, 0.07, 0.10, 0.65)
	draw_rect(Rect2(Vector2(-hw - wall_t, -hh - wall_t), Vector2(hw * 2.0 + wall_t * 2.0, wall_t)), Color(0.27, 0.24, 0.31, 1.0), true)
	draw_rect(Rect2(Vector2(-hw - wall_t, hh), Vector2(hw * 2.0 + wall_t * 2.0, wall_t)), wall_col, true)
	draw_rect(Rect2(Vector2(-hw - wall_t, -hh), Vector2(wall_t, hh * 2.0)), wall_col, true)
	draw_rect(Rect2(Vector2(hw, -hh), Vector2(wall_t, hh * 2.0)), wall_col, true)
	draw_line(Vector2(-hw - wall_t, -hh - wall_t + 1.5), Vector2(hw + wall_t, -hh - wall_t + 1.5), Color(0.35, 0.31, 0.39, 1.0), 2.0)
	var x_seam := -hw
	while x_seam < hw:
		draw_line(Vector2(x_seam, -hh - wall_t), Vector2(x_seam, -hh), seam_col, 1.5)
		draw_line(Vector2(x_seam, hh), Vector2(x_seam, hh + wall_t), seam_col, 1.5)
		x_seam += 48.0
	var y_seam := -hh
	while y_seam < hh:
		draw_line(Vector2(-hw - wall_t, y_seam), Vector2(-hw, y_seam), seam_col, 1.5)
		draw_line(Vector2(hw, y_seam), Vector2(hw + wall_t, y_seam), seam_col, 1.5)
		y_seam += 48.0
	draw_rect(arena_rect, Color(0.07, 0.06, 0.09, 1.0), false, 3.0)
