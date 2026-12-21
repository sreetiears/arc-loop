extends Node
## 双桩共鸣通道管理器：无序规范化查表（零 if-else 嵌套）、同属性直连双端 +1 充能与通道生命周期清理。

const BRIDGE_SCENE_PATH: String = "res://scenes/world/PylonBridge.tscn"
const BRIDGE_SCENE: PackedScene = preload("res://scenes/world/PylonBridge.tscn")

const RECIPES: Dictionary = {
	Vector2i(ElementalComponent.Element.PYRO, ElementalComponent.Element.HYDRO): {
		"id": "vaporize_overload",
		"name": "蒸汽过载走廊",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.PYRO, ElementalComponent.Element.CRYO): {
		"id": "thermal_melt_burst",
		"name": "极温融化震爆",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.PYRO, ElementalComponent.Element.DENDRO): {
		"id": "burning_thorns",
		"name": "烈焰雷棘火墙",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.HYDRO, ElementalComponent.Element.CRYO): {
		"id": "permafrost_shatter",
		"name": "永冻碎冰电网",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.HYDRO, ElementalComponent.Element.DENDRO): {
		"id": "hyperbloom_line",
		"name": "超绽放流水线",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.CRYO, ElementalComponent.Element.DENDRO): {
		"id": "rime_spore_array",
		"name": "凛冬孢子雷阵",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.PYRO, ElementalComponent.Element.ANEMO): {
		"id": "anemo_corridor",
		"name": "染色飓风走廊",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.HYDRO, ElementalComponent.Element.ANEMO): {
		"id": "anemo_corridor",
		"name": "染色飓风走廊",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.CRYO, ElementalComponent.Element.ANEMO): {
		"id": "anemo_corridor",
		"name": "染色飓风走廊",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.DENDRO, ElementalComponent.Element.ANEMO): {
		"id": "anemo_corridor",
		"name": "染色飓风走廊",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.ELECTRO, ElementalComponent.Element.ELECTRO): {
		"id": "same_element_overclock",
		"name": "同频超频通道",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.PYRO, ElementalComponent.Element.PYRO): {
		"id": "same_element_overclock",
		"name": "同频超频通道",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.HYDRO, ElementalComponent.Element.HYDRO): {
		"id": "same_element_overclock",
		"name": "同频超频通道",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.CRYO, ElementalComponent.Element.CRYO): {
		"id": "same_element_overclock",
		"name": "同频超频通道",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.DENDRO, ElementalComponent.Element.DENDRO): {
		"id": "same_element_overclock",
		"name": "同频超频通道",
		"duration": 5.0,
	},
	Vector2i(ElementalComponent.Element.ANEMO, ElementalComponent.Element.ANEMO): {
		"id": "same_element_overclock",
		"name": "同频超频通道",
		"duration": 5.0,
	},
}

var _active_bridges: Dictionary = {}
var _prune_keys: Array[Vector2i] = []


static func normalize_elements(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


static func normalize_pylon_ids(id_a: int, id_b: int) -> Vector2i:
	return Vector2i(mini(id_a, id_b), maxi(id_a, id_b))


func get_recipe(elem_a: int, elem_b: int) -> Dictionary:
	return RECIPES.get(normalize_elements(elem_a, elem_b), {})


func prune_invalid_bridges() -> void:
	if _active_bridges.is_empty():
		return
	for key in _active_bridges:
		var bridge := _active_bridges[key] as PylonBridge
		if not is_instance_valid(bridge) or bridge.is_queued_for_deletion():
			_prune_keys.append(key)
	if not _prune_keys.is_empty():
		for key in _prune_keys:
			_active_bridges.erase(key)
		_prune_keys.clear()


func get_active_bridge_count() -> int:
	prune_invalid_bridges()
	return _active_bridges.size()


func link_pylons(pylon_a: ElementalPylon, pylon_b: ElementalPylon) -> PylonBridge:
	if not is_instance_valid(pylon_a) or not is_instance_valid(pylon_b) or pylon_a == pylon_b:
		return null

	prune_invalid_bridges()

	var pair_key := normalize_pylon_ids(pylon_a.get_instance_id(), pylon_b.get_instance_id())
	if _active_bridges.has(pair_key):
		var existing := _active_bridges[pair_key] as PylonBridge
		if is_instance_valid(existing) and not existing.is_queued_for_deletion():
			existing.refresh(5.0)
			return existing

	var recipe := get_recipe(pylon_a.element, pylon_b.element)
	if recipe.is_empty():
		return null

	if pylon_a.element == pylon_b.element:
		pylon_a.add_charge(1)
		pylon_b.add_charge(1)

	var bridge: PylonBridge = null
	if BRIDGE_SCENE != null:
		bridge = BRIDGE_SCENE.instantiate() as PylonBridge
	if bridge == null:
		bridge = PylonBridge.new()

	var host := _resolve_host(pylon_a)
	if host == null:
		bridge.queue_free()
		return null

	host.add_child(bridge)
	bridge.setup(pylon_a, pylon_b, recipe)

	_active_bridges[pair_key] = bridge
	bridge.tree_exited.connect(_on_bridge_tree_exited.bind(pair_key))
	EventBus.bridge_created.emit(bridge, pylon_a.element, pylon_b.element, str(recipe["id"]))
	return bridge


func _resolve_host(fallback_node: Node) -> Node:
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		return tree.current_scene
	if fallback_node != null and fallback_node.get_parent() != null:
		return fallback_node.get_parent()
	return null


func _on_bridge_tree_exited(pair_key: Vector2i) -> void:
	_active_bridges.erase(pair_key)
