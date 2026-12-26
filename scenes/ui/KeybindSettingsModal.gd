class_name KeybindSettingsModal
extends Control
## 通用按键自定义与震屏设置弹窗：支持全键盘（W/S/A/D、方向键、Enter/Space、Esc）与鼠标双操作，实时生效并持久化保存。

signal closed

const UI := preload("res://scenes/ui/UITheme.gd")
const KeybindConfigScript := preload("res://autoload/KeybindConfig.gd")

const ROW_SHAKE: int = 0
const ROW_ROPE_MODE: int = 1
const KEYBIND_START_ROW: int = 2

var _card: PanelContainer
var _status_label: Label
var _scroll: ScrollContainer
var _shake_row_panel: PanelContainer
var _shake_value_label: Label
var _rope_row_panel: PanelContainer
var _rope_value_label: Label
var _action_rows: Array[Dictionary] = [] # {action, label, row_panel, btn_primary, lbl_primary, btn_secondary, lbl_secondary}
var _reset_btn: PanelContainer
var _reset_lbl: Label
var _close_btn: PanelContainer
var _close_lbl: Label

var _selected_row: int = 0
var _selected_col: int = 0 # 0 = primary/left, 1 = secondary/right
var _capturing: bool = false
var _capture_action: String = ""
var _capture_slot: int = 0
var _capture_armed_frame: int = -1
var _pulse_time: float = 0.0
var _total_rows: int = 0


func _ready() -> void:
	name = "KeybindSettingsModal"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	EventBus.keybinds_changed.connect(_on_external_settings_changed)
	EventBus.screen_shake_scale_changed.connect(_on_external_shake_changed)
	EventBus.rope_mode_changed.connect(_on_external_rope_mode_changed)


func open_modal() -> void:
	_capturing = false
	_capture_action = ""
	_capture_slot = 0
	_selected_row = 0
	_selected_col = 0
	visible = true
	_set_status("点击任意按键槽或按 [Enter] 开始改键 · 副键可按 [Backspace] 清空", UI.TEXT_DIM)
	_refresh_all()
	if _scroll != null:
		_scroll.scroll_vertical = 0


func close_modal() -> void:
	if not visible:
		return
	_capturing = false
	_capture_action = ""
	visible = false
	_play_ui_sfx("ui_move")
	closed.emit()


func is_capturing() -> bool:
	return _capturing


func _process(delta: float) -> void:
	if not visible:
		return
	if _capturing:
		_pulse_time += delta
		_refresh_capture_highlight()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var vp := get_viewport()

	# 1. 改键监听状态：捕获下一次键盘或鼠标按键
	if _capturing:
		if int(Engine.get_process_frames()) == _capture_armed_frame:
			if vp != null:
				vp.set_input_as_handled()
			return
		if event is InputEventKey:
			var kev := event as InputEventKey
			if not kev.pressed or kev.echo:
				if vp != null:
					vp.set_input_as_handled()
				return
			if vp != null:
				vp.set_input_as_handled()
			if kev.keycode == KEY_ESCAPE:
				_cancel_capture("已取消改键")
				return
			if _capture_slot == 1 and (kev.keycode == KEY_BACKSPACE or kev.keycode == KEY_DELETE):
				var clr := GameManager.clear_action_secondary_slot(_capture_action)
				_finish_capture(bool(clr.get("ok", false)), str(clr.get("message", "")))
				return
			var res := GameManager.rebind_action_slot(_capture_action, _capture_slot, kev)
			_finish_capture(bool(res.get("ok", false)), str(res.get("message", "")))
			return
		elif event is InputEventMouseButton:
			var mev := event as InputEventMouseButton
			if not mev.pressed:
				if vp != null:
					vp.set_input_as_handled()
				return
			if vp != null:
				vp.set_input_as_handled()
			var mres := GameManager.rebind_action_slot(_capture_action, _capture_slot, mev)
			_finish_capture(bool(mres.get("ok", false)), str(mres.get("message", "")))
			return
		return

	# 2. 弹窗常规键盘导航（吞掉所有键盘按键避免泄露给底层菜单或暂停热键）
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return
		if key_ev.keycode == KEY_ESCAPE:
			if vp != null:
				vp.set_input_as_handled()
			close_modal()
			return
		if key_ev.is_action_pressed("ui_up") or key_ev.keycode == KEY_W or key_ev.keycode == KEY_UP:
			if vp != null:
				vp.set_input_as_handled()
			_move_row(-1)
			return
		if key_ev.is_action_pressed("ui_down") or key_ev.keycode == KEY_S or key_ev.keycode == KEY_DOWN:
			if vp != null:
				vp.set_input_as_handled()
			_move_row(1)
			return
		if key_ev.is_action_pressed("ui_left") or key_ev.keycode == KEY_A or key_ev.keycode == KEY_LEFT:
			if vp != null:
				vp.set_input_as_handled()
			_handle_horizontal(-1)
			return
		if key_ev.is_action_pressed("ui_right") or key_ev.keycode == KEY_D or key_ev.keycode == KEY_RIGHT:
			if vp != null:
				vp.set_input_as_handled()
			_handle_horizontal(1)
			return
		if key_ev.keycode == KEY_BACKSPACE or key_ev.keycode == KEY_DELETE:
			if _selected_row >= KEYBIND_START_ROW and _selected_row < _footer_row_index() and _selected_col == 1:
				if vp != null:
					vp.set_input_as_handled()
				var entry: Dictionary = _action_rows[_selected_row - KEYBIND_START_ROW]
				var clr := GameManager.clear_action_secondary_slot(str(entry["action"]))
				_set_status(str(clr.get("message", "")), UI.OK if bool(clr.get("ok", false)) else UI.DANGER)
				_play_ui_sfx("ui_move")
				_refresh_all()
				return
		if key_ev.is_action_pressed("ui_confirm") or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER or key_ev.keycode == KEY_SPACE:
			if vp != null:
				vp.set_input_as_handled()
			_activate_current()
			return
		# 拦截其他按键，避免在设置面板打开时误触全局静音/重置等快捷键
		if vp != null:
			vp.set_input_as_handled()


