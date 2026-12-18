extends Node
## 全局统一特效管理器：对象池化、5 类 Ring-Buffer 硬上限预算、场景切换零泄漏清理与 EventBus 自动订阅（--headless 安全）。

const MAX_DECALS: int = 24
const MAX_BURST_RINGS: int = 18
const MAX_SHARDS: int = 96
const MAX_DASH_GHOSTS: int = 16
const MAX_FRACTAL_ARCS: int = 24

const MAX_SAME_REACTION_BURSTS_PER_FRAME: int = 6
const MAX_TOTAL_REACTION_BURSTS_PER_FRAME: int = 48
const REACTION_VFX_CELL_SIZE: float = 48.0

const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const MAX_VIGNETTE_ALPHA: float = 0.35
const VfxBurstRingScript := preload("res://scenes/vfx/VfxBurstRing.gd")


class VfxDecalNode extends Node2D:
	enum Kind {
		DEATH_STAIN,
		SCORCH,
	}

	var kind: int = Kind.DEATH_STAIN
	var elapsed: float = 0.0
	var duration: float = 3.5
	var radius: float = 24.0
	var tint: Color = Color(0.08, 0.07, 0.10, 0.58)
	var outer_poly: PackedVector2Array = PackedVector2Array()
	var inner_poly: PackedVector2Array = PackedVector2Array()
	var crack_lines: Array[PackedVector2Array] = []

	func setup(p_kind: int, world_pos: Vector2, p_radius: float, p_tint: Color, p_duration: float, p_z_index: int) -> void:
		kind = p_kind
		global_position = world_pos
		radius = maxf(8.0, p_radius)
		tint = p_tint
		duration = maxf(0.1, p_duration)
		z_index = p_z_index
		elapsed = 0.0
		rotation = randf_range(0.0, TAU)
		_build_geometry()
		queue_redraw()

	func _build_geometry() -> void:
		outer_poly.clear()
		inner_poly.clear()
		crack_lines.clear()

		var pts := 8 if kind == Kind.SCORCH else 7
		for i in range(pts):
			var ang := (TAU / float(pts)) * float(i) + randf_range(-0.14, 0.14)
			var jitter := randf_range(0.76, 1.12) if kind == Kind.SCORCH else randf_range(0.72, 1.06)
			var r_out := radius * jitter
			outer_poly.append(Vector2.from_angle(ang) * r_out)
			inner_poly.append(Vector2.from_angle(ang) * (r_out * 0.56))

		if kind == Kind.SCORCH:
			var crack_count := 4
			for c in range(crack_count):
				var c_ang := (TAU / float(crack_count)) * float(c) + randf_range(-0.35, 0.35)
				var p0 := Vector2.from_angle(c_ang) * (radius * 0.22)
				var p1 := Vector2.from_angle(c_ang + randf_range(-0.2, 0.2)) * (radius * 0.62)
				var p2 := Vector2.from_angle(c_ang + randf_range(-0.25, 0.25)) * (radius * 0.96)
				crack_lines.append(PackedVector2Array([p0, p1, p2]))

	func reset_pool_state() -> void:
		elapsed = 0.0
		duration = 3.5
		position = Vector2.ZERO
		rotation = 0.0
		scale = Vector2.ONE
		outer_poly.clear()
		inner_poly.clear()
		crack_lines.clear()

	func step(dt: float) -> bool:
		elapsed += dt
		if elapsed >= duration:
			return false
		queue_redraw()
		return true

	func _draw() -> void:
		if outer_poly.size() < 3:
			return
		var t := clampf(elapsed / maxf(0.001, duration), 0.0, 1.0)
		var fade := 1.0 - pow(t, 1.45)
		var a := clampf(tint.a * fade, 0.0, 1.0)
		if a <= 0.005:
			return

		var fill_col := Color(tint.r, tint.g, tint.b, a)
		var inner_col := Color(tint.r * 0.68, tint.g * 0.68, tint.b * 0.72, clampf(a * 0.88, 0.0, 1.0))
		var ink_col := Color(0.07, 0.06, 0.09, clampf(a * 0.82, 0.0, 1.0))

		draw_colored_polygon(outer_poly, fill_col)
		var loop_pts := PackedVector2Array(outer_poly)
		loop_pts.append(outer_poly[0])
		draw_polyline(loop_pts, ink_col, 1.6)
		if inner_poly.size() >= 3:
			draw_colored_polygon(inner_poly, inner_col)

		if kind == Kind.SCORCH:
			var crack_col := Color(0.04, 0.04, 0.06, clampf(a * 0.9, 0.0, 1.0))
			for line_pts in crack_lines:
				draw_polyline(line_pts, crack_col, 1.4)


class VfxShardNode extends Node2D:
	enum Shape {
		POLYGON_SHARD,
		SPARK,
		DUST,
		CRYSTAL,
		FLAME,
	}

	var shape_kind: int = Shape.POLYGON_SHARD
	var elapsed: float = 0.0
	var duration: float = 0.38
	var vel: Vector2 = Vector2.ZERO
	var damping: float = 5.5
	var ang_vel: float = 0.0
	var shard_color: Color = Color(0.88, 0.28, 0.34, 1.0)
	var poly: PackedVector2Array = PackedVector2Array()
	var poly_loop: PackedVector2Array = PackedVector2Array()
	var inner_poly: PackedVector2Array = PackedVector2Array()

	func setup(
		p_shape: int,
		world_pos: Vector2,
		p_vel: Vector2,
		p_size: float,
		p_color: Color,
		p_duration: float,
		p_damping: float,
		p_ang_vel: float,
		p_z_index: int
	) -> void:
		shape_kind = p_shape
		global_position = world_pos
		vel = p_vel
		shard_color = p_color
		duration = maxf(0.06, p_duration)
		damping = maxf(0.0, p_damping)
		ang_vel = p_ang_vel
		z_index = p_z_index
		elapsed = 0.0
		if p_shape == Shape.SPARK:
			rotation = p_vel.angle() if p_vel.length_squared() > 0.001 else randf_range(0.0, TAU)
		elif p_shape == Shape.FLAME:
			rotation = p_vel.angle() if p_vel.length_squared() > 0.001 else (-PI * 0.5)
		else:
			rotation = randf_range(0.0, TAU)
		_build_shape(maxf(2.0, p_size))
		queue_redraw()

	func _build_shape(sz: float) -> void:
		poly.clear()
		poly_loop.clear()
		inner_poly.clear()
		match shape_kind:
			Shape.SPARK:
				poly = PackedVector2Array([
					Vector2(sz * 1.45, 0.0),
					Vector2(0.0, sz * 0.42),
					Vector2(-sz * 1.10, 0.0),
					Vector2(0.0, -sz * 0.42),
				])
			Shape.CRYSTAL:
				poly = PackedVector2Array([
					Vector2(sz * 1.38, 0.0),
					Vector2(0.0, sz * 0.62),
					Vector2(-sz * 1.18, 0.0),
					Vector2(0.0, -sz * 0.62),
				])
				inner_poly = PackedVector2Array([
					Vector2(sz * 0.78, 0.0),
					Vector2(0.0, sz * 0.28),
					Vector2(-sz * 0.65, 0.0),
					Vector2(0.0, -sz * 0.28),
				])
			Shape.FLAME:
				poly = PackedVector2Array([
					Vector2(sz * 1.42, 0.0),
					Vector2(-sz * 0.58, sz * 0.62),
					Vector2(-sz * 0.96, 0.0),
					Vector2(-sz * 0.58, -sz * 0.62),
				])
				inner_poly = PackedVector2Array([
					Vector2(sz * 0.75, 0.0),
					Vector2(-sz * 0.35, sz * 0.30),
					Vector2(-sz * 0.55, 0.0),
					Vector2(-sz * 0.35, -sz * 0.30),
				])
			Shape.DUST:
				var sides := 5
				for i in range(sides):
					var ang := (TAU / float(sides)) * float(i) + randf_range(-0.18, 0.18)
					poly.append(Vector2.from_angle(ang) * (sz * randf_range(0.75, 1.15)))
			_:
				var verts := randi_range(4, 5)
				for i in range(verts):
					var ang := (TAU / float(verts)) * float(i) + randf_range(-0.22, 0.22)
					poly.append(Vector2.from_angle(ang) * (sz * randf_range(0.68, 1.18)))
		poly_loop = PackedVector2Array(poly)
		if not poly.is_empty():
			poly_loop.append(poly[0])

	func reset_pool_state() -> void:
		elapsed = 0.0
		duration = 0.38
		vel = Vector2.ZERO
		ang_vel = 0.0
		position = Vector2.ZERO
		rotation = 0.0
		scale = Vector2.ONE
		poly.clear()
		poly_loop.clear()
		inner_poly.clear()

	func step(dt: float) -> bool:
		elapsed += dt
		if elapsed >= duration:
			return false
		position += vel * dt
		if damping > 0.0:
			vel *= exp(-damping * dt)
		rotation += ang_vel * dt
		queue_redraw()
		return true

	func _draw() -> void:
		if poly.size() < 3:
			return
		var t := clampf(elapsed / maxf(0.001, duration), 0.0, 1.0)
		var fade := 1.0 if t < 0.45 else clampf(1.0 - ((t - 0.45) / 0.55), 0.0, 1.0)
		var a := clampf(shard_color.a * fade, 0.0, 1.0)
		if a <= 0.005:
			return
		var fill := Color(shard_color.r, shard_color.g, shard_color.b, a)
		var ink := Color(0.07, 0.06, 0.09, a)
		draw_colored_polygon(poly, fill)
		if shape_kind == Shape.CRYSTAL and inner_poly.size() >= 3:
			draw_colored_polygon(inner_poly, Color(0.92, 0.98, 1.0, a * 0.85))
		elif shape_kind == Shape.FLAME and inner_poly.size() >= 3:
			draw_colored_polygon(inner_poly, Color(1.0, 0.90, 0.42, a * 0.90))
		draw_polyline(poly_loop, ink, 1.6 if (shape_kind == Shape.POLYGON_SHARD or shape_kind == Shape.CRYSTAL) else 1.4)


