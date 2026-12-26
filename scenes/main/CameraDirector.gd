class_name CameraDirector
extends RefCounted
## 统一相机演出导演：非缩放定向震屏、冲击后坐力弹簧、微缩放推镜与三段式爆发特写拉近（带安全视野与边界钳制）。

const VIEWPORT_BASE_SIZE: Vector2 = Vector2(1280.0, 720.0)
const RECOIL_STIFFNESS: float = 420.0
const RECOIL_DAMPING: float = 30.0
const ZOOM_PUNCH_STIFFNESS: float = 340.0
const ZOOM_PUNCH_DAMPING: float = 26.0
const SHAKE_GLOBAL_SCALE: float = 0.42
const MAX_SHAKE_AMP: float = 5.2
const MAX_RECOIL_OFFSET: float = 5.5
const MAX_TOTAL_OFFSET: float = 7.8

var _camera: Camera2D = null
var _base_zoom: Vector2 = Vector2.ONE
var _arena_half_size: Vector2 = Vector2(760.0, 430.0)
var _follow_player: bool = false
var _follow_pos: Vector2 = Vector2.ZERO

# 非缩放定向震屏
var _shake_intensity: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_phase: float = 0.0
var _shake_bias_dir: Vector2 = Vector2.ZERO

# 临界阻尼冲击后坐力弹簧
var _recoil_offset: Vector2 = Vector2.ZERO
var _recoil_vel: Vector2 = Vector2.ZERO

# 微缩放推镜弹簧（zoom punch）
var _zoom_punch: float = 0.0
var _zoom_punch_vel: float = 0.0

# 爆发特写拉近状态
var _closeup_active: bool = false
var _closeup_elapsed: float = 0.0
var _closeup_duration: float = 0.0
var _closeup_target_pos: Vector2 = Vector2.ZERO
var _closeup_zoom_mult: float = 1.0
var _closeup_weight: float = 0.0


func bind(
	p_camera: Camera2D,
	p_base_zoom: Vector2 = Vector2.ONE,
	p_arena_half_size: Vector2 = Vector2(760.0, 430.0),
	p_follow_player: bool = false
) -> void:
	_camera = p_camera
	_base_zoom = p_base_zoom
	_arena_half_size = Vector2(maxf(64.0, p_arena_half_size.x), maxf(64.0, p_arena_half_size.y))
	_follow_player = p_follow_player
	if _camera != null and is_instance_valid(_camera):
		_follow_pos = _camera.position
		_camera.zoom = _base_zoom
		_camera.offset = Vector2.ZERO


func set_arena_half_size(p_half_size: Vector2) -> void:
	_arena_half_size = Vector2(maxf(64.0, p_half_size.x), maxf(64.0, p_half_size.y))


func request_shake(intensity: float, duration: float, bias_dir: Vector2 = Vector2.ZERO) -> void:
	var scaled_amp := minf(MAX_SHAKE_AMP, maxf(0.0, intensity) * SHAKE_GLOBAL_SCALE)
	_shake_intensity = maxf(_shake_intensity, scaled_amp)
	_shake_timer = maxf(_shake_timer, maxf(0.0, duration))
	_shake_duration = maxf(_shake_duration, maxf(0.01, duration))
	if bias_dir.length_squared() > 0.01:
		_shake_bias_dir = bias_dir.normalized()


func on_impact_hitstop(world_pos: Vector2, tier: int, direction: Vector2 = Vector2.ZERO) -> void:
	var recoil_dist := 1.6
	var punch_add := 0.010
	match tier:
		0:
			recoil_dist = 1.6
			punch_add = 0.010
		1:
			recoil_dist = 2.6
			punch_add = 0.018
		2:
			recoil_dist = 3.8
			punch_add = 0.026
		_:
			recoil_dist = 5.0
			punch_add = 0.036

	var dir := direction.normalized() if direction.length_squared() > 0.01 else Vector2.ZERO
	if dir == Vector2.ZERO and _camera != null and is_instance_valid(_camera):
		var away := _camera.global_position - world_pos
		if away.length_squared() > 1.0:
			dir = away.normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.UP

	# 沿冲击反方向瞬时位移 + 弹簧回弹（受控舒适幅值）
	_recoil_offset += dir * recoil_dist
	if _recoil_offset.length_squared() > MAX_RECOIL_OFFSET * MAX_RECOIL_OFFSET:
		_recoil_offset = _recoil_offset.limit_length(MAX_RECOIL_OFFSET)
	_recoil_vel = Vector2.ZERO

	if _is_cinematic_zoom_enabled():
		_zoom_punch = minf(0.036, maxf(_zoom_punch, punch_add * 0.72))
		_zoom_punch_vel = 0.0

	# 确保在卡肉第一帧即有清脆但克制的定向微震
	request_shake(recoil_dist * 1.15, 0.10 + float(clampi(tier, 0, 3)) * 0.022, dir)


