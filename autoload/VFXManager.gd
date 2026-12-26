extends Node
## 全局统一特效管理器：对象池化、5 类 Ring-Buffer 硬上限预算、场景切换零泄漏清理与 EventBus 自动订阅（--headless 安全）。

const MAX_DECALS: int = 24
const MAX_BURST_RINGS: int = 18
const MAX_SHADER_BURSTS: int = 14
const MAX_SHARDS: int = 96
const MAX_DASH_GHOSTS: int = 16
const MAX_FRACTAL_ARCS: int = 24

const MAX_SAME_REACTION_BURSTS_PER_FRAME: int = 6
const MAX_TOTAL_REACTION_BURSTS_PER_FRAME: int = 48
const REACTION_VFX_CELL_SIZE: float = 48.0

const INK_COLOR: Color = Color(0.07, 0.06, 0.09, 1.0)
const MAX_VIGNETTE_ALPHA: float = 0.35
const MAX_LETTERBOX_RATIO: float = 0.08

const VfxDecalNode := preload("res://scenes/vfx/VfxDecalNode.gd")
const VfxShardNode := preload("res://scenes/vfx/VfxShardNode.gd")
const VfxDashGhostNode := preload("res://scenes/vfx/VfxDashGhostNode.gd")
const VfxFractalArcNode := preload("res://scenes/vfx/VfxFractalArcNode.gd")
const VfxBurstRingScript := preload("res://scenes/vfx/VfxBurstRing.gd")
const VfxShaderBurstNode := preload("res://scenes/vfx/VfxShaderBurstNode.gd")
const VfxResourceCache := preload("res://scenes/vfx/VfxResourceCache.gd")
const VfxPresets := preload("res://scenes/vfx/VfxPresets.gd")
const VfxPoolOps := preload("res://scenes/vfx/VfxPoolOps.gd")

var _idle_pool: Node2D = null
var _world_layer: Node2D = null
var _shader_layer: Node2D = null
var _world_layer_scene: Node = null

var _idle_decals: Array[VfxDecalNode] = []
var _idle_burst_rings: Array[Node2D] = []
var _idle_shader_bursts: Array[VfxShaderBurstNode] = []
var _idle_shards: Array[VfxShardNode] = []
var _idle_dash_ghosts: Array[VfxDashGhostNode] = []
var _idle_fractal_arcs: Array[VfxFractalArcNode] = []

var _active_decals: Array[VfxDecalNode] = []
var _active_burst_rings: Array[Node2D] = []
var _active_shader_bursts: Array[VfxShaderBurstNode] = []
var _active_shards: Array[VfxShardNode] = []
var _active_dash_ghosts: Array[VfxDashGhostNode] = []
var _active_fractal_arcs: Array[VfxFractalArcNode] = []

var _internal_fractal_arcs: int = 0
var _external_fractal_counts: Dictionary = {}

var _peak_fx: int = 0
var _peak_decals: int = 0
var _peak_burst_rings: int = 0
var _peak_shader_bursts: int = 0
var _peak_shards: int = 0
var _peak_dash_ghosts: int = 0
var _peak_fractal_arcs: int = 0

var _resource_cache := VfxResourceCache.new()

var _vignette_layer: CanvasLayer = null
var _vignette_rect: TextureRect = null
var _vignette_texture: ImageTexture = null
var _vignette_elapsed: float = 0.0
var _vignette_duration: float = 0.0
var _vignette_intensity: float = 0.0

var _post_fx_layer: CanvasLayer = null
var _post_fx_rect: ColorRect = null
var _post_fx_mat: ShaderMaterial = null
var _post_fx_impact_uv: Vector2 = Vector2(0.5, 0.5)
var _post_fx_accent: Color = Color(1.0, 0.72, 0.28, 1.0)
var _post_fx_aberr_elapsed: float = 0.0
var _post_fx_aberr_dur: float = 0.0
var _post_fx_aberr_peak: float = 0.0
var _post_fx_wave_elapsed: float = 0.0
var _post_fx_wave_dur: float = 0.0
var _post_fx_wave_peak: float = 0.0
var _post_fx_frame_elapsed: float = 0.0
var _post_fx_frame_dur: float = 0.0
var _post_fx_frame_peak: float = 0.0
var _post_fx_vig_elapsed: float = 0.0
var _post_fx_vig_dur: float = 0.0
var _post_fx_vig_peak: float = 0.0
var _post_fx_closeup_active: bool = false
var _post_fx_closeup_elapsed: float = 0.0
var _post_fx_closeup_dur: float = 0.0
var _post_fx_closeup_world_pos: Vector2 = Vector2.ZERO
var _post_fx_closeup_vig_peak: float = 0.0
var _post_fx_closeup_bar_peak: float = 0.0

