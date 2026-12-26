extends Node2D
## 单屏地下城房间：加载 RoomConfig、动态网格脉冲背景、柱体掩体、野生元素桩、对象池管理、波次刷怪、双传送门与 Draft 流程。

const PLAYER_SCENE_PATH: String = "res://scenes/player/Player.tscn"
const ENEMY_PROJECTILE_PATH: String = "res://scenes/enemies/EnemyProjectile.tscn"
const DAMAGE_POPUP_SCRIPT_PATH: String = "res://scenes/world/DamagePopup.gd"
const GRASS_SEED_SCENE_PATH: String = "res://scenes/world/GrassSeed.tscn"
const BOUNCING_FIREBALL_SCENE_PATH: String = "res://scenes/world/BouncingFireball.tscn"
const WIND_FIELD_SCENE_PATH: String = "res://scenes/world/WindField.tscn"
const HAZARD_ZONE_SCENE_PATH: String = "res://scenes/world/ElementalHazardZone.tscn"
const GRID_SHADER_PATH: String = "res://shaders/grid_bg.gdshader"

const ENEMY_PROJECTILE_SCENE: PackedScene = preload("res://scenes/enemies/EnemyProjectile.tscn")
const DAMAGE_POPUP_SCRIPT: GDScript = preload("res://scenes/world/DamagePopup.gd")
const GRASS_SEED_SCENE: PackedScene = preload("res://scenes/world/GrassSeed.tscn")
const BOUNCING_FIREBALL_SCENE: PackedScene = preload("res://scenes/world/BouncingFireball.tscn")
const WIND_FIELD_SCENE: PackedScene = preload("res://scenes/world/WindField.tscn")
const HAZARD_ZONE_SCENE: PackedScene = preload("res://scenes/world/ElementalHazardZone.tscn")
const GRID_SHADER: Shader = preload("res://shaders/grid_bg.gdshader")

const DungeonAmbientAtmosphere := preload("res://scenes/main/dungeon/DungeonAmbientAtmosphere.gd")
const DungeonPopupManager := preload("res://scenes/main/dungeon/DungeonPopupManager.gd")
const DungeonArenaBuilder := preload("res://scenes/main/dungeon/DungeonArenaBuilder.gd")
const CameraDirectorScript := preload("res://scenes/main/CameraDirector.gd")
const EARLY_WAVE_BREATH_DELAY: float = 0.45
const DEFAULT_PULSE_COLOR := Color(0.78, 0.70, 0.54, 1.0)

@onready var camera: Camera2D = $Camera2D
@onready var object_pool: ObjectPool = $ObjectPool
@onready var obstacles_layer: Node2D = $ObstaclesLayer
@onready var player: Player = $Player
@onready var left_portal: RoomPortal = $LeftPortal
@onready var right_portal: RoomPortal = $RightPortal
@onready var hud: HUD = $HUD
@onready var upgrade_draft_ui: UpgradeDraftUI = $UpgradeDraftUI

var room_config: RoomConfig = null
var arena_half_size: Vector2 = Vector2(760.0, 430.0)

var _obstacle_rects: Array[Rect2] = []
var _camera_director := CameraDirectorScript.new()

var _grid_backdrop: ColorRect = null
var _grid_material: ShaderMaterial = null
var _pulse_strength: float = 0.0
var _tension_level: float = 0.0
var _boss_p2_pulsed: bool = false
var _boss_node: Node2D = null

var _current_wave_idx: int = 0
var _wave_timer: float = 0.0
var _early_wave_grace_timer: float = 0.0
var _all_waves_spawned: bool = false
var _room_cleared: bool = false
var _spawned_enemy_count: int = 0
var _floor_guide_labels: Array[Label] = []
var _guide_anim_time: float = 0.0
var _room1_loop_guided: bool = false
var _pending_entry_heal: float = 0.0
var _last_kill_pos: Vector2 = Vector2.ZERO
var _burst_kill_count: int = 0
var _burst_kill_timer: float = 0.0
var _burst_kill_emitted: bool = false

