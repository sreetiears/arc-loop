class_name LightningZone
extends Node2D
## 闭合回路落雷区域：显示多边形光域、品质评级，并按品质映射频率与倍率降下无 ICD 落雷。

@export var base_lightning_damage: float = 55.0

var enclosed_pylon_count: int = 0
var _strikes_executed: int = 0

var _polygon: PackedVector2Array = PackedVector2Array()
var _raw_loop_aabb: Rect2 = Rect2()
var _loop_aabb: Rect2 = Rect2()
var _loop_aabb_margin: float = 0.0
var _centroid: Vector2 = Vector2.ZERO
var _quality: float = 0.0
var _circularity: float = 0.0
var _grade: String = "OK"
var _multiplier: float = 1.0
var _duration: float = 0.6
var _strike_interval: float = 0.5
var _elapsed: float = 0.0
var _strike_timer: float = 0.0
const EMBER_ARC_INTERVAL: float = 0.25
const EMBER_ARC_TTL: float = 0.16

var _ember_phase: bool = false
var _ember_remaining: float = 0.0
var _ember_duration: float = 2.5
var _ember_tick_timer: float = 0.0
var _ember_tick_interval: float = 0.5
var _ember_arc_timer: float = 0.0
var _accent_color: Color = Color(0.68, 0.36, 0.98, 1.0)
var _core_gold_color: Color = Color(1.0, 0.92, 0.56, 1.0)
var _strike_flash_timer: float = 0.0

# 每条闪电表现记录：{ "points": PackedVector2Array, "branches": Array[PackedVector2Array], "claws": Array[PackedVector2Array], "sky_rift": PackedVector2Array, "impact": Vector2, "ttl": float, "max_ttl": float, "is_finisher": bool }
var _active_bolts: Array[Dictionary] = []
# 余烬电网跳跃电弧：{ "points": PackedVector2Array, "ttl": float, "max_ttl": float }
var _ember_arcs: Array[Dictionary] = []
var _poly_node: Polygon2D
var _poly_mat: ShaderMaterial
var _border_ink_line: Line2D
var _border_line: Line2D
var _grade_label: Label
var _cached_vfx_manager: Node
var _cached_cum_len: PackedFloat64Array = PackedFloat64Array()
var _cached_perimeter: float = 0.0
var _had_canvas_draw: bool = false
var _has_closure_gap: bool = false
var _closure_gap_from: Vector2 = Vector2.ZERO
var _closure_gap_to: Vector2 = Vector2.ZERO
var _closure_gap_arc_pts: PackedVector2Array = PackedVector2Array()
var _enclosed_pylon_positions: Array[Vector2] = []
var _enclosed_pylon_elements: Array[int] = []
var _sweep_poly_scratch: PackedVector2Array = PackedVector2Array()


func setup(
	loop_poly: PackedVector2Array,
	quality: float,
	circularity: float,
	grade: String,
	multiplier: float,
	duration: float,
	strike_interval: float
) -> void:
	_polygon = loop_poly
	_quality = quality
	_circularity = circularity
	_grade = grade
	_multiplier = multiplier
	_duration = maxf(0.35, duration)
	_strike_interval = maxf(0.15, strike_interval)
	_centroid = _compute_centroid(_polygon)
	_update_loop_aabb()
	_rebuild_perimeter_cache()

	match _grade:
		"PERFECT":
			_accent_color = Color(0.84, 0.44, 1.0, 1.0)
			_core_gold_color = Color(1.0, 0.90, 0.44, 1.0)
		"GREAT":
			_accent_color = Color(0.72, 0.38, 1.0, 1.0)
			_core_gold_color = Color(1.0, 0.94, 0.64, 1.0)
		_:
			_accent_color = Color(0.56, 0.42, 0.96, 1.0)
			_core_gold_color = Color(0.92, 0.88, 1.0, 1.0)


func configure_closure_fx(
	has_gap: bool,
	gap_from: Vector2,
	gap_to: Vector2,
	pylon_positions: Array[Vector2],
	pylon_elements: Array[int] = []
) -> void:
	_has_closure_gap = has_gap
	_closure_gap_from = gap_from
	_closure_gap_to = gap_to
	_closure_gap_arc_pts = _generate_fractal_bolt(gap_from, gap_to, 2, 10.0) if (has_gap and gap_from.distance_squared_to(gap_to) > 4.0) else PackedVector2Array()
	_enclosed_pylon_positions = pylon_positions.duplicate()
	_enclosed_pylon_elements = pylon_elements.duplicate()


func _ready() -> void:
	z_index = 5
	_build_visuals()
	_execute_strike()


func _exit_tree() -> void:
	_active_bolts.clear()
	_ember_arcs.clear()
	_sync_vfx_fractal_budget(0)


