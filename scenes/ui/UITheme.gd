extends RefCounted
## 全局 UI 视觉规范：哈迪斯式暗金细描边 + 元气骑士式粗墨线；调色板、样式盒与控件工厂。

const INK := Color(0.035, 0.030, 0.042, 1.0)
const PANEL := Color(0.082, 0.072, 0.092, 0.90)
const PANEL_SOLID := Color(0.098, 0.086, 0.110, 0.97)
const PANEL_ELEVATED := Color(0.125, 0.110, 0.138, 0.96)
const FRAME := Color(0.46, 0.37, 0.25, 1.0)
const FRAME_DIM := Color(0.28, 0.24, 0.22, 1.0)
const GOLD := Color(0.88, 0.72, 0.42, 1.0)
const GOLD_BRIGHT := Color(0.98, 0.86, 0.56, 1.0)
const GOLD_DIM := Color(0.58, 0.47, 0.30, 1.0)
const ARC_CYAN := Color(0.40, 0.84, 0.98, 1.0)
const ARC_VIOLET := Color(0.68, 0.50, 0.98, 1.0)
const TEXT := Color(0.92, 0.89, 0.82, 1.0)
const TEXT_DIM := Color(0.68, 0.64, 0.58, 1.0)
const TEXT_FAINT := Color(0.52, 0.49, 0.45, 1.0)
const HP := Color(0.76, 0.22, 0.23, 1.0)
const HP_BACK := Color(0.15, 0.055, 0.068, 1.0)
const HP_LAG := Color(0.92, 0.78, 0.58, 0.88)
const BOSS_HP := Color(0.68, 0.19, 0.26, 1.0)
const DANGER := Color(0.86, 0.34, 0.32, 1.0)
const OK := Color(0.54, 0.78, 0.56, 1.0)
const DIM_BACKDROP := Color(0.025, 0.022, 0.032, 0.86)

static var _title_font: Font = null


static func title_font() -> Font:
	if _title_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Noto Serif SC", "Noto Serif CJK SC", "Source Han Serif SC", "STSong", "SimSun"])
		sf.font_weight = 700
		sf.fallbacks = [ThemeDB.fallback_font]
		_title_font = sf
	return _title_font


static func panel_style(
	bg: Color = PANEL,
	border: Color = FRAME_DIM,
	border_w: int = 1,
	margin: float = 10.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(margin)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0.0, 2.0)
	return sb


static func band_style(selected: bool, accent: Color = GOLD) -> StyleBox:
	if not selected:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 20.0
		empty.content_margin_right = 16.0
		empty.content_margin_top = 8.0
		empty.content_margin_bottom = 8.0
		return empty
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, 0.14)
	sb.border_color = accent
	sb.border_width_left = 4
	sb.border_width_right = 0
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	return sb


static func card_style(selected: bool, accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if selected:
		sb.bg_color = Color(0.135, 0.115, 0.125, 0.98)
		sb.border_color = accent.lerp(GOLD_BRIGHT, 0.42)
		sb.set_border_width_all(2)
		sb.border_width_left = 6
		sb.content_margin_left = 16.0
		sb.shadow_color = Color(accent.r * 0.35, accent.g * 0.35, accent.b * 0.35, 0.32)
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(0.0, 3.0)
	else:
		sb.bg_color = Color(0.078, 0.068, 0.084, 0.94)
		sb.border_color = FRAME_DIM
		sb.set_border_width_all(1)
		sb.border_width_left = 2
		sb.content_margin_left = 20.0
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0.0, 2.0)
	sb.content_margin_right = 16.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	sb.set_corner_radius_all(3)
	return sb


static func modal_frame_style(accent: Color = FRAME, margin: float = 24.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.072, 0.064, 0.084, 0.96)
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.border_width_top = 3
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(margin)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0.0, 6.0)
	return sb


static func make_pill_badge(text: String, accent: Color, size: int = 11) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, 0.16)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.62)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	p.add_theme_stylebox_override("panel", sb)
	var lbl := make_label(text, size, accent.lerp(TEXT, 0.30))
	p.add_child(lbl)
	return p


static func bar_frame_style(back: Color = HP_BACK) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = back
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(2)
	return sb


