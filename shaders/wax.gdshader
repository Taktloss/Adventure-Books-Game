shader_type spatial;
render_mode specular_schlick_ggx;
// Kerzenwachs: Streuung plus Gluehen, das von der Flamme nach unten abklingt.
uniform vec3 wax_color : source_color = vec3(0.93, 0.76, 0.50);
uniform float top = 0.5;       // Objekthoehe des Dochts
uniform float glow = 1.0;
uniform float deep = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 o;
void vertex() { o = VERTEX; }
void fragment() {
	float n = texture(noise_tex, o.xy * 2.0 + o.z).r;
	float d = max(top - o.y, 0.0);
	float flick = 0.88 + 0.24 * texture(noise_tex, vec2(TIME * 0.17, top)).r;
	float thin = 0.65 + 0.35 * (1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
	ALBEDO = wax_color * mix(0.85, 1.05, n);
	vec3 tone = mix(vec3(1.0, 0.60, 0.20), vec3(1.0, 0.44, 0.12), smoothstep(0.0, 0.26, d));
	tone = mix(tone, vec3(0.10, 0.30, 0.42), deep);
	EMISSION = tone * glow * flick * thin * (1.15 * exp(-d * 9.0) + 0.30 * exp(-d * 2.8));
	SSS_STRENGTH = 0.35;
	SSS_TRANSMITTANCE_COLOR = vec4(1.0, 0.62, 0.30, 1.0);
	SSS_TRANSMITTANCE_DEPTH = 0.12;
	ROUGHNESS = mix(0.34, 0.5, n);
	SPECULAR = 0.45;
}
