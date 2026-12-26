class_name WorldMaterials
extends RefCounted
## Gemeinsame Materialien, nach dem Materialnamen in den .glb-Dateien benannt.

const T := "res://assets/textures/"
static var _cache: Dictionary = {}


static func clear() -> void:
	_cache.clear()


static func get_mat(id: String) -> Material:
	if not _cache.has(id):
		_cache[id] = _make(id)
	return _cache[id]


## Ersetzt die Platzhaltermaterialien eines importierten Modells.
static func dress(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m != null:
				mi.set_surface_override_material(i, get_mat(m.resource_name))
	for c in node.get_children():
		dress(c)


static func _std(color: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func _wood(color: Color, scale: float, turn := false) -> StandardMaterial3D:
	var m := _std(color, 0.62)
	m.albedo_texture = load(T + "beam_albedo.jpg")
	m.normal_enabled = true
	m.normal_texture = load(T + "beam_normal.jpg")
	m.normal_scale = 0.9
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	if turn:
		m.uv1_offset = Vector3(0.3, 0.3, 0.3)
	return _uneven(m)


## Grosse Flecken aus Russ und Alter, damit sich die Textur nicht sichtbar wiederholt.
static func _uneven(m: StandardMaterial3D) -> StandardMaterial3D:
	m.detail_enabled = true
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_albedo = _blotches()
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.uv2_triplanar = true
	m.uv2_scale = Vector3(0.17, 0.17, 0.17)
	m.albedo_color = Color(m.albedo_color.r * 1.2, m.albedo_color.g * 1.2, m.albedo_color.b * 1.2)
	m.normal_scale *= 1.4
	return m


## Das Rauschen, nur zu einem Drittel deckend: Godot blendet mit dem Alphawert auch das Relief weg.
static func _blotches() -> Texture2D:
	if not _cache.has("blotches"):
		var img := (load(T + "noise.png") as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		var data := img.get_data()
		for i in range(3, data.size(), 4):
			data[i] = 85
		img = Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, data)
		img.generate_mipmaps()
		_cache["blotches"] = ImageTexture.create_from_image(img)
	return _cache["blotches"]


static func _make(id: String) -> Material:
	match id:
		"table":
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/table.gdshader")
			m.set_shader_parameter("albedo_tex", load(T + "wood_albedo.jpg"))
			m.set_shader_parameter("normal_tex", load(T + "wood_normal.jpg"))
			m.set_shader_parameter("rough_tex", load(T + "wood_rough.jpg"))
			m.set_shader_parameter("height_tex", load(T + "wood_height.jpg"))
			m.set_shader_parameter("noise_tex", load(T + "noise.png"))
			m.set_shader_parameter("tone", Color(0.95, 0.92, 0.84))
			m.set_shader_parameter("rough_scale", 1.35)
			return m
		"elixir_glass", "elixir_liquid":
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/%s.gdshader" % id)
			if id == "elixir_liquid":
				m.set_shader_parameter("noise_tex", load(T + "noise.png"))
				m.set_shader_parameter("wood_tex", load(T + "wood_albedo.jpg"))
			return m
		"bubble": return _std(Color(0.55, 0.12, 0.11), 0.12)
		"cork_new":
			var m := _std(Color(0.47, 0.30, 0.16), 0.95)
			m.normal_enabled = true
			m.normal_texture = load(T + "stone_normal.jpg")
			m.normal_scale = 0.8
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(2.5, 2.5, 2.5)
			return m
		"twine": return _std(Color(0.47, 0.34, 0.19), 0.95)
		"strap_new":
			var m := _std(Color(0.20, 0.092, 0.045), 0.68)
			m.normal_enabled = true
			m.normal_texture = load(T + "leather_normal.jpg")
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(2.5, 2.5, 2.5)
			return m
		"seal_strip":
			var m := (get_mat("parchment") as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.albedo_color = Color(0.62, 0.50, 0.36)
			return m
		"label":
			var m := _std(Color(0.92, 0.88, 0.80), 0.92)
			m.albedo_texture = load(T + "label.png")
			m.emission_enabled = true # Streiflicht, damit die Schrift lesbar bleibt
			m.emission = Color.BLACK
			m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
			m.emission_texture = load(T + "label.png")
			m.emission_energy_multiplier = 0.10
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			return m
		"wax_new":
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/wax.gdshader")
			m.set_shader_parameter("noise_tex", load(T + "noise.png"))
			m.set_shader_parameter("top", 2.0)
			return m
		"wood": return _wood(Color(0.62, 0.40, 0.24), 0.9)
		"wood_floor": return _wood(Color(0.30, 0.22, 0.16), 0.2)
		"beam": return _wood(Color(0.34, 0.23, 0.15), 0.30)
		"rubble": # Bruchsteinwand: wie der Kamin, aber dunkler und ohne dessen Russfahne
			var m := (get_mat("hearth") as ShaderMaterial).duplicate() as ShaderMaterial
			m.set_shader_parameter("wall", 1.0)
			return m
		"rubble_mortar":
			var m := (get_mat("mortar") as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.albedo_color = Color(0.13, 0.115, 0.095)
			return m
		"hearth", "char", "embers":
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/%s.gdshader" % id)
			m.set_shader_parameter("noise_tex", load(T + "noise.png"))
			if id == "hearth":
				m.set_shader_parameter("albedo_tex", load(T + "hearth_albedo.jpg"))
				m.set_shader_parameter("normal_tex", load(T + "hearth_normal.jpg"))
			return m
		"mortar":
			var m := _std(Color(0.24, 0.215, 0.18), 0.98)
			m.normal_enabled = true
			m.normal_texture = load(T + "leather_normal.jpg")
			m.normal_scale = 0.8
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(1.3, 1.3, 1.3)
			return m
		"stave", "hoop_mug":
			var iron := id == "hoop_mug"
			var m := _std(Color(1.5, 1.5, 1.55) if iron else Color(1.15, 1.1, 1.05), 0.48 if iron else 0.52, 0.55 if iron else 0.0)
			m.albedo_texture = load(T + "stave_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = load(T + "stave_normal.jpg")
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			return m
		"rivet": return _brass(Color(0.36, 0.35, 0.34), 0.34)
		"hoop":
			var m := _brass(Color(0.085, 0.08, 0.078), 0.52)
			m.metallic = 0.7
			m.normal_scale = 0.5
			return m
		"stone":
			var m := _std(Color(0.95, 0.85, 0.74), 0.9)
			m.albedo_texture = load(T + "stone_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = load(T + "stone_normal.jpg")
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.36, 0.36, 0.36)
			return _uneven(m)
		"brass": return _brass(Color(0.86, 0.58, 0.24), 0.34)
		"brass_old": return _brass(Color(0.37, 0.285, 0.15), 0.44)
		"brass_new": return _brass(Color(0.60, 0.47, 0.27), 0.34)
		"gold": return _brass(Color(1.0, 0.74, 0.36), 0.30)
		"iron": return _brass(Color(0.17, 0.185, 0.21), 0.42)
		"steel": return _brass(Color(0.34, 0.34, 0.36), 0.42)
		"wax":
			var m := _std(Color(0.93, 0.83, 0.62), 0.45)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.45, 0.12)
			m.emission_energy_multiplier = 0.16
			m.rim_enabled = true
			m.rim = 0.25
			return m
		"wax_red":
			var m := _std(Color(0.50, 0.018, 0.016), 0.30)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.10, 0.03)
			m.emission_energy_multiplier = 0.03
			m.clearcoat_enabled = true
			m.clearcoat = 0.4
			return m
		"wick": return _std(Color(0.03, 0.02, 0.02), 1.0)
		"strap":
			var m := _std(Color(0.15, 0.070, 0.036), 0.78)
			m.metallic_specular = 0.22
			m.normal_enabled = true
			m.normal_texture = load(T + "leather_normal.jpg")
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(2, 2, 2)
			return m
		"foam_new":
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/foam.gdshader")
			return m
		"ink": return _std(Color(0.01, 0.01, 0.02), 0.08)
		"ceramic": return _std(Color(0.10, 0.13, 0.17), 0.22)
		"bone": return _std(Color(0.82, 0.74, 0.58), 0.4)
		"cork": return _std(Color(0.40, 0.26, 0.14), 0.9)
		"ribbon": return _std(Color(0.38, 0.03, 0.03), 0.6)
		"feather":
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/feather.gdshader")
			m.set_shader_parameter("noise_tex", load(T + "noise.png"))
			return m
		"quillshaft": return _std(Color(0.85, 0.76, 0.55), 0.5)
		"parchment":
			var m := _std(Color(0.88, 0.80, 0.68), 0.9)
			m.albedo_texture = load(T + "sheet_a.jpg")
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			return m
		"glass_green": return _glass(Color(0.02, 0.10, 0.05))
		"glass_amber": return _glass(Color(0.20, 0.07, 0.01))
		"glass_red": return _glass(Color(0.20, 0.01, 0.02))
		"soot": return _std(Color(0.02, 0.015, 0.012), 1.0)
		"wall_banner", "wall_skull":
			var m := _std(Color(0.88, 0.80, 0.78) if id == "wall_banner" else Color(0.95, 0.95, 0.95), 0.95 if id == "wall_banner" else 0.62)
			m.metallic_specular = 0.15 if id == "wall_banner" else 0.4
			m.albedo_texture = load(T + id + ".png")
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			return m
		"wall_shield", "wall_frame", "wall_torch":
			var m := _std(Color(1.1, 1.05, 1.0), 0.55 if id == "wall_shield" else 0.75)
			m.albedo_texture = load(T + id + ".jpg")
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			return m
		"hammered":
			var m := _brass(Color(0.23, 0.22, 0.215), 0.46)
			m.metallic = 0.6
			m.normal_scale = 0.7
			return m
		"blade":
			var m := _brass(Color(0.50, 0.50, 0.50), 0.40)
			m.metallic = 0.65
			return m
		"lantern_glass":
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/lantern_glass.gdshader")
			m.set_shader_parameter("noise_tex", load(T + "noise.png"))
			m.set_shader_parameter("glass_tex", load(T + "lantern_glass.jpg"))
			return m
		"moonglass":
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/moonglass.gdshader")
			m.set_shader_parameter("noise_tex", load(T + "noise.png"))
			return m
		"glow": return _glow(Color(1.0, 0.55, 0.18), 6.0)
	return _std(Color(0.5, 0.4, 0.3), 0.7)


static func _brass(color: Color, rough: float) -> StandardMaterial3D:
	var m := _std(color, rough * 1.2, 0.95)
	m.normal_enabled = true
	m.normal_texture = load(T + "stone_normal.jpg")
	m.normal_scale = 0.10
	m.roughness_texture = load(T + "leather_rough.jpg")
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(1.7, 1.7, 1.7)
	return m


static func _glass(color: Color) -> StandardMaterial3D:
	var m := _std(color, 0.08)
	m.metallic_specular = 0.8
	m.rim_enabled = true
	m.rim = 0.6
	m.rim_tint = 0.8
	return m


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := _std(color, 1.0)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