var _torch_glow_layer: Node2D = null
var _ambient_dust_layer: Node2D = null
var _torch_decor_layer: Node2D = null
var _torch_anchors: Array[Dictionary] = []
var _ambient_dust: Array[Dictionary] = []
var _ambient_time: float = 0.0

var _popup_mgr := DungeonPopupManager.new()
var _portal_targets_scratch: Array[Dictionary] = [
	{"pos": Vector2.ZERO, "color": Color(0.28, 0.85, 1.0, 1.0)},
	{"pos": Vector2.ZERO, "color": Color(0.45, 0.98, 0.72, 1.0)},
]
var _portal_targets_active: Array[Dictionary] = []


func _ready() -> void:
	_boss_p2_pulsed = false
	_boss_node = null
	GameManager.set_game_state(GameManager.GameState.PLAYING)

	if camera != null:
		camera.position = Vector2.ZERO
		camera.zoom = Vector2(0.82, 0.82)

	if player != null:
		player.add_to_group("player")
		player.global_position = Vector2(0.0, 220.0)
		_sync_player_health_on_enter()

	_load_current_room_config()
	if camera != null:
		_camera_director.bind(camera, Vector2(0.82, 0.82), arena_half_size, false)
	_setup_grid_backdrop()
	_setup_object_pools()
	_build_walls_and_obstacles()
	_setup_ambient_atmosphere()
	_setup_portals()
	_spawn_wild_pylons()
	_setup_floor_guide_labels()

	EventBus.enemy_damaged.connect(_on_enemy_damaged)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.reaction_triggered.connect(_on_reaction_triggered)
	EventBus.lunar_bolt_struck.connect(_on_lunar_bolt_struck)
	EventBus.camera_shake_requested.connect(_on_camera_shake_requested)
	EventBus.impact_hitstop_triggered.connect(_on_impact_hitstop_triggered)
	EventBus.cinematic_closeup_started.connect(_on_cinematic_closeup_started)
	EventBus.debug_skip_requested.connect(_on_debug_skip_requested)
	EventBus.player_health_changed.connect(_on_player_health_changed)
	EventBus.player_died.connect(_on_player_died)
	EventBus.boss_defeated.connect(_on_boss_defeated)
	EventBus.loop_triggered.connect(_on_loop_triggered)
	EventBus.pylon_charged.connect(_on_pylon_charged)
	EventBus.boss_spawned.connect(_on_boss_spawned)
	EventBus.boss_health_changed.connect(_on_boss_health_changed)
	EventBus.shock_overcapped.connect(_on_shock_overcapped)
	EventBus.phase_overload_triggered.connect(_on_phase_overload_triggered)
	EventBus.bridge_created.connect(_on_bridge_created)
	EventBus.rope_cut.connect(_on_rope_cut)
	EventBus.shield_broken.connect(_on_shield_broken)
	EventBus.pause_toggled.connect(_on_pause_toggled)

	var is_boss := room_config != null and room_config.is_boss_room
	var r_name := room_config.room_name if room_config != null else "Room %d" % GameManager.current_room_index
	EventBus.room_loaded.emit(GameManager.current_room_index, r_name, is_boss, GameManager.is_endless_mode)
	if player != null and is_instance_valid(player) and "current_health" in player and "max_health" in player:
		EventBus.player_health_changed.emit(float(player.get("current_health")), float(player.get("max_health")))
	_flush_pending_entry_heal_popup()

	if hud != null:
		var total_w := maxi(1, room_config.waves.size()) if room_config != null else 1
		hud.set_wave_info(1, total_w)
		if room_config != null:
			hud.set_tutorial_hint(room_config.tutorial_hint)

	_begin_wave_sequence()
	queue_redraw()


