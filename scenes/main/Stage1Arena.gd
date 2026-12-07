extends Node2D
## Stage 1/2 雷绳与元素测试竞技场：科技网格地板、2D HDR Glow、相机震屏、木桩、野生元素桩与追逐者刷怪。

const ARENA_HALF_W: float = 900.0
const ARENA_HALF_H: float = 600.0
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/TestEnemy.tscn")

@onready var player: Player = $Player
@onready var camera: Camera2D = $Camera2D

var _shake_intensity: float = 0.0
var _shake_timer: float = 0.0


func _ready() -> void:
	player.add_to_group("player")
	_build_arena_walls()
	_spawn_initial_targets()
	_spawn_wild_pylons()

	EventBus.enemy_damaged.connect(_on_enemy_damaged)
	EventBus.reaction_triggered.connect(_on_reaction_triggered)
	EventBus.lunar_bolt_struck.connect(_on_lunar_bolt_struck)
	EventBus.camera_shake_requested.connect(_on_camera_shake_requested)
	EventBus.debug_skip_requested.connect(_on_debug_skip_requested)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("spawn_wave"):
		_spawn_chasers(6)


func _process(delta: float) -> void:
	if player != null and is_instance_valid(player):
		camera.global_position = camera.global_position.lerp(player.global_position, minf(1.0, delta * 9.0))

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		camera.offset = Vector2(
			randf_range(-_shake_intensity, _shake_intensity),
			randf_range(-_shake_intensity, _shake_intensity)
		)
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


func _on_enemy_damaged(world_pos: Vector2, amount: float, is_lightning: bool, icd_applied: bool) -> void:
	var popup := DamagePopup.new()
	add_child(popup)
	popup.setup(world_pos, amount, is_lightning, icd_applied)


func _on_reaction_triggered(world_pos: Vector2, _reaction_id: String, display_name: String, color: Color, _target: Node) -> void:
	var popup := DamagePopup.new()
	add_child(popup)
	popup.setup_reaction(world_pos, display_name, color)


func _on_lunar_bolt_struck(world_pos: Vector2, damage: float, is_crit: bool) -> void:
	var popup := DamagePopup.new()
	add_child(popup)
	popup.setup_lunar(world_pos, damage, is_crit)


func _on_camera_shake_requested(intensity: float, duration: float) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_timer = maxf(_shake_timer, duration)


func _draw() -> void:
	# 深空网格底图 + 霓虹边界框
	var grid_step := 80.0
	var grid_col := Color(0.08, 0.14, 0.24, 0.65)
	var x := -ARENA_HALF_W
	while x <= ARENA_HALF_W:
		draw_line(Vector2(x, -ARENA_HALF_H), Vector2(x, ARENA_HALF_H), grid_col, 1.0)
		x += grid_step

	var y := -ARENA_HALF_H
	while y <= ARENA_HALF_H:
		draw_line(Vector2(-ARENA_HALF_W, y), Vector2(ARENA_HALF_W, y), grid_col, 1.0)
		y += grid_step

	draw_rect(
		Rect2(Vector2(-ARENA_HALF_W, -ARENA_HALF_H), Vector2(ARENA_HALF_W * 2.0, ARENA_HALF_H * 2.0)),
		Color(0.35, 0.95, 2.2, 0.85),
		false,
		3.0
	)
