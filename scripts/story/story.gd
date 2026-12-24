class_name Story
extends RefCounted
## Ein Abenteuerbuch aus einer JSON-Datei. Nach load_file() sind alle Felder
## typgeprüft und vollständig (fehlende optionale Felder mit Vorgaben gefüllt).

const ILLUSTRATION_DIR: String = "res://assets/illustrations"
const ENDINGS: Array[String] = ["", "victory", "neutral", "death", "madness"]
## Mitgelieferte Comichefte: <Ordner>/book.json mit "format": "comic", cover.jpg und bilder/. Der Ordner darf fehlen.
const COMIC_DIR: String = "res://comics"
const MOODS: Array[String] = ["", "deep", "flesh", "comic"]
const AFTERMATHS: Array[String] = ["", "wet", "scale", "gold", "scorched", "flesh"]

const _S: int = TYPE_STRING
const _D: int = TYPE_DICTIONARY
const _A: int = TYPE_ARRAY
const _F: int = TYPE_FLOAT
const _B: int = TYPE_BOOL
const _BOOK: Dictionary = {"id": _S, "version": _F, "title": _S, "subtitle": _S, "cover_color": _S, "emblem": _S,
	"sealed": _B, "order": _F, "start": _S, "format": _S, "death_page": _S, "madness_page": _S,
	"madness_text": _S, "mad_at": _F, "mood": _S, "aftermath": _S, "note_color": _S, "hero": _D, "pages": _D}
const _HERO: Dictionary = {"name": _S, "hp": _F, "sanity": _F, "sanity_name": _S, "sanity_color": _S,
	"attributes": _D, "items": _A}
const _PAGE: Dictionary = {"title": _S, "illustration": _S, "text": _S, "mad_text": _S, "again": _D, "shifts": _A,
	"notes": _A, "effects": _D, "ending": _S, "ending_label": _S, "aftermath": _S, "sound": _S, "choices": _A, "comic": _D}
const _CHOICE: Dictionary = {"text": _S, "mad_text": _S, "to": _S, "requires": _D, "effects": _D, "check": _D,
	"phantom": _B, "phantom_text": _S, "again": _B}
## Ganzseitiges Bild eines Comics, alle Maße in Bildpunkten als [x, y, Breite, Höhe]. options: Zeilen der Entscheidungen
## (am Ende: Neu beginnen, Schließen); box: Kasten, in den es nicht regnet; panels: Bilder von hinten nach vorn;
## patch: Zusatzkasten, den nur sieht, wer das Merkmal flag trägt; sound, ambience: Töne aus GameAudio.
const _COMIC: Dictionary = {"options": _A, "box": _A, "panels": _A, "patch": _D, "sound": _S, "ambience": _S}
const _PANEL: Dictionary = {"quad": _A, "rect": _A, "rain": _F, "flash": _F, "shake": _F}
const _PATCH: Dictionary = {"flag": _S, "picture": _S, "at": _A, "text": _S}
const _EFFECTS: Dictionary = {"hp": _F, "sanity": _F, "add_items": _A, "remove_items": _A, "set_flags": _A, "attributes": _D}
const _REQUIRES: Dictionary = {"item": _S, "not_item": _S, "flag": _S, "not_flag": _S,
	"sanity_min": _F, "sanity_max": _F}
## Zusätzlich gelten hier direkt im Eintrag alle Bedingungen aus _REQUIRES.
const _SHIFT: Dictionary = {"from": _S, "to": _S, "again": _B}
const _NOTE: Dictionary = {"text": _S, "again": _B}
## win, lose: Wirkungen nach dem Wurf (wie effects); won, lost: ein Satz dazu.
const _CHECK: Dictionary = {"attribute": _S, "dc": _F, "success": _S, "failure": _S, "win": _D, "lose": _D, "won": _S, "lost": _S}
const _TYPE_NAMES: Dictionary = {_S: "Text", _D: "ein Objekt {…}", _A: "eine Liste […]", _F: "eine Zahl", _B: "true/false"}

## Grund, warum der letzte load_file()-Aufruf null geliefert hat.
static var last_error: String = ""

## In Tests umlenkbar.
static var illustration_dir: String = ILLUSTRATION_DIR

