class_name Speaker
extends Node
## Liest vor: mit den Aufnahmen einer Erzählstimme, wo es für alles welche gibt, sonst mit der Sprachausgabe des Systems.
## Eine Stimmdatei (*.stimme) enthält viele kurze OGG-Aufnahmen: Länge des Verzeichnisses (4 Byte), Verzeichnis als JSON
## {Narration.key(Stück): [Anfang, Länge]}, dann die Aufnahmen.

const VOICE_DIR: String = "res://assets/stimme"
const SYSTEM: String = "system"
const MENU: String = "menue"
const BUS: String = "Stimme"
## Pause zwischen zwei Stücken in Sekunden.
const GAP: float = 0.28

var enabled: bool = false
## Ordner in VOICE_DIR oder SYSTEM.
var voice: String = SYSTEM
## 1.0 = normales Sprechtempo.
var rate: float = 1.0:
	set(value):
		rate = value
		_apply_rate()
var volume: float = 1.0:
	set(value):
		volume = value
		_player.volume_db = linear_to_db(maxf(volume, 0.001))
## Zuletzt vorgelesen (auch für Tests).
var last_text: String = ""
var last_recorded: bool = false

var _player: AudioStreamPlayer = AudioStreamPlayer.new()
var _pitch: AudioEffectPitchShift = AudioEffectPitchShift.new()
var _queue: Array[AudioStream] = []
var _wait: float = 0.0
## Zuletzt benutzte Stimmdateien: Pfad -> {data, index}.
var _packs: Dictionary = {}


func _ready() -> void:
	var bus: int = AudioServer.get_bus_index(BUS)
	if bus < 0:
		bus = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(bus, BUS)
	while AudioServer.get_bus_effect_count(bus) > 0:
		AudioServer.remove_bus_effect(bus, 0)
	_pitch.fft_size = AudioEffectPitchShift.FFT_SIZE_2048
	AudioServer.add_bus_effect(bus, _pitch)
	_player.bus = BUS
	add_child(_player)
	_player.finished.connect(func() -> void: _wait = GAP / rate)
	_apply_rate()


func _process(delta: float) -> void:
	if _queue.is_empty() or _player.playing:
		return
	_wait -= delta
	if _wait <= 0.0:
		_player.stream = _queue.pop_front()
		_player.play()


static func has_system_voice() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH) and _system_voice() != ""


## Unterbricht, was gerade gelesen wird. parts: derselbe Inhalt in Stücken aus Narration, pack: ihre Stimmdatei.
## false = keine Aufnahme, und dieses System hat keine Stimme.
func speak(text: String, parts: Array[String] = [], pack: String = MENU) -> bool:
	stop()
	last_text = text.strip_edges()
	var clips: Array[AudioStream] = _clips(parts, pack)
	last_recorded = not clips.is_empty()
	if last_recorded:
		_queue = clips
		_wait = 0.0
		return true
	if not has_system_voice():
		return false
	if last_text != "":
		DisplayServer.tts_speak(last_text, _system_voice(), roundi(volume * 100.0), 1.0, rate)
	return true


## Nur, wenn jemand das Vorlesen eingeschaltet hat.
func announce(text: String, parts: Array[String] = [], pack: String = MENU) -> void:
	if enabled:
		speak(text, parts, pack)


func stop() -> void:
	_queue.clear()
	_player.stop()
	if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		DisplayServer.tts_stop()


func is_speaking() -> bool:
	return _player.playing or not _queue.is_empty() \
		or (DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH) and DisplayServer.tts_is_speaking())


## Stimmdatei eines Buches oder der Menüs. Die der Comics liegen bei ihren Bildern.
static func pack_path(voice_name: String, pack: String) -> String:
	var comic: String = "%s/%s/stimme/%s.stimme" % [Story.COMIC_DIR, pack, voice_name]
	return comic if FileAccess.file_exists(comic) else "%s/%s/%s.stimme" % [VOICE_DIR, voice_name, pack]