func _build_visuals() -> void:
	_poly_node = Polygon2D.new()
	_poly_node.polygon = _polygon
	var vfx := _get_vfx_manager()
	var zone_shader: Shader = null
	if vfx != null and vfx.has_method("get_lightning_zone_shader"):
		zone_shader = vfx.call("get_lightning_zone_shader") as Shader
	if zone_shader != null:
		_poly_mat = ShaderMaterial.new()
		_poly_mat.shader = zone_shader
		var tier_val := 2.0 if _grade == "PERFECT" else (1.0 if _grade == "GREAT" else 0.0)
		_poly_mat.set_shader_parameter("base_color", _accent_color)
		_poly_mat.set_shader_parameter("accent_color", _core_gold_color)
		_poly_mat.set_shader_parameter("grade_tier", tier_val)
		_poly_mat.set_shader_parameter("flash_boost", 1.0)
		_poly_mat.set_shader_parameter("ember_mode", 0.0)
		_poly_node.material = _poly_mat
		_poly_node.color = Color(1.0, 1.0, 1.0, 1.0)
	else:
		_poly_node.color = Color(minf(_accent_color.r, 1.0) * 0.42, minf(_accent_color.g, 1.0) * 0.35, minf(_accent_color.b, 1.0) * 0.48, 0.14)
	add_child(_poly_node)

	_border_ink_line = Line2D.new()
	_border_ink_line.closed = true
	_border_ink_line.width = 5.4 if _grade == "PERFECT" else (4.6 if _grade == "GREAT" else 4.0)
	_border_ink_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_border_ink_line.default_color = Color(0.07, 0.06, 0.09, 0.85)
	_border_ink_line.points = _polygon
	add_child(_border_ink_line)

	_border_line = Line2D.new()
	_border_line.closed = true
	_border_line.width = 3.0 if _grade == "PERFECT" else (2.4 if _grade == "GREAT" else 2.0)
	_border_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_border_line.default_color = _accent_color.lerp(_core_gold_color, 0.35 if _grade == "PERFECT" else 0.12)
	_border_line.points = _polygon
	add_child(_border_line)

	_grade_label = Label.new()
	_grade_label.text = "%s ×%.1f  (Q=%.2f)" % [_grade, _multiplier, _circularity]
	_grade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_grade_label.position = _centroid + Vector2(-110.0, -16.0)
	_grade_label.size = Vector2(220.0, 28.0)
	_grade_label.add_theme_font_size_override("font_size", 18 if _grade == "PERFECT" else 14)
	var lbl_col := _core_gold_color if _grade == "PERFECT" else _accent_color.lerp(Color.WHITE, 0.25)
	_grade_label.add_theme_color_override("font_color", Color(lbl_col.r, lbl_col.g, lbl_col.b, 0.96))
	_grade_label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.07, 1.0))
	_grade_label.add_theme_constant_override("outline_size", 4)
	add_child(_grade_label)


func _process(delta: float) -> void:
	# 先衰减既有落雷分形闪电与余烬电弧寿命，防止大 delta 下同帧新生成的电弧被立即清除
	var arcs_changed := false
	for i in range(_active_bolts.size() - 1, -1, -1):
		_active_bolts[i]["ttl"] = float(_active_bolts[i]["ttl"]) - delta
		if float(_active_bolts[i]["ttl"]) <= 0.0:
			_active_bolts.remove_at(i)
			arcs_changed = true

	for i in range(_ember_arcs.size() - 1, -1, -1):
		_ember_arcs[i]["ttl"] = float(_ember_arcs[i]["ttl"]) - delta
		if float(_ember_arcs[i]["ttl"]) <= 0.0:
			_ember_arcs.remove_at(i)
			arcs_changed = true

	if arcs_changed:
		_sync_vfx_fractal_budget()

	if _strike_flash_timer > 0.0:
		_strike_flash_timer = maxf(0.0, _strike_flash_timer - delta)
	if _poly_mat != null:
		var flash_val := maxf(clampf(_strike_flash_timer / 0.14, 0.0, 1.0), clampf(1.0 - (_elapsed / 0.14), 0.0, 1.0) if not _ember_phase else 0.0)
		_poly_mat.set_shader_parameter("flash_boost", flash_val)
		_poly_mat.set_shader_parameter("ember_mode", 1.0 if _ember_phase else 0.0)

	if not _ember_phase:
		_elapsed += delta
		_strike_timer += delta

		if _elapsed < _duration - 0.08 and _strike_timer >= _strike_interval - 0.0001:
			_strike_timer = maxf(0.0, _strike_timer - _strike_interval)
			_execute_strike()

		# 淡出边框与区域填充
		var has_ember := (
			(_grade == "PERFECT" or _grade == "GREAT")
			and GameManager != null
			and GameManager.has_upgrade("rope_ember_grid")
		)
		var remain_ratio := clampf(1.0 - (_elapsed / _duration), 0.0, 1.0)
		var snap_boost := clampf(1.0 - (_elapsed / 0.12), 0.0, 1.0) * 0.85
		if _poly_node:
			var base_a := maxf(0.35, remain_ratio) if has_ember else remain_ratio
			_poly_node.modulate.a = clampf(base_a + snap_boost * 0.45, 0.0, 1.0)
		if _border_ink_line:
			_border_ink_line.modulate.a = maxf(0.45, remain_ratio) if has_ember else remain_ratio
		if _border_line:
			_border_line.modulate.a = maxf(0.45, remain_ratio) if has_ember else remain_ratio
		if _grade_label:
			_grade_label.modulate.a = minf(1.0, remain_ratio * 1.8)

		if _elapsed >= _duration:
			if has_ember:
				_ember_phase = true
				_ember_remaining = _ember_duration
				_ember_tick_timer = 0.0
				_ember_arc_timer = 0.0
				_execute_ember_tick()
				_spawn_ember_arcs()
			elif _active_bolts.is_empty() and _ember_arcs.is_empty():
				queue_free()
				return
	else:
		_ember_remaining -= delta
		_ember_tick_timer += delta
		_ember_arc_timer += delta
		if _ember_remaining > 0.05 and _ember_tick_timer >= _ember_tick_interval:
			_ember_tick_timer -= _ember_tick_interval
			_execute_ember_tick()
		if _ember_remaining > 0.05 and _ember_arc_timer >= EMBER_ARC_INTERVAL:
			_ember_arc_timer -= EMBER_ARC_INTERVAL
			_spawn_ember_arcs()

		var ember_ratio := clampf(_ember_remaining / maxf(0.01, _ember_duration), 0.0, 1.0)
		if _poly_node:
			_poly_node.modulate.a = 0.42 * ember_ratio
		if _border_ink_line:
			_border_ink_line.modulate.a = 0.55 * ember_ratio
		if _border_line:
			_border_line.modulate.a = 0.55 * ember_ratio
		if _grade_label:
			_grade_label.modulate.a = 0.0

		if _ember_remaining <= 0.0 and _active_bolts.is_empty() and _ember_arcs.is_empty():
			queue_free()
			return

	var needs_draw := (
		not _active_bolts.is_empty()
		or not _ember_arcs.is_empty()
		or _elapsed < 0.12
		or (_enclosed_pylon_positions.size() >= 2 and _elapsed < 0.45)
		or ((_grade == "GREAT" or _grade == "PERFECT") and _polygon.size() >= 3)
	)
	if needs_draw or _had_canvas_draw:
		queue_redraw()
		_had_canvas_draw = needs_draw


