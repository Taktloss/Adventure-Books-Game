shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Stroemung ueber dem Tisch, ein Schritt je Bild. rg = Geschwindigkeit, ba = wie weit der
// Nebel, der jetzt hier haengt, gewandert ist (daraus liest table_fog Lage und Dichte).
const int MOVERS = 12;
uniform sampler2D last : filter_linear, repeat_disable;
uniform vec2 area;             // Groesse der Flaeche in Metern
uniform float dt;
uniform int count;
uniform vec4 spots[MOVERS];    // x, z, Radius, Druck nach aussen
uniform vec2 pushes[MOVERS];   // Geschwindigkeit des bewegten Dings

void fragment() {
	vec2 at = UV * area;
	vec2 cell = 1.0 / vec2(textureSize(last, 0));
	vec2 v = texture(last, UV).rg;
	vec4 s = texture(last, UV - v * dt / area);
	// Wirbel erhalten: quer zum Anstieg der Drehung nachschieben
	vec2 l = texture(last, UV - vec2(cell.x, 0.0)).rg;
	vec2 r = texture(last, UV + vec2(cell.x, 0.0)).rg;
	vec2 u = texture(last, UV - vec2(0.0, cell.y)).rg;
	vec2 d = texture(last, UV + vec2(0.0, cell.y)).rg;
	float curl = (r.y - l.y - d.x + u.x) * 0.5;
	v = mix(s.rg, (l + r + u + d) * 0.25, min(dt * 1.5, 0.2));
	v += vec2(-v.y, v.x) * clamp(curl * 6.0, -3.0, 3.0) * dt;
	v *= exp(-dt * 0.9);
	for (int i = 0; i < count; i++) {
		vec2 to = at - spots[i].xy;
		float g = exp(-dot(to, to) / (spots[i].z * spots[i].z));
		v += (pushes[i] - v) * g * min(length(pushes[i]) * dt * 7.0, 0.6);
		v += to / spots[i].z * g * spots[i].w * dt;
	}
	v *= min(1.0, 3.0 / max(length(v), 0.001));
	vec2 moved = (s.ba + v * dt) * exp(-dt * 0.38);
	moved *= min(1.0, 0.75 / max(length(moved), 0.001));
	vec2 rim = smoothstep(vec2(0.0), vec2(0.06), UV) * smoothstep(vec2(1.0), vec2(0.94), UV);
	COLOR = vec4(v, moved) * rim.x * rim.y;
}
