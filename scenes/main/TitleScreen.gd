extends Control
## 主菜单界面：100% 全键盘操作（W/S 选单、A/D 选起始房间 1..5、Space/Enter 确认）+ 无缝鼠标悬停/点击、动态电弧回路徽章与暗石地牢氛围。

const GRID_SHADER_PATH: String = "res://shaders/grid_bg.gdshader"
const UI := preload("res://scenes/ui/UITheme.gd")
const KeybindModalScript := preload("res://scenes/ui/KeybindSettingsModal.gd")
const KeybindConfigScript := preload("res://autoload/KeybindConfig.gd")

const ELEMENT_ORBIT_COLORS: Array[Color] = [
	Color(0.95, 0.42, 0.22, 1.0), # 火
	Color(0.32, 0.68, 0.96, 1.0), # 水
	Color(0.56, 0.88, 0.98, 1.0), # 冰
	Color(0.46, 0.86, 0.44, 1.0), # 草
	Color(0.42, 0.90, 0.72, 1.0), # 风
]


class TitleArcEmblem extends Control:
	var anim_time: float = 0.0
	var selected_room: int = 1
	var selected_menu: int = 0
	var _motes: Array[Dictionary] = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		for i in range(16):
			_motes.append({
				"fx": fmod(0.11 + float(i) * 0.173, 0.92),
				"fy": fmod(0.08 + float(i) * 0.227, 0.90),
				"vy": -0.012 - fmod(float(i) * 0.0043, 0.014),
				"sz": 1.6 + fmod(float(i) * 0.41, 1.8),
				"phase": float(i) * 0.93,
				"is_arc": (i % 3 == 0),
			})

	func step(delta: float) -> void:
		anim_time += delta
		for m in _motes:
			var fy := float(m["fy"]) + float(m["vy"]) * delta
			if fy < -0.04:
				fy = 1.04
			m["fy"] = fy
		queue_redraw()

	func _draw() -> void:
		var sz := size
		if sz.x < 10.0 or sz.y < 10.0:
			return

		# 1. 远景缓慢上浮的微弱金尘与电弧微粒
		for m in _motes:
			var px := (float(m["fx"]) + sin(anim_time * 0.45 + float(m["phase"])) * 0.015) * sz.x
			var py := float(m["fy"]) * sz.y
			var r := float(m["sz"])
			var pulse := 0.55 + 0.45 * sin(anim_time * 1.8 + float(m["phase"]))
			var col := Color(0.44, 0.84, 0.98, 0.16 * pulse) if bool(m["is_arc"]) else Color(0.90, 0.74, 0.42, 0.14 * pulse)
			draw_circle(Vector2(px, py), r + 0.9, Color(0.04, 0.03, 0.05, 0.18 * pulse))
			draw_circle(Vector2(px, py), r, col)

		# 2. 居于左标题与右操作栏之间负空间的奥术「电弧回路」星盘图腾（不与左右栏重叠）
		var center := Vector2(sz.x * 0.505, sz.y * 0.48)
		var base_r := minf(sz.x, sz.y) * 0.205
		var is_boss_sel := (selected_menu == 0 and selected_room == 5)
		var primary_arc := Color(0.86, 0.36, 0.42, 1.0) if is_boss_sel else Color(0.46, 0.84, 0.98, 1.0)
		var gold := UI.GOLD
		var ink := UI.INK

		# 底层哑光暗石圆盘底纹
		draw_circle(center, base_r * 1.06, Color(0.055, 0.048, 0.068, 0.36))
		draw_arc(center, base_r * 1.06, 0.0, TAU, 64, Color(gold.r, gold.g, gold.b, 0.18), 1.5, true)
		draw_arc(center, base_r * 0.96, 0.0, TAU, 64, Color(gold.r, gold.g, gold.b, 0.11), 1.0, true)

		# 外圈刻度线（36 齿古铜星盘刻度）
		for i in range(36):
			var ang := anim_time * 0.06 + (TAU / 36.0) * float(i)
			var dir := Vector2.from_angle(ang)
			var is_major := (i % 6 == 0)
			var r0 := base_r * (0.93 if is_major else 0.97)
			var r1 := base_r * (1.06 if is_major else 1.03)
			draw_line(center + dir * r0, center + dir * r1, Color(gold.r, gold.g, gold.b, 0.28 if is_major else 0.12), 1.6 if is_major else 1.0, true)

		# 逆时针缓慢旋转的内嵌六芒符文框
		var hex_a := PackedVector2Array()
		var hex_b := PackedVector2Array()
		for i in range(3):
			var a1 := -anim_time * 0.14 + (TAU / 3.0) * float(i)
			var a2 := a1 + PI
			hex_a.append(center + Vector2.from_angle(a1) * (base_r * 0.72))
			hex_b.append(center + Vector2.from_angle(a2) * (base_r * 0.72))
		hex_a.append(hex_a[0])
		hex_b.append(hex_b[0])
		draw_polyline(hex_a, Color(gold.r, gold.g, gold.b, 0.14), 1.3, true)
		draw_polyline(hex_b, Color(gold.r, gold.g, gold.b, 0.14), 1.3, true)

		# 五大元素节点沿回路公转，节点间连缀微弱流动电弧
		var node_positions: Array[Vector2] = []
		var orbit_r := base_r * 0.78
		for i in range(5):
			var ang := anim_time * 0.22 + (TAU / 5.0) * float(i) - PI * 0.5
			node_positions.append(center + Vector2.from_angle(ang) * orbit_r)

		for i in range(5):
			var p0 := node_positions[i]
			var p1 := node_positions[(i + 1) % 5]
			var mid := (p0 + p1) * 0.5
			var diff := p1 - p0
			var perp := Vector2(-diff.y, diff.x).normalized()
			var seg_pts := PackedVector2Array([p0])
			for s in range(1, 5):
				var frac := float(s) / 5.0
				var base_pt := p0.lerp(p1, frac)
				var wobble := sin(anim_time * 5.6 + float(i) * 1.9 + float(s) * 2.7) * 5.2 * sin(frac * PI)
				seg_pts.append(base_pt + perp * wobble)
			seg_pts.append(p1)
			draw_polyline(seg_pts, Color(primary_arc.r, primary_arc.g, primary_arc.b, 0.14), 4.2, true)
			draw_polyline(seg_pts, Color(primary_arc.r, primary_arc.g, primary_arc.b, 0.42), 1.6, true)

			# 偶尔在节点与圆心间闪现微电弧
			var radial_pulse := pow(0.5 + 0.5 * sin(anim_time * 2.1 + float(i) * 1.45), 6.0)
			if radial_pulse > 0.15:
				var r_mid := center.lerp(p0, 0.5) + perp * (sin(anim_time * 11.0 + float(i)) * 6.0)
				draw_polyline(
					PackedVector2Array([center, r_mid, p0]),
					Color(primary_arc.r, primary_arc.g, primary_arc.b, 0.22 * radial_pulse),
					1.4,
					true
				)

		# 绘制 5 枚元素菱形桩节点（哑光实色 + 深墨描边）
		for i in range(5):
			var np := node_positions[i]
			var ncol := ELEMENT_ORBIT_COLORS[i]
			var nr := 7.0 + sin(anim_time * 2.8 + float(i) * 1.2) * 0.8
			var dia := PackedVector2Array([
				np + Vector2(0.0, -nr),
				np + Vector2(nr * 0.86, 0.0),
				np + Vector2(0.0, nr),
				np + Vector2(-nr * 0.86, 0.0),
			])
			var dia_loop := PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]])
			draw_circle(np, nr + 4.5, Color(ncol.r, ncol.g, ncol.b, 0.12))
			draw_colored_polygon(dia, ncol.darkened(0.12))
			draw_polyline(dia_loop, ink, 2.0, true)
			draw_circle(np, 2.2, Color(0.96, 0.94, 0.88, 0.86))

		# 中心电弧核印记
		var core_pulse := 1.0 + sin(anim_time * 3.0) * 0.05
		draw_circle(center, 22.0 * core_pulse, Color(primary_arc.r, primary_arc.g, primary_arc.b, 0.12))
		draw_arc(center, 22.0 * core_pulse, 0.0, TAU, 32, Color(gold.r, gold.g, gold.b, 0.45), 1.8, true)
		var bolt_pts := PackedVector2Array([
			center + Vector2(3.0, -13.0),
			center + Vector2(-6.0, 1.0),
			center + Vector2(1.0, 1.0),
			center + Vector2(-3.0, 13.0),
			center + Vector2(6.0, -1.0),
			center + Vector2(-1.0, -1.0),
		])
		draw_colored_polygon(bolt_pts, Color(gold.r, gold.g, gold.b, 0.72))
		var bolt_loop := PackedVector2Array([bolt_pts[0], bolt_pts[1], bolt_pts[2], bolt_pts[3], bolt_pts[4], bolt_pts[5], bolt_pts[0]])
		draw_polyline(bolt_loop, ink, 1.4, true)


