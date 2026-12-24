class_name RightPage
extends Control
## Rechte Buchseite: Erzähltext oben, Würfelergebnis und Wahlmöglichkeiten unten, dazu Randnotizen.
## Schriftgrad, Umbruch und Notizen stehen fest, solange die Seite offen ist, auch nach einem Wurf.
## Während reading gilt, verwandeln sich Sätze (Story: shifts); Scheinwahlen zerlaufen über dissolve().

## Das Bild hat sich ohne Zutun von außen geändert und muss neu gerendert werden.
signal changed
signal ink_moved

const LEFT: float = PageStyle.SPINE
const RIGHT: float = LEFT + PageStyle.WIDTH
const CENTER: float = (LEFT + RIGHT) / 2.0
const FRAME: Rect2 = Rect2(LEFT - 56.0, 48.0, PageStyle.WIDTH + 94.0, 1340.0)
const MAX_FONT: int = 48
const MIN_FONT: int = 12
const INITIAL_LINES: int = 4
const OPENING_QUOTES: String = "„“»‚"
const NUMBER_COLUMN: float = 58.0
const ENDING_TITLES: Dictionary = {"victory": "Ende – Sieg", "neutral": "Ende", "death": "Ende – Tod",
	"madness": "Ende – Wahnsinn"}
const RESULT_HEIGHT: float = 300.0
## Lesezeit bis zur ersten Verwandlung, bis zu der nach einem Zeig auf eine Wahl und bis zur nächsten (Sekunden).
const SHIFT_AFTER: Vector2 = Vector2(8.0, 14.0)
const SHIFT_HURRIED: float = 4.0
const SHIFT_PAUSE: float = 5.0
const SHIFT_SECONDS: float = 1.5
const DISSOLVE_SECONDS: float = 1.3
const MIN_HAND_SIZE: int = 40

## Trefferflächen der Möglichkeiten in Seitenpixeln.
var option_rects: Array[Rect2] = []
var text_rect: Rect2
var font_size: int = MAX_FONT
var hovered: int = -1
## Liest gerade jemand? Nur dann läuft die Zeit bis zur nächsten Verwandlung.
var reading: bool = false:
	set(value):
		reading = value
		set_process(true)

var _state: GameState
var _options: Array[Dictionary] = []
## Gesetzte Textteile: {setter: Typesetter, y (relativ zum Textanfang)}.
var _blocks: Array[Dictionary] = []
var _initial: WoodcutInitial = WoodcutInitial.new()
var _letter: String = ""
var _letter_box: float = 0.0
var _quote: String = ""
var _rows: Array[Dictionary] = []
var _header_top: float = 0.0
var _header_height: float = 0.0
## Unterkante, die der Text in jedem Zustand dieser Seite einhalten muss.
var _text_limit: float = 0.0
var _shifts: Array[Dictionary] = []
## Fortschritt (0 bis 1) je Verwandlung (Schlüssel: from) und je zerlaufender Scheinwahl (Schlüssel: Nummer).
var _shift_progress: Dictionary = {}
var _dissolve_progress: Dictionary = {}
var _read_seconds: float = 0.0
var _next_shift: float = 0.0
## Randnotizen {text, size, center, angle, bounds}.
var _notes: Array[Dictionary] = []


func _init() -> void:
	add_child(_initial)
	_initial.hide()


func _ready() -> void:
	set_process(false)


## stays_open: dieselbe Seite in neuem Zustand (nach einem Wurf), Text und Notizen bleiben stehen.
func setup(state: GameState, stays_open: bool = false) -> void:
	var same_page: bool = stays_open and _state != null and _state.page_id == state.page_id
	_state = state.snapshot()
	hovered = -1
	if not same_page:
		_open_page()
	_options = _state.options()
	_layout_options(font_size)
	queue_redraw()


## Setzt die Seite so, wie sie vor einem Wurf aussieht, und hält Platz für das Ergebnis frei.
func _open_page() -> void:
	reading = false
	_read_seconds = 0.0
	_next_shift = lerpf(SHIFT_AFTER.x, SHIFT_AFTER.y, (absi(hash(_state.page_id)) % 100) / 100.0)
	_shift_progress.clear()
	_dissolve_progress.clear()
	_shifts = _state.page_shifts()
	var pending: Dictionary = _state.pending
	_state.pending = {}
	_options = _state.options()
	for size_px: int in range(MAX_FONT, MIN_FONT - 1, -2):
		if _layout(size_px):
			break
		if size_px == MIN_FONT:
			push_warning("Seite %s: Text ist zu lang und wird abgeschnitten" % _state.page_id)
	_place_notes()
	_state.pending = pending


