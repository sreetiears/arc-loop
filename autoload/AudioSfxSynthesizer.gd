extends RefCounted
## 确定性程序化 AudioStreamWAV (22050 Hz, 16-bit Mono) 合成器。

const SAMPLE_RATE: int = 22050


static func build_all_streams() -> Dictionary:
	var streams: Dictionary = {}
	streams["electro_tick"] = _synth_electro_tick()
	streams["loop_ok"] = _synth_loop_thunder(0.24, 150.0, 48.0, 0.25, 101)
	streams["loop_great"] = _synth_loop_thunder(0.32, 190.0, 44.0, 0.35, 202)
	streams["loop_perfect"] = _synth_loop_thunder(0.42, 240.0, 38.0, 0.45, 303)
	streams["kill_chime"] = _synth_kill_chime()
	streams["ice_shatter"] = _synth_ice_shatter()
	streams["overload_boom"] = _synth_overload_boom()
	streams["electro_charged"] = _synth_electro_charged()
	streams["lunar_bolt"] = _synth_lunar_bolt(false)
	streams["lunar_crit"] = _synth_lunar_bolt(true)
	streams["hyperbloom"] = _synth_hyperbloom()
	streams["wind_cast"] = _synth_wind_cast()
	streams["pylon_cast"] = _synth_pylon_cast()
	streams["pylon_charge"] = _synth_pylon_charge()
	streams["pylon_ult"] = _synth_pylon_ult()
	streams["bridge_created"] = _synth_bridge_created()
	streams["dash"] = _synth_dash()
	streams["rope_cut"] = _synth_rope_cut()
	streams["player_hurt"] = _synth_player_hurt()
	streams["portal_unlock"] = _synth_arpeggio([523.25, 659.25, 783.99, 1046.50], 0.075, 0.28)
	streams["portal_enter"] = _synth_chirp_tone(0.22, 260.0, 720.0, 0.26, 0.02, 0.14)
	streams["upgrade_pick"] = _synth_arpeggio([587.33, 880.00], 0.09, 0.28)
	streams["boss_spawn"] = _synth_boss_spawn()
	streams["victory"] = _synth_arpeggio([523.25, 659.25, 783.99, 1046.50, 1318.51], 0.105, 0.30)
	streams["defeat"] = _synth_arpeggio([392.00, 349.23, 293.66, 220.00], 0.125, 0.28)
	streams["ui_move"] = _synth_ui_move()
	streams["ui_confirm"] = _synth_arpeggio([587.33, 880.0], 0.055, 0.24)
	streams["impact_crunch"] = _synth_impact_crunch()
	streams["closeup_whoosh"] = _synth_closeup_whoosh()
	streams["pylon_latch"] = _synth_pylon_latch()
	streams["phase_overload"] = _synth_phase_overload()
	streams["thunder_crack"] = _synth_thunder_crack()
	streams["thunder_finisher"] = _synth_thunder_finisher()
	streams["shock_overcap"] = _synth_shock_overcap()
	streams["cutter_spark"] = _synth_cutter_spark()
	return streams


static func build_ambient_loops() -> Dictionary:
	var loops: Dictionary = {}
	loops["ambient_explore"] = _synth_ambient_explore()
	loops["ambient_intense"] = _synth_ambient_intense()
	return loops


static func _post_process_warm(samples: PackedFloat32Array, cutoff_hz: float = 3400.0) -> PackedFloat32Array:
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


static func _create_wav_from_samples(samples: PackedFloat32Array) -> AudioStreamWAV:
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


static func _lcg_next(state: int) -> int:
	return (state * 1664525 + 1013904223) & 0xFFFFFFFF


static func _lcg_bipolar(state: int) -> float:
	return (float(state & 0xFFFFFFFF) / 2147483648.0) - 1.0


static func _adsr(t: float, dur: float, a: float, d: float, s: float, r: float) -> float:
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


static func _synth_electro_tick() -> AudioStreamWAV:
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


static func _synth_loop_thunder(dur: float, f_start: float, f_end: float, crack_gain: float, seed_val: int) -> AudioStreamWAV:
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


