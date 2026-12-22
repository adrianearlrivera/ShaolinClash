shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = true;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal_map = false;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.65;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float jitter_resolution = 0.0;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.84;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.03;
uniform vec3 rim_color : source_color = vec3(0.76, 0.80, 0.86);

void fragment() {
	vec2 uv = UV * uv_scale;
	vec4 base = albedo_color;
	if (use_texture) {
		base *= texture(albedo_tex, uv);
	}
	ALBEDO = base.rgb;
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
	SPECULAR = 0.22;

	if (use_normal_map) {
		NORMAL_MAP = texture(normal_tex, uv).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}

	// Grounded, barely perceptible cool-neutral sky graze at silhouette edges
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 4.0);
	vec3 rim = rim_color * fresnel * rim_strength * mix(vec3(1.0), base.rgb, 0.45);

	EMISSION = emission_color * emission_energy + rim;
}