class VfxDashGhostNode extends Node2D:
	var elapsed: float = 0.0
	var duration: float = 0.20
	var base_alpha: float = 0.68
	var facing_angle: float = 0.0

	func setup(world_pos: Vector2, dir: Vector2, p_duration: float = 0.20, p_alpha: float = 0.68) -> void:
		global_position = world_pos
		var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
		facing_angle = d.angle()
		duration = maxf(0.06, p_duration)
		base_alpha = clampf(p_alpha, 0.1, 0.9)
		z_index = 8
		elapsed = 0.0
		queue_redraw()

	func reset_pool_state() -> void:
		elapsed = 0.0
		duration = 0.20
		base_alpha = 0.68
		facing_angle = 0.0
		position = Vector2.ZERO
		rotation = 0.0
		scale = Vector2.ONE

	func step(dt: float) -> bool:
		elapsed += dt
		if elapsed >= duration:
			return false
		queue_redraw()
		return true

	func _draw() -> void:
		var t := clampf(elapsed / maxf(0.001, duration), 0.0, 1.0)
		var a := clampf((1.0 - pow(t, 1.4)) * base_alpha, 0.0, 1.0)
		if a <= 0.005:
			return

		# 低饱和青蓝斗篷剪影 + 深墨描边（对齐 Player.gd 几何比例）
		var cloak_col := Color(0.42, 0.66, 0.84, a)
		var hood_col := Color(0.56, 0.78, 0.92, a * 0.82)
		var ink_col := Color(0.07, 0.06, 0.09, a)
		var tip_col := Color(0.68, 0.84, 0.94, a * 0.9)

		draw_circle(Vector2.ZERO, 13.0, cloak_col)
		draw_arc(Vector2(0.0, -2.5), 8.5, PI * 1.1, PI * 1.9, 12, hood_col, 2.6)
		draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 20, ink_col, 2.2)

		var tip_pts := PackedVector2Array([
			Vector2(18.0, 0.0).rotated(facing_angle),
			Vector2(12.5, 3.6).rotated(facing_angle),
			Vector2(12.5, -3.6).rotated(facing_angle),
		])
		draw_colored_polygon(tip_pts, tip_col)
		draw_polyline(PackedVector2Array([tip_pts[0], tip_pts[1], tip_pts[2], tip_pts[0]]), ink_col, 1.4)


class VfxFractalArcNode extends Node2D:
	var elapsed: float = 0.0
	var duration: float = 0.14
	var width: float = 1.8
	var arc_color: Color = Color(0.74, 0.54, 1.0, 0.96)
	var points: PackedVector2Array = PackedVector2Array()

	func setup(
		from_pos: Vector2,
		to_pos: Vector2,
		p_color: Color,
		p_duration: float = 0.14,
		p_width: float = 1.8,
		p_displace: float = 12.0,
		p_z_index: int = 8
	) -> void:
		global_position = from_pos
		arc_color = p_color
		duration = maxf(0.04, p_duration)
		width = maxf(0.8, p_width)
		z_index = p_z_index
		elapsed = 0.0

		var delta := to_pos - from_pos
		if delta.length_squared() < 1.0:
			delta = Vector2.RIGHT * 14.0
		var dir := delta.normalized()
		var perp := Vector2(-dir.y, dir.x)
		var p0 := Vector2.ZERO
		var p4 := delta
		var p2 := delta * 0.5 + perp * randf_range(-p_displace, p_displace)
		var sub_disp := p_displace * 0.55
		var p1 := (p0 + p2) * 0.5 + perp * randf_range(-sub_disp, sub_disp)
		var p3 := (p2 + p4) * 0.5 + perp * randf_range(-sub_disp, sub_disp)
		points = PackedVector2Array([p0, p1, p2, p3, p4])
		queue_redraw()

	func reset_pool_state() -> void:
		elapsed = 0.0
		duration = 0.14
		width = 1.8
		z_index = 8
		position = Vector2.ZERO
		rotation = 0.0
		scale = Vector2.ONE
		points.clear()

	func step(dt: float) -> bool:
		elapsed += dt
		if elapsed >= duration:
			return false
		queue_redraw()
		return true

	func _draw() -> void:
		if points.size() < 2:
			return
		var t := clampf(elapsed / maxf(0.001, duration), 0.0, 1.0)
		var alpha := clampf((1.0 - pow(t, 1.45)) * arc_color.a, 0.0, 1.0)
		if alpha <= 0.005:
			return

		var ink := Color(0.07, 0.06, 0.09, alpha * 0.78)
		var sheath := Color(arc_color.r, arc_color.g, arc_color.b, alpha)
		var core := Color(
			minf(1.0, arc_color.r + 0.36),
			minf(1.0, arc_color.g + 0.36),
			minf(1.0, arc_color.b + 0.36),
			alpha * 0.94
		)
		draw_polyline(points, ink, width + 2.2, true)
		draw_polyline(points, sheath, width + 0.6, true)
		draw_polyline(points, core, maxf(0.9, width * 0.52), true)