## Ordner der Buchdatei; ein eigenes Buch bringt dort cover.png und bilder/*.png mit.
var folder: String = ""
var id: String = ""
var title: String = ""
var subtitle: String = ""
var cover_color: Color = Color("#5a2a1a")
var emblem: String = "star"
var sealed: bool = false
## Comicheft: Jede Seite ist ein ganzes Bild mit eingezeichneten Entscheidungen.
var comic: bool = false
var order: int = 0
var start: String = ""
var death_page: String = ""
## Seite bei Verstand 0 und die Zeile, die dorthin führt.
var madness_page: String = ""
var madness_text: String = "Dir entgleitet die Wirklichkeit …"
## Ab diesem Verstand oder darunter gilt der Held als verstört.
var mad_at: int = 0
## Stimmung beim Lesen (siehe MOODS).
var mood: String = ""
## Spuren auf dem Tisch nach einem Ende (siehe AFTERMATHS); abfragen mit aftermath_of().
var aftermath: String = ""
## Tinte der Randnotizen, sonst verblasstes Blauschwarz.
var note_color: Color = Color8(36, 40, 62)
## Kennt das Buch frühere Durchgänge (again)? Nur dann wird ein Gedächtnis geführt.
var remembers: bool = false
var hero_name: String = "Held"
var max_hp: int = 10
## 0 = dieses Buch kennt keinen Verstand.
var max_sanity: int = 0
var sanity_name: String = "Verstand"
## Tiefes Meergrün.
var sanity_color: Color = Color(0.02, 0.31, 0.33)
var attributes: Dictionary = {}
var items: Array[String] = []
var pages: Dictionary = {}

var _structure: PackedStringArray = []
var _unknown_keys: PackedStringArray = []
var _numeric_pages: bool = true


static func load_file(path: String) -> Story:
	last_error = ""
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "Datei lässt sich nicht öffnen"
		return null
	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK:
		last_error = "JSON-Fehler in Zeile %d: %s" % [json.get_error_line() + 1, json.get_error_message()]
		return null
	if typeof(json.data) != TYPE_DICTIONARY:
		last_error = "Die Datei muss ein JSON-Objekt {…} enthalten"
		return null
	return from_data(json.data, path.get_base_dir())


## Prüft und übernimmt schon eingelesene Daten; null und last_error wie bei load_file().
static func from_data(data: Dictionary, from_folder: String = "") -> Story:
	last_error = ""
	var story: Story = Story.new()
	story.folder = from_folder
	story._read(data)
	if not story._structure.is_empty():
		last_error = story._structure[0]
		return null
	return story


## Eigenes Coverbild des Buches oder "".
func cover_path() -> String:
	var path: String = folder.path_join(Abook.COVER)
	return path if folder != "" and FileAccess.file_exists(path) else ""


func comic_cover() -> String:
	return folder.path_join("cover.jpg")


func comic_picture(name: String) -> String:
	return folder.path_join("bilder").path_join(name)


## Spuren nach einem bestimmten Ende: Die Endseite geht vor.
func aftermath_of(page_id: String) -> String:
	return page(page_id)["aftermath"] if page(page_id)["aftermath"] != "" else aftermath


func has_page(page_id: String) -> bool:
	return pages.has(page_id)


func page(page_id: String) -> Dictionary:
	return pages[page_id]


## Abschnittsnummer = Seitenzahl; bei nicht-numerischen Namen zählt die Reihenfolge.
func page_number(page_id: String) -> int:
	if _numeric_pages and page_id.is_valid_int():
		return page_id.to_int()
	return pages.keys().find(page_id) + 1


## Fehler, mit denen das Buch nicht spielbar ist.
func errors() -> PackedStringArray:
	var out: PackedStringArray = []
	if sealed and pages.is_empty():
		return out
	if not has_page(start):
		out.append("Startseite „%s“ fehlt" % start)
	if not death_page.is_empty() and not has_page(death_page):
		out.append("Todesseite „%s“ fehlt" % death_page)
	if max_sanity > 0 and madness_page.is_empty():
		out.append("„hero.sanity“ braucht eine Wahnsinnsseite („madness_page“)")
	elif not madness_page.is_empty() and not has_page(madness_page):
		out.append("Wahnsinnsseite „%s“ fehlt" % madness_page)
	for page_id: String in pages:
		for target: String in targets(page_id):
			if not has_page(target):
				out.append("Seite %s verweist auf fehlende Seite „%s“" % [page_id, target])
	return out


