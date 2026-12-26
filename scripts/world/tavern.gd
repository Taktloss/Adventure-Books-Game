class_name Tavern
extends Node3D
## Tavernentisch mit Abenteuerbuechern. Einzige Schnittstelle der 3D-Welt.
##
## Alle awaitbaren Funktionen kehren immer zurueck. close_book() darf jederzeit
## gerufen werden: laufendes Aufschlagen, Blaettern oder Wuerfeln wird dann im
## Zeitraffer beendet und das Buch danach zugeklappt.

signal sfx(name: String)
signal outside(levels: Dictionary) ## Wetter: Schleife -> Lautstaerke
signal arrived ## die Kamera steht wieder

## TITLE ist der weite Blick in den Schankraum hinter dem Hauptmenue.
enum View { MENU, READ, DICE, TITLE }

const READ_POS := Vector3(0.0, 0.0, 2.4)
const DIE_POS := Vector3(1.60, 0.0, 2.55)
const FOV := 34.0
const TITLE_POSE := [Vector3(0.0, 2.9, 8.2), 14.0] ## Ort und Neigung in Grad
const ZOOM_SECONDS := 2.1
const PAGE_GLOW := 0.40
## Lesestimmungen. Lichter: [Faktor auf die Staerke, Farbe]; candle zusaetzlich Faktor der Lesekerze.
## page: [Shaderwert der Seiten, Farbe ihres Eigenlichts]; water: Schwanken, Nebel, blaue Flammen.
const MOODS := {
	"deep": {"key": [0.55, Color(0.55, 0.88, 0.86)], "read": [1.04, Color(0.80, 0.98, 0.90)], "ambient": Color(0.36, 0.60, 0.58),
			"candle": [0.42, Color(0.45, 0.78, 1.0), 0.5], "fire": [0.25, Color(0.40, 0.80, 0.72)], "moon": [1.4, Color(0.35, 0.80, 0.85)],
			"cone": 34.0, "water": 1.0, "page": ["damp", Color(0.86, 0.94, 0.80)]},
	"flesh": {"key": [0.10, Color(1.0, 0.66, 0.42)], "read": [0.98, Color(1.0, 0.76, 0.54)], "ambient": Color(0.34, 0.17, 0.11),
			"candle": [0.55, Color(1.0, 0.56, 0.28), 1.1], "fire": [0.30, Color(1.0, 0.40, 0.20)], "moon": [0.1, Color(0.4, 0.3, 0.5)],
			"cone": 21.0, "water": 0.0, "page": ["skin", Color(1.0, 0.82, 0.64)]},
	# Sturmnacht mit neutralem Leselicht, damit die Druckfarben stimmen
	"comic": {"key": [0.40, Color(0.72, 0.82, 1.0)], "read": [0.86, Color(1.0, 0.96, 0.90)], "ambient": Color(0.38, 0.46, 0.56),
			"candle": [0.50, Color(0.55, 1.0, 0.45), 0.8], "fire": [0.45, Color(0.70, 1.0, 0.50)], "moon": [1.8, Color(0.50, 0.70, 1.0)],
			"cone": 34.0, "water": 0.0, "page": ["damp", Color(1.0, 0.97, 0.92)]},
}
const FOG_COLOR := Color(0.44, 0.40, 0.37) # Raumlicht auf dem Rauch
const BRISK := 1.25 ## Zuklappen: Deckel nach 1,1 s, Tisch nach 2,2 s
const HURRY := 1.9          ## Tempo beim Zuklappen nach einem Abbruch

var _books: Array[Book3D] = []
var _slots: Array[Transform3D] = []
var _hover: Array[float] = []
var _shake: Array[float] = []
var _hovered := -1
var _open := -1
var _reading := false      ## Buch liegt offen, page_at() ist gueltig
var _busy := false         ## eine Buchanimation laeuft
var _rolling := false
var _tempo := 1.0          ## Einstellung: Tempo der Animationen
var _sway := true          ## Einstellung: Kamera atmet am Tisch
var _speed := 1.0          ## >1: Zeitraffer beim Abbrechen
var _shown: Array[Texture2D] = [null, null]

var _camera: Camera3D
var _attributes: CameraAttributesPractical
var _set: TavernSet
var _die: DieD20
var _die_scale := 0.0
var _view := View.MENU
var _home := View.MENU      ## wohin die Kamera ohne offenes Buch gehoert
var _wide := 0.0            ## 1 = weiter Blick, 0 = am Tisch oder Buch
var _wide_from := 0.0
var _view_t := 1.0
var _view_time := 1.0
var _from := Transform3D.IDENTITY
var _light_mix := 0.0
var _grade: ShaderMaterial
var _pull := 0.0            ## Kamera weicht beim Blaettern etwas zurueck
var _poses: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY]
var _fit_size := Vector2.ZERO
var _clock := 0.0
var _warmed := false
var _veiled := false        ## Ladebild steht davor, unveil() deckt nach und nach auf
var _quick := true          ## das letzte Bild beim Aufdecken ging schnell
var _mood := 0.0            ## 0 = Tavernenlicht, 1 = "deep"
var _mood_goal := 0.0
var _damp := 0.0            ## zuletzt an die Seiten uebergebene Staerke
var _mood_name := ""
var _keepsakes := KeepsakeTable.new()
var _fog := TableFog.new()
var _dark := 0.0            ## 1 = alle Lichter fast erloschen
var _after: Dictionary = {} ## Buchindex -> Aftermath
var _idle := 0.0            ## Ruhe im Menue, fuer die seltene Regung
var _stir_at := 0.0
var _stir_t := -1.0
var _stir_kind := 0


