class_name Drips
extends Node3D
## Tropfen an einem nassen Buch: waechst an der Kante, faellt, schlaegt in die Pfuetze.
## Koordinaten im System des geschlossenen Buchs; liefert die Einschlaege fuer die Ringe auf dem Tisch.

const GRAVITY := 52.0 ## eine Einheit entspricht etwa 19 cm
const GROW := 1.3

var _drops: Array[Dictionary] = []


func _init() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.20, 0.25, 0.25)
	mat.metallic = 0.55
	mat.roughness = 0.04
	var ball := SphereMesh.new()
	ball.radius = 0.0085
	ball.height = 0.017
	ball.radial_segments = 12
	ball.rings = 6
	ball.material = mat
	var front := Book3D.COVER_H * 0.5 + 0.006
	var x0 := Book3D.HINGE
	# zwei an der Deckelkante, zwei an den Baendchen
	for d: Array in [[Vector3(x0 + 0.33, Book3D.SPINE - 0.022, front), 4.3, 0.2], [Vector3(x0 + 0.86, Book3D.SPINE - 0.022, front), 6.1, 0.7],
			[Vector3(x0 + 0.030, 0.105, front + 0.022), 5.2, 0.45], [Vector3(x0 + 0.062, 0.066, front + 0.018), 7.4, 0.05]]:
		var mi := MeshInstance3D.new()
		mi.mesh = ball
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_drops.append({"node": mi, "from": d[0], "period": d[1], "t": d[1] * d[2]})


## Je Tropfen (x, z der Einschlagstelle in Weltkoordinaten, Sekunden seit dem Einschlag).
func step(delta: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for d in _drops:
		d.t = fmod(d.t + delta, d.period)
		var from: Vector3 = d.from
		var fall := sqrt(2.0 * from.y / GRAVITY)
		var t: float = d.t - (d.period - GROW - fall)
		var node: MeshInstance3D = d.node
		node.visible = t > 0.0
		if t < GROW:
			var g := clampf(t / GROW, 0.0, 1.0)
			node.position = from - Vector3(0.0, 0.010 * g * g, 0.0)
			node.scale = Vector3(0.35 + 0.65 * g, 0.35 + 0.95 * g * g, 0.35 + 0.65 * g)
		else:
			var f := t - GROW
			node.position = from - Vector3(0.0, 0.010 + 0.5 * GRAVITY * f * f, 0.0)
			node.scale = Vector3(0.85, 1.5, 0.85)
		var hit := global_transform * Vector3(from.x, 0.0, from.z)
		out.append(Vector3(hit.x, hit.z, d.t))
	return out
