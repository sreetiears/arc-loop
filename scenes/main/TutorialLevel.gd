extends Node2D
## 交互式教学关卡（6 步递进试炼）：复用地下城渲染/氛围/对象池/HUD 管线，零鼠标全流程引导核心「联结」机制。

const ENEMY_PROJECTILE_PATH: String = "res://scenes/enemies/EnemyProjectile.tscn"
const DAMAGE_POPUP_SCRIPT_PATH: String = "res://scenes/world/DamagePopup.gd"
const GRASS_SEED_SCENE_PATH: String = "res://scenes/world/GrassSeed.tscn"
const BOUNCING_FIREBALL_SCENE_PATH: String = "res://scenes/world/BouncingFireball.tscn"
const TEST_ENEMY_SCENE_PATH: String = "res://scenes/enemies/TestEnemy.tscn"
const PYLON_SCENE_PATH: String = "res://scenes/world/ElementalPylon.tscn"
const GRID_SHADER_PATH: String = "res://shaders/grid_bg.gdshader"

const DungeonAmbientAtmosphere := preload("res://scenes/main/dungeon/DungeonAmbientAtmosphere.gd")
const DungeonPopupManager := preload("res://scenes/main/dungeon/DungeonPopupManager.gd")
const DungeonArenaBuilder := preload("res://scenes/main/dungeon/DungeonArenaBuilder.gd")
const TutorialFloorGuide := preload("res://scenes/main/tutorial/TutorialFloorGuide.gd")
const TutorialOverlayScript := preload("res://scenes/ui/TutorialOverlay.gd")
const CameraDirectorScript := preload("res://scenes/main/CameraDirector.gd")

const TOTAL_STEPS: int = 6
const STEP_TRANSITION_DELAY: float = 0.95
const STEP5_TRANSITION_DELAY: float = 1.35
const DEFAULT_PULSE_COLOR := Color(0.78, 0.70, 0.54, 1.0)
const STEP_TITLES: Array[String] = [
	"雷绳持续电击",
	"冲刺与画圈落雷",
	"元素桩与月感电",
	"插桩与共鸣通道",
	"风场聚怪与扩散",
	"破盾与护线实战",
]

const STEP1_DUMMY_POS := Vector2(0.0, -40.0)
const STEP2_CENTER_POS := Vector2(0.0, -40.0)
const STEP3_PYRO_POS := Vector2(-210.0, -30.0)
const STEP3_HYDRO_POS := Vector2(210.0, -30.0)
const STEP4_WILD_POS := Vector2(-180.0, -40.0)
const STEP4_TARGET_POS := Vector2(180.0, -40.0)
const STEP5_PYRO_POS := Vector2(0.0, -140.0)
const STEP5_WIND_TARGET_POS := Vector2(0.0, -100.0)
const STEP6_CRYO_POS := Vector2(-220.0, -40.0)
const STEP6_PYRO_POS := Vector2(220.0, -40.0)

@onready var camera: Camera2D = $Camera2D
@onready var object_pool: ObjectPool = $ObjectPool
@onready var obstacles_layer: Node2D = $ObstaclesLayer
@onready var player: Player = $Player
@onready var left_portal: RoomPortal = $LeftPortal
@onready var right_portal: RoomPortal = $RightPortal
@onready var hud: HUD = $HUD
@onready var tutorial_overlay: CanvasLayer = $TutorialOverlay

var arena_half_size: Vector2 = Vector2(760.0, 430.0)
var _obstacle_rects: Array[Rect2] = []

var _camera_director := CameraDirectorScript.new()

var _grid_backdrop: ColorRect = null
var _grid_material: ShaderMaterial = null
var _pulse_strength: float = 0.0
var _tension_level: float = 0.0

# 供 DungeonAmbientAtmosphere 使用的字段
var _torch_glow_layer: Node2D = null
var _ambient_dust_layer: Node2D = null
var _torch_decor_layer: Node2D = null
var _torch_anchors: Array[Dictionary] = []
var _ambient_dust: Array[Dictionary] = []
var _ambient_time: float = 0.0

var _popup_mgr := DungeonPopupManager.new()

# 教学进度状态
var _current_step: int = 0
var _completed_steps: int = 0
var _step_completed: bool = false
var _tutorial_finished: bool = false
var _step_transition_timer: float = -1.0
var _guide_anim_time: float = 0.0
var _spawned_step6_enemies: bool = false
var _step3_respawn_cd: float = 0.0

# 单步目标计数
var _s1_rope_hits: int = 0
var _s2_dashed: bool = false
var _s2_looped: bool = false
var _s3_pylon_charges: int = 0
var _s4_pylon_placed: bool = false
var _s4_placed_pos: Vector2 = STEP4_TARGET_POS
var _s4_bridge_done: bool = false
var _s5_wind_cast: bool = false
var _s6_initial_count: int = 4

# 本步动态实体追踪（切步清理）
var _world_guide_labels: Array[Label] = []
var _step_entities: Array[Node] = []
var _step3_hydro_pylon: ElementalPylon = null
var _step3_hydro_label: Label = null
var _step4_target_label: Label = null
var _saved_pylon_cast_cooldown: float = -1.0


