class_name HUD
extends CanvasLayer
## 战斗 HUD、Boss 血条与护盾条、左下方形技能栏（含元素菱形与连杀）、Esc 暂停菜单与 F3 对象池调试面板（100% 全键盘操作）。

const UI := preload("res://scenes/ui/UITheme.gd")
const SkillSlot := preload("res://scenes/ui/HudSkillSlot.gd")
const ElementGem := preload("res://scenes/ui/HudElementGem.gd")

var _status_panel: PanelContainer
var _hp_frame: Panel
var _hp_lag_bar: ProgressBar
var _hp_bar: ProgressBar
var _hp_label: Label
var _room_label: Label
var _wave_label: Label
var _enemy_label: Label
var _bridge_label: Label
var _upgrade_row: HFlowContainer

var _hint_banner: PanelContainer
var _hint_label: Label

var _boss_panel: VBoxContainer
var _boss_name_label: Label
var _boss_frame: Panel
var _boss_hp_bar: ProgressBar
var _boss_shield_label: Label

var _skill_panel: HBoxContainer
var _slot_rope: Control
var _slot_dash: Control
var _slot_pylon: Control
var _slot_wind: Control
var _elem_gems: Array[Dictionary] = []
var _elem_name_label: Label
var _keycap_nodes: Array[Control] = []

var _audio_status_label: Label
var _kill_streak_label: Label
var _bottom_hint: Label

static var _skill_panel_collapsed: bool = false

var _debug_panel: PanelContainer
var _debug_label: Label

var _pause_overlay: Control
var _pause_buttons: Array[PanelContainer] = []
var _pause_button_labels: Array[Label] = []
var _pause_selected_idx: int = 0

# 实时状态缓存
var _player_hp: float = 100.0
var _player_max_hp: float = 100.0
var _hp_lag_value: float = 100.0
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
var _rope_overheat_max: float = 1.0
var _is_audio_muted: bool = false
var _last_audio_muted: int = -1
var _last_elem_shown: int = -1
var _last_streak: int = 0
var _streak_tween: Tween = null

var _boss_max_hp: float = 2400.0
var _boss_current_hp: float = 2400.0
var _boss_shield_elem: int = ElementalComponent.Element.NONE
var _boss_fill_elem: int = -999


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
	EventBus.audio_mute_changed.connect(_on_audio_mute_changed)

	_sync_initial_audio_state()
	_sync_initial_player_hp()
	if GameManager != null:
		_hold_mode = GameManager.rope_hold_mode
	_refresh_upgrade_badges()
	_refresh_all()


func _process(delta: float) -> void:
	if _rope_overheat_timer > 0.0 and not GameManager.is_paused:
		_rope_overheat_timer = maxf(0.0, _rope_overheat_timer - delta)
	if _player_hp >= _hp_lag_value:
		_hp_lag_value = _player_hp
	else:
		_hp_lag_value = lerpf(_hp_lag_value, _player_hp, 1.0 - exp(-4.0 * delta))
	_refresh_all()


func _input(event: InputEvent) -> void:
	var vp := get_viewport()
	if event.is_action_pressed("toggle_debug"):
		if vp != null:
			vp.set_input_as_handled()
		if _debug_panel != null:
			_debug_panel.visible = not _debug_panel.visible
			if _debug_panel.visible:
				_refresh_debug_panel(get_tree())
		return

	if event is InputEventKey:
		var fold_ev := event as InputEventKey
		if fold_ev.pressed and not fold_ev.echo and fold_ev.keycode == KEY_H:
			if vp != null:
				vp.set_input_as_handled()
			toggle_skill_panel()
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
				_play_ui_sfx("ui_move")
				_refresh_pause_selection()
			elif key_ev.is_action_pressed("move_down") or key_ev.is_action_pressed("ui_down") or key_ev.keycode == KEY_S or key_ev.keycode == KEY_DOWN:
				if vp != null:
					vp.set_input_as_handled()
				_pause_selected_idx = (_pause_selected_idx + 1) % _pause_buttons.size()
				_play_ui_sfx("ui_move")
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


