extends "res://tests/test_case.gd"
## Ablauf mit echten Eingabeereignissen gegen die Attrappe der 3D-Welt.

const FakeTavern: GDScript = preload("res://tests/fake_tavern.gd")

var dir: String
var main: Main
var tavern: Node3D
var quits: int = 0
var at_title: bool = false


func before() -> void:
	dir = fresh_dir("main")
	await _start(["res://tests/fixtures/gut"])


func after() -> void:
	await _stop()
	wipe(dir)


func _start(stories: Array[String]) -> void:
	tavern = FakeTavern.new()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.tavern = tavern
	main.user_dir = dir
	main.story_dirs = stories
	main.roller = func() -> int: return 14
	main.dialog_lock_ms = 60
	main.start_at_title = at_title
	main.quitter = func() -> void: quits += 1
	quits = 0
	tree.root.add_child(main)
	await tree.process_frame


func _stop() -> void:
	await _idle()
	main.queue_free()
	await tree.process_frame


## Wartet, bis keine Animation mehr läuft.
func _idle() -> void:
	for _frame: int in 2000:
		if main.state in [Main.State.TITLE, Main.State.MENU, Main.State.READING, Main.State.DIALOG]:
			return
		await tree.process_frame
	ok(false, "Ablauf hängt im Zustand %d" % main.state)


