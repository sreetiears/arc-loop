extends Node
## 敌人空间哈希网格（Autoload 单例）：提供 O(1) 位置更新与局部半径/最近邻/AABB 查询，替代全场景组扫描。

const CELL_SIZE: float = 128.0
const INV_CELL_SIZE: float = 1.0 / 128.0
const FAST_LINEAR_THRESHOLD: int = 40
const MAX_GRID_CELLS_FAST: int = 16
const MAX_POOLED_QUERY_BUFS: int = 16
const MAX_RETAINED_BUF_CAP: int = 256

# int cell_key -> Array[Node2D]
var _cells: Dictionary = {}
# int instance_id -> int cell_key
var _node_cell: Dictionary = {}
# 紧凑活跃敌人列表 + O(1) swap-and-pop 索引映射（int instance_id -> int index）
var _active_list: Array[Node2D] = []
var _active_index: Dictionary = {}
var _max_hit_radius: float = 56.0
# 无类型外层数组以兼容 Godot 4，每个元素为 Array[Node2D]
var _free_query_bufs: Array = []
var _query_depth: int = 0
var _peak_query_depth: int = 0


func _exit_tree() -> void:
	_clear_query_buffers()


func acquire_query_buffer() -> Array[Node2D]:
	_query_depth += 1
	if _query_depth > _peak_query_depth:
		_peak_query_depth = _query_depth
	if not _free_query_bufs.is_empty():
		var pooled: Array[Node2D] = _free_query_bufs.pop_back()
		return pooled
	var fresh: Array[Node2D] = []
	return fresh


func release_query_buffer(buf: Array[Node2D]) -> void:
	if _query_depth > 0:
		_query_depth -= 1
	if buf.size() > MAX_RETAINED_BUF_CAP:
		buf.resize(MAX_RETAINED_BUF_CAP)
	if _free_query_bufs.size() < MAX_POOLED_QUERY_BUFS:
		_free_query_bufs.append(buf)


func get_query_depth() -> int:
	return _query_depth


func get_peak_query_depth() -> int:
	return _peak_query_depth


func get_pooled_query_buffer_count() -> int:
	return _free_query_bufs.size()


func reset_query_stats() -> void:
	_peak_query_depth = _query_depth


func _clear_query_buffers() -> void:
	for i in range(_free_query_bufs.size()):
		var buf: Array[Node2D] = _free_query_bufs[i]
		buf.clear()
	_free_query_bufs.clear()
	_query_depth = 0
	_peak_query_depth = 0


static func _cell_key(cx: int, cy: int) -> int:
	return (cx & 0xFFFFFFFF) | (cy << 32)


func _pos_to_cell(pos: Vector2) -> int:
	return (int(floor(pos.x * INV_CELL_SIZE)) & 0xFFFFFFFF) | (int(floor(pos.y * INV_CELL_SIZE)) << 32)


func register_enemy(node: Node2D) -> void:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if node.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	if node is BaseEnemy and (node as BaseEnemy)._is_dying:
		return

	var id: int = node.get_instance_id()
	var pos: Vector2 = node.global_position
	var cell: int = (int(floor(pos.x * INV_CELL_SIZE)) & 0xFFFFFFFF) | (int(floor(pos.y * INV_CELL_SIZE)) << 32)
	update_enemy_radius(node)

	if _node_cell.has(id):
		var old_cell: int = int(_node_cell[id])
		if old_cell == cell:
			if not _active_index.has(id):
				_active_index[id] = _active_list.size()
				_active_list.append(node)
			if _cells.has(cell):
				var existing_bucket: Array[Node2D] = _cells[cell]
				if not existing_bucket.has(node):
					existing_bucket.append(node)
			else:
				var new_bucket: Array[Node2D] = [node]
				_cells[cell] = new_bucket
			return
		_remove_from_cell(node, old_cell)

	_add_to_cell(node, cell)
	_node_cell[id] = cell
	if not _active_index.has(id):
		_active_index[id] = _active_list.size()
		_active_list.append(node)


func unregister_enemy(node: Node2D) -> void:
	if node == null:
		return
	var id: int = node.get_instance_id()
	if _node_cell.has(id):
		var old_cell: int = int(_node_cell[id])
		_remove_from_cell(node, old_cell)
		_node_cell.erase(id)
	if _active_index.has(id):
		var idx: int = int(_active_index[id])
		var last_idx: int = _active_list.size() - 1
		if idx >= 0 and idx <= last_idx:
			if idx != last_idx:
				var last_node: Node2D = _active_list[last_idx]
				_active_list[idx] = last_node
				if last_node != null and is_instance_valid(last_node):
					_active_index[last_node.get_instance_id()] = idx
			_active_list.pop_back()
		_active_index.erase(id)


