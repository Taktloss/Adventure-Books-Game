extends "res://tests/test_case.gd"
## Buchwerkstatt über die echte Oberfläche: Mausklicks und Tasten gehen durch das Fenster.

var dir: String
var editor: BookEditor
## Antworten für Dateidialoge, der Reihe nach.
var picks: Array[String] = []


func before() -> void:
	dir = fresh_dir("editor")
	tree.root.size = Vector2i(1600, 900)
	editor = BookEditor.new()
	tree.root.add_child(editor)
	editor.setup(dir)
	editor.pick = func(_mode: int, _filters: Array, _name: String) -> String: return picks.pop_front() if not picks.is_empty() else ""
	editor.open()
	await _frames()


func after() -> void:
	picks.clear()
	editor.queue_free()
	await _frames()
	wipe(dir)


func _frames(count: int = 3) -> void:
	for _index: int in count:
		await tree.process_frame


func _mouse(at: Vector2, pressed: bool, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = at
	event.global_position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	tree.root.push_input(event)


## Rollt das Element ins Bild und klickt darauf; es muss wirklich getroffen werden.
func _click(control: Control) -> void:
	if control == null:
		ok(false, "Bedienelement fehlt")
		return
	var parent: Node = control.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(control)
		parent = parent.get_parent()
	await _frames()
	var at: Vector2 = control.get_global_rect().get_center()
	ok(tree.root.get_visible_rect().has_point(at), "im Fenster: %s" % control)
	_mouse(at, true)
	_mouse(at, false)
	await _frames()


func _type(control: Control, text: String) -> void:
	await _click(control)
	if control is LineEdit:
		control.select_all()
	else:
		(control as TextEdit).select_all()
	for letter: String in text:
		var event: InputEventKey = InputEventKey.new()
		event.unicode = letter.unicode_at(0)
		event.pressed = true
		tree.root.push_input(event)
	await _frames(1)


func _book() -> BookEditorBook:
	return editor.view as BookEditorBook


func _list() -> BookEditorList:
	return editor.view as BookEditorList


func _field(key: String) -> Control:
	ok(_book() != null and _book().fields.has(key), "Feld „%s“ ist da" % key)
	return _book().fields.get(key)


## Wählt einen Eintrag wie über die Tastatur; das Aufklappfenster selbst ist ein eigenes Fenster.
func _choose(key: String, value: String) -> void:
	var button: OptionButton = _field(key) as OptionButton
	for index: int in button.item_count:
		if button.get_item_metadata(index) == value:
			button.select(index)
			button.item_selected.emit(index)
			await _frames()
			return
	ok(false, "%s bietet „%s“ an" % [key, value])


func _plus(key: String, times: int) -> void:
	for _index: int in times:
		await _click(_field(key).get_child(2))


func _answer(index: int) -> void:
	ok(editor.question() != "", "es wird gefragt")
	await _click(editor.answer_buttons()[index])


func _open_new(template: String) -> String:
	await _click(_list().templates[template])
	ok(_book() != null, "Buch ist offen")
	return _book().draft.id


func test_write_a_book_from_scratch() -> void:
	var id: String = await _open_new("leer")
	await _type(_field("title"), "Die Mühle")
	await _type(_field("hero"), "Müllerin")
	await _type(_field("items"), "Seil, Kerze")
	await _plus("hp", 2)
	await _type(_field("attribute0"), "Mut")
	await _click(_book().page_buttons["1"])
	await _type(_field("title"), "Vor der Tür")
	await _type(_field("text"), "Die Mühle steht still.")
	await _click(_book().add_button)
	eq(_book().page_id, "4", "neue Seite ist offen")
	await _type(_field("text"), "Mehlstaub überall.")
	await _choose("ending", "neutral")
	await _click(_book().page_buttons["1"])
	await _click(_field("choice_add"))
	await _type(_field("choice2/text"), "Durchs Fenster klettern")
	await _choose("choice2/to", "4")
	await _type(_field("choice2/item"), "Seil")
	await _type(_field("choice2/remove_items"), "Seil")
	await _type(_field("choice2/add_items"), "Mehl, Schlüssel")
	await _click(_field("choice2/hp").get_child(0))
	await _click(_field("choice0/check"))
	await _choose("choice0/attribute", "mut")
	await _plus("choice0/dc", 1)
	await _choose("choice0/failure", "3")
	await _click(_book().back_button)
	ok(_list() != null, "wieder in der Liste")
	var story: Story = Story.load_file(editor.store.book_path(id))
	ok(story != null, "gespeichert und lesbar: " + Story.last_error)
	if story == null:
		return
	eq(story.title, "Die Mühle", "Titel")
	eq(story.hero_name, "Müllerin", "Held")
	eq(story.max_hp, 12, "LP")
	eq(story.items, ["Seil", "Kerze"] as Array[String], "Gepäck")
	eq(story.attributes.keys(), ["mut", "geschick", "wissen"], "Attribut umbenannt")
	eq(story.page("1")["text"], "Die Mühle steht still.", "Text")
	var choices: Array = story.page("1")["choices"]
	eq(choices[0]["check"].merged({"win": {}, "lose": {}}, true), {"attribute": "mut", "dc": 13, "success": "2", "failure": "3", "win": {}, "lose": {}}, "Probe")
	eq(choices[2]["to"], "4", "Ziel")
	eq(choices[2]["requires"], {"item": "Seil"}, "Bedingung")
	eq(choices[2]["effects"]["add_items"], ["Mehl", "Schlüssel"] as Array[String], "bekommt")
	eq(choices[2]["effects"]["remove_items"], ["Seil"] as Array[String], "verliert")
	eq(choices[2]["effects"]["hp"], -1, "LP-Änderung")
	eq(story.validate(), PackedStringArray(), "ohne Hinweise")


func _load(id: String, data: Dictionary) -> void:
	data["id"] = id
	BookStore.write_file(editor.store.book_path(id), JSON.stringify(data).to_utf8_buffer())
	editor.edit_book(id)
	await _frames()
	ok(_book() != null, id + " ist offen")


func _saved() -> Dictionary:
	_book().save()
	return editor.store.load_book(_book().draft.id)


## Alle Bücher auf jeder Seite öffnen, alle Bereiche aufklappen, zwei Felder ändern: Sonst bleibt alles, wie es war.
func test_books_survive_editing() -> void:
	var files: Array[String] = ["res://tests/fixtures/wahn/spukbuch.json", "res://tests/fixtures/wahn/wahnbuch.json"]
	for file: String in DirAccess.get_files_at("res://stories"):
		files.append("res://stories/" + file)
	for file: String in files:
		var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
		if not original.has("pages"):
			continue
		await _load("pruefling", original)
		await _type(_field("subtitle"), "Neu")
		for page_id: String in original["pages"]:
			_book().show_page(page_id)
			for key: String in _book().fields.keys():
				if key.ends_with("effects") and _book().fields.has(key) and (_book().fields[key] as Button).text.begins_with("+"):
					(_book().fields[key] as Button).pressed.emit()
			ok(_book().get_combined_minimum_size().x <= 1500.0, "%s, Seite %s passt in die Breite" % [file, page_id])
		_book().show_page(original["start"])
		await _frames()
		await _type(_field("title"), "Anders")
		await _click(_book().back_button)
		original["subtitle"] = "Neu"
		original["pages"][original["start"]]["title"] = "Anders"
		eq(editor.store.load_book("pruefling"), original, file + ": nur die zwei Felder sind anders")


func test_unknown_combinations_survive() -> void:
	var page: Dictionary = {"title": "Eins", "text": "Es ist still. Sehr still.", "ending": "neutral", "choices": [
		{"text": "Weg", "to": "1", "again": true, "phantom": false, "requires": {"not_flag": "x", "sanity_max": 3.0}, "effects": {"attributes": {"mut": 1.0}, "set_flags": []}}],
		"shifts": [{"from": "Fehlt.", "to": "Fehlt auch.", "sanity_min": 2.0}], "unbekannt": {"tief": [1.0, 2.0]}}
	var data: Dictionary = {"title": "Seltsam", "start": "1", "eigenes": "ja", "pages": {"1": page}}
	var original: Dictionary = data.duplicate(true)
	await _load("seltsam", data)
	await _click(_book().page_buttons["1"])
	await _type(_field("title"), "Zwei")
	original["id"] = "seltsam"
	original["pages"]["1"]["title"] = "Zwei"
	eq(_saved(), original, "nur der Titel ist anders")


func test_simple_view_stays_simple() -> void:
	await _open_new("leer")
	ok(not _book().again_button.visible, "kein zweiter Durchgang")
	await _click(_book().page_buttons["1"])
	eq((_field("effects") as Button).text, "+  Besondere Effekte", "eingeklappt")
	for key: String in ["shift_add", "note_add", "again_add", "choice0/phantom", "choice0/if_add"]:
		ok(not _book().fields.has(key), key + " ist nicht zu sehen")
	await _click(_field("effects"))
	ok(_book().fields.has("note_add"), "aufgeklappt")
	ok(not _book().fields.has("mad_text"), "ohne Verstand kein Text für Verstörte")
	await _click(_field("effects"))
	ok(not _book().fields.has("note_add"), "wieder zu")


func test_book_effects() -> void:
	await _open_new("leer")
	await _plus("sanity", 2)
	await _choose("madness_page", "3")
	await _type(_field("madness_text"), "Alles dreht sich")
	await _type(_field("sanity_name"), "Mut")
	await _plus("mad_at", 1)
	await _click(_field("sanity_color#7a1f1c"))
	await _choose("mood", "deep")
	await _click(_field("book_effects"))
	await _choose("aftermath", "gold")
	await _click(_field("note_color#5a1512"))
	ok((_field("book_effects") as Button).text.contains("(2)"), "Anzahl in der Kopfzeile")
	var story: Story = Story.from_data(_saved())
	ok(story != null, "lädt: " + Story.last_error)
	eq([story.max_sanity, story.mad_at, story.sanity_name, story.madness_page, story.madness_text, story.mood, story.aftermath],
		[2, 2, "Mut", "3", "Alles dreht sich", "deep", "gold"], "alles gesetzt")
	eq([story.sanity_color, story.note_color], [Color("#7a1f1c"), Color("#5a1512")], "Farben")
	await _choose("aftermath", "")
	await _type_nothing(_field("madness_text"))
	ok(not _saved().has("aftermath") and not _saved().has("madness_text"), "wieder entfernt")


func _type_nothing(control: Control) -> void:
	await _type(control, "")
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_DELETE
	event.pressed = true
	tree.root.push_input(event)
	await _frames()


func test_sentences_that_change() -> void:
	await _open_new("leer")
	await _click(_book().page_buttons["1"])
	await _type(_field("text"), "Ein Anfang. „Hörst du das?“, fragt sie. Das Haus schläft.")
	await _click(_field("effects"))
	eq(BookDraft.sentences(_book().draft.pages()["1"]), ["Ein Anfang.", "„Hörst du das?“, fragt sie.", "Das Haus schläft."] as Array[String], "Sätze")
	await _choose("shift_add", "Das Haus schläft.")
	await _type(_field("shift0/to"), "Das Haus wacht.")
	ok(not (_field("shift0/warning") as Label).visible, "Satz steht im Text")
	await _choose("shift0/if_add", "again")
	await _choose("shift0/if_add", "flag")
	await _type(_field("shift0/if/flag"), "wach")
	eq(_saved()["pages"]["1"]["shifts"], [{"from": "Das Haus schläft.", "to": "Das Haus wacht.", "again": true, "flag": "wach"}], "gespeichert")
	await _type(_field("text"), "Ein Anfang. Das Haus ruht sich aus.")
	ok((_field("shift0/warning") as Label).visible, "Warnung sofort beim Tippen")
	eq(_saved()["pages"]["1"]["shifts"].size(), 1, "nichts gelöscht")
	ok(_problem_texts().any(func(text: String) -> bool: return text.contains("steht aber nicht mehr im Text")), "auch beim Prüfen")
	await _choose("shift0/from", "Das Haus ruht sich aus.")
	ok(not (_field("shift0/warning") as Label).visible, "neu zugeordnet")
	(_field("text") as TextEdit).select(0, 12, 0, 20)
	await _click(_field("shift0/mark"))
	eq(_saved()["pages"]["1"]["shifts"][0]["from"], "Das Haus", "markierter Text")
	await _click(_field("shift0/if/again/remove"))
	await _click(_field("shift0/if/flag/remove"))
	eq(_saved()["pages"]["1"]["shifts"], [{"from": "Das Haus", "to": "Das Haus wacht."}], "Bedingungen entfernt")
	(_field("text") as TextEdit).deselect()
	(_field("shift0/to") as TextEdit).deselect()
	await _click(_field("shift_mark"))
	ok(editor.toast_text().contains("Markiere"), "ohne Markierung ein Hinweis")
	await _click(_field("shift0/remove"))
	ok(not _saved()["pages"]["1"].has("shifts"), "Verwandlung entfernt")


func _problem_texts() -> Array:
	return _book().draft.problems().map(func(problem: Dictionary) -> String: return problem["text"])


func test_notes_and_conditions() -> void:
	await _open_new("tiefe")
	await _click(_book().page_buttons["1"])
	await _click(_field("effects"))
	await _click(_field("note_add"))
	await _type(_field("note0/text"), "Hinter dir!")
	eq((_field("note0/length") as Label).text, "11 von 30 Zeichen", "Längenhinweis")
	for key: String in ["item", "not_item", "flag", "not_flag", "sanity_min", "sanity_max", "again"]:
		await _choose("note0/if_add", key)
	await _type(_field("note0/if/item"), "Glocke")
	await _type(_field("note0/if/not_item"), "Brot")
	await _type(_field("note0/if/flag"), "laut")
	await _type(_field("note0/if/not_flag"), "leise")
	await _plus("note0/if/sanity_max", 3)
	ok(not _book().fields.has("note0/if_add"), "alle Bedingungen vergeben")
	eq(_saved()["pages"]["1"]["notes"], [{"text": "Hinter dir!", "item": "Glocke", "not_item": "Brot", "flag": "laut", "not_flag": "leise",
		"sanity_min": 1.0, "sanity_max": 4.0, "again": true}], "alle Bedingungen")
	ok(_problem_texts().any(func(text: String) -> bool: return text.contains("„laut“ wird verlangt, aber nirgends gesetzt")), "Merkzeichen fehlt")
	await _type(_field("set_flags"), "laut, wach")
	eq(_saved()["pages"]["1"]["effects"]["set_flags"], ["laut", "wach"], "Merkzeichen")
	ok(not _problem_texts().any(func(text: String) -> bool: return text.contains("„laut“")), "jetzt gesetzt")
	for key: String in ["item", "not_item", "flag", "not_flag", "sanity_min", "sanity_max", "again"]:
		await _click(_field("note0/if/%s/remove" % key))
	eq(_saved()["pages"]["1"]["notes"], [{"text": "Hinter dir!"}], "Bedingungen entfernt")
	await _click(_field("note0/remove"))
	await _type_nothing(_field("set_flags"))
	ok(not _saved()["pages"]["1"].has("notes") and not _saved()["pages"]["1"].has("effects"), "alles entfernt")


func test_other_texts_and_endings() -> void:
	await _open_new("tiefe")
	await _click(_book().page_buttons["1"])
	await _click(_field("effects"))
	await _type(_field("mad_text"), "Das Licht ruft.")
	await _choose("again_add", "any")
	await _type(_field("again/any"), "Schon wieder hier.")
	await _choose("again_add", "10")
	await _type(_field("again/10"), "Es schlief doch.")
	ok(_book().again_button.visible, "zweiter Durchgang wird angeboten")
	var page: Dictionary = _saved()["pages"]["1"]
	eq(page["mad_text"], "Das Licht ruft.", "Text für Verstörte")
	eq(page["again"], {"any": "Schon wieder hier.", "10": "Es schlief doch."}, "zweiter Durchgang")
	await _click(_field("again/any/remove"))
	await _click(_field("again/10/remove"))
	await _type_nothing(_field("mad_text"))
	ok(not _saved()["pages"]["1"].has("again") and not _saved()["pages"]["1"].has("mad_text"), "entfernt")
	ok(not _book().again_button.visible, "und nicht mehr angeboten")
	await _click(_book().page_buttons["10"])
	await _click(_field("effects"))
	await _type(_field("ending_label"), "Ende – Ruhe")
	await _choose("aftermath", "gold")
	eq([_saved()["pages"]["10"]["ending_label"], _saved()["pages"]["10"]["aftermath"]], ["Ende – Ruhe", "gold"], "Endseite")
	await _choose("aftermath", "")
	await _type_nothing(_field("ending_label"))
	ok(not _saved()["pages"]["10"].has("ending_label") and not _saved()["pages"]["10"].has("aftermath"), "entfernt")


func test_rebuilding_leaves_no_orphans() -> void:
	await _open_new("lebendig")
	_book().show_page("4")
	await _frames()
	var before_count: int = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) as int
	for page_id: String in _book().draft.page_ids() + ([""] as Array[String]):
		_book().show_page(page_id)
		await _frames()
	eq(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) as int, before_count, "keine verwaisten Knoten")


