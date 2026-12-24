class_name AchievementBanner
extends CanvasLayer
## Kurze Einblendung unten links für neue Erfolge und gebrochene Siegel, eine nach der anderen.

const SECONDS: float = 4.2

var _queue: Array[PackedStringArray] = []
var _box: PanelContainer = PanelContainer.new()
var _kind: Label = UiStyle.label(PageStyle.SMALL, 22, UiStyle.CREAM)
var _title: Label = UiStyle.label(PageStyle.TITLE_BOLD, 34, UiStyle.GOLD)
var _text: Label = UiStyle.label(PageStyle.BODY, 24, UiStyle.CREAM)
var _busy: bool = false


func _init() -> void:
	layer = 4 # unter Hauptmenü und Einstellungen
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.WOOD, UiStyle.GOLD, 16))
	# Ein Rahmen über den ganzen Bildschirm hält die Einblendung in jeder Größe in der Ecke
	var frame: MarginContainer = MarginContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_constant_override("margin_left", 24)
	frame.add_theme_constant_override("margin_bottom", 64)
	add_child(frame)
	_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_box.size_flags_vertical = Control.SIZE_SHRINK_END
	frame.add_child(_box)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = 420
	column.add_theme_constant_override("separation", 0)
	_box.add_child(column)
	for label: Label in [_kind, _title, _text]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		column.add_child(label)
	_box.hide()


func push(kind: String, title: String, text: String) -> void:
	_queue.append(PackedStringArray([kind, title, text]))
	if not _busy:
		_next()


## Was gerade zu sehen ist oder noch ansteht.
func texts() -> String:
	var out: String = "\n".join([_kind.text, _title.text, _text.text]) if _box.visible else ""
	for entry: PackedStringArray in _queue:
		out += "\n" + "\n".join(entry)
	return out


func _next() -> void:
	_busy = not _queue.is_empty()
	_box.visible = _busy
	if not _busy:
		return
	var entry: PackedStringArray = _queue.pop_front()
	_kind.text = entry[0]
	_title.text = entry[1]
	_text.text = entry[2]
	_box.modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(_box, "modulate:a", 1.0, 0.35)
	tween.tween_interval(SECONDS)
	tween.tween_property(_box, "modulate:a", 0.0, 0.35)
	tween.tween_callback(_next)
