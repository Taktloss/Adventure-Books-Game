class_name Typesetter
extends RefCounted
## Setzt einen Absatz linksbündig im Flattersatz. Der Umbruch wird über den ganzen Absatz
## optimiert, damit der rechte Rand ruhig bleibt. Jede Zeile liegt offen in lines, sodass sich
## prüfen lässt, dass kein Buchstabe verloren geht.
## Sätze können sich verwandeln (shifts: {from, to}): Gesetzt wird mit der längeren Fassung, die kürzere
## füllt deren Platz. So bleibt alles andere stehen.

const LEADING: float = 1.2
const MAX_ATTEMPTS: int = 60

## Je Zeile {text, left, right, hyphen}; hyphen: überlanges Wort wurde hier geteilt.
var lines: Array[Dictionary] = []
var line_height: float
var height: float
## Vorbereitete Verwandlungen {from, progress (0 vorher, 1 nachher), first, last, grows, other, …}.
var swaps: Array[Dictionary] = []
## Größer als 0: Einzelne Buchstaben stehen leicht schief (verstörter Held); gleiche Zahl, gleiches Bild.
var unrest: int = 0

var _font: Font
var _size: int
var _space: float
## Teile: {text, width, starts_word, word, pad}. Mehrere Teile je Wort nur, wenn es zu lang für eine Zeile ist.
var _parts: Array[Dictionary] = []
## Gesetzte Wörter {text, x, width, line, word, hyphen, letter (Stelle in der Zeile)}.
var _words: Array[Dictionary] = []


## Die ersten indent_lines Zeilen beginnen um indent eingerückt (Platz für die Initiale).
func _init(text: String, font: Font, size: int, width: float, indent: float = 0.0, indent_lines: int = 0,
		shifts: Array[Dictionary] = []) -> void:
	_font = font
	_size = size
	_space = _measure("n n") - _measure("nn")
	line_height = line_height_for(size)
	var source: PackedStringArray = text.replace("\n", " ").split(" ", false)
	_plan_swaps(source, shifts)
	for attempt: int in MAX_ATTEMPTS + 1:
		if attempt == MAX_ATTEMPTS:
			push_warning("Kein Platz für eine Verwandlung: " + text.left(60))
			swaps.clear()
		_set_words(source, width, indent, indent_lines)
		var stuck: bool = false
		for swap: Dictionary in swaps:
			if not _fill(swap, width):
				swap["pad"] += size * 0.5
				stuck = true
		if not stuck:
			break
	height = lines.size() * line_height


static func line_height_for(size: int) -> float:
	return roundf(size * LEADING)


func draw(canvas: RID, at: Vector2, color: Color, max_height: float) -> void:
	# Wort für Wort, damit die Wortabstände genau _gap_after() entsprechen.
	for word: Dictionary in _words:
		_draw_word(canvas, word, at, color, _base_alpha(word["word"]), max_height)
	for swap: Dictionary in swaps:
		for word: Dictionary in swap["other"]:
			_draw_word(canvas, word, at, color, _alpha(swap["progress"], not swap["grows"]), max_height)


## Alle Wörter, wie sie gerade zu lesen sind.
func visible_words() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for word: Dictionary in _words:
		for swap: Dictionary in swaps:
			if word["word"] == swap["first"] and word == _first_of(swap) and not _shows_base(swap):
				out.append_array(swap["other"])
		if _base_visible(word["word"]):
			out.append(word)
	return out


func visible_text() -> String:
	var out: String = ""
	for word: Dictionary in visible_words():
		out += word["text"].trim_suffix("-") if word["hyphen"] else word["text"] + " "
	return out.strip_edges()


## Wörter außerhalb aller Verwandlungen (sie dürfen sich nie bewegen).
func fixed_words() -> Array[Dictionary]:
	return _words.filter(func(word: Dictionary) -> bool: return _swap_of(word["word"]).is_empty())


