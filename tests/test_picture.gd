extends "res://tests/test_case.gd"
## Standbilder und Tinten-Schleifen auf der linken Seite.

var view: PageView
var story: Story


func before() -> void:
	Story.illustration_dir = "res://tests/fixtures/bilder"
	story = Story.load_file("res://tests/fixtures/gut/testbuch.json")
	view = PageView.new()
	tree.root.add_child(view)


func after() -> void:
	Story.illustration_dir = Story.ILLUSTRATION_DIR
	view.queue_free()
	await tree.process_frame


func _state(illustration: String) -> GameState:
	story.pages["1"]["illustration"] = illustration
	return GameState.create(story)


func _left_modes() -> Array[int]:
	var out: Array[int] = []
	for spread: Dictionary in view._spreads:
		out.append((spread["left_viewport"] as SubViewport).render_target_update_mode)
	return out


func test_loop_runs_and_wraps() -> void:
	view.show_state(_state("probe"))
	var picture: PagePicture = view.left_page().picture
	eq(picture.is_playing(), true, "läuft")
	eq(picture.position_in_loop(), 0.0, "beginnt mit Bild 0")
	picture._process(0.25)
	ok(is_equal_approx(picture.position_in_loop(), 2.5), "10 Bilder je Sekunde")
	picture._process(0.3)
	ok(is_equal_approx(picture.position_in_loop(), 0.5), "nach Bild 4 folgt 0")


func test_still_when_loop_missing_or_broken() -> void:
	for illustration: String in ["nurbild", "defekt", "zuviel", "ohnejson", "hoch"]:
		view.show_state(_state(illustration))
		eq(view.left_page().is_animated(), false, illustration + ": Standbild")
		eq(view.left_page().picture.has_picture(), true, illustration + ": Bild vorhanden")
		ok(not _left_modes().has(SubViewport.UPDATE_ALWAYS), illustration + ": nicht laufend neu gezeichnet")
	view.show_state(_state("gibt_es_nicht"))
	eq(view.left_page().picture.has_picture(), false, "ohne Bild")


func test_wide_pictures_use_the_visible_strip() -> void:
	view.show_state(_state("nurbild"))
	var still: Rect2 = view.left_page().picture.get_rect()
	eq(view.left_page().picture.region(), PagePicture.STRIP, "Ausschnitt")
	view.show_state(_state("probe"))
	eq(view.left_page().picture.get_rect(), still, "Schleife deckungsgleich mit dem Standbild")
	view.show_state(_state("hoch"))
	eq(view.left_page().picture.region(), Rect2(0, 0, 880, 620), "hohes Bild ganz")


## Beim Blättern laufen alte und neue Seite; danach nur noch die sichtbare.
func test_turning_and_stopping() -> void:
	var state: GameState = _state("probe")
	view.show_state(state)
	var first: PagePicture = view.left_page().picture
	first._process(0.12)
	var before_refresh: float = first.position_in_loop()
	view.refresh(state)
	eq(first.position_in_loop(), before_refresh, "Neusetzen derselben Seite springt nicht")
	view.show_state(state)
	eq(first.is_playing(), true, "alte Seite läuft beim Blättern weiter")
	eq(first.position_in_loop(), before_refresh, "und springt nicht")
	eq(_left_modes().count(SubViewport.UPDATE_ALWAYS), 2, "beide gezeichnet")
	view.settle()
	eq(first.is_playing(), false, "alte Seite angehalten")
	eq(view.left_page().is_animated(), true, "neue läuft")
	eq(_left_modes().count(SubViewport.UPDATE_ALWAYS), 1, "nur die sichtbare gezeichnet")
	view.stop()
	eq(view.left_page().is_animated(), false, "alles angehalten")
	ok(not _left_modes().has(SubViewport.UPDATE_ALWAYS), "nichts wird mehr gezeichnet")
	view.show_state(state)
	eq(view.left_page().is_animated(), true, "läuft beim nächsten Öffnen wieder")
	eq(view.left_page().picture.position_in_loop(), 0.0, "von vorn")


func test_loop_is_no_illustration_of_its_own() -> void:
	story.pages["1"]["illustration"] = "probe_loop"
	ok("probe_loop" in "\n".join(story.validate()), "als fehlend gemeldet")


## Alle mitgelieferten Schleifen sind brauchbar und verlustfrei importiert; neue werden mitgeprüft.
func test_shipped_loops() -> void:
	Story.illustration_dir = Story.ILLUSTRATION_DIR
	var found: int = 0
	for file: String in DirAccess.get_files_at(Story.ILLUSTRATION_DIR):
		if not file.ends_with("_loop.json"):
			continue
		found += 1
		var illustration: String = file.trim_suffix("_loop.json")
		view.show_state(_state(illustration))
		eq(view.left_page().is_animated(), true, illustration + " läuft")
		var config: ConfigFile = ConfigFile.new()
		config.load("%s/%s_loop.png.import" % [Story.ILLUSTRATION_DIR, illustration])
		eq(config.get_value("params", "compress/mode"), 0, illustration + " verlustfrei")
	ok(found >= 4, "Schleifen gefunden")


## Nur mit Grafik: Deckkraft stimmt bis an den Rand, Nachbarfelder laufen nicht herein.
func test_pixels() -> void:
	var texture: Texture2D = view.show_state(_state("probe"))[0]
	var picture: PagePicture = view.left_page().picture
	eq(picture.is_playing(), true, "läuft")
	if DisplayServer.get_name() == "headless":
		return
	picture.stop()
	for entry: Array in [[0.0, 40.0], [1.5, 100.0], [4.0, 200.0], [4.5, 120.0]]:
		picture._position = entry[0]
		picture._process(0.0)
		for _frame: int in 3:
			await RenderingServer.frame_post_draw
		var image: Image = texture.get_image()
		var area: Rect2 = picture.get_rect()
		for spot: Vector2 in [Vector2(0.5, 0.5), Vector2(0.003, 0.3), Vector2(0.997, 0.3), Vector2(0.3, 0.004), Vector2(0.3, 0.996)]:
			var alpha: float = image.get_pixelv(Vector2i(area.position + area.size * spot)).a * 255.0
			ok(absf(alpha - entry[1]) < 3.0, "Bild %s an %s: %s" % [entry[0], spot, alpha])


## Ohne Mipmaps flimmert eine Textur im Raum, sobald sich die Kamera bewegt.
func test_room_textures_have_mipmaps() -> void:
	for file: String in DirAccess.get_files_at("res://assets/textures"):
		var config: ConfigFile = ConfigFile.new()
		if file.ends_with(".import") and config.load("res://assets/textures/" + file) == OK and config.get_value("remap", "importer", "") == "texture" \
				and config.has_section_key("params", "mipmaps/generate"):
			eq(config.get_value("params", "mipmaps/generate"), true, file)