func _footer_row_index() -> int:
	return KEYBIND_START_ROW + _action_rows.size()


func _move_row(delta_row: int) -> void:
	if _total_rows <= 0:
		return
	_selected_row = (_selected_row + delta_row + _total_rows) % _total_rows
	_play_ui_sfx("ui_move")
	_refresh_selection()
	_ensure_selected_visible()


func _handle_horizontal(dir: int) -> void:
	if _selected_row == ROW_SHAKE:
		_step_shake_preset(dir)
		return
	if _selected_row == ROW_ROPE_MODE:
		_toggle_rope_mode()
		return
	_selected_col = 0 if _selected_col == 1 else 1
	_play_ui_sfx("ui_move")
	_refresh_selection()


func _activate_current() -> void:
	if _selected_row == ROW_SHAKE:
		_step_shake_preset(1)
		return
	if _selected_row == ROW_ROPE_MODE:
		_toggle_rope_mode()
		return
	var footer_idx := _footer_row_index()
	if _selected_row == footer_idx:
		if _selected_col == 0:
			GameManager.reset_keybinds_to_defaults()
			GameManager.set_screen_shake_scale(1.0)
			_play_ui_sfx("ui_confirm")
			_set_status("已恢复全部默认按键与标准震屏设置", UI.OK)
			_refresh_all()
		else:
			close_modal()
		return
	var action_idx := _selected_row - KEYBIND_START_ROW
	if action_idx >= 0 and action_idx < _action_rows.size():
		_begin_capture(action_idx, _selected_col)


func _begin_capture(action_idx: int, slot_idx: int) -> void:
	if action_idx < 0 or action_idx >= _action_rows.size():
		return
	var entry: Dictionary = _action_rows[action_idx]
	_selected_row = KEYBIND_START_ROW + action_idx
	_selected_col = clampi(slot_idx, 0, 1)
	_capturing = true
	_capture_action = str(entry["action"])
	_capture_slot = _selected_col
	_capture_armed_frame = int(Engine.get_process_frames())
	_pulse_time = 0.0
	_play_ui_sfx("ui_confirm")
	var slot_txt := "主键" if _capture_slot == 0 else "副键"
	var clear_tip := " · Backspace 清空副键" if _capture_slot == 1 else ""
	_set_status("正在为「%s」设置%s：请按下任意键盘或鼠标键（Esc 取消%s）" % [str(entry["label"]), slot_txt, clear_tip], UI.GOLD_BRIGHT)
	_refresh_all()


func _cancel_capture(msg: String) -> void:
	_capturing = false
	_capture_action = ""
	_play_ui_sfx("ui_move")
	_set_status(msg, UI.TEXT_DIM)
	_refresh_all()


