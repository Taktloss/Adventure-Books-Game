class_name BookEditorWidgets
extends RefCounted
## Bausteine der Editor-Formulare, aufbauend auf UiStyle. Jede Änderung meldet sich über einen Callable mit dem neuen Wert.

const TEXT_SIZE: int = 24
const LABEL_WIDTH: float = 210.0
const BAD: Color = Color(1.0, 0.56, 0.42)


static func make_theme() -> Theme:
	var out: Theme = UiStyle.make_theme()
	out.default_font_size = TEXT_SIZE
	var field: StyleBoxFlat = UiStyle.box(Color(0.93, 0.87, 0.75), Color(UiStyle.GOLD, 0.5), 8)
	var focus: StyleBoxFlat = UiStyle.box(Color(1, 1, 1, 0), UiStyle.GOLD, 8)
	focus.draw_center = false
	focus.set_border_width_all(3)
	for type: String in ["LineEdit", "TextEdit"]:
		out.set_stylebox("normal", type, field)
		out.set_stylebox("read_only", type, field)
		out.set_stylebox("focus", type, focus)
		out.set_color("font_color", type, PageStyle.INK)
		out.set_color("font_placeholder_color", type, Color(PageStyle.INK, 0.6))
		out.set_color("font_selected_color", type, PageStyle.INK)
		out.set_color("selection_color", type, Color(0.85, 0.62, 0.25, 0.6))
		out.set_color("caret_color", type, PageStyle.INK)
		out.set_font("font", type, PageStyle.STRONG if type == "LineEdit" else PageStyle.BODY)
	for type: String in ["Button", "OptionButton", "CheckBox"]:
		out.set_stylebox("focus", type, focus)
		out.set_color("font_color", type, UiStyle.CREAM)
		out.set_color("font_hover_color", type, Color.WHITE)
		out.set_color("font_focus_color", type, UiStyle.CREAM)
		out.set_color("font_pressed_color", type, UiStyle.GOLD)
		out.set_color("font_hover_pressed_color", type, UiStyle.GOLD)
		out.set_color("font_disabled_color", type, Color(UiStyle.CREAM, 0.45))
	out.set_stylebox("disabled", "Button", UiStyle.box(Color(0.13, 0.08, 0.05), Color(UiStyle.GOLD, 0.15), 9))
	for state: String in ["normal", "hover", "pressed"]:
		out.set_stylebox(state, "OptionButton", out.get_stylebox(state, "Button"))
	out.set_stylebox("panel", "PopupMenu", UiStyle.box(Color(UiStyle.WOOD, 1.0), UiStyle.GOLD, 10))
	out.set_stylebox("hover", "PopupMenu", UiStyle.box(Color(0.36, 0.2, 0.09), UiStyle.GOLD, 2))
	out.set_color("font_color", "PopupMenu", UiStyle.CREAM)
	out.set_font_size("font_size", "PopupMenu", TEXT_SIZE)
	for ticked: bool in [false, true]:
		out.set_icon("checked" if ticked else "unchecked", "CheckBox", _tick(ticked))
	out.set_constant("h_separation", "CheckBox", 10)
	return out


## Kästchen für Häkchen; das von Godot ist auf dunklem Holz kaum zu sehen.
static func _tick(on: bool) -> ImageTexture:
	var image: Image = Image.create(24, 24, false, Image.FORMAT_RGBA8)
	image.fill(UiStyle.GOLD)
	image.fill_rect(Rect2i(2, 2, 20, 20), Color(0.05, 0.03, 0.02))
	if on:
		image.fill_rect(Rect2i(6, 6, 12, 12), UiStyle.GOLD)
	return ImageTexture.create_from_image(image)


## Kurzes Wort zwischen Bedienelementen, ohne Umbruch.
static func inline(content: String) -> Label:
	var out: Label = text(content)
	out.autowrap_mode = TextServer.AUTOWRAP_OFF
	out.size_flags_horizontal = Control.SIZE_FILL
	return out


static func text(content: String, size: int = TEXT_SIZE, color: Color = UiStyle.CREAM, font: Font = PageStyle.BODY) -> Label:
	var out: Label = UiStyle.label(font, size, color)
	out.text = content
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


static func heading(content: String) -> Label:
	return text(content, 32, UiStyle.GOLD, PageStyle.TITLE_BOLD)


