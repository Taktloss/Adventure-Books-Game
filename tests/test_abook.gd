extends "res://tests/test_case.gd"
## Buchpakete: Hin- und Rückweg, kaputte und bösartige Pakete, Vorlagen, Quellen.

var dir: String
var store: BookStore


func before() -> void:
	dir = fresh_dir("abook")
	store = BookStore.new(dir)


func after() -> void:
	wipe(dir)


func _image(size: Vector2i = Vector2i(64, 90), color: Color = Color.DARK_RED) -> Image:
	var out: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	out.fill(color)
	return out


func _png() -> PackedByteArray:
	return _image().save_png_to_buffer()


func _book(id: String = "fremd") -> Dictionary:
	return {"id": id, "title": "Fremdes Buch", "start": "1", "pages": {"1": {"title": "Eins", "text": "Text.", "ending": "victory"}}}


func _manifest(id: String = "fremd") -> Dictionary:
	return {"format": "abook", "version": 1, "id": id, "title": "Fremdes Buch"}


## Baut ein beliebiges Paket; Werte sind Bytes, Texte oder Dictionaries.
func _pack(name: String, files: Dictionary) -> String:
	var path: String = dir.path_join(name)
	var zip: ZIPPacker = ZIPPacker.new()
	zip.open(path)
	for entry: String in files:
		var value: Variant = files[entry]
		zip.start_file(entry)
		zip.write_file(value if value is PackedByteArray else (value if value is String else JSON.stringify(value)).to_utf8_buffer())
		zip.close_file()
	zip.close()
	return path


func _package(extra: Dictionary = {}, id: String = "fremd") -> String:
	var files: Dictionary = {"manifest.json": _manifest(id), "book.json": _book(id)}
	files.merge(extra, true)
	return _pack("paket.abook", files)


func _rejected(path: String, reason: String, message: String) -> void:
	var result: Dictionary = store.import_book(path)
	eq(result["status"], BookStore.Import.FAILED, message)
	ok(str(result["message"]).contains(reason), "%s: Meldung „%s“ nennt „%s“" % [message, result["message"], reason])
	eq(store.list().size(), 0, message + ": nichts übernommen")


func test_round_trip_keeps_everything() -> void:
	var id: String = store.create("tiefe")
	var data: Dictionary = store.load_book(id)
	data["pages"]["1"]["notes"] = [{"text": "Bleib wach", "again": true}]
	data["pages"]["1"]["illustration"] = store.add_picture(id, _image(Vector2i(880, 620)))
	eq(store.save_book(id, data), "", "gespeichert")
	eq(store.set_cover(id, _image()), "", "Cover gespeichert")
	var path: String = dir.path_join("buch.abook")
	eq(store.export_book(id, path), "", "exportiert")
	eq(int(store.load_book(id)["version"]), 1, "erste Fassung")
	var original: Dictionary = store.load_book(id)
	var other: BookStore = BookStore.new(dir.path_join("anderer"))
	var result: Dictionary = other.import_book(path)
	eq(result["status"], BookStore.Import.OK, "importiert: " + str(result["message"]))
	eq(other.load_book(id), original, "book.json unverändert")
	eq(FileAccess.get_file_as_bytes(other.cover_path(id)), FileAccess.get_file_as_bytes(store.cover_path(id)), "Cover gleich")
	eq(other.pictures(id), store.pictures(id), "Bilder gleich")
	var library: StoryLibrary = StoryLibrary.new()
	library.load_dirs(["res://stories", other.dir])
	eq(library.problems.size(), 0, "Bibliothek lädt eigene Bücher")
	var mine: Array[Story] = library.stories.filter(func(story: Story) -> bool: return story.id == id)
	eq(mine.size(), 1, "eigenes Buch in der Bibliothek")
	if mine.size() == 1:
		eq(mine[0].cover_path(), other.cover_path(id), "Coverpfad")
		ok(PagePicture.own_texture(mine[0].page("1")["illustration"]) != null, "Seitenbild ladbar")
		eq(mine[0].validate().size(), 0, "keine Hinweise: " + str(mine[0].validate()))
	eq(store.export_book(id, path), "", "noch einmal")
	eq(Abook.peek(path)["version"], 2, "Fassung zählt hoch")