func _ready() -> void:
	GameManager.is_tutorial_mode = true
	GameManager.set_game_state(GameManager.GameState.PLAYING)

	if camera != null:
		camera.position = Vector2.ZERO
		camera.zoom = Vector2(0.82, 0.82)
		_camera_director.bind(camera, Vector2(0.82, 0.82), arena_half_size, false)

	if player != null:
		player.add_to_group("player")
		player.global_position = Vector2(0.0, 200.0)
		player.current_health = player.max_health
		EventBus.player_health_changed.emit(player.current_health, player.max_health)
		var init_caster := player.get_node_or_null("PylonCaster") as PylonCaster
		if init_caster != null:
			_saved_pylon_cast_cooldown = init_caster.cast_cooldown

	_setup_grid_backdrop()
	_setup_object_pools()
	DungeonArenaBuilder.build_walls_and_obstacles(obstacles_layer, arena_half_size, null, _obstacle_rects)
	DungeonAmbientAtmosphere.setup(self, arena_half_size)
	_setup_portals()
	_connect_signals()

	EventBus.room_loaded.emit(0, "新手教学试炼场", false, false)
	if hud != null:
		hud.set_wave_info(1, TOTAL_STEPS)
		hud.set_tutorial_hint("")

	_enter_step(0)
	queue_redraw()


func _exit_tree() -> void:
	_clear_step_entities()
	_popup_mgr.clear()
	_reset_visual_feedback()
	_restore_player_defaults()


func _process(delta: float) -> void:
	if GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING:
		_camera_director.on_paused()
		return

	_guide_anim_time += delta
	_update_grid_pulse(delta)
	_update_camera_shake(delta)
	DungeonAmbientAtmosphere.update(self, arena_half_size, delta)
	_enforce_safety_net()

	if _step_transition_timer > 0.0:
		_step_transition_timer -= delta
		if _step_transition_timer <= 0.0:
			_step_transition_timer = -1.0
			if _current_step + 1 < TOTAL_STEPS:
				_enter_step(_current_step + 1)
			else:
				_finish_tutorial()

	# Step 3 若小怪被清光，自动补刷 2 只追逐者方便演示月感电
	if _current_step == 2 and not _step_completed and not _tutorial_finished:
		_step3_respawn_cd = maxf(0.0, _step3_respawn_cd - delta)
		if _step3_respawn_cd <= 0.0 and _count_alive_enemies() == 0:
			_spawn_pooled_enemy("swarmer", Vector2(140.0, -130.0))
			_spawn_pooled_enemy("swarmer", Vector2(260.0, -130.0))
			_step3_respawn_cd = 1.6
		if _step3_hydro_label != null and is_instance_valid(_step3_hydro_label) and _step3_hydro_pylon != null and is_instance_valid(_step3_hydro_pylon):
			if _step3_hydro_pylon.is_on_cooldown():
				_step3_hydro_label.text = "月感电·雷暴云已召唤!"
			else:
				var need := maxi(0, _step3_hydro_pylon.get_effective_max_charges() - _step3_hydro_pylon.charges)
				_step3_hydro_label.text = "水桩 %d/4 · 再电 %d 次召唤月感电!" % [_step3_hydro_pylon.charges, need]

	# Step 6 实时检查剩余敌人数量并完成教学
	if _current_step == 5 and _spawned_step6_enemies and not _step_completed and not _tutorial_finished:
		var alive := _count_alive_enemies()
		if tutorial_overlay != null:
			var defeated := clampi(_s6_initial_count - alive, 0, _s6_initial_count)
			tutorial_overlay.update_progress("击败 %d / %d" % [defeated, _s6_initial_count])
		if alive == 0:
			_complete_current_step("✓ 实战演练通过！你已掌握全部核心联结机制")

	queue_redraw()


func _draw() -> void:
	DungeonArenaBuilder.draw_arena(self, arena_half_size, _obstacle_rects, false, _guide_anim_time)
	var state := {
		"tutorial_finished": _tutorial_finished,
		"player_pos": player.global_position if (player != null and is_instance_valid(player)) else Vector2(0.0, 200.0),
		"dummy_pos": STEP1_DUMMY_POS,
		"center_pos": STEP2_CENTER_POS,
		"pyro_pos": STEP3_PYRO_POS if _current_step == 2 else STEP6_PYRO_POS,
		"hydro_pos": STEP3_HYDRO_POS,
		"wild_pylon_pos": STEP4_WILD_POS,
		"target_place_pos": STEP4_TARGET_POS,
		"placed_pylon_pos": _s4_placed_pos,
		"pylon_placed": _s4_pylon_placed,
		"wind_target_pos": STEP5_WIND_TARGET_POS,
		"cryo_pos": STEP6_CRYO_POS,
		"left_portal_pos": left_portal.global_position if left_portal != null else Vector2(-260.0, -340.0),
		"right_portal_pos": right_portal.global_position if right_portal != null else Vector2(260.0, -340.0),
	}
	TutorialFloorGuide.draw_step_guide(self, _current_step, _guide_anim_time, state)


