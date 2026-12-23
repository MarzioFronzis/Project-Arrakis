shader_type spatial;
// Terreno: normali cotte, increspature eoliche, facce di scivolamento, roccia sui pendii, scia del verme.
#include "common.gdshaderinc"
uniform sampler2D nor_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mask_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D ripples : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float extent = 512.0;
uniform vec3 sand_a : source_color = vec3(0.80, 0.66, 0.49);
uniform vec3 sand_b : source_color = vec3(0.70, 0.54, 0.38);
uniform vec3 rock_tint : source_color = vec3(0.56, 0.42, 0.33);
uniform float wind_blow = 0.0;
// Scia del verme: punti xz, z = rialzo, w = raggio.
uniform vec4 trail[24];
uniform int trail_n = 0;
varying vec3 wp;
varying float v_trail;
varying vec2 v_slope;

vec2 mound(vec2 p) {
	float best = 1e6;
	float lift = 0.0;
	for (int i = 0; i < trail_n - 1; i++) {
		vec2 a = trail[i].xy;
		vec2 b = trail[i + 1].xy;
		vec2 d = b - a;
		float t = clamp(dot(p - a, d) / max(dot(d, d), 0.01), 0.0, 1.0);
		float r = mix(trail[i].w, trail[i + 1].w, t);
		float up = mix(trail[i].z, trail[i + 1].z, t);
		float q = length(p - a - d * t) / max(r, 0.1);
		// Solo il segmento piu' vicino: profilo continuo lungo tutta la scia.
		if (q < best) {
			best = q;
			lift = up;
		}
	}
	float prof = exp(-best * best * 1.6) - 0.22 * exp(-(best - 1.9) * (best - 1.9) * 3.0);
	return vec2(prof * lift, smoothstep(2.6, 0.6, best) * clamp(abs(lift) * 0.7, 0.0, 1.0));
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_trail = 0.0;
	v_slope = vec2(0.0);
	if (trail_n > 1) {
		vec2 m = mound(wp.xz);
		VERTEX.y += m.x;
		wp.y += m.x;
		v_trail = m.y;
		// Pendenza del cumulo calcolata nel vertice: ombreggiatura continua, niente facce.
		if (m.y > 0.001) {
			v_slope = vec2(mound(wp.xz + vec2(0.6, 0.0)).x - m.x, mound(wp.xz + vec2(0.0, 0.6)).x - m.x) / 0.6;
		}
	}
}

