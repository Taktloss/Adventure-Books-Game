class_name BookEditorSources
extends VBoxContainer
## Quellen, aus denen sich Bücher holen lassen. Kennt nur die Schnittstelle BookSource.

const Widgets: GDScript = preload("res://scripts/ui/book_editor_widgets.gd")

var add_button: Button
var back_button: Button
## Je Quelle {source, remove: Button, books: {id: Button}, error}.
var entries: Array[Dictionary] = []

var _editor: BookEditor
var _list: VBoxContainer = Widgets.column(16)
var _round: int = 0


func _init(editor: BookEditor) -> void:
	_editor = editor
	add_theme_constant_override("separation", 12)
	add_child(Widgets.text("Quellen", 46, UiStyle.GOLD, PageStyle.TITLE_BOLD))
	add_child(Widgets.text("Eine Quelle ist ein Ordner mit .abook-Dateien, zum Beispiel ein gemeinsamer Ordner mit Freunden."))
	add_child(Widgets.scroll(_list))
	back_button = Widgets.button("Zurück zu den Büchern", _editor.show_books)
	add_button = Widgets.button("Ordner hinzufügen", _add)
	for button: Button in [back_button, add_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(Widgets.row([back_button, add_button], 14))
	refresh()


func back() -> void:
	_editor.show_books()


func refresh() -> void:
	_round += 1
	var current: int = _round
	Widgets.clear(_list)
	entries.clear()
	if _editor.sources.sources.is_empty():
		_list.add_child(Widgets.text("Noch keine Quelle eingetragen.", 28))
	for source: BookSource in _editor.sources.sources.duplicate():
		var card: PanelContainer = Widgets.card()
		var column: VBoxContainer = Widgets.column(8)
		card.add_child(column)
		_list.add_child(card)
		var remove: Button = Widgets.button("Entfernen", _remove.bind(source))
		column.add_child(Widgets.row([Widgets.text(source.label(), 26, UiStyle.GOLD, PageStyle.STRONG), remove]))
		var entry: Dictionary = {"source": source, "remove": remove, "books": {}, "error": ""}
		entries.append(entry)
		_fill(entry, column, current)


## Jede Quelle lädt für sich, eine langsame oder kaputte hält die anderen nicht auf.
func _fill(entry: Dictionary, column: VBoxContainer, current: int) -> void:
	var source: BookSource = entry["source"]
	var books: Array[Dictionary] = await source.list()
	if current != _round or not is_instance_valid(column):
		return
	entry["error"] = source.error
	if source.error != "":
		column.add_child(Widgets.text(source.error, 23, Widgets.BAD))
	elif books.is_empty():
		column.add_child(Widgets.text("Hier liegen keine Bücher.", 23))
	for book: Dictionary in books:
		var words: String = book["title"] if book["subtitle"] == "" else "%s – %s" % [book["title"], book["subtitle"]]
		var fetch: Button = Widgets.button("Holen", _fetch.bind(source, book["id"]))
		entry["books"][book["id"]] = fetch
		column.add_child(Widgets.row([Widgets.text(words), _version(book["version"]), fetch]))


static func _version(number: int) -> Label:
	var out: Label = Widgets.text("Fassung %d" % number, 21)
	out.size_flags_horizontal = Control.SIZE_FILL
	out.custom_minimum_size.x = 120
	return out


func _fetch(source: BookSource, id: String) -> void:
	var bytes: PackedByteArray = await source.fetch(id)
	if bytes.is_empty():
		_editor.toast(source.error if source.error != "" else "Die Quelle hat nichts geliefert.")
		return
	await _editor.settle_import(_editor.store.import_bytes(bytes))


func _add() -> void:
	var path: String = await _editor.pick.call(FileDialog.FILE_MODE_OPEN_DIR, [] as Array[String], "")
	if path == "":
		return
	var problem: String = _editor.sources.add(FolderSource.new(path))
	if problem != "":
		_editor.toast(problem)
	refresh()


func _remove(source: BookSource) -> void:
	if await _editor.ask("Quelle entfernen? Schon geholte Bücher bleiben dir erhalten.", ["Entfernen", "Behalten"]) == 0:
		var problem: String = _editor.sources.remove(source)
		if problem != "":
			_editor.toast(problem)
		refresh()
