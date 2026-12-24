class_name TavernSet
extends Node3D
## Kulisse: Tisch, Requisiten, Schankraum, Licht und Staub.

const _PROPS := preload("res://assets/models/props.glb")
const _ROOM := preload("res://assets/models/room.glb")

const _ELIXIR := preload("res://assets/models/elixir.glb")
const _CANDLE := preload("res://assets/models/candle.glb")
const ELIXIR_POS := Vector3(1.96, 0.0, -1.42)
const CANDLE_POS := Vector3(-2.06, 0.0, -1.52)
const TABLE_LAYER := 8 ## eigene Ebene, damit Lichtflecken nur den Tisch treffen

var environment: Environment
var read_light: SpotLight3D
var key_light: SpotLight3D
var _glowing: Array[ShaderMaterial] = [] ## Flammen und Kerzenwachs
var _lamps: Array[Dictionary] = []        ## Lichter mit Ruhewerten und Rolle
var _mist: Array[MeshInstance3D] = []
var _voices := 0
var _elixir_group: Node3D
var _tall_candle: Node3D
var _read_home := Transform3D.IDENTITY
var _read_color := Color.WHITE
var _key_color := Color.WHITE
var _ambient := Color.WHITE
var _mood := 0.0
var _dark := 0.0
var _bright_ambient := 1.0
var _coin: Mesh
var reading_candle: FlickerLight ## Kerze am Rand der Leseansicht, im Menue aus

var _props: Node


func _ready() -> void:
	_build_environment()
	_props = _PROPS.instantiate()
	var room := _ROOM.instantiate()
	WorldMaterials.dress(room)
	add_child(room)
	(room.find_child("barrels", true, false) as Node3D).visible = false
	for b: Vector4 in [Vector4(-6.6, -3.0, -6.3, 2.3), Vector4(-5.0, -3.0, -6.5, 2.0), Vector4(-5.9, -1.0, -6.5, 1.8)]:
		var barrel := _scan("wine_barrel_01", "", Vector3(b.x, b.y, b.z), b.w)
		barrel.rotate_y(b.x * 3.0)
	var lantern := room.find_child("lantern", true, false) as Node3D
	var lantern_glow := room.find_child("lanternglow", true, false) as Node3D
	for n in [lantern, lantern_glow]:
		n.position = Vector3(2.35, 1.5, -5.2)
	_table()
	_dress_table()
	_props.free()
	_fire()
	_lights()
	_dust()
	_quality()


func _remember(l: Light3D, role: String) -> void:
	_lamps.append({"light": l, "energy": l.base_energy if l is FlickerLight else l.light_energy, "color": l.light_color, "role": role})


## Lesestimmung mit Staerke m = 0..1. Bei 0 stehen exakt die Ausgangswerte.
func set_mood(look: Dictionary, m: float, clock: float) -> void:
	if m <= 0.0 and _mood <= 0.0:
		return
	_mood = m
	for d in _lamps:
		var goal: Array = look[d.role]
		d.light.light_color = (d.color as Color).lerp(goal[1], m)
		if d.light == reading_candle:
			continue # deren Staerke fuehrt Tavern
		var e: float = d.energy * lerpf(1.0, goal[0], m)
		if d.light is FlickerLight:
			d.light.base_energy = e
		else:
			d.light.light_energy = e
	var water: float = m * look.water
	for mat in _glowing:
		mat.set_shader_parameter("deep", water)
	WorldMaterials.get_mat("table").set("shader_parameter/deep", water)
	key_light.light_color = _key_color.lerp(look.key[1], m)
	read_light.light_color = _read_color.lerp(look.read[1], m)
	read_light.spot_angle = lerpf(34.0, look.cone, m)
	environment.ambient_light_color = _ambient.lerp(look.ambient, m)
	# Traeges Schwanken: das Licht wandert wie unter einer Wasseroberflaeche
	read_light.transform = _read_home
	if water > 0.0:
		read_light.position += Vector3(sin(clock * 0.47) * 0.30 + sin(clock * 0.29 + 1.0) * 0.16, 0.0, sin(clock * 0.36 + 2.0) * 0.20) * water
		if _mist.is_empty():
			_build_mist()
	for mi in _mist:
		mi.visible = water > 0.001
		(mi.material_override as ShaderMaterial).set_shader_parameter("amount", water)


