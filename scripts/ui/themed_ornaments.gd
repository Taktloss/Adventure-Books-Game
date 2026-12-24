class_name ThemedOrnaments
extends RefCounted
## Buchschmuck der beiden Horrorbücher, aufgerufen über Ornaments mit dem Emblem des Buches:
## "deep" mit Fangarmen und Augen, "flesh" mit Nähten, Ketten und einem schreienden Gesicht.

const STYLES: Array[String] = ["deep", "flesh"]


# --- Rahmen ---------------------------------------------------------------------------------------

static func frame(canvas: CanvasItem, rect: Rect2, color: Color, gap: float, style: String) -> void:
	if style == "deep":
		for inset: float in [0.0, 9.0]:
			_frame_lines(canvas, rect.grow(-inset), Vector2(160.0, 208.0), gap, func(a: Vector2, b: Vector2) -> void:
				canvas.draw_line(a, b, color, 3.0 if inset == 0.0 else 1.5, true))
	else:
		_frame_lines(canvas, rect.grow(-4.0), Vector2(196.0, 226.0), gap, func(a: Vector2, b: Vector2) -> void:
			seam(canvas, a, b, color, 9.0, 31.0))
	corners(canvas, rect, 46.0, color, style)


static func _frame_lines(_canvas: CanvasItem, rect: Rect2, corner: Vector2, gap: float, line: Callable) -> void:
	var a: Vector2 = rect.position
	var b: Vector2 = rect.end
	var middle: float = rect.get_center().x
	line.call(Vector2(a.x + corner.x, a.y), Vector2(b.x - corner.x, a.y))
	line.call(Vector2(a.x, a.y + corner.y), Vector2(a.x, b.y - corner.y))
	line.call(Vector2(b.x, a.y + corner.y), Vector2(b.x, b.y - corner.y))
	line.call(Vector2(a.x + corner.x, b.y), Vector2(middle - gap, b.y))
	line.call(Vector2(middle + gap, b.y), Vector2(b.x - corner.x, b.y))


## size 46 gehört zum Rahmen der linken Seite; die rechte Seite hat nur kleinere Ecken.
static func corners(canvas: CanvasItem, rect: Rect2, size: float, color: Color, style: String) -> void:
	var full: bool = size > 42.0
	for x: float in [0.0, 1.0]:
		for y: float in [0.0, 1.0]:
			var inward: Vector2 = Vector2(1.0 - 2.0 * x, 1.0 - 2.0 * y)
			var at: Vector2 = rect.position + rect.size * Vector2(x, y) + inward * 5.0
			var turn: float = inward.x * inward.y
			var across: Vector2 = Vector2(inward.x, 0.0)
			var down: Vector2 = Vector2(0.0, inward.y)
			if style == "deep":
				var reach: float = 1.0 if full else 0.52
				var thick: float = 10.5 if full else 7.0
				var eye_size: float = 15.0 if full else 10.0
				tentacle(canvas, at + across * eye_size, across, 206.0 * reach, thick, turn, color)
				tentacle(canvas, at + down * eye_size, down, 280.0 * reach, thick, -turn if full else turn, color)
				eye(canvas, at, eye_size, color)
			else:
				var links: int = 5 if full else 2
				var link: float = 13.5 if full else 10.0
				chain(canvas, at + across * link * 0.9, across, links, link, color)
				chain(canvas, at + down * link * 0.9, down, links + (1 if full else 0), link, color)
				nail(canvas, at, link * 0.86, color)


# --- Schriftband ----------------------------------------------------------------------------------

