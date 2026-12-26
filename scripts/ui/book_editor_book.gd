class_name BookEditorBook
extends VBoxContainer
## Ein Buch bearbeiten: links die Seiten, rechts Buchdaten, eine Seite oder das Ergebnis der Prüfung.
## Gespeichert wird von selbst, kurz nach jeder Änderung und beim Verlassen.

const Widgets: GDScript = preload("res://scripts/ui/book_editor_widgets.gd")
const SAVE_AFTER: float = 1.0
## Bis zu so viele neue Seiten prüft „Prüfen“ in einem Zug.
const SHORT_CHECK: int = 60
const MAX_ATTRIBUTES: int = 4
const EMBLEMS: Array = [["dragon", "Drache"], ["star", "Sternenturm"], ["skull", "Totenkopf"], ["deep", "Tiefe"], ["flesh", "Fratze"]]
const MOODS: Array = [["", "Ruhig"], ["deep", "Unheimliche Tiefe"], ["flesh", "Schauriges Kloster"]]
const ENDINGS: Array = [["", "Kein Ende, es geht weiter"], ["victory", "Sieg"], ["neutral", "Offenes Ende"], ["death", "Tod"], ["madness", "Wahnsinn"]]
const COLORS: Array[String] = ["#5a2a1a", "#7a1f1c", "#2f4a36", "#1a2a20", "#22355c", "#4a2c5e", "#6b4a1e", "#2a2624"]

var draft: BookDraft
## "" = Buchdaten, sonst die gezeigte Seite.
var page_id: String = ""
## Benannte Bedienelemente der rechten Seite, z. B. "title", "choice0/text".
var fields: Dictionary = {}
var page_buttons: Dictionary = {}
var book_button: Button
var add_button: Button
var remove_button: Button
var check_button: Button
var play_button: Button
## Nur sichtbar, wenn sich das Buch ab dem zweiten Durchgang ändert.
var again_button: Button
var back_button: Button

var _editor: BookEditor
var _heading: Label
var _status: Label
var _pages: VBoxContainer = Widgets.column(6)
var _form: VBoxContainer = Widgets.column(12)
var _form_scroll: ScrollContainer
var _pages_scroll: ScrollContainer
var _timer: Timer = Timer.new()
var _dirty: bool = false
## Laufen nach jeder Änderung, damit Warnungen und Zähler stimmen, ohne das Formular neu aufzubauen.
var _live: Array[Callable] = []
var _effects: BookEditorEffects
## Beschriftungen, wie sie gerade in der Seitenliste stehen.
var _labels: PackedStringArray = []
## Zählt, wie oft die rechte Seite neu entstand: Eine laufende Prüfung merkt daran, dass sie überholt ist.
var _forms: int = 0


