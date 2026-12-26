class_name LunarStormCloud
extends Node2D
## 月感电 Layer 1 & Layer 2：双层滚动噪声雷暴云 + HDR 弯月光环 + 分形 Line2D 月雷 + 银白涟漪/4向星芒粒子。

const HOVER_OFFSET: Vector2 = Vector2(0.0, -42.0)
const BASE_DAMAGE: float = 78.0
const CRIT_CHANCE: float = 0.35
const CRIT_MULT: float = 1.8
const STRIKE_SEARCH_RADIUS: float = 220.0
const CLOUD_SHADER_PATH: String = "res://shaders/lunar_cloud.gdshader"
const _GLINT_DIRS: Array[Vector2] = [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]

var _target: Node2D = null
var _anchor_pos: Vector2 = Vector2.ZERO
var _duration: float = 6.0
var _bolt_interval: float = 1.5
var _elapsed: float = 0.0
var _bolt_timer: float = 0.0
var _is_setup: bool = false
var _expired: bool = false
var _fade_elapsed: float = 0.0
var _strikes_fired: int = 0
var _max_expected_strikes: int = 4

var _cloud_rect: ColorRect
var _cloud_material: ShaderMaterial
var _crescent_halo: Polygon2D
var _cloud_flash_timer: float = 0.0

# { "ink": Line2D, "outer": Line2D, "inner": Line2D, "ttl": float, "max_ttl": float }
var _active_bolts: Array[Dictionary] = []
# { "world_pos": Vector2, "ttl": float, "max_ttl": float, "is_crit": bool, "glow_sprite": Sprite2D, "glow_ttl": float, "glow_max_ttl": float }
var _active_impacts: Array[Dictionary] = []
var _had_impact_draw: bool = false
var _diamond_scratch: PackedVector2Array = PackedVector2Array()


func setup(target: Node2D, anchor_pos: Vector2, duration: float = 6.0, bolt_interval: float = 1.5) -> void:
	_cleanup_active_vfx()
	_had_impact_draw = false
	_target = target
	_duration = maxf(0.5, duration)
	_bolt_interval = maxf(0.2, bolt_interval)
	if GameManager != null and GameManager.has_upgrade("elem_lunar_resonance"):
		_duration += _bolt_interval + 0.02
	_max_expected_strikes = maxi(1, int(floor(_duration / _bolt_interval + 0.001)))
	_elapsed = 0.0
	_bolt_timer = 0.0
	_strikes_fired = 0
	_expired = false
	_fade_elapsed = 0.0
	_cloud_flash_timer = 0.0
	_is_setup = true

	if _target != null and is_instance_valid(_target):
		_anchor_pos = _target.global_position
	else:
		_anchor_pos = anchor_pos

	global_position = _anchor_pos + HOVER_OFFSET
	_ensure_visuals()
	if _cloud_material != null:
		_cloud_material.set_shader_parameter("alpha_scale", 1.0)
	if _crescent_halo != null:
		_crescent_halo.modulate.a = 1.0
	queue_redraw()


func _ready() -> void:
	z_index = 18
	_ensure_visuals()
	if not _is_setup:
		_anchor_pos = global_position - HOVER_OFFSET
	queue_redraw()


func _exit_tree() -> void:
	_cleanup_active_vfx()


func _cleanup_active_vfx() -> void:
	for entry in _active_bolts:
		var ink := entry.get("ink", null) as Line2D
		if ink != null and is_instance_valid(ink) and not ink.is_queued_for_deletion():
			ink.queue_free()
		var outer := entry.get("outer", null) as Line2D
		if outer != null and is_instance_valid(outer) and not outer.is_queued_for_deletion():
			outer.queue_free()
		var inner := entry.get("inner", null) as Line2D
		if inner != null and is_instance_valid(inner) and not inner.is_queued_for_deletion():
			inner.queue_free()
	_active_bolts.clear()

	for impact in _active_impacts:
		var glow_spr := impact.get("glow_sprite", null) as Sprite2D
		if glow_spr != null and is_instance_valid(glow_spr):
			glow_spr.visible = false
			if not glow_spr.is_queued_for_deletion():
				glow_spr.queue_free()
	_active_impacts.clear()


