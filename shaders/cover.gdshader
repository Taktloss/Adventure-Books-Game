shader_type spatial;
render_mode specular_schlick_ggx;
// Vorderdeckel: Relief aus der Vorlage des Nutzers. Feines Gitter wird nach der Hoehenkarte
// verschoben, Kleines liefert die Normalmap. hrm = Hoehe, Rauheit, Metall.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D hrm_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 base_color : source_color = vec3(0.3, 0.1, 0.08);
uniform bool tinted = false; // Leder nach base_color umfaerben, Metall bleibt
uniform float height = 0.030;
uniform float highlight = 0.0;
uniform vec3 metal_tint = vec3(1.0); // Eisen statt Messing: kuehler und dunkler
uniform float metal_max = 0.78;
uniform float hide_gain = 1.0;
uniform float hide_sat = 1.18;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 wet = vec4(0.0); // x, z der Wasserquelle im Deckelsystem, Reichweite, Staerke
uniform float gold_corner = 0.0;     // vordere Ecke ist zu Gold geworden
uniform float char_amount = 0.0; // angesengte Kanten mit Glut
uniform float blink = 0.0;    // Tentakelwesen: Lidschlag
uniform float twitch = 0.0;   // Tentakelwesen: Zucken der Fangarme
varying vec2 o_xz;

// Wasserperlen: xy = Neigung, z = Deckung
vec3 beads(vec2 p) {
	vec3 r = vec3(0.0);
	for (int k = 0; k < 2; k++) {
		vec2 q = p * (k == 0 ? 11.0 : 19.0);
		vec2 c = floor(q);
		vec2 h = fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3))) + float(k)) * 43758.5);
		vec2 o = fract(q) - (0.3 + 0.4 * h);
		float rad = 0.07 + 0.17 * fract(h.x * 7.3 + h.y * 3.1);
		rad *= smoothstep(1.2, 3.0, rad / max(fwidth(q.x) + fwidth(q.y), 1e-4)); // zu klein zum Zeichnen: weg damit
		float m = smoothstep(rad + 1e-4, rad * 0.75, length(o)) * step(0.62, fract(h.x * 5.7 + h.y * 9.1));
		r.xy += o / max(rad, 1e-4) * m;
		r.z = max(r.z, m);
	}
	return r;
}

void vertex() {
	VERTEX.y += textureLod(hrm_tex, UV, 2.0).r * height;
	o_xz = VERTEX.xz;
}

