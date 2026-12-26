class_name KeybindSettingsModal
extends Control
## 统一设置弹窗（常规 / 音频 / 按键 三标签页）：CenterContainer 全分辨率严格居中，支持全键盘与鼠标双操作，实时生效并持久化保存。

signal closed

const UI := preload("res://scenes/ui/UITheme.gd")
const KeybindConfigScript := preload("res://autoload/KeybindConfig.gd")

enum TabId {
	GAMEPLAY = 0,
	AUDIO = 1,
	CONTROLS = 2,
}

const TAB_TITLES: Array[String] = ["常规", "音频", "按键"]
const CARD_SIZE: Vector2 = Vector2(780.0, 560.0)

var _center_wrap: CenterContainer
var _card: PanelContainer
var _status_label: Label

var _tab_buttons: Array[PanelContainer] = []
var _tab_labels: Array[Label] = []
var _tab_pages: Array[Control] = []

# Tab 0: 常规
var _gameplay_rows: Array[Dictionary] = [] # {panel, value_label}

# Tab 1: 音频
var _audio_rows: Array[Dictionary] = [] # {panel, value_label, bar_fill?}
var _volume_bar_fill: ColorRect = null

# Tab 2: 按键
var _controls_scroll: ScrollContainer
var _action_rows: Array[Dictionary] = [] # {action, label, row_panel, btn_primary, lbl_primary, btn_secondary, lbl_secondary}

# 底部操作栏
var _reset_btn: PanelContainer
var _reset_lbl: Label
var _close_btn: PanelContainer
var _close_lbl: Label

var _active_tab: int = TabId.GAMEPLAY
var _selected_row: int = 0
var _selected_col: int = 0
var _capturing: bool = false
var _capture_action: String = ""
var _capture_slot: int = 0
var _capture_armed_frame: int = -1
var _pulse_time: float = 0.0


func _ready() -> void:
	name = "KeybindSettingsModal"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_fullscreen_layout()
	visible = false
	_build_ui()
	EventBus.keybinds_changed.connect(_on_external_settings_changed)
	EventBus.screen_shake_scale_changed.connect(_on_external_float_changed)
	EventBus.cinematic_zoom_changed.connect(_on_external_bool_changed)
	EventBus.rope_mode_changed.connect(_on_external_bool_changed)
	EventBus.hud_compact_changed.connect(_on_external_bool_changed)
	EventBus.audio_mute_changed.connect(_on_external_bool_changed)
	EventBus.master_volume_changed.connect(_on_external_float_changed)


func _ensure_fullscreen_layout() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0


func open_modal(initial_tab: int = TabId.GAMEPLAY) -> void:
	_ensure_fullscreen_layout()
	_capturing = false
	_capture_action = ""
	_capture_slot = 0
	_active_tab = clampi(initial_tab, TabId.GAMEPLAY, TabId.CONTROLS)
	_selected_row = 0
	_selected_col = 0
	visible = true
	_apply_default_status_for_tab()
	_refresh_all()
	if _controls_scroll != null:
		_controls_scroll.scroll_vertical = 0


func close_modal() -> void:
	if not visible:
		return
	_capturing = false
	_capture_action = ""
	visible = false
	_play_ui_sfx("ui_move")
	closed.emit()


func set_active_tab(tab_idx: int) -> void:
	var clamped := clampi(tab_idx, TabId.GAMEPLAY, TabId.CONTROLS)
	if _capturing:
		_capturing = false
		_capture_action = ""
	if _active_tab != clamped:
		_active_tab = clamped
		_selected_row = 0
		_selected_col = 0
		_play_ui_sfx("ui_move")
		_apply_default_status_for_tab()
		if _controls_scroll != null:
			_controls_scroll.scroll_vertical = 0
	_refresh_all()


