class_name Magnifier
extends CanvasLayer
## Lupe über einer Comicseite. Main meldet, was unter dem Zeiger liegt.

const RADIUS: float = 215.0
## Bildpunkte der Seite je Bildpunkt der Anzeige.
const ZOOMS: Array[float] = [0.75, 1.05, 1.5]

var active: bool = false
var level: int = 1

var _glass: ColorRect = ColorRect.new()
var _material: ShaderMaterial = ShaderMaterial.new()


func _init() -> void:
	layer = 1
	_material.shader = preload("res://scripts/ui/magnifier.gdshader")
	_glass.material = _material
	_glass.size = Vector2.ONE * RADIUS * 2.0
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glass)
	_glass.hide()


func toggle() -> void:
	active = not active
	if not active:
		_glass.hide()


## Mausrad: stärker (1) schaltet die Lupe auch ein, schwächer (-1) unter der kleinsten Stufe aus.
func change(direction: int) -> void:
	if not active:
		if direction > 0:
			active = true
			level = 0
		return
	if level + direction < 0:
		toggle()
	else:
		level = mini(level + direction, ZOOMS.size() - 1)


## texture null = der Zeiger ist nicht auf einer Seite.
func show_at(at: Vector2, texture: Texture2D, uv: Vector2) -> void:
	_glass.visible = active and texture != null
	if not _glass.visible:
		return
	_glass.position = at - _glass.size / 2.0
	_material.set_shader_parameter("page", texture)
	_material.set_shader_parameter("center", uv)
	_material.set_shader_parameter("span", Vector2.ONE * RADIUS / ZOOMS[level] / texture.get_size())


func clear() -> void:
	_glass.hide()


func is_shown() -> bool:
	return _glass.visible