func _exit_tree() -> void:
	_clear_popup_tracking()
	_reset_visual_feedback()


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

	if _burst_kill_timer > 0.0:
		var unscaled_dt := clampf(delta / maxf(Engine.time_scale, 0.02), 0.0, 0.05)
		_burst_kill_timer = maxf(0.0, _burst_kill_timer - unscaled_dt)
		if _burst_kill_timer <= 0.0:
			_burst_kill_count = 0
			_burst_kill_emitted = false

	if (room_config != null and room_config.show_floor_guide) or _room_cleared:
		_guide_anim_time += delta
		queue_redraw()

	_update_ambient_atmosphere(delta)
	_update_waves_and_clear(delta)


func get_arena_bounds() -> Vector2:
	return arena_half_size - Vector2(10.0, 10.0)


func spawn_pooled_enemy(enemy_id: String, pos: Vector2) -> Node:
	if object_pool == null:
		return null
	var enemy := object_pool.acquire(enemy_id)
	if enemy == null:
		return null

	if enemy is Node2D:
		(enemy as Node2D).global_position = pos

	var data := GameManager.load_enemy_data(enemy_id)
	if enemy.has_method("reset_for_pool"):
		enemy.call("reset_for_pool", data)
	elif enemy.has_method("setup"):
		enemy.call("setup", data)

	# 无尽模式（Room 6+）按层数增强生命值
	if GameManager.is_endless_mode and GameManager.current_room_index >= 6:
		var scale_mult := 1.0 + 0.18 * float(GameManager.current_room_index - 5)
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc != null:
			hc.max_health *= scale_mult
			hc.current_health = hc.max_health

	_spawned_enemy_count += 1

	var vfx_mgr := get_node_or_null("/root/VFXManager")
	if vfx_mgr != null and vfx_mgr.has_method("spawn_summon_ring"):
		var ring_radius := 34.0
		if enemy.has_method("get_hit_radius"):
			ring_radius = clampf(float(enemy.call("get_hit_radius")) * 1.75, 28.0, 96.0)
		vfx_mgr.call("spawn_summon_ring", pos, ring_radius)
	if enemy.has_method("play_spawn_bounce"):
		enemy.call("play_spawn_bounce")

	return enemy


func spawn_pooled_projectile(pos: Vector2, vel: Vector2, dmg: float, color: Color) -> Node:
	if object_pool == null:
		return null
	var proj := object_pool.acquire("enemy_projectile")
	if proj == null:
		return null
	if proj is Node2D:
		(proj as Node2D).global_position = pos
	if proj.has_method("setup"):
		proj.call("setup", pos, vel, dmg, color)
	return proj


func _load_current_room_config() -> void:
	var idx := GameManager.current_room_index
	if idx >= 1 and idx <= 5 and not GameManager.is_endless_mode:
		room_config = GameManager.load_room_config(idx)
	elif idx >= 1 and idx <= 5:
		room_config = GameManager.load_room_config(idx)

	if room_config == null:
		room_config = _build_endless_room_config(idx)

	arena_half_size = room_config.arena_half_size


func _build_endless_room_config(room_idx: int) -> RoomConfig:
	return DungeonArenaBuilder.build_endless_room_config(room_idx)


func _setup_object_pools() -> void:
	if object_pool == null:
		return

	for enemy_id in GameManager.ENEMY_SCENE_PATHS.keys():
		var path := str(GameManager.ENEMY_SCENE_PATHS[enemy_id])
		if ResourceLoader.exists(path):
			var prewarm := 0
			if enemy_id == "boss_resonant_core":
				prewarm = 1 if (room_config != null and room_config.is_boss_room) else 0
			else:
				prewarm = 4
			object_pool.register_pool(str(enemy_id), path, prewarm, self)

	if ENEMY_PROJECTILE_SCENE != null:
		object_pool.register_pool("enemy_projectile", ENEMY_PROJECTILE_SCENE, 16, self)

	if DAMAGE_POPUP_SCRIPT != null:
		object_pool.register_pool("damage_popup", DAMAGE_POPUP_SCRIPT, 24, self)

	if GRASS_SEED_SCENE != null:
		object_pool.register_pool("grass_seed", GRASS_SEED_SCENE, 8, self)

	if BOUNCING_FIREBALL_SCENE != null:
		object_pool.register_pool("bouncing_fireball", BOUNCING_FIREBALL_SCENE, 4, self)

	if WIND_FIELD_SCENE != null:
		object_pool.register_pool("wind_field", WIND_FIELD_SCENE, 2, self)

	if HAZARD_ZONE_SCENE != null:
		object_pool.register_pool("hazard_zone", HAZARD_ZONE_SCENE, 4, self)