## 1 = nur noch ein Rest von Licht.
func set_dark(amount: float) -> void:
	if amount <= 0.0 and _dark <= 0.0:
		return
	if _dark <= 0.0:
		_bright_ambient = environment.ambient_light_energy
	_dark = amount
	environment.ambient_light_energy = _bright_ambient * lerpf(1.0, 0.12, amount)
	key_light.light_energy *= lerpf(1.0, 0.03, amount)
	for light: FlickerLight in find_children("*", "FlickerLight", true, false):
		light.damp = lerpf(1.0, 0.08, amount)


func warm_mist(on: bool) -> void:
	if _mist.is_empty():
		_build_mist()
	for mi in _mist:
		mi.visible = on or _mood > 0.0


func coin_mesh() -> Mesh:
	return _coin


func _build_mist() -> void:
	for i in 2:
		var mi := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(9.0, 6.4)
		mi.mesh = plane
		mi.position = Vector3(0.0, 0.032 + 0.030 * i, 1.6)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/mist.gdshader")
		mat.set_shader_parameter("noise_tex", preload("res://assets/textures/noise.png"))
		mat.set_shader_parameter("seed", 0.37 * i)
		mi.material_override = mat
		mi.sorting_offset = -1.0 + 0.1 * i
		add_child(mi)
		_mist.append(mi)


## Nasse Stellen auf dem Tisch: (x, z, Drehung, 1) je Buch. Steht etwas unter Wasser,
## haben Elixier und grosse Kerze die Plaetze getauscht.
func set_wet_places(places: Array[Vector4]) -> void:
	var any := not places.is_empty()
	var list := PackedVector4Array()
	for i in 5:
		list.append(places[i] if i < places.size() else Vector4.ZERO)
	var mat := WorldMaterials.get_mat("table") as ShaderMaterial
	mat.set_shader_parameter("wets", list)
	mat.set_shader_parameter("any_wet", any)
	var shift := ELIXIR_POS - CANDLE_POS
	_elixir_group.position = -shift if any else Vector3.ZERO
	_tall_candle.position = shift if any else Vector3.ZERO
	mat.set_shader_parameter("flames", PackedVector3Array([Vector3(-0.01, 0.66, -2.62), (ELIXIR_POS if any else CANDLE_POS) + Vector3(0.0, 0.88, 0.0)]))


func set_drops(hits: Array[Vector3]) -> void:
	var list := PackedVector3Array()
	for i in 8:
		list.append(hits[i] if i < hits.size() else Vector3(0.0, 0.0, 99.0))
	(WorldMaterials.get_mat("table") as ShaderMaterial).set_shader_parameter("drops", list)


func set_effect(effect: String, on: bool) -> void:
	match effect:
		"licht":
			environment.sdfgi_enabled = on
			environment.ssil_enabled = on
		"spiegelungen":
			environment.ssr_enabled = on
		"umgebungsschatten":
			environment.ssao_enabled = on
		"nebel":
			environment.volumetric_fog_enabled = on
		"leuchten":
			environment.glow_enabled = on