func _ensure_visuals() -> void:
	if _cloud_rect == null:
		_cloud_rect = get_node_or_null("CloudRect") as ColorRect
	if _cloud_rect == null:
		_cloud_rect = ColorRect.new()
		_cloud_rect.name = "CloudRect"
		_cloud_rect.position = Vector2(-100.0, -65.0)
		_cloud_rect.size = Vector2(200.0, 130.0)
		_cloud_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cloud_rect.focus_mode = Control.FOCUS_NONE
		add_child(_cloud_rect)
	else:
		_cloud_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cloud_rect.focus_mode = Control.FOCUS_NONE

	if _cloud_material == null:
		_cloud_material = ShaderMaterial.new()
		if ResourceLoader.exists(CLOUD_SHADER_PATH):
			_cloud_material.shader = load(CLOUD_SHADER_PATH) as Shader

		var tex_a: NoiseTexture2D = null
		var tex_b: NoiseTexture2D = null
		if VFXManager != null and VFXManager.has_method("get_shared_noise_texture"):
			tex_a = VFXManager.get_shared_noise_texture(0)
			tex_b = VFXManager.get_shared_noise_texture(1)

		if tex_a == null:
			var noise_a := FastNoiseLite.new()
			noise_a.seed = 101
			noise_a.noise_type = FastNoiseLite.TYPE_SIMPLEX
			noise_a.frequency = 0.032
			noise_a.fractal_octaves = 3

			tex_a = NoiseTexture2D.new()
			tex_a.width = 128
			tex_a.height = 128
			tex_a.seamless = true
			tex_a.noise = noise_a

		if tex_b == null:
			var noise_b := FastNoiseLite.new()
			noise_b.seed = 207
			noise_b.noise_type = FastNoiseLite.TYPE_SIMPLEX
			noise_b.frequency = 0.048
			noise_b.fractal_octaves = 3

			tex_b = NoiseTexture2D.new()
			tex_b.width = 128
			tex_b.height = 128
			tex_b.seamless = true
			tex_b.noise = noise_b

		_cloud_material.set_shader_parameter("noise_tex_a", tex_a)
		_cloud_material.set_shader_parameter("noise_tex_b", tex_b)
		_cloud_material.set_shader_parameter("scroll_a", Vector2(0.08, 0.03))
		_cloud_material.set_shader_parameter("scroll_b", Vector2(-0.05, 0.06))
		_cloud_material.set_shader_parameter("color_deep", Color(0.11, 0.09, 0.22, 0.78))
		_cloud_material.set_shader_parameter("color_silver", Color(0.68, 0.80, 0.98, 0.82))
		_cloud_material.set_shader_parameter("alpha_scale", 1.0)
		_cloud_material.set_shader_parameter("strike_flash", 0.0)
		_cloud_rect.material = _cloud_material

	if _crescent_halo == null:
		_crescent_halo = get_node_or_null("CrescentHalo") as Polygon2D
	if _crescent_halo == null:
		_crescent_halo = Polygon2D.new()
		_crescent_halo.name = "CrescentHalo"
		add_child(_crescent_halo)
	_crescent_halo.polygon = _build_crescent_polygon(16.0, 13.0, 6.5)
	_crescent_halo.color = Color(0.84, 0.90, 0.96, 0.88)
	_crescent_halo.z_index = 1


