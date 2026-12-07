extends Control
## 主菜单界面：100% 全键盘操作（W/S 选单、A/D 选起始房间 1..5、Space/Enter 确认）、内置键位图例与霓虹几何动态背景。

var selected_menu_idx: int = 0
var selected_start_room: int = 1
var _anim_time: float = 0.0

var _menu_panels: Array[PanelContainer] = []
var _menu_labels: Array[Label] = []
var _room_hint_label: Label


func _ready() -> void:
	GameManager.set_game_state(GameManager.GameState.TITLE)
	selected_start_room = clampi(GameManager.start_room_index, 1, 5)
	_build_ui()
	_refresh_menu()


func _process(delta: float) -> void:
	_anim_time += delta
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return

	var vp := get_viewport()
	if key_ev.is_action_pressed("move_up") or key_ev.is_action_pressed("ui_up") or key_ev.keycode == KEY_W or key_ev.keycode == KEY_UP:
		if vp != null:
			vp.set_input_as_handled()
		selected_menu_idx = (selected_menu_idx - 1 + _menu_panels.size()) % _menu_panels.size()
		_refresh_menu()
	elif key_ev.is_action_pressed("move_down") or key_ev.is_action_pressed("ui_down") or key_ev.keycode == KEY_S or key_ev.keycode == KEY_DOWN:
		if vp != null:
			vp.set_input_as_handled()
		selected_menu_idx = (selected_menu_idx + 1) % _menu_panels.size()
		_refresh_menu()
	elif key_ev.is_action_pressed("move_left") or key_ev.is_action_pressed("ui_left") or key_ev.keycode == KEY_A or key_ev.keycode == KEY_LEFT:
		if vp != null:
			vp.set_input_as_handled()
		selected_start_room = 5 if selected_start_room <= 1 else selected_start_room - 1
		_refresh_menu()
	elif key_ev.is_action_pressed("move_right") or key_ev.is_action_pressed("ui_right") or key_ev.keycode == KEY_D or key_ev.keycode == KEY_RIGHT:
		if vp != null:
			vp.set_input_as_handled()
		selected_start_room = 1 if selected_start_room >= 5 else selected_start_room + 1
		_refresh_menu()
	elif key_ev.is_action_pressed("ui_confirm") or key_ev.keycode == KEY_SPACE or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
		if vp != null:
			vp.set_input_as_handled()
		confirm_current()


func confirm_current() -> void:
	match selected_menu_idx:
		0:
			GameManager.start_new_run(selected_start_room, false)
		1:
			GameManager.enter_endless_mode()
		2:
			GameManager.enter_sandbox()


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var main_hbox := HBoxContainer.new()
	main_hbox.set_anchors_preset(Control.PRESET_CENTER)
	main_hbox.offset_left = -540.0
	main_hbox.offset_top = -270.0
	main_hbox.offset_right = 540.0
	main_hbox.offset_bottom = 270.0
	main_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	main_hbox.add_theme_constant_override("separation", 42)
	add_child(main_hbox)

	# 左侧：标题 + 主菜单选项
	var left_vbox := VBoxContainer.new()
	left_vbox.custom_minimum_size = Vector2(510.0, 0.0)
	left_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	left_vbox.add_theme_constant_override("separation", 16)
	main_hbox.add_child(left_vbox)

	var tag_lbl := Label.new()
	tag_lbl.text = "NEON GEOMETRIC ARC-ROGUELITE  ·  STAGE 3"
	tag_lbl.add_theme_font_size_override("font_size", 13)
	tag_lbl.add_theme_color_override("font_color", Color(0.55, 1.4, 2.2, 0.95))
	left_vbox.add_child(tag_lbl)

	var title_lbl := Label.new()
	title_lbl.text = "电弧回路  //  ARC LOOP"
	title_lbl.add_theme_font_size_override("font_size", 42)
	title_lbl.add_theme_color_override("font_color", Color(0.92, 0.98, 1.0, 1.0))
	title_lbl.add_theme_color_override("font_outline_color", Color(0.15, 0.45, 0.85, 0.9))
	title_lbl.add_theme_constant_override("outline_size", 6)
	left_vbox.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "围绕「联结」构建的 2D 俯视角电弧画圈 × 高等元素论动作肉鸽"
	sub_lbl.add_theme_font_size_override("font_size", 15)
	sub_lbl.add_theme_color_override("font_color", Color(0.72, 0.86, 0.98, 0.92))
	left_vbox.add_child(sub_lbl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 8.0)
	left_vbox.add_child(spacer)

	for i in range(3):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(490.0, 56.0)
		left_vbox.add_child(panel)
		_menu_panels.append(panel)

		var lbl := Label.new()
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 18)
		panel.add_child(lbl)
		_menu_labels.append(lbl)

	_room_hint_label = Label.new()
	_room_hint_label.add_theme_font_size_override("font_size", 13)
	_room_hint_label.add_theme_color_override("font_color", Color(0.65, 0.85, 0.98, 0.9))
	left_vbox.add_child(_room_hint_label)

	var nav_hint := Label.new()
	nav_hint.text = "[W/S / ↑↓] 切换菜单   |   [A/D / ←→] 选择起始房间 1-5   |   [Space/Enter] 确认"
	nav_hint.add_theme_font_size_override("font_size", 13)
	nav_hint.add_theme_color_override("font_color", Color(0.55, 0.95, 1.0, 0.95))
	left_vbox.add_child(nav_hint)

	# 右侧：内置全键盘操作说明面板
	var legend_panel := PanelContainer.new()
	legend_panel.custom_minimum_size = Vector2(470.0, 420.0)
	var legend_sb := StyleBoxFlat.new()
	legend_sb.bg_color = Color(0.04, 0.07, 0.14, 0.86)
	legend_sb.border_color = Color(0.35, 0.78, 1.0, 0.65)
	legend_sb.set_border_width_all(1)
	legend_sb.set_corner_radius_all(10)
	legend_sb.set_content_margin_all(20)
	legend_panel.add_theme_stylebox_override("panel", legend_sb)
	main_hbox.add_child(legend_panel)

	var legend_vbox := VBoxContainer.new()
	legend_vbox.add_theme_constant_override("separation", 10)
	legend_panel.add_child(legend_vbox)

	var legend_title := Label.new()
	legend_title.text = "全键盘零鼠标操作指南  [KEYBOARD CONTROLS]"
	legend_title.add_theme_font_size_override("font_size", 17)
	legend_title.add_theme_color_override("font_color", Color(0.65, 0.95, 1.0, 1.0))
	legend_vbox.add_child(legend_title)

	var controls := [
		["W A S D / ↑ ↓ ← →", "八方向高响应移动"],
		["Space / J  (按 T 切常驻)", "拖出电弧雷绳，绕闭合圈降下分形天雷"],
		["Shift / K", "相位冲刺（无敌帧，冲刺不断线）"],
		["Q / U", "原地插下当前装填的元素桩（上限 3 座）"],
		["Tab / I  或  1 2 3 4", "切换元素（1火 / 2水 / 3冰 / 4草）"],
		["E / L", "发射风场（短按±30°微吸附 / 长按慢放调角）"],
		["Esc", "暂停菜单（继续 / 重开 / 返回标题）"],
		["F1 / F2 / F3", "调试跳关重随 / 无敌开关 / 数学与对象池面板"],
	]
	for item in controls:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		legend_vbox.add_child(row)

		var k_lbl := Label.new()
		k_lbl.text = item[0]
		k_lbl.custom_minimum_size = Vector2(185.0, 0.0)
		k_lbl.add_theme_font_size_override("font_size", 13)
		k_lbl.add_theme_color_override("font_color", Color(0.55, 1.4, 2.2, 1.0))
		row.add_child(k_lbl)

		var d_lbl := Label.new()
		d_lbl.text = item[1]
		d_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.add_theme_font_size_override("font_size", 13)
		d_lbl.add_theme_color_override("font_color", Color(0.86, 0.93, 0.99, 0.95))
		row.add_child(d_lbl)


