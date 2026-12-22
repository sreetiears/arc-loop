extends Control
## 通关胜利 / 战败结算界面：定制胜利/战败纹章、均衡 3×2 战报卡片与构筑展示，100% 全键盘操作 + 鼠标悬停/点击。

const GRID_SHADER_PATH: String = "res://shaders/grid_bg.gdshader"
const UI := preload("res://scenes/ui/UITheme.gd")


class ResultAtmosphere extends Control:
	var is_victory: bool = true
	var anim_time: float = 0.0
	var _embers: Array[Dictionary] = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		for i in range(18):
			_embers.append({
				"fx": fmod(0.07 + float(i) * 0.191, 0.90),
				"fy": fmod(0.10 + float(i) * 0.213, 0.88),
				"vy": -0.018 - fmod(float(i) * 0.005, 0.018),
				"sz": 1.6 + fmod(float(i) * 0.37, 2.0),
				"phase": float(i) * 1.13,
			})

	func step(delta: float) -> void:
		anim_time += delta
		for e in _embers:
			var fy := float(e["fy"]) + float(e["vy"]) * delta
			if fy < -0.05:
				fy = 1.05
			e["fy"] = fy
		queue_redraw()

	func _draw() -> void:
		var sz := size
		if sz.x < 10.0 or sz.y < 10.0:
			return
		var col_base := UI.GOLD_BRIGHT if is_victory else UI.DANGER
		for e in _embers:
			var px := (float(e["fx"]) + sin(anim_time * 0.65 + float(e["phase"])) * 0.018) * sz.x
			var py := float(e["fy"]) * sz.y
			var r := float(e["sz"])
			var pulse := 0.50 + 0.50 * sin(anim_time * 2.1 + float(e["phase"]))
			draw_circle(Vector2(px, py), r + 0.9, Color(0.04, 0.03, 0.05, 0.18 * pulse))
			draw_circle(Vector2(px, py), r, Color(col_base.r, col_base.g, col_base.b, 0.22 * pulse))


