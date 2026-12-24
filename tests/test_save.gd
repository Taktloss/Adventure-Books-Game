extends "res://tests/test_case.gd"

var dir: String
var story: Story
var saves: SaveManager


func before() -> void:
	dir = fresh_dir("save")
	story = Story.load_file("res://tests/fixtures/gut/testbuch.json")
	saves = SaveManager.new(dir)


func after() -> void:
	wipe(dir)


func test_roundtrip() -> void:
	eq(saves.load_state(story) == null, true, "anfangs leer")
	eq(saves.last_status, SaveManager.Status.NONE, "Status leer")
	var state: GameState = GameState.create(story)
	state.choose(0)
	ok(saves.save_state(state), "speichert")
	eq(FileAccess.file_exists(dir.path_join("saves/testbuch.json")), true, "Dateiname")
	eq(saves.load_state(story).to_dict(), state.to_dict(), "gleich")
	saves.erase("testbuch")
	eq(saves.load_state(story) == null, true, "gelöscht")


func test_broken_files() -> void:
	var path: String = dir.path_join("saves/testbuch.json")
	for content: String in ["", "{kaputt", "[]", "null", "{\"version\":1}", "\u0001\u0002"]:
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(content)
		file.close()
		eq(saves.load_state(story) == null, true, "abgelehnt: " + content)
		eq(saves.last_status, SaveManager.Status.BROKEN, "Status kaputt")


func test_unusable_saves_are_backed_up() -> void:
	var path: String = dir.path_join("saves/testbuch.json")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	for content: String in ["{\"version\": 99}", "{kaputt"]:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(content)
		file.close()
		eq(saves.load_state(story) == null, true, "abgelehnt")
		ok(saves.save_state(GameState.create(story)), "neuer Stand")
	eq(FileAccess.get_file_as_string(path + ".bak"), "{\"version\": 99}", "erste Sicherung")
	eq(FileAccess.get_file_as_string(path + ".bak2"), "{kaputt", "zweite Sicherung")
	eq(saves.load_state(story) != null, true, "neuer Stand lädt")


func test_memory_of_a_book() -> void:
	eq(saves.load_memory(story), {"runs": 0, "last": "", "endings": []}, "anfangs leer")
	ok(saves.remember_ending(story, "5"), "merkt sich")
	saves.remember_ending(story, "9")
	saves.remember_ending(story, "5")
	eq(saves.load_memory(story), {"runs": 3, "last": "5", "endings": ["5", "9"]}, "Durchgänge, letztes Ende, alle Enden")
	saves.erase("testbuch")
	eq(saves.load_memory(story)["runs"], 3, "der Spielstand ist etwas anderes")
	var path: String = dir.path_join("saves/testbuch.gedaechtnis.json")
	for content: String in ["{kaputt", "[]", "{\"runs\": \"x\"}", "{\"runs\": -1, \"last\": \"5\", \"endings\": []}", "{\"runs\": 1, \"last\": 5, \"endings\": []}"]:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(content)
		file.close()
		eq(saves.load_memory(story)["runs"], 0, "wie beim ersten Mal: " + content)
		eq(FileAccess.file_exists(path), false, "beiseitegelegt")
	ok(FileAccess.file_exists(path + ".bak"), "aufgehoben")