func set_hovered(index: int) -> void:
	if index >= _options.size() or (index >= 0 and not _options[index]["enabled"]):
		index = -1
	if index >= 0:
		_next_shift = minf(_next_shift, maxf(_read_seconds, SHIFT_HURRIED))
	if index != hovered:
		hovered = index
		queue_redraw()


func shows_result() -> bool:
	return not _state.pending.is_empty()


## Bei verstörten Helden gerät der Satz leicht aus der Ruhe.
func is_restless() -> bool:
	return _state.mad


func ending_title() -> String:
	var page: Dictionary = _state.page()
	return page["ending_label"] if page["ending_label"] != "" else ENDING_TITLES.get(page["ending"], "Ende")


## Oberkante von Zierlinie, Ergebnis oder Endebeschriftung.
func header_top() -> float:
	return _header_top


## Text einer Wahl, wie er gerade zu lesen ist.
func option_text(index: int) -> String:
	var row: Dictionary = _rows[index]
	var after: bool = row["after"] != null and _dissolved(index) >= 0.5
	return ((row["after"] if after else row["text"]) as Typesetter).visible_text()


func shown_page_id() -> String:
	return _state.page_id


func option_at(point: Vector2) -> int:
	for index: int in option_rects.size():
		if option_rects[index].has_point(point):
			return index
	return -1


static func result_line(pending: Dictionary) -> String:
	var modifier: int = pending["modifier"]
	return "%d %s %d = %d" % [pending["roll"], "−" if modifier < 0 else "+", absi(modifier), pending["roll"] + modifier]


## Setzt die Seite in einer Schriftgröße; false, wenn der Text nicht über die Wahlen passt.
func _layout(size_px: int) -> bool:
	font_size = size_px
	_layout_options(size_px)
	_blocks.clear()
	_letter = ""
	_quote = ""
	_initial.hide()
	_text_limit = _header_top - 26.0
	if _options.any(func(option: Dictionary) -> bool: return not option["check"].is_empty()):
		_text_limit = minf(_text_limit, PageStyle.BOTTOM - _continue_height(size_px) * (2.0 if _state.gift == "glueck" else 1.0) - RESULT_HEIGHT - 10.0)
	var available: float = _text_limit - PageStyle.TOP
	var height: float = 0.0
	for block: String in _state.page_text().split("\n\n", false):
		var text: String = block.strip_edges()
		if _blocks.is_empty() and split_opening(text)[1] != "":
			height = _add_opening(text, size_px)
		else:
			height = _add_block(Typesetter.new(text, PageStyle.BODY, size_px, PageStyle.WIDTH, 0.0, 0, _shifts), height)
		height += size_px * 0.5
	text_rect = Rect2(LEFT, PageStyle.TOP, PageStyle.WIDTH, minf(height, available))
	return height <= available


## Zerlegt den Textanfang in [Anführungszeichen, Initiale, Rest]; ohne passendes Bild keine Initiale.
static func split_opening(text: String) -> PackedStringArray:
	var quote: String = text.left(1) if not text.is_empty() and OPENING_QUOTES.contains(text[0]) else ""
	var letter: String = text.substr(quote.length(), 1)
	if text.length() < 3 or not WoodcutInitial.exists_for(letter):
		return ["", "", text]
	return [quote, letter, text.substr(quote.length() + 1)]


## Erster Absatz mit Initiale: Die ersten Zeilen laufen schmal daneben, der Rest darunter.
func _add_opening(text: String, size_px: int) -> float:
	var parts: PackedStringArray = split_opening(text)
	_quote = parts[0]
	_letter = parts[1]
	var line_height: float = Typesetter.line_height_for(size_px)
	# Kasten von der Versalhöhe der ersten bis zur Grundlinie der letzten Zeile daneben.
	var cap: float = PageStyle.cap_height(PageStyle.BODY, size_px)
	var box: float = roundf(line_height * (INITIAL_LINES - 1) + cap)
	_letter_box = box
	_initial.setup(_letter, box, _state.story.emblem)
	_initial.position = Vector2(LEFT, PageStyle.TOP + roundf(PageStyle.BODY.get_ascent(size_px) - cap))
	_initial.show()
	var setter: Typesetter = Typesetter.new(parts[2], PageStyle.BODY, size_px, PageStyle.WIDTH,
		box + size_px * 0.4, INITIAL_LINES, _shifts)
	return maxf(_add_block(setter, 0.0), line_height * INITIAL_LINES)


