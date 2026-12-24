shader_type canvas_item;
// Belebt eine gedruckte Comicseite: gruenes Leuchten, Feuerflackern, Regen, Wetterleuchten, Erschuetterung.
uniform vec4 panels[6];      // x, y, Breite, Hoehe in UV, von hinten nach vorn
uniform vec4 upper[6];       // Ecken links oben und rechts oben
uniform vec4 lower[6];       // Ecken rechts unten und links unten
uniform vec4 effects[6];     // Regen, Blitz, Erschuetterung
uniform int count = 0;
uniform vec4 dry = vec4(0.0); // der Entscheidungskasten
uniform float alive = 0.0;   // 0 = ruhiges Bild
uniform float clock = 0.0;
uniform float flash = 0.0;
uniform float impact = 0.0;
uniform float tone = 1.0;    // abgedunkelt: verlassene Seite, Innenseite des Umschlags

bool inside(vec2 p, vec4 r) { return p.x > r.x && p.y > r.y && p.x < r.x + r.z && p.y < r.y + r.w; }
bool left_of(vec2 p, vec2 a, vec2 b) { return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) >= 0.0; }
bool within(vec2 p, int i) {
	return left_of(p, upper[i].xy, upper[i].zw) && left_of(p, upper[i].zw, lower[i].xy) && left_of(p, lower[i].xy, lower[i].zw) && left_of(p, lower[i].zw, upper[i].xy);
}
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float value(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n = i.x + i.y * 57.0;
	return mix(mix(hash(n), hash(n + 1.0), f.x), mix(hash(n + 57.0), hash(n + 58.0), f.x), f.y);
}

float rain(vec2 p, float scale, float speed) {
	vec2 q = vec2((p.x + p.y * 0.26) * scale, p.y * 5.0);
	float id = floor(q.x);
	float y = fract(q.y * (0.6 + 0.5 * hash(id)) - clock * speed * (0.8 + 0.5 * hash(id + 9.0)) + hash(id + 3.0) * 9.0);
	float x = 1.0 - abs(fract(q.x) - 0.5) * 2.0;
	return step(0.55, hash(id + 5.0)) * x * smoothstep(1.0, 0.97, y) * smoothstep(0.80, 0.97, y);
}

void fragment() {
	int hit = -1;
	if (alive > 0.0 && !inside(UV, dry)) {
		for (int i = 0; i < count; i++) { if (within(UV, i)) { hit = i; } }
	}
	vec4 fx = hit < 0 ? vec4(0.0) : effects[hit];
	vec2 uv = UV;
	if (hit >= 0 && impact > 0.0) { // im Rahmen bleiben
		vec4 r = panels[hit];
		uv += vec2(sin(clock * 71.0), cos(clock * 83.0)) * vec2(0.006, 0.004) * impact * fx.z;
		uv = clamp(uv, r.xy + 0.003, r.xy + r.zw - 0.003);
		if (!within(uv, hit)) { uv = UV; }
	}
	vec3 c = texture(TEXTURE, uv).rgb;
	if (alive > 0.0) {
		float luma = dot(c, vec3(0.30, 0.59, 0.11));
		float green = smoothstep(0.10, 0.38, c.g - max(c.r, c.b * 1.05));
		float wave = value(UV * vec2(7.0, 10.0) + vec2(clock * 0.35, -clock * 0.8));
		c += green * vec3(0.16, 0.24, 0.08) * (wave * 1.5 - 0.35 + 0.6 * impact) * alive;
		float fire = smoothstep(0.42, 0.65, c.r - c.b) * smoothstep(0.28, 0.45, c.g) * smoothstep(0.70, 0.90, c.r) * (1.0 - green);
		c += fire * vec3(0.12, 0.13, 0.05) * (value(vec2(UV.x * 22.0, UV.y * 30.0 + clock * 5.0)) * 2.0 - 0.8) * alive;
		if (fx.x > 0.0) {
			vec2 p = UV * vec2(1.0, 1.5);
			float drops = rain(p, 85.0, 2.6) + 0.6 * rain(p + 0.37, 140.0, 2.1);
			c += vec3(0.42, 0.48, 0.56) * drops * fx.x * alive * smoothstep(0.80, 0.45, luma);
		}
		c += vec3(0.24, 0.28, 0.38) * flash * fx.y * (0.35 + luma) * smoothstep(0.95, 0.70, luma);
	}
	COLOR = vec4(c * tone, 1.0);
}
