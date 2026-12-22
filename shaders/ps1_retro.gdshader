shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

uniform bool enabled = true;
uniform vec2 target_resolution = vec2(640.0, 360.0);
uniform float color_levels = 40.0;
uniform float dither_strength = 0.35;
uniform float scanline_strength = 0.0;

void fragment() {
	if (!enabled) {
		COLOR = texture(screen_texture, SCREEN_UV);
	} else {
		// Shenmue II (Dreamcast/Xbox) clean, grounded filmic color grade
		vec4 tex_color = texture(screen_texture, SCREEN_UV);
		vec3 col = tex_color.rgb;

		// Slight realistic desaturation so materials feel photographic
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(luma), col, 0.86);

		// Subtle cool shadow tint vs neutral-warm highlight tint
		vec3 shadow_tint = vec3(0.95, 0.98, 1.03);
		vec3 highlight_tint = vec3(1.02, 1.00, 0.96);
		col *= mix(shadow_tint, highlight_tint, smoothstep(0.18, 0.82, luma));

		// Gentle filmic contrast curve with soft highlight roll-off
		col = clamp(col, 0.0, 1.0);
		vec3 s_curve = col * col * (3.0 - 2.0 * col);
		col = mix(col, s_curve, 0.22);
		col = clamp((col - 0.5) * 1.04 + 0.5, 0.0, 1.0);

		// Ultra-subtle edge vignette (0.10)
		vec2 centered = SCREEN_UV * 2.0 - 1.0;
		float vignette = 1.0 - smoothstep(0.60, 1.55, dot(centered, centered)) * 0.10;
		col *= vignette;

		// Scanlines disabled by default (0.0); kept for compatibility if explicitly enabled
		if (scanline_strength > 0.001) {
			float scan_res_y = max(target_resolution.y, 480.0);
			float scanline = sin(SCREEN_UV.y * scan_res_y * 6.28318530718) * 0.5 + 0.5;
			col *= 1.0 - (scanline * clamp(scanline_strength, 0.0, 1.0));
		}

		COLOR = vec4(col, tex_color.a);
	}
}
