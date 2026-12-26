class_name DebugOverlay
extends CanvasLayer
## Stage 1/2 调试与战术 HUD：数学调试面板（F3 显隐）、常驻技能栏（装填元素/Q/E/Shift/God/Pause）及全键位提示。

const UI := preload("res://scenes/ui/UITheme.gd")
const KeybindModalScript := preload("res://scenes/ui/KeybindSettingsModal.gd")
const _SLOT_ELEM_IDS: Array[int] = [
	ElementalComponent.Element.PYRO,
	ElementalComponent.Element.HYDRO,
	ElementalComponent.Element.CRYO,
	ElementalComponent.Element.DENDRO,
]
const _SLOT_ELEM_LABELS: Array[String] = [
	"[1]火",
	"[2]水",
	"[3]冰",
	"[4]草",
]

var _panel: PanelContainer
var _info_label: Label
var _action_bar: PanelContainer
var _action_label: Label
var _pause_backdrop: ColorRect
var _pause_banner: PanelContainer
var _pause_label: Label
var _pause_buttons: Array[PanelContainer] = []
var _pause_button_labels: Array[Label] = []
var _pause_selected_idx: int = 0
var _settings_modal: Control = null
var _hint_strip: PanelContainer = null
var _hint_label: Label

var _hold_mode: bool = true
var _node_count: int = 0
var _max_nodes: int = 30
var _turning_deg: float = 0.0
var _min_gap: float = -1.0
var _last_loop_summary: String = "尚未触发闭合落雷（绕怪画圈试试！）"
var _kill_count: int = 0

var _loaded_element: int = ElementalComponent.Element.PYRO
var _reaction_count: int = 0
var _last_reaction_name: String = "无"
var _lunar_count: int = 0
var _cached_player: Node = null
var _slot_tokens: Array[String] = ["", "", "", ""]
var _last_act_inited: bool = false
var _last_act_elem: int = -999
var _last_act_q_str: String = ""
var _last_act_q_active: int = -1
var _last_act_q_max: int = -1
var _last_act_e_str: String = ""
var _last_act_dash_str: String = ""
var _last_act_god: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_build_ui()

	EventBus.rope_updated.connect(_on_rope_updated)
	EventBus.loop_triggered.connect(_on_loop_triggered)
	EventBus.rope_mode_changed.connect(_on_rope_mode_changed)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.pylon_element_changed.connect(_on_pylon_element_changed)
	EventBus.reaction_triggered.connect(_on_reaction_triggered)
	EventBus.lunar_bolt_struck.connect(_on_lunar_bolt_struck)
	EventBus.pause_toggled.connect(_on_pause_toggled)
	EventBus.god_mode_changed.connect(_on_god_mode_changed)
	EventBus.keybinds_changed.connect(_on_keybinds_changed)
	visibility_changed.connect(_on_visibility_changed)
	if GameManager != null:
		_hold_mode = GameManager.rope_hold_mode
	_refresh_text()


func toggle_debug() -> void:
	if _panel != null:
		_panel.visible = not _panel.visible
		if _panel.visible:
			_refresh_text()


func _on_visibility_changed() -> void:
	if visible and _panel != null and _panel.visible:
		_refresh_text()


