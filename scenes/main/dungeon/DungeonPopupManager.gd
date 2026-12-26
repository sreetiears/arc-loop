extends RefCounted
## 地下城房间飘字管理器：对象池化获取、同帧同格伤害/反应合并与上限回收。

const MAX_ACTIVE_POPUPS: int = 36
const POPUP_COALESCE_CELL_SIZE: float = 48.0
const HEAVY_REACTION_IDS := {
	"overload": true,
	"shatter": true,
	"permafrost_shatter": true,
	"thermal_melt_burst": true,
	"melt": true,
	"shock_overcap": true,
	"cutter_counter": true,
}

var _active_popups: Array[DamagePopup] = []
var _popup_frame_id: int = -1
var _frame_dmg_popups: Dictionary = {}
var _frame_reaction_cells: Dictionary = {}
var _reaction_id_map: Dictionary = {}
var _next_reaction_id_code: int = 1
var _cached_room: Node2D = null
var _cached_pool: ObjectPool = null


func _reset_popup_frame_cache_if_needed() -> void:
	var frame_id: int = int(Engine.get_process_frames())
	if frame_id != _popup_frame_id:
		_popup_frame_id = frame_id
		_frame_dmg_popups.clear()
		_frame_reaction_cells.clear()


func clear() -> void:
	for p in _active_popups:
		if p != null and is_instance_valid(p):
			p.on_finished = Callable()
	_active_popups.clear()
	_frame_dmg_popups.clear()
	_frame_reaction_cells.clear()
	_popup_frame_id = -1
	_cached_room = null
	_cached_pool = null


func _on_popup_finished(popup: DamagePopup) -> void:
	_active_popups.erase(popup)


func register_active_popup(room: Node2D, popup: DamagePopup) -> void:
	if popup == null or not is_instance_valid(popup) or popup.is_queued_for_deletion():
		return

	var host_in_tree := room.is_inside_tree()
	var write_idx := 0
	for i in range(_active_popups.size()):
		var p := _active_popups[i]
		if (
			p != null
			and is_instance_valid(p)
			and not p.is_queued_for_deletion()
			and (not host_in_tree or p.is_inside_tree())
			and p.visible
			and not bool(p.get_meta("_pool_is_pooled", false))
		):
			_active_popups[write_idx] = p
			write_idx += 1
	if write_idx >= MAX_ACTIVE_POPUPS:
		var evict_count := write_idx - MAX_ACTIVE_POPUPS + 1
		for i in range(evict_count):
			var oldest := _active_popups[i]
			if oldest == null or not is_instance_valid(oldest) or oldest.is_queued_for_deletion():
				continue
			oldest.on_finished = Callable()
			if oldest.has_meta("_frame_dmg_key"):
				var old_key: Variant = oldest.get_meta("_frame_dmg_key")
				if _frame_dmg_popups.get(old_key, null) == oldest:
					_frame_dmg_popups.erase(old_key)
				oldest.remove_meta("_frame_dmg_key")
			if oldest.has_meta("_pool_owner") and oldest.has_meta("_pool_key"):
				var pool := oldest.get_meta("_pool_owner") as ObjectPool
				if pool != null and is_instance_valid(pool):
					pool.release(str(oldest.get_meta("_pool_key")), oldest)
					continue
			oldest.queue_free()
		var keep_count := write_idx - evict_count
		for i in range(keep_count):
			_active_popups[i] = _active_popups[evict_count + i]
		_active_popups.resize(keep_count)
	elif write_idx < _active_popups.size():
		_active_popups.resize(write_idx)

	if popup.has_meta("_frame_dmg_key"):
		popup.remove_meta("_frame_dmg_key")
	popup.on_finished = _on_popup_finished
	if not _active_popups.has(popup):
		_active_popups.append(popup)


static func _make_damage_popup_key(world_pos: Vector2, is_crit: bool, is_lunar: bool) -> int:
	var cx: int = floori(world_pos.x / POPUP_COALESCE_CELL_SIZE)
	var cy: int = floori(world_pos.y / POPUP_COALESCE_CELL_SIZE)
	var flags: int = (1 if is_crit else 0) | (2 if is_lunar else 0)
	return (cx & 0x3FFFFFF) | ((cy & 0x3FFFFFF) << 26) | (flags << 52)