static func bar_fill_style(fill: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_width_top = 2
	sb.border_color = fill.lightened(0.22)
	sb.set_corner_radius_all(1)
	return sb


static func style_label(
	lbl: Label,
	size: int,
	color: Color,
	outline: int = 0,
	use_title_font: bool = false
) -> Label:
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	if outline > 0:
		lbl.add_theme_color_override("font_outline_color", INK)
		lbl.add_theme_constant_override("outline_size", outline)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	lbl.add_theme_constant_override("shadow_offset_x", 0)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	if use_title_font:
		lbl.add_theme_font_override("font", title_font())
	return lbl


static func make_label(
	text: String,
	size: int,
	color: Color,
	outline: int = 0,
	use_title_font: bool = false
) -> Label:
	var lbl := Label.new()
	lbl.text = text
	return style_label(lbl, size, color, outline, use_title_font)


static func make_keycap(key: String, size: int = 11) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.18, 0.155, 0.145, 0.96)
	sb.border_color = FRAME.lightened(0.08)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 2.0
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
	sb.shadow_size = 2
	sb.shadow_offset = Vector2(0.0, 1.0)
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(make_label(key, size, TEXT))
	return p


static func make_hint_row(pairs: Array, size: int = 12) -> HBoxContainer:
	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 5)
	for idx in range(pairs.size()):
		if idx > 0:
			var spacer := Control.new()
			spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			spacer.custom_minimum_size = Vector2(12.0, 0.0)
			hbox.add_child(spacer)
		var pair: Array = pairs[idx]
		hbox.add_child(make_keycap(str(pair[0]), maxi(10, size - 1)))
		hbox.add_child(make_label(str(pair[1]), size, TEXT_DIM))
	return hbox


static func make_divider(width: float, color: Color = FRAME) -> HBoxContainer:
	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	var line_w := maxf(16.0, width * 0.5 - 14.0)

	var left_line := ColorRect.new()
	left_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_line.color = color
	left_line.custom_minimum_size = Vector2(line_w, 1.0)
	left_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(left_line)

	var gem := make_label("◆", 10, color)
	hbox.add_child(gem)

	var right_line := ColorRect.new()
	right_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_line.color = color
	right_line.custom_minimum_size = Vector2(line_w, 1.0)
	right_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(right_line)
	return hbox


static func make_vignette(edge_alpha: float = 0.68) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = "Vignette"
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.focus_mode = Control.FOCUS_NONE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.56, 1.0])
	grad.colors = PackedColorArray([
		Color(0.0, 0.0, 0.0, 0.0),
		Color(0.0, 0.0, 0.0, edge_alpha * 0.42),
		Color(0.0, 0.0, 0.0, edge_alpha),
	])
	var tex := GradientTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.15, 0.5)
	tex.gradient = grad
	tr.texture = tex
	return tr


static func make_danger_vignette() -> TextureRect:
	var tr := TextureRect.new()
	tr.name = "LowHpVignette"
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.focus_mode = Control.FOCUS_NONE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.58, 1.0])
	grad.colors = PackedColorArray([
		Color(0.65, 0.08, 0.10, 0.0),
		Color(0.65, 0.08, 0.10, 0.08),
		Color(0.72, 0.10, 0.12, 0.42),
	])
	var tex := GradientTexture2D.new()
	tex.width = 192
	tex.height = 192
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.08, 0.5)
	tex.gradient = grad
	tr.texture = tex
	tr.visible = false
	return tr


static func make_upgrade_chip(upg: Resource, stacks: int, show_title: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.focus_mode = Control.FOCUS_NONE
	var accent := Color(0.84, 0.67, 0.38, 1.0)
	if "accent_color" in upg:
		accent = upg.get("accent_color")
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.062, 0.07, 0.90)
	sb.border_color = accent.darkened(0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	p.add_theme_stylebox_override("panel", sb)

	var base_txt := ""
	if show_title and "title" in upg:
		base_txt = str(upg.get("title"))
	elif "icon_tag" in upg:
		base_txt = str(upg.get("icon_tag"))
	var suffix := "×%d" % stacks if stacks > 1 else ""
	var lbl := make_label(base_txt + suffix, 13 if show_title else 11, accent.lerp(TEXT, 0.35))
	p.add_child(lbl)
	if "title" in upg and "description" in upg:
		p.tooltip_text = "%s: %s" % [str(upg.get("title")), str(upg.get("description"))]
	return p


static func fmt_time(sec: float) -> String:
	var total := maxi(0, int(sec))
	return "%d:%02d" % [total / 60, total % 60]
