class_name TableFog
extends Node3D
## Nebel, der ueber den Tisch zieht und allem ausweicht, was sich bewegt.
##
## Wer sich bewegt, meldet sich jedes Bild mit stir(). Aus dem Weg seit dem letzten Bild wird
## Wind; eine kleine Stroemungsrechnung auf der Grafikkarte traegt ihn weiter (fog_flow).
## table_fog macht daraus einen Nebelkoerper (FogVolume), in den die Lichter der Szene leuchten.

const LOW := Vector3(-7.2, -2.0, -5.4)
const HIGH := Vector3(7.2, 0.8, 5.0)
const CELLS := Vector2i(346, 216)
const MOVERS := 12
const BOOKS := 8 ## um so viele Buecher legen sich Schwaden
const COLOR := Color("c3bdb5")
const DRIFT := 0.04 ## m/s von links nach rechts, fast im Stehen
const REACH := 0.55 ## ab dieser Hoehe spuert der Nebel eine Bewegung nur noch schwach

var strength := 0.7:
	set(value):
		strength = value
		visible = value > 0.0
var _steps: Array[SubViewport] = []
var _flows: Array[ShaderMaterial] = []
var _turn := 0
var _clock := 0.0
var _way := 0.0
var draught := 0.0 ## 0 bis 1, Sturm draussen: der Nebel zieht schneller
var _mat: ShaderMaterial
var _known: Dictionary = {}  ## Name -> letzter Ort
var _fresh: Dictionary = {}  ## in diesem Bild gemeldet: Name -> [Ort, Radius, Staerke]
var _puffs: Array[Vector4] = []


func _ready() -> void:
	var size := HIGH - LOW
	for i in 2:
		_flows.append(ShaderMaterial.new())
		_flows[i].shader = preload("res://shaders/fog_flow.gdshader")
		_flows[i].set_shader_parameter("area", Vector2(size.x, size.z))
		_steps.append(_canvas(CELLS, _flows[i]))
	for i in 2:
		_flows[i].set_shader_parameter("last", _steps[1 - i].get_texture())
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/table_fog.gdshader")
	_mat.set_shader_parameter("smoke_color", COLOR)
	_mat.set_shader_parameter("low", LOW)
	_mat.set_shader_parameter("high", HIGH)
	var body := FogVolume.new()
	body.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	body.size = size
	body.position = LOW + size * 0.5
	body.material = _mat
	add_child(body)


## Eine Zeichenflaeche, die nur auf Zuruf ein Bild rechnet. Kommazahlen, auch negative.
func _canvas(cells: Vector2i, mat: ShaderMaterial) -> SubViewport:
	var view := SubViewport.new()
	view.size = cells
	view.disable_3d = true
	view.use_hdr_2d = true
	view.transparent_bg = true
	view.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new()
	rect.size = cells
	rect.material = mat
	view.add_child(rect)
	add_child(view)
	return view


## Jedes Bild melden, solange sich etwas bewegt. Der erste Aufruf merkt sich nur den Ort.
func stir(id: StringName, at: Vector3, radius: float, strength := 1.0) -> void:
	if visible:
		_fresh[id] = [at, radius, strength]


## Einmaliger Luftstoss nach allen Seiten.
func puff(at: Vector3, radius: float, strength: float) -> void:
	if visible:
		_puffs.append(Vector4(at.x, at.z, radius, strength))


## Haelt die Flaeche um das offene Buch frei, damit nichts ueber dem Text haengt.
func set_clear(center: Vector3, half: Vector2, amount: float) -> void:
	_mat.set_shader_parameter("clear_rect", Vector4(center.x, center.z, half.x, half.y))
	_mat.set_shader_parameter("clear", amount)


## Umrisse der liegenden Buecher: (x, z, halbe Breite, halbe Tiefe). Dort staut sich der Nebel.
func set_books(places: PackedVector4Array) -> void:
	places.resize(BOOKS)
	_mat.set_shader_parameter("books", places)


func set_look(light: Color, amount: float) -> void:
	_mat.set_shader_parameter("shade", Vector3(light.r, light.g, light.b))
	_mat.set_shader_parameter("strength", strength * amount)


## Wind eines Weges: waagerecht mitgerissen, beim Senken nach aussen gedrueckt, beim Heben angesaugt.
static func wind(from: Vector3, to: Vector3, seconds: float, radius: float, strength: float) -> Array:
	var speed := (to - from) / maxf(seconds, 0.001)
	var near := strength * exp(-maxf(to.y, 0.0) / REACH)
	return [Vector4(to.x, to.z, radius, clampf(-speed.y * near * 9.0, -9.0, 14.0)),
			(Vector2(speed.x, speed.z) * near * 0.8).limit_length(2.6)]


func _process(delta: float) -> void:
	if not visible:
		return
	var step := clampf(delta, 0.001, 0.034)
	var spots := PackedVector4Array()
	var pushes := PackedVector2Array()
	for id: StringName in _fresh:
		var now: Array = _fresh[id]
		if _known.has(id) and _known[id] != now[0] and spots.size() < MOVERS:
			var blown := wind(_known[id], now[0], maxf(delta, 0.001), now[1], now[2])
			spots.append(blown[0])
			pushes.append(blown[1])
	for p in _puffs:
		if spots.size() < MOVERS:
			spots.append(Vector4(p.x, p.y, p.z, p.w / step))
			pushes.append(Vector2.ZERO)
	_puffs.clear()
	_known.clear()
	for id: StringName in _fresh:
		_known[id] = _fresh[id][0]
	_fresh.clear()
	var count := spots.size()
	spots.resize(MOVERS)
	pushes.resize(MOVERS)
	var flow := _flows[_turn]
	flow.set_shader_parameter("dt", step)
	flow.set_shader_parameter("count", count)
	flow.set_shader_parameter("spots", spots)
	flow.set_shader_parameter("pushes", pushes)
	_steps[_turn].render_target_update_mode = SubViewport.UPDATE_ONCE
	_clock += delta
	_way += delta * DRIFT * (1.0 + 2.5 * draught)
	_mat.set_shader_parameter("way", _way)
	_mat.set_shader_parameter("flow", _steps[_turn].get_texture())
	_mat.set_shader_parameter("clock", _clock)
	_turn = 1 - _turn
