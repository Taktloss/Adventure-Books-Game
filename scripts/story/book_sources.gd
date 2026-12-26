class_name BookSources
extends RefCounted
## Gespeicherte Liste der Quellen in <Nutzerordner>/quellen.json.

const MAX_SOURCES: int = 50

var sources: Array[BookSource] = []

var _path: String
## Einträge, die diese Fassung nicht kennt; sie bleiben beim Speichern erhalten.
var _foreign: Array = []


func _init(user_dir: String = "user://") -> void:
	_path = user_dir.path_join("quellen.json")
	if not FileAccess.file_exists(_path):
		return
	var data: Variant = Abook.parse(FileAccess.get_file_as_bytes(_path))
	if not data is Dictionary or not data.get("sources") is Array:
		DirAccess.copy_absolute(_path, _path + ".defekt") # nichts still wegwerfen
		return
	for entry: Variant in data["sources"]:
		var source: BookSource = _make(entry)
		if source == null:
			_foreign.append(entry)
		elif sources.size() < MAX_SOURCES:
			sources.append(source)


## Einzige Stelle, die von den verschiedenen Arten von Quellen weiß.
static func _make(entry: Variant) -> BookSource:
	if entry is Dictionary and entry.get("type") is String and entry["type"] == FolderSource.TYPE and entry.get("path") is String:
		return FolderSource.new(entry["path"])
	if entry is Dictionary and entry.get("type") is String and entry["type"] == WebSource.TYPE and entry.get("address") is String \
			and not WebSource.locate(entry["address"]).is_empty():
		return WebSource.new(entry["address"])
	return null


## Liefert "" oder den Grund.
func add(source: BookSource) -> String:
	if sources.any(func(known: BookSource) -> bool: return known.to_data() == source.to_data()):
		return "Diese Quelle ist schon eingetragen."
	if sources.size() >= MAX_SOURCES:
		return "Mehr als %d Quellen sind nicht möglich." % MAX_SOURCES
	sources.append(source)
	return _save()


func remove(source: BookSource) -> String:
	sources.erase(source)
	return _save()


func _save() -> String:
	var entries: Array = sources.map(func(source: BookSource) -> Dictionary: return source.to_data())
	return BookStore.write_file(_path, Abook.to_text({"version": 1, "sources": entries + _foreign}).to_utf8_buffer())
