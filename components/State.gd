class_name State
extends Node
## 节点式有限状态机基类状态（对标 Unity/C# 架构规范）。

var state_machine: StateMachine = null
var actor: Node = null


func enter(_msg: Dictionary = {}) -> void:
	pass


func exit() -> void:
	pass


func update(_delta: float) -> void:
	pass


func physics_update(_delta: float) -> void:
	pass
