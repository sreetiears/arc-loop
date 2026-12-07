class_name UpgradeDraftUI
extends CanvasLayer
## 肉鸽三选一强化界面：100% 全键盘操作（A/D/方向键/1-3 切换高亮，Space/Enter 确认），永不卡死（全满词条可叠层兜底）。

signal upgrade_selected(upgrade: UpgradeData)

@export var auto_advance_on_confirm: bool = true

var current_cards: Array[UpgradeData] = []
var selected_index: int = 0
var current_portal_category: String = "rope"

var _backdrop: ColorRect
var _title_label: Label
var _subtitle_label: Label
var _hint_label: Label
var _card_panels: Array[PanelContainer] = []
var _card_tag_labels: Array[Label] = []
var _card_title_labels: Array[Label] = []
var _card_desc_labels: Array[Label] = []
var _card_meta_labels: Array[Label] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	visible = false
	_build_ui()


func _input(event: InputEvent) -> void:
	if not visible or current_cards.is_empty():
		return
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return

	var vp := get_viewport()
	if key_ev.is_action_pressed("move_left") or key_ev.is_action_pressed("ui_left") or key_ev.keycode == KEY_A or key_ev.keycode == KEY_LEFT:
		if vp != null:
			vp.set_input_as_handled()
		selected_index = (selected_index - 1 + current_cards.size()) % current_cards.size()
		_refresh_card_highlights()
	elif key_ev.is_action_pressed("move_right") or key_ev.is_action_pressed("ui_right") or key_ev.keycode == KEY_D or key_ev.keycode == KEY_RIGHT:
		if vp != null:
			vp.set_input_as_handled()
		selected_index = (selected_index + 1) % current_cards.size()
		_refresh_card_highlights()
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
	_refresh_card_highlights()
	visible = true


func select_card(idx: int) -> void:
	if current_cards.is_empty():
		return
	selected_index = clampi(idx, 0, current_cards.size() - 1)
	_refresh_card_highlights()


func select_and_confirm_index(idx: int) -> UpgradeData:
	if current_cards.is_empty():
		return null
	selected_index = clampi(idx, 0, current_cards.size() - 1)
	return confirm_selection()


func confirm_selection() -> UpgradeData:
	if current_cards.is_empty():
		visible = false
		var tree_empty := get_tree()
		if tree_empty != null:
			tree_empty.paused = false
		if auto_advance_on_confirm:
			GameManager.advance_to_next_room()
		return null

	var chosen := current_cards[clampi(selected_index, 0, current_cards.size() - 1)]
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

	# 兜底：若总词条少于 3 个（理论不会发生），可重复补足
	if picked.is_empty() and not all_upgrades.is_empty():
		picked.append(all_upgrades[0])
	while picked.size() < 3 and not all_upgrades.is_empty():
		picked.append(all_upgrades[picked.size() % all_upgrades.size()])

	return picked


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.03, 0.07, 0.84)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_CENTER)
	root_vbox.offset_left = -520.0
	root_vbox.offset_top = -250.0
	root_vbox.offset_right = 520.0
	root_vbox.offset_bottom = 250.0
	root_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_theme_constant_override("separation", 18)
	add_child(root_vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 28)
	_title_label.add_theme_color_override("font_color", Color(0.85, 0.96, 1.0, 1.0))
	root_vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.add_theme_font_size_override("font_size", 15)
	_subtitle_label.add_theme_color_override("font_color", Color(0.65, 0.82, 0.95, 0.92))
	root_vbox.add_child(_subtitle_label)

	var cards_hbox := HBoxContainer.new()
	cards_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_hbox.add_theme_constant_override("separation", 22)
	cards_hbox.custom_minimum_size = Vector2(1020.0, 320.0)
	root_vbox.add_child(cards_hbox)

	for i in range(3):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(315.0, 300.0)
		panel.focus_mode = Control.FOCUS_NONE
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cards_hbox.add_child(panel)
		_card_panels.append(panel)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 10)
		panel.add_child(vbox)

		var tag_lbl := Label.new()
		tag_lbl.add_theme_font_size_override("font_size", 14)
		vbox.add_child(tag_lbl)
		_card_tag_labels.append(tag_lbl)

		var title_lbl := Label.new()
		title_lbl.add_theme_font_size_override("font_size", 22)
		title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(title_lbl)
		_card_title_labels.append(title_lbl)

		var desc_lbl := Label.new()
		desc_lbl.add_theme_font_size_override("font_size", 14)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.add_theme_color_override("font_color", Color(0.84, 0.91, 0.98, 0.95))
		vbox.add_child(desc_lbl)
		_card_desc_labels.append(desc_lbl)

		var meta_lbl := Label.new()
		meta_lbl.add_theme_font_size_override("font_size", 13)
		vbox.add_child(meta_lbl)
		_card_meta_labels.append(meta_lbl)

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 14)
	_hint_label.add_theme_color_override("font_color", Color(0.72, 0.88, 1.0, 0.92))
	_hint_label.text = "[A / D] 或 [← / →] 或 [1 / 2 / 3] 选择强化   |   [Space / Enter] 确认并进入下一房间"
	root_vbox.add_child(_hint_label)


func _populate_cards() -> void:
	if current_portal_category == "rope":
		_title_label.text = "⚡ 雷绳分支共鸣 · 强化三选一"
		_subtitle_label.text = "当前房间已净化 · 选择 1 项核心强化进入第 %d 室" % (GameManager.current_room_index + 1)
	else:
		_title_label.text = "🌀 元素与风场分支 · 强化三选一"
		_subtitle_label.text = "当前房间已净化 · 选择 1 项元素或风场强化进入第 %d 室" % (GameManager.current_room_index + 1)

	for i in range(3):
		if i < current_cards.size():
			_card_panels[i].visible = true
			var upg := current_cards[i]
			var stacks := GameManager.get_upgrade_stacks(upg.id)
			var stack_suffix := "  [已叠加 ×%d -> ×%d]" % [stacks, stacks + 1] if stacks > 0 else "  [新词条]"
			var branch_name := "雷绳分支" if upg.sub_branch == "rope" else ("风场分支" if upg.sub_branch == "wind" else "元素分支")

			_card_tag_labels[i].text = "[%d]  %s  ·  %s" % [i + 1, upg.icon_tag, branch_name]
			_card_tag_labels[i].add_theme_color_override("font_color", upg.accent_color)
			_card_title_labels[i].text = upg.title
			_card_title_labels[i].add_theme_color_override("font_color", Color(0.95, 0.99, 1.0, 1.0))
			_card_desc_labels[i].text = upg.description
			_card_meta_labels[i].text = stack_suffix
			_card_meta_labels[i].add_theme_color_override(
				"font_color",
				Color(1.0, 0.82, 0.42, 1.0) if stacks > 0 else Color(0.55, 0.95, 0.85, 0.95)
			)
		else:
			_card_panels[i].visible = false


func _refresh_card_highlights() -> void:
	for i in range(_card_panels.size()):
		if i >= current_cards.size():
			continue
		var upg := current_cards[i]
		var is_sel := (i == selected_index)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.08, 0.14, 0.24, 0.96) if is_sel else Color(0.04, 0.07, 0.13, 0.85)
		style.border_color = upg.accent_color if is_sel else Color(0.28, 0.38, 0.52, 0.6)
		style.set_border_width_all(3 if is_sel else 1)
		style.set_corner_radius_all(10)
		style.set_content_margin_all(18)
		_card_panels[i].add_theme_stylebox_override("panel", style)
		_card_panels[i].scale = Vector2(1.04, 1.04) if is_sel else Vector2.ONE