func _init(editor: BookEditor, book: BookDraft, first_page: String = "") -> void:
	_editor = editor
	draft = book
	_effects = BookEditorEffects.new(self)
	add_theme_constant_override("separation", 12)
	back_button = Widgets.button("‹ Bücher", _editor.show_books)
	_heading = Widgets.text("", 36, UiStyle.GOLD, PageStyle.TITLE_BOLD)
	_heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	_heading.clip_text = true
	_status = Widgets.text("Gespeichert", 21, Color(UiStyle.CREAM, 0.85), PageStyle.SMALL)
	_status.size_flags_horizontal = Control.SIZE_FILL
	_status.custom_minimum_size.x = 150
	check_button = Widgets.button("Prüfen", show_problems)
	play_button = Widgets.button("Probespielen", _play)
	again_button = Widgets.button("Als zweiter Durchgang", _play_again)
	again_button.visible = draft.remembers()
	add_child(Widgets.row([back_button, _heading, _status, check_button, play_button, again_button], 14))
	var left: VBoxContainer = Widgets.column(8)
	left.custom_minimum_size.x = 360
	left.size_flags_horizontal = Control.SIZE_FILL
	book_button = _entry("Buchdaten", show_page.bind(""))
	left.add_child(book_button)
	_pages_scroll = Widgets.scroll(_pages)
	left.add_child(_pages_scroll)
	add_button = Widgets.button("+ Seite", _add_page)
	remove_button = Widgets.button("Seite löschen", _remove_page)
	for button: Button in [add_button, remove_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(Widgets.row([add_button, remove_button]))
	_form_scroll = Widgets.scroll(_form)
	var body: HBoxContainer = Widgets.row([left, _form_scroll], 22)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	_timer.one_shot = true
	_timer.wait_time = SAVE_AFTER
	_timer.timeout.connect(save)
	add_child(_timer)
	draft.changed.connect(_on_changed)
	show_page(first_page if draft.pages().has(first_page) else "")


func back() -> void:
	_editor.show_books()


#region Speichern

func _on_changed() -> void:
	_dirty = true
	_status.text = "Noch offen …"
	again_button.visible = draft.remembers()
	for action: Callable in _live:
		action.call()
	if _timer.is_inside_tree():
		_timer.start()


## true, wenn nichts mehr offen ist.
func save() -> bool:
	if not _dirty:
		return true
	var problem: String = _editor.store.save_book(draft.id, draft.data)
	_dirty = problem != ""
	_status.text = "Nicht gespeichert" if _dirty else "Gespeichert"
	if _dirty:
		_editor.toast(problem)
	else:
		_editor.books_changed.emit()
	return not _dirty

#endregion


#region Seitenliste

static func _entry(text: String, pressed: Callable) -> Button:
	var out: Button = Widgets.button(text, pressed)
	out.toggle_mode = true
	out.alignment = HORIZONTAL_ALIGNMENT_LEFT
	out.clip_text = true
	return out


## "" zeigt die Buchdaten.
func show_page(new_page: String) -> void:
	page_id = new_page
	_rebuild(false)


## Baut die rechte Seite neu auf, nach allem, was Felder hinzufügt oder entfernt.
func rebuild() -> void:
	_rebuild()


## action läuft nach jeder Änderung, bis die rechte Seite neu entsteht.
func watch(action: Callable) -> void:
	_live.append(action)
	action.call()


func tell(message: String) -> void:
	_editor.toast(message)


func _clear_form() -> void:
	_forms += 1
	_live.clear()
	fields.clear()
	Widgets.clear(_form)


func _rebuild(keep_scroll: bool = true) -> void:
	var at: int = _form_scroll.scroll_vertical if keep_scroll else 0
	_heading.text = draft.data["title"]
	_list_pages()
	_clear_form()
	if page_id == "":
		_build_book()
	else:
		_build_page(draft.pages()[page_id])
	if is_inside_tree():
		await get_tree().process_frame
		if is_instance_valid(_form_scroll):
			_form_scroll.scroll_vertical = at
			if page_buttons.has(page_id):
				_pages_scroll.ensure_control_visible(page_buttons[page_id])


## Baut die Liste nur neu, wenn sich Seiten oder Titel geändert haben: Bei dicken Büchern sind das Tausende Knöpfe.
func _list_pages() -> void:
	var ids: Array[String] = draft.page_ids()
	var labels: PackedStringArray = []
	for other: String in ids:
		labels.append(draft.page_label(other))
	if labels == _labels and page_buttons.size() == ids.size():
		for other: String in ids:
			page_buttons[other].set_pressed_no_signal(other == page_id)
		book_button.set_pressed_no_signal(page_id == "")
		remove_button.disabled = page_id == ""
		return
	_labels = labels
	Widgets.clear(_pages)
	page_buttons.clear()
	for other: String in ids:
		var button: Button = _entry(draft.page_label(other), show_page.bind(other))
		button.set_pressed_no_signal(other == page_id)
		page_buttons[other] = button
		_pages.add_child(button)
	book_button.set_pressed_no_signal(page_id == "")
	remove_button.disabled = page_id == ""


func _add_page() -> void:
	show_page(draft.add_page())


func _remove_page() -> void:
	if page_id == draft.data.get("start", ""):
		_editor.toast("Hier beginnt das Buch. Wähle in den Buchdaten erst eine andere Startseite.")
		return
	var from: Array[String] = draft.pages_leading_to(page_id)
	var question: String = "Seite „%s“ löschen?" % draft.page_label(page_id)
	if not from.is_empty():
		question += "\nVon hier führen Entscheidungen dorthin: Seite %s." % ", ".join(from)
	var doomed: String = page_id
	if await _editor.ask(question, ["Löschen", "Behalten"]) == 0 and draft.remove_page(doomed):
		show_page("")

#endregion


#region Buchdaten

func _build_book() -> void:
	var data: Dictionary = draft.data
	_form.add_child(Widgets.heading("Das Buch"))
	_add_field("title", "Titel", Widgets.line(data["title"], 60, func(text: String) -> void:
		draft.put(data, "title", text.strip_edges() if text.strip_edges() != "" else "Ohne Titel")
		_heading.text = data["title"]))
	_add_field("subtitle", "Untertitel", Widgets.line(data.get("subtitle", ""), 80, func(text: String) -> void: draft.put(data, "subtitle", text, "")))
	_build_cover()
	_add_field("emblem", "Emblem", Widgets.choice(EMBLEMS, data.get("emblem", "star"), func(value: String) -> void:
		draft.put(data, "emblem", value)
		_rebuild()), "bestimmt Cover, Rücken und Anfangsbuchstaben")
	_add_field("mood", "Stimmung", Widgets.choice(MOODS, data.get("mood", ""), func(value: String) -> void: draft.put(data, "mood", value, "")), "verändert Licht und Klang beim Lesen")
	_add_field("start", "Startseite", _page_choice(data, "start", false))
	_add_field("death_page", "Seite bei 0 LP", _page_choice(data, "death_page", true))
	_form.add_child(Widgets.heading("Der Held"))
	_add_field("hero", "Name", Widgets.line(draft.value(data, "hero/name", "Held"), 40, func(text: String) -> void: draft.put(data, "hero/name", text, "")))
	_add_field("hp", "Lebenspunkte", Widgets.number(int(draft.value(data, "hero/hp", 10)), 1, 99, func(value: int) -> void: draft.put(data, "hero/hp", value)))
	_add_field("items", "Gepäck", Widgets.line(", ".join(draft.value(data, "hero/items", [])), 300,
		func(text: String) -> void: draft.put(data, "hero/items", BookDraft.to_list(text), []), "mit Komma trennen, z. B. Seil, Fackel"))
	_build_attributes()
	_build_sanity()
	_effects.build_book(_form)


func _add_field(key: String, label: String, control: Control, hint: String = "") -> void:
	fields[key] = control
	_form.add_child(Widgets.field(label, control, hint))


func _build_cover() -> void:
	var cover: TextureRect = TextureRect.new()
	cover.custom_minimum_size = Vector2(140, 197)
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cover.texture = BookEditorCover.thumbnail(_editor.store, draft.id)
	var side: VBoxContainer = Widgets.column(8)
	fields["cover"] = Widgets.button("Cover aus einem Bild", _import_cover)
	side.add_child(fields["cover"])
	if _editor.store.has_cover(draft.id):
		fields["cover_remove"] = Widgets.button("Eigenes Cover entfernen", func() -> void:
			_editor.store.remove_cover(draft.id)
			_editor.books_changed.emit()
			_rebuild())
		side.add_child(fields["cover_remove"])
		side.add_child(Widgets.text("Farbe von Rücken und Rückseite", 21))
		side.add_child(color_row(draft.data, "cover_color", COLORS, "color", COLORS[0]))
	else:
		side.add_child(Widgets.text("Ohne eigenes Bild zeigt das Buch das Cover des Emblems.", 21, Color(UiStyle.CREAM, 0.85), PageStyle.SMALL))
	for button: Control in side.get_children():
		if button is Button:
			button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var line: HBoxContainer = Widgets.field("Cover", cover)
	line.add_child(side)
	_form.add_child(line)


## Farbfelder; fallback gilt, solange nichts gewählt ist.
func color_row(target: Dictionary, path: String, choices: Array[String], prefix: String, fallback: String) -> HBoxContainer:
	var current: String = draft.value(target, path, fallback)
	var out: HBoxContainer = Widgets.row([], 8)
	var colors: Array[String] = choices.duplicate()
	if not colors.has(current):
		colors.push_front(current)
	for color: String in colors:
		var swatch: Button = Widgets.button("", func() -> void:
			draft.put(target, path, color)
			_rebuild())
		swatch.custom_minimum_size = Vector2(46, 46)
		for state: String in ["normal", "hover", "pressed"]:
			swatch.add_theme_stylebox_override(state, UiStyle.box(Color.from_string(color, Color.BLACK),
				UiStyle.GOLD if color == current or state != "normal" else Color(UiStyle.GOLD, 0.25), 4))
		fields[prefix + color] = swatch
		out.add_child(swatch)
	return out


func _import_cover() -> void:
	var image: Image = await _editor.pick_image()
	if image != null:
		_editor.edit_cover(draft, image)


func _build_attributes() -> void:
	var keys: Array = draft.attributes().keys()
	for index: int in keys.size():
		var state: Array = [keys[index], int(draft.attributes()[keys[index]])]
		var name_field: LineEdit = Widgets.line(GameState.attribute_name(keys[index]), 20, func(_text: String) -> void: pass)
		# Erst beim Verlassen übernehmen, sonst hieße das Attribut zwischendurch „S“, „St“ …
		var rename: Callable = func() -> void:
			if GameState.attribute_name(state[0]) == name_field.text.strip_edges():
				return
			if draft.set_attribute(state[0], name_field.text, state[1]):
				state[0] = BookDraft._attribute_key(name_field.text)
			else:
				name_field.text = GameState.attribute_name(state[0])
		name_field.focus_exited.connect(rename)
		name_field.text_submitted.connect(func(_text: String) -> void: rename.call())
		var value: HBoxContainer = Widgets.number(state[1], -5, 10, func(new_value: int) -> void:
			state[1] = new_value
			draft.set_attribute(state[0], GameState.attribute_name(state[0]) if GameState.ATTRIBUTE_NAMES.has(state[0]) else state[0], new_value))
		var remove: Button = Widgets.button("Entfernen", func() -> void:
			draft.remove_attribute(state[0])
			_rebuild())
		fields["attribute%d" % index] = name_field
		fields["attribute%d/value" % index] = value
		fields["attribute%d/remove" % index] = remove
		var line: HBoxContainer = Widgets.field("Attribute" if index == 0 else "", name_field)
		line.add_child(value)
		line.add_child(remove)
		_form.add_child(line)
	if keys.size() < MAX_ATTRIBUTES:
		var add: Button = Widgets.button("+ Attribut", func() -> void:
			var number: int = 1
			while not draft.set_attribute("", "Neu" if number == 1 else "Neu %d" % number, 0):
				number += 1
			_rebuild())
		add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_add_field("attribute_add", "Attribute" if keys.is_empty() else "", add)


func _build_sanity() -> void:
	var data: Dictionary = draft.data
	var sanity: int = int(draft.value(data, "hero/sanity", 0))
	_add_field("sanity", "Verstand", Widgets.number(sanity, 0, 99, func(value: int) -> void:
		draft.put(data, "hero/sanity", value, 0)
		_rebuild()), "Höchstwert; 0 = das Buch kommt ohne aus")
	if sanity > 0:
		_add_field("madness_page", "Seite bei 0 Verstand", _page_choice(data, "madness_page", true))
		_effects.build_sanity(_form)

#endregion


#region Seite

func _build_page(page: Dictionary) -> void:
	_add_field("title", "Titel", Widgets.line(page.get("title", ""), 60, func(text: String) -> void:
		draft.put(page, "title", text, "")
		(page_buttons[page_id] as Button).text = draft.page_label(page_id)))
	_add_field("text", "Text", Widgets.area(page.get("text", ""), 230, func(text: String) -> void: draft.put(page, "text", text),
		"Was erlebt der Held auf dieser Seite? Eine leere Zeile beginnt einen neuen Absatz."))
	_build_picture(page)
	_build_effects(page, "", "Beim Betreten")
	_add_field("ending", "Ende", Widgets.choice(ENDINGS, page.get("ending", ""), func(value: String) -> void:
		draft.put(page, "ending", value, "")
		_rebuild()))
	_effects.build_page(_form, page, page_id)
	_build_rare_hint(_form, page)
	if page.get("ending", "") != "":
		if not BookDraft.choices(page).is_empty():
			_form.add_child(Widgets.text("Hier endet das Buch. Die Entscheidungen dieser Seite bleiben gespeichert, werden aber nicht gezeigt.", 21, Widgets.BAD))
		return
	_form.add_child(Widgets.heading("Entscheidungen"))
	for index: int in BookDraft.choices(page).size():
		_form.add_child(_make_choice(page, index))
	if BookDraft.choices(page).size() < Abook.MAX_CHOICES:
		fields["choice_add"] = Widgets.button("+ Entscheidung", func() -> void:
			draft.add_choice(page)
			_rebuild())
		(fields["choice_add"] as Button).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_form.add_child(fields["choice_add"])


func _build_picture(page: Dictionary) -> void:
	var frame: PanelContainer = PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiStyle.box(Color(0.89, 0.81, 0.66), Color(UiStyle.GOLD, 0.5), 4))
	var picture: TextureRect = TextureRect.new()
	picture.custom_minimum_size = Vector2(220, 155)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var name: String = page.get("illustration", "")
	if Abook.is_picture(name):
		picture.texture = PagePicture.own_texture(draft.folder.path_join(name))
	elif name != "" and Story.illustration_exists(name):
		picture.texture = load(Story.illustration_path(name))
	frame.add_child(picture)
	fields["picture"] = picture
	var side: VBoxContainer = Widgets.column(8)
	fields["picture_own"] = Widgets.button("Eigenes Bild", func() -> void:
		var target: String = page_id
		var image: Image = await _editor.pick_image()
		if image != null:
			_editor.edit_picture(draft, target, image))
	fields["picture_shipped"] = Widgets.button("Aus dem Spiel wählen", _show_gallery)
	fields["picture_none"] = Widgets.button("Kein Bild", _set_picture.bind(""))
	for key: String in ["picture_own", "picture_shipped", "picture_none"]:
		(fields[key] as Button).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		side.add_child(fields[key])
	var line: HBoxContainer = Widgets.field("Bild", frame)
	line.add_child(side)
	_form.add_child(line)


