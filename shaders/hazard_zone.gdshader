shader_type canvas_item;

uniform sampler2D noise_tex : repeat_enable;
uniform int zone_mode = 0;
uniform vec4 primary_color : source_color = vec4(1.0, 0.32, 0.14, 1.0);
uniform vec4 secondary_color : source_color = vec4(1.0, 0.88, 0.42, 1.0);
uniform float alpha_scale : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p);
	float ang = atan(p.y, p.x);
	float scale_a = clamp(alpha_scale, 0.0, 1.0);

	if (zone_mode == 0) {
		// FIRE_FIELD: 龟裂熔岩火域 + 外圈跃动火舌环 + 深墨烤边 (alpha <= 0.42)
		float n_a = texture(noise_tex, UV * 2.1 + vec2(0.07 * TIME, -0.24 * TIME)).r;
		float n_b = texture(noise_tex, UV * 3.4 + vec2(-0.13 * TIME, -0.36 * TIME)).r;
		float n = n_a * 0.58 + n_b * 0.42;

		// 静态+微动焦土熔岩裂纹脉络（反脊噪点）
		float crack_n1 = texture(noise_tex, UV * 2.8 + vec2(0.02 * TIME, -0.02 * TIME)).r;
		float crack_n2 = texture(noise_tex, UV * 2.8 + vec2(0.37, 0.61) - vec2(0.015 * TIME, 0.02 * TIME)).r;
		float magma_vein = pow(clamp(1.0 - abs(crack_n1 - crack_n2) * 3.6, 0.0, 1.0), 3.0);

		float tongue = sin(ang * 9.0 + TIME * 4.2 + n_a * 4.5) * 0.022;
		float edge_r = 0.415 + (n - 0.5) * 0.12 + tongue;
		float inside = 1.0 - smoothstep(edge_r - 0.055, edge_r, r);
		float flame_band = smoothstep(edge_r - 0.11, edge_r - 0.028, r) * (1.0 - smoothstep(edge_r - 0.012, edge_r + 0.014, r));
		float rim_outer = smoothstep(edge_r - 0.042, edge_r - 0.008, r) * (1.0 - smoothstep(edge_r, edge_r + 0.028, r));

		vec3 char_base = vec3(0.24, 0.09, 0.07);
		vec3 fire_rgb = mix(char_base, primary_color.rgb, clamp(0.45 + n * 0.55, 0.0, 1.0));
		fire_rgb = mix(fire_rgb, secondary_color.rgb, clamp(magma_vein * 0.85 * inside + flame_band * 0.78, 0.0, 1.0));
		vec3 ink_edge = vec3(0.11, 0.05, 0.05);
		fire_rgb = mix(fire_rgb, ink_edge, rim_outer * 0.72);

		float outer_clip = 1.0 - smoothstep(0.47, 0.50, r);
		float a = (inside * (0.16 + 0.18 * magma_vein) + flame_band * 0.25 + rim_outer * 0.20) * outer_clip * scale_a;
		COLOR = vec4(clamp(fire_rgb, 0.0, 1.0), clamp(a, 0.0, 0.42));
	} else {
		// WATER_PUDDLE: 动态焦散水网 (Caustics) + 同心水波 + 浪沫湿边 (alpha <= 0.40)
		float n1 = texture(noise_tex, UV * 2.4 + vec2(0.06 * TIME, -0.05 * TIME)).r;
		float n2 = texture(noise_tex, UV * 2.9 + vec2(-0.05 * TIME, 0.07 * TIME) + vec2(0.41, 0.23)).r;
		float caustics = pow(clamp(1.0 - abs(n1 - n2) * 3.4, 0.0, 1.0), 2.8);

		float r_distort = r + (n1 - 0.5) * 0.036;
		float mask = 1.0 - smoothstep(0.42, 0.492, r_distort);

		float wave = sin(r * 28.0 - TIME * 4.4 + n1 * 3.8);
		float ripple = smoothstep(0.42, 0.94, wave);
		float outer_foam = smoothstep(0.385, 0.435, r_distort) * (1.0 - smoothstep(0.445, 0.488, r_distort));
		float wet_ink = smoothstep(0.445, 0.472, r_distort) * (1.0 - smoothstep(0.475, 0.498, r_distort));

		vec3 water_rgb = mix(primary_color.rgb, secondary_color.rgb, clamp(caustics * 0.72 + ripple * 0.38 + outer_foam * 0.78, 0.0, 1.0));
		water_rgb = mix(water_rgb, vec3(0.06, 0.10, 0.18), wet_ink * 0.65);

		float a = (mask * (0.14 + 0.16 * caustics + 0.10 * ripple + 0.16 * outer_foam) + wet_ink * 0.18) * scale_a;
		COLOR = vec4(clamp(water_rgb, 0.0, 1.0), clamp(a, 0.0, 0.40));
	}
}
