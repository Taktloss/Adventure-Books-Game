class_name BookDraft
extends RefCounted
## Ein Buch in Bearbeitung. Gearbeitet wird direkt auf den Rohdaten von book.json: Felder, die der Editor nicht
## kennt, bleiben dadurch unverändert.

signal changed

const NEW_PAGE_TITLE: String = "Neue Seite"
## Darunter wird der Lesetext mühsam klein.
const SMALL_FONT: int = 34

var id: String
var folder: String
var data: Dictionary
## Seite -> Ergebnis von measure().
var _measured: Dictionary = {}


func _init(book_id: String, book_folder: String, raw: Dictionary) -> void:
	id = book_id
	folder = book_folder
	data = raw


## Leer, wenn sich die Daten bearbeiten lassen, sonst der Grund.
func blocked_by() -> String:
	var whole: Story = story()
	if whole == null:
		return Story.last_error
	return "Das Buch hat keine Seiten." if whole.pages.is_empty() else ""


#region Lesen und Setzen

func value(target: Dictionary, path: String, fallback: Variant) -> Variant:
	var at: Variant = target
	for key: String in path.split("/", true, 1):
		if not at is Dictionary or not at.has(key):
			return fallback
		at = at[key]
	return at


## Setzt target["a"]["b"] für den Pfad "a/b". Der Wert empty löscht das Feld, leere Hüllen verschwinden mit.
func put(target: Dictionary, path: String, new_value: Variant, empty: Variant = null) -> void:
	var keys: PackedStringArray = path.split("/", true, 1)
	var last: String = keys[keys.size() - 1]
	if keys.size() == 1:
		_set_or_erase(target, last, new_value, empty)
	else:
		var inner: Dictionary = target.get(keys[0], {})
		_set_or_erase(inner, last, new_value, empty)
		if inner.is_empty():
			target.erase(keys[0])
		else:
			target[keys[0]] = inner
	changed.emit()


static func _set_or_erase(target: Dictionary, key: String, new_value: Variant, empty: Variant) -> void:
	if typeof(new_value) == typeof(empty) and new_value == empty:
		target.erase(key)
	else:
		target[key] = new_value


static func to_list(text: String) -> Array:
	return Array(text.split(",", false)).map(func(part: String) -> String: return part.strip_edges()) \
		.filter(func(part: String) -> bool: return part != "")

#endregion


#region Held

func hero() -> Dictionary:
	if not data.has("hero"):
		data["hero"] = {}
	return data["hero"]


func attributes() -> Dictionary:
	return value(data, "hero/attributes", {})


## Ändert Name und Wert; Proben, die das Attribut benutzen, ziehen mit. false = Name leer oder vergeben.
func set_attribute(key: String, label: String, new_value: int) -> bool:
	var new_key: String = _attribute_key(label)
	if new_key == "" or (new_key != key and attributes().has(new_key)):
		return false
	var out: Dictionary = {}
	for name: String in attributes():
		out[new_key if name == key else name] = new_value if name == key else attributes()[name]
	if not attributes().has(key):
		out[new_key] = new_value
	hero()["attributes"] = out
	if new_key != key:
		_rename_attribute(key, new_key)
	changed.emit()
	return true


func remove_attribute(key: String) -> void:
	attributes().erase(key)
	changed.emit()


static func _attribute_key(label: String) -> String:
	var known: Variant = GameState.ATTRIBUTE_NAMES.find_key(label.strip_edges())
	return known if known != null else label.strip_edges()


func _rename_attribute(from: String, to: String) -> void:
	for page: Dictionary in pages().values():
		var parts: Array = [page]
		parts.append_array(choices(page))
		for part: Dictionary in parts:
			if value(part, "check/attribute", "") == from:
				part["check"]["attribute"] = to
			var bonus: Dictionary = value(part, "effects/attributes", {})
			if bonus.has(from):
				bonus[to] = bonus[from]
				bonus.erase(from)

#endregion


#region Seiten

func pages() -> Dictionary:
	return data["pages"]


func page_ids() -> Array[String]:
	var out: Array[String] = []
	out.assign(pages().keys())
	if out.all(func(page_id: String) -> bool: return page_id.is_valid_int()):
		out.sort_custom(func(a: String, b: String) -> bool: return a.to_int() < b.to_int())
	return out


func page_label(page_id: String) -> String:
	if not pages().has(page_id):
		return "Seite %s (fehlt)" % page_id if page_id != "" else "Bitte wählen"
	var title: String = pages()[page_id].get("title", "")
	return "%s · %s" % [page_id, title if title != "" else "(ohne Titel)"]


