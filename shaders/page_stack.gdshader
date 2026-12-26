shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, alpha_to_coverage, shadows_disabled;
// Eine Lage unter der obersten Seite: schaut mit eigenem Buettenrand unregelmaessig hervor.
// Ohne Schattenkarte: deren Pixel sind groeber als die Lagen und malen Treppchen auf den Schnitt.
#include "page_common.gdshaderinc"
#include "page_surface.gdshaderinc"
uniform float side = 1.0;
uniform float base_y = 0.022;
uniform float t = 0.9;            // 1 = direkt unter der Seite, 0 = auf dem Deckel
uniform vec2 out_by = vec2(0.0);  // Versatz nach aussen und laengs
uniform float above_t = 1.0;
uniform vec2 above_by = vec2(0.0);
uniform vec4 pick = vec4(1.0, 0.0, 0.0, 0.0);
uniform float mask_flip = 0.0;
uniform vec4 above_pick = vec4(1.0, 0.0, 0.0, 0.0);
uniform float above_flip = 0.0;
uniform vec2 sheet = vec2(0.0);
uniform float tone = 1.0;
varying vec2 v_sv;

float fan(vec4 p) { return 0.085 * clamp(p.y * 2.0, 0.0, 1.0); }

void vertex() {
	float s = VERTEX.x;
	float v = UV.y;
	vec4 p = side > 0.0 ? side_r : side_l;
	vec2 q = rest_point(p, s);
	float a = rest_angle(p, s);
	float h = bump_side(s, v, side > 0.0 ? 0.0 : 1.0) * (0.25 + 0.70 * t);
	h -= 0.0016 * (0.5 + 0.5 * sin(v * 9.0 + t * 60.0)) * (1.0 - t) * 2.0;
	float x = q.x + ((1.0 - t) * fan(p) + out_by.x) * s;
	VERTEX = vec3(x * side, mix(base_y, q.y - 0.0010, t) + h, VERTEX.z + out_by.y + (v - 0.5) * (1.0 - t) * 0.030 * clamp(p.y * 2.0, 0.0, 1.0));
	NORMAL = normalize(vec3(-sin(a) * side, cos(a), 0.0)) * side;
	TANGENT = vec3(cos(a), sin(a) * side, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
	v_sv = vec2(s, v);
}

void fragment() {
	if (v_sv.x < 0.84 && v_sv.y > 0.06 && v_sv.y < 0.94) { discard; }
	// zugeklappt sind die Blaetter buendig gepresst, sonst klaffen schwarze Schlitze im Schnitt
	float pressed = 16.0 * (1.0 - clamp((side > 0.0 ? side_r.y : side_l.y) * 4.0, 0.0, 1.0));
	float d = deckle_soft(v_sv, pick, mask_flip) + pressed;
	ALPHA = edge_alpha(d);
	ALPHA_SCISSOR_THRESHOLD = 0.46;
	ALPHA_ANTIALIASING_EDGE = 0.04;
	ALPHA_TEXTURE_COORDINATE = vec2(0.0);
	vec4 p = side > 0.0 ? side_r : side_l;
	// Kontaktschatten der Lage darueber
	vec2 q = v_sv + vec2((above_t - t) * fan(p) + out_by.x - above_by.x, (out_by.y - above_by.y) / PAGE_H);
	float da = deckle_soft(clamp(q, vec2(0.0), vec2(1.0)), above_pick, above_flip);
	da = min(da, (1.0 - q.x) * 1024.0);
	float shade = smoothstep(2.0, -7.0, da);
	// ruhiges Papier mit feinen Blattlinien laengs der Kante
	vec3 col = textureLod(paper_a, vec2(v_sv.x, v_sv.y), 4.0).rgb;
	col *= mix(vec3(0.70, 0.55, 0.38), vec3(1.0), smoothstep(0.3, 5.0, d));
	col *= tone * mix(vec3(0.62, 0.46, 0.30), vec3(1.0), shade) * mix(0.75, 1.0, shade);
	// viele duenne Blaetter statt weniger dicker, nach unten hin im Schatten
	vec2 leaf = 1.0 - v_sv.x < min(v_sv.y, 1.0 - v_sv.y) * 1.414 ? vec2(v_sv.y, v_sv.x) : v_sv;
	float lines = textureLod(deckle_tex, vec2(leaf.x, fract(leaf.y * 37.0 + t * 5.3)), 1.0).r;
	col *= mix(0.80, 1.06, smoothstep(0.1, 0.6, lines)) * mix(0.42, 1.0, t);
#ifdef MOOD
	if (skin > 0.0) { col *= mix(vec3(1.0), vec3(0.96, 0.78, 0.66), skin); }
	if (damp > 0.0) {
		float g = texture(noise_tex, v_sv * vec2(9.0, 23.0) + t * 7.0).r;
		vec3 c = col * vec3(0.74, 0.82, 0.74);
		c = mix(c, vec3(0.52, 0.55, 0.48), 0.32 * smoothstep(0.50, 0.75, g) * smoothstep(12.0, 2.0, d));
		col = mix(col, c, damp);
	}
#endif
	ALBEDO = col * (1.0 - self_light * 0.6);
	EMISSION = col * self_tint * self_light * 0.8;
	ROUGHNESS = 0.95;
	SPECULAR = 0.08;
}