var _reaction_frame_id: int = -1
var _reaction_frame_burst_counts: Dictionary = {}
var _reaction_frame_total: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_idle_pool()
	_setup_vignette_overlay()
	_setup_post_fx_overlay()
	_prewarm_caches()
	_connect_signals()


func _prewarm_caches() -> void:
	_resource_cache.prewarm()


func _process(delta: float) -> void:
	var paused_or_non_playing := false
	if GameManager != null:
		if GameManager.current_state != GameManager.GameState.PLAYING or GameManager.is_paused:
			paused_or_non_playing = true

	if paused_or_non_playing:
		return

	var unscaled_dt := clampf(delta / maxf(Engine.time_scale, 0.02), 0.0, 0.05)
	_step_vignette(delta)
	_step_post_fx(unscaled_dt)

	var fx_dt := delta
	if GameManager != null and GameManager.has_method("is_hitstop_active") and bool(GameManager.call("is_hitstop_active")) and Engine.time_scale < 0.99:
		var strength := clampf(float(GameManager.call("get_hitstop_strength")), 0.0, 1.0)
		fx_dt = lerpf(delta, unscaled_dt * 0.42, strength)

	_step_active_decals(delta)
	_step_active_burst_rings(fx_dt)
	_step_active_shader_bursts(fx_dt)
	_step_active_shards(fx_dt)
	_step_active_dash_ghosts(delta)
	_step_active_fractal_arcs(fx_dt)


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
	_vignette_texture = VfxResourceCache.build_vignette_texture(128)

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


func _setup_post_fx_overlay() -> void:
	if _post_fx_layer != null and is_instance_valid(_post_fx_layer):
		return
	var shader := _resource_cache.get_impact_post_fx_shader()
	if shader == null:
		return

	_post_fx_layer = CanvasLayer.new()
	_post_fx_layer.name = "VFXImpactPostFXLayer"
	_post_fx_layer.layer = 6
	_post_fx_layer.visible = false
	_post_fx_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_post_fx_layer)

	_post_fx_rect = ColorRect.new()
	_post_fx_rect.name = "ImpactPostFXRect"
	_post_fx_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_post_fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_fx_rect.focus_mode = Control.FOCUS_NONE
	_post_fx_rect.color = Color(1.0, 1.0, 1.0, 1.0)

	_post_fx_mat = ShaderMaterial.new()
	_post_fx_mat.shader = shader
	_post_fx_rect.material = _post_fx_mat
	_post_fx_layer.add_child(_post_fx_rect)
	_reset_post_fx()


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
	if not EventBus.impact_hitstop_triggered.is_connected(_on_impact_hitstop_triggered):
		EventBus.impact_hitstop_triggered.connect(_on_impact_hitstop_triggered)
	if not EventBus.cinematic_closeup_started.is_connected(_on_cinematic_closeup_started):
		EventBus.cinematic_closeup_started.connect(_on_cinematic_closeup_started)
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

	if _shader_layer != null:
		var old_shader := _shader_layer
		_shader_layer = null
		if is_instance_valid(old_shader) and not old_shader.is_queued_for_deletion():
			for ch in old_shader.get_children():
				old_shader.remove_child(ch)
				if is_instance_valid(ch) and not ch.is_queued_for_deletion():
					ch.queue_free()
			old_shader.queue_free()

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

	var s_layer := Node2D.new()
	s_layer.name = "VFXShaderLayer"
	s_layer.z_index = 0
	s_layer.z_as_relative = true
	scene.add_child(s_layer)
	_shader_layer = s_layer
	return _world_layer


func _ensure_shader_layer() -> Node2D:
	if _ensure_world_layer() == null:
		return null
	if _shader_layer != null and is_instance_valid(_shader_layer) and not _shader_layer.is_queued_for_deletion():
		return _shader_layer
	return null


func _on_world_layer_tree_exiting(exiting_layer: Node2D) -> void:
	if exiting_layer != _world_layer:
		return
	# 场景直接 queue_free() 销毁时，不调用非法 remove_child，安全重置状态与引用
	_active_decals.clear()
	_active_burst_rings.clear()
	_active_shader_bursts.clear()
	_active_shards.clear()
	_active_dash_ghosts.clear()
	_active_fractal_arcs.clear()
	_internal_fractal_arcs = 0
	_external_fractal_counts.clear()
	_reset_reaction_frame_state()
	reset_debug_peaks()
	_world_layer = null
	_shader_layer = null
	_world_layer_scene = null
	_vignette_elapsed = 0.0
	_vignette_duration = 0.0
	if _vignette_layer != null and is_instance_valid(_vignette_layer):
		_vignette_layer.visible = false
	_reset_post_fx()