func _build_walls_and_obstacles() -> void:
	DungeonArenaBuilder.build_walls_and_obstacles(obstacles_layer, arena_half_size, room_config, _obstacle_rects)


func _setup_portals() -> void:
	var left_pos := Vector2(-320.0, -arena_half_size.y + 82.0)
	var right_pos := Vector2(320.0, -arena_half_size.y + 82.0)

	if left_portal != null:
		left_portal.setup("rope", left_pos)
		if not left_portal.portal_entered.is_connected(_on_portal_entered):
			left_portal.portal_entered.connect(_on_portal_entered)

	if right_portal != null:
		right_portal.setup("element_wind", right_pos)
		if not right_portal.portal_entered.is_connected(_on_portal_entered):
			right_portal.portal_entered.connect(_on_portal_entered)

	# 非无尽 Room 5 为最终 Boss 房，直接通往 Victory ResultScreen，隐藏传送门
	var hide_portals := (room_config != null and room_config.is_boss_room and not GameManager.is_endless_mode)
	if left_portal != null:
		left_portal.visible = not hide_portals
	if right_portal != null:
		right_portal.visible = not hide_portals


func _spawn_wild_pylons() -> void:
	if room_config == null or room_config.wild_pylon_count <= 0:
		return

	var avoid: Array[Vector2] = [Vector2.ZERO]
	if player != null:
		avoid.append(player.global_position)
	if left_portal != null and left_portal.visible:
		avoid.append(left_portal.global_position)
	if right_portal != null and right_portal.visible:
		avoid.append(right_portal.global_position)

	var pylon_script: GDScript = ElementalPylon
	var has_config_method := false
	for m in pylon_script.get_script_method_list():
		if str(m.get("name", "")) == "spawn_wild_pylons_with_config":
			has_config_method = true
			break

	if has_config_method:
		pylon_script.call(
			"spawn_wild_pylons_with_config",
			self,
			room_config.wild_pylon_count,
			arena_half_size.x,
			arena_half_size.y,
			avoid,
			_obstacle_rects,
			room_config.wild_pylon_elements
		)
	else:
		# 兼容未合入 M2 时的降级部署（仍避开障碍矩形与指定元素池）
		var spawned := ElementalPylon.spawn_wild_pylons(
			self,
			room_config.wild_pylon_count,
			arena_half_size.x,
			arena_half_size.y,
			avoid
		)
		for idx in range(spawned.size()):
			var p := spawned[idx]
			if idx < room_config.wild_pylon_elements.size():
				p.setup(room_config.wild_pylon_elements[idx], true)
			p.global_position = _push_out_of_obstacles(p.global_position, 56.0)


func _push_out_of_obstacles(pos: Vector2, padding: float) -> Vector2:
	return DungeonArenaBuilder.push_out_of_obstacles(pos, padding, arena_half_size, _obstacle_rects)


func _setup_floor_guide_labels() -> void:
	for lbl in _floor_guide_labels:
		if is_instance_valid(lbl):
			lbl.queue_free()
	_floor_guide_labels.clear()

	if room_config == null or not room_config.show_floor_guide:
		return

	var guide_top := Label.new()
	guide_top.text = "按住 [Space / J] 拖出雷绳   ·   沿虚线画圈自动闭合降下天雷！"
	guide_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide_top.position = Vector2(-280.0, -210.0)
	guide_top.size = Vector2(560.0, 28.0)
	guide_top.z_index = 1
	guide_top.add_theme_font_size_override("font_size", 15)
	guide_top.add_theme_color_override("font_color", Color(0.86, 0.80, 0.66, 0.72))
	add_child(guide_top)
	_floor_guide_labels.append(guide_top)

	var guide_bottom := Label.new()
	guide_bottom.text = "[WASD / 方向键] 移动   |   [Shift / K] 冲刺   |   [T] 切换自动拖线"
	guide_bottom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide_bottom.position = Vector2(-280.0, 178.0)
	guide_bottom.size = Vector2(560.0, 26.0)
	guide_bottom.z_index = 1
	guide_bottom.add_theme_font_size_override("font_size", 13)
	guide_bottom.add_theme_color_override("font_color", Color(0.76, 0.72, 0.62, 0.62))
	add_child(guide_bottom)
	_floor_guide_labels.append(guide_bottom)


