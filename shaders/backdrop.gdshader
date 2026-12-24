shader_type canvas_item;
// Weichgezeichnete, abgedunkelte Szene hinter Hauptmenue und Einstellungen. amount 0 = unsichtbar.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform float dim = 0.95;
uniform float blur : hint_range(0.0, 1.0) = 1.0;
uniform float bright : hint_range(0.0, 1.0) = 1.0; // Aufblenden beim Start
void fragment() {
	vec3 sum = vec3(0.0);
	float lod = amount * blur * 2.6;
	vec2 px = SCREEN_PIXEL_SIZE * exp2(lod) * 0.75 * blur;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			sum += textureLod(screen, SCREEN_UV + vec2(float(x), float(y)) * px, lod).rgb;
		}
	}
	float edge = smoothstep(0.25, 0.95, length((UV - 0.5) * vec2(1.25, 1.1)));
	vec3 c = sum / 9.0 * mix(1.0, dim * (1.0 - 0.6 * edge), amount);
	COLOR = vec4(c * bright, 1.0);
}
