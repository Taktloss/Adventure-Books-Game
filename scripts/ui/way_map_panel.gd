class_name WayMapPanel
extends CanvasLayer
## Handgezeichnete Karte der gelesenen Seiten. Was man nur vom Hörensagen kennt, ist ein Fragezeichen.

signal closed

const SHEET: Rect2 = Rect2(60, 40, 1480, 820)
const FIELD: Rect2 = Rect2(150, 170, 1300, 600)

var done_button: Button

var _sheet: Control = Control.new()
var _story: Story
var _map: WayMap
var _here: String = ""
var _places: Dictionary = {}
var _summary: String = ""


func _init() -> void:
	layer = 6
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiStyle.make_theme()
	add_child(root)
	var back: ColorRect = ColorRect.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.color = Color(0, 0, 0, 0.55)
	root.add_child(back)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	_sheet.custom_minimum_size = Vector2(1600, 900)
	_sheet.draw.connect(_draw_map)
	center.add_child(_sheet)
	done_button = UiStyle.button("Fertig", 26)
	done_button.focus_mode = Control.FOCUS_ALL
	done_button.pressed.connect(close)
	done_button.position = Vector2(1380, 60)
	done_button.custom_minimum_size.x = 110
	_sheet.add_child(done_button)
	hide()


func open(story: Story, map: WayMap, here: String, endings: int) -> void:
	_story = story
	_map = map
	_here = here
	_places = WayMap.layout(story)
	var all_endings: int = Achievements.ending_pages(story).size()
	_summary = "%d von %d Seiten gelesen, %d von %d Enden gefunden" % [map.seen(story).size(), story.pages.size(), endings, all_endings]
	_sheet.queue_redraw()
	show()


func close() -> void:
	if visible:
		done_button.release_focus()
		hide()
		closed.emit()


func text() -> String:
	var titles: PackedStringArray = []
	for page: String in _map.seen(_story):
		titles.append(_story.page(page)["title"])
	return "Karte. %s. Du bist hier: %s. Besucht: %s." % [_summary, _story.page(_here)["title"], ", ".join(titles)]


func _place(page: String) -> Vector2:
	return FIELD.position + _places[page] * FIELD.size


func _draw_map() -> void:
	if _story == null:
		return
	var paper: Texture2D = preload("res://assets/textures/sheet_a.jpg")
	_sheet.draw_rect(Rect2(SHEET.position + Vector2(10, 14), SHEET.size), Color(0, 0, 0, 0.5))
	_sheet.draw_texture_rect(paper, SHEET, false, Color(0.93, 0.86, 0.74))
	for step: int in 3:
		_sheet.draw_rect(SHEET.grow(-16.0 - step * 5.0), Color(PageStyle.INK, 0.55 if step != 1 else 0.2), false, 2.0)
	_sheet.draw_string(PageStyle.TITLE_BOLD, Vector2(110, 118), _story.title, HORIZONTAL_ALIGNMENT_LEFT, 1200, 46, PageStyle.RUBRIC)
	_sheet.draw_string(PageStyle.BODY, Vector2(112, 152), _summary, HORIZONTAL_ALIGNMENT_LEFT, 1200, 25, PageStyle.INK)
	var known: Array[String] = _map.seen(_story)
	var rumours: Dictionary = _map.rumours(_story)
	for to: String in rumours:
		for from: String in rumours[to]:
			_trail(from, to, Color(PageStyle.INK, 0.28), 2.0, 5.0, 11.0)
	for from: String in known:
		for to: String in known:
			if _map.walked(_story, from, to):
				_trail(from, to, Color(PageStyle.INK, 0.8 if known.size() < 26 else 0.5), 3.4 if known.size() < 26 else 2.4, 11.0, 8.0)
	for page: String in rumours:
		_sheet.draw_circle(_place(page), 16.0, Color(0.80, 0.71, 0.55))
		_sheet.draw_string(PageStyle.HAND, _place(page) + Vector2(-30, 15), "?", HORIZONTAL_ALIGNMENT_CENTER, 60, 48, Color(PageStyle.INK, 0.6))
	for page: String in known:
		_mark(page)


## Gestrichelter, leicht gebogener Weg.
func _trail(from: String, to: String, color: Color, width: float, dash: float, gap: float) -> void:
	var a: Vector2 = _place(from)
	var b: Vector2 = _place(to)
	var bend: float = (absi(hash(from + ">" + to)) % 100 / 100.0 - 0.5) * 0.22
	var middle: Vector2 = (a + b) * 0.5 + (b - a).orthogonal() * bend
	var walked: float = 0.0
	var before: Vector2 = a
	const STEPS: int = 90
	for step: int in range(1, STEPS + 1):
		var t: float = step / float(STEPS)
		var at: Vector2 = a.lerp(middle, t).lerp(middle.lerp(b, t), t)
		walked += before.distance_to(at)
		if fmod(walked, dash + gap) < dash and at.distance_to(a) > 27.0 and at.distance_to(b) > 27.0:
			_sheet.draw_line(before, at, color, width, true)
		before = at


func _mark(page: String) -> void:
	var at: Vector2 = _place(page)
	var ending: String = _story.page(page)["ending"]
	var ink: Color = PageStyle.INK if ending == "" else (PageStyle.GREEN if ending == "victory" else PageStyle.RUBRIC)
	_sheet.draw_circle(at, 22.0, Color(0.90, 0.82, 0.66))
	_sheet.draw_arc(at, 22.0, 0.15, TAU + 0.05, 40, ink, 3.0, true)
	if ending != "":
		_sheet.draw_arc(at, 27.0, 0.0, TAU, 40, ink, 1.6, true)
	_sheet.draw_string(PageStyle.STRONG, at + Vector2(-22, 8), str(_story.page_number(page)), HORIZONTAL_ALIGNMENT_CENTER, 44, 23, ink)
	var width: float = clampf(FIELD.size.x / 9.0, 100.0, 144.0)
	var title: TextParagraph = PageStyle.paragraph(_story.page(page)["title"], PageStyle.SMALL, 18, width, HORIZONTAL_ALIGNMENT_CENTER)
	title.max_lines_visible = 2
	var corner: Vector2 = at + Vector2(-width / 2.0, 28)
	title.draw_outline(_sheet.get_canvas_item(), corner, 6, Color(0.86, 0.77, 0.61, 0.9))
	title.draw(_sheet.get_canvas_item(), corner, ink)
	if page == _here: # rote Stecknadel
		_sheet.draw_line(at + Vector2(13, -14), at + Vector2(25, -46), Color(0.15, 0.12, 0.1), 3.0, true)
		_sheet.draw_circle(at + Vector2(27, -51), 10.0, Color(0.62, 0.05, 0.04))
		_sheet.draw_circle(at + Vector2(24, -54), 3.0, Color(1.0, 0.7, 0.62))