func _set_picture(name: String) -> void:
	draft.put(draft.pages()[page_id], "illustration", name, "")
	if save():
		_editor.store.tidy_pictures(draft.id, draft.data)
	_rebuild()


## Mitgelieferte Bilder zum Anklicken, einzeln nachgeladen.
func _show_gallery() -> void:
	_clear_form()
	_form.add_child(Widgets.heading("Bild für Seite %s" % draft.page_label(page_id)))
	var cancel: Button = Widgets.button("Zurück zur Seite", _rebuild.bind(false))
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_form.add_child(cancel)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_form.add_child(grid)
	_form_scroll.scroll_vertical = 0
	for name: String in shipped_pictures():
		var button: Button = Widgets.button("", _set_picture.bind(name))
		button.custom_minimum_size = Vector2(222, 160)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for state: String in ["normal", "hover", "pressed"]:
			button.add_theme_stylebox_override(state, UiStyle.box(Color(0.89, 0.81, 0.66), UiStyle.GOLD if state != "normal" else Color(UiStyle.GOLD, 0.3), 4))
		fields["shipped/" + name] = button
		grid.add_child(button)
	for name: String in shipped_pictures():
		if not is_instance_valid(grid) or not grid.is_inside_tree():
			return
		(grid.get_child(shipped_pictures().find(name)) as Button).icon = load(Story.illustration_path(name))
		await get_tree().process_frame