func _input(event: InputEvent) -> void:
	if _settings_modal != null and _settings_modal.visible:
		return
	if _pause_banner != null and _pause_banner.visible:
		if event is InputEventKey:
			var key_ev := event as InputEventKey
			if not key_ev.pressed or key_ev.echo:
				return
			var vp := get_viewport()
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
			elif key_ev.keycode == KEY_O:
				if vp != null:
					vp.set_input_as_handled()
				open_keybind_settings()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		toggle_debug()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	_refresh_text()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(16.0, 14.0)
	_panel.focus_mode = Control.FOCUS_NONE
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dbg_sb := StyleBoxFlat.new()
	dbg_sb.bg_color = Color(0.060, 0.052, 0.076, 0.86)
	dbg_sb.border_color = Color(UI.FRAME.r, UI.FRAME.g, UI.FRAME.b, 0.65)
	dbg_sb.set_border_width_all(1)
	dbg_sb.border_width_top = 2
	dbg_sb.set_corner_radius_all(4)
	dbg_sb.content_margin_left = 14.0
	dbg_sb.content_margin_right = 14.0
	dbg_sb.content_margin_top = 10.0
	dbg_sb.content_margin_bottom = 10.0
	dbg_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	dbg_sb.shadow_size = 6
	dbg_sb.shadow_offset = Vector2(0.0, 2.0)
	_panel.add_theme_stylebox_override("panel", dbg_sb)
	add_child(_panel)

	_info_label = UI.make_label("", 13, UI.TEXT, 2)
	_info_label.focus_mode = Control.FOCUS_NONE
	_panel.add_child(_info_label)

	# 右上角常驻 Stage 2 技能与状态栏
	_action_bar = PanelContainer.new()
	_action_bar.anchor_left = 1.0
	_action_bar.anchor_right = 1.0
	_action_bar.offset_left = -430.0
	_action_bar.offset_top = 14.0
	_action_bar.offset_right = -16.0
	_action_bar.offset_bottom = 112.0
	_action_bar.focus_mode = Control.FOCUS_NONE
	_action_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var act_sb := StyleBoxFlat.new()
	act_sb.bg_color = Color(0.062, 0.054, 0.078, 0.88)
	act_sb.border_color = Color(UI.GOLD_DIM.r, UI.GOLD_DIM.g, UI.GOLD_DIM.b, 0.72)
	act_sb.set_border_width_all(1)
	act_sb.border_width_top = 2
	act_sb.set_corner_radius_all(4)
	act_sb.content_margin_left = 14.0
	act_sb.content_margin_right = 14.0
	act_sb.content_margin_top = 10.0
	act_sb.content_margin_bottom = 10.0
	act_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	act_sb.shadow_size = 6
	act_sb.shadow_offset = Vector2(0.0, 2.0)
	_action_bar.add_theme_stylebox_override("panel", act_sb)
	add_child(_action_bar)

	_action_label = UI.make_label("", 13, UI.TEXT, 2)
	_action_label.focus_mode = Control.FOCUS_NONE
	_action_bar.add_child(_action_label)

	# 暂停半透明遮罩与可导航暂停菜单（兼容 _pause_banner / _pause_label 属性 + 鼠标悬停点击）
	_pause_backdrop = ColorRect.new()
	_pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_backdrop.color = UI.DIM_BACKDROP
	_pause_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_backdrop.visible = GameManager.is_paused
	add_child(_pause_backdrop)

	_pause_banner = PanelContainer.new()
	_pause_banner.anchor_left = 0.5
	_pause_banner.anchor_right = 0.5
	_pause_banner.anchor_top = 0.5
	_pause_banner.anchor_bottom = 0.5
	_pause_banner.offset_left = -210.0
	_pause_banner.offset_top = -182.0
	_pause_banner.offset_right = 210.0
	_pause_banner.offset_bottom = 182.0
	_pause_banner.visible = GameManager.is_paused
	_pause_banner.focus_mode = Control.FOCUS_NONE
	_pause_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_banner.add_theme_stylebox_override("panel", UI.modal_frame_style(UI.GOLD_DIM, 24.0))
	add_child(_pause_banner)

	var pause_vbox := VBoxContainer.new()
	pause_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_vbox.add_theme_constant_override("separation", 10)
	_pause_banner.add_child(pause_vbox)

	_pause_label = UI.make_label("已暂停 · 自由训练场", 26, UI.GOLD_BRIGHT, 5, true)
	_pause_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_vbox.add_child(_pause_label)

	pause_vbox.add_child(UI.make_divider(320.0, UI.FRAME))

	_pause_buttons.clear()
	_pause_button_labels.clear()
	var opt_texts := ["继续训练", "重置训练场", "返回主菜单", "按键与设置"]
	for i in range(opt_texts.size()):
		var btn_panel := PanelContainer.new()
		btn_panel.focus_mode = Control.FOCUS_NONE
		btn_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		btn_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn_panel.custom_minimum_size = Vector2(300.0, 42.0)
		btn_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var opt_idx := i
		btn_panel.mouse_entered.connect(func() -> void:
			_on_pause_btn_hovered(opt_idx)
		)
		btn_panel.gui_input.connect(func(ev: InputEvent) -> void:
			_on_pause_btn_gui_input(ev, opt_idx)
		)
		var btn_lbl := UI.make_label(opt_texts[i], 18, UI.TEXT_DIM, 3, true)
		btn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		btn_panel.add_child(btn_lbl)
		pause_vbox.add_child(btn_panel)
		_pause_buttons.append(btn_panel)
		_pause_button_labels.append(btn_lbl)

	pause_vbox.add_child(UI.make_divider(320.0, UI.FRAME_DIM))

	var pause_hints := UI.make_hint_row([["W/S", "选择"], ["Space", "确认"], ["Esc", "继续"]])
	pause_hints.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_vbox.add_child(pause_hints)
	_refresh_pause_selection()

	var hint_strip := PanelContainer.new()
	hint_strip.anchor_left = 0.5
	hint_strip.anchor_right = 0.5
	hint_strip.anchor_top = 1.0
	hint_strip.anchor_bottom = 1.0
	hint_strip.offset_left = 0.0
	hint_strip.offset_top = -46.0
	hint_strip.offset_right = 0.0
	hint_strip.offset_bottom = -12.0
	hint_strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var strip_sb := StyleBoxFlat.new()
	strip_sb.bg_color = Color(0.058, 0.050, 0.074, 0.82)
	strip_sb.border_color = Color(UI.FRAME.r, UI.FRAME.g, UI.FRAME.b, 0.55)
	strip_sb.set_border_width_all(1)
	strip_sb.border_width_top = 2
	strip_sb.set_corner_radius_all(4)
	strip_sb.content_margin_left = 16.0
	strip_sb.content_margin_right = 16.0
	strip_sb.content_margin_top = 6.0
	strip_sb.content_margin_bottom = 6.0
	hint_strip.add_theme_stylebox_override("panel", strip_sb)
	add_child(hint_strip)
	_hint_strip = hint_strip
	_rebuild_hint_strip()
	_hint_label = null

	_settings_modal = KeybindModalScript.new()
	add_child(_settings_modal)