## Verzeichnis und Inhalt; leer, wenn die Datei fehlt oder beschädigt ist.
static func read_pack(path: String) -> Dictionary:
	var data: PackedByteArray = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	if data.size() < 4 or data.decode_u32(0) > data.size() - 4:
		return {}
	var start: int = 4 + data.decode_u32(0)
	var index: Variant = JSON.parse_string(data.slice(4, start).get_string_from_utf8())
	return {"index": index, "data": data.slice(start)} if index is Dictionary else {}


## Aufnahmen aller Stücke; leer, sobald eine fehlt: Zwei Stimmen durcheinander wären schlimmer als eine schlechte.
func _clips(parts: Array[String], pack: String) -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	if voice == SYSTEM or parts.is_empty():
		return out
	var path: String = pack_path(voice, pack)
	if not _packs.has(path):
		if _packs.size() >= 3:
			_packs.erase(_packs.keys()[0])
		_packs[path] = read_pack(path)
	if _packs[path].is_empty():
		return out
	for part: String in parts:
		var place: Variant = _packs[path]["index"].get(Narration.key(part))
		if not place is Array:
			return []
		out.append(AudioStreamOggVorbis.load_from_buffer(_packs[path]["data"].slice(int(place[0]), int(place[0] + place[1]))))
		if out[-1] == null:
			return []
	return out


## Schneller lesen, ohne dass die Stimme piepst: Der Bus schiebt die Tonhöhe zurück.
func _apply_rate() -> void:
	_player.pitch_scale = rate
	_pitch.pitch_scale = 1.0 / rate
	var bus: int = AudioServer.get_bus_index(BUS)
	if bus >= 0:
		AudioServer.set_bus_effect_enabled(bus, 0, not is_equal_approx(rate, 1.0))


static func _system_voice() -> String:
	var german: PackedStringArray = DisplayServer.tts_get_voices_for_language("de")
	if not german.is_empty():
		return german[0]
	var any: Array[Dictionary] = DisplayServer.tts_get_voices()
	return "" if any.is_empty() else str(any[0]["id"])


## Ganze Seite am Stück: Ergebnis einer Probe, Text, Notizen, Veränderungen und nummerierte Entscheidungen.
static func page_text(game: GameState) -> String:
	var parts: PackedStringArray = []
	if game.pending.is_empty():
		parts.append(game.page()["title"] + ".")
		parts.append(game.page_text())
		for note: String in game.page_notes():
			parts.append("Am Rand steht: " + note)
		if not game.changes.is_empty():
			parts.append("Verändert: %s." % ", ".join(game.changes).replace("−", "minus ").replace("+", "plus ").replace("LP", "Lebenspunkte"))
	else:
		parts.append(result_text(game.pending))
	var options: Array[Dictionary] = game.options()
	if options[0]["kind"] == "restart":
		parts.append("Ende.")
	for index: int in options.size():
		var line: String = "%d: %s." % [index + 1, options[index]["text"].trim_suffix(".")]
		var note: String = option_note(game, options[index])
		parts.append(line + (" %s." % note if note != "" else ""))
	return "\n".join(parts)


static func result_text(pending: Dictionary) -> String:
	return "Probe auf %s: %s gegen Schwierigkeitsgrad %d. %s" % [GameState.attribute_name(pending["attribute"]),
		RightPage.result_line(pending), pending["dc"], "Geglückt!" if pending["success"] else "Misslungen!"] + (" " + pending["note"] if pending["note"] != "" else "")


## Zusatz unter einer Entscheidung: Probe und Grund einer Sperre.
static func option_note(game: GameState, option: Dictionary) -> String:
	var parts: PackedStringArray = []
	var check: Dictionary = option["check"]
	if not check.is_empty():
		parts.append("Probe auf %s %s gegen Schwierigkeitsgrad %d" % [GameState.attribute_name(check["attribute"]),
			GameState.signed(int(game.attributes.get(check["attribute"], 0))), check["dc"]])
	if option["reason"] != "":
		parts.append("Gesperrt: " + option["reason"])
	return ", ".join(parts)
