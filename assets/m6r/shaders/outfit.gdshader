shader_type spatial;
render_mode cull_disabled;
// Abiti degli abitanti: stesse mappe di Narem, tinta per capo. Alfa zero = capo assente.
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : filter_linear_mipmap_anisotropic;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec4 tint[16] : source_color;
varying flat vec4 col;

void vertex() {
	col = tint[int(UV2.x * 16.0)];
	if (col.a < 0.5) {
		VERTEX = vec3(0.0, 0.9, 0.0);
	}
}

void fragment() {
	vec3 a = texture(alb, UV).rgb;
	vec3 o = texture(orm, UV).rgb;
	float l = dot(a, vec3(0.3, 0.6, 0.1));
	// La tinta sostituisce il colore ma conserva trama, polvere e usura.
	// Le zone coperte dai capi tolti sono cotte quasi nere: si riporta un minimo di trama.
	l = max(l, 0.075);
	ALBEDO = mix(max(a, vec3(0.035, 0.027, 0.020)), col.rgb * clamp(l / 0.17, 0.4, 1.5), step(max(col.r, max(col.g, col.b)), 0.995));
	AO = max(o.r, 0.55);
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = o.g;
	METALLIC = o.b;
	NORMAL_MAP = texture(nor, UV).rgb;
}