func get_active_tab() -> int:
	return _active_tab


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

	# 1. 按键捕获模式：监听下一次键盘或鼠标按键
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

	# 2. 弹窗常规键盘导航
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return
		if vp != null:
			vp.set_input_as_handled()

		if key_ev.keycode == KEY_ESCAPE:
			close_modal()
			return
		if key_ev.keycode == KEY_Q:
			set_active_tab((_active_tab - 1 + TAB_TITLES.size()) % TAB_TITLES.size())
			return
		if key_ev.keycode == KEY_E or key_ev.keycode == KEY_TAB:
			set_active_tab((_active_tab + 1) % TAB_TITLES.size())
			return
		if key_ev.keycode == KEY_1:
			set_active_tab(TabId.GAMEPLAY)
			return
		if key_ev.keycode == KEY_2:
			set_active_tab(TabId.AUDIO)
			return
		if key_ev.keycode == KEY_3:
			set_active_tab(TabId.CONTROLS)
			return
		if key_ev.is_action_pressed("ui_up") or key_ev.keycode == KEY_W or key_ev.keycode == KEY_UP:
			_move_row(-1)
			return
		if key_ev.is_action_pressed("ui_down") or key_ev.keycode == KEY_S or key_ev.keycode == KEY_DOWN:
			_move_row(1)
			return
		if key_ev.is_action_pressed("ui_left") or key_ev.keycode == KEY_A or key_ev.keycode == KEY_LEFT:
			_handle_horizontal(-1)
			return
		if key_ev.is_action_pressed("ui_right") or key_ev.keycode == KEY_D or key_ev.keycode == KEY_RIGHT:
			_handle_horizontal(1)
			return
		if (key_ev.keycode == KEY_BACKSPACE or key_ev.keycode == KEY_DELETE) and _active_tab == TabId.CONTROLS:
			if _selected_row >= 0 and _selected_row < _action_rows.size() and _selected_col == 1:
				var entry: Dictionary = _action_rows[_selected_row]
				var clr := GameManager.clear_action_secondary_slot(str(entry["action"]))
				_set_status(str(clr.get("message", "")), UI.OK if bool(clr.get("ok", false)) else UI.DANGER)
				_play_ui_sfx("ui_move")
				_refresh_all()
			return
		if key_ev.is_action_pressed("ui_confirm") or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER or key_ev.keycode == KEY_SPACE:
			_activate_current()
			return


func _content_row_count() -> int:
	match _active_tab:
		TabId.GAMEPLAY:
			return _gameplay_rows.size()
		TabId.AUDIO:
			return _audio_rows.size()
		TabId.CONTROLS:
			return _action_rows.size()
	return 0


func _footer_row_index() -> int:
	return _content_row_count()


func _move_row(delta_row: int) -> void:
	var total := _content_row_count() + 1
	if total <= 0:
		return
	_selected_row = (_selected_row + delta_row + total) % total
	_play_ui_sfx("ui_move")
	_refresh_selection()
	_ensure_selected_visible()


func _handle_horizontal(dir: int) -> void:
	if _selected_row == _footer_row_index():
		_selected_col = 0 if _selected_col == 1 else 1
		_play_ui_sfx("ui_move")
		_refresh_selection()
		return

	match _active_tab:
		TabId.GAMEPLAY:
			match _selected_row:
				0:
					_step_shake_preset(dir)
				1:
					_toggle_cinematic_zoom()
				2:
					_toggle_rope_mode()
				3:
					_toggle_hud_compact()
		TabId.AUDIO:
			match _selected_row:
				0:
					_toggle_mute()
				1:
					_step_master_volume(dir)
		TabId.CONTROLS:
			_selected_col = 0 if _selected_col == 1 else 1
			_play_ui_sfx("ui_move")
			_refresh_selection()


func _activate_current() -> void:
	if _selected_row == _footer_row_index():
		if _selected_col == 0:
			_reset_current_tab_defaults()
		else:
			close_modal()
		return

	match _active_tab:
		TabId.GAMEPLAY:
			match _selected_row:
				0:
					_step_shake_preset(1)
				1:
					_toggle_cinematic_zoom()
				2:
					_toggle_rope_mode()
				3:
					_toggle_hud_compact()
		TabId.AUDIO:
			match _selected_row:
				0:
					_toggle_mute()
				1:
					_step_master_volume(1)
		TabId.CONTROLS:
			if _selected_row >= 0 and _selected_row < _action_rows.size():
				_begin_capture(_selected_row, _selected_col)


