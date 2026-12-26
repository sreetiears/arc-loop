class_name GrassSeed
extends Node2D
## 草种子（Dendro Core）：6s 自动消散、全场上限 24 颗、支持风场吸附、受雷击转化为超绽放追踪雷弹（支持繁茂强化与凛冬冰冻）。

const MAX_WORLD_CORES: int = 24
const MAX_LIFETIME: float = 6.0
const BASE_HYPERBLOOM_DMG: float = 58.0
const BASE_RADIUS: float = 75.0
const ENHANCED_DMG_MULT: float = 1.35
const ENHANCED_RADIUS: float = 110.0
const FROST_FREEZE_DURATION: float = 1.2
const HOMING_SPEED: float = 450.0
const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const VFXManagerScript := preload("res://autoload/VFXManager.gd")

static var _next_seq: int = 0
static var _active_cores: Array[GrassSeed] = []
static var _leaf_cache_ready: bool = false
static var _leaf_dirs_normal: Array[Vector2] = []
static var _leaf_perps_normal: Array[Vector2] = []
static var _leaf_dirs_enhanced: Array[Vector2] = []
static var _leaf_perps_enhanced: Array[Vector2] = []

var is_enhanced: bool = false
var is_frost: bool = false

var _spawn_seq: int = 0
var _age: float = 0.0
var _auto_hyperbloom_delay: float = -1.0
var _auto_hyperbloom_timer: float = -1.0
var _is_homing: bool = false
var _exploded: bool = false
var _explode_fx_ttl: float = 0.0
var _homing_elapsed: float = 0.0
var _target: Node2D = null
var _flight_dir: Vector2 = Vector2.UP
var _trail_points: Array[Vector2] = []
var _trail_spark_timer: float = 0.0
var _ricochets_left: int = 0
var _hit_target_ids: Dictionary = {}
var _ricochet_fx: Array[Dictionary] = []
var _fin_dirs_scratch: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _leaf_poly_scratch: PackedVector2Array = PackedVector2Array()
var _leaf_loop_scratch: PackedVector2Array = PackedVector2Array()


static func _ensure_leaf_cache() -> void:
	if _leaf_cache_ready:
		return
	_leaf_cache_ready = true
	for l_ang in [-0.55, 0.55]:
		var dir_l := Vector2(sin(l_ang), -cos(l_ang))
		_leaf_dirs_normal.append(dir_l)
		_leaf_perps_normal.append(Vector2(-dir_l.y, dir_l.x))
	for l_ang in [-0.72, 0.0, 0.72]:
		var dir_l := Vector2(sin(l_ang), -cos(l_ang))
		_leaf_dirs_enhanced.append(dir_l)
		_leaf_perps_enhanced.append(Vector2(-dir_l.y, dir_l.x))


func _init() -> void:
	_next_seq += 1
	_spawn_seq = _next_seq


func reset_for_pool() -> void:
	is_enhanced = false
	is_frost = false
	_age = 0.0
	_auto_hyperbloom_delay = -1.0
	_auto_hyperbloom_timer = -1.0
	_is_homing = false
	_exploded = false
	_explode_fx_ttl = 0.0
	_homing_elapsed = 0.0
	_target = null
	_flight_dir = Vector2.UP
	_trail_points.clear()
	_trail_spark_timer = 0.0
	_ricochets_left = 0
	_hit_target_ids.clear()
	_ricochet_fx.clear()
	rotation = 0.0
	scale = Vector2.ONE
	modulate = Color.WHITE
	queue_redraw()


func on_pool_acquire() -> void:
	reset_for_pool()
	_next_seq += 1
	_spawn_seq = _next_seq
	if is_inside_tree():
		add_to_group("dendro_cores")
		_register_active_core()
		_enforce_world_cap()


func on_pool_release() -> void:
	reset_for_pool()
	if is_in_group("dendro_cores"):
		remove_from_group("dendro_cores")
	_active_cores.erase(self)


func _exit_tree() -> void:
	_active_cores.erase(self)


func _register_active_core() -> void:
	if not _active_cores.has(self):
		_active_cores.append(self)


func _release_or_free() -> void:
	if has_meta("_pool_owner") and has_meta("_pool_key"):
		var pool := get_meta("_pool_owner") as ObjectPool
		if pool != null and is_instance_valid(pool):
			pool.release(str(get_meta("_pool_key")), self)
			return
	queue_free()