var selected_menu_idx: int = 0
var selected_start_room: int = 1

var _grid_backdrop: ColorRect = null
var _grid_material: ShaderMaterial = null
var _emblem: TitleArcEmblem = null
var _menu_panels: Array[PanelContainer] = []
var _menu_labels: Array[Label] = []
var _room_pip_panels: Array[PanelContainer] = []
var _room_pip_labels: Array[Label] = []
var _room_hint_label: Label
var _record_badge_label: Label
var _legend_rows_box: VBoxContainer = null
var _settings_btn: PanelContainer = null
var _settings_btn_lbl: Label = null
var _settings_modal: Control = null
var _reveal_nodes: Array[CanvasItem] = []
var _reveal_tween: Tween = null
var _pulse_strength: float = 0.0


func _ready() -> void:
	GameManager.set_game_state(GameManager.GameState.TITLE)
	selected_start_room = clampi(GameManager.start_room_index, 1, 5)
	_build_ui()
	EventBus.keybinds_changed.connect(_rebuild_legend_rows)
	_refresh_menu()
	_play_entry_reveal()


func _exit_tree() -> void:
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
		_reveal_tween = null


func _process(delta: float) -> void:
	if _emblem != null and is_instance_valid(_emblem):
		_emblem.selected_room = selected_start_room
		_emblem.selected_menu = selected_menu_idx
		_emblem.step(delta)
	if _pulse_strength > 0.0:
		_pulse_strength = maxf(0.0, _pulse_strength - delta * 1.9)
		if _grid_material != null:
			_grid_material.set_shader_parameter("pulse_strength", _pulse_strength)


