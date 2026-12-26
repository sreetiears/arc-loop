class_name HUD
extends CanvasLayer
## 战斗 HUD、Boss 血条与护盾条、左下方形技能栏（含元素菱形与连杀）、Esc 暂停菜单与 F3 对象池调试面板（100% 全键盘操作）。

const UI := preload("res://scenes/ui/UITheme.gd")
const HudViewBuilderScript := preload("res://scenes/ui/hud/HudViewBuilder.gd")
const HudPresentersScript := preload("res://scenes/ui/hud/HudPresenters.gd")
const DungeonArenaBuilderScript := preload("res://scenes/main/dungeon/DungeonArenaBuilder.gd")

var _low_hp_vignette: TextureRect
var _status_panel: PanelContainer
var _hp_frame: Panel
var _hp_lag_bar: ProgressBar
var _hp_bar: ProgressBar
var _hp_label: Label
var _room_label: Label
var _wave_label: Label
var _room_pips_box: HBoxContainer
var _room_pip_rects: Array[ColorRect] = []
var _enemy_label: Label
var _bridge_label: Label
var _upgrade_row: HFlowContainer

var _hint_banner: PanelContainer
var _hint_label: Label
var _hint_text: String = ""

var _phase_banner: PanelContainer
var _phase_title_label: Label
var _phase_sub_label: Label
var _phase_tween: Tween = null

var _boss_panel: VBoxContainer
var _boss_name_label: Label
var _boss_frame: Panel
var _boss_hp_lag_bar: ProgressBar
var _boss_hp_bar: ProgressBar
var _boss_shield_label: Label

var _skill_panel: HBoxContainer
var _slot_rope: Control
var _slot_dash: Control
var _slot_pylon: Control
var _slot_wind: Control
var _elem_gems: Array[Dictionary] = []
var _elem_name_label: Label
var _elem_keycap_label: Label = null
var _keycap_nodes: Array[Control] = []

var _audio_status_label: Label
var _kill_streak_label: Label
var _bottom_hint: Label

static var _skill_panel_collapsed: bool = false

var _debug_panel: PanelContainer
var _debug_label: Label

var _pause_overlay: Control
var _pause_card: PanelContainer
var _pause_run_summary: Label
var _pause_upgrade_flow: HFlowContainer
var _pause_buttons: Array[PanelContainer] = []
var _pause_button_labels: Array[Label] = []
var _pause_selected_idx: int = 0
var _pause_tween: Tween = null
var _settings_modal: Control = null

# 实时状态缓存
var _player_hp: float = 100.0
var _player_max_hp: float = 100.0
var _hp_lag_value: float = 100.0
var _hp_flash_timer: float = 0.0
var _hp_flash_is_heal: bool = false
var _low_hp_pulse_time: float = 0.0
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
var _cached_player: Node = null
var _last_hp_bar_max: float = -1.0
var _last_hp_bar_val: float = -1.0
var _last_hp_lag_val: float = -1.0
var _last_hp_int: int = -1
var _last_max_hp_int: int = -1
var _last_god_int: int = -1
var _room_label_inited: bool = false
var _last_room_name_shown: String = ""
var _last_endless_int: int = -1
var _last_wave_idx: int = -1
var _last_total_waves: int = -1
var _last_wave_boss: int = -1
var _last_wave_tut: int = -1
var _last_alive_enemies: int = -1
var _last_run_kills: int = -1
var _last_elapsed_sec: int = -1
var _last_bridge_count: int = -1

var _boss_max_hp: float = 3600.0
var _boss_current_hp: float = 3600.0
var _boss_hp_lag_value: float = 3600.0
var _boss_shield_elem: int = ElementalComponent.Element.NONE
var _boss_fill_elem: int = -999
var _last_pip_room: int = -999
var _last_pip_mode: int = -999

var _presenters := HudPresentersScript.new()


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
	EventBus.keybinds_changed.connect(_refresh_keybind_labels)
	EventBus.hud_compact_changed.connect(_on_hud_compact_changed)

	_sync_initial_audio_state()
	_sync_initial_player_hp()
	if GameManager != null:
		_hold_mode = GameManager.rope_hold_mode
		_skill_panel_collapsed = GameManager.hud_compact_mode
	_refresh_keybind_labels()
	_refresh_upgrade_badges()
	_refresh_all()


