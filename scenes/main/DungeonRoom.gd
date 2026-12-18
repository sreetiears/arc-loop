extends Node2D
## 单屏地下城房间：加载 RoomConfig、动态网格脉冲背景、柱体掩体、野生元素桩、对象池管理、波次刷怪、双传送门与 Draft 流程。

const PLAYER_SCENE_PATH: String = "res://scenes/player/Player.tscn"
const ENEMY_PROJECTILE_PATH: String = "res://scenes/enemies/EnemyProjectile.tscn"
const DAMAGE_POPUP_SCRIPT_PATH: String = "res://scenes/world/DamagePopup.gd"
const GRASS_SEED_SCENE_PATH: String = "res://scenes/world/GrassSeed.tscn"
const BOUNCING_FIREBALL_SCENE_PATH: String = "res://scenes/world/BouncingFireball.tscn"
const GRID_SHADER_PATH: String = "res://shaders/grid_bg.gdshader"
const TORCH_INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const AMBIENT_DUST_COUNT: int = 18
const MAX_ACTIVE_POPUPS: int = 36
const POPUP_COALESCE_CELL_SIZE: float = 48.0


class TorchGlowLayer extends Node2D:
	var room: Node2D = null

	func _draw() -> void:
		if room == null or not is_instance_valid(room):
			return
		var anchors: Array = room.get("_torch_anchors")
		var t: float = float(room.get("_ambient_time"))
		for anchor in anchors:
			if not (anchor is Dictionary):
				continue
			var pos: Vector2 = anchor.get("pos", Vector2.ZERO)
			var inward: Vector2 = anchor.get("inward", Vector2.DOWN)
			var phase: float = float(anchor.get("phase", 0.0))
			var flicker: float = 0.88 + 0.12 * (0.5 + 0.5 * sin(t * 7.2 + phase) * cos(t * 4.3 + phase * 1.7))
			var glow_center: Vector2 = pos + inward * 28.0
			draw_circle(glow_center, 78.0 * (0.96 + 0.04 * flicker), Color(0.96, 0.50, 0.16, minf(0.16, 0.065 * flicker)))
			draw_circle(glow_center, 48.0 * (0.95 + 0.05 * flicker), Color(0.98, 0.56, 0.18, minf(0.16, 0.11 * flicker)))
			draw_circle(glow_center, 24.0 * (0.94 + 0.06 * flicker), Color(1.0, 0.66, 0.24, minf(0.16, 0.155 * flicker)))


class AmbientDustLayer extends Node2D:
	var room: Node2D = null

	func _draw() -> void:
		if room == null or not is_instance_valid(room):
			return
		var dust: Array = room.get("_ambient_dust")
		var t: float = float(room.get("_ambient_time"))
		for mote in dust:
			if not (mote is Dictionary):
				continue
			var pos: Vector2 = mote.get("pos", Vector2.ZERO)
			var sz: float = float(mote.get("size", 2.4))
			var ph: float = float(mote.get("phase", 0.0))
			var base_a: float = float(mote.get("alpha", 0.16))
			var a: float = clampf(base_a * (0.88 + 0.12 * sin(t * 1.6 + ph)), 0.12, 0.22)
			draw_circle(pos, sz + 0.9, Color(0.07, 0.06, 0.09, a * 0.65))
			draw_circle(pos, sz, Color(0.76, 0.72, 0.66, a))