func _finish_capture(ok: bool, msg: String) -> void:
	_capturing = false
	_capture_action = ""
	_play_ui_sfx("ui_confirm" if ok else "ui_move")
	_set_status(msg, UI.OK if ok else UI.DANGER)
	_refresh_all()


func _step_shake_preset(dir: int) -> void:
	var presets := KeybindConfigScript.SHAKE_PRESETS
	var cur_idx := _find_nearest_shake_preset_idx(GameManager.screen_shake_scale)
	var next_idx := (cur_idx + dir + presets.size()) % presets.size()
	var next_val := float(presets[next_idx]["value"])
	GameManager.set_screen_shake_scale(next_val)
	_play_ui_sfx("ui_move")
	_set_status("震屏强度已调整为：%s" % str(presets[next_idx]["label"]), UI.ARC_CYAN)
	_refresh_all()


func _toggle_rope_mode() -> void:
	var next_hold := not GameManager.rope_hold_mode
	GameManager.set_rope_hold_mode(next_hold)
	EventBus.rope_mode_changed.emit(next_hold)
	_play_ui_sfx("ui_move")
	_set_status("雷绳模式已切换为：%s" % ("按住出线 (Hold)" if next_hold else "常驻拖线 (Auto)"), UI.ARC_CYAN)
	_refresh_all()