void fragment() {
	vec2 uv = wp.xz / extent + 0.5;
	vec3 n = normalize(texture(nor_map, uv).xzy * 2.0 - 1.0);
	vec4 m = texture(mask_map, uv);
	float dist = length(CAMERA_POSITION_WORLD - wp);
	if (v_trail > 0.02) {
		n = normalize(vec3(n.x / n.y - v_slope.x, 1.0, n.z / n.y - v_slope.y));
	}
	const vec2 W = vec2(0.9135, 0.4067);
	vec2 q = vec2(dot(wp.xz, W), dot(wp.xz, vec2(-W.y, W.x)));
	// Campi larghi: l'ampiezza e la direzione delle increspature non sono mai uniformi.
	float broad = vnoise(wp.xz / 23.0);
	float mid = vnoise(wp.xz / 7.3 + 4.0);
	float flat_k = smoothstep(0.80, 0.93, n.y);
	float rip = flat_k * (1.0 - m.b) * smoothstep(0.15, 0.65, broad * 0.7 + mid * 0.45) * (1.0 - v_trail);
	vec2 wq = q + vec2(0.35 * vnoise(q / 3.1) + 1.1 * vnoise(q / 11.0), 0.0);
	vec4 r1 = texture(ripples, wq / 6.0);
	vec4 r2 = texture(ripples, wq.xy / 31.0 + 0.37);
	vec2 d1 = (r1.xy * 2.0 - 1.0) * vec2(1.0, -1.0);
	vec2 d2 = (r2.xy * 2.0 - 1.0) * vec2(1.0, -1.0);
	float f1 = 1.0 - smoothstep(18.0, 75.0, dist);
	float f2 = 1.0 - smoothstep(120.0, 420.0, dist);
	vec2 dd = d1 * rip * f1 * 0.85 + d2 * 0.16 * f2 * flat_k * (1.0 - m.b);
	vec2 g1 = texture(grain_nor, wp.xz / 1.9).xy * 2.0 - 1.0;
	vec2 g2 = texture(grain_nor, wp.zx / 0.47).xy * 2.0 - 1.0;
	dd = vec2(dd.x * W.x - dd.y * W.y, dd.x * W.y + dd.y * W.x);
	dd += (g1 * 0.22 + g2 * 0.20 * (1.0 - smoothstep(4.0, 16.0, dist))) * (1.0 - smoothstep(10.0, 45.0, dist)) * vec2(1.0, -1.0);
	vec3 sn = normalize(n + vec3(dd.x, 0.0, dd.y));

	float lum = dot(texture(grain_diff, wp.xz / 2.3).rgb, vec3(0.333)) / 0.27;
	float lum2 = dot(texture(grain_diff, wp.xz / 37.0).rgb, vec3(0.333)) / 0.27;
	float tone = clamp(0.40 + 0.55 * (broad - 0.5) + 0.7 * (m.a - 0.5) + 0.35 * (lum2 - 1.0), 0.0, 1.0);
	vec3 col = mix(sand_b, sand_a, tone);
	col *= mix(1.0, lum, 0.35 * (1.0 - smoothstep(6.0, 60.0, dist)));
	// Granuli scuri raccolti nei solchi delle increspature.
	col *= mix(1.0, mix(0.80, 1.07, r1.a), rip * f1);
	col = mix(col, col * vec3(0.90, 0.86, 0.82), m.b * 0.7);
	col *= 1.0 - 0.22 * v_trail;

	// Pietrisco e roccia affiorante.
	float gr = smoothstep(0.02, 0.5, m.r + 0.35 * (mid - 0.55)) * smoothstep(0.0, 0.06, m.r);
	vec3 gc = texture(gravel_diff, wp.xz / 2.6).rgb * 1.55;
	col = mix(col, mix(gc, sand_b, 0.35), gr);
	float steep = smoothstep(0.80, 0.62, n.y) * smoothstep(0.1, 0.5, m.r);
	float rough = 0.93;
	if (steep > 0.01) {
		vec3 an = abs(n);
		float s = extent > 1000.0 ? 90.0 : 9.0;
		vec3 cx = texture(rock_diff, wp.zy / s).rgb;
		vec3 cz = texture(rock_diff, wp.xy / s).rgb;
		vec3 rc = mix(cx, cz, an.z / max(an.x + an.z, 0.01));
		float rl = dot(rc, vec3(0.333)) / 0.16;
		vec3 rk = mix(rc * 2.0, rock_tint * rl, 0.75);
		col = mix(col, rk, steep);
	}
	// Veli di sabbia trascinati dal vento.
	if (wind_blow > 0.01) {
		vec2 s = vec2(q.x * 0.10 - TIME * 1.1, q.y * 0.55 + 0.6 * vnoise(q / 9.0));
		float veil = smoothstep(0.52, 0.85, vnoise(s) * 0.65 + vnoise(s * vec2(3.1, 2.3) + 7.0) * 0.35);
		col = mix(col, sand_a * 1.05, veil * wind_blow * 0.55 * (1.0 - steep));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	AO = mix(0.42, 1.0, m.g) * mix(1.0, 0.88 + 0.12 * r1.a, rip * f1);
	AO_LIGHT_AFFECT = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(sn, 0.0)).xyz);
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float b = LIGHT_IS_DIRECTIONAL ? baked_sun(wp.xz) : 1.0;
	// Sabbia: diffusione ruvida, leggero alone in controluce e retro-riflessione.
	float rough_d = clamp((nl + 0.06) / 1.06, 0.0, 1.0);
	float lv = clamp(dot(LIGHT, VIEW), 0.0, 1.0);
	rough_d *= 0.94 + 0.16 * pow(lv, 4.0);
	vec3 h = normalize(LIGHT + VIEW);
	float fres = pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 4.0);
	DIFFUSE_LIGHT += rough_d * ATTENUATION * b * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, h), 0.0, 1.0), 14.0) * fres * 0.10 * step(0.0, nl) * ATTENUATION * b * LIGHT_COLOR / PI;
}