class TorchDecorLayer extends Node2D:
	var room: Node2D = null

	func _draw() -> void:
		if room == null or not is_instance_valid(room):
			return
		var anchors: Array = room.get("_torch_anchors")
		var t: float = float(room.get("_ambient_time"))
		var iron_fill := Color(0.24, 0.22, 0.27, 1.0)
		var iron_rim := Color(0.36, 0.33, 0.40, 1.0)
		var ink := Color(0.07, 0.06, 0.09, 1.0)

		for anchor in anchors:
			if not (anchor is Dictionary):
				continue
			var pos: Vector2 = anchor.get("pos", Vector2.ZERO)
			var inward: Vector2 = anchor.get("inward", Vector2.DOWN)
			var phase: float = float(anchor.get("phase", 0.0))
			var tangent := Vector2(-inward.y, inward.x)

			# 铁质火把壁架（深墨描边 + 哑光铁色填充 + 火把托碗）
			var base_a := pos - tangent * 7.0 - inward * 2.0
			var base_b := pos + tangent * 7.0 - inward * 2.0
			var tip := pos + inward * 10.0
			draw_line(base_a, base_b, ink, 5.5)
			draw_line(base_a, base_b, iron_fill, 3.0)
			draw_line(pos, tip, ink, 5.0)
			draw_line(pos, tip, iron_fill, 2.8)
			draw_circle(tip, 5.2, ink)
			draw_circle(tip, 3.6, iron_rim)

			# 摇曳的暖橙/暖黄火焰多边形
			var flicker := sin(t * 9.5 + phase) * 1.8 + cos(t * 5.1 + phase * 0.7) * 0.8
			var sway := cos(t * 6.8 + phase * 1.4) * 1.5
			var flame_base := tip + Vector2(0.0, -2.0)
			var outer_h := 12.5 + flicker
			var outer_poly := PackedVector2Array([
				flame_base + Vector2(-4.4, 1.0),
				flame_base + Vector2(-3.2 + sway * 0.4, -outer_h * 0.52),
				flame_base + Vector2(sway, -outer_h),
				flame_base + Vector2(3.2 + sway * 0.4, -outer_h * 0.52),
				flame_base + Vector2(4.4, 1.0),
			])
			var ink_poly := PackedVector2Array([
				flame_base + Vector2(-5.8, 2.2),
				flame_base + Vector2(-4.6 + sway * 0.4, -outer_h * 0.52),
				flame_base + Vector2(sway, -outer_h - 1.8),
				flame_base + Vector2(4.6 + sway * 0.4, -outer_h * 0.52),
				flame_base + Vector2(5.8, 2.2),
			])
			var inner_h := 7.2 + flicker * 0.65
			var inner_poly := PackedVector2Array([
				flame_base + Vector2(-2.2, 0.4),
				flame_base + Vector2(-1.6 + sway * 0.5, -inner_h * 0.5),
				flame_base + Vector2(sway * 0.75, -inner_h),
				flame_base + Vector2(1.6 + sway * 0.5, -inner_h * 0.5),
				flame_base + Vector2(2.2, 0.4),
			])
			draw_colored_polygon(ink_poly, ink)
			draw_colored_polygon(outer_poly, Color(0.95, 0.52, 0.16, 0.94))
			draw_colored_polygon(inner_poly, Color(1.0, 0.86, 0.42, 0.96))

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
var _shake_duration: float = 0.0
var _shake_phase: float = 0.0

var _grid_backdrop: ColorRect = null
var _grid_material: ShaderMaterial = null
var _pulse_strength: float = 0.0
var _tension_level: float = 0.0

var _current_wave_idx: int = 0
var _wave_timer: float = 0.0
var _all_waves_spawned: bool = false
var _room_cleared: bool = false
var _spawned_enemy_count: int = 0
var _floor_guide_labels: Array[Label] = []
var _guide_anim_time: float = 0.0
var _room1_loop_guided: bool = false
var _pending_entry_heal: float = 0.0

var _torch_glow_layer: TorchGlowLayer = null
var _ambient_dust_layer: AmbientDustLayer = null
var _torch_decor_layer: TorchDecorLayer = null
var _torch_anchors: Array[Dictionary] = []
var _ambient_dust: Array[Dictionary] = []
var _ambient_time: float = 0.0