# ------------------------------------------------------------------------------
# 全局缓存资源 API（SPEC §3.1.1）
# ------------------------------------------------------------------------------

func get_shared_noise_texture(variant: int = 0) -> NoiseTexture2D:
	return _resource_cache.get_shared_noise_texture(variant)


func get_hazard_zone_shader() -> Shader:
	return _resource_cache.get_hazard_zone_shader()


func get_lightning_zone_shader() -> Shader:
	return _resource_cache.get_lightning_zone_shader()


func get_energy_burst_shader() -> Shader:
	return _resource_cache.get_energy_burst_shader()


func get_impact_post_fx_shader() -> Shader:
	return _resource_cache.get_impact_post_fx_shader()


func get_radial_glow_texture() -> ImageTexture:
	return _resource_cache.get_radial_glow_texture()


func get_additive_material() -> CanvasItemMaterial:
	return _resource_cache.get_additive_material()


func create_soft_glow_sprite(color: Color, target_diameter_px: float = 64.0, alpha: float = 0.24) -> Sprite2D:
	return _resource_cache.create_soft_glow_sprite(color, target_diameter_px, alpha)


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
	z_layer: int = 8,
	bounce_vz: float = 0.0
) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return
	var shard := _acquire_shard(world)
	if shard != null:
		shard.setup(shape_kind, world_pos, vel, size, color, duration, damping, ang_vel, z_layer, bounce_vz)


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


func spawn_reaction_burst(world_pos: Vector2, reaction_id: String, color: Color, target: Node = null) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return
	VfxPresets.spawn_reaction_burst(self, world, world_pos, reaction_id, color, target)


func spawn_enemy_death(world_pos: Vector2, body_color: Color, hit_radius: float, is_boss: bool = false) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return
	VfxPresets.spawn_enemy_death(self, world, world_pos, body_color, hit_radius, is_boss)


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


func spawn_shader_burst(
	world_pos: Vector2,
	burst_mode: int,
	max_radius: float,
	primary_color: Color,
	core_color: Color,
	duration: float = 0.36,
	z_layer: int = 8,
	max_alpha: float = 0.86
) -> void:
	var layer := _ensure_shader_layer()
	if layer == null:
		return
	var node := _acquire_shader_burst(layer)
	if node != null:
		node.setup(
			world_pos,
			burst_mode,
			max_radius,
			primary_color,
			core_color,
			duration,
			z_layer,
			max_alpha,
			get_energy_burst_shader(),
			get_shared_noise_texture(0)
		)


func spawn_scorch_decal(
	world_pos: Vector2,
	radius: float = 36.0,
	tint: Color = Color(0.10, 0.09, 0.12, 0.72),
	duration: float = 4.5
) -> void:
	spawn_elemental_decal(world_pos, VfxDecalNode.Kind.SCORCH, radius, tint, duration, -7)


func spawn_elemental_decal(
	world_pos: Vector2,
	decal_kind: int,
	radius: float = 36.0,
	tint: Color = Color(0.10, 0.09, 0.12, 0.72),
	duration: float = 4.2,
	z_layer: int = -7
) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return
	var decal := _acquire_decal(world)
	if decal != null:
		decal.setup(decal_kind, world_pos, radius, tint, duration, z_layer)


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
	for k in _external_fractal_counts:
		total += maxi(0, int(_external_fractal_counts[k]))
	return total


func get_active_fx_count() -> int:
	return _active_decals.size() + _active_burst_rings.size() + _active_shards.size() + _active_dash_ghosts.size() + get_active_fractal_arc_count()


func reset_debug_peaks() -> void:
	_peak_fx = 0
	_peak_decals = 0
	_peak_burst_rings = 0
	_peak_shader_bursts = 0
	_peak_shards = 0
	_peak_dash_ghosts = 0
	_peak_fractal_arcs = 0


