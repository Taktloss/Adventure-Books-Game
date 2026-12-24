class_name BookImages
extends RefCounted
## Bilder aus Nutzerdateien: gefahrlos lesen, entzerren, zuschneiden, in Tinte umsetzen.
## Gelesen wird nur über Image.load_*_from_buffer und erst, nachdem der Dateikopf vernünftige Maße nennt.

const COVER_SIZE: Vector2i = Vector2i(1408, 1980)
const PICTURE_SIZE: Vector2i = Vector2i(880, 620)
const MAX_FILE_BYTES: int = 40 * 1024 * 1024
const MAX_SIDE: int = 12000
const MAX_PIXELS: int = 60 * 1000 * 1000
## Längste Seite, mit der weitergearbeitet wird.
const WORK_SIDE: int = 3000
## Deckel auf Bildern im Format 3:4 (Buch auf dem Tisch), als Anteil des Bildes: oben links, dann im Uhrzeigersinn.
const PHOTO_CORNERS: Array[Vector2] = [Vector2(0.186, 0.169), Vector2(0.836, 0.1675), Vector2(0.849, 0.8315), Vector2(0.183, 0.833)]
const INK: Color = Color8(38, 24, 14)


## {image, error}: ein Bild, das der Mensch selbst ausgesucht hat (PNG, JPEG oder WebP).
static func read_file(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _failed("Das Bild lässt sich nicht öffnen.")
	if file.get_length() > MAX_FILE_BYTES:
		return _failed("Das Bild ist zu groß (höchstens %d MB)." % (MAX_FILE_BYTES >> 20))
	var out: Dictionary = decode(file.get_buffer(file.get_length()), MAX_SIDE, MAX_PIXELS)
	if out["error"] == "":
		var image: Image = out["image"]
		var longest: int = maxi(image.get_width(), image.get_height())
		if longest > WORK_SIDE:
			var scale: float = WORK_SIDE / float(longest)
			image.resize(maxi(roundi(image.get_width() * scale), 2), maxi(roundi(image.get_height() * scale), 2), Image.INTERPOLATE_LANCZOS)
	return out


## Prüft erst die Maße im Dateikopf und packt dann aus. png_only gilt für Dateien aus Paketen.
static func decode(bytes: PackedByteArray, max_side: int, max_pixels: int, png_only: bool = false) -> Dictionary:
	var info: Dictionary = probe(bytes)
	if info.is_empty() or (png_only and info["type"] != "png"):
		return _failed("Die Datei ist kein lesbares %s." % ("PNG-Bild" if png_only else "Bild (PNG, JPEG oder WebP)"))
	var size: Vector2i = info["size"]
	if size.x < 8 or size.y < 8:
		return _failed("Das Bild ist zu klein.")
	if size.x > max_side or size.y > max_side or size.x * size.y > max_pixels:
		return _failed("Das Bild hat zu viele Bildpunkte (%d × %d)." % [size.x, size.y])
	var image: Image = Image.new()
	var result: Error = ERR_INVALID_DATA
	match info["type"]:
		"png": result = image.load_png_from_buffer(bytes)
		"jpeg": result = image.load_jpg_from_buffer(bytes)
		"webp": result = image.load_webp_from_buffer(bytes)
	if result != OK or image.is_empty() or image.get_size() != size:
		return _failed("Das Bild ist beschädigt.")
	image.convert(Image.FORMAT_RGBA8)
	return {"image": image, "error": ""}


## {type, size} aus dem Dateikopf; leer, wenn es kein bekanntes Bild ist.
static func probe(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 30:
		return {}
	if bytes.slice(0, 8) == PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]) and bytes.slice(12, 16) == "IHDR".to_ascii_buffer():
		return {"type": "png", "size": Vector2i(_big(bytes, 16, 4), _big(bytes, 20, 4))}
	if bytes[0] == 0xFF and bytes[1] == 0xD8:
		return _probe_jpeg(bytes)
	if bytes.slice(0, 4) == "RIFF".to_ascii_buffer() and bytes.slice(8, 12) == "WEBP".to_ascii_buffer():
		return _probe_webp(bytes)
	return {}


static func _probe_jpeg(bytes: PackedByteArray) -> Dictionary:
	var at: int = 2
	while at + 9 < bytes.size():
		if bytes[at] != 0xFF:
			return {}
		var marker: int = bytes[at + 1]
		if marker == 0xFF:
			at += 1
		elif marker >= 0xC0 and marker <= 0xCF and not marker in [0xC4, 0xC8, 0xCC]:
			return {"type": "jpeg", "size": Vector2i(_big(bytes, at + 7, 2), _big(bytes, at + 5, 2))}
		elif marker == 0x01 or (marker >= 0xD0 and marker <= 0xD8):
			at += 2
		else:
			at += 2 + maxi(_big(bytes, at + 2, 2), 2)
	return {}


