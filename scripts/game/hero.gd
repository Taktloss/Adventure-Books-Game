class_name Hero
extends RefCounted
## Der eigene Held (<Basis>/held.json): Name, Porträt und eine Gabe, die in jedem Buch gilt.
## Rang, Narben und Ehrenzeichen ergeben sich aus den gefundenen Enden und stehen deshalb nicht in der Datei.

const FILE: String = "held.json"
const VERSION: int = 1
const MAX_NAME: int = 16
const GIFTS: Array[Dictionary] = [
	{"id": "", "title": "Keine", "text": "Du liest die Bücher, wie sie geschrieben sind."},
	{"id": "zaeh", "title": "Zäh", "text": "Zwei Lebenspunkte mehr in jedem Buch."},
	{"id": "vielseitig", "title": "Vielseitig", "text": "Deine schwächste Eigenschaft ist um eins besser."},
	{"id": "glueck", "title": "Glückskind", "text": "Einmal in jedem Durchgang darfst du eine misslungene Probe wiederholen."},
]
const EXTRA_HP: int = 2
## Bild und Ausschnitt (Mitte x, y und Kantenlänge in Bildpunkten).
const PORTRAITS: Array = [["magistrate", 428, 212, 230], ["old_gravedigger", 441, 238, 240], ["star_setter", 362, 312, 230], ["witch", 470, 246, 240],
	["knight", 484, 330, 220], ["memory_stool", 285, 288, 220], ["listening_king", 419, 236, 240], ["first_in_line", 468, 290, 200],
	["wolf", 335, 190, 250], ["brass_owl", 457, 168, 320]]
## Ab so vielen gefundenen Enden.
const RANKS: Array = [[0, "Unbeschriebenes Blatt"], [1, "Leseratte"], [4, "Seitenwanderer"], [9, "Abenteurerseele"], [16, "Veteran der Kapitel"], [26, "Legende der Taverne"]]
const MARKS: Dictionary = {"victory": "Ehrenzeichen", "death": "Narbe", "madness": "Schatten", "neutral": "Erinnerung"}

var name: String = ""
var portrait: int = 0
var gift: String = ""

var _path: String
var _saves: SaveManager


func _init(base_dir: String, saves: SaveManager) -> void:
	_path = base_dir.path_join(FILE)
	_saves = saves
	var data: Variant = SaveManager.read_json(_path)
	if data == null:
		return
	if not data is Dictionary or data.get("version") != float(VERSION) or not data.get("name") is String \
			or not data.get("portrait") is float or not data.get("gift") is String or not is_gift(data["gift"]):
		saves.set_aside(_path)
		return
	name = clean_name(data["name"])
	portrait = posmod(int(data["portrait"]), PORTRAITS.size())
	gift = data["gift"]


func save() -> bool:
	return _saves.write_json(_path, {"version": VERSION, "name": name, "portrait": portrait, "gift": gift})


## Was ein neuer Durchgang vom Helden mitbekommt; {} = Buch wie geschrieben. Comichefte kennen keine Werte.
func for_book(story: Story) -> Dictionary:
	return {"name": name, "gift": gift} if (name != "" or gift != "") and not story.comic else {}


static func is_gift(id: String) -> bool:
	return GIFTS.any(func(entry: Dictionary) -> bool: return entry["id"] == id)


static func clean_name(raw: String) -> String:
	var out: String = ""
	for letter: String in raw.strip_edges().left(MAX_NAME):
		if letter.unicode_at(0) >= 32:
			out += letter
	return out.strip_edges()


static func rank(endings: int) -> String:
	var out: String = ""
	for entry: Array in RANKS:
		if endings >= entry[0]:
			out = entry[1]
	return out


## Je gefundenem Ende {kind, text}, Bücher in Tischreihenfolge.
static func marks(achievements: Achievements, stories: Array[Story]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for story: Story in stories:
		for page: String in achievements.found_endings(story):
			var kind: String = story.page(page)["ending"]
			out.append({"kind": kind, "text": "%s: %s (%s)" % [MARKS[kind], story.page(page)["title"], story.title]})
	return out


static func portrait_texture(index: int) -> Texture2D:
	var entry: Array = PORTRAITS[posmod(index, PORTRAITS.size())]
	var out: AtlasTexture = AtlasTexture.new()
	out.atlas = load(Story.illustration_path(entry[0]))
	out.region = Rect2(entry[1] - entry[3] / 2.0, entry[2] - entry[3] / 2.0, entry[3], entry[3])
	return out
