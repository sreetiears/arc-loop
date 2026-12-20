class_name UpgradeDraftUI
extends CanvasLayer
## 肉鸽三选一强化界面：哈迪斯祝福式竖排卡片，100% 全键盘操作（W/S/A/D/方向键/1-3 切换高亮，Space/Enter 确认）。

const UI := preload("res://scenes/ui/UITheme.gd")

signal upgrade_selected(upgrade: UpgradeData)

@export var auto_advance_on_confirm: bool = true

var current_cards: Array[UpgradeData] = []
var selected_index: int = 0
var current_portal_category: String = "rope"

var _backdrop: ColorRect
var _root_vbox: VBoxContainer
var _title_label: Label
var _subtitle_label: Label
var _card_panels: Array[PanelContainer] = []
var _card_icon_panels: Array[PanelContainer] = []
var _card_icon_labels: Array[Label] = []
var _card_tag_labels: Array[Label] = []
var _card_title_labels: Array[Label] = []
var _card_desc_labels: Array[Label] = []
var _card_meta_labels: Array[Label] = []
var _fade_tween: Tween = null
var _card_tweens: Array[Tween] = [null, null, null]
var _confirm_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	visible = false
	_build_ui()


func _exit_tree() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
		_fade_tween = null
	if _confirm_tween != null and _confirm_tween.is_valid():
		_confirm_tween.kill()
		_confirm_tween = null
	for i in range(_card_tweens.size()):
		var tw := _card_tweens[i]
		if tw != null and tw.is_valid():
			tw.kill()
		_card_tweens[i] = null


func _input(event: InputEvent) -> void:
	if not visible or current_cards.is_empty():
		return
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return

	var vp := get_viewport()
	if key_ev.is_action_pressed("move_up") or key_ev.is_action_pressed("ui_up") or key_ev.keycode == KEY_W or key_ev.keycode == KEY_UP \
		or key_ev.is_action_pressed("move_left") or key_ev.is_action_pressed("ui_left") or key_ev.keycode == KEY_A or key_ev.keycode == KEY_LEFT:
		if vp != null:
			vp.set_input_as_handled()
		select_card((selected_index - 1 + current_cards.size()) % current_cards.size())
	elif key_ev.is_action_pressed("move_down") or key_ev.is_action_pressed("ui_down") or key_ev.keycode == KEY_S or key_ev.keycode == KEY_DOWN \
		or key_ev.is_action_pressed("move_right") or key_ev.is_action_pressed("ui_right") or key_ev.keycode == KEY_D or key_ev.keycode == KEY_RIGHT:
		if vp != null:
			vp.set_input_as_handled()
		select_card((selected_index + 1) % current_cards.size())
	elif key_ev.keycode == KEY_1:
		if vp != null:
			vp.set_input_as_handled()
		select_card(0)
	elif key_ev.keycode == KEY_2:
		if vp != null:
			vp.set_input_as_handled()
		select_card(1)
	elif key_ev.keycode == KEY_3:
		if vp != null:
			vp.set_input_as_handled()
		select_card(2)
	elif key_ev.is_action_pressed("ui_confirm") or key_ev.keycode == KEY_SPACE or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
		if vp != null:
			vp.set_input_as_handled()
		confirm_selection()


func open_draft(portal_category: String = "rope") -> void:
	current_portal_category = portal_category
	current_cards = _build_candidate_cards(portal_category)
	selected_index = 0

	GameManager.is_paused = false
	GameManager.set_slow_motion(false)
	EventBus.pause_toggled.emit(false)
	GameManager.set_game_state(GameManager.GameState.DRAFTING)
	var tree := get_tree()
	if tree != null:
		var player := tree.get_first_node_in_group("player")
		if player != null and is_instance_valid(player):
			var wind := player.get_node_or_null("WindSkillSystem")
			if wind != null and wind.has_method("_cancel_aim_and_restore"):
				wind.call("_cancel_aim_and_restore")
			if player.has_method("set_aim_lock"):
				player.call("set_aim_lock", false)
		tree.paused = true

	_populate_cards()
	_refresh_card_highlights(false)
	visible = true

	if _root_vbox != null:
		if _fade_tween != null and _fade_tween.is_valid():
			_fade_tween.kill()
		_root_vbox.modulate.a = 0.0
		_fade_tween = create_tween()
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.tween_property(_root_vbox, "modulate:a", 1.0, 0.18).set_ease(Tween.EASE_OUT)


func select_card(idx: int) -> void:
	if current_cards.is_empty():
		return
	selected_index = clampi(idx, 0, current_cards.size() - 1)
	_play_ui_sfx("ui_move")
	_refresh_card_highlights(true)


