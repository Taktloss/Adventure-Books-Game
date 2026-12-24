extends Node3D
## Attrappe der 3D-Welt mit den Signaturen aus dem Vertrag. Bücher liegen bei x = 100, 200, …;
## Buchseiten: x < 500 links, sonst rechts (je 500 breit), y 0..1000.

signal sfx(name: String)
@warning_ignore("unused_signal")
signal arrived

var delay: float = 0.06
var calls: Array[String] = []
var busy: bool = false
var overlaps: int = 0
var hovered: int = -1
var wide: bool = false
var book_open: bool = false
var die_visible: bool = false
var infos: Array[Dictionary] = []
var turns: Array[Dictionary] = []
var pages: Array[Texture2D] = []
var last_roll: int = 0
var _fast: bool = false
var keepsakes: Array[String] = []
var lit: Array[String] = []
var unrest: bool = false


func setup_books(new_infos: Array[Dictionary]) -> void:
	infos = new_infos


func book_at(screen_pos: Vector2) -> int:
	var index: int = roundi(screen_pos.x / 100.0) - 1
	return index if not book_open and screen_pos.y <= 800.0 and index >= 0 and index < infos.size() else -1


func set_hovered(index: int) -> void:
	hovered = index


func show_room(new_wide: bool, sudden: bool = false) -> void:
	wide = new_wide
	calls.append("room %s%s" % ["wide" if wide else "table", " sudden" if sudden else ""])


## Andenken liegen bei x = 100, 200, … unter y = 800.
func keepsake_at(screen_pos: Vector2) -> String:
	var index: int = roundi(screen_pos.x / 100.0) - 1
	return keepsakes[index] if screen_pos.y > 800.0 and index >= 0 and index < keepsakes.size() and not book_open else ""


func set_keepsakes(ids: Array[String], new_lit: Array[String]) -> void:
	keepsakes = ids.duplicate()
	lit = new_lit.duplicate()


func set_keepsake_hovered(_id: String) -> void:
	pass


func set_unrest(on: bool) -> void:
	unrest = on


func dim(change: Callable) -> void:
	calls.append("dim")
	await get_tree().process_frame
	change.call()


func shake_sealed(index: int) -> void:
	calls.append("shake %d" % index)
	sfx.emit("seal")


func unseal(index: int) -> void:
	infos[index]["sealed"] = false
	calls.append("unseal %d" % index)


func set_mood(mood: String) -> void:
	calls.append("mood " + mood)


func set_aftermath(index: int, kind: String) -> void:
	calls.append("aftermath %d %s" % [index, kind])


func open_book(index: int, left: Texture2D, right: Texture2D) -> void:
	pages = [left, right]
	await _animate("open %d" % index, "book_open")
	book_open = true


## Wie in der echten Szene: Laufendes wird im Zeitraffer beendet.
func close_book() -> void:
	_fast = true
	while busy:
		await get_tree().process_frame
	_fast = false
	await _animate("close", "book_close")
	book_open = false


func turn_page(left: Texture2D, right: Texture2D, forward: bool, sheets: int) -> void:
	turns.append({"forward": forward, "sheets": sheets, "old": pages, "new": [left, right]})
	await _animate("turn", "page_turn")
	pages = [left, right]


func page_at(screen_pos: Vector2) -> Dictionary:
	if not book_open or screen_pos.x < 0 or screen_pos.x >= 1000 or screen_pos.y < 0 or screen_pos.y >= 1000:
		return {}
	return {"side": int(screen_pos.x / 500.0), "uv": Vector2(fmod(screen_pos.x, 500.0) / 500.0, screen_pos.y / 1000.0)}


func roll_d20(result: int) -> void:
	last_roll = result
	die_visible = true
	await _animate("roll", "dice_roll")


func hide_die() -> void:
	die_visible = false


func _animate(what: String, sound: String) -> void:
	if busy:
		overlaps += 1
	busy = true
	calls.append(what)
	sfx.emit(sound)
	var end: int = Time.get_ticks_msec() + int(delay * 1000.0)
	while Time.get_ticks_msec() < end and not _fast:
		await get_tree().process_frame
	busy = false
