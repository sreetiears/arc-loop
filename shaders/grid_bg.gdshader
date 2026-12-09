shader_type canvas_item;

uniform vec4 bg_color : source_color = vec4(0.155, 0.142, 0.160, 1.0);
uniform vec4 grid_color : source_color = vec4(0.072, 0.065, 0.082, 0.90);
uniform vec4 sub_grid_color : source_color = vec4(0.20, 0.185, 0.215, 0.50);
uniform float grid_scale = 16.0;
uniform float scan_speed = 0.22;
uniform vec2 pulse_uv = vec2(0.5, 0.5);
uniform float pulse_strength = 0.0;
uniform float pulse_radius = 0.35;
uniform vec4 pulse_color : source_color = vec4(0.78, 0.70, 0.54, 1.0);
uniform float tension_level = 0.0;

float tile_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	float t = clamp(tension_level, 0.0, 1.0);
	float p_str = clamp(pulse_strength, 0.0, 1.0);

	// 1. 地牢石砖地格（以撒 / 元气骑士风格：哑光暖灰石板 + 深砖缝 + 石面微斑点）
	vec2 g_uv = UV * max(1.0, grid_scale);
	vec2 tile_id = floor(g_uv);
	vec2 cell = fract(g_uv);
	float rnd = tile_hash(tile_id);
	float speckle = tile_hash(floor(g_uv * 4.0));

	vec2 d_major = min(cell, 1.0 - cell);
	vec2 fw_major = max(fwidth(g_uv), vec2(0.015));
	float mortar = max(
		1.0 - smoothstep(0.0, fw_major.x * 1.6, d_major.x),
		1.0 - smoothstep(0.0, fw_major.y * 1.6, d_major.y)
	);
	// 石砖左上角微弱倒角高光，增加立体感但不刺眼
	float bevel = max(
		1.0 - smoothstep(0.03, 0.03 + fw_major.x * 1.5, cell.x),
		1.0 - smoothstep(0.03, 0.03 + fw_major.y * 1.5, cell.y)
	) * (1.0 - mortar);

	// 2. Boss/高压紧张氛围微调为暗红石板质感（低饱和，无霓虹光污染）
	float tension_wave = 0.5 + 0.5 * sin(TIME * 2.4);
	vec3 stone_base = bg_color.rgb * mix(0.92, 1.07, rnd);
	stone_base *= mix(0.95, 1.02, speckle);
	stone_base = mix(stone_base, vec3(0.205, 0.115, 0.130), t * (0.28 + 0.10 * tension_wave));

	// 3. 四周压角暗角（地下城火把中心微亮、边缘压暗）
	vec2 centered = (UV - vec2(0.5)) * vec2(1.12, 1.12);
	float vignette = smoothstep(0.98, 0.20, length(centered));

	vec3 col = stone_base * mix(0.68, 1.05, vignette);
	col += sub_grid_color.rgb * bevel * 0.14 * vignette;
	col = mix(col, grid_color.rgb, mortar * grid_color.a);

	// 4. 闭环落雷 / 元素桩终极 / Boss 能量涟漪脉冲（柔和石面冲击波）
	if (p_str > 0.001) {
		float dist_p = distance(UV, pulse_uv);
		float progress = 1.0 - p_str;
		float ring_r = mix(0.025, max(0.06, pulse_radius), progress);
		float ring = exp(-abs(dist_p - ring_r) * 32.0) * p_str;
		col += pulse_color.rgb * ring * 0.09;
	}

	COLOR = vec4(col, bg_color.a);
}
