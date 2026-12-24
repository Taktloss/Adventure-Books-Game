class_name GameState
extends RefCounted
## Spielstand eines Buches: reine Regeln, keine Darstellung.
## Auf einer Seite gibt es genau die Möglichkeiten aus options(); choose() führt eine davon aus.

const VERSION: int = 1
const ATTRIBUTE_NAMES: Dictionary = {"staerke": "Stärke", "geschick": "Geschick", "verstand": "Verstand",
	"wissen": "Wissen", "mut": "Mut"}
const MAX_NOTES: int = 2
## So viel heilt der Totenkopf (die 20) auf dem Comicwürfel.
const SKULL_HP: int = 3
const REROLL: String = "Glück nutzen: noch einmal würfeln"

var story: Story
var page_id: String = ""
var hp: int = 0
## Nur in Büchern mit story.max_sanity > 0 von Bedeutung.
var sanity: int = 0
## Verstand beim Betreten der Seite (nach ihren Effekten). Nach ihm richten sich Text, Notizen und Verwandlungen,
## damit sich eine offene Seite nicht unter der Hand ändert.
var entry_sanity: int = 0
var mad: bool:
	get:
		return story.max_sanity > 0 and entry_sanity <= story.mad_at
## Beendete Durchgänge vor diesem und die Seite des letzten Endes. Gilt für den ganzen Durchgang.
var runs: int = 0
var last_ending: String = ""
## Name und Gabe des eigenen Helden (siehe Hero); leer = das Buch, wie es geschrieben ist.
var hero_name: String = ""
var gift: String = ""
## Darf ein Glückskind noch eine Probe wiederholen?
var luck: bool = false
var max_hp: int:
	get:
		return story.max_hp + (Hero.EXTRA_HP if gift == "zaeh" else 0)
## Verblasste Scheinwahlen dieser Seite (Nummern aus der Buchdatei); nicht gespeichert.
var faded: Array[int] = []
var attributes: Dictionary = {}
var items: Array[String] = []
var flags: Array[String] = []
## Gewürfelte, noch nicht weitergeblätterte Probe:
## {choice, roll, modifier, dc, attribute, success, to, effects, note}. Leer = keine.
## effects wirken erst beim Weiterblättern.
var pending: Dictionary = {}
## Was beim Betreten der Seite geschah, z. B. "−3 LP" (nur Anzeige).
var changes: Array[String] = []


## memory: Ergebnis von SaveManager.load_memory(), hero: von Hero.for_book().
static func create(from_story: Story, memory: Dictionary = {}, hero: Dictionary = {}) -> GameState:
	var state: GameState = GameState.new()
	state.story = from_story
	state.hero_name = hero.get("name", "")
	state.gift = hero.get("gift", "")
	state.luck = state.gift == "glueck"
	state.hp = state.max_hp
	state.sanity = from_story.max_sanity
	state.runs = memory.get("runs", 0)
	state.last_ending = memory.get("last", "")
	state.attributes = from_story.attributes.duplicate()
	if state.gift == "vielseitig" and not state.attributes.is_empty():
		state.attributes[weakest(from_story)] += 1
	state.items = from_story.items.duplicate()
	state._enter(from_story.start)
	return state


## Schwächste Eigenschaft eines Buches; bei Gleichstand die erste.
static func weakest(from_story: Story) -> String:
	var out: String = ""
	for key: String in from_story.attributes:
		if out == "" or from_story.attributes[key] < from_story.attributes[out]:
			out = key
	return out


static func attribute_name(key: String) -> String:
	return ATTRIBUTE_NAMES.get(key, key.capitalize())


## Natürliche 20 gelingt immer, natürliche 1 nie.
static func check_succeeds(roll: int, modifier: int, dc: int) -> bool:
	if roll == 20:
		return true
	return roll != 1 and roll + modifier >= dc


func page() -> Dictionary:
	return story.page(page_id)


