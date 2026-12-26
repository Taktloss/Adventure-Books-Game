class_name WayMapPanel
extends CanvasLayer
## Handgezeichnete Karte der gelesenen Seiten. Was man nur vom Hörensagen kennt, ist ein Fragezeichen.

signal closed

const SHEET: Rect2 = Rect2(60, 40, 1480, 820)
const FIELD: Rect2 = Rect2(150, 170, 1300, 600)
## Ausschnitt, in dem die Karte zu sehen ist. Dicke Bücher sind breiter, dann lässt sie sich ziehen.
const WINDOW: Rect2 = Rect2(82, 160, 1436, 672)
## Bis zu so vielen Spalten passt das ganze Buch auf ein Blatt; darüber bekommt jede COLUMN Bildpunkte.
const FITTING: int = 24
const COLUMN: float = 112.0
## So viele Titel nennt text() höchstens.
const SPOKEN: int = 40

var done_button: Button

var _sheet: Control = Control.new()
var _story: Story
var _map: WayMap
var _here: String = ""
var _places: Dictionary = {}
var _summary: String = ""
var _known: Array[String] = []
var _rumours: Dictionary = {}
var _trails: Array[PackedStringArray] = []
var _field: Control = Control.new()
var _width: float = FIELD.size.x
var _shift: float = 0.0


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
	_field.position = WINDOW.position
	_field.size = WINDOW.size
	_field.clip_contents = true
	_field.draw.connect(_draw_field)
	_field.gui_input.connect(_on_field_input)
	_sheet.add_child(_field)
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
	var plan: Dictionary = WayMap.arrange(story)
	_places = plan["places"]
	_width = FIELD.size.x if plan["columns"] <= FITTING else plan["columns"] * COLUMN
	_known = map.seen(story)
	_rumours = map.rumours(story)
	_trails = map.trails(story)
	var all_endings: int = Achievements.ending_pages(story).size()
	_summary = "%d von %d Seiten gelesen, %d von %d Enden gefunden" % [_known.size(), story.pages.size(), endings, all_endings]
	_shift = 0.0
	scroll_by(_places[here].x * _width - FIELD.size.x / 2.0)
	_sheet.queue_redraw()
	_field.queue_redraw()
	show()


## Verschiebt den Ausschnitt; nur bei Büchern, die nicht auf ein Blatt passen.
func scroll_by(distance: float) -> void:
	var before: float = _shift
	_shift = clampf(_shift + distance, 0.0, _width - FIELD.size.x)
	if _shift != before:
		_field.queue_redraw()


func is_wide() -> bool:
	return _width > FIELD.size.x


func _on_field_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		scroll_by(-(event as InputEventMouseMotion).relative.x)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT]:
			scroll_by(-COLUMN * 2.0)
		elif event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT]:
			scroll_by(COLUMN * 2.0)


func close() -> void:
	if visible:
		done_button.release_focus()
		hide()
		closed.emit()


func text() -> String:
	var titles: PackedStringArray = []
	for page: String in _known.slice(-SPOKEN):
		titles.append(_story.page(page)["title"])
	return "Karte. %s. Du bist hier: %s. %s: %s." % [_summary, _story.page(_here)["title"],
		"Besucht" if _known.size() <= SPOKEN else "Zuletzt entdeckt", ", ".join(titles)]


func _place(page: String) -> Vector2:
	return FIELD.position - WINDOW.position + _places[page] * Vector2(_width, FIELD.size.y) - Vector2(_shift, 0)


func _is_in_view(page: String) -> bool:
	var x: float = _place(page).x
	return x > -90.0 and x < WINDOW.size.x + 90.0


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
	if is_wide():
		_sheet.draw_string(PageStyle.SMALL, Vector2(850, 118), "Ziehen, Mausrad oder ← → zeigt mehr", HORIZONTAL_ALIGNMENT_RIGHT, 500, 23, Color(PageStyle.INK, 0.8))


