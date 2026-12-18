extends Node
## 全局程序化音频引擎：零外部版权资产，确定性 AudioStreamWAV PCM 合成 + 14 路轮转语音池（--headless 安全）。

const SAMPLE_RATE: int = 22050
const MAX_VOICES: int = 14
const KILL_STREAK_WINDOW: float = 2.2
const ELECTRO_TICK_COOLDOWN: float = 0.065
const REACTION_SFX_COOLDOWN: float = 0.045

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
	_streams.clear()
	_streams["electro_tick"] = _synth_electro_tick()
	_streams["loop_ok"] = _synth_loop_thunder(0.24, 150.0, 48.0, 0.25, 101)
	_streams["loop_great"] = _synth_loop_thunder(0.32, 190.0, 44.0, 0.35, 202)
	_streams["loop_perfect"] = _synth_loop_thunder(0.42, 240.0, 38.0, 0.45, 303)
	_streams["kill_chime"] = _synth_kill_chime()
	_streams["ice_shatter"] = _synth_ice_shatter()
	_streams["overload_boom"] = _synth_overload_boom()
	_streams["electro_charged"] = _synth_electro_charged()
	_streams["lunar_bolt"] = _synth_lunar_bolt(false)
	_streams["lunar_crit"] = _synth_lunar_bolt(true)
	_streams["hyperbloom"] = _synth_hyperbloom()
	_streams["wind_cast"] = _synth_wind_cast()
	_streams["pylon_cast"] = _synth_pylon_cast()
	_streams["pylon_charge"] = _synth_pylon_charge()
	_streams["pylon_ult"] = _synth_pylon_ult()
	_streams["bridge_created"] = _synth_bridge_created()
	_streams["dash"] = _synth_dash()
	_streams["rope_cut"] = _synth_rope_cut()
	_streams["player_hurt"] = _synth_player_hurt()
	_streams["portal_unlock"] = _synth_arpeggio([523.25, 659.25, 783.99, 1046.50], 0.075, 0.28)
	_streams["portal_enter"] = _synth_chirp_tone(0.22, 260.0, 720.0, 0.26, 0.02, 0.14)
	_streams["upgrade_pick"] = _synth_arpeggio([587.33, 880.00], 0.09, 0.28)
	_streams["boss_spawn"] = _synth_boss_spawn()
	_streams["victory"] = _synth_arpeggio([523.25, 659.25, 783.99, 1046.50, 1318.51], 0.105, 0.30)
	_streams["defeat"] = _synth_arpeggio([392.00, 349.23, 293.66, 220.00], 0.125, 0.28)
	_streams["ui_move"] = _synth_ui_move()
	_streams["ui_confirm"] = _synth_arpeggio([587.33, 880.0], 0.055, 0.24)


func _post_process_warm(samples: PackedFloat32Array, cutoff_hz: float = 3400.0) -> PackedFloat32Array:
	var count := samples.size()
	if count == 0:
		return samples
	var rc := 1.0 / (TAU * maxf(cutoff_hz, 200.0))
	var dt := 1.0 / float(SAMPLE_RATE)
	var alpha := dt / (rc + dt)
	var lp := 0.0
	var fade_samples := mini(count, int(0.008 * float(SAMPLE_RATE)))
	for i in range(count):
		lp += alpha * (samples[i] - lp)
		var v := tanh(lp)
		if fade_samples > 0 and i >= count - fade_samples:
			v *= float(count - 1 - i) / float(fade_samples)
		samples[i] = v
	return samples


func _create_wav_from_samples(samples: PackedFloat32Array) -> AudioStreamWAV:
	var count := samples.size()
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in range(count):
		var v := clampf(samples[i], -1.0, 1.0)
		var s16 := clampi(int(round(v * 32767.0)), -32768, 32767)
		pcm.encode_s16(i * 2, s16)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	return wav


func _lcg_next(state: int) -> int:
	return (state * 1664525 + 1013904223) & 0xFFFFFFFF


func _lcg_bipolar(state: int) -> float:
	return (float(state & 0xFFFFFFFF) / 2147483648.0) - 1.0


