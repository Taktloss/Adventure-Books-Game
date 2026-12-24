class_name ComicPage
extends Control
## Eine Comicseite als ganzes Bild; die Entscheidungen sind Zeilen darin. Ohne Spielstand: Innenseite des Umschlags.

## Es blitzt: Donner hinterher.
signal flashed

const SIZE: Vector2i = Vector2i(1664, 2496)
const GLOW: Color = Color(0.62, 1.0, 0.36)
const FLASH_EVERY: Vector2 = Vector2(6.0, 12.0)
const MAX_PANELS: int = 6
## Zeichen für eine Probe.
const SYMBOL: String = "res://comics/wuerfel/kopf.png"
const PAPER: Color = Color(0.93, 0.89, 0.80)
const HOW_TO: Array[String] = [
	"Du bist die Figur im roten Umhang. Unten auf jeder Seite entscheidest du, wie es weitergeht: Klick auf eine Zeile im schwarzen Kasten oder drück 1 oder 2.",
	"Zu klein? Die rechte Maustaste oder Z holt die Lupe, das Mausrad stellt sie stärker.",
	"Lieber auf Deutsch? L öffnet das Lesefenster mit der ganzen Seite.",
	"Der Totenkopf an einer Zeile heißt: Hier entscheidet dein Wurf. Zeig darauf, dann siehst du, was du schaffen musst. Auf dem Würfel ist er die 20, sie gelingt immer und heilt dich.",
	"Links liegt immer die Seite, von der du kommst. Fallen deine Leben auf null, ist es vorbei.",
]

var option_rects: Array[Rect2] = []
var hovered: int = -1
## Bewegt sich etwas auf der Seite?
var alive: bool = false:
	set(value):
		alive = value
		_shader.set_shader_parameter("alive", 1.0 if value else 0.0)
		set_process(value)
var page_id: String = ""
## Probe je Zeile, "" = keine.
var tags: Array[String] = []

var _result: Dictionary = {}
var _box: Rect2

var _art: TextureRect = TextureRect.new()
var _patch: TextureRect = TextureRect.new()
var _marks: Control = Control.new()
var _buttons: Array[TextureRect] = []
var _shader: ShaderMaterial = ShaderMaterial.new()
var _taken: int = -1
var _symbol: Texture2D = load(SYMBOL) if ResourceLoader.exists(SYMBOL) else null
var _inside_cover: bool = false
var _title: String = ""
var _series: String = ""
var _has_flash: bool = false
var _clock: float = 0.0
var _next_flash: float = 0.0
var _flash: float = 0.0
var _impact: float = 0.0


func _init() -> void:
	size = SIZE
	_shader.shader = preload("res://scripts/ui/comic_page.gdshader")
	_art.material = _shader
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.size = SIZE
	add_child(_art)
	add_child(_patch)
	for _index: int in 2:
		_buttons.append(TextureRect.new())
		add_child(_buttons[-1])
	_marks.size = SIZE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)


func _ready() -> void:
	set_process(alive)


## taken: Nummer der Entscheidung, die von hier weiterführte (verlassene Seite), sonst -1.
func setup(state: GameState, taken: int = -1) -> void:
	_inside_cover = false
	page_id = state.page_id
	_taken = taken
	hovered = -1
	alive = false
	var page: Dictionary = state.page()
	var comic: Dictionary = page["comic"]
	option_rects.assign(comic["options"])
	_box = comic["box"]
	_result = state.pending.duplicate() if taken < 0 else {}
	tags.assign(option_rects.map(func(_rect: Rect2) -> String: return ""))
	if not _result.is_empty():
		_result["page"] = state.story.page_number(_result["to"])
		option_rects.assign([_box])
		tags.assign([""])
	elif taken < 0:
		var options: Array[Dictionary] = state.options()
		for index: int in mini(options.size(), tags.size()):
			tags[index] = _tag(state, options[index]["check"])
	_art.texture = PagePicture.shared_texture(page["illustration"])
	_shader.set_shader_parameter("tone", 0.72 if taken >= 0 else 1.0)
	var patch: Dictionary = state.comic_patch()
	_patch.texture = load(patch["picture"]) if not patch.is_empty() else null
	if not patch.is_empty():
		_patch.position = patch["at"]
	for index: int in 2:
		_buttons[index].visible = page["ending"] != ""
		if _buttons[index].visible:
			_buttons[index].texture = load(state.story.comic_picture(["neu_beginnen.png", "schliessen.png"][index]))
			_buttons[index].reset_size()
			_buttons[index].position = (option_rects[index].get_center() - _buttons[index].size / 2.0).round()
	_set_effects(comic)
	queue_redraw()
	_marks.queue_redraw()


