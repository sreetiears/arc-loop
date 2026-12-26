extends Node
## 全局信号总线：用于彻底解耦底层雷绳、伤害逻辑、元素反应、UI 调试面板与相机震屏/顿帧。

signal rope_updated(node_count: int, max_nodes: int, turning_deg: float, min_gap: float)
signal loop_triggered(
	polygon: PackedVector2Array,
	quality: float,
	circularity: float,
	closure_ratio: float,
	grade: String,
	multiplier: float,
	duration: float
)
signal enemy_damaged(world_pos: Vector2, amount: float, is_lightning: bool, icd_applied: bool)
signal enemy_killed(world_pos: Vector2)
signal camera_shake_requested(intensity: float, duration: float)
signal hitstop_requested(time_scale: float, duration: float)
signal rope_mode_changed(hold_mode: bool)

# Stage 2 新增信号契约
signal reaction_triggered(world_pos: Vector2, reaction_id: String, display_name: String, color: Color, target: Node)
signal lunar_bolt_struck(world_pos: Vector2, damage: float, is_crit: bool)
signal pylon_element_changed(element: int)
signal pylon_cast(pylon: Node, element: int, active_count: int, max_count: int)
signal pylon_charged(pylon: Node, charges: int, max_charges: int, is_ultimate: bool)
signal bridge_created(bridge: Node, elem_a: int, elem_b: int, recipe_id: String)
signal wind_cast(origin: Vector2, dir: Vector2, infused_element: int)
signal pause_toggled(paused: bool)
signal god_mode_changed(enabled: bool)
signal debug_skip_requested

# Stage 3 新增信号契约
signal rope_cut(world_pos: Vector2, overheat_duration: float)
signal player_health_changed(current: float, maximum: float)
signal player_died
signal room_loaded(room_index: int, room_name: String, is_boss: bool, is_endless: bool)
signal room_cleared(room_index: int)
signal portal_entered(portal_type: String)
signal upgrade_chosen(upgrade: Resource)
signal boss_spawned(boss: Node, display_name: String, max_hp: float)
signal boss_health_changed(current: float, maximum: float, shield_element: int)
signal boss_defeated
signal game_state_changed(new_state: int)

# Stage 4 新增信号契约
signal rope_tick_hit(world_pos: Vector2, hit_count: int)
signal player_dashed(world_pos: Vector2, dir: Vector2)
signal audio_mute_changed(muted: bool)
signal shield_broken(world_pos: Vector2, enemy_node: Node, source_tag: String)

# Stage 5 打击感卡肉与爆发特写契约
signal impact_hitstop_requested(world_pos: Vector2, tier: int, accent_color: Color, radius: float, direction: Vector2)
signal impact_hitstop_triggered(world_pos: Vector2, tier: int, accent_color: Color, radius: float, direction: Vector2, freeze_dur: float, recover_dur: float)
signal cinematic_closeup_requested(world_pos: Vector2, zoom_mult: float, time_scale: float, duration: float, priority: int, accent_color: Color, label: String)
signal cinematic_closeup_started(world_pos: Vector2, zoom_mult: float, time_scale: float, duration: float, priority: int, accent_color: Color, label: String)

# Release Polish 新增信号与瞬态标记契约
signal shock_overcapped(world_pos: Vector2, enemy_node: Node)
signal phase_overload_triggered(world_pos: Vector2, dir: Vector2)
signal keybinds_changed
signal screen_shake_scale_changed(scale: float)
signal cinematic_zoom_changed(enabled: bool)
signal hud_compact_changed(compact: bool)
signal master_volume_changed(volume: float)

var _next_damage_is_max_shock: bool = false
