class_name BookEditor
extends CanvasLayer
## Buchwerkstatt: eigene Bücher anlegen, bearbeiten, weitergeben und einlesen.
## Einbau: new(), add_child(), setup(user_dir), open(). Danach kommen closed und play_requested.

signal closed
## Probespielen; story_path ist die gespeicherte book.json. Der Editor schließt sich vorher selbst (ohne closed).
signal play_requested(story_path: String)
## Dasselbe als zweiter Durchgang: Das Buch soll sich an das Ende ending_page erinnern (Memory {"runs": 1, "last": ending_page}).
signal play_again_requested(story_path: String, ending_page: String)
## Mindestens ein Buch ist neu, anders oder weg: Bücher neu laden, sobald der Editor zu ist.
signal books_changed

const Widgets: GDScript = preload("res://scripts/ui/book_editor_widgets.gd")
const IMAGE_FILTERS: Array[String] = ["*.png,*.jpg,*.jpeg,*.webp;Bilder"]
const BOOK_FILTERS: Array[String] = ["*.abook;Bücher für Adventure Books"]

var store: BookStore
var sources: BookSources
## Aktuelle Ansicht: BookEditorList, BookEditorSources, BookEditorBook, BookEditorCover, BookEditorPicture.
var view: Control
## Aus dem Hauptmenü gleich zu den Quellen: Zurück führt dann wieder dorthin.
var only_sources: bool = false

## In Tests ersetzbar: func(mode: FileDialog.FileMode, filters, file_name) -> String ("" = abgebrochen).
var pick: Callable = _pick_with_dialog

var _slot: MarginContainer = MarginContainer.new()
var _root: Control = Control.new()
var _toast: Label
var _dialog: Control
var _dialog_text: Label
var _dialog_buttons: HBoxContainer
var _toast_tween: Tween

signal _answered(index: int)
signal _picked(path: String)


func _init() -> void:
	layer = 7
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = Widgets.make_theme()
	add_child(_root)
	var back: ColorRect = ColorRect.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.color = Color(0, 0, 0, 0.55)
	_root.add_child(back)
	var frame: MarginContainer = MarginContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 28)
	_root.add_child(frame)
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(Color(UiStyle.WOOD, 0.98), Color(UiStyle.GOLD, 0.7), 22))
	frame.add_child(panel)
	panel.add_child(_slot)
	_build_dialog()
	_toast = UiStyle.label(PageStyle.STRONG, 26, UiStyle.CREAM)
	_toast.add_theme_stylebox_override("normal", UiStyle.box(Color(0.2, 0.11, 0.05, 0.98), UiStyle.GOLD, 14))
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_left = -450
	_toast.offset_right = 450
	_toast.offset_top = 40
	_toast.offset_bottom = 98
	_toast.hide()
	_root.add_child(_toast)
	hide()


func setup(user_dir: String = "user://", bundled_dirs: Array[String] = ["res://stories"]) -> void:
	store = BookStore.new(user_dir, bundled_dirs)
	sources = BookSources.new(user_dir)


func open() -> void:
	only_sources = false
	show()
	show_books()


func open_sources() -> void:
	only_sources = true
	show()
	show_sources()


## Speichert Offenes und schließt.
func close() -> void:
	if visible and _leave_view():
		_shut()
		closed.emit()


func _shut() -> void:
	_drop_view()
	hide()


## Ein Schritt zurück: Rückfrage, Unteransicht, Buch, Liste, Editor.
func back() -> void:
	if _dialog.visible:
		_answered.emit(-1)
	elif view != null:
		view.back()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if view is BookEditorBook:
			view.save()


#region Ansichten

func show_books() -> void:
	_show_view(func() -> Control: return BookEditorList.new(self))


func show_sources() -> void:
	_show_view(func() -> Control: return BookEditorSources.new(self))


func edit_book(id: String, page_id: String = "") -> void:
	var draft: BookDraft = BookDraft.new(id, store.folder(id), store.load_book(id))
	var problem: String = draft.blocked_by()
	if problem != "":
		await ask("Dieses Buch lässt sich nicht bearbeiten.\n%s" % problem, ["Verstanden"])
		return
	_show_view(func() -> Control: return BookEditorBook.new(self, draft, page_id))


## image: schon gelesenes Bild.
func edit_cover(draft: BookDraft, image: Image) -> void:
	_show_view(func() -> Control: return BookEditorCover.new(self, draft, image))


func edit_picture(draft: BookDraft, page_id: String, image: Image) -> void:
	_show_view(func() -> Control: return BookEditorPicture.new(self, draft, page_id, image))


## Mit after_ending als zweiter Durchgang nach diesem Ende.
func play(id: String, after_ending: String = "") -> void:
	if _leave_view():
		_shut()
		if after_ending == "":
			play_requested.emit(store.book_path(id))
		else:
			play_again_requested.emit(store.book_path(id), after_ending)


## make baut die Ansicht erst, wenn die alte gespeichert hat; sonst zeigte sie veraltete Daten.
func _show_view(make: Callable) -> void:
	if not _leave_view():
		return
	_drop_view()
	view = make.call()
	_slot.add_child(view)