func _exit_tree() -> void:
	if _phase_tween != null and _phase_tween.is_valid():
		_phase_tween.kill()
		_phase_tween = null
	if _streak_tween != null and _streak_tween.is_valid():
		_streak_tween.kill()
		_streak_tween = null
	if _pause_tween != null and _pause_tween.is_valid():
		_pause_tween.kill()
		_pause_tween = null


func _process(delta: float) -> void:
	var unscaled_dt := clampf(delta / maxf(Engine.time_scale, 0.02), 0.0, 0.05)
	if _rope_overheat_timer > 0.0 and not GameManager.is_paused:
		_rope_overheat_timer = maxf(0.0, _rope_overheat_timer - delta)
	if _player_hp >= _hp_lag_value:
		_hp_lag_value = _player_hp
	else:
		_hp_lag_value = lerpf(_hp_lag_value, _player_hp, 1.0 - exp(-4.2 * unscaled_dt))

	if _boss_panel != null and _boss_panel.visible:
		if _boss_current_hp >= _boss_hp_lag_value:
			_boss_hp_lag_value = _boss_current_hp
		else:
			_boss_hp_lag_value = lerpf(_boss_hp_lag_value, _boss_current_hp, 1.0 - exp(-3.8 * unscaled_dt))
		_refresh_boss_bar()

	if _hp_flash_timer > 0.0:
		_hp_flash_timer = maxf(0.0, _hp_flash_timer - unscaled_dt)
		_update_hp_frame_border()

	_update_low_hp_vignette(unscaled_dt)
	_refresh_all()


func _input(event: InputEvent) -> void:
	if _settings_modal != null and _settings_modal.visible:
		return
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
	var next_wave := maxi(1, wave_idx)
	var next_total := maxi(1, total_waves)
	var should_banner := next_wave > 1 and next_wave != _wave_idx
	_wave_idx = next_wave
	_total_waves = next_total
	if should_banner and (GameManager == null or not GameManager.is_tutorial_mode):
		show_phase_banner("第 %d / %d 波增援来袭" % [_wave_idx, _total_waves], "保持走位闭合天雷，留意剪线与护盾", UI.GOLD, 2.0)


func set_tutorial_hint(text: String) -> void:
	_hint_text = text
	if _hint_banner == null or _hint_label == null:
		return
	_hint_label.text = text
	_sync_top_banner_visibility()
	_layout_phase_banner()


