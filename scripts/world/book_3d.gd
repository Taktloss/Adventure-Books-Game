class_name Book3D
extends Node3D
## Ein Buch aus zwei Deckeln, Ruecken, Seitenblock und umblaetternden Blaettern.
## Lokales System: x quer, y hoch, z zum Leser. Offen liegt der Bund bei x = 0.

const PAGE_W := 1.0
const PAGE_H := 1.414
const BOARD := 0.022        ## Deckelstaerke
const BLOCK := 0.16         ## Dicke aller Seiten
const COVER_W := 1.055
const COVER_H := 1.484
const SPINE := BLOCK + 2.0 * BOARD
const HINGE := SPINE * 0.5
const CLOSED_CENTER := Vector3(HINGE + COVER_W * 0.5 - 0.02, 0.0, 0.0)
const MAX_LEAVES := 6
const LEAF_EPS := 0.0011
const STEPS := 40
const SEAL_X := 0.932         ## Mitte der Schliessenplatte ab Scharnier

const _MODEL := preload("res://assets/models/book.glb")
const _PAGE_SHADER := preload("res://shaders/page_rest.gdshader")
const _LEAF_SHADER := preload("res://shaders/page_leaf.gdshader")
const _BLOCK_SHADER := preload("res://shaders/page_block.gdshader")
const _STACK_SHADER := preload("res://shaders/page_stack.gdshader")
const STACK := 20          ## sichtbare Lagen je Seite unter dem obersten Blatt
const _LEATHER_SHADER := preload("res://shaders/leather.gdshader")
const _COVER_SHADER := preload("res://shaders/cover.gdshader")
const _RIBBON_SHADER := preload("res://shaders/ribbon.gdshader")
const _COVER := "res://assets/textures/cover_%s_%s"
const _SPINE := "res://assets/textures/spine_%s.jpg"
## Lederfarbe von Rueckdeckel und Innenseiten, passend zum Coverbild
const _HIDE := {"dragon": Color(0.27, 0.12, 0.09), "skull": Color(0.115, 0.155, 0.095), "star": Color(0.085, 0.12, 0.19),
		"deep": Color(0.085, 0.125, 0.09), "flesh": Color(0.24, 0.13, 0.085), "blank": Color(0.20, 0.18, 0.15)}
const _FAUX := preload("res://assets/textures/faux_page.png")

var info: Dictionary = {}
var sealed := false
## 0 = geschlossen, 1 = Deckel liegt offen auf dem Tisch
var cover_open := 0.0
## Anteil der Seiten, die links liegen (0..1; 0.5 = Buchmitte)
var left_share := 0.0
## 0 = Seitenblock flach, 1 = gewoelbt mit Bundfalz
var relax := 0.0
var self_light := 0.0
## 0 = Schliesse zu, 1 = geloest und nach aussen geklappt
var clasp := 0.0
## 1 = Lesebaendchen in den Falz gezogen (waehrend geblaettert wird)
var ribbon_sink := 1.0:
	set(v):
		ribbon_sink = v
		sinks = Vector2(v, v)
## dasselbe je Seite: x = links, y = rechts
var sinks := Vector2.ONE
var highlight := 0.0

var _front: Node3D
var _spine: MeshInstance3D
var _block: Node3D
var _page_r: MeshInstance3D
var _page_l: MeshInstance3D
var _block_r: MeshInstance3D
var _block_l: MeshInstance3D
var _leaves: Array[MeshInstance3D] = []
var _seal: Node3D
var _stack: Array = [[], []]      ## je Seite: MeshInstance3D der Lagen
var _stack_state: Array = [[], []] ## je Lage: {id, out}
var _sheet := 40                   ## Nummer des Bogens, der links obenauf liegt
var _settling := false
static var _relief_cache: ArrayMesh
static var _mood_shaders := {}   ## schlichter Shader -> Variante mit Stimmungen
const _MOODY: Array[Shader] = [_PAGE_SHADER, _LEAF_SHADER, _STACK_SHADER]
var _mats: Array[ShaderMaterial] = []
var _leather: Array[ShaderMaterial] = []
var _clasp: Node3D                 ## Riemen der Schliesse, dreht am Rueckdeckel
var _clasp_arm: Node3D             ## Hakenarm am Scharnier
var _ribbons: Array[ShaderMaterial] = []
var _cover: ShaderMaterial


