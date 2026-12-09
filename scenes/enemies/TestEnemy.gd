class_name TestEnemy
extends CharacterBody2D
## Stage 1/2 测试敌人：支持「高血量测试木桩」与「红三角追逐者」、高等元素附着渲染与击退/冻结/减速。

const HIT_FLASH_SHADER_PATH: String = "res://shaders/hit_flash.gdshader"


class BodyVisualNode extends Node2D:
	func _draw() -> void:
		var p := get_parent()
		if p != null and p.has_method("_draw_body"):
			p.call("_draw_body", self)


@export var is_dummy: bool = false
@export var move_speed: float = 75.0
@export var hit_radius: float = 18.0

@onready var health_comp: HealthComponent = $HealthComponent
@onready var icd_tracker: IcdTracker = $IcdTracker
@onready var elemental_comp: ElementalComponent = $ElementalComponent

var _target_player: Node2D = null
var _hit_flash_timer: float = 0.0
var _hit_flash_max: float = 0.14
var _knockback_vel: Vector2 = Vector2.ZERO
var _status_label: Label
var _body_visual: Node2D = null
var _hit_flash_mat: ShaderMaterial = null


func _ready() -> void:
	add_to_group("enemies")
	_ensure_body_visual()
	_hit_flash_timer = 0.0
	_hit_flash_max = 0.14
	_update_hit_flash_shader()
	if is_dummy:
		health_comp.max_health = 1000.0
		health_comp.auto_reset_on_zero = true
		hit_radius = 24.0
	else:
		health_comp.max_health = 160.0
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
	add_child(_status_label)

	_refresh_status_label()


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
		if ResourceLoader.exists(HIT_FLASH_SHADER_PATH):
			_hit_flash_mat.shader = load(HIT_FLASH_SHADER_PATH) as Shader
		_body_visual.material = _hit_flash_mat

	if _hit_flash_mat != null:
		_hit_flash_mat.set_shader_parameter("flash_amount", 0.0)
		_hit_flash_mat.set_shader_parameter("rim_electric", 0.0)


func _update_hit_flash_shader() -> void:
	if _hit_flash_mat != null:
		var amt := clampf(_hit_flash_timer / maxf(0.01, _hit_flash_max), 0.0, 1.0) if _hit_flash_timer > 0.0 else 0.0
		_hit_flash_mat.set_shader_parameter("flash_amount", amt)
		var rim := 0.0
		if elemental_comp != null and elemental_comp.has_aura(ElementalComponent.Element.ELECTRO):
			rim = 0.45
		if health_comp != null and health_comp.shock_stacks > 0:
			rim = maxf(rim, clampf(float(health_comp.shock_stacks) * 0.035, 0.0, 0.65))
		_hit_flash_mat.set_shader_parameter("rim_electric", rim)
	if _body_visual != null and is_instance_valid(_body_visual):
		_body_visual.queue_redraw()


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
			if _target_player == null or not is_instance_valid(_target_player):
				_target_player = get_tree().get_first_node_in_group("player") as Node2D
			if _target_player != null:
				var to_player := _target_player.global_position - global_position
				var dist := to_player.length()
				if dist > 26.0:
					chase_vel = (to_player / dist) * move_speed * speed_mult
		velocity = chase_vel + _knockback_vel
		move_and_slide()

	_refresh_status_label()
	queue_redraw()


func get_hit_radius() -> float:
	return hit_radius


func apply_knockback(impulse: Vector2) -> void:
	if is_dummy:
		return
	_knockback_vel += impulse


func apply_rope_tick(raw_dmg: float, hit_nodes: int) -> void:
	var icd_ok := false
	if elemental_comp != null:
		var res := elemental_comp.apply_element(ElementalComponent.Element.ELECTRO, 1.0, "arc_rope", false, self)
		icd_ok = bool(res.get("icd_passed", false))
	else:
		icd_ok = icd_tracker.check_and_consume("arc_rope")
	_hit_flash_timer = 0.08
	_hit_flash_max = 0.08
	_update_hit_flash_shader()
	health_comp.apply_electro_damage(raw_dmg, mini(2, hit_nodes), false, icd_ok)


