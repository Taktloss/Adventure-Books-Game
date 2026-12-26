extends "res://tests/test_case.gd"
## Andenken auf dem Tisch und das geheime Buch.

const FakeTavern: GDScript = preload("res://tests/fake_tavern.gd")

var dir: String
var main: Main
var tavern: Node3D


func before() -> void:
	dir = fresh_dir("andenken")
	await _start()


func after() -> void:
	main.queue_free()
	await tree.process_frame
	wipe(dir)


func _start() -> void:
	tavern = FakeTavern.new()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.tavern = tavern
	main.user_dir = dir
	main.story_dirs = ["res://stories"] as Array[String]
	main.secret_dir = "res://tests/fixtures/geheim"
	main.start_at_title = false
	tree.root.add_child(main)
	await tree.process_frame


func _finish(ids: Array) -> void:
	for id: String in ids:
		for story: Story in main.library.stories:
			if story.id == id:
				main.achievements.endings[id] = [Achievements.ending_pages(story)[0]]
	main._lay_out()


func _click_on(id: String) -> void:
	var at: Vector2 = Vector2(100.0 * (tavern.keepsakes.find(id) + 1), 850.0)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		tree.root.push_input(event, true)


func _press(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.pressed = true
	tree.root.push_input(event)


func test_list_is_complete() -> void:
	var ids: Array = main.library.stories.map(func(story: Story) -> String: return story.id)
	for book: String in Keepsakes.LIST:
		ok(ids.has(book), book)
	var all: Array = KeepsakeTable.PLACES.keys()
	var order: Array = Keepsakes.ORDER.duplicate()
	all.sort()
	order.sort()
	eq(order, all, "Reihenfolge enthält jedes Andenken auf dem Tisch einmal")
	for id: String in Keepsakes.ORDER:
		ok(not Keepsakes.find(id).is_empty(), "Inschrift für " + id)


func test_endings_bring_keepsakes() -> void:
	eq(tavern.keepsakes, [] as Array[String], "anfangs leer")
	_finish(["krone_der_toten"])
	eq(tavern.keepsakes, ["klopfer"] as Array[String], "Andenken aus der Krone")
	_click_on("klopfer")
	eq([main.state, tavern.lit], [Main.State.MENU, [] as Array[String]], "allein weckt es nichts")
	_press(KEY_TAB)
	ok("Türklopfer" in main.overlay.caption_text() and "Brief" in main.overlay.caption_text(), "Tabulator zeigt es: " + main.overlay.caption_text())


func test_only_one_dragon_scale() -> void:
	var story: Story = main.library.stories.filter(func(s: Story) -> bool: return s.id == "schatten_ueber_grauenfels")[0]
	var page: String = Achievements.ending_pages(story).filter(func(id: String) -> bool: return story.aftermath_of(id) == "scale")[0]
	main._ended[story.id] = page
	main.achievements.endings[story.id] = [page]
	for time: int in 2: # auch beim zweiten Durchspielen
		tavern.calls.clear()
		main._lay_out()
		eq(tavern.keepsakes, ["schuppe"] as Array[String], "das Andenken liegt da")
		var index: int = main._table().find(story)
		ok(tavern.calls.has("aftermath %d dawn" % index) and not tavern.calls.has("aftermath %d scale" % index), "keine zweite Schuppe am Buch")
	eq(Keepsakes.traces(story, page, [] as Array[String]), "scale", "ohne Andenken liegt sie am Buch")
	for kind: String in ["scale", "dawn"]:
		var trace: Aftermath = Aftermath.make(kind, null)
		eq(trace.find_children("*", "MeshInstance3D", true, false).size(), 1 if kind == "scale" else 0, "Schuppe bei " + kind)
		eq(trace.find_children("*", "SpotLight3D", true, false).size(), 1, "Morgenlicht bei " + kind)
		trace.free()


func test_riddle_wakes_the_book() -> void:
	_finish(Keepsakes.LIST.keys())
	eq(tavern.keepsakes.size(), 4, "alle da")
	ok(not tavern.keepsakes.has("tasse"), "die Tasse steht nicht auf dem Tisch")
	ok(Keepsakes.owned(main.achievements, main.library.stories).has("tasse"), "aber im Charakterbogen")
	var before: int = main.library.stories.size()
	_click_on("schuppe")
	_click_on("klopfer")
	eq(tavern.lit, [] as Array[String], "falsch: alles erlischt")
	_click_on("schuppe")
	_click_on("schuppe")
	eq(tavern.lit, ["schuppe"] as Array[String], "zweimal dasselbe schadet nicht")
	for id: String in Keepsakes.ORDER.slice(1):
		_click_on(id)
	for i: int in 5:
		await tree.process_frame
	ok(tavern.calls.has("dim"), "es wird dunkel")
	eq(main.library.stories.size(), before + 1, "ein Buch mehr")
	eq(main.achievements.earned.has(Keepsakes.ACHIEVEMENT), true, "Erfolg")
	eq(main._shelf, 0, "erster Stapel")
	ok(main._table().any(func(story: Story) -> bool: return story.id == "geheimbuch"), "liegt vorn mit auf dem Tisch")
	eq(main.state, Main.State.MENU, "wieder spielbereit")
	_click_on("schuppe")
	eq(tavern.lit, [] as Array[String], "das Rätsel ist gelöst")
	main.queue_free()
	await tree.process_frame
	await _start()
	eq(main.library.stories.size(), before + 1, "bleibt nach dem Neustart")


func test_places_do_not_overlap() -> void:
	var info: Callable = func(extra: bool) -> Dictionary: return {"extra": extra, "sealed": false}
	for extras: int in 3:
		var infos: Array[Dictionary] = []
		for i: int in 5 + extras:
			infos.append(info.call(i >= 5))
		var places: Array[Vector4] = Tavern._places(infos)
		eq(places.size(), infos.size(), "jedes Buch hat einen Platz")
		for p: Vector4 in places: # Elixier und Kerze stehen frei daneben
			for set_pos: Vector3 in [TavernSet.ELIXIR_POS, TavernSet.CANDLE_POS]:
				ok(absf(p.x - set_pos.x) > 0.56 * p.w + 0.36 or absf(p.y - set_pos.z) > 0.76 * p.w + 0.36, "%d Bücher: %s frei" % [infos.size(), set_pos])
		for i: int in places.size():
			for j: int in i:
				var a: Vector4 = places[i]
				var b: Vector4 = places[j]
				ok(absf(a.x - b.x) > 0.5 * (a.w + b.w) * 1.0 or absf(a.y - b.y) > 0.6 * (a.w + b.w), "%d Bücher: %d und %d" % [infos.size(), j, i])
