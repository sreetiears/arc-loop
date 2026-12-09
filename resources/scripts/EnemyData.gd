class_name EnemyData
extends Resource
## 敌人数值与几何外观配置表（对标 Unity ScriptableObject）。

@export var id: String = ""
@export var display_name: String = ""
@export var max_health: float = 160.0
@export var move_speed: float = 95.0
@export var hit_radius: float = 18.0
@export var contact_damage: float = 14.0
@export var shield_damage_reduction: float = 0.0
@export var base_electro_res: float = 0.10
@export var knockback_resistance: float = 0.0
@export var body_color: Color = Color(0.88, 0.26, 0.34, 0.95)
@export var outline_color: Color = Color(1.0, 0.62, 0.68, 1.0)
@export var score_value: int = 100
@export var is_boss: bool = false
