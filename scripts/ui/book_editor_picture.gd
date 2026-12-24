class_name BookEditorPicture
extends HBoxContainer
## Eigenes Bild für eine Seite: Ausschnitt im Seitenformat wählen, wahlweise als Holzschnitt.

const Widgets: GDScript = preload("res://scripts/ui/book_editor_widgets.gd")
const PREVIEW: Vector2i = Vector2i(440, 310)

var canvas: BookEditorCanvas = BookEditorCanvas.new()
var preview: TextureRect = TextureRect.new()
var woodcut: CheckBox
var accept_button: Button

var _editor: BookEditor
var _draft: BookDraft
var _page_id: String
var _image: Image
var _stale: bool = true
var _wait: float = 0.0


func _init(editor: BookEditor, draft: BookDraft, page_id: String, image: Image) -> void:
	_editor = editor
	_draft = draft
	_page_id = page_id
	_image = image
	add_theme_constant_override("separation", 24)
	add_child(canvas)
	var side: VBoxContainer = Widgets.column(12)
	side.custom_minimum_size.x = PREVIEW.x + 20
	side.size_flags_horizontal = Control.SIZE_FILL
	side.add_child(Widgets.heading("Bild für die Seite"))
	side.add_child(Widgets.text("Schieb den Rahmen auf den Ausschnitt. Größer und kleiner geht mit dem Mausrad oder den Knöpfen.", 21))
	var paper: PanelContainer = PanelContainer.new()
	paper.add_theme_stylebox_override("panel", UiStyle.box(Color(0.89, 0.81, 0.66), Color(UiStyle.GOLD, 0.5), 4))
	preview.custom_minimum_size = PREVIEW
	paper.add_child(preview)
	side.add_child(paper)
	woodcut = Widgets.check("Als Holzschnitt", true, func(_on: bool) -> void: _stale = true)
	side.add_child(woodcut)
	side.add_child(Widgets.row([
		Widgets.button("Ausschnitt kleiner", func() -> void: canvas.zoom(0.88)),
		Widgets.button("größer", func() -> void: canvas.zoom(1.0 / 0.88)),
		Widgets.button("Drehen", _turn)]))
	var gap: Control = Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(gap)
	accept_button = Widgets.button("Übernehmen", _accept)
	side.add_child(accept_button)
	side.add_child(Widgets.button("Abbrechen", back))
	add_child(side)
	canvas.edited.connect(func() -> void: _stale = true)
	_show_image()


func back() -> void:
	_editor.edit_book(_draft.id, _page_id)


func _show_image() -> void:
	canvas.crop = BookImages.suggest_crop(_image.get_size())
	canvas.show_image(_image)
	_stale = true


func _turn() -> void:
	_image.rotate_90(CLOCKWISE)
	_show_image()


func _process(delta: float) -> void:
	_wait -= delta
	if _stale and _wait <= 0.0:
		_stale = false
		_wait = 0.15
		preview.texture = ImageTexture.create_from_image(BookImages.illustration(_image, canvas.crop, woodcut.button_pressed, PREVIEW))


func _accept() -> void:
	var name: String = _editor.store.add_picture(_draft.id, BookImages.illustration(_image, canvas.crop, woodcut.button_pressed))
	var problem: String = "Das Bild konnte nicht gespeichert werden." if name == "" else ""
	if problem == "":
		_draft.pages()[_page_id]["illustration"] = name
		problem = _editor.store.save_book(_draft.id, _draft.data)
	if problem != "":
		_editor.toast(problem)
		return
	_editor.store.tidy_pictures(_draft.id, _draft.data)
	_editor.books_changed.emit()
	back()
