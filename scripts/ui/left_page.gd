class_name LeftPage
extends Control
## Linke Buchseite: Zierrahmen, Schriftband mit Titel, Illustration und Heldenbogen.

const LEFT: float = PageStyle.OUTER
const RIGHT: float = LEFT + PageStyle.WIDTH
const CENTER: float = LEFT + PageStyle.WIDTH / 2.0
const FRAME: Rect2 = Rect2(LEFT - 38.0, 48.0, PageStyle.WIDTH + 76.0, 1340.0)
const BANNER_TOP: float = 92.0
const TITLE_WIDTH: float = 650.0
const TITLE_HEIGHT: float = 96.0
const PICTURE_WIDTH: float = 852.0
## 16:9-Bilder sind flacher und dürfen dafür breiter sein.
const WIDE_PICTURE_WIDTH: float = 866.0
const SHEET_BOTTOM: float = 1346.0
const MAX_PIPS: int = 20
const ITEM_SIZE: int = 46
## Höhe des Heldenbogens ohne Gepäckzeilen und Zusatzabstände.
const SHEET_CORE: float = 322.0
## Zusätzliche Zeile für den Verstand.
const SANITY_HEIGHT: float = 52.0

var _state: GameState
var _title: Dictionary = {}
var picture: PagePicture = PagePicture.new()


func _init() -> void:
	add_child(picture)


func setup(state: GameState) -> void:
	_state = state.snapshot()
	_title = title_layout(state.page()["title"])
	picture.setup(state.page()["illustration"])
	var region: Rect2 = picture.region()
	var wide: bool = region.size.y < PagePicture.FIELD.y
	var width: float = WIDE_PICTURE_WIDTH if wide else PICTURE_WIDTH
	picture.size = Vector2(width, width * region.size.y / region.size.x)
	picture.position = Vector2(CENTER - width / 2.0, _banner_rect().end.y + (32.0 if wide else 24.0))
	queue_redraw()


func is_animated() -> bool:
	return picture.is_playing()


## Titel ein- oder zweizeilig, so groß wie im Schriftband möglich: {lines, font_size, size}.
static func title_layout(title: String) -> Dictionary:
	for font_size: int in range(68, 47, -2):
		var box: Vector2 = PageStyle.title_size(title, PageStyle.TITLE, font_size)
		if box.x <= TITLE_WIDTH and box.y <= TITLE_HEIGHT:
			return {"lines": [title], "font_size": font_size, "size": box}
	var words: PackedStringArray = title.split(" ", false)
	for font_size: int in range(44, 5, -1):
		for cut: int in range(1, words.size() + 1):
			var lines: Array = [" ".join(words.slice(0, cut))]
			if cut < words.size():
				lines.append(" ".join(words.slice(cut)))
			var box: Vector2 = Vector2.ZERO
			for line: String in lines:
				var line_size: Vector2 = PageStyle.title_size(line, PageStyle.TITLE, font_size)
				box = Vector2(maxf(box.x, line_size.x), box.y + line_size.y)
			if box.x <= TITLE_WIDTH and box.y <= TITLE_HEIGHT:
				return {"lines": lines, "font_size": font_size, "size": box}
	return {"lines": [], "font_size": 44, "size": Vector2.ZERO}


func _draw() -> void:
	if _state == null:
		return
	Ornaments.frame(self, FRAME, PageStyle.INK, 70.0, _state.story.emblem)
	_draw_title()
	if not picture.has_picture():
		Ornaments.divider(self, picture.get_rect().get_center(), 420, PageStyle.FADED, _state.story.emblem)
	_draw_sheet(picture.get_rect().end.y + 6.0)
	PageStyle.draw_page_number(self, _state.story.page_number(_state.page_id), CENTER)


func _banner_rect() -> Rect2:
	var inner: Vector2 = _title["size"]
	var box: Vector2 = Vector2(maxf(inner.x, 300.0) + 68.0, maxf(inner.y, 58.0) + 14.0)
	return Rect2(Vector2(CENTER - box.x / 2.0, BANNER_TOP), box)