func _unhandled_input(event: InputEvent) -> void:
	if _settings_modal != null and _settings_modal.visible:
		return
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return

	var vp := get_viewport()
	if key_ev.keycode == KEY_O:
		if vp != null:
			vp.set_input_as_handled()
		open_keybind_settings()
		return
	if key_ev.is_action_pressed("move_up") or key_ev.is_action_pressed("ui_up") or key_ev.keycode == KEY_W or key_ev.keycode == KEY_UP:
		if vp != null:
			vp.set_input_as_handled()
		selected_menu_idx = (selected_menu_idx - 1 + _menu_panels.size()) % _menu_panels.size()
		_play_ui_sfx("ui_move")
		_trigger_backdrop_pulse(0.32)
		_refresh_menu()
	elif key_ev.is_action_pressed("move_down") or key_ev.is_action_pressed("ui_down") or key_ev.keycode == KEY_S or key_ev.keycode == KEY_DOWN:
		if vp != null:
			vp.set_input_as_handled()
		selected_menu_idx = (selected_menu_idx + 1) % _menu_panels.size()
		_play_ui_sfx("ui_move")
		_trigger_backdrop_pulse(0.32)
		_refresh_menu()
	elif key_ev.is_action_pressed("move_left") or key_ev.is_action_pressed("ui_left") or key_ev.keycode == KEY_A or key_ev.keycode == KEY_LEFT:
		if vp != null:
			vp.set_input_as_handled()
		selected_start_room = 5 if selected_start_room <= 1 else selected_start_room - 1
		_play_ui_sfx("ui_move")
		_trigger_backdrop_pulse(0.45)
		_refresh_menu()
	elif key_ev.is_action_pressed("move_right") or key_ev.is_action_pressed("ui_right") or key_ev.keycode == KEY_D or key_ev.keycode == KEY_RIGHT:
		if vp != null:
			vp.set_input_as_handled()
		selected_start_room = 1 if selected_start_room >= 5 else selected_start_room + 1
		_play_ui_sfx("ui_move")
		_trigger_backdrop_pulse(0.45)
		_refresh_menu()
	elif key_ev.is_action_pressed("ui_confirm") or key_ev.keycode == KEY_SPACE or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
		if vp != null:
			vp.set_input_as_handled()
		confirm_current()


func open_keybind_settings() -> void:
	if _settings_modal != null and _settings_modal.has_method("open_modal"):
		_play_ui_sfx("ui_confirm")
		_settings_modal.call("open_modal")