func _process(delta: float) -> void:
	if delta <= 0.0:
		return

	_elapsed += delta

	# 平滑跟随目标上方 42px
	if _is_valid_target_enemy(_target):
		_anchor_pos = _target.global_position
	else:
		_target = null
		var replacement := _find_nearest_enemy(_anchor_pos, STRIKE_SEARCH_RADIUS)
		if replacement != null:
			_target = replacement
			_anchor_pos = replacement.global_position

	var desired_pos := _anchor_pos + HOVER_OFFSET
	global_position = global_position.lerp(desired_pos, minf(1.0, delta * 8.0))

	# 弯月光环旋转与云层落雷闪光衰减
	if _crescent_halo != null:
		_crescent_halo.rotation += delta * (1.5 if _cloud_flash_timer > 0.0 else 0.75)
		var pulse := 1.0 + 0.10 * sin(_elapsed * 3.2) + clampf(_cloud_flash_timer / 0.24, 0.0, 1.0) * 0.22
		_crescent_halo.scale = Vector2(pulse, pulse)
	if _cloud_flash_timer > 0.0:
		_cloud_flash_timer = maxf(0.0, _cloud_flash_timer - delta)
		if _cloud_material != null:
			_cloud_material.set_shader_parameter("strike_flash", clampf(_cloud_flash_timer / 0.24, 0.0, 1.0))

	if not _expired:
		_bolt_timer += delta
		while _bolt_timer >= _bolt_interval and _strikes_fired < _max_expected_strikes:
			_bolt_timer -= _bolt_interval
			_strikes_fired += 1
			_execute_lunar_bolt()

		if _elapsed >= _duration:
			_expired = true

	if _expired:
		_fade_elapsed += delta
		var fade_alpha := clampf(1.0 - (_fade_elapsed / 0.35), 0.0, 1.0)
		if _cloud_material != null:
			_cloud_material.set_shader_parameter("alpha_scale", fade_alpha)
		if _crescent_halo != null:
			_crescent_halo.modulate.a = fade_alpha

	# 更新分形闪电 Line2D 生命周期
	for i in range(_active_bolts.size() - 1, -1, -1):
		var entry := _active_bolts[i]
		var ttl := float(entry["ttl"]) - delta
		entry["ttl"] = ttl
		var alpha := clampf(ttl / float(entry["max_ttl"]), 0.0, 1.0)
		var ink := entry.get("ink", null) as Line2D
		var outer := entry["outer"] as Line2D
		var inner := entry["inner"] as Line2D
		if ttl <= 0.0:
			if ink != null and is_instance_valid(ink):
				ink.queue_free()
			if outer != null and is_instance_valid(outer):
				outer.queue_free()
			if inner != null and is_instance_valid(inner):
				inner.queue_free()
			_active_bolts.remove_at(i)
		else:
			if ink != null and is_instance_valid(ink):
				ink.modulate.a = alpha
			if outer != null and is_instance_valid(outer):
				outer.modulate.a = alpha
			if inner != null and is_instance_valid(inner):
				inner.modulate.a = alpha

	# 更新地面银白涟漪与 4 向星芒粒子生命周期
	for i in range(_active_impacts.size() - 1, -1, -1):
		var impact := _active_impacts[i]
		var ttl := float(impact["ttl"]) - delta
		impact["ttl"] = ttl
		var glow_spr := impact.get("glow_sprite", null) as Sprite2D
		if glow_spr != null and is_instance_valid(glow_spr):
			var glow_ttl := float(impact.get("glow_ttl", 0.0)) - delta
			impact["glow_ttl"] = glow_ttl
			if glow_ttl <= 0.0 or ttl <= 0.0:
				glow_spr.visible = false
				if not glow_spr.is_queued_for_deletion():
					glow_spr.queue_free()
				impact["glow_sprite"] = null
			else:
				var glow_max := maxf(0.01, float(impact.get("glow_max_ttl", 0.28)))
				var glow_ratio := clampf(glow_ttl / glow_max, 0.0, 1.0)
				glow_spr.position = to_local(impact["world_pos"] as Vector2)
				glow_spr.modulate.a = clampf(0.26 * glow_ratio, 0.0, 0.30)
				var glow_scale := (76.0 / 64.0) * lerpf(1.14, 0.86, 1.0 - glow_ratio)
				glow_spr.scale = Vector2.ONE * glow_scale
		if ttl <= 0.0:
			if glow_spr != null and is_instance_valid(glow_spr):
				glow_spr.visible = false
				if not glow_spr.is_queued_for_deletion():
					glow_spr.queue_free()
				impact["glow_sprite"] = null
			_active_impacts.remove_at(i)

	var has_impacts := not _active_impacts.is_empty()
	if has_impacts or _had_impact_draw:
		queue_redraw()
		_had_impact_draw = has_impacts

	if _expired and _fade_elapsed >= 0.35 and _active_bolts.is_empty() and _active_impacts.is_empty():
		queue_free()