var _idle_pool: Node2D = null
var _world_layer: Node2D = null
var _world_layer_scene: Node = null

var _idle_decals: Array[VfxDecalNode] = []
var _idle_burst_rings: Array[Node2D] = []
var _idle_shards: Array[VfxShardNode] = []
var _idle_dash_ghosts: Array[VfxDashGhostNode] = []
var _idle_fractal_arcs: Array[VfxFractalArcNode] = []

var _active_decals: Array[VfxDecalNode] = []
var _active_burst_rings: Array[Node2D] = []
var _active_shards: Array[VfxShardNode] = []
var _active_dash_ghosts: Array[VfxDashGhostNode] = []
var _active_fractal_arcs: Array[VfxFractalArcNode] = []

var _internal_fractal_arcs: int = 0
var _external_fractal_counts: Dictionary = {}

var _peak_fx: int = 0
var _peak_decals: int = 0
var _peak_burst_rings: int = 0
var _peak_shards: int = 0
var _peak_dash_ghosts: int = 0
var _peak_fractal_arcs: int = 0

var _cached_noise_tex_a: NoiseTexture2D = null
var _cached_noise_tex_b: NoiseTexture2D = null
var _cached_hazard_zone_shader: Shader = null
var _cached_radial_glow_tex: ImageTexture = null
var _cached_additive_material: CanvasItemMaterial = null

var _vignette_layer: CanvasLayer = null
var _vignette_rect: TextureRect = null
var _vignette_texture: ImageTexture = null
var _vignette_elapsed: float = 0.0
var _vignette_duration: float = 0.0
var _vignette_intensity: float = 0.0

var _reaction_frame_id: int = -1
var _reaction_frame_counts: Dictionary = {}
var _reaction_frame_cells: Dictionary = {}
var _reaction_frame_total: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_idle_pool()
	_setup_vignette_overlay()
	_prewarm_caches()
	_connect_signals()


func _prewarm_caches() -> void:
	get_shared_noise_texture(0)
	get_shared_noise_texture(1)
	get_hazard_zone_shader()
	get_radial_glow_texture()
	get_additive_material()


func _process(delta: float) -> void:
	var paused_or_non_playing := false
	if GameManager != null:
		if GameManager.current_state != GameManager.GameState.PLAYING or GameManager.is_paused:
			paused_or_non_playing = true

	if paused_or_non_playing:
		return

	_step_vignette(delta)
	_step_active_decals(delta)
	_step_active_burst_rings(delta)
	_step_active_shards(delta)
	_step_active_dash_ghosts(delta)
	_step_active_fractal_arcs(delta)


func _setup_idle_pool() -> void:
	if _idle_pool != null and is_instance_valid(_idle_pool):
		return
	_idle_pool = Node2D.new()
	_idle_pool.name = "VFXIdlePool"
	_idle_pool.visible = false
	_idle_pool.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_idle_pool)


func _setup_vignette_overlay() -> void:
	if _vignette_layer != null and is_instance_valid(_vignette_layer):
		return
	_vignette_texture = _build_vignette_texture(128)

	_vignette_layer = CanvasLayer.new()
	_vignette_layer.name = "VFXVignetteLayer"
	_vignette_layer.layer = 5
	_vignette_layer.visible = false
	_vignette_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_vignette_layer)

	_vignette_rect = TextureRect.new()
	_vignette_rect.name = "VignetteRect"
	_vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_rect.focus_mode = Control.FOCUS_NONE
	_vignette_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette_rect.texture = _vignette_texture
	_vignette_layer.add_child(_vignette_rect)


static func _build_vignette_texture(size_px: int) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var half := float(size_px - 1) * 0.5
	for y in range(size_px):
		var dy := (float(y) - half) / half
		for x in range(size_px):
			var dx := (float(x) - half) / half
			var r := sqrt(dx * dx + dy * dy) / 1.41421356
			var edge := clampf((r - 0.38) / 0.62, 0.0, 1.0)
			var alpha := edge * edge
			img.set_pixel(x, y, Color(0.04, 0.03, 0.07, alpha))
	return ImageTexture.create_from_image(img)


func _connect_signals() -> void:
	if EventBus == null:
		return
	if not EventBus.player_dashed.is_connected(_on_player_dashed):
		EventBus.player_dashed.connect(_on_player_dashed)
	if not EventBus.shield_broken.is_connected(_on_shield_broken):
		EventBus.shield_broken.connect(_on_shield_broken)
	if not EventBus.rope_cut.is_connected(_on_rope_cut):
		EventBus.rope_cut.connect(_on_rope_cut)
	if not EventBus.reaction_triggered.is_connected(_on_reaction_triggered):
		EventBus.reaction_triggered.connect(_on_reaction_triggered)
	if not EventBus.room_loaded.is_connected(_on_room_loaded):
		EventBus.room_loaded.connect(_on_room_loaded)
	if not EventBus.game_state_changed.is_connected(_on_game_state_changed):
		EventBus.game_state_changed.connect(_on_game_state_changed)


func _ensure_world_layer() -> Node2D:
	var tree := get_tree()
	if tree == null:
		return null
	var scene := tree.current_scene
	if scene == null or not is_instance_valid(scene) or scene.is_queued_for_deletion():
		return null

	if _world_layer != null:
		if not is_instance_valid(_world_layer) or _world_layer.is_queued_for_deletion() or _world_layer.get_parent() != scene or _world_layer_scene != scene:
			clear_all_active()
		else:
			return _world_layer

	var layer := Node2D.new()
	layer.name = "VFXWorldLayer"
	layer.z_index = 0
	layer.z_as_relative = true
	scene.add_child(layer)
	layer.tree_exiting.connect(_on_world_layer_tree_exiting.bind(layer))
	_world_layer = layer
	_world_layer_scene = scene
	return _world_layer


func _on_world_layer_tree_exiting(exiting_layer: Node2D) -> void:
	if exiting_layer != _world_layer:
		return
	# 场景直接 queue_free() 销毁时，不调用非法 remove_child，安全重置状态与引用
	_active_decals.clear()
	_active_burst_rings.clear()
	_active_shards.clear()
	_active_dash_ghosts.clear()
	_active_fractal_arcs.clear()
	_internal_fractal_arcs = 0
	_external_fractal_counts.clear()
	_reaction_frame_id = -1
	_reaction_frame_counts.clear()
	_reaction_frame_cells.clear()
	_reaction_frame_total = 0
	reset_debug_peaks()
	_world_layer = null
	_world_layer_scene = null
	_vignette_elapsed = 0.0
	_vignette_duration = 0.0
	if _vignette_layer != null and is_instance_valid(_vignette_layer):
		_vignette_layer.visible = false


# ------------------------------------------------------------------------------
# 全局缓存资源 API（SPEC §3.1.1）
# ------------------------------------------------------------------------------

func get_shared_noise_texture(variant: int = 0) -> NoiseTexture2D:
	if variant == 0:
		if _cached_noise_tex_a == null:
			var noise_a := FastNoiseLite.new()
			noise_a.noise_type = FastNoiseLite.TYPE_SIMPLEX
			noise_a.frequency = 0.035
			noise_a.fractal_octaves = 3
			noise_a.seed = 313

			var tex_a := NoiseTexture2D.new()
			tex_a.width = 128
			tex_a.height = 128
			tex_a.seamless = true
			tex_a.noise = noise_a
			_cached_noise_tex_a = tex_a
		return _cached_noise_tex_a

	if _cached_noise_tex_b == null:
		var noise_b := FastNoiseLite.new()
		noise_b.noise_type = FastNoiseLite.TYPE_SIMPLEX
		noise_b.frequency = 0.052
		noise_b.fractal_octaves = 3
		noise_b.seed = 619

		var tex_b := NoiseTexture2D.new()
		tex_b.width = 128
		tex_b.height = 128
		tex_b.seamless = true
		tex_b.noise = noise_b
		_cached_noise_tex_b = tex_b
	return _cached_noise_tex_b