func _ready() -> void:
	_set = TavernSet.new()
	add_child(_set)
	_set.weather.heard.connect(func(sound: String) -> void: sfx.emit(sound))
	_set.weather.shifted.connect(func(levels: Dictionary) -> void: outside.emit(levels))
	add_child(_keepsakes)
	add_child(_fog)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.near = 0.08
	_camera.far = 40.0
	_attributes = CameraAttributesPractical.new()
	_attributes.dof_blur_far_enabled = true
	_attributes.dof_blur_amount = 0.09
	_camera.attributes = _attributes
	add_child(_camera)
	_camera.make_current()
	_die = DieD20.new()
	_die.visible = false
	add_child(_die)
	# Vignette und Korn liegen unter der Bedienoberflaeche
	var layer := CanvasLayer.new()
	layer.layer = -10
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade = ShaderMaterial.new()
	_grade.shader = preload("res://shaders/grade.gdshader")
	rect.material = _grade
	layer.add_child(rect)
	_refit()
	_camera.transform = _poses[View.MENU]


func _exit_tree() -> void:
	WorldMaterials.clear()
	Book3D.clear_cache()


# --- Vertrag ---------------------------------------------------------------

## Vor dem Einhaengen in den Baum: Es wird erst gezeichnet, was unveil() freigibt.
func veil() -> void:
	_veiled = true


## Zeigt die Kulisse Material fuer Material, damit das Uebersetzen der Shader nicht in einem einzigen
## Bild passiert. progress bekommt Werte von 0 bis 1.
func unveil(progress: Callable) -> void:
	var env := _set.environment
	var effects: Array[String] = []
	for effect: String in ["glow_enabled", "ssao_enabled", "ssr_enabled", "ssil_enabled", "sdfgi_enabled", "volumetric_fog_enabled"]:
		if env.get(effect):
			effects.append(effect)
			env.set(effect, false)
	var groups := {} # Shader oder Material -> Teile
	for node: VisualInstance3D in find_children("*", "VisualInstance3D", true, false):
		if node is Light3D:
			continue
		var key: Variant = _look_of(node)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(node)
		RenderingServer.instance_set_visible(node.get_instance(), false)
	var steps := groups.size() + effects.size() + 2
	var done := 0
	for flat: bool in [true, false]: # erst Menues und Buchseiten, dann der leere Raum
		get_viewport().disable_3d = flat
		done += 1
		await _timed_frame()
		progress.call(float(done) / steps)
	for key: Variant in groups:
		for node: Variant in groups[key]:
			if is_instance_valid(node):
				RenderingServer.instance_set_visible(node.get_instance(), node.is_visible_in_tree())
		done += 1
		if not _quick or done % 4 == 0: # vom letzten Mal bekannte Shader gehen zu viert
			await _timed_frame()
			progress.call(float(done) / steps)
	for effect in effects:
		env.set(effect, true)
		done += 1
		await _timed_frame()
		progress.call(float(done) / steps)
	_veiled = false
	for i in 6: # die seltenen Stuecke aus _warm_up
		await get_tree().process_frame


func _timed_frame() -> void:
	var from := Time.get_ticks_msec()
	await get_tree().process_frame
	await get_tree().process_frame
	_quick = Time.get_ticks_msec() - from < 120


static func _look_of(node: VisualInstance3D) -> Variant:
	var mat: Material = null
	if node is GeometryInstance3D:
		mat = node.material_override
	if mat == null and node is MeshInstance3D and node.mesh and node.mesh.get_surface_count() > 0:
		mat = node.get_active_material(0)
	if mat is ShaderMaterial:
		return mat.shader
	return mat if mat else node.get_class()


func setup_books(infos: Array[Dictionary]) -> void:
	for b in _books:
		b.queue_free()
	_books.clear()
	_slots.clear()
	_hover.clear()
	_shake.clear()
	_hovered = -1
	_open = -1
	_reading = false
	for a: Aftermath in _after.values():
		a.queue_free()
	_after.clear()
	_set.set_wet_places([] as Array[Vector4])
	var places := _places(infos)
	for i in infos.size():
		var book: Book3D = Booklet3D.new() if infos[i].get("comic", false) else Book3D.new()
		add_child(book)
		book.setup(infos[i])
		var p: Vector4 = places[i] # x, z, Drehung in Grad, Groesse
		var turned := Basis(Vector3.UP, deg_to_rad(p.z)).scaled(Vector3.ONE * p.w)
		_slots.append(Transform3D(turned, Vector3(p.x, 0.0, p.y) - turned * Book3D.CLOSED_CENTER))
		book.transform = _slots[i]
		_books.append(book)
		_hover.append(0.0)
		_shake.append(0.0)
	_fit_size = Vector2.ZERO
	_refit()
	if not _warmed:
		_warmed = true
		_warm_up()


## Alles Seltene einmal unauffaellig zeichnen lassen, solange das Spiel noch laedt.
func _warm_up() -> void:
	var warm := Book3D.warm_up()
	add_child(warm)
	warm.position = Vector3(0.0, 0.012, 1.6)
	_set.warm_mist(true)
	while _veiled:
		await get_tree().process_frame
	for i in 4:
		await get_tree().process_frame
	_set.warm_mist(false)
	warm.queue_free()


