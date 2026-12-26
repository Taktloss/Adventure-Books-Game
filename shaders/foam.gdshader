shader_type spatial;
// Bierschaum: cremig, mit feinen offenen Blaeschen, vor allem dort, wo er am Holz hinunterlaeuft
varying vec3 loc;

vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

// 1 = Blase, 0 = Schaum
float bubbles(vec3 p, float share) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float r = 0.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 h = hash3(i + g);
				float size = 0.45 * h.x * step(h.y, share);
				r = max(r, smoothstep(size, size * 0.6, length(g + 0.2 + 0.6 * h.yzx - f)) * step(0.02, size));
			}
		}
	}
	return r;
}

void vertex() { loc = VERTEX; }

void fragment() {
	float run = smoothstep(0.635, 0.58, loc.y) * smoothstep(0.17, 0.20, length(loc.xz));
	float px = length(fwidth(loc));
	float big = bubbles(loc * 58.0, mix(0.22, 0.9, run)) * smoothstep(0.022, 0.007, px);
	float small = bubbles(loc * 135.0, mix(0.6, 1.0, run)) * smoothstep(0.009, 0.003, px);
	float hole = max(big, small * 0.75);
	vec3 c = mix(vec3(0.60, 0.545, 0.44), vec3(0.52, 0.42, 0.27), run * 0.6);
	c = mix(c, vec3(0.26, 0.14, 0.05), hole * mix(0.45, 0.8, run));
	ALBEDO = c;
	ROUGHNESS = mix(0.55, 0.22, max(hole, run * 0.6));
	SPECULAR = 0.45;
	BACKLIGHT = vec3(0.12, 0.09, 0.055);
}
