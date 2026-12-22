shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

uniform bool enabled = true;
uniform vec2 target_resolution = vec2(640.0, 360.0);
uniform float color_levels = 40.0;
uniform float dither_strength = 0.35;
uniform float scanline_strength = 0.015;

void fragment() {
	if (!enabled) {
		COLOR = texture(screen_texture, SCREEN_UV);
	} else {
		// Native-resolution crisp PS2 golden-hour cinema pass
		vec4 tex_color = texture(screen_texture, SCREEN_UV);
		vec3 col = tex_color.rgb;

		// Soft PS2 bloom-like highlight warmth
		vec2 px = SCREEN_PIXEL_SIZE * 2.5;
		vec3 glow_sample = (
			texture(screen_texture, SCREEN_UV + vec2( px.x,  0.0)).rgb +
			texture(screen_texture, SCREEN_UV + vec2(-px.x,  0.0)).rgb +
			texture(screen_texture, SCREEN_UV + vec2( 0.0,  px.y)).rgb +
			texture(screen_texture, SCREEN_UV + vec2( 0.0, -px.y)).rgb
		) * 0.25;
		float glow_luma = dot(glow_sample, vec3(0.299, 0.587, 0.114));
		float bloom_mask = smoothstep(0.62, 1.0, glow_luma);
		col += glow_sample * bloom_mask * vec3(1.06, 0.96, 0.82) * 0.18;

		// Subtle golden-hour warm tint & gentle contrast/saturation pop
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 warm_grade = mix(vec3(0.98, 0.97, 1.01), vec3(1.04, 1.00, 0.93), smoothstep(0.15, 0.85, luma));
		col *= warm_grade;
		col = mix(vec3(luma), col, 1.09);
		col = clamp((col - 0.5) * 1.06 + 0.5, 0.0, 1.0);

		// Gentle cinema edge vignette
		vec2 centered = SCREEN_UV * 2.0 - 1.0;
		float vignette = 1.0 - smoothstep(0.55, 1.45, dot(centered, centered)) * 0.20;
		col *= vignette;

		// Ultra-subtle console-era scanlines (default 0.015) without blurring models
		float scan_res_y = max(target_resolution.y, 480.0);
		float scanline = sin(SCREEN_UV.y * scan_res_y * 6.28318530718) * 0.5 + 0.5;
		col *= 1.0 - (scanline * clamp(scanline_strength, 0.0, 1.0));

		COLOR = vec4(col, tex_color.a);
	}
}