func select_and_confirm_index(idx: int) -> UpgradeData:
	if current_cards.is_empty():
		return null
	selected_index = clampi(idx, 0, current_cards.size() - 1)
	return confirm_selection()


func confirm_selection() -> UpgradeData:
	_play_ui_sfx("ui_confirm")
	if current_cards.is_empty():
		visible = false
		var tree_empty := get_tree()
		if tree_empty != null:
			tree_empty.paused = false
		if auto_advance_on_confirm:
			GameManager.advance_to_next_room()
		return null

	var sel_idx := clampi(selected_index, 0, current_cards.size() - 1)
	var chosen := current_cards[sel_idx]
	_play_confirm_flash(sel_idx)
	visible = false
	GameManager.apply_upgrade(chosen)
	upgrade_selected.emit(chosen)

	if auto_advance_on_confirm:
		GameManager.advance_to_next_room()
	else:
		var tree := get_tree()
		if tree != null:
			tree.paused = false
		GameManager.set_game_state(GameManager.GameState.PLAYING)

	return chosen


func _build_candidate_cards(portal_category: String) -> Array[UpgradeData]:
	var all_upgrades := GameManager.load_all_upgrades()
	var primary_unowned: Array[UpgradeData] = []
	var other_unowned: Array[UpgradeData] = []
	var primary_owned: Array[UpgradeData] = []
	var other_owned: Array[UpgradeData] = []

	for u in all_upgrades:
		if u == null:
			continue
		var owned := GameManager.has_upgrade(u.id)
		var same_cat := (u.portal_category == portal_category)
		if not owned and same_cat:
			primary_unowned.append(u)
		elif not owned:
			other_unowned.append(u)
		elif same_cat:
			primary_owned.append(u)
		else:
			other_owned.append(u)

	primary_unowned.shuffle()
	other_unowned.shuffle()
	primary_owned.shuffle()
	other_owned.shuffle()

	var picked: Array[UpgradeData] = []
	for pool in [primary_unowned, other_unowned, primary_owned, other_owned]:
		for item in pool:
			if picked.size() >= 3:
				break
			if not picked.has(item):
				picked.append(item)
		if picked.size() >= 3:
			break

	if picked.is_empty() and not all_upgrades.is_empty():
		picked.append(all_upgrades[0])
	while picked.size() < 3 and not all_upgrades.is_empty():
		picked.append(all_upgrades[picked.size() % all_upgrades.size()])

	return picked


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = UI.DIM_BACKDROP
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	add_child(UI.make_vignette())

	_root_vbox = VBoxContainer.new()
	_root_vbox.set_anchors_preset(Control.PRESET_CENTER)
	_root_vbox.offset_left = 0.0
	_root_vbox.offset_top = 0.0
	_root_vbox.offset_right = 0.0
	_root_vbox.offset_bottom = 0.0
	_root_vbox.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_root_vbox.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_theme_constant_override("separation", 12)
	add_child(_root_vbox)

	_title_label = UI.make_label("", 30, UI.GOLD, 6, true)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root_vbox.add_child(_title_label)

	_subtitle_label = UI.make_label("", 14, UI.TEXT_DIM)
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root_vbox.add_child(_subtitle_label)

	_root_vbox.add_child(UI.make_divider(420.0))

	var cards_vbox := VBoxContainer.new()
	cards_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards_vbox.add_theme_constant_override("separation", 10)
	_root_vbox.add_child(cards_vbox)

	for i in range(3):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(720.0, 96.0)
		panel.focus_mode = Control.FOCUS_NONE
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cards_vbox.add_child(panel)
		_card_panels.append(panel)

		var card_hbox := HBoxContainer.new()
		card_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_hbox.add_theme_constant_override("separation", 16)
		panel.add_child(card_hbox)

		var icon_panel := PanelContainer.new()
		icon_panel.custom_minimum_size = Vector2(64.0, 64.0)
		icon_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_hbox.add_child(icon_panel)
		_card_icon_panels.append(icon_panel)

		var icon_lbl := UI.make_label("", 20, UI.TEXT, 3, true)
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_panel.add_child(icon_lbl)
		_card_icon_labels.append(icon_lbl)

		var text_vbox := VBoxContainer.new()
		text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		text_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_vbox.add_theme_constant_override("separation", 4)
		card_hbox.add_child(text_vbox)

		var top_row := HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_theme_constant_override("separation", 10)
		text_vbox.add_child(top_row)

		var title_lbl := UI.make_label("", 20, UI.TEXT, 3, true)
		top_row.add_child(title_lbl)
		_card_title_labels.append(title_lbl)

		var top_spacer := Control.new()
		top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(top_spacer)

		var meta_lbl := UI.make_label("", 12, UI.OK)
		meta_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_row.add_child(meta_lbl)
		_card_meta_labels.append(meta_lbl)

		var tag_lbl := UI.make_label("", 12, UI.TEXT_FAINT)
		text_vbox.add_child(tag_lbl)
		_card_tag_labels.append(tag_lbl)

		var desc_lbl := UI.make_label("", 13, UI.TEXT_DIM)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.custom_minimum_size = Vector2(520.0, 0.0)
		text_vbox.add_child(desc_lbl)
		_card_desc_labels.append(desc_lbl)

		var keycap := UI.make_keycap(str(i + 1), 11)
		keycap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		card_hbox.add_child(keycap)

	var hint_row := UI.make_hint_row([["W/S", "选择"], ["1-3", "快选"], ["Space", "确认"]])
	hint_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_root_vbox.add_child(hint_row)