func _draw_title() -> void:
	var inner: Vector2 = _title["size"]
	var box: Rect2 = _banner_rect()
	Ornaments.banner(self, box, PageStyle.INK, _state.story.emblem, box.position.x - FRAME.position.x)
	var y: float = box.get_center().y - inner.y / 2.0
	for line: String in _title["lines"]:
		PageStyle.draw_title(self, line, PageStyle.TITLE, _title["font_size"], Vector2(CENTER, y), PageStyle.INK, 0.5)
		y += inner.y / _title["lines"].size()


func _draw_sheet(top: float) -> void:
	var bottom: float = SHEET_BOTTOM
	var note: String = " · ".join(PackedStringArray(_state.changes))
	if not note.is_empty():
		var changes: TextParagraph = _fit(note, 38, 84.0)
		bottom -= changes.get_size().y
		changes.draw(get_canvas_item(), Vector2(LEFT, bottom), PageStyle.INK)
		bottom -= 8.0
	# Übrige Höhe gleichmäßig auf die Abstände verteilen, damit unten kein Loch bleibt.
	var rows: int = ceili(_state.items.size() / 2.0)
	var core: float = SHEET_CORE + (SANITY_HEIGHT if _state.story.max_sanity > 0 else 0.0)
	var air: float = clampf((bottom - top - core - maxi(rows, 1) * ITEM_SIZE * 1.25) / 4.0, 0.0, 46.0)
	var y: float = top + air * 0.5
	var life: String = "%d / %d LP" % [_state.hp, _state.max_hp]
	var who: String = _state.story.hero_name if _state.hero_name == "" else "%s, %s" % [_state.hero_name, _state.story.hero_name]
	var room: float = PageStyle.WIDTH - PageStyle.STRONG.get_string_size(life, HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x - 30.0
	var who_size: int = 60
	while who_size > 24 and PageStyle.title_size(who, PageStyle.TITLE_BOLD, who_size).x > room:
		who_size -= 2
	PageStyle.draw_title(self, who, PageStyle.TITLE_BOLD, who_size, Vector2(LEFT, y + (60 - who_size) * 0.8), PageStyle.INK, 0.0)
	_text(life, PageStyle.STRONG, 50, Vector2(RIGHT, y + 8.0), PageStyle.RUBRIC, 1.0)
	y += 82.0 + air * 0.5
	_draw_pips(Rect2(LEFT, y, PageStyle.WIDTH, 28.0), _state.hp, _state.max_hp, PageStyle.RUBRIC)
	if _state.story.max_sanity > 0:
		_draw_sanity(y + 34.0)
		y += SANITY_HEIGHT
	y = _draw_attributes(y + 36.0 + air) + air
	Ornaments.divider(self, Vector2(CENTER, y + 10.0), 640, PageStyle.INK, _state.story.emblem)
	PageStyle.draw_title(self, "Gepäck", PageStyle.TITLE, 50, Vector2(CENTER, y + 20.0), PageStyle.INK, 0.5)
	_draw_items(y + 88.0 + air * 0.4, bottom)


## Beschriftung, Rauten und Wert in einer Zeile, damit auch bei vollem Gepäck Platz bleibt.
func _draw_sanity(y: float) -> void:
	var color: Color = _state.story.sanity_color
	var value: String = "%d / %d" % [_state.sanity, _state.story.max_sanity]
	_text(_state.story.sanity_name, PageStyle.STRONG, 40, Vector2(LEFT, y), color)
	_text(value, PageStyle.STRONG, 40, Vector2(RIGHT, y), color, 1.0)
	var from: float = LEFT + PageStyle.STRONG.get_string_size(_state.story.sanity_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x + 16.0
	var to: float = RIGHT - PageStyle.STRONG.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x - 16.0
	_draw_pips(Rect2(from, y + 12.0, maxf(to - from, 60.0), 28.0), _state.sanity, _state.story.max_sanity, color)


func _draw_pips(area: Rect2, value: int, maximum: int, color: Color) -> void:
	if maximum > MAX_PIPS:
		draw_rect(area, PageStyle.INK, false, 2.0)
		draw_rect(Rect2(area.position, Vector2(area.size.x * value / maximum, area.size.y)).grow(-4), color)
		return
	var step: float = area.size.x / maximum
	for index: int in maximum:
		var center: Vector2 = area.position + Vector2(step * (index + 0.5), area.size.y / 2.0)
		Ornaments.diamond(self, center, minf(15.0, step * 0.45), color, index < value)


func _draw_attributes(y: float) -> float:
	var keys: Array = _state.attributes.keys()
	if keys.is_empty():
		return y
	var column: float = PageStyle.WIDTH / keys.size()
	for index: int in keys.size():
		var center: float = LEFT + column * (index + 0.5)
		_text(GameState.signed(_state.attributes[keys[index]]), PageStyle.STRONG, 54, Vector2(center, y), PageStyle.INK, 0.5)
		var label: String = GameState.attribute_name(keys[index])
		_text(label, PageStyle.SMALL, mini(40, int(370.0 / keys.size())), Vector2(center, y + 62.0), PageStyle.INK, 0.5)
		if index > 0:
			var x: float = LEFT + column * index
			draw_line(Vector2(x, y + 14.0), Vector2(x, y + 102.0), PageStyle.FADED, 1.5)
	return y + 116.0


## Gepäck zweispaltig mit Rauten als Aufzählungszeichen; viele oder lange Einträge werden kleiner.
func _draw_items(top: float, bottom: float) -> void:
	var items: Array[String] = _state.items
	if items.is_empty():
		_text("Dein Gepäck ist leer", PageStyle.SMALL, 42, Vector2(CENTER, top + 8.0), PageStyle.INK, 0.5)
		return
	var columns: int = 1 if items.size() == 1 else 2
	var rows: int = ceili(items.size() / float(columns))
	var column: float = PageStyle.WIDTH / columns
	var size_px: int = ITEM_SIZE
	while size_px > 14 and (rows * size_px * 1.25 > bottom - top or _widest(items, size_px) > column - 60.0):
		size_px -= 2
	for index: int in items.size():
		var line: TextLine = TextLine.new()
		line.add_string(items[index], PageStyle.BODY, size_px, "de")
		line.width = column - 50.0
		@warning_ignore("integer_division")
		var at: Vector2 = Vector2(LEFT + column * (index % columns) + 44.0, top + (index / columns) * size_px * 1.25)
		if columns == 1:
			at.x = CENTER - line.get_size().x / 2.0
		Ornaments.diamond(self, at + Vector2(-22.0, line.get_size().y * 0.54), size_px * 0.16, PageStyle.INK, true)
		line.draw(get_canvas_item(), at, PageStyle.INK)


static func _widest(texts: Array[String], size_px: int) -> float:
	var out: float = 0.0
	for text: String in texts:
		out = maxf(out, PageStyle.BODY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x)
	return out


func _text(text: String, font: Font, size_px: int, at: Vector2, color: Color, anchor: float = 0.0) -> void:
	var line: TextLine = TextLine.new()
	line.add_string(text, font, size_px, "de")
	line.draw(get_canvas_item(), at - Vector2(line.get_size().x * anchor, 0), color)


## Größte kursive Schrift bis max_size, mit der der Text in die Höhe passt.
func _fit(text: String, max_size: int, height: float) -> TextParagraph:
	var out: TextParagraph
	for size_px: int in range(max_size, 11, -2):
		out = PageStyle.paragraph(text, PageStyle.SMALL, size_px, PageStyle.WIDTH, HORIZONTAL_ALIGNMENT_CENTER)
		if out.get_size().y <= height:
			break
	return out