class ResultCrest extends Control:
	var is_victory: bool = true
	var anim_time: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(96.0, 62.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func step(delta: float) -> void:
		anim_time += delta
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var ink := UI.INK
		if is_victory:
			var gold := UI.GOLD_BRIGHT
			var pulse := 1.0 + sin(anim_time * 2.4) * 0.04
			draw_circle(c, 26.0 * pulse, Color(gold.r, gold.g, gold.b, 0.12))
			draw_arc(c, 24.0, 0.0, TAU, 36, ink, 4.6, true)
			draw_arc(c, 24.0, 0.0, TAU, 36, gold, 2.2, true)
			# 旋转外饰 4 节点
			for i in range(4):
				var a := anim_time * 0.45 + float(i) * (PI * 0.5)
				var p := c + Vector2.from_angle(a) * 24.0
				draw_circle(p, 3.6, ink)
				draw_circle(p, 2.4, UI.ARC_CYAN if i % 2 == 0 else gold)
			# 闭合闪电印
			var bolt := PackedVector2Array([
				c + Vector2(3.0, -13.0), c + Vector2(-6.0, 1.0), c + Vector2(1.0, 1.0),
				c + Vector2(-3.0, 13.0), c + Vector2(6.0, -1.0), c + Vector2(-1.0, -1.0),
			])
			draw_colored_polygon(bolt, gold)
			draw_polyline(PackedVector2Array([bolt[0], bolt[1], bolt[2], bolt[3], bolt[4], bolt[5], bolt[0]]), ink, 1.5, true)
		else:
			var red := UI.DANGER
			# 断裂的暗红回路环
			draw_arc(c, 23.0, 0.35, PI - 0.30, 18, ink, 4.6, true)
			draw_arc(c, 23.0, 0.35, PI - 0.30, 18, red, 2.2, true)
			draw_arc(c, 23.0, PI + 0.35, TAU - 0.30, 18, ink, 4.6, true)
			draw_arc(c, 23.0, PI + 0.35, TAU - 0.30, 18, red.darkened(0.15), 2.2, true)
			# 中心断弧裂痕
			draw_line(c + Vector2(-10.0, -10.0), c + Vector2(10.0, 10.0), ink, 4.8, true)
			draw_line(c + Vector2(-10.0, -10.0), c + Vector2(10.0, 10.0), red, 2.2, true)
			draw_line(c + Vector2(10.0, -10.0), c + Vector2(-10.0, 10.0), ink, 4.8, true)
			draw_line(c + Vector2(10.0, -10.0), c + Vector2(-10.0, 10.0), red, 2.2, true)


var selected_idx: int = 0
var _options: Array[Dictionary] = []
var _option_panels: Array[PanelContainer] = []
var _option_labels: Array[Label] = []
var _grid_backdrop: ColorRect = null
var _atmosphere: ResultAtmosphere = null
var _crest: ResultCrest = null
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


func _process(delta: float) -> void:
	if _atmosphere != null and is_instance_valid(_atmosphere):
		_atmosphere.step(delta)
	if _crest != null and is_instance_valid(_crest):
		_crest.step(delta)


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
	_grid_backdrop.color = Color(0.06, 0.055, 0.075, 1.0)

	if ResourceLoader.exists(GRID_SHADER_PATH):
		var shader := ResourceLoader.load(GRID_SHADER_PATH) as Shader
		if shader != null:
			var mat := ShaderMaterial.new()
			mat.shader = shader
			var bg := Color(0.128, 0.118, 0.142, 1.0) if GameManager.run_victory else Color(0.142, 0.102, 0.112, 1.0)
			mat.set_shader_parameter("bg_color", bg)
			mat.set_shader_parameter("pulse_uv", Vector2(0.5, 0.5))
			mat.set_shader_parameter("pulse_strength", 0.0)
			mat.set_shader_parameter("tension_level", 0.0 if GameManager.run_victory else 0.42)
			_grid_backdrop.material = mat

	add_child(_grid_backdrop)
	move_child(_grid_backdrop, 0)


func _build_options() -> void:
	_options.clear()
	if GameManager.run_victory:
		_options.append({"action": "endless", "label": "进入无尽模式"})
	_options.append({"action": "restart", "label": "重新开始"})
	_options.append({"action": "title", "label": "返回主菜单"})


func _compute_run_grade() -> String:
	var score := GameManager.run_kills + GameManager.run_reactions * 2 + GameManager.run_loops * 3
	if GameManager.run_victory:
		if score >= 140:
			return "S+"
		if score >= 95:
			return "S"
		return "A"
	if GameManager.current_room_index >= 4 or score >= 80:
		return "A"
	if GameManager.current_room_index >= 2 or score >= 35:
		return "B"
	return "C"


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_setup_grid_backdrop()
	add_child(UI.make_vignette(0.48))

	_atmosphere = ResultAtmosphere.new()
	_atmosphere.is_victory = GameManager.run_victory
	_atmosphere.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_atmosphere)

	var accent_main := UI.GOLD_BRIGHT if GameManager.run_victory else UI.DANGER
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
	center_vbox.add_theme_constant_override("separation", 10)
	add_child(center_vbox)
	_reveal_nodes.clear()

	_crest = ResultCrest.new()
	_crest.is_victory = GameManager.run_victory
	_crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center_vbox.add_child(_crest)
	_reveal_nodes.append(_crest)

	var header := UI.make_label(
		"回路闭合" if GameManager.run_victory else "回路中断",
		52,
		accent_main,
		8,
		true
	)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_vbox.add_child(header)
	_reveal_nodes.append(header)

	var eng_row := HBoxContainer.new()
	eng_row.alignment = BoxContainer.ALIGNMENT_CENTER
	eng_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eng_row.add_theme_constant_override("separation", 10)
	center_vbox.add_child(eng_row)
	_reveal_nodes.append(eng_row)

	eng_row.add_child(UI.make_label("VICTORY" if GameManager.run_victory else "RUN TERMINATED", 13, UI.TEXT_FAINT, 2))
	eng_row.add_child(UI.make_pill_badge("战局评级 " + _compute_run_grade(), accent_main, 11))

	var sub := UI.make_label(
		"谐振核心已崩解，无尽回廊现已解锁！" if GameManager.run_victory else "电弧过载熄灭，调整构筑再次挑战！",
		14,
		UI.TEXT_DIM,
		2
	)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_vbox.add_child(sub)
	_reveal_nodes.append(sub)

	center_vbox.add_child(UI.make_divider(520.0, UI.GOLD_DIM if GameManager.run_victory else UI.FRAME))

	# 均衡 3×2 KPI 战报卡片网格（彻底消除 5 项 2 列留白）
	var stats_panel := PanelContainer.new()
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stats_panel.add_theme_stylebox_override("panel", UI.modal_frame_style(UI.FRAME, 16.0))
	center_vbox.add_child(stats_panel)
	_reveal_nodes.append(stats_panel)

	var stats_grid := GridContainer.new()
	stats_grid.columns = 3
	stats_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_grid.add_theme_constant_override("h_separation", 14)
	stats_grid.add_theme_constant_override("v_separation", 10)
	stats_panel.add_child(stats_grid)

	var mode_tag := " (Endless)" if GameManager.is_endless_mode else ""
	var total_upg_stacks := GameManager.acquired_upgrade_list.size()
	var stat_defs := [
		["抵达房间: Room %d%s" % [GameManager.current_room_index, mode_tag], UI.GOLD],
		["存活时长: %s" % UI.fmt_time(GameManager.run_elapsed_sec), UI.TEXT_DIM],
		["总击杀数: %d" % GameManager.run_kills, UI.DANGER],
		["元素反应: %d 次" % GameManager.run_reactions, UI.ARC_CYAN],
		["闭合回路: %d 次" % GameManager.run_loops, UI.ARC_VIOLET],
		["强化词条: %d 项" % total_upg_stacks, UI.OK],
	]
	for sdef in stat_defs:
		var tile := PanelContainer.new()
		tile.custom_minimum_size = Vector2(182.0, 40.0)
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tcol: Color = sdef[1]
		var tsb := StyleBoxFlat.new()
		tsb.bg_color = Color(0.095, 0.085, 0.112, 0.92)
		tsb.border_color = Color(tcol.r, tcol.g, tcol.b, 0.65)
		tsb.set_border_width_all(1)
		tsb.border_width_left = 3
		tsb.set_corner_radius_all(3)
		tsb.content_margin_left = 10.0
		tsb.content_margin_right = 10.0
		tsb.content_margin_top = 6.0
		tsb.content_margin_bottom = 6.0
		tile.add_theme_stylebox_override("panel", tsb)
		var slbl := UI.make_label(str(sdef[0]), 14, UI.TEXT, 2)
		slbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tile.add_child(slbl)
		stats_grid.add_child(tile)

	var upg_title := UI.make_label("本局强化", 12, UI.TEXT_FAINT, 2)
	upg_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_vbox.add_child(upg_title)

	var upg_flow := HFlowContainer.new()
	upg_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	upg_flow.custom_minimum_size = Vector2(580.0, 0.0)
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

	center_vbox.add_child(UI.make_divider(520.0, UI.FRAME_DIM))

	_option_panels.clear()
	_option_labels.clear()
	for i in range(_options.size()):
		var opt := _options[i]
		var btn_panel := PanelContainer.new()
		btn_panel.custom_minimum_size = Vector2(380.0, 44.0)
		btn_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		btn_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var opt_idx := i
		btn_panel.mouse_entered.connect(func() -> void:
			_on_option_hovered(opt_idx)
		)
		btn_panel.gui_input.connect(func(ev: InputEvent) -> void:
			_on_option_gui_input(ev, opt_idx)
		)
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


