extends RefCounted
## HUD 控件树构建器：构建生命区、Boss 血条、教学横幅、左下技能栏、连杀提示、调试面板与暂停覆盖层。

const UI := preload("res://scenes/ui/UITheme.gd")
const SkillSlot := preload("res://scenes/ui/HudSkillSlot.gd")
const ElementGem := preload("res://scenes/ui/HudElementGem.gd")


static func build_ui(hud: CanvasLayer) -> void:
	# 1. 左上角玩家生命区（无外框，块状墨线血条 + 掉血拖尾）
	var status_panel := PanelContainer.new()
	status_panel.name = "StatusPanel"
	status_panel.position = Vector2(20.0, 16.0)
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	hud.add_child(status_panel)
	hud._status_panel = status_panel

	var status_vbox := VBoxContainer.new()
	status_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_vbox.add_theme_constant_override("separation", 5)
	status_panel.add_child(status_vbox)

	var room_row := HBoxContainer.new()
	room_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_row.add_theme_constant_override("separation", 10)
	status_vbox.add_child(room_row)

	var room_label := UI.make_label("", 16, UI.GOLD, 4, true)
	room_row.add_child(room_label)
	hud._room_label = room_label

	var wave_label := UI.make_label("", 12, UI.TEXT_DIM, 3)
	wave_label.size_flags_vertical = Control.SIZE_SHRINK_END
	room_row.add_child(wave_label)
	hud._wave_label = wave_label

	var hp_stack := Control.new()
	hp_stack.custom_minimum_size = Vector2(260.0, 22.0)
	hp_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_vbox.add_child(hp_stack)

	var hp_frame := Panel.new()
	hp_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_frame.add_theme_stylebox_override("panel", UI.bar_frame_style(UI.HP_BACK))
	hp_stack.add_child(hp_frame)
	hud._hp_frame = hp_frame

	var hp_lag_bar := ProgressBar.new()
	hp_lag_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_lag_bar.offset_left = 2.0
	hp_lag_bar.offset_top = 2.0
	hp_lag_bar.offset_right = -2.0
	hp_lag_bar.offset_bottom = -2.0
	hp_lag_bar.show_percentage = false
	hp_lag_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_lag_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	hp_lag_bar.add_theme_stylebox_override("fill", UI.bar_fill_style(UI.HP_LAG))
	hp_stack.add_child(hp_lag_bar)
	hud._hp_lag_bar = hp_lag_bar

	var hp_bar := ProgressBar.new()
	hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_bar.offset_left = 2.0
	hp_bar.offset_top = 2.0
	hp_bar.offset_right = -2.0
	hp_bar.offset_bottom = -2.0
	hp_bar.show_percentage = false
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	hp_bar.add_theme_stylebox_override("fill", UI.bar_fill_style(UI.HP))
	hp_stack.add_child(hp_bar)
	hud._hp_bar = hp_bar

	var hp_label := UI.make_label("", 12, UI.TEXT, 4)
	hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_stack.add_child(hp_label)
	hud._hp_label = hp_label

	var enemy_label := UI.make_label("", 12, UI.TEXT_DIM, 3)
	status_vbox.add_child(enemy_label)
	hud._enemy_label = enemy_label

	var bridge_label := UI.make_label("", 12, Color(0.55, 0.72, 0.62, 1.0), 3)
	bridge_label.visible = false
	status_vbox.add_child(bridge_label)
	hud._bridge_label = bridge_label

	var upgrade_row := HFlowContainer.new()
	upgrade_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	upgrade_row.add_theme_constant_override("h_separation", 6)
	upgrade_row.add_theme_constant_override("v_separation", 4)
	status_vbox.add_child(upgrade_row)
	hud._upgrade_row = upgrade_row

	# 2. 顶部居中 Boss 血条与护盾条
	var boss_panel := VBoxContainer.new()
	boss_panel.name = "BossPanel"
	boss_panel.anchor_left = 0.5
	boss_panel.anchor_right = 0.5
	boss_panel.offset_left = -280.0
	boss_panel.offset_top = 18.0
	boss_panel.offset_right = 280.0
	boss_panel.offset_bottom = 84.0
	boss_panel.visible = false
	boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_panel.add_theme_constant_override("separation", 4)
	hud.add_child(boss_panel)
	hud._boss_panel = boss_panel

	var boss_name_label := UI.make_label("", 18, UI.TEXT, 4, true)
	boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_panel.add_child(boss_name_label)
	hud._boss_name_label = boss_name_label

	var boss_stack := Control.new()
	boss_stack.custom_minimum_size = Vector2(560.0, 14.0)
	boss_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_panel.add_child(boss_stack)

	var boss_frame := Panel.new()
	boss_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	boss_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_frame.add_theme_stylebox_override("panel", UI.bar_frame_style(UI.HP_BACK))
	boss_stack.add_child(boss_frame)
	hud._boss_frame = boss_frame

	var boss_hp_bar := ProgressBar.new()
	boss_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	boss_hp_bar.offset_left = 2.0
	boss_hp_bar.offset_top = 2.0
	boss_hp_bar.offset_right = -2.0
	boss_hp_bar.offset_bottom = -2.0
	boss_hp_bar.show_percentage = false
	boss_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	boss_hp_bar.add_theme_stylebox_override("fill", UI.bar_fill_style(UI.BOSS_HP))
	boss_stack.add_child(boss_hp_bar)
	hud._boss_hp_bar = boss_hp_bar

	var boss_shield_label := UI.make_label("", 12, UI.TEXT_DIM, 3)
	boss_shield_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_panel.add_child(boss_shield_label)
	hud._boss_shield_label = boss_shield_label

	# 3. 顶部房间教学引导条（自适应宽度，仅上下细铜线）
	var hint_banner := PanelContainer.new()
	hint_banner.anchor_left = 0.5
	hint_banner.anchor_right = 0.5
	hint_banner.offset_left = 0.0
	hint_banner.offset_top = 18.0
	hint_banner.offset_right = 0.0
	hint_banner.offset_bottom = 18.0
	hint_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint_banner.grow_vertical = Control.GROW_DIRECTION_END
	hint_banner.visible = false
	hint_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hint_sb := StyleBoxFlat.new()
	hint_sb.bg_color = Color(0.05, 0.045, 0.055, 0.72)
	hint_sb.border_color = UI.FRAME
	hint_sb.border_width_top = 1
	hint_sb.border_width_bottom = 1
	hint_sb.border_width_left = 0
	hint_sb.border_width_right = 0
	hint_sb.content_margin_left = 18.0
	hint_sb.content_margin_right = 18.0
	hint_sb.content_margin_top = 6.0
	hint_sb.content_margin_bottom = 6.0
	hint_banner.add_theme_stylebox_override("panel", hint_sb)
	hud.add_child(hint_banner)
	hud._hint_banner = hint_banner

	var hint_label := UI.make_label("", 13, UI.TEXT, 3)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.custom_minimum_size = Vector2(380.0, 0.0)
	hint_banner.add_child(hint_label)
	hud._hint_label = hint_label

	# 3b. 阶段/房间副标题瞬态横幅（非教学模式，零碰撞）
	var phase_banner := PanelContainer.new()
	phase_banner.name = "PhaseBanner"
	phase_banner.anchor_left = 0.5
	phase_banner.anchor_right = 0.5
	phase_banner.offset_left = 0.0
	phase_banner.offset_top = 156.0
	phase_banner.offset_right = 0.0
	phase_banner.offset_bottom = 156.0
	phase_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	phase_banner.grow_vertical = Control.GROW_DIRECTION_END
	phase_banner.visible = false
	phase_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var phase_sb := StyleBoxFlat.new()
	phase_sb.bg_color = Color(0.05, 0.045, 0.06, 0.84)
	phase_sb.border_color = UI.GOLD
	phase_sb.border_width_top = 1
	phase_sb.border_width_bottom = 1
	phase_sb.border_width_left = 0
	phase_sb.border_width_right = 0
	phase_sb.content_margin_left = 28.0
	phase_sb.content_margin_right = 28.0
	phase_sb.content_margin_top = 8.0
	phase_sb.content_margin_bottom = 8.0
	phase_banner.add_theme_stylebox_override("panel", phase_sb)
	hud.add_child(phase_banner)
	hud._phase_banner = phase_banner

	var phase_vbox := VBoxContainer.new()
	phase_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phase_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	phase_vbox.add_theme_constant_override("separation", 2)
	phase_banner.add_child(phase_vbox)

	var phase_title_label := UI.make_label("", 18, UI.GOLD, 4, true)
	phase_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_vbox.add_child(phase_title_label)
	hud._phase_title_label = phase_title_label

	var phase_sub_label := UI.make_label("", 13, UI.TEXT, 3)
	phase_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_vbox.add_child(phase_sub_label)
	hud._phase_sub_label = phase_sub_label

	# 4. 左下角技能槽 + 元素菱形指示器
	var skill_panel := HBoxContainer.new()
	skill_panel.name = "SkillPanel"
	skill_panel.anchor_top = 1.0
	skill_panel.anchor_bottom = 1.0
	skill_panel.offset_left = 20.0
	skill_panel.offset_top = -16.0
	skill_panel.offset_right = 420.0
	skill_panel.offset_bottom = -16.0
	skill_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	skill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_panel.add_theme_constant_override("separation", 10)
	hud.add_child(skill_panel)
	hud._skill_panel = skill_panel

	var slot_rope := SkillSlot.new()
	slot_rope.call("setup", "雷绳", "Space", ElementalComponent.get_element_color(ElementalComponent.Element.ELECTRO))
	skill_panel.add_child(slot_rope)
	hud._slot_rope = slot_rope

	var slot_dash := SkillSlot.new()
	slot_dash.call("setup", "冲刺", "Shift", UI.TEXT)
	skill_panel.add_child(slot_dash)
	hud._slot_dash = slot_dash

	var slot_pylon := SkillSlot.new()
	slot_pylon.call("setup", "插桩", "Q", ElementalComponent.get_element_color(ElementalComponent.Element.PYRO))
	skill_panel.add_child(slot_pylon)
	hud._slot_pylon = slot_pylon

	var slot_wind := SkillSlot.new()
	slot_wind.call("setup", "风场", "E", ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO))
	skill_panel.add_child(slot_wind)
	hud._slot_wind = slot_wind

	var skill_gap := Control.new()
	skill_gap.custom_minimum_size = Vector2(14.0, 0.0)
	skill_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_panel.add_child(skill_gap)

	var elem_vbox := VBoxContainer.new()
	elem_vbox.size_flags_vertical = Control.SIZE_SHRINK_END
	elem_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elem_vbox.add_theme_constant_override("separation", 4)
	skill_panel.add_child(elem_vbox)

	var gem_row := HBoxContainer.new()
	gem_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gem_row.add_theme_constant_override("separation", 2)
	elem_vbox.add_child(gem_row)

	for eid in [
		ElementalComponent.Element.PYRO,
		ElementalComponent.Element.HYDRO,
		ElementalComponent.Element.CRYO,
		ElementalComponent.Element.DENDRO,
	]:
		var gem: Control = ElementGem.new()
		gem.set("element_color", ElementalComponent.get_element_color(eid))
		gem_row.add_child(gem)
		hud._elem_gems.append({"id": eid, "gem": gem})

	var elem_meta_row := HBoxContainer.new()
	elem_meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elem_meta_row.add_theme_constant_override("separation", 6)
	elem_vbox.add_child(elem_meta_row)

	var elem_name_label := UI.make_label("", 13, UI.TEXT, 3, true)
	elem_meta_row.add_child(elem_name_label)
	hud._elem_name_label = elem_name_label

	var elem_keycap := UI.make_keycap("Tab/1-4", 10)
	elem_meta_row.add_child(elem_keycap)
	hud._keycap_nodes.append(elem_keycap)

	# 5. 左下技能栏上方：连杀提示
	var kill_streak_label := UI.make_label("", 20, UI.GOLD, 5, true)
	kill_streak_label.anchor_top = 1.0
	kill_streak_label.anchor_bottom = 1.0
	kill_streak_label.offset_left = 20.0
	kill_streak_label.offset_top = -150.0
	kill_streak_label.offset_right = 240.0
	kill_streak_label.offset_bottom = -116.0
	kill_streak_label.visible = false
	hud.add_child(kill_streak_label)
	hud._kill_streak_label = kill_streak_label

	# 6. 右下角静默小字（静音状态 + 精简快捷键提示）
	var br_vbox := VBoxContainer.new()
	br_vbox.anchor_left = 1.0
	br_vbox.anchor_right = 1.0
	br_vbox.anchor_top = 1.0
	br_vbox.anchor_bottom = 1.0
	br_vbox.offset_left = -280.0
	br_vbox.offset_top = -56.0
	br_vbox.offset_right = -20.0
	br_vbox.offset_bottom = -16.0
	br_vbox.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	br_vbox.grow_vertical = Control.GROW_DIRECTION_BEGIN
	br_vbox.alignment = BoxContainer.ALIGNMENT_END
	br_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	br_vbox.add_theme_constant_override("separation", 2)
	hud.add_child(br_vbox)

	var audio_status_label := UI.make_label("", 11, UI.TEXT_FAINT, 3)
	audio_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	br_vbox.add_child(audio_status_label)
	hud._audio_status_label = audio_status_label

	var bottom_hint := UI.make_label("[Esc] 暂停   [T] 雷绳常驻   [H] 精简", 11, UI.TEXT_FAINT, 3)
	bottom_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	br_vbox.add_child(bottom_hint)
	hud._bottom_hint = bottom_hint

	hud.call("_apply_skill_panel_fold_state")

	# 7. F3 数学与对象池调试面板（默认隐藏，按 F3 显隐）
	var debug_panel := PanelContainer.new()
	debug_panel.name = "DebugPanel"
	debug_panel.position = Vector2(20.0, 210.0)
	debug_panel.visible = false
	debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	debug_panel.add_theme_stylebox_override("panel", UI.panel_style())
	hud.add_child(debug_panel)
	hud._debug_panel = debug_panel

	var debug_label := UI.make_label("", 12, UI.TEXT)
	debug_panel.add_child(debug_label)
	hud._debug_label = debug_label

	# 8. Esc 暂停覆盖层（100% 全键盘，哈迪斯式暗金无框带）
	var pause_overlay := Control.new()
	pause_overlay.name = "PauseOverlay"
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.visible = false
	pause_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(pause_overlay)
	hud._pause_overlay = pause_overlay

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.DIM_BACKDROP
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_overlay.add_child(dim)

	pause_overlay.add_child(UI.make_vignette())

	var pause_vbox := VBoxContainer.new()
	pause_vbox.set_anchors_preset(Control.PRESET_CENTER)
	pause_vbox.offset_left = 0.0
	pause_vbox.offset_top = 0.0
	pause_vbox.offset_right = 0.0
	pause_vbox.offset_bottom = 0.0
	pause_vbox.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pause_vbox.grow_vertical = Control.GROW_DIRECTION_BOTH
	pause_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_vbox.add_theme_constant_override("separation", 14)
	pause_overlay.add_child(pause_vbox)

	var pause_title := UI.make_label("暂  停", 40, UI.GOLD, 6, true)
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_vbox.add_child(pause_title)

	pause_vbox.add_child(UI.make_divider(280.0))

	var options := ["继续战斗", "重新开始本局", "返回主菜单"]
	for opt in options:
		var btn_panel := PanelContainer.new()
		btn_panel.custom_minimum_size = Vector2(360.0, 44.0)
		btn_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pause_vbox.add_child(btn_panel)
		hud._pause_buttons.append(btn_panel)

		var lbl := UI.make_label(opt, 18, UI.TEXT_DIM, 3, true)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		btn_panel.add_child(lbl)
		hud._pause_button_labels.append(lbl)

	pause_vbox.add_child(UI.make_divider(280.0))

	var pause_hints := UI.make_hint_row([["W/S", "选择"], ["Space", "确认"], ["Esc", "继续"]])
	pause_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_vbox.add_child(pause_hints)

	var debug_hint := UI.make_label("调试  F1 跳关 · F2 无敌 · F3 数据面板", 11, UI.TEXT_FAINT)
	debug_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_vbox.add_child(debug_hint)

	hud.call("_refresh_pause_selection")
