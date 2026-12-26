shader_type canvas_item;

uniform float flow_speed = 4.6;
uniform float pulse_freq = 0.16;
uniform float jitter_amp = 0.11;
uniform float conduit_boost : hint_range(0.0, 1.0) = 0.0;
uniform float tension_level : hint_range(0.0, 1.0) = 0.0;
uniform vec4 pulse_color : source_color = vec4(1.0, 0.96, 0.72, 1.0);
uniform vec4 tension_color : source_color = vec4(1.0, 0.84, 0.34, 1.0);
uniform vec4 conduit_color : source_color = vec4(0.24, 0.94, 0.78, 1.0);
uniform float is_core = 1.0;

void fragment() {
	vec4 base = COLOR;
	float boost = clamp(conduit_boost, 0.0, 1.0);
	float tension = clamp(tension_level, 0.0, 1.0);

	// UV.x 随绳段从尾端 (0) 向玩家端 (+X) 递增，减号驱动高压电浆脉冲高速流向玩家端
	float speed_eff = flow_speed * (1.0 + 0.55 * tension + 0.40 * boost);
	float phase = UV.x * pulse_freq - TIME * speed_eff;
	float wave = 0.5 + 0.5 * sin(phase * 6.2831853);
	float pulse = pow(wave, 2.0);

	// 次级高速反向微纹 + 偶发火花段，打破单调直线感
	float sub_wave = 0.5 + 0.5 * sin((UV.x * pulse_freq * 2.35 - TIME * (speed_eff * 1.55)) * 6.2831853);
	float spark_seg = pow(0.5 + 0.5 * sin(UV.x * 0.95 + TIME * 19.0), 6.0);
	float combined_pulse = clamp(pulse * 0.72 + pow(sub_wave, 2.8) * 0.36 + spark_seg * 0.30, 0.0, 1.0);

	// 双频高频电丝抖动，随闭合张力加剧震颤
	float jitter_scale = jitter_amp * (1.0 + 0.75 * tension);
	float jitter = sin(UV.x * 4.1 + TIME * 34.0) * sin(UV.x * 8.7 - TIME * 23.0) * jitter_scale;
	float dist_center = abs(UV.y - 0.5 + jitter * 0.34);

	vec3 hot_tint = mix(pulse_color.rgb, tension_color.rgb, tension * 0.75);
	hot_tint = mix(hot_tint, conduit_color.rgb, boost * 0.38);

	if (is_core > 0.5) {
		float center_filament = 1.0 - smoothstep(0.05, 0.44, dist_center);
		// 常态克制为通透电紫细丝，仅在电浆波峰与接近闭合 (tension) 时亮起白金高能芯
		float color_mix = clamp(combined_pulse * (0.28 + 0.44 * tension + 0.22 * boost) + center_filament * (0.14 + 0.20 * tension), 0.0, 0.86);
		vec3 core_rgb = mix(base.rgb, hot_tint, color_mix);
		float jitter_flicker = 1.0 + jitter * 0.35;
		float core_alpha = clamp(base.a * (0.72 + 0.22 * combined_pulse + 0.14 * tension) * jitter_flicker, 0.0, 0.94);
		COLOR = vec4(clamp(core_rgb, 0.0, 1.0), core_alpha);
	} else {
		float sheath_falloff = 1.0 - smoothstep(0.10, 0.50, dist_center);
		vec3 outer_rgb = mix(base.rgb, hot_tint, combined_pulse * (0.30 + 0.42 * tension + 0.26 * boost));
		float outer_alpha = clamp(base.a * sheath_falloff * (0.64 + 0.34 * combined_pulse + 0.24 * tension + 0.16 * boost), 0.0, 0.28);
		COLOR = vec4(clamp(outer_rgb, 0.0, 1.0), outer_alpha);
	}
}
