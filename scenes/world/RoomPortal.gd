class_name RoomPortal
extends Area2D
## 房间通关传送门：左侧雷绳分支 ("rope") / 右侧元素与风场分支 ("element_wind")，清场后解锁并触发升级三选一。

signal portal_entered(portal_type: String)

@export var portal_type: String = "rope"
@export var portal_radius: float = 44.0

var is_unlocked: bool = false
var _triggered: bool = false
var _anim_time: float = 0.0

var _col_shape: CollisionShape2D
var _title_label: Label
var _sub_label: Label


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	z_index = 4

	_ensure_children()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

	_refresh_visuals()
	if not is_unlocked:
		lock()


func _process(delta: float) -> void:
	_anim_time += delta
	queue_redraw()


func setup(p_portal_type: String, p_pos: Vector2) -> void:
	portal_type = p_portal_type
	global_position = p_pos
	_ensure_children()
	lock()
	_refresh_visuals()


func unlock() -> void:
	is_unlocked = true
	_triggered = false
	_ensure_children()
	set_deferred("monitoring", true)
	if _col_shape != null:
		_col_shape.set_deferred("disabled", false)
	_refresh_visuals()
	queue_redraw()


func lock() -> void:
	is_unlocked = false
	_triggered = false
	_ensure_children()
	set_deferred("monitoring", false)
	if _col_shape != null:
		_col_shape.set_deferred("disabled", true)
	_refresh_visuals()
	queue_redraw()


func get_accent_color() -> Color:
	if portal_type == "rope":
		return Color(0.55, 1.85, 3.0, 1.0)
	return Color(0.45, 2.4, 1.85, 1.0)


func _ensure_children() -> void:
	_col_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _col_shape == null:
		_col_shape = CollisionShape2D.new()
		_col_shape.name = "CollisionShape2D"
		var shape := CircleShape2D.new()
		shape.radius = portal_radius
		_col_shape.shape = shape
		add_child(_col_shape)

	_title_label = get_node_or_null("TitleLabel") as Label
	if _title_label == null:
		_title_label = Label.new()
		_title_label.name = "TitleLabel"
		_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_title_label.position = Vector2(-120.0, -82.0)
		_title_label.size = Vector2(240.0, 26.0)
		_title_label.add_theme_font_size_override("font_size", 15)
		_title_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.95))
		_title_label.add_theme_constant_override("outline_size", 4)
		add_child(_title_label)

	_sub_label = get_node_or_null("SubLabel") as Label
	if _sub_label == null:
		_sub_label = Label.new()
		_sub_label.name = "SubLabel"
		_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_sub_label.position = Vector2(-130.0, 54.0)
		_sub_label.size = Vector2(260.0, 22.0)
		_sub_label.add_theme_font_size_override("font_size", 12)
		_sub_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.95))
		_sub_label.add_theme_constant_override("outline_size", 3)
		add_child(_sub_label)


func _refresh_visuals() -> void:
	var accent := get_accent_color()
	if _title_label != null:
		if portal_type == "rope":
			_title_label.text = "⚡ 雷绳分支门"
		else:
			_title_label.text = "🌀 元素/风场分支门"
		var title_col := accent if is_unlocked else Color(0.45, 0.55, 0.70, 0.65)
		_title_label.add_theme_color_override("font_color", title_col)

	if _sub_label != null:
		if is_unlocked:
			_sub_label.text = "步入开启强化三选一"
			_sub_label.add_theme_color_override("font_color", Color(0.92, 0.98, 1.0, 0.95))
		else:
			_sub_label.text = "[锁定] 击败本室敌人后解锁"
			_sub_label.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72, 0.70))


func _on_body_entered(body: Node) -> void:
	if not is_unlocked or _triggered or body == null:
		return
	if body is Player or body.is_in_group("player"):
		_triggered = true
		portal_entered.emit(portal_type)
		EventBus.portal_entered.emit(portal_type)


func _draw() -> void:
	var accent := get_accent_color()
	var dim := Color(0.28, 0.36, 0.48, 0.35)
	var col := accent if is_unlocked else dim

	if is_unlocked:
		var pulse := 1.0 + sin(_anim_time * 4.2) * 0.08
		# 外发光圆环
		draw_circle(Vector2.ZERO, portal_radius * 0.92 * pulse, Color(accent.r * 0.25, accent.g * 0.25, accent.b * 0.25, 0.38))
		draw_arc(Vector2.ZERO, portal_radius * pulse, 0.0, TAU, 36, Color(accent.r, accent.g, accent.b, 0.95), 3.2)

		# 双旋转八边形/菱形门框
		var outer_pts := PackedVector2Array()
		var inner_pts := PackedVector2Array()
		var sides := 6
		for i in range(sides):
			var a1 := _anim_time * 1.1 + (TAU / float(sides)) * float(i)
			var a2 := -_anim_time * 1.6 + (TAU / float(sides)) * float(i)
			outer_pts.append(Vector2.from_angle(a1) * (portal_radius * 0.76))
			inner_pts.append(Vector2.from_angle(a2) * (portal_radius * 0.46))
		outer_pts.append(outer_pts[0])
		inner_pts.append(inner_pts[0])
		draw_polyline(outer_pts, Color(accent.r, accent.g, accent.b, 0.85), 2.2)
		draw_polyline(inner_pts, Color(1.5, 2.2, 2.8, 0.9), 2.0)

		# 门芯核心图标
		draw_circle(Vector2.ZERO, 9.0 + sin(_anim_time * 6.0) * 2.0, accent)
	else:
		draw_arc(Vector2.ZERO, portal_radius * 0.85, 0.0, TAU, 28, col, 1.8)
		var lock_pts := PackedVector2Array()
		for i in range(6):
			var ang := (TAU / 6.0) * float(i)
			lock_pts.append(Vector2.from_angle(ang) * (portal_radius * 0.55))
		lock_pts.append(lock_pts[0])
		draw_polyline(lock_pts, col, 1.5)
