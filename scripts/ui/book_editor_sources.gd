class_name BookEditorSources
extends VBoxContainer
## Quellen, aus denen sich Bücher holen lassen. Kennt nur die Schnittstelle BookSource.

const Widgets: GDScript = preload("res://scripts/ui/book_editor_widgets.gd")

var add_button: Button
var address_line: LineEdit
var address_button: Button
var back_button: Button
## Je Quelle {source, remove: Button, books: {id: Button}, error}.
var entries: Array[Dictionary] = []

var _editor: BookEditor
var _list: VBoxContainer = Widgets.column(16)
var _round: int = 0


func _init(editor: BookEditor) -> void:
	_editor = editor
	add_theme_constant_override("separation", 12)
	add_child(Widgets.text("Neue Bücher", 46, UiStyle.GOLD, PageStyle.TITLE_BOLD))
	add_child(Widgets.text("Hol dir Bücher aus dem Netz oder aus einem Ordner. Du kannst beliebig viele Quellen eintragen, zum Beispiel GitHub-Repos mit .abook-Dateien."))
	address_line = Widgets.line("", WebSource.MAX_ADDRESS, func(_text: String) -> void: pass, "github.com/name/repo oder eine Webadresse")
	address_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	address_line.text_submitted.connect(func(_text: String) -> void: _add_address())
	address_button = Widgets.button("Quelle eintragen", _add_address)
	add_child(Widgets.row([address_line, address_button], 14))
	add_child(Widgets.scroll(_list))
	back_button = Widgets.button("Fertig" if _editor.only_sources else "Zurück zu den Büchern", back)
	add_button = Widgets.button("Ordner hinzufügen", _add)
	for button: Button in [back_button, add_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(Widgets.row([back_button, add_button], 14))
	refresh()


func back() -> void:
	if _editor.only_sources:
		_editor.close()
	else:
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
		var head: Array = [Widgets.text(source.label(), 26, UiStyle.GOLD, PageStyle.STRONG), remove]
		if source is FolderSource:
			head.insert(1, Widgets.button("Bücherliste schreiben", _write_list.bind(source)))
		column.add_child(Widgets.row(head))
		var waiting: Label = Widgets.text("Sieht nach …", 23)
		column.add_child(waiting)
		var entry: Dictionary = {"source": source, "remove": remove, "books": {}, "error": "", "waiting": waiting}
		entries.append(entry)
		_fill(entry, column, current)


## Jede Quelle lädt für sich, eine langsame oder kaputte hält die anderen nicht auf.
func _fill(entry: Dictionary, column: VBoxContainer, current: int) -> void:
	var source: BookSource = entry["source"]
	var books: Array[Dictionary] = await source.list()
	if current != _round or not is_instance_valid(column):
		return
	(entry["waiting"] as Label).queue_free()
	entry["error"] = source.error
	if source.error != "":
		column.add_child(Widgets.text(source.error, 23, Widgets.BAD))
	elif books.is_empty():
		column.add_child(Widgets.text("Hier liegen keine Bücher.", 23))
	for book: Dictionary in books:
		var words: String = book["title"] if book["subtitle"] == "" else "%s – %s" % [book["title"], book["subtitle"]]
		var fetch: Button = Widgets.button(_action(book), func() -> void: pass)
		fetch.pressed.connect(_fetch.bind(source, book["id"], fetch))
		entry["books"][book["id"]] = fetch
		column.add_child(Widgets.row([Widgets.text(words), _version(book["version"]), fetch]))


## Was der Knopf tut, hängt davon ab, ob das Buch schon im Regal steht.
func _action(book: Dictionary) -> String:
	if book["version"] == 0 or not _editor.store.is_own(book["id"]):
		return "Holen"
	return "Aktualisieren" if book["version"] > int(_editor.store.load_book(book["id"]).get("version", 1)) else "Noch einmal holen"


static func _version(number: int) -> Label:
	var out: Label = Widgets.text("Fassung %d" % number if number > 0 else "", 21)
	out.size_flags_horizontal = Control.SIZE_FILL
	out.custom_minimum_size.x = 120
	return out


func _fetch(source: BookSource, id: String, button: Button) -> void:
	var before: String = button.text
	button.text = "Lädt …"
	button.disabled = true
	var bytes: PackedByteArray = await source.fetch(id)
	if not is_instance_valid(button) or not button.is_inside_tree():
		return
	button.text = before
	button.disabled = false
	if bytes.is_empty():
		_editor.toast(source.error if source.error != "" else "Die Quelle hat nichts geliefert.")
		return
	if await _editor.settle_import(_editor.store.import_bytes(bytes)) and is_instance_valid(button):
		button.text = "Noch einmal holen"


func _add_address() -> void:
	var where: String = WebSource.tidy(address_line.text)
	var problem: String = _editor.sources.add(WebSource.new(where)) if where != "" else "Das ist keine Adresse, mit der ich etwas anfangen kann. Beispiel: github.com/name/repo"
	if problem != "":
		_editor.toast(problem)
		return
	address_line.text = ""
	refresh()


func _write_list(source: FolderSource) -> void:
	var problem: String = WebSource.write_list(source)
	_editor.toast(problem if problem != "" else "%s liegt im Ordner. Lade ihn hoch, zum Beispiel in ein GitHub-Repo." % WebSource.LIST_FILE)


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
