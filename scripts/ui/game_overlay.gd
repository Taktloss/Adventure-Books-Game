class_name GameOverlay
extends CanvasLayer
## Schmale Bedienelemente über der 3D-Szene: Titel, Hinweise, Weiterlesen-Dialog, Einstellungen, Rückweg.

signal continue_pressed
signal restart_pressed
signal cancel_pressed
signal leave_pressed
signal result_pressed
signal settings_pressed
signal map_pressed
## Blättern zum vorigen (-1) oder nächsten (1) Bücherstapel.
signal browse_pressed(direction: int)

const TOAST_SECONDS: float = 4.0
## Abstand von Schild und Hinweis zum unteren Rand; darüber beginnt gleich das vorderste Buch.
const PLATE_BOTTOM: float = 3.0
const MAX_PLATE_WIDTH: float = 1400.0

var continue_button: Button
var restart_button: Button
var settings_button: Button
var result_button: Button

var _title: Label
var _table_slot: VBoxContainer
var _reading_slot: VBoxContainer
var _map: Button
var _caption_box: PanelContainer
var _caption: Label
var _caption_detail: Label
var _toast: Label
var _toast_box: PanelContainer
var _problems: Label
var _problems_box: PanelContainer
var _dialog: Control
var _dialog_title: Label
var _dialog_hint: Label
var _dialog_buttons: VBoxContainer
var _dialog_tween: Tween
var _leave: Button
var _shelf_row: HBoxContainer
var _shelf_label: Label
var _shelves: int = 1
var _bar: PanelContainer
var _toast_tween: Tween
var _toast_reading: bool = false
var _result_box: PanelContainer
var _result_line: Label
var _result_verdict: Label
var _result_note: Label
var comic_hud: ComicHud = ComicHud.new()


func _init() -> void:
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiStyle.make_theme()
	add_child(root)
	# Oben links: Dort stehen weder Bücher noch die Flamme der hinteren Kerze.
	_title = UiStyle.label(PageStyle.TITLE_BOLD, 56, UiStyle.GOLD)
	_title.text = "Adventure Books"
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_place(root, _title, Control.PRESET_TOP_LEFT, Rect2(28, 4, 0, 0))
	_build_slots(root)
	_build_caption()
	_problems = UiStyle.label(PageStyle.SMALL, 20, UiStyle.CREAM)
	_problems.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_problems.custom_minimum_size.x = 420
	var slot: VBoxContainer = VBoxContainer.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(root, slot, Control.PRESET_TOP_LEFT, Rect2(20, 88, 0, 0))
	_problems_box = PanelContainer.new()
	_problems_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_problems_box.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.WOOD, Color(UiStyle.GOLD, 0.7), 12))
	_problems_box.add_child(_problems)
	_problems_box.hide()
	slot.add_child(_problems_box)
	_build_bar(root)
	_build_result(root)
	_build_toast()
	_build_dialog(root)


## Am Tisch: großer Titel und "Hauptmenü". Beim Lesen: nur Einstellungen und "Zum Tisch".
func set_reading(reading: bool) -> void:
	_title.visible = not reading
	_problems_box.visible = not reading and not _problems.text.is_empty()
	_map.visible = reading
	comic_hud.hide()
	_leave.text = "Zum Tisch" if reading else "Hauptmenü"
	_shelf_row.visible = not reading and _shelves > 1
	_place_toast(reading)
	if reading:
		set_caption("")


## Schild am unteren Rand; ohne Titel verschwindet es.
func set_caption(title: String, detail: String = "") -> void:
	_caption.text = title
	_caption_detail.text = detail
	_caption_detail.visible = not detail.is_empty()
	_update_caption()


func caption_text() -> String:
	return "\n".join([_caption.text, _caption_detail.text]).strip_edges() if _caption_box.visible else ""


func caption_rect() -> Rect2:
	return _caption_box.get_global_rect()


func title_rect() -> Rect2:
	return _title.get_global_rect()


## Am Tisch steht ein Hinweis an der Stelle des Schildes.
func _update_caption() -> void:
	_caption_box.visible = not _caption.text.is_empty() and not _toast_box.visible


## problems: fehlerhafte Dateien; note: weiterer Hinweis, der kein Fehler ist.
func set_problems(problems: PackedStringArray, note: String = "") -> void:
	var parts: PackedStringArray = []
	if not problems.is_empty():
		parts.append("Übersprungene Bücher:\n" + "\n".join(problems))
	if not note.is_empty():
		parts.append(note)
	_problems.text = "\n\n".join(parts)
	_problems_box.visible = _title.visible and not parts.is_empty()


func problems_rect() -> Rect2:
	return _problems_box.get_global_rect() if _problems_box.visible else Rect2()


func problems_text() -> String:
	return _problems.text


func show_toast(text: String) -> void:
	_toast.text = text
	_toast_box.visible = true
	_fit_toast()
	_update_caption()
	_toast_box.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(TOAST_SECONDS)
	_toast_tween.tween_property(_toast_box, "modulate:a", 0.0, 0.5)
	_toast_tween.tween_callback(func() -> void:
		_toast_box.hide()
		_update_caption())