static func _probe_webp(bytes: PackedByteArray) -> Dictionary:
	var size: Vector2i = Vector2i.ZERO
	match bytes.slice(12, 16).get_string_from_ascii():
		"VP8X":
			size = Vector2i(1 + (bytes.decode_u32(24) & 0xFFFFFF), 1 + (bytes.decode_u32(26) >> 8))
		"VP8L":
			var packed: int = bytes.decode_u32(21)
			size = Vector2i(1 + (packed & 0x3FFF), 1 + ((packed >> 14) & 0x3FFF))
		"VP8 ":
			size = Vector2i(bytes.decode_u16(26) & 0x3FFF, bytes.decode_u16(28) & 0x3FFF)
		_:
			return {}
	return {"type": "webp", "size": size}


static func _big(bytes: PackedByteArray, at: int, count: int) -> int:
	var out: int = 0
	for index: int in count:
		out = (out << 8) | bytes[at + index]
	return out


static func _failed(message: String) -> Dictionary:
	return {"image": null, "error": message}


#region Cover

## Vorschlag für die vier Ecken in Bildpunkten: bei Bildern wie den Vorlagen der Deckel, sonst mittig.
static func suggest_corners(size: Vector2i) -> Array[Vector2]:
	var area: Vector2 = Vector2(size)
	var out: Array[Vector2] = []
	if absf(area.x / area.y - 0.75) < 0.03:
		for corner: Vector2 in PHOTO_CORNERS:
			out.append(corner * area)
		return out
	var ratio: float = COVER_SIZE.x / float(COVER_SIZE.y)
	# Hat das Bild schon das Format eines Deckels, gilt es ganz.
	var fill: float = 1.0 if absf(area.x / area.y - ratio) < 0.02 else 0.8
	var box: Vector2 = Vector2(area.y * ratio, area.y) if area.x / area.y > ratio else Vector2(area.x, area.x / ratio)
	var rect: Rect2 = Rect2((area - box * fill) / 2.0, box * fill)
	return [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]


## Leer, wenn sich aus den Ecken ein Deckel entzerren lässt, sonst der Grund.
static func corners_problem(corners: Array[Vector2]) -> String:
	var area: float = 0.0
	for index: int in 4:
		var a: Vector2 = corners[index]
		var b: Vector2 = corners[(index + 1) % 4]
		var c: Vector2 = corners[(index + 2) % 4]
		if (b - a).cross(c - b) <= 0.0:
			return "Die Ecken müssen ein Viereck bilden, das sich nicht überkreuzt."
		area += a.cross(b) / 2.0
	return "Die Ecken liegen zu dicht beieinander." if area < 900.0 else ""


## Entzerrt das Viereck (oben links, dann im Uhrzeigersinn, in Bildpunkten) auf size. Erwartet RGBA8.
static func warp(source: Image, corners: Array[Vector2], size: Vector2i) -> Image:
	var width: int = source.get_width()
	var height: int = source.get_height()
	var pixels: PackedByteArray = source.get_data()
	var a: Vector2 = corners[0]
	var b: Vector2 = corners[1]
	var c: Vector2 = corners[2]
	var d: Vector2 = corners[3]
	# Abbildung des Einheitsquadrats auf das Viereck (Heckbert).
	var e: Vector2 = a - b + c - d
	var p: Vector2 = b - c
	var q: Vector2 = d - c
	var base: float = p.cross(q)
	var g: float = e.cross(q) / base
	var h: float = p.cross(e) / base
	var du: Vector2 = b - a + g * b
	var dv: Vector2 = d - a + h * d
	var paint: Callable = func(y: int) -> PackedByteArray:
		var row: PackedByteArray = PackedByteArray()
		row.resize(size.x * 4)
		var v: float = (y + 0.5) / size.y
		for x: int in size.x:
			var u: float = (x + 0.5) / size.x
			var at: Vector2 = (du * u + dv * v + a) / (g * u + h * v + 1.0) - Vector2(0.5, 0.5)
			var left: int = clampi(floori(at.x), 0, width - 2)
			var top: int = clampi(floori(at.y), 0, height - 2)
			var fx: float = clampf(at.x - left, 0.0, 1.0)
			var fy: float = clampf(at.y - top, 0.0, 1.0)
			var from: int = (top * width + left) * 4
			var below: int = from + width * 4
			var to: int = x * 4
			for channel: int in 3:
				var upper: float = pixels[from + channel] * (1.0 - fx) + pixels[from + 4 + channel] * fx
				var lower: float = pixels[below + channel] * (1.0 - fx) + pixels[below + 4 + channel] * fx
				row[to + channel] = int(upper * (1.0 - fy) + lower * fy + 0.5)
			row[to + 3] = 255
		return row
	return _paint(size, paint)


## Mittlere Farbe am Rand: passt für Rücken und Rückdeckel zum neuen Cover.
static func edge_color(cover: Image) -> Color:
	var small: Image = cover.duplicate()
	small.resize(24, 32, Image.INTERPOLATE_BILINEAR)
	var sum: Color = Color(0, 0, 0)
	var count: int = 0
	for y: int in range(8, 24):
		for x: int in [1, 2, 21, 22]:
			sum += small.get_pixel(x, y)
			count += 1
	return Color(sum.r / count, sum.g / count, sum.b / count)