## Plaetze auf dem Tisch. Das erste spielbare Buch liegt vorn in der Mitte, die
## uebrigen der Reihe nach daneben und dahinter.
static func _places(infos: Array[Dictionary]) -> Array[Vector4]:
	var last := infos.size() - 1
	if last == 7 and infos.slice(5).all(func(info: Dictionary) -> bool: return info.get("extra", false)): # hintere Reihe zu fuenft
		var books := _places(infos.slice(0, 5))
		for i in books.size():
			if books[i].y < -1.0:
				books[i] = Vector4(1.46 * signf(books[i].x), -1.42, books[i].z, 0.64)
		return books + ([Vector4(-0.74, -1.40, -4.0, 0.62), Vector4(0.0, -1.42, 2.0, 0.62), Vector4(0.74, -1.40, 5.0, 0.62)] as Array[Vector4])
	if last == 6 and infos[5].get("extra", false) and infos[6].get("extra", false): # hintere Reihe zu viert
		var books := _places(infos.slice(0, 5))
		for i in books.size():
			if books[i].y < -1.0:
				books[i] = Vector4(1.33 * signf(books[i].x), -1.42, books[i].z, 0.74)
		return books + ([Vector4(-0.44, -1.40, -5.0, 0.70), Vector4(0.45, -1.42, 3.0, 0.74)] as Array[Vector4])
	if last == 5 and infos[last].get("extra", false): # Heft oder geheimes Buch hinten zwischen den Buechern
		var books := _places(infos.slice(0, last))
		for i in books.size():
			if books[i].y < -1.0:
				books[i] = Vector4(1.17 * signf(books[i].x), books[i].y, books[i].z, 0.92)
		books.append(Vector4(0.0, -1.40, -7.0, 0.84))
		return books
	var hero := 0
	for i in infos.size():
		if not bool(infos[i].get("sealed", false)):
			hero = i
			break
	var free: Array[Vector4] = []
	var front := Vector4(0.0, 0.10, 2.5, 1.0)
	match infos.size():
		0, 1: pass
		2:
			front = Vector4(-0.86, 0.10, 3.0, 1.0)
			free = [Vector4(0.86, 0.15, -4.0, 1.0)]
		3: free = [Vector4(-1.72, 0.20, -1.0, 1.0), Vector4(1.72, 0.20, -5.0, 1.0)]
		_:
			front = Vector4(0.0, 0.66, 1.5, 1.10)
			free = [Vector4(-1.62, 0.44, 5.0, 1.0), Vector4(1.62, 0.44, -5.0, 1.0),
					Vector4(-0.76, -1.46, 3.5, 1.0), Vector4(0.80, -1.46, -4.0, 1.0)]
			for i in infos.size() - 5: # mehr als vorgesehen: weitere Reihe dahinter
				free.append(Vector4((i - 1) * 1.6, -3.0, 0.0, 1.0))
	var out: Array[Vector4] = []
	for i in infos.size():
		out.append(front if i == hero else free.pop_front())
	return out


func book_at(screen_pos: Vector2) -> int:
	if _open >= 0 or not _camera:
		return -1
	var o := _camera.project_ray_origin(screen_pos)
	var d := _camera.project_ray_normal(screen_pos)
	var best := INF
	var found := -1
	for i in _books.size():
		# Ruhelage und angehobene Lage pruefen, damit Hover nicht flattert
		var t := minf(_books[i].hit_closed(o, d, global_transform * _slots[i]),
				_books[i].hit_closed(o, d, _books[i].global_transform))
		if t < best:
			best = t
			found = i
	return found


## Andenken auf dem Tisch; lit = die davon, die leuchten.
func set_keepsakes(ids: Array[String], lit: Array[String]) -> void:
	_keepsakes.show_items(ids)
	_keepsakes.set_lit(lit)


## "" = dort liegt keines. Buecher gehen vor.
func keepsake_at(screen_pos: Vector2) -> String:
	if _open >= 0 or not _camera or book_at(screen_pos) >= 0:
		return ""
	return _keepsakes.item_at(_camera.project_ray_origin(screen_pos), _camera.project_ray_normal(screen_pos))


func set_keepsake_hovered(id: String) -> void:
	_keepsakes.set_hovered(id)


## Nach einem unheimlichen Buch kommen die Kerzen nicht zur Ruhe.
func set_unrest(on: bool) -> void:
	for light: FlickerLight in find_children("*", "FlickerLight", true, false):
		light.unrest = 1.0 if on else 0.0


## Alle Lichter ziehen sich zusammen; im Dunkeln laeuft change, dann kehren sie zurueck.
func dim(change: Callable) -> void:
	await _animate(1.1, func(t: float) -> void: _dark = smoothstep(0.0, 1.0, t / 1.1))
	change.call()
	await _animate(0.7, func(_t: float) -> void: _dark = 1.0)
	await _animate(1.6, func(t: float) -> void: _dark = 1.0 - smoothstep(0.0, 1.0, t / 1.6))


func set_hovered(index: int) -> void:
	_hovered = index if index >= 0 and index < _books.size() else -1


## Weiter Blick in den Schankraum (Hauptmenue) oder zurueck an den Tisch. sudden: ohne Kamerafahrt.
## Bei offenem Buch gilt es erst nach dem Zuklappen.
func show_room(wide: bool, sudden: bool = false) -> void:
	_home = View.TITLE if wide else View.MENU
	if _open >= 0:
		return
	if sudden:
		_view = _home
		_view_t = 1.0
	elif _view != _home:
		_go(_home, ZOOM_SECONDS)