# ------------------------------------------------------------------------------
# 对外只读接口（供自动化测试检验）
# ------------------------------------------------------------------------------
func get_current_step_index() -> int:
	return _current_step


func is_tutorial_finished() -> bool:
	return _tutorial_finished


func get_step_count() -> int:
	return TOTAL_STEPS


# ------------------------------------------------------------------------------
# 初始化与信号连接
# ------------------------------------------------------------------------------
func _connect_signals() -> void:
	EventBus.rope_tick_hit.connect(_on_rope_tick_hit)
	EventBus.player_dashed.connect(_on_player_dashed)
	EventBus.loop_triggered.connect(_on_loop_triggered)
	EventBus.pylon_charged.connect(_on_pylon_charged)
	EventBus.pylon_cast.connect(_on_pylon_cast)
	EventBus.bridge_created.connect(_on_bridge_created)
	EventBus.wind_cast.connect(_on_wind_cast)
	EventBus.reaction_triggered.connect(_on_reaction_triggered)
	EventBus.enemy_damaged.connect(_on_enemy_damaged)
	EventBus.lunar_bolt_struck.connect(_on_lunar_bolt_struck)
	EventBus.shock_overcapped.connect(_on_shock_overcapped)
	EventBus.phase_overload_triggered.connect(_on_phase_overload_triggered)
	EventBus.camera_shake_requested.connect(_on_camera_shake_requested)
	EventBus.impact_hitstop_triggered.connect(_on_impact_hitstop_triggered)
	EventBus.cinematic_closeup_started.connect(_on_cinematic_closeup_started)
	EventBus.debug_skip_requested.connect(_on_debug_skip_requested)
	EventBus.rope_cut.connect(_on_rope_cut)
	EventBus.shield_broken.connect(_on_shield_broken)
	EventBus.pause_toggled.connect(_on_pause_toggled)
	EventBus.player_died.connect(_on_player_died)


func _setup_object_pools() -> void:
	if object_pool == null:
		return
	for enemy_id in ["swarmer", "charger", "cutter", "tank"]:
		var path := str(GameManager.ENEMY_SCENE_PATHS.get(enemy_id, ""))
		if not path.is_empty() and ResourceLoader.exists(path):
			object_pool.register_pool(enemy_id, path, 4, self)
	if ResourceLoader.exists(ENEMY_PROJECTILE_PATH):
		object_pool.register_pool("enemy_projectile", ENEMY_PROJECTILE_PATH, 12, self)
	if ResourceLoader.exists(DAMAGE_POPUP_SCRIPT_PATH):
		object_pool.register_pool("damage_popup", ResourceLoader.load(DAMAGE_POPUP_SCRIPT_PATH), 24, self)
	if ResourceLoader.exists(GRASS_SEED_SCENE_PATH):
		object_pool.register_pool("grass_seed", GRASS_SEED_SCENE_PATH, 8, self)
	if ResourceLoader.exists(BOUNCING_FIREBALL_SCENE_PATH):
		object_pool.register_pool("bouncing_fireball", BOUNCING_FIREBALL_SCENE_PATH, 4, self)


func _setup_portals() -> void:
	if left_portal != null:
		left_portal.setup("tutorial_start_run", Vector2(-370.0, -328.0))
		left_portal.set_custom_labels("正式冒险 · Room 1", "步入开启正式挑战", "完成教学后开启")
		left_portal.visible = false
		if not left_portal.portal_entered.is_connected(_on_portal_entered):
			left_portal.portal_entered.connect(_on_portal_entered)

	if right_portal != null:
		right_portal.setup("tutorial_title", Vector2(370.0, -328.0))
		right_portal.set_custom_labels("返回主菜单", "步入回到标题页", "完成教学后开启")
		right_portal.visible = false
		if not right_portal.portal_entered.is_connected(_on_portal_entered):
			right_portal.portal_entered.connect(_on_portal_entered)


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
		_grid_material.set_shader_parameter("pulse_color", DEFAULT_PULSE_COLOR)


# ------------------------------------------------------------------------------
# 6 步教学流程调度
# ------------------------------------------------------------------------------
func _enter_step(step_idx: int) -> void:
	_clear_step_entities()
	_current_step = clampi(step_idx, 0, TOTAL_STEPS - 1)
	_step_completed = false
	_step_transition_timer = -1.0
	_spawned_step6_enemies = false
	_step3_hydro_pylon = null
	_step3_hydro_label = null
	_step4_target_label = null
	_step3_respawn_cd = 0.0

	if hud != null:
		hud.set_wave_info(_current_step + 1, TOTAL_STEPS)

	if player != null and is_instance_valid(player):
		player.global_position = Vector2(0.0, 200.0)
		player.velocity = Vector2.ZERO
		var rope := player.get_node_or_null("ArcRopeSystem") as ArcRopeSystem
		if rope != null:
			rope.clear_rope()
		var wind := player.get_node_or_null("WindSkillSystem") as WindSkillSystem
		if wind != null and wind.has_method("_cancel_aim_and_restore"):
			wind.call("_cancel_aim_and_restore")

	match _current_step:
		0:
			_setup_step_1_rope_tick()
		1:
			_setup_step_2_dash_and_loop()
		2:
			_setup_step_3_pylons_and_lunar()
		3:
			_setup_step_4_cast_pylon_and_bridge()
		4:
			_setup_step_5_wind_skill()
		5:
			_setup_step_6_combat_trial()

	if _current_step > 0 and player != null and is_instance_valid(player):
		_trigger_grid_pulse(player.global_position, 0.55)

	queue_redraw()


