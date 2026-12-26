shader_type spatial;
render_mode specular_schlick_ggx;
// Klares rotes Elixier. Der Blick wird gebrochen, laeuft durch die Kugel und trifft dahinter den Tisch;
// unterwegs schluckt die Fluessigkeit alles ausser Rot, und leuchtende Schlieren kreisen darin.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D wood_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float level = 0.395;
const vec3 MIDDLE = vec3(0.0, 0.352, 0.0);
const float RADIUS = 0.334;
varying vec3 o;
varying vec3 on;
varying vec3 eye;

void vertex() {
	// Die Oberflaeche schwappt ganz leicht
	float top = smoothstep(level - 0.03, level, VERTEX.y);
	VERTEX.y += top * 0.0035 * (sin(TIME * 0.9 + VERTEX.x * 7.0) + sin(TIME * 0.63 + VERTEX.z * 8.0));
	o = VERTEX;
	on = NORMAL;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

// Schlieren an einem Ort: innen dreht es sich schneller als aussen
float swirl(vec3 p) {
	float r = length(p.xz);
	float a = TIME * (0.34 - 0.55 * r) + p.y * 3.0;
	vec2 s = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p.xz;
	float bend = texture(noise_tex, s * 0.32 + vec2(0.0, p.y * 0.3 - TIME * 0.016)).r - 0.5;
	return texture(noise_tex, s * vec2(0.42, 0.30) + bend * 0.35 + vec2(p.y * 0.45 - TIME * 0.022, p.y * 0.2)).r;
}

void fragment() {
	vec3 n = normalize(on);
	vec3 view = normalize(o - eye);
	vec3 dir = refract(view, n, 0.80);
	// Weg durch die Fluessigkeit: bis zur Kugelwand, hoechstens bis zum Spiegel
	vec3 m = o - MIDDLE;
	float b = dot(m, dir);
	float len = max(-b + sqrt(max(b * b - dot(m, m) + RADIUS * RADIUS, 0.0)), 0.02);
	if (dir.y > 0.02) {
		len = min(len, max((level - o.y) / dir.y, 0.02));
	}
	vec3 leave = o + dir * len;
	// Dahinter: Holz im Kerzenschein, zur Ferne hin dunkler
	vec3 out_dir = normalize(mix(dir, view, 0.45));
	vec3 behind = vec3(0.075, 0.035, 0.016);
	if (out_dir.y < -0.02) {
		vec2 hit = leave.xz - out_dir.xz * (max(leave.y, 0.0) / out_dir.y);
		vec3 wood = texture(wood_tex, hit * 0.16 + 0.31).rgb;
		behind = mix(behind, wood * 0.85, exp(-length(hit) * 0.7));
	}
	float glow = 0.0;
	float spark = 0.0;
	for (int i = 0; i < 5; i++) {
		vec3 s = o + dir * len * (float(i) + 0.5) / 5.0;
		float v = swirl(s);
		glow += smoothstep(0.50, 0.74, v);
		float g = texture(noise_tex, s.xz * 5.0 + vec2(s.y * 3.0 - TIME * 0.05, TIME * 0.02)).r;
		spark += smoothstep(0.80, 0.90, g) * smoothstep(0.45, 0.65, v);
	}
	vec3 c = behind * exp(-vec3(1.3, 7.0, 8.5) * len);
	c += vec3(0.016, 0.0003, 0.0008) * (1.0 - exp(-len * 5.0));
	c += vec3(0.125, 0.0035, 0.004) * glow * 0.2 * (1.0 - exp(-len * 6.0));
	c += vec3(1.0, 0.38, 0.12) * spark * 0.018;
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	c += vec3(0.045, 0.001, 0.002) * smoothstep(0.45, 1.0, rim);
	float top = smoothstep(0.80, 0.97, n.y) * step(level - 0.03, o.y);
	ALBEDO = vec3(0.05, 0.002, 0.003);
	EMISSION = c;
	ROUGHNESS = mix(0.35, 0.06, top);
	SPECULAR = mix(0.05, 0.35, top);
}
