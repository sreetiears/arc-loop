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
@export var body_color: Color = Color(2.2, 0.32, 0.42, 0.95)
@export var outline_color: Color = Color(2.8, 0.75, 0.85, 1.0)
@export var score_value: int = 100
@export var is_boss: bool = false
