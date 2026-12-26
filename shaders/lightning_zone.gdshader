shader_type canvas_item;

uniform vec4 base_color : source_color = vec4(0.68, 0.34, 0.98, 1.0);
uniform vec4 accent_color : source_color = vec4(1.0, 0.90, 0.46, 1.0);
uniform float grade_tier : hint_range(0.0, 2.0) = 0.0;
uniform float flash_boost : hint_range(0.0, 1.0) = 0.0;
uniform float ember_mode : hint_range(0.0, 1.0) = 0.0;

varying vec2 v_local_pos;

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	float tier = clamp(grade_tier, 0.0, 2.0);
	float flash = clamp(flash_boost, 0.0, 1.0);
	float ember = clamp(ember_mode, 0.0, 1.0);

	// 斜向高压电网纹（45度交叉精细网格 + 脉冲流光）
	vec2 p = v_local_pos * 0.028;
	vec2 rot_p = vec2(p.x + p.y, p.x - p.y);
	vec2 g_cell = abs(fract(rot_p) - 0.5);
	float line_dist = min(g_cell.x, g_cell.y);
	float grid_line = 1.0 - smoothstep(0.02, 0.095, line_dist);

	// 沿对角线扫过的能量脉冲带
	float sweep_speed = mix(2.2, 4.2, tier * 0.5);
	float wave = 0.5 + 0.5 * sin((p.x * 1.4 - p.y * 1.1) * 3.2 - TIME * sweep_speed);
	float energy_band = pow(wave, 3.0);

	// PERFECT 专属菱形微符文闪点
	float rune_node = 0.0;
	if (tier > 1.4) {
		float d_center = length(fract(rot_p * 0.5) - 0.5);
		float pulse = 0.5 + 0.5 * sin(TIME * 7.5 + floor(rot_p.x * 0.5) * 1.9 + floor(rot_p.y * 0.5) * 2.7);
		rune_node = (1.0 - smoothstep(0.06, 0.16, d_center)) * pulse;
	}

	vec3 fill_rgb = mix(base_color.rgb * 0.62, accent_color.rgb, clamp(energy_band * 0.45 + flash * 0.55 + rune_node * 0.65, 0.0, 1.0));
	fill_rgb = mix(fill_rgb, vec3(0.95, 0.65, 0.35), ember * 0.32);

	float base_alpha = mix(0.04, 0.075, tier * 0.5);
	float grid_alpha = grid_line * (0.055 + 0.045 * energy_band + 0.025 * tier);
	float rune_alpha = rune_node * 0.07;
	float total_alpha = clamp((base_alpha + grid_alpha + rune_alpha + flash * 0.08) * COLOR.a, 0.0, 0.17);

	COLOR = vec4(clamp(fill_rgb, 0.0, 1.0), total_alpha);
}
