class_name ArcRopeSystem
extends Node2D
## 底层雷绳引擎：固定间距判定点持续电击 + 距离衰减叠加 + 准闭合等周商圆度落雷。

const ArcRopeGeometryScript := preload("res://scenes/player/rope/ArcRopeGeometry.gd")
const ArcRopeVisualsScript := preload("res://scenes/player/rope/ArcRopeVisuals.gd")

@export_group("采样与线长")
@export var visual_sample_step: float = 18.0
@export var node_spacing: float = 40.0
@export var max_nodes: int = 30
@export var max_rope_length: float = 1200.0

@export_group("判定点电击")
@export var tick_interval: float = 0.20
@export var attack_radius: float = 130.0
@export var base_node_damage: float = 12.0
@export var soft_cap_nodes: int = 4

@export_group("准闭合与圆度判定")
@export var min_loop_arc_length: float = 240.0
@export var max_closure_gap: float = 90.0
@export var max_gap_arc_ratio: float = 0.20
@export var min_turning_deg: float = 250.0
@export var preview_turning_deg: float = 200.0
@export var preview_max_gap: float = 140.0
@export var min_loop_area: float = 800.0

var hold_mode: bool = true
var is_emitting: bool = false

var trail_points: Array[Vector2] = []
var arc_nodes: Array[Vector2] = []
var _visited_pylons: Array[ElementalPylon] = []

var _tick_timer: float = 0.0
var _overheat_timer: float = 0.0
var _conduit_timer: float = 0.0
var _conduit_bonus_nodes: int = 6
var _conduit_bonus_length: float = 240.0
var _preview_active: bool = false
var _preview_start_idx: int = -1
var _preview_from: Vector2 = Vector2.ZERO
var _preview_to: Vector2 = Vector2.ZERO
var _pending_has_closure_gap: bool = false
var _pending_closure_gap_from: Vector2 = Vector2.ZERO
var _pending_closure_gap_to: Vector2 = Vector2.ZERO
var _last_turning_deg: float = 0.0
var _last_min_gap: float = -1.0
var _last_cut_pos: Vector2 = Vector2.ZERO
var _cut_fx_timer: float = 0.0
var _wait_rope_release: bool = false
var _pair_preview_pylons: Array[ElementalPylon] = []
var _cached_rope_length: float = 0.0

const MAX_LOCAL_ZAPS: int = 10
const HIT_NODE_PULSE_TTL: float = 0.14
const HIT_NODE_MATCH_RADIUS_SQ: float = 64.0
const MAX_HIT_NODE_PULSES: int = 64

# 细碎电弧视觉反馈：{ "from": Vector2, "to": Vector2, "ttl": float }
var _active_zaps: Array[Dictionary] = []
# 判定点命中膨胀反馈：{ "pos": Vector2, "ttl": float, "max_ttl": float }
var _node_hit_pulses: Array[Dictionary] = []

var _ink_line: Line2D
var _outer_line: Line2D
var _core_line: Line2D
var _rope_texture: ImageTexture
var _outer_mat: ShaderMaterial
var _core_mat: ShaderMaterial
var _cached_vfx_manager: Node
var _vfx_budget_key: String = ""
var _combat: RefCounted = null
var _had_canvas_draw: bool = false
var _last_conduit_shader_state: int = -1
var _last_conduit_line_state: int = -1
var _last_tension_sent: float = -1.0
var _line_pts_scratch: PackedVector2Array = PackedVector2Array()
var _zap_pts_scratch: PackedVector2Array = PackedVector2Array()
var _braid_pts_scratch: PackedVector2Array = PackedVector2Array()
var _diamond_scratch: PackedVector2Array = PackedVector2Array()
var _diamond_loop_scratch: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	var combat_script := load("res://scenes/player/rope/ArcRopeCombat.gd") as Script
	if combat_script != null:
		_combat = combat_script.new()


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = 10

	ArcRopeVisualsScript.setup_lines(self)

	if GameManager != null:
		hold_mode = GameManager.rope_hold_mode
	_wait_rope_release = Input.is_action_pressed("rope_hold")
	EventBus.pause_toggled.connect(_on_pause_toggled)
	EventBus.game_state_changed.connect(_on_game_state_changed)
	EventBus.rope_mode_changed.emit(hold_mode)