var _active_popups: Array[DamagePopup] = []
var _popup_frame_id: int = -1
var _frame_dmg_popups: Dictionary = {}
var _frame_reaction_cells: Dictionary = {}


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
	_setup_grid_backdrop()
	_setup_object_pools()
	_build_walls_and_obstacles()
	_setup_ambient_atmosphere()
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
	EventBus.loop_triggered.connect(_on_loop_triggered)
	EventBus.pylon_charged.connect(_on_pylon_charged)
	EventBus.boss_spawned.connect(_on_boss_spawned)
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
		if camera != null:
			camera.offset = Vector2.ZERO
		return

	if _pulse_strength > 0.0:
		_pulse_strength = maxf(0.0, _pulse_strength - delta * 2.2)
		if _grid_material != null:
			_grid_material.set_shader_parameter("pulse_strength", _pulse_strength)

	if camera != null:
		if _shake_timer > 0.0:
			_shake_timer = maxf(0.0, _shake_timer - delta)
			_shake_phase += delta * 62.0
			var decay := clampf(_shake_timer / maxf(0.001, _shake_duration), 0.0, 1.0)
			var amp := _shake_intensity * decay * decay
			camera.offset = Vector2(
				(sin(_shake_phase * 1.13) * 0.65 + sin(_shake_phase * 2.47) * 0.35) * amp,
				(cos(_shake_phase * 1.37) * 0.65 + sin(_shake_phase * 2.91) * 0.35) * amp
			)
			if _shake_timer <= 0.0:
				_shake_intensity = 0.0
				_shake_duration = 0.0
				camera.offset = Vector2.ZERO
		else:
			camera.offset = Vector2.ZERO

	if room_config != null and room_config.show_floor_guide:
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
		object_pool.register_pool("damage_popup", popup_script, 24, self)

	if ResourceLoader.exists(GRASS_SEED_SCENE_PATH):
		object_pool.register_pool("grass_seed", GRASS_SEED_SCENE_PATH, 8, self)

	if ResourceLoader.exists(BOUNCING_FIREBALL_SCENE_PATH):
		object_pool.register_pool("bouncing_fireball", BOUNCING_FIREBALL_SCENE_PATH, 4, self)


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
	if write_idx < _active_popups.size():
		_active_popups.resize(write_idx)

	while _active_popups.size() >= MAX_ACTIVE_POPUPS:
		var oldest := _active_popups.pop_front() as DamagePopup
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
	if object_pool != null:
		var p := object_pool.acquire("damage_popup") as DamagePopup
		if p != null:
			return p
	var fallback := DamagePopup.new()
	add_child(fallback)
	return fallback


func _on_enemy_damaged(world_pos: Vector2, amount: float, is_lightning: bool, icd_applied: bool) -> void:
	_reset_popup_frame_cache_if_needed()
	var key: int = _make_damage_popup_key(world_pos, false, false)
	if _frame_dmg_popups.has(key):
		var existing := _frame_dmg_popups[key] as DamagePopup
		if (
			existing != null
			and is_instance_valid(existing)
			and not existing.is_queued_for_deletion()
			and existing.is_inside_tree()
			and existing.visible
			and not bool(existing.get_meta("_pool_is_pooled", false))
		):
			existing.add_coalesced_damage(amount, is_lightning, icd_applied)
			return

	var popup := _acquire_popup()
	if popup != null:
		popup.setup(world_pos, amount, is_lightning, icd_applied)
		_register_active_popup(popup)
		popup.set_meta("_frame_dmg_key", key)
		_frame_dmg_popups[key] = popup


func _on_reaction_triggered(world_pos: Vector2, reaction_id: String, display_name: String, color: Color, _target: Node) -> void:
	_reset_popup_frame_cache_if_needed()
	var cx: int = floori(world_pos.x / POPUP_COALESCE_CELL_SIZE)
	var cy: int = floori(world_pos.y / POPUP_COALESCE_CELL_SIZE)
	var r_key: String = "%d:%d:%s" % [cx, cy, reaction_id]
	if _frame_reaction_cells.has(r_key):
		return
	_frame_reaction_cells[r_key] = true

	var popup := _acquire_popup()
	if popup != null:
		popup.setup_reaction(world_pos, display_name, color)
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
			and existing.is_inside_tree()
			and existing.visible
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


func _on_camera_shake_requested(intensity: float, duration: float) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_timer = maxf(_shake_timer, duration)
	_shake_duration = maxf(_shake_duration, maxf(0.01, duration))


func _on_pause_toggled(paused: bool) -> void:
	if paused and camera != null:
		camera.offset = Vector2.ZERO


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
	if ResourceLoader.exists(GRID_SHADER_PATH):
		var shader := ResourceLoader.load(GRID_SHADER_PATH) as Shader
		if shader != null:
			_grid_material = ShaderMaterial.new()
			_grid_material.shader = shader
			_grid_backdrop.material = _grid_material

	add_child(_grid_backdrop)
	move_child(_grid_backdrop, 0)
	_pulse_strength = 0.0
	_tension_level = 0.0
	if _grid_material != null:
		_grid_material.set_shader_parameter("pulse_uv", Vector2(0.5, 0.5))
		_grid_material.set_shader_parameter("pulse_strength", 0.0)
		_grid_material.set_shader_parameter("tension_level", 0.0)


