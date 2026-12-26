shader_type spatial;
// Tischplatte: Dielen mit Parallax in den Fugen, Krugringe, Wachsflecken, ungleichmaessiger Lack.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D height_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 tile = vec2(2.03, 1.22);
uniform vec2 offset = vec2(0.13, 0.06);
uniform float depth = 0.0062;      // Fugentiefe in Texturbreiten
uniform vec3 tone : source_color = vec3(1.0);
uniform float rough_scale = 1.0;
uniform vec4 rings[8];             // x, z, Radius, Staerke (Welt)
uniform vec4 wax[8];               // x, z, Radius, -
uniform vec4 spills[4];           // Verschuettetes: x, z, Radius, Milchigkeit
uniform float deep = 0.0;          // Stimmung "deep": kuehles Holz, Licht wie durch Wasser
uniform vec4 wets[5];              // nasse Buecher: x, z, Drehung, Staerke
uniform vec3 drops[8];             // Einschlaege: x, z, Sekunden seither
uniform bool any_wet = false;
uniform vec3 flames[2];             // Kerzenflammen, die sich im Wasser spiegeln
varying vec3 w;

float box_edge(vec2 p, vec2 b) {
	vec2 d = abs(p) - b;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
}

void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 uv = UV * tile + offset;
	vec2 dx = dFdx(uv), dy = dFdy(uv);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 dir = v.xz / max(v.y, 0.25) * depth;
	int N = int(mix(40.0, 18.0, clamp(v.y, 0.0, 1.0))); // flacher Blick braucht feinere Schritte, sonst Rillen in den Fugen
	float layer = 1.0, h = textureGrad(height_tex, uv, dx, dy).r, pl = 1.0;
	vec2 p = uv;
	for (int i = 0; i < N && h < layer; i++) {
		pl = layer;
		layer -= 1.0 / float(N);
		p -= dir / float(N);
		h = textureGrad(height_tex, p, dx, dy).r;
	}
	// Zwischen den letzten beiden Schritten einkreisen, sonst zeichnen sich die Schritte als Rillen in den Fugen ab
	if (layer < 1.0) {
		vec2 out_p = p + dir / float(N);
		float out_l = pl;
		for (int i = 0; i < 6; i++) {
			vec2 mid = (p + out_p) * 0.5;
			float ml = (layer + out_l) * 0.5;
			if (textureGrad(height_tex, mid, dx, dy).r < ml) { out_p = mid; out_l = ml; } else { p = mid; layer = ml; }
		}
	}
	float hh = textureGrad(height_tex, p, dx, dy).r;
	vec3 col = textureGrad(albedo_tex, p, dx, dy).rgb * tone;
	col = mix(vec3(dot(col, vec3(0.3, 0.55, 0.15))), col, 0.74);
	float rough = textureGrad(rough_tex, p, dx, dy).r * rough_scale;
	float cavity = smoothstep(0.15, 0.72, hh);
	float n1 = texture(noise_tex, w.xz * 0.9).r;
	float n2 = texture(noise_tex, w.xz * 3.3 + 0.4).r;
	// Krugringe
	for (int i = 0; i < 8; i++) {
		if (rings[i].w <= 0.0) { continue; }
		float d = length(w.xz - rings[i].xy) + (n2 - 0.5) * 0.012;
		float r = smoothstep(0.013, 0.003, abs(d - rings[i].z)) + 0.45 * smoothstep(0.008, 0.002, abs(d - rings[i].z * 0.93));
		r *= rings[i].w * smoothstep(0.30, 0.62, n1 + n2 * 0.5);
		col *= 1.0 - 0.62 * clamp(r, 0.0, 1.0);
		rough = mix(rough, 0.70, clamp(r, 0.0, 1.0) * 0.6);
	}
	vec3 nm = textureGrad(normal_tex, p, dx, dy).xyz;
	float wx = 0.0;
	for (int i = 0; i < 8; i++) {
		if (wax[i].z <= 0.0) { continue; }
		vec2 q = w.xz - wax[i].xy;
		float an = atan(q.y, q.x);
		float d = length(q) / (wax[i].z * (1.0 + 0.13 * sin(an * 2.0 + wax[i].x * 9.0) + 0.05 * sin(an * 3.0 + wax[i].y * 7.0)));
		float m = smoothstep(1.0, 0.86, d);
		if (m > wx) {
			wx = m;
			vec2 e = normalize(q + 1e-5) * smoothstep(0.55, 0.95, d) * 0.38;
			nm = mix(nm, vec3(0.5 + e.x, 0.5 - e.y, 1.0), m);
		}
	}
	col = mix(col, vec3(0.52, 0.37, 0.19) * mix(0.7, 1.0, wx), wx * 0.9);
	rough = mix(rough, 0.38, wx);
	float spilt = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 q = w.xz - spills[i].xy;
		if (spills[i].z <= 0.0 || dot(q, q) > spills[i].z * spills[i].z * 4.0) { continue; }
		// runde Zungen statt Rauschen: Fluessigkeit zieht sich glatt zusammen
		float an = atan(q.y, q.x), ph = spills[i].x * 7.0 + spills[i].y * 3.0;
		float edge = 0.70 + 0.16 * sin(an + ph) + 0.12 * sin(an * 2.0 - ph * 1.7) + 0.07 * sin(an * 3.0 + ph * 2.3) + 0.045 * sin(an * 7.0 + ph);
		float d = length(q) / (spills[i].z * edge);
		float m = smoothstep(1.0, 0.95, d);
		if (m <= spilt) { continue; }
		spilt = m;
		float froth = spills[i].w * smoothstep(0.25, 0.62, texture(noise_tex, w.xz * 1.1 + ph).r + 0.22 * smoothstep(0.5, 0.95, d));
		col = mix(col, mix(col * 0.62, vec3(0.62, 0.57, 0.47) * mix(0.82, 1.0, n2), froth), m);
		vec2 e = normalize(q + 1e-5) * smoothstep(0.80, 0.97, d) * 0.30;
		nm = mix(nm, vec3(0.5 + e.x, 0.5 - e.y, 1.0), m * 0.92);
	}
	float soaked = 0.0, pool = 0.0, rim = 0.0;
	vec2 lean = vec2(0.0);
	vec2 ripple = vec2(0.0);
	if (any_wet) {
		float n3 = texture(noise_tex, w.xz * 0.35 + 0.7).r;
		for (int i = 0; i < 5; i++) {
			if (wets[i].w <= 0.0) { continue; }
			vec2 q = w.xz - wets[i].xy;
			float c = cos(wets[i].z), s = sin(wets[i].z);
			q = vec2(c * q.x - s * q.y, s * q.x + c * q.y);
			float e = box_edge(q - vec2(-0.02, 0.17), vec2(0.54, 0.74));
			float reach = 0.17 + 0.80 * (n3 - 0.42) + 0.14 * (n1 - 0.5) + 0.05 * smoothstep(0.3, 0.8, q.y);
			soaked = max(soaked, wets[i].w * smoothstep(reach + 0.10, reach + 0.03, e + (n2 - 0.5) * 0.04));
			pool = max(pool, wets[i].w * smoothstep(reach, reach - 0.022, e));
			float r = wets[i].w * smoothstep(reach, reach - 0.022, e) * smoothstep(reach - 0.085, reach - 0.020, e);
			if (r > rim) { rim = r; lean = normalize(w.xz - wets[i].xy); }
		}
		for (int i = 0; i < 8; i++) {
			vec2 q = w.xz - drops[i].xy;
			float r = length(q), age = drops[i].z;
			float front = age * 0.30;
			ripple += q / max(r, 0.001) * sin((r - front) * 130.0) * exp(-age * 2.2) * smoothstep(0.06, 0.0, abs(r - front)) * step(0.001, age);
		}
		col *= mix(1.0, 0.50, soaked) * mix(1.0, 0.62, pool);
		cavity = mix(cavity, 1.0, pool * 0.6);
	}
	if (deep > 0.0) {
		float a1 = texture(noise_tex, w.xz * 0.42 + vec2(TIME * 0.010, TIME * 0.006)).r;
		float a2 = texture(noise_tex, w.xz * 0.50 - vec2(TIME * 0.007, TIME * 0.009) + 0.3).r;
		float web = pow(clamp(1.0 - abs(a1 - a2) * 8.0, 0.0, 1.0), 3.0);
		col = mix(col, vec3(dot(col, vec3(0.3, 0.55, 0.15))) * vec3(0.72, 1.0, 0.95), 0.45 * deep);
		col *= 1.0 + deep * 0.55 * web;
	}
	ALBEDO = col * mix(0.35, 1.0, cavity);
	// alter Lack: auf den Dielen blank gescheuert, in Fugen und Flecken stumpf
	float worn = smoothstep(0.35, 0.65, n1 * 0.6 + n2 * 0.4);
	ROUGHNESS = clamp(rough * mix(0.62, 0.95, worn) + (1.0 - cavity) * 0.3, mix(0.46, 0.34, wx), 1.0);
	SPECULAR = mix(0.24 * cavity, 0.4, wx);
	ROUGHNESS = mix(ROUGHNESS, 0.10, spilt);
	SPECULAR = mix(SPECULAR, 0.5, spilt);
	if (any_wet) {
		ROUGHNESS = mix(mix(ROUGHNESS, 0.40, soaked), 0.045, pool);
		SPECULAR = mix(mix(SPECULAR, 0.32, soaked), 1.0, pool);
		nm = mix(nm, vec3(vec2(0.5) + vec2(ripple.x, -ripple.y) * 0.22 + vec2(lean.x, -lean.y) * rim * 0.10, 1.0), pool * 0.96);
	}
	if (any_wet) {
		vec3 up = normalize(vec3(ripple.x * 0.10 + lean.x * rim * 0.05, 1.0, ripple.y * 0.10 + lean.y * rim * 0.05));
		vec3 r = reflect(-v, up);
		vec3 shine = vec3(0.55, 0.27, 0.10) * 0.05 * smoothstep(0.15, 0.95, -r.z); // warmer Raum dahinter
		for (int i = 0; i < 2; i++) {
			vec3 to = flames[i] - w;
			float t = max(dot(to, r), 0.0);
			vec3 o = to - r * t;
			o.y *= 0.55;
			float d = length(o);
			shine += vec3(1.0, 0.62, 0.26) * (1.6 * exp(-d * d * 900.0) + 0.13 * exp(-d * d * 26.0));
		}
		EMISSION = shine * pool * (1.0 - deep);
	}
	AO = mix(0.3, 1.0, cavity);
	AO_LIGHT_AFFECT = 0.6;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 1.15;
}
