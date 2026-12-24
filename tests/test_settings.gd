extends "res://tests/test_case.gd"

var dir: String


func before() -> void:
	dir = fresh_dir("settings")


func after() -> void:
	wipe(dir)


func _write(text: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var file: FileAccess = FileAccess.open(dir.path_join(GameSettings.FILE), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_roundtrip() -> void:
	var settings: GameSettings = GameSettings.new(dir)
	eq(settings.value("ton/lautstaerke"), 0.8, "Vorgabe")
	ok(not settings.is_stored("ton/lautstaerke"), "noch nicht verstellt")
	settings.set_value("ton/lautstaerke", 0.25)
	settings.set_value("anzeige/fenster", "vollbild")
	settings.set_value("spiel/kamera", false)
	settings.set_value("anzeige/bildrate", 144)
	var again: GameSettings = GameSettings.new(dir)
	eq(again.value("ton/lautstaerke"), 0.25, "Regler")
	eq(again.value("anzeige/fenster"), "vollbild", "Auswahl")
	eq(again.value("spiel/kamera"), false, "Schalter")
	eq(again.value("anzeige/bildrate"), 144, "Zahl")
	ok(not again.is_stored("anzeige/vsync"), "Unberührtes bleibt Vorgabe")


func test_old_volume_file() -> void:
	_write("[ton]\n\nlautstaerke=0.35\n")
	eq(GameSettings.new(dir).value("ton/lautstaerke"), 0.35, "alte Lautstärke übernommen")


func test_nonsense_in_the_file() -> void:
	for text: String in ["kaputt [[[", "[ton]\nlautstaerke=\"laut\"\n[anzeige]\nfenster=7\nbildrate=61\n[spiel]\nkamera=\"ja\"\n"]:
		_write(text)
		var settings: GameSettings = GameSettings.new(dir)
		for key: String in GameSettings.SPECS:
			eq(settings.value(key), GameSettings.SPECS[key]["default"], key + " Vorgabe")
	_write("[ton]\nlautstaerke=9\n")
	eq(GameSettings.new(dir).value("ton/lautstaerke"), 1.0, "begrenzt")


func test_presets() -> void:
	var settings: GameSettings = GameSettings.new(dir)
	eq(settings.value(GameSettings.PRESET), "hoch", "Vorgaben entsprechen Hoch")
	for preset: String in GameSettings.PRESETS:
		eq(GameSettings.PRESETS[preset].size(), GameSettings.keys_of("grafik").size() - 1, preset + " setzt alles")
		settings.set_value(GameSettings.PRESET, preset)
		eq(settings.value(GameSettings.PRESET), preset, preset)
		eq(GameSettings.new(dir).value(GameSettings.PRESET), preset, preset + " gespeichert")
	settings.set_value("grafik/nebel", false)
	eq(settings.value_text(GameSettings.PRESET), "Eigene", "selbst gemischt")
	settings.step(GameSettings.PRESET, 1)
	eq(settings.value(GameSettings.PRESET), "niedrig", "von Eigene weiter")
