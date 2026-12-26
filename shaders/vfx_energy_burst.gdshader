shader_type canvas_item;

uniform sampler2D noise_tex : repeat_enable;
uniform int burst_mode = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 primary_color : source_color = vec4(1.0, 0.34, 0.14, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.90, 0.46, 1.0);
uniform vec4 ink_color : source_color = vec4(0.07, 0.06, 0.09, 1.0);
uniform float seed_offset = 0.0;
uniform float max_alpha : hint_range(0.0, 1.0) = 0.58;

const float TAU_F = 6.2831853;

void fragment() {
	float t = clamp(progress, 0.0, 1.0);
	float ease = 1.0 - pow(1.0 - t, 2.6);
	float erode = smoothstep(0.32, 1.0, t);
	// 极短高反差初闪（仅前 2~3 帧），随后立刻退让出中心透视空间
	float flash_env = 1.0 - smoothstep(0.0, 0.09, t);

	vec2 p = (UV - vec2(0.5)) * 2.0; // [-1, 1]
	float r = length(p);
	float ang = atan(p.y, p.x) + seed_offset;
	float ang01 = fract(ang / TAU_F);

	vec2 polar_uv = vec2(ang01 * 2.0, r * 0.85 - t * 0.75);
	float n1 = texture(noise_tex, polar_uv + vec2(seed_offset * 0.17, 0.0)).r;
	float n2 = texture(noise_tex, UV * 2.6 + vec2(seed_offset * 0.31, -t * 0.55)).r;
	float n = n1 * 0.58 + n2 * 0.42;

	float shape = 0.0;
	float core_mask = 0.0;
	float ink_rim = 0.0;

	if (burst_mode == 0) {
		// FIRE_CLOUD: 中空快速扩张火云环（尽早镂空中心，不糊人物）
		float outer_r = mix(0.24, 0.94, ease) + (n - 0.5) * 0.22;
		float inner_r = mix(0.08, 0.68, pow(t, 0.95)) + (n2 - 0.5) * 0.14;
		float outer_m = 1.0 - smoothstep(outer_r - 0.08, outer_r, r);
		float hole_m = smoothstep(inner_r - 0.09, inner_r + 0.05, r);
		float cloud_body = outer_m * mix(1.0, hole_m, smoothstep(0.08, 0.36, t));
		float dissolve_m = smoothstep(erode * 0.88 - 0.05, erode * 0.88 + 0.14, n);
		shape = cloud_body * dissolve_m;
		core_mask = (1.0 - smoothstep(0.06, outer_r * 0.52, r)) * (1.0 - t * 0.82) * dissolve_m;
		ink_rim = smoothstep(outer_r - 0.09, outer_r - 0.02, r) * outer_m * dissolve_m;
	} else if (burst_mode == 1) {
		// FROST_NOVA: 6 重对称尖刺冰晶扩张波
		float hex_spike = abs(cos(ang * 3.0));
		float star_mod = pow(hex_spike, 2.2) * 0.22 + (n1 - 0.5) * 0.07;
		float wave_r = mix(0.22, 0.84, ease) + star_mod;
		float band_w = mix(0.18, 0.08, t);
		float ring_m = smoothstep(wave_r - band_w, wave_r - band_w * 0.25, r) * (1.0 - smoothstep(wave_r - 0.02, wave_r + 0.03, r));
		float crystal_glint = smoothstep(0.60, 0.94, hex_spike) * ring_m;
		float dissolve_m = smoothstep(erode * 0.82, erode * 0.82 + 0.12, n1 * 0.5 + hex_spike * 0.5);
		shape = ring_m * dissolve_m;
		core_mask = clamp(crystal_glint * 0.70 + (1.0 - smoothstep(0.0, 0.24, r)) * flash_env, 0.0, 1.0);
		ink_rim = smoothstep(wave_r - 0.04, wave_r - 0.005, r) * (1.0 - smoothstep(wave_r + 0.005, wave_r + 0.04, r)) * dissolve_m;
	} else if (burst_mode == 2) {
		// HYDRO_WAVE: 轻盈中空水浪环
		float wave_r = mix(0.20, 0.88, ease) + (n - 0.5) * 0.12;
		float band_w = mix(0.18, 0.09, t);
		float body = smoothstep(wave_r - band_w, wave_r - band_w * 0.30, r) * (1.0 - smoothstep(wave_r - 0.025, wave_r + 0.035, r));
		float foam = smoothstep(0.58, 0.88, n2) * body;
		float dissolve_m = smoothstep(erode * 0.85, erode * 0.85 + 0.16, n);
		shape = body * dissolve_m;
		core_mask = foam * 0.65;
		ink_rim = smoothstep(wave_r - 0.05, wave_r - 0.01, r) * (1.0 - smoothstep(wave_r + 0.01, wave_r + 0.04, r)) * dissolve_m;
	} else if (burst_mode == 3) {
		// SWIRL_VORTEX: 轻盈 3 股螺旋风刃
		float swirl_a = ang + r * 4.0 - t * 6.5;
		float blades = pow(0.5 + 0.5 * sin(swirl_a * 3.0), 3.6);
		float wave_r = mix(0.24, 0.92, ease);
		float radial_band = smoothstep(wave_r * 0.38, wave_r * 0.78, r) * (1.0 - smoothstep(wave_r - 0.05, wave_r + 0.05, r));
		float dissolve_m = smoothstep(erode * 0.78, erode * 0.78 + 0.15, n * 0.45 + blades * 0.55);
		shape = radial_band * smoothstep(0.22, 0.78, blades) * dissolve_m;
		core_mask = radial_band * pow(blades, 2.2) * dissolve_m * 0.75;
		ink_rim = radial_band * smoothstep(0.14, 0.30, blades) * (1.0 - smoothstep(0.32, 0.56, blades)) * dissolve_m * 0.75;
	} else if (burst_mode == 4) {
		// ELECTRO_PLASMA: 纤细锯齿电浆环
		float jag = abs(sin(ang * 8.0 + n1 * 5.0));
		float wave_r = mix(0.22, 0.86, ease) + (jag - 0.5) * 0.13;
		float ring_m = smoothstep(wave_r - 0.12, wave_r - 0.025, r) * (1.0 - smoothstep(wave_r - 0.01, wave_r + 0.04, r));
		float spokes = pow(abs(sin(ang * 4.0 + n2 * 2.2)), 12.0) * (1.0 - smoothstep(0.20, wave_r + 0.10, r)) * (1.0 - t * 0.6);
		float dissolve_m = smoothstep(erode * 0.80, erode * 0.80 + 0.14, n * 0.55 + jag * 0.45);
		shape = clamp((ring_m + spokes * 0.65) * dissolve_m, 0.0, 1.0);
		core_mask = clamp((ring_m * smoothstep(0.45, 0.92, jag) + spokes) * dissolve_m * 0.80, 0.0, 1.0);
		ink_rim = smoothstep(wave_r - 0.04, wave_r, r) * (1.0 - smoothstep(wave_r + 0.01, wave_r + 0.05, r)) * dissolve_m * 0.75;
	} else if (burst_mode == 5) {
		// DENDRO_BLOOM: 纤薄中空 6 瓣叶环（彻底去除刺眼荧光绿实心饼）
		float petal = 0.5 + 0.5 * cos(ang * 6.0 - t * 1.4);
		float wave_r = mix(0.24, 0.82, ease) + pow(petal, 1.5) * 0.18;
		float outer_m = 1.0 - smoothstep(wave_r - 0.05, wave_r + 0.02, r);
		float inner_hole = smoothstep(mix(0.22, 0.64, ease), mix(0.32, 0.74, ease), r);
		float vein = pow(petal, 9.0) * outer_m * inner_hole;
		float dissolve_m = smoothstep(erode * 0.82, erode * 0.82 + 0.14, n * 0.6 + petal * 0.4);
		shape = outer_m * inner_hole * dissolve_m;
		core_mask = clamp(vein * 0.65 + smoothstep(0.78, 0.96, n2) * shape * 0.45, 0.0, 0.85);
		ink_rim = smoothstep(wave_r - 0.06, wave_r - 0.01, r) * outer_m * dissolve_m * 0.72;
	} else {
		// LUNAR_CRESCENT: 克制纤细月相双环（中心通透不形成白团）
		float r1 = mix(0.28, 0.90, ease);
		float r2 = r1 * 0.68;
		float ring1 = smoothstep(r1 - 0.05, r1 - 0.015, r) * (1.0 - smoothstep(r1, r1 + 0.03, r));
		float ring2 = smoothstep(r2 - 0.03, r2 - 0.01, r) * (1.0 - smoothstep(r2, r2 + 0.025, r)) * (0.5 + 0.5 * sin(ang * 8.0 + t * 4.0));
		float cross_flare = (1.0 - smoothstep(0.0, 0.035, abs(p.x))) * (1.0 - smoothstep(0.0, r1 * 0.75, abs(p.y)))
			+ (1.0 - smoothstep(0.0, 0.035, abs(p.y))) * (1.0 - smoothstep(0.0, r1 * 0.75, abs(p.x)));
		float fade = 1.0 - pow(t, 1.5);
		shape = clamp((ring1 + ring2 * 0.65 + cross_flare * 0.42) * fade, 0.0, 1.0);
		core_mask = clamp((cross_flare * 0.65 + ring1 * 0.45) * fade, 0.0, 0.85);
		ink_rim = smoothstep(r1 - 0.065, r1 - 0.02, r) * (1.0 - smoothstep(r1 + 0.005, r1 + 0.045, r)) * fade * 0.70;
	}

	float outer_clip = 1.0 - smoothstep(0.95, 1.0, r);
	float alpha_fade = pow(1.0 - t, 1.65);

	vec3 rgb = mix(primary_color.rgb, core_color.rgb, clamp(core_mask * 0.72 + flash_env * 0.35, 0.0, 0.88));
	rgb = mix(rgb, ink_color.rgb, clamp(ink_rim * 0.64, 0.0, 0.70));

	float final_a = clamp((shape * 0.76 + ink_rim * 0.34 + flash_env * (1.0 - smoothstep(0.0, 0.28, r)) * 0.24) * outer_clip * alpha_fade * max_alpha, 0.0, max_alpha);
	COLOR = vec4(clamp(rgb, 0.0, 1.0), final_a);
}
