class_name KeepsakeTable
extends Node3D
## Andenken auf dem Tisch. Neues Stück: Eintrag in PLACES und eine Funktion _build_<id>().

## id -> [Ort, Drehung in Grad, Radius zum Anklicken]
const PLACES: Dictionary = {
	"schuppe": [Vector3(-2.46, 0.0, 0.42), 24.0, 0.20],
	"klopfer": [Vector3(-2.24, 0.0, -0.66), -14.0, 0.19],
	"tasse": [Vector3(2.50, 0.0, 0.36), 12.0, 0.23],
	"brief": [Vector3(2.02, 0.0, -0.66), 74.0, 0.22],
	"schluessel": [Vector3(-2.42, 0.0, 1.14), 62.0, 0.19],
}
const _PROPS := preload("res://assets/models/props.glb")

var _items: Dictionary = {} ## id -> {node, light, lift}
var _hovered := ""
var _lit: Array[String] = []
var _clock := 0.0


func show_items(ids: Array[String]) -> void:
	for id: String in _items.keys():
		if not ids.has(id):
			_items[id].node.queue_free()
			_items.erase(id)
	for id in ids:
		if _items.has(id) or not PLACES.has(id):
			continue
		var n := Node3D.new()
		add_child(n)
		n.position = PLACES[id][0]
		n.rotation.y = deg_to_rad(PLACES[id][1])
		call("_build_" + id, n)
		var light := OmniLight3D.new()
		light.light_color = Color(0.55, 0.75, 1.0)
		light.light_energy = 0.0
		light.omni_range = 0.75
		light.position = PLACES[id][0] + Vector3(0.0, 0.26, 0.05)
		add_child(light)
		n.tree_exiting.connect(light.queue_free)
		_items[id] = {"node": n, "light": light, "lift": 0.0, "glow": 0.0}


func set_hovered(id: String) -> void:
	_hovered = id


## Diese Andenken leuchten.
func set_lit(ids: Array[String]) -> void:
	_lit = ids.duplicate()


func item_at(origin: Vector3, direction: Vector3) -> String:
	var best := INF
	var found := ""
	for id: String in _items:
		var center: Vector3 = PLACES[id][0] + Vector3(0.0, 0.06, 0.0)
		var along := (center - origin).dot(direction)
		if along > 0.0 and along < best and (origin + direction * along).distance_to(center) < PLACES[id][2]:
			best = along
			found = id
	return found


func _process(delta: float) -> void:
	_clock += delta
	for id: String in _items:
		var item: Dictionary = _items[id]
		var lit := _lit.has(id)
		item.lift = lerpf(item.lift, 1.0 if id == _hovered else 0.0, 1.0 - exp(-delta * 9.0))
		item.glow = lerpf(item.glow, (0.85 + 0.15 * sin(_clock * 2.1 + PLACES[id][0].x)) if lit else 0.0, 1.0 - exp(-delta * 5.0))
		item.node.position.y = 0.10 * item.lift
		item.node.rotation.x = deg_to_rad(12.0) * item.lift
		item.light.light_energy = 0.35 * item.lift + 1.7 * item.glow
		item.light.visible = item.light.light_energy > 0.01


# --- Modelle ----------------------------------------------------------------

