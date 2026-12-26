class_name ElementalPylon
extends Node2D
## 五大元素桩（火/水/冰/草/风）：4 格充能环、0.45s 防抖、满 4 格终极爆发后 8s 重置，支持野生安全点位部署。

const PylonAbilitiesScript := preload("res://scenes/world/pylon/PylonAbilities.gd")
const PylonWildSpawnerScript := preload("res://scenes/world/pylon/PylonWildSpawner.gd")
const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const ALTAR_COLOR: Color = Color(0.20, 0.18, 0.24, 0.96)
const SHADOW_COLOR: Color = Color(0.03, 0.02, 0.04, 0.36)
const RING_UNLIT_COLOR: Color = Color(0.24, 0.22, 0.28, 0.55)

@export var element: int = ElementalComponent.Element.PYRO
@export var is_wild: bool = true
@export var max_charges: int = 4
@export var charge_debounce: float = 0.45
@export var reset_cooldown: float = 8.0
@export var interact_radius: float = 48.0

var charges: int = 0
var _debounce_timer: float = 0.0
var _cooldown_timer: float = 0.0
var frost_seed_buff_timer: float = 0.0
var lush_buff_timer: float = 0.0

var _anim_time: float = 0.0
var _pulse_timer: float = 0.0
var _ult_flash_timer: float = 0.0
var _last_normal_blast_count: int = 0
var is_marked_for_replace: bool = false:
	set(value):
		if is_marked_for_replace != value:
			is_marked_for_replace = value
			queue_redraw()
var is_pair_preview: bool = false:
	set(value):
		if is_pair_preview != value:
			is_pair_preview = value
			queue_redraw()
var pair_preview_color: Color = Color(0.55, 0.88, 1.0, 1.0):
	set(value):
		if not pair_preview_color.is_equal_approx(value):
			pair_preview_color = value
			if is_pair_preview:
				queue_redraw()
var _blast_vfx: Array[Dictionary] = []
var _core_glow_sprite: Sprite2D = null
var _altar_poly: PackedVector2Array = PackedVector2Array()
var _altar_loop: PackedVector2Array = PackedVector2Array()
var _core_poly: PackedVector2Array = PackedVector2Array()
var _core_loop: PackedVector2Array = PackedVector2Array()
var _ring_pts: Array[PackedVector2Array] = []
var _cached_ring_eff_max: int = -1
var _last_drawn_core_r: float = -1.0

var _abilities := PylonAbilitiesScript.new()


func _init() -> void:
	_altar_poly.resize(8)
	_altar_loop.resize(9)
	for i in range(8):
		var a := (TAU / 8.0) * float(i) + PI / 8.0
		var pt := Vector2.from_angle(a) * 18.0
		_altar_poly[i] = pt
		_altar_loop[i] = pt
	_altar_loop[8] = _altar_poly[0]
	_core_poly.resize(4)
	_core_loop.resize(5)


func _ready() -> void:
	add_to_group("pylons")
	z_index = 6
	_ensure_core_glow_sprite()
	_update_core_glow_sprite()
	queue_redraw()


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var was_animating := (
		charges > 0
		or _cooldown_timer > 0.0
		or _pulse_timer > 0.0
		or _ult_flash_timer > 0.0
		or lush_buff_timer > 0.0
		or is_marked_for_replace
		or is_pair_preview
		or not _blast_vfx.is_empty()
	)
	_anim_time += delta
	if _debounce_timer > 0.0:
		_debounce_timer = maxf(0.0, _debounce_timer - delta)
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
	if frost_seed_buff_timer > 0.0:
		frost_seed_buff_timer = maxf(0.0, frost_seed_buff_timer - delta)
	if lush_buff_timer > 0.0:
		lush_buff_timer = maxf(0.0, lush_buff_timer - delta)
	if _pulse_timer > 0.0:
		_pulse_timer = maxf(0.0, _pulse_timer - delta)
	if _ult_flash_timer > 0.0:
		_ult_flash_timer = maxf(0.0, _ult_flash_timer - delta)
	for i in range(_blast_vfx.size() - 1, -1, -1):
		_blast_vfx[i]["ttl"] = float(_blast_vfx[i]["ttl"]) - delta
		if float(_blast_vfx[i]["ttl"]) <= 0.0:
			_blast_vfx.remove_at(i)

	var is_animating := (
		charges > 0
		or _cooldown_timer > 0.0
		or _pulse_timer > 0.0
		or _ult_flash_timer > 0.0
		or lush_buff_timer > 0.0
		or is_marked_for_replace
		or is_pair_preview
		or not _blast_vfx.is_empty()
	)
	var cur_eff_max := get_effective_max_charges()
	if is_animating or was_animating or cur_eff_max != _cached_ring_eff_max:
		_update_core_glow_sprite()
		queue_redraw()


