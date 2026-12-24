class_name PartyPanel
extends CanvasLayer
## Wer sitzt mit am Tisch? Namen eintragen, einschalten, losspielen.

signal closed

var done_button: Button
var switch_button: Button
var edits: Array[LineEdit] = []

var _party: Party
var _hint: Label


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
	panel.custom_minimum_size = Vector2(860, 0)
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.WOOD, Color(UiStyle.GOLD, 0.7), 34))
	center.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	panel.add_child(column)
	var title: Label = UiStyle.label(PageStyle.TITLE_BOLD, 46, UiStyle.GOLD)
	title.text = "Spieleabend"
	column.add_child(title)
	var text: Label = UiStyle.label(PageStyle.BODY, 26, UiStyle.CREAM)
	text.text = "Lest gemeinsam an einem Bildschirm. Über jede Entscheidung stimmt ihr reihum ab, die Mehrheit gewinnt, bei Gleichstand das Los. Gewürfelt wird der Reihe nach."
	text.custom_minimum_size.x = 780
	column.add_child(text)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	column.add_child(grid)
	for index: int in Party.MAX_PLAYERS:
		var edit: LineEdit = LineEdit.new()
		edit.placeholder_text = "Name %d" % (index + 1)
		edit.max_length = Hero.MAX_NAME
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.add_theme_font_size_override("font_size", 28)
		edit.text_changed.connect(func(_text: String) -> void: _refresh())
		edits.append(edit)
		grid.add_child(edit)
	switch_button = UiStyle.button("", 30)
	switch_button.focus_mode = Control.FOCUS_ALL
	switch_button.toggle_mode = true
	switch_button.toggled.connect(func(_on: bool) -> void: _refresh())
	column.add_child(switch_button)
	_hint = UiStyle.label(PageStyle.SMALL, 24, UiStyle.CREAM)
	column.add_child(_hint)
	done_button = UiStyle.button("Fertig", 28)
	done_button.focus_mode = Control.FOCUS_ALL
	done_button.pressed.connect(close)
	column.add_child(done_button)
	hide()


func open(party: Party) -> void:
	_party = party
	for index: int in edits.size():
		edits[index].text = party.names[index] if index < party.names.size() else ""
	switch_button.set_pressed_no_signal(party.enabled)
	_refresh()
	show()


func close() -> void:
	if visible:
		_party.setup(_entered(), switch_button.button_pressed)
		for edit: LineEdit in edits:
			edit.release_focus()
		done_button.release_focus()
		hide()
		closed.emit()


func _entered() -> Array:
	return edits.map(func(edit: LineEdit) -> String: return edit.text)


func _refresh() -> void:
	var count: int = _entered().filter(func(entry: String) -> bool: return Hero.clean_name(entry) != "").size()
	switch_button.text = "Gemeinsam spielen: %s" % ("An" if switch_button.button_pressed else "Aus")
	_hint.text = "Dafür braucht ihr mindestens zwei Namen." if switch_button.button_pressed and count < 2 else "Rücktaste nimmt beim Abstimmen die letzte Stimme zurück."
