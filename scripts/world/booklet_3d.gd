class_name Booklet3D
extends Book3D
## Duennes Comicheft im US-Format: glaenzender Umschlag, zwei Klammern, glatt beschnittene Seiten.
## Nutzt die Blattkurven des Buches; der Umschlag ist selbst ein Blatt, das umgeschlagen wird.

const PAGE_RATIO := 1.5                ## 2:3 statt des Buchformats
const THICK := 0.012                   ## alle Seiten zusammen, geschlossen
const BASE := 0.004                    ## Rueckumschlag ueber dem Tisch
const UNDER := 4                       ## sichtbare Lagen unter der obersten Seite
const SHUT_X := CLOSED_CENTER.x - PAGE_W * 0.5 ## Falz des geschlossenen Hefts
const PRINT_TINT := Color(1.0, 0.97, 0.92)

static var _shaders := {}

var _wrap: ShaderMaterial              ## Vorderumschlag
var _sheets: Array = [[], []]          ## je Seite: MeshInstance3D der Lagen darunter
var _staples: Array[MeshInstance3D] = []


func setup(data: Dictionary) -> void:
	info = data
	_block = Node3D.new()
	_block.scale.z = PAGE_RATIO * PAGE_W / PAGE_H
	add_child(_block)
	var page_mesh := _grid_mesh(48, 28)
	var leaf_mesh := _grid_mesh(56, 28)
	var back := _instance(leaf_mesh, _print_mat(_LEAF_SHADER, 1.0), _block)
	var dark := _flat(data.get("cover_color", Color("#3a0d10")))
	for tex in ["front", "back"]:
		_set_tex(back.material_override, tex + "_tex", tex + "_premul", tex + "_ink", dark)
	back.material_override.set_shader_parameter("lift_r", -THICK - 0.001)
	for side in 2:
		for k in UNDER:
			var layer := _instance(leaf_mesh, _print_mat(_LEAF_SHADER, 1.0), _block)
			layer.position.x = (1.0 if side == 1 else -1.0) * 0.0022 * (k + 1)
			layer.material_override.set_shader_parameter("turn", float(1 - side))
			layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_sheets[side].append(layer)
	_page_r = _instance(page_mesh, _print_mat(_PAGE_SHADER, 1.0), _block)
	_page_l = _instance(page_mesh, _print_mat(_PAGE_SHADER, -1.0), _block)
	_page_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_page_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in max_sheets():
		var leaf := _instance(leaf_mesh, _print_mat(_LEAF_SHADER, 1.0), _block)
		leaf.visible = false
		_leaves.append(leaf)
	var cover := _instance(leaf_mesh, _print_mat(_LEAF_SHADER, 1.0), _block)
	_wrap = cover.material_override
	_wrap.set_shader_parameter("gloss", 0.8)
	_wrap.set_shader_parameter("curl", 1.25)
	var picture := str(data.get("cover_picture", ""))
	_set_tex(_wrap, "front_tex", "front_premul", "front_ink", load(picture) if ResourceLoader.exists(picture) else dark)
	for m: MeshInstance3D in _block.get_children():
		m.custom_aabb = AABB(Vector3(-1.1, -0.1, -0.8), Vector3(2.2, 1.4, 1.6))
	var wire := CapsuleMesh.new()
	wire.radius = 0.0035
	wire.height = 0.075
	wire.radial_segments = 8
	wire.rings = 2
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.72, 0.72, 0.74)
	steel.metallic = 1.0
	steel.roughness = 0.3
	for z: float in [-0.40, 0.40]:
		var staple := _instance(wire, steel, _block)
		staple.rotation.x = PI * 0.5
		staple.position.z = z
		_staples.append(staple)
	set_page(0, null)
	set_page(1, null)
	apply_pose()


func fan_leaves() -> int:
	return 0


func max_sheets() -> int:
	return 1


func sound(_what: String) -> String:
	return "page_turn"


