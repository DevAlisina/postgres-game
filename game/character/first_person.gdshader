shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D albedo_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 ambient_rgb = vec3(0.20, 0.28, 0.40);
uniform vec3 moon_rgb = vec3(0.12, 0.17, 0.30);
uniform vec3 moon_direction = vec3(-0.58, 0.48, 0.65);
uniform vec4 lamp_a_position_range;
uniform vec4 lamp_b_position_range;
uniform vec3 lamp_a_rgb;
uniform vec3 lamp_b_rgb;
varying vec3 lit_rgb;

vec3 lamp(vec4 source, vec3 color, vec3 point, vec3 normal) {
	vec3 offset = source.xyz - point;
	float distance_to_light = length(offset);
	float falloff = max(1.0 - distance_to_light / max(source.w, 0.01), 0.0);
	float diffuse = max(dot(normal, offset / max(distance_to_light, 0.001)), 0.0);
	return color * falloff * falloff * (0.18 + 0.82 * diffuse);
}

void vertex() {
	// Skinning is applied by Godot before vertex(); use deformed world normals.
	vec3 point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	lit_rgb = ambient_rgb + moon_rgb * max(dot(normal, moon_direction), 0.0);
	lit_rgb += lamp(lamp_a_position_range, lamp_a_rgb, point, normal);
	lit_rgb += lamp(lamp_b_position_range, lamp_b_rgb, point, normal);
}

void fragment() {
	// One texture fetch and an interpolated diffuse term. No per-pixel light
	// loop, specular, reflection probes or ORM fetch on the local avatar.
	ALBEDO = texture(albedo_atlas, UV).rgb * lit_rgb;
}
