extends "res://tests/test_case.gd"
## Ganzes Spiel mit der echten 3D-Szene und echten Mausereignissen in mehreren Fensterformaten.

const SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1280, 720), Vector2i(2560, 1080), Vector2i(1280, 960)]

var dir: String
var main: Main


func before() -> void:
	dir = fresh_dir("integration")


func after() -> void:
	wipe(dir)


func test_real_tavern_in_all_window_formats() -> void:
	if not ResourceLoader.exists("res://scenes/tavern.tscn"):
		ok(false, "scenes/tavern.tscn fehlt")
		return
	var original: Vector2i = tree.root.size
	for size: Vector2i in SIZES:
		wipe(dir)
		tree.root.size = size
		await _play(str(size))
	tree.root.size = original


func _play(label: String) -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.user_dir = dir
	main.start_at_title = false
	main.story_dirs = ["res://tests/fixtures/gut"]
	main.roller = func() -> int: return 3
	tree.root.add_child(main)
	await tree.create_timer(0.3).timeout
	var book: Vector2 = _find(func(at: Vector2) -> bool: return main.tavern.book_at(at) == 0)
	ok(book.x >= 0.0, label + ": Buch sichtbar")
	_click(book)
	_click(book)
	await _idle(label)
	eq(main.state, Main.State.READING, label + ": Buch offen")
	for index: int in 4:
		ok(_option(index).x >= 0.0, "%s: Wahl %d trifft" % [label, index + 1])
	for corner: Vector2 in [Vector2(0.1, 0.06), Vector2(0.9, 0.06), Vector2(0.1, 0.94), Vector2(0.9, 0.94)]:
		for side: int in 2:
			var at: Vector2 = _find(func(point: Vector2) -> bool:
				var hit: Dictionary = main.tavern.page_at(point)
				return not hit.is_empty() and hit["side"] == side and (hit["uv"] as Vector2).distance_to(corner) < 0.03)
			ok(at.x >= 0.0, "%s: Satzspiegel Seite %d Ecke %s sichtbar" % [label, side, corner])
			ok(not main.overlay.bar_rect().has_point(at), "%s: Leiste verdeckt Ecke %s nicht" % [label, corner])
	_click(_option(0))
	_click(_option(1))
	await _idle(label)
	eq(main.game.page_id, "2", label + ": geblättert")
	_click(_option(0))
	await _idle(label)
	_click(_option(2))
	await _idle(label)
	eq(main.game.pending.get("roll"), 3, label + ": gewürfelt")
	eq(_top_face(main.tavern.find_children("*", "DieD20", true, false)[0]), 3, label + ": Würfel zeigt den Wurf")
	ok(_option(0).x >= 0.0, label + ": Weiter trifft neben dem Würfel")
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	tree.root.push_input(escape)
	await _idle(label)
	eq(main.state, Main.State.MENU, label + ": zurück am Tisch")
	main.queue_free()
	await tree.process_frame


func _option(index: int) -> Vector2:
	return _find(func(at: Vector2) -> bool: return main.page_view.option_at(main.tavern.page_at(at)) == index)


## Mittlerer Treffer eines Rasters über das Fenster; (-1, -1), wenn nichts trifft.
func _find(hit: Callable) -> Vector2:
	var area: Vector2 = tree.root.get_visible_rect().size
	var hits: Array[Vector2] = []
	for y: int in range(4, int(area.y), 10):
		for x: int in range(4, int(area.x), 10):
			if hit.call(Vector2(x, y)):
				hits.append(Vector2(x, y))
	return hits[hits.size() / 2] if not hits.is_empty() else Vector2(-1, -1)


func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		tree.root.push_input(event, true)


func _idle(label: String) -> void:
	var deadline: int = Time.get_ticks_msec() + 15000
	while main.state not in [Main.State.MENU, Main.State.READING, Main.State.DIALOG]:
		if Time.get_ticks_msec() > deadline:
			ok(false, label + ": Ablauf hängt")
			return
		await tree.process_frame
	await tree.process_frame


## Augenzahl der Fläche, die nach oben zeigt.
func _top_face(die: Node3D) -> int:
	var best: int = 0
	var highest: float = -1.0
	for face: int in range(1, 21):
		var up: float = (die.global_basis * (D20Data.FACES[face][0] as Vector3)).normalized().y
		if up > highest:
			highest = up
			best = face
	return best


func test_die_shows_every_number() -> void:
	var die: DieD20 = DieD20.new()
	tree.root.add_child(die)
	for number: int in range(1, 21):
		die.prepare(number)
		die.pose(1.0, Vector3.ZERO)
		eq(_top_face(die), number, "Augenzahl")
	die.queue_free()
	await tree.process_frame


