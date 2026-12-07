class_name HUD
extends CanvasLayer
## Stage 3 战斗 HUD、Boss 血条与护盾条、键盘技能栏、Esc 暂停菜单与 F3 对象池调试面板（100% 全键盘操作）。

var _status_panel: PanelContainer
var _hp_bar: ProgressBar
var _hp_label: Label
var _room_label: Label
var _enemy_label: Label
var _upgrade_row: HFlowContainer

var _hint_banner: PanelContainer
var _hint_label: Label

var _boss_panel: PanelContainer
var _boss_name_label: Label
var _boss_hp_bar: ProgressBar
var _boss_shield_label: Label

var _skill_panel: PanelContainer
var _skill_label: Label
var _elem_swatch: ColorRect
var _elem_name_label: Label

var _bottom_hint: Label

var _debug_panel: PanelContainer
var _debug_label: Label

var _pause_overlay: Control
var _pause_buttons: Array[PanelContainer] = []
var _pause_button_labels: Array[Label] = []
var _pause_selected_idx: int = 0

# 实时状态缓存
var _player_hp: float = 100.0
var _player_max_hp: float = 100.0
var _room_index: int = 1
var _room_name: String = "Room 1"
var _is_boss_room: bool = false
var _is_endless: bool = false
var _wave_idx: int = 1
var _total_waves: int = 1

var _hold_mode: bool = true
var _node_count: int = 0
var _max_nodes: int = 30
var _turning_deg: float = 0.0
var _min_gap: float = -1.0
var _last_circularity: float = 0.0
var _last_loop_summary: String = "尚未闭合落雷"
var _loaded_element: int = ElementalComponent.Element.PYRO
var _reaction_count: int = 0
var _last_reaction_name: String = "无"
var _lunar_count: int = 0
var _rope_overheat_timer: float = 0.0

var _boss_max_hp: float = 2400.0
var _boss_current_hp: float = 2400.0
var _boss_shield_elem: int = ElementalComponent.Element.NONE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_build_ui()

	EventBus.player_health_changed.connect(_on_player_health_changed)
	EventBus.room_loaded.connect(_on_room_loaded)
	EventBus.room_cleared.connect(_on_room_cleared)
	EventBus.upgrade_chosen.connect(_on_upgrade_chosen)
	EventBus.boss_spawned.connect(_on_boss_spawned)
	EventBus.boss_health_changed.connect(_on_boss_health_changed)
	EventBus.boss_defeated.connect(_on_boss_defeated)
	EventBus.rope_updated.connect(_on_rope_updated)
	EventBus.loop_triggered.connect(_on_loop_triggered)
	EventBus.rope_mode_changed.connect(_on_rope_mode_changed)
	EventBus.rope_cut.connect(_on_rope_cut)
	EventBus.pylon_element_changed.connect(_on_pylon_element_changed)
	EventBus.reaction_triggered.connect(_on_reaction_triggered)
	EventBus.lunar_bolt_struck.connect(_on_lunar_bolt_struck)
	EventBus.pause_toggled.connect(_on_pause_toggled)
	EventBus.god_mode_changed.connect(_on_god_mode_changed)
	EventBus.game_state_changed.connect(_on_game_state_changed)

	_sync_initial_player_hp()
	_refresh_upgrade_badges()
	_refresh_all()


func _process(delta: float) -> void:
	if _rope_overheat_timer > 0.0 and not GameManager.is_paused:
		_rope_overheat_timer = maxf(0.0, _rope_overheat_timer - delta)
	_refresh_all()