static func shipped_pictures() -> Array[String]:
	var out: Array[String] = []
	for file: String in DirAccess.get_files_at(Story.ILLUSTRATION_DIR): # im fertigen Spiel liegen dort nur .import-Dateien
		var name: String = file.trim_suffix(".import")
		if name.get_extension() == "png" and not name.ends_with("_loop.png") and not out.has(name.get_basename()):
			out.append(name.get_basename())
	out.sort()
	return out


## LP, Verstand und Gegenstände; prefix trennt die Felder von Seite und Entscheidungen.
func _build_effects(part: Dictionary, prefix: String, label: String, into: Control = _form) -> void:
	var line: HBoxContainer = Widgets.field(label, Widgets.inline("LP"))
	fields[prefix + "hp"] = Widgets.number(int(draft.value(part, "effects/hp", 0)), -99, 99, func(value: int) -> void: draft.put(part, "effects/hp", value, 0))
	line.add_child(fields[prefix + "hp"])
	if int(draft.value(draft.data, "hero/sanity", 0)) > 0:
		line.add_child(Widgets.inline("   Verstand"))
		fields[prefix + "sanity"] = Widgets.number(int(draft.value(part, "effects/sanity", 0)), -20, 20, func(value: int) -> void: draft.put(part, "effects/sanity", value, 0))
		line.add_child(fields[prefix + "sanity"])
	into.add_child(line)
	for entry: Array in [["add_items", "Bekommt"], ["remove_items", "Verliert"]]:
		var path: String = "effects/" + entry[0]
		fields[prefix + entry[0]] = Widgets.line(", ".join(draft.value(part, path, [])), 300,
			func(text: String) -> void: draft.put(part, path, BookDraft.to_list(text), []), "Gegenstände, mit Komma getrennt")
		into.add_child(Widgets.field(entry[1], fields[prefix + entry[0]]))


