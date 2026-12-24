class_name BookEditorEffects
extends RefCounted
## Besondere Effekte im Buch-Editor: eingeklappte Bereiche für Buch, Seite und Entscheidung.
## Wo es schon Effekte gibt, ist der Bereich offen; sonst sieht man nur eine Zeile.

const Widgets: GDScript = preload("res://scripts/ui/book_editor_widgets.gd")
const NOTE_LENGTH: int = 30
const PLACES: Array = [["", "Wie im ganzen Buch"], ["kamin", "Kaminfeuer"], ["taverne", "Volle Taverne"], ["nacht", "Sommernacht"],
	["wald", "Wald"], ["wind", "Wind"], ["dorf", "Dorf"], ["regen", "Regen"], ["sturm", "Sturm"], ["fluss", "Fluss"], ["flut", "Reißendes Wasser"],
	["meer", "Meer"], ["hoehle", "Höhle"], ["gruft", "Gruft"], ["gesang", "Klostergesang"], ["sterne", "Sternenhimmel"], ["still", "Fast still"]]
const AFTERMATHS: Array = [["wet", "Alles ist nass"], ["scale", "Eine Drachenschuppe liegt da"], ["gold", "Eine Buchecke ist zu Gold geworden"],
	["scorched", "Das Buch ist angesengt"], ["flesh", "Der Einband hat gelebt"]]
const INKS: Array[String] = ["#24283e", "#5a1512", "#1f4a34", "#4a2c5e", "#33241a"]
const MINDS: Array[String] = ["#054f54", "#6a5a78", "#7a1f1c", "#2f4a36", "#22355c"]
## Bedingung -> [Beschriftung, Vorgabe]. "again" steht im Eintrag selbst, die anderen unter "requires" oder ebenfalls dort.
const CONDITIONS: Dictionary = {
	"item": ["Der Held hat dabei", ""],
	"not_item": ["Der Held hat nicht dabei", ""],
	"flag": ["Merkzeichen ist gesetzt", ""],
	"not_flag": ["Merkzeichen fehlt", ""],
	"sanity_min": ["Verstand mindestens", 1],
	"sanity_max": ["Verstand höchstens", 1],
	"again": ["Erst ab dem zweiten Durchgang", true],
}

var _view: BookEditorBook
## Schlüssel eines Bereichs -> aufgeklappt?
var _open: Dictionary = {}


func _init(view: BookEditorBook) -> void:
	_view = view


## Nach dem Verschieben oder Löschen gehören die Nummern zu anderen Entscheidungen.
func forget_choices() -> void:
	for key: String in _open.keys():
		if key.contains("choice"):
			_open.erase(key)


#region Buch

func build_sanity(into: VBoxContainer) -> void:
	var data: Dictionary = _view.draft.data
	var sanity: int = int(_view.draft.value(data, "hero/sanity", 0))
	_field(into, "madness_text", "Zeile dorthin", _line(data, "madness_text", 80, "Dir entgleitet die Wirklichkeit …"))
	@warning_ignore("integer_division")
	_field(into, "mad_at", "Verstört ab", Widgets.number(int(data.get("mad_at", sanity / 2)), 0, 99,
		func(value: int) -> void: _view.draft.put(data, "mad_at", value)), "bei so wenig Verstand oder darunter")
	_field(into, "sanity_name", "Heißt im Buch", _line(data, "hero/sanity_name", 20, "Verstand"))
	into.add_child(Widgets.field("Farbe der Anzeige", _view.color_row(data, "hero/sanity_color", MINDS, "sanity_color", MINDS[0])))