func _on_pause_toggled(paused: bool) -> void:
	if not paused:
		_wait_rope_release = Input.is_action_pressed("rope_hold")


func _on_game_state_changed(new_state: int) -> void:
	if GameManager != null and new_state == GameManager.GameState.PLAYING:
		_wait_rope_release = Input.is_action_pressed("rope_hold")
	elif is_emitting:
		clear_rope()


func _exit_tree() -> void:
	_clear_pylon_pair_previews()
	_active_zaps.clear()
	_node_hit_pulses.clear()
	_sync_vfx_fractal_budget(0)


func _unhandled_input(event: InputEvent) -> void:
	if GameManager != null and (GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING):
		return
	var owner_player := get_parent()
	if owner_player != null and bool(owner_player.get("_is_dead")):
		return
	if event.is_action_pressed("toggle_rope_mode"):
		hold_mode = not hold_mode
		if GameManager != null:
			GameManager.set_rope_hold_mode(hold_mode)
		EventBus.rope_mode_changed.emit(hold_mode)
		if not hold_mode and not is_emitting and _overheat_timer <= 0.0:
			_start_rope()


func _physics_process(delta: float) -> void:
	var owner_player := get_parent() as Node2D
	if owner_player == null:
		return
	if (
		(GameManager != null and (GameManager.is_paused or GameManager.current_state != GameManager.GameState.PLAYING))
		or bool(owner_player.get("_is_dead"))
	):
		if is_emitting:
			clear_rope()
		return

	if _overheat_timer > 0.0:
		_overheat_timer = maxf(0.0, _overheat_timer - delta)
	if _cut_fx_timer > 0.0:
		_cut_fx_timer = maxf(0.0, _cut_fx_timer - delta)
	if _conduit_timer > 0.0:
		_conduit_timer = maxf(0.0, _conduit_timer - delta)

	# 先衰减既有电弧与命中脉冲寿命，确保本帧 _process_node_tick() 新生成的特效必能存活至 _draw()
	var zaps_changed := false
	for i in range(_active_zaps.size() - 1, -1, -1):
		_active_zaps[i]["ttl"] = float(_active_zaps[i]["ttl"]) - delta
		if float(_active_zaps[i]["ttl"]) <= 0.0:
			_active_zaps.remove_at(i)
			zaps_changed = true
	if zaps_changed:
		_sync_vfx_fractal_budget()

	for i in range(_node_hit_pulses.size() - 1, -1, -1):
		_node_hit_pulses[i]["ttl"] = float(_node_hit_pulses[i]["ttl"]) - delta
		if float(_node_hit_pulses[i]["ttl"]) <= 0.0:
			_node_hit_pulses.remove_at(i)

	if _overheat_timer > 0.0:
		if is_emitting:
			clear_rope()
	elif hold_mode:
		var want_emit := Input.is_action_pressed("rope_hold")
		if _wait_rope_release:
			if not want_emit:
				_wait_rope_release = false
			want_emit = false
		if want_emit and not is_emitting:
			_start_rope()
		elif not want_emit and is_emitting:
			_try_release_quasi_closure()
			clear_rope()
	else:
		if not is_emitting:
			_start_rope()

	if is_emitting:
		_update_trail_with_player(owner_player.global_position)
		if _visited_pylons.size() == 1:
			_sync_pylon_pair_previews()
		_tick_timer += delta
		if _tick_timer >= tick_interval:
			_tick_timer -= tick_interval
			_process_node_tick()

	if is_emitting or _conduit_timer > 0.0 or _last_conduit_shader_state == 1:
		_refresh_conduit_shader_params()
	var has_draw := (
		is_emitting
		or not arc_nodes.is_empty()
		or not _active_zaps.is_empty()
		or _preview_active
		or _cut_fx_timer > 0.0
		or _overheat_timer > 0.0
	)
	if has_draw or _had_canvas_draw:
		queue_redraw()
		_had_canvas_draw = has_draw


