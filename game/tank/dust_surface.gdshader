shader_type spatial;
render_mode unshaded, cull_disabled;
// Source vertex colors retain authored shading; one cheap directional term
// replaces the per-pixel engine light loop on static landscape at lower tiers.
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 base_color : source_color = vec4(1.0);
uniform vec2 uv_scale = vec2(1.0);
uniform bool vertex_color = true;
uniform float ambient_energy = 0.55;
varying vec3 diffuse_light;
void vertex() {
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float sun = max(dot(n, normalize(vec3(-0.73,0.375,0.57))),0.0);
	diffuse_light = vec3(0.55,0.65,0.79)*ambient_energy + vec3(1.0,0.72,0.48)*sun*1.1 + vec3(0.20);
}
void fragment() {
	vec4 tex = texture(albedo_texture, UV * uv_scale) * base_color;
	ALBEDO = tex.rgb * (vertex_color ? COLOR.rgb : vec3(1.0)) * diffuse_light;
}
