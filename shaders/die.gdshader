shader_type spatial;
render_mode specular_schlick_ggx;
// W20 aus poliertem Labradorit: Schichten im Stein werden entlang des gebrochenen Sehstrahls
// abgetastet (vorgetaeuschte Tiefe), der Farbschimmer haengt vom Blickwinkel ab.
// numbers: R = Zahl, G = Rahmen und Ranken, B = Vertiefung.
uniform sampler2D numbers : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform bool edge = false;
uniform vec3 glow_color : source_color = vec3(1.0, 0.72, 0.25);
uniform vec3 glow_dir = vec3(0.0, 1.0, 0.0); // Objektraum: Flaeche mit dem Ergebnis
uniform float glow = 0.0;
uniform float settle = 0.0; // 1 = Ergebnisflaeche ruhig und dunkel, andere Zahlen gedaempft
varying vec3 o;
varying vec3 on;
varying vec3 cam;

void vertex() {
	o = VERTEX;
	on = NORMAL;
	cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

float n3(vec3 p) { // raeumliches Rauschen aus zwei schraegen Schnitten
	return 0.5 * (texture(noise_tex, p.xy + p.z * vec2(0.37, 0.61)).r + texture(noise_tex, p.zy * 1.13 + p.x * vec2(0.53, 0.29)).r);
}

void fragment() {
	vec3 n = normalize(on);
	vec3 vd = normalize(o - cam);
	vec3 rd = refract(vd, n, 0.66);
	const vec3 LAM = vec3(0.48, 0.74, 0.47);
	vec3 stone = vec3(0.0);
	float weight = 1.0;
	for (int i = 0; i < 4; i++) {
		vec3 p = o + rd * (0.012 + 0.040 * float(i));
		float warp = n3(p * 1.5);
		float band = dot(p, LAM) * 21.0 + warp * 7.0;
		float s = 0.5 + 0.5 * sin(band);
		vec3 c = mix(vec3(0.050, 0.012, 0.115), vec3(0.008, 0.032, 0.120), s);
		c = mix(c, vec3(0.004, 0.090, 0.105), smoothstep(0.70, 1.0, 0.5 + 0.5 * sin(band * 0.57 + 1.7)));
		float vein = smoothstep(0.020, 0.0, abs(n3(p * 3.1 + 0.2) - 0.5));
		c += vec3(0.10, 0.10, 0.16) * vein * 0.55;
		// Labradoreszenz: Lamellen spiegeln nur in einem schmalen Winkelbereich
		float ang = dot(rd, normalize(LAM + (warp - 0.5) * 1.1));
		float flash = pow(0.5 + 0.5 * cos(ang * 9.0 + warp * 5.0 + float(i) * 0.7), 5.0);
		vec3 hue = 0.5 + 0.5 * cos(6.2832 * (vec3(0.62, 0.36, 0.12) + ang * 0.55 + s * 0.22));
		hue = mix(hue, vec3(0.05, 0.42, 0.75), 0.45);
		c += hue * flash * 0.60 * smoothstep(0.42, 0.62, warp);
		stone += c * weight * 0.20;
		weight *= 0.72;
	}
	// Risse knapp unter der Politur
	vec3 q = o + rd * 0.006;
	float crack = smoothstep(0.012, 0.0, abs(n3(q * 2.3 + 0.7) - 0.47)) * smoothstep(0.45, 0.62, n3(q * 1.1));
	stone += vec3(0.16, 0.17, 0.24) * crack;

	float top = smoothstep(0.97, 0.99, dot(n, glow_dir));
	float calm = settle * top;
	stone = mix(stone, vec3(0.012, 0.010, 0.030) + stone * 0.16, calm);
	stone *= mix(1.0, 0.75, settle * (1.0 - top));

	vec3 a = edge ? vec3(0.0) : texture(numbers, UV).rgb;
	float m = max(a.r, a.g);
	float dim = mix(1.0, mix(0.42, 1.0, top), settle);
	vec3 gold = mix(vec3(0.95, 0.66, 0.27), vec3(1.0, 0.82, 0.46), calm);
	float worn = mix(0.78, 1.0, smoothstep(0.35, 0.6, texture(noise_tex, UV * 7.0).r));
	ALBEDO = mix(stone, gold * dim * worn, m);
	METALLIC = m * mix(0.85, 0.35, calm);
	ROUGHNESS = mix(edge ? 0.20 : mix(0.17, 0.34, calm), 0.34, m);
	SPECULAR = mix(0.42, 0.15, calm);
	CLEARCOAT = 0.25 * (1.0 - m) * (1.0 - calm);
	CLEARCOAT_ROUGHNESS = 0.06;
	float lit_frame = mix(a.g * 0.5, a.g * 0.22, calm);
	EMISSION = stone * 0.32 + gold * dim * (a.r * mix(0.16, 0.42, calm) + lit_frame * 0.25)
			+ (glow_color * (a.r * 1.0 + a.g * 0.35) + vec3(0.05, 0.02, 0.10) * 0.5) * glow * top;
	if (!edge) { // Gravur: Normale aus der Vertiefung, ohne Tangenten
		float hx = texture(numbers, UV + dFdx(UV)).b - a.b;
		float hy = texture(numbers, UV + dFdy(UV)).b - a.b;
		vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
		vec3 r1 = cross(py, NORMAL), r2 = cross(NORMAL, px);
		float det = dot(px, r1);
		vec3 g = sign(det) * (-hx * r1 - hy * r2) * 0.0035;
		NORMAL = normalize(abs(det) * NORMAL - g);
	}
}