func is_overheated() -> bool:
	return _overheat_timer > 0.0


func get_overheat_remaining() -> float:
	return _overheat_timer


func is_rope_active() -> bool:
	return is_emitting and arc_nodes.size() >= 2


func activate_thunder_conduit(duration: float = 4.0) -> void:
	_conduit_timer = maxf(_conduit_timer, duration)
	if _outer_line != null:
		_outer_line.default_color = Color(0.32, 0.88, 0.82, 0.34)
	_refresh_conduit_shader_params()
	_emit_rope_debug()


func get_effective_max_nodes() -> int:
	var n := max_nodes
	if GameManager != null and GameManager.has_upgrade("rope_superconduct_extend"):
		n = roundi(float(n) * 1.35)
	if _conduit_timer > 0.0:
		n += _conduit_bonus_nodes
	return maxi(4, n)


func get_effective_max_rope_length() -> float:
	var l := max_rope_length
	if GameManager != null and GameManager.has_upgrade("rope_superconduct_extend"):
		l *= 1.35
	if _conduit_timer > 0.0:
		l += _conduit_bonus_length
	return l


func get_effective_node_spacing() -> float:
	var s := node_spacing
	if GameManager != null and GameManager.has_upgrade("rope_superconduct_extend"):
		s *= 0.85
	return maxf(10.0, s)


func get_effective_max_closure_gap() -> float:
	var g := max_closure_gap
	if GameManager != null and GameManager.has_upgrade("rope_high_voltage"):
		g *= 1.30
	return g


func get_effective_max_gap_arc_ratio() -> float:
	if GameManager != null and GameManager.has_upgrade("rope_high_voltage"):
		return 0.25
	return max_gap_arc_ratio


func get_cached_rope_length() -> float:
	return _cached_rope_length


func get_closure_progress() -> float:
	if not _preview_active:
		return 0.0
	var angle_denom := maxf(1.0, min_turning_deg - preview_turning_deg)
	var angle_factor := clampf((_last_turning_deg - preview_turning_deg) / angle_denom, 0.0, 1.0)
	var eff_max_gap := get_effective_max_closure_gap()
	var gap_factor := 1.0
	if eff_max_gap < preview_max_gap:
		gap_factor = clampf((preview_max_gap - _last_min_gap) / maxf(1.0, preview_max_gap - eff_max_gap), 0.0, 1.0)
	return clampf(angle_factor * 0.45 + gap_factor * 0.55, 0.0, 1.0)


func cut_rope(overheat_duration: float = 1.0) -> void:
	var cut_pos := Vector2.ZERO
	if not arc_nodes.is_empty():
		cut_pos = arc_nodes[arc_nodes.size() / 2]
	elif get_parent() is Node2D:
		cut_pos = (get_parent() as Node2D).global_position
	_last_cut_pos = cut_pos
	_cut_fx_timer = 0.45
	_overheat_timer = maxf(_overheat_timer, overheat_duration)
	clear_rope()
	EventBus.rope_cut.emit(cut_pos, overheat_duration)
	EventBus.camera_shake_requested.emit(6.5, 0.16)
	_had_canvas_draw = true
	queue_redraw()


func _start_rope() -> void:
	if _overheat_timer > 0.0:
		return
	var owner_player := get_parent() as Node2D
	if owner_player == null:
		return
	is_emitting = true
	_tick_timer = tick_interval * 0.75
	trail_points.clear()
	_visited_pylons.clear()
	_preview_start_idx = -1
	_cached_rope_length = 0.0
	_pending_has_closure_gap = false
	_pending_closure_gap_from = Vector2.ZERO
	_pending_closure_gap_to = Vector2.ZERO
	_clear_pylon_pair_previews()
	trail_points.append(owner_player.global_position)
	_check_pylon_magnetic_snap(owner_player.global_position)
	_rebuild_arc_nodes()
	_sync_visual_lines()
	_emit_rope_debug()
	_had_canvas_draw = true
	queue_redraw()