func _build_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.006, 0.005, 0.007)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.60, 0.54, 0.52)
	environment.ambient_light_energy = 0.16
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_white = 8.0
	environment.tonemap_exposure = 1.55
	environment.sdfgi_enabled = true
	environment.sdfgi_cascades = 4
	environment.sdfgi_min_cell_size = 0.08
	environment.sdfgi_use_occlusion = true
	environment.sdfgi_read_sky_light = false
	environment.sdfgi_energy = 1.3
	environment.ssil_enabled = true
	environment.ssil_radius = 1.2
	environment.ssil_intensity = 0.8
	environment.ssr_enabled = true
	environment.ssr_max_steps = 48
	environment.ssr_fade_in = 0.1
	environment.ssr_depth_tolerance = 0.1
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_density = 0.0035
	environment.volumetric_fog_albedo = Color(0.9, 0.8, 0.7)
	environment.volumetric_fog_anisotropy = 0.35
	environment.volumetric_fog_length = 16.0
	environment.volumetric_fog_ambient_inject = 0.0
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.06
	environment.adjustment_saturation = 0.94
	environment.ssao_enabled = true
	environment.ssao_radius = 0.35
	environment.ssao_intensity = 2.2
	environment.glow_enabled = true
	environment.glow_intensity = 0.42
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.15
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	# Spiegelungen auf Gold, Messing, Glas und Lack: HDRI eines warm beleuchteten Schankraums
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = preload("res://assets/textures/warm_bar.hdr")
	sky_mat.energy_multiplier = 1.1
	var sky := Sky.new()
	sky.sky_material = sky_mat
	environment.sky_rotation = Vector3(0.0, 2.2, 0.0)
	environment.sky = sky
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)


func _table() -> void:
	var top := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(13.0, 7.8)
	top.mesh = plane
	var mat := WorldMaterials.get_mat("table") as ShaderMaterial
	mat.set_shader_parameter("tile", Vector2(13.0 / 6.4, 7.8 / 6.4))
	mat.set_shader_parameter("rings", PackedVector4Array([
		Vector4(2.62, 0.52, 0.27, 0.9), Vector4(-0.88, -0.98, 0.26, 0.8), Vector4(-0.62, -1.12, 0.26, 0.6), Vector4(0.86, 1.55, 0.27, 0.7),
		Vector4(1.75, 3.35, 0.27, 0.6), Vector4(-3.4, 0.1, 0.27, 0.8), Vector4(), Vector4()]))
	mat.set_shader_parameter("wax", PackedVector4Array([
		Vector4(-1.76, -1.28, 0.028, 0), Vector4(-1.72, -1.21, 0.013, 0), Vector4(2.42, -0.62, 0.034, 0), Vector4(2.37, -0.54, 0.015, 0),
		Vector4(), Vector4(), Vector4(), Vector4()]))
	top.material_override = mat
	top.layers = 1 | TABLE_LAYER
	top.position = Vector3(0.0, 0.0, 1.1)
	add_child(top)
	var edge := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(13.0, 0.22, 7.78)
	edge.mesh = box
	edge.position = Vector3(0.0, -0.113, 1.1)
	edge.material_override = WorldMaterials.get_mat("beam")
	add_child(edge)


func _put(id: String, pos: Vector3, yaw := 0.0, scl := 1.0, tilt := Vector3.ZERO) -> Node3D:
	var src := _props.find_child(id, true, false) as MeshInstance3D
	var n := MeshInstance3D.new()
	n.mesh = src.mesh
	add_child(n)
	n.basis = Basis(Vector3.UP, deg_to_rad(yaw)) * Basis.from_euler(tilt) * Basis.from_scale(Vector3.ONE * scl)
	n.position = pos
	WorldMaterials.dress(n)
	return n


