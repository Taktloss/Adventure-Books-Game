class_name Aftermath
extends Node3D
## Spuren eines Endes neben und auf einem geschlossenen Buch. Neue Art: Eintrag in KINDS
## und eine Funktion _build_<art>(). Liegt im System des geschlossenen Buchs.

## "dawn" ist "scale" ohne die Schuppe, wenn sie schon als Andenken auf dem Tisch liegt.
const KINDS: Array[String] = ["wet", "scale", "dawn", "gold", "scorched", "flesh"]
const EDGE := Book3D.HINGE + Book3D.COVER_W ## Vorderkante des Deckels
const FRONT := Book3D.COVER_H * 0.5
const _NOISE := preload("res://assets/textures/noise.png")

var kind := ""
var drips: Drips
var _on_book: Array[Node3D] = [] ## nur sichtbar, solange das Buch still am Platz liegt
var _beside: Array[Node3D] = []  ## versinkt beim Lesen, damit das offene Buch Platz hat


static func make(id: String, coin: Mesh) -> Aftermath:
	var a := Aftermath.new()
	a.kind = id
	match id:
		"wet": a._build_wet()
		"scale":
			a._build_scale()
			a._build_dawn()
		"dawn": a._build_dawn()
		"gold": a._build_gold(coin)
		"scorched": a._build_scorched()
		"flesh": a._build_flesh()
	return a


func update(resting: bool, reading: float) -> void:
	for n in _on_book:
		n.visible = resting
	for n in _beside:
		n.position.y = -0.30 * smoothstep(0.35, 0.8, reading)
		n.visible = reading < 0.8


func _mesh(mesh: Mesh, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _holder(list: Array[Node3D]) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	list.append(n)
	return n


func _build_wet() -> void:
	drips = Drips.new()
	add_child(drips)
	_on_book.append(drips)


## Handgrosse Schuppe: gewoelbter Schild mit Wuchsringen und Mittelgrat.
static func scale_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const NU := 28
	const NV := 40
	for j in NV + 1:
		for i in NU + 1:
			var v := float(j) / NV
			var u := float(i) / NU * 2.0 - 1.0
			# oben breit, zur Spitze hin zulaufend, mit weichem Mittelgrat
			var width := 0.172 * sqrt(clampf(v / 0.16, 0.0, 1.0)) * (1.0 - pow(clampf((v - 0.22) / 0.78, 0.0, 1.0), 1.9)) + 0.0015
			var ridge := 1.0 - sqrt(u * u + 0.012)
			var y := (0.046 * ridge + 0.004) * smoothstep(0.0, 0.22, v) * (1.0 - 0.55 * v) + 0.030 * smoothstep(0.6, 1.0, v) * (1.0 - absf(u))
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(u * width, y + 0.004, (v - 0.5) * 0.50))
	for j in NV:
		for i in NU:
			var a := j * (NU + 1) + i
			for k: int in [a, a + 1, a + NU + 1, a + 1, a + NU + 2, a + NU + 1]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func scale_material() -> Material:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/scale.gdshader")
	mat.set_shader_parameter("noise_tex", _NOISE)
	return mat


func _build_scale() -> void:
	var mi := _mesh(scale_mesh(), scale_material(), _holder(_beside))
	mi.position = Vector3(EDGE + 0.245, 0.0, -0.36)
	mi.rotation = Vector3(0.0, deg_to_rad(-21.0), 0.0)


## Erstes Tageslicht: flacher, blasser Strahl von links hinten.
func _build_dawn() -> void:
	var dawn := SpotLight3D.new()
	dawn.light_color = Color(1.0, 0.80, 0.72)
	dawn.light_energy = 3.6
	dawn.spot_range = 9.0
	dawn.spot_angle = 17.0
	dawn.spot_angle_attenuation = 0.7
	dawn.spot_attenuation = 0.6
	dawn.shadow_enabled = true
	dawn.shadow_blur = 2.0
	var h := _holder(_beside)
	h.add_child(dawn)
	dawn.look_at_from_position(Vector3(-2.6, 3.4, -4.2), Vector3(EDGE - 0.1, 0.0, -0.1))