func toggle_skill_panel() -> void:
	_skill_panel_collapsed = not _skill_panel_collapsed
	_apply_skill_panel_fold_state()
	_play_ui_sfx("ui_move")


func is_skill_panel_collapsed() -> bool:
	return _skill_panel_collapsed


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
			_player_max_hp = maxf(1.0, float(player.get("max_health")))
		if "current_health" in player:
			_player_hp = float(player.get("current_health"))
	_hp_lag_value = _player_hp


func _build_ui() -> void:
	# 1. 左上角玩家生命区（无外框，块状墨线血条 + 掉血拖尾）
	_status_panel = PanelContainer.new()
	_status_panel.name = "StatusPanel"
	_status_panel.position = Vector2(20.0, 16.0)
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_status_panel)

	var status_vbox := VBoxContainer.new()
	status_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_vbox.add_theme_constant_override("separation", 5)
	_status_panel.add_child(status_vbox)

	var room_row := HBoxContainer.new()
	room_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_row.add_theme_constant_override("separation", 10)
	status_vbox.add_child(room_row)

	_room_label = UI.make_label("", 16, UI.GOLD, 4, true)
	room_row.add_child(_room_label)

	_wave_label = UI.make_label("", 12, UI.TEXT_DIM, 3)
	_wave_label.size_flags_vertical = Control.SIZE_SHRINK_END
	room_row.add_child(_wave_label)

	var hp_stack := Control.new()
	hp_stack.custom_minimum_size = Vector2(260.0, 22.0)
	hp_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_vbox.add_child(hp_stack)

	_hp_frame = Panel.new()
	_hp_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_frame.add_theme_stylebox_override("panel", UI.bar_frame_style(UI.HP_BACK))
	hp_stack.add_child(_hp_frame)

	_hp_lag_bar = ProgressBar.new()
	_hp_lag_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_lag_bar.offset_left = 2.0
	_hp_lag_bar.offset_top = 2.0
	_hp_lag_bar.offset_right = -2.0
	_hp_lag_bar.offset_bottom = -2.0
	_hp_lag_bar.show_percentage = false
	_hp_lag_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_lag_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_hp_lag_bar.add_theme_stylebox_override("fill", UI.bar_fill_style(UI.HP_LAG))
	hp_stack.add_child(_hp_lag_bar)

	_hp_bar = ProgressBar.new()
	_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_bar.offset_left = 2.0
	_hp_bar.offset_top = 2.0
	_hp_bar.offset_right = -2.0
	_hp_bar.offset_bottom = -2.0
	_hp_bar.show_percentage = false
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_hp_bar.add_theme_stylebox_override("fill", UI.bar_fill_style(UI.HP))
	hp_stack.add_child(_hp_bar)

	_hp_label = UI.make_label("", 12, UI.TEXT, 4)
	_hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_stack.add_child(_hp_label)

	_enemy_label = UI.make_label("", 12, UI.TEXT_DIM, 3)
	status_vbox.add_child(_enemy_label)

	_bridge_label = UI.make_label("", 12, Color(0.55, 0.72, 0.62, 1.0), 3)
	_bridge_label.visible = false
	status_vbox.add_child(_bridge_label)

	_upgrade_row = HFlowContainer.new()
	_upgrade_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_upgrade_row.add_theme_constant_override("h_separation", 6)
	_upgrade_row.add_theme_constant_override("v_separation", 4)
	status_vbox.add_child(_upgrade_row)

	# 2. 顶部居中 Boss 血条与护盾条
	_boss_panel = VBoxContainer.new()
	_boss_panel.name = "BossPanel"
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.offset_left = -280.0
	_boss_panel.offset_top = 18.0
	_boss_panel.offset_right = 280.0
	_boss_panel.offset_bottom = 84.0
	_boss_panel.visible = false
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_theme_constant_override("separation", 4)
	add_child(_boss_panel)

	_boss_name_label = UI.make_label("", 18, UI.TEXT, 4, true)
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_panel.add_child(_boss_name_label)

	var boss_stack := Control.new()
	boss_stack.custom_minimum_size = Vector2(560.0, 14.0)
	boss_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_child(boss_stack)

	_boss_frame = Panel.new()
	_boss_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boss_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_frame.add_theme_stylebox_override("panel", UI.bar_frame_style(UI.HP_BACK))
	boss_stack.add_child(_boss_frame)

	_boss_hp_bar = ProgressBar.new()
	_boss_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boss_hp_bar.offset_left = 2.0
	_boss_hp_bar.offset_top = 2.0
	_boss_hp_bar.offset_right = -2.0
	_boss_hp_bar.offset_bottom = -2.0
	_boss_hp_bar.show_percentage = false
	_boss_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_boss_hp_bar.add_theme_stylebox_override("fill", UI.bar_fill_style(UI.BOSS_HP))
	boss_stack.add_child(_boss_hp_bar)

	_boss_shield_label = UI.make_label("", 12, UI.TEXT_DIM, 3)
	_boss_shield_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_panel.add_child(_boss_shield_label)

	# 3. 顶部房间教学引导条（自适应宽度，仅上下细铜线）
	_hint_banner = PanelContainer.new()
	_hint_banner.anchor_left = 0.5
	_hint_banner.anchor_right = 0.5
	_hint_banner.offset_left = 0.0
	_hint_banner.offset_top = 18.0
	_hint_banner.offset_right = 0.0
	_hint_banner.offset_bottom = 18.0
	_hint_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_banner.grow_vertical = Control.GROW_DIRECTION_END
	_hint_banner.visible = false
	_hint_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_hint_banner.add_theme_stylebox_override("panel", hint_sb)
	add_child(_hint_banner)

	_hint_label = UI.make_label("", 13, UI.TEXT, 3)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.custom_minimum_size = Vector2(380.0, 0.0)
	_hint_banner.add_child(_hint_label)

	# 4. 左下角技能槽 + 元素菱形指示器
	_skill_panel = HBoxContainer.new()
	_skill_panel.name = "SkillPanel"
	_skill_panel.anchor_top = 1.0
	_skill_panel.anchor_bottom = 1.0
	_skill_panel.offset_left = 20.0
	_skill_panel.offset_top = -16.0
	_skill_panel.offset_right = 420.0
	_skill_panel.offset_bottom = -16.0
	_skill_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_panel.add_theme_constant_override("separation", 10)
	add_child(_skill_panel)

	_slot_rope = SkillSlot.new()
	_slot_rope.call("setup", "雷绳", "Space", ElementalComponent.get_element_color(ElementalComponent.Element.ELECTRO))
	_skill_panel.add_child(_slot_rope)

	_slot_dash = SkillSlot.new()
	_slot_dash.call("setup", "冲刺", "Shift", UI.TEXT)
	_skill_panel.add_child(_slot_dash)

	_slot_pylon = SkillSlot.new()
	_slot_pylon.call("setup", "插桩", "Q", ElementalComponent.get_element_color(ElementalComponent.Element.PYRO))
	_skill_panel.add_child(_slot_pylon)

	_slot_wind = SkillSlot.new()
	_slot_wind.call("setup", "风场", "E", ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO))
	_skill_panel.add_child(_slot_wind)

	var skill_gap := Control.new()
	skill_gap.custom_minimum_size = Vector2(14.0, 0.0)
	skill_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_panel.add_child(skill_gap)

	var elem_vbox := VBoxContainer.new()
	elem_vbox.size_flags_vertical = Control.SIZE_SHRINK_END
	elem_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elem_vbox.add_theme_constant_override("separation", 4)
	_skill_panel.add_child(elem_vbox)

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
		_elem_gems.append({"id": eid, "gem": gem})

	var elem_meta_row := HBoxContainer.new()
	elem_meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elem_meta_row.add_theme_constant_override("separation", 6)
	elem_vbox.add_child(elem_meta_row)

	_elem_name_label = UI.make_label("", 13, UI.TEXT, 3, true)
	elem_meta_row.add_child(_elem_name_label)

	var elem_keycap := UI.make_keycap("Tab/1-4", 10)
	elem_meta_row.add_child(elem_keycap)
	_keycap_nodes.append(elem_keycap)

	# 5. 左下技能栏上方：连杀提示
	_kill_streak_label = UI.make_label("", 20, UI.GOLD, 5, true)
	_kill_streak_label.anchor_top = 1.0
	_kill_streak_label.anchor_bottom = 1.0
	_kill_streak_label.offset_left = 20.0
	_kill_streak_label.offset_top = -150.0
	_kill_streak_label.offset_right = 240.0
	_kill_streak_label.offset_bottom = -116.0
	_kill_streak_label.visible = false
	add_child(_kill_streak_label)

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
	add_child(br_vbox)

	_audio_status_label = UI.make_label("", 11, UI.TEXT_FAINT, 3)
	_audio_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	br_vbox.add_child(_audio_status_label)

	_bottom_hint = UI.make_label("[Esc] 暂停   [T] 雷绳常驻   [H] 精简", 11, UI.TEXT_FAINT, 3)
	_bottom_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	br_vbox.add_child(_bottom_hint)

	_apply_skill_panel_fold_state()

	# 7. F3 数学与对象池调试面板（默认隐藏，按 F3 显隐）
	_debug_panel = PanelContainer.new()
	_debug_panel.name = "DebugPanel"
	_debug_panel.position = Vector2(20.0, 210.0)
	_debug_panel.visible = false
	_debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_panel.add_theme_stylebox_override("panel", UI.panel_style())
	add_child(_debug_panel)

	_debug_label = UI.make_label("", 12, UI.TEXT)
	_debug_panel.add_child(_debug_label)

	# 8. Esc 暂停覆盖层（100% 全键盘，哈迪斯式暗金无框带）
	_pause_overlay = Control.new()
	_pause_overlay.name = "PauseOverlay"
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.visible = false
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pause_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.DIM_BACKDROP
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(dim)

	_pause_overlay.add_child(UI.make_vignette())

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
	_pause_overlay.add_child(pause_vbox)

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
		_pause_buttons.append(btn_panel)

		var lbl := UI.make_label(opt, 18, UI.TEXT_DIM, 3, true)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		btn_panel.add_child(lbl)
		_pause_button_labels.append(lbl)

	pause_vbox.add_child(UI.make_divider(280.0))

	var pause_hints := UI.make_hint_row([["W/S", "选择"], ["Space", "确认"], ["Esc", "继续"]])
	pause_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_vbox.add_child(pause_hints)

	var debug_hint := UI.make_label("调试  F1 跳关 · F2 无敌 · F3 数据面板", 11, UI.TEXT_FAINT)
	debug_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_vbox.add_child(debug_hint)

	_refresh_pause_selection()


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
	_boss_name_label.text = "—  %s  —" % display_name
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
	_rope_overheat_max = maxf(0.01, overheat_duration)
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