func _update_debug_peaks() -> void:
	var cur_decals := _active_decals.size()
	var cur_rings := _active_burst_rings.size()
	var cur_shader_bursts := _active_shader_bursts.size()
	var cur_shards := _active_shards.size()
	var cur_ghosts := _active_dash_ghosts.size()
	var cur_arcs := get_active_fractal_arc_count()
	var cur_fx := cur_decals + cur_rings + cur_shards + cur_ghosts + cur_arcs
	_peak_decals = maxi(_peak_decals, cur_decals)
	_peak_burst_rings = maxi(_peak_burst_rings, cur_rings)
	_peak_shader_bursts = maxi(_peak_shader_bursts, cur_shader_bursts)
	_peak_shards = maxi(_peak_shards, cur_shards)
	_peak_dash_ghosts = maxi(_peak_dash_ghosts, cur_ghosts)
	_peak_fractal_arcs = maxi(_peak_fractal_arcs, cur_arcs)
	_peak_fx = maxi(_peak_fx, cur_fx)


func clear_all_active() -> void:
	VfxPoolOps.recycle_active_list(_active_decals, _idle_decals, _idle_pool)
	VfxPoolOps.recycle_active_list(_active_burst_rings, _idle_burst_rings, _idle_pool)
	VfxPoolOps.recycle_active_list(_active_shader_bursts, _idle_shader_bursts, _idle_pool)
	VfxPoolOps.recycle_active_list(_active_shards, _idle_shards, _idle_pool)
	VfxPoolOps.recycle_active_list(_active_dash_ghosts, _idle_dash_ghosts, _idle_pool)
	VfxPoolOps.recycle_active_list(_active_fractal_arcs, _idle_fractal_arcs, _idle_pool)

	_internal_fractal_arcs = 0
	_external_fractal_counts.clear()
	_reset_reaction_frame_state()
	reset_debug_peaks()

	_vignette_elapsed = 0.0
	_vignette_duration = 0.0
	_vignette_intensity = 0.0
	if _vignette_layer != null and is_instance_valid(_vignette_layer):
		_vignette_layer.visible = false
	_reset_post_fx()

	if _shader_layer != null:
		var old_shader := _shader_layer
		_shader_layer = null
		if is_instance_valid(old_shader) and not old_shader.is_queued_for_deletion():
			for ch in old_shader.get_children():
				old_shader.remove_child(ch)
				if is_instance_valid(ch) and not ch.is_queued_for_deletion():
					ch.queue_free()
			old_shader.queue_free()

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
		"active_shader_bursts": _active_shader_bursts.size(),
		"active_shards": _active_shards.size(),
		"active_dash_ghosts": _active_dash_ghosts.size(),
		"active_fractal_arcs": get_active_fractal_arc_count(),
		"active_fx": get_active_fx_count(),
		"peak_fx": _peak_fx,
		"peak_decals": _peak_decals,
		"peak_burst_rings": _peak_burst_rings,
		"peak_shader_bursts": _peak_shader_bursts,
		"peak_shards": _peak_shards,
		"peak_dash_ghosts": _peak_dash_ghosts,
		"peak_fractal_arcs": _peak_fractal_arcs,
		"world_layer_valid": layer_valid,
		"world_layer_children": layer_children,
		"post_fx_active": (_post_fx_layer != null and is_instance_valid(_post_fx_layer) and _post_fx_layer.visible),
	}


# ------------------------------------------------------------------------------
# EventBus 信号响应
# ------------------------------------------------------------------------------

func _on_player_dashed(world_pos: Vector2, dir: Vector2) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return
	VfxPresets.spawn_player_dash(self, world, world_pos, dir)


func _on_shield_broken(world_pos: Vector2, enemy_node: Node, source_tag: String) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return
	VfxPresets.spawn_shield_broken(self, world, world_pos, enemy_node, source_tag)


func _on_rope_cut(world_pos: Vector2, _overheat_duration: float) -> void:
	var world := _ensure_world_layer()
	if world == null:
		return
	VfxPresets.spawn_rope_cut(self, world, world_pos)


func _world_to_impact_uv(world_pos: Vector2) -> Vector2:
	var tree := get_tree()
	if tree != null:
		var scene := tree.current_scene
		if scene != null and is_instance_valid(scene) and scene.has_method("get_camera_director"):
			var director: Variant = scene.call("get_camera_director")
			if director != null and director.has_method("world_to_screen_uv"):
				return director.call("world_to_screen_uv", world_pos, get_viewport()) as Vector2
	return Vector2(0.5, 0.5)


