shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D puff_texture : source_color, filter_linear;
uniform float cloud_opacity : hint_range(0.0,1.0) = 1.0;
uniform float age = 0.0;
varying float variation;
void vertex() {
	// Camera-facing particles with per-instance position/size. Keep cloud expansion.
	float sx = length(MODELVIEW_MATRIX[0].xyz);
	float sy = length(MODELVIEW_MATRIX[1].xyz);
	MODELVIEW_MATRIX = mat4(vec4(sx,0,0,0), vec4(0,sy,0,0), vec4(0,0,1,0),MODELVIEW_MATRIX[3]);
	vec3 drift = vec3(sin(age * 1.1 + INSTANCE_CUSTOM.x * 6.28), sin(age * 1.7 + INSTANCE_CUSTOM.y * 6.28), cos(age + INSTANCE_CUSTOM.x * 6.28)) * 0.09;
	MODELVIEW_MATRIX[3].xyz += (VIEW_MATRIX * vec4(drift,0.0)).xyz;
	float a = INSTANCE_CUSTOM.x * 6.2831853 + age * mix(-0.16,0.16,INSTANCE_CUSTOM.y);
	mat2 rotation = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	VERTEX.xy = rotation * VERTEX.xy;
	variation = INSTANCE_CUSTOM.y;
}
void fragment() {
	float puff = texture(puff_texture, UV).a;
	ALBEDO = mix(vec3(0.21,0.26,0.29),vec3(0.50,0.56,0.57),variation);
	ALPHA = puff * cloud_opacity * 0.76;
}