func _begin_wave_sequence() -> void:
	_current_wave_idx = 0
	_wave_timer = 0.0
	_early_wave_grace_timer = 0.0
	_all_waves_spawned = false
	_room_cleared = false
	_spawned_enemy_count = 0

	if room_config == null or room_config.waves.is_empty():
		_all_waves_spawned = true
		return

	var first_delay := float(room_config.waves[0].get("delay", 0.0))
	if first_delay <= 0.0:
		_spawn_next_wave()


func _update_waves_and_clear(delta: float) -> void:
	if _room_cleared:
		return

	var alive_count := _count_alive_enemies()

	if not _all_waves_spawned and room_config != null:
		if _current_wave_idx < room_config.waves.size():
			_wave_timer += delta
			var next_delay := float(room_config.waves[_current_wave_idx].get("delay", 0.0))
			if _wave_timer >= next_delay:
				_spawn_next_wave()
				alive_count = _count_alive_enemies()
				return
			elif _current_wave_idx > 0 and alive_count == 0:
				var breath_dt := clampf(delta / maxf(Engine.time_scale, 0.02), 0.0, 0.05)
				_early_wave_grace_timer += breath_dt
				if _early_wave_grace_timer >= EARLY_WAVE_BREATH_DELAY:
					_spawn_next_wave()
					alive_count = _count_alive_enemies()
					return
			else:
				_early_wave_grace_timer = 0.0
		else:
			_all_waves_spawned = true

	if _all_waves_spawned and _spawned_enemy_count > 0 and alive_count == 0:
		_on_room_all_enemies_defeated()


func _spawn_next_wave() -> void:
	if room_config == null or _current_wave_idx >= room_config.waves.size():
		_all_waves_spawned = true
		return

	var wave_dict: Dictionary = room_config.waves[_current_wave_idx]
	var spawns: Array = wave_dict.get("spawns", [])
	for entry in spawns:
		if not (entry is Dictionary):
			continue
		var enemy_id := str(entry.get("enemy_id", "swarmer"))
		var count := maxi(0, int(entry.get("count", 0)))
		for i in range(count):
			var pos := _pick_enemy_spawn_pos(enemy_id, i, count)
			spawn_pooled_enemy(enemy_id, pos)

	_current_wave_idx += 1
	_wave_timer = 0.0
	_early_wave_grace_timer = 0.0
	if hud != null:
		hud.set_wave_info(_current_wave_idx, maxi(1, room_config.waves.size()))
	if _current_wave_idx >= room_config.waves.size():
		_all_waves_spawned = true


func _pick_enemy_spawn_pos(enemy_id: String, idx: int, total: int) -> Vector2:
	var player_pos := player.global_position if player != null else Vector2(0.0, 220.0)
	return DungeonArenaBuilder.pick_enemy_spawn_pos(enemy_id, idx, total, player_pos, arena_half_size, _obstacle_rects)


func _count_alive_enemies() -> int:
	if EnemySpatialGrid != null:
		return EnemySpatialGrid.get_active_count()
	var tree := get_tree()
	if tree == null:
		return 0
	var count := 0
	for n in tree.get_nodes_in_group("enemies"):
		if n == null or not is_instance_valid(n) or n.is_queued_for_deletion():
			continue
		if n.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		count += 1
	return count


