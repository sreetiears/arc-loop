shader_type canvas_item;

uniform sampler2D noise_tex : repeat_enable;
uniform int zone_mode = 0;
uniform vec4 primary_color : source_color = vec4(0.92, 0.34, 0.14, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.96, 0.68, 0.32, 1.0);
uniform float alpha_scale : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p);
	float ang = atan(p.y, p.x);
	float scale_a = clamp(alpha_scale, 0.0, 1.0);

	// 中空径向权重：中心 65% 高度通透降噪，视觉权重集中于外缘 15% 清晰判定边界
	float edge_weight = smoothstep(0.14, 0.42, r);

	if (zone_mode == 0) {
		// FIRE_FIELD: 中空低噪焦土火域 + 清晰外缘火舌边界 (中心 alpha ~0.07, 外缘 <= 0.34)
		float n_a = texture(noise_tex, UV * 1.9 + vec2(0.05 * TIME, -0.18 * TIME)).r;
		float n_b = texture(noise_tex, UV * 3.0 + vec2(-0.10 * TIME, -0.26 * TIME)).r;
		float n = n_a * 0.60 + n_b * 0.40;

		float crack_n1 = texture(noise_tex, UV * 2.4 + vec2(0.015 * TIME, -0.015 * TIME)).r;
		float crack_n2 = texture(noise_tex, UV * 2.4 + vec2(0.37, 0.61) - vec2(0.012 * TIME, 0.015 * TIME)).r;
		float magma_vein = pow(clamp(1.0 - abs(crack_n1 - crack_n2) * 3.8, 0.0, 1.0), 3.2);

		float tongue = sin(ang * 8.0 + TIME * 3.6 + n_a * 3.5) * 0.014;
		float edge_r = 0.435 + (n - 0.5) * 0.065 + tongue;
		float inside = 1.0 - smoothstep(edge_r - 0.045, edge_r, r);
		float rim_band = smoothstep(edge_r - 0.055, edge_r - 0.016, r) * (1.0 - smoothstep(edge_r - 0.004, edge_r + 0.014, r));
		float rim_ink = smoothstep(edge_r - 0.012, edge_r + 0.004, r) * (1.0 - smoothstep(edge_r + 0.008, edge_r + 0.026, r));

		vec3 char_base = vec3(0.26, 0.10, 0.08);
		vec3 fire_rgb = mix(char_base, primary_color.rgb, 0.55 + 0.35 * edge_weight);
		fire_rgb = mix(fire_rgb, secondary_color.rgb, clamp(magma_vein * 0.28 * inside + rim_band * 0.48, 0.0, 0.68));
		fire_rgb = mix(fire_rgb, vec3(0.10, 0.05, 0.05), rim_ink * 0.70);

		float outer_clip = 1.0 - smoothstep(0.475, 0.50, r);
		float interior_a = inside * mix(0.055, 0.115, edge_weight) + magma_vein * inside * 0.055;
		float a = (interior_a + rim_band * 0.24 + rim_ink * 0.18) * outer_clip * scale_a;
		COLOR = vec4(clamp(fire_rgb, 0.0, 1.0), clamp(a, 0.0, 0.34));
	} else {
		// WATER_PUDDLE: 中空清透深蓝水洼 + 克制低对比微焦散 + 干净细水岸边界 (中心 alpha ~0.08, 外缘 <= 0.30)
		float n1 = texture(noise_tex, UV * 1.9 + vec2(0.04 * TIME, -0.035 * TIME)).r;
		float n2 = texture(noise_tex, UV * 2.3 + vec2(-0.035 * TIME, 0.045 * TIME) + vec2(0.41, 0.23)).r;
		float caustics = pow(clamp(1.0 - abs(n1 - n2) * 3.8, 0.0, 1.0), 3.4);

		float r_distort = r + (n1 - 0.5) * 0.022;
		float mask = 1.0 - smoothstep(0.435, 0.482, r_distort);

		float wave = sin(r * 22.0 - TIME * 3.2 + n1 * 2.5);
		float ripple = smoothstep(0.65, 0.96, wave);
		float thin_shore = smoothstep(0.422, 0.448, r_distort) * (1.0 - smoothstep(0.456, 0.478, r_distort));
		float wet_ink = smoothstep(0.456, 0.474, r_distort) * (1.0 - smoothstep(0.478, 0.496, r_distort));

		// 低对比度蓝调：内部严禁刺眼纯白网纹，仅在外缘细线略提亮标示边界
		vec3 deep_water = primary_color.rgb * 0.72;
		vec3 soft_caustic = mix(primary_color.rgb, secondary_color.rgb, 0.36);
		vec3 water_rgb = mix(deep_water, soft_caustic, clamp(caustics * 0.32 + ripple * 0.18, 0.0, 0.48));
		water_rgb = mix(water_rgb, mix(primary_color.rgb, secondary_color.rgb, 0.58), thin_shore * 0.72);
		water_rgb = mix(water_rgb, vec3(0.06, 0.10, 0.16), wet_ink * 0.65);

		float interior_a = mask * (mix(0.06, 0.11, edge_weight) + caustics * 0.045 + ripple * 0.025);
		float a = (interior_a + thin_shore * 0.22 + wet_ink * 0.16) * scale_a;
		COLOR = vec4(clamp(water_rgb, 0.0, 1.0), clamp(a, 0.0, 0.30));
	}
}
