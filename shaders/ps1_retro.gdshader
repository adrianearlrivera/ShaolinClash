shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;

uniform bool enabled = true;
uniform vec2 target_resolution = vec2(640.0, 360.0);
uniform float color_levels = 40.0;
uniform float dither_strength = 0.35;
uniform float scanline_strength = 0.05;

float bayer4x4(vec2 pos) {
	int x = int(mod(floor(pos.x), 4.0));
	int y = int(mod(floor(pos.y), 4.0));
	int index = y * 4 + x;
	// Standard 4x4 ordered Bayer matrix normalized to [-0.5, 0.5)
	float matrix[16] = float[16](
		 0.0,  8.0,  2.0, 10.0,
		12.0,  4.0, 14.0,  6.0,
		 3.0, 11.0,  1.0,  9.0,
		15.0,  7.0, 13.0,  5.0
	);
	return (matrix[index] / 16.0) - 0.5;
}

void fragment() {
	if (!enabled) {
		COLOR = texture(screen_texture, SCREEN_UV);
	} else {
		vec2 res = max(target_resolution, vec2(1.0));
		vec2 pixel_coord = floor(SCREEN_UV * res);
		// Nearest-neighbor downsampled UV centered on each virtual PS1 pixel
		vec2 quantized_uv = (pixel_coord + 0.5) / res;

		vec4 tex_color = texture(screen_texture, quantized_uv);

		// 4x4 ordered Bayer dithering before 15-bit (5-bit per channel) quantization
		float levels = max(color_levels - 1.0, 1.0);
		float dither = bayer4x4(pixel_coord) * dither_strength / levels;
		vec3 dithered = clamp(tex_color.rgb + vec3(dither), 0.0, 1.0);
		vec3 quantized = floor(dithered * levels + 0.5) / levels;

		// Subtle CRT scanline warmth locked to virtual vertical resolution
		float scanline = sin(SCREEN_UV.y * res.y * 6.28318530718) * 0.5 + 0.5;
		quantized *= 1.0 - (scanline * clamp(scanline_strength, 0.0, 1.0));

		COLOR = vec4(quantized, tex_color.a);
	}
}