static func _synth_kill_chime() -> AudioStreamWAV:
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


static func _synth_ice_shatter() -> AudioStreamWAV:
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


static func _synth_overload_boom() -> AudioStreamWAV:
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


static func _synth_electro_charged() -> AudioStreamWAV:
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


static func _synth_lunar_bolt(is_crit: bool) -> AudioStreamWAV:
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


static func _synth_hyperbloom() -> AudioStreamWAV:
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


static func _synth_wind_cast() -> AudioStreamWAV:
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


static func _synth_pylon_cast() -> AudioStreamWAV:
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


static func _synth_pylon_charge() -> AudioStreamWAV:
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


static func _synth_pylon_ult() -> AudioStreamWAV:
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


static func _synth_bridge_created() -> AudioStreamWAV:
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


static func _synth_dash() -> AudioStreamWAV:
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


static func _synth_rope_cut() -> AudioStreamWAV:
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


static func _synth_player_hurt() -> AudioStreamWAV:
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


static func _synth_boss_spawn() -> AudioStreamWAV:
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


static func _synth_ui_move() -> AudioStreamWAV:
	var dur := 0.05
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := _adsr(t, dur, 0.004, 0.02, 0.20, 0.02)
		buf[i] = sin(TAU * 620.0 * t) * env * 0.20
	return _create_wav_from_samples(_post_process_warm(buf, 2800.0))


static func _synth_chirp_tone(dur: float, f0: float, f1: float, gain: float, attack: float, release: float) -> AudioStreamWAV:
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


static func _synth_arpeggio(freqs: Array, step_dur: float, gain: float) -> AudioStreamWAV:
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


static func _synth_impact_crunch() -> AudioStreamWAV:
	var dur := 0.15
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := 9187
	var hp_prev := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		# 低频次声重击（115Hz -> 34Hz）
		var sub_freq := lerpf(115.0, 34.0, pow(u, 0.55))
		phase += TAU * sub_freq / float(SAMPLE_RATE)
		var sub_env := exp(-t * 22.0) * minf(1.0, t / 0.004)
		var sub_body := tanh(sin(phase) * 1.9) * sub_env * 0.68
		# 0.025s 高频清脆碎裂瞬态
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		var hp_noise := white - hp_prev * 0.85
		hp_prev = white
		var crack_env := exp(-t * 110.0) if t < 0.04 else 0.0
		var crack := hp_noise * crack_env * 0.48
		buf[i] = clampf(sub_body + crack, -1.0, 1.0)
	return _create_wav_from_samples(_post_process_warm(buf, 2600.0))


static func _synth_closeup_whoosh() -> AudioStreamWAV:
	var dur := 0.46
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := 4271
	var lp := 0.0
	var bp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		# 电影感低频下潜（88Hz -> 32Hz）
		var sub_freq := lerpf(88.0, 32.0, pow(u, 0.72))
		phase += TAU * sub_freq / float(SAMPLE_RATE)
		var sub_env := _adsr(t, dur, 0.045, 0.14, 0.52, 0.16)
		var sub_tone := sin(phase) * sub_env * 0.44
		# 带通滤波空气抽吸扫频
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		var sweep := lerpf(0.06, 0.34, sin(clampf(u, 0.0, 1.0) * PI))
		lp = lp * (1.0 - sweep) + white * sweep
		bp = bp * 0.82 + (white - lp) * 0.18
		var air_env := _adsr(t, dur, 0.055, 0.12, 0.38, 0.18)
		var air := (lp * 0.70 + bp * 0.45) * air_env * 0.46
		buf[i] = clampf(sub_tone + air, -1.0, 1.0)
	return _create_wav_from_samples(_post_process_warm(buf, 1900.0))


