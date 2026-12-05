shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never;
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(0.025, 0.04, 0.06);
	ALPHA = (1.0 - smoothstep(0.38, 1.0, length(p))) * 0.50;
}
