shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wetness : hint_range(0.0, 1.0) = 0.78;
uniform float dry_roughness : hint_range(0.0, 1.0) = 0.86;
varying vec3 world_position;
uniform float emissive_spill_strength : hint_range(0.0, 2.0) = 1.0;
varying vec3 emissive_spill;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	emissive_spill = CUSTOM0.rgb;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = texture(albedo_texture, UV).rgb;
	float pools = noise(world_position.xz * 1.7) * 0.72 + noise(world_position.xz * 5.4) * 0.28;
	float wet = wetness * smoothstep(0.23, 0.69, pools);
	ALBEDO = base * mix(1.0, 0.46, wet);
	ROUGHNESS = mix(dry_roughness, 0.13, wet);
	SPECULAR = mix(0.35, 0.72, wet);
	METALLIC = 0.0;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = mix(0.68, 0.19, wet);
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.25;
	EMISSION = ALBEDO * (COLOR.rgb + emissive_spill * emissive_spill_strength);
}