func _execute_strike() -> void:
	_refresh_loop_aabb_if_needed()
	var use_grid := EnemySpatialGrid != null and not _polygon.is_empty()
	var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if use_grid else ([] as Array[Node2D])
	var enemy_count: int = EnemySpatialGrid.query_aabb_into(_loop_aabb, query_buf) if use_grid else 0
	var hit_any := false
	var hit_enemy_count := 0
	var hit_boss := false
	var strike_focus_sum := Vector2.ZERO
	var bolts_spawned := 0
	var is_final_heavy := (
		_strikes_executed >= 1
		and (_grade == "GREAT" or _grade == "PERFECT")
		and (_elapsed + _strike_interval >= _duration - 0.08)
	)
	var dmg := base_lightning_damage * _multiplier * (1.35 if is_final_heavy else 1.0)

	for i in range(enemy_count):
		var enemy := query_buf[i]
		var enemy_radius := 18.0
		var enemy_base := enemy as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			enemy_radius = enemy_base.hit_radius
		elif enemy is TestEnemy:
			enemy_radius = (enemy as TestEnemy).hit_radius
		elif enemy.has_method("get_hit_radius"):
			enemy_radius = float(enemy.call("get_hit_radius"))

		if _is_point_covered_by_loop(enemy.global_position, enemy_radius + 8.0):
			hit_any = true
			hit_enemy_count += 1
			if enemy_base != null and enemy_base.is_boss:
				hit_boss = true
			var enemy_pos := enemy.global_position
			strike_focus_sum += enemy_pos
			if enemy_base != null:
				enemy_base.apply_lightning_strike(dmg, _grade)
			elif enemy is TestEnemy:
				(enemy as TestEnemy).apply_lightning_strike(dmg)
			elif enemy.has_method("apply_lightning_strike"):
				enemy.call("apply_lightning_strike", dmg)
			if bolts_spawned < 4:
				_spawn_bolt_visual(enemy_pos, is_final_heavy)
				bolts_spawned += 1

	if use_grid:
		EnemySpatialGrid.release_query_buffer(query_buf)

	var tree := get_tree()
	if tree != null:
		if hit_enemy_count > 0 and GameManager != null and GameManager.has_upgrade("rope_rapid_recharge") and tree.get_node_count_in_group("player") > 0:
			for player_node in tree.get_nodes_in_group("player"):
				if player_node != null and is_instance_valid(player_node) and player_node.has_method("refund_dash_cooldown"):
					player_node.call("refund_dash_cooldown", 0.3 * float(hit_enemy_count))

		if tree.get_node_count_in_group("pylons") > 0:
			for node in tree.get_nodes_in_group("pylons"):
				var pylon := node as ElementalPylon
				if pylon == null or not is_instance_valid(pylon):
					continue
				if _is_point_covered_by_loop(pylon.global_position, pylon.interact_radius):
					hit_any = true
					pylon.receive_electro_hit("lightning_zone", true)
					if bolts_spawned < 4:
						_spawn_bolt_visual(pylon.global_position, is_final_heavy)
						bolts_spawned += 1

		if tree.get_node_count_in_group("dendro_cores") > 0:
			for node in tree.get_nodes_in_group("dendro_cores"):
				var seed_node := node as Node2D
				if seed_node == null or not is_instance_valid(seed_node):
					continue
				if _is_point_covered_by_loop(seed_node.global_position, 24.0):
					if seed_node.has_method("trigger_hyperbloom"):
						seed_node.call("trigger_hyperbloom", false)

	# 空圈也劈一道质心天雷，保证视觉正反馈不断档
	if not hit_any:
		_spawn_bolt_visual(_centroid, is_final_heavy)

	_strikes_executed += 1
	var strike_focus := (strike_focus_sum / float(hit_enemy_count)) if hit_enemy_count > 0 else _centroid
	var loop_radius := maxf(96.0, maxf(_raw_loop_aabb.size.x, _raw_loop_aabb.size.y) * 0.6)
	if _strikes_executed >= 2:
		var am := _get_audio_manager()
		if is_final_heavy:
			if am != null and am.has_method("play_sfx"):
				am.call("play_sfx", "thunder_finisher", 1.0, 0.0)
			if hit_enemy_count >= 1:
				var fin_tier := 2 if _grade == "PERFECT" else 1
				EventBus.impact_hitstop_requested.emit(
					strike_focus,
					fin_tier,
					Color(0.98, 0.84, 0.36, 1.0),
					loop_radius,
					Vector2.DOWN
				)
		elif am != null and am.has_method("play_sfx"):
			var crack_pitch := clampf(0.94 + float(_strikes_executed - 2) * 0.06, 0.94, 1.42)
			am.call("play_sfx", "thunder_crack", crack_pitch, -6.5)
	if _strikes_executed == 1:
		if _grade == "PERFECT" and (hit_enemy_count >= 3 or hit_boss or enclosed_pylon_count >= 2):
			EventBus.impact_hitstop_requested.emit(
				strike_focus,
				3,
				Color(0.86, 0.66, 0.98, 1.0),
				loop_radius,
				Vector2.DOWN
			)
			EventBus.cinematic_closeup_requested.emit(
				strike_focus,
				1.06,
				0.46,
				0.24,
				1,
				Color(0.86, 0.66, 0.98, 1.0),
				"PERFECT 雷罚"
			)
		elif _grade == "PERFECT" and hit_enemy_count >= 1:
			EventBus.impact_hitstop_requested.emit(
				strike_focus,
				2,
				Color(0.86, 0.66, 0.98, 1.0),
				loop_radius,
				Vector2.DOWN
			)
		elif _grade == "GREAT" and hit_enemy_count >= 1:
			EventBus.impact_hitstop_requested.emit(
				strike_focus,
				1,
				Color(0.42, 0.90, 1.0, 1.0),
				loop_radius,
				Vector2.DOWN
			)

	if _grade == "PERFECT" and (_strikes_executed == 1 or is_final_heavy):
		var vfx := _get_vfx_manager()
		if vfx != null and vfx.has_method("spawn_screen_vignette_pulse"):
			vfx.call("spawn_screen_vignette_pulse", 0.08, 0.24 if is_final_heavy else 0.20)

	var shake_power := 2.2
	var shake_dur := 0.12
	if is_final_heavy:
		shake_power = 6.8 if _grade == "PERFECT" else 4.8
		shake_dur = 0.16
	elif _strikes_executed == 1:
		shake_power = 5.0 if _grade == "PERFECT" else (3.4 if _grade == "GREAT" else 2.2)
		shake_dur = 0.13
	else:
		shake_power = 2.0 if _grade == "PERFECT" else 1.4
		shake_dur = 0.09
	EventBus.camera_shake_requested.emit(shake_power, shake_dur)