func _find_nearest_shake_preset_idx(val: float) -> int:
	var presets := KeybindConfigScript.SHAKE_PRESETS
	var best_idx := presets.size() - 1
	var best_diff := INF
	for i in range(presets.size()):
		var diff := absf(float(presets[i]["value"]) - val)
		if diff < best_diff:
			best_diff = diff
			best_idx = i
	return best_idx


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.018, 0.028, 0.88)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	add_child(UI.make_vignette(0.70))

	_card = PanelContainer.new()
	_card.name = "KeybindCard"
	_card.set_anchors_preset(Control.PRESET_CENTER)
	_card.offset_left = -390.0
	_card.offset_top = -304.0
	_card.offset_right = 390.0
	_card.offset_bottom = 304.0
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override("panel", UI.modal_frame_style(UI.GOLD_DIM, 20.0))
	add_child(_card)

	var root_vbox := VBoxContainer.new()
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_theme_constant_override("separation", 8)
	_card.add_child(root_vbox)

	# 标题栏
	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(header_row)

	header_row.add_child(UI.make_label("按键与战斗设置", 24, UI.GOLD_BRIGHT, 5, true))
	var hdr_sp := Control.new()
	hdr_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(hdr_sp)
	header_row.add_child(UI.make_pill_badge("实时生效 · 自动保存", UI.ARC_CYAN, 11))

	_status_label = UI.make_label("", 12, UI.TEXT_DIM, 2)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(0.0, 20.0)
	root_vbox.add_child(_status_label)

	root_vbox.add_child(UI.make_divider(720.0, UI.FRAME))

	# 顶部常用手感选项：震屏强度 + 雷绳模式
	var quick_vbox := VBoxContainer.new()
	quick_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quick_vbox.add_theme_constant_override("separation", 5)
	root_vbox.add_child(quick_vbox)

	_shake_row_panel = _make_toggle_row(
		quick_vbox,
		"屏幕震动强度",
		"调整雷击/爆发时的相机震屏与后坐力幅值",
		ROW_SHAKE,
		func() -> void:
			_selected_row = ROW_SHAKE
			_step_shake_preset(1)
	)
	_shake_value_label = _shake_row_panel.get_meta("value_label") as Label

	_rope_row_panel = _make_toggle_row(
		quick_vbox,
		"雷绳出线模式",
		"按住出线（精准控线）或常驻拖线（免长按）",
		ROW_ROPE_MODE,
		func() -> void:
			_selected_row = ROW_ROPE_MODE
			_toggle_rope_mode()
	)
	_rope_value_label = _rope_row_panel.get_meta("value_label") as Label

	# 列表表头
	var col_hdr := HBoxContainer.new()
	col_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col_hdr.add_theme_constant_override("separation", 8)
	root_vbox.add_child(col_hdr)

	var h_act := UI.make_label("操作项目", 12, UI.GOLD_DIM, 2)
	h_act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_hdr.add_child(h_act)

	var h_pri := UI.make_label("主键", 12, UI.GOLD_DIM, 2)
	h_pri.custom_minimum_size = Vector2(152.0, 0.0)
	h_pri.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col_hdr.add_child(h_pri)

	var h_sec := UI.make_label("副键（可选）", 12, UI.GOLD_DIM, 2)
	h_sec.custom_minimum_size = Vector2(152.0, 0.0)
	h_sec.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col_hdr.add_child(h_sec)

	# 滚动按键区
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(0.0, 300.0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(_scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_vbox.add_theme_constant_override("separation", 4)
	_scroll.add_child(list_vbox)

	_action_rows.clear()
	var last_cat := ""
	var defs := KeybindConfigScript.get_action_defs()
	for idx in range(defs.size()):
		var def: Dictionary = defs[idx]
		var cat := str(def["category"])
		if cat != last_cat:
			last_cat = cat
			var cat_lbl := UI.make_label("◆  %s" % cat, 12, UI.GOLD, 2, true)
			cat_lbl.custom_minimum_size = Vector2(0.0, 20.0)
			list_vbox.add_child(cat_lbl)

		var row_panel := PanelContainer.new()
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_panel.custom_minimum_size = Vector2(0.0, 34.0)
		row_panel.mouse_filter = Control.MOUSE_FILTER_PASS
		list_vbox.add_child(row_panel)

		var hbox := HBoxContainer.new()
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override("separation", 8)
		row_panel.add_child(hbox)

		var act_lbl := UI.make_label(str(def["label"]), 14, UI.TEXT, 2)
		act_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hbox.add_child(act_lbl)

		var pri_pair := _make_slot_button(idx, 0)
		hbox.add_child(pri_pair["panel"] as Control)
		var sec_pair := _make_slot_button(idx, 1)
		hbox.add_child(sec_pair["panel"] as Control)

		_action_rows.append({
			"action": str(def["action"]),
			"label": str(def["label"]),
			"row_panel": row_panel,
			"btn_primary": pri_pair["panel"],
			"lbl_primary": pri_pair["label"],
			"btn_secondary": sec_pair["panel"],
			"lbl_secondary": sec_pair["label"],
		})

	_total_rows = KEYBIND_START_ROW + _action_rows.size() + 1

	root_vbox.add_child(UI.make_divider(720.0, UI.FRAME_DIM))

	# 底部按钮行（恢复默认 / 关闭返回）
	var footer_row := HBoxContainer.new()
	footer_row.alignment = BoxContainer.ALIGNMENT_CENTER
	footer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_row.add_theme_constant_override("separation", 18)
	root_vbox.add_child(footer_row)

	var reset_pair := _make_footer_button("恢复默认按键", 0)
	_reset_btn = reset_pair["panel"] as PanelContainer
	_reset_lbl = reset_pair["label"] as Label
	footer_row.add_child(_reset_btn)

	var close_pair := _make_footer_button("保存并返回 [Esc]", 1)
	_close_btn = close_pair["panel"] as PanelContainer
	_close_lbl = close_pair["label"] as Label
	footer_row.add_child(_close_btn)

	var hints := UI.make_hint_row([
		["W/S", "切换项"],
		["A/D", "主副键/调档"],
		["Enter/点击", "改键"],
		["Esc", "返回"],
	], 11)
	hints.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(hints)

	_refresh_all()


func _make_toggle_row(
	parent: VBoxContainer,
	title: String,
	desc: String,
	row_idx: int,
	on_click: Callable
) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0.0, 38.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.mouse_entered.connect(func() -> void:
		if not _capturing and _selected_row != row_idx:
			_selected_row = row_idx
			_play_ui_sfx("ui_move")
			_refresh_selection()
	)
	panel.gui_input.connect(func(ev: InputEvent) -> void:
		if _capturing:
			return
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			on_click.call()
	)
	parent.add_child(panel)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 10)
	panel.add_child(hbox)

	var lbl_box := HBoxContainer.new()
	lbl_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_box.add_theme_constant_override("separation", 8)
	hbox.add_child(lbl_box)

	var t_lbl := UI.make_label(title, 14, UI.GOLD_BRIGHT, 2, true)
	t_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_box.add_child(t_lbl)

	var d_lbl := UI.make_label(desc, 11, UI.TEXT_FAINT)
	d_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_box.add_child(d_lbl)

	var val_lbl := UI.make_label("", 13, UI.ARC_CYAN, 2, true)
	val_lbl.custom_minimum_size = Vector2(180.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hbox.add_child(val_lbl)
	panel.set_meta("value_label", val_lbl)
	return panel


func _make_slot_button(action_idx: int, slot_idx: int) -> Dictionary:
	var btn := PanelContainer.new()
	btn.custom_minimum_size = Vector2(146.0, 28.0)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(func() -> void:
		if not _capturing:
			var target_r := KEYBIND_START_ROW + action_idx
			if _selected_row != target_r or _selected_col != slot_idx:
				_selected_row = target_r
				_selected_col = slot_idx
				_play_ui_sfx("ui_move")
				_refresh_selection()
	)
	btn.gui_input.connect(func(ev: InputEvent) -> void:
		if _capturing:
			return
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_begin_capture(action_idx, slot_idx)
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT and slot_idx == 1:
				var entry: Dictionary = _action_rows[action_idx]
				var clr := GameManager.clear_action_secondary_slot(str(entry["action"]))
				_set_status(str(clr.get("message", "")), UI.OK if bool(clr.get("ok", false)) else UI.DANGER)
				_play_ui_sfx("ui_move")
				_refresh_all()
	)
	var lbl := UI.make_label("—", 12, UI.TEXT, 2)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.add_child(lbl)
	return {"panel": btn, "label": lbl}


func _make_footer_button(text: String, col_idx: int) -> Dictionary:
	var btn := PanelContainer.new()
	btn.custom_minimum_size = Vector2(220.0, 38.0)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(func() -> void:
		if not _capturing:
			var f_row := _footer_row_index()
			if _selected_row != f_row or _selected_col != col_idx:
				_selected_row = f_row
				_selected_col = col_idx
				_play_ui_sfx("ui_move")
				_refresh_selection()
	)
	btn.gui_input.connect(func(ev: InputEvent) -> void:
		if _capturing:
			return
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_selected_row = _footer_row_index()
			_selected_col = col_idx
			_activate_current()
	)
	var lbl := UI.make_label(text, 15, UI.TEXT_DIM, 3, true)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.add_child(lbl)
	return {"panel": btn, "label": lbl}


func _set_status(text: String, color: Color) -> void:
	if _status_label == null:
		return
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", color)


func _refresh_all() -> void:
	if _shake_value_label != null:
		var preset_idx := _find_nearest_shake_preset_idx(GameManager.screen_shake_scale)
		var preset_lbl := str(KeybindConfigScript.SHAKE_PRESETS[preset_idx]["label"])
		_shake_value_label.text = "‹  %s  ›" % preset_lbl
	if _rope_value_label != null:
		_rope_value_label.text = "‹  %s  ›" % ("按住出线" if GameManager.rope_hold_mode else "常驻拖线")

	for entry in _action_rows:
		var act := str(entry["action"])
		var ev0 := KeybindConfigScript.get_slot_event(act, 0)
		var ev1 := KeybindConfigScript.get_slot_event(act, 1)
		var lbl0 := entry["lbl_primary"] as Label
		var lbl1 := entry["lbl_secondary"] as Label
		if _capturing and _capture_action == act and _capture_slot == 0:
			lbl0.text = "按下新按键..."
		else:
			lbl0.text = KeybindConfigScript.format_event_label(ev0, false) if ev0 != null else "未绑定"
		if _capturing and _capture_action == act and _capture_slot == 1:
			lbl1.text = "按下新按键..."
		else:
			lbl1.text = KeybindConfigScript.format_event_label(ev1, false) if ev1 != null else "—"

	_refresh_selection()


func _refresh_selection() -> void:
	if _shake_row_panel != null:
		_shake_row_panel.add_theme_stylebox_override("panel", UI.band_style(_selected_row == ROW_SHAKE, UI.ARC_CYAN))
	if _rope_row_panel != null:
		_rope_row_panel.add_theme_stylebox_override("panel", UI.band_style(_selected_row == ROW_ROPE_MODE, UI.ARC_CYAN))

	for i in range(_action_rows.size()):
		var r_idx := KEYBIND_START_ROW + i
		var entry: Dictionary = _action_rows[i]
		var is_row_sel := (_selected_row == r_idx)
		var row_panel := entry["row_panel"] as PanelContainer
		var row_sb := StyleBoxFlat.new()
		row_sb.bg_color = Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.10) if is_row_sel else Color(0.085, 0.075, 0.098, 0.55)
		row_sb.border_color = UI.GOLD_DIM if is_row_sel else Color(UI.FRAME_DIM.r, UI.FRAME_DIM.g, UI.FRAME_DIM.b, 0.45)
		row_sb.border_width_left = 3 if is_row_sel else 1
		row_sb.border_width_top = 1
		row_sb.border_width_right = 1
		row_sb.border_width_bottom = 1
		row_sb.set_corner_radius_all(3)
		row_sb.content_margin_left = 10.0
		row_sb.content_margin_right = 8.0
		row_sb.content_margin_top = 3.0
		row_sb.content_margin_bottom = 3.0
		row_panel.add_theme_stylebox_override("panel", row_sb)

		var act := str(entry["action"])
		_style_slot_button(
			entry["btn_primary"] as PanelContainer,
			entry["lbl_primary"] as Label,
			is_row_sel and _selected_col == 0,
			_capturing and _capture_action == act and _capture_slot == 0
		)
		_style_slot_button(
			entry["btn_secondary"] as PanelContainer,
			entry["lbl_secondary"] as Label,
			is_row_sel and _selected_col == 1,
			_capturing and _capture_action == act and _capture_slot == 1
		)

	var f_row := _footer_row_index()
	if _reset_btn != null and _reset_lbl != null:
		var sel_reset := (_selected_row == f_row and _selected_col == 0)
		_reset_btn.add_theme_stylebox_override("panel", UI.band_style(sel_reset, UI.DANGER.lerp(UI.GOLD, 0.45)))
		_reset_lbl.add_theme_color_override("font_color", UI.GOLD_BRIGHT if sel_reset else UI.TEXT_DIM)
	if _close_btn != null and _close_lbl != null:
		var sel_close := (_selected_row == f_row and _selected_col == 1)
		_close_btn.add_theme_stylebox_override("panel", UI.band_style(sel_close, UI.GOLD))
		_close_lbl.add_theme_color_override("font_color", UI.GOLD_BRIGHT if sel_close else UI.TEXT_DIM)


func _style_slot_button(btn: PanelContainer, lbl: Label, is_sel: bool, is_cap: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	if is_cap:
		var pulse := 0.55 + 0.45 * sin(_pulse_time * 8.0)
		sb.bg_color = Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.24 + 0.14 * pulse)
		sb.border_color = UI.GOLD_BRIGHT
		sb.set_border_width_all(2)
		lbl.add_theme_color_override("font_color", UI.GOLD_BRIGHT)
	elif is_sel:
		sb.bg_color = Color(UI.ARC_CYAN.r, UI.ARC_CYAN.g, UI.ARC_CYAN.b, 0.18)
		sb.border_color = UI.GOLD_BRIGHT
		sb.set_border_width_all(2)
		lbl.add_theme_color_override("font_color", UI.GOLD_BRIGHT)
	else:
		sb.bg_color = Color(0.14, 0.125, 0.155, 0.92)
		sb.border_color = UI.FRAME
		sb.set_border_width_all(1)
		lbl.add_theme_color_override("font_color", UI.TEXT if lbl.text != "—" else UI.TEXT_FAINT)
	btn.add_theme_stylebox_override("panel", sb)


func _refresh_capture_highlight() -> void:
	for entry in _action_rows:
		if str(entry["action"]) != _capture_action:
			continue
		if _capture_slot == 0:
			_style_slot_button(entry["btn_primary"] as PanelContainer, entry["lbl_primary"] as Label, true, true)
		else:
			_style_slot_button(entry["btn_secondary"] as PanelContainer, entry["lbl_secondary"] as Label, true, true)
		break


func _ensure_selected_visible() -> void:
	if _scroll == null or _selected_row < KEYBIND_START_ROW or _selected_row >= _footer_row_index():
		return
	var idx := _selected_row - KEYBIND_START_ROW
	if idx < 0 or idx >= _action_rows.size():
		return
	var row_panel := _action_rows[idx]["row_panel"] as Control
	if row_panel == null:
		return
	var row_top := row_panel.position.y
	var row_bottom := row_top + row_panel.size.y
	var view_top := float(_scroll.scroll_vertical)
	var view_bottom := view_top + _scroll.size.y
	if row_top < view_top:
		_scroll.scroll_vertical = int(maxf(0.0, row_top - 12.0))
	elif row_bottom > view_bottom and _scroll.size.y > 0.0:
		_scroll.scroll_vertical = int(maxf(0.0, row_bottom - _scroll.size.y + 12.0))


func _on_external_settings_changed() -> void:
	if visible:
		_refresh_all()


func _on_external_shake_changed(_scale: float) -> void:
	if visible:
		_refresh_all()


func _on_external_rope_mode_changed(_hold: bool) -> void:
	if visible:
		_refresh_all()


func _play_ui_sfx(sfx_id: String) -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var am := tree.root.get_node_or_null("AudioManager")
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", sfx_id)
