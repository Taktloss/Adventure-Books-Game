shader_type canvas_item;
void fragment() {
	COLOR = vec4(0.0, 0.0, 0.0, 0.75 * COLOR.a * (1.0 - smoothstep(0.36, 0.5, length(UV - 0.5))));
}
