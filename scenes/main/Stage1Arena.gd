extends Node2D
## Stage 1/2 雷绳与元素测试竞技场：科技网格地板、2D HDR Glow、相机震屏、木桩、野生元素桩与追逐者刷怪。

const ARENA_HALF_W: float = 900.0
const ARENA_HALF_H: float = 600.0
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/TestEnemy.tscn")
const DAMAGE_POPUP_SCRIPT_PATH: String = "res://scenes/world/DamagePopup.gd"
const GRID_SHADER_PATH: String = "res://shaders/grid_bg.gdshader"

@onready var player: Player = $Player
@onready var camera: Camera2D = $Camera2D

var _shake_intensity: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_phase: float = 0.0

var _grid_backdrop: ColorRect = null
var _grid_material: ShaderMaterial = null
var _pulse_strength: float = 0.0
var _object_pool: ObjectPool = null


func _ready() -> void:
	player.add_to_group("player")
	_setup_grid_backdrop()
	_setup_object_pools()
	_build_arena_walls()
	_spawn_initial_targets()
	_spawn_wild_pylons()

	EventBus.enemy_damaged.connect(_on_enemy_damaged)
	EventBus.reaction_triggered.connect(_on_reaction_triggered)
	EventBus.lunar_bolt_struck.connect(_on_lunar_bolt_struck)
	EventBus.camera_shake_requested.connect(_on_camera_shake_requested)
	EventBus.debug_skip_requested.connect(_on_debug_skip_requested)
	EventBus.loop_triggered.connect(_on_loop_triggered)
	EventBus.pylon_charged.connect(_on_pylon_charged)
	EventBus.pause_toggled.connect(_on_pause_toggled)
	queue_redraw()


func _exit_tree() -> void:
	_reset_visual_feedback()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("spawn_wave"):
		_spawn_chasers(6)


func _process(delta: float) -> void:
	if GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING:
		if camera != null:
			camera.offset = Vector2.ZERO
		return

	if _pulse_strength > 0.0:
		_pulse_strength = maxf(0.0, _pulse_strength - delta * 2.2)
		if _grid_material != null:
			_grid_material.set_shader_parameter("pulse_strength", _pulse_strength)

	if player != null and is_instance_valid(player):
		camera.global_position = camera.global_position.lerp(player.global_position, minf(1.0, delta * 9.0))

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
	if ResourceLoader.exists(DAMAGE_POPUP_SCRIPT_PATH):
		var popup_script := ResourceLoader.load(DAMAGE_POPUP_SCRIPT_PATH)
		_object_pool.register_pool("damage_popup", popup_script, 16, self)


func _acquire_popup() -> DamagePopup:
	if _object_pool != null and is_instance_valid(_object_pool):
		var p := _object_pool.acquire("damage_popup") as DamagePopup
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
	_grid_backdrop.position = Vector2(-ARENA_HALF_W, -ARENA_HALF_H)
	_grid_backdrop.size = Vector2(ARENA_HALF_W * 2.0, ARENA_HALF_H * 2.0)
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
	if _grid_material != null:
		_grid_material.set_shader_parameter("pulse_uv", Vector2(0.5, 0.5))
		_grid_material.set_shader_parameter("pulse_strength", 0.0)
		_grid_material.set_shader_parameter("tension_level", 0.0)


func _world_to_pulse_uv(world_pos: Vector2) -> Vector2:
	return Vector2(
		clampf((world_pos.x + ARENA_HALF_W) / (2.0 * ARENA_HALF_W), 0.0, 1.0),
		clampf((world_pos.y + ARENA_HALF_H) / (2.0 * ARENA_HALF_H), 0.0, 1.0)
	)


func _trigger_grid_pulse(world_pos: Vector2, strength: float = 1.0) -> void:
	_pulse_strength = clampf(strength, 0.0, 1.0)
	if _grid_material != null:
		_grid_material.set_shader_parameter("pulse_uv", _world_to_pulse_uv(world_pos))
		_grid_material.set_shader_parameter("pulse_strength", _pulse_strength)


func _reset_visual_feedback() -> void:
	_shake_intensity = 0.0
	_shake_timer = 0.0
	_shake_duration = 0.0
	_pulse_strength = 0.0
	if camera != null and is_instance_valid(camera):
		camera.offset = Vector2.ZERO
	if _grid_material != null:
		_grid_material.set_shader_parameter("pulse_strength", 0.0)
		_grid_material.set_shader_parameter("tension_level", 0.0)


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


func _on_pylon_charged(pylon: Node, _charges: int, _max_charges: int, is_ultimate: bool) -> void:
	if is_ultimate and pylon is Node2D and is_instance_valid(pylon):
		_trigger_grid_pulse((pylon as Node2D).global_position, 1.0)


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
