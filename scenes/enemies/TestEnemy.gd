class_name TestEnemy
extends CharacterBody2D
## Stage 1/2 测试敌人：支持「高血量测试木桩」与「红三角追逐者」、高等元素附着渲染与击退/冻结/减速。

@export var is_dummy: bool = false
@export var move_speed: float = 95.0
@export var hit_radius: float = 18.0

@onready var health_comp: HealthComponent = $HealthComponent
@onready var icd_tracker: IcdTracker = $IcdTracker
@onready var elemental_comp: ElementalComponent = $ElementalComponent

var _target_player: Node2D = null
var _hit_flash_timer: float = 0.0
var _knockback_vel: Vector2 = Vector2.ZERO
var _status_label: Label


func _ready() -> void:
	add_to_group("enemies")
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


func _physics_process(delta: float) -> void:
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)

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
	health_comp.apply_electro_damage(raw_dmg, mini(2, hit_nodes), false, icd_ok)


func apply_lightning_strike(raw_dmg: float) -> void:
	# 准闭合落雷拥有独立无 ICD 特权，必定挂强雷 (2U) 并叠加 2 层导电降抗
	if elemental_comp != null:
		elemental_comp.apply_element(ElementalComponent.Element.ELECTRO, 2.0, "lightning_zone", true, self)
	_hit_flash_timer = 0.14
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


func _draw() -> void:
	var active_elems: Array[int] = []
	if elemental_comp != null:
		active_elems = elemental_comp.get_active_elements()
	var frozen := elemental_comp != null and elemental_comp.is_frozen()
	var quickened := elemental_comp != null and elemental_comp.has_quicken()

	# 多元素同心附着光环（支持水雷共存双环等）
	for i in range(active_elems.size()):
		var elem := active_elems[i]
		var col := ElementalComponent.get_element_color(elem)
		col.a = 0.80
		draw_arc(Vector2.ZERO, hit_radius + 7.0 + float(i) * 4.5, 0.0, TAU, 26, col, 2.0)

	if quickened:
		draw_arc(Vector2.ZERO, hit_radius + 7.0 + float(active_elems.size()) * 4.5, 0.0, TAU, 20, Color(0.55, 2.4, 0.85, 0.72), 1.6)

	# 几何体本体
	if is_dummy:
		var rect := Rect2(Vector2(-hit_radius, -hit_radius), Vector2(hit_radius * 2.0, hit_radius * 2.0))
		var fill_col := Color(2.5, 2.5, 2.5, 1.0) if _hit_flash_timer > 0.0 else (Color(0.55, 1.65, 2.4, 0.95) if frozen else Color(0.28, 0.48, 0.72, 0.95))
		draw_rect(rect, fill_col, true)
		var border_col := Color(0.95, 2.4, 3.1, 1.0) if frozen else Color(0.75, 1.45, 2.5, 1.0)
		draw_rect(rect, border_col, false, 2.5)
	else:
		var angle := velocity.angle() if velocity.length_squared() > 1.0 else -PI * 0.5
		var pts := PackedVector2Array([
			Vector2(hit_radius + 4.0, 0.0).rotated(angle),
			Vector2(-hit_radius, hit_radius * 0.85).rotated(angle),
			Vector2(-hit_radius, -hit_radius * 0.85).rotated(angle),
		])
		var fill_col := Color(2.8, 2.8, 2.8, 1.0) if _hit_flash_timer > 0.0 else (Color(0.7, 2.0, 2.9, 0.95) if frozen else Color(2.2, 0.32, 0.42, 0.95))
		draw_colored_polygon(pts, fill_col)
		var outline_col := Color(1.1, 2.5, 3.2, 1.0) if frozen else Color(2.8, 0.75, 0.85, 1.0)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), outline_col, 2.0)

	# 冻结冰晶描边提示
	if frozen:
		draw_arc(Vector2.ZERO, hit_radius + 3.0, 0.0, TAU, 6, Color(0.85, 2.4, 3.2, 0.9), 2.2)

	# 头顶血条
	var bar_w := 44.0
	var bar_h := 5.0
	var bar_pos := Vector2(-bar_w * 0.5, -hit_radius - 14.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.1, 0.12, 0.18, 0.9), true)
	var hp_ratio := clampf(health_comp.current_health / maxf(1.0, health_comp.max_health), 0.0, 1.0)
	var hp_col := Color(0.35, 1.8, 2.8, 1.0) if is_dummy else Color(2.2, 0.45, 0.55, 1.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)), hp_col, true)
