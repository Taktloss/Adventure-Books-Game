shader_type canvas_item;
// Nur Vignette und Korn, kein Weichzeichnen. amount geht beim Lesen gegen 0.
uniform float amount = 1.0;
uniform float grain = 0.035;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void fragment() {
	vec2 q = UV - 0.5;
	float v = smoothstep(0.38, 0.86, length(q * vec2(1.05, 1.0))) * 0.55 * mix(0.35, 1.0, amount);
	float g = (hash(FRAGCOORD.xy + fract(TIME * 7.0) * 311.0) - 0.5) * grain * amount;
	float a = clamp(v + abs(g), 0.0, 1.0);
	COLOR = vec4(vec3(max(g, 0.0) / max(a, 1e-4)), a);
}