func test_same_id_asks_first() -> void:
	var path: String = _package()
	eq(store.import_book(path)["status"], BookStore.Import.OK, "frei")
	var changed: Dictionary = store.load_book("fremd")
	changed["title"] = "Meins"
	store.save_book("fremd", changed)
	var result: Dictionary = store.import_book(path)
	eq(result["status"], BookStore.Import.CONFLICT, "Konflikt")
	eq(result["bundled"], false, "eigenes Buch")
	eq(store.load_book("fremd")["title"], "Meins", "nichts überschrieben")
	eq(store.finish_import(result, false)["id"], "fremd_2", "als Kopie")
	eq(store.load_book("fremd_2")["id"], "fremd_2", "id im Buch angepasst")
	eq(store.load_book("fremd")["title"], "Meins", "Original bleibt")
	eq(store.finish_import(store.import_book(path), true)["status"], BookStore.Import.OK, "ersetzt")
	eq(store.load_book("fremd")["title"], "Fremdes Buch", "Inhalt ersetzt")
	eq(store.list().size(), 2, "keine Reste")


func test_bundled_books_are_never_replaced() -> void:
	var library: StoryLibrary = StoryLibrary.new()
	library.load_dirs(["res://stories"])
	var id: String = library.stories[0].id
	var path: String = _package({}, id)
	var result: Dictionary = store.import_book(path)
	eq(result["status"], BookStore.Import.CONFLICT, "Konflikt")
	eq(result["bundled"], true, "mitgeliefert")
	eq(store.finish_import(result, true)["status"], BookStore.Import.FAILED, "nicht ersetzbar")
	eq(store.list().size(), 0, "nichts angelegt")
	eq(store.finish_import(store.import_book(path), false)["id"], id + "_2", "Kopie geht")


func test_rejects_unexpected_names() -> void:
	for name: String in ["../boese.json", "/etc/boese", "bilder/../../x.png", "C:\\x.png", "bilder\\x.png", "x.gd", "x.tres",
			"bilder/x.gd", "bilder/unter/x.png", "bilder/X.PNG", "Cover.png"]:
		_rejected(_package({name: _png()}), "unerwartete Datei", name)
	ok(not FileAccess.file_exists(dir.path_join("boese.json")), "nichts außerhalb")


func test_rejects_broken_packages() -> void:
	var file: FileAccess = FileAccess.open(dir.path_join("leer.abook"), FileAccess.WRITE)
	file.close()
	_rejected(dir.path_join("leer.abook"), "kein lesbares", "leere Datei")
	file = FileAccess.open(dir.path_join("text.abook"), FileAccess.WRITE)
	file.store_string("Das ist kein ZIP, sondern nur ein längerer Text ohne Bedeutung.")
	file.close()
	_rejected(dir.path_join("text.abook"), "kein lesbares", "Textdatei")
	_rejected(dir.path_join("fehlt.abook"), "nicht öffnen", "fehlende Datei")
	_rejected(_pack("a.abook", {"manifest.json": _manifest()}), "fehlt book.json", "ohne Buch")
	_rejected(_pack("b.abook", {"book.json": _book()}), "fehlt manifest.json", "ohne Beschreibung")
	_rejected(_package({"manifest.json": "{kaputt"}), "gültige Beschreibung", "kaputte Beschreibung")
	_rejected(_package({"manifest.json": _manifest().merged({"version": 99}, true)}), "neueren Fassung", "neueres Format")
	_rejected(_package({"manifest.json": _manifest("anders")}), "passen nicht", "andere id")
	_rejected(_package({"book.json": "{\"id\": "}), "book.json", "kaputtes JSON")
	_rejected(_package({"book.json": "[1, 2]"}), "book.json", "Liste statt Buch")
	_rejected(_package({"cover.png": "kein Bild, nur Text, der lang genug ist"}), "cover.png", "kaputtes Cover")
	_rejected(_package({"cover.png": _png().slice(0, 60)}), "cover.png", "abgeschnittenes PNG")
	_rejected(_package({"bilder/a.png": _image().save_jpg_to_buffer()}), "bilder/a.png", "JPEG als PNG")
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(_package({"cover.png": _png()}))
	for cut: int in [10, bytes.size() / 2, bytes.size() - 5]:
		file = FileAccess.open(dir.path_join("kurz.abook"), FileAccess.WRITE)
		file.store_buffer(bytes.slice(0, cut))
		file.close()
		_rejected(dir.path_join("kurz.abook"), "kein lesbares", "nach %d Bytes abgeschnitten" % cut)


