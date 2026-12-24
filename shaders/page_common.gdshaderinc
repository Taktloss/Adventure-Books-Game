// Gemeinsame Geometrie der Buchseiten. Muss zu Book3D._rest_angle() passen.
// side = (Hoehe am Bund, Anstiegswinkel, Abklinglaenge, Gefaelle zum Rand)
const float PAGE_W = 1.0;
const float PAGE_H = 1.414;
const int STEPS = 40;

uniform vec4 side_r = vec4(0.1, 0.4, 0.13, 0.05);
uniform vec4 side_l = vec4(0.1, 0.4, 0.13, 0.05);

float rest_angle(vec4 p, float s) {
	return p.y * exp(-pow(s / p.z, 1.5)) - p.w * s;
}

vec2 rest_point(vec4 p, float s) {
	vec2 q = vec2(0.0, p.x);
	float ds = s / float(STEPS);
	for (int i = 0; i < STEPS; i++) {
		float a = rest_angle(p, (float(i) + 0.5) * ds);
		q += vec2(cos(a), sin(a)) * ds;
	}
	return q;
}

// Wellen und hochgebogene Ecken, immer >= 0 (Lagen darunter duerfen nicht durchstossen).
// Klein genug, dass page_at() auf der glatten Flaeche rechnen darf.
uniform float relaxed = 1.0;

float bump_side(float s, float v, float k) {
	float w = 0.5 + 0.5 * sin(v * 8.0 + k * 2.3 + s * 3.0);
	float w2 = 0.5 + 0.5 * sin(v * 19.0 - s * 6.0 + k * 4.1);
	float h = (0.0045 * w + 0.0020 * w2) * smoothstep(0.25, 1.0, s);
	float c0 = max(0.0, 1.0 - length(vec2(1.0 - s, v * 1.414)) / 0.26);
	float c1 = max(0.0, 1.0 - length(vec2(1.0 - s, (1.0 - v) * 1.414)) / 0.30);
	h += c0 * c0 * mix(0.022, 0.010, k) + c1 * c1 * mix(0.012, 0.024, k);
	return h * relaxed;
}

// Buettenrand: vier Varianten als Abstandsfeld in den Kanaelen von deckle.png
uniform sampler2D deckle_tex : filter_linear_mipmap_anisotropic, repeat_disable;

float deckle(vec2 sv, vec4 pick, float flip) {
#ifdef COMIC // glatt beschnitten, siehe Booklet3D
	return 100.0;
#endif
	vec2 q = vec2(sv.x, mix(sv.y, 1.0 - sv.y, flip));
	return dot(texture(deckle_tex, q), pick) * 64.0 - 16.0; // px bei 1024 Breite, > 0 = Papier
}

// Tiefere Lagen: ruhigerer Rand, sonst wirkt der Block broeselig
float deckle_soft(vec2 sv, vec4 pick, float flip) {
	vec2 q = vec2(sv.x, mix(sv.y, 1.0 - sv.y, flip));
	return mix(dot(textureLod(deckle_tex, q, 5.0), pick), dot(textureLod(deckle_tex, q, 1.0), pick), 0.10) * 64.0 - 16.0;
}

float edge_alpha(float d) {
	return clamp(0.5 + d / 24.0, 0.0, 1.0); // 0.5 = Kante, Glaettung ueber alpha_to_coverage
}
