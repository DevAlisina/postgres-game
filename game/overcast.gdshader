shader_type sky;

uniform vec3 horizon : source_color = vec3(0.65, 0.71, 0.71);
uniform vec3 zenith : source_color = vec3(0.24, 0.36, 0.45);

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(cell), hash21(cell + vec2(1,0)), f.x),
		mix(hash21(cell + vec2(0,1)), hash21(cell + vec2(1,1)), f.x), f.y);
}

float cloud(vec2 p) {
	return noise2(p) * 0.57 + noise2(p * 2.09) * 0.29 + noise2(p * 4.2) * 0.14;
}

void sky() {
	float height = max(EYEDIR.y, 0.0);
	vec3 air = mix(horizon, zenith, smoothstep(0.0, 0.83, height));
	vec2 plane = EYEDIR.xz / (height + 0.27);
	float high_cloud = smoothstep(0.34, 0.68, cloud(plane * 2.9 + vec2(TIME * 0.008, 9.0)));
	float low_cloud = smoothstep(0.47, 0.75, cloud(plane * 1.7 + vec2(-TIME * 0.016, 3.0)));
	float mask = smoothstep(0.015, 0.22, height);
	float sunlight = pow(max(dot(EYEDIR, normalize(vec3(-0.7, 0.43, -0.48))), 0.0), 15.0);
	air = mix(air, vec3(0.73, 0.76, 0.74), high_cloud * mask * 0.72);
	air = mix(air, vec3(0.30, 0.35, 0.39), low_cloud * mask * 0.8);
	COLOR = air + vec3(0.30, 0.23, 0.13) * sunlight * (1.0 - low_cloud * 0.68);
}