func setup(data: Dictionary) -> void:
	info = data
	for plain in _MOODY: # beim Laden uebersetzen, nicht erst beim Aufschlagen
		_mood_shader(plain)
	sealed = bool(data.get("sealed", false))
	var parts := _MODEL.instantiate()
	var color: Color = data.get("cover_color", Color(0.45, 0.12, 0.1))
	var emblem := str(data.get("emblem", "star"))
	if not ResourceLoader.exists(_COVER % [emblem, "albedo.jpg"]):
		emblem = "star"
	# Bilder des Nutzers bleiben, wie sie sind; nur ein unbekanntes Emblem wird umgefaerbt
	var own := _own_cover(str(data.get("cover_path", "")))
	var natural := own == null and _HIDE.has(str(data.get("emblem", "star")))
	if natural:
		color = _HIDE[emblem]
	var cover_mesh := _mesh(parts, "cover")
	var corner_mesh := _mesh(parts, "corners")
	var brass := WorldMaterials.get_mat("iron" if emblem == "flesh" else "brass_old")

	# Rueckdeckel: gespiegelt, damit die Aussenseite nach unten zeigt
	var back := Node3D.new()
	back.position = Vector3(HINGE, 0.0, 0.0)
	add_child(back)
	var back_mesh := _instance(cover_mesh, _leather_mat(color, false), back)
	back_mesh.rotation = Vector3(PI, 0.0, 0.0)
	_instance(corner_mesh, brass, back).rotation = Vector3(PI, 0.0, 0.0)
	back.position.y = 0.0

	_front = Node3D.new()
	add_child(_front)
	_instance(cover_mesh, _leather_mat(color, false), _front)
	_instance(corner_mesh, brass, _front)
	var relief := _instance(_relief_mesh(), _cover_mat(emblem, color, natural, own), _front)
	relief.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # der Deckel darunter wirft ihn
	relief.custom_aabb = AABB(Vector3(-0.05, -0.05, -0.8), Vector3(1.2, 0.15, 1.6))
	_instance(_mesh(parts, "clasp_plate"), brass, _front).position.y = 0.004
	_clasp = Node3D.new()
	_clasp.position = Vector3(HINGE + COVER_W - 0.012, 0.004, 0.0)
	add_child(_clasp)
	_instance(_mesh(parts, "clasp_strap"), WorldMaterials.get_mat("strap"), _clasp)
	_clasp_arm = Node3D.new()
	_clasp_arm.position = Vector3(-0.022, 0.236, 0.0)
	_clasp.add_child(_clasp_arm)
	_instance(_mesh(parts, "clasp_arm"), brass, _clasp_arm)
	var spine_mat := _leather_mat(color, true)
	spine_mat.set_shader_parameter("spine_tex", load(_SPINE % emblem))
	spine_mat.set_shader_parameter("tinted", not natural)
	_spine = _instance(_mesh(parts, "spine_cord" if emblem == "flesh" else "spine"), spine_mat, self)
	if emblem == "flesh":
		_instance(_mesh(parts, "cords"), WorldMaterials.get_mat("twine"), _spine)
	spine_mat.set_shader_parameter("rules", emblem != "flesh")

	_block = Node3D.new()
	add_child(_block)
	var page_mesh := _grid_mesh(48, 28)
	var stack_mesh := _grid_mesh(24, 20)
	var block_mesh := _block_mesh()
	_page_r = _instance(page_mesh, _page_mat(_PAGE_SHADER, 1.0), _block)
	_page_l = _instance(page_mesh, _page_mat(_PAGE_SHADER, -1.0), _block)
	_block_r = _instance(block_mesh, _page_mat(_BLOCK_SHADER, 1.0), _block)
	_block_l = _instance(block_mesh, _page_mat(_BLOCK_SHADER, -1.0), _block)
	for side in 2:
		for j in STACK:
			var layer := _instance(stack_mesh, _page_mat(_STACK_SHADER, -1.0 if side == 0 else 1.0), _block)
			layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(layer.material_override as ShaderMaterial).set_shader_parameter("base_y", BOARD)
			_stack[side].append(layer)
			_stack_state[side].append({"id": 0, "out": Vector2.ZERO})
	var leaf_mesh := _grid_mesh(56, 28)
	for i in MAX_LEAVES:
		var leaf := _instance(leaf_mesh, _page_mat(_LEAF_SHADER, 1.0), _block)
		leaf.visible = false
		_leaves.append(leaf)
	for m: MeshInstance3D in _block.get_children():
		m.custom_aabb = AABB(Vector3(-1.1, -0.1, -0.8), Vector3(2.2, 1.4, 1.6))
	for i in 2:
		var mat := _page_mat(_RIBBON_SHADER, -1.0 if i == 0 else 1.0)
		mat.set_shader_parameter("color", Color("#8c1626") if i == 0 else Color("#6d5f27"))
		mat.set_shader_parameter("tail", 0.33 if i == 0 else 0.27)
		mat.set_shader_parameter("bend", -0.035 if i == 0 else 0.055)
		mat.set_shader_parameter("lane", 0.0185)
		mat.set_shader_parameter("shut_y", BOARD + BLOCK * (0.62 if i == 0 else 0.34))
		_ribbons.append(mat)
		_instance(_ribbon_mesh(), mat, _block).custom_aabb = AABB(Vector3(-0.2, -0.1, -0.8), Vector3(0.4, 0.5, 1.9))
	# Liegende Seiten werfen keinen Schatten auf sich selbst
	_page_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_page_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if sealed:
		_seal = Node3D.new()
		_seal.position = Vector3(HINGE, 0.0, 0.0)
		add_child(_seal)
		# Kleines Wachssiegel mit Pergamentstreifen auf der Schliesse
		var at := Vector3(SEAL_X, SPINE + 0.052, 0.0)
		for i in 2:
			var strip := BoxMesh.new()
			strip.size = Vector3(0.036, 0.0018, 0.17)
			var tail := _instance(strip, WorldMaterials.get_mat("seal_strip"), _seal)
			tail.basis = Basis(Vector3.UP, deg_to_rad(-13.0 if i == 0 else 10.0)) * Basis(Vector3.RIGHT, deg_to_rad(13.0))
			tail.position = at + tail.basis * Vector3(0.0, -0.004 - 0.003 * i, 0.105)
		var wax := _instance(_mesh(parts, "seal"), WorldMaterials.get_mat("wax_red"), _seal)
		wax.scale = Vector3(0.58, 0.8, 0.58)
		wax.position = at
	parts.free()
	set_page(0, null)
	set_page(1, null)
	settle(_sheet, true)
	apply_pose()
	_render_title(spine_mat)


