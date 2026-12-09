shader_type canvas_item;

uniform sampler2D noise_tex_a : repeat_enable;
uniform sampler2D noise_tex_b : repeat_enable;
uniform vec2 scroll_a = vec2(0.08, 0.03);
uniform vec2 scroll_b = vec2(-0.05, 0.06);
uniform vec4 color_deep : source_color = vec4(0.11, 0.12, 0.18, 0.72);
uniform vec4 color_silver : source_color = vec4(0.68, 0.78, 0.92, 0.78);
uniform float alpha_scale = 1.0;

void fragment() {
	vec2 uv_a = UV + scroll_a * TIME;
	vec2 uv_b = UV * 1.35 + scroll_b * TIME;
	float n_a = texture(noise_tex_a, uv_a).r;
	float n_b = texture(noise_tex_b, uv_b).r;
	float cloud = clamp(n_a * 0.58 + n_b * 0.42, 0.0, 1.0);

	float dist = length(UV - vec2(0.5));
	float radial = smoothstep(0.5, 0.18, dist);

	float wisp = smoothstep(0.24, 0.84, cloud);
	vec4 base_col = mix(color_deep, color_silver, wisp);
	float core_glow = smoothstep(0.62, 0.92, cloud) * radial;
	vec3 final_rgb = base_col.rgb + vec3(0.05, 0.08, 0.12) * core_glow;
	float final_alpha = clamp(base_col.a * radial * (0.45 + 0.55 * wisp) * alpha_scale * 0.72, 0.0, 0.70);
	COLOR = vec4(final_rgb, final_alpha);
}
