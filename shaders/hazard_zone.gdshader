shader_type canvas_item;

uniform sampler2D noise_tex : repeat_enable;
uniform int zone_mode = 0;
uniform vec4 primary_color : source_color = vec4(0.95, 0.36, 0.14, 1.0);
uniform vec4 secondary_color : source_color = vec4(1.0, 0.72, 0.28, 1.0);
uniform float alpha_scale : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p);
	float scale_a = clamp(alpha_scale, 0.0, 1.0);

	if (zone_mode == 0) {
		// FIRE_FIELD: 滚动噪声径向扰动火舌边缘 + 深墨暗橙压边 + 克制内域透明度 (alpha <= 0.42)
		float n_a = texture(noise_tex, UV * 1.8 + vec2(0.06 * TIME, -0.22 * TIME)).r;
		float n_b = texture(noise_tex, UV * 3.1 + vec2(-0.14 * TIME, -0.34 * TIME)).r;
		float n = n_a * 0.62 + n_b * 0.38;

		float edge_r = 0.415 + (n - 0.5) * 0.13;
		float inside = 1.0 - smoothstep(edge_r - 0.06, edge_r, r);
		float flame_band = smoothstep(edge_r - 0.115, edge_r - 0.032, r) * (1.0 - smoothstep(edge_r - 0.015, edge_r + 0.012, r));
		float rim_outer = smoothstep(edge_r - 0.045, edge_r - 0.010, r) * (1.0 - smoothstep(edge_r - 0.002, edge_r + 0.026, r));
		float inner_heat = smoothstep(0.34, 0.78, n) * inside;

		vec3 fire_rgb = mix(primary_color.rgb, secondary_color.rgb, inner_heat * 0.52);
		fire_rgb = mix(fire_rgb, secondary_color.rgb, flame_band * 0.72);
		vec3 ink_edge = vec3(0.14, 0.06, 0.05);
		fire_rgb = mix(fire_rgb, ink_edge, rim_outer * 0.65);

		float outer_clip = 1.0 - smoothstep(0.47, 0.50, r);
		float a = (inside * (0.18 + 0.14 * inner_heat) + flame_band * 0.22 + rim_outer * 0.18) * outer_clip * scale_a;
		COLOR = vec4(clamp(fire_rgb, 0.0, 1.0), clamp(a, 0.0, 0.42));
	} else {
		// WATER_PUDDLE: 同心扩散水波纹 + 轻度噪声扭曲 + 克制整体透明度 (alpha <= 0.40)
		float n = texture(noise_tex, UV * 2.0 + vec2(0.05 * TIME, -0.04 * TIME)).r;
		float r_distort = r + (n - 0.5) * 0.035;
		float mask = 1.0 - smoothstep(0.42, 0.495, r_distort);

		float wave = sin(r * 28.0 - TIME * 4.5 + n * 4.0);
		float ripple = smoothstep(0.35, 0.92, wave);
		float outer_ring = smoothstep(0.39, 0.44, r_distort) * (1.0 - smoothstep(0.45, 0.495, r_distort));

		vec3 water_rgb = mix(primary_color.rgb, secondary_color.rgb, clamp(ripple * 0.72 + outer_ring * 0.48, 0.0, 1.0));
		float a = mask * (0.15 + 0.18 * ripple + 0.13 * outer_ring) * scale_a;
		COLOR = vec4(clamp(water_rgb, 0.0, 1.0), clamp(a, 0.0, 0.40));
	}
}