func get_hazard_zone_shader() -> Shader:
	if _cached_hazard_zone_shader == null:
		var path := "res://shaders/hazard_zone.gdshader"
		if ResourceLoader.exists(path):
			_cached_hazard_zone_shader = ResourceLoader.load(path) as Shader
	return _cached_hazard_zone_shader


func get_radial_glow_texture() -> ImageTexture:
	if _cached_radial_glow_tex == null:
		var size_px := 64
		var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
		var center := 31.5
		for y in range(size_px):
			var dy := float(y) - center
			for x in range(size_px):
				var dx := float(x) - center
				var r := sqrt(dx * dx + dy * dy) / center
				var falloff := pow(clampf(1.0 - r, 0.0, 1.0), 2.2)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, falloff))
		_cached_radial_glow_tex = ImageTexture.create_from_image(img)
	return _cached_radial_glow_tex


func get_additive_material() -> CanvasItemMaterial:
	if _cached_additive_material == null:
		_cached_additive_material = CanvasItemMaterial.new()
		_cached_additive_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _cached_additive_material


func create_soft_glow_sprite(color: Color, target_diameter_px: float = 64.0, alpha: float = 0.24) -> Sprite2D:
	var spr := Sprite2D.new()
	spr.texture = get_radial_glow_texture()
	spr.material = get_additive_material()
	spr.scale = Vector2.ONE * (target_diameter_px / 64.0)
	spr.modulate = Color(color.r, color.g, color.b, clampf(alpha, 0.0, 0.30))
	return spr


# ------------------------------------------------------------------------------
# 公开 API（SPEC §4.2 & §3.1.2）
# ------------------------------------------------------------------------------

func spawn_shard(
	world_pos: Vector2,
	vel: Vector2,
	size: float,
	color: Color,
	duration: float = 0.32,
	shape_kind: int = VfxShardNode.Shape.POLYGON_SHARD,
	damping: float = 6.0,
	ang_vel: float = 0.0,
	z_layer: int = 8
) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return
	var shard := _acquire_shard(world)
	if shard != null:
		shard.setup(shape_kind, world_pos, vel, size, color, duration, damping, ang_vel, z_layer)


func spawn_fractal_arc(
	from_pos: Vector2,
	to_pos: Vector2,
	color: Color,
	duration: float = 0.14,
	width: float = 1.8,
	displace: float = 12.0,
	z_layer: int = 8
) -> void:
	if not can_spawn_fractal_arc():
		return
	var world := _ensure_world_layer()
	if world == null:
		return
	var arc := _acquire_fractal_arc(world)
	if arc != null:
		arc.setup(from_pos, to_pos, color, duration, width, displace, z_layer)
	_internal_fractal_arcs = _active_fractal_arcs.size()