## Alle Auffälligkeiten: schwere Fehler zuerst, danach Hinweise für Autoren.
func validate() -> PackedStringArray:
	var out: PackedStringArray = errors()
	out.append_array(_unknown_keys)
	if sealed and pages.is_empty():
		return out
	if not MOODS.has(mood):
		out.append("Unbekannte Stimmung „%s“ (mood)" % mood)
	if not AFTERMATHS.has(aftermath):
		out.append("Unbekannte Nachwirkung „%s“ (aftermath)" % aftermath)
	var reachable: Dictionary = _reachable()
	for page_id: String in pages:
		var data: Dictionary = pages[page_id]
		if not reachable.has(page_id):
			out.append("Seite %s ist unerreichbar" % page_id)
		for hint: String in _extra_hints(data):
			out.append("Seite %s: %s" % [page_id, hint])
		if data["ending"] == "" and _is_dead_end(data["choices"]):
			out.append("Seite %s ist eine (mögliche) Sackgasse" % page_id)
		var illustration: String = data["illustration"]
		if not illustration.is_empty() and (illustration.ends_with("_loop")
				or not illustration_exists(illustration)):
			out.append("Seite %s: Illustration „%s“ fehlt" % [page_id, illustration.get_file()])
		for choice: Dictionary in data["choices"]:
			var check: Dictionary = choice["check"]
			if not check.is_empty() and not attributes.has(check["attribute"]):
				out.append("Seite %s: Probe auf unbekanntes Attribut „%s“" % [page_id, check["attribute"]])
	return out


## Bilder aus dem Buchordner stehen nach dem Laden mit vollem Pfad in den Seiten. Sie werden nie als Ressource geladen.
static func is_own_picture(illustration: String) -> bool:
	return illustration.contains("/")


static func illustration_exists(illustration: String) -> bool:
	return FileAccess.file_exists(illustration) if is_own_picture(illustration) else ResourceLoader.exists(illustration_path(illustration))


static func illustration_path(illustration: String) -> String:
	return "%s/%s.png" % [illustration_dir, illustration]


func targets(page_id: String) -> Array[String]:
	var out: Array[String] = []
	for choice: Dictionary in pages[page_id]["choices"]:
		if choice["phantom"]:
			continue
		var check: Dictionary = choice["check"]
		if check.is_empty():
			out.append(choice["to"])
		else:
			out.append(check["success"])
			out.append(check["failure"])
	return out


func _reachable() -> Dictionary:
	var seen: Dictionary = {}
	var queue: Array[String] = [start]
	if not death_page.is_empty():
		queue.append(death_page)
	if max_sanity > 0:
		queue.append(madness_page)
	while not queue.is_empty():
		var page_id: String = queue.pop_back()
		if seen.has(page_id) or not has_page(page_id):
			continue
		seen[page_id] = true
		queue.append_array(targets(page_id))
	return seen


