class_name BookEditorCanvas
extends Control
## Zeigt ein Bild eingepasst und lässt Punkte (Ecken) oder einen Ausschnitt mit festem Seitenverhältnis ziehen.
## Alle Angaben nach außen in Bildpunkten des Bildes.

signal edited

const GRAB: float = 34.0

var corners: Array[Vector2] = []
var crop: Rect2 = Rect2()

var _texture: Texture2D
var _grabbed: int = -1
var _grab_offset: Vector2


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	resized.connect(queue_redraw)


func show_image(image: Image) -> void:
	_texture = ImageTexture.create_from_image(image)
	queue_redraw()


## Bildpunkt -> Stelle im Bedienelement.
func to_screen(point: Vector2) -> Vector2:
	return _area().position + point * _scale()


func _scale() -> float:
	return minf((size.x - 24.0) / _texture.get_width(), (size.y - 24.0) / _texture.get_height())


func _area() -> Rect2:
	var extent: Vector2 = _texture.get_size() * _scale()
	return Rect2((size - extent) / 2.0, extent)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_grabbed = _handle_at(event.position) if event.pressed else -1
		queue_redraw()
		accept_event()
	elif event is InputEventMouseMotion and _grabbed >= 0:
		_drag(event.position)
		accept_event()
	elif event is InputEventMouseButton and event.pressed and crop.has_area() \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom(0.94 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.94)
		accept_event()


func _handle_at(at: Vector2) -> int:
	if crop.has_area():
		_grab_offset = to_screen(crop.position) - at
		return 0 if Rect2(to_screen(crop.position), crop.size * _scale()).has_point(at) else -1
	var best: int = -1
	var nearest: float = GRAB
	for index: int in corners.size():
		var distance: float = to_screen(corners[index]).distance_to(at)
		if distance < nearest:
			nearest = distance
			best = index
			_grab_offset = to_screen(corners[index]) - at
	return best


func _drag(at: Vector2) -> void:
	var point: Vector2 = (at + _grab_offset - _area().position) / _scale()
	if crop.has_area():
		crop.position = point.clamp(Vector2.ZERO, _texture.get_size() - crop.size)
	else:
		corners[_grabbed] = point.clamp(Vector2.ZERO, _texture.get_size())
	queue_redraw()
	edited.emit()


## Verkleinert oder vergrößert den Ausschnitt um seine Mitte.
func zoom(factor: float) -> void:
	var whole: Vector2 = _texture.get_size()
	var largest: Vector2 = BookImages.suggest_crop(Vector2i(whole)).size
	var width: float = clampf(crop.size.x * factor, largest.x * 0.1, largest.x)
	var extent: Vector2 = largest * (width / largest.x)
	crop = Rect2((crop.get_center() - extent / 2.0).clamp(Vector2.ZERO, whole - extent), extent)
	queue_redraw()
	edited.emit()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.02))
	if _texture == null:
		return
	draw_texture_rect(_texture, _area(), false)
	if crop.has_area():
		draw_rect(Rect2(to_screen(crop.position), crop.size * _scale()), UiStyle.GOLD, false, 4.0)
		return
	var points: PackedVector2Array = []
	for corner: Vector2 in corners:
		points.append(to_screen(corner))
	if points.is_empty():
		return
	points.append(points[0])
	draw_polyline(points, Color(0, 0, 0, 0.7), 6.0, true)
	draw_polyline(points, UiStyle.GOLD, 3.0, true)
	for index: int in corners.size():
		var center: Vector2 = points[index]
		draw_circle(center, 15.0, Color(0, 0, 0, 0.55))
		draw_arc(center, 15.0, 0.0, TAU, 32, Color.WHITE if index == _grabbed else UiStyle.GOLD, 4.0, true)
		draw_circle(center, 2.5, Color.WHITE) # die Mitte zeigt genau auf die Ecke