func _refresh_menu() -> void:
	var room_cfg := GameManager.load_room_config(selected_start_room)
	var room_title := room_cfg.room_name if room_cfg != null else "Room %d" % selected_start_room
	var endless_tag := "[已通关解锁]" if GameManager.endless_unlocked else "[自由挑战]"

	var texts := [
		"▶ 开始冒险  < 起始房间: Room %d / 5 >" % selected_start_room,
		"♾ 无尽模式  (Room 6+)  %s" % endless_tag,
		"🧪 自由训练场  (Stage 1/2 Sandbox)",
	]

	for i in range(_menu_panels.size()):
		var is_sel := (i == selected_menu_idx)
		_menu_labels[i].text = ("► " if is_sel else "   ") + texts[i]
		_menu_labels[i].add_theme_color_override(
			"font_color",
			Color(0.95, 1.0, 1.0, 1.0) if is_sel else Color(0.68, 0.78, 0.90, 0.90)
		)

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.22, 0.36, 0.94) if is_sel else Color(0.04, 0.07, 0.13, 0.80)
		sb.border_color = Color(0.55, 1.5, 2.6, 1.0) if is_sel else Color(0.24, 0.36, 0.52, 0.55)
		sb.set_border_width_all(2 if is_sel else 1)
		sb.set_corner_radius_all(8)
		sb.set_content_margin_all(14)
		_menu_panels[i].add_theme_stylebox_override("panel", sb)

	if _room_hint_label != null:
		_room_hint_label.text = "当前选择起始关卡: %s" % room_title


func _draw() -> void:
	var sz := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.025, 0.036, 0.07, 1.0), true)

	var grid_step := 72.0
	var grid_col := Color(0.08, 0.13, 0.24, 0.45)
	var x := 0.0
	while x <= sz.x:
		draw_line(Vector2(x, 0.0), Vector2(x, sz.y), grid_col, 1.0)
		x += grid_step
	var y := 0.0
	while y <= sz.y:
		draw_line(Vector2(0.0, y), Vector2(sz.x, y), grid_col, 1.0)
		y += grid_step

	var center := sz * 0.5
	draw_arc(center, 220.0, _anim_time * 0.5, _anim_time * 0.5 + PI * 1.4, 48, Color(0.35, 0.85, 1.9, 0.22), 2.5)
	draw_arc(center, 290.0, -_anim_time * 0.35, -_anim_time * 0.35 + PI * 1.2, 48, Color(0.45, 1.7, 1.4, 0.16), 2.0)