## So viele Blaetter faechern beim Aufschlagen mit.
func fan_leaves() -> int:
	return 5


## Hoechstens so viele Blaetter fliegen beim Blaettern gleichzeitig.
func max_sheets() -> int:
	return MAX_LEAVES


## Klang fuer book_open und book_close.
func sound(what: String) -> String:
	return what


func set_page(side: int, tex: Texture2D) -> void:
	_set_tex((_page_l if side == 0 else _page_r).material_override, "page_tex", "premul", "has_ink", tex)


func set_leaf(index: int, front: Texture2D, back: Texture2D) -> void:
	var mat: ShaderMaterial = _leaves[index].material_override
	_set_tex(mat, "front_tex", "front_premul", "front_ink", front)
	_set_tex(mat, "back_tex", "back_premul", "back_ink", back)


## turn: 0 = rechts, 1 = links. order: Platz im Stapel der bewegten Blaetter.
func pose_leaf(index: int, turn: float, order: int, count: int, curl: float) -> void:
	var leaf := _leaves[index]
	leaf.visible = true
	var mat: ShaderMaterial = leaf.material_override
	mat.set_shader_parameter("turn", turn)
	mat.set_shader_parameter("curl", curl)
	mat.set_shader_parameter("lift_r", LEAF_EPS * float(count - order))
	mat.set_shader_parameter("lift_l", LEAF_EPS * float(order + 1))


func hide_leaves() -> void:
	for leaf in _leaves:
		leaf.visible = false