## Belegte Flächen relativ zum Absatzanfang; Zeilen mit Verwandlung zählen ganz.
func line_rects(width: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for line: Dictionary in lines:
		out.append(Rect2(line["left"], out.size() * line_height, line["right"] - line["left"], line_height))
	for swap: Dictionary in swaps:
		for word: Dictionary in _words:
			if _swap_of(word["word"]) == swap:
				out[word["line"]].size.x = width - out[word["line"]].position.x
	return out


#region Verwandlungen

## Legt fest, welche Wörter ein Satz belegt. Es zählen ganze Wörter samt anhängenden Satzzeichen.
func _plan_swaps(source: PackedStringArray, shifts: Array[Dictionary]) -> void:
	var text: String = " ".join(source)
	for shift: Dictionary in shifts:
		var from: String = " ".join(str(shift["from"]).split(" ", false))
		var at: int = text.find(from)
		if from.is_empty() or at < 0:
			continue
		var end: int = at + from.length()
		var start: int = text.rfind(" ", at - 1) + 1 if at > 0 else 0
		var stop: int = text.find(" ", end)
		if stop < 0:
			stop = text.length()
		var first: int = text.left(start).count(" ")
		var old_words: PackedStringArray = text.substr(start, stop - start).split(" ", false)
		var new_words: PackedStringArray = (text.substr(start, at - start) + str(shift["to"]) + text.substr(end, stop - end)).split(" ", false)
		var last: int = first + old_words.size() - 1
		if swaps.any(func(other: Dictionary) -> bool: return first <= other["source_last"] and last >= other["source_first"]):
			continue
		var grows: bool = _measure(" ".join(new_words)) > _measure(" ".join(old_words))
		swaps.append({"from": shift["from"], "progress": 0.0, "source_first": first, "source_last": last, "grows": grows,
			"base": new_words if grows else old_words, "rest": old_words if grows else new_words, "pad": 0.0,
			"first": 0, "last": 0, "other": [] as Array[Dictionary]})
	swaps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["source_first"] < b["source_first"])


func _set_words(source: PackedStringArray, width: float, indent: float, indent_lines: int) -> void:
	_parts.clear()
	_words.clear()
	lines.clear()
	var number: int = 0
	var position: int = 0
	for swap: Dictionary in swaps + [{"source_first": source.size()}]:
		while position < int(swap["source_first"]):
			_add_word(source[position], width - indent, number)
			position += 1
			number += 1
		if not swap.has("base"):
			break
		swap["first"] = number
		for word: String in swap["base"]:
			_add_word(word, width - indent, number)
			number += 1
		swap["last"] = number - 1
		_parts[-1]["pad"] = swap["pad"]
		position = int(swap["source_last"]) + 1
	_break_lines(width, indent, indent_lines)


## Verteilt die kürzere Fassung auf den Platz der längeren; false, wenn sie nicht hineinpasst.
func _fill(swap: Dictionary, width: float) -> bool:
	var slots: Array[Dictionary] = []  # {line, from, to, letter}
	var followed: bool = false
	for word: Dictionary in _words:
		if word["word"] >= swap["first"] and word["word"] <= swap["last"]:
			if slots.is_empty() or slots[-1]["line"] != word["line"]:
				slots.append({"line": word["line"], "from": word["x"], "to": width, "letter": word["letter"]})
		elif word["word"] > swap["last"] and word["line"] == slots[-1]["line"] and not followed:
			slots[-1]["to"] = word["x"] - _space * 1.1
			followed = true
	# Folgt in der letzten Zeile noch Text, wird von hinten gefüllt: Lücken fallen dann an die Zeilenenden.
	var rows: Array[PackedStringArray] = []
	rows.resize(slots.size())
	var rest: PackedStringArray = swap["rest"].duplicate()
	var order: Array = range(slots.size())
	if followed:
		order.reverse()
		rest.reverse()
	for slot: int in order:
		var row: PackedStringArray = []
		while not rest.is_empty():
			var longer: PackedStringArray = PackedStringArray([rest[0]]) + row if followed else row + PackedStringArray([rest[0]])
			if _row_width(longer) > slots[slot]["to"] - slots[slot]["from"]:
				break
			row = longer
			rest.remove_at(0)
		rows[slot] = row
	if not rest.is_empty():
		return false
	var other: Array[Dictionary] = []
	for slot: int in slots.size():
		var row: PackedStringArray = rows[slot]
		var extra: float = 0.0
		if followed and slot == slots.size() - 1 and row.size() > 1:
			extra = minf((slots[slot]["to"] - slots[slot]["from"] - _row_width(row)) / (row.size() - 1), _space * 0.7)
		var x: float = slots[slot]["from"]
		var letter: int = slots[slot]["letter"]
		for word: String in row:
			other.append(_word(word, x, slots[slot]["line"], -1, letter))
			x += _measure(word) + _gap_after(word) + extra
			letter += word.length() + 1
	swap["other"] = other
	return true