static func _synth_pylon_latch() -> AudioStreamWAV:
	var dur := 0.075
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := 7541
	var hp_prev := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		var hp := white - hp_prev * 0.88
		hp_prev = white
		var latch_freq := lerpf(1680.0, 980.0, pow(u, 0.45))
		phase += TAU * latch_freq / float(SAMPLE_RATE)
		var ping := (sin(TAU * 1320.0 * t) * 0.55 + sin(TAU * 1980.0 * t) * 0.35) * exp(-t * 42.0)
		var click := (sin(phase) * 0.50 + hp * 0.45) * exp(-t * 72.0)
		var env := minf(1.0, t / 0.002)
		buf[i] = clampf((ping * 0.45 + click * 0.55) * env * 0.42, -1.0, 1.0)
	return _create_wav_from_samples(_post_process_warm(buf, 4200.0))


static func _synth_phase_overload() -> AudioStreamWAV:
	var dur := 0.18
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := 8123
	var hp_prev := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		var hp := white - hp_prev * 0.86
		hp_prev = white
		var sweep_freq := lerpf(660.0, 1320.0, pow(u, 0.65))
		phase += TAU * sweep_freq / float(SAMPLE_RATE)
		var mod_idx := 1.4 * exp(-t * 24.0)
		var chime := sin(TAU * 880.0 * t + mod_idx * sin(TAU * 1320.0 * t)) * exp(-t * 14.0)
		var sweep := sin(phase) * 0.45 * _adsr(t, dur, 0.004, 0.05, 0.35, 0.08)
		var snap := hp * exp(-t * 75.0) * 0.40
		var env := minf(1.0, t / 0.003)
		buf[i] = clampf((chime * 0.52 + sweep + snap) * env * 0.42, -1.0, 1.0)
	return _create_wav_from_samples(_post_process_warm(buf, 3800.0))


static func _synth_thunder_crack() -> AudioStreamWAV:
	var dur := 0.13
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := 3391
	var lp := 0.0
	var hp_prev := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		lp = lp * 0.62 + white * 0.38
		var hp := lp - hp_prev * 0.72
		hp_prev = lp
		var freq := lerpf(680.0, 190.0, pow(u, 0.5))
		phase += TAU * freq / float(SAMPLE_RATE)
		var whip := tanh(sin(phase) * 1.6) * exp(-t * 24.0)
		var snap := sin(TAU * 480.0 * t) * exp(-t * 48.0)
		var crackle := hp * exp(-t * 28.0)
		var env := minf(1.0, t / 0.003)
		buf[i] = clampf((whip * 0.52 + snap * 0.28 + crackle * 0.48) * env * 0.42, -1.0, 1.0)
	return _create_wav_from_samples(_post_process_warm(buf, 3200.0))


static func _synth_thunder_finisher() -> AudioStreamWAV:
	var dur := 0.48
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase_sub := 0.0
	var phase_mid := 0.0
	var rng := 6673
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		lp = lp * 0.78 + white * 0.22
		var f_sub := lerpf(165.0, 34.0, pow(u, 0.45))
		var f_mid := lerpf(480.0, 95.0, pow(u, 0.6))
		phase_sub += TAU * f_sub / float(SAMPLE_RATE)
		phase_mid += TAU * f_mid / float(SAMPLE_RATE)
		var sub := tanh((sin(phase_sub) + 0.35 * sin(phase_sub * 1.5)) * 1.9) * _adsr(t, dur, 0.005, 0.14, 0.38, 0.22)
		var mid := tanh(sin(phase_mid) * 1.7) * exp(-t * 16.0)
		var rumble := lp * exp(-t * 8.5)
		buf[i] = clampf((sub * 0.68 + mid * 0.26 + rumble * 0.42) * 0.56, -1.0, 1.0)
	return _create_wav_from_samples(_post_process_warm(buf, 2500.0))


static func _synth_shock_overcap() -> AudioStreamWAV:
	var dur := 0.24
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := 5179
	var hp_prev := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / dur
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		var hp := white - hp_prev * 0.80
		hp_prev = white
		var freq := lerpf(1120.0, 260.0, pow(u, 0.55))
		phase += TAU * freq / float(SAMPLE_RATE)
		var arc := sin(phase) * 0.50 * exp(-t * 12.0)
		var chord := (sin(TAU * 740.0 * t) * 0.40 + sin(TAU * 1110.0 * t) * 0.32 + sin(TAU * 1480.0 * t) * 0.25) * _adsr(t, dur, 0.004, 0.06, 0.30, 0.12)
		var spark := hp * exp(-t * 22.0) * 0.36
		buf[i] = clampf((arc + chord * 0.58 + spark) * 0.45, -1.0, 1.0)
	return _create_wav_from_samples(_post_process_warm(buf, 3600.0))