func acquire_popup(room: Node2D) -> DamagePopup:
	if room != _cached_room or _cached_pool == null or not is_instance_valid(_cached_pool):
		_cached_room = room
		_cached_pool = room.get("object_pool") as ObjectPool
	if _cached_pool != null:
		var p := _cached_pool.acquire("damage_popup") as DamagePopup
		if p != null:
			return p
	var fallback := DamagePopup.new()
	room.add_child(fallback)
	return fallback


func on_enemy_damaged(room: Node2D, world_pos: Vector2, amount: float, is_lightning: bool, icd_applied: bool) -> void:
	_reset_popup_frame_cache_if_needed()
	var is_max_shock: bool = bool(EventBus._next_damage_is_max_shock)
	EventBus._next_damage_is_max_shock = false
	var key: int = _make_damage_popup_key(world_pos, false, false)
	if _frame_dmg_popups.has(key):
		var existing := _frame_dmg_popups[key] as DamagePopup
		if (
			existing != null
			and is_instance_valid(existing)
			and not existing.is_queued_for_deletion()
			and existing.visible
			and existing.is_inside_tree()
			and not bool(existing.get_meta("_pool_is_pooled", false))
		):
			existing.add_coalesced_damage(amount, is_lightning, icd_applied, is_max_shock)
			return

	var popup := acquire_popup(room)
	if popup != null:
		popup.setup(world_pos, amount, is_lightning, icd_applied, is_max_shock)
		register_active_popup(room, popup)
		popup.set_meta("_frame_dmg_key", key)
		_frame_dmg_popups[key] = popup


func on_reaction_triggered(room: Node2D, world_pos: Vector2, reaction_id: String, display_name: String, color: Color) -> void:
	_reset_popup_frame_cache_if_needed()
	var cx: int = floori(world_pos.x / POPUP_COALESCE_CELL_SIZE)
	var cy: int = floori(world_pos.y / POPUP_COALESCE_CELL_SIZE)
	var rid_code: int = int(_reaction_id_map.get(reaction_id, 0))
	if rid_code == 0:
		rid_code = _next_reaction_id_code
		_next_reaction_id_code += 1
		_reaction_id_map[reaction_id] = rid_code
	var r_key := Vector3i(cx, cy, rid_code)
	if _frame_reaction_cells.has(r_key):
		return
	_frame_reaction_cells[r_key] = true

	var popup := acquire_popup(room)
	if popup != null:
		var is_heavy := HEAVY_REACTION_IDS.has(reaction_id)
		popup.setup_reaction(world_pos, display_name, color, is_heavy)
		register_active_popup(room, popup)


func on_lunar_bolt_struck(room: Node2D, world_pos: Vector2, damage: float, is_crit: bool) -> void:
	_reset_popup_frame_cache_if_needed()
	var key: int = _make_damage_popup_key(world_pos, is_crit, true)
	if _frame_dmg_popups.has(key):
		var existing := _frame_dmg_popups[key] as DamagePopup
		if (
			existing != null
			and is_instance_valid(existing)
			and not existing.is_queued_for_deletion()
			and existing.visible
			and existing.is_inside_tree()
			and not bool(existing.get_meta("_pool_is_pooled", false))
		):
			existing.add_coalesced_damage(damage, false, false)
			return

	var popup := acquire_popup(room)
	if popup != null:
		popup.setup_lunar(world_pos, damage, is_crit)
		register_active_popup(room, popup)
		popup.set_meta("_frame_dmg_key", key)
		_frame_dmg_popups[key] = popup


func spawn_text_popup(room: Node2D, world_pos: Vector2, text: String, color: Color, is_heavy: bool = false) -> void:
	var popup := acquire_popup(room)
	if popup != null:
		popup.setup_reaction(world_pos, text, color, is_heavy)
		register_active_popup(room, popup)