func test_rejects_bad_books() -> void:
	var cases: Dictionary = {
		"zu lang": {"title": "wort ".repeat(2000)}, "Wort": {"title": "x".repeat(300)}, "zu groß": {"order": 1e300},
		"Startseite": {"start": "7"}, "id": {"id": "../weg"}, "muss": {"pages": [1]}, "bilder/fehlt.png": {"pages": {"1": {"illustration": "bilder/fehlt.png", "ending": "victory"}}},
		"illustration": {"pages": {"1": {"illustration": "../../geheim", "ending": "victory"}}},
	}
	for reason: String in cases:
		_rejected(_package({"book.json": _book().merged(cases[reason], true)}), reason, "Buch: " + reason)
	_rejected(_package({"book.json": {"id": "fremd", "title": "Zu", "sealed": true}}), "keine Seiten", "versiegelt und leer")
	var many: Dictionary = _book()
	for index: int in 600:
		many["pages"][str(index)] = {"ending": "victory"}
	_rejected(_package({"book.json": many}), "zu lange Liste", "600 Seiten")
	var deep: String = "{\"id\":\"fremd\",\"title\":\"x\",\"pages\":" + "[".repeat(400) + "]".repeat(400) + "}"
	_rejected(_package({"book.json": deep}), "verschachtelt", "tiefes JSON")


