shader_type canvas_item;

uniform sampler2D noise_tex_a : repeat_enable;
uniform sampler2D noise_tex_b : repeat_enable;
uniform vec2 scroll_a = vec2(0.08, 0.03);
uniform vec2 scroll_b = vec2(-0.05, 0.06);
uniform vec4 color_deep : source_color = vec4(0.11, 0.09, 0.22, 0.78);
uniform vec4 color_silver : source_color = vec4(0.68, 0.80, 0.98, 0.82);
uniform float alpha_scale = 1.0;
uniform float strike_flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv_a = UV + scroll_a * TIME;
	vec2 uv_b = UV * 1.35 + scroll_b * TIME;
	float n_a = texture(noise_tex_a, uv_a).r;
	float n_b = texture(noise_tex_b, uv_b).r;
	float cloud = clamp(n_a * 0.58 + n_b * 0.42, 0.0, 1.0);

	float dist = length(UV - vec2(0.5));
	float radial = smoothstep(0.5, 0.16, dist);

	// 内部云层放电脉络：落雷瞬间随 strike_flash 点亮银蓝雷纹
	float bolt_vein = pow(clamp(1.0 - abs(n_a - n_b) * 3.8, 0.0, 1.0), 3.0) * radial;
	float wisp = smoothstep(0.22, 0.82, cloud);
	vec4 base_col = mix(color_deep, color_silver, wisp);
	float core_glow = smoothstep(0.58, 0.90, cloud) * radial;
	vec3 flash_rgb = vec3(0.86, 0.94, 1.0) * (bolt_vein * (0.28 + 0.95 * strike_flash) + strike_flash * radial * 0.22);
	vec3 final_rgb = base_col.rgb + vec3(0.06, 0.09, 0.16) * core_glow + flash_rgb;
	float final_alpha = clamp(base_col.a * radial * (0.48 + 0.52 * wisp) * alpha_scale * 0.76, 0.0, 0.74);
	COLOR = vec4(clamp(final_rgb, 0.0, 1.0), final_alpha);
}