func confirm_current() -> void:
	_play_ui_sfx("ui_confirm")
	match selected_menu_idx:
		0:
			GameManager.start_new_run(selected_start_room, false)
		1:
			GameManager.enter_endless_mode()
		2:
			GameManager.enter_sandbox()
		3:
			GameManager.enter_tutorial()


func _play_ui_sfx(sfx_id: String) -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var am := tree.root.get_node_or_null("AudioManager")
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", sfx_id)


func _trigger_backdrop_pulse(strength: float = 0.4) -> void:
	_pulse_strength = clampf(strength, 0.0, 1.0)
	if _grid_material != null:
		_grid_material.set_shader_parameter("pulse_uv", Vector2(0.545, 0.49))
		_grid_material.set_shader_parameter("pulse_strength", _pulse_strength)


func _setup_grid_backdrop() -> void:
	if _grid_backdrop != null and is_instance_valid(_grid_backdrop):
		_grid_backdrop.queue_free()

	_grid_backdrop = ColorRect.new()
	_grid_backdrop.name = "GridBackdrop"
	_grid_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_grid_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid_backdrop.focus_mode = Control.FOCUS_NONE
	_grid_backdrop.show_behind_parent = true
	_grid_backdrop.color = Color(0.06, 0.055, 0.075, 1.0)

	_grid_material = null
	if ResourceLoader.exists(GRID_SHADER_PATH):
		var shader := ResourceLoader.load(GRID_SHADER_PATH) as Shader
		if shader != null:
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("bg_color", Color(0.132, 0.120, 0.145, 1.0))
			mat.set_shader_parameter("pulse_uv", Vector2(0.545, 0.49))
			mat.set_shader_parameter("pulse_strength", 0.0)
			mat.set_shader_parameter("tension_level", 0.0)
			_grid_backdrop.material = mat
			_grid_material = mat

	add_child(_grid_backdrop)
	move_child(_grid_backdrop, 0)


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_setup_grid_backdrop()
	add_child(UI.make_vignette(0.62))

	_emblem = TitleArcEmblem.new()
	_emblem.name = "TitleArcEmblem"
	_emblem.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_emblem)

	_reveal_nodes.clear()

	# 左侧：标题 + 主菜单选项 + 5 房选择器（哈迪斯式左侧竖排版式）
	var left_vbox := VBoxContainer.new()
	left_vbox.anchor_top = 0.5
	left_vbox.anchor_bottom = 0.5
	left_vbox.offset_left = 64.0
	left_vbox.offset_top = -286.0
	left_vbox.offset_right = 510.0
	left_vbox.offset_bottom = 286.0
	left_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	left_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_vbox.add_theme_constant_override("separation", 9)
	add_child(left_vbox)

	var tag_badge := UI.make_pill_badge("ARCANE DUNGEON ROGUELITE  ·  V1.0 FINAL", UI.GOLD_DIM, 11)
	tag_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left_vbox.add_child(tag_badge)
	_reveal_nodes.append(tag_badge)

	var title_lbl := UI.make_label("电弧回路", 72, UI.GOLD_BRIGHT, 8, true)
	left_vbox.add_child(title_lbl)
	_reveal_nodes.append(title_lbl)

	var eng_lbl := UI.make_label("A R C   L O O P", 17, UI.GOLD_DIM, 2)
	left_vbox.add_child(eng_lbl)

	var div_left := UI.make_divider(340.0, UI.GOLD_DIM)
	div_left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left_vbox.add_child(div_left)

	var sub_lbl := UI.make_label("围绕「联结」构建的 2D 俯视角电弧画圈 × 高等元素论动作肉鸽", 14, UI.TEXT_DIM, 2)
	left_vbox.add_child(sub_lbl)
	_reveal_nodes.append(sub_lbl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 10.0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_vbox.add_child(spacer)

	_menu_panels.clear()
	_menu_labels.clear()
	for i in range(4):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(416.0, 46.0)
		panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var menu_idx := i
		panel.mouse_entered.connect(func() -> void:
			_on_menu_hovered(menu_idx)
		)
		panel.gui_input.connect(func(ev: InputEvent) -> void:
			_on_menu_gui_input(ev, menu_idx)
		)
		left_vbox.add_child(panel)
		_menu_panels.append(panel)
		_reveal_nodes.append(panel)

		var lbl := UI.make_label("", 20, UI.TEXT_DIM, 3, true)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(lbl)
		_menu_labels.append(lbl)

	# 起始房间快捷可视化刻度条（支持 A/D 或直接点击切换 Room 1..5）
	var room_strip := HBoxContainer.new()
	room_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_strip.add_theme_constant_override("separation", 6)
	left_vbox.add_child(room_strip)
	_reveal_nodes.append(room_strip)

	var strip_caption := UI.make_label("起始层级", 12, UI.TEXT_FAINT, 2)
	strip_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	room_strip.add_child(strip_caption)

	_room_pip_panels.clear()
	_room_pip_labels.clear()
	for r_idx in range(1, 6):
		var pip := PanelContainer.new()
		pip.custom_minimum_size = Vector2(54.0 if r_idx == 5 else 40.0, 24.0)
		pip.mouse_filter = Control.MOUSE_FILTER_STOP
		pip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var target_r := r_idx
		pip.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				selected_menu_idx = 0
				selected_start_room = target_r
				_play_ui_sfx("ui_move")
				_trigger_backdrop_pulse(0.45)
				_refresh_menu()
		)
		var pip_lbl := UI.make_label("R5★" if r_idx == 5 else "R%d" % r_idx, 11, UI.TEXT_DIM, 2)
		pip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pip.add_child(pip_lbl)
		room_strip.add_child(pip)
		_room_pip_panels.append(pip)
		_room_pip_labels.append(pip_lbl)

	_room_hint_label = UI.make_label("", 13, UI.TEXT_DIM, 2)
	left_vbox.add_child(_room_hint_label)

	_record_badge_label = UI.make_label("", 13, UI.OK, 2)
	_record_badge_label.visible = false
	left_vbox.add_child(_record_badge_label)

	var nav_hint := UI.make_hint_row([["W/S", "选择"], ["A/D", "起始房间"], ["Space", "确认"], ["O", "按键设置"], ["M", "静音"]])
	left_vbox.add_child(nav_hint)
	_reveal_nodes.append(nav_hint)

	# 右侧：精排键帽对照面板（加宽杜绝折行，分战斗/系统两组 + 一键进入按键自定义）
	var legend_panel := PanelContainer.new()
	legend_panel.anchor_left = 1.0
	legend_panel.anchor_right = 1.0
	legend_panel.anchor_top = 0.5
	legend_panel.anchor_bottom = 0.5
	legend_panel.offset_left = -436.0
	legend_panel.offset_right = -42.0
	legend_panel.offset_top = -244.0
	legend_panel.offset_bottom = 244.0
	legend_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	legend_panel.add_theme_stylebox_override("panel", UI.modal_frame_style(UI.FRAME, 18.0))
	add_child(legend_panel)
	_reveal_nodes.append(legend_panel)

	var legend_vbox := VBoxContainer.new()
	legend_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	legend_vbox.add_theme_constant_override("separation", 8)
	legend_panel.add_child(legend_vbox)

	var legend_hdr := HBoxContainer.new()
	legend_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend_hdr.add_theme_constant_override("separation", 8)
	legend_vbox.add_child(legend_hdr)

	legend_hdr.add_child(UI.make_label("操作指南", 17, UI.GOLD, 3, true))
	var hdr_sp := Control.new()
	hdr_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend_hdr.add_child(hdr_sp)
	legend_hdr.add_child(UI.make_pill_badge("支持自定义改键", UI.ARC_CYAN, 10))

	var div_right := UI.make_divider(350.0, UI.FRAME)
	div_right.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	legend_vbox.add_child(div_right)

	_legend_rows_box = VBoxContainer.new()
	_legend_rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legend_rows_box.add_theme_constant_override("separation", 8)
	legend_vbox.add_child(_legend_rows_box)
	_rebuild_legend_rows()

	var btn_div := UI.make_divider(350.0, UI.FRAME_DIM)
	btn_div.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	legend_vbox.add_child(btn_div)

	_settings_btn = PanelContainer.new()
	_settings_btn.name = "KeybindSettingsButton"
	_settings_btn.custom_minimum_size = Vector2(354.0, 38.0)
	_settings_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_settings_button(false)
	_settings_btn.mouse_entered.connect(func() -> void:
		_style_settings_button(true)
		_play_ui_sfx("ui_move")
	)
	_settings_btn.mouse_exited.connect(func() -> void:
		_style_settings_button(false)
	)
	_settings_btn.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			open_keybind_settings()
	)
	_settings_btn_lbl = UI.make_label("⚙  自定义按键与震屏设置   [O]", 14, UI.GOLD_BRIGHT, 3, true)
	_settings_btn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_btn_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings_btn.add_child(_settings_btn_lbl)
	legend_vbox.add_child(_settings_btn)

	_settings_modal = KeybindModalScript.new()
	add_child(_settings_modal)