func spawn_reaction_burst(world_pos: Vector2, reaction_id: String, color: Color, _target: Node = null) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return

	match reaction_id:
		"overload", "pylon_pyro_normal", "pylon_pyro_ult", "nuclear_overload", "vaporize_overload":
			var is_ult := (reaction_id == "pylon_pyro_ult" or reaction_id == "nuclear_overload")
			var is_vap_over := (reaction_id == "vaporize_overload")
			var fill_col := Color(1.0, 0.56, 0.24, 0.94) if is_vap_over else Color(1.0, 0.44, 0.16, 0.94)
			var core_col := Color(1.0, 0.88, 0.36, 0.98)
			var star_pts := 10 if is_ult else (9 if is_vap_over else 8)
			var end_r := 68.0 if is_ult else (52.0 if is_vap_over else 46.0)
			var dur := 0.38 if is_ult else 0.30

			var burst := _acquire_burst_ring(world)
			if burst != null:
				burst.call("setup_star_burst", world_pos, 14.0, end_r, fill_col, core_col, star_pts, dur, 8)

			var smoke_col := Color(0.95, 0.40, 0.20, 0.78) if not is_vap_over else Color(0.96, 0.74, 0.56, 0.78)
			spawn_burst_ring(world_pos, 12.0, end_r * 1.15, smoke_col, dur + 0.04, 1.0, 7, false)

			var spark_count := 6 if is_ult else 4
			for i in range(spark_count):
				var ang := (TAU / float(spark_count)) * float(i) + randf_range(-0.3, 0.3)
				var col_s := Color(1.0, 0.76, 0.28, 0.96) if (i % 2 == 0) else Color(1.0, 0.42, 0.18, 0.95)
				spawn_shard(
					world_pos + Vector2.from_angle(ang) * 8.0,
					Vector2.from_angle(ang) * randf_range(135.0, 230.0 if is_ult else 195.0),
					randf_range(4.2, 6.2),
					col_s,
					randf_range(0.24, 0.34),
					VfxShardNode.Shape.SPARK,
					6.2,
					0.0,
					8
				)

			if is_ult:
				spawn_scorch_decal(world_pos, 48.0, Color(0.10, 0.08, 0.10, 0.72), 4.0)

		"superconduct", "freeze", "shatter", "permafrost_shatter", "pylon_cryo_normal", "pylon_cryo_ult":
			var is_ult_ice := (reaction_id == "pylon_cryo_ult" or reaction_id == "permafrost_shatter")
			var ice_col := Color(0.70, 0.86, 1.0, 0.95) if reaction_id == "superconduct" else Color(0.56, 0.90, 1.0, 0.95)
			var end_r_ice := 62.0 if is_ult_ice else 44.0
			var dur_ice := 0.36 if is_ult_ice else 0.30

			var hex_ring := _acquire_burst_ring(world)
			if hex_ring != null:
				hex_ring.call("setup_ice_hex", world_pos, 12.0, end_r_ice, ice_col, dur_ice, 8)

			var spd_mult := 1.28 if (reaction_id == "shatter" or reaction_id == "permafrost_shatter" or is_ult_ice) else 1.0
			for i in range(6):
				var ang := (TAU / 6.0) * float(i) + randf_range(-0.22, 0.22)
				var c_col := ice_col if (i % 2 == 0) else Color(0.88, 0.96, 1.0, 0.96)
				if reaction_id == "superconduct" and i % 3 == 0:
					c_col = Color(0.74, 0.64, 1.0, 0.94)
				spawn_shard(
					world_pos + Vector2.from_angle(ang) * 8.0,
					Vector2.from_angle(ang) * randf_range(120.0, 190.0) * spd_mult,
					randf_range(4.5, 6.8),
					c_col,
					randf_range(0.28, 0.40),
					VfxShardNode.Shape.CRYSTAL,
					5.5,
					randf_range(-9.0, 9.0),
					8
				)

		"electro_charged":
			var arc_count := randi_range(2, 3)
			var ec_col := Color(0.74, 0.52, 1.0, 0.96)
			for i in range(arc_count):
				var a0 := randf_range(0.0, TAU)
				var a1 := a0 + randf_range(PI * 0.45, PI * 1.25)
				var p0 := world_pos + Vector2.from_angle(a0) * randf_range(10.0, 22.0)
				var p1 := world_pos + Vector2.from_angle(a1) * randf_range(18.0, 36.0)
				spawn_fractal_arc(p0, p1, ec_col, 0.16, 2.0, 9.0, 8)

		"vaporize", "pylon_hydro_normal", "pylon_hydro_ult":
			var is_hydro_ult := (reaction_id == "pylon_hydro_ult")
			var prim_v := Color(1.0, 0.62, 0.32, 0.90) if reaction_id == "vaporize" else Color(0.42, 0.82, 1.0, 0.92)
			var sec_v := Color(0.45, 0.82, 1.0, 0.90) if reaction_id == "vaporize" else Color(0.84, 0.96, 1.0, 0.92)
			var end_r_v := 54.0 if is_hydro_ult else 40.0
			var dur_v := 0.40 if is_hydro_ult else 0.34

			var vap_ring := _acquire_burst_ring(world)
			if vap_ring != null:
				vap_ring.call("setup_vapor_rings", world_pos, 10.0, end_r_v, prim_v, sec_v, dur_v, 8)

			if is_hydro_ult:
				for i in range(2):
					var ang := randf_range(0.0, TAU)
					spawn_shard(
						world_pos,
						Vector2.from_angle(ang) * randf_range(110.0, 165.0),
						4.8,
						Color(0.75, 0.92, 1.0, 0.95),
						0.26,
						VfxShardNode.Shape.SPARK,
						6.0,
						0.0,
						8
					)

		"melt", "thermal_melt_burst":
			var is_melt_burst := (reaction_id == "thermal_melt_burst")
			var end_r_m := 74.0 if is_melt_burst else 46.0
			var dur_m := 0.36 if is_melt_burst else 0.28

			var melt_ring := _acquire_burst_ring(world)
			if melt_ring != null:
				melt_ring.call("setup_melt_slash", world_pos, 14.0, end_r_m, Color(1.0, 0.38, 0.22, 0.96), Color(1.0, 0.88, 0.42, 0.98), dur_m, 8)

			var melt_sparks := 4 if is_melt_burst else 2
			for i in range(melt_sparks):
				var ang := (TAU / float(melt_sparks)) * float(i) + randf_range(-0.25, 0.25)
				spawn_shard(
					world_pos + Vector2.from_angle(ang) * 10.0,
					Vector2.from_angle(ang) * randf_range(140.0, 220.0),
					randf_range(4.4, 6.2),
					Color(1.0, 0.82, 0.34, 0.96),
					0.30,
					VfxShardNode.Shape.SPARK,
					5.8,
					0.0,
					8
				)

		"swirl", "pylon_anemo_normal", "pylon_anemo_ult":
			var is_anemo_ult := (reaction_id == "pylon_anemo_ult")
			var swirl_col := color if color.a > 0.05 else Color(0.42, 0.94, 0.78, 0.95)
			swirl_col.a = clampf(maxf(swirl_col.a, 0.90), 0.0, 1.0)
			var end_r_s := 66.0 if is_anemo_ult else 46.0
			var dur_s := 0.38 if is_anemo_ult else 0.32

			var swirl_ring := _acquire_burst_ring(world)
			if swirl_ring != null:
				swirl_ring.call("setup_swirl_blades", world_pos, 14.0, end_r_s, swirl_col, dur_s, 8)

			for i in range(3):
				var ang := (TAU / 3.0) * float(i) + randf_range(-0.3, 0.3)
				spawn_shard(
					world_pos + Vector2.from_angle(ang) * 12.0,
					Vector2.from_angle(ang + 0.55) * randf_range(115.0, 175.0),
					randf_range(3.8, 5.2),
					swirl_col,
					0.30,
					VfxShardNode.Shape.DUST,
					5.5,
					randf_range(-8.0, 8.0),
					8
				)

		"aggravate":
			var agg_col := Color(0.45, 0.96, 0.56, 0.96)
			var vein_ring := _acquire_burst_ring(world)
			if vein_ring != null:
				vein_ring.call("setup_leaf_vein", world_pos, 40.0, agg_col, 0.28, 8)

			var a_dir := Vector2.from_angle(randf_range(0.0, TAU))
			spawn_fractal_arc(world_pos - a_dir * 16.0, world_pos + a_dir * 22.0, Color(0.62, 1.0, 0.64, 0.94), 0.14, 1.8, 8.0, 8)

		"burning":
			var flame_count := 3
			for i in range(flame_count):
				var off_x := (float(i) - 1.0) * 9.0 + randf_range(-3.0, 3.0)
				var up_vel := Vector2(randf_range(-24.0, 24.0), -randf_range(58.0, 96.0))
				var f_col := Color(1.0, 0.46, 0.16, 0.95) if (i % 2 == 0) else Color(1.0, 0.68, 0.22, 0.95)
				spawn_shard(
					world_pos + Vector2(off_x, randf_range(-4.0, 6.0)),
					up_vel,
					randf_range(4.2, 6.0),
					f_col,
					randf_range(0.28, 0.38),
					VfxShardNode.Shape.FLAME,
					3.8,
					0.0,
					8
				)

		"bloom", "hyperbloom", "pylon_dendro_normal", "pylon_dendro_ult", "rime_spore_array":
			var is_dendro_ult := (reaction_id == "pylon_dendro_ult")
			var is_hyper := (reaction_id == "hyperbloom")
			var is_rime := (reaction_id == "rime_spore_array")

			var prim_b := Color(0.42, 0.92, 0.48, 0.95)
			var sec_b := Color(0.76, 0.98, 0.52, 0.95)
			if is_hyper:
				prim_b = color if color.a > 0.05 else Color(0.38, 0.95, 0.56, 0.96)
				prim_b.a = clampf(maxf(prim_b.a, 0.92), 0.0, 1.0)
				sec_b = Color(0.76, 0.52, 1.0, 0.95)
			elif is_rime:
				prim_b = Color(0.54, 0.90, 1.0, 0.95)
				sec_b = Color(0.56, 0.96, 0.52, 0.95)

			var end_r_b := 58.0 if is_dendro_ult else 42.0
			var dur_b := 0.36 if is_dendro_ult else 0.32
			var bloom_ring := _acquire_burst_ring(world)
			if bloom_ring != null:
				bloom_ring.call("setup_bloom_petals", world_pos, 10.0, end_r_b, prim_b, sec_b, dur_b, 8)

			for i in range(4):
				var ang := (TAU / 4.0) * float(i) + randf_range(-0.32, 0.32)
				var sp_col := prim_b if (i % 2 == 0) else sec_b
				spawn_shard(
					world_pos + Vector2.from_angle(ang) * 6.0,
					Vector2.from_angle(ang) * randf_range(85.0, 145.0),
					randf_range(3.6, 5.2),
					sp_col,
					randf_range(0.28, 0.38),
					VfxShardNode.Shape.DUST,
					5.5,
					randf_range(-6.0, 6.0),
					8
				)

			if is_hyper:
				for i in range(2):
					var ang := randf_range(0.0, TAU)
					spawn_shard(
						world_pos,
						Vector2.from_angle(ang) * randf_range(150.0, 215.0),
						4.8,
						Color(0.78, 0.50, 1.0, 0.96),
						0.26,
						VfxShardNode.Shape.SPARK,
						6.5,
						0.0,
						8
					)

		_:
			var fallback_col := color if color.a > 0.05 else Color(0.78, 0.90, 1.0, 0.92)
			spawn_burst_ring(world_pos, 10.0, 42.0, fallback_col, 0.28, 1.0, 8, false)


# ------------------------------------------------------------------------------
# 公开 API（SPEC §4.2）
# ------------------------------------------------------------------------------

