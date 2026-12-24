shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;
// Lesebaendchen: liegt im Bundfalz auf seiner Seitenhaelfte, haengt unten ueber den Schnitt
// und endet in Fransen. sink > 0 zieht es beim Blaettern in den Falz.
#include "page_common.gdshaderinc"
uniform vec3 color : source_color = vec3(0.4, 0.03, 0.06);
uniform float side = -1.0;
uniform float lane = 0.019;
uniform float width = 0.027;
uniform float tail = 0.23;
uniform float bend = 0.05;
uniform float sink = 0.0;
uniform float shut = 0.0;      // 1 = Buch geschlossen
uniform float shut_y = 0.10;
uniform float ground = 0.004;
varying vec2 v_uv;

vec3 path(float t, float w) {
	float z0 = -PAGE_H * 0.5 + 0.004, z1 = PAGE_H * 0.5;
	float z = mix(z0, z1 + tail, t);
	float o = max(0.0, z - z1);
	// Welle: legt sich vom Fuss zum Kopf in den Falz und laeuft dabei spitz zu
	float dip = smoothstep(0.0, 1.0, sink * 3.0 - 2.0 * clamp((z - z0) / PAGE_H, 0.0, 1.0));
	w *= 1.0 - 0.95 * smoothstep(0.0, 0.10, dip) * (1.0 - shut) * smoothstep(0.03, 0.0, o);
	float x = lane + 0.0025 * sin(z * 9.0 + lane * 90.0);
	float s = max(0.001, x + w * width);
	vec4 p = side > 0.0 ? side_r : side_l;
	vec2 q = rest_point(p, s);
	float y_in = mix(q.y + 0.0045 - dip * 0.045, shut_y, shut);
	float y = mix(y_in, ground, smoothstep(0.002, 0.088, o));
	y += 0.012 * sin(clamp((o - 0.09) / 0.09, 0.0, 1.0) * PI) * (1.0 + side * 0.3);
	float xx = mix(q.x, s, smoothstep(0.0, 0.05, o)) * side;
	xx += bend * smoothstep(0.02, tail, o) + w * width * 0.25 * side * smoothstep(tail * 0.8, tail, o);
	return vec3(xx, y, z);
}

uniform float wet = 0.0;

void vertex() {
	float w = VERTEX.x * side, t = UV.y;
	vec3 p = path(t, w);
	vec3 dt = path(min(t + 0.004, 1.0), w) - path(max(t - 0.004, 0.0), w);
	vec3 dw = path(t, w + 0.1) - path(t, w - 0.1);
	VERTEX = p;
	NORMAL = normalize(cross(dt, dw * side));
	if (NORMAL.y < 0.0) { NORMAL = -NORMAL; }
	TANGENT = normalize(dw * side);
	BINORMAL = normalize(dt);
	v_uv = vec2(UV.x, t * (PAGE_H + tail));
}

float hash(float n) { return fract(sin(n * 91.7) * 4373.1); }

void fragment() {
	float len = PAGE_H + tail;
	vec2 g = vec2(v_uv.x * 11.0, v_uv.y * 210.0);
	float row = floor(g.x);
	float knit = abs(fract(g.y + mix(0.0, 0.5, mod(row, 2.0)) + abs(fract(g.x) - 0.5) * 1.2) - 0.5) * 2.0;
	float rib = sin(fract(g.x) * PI);
	float fade = clamp(1.0 - fwidth(g.y) * 0.8, 0.0, 1.0);
	float shade = mix(0.78, mix(0.45, 1.0, knit) * mix(0.62, 1.0, rib), fade);
	shade *= mix(0.72, 1.0, smoothstep(0.0, 0.10, v_uv.x) * smoothstep(1.0, 0.90, v_uv.x));
	float a = 1.0;
	float left = len - v_uv.y;
	float fr = 0.058;
	if (left < fr) {
		float n = floor(v_uv.x * 9.0);
		float k = 1.0 - left / fr;
		float c = (n + 0.5) / 9.0 + (hash(n + lane * 700.0) - 0.5) * 0.10 * k;
		a = step(abs(v_uv.x - c), 0.036) * step(k, 0.55 + 0.45 * hash(n * 3.1 + 2.0));
		shade = 0.55 + 0.45 * hash(n + 7.0);
	}
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.46;
	ALPHA_ANTIALIASING_EDGE = 0.04;
	ALPHA_TEXTURE_COORDINATE = vec2(0.0);
	ALBEDO = mix(vec3(dot(color, vec3(0.3, 0.5, 0.2))), color, 0.88) * shade * 1.2;
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
	if (wet > 0.0) {
		ALBEDO *= mix(1.0, 0.50, wet);
		ROUGHNESS = mix(0.62, 0.42, wet);
		SPECULAR = mix(0.35, 0.40, wet);
	}
	NORMAL_MAP = vec3(0.5 + (fract(g.x) - 0.5) * 0.5 * fade, 0.5 + (knit - 0.5) * 0.35 * fade, 1.0);
	EMISSION = ALBEDO * 0.10 * (1.0 - shut);
}