func _setup_step_1_rope_tick() -> void:
	_s1_rope_hits = 0
	var dummy := _spawn_dummy(STEP1_DUMMY_POS)
	if dummy != null:
		_add_world_label("教学木桩 · 拖线靠近电击", STEP1_DUMMY_POS + Vector2(0.0, -76.0), Color(0.92, 0.82, 0.56, 0.92))
	if tutorial_overlay != null:
		var move_k := GameManager.get_movement_key_label()
		var rope_k := GameManager.get_action_keys_joined("rope_hold", true, 2)
		var toggle_k := GameManager.get_action_key_label("toggle_rope_mode", true)
		tutorial_overlay.set_step_data(
			0, TOTAL_STEPS,
			STEP_TITLES[0],
			"按住 [%s] 拖出雷绳，靠近木桩电击叠层降抗。" % rope_k,
			"电击 0 / 3",
			[[move_k, "移动"], [rope_k, "拖线"], [toggle_k, "切常驻"]],
			STEP_TITLES, _completed_steps
		)


func _setup_step_2_dash_and_loop() -> void:
	_s2_dashed = false
	_s2_looped = false
	_spawn_dummy(STEP2_CENTER_POS)
	_spawn_pooled_enemy("swarmer", STEP2_CENTER_POS + Vector2(-78.0, -25.0))
	_spawn_pooled_enemy("swarmer", STEP2_CENTER_POS + Vector2(78.0, -25.0))
	_spawn_pooled_enemy("swarmer", STEP2_CENTER_POS + Vector2(0.0, -78.0))
	_add_world_label("沿虚线绕圈自动落雷", STEP2_CENTER_POS + Vector2(0.0, -172.0), Color(0.92, 0.82, 0.56, 0.92))
	if tutorial_overlay != null:
		var dash_k := GameManager.get_action_keys_joined("dash", true, 2)
		var rope_k := GameManager.get_action_keys_joined("rope_hold", true, 2)
		tutorial_overlay.set_step_data(
			1, TOTAL_STEPS,
			STEP_TITLES[1],
			"按 [%s] 冲刺，再沿虚线画圈围怪自动降下天雷。" % dash_k,
			"冲刺 ○  |  落雷 ○",
			[[dash_k, "冲刺"], [rope_k, "画圈落雷"]],
			STEP_TITLES, _completed_steps
		)


func _setup_step_3_pylons_and_lunar() -> void:
	_s3_pylon_charges = 0
	var pyro := _spawn_pylon(STEP3_PYRO_POS, ElementalComponent.Element.PYRO, true)
	if pyro != null:
		pyro.reset_cooldown = 2.5
	_add_world_label("火桩 · 超载", STEP3_PYRO_POS + Vector2(0.0, -56.0), ElementalComponent.get_element_color(ElementalComponent.Element.PYRO))

	var hydro := _spawn_pylon(STEP3_HYDRO_POS, ElementalComponent.Element.HYDRO, true)
	if hydro != null:
		hydro.reset_cooldown = 2.5
		# 静默预充能至 2/4，不触发 EventBus.pylon_charged，避免提前完成本步
		hydro.charges = 2
		if hydro.has_method("_update_core_glow_sprite"):
			hydro.call("_update_core_glow_sprite")
		hydro.queue_redraw()
		_step3_hydro_pylon = hydro
	_step3_hydro_label = _add_world_label(
		"水桩 2/4 · 再电 2 次召唤月感电!",
		STEP3_HYDRO_POS + Vector2(0.0, -56.0),
		ElementalComponent.get_element_color(ElementalComponent.Element.HYDRO)
	)

	_spawn_pooled_enemy("swarmer", Vector2(150.0, -110.0))
	_spawn_pooled_enemy("swarmer", Vector2(270.0, -110.0))
	_spawn_pooled_enemy("swarmer", Vector2(-170.0, -110.0))

	if tutorial_overlay != null:
		var rope_k := GameManager.get_action_keys_joined("rope_hold", true, 2)
		tutorial_overlay.set_step_data(
			2, TOTAL_STEPS,
			STEP_TITLES[2],
			"拖雷绳碰右侧水桩 2 次，召唤「月感电·雷暴云」。",
			"充能 0 / 2",
			[[rope_k, "拖线充能"]],
			STEP_TITLES, _completed_steps
		)


