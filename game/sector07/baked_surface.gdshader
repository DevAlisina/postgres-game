shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// RGB stores visibility-tested diffuse bounce from the fixed street lights.
// Alpha stores baked contact occlusion. Direct lighting remains real-time.
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metallic_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emission_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec4 emission_color : source_color = vec4(0.0);
uniform float emission_energy = 0.0;
uniform float roughness_factor = 1.0;
uniform float metallic_factor = 0.0;
uniform float normal_strength = 0.0;
uniform bool has_roughness_texture = false;
uniform bool has_metallic_texture = false;

uniform float emissive_spill_strength : hint_range(0.0, 2.0) = 1.0;
varying vec3 emissive_spill;

void vertex() {
	emissive_spill = CUSTOM0.rgb;
}

void fragment() {
	vec3 base = texture(albedo_texture, UV).rgb * albedo_color.rgb;
	ALBEDO = base;
	ROUGHNESS = roughness_factor * (has_roughness_texture ? texture(roughness_texture, UV).g : 1.0);
	METALLIC = metallic_factor * (has_metallic_texture ? texture(metallic_texture, UV).b : 1.0);
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.25;
	EMISSION = base * (COLOR.rgb + emissive_spill * emissive_spill_strength) * (1.0 - METALLIC) + texture(emission_texture, UV).rgb * emission_color.rgb * emission_energy;
}
