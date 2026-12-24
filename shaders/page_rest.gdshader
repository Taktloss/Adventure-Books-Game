shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, alpha_to_coverage;
// Liegende Seite auf dem Seitenblock.
#include "page_common.gdshaderinc"
#include "page_surface.gdshaderinc"
uniform float side = 1.0; // 1 rechts, -1 links
uniform sampler2D page_tex : filter_linear, repeat_disable;
uniform bool premul = false;
uniform bool has_ink = false;
uniform vec4 pick = vec4(1.0, 0.0, 0.0, 0.0);
uniform float mask_flip = 0.0;
uniform vec2 sheet = vec2(0.0);
#ifdef COMIC
uniform float gloss = 0.35;
#endif
varying float v_s;
varying float v_v;

void vertex() {
	float s = VERTEX.x;
	vec4 p = side > 0.0 ? side_r : side_l;
	vec2 q = rest_point(p, s);
	float a = rest_angle(p, s);
	float k = side > 0.0 ? 0.0 : 1.0;
	float h = bump_side(s, UV.y, k);
	float hs = (bump_side(s + 0.01, UV.y, k) - h) * 100.0;
	float hv = (bump_side(s, UV.y + 0.01, k) - h) * 100.0 / PAGE_H;
	VERTEX = vec3((q.x - sin(a) * h) * side, q.y + cos(a) * h, VERTEX.z);
	a += atan(hs);
	v_v = UV.y;
	// links ist das Gitter gespiegelt (Rueckseite), Godot dreht die Normale dort um
	NORMAL = normalize(vec3(-sin(a) * side, cos(a), -hv)) * side;
	TANGENT = vec3(cos(a), sin(a) * side, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
	v_s = s;
	UV = vec2(side > 0.0 ? s : 1.0 - s, UV.y);
}

void fragment() {
	vec2 sv = vec2(v_s, v_v);
	float d = deckle(sv, pick, mask_flip);
	ALPHA = edge_alpha(d);
	ALPHA_SCISSOR_THRESHOLD = 0.46;
	ALPHA_ANTIALIASING_EDGE = 0.04;
	ALPHA_TEXTURE_COORDINATE = vec2(0.0);
	vec3 paper = sheet_paper(sv, sheet, d);
	vec3 col = page_color(page_tex, UV, premul, has_ink, paper, sv);
	float gutter = mix(0.40, 1.0, smoothstep(-0.02, 0.10, v_s));
	col *= mix(1.0, gutter, clamp((side > 0.0 ? side_r.y : side_l.y) * 3.0, 0.0, 1.0));
	ALBEDO = col * (1.0 - self_light * 0.6);
	EMISSION = col * self_tint * self_light;
	NORMAL_MAP = sheet_normal(sv, sheet, side > 0.0 ? 0.0 : 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = 0.94;
	SPECULAR = 0.10;
#ifdef COMIC
	ROUGHNESS = mix(0.80, 0.22, gloss);
	SPECULAR = 0.10 + 0.40 * gloss;
#endif
}
