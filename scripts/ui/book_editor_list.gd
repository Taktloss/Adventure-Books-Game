class_name BookEditorList
extends HBoxContainer
## Bücherliste: anlegen, bearbeiten, kopieren, löschen, weitergeben, einlesen.

const Widgets: GDScript = preload("res://scripts/ui/book_editor_widgets.gd")

## id -> {edit, copy, export, remove}: Knöpfe der Zeile.
var rows: Dictionary = {}
## Vorlage -> Knopf.
var templates: Dictionary = {}
var import_button: Button
var sources_button: Button
var done_button: Button

var _editor: BookEditor
var _books: VBoxContainer


func _init(editor: BookEditor) -> void:
	_editor = editor
	add_theme_constant_override("separation", 26)
	var left: VBoxContainer = Widgets.column(12)
	left.add_child(Widgets.text("Buchwerkstatt", 46, UiStyle.GOLD, PageStyle.TITLE_BOLD))
	_books = Widgets.column(12)
	left.add_child(Widgets.scroll(_books))
	add_child(left)
	var right: VBoxContainer = Widgets.column(10)
	right.custom_minimum_size.x = 430
	right.size_flags_horizontal = Control.SIZE_FILL
	right.add_child(Widgets.heading("Neues Buch"))
	for template: String in BookStore.TEMPLATES:
		var button: Button = Widgets.button(BookStore.TEMPLATES[template][0], _create.bind(template))
		templates[template] = button
		right.add_child(button)
		var hint: Label = Widgets.text(BookStore.TEMPLATES[template][1], 20, Color(UiStyle.CREAM, 0.85), PageStyle.SMALL)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		right.add_child(hint)
	right.add_child(Widgets.heading("Buch einlesen"))
	import_button = Widgets.button("Datei öffnen (.abook)", func() -> void:
		await _editor.import_file()
		_refresh())
	right.add_child(import_button)
	sources_button = Widgets.button("Neue Bücher holen", _editor.show_sources)
	right.add_child(sources_button)
	var gap: Control = Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(gap)
	done_button = Widgets.button("Fertig", _editor.close, 28)
	right.add_child(done_button)
	add_child(right)
	_refresh()


func back() -> void:
	_editor.close()


func _refresh() -> void:
	if is_queued_for_deletion():
		return
	Widgets.clear(_books)
	rows.clear()
	var books: Array[Dictionary] = _editor.store.list()
	if books.is_empty():
		_books.add_child(Widgets.text("Hier stehen deine eigenen Bücher. Fang rechts mit einer Vorlage an oder lies ein Buch ein, das dir jemand geschickt hat.", 28))
	for book: Dictionary in books:
		_books.add_child(_make_row(book))


func _make_row(book: Dictionary) -> Control:
	var id: String = book["id"]
	var card: PanelContainer = Widgets.card()
	var cover: TextureRect = TextureRect.new()
	cover.custom_minimum_size = Vector2(82, 115)
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cover.texture = BookEditorCover.thumbnail(_editor.store, id)
	var words: VBoxContainer = Widgets.column(4)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(Widgets.text(book["title"], 30, UiStyle.GOLD, PageStyle.TITLE_BOLD))
	if book["subtitle"] != "":
		words.add_child(Widgets.text(book["subtitle"], 23))
	if book["error"] != "":
		words.add_child(Widgets.text("Noch nicht spielbar: " + book["error"], 21, Widgets.BAD))
	var parts: Dictionary = {
		"edit": Widgets.button("Bearbeiten", _editor.edit_book.bind(id)),
		"export": Widgets.button("Weitergeben", _export.bind(id)),
		"copy": Widgets.button("Kopie", _copy.bind(id)),
		"remove": Widgets.button("Löschen", _remove.bind(id, book["title"])),
	}
	rows[id] = parts
	var buttons: GridContainer = GridContainer.new()
	buttons.columns = 2
	buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for button: Button in parts.values():
		button.custom_minimum_size.x = 160
		buttons.add_child(button)
	card.add_child(Widgets.row([cover, words, buttons], 18))
	return card


func _create(template: String) -> void:
	var id: String = _editor.store.create(template)
	if id == "":
		_editor.toast("Das Buch konnte nicht angelegt werden.")
		return
	_editor.books_changed.emit()
	_editor.edit_book(id)


func _copy(id: String) -> void:
	if _editor.store.duplicate_book(id) == "":
		_editor.toast("Das Buch konnte nicht kopiert werden.")
		return
	_editor.books_changed.emit()
	_refresh()


func _remove(id: String, title: String) -> void:
	if await _editor.ask("„%s“ endgültig löschen? Das lässt sich nicht rückgängig machen." % title, ["Löschen", "Behalten"]) != 0:
		return
	if _editor.store.remove(id):
		_editor.books_changed.emit()
	else:
		_editor.toast("Das Buch konnte nicht gelöscht werden.")
	_refresh()


func _export(id: String) -> void:
	var data: Dictionary = _editor.store.load_book(id)
	var problem: String = Abook.check_book(data, _editor.store.pictures(id)) if not data.is_empty() else "Das Buch lässt sich nicht lesen."
	if problem != "":
		_editor.ask("So lässt sich das Buch noch nicht weitergeben.\n%s" % problem, ["Verstanden"])
		return
	var path: String = await _editor.pick.call(FileDialog.FILE_MODE_SAVE_FILE, BookEditor.BOOK_FILTERS, id + "." + Abook.EXTENSION)
	if path == "":
		return
	if path.get_extension().to_lower() != Abook.EXTENSION:
		path += "." + Abook.EXTENSION
		if FileAccess.file_exists(path) and await _editor.ask("„%s“ gibt es schon. Überschreiben?" % path.get_file(), ["Überschreiben", "Abbrechen"]) != 0:
			return
	problem = _editor.store.export_book(id, path)
	_editor.toast(problem if problem != "" else "Gespeichert als %s. Diese Datei kannst du verschicken." % path.get_file())
