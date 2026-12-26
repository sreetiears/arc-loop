class_name EnemyProjectile
extends Area2D
## 敌方几何弹幕：支持 ObjectPool 复用、碰撞墙体/玩家销毁、3 帧渐隐短拖尾与高对比深墨轮廓。

const MAX_TRAIL_POINTS: int = 3
const TRAIL_SAMPLE_INTERVAL: float = 0.045
const TRAIL_MIN_STEP_DIST: float = 10.0
const TRAIL_MIN_STEP_DIST_SQ: float = TRAIL_MIN_STEP_DIST * TRAIL_MIN_STEP_DIST
const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const HIGHLIGHT_COLOR: Color = Color(0.96, 0.92, 0.84, 0.92)

var velocity: Vector2 = Vector2.ZERO
var damage: float = 14.0
var proj_color: Color = Color(0.92, 0.36, 0.78, 1.0)
var hit_radius: float = 9.0
var max_lifetime: float = 5.0
var arena_bounds: Vector2 = Vector2(960.0, 640.0)

var _age: float = 0.0
var _done: bool = false
var _active: bool = true
var _col_shape: CollisionShape2D = null
var _trail: Array[Vector2] = []
var _trail_sample_timer: float = 0.0
var _cached_player: Node2D = null
var _pts_scratch: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	_pts_scratch.resize(MAX_TRAIL_POINTS + 2)


func _ready() -> void:
	z_index = 11
	collision_layer = 8
	collision_mask = 3
	add_to_group("enemy_projectiles")
	_col_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	_resolve_arena_bounds()


func setup(
	pos: Vector2,
	vel: Vector2,
	dmg: float = 14.0,
	color: Color = Color(0.92, 0.36, 0.78, 1.0),
	radius: float = 9.0,
	max_life: float = 5.0
) -> void:
	z_index = 11
	global_position = pos
	velocity = vel
	damage = dmg
	proj_color = color
	hit_radius = radius
	max_lifetime = max_life
	_age = 0.0
	_done = false
	_active = true
	_trail.clear()
	_trail_sample_timer = 0.0
	if is_inside_tree():
		add_to_group("enemy_projectiles")
		_resolve_arena_bounds()
	if _col_shape == null:
		_col_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _col_shape != null and _col_shape.shape is CircleShape2D:
		(_col_shape.shape as CircleShape2D).radius = hit_radius
	queue_redraw()


func reset_for_pool() -> void:
	velocity = Vector2.ZERO
	_age = 0.0
	_done = false
	_active = false
	_trail.clear()
	_trail_sample_timer = 0.0
	_cached_player = null


func on_pool_acquire() -> void:
	reset_for_pool()
	_active = true
	z_index = 11
	if not is_in_group("enemy_projectiles"):
		add_to_group("enemy_projectiles")
	_resolve_arena_bounds()
	queue_redraw()


func on_pool_release() -> void:
	_active = false
	if is_in_group("enemy_projectiles"):
		remove_from_group("enemy_projectiles")
	reset_for_pool()


func _resolve_arena_bounds() -> void:
	var tree := get_tree()
	if tree != null and tree.current_scene != null and tree.current_scene.has_method("get_arena_bounds"):
		var b: Variant = tree.current_scene.call("get_arena_bounds")
		if b is Vector2:
			arena_bounds = (b as Vector2) + Vector2(60.0, 60.0)


func _physics_process(delta: float) -> void:
	if not _active or _done:
		return
	_age += delta

	_trail_sample_timer += delta
	if _trail.is_empty() or _trail_sample_timer >= TRAIL_SAMPLE_INTERVAL or global_position.distance_squared_to(_trail[_trail.size() - 1]) >= TRAIL_MIN_STEP_DIST_SQ:
		_trail.append(global_position)
		_trail_sample_timer = 0.0
		while _trail.size() > MAX_TRAIL_POINTS:
			_trail.pop_front()

	global_position += velocity * delta

	if _age >= max_lifetime:
		_finish_projectile()
		return

	if absf(global_position.x) > arena_bounds.x or absf(global_position.y) > arena_bounds.y:
		_finish_projectile()
		return

	if _cached_player == null or not is_instance_valid(_cached_player) or _cached_player.is_queued_for_deletion():
		var tree := get_tree()
		_cached_player = tree.get_first_node_in_group("player") as Node2D if tree != null else null
	if _cached_player != null:
		var thresh := hit_radius + 14.0
		if _cached_player.global_position.distance_squared_to(global_position) <= thresh * thresh:
			if _cached_player.has_method("take_damage"):
				_cached_player.call("take_damage", damage, global_position)
			_finish_projectile()
			return

	queue_redraw()


