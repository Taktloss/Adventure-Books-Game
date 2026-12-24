class_name BookStore
extends RefCounted
## Eigene und importierte Bücher: <Nutzerordner>/books/<id>/ mit book.json, cover.png und bilder/*.png.
## Ein Buch entsteht erst neben dem Ziel (".neu-<id>") und wird dann umbenannt, halbe Bücher gibt es also nie.

enum Import { OK, CONFLICT, FAILED }

const TEMPLATE_DIR: String = "res://templates"
## Name und Beschreibung der Vorlagen.
const TEMPLATES: Dictionary = {
	"klassisch": ["Klassisches Abenteuer", "Kleine Schatzsuche mit Proben und Gegenständen"],
	"tiefe": ["Grusel aus der Tiefe", "Eine Nacht an der Küste, mit Verstand"],
	"lebendig": ["Lebendiges Buch", "Zeigt alle besonderen Effekte zum Abschauen"],
	"leer": ["Leeres Gerüst", "Drei Seiten zum Selberfüllen"],
}
const _NEW: String = ".neu-"
const _OLD: String = ".alt-"
const _GONE: String = "Dieses Buch gibt es nicht mehr."

var dir: String

var _bundled: Array[String]


func _init(user_dir: String = "user://", bundled_dirs: Array[String] = ["res://stories"]) -> void:
	dir = user_dir.path_join("books")
	_bundled = bundled_dirs


func folder(id: String) -> String:
	return dir.path_join(id)


func book_path(id: String) -> String:
	return folder(id).path_join(Abook.BOOK)


## Alle eigenen Bücher nach Titel: {id, title, subtitle, error (leer = spielbar)}.
func list() -> Array[Dictionary]:
	DirAccess.make_dir_recursive_absolute(dir)
	_recover()
	var out: Array[Dictionary] = []
	for id: String in DirAccess.get_directories_at(dir):
		if not _valid_id(id) or not FileAccess.file_exists(book_path(id)):
			continue
		var data: Dictionary = load_book(id)
		var story: Story = Story.from_data(data, folder(id))
		var error: String = Story.last_error
		if story != null and not story.errors().is_empty():
			error = story.errors()[0]
		out.append({"id": id, "title": _text(data, "title", id), "subtitle": _text(data, "subtitle", ""), "error": error})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["title"]).naturalnocasecmp_to(b["title"]) < 0)
	return out


## Rohdaten aus book.json; leer, wenn es sie nicht gibt oder sie beschädigt sind.
func load_book(id: String) -> Dictionary:
	var data: Variant = Abook.parse(FileAccess.get_file_as_bytes(book_path(id))) if is_own(id) else null
	return data if data is Dictionary else {}


## Liefert "" oder den Grund.
func save_book(id: String, data: Dictionary) -> String:
	if not is_own(id):
		return _GONE
	data["id"] = id
	return write_file(book_path(id), Abook.to_text(data).to_utf8_buffer())


func is_own(id: String) -> bool:
	return _valid_id(id) and DirAccess.dir_exists_absolute(folder(id))


func is_bundled(id: String) -> bool:
	var library: StoryLibrary = StoryLibrary.new()
	library.load_dirs(_bundled)
	return library.stories.any(func(story: Story) -> bool: return story.id == id)


## Legt ein Buch aus einer Vorlage an; liefert seine id oder "".
func create(template: String) -> String:
	if not TEMPLATES.has(template):
		return ""
	var data: Variant = Abook.parse(FileAccess.get_file_as_bytes("%s/%s.json" % [TEMPLATE_DIR, template]))
	return _install(data, {}, free_id(data["title"])) if data is Dictionary else ""


func duplicate_book(id: String) -> String:
	var data: Dictionary = load_book(id)
	if data.is_empty():
		return ""
	data["title"] = _text(data, "title", id) + " (Kopie)"
	var files: Dictionary = {}
	for name: String in Abook.pictures_of(data) + [Abook.COVER]:
		if FileAccess.file_exists(folder(id).path_join(name)):
			files[name] = FileAccess.get_file_as_bytes(folder(id).path_join(name))
	return _install(data, files, free_id(id))


