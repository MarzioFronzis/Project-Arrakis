shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
uniform vec3 dark : source_color = vec3(0.52, 0.40, 0.29);
varying float a;

void vertex() {
	a = COLOR.a;
}

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float edge = smoothstep(1.0, 0.72, x);
	float v = fract(UV.y * 7.5 + abs(UV.x - 0.5) * 1.6);
	float lug = smoothstep(0.42, 0.52, v) * smoothstep(1.0, 0.9, v);
	ALBEDO = dark * mix(0.80, 1.08, lug);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	ALPHA = a * edge * mix(0.34, 0.62, lug);
}