func _on_impact_hitstop_triggered(
	world_pos: Vector2,
	tier: int,
	accent_color: Color,
	radius: float,
	direction: Vector2,
	freeze_dur: float,
	recover_dur: float
) -> void:
	var clamped_tier := clampi(tier, 0, 3)

	# 1. 向爆点半径内的所有存活敌人派发非缩放高频颤抖与实体冲击帧
	var amp := 3.5
	match clamped_tier:
		0: amp = 3.5
		1: amp = 5.5
		2: amp = 8.0
		_: amp = 10.5
	var shudder_dur := maxf(0.05, freeze_dur + recover_dur * 0.75)
	var with_imp_frame := clamped_tier >= 2
	if EnemySpatialGrid != null:
		var query_r := maxf(radius, 64.0)
		var buf := EnemySpatialGrid.acquire_query_buffer()
		var hit_count := EnemySpatialGrid.query_radius_into(world_pos, query_r, buf)
		for i in range(hit_count):
			var enemy := buf[i]
			if enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
				continue
			if enemy.has_method("apply_impact_shudder"):
				enemy.call("apply_impact_shudder", world_pos, amp, shudder_dur, accent_color, with_imp_frame)
		EnemySpatialGrid.release_query_buffer(buf)

	# 2. 池化冲击星芒几何体与定向高速火花（严格复用既有对象池预算）
	var world := _ensure_world_layer()
	if world != null:
		if clamped_tier >= 1:
			var flare := _acquire_burst_ring(world)
			if flare != null and flare.has_method("setup_impact_flare"):
				var flare_r := 44.0 + float(clamped_tier) * 18.0
				flare.call("setup_impact_flare", world_pos, flare_r, accent_color, 0.19 + float(clamped_tier) * 0.03, 9)
		if clamped_tier >= 2:
			var spark_count := 6 if clamped_tier >= 3 else 4
			var base_ang := direction.angle() if direction.length_squared() > 0.01 else randf_range(0.0, TAU)
			for s_idx in range(spark_count):
				var spread := (TAU / float(spark_count)) * float(s_idx) + randf_range(-0.22, 0.22)
				var ang := base_ang + spread
				var spd := randf_range(210.0, 340.0 if clamped_tier >= 3 else 280.0)
				var s_col := accent_color if (s_idx % 2 == 0) else Color(1.0, 0.92, 0.72, 0.96)
				spawn_shard(
					world_pos + Vector2.from_angle(ang) * 8.0,
					Vector2.from_angle(ang) * spd,
					randf_range(4.8, 6.8),
					s_col,
					randf_range(0.22, 0.32),
					VfxShardNode.Shape.SPARK,
					5.5,
					0.0,
					9
				)

	# 3. 激活屏幕空间后处理（色散、空气折射波纹、克制冲击帧对比脉冲与聚焦暗角）
	if _post_fx_layer == null or not is_instance_valid(_post_fx_layer):
		_setup_post_fx_overlay()
	if _post_fx_layer != null and _post_fx_mat != null:
		_post_fx_impact_uv = _world_to_impact_uv(world_pos)
		_post_fx_accent = accent_color
		_post_fx_mat.set_shader_parameter("impact_uv", _post_fx_impact_uv)
		_post_fx_mat.set_shader_parameter("accent_color", accent_color)

		var aberr_peak := 0.18 + float(clamped_tier) * 0.24
		_post_fx_aberr_peak = maxf(_post_fx_aberr_peak, clampf(aberr_peak, 0.0, 1.0))
		_post_fx_aberr_dur = maxf(_post_fx_aberr_dur, 0.14 + float(clamped_tier) * 0.05)
		_post_fx_aberr_elapsed = 0.0

		if clamped_tier >= 1:
			_post_fx_wave_peak = maxf(_post_fx_wave_peak, clampf(0.38 + float(clamped_tier) * 0.20, 0.0, 1.0))
			_post_fx_wave_dur = maxf(_post_fx_wave_dur, 0.26 + float(clamped_tier) * 0.05)
			_post_fx_wave_elapsed = 0.0

		if clamped_tier >= 2:
			_post_fx_frame_peak = maxf(_post_fx_frame_peak, 0.85 if clamped_tier >= 3 else 0.58)
			_post_fx_frame_dur = maxf(_post_fx_frame_dur, 0.075 if clamped_tier >= 3 else 0.055)
			_post_fx_frame_elapsed = 0.0

		_post_fx_vig_peak = maxf(_post_fx_vig_peak, clampf(0.10 + float(clamped_tier) * 0.065, 0.0, MAX_VIGNETTE_ALPHA))
		_post_fx_vig_dur = maxf(_post_fx_vig_dur, 0.18 + float(clamped_tier) * 0.06)
		_post_fx_vig_elapsed = 0.0

		_apply_post_fx_uniforms()
		_post_fx_layer.visible = true


