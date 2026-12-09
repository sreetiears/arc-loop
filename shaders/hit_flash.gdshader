shader_type canvas_item;

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(0.98, 0.96, 0.92, 1.0);
uniform float rim_electric : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 src = COLOR;
	float body_mask = smoothstep(0.45, 0.60, src.a);
	vec3 rim_boost = vec3(0.08, 0.18, 0.30) * rim_electric * src.a * body_mask;
	vec3 rgb = mix(src.rgb + rim_boost, flash_color.rgb, clamp(flash_amount, 0.0, 1.0) * body_mask);
	COLOR = vec4(rgb, src.a);
}