func shake_sealed(index: int) -> void:
	if index < 0 or index >= _books.size():
		return
	_shake[index] = 1.0
	_fog.puff(_slots[index] * Book3D.CLOSED_CENTER, 0.75, 0.7)
	sfx.emit("seal")


## Bricht das Siegel eines Buches, ohne den Tisch neu zu decken.
func unseal(index: int) -> void:
	if index >= 0 and index < _books.size():
		_books[index].unseal()


func open_book(index: int, left: Texture2D, right: Texture2D) -> void:
	if index < 0 or index >= _books.size() or _open >= 0 or _busy:
		return
	_busy = true
	_speed = 1.0
	_open = index
	_hovered = -1
	var book := _books[index]
	var fan := book.fan_leaves() # ein Heft hat keine: da klappt nur der Umschlag auf
	var start := book.transform
	var target := Transform3D(Basis.IDENTITY, READ_POS)
	var closed_target := Transform3D(Basis.IDENTITY, READ_POS - Book3D.CLOSED_CENTER)
	_shown = [left, right]
	book.set_page(0, Book3D.blank_page() if fan > 0 else left)
	book.set_page(1, right)
	for i in fan:
		book.set_leaf(i, Book3D.blank_page(), left if i == fan - 1 else Book3D.blank_page())
	book.begin_turn(fan, true)
	_go(View.READ, 1.7)
	var emitted := [false, false, false]
	await _animate(3.35, func(t: float) -> void:
		var fly := _ease(clampf(t / 1.55, 0.0, 1.0))
		var xf := start.interpolate_with(closed_target, fly)
		var cover := _ease(clampf((t - 1.05) / 1.15, 0.0, 1.0))
		xf.origin = xf.origin.lerp(target.origin, smoothstep(0.35, 1.0, cover)) if cover > 0.0 else xf.origin
		xf.origin.y += sin(fly * PI) * 0.34
		book.transform = xf
		book.cover_open = cover
		_light_mix = _ease(clampf((t - 0.3) / 1.5, 0.0, 1.0))
		book.highlight = 0.0
		book.clasp = clampf((t - 0.35) / 0.75, 0.0, 1.0)
		book.ribbon_sink = 1.0 - smoothstep(2.9, 3.35, t)
		if t > 0.95 and not emitted[0]:
			emitted[0] = true
			sfx.emit(book.sound("book_open"))
		# Seiten faechern bis zur Buchmitte
		var landed := 0.0 if fan > 0 else clampf((t - 2.2) / 0.9, 0.0, 1.0)
		for i in fan:
			var u := clampf((t - 1.72 - i * 0.13) / 1.05, 0.0, 1.0)
			landed += u / fan
			if cover > 0.02:
				book.pose_leaf(i, _page_ease(u), i, fan, 0.95)
		if fan > 0 and t > 1.85 and not emitted[1]:
			emitted[1] = true
			sfx.emit("page_turn")
		_stir_leaf(book, 0, _page_ease(clampf((t - 1.72) / 1.05, 0.0, 1.0)))
		book.left_share = 0.5 * smoothstep(0.35, 1.0, landed)
		book.relax = smoothstep(0.1, 1.0, landed)
		book.self_light = PAGE_GLOW * _light_mix
		book.apply_pose()
	)
	book.end_turn(fan, true)
	book.set_page(0, left)
	book.hide_leaves()
	_busy = false
	_reading = true


func close_book() -> void:
	if _open < 0:
		return
	# Laufendes im Zeitraffer beenden, danach auch zuegiger zuklappen
	var hurried := _busy or _rolling
	_speed = 9.0
	while _busy or _rolling:
		await get_tree().process_frame
	if _open < 0:
		return
	_speed = HURRY if hurried else BRISK
	_mood_goal = 0.0
	_busy = true
	_reading = false
	hide_die()
	var index := _open
	var book := _books[index]
	var fan := book.fan_leaves()
	var closed_from := Transform3D(Basis.IDENTITY, READ_POS - Book3D.CLOSED_CENTER)
	for i in fan:
		book.set_leaf(i, Book3D.blank_page(), _shown[0] if i == fan - 1 else Book3D.blank_page())
	if fan > 0:
		book.set_page(0, Book3D.blank_page())
	book.begin_turn(fan, false)
	var emitted := [false, false]
	var moved := [false]
	await _animate(2.75, func(t: float) -> void:
		var landed := 0.0 if fan > 0 else 1.0 - clampf(t / 0.6, 0.0, 1.0)
		for i in fan:
			var u := 1.0 - clampf((t - (fan - 1 - i) * 0.07) / 0.75, 0.0, 1.0)
			landed += u / fan
			book.pose_leaf(i, _page_ease(u), i, fan, 0.95)
		if fan > 0 and not emitted[0]:
			emitted[0] = true
			sfx.emit("page_turn")
		book.left_share = 0.5 * smoothstep(0.0, 0.75, landed)
		book.relax = smoothstep(0.0, 0.9, landed)
		var cover := 1.0 - _ease(clampf((t - 0.62) / 0.85, 0.0, 1.0))
		book.cover_open = cover
		book.clasp = 1.0 - clampf((t - 1.42) / 0.7, 0.0, 1.0)
		book.ribbon_sink = smoothstep(0.0, 0.2, t)
		if cover < 0.4:
			book.hide_leaves()
		if t > 1.25 and not emitted[1]:
			emitted[1] = true
			sfx.emit(book.sound("book_close"))
		if t > 1.15 and not moved[0]:
			moved[0] = true
			_go(_home, 1.5)
		var fly := _ease(clampf((t - 1.40) / 1.30, 0.0, 1.0))
		var xf := closed_from.interpolate_with(_slots[index], fly)
		xf.origin = xf.origin.lerp(READ_POS, smoothstep(0.35, 1.0, cover)) if cover > 0.0 else xf.origin
		xf.origin.y += sin(fly * PI) * 0.42
		book.transform = xf
		_light_mix = 1.0 - _ease(clampf((t - 0.9) / 1.4, 0.0, 1.0))
		book.self_light = PAGE_GLOW * _light_mix
		book.apply_pose()
	)
	book.transform = _slots[index]
	book.end_turn(fan, false)
	book.hide_leaves()
	book.set_page(0, null)
	book.set_page(1, null)
	_shown = [null, null]
	_open = -1
	_busy = false
	_speed = 1.0