func _execute_ember_tick() -> void:
	_refresh_loop_aabb_if_needed()
	if EnemySpatialGrid == null or _polygon.is_empty():
		return
	var ember_dmg := base_lightning_damage * 0.45
	var bolts_spawned := 0
	var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
	var cand_count: int = EnemySpatialGrid.query_aabb_into(_loop_aabb, query_buf)
	for i in range(cand_count):
		var enemy := query_buf[i]
		var enemy_radius := 18.0
		var ec: ElementalComponent = null
		var hc: HealthComponent = null
		var enemy_base := enemy as BaseEnemy
		if enemy_base != null:
			if enemy_base._is_dying:
				continue
			enemy_radius = enemy_base.hit_radius
			ec = enemy_base.elemental_comp
			hc = enemy_base.health_comp
		elif enemy is TestEnemy:
			var te := enemy as TestEnemy
			enemy_radius = te.hit_radius
			ec = te.elemental_comp
			hc = te.health_comp
		else:
			if enemy.has_method("get_hit_radius"):
				enemy_radius = float(enemy.call("get_hit_radius"))
			ec = enemy.get_node_or_null("ElementalComponent") as ElementalComponent
			hc = enemy.get_node_or_null("HealthComponent") as HealthComponent

		var enemy_pos := enemy.global_position
		if not _is_point_covered_by_loop(enemy_pos, enemy_radius + 8.0):
			continue
		var icd_ok := false
		if ec != null:
			icd_ok = ec.apply_element_fast(ElementalComponent.Element.ELECTRO, 1.0, "ember_grid", false, self) >= 0
		if hc != null and is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying):
			hc.apply_electro_damage(ember_dmg, 1, false, icd_ok)
		if bolts_spawned < 4:
			_spawn_bolt_visual(enemy_pos)
			bolts_spawned += 1
	EnemySpatialGrid.release_query_buffer(query_buf)


func _update_loop_aabb() -> void:
	if _polygon.is_empty():
		_raw_loop_aabb = Rect2()
		_loop_aabb = Rect2()
		_loop_aabb_margin = 0.0
		return
	var min_x := _polygon[0].x
	var max_x := min_x
	var min_y := _polygon[0].y
	var max_y := min_y
	for i in range(1, _polygon.size()):
		var pt := _polygon[i]
		if pt.x < min_x:
			min_x = pt.x
		elif pt.x > max_x:
			max_x = pt.x
		if pt.y < min_y:
			min_y = pt.y
		elif pt.y > max_y:
			max_y = pt.y
	_raw_loop_aabb = Rect2(min_x, min_y, max_x - min_x, max_y - min_y)
	_loop_aabb_margin = (EnemySpatialGrid.get_max_hit_radius() if EnemySpatialGrid != null else 56.0) + 8.0
	_loop_aabb = _raw_loop_aabb.grow(_loop_aabb_margin)


func _refresh_loop_aabb_if_needed() -> void:
	if _polygon.is_empty():
		return
	var desired_margin := (EnemySpatialGrid.get_max_hit_radius() if EnemySpatialGrid != null else 56.0) + 8.0
	if desired_margin > _loop_aabb_margin:
		_loop_aabb_margin = desired_margin
		_loop_aabb = _raw_loop_aabb.grow(_loop_aabb_margin)


func _is_point_covered_by_loop(point: Vector2, edge_tolerance: float) -> bool:
	if _polygon.is_empty():
		return false
	if edge_tolerance <= _loop_aabb_margin:
		if not _loop_aabb.has_point(point):
			return false
	elif not _raw_loop_aabb.grow(edge_tolerance).has_point(point):
		return false
	if Geometry2D.is_point_in_polygon(point, _polygon):
		return true
	var tol_sq := edge_tolerance * edge_tolerance
	var count := _polygon.size()
	for i in range(count):
		var a := _polygon[i]
		var b := _polygon[(i + 1) % count]
		var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
		if point.distance_squared_to(closest) <= tol_sq:
			return true
	return false


