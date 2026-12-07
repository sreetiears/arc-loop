class_name UpgradeData
extends Resource
## 肉鸽三选一升级词条配置表（对标 Unity ScriptableObject）。

@export var id: String = ""
@export var title: String = ""
@export var description: String = ""
@export var portal_category: String = "rope" # "rope" 或 "element_wind"
@export var sub_branch: String = "rope"      # "rope" / "wind" / "element"
@export var accent_color: Color = Color(0.55, 1.85, 3.0, 1.0)
@export var icon_tag: String = "ARC"
@export var stat_modifiers: Dictionary = {}
