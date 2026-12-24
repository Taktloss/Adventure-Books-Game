class_name ComicView
extends PageView
## Seitenansicht für Comichefte: rechts die Seite, die man liest, links die, von der man kommt.
## Die Bilder stehen in voller Auflösung bereit, damit die Lupe etwas zu zeigen hat.

var _pages: Array[Dictionary] = []
var _shown: GameState


## Erst beim ersten Comic: vier große Zeichenflächen.
func _build() -> void:
	pass


func show_state(state: GameState) -> Array[Texture2D]:
	if _pages.is_empty():
		for _index: int in 2:
			_pages.append(_new_spread())
	right().alive = false
	_current = 1 - _current
	var came_from: int = _choice_between(_shown, state)
	if came_from >= 0:
		left().setup(_shown, came_from)
	else:
		left().setup_inside(state.story)
	right().setup(state)
	_shown = state.snapshot()
	_render("left")
	_render("right")
	return [_viewport("left").get_texture(), _viewport("right").get_texture()]


func refresh(state: GameState) -> void:
	right().setup(state)
	_shown = state.snapshot() # der Wurf verrät, welche Zeile gewählt wurde
	_render("right")


func settle() -> void:
	(_pages[1 - _current]["right"] as ComicPage).alive = false
	right().hit()
	resume()


func resume() -> void:
	right().alive = living
	_render("right")


func rest() -> void:
	if not _pages.is_empty():
		right().alive = false
		_render("right")


func dissolve(_index: int, _state: GameState) -> void:
	pass


## Nach dem Zuklappen; das nächste Aufschlagen beginnt wieder mit der Innenseite des Umschlags.
func stop() -> void:
	rest()
	_shown = null


func option_at(hit: Dictionary) -> int:
	if hit.is_empty() or int(hit["side"]) != 1 or _pages.is_empty():
		return -1
	return right().option_at(hit["uv"] * Vector2(ComicPage.SIZE))


func set_hovered(index: int) -> void:
	if not _pages.is_empty() and right().hovered != index:
		right().set_hovered(index)
		_render("right")


func hovered() -> int:
	return -1 if _pages.is_empty() else right().hovered


## Was die Lupe unter diesem Treffer vergrößert.
func texture_at(hit: Dictionary) -> Texture2D:
	return null if _pages.is_empty() or hit.is_empty() else _viewport("left" if int(hit["side"]) == 0 else "right").get_texture()


func left() -> ComicPage:
	return _pages[_current]["left"]


func right() -> ComicPage:
	return _pages[_current]["right"]


func _new_spread() -> Dictionary:
	var out: Dictionary = {}
	for side: String in ["left", "right"]:
		var page: ComicPage = ComicPage.new()
		page.flashed.connect(func() -> void: noise.emit("comic_thunder"))
		var viewport: SubViewport = _add_viewport(page, ComicPage.SIZE)
		viewport.transparent_bg = false
		viewport.msaa_2d = Viewport.MSAA_DISABLED
		out[side] = page
		out[side + "_viewport"] = viewport
	return out


## Mit welcher Entscheidung kam man von der einen Seite auf die andere? -1 = gar nicht.
static func _choice_between(before: GameState, after: GameState) -> int:
	if before == null or before.story != after.story:
		return -1
	if not before.pending.is_empty():
		return before.pending["choice"] if before.pending["to"] == after.page_id else -1
	var choices: Array = before.page()["choices"]
	for index: int in choices.size():
		if choices[index]["check"].is_empty() and choices[index]["to"] == after.page_id:
			return index
	return -1


func _viewport(side: String) -> SubViewport:
	return _pages[_current][side + "_viewport"]


func _render(side: String) -> void:
	var moving: bool = side == "right" and right().alive
	_viewport(side).render_target_update_mode = SubViewport.UPDATE_ALWAYS if moving else SubViewport.UPDATE_ONCE