func _spawn_bolt_visual(target_pos: Vector2, is_finisher: bool = false) -> void:
	_strike_flash_timer = 0.14 if (_grade == "PERFECT" or is_finisher) else 0.09
	var start_pos := target_pos + Vector2(randf_range(-52.0, 52.0), -350.0)
	var bolt_pts := _generate_fractal_bolt(start_pos, target_pos, 4, 30.0)
	var branches: Array[PackedVector2Array] = []
	var ground_claws: Array[PackedVector2Array] = []

	# 天顶雷云撕裂裂隙短锯齿
	var rift_half := 42.0 if (_grade == "PERFECT" or is_finisher) else (30.0 if _grade == "GREAT" else 20.0)
	var sky_rift := _generate_fractal_bolt(
		start_pos + Vector2(-rift_half, randf_range(-6.0, 6.0)),
		start_pos + Vector2(rift_half, randf_range(-6.0, 6.0)),
		2,
		7.0
	)

	# 落点地面辐射电爪（不占额外对象池，直接作为主雷落点足迹绘制）
	var claw_count := 4 if (_grade == "PERFECT" or is_finisher) else (3 if _grade == "GREAT" else 2)
	var claw_len_max := 48.0 if (_grade == "PERFECT" or is_finisher) else (36.0 if _grade == "GREAT" else 24.0)
	var base_claw_ang := randf_range(0.0, TAU)
	for c_idx in range(claw_count):
		var c_ang := base_claw_ang + (TAU / float(claw_count)) * float(c_idx) + randf_range(-0.28, 0.28)
		var c_dir := Vector2.from_angle(c_ang)
		var c_end := target_pos + Vector2(c_dir.x * claw_len_max, c_dir.y * claw_len_max * 0.62)
		ground_claws.append(_generate_fractal_bolt(target_pos, c_end, 2, 7.5))

	var bolt_ttl := 0.30 if is_finisher else (0.24 if _grade == "PERFECT" else 0.21)
	var bolt_entry := {
		"points": bolt_pts,
		"branches": branches,
		"claws": ground_claws,
		"sky_rift": sky_rift,
		"impact": target_pos,
		"ttl": bolt_ttl,
		"max_ttl": bolt_ttl,
		"is_finisher": is_finisher,
	}
	# 主落雷始终优先且不占用分支/跳跃电丝预算；仅分支叉电计入全局 <= 24 预算
	_active_bolts.append(bolt_entry)

	var desired_branches := 3 if (_grade == "PERFECT" or is_finisher) else (2 if _grade == "GREAT" else 1)
	var pt_count := bolt_pts.size()
	if pt_count >= 8:
		var first_side := -1.0 if randf() < 0.5 else 1.0
		for b_idx in range(desired_branches):
			if not _can_spawn_fractal_arc():
				break
			var min_v := 3 if b_idx == 0 else clampi(pt_count / 2 - 1, 3, pt_count - 4)
			var max_v := clampi(pt_count / 2 + 2, min_v, pt_count - 3) if b_idx == 0 else pt_count - 3
			var split_idx := randi_range(min_v, max_v)
			var branch_start := bolt_pts[split_idx]
			var side := first_side if (b_idx % 2 == 0) else -first_side
			var branch_end := branch_start + Vector2(side * randf_range(46.0, 96.0), randf_range(55.0, 118.0))
			branches.append(_generate_fractal_bolt(branch_start, branch_end, 3, 15.0))
			_sync_vfx_fractal_budget()

	# 落点地面反馈：扁平透视椭圆冲击环 + 4 向微星芒 + 4.5s 焦痕贴花 + 雷火花碎屑
	var vfx := _get_vfx_manager()
	if vfx != null:
		var end_r := 60.0 if _grade == "PERFECT" else (46.0 if _grade == "GREAT" else 34.0)
		var ring_end_r := end_r * (1.42 if is_finisher else 1.0)
		if vfx.has_method("spawn_burst_ring"):
			vfx.call("spawn_burst_ring", target_pos, 10.0, ring_end_r, _accent_color, 0.28, 0.55, 7, true)
			if is_finisher:
				vfx.call("spawn_burst_ring", target_pos, 14.0, ring_end_r * 1.18, Color(1.0, 0.88, 0.40, 0.96), 0.36, 0.55, 7, false)
			elif _grade == "GREAT":
				vfx.call("spawn_burst_ring", target_pos, 14.0, end_r * 1.32, _core_gold_color, 0.34, 0.55, 7, false)
			elif _grade == "PERFECT":
				vfx.call("spawn_burst_ring", target_pos, 16.0, end_r * 1.36, Color(1.0, 0.88, 0.44, 0.94), 0.36, 0.55, 7, false)
		if vfx.has_method("spawn_scorch_decal"):
			var scorch_r := 42.0 if _grade == "PERFECT" else (34.0 if _grade == "GREAT" else 26.0)
			if is_finisher:
				scorch_r *= 1.22
			vfx.call("spawn_scorch_decal", target_pos, scorch_r, Color(0.10, 0.08, 0.14, 0.76), 4.5)
		if vfx.has_method("spawn_shard"):
			var spark_n := 5 if (_grade == "PERFECT" or is_finisher) else (3 if _grade == "GREAT" else 2)
			for s_i in range(spark_n):
				var s_ang := (TAU / float(spark_n)) * float(s_i) + randf_range(-0.35, 0.35)
				var s_col := _core_gold_color if (s_i % 2 == 0) else _accent_color
				vfx.call("spawn_shard", target_pos, Vector2.from_angle(s_ang) * randf_range(130.0, 240.0), randf_range(3.8, 5.8), s_col, randf_range(0.20, 0.30), 1, 6.2, 0.0, 8)


func _spawn_ember_arcs() -> void:
	var poly_count := _polygon.size()
	if poly_count < 3:
		return
	var desired := randi_range(2, 3)
	for _i in range(desired):
		if not _can_spawn_fractal_arc():
			break
		var idx_a := randi_range(0, poly_count - 1)
		var offset := randi_range(2, maxi(2, poly_count / 2)) if poly_count >= 4 else 1
		var idx_b := (idx_a + offset) % poly_count
		if idx_b == idx_a:
			idx_b = (idx_a + 1) % poly_count
		var a := _polygon[idx_a]
		var b := _polygon[idx_b]
		if a.distance_squared_to(b) < 16.0:
			continue
		_ember_arcs.append({
			"points": _generate_fractal_bolt(a, b, 3, 14.0),
			"ttl": EMBER_ARC_TTL,
			"max_ttl": EMBER_ARC_TTL,
		})
		_sync_vfx_fractal_budget()