func _setup_step_4_cast_pylon_and_bridge() -> void:
	_s4_pylon_placed = false
	_s4_bridge_done = false
	_s4_placed_pos = STEP4_TARGET_POS

	var hydro := _spawn_pylon(STEP4_WILD_POS, ElementalComponent.Element.HYDRO, true)
	if hydro != null:
		hydro.reset_cooldown = 3.0
	_add_world_label("野生水桩", STEP4_WILD_POS + Vector2(0.0, -56.0), ElementalComponent.get_element_color(ElementalComponent.Element.HYDRO))
	var pylon_pri := GameManager.get_action_key_label("cast_pylon", true)
	_step4_target_label = _add_world_label("在此按 %s 插草桩" % pylon_pri, STEP4_TARGET_POS + Vector2(0.0, -56.0), ElementalComponent.get_element_color(ElementalComponent.Element.DENDRO))
	_spawn_dummy(Vector2(0.0, 62.0))

	if player != null and is_instance_valid(player):
		var caster := player.get_node_or_null("PylonCaster") as PylonCaster
		if caster != null:
			if _saved_pylon_cast_cooldown < 0.0:
				_saved_pylon_cast_cooldown = caster.cast_cooldown
			caster.cast_cooldown = 1.2
			caster.cooldown_timer = 0.0
			caster.select_element_index(3) # DENDRO，与野生水桩组成「超绽放流水线」

	if tutorial_overlay != null:
		var pylon_k := GameManager.get_action_keys_joined("cast_pylon", true, 2)
		var elem_k := "%s/%s-%s" % [
			GameManager.get_action_key_label("cycle_element", true),
			GameManager.get_action_key_label("select_element_pyro", true),
			GameManager.get_action_key_label("select_element_dendro", true),
		]
		var rope_k := GameManager.get_action_keys_joined("rope_hold", true, 2)
		tutorial_overlay.set_step_data(
			3, TOTAL_STEPS,
			STEP_TITLES[3],
			"在右侧菱形处按 [%s] 插草桩，再用雷绳连过双桩。" % pylon_k,
			"插桩 ○  |  通道 ○",
			[[pylon_k, "插桩"], [elem_k, "切元素"], [rope_k, "连过双桩"]],
			STEP_TITLES, _completed_steps
		)


func _setup_step_5_wind_skill() -> void:
	_s5_wind_cast = false
	_spawn_pylon(STEP5_PYRO_POS, ElementalComponent.Element.PYRO, true)
	_add_world_label("火桩 · 风扩散染色", STEP5_PYRO_POS + Vector2(0.0, -54.0), ElementalComponent.get_element_color(ElementalComponent.Element.PYRO))

	_spawn_pooled_enemy("swarmer", Vector2(-80.0, -75.0))
	_spawn_pooled_enemy("swarmer", Vector2(80.0, -75.0))
	_spawn_pooled_enemy("swarmer", Vector2(-45.0, 0.0))
	_spawn_pooled_enemy("swarmer", Vector2(45.0, 0.0))

	if player != null and is_instance_valid(player):
		var wind := player.get_node_or_null("WindSkillSystem") as WindSkillSystem
		if wind != null:
			wind.charges = wind.get_max_charges()
			wind.cooldown_timer = 0.0

	if tutorial_overlay != null:
		var wind_k := GameManager.get_action_keys_joined("wind_skill", true, 2)
		var move_k := GameManager.get_movement_key_label()
		tutorial_overlay.set_step_data(
			4, TOTAL_STEPS,
			STEP_TITLES[4],
			"朝敌群按 [%s] 瞬发风场聚怪（长按可慢放调角）。" % wind_k,
			"风场 0 / 1",
			[[wind_k, "瞬发 / 长按瞄准"], [move_k, "调角"]],
			STEP_TITLES, _completed_steps
		)


func _setup_step_6_combat_trial() -> void:
	_restore_player_defaults()
	if player != null and is_instance_valid(player):
		player.current_health = player.max_health
		EventBus.player_health_changed.emit(player.current_health, player.max_health)

	_spawn_pylon(STEP6_CRYO_POS, ElementalComponent.Element.CRYO, true)
	_spawn_pylon(STEP6_PYRO_POS, ElementalComponent.Element.PYRO, true)
	_add_world_label("冰桩 · 超导破黄盾", STEP6_CRYO_POS + Vector2(0.0, -56.0), ElementalComponent.get_element_color(ElementalComponent.Element.CRYO))
	_add_world_label("火桩 · 超载击退", STEP6_PYRO_POS + Vector2(0.0, -56.0), ElementalComponent.get_element_color(ElementalComponent.Element.PYRO))

	_spawn_pooled_enemy("tank", Vector2(0.0, -115.0))
	_spawn_pooled_enemy("cutter", Vector2(-245.0, -125.0))
	_spawn_pooled_enemy("swarmer", Vector2(235.0, -125.0))
	_spawn_pooled_enemy("swarmer", Vector2(105.0, -145.0))
	_s6_initial_count = 4
	_spawned_step6_enemies = true

	if tutorial_overlay != null:
		var rope_k := GameManager.get_action_keys_joined("rope_hold", true, 2)
		var pylon_k := GameManager.get_action_keys_joined("cast_pylon", true, 2)
		var wind_k := GameManager.get_action_keys_joined("wind_skill", true, 2)
		tutorial_overlay.set_step_data(
			5, TOTAL_STEPS,
			STEP_TITLES[5],
			"击败小队！用冰桩超导、超载或完美落雷击破黄盾。",
			"击败 0 / 4",
			[[rope_k, "落雷"], [pylon_k, "补桩"], [wind_k, "风场"]],
			STEP_TITLES, _completed_steps
		)