func _on_room_all_enemies_defeated() -> void:
	if _room_cleared:
		return
	_room_cleared = true
	_sync_player_health_on_exit()
	_trigger_grid_pulse(Vector2.ZERO, 0.55, 0.0)

	if room_config != null and room_config.is_boss_room and not GameManager.is_endless_mode:
		GameManager.finish_run(true)
		return

	EventBus.impact_hitstop_requested.emit(
		_last_kill_pos,
		3,
		Color(0.98, 0.84, 0.42, 1.0),
		200.0,
		Vector2.ZERO
	)
	EventBus.cinematic_closeup_requested.emit(
		_last_kill_pos,
		1.30,
		0.20,
		0.58,
		3,
		Color(0.98, 0.84, 0.42, 1.0),
		"终结清场"
	)

	EventBus.room_cleared.emit(GameManager.current_room_index)
	if left_portal != null:
		left_portal.unlock()
	if right_portal != null:
		right_portal.unlock()
	queue_redraw()


func _on_boss_defeated() -> void:
	if room_config != null and room_config.is_boss_room and not GameManager.is_endless_mode:
		_room_cleared = true
		_sync_player_health_on_exit()
		GameManager.finish_run(true)


func _on_portal_entered(portal_type: String) -> void:
	_sync_player_health_on_exit()
	if upgrade_draft_ui != null:
		upgrade_draft_ui.open_draft(portal_type)


func _on_debug_skip_requested() -> void:
	if upgrade_draft_ui != null and upgrade_draft_ui.visible:
		upgrade_draft_ui.select_and_confirm_index(0)
		return

	if GameManager.is_paused:
		GameManager.is_paused = false
		var pause_tree := get_tree()
		if pause_tree != null:
			pause_tree.paused = false
		EventBus.pause_toggled.emit(false)

	if room_config != null and room_config.is_boss_room and not GameManager.is_endless_mode:
		GameManager.set_slow_motion(false)
		_sync_player_health_on_exit()
		GameManager.finish_run(true)
		return

	if object_pool != null:
		for enemy_id in GameManager.ENEMY_SCENE_PATHS.keys():
			object_pool.release_all(str(enemy_id))
		object_pool.release_all("enemy_projectile")

	var tree := get_tree()
	if tree != null:
		for n in tree.get_nodes_in_group("enemies"):
			if n != null and is_instance_valid(n) and n.process_mode != Node.PROCESS_MODE_DISABLED:
				if n.has_meta("_pool_owner"):
					var pool := n.get_meta("_pool_owner") as ObjectPool
					if pool != null:
						pool.release(str(n.get_meta("_pool_key", "")), n)
				else:
					n.queue_free()

	_all_waves_spawned = true
	_room_cleared = true
	_sync_player_health_on_exit()
	if upgrade_draft_ui != null:
		upgrade_draft_ui.open_draft("rope")


func _sync_player_health_on_enter() -> void:
	if player == null or not is_instance_valid(player):
		return
	if not ("current_health" in player and "max_health" in player):
		return
	var max_hp := float(player.get("max_health"))
	var raw_suppress: Variant = GameManager.get("suppress_next_room_heal")
	var suppress_heal: bool = (raw_suppress is bool and raw_suppress == true)
	if suppress_heal:
		GameManager.set("suppress_next_room_heal", false)
	if GameManager.run_player_hp > 0.0:
		var prev_hp := GameManager.run_player_hp
		var restored := clampf(prev_hp, 1.0, max_hp) if suppress_heal else minf(max_hp, prev_hp + 20.0)
		player.set("current_health", restored)
		GameManager.run_player_hp = restored
		if not suppress_heal and restored > prev_hp + 0.01:
			_pending_entry_heal = restored - prev_hp
	else:
		GameManager.run_player_hp = max_hp
	EventBus.player_health_changed.emit(float(player.get("current_health")), max_hp)


func _sync_player_health_on_exit() -> void:
	if player != null and is_instance_valid(player) and "current_health" in player:
		GameManager.run_player_hp = float(player.get("current_health"))


