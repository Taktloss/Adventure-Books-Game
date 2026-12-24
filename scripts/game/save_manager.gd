class_name SaveManager
extends RefCounted
## Spielstände (<Basis>/saves/<id>.json) und das Gedächtnis der Bücher (<id>.gedaechtnis.json). Die Basis ist
## normalerweise user://; Tests und "--user-dir=" biegen sie um.

enum Status { NONE, OK, BROKEN }

## Ergebnis des letzten load_state()-Aufrufs.
var last_status: Status = Status.NONE

var _base: String


func _init(base_dir: String = "user://") -> void:
	_base = base_dir


func save_state(state: GameState) -> bool:
	return write_json(_path(state.story.id), state.to_dict())


## Frühere Durchgänge: {runs, last (Seite des letzten Endes), endings (alle erreichten)}.
func load_memory(story: Story) -> Dictionary:
	var path: String = _memory_path(story.id)
	if FileAccess.file_exists(path):
		var json: JSON = JSON.new()
		if json.parse(FileAccess.get_file_as_bytes(path).get_string_from_utf8()) == OK and _is_memory(json.data):
			return {"runs": int(json.data["runs"]), "last": json.data["last"], "endings": json.data["endings"]}
		set_aside(path)
	return {"runs": 0, "last": "", "endings": []}


func remember_ending(story: Story, page_id: String) -> bool:
	var memory: Dictionary = load_memory(story)
	memory["runs"] += 1
	memory["last"] = page_id
	if not memory["endings"].has(page_id):
		memory["endings"].append(page_id)
	return write_json(_memory_path(story.id), memory)


static func _is_memory(data: Variant) -> bool:
	return data is Dictionary and data.get("runs") is float and data["runs"] >= 0 and data["runs"] < 1e9 \
		and data.get("last") is String and data.get("endings") is Array \
		and data["endings"].all(func(entry: Variant) -> bool: return entry is String)


## Erst vollständig daneben schreiben, dann ersetzen: ein Abbruch zerstört nie den alten Stand.
func write_json(path: String, data: Dictionary) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var temporary: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	var written: bool = file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return written and DirAccess.rename_absolute(temporary, path) == OK


## Ein unbrauchbarer Stand (kaputt oder aus einer neueren Fassung) wird als .bak beiseitegelegt.
func load_state(story: Story) -> GameState:
	var path: String = _path(story.id)
	last_status = Status.NONE
	if not FileAccess.file_exists(path):
		return null
	var json: JSON = JSON.new()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var state: GameState = null
	if json.parse(bytes.get_string_from_utf8()) == OK and json.data is Dictionary:
		state = GameState.from_dict(story, json.data)
	last_status = Status.BROKEN if state == null else Status.OK
	if state == null:
		set_aside(path)
	return state


func set_aside(path: String) -> void:
	var backup: String = path + ".bak"
	var number: int = 2
	while FileAccess.file_exists(backup):
		backup = "%s.bak%d" % [path, number]
		number += 1
	DirAccess.rename_absolute(path, backup)


## Seite des Spielstands, ohne ihn zu prüfen oder anzufassen; "" = keiner.
func peek_page(story: Story) -> String:
	var data: Variant = read_json(_path(story.id))
	return data["page"] if data is Dictionary and data.get("page") is String else ""


## Inhalt der Datei; null, wenn sie fehlt, "" bei kaputtem Inhalt.
static func read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_bytes(path).get_string_from_utf8()) != OK or json.data == null:
		return ""
	return json.data


func erase(story_id: String) -> void:
	if FileAccess.file_exists(_path(story_id)):
		DirAccess.remove_absolute(_path(story_id))


## Zeitpunkt des letzten Speicherns; 0 = kein Stand.
func saved_at(story: Story) -> int:
	return FileAccess.get_modified_time(_path(story.id)) if FileAccess.file_exists(_path(story.id)) else 0


func _memory_path(story_id: String) -> String:
	return _base.path_join("saves").path_join(story_id + ".gedaechtnis.json")


func _path(story_id: String) -> String:
	return _base.path_join("saves").path_join(story_id + ".json")
