extends Control
## 主菜单界面：100% 全键盘操作（W/S 选单、A/D 选起始房间 1..5、Space/Enter 确认）、内置键位图例与暗石地牢氛围背景。

const GRID_SHADER_PATH: String = "res://shaders/grid_bg.gdshader"
const UI := preload("res://scenes/ui/UITheme.gd")

var selected_menu_idx: int = 0
var selected_start_room: int = 1

var _grid_backdrop: ColorRect = null
var _menu_panels: Array[PanelContainer] = []
var _menu_labels: Array[Label] = []
var _room_hint_label: Label
var _record_badge_label: Label


func _ready() -> void:
	GameManager.set_game_state(GameManager.GameState.TITLE)
	selected_start_room = clampi(GameManager.start_room_index, 1, 5)
	_build_ui()
	_refresh_menu()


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
		_play_ui_sfx("ui_move")
		_refresh_menu()
	elif key_ev.is_action_pressed("move_down") or key_ev.is_action_pressed("ui_down") or key_ev.keycode == KEY_S or key_ev.keycode == KEY_DOWN:
		if vp != null:
			vp.set_input_as_handled()
		selected_menu_idx = (selected_menu_idx + 1) % _menu_panels.size()
		_play_ui_sfx("ui_move")
		_refresh_menu()
	elif key_ev.is_action_pressed("move_left") or key_ev.is_action_pressed("ui_left") or key_ev.keycode == KEY_A or key_ev.keycode == KEY_LEFT:
		if vp != null:
			vp.set_input_as_handled()
		selected_start_room = 5 if selected_start_room <= 1 else selected_start_room - 1
		_play_ui_sfx("ui_move")
		_refresh_menu()
	elif key_ev.is_action_pressed("move_right") or key_ev.is_action_pressed("ui_right") or key_ev.keycode == KEY_D or key_ev.keycode == KEY_RIGHT:
		if vp != null:
			vp.set_input_as_handled()
		selected_start_room = 1 if selected_start_room >= 5 else selected_start_room + 1
		_play_ui_sfx("ui_move")
		_refresh_menu()
	elif key_ev.is_action_pressed("ui_confirm") or key_ev.keycode == KEY_SPACE or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
		if vp != null:
			vp.set_input_as_handled()
		confirm_current()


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