static func _synth_cutter_spark() -> AudioStreamWAV:
	var dur := 0.13
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := 4933
	var hp_prev := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		rng = _lcg_next(rng)
		var white := _lcg_bipolar(rng)
		var hp := white - hp_prev * 0.84
		hp_prev = white
		var buzz_freq := 320.0 + 70.0 * sin(TAU * 42.0 * t)
		phase += TAU * buzz_freq / float(SAMPLE_RATE)
		var saw_approx := sin(phase) + 0.50 * sin(phase * 2.0) + 0.33 * sin(phase * 3.0) + 0.22 * sin(phase * 4.0)
		var sizzle_gate := 0.55 + 0.45 * sin(TAU * 50.0 * t)
		var env := _adsr(t, dur, 0.004, 0.04, 0.48, 0.06)
		buf[i] = clampf((tanh(saw_approx * 0.85) * 0.48 + hp * 0.44 * sizzle_gate) * env * 0.38, -1.0, 1.0)
	return _create_wav_from_samples(_post_process_warm(buf, 3400.0))


static func _synth_ambient_explore() -> AudioStreamWAV:
	var dur := 4.0
	var n := int(dur * float(SAMPLE_RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	# 全频率均为 0.25 Hz 的整数倍，严格保证 t=0 与 t=4.0 处幅值与斜率完全闭合（零 _post_process_warm 尾部淡出）
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var breath := 0.74 + 0.26 * sin(TAU * 0.5 * t)
		var swell := 0.5 + 0.5 * sin(TAU * 0.25 * t - PI * 0.5)
		var fm := 0.22 * sin(TAU * 55.0 * t)
		var sub := sin(TAU * 55.0 * t + fm * 0.40) * 0.56
		var fifth := sin(TAU * 82.5 * t) * 0.24 * (0.75 + 0.25 * swell)
		var oct := sin(TAU * 110.0 * t + 0.15 * sin(TAU * 1.0 * t)) * 0.16 * breath
		var air := sin(TAU * 165.0 * t) * 0.05 * swell
		buf[i] = tanh((sub + fifth + oct + air) * breath * 0.65)
	var wav := _create_wav_from_samples(buf)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


static func _synth_ambient_intense() -> AudioStreamWAV:
	var dur := 4.0
	var n := int(dur * float(SAMPLE_RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	# 全频率均为 0.25 Hz 的整数倍（A 小调 55/82.5/110/130.75/116.5 Hz + 2.0 Hz 双搏心跳脉冲），零尾部淡出保证完美无缝循环
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var p1 := 0.5 + 0.5 * sin(TAU * 2.0 * t - PI * 0.5)
		var p2 := 0.5 + 0.5 * sin(TAU * 2.0 * t - 1.35)
		var pulse := 0.42 + 0.38 * (p1 * p1 * p1) + 0.20 * (p2 * p2 * p2 * p2)
		var wave_mod := 0.78 + 0.22 * sin(TAU * 0.5 * t)
		var fm := 0.35 * sin(TAU * 55.0 * t) * pulse
		var sub := sin(TAU * 55.0 * t + fm) * 0.58
		var fifth := sin(TAU * 82.5 * t) * 0.24
		var oct := sin(TAU * 110.0 * t + 0.20 * sin(TAU * 4.0 * t)) * 0.16
		var minor_third := sin(TAU * 130.75 * t) * 0.09 * wave_mod
		var dark_b2 := sin(TAU * 116.5 * t) * 0.045 * (1.0 - wave_mod * 0.5)
		buf[i] = tanh((sub + fifth + oct + minor_third + dark_b2) * pulse * wave_mod * 0.72)
	var wav := _create_wav_from_samples(buf)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav
