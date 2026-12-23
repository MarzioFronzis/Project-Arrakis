shader_type spatial;
render_mode specular_disabled;
// Sabbia/roccia: maschere nei vertici (R roccia, G spezia), increspature da texture economica.

uniform sampler2D ripple : repeat_enable, filter_linear_mipmap;
uniform sampler2D rock_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 sand_light : source_color = vec3(0.882, 0.765, 0.588);
uniform vec3 sand_dark : source_color = vec3(0.741, 0.569, 0.365);
uniform vec3 spice_col : source_color = vec3(0.639, 0.357, 0.196);
uniform vec3 rock_col : source_color = vec3(0.50, 0.385, 0.31);
uniform float far_r = 0.0;
uniform float mound = 0.0;

varying vec3 wpos;
varying vec3 wnor;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize(mat3(MODEL_MATRIX) * NORMAL);
	if (far_r > 0.0) {
		float d = distance(wpos.xz, CAMERA_POSITION_WORLD.xz);
		VERTEX.y -= 26.0 * (1.0 - smoothstep(far_r * 0.75, far_r * 1.25, d));
	}
}

void fragment() {
	float d = length(VERTEX);
	float rock = smoothstep(0.25, 0.65, COLOR.r + (texture(ripple, wpos.xz * 0.031).b - 0.5) * 0.35);
	float spice = COLOR.g;
	if (mound > 0.0) {
		rock = 0.0;
		spice = 0.0;
	}
	vec3 r1 = texture(ripple, wpos.xz * 0.16).rgb;
	vec3 r2 = texture(ripple, wpos.zx * 0.021 + 0.37).rgb;
	float fade = 1.0 - smoothstep(30.0, 150.0, d);
	vec2 bump = (r1.rg - 0.5) * fade + (r2.rg - 0.5) * 0.35;
	bump *= (1.0 - rock) * 0.75;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump.x, 0.0, bump.y, 0.0)).xyz);

	float slope = clamp((1.0 - normalize(wnor).y) * 5.0, 0.0, 1.0);
	vec3 sand = mix(sand_light, sand_dark, clamp(slope * 0.75 + (r2.b - 0.5) * 0.7, 0.0, 1.0));
	sand *= 0.93 + 0.14 * mix(0.5, r1.b, fade);
	sand = mix(sand, spice_col, spice * 0.55);
	// Pareti: campionamento verticale per mostrare gli strati.
	vec3 wall = texture(rock_tex, vec2((wpos.x + wpos.z) * 0.045, wpos.y * 0.09)).rgb;
	vec3 flat_r = texture(rock_tex, wpos.xz * 0.07).rgb;
	vec3 rk = rock_col * mix(flat_r, wall, slope) * 1.3;
	rk = mix(rk, sand, (1.0 - slope) * 0.32 * r2.b);
	ALBEDO = mix(sand, rk, rock);
	ROUGHNESS = 1.0;
}