func _key(code: Key, echo: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		event.echo = echo and pressed
		tree.root.push_input(event)


func _move(at: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	tree.root.push_input(event, true)


func _click(at: Vector2, double: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		event.double_click = double and pressed
		tree.root.push_input(event, true)


func _option_pos(index: int) -> Vector2:
	var center: Vector2 = main.page_view.right_page().option_rects[index].get_center()
	return Vector2(500, 0) + center / Vector2(1024, 1448) * Vector2(500, 1000)


func _open() -> void:
	_click(Vector2(100, 300))
	await _idle()


## Öffnet das Buch mit Spielstand und wartet die Eingabesperre des Dialogs ab.
func _open_dialog() -> void:
	await _open()
	eq(main.state, Main.State.DIALOG, "Dialog")
	await _unlock()


## Die Sperre zählt echte Zeit; ein Timer liefe nach einem langen Bild zu früh ab.
func _unlock() -> void:
	await tree.process_frame
	while Time.get_ticks_msec() < main._dialog_unlocks_at:
		await tree.process_frame


## Legt einen Spielstand auf Seite 2 an und kehrt zum Tisch zurück.
func _save_on_page_2() -> void:
	await _open()
	_key(KEY_1)
	await _idle()
	_key(KEY_ESCAPE)
	await _idle()


func _saved_page() -> String:
	var state: GameState = SaveManager.new(dir).load_state(main.library.stories[0])
	return state.page_id if state != null else ""


func _count(call_name: String) -> int:
	return tavern.calls.count(call_name)


func test_menu_hover_and_infos() -> void:
	eq(tavern.infos.size(), 2, "zwei Bücher")
	eq(tavern.infos[0]["title"], "Das Testbuch", "Titel")
	eq(tavern.infos[1]["sealed"], true, "Siegel")
	_move(Vector2(200, 300))
	eq(tavern.hovered, 1, "Hover")
	_move(Vector2(900, 300))
	eq(tavern.hovered, -1, "kein Buch")


func test_sealed_book() -> void:
	_click(Vector2(200, 300))
	await _idle()
	eq(tavern.calls, ["shake 1"] as Array[String], "nur rütteln")
	eq(main.state, Main.State.MENU, "bleibt im Menü")
	ok("Versiegeltes" in main.overlay.toast_text() or main.library.stories[1].title in main.overlay.toast_text(), "Hinweis nennt das Buch")
	eq(main.overlay.caption_text(), "", "Hinweis steht anstelle des Schildes")
	_key(KEY_2)
	eq(tavern.calls.size(), 2, "auch per Taste")


func test_caption_plate() -> void:
	_move(Vector2(100, 300))
	eq(main.overlay.caption_text(), "Das Testbuch\n" + main.library.stories[0].subtitle, "Titel und Untertitel")
	_move(Vector2(200, 300))
	ok(main.overlay.caption_text().ends_with("Versiegelt"), "Siegel")
	_move(Vector2(900, 300))
	eq(main.overlay.caption_text(), "Wähle ein Buch", "Aufforderung")
	await _open()
	eq(main.overlay.caption_text(), "", "beim Lesen kein Schild")


func test_read_and_choose_by_mouse_and_key() -> void:
	await _open()
	eq(main.state, Main.State.READING, "liest")
	_move(_option_pos(1))
	eq(main.page_view.right_page().hovered, 1, "Hover auf der Seite")
	_click(_option_pos(1))
	await _idle()
	eq(main.game.page_id, "3", "Mausklick wählt")
	_key(KEY_1)
	await _idle()
	eq(main.game.page_id, "1", "Taste wählt")
	eq(tavern.turns[0]["forward"], true, "vorwärts")
	eq(tavern.turns[0]["sheets"], 2, "zwei Blätter")
	eq(tavern.turns[1]["forward"], false, "rückwärts")
	for turn: Dictionary in tavern.turns:
		ok(not turn["new"].has(turn["old"][0]) and not turn["new"].has(turn["old"][1]), "alte Texturen bleiben unberührt")


func test_double_click_acts_once() -> void:
	_click(Vector2(100, 300))
	_click(Vector2(100, 300), true)
	_click(Vector2(200, 300))
	await _idle()
	eq(tavern.calls, ["open 0"] as Array[String], "ein Öffnen")
	var at: Vector2 = _option_pos(0)
	_click(at)
	_click(at, true)
	_key(KEY_1)
	_key(KEY_2)
	await tree.process_frame
	_click(at)
	_key(KEY_1)
	await _idle()
	eq(_count("turn"), 1, "ein Umblättern")
	eq(main.game.page_id, "2", "genau eine Wahl")
	eq(main.game.hp, 7, "Effekt einmal")
	_key(KEY_1, true)
	await _idle()
	eq(main.game.page_id, "2", "Tastenwiederholung zählt nicht")
	eq(tavern.overlaps, 0, "keine überlappenden Animationen")


func test_blocked_choice() -> void:
	await _open()
	_click(_option_pos(3))
	_key(KEY_4)
	_key(KEY_9)
	await _idle()
	eq(_count("turn"), 0, "nichts geblättert")
	eq(main.state, Main.State.READING, "liest weiter")


func test_check_flow() -> void:
	await _open()
	_key(KEY_3)
	_key(KEY_3)
	eq(main.state, Main.State.ROLLING, "würfelt")
	eq(main.saves.load_state(main.game.story).pending["roll"], 14, "Wurf vor der Animation gespeichert")
	eq(main.page_view.right_page().option_rects.size(), 4, "Ergebnis wird nicht vorweggenommen")
	await _idle()
	eq(tavern.last_roll, 14, "Würfel zeigt den Wurf")
	eq(_count("roll"), 1, "ein Wurf")
	eq(main.page_view.right_page().option_rects.size(), 1, "Ergebnis und Weiter")
	eq(tavern.die_visible, true, "Würfel bleibt liegen")
	_key(KEY_1)
	await _idle()
	eq(main.game.page_id, "5", "Erfolgsseite")
	eq(tavern.die_visible, false, "Würfel weg")


func test_reload_keeps_roll() -> void:
	main.roller = func() -> int: return 2
	await _open()
	_key(KEY_3)
	await _idle()
	await _stop()
	await _start(["res://tests/fixtures/gut"])
	main.roller = func() -> int: return 20
	await _open_dialog()
	_key(KEY_1)
	await _idle()
	eq(main.game.pending["roll"], 2, "alter Wurf")
	_key(KEY_1)
	await _idle()
	eq(main.game.page_id, "4", "Misserfolg bleibt")
	eq(_count("roll"), 0, "kein Neuwurf")


func test_escape_everywhere() -> void:
	_click(Vector2(100, 300))
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	await _idle()
	eq(main.state, Main.State.MENU, "Esc beim Öffnen")
	eq(_count("close"), 1, "einmal geschlossen")
	await _open_dialog()
	_key(KEY_1)
	await _idle()
	eq(main.state, Main.State.READING, "weitergelesen")
	_key(KEY_1)
	_key(KEY_ESCAPE)
	await _idle()
	eq(main.state, Main.State.MENU, "Esc beim Blättern")
	eq(main.saves.load_state(main.library.stories[0]).page_id, "2", "neue Seite gespeichert")
	await _open_dialog()
	_key(KEY_1)
	await _idle()
	_key(KEY_1)
	await _idle()
	_key(KEY_3)
	_key(KEY_ESCAPE)
	await _idle()
	eq(main.state, Main.State.MENU, "Esc beim Würfeln")
	eq(tavern.die_visible, false, "Würfel weggeräumt")
	eq(main.saves.load_state(main.library.stories[0]).pending["roll"], 14, "Wurf erhalten")
	eq(tavern.overlaps, 0, "keine überlappenden Animationen")
	_key(KEY_ESCAPE)
	eq(main.state, Main.State.TITLE, "Esc am Tisch führt ins Hauptmenü")
	_key(KEY_ESCAPE)
	eq(main.state, Main.State.TITLE, "dort harmlos")
	eq(quits, 0, "nicht beendet")


func test_dialog() -> void:
	await _save_on_page_2()
	await _open_dialog()
	_click(Vector2(200, 300))
	eq(_count("shake 1"), 0, "Tisch hinter dem Dialog gesperrt")
	_key(KEY_ESCAPE)
	eq(main.state, Main.State.MENU, "abgebrochen")
	await _open_dialog()
	_click(main.overlay.continue_button.get_global_rect().get_center())
	await _idle()
	eq(main.state, Main.State.READING, "Knopf Weiterlesen")
	eq(main.game.page_id, "2", "alter Stand")


## Doppelte Eingaben dürfen weder den Dialog noch die Rückfrage überspringen.
func test_double_input_never_deletes_save() -> void:
	await _save_on_page_2()
	for times: int in [2, 5]:
		for _index: int in times:
			_key(KEY_1)
			_key(KEY_2)
		await _idle()
		eq(main.state, Main.State.DIALOG, "Dialog bleibt stehen")
		eq(_saved_page(), "2", "Stand erhalten")
		_key(KEY_ESCAPE)
	await _open()
	await tree.process_frame
	var restart: Vector2 = main.overlay.restart_button.get_global_rect().get_center()
	_click(restart, true)
	_click(main.overlay.continue_button.get_global_rect().get_center(), true)
	eq(main.state, Main.State.DIALOG, "Doppelklick auf das Buch trifft keinen Knopf")
	await _unlock()
	_click(restart)
	_click(restart, true)
	_key(KEY_2)
	await _idle()
	eq(main.state, Main.State.DIALOG, "Rückfrage vor dem Löschen")
	eq(_saved_page(), "2", "Stand noch da")


func test_restart_asks_first() -> void:
	await _save_on_page_2()
	await _open_dialog()
	var question: String = main.overlay.dialog_text()
	_key(KEY_2)
	ok(main.overlay.dialog_text() != question and "verloren" in main.overlay.dialog_text(), "Rückfrage nennt die Folge")
	await _unlock()
	_key(KEY_1)
	await _idle()
	eq(main.game.page_id, "2", "doch weitergelesen")
	_key(KEY_ESCAPE)
	await _idle()
	await _open_dialog()
	eq(main.overlay.dialog_text(), question, "Dialog beginnt wieder von vorn")
	_key(KEY_2)
	await _unlock()
	_key(KEY_2)
	await _idle()
	eq(main.game.page_id, "1", "neu begonnen")
	eq(main.game.hp, 10, "volle LP")


func test_ending() -> void:
	await _open()
	_key(KEY_3)
	await _idle()
	_key(KEY_1)
	await _idle()
	_key(KEY_1)
	await _idle()
	eq(main.game.page_id, "1", "neu begonnen")
	eq(tavern.turns[-1]["forward"], false, "blättert zurück")
	_key(KEY_3)
	await _idle()
	_key(KEY_1)
	await _idle()
	_key(KEY_2)
	await _idle()
	eq(main.state, Main.State.MENU, "Buch geschlossen")


func test_broken_save_starts_over() -> void:
	DirAccess.make_dir_recursive_absolute(dir.path_join("saves"))
	var file: FileAccess = FileAccess.open(dir.path_join("saves/testbuch.json"), FileAccess.WRITE)
	file.store_string("{\"page\": \"404\", kaputt")
	file.close()
	await _open()
	eq(main.state, Main.State.READING, "Buch startet")
	eq(main.game.page_id, "1", "von vorn")
	ok(main.overlay.toast_text() != "", "Hinweis")
	eq(FileAccess.get_file_as_string(dir.path_join("saves/testbuch.json.bak")), "{\"page\": \"404\", kaputt", "alter Stand gesichert")


func test_broken_story_files() -> void:
	await _stop()
	await _start(["res://tests/fixtures/kaputt", "res://tests/fixtures/gut"])
	eq(tavern.infos.size(), 2, "gute Bücher bleiben")
	ok("d_tot.json" in main.overlay.problems_text(), "Meldung sichtbar")
	await _stop()
	await _start(["res://tests/fixtures/kaputt"])
	eq(main.state, Main.State.MENU, "startet auch ohne Bücher")
	_click(Vector2(100, 300))
	eq(main.state, Main.State.MENU, "Klick ins Leere")


func test_volume() -> void:
	main.settings.set_value("ton/lautstaerke", 0.3)
	eq(GameSettings.new(dir).value("ton/lautstaerke"), 0.3, "gespeichert")
	await _stop()
	AudioServer.set_bus_volume_db(0, 0.0)
	await _start(["res://tests/fixtures/gut"])
	eq(main.settings.value("ton/lautstaerke"), 0.3, "nach dem Neustart")
	ok(is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.3)), "Ton nach dem Neustart")
	eq(main.overlay.toast_text(), "", "kein Hinweis, wenn alles klappt")
	main.settings.set_value("ton/lautstaerke", 0.8)


## Liegt der Speicherort unter einer Datei statt einem Ordner, schlägt jedes Speichern fehl.
func test_failed_saving_is_reported() -> void:
	await _stop()
	var file: FileAccess = FileAccess.open(dir.path_join("sperre"), FileAccess.WRITE)
	file.close()
	var good_dir: String = dir
	dir = dir.path_join("sperre")
	await _start(["res://tests/fixtures/gut"])
	dir = good_dir
	main.settings.set_value("ton/lautstaerke", 0.5)
	ok("Einstellungen" in main.overlay.toast_text(), "Einstellungen nicht gespeichert")
	await _open()
	ok("Spielstand" in main.overlay.toast_text(), "Spielstand nicht gespeichert")
	await tree.process_frame
	var toast: Rect2 = main.overlay.toast_rect()
	var area: Vector2 = tree.root.get_visible_rect().size
	ok(toast.end.x < area.x * 0.5 and toast.end.y < area.y * 0.5, "Hinweis steht nicht über den Wahlen: %s" % toast)
	_key(KEY_1)
	await _idle()
	eq(main.game.page_id, "2", "Spiel geht trotzdem weiter")
	main.settings.set_value("ton/lautstaerke", 0.8)


func test_too_many_books() -> void:
	await _stop()
	var books: String = dir.path_join("buecher")
	DirAccess.make_dir_recursive_absolute(books)
	for index: int in 7:
		var file: FileAccess = FileAccess.open(books.path_join("b%d.json" % index), FileAccess.WRITE)
		file.store_string(JSON.stringify({"id": "b%d" % index, "title": "Band %d" % index, "sealed": true, "order": index}))
		file.close()
	await _start([books])
	eq(tavern.infos.size(), 5, "fünf Bücher auf dem Tisch")
	eq(main.overlay.problems_text(), "", "kein Fehler")
	_key(KEY_RIGHT)
	eq(tavern.infos.map(func(info: Dictionary) -> String: return info["title"]), ["Band 5", "Band 6"], "zweiter Stapel")
	_move(Vector2(200, 300))
	ok(main.overlay.caption_text().begins_with("Band 6"), "Schild passt zum Stapel")
	_key(KEY_3)
	eq(main.state, Main.State.MENU, "kein drittes Buch")
	_key(KEY_RIGHT)
	eq(tavern.infos[0]["title"], "Band 0", "wieder vorn")
	await tree.process_frame
	_press_button(main.overlay._shelf_row.get_child(0))
	eq(tavern.infos[0]["title"], "Band 5", "Pfeil in der Leiste")


func test_enter_and_space() -> void:
	await _open()
	_key(KEY_ENTER)
	_key(KEY_SPACE)
	eq(main.state, Main.State.READING, "bei mehreren Wahlen wirkungslos")
	_key(KEY_3)
	await _idle()
	_key(KEY_ENTER)
	await _idle()
	eq(main.game.page_id, "5", "Enter heißt Weiter")
	_key(KEY_1)
	await _idle()
	_key(KEY_3)
	await _idle()
	_key(KEY_SPACE)
	await _idle()
	eq(main.game.page_id, "5", "Leertaste heißt Weiter")


func test_fullscreen_returns_to_previous_mode() -> void:
	for before_mode: DisplayServer.WindowMode in [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_MAXIMIZED]:
		var window: Dictionary = {"mode": before_mode}
		main.get_window_mode = func() -> int: return window["mode"]
		main.set_window_mode = func(mode: int) -> void: window["mode"] = mode
		_key(KEY_F11)
		eq(window["mode"], int(DisplayServer.WINDOW_MODE_FULLSCREEN), "Vollbild")
		_key(KEY_F11)
		eq(window["mode"], int(before_mode), "zurück")


func test_quit() -> void:
	await _save_on_page_2()
	main.overlay.leave_pressed.emit()
	eq(main.state, Main.State.TITLE, "erst ins Hauptmenü")
	main.title.quit_button.pressed.emit()
	main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await tree.create_timer(0.3).timeout
	eq(quits, 1, "beendet genau einmal")
	eq(_saved_page(), "2", "Stand bleibt")


func test_leave_button_while_reading_returns_to_table() -> void:
	await _open()
	main.overlay.leave_pressed.emit()
	await _idle()
	eq(main.state, Main.State.MENU, "am Tisch")
	eq(quits, 0, "nicht beendet")


## Esc wartet nicht auf das Ende der Animation.
func test_escape_during_animation_is_immediate() -> void:
	await _save_on_page_2()
	tavern.delay = 1.5
	await _open_dialog()
	_key(KEY_1)
	for step: String in ["Öffnen", "Blättern", "Würfeln"]:
		if step != "Öffnen":
			tavern.delay = 0.05
			await _open_dialog()
			_key(KEY_2)
			await _unlock()
			_key(KEY_2)
			await _idle()
			tavern.delay = 1.5
			_key(KEY_1 if step == "Blättern" else KEY_3)
		var closed: int = _count("close")
		await tree.process_frame
		_key(KEY_ESCAPE)
		eq(main.state, Main.State.CLOSING, step + ": schließt sofort")
		await tree.create_timer(0.3).timeout
		eq(_count("close"), closed + 1, step + ": Buch klappt zu")
		eq(main.overlay.result_text(), "", step + ": keine Ergebnistafel")
		await _idle()
		eq(main.state, Main.State.MENU, step + ": am Tisch")
		ok(_saved_page() != "", step + ": Stand erhalten")
	eq(main.saves.load_state(main.library.stories[0]).pending["roll"], 14, "Wurf erhalten")
	eq(tavern.overlaps, 0, "keine überlappenden Animationen")


func test_hover_ends_on_controls() -> void:
	await tree.process_frame
	_move(Vector2(100, 300))
	eq(tavern.hovered, 0, "Buch hervorgehoben")
	_move(main.overlay.settings_button.get_global_rect().get_center())
	eq(tavern.hovered, -1, "Leiste beendet den Hover")
	await _open()
	_move(_option_pos(1))
	eq(main.page_view.right_page().hovered, 1, "Wahl hervorgehoben")
	_move(main.overlay.settings_button.get_global_rect().get_center())
	eq(main.page_view.right_page().hovered, -1, "auch beim Lesen")
	_move(_option_pos(1))
	main.notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	eq(main.page_view.right_page().hovered, -1, "Zeiger verlässt das Fenster")


func test_input_during_close_is_ignored() -> void:
	await _open()
	_key(KEY_ESCAPE)
	_key(KEY_1)
	_click(Vector2(100, 300))
	_key(KEY_ESCAPE)
	await _idle()
	eq(tavern.calls, ["open 0", "close"] as Array[String], "Eingaben beim Schließen wirkungslos")
	eq(main.game.page_id, "1", "keine Wahl")


## Die Würfelkamera zeigt das Buch nur teilweise; das Ergebnis muss trotzdem ganz zu lesen sein.
func test_result_banner() -> void:
	await _open()
	_key(KEY_3)
	eq(main.overlay.result_text(), "", "erst wenn der Würfel liegt")
	await _idle()
	eq(main.overlay.result_text(), "14 + 2 = 16 gegen SG 13\nGeglückt!", "Ergebnistafel")
	await tree.process_frame
	var button: Vector2 = main.overlay.result_button.get_global_rect().get_center()
	_click(button)
	_click(button)
	eq(main.overlay.result_text(), "", "Tafel verschwindet sofort")
	await _idle()
	eq(main.game.page_id, "5", "Weiter auf der Tafel")
	eq(_count("turn"), 1, "nur einmal")
	_key(KEY_1)
	await _idle()
	_key(KEY_3)
	await _idle()
	_key(KEY_ESCAPE)
	eq(main.overlay.result_text(), "", "Esc räumt die Tafel ab")
	await _idle()
	eq(main.state, Main.State.MENU, "am Tisch")


func test_loops_stop_after_turning_and_closing() -> void:
	for page_id: String in ["1", "2"]:
		main.library.stories[0].pages[page_id]["illustration"] = "cave"
	await _open()
	var first: PagePicture = main.page_view.left_page().picture
	eq(first.is_playing(), true, "läuft beim Lesen")
	_key(KEY_1)
	eq(first.is_playing(), true, "läuft beim Blättern weiter")
	await _idle()
	eq(first.is_playing(), false, "alte Seite angehalten")
	var second: PagePicture = main.page_view.left_page().picture
	eq(second.is_playing(), true, "neue Seite läuft")
	_key(KEY_ESCAPE)
	await _idle()
	eq(second.is_playing(), false, "nach dem Zuklappen angehalten")


## Zifferntasten und Klicks zählen nur sichtbare Wahlen; der gespeicherte Wurf gehört trotzdem zur richtigen.
func test_hidden_choice_keeps_keys_in_step() -> void:
	await _stop()
	await _start(["res://tests/fixtures/wahn"])
	await _open()
	_key(KEY_3)
	eq(main.state, Main.State.ROLLING, "dritte sichtbare Wahl würfelt")
	await _idle()
	await _stop()
	await _start(["res://tests/fixtures/wahn"])
	await _open_dialog()
	_key(KEY_1)
	await _idle()
	eq(main.game.pending["roll"], 14, "Wurf erhalten")
	_key(KEY_1)
	await _idle()
	eq(main.game.page_id, "4", "14 + 2 gegen 12 gelingt")


func _start_haunted() -> void:
	await _stop()
	await _start(["res://tests/fixtures/wahn"])


## Klick auf das Spukbuch (zweites Buch).
func _open_haunted() -> void:
	_click(Vector2(200, 300))
	await _idle()


func test_phantom_by_key_click_and_hover() -> void:
	for way: String in ["Taste", "Klick", "Zeigen"]:
		await _start_haunted()
		main.saves.erase("spukbuch")
		await _open_haunted()
		match way:
			"Taste": _key(KEY_1)
			"Klick": _click(_option_pos(0))
			"Zeigen": _move(_option_pos(0))
		eq(main.state, Main.State.READING, way + ": kein Seitenwechsel")
		eq(main.game.faded, [0] as Array[int], way + ": verblasst")
		_key(KEY_1)
		eq(_count("turn"), 0, way + ": bleibt tot")
		_key(KEY_2)
		await _idle()
		eq(main.game.page_id, "2", way + ": die anderen Nummern gelten weiter")


func test_book_remembers_endings() -> void:
	await _start_haunted()
	await _open_haunted()
	eq(main.game.runs, 0, "erster Durchgang")
	_key(KEY_3)
	await _idle()
	eq(main.game.page_id, "4", "Ende")
	eq(main.game.runs, 0, "der laufende Durchgang ändert sich nicht")
	_key(KEY_1)
	await _idle()
	eq([main.game.runs, main.game.page_text()], [1, "Der Bus hat dich zurückgebracht."], "das Buch erinnert sich")
	_key(KEY_ESCAPE)
	await _idle()
	await _open_haunted()
	await _unlock()
	_key(KEY_2)
	await _unlock()
	_key(KEY_2)
	await _idle()
	eq(main.game.runs, 1, "Neu beginnen löscht das Gedächtnis nicht")


## Stände aus der Zeit vor dem Gedächtnis, die auf einem Ende stehen, zählen als ein Durchgang.
func test_old_save_on_an_ending_counts() -> void:
	await _start_haunted()
	var old: GameState = GameState.create(main.library.stories[1])
	old._enter("4")
	main.saves.save_state(old)
	await _open_haunted()
	await _unlock()
	_key(KEY_1)
	await _idle()
	_key(KEY_1)
	await _idle()
	eq(main.game.runs, 1, "gezählt")


func test_mood_and_aftermath() -> void:
	await _start_haunted()
	await _open_haunted()
	eq(tavern.calls.slice(0, 2), ["mood deep", "open 1"] as Array[String], "Stimmung vor dem Aufschlagen")
	_key(KEY_ESCAPE)
	await _idle()
	eq(tavern.calls.slice(2), ["mood ", "close"] as Array[String], "ohne Ende keine Nachwirkung")
	await _open_haunted()
	await _unlock()
	_key(KEY_1)
	await _idle()
	_key(KEY_3)
	await _idle()
	_key(KEY_ESCAPE)
	await _idle()
	eq(tavern.calls.slice(-2), ["close", "aftermath 1 gold"] as Array[String], "Endseite bestimmt die Nachwirkung")
	_click(Vector2(100, 300))
	await _idle()
	eq(tavern.calls[-1], "open 0", "Buch ohne Stimmung ruft nichts auf")


## Der zweite Klick eines Doppelklicks darf keinen Knopf des Dialogs auslösen, auch nicht „Zurück zum Tisch“.
func test_dialog_lock_covers_every_button() -> void:
	await _save_on_page_2()
	await _open()
	for signal_name: String in ["cancel_pressed", "continue_pressed", "restart_pressed"]:
		main.overlay.emit_signal(signal_name)
		eq(main.state, Main.State.DIALOG, signal_name + " ist anfangs gesperrt")
	eq(main.overlay.dialog_text().contains("verloren"), false, "keine Rückfrage")
	await _unlock()
	main.overlay.cancel_pressed.emit()
	eq(main.state, Main.State.MENU, "danach wirkt er")


func test_problems_have_a_plate() -> void:
	eq(main.overlay.problems_rect().size, Vector2.ZERO, "ohne Hinweise kein Schild")
	main.overlay.set_problems(["kaputt.json: Fehler"])
	await tree.process_frame
	await tree.process_frame
	ok(main.overlay.problems_rect().size.x > 300.0, "Schild hinter den Hinweisen")


func _start_at_title() -> void:
	at_title = true
	await _stop()
	await _start(["res://tests/fixtures/gut"])
	at_title = false
	await tree.process_frame
	await tree.process_frame


func _press_button(button: Button) -> void:
	_click(button.get_global_rect().get_center())


func test_title_leads_to_the_table() -> void:
	await _start_at_title()
	eq(main.state, Main.State.TITLE, "beginnt im Hauptmenü")
	ok(not main.title.continue_button.visible, "ohne Stand kein Weiterlesen")
	ok(not main.overlay.visible, "Tischanzeigen verborgen")
	eq(tavern.calls.back(), "room wide sudden", "weiter Blick ohne Kamerafahrt")
	_move(Vector2(100, 300))
	eq(tavern.hovered, -1, "Bücher reagieren noch nicht")
	_click(Vector2(100, 300))
	_key(KEY_1)
	eq(main.state, Main.State.TITLE, "Buch lässt sich hier nicht öffnen")
	_press_button(main.title.books_button)
	eq(main.state, Main.State.MENU, "am Tisch")
	ok(main.overlay.visible, "Anzeigen wieder da")
	ok(not tavern.wide, "Kamera fährt an den Tisch")
	_key(KEY_ESCAPE)
	eq(tavern.calls.back(), "room wide", "Esc fährt wieder zurück")
	_press_button(main.title.books_button)
	await _open()
	eq(main.state, Main.State.READING, "gleich spielbar, auch während das Menü ausblendet")


func test_title_continues_the_latest_book() -> void:
	await _save_on_page_2()
	await _start_at_title()
	ok(main.title.continue_button.visible, "Weiterlesen angeboten")
	eq(main.title._continue_title.text, "Das Testbuch", "nennt das Buch")
	_press_button(main.title.continue_button)
	await _idle()
	eq(main.state, Main.State.READING, "ohne Umweg im Buch")
	eq(main.game.page_id, "2", "auf der gemerkten Seite")


## Startet mit den mitgelieferten Büchern statt mit den Testbüchern.
func _start_bundled() -> void:
	await _stop()
	await _start(["res://stories"])


func _seals() -> Array:
	return tavern.infos.map(func(info: Dictionary) -> bool: return info["sealed"])


func test_endings_unlock_the_next_book() -> void:
	await _start_bundled()
	eq(_seals(), [false, true, true, true, true], "nur das erste Buch ist offen")
	main._select_book(1)
	eq(main.state, Main.State.MENU, "versiegeltes Buch bleibt zu")
	ok(main.library.stories[0].title in main.overlay.toast_text(), "Hinweis nennt das nötige Buch")
	main._select_book(0)
	await _idle()
	main.game._enter("23")
	main._turn_from(1)
	await _idle()
	ok("Zugeklappt" in main.banner.texts() and "Heldentat" in main.banner.texts(), "Erfolge gemeldet")
	ok("Ein Siegel bricht" in main.banner.texts() and "Die Krone der Toten" in main.banner.texts(), "Siegel gemeldet")
	_key(KEY_ESCAPE)
	await _idle()
	eq(_seals(), [false, false, true, true, true], "zweites Buch offen")
	ok(tavern.calls.has("unseal 1"), "Siegel einzeln entfernt, Tisch nicht neu gedeckt")
	await _start_bundled()
	eq(_seals(), [false, false, true, true, true], "bleibt nach einem Neustart offen")
	ok(main.achievements.earned.has("sieg"), "Erfolg gespeichert")
	main.settings.set_value("spiel/alle_buecher", true)
	eq(_seals(), [false, false, false, false, false], "Schalter öffnet alles")
	main.settings.set_value("spiel/alle_buecher", false)
	eq(_seals(), [false, false, true, true, true], "und wieder zurück")


func test_started_books_stay_open() -> void:
	await _start_bundled()
	var story: Story = main.library.stories[3]
	var state: GameState = GameState.create(story)
	main.saves.save_state(state)
	await _start_bundled()
	eq(_seals(), [false, true, true, false, true], "angefangenes Buch ist offen, die anderen nicht")
	state._enter("35")
	main.saves.save_state(state)
	await _start_bundled()
	eq(_seals(), [false, true, true, false, false], "ein altes Ende im Spielstand zählt")
	ok(main.achievements.earned.has("sieg"), "alter Sieg zählt")
	eq(main.banner.texts(), "", "ohne Meldungsflut beim Start")


func test_achievements_menu() -> void:
	await _start_at_title()
	_press_button(main.title.achievements_button)
	ok(main.achievements_menu.visible, "Übersicht offen")
	ok("Geheim" in main.achievements_menu.text(), "Geheimes bleibt geheim")
	ok(not "Trugbild\nGreif" in main.achievements_menu.text(), "Text verdeckt")
	_key(KEY_1)
	eq(main.state, Main.State.TITLE, "darunter reagiert nichts")
	_key(KEY_ESCAPE)
	ok(not main.achievements_menu.visible, "Esc schließt")
	ok(not main.title.books_button.disabled, "Hauptmenü wieder da")


func test_broken_achievements_file() -> void:
	for text: String in ["{", "[]", "{\"version\": 1, \"earned\": {}, \"endings\": {\"a\": 3}, \"runs\": {}}"]:
		var file: FileAccess = FileAccess.open(dir.path_join(Achievements.FILE), FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var loaded: Achievements = Achievements.new(dir, main.saves)
		eq(loaded.earned.size() + loaded.endings.size(), 0, "leer statt Absturz")
		ok(not FileAccess.file_exists(dir.path_join(Achievements.FILE)), "beiseitegelegt")


func test_trial_earns_no_endings() -> void:
	await _start_bundled()
	main._trial = true
	main._select_book(0)
	await _idle()
	main.game._enter("23")
	main._turn_from(1)
	await _idle()
	ok(main.achievements.endings.is_empty(), "Probespiel zählt nicht")
	main._trial = false


func test_reader_panel() -> void:
	await _open()
	ok(not main.reader.visible, "von Haus aus aus")
	_key(KEY_L)
	ok(main.reader.visible, "L öffnet das Lesefenster")
	ok(main.game.page_text().left(20) in main.reader.text(), "zeigt den Text")
	eq(main.reader.buttons.size(), main.game.options().size(), "alle Entscheidungen")
	main.settings.set_value("zugang/groesse", 60)
	main.settings.set_value("zugang/farben", "gelb")
	main.settings.set_value("zugang/schrift", "klar")
	eq(main.reader.buttons[0].get_theme_font_size("font_size"), 60, "Größe wirkt sofort")
	await tree.process_frame
	await tree.process_frame
	_key(KEY_DOWN)
	eq(tree.root.gui_get_focus_owner(), main.reader.buttons[0], "Pfeil wählt die erste Entscheidung")
	_key(KEY_ENTER)
	eq(main.state, Main.State.TURNING, "Enter entscheidet")
	ok(not main.reader.visible, "beim Blättern sieht man das Buch")
	await _idle()
	eq(main.game.page_id, "2", "nur einmal geblättert")
	ok(main.reader.visible, "neue Seite wieder groß")
	for index: int in main.game.options().size():
		if main.game.needs_roll(index):
			main.reader.option_chosen.emit(index)
			await _idle()
			ok("Schwierigkeitsgrad" in main.reader.text(), "Ergebnis im Lesefenster")
			eq(main.overlay.result_text(), "", "nicht doppelt")
			_key(KEY_L)
			ok(main.overlay.result_text() != "", "ohne Lesefenster wieder das Ergebnisschild")
			break
	_key(KEY_ESCAPE)
	await _idle()
	ok(not main.reader.visible, "am Tisch zu")


func test_reading_aloud() -> void:
	main.settings.set_value("zugang/vorlesen", true)
	main._announce_table()
	ok("1: Das Testbuch." in main.speaker.last_text and "versiegelt" in main.speaker.last_text, "Bücher mit Ziffern")
	await _open()
	ok(main.game.page_text() in main.speaker.last_text and "1: " in main.speaker.last_text, "Seite mit Entscheidungen")
	main.settings.set_value("zugang/vorlesen", false)
	main.speaker.last_text = ""
	_key(KEY_1)
	await _idle()
	eq(main.speaker.last_text, "", "ausgeschaltet bleibt es still")
	_key(KEY_V)
	ok(main.game.page()["title"] in main.speaker.last_text, "V liest trotzdem")


func test_upscaling_modes() -> void:
	var world: Viewport = main.get_viewport()
	var before: Array = [world.scaling_3d_mode, world.scaling_3d_scale, world.msaa_3d, world.screen_space_aa]
	main.settings.set_value("grafik/skalierung", 0.65)
	eq(world.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR, "ab Werk ohne FSR")
	main.settings.set_value("grafik/verfahren", "fsr1")
	eq(world.scaling_3d_mode, Viewport.SCALING_3D_MODE_FSR, "unter 100 % FSR 1")
	main.settings.set_value("grafik/verfahren", "fsr2")
	eq(world.scaling_3d_mode, Viewport.SCALING_3D_MODE_FSR2, "FSR 2")
	eq(world.msaa_3d, Viewport.MSAA_DISABLED, "FSR 2 glättet selbst")
	main.settings.set_value("grafik/kanten", 8)
	eq(world.msaa_3d, Viewport.MSAA_DISABLED, "bleibt so, wenn jemand die Kantenglättung verstellt")
	main.settings.set_value("grafik/skalierung", 1.0)
	eq(world.scaling_3d_mode, Viewport.SCALING_3D_MODE_FSR2, "auch bei 100 %")
	main.settings.set_value("grafik/verfahren", "fsr1")
	eq(world.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR, "100 % ohne FSR 2 = unverändert")
	eq(world.msaa_3d, Viewport.MSAA_8X, "Kantenglättung kehrt zurück")
	main.settings.set_value("grafik/verfahren", "fsr2")
	main.settings.set_value("grafik/verfahren", "aus")
	for scale: float in [1.0, 0.65]:
		main.settings.set_value("grafik/skalierung", scale)
		eq(world.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR, "Aus ist aus, bei %.2f" % scale)
	eq(world.msaa_3d, Viewport.MSAA_8X, "Kantenglättung bleibt ohne FSR")
	main.settings.set_value("grafik/kanten", 1)
	eq([world.use_taa, world.msaa_3d], [true, Viewport.MSAA_2X], "TAA mit etwas MSAA")
	var now: int = main.state
	main.state = main.State.TURNING
	eq(world.use_taa, false, "beim Umblättern pausiert TAA")
	main.state = now
	eq(world.use_taa, true, "danach läuft es weiter")
	main.settings.set_value("grafik/verfahren", "fsr2")
	eq(world.use_taa, false, "nicht doppelt mit FSR 2")
	main.settings.set_value("grafik/verfahren", "aus")
	main.settings.set_value("grafik/kanten", 4)
	eq(world.use_taa, false, "MSAA schaltet TAA wieder ab")
	world.scaling_3d_mode = before[0]
	world.scaling_3d_scale = before[1]
	world.msaa_3d = before[2]
	world.screen_space_aa = before[3]


func test_settings_do_not_jump() -> void:
	main.settings_menu.open()
	var first: Rect2
	for section: String in GameSettings.SECTIONS:
		main.settings_menu.show_section(section)
		await _frames()
		var panel: Rect2 = main.settings_menu._panel.get_global_rect()
		if section == GameSettings.SECTIONS.keys()[0]:
			first = panel
		eq(panel, first, "gleiche Größe auf jeder Seite: " + section)
		for key: String in main.settings_menu.rows:
			(main.settings_menu.rows[key]["row"] as Control).grab_focus()
			await _frames()
			eq(main.settings_menu._hint.get_line_count(), 1, "eine Zeile: " + key)
			eq(main.settings_menu._panel.get_global_rect(), panel, "Menü bleibt stehen: " + key)
	main.settings_menu.close()


## Zwei Bilder, dann steht die Anordnung der Bedienelemente.
func _frames() -> void:
	for i: int in 2:
		await tree.process_frame


func test_title_with_keys() -> void:
	await _start_at_title()
	_key(KEY_DOWN)
	eq(tree.root.gui_get_focus_owner(), main.title.books_button, "erste Taste wählt den ersten Knopf")
	for _step: int in 6:
		_key(KEY_DOWN)
	_key(KEY_ENTER)
	ok(main.settings_menu.visible, "Einstellungen offen")
	_key(KEY_DOWN)
	_key(KEY_RIGHT)
	eq(main.settings.value("spiel/tempo"), 1.6, "Pfeil nach rechts verstellt")
	_key(KEY_LEFT)
	eq(main.settings.value("spiel/tempo"), 1.0, "Pfeil nach links zurück")
	_key(KEY_ESCAPE)
	ok(not main.settings_menu.visible, "Esc schließt nur die Einstellungen")
	eq(main.state, Main.State.TITLE, "zurück im Hauptmenü")


func test_settings_while_reading() -> void:
	await _open()
	main.overlay.settings_pressed.emit()
	await tree.process_frame
	ok(main.settings_menu.visible, "offen")
	ok(not main.page_view.right_page().reading, "der Text hält still")
	_click(_option_pos(0))
	_key(KEY_1)
	eq(main.state, Main.State.READING, "keine Wahl hinter den Einstellungen")
	eq(main.game.page_id, "1", "gleiche Seite")
	main.settings.set_value("spiel/lebendige_schrift", false)
	_press_button(main.settings_menu.done_button)
	ok(not main.settings_menu.visible, "zu")
	ok(not main.page_view.right_page().reading, "lebendige Schrift abgeschaltet")
	_key(KEY_1)
	await _idle()
	eq(main.game.page_id, "2", "weiter geht es")
	ok(not main.page_view.right_page().reading, "bleibt nach dem Blättern aus")


func test_every_setting_works_from_the_menu() -> void:
	var window: Dictionary = {"mode": DisplayServer.WINDOW_MODE_WINDOWED, "size": Vector2i.ZERO}
	main.get_window_mode = func() -> int: return window["mode"]
	main.set_window_mode = func(mode: int) -> void: window["mode"] = mode
	main.set_window_size = func(size: Vector2i) -> void: window["size"] = size
	main.overlay.settings_pressed.emit()
	for section: String in GameSettings.SECTIONS:
		await tree.process_frame
		_press_button(main.settings_menu.tabs[section])
		await tree.process_frame
		eq(main.settings_menu.rows.keys(), Array(GameSettings.keys_of(section)), section + ": alle Zeilen")
		for key: String in GameSettings.keys_of(section):
			var parts: Dictionary = main.settings_menu.rows[key]
			var before_value: Variant = main.settings.value(key)
			if parts["slider"] != null:
				var slider: HSlider = parts["slider"]
				slider.value = slider.min_value if before_value > slider.min_value else slider.max_value
			else:
				_press_button(parts["forward"])
			ok(not GameSettings.is_same_value(main.settings.value(key), before_value), key + " verstellt")
			eq((parts["value"] as Label).text, main.settings.value_text(key), key + " angezeigt")
		_press_button(main.settings_menu.reset_button)
		for key: String in GameSettings.keys_of(section):
			ok(GameSettings.is_same_value(main.settings.value(key), GameSettings.SPECS[key]["default"]), key + " zurückgesetzt")
	eq(window["size"], Vector2i(1600, 900), "Fenstergröße gesetzt")
	main.settings.set_value("grafik/stufe", "niedrig")
	ok(is_equal_approx(tree.root.scaling_3d_scale, 0.7), "3D-Auflösung wirkt")
	eq(tree.root.msaa_3d, Viewport.MSAA_DISABLED, "Kantenglättung wirkt")
	main.settings.set_value("grafik/stufe", "hoch")
	eq(tree.root.msaa_3d, Viewport.MSAA_4X, "wieder hoch")
	main.settings_menu.close()


func test_silence_in_background() -> void:
	main.settings.set_value("ton/hintergrund", false)
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok(AudioServer.is_bus_mute(0), "stumm")
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	ok(not AudioServer.is_bus_mute(0), "wieder zu hören")


func test_workshop_book_from_title_to_table() -> void:
	await _start_at_title()
	_press_button(main.title.editor_button)
	ok(main.editor.visible, "Buchwerkstatt offen")
	_key(KEY_F1)
	_click(Vector2(100, 300))
	eq(main.state, Main.State.TITLE, "dahinter passiert nichts")
	var id: String = main.editor.store.create("klassisch")
	ok(id != "", "Buch aus Vorlage")
	main.editor.books_changed.emit()
	_key(KEY_ESCAPE)
	ok(not main.editor.visible, "Esc schließt die Werkstatt")
	eq(main.state, Main.State.TITLE, "im Hauptmenü")
	eq(tavern.infos.size(), 3, "Buch liegt auf dem Tisch")
	eq(tavern.infos[0]["title"], "Das Testbuch", "eigene Bücher kommen zuletzt")
	main.title.books_pressed.emit()
	_key(KEY_3)
	await _idle()
	eq(main.state, Main.State.READING, "lässt sich lesen")
	eq(main.game.story.id, id, "richtiges Buch")


func test_trial_leaves_the_save_alone() -> void:
	await _start_at_title()
	var id: String = main.editor.store.create("klassisch")
	main.title.editor_pressed.emit()
	main.editor.play(id)
	ok(not main.editor.visible, "Werkstatt zu")
	await _idle()
	eq(main.state, Main.State.READING, "Probespiel läuft")
	_key(KEY_1)
	await _idle()
	var page: String = main.game.page_id
	ok(page != main.game.story.start, "gespielt")
	eq(SaveManager.new(dir).saved_at(main.game.story), 0, "kein richtiger Spielstand")
	_key(KEY_ESCAPE)
	await _idle()
	await tree.process_frame
	ok(main.editor.visible, "zurück in der Werkstatt")
	ok(main.editor.view is BookEditorBook, "beim selben Buch")
	eq(main.state, Main.State.TITLE, "Tisch ruht")
	eq(main.saves.saved_at(main.game.story), 0, "weiterhin keiner")
	main.editor.close()
	eq(main.title.continue_button.visible, false, "Probespiel zählt nicht als Weiterlesen")


func test_continue_finds_a_book_on_the_second_shelf() -> void:
	for _number: int in 5:
		main.editor.store.create("leer")
	main._read_books()
	eq(main._shelves(), 2, "zwei Stapel")
	_key(KEY_RIGHT)
	_key(KEY_1)
	await _idle()
	var id: String = main.game.story.id
	_key(KEY_ESCAPE)
	await _idle()
	await _start_at_title()
	main.title.continue_pressed.emit()
	await _idle()
	eq(main.game.story.id, id, "richtiges Buch")
	eq(main._shelf, 1, "zweiter Stapel liegt auf dem Tisch")


func test_trial_as_second_run() -> void:
	await _start_at_title()
	var id: String = main.editor.store.create("lebendig")
	var story: Story = Story.load_file(main.editor.store.book_path(id))
	var ending: String = ""
	for page_id: String in story.pages:
		if story.page(page_id)["ending"] != "":
			ending = page_id
	main.editor.play_again_requested.emit(main.editor.store.book_path(id), ending)
	await _idle()
	eq(main.state, Main.State.READING, "Probespiel läuft")
	eq(main.game.to_dict(), GameState.create(main.game.story, {"runs": 1, "last": ending}).to_dict(), "wie nach einem beendeten Durchgang")
	ok(main.game.to_dict() != GameState.create(main.game.story).to_dict(), "anders als beim ersten Mal")
	_key(KEY_ESCAPE)
	await _idle()
	eq(SaveManager.new(dir).load_memory(main.game.story)["runs"], 0, "das echte Gedächtnis bleibt leer")


func test_menu_panels() -> void:
	await _stop()
	at_title = true
	await _start(["res://tests/fixtures/gut"] as Array[String])
	at_title = false
	_press_button(main.title.hero_button)
	ok(main.hero_panel.visible, "Charakterbogen offen")
	main.hero_panel.name_edit.text = "Mira"
	main.hero_panel.gift_buttons[1].pressed.emit()
	_key(KEY_1)
	eq(main.state, Main.State.TITLE, "darunter reagiert nichts")
	_press_button(main.hero_panel.done_button)
	ok(not main.hero_panel.visible, "zu")
	eq(Hero.new(dir, main.saves).name, "Mira", "gespeichert")
	_press_button(main.title.party_button)
	ok(main.party_panel.visible, "Runde offen")
	main.party_panel.edits[0].text = "A"
	main.party_panel.edits[1].text = "B"
	main.party_panel.switch_button.button_pressed = true
	_key(KEY_ESCAPE)
	eq(main.party.is_active(), true, "Runde sitzt am Tisch")
	ok(not main.title.books_button.disabled, "Hauptmenü wieder da")
	_press_button(main.title.books_button)
	await _open()
	eq([main.game.hero_name, main.game.gift], ["Mira", "zaeh"], "Held spielt mit")


func test_party_reads() -> void:
	main.party.setup(["Mira", "Ben"], true)
	await _open()
	var page: String = main.game.page_id
	ok("Mira stimmt ab" in main.overlay.caption_text(), main.overlay.caption_text())
	_key(KEY_1)
	await _idle()
	eq(main.game.page_id, page, "eine Stimme reicht nicht")
	ok("Ben stimmt ab" in main.overlay.caption_text(), "dann Ben")
	_key(KEY_BACKSPACE)
	ok("Mira stimmt ab" in main.overlay.caption_text(), "zurückgenommen")
	_key(KEY_K)
	ok(main.way_panel.visible, "Karte offen")
	_key(KEY_1)
	eq(main.party.votes.size(), 0, "darunter wird nicht abgestimmt")
	_key(KEY_K)
	ok(not main.way_panel.visible, "Karte zu")
	_key(KEY_1)
	_key(KEY_1)
	await _idle()
	ok(main.game.page_id != page or not main.game.pending.is_empty(), "einig: weiter")
	eq(main.ways.seen(main.game.story).has(page), true, "Weg ist auf der Karte")
	_key(KEY_ESCAPE)
	await _idle()
	ok(not "stimmt ab" in main.overlay.caption_text(), "am Tisch kein Schild der Runde")


func test_table_fog() -> void:
	var down: Array = TableFog.wind(Vector3(0, 0.3, 0), Vector3(0, 0.1, 0), 0.1, 0.6, 1.0)
	ok(down[0].w > 0.0, "was sich senkt, drückt den Nebel weg")
	ok(TableFog.wind(Vector3(0, 0.1, 0), Vector3(0, 0.3, 0), 0.1, 0.6, 1.0)[0].w < 0.0, "was sich hebt, saugt ihn an")
	var along: Array = TableFog.wind(Vector3.ZERO, Vector3(0.1, 0, 0), 0.1, 0.6, 1.0)
	ok(along[1].x > 0.0 and is_zero_approx(along[1].y), "waagerecht nimmt es ihn mit")
	var high: Array = TableFog.wind(Vector3(0, 2, 0), Vector3(0.1, 2, 0), 0.1, 0.6, 1.0)
	ok(high[1].length() < along[1].length() * 0.1, "hoch über dem Tisch bleibt er ruhig")
	ok(TableFog.wind(Vector3.ZERO, Vector3(9, 0, 9), 0.0, 0.6, 1.0)[1].length() < 3.0, "ein Sprung wird kein Sturm")


func test_update_entry() -> void:
	at_title = true
	await _stop()
	await _start(["res://tests/fixtures/gut"])
	ok(not main.title.update_button.visible, "ohne Neues kein Knopf")
	main.updater.offer = {"version": "9.1", "url": "", "size": 2000000, "sha256": "", "news": ["Mehr Nebel"] as Array[String]}
	main.updater.found.emit()
	ok(main.title.update_button.visible, "Knopf da")
	main.title.update_button.pressed.emit()
	ok(main.update_panel.visible and main._is_covered(), "Fenster offen")
	ok(main.update_panel.text().contains("9.1") and main.update_panel.text().contains("Mehr Nebel"), "sagt, was neu ist")
	main.update_panel.go_button.pressed.emit()
	eq(main.updater.step, Updater.Step.FAILED, "aus dem Projekt heraus wird nichts ersetzt")
	ok(main.update_panel._state.text.contains("unverändert"), "beruhigt")
	_key(KEY_ESCAPE)
	ok(not main.update_panel.visible and not main.title.update_button.disabled, "zurück im Menü")
