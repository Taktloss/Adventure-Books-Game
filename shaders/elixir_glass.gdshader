shader_type spatial;
render_mode cull_back, specular_schlick_ggx, depth_draw_always;
// Dickes Glas: bricht das Bild dahinter (auch die Fluessigkeit, die vorher undurchsichtig gezeichnet wird).
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
varying vec3 o;
void vertex() { o = VERTEX; }
void fragment() {
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float dist = max(-VERTEX.z, 0.5);
	vec2 off = NORMAL.xy * vec2(1.0, -1.0) * (0.02 + 0.10 * f * f) / dist;
	vec3 bg = textureLod(screen_tex, SCREEN_UV - off, 0.8).rgb;
	// Wandstaerke: am Umriss lang durch gruenlich graues Glas
	vec3 c = bg * mix(vec3(0.95, 0.97, 0.94), vec3(0.34, 0.38, 0.33), pow(f, 3.2));
	float inner = smoothstep(0.80, 0.86, f) * smoothstep(0.95, 0.89, f);
	c += vec3(0.10, 0.095, 0.08) * inner * 0.5 + vec3(0.003);
	ALBEDO = vec3(0.0);
	EMISSION = c;
	ROUGHNESS = 0.07;
	SPECULAR = 0.32;
}
