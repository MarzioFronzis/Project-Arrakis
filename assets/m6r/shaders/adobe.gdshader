shader_type spatial;
// Terra cruda, stoffa e legno del rifugio: proiezione triplanare, occlusione cotta nei vertici, sabbia depositata.
render_mode cull_disabled;
uniform sampler2D diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.7);
uniform float avg = 0.25;
uniform float scale = 0.4;
uniform float depth = 1.0;
uniform float tex_k = 0.8;
uniform float sand_k = 0.6;
uniform float base_dust = 0.0;
uniform float backlight = 0.0;
uniform vec3 sand : source_color = vec3(0.76, 0.61, 0.44);
#include "common.gdshaderinc"
varying vec3 lp;
varying vec3 ln;
varying vec3 wp;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 w = pow(abs(ln), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 q = lp * scale;
	vec3 c = texture(diff, q.zy).rgb * w.x + texture(diff, q.xz).rgb * w.y + texture(diff, q.xy).rgb * w.z;
	vec3 nx = texture(nor, q.zy).xyz * 2.0 - 1.0;
	vec3 ny = texture(nor, q.xz).xyz * 2.0 - 1.0;
	vec3 nz = texture(nor, q.xy).xyz * 2.0 - 1.0;
	vec3 dn = vec3(0.0, nx.y, nx.x) * w.x + vec3(ny.x, 0.0, ny.y) * w.y + vec3(nz.x, nz.y, 0.0) * w.z;
	vec3 n = normalize(ln + dn * depth);
	float big = vnoise(vec2(lp.x + lp.z, lp.y) * 0.55);
	float l = mix(1.0, dot(c, vec3(0.333)) / avg, tex_k);
	float ao = COLOR.r;
	vec3 col = tint * l * mix(0.82, 1.12, big) * mix(0.62, 1.0, ao);
	float dust = max(sand_k * smoothstep(0.55, 0.95, ln.y + (big - 0.5) * 0.5), base_dust * smoothstep(1.1, 0.0, lp.y + big * 0.7));
	col = mix(col, sand, dust);
	ALBEDO = col;
	ROUGHNESS = 0.93;
	SPECULAR = 0.25;
	AO = ao;
	AO_LIGHT_AFFECT = 0.2;
	BACKLIGHT = vec3(backlight) * col;
	vec3 wn = normalize(mat3(MODEL_MATRIX) * n);
	NORMAL = normalize((VIEW_MATRIX * vec4(FRONT_FACING ? wn : -wn, 0.0)).xyz);
}