func _reset_current_tab_defaults() -> void:
	match _active_tab:
		TabId.GAMEPLAY:
			GameManager.reset_gameplay_settings_to_defaults()
			_set_status("已恢复常规设置默认值", UI.OK)
		TabId.AUDIO:
			GameManager.reset_audio_settings_to_defaults()
			_set_status("已恢复音频设置默认值（开启 · 100%）", UI.OK)
		TabId.CONTROLS:
			GameManager.reset_keybinds_to_defaults()
			_set_status("已恢复全部默认按键绑定", UI.OK)
	_play_ui_sfx("ui_confirm")
	_refresh_all()


func _begin_capture(action_idx: int, slot_idx: int) -> void:
	if action_idx < 0 or action_idx >= _action_rows.size():
		return
	var entry: Dictionary = _action_rows[action_idx]
	_selected_row = action_idx
	_selected_col = clampi(slot_idx, 0, 1)
	_capturing = true
	_capture_action = str(entry["action"])
	_capture_slot = _selected_col
	_capture_armed_frame = int(Engine.get_process_frames())
	_pulse_time = 0.0
	_play_ui_sfx("ui_confirm")
	var slot_txt := "主键" if _capture_slot == 0 else "副键"
	var clear_tip := " · Backspace 清空" if _capture_slot == 1 else ""
	_set_status("正在设置「%s」%s：请按下任意键盘或鼠标键（Esc 取消%s）" % [str(entry["label"]), slot_txt, clear_tip], UI.GOLD_BRIGHT)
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
	GameManager.set_screen_shake_scale(float(presets[next_idx]["value"]))
	_play_ui_sfx("ui_move")
	_set_status("屏幕震动强度：%s" % str(presets[next_idx]["label"]), UI.ARC_CYAN)
	_refresh_all()


func _toggle_cinematic_zoom() -> void:
	var next_enabled := not GameManager.cinematic_zoom_enabled
	GameManager.set_cinematic_zoom_enabled(next_enabled)
	_play_ui_sfx("ui_move")
	_set_status("爆发镜头拉近：%s" % ("开启（轻幅推进）" if next_enabled else "关闭（锁定视野）"), UI.ARC_CYAN)
	_refresh_all()


func _toggle_rope_mode() -> void:
	var next_hold := not GameManager.rope_hold_mode
	GameManager.set_rope_hold_mode(next_hold)
	EventBus.rope_mode_changed.emit(next_hold)
	_play_ui_sfx("ui_move")
	_set_status("雷绳模式：%s" % ("按住出线 (Hold)" if next_hold else "常驻拖线 (Auto)"), UI.ARC_CYAN)
	_refresh_all()


func _toggle_hud_compact() -> void:
	var next_compact := not GameManager.hud_compact_mode
	GameManager.set_hud_compact_mode(next_compact)
	_play_ui_sfx("ui_move")
	_set_status("战斗 HUD 提示：%s" % ("精简界面" if next_compact else "完整键帽"), UI.ARC_CYAN)
	_refresh_all()


func _toggle_mute() -> void:
	var next_muted := not _get_audio_muted()
	GameManager.set_audio_muted_pref(next_muted)
	if not next_muted:
		_play_ui_sfx("ui_confirm")
	_set_status("全局声音：%s" % ("已静音" if next_muted else "已开启"), UI.DANGER if next_muted else UI.OK)
	_refresh_all()


func _step_master_volume(dir: int) -> void:
	var cur_pct := int(round(_get_master_volume() * 100.0))
	var next_pct := clampi(int(round(float(cur_pct) / 10.0)) * 10 + dir * 10, 0, 100)
	if next_pct == cur_pct:
		next_pct = clampi(cur_pct + dir * 10, 0, 100)
	GameManager.set_master_volume_pref(float(next_pct) / 100.0)
	if _get_audio_muted() and next_pct > 0:
		GameManager.set_audio_muted_pref(false)
	_play_ui_sfx("ui_move")
	_set_status("主音量已调整至 %d%%" % next_pct, UI.ARC_CYAN)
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


