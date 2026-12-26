shader_type spatial;
render_mode unshaded;
// Altes Butzenglas vor der Nacht: jede Scheibe etwas anders getoent, dahinter Mond, Wolken und das Wetter.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 moon = vec2(0.62, 0.70); // Ort im Fenster, 0..1
uniform vec2 panes = vec2(4.0, 4.0);
uniform float cover = 0.1;  // Wolken
uniform float rain = 0.0;
uniform float snow = 0.0;
uniform float settled = 0.0; // Schnee auf den Sprossen
uniform float wind = 0.2;
uniform float drift = 0.0;   // Weg der Wolken
uniform float flash = 0.0;
uniform float bolt = 0.5;
varying vec3 o;
void vertex() { o = VERTEX; }
float n2(vec2 p) { return texture(noise_tex, p).r; }
vec2 hash(vec2 c) { return fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)))) * 43758.5); }

// Tropfen auf dem Glas: xy = Ablenkung, z = Glanz
vec3 drops(vec2 p, vec2 grid, float speed) {
	vec2 g = p * grid;
	float col = floor(g.x);
	vec2 hc = hash(vec2(col, grid.x));
	g.y += TIME * speed * (0.5 + hc.x) + hc.y * 7.0;
	vec2 id = floor(g);
	vec2 h = hash(id);
	vec2 f = fract(g);
	float cx = 0.3 + 0.4 * h.x + 0.10 * sin(f.y * 9.0 + h.y * 6.0);
	vec2 d = (f - vec2(cx, 0.22)) * vec2(1.0, grid.x / grid.y);
	float on = step(1.0 - 0.75 * rain, h.y);
	float drop = smoothstep(0.26, 0.06, length(d)) * on;
	float trail = smoothstep(0.10, 0.02, abs(f.x - cx)) * smoothstep(0.22, 0.30, f.y) * (1.0 - f.y) * on * min(speed * 8.0, 1.0);
	return vec3(d * drop * 0.30 + vec2((f.x - cx) * trail * 0.25, 0.0), drop * smoothstep(0.0, 0.20, d.y) + trail * 0.25);
}

float flakes(vec2 q, float size, float speed, float seed) {
	vec2 g = q * size + vec2(-TIME * speed * (0.25 + wind) + 0.25 * sin(TIME * 0.7 + q.y * 5.0 + seed), TIME * speed);
	vec2 h = hash(floor(g) + seed);
	return smoothstep(0.17, 0.04, length(fract(g) - 0.25 - 0.5 * h)) * step(0.45, h.x);
}

void fragment() {
	vec2 p = (o.xy - vec2(-7.3, 0.5)) / vec2(1.8, 1.9);
	vec2 cell = floor(p * panes);
	vec2 h = hash(cell);
	vec2 q = p + (h - 0.5) * 0.022 + (vec2(n2(p * 1.3), n2(p * 1.3 + 0.4)) - 0.5) * 0.035;
	vec3 wet = vec3(0.0);
	if (rain > 0.01) {
		wet = drops(p, vec2(13.0, 2.6), 0.20) + drops(p + 0.37, vec2(21.0, 19.0), 0.004);
		q += wet.xy;
	}
	float cloud = 0.65 * n2(q * vec2(0.35, 0.55) + vec2(drift, 0.0)) + 0.35 * n2(q * vec2(0.9, 1.3) + vec2(drift * 1.7, 0.3));
	float thick = smoothstep(0.80 - 0.55 * cover, 1.02 - 0.55 * cover, cloud + 0.15 * cover);
	float far = length((q - moon) * vec2(1.0, 1.05));
	float seas = smoothstep(0.42, 0.66, n2((q - moon) * 1.6 + 0.37));
	float disc = smoothstep(0.125, 0.112, far) * (1.0 - 0.38 * seas) * (1.0 - 0.25 * smoothstep(0.05, 0.12, far)) * (1.0 - 0.93 * thick);
	float clear = 1.0 - 0.75 * cover;
	vec3 c = mix(vec3(0.030, 0.055, 0.115), vec3(0.085, 0.14, 0.26), smoothstep(0.1, 1.0, p.y)) * mix(0.55, 1.0, clear);
	c += vec3(0.055, 0.070, 0.100) * thick * (0.4 + cloud) * (0.5 + 0.8 * exp(-far * 2.5));
	c += vec3(0.13, 0.19, 0.32) * exp(-far * 4.0) * (0.5 + cloud) * mix(0.35, 1.0, clear) + vec3(0.92, 0.96, 1.0) * disc;
	if (flash > 0.003) {
		float way = bolt + (n2(vec2(q.y * 0.55, bolt * 7.0)) - 0.5) * 0.42 + (n2(vec2(q.y * 2.6, bolt * 3.0)) - 0.5) * 0.10;
		float line = smoothstep(0.016, 0.003, abs(q.x - way)) + 0.35 * exp(-abs(q.x - way) * 14.0);
		c += vec3(0.62, 0.72, 1.0) * flash * (0.06 + 0.45 * cloud * cloud + 1.8 * line * smoothstep(0.12, 0.3, q.y));
	}
	if (rain > 0.01) {
		// Regenfaeden hinter dem Glas, Glanz in den Tropfen davor
		float fall = n2(vec2(q.x * 5.0 + q.y * 1.4 * wind, q.y * 0.22 + TIME * 1.1));
		c += vec3(0.10, 0.13, 0.18) * smoothstep(0.58, 0.80, fall) * rain * (0.6 + 2.0 * flash);
		c += vec3(0.20, 0.25, 0.34) * wet.z * (0.5 + 2.0 * flash);
	}
	if (snow > 0.01) {
		float s = flakes(q, 7.0, 0.55, 1.0) + 0.7 * flakes(q, 12.0, 0.70, 5.0) + 0.45 * flakes(q, 20.0, 0.80, 9.0);
		c += vec3(0.42, 0.48, 0.60) * s * snow;
	}
	vec2 f = fract(p * panes);
	vec2 in_pane = abs(f - 0.5);
	float grime = smoothstep(0.28, 0.5, max(in_pane.x, in_pane.y)) * (0.4 + 0.6 * n2(p * 4.0));
	c *= mix(0.75, 1.2, h.x) * (1.0 - 0.6 * grime);
	float bank = settled * (0.07 + 0.16 * n2(vec2(p.x * 1.1, cell.y * 0.31)) + 0.12 * pow(abs(f.x - 0.5) * 2.0, 3.0));
	c = mix(c, vec3(0.36, 0.42, 0.54), smoothstep(bank + 0.02, bank - 0.03, f.y) * step(0.02, settled));
	ALBEDO = c;
}