func _play_ui_sfx(sfx_id: String) -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var am := tree.root.get_node_or_null("AudioManager")
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", sfx_id)


func _populate_cards() -> void:
	if current_portal_category == "rope":
		_title_label.text = "雷绳共鸣"
	else:
		_title_label.text = "元素与风场"
	_subtitle_label.text = "选择一项强化 · 前往第 %d 室" % (GameManager.current_room_index + 1)

	for i in range(3):
		if i < current_cards.size():
			_card_panels[i].visible = true
			var upg := current_cards[i]
			var stacks := GameManager.get_upgrade_stacks(upg.id)
			var branch_name := "雷绳分支" if upg.sub_branch == "rope" else ("风场分支" if upg.sub_branch == "wind" else "元素分支")

			var icon_sb := StyleBoxFlat.new()
			icon_sb.bg_color = upg.accent_color.darkened(0.72)
			icon_sb.border_color = upg.accent_color.darkened(0.20)
			icon_sb.set_border_width_all(2)
			icon_sb.set_corner_radius_all(2)
			_card_icon_panels[i].add_theme_stylebox_override("panel", icon_sb)

			_card_icon_labels[i].text = upg.icon_tag
			_card_icon_labels[i].add_theme_color_override("font_color", upg.accent_color.lerp(UI.TEXT, 0.20))

			_card_tag_labels[i].text = branch_name
			_card_title_labels[i].text = upg.title
			_card_desc_labels[i].text = upg.description
			_card_meta_labels[i].text = "Lv %d → %d" % [stacks, stacks + 1] if stacks > 0 else "新"
			_card_meta_labels[i].add_theme_color_override("font_color", UI.GOLD if stacks > 0 else UI.OK)
		else:
			_card_panels[i].visible = false


func _refresh_card_highlights(animate: bool = false) -> void:
	for i in range(_card_panels.size()):
		if i >= current_cards.size():
			continue
		var panel := _card_panels[i]
		var upg := current_cards[i]
		var is_sel := (i == selected_index)
		panel.add_theme_stylebox_override("panel", UI.card_style(is_sel, upg.accent_color))
		_card_title_labels[i].add_theme_color_override(
			"font_color",
			upg.accent_color.lerp(UI.TEXT, 0.35) if is_sel else UI.TEXT
		)
		panel.modulate = Color.WHITE if is_sel else Color(1.0, 1.0, 1.0, 0.72)
		panel.pivot_offset = panel.size * 0.5
		if i < _card_tweens.size() and _card_tweens[i] != null and _card_tweens[i].is_valid():
			_card_tweens[i].kill()
		var target_scale := Vector2(1.03, 1.03) if is_sel else Vector2.ONE
		if animate:
			if is_sel:
				panel.scale = Vector2(1.055, 1.055)
			var tw := create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(panel, "scale", target_scale, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			if i < _card_tweens.size():
				_card_tweens[i] = tw
		else:
			panel.scale = target_scale


func _play_confirm_flash(idx: int) -> void:
	if idx < 0 or idx >= _card_panels.size():
		return
	var panel := _card_panels[idx]
	if panel == null or not is_instance_valid(panel):
		return
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(1.06, 1.06)
	panel.modulate = Color(1.38, 1.30, 1.12, 1.0)
	if _confirm_tween != null and _confirm_tween.is_valid():
		_confirm_tween.kill()
	_confirm_tween = create_tween()
	_confirm_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_confirm_tween.tween_property(panel, "scale", Vector2(1.03, 1.03), 0.12).set_ease(Tween.EASE_OUT)
	_confirm_tween.parallel().tween_property(panel, "modulate", Color.WHITE, 0.12).set_ease(Tween.EASE_OUT)