func _apply_default_status_for_tab() -> void:
	match _active_tab:
		TabId.GAMEPLAY:
			_set_status("使用 A/D 或点击调节战斗手感与画面舒适度，所有改动自动保存", UI.TEXT_DIM)
		TabId.AUDIO:
			_set_status("使用 A/D 或点击调节主音量与静音开关，实时试听并自动保存", UI.TEXT_DIM)
		TabId.CONTROLS:
			_set_status("点击按键槽或按 Enter 改键（支持键盘与鼠标键）· 副键可右键或 Backspace 清空", UI.TEXT_DIM)


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.name = "SettingsDim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.offset_left = 0.0
	dim.offset_top = 0.0
	dim.offset_right = 0.0
	dim.offset_bottom = 0.0
	dim.color = Color(0.02, 0.018, 0.028, 0.86)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var vig := UI.make_vignette(0.70)
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(vig)

	_center_wrap = CenterContainer.new()
	_center_wrap.name = "SettingsCenter"
	_center_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center_wrap.offset_left = 0.0
	_center_wrap.offset_top = 0.0
	_center_wrap.offset_right = 0.0
	_center_wrap.offset_bottom = 0.0
	_center_wrap.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_center_wrap)

	_card = PanelContainer.new()
	_card.name = "KeybindCard"
	_card.custom_minimum_size = CARD_SIZE
	_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override("panel", UI.modal_frame_style(UI.GOLD_DIM, 20.0))
	_center_wrap.add_child(_card)

	var root_vbox := VBoxContainer.new()
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_theme_constant_override("separation", 10)
	_card.add_child(root_vbox)

	# 顶部标题与三标签页切换栏（Hades / Dead Cells / Hollow Knight 扁平标签结构）
	var top_bar := HBoxContainer.new()
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_constant_override("separation", 14)
	root_vbox.add_child(top_bar)

	var title_box := HBoxContainer.new()
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_box.add_theme_constant_override("separation", 8)
	top_bar.add_child(title_box)
	title_box.add_child(UI.make_label("设  置", 24, UI.GOLD_BRIGHT, 5, true))
	var eng_sub := UI.make_label("SETTINGS", 11, UI.GOLD_DIM, 2)
	eng_sub.size_flags_vertical = Control.SIZE_SHRINK_END
	title_box.add_child(eng_sub)

	var top_sp := Control.new()
	top_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(top_sp)

	var tab_strip := HBoxContainer.new()
	tab_strip.name = "TabStrip"
	tab_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_strip.add_theme_constant_override("separation", 8)
	top_bar.add_child(tab_strip)

	_tab_buttons.clear()
	_tab_labels.clear()
	for t_idx in range(TAB_TITLES.size()):
		var t_btn := PanelContainer.new()
		t_btn.custom_minimum_size = Vector2(96.0, 32.0)
		t_btn.mouse_filter = Control.MOUSE_FILTER_STOP
		t_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var target_tab := t_idx
		t_btn.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				set_active_tab(target_tab)
		)
		var t_lbl := UI.make_label(TAB_TITLES[t_idx], 14, UI.TEXT_DIM, 2, true)
		t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		t_btn.add_child(t_lbl)
		tab_strip.add_child(t_btn)
		_tab_buttons.append(t_btn)
		_tab_labels.append(t_lbl)

	root_vbox.add_child(UI.make_divider(724.0, UI.FRAME))

	_status_label = UI.make_label("", 12, UI.TEXT_DIM, 2)
	_status_label.custom_minimum_size = Vector2(0.0, 18.0)
	root_vbox.add_child(_status_label)

	# 中央内容区（3 个标签页独占可见，高度固定避免切页跳动）
	var page_stack := MarginContainer.new()
	page_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_stack.custom_minimum_size = Vector2(0.0, 344.0)
	page_stack.mouse_filter = Control.MOUSE_FILTER_PASS
	root_vbox.add_child(page_stack)

	_tab_pages.clear()
	var gp_page := _build_gameplay_page()
	var au_page := _build_audio_page()
	var ct_page := _build_controls_page()
	for p in [gp_page, au_page, ct_page]:
		page_stack.add_child(p)
		_tab_pages.append(p)

	root_vbox.add_child(UI.make_divider(724.0, UI.FRAME_DIM))

	# 底部按钮行
	var footer_row := HBoxContainer.new()
	footer_row.alignment = BoxContainer.ALIGNMENT_CENTER
	footer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_row.add_theme_constant_override("separation", 20)
	root_vbox.add_child(footer_row)

	var reset_pair := _make_footer_button("恢复本页默认", 0)
	_reset_btn = reset_pair["panel"] as PanelContainer
	_reset_lbl = reset_pair["label"] as Label
	footer_row.add_child(_reset_btn)

	var close_pair := _make_footer_button("完成并返回  [Esc]", 1)
	_close_btn = close_pair["panel"] as PanelContainer
	_close_lbl = close_pair["label"] as Label
	footer_row.add_child(_close_btn)

	var hints := UI.make_hint_row([
		["Q/E", "切标签"],
		["W/S", "选项目"],
		["A/D", "调节/主副键"],
		["Enter/点击", "确认"],
		["Esc", "返回"],
	], 11)
	hints.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(hints)

	_refresh_all()


