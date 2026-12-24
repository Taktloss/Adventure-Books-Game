class_name Abook
extends RefCounted
## Paketformat .abook: ein ZIP mit manifest.json, book.json, cover.png (freiwillig) und bilder/*.png.
## Fremde Pakete gelten als nicht vertrauenswürdig. read() prüft erst das Inhaltsverzeichnis (Namen, Anzahl, Größen),
## packt dann im Speicher aus und prüft jede Datei; auf die Platte schreibt es nichts.

const EXTENSION: String = "abook"
## Fassung des Paketformats, nicht des Buches.
const FORMAT_VERSION: int = 1
const MANIFEST: String = "manifest.json"
const BOOK: String = "book.json"
const COVER: String = "cover.png"
const PICTURE_DIR: String = "bilder"
const PICTURE_PATTERN: String = "^bilder/[a-z0-9_-]{1,60}\\.png$"

const MAX_PACKAGE_BYTES: int = 100 * 1024 * 1024
const MAX_TOTAL_BYTES: int = 160 * 1024 * 1024
const MAX_FILES: int = 200
const MAX_JSON_BYTES: int = 2 * 1024 * 1024
const MAX_IMAGE_BYTES: int = 16 * 1024 * 1024
const MAX_COVER_SIDE: int = 4096
const MAX_PICTURE_SIDE: int = 2048

const MAX_PAGES: int = 500
const MAX_CHOICES: int = 9
const MAX_TEXT: int = 5000
const MAX_WORD: int = 200
const MAX_LIST: int = 100
const MAX_DEPTH: int = 8


## {error, data (book.json), files (Name -> PackedByteArray, ohne manifest.json und book.json)}.
static func read(path: String) -> Dictionary:
	var listing: Dictionary = _list(path)
	if listing["error"] != "":
		return _failed(listing["error"])
	var files: Dictionary = _unpack(path, listing["sizes"], listing["sizes"].keys())
	if files.is_empty():
		return _failed("Das Paket ist beschädigt.")
	var manifest: Dictionary = _read_manifest(files[MANIFEST])
	if manifest["error"] != "":
		return _failed(manifest["error"])
	var data: Variant = parse(files[BOOK])
	if not data is Dictionary:
		return _failed("Der Text des Buches (book.json) ist beschädigt.")
	files.erase(MANIFEST)
	files.erase(BOOK)
	for name: String in files:
		var side: int = MAX_COVER_SIDE if name == COVER else MAX_PICTURE_SIDE
		var decoded: Dictionary = BookImages.decode(files[name], side, side * side, true)
		if decoded["error"] != "":
			return _failed("%s: %s" % [name, decoded["error"]])
	var problem: String = check_book(data, files.keys())
	if problem == "" and data["id"] != manifest["id"]:
		problem = "Beschreibung und Buch im Paket passen nicht zusammen."
	return _failed(problem) if problem != "" else {"error": "", "data": data, "files": files}


## Nur die Beschreibung: {error, id, title, subtitle, version}. Für Listen; der Inhalt ist damit noch nicht geprüft.
static func peek(path: String) -> Dictionary:
	var listing: Dictionary = _list(path)
	if listing["error"] != "":
		return listing
	var files: Dictionary = _unpack(path, listing["sizes"], [MANIFEST])
	return _read_manifest(files[MANIFEST]) if not files.is_empty() else {"error": "Das Paket ist beschädigt."}


## Schreibt ein Paket aus book.json-Daten und den Bildern des Buchordners. Liefert "" oder den Grund.
static func write(path: String, book: Dictionary, folder: String) -> String:
	var data: Dictionary = normalized(book)
	var names: Array[String] = pictures_of(data)
	if FileAccess.file_exists(folder.path_join(COVER)):
		names.append(COVER)
	for name: String in names:
		if not FileAccess.file_exists(folder.path_join(name)):
			return "Das Bild „%s“ fehlt im Ordner des Buches." % name
	var problem: String = check_book(data, names)
	if problem != "":
		return problem
	var manifest: Dictionary = {"format": EXTENSION, "version": FORMAT_VERSION, "id": data["id"], "title": data["title"],
		"subtitle": data.get("subtitle", ""), "book_version": data.get("version", 1)}
	var files: Dictionary = {MANIFEST: to_text(manifest).to_utf8_buffer(), BOOK: to_text(data).to_utf8_buffer()}
	for name: String in names:
		files[name] = FileAccess.get_file_as_bytes(folder.path_join(name))
	var temporary: String = path + ".tmp"
	var zip: ZIPPacker = ZIPPacker.new()
	if zip.open(temporary) != OK:
		return "Dort lässt sich keine Datei anlegen."
	var written: bool = true
	for name: String in files:
		written = written and zip.start_file(name) == OK and zip.write_file(files[name]) == OK and zip.close_file() == OK
	written = zip.close() == OK and written
	if not written or DirAccess.rename_absolute(temporary, path) != OK:
		DirAccess.remove_absolute(temporary)
		return "Das Paket konnte nicht geschrieben werden."
	return ""