func toast_text() -> String:
	return _toast.text if _toast_box.visible else ""


func toast_rect() -> Rect2:
	return _toast_box.get_global_rect()


## Wurfergebnis mit "Weiter", solange die Kamera auf den Würfel blickt.
func show_result(line: String, success: bool, button_text: String, note: String = "") -> void:
	_result_note.text = note
	_result_note.visible = note != ""
	_result_line.text = line
	_result_verdict.text = "Geglückt!" if success else "Misslungen!"
	_result_verdict.add_theme_color_override("font_color", Color(0.62, 0.85, 0.45) if success else Color(0.95, 0.42, 0.3))
	result_button.text = button_text
	_result_box.show()


func hide_result() -> void:
	_result_box.hide()


func result_text() -> String:
	return "\n".join([_result_line.text, _result_verdict.text, _result_note.text]).strip_edges() if _result_box.visible else ""


func show_dialog(title: String) -> void:
	_dialog_title.text = title
	_set_dialog("Dein Lesezeichen steckt noch zwischen den Seiten.", "1.  Weiterlesen", "2.  Neu beginnen")
	_dialog.show()


## Rückfrage im selben Dialog.
func ask_restart() -> void:
	_set_dialog("Wirklich neu beginnen? Dein bisheriger Stand geht dabei verloren.", "1.  Doch weiterlesen", "2.  Ja, neu beginnen")


func dialog_text() -> String:
	return _dialog_hint.text if _dialog.visible else ""


func _set_dialog(hint: String, first: String, second: String) -> void:
	_dialog_hint.text = hint
	continue_button.text = first
	restart_button.text = second
	# Sichtbares Zeichen der kurzen Eingabesperre (Main.dialog_lock_ms).
	_dialog_buttons.modulate.a = 0.25
	if _dialog_tween != null:
		_dialog_tween.kill()
	_dialog_tween = create_tween()
	_dialog_tween.tween_property(_dialog_buttons, "modulate:a", 1.0, 0.6)


func hide_dialog() -> void:
	_dialog.hide()


## Fläche der Bedienleiste oben rechts in Bildschirmkoordinaten.
func bar_rect() -> Rect2:
	return _bar.get_global_rect()


## Liegt an dieser Stelle ein Bedienelement über der 3D-Szene?
func covers(at: Vector2) -> bool:
	return _dialog.visible or bar_rect().has_point(at) or (_result_box.visible and _result_box.get_global_rect().has_point(at))


func _build_bar(root: Control) -> void:
	var panel: PanelContainer = PanelContainer.new()
	_bar = panel
	_place(root, panel, Control.PRESET_TOP_RIGHT, Rect2(-24, 20, 0, 0))
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	settings_button = UiStyle.button("Einstellungen", 22)
	settings_button.pressed.connect(func() -> void: settings_pressed.emit())
	column.add_child(settings_button)
	_map = UiStyle.button("Karte", 22)
	_map.tooltip_text = "Deine Wege durch dieses Buch (K)"
	_map.pressed.connect(func() -> void: map_pressed.emit())
	_map.hide()
	column.add_child(_map)
	_leave = UiStyle.button("Hauptmenü", 22)
	_leave.pressed.connect(func() -> void: leave_pressed.emit())
	column.add_child(_leave)
	_build_shelf_row(column)


## Mehr Bücher als Platz: "‹ Tisch 1/2 ›" in der Leiste.
func set_shelf(number: int, count: int) -> void:
	_shelves = count
	_shelf_label.text = "%d / %d" % [number, count]
	_shelf_row.visible = _title.visible and count > 1


func _build_shelf_row(column: VBoxContainer) -> void:
	_shelf_row = HBoxContainer.new()
	column.add_child(_shelf_row)
	for direction: int in [-1, 1]:
		var arrow: Button = UiStyle.button("‹" if direction < 0 else "›", 28)
		arrow.custom_minimum_size.x = 44
		arrow.tooltip_text = "Weitere Bücher"
		arrow.pressed.connect(func() -> void: browse_pressed.emit(direction))
		_shelf_row.add_child(arrow)
		if direction < 0:
			_shelf_label = UiStyle.label(PageStyle.STRONG, 24, UiStyle.GOLD)
			_shelf_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_shelf_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_shelf_row.add_child(_shelf_label)
	_shelf_row.hide()


func _build_result(root: Control) -> void:
	_result_box = PanelContainer.new()
	_place(root, _result_box, Control.PRESET_BOTTOM_RIGHT, Rect2(-24, -24, 0, 0))
	_result_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_result_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size.x = 430
	_result_box.add_child(column)
	_result_line = UiStyle.label(PageStyle.STRONG, 30, UiStyle.CREAM)
	column.add_child(_result_line)
	_result_verdict = UiStyle.label(PageStyle.TITLE_BOLD, 50, UiStyle.GOLD)
	column.add_child(_result_verdict)
	_result_note = UiStyle.label(PageStyle.BODY, 28, UiStyle.CREAM)
	_result_note.hide()
	column.add_child(_result_note)
	result_button = UiStyle.button("Weiter", 28)
	result_button.pressed.connect(func() -> void: result_pressed.emit())
	column.add_child(result_button)
	_result_box.hide()


