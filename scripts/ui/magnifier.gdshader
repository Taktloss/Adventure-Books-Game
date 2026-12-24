shader_type canvas_item;
// Rundes Vergroesserungsglas ueber einer Seitentextur.
uniform sampler2D page : filter_linear, repeat_disable;
uniform vec2 center = vec2(0.5); // Mitte in der Seitentextur
uniform vec2 span = vec2(0.1);   // halbe Breite des Ausschnitts

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float w = fwidth(r);
	vec2 uv = center + p * span * mix(1.0, 1.0 + 0.10 * r * r, step(0.6, r)); // am Rand etwas gewoelbt
	vec3 c = texture(page, uv).rgb;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) { c = vec3(0.05, 0.04, 0.04); }
	c *= 1.0 - 0.35 * smoothstep(0.80, 0.93, r);
	c += 0.10 * smoothstep(0.35, 0.0, length(p - vec2(-0.42, -0.62)));
	float ring = smoothstep(0.925 - w, 0.925 + w, r);
	float shine = 0.5 + 0.5 * dot(normalize(p + 0.0001), vec2(-0.6, -0.8));
	vec3 brass = mix(vec3(0.24, 0.15, 0.06), vec3(0.95, 0.78, 0.42), shine * smoothstep(1.0, 0.94, r) + 0.12);
	COLOR = vec4(mix(c, brass, ring), 1.0 - smoothstep(1.0 - w * 1.5, 1.0, r));
}