func _world_to_pulse_uv(world_pos: Vector2) -> Vector2:
	var hx := maxf(1.0, arena_half_size.x)
	var hy := maxf(1.0, arena_half_size.y)
	return Vector2(
		clampf((world_pos.x + hx) / (2.0 * hx), 0.0, 1.0),
		clampf((world_pos.y + hy) / (2.0 * hy), 0.0, 1.0)
	)


func _trigger_grid_pulse(world_pos: Vector2, strength: float = 1.0, new_tension: float = -1.0) -> void:
	_pulse_strength = clampf(strength, 0.0, 1.0)
	if new_tension >= 0.0:
		_tension_level = clampf(new_tension, 0.0, 1.0)
	if _grid_material != null:
		_grid_material.set_shader_parameter("pulse_uv", _world_to_pulse_uv(world_pos))
		_grid_material.set_shader_parameter("pulse_strength", _pulse_strength)
		if new_tension >= 0.0:
			_grid_material.set_shader_parameter("tension_level", _tension_level)


func _reset_visual_feedback() -> void:
	_shake_intensity = 0.0
	_shake_timer = 0.0
	_shake_duration = 0.0
	_pulse_strength = 0.0
	_tension_level = 0.0
	_ambient_time = 0.0
	if camera != null and is_instance_valid(camera):
		camera.offset = Vector2.ZERO
	if _grid_material != null:
		_grid_material.set_shader_parameter("pulse_strength", 0.0)
		_grid_material.set_shader_parameter("tension_level", 0.0)


func _setup_ambient_atmosphere() -> void:
	_torch_anchors.clear()
	_ambient_dust.clear()
	_ambient_time = 0.0

	if _torch_glow_layer != null and is_instance_valid(_torch_glow_layer):
		_torch_glow_layer.queue_free()
	if _ambient_dust_layer != null and is_instance_valid(_ambient_dust_layer):
		_ambient_dust_layer.queue_free()
	if _torch_decor_layer != null and is_instance_valid(_torch_decor_layer):
		_torch_decor_layer.queue_free()

	var hw := arena_half_size.x
	var hh := arena_half_size.y

	# 6 盏对称内墙火把（顶部双火把 x = ±hw*0.72 避开 ±320 传送门，左右墙各两盏）
	var anchor_defs: Array[Dictionary] = [
		{"pos": Vector2(-hw * 0.72, -hh + 4.0), "inward": Vector2.DOWN, "phase": 0.4},
		{"pos": Vector2(hw * 0.72, -hh + 4.0), "inward": Vector2.DOWN, "phase": 1.7},
		{"pos": Vector2(-hw + 4.0, -hh * 0.48), "inward": Vector2.RIGHT, "phase": 2.9},
		{"pos": Vector2(-hw + 4.0, hh * 0.48), "inward": Vector2.RIGHT, "phase": 4.1},
		{"pos": Vector2(hw - 4.0, -hh * 0.48), "inward": Vector2.LEFT, "phase": 5.3},
		{"pos": Vector2(hw - 4.0, hh * 0.48), "inward": Vector2.LEFT, "phase": 6.5},
	]
	for a_def in anchor_defs:
		_torch_anchors.append(a_def)

	# 固定容量预分配尘埃池（18 粒，无动态节点分配/GC）
	var min_x := -hw + 28.0
	var max_x := hw - 28.0
	var min_y := -hh + 28.0
	var max_y := hh - 28.0
	var cols := 6
	var rows := 3
	for i in range(AMBIENT_DUST_COUNT):
		var col_idx := i % cols
		var row_idx := int(i / cols) % rows
		var fx := (float(col_idx) + 0.5) / float(cols)
		var fy := (float(row_idx) + 0.5) / float(rows)
		var px := lerpf(min_x, max_x, fx) + sin(float(i) * 2.13) * 42.0
		var py := lerpf(min_y, max_y, fy) + cos(float(i) * 1.79) * 34.0
		px = clampf(px, min_x, max_x)
		py = clampf(py, min_y, max_y)
		var vx := sin(float(i) * 1.61 + 0.5) * 9.5
		var vy := -7.5 - fmod(float(i) * 1.9, 6.5)
		var sz := 2.0 + fmod(float(i) * 0.37, 1.5)
		var ph := float(i) * 0.85
		var alpha := 0.12 + fmod(float(i) * 0.023, 0.10)
		_ambient_dust.append({
			"pos": Vector2(px, py),
			"vel": Vector2(vx, vy),
			"size": sz,
			"phase": ph,
			"alpha": clampf(alpha, 0.12, 0.22),
		})

	_torch_glow_layer = TorchGlowLayer.new()
	_torch_glow_layer.name = "TorchGlowLayer"
	_torch_glow_layer.z_index = -5
	_torch_glow_layer.room = self
	add_child(_torch_glow_layer)

	_ambient_dust_layer = AmbientDustLayer.new()
	_ambient_dust_layer.name = "AmbientDustLayer"
	_ambient_dust_layer.z_index = -4
	_ambient_dust_layer.room = self
	add_child(_ambient_dust_layer)

	_torch_decor_layer = TorchDecorLayer.new()
	_torch_decor_layer.name = "TorchDecorLayer"
	_torch_decor_layer.z_index = 1
	_torch_decor_layer.room = self
	add_child(_torch_decor_layer)

	_torch_glow_layer.queue_redraw()
	_ambient_dust_layer.queue_redraw()
	_torch_decor_layer.queue_redraw()


