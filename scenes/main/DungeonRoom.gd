extends Node2D
## Stage 3 单屏地下城房间：加载 RoomConfig、构建墙体/几何柱体、部署野生元素桩、对象池管理、波次刷怪、传送门与 Draft 流程。

const PLAYER_SCENE_PATH: String = "res://scenes/player/Player.tscn"
const ENEMY_PROJECTILE_PATH: String = "res://scenes/enemies/EnemyProjectile.tscn"
const DAMAGE_POPUP_SCRIPT_PATH: String = "res://scenes/world/DamagePopup.gd"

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
var _shake_intensity: float = 0.0
var _shake_timer: float = 0.0

var _current_wave_idx: int = 0
var _wave_timer: float = 0.0
var _all_waves_spawned: bool = false
var _room_cleared: bool = false
var _spawned_enemy_count: int = 0
var _floor_guide_labels: Array[Label] = []


func _ready() -> void:
	GameManager.set_game_state(GameManager.GameState.PLAYING)

	if camera != null:
		camera.position = Vector2.ZERO
		camera.zoom = Vector2(0.82, 0.82)

	if player != null:
		player.add_to_group("player")
		player.global_position = Vector2(0.0, 220.0)
		_sync_player_health_on_enter()

	_load_current_room_config()
	_setup_object_pools()
	_build_walls_and_obstacles()
	_setup_portals()
	_spawn_wild_pylons()
	_setup_floor_guide_labels()

	EventBus.enemy_damaged.connect(_on_enemy_damaged)
	EventBus.reaction_triggered.connect(_on_reaction_triggered)
	EventBus.lunar_bolt_struck.connect(_on_lunar_bolt_struck)
	EventBus.camera_shake_requested.connect(_on_camera_shake_requested)
	EventBus.debug_skip_requested.connect(_on_debug_skip_requested)
	EventBus.player_health_changed.connect(_on_player_health_changed)
	EventBus.player_died.connect(_on_player_died)
	EventBus.boss_defeated.connect(_on_boss_defeated)

	var is_boss := room_config != null and room_config.is_boss_room
	var r_name := room_config.room_name if room_config != null else "Room %d" % GameManager.current_room_index
	EventBus.room_loaded.emit(GameManager.current_room_index, r_name, is_boss, GameManager.is_endless_mode)

	if hud != null:
		var total_w := maxi(1, room_config.waves.size()) if room_config != null else 1
		hud.set_wave_info(1, total_w)
		if room_config != null:
			hud.set_tutorial_hint(room_config.tutorial_hint)

	_begin_wave_sequence()
	queue_redraw()


func _process(delta: float) -> void:
	if camera != null:
		if _shake_timer > 0.0:
			_shake_timer = maxf(0.0, _shake_timer - delta)
			camera.offset = Vector2(
				randf_range(-_shake_intensity, _shake_intensity),
				randf_range(-_shake_intensity, _shake_intensity)
			)
		else:
			camera.offset = Vector2.ZERO

	if GameManager.current_state != GameManager.GameState.PLAYING or GameManager.is_paused:
		return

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
	var cfg := RoomConfig.new()
	var endless_depth := maxi(1, room_idx - 5)
	cfg.room_index = room_idx
	cfg.room_name = "Room %d · 无尽深渊" % room_idx
	cfg.subtitle = "第 %d 层无尽回环 · 敌群强化 +%d%%" % [endless_depth, endless_depth * 18]
	cfg.tutorial_hint = "无尽模式 第 %d 层 | 击败全敌开启强化传送门继续突破" % endless_depth
	cfg.show_floor_guide = false
	cfg.arena_half_size = Vector2(760.0, 430.0)
	cfg.wild_pylon_count = 4
	var elems: Array[int] = [2, 3, 4, 5]
	if endless_depth % 2 == 0:
		elems = [6, 2, 3, 4]
	cfg.wild_pylon_elements = elems
	var obs_list: Array[Dictionary] = [
		{"pos": Vector2(-280.0, -135.0), "size": Vector2(84.0, 64.0)},
		{"pos": Vector2(280.0, -135.0), "size": Vector2(84.0, 64.0)},
		{"pos": Vector2(-280.0, 135.0), "size": Vector2(84.0, 64.0)},
		{"pos": Vector2(280.0, 135.0), "size": Vector2(84.0, 64.0)},
	]
	cfg.obstacles = obs_list

	var is_endless_boss := (room_idx % 5 == 0)
	cfg.is_boss_room = is_endless_boss
	if is_endless_boss:
		var boss_waves: Array[Dictionary] = [{
			"delay": 0.0,
			"spawns": [
				{"enemy_id": "boss_resonant_core", "count": 1},
				{"enemy_id": "swarmer", "count": 3 + mini(4, endless_depth)},
			]
		}]
		cfg.waves = boss_waves
	else:
		var swarmer_n := 5 + mini(8, endless_depth * 2)
		var charger_n := 2 + mini(4, endless_depth)
		var cutter_n := 1 + mini(4, int(endless_depth / 2) + 1)
		var tank_n := 1 + mini(3, int(endless_depth / 2))
		var mob_waves: Array[Dictionary] = [
			{
				"delay": 0.0,
				"spawns": [
					{"enemy_id": "swarmer", "count": swarmer_n},
					{"enemy_id": "charger", "count": charger_n},
				]
			},
			{
				"delay": 4.0,
				"spawns": [
					{"enemy_id": "cutter", "count": cutter_n},
					{"enemy_id": "tank", "count": tank_n},
					{"enemy_id": "swarmer", "count": 4},
				]
			},
		]
		cfg.waves = mob_waves
	return cfg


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

	if ResourceLoader.exists(ENEMY_PROJECTILE_PATH):
		object_pool.register_pool("enemy_projectile", ENEMY_PROJECTILE_PATH, 16, self)

	if ResourceLoader.exists(DAMAGE_POPUP_SCRIPT_PATH):
		var popup_script := ResourceLoader.load(DAMAGE_POPUP_SCRIPT_PATH)
		object_pool.register_pool("damage_popup", popup_script, 20, self)


