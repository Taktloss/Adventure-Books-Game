class_name WayMap
extends RefCounted
## Merkt sich zu jedem Buch die gelesenen Seiten und gegangenen Wege (<Basis>/wege.json), über alle Durchgänge hinweg,
## und ordnet die Seiten eines Buches für die Karte an.

const FILE: String = "wege.json"
const VERSION: int = 1
## Höchstens so viele Seiten stehen auf der Karte übereinander.
const ROWS: int = 5

## Buch -> {pages: [Seite], ways: ["von>nach"]}.
var books: Dictionary = {}

var _path: String
var _saves: SaveManager


func _init(base_dir: String, saves: SaveManager) -> void:
	_path = base_dir.path_join(FILE)
	_saves = saves
	var data: Variant = SaveManager.read_json(_path)
	if data == null:
		return
	if data is Dictionary and data.get("version") == float(VERSION) and data.get("books") is Dictionary \
			and data["books"].values().all(_is_book):
		books = data["books"]
	else:
		saves.set_aside(_path)


## from: "" am Anfang eines Durchgangs. Liefert false, wenn sich das nicht speichern ließ.
func record(story: Story, page_id: String, from: String = "") -> bool:
	var book: Dictionary = books.get_or_add(story.id, {"pages": [], "ways": []})
	var way: String = "%s>%s" % [from, page_id]
	var known: bool = book["pages"].has(page_id) and (from == "" or book["ways"].has(way))
	if known:
		return true
	if not book["pages"].has(page_id):
		book["pages"].append(page_id)
	if from != "" and not book["ways"].has(way):
		book["ways"].append(way)
	return _saves.write_json(_path, {"version": VERSION, "books": books})


func seen(story: Story) -> Array[String]:
	var out: Array[String] = []
	out.assign(books.get(story.id, {"pages": []})["pages"].filter(func(page: String) -> bool: return story.has_page(page)))
	return out


func walked(story: Story, from: String, to: String) -> bool:
	return books.has(story.id) and books[story.id]["ways"].has("%s>%s" % [from, to])


## Seiten, von denen man auf gelesenen Seiten schon weiß: {Seite: [von …]}. Verborgene Wahlen verrät die Karte nicht.
func rumours(story: Story) -> Dictionary:
	var out: Dictionary = {}
	var known: Dictionary = {}
	for page: String in seen(story):
		known[page] = true
	for page: String in known:
		for choice: Dictionary in story.page(page)["choices"]:
			if choice["phantom"] or choice["requires"].has("sanity_max"):
				continue
			for to: String in _targets(choice):
				if not known.has(to) and not out.get_or_add(to, []).has(page):
					out[to].append(page)
	return out


## Gegangene Wege zwischen Seiten, die es im Buch noch gibt: [von, nach].
func trails(story: Story) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	for way: String in books.get(story.id, {"ways": []})["ways"]:
		var ends: PackedStringArray = way.split(">")
		if ends.size() == 2 and story.has_page(ends[0]) and story.has_page(ends[1]):
			out.append(ends)
	return out


## Seite -> Ort in 0..1, von links (Anfang) nach rechts. Hängt nur vom Buch ab, damit die Karte nie umspringt.
static func layout(story: Story) -> Dictionary:
	return arrange(story)["places"]


## {places: siehe layout(), columns: Zahl der Spalten}.
static func arrange(story: Story) -> Dictionary:
	var depth: Dictionary = {story.start: 0}
	var parents: Dictionary = {}
	var queue: Array[String] = [story.start]
	var next: int = 0
	while next < queue.size():
		var page: String = queue[next]
		next += 1
		for to: String in story.targets(page):
			if not story.has_page(to):
				continue
			parents.get_or_add(to, []).append(page)
			if not depth.has(to):
				depth[to] = depth[page] + 1
				queue.append(to)
	var last: int = depth.values().max()
	for page: String in story.pages: # Tod und Wahnsinn, zu denen kein Weg führt
		if not depth.has(page):
			depth[page] = last
	var levels: Array[Array] = []
	for level: int in last + 1:
		levels.append([])
	for page: String in story.pages:
		levels[depth[page]].append(page)
	var columns: Array[Array] = []
	var height: Dictionary = {} # Seite -> Höhe 0..1
	for row: Array in levels:
		var wish: Dictionary = {}
		for index: int in row.size():
			var above: Array = parents.get(row[index], []).filter(func(page: String) -> bool: return height.has(page))
			var sum: float = 0.0
			for page: String in above:
				sum += height[page]
			wish[row[index]] = (sum / above.size() if not above.is_empty() else 0.5) + index * 0.0001
		row.sort_custom(func(a: String, b: String) -> bool: return wish[a] < wish[b])
		var parts: int = ceili(row.size() / float(ROWS))
		for part: int in parts: # volle Reihen werden abwechselnd auf Spalten verteilt
			var column: Array = []
			for index: int in range(part, row.size(), parts):
				column.append(row[index])
			for index: int in column.size():
				height[column[index]] = (index + 0.5) / column.size()
			columns.append(column)
	var out: Dictionary = {}
	for index: int in columns.size():
		for page: String in columns[index]:
			var noise: int = absi(hash(story.id + page))
			var wobble: Vector2 = Vector2(noise % 101 / 100.0 - 0.5, noise / 101 % 101 / 100.0 - 0.5)
			var shift: float = (0.10 if index % 2 == 0 else -0.10) / maxf(columns[index].size(), 2.0) # benachbarte Spalten versetzt
			out[page] = Vector2((index + 0.5) / columns.size() + wobble.x * 0.22 / columns.size(),
				clampf(height[page] + shift + wobble.y * 0.04, 0.04, 0.96))
	return {"places": out, "columns": columns.size()}


static func _targets(choice: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if choice["check"].is_empty():
		out.append(choice["to"])
	else:
		out.append_array([choice["check"]["success"], choice["check"]["failure"]] as Array[String])
	return out


static func _is_book(book: Variant) -> bool:
	return book is Dictionary and book.get("pages") is Array and book.get("ways") is Array \
		and (book["pages"] + book["ways"]).all(func(entry: Variant) -> bool: return entry is String)
