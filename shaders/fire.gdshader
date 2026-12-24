shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
void fragment() {
	float y = 1.0 - UV.y;
	float n = texture(noise_tex, vec2(UV.x * 0.9, y * 0.5 - TIME * 0.45)).r * 0.65
		+ texture(noise_tex, vec2(UV.x * 2.1 + 0.4, y * 1.1 - TIME * 0.85)).r * 0.35;
	float m = 1.0 - abs(UV.x - 0.5) * 2.0;
	float f = clamp(n * 1.5 + m * 0.9 - y * 1.75 - 0.42, 0.0, 1.0) * smoothstep(0.0, 0.25, m) * smoothstep(0.0, 0.06, y);
	vec3 c = mix(vec3(0.9, 0.16, 0.02), vec3(1.0, 0.62, 0.18), smoothstep(0.1, 0.6, f));
	ALBEDO = c * f * 1.9;
	ALPHA = clamp(f * 2.0, 0.0, 1.0);
}