func _update_ambient_atmosphere(delta: float) -> void:
	_ambient_time += delta
	var min_x := -arena_half_size.x + 28.0
	var max_x := arena_half_size.x - 28.0
	var min_y := -arena_half_size.y + 28.0
	var max_y := arena_half_size.y - 28.0

	for mote in _ambient_dust:
		var pos: Vector2 = mote["pos"]
		var vel: Vector2 = mote["vel"]
		var ph: float = float(mote["phase"])
		pos += vel * delta + Vector2(sin(_ambient_time * 0.9 + ph) * 6.0, cos(_ambient_time * 0.7 + ph * 1.3) * 4.0) * delta
		if pos.x < min_x:
			pos.x = max_x
		elif pos.x > max_x:
			pos.x = min_x
		if pos.y < min_y:
			pos.y = max_y
		elif pos.y > max_y:
			pos.y = min_y
		mote["pos"] = pos

	if _torch_glow_layer != null and is_instance_valid(_torch_glow_layer):
		_torch_glow_layer.queue_redraw()
	if _ambient_dust_layer != null and is_instance_valid(_ambient_dust_layer):
		_ambient_dust_layer.queue_redraw()
	if _torch_decor_layer != null and is_instance_valid(_torch_decor_layer):
		_torch_decor_layer.queue_redraw()


func get_ambient_stats() -> Dictionary:
	return {
		"torch_count": _torch_anchors.size(),
		"dust_count": _ambient_dust.size(),
		"torch_glow_z": _torch_glow_layer.z_index if (_torch_glow_layer != null and is_instance_valid(_torch_glow_layer)) else -5,
		"dust_z": _ambient_dust_layer.z_index if (_ambient_dust_layer != null and is_instance_valid(_ambient_dust_layer)) else -4,
		"torch_decor_z": _torch_decor_layer.z_index if (_torch_decor_layer != null and is_instance_valid(_torch_decor_layer)) else 1,
	}


func _flush_pending_entry_heal_popup() -> void:
	if _pending_entry_heal <= 0.01:
		return
	var heal_amt := int(round(_pending_entry_heal))
	_pending_entry_heal = 0.0
	var pos := player.global_position + Vector2(0.0, -34.0) if (player != null and is_instance_valid(player)) else Vector2(0.0, 186.0)
	var popup := _acquire_popup()
	if popup != null:
		popup.setup_reaction(pos, "+%d HP 回路修复" % heal_amt, Color(0.38, 0.92, 0.58, 1.0))
		_register_active_popup(popup)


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
		_trigger_grid_pulse((pylon as Node2D).global_position, 1.0)


func _on_boss_spawned(boss: Node, _display_name: String, _max_hp: float) -> void:
	var pos := (boss as Node2D).global_position if (boss is Node2D and is_instance_valid(boss)) else Vector2.ZERO
	_trigger_grid_pulse(pos, 1.0, 0.55)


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
	var popup := _acquire_popup()
	if popup != null:
		popup.setup_reaction(mid, "通道: " + display_name, col)
		_register_active_popup(popup)


func _on_rope_cut(world_pos: Vector2, overheat_duration: float) -> void:
	var popup := _acquire_popup()
	if popup != null:
		popup.setup_reaction(world_pos, "雷绳过热 %.1fs!" % overheat_duration, Color(1.0, 0.36, 0.62, 1.0))
		_register_active_popup(popup)


