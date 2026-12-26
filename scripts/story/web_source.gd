class_name WebSource
extends BookSource
## Quelle im Netz: ein GitHub-Repo (auch ein Ordner darin), eine Webseite mit Bücherliste oder eine einzelne .abook-Datei.
## Zuerst zählt die Bücherliste LIST_FILE neben den Büchern. Fehlt sie in einem GitHub-Repo, stehen dort einfach die .abook-Dateien.
## Geladen wird nur vom selben Ort wie die Liste. Was ankommt, prüft wie immer BookStore.import_bytes().

const TYPE: String = "web"
const LIST_FILE: String = "buecher.json"
const LIST_FORMAT: String = "adventure-books-liste"
const MAX_BOOKS: int = 200
const MAX_LIST_BYTES: int = 1024 * 1024
const MAX_ADDRESS: int = 300
const HEADERS: PackedStringArray = ["User-Agent: AdventureBooks"]

var address: String

var _place: Dictionary = {}
## id -> {url, sha256}, aus dem letzten list(). Aus einer id wird nie eine Adresse gebaut.
var _files: Dictionary = {}


func _init(where: String) -> void:
	address = where
	_place = locate(where)


func label() -> String:
	return _place.get("label", address)


func to_data() -> Dictionary:
	return {"type": TYPE, "address": address}


## Eingabe -> einheitliche Adresse; "" = damit ist nichts anzufangen.
static func tidy(raw: String) -> String:
	var out: String = raw.strip_edges().trim_suffix("/")
	if RegEx.create_from_string("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$").search(out) != null:
		out = "github.com/" + out
	if not out.contains("://"):
		out = "https://" + out
	return "" if locate(out).is_empty() else out


## {label, base (mit / am Ende), list, listing (GitHub-Verzeichnis oder ""), single (Dateiname oder "")}; {} = unbrauchbar.
static func locate(where: String) -> Dictionary:
	if where.length() > MAX_ADDRESS or RegEx.create_from_string("^(https://[A-Za-z0-9.-]+\\.[A-Za-z]{2,}|http://127\\.0\\.0\\.1)(:\\d+)?(/[^\\s?#\\\\\"<>]*)?$").search(where) == null \
			or where.contains("/.."):
		return {}
	var short: String = where.get_slice("://", 1)
	var host: String = short.get_slice("/", 0).to_lower()
	if host in ["github.com", "www.github.com"]:
		var found: RegExMatch = RegEx.create_from_string("^[^/]+/([A-Za-z0-9-]+)/([A-Za-z0-9._-]+?)(?:\\.git)?(?:/tree/([^/]+)(?:/(.+?))?)?/?$").search(short)
		if found == null:
			return {}
		var repo: String = found.get_string(1) + "/" + found.get_string(2)
		var branch: String = found.get_string(3)
		var folder: String = found.get_string(4)
		var base: String = "https://raw.githubusercontent.com/%s/%s/" % [repo, branch if branch != "" else "HEAD"] + (folder + "/" if folder != "" else "")
		return {"label": "GitHub: " + repo + ("/" + folder.uri_decode() if folder != "" else ""), "base": base, "list": base + LIST_FILE,
			"listing": "https://api.github.com/repos/%s/contents/%s" % [repo, folder] + ("?ref=" + branch if branch != "" else ""), "single": ""}
	var last: String = short.get_file() if short.contains("/") else ""
	if last.get_extension().to_lower() == Abook.EXTENSION:
		return {"label": short.uri_decode(), "base": where.get_base_dir() + "/", "list": "", "listing": "", "single": last.uri_decode()}
	if last.get_extension().to_lower() == "json":
		return {"label": short.get_base_dir(), "base": where.get_base_dir() + "/", "list": where, "listing": "", "single": ""}
	return {"label": short, "base": where.trim_suffix("/") + "/", "list": where.trim_suffix("/") + "/" + LIST_FILE, "listing": "", "single": ""}


func list() -> Array[Dictionary]:
	error = ""
	_files.clear()
	if _place.is_empty():
		error = "Mit dieser Adresse lässt sich nichts anfangen."
		return []
	if _place["single"] != "":
		return _keep(_from_names([_place["single"]]))
	var answer: Dictionary = await _load(_place["list"], MAX_LIST_BYTES)
	if answer["code"] == 200:
		var books: Array[Dictionary] = read_list(Abook.parse(answer["body"]))
		if books.is_empty():
			error = "Die Bücherliste dort ist leer oder beschädigt."
		return _keep(books)
	if answer["code"] == 404 and _place["listing"] != "":
		answer = await _load(_place["listing"], MAX_LIST_BYTES)
		if answer["code"] == 200:
			var entries: Variant = Abook.parse(answer["body"])
			var names: Array = []
			for entry: Variant in (entries if entries is Array else []):
				if entry is Dictionary and entry.get("type") == "file" and entry.get("name") is String:
					names.append(entry["name"])
			return _keep(_from_names(names))
	error = _reason(answer["code"])
	return []


