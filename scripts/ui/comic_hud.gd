class_name ComicHud
extends PanelContainer
## Leben und Werte der Figur neben einem aufgeschlagenen Comicheft.

const SYMBOL: String = "res://comics/wuerfel/symbol.png"
const FULL: Color = Color(0.86, 0.12, 0.09)
const GAIN: Color = Color(0.62, 1.0, 0.36)
const WIDTH: float = 148.0
const PER_ROW: int = 5

var _hp: int = 0
var _max_hp: int = 0
var _symbol: TextureRect = TextureRect.new()
var _life: Control = Control.new()
var _life_line: Label = UiStyle.label(PageStyle.STRONG, 22, UiStyle.CREAM)
var _values: Label = UiStyle.label(PageStyle.STRONG, 23, UiStyle.CREAM)
var _news: Label = UiStyle.label(PageStyle.STRONG, 24, GAIN)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiStyle.box(Color(0.05, 0.05, 0.05, 0.93), Color(FULL, 0.8), 12))
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size.x = WIDTH
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	_symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_symbol.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_symbol.custom_minimum_size.y = 74
	_symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SYMBOL):
		_symbol.texture = load(SYMBOL)
	_life.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_life.draw.connect(_draw_life)
	for part: Control in [_symbol, _life_line, _life, _values, _news]:
		column.add_child(part)
	hide()


func show_state(state: GameState) -> void:
	visible = state.story.comic and not state.story.attributes.is_empty()
	_hp = state.hp
	_max_hp = state.max_hp
	_life_line.text = "Leben %d / %d" % [_hp, _max_hp]
	_life.custom_minimum_size.y = ceilf(_max_hp / float(PER_ROW)) * 26.0
	var lines: PackedStringArray = []
	for key: String in state.attributes:
		lines.append("%s %s" % [GameState.attribute_name(key), GameState.signed(int(state.attributes[key]))])
	_values.text = "\n".join(lines)
	_news.text = "\n".join(state.changes) if state.pending.is_empty() else ""
	_news.visible = _news.text != ""
	_news.add_theme_color_override("font_color", FULL.lightened(0.25) if state.changes.any(func(change: String) -> bool: return change.begins_with("−")) else GAIN)
	_life.queue_redraw()


func text() -> String:
	return "\n".join([_life_line.text, _values.text, _news.text]).strip_edges() if visible else ""


## Ein Tropfen je Lebenspunkt.
func _draw_life() -> void:
	var step: float = WIDTH / PER_ROW
	for index: int in _max_hp:
		@warning_ignore("integer_division")
		var center: Vector2 = Vector2((index % PER_ROW + 0.5) * step, (index / PER_ROW) * 26.0 + 15.0)
		var drop: PackedVector2Array = [center + Vector2(0, -12)]
		for corner: int in 9:
			drop.append(center + Vector2(0, 2) + Vector2.from_angle(-0.35 + corner * (PI + 0.7) / 8.0) * 7.5)
		if index < _hp:
			_life.draw_colored_polygon(drop, FULL)
			_life.draw_circle(center + Vector2(-2.5, 2), 1.8, Color(1, 1, 1, 0.55))
		else:
			drop.append(drop[0])
			_life.draw_polyline(drop, Color(FULL, 0.45), 1.5, true)
