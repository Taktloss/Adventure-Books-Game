class_name Achievements
extends RefCounted
## Erfolge und gefundene Enden (<Basis>/erfolge.json). Ein Ende in einem mitgelieferten Buch bricht das Siegel
## des nächsten. Neuer Erfolg: in LIST eintragen, dann in evaluate() prüfen oder von Main aus earn() rufen.

const FILE: String = "erfolge.json"
const VERSION: int = 1
## secret: Der Text bleibt verdeckt, bis der Erfolg erreicht ist.
const LIST: Array[Dictionary] = [
	{"id": "erstes_ende", "title": "Zugeklappt", "text": "Erreiche irgendein Ende."},
	{"id": "sieg", "title": "Heldentat", "text": "Erreiche ein siegreiches Ende."},
	{"id": "tod", "title": "Kein Lesezeichen hilft", "text": "Stirb auf einer Buchseite."},
	{"id": "wahnsinn", "title": "Entglitten", "text": "Verliere in einem Buch den Verstand.", "secret": true},
	{"id": "wiederkehr", "title": "Noch einmal von vorn", "text": "Beende dasselbe Buch zweimal."},
	{"id": "andere_wege", "title": "Andere Wege", "text": "Finde drei verschiedene Enden in einem Buch."},
	{"id": "zwanzig", "title": "Natürliche 20", "text": "Würfle eine 20."},
	{"id": "eins", "title": "Patzer", "text": "Würfle eine 1."},
	{"id": "trugbild", "title": "Trugbild", "text": "Greif nach einer Wahl, die es nie gab.", "secret": true},
	{"id": "buchbinder", "title": "Buchbinder", "text": "Spiele ein Buch aus der Buchwerkstatt zur Probe."},
	{"id": "leeres_buch", "title": "Zwischen den Seiten", "text": "Wecke das Buch, das niemand geschrieben hat.", "secret": true},
	{"id": "bibliothekar", "title": "Bibliothekar", "text": "Erreiche in jedem mitgelieferten Buch ein Ende."},
]
const ALL_ENDINGS: String = "alle_enden/"

## Erfolg -> Zeitpunkt.
var earned: Dictionary = {}
## Buch -> Liste gefundener Endseiten.
var endings: Dictionary = {}
## Buch -> beendete Durchgänge.
var runs: Dictionary = {}

var _path: String
var _saves: SaveManager


func _init(base_dir: String, saves: SaveManager) -> void:
	_path = base_dir.path_join(FILE)
	_saves = saves
	var data: Variant = SaveManager.read_json(_path)
	if data == null:
		return
	if not _is_valid(data):
		saves.set_aside(_path)
		return
	earned = data["earned"]
	endings = data["endings"]
	for id: String in data["runs"]:
		runs[id] = int(data["runs"][id])


## Übernimmt Enden aus Spielständen, die älter sind als die Erfolge.
func adopt(stories: Array[Story]) -> void:
	for story: Story in stories:
		if endings.has(story.id):
			continue
		var memory: Dictionary = _saves.load_memory(story)
		var found: Array = memory["endings"].filter(func(page: String) -> bool: return _is_ending(story, page))
		var last: String = _saves.peek_page(story)
		if _is_ending(story, last) and not found.has(last):
			found.append(last)
		if not found.is_empty():
			endings[story.id] = found
			runs[story.id] = maxi(memory["runs"], 1)


## Liefert die dadurch neu erreichten Erfolge.
func record_ending(story: Story, page_id: String, stories: Array[Story], bundled: Array[Story]) -> Array[Dictionary]:
	var found: Array = endings.get_or_add(story.id, [])
	if not found.has(page_id):
		found.append(page_id)
	runs[story.id] = runs.get(story.id, 0) + 1
	return evaluate(stories, bundled)


## Prüft alles, was sich aus den gefundenen Enden ergibt.
func evaluate(stories: Array[Story], bundled: Array[Story]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for story: Story in stories:
		var found: Array = found_endings(story)
		if found.is_empty():
			continue
		out.append_array(earn("erstes_ende"))
		for page: String in found:
			match story.page(page)["ending"]:
				"victory": out.append_array(earn("sieg"))
				"death": out.append_array(earn("tod"))
				"madness": out.append_array(earn("wahnsinn"))
		if runs.get(story.id, 0) >= 2:
			out.append_array(earn("wiederkehr"))
		if found.size() >= 3:
			out.append_array(earn("andere_wege"))
	for story: Story in bundled + _comics(stories):
		if found_endings(story).size() == ending_pages(story).size():
			out.append_array(earn(ALL_ENDINGS + story.id, story.title))
	if not bundled.is_empty() and bundled.all(func(story: Story) -> bool: return not found_endings(story).is_empty()):
		out.append_array(earn("bibliothekar"))
	return out


## [der Erfolg], wenn er neu ist, sonst [].
func earn(id: String, book: String = "") -> Array[Dictionary]:
	if earned.has(id):
		return []
	earned[id] = Time.get_unix_time_from_system()
	return [describe(id, book)]


func save() -> bool:
	return _saves.write_json(_path, {"version": VERSION, "earned": earned, "endings": endings, "runs": runs})


## Alle Erfolge in Anzeigereihenfolge, je Buch einer am Schluss.
static func all_of(books: Array[Story]) -> Array[Dictionary]:
	var out: Array[Dictionary] = LIST.duplicate()
	for story: Story in books:
		out.append(describe(ALL_ENDINGS + story.id, story.title))
	return out


static func _comics(stories: Array[Story]) -> Array[Story]:
	return stories.filter(func(story: Story) -> bool: return story.comic or story.folder == Keepsakes.SECRET_DIR)


static func describe(id: String, book: String = "") -> Dictionary:
	if id.begins_with(ALL_ENDINGS):
		return {"id": id, "title": "Bis zur letzten Seite", "text": "Finde alle Enden in „%s“." % book}
	for entry: Dictionary in LIST:
		if entry["id"] == id:
			return entry
	return {}


static func ending_pages(story: Story) -> Array[String]:
	var out: Array[String] = []
	for page: String in story.pages:
		if _is_ending(story, page):
			out.append(page)
	return out


func found_endings(story: Story) -> Array:
	return endings.get(story.id, []).filter(func(page: String) -> bool: return _is_ending(story, page))


## Das Buch, in dem erst ein Ende erreicht werden muss; null = offen. Angefangene Bücher bleiben offen.
func locked_by(story: Story, bundled: Array[Story]) -> Story:
	for index: int in range(1, bundled.size()):
		if bundled[index].id == story.id:
			var before: Story = bundled[index - 1]
			var open: bool = endings.has(before.id) or endings.has(story.id) or _saves.saved_at(story) > 0
			return null if open else before
	return null


static func _is_ending(story: Story, page: String) -> bool:
	return story.has_page(page) and story.page(page)["ending"] != ""


static func _is_valid(data: Variant) -> bool:
	return data is Dictionary and data.get("version") is float and int(data["version"]) == VERSION \
		and data.get("earned") is Dictionary and data.get("endings") is Dictionary and data.get("runs") is Dictionary \
		and data["runs"].values().all(func(count: Variant) -> bool: return count is float and count >= 0 and count < 1e9) \
		and data["endings"].values().all(func(list: Variant) -> bool:
			return list is Array and list.all(func(page: Variant) -> bool: return page is String))
