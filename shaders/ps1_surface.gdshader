shader_type spatial;
render_mode vertex_lighting, diffuse_lambert, specular_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform bool use_texture = true;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float jitter_resolution = 380.0;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;

void vertex() {
	vec4 clip_pos = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (jitter_resolution > 0.0 && clip_pos.w > 0.0001) {
		float aspect = VIEWPORT_SIZE.y / max(VIEWPORT_SIZE.x, 1.0);
		vec2 grid = vec2(jitter_resolution, max(jitter_resolution * aspect, 1.0));
		vec2 ndc = clip_pos.xy / clip_pos.w;
		ndc = floor(ndc * grid + 0.5) / grid;
		clip_pos.xy = ndc * clip_pos.w;
	}
	POSITION = clip_pos;
}

void fragment() {
	vec4 base = albedo_color;
	if (use_texture) {
		base *= texture(albedo_tex, UV * uv_scale);
	}
	ALBEDO = base.rgb;
	ROUGHNESS = 0.92;
	METALLIC = 0.0;
	EMISSION = emission_color * emission_energy;
}
