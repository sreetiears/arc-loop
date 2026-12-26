extends Control
## HUD 左下方形技能槽：粗墨线外框 + 金属倒角内框 + 矢量技能图标 + 冷却扫掠 + 充能刻度点 + 3D 键帽。

const UI := preload("res://scenes/ui/UITheme.gd")

const SLOT := 62.0
const CAP_H := 17.0

var skill_name: String = ""
var key_text: String = ""
var icon_id: String = ""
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
	custom_minimum_size = Vector2(SLOT, SLOT + 5.0 + CAP_H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


func set_key_text(key: String) -> void:
	if key_text != key:
		key_text = key
		queue_redraw()


func setup(name_text: String, key: String, accent: Color, p_icon_id: String = "") -> void:
	skill_name = name_text
	key_text = key
	_accent = accent
	if not p_icon_id.is_empty():
		icon_id = p_icon_id
	else:
		match name_text:
			"雷绳":
				icon_id = "rope"
			"冲刺":
				icon_id = "dash"
			"插桩":
				icon_id = "pylon"
			"风场":
				icon_id = "wind"
			_:
				icon_id = ""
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
		_flash = maxf(0.0, _flash - delta * 2.8)
		queue_redraw()


func _draw() -> void:
	var r := Rect2(0.0, 0.0, SLOT, SLOT)
	var on_cd := _cd > 0.001

	# ① 落地投影
	draw_rect(Rect2(0.0, 3.5, SLOT, SLOT), Color(0.0, 0.0, 0.0, 0.48), true)

	# ② 槽底（哑光暗石）
	var bg_col := Color(0.075, 0.068, 0.088, 0.96) if not on_cd else Color(0.055, 0.050, 0.064, 0.94)
	draw_rect(r, bg_col, true)

	# ③ 顶部柔和能量内衬（激活态加亮，冷却态克制）
	var tint_a := 0.24 if _mode == 1 else (0.14 if not on_cd else 0.06)
	if _mode == 2:
		draw_rect(r.grow(-3.0), Color(UI.DANGER.r, UI.DANGER.g, UI.DANGER.b, 0.22), true)
	else:
		draw_rect(Rect2(3.0, 3.0, SLOT - 6.0, SLOT * 0.56), Color(_accent.r, _accent.g, _accent.b, tint_a), true)
		draw_rect(Rect2(3.0, SLOT * 0.56, SLOT - 6.0, SLOT * 0.44 - 3.0), Color(_accent.r, _accent.g, _accent.b, tint_a * 0.45), true)

	# ④ 矢量技能图标
	var icon_center := Vector2(SLOT * 0.5, 22.5 if _pips_total > 0 else 24.5)
	var glyph_col := _accent.lerp(UI.TEXT, 0.32) if not on_cd else _accent.darkened(0.42)
	if _mode == 2:
		glyph_col = UI.DANGER.lerp(UI.TEXT, 0.22)
	elif _mode == 1:
		glyph_col = _accent.lerp(Color.WHITE, 0.35)
	_draw_skill_glyph(icon_center, glyph_col)

	# ⑤ 技能短名（图标下方清晰居中）
	var name_font := get_theme_default_font()
	var name_col := UI.TEXT_FAINT if on_cd else UI.TEXT
	var name_y := (SLOT - 16.5) if _pips_total > 0 else (SLOT - 11.5)
	if name_font != null and _status.is_empty():
		_draw_centered_text(name_font, name_y, skill_name, 11, name_col, true)

	# ⑥ 冷却扫掠遮罩 + 亮边扫掠线 + 冷却读秒
	if on_cd:
		var sweep_h := SLOT * _cd
		draw_rect(Rect2(2.0, 2.0, SLOT - 4.0, maxf(0.0, sweep_h - 2.0)), Color(0.02, 0.018, 0.03, 0.62), true)
		var line_y := clampf(sweep_h, 3.0, SLOT - 3.0)
		draw_line(Vector2(3.0, line_y), Vector2(SLOT - 3.0, line_y), Color(_accent.r, _accent.g, _accent.b, 0.78), 1.6)
	if not _status.is_empty():
		var d_font := get_theme_default_font()
		if d_font != null:
			var status_col := UI.DANGER.lerp(Color.WHITE, 0.25) if _mode == 2 else UI.GOLD_BRIGHT
			_draw_centered_text(d_font, SLOT * 0.54, _status, 15, status_col, true)

	# ⑦ 底部充能刻度点（带深墨底槽，极高辨识度）
	if _pips_total > 0:
		var pip_w := 8.0
		var pip_h := 4.5
		var gap := 3.5
		var total_w := float(_pips_total) * pip_w + float(_pips_total - 1) * gap
		var start_x := (SLOT - total_w) * 0.5
		var pip_y := SLOT - 9.5
		for i in range(_pips_total):
			var px := start_x + float(i) * (pip_w + gap)
			var pip_r := Rect2(px, pip_y, pip_w, pip_h)
			draw_rect(pip_r.grow(1.0), UI.INK, true)
			var pip_col := _accent.lerp(Color.WHITE, 0.22) if i < _pips_filled else Color(0.36, 0.33, 0.39, 0.95)
			draw_rect(pip_r, pip_col, true)

	# ⑧ 右上角标（雷绳节点数 / 常驻标识）
	if not _corner.is_empty():
		var d_font2 := get_theme_default_font()
		if d_font2 != null:
			var ascent := d_font2.get_ascent(10)
			var pos := Vector2(0.0, 4.5 + ascent)
			var corner_col := UI.GOLD_BRIGHT if _mode == 1 else UI.TEXT_DIM
			draw_string_outline(d_font2, pos, _corner, HORIZONTAL_ALIGNMENT_RIGHT, SLOT - 5.0, 10, 3, UI.INK)
			draw_string(d_font2, pos, _corner, HORIZONTAL_ALIGNMENT_RIGHT, SLOT - 5.0, 10, corner_col)

	# ⑨ 就绪瞬闪高光框
	if _flash > 0.01:
		draw_rect(r.grow(-2.5), Color(UI.GOLD_BRIGHT.r, UI.GOLD_BRIGHT.g, UI.GOLD_BRIGHT.b, _flash * 0.35), true)

	# ⑩ 粗墨外框 + 金属倒角内框
	draw_rect(r, UI.INK, false, 4.0)
	var border_col := UI.FRAME.lerp(_accent, 0.28)
	if _mode == 2:
		border_col = UI.DANGER
	elif _mode == 1:
		border_col = UI.GOLD_BRIGHT
	elif on_cd:
		border_col = UI.FRAME_DIM
	border_col = border_col.lerp(Color.WHITE, _flash * 0.85)
	draw_rect(r.grow(-2.0), border_col, false, 1.6)
	# 顶部细微高光沿
	draw_line(Vector2(3.0, 3.0), Vector2(SLOT - 3.0, 3.0), Color(1.0, 0.96, 0.88, 0.14 if not on_cd else 0.05), 1.0)

	# ⑪ 底部 3D 倒角键帽
	if show_keycap and not key_text.is_empty():
		var cap_font := get_theme_default_font()
		if cap_font != null:
			var txt_sz := cap_font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
			var cap_w := maxf(24.0, txt_sz.x + 12.0)
			var cap_x := (SLOT - cap_w) * 0.5
			var cap_y := SLOT + 5.0
			var cap_rect := Rect2(cap_x, cap_y, cap_w, CAP_H)
			draw_rect(Rect2(cap_x, cap_y + 2.0, cap_w, CAP_H), Color(0.0, 0.0, 0.0, 0.40), true)
			draw_rect(cap_rect, Color(0.17, 0.15, 0.145, 0.96), true)
			draw_line(Vector2(cap_x, cap_y + CAP_H - 1.0), Vector2(cap_x + cap_w, cap_y + CAP_H - 1.0), UI.INK, 2.0)
			draw_rect(cap_rect, UI.FRAME.lightened(0.06), false, 1.0)
			var base_y := cap_y + CAP_H * 0.5 + (cap_font.get_ascent(10) - cap_font.get_descent(10)) * 0.5 - 0.5
			draw_string(cap_font, Vector2(cap_x, base_y), key_text, HORIZONTAL_ALIGNMENT_CENTER, cap_w, 10, UI.TEXT)


func _draw_skill_glyph(c: Vector2, col: Color) -> void:
	var ink := UI.INK
	match icon_id:
		"rope":
			# 闭合回路圆环 + 中央闪电折线
			draw_arc(c, 12.0, 0.25, TAU - 0.35, 24, ink, 4.0, true)
			draw_arc(c, 12.0, 0.25, TAU - 0.35, 24, col, 2.0, true)
			var bolt := PackedVector2Array([
				c + Vector2(2.0, -9.0),
				c + Vector2(-4.5, 0.5),
				c + Vector2(1.0, 0.5),
				c + Vector2(-2.0, 9.0),
				c + Vector2(4.5, -0.5),
				c + Vector2(-1.0, -0.5),
			])
			draw_colored_polygon(bolt, col.lerp(Color.WHITE, 0.22))
			draw_polyline(PackedVector2Array([bolt[0], bolt[1], bolt[2], bolt[3], bolt[4], bolt[5], bolt[0]]), ink, 1.4, true)
		"dash":
			# 双重相位突进尖标
			for offset_x in [-5.5, 3.5]:
				var pts := PackedVector2Array([
					c + Vector2(offset_x - 4.5, -8.5),
					c + Vector2(offset_x + 4.5, 0.0),
					c + Vector2(offset_x - 4.5, 8.5),
				])
				draw_polyline(pts, ink, 5.0, true)
				draw_polyline(pts, col, 2.6, true)
			draw_line(c + Vector2(-13.0, 0.0), c + Vector2(-7.5, 0.0), Color(col.r, col.g, col.b, 0.65), 2.0, true)
		"pylon":
			# 棱晶元素桩体 + 底座环
			draw_arc(c + Vector2(0.0, 8.5), 9.0, 0.0, TAU, 18, Color(col.r, col.g, col.b, 0.55), 1.5, true)
			var crystal := PackedVector2Array([
				c + Vector2(0.0, -12.5),
				c + Vector2(7.5, -1.0),
				c + Vector2(5.0, 8.5),
				c + Vector2(-5.0, 8.5),
				c + Vector2(-7.5, -1.0),
			])
			draw_colored_polygon(crystal, col)
			var hi_facet := PackedVector2Array([
				c + Vector2(0.0, -12.5),
				c + Vector2(0.0, 8.5),
				c + Vector2(-5.0, 8.5),
				c + Vector2(-7.5, -1.0),
			])
			draw_colored_polygon(hi_facet, col.lightened(0.22))
			draw_polyline(PackedVector2Array([crystal[0], crystal[1], crystal[2], crystal[3], crystal[4], crystal[0]]), ink, 2.0, true)
			draw_circle(c + Vector2(0.0, -1.5), 2.4, Color(0.98, 0.96, 0.90, 0.92))
		"wind":
			# 三叶旋风涡流
			for i in range(3):
				var base_a := float(i) * (TAU / 3.0) - 0.3
				draw_arc(c, 10.5, base_a, base_a + 1.35, 10, ink, 4.2, true)
				draw_arc(c, 10.5, base_a, base_a + 1.35, 10, col, 2.1, true)
			draw_circle(c, 4.0, ink)
			draw_circle(c, 2.6, col.lerp(Color.WHITE, 0.35))
		_:
			var t_font := UI.title_font()
			if t_font != null:
				_draw_centered_text(t_font, c.y, skill_name, 16, col, true)


func _draw_centered_text(font: Font, cy: float, text: String, sz: int, col: Color, with_outline: bool) -> void:
	if font == null:
		return
	var base_y := cy + (font.get_ascent(sz) - font.get_descent(sz)) * 0.5
	var pos := Vector2(0.0, base_y)
	if with_outline:
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, SLOT, sz, 3, UI.INK)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, SLOT, sz, col)
