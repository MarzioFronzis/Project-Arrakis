shader_type spatial;
// Sbuffo di sabbia: cartellone morbido, illuminato in modo semplice e sfumato contro le superfici.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 lit : source_color = vec3(0.9, 0.75, 0.55);
uniform vec3 shade : source_color = vec3(0.45, 0.36, 0.28);
uniform float soft = 1.5;
varying flat vec2 cell;

void vertex() {
	mat4 mw = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	mw = mw * mat4(vec4(cos(INSTANCE_CUSTOM.x), -sin(INSTANCE_CUSTOM.x), 0.0, 0.0), vec4(sin(INSTANCE_CUSTOM.x), cos(INSTANCE_CUSTOM.x), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	float s = length(MODEL_MATRIX[0].xyz);
	// A ridosso dell'obiettivo sarebbe comunque trasparente: si chiude e non riempie lo schermo.
	s *= step(2.0, -(VIEW_MATRIX * MODEL_MATRIX[3]).z);
	mw = mw * mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mw;
	cell = vec2(float(INSTANCE_ID % 2), float((INSTANCE_ID / 2) % 2)) * 0.5;
}

void fragment() {
	vec4 t = texture(tex, UV * 0.5 + cell);
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float d = clamp((VERTEX.z - v.z / v.w) / soft, 0.0, 1.0);
	float near = smoothstep(0.6, 3.5, -VERTEX.z);
	ALBEDO = mix(shade, lit, t.r) * COLOR.rgb;
	ALPHA = t.a * COLOR.a * d * near;
}