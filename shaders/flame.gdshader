shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float seed = 0.0;
uniform float power = 1.0;
uniform float deep = 0.0; // klein und blaeulich

void vertex() {
	// Billboard nur um die Hochachse
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 fwd = normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	vec3 right = normalize(cross(up, fwd));
	vec3 up2 = normalize(mix(up, cross(fwd, right), 0.55));
	float sc = length(MODEL_MATRIX[0].xyz) * mix(1.0, 0.58, deep);
	vec3 w = MODEL_MATRIX[3].xyz + (right * VERTEX.x + up2 * (VERTEX.y)) * sc;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	vec2 uv = UV;
	float y = 1.0 - uv.y;
	float t = TIME + seed * 17.0;
	float n = texture(noise_tex, vec2(uv.x * 0.25 + seed, y * 0.35 - t * 0.55)).r - 0.5;
	float n2 = texture(noise_tex, vec2(seed * 0.7, t * 0.16)).r - 0.5;
	float x = (uv.x - 0.5) * 2.0 + (n * 0.42 + n2 * 0.75) * y * y;
	float h = 0.86 + n2 * 0.25;
	float yy = clamp(y / h, 0.0, 1.0);
	float w = 0.30 * pow(yy + 0.02, 0.42) * pow(1.0 - yy, 0.92) * 1.85;
	float body = smoothstep(w, w * 0.25, abs(x)) * step(y, h);
	float core = smoothstep(w * 0.75, 0.0, abs(x)) * smoothstep(0.02, 0.2, yy) * (1.0 - smoothstep(0.35, 0.95, yy));
	vec3 c = mix(vec3(1.0, 0.36, 0.06), vec3(1.0, 0.74, 0.30), core);
	c = mix(c, vec3(1.0, 0.95, 0.78), core * core);
	c = mix(c, vec3(0.15, 0.30, 1.0), smoothstep(0.16, 0.0, yy) * 0.8);
	c = mix(c, mix(vec3(0.05, 0.22, 0.75), vec3(0.45, 0.85, 1.0), core), deep * 0.88);
	ALBEDO = c * (body * 1.6 + core * 4.5) * power;
	ALPHA = clamp(body, 0.0, 1.0);
}
