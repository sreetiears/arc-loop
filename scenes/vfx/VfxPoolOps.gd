extends RefCounted
## VFX 对象池通用操作：Ring-Buffer 上限复用、挂载/回收与每帧步进。


static func acquire_capped(active_arr: Array, idle_arr: Array, max_cap: int, world: Node2D, factory_script: GDScript) -> Node2D:
	if active_arr.size() >= max_cap:
		while active_arr.size() >= max_cap:
			var oldest := active_arr.pop_front() as Node2D
			if oldest != null and is_instance_valid(oldest) and not oldest.is_queued_for_deletion() and oldest.get_parent() == world:
				oldest.reset_pool_state()
				oldest._vfx_in_idle = false
				active_arr.append(oldest)
				return oldest

	return acquire_uncapped(active_arr, idle_arr, world, factory_script)


static func acquire_uncapped(active_arr: Array, idle_arr: Array, world: Node2D, factory_script: GDScript) -> Node2D:
	var node: Node2D = null
	while not idle_arr.is_empty():
		var cand := idle_arr.pop_back() as Node2D
		if cand != null and is_instance_valid(cand) and not cand.is_queued_for_deletion():
			node = cand
			break

	if node == null:
		node = factory_script.new() as Node2D

	node._vfx_in_idle = false
	attach_to_world(node, world)
	active_arr.append(node)
	return node


static func attach_to_world(node: Node2D, world: Node2D) -> void:
	var p := node.get_parent()
	if p != null and p != world:
		p.remove_child(node)
	if node.get_parent() != world:
		world.add_child(node)
	node._vfx_in_idle = false
	node.visible = true
	node.process_mode = Node.PROCESS_MODE_INHERIT


static func recycle_to_idle(node: Node2D, idle_arr: Array, idle_pool: Node2D) -> void:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	var p := node.get_parent()
	if p != null and p != idle_pool:
		p.remove_child(node)
	if idle_pool != null and is_instance_valid(idle_pool) and node.get_parent() != idle_pool:
		idle_pool.add_child(node)
	node.visible = false
	node.reset_pool_state()
	if not node._vfx_in_idle:
		node._vfx_in_idle = true
		idle_arr.append(node)


static func recycle_active_list(active_arr: Array, idle_arr: Array, idle_pool: Node2D) -> void:
	for item in active_arr:
		var node := item as Node2D
		recycle_to_idle(node, idle_arr, idle_pool)
	active_arr.clear()


static func step_active_list(active_arr: Array, idle_arr: Array, idle_pool: Node2D, dt: float) -> void:
	var write_idx: int = 0
	var count: int = active_arr.size()
	for i in range(count):
		var node := active_arr[i] as Node2D
		if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.step(dt):
			if write_idx != i:
				active_arr[write_idx] = node
			write_idx += 1
		else:
			recycle_to_idle(node, idle_arr, idle_pool)
	if write_idx < count:
		active_arr.resize(write_idx)