func add_page() -> String:
	var number: int = 1
	for page_id: String in pages():
		number = maxi(number, page_id.to_int() + 1)
		for target: String in _targets(pages()[page_id]):
			number = maxi(number, target.to_int() + 1) # nicht still an alte Verweise hängen
	pages()[str(number)] = {"title": NEW_PAGE_TITLE, "text": ""}
	changed.emit()
	return str(number)


## Verweise bleiben stehen und erscheinen beim Prüfen als fehlende Seite.
func remove_page(page_id: String) -> bool:
	if pages().size() < 2 or page_id == data.get("start", ""):
		return false
	pages().erase(page_id)
	changed.emit()
	return true


## Seiten, von denen aus es zu dieser geht.
func pages_leading_to(page_id: String) -> Array[String]:
	return page_ids().filter(func(other: String) -> bool: return _targets(pages()[other]).has(page_id))


static func _targets(page: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for choice: Dictionary in page.get("choices", []):
		for key: String in ["success", "failure"]:
			if choice.get("check", {}).has(key):
				out.append(choice["check"][key])
		if choice.has("to"):
			out.append(choice["to"])
	return out

#endregion


#region Entscheidungen

static func choices(page: Dictionary) -> Array:
	return page.get("choices", [])


func add_choice(page: Dictionary) -> void:
	if not page.has("choices"):
		page["choices"] = []
	page["choices"].append({"text": "", "to": ""})
	changed.emit()


func remove_choice(page: Dictionary, index: int) -> void:
	page["choices"].remove_at(index)
	if page["choices"].is_empty():
		page.erase("choices")
	changed.emit()


func move_choice(page: Dictionary, index: int, by: int) -> void:
	var other: int = index + by
	if other >= 0 and other < page["choices"].size():
		var moved: Dictionary = page["choices"][index]
		page["choices"][index] = page["choices"][other]
		page["choices"][other] = moved
		changed.emit()


## Eine Scheinwahl führt nirgends hin. Ziel oder Probe bleiben für den Rückweg gespeichert.
func set_phantom(choice: Dictionary, on: bool) -> void:
	if on:
		choice["phantom"] = true
		choice["phantom_text"] = "Da ist nichts."
	else:
		for key: String in ["phantom", "phantom_text", "again"]:
			choice.erase(key)
		if not choice.has("to") and not choice.has("check"):
			choice["to"] = ""
	changed.emit()


func set_check(choice: Dictionary, on: bool) -> void:
	if on:
		var target: String = choice.get("to", "")
		choice.erase("to")
		choice["check"] = {"attribute": attributes().keys()[0] if not attributes().is_empty() else "", "dc": 12, "success": target, "failure": ""}
	else:
		choice["to"] = value(choice, "check/success", "")
		choice.erase("check")
	changed.emit()

#endregion


#region Besondere Effekte

func has_sanity() -> bool:
	return int(value(data, "hero/sanity", 0)) > 0


## Alle Fassungen des Textes einer Seite.
static func texts_of(page: Dictionary) -> Array:
	return [page.get("text", ""), page.get("mad_text", "")] + page.get("again", {}).values()


## Sätze aus allen Fassungen, wörtlich und jeder nur einmal.
static func sentences(page: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var pattern: RegEx = RegEx.create_from_string("\\S.*?[.!?…]+[\"“”«»‘’]*(?=\\s|$)|\\S.*")
	for text: String in texts_of(page):
		for paragraph: String in text.split("\n", false):
			for found: RegExMatch in pattern.search_all(paragraph):
				var sentence: String = found.get_string().strip_edges()
				if not out.has(sentence):
					out.append(sentence)
	return out


## Steht der Satz noch in einer Fassung des Textes?
static func is_placed(page: Dictionary, sentence: String) -> bool:
	return sentence != "" and texts_of(page).any(func(text: String) -> bool: return text.contains(sentence))


func add_entry(page: Dictionary, list: String, entry: Dictionary) -> void:
	if not page.has(list):
		page[list] = []
	page[list].append(entry)
	changed.emit()


func remove_entry(page: Dictionary, list: String, index: int) -> void:
	page[list].remove_at(index)
	if page[list].is_empty():
		page.erase(list)
	changed.emit()


static func count_effects(page: Dictionary) -> int:
	var out: int = page.get("shifts", []).size() + page.get("notes", []).size() + page.get("again", {}).size()
	for key: String in ["mad_text", "ending_label", "aftermath", "sound"]:
		out += int(page.get(key, "") != "")
	return out + int(page.get("effects", {}).has("set_flags"))


static func count_choice_effects(choice: Dictionary) -> int:
	var out: int = int(choice.get("phantom", false)) + int(choice.get("again", false)) + int(choice.get("mad_text", "") != "")
	for key: String in choice.get("requires", {}):
		out += int(key != "item" or choice.get("phantom", false))
	return out + int(choice.get("effects", {}).has("set_flags"))


func endings() -> Array[String]:
	return page_ids().filter(func(page_id: String) -> bool: return pages()[page_id].get("ending", "") != "")


## Ändert sich im Buch etwas ab dem zweiten Durchgang?
func remembers() -> bool:
	for page: Dictionary in pages().values():
		var parts: Array = page.get("shifts", []) + page.get("notes", []) + choices(page)
		if not page.get("again", {}).is_empty() or parts.any(func(part: Dictionary) -> bool: return part.get("again", false)):
			return true
	return false

#endregion


#region Prüfen

## Meldungen von Story nennen Feldnamen; hier stehen dieselben Hinweise in Alltagssprache.
const _PLAIN: Array = [
	["„ending_label“ wirkt nur.*", "Die eigene Beschriftung wirkt nur auf Seiten mit einem Ende"],
	["„aftermath“ wirkt nur.*", "Spuren auf dem Tisch wirken nur auf Seiten mit einem Ende"],
	["„(.*)“ \\(shifts\\) steht in.*", "Der Satz „$1“ soll sich verwandeln, steht aber nicht mehr im Text"],
	["„(.*)“ \\(shifts\\) beginnt.*", "„$1“ beginnt mit dem verzierten Anfangsbuchstaben. Beide Fassungen müssen mit denselben zwei Zeichen anfangen"],
	["„(.*)“ \\(again\\) ist keine.*", "Es gibt einen Text für den zweiten Durchgang nach Seite $1, aber dort endet das Buch nicht"],
	["„phantom“ und „phantom_text“.*", "Eine Scheinwahl braucht den Text, zu dem sie zerläuft"],
	["„again“ wirkt bei.*", "„Erst ab dem zweiten Durchgang“ wirkt bei Entscheidungen nur, wenn sie Scheinwahlen sind"],
	["„mad_text“ wirkt.*", "Texte für Verstörte wirken nur in Büchern mit Verstand"],
	["Angaben zum Verstand.*", "Bedingungen und Folgen mit Verstand wirken nur, wenn das Buch Verstand benutzt"],
	["„hero.sanity“ braucht.*", "Ein Buch mit Verstand braucht eine Seite bei 0 Verstand (siehe Buchdaten)"],
]


func story() -> Story:
	return Story.from_data(Abook.normalized(data), folder)


## Alles, was auffällt: {text, page ("" = Buchdaten), severe}. severe = so ist das Buch nicht spielbar.
func problems() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var whole: Story = story()
	if whole == null:
		_note(out, Story.last_error, true)
		return out
	var errors: PackedStringArray = whole.errors()
	for text: String in whole.validate():
		_note(out, text, errors.has(text))
	var package: String = Abook.check_book(Abook.normalized(data), _files())
	if package != "" and not errors.has(package):
		_note(out, package, true)
	var flags: Array = []
	var given: Array = data.get("hero", {}).get("items", []).duplicate()
	for page: Dictionary in pages().values():
		for part: Dictionary in [page] + choices(page):
			given.append_array(value(part, "effects/add_items", []))
			flags.append_array(value(part, "effects/set_flags", []))
	for page_id: String in page_ids():
		var page: Dictionary = pages()[page_id]
		if page.get("text", "").strip_edges() == "":
			_note(out, "Seite %s hat noch keinen Text" % page_id, false)
		for index: int in choices(page).size():
			var choice: Dictionary = page["choices"][index]
			if choice.get("text", "").strip_edges() == "":
				_note(out, "Seite %s: Entscheidung %d hat keinen Text" % [page_id, index + 1], false)
			var item: String = value(choice, "requires/item", "")
			if item != "" and not given.has(item):
				_note(out, "Seite %s: „%s“ wird verlangt, ist aber nirgends zu finden" % [page_id, item], false)
		_check_effects(out, page_id, page, flags)
		if errors.is_empty():
			_check_layout(out, whole, page_id)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["severe"] and not b["severe"])
	return out


func is_playable() -> bool:
	return Abook.check_book(Abook.normalized(data), _files()) == ""


func _files() -> Array[String]:
	return Abook.pictures_of(data).filter(func(name: String) -> bool: return FileAccess.file_exists(folder.path_join(name)))


static func _note(out: Array[Dictionary], text: String, severe: bool) -> void:
	var found: RegExMatch = RegEx.create_from_string("^Seite ([^ :,]+)").search(text)
	for pair: Array in _PLAIN:
		text = RegEx.create_from_string(pair[0]).sub(text, pair[1])
	out.append({"text": text.replace("Seite „“", "Seite (noch keine gewählt)"), "page": found.get_string(1) if found != null else "", "severe": severe})


## Bedingungen, Notizen und Verwandlungen, die so nichts bewirken.
func _check_effects(out: Array[Dictionary], page_id: String, page: Dictionary, flags: Array) -> void:
	var conditions: Array = page.get("notes", []) + page.get("shifts", [])
	conditions.append_array(choices(page).map(func(choice: Dictionary) -> Dictionary: return choice.get("requires", {})))
	var sanity: int = int(value(data, "hero/sanity", 0))
	for entry: Dictionary in conditions:
		for key: String in ["item", "not_item", "flag", "not_flag"]:
			if entry.has(key) and entry[key].strip_edges() == "":
				_note(out, "Seite %s: Eine Bedingung ist noch leer" % page_id, false)
		if entry.get("flag", "") != "" and not flags.has(entry["flag"]):
			_note(out, "Seite %s: Das Merkzeichen „%s“ wird verlangt, aber nirgends gesetzt" % [page_id, entry["flag"]], false)
		if sanity > 0 and entry.get("sanity_min", 0) > sanity:
			_note(out, "Seite %s: So viel Verstand (%d) kann der Held nie haben" % [page_id, int(entry["sanity_min"])], false)
	for shift: Dictionary in page.get("shifts", []):
		if shift["to"].strip_edges() in ["", shift["from"]]:
			_note(out, "Seite %s: „%s“ braucht noch den Satz, in den er sich verwandelt" % [page_id, shift["from"]], false)
	for note: Dictionary in page.get("notes", []):
		if note.get("text", "").strip_edges() == "":
			_note(out, "Seite %s: Eine Randnotiz ist noch leer" % page_id, false)
	for key: String in page.get("again", {}):
		if page["again"][key].strip_edges() == "":
			_note(out, "Seite %s: Ein Text für den zweiten Durchgang ist noch leer" % page_id, false)


## Seiten, die seit der letzten Änderung noch nicht zur Probe gesetzt wurden. Leer, solange das Buch nicht spielbar ist.
func unmeasured() -> Array[String]:
	var whole: Story = story()
	if whole == null or not whole.errors().is_empty():
		return []
	return page_ids().filter(func(page_id: String) -> bool:
		return not _measured.has(page_id) or _measured[page_id]["key"] != _layout_key(whole, page_id))


## Alles, wovon der Satz einer Seite abhängt.
static func _layout_key(whole: Story, page_id: String) -> int:
	return hash([whole.page(page_id), whole.targets(page_id).map(whole.page_number), whole.page_number(page_id), whole.title, whole.emblem,
		whole.mood, whole.hero_name, whole.max_hp, whole.max_sanity, whole.mad_at, whole.sanity_name, whole.attributes, whole.items,
		whole.death_page, whole.madness_page, whole.madness_text])


## Setzt die Seite zur Probe, falls sie sich geändert hat: {key, small (Schrift wird klein), full (kein Platz für Notizen)}.
func measure(whole: Story, page_id: String) -> Dictionary:
	var key: int = _layout_key(whole, page_id)
	if not _measured.has(page_id) or _measured[page_id]["key"] != key:
		_measured[page_id] = _set_page(whole, page_id)
		_measured[page_id]["key"] = key
	return _measured[page_id]


func _check_layout(out: Array[Dictionary], whole: Story, page_id: String) -> void:
	var result: Dictionary = measure(whole, page_id)
	if result["small"]:
		_note(out, "Seite %s: sehr viel Text, die Schrift wird klein" % page_id, false)
	if result["full"]:
		_note(out, "Seite %s: Für die Randnotizen ist kein Platz, kürze sie oder den Text" % page_id, false)


## Für neue Leser, für Verstörte und für jeden Text ab dem zweiten Durchgang.
static func _set_page(whole: Story, page_id: String) -> Dictionary:
	var memories: Array[Dictionary] = [{}]
	for key: String in whole.page(page_id)["again"]:
		memories.append({"runs": 1, "last": key})
	var small: bool = false
	var full: bool = false
	for memory: Dictionary in memories:
		for sanity: int in ([whole.max_sanity] if whole.max_sanity == 0 else [whole.max_sanity, 1]):
			var state: GameState = GameState.create(whole, memory)
			state.page_id = page_id
			state.hp = whole.max_hp
			state.sanity = sanity
			state.entry_sanity = sanity
			var page: RightPage = RightPage.new()
			page.setup(state)
			small = small or page.font_size < SMALL_FONT
			full = full or page.note_rects().size() < state.page_notes().size()
			page.free()
	return {"small": small, "full": full}

#endregion
