shader_type spatial;
// Glutbett: helle Asche, darunter langsam atmende Glut. UV = Meter, Mitte bei (0, 0.5); Kohlebrocken um 20 versetzt
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

void fragment() {
	float coal = step(10.0, UV.x);
	vec2 at = UV - vec2(20.0 * coal, 0.0);
	float a = texture(noise_tex, UV * 1.3).r;
	float b = texture(noise_tex, UV * 5.1 + 0.37).r;
	float c = texture(noise_tex, UV * 13.0 + 0.11).r;
	float breath = texture(noise_tex, UV * 0.8 + vec2(TIME * 0.035, TIME * 0.02)).r;
	float mid = smoothstep(0.62, 0.05, length((at - vec2(0.0, 0.52)) * vec2(0.85, 1.25)));
	float heat = mid * smoothstep(0.36, 0.72, b * 0.55 + c * 0.35 + breath * 0.35);
	vec3 ash = mix(vec3(0.06, 0.05, 0.045), vec3(0.50, 0.47, 0.44), smoothstep(0.3, 0.7, a * 0.5 + c * 0.5));
	ALBEDO = ash * mix(0.12, 0.3, b) * mix(1.0, 0.12, coal);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	EMISSION = mix(vec3(1.0, 0.08, 0.01), vec3(1.0, 0.46, 0.10), heat) * heat * 2.6;
}