func _input(event: InputEvent) -> void:
	var vp := get_viewport()
	if event.is_action_pressed("toggle_debug"):
		if vp != null:
			vp.set_input_as_handled()
		if _debug_panel != null:
			_debug_panel.visible = not _debug_panel.visible
		return

	if _pause_overlay != null and _pause_overlay.visible:
		if event is InputEventKey:
			var key_ev := event as InputEventKey
			if not key_ev.pressed or key_ev.echo:
				return
			if key_ev.is_action_pressed("move_up") or key_ev.is_action_pressed("ui_up") or key_ev.keycode == KEY_W or key_ev.keycode == KEY_UP:
				if vp != null:
					vp.set_input_as_handled()
				_pause_selected_idx = (_pause_selected_idx - 1 + _pause_buttons.size()) % _pause_buttons.size()
				_refresh_pause_selection()
			elif key_ev.is_action_pressed("move_down") or key_ev.is_action_pressed("ui_down") or key_ev.keycode == KEY_S or key_ev.keycode == KEY_DOWN:
				if vp != null:
					vp.set_input_as_handled()
				_pause_selected_idx = (_pause_selected_idx + 1) % _pause_buttons.size()
				_refresh_pause_selection()
			elif key_ev.is_action_pressed("ui_confirm") or key_ev.keycode == KEY_SPACE or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
				if vp != null:
					vp.set_input_as_handled()
				_execute_pause_option(_pause_selected_idx)


func set_wave_info(wave_idx: int, total_waves: int) -> void:
	_wave_idx = maxi(1, wave_idx)
	_total_waves = maxi(1, total_waves)


func set_tutorial_hint(text: String) -> void:
	if _hint_banner == null or _hint_label == null:
		return
	_hint_label.text = text
	_hint_banner.visible = not text.is_empty()


func is_debug_panel_visible() -> bool:
	return _debug_panel != null and _debug_panel.visible


func is_pause_overlay_visible() -> bool:
	return _pause_overlay != null and _pause_overlay.visible


func get_debug_text() -> String:
	return _debug_label.text if _debug_label != null else ""


func _sync_initial_player_hp() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var player := tree.get_first_node_in_group("player")
	if player != null and is_instance_valid(player):
		if "max_health" in player:
			_player_max_hp = float(player.get("max_health"))
		if "current_health" in player:
			_player_hp = float(player.get("current_health"))