func apply_lightning_strike(raw_dmg: float) -> void:
	# 准闭合落雷拥有独立无 ICD 特权，必定挂强雷 (2U) 并叠加 2 层导电降抗
	if elemental_comp != null:
		elemental_comp.apply_element(ElementalComponent.Element.ELECTRO, 2.0, "lightning_zone", true, self)
	_hit_flash_timer = 0.14
	_hit_flash_max = 0.14
	_update_hit_flash_shader()
	health_comp.apply_electro_damage(raw_dmg, 2, true, true)


func _on_died() -> void:
	EventBus.enemy_killed.emit(global_position)
	queue_free()


func _on_stacks_changed(_stacks: int, _res: float) -> void:
	_refresh_status_label()


func _on_health_changed(_cur: float, _max_hp: float) -> void:
	_refresh_status_label()


func _refresh_status_label() -> void:
	if _status_label == null:
		return
	var res_pct := int(round(health_comp.get_effective_electro_res() * 100.0))
	var icd_info := icd_tracker.get_debug_info("arc_rope")
	var tag := "木桩 " if is_dummy else ""
	var base_text := "%sRES %d%% | 层%d | ICD %d/3" % [
		tag,
		res_pct,
		health_comp.shock_stacks,
		int(icd_info["hit_count"]),
	]

	var tags: Array[String] = []
	if elemental_comp != null:
		var active_elems := elemental_comp.get_active_elements()
		if not active_elems.is_empty():
			var names: Array[String] = []
			for elem in active_elems:
				names.append(ElementalComponent.get_element_name(elem))
			tags.append("[" + "/".join(names) + "]")
		if elemental_comp.is_frozen():
			tags.append("[冻结]")
		if elemental_comp.has_quicken():
			tags.append("[激化]")
		if elemental_comp.burning_timer > 0.0:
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
	var active_elems: Array[int] = []
	if elemental_comp != null:
		active_elems = elemental_comp.get_active_elements()
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	var quickened := elemental_comp != null and elemental_comp.has_quicken()

	if not active_elems.is_empty():
		var primary_col := ElementalComponent.get_element_color(active_elems[0])
		primary_col.a = 0.55
		draw_arc(Vector2.ZERO, hit_radius + 5.0, 0.0, TAU, 24, primary_col, 1.4)

	var dot_colors: Array[Color] = []
	for i in range(1, active_elems.size()):
		dot_colors.append(ElementalComponent.get_element_color(active_elems[i]))
	if quickened:
		dot_colors.append(Color(0.35, 0.92, 0.48, 0.95))

	if not dot_colors.is_empty():
		var spacing := 9.0
		var start_x := -0.5 * float(dot_colors.size() - 1) * spacing
		var dot_y := hit_radius + 7.5
		for i in range(dot_colors.size()):
			draw_circle(Vector2(start_x + float(i) * spacing, dot_y), 3.2, dot_colors[i])

	# 冻结冰晶描边提示
	if frozen:
		draw_arc(Vector2.ZERO, hit_radius + 3.0, 0.0, TAU, 6, Color(0.65, 0.94, 1.0, 0.85), 1.8)

	# 头顶血条
	var bar_w := 44.0
	var bar_h := 5.0
	var bar_pos := Vector2(-bar_w * 0.5, -hit_radius - 14.0)
	var bg_rect := Rect2(bar_pos, Vector2(bar_w, bar_h))
	draw_rect(bg_rect, Color(0.08, 0.07, 0.10, 0.92), true)
	var hp_ratio := clampf(health_comp.current_health / maxf(1.0, health_comp.max_health), 0.0, 1.0)
	var hp_col := Color(0.56, 0.76, 0.46, 1.0) if is_dummy else Color(0.86, 0.30, 0.34, 1.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)), hp_col, true)
	draw_rect(bg_rect, Color(0.03, 0.02, 0.04, 1.0), false, 1.2)
