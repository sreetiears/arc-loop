shader_type canvas_item;

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(0.98, 0.96, 0.92, 1.0);
uniform float rim_electric : hint_range(0.0, 1.0) = 0.0;
uniform float impact_frame : hint_range(0.0, 1.0) = 0.0;
uniform vec4 impact_tint : source_color = vec4(1.0, 0.86, 0.42, 1.0);

void fragment() {
	vec4 src = COLOR;
	float body_mask = smoothstep(0.45, 0.60, src.a);
	vec3 rim_boost = vec3(0.08, 0.18, 0.30) * rim_electric * src.a * body_mask;
	vec3 rgb = mix(src.rgb + rim_boost, flash_color.rgb, clamp(flash_amount, 0.0, 1.0) * body_mask);
	if (impact_frame > 0.001) {
		float luma = dot(src.rgb, vec3(0.299, 0.587, 0.114));
		vec3 dark_ink = mix(vec3(0.08, 0.06, 0.11), impact_tint.rgb, 0.28);
		vec3 manga_col = luma > 0.48 ? impact_tint.rgb : dark_ink;
		rgb = mix(rgb, manga_col, clamp(impact_frame, 0.0, 1.0) * body_mask);
	}
	COLOR = vec4(rgb, src.a);
}
