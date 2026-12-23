// Funzioni comuni M6R: mappa del settore, ombre precalcolate, risposta della sabbia.
uniform sampler2D near_sun : filter_linear, repeat_disable;
uniform sampler2D far_sun : filter_linear, repeat_disable;
uniform vec3 sun_pick = vec3(1.0, 0.0, 0.0);

float baked_sun(vec2 xz) {
	float n = dot(textureLod(near_sun, xz / 512.0 + 0.5, 0.0).rgb, sun_pick);
	float f = dot(textureLod(far_sun, xz / 6144.0 + 0.5, 0.0).rgb, sun_pick);
	vec2 a = abs(xz);
	return mix(n, f, smoothstep(244.0, 254.0, max(a.x, a.y)));
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}