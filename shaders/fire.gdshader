shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Kaminfeuer: einzelne Zungen, die sich nach oben verjuengen, abreissen und dunkler werden
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float seed = 0.0;
uniform float draught = 0.0; // Zugluft

void fragment() {
	float y = 1.0 - UV.y;
	float t = TIME + seed * 7.0;
	// Die Luft reisst die Zungen seitlich, oben staerker als unten
	float sway = texture(noise_tex, vec2(seed * 0.31, y * 0.30 - t * 0.34)).r - 0.5;
	float curl = texture(noise_tex, vec2(UV.x * 0.7 + seed, y * 0.8 - t * 0.62)).r - 0.5;
	float x = UV.x + sway * (0.34 + 0.30 * draught) * y - 0.10 * draught * y + curl * (0.20 + 0.12 * draught) * (0.15 + y);
	// Wo gerade eine Zunge steht und wie hoch sie reicht
	float tongue = texture(noise_tex, vec2(x * 1.15 + seed * 0.37, t * 0.10 - y * 0.10)).r;
	float side = 1.0 - pow(abs(UV.x - 0.5) * 2.0, 2.2);
	float reach = clamp((tongue - 0.30) * 2.1, 0.0, 1.0) * (0.30 + 0.70 * side);
	float lick = texture(noise_tex, vec2(x * 2.6 + seed, y * 0.75 - t * 0.95)).r;
	float body = reach - y + (lick - 0.5) * (0.35 + 0.9 * y);
	float edge = smoothstep(0.0, 0.10, body);
	float hot = smoothstep(0.02, 0.55, body);
	float a = edge * smoothstep(0.0, 0.10, side) * smoothstep(0.0, 0.05, y) * (1.0 - smoothstep(0.75, 1.0, y));
	vec3 c = mix(vec3(1.0, 0.10, 0.005), vec3(1.0, 0.27, 0.025), smoothstep(0.0, 0.35, hot));
	c = mix(c, vec3(1.0, 0.50, 0.09), smoothstep(0.35, 1.0, hot));
	ALBEDO = c * (0.70 + 0.75 * hot);
	ALPHA = a * 0.62;
}