func remove(id: String) -> bool:
	if not is_own(id):
		return false
	# Erst umbenennen: Ein Abbruch mitten im Löschen hinterlässt kein halbes Buch.
	var trash: String = dir.path_join(_NEW + id)
	_wipe(trash)
	if DirAccess.rename_absolute(folder(id), trash) != OK:
		return false
	_wipe(trash)
	return true


## Jeder Export zählt die Fassung des Buches ("version") hoch. Liefert "" oder den Grund.
func export_book(id: String, path: String) -> String:
	var data: Dictionary = load_book(id)
	if data.is_empty():
		return "Das Buch lässt sich nicht lesen."
	data["version"] = int(data["version"]) + 1 if data.get("version") is float else 1
	var problem: String = Abook.write(path, data, folder(id))
	return problem if problem != "" else save_book(id, data)


## Prüft ein Paket und übernimmt es, wenn seine id frei ist.
## Ergebnis: {status, id, title, message, bundled, package}. Bei CONFLICT entscheidet die Oberfläche und ruft
## finish_import(result, replace) auf; bundled = das vorhandene Buch gehört zum Spiel und ist nicht ersetzbar.
func import_book(path: String) -> Dictionary:
	var package: Dictionary = Abook.read(path)
	var out: Dictionary = {"status": Import.FAILED, "id": "", "title": "", "message": package["error"], "bundled": false, "package": package}
	if package["error"] != "":
		return out
	out["id"] = package["data"]["id"]
	out["title"] = package["data"]["title"]
	out["bundled"] = is_bundled(out["id"])
	if out["bundled"] or _taken(out["id"]):
		out["status"] = Import.CONFLICT
		return out
	return _finish(out, out["id"])


## Dasselbe für ein Paket, das eine Quelle geliefert hat.
func import_bytes(bytes: PackedByteArray) -> Dictionary:
	var path: String = dir.path_join(".paket.abook")
	var failed: Dictionary = {"status": Import.FAILED, "id": "", "title": "", "message": "", "bundled": false}
	if bytes.is_empty() or bytes.size() > Abook.MAX_PACKAGE_BYTES:
		failed["message"] = "Die Quelle hat kein brauchbares Paket geliefert."
		return failed
	failed["message"] = write_file(path, bytes)
	if failed["message"] != "":
		return failed
	var out: Dictionary = import_book(path)
	DirAccess.remove_absolute(path)
	return out


func finish_import(result: Dictionary, replace: bool) -> Dictionary:
	if replace and result["bundled"]:
		result["status"] = Import.FAILED
		result["message"] = "Mitgelieferte Bücher lassen sich nicht ersetzen."
		return result
	return _finish(result, result["id"] if replace else free_id(result["id"]))


func _finish(result: Dictionary, id: String) -> Dictionary:
	var installed: String = _install(result["package"]["data"], result["package"]["files"], id)
	result["status"] = Import.OK if installed != "" else Import.FAILED
	result["message"] = "" if installed != "" else "Das Buch konnte nicht gespeichert werden."
	if installed != "":
		result["id"] = installed
	result.erase("package")
	return result


#region Bilder

func cover_path(id: String) -> String:
	return folder(id).path_join(Abook.COVER)


func has_cover(id: String) -> bool:
	return FileAccess.file_exists(cover_path(id))


func set_cover(id: String, cover: Image) -> String:
	return write_file(cover_path(id), cover.save_png_to_buffer()) if is_own(id) else _GONE


func remove_cover(id: String) -> void:
	if is_own(id) and has_cover(id):
		DirAccess.remove_absolute(cover_path(id))


## Legt ein Bild unter einem neuen Namen ab; liefert den Namen für "illustration" oder "".
func add_picture(id: String, picture: Image) -> String:
	if not is_own(id):
		return ""
	var number: int = 1
	while FileAccess.file_exists(folder(id).path_join("%s/bild_%d.png" % [Abook.PICTURE_DIR, number])):
		number += 1
	var name: String = "%s/bild_%d.png" % [Abook.PICTURE_DIR, number]
	return name if write_file(folder(id).path_join(name), picture.save_png_to_buffer()) == "" else ""


func pictures(id: String) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(folder(id).path_join(Abook.PICTURE_DIR)):
		return out
	for file: String in DirAccess.get_files_at(folder(id).path_join(Abook.PICTURE_DIR)):
		if Abook.is_picture(Abook.PICTURE_DIR.path_join(file)):
			out.append(Abook.PICTURE_DIR.path_join(file))
	return out


