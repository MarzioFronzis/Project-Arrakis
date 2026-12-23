shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never, shadows_disabled;
// Cupola del cielo: gradiente, sole con alone, due lune, veli di polvere.

uniform vec3 top_col : source_color = vec3(0.35, 0.45, 0.55);
uniform vec3 hor_col : source_color = vec3(0.9, 0.75, 0.55);
uniform vec3 sun_col : source_color = vec3(1.0, 0.9, 0.7);
uniform vec3 sun_dir = vec3(0.3, 0.4, 0.5);
uniform float haze = 0.0;
uniform sampler2D ripple : repeat_enable, filter_linear_mipmap;

varying vec3 dir;

void vertex() {
	dir = VERTEX;
}

float moon(vec3 d, vec3 m, float r) {
	return smoothstep(cos(r), cos(r * 0.93), dot(d, normalize(m)));
}

void fragment() {
	vec3 d = normalize(dir);
	float h = clamp(d.y, 0.0, 1.0);
	vec3 c = mix(hor_col, top_col, pow(h, 0.55));
	float s = max(dot(d, normalize(sun_dir)), 0.0);
	float vis = 1.0 - haze;
	c += sun_col * (pow(s, 6.0) * 0.18 + pow(s, 60.0) * 0.35) * vis;
	c = mix(c, vec3(1.0, 0.97, 0.9), smoothstep(0.99935, 0.9996, s) * vis);
	float up = smoothstep(0.02, 0.2, d.y) * vis;
	c = mix(c, hor_col * 1.12, moon(d, vec3(-0.6, 0.42, -0.5), 0.034) * 0.55 * up);
	c = mix(c, hor_col * 1.05, moon(d, vec3(-0.35, 0.62, -0.7), 0.017) * 0.5 * up);
	vec2 uv = d.xz / (h + 0.22);
	float v = texture(ripple, uv * vec2(0.05, 0.22) + vec2(TIME * 0.0006, 0.0)).b;
	c = mix(c, hor_col * 1.07, smoothstep(0.52, 0.85, v) * 0.35 * smoothstep(0.0, 0.25, h));
	ALBEDO = c;
}