func setup(p_element: int, p_is_wild: bool = true) -> void:
	element = p_element
	is_wild = p_is_wild
	charges = 0
	_debounce_timer = 0.0
	_cooldown_timer = 0.0
	frost_seed_buff_timer = 0.0
	lush_buff_timer = 0.0
	_pulse_timer = 0.0
	_ult_flash_timer = 0.0
	_last_normal_blast_count = 0
	is_marked_for_replace = false
	is_pair_preview = false
	pair_preview_color = Color(0.55, 0.88, 1.0, 1.0)
	_blast_vfx.clear()
	_ensure_core_glow_sprite()
	_update_core_glow_sprite()
	queue_redraw()


func is_on_cooldown() -> bool:
	return _cooldown_timer > 0.0


func receive_electro_hit(_source_id: String, _is_lightning: bool = false) -> bool:
	if not is_inside_tree():
		return false
	if is_on_cooldown() or _debounce_timer > 0.0:
		return false
	_debounce_timer = charge_debounce
	_apply_reaction_charge()
	return true


func receive_anemo_hit(_wind_node: Node = null) -> int:
	if not is_on_cooldown() and _debounce_timer <= 0.0:
		_debounce_timer = charge_debounce
		_apply_reaction_charge()

	if element in [
		ElementalComponent.Element.PYRO,
		ElementalComponent.Element.HYDRO,
		ElementalComponent.Element.CRYO,
		ElementalComponent.Element.ELECTRO,
	]:
		ReactionResolver.trigger_swirl_at_point(global_position, element, 140.0)
		return element
	return ElementalComponent.Element.NONE


func get_effective_max_charges() -> int:
	if element == ElementalComponent.Element.HYDRO and GameManager != null and GameManager.has_upgrade("elem_lunar_resonance"):
		return 3
	return max_charges


func add_charge(amount: int) -> void:
	if amount <= 0 or is_on_cooldown():
		return
	var eff_max := get_effective_max_charges()
	charges += amount
	_pulse_timer = 0.25
	if charges >= eff_max:
		_trigger_ultimate_and_reset()
	else:
		EventBus.pylon_charged.emit(self, charges, eff_max, false)
	_update_core_glow_sprite()
	queue_redraw()


func _apply_reaction_charge() -> void:
	var eff_max := get_effective_max_charges()
	charges += 1
	_pulse_timer = 0.30
	if charges >= eff_max:
		_trigger_ultimate_and_reset()
	else:
		EventBus.pylon_charged.emit(self, charges, eff_max, false)
		_execute_normal()
	_update_core_glow_sprite()
	queue_redraw()


func _trigger_ultimate_and_reset() -> void:
	var eff_max := get_effective_max_charges()
	EventBus.pylon_charged.emit(self, eff_max, eff_max, true)
	_ult_flash_timer = 0.55
	_execute_ultimate()
	charges = 0
	_cooldown_timer = reset_cooldown
	_update_core_glow_sprite()