func test_choice_effects() -> void:
	await _open_new("tiefe")
	await _click(_book().page_buttons["1"])
	var before_edit: Dictionary = _book().draft.pages()["1"]["choices"][0].duplicate(true)
	await _click(_field("choice0/effects"))
	await _type(_field("choice0/mad_text"), "Dem Licht folgen")
	await _click(_field("choice0/sanity").get_child(0))
	await _type(_field("choice0/set_flags"), "mutig")
	await _choose("choice0/if_add", "sanity_min")
	await _plus("choice0/if/sanity_min", 1)
	await _choose("choice0/if_add", "sanity_max")
	await _plus("choice0/if/sanity_max", 4)
	await _choose("choice0/if_add", "not_flag")
	await _type(_field("choice0/if/not_flag"), "müde")
	var choice: Dictionary = _saved()["pages"]["1"]["choices"][0]
	eq(choice["mad_text"], "Dem Licht folgen", "Text für Verstörte")
	eq(choice["effects"], {"sanity": -1.0, "set_flags": ["mutig"]}, "Folgen")
	eq(choice["requires"], {"sanity_min": 2.0, "sanity_max": 5.0, "not_flag": "müde"}, "Bedingungen")
	for key: String in ["sanity_min", "sanity_max", "not_flag"]:
		await _click(_field("choice0/if/%s/remove" % key))
	await _type_nothing(_field("choice0/set_flags"))
	await _type_nothing(_field("choice0/mad_text"))
	await _click(_field("choice0/sanity").get_child(2))
	eq(_book().draft.pages()["1"]["choices"][0], before_edit, "alles wieder entfernt")
	await _click(_field("choice_add"))
	await _type(_field("choice2/text"), "Weiterschlafen")
	await _click(_field("choice2/effects"))
	await _click(_field("choice2/phantom"))
	ok(not _book().fields.has("choice2/to"), "eine Scheinwahl hat kein Ziel")
	await _type(_field("choice2/phantom_text"), "Du bist hellwach.")
	await _choose("choice2/if_add", "again")
	await _choose("choice2/if_add", "item")
	await _type(_field("choice2/if/item"), "Taschenlampe")
	eq(_saved()["pages"]["1"]["choices"][2], {"text": "Weiterschlafen", "to": "", "phantom": true, "phantom_text": "Du bist hellwach.",
		"again": true, "requires": {"item": "Taschenlampe"}}, "Scheinwahl")
	eq(_problem_texts(), [], "ohne Beanstandung")
	await _click(_field("choice2/phantom"))
	eq(_saved()["pages"]["1"]["choices"][2], {"text": "Weiterschlafen", "to": "", "requires": {"item": "Taschenlampe"}}, "wieder echt")
	ok(_book().fields.has("choice2/to"), "mit Ziel")


