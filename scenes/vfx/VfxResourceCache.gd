extends RefCounted
## 全局共享 VFX 资源缓存与程序化纹理构建器。

var _cached_noise_tex_a: NoiseTexture2D = null
var _cached_noise_tex_b: NoiseTexture2D = null
var _cached_hazard_zone_shader: Shader = null
var _cached_lightning_zone_shader: Shader = null
var _cached_energy_burst_shader: Shader = null
var _cached_impact_post_fx_shader: Shader = null
var _cached_radial_glow_tex: ImageTexture = null
var _cached_additive_material: CanvasItemMaterial = null


func prewarm() -> void:
	get_shared_noise_texture(0)
	get_shared_noise_texture(1)
	get_hazard_zone_shader()
	get_lightning_zone_shader()
	get_energy_burst_shader()
	get_impact_post_fx_shader()
	get_radial_glow_texture()
	get_additive_material()


static func build_vignette_texture(size_px: int) -> ImageTexture:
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


func get_lightning_zone_shader() -> Shader:
	if _cached_lightning_zone_shader == null:
		var path := "res://shaders/lightning_zone.gdshader"
		if ResourceLoader.exists(path):
			_cached_lightning_zone_shader = ResourceLoader.load(path) as Shader
	return _cached_lightning_zone_shader


func get_energy_burst_shader() -> Shader:
	if _cached_energy_burst_shader == null:
		var path := "res://shaders/vfx_energy_burst.gdshader"
		if ResourceLoader.exists(path):
			_cached_energy_burst_shader = ResourceLoader.load(path) as Shader
	return _cached_energy_burst_shader


func get_impact_post_fx_shader() -> Shader:
	if _cached_impact_post_fx_shader == null:
		var path := "res://shaders/impact_post_fx.gdshader"
		if ResourceLoader.exists(path):
			_cached_impact_post_fx_shader = ResourceLoader.load(path) as Shader
	return _cached_impact_post_fx_shader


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