func _get_vfx_manager() -> Node:
	if _cached_vfx_manager != null and is_instance_valid(_cached_vfx_manager):
		return _cached_vfx_manager
	if is_inside_tree():
		var tree := get_tree()
		if tree != null and tree.root != null:
			_cached_vfx_manager = tree.root.get_node_or_null("VFXManager")
			return _cached_vfx_manager
	return null


func _get_audio_manager() -> Node:
	if is_inside_tree():
		var tree := get_tree()
		if tree != null and tree.root != null:
			return tree.root.get_node_or_null("AudioManager")
	return null


func _count_active_fractal_arcs() -> int:
	var total := _ember_arcs.size()
	for bolt in _active_bolts:
		var branches: Array = bolt.get("branches", [])
		total += branches.size()
	return total


func _can_spawn_fractal_arc() -> bool:
	var vfx := _get_vfx_manager()
	if vfx != null and vfx.has_method("can_spawn_fractal_arc"):
		return bool(vfx.call("can_spawn_fractal_arc"))
	return true


func _sync_vfx_fractal_budget(override_count: int = -1) -> void:
	var vfx := _get_vfx_manager()
	if vfx != null and vfx.has_method("set_external_fractal_arc_count"):
		var count := override_count if override_count >= 0 else _count_active_fractal_arcs()
		vfx.call("set_external_fractal_arc_count", "lightning_" + str(get_instance_id()), count)


func _generate_fractal_bolt(from_pos: Vector2, to_pos: Vector2, subdivisions: int, displace: float) -> PackedVector2Array:
	var pts: Array[Vector2] = [from_pos, to_pos]
	var cur_displace := displace
	for _step in range(subdivisions):
		var next_pts: Array[Vector2] = [pts[0]]
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var mid := (a + b) * 0.5
			var dir := (b - a).normalized()
			var perp := Vector2(-dir.y, dir.x)
			mid += perp * randf_range(-cur_displace, cur_displace)
			next_pts.append(mid)
			next_pts.append(b)
		pts = next_pts
		cur_displace *= 0.52
	return PackedVector2Array(pts)


