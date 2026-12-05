shader_type spatial;
render_mode cull_disabled;
uniform sampler2D ripple_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float detail = 1.0;
uniform float reflect_strength = 0.5;
void fragment(){
	vec2 uv=UV*vec2(8.0,6.0);
	float a=sin(uv.x*7.0+uv.y*2.0+TIME*0.8);
	float b=cos(uv.y*9.0-uv.x*1.7-TIME*0.55);
	vec3 tex=texture(ripple_texture,uv+vec2(a,b)*0.018*detail).rgb;
	float fresnel=pow(1.0-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.0,1.0),3.0);
	ALBEDO=mix(tex*vec3(0.30,0.57,0.62),vec3(0.30,0.41,0.55),fresnel*reflect_strength);
	ROUGHNESS=mix(0.76,0.29,reflect_strength);
	METALLIC=0.06*reflect_strength;
	NORMAL_MAP=vec3(0.5+a*0.035*detail,0.5+b*0.035*detail,1.0);
}