static func banner(canvas: CanvasItem, rect: Rect2, color: Color, style: String, room: float) -> void:
	var middle: float = rect.get_center().y
	var center: float = rect.get_center().x
	if style == "deep":
		for inset: float in [0.0, 7.0]:
			Ornaments.notched_box(canvas, rect.grow(-inset), color, 3.0 if inset == 0.0 else 1.5)
		for side: float in [-1.0, 1.0]:
			var edge: float = rect.end.x if side > 0.0 else rect.position.x
			for up: float in [-1.0, 1.0]:
				tentacle(canvas, Vector2(edge + side * 2.0, middle + up * 9.0), Vector2(side, up * 0.25), clampf(room * 1.05, 48.0, 104.0), 7.0, side * up, color, 0.0)
				tentacle(canvas, Vector2(center + side * 17.0, middle + up * (rect.size.y / 2.0 + 7.0)),
					Vector2(side, 0.0), 128.0, 4.6, side * up, color, 2.0)
		for up: float in [-1.0, 1.0]:
			eye(canvas, Vector2(center, middle + up * (rect.size.y / 2.0 + 5.0)), 11.0, color)
	else:
		# Ein aufgenähter Flicken, mit Ketten am Rahmen festgemacht.
		Ornaments.notched_box(canvas, rect.grow(-3.0), color, 2.6)
		for up: float in [-1.0, 1.0]:
			var y: float = middle + up * (rect.size.y / 2.0 - 3.0)
			stitches(canvas, Vector2(rect.position.x + 26.0, y), Vector2(rect.end.x - 26.0, y), color, 8.0, 29.0)
		for side: float in [-1.0, 1.0]:
			var edge: float = rect.end.x if side > 0.0 else rect.position.x
			var links: int = 2 if room > 84.0 else 1
			chain(canvas, Vector2(edge + side * 4.0, middle), Vector2(side, 0.0), links, 11.0, color)
			nail(canvas, Vector2(edge + side * (13.0 + links * 26.0), middle), 8.5, color)


static func divider(canvas: CanvasItem, center: Vector2, width: float, color: Color, style: String) -> void:
	if style == "deep":
		for side: float in [-1.0, 1.0]:
			canvas.draw_line(center + Vector2(side * 128.0, 0), center + Vector2(side * width / 2.0, 0), color, 2.0, true)
			tentacle(canvas, center + Vector2(side * 14.0, 0.0), Vector2(side, 0.0), 158.0, 5.6, -side, color, 4.0)
			Ornaments.diamond(canvas, center + Vector2(side * width / 2.0, 0), 4.0, color, true)
		eye(canvas, center, 13.0, color)
	else:
		for side: float in [-1.0, 1.0]:
			seam(canvas, center + Vector2(side * 30.0, 0), center + Vector2(side * width / 2.0, 0), color, 7.0, 26.0)
		face(canvas, center, 19.0, color)


## Von den kleinen Ecken der rechten Seite belegte Flächen, für die Randnotizen.
static func corner_rects(rect: Rect2, style: String) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var reach: Vector2 = Vector2(104.0, 134.0) if style == "deep" else Vector2(74.0, 74.0)
	for x: float in [0.0, 1.0]:
		for y: float in [0.0, 1.0]:
			var at: Vector2 = rect.position + rect.size * Vector2(x, y)
			var inward: Vector2 = Vector2(1.0 - 2.0 * x, 1.0 - 2.0 * y)
			out.append(Rect2(at, Vector2(inward.x * reach.x, 0.0)).abs().grow(28.0))
			out.append(Rect2(at, Vector2(0.0, inward.y * reach.y)).abs().grow(28.0))
	return out


# --- Einzelteile ----------------------------------------------------------------------------------

## Fangarm als Umrisszeichnung: windet sich um die Richtung along und rollt die Spitze ein.
static func tentacle(canvas: CanvasItem, from: Vector2, along: Vector2, length: float, half: float, side: float,
		color: Color, sway: float = 7.0) -> void:
	const STEPS: int = 72
	var heading: float = along.angle()
	var spine: PackedVector2Array = [from]
	var angles: PackedFloat32Array = [heading]
	var step: float = length / STEPS
	for index: int in STEPS:
		var t: float = (index + 1.0) / STEPS
		var wave: float = sway * TAU * 1.5 / length * cos(t * TAU * 1.5) * (1.0 - smoothstep(0.5, 0.75, t))
		var angle: float = heading + side * (wave + TAU * 1.22 * pow(maxf(t - 0.42, 0.0) / 0.58, 1.9))
		spine.append(spine[-1] + Vector2.from_angle(angle) * step)
		angles.append(angle)
	var inner: PackedVector2Array = []
	var outer: PackedVector2Array = []
	var next_cup: float = half * 1.3
	for index: int in spine.size():
		var t: float = index / float(STEPS)
		var width: float = half * (0.10 + 0.90 * pow(1.0 - t, 0.8))
		var across: Vector2 = Vector2.from_angle(angles[index] + side * PI / 2.0)
		inner.append(spine[index] + across * width)
		outer.append(spine[index] - across * width)
		if index * step >= next_cup and width > 1.7:
			var cup: float = width * 0.40
			canvas.draw_arc(spine[index] + across * width * 0.48, cup, 0.0, TAU, 14, color, maxf(1.1, width * 0.16), true)
			next_cup = index * step + maxf(cup * 2.5, 4.0)
		if index % 3 == 1 and width > 2.4:
			canvas.draw_line(outer[-1], outer[-1] + across * width * 0.55, color, 1.2, true)
	outer.reverse()
	inner.append_array(outer)
	canvas.draw_polyline(inner, color, 2.3, true)