func _style_settings_button(hovered: bool) -> void:
	if _settings_btn == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.22 if hovered else 0.11)
	sb.border_color = UI.GOLD_BRIGHT if hovered else UI.GOLD_DIM
	sb.set_border_width_all(2 if hovered else 1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	_settings_btn.add_theme_stylebox_override("panel", sb)


func _rebuild_legend_rows() -> void:
	if _legend_rows_box == null or not is_instance_valid(_legend_rows_box):
		return
	for ch in _legend_rows_box.get_children():
		ch.queue_free()

	var move_lbl := KeybindConfigScript.get_movement_compact_label()
	var rope_keys := KeybindConfigScript.get_action_pair_labels("rope_hold", true, 2)
	var toggle_key := KeybindConfigScript.get_action_primary_label("toggle_rope_mode", true)
	var dash_keys := KeybindConfigScript.get_action_pair_labels("dash", true, 2)
	var pylon_keys := KeybindConfigScript.get_action_pair_labels("cast_pylon", true, 2)
	var cycle_key := KeybindConfigScript.get_action_primary_label("cycle_element", true)
	var elem_keys := "%s-%s" % [
		KeybindConfigScript.get_action_primary_label("select_element_pyro", true),
		KeybindConfigScript.get_action_primary_label("select_element_dendro", true),
	]
	var wind_keys := KeybindConfigScript.get_action_pair_labels("wind_skill", true, 2)
	var mute_key := KeybindConfigScript.get_action_primary_label("mute_audio", true)

	var combat_controls := [
		[[move_lbl], "八方向移动与朝向"],
		[rope_keys, "拖出雷绳，画圈落雷（%s 切常驻）" % toggle_key],
		[dash_keys, "相位冲刺（无敌帧不断线）"],
		[pylon_keys, "原地插元素桩（场上上限 3）"],
		[[cycle_key, elem_keys], "切换装填元素（火/水/冰/草）"],
		[wind_keys, "风场聚怪扩散（长按慢放调角）"],
	]
	_append_control_rows(_legend_rows_box, combat_controls)

	var mid_div := UI.make_divider(350.0, UI.FRAME_DIM)
	mid_div.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_legend_rows_box.add_child(mid_div)

	var sys_controls := [
		[[mute_key], "全局静音开关"],
		[["Esc"], "暂停菜单与构筑/按键设置"],
		[["F1", "F2", "F3"], "跳关 / 无敌 / 数据调试面板"],
	]
	_append_control_rows(_legend_rows_box, sys_controls)


func _append_control_rows(parent: VBoxContainer, items: Array) -> void:
	for item in items:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		parent.add_child(row)

		var keys_box := HBoxContainer.new()
		keys_box.custom_minimum_size = Vector2(124.0, 0.0)
		keys_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		keys_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		keys_box.add_theme_constant_override("separation", 4)
		row.add_child(keys_box)

		var keys: Array = item[0]
		for k_idx in range(keys.size()):
			if k_idx > 0:
				keys_box.add_child(UI.make_label("/", 10, UI.TEXT_FAINT))
			keys_box.add_child(UI.make_keycap(str(keys[k_idx]), 10))

		var d_lbl := UI.make_label(str(item[1]), 12, UI.TEXT_DIM)
		d_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(d_lbl)


func _on_menu_hovered(idx: int) -> void:
	if idx < 0 or idx >= _menu_panels.size() or idx == selected_menu_idx:
		return
	selected_menu_idx = idx
	_play_ui_sfx("ui_move")
	_trigger_backdrop_pulse(0.28)
	_refresh_menu()


func _on_menu_gui_input(event: InputEvent, idx: int) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			selected_menu_idx = idx
			_refresh_menu()
			confirm_current()


func _play_entry_reveal() -> void:
	if _reveal_nodes.is_empty():
		return
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
	_reveal_tween = create_tween()
	var count := _reveal_nodes.size()
	var step_delay := 0.032
	for i in range(count):
		var item := _reveal_nodes[i]
		if item == null or not is_instance_valid(item):
			continue
		item.modulate.a = 0.0
		_reveal_tween.parallel().tween_property(item, "modulate:a", 1.0, 0.18).set_delay(float(i) * step_delay).set_ease(Tween.EASE_OUT)


func _refresh_menu() -> void:
	var room_cfg := GameManager.load_room_config(selected_start_room)
	var room_title := room_cfg.room_name if room_cfg != null else "Room %d" % selected_start_room
	var endless_tag := "[已通关解锁]" if GameManager.endless_unlocked else "[自由挑战]"

	var is_first_play := (GameManager.best_room_reached <= 1 and not GameManager.endless_unlocked)
	var tutorial_text := "新手教学   ·   交互试炼 · 推荐首玩" if is_first_play else "新手教学      ·   交互式上手试炼"

	var texts := [
		"开始冒险      ‹ Room %d / 5 ›" % selected_start_room,
		"无尽模式   %s" % endless_tag,
		"自由训练场",
		tutorial_text,
	]

	for i in range(_menu_panels.size()):
		var is_sel := (i == selected_menu_idx)
		var accent := UI.DANGER.lerp(UI.GOLD, 0.35) if (i == 0 and selected_start_room == 5) else UI.GOLD
		_menu_labels[i].text = ("▸  " + texts[i]) if is_sel else texts[i]
		_menu_labels[i].add_theme_font_size_override("font_size", 22 if is_sel else 20)
		_menu_labels[i].add_theme_color_override("font_color", UI.GOLD_BRIGHT if is_sel else UI.TEXT_DIM)
		_menu_panels[i].add_theme_stylebox_override("panel", UI.band_style(is_sel, accent))

	for i in range(_room_pip_panels.size()):
		var r_num := i + 1
		var is_active := (r_num == selected_start_room)
		var is_boss := (r_num == 5)
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(3)
		sb.set_content_margin_all(2.0)
		if is_active:
			var col := UI.DANGER if is_boss else UI.GOLD
			sb.bg_color = Color(col.r, col.g, col.b, 0.24)
			sb.border_color = col
			sb.set_border_width_all(2)
			_room_pip_labels[i].add_theme_color_override("font_color", UI.GOLD_BRIGHT if not is_boss else Color(1.0, 0.68, 0.66, 1.0))
		else:
			sb.bg_color = Color(0.11, 0.098, 0.12, 0.85)
			sb.border_color = UI.FRAME_DIM
			sb.set_border_width_all(1)
			_room_pip_labels[i].add_theme_color_override("font_color", UI.TEXT_FAINT)
		_room_pip_panels[i].add_theme_stylebox_override("panel", sb)

	if _grid_material != null:
		_grid_material.set_shader_parameter("tension_level", 0.28 if (selected_menu_idx == 0 and selected_start_room == 5) else 0.0)

	if _room_hint_label != null:
		match selected_menu_idx:
			0:
				_room_hint_label.text = "起始关卡: %s" % room_title
			1:
				var endless_desc := "已通关解锁 · 6层起连续递增波次与循环Boss" if GameManager.endless_unlocked else "自由挑战 · 通关Room 5正式解锁（当前可提前试玩）"
				_room_hint_label.text = "无尽模式: %s" % endless_desc
			2:
				_room_hint_label.text = "自由训练: 零压力召唤元素桩、木桩与Boss，演练元素反应连携"
			3:
				_room_hint_label.text = "新手教学: 移动画圈 -> 闭合落雷 -> 造桩连线 -> 飓风扩散 -> 实战"
			_:
				_room_hint_label.text = "起始关卡: %s" % room_title

	if _record_badge_label != null:
		var show_badge := (GameManager.best_room_reached > 1 or GameManager.endless_unlocked)
		_record_badge_label.visible = show_badge
		if show_badge:
			if GameManager.endless_unlocked and GameManager.best_endless_room >= 6:
				_record_badge_label.text = "会话战绩: 最高抵达 Room %d  ·  无尽模式已解锁 (无尽最高 Room %d)" % [GameManager.best_room_reached, GameManager.best_endless_room]
			elif GameManager.endless_unlocked:
				_record_badge_label.text = "会话战绩: 最高抵达 Room %d  ·  无尽模式已解锁" % GameManager.best_room_reached
			else:
				_record_badge_label.text = "会话最佳纪录: 最高抵达 Room %d / 5" % GameManager.best_room_reached
