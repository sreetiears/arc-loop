shader_type canvas_item;

uniform float flow_speed = 4.2;
uniform float pulse_freq = 0.14;
uniform float jitter_amp = 0.08;
uniform float conduit_boost : hint_range(0.0, 1.0) = 0.0;
uniform vec4 pulse_color : source_color = vec4(0.86, 0.96, 1.0, 1.0);
uniform float is_core = 1.0;

void fragment() {
	vec4 base = COLOR;
	float boost = clamp(conduit_boost, 0.0, 1.0);

	// UV.x 随绳段从尾端 (0) 向玩家端 (+X) 递增，减号驱动电流波峰朝玩家端流动
	float phase = UV.x * pulse_freq - TIME * flow_speed;
	float wave = 0.5 + 0.5 * sin(phase * 6.2831853);
	float pulse = pow(wave, 2.2);

	// 叠加第二层稍快次级微脉冲，增强高压电弧层次感
	float sub_wave = 0.5 + 0.5 * sin((UV.x * pulse_freq * 2.1 - TIME * (flow_speed * 1.45)) * 6.2831853);
	float combined_pulse = clamp(pulse * 0.78 + pow(sub_wave, 3.0) * 0.35, 0.0, 1.0);

	// 低幅高频电丝抖动，保持轮廓锐利且不产生过曝糊团
	float jitter = sin(UV.x * 3.7 + TIME * 28.0) * sin(UV.x * 7.3 - TIME * 19.0) * jitter_amp;
	float dist_center = abs(UV.y - 0.5 + jitter * 0.32);

	if (is_core > 0.5) {
		float center_filament = 1.0 - smoothstep(0.05, 0.48, dist_center);
		float color_mix = clamp(combined_pulse * (0.42 + 0.34 * boost) + center_filament * 0.18, 0.0, 0.85);
		vec3 core_rgb = mix(base.rgb, pulse_color.rgb, color_mix);
		float jitter_flicker = 1.0 + jitter * 0.55;
		float core_alpha = clamp(base.a * (0.88 + 0.12 * combined_pulse) * jitter_flicker, 0.0, 1.0);
		COLOR = vec4(clamp(core_rgb, 0.0, 1.0), core_alpha);
	} else {
		float sheath_falloff = 1.0 - smoothstep(0.12, 0.50, dist_center);
		vec3 outer_rgb = mix(base.rgb, pulse_color.rgb, combined_pulse * (0.35 + 0.32 * boost));
		float outer_alpha = clamp(base.a * sheath_falloff * (0.76 + 0.36 * combined_pulse + 0.18 * boost), 0.0, 0.35);
		COLOR = vec4(clamp(outer_rgb, 0.0, 1.0), outer_alpha);
	}
}