func turn_page(left: Texture2D, right: Texture2D, forward: bool, sheets: int) -> void:
	if _open < 0 or _busy or not _reading:
		return
	_busy = true
	_reading = false
	if _speed > 1.0 and not _rolling:
		_speed = 1.0
	if _die.visible and not _rolling:
		hide_die()
	var book := _books[_open]
	var n := clampi(sheets, 1, book.max_sheets())
	# Alte Seiten festhalten: der Aufrufer darf dieselben Viewports neu fuellen
	var old_left := _freeze(_shown[0], left, right)
	var old_right := _freeze(_shown[1], left, right)
	var blank := Book3D.blank_page()
	if forward:
		for i in n:
			book.set_leaf(i, old_right if i == 0 else blank, left if i == n - 1 else blank)
		book.set_page(0, old_left)
		book.set_page(1, right)
	else:
		for i in n:
			book.set_leaf(i, right if i == 0 else blank, old_left if i == n - 1 else blank)
		book.set_page(0, left)
		book.set_page(1, old_right)
	book.begin_turn(n, forward)
	_shown = [left, right]
	var single := 1.25 if n == 1 else 1.05
	var gap := 0.15
	var emitted := [0]
	# Das Baendchen der verlassenen Seite weicht kurz aus, das andere bleibt liegen,
	# bis ein Blatt darauf landet; danach legt es sich in _process wieder darueber.
	var leaving := 1 if forward else 0
	var before := book.sinks
	await _animate(single + gap * (n - 1), func(t: float) -> void:
		for i in n:
			var k := i if forward else n - 1 - i
			var u := clampf((t - k * gap) / single, 0.0, 1.0)
			if u > 0.06 and emitted[0] <= k:
				emitted[0] = k + 1
				if k % 2 == 0:
					sfx.emit("page_turn")
			var p := _page_ease(u)
			book.pose_leaf(i, p if forward else 1.0 - p, i, n, 0.95 + 0.06 * (i % 3))
			_stir_leaf(book, i, p if forward else 1.0 - p)
		var part := t / (single + gap * (n - 1))
		var first := clampf(t / single, 0.0, 1.0)
		var last := clampf((t - (n - 1) * gap) / single, 0.0, 1.0)
		book.sinks[leaving] = maxf(before[leaving], smoothstep(0.0, 0.16, first)) * (1.0 - smoothstep(0.42, 0.95, last))
		book.sinks[1 - leaving] = maxf(before[1 - leaving], smoothstep(0.50, 0.74, first))
		book.apply_ribbons()
		_pull = 0.62 * smoothstep(0.0, 0.35, part) * (1.0 - smoothstep(0.6, 1.0, part))
	)
	_pull = 0.0
	book.end_turn(n, forward)
	book.set_page(0, left)
	book.set_page(1, right)
	book.hide_leaves()
	_reading = true
	_busy = false


func page_at(screen_pos: Vector2) -> Dictionary:
	if not _reading or _open < 0:
		return {}
	return _books[_open].pick_page(_camera.project_ray_origin(screen_pos), _camera.project_ray_normal(screen_pos))


func roll_d20(result: int) -> void:
	if _rolling:
		return
	_rolling = true
	if not _busy:
		_speed = 1.0
	_go(View.DICE, 0.9)
	_die.prepare(result, _open >= 0 and _books[_open] is Booklet3D)
	_die.pose(0.0, DIE_POS)
	_die.visible = true
	_die_scale = 1.0
	_die.scale = Vector3.ONE
	var emitted := [false]
	await _animate(DieD20.DURATION + 0.55, func(t: float) -> void:
		_die.pose(clampf(t / DieD20.DURATION, 0.0, 1.0), DIE_POS)
		_fog.stir(&"die", _die.position, 0.24, 1.3)
		if t > 0.40 and not emitted[0]:
			emitted[0] = true
			sfx.emit("dice_roll")
		var g := clampf((t - DieD20.DURATION) / 0.55, 0.0, 1.0)
		_die.set_glow(sin(g * PI) * 0.8 + g * 0.45, smoothstep(0.0, 0.6, g))
	)
	_rolling = false


func hide_die() -> void:
	_die.visible = false
	if _view == View.DICE:
		_go(View.READ, 0.7)