func _build_ui() -> void:
	# 1. 左上角玩家状态面板
	_status_panel = PanelContainer.new()
	_status_panel.name = "StatusPanel"
	_status_panel.position = Vector2(16.0, 14.0)
	_status_panel.custom_minimum_size = Vector2(310.0, 0.0)
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.07, 0.13, 0.84), Color(0.35, 0.78, 1.0, 0.6)))
	add_child(_status_panel)

	var status_vbox := VBoxContainer.new()
	status_vbox.add_theme_constant_override("separation", 6)
	_status_panel.add_child(status_vbox)

	_room_label = Label.new()
	_room_label.add_theme_font_size_override("font_size", 15)
	_room_label.add_theme_color_override("font_color", Color(0.75, 0.94, 1.0, 1.0))
	status_vbox.add_child(_room_label)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 10)
	status_vbox.add_child(hp_row)

	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(170.0, 18.0)
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_bar.show_percentage = false
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.10, 0.12, 0.18, 0.9)
	bg_sb.set_corner_radius_all(4)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color(0.28, 0.88, 0.62, 0.95)
	fill_sb.set_corner_radius_all(4)
	_hp_bar.add_theme_stylebox_override("background", bg_sb)
	_hp_bar.add_theme_stylebox_override("fill", fill_sb)
	hp_row.add_child(_hp_bar)

	_hp_label = Label.new()
	_hp_label.add_theme_font_size_override("font_size", 13)
	_hp_label.add_theme_color_override("font_color", Color(0.92, 0.98, 1.0, 1.0))
	hp_row.add_child(_hp_label)

	_enemy_label = Label.new()
	_enemy_label.add_theme_font_size_override("font_size", 13)
	_enemy_label.add_theme_color_override("font_color", Color(0.86, 0.92, 0.98, 0.92))
	status_vbox.add_child(_enemy_label)

	_upgrade_row = HFlowContainer.new()
	_upgrade_row.add_theme_constant_override("h_separation", 6)
	_upgrade_row.add_theme_constant_override("v_separation", 4)
	status_vbox.add_child(_upgrade_row)

	# 2. 顶部居中 Boss 血条与护盾条
	_boss_panel = PanelContainer.new()
	_boss_panel.name = "BossPanel"
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.offset_left = -240.0
	_boss_panel.offset_top = 14.0
	_boss_panel.offset_right = 240.0
	_boss_panel.offset_bottom = 86.0
	_boss_panel.visible = false
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.04, 0.14, 0.88), Color(1.0, 0.45, 0.85, 0.8)))
	add_child(_boss_panel)

	var boss_vbox := VBoxContainer.new()
	boss_vbox.add_theme_constant_override("separation", 4)
	_boss_panel.add_child(boss_vbox)

	_boss_name_label = Label.new()
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name_label.add_theme_font_size_override("font_size", 15)
	_boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.98, 1.0))
	boss_vbox.add_child(_boss_name_label)

	_boss_hp_bar = ProgressBar.new()
	_boss_hp_bar.custom_minimum_size = Vector2(440.0, 16.0)
	_boss_hp_bar.show_percentage = false
	var boss_bg := StyleBoxFlat.new()
	boss_bg.bg_color = Color(0.12, 0.06, 0.16, 0.95)
	boss_bg.set_corner_radius_all(4)
	var boss_fill := StyleBoxFlat.new()
	boss_fill.bg_color = Color(0.95, 0.32, 0.65, 0.95)
	boss_fill.set_corner_radius_all(4)
	_boss_hp_bar.add_theme_stylebox_override("background", boss_bg)
	_boss_hp_bar.add_theme_stylebox_override("fill", boss_fill)
	boss_vbox.add_child(_boss_hp_bar)

	_boss_shield_label = Label.new()
	_boss_shield_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_shield_label.add_theme_font_size_override("font_size", 12)
	_boss_shield_label.add_theme_color_override("font_color", Color(0.95, 0.88, 0.62, 0.95))
	boss_vbox.add_child(_boss_shield_label)

	# 3. 顶部房间引导条
	_hint_banner = PanelContainer.new()
	_hint_banner.anchor_left = 0.5
	_hint_banner.anchor_right = 0.5
	_hint_banner.offset_left = -330.0
	_hint_banner.offset_top = 92.0
	_hint_banner.offset_right = 330.0
	_hint_banner.offset_bottom = 124.0
	_hint_banner.visible = false
	_hint_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_banner.add_theme_stylebox_override("panel", _make_panel_style(Color(0.03, 0.06, 0.12, 0.72), Color(0.35, 0.75, 1.0, 0.45)))
	add_child(_hint_banner)

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", Color(0.86, 0.95, 1.0, 0.95))
	_hint_banner.add_child(_hint_label)

	# 4. 右上角键盘技能栏（含元素色块）
	_skill_panel = PanelContainer.new()
	_skill_panel.name = "SkillPanel"
	_skill_panel.anchor_left = 1.0
	_skill_panel.anchor_right = 1.0
	_skill_panel.offset_left = -450.0
	_skill_panel.offset_top = 14.0
	_skill_panel.offset_right = -16.0
	_skill_panel.offset_bottom = 126.0
	_skill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.07, 0.13, 0.84), Color(0.42, 0.85, 1.0, 0.58)))
	add_child(_skill_panel)

	var skill_vbox := VBoxContainer.new()
	skill_vbox.add_theme_constant_override("separation", 5)
	_skill_panel.add_child(skill_vbox)

	var elem_row := HBoxContainer.new()
	elem_row.add_theme_constant_override("separation", 8)
	skill_vbox.add_child(elem_row)

	_elem_swatch = ColorRect.new()
	_elem_swatch.custom_minimum_size = Vector2(18.0, 18.0)
	_elem_swatch.color = ElementalComponent.get_element_color(ElementalComponent.Element.PYRO)
	elem_row.add_child(_elem_swatch)

	_elem_name_label = Label.new()
	_elem_name_label.add_theme_font_size_override("font_size", 13)
	_elem_name_label.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0, 1.0))
	elem_row.add_child(_elem_name_label)

	_skill_label = Label.new()
	_skill_label.add_theme_font_size_override("font_size", 13)
	_skill_label.add_theme_color_override("font_color", Color(0.86, 0.94, 1.0, 0.96))
	skill_vbox.add_child(_skill_label)

	# 5. 底部全键盘按键提示条
	_bottom_hint = Label.new()
	_bottom_hint.anchor_top = 1.0
	_bottom_hint.anchor_bottom = 1.0
	_bottom_hint.anchor_right = 1.0
	_bottom_hint.offset_left = 18.0
	_bottom_hint.offset_top = -34.0
	_bottom_hint.offset_right = -18.0
	_bottom_hint.offset_bottom = -8.0
	_bottom_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bottom_hint.add_theme_font_size_override("font_size", 12)
	_bottom_hint.add_theme_color_override("font_color", Color(0.70, 0.84, 0.96, 0.88))
	_bottom_hint.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 1.0))
	_bottom_hint.add_theme_constant_override("outline_size", 3)
	_bottom_hint.text = "[WASD/方向键] 移动  |  [Space/J] 雷绳(T切换常驻)  |  [Shift/K] 冲刺  |  [Q/U] 插桩  |  [Tab/1-4] 切元素  |  [E/L] 风场  |  [Esc] 暂停  |  [F1/F2/F3] 调试"
	add_child(_bottom_hint)

	# 6. F3 数学与对象池调试面板（默认隐藏，按 F3 显隐）
	_debug_panel = PanelContainer.new()
	_debug_panel.name = "DebugPanel"
	_debug_panel.position = Vector2(16.0, 162.0)
	_debug_panel.visible = false
	_debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.03, 0.06, 0.11, 0.86), Color(0.4, 0.9, 1.0, 0.7)))
	add_child(_debug_panel)

	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 13)
	_debug_label.add_theme_color_override("font_color", Color(0.84, 0.96, 1.0, 1.0))
	_debug_panel.add_child(_debug_label)

	# 7. Esc 暂停覆盖层（100% 全键盘）
	_pause_overlay = Control.new()
	_pause_overlay.name = "PauseOverlay"
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.visible = false
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pause_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.02, 0.05, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(dim)

	var pause_box := PanelContainer.new()
	pause_box.set_anchors_preset(Control.PRESET_CENTER)
	pause_box.offset_left = -210.0
	pause_box.offset_top = -170.0
	pause_box.offset_right = 210.0
	pause_box.offset_bottom = 170.0
	pause_box.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.08, 0.16, 0.96), Color(0.45, 0.85, 1.0, 0.85), 2))
	_pause_overlay.add_child(pause_box)

	var pause_vbox := VBoxContainer.new()
	pause_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_vbox.add_theme_constant_override("separation", 14)
	pause_box.add_child(pause_vbox)

	var pause_title := Label.new()
	pause_title.text = "游戏已暂停  [PAUSED]"
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_title.add_theme_font_size_override("font_size", 24)
	pause_title.add_theme_color_override("font_color", Color(0.85, 0.96, 1.0, 1.0))
	pause_vbox.add_child(pause_title)

	var options := ["继续战斗  (Resume)", "重新开始本局  (Restart)", "返回主菜单  (Return to Title)"]
	for opt in options:
		var btn_panel := PanelContainer.new()
		btn_panel.custom_minimum_size = Vector2(320.0, 44.0)
		pause_vbox.add_child(btn_panel)
		_pause_buttons.append(btn_panel)

		var lbl := Label.new()
		lbl.text = opt
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 16)
		btn_panel.add_child(lbl)
		_pause_button_labels.append(lbl)

	var pause_hint := Label.new()
	pause_hint.text = "[W/S] 或 [↑/↓] 选择  |  [Space/Enter] 确认  |  [Esc] 继续"
	pause_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_hint.add_theme_font_size_override("font_size", 12)
	pause_hint.add_theme_color_override("font_color", Color(0.68, 0.82, 0.96, 0.9))
	pause_vbox.add_child(pause_hint)

	_refresh_pause_selection()