func _draw_field() -> void:
	if _story == null:
		return
	for to: String in _rumours:
		for from: String in _rumours[to]:
			_trail(from, to, Color(PageStyle.INK, 0.28), 2.0, 5.0, 11.0)
	var few: bool = _known.size() < 26
	for ends: PackedStringArray in _trails:
		_trail(ends[0], ends[1], Color(PageStyle.INK, 0.8 if few else 0.5), 3.4 if few else 2.4, 11.0, 8.0)
	for page: String in _rumours:
		if _is_in_view(page):
			_field.draw_circle(_place(page), 16.0, Color(0.80, 0.71, 0.55))
			_field.draw_string(PageStyle.HAND, _place(page) + Vector2(-30, 15), "?", HORIZONTAL_ALIGNMENT_CENTER, 60, 48, Color(PageStyle.INK, 0.6))
	for page: String in _known:
		if _is_in_view(page):
			_mark(page)


## Gestrichelter, leicht gebogener Weg.
func _trail(from: String, to: String, color: Color, width: float, dash: float, gap: float) -> void:
	var a: Vector2 = _place(from)
	var b: Vector2 = _place(to)
	var bend: float = (absi(hash(from + ">" + to)) % 100 / 100.0 - 0.5) * 0.22
	var middle: Vector2 = (a + b) * 0.5 + (b - a).orthogonal() * bend
	var walked: float = 0.0
	var before: Vector2 = a
	if maxf(a.x, b.x) < -30.0 or minf(a.x, b.x) > WINDOW.size.x + 30.0:
		return
	var steps: int = maxi(90, ceili(a.distance_to(b) / 14.0))
	var first: int = 1
	var last: int = steps
	if steps > 90: # weite Wege nur dort, wo man sie sieht (die Biegung verschiebt x um höchstens 40)
		var low: float = inverse_lerp(a.x, b.x, -200.0) if absf(b.x - a.x) > 1.0 else 0.0
		var high: float = inverse_lerp(a.x, b.x, WINDOW.size.x + 200.0) if absf(b.x - a.x) > 1.0 else 1.0
		first = clampi(floori(minf(low, high) * steps), 1, steps)
		last = clampi(ceili(maxf(low, high) * steps), 1, steps)
		var start: float = (first - 1) / float(steps)
		before = a.lerp(middle, start).lerp(middle.lerp(b, start), start)
		walked = before.distance_to(a)
	for step: int in range(first, last + 1):
		var t: float = step / float(steps)
		var at: Vector2 = a.lerp(middle, t).lerp(middle.lerp(b, t), t)
		walked += before.distance_to(at)
		if fmod(walked, dash + gap) < dash and at.distance_to(a) > 27.0 and at.distance_to(b) > 27.0:
			_field.draw_line(before, at, color, width, true)
		before = at


func _mark(page: String) -> void:
	var at: Vector2 = _place(page)
	var ending: String = _story.page(page)["ending"]
	var ink: Color = PageStyle.INK if ending == "" else (PageStyle.GREEN if ending == "victory" else PageStyle.RUBRIC)
	_field.draw_circle(at, 22.0, Color(0.90, 0.82, 0.66))
	_field.draw_arc(at, 22.0, 0.15, TAU + 0.05, 40, ink, 3.0, true)
	if ending != "":
		_field.draw_arc(at, 27.0, 0.0, TAU, 40, ink, 1.6, true)
	_field.draw_string(PageStyle.STRONG, at + Vector2(-22, 8), str(_story.page_number(page)), HORIZONTAL_ALIGNMENT_CENTER, 44, 23, ink)
	var width: float = clampf(FIELD.size.x / 9.0, 100.0, 144.0)
	var title: TextParagraph = PageStyle.paragraph(_story.page(page)["title"], PageStyle.SMALL, 18, width, HORIZONTAL_ALIGNMENT_CENTER)
	title.max_lines_visible = 2
	var corner: Vector2 = at + Vector2(-width / 2.0, 28)
	title.draw_outline(_field.get_canvas_item(), corner, 6, Color(0.86, 0.77, 0.61, 0.9))
	title.draw(_field.get_canvas_item(), corner, ink)
	if page == _here: # rote Stecknadel
		_field.draw_line(at + Vector2(13, -14), at + Vector2(25, -46), Color(0.15, 0.12, 0.1), 3.0, true)
		_field.draw_circle(at + Vector2(27, -51), 10.0, Color(0.62, 0.05, 0.04))
		_field.draw_circle(at + Vector2(24, -54), 3.0, Color(1.0, 0.7, 0.62))
