class_name DamagePopup
extends Node2D
## 轻量级伤害飘字：区分普通电弧、准闭合落雷、ICD 挂雷、月感电专属（-7°/冰蓝描边/暴击星芒底框）与反应提示，支持 ObjectPool 复用与同帧合并更新。

enum _StyleKind {
	NONE = -1,
	STANDARD_NORMAL = 0,
	STANDARD_ICD = 1,
	STANDARD_LIGHTNING = 2,
	LUNAR = 3,
	REACTION = 4,
	STANDARD_NORMAL_MAX_SHOCK = 5,
	STANDARD_ICD_MAX_SHOCK = 6,
	STANDARD_LIGHTNING_MAX_SHOCK = 7,
}

const _STD_RECT_POS := Vector2(-48.0, -14.0)
const _STD_RECT_SIZE := Vector2(96.0, 28.0)
const _LUNAR_RECT_POS := Vector2(-64.0, -16.0)
const _LUNAR_RECT_SIZE := Vector2(128.0, 32.0)
const _REACT_RECT_POS := Vector2(-64.0, -14.0)
const _REACT_RECT_SIZE := Vector2(128.0, 28.0)

const _LIGHTNING_COLOR := Color(0.92, 0.76, 1.0, 1.0)
const _LIGHTNING_OUTLINE := Color(0.08, 0.04, 0.16, 1.0)
const _ICD_COLOR := Color(0.55, 0.88, 1.0, 1.0)
const _ICD_OUTLINE := Color(0.03, 0.06, 0.12, 1.0)
const _NORMAL_COLOR := Color(0.80, 0.92, 1.0, 0.88)
const _NORMAL_OUTLINE := Color(0.03, 0.05, 0.09, 0.9)
const _MAX_SHOCK_LIGHTNING_COLOR := Color(1.0, 0.84, 0.44, 1.0)
const _MAX_SHOCK_ELECTRO_COLOR := Color(0.96, 0.72, 1.0, 1.0)
const _MAX_SHOCK_OUTLINE := Color(0.18, 0.06, 0.24, 1.0)
const _LUNAR_COLOR := Color(0.95, 0.98, 1.0, 1.0)
const _LUNAR_OUTLINE := Color(0.24, 0.58, 0.95, 1.0)
const _REACTION_OUTLINE := Color(0.03, 0.04, 0.08, 0.95)
const _UNSET_COLOR := Color(-1.0, -1.0, -1.0, -1.0)
const _PARABOLIC_GRAVITY: float = 380.0
const _PARABOLIC_DAMPING: float = 2.8
const _PARABOLIC_MAX_FALL_SPEED: float = 24.0

static var _parabolic_side_sign: float = 1.0

const _REACTION_DISPLAY_MAP := {
	"overload": "超载",
	"shatter": "碎冰",
	"melt": "融化",
	"permafrost_shatter": "永冻碎冰",
	"thermal_melt_burst": "极温融化震爆",
}

const _HEAVY_REACTION_TOKENS := {
	"overload": true,
	"shatter": true,
	"melt": true,
	"permafrost_shatter": true,
	"thermal_melt_burst": true,
	"shock_overcap": true,
	"cutter_counter": true,
	"cutter_yank": true,
	"超载": true,
	"碎冰": true,
	"融化": true,
	"永冻碎冰": true,
	"极温融化震爆": true,
	"感抗击穿!": true,
	"破刃反杀!": true,
	"破刃反拉!": true,
}

var on_finished: Callable = Callable()

var _label: Label = null
var _crit_frame: Polygon2D = null

var _applied_style_kind: int = _StyleKind.NONE
var _applied_font_size: int = -1
var _applied_color: Color = _UNSET_COLOR
var _applied_outline_color: Color = _UNSET_COLOR
var _applied_outline_size: int = -1
var _applied_rect_kind: int = -1

var _is_active: bool = false
var _elapsed: float = 0.0
var _duration: float = 0.42
var _start_pos: Vector2 = Vector2.ZERO
var _end_pos: Vector2 = Vector2.ZERO
var _pop_scale: float = 1.0
var _base_scale: float = 1.0
var _scale_duration: float = 0.0
var _scale_elapsed: float = 0.0
var _fade_start: float = 0.15