## Jeder Bogen hat eine Nummer und behaelt damit Rand und Papier, egal ob er liegt
## oder fliegt. Nummern steigen von links nach rechts.
func dress_sheet(mat: ShaderMaterial, id: int, prefix := "") -> void:
	var pick := Vector4.ZERO
	pick[posmod(id, 4)] = 1.0
	mat.set_shader_parameter(prefix + "pick", pick)
	mat.set_shader_parameter("above_flip" if prefix == "above_" else "mask_flip", float(posmod(floori(id / 4.0), 2)))
	if prefix.is_empty():
		mat.set_shader_parameter("sheet", Vector2(posmod(id, 2), posmod(floori(id / 2.0) + floori(id / 4.0), 2)))


## Vor dem Blaettern: fliegende Blaetter und die Seiten darunter bekommen ihre Boegen.
func begin_turn(count: int, forward: bool) -> void:
	var first := _sheet + 1 if forward else _sheet - count + 1
	for i in count:
		dress_sheet(_leaves[i].material_override, first + i)
	if forward:
		_dress_side(1, first + count)
	else:
		_dress_side(0, first - 1)


func end_turn(count: int, forward: bool) -> void:
	settle(_sheet + (count if forward else -count), false)


## Oberste Boegen festlegen; links liegt id, rechts id + 1.
func settle(id: int, instant: bool) -> void:
	_sheet = id
	_dress_side(0, id)
	_dress_side(1, id + 1)
	if instant:
		_step_stack(1.0)


func _dress_side(side: int, top: int) -> void:
	dress_sheet((_page_l if side == 0 else _page_r).material_override, top)
	var above := top
	for j in STACK:
		# Die obersten zwei Lagen wandern mit, tiefere bleiben liegen
		var id := 100 + j * 3 + side * 7
		if j < 2:
			id = top - (j + 1) if side == 0 else top + j + 1
		var st: Dictionary = _stack_state[side][j]
		var mat: ShaderMaterial = _stack[side][j].material_override
		if st.id != id:
			st.id = id
			dress_sheet(mat, id)
			if j < 2: # neu in Sicht: unter dem Rand hervorgleiten statt aufpoppen
				st.out = Vector2(-0.012, 0.0)
				_settling = true
		dress_sheet(mat, above, "above_")
		mat.set_shader_parameter("tone", 0.97 - 0.022 * j - 0.05 * float(posmod(id * 5, 3)))
		above = id


func _process(delta: float) -> void:
	if _settling:
		_step_stack(1.0 - exp(-delta * 7.0))


func _step_stack(k: float) -> void:
	_settling = false
	for side in 2:
		var above_t := 1.0
		var above_by := Vector2.ZERO
		for j in STACK:
			var st: Dictionary = _stack_state[side][j]
			var h := float(posmod(int(st.id) * 7919 + 13, 101)) / 100.0
			var h2 := float(posmod(int(st.id) * 5741 + 57, 89)) / 88.0
			var goal := Vector2(lerpf(-0.006, 0.012, h) if j < 2 else lerpf(-0.010, 0.010, h), lerpf(-0.008, 0.008, h2))
			st.out = (st.out as Vector2).lerp(goal, k)
			if (st.out as Vector2).distance_to(goal) > 0.0001:
				_settling = true
			var t := 1.0 - 0.022 * (j + 1) if j < 2 else 0.90 - 0.86 * pow(float(j - 2) / (STACK - 3), 0.95)
			var mat: ShaderMaterial = _stack[side][j].material_override
			mat.set_shader_parameter("t", t)
			mat.set_shader_parameter("out_by", st.out)
			mat.set_shader_parameter("above_t", above_t)
			mat.set_shader_parameter("above_by", above_by)
			above_t = t
			above_by = st.out


## Seiten einer Lesestimmung: effect = Shaderwert (damp, skin), tint = Farbe des Eigenlichts.
## Bei amount 0 gelten wieder die Vorgaben der Shader.
func set_page_mood(effect: String, tint: Color, amount: float) -> void:
	for mat in _mats:
		if _MOODY.has(mat.shader) and amount > 0.0:
			mat.shader = _mood_shader(mat.shader)
		elif amount <= 0.0 and _mood_shaders.values().has(mat.shader):
			mat.shader = _mood_shaders.find_key(mat.shader)
		mat.set_shader_parameter(effect, amount if amount > 0.0 else null)
		mat.set_shader_parameter("self_tint", Color(1.0, 0.87, 0.68).lerp(tint, amount) if amount > 0.0 else null)