## Der gesetzte Text ohne Trennstriche (zur Prüfung auf Vollständigkeit).
func set_text() -> String:
	var out: String = _quote + _letter
	for index: int in _blocks.size():
		out += (_blocks[index]["setter"] as Typesetter).visible_text() + " "
	return out.strip_edges()


## Fügt einen Absatz an und liefert seine Unterkante.
func _add_block(setter: Typesetter, y: float) -> float:
	if _state.mad:
		setter.unrest = absi(hash(_state.page_id)) % 100000 + _blocks.size() + 1
	_blocks.append({"setter": setter, "y": y})
	return y + setter.height


## Baut die Wahlen von unten nach oben auf.
func _layout_options(size_px: int) -> void:
	_rows.clear()
	option_rects.clear()
	var main_size: int = maxi(size_px - 2, MIN_FONT)
	var small_size: int = maxi(int(size_px * 0.74), MIN_FONT)
	var total: float = 0.0
	for option: Dictionary in _options:
		var target: TextLine = TextLine.new()
		target.add_string(_target_text(option), PageStyle.SMALL, main_size, "de")
		var text_width: float = PageStyle.WIDTH - NUMBER_COLUMN - target.get_size().x - 40.0
		var text: Typesetter = Typesetter.new(option["text"], PageStyle.BODY, main_size, text_width)
		var after: Typesetter = null
		if option["kind"] == "phantom":
			after = Typesetter.new(option["phantom_text"], PageStyle.BODY, main_size, PageStyle.WIDTH - NUMBER_COLUMN)
		var note: TextParagraph = null
		var height: float = text.height if after == null else maxf(text.height, after.height)
		var note_text: String = _note_text(option)
		if not note_text.is_empty():
			note = PageStyle.paragraph(note_text, PageStyle.SMALL, small_size, PageStyle.WIDTH - NUMBER_COLUMN - 20.0)
			height += note.get_size().y
		height = ceilf(height + size_px * 0.6)
		_rows.append({"text": text, "target": target, "note": note, "after": after, "height": height})
		total += height
	var y: float = PageStyle.BOTTOM - total
	for row: Dictionary in _rows:
		option_rects.append(Rect2(LEFT - 12.0, y, PageStyle.WIDTH + 24.0, row["height"]))
		y += row["height"]
	_header_height = 34.0
	if not _state.pending.is_empty():
		_header_height = RESULT_HEIGHT
	elif _options[0]["kind"] == "restart":
		_header_height = 110.0
	_header_top = PageStyle.BOTTOM - total - _header_height


## Höhe der Wahl „Weiter“ unter einem Ergebnis; das Glückskind braucht zwei solche Zeilen.
static func _continue_height(size_px: int) -> float:
	return ceilf(Typesetter.line_height_for(maxi(size_px - 2, MIN_FONT)) + size_px * 0.6)


func _target_text(option: Dictionary) -> String:
	if not option["check"].is_empty():
		return "W20"
	if option["to"] == "":
		return ""
	return "→ Seite %d" % _state.story.page_number(option["to"])


func _note_text(option: Dictionary) -> String:
	var parts: PackedStringArray = []
	var check: Dictionary = option["check"]
	if not check.is_empty():
		parts.append("Probe: %s %s gegen SG %d" % [GameState.attribute_name(check["attribute"]),
			GameState.signed(int(_state.attributes.get(check["attribute"], 0))), check["dc"]])
	if option["reason"] != "":
		parts.append(option["reason"])
	return " · ".join(parts)