func test_play_as_second_run() -> void:
	var id: String = await _open_new("lebendig")
	var seen: Array = []
	editor.play_again_requested.connect(func(path: String, ending: String) -> void: seen.append([path, ending]))
	await _click(_book().again_button)
	await _click(_field("after/7"))
	eq(seen, [[editor.store.book_path(id), "7"]], "Buch und Ende")
	eq(editor.visible, false, "Editor ist zu")


func test_check_lists_problems_and_jumps() -> void:
	await _open_new("leer")
	await _click(_book().page_buttons["1"])
	await _click(_field("choice_add"))
	await _click(_book().add_button)
	await _click(_book().check_button)
	var texts: Array = _book().draft.problems().map(func(problem: Dictionary) -> String: return problem["text"])
	for part: String in ["noch keine gewählt", "Seite 4 ist unerreichbar", "Seite 4 ist eine (mögliche) Sackgasse", "Seite 4 hat noch keinen Text", "Entscheidung 3 hat keinen Text"]:
		ok(texts.any(func(text: String) -> bool: return text.contains(part)), "gemeldet: %s in %s" % [part, texts])
	eq(_book().draft.problems()[0]["severe"], true, "Schweres zuerst")
	for index: int in texts.size():
		if texts[index].begins_with("Seite 4 ist unerreichbar"):
			await _click(_field("problem%d" % index))
			break
	eq(_book().page_id, "4", "Sprung zur Seite")
	var played: Array[String] = []
	editor.play_requested.connect(func(path: String) -> void: played.append(path))
	await _click(_book().play_button)
	ok(played.is_empty() and _book().fields.has("problem0"), "unspielbares Buch zeigt die Prüfung")