func _dress_table() -> void:
	_coin = (_props.find_child("coin", true, false) as MeshInstance3D).mesh
	# Rand und Hintergrund; die Mitte gehoert den Buechern
	_put("tankard", Vector3(-3.25, 0.0, -2.0), 200.0, 1.15)
	_put("inkpot", Vector3(-2.72, 0.0, -0.45), 0.0, 1.0)
	_put("quill", Vector3(-2.72, 0.18, -0.45), 60.0, 1.0, Vector3(0.0, 0.0, 0.95))
	_elixir(ELIXIR_POS, 1.0)
	_candle(1, CANDLE_POS, 1.08, 200.0, 1.0)
	_candle(2, Vector3(2.72, 0.0, -0.78), 1.02, -35.0, 0.45)
	_candle(3, Vector3(0.0, 0.0, -2.62), 0.90, 120.0, 0.25)
	# Nur in der Leseansicht am Rand zu sehen
	_candle(3, Vector3(-1.76, 0.0, 2.62), 0.86, 160.0, 0.6, false)
	_put("scroll", Vector3(3.05, 0.0, -1.75), 24.0, 1.15)
	var chest := _scan("treasure_chest", "", Vector3(3.55, 0.0, -2.45), 1.35)
	chest.rotate_y(deg_to_rad(-24.0))
	_put("key", Vector3(1.55, 0.0, 1.62), -35.0, 1.1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	_coins(rng, Vector3(2.35, 0.0, 1.42), 9, 0.26)
	_coins(rng, Vector3(-1.62, 0.0, 3.45), 4, 0.16)
	_coins(rng, Vector3(3.35, 0.0, 0.25), 11, 0.30)
	for i in 6:
		_put("coin", Vector3(2.62 + rng.randf_range(-0.008, 0.008), 0.007 + i * 0.0142, 1.24 + rng.randf_range(-0.008, 0.008)), rng.randf() * 360.0)
	_put("d6", Vector3(-3.35, 0.0452, 0.75), 20.0)
	_put("d6", Vector3(-3.18, 0.0452, 0.95), 63.0)


## Gescanntes Modell (Poly Haven, CC0). part leer = ganzes Modell. Ursprung wird auf die Standflaeche gesetzt.
func _scan(id: String, part: String, pos: Vector3, scl: float) -> Node3D:
	var model := (load("res://assets/models/scans/%s/%s.gltf" % [id, id]) as PackedScene).instantiate() as Node3D
	var holder := Node3D.new()
	add_child(holder)
	if part.is_empty():
		holder.add_child(model)
	else:
		var src := model.find_child(part, true, false) as MeshInstance3D
		var mi := MeshInstance3D.new()
		mi.mesh = src.mesh
		holder.add_child(mi)
		model.free()
		var box := mi.mesh.get_aabb()
		mi.position = -Vector3(box.get_center().x, box.position.y if id == "brass_goblets" else box.get_center().y, box.get_center().z)
	holder.scale = Vector3.ONE * scl
	holder.position = pos
	return holder


func _coins(rng: RandomNumberGenerator, center: Vector3, count: int, radius: float) -> void:
	var placed: Array[Vector2] = []
	for i in count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radius
		var p := Vector2(cos(a), sin(a)) * r
		var layer := 0
		for q in placed:
			if q.distance_to(p) < 0.12:
				layer += 1
		placed.append(p)
		_put("coin", center + Vector3(p.x, 0.007 + layer * 0.0135, p.y), rng.randf() * 360.0, 1.0,
				Vector3(rng.randf_range(-0.05, 0.05), 0.0, rng.randf_range(-0.05, 0.05)) if layer > 0 else Vector3.ZERO)


func _part(src: Node, id: String, parent: Node3D) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = (src.find_child(id, true, false) as MeshInstance3D).mesh
	parent.add_child(n)
	WorldMaterials.dress(n)
	return n


## Elixierflasche: Fluessigkeit undurchsichtig, das Glas davor bricht das fertige Bild.
func _elixir(pos: Vector3, scl: float) -> void:
	var src := _ELIXIR.instantiate()
	_elixir_group = Node3D.new()
	add_child(_elixir_group)
	var root := Node3D.new()
	_elixir_group.add_child(root)
	root.position = pos
	root.scale = Vector3.ONE * scl
	root.rotation.y = deg_to_rad(-8.0)
	for id: String in ["liquid", "bubbles", "cork", "twine", "leather", "seal", "label", "glass"]:
		_part(src, id, root)
	(root.get_child(root.get_child_count() - 1) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	src.free()
	# Rotes Licht, das durch die Flasche auf den Tisch faellt
	var light := Decal.new()
	light.texture_emission = preload("res://assets/textures/caustic.png")
	light.albedo_mix = 0.0
	light.emission_energy = 0.55
	light.size = Vector3(1.25, 0.3, 1.0) * scl
	light.cull_mask = TABLE_LAYER
	light.position = pos + Vector3(0.36, 0.0, 0.16) * scl
	light.rotation.y = deg_to_rad(-20.0)
	_elixir_group.add_child(light)


func _candle(kind: int, pos: Vector3, scl: float, yaw: float, light: float, smoking := true) -> void:
	var wick: float = [0.52, 0.40, 0.29][kind - 1]
	var src := _CANDLE.instantiate()
	var group := Node3D.new()
	add_child(group)
	if kind == 1:
		_tall_candle = group
	var root := Node3D.new()
	group.add_child(root)
	root.position = pos
	root.scale = Vector3.ONE * scl
	root.rotation.y = deg_to_rad(yaw)
	_part(src, "holder", root)
	if kind < 3:
		_part(src, "puddle_%d" % kind, root)
	var body := _part(src, "candle_%d" % kind, root)
	body.position.y = 0.196
	src.free()
	var wax_mat := (WorldMaterials.get_mat("wax_new") as ShaderMaterial).duplicate() as ShaderMaterial
	wax_mat.set_shader_parameter("top", wick)
	_glowing.append(wax_mat)
	for i in body.mesh.get_surface_count():
		if body.mesh.surface_get_material(i).resource_name == "wax_new":
			body.set_surface_override_material(i, wax_mat)
	var tip := pos + root.basis * Vector3(-0.012, 0.196 + wick + 0.012, 0.003)
	var noise: Texture2D = preload("res://assets/textures/noise.png")
	for smoke: bool in [false, true]:
		if smoke and not smoking:
			continue
		var mi := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.24, 0.62) if smoke else Vector2(0.155, 0.29)
		quad.center_offset = Vector3(0.0, 0.29 if smoke else 0.128, 0.0)
		mi.mesh = quad
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/smoke.gdshader") if smoke else preload("res://shaders/flame.gdshader")
		mat.set_shader_parameter("noise_tex", noise)
		mat.set_shader_parameter("seed", fposmod(pos.x * 0.37 + pos.z, 1.0))
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-0.3, -0.1, -0.3), Vector3(0.6, 1.1, 0.6))
		mi.position = tip + Vector3(0.0, 0.20 if smoke else 0.0, 0.0)
		group.add_child(mi)
		if not smoke:
			_glowing.append(mat)
	if light > 0.0:
		var l := FlickerLight.new()
		l.light_color = Color(1.0, 0.70, 0.42)
		l.base_energy = 1.25 * light
		l.voice = [15, 19, 23, 26][_voices]
		_voices += 1
		l.light_specular = 0.3
		l.omni_range = 5.5
		l.omni_attenuation = 1.25
		l.light_size = 0.045 if light >= 1.0 else 0.0 # weiche Halbschatten nur fuer die grosse Kerze
		l.shadow_blur = 1.6
		l.shadow_enabled = light > 0.3
		l.shadow_bias = 0.03
		l.shadow_normal_bias = 0.8
		l.light_volumetric_fog_energy = 1.0
		l.position = tip + Vector3(0.0, 0.20, 0.0)
		group.add_child(l)
		_remember(l, "candle")
		if not smoking:
			reading_candle = l