func clear_rope() -> void:
	is_emitting = false
	trail_points.clear()
	arc_nodes.clear()
	_visited_pylons.clear()
	_clear_pylon_pair_previews()
	_active_zaps.clear()
	_node_hit_pulses.clear()
	_sync_vfx_fractal_budget(0)
	_preview_active = false
	_preview_start_idx = -1
	_cached_rope_length = 0.0
	_pending_has_closure_gap = false
	_pending_closure_gap_from = Vector2.ZERO
	_pending_closure_gap_to = Vector2.ZERO
	_last_turning_deg = 0.0
	_last_min_gap = -1.0
	_sync_visual_lines()
	_emit_rope_debug()
	if _had_canvas_draw:
		queue_redraw()
		_had_canvas_draw = false


func _update_trail_with_player(player_pos: Vector2) -> void:
	if trail_points.is_empty():
		trail_points.append(player_pos)
		_check_pylon_magnetic_snap(player_pos)
		_rebuild_arc_nodes()
		_sync_visual_lines()
		return

	_check_pylon_magnetic_snap(player_pos)

	var dist_from_last := trail_points[trail_points.size() - 1].distance_to(player_pos)
	if dist_from_last < visual_sample_step:
		_sync_visual_lines(player_pos)
		return

	trail_points.append(player_pos)
	_trim_excess_rope_length()
	_rebuild_arc_nodes()
	_sync_visual_lines()

	if _check_and_trigger_closure():
		return

	_emit_rope_debug()


func _trim_excess_rope_length() -> void:
	var eff_max_len := get_effective_max_rope_length()
	var total_len := ArcRopeGeometryScript.compute_polyline_length(trail_points, 0, trail_points.size() - 1)
	while total_len > eff_max_len and trail_points.size() > 2:
		var seg_len := trail_points[0].distance_to(trail_points[1])
		trail_points.remove_at(0)
		total_len -= seg_len
	_cached_rope_length = maxf(0.0, total_len)


func _rebuild_arc_nodes() -> void:
	ArcRopeGeometryScript.rebuild_arc_nodes(
		trail_points,
		get_effective_node_spacing(),
		get_effective_max_nodes(),
		arc_nodes
	)


func _process_node_tick() -> void:
	_combat.process_node_tick(self)


