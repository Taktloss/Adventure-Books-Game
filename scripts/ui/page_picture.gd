class_name PagePicture
extends Control
## Illustration einer Seite. Liegt neben <name>.png eine Schleife (<name>_loop.png und
## <name>_loop.json, siehe tools/animation_zu_schleife.py), läuft sie statt des Standbilds.

const FIELD: Vector2 = Vector2(880, 620)
## Lage von 16:9-Bildern und Schleifen im Feld.
const STRIP: Rect2 = Rect2(0, 62, 880, 495)

var _still: Texture2D
var _atlas: Texture2D
var _wide: bool = false
var _frames: int = 0
var _fps: float = 0.0
var _position: float = 0.0
var _name: String = ""
var _playing: bool = false

static var _wide_cache: Dictionary = {}
## Im Hintergrund geladene Bilder: Pfad -> Texture2D, null = lädt noch.
static var _prepared: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Godot schaltet _process beim Einhängen von selbst ein.
func _ready() -> void:
	set_process(_playing)


## Dieselbe Illustration noch einmal zu setzen, lässt eine laufende Schleife unberührt.
func setup(illustration: String) -> void:
	if illustration == _name and is_playing():
		return
	_name = illustration
	_still = null
	_atlas = null
	_wide = false
	material = null
	_set_playing(false)
	var path: String = Story.illustration_path(illustration)
	if Story.is_own_picture(illustration):
		_still = own_texture(illustration)
	elif not illustration.is_empty() and ResourceLoader.exists(path):
		_still = _texture(path)
	if _still != null and not Story.is_own_picture(illustration):
		_wide = _is_wide(path, _still)
		_load_loop(path.get_basename() + "_loop")
	queue_redraw()


## Lädt diese Illustrationen im Hintergrund und gibt früher vorgeladene wieder frei.
static func prepare(names: Array[String]) -> void:
	var wanted: Array[String] = []
	for illustration: String in names:
		if illustration.begins_with(Story.COMIC_DIR + "/"): # ganze Comicseite, liegt als Ressource im Spiel
			if not wanted.has(illustration) and ResourceLoader.exists(illustration):
				wanted.append(illustration)
			continue
		if illustration.is_empty() or Story.is_own_picture(illustration):
			continue
		var still: String = Story.illustration_path(illustration)
		for path: String in [still, still.get_basename() + "_loop.png"]:
			if not wanted.has(path) and ResourceLoader.exists(path):
				wanted.append(path)
	for path: String in _prepared.keys():
		if not wanted.has(path) and _collect(path):
			_prepared.erase(path)
	for path: String in wanted:
		if not _prepared.has(path) and ResourceLoader.load_threaded_request(path) == OK:
			_prepared[path] = null


## Holt ein fertig geladenes Bild ab; false = lädt noch.
static func _collect(path: String) -> bool:
	if _prepared[path] == null:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		_prepared[path] = ResourceLoader.load_threaded_get(path)
	return true


## Vor dem Beenden, sonst meldet Godot belegte Ressourcen.
static func forget_prepared() -> void:
	for path: String in _prepared:
		if _prepared[path] == null:
			ResourceLoader.load_threaded_get(path)
	_prepared.clear()


## Mitgeliefertes Bild, wenn möglich schon im Hintergrund geladen.
static func shared_texture(path: String) -> Texture2D:
	return _texture(path) if ResourceLoader.exists(path) else null


static func _texture(path: String) -> Texture2D:
	if _prepared.has(path):
		if _prepared[path] == null:
			_prepared[path] = ResourceLoader.load_threaded_get(path)
		if _prepared[path] != null:
			return _prepared[path]
	return load(path) as Texture2D


## Bild aus dem Ordner eines eigenen Buches; null, wenn es fehlt oder unbrauchbar ist.
static func own_texture(path: String) -> Texture2D:
	if not FileAccess.file_exists(path):
		return null
	var decoded: Dictionary = BookImages.decode(FileAccess.get_file_as_bytes(path), Abook.MAX_PICTURE_SIDE,
		Abook.MAX_PICTURE_SIDE * Abook.MAX_PICTURE_SIDE, true)
	if decoded["error"] != "":
		return null
	var image: Image = decoded["image"]
	if image.get_size() != Vector2i(FIELD): # region() rechnet in den Maßen des Feldes
		image.resize(int(FIELD.x), int(FIELD.y), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


func has_picture() -> bool:
	return _still != null


func is_playing() -> bool:
	return _playing


func position_in_loop() -> float:
	return _position


## Hält die Schleife an; das letzte Bild bleibt stehen.
func stop() -> void:
	_set_playing(false)


func _set_playing(playing: bool) -> void:
	_playing = playing
	set_process(playing)


## Sichtbarer Ausschnitt des Feldes: Breitbilder haben oben und unten sonst nur Luft.
func region() -> Rect2:
	return STRIP if _wide else Rect2(Vector2.ZERO, FIELD)


func _process(delta: float) -> void:
	_position = fmod(_position + delta * _fps, _frames)
	(material as ShaderMaterial).set_shader_parameter("position", _position)


func _draw() -> void:
	var area: Rect2 = Rect2(Vector2.ZERO, size)
	if _atlas != null:
		draw_texture_rect(_atlas, area, false)
	elif _still != null:
		draw_texture_rect_region(_still, area, region())


func _load_loop(base: String) -> void:
	if not ResourceLoader.exists(base + ".png") or not FileAccess.file_exists(base + ".json"):
		return
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(base + ".json")) != OK or not json.data is Dictionary:
		return
	var info: Dictionary = json.data
	for key: String in ["frames", "columns", "rows", "fps"]:
		if not info.get(key) is float or info[key] <= 0.0:
			return
	var atlas: Texture2D = _texture(base + ".png")
	var cells: Vector2i = Vector2i(int(info["columns"]), int(info["rows"]))
	if atlas == null or cells.x < 1 or cells.y < 1 or int(info["frames"]) < 1 or int(info["frames"]) > cells.x * cells.y \
			or Vector2i(atlas.get_size()) % cells != Vector2i.ZERO:
		return
	_atlas = atlas
	_wide = true
	_frames = int(info["frames"])
	_fps = info["fps"]
	_position = 0.0
	var shader: ShaderMaterial = ShaderMaterial.new()
	shader.shader = preload("res://scripts/ui/page_picture.gdshader")
	shader.set_shader_parameter("atlas", atlas)
	shader.set_shader_parameter("cells", Vector2(cells))
	shader.set_shader_parameter("frames", float(_frames))
	shader.set_shader_parameter("position", 0.0)
	material = shader
	_set_playing(true)


static func _is_wide(path: String, texture: Texture2D) -> bool:
	if not _wide_cache.has(path):
		var image: Image = texture.get_image()
		var used: Rect2i = image.get_used_rect() if image != null else Rect2i()
		_wide_cache[path] = Vector2(texture.get_size()) == FIELD and used.has_area() \
			and used.position.y >= int(STRIP.position.y) and used.end.y <= int(STRIP.end.y)
	return _wide_cache[path]