func build_book(into: VBoxContainer) -> void:
	var data: Dictionary = _view.draft.data
	var body: VBoxContainer = _fold(into, "book_effects", "Besondere Effekte", func() -> int: return int(data.has("aftermath")) + int(data.has("note_color")))
	if body == null:
		return
	body.add_child(Widgets.explain("Nach dem Ende kann das Buch Spuren auf dem Tisch hinterlassen. Einzelne Endseiten dürfen davon abweichen."))
	_field(body, "aftermath", "Spuren", _aftermath_choice(data, "Keine"))
	body.add_child(Widgets.explain("Mit dieser Tinte sind die Randnotizen des Buches geschrieben."))
	body.add_child(Widgets.field("Notizfarbe", _view.color_row(data, "note_color", INKS, "note_color", INKS[0])))

#endregion


#region Seite

func build_page(into: VBoxContainer, page: Dictionary, page_id: String) -> void:
	var body: VBoxContainer = _fold(into, "effects", "Besondere Effekte", BookDraft.count_effects.bind(page), page_id)
	if body == null:
		return
	_title(body, "Klang der Seite", "Was man leise im Hintergrund hört, solange die Seite offen ist.")
	_field(body, "sound", "Schauplatz", Widgets.choice(PLACES, page.get("sound", ""),
		func(value: String) -> void: _view.draft.put(page, "sound", value, "")))
	_build_shifts(body, page)
	_build_notes(body, page)
	if _view.draft.has_sanity() or page.has("mad_text"):
		_title(body, "Text für Verstörte", "Hat der Held nur noch wenig Verstand, liest er diesen Text statt des normalen.")
		_field(body, "mad_text", "Text", _area(page, "mad_text", 130))
	_build_again(body, page)
	_title(body, "Merkzeichen", "Unsichtbare Notizen des Buches, z. B. „hat den Wolf gefüttert“. Andere Seiten können danach fragen.")
	_field(body, "set_flags", "Setzt", _flags(page))
	if page.get("ending", "") != "" or page.has("ending_label") or page.has("aftermath"):
		_title(body, "Das Ende", "Eine eigene Beschriftung und Spuren, die nur dieses Ende auf dem Tisch hinterlässt.")
		_field(body, "ending_label", "Beschriftung", _line(page, "ending_label", 40, "z. B. Ende – Der letzte Bus"))
		_field(body, "aftermath", "Spuren", _aftermath_choice(page, "Wie im ganzen Buch"))


func _build_shifts(body: VBoxContainer, page: Dictionary) -> void:
	_title(body, "Sätze, die sich verwandeln", "Beim Lesen wird aus einem Satz heimlich ein anderer. Am schönsten wirkt es, wenn beide etwa gleich lang sind.")
	for index: int in page.get("shifts", []).size():
		var shift: Dictionary = page["shifts"][index]
		var prefix: String = "shift%d/" % index
		var card: VBoxContainer = _card(body)
		var source: OptionButton = _sentence_choice(page, shift["from"], func(sentence: String) -> void: _view.draft.put(shift, "from", sentence))
		var line: HBoxContainer = _field(card, prefix + "from", "Aus", source)
		line.add_child(_remove(prefix, page, "shifts", index))
		var warning: Label = Widgets.text("Diesen Satz gibt es im Text nicht mehr. Wähle oben einen anderen oder markiere ihn im Text.", 21, Widgets.BAD)
		_view.fields[prefix + "warning"] = warning
		card.add_child(warning)
		_view.watch(func() -> void:
			warning.visible = not BookDraft.is_placed(page, shift["from"])
			_fill_sentences(source, page, shift["from"]))
		_button(card, prefix + "mark", "Markierten Text übernehmen", func() -> void:
			var marked: String = _marked_text(page)
			if marked != "":
				_view.draft.put(shift, "from", marked)
				_view.rebuild())
		_field(card, prefix + "to", "Wird zu", Widgets.area(shift["to"], 76, func(text: String) -> void: _view.draft.put(shift, "to", text.replace("\n", " "))))
		build_conditions(card, shift, "", prefix, CONDITIONS.keys())
	var add: Callable = func(sentence: String) -> void:
		if sentence != "":
			_view.draft.add_entry(page, "shifts", {"from": sentence, "to": sentence})
			_view.rebuild()
	var picker: OptionButton = _sentence_choice(page, "", add)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view.watch(func() -> void: _fill_sentences(picker, page, ""))
	_view.fields["shift_add"] = picker
	_view.fields["shift_mark"] = Widgets.button("Markierten Text nehmen", func() -> void: add.call(_marked_text(page)))
	body.add_child(Widgets.row([picker, _view.fields["shift_mark"]]))