func _execute_lunar_bolt() -> void:
	var ground_pos := global_position - HOVER_OFFSET
	var strike_target: Node2D = null
	var keep_r := STRIKE_SEARCH_RADIUS + 80.0
	if _is_valid_target_enemy(_target) and _target.global_position.distance_squared_to(ground_pos) <= keep_r * keep_r:
		strike_target = _target
	else:
		strike_target = _find_nearest_enemy(ground_pos, STRIKE_SEARCH_RADIUS)

	var is_crit := randf() < CRIT_CHANCE
	var raw_dmg := BASE_DAMAGE * (CRIT_MULT if is_crit else 1.0)
	var impact_pos := ground_pos

	if _is_valid_target_enemy(strike_target):
		impact_pos = strike_target.global_position
		var hc: HealthComponent = null
		var ec: ElementalComponent = null
		var strike_base := strike_target as BaseEnemy
		if strike_base != null:
			hc = strike_base.health_comp
			ec = strike_base.elemental_comp
		elif strike_target is TestEnemy:
			var te := strike_target as TestEnemy
			hc = te.health_comp
			ec = te.elemental_comp
		else:
			hc = strike_target.get_node_or_null("HealthComponent") as HealthComponent
			ec = strike_target.get_node_or_null("ElementalComponent") as ElementalComponent

		if hc != null:
			hc.apply_elemental_damage(
				raw_dmg,
				ElementalComponent.Element.ELECTRO,
				false,
				true,
				is_crit,
				true,
				false,
				"lunar_bolt"
			)
		if is_instance_valid(strike_target) and not strike_target.is_queued_for_deletion() and (strike_base == null or not strike_base._is_dying):
			if ec != null:
				ec.apply_element_fast(ElementalComponent.Element.ELECTRO, ElementalComponent.GAUGE_WEAK, "lunar_bolt", true, self)

	_cloud_flash_timer = 0.24 if is_crit else 0.16
	if _cloud_material != null:
		_cloud_material.set_shader_parameter("strike_flash", 1.0)
	_spawn_bolt_lines(impact_pos, is_crit)
	var glow_spr: Sprite2D = null
	if is_crit and VFXManager != null and VFXManager.has_method("create_soft_glow_sprite"):
		glow_spr = VFXManager.create_soft_glow_sprite(Color(0.75, 0.90, 1.0, 1.0), 76.0, 0.26)
		if glow_spr != null:
			glow_spr.show_behind_parent = true
			add_child(glow_spr)
			glow_spr.position = to_local(impact_pos)
	if is_crit and VFXManager != null and is_inside_tree():
		VFXManager.spawn_shader_burst(
			impact_pos,
			6,
			104.0,
			Color(0.62, 0.80, 1.0, 1.0),
			Color(0.96, 0.99, 1.0, 1.0),
			0.38,
			17,
			0.86
		)
		for s_i in range(4):
			var sa := float(s_i) * (PI * 0.5) + randf_range(-0.2, 0.2)
			VFXManager.spawn_shard(
				impact_pos + Vector2.from_angle(sa) * 10.0,
				Vector2.from_angle(sa) * randf_range(135.0, 210.0),
				randf_range(4.8, 6.8),
				Color(0.84, 0.92, 1.0, 0.96),
				0.32,
				7,
				4.8,
				randf_range(-9.0, 9.0),
				17
			)
	_active_impacts.append({
		"world_pos": impact_pos,
		"ttl": 0.32,
		"max_ttl": 0.32,
		"is_crit": is_crit,
		"glow_sprite": glow_spr,
		"glow_ttl": 0.28,
		"glow_max_ttl": 0.28,
	})
	_had_impact_draw = true
	queue_redraw()
	if is_crit:
		EventBus.impact_hitstop_requested.emit(
			impact_pos,
			1,
			Color(0.76, 0.88, 1.0, 1.0),
			96.0,
			Vector2.DOWN
		)
		EventBus.hitstop_requested.emit(0.20, 0.035)
		EventBus.camera_shake_requested.emit(6.5, 0.16)
	else:
		EventBus.camera_shake_requested.emit(2.5, 0.12)