func _adsr(t: float, dur: float, a: float, d: float, s: float, r: float) -> float:
	if t < 0.0 or t >= dur:
		return 0.0
	var rel_start := maxf(0.0, dur - r)
	var env := s
	if a > 0.0 and t < a:
		env = t / a
	elif d > 0.0 and t < a + d:
		env = lerpf(1.0, s, (t - a) / d)
	if r > 0.0 and t >= rel_start:
		var rel_t := (t - rel_start) / r
		env *= maxf(0.0, 1.0 - rel_t)
	return clampf(env, 0.0, 1.0)


func _synth_electro_tick() -> AudioStreamWAV:
	var dur := 0.065
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := 7133
	var phase := 0.0
	var lp_noise := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		lp_noise = lp_noise * 0.72 + white * 0.28
		var freq := lerpf(740.0, 420.0, t / dur)
		phase += TAU * freq / float(SAMPLE_RATE)
		var body := sin(phase + 0.35 * sin(phase * 2.0))
		var env := _adsr(t, dur, 0.006, 0.025, 0.22, 0.03)
		buf[i] = (body * 0.60 + lp_noise * 0.28) * env * 0.24
	return _create_wav_from_samples(_post_process_warm(buf, 2200.0))


func _synth_loop_thunder(dur: float, f_start: float, f_end: float, crack_gain: float, seed_val: int) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := seed_val
	var phase_sub := 0.0
	var phase_hi := 0.0
	var lp_noise := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		lp_noise = lp_noise * 0.80 + white * 0.20
		var f_sub := lerpf(f_start, f_end, pow(u, 0.55))
		var f_hi := lerpf(420.0, 110.0, u)
		phase_sub += TAU * f_sub / float(SAMPLE_RATE)
		phase_hi += TAU * f_hi / float(SAMPLE_RATE)
		var sub := sin(phase_sub)
		var snap := tanh(sin(phase_hi) * 1.8) * exp(-t * 24.0)
		var body_env := _adsr(t, dur, 0.006, 0.12, 0.30, dur * 0.45)
		var crack_env := exp(-t * 14.0)
		buf[i] = (sub * 0.65 * body_env + lp_noise * crack_gain * 0.75 * crack_env + snap * 0.24) * 0.44
	return _create_wav_from_samples(_post_process_warm(buf, 2400.0))


func _synth_kill_chime() -> AudioStreamWAV:
	var dur := 0.14
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var s1 := sin(TAU * 523.25 * t)
		var s2 := sin(TAU * 783.99 * t) * 0.50
		var env := _adsr(t, dur, 0.006, 0.05, 0.35, 0.08)
		buf[i] = (s1 + s2) * 0.20 * env
	return _create_wav_from_samples(_post_process_warm(buf, 2800.0))


func _synth_ice_shatter() -> AudioStreamWAV:
	var dur := 0.22
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := 9941
	var lp_noise := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		lp_noise = lp_noise * 0.65 + white * 0.35
		var shard1 := sin(TAU * 1174.66 * t) * exp(-t * 20.0)
		var shard2 := sin(TAU * 1567.98 * t) * exp(-maxf(0.0, t - 0.025) * 24.0)
		var shard3 := sin(TAU * 2093.00 * t) * exp(-maxf(0.0, t - 0.05) * 28.0)
		var burst := 1.0 if (t < 0.03 or (t > 0.045 and t < 0.075)) else 0.35
		var env := _adsr(t, dur, 0.005, 0.06, 0.35, 0.10) * exp(-t * 10.0)
		buf[i] = (lp_noise * 0.32 * burst + (shard1 * 0.45 + shard2 * 0.35 + shard3 * 0.25) * 0.35) * env * 0.38
	return _create_wav_from_samples(_post_process_warm(buf, 3200.0))


func _synth_overload_boom() -> AudioStreamWAV:
	var dur := 0.28
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := 4411
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		lp = lp * 0.84 + white * 0.16
		var freq := lerpf(160.0, 42.0, pow(t / dur, 0.5))
		phase += TAU * freq / float(SAMPLE_RATE)
		var punch := tanh(sin(phase) * 1.6)
		var env := _adsr(t, dur, 0.006, 0.09, 0.35, 0.16)
		buf[i] = (punch * 0.65 + lp * 0.40 * exp(-t * 10.0)) * env * 0.44
	return _create_wav_from_samples(_post_process_warm(buf, 2200.0))