func _complete_current_step(toast_text: String, delay_override: float = -1.0) -> void:
	if _step_completed or _tutorial_finished:
		return
	_step_completed = true
	_completed_steps = maxi(_completed_steps, _current_step + 1)
	_play_sfx("portal_unlock", 1.15)
	if tutorial_overlay != null:
		tutorial_overlay.show_step_cleared(toast_text)
	_step_transition_timer = delay_override if delay_override > 0.0 else STEP_TRANSITION_DELAY


func _finish_tutorial() -> void:
	if _tutorial_finished:
		return
	_tutorial_finished = true
	_completed_steps = TOTAL_STEPS
	_step_completed = true
	_step_transition_timer = -1.0
	_restore_player_defaults()
	_clear_step_entities()
	_play_sfx("victory")

	if tutorial_overlay != null:
		tutorial_overlay.show_tutorial_completed(STEP_TITLES)
	if left_portal != null:
		left_portal.visible = true
		left_portal.unlock()
	if right_portal != null:
		right_portal.visible = true
		right_portal.unlock()
	if player != null and is_instance_valid(player):
		_trigger_grid_pulse(player.global_position, 1.0)
	queue_redraw()


# ------------------------------------------------------------------------------
# EventBus 回调（任务进度监听与反馈）
# ------------------------------------------------------------------------------
func _on_rope_tick_hit(_world_pos: Vector2, _hit_count: int) -> void:
	if _current_step != 0 or _step_completed or _tutorial_finished:
		return
	_s1_rope_hits = mini(3, _s1_rope_hits + 1)
	if tutorial_overlay != null:
		tutorial_overlay.update_progress("电击 %d / 3" % _s1_rope_hits)
	if _s1_rope_hits >= 3:
		_complete_current_step("✓ 掌握雷绳持续电击！下一步：冲刺与画圈落雷")


func _on_player_dashed(_world_pos: Vector2, _dir: Vector2) -> void:
	if _current_step != 1 or _step_completed or _tutorial_finished:
		return
	_s2_dashed = true
	_refresh_step2_progress()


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

	if _current_step != 1 or _step_completed or _tutorial_finished:
		return
	_s2_looped = true
	_refresh_step2_progress()


func _refresh_step2_progress() -> void:
	if tutorial_overlay != null:
		var d_mark := "✓" if _s2_dashed else "○"
		var l_mark := "✓" if _s2_looped else "○"
		tutorial_overlay.update_progress("冲刺 %s  |  画圈落雷 %s" % [d_mark, l_mark])
	if _s2_dashed and _s2_looped:
		_complete_current_step("✓ 掌握冲刺与画圈落雷！下一步：元素桩与月感电")


func _on_pylon_charged(pylon: Node, _charges: int, _max_charges: int, is_ultimate: bool) -> void:
	if is_ultimate and pylon is Node2D and is_instance_valid(pylon):
		var elem_col := ElementalComponent.get_element_color(int(pylon.get("element"))) if ("element" in pylon) else DEFAULT_PULSE_COLOR
		_trigger_grid_pulse((pylon as Node2D).global_position, 1.0, -1.0, elem_col)

	if _current_step != 2 or _step_completed or _tutorial_finished:
		return
	if pylon != null and pylon != _step3_hydro_pylon:
		if tutorial_overlay != null:
			tutorial_overlay.update_progress(
				"充能 %d / 2" % _s3_pylon_charges,
				"请电击右侧蓝色水桩召唤「月感电·雷暴云」！"
			)
		return
	_s3_pylon_charges = mini(2, _s3_pylon_charges + 1)
	if tutorial_overlay != null:
		tutorial_overlay.update_progress("充能 %d / 2" % _s3_pylon_charges)
	if _s3_pylon_charges >= 2:
		_complete_current_step("✓ 元素桩充能成功！下一步：Q 插桩与共鸣通道")


func _on_pylon_cast(pylon: Node, _element: int, _active_count: int, _max_count: int) -> void:
	if _current_step != 3 or _step_completed or _tutorial_finished:
		return
	_s4_pylon_placed = true
	if _step4_target_label != null and is_instance_valid(_step4_target_label):
		_step4_target_label.visible = false
	if pylon is Node2D and is_instance_valid(pylon):
		_s4_placed_pos = (pylon as Node2D).global_position
	_refresh_step4_progress()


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

	if _current_step != 3 or _step_completed or _tutorial_finished:
		return
	_s4_bridge_done = true
	_refresh_step4_progress()


