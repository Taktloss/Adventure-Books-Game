shader_type canvas_item;
render_mode blend_mix;
// Tinten-Schleife aus einem Atlas: Graustufen = Deckkraft, Felder zeilenweise.

uniform sampler2D atlas : filter_linear, repeat_disable;
uniform vec4 ink = vec4(0.149, 0.094, 0.055, 1.0);
uniform vec2 cells = vec2(5.0, 5.0);
uniform float frames = 1.0;
uniform float position = 0.0; // Bildnummer mit Nachkommaanteil

float coverage(vec2 uv, float frame) {
	vec2 atlas_size = vec2(textureSize(atlas, 0));
	vec2 cell_size = atlas_size / cells;
	// halbes Pixel Rand, sonst liefe beim Filtern das Nachbarfeld herein
	vec2 inside = clamp(uv * cell_size, vec2(0.5), cell_size - 0.5);
	vec2 cell = vec2(mod(frame, cells.x), floor(frame / cells.x));
	return textureLod(atlas, (cell * cell_size + inside) / atlas_size, 0.0).r;
}

void fragment() {
	float now = floor(position);
	float a = coverage(UV, mod(now, frames));
	float b = coverage(UV, mod(now + 1.0, frames));
	COLOR = vec4(ink.rgb, mix(a, b, position - now));
}
