shader_type sky;
void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 horizon = vec3(0.065, 0.13, 0.17);
	vec3 zenith = vec3(0.008, 0.019, 0.043);
	COLOR = mix(horizon, zenith, smoothstep(0.0, 0.72, h));
}