func _rebuild_hint_strip() -> void:
	if _hint_strip == null or not is_instance_valid(_hint_strip):
		return
	for ch in _hint_strip.get_children():
		ch.queue_free()
	var move_k := GameManager.get_movement_key_label() if GameManager != null else "WASD"
	var rope_k := GameManager.get_action_keys_joined("rope_hold", true, 2) if GameManager != null else "Space/J"
	var toggle_k := GameManager.get_action_key_label("toggle_rope_mode", true) if GameManager != null else "T"
	var dash_k := GameManager.get_action_keys_joined("dash", true, 2) if GameManager != null else "Shift/K"
	var pylon_k := GameManager.get_action_keys_joined("cast_pylon", true, 2) if GameManager != null else "Q/U"
	var elem_k := "%s-%s/%s" % [
		GameManager.get_action_key_label("select_element_pyro", true),
		GameManager.get_action_key_label("select_element_dendro", true),
		GameManager.get_action_key_label("cycle_element", true),
	] if GameManager != null else "1-4/Tab"
	var wind_k := GameManager.get_action_keys_joined("wind_skill", true, 2) if GameManager != null else "E/L"
	var hint_row := UI.make_hint_row([
		[move_k, "移动"],
		[rope_k, "雷绳(%s常驻)" % toggle_k],
		[dash_k, "冲刺"],
		[pylon_k, "插桩"],
		[elem_k, "元素"],
		[wind_k, "风场"],
		["Esc", "暂停"],
		["F3", "调试"],
	], 11)
	hint_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_hint_strip.add_child(hint_row)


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
	_last_loop_summary = "%s  |  品质 S=%.3f  |  圆度 Q=%.3f  |  封口 C=%.3f  |  倍率 ×%.1f  |  时长 %.1fs" % [
		grade, quality, circularity, closure_ratio, multiplier, duration
	]


func _on_rope_mode_changed(hold_mode: bool) -> void:
	_hold_mode = hold_mode


func _on_enemy_killed(_pos: Vector2) -> void:
	_kill_count += 1


func _on_pylon_element_changed(element: int) -> void:
	_loaded_element = element


func _on_reaction_triggered(_pos: Vector2, _id: String, display_name: String, _color: Color, _target: Node) -> void:
	_reaction_count += 1
	_last_reaction_name = display_name


func _on_lunar_bolt_struck(_pos: Vector2, _dmg: float, _is_crit: bool) -> void:
	_lunar_count += 1


func _on_pause_toggled(paused: bool) -> void:
	_set_pause_visible(paused)


func _set_pause_visible(paused: bool) -> void:
	if not paused and _settings_modal != null and _settings_modal.visible:
		_settings_modal.call("close_modal")
	if _pause_backdrop != null:
		_pause_backdrop.visible = paused
	if _pause_banner != null:
		var was_visible := _pause_banner.visible
		_pause_banner.visible = paused
		if paused and not was_visible:
			_pause_selected_idx = 0
			_refresh_pause_selection()