## Relief für den Deckel aus den Helligkeiten des Bildes.
static func cover_normals(cover: Image) -> Image:
	var out: Image = cover.duplicate()
	out.resize(704, 990, Image.INTERPOLATE_BILINEAR)
	out.convert(Image.FORMAT_L8)
	out.convert(Image.FORMAT_RF)
	out.bump_map_to_normal_map(3.0)
	out.generate_mipmaps()
	return out

#endregion


#region Illustrationen

## Größter Ausschnitt im Seitenformat, mittig.
static func suggest_crop(size: Vector2i) -> Rect2:
	var ratio: float = PICTURE_SIZE.x / float(PICTURE_SIZE.y)
	var area: Vector2 = Vector2(size)
	var box: Vector2 = Vector2(area.y * ratio, area.y) if area.x / area.y > ratio else Vector2(area.x, area.x / ratio)
	return Rect2((area - box) / 2.0, box)


## Zuschnitt im Seitenformat: als Holzschnitt (Tinte auf durchsichtigem Grund) oder in den Farben des Bildes.
static func illustration(source: Image, crop: Rect2, woodcut: bool, size: Vector2i = PICTURE_SIZE) -> Image:
	var whole: Rect2i = Rect2i(Vector2i.ZERO, source.get_size())
	var region: Rect2i = Rect2i(crop).intersection(whole)
	var image: Image = source.get_region(region if region.has_area() else whole)
	image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	var pixels: PackedByteArray = image.get_data()
	var grounds: PackedFloat32Array = _paper(image) if woodcut else PackedFloat32Array()
	var fade: float = 16.0 * size.x / PICTURE_SIZE.x
	var dark: float = _light(INK.r8, INK.g8, INK.b8)
	var paint: Callable = func(y: int) -> PackedByteArray:
		var row: PackedByteArray = PackedByteArray()
		row.resize(size.x * 4)
		var v: float = y / float(size.y - 1)
		for x: int in size.x:
			var at: int = (y * size.x + x) * 4
			var to: int = x * 4
			var edge: float = clampf(minf(minf(x, size.x - 1 - x), minf(y, size.y - 1 - y)) / fade, 0.0, 1.0)
			if woodcut:
				var u: float = x / float(size.x - 1)
				var ground: float = lerpf(lerpf(grounds[0], grounds[1], u), lerpf(grounds[2], grounds[3], u), v)
				var ink: float = ((ground - _light(pixels[at], pixels[at + 1], pixels[at + 2])) / (ground - dark) - 0.055) / 0.9
				row[to] = INK.r8
				row[to + 1] = INK.g8
				row[to + 2] = INK.b8
				row[to + 3] = int(clampf(ink, 0.0, 1.0) * edge * pixels[at + 3] + 0.5)
			else:
				row[to] = pixels[at]
				row[to + 1] = pixels[at + 1]
				row[to + 2] = pixels[at + 2]
				row[to + 3] = int(edge * pixels[at + 3] + 0.5)
		return row
	return _paint(size, paint)


## Helligkeit des Papiers in den vier Ecken. Bei Bildern ohne hellen Rand gilt überall die hellste Gegend.
static func _paper(image: Image) -> PackedFloat32Array:
	var small: Image = image.duplicate()
	small.resize(80, 56, Image.INTERPOLATE_BILINEAR)
	var all: Array[float] = []
	var corners: Array[Array] = [[], [], [], []]
	for y: int in 56:
		for x: int in 80:
			var color: Color = small.get_pixel(x, y)
			var light: float = _light(color.r8, color.g8, color.b8)
			all.append(light)
			if (x < 3 or x > 76) and (y < 3 or y > 52):
				corners[(1 if x > 40 else 0) + (2 if y > 28 else 0)].append(light)
	all.sort()
	var bright: float = maxf(all[int(all.size() * 0.93)], 90.0)
	var out: PackedFloat32Array = []
	for corner: Array in corners:
		corner.sort()
		out.append(corner[int(corner.size() * 0.6)])
	for light: float in out:
		if light < bright * 0.8:
			return PackedFloat32Array([bright, bright, bright, bright])
	return out


static func _light(r: int, g: int, b: int) -> float:
	return r * 0.35 + g * 0.45 + b * 0.2

#endregion


## Malt die Zeilen gleichzeitig auf mehreren Kernen.
static func _paint(size: Vector2i, paint: Callable) -> Image:
	var rows: Array = []
	rows.resize(size.y)
	var task: int = WorkerThreadPool.add_group_task(func(y: int) -> void: rows[y] = paint.call(y), size.y)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var data: PackedByteArray = PackedByteArray()
	for row: PackedByteArray in rows:
		data.append_array(row)
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, data)
