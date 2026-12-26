shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;
// Naesse, die durchs alte Fenster dringt: erst einzelne Tropfen, dann kleine Lachen. Liegt duenn ueber dem Holz.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float wet = 0.0;
uniform float round_shape = 0.0; // 1 = Fassdeckel
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float water(vec2 p) {
	float pool = texture(noise_tex, p * 0.55 + 0.13).r + 0.25 * (texture(noise_tex, p * 2.1).r - 0.5);
	float dry = 0.80 - mix(0.42, 0.21, round_shape) * wet; // auf dem Brett steht mehr als auf dem Fass
	float h = smoothstep(dry, dry + 0.06, pool);
	vec2 g = p * 17.0;
	vec2 c = floor(g);
	vec2 r = fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)))) * 43758.5);
	float drop = smoothstep(0.10 + 0.22 * r.x, 0.02, length(fract(g) - 0.35 - 0.3 * r)) * step(1.0 - 0.55 * wet, r.y);
	return max(h, drop);
}

void fragment() {
	const float STEP = 0.006;
	vec2 p = w.xz;
	float h = water(p);
	vec2 slope = vec2(water(p + vec2(STEP, 0.0)) - h, water(p + vec2(0.0, STEP)) - h);
	// Ab und zu faellt ein Tropfen und zieht einen Ring
	vec2 spot = p * 3.0;
	vec2 id = floor(spot);
	float born = fract(sin(dot(id, vec2(41.3, 289.1))) * 9631.7);
	float age = fract(TIME * 0.45 + born);
	float ring = sin((length(fract(spot) - 0.5) - age * 0.5) * 60.0) * exp(-pow((length(fract(spot) - 0.5) - age * 0.5) * 14.0, 2.0)) * (1.0 - age);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-slope.x * 0.9 + ring * 0.12, 1.0, -slope.y * 0.9)), 0.0)).xyz);
	float edge = mix(1.0, smoothstep(0.5, 0.46, length(UV - 0.5)), round_shape);
	ALBEDO = vec3(0.010, 0.009, 0.010);
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
	ALPHA = h * 0.62 * edge * smoothstep(0.0, 0.12, wet);
}