func _make_panel_style(bg: Color, border: Color, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	return sb


func _on_player_health_changed(current: float, maximum: float) -> void:
	_player_hp = current
	_player_max_hp = maxf(1.0, maximum)


func _on_room_loaded(room_index: int, room_name: String, is_boss: bool, is_endless: bool) -> void:
	_room_index = room_index
	_room_name = room_name
	_is_boss_room = is_boss
	_is_endless = is_endless
	if not is_boss:
		_boss_panel.visible = false
	_refresh_upgrade_badges()


func _on_room_cleared(_room_index: int) -> void:
	_refresh_all()


func _on_upgrade_chosen(_upgrade: Resource) -> void:
	_refresh_upgrade_badges()


func _on_boss_spawned(_boss: Node, display_name: String, max_hp: float) -> void:
	_boss_max_hp = maxf(1.0, max_hp)
	_boss_current_hp = _boss_max_hp
	_boss_shield_elem = ElementalComponent.Element.NONE
	_boss_name_label.text = "BOSS · %s" % display_name
	_boss_panel.visible = true
	_refresh_boss_bar()


func _on_boss_health_changed(current: float, maximum: float, shield_element: int) -> void:
	_boss_current_hp = current
	_boss_max_hp = maxf(1.0, maximum)
	_boss_shield_elem = shield_element
	_boss_panel.visible = current > 0.0
	_refresh_boss_bar()


func _on_boss_defeated() -> void:
	_boss_panel.visible = false


func _on_rope_updated(node_count: int, max_nodes: int, turning_deg: float, min_gap: float) -> void:
	_node_count = node_count
	_max_nodes = max_nodes
	_turning_deg = turning_deg
	_min_gap = min_gap


func _on_loop_triggered(
	_polygon: PackedVector2Array,
	quality: float,
	circularity: float,
	closure_ratio: float,
	grade: String,
	multiplier: float,
	duration: float
) -> void:
	_last_circularity = circularity
	_last_loop_summary = "%s | S=%.3f Q=%.3f C=%.3f (x%.1f, %.1fs)" % [
		grade, quality, circularity, closure_ratio, multiplier, duration
	]


func _on_rope_mode_changed(hold_mode: bool) -> void:
	_hold_mode = hold_mode


func _on_rope_cut(_world_pos: Vector2, overheat_duration: float) -> void:
	_rope_overheat_timer = maxf(_rope_overheat_timer, overheat_duration)


func _on_pylon_element_changed(element: int) -> void:
	_loaded_element = element


func _on_reaction_triggered(_pos: Vector2, _id: String, display_name: String, _color: Color, _target: Node) -> void:
	_reaction_count += 1
	_last_reaction_name = display_name


func _on_lunar_bolt_struck(_pos: Vector2, _dmg: float, _is_crit: bool) -> void:
	_lunar_count += 1


func _on_pause_toggled(paused: bool) -> void:
	if not paused and _pause_overlay != null:
		_pause_overlay.visible = false
	_update_pause_visibility(paused)


func _on_game_state_changed(new_state: int) -> void:
	if new_state == GameManager.GameState.DRAFTING and _pause_overlay != null:
		_pause_overlay.visible = false
	_update_pause_visibility(new_state == GameManager.GameState.PAUSED)


func _on_god_mode_changed(_enabled: bool) -> void:
	_refresh_all()


func _update_pause_visibility(paused: bool) -> void:
	if _pause_overlay == null:
		return
	var show_pause := paused and GameManager.current_state == GameManager.GameState.PAUSED
	_pause_overlay.visible = show_pause
	if show_pause:
		_pause_selected_idx = 0
		_refresh_pause_selection()


func _refresh_pause_selection() -> void:
	for i in range(_pause_buttons.size()):
		var is_sel := (i == _pause_selected_idx)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.12, 0.24, 0.38, 0.96) if is_sel else Color(0.05, 0.08, 0.14, 0.85)
		style.border_color = Color(0.55, 1.0, 1.0, 1.0) if is_sel else Color(0.28, 0.40, 0.56, 0.6)
		style.set_border_width_all(2 if is_sel else 1)
		style.set_corner_radius_all(6)
		_pause_buttons[i].add_theme_stylebox_override("panel", style)
		_pause_button_labels[i].add_theme_color_override(
			"font_color",
			Color(0.95, 1.0, 1.0, 1.0) if is_sel else Color(0.70, 0.80, 0.90, 0.9)
		)