static func button(content: String, pressed: Callable, size: int = TEXT_SIZE) -> Button:
	var out: Button = UiStyle.button(content, size)
	out.focus_mode = Control.FOCUS_ALL
	out.pressed.connect(pressed)
	return out


static func row(controls: Array, separation: int = 10) -> HBoxContainer:
	var out: HBoxContainer = HBoxContainer.new()
	out.add_theme_constant_override("separation", separation)
	for control: Control in controls:
		out.add_child(control)
	return out


static func column(separation: int = 10) -> VBoxContainer:
	var out: VBoxContainer = VBoxContainer.new()
	out.add_theme_constant_override("separation", separation)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


## Beschriftung links, Bedienelement rechts.
static func field(label: String, control: Control, hint: String = "") -> HBoxContainer:
	var name_label: Label = text(label)
	name_label.custom_minimum_size.x = LABEL_WIDTH
	name_label.size_flags_horizontal = Control.SIZE_FILL
	var out: HBoxContainer = row([name_label, control])
	if hint != "":
		out.add_child(text(hint, 20, Color(UiStyle.CREAM, 0.8), PageStyle.SMALL))
	return out


static func line(content: String, limit: int, changed: Callable, placeholder: String = "") -> LineEdit:
	var out: LineEdit = LineEdit.new()
	out.max_length = limit
	out.text = content
	out.placeholder_text = placeholder
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.text_changed.connect(changed)
	return out


static func area(content: String, height: float, changed: Callable, placeholder: String = "") -> TextEdit:
	var out: TextEdit = TextEdit.new()
	out.text = content
	out.placeholder_text = placeholder
	out.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	out.deselect_on_focus_loss_enabled = false # markierter Text lässt sich per Knopf übernehmen
	out.custom_minimum_size.y = height
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.text_changed.connect(func() -> void: changed.call(out.text))
	return out


## Zahl mit Minus und Plus; das Mausrad blättert weiter im Formular.
static func number(content: int, low: int, high: int, changed: Callable) -> HBoxContainer:
	var shown: Label = text(str(content), TEXT_SIZE, UiStyle.GOLD, PageStyle.STRONG)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shown.custom_minimum_size.x = 56
	var state: Array[int] = [content]
	var step: Callable = func(by: int) -> void:
		state[0] = clampi(state[0] + by, low, high)
		shown.text = str(state[0])
		changed.call(state[0])
	var less: Button = button("−", step.bind(-1))
	var more: Button = button("+", step.bind(1))
	for control: Button in [less, more]:
		control.custom_minimum_size.x = 44
	var out: HBoxContainer = row([less, shown, more], 4)
	out.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return out


## options: [[Wert, Beschriftung], …]. Ein unbekannter Wert bleibt als eigener Eintrag stehen.
static func choice(options: Array, current: String, changed: Callable) -> OptionButton:
	var out: OptionButton = OptionButton.new()
	out.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	out.clip_text = true
	out.fit_to_longest_item = false # lange Einträge sollen das Formular nicht verbreitern
	out.custom_minimum_size.x = 260
	var entries: Array = options.duplicate()
	if not entries.any(func(entry: Array) -> bool: return entry[0] == current):
		entries.append([current, current if current != "" else "Bitte wählen"])
	for index: int in entries.size():
		out.add_item(entries[index][1])
		out.set_item_metadata(index, entries[index][0])
		if entries[index][0] == current:
			out.select(index)
	out.item_selected.connect(func(index: int) -> void: changed.call(out.get_item_metadata(index)))
	return out


static func check(label: String, on: bool, changed: Callable) -> CheckBox:
	var out: CheckBox = CheckBox.new()
	out.text = label
	out.button_pressed = on
	out.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	out.toggled.connect(changed)
	return out


static func card() -> PanelContainer:
	var out: PanelContainer = PanelContainer.new()
	out.add_theme_stylebox_override("panel", UiStyle.box(Color(0.18, 0.11, 0.065, 0.9), Color(UiStyle.GOLD, 0.3), 14))
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


## Rollbarer Bereich, dessen Inhalt immer die ganze Breite nutzt.
static func scroll(content: Control) -> ScrollContainer:
	var out: ScrollContainer = ScrollContainer.new()
	out.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	out.follow_focus = true
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_right", 14)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(content)
	out.add_child(margin)
	return out


## Ein, zwei Sätze Erklärung in kleiner Schrift.
static func explain(content: String) -> Label:
	return text(content, 20, Color(UiStyle.CREAM, 0.85), PageStyle.SMALL)


static func clear(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()
