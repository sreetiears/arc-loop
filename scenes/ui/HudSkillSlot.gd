extends Control
## HUD 左下方形技能槽：粗墨线外框 + 细铜金内框 + 顶部冷却扫掠 + 充能刻度点 + 底部键帽。

const UI := preload("res://scenes/ui/UITheme.gd")

const SLOT := 60.0
const CAP_H := 16.0

var skill_name: String = ""
var key_text: String = ""
var show_keycap: bool = true:
	set(v):
		if show_keycap != v:
			show_keycap = v
			queue_redraw()

var _cd: float = 0.0
var _status: String = ""
var _corner: String = ""
var _pips_filled: int = 0
var _pips_total: int = 0
var _mode: int = 0 # 0: 普通, 1: 激活中, 2: 警告/过热
var _accent: Color = UI.GOLD
var _flash: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(SLOT, SLOT + 4.0 + CAP_H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


func setup(name_text: String, key: String, accent: Color) -> void:
	skill_name = name_text
	key_text = key
	_accent = accent
	queue_redraw()


func set_state(
	cd_ratio: float,
	status: String,
	corner: String,
	pips_filled: int,
	pips_total: int,
	mode: int,
	accent: Color
) -> void:
	var clamped_cd := clampf(cd_ratio, 0.0, 1.0)
	if _cd > 0.001 and clamped_cd <= 0.001:
		_flash = 1.0
	if is_equal_approx(_cd, clamped_cd) \
		and _status == status \
		and _corner == corner \
		and _pips_filled == pips_filled \
		and _pips_total == pips_total \
		and _mode == mode \
		and _accent.is_equal_approx(accent):
		return
	_cd = clamped_cd
	_status = status
	_corner = corner
	_pips_filled = pips_filled
	_pips_total = pips_total
	_mode = mode
	_accent = accent
	queue_redraw()


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 3.0)
		queue_redraw()


func _draw() -> void:
	var r := Rect2(0.0, 0.0, SLOT, SLOT)

	# ① 阴影
	draw_rect(Rect2(0.0, 3.0, SLOT, SLOT), Color(0.0, 0.0, 0.0, 0.38), true)

	# ② 槽底
	draw_rect(r, Color(0.085, 0.075, 0.080, 0.94), true)

	# ③ 内衬微色
	draw_rect(r.grow(-4.0), Color(_accent.r, _accent.g, _accent.b, 0.10), true)

	# ④ 技能名居中
	var t_font := UI.title_font()
	var on_cd := _cd > 0.001
	var name_col := UI.TEXT_FAINT if on_cd else UI.TEXT
	var name_cy := (SLOT * 0.5 - 4.0) if (_pips_total > 0 or not _status.is_empty()) else (SLOT * 0.5)
	_draw_centered_text(t_font, name_cy, skill_name, 17, name_col, true)

	# ⑤ 冷却扫掠遮罩 + 状态文字
	if on_cd:
		draw_rect(Rect2(0.0, 0.0, SLOT, SLOT * _cd), Color(0.0, 0.0, 0.0, 0.55), true)
	if not _status.is_empty():
		var d_font := get_theme_default_font()
		if d_font != null:
			_draw_centered_text(d_font, SLOT - 16.0 if _pips_total <= 0 else SLOT - 20.0, _status, 13, UI.TEXT, true)

	# ⑥ 底部充能刻度点
	if _pips_total > 0:
		var pip_w := 6.0
		var pip_h := 4.0
		var gap := 3.0
		var total_w := float(_pips_total) * pip_w + float(_pips_total - 1) * gap
		var start_x := (SLOT - total_w) * 0.5
		var pip_y := SLOT - 10.0
		for i in range(_pips_total):
			var px := start_x + float(i) * (pip_w + gap)
			var pip_col := _accent if i < _pips_filled else Color(0.28, 0.25, 0.23, 1.0)
			draw_rect(Rect2(px, pip_y, pip_w, pip_h), pip_col, true)

	# ⑦ 右上角标
	if not _corner.is_empty():
		var d_font2 := get_theme_default_font()
		if d_font2 != null:
			var ascent := d_font2.get_ascent(10)
			var pos := Vector2(0.0, 5.0 + ascent)
			draw_string_outline(d_font2, pos, _corner, HORIZONTAL_ALIGNMENT_RIGHT, SLOT - 5.0, 10, 2, UI.INK)
			draw_string(d_font2, pos, _corner, HORIZONTAL_ALIGNMENT_RIGHT, SLOT - 5.0, 10, UI.TEXT_DIM)

	# ⑧ 粗墨线 + 细铜金/状态内框
	draw_rect(r, UI.INK, false, 4.0)
	var border_col := UI.FRAME
	if _mode == 2:
		border_col = UI.DANGER
	elif _mode == 1:
		border_col = UI.GOLD
	elif on_cd:
		border_col = UI.FRAME_DIM
	border_col = border_col.lerp(UI.TEXT, _flash)
	draw_rect(r.grow(-2.0), border_col, false, 1.5)

	# ⑨ 底部键帽
	if show_keycap and not key_text.is_empty():
		var cap_font := get_theme_default_font()
		if cap_font != null:
			var txt_sz := cap_font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
			var cap_w := txt_sz.x + 12.0
			var cap_x := (SLOT - cap_w) * 0.5
			var cap_y := SLOT + 4.0
			var cap_rect := Rect2(cap_x, cap_y, cap_w, CAP_H)
			draw_rect(cap_rect, Color(0.15, 0.13, 0.12, 0.95), true)
			draw_rect(cap_rect, UI.FRAME, false, 1.0)
			var base_y := cap_y + CAP_H * 0.5 + (cap_font.get_ascent(10) - cap_font.get_descent(10)) * 0.5
			draw_string(cap_font, Vector2(cap_x, base_y), key_text, HORIZONTAL_ALIGNMENT_CENTER, cap_w, 10, UI.TEXT_DIM)


func _draw_centered_text(font: Font, cy: float, text: String, sz: int, col: Color, with_outline: bool) -> void:
	if font == null:
		return
	var base_y := cy + (font.get_ascent(sz) - font.get_descent(sz)) * 0.5
	var pos := Vector2(0.0, base_y)
	if with_outline:
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, SLOT, sz, 3, UI.INK)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, SLOT, sz, col)
