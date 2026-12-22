class_name TestEnemy
extends CharacterBody2D
## Stage 1/2 测试敌人：支持「高血量测试木桩」与「红三角追逐者」、高等元素附着渲染与击退/冻结/减速。

const HIT_FLASH_SHADER: Shader = preload("res://shaders/hit_flash.gdshader")
const QUICKEN_DOT_COLOR: Color = Color(0.35, 0.92, 0.48, 0.95)
const FROZEN_ARC_COLOR: Color = Color(0.65, 0.94, 1.0, 0.85)
const HP_BG_COLOR: Color = Color(0.08, 0.07, 0.10, 0.92)
const HP_BORDER_COLOR: Color = Color(0.03, 0.02, 0.04, 1.0)
const HP_DUMMY_COLOR: Color = Color(0.56, 0.76, 0.46, 1.0)
const HP_CHASER_COLOR: Color = Color(0.86, 0.30, 0.34, 1.0)


class BodyVisualNode extends Node2D:
	func _draw() -> void:
		var p := get_parent() as TestEnemy
		if p != null:
			p._draw_body(self)


@export var is_dummy: bool = false
@export var move_speed: float = 75.0
@export var hit_radius: float = 18.0

var health_comp: HealthComponent
var icd_tracker: IcdTracker
var elemental_comp: ElementalComponent

var _target_player: Node2D = null
var _hit_flash_timer: float = 0.0
var _hit_flash_max: float = 0.14
var _knockback_vel: Vector2 = Vector2.ZERO
var _status_label: Label
var _body_visual: Node2D = null
var _hit_flash_mat: ShaderMaterial = null
var _last_flash_amount: float = -1.0
var _last_rim_electric: float = -1.0
var _last_impact_frame: float = -1.0
var _shudder_timer: float = 0.0
var _shudder_duration: float = 0.0
var _shudder_amp: float = 0.0
var _shudder_dir: Vector2 = Vector2.RIGHT
var _shudder_phase: float = 0.0
var _impact_frame_timer: float = 0.0
var _impact_frame_max: float = 0.034
var _last_body_sig: int = -1
var _last_body_angle: float = NAN
var _last_overlay_sig: int = -1
var _last_status_sig: int = -1
var _grid_registered: bool = false
var _overlay_dirty: bool = false
var _label_dirty: bool = false
var _dot_colors_scratch: PackedColorArray = PackedColorArray()


func _init() -> void:
	_dot_colors_scratch.resize(ElementalComponent.ELEMENT_COUNT + 1)


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	add_to_group("enemies")
	set_notify_transform(true)
	health_comp = get_node_or_null("HealthComponent") as HealthComponent
	icd_tracker = get_node_or_null("IcdTracker") as IcdTracker
	elemental_comp = get_node_or_null("ElementalComponent") as ElementalComponent
	_ensure_body_visual()
	_hit_flash_timer = 0.0
	_hit_flash_max = 0.14
	_last_flash_amount = -1.0
	_last_rim_electric = -1.0
	_last_impact_frame = -1.0
	_reset_impact_shudder()
	_last_body_sig = -1
	_last_body_angle = NAN
	_last_overlay_sig = -1
	_last_status_sig = -1
	_update_hit_flash_shader()
	set_process(false)
	if is_dummy:
		health_comp.max_health = 1000.0
		health_comp.auto_reset_on_zero = true
		hit_radius = 24.0
	else:
		health_comp.max_health = 240.0
		health_comp.auto_reset_on_zero = false
		hit_radius = 16.0

	health_comp.current_health = health_comp.max_health
	health_comp.died.connect(_on_died)
	health_comp.stacks_changed.connect(_on_stacks_changed)
	health_comp.health_changed.connect(_on_health_changed)

	_status_label = Label.new()
	_status_label.position = Vector2(-110.0, -56.0)
	_status_label.size = Vector2(220.0, 32.0)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0, 0.9))
	_status_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.95))
	_status_label.add_theme_constant_override("outline_size", 2)
	if GameManager != null and GameManager.is_tutorial_mode:
		_status_label.visible = false
	add_child(_status_label)

	_refresh_status_label()
	_update_body_redraw_if_needed(true)
	_update_overlay_redraw_if_needed(true)
	if not has_meta("_pool_prewarming") and process_mode != Node.PROCESS_MODE_DISABLED:
		if EnemySpatialGrid != null:
			EnemySpatialGrid.register_enemy(self)
		_grid_registered = true