## Verstört geht vor Wiederkehr, Wiederkehr vor dem gewöhnlichen Text.
func page_text() -> String:
	var patch: Dictionary = comic_patch()
	if not patch.is_empty():
		return patch["text"] + "\n\n" + _wording(page())
	var again: Dictionary = page()["again"]
	if runs > 0 and not (mad and page()["mad_text"] != ""):
		if again.has(last_ending):
			return again[last_ending]
		if again.has("any"):
			return again["any"]
	return _wording(page())


## Zusätzlicher Textkasten einer Comicseite für alle, die auf einem bestimmten Weg hierher kamen; {} = keiner.
func comic_patch() -> Dictionary:
	var patch: Dictionary = page()["comic"].get("patch", {})
	return patch if not patch.is_empty() and flags.has(patch["flag"]) else {}


## Notizen am Seitenrand.
func page_notes() -> Array[String]:
	var out: Array[String] = []
	for note: Dictionary in page()["notes"]:
		if out.size() < MAX_NOTES and _applies(note):
			out.append(note["text"])
	return out


## Sätze des gezeigten Textes, die sich beim Lesen verwandeln: {from, to}.
func page_shifts() -> Array[Dictionary]:
	var text: String = page_text()
	var out: Array[Dictionary] = []
	for shift: Dictionary in page()["shifts"]:
		if text.contains(shift["from"]) and _applies(shift):
			out.append({"from": shift["from"], "to": shift["to"]})
	return out


## Möglichkeiten der aktuellen Seite in Anzeigereihenfolge. Jede hat
## {kind, text, to, enabled, reason, check, index}; kind: choice|phantom|continue|reroll|death|madness|restart|close.
## index ist die Nummer der Wahl in der Buchdatei: Verborgene Wahlen (sanity_max) fehlen in der Liste.
## Scheinwahlen (phantom) haben zusätzlich phantom_text; ihr to ist nur Zierde.
func options() -> Array[Dictionary]:
	if not pending.is_empty():
		var after: Array[Dictionary] = [_option("continue", "Weiter", pending["to"])]
		if luck and not pending["success"]:
			after.append(_option("reroll", REROLL, ""))
		return after
	if _is_dying():
		return [_option("death", "Dir schwinden die Sinne …", story.death_page)]
	if _is_going_mad():
		return [_option("madness", story.madness_text, story.madness_page)]
	var out: Array[Dictionary] = []
	var any_enabled: bool = false
	if page()["ending"] == "" and hp > 0:
		var choices: Array = page()["choices"]
		for index: int in choices.size():
			var choice: Dictionary = choices[index]
			if _is_hidden(choice):
				continue
			if choice["phantom"]:
				out.append(_phantom_option(choice, index))
				continue
			var option: Dictionary = _option("choice", _wording(choice), choice["to"])
			option["index"] = index
			option["check"] = choice["check"]
			option["reason"] = _blocked_reason(choice["requires"])
			option["enabled"] = option["reason"] == ""
			any_enabled = any_enabled or option["enabled"]
			out.append(option)
	if not any_enabled:
		out.append(_option("restart", "Neu beginnen", story.start))
		out.append(_option("close", "Das Buch schließen", ""))
	return out


## Lässt eine Scheinwahl verblassen, bis die Seite neu betreten wird; false = da war keine (mehr).
func fade_phantom(index: int) -> bool:
	var available: Array[Dictionary] = options()
	if index < 0 or index >= available.size() or available[index]["kind"] != "phantom" or not available[index]["enabled"]:
		return false
	faded.append(available[index]["index"])
	return true


func needs_roll(index: int) -> bool:
	var available: Array[Dictionary] = options()
	return index >= 0 and index < available.size() and available[index]["enabled"] \
		and not available[index]["check"].is_empty()


