shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_back;
// Duenner Bodennebel auf dem Tisch, liegt unterhalb der Buchseiten.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float amount = 0.0;
uniform float seed = 0.0;
varying vec2 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	vec2 q = w * 0.16 + seed;
	float a = texture(noise_tex, q + vec2(TIME * 0.006, TIME * 0.003)).r;
	float b = texture(noise_tex, q * 2.1 - vec2(TIME * 0.009, -TIME * 0.004) + a * 0.25).r;
	float d = smoothstep(0.46, 0.80, a * 0.6 + b * 0.55);
	vec2 e = smoothstep(vec2(0.0), vec2(0.25), UV) * smoothstep(vec2(1.0), vec2(0.75), UV);
	ALBEDO = vec3(0.075, 0.120, 0.112);
	ALPHA = d * e.x * e.y * amount * 0.20;
}