static func _mesh(mesh: Mesh, mat: Material, parent: Node3D, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_schuppe(n: Node3D) -> void:
	var mi := _mesh(Aftermath.scale_mesh(), Aftermath.scale_material(), n)
	mi.scale = Vector3.ONE * 0.78


func _build_klopfer(parent: Node3D) -> void:
	var n := Node3D.new()
	parent.add_child(n)
	n.scale = Vector3.ONE * 1.15
	var iron := WorldMaterials.get_mat("steel")
	var plate := CylinderMesh.new()
	plate.top_radius = 0.100
	plate.bottom_radius = 0.112
	plate.height = 0.020
	_mesh(plate, iron, n, Vector3(0.0, 0.010, -0.07))
	var boss := SphereMesh.new()
	boss.radius = 0.046
	boss.height = 0.070
	_mesh(boss, iron, n, Vector3(0.0, 0.026, -0.09))
	for i in 4: # Nägel
		var a := TAU * (i + 0.5) / 4.0
		var nail := SphereMesh.new()
		nail.radius = 0.012
		nail.height = 0.018
		_mesh(nail, WorldMaterials.get_mat("steel"), n, Vector3(cos(a) * 0.082, 0.021, -0.07 + sin(a) * 0.082))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.078
	ring.outer_radius = 0.110
	ring.rings = 48
	var r := _mesh(ring, iron, n, Vector3(0.0, 0.034, 0.02))
	r.rotation.x = deg_to_rad(9.0)
	var knob := SphereMesh.new()
	knob.radius = 0.027
	knob.height = 0.046
	_mesh(knob, iron, n, Vector3(0.0, 0.024, 0.115))


func _build_tasse(parent: Node3D) -> void:
	var n := Node3D.new()
	parent.add_child(n)
	n.scale = Vector3.ONE * 1.4
	# Umriss von außen unten über den Rand nach innen: (Radius, Höhe)
	var outline: Array[Vector2] = [Vector2(0.0, 0.004), Vector2(0.060, 0.0), Vector2(0.066, 0.006), Vector2(0.064, 0.014), Vector2(0.086, 0.040),
			Vector2(0.100, 0.080), Vector2(0.106, 0.125), Vector2(0.109, 0.160), Vector2(0.107, 0.165), Vector2(0.103, 0.160),
			Vector2(0.099, 0.120), Vector2(0.092, 0.080), Vector2(0.070, 0.036), Vector2(0.0, 0.028)]
	const N := 56
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in outline:
		for i in N + 1:
			var a := TAU * i / N
			st.add_vertex(Vector3(sin(a) * p.x, p.y, cos(a) * p.x))
	for j in outline.size() - 1:
		for i in N:
			var a := j * (N + 1) + i
			for k: int in [a, a + N + 1, a + 1, a + 1, a + N + 1, a + N + 2]:
				st.add_index(k)
	st.generate_normals()
	var glaze := StandardMaterial3D.new()
	glaze.albedo_color = Color(0.80, 0.75, 0.66)
	glaze.roughness = 0.28
	glaze.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(st.commit(), glaze, n)
	var handle := TorusMesh.new()
	handle.inner_radius = 0.034
	handle.outer_radius = 0.054
	var h := _mesh(handle, glaze, n, Vector3(0.147, 0.092, 0.0))
	h.rotation.x = PI * 0.5
	var tea := CylinderMesh.new()
	tea.top_radius = 0.098
	tea.bottom_radius = 0.098
	tea.height = 0.002
	var liquid := StandardMaterial3D.new()
	liquid.albedo_color = Color(0.16, 0.055, 0.015)
	liquid.roughness = 0.06
	_mesh(tea, liquid, n, Vector3(0.0, 0.126, 0.0))
	# Siebenzackiger Stern, auf die Wölbung gelegt, dem Betrachter zugewandt
	var star := SurfaceTool.new()
	star.begin(Mesh.PRIMITIVE_TRIANGLES)
	const POINTS := 14
	for i in POINTS:
		for corner: Vector2 in [Vector2.ZERO, _star_point(i + 1), _star_point(i)]:
			star.add_vertex(_on_cup(corner + Vector2(-0.85, 0.092)))
	star.generate_normals()
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(0.05, 0.20, 0.75)
	blue.emission_enabled = true
	blue.emission = Color(0.01, 0.04, 0.16)
	blue.roughness = 0.25
	blue.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(star.commit(), blue, n)


static func _star_point(i: int) -> Vector2:
	var a := TAU * i / 14.0
	var r := 0.052 if i % 2 == 0 else 0.022
	return Vector2(sin(a) * r / 0.1, cos(a) * r)


## x = Winkel, y = Höhe
static func _on_cup(p: Vector2) -> Vector3:
	var r := (lerpf(0.086, 0.100, (p.y - 0.040) / 0.040) if p.y < 0.080 else lerpf(0.100, 0.106, (p.y - 0.080) / 0.045)) + 0.0015
	return Vector3(sin(p.x) * r, p.y, cos(p.x) * r)


func _build_brief(n: Node3D) -> void:
	const NX := 24
	const NZ := 30
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in NZ + 1:
		for i in NX + 1:
			var u := float(i) / NX
			var v := float(j) / NZ
			var fold := absf(fposmod(v * 3.0, 1.0) - 0.5) * 0.018 # zweimal gefaltet
			var curl := 0.055 * pow(maxf(u + v - 1.35, 0.0) / 0.65, 2.0) + 0.030 * pow(maxf(0.35 - u - v, 0.0) / 0.35, 2.0)
			var wave := 0.004 * sin(u * 11.0 + v * 5.0)
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3((u - 0.5) * 0.30, 0.006 + fold + curl + maxf(wave, 0.0), (v - 0.5) * 0.40))
	for j in NZ:
		for i in NX:
			var a := j * (NX + 1) + i
			for k: int in [a, a + 1, a + NX + 1, a + 1, a + NX + 2, a + NX + 1]:
				st.add_index(k)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _letter_picture()
	mat.roughness = 0.42
	mat.metallic_specular = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mesh(st.commit(), mat, n)
	var wax := CylinderMesh.new()
	wax.top_radius = 0.026
	wax.bottom_radius = 0.032
	wax.height = 0.009
	_mesh(wax, WorldMaterials.get_mat("wax_red"), n, Vector3(0.055, 0.021, 0.125))


