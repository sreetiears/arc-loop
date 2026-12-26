class_name VfxShaderBurstNode
extends Node2D
## 对象池化 Shader 能量爆发节点：通过 vfx_energy_burst.gdshader 呈现火云、冰晶、水浪、风刃、电浆、花冠、月阵 7 种风格化溶解爆点。

enum BurstMode {
	FIRE_CLOUD = 0,
	FROST_NOVA = 1,
	HYDRO_WAVE = 2,
	SWIRL_VORTEX = 3,
	ELECTRO_PLASMA = 4,
	DENDRO_BLOOM = 5,
	LUNAR_CRESCENT = 6,
}

var _vfx_in_idle: bool = false

var elapsed: float = 0.0
var duration: float = 0.36
var max_radius: float = 64.0
var burst_mode: int = BurstMode.FIRE_CLOUD
var _quad: ColorRect = null
var _mat: ShaderMaterial = null


func _ensure_quad(shader: Shader, noise_tex: Texture2D) -> void:
	if _quad == null or not is_instance_valid(_quad):
		_quad = ColorRect.new()
		_quad.name = "BurstQuad"
		_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_quad.focus_mode = Control.FOCUS_NONE
		_quad.color = Color.WHITE
		add_child(_quad)
	if _mat == null:
		_mat = ShaderMaterial.new()
		_quad.material = _mat
	if shader != null and _mat.shader != shader:
		_mat.shader = shader
	if noise_tex != null:
		_mat.set_shader_parameter("noise_tex", noise_tex)


func setup(
	world_pos: Vector2,
	p_mode: int,
	p_max_radius: float,
	p_primary: Color,
	p_core: Color,
	p_duration: float,
	p_z_index: int,
	p_max_alpha: float,
	shader: Shader,
	noise_tex: Texture2D
) -> void:
	global_position = world_pos
	burst_mode = clampi(p_mode, 0, 6)
	max_radius = maxf(16.0, p_max_radius)
	duration = maxf(0.08, p_duration)
	z_index = p_z_index
	elapsed = 0.0
	rotation = 0.0
	scale = Vector2.ONE

	_ensure_quad(shader, noise_tex)
	_quad.position = Vector2(-max_radius, -max_radius)
	_quad.size = Vector2(max_radius * 2.0, max_radius * 2.0)
	_quad.visible = true

	if _mat != null:
		_mat.set_shader_parameter("burst_mode", burst_mode)
		_mat.set_shader_parameter("progress", 0.0)
		_mat.set_shader_parameter("primary_color", p_primary)
		_mat.set_shader_parameter("core_color", p_core)
		_mat.set_shader_parameter("seed_offset", randf_range(0.0, TAU))
		_mat.set_shader_parameter("max_alpha", clampf(p_max_alpha, 0.10, 0.92))


func reset_pool_state() -> void:
	elapsed = 0.0
	duration = 0.36
	max_radius = 64.0
	burst_mode = BurstMode.FIRE_CLOUD
	position = Vector2.ZERO
	rotation = 0.0
	scale = Vector2.ONE
	z_index = 8
	if _quad != null and is_instance_valid(_quad):
		_quad.visible = false


func step(dt: float) -> bool:
	elapsed += dt
	if elapsed >= duration:
		return false
	if _mat != null:
		_mat.set_shader_parameter("progress", clampf(elapsed / maxf(0.001, duration), 0.0, 1.0))
	return true