func _check_and_trigger_closure() -> bool:
	_preview_active = false
	_preview_start_idx = -1
	var n := trail_points.size()
	if n < 5:
		_last_turning_deg = 0.0
		_last_min_gap = -1.0
		return false

	var tip_prev := trail_points[n - 2]
	var tip_curr := trail_points[n - 1]

	# 1. 优先检测严格自交（跳过最后 4 条相邻点段，避免共享端点误触发）
	for i in range(n - 4):
		var hit = Geometry2D.segment_intersects_segment(tip_prev, tip_curr, trail_points[i], trail_points[i + 1])
		if hit != null:
			var inter := hit as Vector2
			var strict_poly := PackedVector2Array()
			strict_poly.append(inter)
			for j in range(i + 1, n - 1):
				strict_poly.append(trail_points[j])

			var arc_len := ArcRopeGeometryScript.compute_polyline_length(trail_points, i + 1, n - 2) + inter.distance_to(trail_points[i + 1]) + trail_points[n - 2].distance_to(inter)
			var area := ArcRopeGeometryScript.calc_polygon_area(strict_poly)
			if arc_len >= min_loop_arc_length * 0.85 and area >= min_loop_area:
				_pending_has_closure_gap = false
				_pending_closure_gap_from = inter
				_pending_closure_gap_to = inter
				_trigger_loop_with_polygon(strict_poly, 0.0, area)
				_reset_trail_after_closure(tip_curr)
				return true

	# 2. 准闭合检测：逆向累加弧长，仅在弧长 >= 0.8 * min_loop_arc_length 的候选历史点中寻找最小回环点（跳过最近 4 个点）
	var min_candidate_arc := min_loop_arc_length * 0.8
	var best_idx := -1
	var min_gap := INF
	var raw_best_idx := -1
	var raw_min_gap := INF
	var running_arc_len := 0.0
	for i in range(n - 2, -1, -1):
		running_arc_len += trail_points[i].distance_to(trail_points[i + 1])
		if i > n - 5:
			continue
		var gap := tip_curr.distance_to(trail_points[i])
		if gap < raw_min_gap:
			raw_min_gap = gap
			raw_best_idx = i
		if running_arc_len >= min_candidate_arc and gap < min_gap:
			min_gap = gap
			best_idx = i

	if best_idx < 0:
		best_idx = raw_best_idx
		min_gap = raw_min_gap

	if best_idx < 0:
		return false

	var sub_arc_len := ArcRopeGeometryScript.compute_polyline_length(trail_points, best_idx, n - 1)
	var turning_deg := ArcRopeGeometryScript.compute_turning_angle_deg(trail_points, best_idx, n - 1)
	_last_turning_deg = turning_deg
	_last_min_gap = min_gap

	# 预测封口虚线提前视觉引导
	if turning_deg >= preview_turning_deg and min_gap <= preview_max_gap and sub_arc_len >= min_loop_arc_length * 0.8:
		_preview_active = true
		_preview_start_idx = best_idx
		_preview_from = tip_curr
		_preview_to = trail_points[best_idx]

	# 准闭合三条件校验
	var eff_max_gap := get_effective_max_closure_gap()
	var eff_max_gap_ratio := get_effective_max_gap_arc_ratio()
	if min_gap <= eff_max_gap and sub_arc_len >= min_loop_arc_length:
		var gap_ratio := min_gap / sub_arc_len
		if gap_ratio <= eff_max_gap_ratio and turning_deg >= min_turning_deg:
			var quasi_poly := PackedVector2Array()
			for j in range(best_idx, n):
				quasi_poly.append(trail_points[j])
			var area := ArcRopeGeometryScript.calc_polygon_area(quasi_poly)
			if area >= min_loop_area:
				_pending_has_closure_gap = (min_gap > 1.0)
				_pending_closure_gap_from = tip_curr
				_pending_closure_gap_to = trail_points[best_idx]
				_trigger_loop_with_polygon(quasi_poly, min_gap, area)
				_reset_trail_after_closure(tip_curr)
				return true

	return false


func _try_release_quasi_closure() -> bool:
	if not _preview_active or get_closure_progress() < 0.72:
		return false
	if _preview_start_idx < 0 or _preview_start_idx >= trail_points.size() - 3:
		return false
	var quasi_poly := PackedVector2Array()
	for j in range(_preview_start_idx, trail_points.size()):
		quasi_poly.append(trail_points[j])
	var gap_from := _preview_from
	var gap_dist := maxf(0.0, _last_min_gap)
	var owner_player := get_parent() as Node2D
	if owner_player != null and is_instance_valid(owner_player):
		var live_pos := owner_player.global_position
		if live_pos.distance_squared_to(trail_points[trail_points.size() - 1]) > 4.0:
			var live_gap := live_pos.distance_to(_preview_to)
			if live_gap <= gap_dist + 4.0:
				quasi_poly.append(live_pos)
				gap_from = live_pos
				gap_dist = live_gap
	var area := ArcRopeGeometryScript.calc_polygon_area(quasi_poly)
	if area < min_loop_area:
		return false
	_pending_has_closure_gap = (gap_from.distance_to(_preview_to) > 1.0)
	_pending_closure_gap_from = gap_from
	_pending_closure_gap_to = _preview_to
	_trigger_loop_with_polygon(quasi_poly, gap_dist, area)
	return true