func _build_gameplay_page() -> Control:
	var vbox := VBoxContainer.new()
	vbox.name = "GameplayTabPage"
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 10)

	_gameplay_rows.clear()
	_gameplay_rows.append(_make_setting_row(
		vbox,
		0,
		TabId.GAMEPLAY,
		"屏幕震动强度",
		"调节雷击、破盾与连携爆发时的相机震屏与后坐力幅值",
		func() -> void:
			_selected_row = 0
			_step_shake_preset(1)
	))
	_gameplay_rows.append(_make_setting_row(
		vbox,
		1,
		TabId.GAMEPLAY,
		"爆发镜头拉近",
		"控制火桩爆炸与终结爆发时的特写推进（关闭后全程锁定固定视野）",
		func() -> void:
			_selected_row = 1
			_toggle_cinematic_zoom()
	))
	_gameplay_rows.append(_make_setting_row(
		vbox,
		2,
		TabId.GAMEPLAY,
		"雷绳出线模式",
		"按住出线适合精细控线，常驻拖线适合轻松走位免长按",
		func() -> void:
			_selected_row = 2
			_toggle_rope_mode()
	))
	_gameplay_rows.append(_make_setting_row(
		vbox,
		3,
		TabId.GAMEPLAY,
		"战斗 HUD 提示",
		"控制战斗左下角技能键帽与辅助文本的完整/精简显示（亦可在战内按 H 切换）",
		func() -> void:
			_selected_row = 3
			_toggle_hud_compact()
	))
	return vbox


