extends SceneTree
## Spielt das echte Spiel mit echten Eingaben an und legt Bildschirmfotos ab (braucht scenes/tavern.tscn, sonst Attrappe):
## env -u WAYLAND_DISPLAY MESA_VK_WSI_DEBUG=sw xvfb-run -a -s "-screen 0 2600x1200x24" godot --gpu-index 0 --display-driver x11 --audio-driver Dummy --path . --resolution 1600x900 --script res://tests/tools/play_shots.gd -- --out=<Ordner> --user-dir=<Ordner>
## Rechnet auf der Grafikkarte, ohne Fenster und ohne Ton. Ohne Grafikkarte: --gpu-index weglassen, --fixed-fps 10 und hinten --grob ergänzen.

var _out: String = ""
var _main: Main
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument == "--grob":  # für Software-Rendering ohne Grafikkarte
			root.scaling_3d_scale = 0.5
			root.msaa_3d = Viewport.MSAA_DISABLED
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	if not ResourceLoader.exists("res://scenes/tavern.tscn"):
		_main.tavern = (load("res://tests/fake_tavern.gd") as GDScript).new()
	_main.roller = func() -> int: return 17
	_main.start_at_title = false
	root.add_child(_main)
	await _wait(0.5)
	var book: Vector2 = _find_book(0)
	_expect(book.x >= 0, "Buch 0 auf dem Bildschirm gefunden")
	_move(book)
	await _wait(0.6)
	await _shot("1_menue")
	_click(book)
	_click(book)
	await _wait(0.5)
	await _shot("2_oeffnen")
	await _idle()
	await _shot("3_lesen")
	for index: int in _main.page_view.right_page().option_rects.size():
		var at: Vector2 = _find_option(index)
		_expect(at.x >= 0, "Wahl %d anklickbar" % index)
	_move(_find_option(1))
	await _wait(0.2)
	_expect(_main.page_view.right_page().hovered == 1, "Hover auf Wahl 1")
	await _shot("4_hover")
	_click(_find_option(0))
	await _wait(0.45)
	await _shot("5_blaettern")
	await _idle()
	_expect(_main.game.page_id == "2", "Klick führt auf Seite 2")
	_click(_find_option(0))
	await _idle()
	await _shot("6_probe_davor")
	if _main.game.needs_roll(0):
		_click(_find_option(0))
		await _wait(0.7)
		await _shot("7_wuerfeln")
		await _idle()
		await _shot("8_ergebnis")
		_expect(_find_option(0).x >= 0, "Weiter anklickbar")
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	await _idle()
	_click(_find_book(0))
	await _wait(0.4)
	await _shot("9_dialog")
	print("Fehlgeschlagen: %d" % _failed)
	_main.queue_free()
	await _wait(0.2)
	quit(1 if _failed > 0 else 0)


func _expect(condition: bool, what: String) -> void:
	print("%s %s" % ["ok     " if condition else "FEHLER ", what])
	_failed += 0 if condition else 1


func _find_book(index: int) -> Vector2:
	return _scan(func(at: Vector2) -> bool: return _main.tavern.book_at(at) == index)


func _find_option(index: int) -> Vector2:
	return _scan(func(at: Vector2) -> bool: return _main.page_view.option_at(_main.tavern.page_at(at)) == index)


## Mittlerer Treffer eines Rasters über das Fenster; (-1, -1), wenn nichts trifft.
func _scan(hit: Callable) -> Vector2:
	var area: Vector2 = root.get_visible_rect().size
	var hits: Array[Vector2] = []
	for y: int in range(4, int(area.y), 8):
		for x: int in range(4, int(area.x), 16):
			if hit.call(Vector2(x, y)):
				hits.append(Vector2(x, y))
	return hits[hits.size() / 2] if not hits.is_empty() else Vector2(-1, -1)


func _idle() -> void:
	while _main.state not in [Main.State.MENU, Main.State.READING, Main.State.DIALOG]:
		await process_frame
	await _wait(0.2)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


func _move(at: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at
	root.push_input(event, true)


func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		root.push_input(event, true)