func setup(origin: Vector2, p_is_enhanced: bool = false, p_is_frost: bool = false, auto_hyperbloom_delay: float = -1.0) -> void:
	global_position = origin
	is_enhanced = p_is_enhanced
	is_frost = p_is_frost
	_auto_hyperbloom_delay = auto_hyperbloom_delay
	_auto_hyperbloom_timer = auto_hyperbloom_delay
	_age = 0.0
	_is_homing = false
	_exploded = false
	_explode_fx_ttl = 0.0
	_homing_elapsed = 0.0
	_target = null
	_flight_dir = Vector2.UP
	_trail_spark_timer = 0.0
	_ricochets_left = 1 if (GameManager != null and GameManager.has_upgrade("elem_lush_frenzy")) else 0
	_hit_target_ids.clear()
	_ricochet_fx.clear()
	_trail_points.clear()
	rotation = 0.0
	scale = Vector2.ONE
	modulate = Color.WHITE
	if is_inside_tree():
		add_to_group("dendro_cores")
		_register_active_core()
		_enforce_world_cap()
	queue_redraw()


func _ready() -> void:
	z_index = 6
	if has_meta("_pool_prewarming"):
		return
	add_to_group("dendro_cores")
	_register_active_core()
	_enforce_world_cap()


func _enforce_world_cap() -> void:
	while _active_cores.size() > MAX_WORLD_CORES:
		var oldest := _active_cores.pop_front() as GrassSeed
		if oldest == null or not is_instance_valid(oldest) or oldest.is_queued_for_deletion():
			continue
		if oldest == self:
			_active_cores.append(self)
			break
		if oldest.has_meta("_pool_is_pooled") and bool(oldest.get_meta("_pool_is_pooled")):
			continue
		oldest.remove_from_group("dendro_cores")
		oldest._release_or_free()


func apply_pull(target_pos: Vector2, pull_speed: float, delta: float) -> void:
	if _is_homing or _exploded or delta <= 0.0 or pull_speed <= 0.0:
		return
	global_position = global_position.move_toward(target_pos, pull_speed * delta)


func get_explosion_radius() -> float:
	var r := ENHANCED_RADIUS if is_enhanced else BASE_RADIUS
	if GameManager != null and GameManager.has_upgrade("elem_lush_frenzy"):
		r *= 1.5
	return r


func trigger_hyperbloom(is_frost_override: bool = false) -> void:
	if is_frost_override:
		is_frost = true
	if _is_homing or _exploded:
		return
	_is_homing = true
	_homing_elapsed = 0.0
	_trail_spark_timer = 0.0
	_ricochets_left = 1 if (GameManager != null and GameManager.has_upgrade("elem_lush_frenzy")) else 0
	_hit_target_ids.clear()
	_target = _find_nearest_enemy()
	if _target != null and is_instance_valid(_target):
		var delta_vec := _target.global_position - global_position
		if delta_vec.length_squared() > 0.01:
			_flight_dir = delta_vec.normalized()
	else:
		_flight_dir = Vector2.from_angle(randf() * TAU)
	_trail_points.clear()
	_trail_points.append(global_position)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return

	for i in range(_ricochet_fx.size() - 1, -1, -1):
		var fx := _ricochet_fx[i]
		fx["ttl"] = float(fx["ttl"]) - delta
		if float(fx["ttl"]) <= 0.0:
			_ricochet_fx.remove_at(i)

	if _exploded:
		_explode_fx_ttl -= delta
		queue_redraw()
		if _explode_fx_ttl <= 0.0 and _ricochet_fx.is_empty():
			_release_or_free()
		return

	if not _is_homing:
		_age += delta
		if _auto_hyperbloom_delay >= 0.0:
			_auto_hyperbloom_timer -= delta
			if _auto_hyperbloom_timer <= 0.0:
				trigger_hyperbloom(false)
				queue_redraw()
				return
		if _age >= MAX_LIFETIME:
			remove_from_group("dendro_cores")
			_active_cores.erase(self)
			_release_or_free()
			return
	else:
		_homing_elapsed += delta
		if not _is_valid_target_enemy(_target):
			_target = _find_nearest_enemy()

		if _is_valid_target_enemy(_target):
			var to_target := _target.global_position - global_position
			var dist := to_target.length()
			var hit_thresh := 20.0
			var target_base := _target as BaseEnemy
			if target_base != null:
				hit_thresh = maxf(16.0, target_base.hit_radius + 6.0)
			elif _target is TestEnemy:
				hit_thresh = maxf(16.0, (_target as TestEnemy).hit_radius + 6.0)
			elif _target.has_method("get_hit_radius"):
				hit_thresh = maxf(16.0, float(_target.call("get_hit_radius")) + 6.0)
			if dist <= hit_thresh:
				_explode()
				queue_redraw()
				return
			_flight_dir = to_target / dist
			global_position += _flight_dir * HOMING_SPEED * delta
		else:
			# 无有效敌方目标时仅原地小幅盘旋并快速消散，不再直飞屏幕上方空爆贴字
			global_position += _flight_dir * (HOMING_SPEED * 0.18) * delta
			if _homing_elapsed >= 0.22:
				_explode()
				queue_redraw()
				return

		_trail_points.append(global_position)
		if _trail_points.size() > 8:
			_trail_points.remove_at(0)

		_trail_spark_timer -= delta
		if _trail_spark_timer <= 0.0:
			_trail_spark_timer = 0.08
			_spawn_homing_spark()

		if _homing_elapsed >= 3.0:
			_explode()
			queue_redraw()
			return

	queue_redraw()


