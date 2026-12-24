shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Duenner Rauchfaden ueber der Flamme.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float seed = 0.0;
uniform float strength = 1.0;
void vertex() {
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 right = normalize(cross(up, normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz)));
	vec3 w = MODEL_MATRIX[3].xyz + right * VERTEX.x + up * VERTEX.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() {
	float y = 1.0 - UV.y;
	float x = (UV.x - 0.5) * 2.0;
	float t = TIME * 0.11 + seed * 7.0;
	float a = 0.0;
	for (int i = 0; i < 2; i++) {
		float k = float(i);
		float path = (texture(noise_tex, vec2(seed + k * 0.31, y * 0.32 - t)).r - 0.5) * 2.2 * y + (texture(noise_tex, vec2(seed * 3.0 + k * 0.17, y * 0.9 - t * 1.7)).r - 0.5) * 0.7 * y;
		float w = 0.030 + 0.14 * y * y;
		a += exp(-pow((x - path) / w, 2.0)) * (0.7 - 0.3 * k) / (1.0 + y * 2.2);
	}
	ALBEDO = vec3(0.62, 0.58, 0.55);
	ALPHA = a * 0.17 * strength * smoothstep(0.0, 0.10, y) * smoothstep(1.0, 0.45, y) * smoothstep(1.0, 0.8, abs(x));
}
