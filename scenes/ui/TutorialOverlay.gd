class_name TutorialOverlay
extends CanvasLayer
## 教学关卡专属 UI 覆盖层：顶部紧凑任务卡片（含 6 段进度条与动态键帽）、右上角 6 步清单与过步庆祝提示条。

const UI := preload("res://scenes/ui/UITheme.gd")

var _mission_panel: PanelContainer
var _step_segments: Array[ColorRect] = []
var _step_badge_label: Label
var _title_label: Label
var _progress_label: Label
var _instruction_label: Label
var _keycap_container: HBoxContainer

var _checklist_panel: PanelContainer
var _checklist_rows: Array[Label] = []
var _checklist_panels: Array[PanelContainer] = []

var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween = null
var _mission_tween: Tween = null


func _ready() -> void:
	layer = 22
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	EventBus.pause_toggled.connect(_on_pause_toggled)


func _exit_tree() -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = null
	if _mission_tween != null and _mission_tween.is_valid():
		_mission_tween.kill()
	_mission_tween = null


func _on_pause_toggled(paused: bool) -> void:
	var show_ui := not paused
	if _mission_panel != null:
		_mission_panel.visible = show_ui
	if _checklist_panel != null:
		_checklist_panel.visible = show_ui
	if not show_ui and _toast_panel != null:
		_toast_panel.visible = false


func _build_ui() -> void:
	# 1. 顶部居中紧凑教学任务卡片（448px 宽，与左右传送门零遮挡）
	_mission_panel = PanelContainer.new()
	_mission_panel.name = "MissionPanel"
	_mission_panel.anchor_left = 0.5
	_mission_panel.anchor_right = 0.5
	_mission_panel.offset_left = 0.0
	_mission_panel.offset_top = 14.0
	_mission_panel.offset_right = 0.0
	_mission_panel.offset_bottom = 14.0
	_mission_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_mission_panel.grow_vertical = Control.GROW_DIRECTION_END
	_mission_panel.custom_minimum_size = Vector2(448.0, 0.0)
	_mission_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mission_panel.add_theme_stylebox_override("panel", UI.modal_frame_style(UI.GOLD_DIM, 13.0))
	add_child(_mission_panel)

	var m_vbox := VBoxContainer.new()
	m_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m_vbox.add_theme_constant_override("separation", 6)
	_mission_panel.add_child(m_vbox)

	# 顶部 6 段可视化进度条
	var seg_row := HBoxContainer.new()
	seg_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seg_row.add_theme_constant_override("separation", 4)
	m_vbox.add_child(seg_row)
	_step_segments.clear()
	for _s in range(6):
		var seg := ColorRect.new()
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.custom_minimum_size = Vector2(0.0, 4.0)
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seg.color = UI.FRAME_DIM
		seg_row.add_child(seg)
		_step_segments.append(seg)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 10)
	m_vbox.add_child(header_row)

	var badge_pill := UI.make_pill_badge("教学 1 / 6", UI.GOLD, 11)
	badge_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(badge_pill)
	_step_badge_label = badge_pill.get_child(0) as Label

	_title_label = UI.make_label("", 17, UI.TEXT, 4, true)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(_title_label)

	_progress_label = UI.make_label("", 13, UI.GOLD_BRIGHT, 3)
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_progress_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(_progress_label)

	var div := UI.make_divider(410.0, UI.FRAME_DIM)
	m_vbox.add_child(div)

	_instruction_label = UI.make_label("", 13, UI.TEXT, 2)
	_instruction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_instruction_label.custom_minimum_size = Vector2(416.0, 0.0)
	m_vbox.add_child(_instruction_label)

	_keycap_container = HBoxContainer.new()
	_keycap_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keycap_container.alignment = BoxContainer.ALIGNMENT_BEGIN
	_keycap_container.add_theme_constant_override("separation", 6)
	m_vbox.add_child(_keycap_container)

	# 2. 右上角紧凑 6 步清单（高对比可读性 + 当前步金色左描边）
	_checklist_panel = PanelContainer.new()
	_checklist_panel.name = "ChecklistPanel"
	_checklist_panel.anchor_left = 1.0
	_checklist_panel.anchor_right = 1.0
	_checklist_panel.offset_left = -218.0
	_checklist_panel.offset_top = 14.0
	_checklist_panel.offset_right = -16.0
	_checklist_panel.offset_bottom = 14.0
	_checklist_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_checklist_panel.grow_vertical = Control.GROW_DIRECTION_END
	_checklist_panel.custom_minimum_size = Vector2(202.0, 0.0)
	_checklist_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_checklist_panel.add_theme_stylebox_override("panel", UI.panel_style(Color(0.065, 0.056, 0.078, 0.88), UI.FRAME, 1, 11.0))
	add_child(_checklist_panel)

	var c_vbox := VBoxContainer.new()
	c_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_vbox.add_theme_constant_override("separation", 3)
	_checklist_panel.add_child(c_vbox)

	var c_title := UI.make_label("试炼进度", 13, UI.GOLD_BRIGHT, 3, true)
	c_vbox.add_child(c_title)

	var c_div := UI.make_divider(176.0, UI.FRAME)
	c_vbox.add_child(c_div)

	_checklist_rows.clear()
	_checklist_panels.clear()
	for i in range(6):
		var row_p := PanelContainer.new()
		row_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		var row_lbl := UI.make_label("", 12, UI.TEXT_DIM, 2)
		row_p.add_child(row_lbl)
		c_vbox.add_child(row_p)
		_checklist_panels.append(row_p)
		_checklist_rows.append(row_lbl)

	var footer_div := UI.make_divider(176.0, UI.FRAME_DIM)
	c_vbox.add_child(footer_div)

	var footer_lbl := UI.make_label("[F1] 跳过步骤  ·  [R] 重置", 11, UI.TEXT_DIM, 2)
	footer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_vbox.add_child(footer_lbl)

	# 3. 过步庆祝提示条（默认隐藏）
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.offset_left = 0.0
	_toast_panel.offset_top = 154.0
	_toast_panel.offset_right = 0.0
	_toast_panel.offset_bottom = 154.0
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.grow_vertical = Control.GROW_DIRECTION_END
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override(
		"panel",
		UI.panel_style(Color(0.08, 0.16, 0.11, 0.94), UI.OK, 2, 10.0)
	)
	add_child(_toast_panel)

	_toast_label = UI.make_label("", 15, UI.OK, 4, true)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_panel.add_child(_toast_label)