func _explode() -> void:
	if _exploded:
		return

	var dmg := BASE_HYPERBLOOM_DMG * (ENHANCED_DMG_MULT if is_enhanced else 1.0)
	var radius := get_explosion_radius()
	var r_sq := radius * radius
	var hit_target: Node = null
	var impact_pos: Vector2 = global_position
	if _is_valid_target_enemy(_target):
		impact_pos = _target.global_position
		global_position = impact_pos
		_hit_target_ids[_target.get_instance_id()] = true

	if EnemySpatialGrid != null:
		var query_r := radius + EnemySpatialGrid.get_max_hit_radius()
		var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
		var cand_count: int = EnemySpatialGrid.query_radius_into(impact_pos, query_r, query_buf)
		for i in range(cand_count):
			var enemy := query_buf[i]
			if not _is_valid_target_enemy(enemy):
				continue
			if enemy.global_position.distance_squared_to(impact_pos) > r_sq:
				continue
			if hit_target == null:
				hit_target = enemy
				impact_pos = enemy.global_position
				global_position = impact_pos
			_hit_target_ids[enemy.get_instance_id()] = true

			var ec: ElementalComponent = null
			var hc: HealthComponent = null
			var enemy_base := enemy as BaseEnemy
			if enemy_base != null:
				ec = enemy_base.elemental_comp
				hc = enemy_base.health_comp
			elif enemy is TestEnemy:
				var te := enemy as TestEnemy
				ec = te.elemental_comp
				hc = te.health_comp
			else:
				ec = enemy.get_node_or_null("ElementalComponent") as ElementalComponent
				hc = enemy.get_node_or_null("HealthComponent") as HealthComponent

			if is_frost and ec != null:
				ec.apply_freeze(FROST_FREEZE_DURATION)
			if hc != null:
				hc.apply_elemental_damage(
					dmg,
					ElementalComponent.Element.ELECTRO,
					false,
					true,
					false,
					false,
					false,
					"hyperbloom"
				)
			if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and (enemy_base == null or not enemy_base._is_dying) and ec != null:
				ec.apply_element_fast(
					ElementalComponent.Element.ELECTRO,
					ElementalComponent.GAUGE_WEAK,
					"hyperbloom",
					true,
					self
				)
		EnemySpatialGrid.release_query_buffer(query_buf)

	if hit_target != null:
		var reaction_col := Color(0.48, 0.88, 1.0, 1.0) if is_frost else Color(0.38, 0.95, 0.56, 1.0)
		EventBus.reaction_triggered.emit(
			impact_pos,
			"hyperbloom",
			"超绽放",
			reaction_col,
			hit_target
		)

	if hit_target != null and _ricochets_left > 0:
		var next_target := _find_nearest_enemy(_hit_target_ids, 420.0)
		if next_target != null:
			_ricochets_left -= 1
			_ricochet_fx.append({
				"world_pos": impact_pos,
				"radius": radius,
				"ttl": 0.24,
				"max_ttl": 0.24,
			})
			_target = next_target
			_homing_elapsed = 0.0
			var delta_vec := _target.global_position - global_position
			if delta_vec.length_squared() > 0.01:
				_flight_dir = delta_vec.normalized()
			return

	_exploded = true
	_explode_fx_ttl = 0.24 if hit_target != null else 0.0
	remove_from_group("dendro_cores")
	_active_cores.erase(self)
	if hit_target == null and _ricochet_fx.is_empty():
		_release_or_free()


