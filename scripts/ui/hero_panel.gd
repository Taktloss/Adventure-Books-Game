class_name HeroPanel
extends CanvasLayer
## Charakterbogen des eigenen Helden: links Porträt, Name und Gabe, rechts Rang, Andenken, Narben und Ehrenzeichen.

signal closed

const INK: Color = PageStyle.INK

var done_button: Button
var name_edit: LineEdit = LineEdit.new()
var gift_buttons: Array[Button] = []

var _hero: Hero
var _portrait: TextureRect = TextureRect.new()
var _portrait_title: Label
var _gift_text: Label
var _rank: Label
var _list: VBoxContainer = VBoxContainer.new()


func _init() -> void:
	layer = 6
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiStyle.make_theme()
	add_child(root)
	var back: ColorRect = ColorRect.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.color = Color(0, 0, 0, 0.45)
	root.add_child(back)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(1320, 800)
	var paper: StyleBoxTexture = StyleBoxTexture.new()
	paper.texture = preload("res://assets/textures/sheet_a.jpg")
	paper.modulate_color = Color(0.93, 0.86, 0.74)
	paper.set_content_margin_all(52)
	panel.add_theme_stylebox_override("panel", paper)
	center.add_child(panel)
	var halves: HBoxContainer = HBoxContainer.new()
	halves.add_theme_constant_override("separation", 56)
	panel.add_child(halves)
	_build_person(halves)
	_build_deeds(halves)
	hide()


func open(hero: Hero, endings: int, keepsakes: Array[String], marks: Array[Dictionary]) -> void:
	_hero = hero
	name_edit.text = hero.name
	_show_portrait()
	_show_gift()
	_rank.text = "%s · %d %s" % [Hero.rank(endings), endings, "Ende" if endings == 1 else "Enden"]
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_line("Andenken", PageStyle.TITLE_BOLD, 32, PageStyle.RUBRIC)
	if keepsakes.is_empty():
		_line("Noch keine. Jedes beendete Buch hinterlässt etwas auf dem Tisch.", PageStyle.BODY, 24, INK)
	else:
		_line(", ".join(PackedStringArray(keepsakes.map(func(id: String) -> String: return Keepsakes.find(id)["title"]))), PageStyle.BODY, 25, INK)
	_line("Narben und Ehrenzeichen", PageStyle.TITLE_BOLD, 32, PageStyle.RUBRIC)
	if marks.is_empty():
		_line("Noch ganz unversehrt.", PageStyle.BODY, 24, INK)
	for mark: Dictionary in marks:
		_line("◆ " + mark["text"], PageStyle.BODY, 24, PageStyle.GREEN if mark["kind"] == "victory" else (INK if mark["kind"] == "neutral" else PageStyle.RUBRIC))
	show()


## Übernimmt den Namen und schließt.
func close() -> void:
	if visible:
		_hero.name = Hero.clean_name(name_edit.text)
		name_edit.release_focus()
		done_button.release_focus()
		hide()
		closed.emit()


func text() -> String:
	var parts: PackedStringArray = ["Dein Held.", name_edit.text, _portrait_title.text, _rank.text]
	for child: Node in _list.get_children():
		parts.append((child as Label).text)
	return "\n".join(parts)


func _turn_portrait(direction: int) -> void:
	_hero.portrait = posmod(_hero.portrait + direction, Hero.PORTRAITS.size())
	_show_portrait()


func _show_portrait() -> void:
	_portrait.texture = Hero.portrait_texture(_hero.portrait)
	_portrait_title.text = Hero.portrait_title(_hero.portrait)


func _show_gift() -> void:
	for index: int in gift_buttons.size():
		gift_buttons[index].set_pressed_no_signal(Hero.GIFTS[index]["id"] == _hero.gift)
		if Hero.GIFTS[index]["id"] == _hero.gift:
			_gift_text.text = Hero.GIFTS[index]["text"]


func _build_person(parent: HBoxContainer) -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size.x = 540
	column.add_theme_constant_override("separation", 8)
	parent.add_child(column)
	column.add_child(_label("Dein Held", PageStyle.TITLE_BOLD, 50, PageStyle.RUBRIC))
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	column.add_child(row)
	for direction: int in [-1, 0, 1]:
		if direction == 0:
			_portrait.custom_minimum_size = Vector2(290, 290)
			_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			row.add_child(_portrait)
			continue
		var arrow: Button = UiStyle.button("‹" if direction < 0 else "›", 40)
		arrow.focus_mode = Control.FOCUS_ALL
		arrow.custom_minimum_size = Vector2(56, 70)
		arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		arrow.tooltip_text = "Anderes Porträt"
		arrow.pressed.connect(_turn_portrait.bind(direction))
		row.add_child(arrow)
	_portrait_title = _label("", PageStyle.SMALL, 25, INK)
	_portrait_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_portrait_title)
	name_edit.placeholder_text = "Name"
	name_edit.max_length = Hero.MAX_NAME
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.add_theme_font_override("font", PageStyle.TITLE_BOLD)
	name_edit.add_theme_font_size_override("font_size", 38)
	name_edit.add_theme_color_override("font_color", INK)
	name_edit.add_theme_color_override("caret_color", INK)
	name_edit.add_theme_color_override("font_placeholder_color", PageStyle.FADED)
	for state: String in ["normal", "focus"]:
		name_edit.add_theme_stylebox_override(state, UiStyle.box(Color(0.95, 0.88, 0.74, 0.7), Color(INK, 0.5 if state == "normal" else 1.0), 8))
	name_edit.text_submitted.connect(func(_text: String) -> void: name_edit.release_focus())
	column.add_child(name_edit)
	column.add_child(_label("Gabe", PageStyle.TITLE_BOLD, 34, PageStyle.RUBRIC))
	var gifts: GridContainer = GridContainer.new()
	gifts.columns = 2
	gifts.add_theme_constant_override("h_separation", 12)
	gifts.add_theme_constant_override("v_separation", 10)
	column.add_child(gifts)
	for gift: Dictionary in Hero.GIFTS:
		var button: Button = UiStyle.button(gift["title"], 27)
		button.focus_mode = Control.FOCUS_ALL
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_stylebox_override("pressed", UiStyle.box(Color(0.48, 0.1, 0.06), UiStyle.GOLD, 9))
		button.pressed.connect(func() -> void:
			_hero.gift = gift["id"]
			_show_gift())
		gift_buttons.append(button)
		gifts.add_child(button)
	_gift_text = _label("", PageStyle.BODY, 25, INK)
	_gift_text.custom_minimum_size = Vector2(540, 64)
	column.add_child(_gift_text)
	column.add_child(_label("Die Gabe gilt ab dem nächsten neu begonnenen Buch.", PageStyle.SMALL, 21, INK))


func _build_deeds(parent: HBoxContainer) -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 14)
	parent.add_child(column)
	_rank = _label("", PageStyle.TITLE_BOLD, 32, INK)
	column.add_child(_rank)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	done_button = UiStyle.button("Fertig", 28)
	done_button.focus_mode = Control.FOCUS_ALL
	done_button.pressed.connect(close)
	column.add_child(done_button)


func _line(content: String, font: Font, size: int, color: Color) -> void:
	_list.add_child(_label(content, font, size, color))


static func _label(content: String, font: Font, size: int, color: Color) -> Label:
	var out: Label = UiStyle.label(font, size, color)
	out.text = content
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	return out
