class_name ObjectPool
extends Node
## 通用多键对象池：支持预热（prewarm）、acquire/release 生命周期钩子与 F3 调试统计。

# key: String -> { "source": Variant, "parent_host": Node, "pooled": Array[Node], "active": Array[Node], "active_idx": Dictionary, "hits": int, "misses": int }
var _pools: Dictionary = {}

const _PREWARM_GROUPS: Array[String] = [
	"enemies",
	"enemy_projectiles",
	"dendro_cores",
	"fireballs",
	"wind_fields",
	"hazard_zones",
]


func has_pool(key: String) -> bool:
	return _pools.has(key)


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
			"active_idx": {},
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
		# Keep MockPoolItem (has on_pool_release without reset_for_pool) untouched during prewarm.
		if (
			node.has_method("reset_for_pool")
			or node is WindField
			or node is ElementalHazardZone
			or node is GrassSeed
			or node is BouncingFireball
			or node is DamagePopup
			or node.is_in_group("enemies")
			or node.is_in_group("enemy_projectiles")
			or node.is_in_group("dendro_cores")
			or node.is_in_group("fireballs")
			or node.is_in_group("wind_fields")
			or node.is_in_group("hazard_zones")
		):
			if node.has_method("on_pool_release"):
				node.call("on_pool_release")
		for grp in _PREWARM_GROUPS:
			if node.is_in_group(grp):
				node.remove_from_group(grp)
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
	var active_idx: Dictionary = entry["active_idx"]
	var node: Node = null

	while not pooled_arr.is_empty():
		var candidate: Variant = pooled_arr.pop_back()
		if candidate != null and is_instance_valid(candidate) and candidate is Node:
			var cand_node := candidate as Node
			if not cand_node.is_queued_for_deletion():
				node = cand_node
				entry["hits"] = int(entry["hits"]) + 1
				break

	if node == null:
		node = _instantiate_node(entry["source"])
		if node == null:
			return null
		entry["misses"] = int(entry["misses"]) + 1
		_mark_pool_meta(node, key)
		node.set_meta("_pool_is_pooled", false)
		var host_var: Variant = entry["parent_host"]
		var host: Node = null
		if host_var != null and is_instance_valid(host_var) and host_var is Node:
			host = host_var as Node
		else:
			host = self
			entry["parent_host"] = host
		_attach_node_to_host(node, host)

	_mark_pool_meta(node, key)
	node.set_meta("_pool_is_pooled", false)
	var nid := node.get_instance_id()
	if not active_idx.has(nid):
		active_idx[nid] = active_arr.size()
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
	if bool(node.get_meta("_pool_is_pooled", false)):
		return

	var entry: Dictionary = _pools[resolved_key]
	var active_arr: Array = entry["active"]
	var active_idx: Dictionary = entry["active_idx"]
	var pooled_arr: Array = entry["pooled"]

	var nid := node.get_instance_id()
	if active_idx.has(nid):
		while not active_arr.is_empty():
			var back_var: Variant = active_arr[active_arr.size() - 1]
			if back_var == null or not is_instance_valid(back_var):
				active_arr.pop_back()
			else:
				break
		var idx := int(active_idx[nid])
		var last_idx := active_arr.size() - 1
		if idx >= 0 and idx <= last_idx:
			if idx != last_idx:
				var tail_var: Variant = active_arr[last_idx]
				if tail_var != null and is_instance_valid(tail_var) and tail_var is Node:
					var tail_node := tail_var as Node
					active_arr[idx] = tail_node
					active_idx[tail_node.get_instance_id()] = idx
			active_arr.pop_back()
		active_idx.erase(nid)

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

	if bool(node.get_meta("_pool_is_pooled", false)):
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
		if item != null and is_instance_valid(item) and item is Node:
			var node := item as Node
			release(key, node)
	(entry["active"] as Array).clear()
	(entry["active_idx"] as Dictionary).clear()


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
			if n != null and is_instance_valid(n) and n is Node and not (n as Node).is_queued_for_deletion():
				active_count += 1

		var pooled_count := 0
		for n in pooled_arr:
			if n != null and is_instance_valid(n) and n is Node and not (n as Node).is_queued_for_deletion():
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
