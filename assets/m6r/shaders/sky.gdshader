shader_type sky;
// Cielo HDR reale ruotato sul sole di scena, con foschia di polvere all'orizzonte.
uniform sampler2D pano : filter_linear, repeat_enable, hint_default_black;
uniform float sky_u = 0.5;
uniform float sun_az = 0.0;
uniform float energy = 1.0;
uniform float saturation = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 haze : source_color = vec3(0.8, 0.7, 0.6);
uniform float haze_energy = 1.0;
uniform float haze_h = 0.12;
uniform float haze_full = 0.0;
uniform float peak = 30.0;

void sky() {
	vec3 d = EYEDIR;
	float az = atan(d.z, d.x);
	float u = sky_u + (az - sun_az) / TAU;
	float el = asin(clamp(d.y, -1.0, 1.0));
	float v = 0.5 - max(el, 0.004) / PI;
	vec3 c = min(textureLod(pano, vec2(u, v), 0.0).rgb, vec3(peak));
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, saturation) * tint * energy;
	float h = max(haze_full, exp(-max(d.y, 0.0) / haze_h));
	COLOR = mix(c, haze * haze_energy, h);
}