func _row_width(row: PackedStringArray) -> float:
	var out: float = 0.0
	for index: int in row.size():
		out += _measure(row[index]) + (_gap_after(row[index]) if index < row.size() - 1 else 0.0)
	return out


func _swap_of(word: int) -> Dictionary:
	for swap: Dictionary in swaps:
		if word >= swap["first"] and word <= swap["last"]:
			return swap
	return {}


func _first_of(swap: Dictionary) -> Dictionary:
	for word: Dictionary in _words:
		if word["word"] == swap["first"]:
			return word
	return {}


func _shows_base(swap: Dictionary) -> bool:
	return (swap["progress"] >= 0.5) == swap["grows"]


func _base_visible(word: int) -> bool:
	var swap: Dictionary = _swap_of(word)
	return swap.is_empty() or _shows_base(swap)


func _base_alpha(word: int) -> float:
	var swap: Dictionary = _swap_of(word)
	return 1.0 if swap.is_empty() else _alpha(swap["progress"], swap["grows"])


## Erst verblasst die alte Fassung ganz, dann erscheint die neue.
static func _alpha(progress: float, is_new: bool) -> float:
	return smoothstep(0.55, 1.0, progress) if is_new else 1.0 - smoothstep(0.0, 0.45, progress)

#endregion


#region Zeichnen

func _draw_word(canvas: RID, word: Dictionary, at: Vector2, color: Color, alpha: float, max_height: float) -> void:
	var y: float = word["line"] * line_height
	if alpha <= 0.0 or y + line_height > max_height:
		return
	if not word.has("shaped"):
		word["shaped"] = TextLine.new()
		(word["shaped"] as TextLine).add_string(word["text"], _font, _size, "de")
	var shaped: TextLine = word["shaped"]
	var tinted: Color = Color(color, color.a * alpha)
	if unrest > 0:
		_draw_restless(canvas, shaped, at + Vector2(word["x"], y), tinted, unrest + int(word["line"]) * 7919, word["letter"])
	else:
		shaped.draw(canvas, at + Vector2(word["x"], y), tinted)


## Kleine Drehung (angle) und Versatz (lift, Anteil der Schriftgröße) für einzelne von count Buchstaben.
static func unrest_for(number: int, count: int) -> Array[Dictionary]:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = number
	var out: Array[Dictionary] = []
	for _index: int in count:
		var moved: bool = random.randf() < 0.15
		var angle: float = random.randf_range(2.5, 6.0) * (1.0 if random.randf() < 0.5 else -1.0)
		var lift: float = random.randf_range(-0.045, 0.045)
		out.append({"angle": deg_to_rad(angle) if moved else 0.0, "lift": lift if moved else 0.0})
	return out


## Zeichnet ein Wort Buchstabe für Buchstabe; die Abstände bleiben wie im ruhigen Satz.
func _draw_restless(canvas: RID, shaped: TextLine, at: Vector2, color: Color, number: int, letter: int) -> void:
	var server: TextServer = TextServerManager.get_primary_interface()
	var glyphs: Array[Dictionary] = server.shaped_text_get_glyphs(shaped.get_rid())
	var offbeat: Array[Dictionary] = unrest_for(number, letter + glyphs.size() + 8)
	var pen: Vector2 = at + Vector2(0, shaped.get_line_ascent())
	for glyph: Dictionary in glyphs:
		var move: Dictionary = offbeat[mini(letter + int(glyph["start"]), offbeat.size() - 1)]
		var middle: Vector2 = pen + Vector2(glyph["advance"] / 2.0, -_size * 0.25)
		RenderingServer.canvas_item_add_set_transform(canvas, Transform2D(move["angle"], middle + Vector2(0, move["lift"] * _size)))
		server.font_draw_glyph(glyph["font_rid"], canvas, glyph["font_size"], pen - middle + glyph["offset"], glyph["index"], color)
		pen.x += glyph["advance"]
	RenderingServer.canvas_item_add_set_transform(canvas, Transform2D.IDENTITY)

