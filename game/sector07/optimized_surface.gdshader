shader_type spatial;
render_mode unshaded, cull_disabled;

// Fixed city: diffuse direct light, bounce and contact AO are vertex-baked.
// Only glossy pixels evaluate one approximate directional specular lobe and
// sample a precomputed reflection map. No per-light engine loop on city meshes.
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D emission_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D reflection_south : filter_linear_mipmap, repeat_enable;
uniform sampler2D reflection_north : filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec4 emission_color : source_color = vec4(0.0);
uniform float emission_energy = 0.0;
uniform float normal_strength = 0.0;
uniform float roughness_factor = 1.0;
uniform float metallic_factor = 0.0;
uniform bool has_roughness_texture = false;
uniform bool wet_surface = false;
uniform float wetness : hint_range(0.0, 1.0) = 0.78;
uniform float ambient_energy = 0.55;
uniform vec4 ambient_color : source_color = vec4(0.26,0.42,0.56,1.0);
uniform vec4 moon_color : source_color = vec4(0.55,0.71,1.0,1.0);
uniform float moon_energy = 0.38;
uniform vec3 moon_direction = vec3(0.6691306,-0.36028373,0.6499691);
uniform float emissive_spill_strength = 1.0;
// 0=matte only, 1=cheap highlights, 2=single baked reflection, 3=blended maps.
uniform int reflection_quality = 2;
uniform bool normal_detail = true;
uniform bool glossy_surface = false;

varying vec3 world_position;
varying vec3 light_diffuse;
varying vec3 indirect_light;
varying vec3 lamp_direction;
varying float lamp_strength;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i+vec2(1.0,0.0)), f.x),
		mix(hash(i+vec2(0.0,1.0)), hash(i+vec2(1.0,1.0)), f.x), f.y);
}
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	vec3 world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	light_diffuse = CUSTOM1.rgb * CUSTOM1.rgb * 4.0;
	light_diffuse += moon_color.rgb * moon_energy * CUSTOM1.a * max(dot(world_normal, moon_direction),0.0);
	indirect_light = COLOR.rgb + CUSTOM0.rgb * emissive_spill_strength + ambient_color.rgb * ambient_energy * COLOR.a;
	lamp_strength = CUSTOM2.a * CUSTOM2.a * 4.0;
	// Direction is stored in world space; interpolate a weighted view-space vector.
	lamp_direction = mat3(VIEW_MATRIX) * (CUSTOM2.rgb * 2.0 - 1.0) * lamp_strength;
}

vec3 baked_reflection(vec3 view_normal, vec3 view_dir, float roughness, mat3 inverse_view) {
	vec3 reflected = normalize(inverse_view * reflect(-view_dir, view_normal));
	vec2 uv = vec2(atan(reflected.x, reflected.z) / (2.0 * PI) + 0.5,
		0.5 - asin(clamp(reflected.y,-1.0,1.0)) / PI);
	float lod = roughness * 5.0;
	vec3 sample_rgb;
	if (reflection_quality == 3) {
		vec3 south = textureLod(reflection_south, uv, lod).rgb;
		vec3 north = textureLod(reflection_north, uv, lod).rgb;
		sample_rgb = mix(north,south,smoothstep(-4.0,4.0,world_position.z));
	} else if (world_position.z >= 0.0) {
		sample_rgb = textureLod(reflection_south, uv, lod).rgb;
	} else {
		sample_rgb = textureLod(reflection_north, uv, lod).rgb;
	}
	return sample_rgb * sample_rgb * 4.0;
}

void fragment() {
	vec3 base = texture(albedo_texture, UV).rgb * albedo_color.rgb;
	float rough = roughness_factor;
	float wet = 0.0;
	if (wet_surface) {
		float pools = noise(world_position.xz*1.7)*0.72 + noise(world_position.xz*5.4)*0.28;
		wet = wetness * smoothstep(0.23,0.69,pools);
		base *= mix(1.0,0.46,wet);
		rough = mix(0.86,0.13,wet);
	} else if (glossy_surface && reflection_quality > 0 && has_roughness_texture) {
		rough *= texture(roughness_texture, UV).g;
	}
	vec3 geo_normal = normalize(NORMAL);
	vec3 n = geo_normal;
	if (normal_detail && normal_strength > 0.0) {
		vec3 mapped = texture(normal_texture, UV).xyz * 2.0 - 1.0;
		float depth = wet_surface ? mix(0.68,0.19,wet) : normal_strength;
		n = normalize(mix(geo_normal, normalize(TANGENT*mapped.x + BINORMAL*mapped.y + geo_normal*mapped.z),depth));
	}
	vec3 l = normalize(lamp_direction + vec3(0.00001,0.00001,0.00001));
	float correction = 1.0;
	if (normal_detail && lamp_strength > 0.0001) {
		// Reintroduce local normal-map detail without repeating sixteen light evaluations.
		correction = clamp((0.32+max(dot(n,l),0.0))/(0.32+max(dot(geo_normal,l),0.0)),0.55,1.65);
	}
	// Retain the baked lighting of metal surfaces; their colour also tints reflection.
	ALBEDO = base * (indirect_light + light_diffuse*correction);
	vec3 emission = vec3(0.0);
	if (emission_energy > 0.0) {
		emission = texture(emission_texture, UV).rgb * emission_color.rgb * emission_energy;
	}
	if (glossy_surface && reflection_quality > 0) {
		vec3 v = normalize(VIEW);
		vec3 half_vector = normalize(v + l + vec3(0.00001));
		float nh = max(dot(n,half_vector),0.0);
		float exponent = mix(48.0,5.0,clamp(rough,0.0,1.0));
		float highlight = pow(nh,exponent) * lamp_strength;
		// Approximate colour of the dominant lamp using the baked irradiance.
		vec3 tint = clamp(light_diffuse / max(max(light_diffuse.r,light_diffuse.g),max(light_diffuse.b,0.001)),0.0,1.0);
		float strength = wet_surface ? mix(0.12,1.8,wet) : mix(0.15,0.8,metallic_factor)*(1.0-rough);
		emission += tint * highlight * strength;
		if (reflection_quality >= 2) {
			float edge = 1.0-max(dot(n,v),0.0);
			float fresnel = 0.04 + 0.96 * edge*edge*edge*edge*edge;
			float reflectivity = wet_surface ? 0.12 + 0.65*wet : 0.3 + metallic_factor*0.4;
			emission += baked_reflection(n,v,rough,mat3(INV_VIEW_MATRIX)) * reflectivity * mix(fresnel,1.0,metallic_factor) * (1.0-rough*0.75);
		}
	}
	// Unshaded output includes emission directly, including HDR glow values.
	ALBEDO += emission;
}