## Innenseite des Umschlags mit einer kurzen Anleitung.
func setup_inside(story: Story) -> void:
	_inside_cover = true
	page_id = ""
	_title = story.title
	_series = story.subtitle.get_slice(" · ", 1).to_upper() # „US-Comic · Adventure Books #2“
	_taken = -1
	hovered = -1
	alive = false
	option_rects.clear()
	tags.clear()
	_result = {}
	_patch.texture = null
	for button: TextureRect in _buttons:
		button.hide()
	_art.texture = PagePicture.shared_texture(story.comic_cover())
	_shader.set_shader_parameter("tone", 0.17)
	_marks.queue_redraw()


func option_at(point: Vector2) -> int:
	for index: int in option_rects.size():
		if option_rects[index].has_point(point):
			return index
	return -1


func set_hovered(index: int) -> void:
	hovered = index
	_marks.queue_redraw()


## Die Seite liegt: Das lauteste Bild bebt kurz nach.
func hit() -> void:
	_impact = 1.0
	_next_flash = _clock + 1.2


func _set_effects(comic: Dictionary) -> void:
	var rects: PackedVector4Array = []
	var effects: PackedVector4Array = []
	var upper: PackedVector4Array = []
	var lower: PackedVector4Array = []
	_has_flash = false
	for index: int in MAX_PANELS:
		var panel: Dictionary = comic["panels"][index] if index < comic["panels"].size() else {"rect": Rect2(), "quad": PackedVector2Array(), "rain": 0.0, "flash": 0.0, "shake": 0.0}
		rects.append(_uv(panel["rect"]))
		var rect: Rect2 = panel["rect"]
		var quad: PackedVector2Array = panel["quad"]
		if quad.is_empty():
			quad = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
		var scaled: Array = Array(quad).map(func(corner: Vector2) -> Vector2: return corner / Vector2(SIZE))
		upper.append(Vector4(scaled[0].x, scaled[0].y, scaled[1].x, scaled[1].y))
		lower.append(Vector4(scaled[2].x, scaled[2].y, scaled[3].x, scaled[3].y))
		effects.append(Vector4(panel["rain"], panel["flash"], panel["shake"], 0.0))
		_has_flash = _has_flash or panel["flash"] > 0.0
	_shader.set_shader_parameter("panels", rects)
	_shader.set_shader_parameter("upper", upper)
	_shader.set_shader_parameter("lower", lower)
	_shader.set_shader_parameter("effects", effects)
	_shader.set_shader_parameter("count", mini(comic["panels"].size(), MAX_PANELS))
	_shader.set_shader_parameter("dry", _uv(comic["box"]))
	_flash = 0.0
	_impact = 0.0
	_push_time()


func _process(delta: float) -> void:
	_clock += delta
	_impact = move_toward(_impact, 0.0, delta / 0.7)
	_flash = maxf(_flash - delta * 2.2, 0.0)
	if _has_flash and _clock >= _next_flash:
		_next_flash = _clock + randf_range(FLASH_EVERY.x, FLASH_EVERY.y)
		_flash = 1.0
		flashed.emit()
	_push_time()


func _push_time() -> void:
	_shader.set_shader_parameter("clock", _clock)
	_shader.set_shader_parameter("flash", _flash * _flash)
	_shader.set_shader_parameter("impact", _impact)


static func _uv(rect: Rect2) -> Vector4:
	return Vector4(rect.position.x / SIZE.x, rect.position.y / SIZE.y, rect.size.x / SIZE.x, rect.size.y / SIZE.y)