func _draw() -> void:
	if _state == null:
		return
	Ornaments.corners(self, FRAME, 40.0, PageStyle.FADED, _state.story.emblem)
	if not _quote.is_empty():  # hängt im Rand vor dem Kästchen, auf der ersten Grundlinie
		var quote: TextLine = TextLine.new()
		quote.add_string(_quote, PageStyle.STRONG, int(font_size * 1.4), "de")
		var baseline: float = PageStyle.TOP + PageStyle.BODY.get_ascent(font_size)
		quote.draw(get_canvas_item(), Vector2(LEFT - quote.get_size().x - 6.0, baseline - quote.get_line_ascent()), PageStyle.INK)
	for block: Dictionary in _blocks:
		var y: float = PageStyle.TOP + block["y"]
		(block["setter"] as Typesetter).draw(get_canvas_item(), Vector2(LEFT, y), PageStyle.INK, _text_limit + 26.0 - y)
	if not _state.pending.is_empty():
		_draw_result()
	elif _options[0]["kind"] == "restart":
		Ornaments.divider(self, Vector2(CENTER, _header_top + 12.0), 520, PageStyle.INK, _state.story.emblem)
		var size_px: int = 60
		while size_px > 20 and PageStyle.title_size(ending_title(), PageStyle.TITLE_BOLD, size_px).x > PageStyle.WIDTH:
			size_px -= 2
		_centered(ending_title(), PageStyle.TITLE_BOLD, size_px, _header_top + 28.0 + (60 - size_px) * 0.6, PageStyle.INK)
	else:
		Ornaments.divider(self, Vector2(CENTER, _header_top + 12.0), 520, PageStyle.INK, _state.story.emblem)
	for index: int in _rows.size():
		_draw_option(index)
	_draw_notes()
	PageStyle.draw_page_number(self, _state.story.page_number(_state.page_id), CENTER)


func _draw_result() -> void:
	var pending: Dictionary = _state.pending
	var color: Color = PageStyle.GREEN if pending["success"] else PageStyle.RUBRIC
	var box: Rect2 = Rect2(LEFT + 60.0, _header_top + 4.0, PageStyle.WIDTH - 120.0, _header_height - 28.0)
	draw_rect(box, Color(color, 0.07))
	draw_rect(box, color, false, 4.0)
	draw_rect(box.grow(-9), Color(color, 0.5), false, 1.5)
	var y: float = box.position.y + 18.0
	_centered("Probe auf %s" % GameState.attribute_name(pending["attribute"]), PageStyle.SMALL, 32, y, PageStyle.INK)
	_centered("%s gegen SG %d" % [result_line(pending), pending["dc"]], PageStyle.STRONG, 54, y + 42.0, PageStyle.INK)
	_centered("Geglückt!" if pending["success"] else "Misslungen!", PageStyle.TITLE_BOLD, 74, y + 110.0, color)
	var note: String = "W20 + %s gegen Schwierigkeitsgrad" % GameState.attribute_name(pending["attribute"])
	if pending["roll"] == 20:
		note = "Eine natürliche 20 gelingt immer."
	elif pending["roll"] == 1:
		note = "Eine natürliche 1 misslingt immer."
	_centered(note, PageStyle.SMALL, 28, y + 202.0, PageStyle.INK)


func _draw_option(index: int) -> void:
	var option: Dictionary = _options[index]
	var row: Dictionary = _rows[index]
	var rect: Rect2 = option_rects[index]
	var active: bool = index == hovered
	var color: Color = PageStyle.INK if option["enabled"] else PageStyle.LOCKED
	if active:
		color = PageStyle.RUBRIC
		draw_rect(rect, Color(PageStyle.RUBRIC, 0.1))
		draw_line(Vector2(rect.position.x, rect.end.y), rect.end, PageStyle.RUBRIC, 3.0)
		draw_line(rect.position, Vector2(rect.end.x, rect.position.y), PageStyle.RUBRIC, 3.0)
	var canvas: RID = get_canvas_item()
	var y: float = rect.position.y + font_size * 0.3
	var text: Typesetter = row["text"]
	var number: TextLine = TextLine.new()
	number.add_string("%d." % (index + 1), PageStyle.STRONG, maxi(font_size - 2, MIN_FONT), "de")
	number.draw(canvas, Vector2(LEFT, y), color if active or not option["enabled"] else PageStyle.RUBRIC)
	var gone: float = _dissolved(index)
	if row["after"] != null and gone > 0.0:
		_draw_dissolving(row, Vector2(LEFT + NUMBER_COLUMN, y), gone)
		return
	text.draw(canvas, Vector2(LEFT + NUMBER_COLUMN, y), color, INF)
	var target: TextLine = row["target"]
	var last_line: float = maxf(text.height - text.line_height, 0.0)
	target.draw(canvas, Vector2(RIGHT - target.get_size().x, y + last_line), color)
	var note: TextParagraph = row["note"]
	if note != null:
		note.draw(canvas, Vector2(LEFT + NUMBER_COLUMN, y + text.height), color)


