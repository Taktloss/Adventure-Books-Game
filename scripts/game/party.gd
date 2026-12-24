class_name Party
extends RefCounted
## Spieleabend (<Basis>/runde.json): Mehrere lesen am selben Bildschirm, stimmen über Entscheidungen ab und würfeln reihum.

const FILE: String = "runde.json"
const VERSION: int = 1
const MAX_PLAYERS: int = 6

var names: Array[String] = []
var enabled: bool = false
## Abgegebene Stimmen der offenen Seite: Nummer der Entscheidung je Person, in der Reihenfolge der Abstimmung.
var votes: Array[int] = []
## War die letzte Abstimmung unentschieden?
var was_tie: bool = false
## Entscheidet bei Gleichstand; in Tests ersetzbar.
var lot: Callable = func(options: Array) -> int: return options.pick_random()

var _first: int = 0
var _roller: int = -1
var _path: String
var _saves: SaveManager


func _init(base_dir: String, saves: SaveManager) -> void:
	_path = base_dir.path_join(FILE)
	_saves = saves
	var data: Variant = SaveManager.read_json(_path)
	if data == null:
		return
	if not data is Dictionary or data.get("version") != float(VERSION) or not data.get("enabled") is bool \
			or not data.get("names") is Array or not data["names"].all(func(entry: Variant) -> bool: return entry is String):
		saves.set_aside(_path)
		return
	setup(data["names"], data["enabled"])


func setup(new_names: Array, on: bool) -> void:
	names.clear()
	for raw: String in new_names:
		var clean: String = Hero.clean_name(raw)
		if clean != "" and names.size() < MAX_PLAYERS:
			names.append(clean)
	enabled = on
	votes.clear()
	_first = 0
	_roller = -1


func save() -> bool:
	return _saves.write_json(_path, {"version": VERSION, "names": names, "enabled": enabled})


func is_active() -> bool:
	return enabled and names.size() >= 2


## Wer als Nächstes abstimmt. Auf jeder Seite beginnt jemand anderes.
func voter() -> String:
	return names[(_first + votes.size()) % names.size()]


## Stimmt ab. Liefert die gewählte Entscheidung, sobald alle dran waren, sonst -1.
func vote(option: int) -> int:
	votes.append(option)
	if votes.size() < names.size():
		return -1
	var count: Dictionary = {}
	for entry: int in votes:
		count[entry] = count.get(entry, 0) + 1
	var most: int = count.values().max()
	var winners: Array = count.keys().filter(func(entry: int) -> bool: return count[entry] == most)
	was_tie = winners.size() > 1
	var out: int = lot.call(winners) if was_tie else winners[0]
	votes.clear()
	_first = (_first + 1) % names.size()
	return out


func take_back() -> void:
	votes.pop_back()


## "1: Mira, Ben · 3: Jo"
func tally() -> String:
	var by_option: Dictionary = {}
	for index: int in votes.size():
		by_option.get_or_add(votes[index], PackedStringArray()).append(names[(_first + index) % names.size()])
	var keys: Array = by_option.keys()
	keys.sort()
	return " · ".join(PackedStringArray(keys.map(func(option: int) -> String: return "%d: %s" % [option + 1, ", ".join(by_option[option])])))


## Wer jetzt würfelt; geht reihum.
func next_roller() -> String:
	_roller = (_roller + 1) % names.size()
	return names[_roller]
