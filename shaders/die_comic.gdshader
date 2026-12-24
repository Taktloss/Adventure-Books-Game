shader_type spatial;
render_mode specular_schlick_ggx;
// Comicwuerfel: verwittertes Eisen mit roten Emailzahlen und gruen glimmenden Rissen; die 20 ist ein Totenkopf.
// depth_tex: R = Hoehe, G = gruenes Leuchten, B = Email. Regler wie in die.gdshader.
uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D depth_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform bool edge = false;
uniform vec3 glow_color : source_color = vec3(0.35, 1.0, 0.30);
uniform vec3 glow_dir = vec3(0.0, 1.0, 0.0);
uniform float glow = 0.0;
uniform float settle = 0.0;
varying vec3 o;
varying vec3 on;

void vertex() {
	o = VERTEX;
	on = NORMAL;
}

void fragment() {
	float grain = 0.5 * (texture(noise_tex, o.xy * 5.0 + o.z * 2.1).r + texture(noise_tex, o.zy * 6.0 + o.x * 1.7).r);
	float top = smoothstep(0.97, 0.99, dot(normalize(on), glow_dir));
	if (edge) {
		ALBEDO = mix(vec3(0.20, 0.185, 0.17), vec3(0.62, 0.60, 0.57), smoothstep(0.35, 0.65, grain));
		METALLIC = 0.85;
		ROUGHNESS = mix(0.55, 0.32, grain);
	} else {
		vec3 c = texture(color_tex, UV).rgb;
		vec3 d = texture(depth_tex, UV).rgb;
		float dim = mix(1.0, mix(0.55, 1.15, top), settle);
		ALBEDO = clamp(pow(c, vec3(0.85)) * 2.1 * dim, 0.0, 1.0);
		ALBEDO *= 1.0 - 0.85 * min(glow, 1.0) * top * d.b;
		METALLIC = mix(0.35, 0.0, d.b);
		ROUGHNESS = mix(0.50, 0.40, d.b) - 0.10 * (grain - 0.5);
		CLEARCOAT = 0.2 * d.b;
		CLEARCOAT_ROUGHNESS = 0.3;
		EMISSION = vec3(0.08, 1.0, 0.22) * d.g * (0.9 + 2.2 * glow * top) + glow_color * d.b * glow * top * 0.9 + c * 0.32 * dim;
		float hx = texture(depth_tex, UV + dFdx(UV)).r - d.r;
		float hy = texture(depth_tex, UV + dFdy(UV)).r - d.r;
		vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
		vec3 r1 = cross(py, NORMAL), r2 = cross(NORMAL, px);
		float det = dot(px, r1);
		vec3 g = sign(det) * (hx * r1 + hy * r2) * 0.0035 * (1.0 - 0.9 * d.b);
		NORMAL = normalize(abs(det) * NORMAL - g);
	}
}
