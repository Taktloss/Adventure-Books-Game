extends "res://tests/test_case.gd"

var story: Story
var state: GameState


func before() -> void:
	story = Story.load_file("res://tests/fixtures/gut/testbuch.json")
	state = GameState.create(story)


func test_start() -> void:
	eq(state.page_id, "1", "Startseite")
	eq(state.hp, 10, "LP")
	eq(state.items, ["Seil"] as Array[String], "Inventar")


func test_effects_on_enter() -> void:
	ok(state.choose(0), "Wahl gilt")
	eq(state.page_id, "2", "Seite")
	eq(state.hp, 7, "LP")
	eq(state.items, ["Schlüssel"] as Array[String], "Inventar")
	eq(state.attributes["verstand"], 1, "Attribut")
	ok(state.flags.has("im_wald"), "Flag")
	state.choose(0)
	state.choose(1)
	eq(state.hp, 10, "Heilung bis Maximum")


func test_requirements() -> void:
	eq(state.options()[3]["enabled"], false, "ohne Schlüssel gesperrt")
	ok("Schlüssel" in str(state.options()[3]["reason"]), "Grund genannt")
	ok(not state.choose(3), "gesperrte Wahl wirkt nicht")
	eq(state.page_id, "1", "bleibt")
	state.choose(0)
	state.choose(0)
	eq(state.options()[3]["enabled"], true, "mit Schlüssel offen")
	eq(state.met({"not_item": "Schlüssel"}), false, "not_item")
	eq(state.met({"flag": "im_wald"}), true, "flag")
	eq(state.met({"not_flag": "im_wald"}), false, "not_flag")
	ok(not state.choose(99) and not state.choose(-1), "Index außerhalb")


func test_check_rules() -> void:
	# Stärke 2, SG 13
	for entry: Array in [[1, false], [10, false], [11, true], [20, true]]:
		var trial: GameState = GameState.create(story)
		ok(trial.choose(2, entry[0]), "Probe")
		eq(trial.pending["success"], entry[1], "Wurf %d" % entry[0])
		eq(trial.page_id, "1", "Seite wechselt erst beim Weiter")
		ok(trial.flags.has("geklettert"), "Wahleffekt genau beim Wählen")
		trial.choose(0)
		eq(trial.page_id, "5" if entry[1] else "4", "Zielseite")
		eq(trial.pending, {}, "Probe erledigt")
	story.pages["1"]["choices"][2]["check"]["dc"] = 40
	state.choose(2, 20)
	eq(state.pending["success"], true, "natürliche 20 immer Erfolg")
	story.pages["1"]["choices"][2]["check"]["dc"] = 1
	state = GameState.create(story)
	state.choose(2, 1)
	eq(state.pending["success"], false, "natürliche 1 immer Misserfolg")


func test_pending_cannot_be_rerolled() -> void:
	state.choose(2, 3)
	var copy: GameState = GameState.from_dict(story, JSON.parse_string(JSON.stringify(state.to_dict())))
	ok(copy != null, "lädt")
	eq(copy.pending, state.pending, "Wurf bleibt")
	eq(copy.options().size(), 1, "nur Weiter")
	copy.choose(0, 20)
	eq(copy.page_id, "4", "führt zum Misserfolg")


func test_death() -> void:
	state.choose(0)
	state.choose(1)
	eq(state.hp, 0, "LP nie unter 0")
	eq(state.page_id, "4", "tödliche Seite wird gelesen")
	eq(state.options().size(), 1, "nur ein Weg")
	state.choose(0)
	eq(state.page_id, "9", "Todesseite")
	eq(state.options()[0]["kind"], "restart", "neu beginnen")
	eq(state.options()[1]["kind"], "close", "schließen")
	state = GameState.create(story)
	state.choose(1)
	state.choose(1)
	eq(state.page_id, "9", "tödliche Wahl führt direkt zur Todesseite")


func test_softlock_offers_exit() -> void:
	story.pages["1"]["choices"] = [story.pages["1"]["choices"][3]]
	eq(state.options().size(), 3, "gesperrte Wahl plus Auswege")


func test_loading_does_not_repeat_effects() -> void:
	state.choose(0)
	var copy: GameState = GameState.from_dict(story, JSON.parse_string(JSON.stringify(state.to_dict())))
	eq(copy.to_dict(), state.to_dict(), "Rundlauf identisch")
	eq(copy.hp, 7, "LP nicht nochmal abgezogen")


func test_rejects_bad_dicts() -> void:
	var good: Dictionary = state.to_dict()
	var cases: Dictionary = {
		"leer": {}, "version": {"version": 99}, "story": {"story_id": "anderes"}, "seite": {"page": "404"},
		"seitentyp": {"page": []}, "hp": {"hp": "x"}, "hp negativ": {"hp": -5}, "items": {"items": "Seil"},
		"items-inhalt": {"items": [1]}, "attribute": {"attributes": {"staerke": "x"}}, "flags": {"flags": 3},
		"pending": {"pending": {"choice": 9, "roll": 3, "modifier": 0}},
		"pending-wahl": {"pending": {"choice": 0, "roll": 3, "modifier": 0}},
		"pending-wurf": {"pending": {"choice": 2, "roll": 33, "modifier": 0}},
		"pending-typ": {"pending": "x"}, "changes": {"changes": 3},
	}
	for key: String in cases:
		var bad: Dictionary = {} if key == "leer" else good.merged(cases[key], true)
		eq(GameState.from_dict(story, bad) == null, true, key)


## Spielt jedes mitgelieferte Buch zufällig oft durch: nie hängen bleiben, jede Seite kommt vor.
func test_shipped_books_random_playthroughs() -> void:
	var library: StoryLibrary = StoryLibrary.new()
	library.load_dirs(["res://stories"])
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 7
	for book: Story in library.stories:
		if book.sealed:
			continue
		var seen: Dictionary = {}
		var stuck: int = 0
		for _run: int in 1500:
			var trial: GameState = GameState.create(book)
			var steps: int = 0
			while steps < 400:
				seen[trial.page_id] = true
				var open: Array = range(trial.options().size()).filter(
					func(index: int) -> bool: return trial.options()[index]["enabled"])
				if trial.options()[open[0]]["kind"] == "restart":
					if trial.page()["ending"] == "":
						failures.append("%s: Sackgasse auf Seite %s" % [book.id, trial.page_id])
					break
				trial.choose(open[random.randi_range(0, open.size() - 1)], random.randi_range(1, 20))
				steps += 1
			stuck += 1 if steps >= 400 else 0
		eq(stuck, 0, book.id + ": Durchläufe ohne Ende")
		eq(seen.size(), book.pages.size(), "%s: besuchte Seiten (%s)" % [book.id, str(seen.keys())])


func test_death_page_means_zero_hp() -> void:
	story.pages["1"]["choices"][0]["to"] = story.death_page
	state.choose(0)
	eq(state.page_id, "9", "direkt zur Todesseite")
	eq(state.hp, 0, "0 LP")
	eq(state.options()[0]["kind"], "restart", "Ende bleibt Ende")
	var old: Dictionary = state.to_dict()
	old["hp"] = 10
	eq(GameState.from_dict(story, old).hp, 0, "auch in älteren Spielständen")
