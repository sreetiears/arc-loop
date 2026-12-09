class_name DamagePopup
extends Node2D
## 轻量级伤害飘字：区分普通电弧、准闭合落雷、ICD 挂雷、月感电专属（-7°/冰蓝描边/暴击星芒底框）与反应提示，支持 ObjectPool 复用。

var _label: Label
var _crit_frame: Polygon2D
var _active_tween: Tween


func reset_for_pool() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
	if _label != null and is_instance_valid(_label):
		_label.queue_free()
	_label = null
	if _crit_frame != null and is_instance_valid(_crit_frame):
		_crit_frame.queue_free()
	_crit_frame = null
	rotation_degrees = 0.0
	scale = Vector2.ONE
	modulate = Color.WHITE


func on_pool_acquire() -> void:
	reset_for_pool()


func on_pool_release() -> void:
	reset_for_pool()


func _finish_popup() -> void:
	if has_meta("_pool_owner") and has_meta("_pool_key"):
		var pool := get_meta("_pool_owner") as ObjectPool
		if pool != null and is_instance_valid(pool):
			pool.release(str(get_meta("_pool_key")), self)
			return
	queue_free()


func setup(world_pos: Vector2, amount: float, is_lightning: bool, icd_applied: bool) -> void:
	reset_for_pool()
	global_position = world_pos + Vector2(randf_range(-16.0, 16.0), -22.0)
	z_index = 50

	_label = Label.new()
	var dmg_int := maxi(1, int(round(amount)))
	var text_str := str(dmg_int)
	if icd_applied:
		text_str += " ⚡"
	_label.text = text_str
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(-48.0, -14.0)
	_label.size = Vector2(96.0, 28.0)

	if is_lightning:
		_label.add_theme_font_size_override("font_size", 22)
		_label.add_theme_color_override("font_color", Color(0.92, 0.76, 1.0, 1.0))
		_label.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.16, 1.0))
		_label.add_theme_constant_override("outline_size", 4)
	elif icd_applied:
		_label.add_theme_font_size_override("font_size", 16)
		_label.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0, 1.0))
		_label.add_theme_color_override("font_outline_color", Color(0.03, 0.06, 0.12, 1.0))
		_label.add_theme_constant_override("outline_size", 3)
	else:
		_label.add_theme_font_size_override("font_size", 14)
		_label.add_theme_color_override("font_color", Color(0.80, 0.92, 1.0, 0.88))
		_label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.09, 0.9))
		_label.add_theme_constant_override("outline_size", 3)

	add_child(_label)

	var rise_dist := 40.0 if is_lightning else 24.0
	var life_time := 0.68 if is_lightning else 0.42
	if is_lightning:
		scale = Vector2(1.25, 1.25)

	_active_tween = create_tween().set_parallel(true)
	_active_tween.tween_property(self, "position:y", position.y - rise_dist, life_time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_active_tween.tween_property(self, "modulate:a", 0.0, life_time).set_ease(Tween.EASE_IN).set_delay(life_time * 0.35)
	if is_lightning:
		_active_tween.tween_property(self, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT)
	_active_tween.chain().tween_callback(_finish_popup)


func setup_lunar(world_pos: Vector2, amount: float, is_crit: bool) -> void:
	reset_for_pool()
	global_position = world_pos + Vector2(randf_range(-16.0, 16.0), -26.0)
	z_index = 55
	rotation_degrees = -7.0

	if is_crit:
		_crit_frame = Polygon2D.new()
		_crit_frame.polygon = PackedVector2Array([
			Vector2(0.0, -14.0),
			Vector2(5.0, -5.0),
			Vector2(24.0, 0.0),
			Vector2(5.0, 5.0),
			Vector2(0.0, 14.0),
			Vector2(-5.0, 5.0),
			Vector2(-24.0, 0.0),
			Vector2(-5.0, -5.0),
		])
		_crit_frame.color = Color(0.45, 0.78, 1.0, 0.42)
		add_child(_crit_frame)

	_label = Label.new()
	var dmg_int := maxi(1, int(round(amount)))
	_label.text = "%d ✦" % dmg_int if is_crit else str(dmg_int)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(-64.0, -16.0)
	_label.size = Vector2(128.0, 32.0)
	_label.add_theme_font_size_override("font_size", 24 if is_crit else 19)
	_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 1.0))
	_label.add_theme_color_override("font_outline_color", Color(0.24, 0.58, 0.95, 1.0))
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)

	scale = Vector2(1.30, 1.30) if is_crit else Vector2(1.12, 1.12)
	_active_tween = create_tween().set_parallel(true)
	_active_tween.tween_property(self, "position:y", position.y - 44.0, 0.75).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_active_tween.tween_property(self, "modulate:a", 0.0, 0.75).set_ease(Tween.EASE_IN).set_delay(0.30)
	_active_tween.tween_property(self, "scale", Vector2.ONE, 0.18).set_ease(Tween.EASE_OUT)
	_active_tween.chain().tween_callback(_finish_popup)


func setup_reaction(world_pos: Vector2, text: String, color: Color) -> void:
	reset_for_pool()
	global_position = world_pos + Vector2(randf_range(-20.0, 20.0), -34.0)
	z_index = 52

	_label = Label.new()
	_label.text = text
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(-64.0, -14.0)
	_label.size = Vector2(128.0, 28.0)
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_color", Color(minf(color.r, 1.0), minf(color.g, 1.0), minf(color.b, 1.0), color.a))
	_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.08, 0.95))
	_label.add_theme_constant_override("outline_size", 3)
	add_child(_label)

	scale = Vector2(1.2, 1.2)
	_active_tween = create_tween().set_parallel(true)
	_active_tween.tween_property(self, "position:y", position.y - 34.0, 0.65).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_active_tween.tween_property(self, "modulate:a", 0.0, 0.65).set_ease(Tween.EASE_IN).set_delay(0.22)
	_active_tween.tween_property(self, "scale", Vector2.ONE, 0.14).set_ease(Tween.EASE_OUT)
	_active_tween.chain().tween_callback(_finish_popup)
