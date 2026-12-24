class_name Narration
extends RefCounted
## Zerlegt, was vorzulesen ist, in Stücke, für die es Aufnahmen gibt. all_of() und menu() zählen alle Stücke auf;
## tools/stimme/ nimmt genau diese auf. Ein Stück wird an seinem Wortlaut wiedererkannt: Ändert sich der Text,
## fehlt die Aufnahme, und die Sprachausgabe des Systems springt ein.

const ONES: PackedStringArray = ["null", "eins", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun", "zehn", "elf",
	"zwölf", "dreizehn", "vierzehn", "fünfzehn", "sechzehn", "siebzehn", "achtzehn", "neunzehn"]
const TENS: PackedStringArray = ["", "", "zwanzig", "dreißig", "vierzig", "fünfzig", "sechzig", "siebzig", "achtzig", "neunzig"]
const MAX_OPTIONS: int = 6
const TABLE_HINT: String = "Wähle ein Buch mit den Zifferntasten."
const TITLE_HINT: String = "Hauptmenü. Die Pfeiltasten wählen, Enter bestätigt."
const ENABLED_HINT: String = "Vorlesen ist an."
const SEALED: String = "Versiegelt."


static func key(part: String) -> String:
	return part.md5_text().left(12)


## 0 bis 199 in Worten.
static func number(value: int) -> String:
	if value >= 100:
		return "hundert" + (number(value - 100) if value > 100 else "")
	if value < 20:
		return ONES[value]
	var one: int = value % 10
	return TENS[value / 10] if one == 0 else ("ein" if one == 1 else ONES[one]) + "und" + TENS[value / 10]


## Ganze Seite: Ergebnis einer Probe oder Text, Notizen, Veränderungen; dann die nummerierten Entscheidungen.
static func page(game: GameState) -> Array[String]:
	var out: Array[String] = []
	if game.pending.is_empty():
		out.append(_heading(game.page()["title"]))
		var patch: Dictionary = game.comic_patch()
		if patch.is_empty():
			out.append(game.page_text())
		else:
			out.append(patch["text"])
			out.append(game.page()["text"])
		for note: String in game.page_notes():
			out.append(_note(note))
		for change: String in game.changes:
			out.append(_change(change))
	else:
		out.append(_rolled(game.pending["roll"]))
		out.append(_total(game.pending["roll"] + game.pending["modifier"]))
		out.append(_verdict(game.pending["success"]))
		if game.pending["note"] != "":
			out.append(game.pending["note"])
	var options: Array[Dictionary] = game.options()
	if options[0]["kind"] == "restart":
		out.append("Ende.")
	for index: int in options.size():
		var option: Dictionary = options[index]
		out.append(digit(index + 1))
		out.append(_line(option["text"]))
		if not option["check"].is_empty():
			var attribute: String = option["check"]["attribute"]
			out.append(_check(attribute, int(game.attributes.get(attribute, 0)), option["check"]["dc"]))
		if option["reason"] != "":
			out.append(_locked(option["reason"]))
	return out


static func table(stories: Array[Story], sealed: Array[bool]) -> Array[String]:
	var out: Array[String] = [TABLE_HINT]
	for index: int in stories.size():
		out.append(digit(index + 1))
		out.append(_line(stories[index].title))
		if sealed[index]:
			out.append(SEALED)
	return out


static func sealed_hint(needed: Story) -> String:
	return "Dieses Buch ist versiegelt. Erreiche erst ein Ende in „%s“." % needed.title


## Dialog mit zwei Antworten.
static func dialog(hint: String, first: String, second: String) -> Array[String]:
	return [hint, digit(1), _line(first), digit(2), _line(second)]


static func setting(spec: Dictionary, value: String) -> Array[String]:
	return [_line(spec["label"]), _line(value), spec["hint"]]


static func button(text: String) -> String:
	return _line(text.trim_prefix("1.").trim_prefix("2.").strip_edges())


static func keepsake(id: String) -> Array[String]:
	return [_line(Keepsakes.find(id)["title"]), Keepsakes.find(id)["text"]]


static func digit(value: int) -> String:
	return number(value).capitalize() + ":"


