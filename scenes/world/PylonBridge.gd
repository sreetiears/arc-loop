class_name PylonBridge
extends Node2D
## 双桩元素共鸣通道（独立 5s 存续，不占用玩家雷绳长度）：支持全部 7 组跨属性通道与同频超频通道。

const PylonBridgeEffectsScript := preload("res://scenes/world/pylon/PylonBridgeEffects.gd")
const PylonBridgeRendererScript := preload("res://scenes/world/pylon/PylonBridgeRenderer.gd")

var pylon_a: ElementalPylon = null
var pylon_b: ElementalPylon = null
var recipe: Dictionary = {}
var recipe_id: String = ""
var display_name: String = ""
var duration: float = 5.0
var remaining_time: float = 5.0
var infused_element: int = ElementalComponent.Element.NONE

var _tick_timer: float = 0.0
var _hydro_charge_timer: float = 0.0
var _melt_charge_timer: float = 0.0
var _melt_fired: bool = false
var _anim_time: float = 0.0
var _melt_glow_sprite: Sprite2D = null

var _effects := PylonBridgeEffectsScript.new()


func _ready() -> void:
	z_index = 4


func setup(p_a: ElementalPylon, p_b: ElementalPylon, p_recipe: Dictionary) -> void:
	pylon_a = p_a
	pylon_b = p_b
	recipe = p_recipe.duplicate()
	recipe_id = str(recipe.get("id", ""))
	display_name = str(recipe.get("name", ""))
	duration = float(recipe.get("duration", 5.0))
	remaining_time = duration

	if recipe_id == "anemo_corridor" and is_instance_valid(pylon_a) and is_instance_valid(pylon_b):
		infused_element = pylon_b.element if pylon_a.element == ElementalComponent.Element.ANEMO else pylon_a.element
	elif recipe_id == "same_element_overclock" and is_instance_valid(pylon_a):
		infused_element = pylon_a.element
	else:
		infused_element = ElementalComponent.Element.NONE

	_tick_timer = 0.0
	_hydro_charge_timer = 0.0
	_melt_charge_timer = 0.0
	_melt_fired = false
	_sync_melt_glow_sprite()
	queue_redraw()


func _sync_melt_glow_sprite() -> void:
	if recipe_id == "thermal_melt_burst":
		if (_melt_glow_sprite == null or not is_instance_valid(_melt_glow_sprite)) and VFXManager != null:
			_melt_glow_sprite = VFXManager.create_soft_glow_sprite(Color(1.0, 0.56, 0.24, 1.0), 78.0, 0.12)
			if _melt_glow_sprite != null:
				_melt_glow_sprite.name = "MeltGlowSprite"
				_melt_glow_sprite.show_behind_parent = true
				add_child(_melt_glow_sprite)
		if _melt_glow_sprite != null and is_instance_valid(_melt_glow_sprite):
			_melt_glow_sprite.visible = true
			_melt_glow_sprite.modulate = Color(1.0, 0.64, 0.28, 0.12)
			if is_instance_valid(pylon_a) and is_instance_valid(pylon_b):
				_melt_glow_sprite.position = to_local((pylon_a.global_position + pylon_b.global_position) * 0.5)
	elif _melt_glow_sprite != null and is_instance_valid(_melt_glow_sprite):
		_melt_glow_sprite.visible = false


func refresh(new_duration: float = 5.0) -> void:
	remaining_time = maxf(remaining_time, new_duration)
	duration = maxf(duration, new_duration)


func _process(delta: float) -> void:
	if not is_instance_valid(pylon_a) or not is_instance_valid(pylon_b) or pylon_a.is_queued_for_deletion() or pylon_b.is_queued_for_deletion():
		queue_free()
		return

	_anim_time += delta
	remaining_time -= delta
	if remaining_time <= 0.0:
		queue_free()
		return

	var pos_a := pylon_a.global_position
	var pos_b := pylon_b.global_position

	match recipe_id:
		"hyperbloom_line":
			_tick_timer += delta
			if _tick_timer >= 0.6:
				_tick_timer -= 0.6
				_effects.tick_hyperbloom_line(self, pos_a, pos_b)
		"vaporize_overload":
			_tick_timer += delta
			if _tick_timer >= 0.35:
				_tick_timer -= 0.35
				_effects.tick_vaporize_overload(self, pos_a, pos_b)
		"burning_thorns":
			_tick_timer += delta
			if _tick_timer >= 0.35:
				_tick_timer -= 0.35
				_effects.tick_burning_thorns(self, pos_a, pos_b)
		"permafrost_shatter":
			_tick_timer += delta
			if _tick_timer >= 0.50:
				_tick_timer -= 0.50
				_effects.tick_permafrost_shatter(self, pos_a, pos_b)
			_hydro_charge_timer += delta
			if _hydro_charge_timer >= 1.2:
				_hydro_charge_timer -= 1.2
				var hydro_pylon := pylon_a if pylon_a.element == ElementalComponent.Element.HYDRO else pylon_b
				if is_instance_valid(hydro_pylon):
					hydro_pylon.add_charge(1)
		"thermal_melt_burst":
			_melt_charge_timer += delta
			if _melt_glow_sprite != null and is_instance_valid(_melt_glow_sprite):
				var charge_ratio := clampf(_melt_charge_timer / 1.2, 0.0, 1.0)
				_melt_glow_sprite.visible = true
				_melt_glow_sprite.position = to_local((pos_a + pos_b) * 0.5)
				var glow_alpha := clampf(lerpf(0.08, 0.28, charge_ratio), 0.0, 0.28)
				_melt_glow_sprite.modulate = Color(1.0, lerpf(0.68, 0.44, charge_ratio), lerpf(0.28, 0.18, charge_ratio), glow_alpha)
				var pulse := 1.0 + 0.08 * sin(_anim_time * 22.0)
				_melt_glow_sprite.scale = Vector2.ONE * (lerpf(62.0, 114.0, charge_ratio) / 64.0) * pulse
			if not _melt_fired and _melt_charge_timer >= 1.2:
				_melt_fired = true
				_effects.execute_thermal_melt_burst(self, pos_a, pos_b, pylon_a, pylon_b)
				return
		"rime_spore_array":
			_tick_timer += delta
			if _tick_timer >= 0.75:
				_tick_timer -= 0.75
				_effects.tick_rime_spore_array(self, pos_a, pos_b)
		"anemo_corridor":
			_effects.pull_toward_corridor(self, pos_a, pos_b, 165.0, delta)
			_tick_timer += delta
			if _tick_timer >= 0.65:
				_tick_timer -= 0.65
				_effects.tick_anemo_corridor(self, pos_a, pos_b, infused_element)
		"same_element_overclock":
			_tick_timer += delta
			if _tick_timer >= 0.45:
				_tick_timer -= 0.45
				_effects.tick_same_element_overclock(self, pos_a, pos_b, infused_element)
		_:
			pass

	if visible and is_inside_tree() and remaining_time > 0.0:
		queue_redraw()


func _draw() -> void:
	if remaining_time <= 0.0:
		return
	PylonBridgeRendererScript.draw_bridge(
		self,
		pylon_a,
		pylon_b,
		recipe_id,
		remaining_time,
		_anim_time,
		_melt_charge_timer,
		infused_element
	)
