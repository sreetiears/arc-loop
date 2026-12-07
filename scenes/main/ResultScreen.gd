extends Control
## 通关胜利 / 战败结算界面：展示局内统计与已获词条，100% 全键盘操作（无尽模式 / 重新开始 / 返回标题）。

var selected_idx: int = 0
var _options: Array[Dictionary] = []
var _option_panels: Array[PanelContainer] = []
var _option_labels: Array[Label] = []
var _anim_time: float = 0.0


func _ready() -> void:
	GameManager.set_game_state(GameManager.GameState.RESULT)
	_build_options()
	_build_ui()
	_refresh_selection()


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
		if not _option_panels.is_empty():
			selected_idx = (selected_idx - 1 + _option_panels.size()) % _option_panels.size()
			_refresh_selection()
	elif key_ev.is_action_pressed("move_down") or key_ev.is_action_pressed("ui_down") or key_ev.keycode == KEY_S or key_ev.keycode == KEY_DOWN:
		if vp != null:
			vp.set_input_as_handled()
		if not _option_panels.is_empty():
			selected_idx = (selected_idx + 1) % _option_panels.size()
			_refresh_selection()
	elif key_ev.is_action_pressed("ui_confirm") or key_ev.keycode == KEY_SPACE or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
		if vp != null:
			vp.set_input_as_handled()
		confirm_current()


func get_options() -> Array[Dictionary]:
	return _options


func confirm_current() -> void:
	if _options.is_empty():
		return
	var idx := clampi(selected_idx, 0, _options.size() - 1)
	var action := str(_options[idx].get("action", "title"))
	match action:
		"endless":
			GameManager.enter_endless_mode()
		"restart":
			if GameManager.run_victory:
				GameManager.start_new_run(1, false)
			else:
				GameManager.start_new_run(GameManager.start_room_index, GameManager.is_endless_mode)
		"title":
			GameManager.return_to_title()