func _on_player_health_changed(current: float, _maximum: float) -> void:
	GameManager.run_player_hp = current


func _on_player_died() -> void:
	GameManager.finish_run(false)


func _clear_popup_tracking() -> void:
	_popup_mgr.clear()


func _register_active_popup(popup: DamagePopup) -> void:
	_popup_mgr.register_active_popup(self, popup)


func _acquire_popup() -> DamagePopup:
	return _popup_mgr.acquire_popup(self)


func _on_enemy_damaged(world_pos: Vector2, amount: float, is_lightning: bool, icd_applied: bool) -> void:
	_popup_mgr.on_enemy_damaged(self, world_pos, amount, is_lightning, icd_applied)


func _on_enemy_killed(world_pos: Vector2) -> void:
	_last_kill_pos = world_pos
	if _burst_kill_timer > 0.0:
		_burst_kill_count += 1
	else:
		_burst_kill_count = 1
		_burst_kill_emitted = false
	_burst_kill_timer = 0.18

	var is_final_boss_room := room_config != null and room_config.is_boss_room and not GameManager.is_endless_mode
	if _burst_kill_count >= 3 and not _burst_kill_emitted and not is_final_boss_room:
		_burst_kill_emitted = true
		EventBus.impact_hitstop_requested.emit(
			_last_kill_pos,
			2,
			Color(0.98, 0.78, 0.36, 1.0),
			160.0,
			Vector2.ZERO
		)
		EventBus.cinematic_closeup_requested.emit(
			_last_kill_pos,
			1.20,
			0.26,
			0.40,
			1,
			Color(0.98, 0.78, 0.36, 1.0),
			"连爆清场"
		)


func _on_reaction_triggered(world_pos: Vector2, reaction_id: String, display_name: String, color: Color, _target: Node) -> void:
	_popup_mgr.on_reaction_triggered(self, world_pos, reaction_id, display_name, color)


func _on_lunar_bolt_struck(world_pos: Vector2, damage: float, is_crit: bool) -> void:
	_popup_mgr.on_lunar_bolt_struck(self, world_pos, damage, is_crit)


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