## Führt eine Möglichkeit aus. Bei Proben ist roll der Wurf (1-20); das Ergebnis
## steht danach in pending. false = Wahl gab es nicht oder sie ist gesperrt.
func choose(index: int, roll: int = 0) -> bool:
	var available: Array[Dictionary] = options()
	if index < 0 or index >= available.size() or not available[index]["enabled"]:
		return false
	match available[index]["kind"]:
		"continue":
			var earned: Array[String] = _apply(pending["effects"])
			_enter(available[index]["to"], earned)
			return true
		"death", "madness":
			_enter(available[index]["to"])
			return true
		"choice":
			pass
		_:
			return false
	var choice_index: int = available[index]["index"]
	var choice: Dictionary = page()["choices"][choice_index]
	var check: Dictionary = choice["check"]
	if not check.is_empty() and (roll < 1 or roll > 20):
		return false
	var modifier: int = int(attributes.get(check.get("attribute", ""), 0))
	var before: Array[String] = _apply(choice["effects"])
	if hp == 0 and story.has_page(story.death_page):
		_enter(story.death_page, before)
	elif story.max_sanity > 0 and sanity == 0 and story.has_page(story.madness_page):
		_enter(story.madness_page, before)
	elif check.is_empty():
		_enter(choice["to"], before)
	else:
		pending = _resolve_check(choice_index, roll, modifier)
		changes = before
	return true


## Glückskind: wiederholt die misslungene Probe. false = das geht (gerade) nicht.
func reroll(roll: int) -> bool:
	if pending.is_empty() or pending["success"] or not luck or roll < 1 or roll > 20:
		return false
	luck = false
	pending = _resolve_check(pending["choice"], roll, pending["modifier"])
	return true


func met(requires: Dictionary) -> bool:
	return not _above_limit(requires) and _blocked_reason(requires) == ""


## Unabhängige Kopie für die Anzeige: Seiten dürfen sich nicht ändern, wenn das Spiel weiterläuft.
func snapshot() -> GameState:
	var copy: GameState = GameState.new()
	copy.story = story
	copy.page_id = page_id
	copy.hp = hp
	copy.sanity = sanity
	copy.entry_sanity = entry_sanity
	copy.hero_name = hero_name
	copy.gift = gift
	copy.luck = luck
	copy.runs = runs
	copy.last_ending = last_ending
	copy.faded = faded.duplicate()
	copy.attributes = attributes.duplicate()
	copy.items = items.duplicate()
	copy.flags = flags.duplicate()
	copy.pending = pending.duplicate()
	copy.changes = changes.duplicate()
	return copy


func to_dict() -> Dictionary:
	var saved_pending: Dictionary = {}
	if not pending.is_empty():
		saved_pending = {"choice": pending["choice"], "roll": pending["roll"], "modifier": pending["modifier"]}
	var out: Dictionary = {"version": VERSION, "story_id": story.id, "page": page_id, "hp": hp,
		"attributes": attributes.duplicate(), "items": items.duplicate(), "flags": flags.duplicate(),
		"pending": saved_pending, "changes": changes.duplicate()}
	if story.max_sanity > 0:
		out["sanity"] = sanity
		out["entry_sanity"] = entry_sanity
	if hero_name != "" or gift != "":
		out["hero"] = {"name": hero_name, "gift": gift, "luck": luck}
	if story.remembers:
		out["memory"] = {"runs": runs, "last": last_ending}
	return out


## Liefert null, wenn die Daten kaputt sind oder nicht (mehr) zum Buch passen.
static func from_dict(from_story: Story, data: Dictionary) -> GameState:
	if not _is_number(data.get("version")) or int(data["version"]) != VERSION:
		return null
	if not data.get("story_id") is String or data["story_id"] != from_story.id:
		return null
	if not data.get("page") is String or not from_story.has_page(data["page"]):
		return null
	if not _is_number(data.get("hp")) or data["hp"] < 0 or data["hp"] > 9999:
		return null
	if not data.get("attributes") is Dictionary or not data.get("pending") is Dictionary:
		return null
	for key: String in ["items", "flags", "changes"]:
		if not _is_string_list(data.get(key)):
			return null
	var state: GameState = GameState.new()
	state.story = from_story
	state.page_id = data["page"]
	if not state._restore_hero(data.get("hero", {})):
		return null
	state.hp = 0 if state.page()["ending"] == "death" else mini(int(data["hp"]), state.max_hp)
	if not state._restore_sanity(data) or not state._restore_memory(data.get("memory", {})):
		return null
	state.items.assign(data["items"])
	state.flags.assign(data["flags"])
	state.changes.assign(data["changes"])
	state.attributes = from_story.attributes.duplicate()
	for key: Variant in data["attributes"]:
		if not key is String or not _is_number(data["attributes"][key]):
			return null
		state.attributes[key] = int(data["attributes"][key])
	if not data["pending"].is_empty() and not state._restore_pending(data["pending"]):
		return null
	return state