var _accumulated_amount: float = 0.0
var _is_lightning: bool = false
var _icd_applied: bool = false
var _is_max_shock: bool = false
var _is_lunar: bool = false
var _is_lunar_crit: bool = false
var _use_parabolic: bool = false
var _vel: Vector2 = Vector2.ZERO
var _gravity: float = 0.0


func _ready() -> void:
	_ensure_label()
	if not _is_active:
		_label.visible = false
		set_process(false)


func _ensure_label() -> void:
	if _label != null and is_instance_valid(_label):
		return
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_label)
	_applied_style_kind = _StyleKind.NONE
	_applied_font_size = -1
	_applied_color = _UNSET_COLOR
	_applied_outline_color = _UNSET_COLOR
	_applied_outline_size = -1
	_applied_rect_kind = -1


func _free_crit_frame() -> void:
	if _crit_frame != null and is_instance_valid(_crit_frame):
		if _crit_frame.get_parent() == self:
			remove_child(_crit_frame)
		if not _crit_frame.is_queued_for_deletion():
			_crit_frame.queue_free()
	_crit_frame = null


func reset_for_pool() -> void:
	_is_active = false
	set_process(false)
	on_finished = Callable()
	_elapsed = 0.0
	_duration = 0.42
	_start_pos = Vector2.ZERO
	_end_pos = Vector2.ZERO
	_pop_scale = 1.0
	_base_scale = 1.0
	_scale_duration = 0.0
	_scale_elapsed = 0.0
	_fade_start = 0.15
	_accumulated_amount = 0.0
	_is_lightning = false
	_icd_applied = false
	_is_max_shock = false
	_is_lunar = false
	_is_lunar_crit = false
	_use_parabolic = false
	_vel = Vector2.ZERO
	_gravity = 0.0
	if _label != null and is_instance_valid(_label):
		_label.visible = false
		_label.text = ""
	_free_crit_frame()
	rotation_degrees = 0.0
	scale = Vector2.ONE
	modulate = Color.WHITE


func on_pool_acquire() -> void:
	reset_for_pool()


func on_pool_release() -> void:
	reset_for_pool()


func _finish_popup() -> void:
	_is_active = false
	set_process(false)
	if on_finished.is_valid():
		var cb := on_finished
		on_finished = Callable()
		cb.call(self)
	if has_meta("_pool_owner") and has_meta("_pool_key"):
		var pool := get_meta("_pool_owner") as ObjectPool
		if pool != null and is_instance_valid(pool):
			pool.release(str(get_meta("_pool_key")), self)
			return
	queue_free()


func _process(delta: float) -> void:
	if not _is_active or delta <= 0.0:
		return
	_elapsed += delta
	if _elapsed >= _duration:
		_finish_popup()
		return

	if _use_parabolic:
		position += _vel * delta
		_vel.y = minf(_vel.y + _gravity * delta, _PARABOLIC_MAX_FALL_SPEED)
		_vel.x *= exp(-_PARABOLIC_DAMPING * delta)
	else:
		var t := clampf(_elapsed / _duration, 0.0, 1.0)
		var ease_out_t := 1.0 - (1.0 - t) * (1.0 - t)
		position = _start_pos.lerp(_end_pos, ease_out_t)

	if _scale_duration > 0.0 and _scale_elapsed < _scale_duration:
		_scale_elapsed += delta
		var st := clampf(_scale_elapsed / _scale_duration, 0.0, 1.0)
		var ease_scale := 1.0 - (1.0 - st) * (1.0 - st)
		var s := lerpf(_pop_scale, _base_scale, ease_scale)
		scale = Vector2(s, s)
	elif _scale_duration > 0.0:
		scale = Vector2(_base_scale, _base_scale)

	if _elapsed > _fade_start:
		var ft := clampf((_elapsed - _fade_start) / maxf(0.001, _duration - _fade_start), 0.0, 1.0)
		modulate.a = 1.0 - ft * ft
	else:
		modulate.a = 1.0