func _setup_grid_backdrop() -> void:
	if _grid_backdrop != null and is_instance_valid(_grid_backdrop):
		_grid_backdrop.queue_free()

	_grid_backdrop = ColorRect.new()
	_grid_backdrop.name = "GridBackdrop"
	_grid_backdrop.z_index = -10
	_grid_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid_backdrop.focus_mode = Control.FOCUS_NONE
	_grid_backdrop.position = -arena_half_size
	_grid_backdrop.size = arena_half_size * 2.0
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
	var hx := maxf(1.0, arena_half_size.x)
	var hy := maxf(1.0, arena_half_size.y)
	return Vector2(
		clampf((world_pos.x + hx) / (2.0 * hx), 0.0, 1.0),
		clampf((world_pos.y + hy) / (2.0 * hy), 0.0, 1.0)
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
	_ambient_time = 0.0
	if _grid_material != null:
		_grid_material.set_shader_parameter("pulse_strength", 0.0)
		_grid_material.set_shader_parameter("tension_level", 0.0)
		_grid_material.set_shader_parameter("pulse_color", DEFAULT_PULSE_COLOR)


func _setup_ambient_atmosphere() -> void:
	DungeonAmbientAtmosphere.setup(self, arena_half_size)


func _update_ambient_atmosphere(delta: float) -> void:
	DungeonAmbientAtmosphere.update(self, arena_half_size, delta)


func get_ambient_stats() -> Dictionary:
	return DungeonAmbientAtmosphere.get_stats(self)


func _flush_pending_entry_heal_popup() -> void:
	if _pending_entry_heal <= 0.01:
		return
	var heal_amt := int(round(_pending_entry_heal))
	_pending_entry_heal = 0.0
	var pos := player.global_position + Vector2(0.0, -34.0) if (player != null and is_instance_valid(player)) else Vector2(0.0, 186.0)
	_popup_mgr.spawn_text_popup(self, pos, "+%d HP 回路修复" % heal_amt, Color(0.38, 0.92, 0.58, 1.0))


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

	if room_config != null and room_config.show_floor_guide and not _room1_loop_guided:
		_room1_loop_guided = true
		if not _floor_guide_labels.is_empty() and is_instance_valid(_floor_guide_labels[0]):
			var guide_top := _floor_guide_labels[0]
			guide_top.text = "干得好！试着将雷绳绕过两根元素桩触发元素共鸣通道！"
			guide_top.add_theme_color_override("font_color", Color(0.48, 0.95, 0.72, 0.95))
			guide_top.modulate.a = 0.25
			var tw := create_tween()
			tw.tween_property(guide_top, "modulate:a", 1.0, 0.35).set_ease(Tween.EASE_OUT)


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
	_popup_mgr.spawn_text_popup(self, world_pos + Vector2(0.0, -16.0), "感抗击穿!", Color(1.0, 0.84, 0.38, 1.0), true)


func _on_phase_overload_triggered(world_pos: Vector2, _dir: Vector2) -> void:
	_popup_mgr.spawn_text_popup(self, world_pos + Vector2(0.0, -24.0), "相位过载!", Color(0.55, 0.95, 1.0, 1.0), false)


func _on_bridge_created(bridge: Node, elem_a: int, elem_b: int, _recipe_id: String) -> void:
	var mid := player.global_position if (player != null and is_instance_valid(player)) else Vector2.ZERO
	var display_name := ""
	if bridge != null and is_instance_valid(bridge):
		var pa: Variant = bridge.get("pylon_a") if "pylon_a" in bridge else null
		var pb: Variant = bridge.get("pylon_b") if "pylon_b" in bridge else null
		if pa is Node2D and pb is Node2D and is_instance_valid(pa) and is_instance_valid(pb):
			mid = ((pa as Node2D).global_position + (pb as Node2D).global_position) * 0.5
		if "display_name" in bridge:
			display_name = str(bridge.get("display_name"))
	if display_name.is_empty():
		var recipe := PylonLinkManager.get_recipe(elem_a, elem_b)
		display_name = str(recipe.get("name", "元素共鸣通道"))
	var col := ElementalComponent.get_element_color(elem_a).lerp(ElementalComponent.get_element_color(elem_b), 0.5)
	_popup_mgr.spawn_text_popup(self, mid, "通道: " + display_name, col)


func _on_rope_cut(world_pos: Vector2, overheat_duration: float) -> void:
	_popup_mgr.spawn_text_popup(self, world_pos, "雷绳过热 %.1fs!" % overheat_duration, Color(1.0, 0.36, 0.62, 1.0))


func _on_shield_broken(world_pos: Vector2, _enemy_node: Node, _source_tag: String) -> void:
	if _source_tag == "cutter_counter" or _source_tag == "cutter_yank":
		return
	_popup_mgr.spawn_text_popup(self, world_pos + Vector2(0.0, -18.0), "护盾击破!", Color(0.55, 0.92, 1.0, 1.0))


func _draw() -> void:
	var show_guide := room_config != null and room_config.show_floor_guide
	DungeonArenaBuilder.draw_arena(self, arena_half_size, _obstacle_rects, show_guide, _guide_anim_time)
	if _room_cleared:
		_portal_targets_active.clear()
		if left_portal != null and is_instance_valid(left_portal) and left_portal.visible and left_portal.is_unlocked:
			_portal_targets_scratch[0]["pos"] = left_portal.position
			_portal_targets_active.append(_portal_targets_scratch[0])
		if right_portal != null and is_instance_valid(right_portal) and right_portal.visible and right_portal.is_unlocked:
			_portal_targets_scratch[1]["pos"] = right_portal.position
			_portal_targets_active.append(_portal_targets_scratch[1])
		if not _portal_targets_active.is_empty():
			var origin := player.position if (player != null and is_instance_valid(player)) else Vector2(0.0, 80.0)
			DungeonArenaBuilder.draw_portal_guides(self, origin, _portal_targets_active, _guide_anim_time)