func open_keybind_settings() -> void:
	if _settings_modal != null and _settings_modal.has_method("open_modal"):
		_settings_modal.call("open_modal")


func _on_keybinds_changed() -> void:
	_last_act_inited = false
	_rebuild_hint_strip()
	_refresh_text()


func _on_pause_btn_hovered(idx: int) -> void:
	if _pause_banner == null or not _pause_banner.visible:
		return
	if idx < 0 or idx >= _pause_buttons.size() or idx == _pause_selected_idx:
		return
	_pause_selected_idx = idx
	_play_ui_sfx("ui_move")
	_refresh_pause_selection()


func _on_pause_btn_gui_input(event: InputEvent, idx: int) -> void:
	if _pause_banner == null or not _pause_banner.visible:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_pause_selected_idx = idx
			_refresh_pause_selection()
			_execute_pause_option(idx)


func _refresh_pause_selection() -> void:
	for i in range(_pause_buttons.size()):
		var is_sel := (i == _pause_selected_idx)
		_pause_buttons[i].add_theme_stylebox_override("panel", UI.band_style(is_sel))
		_pause_button_labels[i].add_theme_font_size_override("font_size", 20 if is_sel else 18)
		_pause_button_labels[i].add_theme_color_override(
			"font_color",
			UI.GOLD_BRIGHT if is_sel else UI.TEXT_DIM
		)


func _execute_pause_option(idx: int) -> void:
	_play_ui_sfx("ui_confirm")
	match idx:
		0:
			GameManager.toggle_pause()
		1:
			GameManager.reset_scene()
		2:
			GameManager.return_to_title()
		3:
			open_keybind_settings()


func _play_ui_sfx(sfx_id: String) -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var am := tree.root.get_node_or_null("AudioManager")
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", sfx_id)


func _on_god_mode_changed(_enabled: bool) -> void:
	_refresh_text()