func spawn_enemy_death(world_pos: Vector2, body_color: Color, hit_radius: float, is_boss: bool = false) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return

	var eff_r := clampf(hit_radius, 10.0, 80.0)

	# 1. 地面暗斑贴花（z = -8, 3.5s 平滑淡出）
	var decal := _acquire_decal(world)
	if decal != null:
		var stain_r := clampf(eff_r * (1.55 if is_boss else 1.25), 16.0, 72.0)
		decal.setup(VfxDecalNode.Kind.DEATH_STAIN, world_pos, stain_r, Color(0.08, 0.07, 0.10, 0.60), 3.5, -8)

	# 2. 扩散烟环（z = 7）
	var smoke_col := Color(
		lerpf(body_color.r, 0.88, 0.36),
		lerpf(body_color.g, 0.85, 0.36),
		lerpf(body_color.b, 0.90, 0.36),
		0.82
	)
	var ring := _acquire_burst_ring(world)
	if ring != null:
		ring.setup_ring(
			world_pos,
			eff_r * 0.55,
			eff_r * (2.45 if is_boss else 1.95),
			smoke_col,
			0.34 if is_boss else 0.26,
			1.0,
			7,
			is_boss
		)

	# 3. 5~8 块带深墨描边的多边形碎片（带速度阻尼与旋转, z = 7）
	var shard_count := 8 if is_boss else randi_range(5, 8)
	var base_angle := randf_range(0.0, TAU)
	var shard_fill := Color(body_color.r, body_color.g, body_color.b, 0.96)
	for i in range(shard_count):
		var shard := _acquire_shard(world)
		if shard == null:
			continue
		var ang := base_angle + (TAU / float(shard_count)) * float(i) + randf_range(-0.28, 0.28)
		var spd := randf_range(135.0, 245.0) * (1.28 if is_boss else 1.0)
		var sz := clampf(eff_r * randf_range(0.24, 0.40), 4.0, 14.0)
		shard.setup(
			VfxShardNode.Shape.POLYGON_SHARD,
			world_pos + Vector2.from_angle(ang) * (eff_r * 0.25),
			Vector2.from_angle(ang) * spd,
			sz,
			shard_fill,
			randf_range(0.30, 0.46),
			5.8,
			randf_range(-10.5, 10.5),
			7
		)


func spawn_summon_ring(
	world_pos: Vector2,
	radius: float = 34.0,
	color: Color = Color(0.86, 0.54, 0.94, 0.92),
	duration: float = 0.32
) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return
	var ring := _acquire_burst_ring(world)
	if ring != null:
		ring.setup_summon(world_pos, radius, color, duration, 7)


func spawn_burst_ring(
	world_pos: Vector2,
	start_radius: float,
	end_radius: float,
	color: Color,
	duration: float = 0.28,
	scale_y: float = 1.0,
	z_layer: int = 7,
	with_starburst: bool = false
) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return
	var ring := _acquire_burst_ring(world)
	if ring != null:
		ring.setup_ring(world_pos, start_radius, end_radius, color, duration, scale_y, z_layer, with_starburst)


func spawn_scorch_decal(
	world_pos: Vector2,
	radius: float = 36.0,
	tint: Color = Color(0.10, 0.09, 0.12, 0.72),
	duration: float = 4.5
) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return
	var decal := _acquire_decal(world)
	if decal != null:
		decal.setup(VfxDecalNode.Kind.SCORCH, world_pos, radius, tint, duration, -7)


func spawn_screen_vignette_pulse(duration: float = 0.08, intensity: float = 0.22) -> void:
	if _vignette_layer == null or not is_instance_valid(_vignette_layer):
		_setup_vignette_overlay()
	if _vignette_layer == null or _vignette_rect == null:
		return
	_vignette_duration = maxf(0.01, duration)
	_vignette_elapsed = 0.0
	_vignette_intensity = clampf(intensity, 0.0, MAX_VIGNETTE_ALPHA)
	_vignette_rect.modulate = Color(1.0, 1.0, 1.0, _vignette_intensity)
	_vignette_layer.visible = _vignette_intensity > 0.001


func can_spawn_fractal_arc() -> bool:
	return get_active_fractal_arc_count() < MAX_FRACTAL_ARCS


func set_external_fractal_arc_count(source_id: String, count: int) -> void:
	if source_id.is_empty():
		return
	if count <= 0:
		_external_fractal_counts.erase(source_id)
	else:
		_external_fractal_counts[source_id] = count
	_update_debug_peaks()


func get_active_fractal_arc_count() -> int:
	var total := _internal_fractal_arcs
	for k in _external_fractal_counts.keys():
		total += maxi(0, int(_external_fractal_counts[k]))
	return total


func get_active_fx_count() -> int:
	return _active_decals.size() + _active_burst_rings.size() + _active_shards.size() + _active_dash_ghosts.size() + get_active_fractal_arc_count()


func reset_debug_peaks() -> void:
	_peak_fx = 0
	_peak_decals = 0
	_peak_burst_rings = 0
	_peak_shards = 0
	_peak_dash_ghosts = 0
	_peak_fractal_arcs = 0


func _update_debug_peaks() -> void:
	var cur_decals := _active_decals.size()
	var cur_rings := _active_burst_rings.size()
	var cur_shards := _active_shards.size()
	var cur_ghosts := _active_dash_ghosts.size()
	var cur_arcs := get_active_fractal_arc_count()
	var cur_fx := cur_decals + cur_rings + cur_shards + cur_ghosts + cur_arcs
	_peak_decals = maxi(_peak_decals, cur_decals)
	_peak_burst_rings = maxi(_peak_burst_rings, cur_rings)
	_peak_shards = maxi(_peak_shards, cur_shards)
	_peak_dash_ghosts = maxi(_peak_dash_ghosts, cur_ghosts)
	_peak_fractal_arcs = maxi(_peak_fractal_arcs, cur_arcs)
	_peak_fx = maxi(_peak_fx, cur_fx)


func clear_all_active() -> void:
	_recycle_active_list(_active_decals, _idle_decals)
	_recycle_active_list(_active_burst_rings, _idle_burst_rings)
	_recycle_active_list(_active_shards, _idle_shards)
	_recycle_active_list(_active_dash_ghosts, _idle_dash_ghosts)
	_recycle_active_list(_active_fractal_arcs, _idle_fractal_arcs)

	_internal_fractal_arcs = 0
	_external_fractal_counts.clear()
	_reaction_frame_id = -1
	_reaction_frame_counts.clear()
	_reaction_frame_cells.clear()
	_reaction_frame_total = 0
	reset_debug_peaks()

	_vignette_elapsed = 0.0
	_vignette_duration = 0.0
	_vignette_intensity = 0.0
	if _vignette_layer != null and is_instance_valid(_vignette_layer):
		_vignette_layer.visible = false

	if _world_layer != null:
		var old_layer := _world_layer
		_world_layer = null
		_world_layer_scene = null
		if is_instance_valid(old_layer) and not old_layer.is_queued_for_deletion():
			for ch in old_layer.get_children():
				old_layer.remove_child(ch)
				if is_instance_valid(ch) and not ch.is_queued_for_deletion():
					ch.queue_free()
			old_layer.queue_free()


