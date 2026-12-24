class_name Ornaments
extends RefCounted
## Gezeichneter Buchschmuck im Stil alter Kupferstiche: Ranken, Rahmen, Schriftband.
## style ist das Emblem des Buches; für einige gibt es eigenen Schmuck, siehe ThemedOrnaments.


## Ranke: läuft als Bogen von from nach to und rollt sich dort zur Schnecke ein.
## side = 1 oder -1 bestimmt die Drehrichtung.
static func scroll(canvas: CanvasItem, from: Vector2, to: Vector2, radius: float, side: float, color: Color, width: float) -> void:
	var along: Vector2 = (to - from).normalized()
	var center: Vector2 = to + along.orthogonal() * side * -radius
	var start: float = (to - center).angle()
	var points: PackedVector2Array = []
	var bend: Vector2 = (from + to) / 2.0 + along.orthogonal() * side * from.distance_to(to) * 0.16
	for step: int in 12:
		points.append(from.bezier_interpolate(from.lerp(bend, 0.7), to - along * radius, to, step / 12.0))
	for step: int in 37:
		var t: float = step / 36.0
		points.append(center + Vector2.from_angle(start + side * t * TAU * 1.35) * radius * (1.0 - 0.8 * t))
	canvas.draw_polyline(points, color, width, true)
	canvas.draw_circle(points[-1], width * 1.15, color, true, -1.0, true)


## Lanzettblatt von base nach tip.
static func leaf(canvas: CanvasItem, base: Vector2, tip: Vector2, half_width: float, color: Color) -> void:
	var across: Vector2 = (tip - base).normalized().orthogonal() * half_width
	var points: PackedVector2Array = []
	for step: int in 9:
		var t: float = step / 8.0
		points.append(base.lerp(tip, t) + across * sin(PI * pow(t, 0.75)))
	for step: int in range(7, 0, -1):
		var t: float = step / 8.0
		points.append(base.lerp(tip, t) - across * sin(PI * pow(t, 0.75)))
	canvas.draw_colored_polygon(points, color)


## Doppelter Rahmen mit Rankenecken; gap ist eine Aussparung unten in der Mitte (Seitenzahl).
static func frame(canvas: CanvasItem, rect: Rect2, color: Color, gap: float, style: String = "") -> void:
	if ThemedOrnaments.STYLES.has(style):
		ThemedOrnaments.frame(canvas, rect, color, gap, style)
		return
	for inset: float in [0.0, 9.0]:
		_frame_line(canvas, rect.grow(-inset), 46.0 - inset, color, 3.0 if inset == 0.0 else 1.5, gap)
	corners(canvas, rect, 46.0, color)


static func corners(canvas: CanvasItem, rect: Rect2, size: float, color: Color, style: String = "") -> void:
	if ThemedOrnaments.STYLES.has(style):
		ThemedOrnaments.corners(canvas, rect, size, color, style)
		return
	for x: float in [0.0, 1.0]:
		for y: float in [0.0, 1.0]:
			var inward: Vector2 = Vector2(1.0 - 2.0 * x, 1.0 - 2.0 * y)
			_corner(canvas, rect.position + rect.size * Vector2(x, y), inward, size, color)


static func _frame_line(canvas: CanvasItem, rect: Rect2, corner: float, color: Color, width: float, gap: float) -> void:
	var a: Vector2 = rect.position
	var b: Vector2 = rect.end
	var middle: float = rect.get_center().x
	canvas.draw_line(Vector2(a.x + corner, a.y), Vector2(b.x - corner, a.y), color, width, true)
	canvas.draw_line(Vector2(a.x, a.y + corner), Vector2(a.x, b.y - corner), color, width, true)
	canvas.draw_line(Vector2(b.x, a.y + corner), Vector2(b.x, b.y - corner), color, width, true)
	canvas.draw_line(Vector2(a.x + corner, b.y), Vector2(middle - gap, b.y), color, width, true)
	canvas.draw_line(Vector2(middle + gap, b.y), Vector2(b.x - corner, b.y), color, width, true)


