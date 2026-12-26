class_name Updater
extends Node
## Fragt beim Start auf GitHub nach, ob es eine neuere Fassung gibt. Geladen wird erst, wenn jemand zustimmt.
## Angenommen wird nur ein ZIP aus dem eigenen Repo, dessen Prüfsumme zur Angabe von GitHub passt.
## Den Austausch der Dateien erledigt UpdateInstaller.

signal found
signal changed
## Die neue Fassung liegt bereit und läuft schon an: Das Spiel soll sich beenden.
signal handed_over

enum Step { IDLE, LOADING, CHECKING, UNPACKING, READY, FAILED }

const LATEST: String = "https://api.github.com/repos/Taktloss/Adventure-Books-Game/releases/latest"
const DOWNLOADS: String = "https://github.com/Taktloss/Adventure-Books-Game/releases/download/"
const PAGE: String = "https://github.com/Taktloss/Adventure-Books-Game/releases/latest"
const PACKAGE: String = "paket.zip"
const MAX_NEWS: int = 7

var step: Step = Step.IDLE
var problem: String = ""
## Der letzte Versuch scheiterte beim Austausch der Dateien.
var fell_through: bool = false
## {version, url, size, sha256, news}; {} = nichts Neues.
var offer: Dictionary = {}

var _request: HTTPRequest
var _thread: Thread
var _part: float = 0.0
var _cancelled: bool = false


func _exit_tree() -> void:
	_cancelled = true
	if _thread != null:
		_thread.wait_to_finish()


static func current_version() -> String:
	return ProjectSettings.get_setting("application/config/version", "0")


## Nur das fertige Spiel sucht; beim Start aus dem Projekt oder in Tests bleibt das Netz in Ruhe.
static func is_packaged() -> bool:
	return OS.has_feature("template") and asset_name(OS.get_name()) != ""


static func asset_name(system: String) -> String:
	return {"Windows": "AdventureBooks-windows.zip", "Linux": "AdventureBooks-linux.zip"}.get(system, "")


static func is_newer(version: String, than: String) -> bool:
	var a: PackedStringArray = version.trim_prefix("v").split(".")
	var b: PackedStringArray = than.trim_prefix("v").split(".")
	for index: int in maxi(a.size(), b.size()):
		var left: int = a[index].to_int() if index < a.size() else 0
		var right: int = b[index].to_int() if index < b.size() else 0
		if left != right:
			return left > right
	return false


## Antwort von GitHub -> Angebot; {} bei allem, was nicht genau passt.
static func read_release(raw: Variant, system: String, version: String) -> Dictionary:
	if not raw is Dictionary or not raw.get("tag_name") is String or not raw.get("assets") is Array:
		return {}
	var pattern: RegEx = RegEx.create_from_string("^v\\d+(\\.\\d+){1,2}$")
	if raw.get("draft") == true or raw.get("prerelease") == true or pattern.search(raw["tag_name"]) == null or not is_newer(raw["tag_name"], version):
		return {}
	for asset: Variant in raw["assets"]:
		if not asset is Dictionary or asset.get("name") != asset_name(system):
			continue
		var url: Variant = asset.get("browser_download_url")
		var digest: Variant = asset.get("digest")
		var size: Variant = asset.get("size")
		if not url is String or not url.begins_with(DOWNLOADS) or not digest is String or not digest.begins_with("sha256:") \
				or digest.length() != 71 or not (size is float or size is int) or size <= 0:
			return {}
		var text: Variant = raw.get("body")
		return {"version": (raw["tag_name"] as String).trim_prefix("v"), "url": url, "size": int(size), "sha256": digest.trim_prefix("sha256:").to_lower(),
			"news": news_from(text if text is String else "")}
	return {}


## Die Aufzählung aus dem Begleittext, ohne Auszeichnungen.
static func news_from(text: String) -> Array[String]:
	var out: Array[String] = []
	for line: String in text.split("\n"):
		if line.begins_with("- ") and out.size() < MAX_NEWS:
			out.append(line.trim_prefix("- ").replace("**", "").replace("`", "").strip_edges().left(160))
	return out


## Schweigt, wenn es kein Netz gibt oder nichts Neues.
func check() -> void:
	if _request != null or step != Step.IDLE:
		return
	_request = HTTPRequest.new()
	_request.timeout = 12.0
	_request.body_size_limit = 1024 * 1024
	add_child(_request)
	if _request.request(LATEST, ["Accept: application/vnd.github+json", "User-Agent: AdventureBooks"]) == OK:
		var answer: Array = await _request.request_completed
		if answer[0] == HTTPRequest.RESULT_SUCCESS and answer[1] == 200:
			offer = read_release(JSON.parse_string((answer[3] as PackedByteArray).get_string_from_utf8()), OS.get_name(), current_version())
	_drop_request()
	if not offer.is_empty():
		found.emit()