func get_debug_stats() -> Dictionary:
	_update_debug_peaks()
	var layer_valid := _world_layer != null and is_instance_valid(_world_layer) and not _world_layer.is_queued_for_deletion()
	var layer_children := _world_layer.get_child_count() if layer_valid else 0
	return {
		"active_decals": _active_decals.size(),
		"active_burst_rings": _active_burst_rings.size(),
		"active_shards": _active_shards.size(),
		"active_dash_ghosts": _active_dash_ghosts.size(),
		"active_fractal_arcs": get_active_fractal_arc_count(),
		"active_fx": get_active_fx_count(),
		"peak_fx": _peak_fx,
		"peak_decals": _peak_decals,
		"peak_burst_rings": _peak_burst_rings,
		"peak_shards": _peak_shards,
		"peak_dash_ghosts": _peak_dash_ghosts,
		"peak_fractal_arcs": _peak_fractal_arcs,
		"world_layer_valid": layer_valid,
		"world_layer_children": layer_children,
	}


# ------------------------------------------------------------------------------
# EventBus 信号响应
# ------------------------------------------------------------------------------

func _on_player_dashed(world_pos: Vector2, dir: Vector2) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return

	var dash_dir := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var offsets := [0.0, 26.0, 52.0, 78.0]
	for i in range(offsets.size()):
		var ghost := _acquire_dash_ghost(world)
		if ghost != null:
			var g_pos := world_pos + dash_dir * float(offsets[i])
			var g_dur := 0.18 + float(i) * 0.013
			var g_alpha := 0.72 - float(i) * 0.10
			ghost.setup(g_pos, dash_dir, g_dur, g_alpha)

	# 脚底微尘与电火花（z = 8）
	for i in range(3):
		var dust := _acquire_shard(world)
		if dust != null:
			var spread := (-dash_dir).rotated(randf_range(-0.65, 0.65))
			dust.setup(
				VfxShardNode.Shape.DUST,
				world_pos + Vector2(0.0, 9.0) + Vector2(randf_range(-6.0, 6.0), randf_range(-3.0, 3.0)),
				spread * randf_range(45.0, 95.0),
				randf_range(3.5, 5.5),
				Color(0.60, 0.58, 0.62, 0.84),
				randf_range(0.24, 0.34),
				6.5,
				randf_range(-5.0, 5.0),
				8
			)

	for i in range(3):
		var spark := _acquire_shard(world)
		if spark != null:
			var spread := (-dash_dir).rotated(randf_range(-0.85, 0.85))
			spark.setup(
				VfxShardNode.Shape.SPARK,
				world_pos + dash_dir * randf_range(0.0, 36.0),
				spread * randf_range(95.0, 175.0),
				randf_range(3.5, 5.2),
				Color(0.60, 0.90, 1.0, 0.95),
				randf_range(0.18, 0.26),
				7.0,
				0.0,
				8
			)


func _on_shield_broken(world_pos: Vector2, enemy_node: Node, source_tag: String) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return

	var radius := 24.0
	if enemy_node != null and is_instance_valid(enemy_node):
		if enemy_node.has_method("get_hit_radius"):
			radius = clampf(float(enemy_node.call("get_hit_radius")), 12.0, 96.0)
		elif "hit_radius" in enemy_node:
			radius = clampf(float(enemy_node.get("hit_radius")), 12.0, 96.0)

	var hex_col := Color(0.62, 0.90, 1.0, 0.95) if source_tag == "boss_elemental_shield" else Color(0.94, 0.76, 0.34, 0.95)
	var ring := _acquire_burst_ring(world)
	if ring != null:
		ring.setup_shield_hex(world_pos, radius, hex_col, 0.30, 9)

	# 6 块护盾晶格碎片（z = 9）
	for i in range(6):
		var shard := _acquire_shard(world)
		if shard == null:
			continue
		var ang := (TAU / 6.0) * float(i) + randf_range(-0.18, 0.18)
		shard.setup(
			VfxShardNode.Shape.POLYGON_SHARD,
			world_pos + Vector2.from_angle(ang) * (radius * 0.75),
			Vector2.from_angle(ang) * randf_range(150.0, 230.0),
			clampf(radius * 0.28, 4.5, 11.0),
			hex_col,
			randf_range(0.28, 0.42),
			5.2,
			randf_range(-11.0, 11.0),
			9
		)


func _on_rope_cut(world_pos: Vector2, _overheat_duration: float) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return

	var ring := _acquire_burst_ring(world)
	if ring != null:
		ring.setup_rope_cut(world_pos, 0.28, 9)

	# 红紫短路爆闪火花（z = 9）
	for i in range(6):
		var spark := _acquire_shard(world)
		if spark == null:
			continue
		var ang := (TAU / 6.0) * float(i) + randf_range(-0.30, 0.30)
		var col := Color(1.0, 0.34, 0.48, 0.96) if i % 2 == 0 else Color(0.84, 0.38, 0.96, 0.94)
		spark.setup(
			VfxShardNode.Shape.SPARK,
			world_pos,
			Vector2.from_angle(ang) * randf_range(130.0, 225.0),
			randf_range(4.2, 6.2),
			col,
			randf_range(0.20, 0.30),
			6.5,
			0.0,
			9
		)


func _on_reaction_triggered(world_pos: Vector2, reaction_id: String, _display_name: String, color: Color, target: Node) -> void:
	var cur_frame: int = Engine.get_process_frames()
	if cur_frame != _reaction_frame_id:
		_reaction_frame_id = cur_frame
		_reaction_frame_counts.clear()
		_reaction_frame_cells.clear()
		_reaction_frame_total = 0

	if _reaction_frame_total >= MAX_TOTAL_REACTION_BURSTS_PER_FRAME:
		return

	var cur_count: int = int(_reaction_frame_counts.get(reaction_id, 0))
	if cur_count >= MAX_SAME_REACTION_BURSTS_PER_FRAME:
		return

	var cx: int = floori(world_pos.x / REACTION_VFX_CELL_SIZE)
	var cy: int = floori(world_pos.y / REACTION_VFX_CELL_SIZE)
	var cell_key: int = (cx & 0xFFFFFFFF) | (cy << 32)
	var cells_dict: Dictionary
	if _reaction_frame_cells.has(reaction_id):
		cells_dict = _reaction_frame_cells[reaction_id]
		if cells_dict.has(cell_key):
			return
	else:
		cells_dict = {}
		_reaction_frame_cells[reaction_id] = cells_dict

	cells_dict[cell_key] = true
	_reaction_frame_counts[reaction_id] = cur_count + 1
	_reaction_frame_total += 1

	spawn_reaction_burst(world_pos, reaction_id, color, target)


func _on_room_loaded(_room_index: int, _room_name: String, _is_boss: bool, _is_endless: bool) -> void:
	clear_all_active()


func _on_game_state_changed(new_state: int) -> void:
	var is_title := (new_state == GameManager.GameState.TITLE) if GameManager != null else (new_state == 0)
	var is_result := (new_state == GameManager.GameState.RESULT) if GameManager != null else (new_state == 4)
	if is_title or is_result:
		clear_all_active()


# ------------------------------------------------------------------------------
# 对象池 Acquire / Recycle 与 Ring-Buffer 淘汰
# ------------------------------------------------------------------------------

func _acquire_decal(world: Node2D) -> VfxDecalNode:
	if _active_decals.size() >= MAX_DECALS:
		while _active_decals.size() >= MAX_DECALS:
			var oldest: VfxDecalNode = _active_decals.pop_front()
			if oldest != null and is_instance_valid(oldest) and not oldest.is_queued_for_deletion() and oldest.get_parent() == world:
				oldest.reset_pool_state()
				_active_decals.append(oldest)
				_update_debug_peaks()
				return oldest

	var node: VfxDecalNode = null
	while not _idle_decals.is_empty():
		var cand: VfxDecalNode = _idle_decals.pop_back()
		if cand != null and is_instance_valid(cand) and not cand.is_queued_for_deletion():
			node = cand
			break

	if node == null:
		node = VfxDecalNode.new()

	_attach_to_world(node, world)
	_active_decals.append(node)
	_update_debug_peaks()
	return node