func _ensure_core_glow_sprite() -> void:
	if _core_glow_sprite == null or not is_instance_valid(_core_glow_sprite):
		_core_glow_sprite = get_node_or_null("CoreGlowSprite") as Sprite2D
	if _core_glow_sprite == null:
		var elem_col := ElementalComponent.get_element_color(element)
		if VFXManager != null and VFXManager.has_method("create_soft_glow_sprite"):
			_core_glow_sprite = VFXManager.create_soft_glow_sprite(elem_col, 58.0, 0.18)
		else:
			_core_glow_sprite = Sprite2D.new()
			var mat := CanvasItemMaterial.new()
			mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			_core_glow_sprite.material = mat
			_core_glow_sprite.modulate = Color(elem_col.r, elem_col.g, elem_col.b, 0.18)
		_core_glow_sprite.name = "CoreGlowSprite"
		_core_glow_sprite.position = Vector2.ZERO
		_core_glow_sprite.show_behind_parent = true
		add_child(_core_glow_sprite)
	else:
		_core_glow_sprite.show_behind_parent = true


func _update_core_glow_sprite() -> void:
	if _core_glow_sprite == null or not is_instance_valid(_core_glow_sprite):
		return
	var elem_col := ElementalComponent.get_element_color(element)
	var base_scale := 58.0 / 64.0
	if _ult_flash_timer > 0.0:
		var ratio := clampf(_ult_flash_timer / 0.55, 0.0, 1.0)
		var alpha := clampf(0.28 * ratio, 0.0, 0.30)
		var pulse := 1.24 + (1.0 - ratio) * 0.36 + sin(_anim_time * 18.0) * 0.05
		_core_glow_sprite.visible = true
		_core_glow_sprite.modulate = Color(elem_col.r, elem_col.g, elem_col.b, alpha)
		_core_glow_sprite.scale = Vector2.ONE * (base_scale * pulse)
	elif is_on_cooldown() or charges <= 0:
		_core_glow_sprite.visible = false
	else:
		var eff_max := maxi(1, get_effective_max_charges())
		var fill_t := 1.0 if eff_max <= 1 else clampf(float(charges - 1) / float(eff_max - 1), 0.0, 1.0)
		var alpha := clampf(lerpf(0.12, 0.24, fill_t), 0.12, 0.24)
		var pulse := 1.0 + sin(_anim_time * 4.5) * 0.08
		var size_mult := 0.88 + 0.28 * fill_t
		_core_glow_sprite.visible = true
		_core_glow_sprite.modulate = Color(elem_col.r, elem_col.g, elem_col.b, alpha)
		_core_glow_sprite.scale = Vector2.ONE * (base_scale * size_mult * pulse)


func _execute_normal() -> void:
	_abilities.execute_normal(self, element)


func _execute_ultimate() -> void:
	_abilities.execute_ultimate(self, element)


func _get_enemies() -> Array:
	if not is_inside_tree() or EnemySpatialGrid == null:
		return []
	return EnemySpatialGrid.get_active_enemies()


static func spawn_wild_pylons(
	parent: Node,
	count: int,
	half_w: float,
	half_h: float,
	avoid_points: Array[Vector2]
) -> Array[ElementalPylon]:
	return spawn_wild_pylons_with_config(parent, count, half_w, half_h, avoid_points, [], [])


static func spawn_wild_pylons_with_config(
	parent: Node,
	count: int,
	half_w: float,
	half_h: float,
	avoid_points: Array,
	obstacle_rects: Array = [],
	element_pool: Array = []
) -> Array[ElementalPylon]:
	var raw := PylonWildSpawnerScript.spawn_wild_pylons_with_config(
		parent,
		count,
		half_w,
		half_h,
		avoid_points,
		obstacle_rects,
		element_pool,
		ElementalPylon
	)
	var typed: Array[ElementalPylon] = []
	for p in raw:
		var ep := p as ElementalPylon
		if ep != null:
			typed.append(ep)
	return typed


func _rebuild_ring_pts(eff_max: int) -> void:
	_cached_ring_eff_max = eff_max
	_ring_pts.clear()
	var ring_radius := 28.0
	var gap := 0.16
	var seg_span := (TAU / float(eff_max)) - gap
	var seg_steps := 12
	for i in range(eff_max):
		var start_ang := -PI * 0.5 + float(i) * (TAU / float(eff_max)) + gap * 0.5
		var pts := PackedVector2Array()
		pts.resize(seg_steps + 1)
		for s in range(seg_steps + 1):
			var ang := start_ang + seg_span * (float(s) / float(seg_steps))
			pts[s] = Vector2.from_angle(ang) * ring_radius
		_ring_pts.append(pts)


