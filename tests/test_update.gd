extends "res://tests/test_case.gd"
## Update: Was GitHub antwortet, was im ZIP liegen darf und der Austausch der Dateien samt Rückweg.

var dir: String


func before() -> void:
	dir = fresh_dir("update")


func after() -> void:
	wipe(dir)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _release(changes: Dictionary = {}, asset_changes: Dictionary = {}) -> Dictionary:
	var asset: Dictionary = {"name": "AdventureBooks-linux.zip", "size": 1000.0, "digest": "sha256:" + "a".repeat(64),
		"browser_download_url": Updater.DOWNLOADS + "v1.4/AdventureBooks-linux.zip"}
	asset.merge(asset_changes, true)
	var out: Dictionary = {"tag_name": "v1.4", "draft": false, "prerelease": false, "body": "Neu:\r\n\n- **Nebel:** dichter\r\n- Mehr\n\nEnde", "assets": [asset]}
	out.merge(changes, true)
	return out


func test_versions() -> void:
	for pair: Array in [["1.4", "1.3"], ["v1.10", "1.9"], ["2.0", "1.99"], ["1.3.1", "1.3"]]:
		ok(Updater.is_newer(pair[0], pair[1]), "%s nach %s" % pair)
		ok(not Updater.is_newer(pair[1], pair[0]), "%s nicht nach %s" % [pair[1], pair[0]])
	ok(not Updater.is_newer("1.3", "v1.3.0"), "gleich")
	ok(Updater.is_newer(Updater.current_version(), "1.2"), "das Projekt trägt eine Nummer nach 1.2")


func test_release() -> void:
	var offer: Dictionary = Updater.read_release(_release(), "Linux", "1.3")
	eq(offer.get("version"), "1.4", "Version")
	eq(offer.get("size"), 1000, "Größe")
	eq(offer.get("news"), ["Nebel: dichter", "Mehr"] as Array[String], "Neuigkeiten ohne Sternchen")
	eq(Updater.read_release(_release(), "Linux", "1.4"), {}, "schon aktuell")
	eq(Updater.read_release(_release(), "Windows", "1.3"), {}, "kein Paket für dieses System")
	for raw: Variant in [null, [], "x", {}, _release({"draft": true}), _release({"prerelease": true}), _release({"tag_name": "nightly"}),
			_release({"assets": [7]}), _release({}, {"digest": null}), _release({}, {"digest": "md5:1"}), _release({}, {"size": 0.0}),
			_release({}, {"browser_download_url": "https://example.org/AdventureBooks-linux.zip"})]:
		eq(Updater.read_release(raw, "Linux", "1.3"), {}, "abgelehnt: %s" % str(raw).left(60))


func test_unpack_stays_inside() -> void:
	for entry: String in ["AdventureBooks/spiel.txt", "../boese.txt", "AdventureBooks/../../boese.txt", "/boese.txt", "Anderes/x.txt"]:
		var package: String = dir.path_join("p.zip")
		var zip: ZIPPacker = ZIPPacker.new()
		zip.open(package)
		zip.start_file(entry)
		zip.write_file("Inhalt".to_utf8_buffer())
		zip.close_file()
		zip.close()
		var updater: Updater = Updater.new()
		var trouble: String = updater.unpack(package, dir.path_join("a/b"))
		updater.free()
		eq(trouble == "", entry == "AdventureBooks/spiel.txt", entry)
		ok(not FileAccess.file_exists(dir.path_join("boese.txt")) and not FileAccess.file_exists(dir.path_join("a/boese.txt")), "nichts daneben")
	eq(FileAccess.get_file_as_string(dir.path_join("a/b/AdventureBooks/spiel.txt")), "Inhalt", "entpackt")


func test_target() -> void:
	eq(UpdateInstaller.target_of("/spiele/AB/aktualisierung/neu/AdventureBooks/AdventureBooks.exe"), "/spiele/AB", "Austauschordner")
	eq(UpdateInstaller.target_of("/spiele/AdventureBooks/AdventureBooks.exe"), "", "am richtigen Platz")
	ok(not UpdateInstaller.wanted(), "nicht im Test")
	ok(not Updater.is_packaged(), "im Test bleibt das Netz in Ruhe")


func test_install() -> void:
	var from: String = UpdateInstaller.staging(dir).path_join(UpdateInstaller.ROOT)
	for file: String in ["AdventureBooks.pck", "lizenzen/A.txt", "NEU.txt"]:
		_write(from.path_join(file), "neu " + file)
	_write(dir.path_join("AdventureBooks.pck"), "alt")
	_write(dir.path_join("lizenzen/A.txt"), "alt")
	_write(dir.path_join("eigenes.txt"), "meins")
	eq(UpdateInstaller.new().install(from, dir), "", "klappt")
	for file: String in ["AdventureBooks.pck", "lizenzen/A.txt", "NEU.txt"]:
		eq(FileAccess.get_file_as_string(dir.path_join(file)), "neu " + file, file)
	ok(UpdateInstaller.clean(dir), "aufgeräumt")
	eq(UpdateInstaller.files_in(dir).size(), 4, "keine Reste")
	eq(FileAccess.get_file_as_string(dir.path_join("eigenes.txt")), "meins", "Fremdes bleibt")


## Eine Datei lässt sich nicht ersetzen (hier steht ein Ordner im Weg): Alles bleibt beim Alten.
func test_install_rolls_back() -> void:
	var from: String = UpdateInstaller.staging(dir).path_join(UpdateInstaller.ROOT)
	for file: String in ["a.txt", "b.txt"]:
		_write(from.path_join(file), "neu")
	_write(dir.path_join("a.txt"), "alt")
	_write(dir.path_join("b.txt/im_weg.txt"), "alt")
	var installer: UpdateInstaller = UpdateInstaller.new()
	installer.patience_ms = 0
	ok(installer.install(from, dir) != "", "gemeldet")
	eq(FileAccess.get_file_as_string(dir.path_join("a.txt")), "alt", "zurückgeholt")
	ok(not FileAccess.file_exists(dir.path_join("a.txt.neu")) and not FileAccess.file_exists(dir.path_join("b.txt.neu")), "keine halben Dateien")
	eq(installer.install(dir.path_join("leer"), dir) == "", false, "leeres Paket")