func _trigger_loop_with_polygon(loop_poly: PackedVector2Array, gap_dist: float, area: float) -> void:
	_combat.trigger_loop_with_polygon(self, loop_poly, gap_dist, area)


func _reset_trail_after_closure(anchor_pos: Vector2) -> void:
	trail_points.clear()
	_visited_pylons.clear()
	_clear_pylon_pair_previews()
	_node_hit_pulses.clear()
	trail_points.append(anchor_pos)
	_preview_active = false
	_preview_start_idx = -1
	_cached_rope_length = 0.0
	_pending_has_closure_gap = false
	_pending_closure_gap_from = Vector2.ZERO
	_pending_closure_gap_to = Vector2.ZERO
	_last_turning_deg = 0.0
	_last_min_gap = -1.0
	_rebuild_arc_nodes()
	_sync_visual_lines()
	_emit_rope_debug()


func _prune_visited_pylons() -> void:
	if _visited_pylons.is_empty():
		return
	var changed := false
	for i in range(_visited_pylons.size() - 1, -1, -1):
		var p := _visited_pylons[i]
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			_visited_pylons.remove_at(i)
			changed = true
	if changed:
		_sync_pylon_pair_previews()


func _check_pylon_magnetic_snap(player_pos: Vector2) -> void:
	var tree := get_tree()
	if tree == null:
		return
	_prune_visited_pylons()
	if tree.get_node_count_in_group("pylons") == 0:
		_clear_pylon_pair_previews()
		return

	var closest_pylon: ElementalPylon = null
	var closest_d_sq := INF
	for node in tree.get_nodes_in_group("pylons"):
		var pylon := node as ElementalPylon
		if pylon == null or not is_instance_valid(pylon) or pylon.is_queued_for_deletion():
			continue
		var snap_r := pylon.interact_radius
		var d_sq := player_pos.distance_squared_to(pylon.global_position)
		if d_sq <= snap_r * snap_r and d_sq < closest_d_sq:
			closest_d_sq = d_sq
			closest_pylon = pylon

	if closest_pylon == null:
		return
	if not _visited_pylons.is_empty() and _visited_pylons.back() == closest_pylon:
		return

	var was_empty := _visited_pylons.is_empty()
	if not was_empty:
		PylonLinkManager.link_pylons(_visited_pylons.back(), closest_pylon)
	_visited_pylons.append(closest_pylon)
	if was_empty:
		var am := _get_audio_manager()
		if am != null and am.has_method("play_sfx"):
			am.call("play_sfx", "pylon_latch", 1.0, -1.0)
		var vfx := _get_vfx_manager()
		if vfx != null and vfx.has_method("spawn_burst_ring"):
			var latch_col := ElementalComponent.get_element_color(closest_pylon.element).lerp(Color.WHITE, 0.35)
			vfx.call("spawn_burst_ring", closest_pylon.global_position, 14.0, 44.0, latch_col, 0.24, 1.0, 8, false)
	_sync_pylon_pair_previews()


func _clear_pylon_pair_previews() -> void:
	for p in _pair_preview_pylons:
		if is_instance_valid(p) and not p.is_queued_for_deletion():
			p.is_pair_preview = false
	_pair_preview_pylons.clear()
	if is_inside_tree():
		var tree := get_tree()
		if tree != null and tree.get_node_count_in_group("pylons") > 0:
			for node in tree.get_nodes_in_group("pylons"):
				var pylon := node as ElementalPylon
				if pylon != null and is_instance_valid(pylon) and not pylon.is_queued_for_deletion():
					pylon.is_pair_preview = false