func test_play_and_close_signals() -> void:
	var id: String = await _open_new("klassisch")
	var seen: Array[String] = []
	editor.play_requested.connect(func(path: String) -> void: seen.append(path))
	editor.closed.connect(func() -> void: seen.append("zu"))
	await _click(_book().play_button)
	eq(seen, [editor.store.book_path(id)] as Array[String], "Pfad des Buches")
	eq(editor.visible, false, "Editor ist zu")
	editor.open()
	await _frames()
	var escape: InputEventAction = InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	tree.root.push_input(escape)
	eq(seen.back(), "zu", "Escape schließt aus der Liste")
	ok(tree.root.gui_get_focus_owner() == null, "kein Fokus bleibt hängen")


func test_unsaved_text_is_never_lost() -> void:
	var id: String = await _open_new("leer")
	await _type(_field("title"), "Nicht verlieren")
	ok(editor.store.load_book(id)["title"] != "Nicht verlieren", "noch nicht geschrieben")
	editor.close()
	eq(editor.store.load_book(id)["title"], "Nicht verlieren", "beim Schließen gespeichert")
	editor.open()
	editor.edit_book(id)
	await _frames()
	await _type(_field("attribute1"), "Kochen")
	editor.back()
	ok(editor.store.load_book(id)["hero"]["attributes"].has("Kochen"), "auch ein noch offenes Feld")
	editor.edit_book(id)
	await _frames()
	await _type(_field("title"), "Von selbst")
	await tree.create_timer(BookEditorBook.SAVE_AFTER + 0.3).timeout
	eq(editor.store.load_book(id)["title"], "Von selbst", "nach kurzer Zeit von selbst")
	# Ordner weg: Speichern scheitert, die Ansicht bleibt mit dem Text stehen.
	await _type(_field("title"), "Bleibt da")
	DirAccess.rename_absolute(editor.store.folder(id), dir.path_join("weg"))
	editor.back()
	ok(_book() != null and _book().draft.data["title"] == "Bleibt da", "nichts verworfen")
	ok(editor.toast_text() != "", "mit Meldung")
	DirAccess.rename_absolute(dir.path_join("weg"), editor.store.folder(id))