func _build_audio_page() -> Control:
	var vbox := VBoxContainer.new()
	vbox.name = "AudioTabPage"
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 10)

	_audio_rows.clear()
	_audio_rows.append(_make_setting_row(
		vbox,
		0,
		TabId.AUDIO,
		"全局音效与环境音",
		"一键开关全部战斗音效与地下城环境声（亦可在任意界面按静音键切换）",
		func() -> void:
			_selected_row = 0
			_toggle_mute()
	))

	var vol_row := _make_setting_row(
		vbox,
		1,
		TabId.AUDIO,
		"主音量",
		"按 A / D 或点击以 10% 步进调节主总线音量并即时试听",
		func() -> void:
			_selected_row = 1
			_step_master_volume(1)
	)
	_audio_rows.append(vol_row)

	# 附带简洁直观的音量可视化进度条（暗金墨线框 + 柔和电弧青填充，与暗石界面统一）
	var bar_card := PanelContainer.new()
	bar_card.custom_minimum_size = Vector2(0.0, 38.0)
	bar_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_card.add_theme_stylebox_override("panel", _make_card_row_style(false, UI.FRAME_DIM))
	vbox.add_child(bar_card)

	var bar_row := HBoxContainer.new()
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_row.add_theme_constant_override("separation", 12)
	bar_card.add_child(bar_row)

	var bar_min_lbl := UI.make_label("0%", 11, UI.TEXT_FAINT)
	bar_min_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar_row.add_child(bar_min_lbl)

	var bar_outer := PanelContainer.new()
	bar_outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_outer.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar_outer.custom_minimum_size = Vector2(0.0, 14.0)
	bar_outer.mouse_filter = Control.MOUSE_FILTER_STOP
	bar_outer.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	bar_outer.add_theme_stylebox_override("panel", UI.bar_frame_style(Color(0.08, 0.072, 0.10, 0.96)))
	bar_outer.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := ev as InputEventMouseButton
			var w := maxf(1.0, bar_outer.size.x)
			var ratio := clampf(mb.position.x / w, 0.0, 1.0)
			var snapped := roundf(ratio * 10.0) / 10.0
			_selected_row = 1
			GameManager.set_master_volume_pref(snapped)
			if _get_audio_muted() and snapped > 0.0:
				GameManager.set_audio_muted_pref(false)
			_play_ui_sfx("ui_move")
			_set_status("主音量已调整至 %d%%" % int(round(snapped * 100.0)), UI.ARC_CYAN)
			_refresh_all()
	)
	bar_row.add_child(bar_outer)

	var bar_inner := Control.new()
	bar_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_outer.add_child(bar_inner)

	_volume_bar_fill = ColorRect.new()
	_volume_bar_fill.anchor_left = 0.0
	_volume_bar_fill.anchor_top = 0.0
	_volume_bar_fill.anchor_bottom = 1.0
	_volume_bar_fill.anchor_right = 1.0
	_volume_bar_fill.color = UI.GOLD
	_volume_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_inner.add_child(_volume_bar_fill)

	var bar_max_lbl := UI.make_label("100%", 11, UI.TEXT_FAINT)
	bar_max_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar_row.add_child(bar_max_lbl)

	return vbox


func _build_controls_page() -> Control:
	var vbox := VBoxContainer.new()
	vbox.name = "ControlsTabPage"
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)

	var col_hdr := HBoxContainer.new()
	col_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col_hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(col_hdr)

	var h_act := UI.make_label("操作项目", 12, UI.GOLD_DIM, 2)
	h_act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_hdr.add_child(h_act)

	var h_pri := UI.make_label("主键", 12, UI.GOLD_DIM, 2)
	h_pri.custom_minimum_size = Vector2(148.0, 0.0)
	h_pri.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col_hdr.add_child(h_pri)

	var h_sec := UI.make_label("副键（可选）", 12, UI.GOLD_DIM, 2)
	h_sec.custom_minimum_size = Vector2(148.0, 0.0)
	h_sec.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col_hdr.add_child(h_sec)

	var hdr_scroll_pad := Control.new()
	hdr_scroll_pad.custom_minimum_size = Vector2(18.0, 0.0)
	hdr_scroll_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col_hdr.add_child(hdr_scroll_pad)

	_controls_scroll = ScrollContainer.new()
	_controls_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_controls_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_controls_scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_vbox.add_theme_constant_override("separation", 4)
	_controls_scroll.add_child(list_vbox)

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

	return vbox