## Die Tinte läuft nach unten aus, darunter tritt der neue Text blass hervor.
func _draw_dissolving(row: Dictionary, at: Vector2, progress: float) -> void:
	var canvas: RID = get_canvas_item()
	var fading: float = 1.0 - smoothstep(0.0, 0.6, progress)
	if fading > 0.0:
		for drop: int in 5:
			var offset: Vector2 = Vector2(0, drop * font_size * 0.16 * smoothstep(0.0, 0.6, progress))
			(row["text"] as Typesetter).draw(canvas, at + offset, Color(PageStyle.INK, fading / (drop + 1)), INF)
		var target: TextLine = row["target"]
		target.draw(canvas, Vector2(RIGHT - target.get_size().x, at.y), Color(PageStyle.INK, fading))
	(row["after"] as Typesetter).draw(canvas, at, Color(PageStyle.LOCKED, PageStyle.LOCKED.a * smoothstep(0.5, 1.0, progress)), INF)


func _centered(text: String, font: Font, size_px: int, y: float, color: Color) -> void:
	if font == PageStyle.TITLE_BOLD:
		PageStyle.draw_title(self, text, font, size_px, Vector2(CENTER, y), color, 0.5)
		return
	var line: TextLine = TextLine.new()
	line.add_string(text, font, size_px, "de")
	line.draw(get_canvas_item(), Vector2(CENTER - line.get_size().x / 2.0, y), color)


#region Verwandlungen

## Lässt eine Scheinwahl zerlaufen. Die Zeilen bleiben, wo sie sind.
func dissolve(index: int, state: GameState) -> void:
	_state = state.snapshot()
	_options = state.options()
	_dissolve_progress[index] = 0.0
	if hovered == index:
		hovered = -1
	set_process(true)
	queue_redraw()
	changed.emit()


## 0 = unberührt, 1 = zerlaufen (auch wenn die Seite schon so aufgeschlagen wurde).
func _dissolved(index: int) -> float:
	if index >= _options.size() or _options[index]["kind"] != "phantom" or _options[index]["enabled"]:
		return 0.0
	return _dissolve_progress.get(index, 1.0)


func _process(delta: float) -> void:
	var moving: bool = false
	for index: int in _dissolve_progress:
		if _dissolve_progress[index] < 1.0:
			_dissolve_progress[index] = minf(_dissolve_progress[index] + delta / DISSOLVE_SECONDS, 1.0)
			moving = true
	for from: String in _shift_progress:
		if _shift_progress[from] < 1.0:
			_shift_progress[from] = minf(_shift_progress[from] + delta / SHIFT_SECONDS, 1.0)
			moving = true
	var waiting: bool = reading and _state.pending.is_empty() and _shift_progress.size() < _shifts.size()
	if waiting:
		_read_seconds += delta
		if _read_seconds >= _next_shift:
			_start_shift()
			moving = true
	if moving:
		for block: Dictionary in _blocks:
			for swap: Dictionary in (block["setter"] as Typesetter).swaps:
				swap["progress"] = _shift_progress.get(swap["from"], 0.0)
		queue_redraw()
		changed.emit()
	elif not waiting:
		set_process(false)


func _start_shift() -> void:
	for shift: Dictionary in _shifts:
		if not _shift_progress.has(shift["from"]):
			_shift_progress[shift["from"]] = 0.0
			_next_shift = _read_seconds + SHIFT_PAUSE
			ink_moved.emit()
			return


## Anzahl der Verwandlungen, für die im Satz Platz ist.
func ready_shifts() -> int:
	return _blocks.reduce(func(sum: int, block: Dictionary) -> int: return sum + (block["setter"] as Typesetter).swaps.size(), 0)


## Ort und Text aller Wörter (zur Prüfung, dass der Umbruch steht).
func placed_words() -> Array:
	return _blocks.map(func(block: Dictionary) -> Array:
		return [block["y"], (block["setter"] as Typesetter).visible_words().map(func(word: Dictionary) -> Array:
			return [word["text"], word["x"], word["line"]])])

#endregion


#region Randnotizen

func note_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for note: Dictionary in _notes:
		out.append(note["bounds"])
	return out