func test_pages_are_removed_with_care() -> void:
	await _open_new("leer")
	await _click(_book().page_buttons["1"])
	await _click(_book().remove_button)
	eq(editor.question(), "", "Startseite wird nicht gelöscht")
	ok(_book().draft.pages().has("1"), "und bleibt")
	await _click(_book().page_buttons["2"])
	await _click(_book().remove_button)
	ok(editor.question().contains("Seite 1"), "nennt die Verweise")
	await _answer(1)
	ok(_book().draft.pages().has("2"), "behalten")
	await _click(_book().remove_button)
	await _answer(0)
	ok(not _book().draft.pages().has("2"), "gelöscht")
	await _click(_book().add_button)
	eq(_book().page_id, "4", "alte Nummer wird nicht wieder benutzt")


func test_list_copies_exports_removes() -> void:
	var id: String = await _open_new("tiefe")
	await _click(_book().back_button)
	await _click(_list().rows[id]["copy"])
	eq(_list().rows.size(), 2, "Kopie in der Liste")
	picks = [dir.path_join("raus")]
	await _click(_list().rows[id]["export"])
	eq(Abook.read(dir.path_join("raus.abook"))["error"], "", "Paket mit Endung geschrieben")
	await _click(_list().rows[id]["remove"])
	await _answer(1)
	eq(_list().rows.size(), 2, "behalten")
	await _click(_list().rows[id]["remove"])
	await _answer(0)
	eq(_list().rows.has(id), false, "gelöscht")
	picks = [dir.path_join("raus.abook")]
	await _click(_list().import_button)
	eq(_list().rows.has(id), true, "wieder eingelesen")
	for answer: int in [2, 1, 0]: # abbrechen, Kopie, ersetzen
		picks = [dir.path_join("raus.abook")]
		await _click(_list().import_button)
		await _answer(answer)
		eq(_list().rows.size(), 2 if answer == 2 else 3, "Antwort %d" % answer)
	BookStore.write_file(dir.path_join("kaputt.abook"), "nichts".to_utf8_buffer())
	picks = [dir.path_join("kaputt.abook")]
	await _click(_list().import_button)
	ok(editor.question().contains("nicht übernommen"), "kaputtes Paket wird erklärt")
	await _answer(0)


