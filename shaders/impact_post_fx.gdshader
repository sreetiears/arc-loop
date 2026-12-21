shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;

uniform vec2 impact_uv = vec2(0.5, 0.5);
uniform float aberration_strength : hint_range(0.0, 1.0) = 0.0;
uniform float shockwave_progress : hint_range(0.0, 1.0) = 0.0;
uniform float shockwave_strength : hint_range(0.0, 1.0) = 0.0;
uniform float impact_frame_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 accent_color : source_color = vec4(1.0, 0.72, 0.28, 1.0);
uniform float focus_vignette : hint_range(0.0, 0.35) = 0.0;
uniform float letterbox_ratio : hint_range(0.0, 0.08) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	float aspect = (px.y > 0.000001) ? (px.x / px.y) : (9.0 / 16.0);
	// Convert delta into aspect-corrected space (y-normalized so 1.0 = full screen height)
	vec2 raw_delta = uv - impact_uv;
	vec2 corr_delta = vec2(raw_delta.x / max(aspect, 0.25), raw_delta.y);
	float dist = length(corr_delta);
	vec2 dir_corr = (dist > 0.0001) ? (corr_delta / dist) : vec2(0.0, 0.0);
	vec2 dir_uv = vec2(dir_corr.x * aspect, dir_corr.y);

	// 1. Air compression refractive shockwave ring
	vec2 refract_offset = vec2(0.0, 0.0);
	float wave_edge = 0.0;
	if (shockwave_strength > 0.001) {
		float radius = mix(0.02, 0.62, clamp(shockwave_progress, 0.0, 1.0));
		float width = 0.045;
		float band = abs(dist - radius);
		float ring_mask = 1.0 - smoothstep(0.0, width, band);
		float slope = sin(((dist - radius) / width) * 3.14159265);
		refract_offset = dir_uv * slope * ring_mask * 0.011 * shockwave_strength;
		wave_edge = ring_mask * shockwave_strength * (1.0 - clamp(shockwave_progress, 0.0, 1.0) * 0.65);
	}

	vec2 base_uv = clamp(uv + refract_offset, vec2(0.001), vec2(0.999));

	// 2. Edge radial chromatic aberration (zero at center to protect player/bullet readability)
	vec3 col;
	if (aberration_strength > 0.001) {
		float edge_falloff = smoothstep(0.08, 0.58, dist);
		float ca_amt = 0.0065 * aberration_strength * edge_falloff;
		vec2 ca_off = dir_uv * ca_amt;
		float r = texture(SCREEN_TEXTURE, clamp(base_uv + ca_off, vec2(0.001), vec2(0.999))).r;
		float g = texture(SCREEN_TEXTURE, base_uv).g;
		float b = texture(SCREEN_TEXTURE, clamp(base_uv - ca_off, vec2(0.001), vec2(0.999))).b;
		col = vec3(r, g, b);
	} else {
		col = texture(SCREEN_TEXTURE, base_uv).rgb;
	}

	// Subtle shockwave rim highlight (capped <= 0.16, matte-safe)
	if (wave_edge > 0.001) {
		col = mix(col, accent_color.rgb, clamp(wave_edge * 0.16, 0.0, 0.16));
	}

	// 3. Restrained high-contrast impact frame pulse (never whiteout)
	if (impact_frame_strength > 0.001) {
		float amt = clamp(impact_frame_strength, 0.0, 1.0);
		vec3 contrasted = clamp((col - 0.45) * 1.24 + 0.46, vec3(0.0), vec3(1.0));
		col = mix(col, contrasted, amt * 0.55);
		float outer_tint = smoothstep(0.28, 0.85, dist) * amt * 0.12;
		col = mix(col, accent_color.rgb, clamp(outer_tint, 0.0, 0.12));
	}

	// 4. Radial focus vignette centered on impact_uv (hard-capped <= 0.35)
	if (focus_vignette > 0.001) {
		float vig_cap = clamp(focus_vignette, 0.0, 0.35);
		float vig_mask = smoothstep(0.26, 0.82, dist);
		col = mix(col, vec3(0.04, 0.03, 0.07), vig_mask * vig_cap);
	}

	// 5. Matte cinematic letterbox bars with 1px bronze-gold hairline
	if (letterbox_ratio > 0.001) {
		float ratio = clamp(letterbox_ratio, 0.0, 0.08);
		float edge_px = max(px.y * 1.5, 0.0015);
		float top_bar = 1.0 - smoothstep(ratio - edge_px, ratio + edge_px * 0.5, uv.y);
		float bot_bar = smoothstep(1.0 - ratio - edge_px * 0.5, 1.0 - ratio + edge_px, uv.y);
		float bar_mask = max(top_bar, bot_bar);
		vec3 bar_col = vec3(0.045, 0.040, 0.058);
		col = mix(col, bar_col, bar_mask);

		float top_line = 1.0 - smoothstep(0.0, edge_px, abs(uv.y - ratio));
		float bot_line = 1.0 - smoothstep(0.0, edge_px, abs(uv.y - (1.0 - ratio)));
		float line_mask = max(top_line, bot_line) * smoothstep(0.005, 0.025, ratio);
		vec3 gold_line = mix(vec3(0.76, 0.62, 0.34), accent_color.rgb, 0.35);
		col = mix(col, gold_line, line_mask * 0.52);
	}

	COLOR = vec4(col, 1.0);
}
