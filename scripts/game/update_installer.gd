class_name UpdateInstaller
extends RefCounted
## Tauscht die Programmdateien aus. Das laufende Spiel kann sich nicht selbst überschreiben, deshalb arbeiten zwei zusammen:
## Updater legt die neue Fassung nach <Spielordner>/aktualisierung/neu und startet sie mit ARGUMENT. Sie kopiert sich
## hierher zurück, startet das Spiel am alten Platz und beendet sich; das räumt beim Start den Ordner weg.
## Erst liegen alle neuen Dateien fertig daneben (.neu), dann wird nur noch umbenannt. Geht etwas schief, kommt die alte Fassung zurück.

const FOLDER: String = "aktualisierung"
const ARGUMENT: String = "--einspielen"
const FAILED: String = "--update-fehlgeschlagen"
## Oberster Ordner in den ZIPs (tools/weitergabe/bauen.sh).
const ROOT: String = "AdventureBooks"
const FRESH: String = ".neu"
const OLD: String = ".alt"
const CHUNK: int = 4 * 1024 * 1024

## So lange auf das alte Spiel warten, das seine Dateien noch offen hält (Windows).
var patience_ms: int = 20000
var progress: float = 0.0


static func wanted() -> bool:
	return OS.has_feature("template") and OS.get_cmdline_user_args().has(ARGUMENT) and target_of(OS.get_executable_path()) != ""


## Spielordner, zu dem eine bereitgelegte Fassung gehört; "" = das Programm liegt gar nicht im Austauschordner.
static func target_of(program: String) -> String:
	var here: String = program.get_base_dir()
	var tail: String = "/".join([FOLDER, "neu", ROOT])
	return here.trim_suffix("/" + tail) if here.ends_with("/" + tail) else ""


static func staging(target: String) -> String:
	return target.path_join(FOLDER).path_join("neu")


## Läuft in einem eigenen Thread. Liefert "" oder was nicht ging.
func install(from: String, target: String) -> String:
	var files: Array[String] = files_in(from)
	if files.is_empty():
		return "Die neue Fassung ist leer."
	var total: int = 1
	for file: String in files:
		total += FileAccess.get_size(from.path_join(file))
	var done: int = 0
	for file: String in files:
		var place: String = target.path_join(file)
		DirAccess.make_dir_recursive_absolute(place.get_base_dir())
		var copied: int = _copy(from.path_join(file), place + FRESH, done, total)
		if copied < 0:
			_drop(target, files, FRESH)
			return "%s ließ sich nicht schreiben." % file
		done += copied
	var moved: Array[String] = []
	for file: String in files:
		if not _swap(target.path_join(file)):
			for back: String in moved:
				_restore(target.path_join(back))
			_drop(target, files, FRESH)
			return "%s ist noch in Benutzung." % file
		moved.append(file)
	_drop(target, files, OLD)
	progress = 1.0
	return ""


## Alle Dateien darunter, mit Pfad ab hier. Verweisen wird nicht gefolgt.
static func files_in(dir: String, inside: String = "") -> Array[String]:
	var out: Array[String] = []
	var access: DirAccess = DirAccess.open(dir.path_join(inside))
	if access == null:
		return out
	for file: String in access.get_files():
		if not access.is_link(file):
			out.append(inside.path_join(file))
	for sub: String in access.get_directories():
		if not access.is_link(sub):
			out.append_array(files_in(dir, inside.path_join(sub)))
	return out


## Räumt nach einem Update auf. false = etwas ist noch belegt, später noch einmal.
static func clean(target: String) -> bool:
	for file: String in DirAccess.get_files_at(target):
		if file in [ROOT + ".pck" + OLD, ROOT + ".exe" + OLD, ROOT + ".x86_64" + OLD]:
			DirAccess.remove_absolute(target.path_join(file))
	var folder: String = target.path_join(FOLDER)
	if not DirAccess.dir_exists_absolute(folder):
		return true
	_remove(folder)
	return not DirAccess.dir_exists_absolute(folder)


static func _remove(dir: String) -> void:
	var access: DirAccess = DirAccess.open(dir)
	if access == null:
		return
	access.include_hidden = true
	for file: String in access.get_files():
		access.remove(file)
	for sub: String in access.get_directories():
		if access.is_link(sub):
			access.remove(sub)
		else:
			_remove(dir.path_join(sub))
	DirAccess.remove_absolute(dir)


func _copy(from: String, to: String, done: int, total: int) -> int:
	var source: FileAccess = FileAccess.open(from, FileAccess.READ)
	var sink: FileAccess = FileAccess.open(to, FileAccess.WRITE)
	if source == null or sink == null:
		return -1
	var size: int = source.get_length()
	while source.get_position() < size:
		if not sink.store_buffer(source.get_buffer(mini(CHUNK, size - source.get_position()))):
			return -1
		progress = 0.98 * (done + source.get_position()) / total
	sink.close()
	if FileAccess.get_size(to) != size:
		return -1
	if OS.get_name() != "Windows":
		FileAccess.set_unix_permissions(to, FileAccess.get_unix_permissions(from))
	return size


func _swap(place: String) -> bool:
	var until: int = Time.get_ticks_msec() + patience_ms
	while FileAccess.file_exists(place):
		if FileAccess.file_exists(place + OLD):
			DirAccess.remove_absolute(place + OLD)
		if DirAccess.rename_absolute(place, place + OLD) == OK:
			break
		if Time.get_ticks_msec() > until:
			return false
		OS.delay_msec(250)
	if DirAccess.rename_absolute(place + FRESH, place) == OK:
		return true
	_restore(place)
	return false


static func _restore(place: String) -> void:
	if FileAccess.file_exists(place + OLD):
		if FileAccess.file_exists(place):
			DirAccess.remove_absolute(place)
		DirAccess.rename_absolute(place + OLD, place)


static func _drop(target: String, files: Array[String], ending: String) -> void:
	for file: String in files:
		if FileAccess.file_exists(target.path_join(file) + ending):
			DirAccess.remove_absolute(target.path_join(file) + ending)