func _exit_tree() -> void:
	_grid_registered = false
	if EnemySpatialGrid != null:
		EnemySpatialGrid.unregister_enemy(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		if _grid_registered and process_mode != Node.PROCESS_MODE_DISABLED and EnemySpatialGrid != null:
			EnemySpatialGrid.update_enemy_position(self)


func _ensure_body_visual() -> void:
	if _body_visual == null or not is_instance_valid(_body_visual):
		_body_visual = get_node_or_null("BodyVisual") as Node2D
	if _body_visual == null:
		_body_visual = BodyVisualNode.new()
		_body_visual.name = "BodyVisual"
		_body_visual.show_behind_parent = true
		add_child(_body_visual)
	else:
		_body_visual.show_behind_parent = true

	if _body_visual.material is ShaderMaterial:
		_hit_flash_mat = _body_visual.material as ShaderMaterial
	else:
		_hit_flash_mat = ShaderMaterial.new()
		_hit_flash_mat.shader = HIT_FLASH_SHADER
		_body_visual.material = _hit_flash_mat

	if _hit_flash_mat != null:
		_last_flash_amount = -1.0
		_last_rim_electric = -1.0
		_last_impact_frame = -1.0
		_hit_flash_mat.set_shader_parameter("flash_amount", 0.0)
		_hit_flash_mat.set_shader_parameter("rim_electric", 0.0)
		_hit_flash_mat.set_shader_parameter("impact_frame", 0.0)
		_last_flash_amount = 0.0
		_last_rim_electric = 0.0
		_last_impact_frame = 0.0


func _reset_impact_shudder() -> void:
	_shudder_timer = 0.0
	_shudder_duration = 0.0
	_shudder_amp = 0.0
	_shudder_dir = Vector2.RIGHT
	_shudder_phase = 0.0
	_impact_frame_timer = 0.0
	_impact_frame_max = 0.034
	_last_impact_frame = -1.0
	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("impact_frame", 0.0)
		_last_impact_frame = 0.0
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.position = Vector2.ZERO
	set_process(false)


func apply_impact_shudder(
	epicenter: Vector2,
	intensity: float,
	duration: float,
	accent_color: Color = Color(1.0, 0.86, 0.42, 1.0),
	with_impact_frame: bool = false
) -> void:
	if process_mode == Node.PROCESS_MODE_DISABLED:
		return
	var diff := global_position - epicenter
	var dir := diff.normalized() if diff.length_squared() > 0.01 else Vector2.RIGHT
	_shudder_dir = dir
	_shudder_amp = maxf(_shudder_amp, clampf(intensity, 2.0, 12.0))
	var clamped_dur := clampf(duration, 0.03, 0.18)
	_shudder_duration = maxf(_shudder_duration, clamped_dur)
	_shudder_timer = maxf(_shudder_timer, clamped_dur)
	if with_impact_frame:
		_impact_frame_max = 0.034
		_impact_frame_timer = 0.034
		if _hit_flash_mat != null:
			_hit_flash_mat.set_shader_parameter("impact_tint", accent_color)
			_hit_flash_mat.set_shader_parameter("impact_frame", 1.0)
			_last_impact_frame = 1.0
		_update_body_redraw_if_needed(true)
	set_process(true)


func _process(delta: float) -> void:
	if GameManager != null and (GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING):
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.position = Vector2.ZERO
		return

	var unscaled_dt := clampf(delta / maxf(Engine.time_scale, 0.02), 0.0, 0.05)
	if unscaled_dt <= 0.0:
		return

	if _shudder_timer > 0.0:
		_shudder_timer = maxf(0.0, _shudder_timer - unscaled_dt)
		_shudder_phase += unscaled_dt * 115.0
		var decay := clampf(_shudder_timer / maxf(0.001, _shudder_duration), 0.0, 1.0)
		var perp := Vector2(-_shudder_dir.y, _shudder_dir.x)
		var axial := sin(_shudder_phase) * _shudder_amp * decay
		var lateral := cos(_shudder_phase * 1.43) * _shudder_amp * 0.35 * decay
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.position = _shudder_dir * axial + perp * lateral
		if _shudder_timer <= 0.0:
			_shudder_amp = 0.0
			_shudder_duration = 0.0
			if _body_visual != null and is_instance_valid(_body_visual):
				_body_visual.position = Vector2.ZERO

	if _impact_frame_timer > 0.0:
		_impact_frame_timer = maxf(0.0, _impact_frame_timer - unscaled_dt)
		var imp := clampf(_impact_frame_timer / maxf(0.001, _impact_frame_max), 0.0, 1.0) if _impact_frame_timer > 0.0 else 0.0
		if _hit_flash_mat != null and absf(imp - _last_impact_frame) > 0.001:
			_hit_flash_mat.set_shader_parameter("impact_frame", imp)
			_last_impact_frame = imp
			_update_body_redraw_if_needed(true)

	if _shudder_timer <= 0.0 and _impact_frame_timer <= 0.0:
		_shudder_amp = 0.0
		_shudder_duration = 0.0
		if _body_visual != null and is_instance_valid(_body_visual):
			_body_visual.position = Vector2.ZERO
		if _hit_flash_mat != null and _last_impact_frame != 0.0:
			_hit_flash_mat.set_shader_parameter("impact_frame", 0.0)
			_last_impact_frame = 0.0
			_update_body_redraw_if_needed(true)
		set_process(false)


func _update_hit_flash_shader() -> void:
	var shader_changed := false
	if _hit_flash_mat != null:
		var amt := clampf(_hit_flash_timer / maxf(0.01, _hit_flash_max), 0.0, 1.0) if _hit_flash_timer > 0.0 else 0.0
		if absf(amt - _last_flash_amount) > 0.0005:
			_hit_flash_mat.set_shader_parameter("flash_amount", amt)
			_last_flash_amount = amt
			shader_changed = true
		var rim := 0.0
		if elemental_comp != null and elemental_comp.has_aura(ElementalComponent.Element.ELECTRO):
			rim = 0.45
		if health_comp != null and health_comp.shock_stacks > 0:
			rim = maxf(rim, clampf(float(health_comp.shock_stacks) * 0.035, 0.0, 0.65))
		if absf(rim - _last_rim_electric) > 0.0005:
			_hit_flash_mat.set_shader_parameter("rim_electric", rim)
			_last_rim_electric = rim
			shader_changed = true
	if shader_changed:
		_update_body_redraw_if_needed(true)


func _compute_body_visual_sig() -> int:
	var frozen := 1 if (elemental_comp != null and elemental_comp.is_frozen()) else 0
	var flash_on := 1 if _hit_flash_timer > 0.0 else 0
	var imp_on := 1 if _impact_frame_timer > 0.0 else 0
	var dummy_bit := 1 if is_dummy else 0
	var rim_q := clampi(int(round(_last_rim_electric * 1000.0)), 0, 2047) if _last_rim_electric >= 0.0 else 0
	return frozen | (flash_on << 1) | (dummy_bit << 2) | (imp_on << 3) | (rim_q << 4)


func _update_body_redraw_if_needed(force_redraw: bool = false) -> void:
	if _body_visual == null or not is_instance_valid(_body_visual):
		return
	var cur_sig := _compute_body_visual_sig()
	var cur_angle := -PI * 0.5
	if not is_dummy and velocity.length_squared() > 1.0:
		cur_angle = velocity.angle()
	var angle_changed := is_nan(_last_body_angle) or absf(cur_angle - _last_body_angle) > 0.002
	if force_redraw or cur_sig != _last_body_sig or angle_changed:
		_last_body_sig = cur_sig
		_last_body_angle = cur_angle
		_body_visual.queue_redraw()


func _compute_overlay_visual_sig() -> int:
	var sig := 0
	if elemental_comp != null:
		sig = elemental_comp.get_aura_mask() & 0xFF
		if elemental_comp.is_frozen():
			sig |= (1 << 8)
		if elemental_comp.has_quicken():
			sig |= (1 << 9)
	if is_dummy:
		sig |= (1 << 10)
	if health_comp != null:
		var hp_q := int(round(health_comp.current_health * 10.0)) & 0xFFFFFFFF
		sig |= (hp_q << 16)
	return sig


func _update_overlay_redraw_if_needed(force_redraw: bool = false) -> void:
	var cur_sig := _compute_overlay_visual_sig()
	var animated := elemental_comp != null and elemental_comp.needs_animated_aura_redraw()
	if force_redraw or animated or cur_sig != _last_overlay_sig:
		_last_overlay_sig = cur_sig
		queue_redraw()


func _physics_process(delta: float) -> void:
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
	_update_hit_flash_shader()

	if _knockback_vel.length_squared() > 1.0:
		_knockback_vel = _knockback_vel.move_toward(Vector2.ZERO, 960.0 * delta)
	else:
		_knockback_vel = Vector2.ZERO

	if not is_dummy:
		var speed_mult := elemental_comp.get_move_speed_multiplier() if elemental_comp != null else 1.0
		var chase_vel := Vector2.ZERO
		if speed_mult > 0.0:
			if _target_player == null or not is_instance_valid(_target_player) or _target_player.is_queued_for_deletion():
				var tree := get_tree()
				_target_player = tree.get_first_node_in_group("player") as Node2D if tree != null else null
			if _target_player != null:
				var to_player := _target_player.global_position - global_position
				var dist_sq := to_player.length_squared()
				if dist_sq > 676.0:
					chase_vel = (to_player / sqrt(dist_sq)) * move_speed * speed_mult
		velocity = chase_vel + _knockback_vel
		if velocity.length_squared() > 0.01:
			move_and_slide()
			if _grid_registered and EnemySpatialGrid != null:
				EnemySpatialGrid.update_enemy_position(self)

	_refresh_status_label()
	_update_body_redraw_if_needed(false)
	_update_overlay_redraw_if_needed(_overlay_dirty)
	_overlay_dirty = false
	_label_dirty = false


func get_hit_radius() -> float:
	return hit_radius


func apply_knockback(impulse: Vector2) -> void:
	if is_dummy:
		return
	_knockback_vel += impulse


func apply_rope_tick(raw_dmg: float, hit_nodes: int) -> void:
	var icd_ok := false
	if elemental_comp != null:
		var fast_res := elemental_comp.apply_element_fast(ElementalComponent.Element.ELECTRO, 1.0, "arc_rope", false, self)
		icd_ok = (fast_res >= 0)
	else:
		icd_ok = icd_tracker.check_and_consume("arc_rope")
	_hit_flash_timer = 0.08
	_hit_flash_max = 0.08
	_update_hit_flash_shader()
	health_comp.apply_electro_damage(raw_dmg, mini(2, hit_nodes), false, icd_ok)


func apply_lightning_strike(raw_dmg: float) -> void:
	# 准闭合落雷拥有独立无 ICD 特权，必定挂强雷 (2U) 并叠加 2 层导电降抗
	if elemental_comp != null:
		elemental_comp.apply_element_fast(ElementalComponent.Element.ELECTRO, 2.0, "lightning_zone", true, self)
	_hit_flash_timer = 0.14
	_hit_flash_max = 0.14
	_update_hit_flash_shader()
	health_comp.apply_electro_damage(raw_dmg, 2, true, true)


func _on_died() -> void:
	_reset_impact_shudder()
	if not is_dummy and _grid_registered:
		_grid_registered = false
		if EnemySpatialGrid != null:
			EnemySpatialGrid.unregister_enemy(self)
	EventBus.enemy_killed.emit(global_position)
	queue_free()


func _on_stacks_changed(_stacks: int, _res: float) -> void:
	_refresh_status_label()


func _on_health_changed(_cur: float, _max_hp: float) -> void:
	_overlay_dirty = true
	_label_dirty = true


func _refresh_status_label() -> void:
	if _status_label == null or health_comp == null or icd_tracker == null:
		return
	var res_pct := int(round(health_comp.get_effective_electro_res() * 100.0))
	var icd_info := icd_tracker.get_debug_info("arc_rope")
	var icd_hits := int(icd_info["hit_count"])
	var aura_mask := elemental_comp.get_aura_mask() if elemental_comp != null else 0
	var is_frz := elemental_comp != null and elemental_comp.is_frozen()
	var is_qck := elemental_comp != null and elemental_comp.has_quicken()
	var is_brn := elemental_comp != null and elemental_comp.burning_timer > 0.0
	var sig := ((res_pct + 1024) & 0xFFF) \
		| ((clampi(health_comp.shock_stacks, 0, 255)) << 12) \
		| ((clampi(icd_hits, 0, 255)) << 20) \
		| ((1 if is_dummy else 0) << 28) \
		| ((aura_mask & 0xFF) << 29) \
		| ((1 if is_frz else 0) << 37) \
		| ((1 if is_qck else 0) << 38) \
		| ((1 if is_brn else 0) << 39)
	if sig == _last_status_sig:
		return
	_last_status_sig = sig

	var tag := "木桩 " if is_dummy else ""
	var base_text := "%sRES %d%% | 层%d | ICD %d/3" % [
		tag,
		res_pct,
		health_comp.shock_stacks,
		icd_hits,
	]

	var tags: Array[String] = []
	if elemental_comp != null:
		var active_elems := elemental_comp.get_active_elements()
		if not active_elems.is_empty():
			var names: Array[String] = []
			for elem in active_elems:
				names.append(ElementalComponent.get_element_name(elem))
			tags.append("[" + "/".join(names) + "]")
		if is_frz:
			tags.append("[冻结]")
		if is_qck:
			tags.append("[激化]")
		if is_brn:
			tags.append("[燃烧]")

	if not tags.is_empty():
		base_text += " " + " ".join(tags)
	_status_label.text = base_text


func _draw_body(canvas: Node2D = self) -> void:
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	canvas.draw_set_transform(Vector2(0.0, hit_radius * 0.72), 0.0, Vector2(1.0, 0.52))
	canvas.draw_circle(Vector2.ZERO, hit_radius * 0.95, Color(0.03, 0.02, 0.04, 0.36))
	canvas.draw_set_transform(Vector2.ZERO)

	var ink_col := Color(0.07, 0.06, 0.09, 1.0)
	if is_dummy:
		var rect := Rect2(Vector2(-hit_radius, -hit_radius), Vector2(hit_radius * 2.0, hit_radius * 2.0))
		var fill_col := Color(0.48, 0.78, 0.92, 0.96) if frozen else Color(0.56, 0.44, 0.32, 0.95)
		canvas.draw_rect(rect, fill_col, true)
		var inner_rect := Rect2(Vector2(-hit_radius * 0.55, -hit_radius * 0.55), Vector2(hit_radius * 1.10, hit_radius * 1.10))
		canvas.draw_rect(inner_rect, Color(0.76, 0.64, 0.48, 0.85), false, 2.0)
		var border_col := Color(0.28, 0.56, 0.72, 1.0) if frozen else ink_col
		canvas.draw_rect(rect, border_col, false, 2.5)
	else:
		var angle := velocity.angle() if velocity.length_squared() > 1.0 else -PI * 0.5
		var fill_col := Color(0.48, 0.78, 0.92, 0.96) if frozen else Color(0.84, 0.28, 0.32, 0.95)
		var outline_col := Color(0.28, 0.56, 0.72, 1.0) if frozen else ink_col
		canvas.draw_circle(Vector2.ZERO, hit_radius * 0.95, fill_col)
		canvas.draw_arc(Vector2.ZERO, hit_radius * 0.95, 0.0, TAU, 20, outline_col, 2.4)
		var eye_l := Vector2(hit_radius * 0.40, -hit_radius * 0.28).rotated(angle)
		var eye_r := Vector2(hit_radius * 0.40, hit_radius * 0.28).rotated(angle)
		canvas.draw_circle(eye_l, 2.0, Color(0.96, 0.92, 0.56, 1.0))
		canvas.draw_circle(eye_r, 2.0, Color(0.96, 0.92, 0.56, 1.0))


func _draw() -> void:
	var aura_mask := elemental_comp.get_aura_mask() if elemental_comp != null else 0
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	var quickened := elemental_comp != null and elemental_comp.has_quicken()

	var primary_elem := 0
	var dot_count := 0
	if aura_mask != 0 and elemental_comp != null:
		for elem in range(1, ElementalComponent.ELEMENT_COUNT):
			if (aura_mask & (1 << elem)) != 0 and elemental_comp.get_aura_gauge(elem) > ElementalComponent.AURA_EPSILON:
				if primary_elem == 0:
					primary_elem = elem
				else:
					_dot_colors_scratch[dot_count] = ElementalComponent.get_element_color(elem)
					dot_count += 1

	if primary_elem != 0:
		var primary_col := ElementalComponent.get_element_color(primary_elem)
		primary_col.a = 0.55
		draw_arc(Vector2.ZERO, hit_radius + 5.0, 0.0, TAU, 24, primary_col, 1.4)

	if quickened:
		_dot_colors_scratch[dot_count] = QUICKEN_DOT_COLOR
		dot_count += 1

	if dot_count > 0:
		var spacing := 9.0
		var start_x := -0.5 * float(dot_count - 1) * spacing
		var dot_y := hit_radius + 7.5
		for i in range(dot_count):
			draw_circle(Vector2(start_x + float(i) * spacing, dot_y), 3.2, _dot_colors_scratch[i])

	# 冻结冰晶描边提示
	if frozen:
		draw_arc(Vector2.ZERO, hit_radius + 3.0, 0.0, TAU, 6, FROZEN_ARC_COLOR, 1.8)

	# 头顶血条
	var bar_w := 44.0
	var bar_h := 5.0
	var bar_pos := Vector2(-bar_w * 0.5, -hit_radius - 14.0)
	var bg_rect := Rect2(bar_pos, Vector2(bar_w, bar_h))
	draw_rect(bg_rect, HP_BG_COLOR, true)
	var hp_ratio := clampf(health_comp.current_health / maxf(1.0, health_comp.max_health), 0.0, 1.0)
	var hp_col := HP_DUMMY_COLOR if is_dummy else HP_CHASER_COLOR
	draw_rect(Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)), hp_col, true)
	draw_rect(bg_rect, HP_BORDER_COLOR, false, 1.2)