## Stimmung beim Lesen, siehe MOODS; "" oder Unbekanntes = Tavernenlicht.
## Wirkt nur bei geoeffnetem Buch, blendet in 1,5 s ueber und endet mit close_book().
func set_mood(mood: String) -> void:
	_mood_goal = 1.0 if MOODS.has(mood) else 0.0
	if MOODS.has(mood) and mood != _mood_name:
		if _mood > 0.0 and _open >= 0:
			_books[_open].set_page_mood(MOODS[_mood_name].page[0], MOODS[_mood_name].page[1], 0.0)
		_damp = 0.0
		_mood_name = mood


## Spuren eines Endes am geschlossenen Buch, siehe Aftermath.KINDS; "" = keine. Wirkt sofort,
## am besten rufen, solange das Buch offen ist oder bevor das Menue erscheint.
func set_aftermath(index: int, kind: String) -> void:
	if index < 0 or index >= _books.size():
		return
	if not Aftermath.KINDS.has(kind):
		kind = ""
	var old: Aftermath = _after.get(index)
	if (old.kind if old else "") == kind:
		return
	if old:
		old.queue_free()
		_after.erase(index)
	if not kind.is_empty():
		var a := Aftermath.make(kind, _set.coin_mesh())
		a.transform = _slots[index]
		add_child(a)
		_after[index] = a
	_books[index].set_finish(kind)
	_apply_wet()


## Tempo der Animationen (1 = normal) und Atmen der Kamera am Tisch.
func set_motion(tempo: float, sway: bool) -> void:
	_tempo = tempo
	_sway = sway


## "wechselnd" oder ein Name aus Weather.KINDS.
func set_weather(kind: String) -> void:
	_set.weather.choose(kind)


## Zugluft, schaukelnde Laterne und Naesse.
func set_weather_indoors(on: bool) -> void:
	_set.indoors = on


func set_lightning(on: bool) -> void:
	_set.weather.lightning = on


## Schaltet einen Grafikeffekt: licht, spiegelungen, umgebungsschatten, nebel, schwaden, leuchten, tiefe.
func set_effect(effect: String, value: Variant) -> void:
	if effect == "tiefe":
		_attributes.dof_blur_far_enabled = value
	elif effect == "schwaden":
		_fog.strength = value
		_set.set_table_fog(value > 0.0)
	else:
		_set.set_effect(effect, value)


func set_brightness(brightness: float) -> void:
	_set.environment.adjustment_brightness = brightness


# --- Intern ----------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	_refit()
	var moving := _view_t < 1.0
	_view_t = minf(_view_t + delta * _pace() / _view_time, 1.0)
	_wide = lerpf(_wide_from, 1.0 if _view == View.TITLE else 0.0, _ease(_view_t))
	var goal := _poses[_view]
	if _view in [View.MENU, View.TITLE] and _sway:
		# leichtes Atmen der Kamera, beim Lesen steht sie still
		goal.origin += Vector3(sin(_clock * 0.31) * 0.035, sin(_clock * 0.43 + 1.0) * 0.022, 0.0)
	goal.origin += goal.basis.z * _pull
	_camera.transform = goal if _view_t >= 1.0 else _from.interpolate_with(goal, _ease(_view_t))
	if moving and _view_t >= 1.0:
		arrived.emit()
	_grade.set_shader_parameter("amount", 1.0 - _light_mix)
	_set.read_light.light_energy = 3.8 * _light_mix
	_set.read_light.visible = _light_mix > 0.001
	# Die Lesekerze steht nur beim Lesen da, sonst bleibt der Tisch vorn frei
	_set.reading_group.visible = _light_mix > 0.001
	_set.reading_candle.base_energy = 0.75 * _light_mix
	_set.key_light.light_energy = lerpf(TavernSet.KEY, 2.2, _light_mix)
	if _reading and _books[_open].sinks != Vector2.ZERO:
		_books[_open].sinks = _books[_open].sinks.move_toward(Vector2.ZERO, delta / 0.7)
		_books[_open].apply_ribbons()
	_update_mood(delta)
	_set.set_dark(_dark)
	_update_aftermath(delta)
	_update_stir(delta)
	# Schaerfe endet hinter der Buchreihe
	_attributes.dof_blur_far_distance = lerpf(_poses[View.MENU].origin.distance_to(Vector3(0.0, 0.0, -1.7)), 9.0, _light_mix) + 14.0 * _wide
	_attributes.dof_blur_far_transition = 3.0
	for i in _books.size():
		if i == _open:
			continue
		var want := 1.0 if i == _hovered else 0.0
		_hover[i] = lerpf(_hover[i], want, 1.0 - exp(-delta * 9.0))
		_shake[i] = maxf(_shake[i] - delta * 1.7, 0.0)
		var h := _hover[i]
		var s := _shake[i]
		var center := _slots[i] * Book3D.CLOSED_CENTER
		var wob := sin(s * 38.0) * s * s
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(13.0) * h) * Basis(Vector3.UP, wob * 0.07) * Basis(Vector3.FORWARD, wob * 0.035)
		var b := tilt * _slots[i].basis
		var c := center + Vector3(wob * 0.03, 0.24 * h + absf(wob) * 0.03, 0.05 * h)
		_books[i].transform = Transform3D(b, c - b * Book3D.CLOSED_CENTER)
		var hl := h * 0.10 + s * 0.12
		if absf(hl - _books[i].highlight) > 0.0005:
			_books[i].highlight = hl
			_books[i].apply_pose()
	_update_fog()