## Seitenshader mit Stimmungseffekten. Buecher ohne Stimmung behalten den schlichten.
static func _mood_shader(plain: Shader) -> Shader:
	if not _mood_shaders.has(plain):
		var s := Shader.new()
		s.code = plain.code.replace('#include "', '#define MOOD\n#include "res://shaders/').replace("#define MOOD\n#include \"res://shaders/page_surface", "#include \"res://shaders/page_surface")
		_mood_shaders[plain] = s
	return _mood_shaders[plain]


## Winzige Netze mit den Stimmungsshadern: einmal gezeichnet, hakt das erste Aufschlagen nicht.
static func warm_up() -> Node3D:
	var root := Node3D.new()
	for plain in _MOODY:
		var mat := ShaderMaterial.new()
		mat.shader = _mood_shader(plain)
		var mi := MeshInstance3D.new()
		mi.mesh = _grid_mesh(2, 2)
		mi.material_override = mat
		if plain == _STACK_SHADER:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	root.scale = Vector3.ONE * 0.002
	return root


## Nimmt das Wachssiegel ab.
func unseal() -> void:
	sealed = false
	info["sealed"] = false
	if _seal != null:
		_seal.queue_free()
		_seal = null


## Bleibende Spuren auf dem Einband, "" = keine.
func set_finish(kind: String) -> void:
	var burnt := 1.0 if kind == "scorched" else 0.0
	for i in _leather.size():
		_leather[i].set_shader_parameter("char_amount", burnt)
		# der Rueckdeckel ist gespiegelt, dort liegt die Ecke auf der anderen Seite
		_leather[i].set_shader_parameter("gold_corner", (-1.0 if i == 0 else 1.0) if kind == "gold" and _leather[i] != _spine.material_override else 0.0)
	for side: MeshInstance3D in [_block_l, _block_r]:
		(side.material_override as ShaderMaterial).set_shader_parameter("char_amount", burnt)


## Naesse auf dem Einband. source: Quelle im System dieses Buchs, reach: Reichweite.
func set_wet(source: Vector3, reach: float, amount: float, soaked: bool) -> void:
	_cover.set_shader_parameter("wet", Vector4(source.x - HINGE, source.z, reach, amount))
	for mat in _leather:
		if mat != _cover:
			mat.set_shader_parameter("wet", amount if soaked else 0.0)
	for mat in _ribbons:
		mat.set_shader_parameter("wet", amount if soaked else 0.0)


## Kaum merkliche Regung des Tentakelwesens.
func stir(blink: float, twitch: float) -> void:
	if info.get("cover_path", "") != "": # die Lider sitzen nur auf dem mitgelieferten Cover
		return
	_cover.set_shader_parameter("blink", blink)
	_cover.set_shader_parameter("twitch", twitch)


static func blank_page() -> Texture2D:
	return _FAUX


## Uebertraegt cover_open, left_share, relax und Licht auf Geometrie und Material.
func apply_pose() -> void:
	var fold := smoothstep(0.35, 1.0, cover_open)
	var spine_angle := PI * 0.5 * (1.0 + fold)
	_spine.position = Vector3(HINGE, 0.0, 0.0)
	_spine.rotation.z = spine_angle
	_spine.scale.y = lerpf(1.0, 0.25, fold)
	_front.position = Vector3(HINGE + SPINE * cos(spine_angle), SPINE * sin(spine_angle), 0.0)
	_front.rotation.z = PI * cover_open
	_block.position.x = lerpf(HINGE + BOARD, 0.0, fold)
	var pr := side_params(1)
	var pl := side_params(0)
	for mat in _mats:
		mat.set_shader_parameter("side_r", pr)
		mat.set_shader_parameter("side_l", pl)
		mat.set_shader_parameter("self_light", self_light)
		mat.set_shader_parameter("relaxed", 0.25 + 0.75 * relax)
	_clasp.rotation.z = -deg_to_rad(82.0) * smoothstep(0.35, 1.0, clasp)
	_clasp_arm.rotation.z = -deg_to_rad(62.0) * smoothstep(0.0, 0.55, clasp) + deg_to_rad(40.0) * smoothstep(0.55, 1.0, clasp)
	for mat in _ribbons:
		mat.set_shader_parameter("shut", 1.0 - fold)
	apply_ribbons()
	for mat in _leather:
		mat.set_shader_parameter("highlight", highlight)
	var left_visible := left_share > 0.002
	_page_l.visible = left_visible
	_block_l.visible = left_visible
	# Geschlossen zeigt der Block den Schnitt: Die Lagen waeren von weitem duenner als ein Pixel und flimmern
	var ajar := cover_open > 0.004
	for layer: MeshInstance3D in _stack[0]:
		layer.visible = left_visible and ajar
	for layer: MeshInstance3D in _stack[1]:
		layer.visible = ajar


