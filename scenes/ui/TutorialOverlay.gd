class_name TutorialOverlay
extends CanvasLayer
## 教学关卡专属 UI 覆盖层：顶部任务卡片（含动态键帽）、右上角 6 步清单与过步庆祝提示条。

const UI := preload("res://scenes/ui/UITheme.gd")

var _mission_panel: PanelContainer
var _step_badge_label: Label
var _title_label: Label
var _progress_label: Label
var _instruction_label: Label
var _keycap_container: HBoxContainer

var _checklist_panel: PanelContainer
var _checklist_rows: Array[Label] = []

var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween = null


func _ready() -> void:
	layer = 22
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _exit_tree() -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = null


func _build_ui() -> void:
	# 1. 顶部居中教学任务卡片
	_mission_panel = PanelContainer.new()
	_mission_panel.name = "MissionPanel"
	_mission_panel.anchor_left = 0.5
	_mission_panel.anchor_right = 0.5
	_mission_panel.offset_left = 0.0
	_mission_panel.offset_top = 16.0
	_mission_panel.offset_right = 0.0
	_mission_panel.offset_bottom = 16.0
	_mission_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_mission_panel.grow_vertical = Control.GROW_DIRECTION_END
	_mission_panel.custom_minimum_size = Vector2(520.0, 0.0)
	_mission_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mission_panel.add_theme_stylebox_override(
		"panel",
		UI.panel_style(Color(0.06, 0.052, 0.068, 0.90), UI.FRAME, 1, 14.0)
	)
	add_child(_mission_panel)

	var m_vbox := VBoxContainer.new()
	m_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m_vbox.add_theme_constant_override("separation", 6)
	_mission_panel.add_child(m_vbox)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 12)
	m_vbox.add_child(header_row)

	_step_badge_label = UI.make_label("教学 1 / 6", 13, UI.GOLD, 3)
	_step_badge_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(_step_badge_label)

	_title_label = UI.make_label("", 18, UI.TEXT, 4, true)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(_title_label)

	_progress_label = UI.make_label("", 14, UI.GOLD, 3)
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_progress_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(_progress_label)

	var div := UI.make_divider(480.0, UI.FRAME_DIM)
	m_vbox.add_child(div)

	_instruction_label = UI.make_label("", 13, UI.TEXT_DIM, 2)
	_instruction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_instruction_label.custom_minimum_size = Vector2(480.0, 0.0)
	m_vbox.add_child(_instruction_label)

	_keycap_container = HBoxContainer.new()
	_keycap_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keycap_container.alignment = BoxContainer.ALIGNMENT_BEGIN
	_keycap_container.add_theme_constant_override("separation", 6)
	m_vbox.add_child(_keycap_container)

	# 2. 右上角紧凑 6 步清单
	_checklist_panel = PanelContainer.new()
	_checklist_panel.name = "ChecklistPanel"
	_checklist_panel.anchor_left = 1.0
	_checklist_panel.anchor_right = 1.0
	_checklist_panel.offset_left = -226.0
	_checklist_panel.offset_top = 16.0
	_checklist_panel.offset_right = -18.0
	_checklist_panel.offset_bottom = 16.0
	_checklist_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_checklist_panel.grow_vertical = Control.GROW_DIRECTION_END
	_checklist_panel.custom_minimum_size = Vector2(208.0, 0.0)
	_checklist_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_checklist_panel.add_theme_stylebox_override(
		"panel",
		UI.panel_style(Color(0.055, 0.048, 0.062, 0.80), UI.FRAME_DIM, 1, 10.0)
	)
	add_child(_checklist_panel)

	var c_vbox := VBoxContainer.new()
	c_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_vbox.add_theme_constant_override("separation", 4)
	_checklist_panel.add_child(c_vbox)

	var c_title := UI.make_label("试炼进度", 13, UI.GOLD, 3, true)
	c_vbox.add_child(c_title)

	var c_div := UI.make_divider(180.0, UI.FRAME_DIM)
	c_vbox.add_child(c_div)

	_checklist_rows.clear()
	for i in range(6):
		var row_lbl := UI.make_label("", 12, UI.TEXT_FAINT, 2)
		c_vbox.add_child(row_lbl)
		_checklist_rows.append(row_lbl)

	var footer_div := UI.make_divider(180.0, UI.FRAME_DIM)
	c_vbox.add_child(footer_div)

	var footer_lbl := UI.make_label("[F1] 跳过步骤  ·  [R] 重置", 11, UI.TEXT_FAINT, 2)
	footer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_vbox.add_child(footer_lbl)

	# 3. 过步庆祝提示条（默认隐藏）
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.offset_left = 0.0
	_toast_panel.offset_top = 148.0
	_toast_panel.offset_right = 0.0
	_toast_panel.offset_bottom = 148.0
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.grow_vertical = Control.GROW_DIRECTION_END
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override(
		"panel",
		UI.panel_style(Color(0.08, 0.14, 0.10, 0.92), UI.OK, 2, 10.0)
	)
	add_child(_toast_panel)

	_toast_label = UI.make_label("", 16, UI.OK, 4, true)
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
	if _title_label != null:
		_title_label.text = title
		_title_label.add_theme_color_override("font_color", UI.TEXT)
	if _progress_label != null:
		_progress_label.text = progress_text
		_progress_label.add_theme_color_override("font_color", UI.GOLD)
	if _instruction_label != null:
		_instruction_label.text = instruction

	_rebuild_keycaps(key_hints)
	_refresh_checklist(step_idx, step_titles, completed_count)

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
			_progress_label.add_theme_color_override("font_color", UI.GOLD)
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
		_title_label.add_theme_color_override("font_color", UI.GOLD)
	if _progress_label != null:
		_progress_label.text = "6 / 6 ✓"
		_progress_label.add_theme_color_override("font_color", UI.OK)
	if _instruction_label != null:
		_instruction_label.text = "你已掌握雷绳、画圈落雷、元素桩与共鸣通道、风场扩散及破盾护线。步入上方金色传送门开始正式冒险！"

	_rebuild_keycaps([["WASD", "步入传送门"], ["R", "重新练习"]])
	_refresh_checklist(step_titles.size(), step_titles, step_titles.size())
	show_step_cleared("✓ 全部 6 项教学试炼完成！上方传送门已开启")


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
		if i >= step_titles.size():
			lbl.visible = false
			continue
		lbl.visible = true
		var title := step_titles[i]
		if i < completed_count:
			lbl.text = "✓ %d. %s" % [i + 1, title]
			lbl.add_theme_color_override("font_color", UI.OK)
		elif i == active_idx:
			lbl.text = "▶ %d. %s" % [i + 1, title]
			lbl.add_theme_color_override("font_color", UI.GOLD)
		else:
			lbl.text = "○ %d. %s" % [i + 1, title]
			lbl.add_theme_color_override("font_color", UI.TEXT_FAINT)
