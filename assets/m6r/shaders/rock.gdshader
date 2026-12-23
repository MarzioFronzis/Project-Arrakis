shader_type spatial;
render_mode cull_disabled;
// Scansioni e pareti ricondotte a una sola palette geologica, con sabbia depositata sulle superfici alte.
uniform sampler2D diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D diff2 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor2 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint_a : source_color = vec3(0.60, 0.45, 0.35);
uniform vec3 tint_b : source_color = vec3(0.42, 0.31, 0.26);
uniform vec3 sand : source_color = vec3(0.76, 0.61, 0.44);
uniform float avg = 0.16;
uniform float hue_keep = 0.22;
uniform float nor_k = 1.0;
uniform bool wall = false;
uniform float sand_k = 1.0;
#include "common.gdshaderinc"
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 c;
	vec3 nm;
	float ao = 1.0;
	float bed = 0.5;
	float macro = vnoise(vec2(wp.x + wp.z, wp.y * 1.7) / 9.0);
	if (wall) {
		vec2 u1 = vec2(UV.x / 11.0, -UV.y / 11.0);
		vec2 u2 = vec2(UV.x / 4.3 + 0.3, -UV.y / 4.3);
		float k = smoothstep(0.30, 0.70, vnoise(UV / vec2(17.0, 9.0)));
		vec3 a = texture(diff, u1).rgb;
		vec3 b = texture(diff2, u2).rgb;
		float la = dot(a, vec3(0.333)) / avg;
		float lb = dot(b, vec3(0.333)) / 0.17;
		c = mix(a * 1.5, b * 1.5, k);
		bed = COLOR.g;
		float l = mix(la, lb, k) * mix(0.55, 1.18, COLOR.r);
		c = mix(mix(tint_b, tint_a, clamp(bed * 0.8 + 0.4 * (macro - 0.4), 0.0, 1.0)) * l, c, hue_keep);
		nm = mix(texture(nor, u1).rgb, texture(nor2, u2).rgb, k);
		ao = mix(0.45, 1.0, COLOR.r);
		// Colature scure verticali.
		c *= mix(0.80, 1.0, smoothstep(0.25, 0.6, vnoise(vec2(UV.x / 1.9, UV.y / 24.0))));
	} else {
		vec3 a = texture(diff, UV).rgb;
		float l = dot(a, vec3(0.333)) / avg;
		c = mix(mix(tint_b, tint_a, clamp(macro + 0.15, 0.0, 1.0)) * l, a * 1.5, hue_keep);
		nm = texture(nor, UV).rgb;
		ao = texture(arm, UV).r;
	}
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = nor_k;
	float up = smoothstep(0.55, 0.88, wn.y + (nm.y - 0.5) * 0.7 + (macro - 0.5) * 0.35);
	c = mix(c, sand * (0.9 + 0.2 * macro), up * 0.85 * sand_k);
	if (!FRONT_FACING) {
		c *= 0.55;
	}
	ALBEDO = clamp(c, vec3(0.0), vec3(0.85));
	ROUGHNESS = 0.92;
	SPECULAR = 0.3;
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
}