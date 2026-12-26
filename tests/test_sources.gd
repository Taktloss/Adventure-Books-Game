extends "res://tests/test_case.gd"
## Bücher aus dem Netz: Adressen, Bücherliste und Laden von einem kleinen Server auf diesem Rechner.

var dir: String
var server: TCPServer
var base: String
## Pfad -> Antwort; was fehlt, ist 404.
var files: Dictionary = {}
var _talks: Array[StreamPeerTCP] = []


func before() -> void:
	dir = fresh_dir("sources")
	server = TCPServer.new()
	server.listen(0, "127.0.0.1")
	base = "http://127.0.0.1:%d" % server.get_local_port()
	files.clear()
	tree.process_frame.connect(_serve)


func after() -> void:
	tree.process_frame.disconnect(_serve)
	server.stop()
	_talks.clear()
	wipe(dir)


func _serve() -> void:
	while server.is_connection_available():
		_talks.append(server.take_connection())
	for talk: StreamPeerTCP in _talks.duplicate():
		talk.poll()
		if talk.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_talks.erase(talk)
		elif talk.get_available_bytes() > 0:
			var path: String = talk.get_utf8_string(talk.get_available_bytes()).get_slice(" ", 1)
			var body: PackedByteArray = files.get(path, PackedByteArray())
			talk.put_data(("HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % ["200 OK" if files.has(path) else "404 Not Found", body.size()]).to_utf8_buffer())
			talk.put_data(body)


## Ein Buch als Paket im Ordner; liefert die Datei.
func _book(file: String) -> String:
	var store: BookStore = BookStore.new(dir.path_join("werkstatt"))
	var id: String = store.create("klassisch")
	DirAccess.make_dir_recursive_absolute(dir.path_join("regal"))
	eq(store.export_book(id, dir.path_join("regal").path_join(file)), "", "Paket geschrieben")
	return dir.path_join("regal").path_join(file)


func test_addresses() -> void:
	for raw: String in ["wer/buecher", "github.com/wer/buecher", " https://github.com/wer/buecher/ ", "https://github.com/wer/buecher.git"]:
		var place: Dictionary = WebSource.locate(WebSource.tidy(raw))
		eq(place.get("list"), "https://raw.githubusercontent.com/wer/buecher/HEAD/buecher.json", raw)
		eq(place.get("listing"), "https://api.github.com/repos/wer/buecher/contents/", raw)
	var deep: Dictionary = WebSource.locate(WebSource.tidy("https://github.com/wer/buecher/tree/main/horror/ab18"))
	eq(deep.get("base"), "https://raw.githubusercontent.com/wer/buecher/main/horror/ab18/", "Ordner im Repo")
	eq(deep.get("listing"), "https://api.github.com/repos/wer/buecher/contents/horror/ab18?ref=main", "Verzeichnis")
	eq(WebSource.locate(WebSource.tidy("beispiel.de/buecher")).get("list"), "https://beispiel.de/buecher/buecher.json", "Webseite")
	eq(WebSource.locate(WebSource.tidy("https://beispiel.de/a/liste.json")).get("base"), "https://beispiel.de/a/", "eigene Liste")
	eq(WebSource.locate(WebSource.tidy("https://beispiel.de/a/Buch%201.abook")).get("single"), "Buch 1.abook", "einzelnes Buch")
	for raw: String in ["", "quatsch", "file:///etc/passwd", "http://beispiel.de/a", "ftp://beispiel.de", "https://beispiel.de/../x", "https://github.com/wer",
			"https://github.com/wer/x/issues", "https://nutzer@beispiel.de/x", "https://beispiel.de/a b", "x".repeat(400)]:
		eq(WebSource.tidy(raw), "", "abgelehnt: " + raw.left(40))


func test_list_file() -> void:
	var books: Array[Dictionary] = WebSource.read_list({"format": WebSource.LIST_FORMAT, "books": [
		{"id": "a", "title": "Buch A", "version": 3.0, "file": "tief/a.abook"}, {"id": "a", "file": "doppelt.abook"}, 7, {"id": "ohne"},
		{"id": "b", "file": "../b.abook"}, {"id": "c", "file": "https://anderswo.de/c.abook"}, {"id": "d", "file": "/d.abook"}, {"id": "e", "file": "e.exe"}]})
	eq(books.size(), 1, "nur Brauchbares")
	eq(books[0]["title"] + str(books[0]["version"]), "Buch A3", "Angaben")
	for raw: Variant in [null, [], {}, {"format": "x", "books": []}, {"format": WebSource.LIST_FORMAT, "books": 3}]:
		eq(WebSource.read_list(raw).size(), 0, "leer: " + str(raw))


func test_fetch_from_the_net() -> void:
	var file: String = _book("mein buch.abook")
	eq(WebSource.write_list(FolderSource.new(dir.path_join("regal"))), "", "Bücherliste geschrieben")
	files["/x/buecher.json"] = FileAccess.get_file_as_bytes(dir.path_join("regal/buecher.json"))
	files["/x/mein%20buch.abook"] = FileAccess.get_file_as_bytes(file)
	var sources: BookSources = BookSources.new(dir)
	eq(sources.add(WebSource.new(base + "/x")), "", "eingetragen")
	eq(sources.add(WebSource.new(base + "/leer")), "", "zweite Quelle")
	ok(sources.add(WebSource.new(base + "/x")) != "", "nicht doppelt")
	var again: BookSources = BookSources.new(dir)
	eq(again.sources.size(), 2, "gemerkt")
	var books: Array[Dictionary] = await again.sources[0].list()
	eq(again.sources[0].error, "", "Liste da")
	eq(books.size(), 1, "ein Buch")
	var store: BookStore = BookStore.new(dir.path_join("anderer"))
	var result: Dictionary = store.import_bytes(await again.sources[0].fetch(books[0]["id"]))
	eq(result["status"], BookStore.Import.OK, "eingelesen")
	files["/x/mein%20buch.abook"] = "verändert".to_utf8_buffer()
	eq((await again.sources[0].fetch(books[0]["id"])).size(), 0, "falsche Prüfsumme")
	ok(again.sources[0].error.contains("beschädigt"), "sagt warum")
	eq((await again.sources[0].fetch("../fremd")).size(), 0, "unbekannte id")
	eq((await again.sources[1].list()).size(), 0, "leere Quelle")
	ok(again.sources[1].error.contains("Bücherliste"), "sagt, was fehlt")


func test_single_book_and_no_connection() -> void:
	files["/b.abook"] = FileAccess.get_file_as_bytes(_book("b.abook"))
	var source: WebSource = WebSource.new(base + "/b.abook")
	var books: Array[Dictionary] = await source.list()
	eq(books.size(), 1, "direkt verlinkt")
	ok(not (await source.fetch(books[0]["id"])).is_empty(), "geladen")
	server.stop()
	eq((await WebSource.new(base + "/x").list()).size(), 0, "Server weg")
	source = WebSource.new(base + "/x")
	await source.list()
	ok(source.error.contains("Verbindung"), "sagt es")


## Verzeichnis eines GitHub-Repos ohne Bücherliste.
func test_plain_repo_names() -> void:
	var books: Array[Dictionary] = WebSource._from_names(["das_letzte-licht.abook", "README.md", "..", "x\\y.abook"])
	eq(books.size(), 1, "nur Bücher")
	eq(books[0]["title"], "Das Letzte Licht", "lesbarer Name")