## false = Offenes ließ sich nicht speichern, die Ansicht bleibt.
func _leave_view() -> bool:
	var focused: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focused != null and _root.is_ancestor_of(focused):
		focused.release_focus() # manche Felder übernehmen erst jetzt
	return not view is BookEditorBook or view.save()


func _drop_view() -> void:
	if view != null:
		_slot.remove_child(view)
		view.queue_free()
		view = null

#endregion


#region Meldungen und Auswahl

func toast(message: String) -> void:
	_toast.text = message
	_toast.modulate.a = 1.0
	_toast.show()
	if _toast_tween != null:
		_toast_tween.kill()
	if is_inside_tree():
		_toast_tween = create_tween()
		_toast_tween.tween_interval(4.0)
		_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)
		_toast_tween.tween_callback(_toast.hide)


func toast_text() -> String:
	return _toast.text if _toast.visible else ""


## Stellt eine Frage; liefert die Nummer der Antwort, -1 bei Abbruch.
func ask(question: String, answers: Array[String]) -> int:
	if _dialog.visible:
		_answered.emit(-1)
	_dialog_text.text = question
	Widgets.clear(_dialog_buttons)
	for index: int in answers.size():
		var button: Button = Widgets.button(answers[index], _answered.emit.bind(index))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_dialog_buttons.add_child(button)
	_dialog.show()
	if is_inside_tree():
		(_dialog_buttons.get_child(-1) as Button).grab_focus()
	var answer: int = await _answered
	_dialog.hide()
	return answer


func question() -> String:
	return _dialog_text.text if _dialog.visible else ""


func answer_buttons() -> Array[Node]:
	return _dialog_buttons.get_children()


func _build_dialog() -> void:
	_dialog = ColorRect.new()
	(_dialog as ColorRect).color = Color(0, 0, 0, 0.6)
	_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_dialog)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size.x = 760
	panel.add_theme_stylebox_override("panel", UiStyle.box(Color(UiStyle.WOOD, 1.0), UiStyle.GOLD, 28))
	center.add_child(panel)
	var column: VBoxContainer = Widgets.column(24)
	panel.add_child(column)
	_dialog_text = UiStyle.label(PageStyle.BODY, 28, UiStyle.CREAM)
	column.add_child(_dialog_text)
	_dialog_buttons = Widgets.row([], 14)
	column.add_child(_dialog_buttons)
	_dialog.hide()


func pick_image() -> Image:
	var path: String = await pick.call(FileDialog.FILE_MODE_OPEN_FILE, IMAGE_FILTERS, "")
	if path == "":
		return null
	var result: Dictionary = BookImages.read_file(path)
	if result["error"] != "":
		toast(result["error"])
	return result["image"]


func _pick_with_dialog(mode: FileDialog.FileMode, filters: Array[String], file_name: String) -> String:
	var dialog: FileDialog = FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = mode
	dialog.filters = PackedStringArray(filters)
	# Der Dialog des Systems läge im Vollbild unter dem Spiel.
	dialog.use_native_dialog = DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE) \
		and get_window().mode in [Window.MODE_WINDOWED, Window.MODE_MAXIMIZED]
	dialog.theme = Theme.new()
	dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES if filters == IMAGE_FILTERS else OS.SYSTEM_DIR_DOCUMENTS)
	dialog.current_file = file_name
	dialog.file_selected.connect(_picked.emit)
	dialog.dir_selected.connect(_picked.emit)
	dialog.canceled.connect(_picked.emit.bind(""))
	add_child(dialog)
	dialog.popup_centered(Vector2i(1100, 700))
	var path: String = await _picked
	dialog.queue_free()
	return path

#endregion


#region Einlesen (Einzelpaket und Quellen gehen denselben Weg)

func import_file() -> void:
	var path: String = await pick.call(FileDialog.FILE_MODE_OPEN_FILE, BOOK_FILTERS, "")
	if path != "":
		await settle_import(store.import_book(path))


## Klärt eine schon vergebene id mit dem Menschen und meldet das Ergebnis. true = Buch ist da.
func settle_import(result: Dictionary) -> bool:
	if result["status"] == BookStore.Import.CONFLICT:
		var answers: Array[String] = ["Als Kopie behalten", "Abbrechen"]
		var question_text: String = "„%s“ gehört schon zum Spiel und wird nicht ersetzt." % result["title"]
		if not result["bundled"]:
			answers.push_front("Vorhandenes ersetzen")
			question_text = "Das Buch „%s“ gibt es hier schon. Beim Ersetzen gehen eigene Änderungen daran verloren." % result["title"]
		var answer: int = await ask(question_text, answers)
		if answer < 0 or answer == answers.size() - 1:
			return false
		result = store.finish_import(result, not result["bundled"] and answer == 0)
	if result["status"] != BookStore.Import.OK:
		await ask("Das Buch wurde nicht übernommen.\n%s" % result["message"], ["Verstanden"])
		return false
	toast("„%s“ steht jetzt im Regal." % result["title"])
	books_changed.emit()
	return true

#endregion