func _draw() -> void:
	var elem_col := ElementalComponent.get_element_color(element)
	var on_cd := is_on_cooldown()
	var body_col := Color(elem_col.r * 0.40, elem_col.g * 0.40, elem_col.b * 0.40, 0.85) if on_cd else elem_col

	# 1. 椭圆落地投影与八边形深石祭坛底座
	draw_set_transform(Vector2(0.0, 12.0), 0.0, Vector2(1.0, 0.52))
	draw_circle(Vector2.ZERO, 17.0, SHADOW_COLOR)
	draw_set_transform(Vector2.ZERO)

	draw_colored_polygon(_altar_poly, ALTAR_COLOR)
	draw_polyline(_altar_loop, INK_COLOR, 2.0)

	# 自建桩底座古铜金铆钉外框（置于底座层、充能环内侧 r <= 21.7px，绝不压盖 r=28px 充能环）
	if not is_wild:
		var bronze := Color(0.86, 0.68, 0.36, 0.96)
		var frame_rect := Rect2(Vector2(-13.2, -13.2), Vector2(26.4, 26.4))
		draw_rect(frame_rect, INK_COLOR, false, 3.4)
		draw_rect(frame_rect, bronze, false, 1.6)
		for rx in [-13.2, 13.2]:
			for ry in [-13.2, 13.2]:
				var rivet_pos := Vector2(rx, ry)
				draw_circle(rivet_pos, 3.0, INK_COLOR)
				draw_circle(rivet_pos, 1.9, bronze)

	# 48px 磁吸感应外圈（低透明度不刺眼）
	var snap_alpha := 0.10 if not on_cd else 0.05
	draw_arc(Vector2.ZERO, interact_radius, 0.0, TAU, 36, Color(elem_col.r, elem_col.g, elem_col.b, snap_alpha), 1.0)

	# 4 格充能环（月相共鸣下水桩为 3 格）
	var eff_max := get_effective_max_charges()
	if eff_max != _cached_ring_eff_max:
		_rebuild_ring_pts(eff_max)
	for i in range(eff_max):
		var lit := i < charges and not on_cd
		var seg_col := body_col if lit else RING_UNLIT_COLOR
		var width := 3.5 if lit else 1.8
		draw_polyline(_ring_pts[i], seg_col, width, true)

	# 冷却进度内环
	if on_cd:
		var cd_ratio := clampf(1.0 - (_cooldown_timer / maxf(0.01, reset_cooldown)), 0.0, 1.0)
		draw_arc(Vector2.ZERO, 21.0, -PI * 0.5, -PI * 0.5 + TAU * cd_ratio, 24, Color(0.68, 0.72, 0.78, 0.75), 1.8)

	# 终极闪光环
	if _ult_flash_timer > 0.0:
		var ut := 1.0 - (_ult_flash_timer / 0.55)
		draw_arc(Vector2.ZERO, 30.0 + ut * 45.0, 0.0, TAU, 36, Color(elem_col.r, elem_col.g, elem_col.b, (1.0 - ut) * 0.45), 2.0)

	# 繁茂 buff 光环
	if lush_buff_timer > 0.0:
		draw_arc(Vector2.ZERO, 34.0, _anim_time * 2.5, _anim_time * 2.5 + PI * 1.4, 20, Color(0.34, 0.72, 0.42, 0.50), 1.6)

	# 中心符文棱柱晶柱（深墨外轮廓 + 亮元素内芯）
	var pulse := 1.0 + sin(_anim_time * 4.0) * 0.06
	var core_r := 14.5 * pulse
	if absf(core_r - _last_drawn_core_r) > 0.0001:
		_last_drawn_core_r = core_r
		_core_poly[0] = Vector2(0.0, -core_r)
		_core_poly[1] = Vector2(core_r * 0.76, 0.0)
		_core_poly[2] = Vector2(0.0, core_r)
		_core_poly[3] = Vector2(-core_r * 0.76, 0.0)
		_core_loop[0] = _core_poly[0]
		_core_loop[1] = _core_poly[1]
		_core_loop[2] = _core_poly[2]
		_core_loop[3] = _core_poly[3]
		_core_loop[4] = _core_poly[0]
	draw_colored_polygon(_core_poly, Color(body_col.r * 0.85, body_col.g * 0.85, body_col.b * 0.85, 0.96))
	draw_polyline(_core_loop, INK_COLOR, 2.2)

	# 野生桩 vs 自建桩中心微标
	if is_wild:
		draw_circle(Vector2.ZERO, 4.5, Color(0.94, 0.90, 0.82, 0.92))
	else:
		draw_rect(Rect2(Vector2(-4.0, -4.0), Vector2(8.0, 8.0)), Color(0.94, 0.90, 0.82, 0.92), false, 1.8)

	# 即将顶替呼吸虚线警示环（r=37.5px 避开繁茂环 r=34px，带深墨描边防暖灰地板发灰）
	if is_marked_for_replace:
		var warn_r := 37.5 + sin(_anim_time * 5.0) * 1.8
		var warn_ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.88)
		var warn_col := Color(0.98, 0.64, 0.28, 0.92)
		var dash_count := 12
		var step_ang := TAU / float(dash_count)
		for i in range(dash_count):
			var a0 := _anim_time * 0.8 + float(i) * step_ang
			var a1 := a0 + step_ang * 0.55
			draw_arc(Vector2.ZERO, warn_r, a0, a1, 6, warn_ink, 3.8)
			draw_arc(Vector2.ZERO, warn_r, a0, a1, 6, warn_col, 2.0)

	# 雷绳单桩挂钩配对预览感应波纹（带深墨底衬，增强可读性）
	if is_pair_preview:
		var ripple_t := fmod(_anim_time * 24.0, 14.0) / 14.0
		var ripple_r := 39.0 + ripple_t * 13.0
		var ripple_alpha := (1.0 - ripple_t) * 0.62
		var ripple_ink := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, ripple_alpha * 0.78)
		var ripple_col := Color(pair_preview_color.r, pair_preview_color.g, pair_preview_color.b, ripple_alpha)
		draw_arc(Vector2.ZERO, ripple_r, 0.0, TAU, 28, ripple_ink, 3.2)
		draw_arc(Vector2.ZERO, ripple_r, 0.0, TAU, 28, ripple_col, 1.8)

	# 火桩超载 / 大范围爆炸哑光地牢视觉反馈
	for vfx in _blast_vfx:
		var local_c := to_local(vfx["world_pos"] as Vector2)
		var max_ttl := float(vfx["max_ttl"])
		var ttl := float(vfx["ttl"])
		var progress := clampf(1.0 - (ttl / maxf(0.01, max_ttl)), 0.0, 1.0)
		var alpha := clampf(ttl / maxf(0.01, max_ttl), 0.0, 1.0)
		var target_r := float(vfx["radius"])
		var is_ult := bool(vfx["is_ult"])
		var cur_r := lerpf(target_r * 0.25, target_r, progress)

		if not is_ult and local_c.length_squared() > 16.0:
			draw_line(Vector2.ZERO, local_c, Color(0.88, 0.44, 0.22, alpha * 0.48), 1.8)

		draw_circle(local_c, cur_r * 0.88, Color(0.90, 0.40, 0.20, alpha * (0.16 if is_ult else 0.14)))
		draw_circle(local_c, cur_r * 0.36, Color(0.96, 0.80, 0.42, alpha * 0.36))
		draw_arc(local_c, cur_r, 0.0, TAU, 36, Color(0.07, 0.06, 0.09, alpha * 0.85), 3.6 if is_ult else 2.8)
		draw_arc(local_c, cur_r, 0.0, TAU, 36, Color(0.92, 0.44, 0.22, alpha * 0.92), 2.0 if is_ult else 1.6)
