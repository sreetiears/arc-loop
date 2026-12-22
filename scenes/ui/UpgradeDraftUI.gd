class_name UpgradeDraftUI
extends CanvasLayer
## 肉鸽三选一强化界面：哈迪斯祝福式竖排卡片、定制几何词条徽章、当前构筑预览，100% 全键盘操作 + 鼠标悬停/点击。

const UI := preload("res://scenes/ui/UITheme.gd")

signal upgrade_selected(upgrade: UpgradeData)

@export var auto_advance_on_confirm: bool = true


class UpgradeEmblem extends Control:
	var upgrade_id: String = ""
	var sub_branch: String = "rope"
	var icon_tag: String = ""
	var accent: Color = UI.GOLD
	var selected: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(68.0, 68.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func configure(p_id: String, p_branch: String, p_tag: String, p_accent: Color, p_sel: bool) -> void:
		upgrade_id = p_id
		sub_branch = p_branch
		icon_tag = p_tag
		accent = p_accent
		selected = p_sel
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var c := r.get_center() + Vector2(0.0, -5.0)
		var ink := UI.INK
		var col := accent.lerp(Color.WHITE, 0.25) if selected else accent.lerp(UI.TEXT, 0.12)

		# 槽底与内衬
		draw_rect(r, accent.darkened(0.76 if not selected else 0.66), true)
		draw_rect(r.grow(-3.0), Color(accent.r, accent.g, accent.b, 0.18 if selected else 0.08), true)

		# 四角微型古铜角饰
		var corner_c := UI.GOLD_BRIGHT if selected else accent.darkened(0.18)
		for pt in [
			[Vector2(4.0, 4.0), Vector2(10.0, 4.0), Vector2(4.0, 10.0)],
			[Vector2(size.x - 4.0, 4.0), Vector2(size.x - 10.0, 4.0), Vector2(size.x - 4.0, 10.0)],
			[Vector2(4.0, size.y - 4.0), Vector2(10.0, size.y - 4.0), Vector2(4.0, size.y - 10.0)],
			[Vector2(size.x - 4.0, size.y - 4.0), Vector2(size.x - 10.0, size.y - 4.0), Vector2(size.x - 4.0, size.y - 10.0)],
		]:
			draw_line(pt[0], pt[1], corner_c, 1.4)
			draw_line(pt[0], pt[2], corner_c, 1.4)

		# 按词条 ID 绘制专属矢量徽记
		match upgrade_id:
			"rope_superconduct_extend":
				var wave := PackedVector2Array([
					c + Vector2(-18.0, 5.0), c + Vector2(-9.0, -7.0), c + Vector2(0.0, 5.0),
					c + Vector2(9.0, -7.0), c + Vector2(18.0, 5.0),
				])
				draw_polyline(wave, ink, 5.0, true)
				draw_polyline(wave, col, 2.5, true)
				for pt_w in [wave[0], wave[2], wave[4]]:
					draw_circle(pt_w, 3.2, ink)
					draw_circle(pt_w, 2.0, Color.WHITE)
			"rope_high_voltage":
				var dia := PackedVector2Array([
					c + Vector2(0.0, -16.0), c + Vector2(15.0, 0.0), c + Vector2(0.0, 16.0), c + Vector2(-15.0, 0.0), c + Vector2(0.0, -16.0)
				])
				draw_polyline(dia, Color(col.r, col.g, col.b, 0.55), 1.6, true)
				var bolt := PackedVector2Array([
					c + Vector2(3.0, -12.0), c + Vector2(-6.0, 1.0), c + Vector2(1.0, 1.0),
					c + Vector2(-3.0, 12.0), c + Vector2(6.0, -1.0), c + Vector2(-1.0, -1.0),
				])
				draw_colored_polygon(bolt, col)
				draw_polyline(PackedVector2Array([bolt[0], bolt[1], bolt[2], bolt[3], bolt[4], bolt[5], bolt[0]]), ink, 1.5, true)
			"rope_ember_grid":
				var hex := PackedVector2Array()
				for i in range(6):
					hex.append(c + Vector2.from_angle(float(i) * TAU / 6.0) * 14.5)
				hex.append(hex[0])
				draw_polyline(hex, ink, 4.4, true)
				draw_polyline(hex, col, 2.0, true)
				draw_line(hex[0], hex[3], Color(col.r, col.g, col.b, 0.65), 1.4, true)
				draw_line(hex[1], hex[4], Color(col.r, col.g, col.b, 0.65), 1.4, true)
				draw_line(hex[2], hex[5], Color(col.r, col.g, col.b, 0.65), 1.4, true)
				draw_circle(c, 3.6, Color.WHITE)
			"rope_rapid_recharge":
				draw_arc(c, 13.0, -PI * 0.75, PI * 0.85, 22, ink, 4.4, true)
				draw_arc(c, 13.0, -PI * 0.75, PI * 0.85, 22, col, 2.2, true)
				for ox in [-3.0, 4.0]:
					var chev := PackedVector2Array([
						c + Vector2(ox - 4.0, -6.0), c + Vector2(ox + 3.0, 0.0), c + Vector2(ox - 4.0, 6.0)
					])
					draw_polyline(chev, ink, 4.2, true)
					draw_polyline(chev, col.lerp(Color.WHITE, 0.3), 2.2, true)
			"wind_twin_vortex":
				for vx in [-7.5, 7.5]:
					var vc := c + Vector2(vx, 0.0)
					draw_arc(vc, 8.5, 0.0, PI * 1.45, 16, ink, 3.8, true)
					draw_arc(vc, 8.5, 0.0, PI * 1.45, 16, col, 2.0, true)
					draw_circle(vc, 2.4, Color.WHITE)
			"wind_thunder_conduit":
				var lance := PackedVector2Array([c + Vector2(-16.0, 6.0), c + Vector2(-2.0, -4.0), c + Vector2(3.0, 2.0), c + Vector2(16.0, -8.0)])
				draw_polyline(lance, ink, 5.0, true)
				draw_polyline(lance, col, 2.5, true)
				draw_arc(c, 13.5, -0.5, 1.8, 12, Color(col.r, col.g, col.b, 0.7), 1.6, true)
				draw_arc(c, 13.5, 2.6, 4.9, 12, Color(col.r, col.g, col.b, 0.7), 1.6, true)
			"wind_viridescent_shred":
				var sh := PackedVector2Array([
					c + Vector2(0.0, -14.0), c + Vector2(12.0, -6.0), c + Vector2(10.0, 7.0),
					c + Vector2(0.0, 14.0), c + Vector2(-10.0, 7.0), c + Vector2(-12.0, -6.0),
				])
				draw_colored_polygon(sh, Color(col.r, col.g, col.b, 0.28))
				draw_polyline(PackedVector2Array([sh[0], sh[1], sh[2], sh[3], sh[4], sh[5], sh[0]]), col, 1.8, true)
				draw_line(c + Vector2(-12.0, 10.0), c + Vector2(12.0, -10.0), ink, 4.5, true)
				draw_line(c + Vector2(-12.0, 10.0), c + Vector2(12.0, -10.0), Color.WHITE, 2.0, true)
			"elem_chain_pyro":
				var star := PackedVector2Array()
				for i in range(10):
					var rad := 15.0 if i % 2 == 0 else 7.2
					star.append(c + Vector2.from_angle(float(i) * TAU / 10.0 - PI * 0.5) * rad)
				draw_colored_polygon(star, col)
				var sloop := star.duplicate()
				sloop.append(star[0])
				draw_polyline(sloop, ink, 1.8, true)
				draw_circle(c, 4.0, Color(1.0, 0.92, 0.65, 1.0))
			"elem_lunar_resonance":
				draw_arc(c, 13.0, 0.55, TAU - 0.55, 24, ink, 5.2, true)
				draw_arc(c, 13.0, 0.55, TAU - 0.55, 24, col, 2.8, true)
				var sp := PackedVector2Array([
					c + Vector2(6.0, -9.0), c + Vector2(8.0, -2.0), c + Vector2(15.0, 0.0),
					c + Vector2(8.0, 2.0), c + Vector2(6.0, 9.0), c + Vector2(4.0, 2.0),
					c + Vector2(-3.0, 0.0), c + Vector2(4.0, -2.0),
				])
				draw_colored_polygon(sp, Color(0.95, 0.98, 1.0, 1.0))
			"elem_lush_frenzy":
				for i in range(3):
					var ang := -PI * 0.5 + float(i) * (TAU / 3.0)
					var p := c + Vector2.from_angle(ang) * 9.5
					draw_circle(p, 5.6, ink)
					draw_circle(p, 4.2, col)
					draw_circle(p, 1.6, Color(0.92, 1.0, 0.85, 0.9))
				draw_circle(c, 3.2, UI.GOLD_BRIGHT)
			_:
				draw_arc(c, 12.0, 0.0, TAU, 20, col, 2.2, true)
				draw_circle(c, 4.5, col)

		# 底部微型英文缩写标识
		if not icon_tag.is_empty():
			var f := get_theme_default_font()
			if f != null:
				draw_string_outline(f, Vector2(0.0, size.y - 5.0), icon_tag, HORIZONTAL_ALIGNMENT_CENTER, size.x, 9, 3, ink)
				draw_string(f, Vector2(0.0, size.y - 5.0), icon_tag, HORIZONTAL_ALIGNMENT_CENTER, size.x, 9, col.lerp(UI.TEXT, 0.35))

		# 外框（深墨 + 主题细边）
		draw_rect(r, ink, false, 3.0)
		draw_rect(r.grow(-1.5), accent.lerp(UI.GOLD_BRIGHT, 0.45) if selected else accent.darkened(0.22), false, 1.6)


var current_cards: Array[UpgradeData] = []
var selected_index: int = 0
var current_portal_category: String = "rope"

var _backdrop: ColorRect
var _root_vbox: VBoxContainer
var _portal_badge_label: Label
var _portal_badge_panel: PanelContainer
var _title_label: Label
var _subtitle_label: Label
var _card_panels: Array[PanelContainer] = []
var _card_emblems: Array[UpgradeEmblem] = []
var _card_tag_labels: Array[Label] = []
var _card_title_labels: Array[Label] = []
var _card_desc_labels: Array[Label] = []
var _card_meta_labels: Array[Label] = []
var _build_strip_box: HBoxContainer
var _build_chips_flow: HFlowContainer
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
	_populate_current_build()
	_refresh_card_highlights(false)
	visible = true

	if _root_vbox != null:
		if _fade_tween != null and _fade_tween.is_valid():
			_fade_tween.kill()
		_root_vbox.modulate.a = 0.0
		_fade_tween = create_tween()
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.tween_property(_root_vbox, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
		for i in range(mini(current_cards.size(), _card_panels.size())):
			var p := _card_panels[i]
			p.modulate.a = 0.0
			var target_a := 1.0 if i == selected_index else 0.78
			_fade_tween.parallel().tween_property(p, "modulate:a", target_a, 0.18).set_delay(0.05 * float(i)).set_ease(Tween.EASE_OUT)


func select_card(idx: int) -> void:
	if current_cards.is_empty():
		return
	var next_idx := clampi(idx, 0, current_cards.size() - 1)
	selected_index = next_idx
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
	_backdrop.color = Color(0.020, 0.017, 0.028, 0.94)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	add_child(UI.make_vignette(0.75))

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
	_root_vbox.add_theme_constant_override("separation", 10)
	add_child(_root_vbox)

	_portal_badge_panel = UI.make_pill_badge("雷绳分支祭坛", UI.GOLD, 11)
	_portal_badge_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_portal_badge_label = _portal_badge_panel.get_child(0) as Label
	_root_vbox.add_child(_portal_badge_panel)

	_title_label = UI.make_label("", 32, UI.GOLD_BRIGHT, 6, true)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root_vbox.add_child(_title_label)

	_subtitle_label = UI.make_label("", 13, UI.TEXT_DIM, 2)
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root_vbox.add_child(_subtitle_label)

	_root_vbox.add_child(UI.make_divider(460.0, UI.GOLD_DIM))

	var cards_vbox := VBoxContainer.new()
	cards_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards_vbox.add_theme_constant_override("separation", 10)
	_root_vbox.add_child(cards_vbox)

	for i in range(3):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(740.0, 98.0)
		panel.focus_mode = Control.FOCUS_NONE
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var card_idx := i
		panel.mouse_entered.connect(func() -> void:
			_on_card_hovered(card_idx)
		)
		panel.gui_input.connect(func(ev: InputEvent) -> void:
			_on_card_gui_input(ev, card_idx)
		)
		cards_vbox.add_child(panel)
		_card_panels.append(panel)

		var card_hbox := HBoxContainer.new()
		card_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_hbox.add_theme_constant_override("separation", 16)
		panel.add_child(card_hbox)

		var emblem := UpgradeEmblem.new()
		emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		card_hbox.add_child(emblem)
		_card_emblems.append(emblem)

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

		var tag_lbl := UI.make_label("", 11, UI.TEXT_FAINT)
		tag_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_row.add_child(tag_lbl)
		_card_tag_labels.append(tag_lbl)

		var top_spacer := Control.new()
		top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(top_spacer)

		var meta_lbl := UI.make_label("", 12, UI.OK, 2)
		meta_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_row.add_child(meta_lbl)
		_card_meta_labels.append(meta_lbl)

		var desc_lbl := UI.make_label("", 13, UI.TEXT_DIM)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.custom_minimum_size = Vector2(530.0, 0.0)
		text_vbox.add_child(desc_lbl)
		_card_desc_labels.append(desc_lbl)

		var keycap := UI.make_keycap(str(i + 1), 11)
		keycap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		card_hbox.add_child(keycap)

	_build_strip_box = HBoxContainer.new()
	_build_strip_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_build_strip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_strip_box.add_theme_constant_override("separation", 8)
	_build_strip_box.visible = false
	_root_vbox.add_child(_build_strip_box)

	_build_strip_box.add_child(UI.make_label("当前构筑", 11, UI.TEXT_FAINT, 2))
	_build_chips_flow = HFlowContainer.new()
	_build_chips_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	_build_chips_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_chips_flow.add_theme_constant_override("h_separation", 6)
	_build_chips_flow.add_theme_constant_override("v_separation", 4)
	_build_strip_box.add_child(_build_chips_flow)

	var hint_row := UI.make_hint_row([["W/S", "选择"], ["1-3", "快选"], ["Space", "确认"]])
	hint_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_root_vbox.add_child(hint_row)


func _on_card_hovered(idx: int) -> void:
	if not visible or idx < 0 or idx >= current_cards.size() or idx == selected_index:
		return
	select_card(idx)


func _on_card_gui_input(event: InputEvent, idx: int) -> void:
	if not visible or idx < 0 or idx >= current_cards.size():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			selected_index = idx
			_refresh_card_highlights(false)
			confirm_selection()


func _play_ui_sfx(sfx_id: String) -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var am := tree.root.get_node_or_null("AudioManager")
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", sfx_id)


func _populate_cards() -> void:
	var is_rope := (current_portal_category == "rope")
	var portal_accent := UI.GOLD if is_rope else Color(0.40, 0.84, 0.66, 1.0)
	if _portal_badge_label != null:
		_portal_badge_label.text = "⚡ 雷绳分支祭坛" if is_rope else "✦ 元素与风场祭坛"
		_portal_badge_label.add_theme_color_override("font_color", portal_accent.lerp(UI.TEXT, 0.25))
	if _portal_badge_panel != null:
		var bsb := _portal_badge_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if bsb != null:
			bsb.bg_color = Color(portal_accent.r, portal_accent.g, portal_accent.b, 0.16)
			bsb.border_color = Color(portal_accent.r, portal_accent.g, portal_accent.b, 0.65)
	_title_label.text = "雷绳共鸣" if is_rope else "元素与风场"
	_subtitle_label.text = "选择一项强化 · 前往第 %d 室" % (GameManager.current_room_index + 1)

	for i in range(3):
		if i < current_cards.size():
			_card_panels[i].visible = true
			var upg := current_cards[i]
			var stacks := GameManager.get_upgrade_stacks(upg.id)
			var branch_name := "· 雷绳分支" if upg.sub_branch == "rope" else ("· 风场分支" if upg.sub_branch == "wind" else "· 元素分支")

			_card_emblems[i].configure(upg.id, upg.sub_branch, upg.icon_tag, upg.accent_color, i == selected_index)
			_card_tag_labels[i].text = branch_name
			_card_tag_labels[i].add_theme_color_override("font_color", upg.accent_color.lerp(UI.TEXT_DIM, 0.50))
			_card_title_labels[i].text = upg.title
			_card_desc_labels[i].text = upg.description
			_card_meta_labels[i].text = "Lv %d → %d" % [stacks, stacks + 1] if stacks > 0 else "✦ 新词条"
			_card_meta_labels[i].add_theme_color_override("font_color", UI.GOLD_BRIGHT if stacks > 0 else UI.OK)
		else:
			_card_panels[i].visible = false


func _populate_current_build() -> void:
	if _build_strip_box == null or _build_chips_flow == null:
		return
	for ch in _build_chips_flow.get_children():
		ch.queue_free()
	var seen: Dictionary = {}
	var has_any := false
	for upg in GameManager.acquired_upgrade_list:
		if upg == null or seen.has(upg.id):
			continue
		seen[upg.id] = true
		has_any = true
		_build_chips_flow.add_child(UI.make_upgrade_chip(upg, GameManager.get_upgrade_stacks(upg.id), true))
	_build_strip_box.visible = has_any


func _refresh_card_highlights(animate: bool = false) -> void:
	for i in range(_card_panels.size()):
		if i >= current_cards.size():
			continue
		var panel := _card_panels[i]
		var upg := current_cards[i]
		var is_sel := (i == selected_index)
		panel.add_theme_stylebox_override("panel", UI.card_style(is_sel, upg.accent_color))
		_card_emblems[i].configure(upg.id, upg.sub_branch, upg.icon_tag, upg.accent_color, is_sel)
		_card_title_labels[i].add_theme_color_override(
			"font_color",
			upg.accent_color.lerp(Color.WHITE, 0.40) if is_sel else UI.TEXT
		)
		panel.modulate = Color.WHITE if is_sel else Color(1.0, 1.0, 1.0, 0.78)
		panel.pivot_offset = panel.size * 0.5
		if i < _card_tweens.size() and _card_tweens[i] != null and _card_tweens[i].is_valid():
			_card_tweens[i].kill()
		var target_scale := Vector2(1.028, 1.028) if is_sel else Vector2.ONE
		if animate:
			if is_sel:
				panel.scale = Vector2(1.05, 1.05)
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