func _setup_grid_backdrop() -> void:
	if _grid_backdrop != null and is_instance_valid(_grid_backdrop):
		_grid_backdrop.queue_free()

	_grid_backdrop = ColorRect.new()
	_grid_backdrop.name = "GridBackdrop"
	_grid_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_grid_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid_backdrop.focus_mode = Control.FOCUS_NONE
	_grid_backdrop.show_behind_parent = true
	_grid_backdrop.color = Color(0.024, 0.036, 0.070, 1.0)

	if ResourceLoader.exists(GRID_SHADER_PATH):
		var shader := ResourceLoader.load(GRID_SHADER_PATH) as Shader
		if shader != null:
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("bg_color", Color(0.085, 0.078, 0.090, 1.0))
			mat.set_shader_parameter("pulse_uv", Vector2(0.5, 0.5))
			mat.set_shader_parameter("pulse_strength", 0.0)
			mat.set_shader_parameter("tension_level", 0.0)
			_grid_backdrop.material = mat

	add_child(_grid_backdrop)
	move_child(_grid_backdrop, 0)


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_setup_grid_backdrop()
	add_child(UI.make_vignette())

	# 左侧：标题 + 主菜单选项（无外框，哈迪斯式左侧竖排版式）
	var left_vbox := VBoxContainer.new()
	left_vbox.anchor_top = 0.5
	left_vbox.anchor_bottom = 0.5
	left_vbox.offset_left = 96.0
	left_vbox.offset_top = -270.0
	left_vbox.offset_right = 656.0
	left_vbox.offset_bottom = 270.0
	left_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	left_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_vbox.add_theme_constant_override("separation", 10)
	add_child(left_vbox)

	var tag_lbl := UI.make_label("ARCANE DUNGEON ROGUELITE  ·  V1.0 FINAL", 12, UI.TEXT_FAINT)
	left_vbox.add_child(tag_lbl)

	var title_lbl := UI.make_label("电弧回路", 72, UI.GOLD, 8, true)
	left_vbox.add_child(title_lbl)

	var eng_lbl := UI.make_label("A R C   L O O P", 18, UI.TEXT_DIM)
	left_vbox.add_child(eng_lbl)

	var div_left := UI.make_divider(320.0)
	div_left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left_vbox.add_child(div_left)

	var sub_lbl := UI.make_label("围绕「联结」构建的 2D 俯视角电弧画圈 × 高等元素论动作肉鸽", 14, UI.TEXT_DIM)
	left_vbox.add_child(sub_lbl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 14.0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_vbox.add_child(spacer)

	for i in range(4):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(440.0, 46.0)
		panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		left_vbox.add_child(panel)
		_menu_panels.append(panel)

		var lbl := UI.make_label("", 20, UI.TEXT_DIM, 3, true)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(lbl)
		_menu_labels.append(lbl)

	_room_hint_label = UI.make_label("", 13, UI.TEXT_DIM)
	left_vbox.add_child(_room_hint_label)

	_record_badge_label = UI.make_label("", 13, UI.OK)
	_record_badge_label.visible = false
	left_vbox.add_child(_record_badge_label)

	var nav_hint := UI.make_hint_row([["W/S", "选择"], ["A/D", "起始房间"], ["Space", "确认"], ["M", "静音"]])
	left_vbox.add_child(nav_hint)

	# 右侧：紧凑按键键帽对照面板
	var legend_panel := PanelContainer.new()
	legend_panel.anchor_left = 1.0
	legend_panel.anchor_right = 1.0
	legend_panel.anchor_top = 0.5
	legend_panel.anchor_bottom = 0.5
	legend_panel.offset_left = -440.0
	legend_panel.offset_right = -80.0
	legend_panel.offset_top = -190.0
	legend_panel.offset_bottom = 190.0
	legend_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend_panel.add_theme_stylebox_override(
		"panel",
		UI.panel_style(Color(0.075, 0.065, 0.080, 0.70), UI.FRAME_DIM, 1, 18.0)
	)
	add_child(legend_panel)

	var legend_vbox := VBoxContainer.new()
	legend_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend_vbox.add_theme_constant_override("separation", 10)
	legend_panel.add_child(legend_vbox)

	var legend_title := UI.make_label("操作", 16, UI.GOLD, 3, true)
	legend_vbox.add_child(legend_title)

	var div_right := UI.make_divider(300.0)
	div_right.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	legend_vbox.add_child(div_right)

	var controls := [
		[["WASD"], "移动"],
		[["Space", "J"], "拖出雷绳，画圈落雷（T 切常驻）"],
		[["Shift", "K"], "相位冲刺"],
		[["Q", "U"], "插下元素桩（上限 3）"],
		[["Tab", "1-4"], "切换元素"],
		[["E", "L"], "风场（长按慢放调角）"],
		[["M"], "全局静音"],
		[["Esc"], "暂停菜单"],
		[["F1", "F2", "F3"], "调试"],
	]
	for item in controls:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		legend_vbox.add_child(row)

		var keys_box := HBoxContainer.new()
		keys_box.custom_minimum_size = Vector2(150.0, 0.0)
		keys_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		keys_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		keys_box.add_theme_constant_override("separation", 4)
		row.add_child(keys_box)

		var keys: Array = item[0]
		for k_idx in range(keys.size()):
			if k_idx > 0:
				keys_box.add_child(UI.make_label("/", 11, UI.TEXT_FAINT))
			keys_box.add_child(UI.make_keycap(str(keys[k_idx]), 10))

		var d_lbl := UI.make_label(str(item[1]), 12, UI.TEXT_DIM)
		d_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.custom_minimum_size = Vector2(170.0, 0.0)
		row.add_child(d_lbl)


func _refresh_menu() -> void:
	var room_cfg := GameManager.load_room_config(selected_start_room)
	var room_title := room_cfg.room_name if room_cfg != null else "Room %d" % selected_start_room
	var endless_tag := "[已通关解锁]" if GameManager.endless_unlocked else "[自由挑战]"

	var is_first_play := (GameManager.best_room_reached <= 1 and not GameManager.endless_unlocked)
	var tutorial_text := "新手教学   ·  交互试炼 · 推荐首玩" if is_first_play else "新手教学      ·   交互式上手试炼"

	var texts := [
		"开始冒险      ‹ Room %d / 5 ›" % selected_start_room,
		"无尽模式   %s" % endless_tag,
		"自由训练场",
		tutorial_text,
	]

	for i in range(_menu_panels.size()):
		var is_sel := (i == selected_menu_idx)
		_menu_labels[i].text = texts[i]
		_menu_labels[i].add_theme_font_size_override("font_size", 22 if is_sel else 20)
		_menu_labels[i].add_theme_color_override("font_color", UI.GOLD if is_sel else UI.TEXT_DIM)
		_menu_panels[i].add_theme_stylebox_override("panel", UI.band_style(is_sel))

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