func _sync_pylon_pair_previews() -> void:
	if not is_emitting or _visited_pylons.size() != 1 or not is_inside_tree():
		_clear_pylon_pair_previews()
		return
	var anchor := _visited_pylons[0]
	if not is_instance_valid(anchor) or anchor.is_queued_for_deletion():
		_clear_pylon_pair_previews()
		return
	var tree := get_tree()
	if tree == null or tree.get_node_count_in_group("pylons") == 0:
		_clear_pylon_pair_previews()
		return

	var max_pair_dist := get_effective_max_rope_length() * 0.75
	var max_pair_dist_sq := max_pair_dist * max_pair_dist
	var anchor_col := ElementalComponent.get_element_color(anchor.element)
	_pair_preview_pylons.clear()
	for node in tree.get_nodes_in_group("pylons"):
		var pylon := node as ElementalPylon
		if pylon == null or not is_instance_valid(pylon) or pylon.is_queued_for_deletion():
			continue
		if pylon == anchor:
			pylon.is_pair_preview = false
			continue
		if anchor.global_position.distance_squared_to(pylon.global_position) <= max_pair_dist_sq:
			pylon.is_pair_preview = true
			pylon.pair_preview_color = anchor_col.lerp(ElementalComponent.get_element_color(pylon.element), 0.5)
			_pair_preview_pylons.append(pylon)
		else:
			pylon.is_pair_preview = false


func _sync_visual_lines(live_tip = null) -> void:
	ArcRopeVisualsScript.sync_visual_lines(self, live_tip)


func _refresh_conduit_shader_params() -> void:
	ArcRopeVisualsScript.refresh_conduit_shader_params(self)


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


func _can_spawn_zap() -> bool:
	if _active_zaps.size() >= MAX_LOCAL_ZAPS:
		return false
	var vfx := _get_vfx_manager()
	if vfx != null and vfx.has_method("can_spawn_fractal_arc"):
		return bool(vfx.call("can_spawn_fractal_arc"))
	return true


func _sync_vfx_fractal_budget(override_count: int = -1) -> void:
	var vfx := _get_vfx_manager()
	if vfx != null and vfx.has_method("set_external_fractal_arc_count"):
		if _vfx_budget_key.is_empty():
			_vfx_budget_key = "arc_rope_" + str(get_instance_id())
		var count := override_count if override_count >= 0 else _active_zaps.size()
		vfx.call("set_external_fractal_arc_count", _vfx_budget_key, count)


func _record_hit_node_pulse(world_pos: Vector2, duration: float) -> void:
	for i in range(_node_hit_pulses.size()):
		var p: Vector2 = _node_hit_pulses[i]["pos"]
		if p.distance_squared_to(world_pos) <= 16.0:
			_node_hit_pulses[i]["pos"] = world_pos
			_node_hit_pulses[i]["ttl"] = maxf(float(_node_hit_pulses[i]["ttl"]), duration)
			_node_hit_pulses[i]["max_ttl"] = maxf(float(_node_hit_pulses[i]["max_ttl"]), duration)
			return
	if _node_hit_pulses.size() >= MAX_HIT_NODE_PULSES:
		_node_hit_pulses.remove_at(0)
	_node_hit_pulses.append({
		"pos": world_pos,
		"ttl": duration,
		"max_ttl": duration,
	})


func _get_hit_pulse_strength_at(node_pos: Vector2) -> float:
	var best_t := 0.0
	for pulse in _node_hit_pulses:
		var p: Vector2 = pulse["pos"]
		if node_pos.distance_squared_to(p) <= HIT_NODE_MATCH_RADIUS_SQ:
			var max_ttl := maxf(0.01, float(pulse["max_ttl"]))
			var t := clampf(float(pulse["ttl"]) / max_ttl, 0.0, 1.0)
			if t > best_t:
				best_t = t
	return best_t


func _emit_rope_debug() -> void:
	EventBus.rope_updated.emit(arc_nodes.size(), get_effective_max_nodes(), _last_turning_deg, _last_min_gap)


func _draw() -> void:
	ArcRopeVisualsScript.draw_rope_effects(self)
