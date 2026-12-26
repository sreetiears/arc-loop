shader_type canvas_item;

uniform sampler2D noise_tex : repeat_enable;
uniform int burst_mode = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 primary_color : source_color = vec4(1.0, 0.34, 0.14, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.92, 0.48, 1.0);
uniform vec4 ink_color : source_color = vec4(0.07, 0.06, 0.09, 1.0);
uniform float seed_offset = 0.0;
uniform float max_alpha : hint_range(0.0, 1.0) = 0.86;

const float TAU_F = 6.2831853;

void fragment() {
	float t = clamp(progress, 0.0, 1.0);
	float ease = 1.0 - pow(1.0 - t, 2.6);
	float erode = smoothstep(0.42, 1.0, t);
	float flash_env = 1.0 - smoothstep(0.0, 0.16, t);

	vec2 p = (UV - vec2(0.5)) * 2.0; // [-1, 1]
	float r = length(p);
	float ang = atan(p.y, p.x) + seed_offset;
	float ang01 = fract(ang / TAU_F);

	// 极坐标 + 笛卡尔双噪声采样（复用缓存无缝噪点图）
	vec2 polar_uv = vec2(ang01 * 2.0, r * 0.85 - t * 0.75);
	float n1 = texture(noise_tex, polar_uv + vec2(seed_offset * 0.17, 0.0)).r;
	float n2 = texture(noise_tex, UV * 2.6 + vec2(seed_offset * 0.31, -t * 0.55)).r;
	float n = n1 * 0.58 + n2 * 0.42;

	float shape = 0.0;
	float core_mask = 0.0;
	float ink_rim = 0.0;

	if (burst_mode == 0) {
		// FIRE_CLOUD: 翻滚火云团 + 中心炽热爆核 + 噪点侵蚀消散
		float outer_r = mix(0.22, 0.94, ease) + (n - 0.5) * 0.28;
		float inner_r = mix(0.0, 0.54, pow(t, 1.35)) + (n2 - 0.5) * 0.18;
		float outer_m = 1.0 - smoothstep(outer_r - 0.08, outer_r, r);
		float hole_m = smoothstep(inner_r - 0.10, inner_r + 0.05, r);
		float cloud_body = outer_m * mix(1.0, hole_m, smoothstep(0.18, 0.65, t));
		float dissolve_m = smoothstep(erode * 0.88 - 0.05, erode * 0.88 + 0.14, n);
		shape = cloud_body * dissolve_m;
		core_mask = (1.0 - smoothstep(0.05, outer_r * 0.62, r)) * (1.0 - t * 0.72) * dissolve_m;
		ink_rim = smoothstep(outer_r - 0.11, outer_r - 0.03, r) * outer_m * dissolve_m;
	} else if (burst_mode == 1) {
		// FROST_NOVA: 6 重对称尖刺冰晶扩张波 + 锐利冰面高光
		float hex_spike = abs(cos(ang * 3.0));
		float star_mod = pow(hex_spike, 2.2) * 0.24 + (n1 - 0.5) * 0.08;
		float wave_r = mix(0.18, 0.82, ease) + star_mod;
		float band_w = mix(0.24, 0.10, t);
		float ring_m = smoothstep(wave_r - band_w, wave_r - band_w * 0.25, r) * (1.0 - smoothstep(wave_r - 0.02, wave_r + 0.03, r));
		float crystal_glint = smoothstep(0.55, 0.92, hex_spike) * ring_m;
		float dissolve_m = smoothstep(erode * 0.82, erode * 0.82 + 0.12, n1 * 0.5 + hex_spike * 0.5);
		shape = ring_m * dissolve_m;
		core_mask = clamp(crystal_glint * 0.85 + (1.0 - smoothstep(0.0, 0.32, r)) * flash_env, 0.0, 1.0);
		ink_rim = smoothstep(wave_r - 0.05, wave_r - 0.005, r) * (1.0 - smoothstep(wave_r + 0.005, wave_r + 0.05, r)) * dissolve_m;
	} else if (burst_mode == 2) {
		// HYDRO_WAVE: 高压水浪/翻涌蒸汽环 + 泡沫碎点
		float wave_r = mix(0.16, 0.88, ease) + (n - 0.5) * 0.16;
		float band_w = mix(0.26, 0.14, t);
		float body = smoothstep(wave_r - band_w, wave_r - band_w * 0.30, r) * (1.0 - smoothstep(wave_r - 0.03, wave_r + 0.04, r));
		float foam = smoothstep(0.52, 0.84, n2) * body;
		float dissolve_m = smoothstep(erode * 0.85, erode * 0.85 + 0.16, n);
		shape = body * dissolve_m;
		core_mask = foam * 0.92;
		ink_rim = smoothstep(wave_r - 0.06, wave_r - 0.01, r) * (1.0 - smoothstep(wave_r + 0.01, wave_r + 0.05, r)) * dissolve_m;
	} else if (burst_mode == 3) {
		// SWIRL_VORTEX: 3 股螺旋锥度风刃旋转外扩
		float swirl_a = ang + r * 4.2 - t * 6.5;
		float blades = pow(0.5 + 0.5 * sin(swirl_a * 3.0), 3.2);
		float wave_r = mix(0.20, 0.92, ease);
		float radial_band = smoothstep(wave_r * 0.25, wave_r * 0.72, r) * (1.0 - smoothstep(wave_r - 0.06, wave_r + 0.06, r));
		float dissolve_m = smoothstep(erode * 0.78, erode * 0.78 + 0.15, n * 0.45 + blades * 0.55);
		shape = radial_band * smoothstep(0.18, 0.75, blades) * dissolve_m;
		core_mask = radial_band * pow(blades, 2.0) * dissolve_m;
		ink_rim = radial_band * smoothstep(0.12, 0.30, blades) * (1.0 - smoothstep(0.32, 0.58, blades)) * dissolve_m;
	} else if (burst_mode == 4) {
		// ELECTRO_PLASMA: 锯齿高能电浆环 + 放射短电刺
		float jag = abs(sin(ang * 8.0 + n1 * 5.0));
		float wave_r = mix(0.18, 0.84, ease) + (jag - 0.5) * 0.16;
		float ring_m = smoothstep(wave_r - 0.16, wave_r - 0.03, r) * (1.0 - smoothstep(wave_r - 0.01, wave_r + 0.05, r));
		float spokes = pow(abs(sin(ang * 4.0 + n2 * 2.2)), 10.0) * (1.0 - smoothstep(0.15, wave_r + 0.12, r)) * (1.0 - t * 0.5);
		float dissolve_m = smoothstep(erode * 0.80, erode * 0.80 + 0.14, n * 0.55 + jag * 0.45);
		shape = clamp((ring_m + spokes * 0.75) * dissolve_m, 0.0, 1.0);
		core_mask = clamp((ring_m * smoothstep(0.4, 0.9, jag) + spokes) * dissolve_m, 0.0, 1.0);
		ink_rim = smoothstep(wave_r - 0.05, wave_r, r) * (1.0 - smoothstep(wave_r + 0.01, wave_r + 0.06, r)) * dissolve_m;
	} else if (burst_mode == 5) {
		// DENDRO_BLOOM: 6 瓣绽放花冠 + 发光叶脉 + 花粉噪点
		float petal = 0.5 + 0.5 * cos(ang * 6.0 - t * 1.4);
		float wave_r = mix(0.16, 0.80, ease) + pow(petal, 1.4) * 0.22;
		float outer_m = 1.0 - smoothstep(wave_r - 0.07, wave_r + 0.02, r);
		float inner_hole = smoothstep(mix(0.0, 0.45, t), mix(0.10, 0.62, t), r);
		float vein = pow(petal, 8.0) * outer_m;
		float dissolve_m = smoothstep(erode * 0.82, erode * 0.82 + 0.14, n * 0.6 + petal * 0.4);
		shape = outer_m * inner_hole * dissolve_m;
		core_mask = clamp(vein * 0.90 + smoothstep(0.75, 0.95, n2) * shape * 0.7, 0.0, 1.0);
		ink_rim = smoothstep(wave_r - 0.09, wave_r - 0.01, r) * outer_m * dissolve_m;
	} else {
		// LUNAR_CRESCENT: 双层月相法阵环 + 4向十字星芒
		float r1 = mix(0.22, 0.88, ease);
		float r2 = r1 * 0.68;
		float ring1 = smoothstep(r1 - 0.07, r1 - 0.02, r) * (1.0 - smoothstep(r1, r1 + 0.04, r));
		float ring2 = smoothstep(r2 - 0.04, r2 - 0.01, r) * (1.0 - smoothstep(r2, r2 + 0.03, r)) * (0.5 + 0.5 * sin(ang * 8.0 + t * 4.0));
		float cross_flare = (1.0 - smoothstep(0.0, 0.06, abs(p.x))) * (1.0 - smoothstep(0.0, r1, abs(p.y)))
			+ (1.0 - smoothstep(0.0, 0.06, abs(p.y))) * (1.0 - smoothstep(0.0, r1, abs(p.x)));
		float fade = 1.0 - pow(t, 1.6);
		shape = clamp((ring1 + ring2 * 0.75 + cross_flare * 0.65) * fade, 0.0, 1.0);
		core_mask = clamp((cross_flare + ring1 * 0.55) * fade, 0.0, 1.0);
		ink_rim = smoothstep(r1 - 0.09, r1 - 0.03, r) * (1.0 - smoothstep(r1 + 0.01, r1 + 0.06, r)) * fade;
	}

	float outer_clip = 1.0 - smoothstep(0.95, 1.0, r);
	float alpha_fade = 1.0 - pow(t, 2.2);

	// 组合颜色：深墨漫画轮廓边 + 主元素色 + 高能白/金核心 + 前 2~3 帧高反差初闪
	vec3 rgb = mix(primary_color.rgb, core_color.rgb, clamp(core_mask * 0.88 + flash_env * 0.55, 0.0, 1.0));
	rgb = mix(rgb, ink_color.rgb, clamp(ink_rim * 0.72, 0.0, 0.78));

	float final_a = clamp((shape * 0.82 + ink_rim * 0.42 + flash_env * (1.0 - smoothstep(0.0, 0.38, r)) * 0.50) * outer_clip * alpha_fade * max_alpha, 0.0, max_alpha);
	COLOR = vec4(clamp(rgb, 0.0, 1.0), final_a);
}
