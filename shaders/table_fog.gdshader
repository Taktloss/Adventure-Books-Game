shader_type fog;
// Bodennebel mit echtem Volumen: quillt ueber den Tisch, legt sich um Buecher und Kerzen
// und sinkt an der Tischkante hinab. Die Lichter der Szene leuchten hinein.
uniform sampler2D flow : filter_linear, repeat_disable; // aus fog_flow, ba = Weg des Nebels
uniform vec3 low;
uniform vec3 high;
uniform vec3 smoke_color : source_color = vec3(0.725, 0.737, 0.761);
uniform vec3 shade = vec3(0.4);   // Raumlicht
uniform float strength = 0.7;
uniform vec4 clear_rect;          // Mitte und halbe Groesse der freien Flaeche um das offene Buch
uniform float clear = 0.0;
uniform vec4 books[8];             // x, z, halbe Breite, halbe Tiefe
uniform float clock;
uniform float way;                // so weit ist der Nebel schon gezogen
const vec2 EDGE = vec2(6.4, 2.75); // Tischkante rechts/links und hinten

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 o = vec2(0.0, 1.0);
	return mix(mix(mix(hash(i), hash(i + o.yxx), f.x), mix(hash(i + o.xyx), hash(i + o.yyx), f.x), f.y),
			mix(mix(hash(i + o.xxy), hash(i + o.yxy), f.x), mix(hash(i + o.xyy), hash(i + o.yyy), f.x), f.y), f.z);
}

void fog() {
	vec3 p = WORLD_POSITION;
	vec2 size = high.xz - low.xz;
	vec2 uv = (p.xz - low.xz) / size;
	vec4 wind = textureLod(flow, uv, 0.0);
	const float NEAR = 0.08;
	vec2 dx = vec2(1.0, 0.0) - (textureLod(flow, uv + vec2(NEAR / size.x, 0.0), 0.0).ba - wind.ba) / NEAR;
	vec2 dz = vec2(0.0, 1.0) - (textureLod(flow, uv + vec2(0.0, NEAR / size.y), 0.0).ba - wind.ba) / NEAR;
	// auseinandergezogener Nebel wird duenn, zusammengeschobener dicht
	float packed = clamp(dx.x * dz.y - dx.y * dz.x, 0.12, 1.5);
	vec2 at = p.xz - wind.ba - vec2(way, 0.0);
	float t = clock * 0.05;
	// hinter der Tischkante sinkt der Boden, auf dem der Nebel liegt
	float over = max(max(abs(p.x) - EDGE.x, -EDGE.y - p.z), 0.0);
	float y = p.y + over * 2.6;
	float falling = smoothstep(0.0, 0.30, over + max(-p.y, 0.0) * 0.5);
	// Abstand zum naechsten Buch: an den Kanten staut sich der Nebel, auf den Deckeln liegt kaum welcher
	float gap = 9.0;
	for (int i = 0; i < 8; i++) {
		if (books[i].z <= 0.0) { continue; }
		vec2 e = abs(p.xz - books[i].xy) - books[i].zw;
		gap = min(gap, length(max(e, 0.0)) + min(max(e.x, e.y), 0.0));
	}
	float hug = exp(-max(gap, 0.0) * 5.5) * smoothstep(-0.10, 0.02, gap);
	float lid = smoothstep(0.02, -0.16, gap);
	float mass = smoothstep(0.30, 0.72, noise(vec3(at * 0.75, t * 0.6)));
	// Schwaden: zweimal verdrehte Falten, wie Rauch, der sich einrollt
	vec3 q = vec3(at.x * 0.85, y * 1.5, at.y);
	vec3 roll = vec3(noise(q * 1.25 + t), noise(q * 1.25 + 19.0 - t), noise(q * 1.25 + 43.0 + t)) - 0.5;
	q += 1.05 * roll;
	vec3 curl = vec3(noise(q * 2.9 + 7.0 - t * 1.6), noise(q * 2.9 + 31.0 + t * 1.6), noise(q * 2.9 + 57.0)) - 0.5;
	q += 0.34 * curl;
	float fold = 1.0 - abs(2.0 * noise(q * 1.9 + 3.0) - 1.0);
	float fine = 1.0 - abs(2.0 * noise(q * 4.3 + 11.0) - 1.0);
	float wisp = smoothstep(0.60, 1.0, fold * 0.78 + fine * 0.25);
	wisp *= wisp * (mix(0.25, 1.0, mass) + 0.8 * hug);
	float top = mix(0.09, 0.21, max(mass, hug)) * mix(0.5, 1.0, min(packed, 1.0));
	float veil = 1.0 - smoothstep(top * 0.1, top + 0.06, y);
	float high_up = 1.0 - smoothstep(top * 0.7, top + 0.17 * mix(0.5, 1.0, fold), y);
	float d = veil * mix(0.05, 0.13, mass) + high_up * wisp * 2.6;
	// Bodennebel ist schwer: unten am Holz am dichtesten
	d *= 1.0 + 0.55 * exp(-max(y, 0.0) * 11.0);
	// An der Kante laeuft er ueber und zieht in Straehnen am Tisch hinab
	if (falling > 0.0) {
		vec3 s = vec3(at.x * 2.6, p.y * 0.75 + clock * 0.13, p.z * 1.6);
		s.xz += 0.55 * (vec2(noise(s * 1.1 + 5.0), noise(s * 1.1 + 23.0)) - 0.5);
		float strand = 1.0 - abs(2.0 * noise(s) - 1.0);
		strand = smoothstep(0.50, 1.0, strand * 0.75 + 0.35 * noise(s * vec3(2.6, 1.4, 2.6) + 9.0));
		float drop = max(-p.y, 0.0);
		float near_edge = 1.0 - smoothstep(0.12, 0.45 + 0.35 * drop, abs(over - 0.12 - 1.15 * drop)); // im Bogen, sonst verdeckt ihn die Platte
		float curtain = near_edge * (0.03 + 2.8 * strand * strand) * mix(0.25, 1.0, mass) * (1.0 - smoothstep(0.0, 0.10 + 0.16 * mass, p.y));
		d = mix(d, curtain, falling);
	}
	d *= packed * mix(1.0, 0.30, lid);
	d *= 1.0 - 0.45 * smoothstep(0.25, 1.2, length(wind.rg)); // wo es stark weht, reisst er auf
	vec2 rim = smoothstep(vec2(0.0), vec2(0.06, 0.10), uv) * smoothstep(vec2(1.0), vec2(0.94), uv);
	d *= rim.x * rim.y * smoothstep(low.y, low.y + 1.1, p.y);
	vec2 off = abs(p.xz - clear_rect.xy) - clear_rect.zw;
	float outside = length(max(off, 0.0)) + min(max(off.x, off.y), 0.0);
	d *= mix(1.0, smoothstep(0.0, 0.35, outside), clear);
	DENSITY = d * strength * 4.0;
	ALBEDO = smoke_color;
	EMISSION = smoke_color * shade * 0.6 * DENSITY;
}