## Plätze für Schild und Hinweise: am Tisch unten in der Mitte, beim Lesen schmal in der Ecke oben links,
## weit weg von den Entscheidungen.
func _build_slots(root: Control) -> void:
	_table_slot = VBoxContainer.new()
	_place(root, _table_slot, Control.PRESET_BOTTOM_WIDE, Rect2(0, -PLATE_BOTTOM, 0, 0))
	_table_slot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_reading_slot = VBoxContainer.new()
	_place(root, _reading_slot, Control.PRESET_TOP_LEFT, Rect2(16, 20, 0, 0))
	_reading_slot.add_child(comic_hud)
	for slot: VBoxContainer in [_table_slot, _reading_slot]:
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_caption() -> void:
	_caption_box = PanelContainer.new()
	_caption_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_table_slot.add_child(_caption_box)
	_caption_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption_box.add_theme_stylebox_override("panel", _plate())
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption_box.add_child(row)
	_caption = UiStyle.label(PageStyle.TITLE_BOLD, 32, UiStyle.GOLD)
	_caption_detail = UiStyle.label(PageStyle.BODY, 27, UiStyle.CREAM)
	for label: Label in [_caption, _caption_detail]:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(label)


## Flacher Rahmen, damit Schild und Hinweis unter das vorderste Buch passen.
static func _plate() -> StyleBoxFlat:
	var out: StyleBoxFlat = UiStyle.box(UiStyle.WOOD, Color(UiStyle.GOLD, 0.7), 22)
	out.content_margin_top = 0
	out.content_margin_bottom = 1
	return out


func _build_toast() -> void:
	_toast_box = PanelContainer.new()
	_toast_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_table_slot.add_child(_toast_box)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast = UiStyle.label(PageStyle.SMALL, 28, UiStyle.CREAM)
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_box.add_child(_toast)
	_place_toast(false)
	_toast_box.hide()


func _place_toast(reading: bool) -> void:
	_toast_reading = reading
	var slot: VBoxContainer = _reading_slot if reading else _table_slot
	if _toast_box.get_parent() != slot:
		_toast_box.get_parent().remove_child(_toast_box)
		slot.add_child(_toast_box)
	if reading:
		_toast_box.remove_theme_stylebox_override("panel")
	else:
		_toast_box.add_theme_stylebox_override("panel", _plate())
	_toast.add_theme_font_size_override("font_size", 24 if reading else 28)
	_fit_toast()


func _fit_toast() -> void:
	var font_size: int = _toast.get_theme_font_size("font_size")
	var full: float = PageStyle.SMALL.get_string_size(_toast.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 4.0
	_toast.custom_minimum_size = Vector2(190, 0) if _toast_reading else Vector2(minf(full, MAX_PLATE_WIDTH), 44)


func _build_dialog(root: Control) -> void:
	_dialog = ColorRect.new()
	(_dialog as ColorRect).color = Color(0, 0, 0, 0.45)
	_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_dialog)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	center.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.custom_minimum_size.x = 560
	panel.add_child(column)
	_dialog_title = UiStyle.label(PageStyle.TITLE_BOLD, 44, UiStyle.GOLD)
	column.add_child(_dialog_title)
	_dialog_hint = UiStyle.label(PageStyle.SMALL, 24, UiStyle.CREAM)
	column.add_child(_dialog_hint)
	_dialog_buttons = VBoxContainer.new()
	_dialog_buttons.add_theme_constant_override("separation", 14)
	column.add_child(_dialog_buttons)
	continue_button = UiStyle.button("", 30)
	continue_button.pressed.connect(func() -> void: continue_pressed.emit())
	_dialog_buttons.add_child(continue_button)
	restart_button = UiStyle.button("", 30)
	restart_button.pressed.connect(func() -> void: restart_pressed.emit())
	_dialog_buttons.add_child(restart_button)
	var cancel: Button = UiStyle.button("Zurück zum Tisch", 24)
	cancel.pressed.connect(func() -> void: cancel_pressed.emit())
	_dialog_buttons.add_child(cancel)
	_dialog.hide()


static func _place(root: Control, control: Control, preset: Control.LayoutPreset, offsets: Rect2) -> void:
	root.add_child(control)
	_set_place(control, preset, offsets)


static func _set_place(control: Control, preset: Control.LayoutPreset, offsets: Rect2) -> void:
	control.set_anchors_preset(preset)
	control.offset_left = offsets.position.x
	control.offset_top = offsets.position.y
	control.offset_right = offsets.end.x
	control.offset_bottom = offsets.end.y
