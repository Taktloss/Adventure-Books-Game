class_name PageView
extends Node
## Rendert Doppelseiten in SubViewports. Zwei Sätze wechseln sich ab, damit beim
## Blättern die alte Seite unverändert sichtbar bleibt, während die neue schon steht.

## Auf der Seite verwandelt sich gerade ein Satz.
signal ink_moved
## Ein Ton, den die Seite selbst auslöst (GameAudio).
@warning_ignore("unused_signal")
signal noise(sound: String)

## Verwandeln sich Sätze beim Lesen? (Einstellung)
var living: bool = true

## Dunklere Schrift auf den Seiten? (Einstellung)
var bold_ink: bool = false:
	set(value):
		bold_ink = value
		for spread: Dictionary in _spreads:
			for side: String in ["left", "right"]:
				(spread[side] as Control).modulate = Color(0.4, 0.4, 0.4) if value else Color.WHITE
				if (spread[side + "_viewport"] as SubViewport).render_target_update_mode != SubViewport.UPDATE_ALWAYS:
					(spread[side + "_viewport"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE

var _spreads: Array[Dictionary] = []
var _current: int = 1


func _init() -> void:
	_build()


func _build() -> void:
	for _index: int in 2:
		var left: LeftPage = LeftPage.new()
		var right: RightPage = RightPage.new()
		_spreads.append({"left": left, "right": right,
			"left_viewport": _add_viewport(left, PageStyle.SIZE), "right_viewport": _add_viewport(right, PageStyle.SIZE)})
		var viewport: SubViewport = _spreads[-1]["right_viewport"]
		right.changed.connect(func() -> void: viewport.render_target_update_mode = SubViewport.UPDATE_ONCE)
		right.ink_moved.connect(func() -> void: ink_moved.emit())


## Setzt den Stand auf die jeweils freie Doppelseite; liefert [links, rechts].
func show_state(state: GameState) -> Array[Texture2D]:
	right_page().reading = false
	_current = 1 - _current
	_setup(state, false)
	return [_viewport("left").get_texture(), _viewport("right").get_texture()]


## Setzt die sichtbare Doppelseite neu (z. B. nach einem Wurf).
func refresh(state: GameState) -> void:
	_setup(state, true)


func _setup(state: GameState, stays_open: bool) -> void:
	(_spreads[_current]["left"] as LeftPage).setup(state)
	right_page().setup(state, stays_open)
	_render("left")
	_render("right")


## Nach dem Blättern: Die verdeckte Doppelseite braucht nicht mehr weiterzulaufen, das Lesen beginnt.
func settle() -> void:
	_stop(1 - _current)
	resume()


func resume() -> void:
	right_page().reading = living


## Vor dem Zuklappen oder während einer Unterbrechung: Es verwandelt sich nichts mehr.
func rest() -> void:
	right_page().reading = false


## Lässt eine Scheinwahl zerlaufen; state kennt sie bereits als verblasst.
func dissolve(index: int, state: GameState) -> void:
	right_page().dissolve(index, state)


## Nach dem Zuklappen: alle Schleifen anhalten.
func stop() -> void:
	_stop(0)
	_stop(1)


func left_page() -> LeftPage:
	return _spreads[_current]["left"]


func right_page() -> RightPage:
	return _spreads[_current]["right"]


## hit ist das Ergebnis von Tavern.page_at(); -1 = keine Möglichkeit getroffen.
func option_at(hit: Dictionary) -> int:
	if hit.is_empty() or int(hit["side"]) != 1:
		return -1
	return right_page().option_at(hit["uv"] * Vector2(PageStyle.SIZE))


func set_hovered(index: int) -> void:
	var before: int = right_page().hovered
	right_page().set_hovered(index)
	if right_page().hovered != before:
		_render("right")


## Nummer der Entscheidung unter dem Zeiger, -1 = keine.
func hovered() -> int:
	return right_page().hovered


## Textur für die Lupe; die gibt es nur bei Comics.
func texture_at(_hit: Dictionary) -> Texture2D:
	return null


func _viewport(side: String) -> SubViewport:
	return _spreads[_current][side + "_viewport"]


func _render(side: String) -> void:
	var animated: bool = side == "left" and left_page().is_animated()
	_viewport(side).render_target_update_mode = SubViewport.UPDATE_ALWAYS if animated else SubViewport.UPDATE_ONCE


func _stop(spread: int) -> void:
	var left: LeftPage = _spreads[spread]["left"]
	if left.is_animated():
		left.picture.stop()
		(_spreads[spread]["left_viewport"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED


func _add_viewport(content: Control, size: Vector2i) -> SubViewport:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = size
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.msaa_2d = Viewport.MSAA_4X
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	content.size = size
	viewport.add_child(content)
	add_child(viewport)
	return viewport
