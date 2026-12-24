shader_type spatial;
render_mode specular_schlick_ggx;
// Rotes Elixier: dunkel, wo der Lichtweg lang ist, leuchtend am Boden und auf der lichtabgewandten Seite.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float level = 0.38;
uniform vec3 light_dir = vec3(-0.55, 0.75, -0.25);
varying vec3 o;
varying vec3 on;
void vertex() { o = VERTEX; on = NORMAL; }
void fragment() {
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 n = normalize(on);
	float top = smoothstep(0.80, 0.97, n.y) * step(level - 0.03, o.y);
	float thru = clamp(0.5 - 0.5 * dot(n, normalize(light_dir)), 0.0, 1.0);
	float wave = texture(noise_tex, o.xy * 1.7 + vec2(TIME * 0.006, o.z)).r;
	vec3 deep = vec3(0.095, 0.002, 0.005);
	vec3 lit = vec3(0.72, 0.022, 0.020);
	float t = pow(thru, 2.2) * 0.75 + 0.30 * smoothstep(0.55, 1.0, f) + 0.25 * smoothstep(0.16, 0.03, o.y);
	t *= mix(0.75, 1.25, wave);
	vec3 c = mix(deep, lit, clamp(t, 0.0, 1.0));
	float r = length(o.xz);
	vec3 surf = mix(vec3(0.20, 0.006, 0.010), vec3(0.50, 0.020, 0.018), smoothstep(0.20, 0.31, r));
	c = mix(c, surf, top);
	ALBEDO = c * 0.26;
	EMISSION = c * 0.13;
	ROUGHNESS = mix(0.35, 0.05, top);
	SPECULAR = mix(0.05, 0.35, top);
}
