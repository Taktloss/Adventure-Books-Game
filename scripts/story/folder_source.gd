class_name FolderSource
extends BookSource
## Quelle: ein Ordner auf diesem Rechner mit .abook-Dateien.

const TYPE: String = "folder"
const MAX_BOOKS: int = 200

var path: String

## id -> Datei, aus dem letzten list(). Aus einer id wird nie ein Pfad gebaut.
var _files: Dictionary = {}


func _init(folder: String) -> void:
	path = folder


func label() -> String:
	return path


func to_data() -> Dictionary:
	return {"type": TYPE, "path": path}


## Liegt ein Buch mehrfach im Ordner, zählt die neueste Fassung. Unlesbare Pakete fehlen in der Liste.
func list() -> Array[Dictionary]:
	error = ""
	_files.clear()
	if not DirAccess.dir_exists_absolute(path):
		error = "Der Ordner ist nicht erreichbar."
		return []
	var found: Dictionary = {}
	for file: String in DirAccess.get_files_at(path):
		if file.get_extension().to_lower() != Abook.EXTENSION:
			continue
		var entry: Dictionary = Abook.peek(path.path_join(file))
		if entry["error"] != "" or (found.has(entry["id"]) and found[entry["id"]]["version"] >= entry["version"]):
			continue
		if found.size() >= MAX_BOOKS and not found.has(entry["id"]):
			break
		entry.erase("error")
		found[entry["id"]] = entry
		_files[entry["id"]] = path.path_join(file)
	var out: Array[Dictionary] = []
	out.assign(found.values())
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["title"]).naturalnocasecmp_to(b["title"]) < 0)
	return out


func fetch(id: String) -> PackedByteArray:
	error = ""
	var file: FileAccess = FileAccess.open(_files[id], FileAccess.READ) if _files.has(id) else null
	if file == null or file.get_length() > Abook.MAX_PACKAGE_BYTES:
		error = "Das Buch lässt sich nicht mehr aus der Quelle lesen."
		return PackedByteArray()
	return file.get_buffer(file.get_length())