## Jedes Stück, das page() in diesem Buch liefern kann.
static func all_of(story: Story) -> Array[String]:
	var found: Dictionary = {}
	var probe: GameState = GameState.create(story)
	var bonus: Dictionary = _bonus_ranges(story)
	var has_check: bool = false
	for id: String in story.pages:
		var page_data: Dictionary = story.page(id)
		found[_heading(page_data["title"])] = true
		for text: String in [page_data["text"], page_data["mad_text"], page_data["comic"].get("patch", {}).get("text", "")] + page_data["again"].values():
			if text != "":
				found[text] = true
		for note: Dictionary in page_data["notes"]:
			found[_note(note["text"])] = true
		var effects: Array[Dictionary] = [page_data["effects"]]
		for choice: Dictionary in page_data["choices"]:
			effects.append(choice["effects"])
			for text: String in [choice["text"], choice["mad_text"], choice["phantom_text"]]:
				if text != "":
					found[_line(text)] = true
			if not choice["check"].is_empty():
				has_check = true
				effects.append_array([choice["check"]["win"], choice["check"]["lose"]])
				for note: String in ["won", "lost"]:
					if choice["check"].get(note, "") != "":
						found[choice["check"][note]] = true
				var attribute: String = choice["check"]["attribute"]
				var limits: Array = bonus.get(attribute, [0, 0])
				for value: int in range(limits[0], limits[1] + 1):
					found[_check(attribute, value, choice["check"]["dc"])] = true
			for reason: String in _reasons(probe, choice["requires"]):
				found[_locked(reason)] = true
		for entry: Dictionary in effects:
			_add_changes(found, entry, story)
	for text: String in [GameState.REROLL, "Weiter", "Dir schwinden die Sinne …", story.madness_text, "Neu beginnen", "Das Buch schließen"]:
		found[_line(text)] = true
	found["Ende."] = true
	for value: int in range(1, MAX_OPTIONS + 1):
		found[digit(value)] = true
	if has_check:
		var low: int = 0
		var high: int = 0
		for limits: Array in bonus.values():
			low = mini(low, limits[0])
			high = maxi(high, limits[1])
		for roll: int in range(1, 21):
			found[_rolled(roll)] = true
		for total: int in range(1 + low, 21 + high):
			found[_total(total)] = true
		if story.comic:
			for gain: int in range(1, GameState.SKULL_HP + 1):
				found[_change("+%d LP" % gain)] = true
		found[_verdict(true)] = true
		found[_verdict(false)] = true
	# Ein Ende nimmt, was noch übrig ist.
	for loss: int in range(1, story.max_hp + (0 if story.comic else Hero.EXTRA_HP) + 1):
		found[_change("%s LP" % GameState.signed(-loss))] = true
	for loss: int in range(1, story.max_sanity + 1):
		found[_change("%s %s" % [GameState.signed(-loss), story.sanity_name])] = true
	var out: Array[String] = []
	out.assign(found.keys())
	return out


## Alles außerhalb der Bücher: Tisch, Hinweise und Einstellungen. buttons: Aufschriften der Knöpfe.
static func menu(stories: Array[Story], buttons: Array[String]) -> Array[String]:
	var found: Dictionary = {TABLE_HINT: true, TITLE_HINT: true, ENABLED_HINT: true, SEALED: true}
	for value: int in range(1, MAX_OPTIONS + 1):
		found[digit(value)] = true
	for story: Story in stories:
		found[_line(story.title)] = true
		found[sealed_hint(story)] = true
	for spec: Dictionary in GameSettings.SPECS.values():
		var values: Array[String] = []
		if spec.has("options"):
			values.assign(spec["options"].map(func(option: Array) -> String: return option[1]))
		else:
			for step: int in roundi((spec["max"] - spec["min"]) / spec["step"]) + 1:
				values.append("%d %%" % roundi((spec["min"] + step * spec["step"]) * 100.0))
		for value: String in values:
			for part: String in setting(spec, value):
				found[part] = true
	for id: String in Keepsakes.ORDER:
		for part: String in keepsake(id):
			found[part] = true
	for text: String in buttons:
		found[button(text)] = true
	var out: Array[String] = []
	out.assign(found.keys())
	return out


