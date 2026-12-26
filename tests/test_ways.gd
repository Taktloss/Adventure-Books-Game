extends "res://tests/test_case.gd"
## Karte der gelesenen Seiten.

var dir: String


func before() -> void:
	dir = fresh_dir("wege")


func after() -> void:
	wipe(dir)


func _stories() -> Array[Story]:
	var library: StoryLibrary = StoryLibrary.new()
	library.load_dirs(["res://stories", Story.COMIC_DIR, "res://geheim"] as Array[String])
	return library.stories


func test_layout_fits() -> void:
	for story: Story in _stories():
		var places: Dictionary = WayMap.layout(story)
		eq(places.size(), story.pages.size(), story.id + ": jede Seite hat einen Ort")
		eq(places, WayMap.layout(story), story.id + ": immer dieselbe Karte")
		var nearest: float = INF
		for a: String in places:
			ok(Rect2(0, 0, 1, 1).has_point(places[a]), "%s, Seite %s liegt auf dem Blatt" % [story.id, a])
			for b: String in places:
				if a < b:
					nearest = minf(nearest, ((places[a] - places[b]) * WayMapPanel.FIELD.size).length())
		ok(nearest > 60.0, "%s: Seiten überdecken sich nicht (%.0f)" % [story.id, nearest])


func test_record_and_reload() -> void:
	var story: Story = Story.load_file("res://stories/schatten_ueber_grauenfels.json")
	var saves: SaveManager = SaveManager.new(dir)
	var map: WayMap = WayMap.new(dir, saves)
	eq(map.seen(story), [] as Array[String], "anfangs leer")
	eq(map.rumours(story), {}, "nichts gehört")
	ok(map.record(story, story.start), "gespeichert")
	var next: String = story.targets(story.start)[0]
	ok(map.record(story, next, story.start), "Weg gespeichert")
	map = WayMap.new(dir, saves)
	eq(map.seen(story), [story.start, next] as Array[String], "bleibt erhalten")
	eq(map.walked(story, story.start, next), true, "Weg bleibt erhalten")
	eq(map.walked(story, next, story.start), false, "nur in dieser Richtung")
	ok(not map.rumours(story).has(next) and not map.rumours(story).is_empty(), "Unbekanntes als Fragezeichen")
	FileAccess.open(dir.path_join(WayMap.FILE), FileAccess.WRITE).store_string("{kaputt")
	eq(WayMap.new(dir, saves).books, {}, "kaputte Datei wird beiseitegelegt")
	ok(FileAccess.file_exists(dir.path_join(WayMap.FILE + ".bak")), "als .bak")


func test_hidden_choices_stay_hidden() -> void:
	for story: Story in _stories():
		var map: WayMap = WayMap.new(dir, SaveManager.new(dir))
		for page: String in story.pages:
			map.books = {story.id: {"pages": [page], "ways": []}}
			for choice: Dictionary in story.page(page)["choices"]:
				var others: Array = story.page(page)["choices"].filter(func(other: Dictionary) -> bool: return other != choice and not other["phantom"])
				if choice["requires"].has("sanity_max") and not others.any(func(other: Dictionary) -> bool: return choice["to"] in WayMap._targets(other)):
					ok(not map.rumours(story).has(choice["to"]), "%s, Seite %s verrät nichts" % [story.id, page])


func test_panel() -> void:
	var story: Story = Story.load_file("res://stories/krone_der_toten.json")
	var map: WayMap = WayMap.new(dir, SaveManager.new(dir))
	map.record(story, "1")
	var panel: WayMapPanel = WayMapPanel.new()
	tree.root.add_child(panel)
	panel.open(story, map, "1", 0)
	await tree.process_frame
	eq(panel.visible, true, "offen")
	ok("1 von 36 Seiten" in panel.text() and story.page("1")["title"] in panel.text(), panel.text())
	panel.close()
	eq(panel.visible, false, "zu")
	panel.queue_free()
	await tree.process_frame


## Künstliches Buch: ein langer Weg mit weiten Sprüngen.
func _thick(pages: int) -> Story:
	var all: Dictionary = {}
	for number: int in range(1, pages + 1):
		var page: Dictionary = {"title": "Seite %d" % number, "text": "Weiter."}
		if number == pages:
			page["ending"] = "victory"
		else:
			page["choices"] = [{"text": "Weiter", "to": str(number + 1)}, {"text": "Sprung", "to": str(mini(number * 2, pages))}]
		all[str(number)] = page
	return Story.from_data({"id": "dick", "title": "Dick", "start": "1", "pages": all})


func test_thick_book() -> void:
	var story: Story = _thick(1500)
	var map: WayMap = WayMap.new(dir, SaveManager.new(dir))
	var read: Array = story.pages.keys()
	var ways: Array = []
	for number: int in range(1, read.size()):
		ways.append("%d>%d" % [number, number + 1])
	map.books = {"dick": {"pages": read, "ways": ways + ["1>gibtesnicht"]}}
	eq(map.trails(story).size(), ways.size(), "nur Wege zwischen vorhandenen Seiten")
	var panel: WayMapPanel = WayMapPanel.new()
	tree.root.add_child(panel)
	var since: int = Time.get_ticks_msec()
	panel.open(story, map, "1500", 1)
	await tree.process_frame
	await tree.process_frame
	ok(Time.get_ticks_msec() - since < 1500, "Karte ist schnell da (%d ms)" % (Time.get_ticks_msec() - since))
	eq(panel.is_wide(), true, "breiter als ein Blatt")
	ok(panel._is_in_view("1500"), "öffnet sich dort, wo man ist")
	panel.scroll_by(-1e9)
	ok(panel._is_in_view("1") and not panel._is_in_view("1500"), "lässt sich zum Anfang schieben")
	ok(panel.text().length() < 2000, "Vorlesen zählt nicht alle Seiten auf")
	panel.free()


func test_our_books_fit_on_one_sheet() -> void:
	for story: Story in _stories():
		ok(WayMap.arrange(story)["columns"] <= WayMapPanel.FITTING, story.id)