## Eigene Bilder, die auf den Seiten vorkommen.
static func pictures_of(data: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var pages: Variant = data.get("pages")
	if pages is Dictionary:
		for page: Variant in pages.values():
			var name: Variant = page.get("illustration") if page is Dictionary else null
			if name is String and is_picture(name) and not out.has(name):
				out.append(name)
	return out


static func is_picture(name: String) -> bool:
	return RegEx.create_from_string(PICTURE_PATTERN).search(name) != null


## Lässt sich das Buch gefahrlos laden und spielen? names: Dateien, die es mitbringt. Liefert "" oder den Grund.
static func check_book(data: Dictionary, names: Array) -> String:
	var problem: String = _check_limits(data, 0)
	if problem != "":
		return problem
	for name: String in pictures_of(data):
		if not names.has(name):
			return "Das Bild „%s“ fehlt im Paket." % name
	var story: Story = Story.from_data(data)
	if story == null:
		return Story.last_error
	if story.id.length() > 60:
		return "Die Kennung des Buches (id) ist zu lang."
	if story.pages.is_empty():
		return "Das Buch hat keine Seiten."
	for page_id: String in story.pages:
		if story.page(page_id)["choices"].size() > MAX_CHOICES:
			return "Seite %s hat zu viele Entscheidungen (höchstens %d)." % [page_id, MAX_CHOICES]
	var errors: PackedStringArray = story.errors()
	return errors[0] if not errors.is_empty() else ""


static func parse(bytes: PackedByteArray) -> Variant:
	var json: JSON = JSON.new()
	return json.data if json.parse(bytes.get_string_from_utf8()) == OK else null


## Lesbares JSON in der Reihenfolge der Felder; ganze Zahlen ohne Nachkommastellen.
static func to_text(data: Dictionary) -> String:
	return JSON.stringify(_whole_numbers(data), "\t", false) + "\n"


## So, wie die Daten nach dem Speichern und Laden aussehen (Zahlen als float); nur damit prüft Story richtig.
static func normalized(data: Dictionary) -> Dictionary:
	return JSON.parse_string(to_text(data))


static func _whole_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		var out: Dictionary = {}
		for key: Variant in value:
			out[key] = _whole_numbers(value[key])
		return out
	if value is Array:
		return value.map(func(entry: Variant) -> Variant: return _whole_numbers(entry))
	if value is float and value == floorf(value) and absf(value) < 1e9:
		return int(value)
	return value


static func _read_manifest(bytes: PackedByteArray) -> Dictionary:
	var raw: Variant = parse(bytes)
	if not raw is Dictionary or not raw.get("format") is String or raw["format"] != EXTENSION \
			or not raw.get("version") is float or not raw.get("id") is String:
		return {"error": "Das Paket hat keine gültige Beschreibung (manifest.json)."}
	if raw["version"] > FORMAT_VERSION:
		return {"error": "Das Paket stammt aus einer neueren Fassung von Adventure Books."}
	return {"error": "", "id": raw["id"].left(60), "title": _line(raw.get("title"), raw["id"]), "subtitle": _line(raw.get("subtitle"), ""),
		"version": clampi(int(raw["book_version"]), 1, 99999) if raw.get("book_version") is float else 1}


## Eine kurze Zeile für Listen, ohne Umbrüche.
static func _line(value: Variant, fallback: String) -> String:
	return str(value if value is String and value != "" else fallback).replace("\n", " ").left(80)


## Grenzen für alles, was das Spiel sonst endlos beschäftigen könnte.
static func _check_limits(value: Variant, depth: int) -> String:
	if depth > MAX_DEPTH:
		return "Der Text des Buches ist zu tief verschachtelt."
	if value is String:
		if value.length() > MAX_TEXT:
			return "Ein Text ist zu lang (höchstens %d Zeichen): „%s …“" % [MAX_TEXT, value.left(40)]
		for word: String in value.replace("\n", " ").split(" ", false):
			if word.length() > MAX_WORD:
				return "Ein Wort ist zu lang: „%s …“" % word.left(40)
	elif value is float or value is int:
		if not is_finite(value) or absf(value) > 99999.0:
			return "Eine Zahl im Buch ist zu groß."
	elif value is Array or value is Dictionary:
		if value.size() > (MAX_LIST if value is Array else MAX_PAGES):
			return "Das Buch enthält eine zu lange Liste (höchstens %d Seiten)." % MAX_PAGES
		for entry: Variant in (value if value is Array else value.keys() + value.values()):
			var problem: String = _check_limits(entry, depth + 1)
			if problem != "":
				return problem
	return ""


#region ZIP

## Packt die genannten Dateien im Speicher aus; leer, wenn eine beschädigt ist.
static func _unpack(path: String, sizes: Dictionary, names: Array) -> Dictionary:
	var zip: ZIPReader = ZIPReader.new()
	if zip.open(path) != OK:
		return {}
	var out: Dictionary = {}
	for name: String in names:
		var bytes: PackedByteArray = zip.read_file(name)
		if bytes.size() != sizes[name]:
			out.clear()
			break
		out[name] = bytes
	zip.close()
	return out


## {error, sizes (Name -> ausgepackte Größe)}. ZIPReader legt vor dem Auspacken so viel Speicher an, wie im
## Verzeichnis steht; deshalb wird es vorher selbst gelesen.
static func _list(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": "Die Datei lässt sich nicht öffnen."}
	var broken: Dictionary = {"error": "Die Datei ist kein lesbares Buchpaket."}
	var length: int = file.get_length()
	if length > MAX_PACKAGE_BYTES:
		return {"error": "Das Paket ist zu groß (höchstens %d MB)." % (MAX_PACKAGE_BYTES >> 20)}
	if length < 22:
		return broken
	# Ohne ZIP-Kommentar steht das Ende genau hier. Mehrdeutige Pakete mit Anhang werden abgelehnt.
	file.seek(length - 22)
	var end: PackedByteArray = file.get_buffer(22)
	if end.decode_u32(0) != 0x06054b50 or end.decode_u16(20) != 0:
		return broken
	var count: int = end.decode_u16(10)
	var size: int = end.decode_u32(12)
	var offset: int = end.decode_u32(16)
	if count > MAX_FILES:
		return {"error": "Das Paket enthält zu viele Dateien."}
	if end.decode_u16(8) != count or size > 1024 * 1024 or offset + size != length - 22:
		return broken
	file.seek(offset)
	var table: PackedByteArray = file.get_buffer(size)
	var sizes: Dictionary = {}
	var total: int = 0
	var at: int = 0
	for _index: int in count:
		if at + 46 > size or table.decode_u32(at) != 0x02014b50:
			return broken
		var name_size: int = table.decode_u16(at + 28)
		var next: int = at + 46 + name_size + table.decode_u16(at + 30) + table.decode_u16(at + 32)
		if next > size:
			return broken
		var name: String = table.slice(at + 46, at + 46 + name_size).get_string_from_utf8()
		var bytes: int = table.decode_u32(at + 24)
		if name != PICTURE_DIR + "/" or bytes > 0:
			var problem: String = _check_entry(name, bytes, table.decode_u16(at + 8), table.decode_u16(at + 10))
			if problem == "" and sizes.has(name):
				problem = "„%s“ kommt im Paket doppelt vor." % name
			if problem != "":
				return {"error": problem}
			sizes[name] = bytes
			total += bytes
		at = next
	if total > MAX_TOTAL_BYTES:
		return {"error": "Der Inhalt des Pakets ist zu groß."}
	for name: String in [MANIFEST, BOOK]:
		if not sizes.has(name):
			return {"error": "Im Paket fehlt %s." % name}
	return {"error": "", "sizes": sizes}


static func _check_entry(name: String, bytes: int, flags: int, method: int) -> String:
	if not name in [MANIFEST, BOOK, COVER] and not is_picture(name):
		return "Das Paket enthält eine unerwartete Datei: „%s“" % name.left(80)
	if flags & 1 or not method in [0, 8]:
		return "„%s“ ist verschlüsselt oder ungewöhnlich gepackt." % name
	if bytes > (MAX_JSON_BYTES if name.ends_with(".json") else MAX_IMAGE_BYTES):
		return "„%s“ im Paket ist zu groß." % name
	return ""

#endregion


static func _failed(message: String) -> Dictionary:
	return {"error": message, "data": {}, "files": {}}
