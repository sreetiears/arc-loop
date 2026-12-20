extends Control
## 通关胜利 / 战败结算界面：展示局内统计与已获词条，100% 全键盘操作（无尽模式 / 重新开始 / 返回标题）。

const GRID_SHADER_PATH: String = "res://shaders/grid_bg.gdshader"
const UI := preload("res://scenes/ui/UITheme.gd")

var selected_idx: int = 0
var _options: Array[Dictionary] = []
var _option_panels: Array[PanelContainer] = []
var _option_labels: Array[Label] = []
var _grid_backdrop: ColorRect = null
var _reveal_nodes: Array[CanvasItem] = []
var _reveal_tween: Tween = null


func _ready() -> void:
	GameManager.set_game_state(GameManager.GameState.RESULT)
	_build_options()
	_build_ui()
	_refresh_selection()
	_play_entry_reveal()


func _exit_tree() -> void:
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
		_reveal_tween = null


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
			_play_ui_sfx("ui_move")
			_refresh_selection()
	elif key_ev.is_action_pressed("move_down") or key_ev.is_action_pressed("ui_down") or key_ev.keycode == KEY_S or key_ev.keycode == KEY_DOWN:
		if vp != null:
			vp.set_input_as_handled()
		if not _option_panels.is_empty():
			selected_idx = (selected_idx + 1) % _option_panels.size()
			_play_ui_sfx("ui_move")
			_refresh_selection()
	elif key_ev.is_action_pressed("ui_confirm") or key_ev.keycode == KEY_SPACE or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
		if vp != null:
			vp.set_input_as_handled()
		confirm_current()
	elif key_ev.is_action_pressed("reset_arena") or key_ev.keycode == KEY_R:
		if vp != null:
			vp.set_input_as_handled()
		_play_ui_sfx("ui_confirm")
		GameManager.start_new_run()


func get_options() -> Array[Dictionary]:
	return _options


func confirm_current() -> void:
	if _options.is_empty():
		return
	_play_ui_sfx("ui_confirm")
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
			mat.set_shader_parameter("tension_level", 0.0 if GameManager.run_victory else 0.35)
			_grid_backdrop.material = mat

	add_child(_grid_backdrop)
	move_child(_grid_backdrop, 0)


