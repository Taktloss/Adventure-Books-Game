shader_type spatial;
// Verkohltes Scheit: wuerfelig gerissene Kohle mit Asche auf den Kanten, Glut in den Rissen.
// UV = (Laenge, Umfang) in Metern, UV2 = (eigene Zahl, 1 an den Schnittflaechen)
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying float world_up;
varying vec3 pos;

vec2 hash2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }

// Abstand zur naechsten Zellgrenze
float cracks(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = 8.0;
	float b = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 d = abs(g + 0.5 + (hash2(i + g) - 0.5) * 0.95 - f);
			float m = max(d.x, d.y) + 0.25 * min(d.x, d.y); // eckige Zellen
			if (m < a) { b = a; a = m; } else if (m < b) { b = m; }
		}
	}
	return b - a;
}

void vertex() {
	world_up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = UV * vec2(30.0, 44.0) + UV2.x * 40.0;
	float e = cracks(q);
	float n = texture(noise_tex, UV * 2.3 + UV2.x).r;
	float fine = texture(noise_tex, UV * vec2(4.0, 26.0) + UV2.x * 3.0).r;
	float gap = smoothstep(0.22, 0.04, e);
	vec3 c = mix(vec3(0.030, 0.026, 0.024), vec3(0.075, 0.066, 0.060), fine);
	float ash = smoothstep(0.10, 0.26, e) * smoothstep(0.52, 0.85, n * 0.7 + fine * 0.35 + 0.18 * world_up);
	c = mix(c, vec3(0.34, 0.32, 0.30), ash * 0.5);
	// Enden: noch helles Holz mit Jahresringen
	float ring = 0.5 + 0.5 * sin(UV.x * 420.0 + n * 9.0);
	vec3 wood = mix(vec3(0.20, 0.105, 0.045), vec3(0.42, 0.25, 0.12), ring * 0.6 + fine * 0.4);
	c = mix(c, wood * mix(0.35, 1.0, smoothstep(0.35, 0.6, n)), UV2.y);
	c *= mix(1.0, 0.25, gap * (1.0 - UV2.y));
	// Glut: unten und in der Mitte des Feuers am heissesten
	float heat = smoothstep(0.55, 0.05, length((pos - vec3(-1.6, -0.82, -6.85)) * vec3(0.9, 1.0, 1.0))) * smoothstep(0.75, -0.6, world_up);
	heat *= 0.45 + 0.9 * texture(noise_tex, UV * 1.4 + vec2(TIME * 0.05, UV2.x)).r;
	float glow = heat * (gap * 1.0 + 0.30 * smoothstep(0.5, 0.8, n + heat * 0.3)) * (1.0 - UV2.y * 0.7);
	ALBEDO = c * 0.38;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	EMISSION = mix(vec3(1.0, 0.10, 0.01), vec3(1.0, 0.42, 0.08), glow) * glow * 2.6;
}