## Tippfehler und wirkungslose Felder einer Seite.
func _extra_hints(data: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	for field: String in ["ending_label", "aftermath"]:
		if data["ending"] == "" and data[field] != "":
			out.append("„%s“ wirkt nur zusammen mit „ending“" % field)
	if not AFTERMATHS.has(data["aftermath"]):
		out.append("unbekannte Nachwirkung „%s“ (aftermath)" % data["aftermath"])
	if data["sound"] != "" and not GameAudio.PLACES.has(data["sound"]):
		out.append("unbekannter Schauplatz „%s“ (sound)" % data["sound"])
	var texts: Array = [data["text"], data["mad_text"]]
	texts.append_array(data["again"].values())
	for shift: Dictionary in data["shifts"]:
		var from: String = shift["from"]
		if from.contains("\n") or not texts.any(func(text: String) -> bool: return text.contains(from)):
			out.append("„%s“ (shifts) steht in keinem Absatz dieser Seite" % from)
		elif texts.any(func(text: String) -> bool: return text.begins_with(from)) and from.left(2) != shift["to"].left(2):
			out.append("„%s“ (shifts) beginnt mit der Initiale, sie kann sich nicht verwandeln" % from)
	for key: String in data["again"]:
		if key != "any" and (not has_page(key) or pages[key]["ending"] == ""):
			out.append("„%s“ (again) ist keine Seite mit einem Ende" % key)
	for choice: Dictionary in data["choices"]:
		if choice["phantom"] != (choice["phantom_text"] != ""):
			out.append("„phantom“ und „phantom_text“ gehören zusammen")
		if choice["again"] and not choice["phantom"]:
			out.append("„again“ wirkt bei Entscheidungen nur zusammen mit „phantom“")
	if max_sanity == 0:
		var parts: Array = [data]
		for list: String in ["choices", "shifts", "notes"]:
			parts.append_array(data[list])
		for part: Dictionary in parts:
			var requires: Dictionary = part.get("requires", {})
			if part.get("mad_text", "") != "":
				out.append("„mad_text“ wirkt nur mit „hero.sanity“")
			if part.get("effects", {}).get("sanity", 0) != 0 or requires.has("sanity_min") or requires.has("sanity_max"):
				out.append("Angaben zum Verstand (sanity) wirken nur mit „hero.sanity“")
	return out


## Sackgasse: Es gibt eine Mischung aus Gegenständen, Merkmalen und Verstand, bei der keine Wahl offen ist.
func _is_dead_end(choices: Array) -> bool:
	var names: Array[String] = []  # „item:Seil“, „flag:wolf“ …
	var levels: Array[int] = [maxi(max_sanity, 1)]
	var real: Array = choices.filter(func(choice: Dictionary) -> bool: return not choice["phantom"])
	for choice: Dictionary in real:
		var requires: Dictionary = choice["requires"]
		if requires.is_empty():
			return false
		for key: String in requires:
			if key == "sanity_min" or key == "sanity_max":
				for level: int in [int(requires[key]) - 1, int(requires[key]), int(requires[key]) + 1]:
					if level >= 1 and level <= max_sanity and not levels.has(level):
						levels.append(level)
			else:
				var condition: String = "%s:%s" % [key.trim_prefix("not_"), requires[key]]
				if not names.has(condition):
					names.append(condition)
	if real.is_empty() or names.size() > 12:
		return true
	for level: int in levels:
		for owned: int in 1 << names.size():
			if not real.any(func(choice: Dictionary) -> bool: return _is_open(choice["requires"], names, owned, level)):
				return true
	return false


func _is_open(requires: Dictionary, names: Array[String], owned: int, level: int) -> bool:
	for key: String in requires:
		if key == "sanity_min" or key == "sanity_max":
			if max_sanity > 0 and (level < requires[key] if key == "sanity_min" else level > requires[key]):
				return false
			continue
		var has: bool = owned & (1 << names.find("%s:%s" % [key.trim_prefix("not_"), requires[key]])) != 0
		if has == key.begins_with("not_"):
			return false
	return true


func _read(data: Dictionary) -> void:
	if not _fields(data, _BOOK, "Buch"):
		return
	id = data.get("id", "")
	title = data.get("title", "")
	subtitle = data.get("subtitle", "")
	emblem = data.get("emblem", "star")
	sealed = data.get("sealed", false)
	order = int(data.get("order", 0))
	start = data.get("start", "")
	comic = data.get("format", "") == "comic"
	if comic and folder.get_base_dir() != COMIC_DIR:
		_structure.append("Comichefte gibt es nur in %s" % COMIC_DIR)
	elif data.get("format", "") not in ["", "comic"]:
		_structure.append("Unbekanntes Format „%s“" % data["format"])
	death_page = data.get("death_page", "")
	madness_page = data.get("madness_page", "")
	madness_text = data.get("madness_text", madness_text)
	mood = data.get("mood", "")
	aftermath = data.get("aftermath", "")
	note_color = Color.from_string(data.get("note_color", ""), note_color)
	cover_color = Color.from_string(data.get("cover_color", ""), cover_color)
	var id_pattern: RegEx = RegEx.create_from_string("^[A-Za-z0-9_-]+$")
	if id_pattern.search(id) == null:
		_structure.append("„id“ fehlt oder enthält andere Zeichen als A-Z, 0-9, _ und -")
	if title.is_empty():
		_structure.append("„title“ fehlt")
	if sealed and not data.has("pages"):
		return
	_read_hero(data.get("hero", {}))
	@warning_ignore("integer_division")
	mad_at = int(data.get("mad_at", max_sanity / 2))
	var raw_pages: Dictionary = data.get("pages", {})
	if raw_pages.is_empty():
		_structure.append("„pages“ fehlt oder ist leer")
	for page_id: String in raw_pages:
		if not page_id.is_valid_int():
			_numeric_pages = false
		_read_page(page_id, raw_pages[page_id])


func _read_hero(hero: Dictionary) -> void:
	if not _fields(hero, _HERO, "hero"):
		return
	hero_name = hero.get("name", hero_name)
	max_hp = int(hero.get("hp", max_hp))
	if max_hp < 1 or max_hp > 999:
		_structure.append("hero: „hp“ muss zwischen 1 und 999 liegen")
	if hero.has("sanity"):
		max_sanity = int(hero["sanity"])
		if max_sanity < 1 or max_sanity > 99:
			_structure.append("hero: „sanity“ muss zwischen 1 und 99 liegen")
	sanity_name = hero.get("sanity_name", sanity_name)
	sanity_color = Color.from_string(hero.get("sanity_color", ""), sanity_color)
	attributes = _numbers(hero.get("attributes", {}), "hero.attributes")
	items = _strings(hero.get("items", []), "hero.items")


func _read_page(page_id: String, raw: Variant) -> void:
	var where: String = "Seite " + page_id
	if not _fields(raw, _PAGE, where):
		return
	var choices: Array[Dictionary] = []
	for raw_choice: Variant in raw.get("choices", []):
		var choice: Dictionary = _read_choice(raw_choice, "%s, Wahl %d" % [where, choices.size() + 1])
		if choice.is_empty():
			return
		choices.append(choice)
	var ending: String = raw.get("ending", "")
	if not ENDINGS.has(ending):
		_structure.append("%s: „ending“ muss victory, neutral, death oder madness sein" % where)
	var illustration: String = raw.get("illustration", "")
	if comic:
		illustration = comic_picture(illustration + ".jpg")
	elif Abook.is_picture(illustration):
		illustration = folder.path_join(illustration)
	elif illustration.contains("/") or illustration.contains("\\") or illustration.contains(":"):
		_structure.append("%s: „illustration“ darf nur ein Name oder bilder/<name>.png sein" % where)
	pages[page_id] = {
		"title": raw.get("title", ""), "illustration": illustration, "text": raw.get("text", ""),
		"mad_text": raw.get("mad_text", ""), "ending_label": raw.get("ending_label", ""), "aftermath": raw.get("aftermath", ""),
		"sound": raw.get("sound", ""),
		"again": _read_again(raw.get("again", {}), where), "shifts": _read_shifts(raw.get("shifts", []), where),
		"notes": _read_notes(raw.get("notes", []), where), "effects": _read_effects(raw.get("effects", {}), where), "ending": ending, "choices": choices,
		"comic": _read_comic(raw, where) if comic else {},
	}


func _read_comic(page: Dictionary, where: String) -> Dictionary:
	var raw: Dictionary = page.get("comic", {})
	if not _fields(raw, _COMIC, where + ", comic"):
		return {}
	var out: Dictionary = {"options": [], "panels": [], "box": _rect(raw.get("box", []), where), "patch": {},
		"sound": raw.get("sound", ""), "ambience": raw.get("ambience", "")}
	for rect: Variant in raw.get("options", []):
		out["options"].append(_rect(rect, where))
	var wanted: int = 2 if page.get("ending", "") != "" else page.get("choices", []).size()
	if out["options"].size() != wanted:
		_structure.append("%s: „comic“ braucht %d Zeilen in „options“" % [where, wanted])
	for panel: Variant in raw.get("panels", []):
		if not _fields(panel, _PANEL, where + ", panels"):
			return {}
		var quad: PackedVector2Array = [] # schräge Panels: vier Ecken im Uhrzeigersinn
		if panel.has("quad"):
			if panel["quad"].size() != 8 or not panel["quad"].all(func(value: Variant) -> bool: return value is float):
				_structure.append("%s: „quad“ braucht acht Zahlen" % where)
				return {}
			for corner: int in 4:
				quad.append(Vector2(panel["quad"][corner * 2], panel["quad"][corner * 2 + 1]))
		out["panels"].append({"rect": _rect(panel.get("rect", []), where), "quad": quad, "rain": panel.get("rain", 0.0),
			"flash": panel.get("flash", 0.0), "shake": panel.get("shake", 0.0)})
	if raw.has("patch"):
		var patch: Dictionary = raw["patch"]
		if not _fields(patch, _PATCH, where + ", patch") or not patch.has_all(_PATCH.keys()):
			_structure.append("%s: „patch“ braucht %s" % [where, ", ".join(_PATCH.keys())])
			return {}
		var at: Array = patch["at"]
		out["patch"] = patch.merged({"at": _rect(at + [1.0, 1.0], where).position, "picture": comic_picture(patch["picture"] + ".png")}, true)
	return out


func _rect(raw: Variant, where: String) -> Rect2:
	if not raw is Array or raw.size() != 4 or not raw.all(func(value: Variant) -> bool: return value is float):
		_structure.append("%s: ein Rechteck braucht vier Zahlen [x, y, Breite, Höhe]" % where)
		return Rect2()
	return Rect2(raw[0], raw[1], raw[2], raw[3])


func _read_choice(raw: Variant, where: String) -> Dictionary:
	if not _fields(raw, _CHOICE, where):
		return {}
	var requires: Dictionary = raw.get("requires", {})
	var check: Dictionary = raw.get("check", {})
	if not _fields(requires, _REQUIRES, where + ", requires") or not _fields(check, _CHECK, where + ", check"):
		return {}
	var phantom: bool = raw.get("phantom", false)
	remembers = remembers or raw.get("again", false)
	if check.is_empty() and not raw.has("to") and not phantom:
		_structure.append("%s: „to“ oder „check“ fehlt" % where)
	if not check.is_empty():
		if not check.has_all(["attribute", "dc", "success", "failure"]):
			_structure.append("%s: „check“ braucht attribute, dc, success und failure" % where)
			return {}
		check = check.duplicate()
		check["dc"] = int(check["dc"])
		check["win"] = _read_effects(check.get("win", {}), where + ", win")
		check["lose"] = _read_effects(check.get("lose", {}), where + ", lose")
	return {"text": raw.get("text", ""), "mad_text": raw.get("mad_text", ""), "phantom": phantom,
		"phantom_text": raw.get("phantom_text", ""), "again": raw.get("again", false), "to": raw.get("to", ""), "requires": requires,
		"effects": _read_effects(raw.get("effects", {}), where), "check": check}


func _read_again(raw: Dictionary, where: String) -> Dictionary:
	for key: String in raw:
		if typeof(raw[key]) != _S:
			_structure.append("%s, again: „%s“ muss ein Text sein" % [where, key])
			return {}
	remembers = remembers or not raw.is_empty()
	return raw


func _read_shifts(raw: Array, where: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Variant in raw:
		if not _fields(entry, _SHIFT.merged(_REQUIRES), where + ", shifts"):
			return []
		if entry.get("from", "") == "" or not entry.has("to"):
			_structure.append("%s, shifts: „from“ und „to“ sind nötig" % where)
			return []
		out.append({"from": entry["from"], "to": entry["to"]}.merged(_conditions(entry)))
	return out


func _read_notes(raw: Array, where: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Variant in raw:
		if not _fields(entry, _NOTE.merged(_REQUIRES), where + ", notes"):
			return []
		out.append({"text": entry.get("text", "")}.merged(_conditions(entry)))
	return out


## Bedingungen, die direkt im Eintrag stehen: {again, requires}.
func _conditions(raw: Dictionary) -> Dictionary:
	var requires: Dictionary = {}
	for key: String in _REQUIRES:
		if raw.has(key):
			requires[key] = raw[key]
	remembers = remembers or raw.get("again", false)
	return {"again": raw.get("again", false), "requires": requires}


func _read_effects(raw: Dictionary, where: String) -> Dictionary:
	if not _fields(raw, _EFFECTS, where + ", effects"):
		return {}
	return {
		"hp": int(raw.get("hp", 0)),
		"sanity": int(raw.get("sanity", 0)),
		"add_items": _strings(raw.get("add_items", []), where + ", add_items"),
		"remove_items": _strings(raw.get("remove_items", []), where + ", remove_items"),
		"set_flags": _strings(raw.get("set_flags", []), where + ", set_flags"),
		"attributes": _numbers(raw.get("attributes", {}), where + ", attributes"),
	}


func _fields(raw: Variant, schema: Dictionary, where: String) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		_structure.append("%s muss ein Objekt {…} sein" % where)
		return false
	var valid: bool = true
	for key: Variant in raw:
		if not schema.has(key):
			_unknown_keys.append("%s: unbekanntes Feld „%s“" % [where, key])
		elif typeof(raw[key]) != schema[key]:
			_structure.append("%s: „%s“ muss %s sein" % [where, key, _TYPE_NAMES[schema[key]]])
			valid = false
	return valid


func _strings(raw: Array, where: String) -> Array[String]:
	var out: Array[String] = []
	for value: Variant in raw:
		if typeof(value) == TYPE_STRING:
			out.append(value)
		else:
			_structure.append("%s darf nur Texte enthalten" % where)
	return out


func _numbers(raw: Dictionary, where: String) -> Dictionary:
	var out: Dictionary = {}
	for key: String in raw:
		if typeof(raw[key]) == TYPE_FLOAT:
			out[key] = int(raw[key])
		else:
			_structure.append("%s: „%s“ muss eine Zahl sein" % [where, key])
	return out