func update_enemy_position(node: Node2D) -> void:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	var id: int = node.get_instance_id()
	if not _node_cell.has(id):
		register_enemy(node)
		return

	var pos: Vector2 = node.global_position
	var new_cell: int = (int(floor(pos.x * INV_CELL_SIZE)) & 0xFFFFFFFF) | (int(floor(pos.y * INV_CELL_SIZE)) << 32)
	var old_cell: int = int(_node_cell[id])
	if new_cell == old_cell:
		return

	_remove_from_cell(node, old_cell)
	_add_to_cell(node, new_cell)
	_node_cell[id] = new_cell


func update_enemy_radius(node: Node2D) -> void:
	if node is BaseEnemy:
		_max_hit_radius = maxf(_max_hit_radius, (node as BaseEnemy).hit_radius)
	elif node is TestEnemy:
		_max_hit_radius = maxf(_max_hit_radius, (node as TestEnemy).hit_radius)


func get_max_hit_radius() -> float:
	return _max_hit_radius


func query_radius_into(center: Vector2, radius: float, out: Array[Node2D], exclude: Node2D = null) -> int:
	if radius < 0.0 or _active_list.is_empty():
		return 0

	var min_cx: int = int(floor((center.x - radius) * INV_CELL_SIZE))
	var max_cx: int = int(floor((center.x + radius) * INV_CELL_SIZE))
	var min_cy: int = int(floor((center.y - radius) * INV_CELL_SIZE))
	var max_cy: int = int(floor((center.y + radius) * INV_CELL_SIZE))
	var cell_count: int = (max_cx - min_cx + 1) * (max_cy - min_cy + 1)
	var r_sq: float = radius * radius
	var count: int = 0
	var out_size: int = out.size()

	if _active_list.size() <= FAST_LINEAR_THRESHOLD or cell_count > MAX_GRID_CELLS_FAST:
		for n in _active_list:
			if n != exclude and is_instance_valid(n) and n.global_position.distance_squared_to(center) <= r_sq:
				if n.process_mode != Node.PROCESS_MODE_DISABLED and not n.is_queued_for_deletion() and not (n is BaseEnemy and (n as BaseEnemy)._is_dying):
					if count < out_size:
						out[count] = n
					else:
						out.append(n)
						out_size += 1
					count += 1
		return count

	for cy in range(min_cy, max_cy + 1):
		for cx in range(min_cx, max_cx + 1):
			var key: int = (cx & 0xFFFFFFFF) | (cy << 32)
			if not _cells.has(key):
				continue
			var bucket: Array[Node2D] = _cells[key]
			for n in bucket:
				if n != exclude and is_instance_valid(n) and n.global_position.distance_squared_to(center) <= r_sq:
					if n.process_mode != Node.PROCESS_MODE_DISABLED and not n.is_queued_for_deletion() and not (n is BaseEnemy and (n as BaseEnemy)._is_dying):
						if count < out_size:
							out[count] = n
						else:
							out.append(n)
							out_size += 1
						count += 1
	return count


func query_radius(center: Vector2, radius: float, exclude: Node2D = null) -> Array[Node2D]:
	var out: Array[Node2D] = []
	query_radius_into(center, radius, out, exclude)
	return out


func query_nearest(center: Vector2, max_radius: float, exclude: Node2D = null) -> Node2D:
	if max_radius <= 0.0 or _active_list.is_empty():
		return null

	var min_cx: int = int(floor((center.x - max_radius) * INV_CELL_SIZE))
	var max_cx: int = int(floor((center.x + max_radius) * INV_CELL_SIZE))
	var min_cy: int = int(floor((center.y - max_radius) * INV_CELL_SIZE))
	var max_cy: int = int(floor((center.y + max_radius) * INV_CELL_SIZE))
	var cell_count: int = (max_cx - min_cx + 1) * (max_cy - min_cy + 1)
	var best_dist_sq: float = max_radius * max_radius
	var best_node: Node2D = null

	if _active_list.size() <= FAST_LINEAR_THRESHOLD or cell_count > MAX_GRID_CELLS_FAST:
		for n in _active_list:
			if n == exclude or not is_instance_valid(n):
				continue
			var d_sq: float = n.global_position.distance_squared_to(center)
			if d_sq <= best_dist_sq and (best_node == null or d_sq < best_dist_sq):
				if n.process_mode != Node.PROCESS_MODE_DISABLED and not n.is_queued_for_deletion() and not (n is BaseEnemy and (n as BaseEnemy)._is_dying):
					best_dist_sq = d_sq
					best_node = n
		return best_node

	for cy in range(min_cy, max_cy + 1):
		for cx in range(min_cx, max_cx + 1):
			var key: int = (cx & 0xFFFFFFFF) | (cy << 32)
			if not _cells.has(key):
				continue
			var bucket: Array[Node2D] = _cells[key]
			for n in bucket:
				if n == exclude or not is_instance_valid(n):
					continue
				var d_sq: float = n.global_position.distance_squared_to(center)
				if d_sq <= best_dist_sq and (best_node == null or d_sq < best_dist_sq):
					if n.process_mode != Node.PROCESS_MODE_DISABLED and not n.is_queued_for_deletion() and not (n is BaseEnemy and (n as BaseEnemy)._is_dying):
						best_dist_sq = d_sq
						best_node = n
	return best_node


