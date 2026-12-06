shader_type spatial;
render_mode unshaded, cull_disabled;

// Static map: source albedo stays separate from the offline direct-light,
// soft shadow and sky-visibility field. No dynamic per-light fragment loop.
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D baked_lighting : filter_linear, repeat_disable;
uniform vec4 base_color : source_color = vec4(1.0);
uniform vec2 uv_scale = vec2(1.0);
uniform bool vertex_color = true;
uniform bool foliage = false;
uniform bool vertex_bake = false;
uniform bool ground_bake = false;
uniform bool normal_detail = true;
uniform bool bake_enabled = true;
uniform float ambient_energy = 0.55;
uniform float roughness = 0.92;
uniform float metalness = 0.0;
uniform float spill_strength = 1.0;
varying vec3 world_position;
varying vec2 geometry_light;
varying vec4 vertex_light;
varying vec3 foliage_light;
const vec3 SUN = vec3(-0.73,0.375,0.57);

vec4 sample_layer(vec2 uv, float layer) {
	// 4x2 atlas: 512 content pixels and two guard pixels per edge.
	vec2 cell = vec2(mod(layer,4.0),floor(layer/4.0));
	vec2 pixel = cell*516.0 + vec2(2.5) + clamp(uv,vec2(0.0),vec2(1.0))*511.0;
	return textureLod(baked_lighting,pixel/vec2(2064.0,1032.0),0.0);
}

vec4 static_light(vec3 position) {
	vec2 uv = position.xz/240.0+vec2(0.5);
	vec4 ground = sample_layer(uv,0.0);
	float height = ground.b*16.0-4.0;
	float slice = clamp((position.y-height-0.25)/2.5,0.0,7.0);
	vec4 light = ground;
	if (!ground_bake && slice > 0.01) {
		float layer = floor(slice);
		vec4 lower = layer < 0.5 ? ground : sample_layer(uv,layer);
		vec4 upper = sample_layer(uv,min(layer+1.0,7.0));
		light = mix(lower,upper,fract(slice));
	}
	// The distant decorative horizon has no baked field; blend naturally.
	float edge = smoothstep(0.48,0.52,max(abs(uv.x-0.5),abs(uv.y-0.5)));
	return mix(light,vec4(1.0,1.0,0.0,0.5),edge);
}

vec3 diffuse_light(vec4 baked, float diffuse, float upward) {
	float sky = mix(0.44,1.0,baked.g);

	vec3 ambient = mix(vec3(0.89,0.82,0.66),vec3(0.70,0.85,1.0),upward);
	ambient *= (0.24+ambient_energy*0.85)*sky;
	// Warm sun, cool sky, subtle ground bounce; retain natural greens.
	vec3 direct = vec3(1.0,0.85,0.67)*diffuse*baked.r*1.05;
	vec3 bounce = vec3(0.16,0.19,0.12)*(1.0-upward)*mix(0.55,1.0,sky);
	float spill = (baked.a-0.5)*2.0*spill_strength;
	vec3 lamps = max(spill,0.0)*vec3(0.36,0.18,0.07)+max(-spill,0.0)*vec3(0.08,0.25,0.34);
	return ambient+direct+bounce+lamps;
}

void vertex() {
	vec3 n = normalize(MODEL_NORMAL_MATRIX*NORMAL);
	world_position = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz+n*0.22;
	float facing = dot(n,normalize(SUN));
	// Broad diffuse lobe and transmitted foliage light, not a hard terminator.
	float diffuse = smoothstep(-0.22,0.95,facing);
	if (foliage) {
		diffuse = 0.28+0.72*smoothstep(0.0,1.0,abs(facing));
	}
	geometry_light = vec2(diffuse,n.y*0.5+0.5);
	vertex_light = vec4(1.0,1.0,0.0,0.5);
	if (vertex_bake && bake_enabled) { vertex_light = static_light(world_position); }
	foliage_light = vec3(1.0);
	if (foliage) { foliage_light = diffuse_light(vertex_light,diffuse,geometry_light.y); }
}

void fragment() {
	vec4 tex = texture(albedo_texture,UV*uv_scale)*base_color;
	vec3 base = tex.rgb*(vertex_color ? COLOR.rgb : vec3(1.0));
	float diffuse = geometry_light.x;
	vec4 baked = vertex_light;
	if (bake_enabled && !vertex_bake) { baked = static_light(world_position); }
	vec3 light = foliage ? foliage_light : diffuse_light(baked,diffuse,geometry_light.y);
	float luma = dot(base,vec3(0.2126,0.7152,0.0722));
	base = max(mix(vec3(luma),base,vertex_color ? 1.16 : 1.065),vec3(0.0));
	vec3 highlight = vec3(0.0);
	if (normal_detail && !foliage && (roughness < 0.75 || metalness > 0.1)) {
		vec3 half_vector = normalize(normalize((VIEW_MATRIX*vec4(normalize(SUN),0.0)).xyz)+normalize(VIEW));
		float gloss = 1.0-clamp(roughness,0.0,1.0);
		float spec = pow(max(dot(normalize(NORMAL),half_vector),0.0),mix(8.0,48.0,gloss));
		highlight = mix(vec3(1.0,0.88,0.72),base,metalness)*spec*baked.r*(0.018+gloss*0.14);
	}
	ALBEDO = base*light+highlight;
}