func _fire() -> void:
	for i in 3:
		var q := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(1.6 - i * 0.25, 1.45 - i * 0.25)
		q.mesh = quad
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/fire.gdshader")
		m.set_shader_parameter("noise_tex", preload("res://assets/textures/noise.png"))
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.position = Vector3(-1.6 + (i - 1) * 0.12, -0.72 - i * 0.11, -6.95 + i * 0.13)
		add_child(q)


func _lights() -> void:
	# Hauptlicht: Laterne ueber dem Tisch
	key_light = SpotLight3D.new()
	key_light.light_color = Color(1.0, 0.88, 0.74)
	key_light.light_energy = 8.5
	key_light.spot_range = 11.0
	key_light.spot_angle = 40.0
	key_light.spot_angle_attenuation = 1.3
	key_light.spot_attenuation = 1.0
	key_light.light_size = 0.22
	key_light.shadow_enabled = true
	key_light.shadow_bias = 0.03
	key_light.shadow_normal_bias = 1.0
	key_light.shadow_blur = 1.8
	key_light.shadow_opacity = 0.9
	add_child(key_light)
	key_light.look_at_from_position(Vector3(-2.4, 5.4, -0.9), Vector3(0.15, 0.0, 0.35))
	# Leselicht: nur in der Leseposition an
	read_light = SpotLight3D.new()
	read_light.light_color = Color(1.0, 0.86, 0.69)
	read_light.light_energy = 0.0
	read_light.spot_range = 9.0
	read_light.spot_angle = 34.0
	read_light.spot_angle_attenuation = 0.8
	read_light.spot_attenuation = 0.8
	read_light.light_size = 0.42
	read_light.shadow_enabled = true
	read_light.shadow_bias = 0.025
	read_light.shadow_normal_bias = 0.8
	read_light.shadow_blur = 2.4
	read_light.shadow_opacity = 0.72
	add_child(read_light)
	read_light.look_at_from_position(Vector3(-2.3, 4.6, 0.7), Vector3(0.1, 0.0, 2.5))
	# Kaminfeuer im Hintergrund
	var fire := FlickerLight.new()
	fire.light_color = Color(1.0, 0.60, 0.32)
	fire.base_energy = 4.6
	fire.voice = 67
	fire.amount = 0.30
	fire.speed = 1.4
	fire.omni_range = 9.0
	fire.omni_attenuation = 1.1
	fire.position = Vector3(-1.6, -0.6, -6.0)
	add_child(fire)
	_remember(fire, "fire")
	var lan := FlickerLight.new()
	lan.light_color = Color(1.0, 0.60, 0.26)
	lan.base_energy = 3.0
	lan.voice = 68
	lan.amount = 0.08
	lan.omni_range = 6.0
	lan.position = Vector3(2.35, 1.7, -5.2)
	add_child(lan)
	_remember(lan, "fire")
	var shelf := OmniLight3D.new()
	shelf.light_color = Color(1.0, 0.62, 0.32)
	shelf.light_energy = 1.6
	shelf.omni_range = 4.0
	shelf.position = Vector3(6.2, 1.6, -5.6)
	add_child(shelf)
	_remember(shelf, "fire")
	var moon := OmniLight3D.new()
	moon.light_color = Color(0.40, 0.58, 1.0)
	moon.light_energy = 1.6
	moon.omni_range = 5.0
	moon.position = Vector3(-6.4, 1.4, -6.6)
	add_child(moon)
	_remember(moon, "moon")
	_read_home = read_light.transform
	_key_color = key_light.light_color
	_read_color = read_light.light_color
	_ambient = environment.ambient_light_color


