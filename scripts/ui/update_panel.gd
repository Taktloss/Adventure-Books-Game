class_name UpdatePanel
extends CanvasLayer
## Was ist neu, laden mit Balken, neu starten.

signal closed

var go_button: Button
var later_button: Button

var _updater: Updater
var _title: Label
var _news: Label
var _state: Label
var _bar: ProgressBar


func _init() -> void:
	layer = 6
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiStyle.make_theme()
	add_child(root)
	var back: ColorRect = ColorRect.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.color = Color(0, 0, 0, 0.35)
	root.add_child(back)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(900, 0)
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.WOOD, Color(UiStyle.GOLD, 0.7), 34))
	center.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	panel.add_child(column)
	_title = UiStyle.label(PageStyle.TITLE_BOLD, 46, UiStyle.GOLD)
	column.add_child(_title)
	_news = UiStyle.label(PageStyle.BODY, 26, UiStyle.CREAM)
	_news.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_news.custom_minimum_size.x = 820
	column.add_child(_news)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.custom_minimum_size.y = 18
	_bar.add_theme_stylebox_override("background", UiStyle.box(Color(0.05, 0.03, 0.02), Color(UiStyle.GOLD, 0.4), 2))
	_bar.add_theme_stylebox_override("fill", UiStyle.box(Color(0.78, 0.45, 0.14), UiStyle.GOLD, 2))
	column.add_child(_bar)
	_state = UiStyle.label(PageStyle.SMALL, 24, UiStyle.CREAM)
	_state.custom_minimum_size.x = 820
	column.add_child(_state)
	go_button = UiStyle.button("", 30)
	go_button.focus_mode = Control.FOCUS_ALL
	go_button.pressed.connect(_go)
	column.add_child(go_button)
	later_button = UiStyle.button("Später", 28)
	later_button.focus_mode = Control.FOCUS_ALL
	later_button.pressed.connect(close)
	column.add_child(later_button)
	hide()


func setup(updater: Updater) -> void:
	_updater = updater
	updater.changed.connect(_refresh)


func open() -> void:
	_title.text = "Version %s ist da" % _updater.offer["version"]
	_news.text = "\n".join((_updater.offer["news"] as Array).map(func(line: String) -> String: return "•  " + line))
	_news.visible = _news.text != ""
	_refresh()
	show()


## Beim Laden bricht das den Download ab; beim Auspacken heißt es warten.
func close() -> void:
	if not visible or _is_busy():
		return
	_updater.cancel()
	go_button.release_focus()
	later_button.release_focus()
	hide()
	closed.emit()


func text() -> String:
	return "%s. %s" % [_title.text, _news.text.replace("•  ", "").replace("\n", ". ")]


func _process(_delta: float) -> void:
	if visible and _bar.visible:
		_bar.value = _updater.progress()
		if _updater.step == Updater.Step.LOADING:
			_state.text = "%d von %d MB geladen" % [roundi(_updater.progress() * _updater.offer["size"] / 1e6), roundi(_updater.offer["size"] / 1e6)]


func _is_busy() -> bool:
	return _updater.step in [Updater.Step.CHECKING, Updater.Step.UNPACKING, Updater.Step.READY]


func _go() -> void:
	if _updater.step == Updater.Step.FAILED:
		OS.shell_open(Updater.PAGE)
	else:
		_updater.download()


func _refresh() -> void:
	var step: Updater.Step = _updater.step
	_bar.visible = step in [Updater.Step.LOADING, Updater.Step.CHECKING, Updater.Step.UNPACKING]
	go_button.visible = step in [Updater.Step.IDLE, Updater.Step.FAILED]
	go_button.text = "Downloadseite im Browser öffnen" if step == Updater.Step.FAILED else "Laden und neu starten"
	later_button.visible = not _is_busy()
	later_button.text = "Abbrechen" if step == Updater.Step.LOADING else "Später"
	match step:
		Updater.Step.IDLE:
			_state.text = "Beim letzten Mal ließen sich die Dateien nicht austauschen. Schließ alle anderen Fenster des Spiels." if _updater.fell_through \
				else "%d MB. Spielstände, Held und eigene Bücher bleiben, wie sie sind." % roundi(_updater.offer.get("size", 0) / 1e6)
		Updater.Step.LOADING:
			_state.text = "Der Download beginnt …"
		Updater.Step.CHECKING:
			_state.text = "Die Datei wird geprüft …"
		Updater.Step.UNPACKING:
			_state.text = "Das Paket wird ausgepackt …"
		Updater.Step.READY:
			_state.text = "Das Spiel startet gleich neu …"
		Updater.Step.FAILED:
			_state.text = "%s Dein Spiel ist unverändert." % _updater.problem