func _refresh_text() -> void:
	if not visible or _info_label == null:
		return

	var tree := get_tree()
	var god_str := "ON" if GameManager.god_mode else "OFF"
	if _panel != null and _panel.visible:
		var bridge_count := PylonLinkManager.get_active_bridge_count()
		var mode_str := "按住出线 (Hold)" if _hold_mode else "常驻拖线 (Auto)"
		var gap_str := "%.1f px" % _min_gap if _min_gap >= 0.0 else "--"
		var pause_str := "PAUSED" if GameManager.is_paused else "RUN"
		var vfx_line := "VFX池 -> 未挂载 VFXManager"
		var vfx_mgr: Node = tree.root.get_node_or_null("VFXManager") if (tree != null and tree.root != null) else null
		if vfx_mgr != null and vfx_mgr.has_method("get_debug_stats"):
			var vfx_stats: Dictionary = vfx_mgr.call("get_debug_stats")
			vfx_line = "VFX池 -> FX: %d (峰值 %d) | Decal: %d/24 (峰值 %d) | Shard: %d/96 (峰值 %d) | Ring: %d/18" % [
				int(vfx_stats.get("active_fx", 0)),
				int(vfx_stats.get("peak_fx", 0)),
				int(vfx_stats.get("active_decals", 0)),
				int(vfx_stats.get("peak_decals", 0)),
				int(vfx_stats.get("active_shards", 0)),
				int(vfx_stats.get("peak_shards", 0)),
				int(vfx_stats.get("active_burst_rings", 0)),
			]

		var juice_line := "打击感 -> 未挂载 GameManager"
		if GameManager != null and GameManager.has_method("is_hitstop_active"):
			var hs_str := "T%d" % int(GameManager.call("get_hitstop_tier")) if bool(GameManager.call("is_hitstop_active")) else "OFF"
			var cin_str := str(GameManager.call("get_cinematic_label")) if bool(GameManager.call("is_cinematic_active")) else "OFF"
			if cin_str.is_empty() and bool(GameManager.call("is_cinematic_active")):
				cin_str = "ON"
			var cin_cd := float(GameManager.call("get_cinematic_cooldown"))
			var zoom_mult := 1.0
			var cur_scene := tree.current_scene if tree != null else null
			if cur_scene != null and cur_scene.has_method("get_camera_director"):
				var dir_obj: Variant = cur_scene.call("get_camera_director")
				if dir_obj != null and dir_obj.has_method("get_effective_zoom_mult"):
					zoom_mult = float(dir_obj.call("get_effective_zoom_mult"))
			juice_line = "打击感 -> TS: %.2f | 卡肉: %s | 特写: %s (CD %.1fs) | 缩放: %.2fx" % [
				Engine.time_scale,
				hs_str,
				cin_str,
				cin_cd,
				zoom_mult,
			]

		_info_label.text = (
			"【Stage 1/2 雷绳与元素白盒调试面板】  FPS: %d  |  击杀: %d  |  状态: %s\n" % [Engine.get_frames_per_second(), _kill_count, pause_str]
			+ "出线模式: %s (按 T 切换)   |   判定点: %d / %d\n" % [mode_str, _node_count, _max_nodes]
			+ "实时累计转向角: %.1f° (准闭合阈值 ≥250°)   |   最小缺口: %s (≤90px)\n" % [_turning_deg, gap_str]
			+ "最近一次闭环: %s\n" % _last_loop_summary
			+ "共鸣通道: %d   |   元素反应: %d (最近: %s)   |   月感电: %d   |   God Mode [F2]: %s\n" % [
				bridge_count, _reaction_count, _last_reaction_name, _lunar_count, god_str
			]
			+ vfx_line + "\n"
			+ juice_line
		)

	if _pause_banner != null and _pause_banner.visible != GameManager.is_paused:
		_set_pause_visible(GameManager.is_paused)

	if _action_label != null:
		var active_elem := _loaded_element
		var q_cd := 0.0
		var q_active := 0
		var q_max := 3
		var e_cd := 0.0
		var e_aiming := false
		var dash_ratio := 0.0

		if _cached_player == null or not is_instance_valid(_cached_player) or not _cached_player.is_inside_tree():
			_cached_player = tree.get_first_node_in_group("player") if tree != null else null
		var player := _cached_player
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
			if player.has_method("get_dash_cooldown_ratio"):
				dash_ratio = float(player.call("get_dash_cooldown_ratio"))

		var q_str := "就绪" if q_cd <= 0.01 else "%.1fs" % q_cd
		var e_str := "瞄准中" if e_aiming else ("就绪" if e_cd <= 0.01 else "%.1fs" % e_cd)
		var dash_str := "就绪" if dash_ratio <= 0.01 else "%d%%" % int(round((1.0 - dash_ratio) * 100.0))
		var god_int := 1 if GameManager.god_mode else 0

		if (
			not _last_act_inited
			or active_elem != _last_act_elem
			or q_str != _last_act_q_str
			or q_active != _last_act_q_active
			or q_max != _last_act_q_max
			or e_str != _last_act_e_str
			or dash_str != _last_act_dash_str
			or god_int != _last_act_god
		):
			_last_act_inited = true
			_last_act_elem = active_elem
			_last_act_q_str = q_str
			_last_act_q_active = q_active
			_last_act_q_max = q_max
			_last_act_e_str = e_str
			_last_act_dash_str = dash_str
			_last_act_god = god_int

			var elem_actions := [
				"select_element_pyro",
				"select_element_hydro",
				"select_element_cryo",
				"select_element_dendro",
			]
			var elem_names := ["火", "水", "冰", "草"]
			for i in range(_SLOT_ELEM_IDS.size()):
				var ek := GameManager.get_action_key_label(elem_actions[i], true) if GameManager != null else str(i + 1)
				var label_txt := "[%s]%s" % [ek, elem_names[i]]
				if _SLOT_ELEM_IDS[i] == active_elem:
					_slot_tokens[i] = "▶%s◀" % label_txt
				else:
					_slot_tokens[i] = label_txt

			var q_k := GameManager.get_action_keys_joined("cast_pylon", true, 2) if GameManager != null else "Q/U"
			var e_k := GameManager.get_action_keys_joined("wind_skill", true, 2) if GameManager != null else "E/L"
			var d_k := GameManager.get_action_keys_joined("dash", true, 2) if GameManager != null else "Shift/K"
			_action_label.text = (
				"装填元素: %s\n" % "  ".join(_slot_tokens)
				+ "插桩 [%s]: %s (%d/%d)   |   风场 [%s]: %s\n" % [q_k, q_str, q_active, q_max, e_k, e_str]
				+ "冲刺 [%s]: %s   |   God Mode [F2]: %s" % [d_k, dash_str, god_str]
			)