func _build_walls_and_obstacles() -> void:
	_obstacle_rects.clear()
	for child in obstacles_layer.get_children():
		child.queue_free()

	# 1. 房间四周边界 StaticBody2D (collision_layer = 1)
	var walls := StaticBody2D.new()
	walls.name = "ArenaWalls"
	walls.collision_layer = 1
	walls.collision_mask = 0
	obstacles_layer.add_child(walls)

	var thickness := 44.0
	var hw := arena_half_size.x
	var hh := arena_half_size.y
	var segments := [
		[Vector2(0.0, -hh - thickness * 0.5), Vector2(hw * 2.0 + thickness * 2.0, thickness)],
		[Vector2(0.0, hh + thickness * 0.5), Vector2(hw * 2.0 + thickness * 2.0, thickness)],
		[Vector2(-hw - thickness * 0.5, 0.0), Vector2(thickness, hh * 2.0)],
		[Vector2(hw + thickness * 0.5, 0.0), Vector2(thickness, hh * 2.0)],
	]
	for seg in segments:
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = seg[1]
		col.shape = shape
		col.position = seg[0]
		walls.add_child(col)

	# 2. 对称几何障碍柱体 (collision_layer = 1)
	if room_config == null:
		return
	for i in range(room_config.obstacles.size()):
		var obs: Dictionary = room_config.obstacles[i]
		var pos := obs.get("pos", Vector2.ZERO) as Vector2
		var obs_size := obs.get("size", Vector2(72.0, 72.0)) as Vector2

		var pillar := StaticBody2D.new()
		pillar.name = "ObstaclePillar_%d" % i
		pillar.collision_layer = 1
		pillar.collision_mask = 0
		pillar.position = pos
		obstacles_layer.add_child(pillar)

		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = obs_size
		col.shape = shape
		pillar.add_child(col)

		_obstacle_rects.append(Rect2(pos - obs_size * 0.5, obs_size))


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
	var result := pos
	for rect in _obstacle_rects:
		var padded := rect.grow(padding)
		if padded.has_point(result):
			var sign_x := 1.0 if result.x >= padded.get_center().x else -1.0
			result.x = padded.get_center().x + sign_x * (padded.size.x * 0.5 + 24.0)
	result.x = clampf(result.x, -arena_half_size.x + 110.0, arena_half_size.x - 110.0)
	result.y = clampf(result.y, -arena_half_size.y + 110.0, arena_half_size.y - 110.0)
	return result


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
	guide_top.add_theme_color_override("font_color", Color(0.55, 0.92, 1.0, 0.62))
	add_child(guide_top)
	_floor_guide_labels.append(guide_top)

	var guide_bottom := Label.new()
	guide_bottom.text = "[WASD / 方向键] 移动   |   [Shift / K] 冲刺   |   [T] 切换自动拖线"
	guide_bottom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide_bottom.position = Vector2(-280.0, 178.0)
	guide_bottom.size = Vector2(560.0, 26.0)
	guide_bottom.z_index = 1
	guide_bottom.add_theme_font_size_override("font_size", 13)
	guide_bottom.add_theme_color_override("font_color", Color(0.48, 0.80, 0.98, 0.55))
	add_child(guide_bottom)
	_floor_guide_labels.append(guide_bottom)


func _begin_wave_sequence() -> void:
	_current_wave_idx = 0
	_wave_timer = 0.0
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
			if _wave_timer >= next_delay or (_current_wave_idx > 0 and alive_count == 0):
				_spawn_next_wave()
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
	if hud != null:
		hud.set_wave_info(_current_wave_idx, maxi(1, room_config.waves.size()))
	if _current_wave_idx >= room_config.waves.size():
		_all_waves_spawned = true


