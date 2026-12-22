class_name RoomPortal
extends Area2D
## 房间通关传送门：左侧雷绳分支 ("rope") / 右侧元素与风场分支 ("element_wind")，清场后解锁并触发升级三选一。

signal portal_entered(portal_type: String)

const UNLOCK_WAVE_DURATION: float = 0.45
const UNLOCK_MOTE_COUNT: int = 7
const UNLOCK_ENTRY_GRACE: float = 0.55

static var _portal_glow_tex: ImageTexture = null


static func _get_portal_glow_tex() -> ImageTexture:
	if _portal_glow_tex == null:
		var sz := 64
		var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		var half := float(sz - 1) * 0.5
		for y in range(sz):
			var dy := (float(y) - half) / half
			for x in range(sz):
				var dx := (float(x) - half) / half
				var r := sqrt(dx * dx + dy * dy)
				var falloff := pow(clampf(1.0 - r, 0.0, 1.0), 2.0)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, falloff))
		_portal_glow_tex = ImageTexture.create_from_image(img)
	return _portal_glow_tex

@export var portal_type: String = "rope"
@export var portal_radius: float = 44.0
@export var custom_title: String = ""
@export var custom_unlocked_sub: String = ""
@export var custom_locked_sub: String = ""

var is_unlocked: bool = false
var _triggered: bool = false
var _anim_time: float = 0.0
var _unlock_wave_elapsed: float = -1.0
var _use_local_ring_fallback: bool = false
var _unlock_motes: Array[Dictionary] = []
var _entry_grace_timer: float = 0.0
var _monitoring_armed: bool = false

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
	if GameManager != null and (GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING):
		return

	_anim_time += delta

	if is_unlocked and not _monitoring_armed:
		var unscaled_dt := clampf(delta / maxf(Engine.time_scale, 0.02), 0.0, 0.05)
		_entry_grace_timer = maxf(0.0, _entry_grace_timer - unscaled_dt)
		if _entry_grace_timer <= 0.0:
			_arm_portal_collision()

	if _unlock_wave_elapsed >= 0.0:
		_unlock_wave_elapsed += delta
		if _unlock_wave_elapsed >= UNLOCK_WAVE_DURATION:
			_unlock_wave_elapsed = -1.0

	for i in range(_unlock_motes.size() - 1, -1, -1):
		var mote: Dictionary = _unlock_motes[i]
		var elapsed := float(mote.get("elapsed", 0.0)) + delta
		var dur := maxf(0.05, float(mote.get("duration", 1.0)))
		if elapsed >= dur:
			_unlock_motes.remove_at(i)
			continue
		mote["elapsed"] = elapsed
		var pos := mote.get("pos", Vector2.ZERO) as Vector2
		var vel := mote.get("vel", Vector2.ZERO) as Vector2
		var sway := sin(elapsed * float(mote.get("sway_freq", 3.5)) + float(mote.get("phase", 0.0))) * float(mote.get("sway_amp", 12.0))
		pos += Vector2(vel.x + sway, vel.y) * delta
		mote["pos"] = pos

	queue_redraw()


func setup(p_portal_type: String, p_pos: Vector2) -> void:
	portal_type = p_portal_type
	global_position = p_pos
	_ensure_children()
	lock()
	_refresh_visuals()


func set_custom_labels(p_title: String, p_unlocked_sub: String = "", p_locked_sub: String = "") -> void:
	custom_title = p_title
	custom_unlocked_sub = p_unlocked_sub
	custom_locked_sub = p_locked_sub
	_refresh_visuals()


func _arm_portal_collision() -> void:
	_monitoring_armed = true
	set_deferred("monitoring", true)
	if _col_shape != null:
		_col_shape.set_deferred("disabled", false)


func unlock() -> void:
	var was_unlocked := is_unlocked
	is_unlocked = true
	_triggered = false
	_ensure_children()
	if not was_unlocked:
		_entry_grace_timer = UNLOCK_ENTRY_GRACE
		_monitoring_armed = false
		set_deferred("monitoring", false)
		if _col_shape != null:
			_col_shape.set_deferred("disabled", true)
	elif _entry_grace_timer <= 0.0 and not _monitoring_armed:
		_arm_portal_collision()
	_refresh_visuals()
	if not was_unlocked:
		_trigger_unlock_ceremony()
	queue_redraw()


func lock() -> void:
	is_unlocked = false
	_triggered = false
	_entry_grace_timer = 0.0
	_monitoring_armed = false
	_unlock_wave_elapsed = -1.0
	_use_local_ring_fallback = false
	_unlock_motes.clear()
	_ensure_children()
	set_deferred("monitoring", false)
	if _col_shape != null:
		_col_shape.set_deferred("disabled", true)
	_refresh_visuals()
	queue_redraw()