func _on_cinematic_closeup_started(
	world_pos: Vector2,
	_zoom_mult: float,
	_time_scale: float,
	duration: float,
	priority: int,
	accent_color: Color,
	_label: String
) -> void:
	if _post_fx_layer == null or not is_instance_valid(_post_fx_layer):
		_setup_post_fx_overlay()
	if _post_fx_layer == null or _post_fx_mat == null:
		return

	_post_fx_closeup_active = true
	_post_fx_closeup_elapsed = 0.0
	_post_fx_closeup_dur = clampf(duration, 0.18, 1.20)
	_post_fx_closeup_world_pos = world_pos
	if GameManager != null and not GameManager.cinematic_zoom_enabled and priority < 3:
		return
	_post_fx_impact_uv = _world_to_impact_uv(world_pos)
	_post_fx_accent = accent_color
	_post_fx_closeup_vig_peak = clampf(0.24 if priority >= 2 else 0.12, 0.0, 0.30)
	_post_fx_closeup_bar_peak = clampf(0.045 if priority >= 3 else (0.032 if priority == 2 else 0.0), 0.0, MAX_LETTERBOX_RATIO)
	_post_fx_mat.set_shader_parameter("impact_uv", _post_fx_impact_uv)
	_post_fx_mat.set_shader_parameter("accent_color", _post_fx_accent)
	_apply_post_fx_uniforms()
	_post_fx_layer.visible = true


func _reset_post_fx() -> void:
	_post_fx_aberr_elapsed = 0.0
	_post_fx_aberr_dur = 0.0
	_post_fx_aberr_peak = 0.0
	_post_fx_wave_elapsed = 0.0
	_post_fx_wave_dur = 0.0
	_post_fx_wave_peak = 0.0
	_post_fx_frame_elapsed = 0.0
	_post_fx_frame_dur = 0.0
	_post_fx_frame_peak = 0.0
	_post_fx_vig_elapsed = 0.0
	_post_fx_vig_dur = 0.0
	_post_fx_vig_peak = 0.0
	_post_fx_closeup_active = false
	_post_fx_closeup_elapsed = 0.0
	_post_fx_closeup_dur = 0.0
	_post_fx_closeup_vig_peak = 0.0
	_post_fx_closeup_bar_peak = 0.0
	if _post_fx_mat != null:
		_post_fx_mat.set_shader_parameter("aberration_strength", 0.0)
		_post_fx_mat.set_shader_parameter("shockwave_progress", 0.0)
		_post_fx_mat.set_shader_parameter("shockwave_strength", 0.0)
		_post_fx_mat.set_shader_parameter("impact_frame_strength", 0.0)
		_post_fx_mat.set_shader_parameter("focus_vignette", 0.0)
		_post_fx_mat.set_shader_parameter("letterbox_ratio", 0.0)
	if _post_fx_layer != null and is_instance_valid(_post_fx_layer):
		_post_fx_layer.visible = false


func _apply_post_fx_uniforms() -> void:
	if _post_fx_mat == null:
		return
	var aberr := 0.0
	if _post_fx_aberr_dur > 0.0:
		var t := clampf(_post_fx_aberr_elapsed / _post_fx_aberr_dur, 0.0, 1.0)
		aberr = _post_fx_aberr_peak * (1.0 - t) * (1.0 - t)

	var wave_prog := 0.0
	var wave_str := 0.0
	if _post_fx_wave_dur > 0.0:
		wave_prog = clampf(_post_fx_wave_elapsed / _post_fx_wave_dur, 0.0, 1.0)
		wave_str = _post_fx_wave_peak * (1.0 - wave_prog)

	var imp_frame := 0.0
	if _post_fx_frame_dur > 0.0:
		var ft := clampf(_post_fx_frame_elapsed / _post_fx_frame_dur, 0.0, 1.0)
		imp_frame = _post_fx_frame_peak * (1.0 - ft)

	var vig := 0.0
	if _post_fx_vig_dur > 0.0:
		var vt := clampf(_post_fx_vig_elapsed / _post_fx_vig_dur, 0.0, 1.0)
		vig = _post_fx_vig_peak * (1.0 - vt)

	var bar_ratio := 0.0
	if _post_fx_closeup_active and _post_fx_closeup_dur > 0.0:
		var p := clampf(_post_fx_closeup_elapsed / _post_fx_closeup_dur, 0.0, 1.0)
		var env := 1.0
		if p < 0.16:
			var tin := p / 0.16
			env = 1.0 - pow(1.0 - tin, 3.0)
		elif p > 0.64:
			var tout := (p - 0.64) / 0.36
			env = 1.0 - (tout * tout * (3.0 - 2.0 * tout))
		vig = maxf(vig, _post_fx_closeup_vig_peak * env)
		bar_ratio = _post_fx_closeup_bar_peak * env

	_post_fx_mat.set_shader_parameter("impact_uv", _post_fx_impact_uv)
	_post_fx_mat.set_shader_parameter("aberration_strength", clampf(aberr, 0.0, 1.0))
	_post_fx_mat.set_shader_parameter("shockwave_progress", clampf(wave_prog, 0.0, 1.0))
	_post_fx_mat.set_shader_parameter("shockwave_strength", clampf(wave_str, 0.0, 1.0))
	_post_fx_mat.set_shader_parameter("impact_frame_strength", clampf(imp_frame, 0.0, 1.0))
	_post_fx_mat.set_shader_parameter("focus_vignette", clampf(vig, 0.0, MAX_VIGNETTE_ALPHA))
	_post_fx_mat.set_shader_parameter("letterbox_ratio", clampf(bar_ratio, 0.0, MAX_LETTERBOX_RATIO))