func on_cinematic_closeup(world_pos: Vector2, zoom_mult: float, duration: float) -> void:
	if not _is_cinematic_zoom_enabled():
		return
	_closeup_active = true
	_closeup_elapsed = 0.0
	_closeup_duration = clampf(duration, 0.18, 1.20)
	_closeup_target_pos = world_pos
	_closeup_zoom_mult = clampf(zoom_mult, 1.0, 1.40)
	_closeup_weight = 0.0


func update(delta: float, player_pos: Vector2 = Vector2.ZERO, has_player: bool = false) -> void:
	if _camera == null or not is_instance_valid(_camera):
		return

	var unscaled_dt := clampf(delta / maxf(Engine.time_scale, 0.02), 0.0, 0.05)

	# 1. 非缩放震屏步进（卡肉冻结期间仍保持震动）
	var shake_offset := Vector2.ZERO
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - unscaled_dt)
		_shake_phase += unscaled_dt * 62.0
		var decay := clampf(_shake_timer / maxf(0.001, _shake_duration), 0.0, 1.0)
		var amp := _shake_intensity * decay * decay
		shake_offset = Vector2(
			(sin(_shake_phase * 1.13) * 0.65 + sin(_shake_phase * 2.47) * 0.35) * amp,
			(cos(_shake_phase * 1.37) * 0.65 + sin(_shake_phase * 2.91) * 0.35) * amp
		)
		if _shake_bias_dir.length_squared() > 0.01:
			var proj := shake_offset.dot(_shake_bias_dir)
			shake_offset += _shake_bias_dir * proj * 0.18
		if _shake_timer <= 0.0:
			_shake_intensity = 0.0
			_shake_duration = 0.0
			_shake_bias_dir = Vector2.ZERO
			shake_offset = Vector2.ZERO

	# 2. 冲击后坐力临界阻尼弹簧
	if _recoil_offset.length_squared() > 0.002 or _recoil_vel.length_squared() > 0.01:
		var accel := (-RECOIL_STIFFNESS * _recoil_offset) - (RECOIL_DAMPING * _recoil_vel)
		_recoil_vel += accel * unscaled_dt
		_recoil_offset += _recoil_vel * unscaled_dt
		if _recoil_offset.length_squared() < 0.01 and _recoil_vel.length_squared() < 0.25:
			_recoil_offset = Vector2.ZERO
			_recoil_vel = Vector2.ZERO

	# 3. 微缩放推镜弹簧
	if absf(_zoom_punch) > 0.0005 or absf(_zoom_punch_vel) > 0.001:
		var z_accel := (-ZOOM_PUNCH_STIFFNESS * _zoom_punch) - (ZOOM_PUNCH_DAMPING * _zoom_punch_vel)
		_zoom_punch_vel += z_accel * unscaled_dt
		_zoom_punch += _zoom_punch_vel * unscaled_dt
		if absf(_zoom_punch) < 0.0008 and absf(_zoom_punch_vel) < 0.01:
			_zoom_punch = 0.0
			_zoom_punch_vel = 0.0

	# 4. 爆发特写三段式拉近曲线
	var closeup_zoom_factor := 1.0
	if _closeup_active:
		_closeup_elapsed += unscaled_dt
		if _closeup_elapsed >= _closeup_duration:
			_closeup_active = false
			_closeup_weight = 0.0
			closeup_zoom_factor = 1.0
		else:
			var p := clampf(_closeup_elapsed / maxf(0.001, _closeup_duration), 0.0, 1.0)
			var hold_drift := maxf(0.0, _closeup_zoom_mult - 1.0) * 0.08
			if p < 0.16:
				var tin := p / 0.16
				_closeup_weight = 1.0 - pow(1.0 - tin, 3.0)
				closeup_zoom_factor = lerpf(1.0, _closeup_zoom_mult, _closeup_weight)
			elif p < 0.64:
				var hold_t := (p - 0.16) / 0.48
				_closeup_weight = 1.0
				closeup_zoom_factor = _closeup_zoom_mult + hold_drift * hold_t
			else:
				var tout := (p - 0.64) / 0.36
				var smooth := tout * tout * (3.0 - 2.0 * tout)
				_closeup_weight = 1.0 - smooth
				closeup_zoom_factor = lerpf(_closeup_zoom_mult + hold_drift, 1.0, smooth)

	var zoom_enabled := _is_cinematic_zoom_enabled()
	var effective_zoom_mult := (closeup_zoom_factor * (1.0 + maxf(0.0, _zoom_punch))) if zoom_enabled else 1.0
	var eff_zoom := _base_zoom * effective_zoom_mult
	_camera.zoom = eff_zoom

	# 5. 基础位置（固定房 or 跟随玩家）+ 特写焦点混合 + 竞技场防露黑边钳制
	if _follow_player and has_player:
		_follow_pos = _follow_pos.lerp(player_pos, minf(1.0, unscaled_dt * 9.0))
	elif not _follow_player:
		_follow_pos = Vector2.ZERO

	var desired_pos := _follow_pos
	if zoom_enabled and _closeup_active and _closeup_weight > 0.001:
		var pan_blend := clampf((_closeup_zoom_mult - 1.0) / 0.24, 0.16, 0.62)
		var focus := player_pos.lerp(_closeup_target_pos, pan_blend) if has_player else _closeup_target_pos
		desired_pos = _follow_pos.lerp(focus, _closeup_weight)
		desired_pos = _clamp_camera_center(desired_pos, eff_zoom)

	var shake_user_scale := _get_user_shake_scale()
	var total_offset := (shake_offset + _recoil_offset).limit_length(MAX_TOTAL_OFFSET) * shake_user_scale
	_camera.position = desired_pos
	_camera.offset = total_offset


