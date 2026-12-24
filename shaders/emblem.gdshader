shader_type canvas_item;
// Messingemblem im Kerzenschein: leises Flackern und ab und zu ein Glanz, der ueber das Metall laeuft.
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float flicker = 1.0 + 0.035 * sin(TIME * 7.3) * sin(TIME * 3.1 + 1.0) + 0.03 * sin(TIME * 1.7);
	float light = mix(1.18, 0.82, smoothstep(0.0, 1.0, UV.y * 0.7 + UV.x * 0.3));
	float metal = smoothstep(0.32, 0.75, max(c.r, c.g)) * smoothstep(0.04, 0.22, c.r - c.b);
	float at = mod(TIME, 8.0) * 0.9 - 0.6;
	float shine = exp(-pow((UV.x * 0.8 + UV.y * 0.45 - at) * 7.0, 2.0));
	vec3 warm = vec3(1.0, 0.78, 0.45);
	c.rgb = c.rgb * light * mix(vec3(1.0), warm * 1.18, 0.22) * flicker + warm * metal * shine * 0.42;
	COLOR = vec4(c.rgb, c.a * COLOR.a);
}
