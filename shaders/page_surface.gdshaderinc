// Papier + Tinte. Die Seitentexturen haben keine Mipmaps, darum wird hier
// ueber die Pixelflaeche gemittelt (scharf und ohne Flimmern).
uniform sampler2D paper_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paper_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float self_light = 0.5;
uniform vec3 self_tint : source_color = vec3(1.0, 0.87, 0.68);

#ifdef MOOD // nur in der Stimmungsvariante, siehe Book3D._mood_shader()
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float damp = 0.0; // 1 = feuchte Seite: Wasserraender, Salzkruste, gewellt

vec3 damp_paper(vec3 p, vec2 sv, vec2 sheet, float d) {
	vec2 o = sheet * vec2(0.37, 0.21);
	float e = min(1.0 - sv.x, min(sv.y, 1.0 - sv.y) * 1.414); // Abstand zum Aussenrand in Seitenbreiten
	float n = texture(noise_tex, sv * vec2(0.9, 1.25) + o).r;
	float fine = texture(noise_tex, sv * vec2(5.0, 7.0) + o).r;
	vec3 c = p;
	for (int i = 0; i < 2; i++) {
		float k = float(i);
		float m = texture(noise_tex, sv * vec2(0.8, 1.13) * (1.0 + 0.5 * k) + o + 0.43 * k).r;
		float lim = mix(0.020, 0.150 - 0.05 * k, smoothstep(0.36, 0.66, m)) + (fine - 0.5) * 0.012;
		float inside = smoothstep(lim, lim - 0.010, e);
		float line = exp(-pow((e - lim) / 0.0032, 2.0));
		c *= mix(vec3(1.0), vec3(0.86, 0.87, 0.80), inside * 0.75);
		c *= mix(vec3(1.0), vec3(0.66, 0.60, 0.46), line * 0.55);
	}
	// Wellen: nur ein Hauch Schattierung
	c *= 1.0 + 0.030 * sin(sv.y * 27.0 + n * 7.0) * smoothstep(0.25, 1.0, sv.x);
	// Salz bluht an der Kante aus
	float grain = texture(noise_tex, sv * vec2(21.0, 29.0) + o).r;
	float salt = smoothstep(17.0, 3.0, d + (n - 0.5) * 26.0) * smoothstep(0.44, 0.60, grain * 0.6 + fine * 0.4);
	c = mix(c, vec3(0.80, 0.83, 0.79), salt * 0.80);
	// Licht wie durch Wasser, nur am aeussersten Rand
	float a1 = texture(noise_tex, sv * 0.9 + vec2(TIME * 0.011, TIME * 0.006)).r;
	float a2 = texture(noise_tex, sv * 1.1 - vec2(TIME * 0.008, TIME * 0.010) + 0.3).r;
	c *= 1.0 + 0.10 * pow(clamp(1.0 - abs(a1 - a2) * 7.0, 0.0, 1.0), 3.0) * smoothstep(0.10, 0.0, e);
	return mix(p, c, damp);
}

uniform float skin = 0.0; // 1 = Pergament aus Haut: Poren, Adern am Rand, atmet

float breath_at(vec2 p) { return sin(TIME * 1.05 - length(p - 0.5) * 1.6); }

vec3 skin_paper(vec3 p, vec2 sv, vec2 sheet) {
	vec2 o = sheet * vec2(0.31, 0.47);
	float e = min(1.0 - sv.x, min(sv.y, 1.0 - sv.y) * 1.414);
	float cloud = texture(noise_tex, sv * vec2(0.7, 1.0) + o).r;
	float pore = texture(noise_tex, sv * vec2(26.0, 36.0) + o).r;
	// Adern: Hoehenlinien eines weichen Rauschens, laufen zum Rand hin aus
	vec2 bend = sv * vec2(0.62, 0.88) + o + 0.05 * (texture(noise_tex, sv * 2.6 + o).r - 0.5);
	float vein = exp(-pow((texture(noise_tex, bend).r - 0.5) / 0.0065, 2.0)) + 0.6 * exp(-pow((texture(noise_tex, bend * 1.9 + 0.4).r - 0.5) / 0.010, 2.0));
	float beat = 0.80 + 0.20 * breath_at(sv);
	vec3 c = p * mix(vec3(1.0, 0.93, 0.86), vec3(0.97, 0.84, 0.74), smoothstep(0.35, 0.65, cloud));
	c *= mix(vec3(1.0), vec3(0.74, 0.50, 0.46), clamp(vein, 0.0, 1.0) * 0.42 * beat * smoothstep(0.15, 0.02, e));
	c *= 1.0 - 0.07 * smoothstep(0.60, 0.72, pore);
	c *= 1.0 + 0.016 * breath_at(sv);
	return mix(p, c, skin);
}
#endif

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

