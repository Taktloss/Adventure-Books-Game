shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// Gaensefeder: schraege Aeste links und rechts vom Kiel, am Rand ausgefranst, im Gegenlicht durchscheinend.
// UV.x = laengs, UV.y = quer mit dem Kiel in der Mitte
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

void fragment() {
	float side = abs(UV.y - 0.5) * 2.0;
	float along = UV.x - side * 0.16; // die Aeste laufen schraeg zur Spitze
	float clump = texture(noise_tex, vec2(along * 3.0, UV.y > 0.5 ? 0.2 : 0.7)).r;
	float barb = along * 150.0 + clump * 5.0;
	float fine = smoothstep(1.2, 0.3, fwidth(barb)); // zu fein zum Zeichnen: glatt
	float ridge = sin(barb * 6.2832);
	float split = smoothstep(0.62, 0.70, texture(noise_tex, vec2(along * 9.0, 0.45)).r) * smoothstep(0.45, 1.0, side);
	float frayed = side + split * 0.55 + (0.5 + 0.5 * ridge) * 0.05 * fine + clump * 0.06;
	ALPHA = 1.0 - smoothstep(0.98, 1.03, frayed);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec3 c = mix(vec3(0.80, 0.75, 0.66), vec3(0.50, 0.42, 0.33), smoothstep(0.35, 1.0, UV.x) * (0.35 + clump * 0.9));
	c *= mix(1.0, 0.80 + 0.20 * ridge, 0.75 * fine) * mix(0.72, 1.0, smoothstep(0.0, 0.16, side));
	ALBEDO = c;
	ROUGHNESS = 0.62;
	SPECULAR = 0.3;
	BACKLIGHT = c * vec3(0.42, 0.34, 0.24);
}