func _on_body_entered(body: Node) -> void:
	if not _active or _done or body == null:
		return
	if body.is_in_group("player"):
		if body.has_method("take_damage"):
			body.call("take_damage", damage, global_position)
		_finish_projectile()
	elif body is StaticBody2D:
		_finish_projectile()


func _finish_projectile() -> void:
	if _done:
		return
	_done = true
	_active = false
	if is_in_group("enemy_projectiles"):
		remove_from_group("enemy_projectiles")
	if has_meta("_pool_owner") and has_meta("_pool_key"):
		var pool := get_meta("_pool_owner") as ObjectPool
		if pool != null and is_instance_valid(pool):
			pool.release(str(get_meta("_pool_key")), self)
			return
	queue_free()


func _draw() -> void:
	if not _trail.is_empty():
		var pt_count := 0
		var oldest_local := _trail[0] - global_position
		var tail_thresh := hit_radius + 10.0
		var vel_len_sq := velocity.length_squared()
		if oldest_local.length_squared() < tail_thresh * tail_thresh and vel_len_sq > 1.0:
			var vel_len := sqrt(vel_len_sq)
			var tail_len := clampf(vel_len * 0.14, hit_radius + 8.0, 26.0)
			_pts_scratch[pt_count] = -(velocity / vel_len) * tail_len
			pt_count += 1
		for i in range(_trail.size()):
			_pts_scratch[pt_count] = _trail[i] - global_position
			pt_count += 1
		_pts_scratch[pt_count] = Vector2.ZERO
		pt_count += 1

		var seg_count := pt_count - 1
		if seg_count >= 1:
			# 先绘制深墨外轮廓包壳与节点，再叠加渐隐彩色内芯，保证尾尖到弹头平滑渐隐
			for i in range(seg_count):
				var p0 := _pts_scratch[i]
				var p1 := _pts_scratch[i + 1]
				var seg_t := float(i + 1) / float(seg_count)
				var seg_alpha := clampf(lerpf(0.26, 0.88, seg_t), 0.20, 0.90)
				var node_r := lerpf(hit_radius * 0.35, hit_radius * 0.62, float(i) / float(maxi(1, seg_count)))
				var core_w := lerpf(hit_radius * 0.70, hit_radius * 1.24, seg_t)
				var ink_col := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, seg_alpha * 0.78)
				draw_circle(p0, node_r + 1.4, ink_col)
				if p0.distance_squared_to(p1) > 0.04:
					draw_line(p0, p1, ink_col, core_w + 2.8, true)

			for i in range(seg_count):
				var p0 := _pts_scratch[i]
				var p1 := _pts_scratch[i + 1]
				var seg_t := float(i + 1) / float(seg_count)
				var seg_alpha := clampf(lerpf(0.26, 0.88, seg_t), 0.20, 0.90)
				var node_r := lerpf(hit_radius * 0.35, hit_radius * 0.62, float(i) / float(maxi(1, seg_count)))
				var core_w := lerpf(hit_radius * 0.70, hit_radius * 1.24, seg_t)
				var core_col := Color(proj_color.r, proj_color.g, proj_color.b, seg_alpha * 0.72)
				draw_circle(p0, node_r, core_col)
				if p0.distance_squared_to(p1) > 0.04:
					draw_line(p0, p1, core_col, core_w, true)

	# 高可读性前景敌方弹幕：加厚深墨护边 + 高饱和弹体 + 亮白警戒内环，在任何元素爆发中都一眼锁定
	draw_circle(Vector2.ZERO, hit_radius + 2.6, INK_COLOR)
	draw_circle(Vector2.ZERO, hit_radius, proj_color)
	draw_arc(Vector2.ZERO, hit_radius * 0.78, 0.0, TAU, 18, Color(1.0, 0.90, 0.96, 0.82), 1.3)
	draw_circle(Vector2(-hit_radius * 0.16, -hit_radius * 0.16), hit_radius * 0.46, Color(1.0, 0.98, 0.96, 0.96))