func query_aabb_into(rect: Rect2, out: Array[Node2D]) -> int:
	if _active_list.is_empty():
		return 0

	var min_x: float = minf(rect.position.x, rect.end.x)
	var max_x: float = maxf(rect.position.x, rect.end.x)
	var min_y: float = minf(rect.position.y, rect.end.y)
	var max_y: float = maxf(rect.position.y, rect.end.y)

	var min_cx: int = int(floor(min_x * INV_CELL_SIZE))
	var max_cx: int = int(floor(max_x * INV_CELL_SIZE))
	var min_cy: int = int(floor(min_y * INV_CELL_SIZE))
	var max_cy: int = int(floor(max_y * INV_CELL_SIZE))
	var cell_count: int = (max_cx - min_cx + 1) * (max_cy - min_cy + 1)
	var count: int = 0
	var out_size: int = out.size()

	if _active_list.size() <= FAST_LINEAR_THRESHOLD or cell_count > MAX_GRID_CELLS_FAST:
		for n in _active_list:
			if not is_instance_valid(n):
				continue
			var p: Vector2 = n.global_position
			if p.x >= min_x and p.x <= max_x and p.y >= min_y and p.y <= max_y:
				if n.process_mode != Node.PROCESS_MODE_DISABLED and not n.is_queued_for_deletion() and not (n is BaseEnemy and (n as BaseEnemy)._is_dying):
					if count < out_size:
						out[count] = n
					else:
						out.append(n)
						out_size += 1
					count += 1
		return count

	for cy in range(min_cy, max_cy + 1):
		for cx in range(min_cx, max_cx + 1):
			var key: int = (cx & 0xFFFFFFFF) | (cy << 32)
			if not _cells.has(key):
				continue
			var bucket: Array[Node2D] = _cells[key]
			for n in bucket:
				if not is_instance_valid(n):
					continue
				var p: Vector2 = n.global_position
				if p.x >= min_x and p.x <= max_x and p.y >= min_y and p.y <= max_y:
					if n.process_mode != Node.PROCESS_MODE_DISABLED and not n.is_queued_for_deletion() and not (n is BaseEnemy and (n as BaseEnemy)._is_dying):
						if count < out_size:
							out[count] = n
						else:
							out.append(n)
							out_size += 1
						count += 1
	return count


func query_aabb(rect: Rect2) -> Array[Node2D]:
	var out: Array[Node2D] = []
	query_aabb_into(rect, out)
	return out


func get_active_enemies() -> Array[Node2D]:
	return _active_list.duplicate()


## 仅限严格只读遍历调用（调用方在循环期间绝不可触发 register_enemy 或 unregister_enemy）。
func get_active_enemies_ref() -> Array[Node2D]:
	return _active_list


func get_active_count() -> int:
	return _active_list.size()


func clear() -> void:
	_cells.clear()
	_node_cell.clear()
	_active_list.clear()
	_active_index.clear()
	_max_hit_radius = 56.0
	_clear_query_buffers()


func _add_to_cell(node: Node2D, cell: int) -> void:
	if _cells.has(cell):
		var bucket: Array[Node2D] = _cells[cell]
		bucket.append(node)
	else:
		var bucket: Array[Node2D] = [node]
		_cells[cell] = bucket


func _remove_from_cell(node: Node2D, cell: int) -> void:
	if not _cells.has(cell):
		return
	var bucket: Array[Node2D] = _cells[cell]
	bucket.erase(node)
	if bucket.is_empty():
		_cells.erase(cell)


func _prune_invalid_entries() -> void:
	var kept: Array[Node2D] = []
	_active_index.clear()
	for n in _active_list:
		if n != null and is_instance_valid(n) and not n.is_queued_for_deletion():
			_active_index[n.get_instance_id()] = kept.size()
			kept.append(n)
	_active_list = kept

	var stale_ids: Array[int] = []
	for id_key in _node_cell.keys():
		if not _active_index.has(id_key):
			stale_ids.append(int(id_key))
	for id_val in stale_ids:
		var cell: int = int(_node_cell[id_val])
		if _cells.has(cell):
			var bucket: Array[Node2D] = _cells[cell]
			for i in range(bucket.size() - 1, -1, -1):
				var item: Node2D = bucket[i]
				if item == null or not is_instance_valid(item) or item.is_queued_for_deletion() or item.get_instance_id() == id_val:
					bucket.remove_at(i)
			if bucket.is_empty():
				_cells.erase(cell)
		_node_cell.erase(id_val)