func _is_cinematic_zoom_enabled() -> bool:
	if _camera != null and is_instance_valid(_camera) and _camera.is_inside_tree():
		var tree := _camera.get_tree()
		if tree != null and tree.root != null:
			var gm := tree.root.get_node_or_null("GameManager")
			if gm != null and "cinematic_zoom_enabled" in gm:
				return bool(gm.get("cinematic_zoom_enabled"))
	return true


func _get_user_shake_scale() -> float:
	if _camera != null and is_instance_valid(_camera) and _camera.is_inside_tree():
		var tree := _camera.get_tree()
		if tree != null and tree.root != null:
			var gm := tree.root.get_node_or_null("GameManager")
			if gm != null and "screen_shake_scale" in gm:
				return clampf(float(gm.get("screen_shake_scale")), 0.0, 1.5)
	return 1.0


func _clamp_camera_center(center: Vector2, zoom_vec: Vector2) -> Vector2:
	var vp_size := VIEWPORT_BASE_SIZE
	if _camera != null and is_instance_valid(_camera) and _camera.is_inside_tree():
		var vp := _camera.get_viewport()
		if vp != null:
			var rect_sz := vp.get_visible_rect().size
			if rect_sz.x > 16.0 and rect_sz.y > 16.0:
				vp_size = rect_sz
	var zx := maxf(0.1, zoom_vec.x)
	var zy := maxf(0.1, zoom_vec.y)
	var half_view_w := (vp_size.x * 0.5) / zx
	var half_view_h := (vp_size.y * 0.5) / zy
	var max_x := maxf(0.0, _arena_half_size.x - half_view_w)
	var max_y := maxf(0.0, _arena_half_size.y - half_view_h)
	return Vector2(clampf(center.x, -max_x, max_x), clampf(center.y, -max_y, max_y))


func on_paused() -> void:
	reset()


func reset() -> void:
	_shake_intensity = 0.0
	_shake_timer = 0.0
	_shake_duration = 0.0
	_shake_phase = 0.0
	_shake_bias_dir = Vector2.ZERO
	_recoil_offset = Vector2.ZERO
	_recoil_vel = Vector2.ZERO
	_zoom_punch = 0.0
	_zoom_punch_vel = 0.0
	_closeup_active = false
	_closeup_elapsed = 0.0
	_closeup_duration = 0.0
	_closeup_zoom_mult = 1.0
	_closeup_weight = 0.0
	if _camera != null and is_instance_valid(_camera):
		_camera.offset = Vector2.ZERO
		_camera.zoom = _base_zoom
		if _follow_player:
			_camera.position = _follow_pos
		else:
			_camera.position = Vector2.ZERO
			_follow_pos = Vector2.ZERO


func is_closeup_active() -> bool:
	return _closeup_active


func get_effective_zoom_mult() -> float:
	if _camera == null or not is_instance_valid(_camera):
		return 1.0
	return _camera.zoom.x / maxf(0.01, _base_zoom.x)


func world_to_screen_uv(world_pos: Vector2, viewport: Viewport = null) -> Vector2:
	if _camera == null or not is_instance_valid(_camera):
		return Vector2(0.5, 0.5)
	var vp := viewport
	if vp == null and _camera.is_inside_tree():
		vp = _camera.get_viewport()
	if vp == null:
		return Vector2(0.5, 0.5)
	var vp_size := vp.get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return Vector2(0.5, 0.5)
	var screen_pt := _camera.get_canvas_transform() * world_pos
	return Vector2(
		clampf(screen_pt.x / vp_size.x, 0.0, 1.0),
		clampf(screen_pt.y / vp_size.y, 0.0, 1.0)
	)