## Verlaufene Handschrift auf fleckigem Papier mit ausgefranstem Rand.
static func _letter_picture() -> ImageTexture:
	const W := 240
	const H := 320
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.018
	noise.fractal_octaves = 4
	var img := Image.create(W, H, true, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var stain := noise.get_noise_2d(x, y)
			var edge := minf(minf(x, W - 1 - x), minf(y, H - 1 - y)) + noise.get_noise_2d(x * 3.0, y * 3.0 + 900.0) * 9.0
			var c := Color(0.60, 0.53, 0.40).lerp(Color(0.33, 0.27, 0.18), clampf(0.35 + stain * 1.5, 0.0, 1.0))
			c = c.lerp(Color(0.16, 0.11, 0.07), 1.0 - smoothstep(2.0, 16.0, edge))
			c.a = 1.0 if edge > 1.5 else 0.0
			img.set_pixel(x, y, c)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for line in 9:
		var x := 28.0
		var base := 40.0 + line * 23.0
		var stop := W - 30.0 - rng.randf() * (110.0 if line in [3, 8] else 24.0)
		while x < stop:
			var word := rng.randf_range(14.0, 42.0)
			var phase := rng.randf() * 6.0
			var t := 0.0
			while t < word and x + t < stop:
				var height := sin(t * 1.15 + phase) * 3.6 + sin(t * 0.43 + phase) * 2.4
				for dy in 2:
					var at := Vector2i(int(x + t), int(base + height) + dy)
					var washed := clampf(0.80 - maxf(noise.get_noise_2d(at.x * 1.4 + 300.0, at.y * 1.4), 0.0) * 2.4, 0.12, 0.80)
					img.set_pixelv(at, img.get_pixelv(at).lerp(Color(0.05, 0.05, 0.10), washed))
				t += 0.4
			x += word + 9.0
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_schluessel(n: Node3D) -> void:
	var props := _PROPS.instantiate()
	_mesh((props.find_child("key", true, false) as MeshInstance3D).mesh, WorldMaterials.get_mat("brass_new"), n).scale = Vector3.ONE * 1.15
	props.free()