## Warum sich dieses Spiel nicht selbst austauschen kann; "" = es geht.
static func obstacle(program: String, size: int) -> String:
	var dir: String = program.get_base_dir()
	if program.get_file().get_basename() != UpdateInstaller.ROOT or not FileAccess.file_exists(dir.path_join(UpdateInstaller.ROOT + ".pck")):
		return "Das Spiel liegt nicht so, wie es aus dem ZIP kam."
	var folder: String = dir.path_join(UpdateInstaller.FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var trial: FileAccess = FileAccess.open(folder.path_join("probe"), FileAccess.WRITE)
	if trial == null:
		return "Der Spielordner ist schreibgeschützt."
	trial.close()
	DirAccess.remove_absolute(folder.path_join("probe"))
	# ZIP, entpackte Fassung und die Kopie daneben
	if DirAccess.open(dir).get_space_left() < size * 4:
		return "Auf dem Laufwerk ist zu wenig Platz (nötig sind %.1f GB)." % (size * 4 / 1e9)
	return ""


func download() -> void:
	if offer.is_empty() or step not in [Step.IDLE, Step.FAILED]:
		return
	var program: String = OS.get_executable_path()
	var hurdle: String = obstacle(program, offer["size"])
	if hurdle != "":
		_fail(hurdle)
		return
	_cancelled = false
	var target: String = program.get_base_dir()
	var package: String = target.path_join(UpdateInstaller.FOLDER).path_join(PACKAGE)
	_enter(Step.LOADING)
	_request = HTTPRequest.new()
	_request.use_threads = true
	_request.download_file = package
	_request.body_size_limit = offer["size"] + 1024
	add_child(_request)
	if _request.request(offer["url"], ["User-Agent: AdventureBooks"]) != OK:
		_drop_request()
		_fail("Der Download ließ sich nicht starten.")
		return
	var answer: Array = await _request.request_completed
	_drop_request()
	if _cancelled:
		return
	if answer[0] != HTTPRequest.RESULT_SUCCESS or answer[1] != 200:
		_fail("Die Verbindung ist abgebrochen.")
		return
	_enter(Step.CHECKING)
	if await _in_thread(_hash_of.bind(package)) != offer["sha256"]:
		_fail("Die Datei kam beschädigt an.")
		return
	_enter(Step.UNPACKING)
	var trouble: String = await _in_thread(unpack.bind(package, UpdateInstaller.staging(target)))
	if trouble != "":
		_fail(trouble)
		return
	var next: String = UpdateInstaller.staging(target).path_join(UpdateInstaller.ROOT).path_join(program.get_file())
	if not FileAccess.file_exists(next):
		_fail("Im Paket fehlt das Programm.")
		return
	DirAccess.remove_absolute(package)
	if OS.get_name() != "Windows":
		FileAccess.set_unix_permissions(next, FileAccess.get_unix_permissions(program))
	if OS.create_process(next, ["--", UpdateInstaller.ARGUMENT]) < 0:
		_fail("Die neue Fassung ließ sich nicht starten.")
		return
	_enter(Step.READY)
	handed_over.emit()


## Nur solange geladen wird; danach geht es schnell zu Ende.
func cancel() -> void:
	if step != Step.LOADING:
		return
	_cancelled = true
	_request.cancel_request()
	_request.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray())
	UpdateInstaller.clean(OS.get_executable_path().get_base_dir())
	_enter(Step.IDLE)


## 0 bis 1 für den laufenden Schritt.
func progress() -> float:
	if step == Step.LOADING and _request != null:
		return clampf(float(_request.get_downloaded_bytes()) / float(offer["size"]), 0.0, 1.0)
	return _part


## Entpackt nur Dateien unter ROOT/ und nichts, was aus dem Ordner hinausführt.
func unpack(package: String, to: String) -> String:
	var zip: ZIPReader = ZIPReader.new()
	if zip.open(package) != OK:
		return "Das Paket lässt sich nicht öffnen."
	var names: PackedStringArray = zip.get_files()
	for index: int in names.size():
		var entry: String = names[index]
		if entry.ends_with("/"):
			continue
		if not entry.begins_with(UpdateInstaller.ROOT + "/") or entry.contains("..") or entry.contains("\\") or entry.contains(":"):
			zip.close()
			return "Das Paket enthält etwas Unerwartetes."
		var place: String = to.path_join(entry)
		DirAccess.make_dir_recursive_absolute(place.get_base_dir())
		var file: FileAccess = FileAccess.open(place, FileAccess.WRITE)
		if file == null or not file.store_buffer(zip.read_file(entry)):
			zip.close()
			return "Das Entpacken ist fehlgeschlagen."
		file.close()
		_part = float(index + 1) / names.size()
	zip.close()
	return ""


func _hash_of(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var sum: HashingContext = HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	var size: int = file.get_length()
	while file.get_position() < size and not _cancelled:
		sum.update(file.get_buffer(mini(UpdateInstaller.CHUNK, size - file.get_position())))
		_part = float(file.get_position()) / size
	return sum.finish().hex_encode()


func _in_thread(work: Callable) -> Variant:
	_part = 0.0
	_thread = Thread.new()
	_thread.start(work)
	while _thread.is_alive():
		await get_tree().process_frame
	var out: Variant = _thread.wait_to_finish()
	_thread = null
	return out


func _drop_request() -> void:
	if _request != null:
		_request.queue_free()
		_request = null


func _enter(next: Step) -> void:
	step = next
	changed.emit()


func _fail(why: String) -> void:
	problem = why
	if is_packaged():
		UpdateInstaller.clean(OS.get_executable_path().get_base_dir())
	_enter(Step.FAILED)