func test_sources_view() -> void:
	var id: String = editor.store.create("klassisch")
	DirAccess.make_dir_recursive_absolute(dir.path_join("quelle"))
	editor.store.export_book(id, dir.path_join("quelle/a.abook"))
	editor.store.remove(id)
	editor.show_books()
	await _frames()
	await _click(_list().sources_button)
	for path: String in ["gibt_es_nicht", "quelle"]:
		picks = [dir.path_join(path)]
		await _click((editor.view as BookEditorSources).add_button)
	var view: BookEditorSources = editor.view
	eq(view.entries.size(), 2, "zwei Quellen")
	ok(view.entries[0]["error"] != "", "fehlender Ordner wird gemeldet")
	await _click(view.entries[1]["books"][id])
	ok(editor.store.is_own(id), "Buch geholt")
	await _click(view.entries[0]["remove"])
	await _answer(0)
	eq(view.entries.size(), 1, "Quelle entfernt")
	eq(BookSources.new(dir).sources.size(), 1, "gespeichert")
	eq(view.entries[0]["books"][id].text, "Noch einmal holen", "steht schon im Regal")
	view.address_line.text = "quatsch"
	await _click(view.address_button)
	ok(editor.toast_text().contains("github.com/name/repo"), "Beispiel statt Rätselraten")
	eq(view.entries.size(), 1, "nichts eingetragen")
	editor.open_sources()
	await _frames()
	view = editor.view
	await _click(view.back_button)
	ok(not editor.visible, "aus dem Hauptmenü geht es dorthin zurück")