func _on_audio_mute_changed(muted: bool) -> void:
	_is_audio_muted = muted
	_refresh_audio_and_streak()


func _get_audio_manager() -> Node:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("AudioManager")


func _play_ui_sfx(sfx_id: String) -> void:
	var am := _get_audio_manager()
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", sfx_id)


func _sync_initial_audio_state() -> void:
	var am := _get_audio_manager()
	if am != null and am.has_method("is_muted"):
		_is_audio_muted = bool(am.call("is_muted"))
	else:
		_is_audio_muted = false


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
		_pause_buttons[i].add_theme_stylebox_override("panel", UI.band_style(is_sel))
		_pause_button_labels[i].add_theme_font_size_override("font_size", 20 if is_sel else 18)
		_pause_button_labels[i].add_theme_color_override(
			"font_color",
			UI.GOLD if is_sel else UI.TEXT_DIM
		)


func _execute_pause_option(idx: int) -> void:
	_play_ui_sfx("ui_confirm")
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
		_upgrade_row.add_child(UI.make_upgrade_chip(upg, stacks, false))


func _refresh_boss_bar() -> void:
	if _boss_hp_bar != null:
		_boss_hp_bar.max_value = _boss_max_hp
		_boss_hp_bar.value = clampf(_boss_current_hp, 0.0, _boss_max_hp)

	if _boss_shield_elem != _boss_fill_elem:
		_boss_fill_elem = _boss_shield_elem
		if _boss_shield_elem != ElementalComponent.Element.NONE:
			var elem_col := ElementalComponent.get_element_color(_boss_shield_elem)
			if _boss_hp_bar != null:
				_boss_hp_bar.add_theme_stylebox_override(
					"fill",
					UI.bar_fill_style(elem_col.lerp(Color(0.5, 0.5, 0.5), 0.25))
				)
			if _boss_frame != null:
				var frame_sb := UI.bar_frame_style(UI.HP_BACK)
				frame_sb.border_color = elem_col.darkened(0.2)
				_boss_frame.add_theme_stylebox_override("panel", frame_sb)
		else:
			if _boss_hp_bar != null:
				_boss_hp_bar.add_theme_stylebox_override("fill", UI.bar_fill_style(UI.BOSS_HP))
			if _boss_frame != null:
				_boss_frame.add_theme_stylebox_override("panel", UI.bar_frame_style(UI.HP_BACK))

	if _boss_shield_label != null:
		if _boss_shield_elem != ElementalComponent.Element.NONE:
			var elem_name := ElementalComponent.get_element_name(_boss_shield_elem)
			_boss_shield_label.text = "%s盾 · 减伤65%% · 元素反应或 PERFECT 落雷破盾" % elem_name
			_boss_shield_label.add_theme_font_size_override("font_size", 12)
			_boss_shield_label.add_theme_color_override("font_color", ElementalComponent.get_element_color(_boss_shield_elem))
		else:
			_boss_shield_label.text = "%d / %d" % [maxi(0, int(round(_boss_current_hp))), int(round(_boss_max_hp))]
			_boss_shield_label.add_theme_font_size_override("font_size", 11)
			_boss_shield_label.add_theme_color_override("font_color", UI.TEXT_DIM)