func apply_ribbons() -> void:
	for i in 2:
		_ribbons[i].set_shader_parameter("sink", sinks[i])


## Kurvenparameter einer Seite, identisch mit side_l/side_r in den Shadern.
func side_params(side: int) -> Vector4:
	var share := left_share if side == 0 else 1.0 - left_share
	var h := BLOCK * share
	var drop := 0.48 * h * relax
	var decay := 0.13
	var rise := drop + 0.014 * relax
	return Vector4(BOARD + h - drop, rise / (decay * 0.90), decay, 0.045 * relax)


static func _rest_angle(p: Vector4, s: float) -> float:
	return p.y * exp(-pow(s / p.z, 1.5)) - p.w * s


## Schnitt eines Strahls (Weltkoordinaten) mit den offenen Seiten.
func pick_page(origin: Vector3, dir: Vector3) -> Dictionary:
	var inv := _block.global_transform.affine_inverse()
	var o := inv * origin
	var d := (inv.basis * dir)
	var best := INF
	var result := {}
	for side in 2:
		var p := side_params(side)
		var sgn := -1.0 if side == 0 else 1.0
		var q := Vector2(0.0, p.x)
		var ds := PAGE_W / float(STEPS)
		for i in STEPS:
			var a := _rest_angle(p, (float(i) + 0.5) * ds)
			var step := Vector2(cos(a), sin(a)) * ds
			# Ebene des Teilstuecks: Normale (-sin, cos), Punkt q
			var n := Vector2(-sin(a) * sgn, cos(a))
			var denom := d.x * n.x + d.y * n.y
			if absf(denom) > 1e-6:
				var t := ((q.x * sgn - o.x) * n.x + (q.y - o.y) * n.y) / denom
				var hit := o + d * t
				var along := ((hit.x * sgn - q.x) * step.x + (hit.y - q.y) * step.y) / (ds * ds)
				var v := hit.z / PAGE_H + 0.5
				if t > 0.0 and t < best and along >= -0.001 and along <= 1.001 and v >= 0.0 and v <= 1.0:
					best = t
					var s := clampf((float(i) + along) * ds / PAGE_W, 0.0, 1.0)
					result = {"side": side, "uv": Vector2(1.0 - s if side == 0 else s, v)}
			q += step
	return result


## Weltposition eines Seitenpunktes (Gegenstueck zu pick_page).
func page_point(side: int, uv: Vector2) -> Vector3:
	var p := side_params(side)
	var s := 1.0 - uv.x if side == 0 else uv.x
	var q := Vector2(0.0, p.x)
	var ds := s * PAGE_W / float(STEPS)
	for i in STEPS:
		var a := _rest_angle(p, (float(i) + 0.5) * ds)
		q += Vector2(cos(a), sin(a)) * ds
	return _block.global_transform * Vector3(q.x * (-1.0 if side == 0 else 1.0), q.y, (uv.y - 0.5) * PAGE_H)


## Trifft der Strahl das geschlossene Buch (Huellquader)?
func hit_closed(origin: Vector3, dir: Vector3, xform: Transform3D) -> float:
	var inv := xform.affine_inverse()
	var o := inv * origin
	var box := AABB(Vector3(HINGE - 0.03, 0.0, -COVER_H * 0.5), Vector3(COVER_W + 0.04, SPINE + 0.02, COVER_H))
	var hit: Variant = box.intersects_ray(o, inv.basis * dir)
	return INF if hit == null else o.distance_to(hit)


func _set_tex(mat: ShaderMaterial, tex_name: String, premul: String, ink: String, tex: Texture2D) -> void:
	mat.set_shader_parameter(ink, tex != null)
	if tex != null:
		mat.set_shader_parameter(tex_name, tex)
		mat.set_shader_parameter(premul, tex is ViewportTexture or tex.has_meta(&"premultiplied"))


