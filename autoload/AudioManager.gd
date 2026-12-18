extends Node
## 全局程序化音频引擎：零外部版权资产，确定性 AudioStreamWAV PCM 合成 + 14 路轮转语音池（--headless 安全）。

const SAMPLE_RATE: int = 22050
const MAX_VOICES: int = 14
const KILL_STREAK_WINDOW: float = 2.2
const ELECTRO_TICK_COOLDOWN: float = 0.065
const REACTION_SFX_COOLDOWN: float = 0.045
const AudioSfxSynthesizer := preload("res://autoload/AudioSfxSynthesizer.gd")

var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _voice_cursor: int = 0

var _muted: bool = false
var _master_volume: float = 1.0

var _kill_streak: int = 0
var _kill_streak_timer: float = 0.0
var _last_player_hp: float = -1.0

var _cooldown_durations: Dictionary = {
	"electro_tick": ELECTRO_TICK_COOLDOWN,
}
var _cooldowns: Dictionary = {}
var _reaction_sfx_cooldowns: Dictionary = {}
var _expired_reaction_keys: Array[String] = []

var _total_play_count: int = 0
var _play_counts: Dictionary = {}
var _last_played_sfx: Dictionary = {
	"id": "",
	"pitch": 1.0,
	"voice_index": -1,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_all_streams()
	_init_voice_pool()
	_sync_audio_server()
	_connect_signals()


func _process(delta: float) -> void:
	var unscaled_dt := delta / maxf(Engine.time_scale, 0.02)
	_tick_cooldowns(unscaled_dt)
	_tick_reaction_sfx_cooldowns(unscaled_dt)
	if GameManager != null and GameManager.current_state == GameManager.GameState.PLAYING and not GameManager.is_paused:
		_tick_kill_streak(delta)


func advance_timers(dt: float) -> void:
	if dt <= 0.0:
		return
	_tick_cooldowns(dt)
	_tick_reaction_sfx_cooldowns(dt)
	if GameManager != null and GameManager.current_state == GameManager.GameState.PLAYING and not GameManager.is_paused:
		_tick_kill_streak(dt)


func play_sfx(sfx_id: String, pitch_scale: float = 1.0, volume_db: float = 0.0) -> bool:
	if _muted:
		return false
	if not _streams.has(sfx_id) or _voices.is_empty():
		return false
	if float(_cooldowns.get(sfx_id, 0.0)) > 0.0:
		return false

	if _cooldown_durations.has(sfx_id):
		_cooldowns[sfx_id] = float(_cooldown_durations[sfx_id])

	var voice_idx := _voice_cursor
	_voice_cursor = (_voice_cursor + 1) % MAX_VOICES
	var clamped_pitch := clampf(pitch_scale, 0.25, 4.0)

	var player := _voices[voice_idx]
	player.stop()
	player.stream = _streams[sfx_id] as AudioStreamWAV
	player.pitch_scale = clamped_pitch
	player.volume_db = volume_db
	player.play()

	_last_played_sfx = {
		"id": sfx_id,
		"pitch": clamped_pitch,
		"voice_index": voice_idx,
	}
	_total_play_count += 1
	_play_counts[sfx_id] = int(_play_counts.get(sfx_id, 0)) + 1
	return true


func toggle_mute() -> bool:
	set_muted(not _muted)
	return _muted


func set_muted(muted: bool) -> void:
	var changed := (_muted != muted)
	_muted = muted
	if AudioServer.get_bus_count() > 0:
		AudioServer.set_bus_mute(0, _muted)
	if _muted:
		for p in _voices:
			p.stop()
	if changed and EventBus != null:
		EventBus.audio_mute_changed.emit(_muted)


func is_muted() -> bool:
	return _muted


func set_master_volume(linear: float) -> void:
	_master_volume = clampf(linear, 0.0, 1.0)
	if AudioServer.get_bus_count() > 0:
		var db := -80.0 if _master_volume <= 0.0001 else linear_to_db(_master_volume)
		AudioServer.set_bus_volume_db(0, db)


func get_master_volume() -> float:
	return _master_volume


func get_kill_streak() -> int:
	return _kill_streak


func get_current_kill_pitch() -> float:
	if _kill_streak <= 0:
		return 1.0
	return clampf(1.0 + float(_kill_streak - 1) * 0.05, 1.0, 1.45)


func reset_run_audio() -> void:
	_kill_streak = 0
	_kill_streak_timer = 0.0
	_last_player_hp = -1.0
	_cooldowns.clear()
	_reaction_sfx_cooldowns.clear()
	_expired_reaction_keys.clear()


func reset_state(reset_settings: bool = false) -> void:
	reset_run_audio()
	_total_play_count = 0
	_play_counts.clear()
	_last_played_sfx = {
		"id": "",
		"pitch": 1.0,
		"voice_index": -1,
	}
	_voice_cursor = 0
	for p in _voices:
		p.stop()
	if reset_settings:
		set_muted(false)
		set_master_volume(1.0)


func get_registered_sfx_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in _streams.keys():
		ids.append(str(key))
	ids.sort()
	return ids


func get_last_played_sfx() -> Dictionary:
	return _last_played_sfx.duplicate()


func get_play_count(sfx_id: String = "") -> int:
	if sfx_id.is_empty():
		return _total_play_count
	return int(_play_counts.get(sfx_id, 0))


# ------------------------------------------------------------------------------
# 内部计时与语音池初始化
# ------------------------------------------------------------------------------

func _init_voice_pool() -> void:
	_voices.clear()
	for i in range(MAX_VOICES):
		var player := AudioStreamPlayer.new()
		player.name = "Voice_%d" % i
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.bus = &"Master"
		add_child(player)
		_voices.append(player)


func _sync_audio_server() -> void:
	if AudioServer.get_bus_count() > 0:
		AudioServer.set_bus_mute(0, _muted)
		var db := -80.0 if _master_volume <= 0.0001 else linear_to_db(_master_volume)
		AudioServer.set_bus_volume_db(0, db)


func _tick_cooldowns(dt: float) -> void:
	if dt <= 0.0 or _cooldowns.is_empty():
		return
	var expired: Array[String] = []
	for sfx_id in _cooldowns.keys():
		var next_val := float(_cooldowns[sfx_id]) - dt
		if next_val <= 0.0:
			expired.append(str(sfx_id))
		else:
			_cooldowns[sfx_id] = next_val
	for sfx_id in expired:
		_cooldowns.erase(sfx_id)


func _tick_reaction_sfx_cooldowns(dt: float) -> void:
	if dt <= 0.0 or _reaction_sfx_cooldowns.is_empty():
		return
	_expired_reaction_keys.clear()
	for sfx_key in _reaction_sfx_cooldowns:
		var next_val := float(_reaction_sfx_cooldowns[sfx_key]) - dt
		if next_val <= 0.0:
			_expired_reaction_keys.append(str(sfx_key))
		else:
			_reaction_sfx_cooldowns[sfx_key] = next_val
	for sfx_key in _expired_reaction_keys:
		_reaction_sfx_cooldowns.erase(sfx_key)
	_expired_reaction_keys.clear()


func _tick_kill_streak(dt: float) -> void:
	if dt <= 0.0 or _kill_streak <= 0:
		return
	_kill_streak_timer = maxf(0.0, _kill_streak_timer - dt)
	if _kill_streak_timer <= 0.0:
		_kill_streak = 0


# ------------------------------------------------------------------------------
# EventBus 信号监听与边界防误触
# ------------------------------------------------------------------------------

func _connect_signals() -> void:
	if EventBus == null:
		return
	EventBus.rope_tick_hit.connect(_on_rope_tick_hit)
	EventBus.loop_triggered.connect(_on_loop_triggered)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.reaction_triggered.connect(_on_reaction_triggered)
	EventBus.lunar_bolt_struck.connect(_on_lunar_bolt_struck)
	EventBus.shield_broken.connect(_on_shield_broken)
	EventBus.player_health_changed.connect(_on_player_health_changed)
	EventBus.room_loaded.connect(_on_room_loaded)
	EventBus.game_state_changed.connect(_on_game_state_changed)
	EventBus.pylon_cast.connect(_on_pylon_cast)
	EventBus.pylon_charged.connect(_on_pylon_charged)
	EventBus.bridge_created.connect(_on_bridge_created)
	EventBus.wind_cast.connect(_on_wind_cast)
	EventBus.player_dashed.connect(_on_player_dashed)
	EventBus.rope_cut.connect(_on_rope_cut)
	EventBus.room_cleared.connect(_on_room_cleared)
	EventBus.portal_entered.connect(_on_portal_entered)
	EventBus.upgrade_chosen.connect(_on_upgrade_chosen)
	EventBus.boss_spawned.connect(_on_boss_spawned)


func _on_rope_tick_hit(_world_pos: Vector2, _hit_count: int) -> void:
	play_sfx("electro_tick", randf_range(0.95, 1.08))


func _on_loop_triggered(
	_polygon: PackedVector2Array,
	_quality: float,
	_circularity: float,
	_closure_ratio: float,
	grade: String,
	_multiplier: float,
	_duration: float
) -> void:
	match grade:
		"PERFECT":
			play_sfx("loop_perfect", 1.0, 0.5)
		"GREAT":
			play_sfx("loop_great", 1.0, 0.0)
		_:
			play_sfx("loop_ok", 1.0, -1.0)


func _on_enemy_killed(_world_pos: Vector2) -> void:
	if GameManager == null or GameManager.current_state != GameManager.GameState.PLAYING:
		return
	_kill_streak += 1
	_kill_streak_timer = KILL_STREAK_WINDOW
	play_sfx("kill_chime", get_current_kill_pitch())


func _on_reaction_triggered(_world_pos: Vector2, reaction_id: String, _display_name: String, _color: Color, _target: Node) -> void:
	var sfx_key: String = ""
	var pitch: float = 1.0
	match reaction_id:
		"superconduct", "shatter", "permafrost_shatter", "pylon_cryo_normal", "pylon_cryo_ult":
			sfx_key = "ice_shatter"
		"overload", "pylon_pyro_normal", "pylon_pyro_ult", "thermal_melt_burst", "vaporize", "melt":
			sfx_key = "overload_boom"
		"electro_charged", "pylon_hydro_normal":
			sfx_key = "electro_charged"
		"hyperbloom", "bloom", "pylon_dendro_normal", "pylon_dendro_ult":
			sfx_key = "hyperbloom"
		"swirl", "pylon_anemo_normal", "pylon_anemo_ult":
			sfx_key = "wind_cast"
			pitch = 1.25
		"pylon_hydro_ult":
			sfx_key = "lunar_bolt"
		_:
			return
	if _reaction_sfx_cooldowns.has(sfx_key) and float(_reaction_sfx_cooldowns[sfx_key]) > 0.0:
		return
	_reaction_sfx_cooldowns[sfx_key] = REACTION_SFX_COOLDOWN
	play_sfx(sfx_key, pitch)


func _on_lunar_bolt_struck(_world_pos: Vector2, _damage: float, is_crit: bool) -> void:
	play_sfx("lunar_crit" if is_crit else "lunar_bolt")


func _on_shield_broken(_world_pos: Vector2, _enemy_node: Node, _source_tag: String) -> void:
	play_sfx("ice_shatter", 1.12)


func _on_player_health_changed(current: float, _maximum: float) -> void:
	if _last_player_hp >= 0.0 and current < _last_player_hp - 0.01:
		play_sfx("player_hurt")
	_last_player_hp = current


func _on_room_loaded(_room_index: int, _room_name: String, _is_boss: bool, _is_endless: bool) -> void:
	_last_player_hp = -1.0


func _on_game_state_changed(new_state: int) -> void:
	if GameManager != null and new_state == GameManager.GameState.RESULT:
		play_sfx("victory" if GameManager.run_victory else "defeat")


func _on_pylon_cast(_pylon: Node, _element: int, _active_count: int, _max_count: int) -> void:
	play_sfx("pylon_cast")


func _on_pylon_charged(_pylon: Node, charges: int, _max_charges: int, is_ult: bool) -> void:
	if is_ult:
		play_sfx("pylon_ult")
	else:
		play_sfx("pylon_charge", 1.0 + 0.08 * float(charges))


func _on_bridge_created(_bridge: Node, _elem_a: int, _elem_b: int, _recipe_id: String) -> void:
	play_sfx("bridge_created")


func _on_wind_cast(_origin: Vector2, _dir: Vector2, _infused_element: int) -> void:
	play_sfx("wind_cast")


func _on_player_dashed(_world_pos: Vector2, _dir: Vector2) -> void:
	play_sfx("dash")


func _on_rope_cut(_world_pos: Vector2, _overheat_duration: float) -> void:
	play_sfx("rope_cut")


func _on_room_cleared(_room_index: int) -> void:
	play_sfx("portal_unlock")


func _on_portal_entered(_portal_type: String) -> void:
	play_sfx("portal_enter")


func _on_upgrade_chosen(_upgrade: Resource) -> void:
	play_sfx("upgrade_pick")


func _on_boss_spawned(_boss: Node, _display_name: String, _max_hp: float) -> void:
	play_sfx("boss_spawn")


# ------------------------------------------------------------------------------
# 确定性程序化 AudioStreamWAV (22050 Hz, 16-bit Mono) 合成器
# ------------------------------------------------------------------------------

func _build_all_streams() -> void:
	_streams = AudioSfxSynthesizer.build_all_streams()