func _on_shield_broken(world_pos: Vector2, _enemy_node: Node, _source_tag: String) -> void:
	var popup := _acquire_popup()
	if popup != null:
		popup.setup_reaction(world_pos + Vector2(0.0, -18.0), "护盾击破!", Color(0.55, 0.92, 1.0, 1.0))
		_register_active_popup(popup)


func _draw() -> void:
	var hw := arena_half_size.x
	var hh := arena_half_size.y

	# 1. Room 1 地面动态引导虚线圆环与旋转引导点（粉笔羊皮纸质感）
	if room_config != null and room_config.show_floor_guide:
		var guide_r := 145.0
		var segments := 36
		var guide_col := Color(0.82, 0.76, 0.62, 0.30)
		for i in range(segments):
			if i % 2 == 1:
				continue
			var a1 := (TAU / float(segments)) * float(i)
			var a2 := (TAU / float(segments)) * float(i + 1)
			draw_arc(Vector2.ZERO, guide_r, a1, a2, 4, guide_col, 1.6)

		var pulse_angle := _guide_anim_time * 1.85
		var pulse_pos := Vector2(cos(pulse_angle), sin(pulse_angle)) * guide_r
		draw_circle(pulse_pos, 4.5, Color(0.92, 0.84, 0.64, 0.78))

	# 2. 2.5D 地牢石柱（投影 + 石柱主体 + 顶面斜角 + 顶部高光 + 深墨描边）
	for rect in _obstacle_rects:
		var shadow_rect := Rect2(rect.position + Vector2(4.0, 6.0), rect.size)
		draw_rect(shadow_rect, Color(0.03, 0.02, 0.04, 0.38), true)
		draw_rect(rect, Color(0.17, 0.15, 0.20, 1.0), true)
		var cap_h := minf(rect.size.y * 0.68, rect.size.y - 6.0)
		if cap_h > 4.0:
			var cap_rect := Rect2(rect.position + Vector2(2.0, 2.0), Vector2(rect.size.x - 4.0, cap_h))
			draw_rect(cap_rect, Color(0.25, 0.22, 0.29, 1.0), true)
			draw_line(
				rect.position + Vector2(2.0, 3.0),
				rect.position + Vector2(rect.size.x - 2.0, 3.0),
				Color(0.35, 0.31, 0.39, 1.0),
				2.0
			)
		draw_rect(rect, Color(0.07, 0.06, 0.09, 1.0), false, 2.2)

	# 3. 2.5D 地牢石墙围栏（内墙地面投影 + 外厚石墙 + 等距砖缝 + 顶墙亮沿）
	draw_rect(Rect2(Vector2(-hw, -hh), Vector2(hw * 2.0, 12.0)), Color(0.03, 0.02, 0.04, 0.34), true)
	var wall_t := 22.0
	var arena_rect := Rect2(Vector2(-hw, -hh), Vector2(hw * 2.0, hh * 2.0))
	var wall_col := Color(0.19, 0.17, 0.22, 1.0)
	var wall_top_col := Color(0.27, 0.24, 0.31, 1.0)
	var ink_col := Color(0.07, 0.06, 0.09, 1.0)
	var seam_col := Color(0.08, 0.07, 0.10, 0.65)
	# 上/下/左/右石墙块
	draw_rect(Rect2(Vector2(-hw - wall_t, -hh - wall_t), Vector2(hw * 2.0 + wall_t * 2.0, wall_t)), wall_top_col, true)
	draw_rect(Rect2(Vector2(-hw - wall_t, hh), Vector2(hw * 2.0 + wall_t * 2.0, wall_t)), wall_col, true)
	draw_rect(Rect2(Vector2(-hw - wall_t, -hh), Vector2(wall_t, hh * 2.0)), wall_col, true)
	draw_rect(Rect2(Vector2(hw, -hh), Vector2(wall_t, hh * 2.0)), wall_col, true)
	# 顶部石墙亮石沿线
	draw_line(Vector2(-hw - wall_t, -hh - wall_t + 1.5), Vector2(hw + wall_t, -hh - wall_t + 1.5), Color(0.35, 0.31, 0.39, 1.0), 2.0)
	# 等距 48px 石砖接缝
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
	draw_rect(arena_rect, ink_col, false, 3.0)