func _build_options() -> void:
	_options.clear()
	if GameManager.run_victory:
		_options.append({"action": "endless", "label": "进入无尽模式"})
	_options.append({"action": "restart", "label": "重新开始"})
	_options.append({"action": "title", "label": "返回主菜单"})


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_setup_grid_backdrop()
	add_child(UI.make_vignette())

	var center_vbox := VBoxContainer.new()
	center_vbox.set_anchors_preset(Control.PRESET_CENTER)
	center_vbox.offset_left = 0.0
	center_vbox.offset_top = 0.0
	center_vbox.offset_right = 0.0
	center_vbox.offset_bottom = 0.0
	center_vbox.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center_vbox.grow_vertical = Control.GROW_DIRECTION_BOTH
	center_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_vbox.add_theme_constant_override("separation", 12)
	add_child(center_vbox)
	_reveal_nodes.clear()

	var header := UI.make_label(
		"回路闭合" if GameManager.run_victory else "回路中断",
		52,
		Color(0.80, 0.72, 0.46, 1.0) if GameManager.run_victory else Color(0.72, 0.30, 0.28, 1.0),
		8,
		true
	)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_vbox.add_child(header)
	_reveal_nodes.append(header)

	var eng_sub := UI.make_label("VICTORY" if GameManager.run_victory else "RUN TERMINATED", 14, UI.TEXT_FAINT)
	eng_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_vbox.add_child(eng_sub)
	_reveal_nodes.append(eng_sub)

	var sub := UI.make_label(
		"谐振核心已崩解，无尽回廊现已解锁！" if GameManager.run_victory else "电弧过载熄灭，调整构筑再次挑战！",
		14,
		UI.TEXT_DIM
	)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_vbox.add_child(sub)
	_reveal_nodes.append(sub)

	center_vbox.add_child(UI.make_divider(420.0))

	var stats_panel := PanelContainer.new()
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stats_panel.add_theme_stylebox_override("panel", UI.panel_style(UI.PANEL, UI.FRAME_DIM, 1, 16.0))
	center_vbox.add_child(stats_panel)
	_reveal_nodes.append(stats_panel)

	var stats_grid := GridContainer.new()
	stats_grid.columns = 2
	stats_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_grid.add_theme_constant_override("h_separation", 48)
	stats_grid.add_theme_constant_override("v_separation", 8)
	stats_panel.add_child(stats_grid)

	var mode_tag := " (Endless)" if GameManager.is_endless_mode else ""
	var stat_items := [
		"抵达房间: Room %d%s" % [GameManager.current_room_index, mode_tag],
		"存活时长: %s" % UI.fmt_time(GameManager.run_elapsed_sec),
		"总击杀数: %d" % GameManager.run_kills,
		"元素反应: %d 次" % GameManager.run_reactions,
		"闭合回路: %d 次" % GameManager.run_loops,
	]
	for s_txt in stat_items:
		stats_grid.add_child(UI.make_label(s_txt, 15, UI.TEXT))

	var upg_title := UI.make_label("本局强化", 12, UI.TEXT_FAINT)
	upg_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_vbox.add_child(upg_title)

	var upg_flow := HFlowContainer.new()
	upg_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	upg_flow.custom_minimum_size = Vector2(560.0, 0.0)
	upg_flow.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	upg_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	upg_flow.add_theme_constant_override("h_separation", 6)
	upg_flow.add_theme_constant_override("v_separation", 6)
	center_vbox.add_child(upg_flow)
	_reveal_nodes.append(upg_flow)

	var seen: Dictionary = {}
	var has_upg := false
	for upg in GameManager.acquired_upgrade_list:
		if upg == null or seen.has(upg.id):
			continue
		seen[upg.id] = true
		has_upg = true
		var stacks := GameManager.get_upgrade_stacks(upg.id)
		upg_flow.add_child(UI.make_upgrade_chip(upg, stacks, true))
	if not has_upg:
		upg_flow.add_child(UI.make_label("无", 13, UI.TEXT_DIM))

	center_vbox.add_child(UI.make_divider(420.0))

	for opt in _options:
		var btn_panel := PanelContainer.new()
		btn_panel.custom_minimum_size = Vector2(360.0, 44.0)
		btn_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center_vbox.add_child(btn_panel)
		_option_panels.append(btn_panel)
		_reveal_nodes.append(btn_panel)

		var lbl := UI.make_label(str(opt["label"]), 18, UI.TEXT_DIM, 3, true)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		btn_panel.add_child(lbl)
		_option_labels.append(lbl)

	var nav_hint := UI.make_hint_row([["W/S", "选择"], ["Space", "确认"], ["R", "重开"]])
	nav_hint.alignment = BoxContainer.ALIGNMENT_CENTER
	center_vbox.add_child(nav_hint)
	_reveal_nodes.append(nav_hint)


func _play_entry_reveal() -> void:
	if _reveal_nodes.is_empty():
		return
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
	_reveal_tween = create_tween()
	var count := _reveal_nodes.size()
	var stagger_step := 0.28 / float(maxi(1, count - 1)) if count > 1 else 0.0
	for i in range(count):
		var item := _reveal_nodes[i]
		if item == null or not is_instance_valid(item):
			continue
		item.modulate.a = 0.0
		_reveal_tween.parallel().tween_property(item, "modulate:a", 1.0, 0.16).set_delay(float(i) * stagger_step).set_ease(Tween.EASE_OUT)


func _refresh_selection() -> void:
	for i in range(_option_panels.size()):
		var is_sel := (i == selected_idx)
		_option_panels[i].add_theme_stylebox_override("panel", UI.band_style(is_sel))
		_option_labels[i].text = str(_options[i]["label"])
		_option_labels[i].add_theme_font_size_override("font_size", 20 if is_sel else 18)
		_option_labels[i].add_theme_color_override(
			"font_color",
			UI.GOLD if is_sel else UI.TEXT_DIM
		)