func show_phase_banner(title: String, subtitle: String = "", accent: Color = UI.GOLD, duration: float = 2.0) -> void:
	if GameManager != null and GameManager.is_tutorial_mode:
		return
	if _phase_banner == null or _phase_title_label == null or _phase_sub_label == null:
		return
	if _phase_tween != null and _phase_tween.is_valid():
		_phase_tween.kill()

	_phase_title_label.text = "◆  %s  ◆" % title
	_phase_title_label.add_theme_color_override("font_color", accent.lerp(UI.GOLD_BRIGHT, 0.25))
	_phase_sub_label.text = subtitle
	_phase_sub_label.visible = not subtitle.is_empty()

	var sb := _phase_banner.get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null:
		sb.border_color = accent

	_layout_phase_banner()
	_phase_banner.visible = true
	_sync_top_banner_visibility()
	_phase_banner.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_phase_banner.pivot_offset = _phase_banner.size * 0.5
	_phase_banner.scale = Vector2(0.96, 0.96)
	var hold := maxf(0.4, duration - 0.50)
	_phase_tween = create_tween()
	_phase_tween.tween_property(_phase_banner, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	_phase_tween.parallel().tween_property(_phase_banner, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_phase_tween.tween_interval(hold)
	_phase_tween.tween_property(_phase_banner, "modulate:a", 0.0, 0.34).set_ease(Tween.EASE_IN)
	_phase_tween.tween_callback(_hide_phase_banner)


func _hide_phase_banner() -> void:
	if _phase_banner != null and is_instance_valid(_phase_banner):
		_phase_banner.visible = false
	_sync_top_banner_visibility()


func _sync_top_banner_visibility() -> void:
	var in_active_play := (
		GameManager == null
		or (GameManager.current_state == GameManager.GameState.PLAYING and not GameManager.is_paused)
	)
	if not in_active_play:
		if _phase_banner != null and _phase_banner.visible:
			if _phase_tween != null and _phase_tween.is_valid():
				_phase_tween.kill()
			_phase_banner.visible = false
		if _hint_banner != null:
			_hint_banner.visible = false
		return

	var phase_showing := (_phase_banner != null and _phase_banner.visible)
	if _hint_banner != null:
		_hint_banner.visible = (not _hint_text.is_empty()) and not phase_showing


func _layout_phase_banner() -> void:
	if _phase_banner == null:
		return
	var top_y := 18.0
	if _boss_panel != null and _boss_panel.visible:
		top_y = _boss_panel.offset_bottom + 12.0
	if not is_equal_approx(_phase_banner.offset_top, top_y):
		_phase_banner.offset_top = top_y
	if not is_equal_approx(_phase_banner.offset_bottom, top_y):
		_phase_banner.offset_bottom = top_y


func is_debug_panel_visible() -> bool:
	return _debug_panel != null and _debug_panel.visible


func toggle_skill_panel() -> void:
	_skill_panel_collapsed = not _skill_panel_collapsed
	if GameManager != null:
		GameManager.set_hud_compact_mode(_skill_panel_collapsed)
	_apply_skill_panel_fold_state()
	_play_ui_sfx("ui_move")


func _on_hud_compact_changed(compact: bool) -> void:
	if _skill_panel_collapsed != compact:
		_skill_panel_collapsed = compact
		_apply_skill_panel_fold_state()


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
	HudViewBuilderScript.build_ui(self)


func _on_player_health_changed(current: float, maximum: float) -> void:
	var prev := _player_hp
	_player_hp = current
	_player_max_hp = maxf(1.0, maximum)
	if current < prev - 0.5:
		_hp_flash_timer = 0.24
		_hp_flash_is_heal = false
		_update_hp_frame_border()
	elif current > prev + 0.5:
		_hp_flash_timer = 0.28
		_hp_flash_is_heal = true
		_update_hp_frame_border()


func _update_hp_frame_border() -> void:
	if _hp_frame == null:
		return
	var sb := UI.bar_frame_style(UI.HP_BACK)
	if _hp_flash_timer > 0.01:
		var t := clampf(_hp_flash_timer / 0.24, 0.0, 1.0)
		var flash_col := UI.OK if _hp_flash_is_heal else UI.DANGER.lerp(Color.WHITE, 0.35)
		sb.border_color = UI.INK.lerp(flash_col, t)
	_hp_frame.add_theme_stylebox_override("panel", sb)


func _update_low_hp_vignette(unscaled_dt: float) -> void:
	if _low_hp_vignette == null:
		return
	var in_play := (
		GameManager == null
		or (GameManager.current_state == GameManager.GameState.PLAYING and not GameManager.is_paused)
	)
	var ratio := _player_hp / maxf(1.0, _player_max_hp)
	var show_low := in_play and _player_hp > 0.0 and ratio <= 0.30 and (GameManager == null or not GameManager.god_mode)
	if _low_hp_vignette.visible != show_low:
		_low_hp_vignette.visible = show_low
	if show_low:
		_low_hp_pulse_time += unscaled_dt
		var urgency := clampf((0.30 - ratio) / 0.30, 0.0, 1.0)
		var pulse := 0.55 + 0.45 * sin(_low_hp_pulse_time * (3.8 + urgency * 3.0))
		_low_hp_vignette.modulate.a = (0.38 + urgency * 0.46) * pulse


func _on_room_loaded(room_index: int, room_name: String, is_boss: bool, is_endless: bool) -> void:
	_room_index = room_index
	_room_name = room_name
	_is_boss_room = is_boss
	_is_endless = is_endless
	if not is_boss:
		_boss_panel.visible = false
	_refresh_upgrade_badges()
	if GameManager != null and GameManager.is_tutorial_mode:
		return
	var subtitle := _resolve_room_subtitle(room_index)
	var prefix := "无尽 · " if is_endless else ""
	var accent := UI.BOSS_HP.lightened(0.25) if is_boss else UI.GOLD
	show_phase_banner("%s%s" % [prefix, room_name], subtitle, accent, 2.0)


func _resolve_room_subtitle(room_index: int) -> String:
	var scene_node := get_parent()
	if scene_node == null or not ("room_config" in scene_node):
		var tree := get_tree()
		scene_node = tree.current_scene if tree != null else null
	if scene_node != null and is_instance_valid(scene_node) and "room_config" in scene_node:
		var cfg: Variant = scene_node.get("room_config")
		if cfg != null and "subtitle" in cfg:
			var sub := str(cfg.get("subtitle"))
			if not sub.is_empty():
				return sub
	if GameManager != null and room_index >= 1 and room_index <= 5:
		var room_cfg := GameManager.load_room_config(room_index)
		if room_cfg != null and not room_cfg.subtitle.is_empty():
			return room_cfg.subtitle
	var endless_cfg := DungeonArenaBuilderScript.build_endless_room_config(room_index)
	return endless_cfg.subtitle if endless_cfg != null else ""


func _on_room_cleared(_room_index: int) -> void:
	if GameManager == null or not GameManager.is_tutorial_mode:
		set_tutorial_hint("区域已清空 · 步入上方传送门选择强化")
		show_phase_banner("区域已清空", "选择上方任意强化传送门继续突破", UI.OK, 2.0)
	_refresh_all()


func _on_upgrade_chosen(_upgrade: Resource) -> void:
	_refresh_upgrade_badges()


func _on_boss_spawned(_boss: Node, display_name: String, max_hp: float) -> void:
	_boss_max_hp = maxf(1.0, max_hp)
	_boss_current_hp = _boss_max_hp
	_boss_hp_lag_value = _boss_max_hp
	_boss_shield_elem = ElementalComponent.Element.NONE
	_boss_name_label.text = "❖  %s  ❖" % display_name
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
	_sync_top_banner_visibility()


func _on_game_state_changed(new_state: int) -> void:
	if new_state == GameManager.GameState.DRAFTING and _pause_overlay != null:
		_pause_overlay.visible = false
	_update_pause_visibility(new_state == GameManager.GameState.PAUSED)
	_sync_top_banner_visibility()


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
	if not show_pause and _settings_modal != null and _settings_modal.visible:
		_settings_modal.call("close_modal")
	var was_visible := _pause_overlay.visible
	_pause_overlay.visible = show_pause
	if show_pause:
		_pause_selected_idx = 0
		_refresh_pause_run_summary()
		_refresh_pause_selection()
		if not was_visible and _pause_card != null:
			if _pause_tween != null and _pause_tween.is_valid():
				_pause_tween.kill()
			_pause_card.pivot_offset = _pause_card.size * 0.5
			_pause_card.scale = Vector2(0.95, 0.95)
			_pause_card.modulate.a = 0.0
			_pause_tween = create_tween()
			_pause_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_pause_tween.tween_property(_pause_card, "scale", Vector2.ONE, 0.14).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			_pause_tween.parallel().tween_property(_pause_card, "modulate:a", 1.0, 0.14).set_ease(Tween.EASE_OUT)


func _refresh_pause_run_summary() -> void:
	if _pause_run_summary != null:
		var mode_txt := "教学试炼" if GameManager.is_tutorial_mode else ("无尽 Room %d" % GameManager.current_room_index if GameManager.is_endless_mode else "Room %d / 5" % GameManager.current_room_index)
		_pause_run_summary.text = "%s  ·  时长 %s  ·  击杀 %d  ·  反应 %d" % [
			mode_txt,
			UI.fmt_time(GameManager.run_elapsed_sec),
			GameManager.run_kills,
			GameManager.run_reactions,
		]
	if _pause_upgrade_flow != null:
		for ch in _pause_upgrade_flow.get_children():
			ch.queue_free()
		var seen: Dictionary = {}
		var has_any := false
		for upg in GameManager.acquired_upgrade_list:
			if upg == null or seen.has(upg.id):
				continue
			seen[upg.id] = true
			has_any = true
			_pause_upgrade_flow.add_child(UI.make_upgrade_chip(upg, GameManager.get_upgrade_stacks(upg.id), true))
		_pause_upgrade_flow.visible = has_any


func _on_pause_btn_hovered(idx: int) -> void:
	if _pause_overlay == null or not _pause_overlay.visible:
		return
	if idx < 0 or idx >= _pause_buttons.size() or idx == _pause_selected_idx:
		return
	_pause_selected_idx = idx
	_play_ui_sfx("ui_move")
	_refresh_pause_selection()


func _on_pause_btn_gui_input(event: InputEvent, idx: int) -> void:
	if _pause_overlay == null or not _pause_overlay.visible:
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


func open_keybind_settings() -> void:
	if _settings_modal != null and _settings_modal.has_method("open_modal"):
		_settings_modal.call("open_modal")


func _execute_pause_option(idx: int) -> void:
	_play_ui_sfx("ui_confirm")
	match idx:
		0:
			GameManager.toggle_pause()
		1:
			if GameManager.is_tutorial_mode:
				GameManager.enter_tutorial()
			else:
				GameManager.start_new_run(GameManager.start_room_index, GameManager.is_endless_mode)
		2:
			GameManager.return_to_title()
		3:
			open_keybind_settings()


func _refresh_upgrade_badges() -> void:
	_presenters.refresh_upgrade_badges(self)


func _refresh_boss_bar() -> void:
	_presenters.refresh_boss_bar(self)


func _refresh_all() -> void:
	var tree := get_tree()
	if _cached_player == null or not is_instance_valid(_cached_player) or not _cached_player.is_inside_tree():
		_cached_player = tree.get_first_node_in_group("player") if tree != null else null
	var player := _cached_player
	if player != null and is_instance_valid(player):
		if "max_health" in player:
			_player_max_hp = maxf(1.0, float(player.get("max_health")))
		if "current_health" in player:
			_player_hp = float(player.get("current_health"))

	if _hp_lag_bar != null:
		if not is_equal_approx(_last_hp_bar_max, _player_max_hp):
			_hp_lag_bar.max_value = _player_max_hp
		var lag_clamped := clampf(_hp_lag_value, 0.0, _player_max_hp)
		if not is_equal_approx(_last_hp_lag_val, lag_clamped):
			_last_hp_lag_val = lag_clamped
			_hp_lag_bar.value = lag_clamped
	if _hp_bar != null:
		if not is_equal_approx(_last_hp_bar_max, _player_max_hp):
			_hp_bar.max_value = _player_max_hp
		var hp_clamped := clampf(_player_hp, 0.0, _player_max_hp)
		if not is_equal_approx(_last_hp_bar_val, hp_clamped):
			_last_hp_bar_val = hp_clamped
			_hp_bar.value = hp_clamped
	_last_hp_bar_max = _player_max_hp

	if _hp_label != null:
		var hp_int := maxi(0, int(round(_player_hp)))
		var max_hp_int := int(round(_player_max_hp))
		var god_int := 1 if GameManager.god_mode else 0
		if hp_int != _last_hp_int or max_hp_int != _last_max_hp_int or god_int != _last_god_int:
			_last_hp_int = hp_int
			_last_max_hp_int = max_hp_int
			_last_god_int = god_int
			var god_tag := "  GOD" if god_int == 1 else ""
			_hp_label.text = "%d / %d%s" % [hp_int, max_hp_int, god_tag]

	if _room_label != null:
		var endless_int := 1 if _is_endless else 0
		if not _room_label_inited or _room_name != _last_room_name_shown or endless_int != _last_endless_int:
			_room_label_inited = true
			_last_room_name_shown = _room_name
			_last_endless_int = endless_int
			var prefix := "无尽 · " if _is_endless else ""
			_room_label.text = "%s%s" % [prefix, _room_name]

	if _wave_label != null:
		var tut_int := 1 if (GameManager != null and GameManager.is_tutorial_mode) else 0
		var boss_int := 1 if _is_boss_room else 0
		if _wave_idx != _last_wave_idx or _total_waves != _last_total_waves or boss_int != _last_wave_boss or tut_int != _last_wave_tut:
			_last_wave_idx = _wave_idx
			_last_total_waves = _total_waves
			_last_wave_boss = boss_int
			_last_wave_tut = tut_int
			if tut_int == 1:
				_wave_label.text = ""
			else:
				_wave_label.text = "首领战" if _is_boss_room else "第 %d/%d 波" % [_wave_idx, _total_waves]

	if _enemy_label != null:
		var is_tut_enemy := (GameManager != null and GameManager.is_tutorial_mode)
		var should_show_enemy := (not _skill_panel_collapsed) and (not is_tut_enemy)
		if _enemy_label.visible != should_show_enemy:
			_enemy_label.visible = should_show_enemy
		var alive_enemies := 0
		if EnemySpatialGrid != null:
			alive_enemies = EnemySpatialGrid.get_active_count()
		elif tree != null:
			for n in tree.get_nodes_in_group("enemies"):
				if n != null and is_instance_valid(n) and n.process_mode != Node.PROCESS_MODE_DISABLED:
					alive_enemies += 1
		var cur_kills := GameManager.run_kills
		var cur_sec := maxi(0, int(GameManager.run_elapsed_sec))
		if alive_enemies != _last_alive_enemies or cur_kills != _last_run_kills or cur_sec != _last_elapsed_sec:
			_last_alive_enemies = alive_enemies
			_last_run_kills = cur_kills
			_last_elapsed_sec = cur_sec
			_enemy_label.text = "剩余 %d  ·  击杀 %d  ·  %s" % [alive_enemies, cur_kills, UI.fmt_time(float(cur_sec))]

	var bridge_count := PylonLinkManager.get_active_bridge_count()
	if _bridge_label != null and bridge_count != _last_bridge_count:
		_last_bridge_count = bridge_count
		var show_bridge := bridge_count > 0
		if _bridge_label.visible != show_bridge:
			_bridge_label.visible = show_bridge
		if show_bridge:
			_bridge_label.text = "激活通道: %d" % bridge_count

	if _room_pips_box != null:
		var is_tut_pips := (GameManager != null and GameManager.is_tutorial_mode)
		var pip_mode := 1 if (not is_tut_pips and not _is_endless and _room_index >= 1 and _room_index <= 5) else 0
		if pip_mode != _last_pip_mode or _room_index != _last_pip_room:
			_last_pip_mode = pip_mode
			_last_pip_room = _room_index
			_room_pips_box.visible = (pip_mode == 1)
			if pip_mode == 1:
				for i in range(_room_pip_rects.size()):
					var r_num := i + 1
					if r_num < _room_index:
						_room_pip_rects[i].color = UI.OK
					elif r_num == _room_index:
						_room_pip_rects[i].color = UI.DANGER if r_num == 5 else UI.GOLD_BRIGHT
					else:
						_room_pip_rects[i].color = Color(0.36, 0.20, 0.22, 0.85) if r_num == 5 else UI.FRAME_DIM

	if _hint_banner != null and _boss_panel != null:
		var target_hint_top := (_boss_panel.offset_bottom + 10.0) if _boss_panel.visible else 14.0
		if not is_equal_approx(_hint_banner.offset_top, target_hint_top):
			_hint_banner.offset_top = target_hint_top
			_hint_banner.offset_bottom = target_hint_top
	if _phase_banner != null and _phase_banner.visible:
		_layout_phase_banner()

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
		var toggle_k := GameManager.get_action_key_label("toggle_rope_mode", true) if GameManager != null else "T"
		_bottom_hint.text = "[H] 展开提示" if _skill_panel_collapsed else "[Esc] 暂停   [%s] 雷绳常驻   [H] 精简" % toggle_k


func _refresh_keybind_labels() -> void:
	if GameManager == null:
		return
	if _slot_rope != null and _slot_rope.has_method("set_key_text"):
		_slot_rope.call("set_key_text", GameManager.get_action_key_label("rope_hold", true))
	if _slot_dash != null and _slot_dash.has_method("set_key_text"):
		_slot_dash.call("set_key_text", GameManager.get_action_key_label("dash", true))
	if _slot_pylon != null and _slot_pylon.has_method("set_key_text"):
		_slot_pylon.call("set_key_text", GameManager.get_action_key_label("cast_pylon", true))
	if _slot_wind != null and _slot_wind.has_method("set_key_text"):
		_slot_wind.call("set_key_text", GameManager.get_action_key_label("wind_skill", true))

	var elem_actions := [
		"select_element_pyro",
		"select_element_hydro",
		"select_element_cryo",
		"select_element_dendro",
	]
	for i in range(mini(_elem_gems.size(), elem_actions.size())):
		var gem: Control = _elem_gems[i]["gem"]
		if gem != null:
			gem.set("key_hint", GameManager.get_action_key_label(elem_actions[i], true))
	if _elem_keycap_label != null:
		var cyc := GameManager.get_action_key_label("cycle_element", true)
		var e1 := GameManager.get_action_key_label("select_element_pyro", true)
		var e4 := GameManager.get_action_key_label("select_element_dendro", true)
		_elem_keycap_label.text = "%s/%s-%s" % [cyc, e1, e4]

	_last_audio_muted = -1
	_apply_skill_panel_fold_state()
	_refresh_audio_and_streak()


func _refresh_audio_and_streak() -> void:
	_presenters.refresh_audio_and_streak(self)


func _refresh_skill_bar(player: Node) -> void:
	_presenters.refresh_skill_bar(self, player)


func _refresh_debug_panel(tree: SceneTree) -> void:
	_presenters.refresh_debug_panel(self, tree)