func _make_setting_row(
	parent: VBoxContainer,
	row_idx: int,
	owner_tab: int,
	title: String,
	desc: String,
	on_click: Callable
) -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0.0, 62.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.mouse_entered.connect(func() -> void:
		if not _capturing and _active_tab == owner_tab and _selected_row != row_idx:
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
	hbox.add_theme_constant_override("separation", 12)
	panel.add_child(hbox)

	var text_vbox := VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	text_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_vbox.add_theme_constant_override("separation", 2)
	hbox.add_child(text_vbox)

	text_vbox.add_child(UI.make_label(title, 16, UI.GOLD_BRIGHT, 3, true))
	text_vbox.add_child(UI.make_label(desc, 12, UI.TEXT_FAINT))

	var val_lbl := UI.make_label("", 15, UI.ARC_CYAN, 2, true)
	val_lbl.custom_minimum_size = Vector2(186.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hbox.add_child(val_lbl)

	return {"panel": panel, "value_label": val_lbl}


func _make_slot_button(action_idx: int, slot_idx: int) -> Dictionary:
	var btn := PanelContainer.new()
	btn.custom_minimum_size = Vector2(148.0, 28.0)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(func() -> void:
		if not _capturing and _active_tab == TabId.CONTROLS:
			if _selected_row != action_idx or _selected_col != slot_idx:
				_selected_row = action_idx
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
	btn.custom_minimum_size = Vector2(228.0, 38.0)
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
	# 1. 标签页可见性与激活态
	for i in range(_tab_pages.size()):
		_tab_pages[i].visible = (i == _active_tab)
	for i in range(_tab_buttons.size()):
		var is_act := (i == _active_tab)
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(3)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		if is_act:
			sb.bg_color = Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.22)
			sb.border_color = UI.GOLD_BRIGHT
			sb.border_width_bottom = 3
			sb.border_width_top = 1
			sb.border_width_left = 1
			sb.border_width_right = 1
			_tab_labels[i].add_theme_color_override("font_color", UI.GOLD_BRIGHT)
		else:
			sb.bg_color = Color(0.11, 0.10, 0.13, 0.85)
			sb.border_color = UI.FRAME_DIM
			sb.set_border_width_all(1)
			_tab_labels[i].add_theme_color_override("font_color", UI.TEXT_DIM)
		_tab_buttons[i].add_theme_stylebox_override("panel", sb)

	# 2. Tab 0: 常规数值
	if _gameplay_rows.size() >= 4:
		var preset_idx := _find_nearest_shake_preset_idx(GameManager.screen_shake_scale)
		(_gameplay_rows[0]["value_label"] as Label).text = "‹  %s  ›" % str(KeybindConfigScript.SHAKE_PRESETS[preset_idx]["label"])
		var zoom_lbl := _gameplay_rows[1]["value_label"] as Label
		zoom_lbl.text = "‹  %s  ›" % ("开启" if GameManager.cinematic_zoom_enabled else "关闭")
		zoom_lbl.add_theme_color_override("font_color", UI.ARC_CYAN if GameManager.cinematic_zoom_enabled else UI.TEXT_DIM)
		(_gameplay_rows[2]["value_label"] as Label).text = "‹  %s  ›" % ("按住出线" if GameManager.rope_hold_mode else "常驻拖线")
		(_gameplay_rows[3]["value_label"] as Label).text = "‹  %s  ›" % ("精简界面" if GameManager.hud_compact_mode else "完整键帽")

	# 3. Tab 1: 音频数值
	if _audio_rows.size() >= 2:
		var is_muted := _get_audio_muted()
		var vol := _get_master_volume()
		var mute_lbl := _audio_rows[0]["value_label"] as Label
		mute_lbl.text = "‹  %s  ›" % ("已静音" if is_muted else "开启")
		mute_lbl.add_theme_color_override("font_color", UI.DANGER if is_muted else UI.OK)
		(_audio_rows[1]["value_label"] as Label).text = "‹  %d%%  ›" % int(round(vol * 100.0))
		if _volume_bar_fill != null:
			_volume_bar_fill.anchor_right = 0.0 if is_muted else clampf(vol, 0.0, 1.0)
			_volume_bar_fill.color = UI.FRAME_DIM if is_muted else UI.GOLD

	# 4. Tab 2: 按键槽文本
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
	for i in range(_gameplay_rows.size()):
		var is_sel := (_active_tab == TabId.GAMEPLAY and _selected_row == i)
		(_gameplay_rows[i]["panel"] as PanelContainer).add_theme_stylebox_override("panel", _make_card_row_style(is_sel, UI.ARC_CYAN))

	for i in range(_audio_rows.size()):
		var is_sel := (_active_tab == TabId.AUDIO and _selected_row == i)
		(_audio_rows[i]["panel"] as PanelContainer).add_theme_stylebox_override("panel", _make_card_row_style(is_sel, UI.ARC_CYAN))

	for i in range(_action_rows.size()):
		var entry: Dictionary = _action_rows[i]
		var is_row_sel := (_active_tab == TabId.CONTROLS and _selected_row == i)
		(entry["row_panel"] as PanelContainer).add_theme_stylebox_override("panel", _make_compact_row_style(is_row_sel))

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
		_reset_btn.add_theme_stylebox_override("panel", _make_footer_btn_style(sel_reset, UI.DANGER.lerp(UI.GOLD, 0.45)))
		_reset_lbl.add_theme_color_override("font_color", UI.GOLD_BRIGHT if sel_reset else UI.TEXT_DIM)
	if _close_btn != null and _close_lbl != null:
		var sel_close := (_selected_row == f_row and _selected_col == 1)
		_close_btn.add_theme_stylebox_override("panel", _make_footer_btn_style(sel_close, UI.GOLD))
		_close_lbl.add_theme_color_override("font_color", UI.GOLD_BRIGHT if sel_close else UI.TEXT_DIM)


func _make_footer_btn_style(selected: bool, accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	if selected:
		sb.bg_color = Color(accent.r, accent.g, accent.b, 0.18)
		sb.border_color = accent
		sb.set_border_width_all(2)
	else:
		sb.bg_color = Color(0.11, 0.10, 0.13, 0.85)
		sb.border_color = UI.FRAME_DIM
		sb.set_border_width_all(1)
	return sb


func _make_card_row_style(selected: bool, accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, 0.14) if selected else Color(0.095, 0.085, 0.112, 0.80)
	sb.border_color = accent if selected else UI.FRAME_DIM
	sb.border_width_left = 4 if selected else 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb


func _make_compact_row_style(selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.11) if selected else Color(0.085, 0.075, 0.098, 0.58)
	sb.border_color = UI.GOLD_DIM if selected else Color(UI.FRAME_DIM.r, UI.FRAME_DIM.g, UI.FRAME_DIM.b, 0.45)
	sb.border_width_left = 3 if selected else 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	return sb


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
	if _active_tab != TabId.CONTROLS or _controls_scroll == null:
		return
	if _selected_row < 0 or _selected_row >= _action_rows.size():
		return
	var row_panel := _action_rows[_selected_row]["row_panel"] as Control
	if row_panel == null:
		return
	var row_top := row_panel.position.y
	var row_bottom := row_top + row_panel.size.y
	var view_top := float(_controls_scroll.scroll_vertical)
	var view_bottom := view_top + _controls_scroll.size.y
	if row_top < view_top:
		_controls_scroll.scroll_vertical = int(maxf(0.0, row_top - 12.0))
	elif row_bottom > view_bottom and _controls_scroll.size.y > 0.0:
		_controls_scroll.scroll_vertical = int(maxf(0.0, row_bottom - _controls_scroll.size.y + 12.0))


func _get_audio_manager() -> Node:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("AudioManager")


func _get_audio_muted() -> bool:
	var am := _get_audio_manager()
	if am != null and am.has_method("is_muted"):
		return bool(am.call("is_muted"))
	return GameManager.audio_muted_pref


func _get_master_volume() -> float:
	var am := _get_audio_manager()
	if am != null and am.has_method("get_master_volume"):
		return float(am.call("get_master_volume"))
	return GameManager.master_volume_pref


func _on_external_settings_changed() -> void:
	if visible:
		_refresh_all()


func _on_external_float_changed(_v: float) -> void:
	if visible:
		_refresh_all()


func _on_external_bool_changed(_v: bool) -> void:
	if visible:
		_refresh_all()


func _play_ui_sfx(sfx_id: String) -> void:
	var am := _get_audio_manager()
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", sfx_id)