static func _corner(canvas: CanvasItem, at: Vector2, inward: Vector2, size: float, color: Color) -> void:
	var horizontal: Vector2 = Vector2(inward.x, 0)
	var vertical: Vector2 = Vector2(0, inward.y)
	var turn: float = inward.x * inward.y
	scroll(canvas, at + horizontal * size, at + horizontal * size * 0.28, size * 0.19, turn, color, 2.6)
	scroll(canvas, at + vertical * size, at + vertical * size * 0.28, size * 0.19, -turn, color, 2.6)
	leaf(canvas, at + inward * size * 0.34, at + inward * size * 0.92, size * 0.1, color)
	leaf(canvas, at + inward * size * 0.34, at + inward * size * 0.3 + horizontal * size * 0.6, size * 0.07, color)
	leaf(canvas, at + inward * size * 0.34, at + inward * size * 0.3 + vertical * size * 0.6, size * 0.07, color)


## Schriftband: doppelte Kontur mit eingezogenen Ecken, Rankenenden und Mittelkrone.
## room ist der Platz zwischen Schriftband und Rahmen.
static func banner(canvas: CanvasItem, rect: Rect2, color: Color, style: String = "", room: float = 100.0) -> void:
	if ThemedOrnaments.STYLES.has(style):
		ThemedOrnaments.banner(canvas, rect, color, style, room)
		return
	for inset: float in [0.0, 7.0]:
		notched_box(canvas, rect.grow(-inset), color, 3.0 if inset == 0.0 else 1.5)
	var middle: float = rect.get_center().y
	for side: float in [-1.0, 1.0]:
		var edge: float = rect.end.x if side > 0.0 else rect.position.x
		for up: float in [-1.0, 1.0]:
			scroll(canvas, Vector2(edge + side * 5.0, middle + up * 3.0), Vector2(edge + side * 25.0, middle + up * 20.0), 9.0, side * up, color, 2.6)
			scroll(canvas, Vector2(edge - side * 88.0, middle + up * (rect.size.y / 2.0 + 3.0)),
				Vector2(edge - side * 26.0, middle + up * (rect.size.y / 2.0 + 8.0)), 9.0, -side * up, color, 2.6)
		leaf(canvas, Vector2(edge + side * 6.0, middle), Vector2(edge + side * 58.0, middle), 6.0, color)
	var center: float = rect.get_center().x
	for up: float in [-1.0, 1.0]:
		var y: float = middle + up * (rect.size.y / 2.0 + 4.0)
		for side: float in [-1.0, 1.0]:
			scroll(canvas, Vector2(center + side * 82.0, y), Vector2(center + side * 26.0, y + up * 6.0), 8.0, side * up, color, 2.6)
		leaf(canvas, Vector2(center, y - up * 2.0), Vector2(center, y + up * 22.0), 5.5, color)


## Kontur mit eingezogenen runden Ecken.
static func notched_box(canvas: CanvasItem, box: Rect2, color: Color, width: float) -> void:
	var notch: float = 15.0
	var points: PackedVector2Array = []
	for entry: Array in [[box.position, 0.5, 0.0], [Vector2(box.end.x, box.position.y), 1.0, 0.5],
			[box.end, 1.5, 1.0], [Vector2(box.position.x, box.end.y), 2.0, 1.5]]:
		for step: int in 7:
			points.append(entry[0] + Vector2.from_angle(PI * lerpf(entry[1], entry[2], step / 6.0)) * notch)
	points.append(points[0])
	canvas.draw_polyline(points, color, width, true)


## Zierlinie mit Raute und kleinen Ranken.
static func divider(canvas: CanvasItem, center: Vector2, width: float, color: Color, style: String = "") -> void:
	if ThemedOrnaments.STYLES.has(style):
		ThemedOrnaments.divider(canvas, center, width, color, style)
		return
	for side: float in [-1.0, 1.0]:
		canvas.draw_line(center + Vector2(side * 62.0, 0), center + Vector2(side * width / 2.0, 0), color, 2.0, true)
		scroll(canvas, center + Vector2(side * 62.0, 0), center + Vector2(side * 24.0, -1.0), 6.0, -side, color, 2.2)
		diamond(canvas, center + Vector2(side * width / 2.0, 0), 4.0, color, true)
	diamond(canvas, center, 9.0, color, true)


static func diamond(canvas: CanvasItem, center: Vector2, radius: float, color: Color, filled: bool) -> void:
	var points: PackedVector2Array = [center + Vector2(0, -radius), center + Vector2(radius, 0),
		center + Vector2(0, radius), center + Vector2(-radius, 0)]
	if filled:
		canvas.draw_colored_polygon(points, color)
	points.append(points[0])
	canvas.draw_polyline(points, color, 2.0, true)