func _sentence_choice(page: Dictionary, current: String, changed: Callable) -> OptionButton:
	var out: OptionButton = Widgets.choice([[current, current]], current, changed)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fill_sentences(out, page, current)
	return out


## Der gewählte Satz bleibt in der Liste, auch wenn er im Text fehlt.
static func _fill_sentences(button: OptionButton, page: Dictionary, current: String) -> void:
	var options: Array[String] = BookDraft.sentences(page)
	if not options.has(current):
		options.push_front(current)
	button.clear()
	for index: int in options.size():
		var shown: String = options[index] if options[index].length() <= 90 else options[index].left(88) + " …"
		button.add_item(shown if shown != "" else "+ Satz aus dem Text wählen")
		button.set_item_metadata(index, options[index])
	button.select(options.find(current))


## Was in einem der Textfelder markiert ist; leer mit Meldung, wenn es nicht taugt.
func _marked_text(page: Dictionary) -> String:
	var marked: String = ""
	for control: Control in _view.fields.values():
		if marked == "" and control is TextEdit and control.has_selection():
			marked = control.get_selected_text().strip_edges()
	if marked == "" or marked.contains("\n") or not BookDraft.is_placed(page, marked):
		_view.tell("Markiere zuerst im Text ein Stück innerhalb eines Absatzes.")
		return ""
	return marked


func _build_notes(body: VBoxContainer, page: Dictionary) -> void:
	_title(body, "Randnotizen", "Jemand hat etwas an den Rand gekritzelt. Höchstens zwei sind zugleich zu sehen, kurze passen am besten.")
	for index: int in page.get("notes", []).size():
		var note: Dictionary = page["notes"][index]
		var prefix: String = "note%d/" % index
		var card: VBoxContainer = _card(body)
		var line: HBoxContainer = _field(card, prefix + "text", "Notiz", Widgets.line(note.get("text", ""), 80, func(text: String) -> void: _view.draft.put(note, "text", text)))
		var length: Label = Widgets.inline("")
		_view.fields[prefix + "length"] = length
		line.add_child(length)
		line.add_child(_remove(prefix, page, "notes", index))
		_view.watch(func() -> void:
			var count: int = note.get("text", "").length()
			length.text = "%d von %d Zeichen" % [count, NOTE_LENGTH]
			length.add_theme_color_override("font_color", Widgets.BAD if count > NOTE_LENGTH else UiStyle.CREAM))
		build_conditions(card, note, "", prefix, CONDITIONS.keys())
	_button(body, "note_add", "+ Randnotiz", func() -> void:
		_view.draft.add_entry(page, "notes", {"text": ""})
		_view.rebuild())