func _make_choice(page: Dictionary, index: int) -> Control:
	var choice: Dictionary = page["choices"][index]
	var prefix: String = "choice%d/" % index
	var card: PanelContainer = Widgets.card()
	var column: VBoxContainer = Widgets.column(8)
	card.add_child(column)
	fields[prefix + "text"] = Widgets.line(choice.get("text", ""), 120, func(text: String) -> void: draft.put(choice, "text", text), "z. B. Links in den Wald gehen")
	fields[prefix + "up"] = Widgets.button("↑", _edit_choices.bind(func() -> void: draft.move_choice(page, index, -1)))
	fields[prefix + "down"] = Widgets.button("↓", _edit_choices.bind(func() -> void: draft.move_choice(page, index, 1)))
	fields[prefix + "remove"] = Widgets.button("Löschen", _edit_choices.bind(func() -> void: draft.remove_choice(page, index)))
	(fields[prefix + "up"] as Button).disabled = index == 0
	(fields[prefix + "down"] as Button).disabled = index == page["choices"].size() - 1
	var top: HBoxContainer = Widgets.field("Entscheidung %d" % (index + 1), fields[prefix + "text"])
	for key: String in ["up", "down", "remove"]:
		top.add_child(fields[prefix + key])
	column.add_child(top)
	if not choice.get("phantom", false): # eine Scheinwahl führt nirgends hin und bewirkt nichts
		_build_target(column, choice, prefix)
	_effects.build_choice(column, choice, prefix)
	_build_rare_hint(column, choice)
	return card