## Die linke Seite ist beim Auf- und Zuklappen die Innenseite des Umschlags.
func set_page(side: int, tex: Texture2D) -> void:
	super(side, tex)
	if side == 0:
		_set_tex(_wrap, "back_tex", "back_premul", "back_ink", tex)


func begin_turn(_count: int, _forward: bool) -> void:
	pass


func end_turn(_count: int, _forward: bool) -> void:
	pass


## Druckfarben sollen neutral bleiben: Die Stimmung faerbt nur das Licht im Raum.
func set_page_mood(_effect: String, _tint: Color, _amount: float) -> void:
	pass


func set_finish(_kind: String) -> void:
	pass


func set_wet(_source: Vector3, _reach: float, _amount: float, _soaked: bool) -> void:
	pass


func stir(_blink: float, _twitch: float) -> void:
	pass


func apply_ribbons() -> void:
	pass


func apply_pose() -> void:
	var fold := smoothstep(0.35, 1.0, cover_open)
	_block.position.x = lerpf(SHUT_X, 0.0, fold)
	var pr := side_params(1)
	var pl := side_params(0)
	for mat in _mats:
		mat.set_shader_parameter("side_r", pr)
		mat.set_shader_parameter("side_l", pl)
		mat.set_shader_parameter("self_light", self_light)
		mat.set_shader_parameter("relaxed", 0.45)
	_wrap.set_shader_parameter("turn", cover_open)
	_wrap.set_shader_parameter("lift_r", 0.0016)
	_wrap.set_shader_parameter("lift_l", -THICK * left_share - 0.0012)
	_wrap.set_shader_parameter("self_light", maxf(self_light, highlight * 1.6))
	for side in 2:
		var share := left_share if side == 0 else 1.0 - left_share
		for k in UNDER:
			var layer: MeshInstance3D = _sheets[side][k]
			layer.visible = share > 0.002
			layer.material_override.set_shader_parameter("lift_l" if side == 0 else "lift_r", -THICK * share * (k + 1.0) / (UNDER + 1.0))
	_page_l.visible = left_share > 0.002
	for staple in _staples: # geschlossen auf dem Ruecken, offen im Falz
		staple.position.y = maxf(pr.x, pl.x) + 0.001
		staple.visible = cover_open < 0.02 or cover_open > 0.98


## Heft statt Seitenblock: flach, aufgeschlagen leicht gewoelbt.
func side_params(side: int) -> Vector4:
	var share := left_share if side == 0 else 1.0 - left_share
	return Vector4(BASE + THICK * share, 0.24 * relax, 0.13, 0.042 * relax)


func hit_closed(origin: Vector3, dir: Vector3, xform: Transform3D) -> float:
	var inv := xform.affine_inverse()
	var o := inv * origin
	var box := AABB(Vector3(SHUT_X - 0.02, 0.0, -PAGE_RATIO * 0.5 - 0.02), Vector3(PAGE_W + 0.04, 0.05, PAGE_RATIO + 0.04))
	var hit: Variant = box.intersects_ray(o, inv.basis * dir)
	return INF if hit == null else o.distance_to(hit)


func _print_mat(shader: Shader, side: float) -> ShaderMaterial:
	var mat := _page_mat(shader, side)
	mat.shader = _comic_shader(shader)
	mat.set_shader_parameter("self_tint", PRINT_TINT)
	return mat


## Dieselben Blattkurven, aber glattes Papier mit Vierfarbdruck.
static func _comic_shader(plain: Shader) -> Shader:
	if not _shaders.has(plain):
		var out := Shader.new()
		out.code = plain.code.replace('#include "', '#include "res://shaders/').replace("shader_type spatial;", "shader_type spatial;\n#define COMIC")
		_shaders[plain] = out
	return _shaders[plain]


static func _flat(color: Color) -> Texture2D:
	var image := Image.create(4, 4, false, Image.FORMAT_RGB8)
	image.fill(color)
	return ImageTexture.create_from_image(image)
