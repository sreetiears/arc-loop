class_name IcdTracker
extends Node
## 独立元素附着冷却追踪器：遵循标准 2.5s / 3-hit 双计数器规则（按技能源 source_id 独立计时计数）。

@export var icd_duration: float = 2.5
@export var hit_interval: int = 3

# source_id -> { "timer": float, "hit_count": int }
var _records: Dictionary = {}


func _process(delta: float) -> void:
	if _records.is_empty():
		return
	var expired_keys: Array[String] = []
	for key in _records.keys():
		var entry: Dictionary = _records[key]
		entry["timer"] = maxf(0.0, float(entry["timer"]) - delta)
		if float(entry["timer"]) <= 0.0:
			expired_keys.append(key)
	for key in expired_keys:
		_records.erase(key)


func check_and_consume(source_id: String) -> bool:
	## 记录一次命中并返回本次是否允许施加元素附着。
	if not _records.has(source_id):
		_records[source_id] = {
			"timer": icd_duration,
			"hit_count": 1,
		}
		return true

	var entry: Dictionary = _records[source_id]
	if float(entry["timer"]) <= 0.0:
		entry["timer"] = icd_duration
		entry["hit_count"] = 1
		return true

	var next_hits := int(entry["hit_count"]) + 1
	entry["hit_count"] = next_hits
	# 第 1 次触发后，第 2、3 次受冷却阻塞，第 4 次（即跨过 3 次间隔）重新触发并重置计数
	if next_hits > hit_interval:
		entry["hit_count"] = 1
		return true

	return false


func get_debug_info(source_id: String) -> Dictionary:
	if not _records.has(source_id):
		return {"timer": 0.0, "hit_count": 0, "ready": true}
	var entry: Dictionary = _records[source_id]
	var t := float(entry["timer"])
	var h := int(entry["hit_count"])
	return {
		"timer": t,
		"hit_count": h,
		"ready": t <= 0.0 or h >= hit_interval,
	}


func reset_for_pool() -> void:
	_records.clear()