func test_cover_import() -> void:
	var id: String = await _open_new("leer")
	var photo: Image = Image.create(600, 800, false, Image.FORMAT_RGBA8)
	photo.fill(Color.SADDLE_BROWN)
	photo.fill_rect(Rect2i(150, 200, 300, 422), Color.DARK_GREEN)
	photo.save_png(dir.path_join("foto.png"))
	picks = [dir.path_join("foto.png")]
	await _click(_field("cover"))
	var view: BookEditorCover = editor.view as BookEditorCover
	ok(view != null, "Cover-Ansicht")
	if view == null:
		return
	var wanted: Array[Vector2] = [Vector2(150, 200), Vector2(450, 200), Vector2(450, 622), Vector2(150, 622)]
	for index: int in 4:
		var from: Vector2 = view.canvas.global_position + view.canvas.to_screen(view.canvas.corners[index])
		var to: Vector2 = view.canvas.global_position + view.canvas.to_screen(wanted[index])
		_mouse(from, true)
		var move: InputEventMouseMotion = InputEventMouseMotion.new()
		move.position = to
		move.global_position = to
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		tree.root.push_input(move)
		_mouse(to, false)
		ok(view.canvas.corners[index].distance_to(wanted[index]) < 1.5, "Ecke %d sitzt: %s" % [index, view.canvas.corners[index]])
	await _click(view.accept_button)
	ok(_book() != null, "zurück im Buch")
	var cover: Image = Image.new()
	cover.load_png_from_buffer(FileAccess.get_file_as_bytes(editor.store.cover_path(id)))
	eq(cover.get_size(), BookImages.COVER_SIZE, "Covermaß")
	for spot: Vector2i in [Vector2i(20, 20), Vector2i(1387, 20), Vector2i(1387, 1959), Vector2i(20, 1959), Vector2i(700, 900)]:
		ok(cover.get_pixelv(spot).is_equal_approx(Color.DARK_GREEN), "nur Deckel bei %s" % spot)
	ok(Color.from_string(editor.store.load_book(id)["cover_color"], Color.BLACK).g > 0.3, "Rückenfarbe passt")
	await _click(_field("cover_remove"))
	eq(editor.store.has_cover(id), false, "Cover entfernt")


