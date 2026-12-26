shader_type spatial;
// Kaminsteine mit dem Bild der Vorlage. UV2 = (eigene Zahl, 1 im Feuerraum)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float wall = 0.0; // 1 = Rueckwand des Schankraums
const vec2 OPENING = vec2(-1.55, -0.45); // Mitte der Feueroeffnung
varying vec3 pos;
varying float up_face;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_face = NORMAL.y;
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	c *= mix(0.85, 1.12, fract(UV2.x * 7.3));
	float n = texture(noise_tex, pos.xy * 0.55 + pos.z * 0.3).r;
	float grey = dot(c, vec3(0.3, 0.5, 0.2));
	// Feuerraum: gebrannte Ziegel, nach oben hin schwarz vor Russ
	vec3 brick = mix(vec3(grey), c, 0.4) * vec3(1.05, 0.62, 0.44);
	brick *= mix(1.0, 0.10, smoothstep(-0.75, 0.25, pos.y + (n - 0.5) * 0.9));
	c = mix(c, brick, UV2.y);
	// Russfahne ueber der Oeffnung
	float up = smoothstep(0.75, 0.05, abs(pos.x - OPENING.x + (n - 0.5) * 0.5)) * smoothstep(0.0, 0.35, pos.y) * smoothstep(2.6, 0.7, pos.y);
	c *= mix(1.0, 0.38, up * smoothstep(0.25, 0.65, n) * (1.0 - UV2.y) * (1.0 - wall));
	// Rueckwand: grosse Flecken aus Rauch und Feuchte, nach unten dunkler
	float stain = texture(noise_tex, pos.xy * 0.13 + 0.3).r * 0.65 + n * 0.35;
	c *= mix(1.0, mix(0.42, 0.95, smoothstep(0.30, 0.66, stain)) * mix(0.6, 1.0, smoothstep(-1.4, 0.6, pos.y)), wall);
	// Bodenplatten vor dem Feuer: Asche und Russ
	float floor_ash = smoothstep(0.6, 0.9, up_face) * smoothstep(-0.80, -0.95, pos.y);
	c = mix(c, vec3(grey) * 0.9, floor_ash * 0.6);
	ALBEDO = c * mix(1.05, 0.42, UV2.y) * mix(1.0, 0.30, floor_ash);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
	// Widerschein der Glut auf den unteren Ziegeln
	float glow = UV2.y * exp(-3.2 * length(vec2((pos.x - OPENING.x) * 0.75, pos.y + 0.95)));
	EMISSION = c * vec3(1.0, 0.30, 0.07) * glow * (0.55 + 0.35 * texture(noise_tex, vec2(TIME * 0.22, 0.3)).r);
}