func _execute_pause_option(idx: int) -> void:
	match idx:
		0:
			GameManager.toggle_pause()
		1:
			GameManager.start_new_run(GameManager.start_room_index, GameManager.is_endless_mode)
		2:
			GameManager.return_to_title()


func _refresh_upgrade_badges() -> void:
	if _upgrade_row == null:
		return
	for child in _upgrade_row.get_children():
		child.queue_free()

	var seen: Dictionary = {}
	for upg in GameManager.acquired_upgrade_list:
		if upg == null or seen.has(upg.id):
			continue
		seen[upg.id] = true
		var stacks := GameManager.get_upgrade_stacks(upg.id)
		var badge := Label.new()
		badge.text = "[%s]%s" % [upg.icon_tag, "×%d" % stacks if stacks > 1 else ""]
		badge.tooltip_text = "%s: %s" % [upg.title, upg.description]
		badge.add_theme_font_size_override("font_size", 11)
		badge.add_theme_color_override("font_color", upg.accent_color)
		_upgrade_row.add_child(badge)


func _refresh_boss_bar() -> void:
	if _boss_hp_bar != null:
		_boss_hp_bar.max_value = _boss_max_hp
		_boss_hp_bar.value = clampf(_boss_current_hp, 0.0, _boss_max_hp)
	if _boss_shield_label != null:
		if _boss_shield_elem != ElementalComponent.Element.NONE:
			var elem_name := ElementalComponent.get_element_name(_boss_shield_elem)
			_boss_shield_label.text = "🛡 %s元素护盾激活 (65%%减伤) · 触发元素反应或 PERFECT 落雷破盾！" % elem_name
			_boss_shield_label.add_theme_color_override("font_color", ElementalComponent.get_element_color(_boss_shield_elem))
		else:
			_boss_shield_label.text = "HP: %d / %d" % [maxi(0, int(round(_boss_current_hp))), int(round(_boss_max_hp))]
			_boss_shield_label.add_theme_color_override("font_color", Color(0.95, 0.88, 0.96, 0.95))