func _spawn_bolt_lines(impact_world_pos: Vector2, is_crit: bool = false) -> void:
	var start_local := Vector2(randf_range(-10.0, 10.0), 6.0)
	var end_local := to_local(impact_world_pos)
	var pts := _generate_midpoint_bolt(start_local, end_local, 5, 24.0 if is_crit else 20.0)

	var ink := Line2D.new()
	ink.width = 8.4 if is_crit else 6.4
	ink.default_color = Color(0.08, 0.06, 0.16, 0.86)
	ink.begin_cap_mode = Line2D.LINE_CAP_ROUND
	ink.end_cap_mode = Line2D.LINE_CAP_ROUND
	ink.joint_mode = Line2D.LINE_JOINT_ROUND
	ink.points = pts
	ink.z_index = 1
	add_child(ink)

	var outer := Line2D.new()
	outer.width = 5.6 if is_crit else 4.2
	outer.default_color = Color(0.56, 0.78, 1.0, 0.72)
	outer.begin_cap_mode = Line2D.LINE_CAP_ROUND
	outer.end_cap_mode = Line2D.LINE_CAP_ROUND
	outer.joint_mode = Line2D.LINE_JOINT_ROUND
	outer.points = pts
	outer.z_index = 2
	add_child(outer)

	var inner := Line2D.new()
	inner.width = 2.8 if is_crit else 2.0
	inner.default_color = Color(0.96, 0.98, 1.0, 0.99)
	inner.begin_cap_mode = Line2D.LINE_CAP_ROUND
	inner.end_cap_mode = Line2D.LINE_CAP_ROUND
	inner.joint_mode = Line2D.LINE_JOINT_ROUND
	inner.points = pts
	inner.z_index = 3
	add_child(inner)

	_active_bolts.append({
		"ink": ink,
		"outer": outer,
		"inner": inner,
		"ttl": 0.28 if is_crit else 0.22,
		"max_ttl": 0.28 if is_crit else 0.22,
	})


func _draw() -> void:
	for impact in _active_impacts:
		var local_pos := to_local(impact["world_pos"] as Vector2)
		var max_ttl := float(impact["max_ttl"])
		var ttl := float(impact["ttl"])
		var progress := clampf(1.0 - (ttl / max_ttl), 0.0, 1.0)
		var alpha := clampf(ttl / max_ttl, 0.0, 1.0)
		var is_crit := bool(impact["is_crit"])

		# 1. 银白色深墨描边双层月相涟漪 (10px -> 54px over 0.32s)
		var ring_radius := lerpf(10.0, 56.0 if is_crit else 42.0, progress)
		var ring_ink := Color(0.08, 0.06, 0.14, alpha * 0.74)
		var ring_col := Color(0.84, 0.92, 1.0, alpha * 0.84)
		draw_arc(local_pos, ring_radius, 0.0, TAU, 32, ring_ink, 3.6, true)
		draw_arc(local_pos, ring_radius, 0.0, TAU, 32, ring_col, 1.8, true)

		# 2. 暴击时绘制高辨识度双环月相法阵 + 4向银白十字星芒粒子
		if is_crit:
			var inner_r := ring_radius * 0.68
			draw_arc(local_pos, inner_r, progress * 2.5, progress * 2.5 + PI * 1.25, 20, ring_col, 1.6, true)
			var glint_dist := lerpf(5.0, 32.0, progress)
			var spike_len := lerpf(14.0, 6.0, progress)
			var spike_half_w := lerpf(3.4, 1.2, progress)
			var glint_col := Color(0.95, 0.98, 1.0, alpha * 0.92)
			if _diamond_scratch.size() != 4:
				_diamond_scratch.resize(4)
			for d: Vector2 in _GLINT_DIRS:
				var center: Vector2 = local_pos + d * glint_dist
				var perp: Vector2 = Vector2(-d.y, d.x)
				_diamond_scratch[0] = center + d * spike_len
				_diamond_scratch[1] = center + perp * spike_half_w
				_diamond_scratch[2] = center - d * (spike_len * 0.45)
				_diamond_scratch[3] = center - perp * spike_half_w
				draw_colored_polygon(_diamond_scratch, glint_col)