func _step_post_fx(unscaled_dt: float) -> void:
	if _post_fx_layer == null or not is_instance_valid(_post_fx_layer) or not _post_fx_layer.visible:
		return
	var any_active := false

	if _post_fx_aberr_dur > 0.0:
		_post_fx_aberr_elapsed += unscaled_dt
		if _post_fx_aberr_elapsed >= _post_fx_aberr_dur:
			_post_fx_aberr_dur = 0.0
			_post_fx_aberr_peak = 0.0
		else:
			any_active = true

	if _post_fx_wave_dur > 0.0:
		_post_fx_wave_elapsed += unscaled_dt
		if _post_fx_wave_elapsed >= _post_fx_wave_dur:
			_post_fx_wave_dur = 0.0
			_post_fx_wave_peak = 0.0
		else:
			any_active = true

	if _post_fx_frame_dur > 0.0:
		_post_fx_frame_elapsed += unscaled_dt
		if _post_fx_frame_elapsed >= _post_fx_frame_dur:
			_post_fx_frame_dur = 0.0
			_post_fx_frame_peak = 0.0
		else:
			any_active = true

	if _post_fx_vig_dur > 0.0:
		_post_fx_vig_elapsed += unscaled_dt
		if _post_fx_vig_elapsed >= _post_fx_vig_dur:
			_post_fx_vig_dur = 0.0
			_post_fx_vig_peak = 0.0
		else:
			any_active = true

	if _post_fx_closeup_active:
		_post_fx_closeup_elapsed += unscaled_dt
		if _post_fx_closeup_elapsed >= _post_fx_closeup_dur:
			_post_fx_closeup_active = false
			_post_fx_closeup_dur = 0.0
			_post_fx_closeup_vig_peak = 0.0
			_post_fx_closeup_bar_peak = 0.0
		else:
			_post_fx_impact_uv = _world_to_impact_uv(_post_fx_closeup_world_pos)
			any_active = true

	if any_active:
		_apply_post_fx_uniforms()
	else:
		_reset_post_fx()


func _reset_reaction_frame_state() -> void:
	_reaction_frame_id = -1
	_reaction_frame_total = 0
	for rid in _reaction_frame_burst_counts:
		var entry := _reaction_frame_burst_counts[rid] as Dictionary
		entry["frame"] = -1
		entry["count"] = 0
		(entry["cells"] as Dictionary).clear()


func _on_reaction_triggered(world_pos: Vector2, reaction_id: String, _display_name: String, color: Color, target: Node) -> void:
	var cur_frame: int = Engine.get_process_frames()
	if cur_frame != _reaction_frame_id:
		_reaction_frame_id = cur_frame
		_reaction_frame_total = 0

	if _reaction_frame_total >= MAX_TOTAL_REACTION_BURSTS_PER_FRAME:
		return

	var entry: Dictionary
	if _reaction_frame_burst_counts.has(reaction_id):
		entry = _reaction_frame_burst_counts[reaction_id]
		if int(entry["frame"]) != cur_frame:
			entry["frame"] = cur_frame
			entry["count"] = 0
			(entry["cells"] as Dictionary).clear()
	else:
		entry = {"frame": cur_frame, "count": 0, "cells": {}}
		_reaction_frame_burst_counts[reaction_id] = entry

	var cur_count: int = int(entry["count"])
	if cur_count >= MAX_SAME_REACTION_BURSTS_PER_FRAME:
		return

	var cx: int = floori(world_pos.x / REACTION_VFX_CELL_SIZE)
	var cy: int = floori(world_pos.y / REACTION_VFX_CELL_SIZE)
	var cell_key: int = (cx & 0xFFFFFFFF) | (cy << 32)
	var cells_dict: Dictionary = entry["cells"]
	if cells_dict.has(cell_key):
		return

	cells_dict[cell_key] = true
	entry["count"] = cur_count + 1
	_reaction_frame_total += 1

	spawn_reaction_burst(world_pos, reaction_id, color, target)


