class_name SettingsMenu
extends CanvasLayer
## Einstellungen mit einem Reiter je Abschnitt. Die Zeilen entstehen aus GameSettings.SPECS.
## Bedienung mit Maus oder Pfeiltasten: hoch/runter wählt die Zeile, links/rechts verstellt sie.

signal closed

const PANEL_SIZE: Vector2 = Vector2(1080, 846) ## reicht für die längste Seite, damit das Menü beim Wechsel nicht springt

var tabs: Dictionary = {}
## Einstellung -> {row, value: Label, slider: HSlider oder null, back, forward: Button oder null}.
var rows: Dictionary = {}
var done_button: Button
var reset_button: Button

var _settings: GameSettings
var _section: String = ""
var _list: VBoxContainer = VBoxContainer.new()
var _panel: PanelContainer = PanelContainer.new()
var _hint: Label ## immer nur eine Zeile, sonst springt das Menü
var _problem: String = ""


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
	_panel.custom_minimum_size = PANEL_SIZE
	_panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.WOOD, Color(UiStyle.GOLD, 0.7), 28))
	center.add_child(_panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_panel.add_child(column)
	var title: Label = UiStyle.label(PageStyle.TITLE_BOLD, 46, UiStyle.GOLD)
	title.text = "Einstellungen"
	column.add_child(title)
	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	column.add_child(bar)
	for section: String in GameSettings.SECTIONS:
		var tab: Button = UiStyle.button(GameSettings.SECTIONS[section], 28)
		tab.focus_mode = Control.FOCUS_ALL
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(show_section.bind(section))
		bar.add_child(tab)
		tabs[section] = tab
	_list.add_theme_constant_override("separation", 2)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_list)
	_hint = UiStyle.label(PageStyle.SMALL, 23, UiStyle.CREAM)
	_hint.custom_minimum_size.y = 34
	column.add_child(_hint)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	column.add_child(foot)
	reset_button = UiStyle.button("Seite zurücksetzen", 26)
	reset_button.pressed.connect(func() -> void: _settings.reset(_section))
	done_button = UiStyle.button("Fertig", 26)
	done_button.pressed.connect(close)
	for button: Button in [reset_button, done_button]:
		button.focus_mode = Control.FOCUS_ALL
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(button)
	hide()


func setup(settings: GameSettings) -> void:
	_settings = settings
	_settings.changed.connect(func(_key: String) -> void: _refresh())
	_settings.save_failed.connect(func() -> void:
		_problem = "Die Einstellungen konnten nicht gespeichert werden."
		_show_hint(""))


func open() -> void:
	_problem = ""
	show()
	show_section(_section if _section != "" else GameSettings.SECTIONS.keys()[0])


func close() -> void:
	if visible:
		var focused: Control = get_viewport().gui_get_focus_owner()
		if focused != null:
			focused.release_focus()
		hide()
		closed.emit()


func focus_first() -> void:
	if get_viewport().gui_get_focus_owner() == null:
		(rows[rows.keys()[0]]["row"] as Control).grab_focus()


## Beschriftung, Wert und Erklärung der Zeile zu diesem Element (zum Vorlesen).
func row_text(control: Control) -> String:
	var key: String = row_key(control)
	return "" if key == "" else "%s: %s. %s" % [GameSettings.SPECS[key]["label"], _settings.value_text(key), GameSettings.SPECS[key]["hint"]]


## Einstellung der Zeile zu diesem Element; "" = keine.
func row_key(control: Control) -> String:
	for key: String in rows:
		if rows[key]["row"] == control:
			return key
	return ""


func show_section(section: String) -> void:
	_section = section
	for name_of_tab: String in tabs:
		(tabs[name_of_tab] as Button).set_pressed_no_signal(name_of_tab == section)
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	rows.clear()
	for key: String in GameSettings.keys_of(section):
		_add_row(key)
	_show_hint("")
	_refresh()


func _add_row(key: String) -> void:
	var spec: Dictionary = GameSettings.SPECS[key]
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size.y = 44
	row.focus_mode = Control.FOCUS_ALL
	_highlight(row, false)
	_list.add_child(row)
	var line: HBoxContainer = HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_theme_constant_override("separation", 10)
	row.add_child(line)
	var label: Label = UiStyle.label(PageStyle.BODY, 28, UiStyle.CREAM)
	label.text = spec["label"]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	var value: Label = UiStyle.label(PageStyle.STRONG, 28, UiStyle.GOLD)
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var parts: Dictionary = {"row": row, "value": value, "slider": null, "back": null, "forward": null}
	if spec.has("options"):
		parts["back"] = _arrow("‹", key, -1)
		parts["forward"] = _arrow("›", key, 1)
		value.custom_minimum_size.x = 290
		line.add_child(parts["back"])
		line.add_child(value)
		line.add_child(parts["forward"])
	else:
		var slider: HSlider = HSlider.new()
		slider.min_value = spec["min"]
		slider.max_value = spec["max"]
		slider.step = spec["step"]
		slider.custom_minimum_size = Vector2(290, 26)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_NONE
		slider.mouse_filter = Control.MOUSE_FILTER_PASS
		slider.scrollable = false
		slider.value_changed.connect(func(new_value: float) -> void: _settings.set_value(key, new_value))
		parts["slider"] = slider
		value.custom_minimum_size.x = 96
		line.add_child(slider)
		line.add_child(value)
	rows[key] = parts
	row.focus_entered.connect(func() -> void: _enter(row, spec["hint"]))
	row.mouse_entered.connect(func() -> void: _enter(row, spec["hint"]))
	row.focus_exited.connect(func() -> void: _highlight(row, false))
	row.mouse_exited.connect(func() -> void: _highlight(row, row.has_focus()))
	row.gui_input.connect(func(event: InputEvent) -> void:
		for direction: int in [-1, 1]:
			if event.is_action_pressed("ui_left" if direction < 0 else "ui_right", true):
				_settings.step(key, direction)
				row.accept_event())


func _arrow(text: String, key: String, direction: int) -> Button:
	var out: Button = UiStyle.button(text, 30)
	out.custom_minimum_size.x = 48
	out.mouse_filter = Control.MOUSE_FILTER_PASS
	for state: String in ["normal", "hover", "pressed"]:
		var flat: StyleBoxFlat = UiStyle.make_theme().get_stylebox(state, "Button").duplicate()
		flat.content_margin_top = 0
		flat.content_margin_bottom = 2
		out.add_theme_stylebox_override(state, flat)
	out.pressed.connect(func() -> void: _settings.step(key, direction))
	return out


func _enter(row: PanelContainer, hint: String) -> void:
	_highlight(row, true)
	_show_hint(hint)


func _show_hint(text: String) -> void:
	_hint.text = text if _problem.is_empty() else _problem


static func _highlight(row: PanelContainer, on: bool) -> void:
	var style: StyleBoxFlat = UiStyle.box(Color(UiStyle.GOLD, 0.13 if on else 0.0), Color(UiStyle.GOLD, 0.5 if on else 0.0), 14)
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	row.add_theme_stylebox_override("panel", style)


func _refresh() -> void:
	for key: String in rows:
		(rows[key]["value"] as Label).text = _settings.value_text(key)
		if rows[key]["slider"] != null:
			(rows[key]["slider"] as HSlider).set_value_no_signal(_settings.value(key))