func _on_option_hovered(idx: int) -> void:
	if idx < 0 or idx >= _option_panels.size() or idx == selected_idx:
		return
	selected_idx = idx
	_play_ui_sfx("ui_move")
	_refresh_selection()


func _on_option_gui_input(event: InputEvent, idx: int) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			selected_idx = idx
			_refresh_selection()
			confirm_current()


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
	var sel_accent := UI.GOLD if GameManager.run_victory else UI.DANGER.lerp(UI.GOLD, 0.55)
	for i in range(_option_panels.size()):
		var is_sel := (i == selected_idx)
		if is_sel:
			_option_panels[i].add_theme_stylebox_override("panel", UI.band_style(true, sel_accent))
		else:
			var idle_sb := StyleBoxFlat.new()
			idle_sb.bg_color = Color(0.085, 0.075, 0.104, 0.76)
			idle_sb.border_color = Color(UI.FRAME_DIM.r, UI.FRAME_DIM.g, UI.FRAME_DIM.b, 0.75)
			idle_sb.set_border_width_all(1)
			idle_sb.set_corner_radius_all(3)
			idle_sb.content_margin_left = 18.0
			idle_sb.content_margin_right = 18.0
			idle_sb.content_margin_top = 8.0
			idle_sb.content_margin_bottom = 8.0
			_option_panels[i].add_theme_stylebox_override("panel", idle_sb)
		var base_txt := str(_options[i]["label"])
		_option_labels[i].text = ("▸  " + base_txt + "  ◂") if is_sel else base_txt
		_option_labels[i].add_theme_font_size_override("font_size", 20 if is_sel else 18)
		_option_labels[i].add_theme_color_override(
			"font_color",
			UI.GOLD_BRIGHT if is_sel else UI.TEXT
		)