func _mesh(parts: Node, mesh_name: String) -> Mesh:
	return (parts.find_child(mesh_name, true, false) as MeshInstance3D).mesh


func _instance(mesh: Mesh, mat: Material, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _page_mat(shader: Shader, side: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("noise_tex", preload("res://assets/textures/noise.png"))
	if shader != _LEAF_SHADER:
		mat.set_shader_parameter("side", side)
	if shader == _BLOCK_SHADER:
		mat.set_shader_parameter("base_y", BOARD)
		mat.set_shader_parameter("edge_tex", preload("res://assets/textures/page_edges.jpg"))
	elif shader != _RIBBON_SHADER:
		mat.set_shader_parameter("paper_a", preload("res://assets/textures/sheet_a.jpg"))
		mat.set_shader_parameter("paper_b", preload("res://assets/textures/sheet_b.jpg"))
		mat.set_shader_parameter("normal_a", preload("res://assets/textures/sheet_a_normal.png"))
		mat.set_shader_parameter("normal_b", preload("res://assets/textures/sheet_b_normal.png"))
		mat.set_shader_parameter("deckle_tex", preload("res://assets/textures/deckle.png"))
	_mats.append(mat)
	return mat


## Eigenes Cover (cover_path); null, wenn keines da oder die Datei unbrauchbar ist.
static func _own_cover(path: String) -> Image:
	if path == "" or not FileAccess.file_exists(path):
		return null
	return BookImages.decode(FileAccess.get_file_as_bytes(path), Abook.MAX_COVER_SIDE, Abook.MAX_COVER_SIDE * Abook.MAX_COVER_SIDE, true)["image"]


func _cover_mat(emblem: String, color: Color, natural: bool, own: Image = null) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _COVER_SHADER
	mat.set_shader_parameter("albedo_tex", load(_COVER % [emblem, "albedo.jpg"]))
	mat.set_shader_parameter("normal_tex", load(_COVER % [emblem, "normal.png"]))
	mat.set_shader_parameter("hrm_tex", load(_COVER % [emblem, "hrm.png"]))
	mat.set_shader_parameter("grain_normal", preload("res://assets/textures/leather_normal.jpg"))
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("tinted", not natural)
	mat.set_shader_parameter("noise_tex", preload("res://assets/textures/noise.png"))
	_cover = mat
	if own != null: # glatter Deckel, das Relief kommt aus den Helligkeiten des Bildes
		var normals := BookImages.cover_normals(own)
		own.generate_mipmaps()
		var flat := Image.create(4, 4, false, Image.FORMAT_RGB8)
		flat.fill(Color(0.12, 0.62, 0.0))
		mat.set_shader_parameter("albedo_tex", ImageTexture.create_from_image(own))
		mat.set_shader_parameter("normal_tex", ImageTexture.create_from_image(normals))
		mat.set_shader_parameter("hrm_tex", ImageTexture.create_from_image(flat))
		mat.set_shader_parameter("tinted", false)
	elif emblem == "flesh": # Haut und gehaemmertes Eisen
		mat.set_shader_parameter("metal_tint", Vector3(0.40, 0.46, 0.55))
		mat.set_shader_parameter("hide_gain", 0.72)
		mat.set_shader_parameter("hide_sat", 0.98)
	elif emblem == "skull":
		mat.set_shader_parameter("metal_max", 0.42)
	_leather.append(mat)
	return mat


func _leather_mat(color: Color, spine: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _LEATHER_SHADER
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("tone_tex", preload("res://assets/textures/leather.jpg"))
	mat.set_shader_parameter("grain_normal", preload("res://assets/textures/leather_normal.jpg"))
	mat.set_shader_parameter("rough_tex", preload("res://assets/textures/leather_rough.jpg"))
	mat.set_shader_parameter("is_spine", spine)
	mat.set_shader_parameter("board", Vector2(COVER_W, COVER_H))
	_leather.append(mat)
	return mat


## Gitter in Bogenlaenge: VERTEX.x = Abstand vom Bund, UV.y = Seitenhoehe.
static func _grid_mesh(nx: int, nz: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz + 1:
		for i in nx + 1:
			# dichter am Bund, wo die Kruemmung sitzt
			var s := pow(float(i) / nx, 1.25)
			var v := float(j) / nz
			st.set_normal(Vector3.UP)
			st.set_tangent(Plane(1.0, 0.0, 0.0, 1.0))
			st.set_uv(Vector2(s, v))
			st.add_vertex(Vector3(s * PAGE_W, 0.0, (v - 0.5) * PAGE_H))
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			var b := a + nx + 1
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				st.add_index(k)
	return st.commit()


## Feines Gitter fuer das Coverrelief, einmal fuer alle Buecher.
static func _relief_mesh() -> ArrayMesh:
	if _relief_cache == null:
		var nx := 120
		var nz := 168
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var normals := PackedVector3Array()
		var tangents := PackedFloat32Array()
		var index := PackedInt32Array()
		for j in nz + 1:
			for i in nx + 1:
				var uv := Vector2(float(i) / nx, float(j) / nz)
				verts.append(Vector3(uv.x * COVER_W, 0.0012, (uv.y - 0.5) * COVER_H))
				uvs.append(uv)
				normals.append(Vector3.UP)
				tangents.append_array([1.0, 0.0, 0.0, 1.0])
		for j in nz:
			for i in nx:
				var a := j * (nx + 1) + i
				var b := a + nx + 1
				index.append_array([a, a + 1, b, a + 1, b + 1, b])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_INDEX] = index
		_relief_cache = ArrayMesh.new()
		_relief_cache.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _relief_cache


static func clear_cache() -> void:
	_relief_cache = null


static func _ribbon_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 220
	for j in n + 1:
		for i in 5:
			var t := float(j) / n
			t = lerpf(t, 1.0 - pow(1.0 - t, 2.0), 0.7) # dichter am haengenden Ende
			st.set_normal(Vector3.UP)
			st.set_tangent(Plane(1.0, 0.0, 0.0, 1.0))
			st.set_uv(Vector2(i / 4.0, t))
			st.add_vertex(Vector3(i / 4.0 - 0.5, 0.0, t))
	for j in n:
		for i in 4:
			var a := j * 5 + i
			for k: int in [a, a + 1, a + 5, a + 1, a + 6, a + 5]:
				st.add_index(k)
	return st.commit()


static func _block_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	# Vorderschnitt
	for t in 2:
		for j in 2:
			st.set_normal(Vector3.RIGHT)
			st.set_uv2(Vector2(0.0, 0.0))
			st.add_vertex(Vector3(PAGE_W - 0.002, float(t), (float(j) - 0.5) * (PAGE_H - 0.004)))
	for k: int in [0, 1, 2, 1, 3, 2]:
		st.add_index(k)
	base = 4
	# Kopf- und Fussschnitt
	for e: float in [-1.0, 1.0]:
		var n := 32
		for t in 2:
			for i in n + 1:
				st.set_normal(Vector3(0.0, 0.0, e))
				st.set_uv2(Vector2(1.0, 0.0))
				st.add_vertex(Vector3(pow(float(i) / n, 1.25) * (PAGE_W - 0.002), float(t), e * (PAGE_H * 0.5 - 0.002)))
		for i in n:
			var a := base + i
			var b := a + n + 1
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				st.add_index(k)
		base += 2 * (n + 1)
	return st.commit()


## Titel einmalig als Praegemaske fuer das Rueckenfeld zwischen zweitem und drittem Bund.
func _render_title(mat: ShaderMaterial) -> void:
	var size := Vector2i(512, 448)
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.size = size
	viewport.add_child(bg)
	var text := str(info.get("title", ""))
	var font: Font = preload("res://assets/textures/cover_font.otf")
	var rect := Rect2(50, 40, 412, 368)
	var fs := 110
	while fs > 24:
		var m := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
		var widest := 0.0
		for word in text.split(" "):
			widest = maxf(widest, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		if m.y <= rect.size.y and widest <= rect.size.x:
			break
		fs -= 4
	var label := Label.new()
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", fs)
	label.add_theme_constant_override("line_spacing", -8)
	label.add_theme_color_override("font_color", Color.WHITE)
	viewport.add_child(label)
	await RenderingServer.frame_post_draw
	if not is_instance_valid(viewport):
		return
	var img := viewport.get_texture().get_image()
	viewport.queue_free()
	if img == null or img.is_empty():
		return
	img.convert(Image.FORMAT_R8)
	img.generate_mipmaps()
	mat.set_shader_parameter("foil_tex", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("has_foil", true)