static func eye(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	canvas.draw_arc(center, radius, 0.0, TAU, 32, color, 2.4, true)
	canvas.draw_arc(center, radius * 0.66, 0.0, TAU, 28, color, 1.4, true)
	for index: int in 12:
		var ray: Vector2 = Vector2.from_angle(TAU * index / 12.0)
		canvas.draw_line(center + ray * radius * 0.40, center + ray * radius * 0.62, color, 1.0, true)
	var slit: PackedVector2Array = []
	for index: int in 16:
		var angle: float = TAU * index / 16.0
		slit.append(center + Vector2(cos(angle) * radius * 0.20, sin(angle) * radius * 0.56))
	canvas.draw_colored_polygon(slit, color)


## Naht: durchgehender Schnitt mit schrägen Stichen.
static func seam(canvas: CanvasItem, from: Vector2, to: Vector2, color: Color, reach: float, spacing: float) -> void:
	canvas.draw_line(from, to, color, 1.8, true)
	stitches(canvas, from, to, color, reach, spacing)


static func stitches(canvas: CanvasItem, from: Vector2, to: Vector2, color: Color, reach: float, spacing: float) -> void:
	var length: float = from.distance_to(to)
	var count: int = maxi(1, roundi(length / spacing))
	var along: Vector2 = (to - from) / length
	for index: int in count:
		# Von Hand genäht: jeder Stich sitzt etwas anders, aber immer gleich an derselben Stelle.
		var chance: float = fposmod(sin(index * 12.9898 + from.x * 0.37 + from.y * 0.71) * 43758.5453, 1.0)
		var at: Vector2 = from + along * length * (index + 0.5) / count
		var across: Vector2 = along.orthogonal().rotated(lerpf(-0.42, 0.42, chance)) * reach * lerpf(0.85, 1.15, fposmod(chance * 7.0, 1.0))
		canvas.draw_line(at - across, at + across, color, 2.6, true)
		canvas.draw_circle(at - across, 2.5, color, true, -1.0, true)
		canvas.draw_circle(at + across, 2.5, color, true, -1.0, true)


## Kettenglieder abwechselnd flach und hochkant; link ist die halbe Länge eines Glieds.
static func chain(canvas: CanvasItem, from: Vector2, along: Vector2, links: int, link: float, color: Color) -> void:
	var angle: float = along.angle()
	for index: int in links * 2:
		var at: Vector2 = from + along * link * (0.9 + index * 1.22)
		if index % 2 == 1:
			canvas.draw_line(at - along * link * 0.72, at + along * link * 0.72, color, link * 0.36, true)
			continue
		var ring: PackedVector2Array = []
		for step: int in 25:
			var turn: float = TAU * step / 24.0
			ring.append(at + Vector2(cos(turn) * link * 0.94, sin(turn) * link * 0.56).rotated(angle))
		canvas.draw_polyline(ring, color, link * 0.24, true)


static func nail(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	canvas.draw_arc(center, radius, 0.0, TAU, 28, color, 2.6, true)
	canvas.draw_circle(center, radius * 0.62, color, true, -1.0, true)


static func face(canvas: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	var outline: PackedVector2Array = []
	for step: int in 33:
		var turn: float = TAU * step / 32.0
		outline.append(center + Vector2(cos(turn) * (0.72 - 0.13 * sin(turn)), sin(turn)) * size)
	canvas.draw_polyline(outline, color, 2.2, true)
	for part: Array in [[Vector2(-0.30, -0.24), Vector2(0.19, 0.17)], [Vector2(0.30, -0.24), Vector2(0.19, 0.17)],
			[Vector2(0.0, 0.44), Vector2(0.23, 0.33)]]:
		var hole: PackedVector2Array = []
		for step: int in 16:
			var turn: float = TAU * step / 16.0
			hole.append(center + (part[0] + Vector2(cos(turn), sin(turn)) * part[1]) * size)
		canvas.draw_colored_polygon(hole, color)
