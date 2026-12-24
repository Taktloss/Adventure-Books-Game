class_name BookEditorCover
extends HBoxContainer
## Cover aus einem Bild: vier Ecken des Buches setzen, Vorschau ansehen, entzerrt übernehmen.

const Widgets: GDScript = preload("res://scripts/ui/book_editor_widgets.gd")
const PREVIEW: Vector2i = Vector2i(352, 495)

var canvas: BookEditorCanvas = BookEditorCanvas.new()
var preview: TextureRect = TextureRect.new()
var accept_button: Button
var turn_button: Button
var cancel_button: Button

var _editor: BookEditor
var _draft: BookDraft
var _image: Image
var _hint: Label
var _stale: bool = true
var _wait: float = 0.0


func _init(editor: BookEditor, draft: BookDraft, image: Image) -> void:
	_editor = editor
	_draft = draft
	_image = image
	add_theme_constant_override("separation", 24)
	add_child(canvas)
	var side: VBoxContainer = Widgets.column(12)
	side.custom_minimum_size.x = PREVIEW.x + 30
	side.size_flags_horizontal = Control.SIZE_FILL
	side.add_child(Widgets.heading("Cover zuschneiden"))
	_hint = Widgets.text("", 21)
	_hint.custom_minimum_size.y = 84
	side.add_child(_hint)
	preview.custom_minimum_size = PREVIEW
	preview.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	side.add_child(preview)
	turn_button = Widgets.button("Bild drehen", _turn)
	accept_button = Widgets.button("Übernehmen", _accept)
	cancel_button = Widgets.button("Abbrechen", back)
	for button: Button in [turn_button, cancel_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(Widgets.row([turn_button, cancel_button]))
	side.add_child(accept_button)
	add_child(side)
	canvas.edited.connect(func() -> void: _stale = true)
	_show_image()


func back() -> void:
	_editor.edit_book(_draft.id)


## Kleines Coverbild für Listen: das eigene, sonst das des Emblems.
static func thumbnail(store: BookStore, id: String) -> Texture2D:
	if store.has_cover(id):
		var decoded: Dictionary = BookImages.decode(FileAccess.get_file_as_bytes(store.cover_path(id)),
			Abook.MAX_COVER_SIDE, Abook.MAX_COVER_SIDE * Abook.MAX_COVER_SIDE, true)
		if decoded["error"] == "":
			var image: Image = decoded["image"]
			image.resize(280, 394, Image.INTERPOLATE_LANCZOS)
			return ImageTexture.create_from_image(image)
	var emblem: Variant = store.load_book(id).get("emblem", "star")
	if not emblem is String or not BookEditorBook.EMBLEMS.any(func(entry: Array) -> bool: return entry[0] == emblem):
		emblem = "star"
	return load("res://assets/textures/cover_%s_albedo.jpg" % emblem)


func _show_image() -> void:
	canvas.corners = BookImages.suggest_corners(_image.get_size())
	canvas.show_image(_image)
	_stale = true


func _turn() -> void:
	_image.rotate_90(CLOCKWISE)
	_show_image()


## Beim Ziehen höchstens etwa sieben Vorschaubilder je Sekunde.
func _process(delta: float) -> void:
	_wait -= delta
	if not _stale or _wait > 0.0:
		return
	_stale = false
	_wait = 0.15
	var problem: String = BookImages.corners_problem(canvas.corners)
	accept_button.disabled = problem != ""
	_hint.text = problem if problem != "" else "Zieh die vier Ringe genau auf die Ecken des Buchdeckels. Der Buchrücken gehört nicht dazu."
	_hint.add_theme_color_override("font_color", Widgets.BAD if problem != "" else UiStyle.CREAM)
	if problem == "":
		preview.texture = ImageTexture.create_from_image(BookImages.warp(_image, canvas.corners, PREVIEW))


func _accept() -> void:
	if BookImages.corners_problem(canvas.corners) != "":
		return
	var cover: Image = BookImages.warp(_image, canvas.corners, BookImages.COVER_SIZE)
	var problem: String = _editor.store.set_cover(_draft.id, cover)
	if problem == "":
		_draft.data["cover_color"] = "#" + BookImages.edge_color(cover).to_html(false)
		problem = _editor.store.save_book(_draft.id, _draft.data)
	if problem != "":
		_editor.toast(problem)
		return
	_editor.books_changed.emit()
	_editor.toast("Das neue Cover ist gespeichert.")
	back()