func _trigger_unlock_ceremony() -> void:
	_unlock_wave_elapsed = 0.0
	_unlock_motes.clear()
	for i in range(UNLOCK_MOTE_COUNT):
		var ang := (TAU / float(UNLOCK_MOTE_COUNT)) * float(i) + randf_range(-0.28, 0.28)
		var radial := randf_range(portal_radius * 0.24, portal_radius * 0.82)
		_unlock_motes.append({
			"pos": Vector2.from_angle(ang) * radial,
			"vel": Vector2(randf_range(-8.0, 8.0), randf_range(-56.0, -34.0)),
			"elapsed": 0.0,
			"duration": randf_range(0.95, 1.35),
			"size": randf_range(3.0, 4.8),
			"phase": randf_range(0.0, TAU),
			"sway_amp": randf_range(10.0, 18.0),
			"sway_freq": randf_range(3.2, 4.8),
		})

	_use_local_ring_fallback = false
	if visible:
		var spawned_vfx := false
		if is_inside_tree():
			var vfx_mgr := get_node_or_null("/root/VFXManager")
			if vfx_mgr != null and vfx_mgr.has_method("spawn_burst_ring"):
				vfx_mgr.call(
					"spawn_burst_ring",
					global_position,
					portal_radius * 0.20,
					portal_radius * 1.4,
					get_accent_color(),
					0.42,
					1.0,
					z_index + 1,
					true
				)
				spawned_vfx = true
		if not spawned_vfx:
			_use_local_ring_fallback = true


func get_accent_color() -> Color:
	if portal_type == "rope" or portal_type == "tutorial_start_run":
		return Color(0.88, 0.72, 0.36, 1.0)
	return Color(0.36, 0.78, 0.62, 1.0)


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
		_title_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.06, 0.95))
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
		_sub_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.06, 0.95))
		_sub_label.add_theme_constant_override("outline_size", 3)
		add_child(_sub_label)


func _refresh_visuals() -> void:
	var accent := get_accent_color()
	if _title_label != null:
		if not custom_title.is_empty():
			_title_label.text = custom_title
		elif portal_type == "rope":
			_title_label.text = "雷绳分支门"
		else:
			_title_label.text = "元素 · 风场分支门"
		var title_col := accent if is_unlocked else Color(0.58, 0.54, 0.48, 0.72)
		_title_label.add_theme_color_override("font_color", title_col)

	if _sub_label != null:
		if is_unlocked:
			_sub_label.text = custom_unlocked_sub if not custom_unlocked_sub.is_empty() else "步入开启强化三选一"
			_sub_label.add_theme_color_override("font_color", Color(0.94, 0.90, 0.82, 0.95))
		else:
			_sub_label.text = custom_locked_sub if not custom_locked_sub.is_empty() else "[锁定] 击败本室敌人后解锁"
			_sub_label.add_theme_color_override("font_color", Color(0.58, 0.54, 0.48, 0.72))


func _on_body_entered(body: Node) -> void:
	if not is_unlocked or _triggered or body == null:
		return
	if body is Player or body.is_in_group("player"):
		_triggered = true
		portal_entered.emit(portal_type)
		EventBus.portal_entered.emit(portal_type)