func _draw() -> void:
	# 0. 成环前 0.12s 凹多边形安全向心收缩扫光波环与分形封口锁扣电弧
	if not _ember_phase and _elapsed < 0.12 and _polygon.size() >= 3:
		var snap_t := clampf(_elapsed / 0.12, 0.0, 1.0)
		var poly_n := _polygon.size()
		if _sweep_poly_scratch.size() != poly_n + 1:
			_sweep_poly_scratch.resize(poly_n + 1)
		for wave_idx in range(2):
			var wt := clampf(snap_t + float(wave_idx) * 0.18, 0.0, 1.0)
			var sweep_scale := lerpf(1.0, 0.18, wt)
			var sweep_alpha := clampf((1.0 - wt) * (0.72 if wave_idx == 0 else 0.40), 0.0, 0.72)
			for i in range(poly_n):
				_sweep_poly_scratch[i] = _centroid.lerp(_polygon[i], sweep_scale)
			_sweep_poly_scratch[poly_n] = _sweep_poly_scratch[0]
			var wave_col := _accent_color.lerp(Color.WHITE, 0.35 if wave_idx == 0 else 0.10)
			wave_col.a = sweep_alpha
			draw_polyline(_sweep_poly_scratch, Color(0.07, 0.06, 0.09, sweep_alpha * 0.75), 3.6 if wave_idx == 0 else 2.6, true)
			draw_polyline(_sweep_poly_scratch, wave_col, 2.0 if wave_idx == 0 else 1.2, true)

		if _has_closure_gap:
			var gap_a := to_local(_closure_gap_from)
			var gap_b := to_local(_closure_gap_to)
			var gap_alpha := clampf(1.0 - snap_t, 0.0, 1.0)
			var ink_col := Color(0.07, 0.06, 0.09, 0.90 * gap_alpha)
			var arc_col := Color(0.68, 0.94, 1.0, 0.96 * gap_alpha).lerp(Color(1.0, 0.88, 0.44, 0.96 * gap_alpha), 0.45)
			var core_col := Color(0.98, 0.99, 1.0, 0.96 * gap_alpha)
			if _closure_gap_arc_pts.size() >= 2:
				var local_arc := PackedVector2Array()
				local_arc.resize(_closure_gap_arc_pts.size())
				for k in range(_closure_gap_arc_pts.size()):
					local_arc[k] = to_local(_closure_gap_arc_pts[k])
				draw_polyline(local_arc, ink_col, 4.6, true)
				draw_polyline(local_arc, arc_col, 2.4, true)
				draw_polyline(local_arc, core_col, 1.1, true)
			else:
				draw_line(gap_a, gap_b, ink_col, 4.4, true)
				draw_line(gap_a, gap_b, arc_col, 2.2, true)
			var ring_r := lerpf(11.0, 3.8, snap_t)
			draw_arc(gap_a, ring_r, 0.0, TAU, 16, ink_col, 3.2)
			draw_arc(gap_a, ring_r, 0.0, TAU, 16, arc_col, 1.8)
			draw_arc(gap_b, ring_r, 0.0, TAU, 16, ink_col, 3.2)
			draw_arc(gap_b, ring_r, 0.0, TAU, 16, arc_col, 1.8)

	# 0.5 多桩闭合大阵双色深墨共鸣束（读取各入阵元素桩真实属性色 + 雷青内芯）
	if not _ember_phase and _enclosed_pylon_positions.size() >= 2 and _elapsed < 0.45:
		var beam_t := clampf(1.0 - (_elapsed / 0.45), 0.0, 1.0)
		var ink_beam := Color(0.07, 0.06, 0.09, 0.88 * beam_t)
		var cyan_beam := Color(0.62, 0.96, 1.0, 0.92 * beam_t)
		for idx in range(_enclosed_pylon_positions.size()):
			var p_local := to_local(_enclosed_pylon_positions[idx])
			var elem_col := Color(0.76, 0.56, 1.0, 1.0)
			if idx < _enclosed_pylon_elements.size():
				var elem_id := _enclosed_pylon_elements[idx]
				if elem_id != ElementalComponent.Element.NONE:
					elem_col = ElementalComponent.get_element_color(elem_id)
			elem_col.a = 0.90 * beam_t
			var seg := _centroid - p_local
			var dist := seg.length()
			if dist > 12.0:
				var perp := Vector2(-seg.y, seg.x) / dist
				var mid_jitter := sin(_elapsed * 32.0 + float(idx) * 2.1) * clampf(dist * 0.04, 2.0, 7.0)
				var mid_pt := p_local.lerp(_centroid, 0.5) + perp * mid_jitter
				var beam_pts := PackedVector2Array([p_local, mid_pt, _centroid])
				draw_polyline(beam_pts, ink_beam, 4.8, true)
				draw_polyline(beam_pts, elem_col, 2.5, true)
				draw_polyline(beam_pts, cyan_beam, 1.1, true)
			else:
				draw_line(p_local, _centroid, ink_beam, 4.4, true)
				draw_line(p_local, _centroid, elem_col, 2.2, true)
				draw_line(p_local, _centroid, cyan_beam, 1.1, true)
			draw_circle(p_local, 4.8, ink_beam)
			draw_circle(p_local, 3.2, elem_col)

	# 1. 多边形边界分级演出（GREAT 走马灯紫金电流 / PERFECT 黄金符文脉冲节点）
	var perim_alpha := (
		clampf(_ember_remaining / maxf(0.01, _ember_duration), 0.0, 1.0) * 0.65
		if _ember_phase
		else clampf(1.0 - (_elapsed / _duration), 0.0, 1.0)
	)
	if perim_alpha > 0.02 and _polygon.size() >= 3:
		if _grade == "GREAT":
			_draw_perimeter_marquee(Color(1.0, 0.92, 0.56, 0.88 * perim_alpha), 2.8, 225.0, 5)
		elif _grade == "PERFECT":
			_draw_perimeter_marquee(Color(1.0, 0.88, 0.42, 0.90 * perim_alpha), 3.0, 260.0, 6)
			_draw_perimeter_rune_nodes(perim_alpha)

	# 2. 锥形多层天雷柱 + 天顶裂隙 + 落地高反差瞬闪 + 地面辐射电爪（OK / GREAT / PERFECT 明显分级）
	for bolt in _active_bolts:
		var pts: PackedVector2Array = bolt["points"]
		var branches: Array = bolt.get("branches", [])
		var claws: Array = bolt.get("claws", [])
		var sky_rift: PackedVector2Array = bolt.get("sky_rift", PackedVector2Array())
		var impact: Vector2 = bolt["impact"]
		var max_ttl := maxf(0.01, float(bolt["max_ttl"]))
		var ttl := float(bolt["ttl"])
		var life_elapsed := max_ttl - ttl
		var alpha := clampf(ttl / max_ttl, 0.0, 1.0)
		var is_finisher := bool(bolt.get("is_finisher", false))

		var ink_col := Color(0.07, 0.06, 0.09, alpha * 0.88)
		var sheath_col: Color
		var mid_col: Color
		var core_col := Color(1.0, 0.99, 0.92, alpha)
		var base_w := 3.0
		if is_finisher:
			sheath_col = Color(0.68, 0.28, 1.0, alpha * 0.68)
			mid_col = Color(1.0, 0.86, 0.34, alpha * 0.98)
			base_w = 5.4
		elif _grade == "PERFECT":
			sheath_col = Color(0.74, 0.32, 1.0, alpha * 0.64)
			mid_col = Color(1.0, 0.88, 0.42, alpha * 0.96)
			base_w = 4.6
		elif _grade == "GREAT":
			sheath_col = Color(0.68, 0.34, 1.0, alpha * 0.56)
			mid_col = Color(0.96, 0.86, 1.0, alpha * 0.94)
			base_w = 3.8
		else:
			sheath_col = Color(0.54, 0.40, 0.96, alpha * 0.48)
			mid_col = Color(0.84, 0.78, 1.0, alpha * 0.92)
			base_w = 3.0

		# 2a. 天顶雷云裂隙斜闪
		if sky_rift.size() >= 2:
			draw_polyline(sky_rift, ink_col, base_w + 2.4, true)
			draw_polyline(sky_rift, sheath_col, base_w * 0.95, true)
			draw_polyline(sky_rift, core_col, maxf(1.2, base_w * 0.36), true)

		# 2b. 锥形主雷柱（上方粗壮，向落点略微收束增强穿刺力量感）
		var seg_n := pts.size() - 1
		if seg_n >= 1:
			for s_i in range(seg_n):
				var frac := float(s_i) / float(seg_n)
				var taper := lerpf(1.38, 0.78, frac)
				var w_s := base_w * taper
				var pa := pts[s_i]
				var pb := pts[s_i + 1]
				draw_line(pa, pb, ink_col, w_s + 3.4, true)
				draw_line(pa, pb, sheath_col, w_s + 1.8, true)
				draw_line(pa, pb, mid_col, w_s * 0.72, true)
				draw_line(pa, pb, core_col, maxf(1.1, w_s * 0.36), true)

		# 2c. 叉电分支（带深墨外轮廓 + 亮核）
		var b_ink := Color(0.07, 0.06, 0.09, alpha * 0.70)
		var b_col := Color(mid_col.r, mid_col.g, mid_col.b, alpha * 0.84)
		for br in branches:
			var br_pts := br as PackedVector2Array
			draw_polyline(br_pts, b_ink, 3.0, true)
			draw_polyline(br_pts, b_col, 1.5, true)

		# 2d. 地面辐射电爪
		var c_col := Color(sheath_col.r, sheath_col.g, sheath_col.b, alpha * 0.85).lerp(core_col, 0.45)
		for claw in claws:
			var c_pts := claw as PackedVector2Array
			draw_polyline(c_pts, b_ink, 3.0, true)
			draw_polyline(c_pts, c_col, 1.6, true)

		# 2e. 落点前 0.05s 高反差初闪剪影星芒（街机动作感核心）
		if life_elapsed < 0.055:
			var ft := 1.0 - (life_elapsed / 0.055)
			var flash_r := (26.0 if (_grade == "PERFECT" or is_finisher) else 18.0) * (0.65 + 0.45 * ft)
			draw_circle(impact, flash_r + 2.4, Color(0.07, 0.06, 0.09, 0.92 * ft))
			draw_circle(impact, flash_r, Color(mid_col.r, mid_col.g, mid_col.b, 0.95 * ft))
			draw_circle(impact, flash_r * 0.56, Color(1.0, 0.99, 0.94, ft))

	# 3. 余烬电网跳跃电弧（rope_ember_grid 专属）
	for arc in _ember_arcs:
		var pts: PackedVector2Array = arc["points"]
		var alpha := clampf(float(arc["ttl"]) / maxf(0.01, float(arc["max_ttl"])), 0.0, 1.0)
		var ink_e := Color(0.07, 0.06, 0.09, alpha * 0.78)
		var sheath_col := Color(0.76, 0.36, 1.0, alpha * 0.82) if _grade == "PERFECT" else Color(0.68, 0.42, 0.98, alpha * 0.78)
		var core_col := Color(1.0, 0.92, 0.54, alpha * 0.94)
		draw_polyline(pts, ink_e, 3.6, true)
		draw_polyline(pts, sheath_col, 2.0, true)
		draw_polyline(pts, core_col, 1.0, true)