func _find_nearest_enemy(exclude_ids: Dictionary = {}, max_radius: float = INF) -> Node2D:
	if EnemySpatialGrid == null:
		return null
	if exclude_ids.is_empty():
		var search_r := max_radius if max_radius < INF else 600.0
		var nearest := EnemySpatialGrid.query_nearest(global_position, search_r)
		if nearest != null or max_radius < INF:
			return nearest
		var best_fallback: Node2D = null
		var best_fallback_d_sq := INF
		for enemy in EnemySpatialGrid.get_active_enemies_ref():
			if not _is_valid_target_enemy(enemy):
				continue
			var d_sq := enemy.global_position.distance_squared_to(global_position)
			if d_sq < best_fallback_d_sq:
				best_fallback_d_sq = d_sq
				best_fallback = enemy
		return best_fallback

	var use_radius := max_radius < INF
	var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer() if use_radius else ([] as Array[Node2D])
	var candidates: Array[Node2D] = query_buf if use_radius else EnemySpatialGrid.get_active_enemies_ref()
	var cand_count: int = EnemySpatialGrid.query_radius_into(global_position, max_radius, query_buf) if use_radius else candidates.size()
	var best: Node2D = null
	var best_d_sq := INF
	var max_r_sq := max_radius * max_radius if use_radius else INF
	for i in range(cand_count):
		var enemy := candidates[i]
		if not _is_valid_target_enemy(enemy):
			continue
		if exclude_ids.has(enemy.get_instance_id()):
			continue
		var d_sq := enemy.global_position.distance_squared_to(global_position)
		if d_sq <= max_r_sq and d_sq < best_d_sq:
			best_d_sq = d_sq
			best = enemy
	if use_radius:
		EnemySpatialGrid.release_query_buffer(query_buf)
	return best


static func _is_valid_target_enemy(node: Variant) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var enemy_base := node as BaseEnemy
	if enemy_base != null:
		return (
			not enemy_base.is_queued_for_deletion()
			and enemy_base.process_mode != Node.PROCESS_MODE_DISABLED
			and not enemy_base._is_dying
			and enemy_base.is_in_group("enemies")
		)
	if not (node is Node):
		return false
	var n := node as Node
	return (
		not n.is_queued_for_deletion()
		and n.process_mode != Node.PROCESS_MODE_DISABLED
		and n.is_in_group("enemies")
		and n.get("_is_dying") != true
	)


func _spawn_homing_spark() -> void:
	if VFXManager == null or not is_inside_tree():
		return
	var spark_col := (
		Color(0.54, 0.90, 1.0, 0.94)
		if is_frost
		else (Color(0.76, 0.50, 1.0, 0.94) if randf() < 0.65 else Color(0.42, 0.96, 0.58, 0.94))
	)
	var back_dir := (-_flight_dir).rotated(randf_range(-0.55, 0.55))
	VFXManager.spawn_shard(
		global_position - _flight_dir * 6.0,
		back_dir * randf_range(55.0, 115.0),
		randf_range(2.6, 3.8),
		spark_col,
		0.22,
		VFXManagerScript.VfxShardNode.Shape.SPARK,
		6.5,
		0.0,
		6
	)