func _find_nearest_enemy(origin: Vector2, max_radius: float) -> Node2D:
	if EnemySpatialGrid == null:
		return null
	var best: Node2D = null
	var best_score := INF
	var r_sq := max_radius * max_radius
	var query_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
	var cand_count: int = EnemySpatialGrid.query_radius_into(origin, max_radius, query_buf)
	for i in range(cand_count):
		var enemy := query_buf[i]
		if not _is_valid_target_enemy(enemy):
			continue
		var d_sq := enemy.global_position.distance_squared_to(origin)
		if d_sq > r_sq:
			continue
		var bonus := 0.0
		var ec: ElementalComponent = null
		var enemy_base := enemy as BaseEnemy
		if enemy_base != null:
			ec = enemy_base.elemental_comp
		elif enemy is TestEnemy:
			ec = (enemy as TestEnemy).elemental_comp
		else:
			ec = enemy.get_node_or_null("ElementalComponent") as ElementalComponent
		if ec != null and (ec.has_aura(ElementalComponent.Element.HYDRO) or ec.has_aura(ElementalComponent.Element.ELECTRO)):
			bonus = -10000.0
		var score := d_sq + bonus
		if score < best_score:
			best_score = score
			best = enemy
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


static func _generate_midpoint_bolt(from_pos: Vector2, to_pos: Vector2, subdivisions: int, displace: float) -> PackedVector2Array:
	var pts: Array[Vector2] = [from_pos, to_pos]
	var cur_displace := displace
	for _step in range(subdivisions):
		var next_pts: Array[Vector2] = [pts[0]]
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var mid := (a + b) * 0.5
			var diff := b - a
			var dir := diff.normalized() if diff.length_squared() > 0.001 else Vector2.DOWN
			var perp := Vector2(-dir.y, dir.x)
			mid += perp * randf_range(-cur_displace, cur_displace)
			next_pts.append(mid)
			next_pts.append(b)
		pts = next_pts
		cur_displace *= 0.52
	return PackedVector2Array(pts)


static func _build_crescent_polygon(r_outer: float, r_inner: float, offset_x: float) -> PackedVector2Array:
	var x := (r_outer * r_outer - r_inner * r_inner + offset_x * offset_x) / (2.0 * offset_x)
	var y_sq := maxf(0.0, r_outer * r_outer - x * x)
	var y := sqrt(y_sq)
	var outer_start := atan2(y, x)
	var outer_end := TAU - outer_start
	var inner_start := atan2(-y, x - offset_x)
	if inner_start < 0.0:
		inner_start += TAU
	var inner_end := atan2(y, x - offset_x)

	var pts := PackedVector2Array()
	var steps := 18
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var ang := lerpf(outer_start, outer_end, t)
		pts.append(Vector2(cos(ang), sin(ang)) * r_outer)
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var ang := lerpf(inner_start, inner_end, t)
		pts.append(Vector2(offset_x, 0.0) + Vector2(cos(ang), sin(ang)) * r_inner)
	return pts