func _build_again(body: VBoxContainer, page: Dictionary) -> void:
	_title(body, "Beim zweiten Mal", "Wer das Buch schon einmal beendet hat, liest hier einen anderen Text. Er kann auch davon abhängen, welches Ende es war.")
	var again: Dictionary = page.get("again", {})
	var left: Array = [["", "+ Text für den zweiten Durchgang"]]
	if not again.has("any"):
		left.append(["any", "Nach jedem Ende"])
	for ending: String in _view.draft.endings():
		if not again.has(ending):
			left.append([ending, "Nur nach Seite " + _view.draft.page_label(ending)])
	for key: String in again:
		var line: HBoxContainer = _field(body, "again/" + key, "Nach jedem Ende" if key == "any" else "Nach Seite " + _view.draft.page_label(key),
			Widgets.area(again[key], 130, func(text: String) -> void: _view.draft.put(page, "again/" + key, text)))
		_view.fields["again/%s/remove" % key] = Widgets.button("Entfernen", func() -> void:
			_view.draft.put(page, "again/" + key, null)
			_view.rebuild())
		(_view.fields["again/%s/remove" % key] as Button).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(_view.fields["again/%s/remove" % key])
	if left.size() > 1:
		_view.fields["again_add"] = Widgets.choice(left, "", func(key: String) -> void:
			if key != "":
				_view.draft.put(page, "again/" + key, "")
				_view.rebuild())
		(_view.fields["again_add"] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(_view.fields["again_add"])

#endregion


#region Entscheidung

func build_choice(into: VBoxContainer, choice: Dictionary, prefix: String) -> void:
	var body: VBoxContainer = _fold(into, prefix + "effects", "Besondere Effekte", BookDraft.count_choice_effects.bind(choice), _view.page_id)
	if body == null:
		return
	var phantom: bool = choice.get("phantom", false)
	body.add_child(Widgets.explain("Eine Scheinwahl sieht aus wie eine echte Entscheidung, zerläuft aber, sobald man auf sie zeigt."))
	_view.fields[prefix + "phantom"] = Widgets.check("Scheinwahl", phantom, func(on: bool) -> void:
		_view.draft.set_phantom(choice, on)
		_view.rebuild())
	body.add_child(Widgets.field("", _view.fields[prefix + "phantom"]))
	if phantom:
		_field(body, prefix + "phantom_text", "Zerläuft zu", _line(choice, "phantom_text", 120, "z. B. Es fährt kein Bus."))
	if _view.draft.has_sanity() or choice.has("mad_text"):
		body.add_child(Widgets.explain("Hat der Held nur noch wenig Verstand, liest er die Entscheidung so:"))
		_field(body, prefix + "mad_text", "Für Verstörte", _line(choice, "mad_text", 120, "leer = kein Unterschied"))
	if not phantom:
		body.add_child(Widgets.explain("Merkzeichen sind unsichtbare Notizen des Buches. Andere Seiten können danach fragen."))
		_field(body, prefix + "set_flags", "Setzt Merkzeichen", _flags(choice))
	var allowed: Array = CONDITIONS.keys()
	if not phantom:
		allowed.erase("item") # steht schon oben unter „Braucht“
		if not choice.has("again"):
			allowed.erase("again")
	build_conditions(body, choice, "requires/", prefix, allowed)

#endregion


#region Bausteine

## Liste von Bedingungen; alle müssen zutreffen. base: "requires/" oder "" (direkt im Eintrag).
func build_conditions(into: VBoxContainer, target: Dictionary, base: String, prefix: String, allowed: Array) -> void:
	var draft: BookDraft = _view.draft
	var left: Array = [["", "+ Nur wenn …"]]
	for key: String in allowed:
		var path: String = key if key == "again" else base + key
		var current: Variant = draft.value(target, path, null)
		if current == null:
			if draft.has_sanity() or not key.begins_with("sanity"):
				left.append([key, CONDITIONS[key][0]])
			continue
		var name: String = prefix + "if/" + key
		var control: Control
		if CONDITIONS[key][1] is String:
			control = Widgets.line(current, 60, func(text: String) -> void: draft.put(target, path, text.strip_edges()),
				"Gegenstand" if key.ends_with("item") else "Name des Merkzeichens")
		elif CONDITIONS[key][1] is int:
			control = Widgets.number(int(current), 0, 99, func(value: int) -> void: draft.put(target, path, value))
		else:
			control = Widgets.inline("")
		_view.fields[name] = control
		_view.fields[name + "/remove"] = Widgets.button("Entfernen", func() -> void:
			draft.put(target, path, null)
			_view.rebuild())
		var label: Label = Widgets.inline("Nur wenn: " + CONDITIONS[key][0])
		label.custom_minimum_size.x = 330
		into.add_child(Widgets.row([label, control, _view.fields[name + "/remove"]]))
	if left.size() > 1:
		_view.fields[prefix + "if_add"] = Widgets.choice(left, "", func(key: String) -> void:
			if key != "":
				draft.put(target, key if key == "again" else base + key, CONDITIONS[key][1])
				_view.rebuild())
		(_view.fields[prefix + "if_add"] as Control).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		into.add_child(_view.fields[prefix + "if_add"])


## Eingeklappter Bereich; null, solange er zu ist. scope unterscheidet gleiche Bereiche verschiedener Seiten.
func _fold(into: VBoxContainer, key: String, label: String, count: Callable, scope: String = "") -> VBoxContainer:
	var id: String = scope + "|" + key
	if not _open.has(id):
		_open[id] = count.call() > 0
	var header: Button = Widgets.button("", func() -> void:
		_open[id] = not _open[id]
		_view.rebuild())
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_view.fields[key] = header
	into.add_child(header)
	_view.watch(func() -> void:
		var number: int = count.call()
		header.text = "%s  %s%s" % ["−" if _open[id] else "+", label, " (%d)" % number if number > 0 else ""])
	if not _open[id]:
		return null
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	var body: VBoxContainer = Widgets.column(10)
	margin.add_child(body)
	into.add_child(margin)
	return body


func _field(into: VBoxContainer, key: String, label: String, control: Control, hint: String = "") -> HBoxContainer:
	_view.fields[key] = control
	var out: HBoxContainer = Widgets.field(label, control, hint)
	into.add_child(out)
	return out


func _line(target: Dictionary, path: String, limit: int, placeholder: String) -> LineEdit:
	return Widgets.line(_view.draft.value(target, path, ""), limit, func(text: String) -> void: _view.draft.put(target, path, text, ""), placeholder)


func _area(target: Dictionary, path: String, height: float) -> TextEdit:
	return Widgets.area(_view.draft.value(target, path, ""), height, func(text: String) -> void: _view.draft.put(target, path, text, ""), "leer = kein Unterschied")


func _flags(target: Dictionary) -> LineEdit:
	return Widgets.line(", ".join(_view.draft.value(target, "effects/set_flags", [])), 300,
		func(text: String) -> void: _view.draft.put(target, "effects/set_flags", BookDraft.to_list(text), []), "mit Komma getrennt")


func _aftermath_choice(target: Dictionary, none: String) -> OptionButton:
	var out: OptionButton = Widgets.choice([["", none]] + AFTERMATHS, target.get("aftermath", ""), func(value: String) -> void: _view.draft.put(target, "aftermath", value, ""))
	out.custom_minimum_size.x = 440 # „Eine Buchecke ist zu Gold geworden“
	return out


func _title(into: VBoxContainer, title: String, explanation: String) -> void:
	into.add_child(Widgets.text(title, 26, UiStyle.GOLD, PageStyle.TITLE_BOLD))
	into.add_child(Widgets.explain(explanation))


func _card(into: VBoxContainer) -> VBoxContainer:
	var card: PanelContainer = Widgets.card()
	var out: VBoxContainer = Widgets.column(8)
	card.add_child(out)
	into.add_child(card)
	return out


func _button(into: VBoxContainer, key: String, label: String, pressed: Callable) -> void:
	var out: Button = Widgets.button(label, pressed)
	out.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_view.fields[key] = out
	into.add_child(out)


func _remove(prefix: String, page: Dictionary, list: String, index: int) -> Button:
	var out: Button = Widgets.button("Entfernen", func() -> void:
		_view.draft.remove_entry(page, list, index)
		_view.rebuild())
	_view.fields[prefix + "remove"] = out
	return out

#endregion