func _refresh_step4_progress() -> void:
	if tutorial_overlay != null:
		var p_mark := "✓" if _s4_pylon_placed else "○"
		var b_mark := "✓" if _s4_bridge_done else "○"
		var instr := "按住 [Space/J] 依次连过两根桩，激活「超绽放流水线」！" if (_s4_pylon_placed and not _s4_bridge_done) else ""
		tutorial_overlay.update_progress("插桩 %s  |  通道 %s" % [p_mark, b_mark], instr)
	if _s4_bridge_done:
		_complete_current_step("✓ 共鸣通道已建立！下一步：风场聚怪与扩散")


func _on_wind_cast(_origin: Vector2, _dir: Vector2, _infused_element: int) -> void:
	if _current_step != 4 or _step_completed or _tutorial_finished:
		return
	_s5_wind_cast = true
	if tutorial_overlay != null:
		tutorial_overlay.update_progress("风场 1 / 1 ✓")
	_complete_current_step("✓ 风场释放成功！最终演练：破盾与护线", STEP5_TRANSITION_DELAY)


func _on_debug_skip_requested() -> void:
	if GameManager != null and GameManager.is_paused:
		if GameManager.current_state == GameManager.GameState.PAUSED or GameManager.current_state == GameManager.GameState.PLAYING:
			GameManager.toggle_pause()
		else:
			GameManager.is_paused = false
			var pause_tree := get_tree()
			if pause_tree != null:
				pause_tree.paused = false
			GameManager.set_game_state(GameManager.GameState.PLAYING)
			EventBus.pause_toggled.emit(false)
	if _tutorial_finished:
		return
	if _step_transition_timer > 0.0:
		_step_transition_timer = -1.0
		if _current_step + 1 < TOTAL_STEPS:
			_enter_step(_current_step + 1)
		else:
			_finish_tutorial()
		return
	_completed_steps = maxi(_completed_steps, _current_step + 1)
	if _current_step + 1 < TOTAL_STEPS:
		_enter_step(_current_step + 1)
	else:
		_finish_tutorial()


func _on_portal_entered(portal_type: String) -> void:
	if portal_type == "tutorial_start_run":
		GameManager.start_new_run(1, false)
	elif portal_type == "tutorial_title":
		GameManager.return_to_title()


func _on_enemy_damaged(world_pos: Vector2, amount: float, is_lightning: bool, icd_applied: bool) -> void:
	_popup_mgr.on_enemy_damaged(self, world_pos, amount, is_lightning, icd_applied)


func _on_reaction_triggered(world_pos: Vector2, reaction_id: String, display_name: String, color: Color, _target: Node) -> void:
	_popup_mgr.on_reaction_triggered(self, world_pos, reaction_id, display_name, color)


func _on_lunar_bolt_struck(world_pos: Vector2, damage: float, is_crit: bool) -> void:
	_popup_mgr.on_lunar_bolt_struck(self, world_pos, damage, is_crit)


func _on_shock_overcapped(world_pos: Vector2, _enemy_node: Node) -> void:
	_popup_mgr.spawn_text_popup(self, world_pos + Vector2(0.0, -16.0), "感抗击穿!", Color(1.0, 0.84, 0.38, 1.0), true)


func _on_phase_overload_triggered(world_pos: Vector2, _dir: Vector2) -> void:
	_popup_mgr.spawn_text_popup(self, world_pos + Vector2(0.0, -24.0), "相位过载!", Color(0.55, 0.95, 1.0, 1.0), false)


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


func _on_rope_cut(world_pos: Vector2, overheat_duration: float) -> void:
	_popup_mgr.spawn_text_popup(self, world_pos, "雷绳过热 %.1fs!" % overheat_duration, Color(1.0, 0.36, 0.62, 1.0))


func _on_shield_broken(world_pos: Vector2, _enemy_node: Node, _source_tag: String) -> void:
	_popup_mgr.spawn_text_popup(self, world_pos + Vector2(0.0, -18.0), "护盾击破!", Color(0.55, 0.92, 1.0, 1.0))


func _on_player_died() -> void:
	if player == null or not is_instance_valid(player):
		return
	player._is_dead = false
	player.current_health = player.max_health
	player._hit_invuln_timer = 1.0
	EventBus.player_health_changed.emit(player.current_health, player.max_health)
	_popup_mgr.spawn_text_popup(self, player.global_position + Vector2(0.0, -36.0), "教学护盾已重置生命", Color(0.42, 0.94, 0.64, 1.0))


func _enforce_safety_net() -> void:
	if player == null or not is_instance_valid(player) or player._is_dead:
		return
	if player.current_health < 40.0:
		player.current_health = player.max_health
		EventBus.player_health_changed.emit(player.current_health, player.max_health)
		_popup_mgr.spawn_text_popup(self, player.global_position + Vector2(0.0, -36.0), "教学护盾：生命已恢复", Color(0.42, 0.94, 0.64, 1.0))