func _pick_enemy_spawn_pos(enemy_id: String, idx: int, total: int) -> Vector2:
	if enemy_id == "boss_resonant_core":
		return Vector2(0.0, -105.0)

	var player_pos := player.global_position if player != null else Vector2(0.0, 220.0)
	var min_x := -arena_half_size.x + 70.0
	var max_x := arena_half_size.x - 70.0
	var min_y := -arena_half_size.y + 70.0
	var max_y := arena_half_size.y - 70.0

	for attempt in range(40):
		var angle := (TAU / float(maxi(1, total))) * float(idx) + randf_range(-0.35, 0.35) + float(attempt) * 0.25
		var dist := randf_range(240.0, 480.0)
		var candidate := Vector2(cos(angle) * dist, sin(angle) * dist * 0.65 - 40.0)
		candidate.x = clampf(candidate.x, min_x, max_x)
		candidate.y = clampf(candidate.y, min_y, max_y)

		if candidate.distance_to(player_pos) < 210.0:
			continue
		var hits_obs := false
		for rect in _obstacle_rects:
			if rect.grow(34.0).has_point(candidate):
				hits_obs = true
				break
		if not hits_obs:
			return candidate

	return Vector2(clampf((float(idx) - float(total) * 0.5) * 90.0, min_x, max_x), -220.0)


func _count_alive_enemies() -> int:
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

	if room_config != null and room_config.is_boss_room and not GameManager.is_endless_mode:
		GameManager.finish_run(true)
		return

	EventBus.room_cleared.emit(GameManager.current_room_index)
	if left_portal != null:
		left_portal.unlock()
	if right_portal != null:
		right_portal.unlock()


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
		var restored := clampf(GameManager.run_player_hp, 1.0, max_hp) if suppress_heal else minf(max_hp, GameManager.run_player_hp + 20.0)
		player.set("current_health", restored)
		GameManager.run_player_hp = restored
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


func _acquire_popup() -> DamagePopup:
	if object_pool != null:
		var p := object_pool.acquire("damage_popup") as DamagePopup
		if p != null:
			return p
	var fallback := DamagePopup.new()
	add_child(fallback)
	return fallback


func _on_enemy_damaged(world_pos: Vector2, amount: float, is_lightning: bool, icd_applied: bool) -> void:
	var popup := _acquire_popup()
	if popup != null:
		popup.setup(world_pos, amount, is_lightning, icd_applied)


func _on_reaction_triggered(world_pos: Vector2, _reaction_id: String, display_name: String, color: Color, _target: Node) -> void:
	var popup := _acquire_popup()
	if popup != null:
		popup.setup_reaction(world_pos, display_name, color)


func _on_lunar_bolt_struck(world_pos: Vector2, damage: float, is_crit: bool) -> void:
	var popup := _acquire_popup()
	if popup != null:
		popup.setup_lunar(world_pos, damage, is_crit)


func _on_camera_shake_requested(intensity: float, duration: float) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_timer = maxf(_shake_timer, duration)


func _draw() -> void:
	var hw := arena_half_size.x
	var hh := arena_half_size.y

	# 1. 深空地板底色与科技网格
	draw_rect(Rect2(Vector2(-hw, -hh), Vector2(hw * 2.0, hh * 2.0)), Color(0.025, 0.038, 0.072, 1.0), true)

	var grid_step := 76.0
	var grid_col := Color(0.08, 0.14, 0.25, 0.62)
	var x := -hw
	while x <= hw:
		draw_line(Vector2(x, -hh), Vector2(x, hh), grid_col, 1.0)
		x += grid_step
	var y := -hh
	while y <= hh:
		draw_line(Vector2(-hw, y), Vector2(hw, y), grid_col, 1.0)
		y += grid_step

	# 2. Room 1 地面动态引导虚线圆环
	if room_config != null and room_config.show_floor_guide:
		var guide_r := 145.0
		var segments := 36
		var guide_col := Color(0.35, 1.35, 2.4, 0.42)
		for i in range(segments):
			if i % 2 == 1:
				continue
			var a1 := (TAU / float(segments)) * float(i)
			var a2 := (TAU / float(segments)) * float(i + 1)
			draw_arc(Vector2.ZERO, guide_r, a1, a2, 4, guide_col, 2.2)

	# 3. 对称几何柱体视觉渲染
	for rect in _obstacle_rects:
		draw_rect(rect, Color(0.07, 0.11, 0.20, 0.96), true)
		draw_rect(rect, Color(0.38, 0.92, 1.9, 0.85), false, 2.5)
		var inner := rect.grow(-8.0)
		if inner.size.x > 4.0 and inner.size.y > 4.0:
			draw_rect(inner, Color(0.22, 0.55, 1.2, 0.45), false, 1.2)

	# 4. 霓虹边界框
	draw_rect(
		Rect2(Vector2(-hw, -hh), Vector2(hw * 2.0, hh * 2.0)),
		Color(0.35, 0.95, 2.2, 0.88),
		false,
		3.2
	)
