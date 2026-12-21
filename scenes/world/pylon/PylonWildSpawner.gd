extends RefCounted
## 野生元素桩安全点位部署器：避开玩家、传送门、障碍柱体与既有桩点。


const PYLON_SCENE_PATH: String = "res://scenes/world/ElementalPylon.tscn"
const AVOID_DIST_SQ: float = 180.0 * 180.0
const PLACED_DIST_SQ: float = 220.0 * 220.0

static var _cached_pylon_scene: PackedScene = null
static var _pylon_scene_checked: bool = false


static func spawn_wild_pylons_with_config(
	parent: Node,
	count: int,
	half_w: float,
	half_h: float,
	avoid_points: Array,
	obstacle_rects: Array = [],
	element_pool: Array = [],
	fallback_script: GDScript = null
) -> Array:
	var spawned: Array = []
	if parent == null or count <= 0:
		return spawned

	var typed_avoid: Array[Vector2] = []
	for pt in avoid_points:
		if pt is Vector2:
			typed_avoid.append(pt as Vector2)

	var padded_obstacles: Array[Rect2] = []
	for obs in obstacle_rects:
		if obs is Rect2:
			padded_obstacles.append((obs as Rect2).grow(56.0))
		elif obs is Dictionary:
			var d := obs as Dictionary
			var pos_val: Variant = d.get("pos", Vector2.ZERO)
			var size_val: Variant = d.get("size", Vector2.ZERO)
			if pos_val is Vector2 and size_val is Vector2:
				var p := pos_val as Vector2
				var s := size_val as Vector2
				padded_obstacles.append(Rect2(p - s * 0.5, s).grow(56.0))

	var margin := 120.0
	var min_x := -half_w + margin
	var max_x := half_w - margin
	var min_y := -half_h + margin
	var max_y := half_h - margin
	if min_x >= max_x:
		min_x = -half_w * 0.5
		max_x = half_w * 0.5
	if min_y >= max_y:
		min_y = -half_h * 0.5
		max_y = half_h * 0.5

	var chosen_elements: Array[int] = []
	if not element_pool.is_empty():
		var pool_copy: Array[int] = []
		for e in element_pool:
			pool_copy.append(int(e))
		for i in range(count):
			chosen_elements.append(pool_copy[i % pool_copy.size()])
	else:
		var base_pool: Array[int] = [
			ElementalComponent.Element.PYRO,
			ElementalComponent.Element.HYDRO,
			ElementalComponent.Element.CRYO,
			ElementalComponent.Element.DENDRO,
		]
		base_pool.shuffle()
		if count >= 2:
			chosen_elements.append(ElementalComponent.Element.ANEMO)
		for i in range(count - chosen_elements.size()):
			chosen_elements.append(base_pool[i % base_pool.size()])
		chosen_elements.shuffle()

	if not _pylon_scene_checked:
		_pylon_scene_checked = true
		if ResourceLoader.exists(PYLON_SCENE_PATH):
			_cached_pylon_scene = ResourceLoader.load(PYLON_SCENE_PATH) as PackedScene
	var pylon_packed := _cached_pylon_scene
	var placed_positions: Array[Vector2] = []

	for i in range(count):
		var pos := _pick_safe_pylon_position(min_x, max_x, min_y, max_y, typed_avoid, placed_positions, padded_obstacles)
		placed_positions.append(pos)

		var pylon: Node2D = null
		if pylon_packed != null:
			pylon = pylon_packed.instantiate() as Node2D
		if pylon == null and fallback_script != null:
			pylon = fallback_script.new() as Node2D

		if pylon != null:
			parent.add_child(pylon)
			pylon.global_position = pos
			if pylon.has_method("setup"):
				pylon.call("setup", chosen_elements[i], true)
			spawned.append(pylon)

	return spawned


static func _pick_safe_pylon_position(
	min_x: float,
	max_x: float,
	min_y: float,
	max_y: float,
	avoid_points: Array[Vector2],
	placed_positions: Array[Vector2],
	padded_obstacles: Array[Rect2] = []
) -> Vector2:
	var best_pos := Vector2(randf_range(min_x, max_x), randf_range(min_y, max_y))
	var best_min_dist_sq := -1.0

	for _attempt in range(100):
		var candidate := Vector2(randf_range(min_x, max_x), randf_range(min_y, max_y))
		var valid := true
		var min_dist_sq := INF
		for obs_rect in padded_obstacles:
			if obs_rect.has_point(candidate):
				valid = false
				break
		if not valid:
			continue
		for ap in avoid_points:
			var d_sq := candidate.distance_squared_to(ap)
			min_dist_sq = minf(min_dist_sq, d_sq)
			if d_sq < AVOID_DIST_SQ:
				valid = false
		for pp in placed_positions:
			var d_sq := candidate.distance_squared_to(pp)
			min_dist_sq = minf(min_dist_sq, d_sq)
			if d_sq < PLACED_DIST_SQ:
				valid = false
		if valid:
			return candidate
		if min_dist_sq > best_min_dist_sq:
			best_min_dist_sq = min_dist_sq
			best_pos = candidate

	return best_pos