## Meldet dem Nebel, was sich ueber dem Tisch bewegt.
func _update_fog() -> void:
	_fog.draught = _set.draught
	var lying := PackedVector4Array()
	for i in _books.size():
		var at: Vector3 = _books[i].transform * Book3D.CLOSED_CENTER
		_fog.stir(StringName("book%d" % i), at, 0.62)
		if i != _open and lying.size() < TableFog.BOOKS:
			var big: float = _books[i].transform.basis.get_scale().x
			lying.append(Vector4(at.x, at.z, 0.52 * big, 0.73 * big))
	_fog.set_books(lying)
	if _open >= 0:
		var book := _books[_open]
		var swing := PI * book.cover_open
		_fog.stir(&"cover", book.transform * Vector3(Book3D.HINGE + cos(swing) * 0.8, sin(swing) * 0.8, 0.0), 0.60, 1.2)
		_fog.set_clear(book.transform.origin, Vector2(1.16, 0.78), smoothstep(0.55, 1.0, _light_mix))
	else:
		_fog.set_clear(READ_POS, Vector2(1.16, 0.78), 0.0)
		if _view == View.MENU: # der Zeiger streicht wie eine Hand durch den Nebel
			var mouse := get_viewport().get_mouse_position()
			var from := _camera.project_ray_origin(mouse)
			var ray := _camera.project_ray_normal(mouse)
			if ray.y < -0.05 and _view_t >= 1.0:
				_fog.stir(&"hand", from + ray * ((0.12 - from.y) / ray.y), 0.26, 0.55)
	var tint: Color = MOODS[_mood_name].ambient if _mood_name else Color.WHITE
	var look := FOG_COLOR.lerp(tint * 0.45, _mood * _light_mix)
	_fog.set_look(look * (1.0 - 0.9 * _dark), 1.0 - 0.35 * _wide)


## Freie Kante eines Blattes, 0 = rechts, 1 = links.
func _stir_leaf(book: Book3D, index: int, turn: float) -> void:
	_fog.stir(StringName("leaf%d" % index), book.transform * Vector3(cos(PI * turn) * 0.95, 0.12 + sin(PI * turn) * 0.7, 0.0), 0.62, 1.1)


func _update_mood(delta: float) -> void:
	_mood = move_toward(_mood, _mood_goal, delta * _speed / 1.5)
	var soft := smoothstep(0.0, 1.0, _mood)
	var m := soft * _light_mix
	if _mood_name.is_empty():
		return
	var look: Dictionary = MOODS[_mood_name]
	_set.set_mood(look, m, _clock)
	if m > 0.0:
		_set.key_light.light_energy *= lerpf(1.0, look.key[0], m)
		_set.read_light.light_energy *= lerpf(1.0, look.read[0] + 0.05 * look.water * sin(_clock * 0.8), m)
		_set.reading_candle.base_energy *= lerpf(1.0, look.candle[2], m)
	var pages := soft if _open >= 0 else 0.0
	if pages != _damp:
		_damp = pages
		for i in _books.size():
			_books[i].set_page_mood(look.page[0], look.page[1], pages if i == _open else 0.0)


func _apply_wet() -> void:
	var places: Array[Vector4] = []
	var soaked: Array[int] = []
	for i: int in _after:
		if (_after[i] as Aftermath).kind == "wet":
			var c := _slots[i] * Book3D.CLOSED_CENTER
			places.append(Vector4(c.x, c.z, _slots[i].basis.get_euler().y, 1.0))
			soaked.append(i)
	_set.set_wet_places(places)
	for i in _books.size():
		if soaked.has(i):
			_books[i].set_wet(Book3D.CLOSED_CENTER, 9.0, 1.0, true)
			continue
		# trockenes Buch: nur die Kante zum naechsten nassen Nachbarn glaenzt
		var best := Vector3.ZERO
		var near := INF
		for j in soaked:
			var p := _slots[j] * Book3D.CLOSED_CENTER
			var d := p.distance_to(_slots[i] * Book3D.CLOSED_CENTER)
			if d < near:
				near = d
				best = _slots[i].affine_inverse() * p
		_books[i].set_wet(best, 1.42, 1.0 if near < 2.4 else 0.0, false)


func _update_aftermath(delta: float) -> void:
	var hits: Array[Vector3] = []
	for i: int in _after:
		var a: Aftermath = _after[i]
		# ein angehobenes oder geoeffnetes Buch tropft und raucht nicht an der alten Stelle
		a.update(i != _open and _hover[i] < 0.02 and _shake[i] <= 0.0, _light_mix)
		if a.drips:
			hits.append_array(a.drips.step(delta))
	if not hits.is_empty():
		_set.set_drops(hits)