func _draw_marks() -> void:
	if _inside_cover:
		_draw_how_to()
		return
	if _taken >= 0 and _taken < option_rects.size():
		_marks.draw_rect(option_rects[_taken], Color(GLOW, 0.16))
		_marks.draw_rect(option_rects[_taken], Color(GLOW, 0.8), false, 3.0)
	if not _result.is_empty():
		_draw_result()
	for index: int in tags.size():
		if tags[index] != "" and _symbol != null:
			var middle: Vector2 = option_rects[index].get_center()
			middle = Vector2(option_rects[index].position.x - 52.0, middle.y + (12.0 if index > 0 else -12.0))
			_marks.draw_circle(middle, 41.0, GLOW, true, -1.0, true)
			_marks.draw_texture_rect(_symbol, Rect2(middle - Vector2(37, 37), Vector2(74, 74)), false, Color(1.25, 1.25, 1.25))
	if hovered >= 0 and hovered < option_rects.size():
		if tags[hovered] != "":
			_draw_tag(tags[hovered])
		var rect: Rect2 = option_rects[hovered]
		_marks.draw_rect(rect, Color(GLOW, 0.20))
		for ring: int in 4:
			_marks.draw_rect(rect.grow(ring * 3.0), Color(GLOW, 0.95 - ring * 0.27), false, 4.0)


static func _tag(state: GameState, check: Dictionary) -> String:
	if check.is_empty():
		return ""
	var out: String = "%s %s gegen %d" % [GameState.attribute_name(check["attribute"]),
		GameState.signed(int(state.attributes.get(check["attribute"], 0))), check["dc"]]
	return out + ("   ·   misslingt: %s Leben" % GameState.signed(check["lose"]["hp"]) if check["lose"]["hp"] < 0 else "")


## Textkasten wie in den Bildern, gleich über den Entscheidungen.
func _draw_tag(text: String) -> void:
	var line: TextParagraph = PageStyle.paragraph(text, PageStyle.STRONG, 54, SIZE.x, HORIZONTAL_ALIGNMENT_LEFT)
	var extent: Vector2 = Vector2(line.get_line_width(0), line.get_size().y)
	var plate: Rect2 = Rect2(Vector2((SIZE.x - extent.x) / 2.0 - 30.0, _box.position.y - extent.y - 34.0), extent + Vector2(60, 20))
	_marks.draw_rect(plate.grow(5), Color.BLACK)
	_marks.draw_rect(plate, Color(0.93, 0.86, 0.70))
	line.draw(_marks.get_canvas_item(), plate.position + Vector2(30, 10), Color(0.08, 0.05, 0.04))


## Nach dem Wurf steht das Ergebnis über den Entscheidungen.
func _draw_result() -> void:
	var good: bool = _result["success"]
	var tone: Color = GLOW if good else Color(1.0, 0.30, 0.22)
	_marks.draw_rect(_box.grow(6), Color.BLACK)
	_marks.draw_rect(_box.grow(-4), Color(tone, 0.85), false, 5.0)
	var y: float = _box.position.y + 8.0
	y = _paragraph("%s gegen %d: %s" % [RightPage.result_line(_result), _result["dc"], "Geglückt!" if good else "Misslungen!"], PageStyle.STRONG, 62, y, tone)
	if _result["note"] != "":
		y = _paragraph(_result["note"], PageStyle.BODY, 46, y - 4.0, PAPER)
	_paragraph("→ Weiter auf Seite %d" % _result["page"], PageStyle.STRONG, 50, y - 2.0, PAPER)


func _draw_how_to() -> void:
	var frame: Rect2 = Rect2(110, 130, SIZE.x - 220, SIZE.y - 260)
	_marks.draw_rect(frame, Color(PAPER, 0.75), false, 5.0)
	_marks.draw_rect(frame.grow(-16), Color(PAPER, 0.35), false, 2.0)
	var y: float = 250.0
	y = _paragraph(_series, PageStyle.TITLE_BOLD, 74, y, GLOW) + 10.0
	y = _paragraph(_title, PageStyle.TITLE_BOLD, 128, y, PAPER) + 80.0
	for text: String in HOW_TO:
		y = _paragraph(text, PageStyle.BODY, 68, y, PAPER) + 60.0


func _paragraph(text: String, font: Font, size_px: int, y: float, color: Color) -> float:
	var out: TextParagraph = PageStyle.paragraph(text, font, size_px, SIZE.x - 420.0, HORIZONTAL_ALIGNMENT_CENTER)
	out.draw(_marks.get_canvas_item(), Vector2(210, y), color)
	return y + out.get_size().y
