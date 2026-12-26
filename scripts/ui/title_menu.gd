class_name TitleMenu
extends CanvasLayer
## Hauptmenü: Emblem und Knöpfe am Rand, dazwischen der freie Blick in die Taverne.

signal update_pressed
signal continue_pressed
signal books_pressed
signal sources_pressed
signal editor_pressed
signal hero_pressed
signal party_pressed
signal achievements_pressed
signal settings_pressed
signal quit_pressed

const EMBLEM: Texture2D = preload("res://assets/title/emblem.png")
const EMBLEM_WIDTH: float = 400.0
const EMBLEM_LIFT: int = 120 ## Abstand nach unten; darüber bleibt das Fenster frei
const MARGIN: int = 56
const FADE_SECONDS: float = 0.7

var update_button: Button
var continue_button: Button
var books_button: Button
var sources_button: Button
var editor_button: Button
var hero_button: Button
var party_button: Button
var achievements_button: Button
var settings_button: Button
var quit_button: Button

var _root: Control = Control.new()
var _backdrop: ShaderMaterial = ShaderMaterial.new()
var _content: MarginContainer = MarginContainer.new()
var _continue_title: Label
var _tween: Tween


func _init() -> void:
	layer = 5
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiStyle.make_theme()
	add_child(_root)
	var back: ColorRect = ColorRect.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.shader = preload("res://shaders/backdrop.gdshader")
	_backdrop.set_shader_parameter("amount", 0.0)
	_backdrop.set_shader_parameter("blur", 0.0)
	_backdrop.set_shader_parameter("bright", 0.0)
	back.material = _backdrop
	_root.add_child(back)
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["margin_left", "margin_right"]:
		_content.add_theme_constant_override(side, MARGIN)
	_root.add_child(_content)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(row)
	var emblem: Control = _emblem()
	var low: MarginContainer = MarginContainer.new()
	low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	low.size_flags_vertical = Control.SIZE_SHRINK_END
	low.add_theme_constant_override("margin_bottom", EMBLEM_LIFT)
	low.add_child(emblem)
	row.add_child(low)
	var gap: Control = Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.custom_minimum_size.x = 340
	column.add_theme_constant_override("separation", 9)
	row.add_child(column)
	update_button = _entry(column, "", update_pressed)
	update_button.add_theme_color_override("font_color", UiStyle.GOLD)
	update_button.hide()
	continue_button = _entry(column, "Weiterlesen", continue_pressed)
	_continue_title = UiStyle.label(PageStyle.SMALL, 26, UiStyle.CREAM)
	column.add_child(_continue_title)
	books_button = _entry(column, "Bücher", books_pressed)
	sources_button = _entry(column, "Neue Bücher", sources_pressed)
	hero_button = _entry(column, "Dein Held", hero_pressed)
	party_button = _entry(column, "Spieleabend", party_pressed)
	editor_button = _entry(column, "Buchwerkstatt", editor_pressed)
	achievements_button = _entry(column, "Erfolge", achievements_pressed)
	settings_button = _entry(column, "Einstellungen", settings_pressed)
	quit_button = _entry(column, "Beenden", quit_pressed)


## last_book: Titel des zuletzt gelesenen Buches; leer = es gibt noch keinen Stand.
func open(last_book: String) -> void:
	continue_button.visible = not last_book.is_empty()
	_continue_title.visible = continue_button.visible
	_continue_title.text = last_book
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	show()
	show_content(true)
	_fade(1.0)


## Es gibt eine neue Fassung.
func show_update(version: String) -> void:
	update_button.text = "Update %s" % version
	update_button.show()


func close() -> void:
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for button: Button in _buttons():
		button.disabled = true
		button.release_focus()
	_fade(0.0)
	_tween.chain().tween_callback(hide)


## Die Einstellungen stehen an derselben Stelle; solange tritt das Menü zurück.
func show_content(shown: bool) -> void:
	_content.visible = shown
	for button: Button in _buttons():
		button.disabled = not shown


## Erste Pfeiltaste: Vorher ist nichts hervorgehoben, damit Mausspieler keinen Rahmen sehen.
func focus_first() -> void:
	if get_viewport().gui_get_focus_owner() == null:
		(continue_button if continue_button.visible else books_button).grab_focus()


func _fade(target: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	_tween.tween_property(_backdrop, "shader_parameter/amount", target, FADE_SECONDS)
	_tween.tween_property(_backdrop, "shader_parameter/bright", 1.0, 1.2)
	_tween.tween_property(_content, "modulate:a", target, FADE_SECONDS * 0.7)


func _buttons() -> Array[Button]:
	return [update_button, continue_button, books_button, sources_button, hero_button, party_button, editor_button, achievements_button, settings_button, quit_button]


func _entry(column: VBoxContainer, text: String, pressed: Signal) -> Button:
	var out: Button = UiStyle.button(text, 36)
	out.focus_mode = Control.FOCUS_ALL
	out.add_theme_font_override("font", PageStyle.TITLE_BOLD)
	out.pressed.connect(func() -> void: pressed.emit())
	column.add_child(out)
	return out


func _emblem() -> Control:
	var out: Control = Control.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.custom_minimum_size = Vector2(EMBLEM_WIDTH, EMBLEM_WIDTH * EMBLEM.get_height() / EMBLEM.get_width())
	var shadow: ColorRect = ColorRect.new()
	shadow.material = ShaderMaterial.new()
	(shadow.material as ShaderMaterial).shader = preload("res://shaders/soft_shadow.gdshader")
	shadow.size = out.custom_minimum_size * 1.24
	shadow.position = -out.custom_minimum_size * 0.12 + Vector2(8, 22)
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(shadow)
	var picture: TextureRect = TextureRect.new()
	picture.texture = EMBLEM
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.size = out.custom_minimum_size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.material = ShaderMaterial.new()
	(picture.material as ShaderMaterial).shader = preload("res://shaders/emblem.gdshader")
	out.add_child(picture)
	return out