func _build_options() -> void:
	_options.clear()
	if GameManager.run_victory:
		_options.append({"action": "endless", "label": "♾ 进入无尽模式  (Enter Endless Mode · Room 6+)"})
	_options.append({"action": "restart", "label": "↻ 重新开始  (Restart Run)"})
	_options.append({"action": "title", "label": "⌂ 返回主菜单  (Return to Title)"})


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var center_panel := PanelContainer.new()
	center_panel.set_anchors_preset(Control.PRESET_CENTER)
	center_panel.offset_left = -360.0
	center_panel.offset_top = -270.0
	center_panel.offset_right = 360.0
	center_panel.offset_bottom = 270.0

	var border_col := Color(0.45, 2.1, 1.3, 0.9) if GameManager.run_victory else Color(2.2, 0.45, 0.65, 0.9)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.12, 0.92)
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(26)
	center_panel.add_theme_stylebox_override("panel", sb)
	add_child(center_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	center_panel.add_child(vbox)

	var header := Label.new()
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 34)
	if GameManager.run_victory:
		header.text = "⚡ 通关胜利  //  ARC LOOP VICTORY"
		header.add_theme_color_override("font_color", Color(0.55, 2.2, 1.4, 1.0))
	else:
		header.text = "✕ 回路中断  //  RUN TERMINATED"
		header.add_theme_color_override("font_color", Color(2.2, 0.65, 0.78, 1.0))
	vbox.add_child(header)

	var sub := Label.new()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 15)
	sub.text = "谐振核心已崩解，无尽回廊现已解锁！" if GameManager.run_victory else "电弧过载熄灭，调整构筑再次挑战！"
	sub.add_theme_color_override("font_color", Color(0.78, 0.90, 1.0, 0.92))
	vbox.add_child(sub)

	var stats_panel := PanelContainer.new()
	var stats_sb := StyleBoxFlat.new()
	stats_sb.bg_color = Color(0.06, 0.10, 0.18, 0.85)
	stats_sb.border_color = Color(0.28, 0.45, 0.68, 0.55)
	stats_sb.set_border_width_all(1)
	stats_sb.set_corner_radius_all(8)
	stats_sb.set_content_margin_all(14)
	stats_panel.add_theme_stylebox_override("panel", stats_sb)
	vbox.add_child(stats_panel)

	var stats_vbox := VBoxContainer.new()
	stats_vbox.add_theme_constant_override("separation", 6)
	stats_panel.add_child(stats_vbox)

	var mode_tag := " (Endless)" if GameManager.is_endless_mode else ""
	var stats_lbl := Label.new()
	stats_lbl.add_theme_font_size_override("font_size", 15)
	stats_lbl.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0, 1.0))
	stats_lbl.text = (
		"抵达房间: Room %d%s   |   存活时长: %.1f s\n" % [GameManager.current_room_index, mode_tag, GameManager.run_elapsed_sec]
		+ "总击杀数: %d   |   元素反应触发: %d 次" % [GameManager.run_kills, GameManager.run_reactions]
	)
	stats_vbox.add_child(stats_lbl)

	var upg_lbl := Label.new()
	upg_lbl.add_theme_font_size_override("font_size", 13)
	upg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	upg_lbl.add_theme_color_override("font_color", Color(0.68, 0.88, 1.0, 0.95))
	upg_lbl.text = "本局强化词条: " + _format_acquired_upgrades()
	stats_vbox.add_child(upg_lbl)

	for opt in _options:
		var btn_panel := PanelContainer.new()
		btn_panel.custom_minimum_size = Vector2(560.0, 48.0)
		vbox.add_child(btn_panel)
		_option_panels.append(btn_panel)

		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 17)
		lbl.text = str(opt["label"])
		btn_panel.add_child(lbl)
		_option_labels.append(lbl)

	var nav_hint := Label.new()
	nav_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nav_hint.add_theme_font_size_override("font_size", 13)
	nav_hint.add_theme_color_override("font_color", Color(0.62, 0.84, 0.98, 0.9))
	nav_hint.text = "[W/S / ↑↓] 切换选项   |   [Space / Enter] 确认"
	vbox.add_child(nav_hint)


func _format_acquired_upgrades() -> String:
	if GameManager.acquired_upgrade_list.is_empty():
		return "无"
	var parts: Array[String] = []
	var seen: Dictionary = {}
	for upg in GameManager.acquired_upgrade_list:
		if upg == null or seen.has(upg.id):
			continue
		seen[upg.id] = true
		var stacks := GameManager.get_upgrade_stacks(upg.id)
		parts.append("%s%s" % [upg.title, "×%d" % stacks if stacks > 1 else ""])
	return " · ".join(parts)


func _refresh_selection() -> void:
	for i in range(_option_panels.size()):
		var is_sel := (i == selected_idx)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.11, 0.22, 0.36, 0.95) if is_sel else Color(0.05, 0.08, 0.14, 0.84)
		sb.border_color = Color(0.55, 1.4, 2.5, 1.0) if is_sel else Color(0.25, 0.36, 0.52, 0.55)
		sb.set_border_width_all(2 if is_sel else 1)
		sb.set_corner_radius_all(8)
		_option_panels[i].add_theme_stylebox_override("panel", sb)

		var prefix := "► " if is_sel else "   "
		_option_labels[i].text = prefix + str(_options[i]["label"])
		_option_labels[i].add_theme_color_override(
			"font_color",
			Color(0.96, 1.0, 1.0, 1.0) if is_sel else Color(0.70, 0.80, 0.90, 0.90)
		)


func _draw() -> void:
	var sz := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.03, 0.06, 1.0), true)
	var center := sz * 0.5
	var ring_col := Color(0.35, 1.8, 1.1, 0.18) if GameManager.run_victory else Color(1.8, 0.35, 0.55, 0.18)
	draw_arc(center, 250.0, _anim_time * 0.4, _anim_time * 0.4 + PI * 1.5, 48, ring_col, 2.4)