func _draw() -> void:
	for fx in _ricochet_fx:
		var local_pos := to_local(fx["world_pos"] as Vector2)
		var r := float(fx["radius"])
		var max_ttl := float(fx["max_ttl"])
		var ttl := float(fx["ttl"])
		var progress := clampf(1.0 - (ttl / max_ttl), 0.0, 1.0)
		var alpha := clampf(ttl / max_ttl, 0.0, 1.0)
		var fx_col := Color(0.48, 0.88, 1.0, alpha * 0.65) if is_frost else Color(0.45, 0.95, 0.62, alpha * 0.65)
		var fx_r := lerpf(14.0, r, progress)
		draw_arc(local_pos, fx_r, 0.0, TAU, 28, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, alpha * 0.55), 3.2, true)
		draw_arc(local_pos, fx_r, 0.0, TAU, 28, fx_col, 1.8, true)

	if _exploded:
		var radius := get_explosion_radius()
		var progress := clampf(1.0 - (_explode_fx_ttl / 0.24), 0.0, 1.0)
		var alpha := clampf(_explode_fx_ttl / 0.24, 0.0, 1.0)
		var ring_col := Color(0.48, 0.88, 1.0, alpha * 0.65) if is_frost else Color(0.45, 0.95, 0.62, alpha * 0.65)
		var exp_r := lerpf(14.0, radius, progress)
		draw_arc(Vector2.ZERO, exp_r, 0.0, TAU, 28, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, alpha * 0.55), 3.2, true)
		draw_arc(Vector2.ZERO, exp_r, 0.0, TAU, 28, ring_col, 1.8, true)
		return

	if _is_homing:
		# 锁定目标脚下旋转紫绿追踪准星环（飞行期间清晰展示锁定对象）
		if _is_valid_target_enemy(_target):
			var t_local := to_local(_target.global_position)
			var lock_col := Color(0.74, 0.94, 1.0, 0.84) if is_frost else Color(0.72, 0.36, 1.0, 0.86)
			var lock_rot := _homing_elapsed * 5.2
			for q in range(4):
				var a0 := lock_rot + float(q) * (PI * 0.5) + 0.18
				var a1 := a0 + 0.55
				draw_arc(t_local, 18.0, a0, a1, 5, Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.72), 3.0)
				draw_arc(t_local, 18.0, a0, a1, 5, lock_col, 1.6)

		var pt_count := _trail_points.size()
		if pt_count >= 2:
			var tail_col := Color(0.18, 0.54, 1.0, 0.30) if is_frost else Color(0.70, 0.34, 1.0, 0.34)
			var head_col := Color(0.76, 0.95, 1.0, 0.96) if is_frost else Color(0.36, 0.94, 0.34, 0.96)
			var base_w := 6.0 if is_enhanced else 4.4
			for i in range(pt_count - 1):
				var frac := float(i + 1) / float(pt_count - 1)
				var p0 := to_local(_trail_points[i])
				var p1 := to_local(_trail_points[i + 1])
				var seg_w := lerpf(1.4, base_w, frac)
				var ink_seg := Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, lerpf(0.28, 0.88, frac))
				draw_line(p0, p1, ink_seg, seg_w + 2.4, true)
			for i in range(pt_count - 1):
				var frac := float(i + 1) / float(pt_count - 1)
				var p0 := to_local(_trail_points[i])
				var p1 := to_local(_trail_points[i + 1])
				var seg_w := lerpf(1.4, base_w, frac)
				draw_line(p0, p1, tail_col.lerp(head_col, frac), seg_w, true)
				var core_seg_col := Color(0.94, 0.99, 1.0, frac * 0.90) if is_frost else Color(0.92, 1.0, 0.68, frac * 0.90)
				draw_line(p0, p1, core_seg_col, maxf(1.0, seg_w * 0.38), true)
				# 缠绕螺旋紫/冰副丝
				var seg_d := p1 - p0
				var seg_l := seg_d.length()
				if seg_l > 2.0:
					var perp_s := Vector2(-seg_d.y, seg_d.x) / seg_l
					var h_off := sin(_homing_elapsed * 26.0 + float(i) * 1.4) * (4.2 * frac)
					var hp0 := p0 + perp_s * h_off
					var hp1 := p1 - perp_s * h_off
					var helix_col := Color(0.76, 0.96, 1.0, frac * 0.85) if is_frost else Color(0.76, 0.40, 1.0, frac * 0.88)
					draw_line(hp0, hp1, helix_col, 1.4, true)

		var fwd := _flight_dir.normalized() if _flight_dir.length_squared() > 0.001 else Vector2.UP
		var side := Vector2(-fwd.y, fwd.x)
		var head_r := 7.2 if is_enhanced else 5.4
		var body_col := Color(0.50, 0.88, 1.0, 1.0) if is_frost else Color(0.42, 0.96, 0.56, 1.0)
		var bright_core := Color(0.92, 0.99, 1.0, 1.0) if is_frost else Color(0.84, 1.0, 0.88, 1.0)
		var fin_col := Color(0.72, 0.95, 1.0, 0.96) if is_frost else Color(0.78, 0.52, 1.0, 0.96)

		_fin_dirs_scratch[0] = (-fwd * 0.85 + side * 0.72).normalized()
		_fin_dirs_scratch[1] = (-fwd * 0.85 - side * 0.72).normalized()
		_fin_dirs_scratch[2] = fwd
		_fin_dirs_scratch[3] = -fwd
		for f_idx in range(4):
			var f_dir: Vector2 = _fin_dirs_scratch[f_idx]
			var f_len := (head_r * 1.95) if f_idx < 2 else (head_r * 1.55)
			var tip := f_dir * f_len
			draw_line(Vector2.ZERO, tip, INK_COLOR, 3.2, true)
			draw_line(Vector2.ZERO, tip, fin_col if f_idx < 2 else bright_core, 1.6, true)

		draw_circle(Vector2.ZERO, head_r + 1.6, INK_COLOR)
		draw_circle(Vector2.ZERO, head_r, body_col)
		draw_circle(Vector2.ZERO, head_r * 0.52, bright_core)
		return

	var pulse := 1.0 + 0.04 * sin(_age * 4.0)
	var base_r := (8.4 if is_enhanced else 6.4) * pulse
	var fill_col := (
		Color(0.36, 0.76, 0.88, 0.84)
		if is_frost
		else (Color(0.30, 0.76, 0.40, 0.86) if is_enhanced else Color(0.24, 0.66, 0.36, 0.84))
	)
	var rim_col := (
		Color(0.72, 0.92, 0.98, 0.76)
		if is_frost
		else (Color(0.68, 0.90, 0.46, 0.78) if is_enhanced else Color(0.50, 0.84, 0.54, 0.72))
	)
	var leaf_col := (
		Color(0.56, 0.86, 0.96, 0.84)
		if is_frost
		else (Color(0.50, 0.84, 0.42, 0.86) if is_enhanced else Color(0.34, 0.74, 0.40, 0.84))
	)

	_ensure_leaf_cache()
	var leaf_dirs := _leaf_dirs_enhanced if is_enhanced else _leaf_dirs_normal
	var leaf_perps := _leaf_perps_enhanced if is_enhanced else _leaf_perps_normal
	if _leaf_poly_scratch.size() != 4:
		_leaf_poly_scratch.resize(4)
	if _leaf_loop_scratch.size() != 5:
		_leaf_loop_scratch.resize(5)
	var stem := Vector2(0.0, -base_r * 0.55)
	var leaf_w := base_r * (0.34 if is_frost else 0.42)
	var leaf_count := leaf_dirs.size()
	for l_idx in range(leaf_count):
		var dir_l: Vector2 = leaf_dirs[l_idx]
		var perp_l: Vector2 = leaf_perps[l_idx]
		var leaf_len := base_r * (1.25 if (is_enhanced and l_idx == 1) else 0.98)
		var p1 := stem + dir_l * (leaf_len * 0.55) + perp_l * leaf_w
		var p2 := stem + dir_l * leaf_len
		var p3 := stem + dir_l * (leaf_len * 0.55) - perp_l * leaf_w
		_leaf_poly_scratch[0] = stem
		_leaf_poly_scratch[1] = p1
		_leaf_poly_scratch[2] = p2
		_leaf_poly_scratch[3] = p3
		_leaf_loop_scratch[0] = stem
		_leaf_loop_scratch[1] = p1
		_leaf_loop_scratch[2] = p2
		_leaf_loop_scratch[3] = p3
		_leaf_loop_scratch[4] = stem
		draw_colored_polygon(_leaf_poly_scratch, leaf_col)
		draw_polyline(_leaf_loop_scratch, INK_COLOR, 1.6, true)

	draw_circle(Vector2.ZERO, base_r + 1.8, INK_COLOR)
	draw_circle(Vector2.ZERO, base_r, fill_col)
	draw_arc(Vector2.ZERO, base_r * 0.72, 0.0, TAU, 16, rim_col, 1.4, true)
	if is_frost:
		var c_sz := base_r * 0.42
		draw_line(Vector2(-c_sz, 0.0), Vector2(c_sz, 0.0), Color(0.92, 0.99, 1.0, 0.95), 1.4, true)
		draw_line(Vector2(0.0, -c_sz), Vector2(0.0, c_sz), Color(0.92, 0.99, 1.0, 0.95), 1.4, true)
	elif is_enhanced:
		draw_circle(Vector2(-base_r * 0.25, -base_r * 0.25), base_r * 0.24, Color(0.92, 1.0, 0.72, 0.95))