## Esc mitten im Aufschlagen: Das Buch klappt mit der echten 3D-Szene zügig zu.
func test_escape_while_opening_is_quick() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.user_dir = dir
	main.start_at_title = false
	main.story_dirs = ["res://tests/fixtures/gut"]
	tree.root.add_child(main)
	await tree.create_timer(0.3).timeout
	var heard: Dictionary = {}
	main.tavern.sfx.connect(func(sound: String) -> void: heard[sound] = Time.get_ticks_msec())
	_click(_find(func(at: Vector2) -> bool: return main.tavern.book_at(at) == 0))
	await tree.create_timer(0.3).timeout
	var pressed_at: int = Time.get_ticks_msec()
	main.overlay.leave_pressed.emit()
	eq(main.state, Main.State.CLOSING, "schließt sofort")
	await _idle("Esc")
	eq(main.state, Main.State.MENU, "am Tisch")
	var seconds: float = (int(heard.get("book_close", 1 << 40)) - pressed_at) / 1000.0
	print("        Zuklappen nach %.2f s, Tisch nach %.2f s" % [seconds, (Time.get_ticks_msec() - pressed_at) / 1000.0])
	ok(seconds < 2.0, "Deckel zu nach %.2f s" % seconds)
	main.queue_free()
	await tree.process_frame


## Hauptmenü: weiter Blick in den Raum, dann Fahrt an den Tisch, zurück und direkt in ein Buch.
func test_camera_zooms_from_title_to_table() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.user_dir = dir
	main.story_dirs = ["res://tests/fixtures/gut"]
	tree.root.add_child(main)
	await tree.create_timer(0.3).timeout
	var tavern: Tavern = main.tavern
	var camera: Camera3D = tavern._camera
	var wide: Vector3 = tavern._poses[Tavern.View.TITLE].origin
	ok(camera.position.distance_to(wide) < 0.1, "beginnt im weiten Blick")
	main.title.books_pressed.emit()
	await tavern.arrived
	ok(camera.position.distance_to(tavern._poses[Tavern.View.MENU].origin) < 0.1, "steht am Tisch")
	eq(tavern._wide, 0.0, "Licht und Schärfe wie am Tisch")
	main._leave()
	await tree.create_timer(0.4).timeout
	main.title.books_pressed.emit()
	await tavern.arrived
	ok(camera.position.distance_to(tavern._poses[Tavern.View.MENU].origin) < 0.1, "Umkehr mitten in der Fahrt")
	main._leave()
	await tavern.arrived
	ok(camera.position.distance_to(wide) < 0.1, "wieder im weiten Blick")
	main.title.books_pressed.emit()
	await tree.create_timer(0.2).timeout
	main._select_book(0)
	await _idle("Buch aus der Fahrt")
	eq(main.state, Main.State.READING, "Buch offen")
	ok(camera.position.distance_to(tavern._poses[Tavern.View.READ].origin) < 0.1, "Kamera über dem Buch")
	main._leave()
	await _idle("zu")
	ok(camera.position.distance_to(tavern._poses[Tavern.View.MENU].origin) < 0.1, "nach dem Lesen am Tisch")
	main.queue_free()
	await tree.process_frame


## Schild, Hinweis und Schriftzug verdecken in keinem Fensterformat ein Buch, auch kein angehobenes.
func test_menu_texts_leave_books_free() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.user_dir = dir
	main.start_at_title = false
	tree.root.add_child(main)
	var original: Vector2i = tree.root.size
	for size: Vector2i in SIZES:
		tree.root.size = size
		for index: int in main.tavern._books.size():
			main.tavern.set_hovered(index)
			main._show_book_caption(index)
			await tree.create_timer(0.6).timeout
			_expect_free(main.overlay.caption_rect(), "%s Buch %d: Schild" % [size, index])
			_expect_free(main.overlay.title_rect(), "%s Buch %d: Schriftzug" % [size, index])
		main.overlay.show_toast("„%s“ ist versiegelt. Seine Zeit ist noch nicht gekommen." % main.library.stories[-1].title)
		await tree.process_frame
		await tree.process_frame
		_expect_free(main.overlay.toast_rect(), "%s: Hinweis" % size)
		main.overlay._toast_box.hide()
	tree.root.size = original
	main.queue_free()
	await tree.process_frame


func _expect_free(area: Rect2, label: String) -> void:
	ok(area.size.x > 100.0 and area.size.y > 30.0 and tree.root.get_visible_rect().encloses(area), "%s im Bild: %s" % [label, area])
	# Die Klickfläche reicht etwas über das sichtbare Buch hinaus.
	area = area.grow_side(SIDE_TOP, -4.0)
	var covered: bool = false
	for column: int in 41:
		for row: int in 7:
			covered = covered or main.tavern.book_at(area.position + area.size * Vector2(column / 40.0, row / 6.0)) >= 0
	ok(not covered, label + " verdeckt ein Buch: %s" % area)
