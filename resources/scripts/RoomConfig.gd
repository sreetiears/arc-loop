class_name RoomConfig
extends Resource
## 单屏地下城房间布局、野生元素桩与波次刷怪序列配置表（对标 Unity ScriptableObject）。

@export var room_index: int = 1
@export var room_name: String = ""
@export var subtitle: String = ""
@export var tutorial_hint: String = ""
@export var show_floor_guide: bool = false
@export var arena_half_size: Vector2 = Vector2(760.0, 430.0)
@export var wild_pylon_count: int = 2
@export var wild_pylon_elements: Array[int] = []
@export var obstacles: Array[Dictionary] = [] # { "pos": Vector2, "size": Vector2 }
@export var waves: Array[Dictionary] = []     # { "delay": float, "spawns": [{ "enemy_id": String, "count": int }] }
@export var is_boss_room: bool = false
