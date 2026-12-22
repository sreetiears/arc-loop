class_name TutorialOverlay
extends CanvasLayer
## 教学关卡专属 UI 覆盖层：顶部轻量单焦点任务卡片（6 段微进度条 + 一行目标 + 动态键帽）、右上极简快捷胶囊与底部过步提示条。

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
	# 1. 顶部居中轻量单焦点教学任务卡（精简高度与留白，彻底消除顶栏拥挤感）
	_mission_panel = PanelContainer.new()
	_mission_panel.name = "MissionPanel"
	_mission_panel.anchor_left = 0.5
	_mission_panel.anchor_right = 0.5
	_mission_panel.offset_left = 0.0
	_mission_panel.offset_top = 12.0
	_mission_panel.offset_right = 0.0
	_mission_panel.offset_bottom = 12.0
	_mission_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_mission_panel.grow_vertical = Control.GROW_DIRECTION_END
	_mission_panel.custom_minimum_size = Vector2(412.0, 0.0)
	_mission_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mission_sb := StyleBoxFlat.new()
	mission_sb.bg_color = Color(0.064, 0.056, 0.078, 0.86)
	mission_sb.border_color = Color(UI.GOLD_DIM.r, UI.GOLD_DIM.g, UI.GOLD_DIM.b, 0.72)
	mission_sb.set_border_width_all(1)
	mission_sb.border_width_top = 2
	mission_sb.set_corner_radius_all(5)
	mission_sb.content_margin_left = 18.0
	mission_sb.content_margin_right = 18.0
	mission_sb.content_margin_top = 11.0
	mission_sb.content_margin_bottom = 11.0
	mission_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	mission_sb.shadow_size = 10
	mission_sb.shadow_offset = Vector2(0.0, 4.0)
	_mission_panel.add_theme_stylebox_override("panel", mission_sb)
	add_child(_mission_panel)

	var m_vbox := VBoxContainer.new()
	m_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m_vbox.add_theme_constant_override("separation", 7)
	_mission_panel.add_child(m_vbox)

	# 顶部 6 段极简进度细条
	var seg_row := HBoxContainer.new()
	seg_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seg_row.add_theme_constant_override("separation", 6)
	m_vbox.add_child(seg_row)
	_step_segments.clear()
	for _s in range(6):
		var seg := ColorRect.new()
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.custom_minimum_size = Vector2(0.0, 3.0)
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seg.color = UI.FRAME_DIM
		seg_row.add_child(seg)
		_step_segments.append(seg)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 8)
	m_vbox.add_child(header_row)

	var badge_pill := UI.make_pill_badge("1 / 6", UI.GOLD, 11)
	badge_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(badge_pill)
	_step_badge_label = badge_pill.get_child(0) as Label

	_title_label = UI.make_label("", 16, UI.TEXT, 3, true)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(_title_label)

	_progress_label = UI.make_label("", 13, UI.GOLD_BRIGHT, 3)
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_progress_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(_progress_label)

	_instruction_label = UI.make_label("", 13, Color(0.90, 0.87, 0.80, 0.96), 2)
	_instruction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_instruction_label.custom_minimum_size = Vector2(376.0, 0.0)
	m_vbox.add_child(_instruction_label)

	_keycap_container = HBoxContainer.new()
	_keycap_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keycap_container.alignment = BoxContainer.ALIGNMENT_BEGIN
	_keycap_container.add_theme_constant_override("separation", 6)
	m_vbox.add_child(_keycap_container)

	# 2. 右上角极简操作胶囊（取消全量 6 步清单墙，保留轻量化跳步/重置入口）
	_checklist_panel = PanelContainer.new()
	_checklist_panel.name = "ChecklistPanel"
	_checklist_panel.anchor_left = 1.0
	_checklist_panel.anchor_right = 1.0
	_checklist_panel.offset_left = -16.0
	_checklist_panel.offset_top = 14.0
	_checklist_panel.offset_right = -16.0
	_checklist_panel.offset_bottom = 14.0
	_checklist_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_checklist_panel.grow_vertical = Control.GROW_DIRECTION_END
	_checklist_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var util_sb := StyleBoxFlat.new()
	util_sb.bg_color = Color(0.060, 0.052, 0.074, 0.72)
	util_sb.border_color = Color(UI.FRAME_DIM.r, UI.FRAME_DIM.g, UI.FRAME_DIM.b, 0.72)
	util_sb.set_border_width_all(1)
	util_sb.set_corner_radius_all(4)
	util_sb.content_margin_left = 12.0
	util_sb.content_margin_right = 12.0
	util_sb.content_margin_top = 6.0
	util_sb.content_margin_bottom = 6.0
	_checklist_panel.add_theme_stylebox_override("panel", util_sb)
	add_child(_checklist_panel)

	var util_row := UI.make_hint_row([["F1", "跳过本步"], ["R", "重置"]], 11)
	_checklist_panel.add_child(util_row)
	_checklist_rows.clear()
	_checklist_panels.clear()

	# 3. 底部居中过步庆祝提示条（置于战场下方安全区，与顶部任务卡/敌群零重叠）
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = 0.0
	_toast_panel.offset_top = -126.0
	_toast_panel.offset_right = 0.0
	_toast_panel.offset_bottom = -126.0
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var toast_sb := UI.panel_style(Color(0.075, 0.145, 0.105, 0.92), UI.OK, 2, 10.0)
	toast_sb.content_margin_left = 20.0
	toast_sb.content_margin_right = 20.0
	toast_sb.set_corner_radius_all(4)
	_toast_panel.add_theme_stylebox_override("panel", toast_sb)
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
		_step_badge_label.text = "%d / %d" % [step_idx + 1, total_steps]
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
		_mission_panel.scale = Vector2(1.02, 1.02)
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
	_toast_panel.scale = Vector2(1.06, 1.06)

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
		_instruction_label.text = "步入上方金色传送门开始正式冒险，或从右侧门返回主菜单。"

	_refresh_segments(step_titles.size(), step_titles.size())
	_rebuild_keycaps([["WASD", "步入传送门"], ["R", "重新练习"]])
	_refresh_checklist(step_titles.size(), step_titles, step_titles.size())
	show_step_cleared("✓ 全部 6 项教学完成！上方传送门已开启")


func _refresh_segments(active_idx: int, completed_count: int) -> void:
	for i in range(_step_segments.size()):
		if i < completed_count:
			_step_segments[i].color = UI.OK
		elif i == active_idx:
			_step_segments[i].color = UI.GOLD_BRIGHT
		else:
			_step_segments[i].color = Color(0.24, 0.21, 0.26, 0.85)


func _rebuild_keycaps(key_hints: Array) -> void:
	if _keycap_container == null:
		return
	for ch in _keycap_container.get_children():
		ch.queue_free()
	if key_hints.is_empty():
		return
	var row := UI.make_hint_row(key_hints, 11)
	_keycap_container.add_child(row)


func _refresh_checklist(_active_idx: int, _step_titles: Array[String], _completed_count: int) -> void:
	pass