## Ältere Stände kennen die Felder noch nicht: Dann ist der Verstand voll.
func _restore_sanity(data: Dictionary) -> bool:
	if story.max_sanity == 0:
		return true
	var saved: Variant = data.get("sanity", story.max_sanity)
	var saved_entry: Variant = data.get("entry_sanity", saved)
	if not _is_number(saved) or saved < 0 or not _is_number(saved_entry) or saved_entry < 0:
		return false
	sanity = 0 if page()["ending"] == "madness" else int(minf(saved, story.max_sanity))
	entry_sanity = int(minf(saved_entry, story.max_sanity))
	return true


func _restore_hero(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("name", "") is String or not saved.get("gift", "") is String \
			or not Hero.is_gift(saved.get("gift", "")) or not saved.get("luck", false) is bool:
		return false
	hero_name = Hero.clean_name(saved.get("name", ""))
	gift = saved.get("gift", "")
	luck = saved.get("luck", false)
	return true


func _restore_memory(saved: Variant) -> bool:
	if not saved is Dictionary or not _is_number(saved.get("runs", 0)) or not saved.get("last", "") is String:
		return false
	runs = maxi(int(saved.get("runs", 0)), 0)
	last_ending = saved.get("last", "")
	return true


func _restore_pending(data: Dictionary) -> bool:
	for key: String in ["choice", "roll", "modifier"]:
		if not _is_number(data.get(key)):
			return false
	var index: int = int(data["choice"])
	var roll: int = int(data["roll"])
	var choices: Array = page()["choices"]
	if index < 0 or index >= choices.size() or choices[index]["check"].is_empty() or roll < 1 or roll > 20:
		return false
	pending = _resolve_check(index, roll, int(data["modifier"]))
	return true


func _resolve_check(index: int, roll: int, modifier: int) -> Dictionary:
	var check: Dictionary = page()["choices"][index]["check"]
	var success: bool = check_succeeds(roll, modifier, check["dc"])
	var effects: Dictionary = check["win" if success else "lose"]
	if story.comic and roll == 20:
		effects = effects.merged({"hp": effects["hp"] + SKULL_HP}, true)
	var to: String = check["success"] if success else check["failure"]
	if effects["hp"] < 0 and hp + effects["hp"] <= 0 and story.has_page(story.death_page):
		to = story.death_page
	return {"choice": index, "roll": roll, "modifier": modifier, "dc": check["dc"], "attribute": check["attribute"],
		"success": success, "to": to, "effects": effects, "note": check.get("won" if success else "lost", "")}


func _enter(target: String, earlier_changes: Array[String] = []) -> void:
	page_id = target
	pending = {}
	faded.clear()
	changes = earlier_changes + _apply(page()["effects"])
	if page()["ending"] == "death" and hp > 0:
		changes.append("%s LP" % signed(-hp))
		hp = 0
	if page()["ending"] == "madness" and sanity > 0:
		changes.append("%s %s" % [signed(-sanity), story.sanity_name])
		sanity = 0
	entry_sanity = sanity


func _is_dying() -> bool:
	return hp == 0 and page_id != story.death_page and not page()["ending"] in ["death", "madness"] and story.has_page(story.death_page)


## Der Tod geht vor, und wer schon am Ende ist, kommt nirgends mehr hin.
func _is_going_mad() -> bool:
	return story.max_sanity > 0 and sanity == 0 and page_id != story.madness_page and page_id != story.death_page \
		and not page()["ending"] in ["death", "madness"] and story.has_page(story.madness_page)


## Seiten und Wahlen können für Verstörte anders lauten.
func _wording(part: Dictionary) -> String:
	return part["mad_text"] if mad and part["mad_text"] != "" else part["text"]


## Wahlen für Verstörte verrät das Buch vorher nicht; Scheinwahlen erscheinen nie gesperrt.
func _is_hidden(choice: Dictionary) -> bool:
	if _above_limit(choice["requires"]):
		return true
	return choice["phantom"] and (not met(choice["requires"]) or (choice["again"] and runs == 0))


func _above_limit(requires: Dictionary) -> bool:
	return story.max_sanity > 0 and requires.has("sanity_max") and sanity > requires["sanity_max"]


## Gelten die Bedingungen einer Notiz oder Verwandlung? Für den Verstand zählt der Wert beim Betreten.
func _applies(entry: Dictionary) -> bool:
	var requires: Dictionary = entry["requires"].duplicate()
	var low: float = requires.get("sanity_min", 0)
	var high: float = requires.get("sanity_max", INF)
	requires.erase("sanity_min")
	requires.erase("sanity_max")
	return (runs > 0 or not entry["again"]) and _blocked_reason(requires) == "" \
		and (story.max_sanity == 0 or (entry_sanity >= low and entry_sanity <= high))


## Nennt zur Tarnung eine Seite, zu der von hier keine echte Wahl führt.
func _phantom_option(choice: Dictionary, index: int) -> Dictionary:
	var gone: bool = faded.has(index)
	var real: Array[String] = story.targets(page_id)
	var decoys: Array = story.pages.keys().filter(func(other: String) -> bool: return other != page_id and not real.has(other))
	var harmless: Array = decoys.filter(func(other: String) -> bool: return story.page(other)["ending"] == "")
	if not harmless.is_empty():
		decoys = harmless
	var decoy: String = "" if gone or decoys.is_empty() else decoys[hash("%s/%d" % [page_id, index]) % decoys.size()]
	var out: Dictionary = _option("phantom", choice["phantom_text"] if gone else _wording(choice), decoy)
	out["enabled"] = not gone
	out["index"] = index
	out["phantom_text"] = choice["phantom_text"]
	return out


func _apply(effects: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if effects.is_empty():
		return out
	var new_hp: int = clampi(hp + int(effects["hp"]), 0, max_hp)
	if new_hp != hp:
		out.append("%s LP" % signed(new_hp - hp))
		hp = new_hp
	var new_sanity: int = clampi(sanity + int(effects["sanity"]), 0, story.max_sanity)
	if new_sanity != sanity:
		out.append("%s %s" % [signed(new_sanity - sanity), story.sanity_name])
		sanity = new_sanity
	for key: String in effects["attributes"]:
		attributes[key] = int(attributes.get(key, 0)) + int(effects["attributes"][key])
		out.append("%s %s" % [attribute_name(key), signed(effects["attributes"][key])])
	for item: String in effects["remove_items"]:
		if items.has(item):
			items.erase(item)
			out.append("%s verloren" % item)
	for item: String in effects["add_items"]:
		if not items.has(item):
			items.append(item)
			out.append("%s erhalten" % item)
	for flag: String in effects["set_flags"]:
		if not flags.has(flag):
			flags.append(flag)
	return out


static func signed(value: int) -> String:
	return "−%d" % -value if value < 0 else "+%d" % value


func _blocked_reason(requires: Dictionary) -> String:
	if requires.has("item") and not items.has(requires["item"]):
		return "Dir fehlt: %s" % requires["item"]
	if requires.has("not_item") and items.has(requires["not_item"]):
		return "Nicht möglich mit: %s" % requires["not_item"]
	if requires.has("flag") and not flags.has(requires["flag"]):
		return "Dafür fehlt dir etwas aus deiner bisherigen Reise"
	if requires.has("not_flag") and flags.has(requires["not_flag"]):
		return "Dieser Weg steht dir nicht mehr offen"
	if story.max_sanity > 0 and requires.has("sanity_min") and sanity < requires["sanity_min"]:
		return "Dafür bleibt dir zu wenig %s" % story.sanity_name
	return ""


static func _option(kind: String, text: String, to: String) -> Dictionary:
	return {"kind": kind, "text": text, "to": to, "enabled": true, "reason": "", "check": {}, "index": -1}


static func _is_number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))


static func _is_string_list(value: Variant) -> bool:
	return value is Array and value.all(func(entry: Variant) -> bool: return entry is String)