func _refresh_all() -> void:
	var tree := get_tree()
	var player := tree.get_first_node_in_group("player") if tree != null else null
	if player != null and is_instance_valid(player):
		if "max_health" in player:
			_player_max_hp = maxf(1.0, float(player.get("max_health")))
		if "current_health" in player:
			_player_hp = float(player.get("current_health"))

	if _hp_lag_bar != null:
		_hp_lag_bar.max_value = _player_max_hp
		_hp_lag_bar.value = clampf(_hp_lag_value, 0.0, _player_max_hp)
	if _hp_bar != null:
		_hp_bar.max_value = _player_max_hp
		_hp_bar.value = clampf(_player_hp, 0.0, _player_max_hp)
	if _hp_label != null:
		var god_tag := "  GOD" if GameManager.god_mode else ""
		_hp_label.text = "%d / %d%s" % [maxi(0, int(round(_player_hp))), int(round(_player_max_hp)), god_tag]

	if _room_label != null:
		var prefix := "无尽 · " if _is_endless else ""
		_room_label.text = "%s%s" % [prefix, _room_name]
	if _wave_label != null:
		_wave_label.text = "首领战" if _is_boss_room else "第 %d/%d 波" % [_wave_idx, _total_waves]

	var alive_enemies := 0
	if tree != null:
		for n in tree.get_nodes_in_group("enemies"):
			if n != null and is_instance_valid(n) and n.process_mode != Node.PROCESS_MODE_DISABLED:
				alive_enemies += 1
	if _enemy_label != null:
		_enemy_label.text = "剩余 %d  ·  击杀 %d  ·  %s" % [alive_enemies, GameManager.run_kills, UI.fmt_time(GameManager.run_elapsed_sec)]

	var bridge_count := PylonLinkManager.get_active_bridge_count()
	if _bridge_label != null:
		_bridge_label.visible = bridge_count > 0
		if bridge_count > 0:
			_bridge_label.text = "激活通道: %d" % bridge_count

	if _hint_banner != null and _boss_panel != null:
		_hint_banner.offset_top = 92.0 if _boss_panel.visible else 18.0

	_refresh_skill_bar(player)
	_refresh_audio_and_streak()
	if _debug_panel != null and _debug_panel.visible:
		_refresh_debug_panel(tree)


