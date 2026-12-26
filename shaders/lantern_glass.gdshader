shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Altes Bernsteinglas mit Schlieren, von der Kerze dahinter angeleuchtet; oben und am Rand verrusst.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D glass_tex : source_color, filter_linear_mipmap;
void fragment() {
	vec3 streaks = texture(glass_tex, vec2(FRONT_FACING ? UV.x : 1.0 - UV.x, 1.0 - UV.y)).rgb;
	vec2 p = (UV - vec2(0.5, 0.52)) * vec2(1.0, 1.1);
	float near = exp(-dot(p, p) * 8.0);
	float rim = max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0;
	float soot = smoothstep(0.72, 1.0, rim) * (0.4 + 0.6 * texture(noise_tex, UV * 2.3).r);
	float flicker = 0.92 + 0.32 * (texture(noise_tex, vec2(TIME * 0.21, 0.37)).r - 0.5);
	ALBEDO = streaks * vec3(1.45, 0.80, 0.26) * mix(0.60, 3.0, near) * flicker * (1.0 - 0.7 * soot);
	ALPHA = clamp(mix(0.62, 0.36, near) + soot * 0.3, 0.0, 0.92);
}
