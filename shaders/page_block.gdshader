shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Schnittkanten des Seitenblocks. Beim geschlossenen Buch der ganze Schnitt, sonst nur hinter den Lagen;
// ohne Schattenkarte wie page_stack, damit beide gleich hell sind.
// UV2.x: 0 = Vorderschnitt, 1 = Kopf-/Fussschnitt
#include "page_common.gdshaderinc"
uniform float side = 1.0;
uniform float base_y = 0.022;
uniform sampler2D edge_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float self_light = 0.2;
uniform float damp = 0.0;
uniform float skin = 0.0;
uniform float char_amount = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec2 v_uv;
varying float v_t;
varying vec3 v_n;
varying float v_shut; // 1 = geschlossen: Licht wie auf den Lagen, die nach oben zeigen

void vertex() {
	float s = VERTEX.x;
	float t = VERTEX.y;
	vec4 p = side > 0.0 ? side_r : side_l;
	vec2 q = rest_point(p, s);
	float fan = 0.085 * clamp(p.y * 2.0, 0.0, 1.0); // schraeger Vorderschnitt im offenen Buch
	s *= 1.0 - 0.016 * smoothstep(0.7, 1.0, s) - 0.008 * clamp(p.y * 2.0, 0.0, 1.0) * smoothstep(0.7, 1.0, s);
	float x = q.x * (s / max(VERTEX.x, 0.0001)) + (1.0 - t) * fan * s;
	VERTEX = vec3(x * side, mix(base_y, q.y - 0.004, t), VERTEX.z * 0.982);
	NORMAL.x *= side;
	v_shut = 1.0 - clamp(p.y * 4.0, 0.0, 1.0);
	v_n = normalize((MODEL_MATRIX * vec4(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.9 * v_shut), 0.0)).xyz);
	v_uv = UV2.x < 0.5 ? vec2(VERTEX.z * 0.7, t) : vec2(s * 0.7 + 0.3, t);
	v_t = t;
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(v_n, 0.0)).xyz);
	float h = (side > 0.0 ? side_r.x : side_l.x) - base_y;
	vec3 c = texture(edge_tex, vec2(v_uv.x, v_uv.y * clamp(h * 5.0, 0.2, 1.0))).rgb;
	c *= mix(mix(0.40, 0.70, smoothstep(0.0, 0.35, v_t)), mix(0.36, 0.86, smoothstep(0.0, 0.7, v_t)) * (1.0 - 0.45 * smoothstep(0.72, 1.0, v_t)), v_shut);
	if (damp > 0.0) { c *= mix(vec3(1.0), vec3(0.72, 0.82, 0.76), damp); }
	if (skin > 0.0) { c *= mix(vec3(1.0), vec3(0.96, 0.78, 0.66), skin); }
	if (char_amount > 0.0) { c *= mix(vec3(1.0), vec3(0.16, 0.11, 0.08), char_amount * smoothstep(0.36, 0.60, texture(noise_tex, vec2(v_uv.x * 1.7, 0.3)).r * 0.7 + v_t * 0.32)); }
	// Lagen als weiche Streifen, die verschwinden, bevor sie schmaler als ein paar Pixel werden
	float leaf = v_t * 11.0 + 0.35 * sin(v_uv.x * 9.0);
	float seen = clamp(1.4 - fwidth(leaf) * 2.2, 0.0, 1.0);
	c *= mix(1.0, 0.74 + 0.26 * smoothstep(-0.9, 0.2, sin(leaf * TAU)), v_shut * seen) * mix(1.0, 0.86, v_shut);
	ALBEDO = c * vec3(0.92, 0.84, 0.70);
	EMISSION = ALBEDO * self_light * 0.6;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
