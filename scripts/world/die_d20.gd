class_name DieD20
extends Node3D
## Zwanzigseitiger Wuerfel mit vorbestimmtem Ergebnis. Die Bahn wird
## rueckwaerts von der Endlage berechnet; der tiefste Eckpunkt bestimmt die
## Hoehe, deshalb beruehrt er den Tisch genau und dringt nie ein.

const RADIUS := 0.25
const EDGE_STEP := 0.7297276562 ## Winkel zwischen zwei Nachbarflaechen
const DURATION := 2.0
const COMIC_DIR := "res://comics/wuerfel/" ## Totenkopfwuerfel der Comichefte; darf fehlen

var _mat: ShaderMaterial
var _edge: ShaderMaterial
var _sets := {} ## false: Labradorit, true: Comicwuerfel -> [Flaechen, Kanten]
var _mesh: MeshInstance3D
var _comic := false
var _final := Basis.IDENTITY
var _result := 20
var _sheen: Decal ## violetter Schimmer auf Tisch und Seite


func _ready() -> void:
	var model: Node = preload("res://assets/models/d20.glb").instantiate()
	add_child(model)
	_mesh = model.find_child("d20", true, false) as MeshInstance3D
	_sets[false] = [_make(false), _make(true)]
	if ResourceLoader.exists(COMIC_DIR + "farbe.png"):
		_sets[true] = [_make_comic(false), _make_comic(true)]
	_dress(false)
	_mesh.layers = 16 # der Schimmer soll den Wuerfel selbst nicht treffen
	_sheen = Decal.new()
	_sheen.top_level = true
	_sheen.texture_emission = preload("res://assets/textures/sheen.png")
	_sheen.albedo_mix = 0.0
	_sheen.size = Vector3(1.15, 0.5, 1.0)
	_sheen.cull_mask = 1
	add_child(_sheen)


func prepare(result: int, comic := false) -> void:
	_dress(comic and _sets.has(true))
	_result = clampi(result, 1, 20)
	var f: Array = D20Data.FACES[_result]
	var n: Vector3 = (f[0] as Vector3).normalized()
	var u: Vector3 = (f[1] as Vector3).normalized()
	# Objektbasis (rechts, oben auf der Flaeche, Normale) -> Welt (x, -z, y)
	var from := Basis(u.cross(n), u, n)
	var to := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
	_final = to * from.inverse()
	for m: ShaderMaterial in [_mat, _edge]:
		m.set_shader_parameter("glow_dir", n)
	_mat.set_shader_parameter("glow", 0.0)
	_mat.set_shader_parameter("settle", 0.0)
	var c := Color(1.0, 0.72, 0.25)
	if _result == 1:
		c = Color(1.0, 0.16, 0.06)
	elif _result == 20:
		c = Color(1.0, 0.86, 0.40)
	if _comic and _result != 1:
		c = Color(0.35, 1.0, 0.30)
	_mat.set_shader_parameter("glow_color", c)
	_sheen.modulate = Color(0.45, 1.0, 0.35) if _comic else Color.WHITE


## t: 0..1 ueber DURATION, target: Ruhepunkt auf dem Tisch.
func pose(t: float, target: Vector3) -> void:
	# Rollachse parallel zu einer Kante der Auflageflaeche
	var travel := Vector3(-cos(PI / 6.0), 0.0, -sin(PI / 6.0))
	var axis := Vector3.UP.cross(travel)
	var angle := 0.0
	var topple := 0.86
	if t < topple:
		var k := t / topple
		var rest := 1.0 - k
		angle = EDGE_STEP * 0.5 + 0.35 * rest + 13.0 * rest * rest * rest * 0.75 + 4.0 * rest * rest
	else:
		var k := (t - topple) / (1.0 - topple)
		if k < 0.55:
			var q := k / 0.55
			angle = EDGE_STEP * 0.5 * (1.0 - q * q * 0.6 - q * 0.4)
		else:
			var q := (k - 0.55) / 0.45
			angle = 0.045 * absf(sin(q * PI * 2.0)) * (1.0 - q)
	var yaw := 0.0
	if t < 0.62:
		yaw = 1.6 * pow(1.0 - t / 0.62, 2.0)
	basis = Basis(Vector3.UP, yaw) * Basis(axis, -angle) * _final
	var low := 0.0
	for v in D20Data.VERTS:
		low = minf(low, (basis * v).y)
	var hop := 0.0
	if t < 0.24:
		hop = 1.15 * (1.0 - pow(t / 0.24, 2.0))
	elif t < 0.46:
		var k := (t - 0.24) / 0.22
		hop = 0.42 * 4.0 * k * (1.0 - k)
	elif t < 0.60:
		var k := (t - 0.46) / 0.14
		hop = 0.10 * 4.0 * k * (1.0 - k)
	# Schwungphase gestaucht, damit der Wuerfel frueh im Bild ist
	var dist := 0.95 * tanh(angle * RADIUS * 0.82 / 0.95)
	position = target - travel * dist + Vector3(0.0, hop - low, 0.0)
	_sheen.global_position = Vector3(position.x + 0.16, 0.0, position.z + 0.06)
	_sheen.emission_energy = 0.13 / (1.0 + hop * 5.0)


func set_glow(v: float, settle: float) -> void:
	_mat.set_shader_parameter("glow", v)
	_mat.set_shader_parameter("settle", settle)


func _dress(comic: bool) -> void:
	_comic = comic
	_mat = _sets[comic][0]
	_edge = _sets[comic][1]
	for i in _mesh.mesh.get_surface_count():
		var is_edge := _mesh.mesh.surface_get_material(i).resource_name == "die_edge"
		_mesh.set_surface_override_material(i, _edge if is_edge else _mat)


func _make_comic(edge: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/die_comic.gdshader")
	m.set_shader_parameter("color_tex", load(COMIC_DIR + "farbe.png"))
	m.set_shader_parameter("depth_tex", load(COMIC_DIR + "tiefe.png"))
	m.set_shader_parameter("noise_tex", preload("res://assets/textures/noise.png"))
	m.set_shader_parameter("edge", edge)
	return m


func _make(edge: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/die.gdshader")
	m.set_shader_parameter("numbers", preload("res://assets/textures/d20_numbers.png"))
	m.set_shader_parameter("noise_tex", preload("res://assets/textures/noise.png"))
	m.set_shader_parameter("edge", edge)
	return m