func _apply_skill_panel_fold_state() -> void:
	var show_caps := not _skill_panel_collapsed
	for slot in [_slot_rope, _slot_dash, _slot_pylon, _slot_wind]:
		if slot != null:
			slot.set("show_keycap", show_caps)
	for cap in _keycap_nodes:
		if cap != null and is_instance_valid(cap):
			cap.visible = show_caps
	if _enemy_label != null:
		_enemy_label.visible = show_caps
	if _bottom_hint != null:
		_bottom_hint.text = "[H] 展开提示" if _skill_panel_collapsed else "[Esc] 暂停   [T] 雷绳常驻   [H] 精简"


func _refresh_audio_and_streak() -> void:
	var am := _get_audio_manager()
	if am != null and am.has_method("is_muted"):
		_is_audio_muted = bool(am.call("is_muted"))

	var muted_int := 1 if _is_audio_muted else 0
	if _audio_status_label != null and muted_int != _last_audio_muted:
		_last_audio_muted = muted_int
		if _is_audio_muted:
			_audio_status_label.text = "[M] 静音"
			_audio_status_label.add_theme_color_override("font_color", UI.DANGER.darkened(0.15))
		else:
			_audio_status_label.text = "[M] 音效: 开"
			_audio_status_label.add_theme_color_override("font_color", UI.TEXT_FAINT)

	var streak := 0
	if am != null and am.has_method("get_kill_streak"):
		streak = int(am.call("get_kill_streak"))
	if _kill_streak_label != null:
		_kill_streak_label.visible = streak >= 2
		if streak >= 2:
			if streak != _last_streak:
				_kill_streak_label.text = "连杀 ×%d" % streak
				if streak > _last_streak:
					if _streak_tween != null and _streak_tween.is_valid():
						_streak_tween.kill()
					_kill_streak_label.pivot_offset = _kill_streak_label.size * 0.5
					_kill_streak_label.scale = Vector2(1.25, 1.25)
					_streak_tween = create_tween()
					_streak_tween.tween_property(_kill_streak_label, "scale", Vector2.ONE, 0.15).set_ease(Tween.EASE_OUT)
	_last_streak = streak