static func _heading(title: String) -> String:
	return _line(title)


static func _line(text: String) -> String:
	return text if text != "" and text.right(1) in [".", "!", "?", "…", "“"] else text + "."


static func _note(text: String) -> String:
	return "Am Rand steht: " + text


static func _locked(reason: String) -> String:
	return "Gesperrt. %s" % _line(reason)


static func _check(attribute: String, bonus: int, dc: int) -> String:
	return "Probe auf %s, %s %s, gegen Schwierigkeitsgrad %s." % [GameState.attribute_name(attribute),
		"minus" if bonus < 0 else "plus", number(absi(bonus)), number(dc)]


static func _rolled(roll: int) -> String:
	return "Der Würfel zeigt %s." % number(roll)


static func _total(value: int) -> String:
	return "Zusammen %s%s." % ["minus " if value < 0 else "", number(absi(value))]


static func _verdict(success: bool) -> String:
	return "Geglückt!" if success else "Misslungen!"


## change: Eintrag aus GameState.changes, z. B. "−3 LP", "Mut +1" oder "Spaten verloren".
static func _change(change: String) -> String:
	var words: PackedStringArray = change.split(" ")
	for index: int in [0, words.size() - 1]:
		var amount: String = words[index].replace("−", "-")
		if amount.is_valid_int() and amount.left(1) in ["+", "-"]:
			var value: int = absi(amount.to_int())
			words[index] = "%s %s" % ["minus" if amount.begins_with("-") else "plus", number(value)]
			if change.ends_with(" LP"):
				words[0] = words[0] if value > 1 else words[0].left(-1)
				words[-1] = "Lebenspunkte" if value > 1 else "Lebenspunkt"
			break
	var text: String = " ".join(words)
	return text.left(1).to_upper() + text.substr(1) + "."


static func _add_changes(found: Dictionary, effects: Dictionary, story: Story) -> void:
	if effects.is_empty():
		return
	for gain: int in range(1, int(effects["hp"]) + 1):
		found[_change("+%d LP" % gain)] = true
	for gain: int in range(1, int(effects["sanity"]) + 1):
		found[_change("+%d %s" % [gain, story.sanity_name])] = true
	for attribute: String in effects["attributes"]:
		found[_change("%s %s" % [GameState.attribute_name(attribute), GameState.signed(int(effects["attributes"][attribute]))])] = true
	for item: String in effects["remove_items"]:
		found[_change("%s verloren" % item)] = true
	for item: String in effects["add_items"]:
		found[_change("%s erhalten" % item)] = true


## Kleinster und größter Bonus je Eigenschaft, der sich im Buch ansammeln kann.
static func _bonus_ranges(story: Story) -> Dictionary:
	var out: Dictionary = {}
	for attribute: String in story.attributes:
		var extra: int = int(not story.comic and attribute == GameState.weakest(story)) # Gabe „Vielseitig“
		out[attribute] = [int(story.attributes[attribute]), int(story.attributes[attribute]) + extra]
	for page_data: Dictionary in story.pages.values():
		var effects: Array = [page_data["effects"]]
		for choice: Dictionary in page_data["choices"]:
			effects.append_array([choice["effects"], choice["check"].get("win", {}), choice["check"].get("lose", {})])
		for entry: Dictionary in effects:
			for attribute: String in entry.get("attributes", {}):
				var limits: Array = out.get_or_add(attribute, [0, 0])
				var value: int = int(entry["attributes"][attribute])
				limits[0 if value < 0 else 1] += value
	return out


## Alle Gründe, aus denen diese Bedingungen eine Wahl sperren können.
static func _reasons(probe: GameState, requires: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for condition: String in requires:
		probe.items.assign([requires[condition]] if condition == "not_item" else [])
		probe.flags.assign([requires[condition]] if condition == "not_flag" else [])
		probe.sanity = 0
		var reason: String = probe._blocked_reason({condition: requires[condition]})
		if reason != "":
			out.append(reason)
	return out