# ------------------------------------------------------------------------------
# 实体生成与清理
# ------------------------------------------------------------------------------
func _spawn_dummy(pos: Vector2) -> TestEnemy:
	if not ResourceLoader.exists(TEST_ENEMY_SCENE_PATH):
		return null
	var packed := load(TEST_ENEMY_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	var dummy := packed.instantiate() as TestEnemy
	if dummy == null:
		return null
	dummy.is_dummy = true
	dummy.global_position = pos
	add_child(dummy)
	_step_entities.append(dummy)
	return dummy


func _spawn_pylon(pos: Vector2, elem: int, is_wild: bool) -> ElementalPylon:
	var pylon: ElementalPylon = null
	if ResourceLoader.exists(PYLON_SCENE_PATH):
		var packed := load(PYLON_SCENE_PATH) as PackedScene
		if packed != null:
			pylon = packed.instantiate() as ElementalPylon
	if pylon == null:
		pylon = ElementalPylon.new()
	add_child(pylon)
	pylon.global_position = pos
	pylon.setup(elem, is_wild)
	_step_entities.append(pylon)
	return pylon


func _spawn_pooled_enemy(enemy_id: String, pos: Vector2) -> Node:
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
	var vfx_mgr := get_node_or_null("/root/VFXManager")
	if vfx_mgr != null and vfx_mgr.has_method("spawn_summon_ring"):
		var ring_radius := 34.0
		if enemy.has_method("get_hit_radius"):
			ring_radius = clampf(float(enemy.call("get_hit_radius")) * 1.75, 28.0, 96.0)
		vfx_mgr.call("spawn_summon_ring", pos, ring_radius)
	if enemy.has_method("play_spawn_bounce"):
		enemy.call("play_spawn_bounce")
	return enemy


func _add_world_label(text: String, world_pos: Vector2, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.position = world_pos - Vector2(140.0, 12.0)
	lbl.size = Vector2(280.0, 26.0)
	lbl.z_index = 2
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.06, 0.95))
	lbl.add_theme_constant_override("outline_size", 3)
	add_child(lbl)
	_world_guide_labels.append(lbl)
	return lbl


func _clear_step_entities() -> void:
	_popup_mgr.clear()
	if object_pool != null:
		for key in ["swarmer", "charger", "cutter", "tank", "enemy_projectile", "damage_popup", "grass_seed", "bouncing_fireball"]:
			object_pool.release_all(key)

	for lbl in _world_guide_labels:
		if lbl != null and is_instance_valid(lbl):
			lbl.queue_free()
	_world_guide_labels.clear()

	for ent in _step_entities:
		if ent != null and is_instance_valid(ent) and not ent.is_queued_for_deletion():
			ent.queue_free()
	_step_entities.clear()

	for ch in get_children():
		if ch == null or not is_instance_valid(ch) or ch.is_queued_for_deletion():
			continue
		if ch is TestEnemy or ch is ElementalPylon or ch is PylonBridge or ch is WindField or ch is ElementalHazardZone or ch is LunarStormCloud or ch is LightningZone:
			ch.queue_free()

	if player != null and is_instance_valid(player):
		var caster := player.get_node_or_null("PylonCaster") as PylonCaster
		if caster != null:
			caster.placed_pylons.clear()
		var rope := player.get_node_or_null("ArcRopeSystem") as ArcRopeSystem
		if rope != null:
			rope.clear_rope()
		var wind := player.get_node_or_null("WindSkillSystem") as WindSkillSystem
		if wind != null and wind.has_method("_cancel_aim_and_restore"):
			wind.call("_cancel_aim_and_restore")

	PylonLinkManager.prune_invalid_bridges()


func _restore_player_defaults() -> void:
	if player != null and is_instance_valid(player):
		var caster := player.get_node_or_null("PylonCaster") as PylonCaster
		if caster != null and _saved_pylon_cast_cooldown > 0.0:
			caster.cast_cooldown = _saved_pylon_cast_cooldown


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


# ------------------------------------------------------------------------------
# 视觉辅助（网格脉冲、震屏与音效）
# ------------------------------------------------------------------------------
func _update_grid_pulse(delta: float) -> void:
	if _pulse_strength > 0.0:
		_pulse_strength = maxf(0.0, _pulse_strength - delta * 2.2)
		if _grid_material != null:
			_grid_material.set_shader_parameter("pulse_strength", _pulse_strength)


func _update_camera_shake(delta: float) -> void:
	var has_p := player != null and is_instance_valid(player)
	var p_pos := player.global_position if has_p else Vector2.ZERO
	_camera_director.update(delta, p_pos, has_p)


func _trigger_grid_pulse(world_pos: Vector2, strength: float = 1.0, new_tension: float = -1.0, pulse_col: Color = Color(-1, -1, -1, -1)) -> void:
	_pulse_strength = clampf(strength, 0.0, 1.0)
	if new_tension >= 0.0:
		_tension_level = clampf(new_tension, 0.0, 1.0)
	if _grid_material != null:
		var hx := maxf(1.0, arena_half_size.x)
		var hy := maxf(1.0, arena_half_size.y)
		var uv := Vector2(
			clampf((world_pos.x + hx) / (2.0 * hx), 0.0, 1.0),
			clampf((world_pos.y + hy) / (2.0 * hy), 0.0, 1.0)
		)
		_grid_material.set_shader_parameter("pulse_uv", uv)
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


func _play_sfx(sfx_id: String, pitch: float = 1.0) -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var am := tree.root.get_node_or_null("AudioManager")
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", sfx_id, pitch)