func _rebuild_perimeter_cache() -> void:
	var n := _polygon.size()
	if n < 3:
		_cached_cum_len.clear()
		_cached_perimeter = 0.0
		return
	_cached_cum_len.resize(n + 1)
	_cached_cum_len[0] = 0.0
	var total := 0.0
	for i in range(n):
		total += _polygon[i].distance_to(_polygon[(i + 1) % n])
		_cached_cum_len[i + 1] = total
	_cached_perimeter = total


func _ensure_perimeter_cache() -> void:
	var n := _polygon.size()
	if n < 3:
		if not _cached_cum_len.is_empty():
			_cached_cum_len.clear()
			_cached_perimeter = 0.0
		return
	if _cached_cum_len.size() != n + 1:
		_rebuild_perimeter_cache()


func _draw_perimeter_marquee(col: Color, width: float, speed: float, seg_count: int) -> void:
	var n := _polygon.size()
	if n < 3:
		return
	_ensure_perimeter_cache()
	var total := _cached_perimeter
	if total <= 4.0:
		return
	var seg_len := clampf(total * 0.06, 14.0, 34.0)
	var spacing := total / float(maxi(1, seg_count))
	var phase := fmod(_elapsed * speed, total)
	for s in range(seg_count):
		var start_d := fmod(phase + float(s) * spacing, total)
		var end_d := start_d + seg_len
		var p_start := _sample_perimeter_at_dist(_cached_cum_len, total, start_d)
		var p_end := _sample_perimeter_at_dist(_cached_cum_len, total, fmod(end_d, total))
		if p_start.distance_squared_to(p_end) <= seg_len * seg_len * 1.5:
			draw_line(p_start, p_end, col, width, true)


func _draw_perimeter_rune_nodes(alpha_scale: float) -> void:
	var n := _polygon.size()
	if n < 3:
		return
	_ensure_perimeter_cache()
	var total := _cached_perimeter
	if total <= 4.0:
		return
	var node_count := clampi(roundi(total / 72.0), 6, 12)
	var step := total / float(node_count)
	var ink := Color(0.07, 0.06, 0.09, 0.90 * alpha_scale)
	for idx in range(node_count):
		var pos := _sample_perimeter_at_dist(_cached_cum_len, total, float(idx) * step)
		var pulse := 0.5 + 0.5 * sin(_elapsed * 9.5 + float(idx) * 0.75)
		var r := lerpf(3.2, 4.6, pulse)
		draw_circle(pos, r + 1.1, ink)
		draw_circle(pos, r, Color(0.98, 0.84, 0.42, (0.55 + 0.40 * pulse) * alpha_scale))
		draw_circle(pos, r * 0.46, Color(0.98, 0.98, 1.0, (0.68 + 0.32 * pulse) * alpha_scale))


func _sample_perimeter_at_dist(cum_len: PackedFloat64Array, total: float, dist: float) -> Vector2:
	var n := _polygon.size()
	if n == 0 or cum_len.size() < n + 1:
		return Vector2.ZERO
	var d := clampf(dist, 0.0, total)
	for i in range(n):
		var d0 := cum_len[i]
		var d1 := cum_len[i + 1]
		if d <= d1 or i == n - 1:
			var edge_len := d1 - d0
			if edge_len <= 0.0001:
				return _polygon[i]
			var t := clampf((d - d0) / edge_len, 0.0, 1.0)
			return _polygon[i].lerp(_polygon[(i + 1) % n], t)
	return _polygon[0]


static func _compute_centroid(poly: PackedVector2Array) -> Vector2:
	if poly.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for p in poly:
		sum += p
	return sum / float(poly.size())