void fragment() {
	vec2 uv = UV;
	if (twitch != 0.0) {
		vec2 q = (UV - vec2(0.49, 0.56)) / vec2(0.15, 0.075);
		uv += vec2(0.0075 * sin(UV.y * 60.0), 0.0030) * twitch * exp(-dot(q, q));
	}
	vec3 hrm = texture(hrm_tex, uv).rgb;
	vec3 col = texture(albedo_tex, uv).rgb;
	if (blink > 0.0) {
		for (int i = 0; i < 2; i++) { // Lid schiebt sich von oben ueber das Auge
			vec2 q = (UV - vec2(i == 0 ? 0.437 : 0.553, 0.3475)) / vec2(0.026, 0.0115);
			float lid = smoothstep(1.0, 0.7, length(q)) * smoothstep(0.25, -0.25, q.y + 1.2 - blink * 2.4);
			col = mix(col, texture(albedo_tex, UV - vec2(0.0, 0.021)).rgb * 0.8, lid);
		}
	}
	if (tinted) {
		float l = dot(col, vec3(0.45, 0.40, 0.15)) / 0.052;
		vec3 dyed = base_color * mix(l, l * l, 0.25) * 1.55 + vec3(0.05, 0.035, 0.02) * smoothstep(1.4, 3.5, l);
		col = mix(dyed, col, smoothstep(0.12, 0.45, hrm.b));
	}
	// Leder satt und dunkel wie in der Vorlage, Vertiefungen verschattet
	float cav = smoothstep(-0.055, 0.02, hrm.r - textureLod(hrm_tex, UV, 5.0).r);
	vec3 hide = pow(max(col, vec3(0.0)), vec3(1.18)) * 1.45;
	hide = max(mix(vec3(dot(hide, vec3(0.3, 0.5, 0.2))), hide, hide_sat), vec3(0.0)) * hide_gain * mix(0.55, 1.0, cav);
	ALBEDO = mix(hide, col * 1.65 * metal_tint, hrm.b);
	METALLIC = hrm.b * metal_max;
	ROUGHNESS = mix(max(hrm.g * 1.15, 0.52), max(hrm.g, 0.36 + (0.78 - metal_max) * 0.5), hrm.b);
	SPECULAR = mix(0.24, 0.5, hrm.b);
	vec3 n = texture(normal_tex, uv).xyz;
	n.xy += (texture(grain_normal, o_xz * 4.3).xy - 0.5) * 0.35 * (1.0 - hrm.b);
	if (wet.w > 0.0) {
		float far = length(o_xz - wet.xy) + (texture(noise_tex, o_xz * 0.8).r - 0.5) * 0.35;
		float w = wet.w * smoothstep(wet.z, wet.z * 0.76, far);
		vec3 b = beads(o_xz) * w;
		ALBEDO *= mix(1.0, 0.62, w * (1.0 - 0.5 * hrm.b));
		ROUGHNESS = mix(ROUGHNESS, mix(0.40, 0.14, b.z), w * 0.9);
		SPECULAR = mix(SPECULAR, 0.42, w);
		n.xy = mix(n.xy, vec2(0.5), 0.30 * w); // Wasserfilm glaettet das Korn
		n.xy = mix(n.xy, vec2(0.5) + vec2(b.x, -b.y) * 0.24, b.z);
	}
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 1.0;
	if (gold_corner > 0.0) {
		float far = length((o_xz - vec2(1.055, 0.742)) * vec2(1.0, 0.85));
		float n1 = texture(noise_tex, o_xz * 1.1).r - 0.5, n2 = texture(noise_tex, o_xz * 5.0).r - 0.5;
		float g = smoothstep(0.43, 0.38, far + n1 * 0.20 + n2 * 0.12);
		float lum = dot(col, vec3(0.35, 0.45, 0.2));
		ALBEDO = mix(ALBEDO, vec3(1.0, 0.70, 0.25) * mix(0.62, 1.05, smoothstep(0.01, 0.16, lum)) * mix(0.6, 1.0, cav), g);
		METALLIC = mix(METALLIC, 1.0, g);
		ROUGHNESS = mix(ROUGHNESS, 0.27, g);
		SPECULAR = mix(SPECULAR, 0.5, g);
	}
	EMISSION = ALBEDO * highlight * 0.8;
	if (char_amount > 0.0) {
		float e = min(min(1.055 - o_xz.x, o_xz.x + 0.06), 0.742 - abs(o_xz.y));
		float n1 = texture(noise_tex, o_xz * 0.9 + 0.2).r - 0.5, n2 = texture(noise_tex, o_xz * 4.0).r, n3 = texture(noise_tex, o_xz * 17.0).r;
		float f = e + n1 * 0.30 + (n2 - 0.5) * 0.07;
		float burnt = smoothstep(0.125, 0.055, f);
		vec3 ash = mix(vec3(0.010, 0.008, 0.007), vec3(0.17, 0.16, 0.15), smoothstep(0.56, 0.68, n3 * 0.5 + n2 * 0.5) * smoothstep(0.06, 0.0, f));
		ALBEDO *= mix(vec3(1.0), vec3(0.42, 0.30, 0.22), smoothstep(0.22, 0.10, f));
		ALBEDO = mix(ALBEDO, ash, burnt * (1.0 - 0.45 * hrm.b));
		METALLIC *= 1.0 - 0.6 * burnt;
		ROUGHNESS = mix(ROUGHNESS, 0.95, burnt);
		// Glut frisst sich am Rand entlang, dazu einzelne Funken
		float breath = 0.55 + 0.45 * sin(TIME * 1.7 + n1 * 40.0);
		float seam = exp(-pow((f - 0.085) / 0.007, 2.0)) * smoothstep(0.52, 0.62, texture(noise_tex, o_xz * 2.3 + vec2(TIME * 0.006, 0.0)).r);
		vec2 q = o_xz * 13.0;
		vec2 h = fract(sin(vec2(dot(floor(q), vec2(127.1, 311.7)), dot(floor(q), vec2(269.5, 183.3)))) * 43758.5);
		float dot_ = exp(-pow(length(fract(q) - 0.25 - 0.5 * h) / 0.085, 2.0)) * step(0.86, fract(h.x * 7.7 + h.y * 3.3))
				* (0.5 + 0.5 * sin(TIME * (1.0 + 2.0 * h.x) + h.y * 40.0)) * smoothstep(0.36, 0.16, f);
		EMISSION = EMISSION * (1.0 - burnt) + vec3(1.0, 0.20, 0.025) * (seam * breath * 2.6 + dot_ * 3.2) * char_amount;
	}
}