## Alles, was eine Notiz nicht berühren darf, vor und nach einem Wurf.
func taken_rects() -> Array[Rect2]:
	var out: Array[Rect2] = option_rects.duplicate()
	for block: Dictionary in _blocks:
		for rect: Rect2 in (block["setter"] as Typesetter).line_rects(PageStyle.WIDTH):
			out.append(Rect2(rect.position + Vector2(LEFT, PageStyle.TOP + block["y"]), rect.size))
	if _initial.visible:
		out.append(Rect2(_initial.position, Vector2.ONE * _letter_box))
	out.append(Rect2(LEFT, _text_limit + 10.0, PageStyle.WIDTH, PageStyle.BOTTOM - _text_limit - 10.0))
	out.append(Rect2(CENTER - 90.0, 1356.0, 180.0, 60.0))
	for x: float in [0.0, 1.0]:
		for y: float in [0.0, 1.0]:
			out.append(Rect2(FRAME.position + FRAME.size * Vector2(x, y), Vector2.ZERO).grow(44.0))
	if ThemedOrnaments.STYLES.has(_state.story.emblem):
		out.append_array(ThemedOrnaments.corner_rects(FRAME, _state.story.emblem))
	return out


## Finden nicht alle Platz, werden alle gemeinsam kleiner.
func _place_notes() -> void:
	var texts: Array[String] = _state.page_notes()
	for largest: int in range(PageStyle.HAND_SIZE, MIN_HAND_SIZE - 1, -4):
		_notes.clear()
		var taken: Array[Rect2] = taken_rects()
		for text: String in texts:
			var random: RandomNumberGenerator = RandomNumberGenerator.new()
			random.seed = hash(_state.page_id + text)
			var note: Dictionary = _free_spot(text, taken, random, largest)
			if not note.is_empty():
				_notes.append(note)
				taken.append(note["bounds"])
		if _notes.size() == texts.size():
			return
	push_warning("Seite %s: kein Platz für alle Notizen" % _state.page_id)


## Am liebsten leicht schräg im Freien, sonst hochkant am äußeren Rand.
func _free_spot(text: String, taken: Array[Rect2], random: RandomNumberGenerator, largest: int) -> Dictionary:
	var tilt: float = deg_to_rad(random.randf_range(1.5, 4.0)) * (1.0 if random.randf() < 0.3 else -1.0)
	var open: Rect2 = Rect2(LEFT, PageStyle.TOP, PageStyle.WIDTH, _text_limit - PageStyle.TOP)
	var margin: Rect2 = Rect2(RIGHT + 14.0, 110.0, float(PageStyle.SIZE.x) - RIGHT - 18.0, 1220.0)
	for attempt: Array in [[open, tilt], [margin, -PI / 2.0 + tilt * 0.12]]:
		for size_px: int in range(largest, MIN_HAND_SIZE - 1, -4):
			var box: Vector2 = _hand_box(text, size_px)
			var bounds: Vector2 = Vector2(absf(cos(attempt[1])) * box.x + absf(sin(attempt[1])) * box.y,
				absf(sin(attempt[1])) * box.x + absf(cos(attempt[1])) * box.y)
			var spots: Array[Rect2] = _free_rects(attempt[0], bounds, taken)
			if not spots.is_empty():
				# Am Rand beginnt sie an einem Ende, damit für eine zweite Notiz Platz bleibt.
				var chosen: int = random.randi_range(0, spots.size() - 1) if attempt[0] == open else -random.randi_range(0, 1)
				var spot: Rect2 = spots[chosen]
				return {"text": text, "size": size_px, "center": spot.get_center(), "angle": attempt[1], "bounds": spot}
	return {}


static func _free_rects(area: Rect2, bounds: Vector2, taken: Array[Rect2]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var y: float = area.position.y
	while y + bounds.y <= area.end.y:
		var x: float = area.position.x
		while x + bounds.x <= area.end.x:
			var spot: Rect2 = Rect2(Vector2(x, y), bounds)
			if not taken.any(func(other: Rect2) -> bool: return spot.intersects(other)):
				out.append(spot)
			x += 16.0
		y += 12.0
	return out


## Breite und sichtbare Höhe einer handgeschriebenen Zeile.
static func _hand_box(text: String, size_px: int) -> Vector2:
	return Vector2(PageStyle.HAND.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x + 8.0, size_px * 1.1)


func _draw_notes() -> void:
	for note: Dictionary in _notes:
		var line: TextLine = TextLine.new()
		line.add_string(note["text"], PageStyle.HAND, note["size"], "de")
		draw_set_transform(note["center"], note["angle"])
		line.draw(get_canvas_item(), -line.get_size() / 2.0, _state.story.note_color)
	draw_set_transform(Vector2.ZERO)

#endregion