## Ziel oder Probe, nötiger Gegenstand und Folgen.
func _build_target(column: VBoxContainer, choice: Dictionary, prefix: String) -> void:
	var checked: bool = not choice.get("check", {}).is_empty()
	fields[prefix + "check"] = Widgets.check("Probe mit dem W20", checked, func(on: bool) -> void:
		draft.set_check(choice, on)
		_rebuild())
	if checked:
		var keys: Array = draft.attributes().keys().map(func(key: String) -> Array: return [key, GameState.attribute_name(key)])
		fields[prefix + "attribute"] = Widgets.choice(keys, choice["check"]["attribute"], func(value: String) -> void: draft.put(choice, "check/attribute", value))
		fields[prefix + "dc"] = Widgets.number(int(choice["check"]["dc"]), 2, 30, func(value: int) -> void: draft.put(choice, "check/dc", value))
		column.add_child(Widgets.field("", Widgets.row([fields[prefix + "check"], fields[prefix + "attribute"], Widgets.inline("gegen SG"), fields[prefix + "dc"]])))
		fields[prefix + "success"] = _page_choice(choice, "check/success", false)
		fields[prefix + "failure"] = _page_choice(choice, "check/failure", false)
		column.add_child(Widgets.field("Gelungen", fields[prefix + "success"]))
		column.add_child(Widgets.field("Misslungen", fields[prefix + "failure"]))
	else:
		fields[prefix + "to"] = _page_choice(choice, "to", false)
		var target: HBoxContainer = Widgets.field("Weiter auf", fields[prefix + "to"])
		target.add_child(fields[prefix + "check"])
		column.add_child(target)
	fields[prefix + "item"] = Widgets.line(draft.value(choice, "requires/item", ""), 60,
		func(text: String) -> void: draft.put(choice, "requires/item", text.strip_edges(), ""), "nur wählbar, wenn der Held das dabeihat")
	column.add_child(Widgets.field("Braucht", fields[prefix + "item"]))
	_build_effects(choice, prefix, "Folgen", column)


