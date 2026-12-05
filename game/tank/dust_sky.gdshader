shader_type sky;
// Original stylized twilight sky; lightweight analytic clouds.
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void sky() {
	vec3 d=normalize(EYEDIR);
	float h=max(d.y,0.0);
	vec3 sun_dir=normalize(vec3(-0.73,0.375,0.57));
	float sun=max(dot(d,sun_dir),0.0);
	vec3 horizon=mix(vec3(0.27,0.38,0.49),vec3(0.95,0.52,0.28),pow(sun,6.0));
	vec3 zenith=vec3(0.055,0.15,0.29);
	vec3 col=mix(horizon,zenith,smoothstep(0.0,0.85,h));
	col+=vec3(0.24,0.10,0.21)*exp(-pow((h-0.19)*5.0,2.0))*(1.0-sun*0.55);
	vec2 p=d.xz/max(0.12,h+0.17)*2.2;
	float n=noise(p)*0.55+noise(p*2.1+4.0)*0.28+noise(p*4.3)*0.17;
	float cloud=smoothstep(0.49,0.73,n)*smoothstep(0.01,0.20,h);
	vec3 cloud_col=mix(vec3(0.18,0.21,0.36),vec3(0.92,0.48,0.32),pow(sun,5.0));
	col=mix(col,cloud_col,cloud*0.58);
	col+=vec3(1.0,0.48,0.16)*pow(sun,60.0)*0.45;
	col+=vec3(2.0,1.15,0.50)*smoothstep(0.9987,0.9994,sun);
	COLOR=mix(col,vec3(0.17,0.23,0.27),smoothstep(0.0,0.4,-d.y));
}