func _synth_electro_charged() -> AudioStreamWAV:
	var dur := 0.09
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := 2287
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		lp = lp * 0.72 + white * 0.28
		var freq := 540.0 + 180.0 * sin(TAU * 36.0 * t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := _adsr(t, dur, 0.005, 0.03, 0.35, 0.04)
		buf[i] = (sin(phase) * 0.60 + lp * 0.24) * env * 0.28
	return _create_wav_from_samples(_post_process_warm(buf, 2600.0))


func _synth_lunar_bolt(is_crit: bool) -> AudioStreamWAV:
	var dur := 0.32 if is_crit else 0.28
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := 5519 if is_crit else 5517
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		lp = lp * 0.76 + white * 0.24
		var freq := lerpf(880.0, 110.0, pow(u, 0.45))
		phase += TAU * freq / float(SAMPLE_RATE)
		var bolt := (sin(phase) * 0.65 + sin(phase * 2.0) * 0.15) + lp * 0.25 * exp(-t * 16.0)
		var shimmer := 0.0
		if is_crit:
			var shimmer_atk := minf(1.0, t / 0.015)
			shimmer = (sin(TAU * 1046.50 * t) * 0.30 + sin(TAU * 1567.98 * t) * 0.22) * shimmer_atk * exp(-t * 8.0)
		var env := _adsr(t, dur, 0.005, 0.08, 0.30, 0.14)
		buf[i] = (bolt * env + shimmer) * 0.36
	return _create_wav_from_samples(_post_process_warm(buf, 3000.0))


func _synth_hyperbloom() -> AudioStreamWAV:
	var dur := 0.16
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := lerpf(330.0, 880.0, pow(t / dur, 0.7))
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := _adsr(t, dur, 0.006, 0.05, 0.40, 0.08)
		buf[i] = (sin(phase) * 0.75 + sin(phase * 2.0) * 0.15) * env * 0.32
	return _create_wav_from_samples(_post_process_warm(buf, 3000.0))


func _synth_wind_cast() -> AudioStreamWAV:
	var dur := 0.24
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := 3191
	var lp := 0.0
	var hp := 0.0
	var prev_in := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		var alpha := lerpf(0.14, 0.40, sin(PI * u))
		lp = lp + alpha * (white - lp)
		hp = 0.80 * (hp + lp - prev_in)
		prev_in = lp
		var env := _adsr(t, dur, 0.03, 0.07, 0.55, 0.12)
		buf[i] = hp * env * 0.40
	return _create_wav_from_samples(_post_process_warm(buf, 2600.0))


func _synth_pylon_cast() -> AudioStreamWAV:
	var dur := 0.12
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := lerpf(380.0, 180.0, t / dur)
		phase += TAU * freq / float(SAMPLE_RATE)
		var click := sin(TAU * 660.0 * t) * exp(-t * 55.0)
		var env := _adsr(t, dur, 0.005, 0.04, 0.25, 0.06)
		buf[i] = (sin(phase) * 0.68 * env + click * 0.28) * 0.36
	return _create_wav_from_samples(_post_process_warm(buf, 2600.0))


func _synth_pylon_charge() -> AudioStreamWAV:
	var dur := 0.10
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var s := sin(TAU * 440.0 * t) * 0.75 + sin(TAU * 880.0 * t) * 0.22
		var env := _adsr(t, dur, 0.006, 0.03, 0.30, 0.05)
		buf[i] = s * env * 0.26
	return _create_wav_from_samples(_post_process_warm(buf, 2800.0))


func _synth_pylon_ult() -> AudioStreamWAV:
	var dur := 0.36
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := 8821
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		lp = lp * 0.78 + white * 0.22
		var freq := lerpf(150.0, 58.0, t / dur)
		phase += TAU * freq / float(SAMPLE_RATE)
		var chord := (sin(TAU * 440.0 * t) + sin(TAU * 659.25 * t) * 0.8 + sin(TAU * 880.0 * t) * 0.5) * 0.20
		var sub := sin(phase) * 0.55
		var env := _adsr(t, dur, 0.008, 0.10, 0.45, 0.18)
		buf[i] = (sub + chord + lp * 0.20 * exp(-t * 14.0)) * env * 0.38
	return _create_wav_from_samples(_post_process_warm(buf, 2800.0))


func _synth_bridge_created() -> AudioStreamWAV:
	var dur := 0.24
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var f1 := sin(TAU * 440.0 * t)
		var f2 := sin(TAU * 659.25 * t)
		var f3 := sin(TAU * 880.0 * t) * minf(1.0, maxf(0.0, (t - 0.05) / 0.015))
		var env := _adsr(t, dur, 0.01, 0.07, 0.50, 0.12)
		buf[i] = (f1 * 0.40 + f2 * 0.34 + f3 * 0.24) * env * 0.30
	return _create_wav_from_samples(_post_process_warm(buf, 3000.0))


func _synth_dash() -> AudioStreamWAV:
	var dur := 0.11
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := 6011
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		lp = lp * 0.74 + white * 0.26
		var freq := lerpf(640.0, 200.0, t / dur)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := _adsr(t, dur, 0.006, 0.04, 0.25, 0.05)
		buf[i] = (sin(phase) * 0.50 + lp * 0.28) * env * 0.30
	return _create_wav_from_samples(_post_process_warm(buf, 2400.0))


func _synth_rope_cut() -> AudioStreamWAV:
	var dur := 0.22
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := lerpf(480.0, 130.0, t / dur)
		phase += TAU * freq / float(SAMPLE_RATE)
		var warm_buzz := tanh((sin(phase) + 0.30 * sin(phase * 2.0) + 0.10 * sin(phase * 3.0)) * 1.4)
		var env := _adsr(t, dur, 0.006, 0.06, 0.35, 0.11)
		buf[i] = warm_buzz * env * 0.28
	return _create_wav_from_samples(_post_process_warm(buf, 2200.0))


func _synth_player_hurt() -> AudioStreamWAV:
	var dur := 0.20
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := lerpf(180.0, 65.0, t / dur)
		phase += TAU * freq / float(SAMPLE_RATE)
		var thud := tanh((sin(phase) + 0.25 * sin(phase * 2.0)) * 1.6)
		var env := _adsr(t, dur, 0.006, 0.06, 0.35, 0.10)
		buf[i] = thud * env * 0.36
	return _create_wav_from_samples(_post_process_warm(buf, 1800.0))


func _synth_boss_spawn() -> AudioStreamWAV:
	var dur := 0.45
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := lerpf(85.0, 150.0, t / dur)
		phase += TAU * freq / float(SAMPLE_RATE)
		var brass := tanh((sin(phase) + 0.35 * sin(phase * 2.0)) * 1.7)
		var pulse := sin(TAU * 220.0 * t) * (0.5 + 0.5 * sin(TAU * 8.0 * t))
		var env := _adsr(t, dur, 0.02, 0.10, 0.60, 0.18)
		buf[i] = (brass * 0.55 + pulse * 0.28) * env * 0.36
	return _create_wav_from_samples(_post_process_warm(buf, 2000.0))


func _synth_ui_move() -> AudioStreamWAV:
	var dur := 0.05
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := _adsr(t, dur, 0.004, 0.02, 0.20, 0.02)
		buf[i] = sin(TAU * 620.0 * t) * env * 0.20
	return _create_wav_from_samples(_post_process_warm(buf, 2800.0))


func _synth_chirp_tone(dur: float, f0: float, f1: float, gain: float, attack: float, release: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := lerpf(f0, f1, t / dur)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := _adsr(t, dur, attack, 0.04, 0.55, release)
		buf[i] = sin(phase) * env * gain
	return _create_wav_from_samples(_post_process_warm(buf, 2800.0))


func _synth_arpeggio(freqs: Array, step_dur: float, gain: float) -> AudioStreamWAV:
	var total_dur := step_dur * float(freqs.size()) + 0.08
	var n := int(total_dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for idx in range(freqs.size()):
		var f := float(freqs[idx])
		var start_t := float(idx) * step_dur
		var note_dur := step_dur + 0.08
		var start_i := int(start_t * SAMPLE_RATE)
		var end_i := mini(n, int((start_t + note_dur) * SAMPLE_RATE))
		for i in range(start_i, end_i):
			var local_t := float(i - start_i) / float(SAMPLE_RATE)
			var env := _adsr(local_t, note_dur, 0.006, 0.04, 0.40, 0.06)
			var sample := (sin(TAU * f * local_t) * 0.80 + sin(TAU * f * 2.0 * local_t) * 0.12) * env * gain
			buf[i] = clampf(buf[i] + sample, -1.0, 1.0)
	return _create_wav_from_samples(_post_process_warm(buf, 3200.0))
