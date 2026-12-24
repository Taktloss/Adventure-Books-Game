shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, alpha_to_coverage;
// Umblaetterndes Blatt: nicht dehnbare Kurve, deren Winkel ueber die Bogenlaenge
// integriert wird. Eine Zylinderwelle laeuft von der Aussenkante zum Bund.
#include "page_common.gdshaderinc"
#include "page_surface.gdshaderinc"
uniform float turn : hint_range(0.0, 1.0) = 0.0; // 0 = liegt rechts, 1 = liegt links
uniform float curl = 0.95;   // Breite der Welle (klein = enge Rolle)
uniform float skew = 0.16;   // untere Ecke eilt voraus
uniform float lift_r = 0.001;
uniform float lift_l = 0.001;
uniform sampler2D front_tex : filter_linear, repeat_disable;
uniform sampler2D back_tex : filter_linear, repeat_disable;
uniform bool front_premul = false;
uniform bool back_premul = false;
uniform bool front_ink = false;
uniform bool back_ink = false;
uniform vec4 pick = vec4(1.0, 0.0, 0.0, 0.0);
uniform float mask_flip = 0.0;
uniform vec2 sheet = vec2(0.0);
#ifdef COMIC
uniform float gloss = 0.35;
#endif
varying float v_s;
varying float v_v;

float progress(float s, float v) {
	float e = sin(PI * turn);
	float t = clamp(turn + skew * (v - 0.5) * e, 0.0, 1.0);
	float s0 = mix(1.0, -curl, t);
	return smoothstep(s0, s0 + curl, s);
}

float leaf_angle(float s, float v) {
	float p = progress(s, v);
	float a = mix(rest_angle(side_r, s), PI - rest_angle(side_l, s), p);
	// Luftwiderstand: beim Ablegen haengt die Aussenkante nach oben zurueck
	float e = smoothstep(0.45, 0.8, turn) * (1.0 - smoothstep(0.86, 1.0, turn));
	return a - e * 0.75 * s * s * p;
}

vec3 leaf_point(float s, float v) {
	float t = smoothstep(0.0, 1.0, turn);
	vec2 q = vec2(0.0, mix(side_r.x + lift_r, side_l.x + lift_l, t));
	float ds = s / float(STEPS);
	for (int i = 0; i < STEPS; i++) {
		float a = leaf_angle((float(i) + 0.5) * ds, v);
		q += vec2(cos(a), sin(a)) * ds;
	}
	// liegend exakt die Woelbung der ruhenden Seite, links zeigt 'oben' zur Rueckseite
	float a = leaf_angle(s, v);
	float h = bump_side(s, v, 0.0) * (1.0 - smoothstep(0.0, 0.5, turn)) - bump_side(s, v, 1.0) * smoothstep(0.5, 1.0, turn);
	q += vec2(-sin(a), cos(a)) * h;
	return vec3(q, (v - 0.5) * PAGE_H);
}

void vertex() {
	float s = VERTEX.x;
	float v = UV.y;
	float a = leaf_angle(s, v);
	vec3 p = leaf_point(s, v);
	vec3 pz = leaf_point(s, v + 0.02);
	vec3 ts = normalize(leaf_point(s + 0.01, v) - p);
	vec3 tz = normalize(pz - p);
	VERTEX = p;
	NORMAL = normalize(cross(tz, ts));
	TANGENT = ts;
	BINORMAL = tz;
	v_s = s;
	v_v = v;
}

// Rueckseite schimmert als weicher Schatten durch das Blatt
float ghost(sampler2D tex, vec2 uv) {
#ifdef COMIC
	return 0.0;
#endif
	float a = 0.0;
	for (int i = 0; i < 6; i++) {
		float k = float(i) * 1.0472;
		a += texture(tex, uv + vec2(cos(k), sin(k) * 0.7) * 0.0035).a;
	}
	return a / 6.0;
}

void fragment() {
	vec2 sv = vec2(v_s, v_v);
	float d = deckle(sv, pick, mask_flip);
	ALPHA = edge_alpha(d);
	ALPHA_SCISSOR_THRESHOLD = 0.46;
	ALPHA_ANTIALIASING_EDGE = 0.04;
	ALPHA_TEXTURE_COORDINATE = vec2(0.0);
	vec3 paper = sheet_paper(sv, sheet, d);
	bool front = FRONT_FACING;
	float seen = 0.0;
	vec3 col;
	vec2 uv;
	if (front) {
		uv = vec2(v_s, UV.y);
		col = page_color(front_tex, uv, front_premul, front_ink, paper, sv);
		if (back_ink) { seen = ghost(back_tex, vec2(1.0 - v_s, UV.y)); }
	} else {
		uv = vec2(1.0 - v_s, UV.y);
		col = page_color(back_tex, uv, back_premul, back_ink, paper, sv);
		if (front_ink) { seen = ghost(front_tex, vec2(v_s, UV.y)); }
	}
	col *= mix(0.40, 1.0, smoothstep(-0.02, 0.10, v_s));
	// Eigenlicht nimmt ab, wenn sich das Blatt aus der Waagerechten dreht
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float facing = clamp(wn.y, 0.0, 1.0);
	float glow = self_light * mix(0.18, 1.0, facing * facing);
	ALBEDO = col * (1.0 - self_light * 0.6);
	EMISSION = col * self_tint * glow;
	// Kerzenlicht durch das Papier: Tinte der anderen Seite blockt es
	float lifted = sin(PI * clamp(turn, 0.0, 1.0));
	float through = 1.0 - 0.75 * seen;
	ALBEDO *= 1.0 - 0.16 * seen * lifted;
	EMISSION *= 1.0 - 0.16 * seen * lifted;
	BACKLIGHT = vec3(0.62, 0.42, 0.22) * through * col;
	ROUGHNESS = 0.94;
	NORMAL_MAP = sheet_normal(sv, sheet, 0.0);
	NORMAL_MAP_DEPTH = 1.0;
	SPECULAR = 0.12;
#ifdef COMIC
	ROUGHNESS = mix(0.80, 0.22, gloss);
	SPECULAR = 0.10 + 0.40 * gloss;
	BACKLIGHT = vec3(0.0);
#endif
}
