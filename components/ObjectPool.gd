class_name ObjectPool
extends Node
## 通用多键对象池：支持预热（prewarm）、acquire/release 生命周期钩子与 F3 调试统计。

# key: String -> { "source": Variant, "parent_host": Node, "pooled": Array[Node], "active": Array[Node], "hits": int, "misses": int }
var _pools: Dictionary = {}


func register_pool(key: String, scene_or_script: Variant, prewarm_count: int = 0, parent_host: Node = null) -> void:
	if key.is_empty():
		return

	var resolved_host: Node = parent_host if parent_host != null else self
	if not _pools.has(key):
		_pools[key] = {
			"source": scene_or_script,
			"parent_host": resolved_host,
			"pooled": [],
			"active": [],
			"hits": 0,
			"misses": 0,
		}
	else:
		var entry: Dictionary = _pools[key]
		entry["source"] = scene_or_script
		if parent_host != null:
			entry["parent_host"] = parent_host

	for _i in range(maxi(0, prewarm_count)):
		var node := _instantiate_node(scene_or_script)
		if node == null:
			break
		_mark_pool_meta(node, key)
		node.set_meta("_pool_is_pooled", true)
		node.set_meta("_pool_prewarming", true)
		_attach_node_to_host(node, resolved_host)
		if (
			node.is_in_group("enemies")
			or node.is_in_group("enemy_projectiles")
			or node.is_in_group("dendro_cores")
			or node.is_in_group("fireballs")
			or node is GrassSeed
			or node is BouncingFireball
			or node is DamagePopup
		):
			if node.has_method("on_pool_release"):
				node.call("on_pool_release")
		if node.is_in_group("enemies"):
			node.remove_from_group("enemies")
		if node.is_in_group("enemy_projectiles"):
			node.remove_from_group("enemy_projectiles")
		if node.is_in_group("dendro_cores"):
			node.remove_from_group("dendro_cores")
		if node.is_in_group("fireballs"):
			node.remove_from_group("fireballs")
		_deactivate_node(node)
		node.remove_meta("_pool_prewarming")
		var pooled_arr: Array = _pools[key]["pooled"]
		pooled_arr.append(node)


func acquire(key: String) -> Node:
	if not _pools.has(key):
		push_warning("[ObjectPool] Pool key not registered: %s" % key)
		return null

	var entry: Dictionary = _pools[key]
	var pooled_arr: Array = entry["pooled"]
	var active_arr: Array = entry["active"]
	var node: Node = null

	while not pooled_arr.is_empty():
		var candidate: Variant = pooled_arr.pop_back()
		if candidate is Node and is_instance_valid(candidate) and not (candidate as Node).is_queued_for_deletion():
			node = candidate as Node
			entry["hits"] = int(entry["hits"]) + 1
			break

	if node == null:
		node = _instantiate_node(entry["source"])
		if node == null:
			return null
		entry["misses"] = int(entry["misses"]) + 1
		_mark_pool_meta(node, key)
		node.set_meta("_pool_is_pooled", false)
		var host: Node = entry["parent_host"] as Node
		if host == null or not is_instance_valid(host):
			host = self
			entry["parent_host"] = host
		_attach_node_to_host(node, host)

	_mark_pool_meta(node, key)
	node.set_meta("_pool_is_pooled", false)
	if not active_arr.has(node):
		active_arr.append(node)

	_activate_node(node)
	if node.has_method("on_pool_acquire"):
		node.call("on_pool_acquire")

	return node