func _edit_choices(action: Callable) -> void:
	action.call()
	_effects.forget_choices()
	_rebuild()


## Auswahl einer Zielseite; path wie bei BookDraft.put().
func _page_choice(target: Dictionary, path: String, optional: bool) -> OptionButton:
	var options: Array = draft.page_ids().map(func(other: String) -> Array: return [other, draft.page_label(other)])
	if optional:
		options.push_front(["", "Keine"])
	var current: String = draft.value(target, path, "")
	if current != "" and not draft.pages().has(current):
		options.append([current, draft.page_label(current)])
	var out: OptionButton = Widgets.choice(options, current, func(value: String) -> void:
		if optional:
			draft.put(target, path, value, "")
		else:
			draft.put(target, path, value))
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


func _build_rare_hint(into: Control, part: Dictionary) -> void:
	if part.get("effects", {}).has("attributes"):
		into.add_child(Widgets.explain("Hier ändern sich auch Attribute. Das zeigt der Editor nicht, es bleibt aber erhalten."))

#endregion


#region Prüfen und Spielen

## Setzt bei dicken Büchern die Seiten vorab in kleinen Portionen, damit nichts einfriert. false = inzwischen überholt.
func _measure_pages() -> bool:
	var ids: Array[String] = draft.unmeasured()
	if ids.size() <= SHORT_CHECK or not is_inside_tree():
		return true
	_clear_form()
	var form: int = _forms
	var line: Label = Widgets.text("", 26)
	_form.add_child(Widgets.heading("Prüfung"))
	_form.add_child(line)
	var story: Story = draft.story()
	var since: int = 0
	for index: int in ids.size():
		if Time.get_ticks_msec() - since > 30:
			line.text = "Prüfe Seite %d von %d …" % [index + 1, ids.size()]
			await get_tree().process_frame
			if not is_inside_tree() or form != _forms:
				return false
			since = Time.get_ticks_msec()
		draft.measure(story, ids[index])
	return true


## Zeigt alle Auffälligkeiten; ein Klick springt zur Seite.
func show_problems() -> void:
	save()
	if not await _measure_pages():
		return
	var problems: Array[Dictionary] = draft.problems()
	_clear_form()
	_form.add_child(Widgets.heading("Prüfung"))
	if problems.is_empty():
		_form.add_child(Widgets.text("Alles in Ordnung. Das Buch ist spielbar, und jede Seite ist erreichbar.", 26))
	for severe: bool in [true, false]:
		var part: Array[Dictionary] = problems.filter(func(problem: Dictionary) -> bool: return problem["severe"] == severe)
		if part.is_empty():
			continue
		_form.add_child(Widgets.text("Das muss noch behoben werden:" if severe else "Das solltest du dir ansehen:", 26, Widgets.BAD if severe else UiStyle.GOLD))
		for problem: Dictionary in part:
			var button: Button = Widgets.button(problem["text"], show_page.bind(problem["page"] if draft.pages().has(problem["page"]) else ""))
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			fields["problem%d" % problems.find(problem)] = button
			_form.add_child(button)
	_form_scroll.scroll_vertical = 0


func _play() -> void:
	if draft.is_playable():
		_editor.play(draft.id)
	else:
		show_problems()


## Fragt nach dem Ende, an das sich das Buch erinnern soll.
func _play_again() -> void:
	if not draft.is_playable():
		show_problems()
		return
	var endings: Array[String] = draft.endings()
	if endings.size() == 1:
		_editor.play(draft.id, endings[0])
		return
	save()
	_clear_form()
	_form.add_child(Widgets.heading("Probespielen als zweiter Durchgang"))
	_form.add_child(Widgets.text("Welches Ende hatte der erste Durchgang?" if not endings.is_empty() else "Das Buch hat noch keine Seite mit einem Ende."))
	for ending: String in endings:
		fields["after/" + ending] = Widgets.button(draft.page_label(ending), _editor.play.bind(draft.id, ending))
		_form.add_child(fields["after/" + ending])
	_form_scroll.scroll_vertical = 0

#endregion