func test_picture_import() -> void:
	var id: String = await _open_new("leer")
	await _click(_book().page_buttons["1"])
	Image.create(400, 300, false, Image.FORMAT_RGB8).save_jpg(dir.path_join("bild.jpg"))
	for round_index: int in 2:
		picks = [dir.path_join("bild.jpg")]
		await _click(_field("picture_own"))
		var view: BookEditorPicture = editor.view as BookEditorPicture
		ok(view != null, "Bild-Ansicht")
		view.canvas.zoom(0.8)
		await _click(view.woodcut)
		await _click(view.accept_button)
		eq(_book().page_id, "1", "zurück auf der Seite")
	eq(editor.store.pictures(id).size(), 1, "ersetztes Bild ist weg")
	var name: String = editor.store.load_book(id)["pages"]["1"]["illustration"]
	eq(PagePicture.own_texture(editor.store.folder(id).path_join(name)).get_size(), Vector2(880, 620), "Seitenformat")
	await _click(_field("picture_shipped"))
	await _click(_field("shipped/forest"))
	eq(editor.store.load_book(id)["pages"]["1"]["illustration"], "forest", "Bild aus dem Spiel")
	eq(editor.store.pictures(id).size(), 0, "eigenes Bild aufgeräumt")
	BookStore.write_file(dir.path_join("kein.png"), "das ist gar kein Bild, sondern Text".to_utf8_buffer())
	picks = [dir.path_join("kein.png")]
	await _click(_field("picture_own"))
	ok(_book() != null and editor.toast_text().contains("kein lesbares"), "verständliche Meldung")


func test_thick_book_is_checked_in_steps() -> void:
	var pages: Dictionary = {}
	for number: int in range(1, 91):
		pages[str(number)] = {"title": "Seite %d" % number, "text": "Weiter."}
		if number < 90:
			pages[str(number)]["choices"] = [{"text": "Weiter", "to": str(number + 1)}]
	pages["90"]["ending"] = "victory"
	pages["7"]["choices"].append({"text": "", "to": "8"})
	DirAccess.make_dir_recursive_absolute(editor.store.folder("dick"))
	FileAccess.open(editor.store.book_path("dick"), FileAccess.WRITE).store_string(
		JSON.stringify({"id": "dick", "title": "Dick", "start": "1", "hero": {"hp": 10}, "pages": pages}))
	editor.edit_book("dick")
	await _frames()
	var kept: Button = _book().page_buttons["5"]
	await _click(kept)
	eq([_book().page_id, _book().page_buttons["5"] == kept, kept.button_pressed], ["5", true, true], "Liste bleibt beim Blättern stehen")
	eq(_book().draft.unmeasured().size(), 90, "noch nichts geprüft")
	_book().show_problems()
	eq(_book().fields.has("problem0"), false, "Prüfung läuft noch")
	_book().show_page("6")
	await _frames(5)
	ok(_book().fields.has("title") and not _book().fields.has("problem0"), "Weggehen bricht die Prüfung ab")
	_book().show_problems()
	for _index: int in 300:
		if _book().fields.has("problem0"):
			break
		await tree.process_frame
	ok(_book().fields.has("problem0"), "Ergebnis erscheint")
	eq(_book().draft.unmeasured(), [] as Array[String], "alles geprüft")
	_book().draft.put(_book().draft.pages()["9"], "text", "Neu.")
	eq(_book().draft.unmeasured(), ["9"] as Array[String], "nur die geänderte Seite noch einmal")
