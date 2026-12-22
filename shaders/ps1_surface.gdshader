shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = true;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float jitter_resolution = 0.0;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.68;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.22;
uniform vec3 rim_color : source_color = vec3(1.0, 0.84, 0.62);

void vertex() {
	if (jitter_resolution > 0.0) {
		vec4 clip_pos = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		if (clip_pos.w > 0.0001) {
			float aspect = VIEWPORT_SIZE.y / max(VIEWPORT_SIZE.x, 1.0);
			vec2 grid = vec2(jitter_resolution, max(jitter_resolution * aspect, 1.0));
			vec2 ndc = clip_pos.xy / clip_pos.w;
			ndc = floor(ndc * grid + 0.5) / grid;
			clip_pos.xy = ndc * clip_pos.w;
		}
		POSITION = clip_pos;
	}
}

void fragment() {
	vec4 base = albedo_color;
	if (use_texture) {
		base *= texture(albedo_tex, UV * uv_scale);
	}
	ALBEDO = base.rgb;
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;

	// Subtle warm golden-hour Fresnel rim lighting for PS2 silhouette separation
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.0);
	vec3 rim = rim_color * fresnel * rim_strength * mix(vec3(1.0), base.rgb, 0.30);

	EMISSION = emission_color * emission_energy + rim;
}
