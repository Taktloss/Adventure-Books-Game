class_name AchievementsMenu
extends CanvasLayer
## Übersicht im Hauptmenü: links die Bücher mit gefundenen Enden, rechts die Erfolge.
## Nicht gefundene Enden und geheime Erfolge bleiben verdeckt.

signal closed

var done_button: Button

var _summary: Label
var _books: VBoxContainer
var _list: VBoxContainer
var _scrolls: Array[ScrollContainer] = []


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
	panel.custom_minimum_size = Vector2(1400, 820)
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.WOOD, Color(UiStyle.GOLD, 0.7), 28))
	center.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title: Label = UiStyle.label(PageStyle.TITLE_BOLD, 46, UiStyle.GOLD)
	title.text = "Erfolge"
	column.add_child(title)
	_summary = UiStyle.label(PageStyle.SMALL, 26, UiStyle.CREAM)
	column.add_child(_summary)
	var halves: HBoxContainer = HBoxContainer.new()
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	halves.add_theme_constant_override("separation", 32)
	column.add_child(halves)
	_books = _half(halves)
	_list = _half(halves)
	done_button = UiStyle.button("Fertig", 28)
	done_button.focus_mode = Control.FOCUS_ALL
	done_button.pressed.connect(close)
	column.add_child(done_button)
	hide()


func open(achievements: Achievements, bundled: Array[Story], all_open: bool, comics: Array[Story] = []) -> void:
	for box: VBoxContainer in [_books, _list]:
		for child: Node in box.get_children():
			box.remove_child(child)
			child.queue_free()
	for story: Story in bundled:
		_add_book(achievements, story, null if all_open else achievements.locked_by(story, bundled))
	for story: Story in comics:
		_add_book(achievements, story, null)
	var entries: Array[Dictionary] = Achievements.all_of(bundled + comics)
	var count: int = 0
	for entry: Dictionary in entries:
		var done: bool = achievements.earned.has(entry["id"])
		count += int(done)
		_line(_list, ("◆  " if done else "◇  ") + entry["title"], PageStyle.TITLE_BOLD, 28, UiStyle.GOLD if done else _pale())
		_line(_list, entry["text"] if done or not entry.get("secret", false) else "Geheim", PageStyle.BODY, 24,
			UiStyle.CREAM if done else _pale(), 14)
	_summary.text = "%d von %d erreicht" % [count, entries.size()]
	for scroll: ScrollContainer in _scrolls:
		scroll.scroll_vertical = 0
	show()


func close() -> void:
	if visible:
		done_button.release_focus()
		hide()
		closed.emit()


func scroll_by(direction: int) -> void:
	for scroll: ScrollContainer in _scrolls:
		scroll.scroll_vertical += 90 * direction


func text() -> String:
	var parts: PackedStringArray = [_summary.text]
	for box: VBoxContainer in [_books, _list]:
		for child: Node in box.get_children():
			parts.append((child as MarginContainer).get_child(0).text)
	return "\n".join(parts)


func _add_book(achievements: Achievements, story: Story, needed: Story) -> void:
	var pages: Array[String] = Achievements.ending_pages(story)
	var found: Array = achievements.found_endings(story)
	_line(_books, story.title, PageStyle.TITLE_BOLD, 30, _pale() if needed != null else UiStyle.GOLD)
	if needed != null:
		_line(_books, "Versiegelt. Erreiche ein Ende in „%s“." % needed.title, PageStyle.BODY, 24, _pale(), 16)
		return
	var names: PackedStringArray = []
	for page: String in pages:
		if found.has(page):
			names.append(story.page(page)["title"])
	_line(_books, "%d von %d Enden gefunden%s" % [found.size(), pages.size(), ": " + ", ".join(names) if not names.is_empty() else ""],
		PageStyle.BODY, 24, UiStyle.CREAM, 16)


func _half(parent: HBoxContainer) -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	_scrolls.append(scroll)
	var out: VBoxContainer = VBoxContainer.new()
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_theme_constant_override("separation", 0)
	scroll.add_child(out)
	return out


static func _pale() -> Color:
	return Color(UiStyle.CREAM, 0.62)


static func _line(parent: VBoxContainer, content: String, font: Font, size: int, color: Color, below: int = 0) -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_bottom", below)
	margin.add_theme_constant_override("margin_right", 14)
	var label: Label = UiStyle.label(font, size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.text = content
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(label)
	parent.add_child(margin)