#endregion


## Das kursive f ragt über seine Breite hinaus und braucht danach mehr Luft.
func _gap_after(word: String) -> float:
	return _space * 1.1 + (_size * 0.09 if word.ends_with("f") else 0.0)


func _measure(text: String) -> float:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size).x


func _word(text: String, x: float, line: int, number: int, letter: int) -> Dictionary:
	return {"text": text, "x": x, "width": _measure(text), "line": line, "word": number, "hyphen": false, "letter": letter}


func _add_word(word: String, max_width: float, number: int) -> void:
	var starts_word: bool = true
	while not word.is_empty():
		var length: int = word.length()
		while length > 1 and _measure(word.left(length) + ("-" if length < word.length() else "")) > max_width:
			length -= 1
		var part: String = word.left(length)
		var split: bool = length < word.length()
		_parts.append({"text": part, "width": _measure(part + ("-" if split else "")), "starts_word": starts_word,
			"word": number, "pad": 0.0})
		starts_word = false
		word = word.substr(length)


func _break_lines(width: float, indent: float, indent_lines: int) -> void:
	# Kürzester Weg über (nächster Teil, Zeilennummer bis indent_lines); Wert: [Kosten, Vorgänger].
	var count: int = _parts.size()
	var best: Dictionary = {Vector2i(0, 0): [0.0, Vector2i(-1, -1)]}
	for start: int in count:
		for line: int in indent_lines + 1:
			var from: Vector2i = Vector2i(start, line)
			if not best.has(from):
				continue
			var available: float = width - (indent if line < indent_lines else 0.0)
			var used: float = 0.0
			for end: int in range(start + 1, count + 1):
				var part: Dictionary = _parts[end - 1]
				used += part["width"] + part["pad"] + (_gap_after(_parts[end - 2]["text"]) if end - 1 > start and part["starts_word"] else 0.0)
				var slack: float = available - used
				if slack < 0.0 and end > start + 1:
					break
				var cost: float = best[from][0] + _line_cost(slack / available, end == count)
				var to: Vector2i = Vector2i(end, mini(line + 1, indent_lines))
				if not best.has(to) or cost < best[to][0]:
					best[to] = [cost, from]
	var goal: Vector2i = Vector2i(-1, -1)
	for line: int in indent_lines + 1:
		var candidate: Vector2i = Vector2i(count, line)
		if best.has(candidate) and (goal.x < 0 or best[candidate][0] < best[goal][0]):
			goal = candidate
	var ends: Array[int] = []
	while goal.x > 0:
		ends.push_front(goal.x)
		goal = best[goal][1]
	var begin: int = 0
	for end: int in ends:
		_add_line(begin, end, indent if lines.size() < indent_lines else 0.0)
		begin = end


## slack: freier Anteil der Zeile. Eine Schlusszeile kostet nur, wenn sie fast leer ist (einzelnes Wort).
func _line_cost(slack: float, is_last: bool) -> float:
	if is_last:
		return 120.0 if slack > 0.8 else 0.0
	return 1.0 + 1000.0 * slack * slack


func _add_line(begin: int, end: int, left: float) -> void:
	var placed: Array[Dictionary] = []
	var x: float = left
	var letter: int = 0
	for index: int in range(begin, end):
		var part: Dictionary = _parts[index]
		if index > begin and not part["starts_word"]:
			placed[-1]["text"] += part["text"]
			placed[-1]["width"] = _measure(placed[-1]["text"])
		else:
			placed.append(_word(part["text"], x, lines.size(), part["word"], letter))
		x = placed[-1]["x"] + placed[-1]["width"] + _gap_after(placed[-1]["text"]) + part["pad"]
		letter = placed[-1]["letter"] + placed[-1]["text"].length() + 1
	var split: bool = end < _parts.size() and not _parts[end]["starts_word"]
	if split:
		placed[-1]["text"] += "-"
		placed[-1]["width"] = _measure(placed[-1]["text"])
		placed[-1]["hyphen"] = true
	_words.append_array(placed)
	lines.append({"text": " ".join(PackedStringArray(placed.map(func(word: Dictionary) -> String: return word["text"]))),
		"left": left, "right": placed[-1]["x"] + placed[-1]["width"], "hyphen": split})