func _draw() -> void:
	var accent := get_accent_color()
	var dim := Color(0.44, 0.40, 0.36, 0.68)
	var ink_col := Color(0.06, 0.05, 0.08, 1.0)
	var col := accent if is_unlocked else dim

	# 嵌入地面的柔和石基投影与符文圆盘底座
	draw_circle(Vector2(0.0, 4.0), portal_radius * 1.02, Color(0.02, 0.015, 0.035, 0.42))
	if is_unlocked:
		var glow_tex := RoomPortal._get_portal_glow_tex()
		if glow_tex != null:
			var gr := portal_radius * (1.68 + sin(_anim_time * 3.2) * 0.08)
			draw_texture_rect(glow_tex, Rect2(Vector2(-gr, -gr), Vector2(gr * 2.0, gr * 2.0)), false, Color(accent.r, accent.g, accent.b, 0.24))

	draw_circle(Vector2.ZERO, portal_radius * 0.98, Color(0.18, 0.165, 0.22, 0.94))
	draw_arc(Vector2.ZERO, portal_radius * 0.98, 0.0, TAU, 36, ink_col, 3.0)
	draw_arc(Vector2.ZERO, portal_radius * 0.91, 0.0, TAU, 36, Color(0.46, 0.38, 0.28, 0.45 if not is_unlocked else 0.72), 1.4)

	if is_unlocked:
		var pulse := 1.0 + sin(_anim_time * 3.6) * 0.04
		# 内嵌符文能量池与高亮金边环
		draw_circle(Vector2.ZERO, portal_radius * 0.78 * pulse, Color(accent.r, accent.g, accent.b, 0.20))
		draw_arc(Vector2.ZERO, portal_radius * 0.81 * pulse, 0.0, TAU, 36, Color(accent.r, accent.g, accent.b, 0.90), 2.5)

		# 顺时针旋转外六边形符文阵
		var outer_pts := PackedVector2Array()
		var sides := 6
		for i in range(sides):
			var a1 := _anim_time * 0.85 + (TAU / float(sides)) * float(i)
			outer_pts.append(Vector2.from_angle(a1) * (portal_radius * 0.66))
		outer_pts.append(outer_pts[0])
		draw_polyline(outer_pts, Color(accent.r, accent.g, accent.b, 0.80), 1.8, true)

		# 逆时针旋转内四角菱阵
		var inner_pts := PackedVector2Array()
		for i in range(4):
			var a2 := -_anim_time * 1.35 + (TAU * 0.25) * float(i)
			inner_pts.append(Vector2.from_angle(a2) * (portal_radius * 0.40))
		inner_pts.append(inner_pts[0])
		draw_polyline(inner_pts, Color(0.96, 0.94, 0.86, 0.65), 1.5, true)

		# 门芯宝石图标（深墨描边 + 亮心）
		draw_circle(Vector2.ZERO, 7.2, accent)
		draw_circle(Vector2.ZERO, 3.2, Color(0.98, 0.96, 0.90, 0.92))
		draw_arc(Vector2.ZERO, 7.2, 0.0, TAU, 16, ink_col, 1.8)

		# 上方轻柔浮动步入指示尖标
		var bob_y := -portal_radius - 13.0 + sin(_anim_time * 4.2) * 3.5
		var chev := PackedVector2Array([
			Vector2(-7.0, bob_y - 4.0),
			Vector2(0.0, bob_y + 3.5),
			Vector2(7.0, bob_y - 4.0),
		])
		draw_polyline(chev, ink_col, 4.4, true)
		draw_polyline(chev, accent, 2.2, true)
	else:
		# 锁定态：雕刻石印六角与封锁横纹，清晰可读而不抢戏
		draw_arc(Vector2.ZERO, portal_radius * 0.78, 0.0, TAU, 28, col, 1.8)
		var lock_pts := PackedVector2Array()
		for i in range(6):
			var ang := (TAU / 6.0) * float(i)
			lock_pts.append(Vector2.from_angle(ang) * (portal_radius * 0.56))
		lock_pts.append(lock_pts[0])
		draw_polyline(lock_pts, col, 1.6, true)
		draw_line(Vector2(-11.0, -11.0), Vector2(11.0, 11.0), Color(0.42, 0.37, 0.34, 0.52), 1.8, true)
		draw_line(Vector2(11.0, -11.0), Vector2(-11.0, 11.0), Color(0.42, 0.37, 0.34, 0.52), 1.8, true)
		draw_circle(Vector2.ZERO, 4.5, Color(0.28, 0.25, 0.30, 0.95))
		draw_arc(Vector2.ZERO, 4.5, 0.0, TAU, 12, ink_col, 1.5)

	if _unlock_wave_elapsed >= 0.0:
		var t := clampf(_unlock_wave_elapsed / UNLOCK_WAVE_DURATION, 0.0, 1.0)
		var ease_out := 1.0 - pow(1.0 - t, 2.2)
		var wave_alpha := clampf(1.0 - t, 0.0, 1.0)
		var tick_inner := lerpf(portal_radius * 0.62, portal_radius * 1.18, ease_out)
		var tick_outer := lerpf(portal_radius * 0.88, portal_radius * 1.40, ease_out)
		var tick_ink := Color(ink_col.r, ink_col.g, ink_col.b, wave_alpha * 0.90)
		var tick_fill := Color(accent.r, accent.g, accent.b, wave_alpha)
		for dir_idx in range(4):
			var dir := Vector2.from_angle(float(dir_idx) * (PI * 0.5))
			draw_line(dir * tick_inner, dir * tick_outer, tick_ink, 4.6, true)
			draw_line(dir * tick_inner, dir * tick_outer, tick_fill, 2.4, true)

		if _use_local_ring_fallback:
			var ring_r := lerpf(portal_radius * 0.15, portal_radius * 1.4, ease_out)
			draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 36, Color(ink_col.r, ink_col.g, ink_col.b, wave_alpha * 0.85), 4.4)
			draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 36, Color(accent.r, accent.g, accent.b, wave_alpha), 2.2)

	for mote in _unlock_motes:
		var m_elapsed := float(mote.get("elapsed", 0.0))
		var m_dur := maxf(0.05, float(mote.get("duration", 1.0)))
		var m_t := clampf(m_elapsed / m_dur, 0.0, 1.0)
		var m_fade := 1.0 if m_t < 0.35 else clampf(1.0 - (m_t - 0.35) / 0.65, 0.0, 1.0)
		if m_fade <= 0.01:
			continue
		var m_pos := mote.get("pos", Vector2.ZERO) as Vector2
		var sz := float(mote.get("size", 3.8)) * (1.0 - m_t * 0.22)
		var diamond := PackedVector2Array([
			m_pos + Vector2(0.0, -sz * 1.25),
			m_pos + Vector2(sz * 0.85, 0.0),
			m_pos + Vector2(0.0, sz * 1.25),
			m_pos + Vector2(-sz * 0.85, 0.0),
		])
		var diamond_loop := PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]])
		draw_colored_polygon(diamond, Color(accent.r, accent.g, accent.b, m_fade * 0.94))
		draw_polyline(diamond_loop, Color(ink_col.r, ink_col.g, ink_col.b, m_fade * 0.95), 1.6)
		draw_circle(m_pos, maxf(1.0, sz * 0.36), Color(0.96, 0.94, 0.86, m_fade * 0.95))