## Nach langer Ruhe im Menue regt sich das Wesen auf dem Tentakel-Cover, selten und kurz.
func _update_stir(delta: float) -> void:
	if _view != View.MENU or _open >= 0 or _hovered >= 0:
		_idle = 0.0
		_stir_at = randf_range(70.0, 150.0)
	else:
		_idle += delta
		if _stir_at <= 0.0:
			_stir_at = randf_range(70.0, 150.0)
		if _idle > _stir_at:
			_stir_at = _idle + randf_range(90.0, 260.0)
			_stir_kind = randi() % 2
			_stir_t = 0.0
	if _stir_t < 0.0:
		return
	_stir_t += delta
	var blink := 0.0
	var twitch := 0.0
	if _stir_kind == 0:
		blink = smoothstep(0.0, 0.09, _stir_t) * (1.0 - smoothstep(0.14, 0.30, _stir_t))
	else:
		twitch = sin(_stir_t * 5.5) * sin(PI * clampf(_stir_t / 1.7, 0.0, 1.0))
	if _stir_t > 1.7:
		_stir_t = -1.0
		blink = 0.0
		twitch = 0.0
	for b in _books:
		if str(b.info.get("emblem", "")) == "deep":
			b.stir(blink, twitch)


func _go(view: View, time: float) -> void:
	_from = _camera.transform
	_wide_from = _wide
	_view = view
	_view_t = 0.0
	_view_time = time


## Ein Abbruch laeuft immer im Zeitraffer, egal wie gemuetlich es sonst zugeht.
func _pace() -> float:
	return _speed * (_tempo if _speed <= BRISK else maxf(_tempo, 1.0))


func _animate(duration: float, step: Callable) -> void:
	var t := 0.0
	step.call(0.0)
	while t < duration:
		await get_tree().process_frame
		t = minf(t + get_process_delta_time() * _pace(), duration)
		step.call(t)


static func _ease(t: float) -> float:
	return t * t * t * (t * (6.0 * t - 15.0) + 10.0)


## Blaettern: zuegig anheben, weich ablegen.
static func _page_ease(t: float) -> float:
	return lerpf(t * t * (3.0 - 2.0 * t), 1.0 - pow(1.0 - t, 2.2), 0.35)


## Liefert ein Standbild, falls die alte Textur auch eine der neuen ist.
func _freeze(old: Texture2D, a: Texture2D, b: Texture2D) -> Texture2D:
	if old == null or (old != a and old != b):
		return old
	var img := old.get_image()
	if img == null or img.is_empty():
		return old
	var tex := ImageTexture.create_from_image(img)
	if old is ViewportTexture:
		tex.set_meta(&"premultiplied", true)
	return tex


## Kamerapositionen fuer das aktuelle Seitenverhaeltnis bestimmen.
func _refit() -> void:
	var size := get_viewport().get_visible_rect().size
	if size == _fit_size or size.y <= 0.0:
		return
	_fit_size = size
	var aspect := size.x / size.y
	var bx := Book3D.HINGE + Book3D.COVER_W
	var bz := Book3D.COVER_H * 0.5
	_poses[View.READ] = _fit(READ_POS, 77.0, [
		Vector3(-bx, 0.03, -bz), Vector3(bx, 0.03, -bz), Vector3(-bx, 0.03, bz), Vector3(bx, 0.03, bz),
	], aspect, 0.905, 0.95)
	_poses[View.DICE] = _fit(Vector3(1.0, 0.0, READ_POS.z), 78.0, [
		# rechte Seite (dort steht das Ergebnis) und Wuerfel
		Vector3(-1.06, 0.1, -0.74), Vector3(0.98, 0.0, -0.74), Vector3(-1.06, 0.1, 0.74), Vector3(0.98, 0.0, 0.74),
	], aspect, 0.92, 0.95)
	_poses[View.TITLE] = Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(TITLE_POSE[1])), TITLE_POSE[0])
	if _books.size() > 3:
		_poses[View.MENU] = _fit(Vector3.ZERO, 45.0, [
			Vector3(-2.42, 0.0, 1.2), Vector3(2.42, 0.0, 1.2), Vector3(-0.7, 0.0, 1.62), Vector3(-2.3, 1.0, -1.5), Vector3(2.3, 1.05, -1.4), Vector3(0.0, 0.76, -2.62),
		], aspect, 0.97, 0.95)
	else:
		_poses[View.MENU] = _fit(Vector3.ZERO, 36.0, [
			Vector3(-2.55, 0.0, 0.75), Vector3(2.55, 0.0, 0.75), Vector3(-2.55, 0.0, -2.9), Vector3(2.3, 1.0, -2.6), Vector3(0.0, 0.0, 1.25),
		], aspect, 0.97, 0.93)


## Kleinster Abstand, bei dem alle Punkte (relativ zu center) im Bild liegen.
func _fit(center: Vector3, pitch_deg: float, points: Array, aspect: float, fill_h: float, fill_w: float) -> Transform3D:
	var b := Basis(Vector3.RIGHT, -deg_to_rad(pitch_deg))
	var ty := tan(deg_to_rad(FOV * 0.5))
	var tx := ty * aspect
	var inv := b.inverse()
	# Fuer jede Bildkante den noetigen Abstand: |x| <= tx*fill*(d - z) usw.
	var lo := INF
	var hi := -INF
	var need := 0.0
	var ky := ty * fill_h
	var kx := tx * fill_w
	for p: Vector3 in points:
		var q := inv * p
		# Kamera bei (0, oy, d): (q.y - oy) <= ky (d - q.z) und >= -ky (d - q.z)
		hi = maxf(hi, q.y + ky * q.z)
		lo = minf(lo, q.y - ky * q.z)
	var d := (hi - lo) / (2.0 * ky)
	var oy := (hi + lo) * 0.5
	for p: Vector3 in points:
		var q := inv * p
		need = maxf(need, absf(q.x) / kx + q.z)
	d = maxf(d, need)
	return Transform3D(b, center + b * Vector3(0.0, oy, d))
