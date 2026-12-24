extends "res://tests/test_case.gd"
## Texte, die sich verwandeln, Randnotizen, Scheinwahlen und das Gedächtnis des Buches.

const BOOK: String = "res://tests/fixtures/wahn/spukbuch.json"
const PAGE: Rect2 = Rect2(0, 0, 1024, 1448)

var story: Story
var state: GameState


func before() -> void:
	story = Story.load_file(BOOK)
	state = GameState.create(story)


func _hints(change: Callable) -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BOOK))
	change.call(data)
	var dir: String = fresh_dir("extras")
	var file: FileAccess = FileAccess.open(dir.path_join("buch.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var changed: Story = Story.load_file(dir.path_join("buch.json"))
	wipe(dir)
	return Story.last_error if changed == null else "\n".join(changed.validate())


func test_book_fields_and_validation() -> void:
	eq(story.validate(), PackedStringArray(), "Testbuch ohne Meldungen")
	eq([story.mood, story.remembers, story.sanity_name], ["deep", true, "Stille"], "Buchfelder")
	eq([story.aftermath_of("8"), story.aftermath_of("4")], ["wet", "gold"], "Endseite geht vor")
	eq([story.sanity_color, story.note_color], [Color("#6a5a78"), Color("#5a2018")], "Farben")
	eq(GameState.attribute_name("mut"), "Mut", "Mut")
	eq(Story.load_file("res://tests/fixtures/gut/testbuch.json").remembers, false, "andere Bücher merken sich nichts")
	ok("Es träumt" in _hints(func(d: Dictionary) -> void: d["pages"]["1"]["shifts"][0]["from"] = "Es träumt"), "Tippfehler in from")
	ok("77" in _hints(func(d: Dictionary) -> void: d["pages"]["1"]["again"]["77"] = "x"), "unbekannte Seite in again")
	ok("„2“" in _hints(func(d: Dictionary) -> void: d["pages"]["1"]["again"]["2"] = "x"), "again nennt kein Ende")
	ok("phantom_text" in _hints(func(d: Dictionary) -> void: d["pages"]["1"]["choices"][0].erase("phantom_text")), "phantom_text fehlt")
	ok("from" in _hints(func(d: Dictionary) -> void: d["pages"]["1"]["shifts"][0].erase("from")), "from fehlt")
	ok("deeep" in _hints(func(d: Dictionary) -> void: d["mood"] = "deeep"), "unbekannte Stimmung")
	ok("goold" in _hints(func(d: Dictionary) -> void: d["pages"]["4"]["aftermath"] = "goold"), "unbekannte Nachwirkung")
	ok("aftermath" in _hints(func(d: Dictionary) -> void: d["pages"]["2"]["aftermath"] = "gold"), "Nachwirkung ohne Ende")
	ok("Sackgasse" in _hints(func(d: Dictionary) -> void:
		d["pages"]["2"]["choices"] = [{"text": "x", "phantom": true, "phantom_text": "y"}]), "Scheinwahl hilft nicht aus der Sackgasse")


func test_named_sanity() -> void:
	state.choose(1)
	eq(state.changes, ["−3 Stille"] as Array[String], "eigener Name")
	story.pages["2"]["choices"][0]["requires"] = {"sanity_min": 5}
	ok("Stille" in str(state.options()[0]["reason"]), "Grund nennt den Namen")
	state.sanity = 0
	eq(state.options()[0]["text"], "Alles wird laut …", "eigener Text")


func test_text_precedence_and_memory() -> void:
	ok(state.page_text().begins_with("Das Meer liegt"), "erster Durchgang")
	state = GameState.create(story, {"runs": 1, "last": "8", "endings": ["8"]})
	eq(state.page_text(), "Du warst schon hier.", "any")
	state = GameState.create(story, {"runs": 2, "last": "4", "endings": ["8", "4"]})
	eq(state.page_text(), "Der Bus hat dich zurückgebracht.", "letztes Ende geht vor")
	var copy: GameState = GameState.from_dict(story, JSON.parse_string(JSON.stringify(state.to_dict())))
	eq(copy.page_text(), state.page_text(), "steht im Spielstand")
	eq(copy.snapshot().page_text(), state.page_text(), "und im Abbild")
	state.entry_sanity = 3
	eq(state.page_text(), "Das Meer sieht dich an.", "mad_text geht vor")
	var old: Dictionary = state.to_dict()
	old.erase("memory")
	eq(GameState.from_dict(story, old).runs, 0, "ohne Feld wie beim ersten Mal")
	old["memory"] = "x"
	eq(GameState.from_dict(story, old) == null, true, "kaputtes Feld abgelehnt")


func test_notes_and_shifts_of_a_page() -> void:
	eq(state.page_notes(), ["Dreh um. Bitte.", "Bleib wach!"] as Array[String], "klar")
	eq(state.page_shifts().size(), 1, "nur was im Text steht und zum Helden passt")
	state.items.append("Muschel")
	eq(state.page_shifts().size(), 2, "Bedingung mit Gegenstand")
	state.entry_sanity = 3
	eq(state.page_notes(), ["Dreh um. Bitte.", "Schlaf ruhig."] as Array[String], "verstört")
	eq(state.page_shifts()[0]["to"], "Das Meer hat dich angesehen, und es hat genug gesehen.", "anderer Satz")
	story.pages["1"]["notes"].remove_at(0)
	state.runs = 1
	eq(state.page_notes(), ["Schlaf ruhig.", "Du bist spät dran."] as Array[String], "again")
	story.pages["1"]["notes"].append({"text": "zu viel", "again": false, "requires": {}})
	eq(state.page_notes().size(), 2, "höchstens zwei")


func test_extras_without_sanity() -> void:
	var plain: Story = Story.load_file("res://tests/fixtures/gut/testbuch.json")
	plain.pages["1"]["notes"] = [{"text": "Seil!", "again": false, "requires": {"item": "Seil"}},
		{"text": "Kein Seil", "again": false, "requires": {"not_item": "Seil"}},
		{"text": "Merkmal", "again": false, "requires": {"flag": "im_wald"}}] as Array[Dictionary]
	state = GameState.create(plain)
	eq(state.page_notes(), ["Seil!"] as Array[String], "Gegenstand")
	state.choose(0)
	state.choose(0)
	eq(state.page_notes(), ["Kein Seil", "Merkmal"] as Array[String], "nach dem Wald")


func test_phantom_choice() -> void:
	var options: Array[Dictionary] = state.options()
	eq(options.size(), 3, "Scheinwahl mit nicht erfüllter Bedingung fehlt")
	eq([options[0]["kind"], options[0]["enabled"]], ["phantom", true], "sieht wählbar aus")
	ok(story.has_page(options[0]["to"]) and not options[0]["to"] in ["1", "2"], "nennt wie jede andere eine Seite")
	eq(state.choose(0), false, "führt nirgends hin")
	eq(state.page_id, "1", "gleiche Seite")
	eq(state.fade_phantom(1), false, "echte Wahl verblasst nicht")
	eq(state.fade_phantom(0), true, "verblasst")
	eq(state.fade_phantom(0), false, "nur einmal")
	eq([state.options()[0]["text"], state.options()[0]["enabled"], state.options()[0]["to"]],
		["Es fährt kein Bus. Es fuhr nie einer.", false, ""], "danach tot")
	eq(state.options()[1]["text"], "In die Tiefe blicken", "Nummern bleiben stehen")
	state.choose(1)
	state.choose(0)
	eq(state.options()[0]["enabled"], true, "neu betreten: wieder da")
	eq(state.options().size(), 4, "jetzt auch die zweite")
	story.pages["1"]["choices"].resize(1)
	eq(state.options()[1]["kind"], "restart", "eine Scheinwahl allein lässt niemanden stecken")


#region Darstellung

func _view(shown: GameState) -> PageView:
	var view: PageView = PageView.new()
	tree.root.add_child(view)
	view.show_state(shown)
	view.settle()
	return view


func _close(view: PageView) -> void:
	view.queue_free()
	await tree.process_frame


## Alle Wörter samt Ort, die nicht zur Verwandlung gehören, bleiben stehen.
func test_shift_keeps_everything_else_in_place() -> void:
	var text: String = "Eins zwei drei vier. %s Danach folgt noch ein langer Satz, der umbrechen muss und dabei stehen bleibt."
	var pairs: Array = [["Er schläft.", "Er wacht nun schon sehr lange und wartet auf dich."],
		["Er wacht nun schon sehr lange und wartet auf dich.", "Er schläft."], ["Kurz.", "Lang."], ["Weg damit.", ""]]
	for width: float in [420.0, 600.0, 816.0]:
		for pair: Array in pairs:
			var setter: Typesetter = Typesetter.new(text % pair[0], PageStyle.BODY, 40, width, 90.0, 2, [{"from": pair[0], "to": pair[1]}])
			eq(setter.visible_text(), (text % pair[0]).replace("  ", " "), "vorher")
			var label: String = "%s → %s bei %d" % [pair[0], pair[1], width]
			eq(setter.swaps.size(), 1, label + ": Verwandlung vorbereitet")
			var fixed: Array = setter.fixed_words()
			var height: float = setter.height
			setter.swaps[0]["progress"] = 1.0
			eq(setter.visible_text(), " ".join((text % pair[1]).split(" ", false)), label + ": nachher")
			eq(setter.fixed_words(), fixed, label + ": der Rest steht")
			eq(setter.height, height, label + ": Höhe bleibt")
			for word: Dictionary in setter.visible_words():
				ok(word["x"] >= 0.0 and word["x"] + word["width"] <= width + 0.5, label + ": in der Breite")
			_expect_no_overlap(setter, label)
	eq(Typesetter.new("Nichts davon.", PageStyle.BODY, 40, 400.0, 0.0, 0, [{"from": "fehlt", "to": "x"}]).swaps.size(), 0, "fehlender Satz wird übergangen")


func _expect_no_overlap(setter: Typesetter, label: String) -> void:
	var end: Dictionary = {}
	var words: Array[Dictionary] = setter.visible_words()
	words.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["line"] < b["line"] or (a["line"] == b["line"] and a["x"] < b["x"]))
	for word: Dictionary in words:
		ok(word["x"] >= float(end.get(word["line"], -1.0)), "%s: „%s“ überlappt nicht" % [label, word["text"]])
		end[word["line"]] = word["x"] + word["width"]


func test_shift_timing() -> void:
	var view: PageView = _view(state)
	var page: RightPage = view.right_page()
	var heard: Array[int] = [0]
	view.ink_moved.connect(func() -> void: heard[0] += 1)
	var before_text: String = page.set_text()
	page._process(7.5)
	eq(page.set_text(), before_text, "vor 8 Sekunden geschieht nichts")
	page._process(7.0)
	page._process(0.4)
	eq(heard[0], 1, "ein Geräusch")
	page._process(1.6)
	ok("Es liest. Mit." in page.set_text() and not "Es schläft" in page.set_text(), "verwandelt: " + page.set_text())
	view.refresh(state)
	ok("Es liest. Mit." in view.right_page().set_text(), "bleibt so, solange die Seite offen ist")
	view.show_state(state)
	ok("Es schläft. Noch." in view.right_page().set_text(), "neu aufgeschlagen von vorn")
	await _close(view)


func test_pointing_hurries_the_shift() -> void:
	var view: PageView = _view(state)
	var page: RightPage = view.right_page()
	page._process(1.0)
	view.set_hovered(1)
	page._process(2.5)
	page._process(1.0)
	ok("Es schläft. Noch." in page.set_text(), "frühestens nach 4 Sekunden")
	page._process(0.6)
	page._process(2.0)
	ok("Es liest. Mit." in page.set_text(), "danach sofort")
	await _close(view)


func test_nothing_shifts_while_turning_or_closing() -> void:
	var view: PageView = PageView.new()
	tree.root.add_child(view)
	view.show_state(state)
	view.right_page()._process(60.0)
	ok("Es schläft. Noch." in view.right_page().set_text(), "erst nach dem Aufschlagen zählt die Lesezeit")
	view.settle()
	view.rest()
	view.right_page()._process(60.0)
	ok("Es schläft. Noch." in view.right_page().set_text(), "beim Zuklappen beginnt nichts mehr")
	await _close(view)


func test_phantom_dissolves_on_the_page() -> void:
	var view: PageView = _view(state)
	var page: RightPage = view.right_page()
	var rects: Array[Rect2] = page.option_rects.duplicate()
	eq(page.option_text(0), "Den Bus nehmen", "vorher")
	state.fade_phantom(0)
	view.dissolve(0, state)
	page._process(5.0)
	eq(page.option_text(0), "Es fährt kein Bus. Es fuhr nie einer.", "nachher")
	eq(page.option_rects, rects, "die anderen Wahlen bleiben stehen")
	view.set_hovered(0)
	eq(page.hovered, -1, "tot")
	await _close(view)


## Schriftgrad und Umbruch bleiben nach dem Wurf, und das Ergebnis hat Platz.
func test_layout_survives_the_roll() -> void:
	for book: String in ["res://stories/schatten_ueber_grauenfels.json", "res://tests/fixtures/wahn/wahnbuch.json"]:
		var rolling: Story = Story.load_file(book)
		for page_id: String in rolling.pages:
			state = GameState.create(rolling)
			state.items = ["Silberglocke", "Brot", "Kurzschwert"]
			state.page_id = page_id
			var index: int = range(state.options().size()).filter(func(i: int) -> bool: return state.needs_roll(i)).pop_front() \
				if range(state.options().size()).any(func(i: int) -> bool: return state.needs_roll(i)) else -1
			if index < 0:
				continue
			var view: PageView = _view(state)
			var page: RightPage = view.right_page()
			var words: Array = page.placed_words()
			var size_px: int = page.font_size
			state.choose(index, 14)
			if state.pending.is_empty():
				await _close(view)
				continue
			view.refresh(state)
			eq(page.font_size, size_px, "Seite %s: Schriftgrad" % page_id)
			eq(page.placed_words(), words, "Seite %s: Umbruch" % page_id)
			ok(page.text_rect.end.y <= page.header_top(), "Seite %s: Ergebnis unter dem Text" % page_id)
			await _close(view)
			view = _view(state)
			eq(view.right_page().placed_words(), words, "Seite %s: auch nach dem Laden gleich" % page_id)
			await _close(view)


## Notizen liegen im Freien, immer am selben Ort.
func test_notes_are_placed_freely() -> void:
	for sanity: int in [6, 3]:
		state.entry_sanity = sanity
		var view: PageView = _view(state)
		var page: RightPage = view.right_page()
		var rects: Array[Rect2] = page.note_rects()
		eq(rects.size(), 2, "zwei Notizen")
		expect_notes_free(self, page, "Verstand %d" % sanity)
		view.show_state(state)
		eq(view.right_page().note_rects(), rects, "reproduzierbar")
		await _close(view)
	for character: String in "äöüÄÖÜß„“‚‘…–_!?":
		ok(PageStyle.HAND.has_char(character.unicode_at(0)), "Handschrift hat " + character)


static func expect_notes_free(test: RefCounted, page: RightPage, label: String) -> void:
	var notes: Array[Rect2] = page.note_rects()
	for index: int in notes.size():
		test.ok(PAGE.encloses(notes[index]), label + ": Notiz auf der Seite")
		for taken: Rect2 in page.taken_rects():
			test.ok(not notes[index].intersects(taken), "%s: Notiz %d frei von %s" % [label, index + 1, taken])
		for other: int in index:
			test.ok(not notes[index].intersects(notes[other]), label + ": Notizen übereinander")

#endregion