func _apply_label_style(
	style_kind: int,
	rect_kind: int,
	rect_pos: Vector2,
	rect_size: Vector2,
	font_size: int,
	font_color: Color,
	outline_color: Color,
	outline_size: int
) -> void:
	if _applied_rect_kind != rect_kind:
		_applied_rect_kind = rect_kind
		_label.position = rect_pos
		_label.size = rect_size
	if (
		_applied_style_kind == style_kind
		and _applied_font_size == font_size
		and _applied_color == font_color
		and _applied_outline_color == outline_color
		and _applied_outline_size == outline_size
	):
		return
	_applied_style_kind = style_kind
	if _applied_font_size != font_size:
		_applied_font_size = font_size
		_label.add_theme_font_size_override("font_size", font_size)
	if _applied_color != font_color:
		_applied_color = font_color
		_label.add_theme_color_override("font_color", font_color)
	if _applied_outline_color != outline_color:
		_applied_outline_color = outline_color
		_label.add_theme_color_override("font_outline_color", outline_color)
	if _applied_outline_size != outline_size:
		_applied_outline_size = outline_size
		_label.add_theme_constant_override("outline_size", outline_size)


func _apply_standard_label_style() -> void:
	if _is_lightning:
		_apply_label_style(
			_StyleKind.STANDARD_LIGHTNING_MAX_SHOCK if _is_max_shock else _StyleKind.STANDARD_LIGHTNING,
			0,
			_STD_RECT_POS,
			_STD_RECT_SIZE,
			25 if _is_max_shock else 22,
			_MAX_SHOCK_LIGHTNING_COLOR if _is_max_shock else _LIGHTNING_COLOR,
			_MAX_SHOCK_OUTLINE if _is_max_shock else _LIGHTNING_OUTLINE,
			4
		)
	elif _icd_applied:
		_apply_label_style(
			_StyleKind.STANDARD_ICD_MAX_SHOCK if _is_max_shock else _StyleKind.STANDARD_ICD,
			0,
			_STD_RECT_POS,
			_STD_RECT_SIZE,
			18 if _is_max_shock else 16,
			_MAX_SHOCK_ELECTRO_COLOR if _is_max_shock else _ICD_COLOR,
			_MAX_SHOCK_OUTLINE if _is_max_shock else _ICD_OUTLINE,
			3
		)
	else:
		_apply_label_style(
			_StyleKind.STANDARD_NORMAL_MAX_SHOCK if _is_max_shock else _StyleKind.STANDARD_NORMAL,
			0,
			_STD_RECT_POS,
			_STD_RECT_SIZE,
			16 if _is_max_shock else 14,
			_MAX_SHOCK_ELECTRO_COLOR if _is_max_shock else _NORMAL_COLOR,
			_MAX_SHOCK_OUTLINE if _is_max_shock else _NORMAL_OUTLINE,
			3
		)


func _init_parabolic_launch() -> void:
	_use_parabolic = true
	_parabolic_side_sign = -_parabolic_side_sign
	_vel = Vector2(_parabolic_side_sign * randf_range(34.0, 68.0), randf_range(-195.0, -168.0))
	_gravity = _PARABOLIC_GRAVITY


func _refresh_damage_text() -> void:
	if _label == null or not is_instance_valid(_label):
		return
	var dmg_int := maxi(1, int(round(_accumulated_amount)))
	if _is_lunar:
		_label.text = "%d ✦" % dmg_int if _is_lunar_crit else str(dmg_int)
	else:
		var text_str := str(dmg_int)
		if _icd_applied:
			text_str += " ⚡"
		_label.text = text_str


func setup(world_pos: Vector2, amount: float, is_lightning: bool, icd_applied: bool, is_max_shock: bool = false) -> void:
	var prev_cb := on_finished
	reset_for_pool()
	on_finished = prev_cb
	_ensure_label()

	global_position = world_pos + Vector2(randf_range(-14.0, 14.0), -24.0)
	z_index = 50

	_accumulated_amount = amount
	_is_lightning = is_lightning
	_icd_applied = icd_applied
	_is_max_shock = is_max_shock
	_is_lunar = false
	_is_lunar_crit = false

	_label.visible = true
	_apply_standard_label_style()
	_refresh_damage_text()

	var rise_dist := 40.0 if is_lightning else 24.0
	_duration = 0.68 if is_lightning else 0.42
	_fade_start = _duration * 0.35
	_start_pos = position
	_end_pos = _start_pos + Vector2(0.0, -rise_dist)
	if is_lightning:
		_init_parabolic_launch()
	_base_scale = 1.0
	if is_lightning:
		_pop_scale = 1.25
		_scale_duration = 0.16
		scale = Vector2(1.25, 1.25)
	else:
		_pop_scale = 1.0
		_scale_duration = 0.0
		scale = Vector2.ONE
	_scale_elapsed = 0.0
	_elapsed = 0.0
	modulate = Color.WHITE
	_is_active = true
	set_process(true)