func _on_room_loaded(_room_index: int, _room_name: String, _is_boss: bool, _is_endless: bool) -> void:
	clear_all_active()


func _on_game_state_changed(new_state: int) -> void:
	var is_title := (new_state == GameManager.GameState.TITLE) if GameManager != null else (new_state == 0)
	var is_draft := (new_state == GameManager.GameState.DRAFTING) if GameManager != null else (new_state == 2)
	var is_paused := (new_state == GameManager.GameState.PAUSED) if GameManager != null else (new_state == 3)
	var is_result := (new_state == GameManager.GameState.RESULT) if GameManager != null else (new_state == 4)
	if is_title or is_result:
		clear_all_active()
	elif is_draft or is_paused:
		_reset_post_fx()


# ------------------------------------------------------------------------------
# 对象池 Acquire / Recycle 与 Ring-Buffer 淘汰
# ------------------------------------------------------------------------------

func _acquire_decal(world: Node2D) -> VfxDecalNode:
	var node := VfxPoolOps.acquire_capped(_active_decals, _idle_decals, MAX_DECALS, world, VfxDecalNode) as VfxDecalNode
	_update_debug_peaks()
	return node


func _acquire_burst_ring(world: Node2D) -> Node2D:
	var node := VfxPoolOps.acquire_capped(_active_burst_rings, _idle_burst_rings, MAX_BURST_RINGS, world, VfxBurstRingScript)
	_update_debug_peaks()
	return node


func _acquire_shader_burst(world: Node2D) -> VfxShaderBurstNode:
	var node := VfxPoolOps.acquire_capped(_active_shader_bursts, _idle_shader_bursts, MAX_SHADER_BURSTS, world, VfxShaderBurstNode) as VfxShaderBurstNode
	_update_debug_peaks()
	return node


func _acquire_shard(world: Node2D) -> VfxShardNode:
	var node := VfxPoolOps.acquire_capped(_active_shards, _idle_shards, MAX_SHARDS, world, VfxShardNode) as VfxShardNode
	_update_debug_peaks()
	return node


func _acquire_dash_ghost(world: Node2D) -> VfxDashGhostNode:
	var node := VfxPoolOps.acquire_capped(_active_dash_ghosts, _idle_dash_ghosts, MAX_DASH_GHOSTS, world, VfxDashGhostNode) as VfxDashGhostNode
	_update_debug_peaks()
	return node


func _acquire_fractal_arc(world: Node2D) -> VfxFractalArcNode:
	var node := VfxPoolOps.acquire_uncapped(_active_fractal_arcs, _idle_fractal_arcs, world, VfxFractalArcNode) as VfxFractalArcNode
	_internal_fractal_arcs = _active_fractal_arcs.size()
	_update_debug_peaks()
	return node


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
	VfxPoolOps.step_active_list(_active_decals, _idle_decals, _idle_pool, dt)


func _step_active_burst_rings(dt: float) -> void:
	VfxPoolOps.step_active_list(_active_burst_rings, _idle_burst_rings, _idle_pool, dt)


func _step_active_shader_bursts(dt: float) -> void:
	VfxPoolOps.step_active_list(_active_shader_bursts, _idle_shader_bursts, _idle_pool, dt)


func _step_active_shards(dt: float) -> void:
	VfxPoolOps.step_active_list(_active_shards, _idle_shards, _idle_pool, dt)


func _step_active_dash_ghosts(dt: float) -> void:
	VfxPoolOps.step_active_list(_active_dash_ghosts, _idle_dash_ghosts, _idle_pool, dt)


func _step_active_fractal_arcs(dt: float) -> void:
	VfxPoolOps.step_active_list(_active_fractal_arcs, _idle_fractal_arcs, _idle_pool, dt)
	_internal_fractal_arcs = _active_fractal_arcs.size()