func _refresh_skill_bar(player: Node) -> void:
	var active_elem := _loaded_element
	var q_cd := 0.0
	var q_max_cd := 3.5
	var q_active := 0
	var q_max := 3
	var e_cd := 0.0
	var e_max_cd := 4.0
	var e_aiming := false
	var e_charges := 1
	var e_max_charges := 1
	var dash_ratio := 0.0

	if player != null and is_instance_valid(player):
		var caster := player.get_node_or_null("PylonCaster") as PylonCaster
		if caster != null:
			active_elem = caster.get_current_element()
			q_cd = caster.cooldown_timer
			q_max_cd = maxf(0.01, caster.cast_cooldown)
			q_active = caster.get_active_pylon_count()
			q_max = caster.max_player_pylons
		var wind := player.get_node_or_null("WindSkillSystem") as WindSkillSystem
		if wind != null:
			e_cd = wind.cooldown_timer
			if "cooldown" in wind:
				e_max_cd = maxf(0.01, float(wind.get("cooldown")))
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
			if _rope_overheat_timer > _rope_overheat_max:
				_rope_overheat_max = _rope_overheat_timer

	if _slot_rope != null:
		var overheat := _rope_overheat_timer > 0.01
		var rope_cd := (_rope_overheat_timer / maxf(0.01, _rope_overheat_max)) if overheat else 0.0
		var rope_status := ("%.1f" % _rope_overheat_timer) if overheat else ""
		var rope_corner := ("%d" % _node_count) if _node_count > 0 else ("常驻" if not _hold_mode else "")
		var rope_mode := 2 if overheat else (1 if _node_count > 0 else 0)
		_slot_rope.call("set_state", rope_cd, rope_status, rope_corner, 0, 0, rope_mode, ElementalComponent.get_element_color(ElementalComponent.Element.ELECTRO))

	if _slot_dash != null:
		_slot_dash.call("set_state", dash_ratio, "", "", 0, 0, 0, UI.TEXT)

	var elem_col := ElementalComponent.get_element_color(active_elem)
	if _slot_pylon != null:
		var pylon_cd := (q_cd / q_max_cd) if q_cd > 0.01 else 0.0
		var pylon_status := ("%.1f" % q_cd) if q_cd > 0.01 else ""
		_slot_pylon.call("set_state", pylon_cd, pylon_status, "", q_active, q_max, 0, elem_col)

	if _slot_wind != null:
		var wind_cd := (e_cd / e_max_cd) if (e_charges <= 0 and e_cd > 0.01) else 0.0
		var wind_status := ("%.1f" % e_cd) if (e_charges <= 0 and e_cd > 0.01) else ""
		var wind_pips_filled := e_charges if e_max_charges > 1 else 0
		var wind_pips_total := e_max_charges if e_max_charges > 1 else 0
		var wind_mode := 1 if e_aiming else 0
		_slot_wind.call("set_state", wind_cd, wind_status, "", wind_pips_filled, wind_pips_total, wind_mode, ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO))

	for entry in _elem_gems:
		var gem: Control = entry["gem"]
		if gem != null:
			gem.call("set_active", int(entry["id"]) == active_elem)

	if _elem_name_label != null and active_elem != _last_elem_shown:
		_last_elem_shown = active_elem
		_elem_name_label.text = ElementalComponent.get_element_name(active_elem)
		_elem_name_label.add_theme_color_override("font_color", elem_col)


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

	var vfx_summary := "未挂载 VFXManager"
	if tree != null and tree.root != null:
		var vfx_mgr := tree.root.get_node_or_null("VFXManager")
		if vfx_mgr != null and vfx_mgr.has_method("get_debug_stats"):
			var vfx_stats: Dictionary = vfx_mgr.call("get_debug_stats")
			vfx_summary = "FX: %d (峰值 %d) | Decal: %d/24 (峰值 %d) | Shard: %d/96 (峰值 %d) | Ring: %d/18" % [
				int(vfx_stats.get("active_fx", 0)),
				int(vfx_stats.get("peak_fx", 0)),
				int(vfx_stats.get("active_decals", 0)),
				int(vfx_stats.get("peak_decals", 0)),
				int(vfx_stats.get("active_shards", 0)),
				int(vfx_stats.get("peak_shards", 0)),
				int(vfx_stats.get("active_burst_rings", 0)),
			]

	_debug_label.text = (
		"【F3 调试与性能面板】 FPS: %d | 节点: %d/%d | God[F2]: %s\n" % [Engine.get_frames_per_second(), _node_count, _max_nodes, god_str]
		+ "转向角: %.1f° | 最小缺口: %s | 圆度 Q: %.3f\n" % [_turning_deg, gap_str, _last_circularity]
		+ "最近闭环: %s\n" % _last_loop_summary
		+ "通道: %d | 反应: %d (%s) | 月雷: %d\n" % [bridge_count, _reaction_count, _last_reaction_name, _lunar_count]
		+ "ObjectPool -> %s\n" % pool_summary
		+ "VFX池 -> %s" % vfx_summary
	)