## Löscht Bilder, die auf keiner Seite mehr vorkommen.
func tidy_pictures(id: String, data: Dictionary) -> void:
	var used: Array[String] = Abook.pictures_of(data)
	for name: String in pictures(id):
		if not used.has(name):
			DirAccess.remove_absolute(folder(id).path_join(name))

#endregion


## Noch unbenutzte id aus einem Titel oder einer vorhandenen id.
func free_id(title: String) -> String:
	var base: String = title.to_lower()
	for pair: Array in [["ä", "ae"], ["ö", "oe"], ["ü", "ue"], ["ß", "ss"]]:
		base = base.replace(pair[0], pair[1])
	base = RegEx.create_from_string("[^a-z0-9]+").sub(base, "_", true).left(40).trim_prefix("_").trim_suffix("_")
	if base.is_empty():
		base = "buch"
	var out: String = base
	var number: int = 2
	while _taken(out) or is_bundled(out):
		out = "%s_%d" % [base, number]
		number += 1
	return out


func _taken(id: String) -> bool:
	return DirAccess.dir_exists_absolute(folder(id))


static func _valid_id(id: String) -> bool:
	return RegEx.create_from_string("^[A-Za-z0-9_-]{1,60}$").search(id) != null


## Schreibt alles in einen neuen Ordner und tauscht ihn dann gegen den alten.
func _install(data: Dictionary, files: Dictionary, id: String) -> String:
	if not _valid_id(id):
		return ""
	data["id"] = id
	var fresh: String = dir.path_join(_NEW + id)
	var old: String = dir.path_join(_OLD + id)
	_wipe(fresh)
	var written: bool = write_file(fresh.path_join(Abook.BOOK), Abook.to_text(data).to_utf8_buffer()) == ""
	for name: String in files:
		written = written and (name == Abook.COVER or Abook.is_picture(name)) \
			and write_file(fresh.path_join(name), files[name]) == ""
	var replaced: bool = _taken(id)
	if written and replaced:
		_wipe(old)
		written = DirAccess.rename_absolute(folder(id), old) == OK
	if written and DirAccess.rename_absolute(fresh, folder(id)) != OK:
		written = false
		if replaced:
			DirAccess.rename_absolute(old, folder(id))
	_wipe(old if written else fresh)
	return id if written else ""


## Räumt auf, falls das Spiel mitten im Tausch beendet wurde.
func _recover() -> void:
	var access: DirAccess = DirAccess.open(dir)
	if access == null:
		return
	access.include_hidden = true
	for name: String in access.get_directories():
		if name.begins_with(_OLD) and _valid_id(name.trim_prefix(_OLD)):
			if _taken(name.trim_prefix(_OLD)):
				_wipe(dir.path_join(name))
			else:
				DirAccess.rename_absolute(dir.path_join(name), folder(name.trim_prefix(_OLD)))
		elif name.begins_with(_NEW) and _valid_id(name.trim_prefix(_NEW)):
			_wipe(dir.path_join(name))


## Schreibt über eine Zwischendatei; liefert "" oder den Grund.
static func write_file(path: String, bytes: PackedByteArray) -> String:
	var failed: String = "Speichern nicht möglich (Platte voll oder schreibgeschützt?)."
	if bytes.is_empty() or DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return failed
	var file: FileAccess = FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return failed
	var written: bool = file.store_buffer(bytes)
	file.close()
	return "" if written and DirAccess.rename_absolute(path + ".tmp", path) == OK else failed


## Löscht einen Ordner samt Inhalt; Verknüpfungen werden entfernt, aber nie verfolgt.
static func _wipe(path: String) -> void:
	var access: DirAccess = DirAccess.open(path)
	if access == null:
		return
	access.include_hidden = true
	for file: String in access.get_files():
		access.remove(file)
	for sub: String in access.get_directories():
		if access.is_link(sub):
			access.remove(sub)
		else:
			_wipe(path.path_join(sub))
	DirAccess.remove_absolute(path)


static func _text(data: Dictionary, key: String, fallback: String) -> String:
	return data[key] if data.get(key) is String and data[key] != "" else fallback
