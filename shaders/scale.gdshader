shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// Silberne Drachenschuppe: Wuchsringe, feine Laengsriefen, leichter Perlmuttschimmer.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec2 q;
void vertex() { q = UV; }
float relief(vec2 p) {
	float r = p.y - 0.30 * p.x * p.x + (texture(noise_tex, p * 0.3).r - 0.5) * 0.07; // Wuchsringe, zur Spitze gebogen
	float ring = smoothstep(0.0, 0.25, fract(r * 7.0)) * smoothstep(1.0, 0.85, fract(r * 7.0));
	return 0.10 * ring + 0.26 * texture(noise_tex, vec2(p.x * 1.5, p.y * 0.16)).r;
}
void fragment() {
	float h = relief(q);
	float gx = relief(q + vec2(0.012, 0.0)) - h;
	float gy = relief(q + vec2(0.0, 0.006)) - h;
	float edge = smoothstep(0.80, 1.0, abs(q.x));
	float face = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec3 pearl = 0.5 + 0.5 * cos(6.283 * (vec3(0.0, 0.33, 0.67) + face * 1.3 + q.y * 0.5));
	ALBEDO = mix(vec3(0.34, 0.38, 0.44), pearl * 0.45, 0.16) * mix(0.62, 1.0, smoothstep(0.08, 0.24, h) * mix(0.45, 1.0, smoothstep(0.0, 0.3, q.y))) * (1.0 - 0.35 * edge);
	METALLIC = 0.88;
	ROUGHNESS = 0.25 + 0.16 * texture(noise_tex, q * 0.9).r;
	NORMAL_MAP = vec3(0.5 - gx * 1.1, 0.5 + gy * 1.1, 1.0);
	EMISSION = vec3(0.004, 0.005, 0.006);
}