func set_step_data(
	step_idx: int,
	total_steps: int,
	title: String,
	instruction: String,
	progress_text: String,
	key_hints: Array,
	step_titles: Array[String],
	completed_count: int
) -> void:
	if _step_badge_label != null:
		_step_badge_label.text = "教学 %d / %d" % [step_idx + 1, total_steps]
		_step_badge_label.add_theme_color_override("font_color", UI.GOLD_BRIGHT)
	if _title_label != null:
		_title_label.text = title
		_title_label.add_theme_color_override("font_color", UI.TEXT)
	if _progress_label != null:
		_progress_label.text = progress_text
		_progress_label.add_theme_color_override("font_color", UI.GOLD_BRIGHT)
	if _instruction_label != null:
		_instruction_label.text = instruction

	_refresh_segments(step_idx, completed_count)
	_rebuild_keycaps(key_hints)
	_refresh_checklist(step_idx, step_titles, completed_count)

	if _mission_panel != null and _mission_panel.visible:
		if _mission_tween != null and _mission_tween.is_valid():
			_mission_tween.kill()
		_mission_panel.pivot_offset = _mission_panel.size * 0.5
		_mission_panel.scale = Vector2(1.025, 1.025)
		_mission_tween = create_tween()
		_mission_tween.tween_property(_mission_panel, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT)

	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
		_toast_tween = null
	if _toast_panel != null and _toast_panel.visible:
		_toast_tween = create_tween()
		_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.10)
		_toast_tween.tween_callback(func() -> void:
			if _toast_panel != null and is_instance_valid(_toast_panel):
				_toast_panel.visible = false
		)


func update_progress(progress_text: String, instruction_override: String = "") -> void:
	if _progress_label != null:
		_progress_label.text = progress_text
		if progress_text.contains("✓") or progress_text.contains("完成"):
			_progress_label.add_theme_color_override("font_color", UI.OK)
		else:
			_progress_label.add_theme_color_override("font_color", UI.GOLD_BRIGHT)
	if not instruction_override.is_empty() and _instruction_label != null:
		_instruction_label.text = instruction_override