func _acquire_burst_ring(world: Node2D) -> Node2D:
	if _active_burst_rings.size() >= MAX_BURST_RINGS:
		while _active_burst_rings.size() >= MAX_BURST_RINGS:
			var oldest: Node2D = _active_burst_rings.pop_front()
			if oldest != null and is_instance_valid(oldest) and not oldest.is_queued_for_deletion() and oldest.get_parent() == world:
				oldest.call("reset_pool_state")
				_active_burst_rings.append(oldest)
				_update_debug_peaks()
				return oldest

	var node: Node2D = null
	while not _idle_burst_rings.is_empty():
		var cand: Node2D = _idle_burst_rings.pop_back()
		if cand != null and is_instance_valid(cand) and not cand.is_queued_for_deletion():
			node = cand
			break

	if node == null:
		node = VfxBurstRingScript.new()

	_attach_to_world(node, world)
	_active_burst_rings.append(node)
	_update_debug_peaks()
	return node


func _acquire_shard(world: Node2D) -> VfxShardNode:
	if _active_shards.size() >= MAX_SHARDS:
		while _active_shards.size() >= MAX_SHARDS:
			var oldest: VfxShardNode = _active_shards.pop_front()
			if oldest != null and is_instance_valid(oldest) and not oldest.is_queued_for_deletion() and oldest.get_parent() == world:
				oldest.reset_pool_state()
				_active_shards.append(oldest)
				_update_debug_peaks()
				return oldest

	var node: VfxShardNode = null
	while not _idle_shards.is_empty():
		var cand: VfxShardNode = _idle_shards.pop_back()
		if cand != null and is_instance_valid(cand) and not cand.is_queued_for_deletion():
			node = cand
			break

	if node == null:
		node = VfxShardNode.new()

	_attach_to_world(node, world)
	_active_shards.append(node)
	_update_debug_peaks()
	return node


func _acquire_dash_ghost(world: Node2D) -> VfxDashGhostNode:
	if _active_dash_ghosts.size() >= MAX_DASH_GHOSTS:
		while _active_dash_ghosts.size() >= MAX_DASH_GHOSTS:
			var oldest: VfxDashGhostNode = _active_dash_ghosts.pop_front()
			if oldest != null and is_instance_valid(oldest) and not oldest.is_queued_for_deletion() and oldest.get_parent() == world:
				oldest.reset_pool_state()
				_active_dash_ghosts.append(oldest)
				_update_debug_peaks()
				return oldest

	var node: VfxDashGhostNode = null
	while not _idle_dash_ghosts.is_empty():
		var cand: VfxDashGhostNode = _idle_dash_ghosts.pop_back()
		if cand != null and is_instance_valid(cand) and not cand.is_queued_for_deletion():
			node = cand
			break

	if node == null:
		node = VfxDashGhostNode.new()

	_attach_to_world(node, world)
	_active_dash_ghosts.append(node)
	_update_debug_peaks()
	return node


func _acquire_fractal_arc(world: Node2D) -> VfxFractalArcNode:
	var node: VfxFractalArcNode = null
	while not _idle_fractal_arcs.is_empty():
		var cand: VfxFractalArcNode = _idle_fractal_arcs.pop_back()
		if cand != null and is_instance_valid(cand) and not cand.is_queued_for_deletion():
			node = cand
			break

	if node == null:
		node = VfxFractalArcNode.new()

	_attach_to_world(node, world)
	_active_fractal_arcs.append(node)
	_internal_fractal_arcs = _active_fractal_arcs.size()
	_update_debug_peaks()
	return node


func _attach_to_world(node: Node2D, world: Node2D) -> void:
	var p := node.get_parent()
	if p != null and p != world:
		p.remove_child(node)
	if node.get_parent() != world:
		world.add_child(node)
	node.visible = true
	node.process_mode = Node.PROCESS_MODE_INHERIT


func _recycle_to_idle(node: Node2D, idle_arr: Array) -> void:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	var p := node.get_parent()
	if p != null and p != _idle_pool:
		p.remove_child(node)
	if _idle_pool != null and is_instance_valid(_idle_pool) and node.get_parent() != _idle_pool:
		_idle_pool.add_child(node)
	node.visible = false
	if node.has_method("reset_pool_state"):
		node.call("reset_pool_state")
	if not idle_arr.has(node):
		idle_arr.append(node)


func _recycle_active_list(active_arr: Array, idle_arr: Array) -> void:
	for item in active_arr:
		var node := item as Node2D
		_recycle_to_idle(node, idle_arr)
	active_arr.clear()


# ------------------------------------------------------------------------------
# 每帧步进
# ------------------------------------------------------------------------------

func _step_vignette(delta: float) -> void:
	if _vignette_layer == null or not is_instance_valid(_vignette_layer) or not _vignette_layer.visible:
		return
	var unscaled_dt := delta / maxf(Engine.time_scale, 0.02)
	_vignette_elapsed += unscaled_dt
	if _vignette_elapsed >= _vignette_duration:
		_vignette_layer.visible = false
		return
	var t := clampf(_vignette_elapsed / maxf(0.001, _vignette_duration), 0.0, 1.0)
	var cur_alpha := clampf(_vignette_intensity * (1.0 - t), 0.0, MAX_VIGNETTE_ALPHA)
	if _vignette_rect != null:
		_vignette_rect.modulate = Color(1.0, 1.0, 1.0, cur_alpha)


func _step_active_decals(dt: float) -> void:
	for i in range(_active_decals.size() - 1, -1, -1):
		var node := _active_decals[i]
		if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
			_active_decals.remove_at(i)
			continue
		if not node.step(dt):
			_active_decals.remove_at(i)
			_recycle_to_idle(node, _idle_decals)


func _step_active_burst_rings(dt: float) -> void:
	for i in range(_active_burst_rings.size() - 1, -1, -1):
		var node := _active_burst_rings[i]
		if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
			_active_burst_rings.remove_at(i)
			continue
		if not bool(node.call("step", dt)):
			_active_burst_rings.remove_at(i)
			_recycle_to_idle(node, _idle_burst_rings)


func _step_active_shards(dt: float) -> void:
	for i in range(_active_shards.size() - 1, -1, -1):
		var node := _active_shards[i]
		if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
			_active_shards.remove_at(i)
			continue
		if not node.step(dt):
			_active_shards.remove_at(i)
			_recycle_to_idle(node, _idle_shards)


func _step_active_dash_ghosts(dt: float) -> void:
	for i in range(_active_dash_ghosts.size() - 1, -1, -1):
		var node := _active_dash_ghosts[i]
		if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
			_active_dash_ghosts.remove_at(i)
			continue
		if not node.step(dt):
			_active_dash_ghosts.remove_at(i)
			_recycle_to_idle(node, _idle_dash_ghosts)


func _step_active_fractal_arcs(dt: float) -> void:
	for i in range(_active_fractal_arcs.size() - 1, -1, -1):
		var node := _active_fractal_arcs[i]
		if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
			_active_fractal_arcs.remove_at(i)
			continue
		if not node.step(dt):
			_active_fractal_arcs.remove_at(i)
			_recycle_to_idle(node, _idle_fractal_arcs)
	_internal_fractal_arcs = _active_fractal_arcs.size()