func _dust() -> void:
	var p := GPUParticles3D.new()
	p.amount = 150
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.visibility_aabb = AABB(Vector3(-6, -1, -4), Vector3(12, 5, 9))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(4.0, 1.3, 2.4)
	pm.gravity = Vector3(0.0, 0.004, 0.0)
	pm.initial_velocity_min = 0.01
	pm.initial_velocity_max = 0.05
	pm.direction = Vector3(1.0, 0.3, 0.2)
	pm.spread = 120.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.12
	pm.turbulence_noise_scale = 3.0
	pm.scale_min = 0.4
	pm.scale_max = 1.3
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.8, 1.0])
	ramp.colors = PackedColorArray([Color(1, .7, .4, 0), Color(1, .72, .42, .5), Color(1, .75, .45, .22), Color(1, .72, .42, .5), Color(1, .7, .4, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = ramp
	pm.color_ramp = gt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.018, 0.018)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/screen_dust.gdshader")
	mat.set_shader_parameter("soft_tex", preload("res://assets/textures/soft.png"))
	quad.material = mat
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0.0, 1.35, -0.6)
	add_child(p)


func _quality() -> void:
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	RenderingServer.sub_surface_scattering_set_quality(RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM)
	RenderingServer.sub_surface_scattering_set_scale(0.06, 0.02)
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, true)
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
	# 2x MSAA fuer Geometrie, SMAA glaettet den Rest: im Bild wie 4x, aber deutlich billiger
	get_viewport().msaa_3d = Viewport.MSAA_2X
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	get_viewport().positional_shadow_atlas_size = 8192