func show_step_cleared(banner_text: String) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_label.text = banner_text
	_toast_panel.visible = true
	_toast_panel.modulate.a = 1.0
	_toast_panel.pivot_offset = _toast_panel.size * 0.5
	_toast_panel.scale = Vector2(1.08, 1.08)

	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "scale", Vector2.ONE, 0.14).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_interval(0.55)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.20)
	_toast_tween.tween_callback(func() -> void:
		if _toast_panel != null and is_instance_valid(_toast_panel):
			_toast_panel.visible = false
	)


func show_tutorial_completed(step_titles: Array[String]) -> void:
	if _step_badge_label != null:
		_step_badge_label.text = "试炼通关"
		_step_badge_label.add_theme_color_override("font_color", UI.OK)
	if _title_label != null:
		_title_label.text = "全部教学已完成！"
		_title_label.add_theme_color_override("font_color", UI.GOLD_BRIGHT)
	if _progress_label != null:
		_progress_label.text = "6 / 6 ✓"
		_progress_label.add_theme_color_override("font_color", UI.OK)
	if _instruction_label != null:
		_instruction_label.text = "你已掌握雷绳、画圈落雷、元素桩与共鸣通道、风场扩散及破盾护线。步入上方金色传送门开始正式冒险！"

	_refresh_segments(step_titles.size(), step_titles.size())
	_rebuild_keycaps([["WASD", "步入传送门"], ["R", "重新练习"]])
	_refresh_checklist(step_titles.size(), step_titles, step_titles.size())
	show_step_cleared("✓ 全部 6 项教学试炼完成！上方传送门已开启")


func _refresh_segments(active_idx: int, completed_count: int) -> void:
	for i in range(_step_segments.size()):
		if i < completed_count:
			_step_segments[i].color = UI.OK
		elif i == active_idx:
			_step_segments[i].color = UI.GOLD_BRIGHT
		else:
			_step_segments[i].color = Color(0.24, 0.21, 0.26, 0.90)


func _rebuild_keycaps(key_hints: Array) -> void:
	if _keycap_container == null:
		return
	for ch in _keycap_container.get_children():
		ch.queue_free()
	if key_hints.is_empty():
		return
	var row := UI.make_hint_row(key_hints, 12)
	_keycap_container.add_child(row)


func _refresh_checklist(active_idx: int, step_titles: Array[String], completed_count: int) -> void:
	for i in range(_checklist_rows.size()):
		var lbl := _checklist_rows[i]
		var row_p := _checklist_panels[i] if i < _checklist_panels.size() else null
		if i >= step_titles.size():
			if row_p != null:
				row_p.visible = false
			continue
		if row_p != null:
			row_p.visible = true
		var title := step_titles[i]
		if i < completed_count:
			lbl.text = "✓ %d. %s" % [i + 1, title]
			lbl.add_theme_color_override("font_color", UI.OK)
			if row_p != null:
				var empty_sb := StyleBoxEmpty.new()
				empty_sb.content_margin_left = 6.0
				empty_sb.content_margin_top = 1.0
				empty_sb.content_margin_bottom = 1.0
				row_p.add_theme_stylebox_override("panel", empty_sb)
		elif i == active_idx:
			lbl.text = "▸ %d. %s" % [i + 1, title]
			lbl.add_theme_color_override("font_color", UI.GOLD_BRIGHT)
			if row_p != null:
				var act_sb := StyleBoxFlat.new()
				act_sb.bg_color = Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.14)
				act_sb.border_color = UI.GOLD
				act_sb.border_width_left = 3
				act_sb.set_corner_radius_all(2)
				act_sb.content_margin_left = 6.0
				act_sb.content_margin_right = 4.0
				act_sb.content_margin_top = 2.0
				act_sb.content_margin_bottom = 2.0
				row_p.add_theme_stylebox_override("panel", act_sb)
		else:
			lbl.text = "○ %d. %s" % [i + 1, title]
			lbl.add_theme_color_override("font_color", UI.TEXT_DIM)
			if row_p != null:
				var idle_sb := StyleBoxEmpty.new()
				idle_sb.content_margin_left = 6.0
				idle_sb.content_margin_top = 1.0
				idle_sb.content_margin_bottom = 1.0
				row_p.add_theme_stylebox_override("panel", idle_sb)