func release(key: String, node: Node) -> void:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return

	var resolved_key := key
	if resolved_key.is_empty() and node.has_meta("_pool_key"):
		resolved_key = str(node.get_meta("_pool_key"))
	if not _pools.has(resolved_key):
		return

	# 防止重复 release 同一已入池节点
	if node.has_meta("_pool_is_pooled") and bool(node.get_meta("_pool_is_pooled")):
		return

	var entry: Dictionary = _pools[resolved_key]
	var active_arr: Array = entry["active"]
	var pooled_arr: Array = entry["pooled"]

	active_arr.erase(node)
	_mark_pool_meta(node, resolved_key)
	node.set_meta("_pool_is_pooled", true)
	if node is CanvasItem:
		(node as CanvasItem).visible = false
	if node.has_method("on_pool_release"):
		node.call("on_pool_release")

	if node is CollisionObject2D and node.is_inside_tree():
		call_deferred("_finish_deactivate_if_pooled", node)
	else:
		_deactivate_node(node)

	if not pooled_arr.has(node):
		pooled_arr.append(node)


func release_all(key: String = "") -> void:
	if key.is_empty():
		for k in _pools.keys():
			release_all(str(k))
		return

	if not _pools.has(key):
		return

	var entry: Dictionary = _pools[key]
	var active_copy: Array = (entry["active"] as Array).duplicate()
	for item in active_copy:
		var node := item as Node
		if node != null and is_instance_valid(node):
			release(key, node)
	entry["active"].clear()


func get_stats() -> Dictionary:
	var total_active := 0
	var total_pooled := 0
	var total_hits := 0
	var total_misses := 0
	var by_key: Dictionary = {}

	for k in _pools.keys():
		var entry: Dictionary = _pools[k]
		var active_arr: Array = entry["active"]
		var pooled_arr: Array = entry["pooled"]

		var active_count := 0
		for n in active_arr:
			if n != null and is_instance_valid(n) and not (n as Node).is_queued_for_deletion():
				active_count += 1

		var pooled_count := 0
		for n in pooled_arr:
			if n != null and is_instance_valid(n) and not (n as Node).is_queued_for_deletion():
				pooled_count += 1

		var hits := int(entry["hits"])
		var misses := int(entry["misses"])

		total_active += active_count
		total_pooled += pooled_count
		total_hits += hits
		total_misses += misses

		by_key[str(k)] = {
			"active": active_count,
			"pooled": pooled_count,
			"hits": hits,
			"misses": misses,
		}

	return {
		"total_active": total_active,
		"total_pooled": total_pooled,
		"hits": total_hits,
		"misses": total_misses,
		"by_key": by_key,
	}


func _instantiate_node(scene_or_script: Variant) -> Node:
	var source: Variant = scene_or_script
	if source is String:
		var path := str(source)
		if ResourceLoader.exists(path):
			source = ResourceLoader.load(path)
		else:
			return null

	if source is PackedScene:
		return (source as PackedScene).instantiate()
	if source is GDScript:
		var inst: Variant = (source as GDScript).new()
		if inst is Node:
			return inst as Node
	if source is Script:
		var inst2: Variant = (source as Script).new()
		if inst2 is Node:
			return inst2 as Node
	return null


func _attach_node_to_host(node: Node, host: Node) -> void:
	if node == null or host == null or not is_instance_valid(host):
		return
	if node.get_parent() != host:
		host.add_child(node)


func _mark_pool_meta(node: Node, key: String) -> void:
	node.set_meta("_pool_key", key)
	node.set_meta("_pool_owner", self)


func _finish_deactivate_if_pooled(node: Node) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if not bool(node.get_meta("_pool_is_pooled", false)):
		return
	_deactivate_node(node)


func _activate_node(node: Node) -> void:
	if node is CanvasItem:
		(node as CanvasItem).visible = true
	node.process_mode = Node.PROCESS_MODE_INHERIT
	_set_collision_disabled(node, false)


func _deactivate_node(node: Node) -> void:
	if node is CanvasItem:
		(node as CanvasItem).visible = false
	node.process_mode = Node.PROCESS_MODE_DISABLED
	_set_collision_disabled(node, true)


func _set_collision_disabled(node: Node, disabled: bool) -> void:
	for child in node.get_children():
		if child is CollisionShape2D:
			(child as CollisionShape2D).disabled = disabled
		elif child is CollisionPolygon2D:
			(child as CollisionPolygon2D).disabled = disabled