func _refresh_all() -> void:
	var tree := get_tree()
	var player := tree.get_first_node_in_group("player") if tree != null else null
	if player != null and is_instance_valid(player):
		if "max_health" in player:
			_player_max_hp = maxf(1.0, float(player.get("max_health")))
		if "current_health" in player:
			_player_hp = float(player.get("current_health"))

	if _hp_bar != null:
		_hp_bar.max_value = _player_max_hp
		_hp_bar.value = clampf(_player_hp, 0.0, _player_max_hp)
	if _hp_label != null:
		var god_tag := " [GOD]" if GameManager.god_mode else ""
		_hp_label.text = "%d / %d%s" % [maxi(0, int(round(_player_hp))), int(round(_player_max_hp)), god_tag]

	if _room_label != null:
		var prefix := "ENDLESS · " if _is_endless else ""
		_room_label.text = "%s%s  (Wave %d/%d)" % [prefix, _room_name, _wave_idx, _total_waves]

	var alive_enemies := 0
	if tree != null:
		for n in tree.get_nodes_in_group("enemies"):
			if n != null and is_instance_valid(n) and n.process_mode != Node.PROCESS_MODE_DISABLED:
				alive_enemies += 1
	if _enemy_label != null:
		_enemy_label.text = "剩余敌人: %d   |   击杀: %d   |   用时: %.1fs" % [alive_enemies, GameManager.run_kills, GameManager.run_elapsed_sec]

	_refresh_skill_bar(player)
	if _debug_panel != null and _debug_panel.visible:
		_refresh_debug_panel(tree)


