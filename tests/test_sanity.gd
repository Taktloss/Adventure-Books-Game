extends "res://tests/test_case.gd"
## Verstand, Verstörung und Wahnsinn (freiwillige Regeln eines Buches).

const BOOK: String = "res://tests/fixtures/wahn/wahnbuch.json"

var story: Story
var state: GameState


func before() -> void:
	story = Story.load_file(BOOK)
	state = GameState.create(story)


func _texts(of: GameState) -> PackedStringArray:
	return PackedStringArray(of.options().map(func(option: Dictionary) -> String: return option["text"]))


func _reload(from: GameState) -> GameState:
	return GameState.from_dict(story, JSON.parse_string(JSON.stringify(from.to_dict())))


## Lädt das Testbuch mit Änderungen an den Rohdaten.
func _variant(change: Callable) -> Story:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BOOK))
	change.call(data)
	var dir: String = fresh_dir("wahn")
	var file: FileAccess = FileAccess.open(dir.path_join("buch.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var out: Story = Story.load_file(dir.path_join("buch.json"))
	wipe(dir)
	return out


func test_fields_and_defaults() -> void:
	eq(story.validate(), PackedStringArray(), "Testbuch ohne Meldungen")
	eq(story.max_sanity, 6, "Höchstwert")
	eq(story.mad_at, 3, "Schwelle")
	eq(state.sanity, 6, "Anfang")
	eq(state.mad, false, "anfangs klar")
	eq(_variant(func(data: Dictionary) -> void:
		data.erase("mad_at")
		data["hero"]["sanity"] = 7).mad_at, 3, "Vorgabe: Hälfte, abgerundet")
	for bad: float in [0.0, 100.0]:
		eq(_variant(func(data: Dictionary) -> void: data["hero"]["sanity"] = bad) == null, true, "Grenzen 1 bis 99")
	eq(GameState.attribute_name("wissen"), "Wissen", "Wissen")


func test_books_without_sanity_are_unchanged() -> void:
	var plain: Story = Story.load_file("res://tests/fixtures/gut/testbuch.json")
	var reader: GameState = GameState.create(plain)
	eq(plain.max_sanity, 0, "kein Verstand")
	eq(reader.mad, false, "nie verstört")
	ok(not reader.to_dict().has("sanity") and not reader.to_dict().has("entry_sanity") and not reader.to_dict().has("memory"), "Spielstand wie bisher")
	eq(reader.options().size(), 4, "alle Wahlen")


func test_page_effects_and_mad_text() -> void:
	eq(state.page_text(), "Das Meer liegt still.", "klarer Text")
	state.choose(0)
	eq(state.page_id, "2", "erste sichtbare Wahl")
	eq(state.sanity, 3, "Verstand sinkt")
	eq(state.changes, ["−3 Verstand"] as Array[String], "Anzeige")
	eq(state.mad, true, "gleich der Schwelle heißt verstört")
	eq(state.page_text(), "Es schaut herauf.", "maßgeblich ist der Wert nach dem Betreten")
	state.choose(0)
	eq(state.page_text(), "Das Meer sieht dich an.", "bleibt verstört")
	ok(_texts(state).has("Zurückblicken") and not _texts(state).has("In die Tiefe blicken"), "Wahl mit mad_text")


func test_hidden_and_blocked_choices() -> void:
	eq(_texts(state)[0], "In die Tiefe blicken", "sanity_max verborgen")
	eq(state.options().size(), 5, "eine Wahl fehlt ganz")
	state.choose(0)
	state.choose(0)
	eq(state.options().size(), 6, "jetzt sichtbar")
	eq(state.options()[0]["enabled"], true, "und wählbar")
	eq(state.options()[2]["enabled"], false, "sanity_min gesperrt")
	ok("Verstand" in str(state.options()[2]["reason"]), "Grund")
	eq(state.met({"sanity_max": 3.0}), true, "erfüllt")
	eq(state.met({"sanity_min": 4.0}), false, "nicht erfüllt")


## Sichtbare Nummer und Nummer in der Buchdatei unterscheiden sich, sobald eine Wahl verborgen ist.
func test_check_behind_a_hidden_choice() -> void:
	eq(state.needs_roll(2), true, "dritte sichtbare Wahl ist die Probe")
	eq(state.needs_roll(3), false, "die vierte nicht")
	ok(state.choose(2, 11), "Probe")
	eq(state.pending["choice"], 3, "Nummer aus der Buchdatei")
	eq(state.pending["success"], true, "11 + 2 gegen 12")
	eq(state.sanity, 3, "Wahleffekt sofort")
	eq(state.page_text(), "Das Meer liegt still.", "offene Seite ändert ihren Text nicht")
	var copy: GameState = _reload(state)
	eq(copy.pending, state.pending, "Wurf bleibt nach dem Laden")
	eq(copy.sanity, 3, "Verstand gespeichert")
	eq(copy.page_text(), "Das Meer liegt still.", "auch nach dem Laden derselbe Text")
	copy.choose(0)
	eq(copy.page_id, "4", "Erfolgsseite")
	eq(copy.sanity, 5, "Verstand kehrt zurück")
	eq(copy.mad, false, "wieder klar")


func test_sanity_zero_leads_to_madness() -> void:
	state.sanity = 3
	state.choose(0)
	state.page_id = "1"
	state.sanity = 2
	state.choose(0)
	eq(state.page_id, "3", "Flüstern")
	eq(state.sanity, 0, "nie unter 0")
	eq(_texts(state), PackedStringArray(["Dir entgleitet die Wirklichkeit …"]), "nur ein Weg")
	eq(state.options()[0]["kind"], "madness", "Art")
	state.choose(0)
	eq(state.page_id, "9", "Wahnsinnsseite")
	eq(_texts(state)[0], "Neu beginnen", "Ende")
	state = GameState.create(story)
	state.choose(3)
	eq(state.page_id, "9", "tödliche Wahl für den Verstand führt direkt dorthin")


func test_death_before_madness() -> void:
	state.choose(4)
	eq(state.page_id, "8", "LP 0 geht vor")
	eq(_texts(state)[0], "Neu beginnen", "Tod bleibt das Ende, auch mit Verstand 0")
	state = GameState.create(story)
	state.page_id = "3"
	state.hp = 0
	state.sanity = 0
	eq(state.options()[0]["kind"], "death", "auch auf der Seite")


func test_madness_ending_means_zero_sanity() -> void:
	story.pages["1"]["choices"][1]["to"] = "9"
	state.choose(0)
	eq(state.page_id, "9", "Ende")
	eq(state.sanity, 0, "Verstand 0")
	eq(state.hp, 10, "LP bleiben")


func test_saves() -> void:
	state.choose(0)
	eq(_reload(state).to_dict(), state.to_dict(), "Rundlauf")
	var old: Dictionary = state.to_dict()
	old.erase("sanity")
	old.erase("entry_sanity")
	var loaded: GameState = GameState.from_dict(story, old)
	ok(loaded != null and loaded.sanity == 6 and not loaded.mad, "alter Stand ohne Verstand bleibt gültig")
	for bad: Dictionary in [{"sanity": "x"}, {"sanity": -1}, {"entry_sanity": "x"}]:
		eq(GameState.from_dict(story, state.to_dict().merged(bad, true)) == null, true, "abgelehnt: %s" % bad)
	eq(state.snapshot().sanity, state.sanity, "Abbild Verstand")
	eq(state.snapshot().mad, state.mad, "Abbild verstört")


func test_validation() -> void:
	ok("ahnsinnsseite" in "\n".join(_variant(func(data: Dictionary) -> void: data.erase("madness_page")).errors()), "madness_page fehlt")
	ok("ahnsinnsseite" in "\n".join(_variant(func(data: Dictionary) -> void: data["madness_page"] = "77").errors()), "Ziel fehlt")
	var plain: Story = _variant(func(data: Dictionary) -> void: data["hero"].erase("sanity"))
	eq(plain.errors(), PackedStringArray(), "nur Hinweise")
	var hints: String = "\n".join(plain.validate())
	ok("mad_text" in hints and "sanity" in hints, "Hinweise: " + hints)


func test_dead_ends_with_sanity() -> void:
	var cases: Array = [
		[[{"sanity_max": 3}, {"sanity_min": 4}], false], [[{"sanity_max": 3}, {"sanity_min": 5}], true],
		[[{"sanity_max": 3}], true], [[{"sanity_min": 1}], false],
		[[{"sanity_max": 3}, {"sanity_min": 4, "item": "Lampe"}, {"sanity_min": 4, "not_item": "Lampe"}], false],
		[[{"sanity_max": 3}, {"sanity_min": 4, "item": "Lampe"}], true],
	]
	for entry: Array in cases:
		var changed: Story = _variant(func(data: Dictionary) -> void:
			data["pages"]["2"]["choices"] = entry[0].map(func(requires: Dictionary) -> Dictionary:
				return {"text": "x", "to": "1", "requires": requires}))
		eq("Seite 2 ist eine" in "\n".join(changed.validate()), entry[1], str(entry[0]))


func test_random_playthroughs_never_get_stuck() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 3
	var seen: Dictionary = {}
	for _run: int in 400:
		var trial: GameState = GameState.create(story)
		var steps: int = 0
		while steps < 300 and trial.options()[0]["kind"] != "restart":
			var open: Array = range(trial.options().size()).filter(func(index: int) -> bool: return trial.options()[index]["enabled"])
			ok(trial.choose(open[random.randi_range(0, open.size() - 1)], random.randi_range(1, 20)), "Wahl gilt")
			trial = _reload(trial)
			steps += 1
		seen[trial.page_id] = true
	eq(seen.size(), 3, "alle drei Enden erreicht")


func test_pages_show_sanity_and_labels() -> void:
	var view: PageView = PageView.new()
	tree.root.add_child(view)
	view.show_state(state)
	eq(view.right_page().set_text(), "Das Meer liegt still.", "klarer Text")
	eq(view.right_page().is_restless(), false, "ruhiger Satz")
	eq(view.right_page().option_rects.size(), 5, "Trefferflächen nur für sichtbare Wahlen")
	state.choose(0)
	view.show_state(state)
	eq(view.right_page().set_text(), "Es schaut herauf.", "verstörter Text")
	eq(view.right_page().is_restless(), true, "unruhiger Satz")
	state = GameState.create(story)
	state._enter("4")
	view.show_state(state)
	eq(view.right_page().ending_title(), "Ende – Der letzte Bus", "eigene Beschriftung")
	state._enter("9")
	view.show_state(state)
	eq(view.right_page().ending_title(), "Ende – Wahnsinn", "Vorgabe")
	view.queue_free()
	await tree.process_frame


## Die Unruhe ist klein und bei jedem Zeichnen gleich.
func test_unrest_is_small_and_reproducible() -> void:
	var first: Array[Dictionary] = Typesetter.unrest_for(42, 400)
	eq(first, Typesetter.unrest_for(42, 400), "reproduzierbar")
	ok(first != Typesetter.unrest_for(43, 400), "je Seite anders")
	var moved: int = 0
	for entry: Dictionary in first:
		moved += 1 if entry["angle"] != 0.0 else 0
		ok(absf(entry["angle"]) <= deg_to_rad(6.0) and absf(entry["lift"]) <= 0.05, "gut lesbar")
	ok(moved > 20 and moved < 120, "nur einzelne Buchstaben: %d" % moved)