func _build_gold(coin: Mesh) -> void:
	# Haufen rechts vom Tisch, in Weltkoordinaten wie die uebrigen Muenzen
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = coin
	mm.instance_count = 420
	for i in mm.instance_count:
		var a := rng.randf() * TAU
		var r := pow(rng.randf(), 0.62)
		var top := 0.30 * pow(1.0 - r, 1.15) * (0.85 + 0.15 * sin(a * 3.0 + 1.0))
		var y := 0.008 + top * (1.0 - 0.45 * rng.randf() * rng.randf())
		var lean := (0.10 + 0.38 * smoothstep(0.0, 0.08, top)) * rng.randf_range(0.4, 1.0)
		var tilt := Basis(Vector3(sin(a), 0.0, -cos(a)), lean) * Basis(Vector3.UP, rng.randf() * TAU)
		if r > 0.86:
			tilt = Basis(Vector3.UP, rng.randf() * TAU)
			y = 0.008
		mm.set_instance_transform(i, Transform3D(tilt, Vector3(cos(a) * r * 0.60, y, sin(a) * r * 0.72)))
	var heap := MultiMeshInstance3D.new()
	heap.multimesh = mm
	heap.material_override = WorldMaterials.get_mat("gold")
	heap.top_level = true
	add_child(heap)
	heap.position = Vector3(2.99, 0.0, 0.84)


func _build_scorched() -> void:
	var h := _holder(_on_book)
	# Fadenwurzeln an der angesengten Deckelkante
	for p: Vector3 in [Vector3(EDGE - 0.05, 0.0, FRONT - 0.10), Vector3(EDGE - 0.26, 0.0, -FRONT + 0.06), Vector3(Book3D.HINGE + 0.12, 0.0, FRONT - 0.30)]:
		var quad := QuadMesh.new()
		quad.size = Vector2(0.30, 0.85)
		quad.center_offset = Vector3(0.0, 0.40, 0.0)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/smoke.gdshader")
		mat.set_shader_parameter("noise_tex", _NOISE)
		mat.set_shader_parameter("seed", fposmod(p.x * 1.7 + p.z * 0.6, 1.0))
		mat.set_shader_parameter("strength", 1.5)
		var mi := _mesh(quad, mat, h)
		mi.position = p + Vector3(0.0, Book3D.SPINE + 0.02, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-0.3, -0.1, -0.3), Vector3(0.6, 1.2, 0.6))


func _build_flesh() -> void:
	# Zwei Ketten vor und neben dem Buch
	var side := _holder(_beside)
	_chain(side, [Vector3(-0.02, 0.0, FRONT + 0.13), Vector3(0.22, 0.0, FRONT + 0.22), Vector3(0.48, 0.0, FRONT + 0.12),
			Vector3(0.74, 0.0, FRONT + 0.23), Vector3(1.02, 0.0, FRONT + 0.13), Vector3(EDGE + 0.12, 0.0, FRONT - 0.04)], 5)
	_chain(side, [Vector3(EDGE + 0.10, 0.0, -0.62), Vector3(EDGE + 0.23, 0.0, -0.40), Vector3(EDGE + 0.13, 0.0, -0.16),
			Vector3(EDGE + 0.27, 0.0, 0.06), Vector3(EDGE + 0.16, 0.0, 0.30), Vector3(EDGE + 0.29, 0.0, 0.50)], 9)


func _chain(parent: Node3D, points: Array[Vector3], rng_seed: int) -> void:
	var curve := Curve3D.new()
	for i in points.size():
		var t := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) * 0.17
		curve.add_point(points[i], -t, t)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.0165
	ring.outer_radius = 0.0285
	ring.rings = 18
	ring.ring_segments = 8
	ring.material = WorldMaterials.get_mat("iron")
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	const STEP := 0.052
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ring
	mm.instance_count = int(curve.get_baked_length() / STEP)
	for i in mm.instance_count:
		var p := curve.sample_baked(i * STEP)
		var dir := (curve.sample_baked(i * STEP + 0.02) - p).normalized()
		var across := Vector3.UP.cross(dir).normalized()
		# jedes zweite Glied steht schraeg auf der Kante
		var roll := (0.95 if i % 2 == 0 else -0.62) + rng.randf_range(-0.12, 0.12)
		var up := Vector3.UP.rotated(dir, roll)
		var b := Basis(across.rotated(dir, roll), up, dir * 1.45)
		mm.set_instance_transform(i, Transform3D(b, p + Vector3.UP * (0.022 if i % 2 == 0 else 0.018)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	parent.add_child(mi)