func _refresh_skill_bar(player: Node) -> void:
	if _skill_label == null:
		return
	var active_elem := _loaded_element
	var q_cd := 0.0
	var q_active := 0
	var q_max := 3
	var e_cd := 0.0
	var e_aiming := false
	var e_charges := 1
	var e_max_charges := 1
	var dash_ratio := 0.0

	if player != null and is_instance_valid(player):
		var caster := player.get_node_or_null("PylonCaster") as PylonCaster
		if caster != null:
			active_elem = caster.get_current_element()
			q_cd = caster.cooldown_timer
			q_active = caster.get_active_pylon_count()
			q_max = caster.max_player_pylons
		var wind := player.get_node_or_null("WindSkillSystem") as WindSkillSystem
		if wind != null:
			e_cd = wind.cooldown_timer
			e_aiming = wind.is_aiming()
			if "charges" in wind:
				e_charges = int(wind.get("charges"))
			else:
				e_charges = 1 if e_cd <= 0.01 else 0
			if "max_charges" in wind:
				e_max_charges = int(wind.get("max_charges"))
		if player.has_method("get_dash_cooldown_ratio"):
			dash_ratio = float(player.call("get_dash_cooldown_ratio"))
		var rope := player.get_node_or_null("ArcRopeSystem")
		if rope != null and "_overheat_timer" in rope:
			_rope_overheat_timer = float(rope.get("_overheat_timer"))

	if _elem_swatch != null:
		_elem_swatch.color = ElementalComponent.get_element_color(active_elem)
	if _elem_name_label != null:
		var slot_elems := [
			[ElementalComponent.Element.PYRO, "[1]火"],
			[ElementalComponent.Element.HYDRO, "[2]水"],
			[ElementalComponent.Element.CRYO, "[3]冰"],
			[ElementalComponent.Element.DENDRO, "[4]草"],
		]
		var tokens: Array[String] = []
		for item in slot_elems:
			var eid := int(item[0])
			var lbl := str(item[1])
			tokens.append("▶%s◀" % lbl if eid == active_elem else lbl)
		_elem_name_label.text = "装填: %s" % " ".join(tokens)

	var rope_str := "过热 %.1fs" % _rope_overheat_timer if _rope_overheat_timer > 0.01 else ("按住[T切]" if _hold_mode else "常驻[T切]")
	var dash_str := "就绪" if dash_ratio <= 0.01 else "%d%%" % int(round((1.0 - dash_ratio) * 100.0))
	var q_str := "就绪" if q_cd <= 0.01 else "%.1fs" % q_cd
	var e_str := "瞄准" if e_aiming else ("就绪" if e_charges > 0 else "%.1fs" % e_cd)

	_skill_label.text = (
		"雷绳 [Space/J]: %s (%d/%d)   |   冲刺 [Shift/K]: %s\n" % [rope_str, _node_count, _max_nodes, dash_str]
		+ "插桩 [Q/U]: %s (%d/%d)   |   风场 [E/L]: %s (%d/%d)" % [q_str, q_active, q_max, e_str, e_charges, e_max_charges]
	)


func _refresh_debug_panel(tree: SceneTree) -> void:
	if _debug_label == null:
		return
	var bridge_count := PylonLinkManager.get_active_bridge_count()
	var gap_str := "%.1f px" % _min_gap if _min_gap >= 0.0 else "--"
	var god_str := "ON" if GameManager.god_mode else "OFF"
	var pool_summary := "未挂载 ObjectPool"
	var scene := tree.current_scene if tree != null else null
	if scene != null:
		var pool := scene.get_node_or_null("ObjectPool") as ObjectPool
		if pool != null:
			var stats := pool.get_stats()
			pool_summary = "Active: %d | Pooled: %d | Hits: %d | Misses: %d" % [
				int(stats.get("total_active", 0)),
				int(stats.get("total_pooled", 0)),
				int(stats.get("hits", 0)),
				int(stats.get("misses", 0)),
			]

	_debug_label.text = (
		"【F3 调试与性能面板】 FPS: %d | 节点: %d/%d | God[F2]: %s\n" % [Engine.get_frames_per_second(), _node_count, _max_nodes, god_str]
		+ "转向角: %.1f° | 最小缺口: %s | 圆度 Q: %.3f\n" % [_turning_deg, gap_str, _last_circularity]
		+ "最近闭环: %s\n" % _last_loop_summary
		+ "通道: %d | 反应: %d (%s) | 月雷: %d\n" % [bridge_count, _reaction_count, _last_reaction_name, _lunar_count]
		+ "ObjectPool -> %s" % pool_summary
	)