vec3 to_srgb(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}

// Liefert vormultiplizierte sRGB-Tinte.
vec4 ink_sample(sampler2D tex, vec2 uv, vec2 dx, vec2 dy, bool premul) {
	vec4 sum = vec4(0.0);
	for (int j = 0; j < 4; j++) {
		for (int i = 0; i < 4; i++) {
			vec2 o = (vec2(float(i), float(j)) + 0.5) / 4.0 - 0.5;
			vec4 c = textureLod(tex, uv + (dx * o.x + dy * o.y) * 0.85, 0.0);
			if (!premul) { c.rgb *= c.a; }
			sum += c;
		}
	}
	return sum / 16.0;
}

// Bogen: sv = (Abstand vom Bund, Hoehe); sheet = (Papier b?, senkrecht gespiegelt)
vec3 sheet_paper(vec2 sv, vec2 sheet, float d) {
#ifdef COMIC
	return vec3(0.80, 0.74, 0.62);
#endif
	vec2 q = vec2(sv.x, mix(sv.y, 1.0 - sv.y, sheet.y));
	vec3 p = mix(texture(paper_a, q).rgb, texture(paper_b, q).rgb, sheet.x);
	// Randzone: vergilbt, an der Bruchkante faserig hell
	float n = texture(paper_a, sv * 3.1 + 0.2).g;
	p *= mix(vec3(0.60, 0.46, 0.30), vec3(1.0), smoothstep(-1.0, 13.0 + 10.0 * n, d));
	p = mix(p, vec3(0.80, 0.68, 0.48), 0.55 * smoothstep(2.6, 0.6, d));
#ifdef MOOD
	if (damp > 0.0) { p = damp_paper(p, sv, sheet, d); }
	if (skin > 0.0) { p = skin_paper(p, sv, sheet); }
#endif
	return p;
}

vec3 sheet_normal(vec2 sv, vec2 sheet, float mirror) {
#ifdef COMIC
	return vec3(0.5, 0.5, 1.0);
#endif
	vec2 q = vec2(sv.x, mix(sv.y, 1.0 - sv.y, sheet.y));
	vec3 n = mix(texture(normal_a, q).xyz, texture(normal_b, q).xyz, sheet.x);
	if (sheet.y > 0.5) { n.y = 1.0 - n.y; }
	if (mirror > 0.5) { n.x = 1.0 - n.x; }
#ifdef MOOD
	if (damp > 0.0) { n.y += 0.085 * damp * cos(sv.y * 27.0 + sv.x * 4.0) * smoothstep(0.25, 1.0, sv.x); }
	if (skin > 0.0) { n.xy += (sv - 0.5) * 0.10 * skin * breath_at(sv); }
#endif
	return n;
}

vec3 page_color(sampler2D tex, vec2 uv, bool premul, bool has_ink, vec3 paper, vec2 sv) {
	if (!has_ink) { return paper; }
#ifdef COMIC // deckender Vierfarbdruck
	vec4 print = ink_sample(tex, uv, dFdx(uv), dFdy(uv), premul);
	vec3 full = to_linear(print.rgb / max(print.a, 0.001));
	return max(mix(vec3(dot(full, vec3(0.21, 0.72, 0.07))), full, 1.28), vec3(0.0)); // die Tonwertkurve der Szene nimmt Farbe weg
#endif
#ifdef MOOD
	vec2 dx = dFdx(uv), dy = dFdy(uv);
	if (skin > 0.0) { uv -= (uv - 0.5) * 0.0028 * skin * breath_at(sv); } // die Seite hebt und senkt sich
	vec4 ink = ink_sample(tex, uv, dx, dy, premul);
#else
	vec4 ink = ink_sample(tex, uv, dFdx(uv), dFdy(uv), premul);
#endif
	vec3 ic = to_linear(ink.rgb / max(ink.a, 0.001));
	// Papierfaser schimmert minimal durch die Tinte
	float soak = texture(paper_a, sv * 5.0).g;
	float a = clamp(ink.a * mix(1.0, 0.93, smoothstep(0.6, 0.95, soak)), 0.0, 1.0);
	// Eisengallustinte: warmes Dunkelbraun, Halbtoene bleiben erhalten
	ic = ic * vec3(0.46, 0.38, 0.32) + vec3(0.002, 0.0008, 0.0);
	// In sRGB mischen wie die Seitenvorschau: linear gemischt bleichen Halbtoene und Schraffuren aus
	return to_linear(mix(to_srgb(paper), to_srgb(ic * mix(vec3(1.0), paper, 0.30)), a));
}