func setup_lunar(world_pos: Vector2, amount: float, is_crit: bool) -> void:
	var prev_cb := on_finished
	reset_for_pool()
	on_finished = prev_cb
	_ensure_label()

	global_position = world_pos + Vector2(randf_range(-16.0, 16.0), -26.0)
	z_index = 55
	rotation_degrees = -7.0

	_accumulated_amount = amount
	_is_lightning = false
	_icd_applied = false
	_is_max_shock = false
	_is_lunar = true
	_is_lunar_crit = is_crit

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

	_label.visible = true
	_apply_label_style(
		_StyleKind.LUNAR,
		1,
		_LUNAR_RECT_POS,
		_LUNAR_RECT_SIZE,
		24 if is_crit else 19,
		_LUNAR_COLOR,
		_LUNAR_OUTLINE,
		4
	)
	_refresh_damage_text()

	_duration = 0.75
	_fade_start = 0.30
	_start_pos = position
	_end_pos = _start_pos + Vector2(0.0, -44.0)
	if is_crit:
		_init_parabolic_launch()
	_base_scale = 1.0
	_pop_scale = 1.30 if is_crit else 1.12
	_scale_duration = 0.18
	_scale_elapsed = 0.0
	_elapsed = 0.0
	scale = Vector2(_pop_scale, _pop_scale)
	modulate = Color.WHITE
	_is_active = true
	set_process(true)


func setup_reaction(world_pos: Vector2, text: String, color: Color, is_heavy: bool = false) -> void:
	var prev_cb := on_finished
	reset_for_pool()
	on_finished = prev_cb
	_ensure_label()

	global_position = world_pos + Vector2(randf_range(-10.0, 10.0), -44.0)
	z_index = 52

	var display_text: String = str(_REACTION_DISPLAY_MAP.get(text, text))
	var heavy: bool = is_heavy or _HEAVY_REACTION_TOKENS.has(text) or _HEAVY_REACTION_TOKENS.has(display_text)

	_label.visible = true
	_label.text = display_text
	var clamped_color := Color(minf(color.r, 1.0), minf(color.g, 1.0), minf(color.b, 1.0), color.a)
	_apply_label_style(
		_StyleKind.REACTION,
		2,
		_REACT_RECT_POS,
		_REACT_RECT_SIZE,
		15,
		clamped_color,
		_REACTION_OUTLINE,
		3
	)

	_duration = 0.65
	_fade_start = 0.22
	_start_pos = position
	_end_pos = _start_pos + Vector2(0.0, -34.0)
	if heavy:
		_init_parabolic_launch()
	_base_scale = 1.0
	_pop_scale = 1.20
	_scale_duration = 0.14
	_scale_elapsed = 0.0
	_elapsed = 0.0
	scale = Vector2(1.20, 1.20)
	modulate = Color.WHITE
	_is_active = true
	set_process(true)


func add_coalesced_damage(delta_amount: float, is_lightning: bool = false, icd_applied: bool = false, is_max_shock: bool = false) -> void:
	if not _is_active:
		return
	_accumulated_amount += maxf(0.0, delta_amount)
	if not _is_lunar:
		var style_dirty := false
		if is_lightning and not _is_lightning:
			_is_lightning = true
			_duration = maxf(_duration, 0.68)
			_fade_start = _duration * 0.35
			_end_pos = _start_pos + Vector2(0.0, -40.0)
			if not _use_parabolic:
				_init_parabolic_launch()
			style_dirty = true
		if icd_applied and not _icd_applied:
			_icd_applied = true
			if not _is_lightning:
				style_dirty = true
		if is_max_shock and not _is_max_shock:
			_is_max_shock = true
			style_dirty = true
		if style_dirty and _label != null and is_instance_valid(_label):
			_apply_standard_label_style()
	_refresh_damage_text()
	_elapsed = minf(_elapsed, _fade_start * 0.5)
	modulate.a = 1.0
	_pop_scale = maxf(_pop_scale, 1.25 if (_is_lightning or _is_lunar_crit) else 1.15)
	_scale_duration = maxf(_scale_duration, 0.14)
	_scale_elapsed = 0.0
	scale = Vector2(_pop_scale, _pop_scale)