func fetch(id: String) -> PackedByteArray:
	error = ""
	if not _files.has(id):
		error = "Dieses Buch steht nicht mehr in der Quelle."
		return PackedByteArray()
	var answer: Dictionary = await _load(_files[id]["url"], Abook.MAX_PACKAGE_BYTES)
	if answer["code"] != 200:
		error = _reason(answer["code"])
		return PackedByteArray()
	var wanted: String = _files[id]["sha256"]
	if wanted != "" and _sum(answer["body"]) != wanted:
		error = "Das Buch kam beschädigt an. Versuch es noch einmal."
		return PackedByteArray()
	return answer["body"]


## Bücherliste -> Einträge mit file und sha256; Unbrauchbares fehlt.
static func read_list(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw is Dictionary or raw.get("format") != LIST_FORMAT or not raw.get("books") is Array:
		return out
	var seen: Dictionary = {}
	for entry: Variant in raw["books"]:
		if out.size() >= MAX_BOOKS:
			break
		if not entry is Dictionary or not entry.get("id") is String or entry["id"] == "" or seen.has(entry["id"].left(60)) \
				or not entry.get("file") is String or not is_plain_file(entry["file"]):
			continue
		var id: String = entry["id"].left(60)
		var sum: Variant = entry.get("sha256")
		seen[id] = true
		out.append({"id": id, "title": Abook._line(entry.get("title"), id), "subtitle": Abook._line(entry.get("subtitle"), ""),
			"version": clampi(int(entry["version"]), 1, 99999) if entry.get("version") is float else 1,
			"file": entry["file"], "sha256": (sum as String).to_lower() if sum is String else ""})
	return out


## Datei neben oder unter der Liste, nie woanders.
static func is_plain_file(path: String) -> bool:
	return path.length() < 200 and path.get_extension().to_lower() == Abook.EXTENSION and not path.begins_with("/") \
		and not path.contains("..") and not path.contains("\\") and not path.contains(":") and not path.contains("?") and not path.contains("#")


## Bücherliste für einen Ordner mit .abook-Dateien; ihn samt Liste hochladen ergibt eine Quelle. Liefert "" oder den Grund.
static func write_list(folder: FolderSource) -> String:
	var books: Array = []
	for book: Dictionary in folder.list():
		var file: String = folder._files[book["id"]]
		books.append({"id": book["id"], "title": book["title"], "subtitle": book["subtitle"], "version": book["version"],
			"file": file.get_file(), "sha256": FileAccess.get_sha256(file)})
	if books.is_empty():
		return folder.error if folder.error != "" else "In diesem Ordner liegen keine Bücher."
	return BookStore.write_file(folder.path.path_join(LIST_FILE), Abook.to_text({"format": LIST_FORMAT, "version": 1, "books": books}).to_utf8_buffer())


## Ohne Liste ist nur der Dateiname bekannt. version 0 = unbekannt.
static func _from_names(names: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for name: String in names:
		if is_plain_file(name) and out.size() < MAX_BOOKS:
			out.append({"id": name, "title": Abook._line(name.get_basename().replace("_", " ").replace("-", " ").capitalize(), name), "subtitle": "",
				"version": 0, "file": name, "sha256": ""})
	return out


func _keep(books: Array[Dictionary]) -> Array[Dictionary]:
	for book: Dictionary in books:
		var parts: Array = Array((book["file"] as String).split("/")).map(func(part: String) -> String: return part.uri_encode())
		_files[book["id"]] = {"url": _place["base"] + "/".join(parts), "sha256": book["sha256"]}
		book.erase("file")
		book.erase("sha256")
	books.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["title"]).naturalnocasecmp_to(b["title"]) < 0)
	return books


static func _reason(code: int) -> String:
	match code:
		0: return "Keine Verbindung zu dieser Quelle."
		403, 429: return "Die Quelle möchte gerade keine Anfragen mehr. Versuch es später noch einmal."
		404: return "Dort liegt keine Bücherliste. Ist die Adresse richtig und das Repo öffentlich?"
	return "Die Quelle antwortet mit Fehler %d." % code


static func _sum(bytes: PackedByteArray) -> String:
	var sum: HashingContext = HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	sum.update(bytes)
	return sum.finish().hex_encode()


## {code (0 = keine Verbindung), body}
static func _load(url: String, limit: int) -> Dictionary:
	var request: HTTPRequest = HTTPRequest.new()
	request.body_size_limit = limit
	request.use_threads = true
	request.timeout = 20.0 if limit <= MAX_LIST_BYTES else 600.0
	(Engine.get_main_loop() as SceneTree).root.add_child(request)
	var out: Dictionary = {"code": 0, "body": PackedByteArray()}
	if request.request(url, HEADERS) == OK:
		var answer: Array = await request.request_completed
		if answer[0] == HTTPRequest.RESULT_SUCCESS:
			out = {"code": answer[1], "body": answer[3]}
	request.queue_free()
	return out
