class_name IcdTracker
extends Node
## 独立元素附着冷却追踪器：遵循标准 2.5s / 3-hit 双计数器规则（按技能源 source_id 独立计时计数）。

@export var icd_duration: float = 2.5
@export var hit_interval: int = 3

var _manual_time: float = 0.0
var _start_times: Dictionary = {}
var _hit_counts: Dictionary = {}


func _ready() -> void:
	set_process(false)


func _process(delta: float) -> void:
	_manual_time += delta


func _now() -> float:
	var resolver_time := ReactionResolver.sim_time if ReactionResolver != null else 0.0
	return resolver_time + _manual_time


func check_and_consume(source_id: String) -> bool:
	## 记录一次命中并返回本次是否允许施加元素附着。
	var now := _now()
	if not _start_times.has(source_id):
		_start_times[source_id] = now
		_hit_counts[source_id] = 1
		return true

	var elapsed := now - float(_start_times[source_id])
	if elapsed >= icd_duration:
		_start_times[source_id] = now
		_hit_counts[source_id] = 1
		return true

	var next_hits := int(_hit_counts[source_id]) + 1
	_hit_counts[source_id] = next_hits
	# 第 1 次触发后，第 2、3 次受冷却阻塞，第 4 次（即跨过 3 次间隔）重新触发并重置计数
	if next_hits > hit_interval:
		_hit_counts[source_id] = 1
		return true

	return false


func get_debug_info(source_id: String) -> Dictionary:
	if not _start_times.has(source_id):
		return {"timer": 0.0, "hit_count": 0, "ready": true}
	var elapsed := _now() - float(_start_times[source_id])
	var remaining := maxf(0.0, icd_duration - elapsed)
	if remaining <= 0.0:
		return {"timer": 0.0, "hit_count": 0, "ready": true}
	var h := int(_hit_counts.get(source_id, 0))
	return {
		"timer": remaining,
		"hit_count": h,
		"ready": h >= hit_interval,
	}


func clear() -> void:
	reset_for_pool()


func reset_for_pool() -> void:
	_start_times.clear()
	_hit_counts.clear()
	_manual_time = 0.0
	set_process(false)
