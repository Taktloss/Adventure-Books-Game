class_name ReaderPanel
extends CanvasLayer
## Lesefenster: die aufgeschlagene Seite noch einmal in großer, klarer Schrift mit den Entscheidungen als Knöpfen.
## Scrollt mit Mausrad, Bild auf und Bild ab; Pfeiltasten wählen eine Entscheidung.

signal option_chosen(index: int)

## Name -> [Hintergrund, Schrift, Betonung].
const COLORS: Dictionary = {
	"pergament": [Color(0.93, 0.87, 0.74), Color(0.13, 0.07, 0.03), Color(0.45, 0.08, 0.04)],
	"weiss": [Color.WHITE, Color.BLACK, Color(0.55, 0.0, 0.0)],
	"schwarz": [Color.BLACK, Color.WHITE, Color(1.0, 0.85, 0.35)],
	"gelb": [Color.BLACK, Color(1.0, 0.93, 0.2), Color.WHITE],
}
const MARGIN: float = 24.0
## Rechts bleibt Platz für die Leiste mit Einstellungen und Rückweg.
const RIGHT_MARGIN: float = 216.0

var enabled: bool = false
var font_size: int = 36
var plain_font: bool = false
var colors: String = "pergament"
var buttons: Array[Button] = []

var _panel: PanelContainer = PanelContainer.new()
var _scroll: ScrollContainer = ScrollContainer.new()
var _column: VBoxContainer = VBoxContainer.new()
var _game: GameState
static var _plain: Font


func _init() -> void:
	layer = 2
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = MARGIN
	_panel.offset_top = MARGIN
	_panel.offset_right = -RIGHT_MARGIN
	_panel.offset_bottom = -MARGIN
	add_child(_panel)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_panel.add_child(_scroll)
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override("separation", 18)
	_scroll.add_child(_column)
	hide()


## Zeigt die Seite, wenn das Lesefenster eingeschaltet ist.
func show_page(game: GameState) -> void:
	_game = game
	_build()
	visible = enabled


func close() -> void:
	hide()
	for button: Button in buttons:
		button.release_focus()


## Nach einer geänderten Einstellung.
func restyle() -> void:
	if visible:
		_build()


func covers(at: Vector2) -> bool:
	return visible and _panel.get_global_rect().has_point(at)


func focus_first() -> void:
	if get_viewport().gui_get_focus_owner() != null:
		return
	for button: Button in buttons:
		if not button.disabled:
			button.grab_focus()
			return


## Eine Bildschirmseite weiter (1) oder zurück (-1).
func scroll_page(direction: int) -> void:
	_scroll.scroll_vertical += roundi(_scroll.size.y * 0.85) * direction


func text() -> String:
	var parts: PackedStringArray = []
	for child: Node in _column.get_children():
		if not child.is_queued_for_deletion() and (child is Label or child is Button):
			parts.append(child.text)
	return "\n".join(parts)


## Aufrechte, weit gesetzte Schrift ohne Schnörkel.
static func plain() -> Font:
	if _plain == null:
		var font: FontVariation = FontVariation.new()
		font.base_font = ThemeDB.fallback_font
		font.spacing_glyph = 1
		font.spacing_space = 5
		_plain = font
	return _plain


func _build() -> void:
	for child: Node in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	buttons.clear()
	_scroll.scroll_vertical = 0
	var back: Color = COLORS[colors][0]
	var ink: Color = COLORS[colors][1]
	var accent: Color = COLORS[colors][2]
	_panel.add_theme_stylebox_override("panel", UiStyle.box(back, accent, 34))
	if _game.pending.is_empty():
		_line(_game.page()["title"], accent, 1.25)
		for block: String in _game.page_text().split("\n\n", false):
			_line(block.strip_edges(), ink)
		for note: String in _game.page_notes():
			_line("Am Rand steht: „%s“" % note, accent, 0.85)
		if not _game.changes.is_empty():
			_line(", ".join(_game.changes), accent, 0.85)
	else:
		_line(Speaker.result_text(_game.pending), accent)
	if not _game.story.comic or not _game.attributes.is_empty():
		_line(_status(), ink, 0.75)
	var options: Array[Dictionary] = _game.options()
	for index: int in options.size():
		_option(index, options[index], back, ink, accent)


func _status() -> String:
	var parts: PackedStringArray = ["%d von %d Lebenspunkten" % [_game.hp, _game.max_hp]]
	if _game.story.max_sanity > 0:
		parts.append("%s %d von %d" % [_game.story.sanity_name, _game.sanity, _game.story.max_sanity])
	for key: String in _game.attributes:
		parts.append("%s %s" % [GameState.attribute_name(key), GameState.signed(int(_game.attributes[key]))])
	return " · ".join(parts) + ("\nGepäck: " + ", ".join(_game.items) if not _game.items.is_empty() else "")


func _line(content: String, color: Color, factor: float = 1.0) -> void:
	var out: Label = Label.new()
	out.text = content
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_font_override("font", plain() if plain_font else PageStyle.BODY)
	out.add_theme_font_size_override("font_size", roundi(font_size * factor))
	out.add_theme_color_override("font_color", color)
	out.add_theme_constant_override("line_spacing", roundi(font_size * 0.2))
	_column.add_child(out)


func _option(index: int, option: Dictionary, back: Color, ink: Color, accent: Color) -> void:
	var out: Button = Button.new()
	var note: String = Speaker.option_note(_game, option)
	out.text = "%d.  %s" % [index + 1, option["text"]] + ("\n(%s)" % note if note != "" else "")
	out.disabled = not option["enabled"]
	out.alignment = HORIZONTAL_ALIGNMENT_LEFT
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.focus_mode = Control.FOCUS_NONE if out.disabled else Control.FOCUS_ALL
	out.mouse_filter = Control.MOUSE_FILTER_PASS
	out.mouse_default_cursor_shape = Control.CURSOR_ARROW if out.disabled else Control.CURSOR_POINTING_HAND
	out.add_theme_font_override("font", plain() if plain_font else PageStyle.STRONG)
	out.add_theme_font_size_override("font_size", font_size)
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		out.add_theme_color_override(state, back if state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"] else ink)
	out.add_theme_color_override("font_disabled_color", ink.lerp(back, 0.35))
	out.add_theme_stylebox_override("normal", UiStyle.box(back, ink, 16))
	out.add_theme_stylebox_override("disabled", UiStyle.box(back, ink.lerp(back, 0.6), 16))
	out.add_theme_stylebox_override("hover", UiStyle.box(ink, ink, 16))
	out.add_theme_stylebox_override("pressed", UiStyle.box(accent, accent, 16))
	var focus: StyleBoxFlat = UiStyle.box(Color(back, 0.0), accent, 16)
	focus.set_border_width_all(7)
	out.add_theme_stylebox_override("focus", focus)
	out.pressed.connect(func() -> void: option_chosen.emit(index))
	_column.add_child(out)
	buttons.append(out)
