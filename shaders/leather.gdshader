shader_type spatial;
render_mode specular_schlick_ggx;
// Einband: Leder mit gepraegter Goldfolie. Planare Projektion im Objektraum.
uniform vec3 base_color : source_color = vec3(0.4, 0.1, 0.08);
uniform sampler2D tone_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D foil_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D spine_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool tinted = false;
uniform bool has_foil = false;
uniform bool rules = true; // goldene Linien an Kopf und Fuss des Rueckens
uniform float wet = 0.0;
uniform float gold_corner = 0.0; // Vorzeichen: Seite der goldenen Ecke
uniform float char_amount = 0.0;
uniform bool is_spine = false;
uniform float highlight = 0.0;
uniform vec2 board = vec2(1.055, 1.484);
varying vec3 o_pos;
varying vec3 o_n;

void vertex() {
	o_pos = VERTEX;
	o_n = NORMAL;
	TANGENT = normalize(vec3(1.0, 0.0, 0.0) - NORMAL * NORMAL.x + vec3(0.0, 0.0001, 0.0));
	BINORMAL = normalize(cross(TANGENT, NORMAL));
}

float foil_at(vec2 uv) { return texture(foil_tex, uv).r; }

void fragment() {
	vec2 puv = o_pos.xz;
	if (abs(o_n.y) < 0.5) { puv = abs(o_n.x) > abs(o_n.z) ? o_pos.yz : o_pos.xy; }
	float tone = texture(tone_tex, puv * 0.85).r;
	vec3 nm = texture(grain_normal, puv * 0.85).xyz;
	nm.xy += (texture(grain_normal, puv * 4.3).xy - 0.5) * 0.45; // Mikrostruktur
	vec2 fuv = vec2(o_pos.x / board.x, o_pos.z / board.y + 0.5);
	float foil = 0.0;
	vec2 grad = vec2(0.0);
	if (o_n.y > 0.4) {
		// Titel im Feld zwischen zweitem und drittem Bund
		fuv = vec2(o_pos.x / 0.204, (o_pos.z + 0.187) / 0.178);
		if (has_foil && is_spine && fuv.y > 0.0 && fuv.y < 1.0) {
			vec2 px = vec2(1.6 / 512.0, 1.6 / 448.0);
			foil = foil_at(fuv);
			grad = vec2(foil_at(fuv + vec2(px.x, 0.0)) - foil_at(fuv - vec2(px.x, 0.0)),
					foil_at(fuv + vec2(0.0, px.y)) - foil_at(fuv - vec2(0.0, px.y)));
		}
		if (is_spine && rules) {
			float z = abs(o_pos.z);
			foil = max(foil, 1.0 - smoothstep(0.0022, 0.0040, min(abs(z - 0.69), abs(z - 0.565))));
		}
	}
	float worn = texture(tone_tex, puv * 3.7 + 0.31).r * 0.6 + tone * 0.6;
	float relief = clamp(foil, 0.0, 1.0); // Graustufen der Maske = Hoehe
	foil = smoothstep(0.12, 0.30, foil) * mix(0.80, 1.0, smoothstep(0.30, 0.55, worn));
	// abgegriffene Kanten
	float ed = is_spine ? 0.0 : max(smoothstep(0.035, 0.0, board.x - o_pos.x), smoothstep(0.035, 0.0, board.y * 0.5 - abs(o_pos.z)));
	vec3 leather = base_color * mix(0.55, 1.20, tone) ;
	float rub = ed * smoothstep(0.45, 0.85, worn);
	leather = mix(leather, base_color * 1.1 + vec3(0.16, 0.095, 0.05), rub * 0.75);
	if (is_spine && o_n.y > 0.1) {
		vec3 sp = texture(spine_tex, vec2(o_pos.x / 0.204, o_pos.z / board.y + 0.5)).rgb;
		leather = tinted ? base_color * dot(sp, vec3(0.4, 0.4, 0.2)) / 0.055 * 0.6 : sp * 1.25;
	}
	vec3 gold = vec3(0.95, 0.66, 0.26) * mix(0.75, 1.1, tone);
	gold *= mix(0.30, 1.0, smoothstep(0.35, 0.9, relief));
	float f = clamp(foil, 0.0, 1.0);
	ALBEDO = mix(leather, gold, f);
	METALLIC = f * 0.82;
	float polish = smoothstep(0.35, 0.75, texture(tone_tex, puv * 0.45 + 0.7).r);
	ROUGHNESS = mix(mix(0.78, 0.42, polish) * mix(0.8, 1.15, texture(rough_tex, puv * 0.85).r) + rub * 0.12, mix(0.52, 0.36, polish), f);
	SPECULAR = 0.28;
	if (gold_corner != 0.0) {
		float g = smoothstep(0.43, 0.38, length((o_pos.xz - vec2(1.055, 0.742 * gold_corner)) * vec2(1.0, 0.85)) + (texture(tone_tex, o_pos.xz * 0.9).r - 0.5) * 0.3);
		ALBEDO = mix(ALBEDO, vec3(1.0, 0.70, 0.25) * mix(0.7, 1.0, tone), g);
		METALLIC = mix(METALLIC, 1.0, g);
		ROUGHNESS = mix(ROUGHNESS, 0.28, g);
	}
	if (char_amount > 0.0) {
		float c = char_amount * smoothstep(0.30, 0.55, tone * 0.5 + worn * 0.5);
		ALBEDO *= mix(1.0, 0.16, c);
		ROUGHNESS = mix(ROUGHNESS, 0.95, c);
	}
	if (wet > 0.0) {
		ALBEDO *= mix(1.0, 0.60, wet);
		ROUGHNESS = mix(ROUGHNESS, 0.28, wet * 0.85);
		SPECULAR = mix(SPECULAR, 0.5, wet);
	}
	nm.xy = mix(nm.xy, vec2(0.5), f * 0.6);
	nm.xy += vec2(-grad.x, grad.y) * 0.42;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 0.9;
	EMISSION = ALBEDO * highlight * 0.8;
	if (o_n.y < -0.5 && !is_spine) { // Innenseite: schlichtes dunkles Leder
		ALBEDO = leather * mix(0.42, 0.60, rub);
		EMISSION = vec3(0.0);
		METALLIC = 0.0;
	}
}
