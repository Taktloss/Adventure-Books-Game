extends "res://tests/test_case.gd"
## Regeln für den eigenen Helden und den Spieleabend. Die Bedienung prüft test_main.gd.

const BOOK: String = "res://stories/schatten_ueber_grauenfels.json"

var dir: String


func before() -> void:
	dir = fresh_dir("held")


func after() -> void:
	wipe(dir)


func _check_page(story: Story) -> Array:
	for page: String in story.pages:
		for index: int in story.page(page)["choices"].size():
			var choice: Dictionary = story.page(page)["choices"][index]
			if not choice["check"].is_empty() and choice["requires"].is_empty():
				return [page, index]
	return []


func test_gifts() -> void:
	var story: Story = Story.load_file(BOOK)
	var plain: GameState = GameState.create(story)
	eq(plain.max_hp, story.max_hp, "ohne Gabe wie geschrieben")
	var tough: GameState = GameState.create(story, {}, {"name": "Mira", "gift": "zaeh"})
	eq(tough.hp, story.max_hp + Hero.EXTRA_HP, "zäh")
	eq(GameState.from_dict(story, tough.to_dict()).hp, tough.hp, "übersteht das Speichern")
	eq(tough.snapshot().max_hp, tough.max_hp, "auch in der Anzeige")
	var able: GameState = GameState.create(story, {}, {"gift": "vielseitig"})
	var weak: String = GameState.weakest(story)
	eq(able.attributes[weak], int(story.attributes[weak]) + 1, "schwächste Eigenschaft besser")
	eq(story.attributes, plain.attributes, "das Buch selbst bleibt unverändert")


func test_luck() -> void:
	var story: Story = Story.load_file(BOOK)
	var place: Array = _check_page(story)
	var lucky: GameState = GameState.create(story, {}, {"gift": "glueck"})
	lucky.page_id = place[0]
	ok(lucky.choose(place[1], 1), "gewürfelt")
	eq(lucky.options().map(func(option: Dictionary) -> String: return option["kind"]), ["continue", "reroll"], "zweite Chance")
	var loaded: GameState = GameState.from_dict(story, lucky.to_dict())
	eq(loaded.options().size(), 2, "auch nach dem Laden")
	ok(not lucky.reroll(0) and not lucky.reroll(21), "nur echte Würfe")
	ok(lucky.reroll(20), "wiederholt")
	eq(lucky.pending["success"], true, "geglückt")
	eq(lucky.options().size(), 1, "nur einmal")
	eq(GameState.from_dict(story, lucky.to_dict()).luck, false, "verbraucht bleibt verbraucht")
	var plain: GameState = GameState.create(story)
	plain.page_id = place[0]
	plain.choose(place[1], 1)
	eq(plain.options().size(), 1, "ohne Gabe keine zweite Chance")


func test_old_and_broken_saves() -> void:
	var story: Story = Story.load_file(BOOK)
	var data: Dictionary = GameState.create(story).to_dict()
	ok(not data.has("hero"), "ohne Held bleibt der Stand wie früher")
	ok(GameState.from_dict(story, data) != null, "alter Stand gültig")
	for bad: Variant in [3, {"name": 1}, {"gift": "gott"}, {"luck": "ja"}]:
		data["hero"] = bad
		eq(GameState.from_dict(story, data), null, "kaputter Held: %s" % [bad])


func test_hero_file() -> void:
	var saves: SaveManager = SaveManager.new(dir)
	var hero: Hero = Hero.new(dir, saves)
	eq(hero.for_book(Story.load_file(BOOK)), {}, "anfangs keiner")
	hero.name = Hero.clean_name("  Mira\n von  dem sehr langen Namen")
	ok(hero.name.length() <= Hero.MAX_NAME and not "\n" in hero.name, "Name gekürzt")
	hero.gift = "glueck"
	hero.portrait = 3
	ok(hero.save(), "gespeichert")
	var again: Hero = Hero.new(dir, saves)
	eq([again.name, again.gift, again.portrait], [hero.name, "glueck", 3], "geladen")
	for text: String in ["{", "[]", "{\"version\": 1, \"name\": \"A\", \"portrait\": 0, \"gift\": \"gott\"}"]:
		FileAccess.open(dir.path_join(Hero.FILE), FileAccess.WRITE).store_string(text)
		eq(Hero.new(dir, saves).name, "", "kaputte Datei stört nicht")
	for index: int in Hero.PORTRAITS.size():
		eq(Hero.portrait_texture(index).get_size(), Vector2(640, 640), "Porträt %d ist da" % index)
		ok(Hero.portrait_title(index) != "", "Porträt %d hat einen Namen" % index)
	eq(Hero.portrait_title(-1), Hero.portrait_title(Hero.PORTRAITS.size() - 1), "reihum")


func test_votes() -> void:
	var party: Party = Party.new(dir, SaveManager.new(dir))
	eq(party.is_active(), false, "anfangs allein")
	party.setup(["Mira", " ", "Ben", "Jo"], true)
	eq(party.names, ["Mira", "Ben", "Jo"] as Array[String], "leere Namen fallen weg")
	eq(party.voter(), "Mira", "Mira beginnt")
	eq(party.vote(1), -1, "noch offen")
	eq(party.vote(0), -1, "noch offen")
	eq(party.tally(), "1: Ben · 2: Mira", "Zwischenstand")
	party.take_back()
	eq(party.voter(), "Ben", "Stimme zurückgenommen")
	party.vote(0)
	eq(party.vote(0), 0, "Mehrheit")
	eq(party.voter(), "Ben", "nächste Seite beginnt jemand anderes")
	party.lot = func(options: Array) -> int: return options[-1]
	party.vote(0)
	party.vote(1)
	eq(party.vote(2), 2, "Los bei Gleichstand")
	eq(party.was_tie, true, "als Gleichstand gemeldet")
	eq([party.next_roller(), party.next_roller(), party.next_roller(), party.next_roller()], ["Mira", "Ben", "Jo", "Mira"], "würfeln reihum")
	ok(party.save(), "gespeichert")
	eq(Party.new(dir, SaveManager.new(dir)).names.size(), 3, "geladen")
	party.setup(["Nur ich"], true)
	eq(party.is_active(), false, "allein gibt es keine Abstimmung")


## Der Platz für „Glück gehabt“ unter dem Ergebnis muss auf jeder Seite mit einer Probe reichen.
func test_lucky_layout() -> void:
	var view: PageView = PageView.new()
	tree.root.add_child(view)
	var library: StoryLibrary = StoryLibrary.new()
	library.load_dirs(["res://stories", "res://geheim"] as Array[String])
	for story: Story in library.stories:
		for id: String in story.pages:
			if not story.page(id)["choices"].any(func(choice: Dictionary) -> bool: return not choice["check"].is_empty()):
				continue
			var state: GameState = GameState.create(story, {}, {"name": "Maximiliane Rosa", "gift": "glueck"})
			state.page_id = id
			view.show_state(state)
			var page: RightPage = view.right_page()
			ok(page.font_size >= 38, "%s, Seite %s: Schrift nur %d" % [story.id, id, page.font_size])
			var options: Array[Dictionary] = state.options()
			for index: int in options.size():
				if state.needs_roll(index):
					state.choose(index, 1)
					break
			if state.pending.is_empty():
				continue
			view.refresh(state)
			eq(page.option_rects.size(), 2, "zwei Möglichkeiten")
			ok(page.text_rect.end.y <= page.option_rects[0].position.y - RightPage.RESULT_HEIGHT, "%s, Seite %s: Ergebnis steht frei" % [story.id, id])
	view.queue_free()
	await tree.process_frame