func test_rejects_huge_sizes() -> void:
	# Bildmaße: 30000 x 30000 nur im Kopf behauptet.
	var huge: PackedByteArray = _png()
	for at: int in [16, 20]:
		huge[at + 2] = 0x75
		huge[at + 3] = 0x30
	_rejected(_package({"cover.png": huge}), "Bildpunkte", "riesige Bildmaße")
	_rejected(_package({"cover.png": _image(Vector2i(5000, 10)).save_png_to_buffer()}), "Bildpunkte", "zu breites Cover")
	# Ausgepackte Größe: im Verzeichnis auf 3 GB gefälscht.
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(_package({"cover.png": _png()}))
	var at: int = bytes.decode_u32(bytes.size() - 6)
	while bytes.slice(at + 46, at + 46 + bytes.decode_u16(at + 28)).get_string_from_ascii() != "cover.png":
		at += 46 + bytes.decode_u16(at + 28) + bytes.decode_u16(at + 30) + bytes.decode_u16(at + 32)
	bytes.encode_u32(at + 24, 3000000000)
	var file: FileAccess = FileAccess.open(dir.path_join("gross.abook"), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	_rejected(dir.path_join("gross.abook"), "zu groß", "gefälschte Größe")
	_rejected(_package({"book.json": " ".repeat(3 * 1024 * 1024)}), "zu groß", "3 MB Leerzeichen")
	var many: Dictionary = {}
	for index: int in 210:
		many["bilder/b%d.png" % index] = "x"
	_rejected(_package(many), "zu viele Dateien", "210 Dateien")


func test_unfinished_swap_is_repaired() -> void:
	store.import_book(_package())
	DirAccess.rename_absolute(store.folder("fremd"), store.dir.path_join(".alt-fremd"))
	DirAccess.make_dir_recursive_absolute(store.dir.path_join(".neu-halb/bilder"))
	eq(store.list().size(), 1, "altes Buch ist wieder da")
	ok(not DirAccess.dir_exists_absolute(store.dir.path_join(".neu-halb")), "halbes Buch entfernt")


func test_copy_and_remove() -> void:
	var id: String = store.create("leer")
	store.set_cover(id, _image())
	var copy: String = store.duplicate_book(id)
	ok(copy != "" and copy != id and store.has_cover(copy), "Kopie mit Cover")
	eq(store.load_book(copy)["title"], "Mein neues Buch (Kopie)", "Titel der Kopie")
	eq(store.remove(id), true, "gelöscht")
	eq(store.list().size(), 1, "nur die Kopie bleibt")
	eq(store.remove("../abook"), false, "keine Pfade")


func test_templates_are_complete() -> void:
	ok(BookStore.TEMPLATES.size() >= 3, "mindestens drei")
	for template: String in BookStore.TEMPLATES:
		var story: Story = Story.load_file("%s/%s.json" % [BookStore.TEMPLATE_DIR, template])
		ok(story != null, "%s lädt: %s" % [template, Story.last_error])
		if story != null:
			eq(story.validate(), PackedStringArray(), template + " ohne Hinweise")
			_play_through(story, template)


## Spielt mit vielen festen Zufallsfolgen; jede Seite muss vorkommen und jeder Durchgang enden.
func _play_through(story: Story, name: String) -> void:
	var seen: Dictionary = {}
	for round_index: int in 400:
		var random: RandomNumberGenerator = RandomNumberGenerator.new()
		random.seed = round_index
		var state: GameState = GameState.create(story)
		var steps: int = 0
		while steps <= 200:
			seen[state.page_id] = true
			var open: Array = range(state.options().size()).filter(func(index: int) -> bool: return state.options()[index]["enabled"] and state.options()[index]["kind"] != "phantom")
			var pick: int = open[random.randi() % open.size()]
			if not state.choose(pick, random.randi_range(1, 20)):
				break
			steps += 1
		ok(story.page(state.page_id)["ending"] != "", "%s: endet nicht auf Seite %s" % [name, state.page_id])
		ok(steps <= 200, name + ": Durchgang endet")
	eq(seen.size(), story.pages.size(), name + ": alle Seiten kommen vor")


## Die Vorlage zum Abschauen führt wirklich jeden Effekt vor.
func test_living_template_shows_every_effect() -> void:
	var data: Dictionary = Abook.parse(FileAccess.get_file_as_bytes("res://templates/lebendig.json"))
	var text: String = JSON.stringify(data)
	for field: String in ["sanity", "sanity_name", "sanity_color", "mad_at", "madness_page", "madness_text", "mood", "aftermath", "note_color",
			"mad_text", "shifts", "notes", "again", "any", "phantom", "phantom_text", "ending_label", "set_flags",
			"item", "not_item", "flag", "not_flag", "sanity_min", "sanity_max"]:
		ok(text.contains("\"%s\":" % field), "Vorlage zeigt " + field)
	eq(BookDraft.new("lebendig", "", data).problems(), [] as Array[Dictionary], "keine Beanstandung")


func test_images() -> void:
	var source: Image = Image.create(300, 400, false, Image.FORMAT_RGBA8)
	source.fill(Color.WHITE)
	var corners: Array[Vector2] = [Vector2(60, 50), Vector2(240, 70), Vector2(260, 360), Vector2(40, 340)]
	for y: int in 400:
		for x: int in 300:
			if Geometry2D.is_point_in_polygon(Vector2(x, y), PackedVector2Array(corners)):
				source.set_pixel(x, y, Color.RED if y < 200 else Color.BLUE)
	var cover: Image = BookImages.warp(source, corners, Vector2i(100, 140))
	eq(cover.get_size(), Vector2i(100, 140), "Maß")
	for spot: Vector2i in [Vector2i(3, 3), Vector2i(96, 3)]:
		ok(cover.get_pixelv(spot).is_equal_approx(Color.RED), "oben rot, kein Tisch: %s" % spot)
	for spot: Vector2i in [Vector2i(3, 136), Vector2i(96, 136)]:
		ok(cover.get_pixelv(spot).is_equal_approx(Color.BLUE), "unten blau, kein Tisch: %s" % spot)
	eq(BookImages.corners_problem(corners), "", "brauchbare Ecken")
	corners = [Vector2(60, 50), Vector2(40, 340), Vector2(260, 360), Vector2(240, 70)]
	ok(BookImages.corners_problem(corners) != "", "falsche Reihenfolge erkannt")
	for size: Vector2i in [Vector2i(1728, 2304), Vector2i(1000, 1000), Vector2i(2000, 500)]:
		eq(BookImages.corners_problem(BookImages.suggest_corners(size)), "", "Vorschlag brauchbar %s" % size)
	var sketch: Image = Image.create(400, 400, false, Image.FORMAT_RGBA8)
	sketch.fill(Color(0.95, 0.9, 0.8))
	sketch.fill_rect(Rect2i(150, 150, 100, 100), Color.BLACK)
	var woodcut: Image = BookImages.illustration(sketch, BookImages.suggest_crop(sketch.get_size()), true)
	eq(woodcut.get_size(), Vector2i(880, 620), "Seitenformat")
	ok(woodcut.get_pixel(440, 310).a > 0.95 and woodcut.get_pixel(440, 310).r8 == 38, "Strich in Tinte")
	ok(woodcut.get_pixel(100, 310).a < 0.03, "Papier durchsichtig")


func test_probe_reads_other_formats() -> void:
	eq(BookImages.probe(_image().save_jpg_to_buffer()), {"type": "jpeg", "size": Vector2i(64, 90)}, "JPEG")
	eq(BookImages.probe(_image().save_webp_to_buffer(false)), {"type": "webp", "size": Vector2i(64, 90)}, "WebP verlustfrei")
	eq(BookImages.probe(_image().save_webp_to_buffer(true)), {"type": "webp", "size": Vector2i(64, 90)}, "WebP")


func test_own_cover_on_the_3d_book() -> void:
	store.import_book(_package())
	store.set_cover("fremd", _image(Vector2i(64, 90)))
	for path: String in [store.cover_path("fremd"), "", dir.path_join("fehlt.png")]:
		var book: Book3D = Book3D.new()
		tree.root.add_child(book)
		book.setup({"title": "Fremd", "emblem": "star", "cover_color": Color.DARK_RED, "cover_path": path})
		var own: bool = (book._cover.get_shader_parameter("albedo_tex") as Texture2D) is ImageTexture
		eq(own, path == store.cover_path("fremd"), "eigenes Cover nur mit gültiger Datei")
		book.queue_free()
		await tree.process_frame


func test_two_sources_and_broken_ones() -> void:
	var good: Array[String] = [dir.path_join("a"), dir.path_join("b")]
	for folder: String in good:
		DirAccess.make_dir_recursive_absolute(folder)
	DirAccess.copy_absolute(_package({}, "eins"), good[0].path_join("eins.abook"))
	DirAccess.copy_absolute(_package({"manifest.json": _manifest("eins").merged({"book_version": 4})}, "eins"), good[0].path_join("eins_neu.abook"))
	DirAccess.copy_absolute(_package({}, "zwei"), good[1].path_join("zwei.abook"))
	# Beschreibung in Ordnung, Inhalt bösartig: erscheint in der Liste, scheitert aber an der Paketprüfung.
	DirAccess.copy_absolute(_package({"cover.png": "kein Bild, nur Text, der lang genug ist"}, "drei"), good[1].path_join("drei.abook"))
	var junk: FileAccess = FileAccess.open(good[1].path_join("muell.abook"), FileAccess.WRITE)
	junk.store_string("Müll")
	junk.close()
	var sources: BookSources = BookSources.new(dir)
	for folder: String in [good[0], dir.path_join("gibt_es_nicht"), good[1]]:
		eq(sources.add(FolderSource.new(folder)), "", "eingetragen")
	ok(sources.add(FolderSource.new(good[0])) != "", "nicht doppelt")
	sources = BookSources.new(dir)
	eq(sources.sources.size(), 3, "gespeichert")
	var ids: Array = []
	var errors: Array[bool] = []
	for source: BookSource in sources.sources:
		var entries: Array[Dictionary] = await source.list()
		errors.append(source.error != "")
		for entry: Dictionary in entries:
			ids.append("%s/%d" % [entry["id"], entry["version"]])
			var result: Dictionary = store.import_bytes(await source.fetch(entry["id"]))
			eq(result["status"] == BookStore.Import.OK, entry["id"] != "drei", "Import %s: %s" % [entry["id"], result["message"]])
	ids.sort()
	eq(ids, ["drei/1", "eins/4", "zwei/1"], "Bücher beider Quellen, neueste Fassung")
	eq(errors, [false, true, false] as Array[bool], "nur die fehlende Quelle meldet einen Fehler")
	eq((await sources.sources[0].fetch("../zwei")).size(), 0, "unbekannte id")
	eq(sources.remove(sources.sources[1]), "", "entfernt")
	eq(BookSources.new(dir).sources.size(), 2, "bleibt entfernt")


func test_source_list_survives_damage_and_unknown_kinds() -> void:
	BookStore.write_file(dir.path_join("quellen.json"), "{\"sources\": [{\"type\": \"spaeter\", \"url\": \"x\"}, 7, {\"type\": 3}]}".to_utf8_buffer())
	var sources: BookSources = BookSources.new(dir)
	eq(sources.sources.size(), 0, "Unbekanntes wird übergangen")
	sources.add(FolderSource.new(dir))
	ok(FileAccess.get_file_as_string(dir.path_join("quellen.json")).contains("spaeter"), "aber behalten")
	BookStore.write_file(dir.path_join("quellen.json"), "{kaputt".to_utf8_buffer())
	eq(BookSources.new(dir).sources.size(), 0, "kaputte Liste stört nicht")
	ok(FileAccess.file_exists(dir.path_join("quellen.json.defekt")), "und bleibt als Kopie liegen")
