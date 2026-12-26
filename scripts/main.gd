class_name Main
extends Node
## Spielablauf als Zustandsmaschine: TITLE ist das Hauptmenü, MENU der Tisch mit den Büchern.
## Offene Einstellungen halten alles andere an. Jede Eingabe wird nur in TITLE, MENU, DIALOG oder READING
## angenommen und wechselt den Zustand sofort, noch vor der ersten Animation; dadurch wirkt
## sie genau einmal. Esc wirkt auch während einer Animation: Die 3D-Welt beendet sie im Zeitraffer.
## Der Stand wird immer vor der zugehörigen Animation gespeichert.

enum State { TITLE, MENU, DIALOG, OPENING, READING, TURNING, ROLLING, CLOSING }

const TAVERN_SCENE: String = "res://scenes/tavern.tscn"
const MAX_BOOKS: int = 5
## So viele Hefte und geheime Bücher passen zusätzlich in die hintere Reihe.
const MAX_EXTRAS: int = 3
const MAX_SHEETS: int = 6

## Vor dem Einhängen setzbar (Tests); auch per "-- --user-dir=… --stories-dir=…".
var user_dir: String = "user://"
var story_dirs: Array[String] = ["res://stories", Story.COMIC_DIR]
## 3D-Welt nach Vertrag. Absichtlich ohne Typ Tavern, damit Tests eine Attrappe einsetzen können.
var tavern: Node3D
## Liefert den W20-Wurf (1-20).
var roller: Callable = func() -> int: return randi_range(1, 20)

## Eingabesperre nach dem Öffnen des Dialogs, damit ein Doppelklick auf das Buch nichts auslöst.
var dialog_lock_ms: int = 600
## Aus: gleich am Tisch beginnen (Tests, Aufnahmen); auch per "-- --tisch".
var start_at_title: bool = true
var quitter: Callable = func() -> void: get_tree().quit()
var get_window_mode: Callable = func() -> int: return DisplayServer.window_get_mode()
var set_window_mode: Callable = func(mode: int) -> void: DisplayServer.window_set_mode(mode)
var set_window_size: Callable = func(size: Vector2i) -> void: _center_window(size)

var state: State = State.MENU:
	set(value):
		state = value
		_smooth_over_time()
var game: GameState
var saves: SaveManager
var library: StoryLibrary = StoryLibrary.new()
## Seitenansicht des offenen Buches: für gesetzte Seiten oder für Comics.
var page_view: PageView = PageView.new()
var _book_view: PageView = page_view
var comic_view: ComicView = ComicView.new()
var magnifier: Magnifier = Magnifier.new()
var overlay: GameOverlay = GameOverlay.new()
var audio: GameAudio = GameAudio.new()
var title: TitleMenu = TitleMenu.new()
var settings_menu: SettingsMenu = SettingsMenu.new()
var settings: GameSettings
var editor: BookEditor = BookEditor.new()
var achievements: Achievements
var achievements_menu: AchievementsMenu = AchievementsMenu.new()
var banner: AchievementBanner = AchievementBanner.new()
var reader: ReaderPanel = ReaderPanel.new()
var speaker: Speaker = Speaker.new()
var keepsakes: Keepsakes = Keepsakes.new()
var ways: WayMap
var hero: Hero
var party: Party
var hero_panel: HeroPanel = HeroPanel.new()
var party_panel: PartyPanel = PartyPanel.new()
var way_panel: WayMapPanel = WayMapPanel.new()
var updater: Updater = Updater.new()
var update_panel: UpdatePanel = UpdatePanel.new()
## Bücher aus diesem Ordner liegen versiegelt, bis im vorigen ein Ende erreicht ist.
var unlock_dir: String = "res://stories"
## Ordner des geheimen Buches, siehe Keepsakes.
var secret_dir: String = Keepsakes.SECRET_DIR

## Platz auf dem Tisch, nicht Nummer in der Bibliothek.
var _book: int = -1
## Je MAX_BOOKS Bücher liegen zusammen auf dem Tisch, beim ersten Stapel dazu ein Comicheft; hier: welcher Stapel gerade.
var _shelf: int = 0
var _books_stale: bool = false
## „Alle Bücher öffnen“ wurde beim Lesen umgestellt; der Tisch wird nach dem Zuklappen neu gedeckt.
var _seals_stale: bool = false
## Trägt das Buch auf diesem Platz gerade ein Siegel?
var _sealed_now: Array[bool] = []
## Probespiel aus der Buchwerkstatt: eigener Spielstand, danach geht es dorthin zurück.
var _trial: bool = false
## Gespieltes Gedächtnis des Probespiels; {} = erster Durchgang.
var _trial_memory: Dictionary = {}
## Zuletzt in diesem Programmlauf erreichte Endseite je Buch (id).
var _ended: Dictionary = {}
var _saved_game: GameState
var _dialog_unlocks_at: int = 0
var _confirming_restart: bool = false
var _mode_before_fullscreen: int = DisplayServer.WINDOW_MODE_WINDOWED
## Andenken unter dem Zeiger oder mit der Tastatur gewählt.
var _chosen_item: String = ""
var _quitting: bool = false
## Stimmung, in der die Taverne gerade leuchtet.
var _light: String = ""
var _in_background: bool = false


func _ready() -> void:
	get_tree().auto_accept_quit = false
	_read_arguments()
	saves = SaveManager.new(user_dir)
	settings = GameSettings.new(user_dir)
	achievements = Achievements.new(user_dir, saves)
	ways = WayMap.new(user_dir, saves)
	hero = Hero.new(user_dir, saves)
	party = Party.new(user_dir, saves)
	for view: PageView in [page_view, comic_view]:
		add_child(view)
		view.ink_moved.connect(func() -> void: audio.play("ink"))
		view.noise.connect(func(sound: String) -> void: audio.play(sound))
	add_child(audio)
	add_child(magnifier)
	add_child(overlay)
	add_child(reader)
	add_child(title)
	add_child(achievements_menu)
	add_child(way_panel)
	add_child(hero_panel)
	add_child(party_panel)
	add_child(updater)
	add_child(update_panel)
	update_panel.setup(updater)
	add_child(banner)
	add_child(speaker)
	add_child(settings_menu)
	settings_menu.setup(settings)
	add_child(editor)
	editor.setup(user_dir, story_dirs)
	_connect_overlay()
	_connect_menus()
	_load_books()
	_apply_stored()
	overlay.set_reading(false)
	audio.start_ambience()
	if start_at_title:
		_show_title(true)
	else:
		title.hide()
	_look_for_updates()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()
	elif what == NOTIFICATION_WM_MOUSE_EXIT and is_node_ready():
		_update_hover(Vector2(-1, -1))
	elif what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN] and is_node_ready():
		_in_background = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		_apply("ton/lautstaerke")


## Über Bedienelementen kommt keine Bewegung in _unhandled_input an; der Hover muss trotzdem enden.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and overlay.covers((event as InputEventMouseMotion).position):
		_update_hover((event as InputEventMouseMotion).position)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_update_hover((event as InputEventMouseMotion).position)
		_point_at((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			_click(button.position)
		elif button.pressed and state == State.READING and game.story.comic and not _is_covered() \
				and button.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_use_magnifier({MOUSE_BUTTON_RIGHT: 0, MOUSE_BUTTON_WHEEL_UP: 1, MOUSE_BUTTON_WHEEL_DOWN: -1}[button.button_index])
	elif event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed and not key.echo:
			_press(key.keycode)


func _press(key: Key) -> void:
	if key == KEY_F11:
		_toggle_fullscreen()
	elif editor.visible:
		return
	elif settings_menu.visible:
		if key == KEY_ESCAPE:
			settings_menu.close()
		else:
			settings_menu.focus_first()
	elif achievements_menu.visible:
		if key == KEY_ESCAPE:
			achievements_menu.close()
		elif key == KEY_UP or key == KEY_DOWN:
			achievements_menu.scroll_by(-1 if key == KEY_UP else 1)
	elif hero_panel.visible or party_panel.visible:
		if key == KEY_ESCAPE:
			hero_panel.close()
			party_panel.close()
	elif update_panel.visible:
		if key == KEY_ESCAPE:
			update_panel.close()
	elif way_panel.visible:
		if key in [KEY_ESCAPE, KEY_K, KEY_ENTER, KEY_KP_ENTER]:
			way_panel.close()
		elif key == KEY_LEFT or key == KEY_RIGHT:
			way_panel.scroll_by(-400.0 if key == KEY_LEFT else 400.0)
	elif state == State.TITLE:
		if key != KEY_ESCAPE:
			title.focus_first()
	elif key == KEY_ESCAPE:
		_leave()
	elif key == KEY_BACKSPACE and state == State.READING:
		party.take_back()
		_show_party()
	elif key == KEY_K:
		_open_map()
	elif key == KEY_V:
		_toggle_speech()
	elif key == KEY_L and state == State.READING:
		settings.set_value("zugang/lesefenster", not settings.value("zugang/lesefenster"))
	elif key == KEY_Z and state == State.READING and game.story.comic:
		_use_magnifier(0)
	elif reader.visible and key in [KEY_PAGEUP, KEY_PAGEDOWN]:
		reader.scroll_page(-1 if key == KEY_PAGEUP else 1)
	elif reader.visible and key in [KEY_UP, KEY_DOWN, KEY_TAB]:
		reader.focus_first()
	elif key == KEY_TAB and state == State.MENU:
		_choose_keepsake()
	elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and state == State.MENU:
		if _chosen_item != "":
			_touch(_chosen_item)
	elif key == KEY_LEFT or key == KEY_RIGHT:
		_browse(-1 if key == KEY_LEFT else 1)
	elif key >= KEY_1 and key <= KEY_9:
		_pick(key - KEY_1)
	elif key >= KEY_KP_1 and key <= KEY_KP_9:
		_pick(key - KEY_KP_1)
	elif (key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE) and state == State.READING \
			and game.options().size() == 1:
		_pick(0)


func _pick(index: int) -> void:
	match state:
		State.MENU:
			_select_book(index)
		State.DIALOG:
			if index == 0:
				_continue_saved()
			elif index == 1:
				_restart_saved()
		State.READING:
			_select_option(index)


func _click(at: Vector2) -> void:
	if _is_covered():
		return
	match state:
		State.MENU:
			var item: String = tavern.keepsake_at(at)
			if item != "":
				_touch(item)
			else:
				_select_book(tavern.book_at(at))
		State.READING:
			_select_option(page_view.option_at(tavern.page_at(at)))


func _update_hover(at: Vector2) -> void:
	var clickable: bool = false
	var outside: bool = at.x < 0.0 or at.y < 0.0 or overlay.covers(at) or reader.covers(at) or _is_covered()
	match state:
		State.MENU:
			var book: int = -1 if outside else tavern.book_at(at)
			tavern.set_hovered(book)
			_show_book_caption(book)
			var item: String = "" if outside or book >= 0 else tavern.keepsake_at(at)
			_chosen_item = item
			_point_out(item)
			clickable = book >= 0 or item != ""
		State.READING:
			var hit: Dictionary = {} if outside else tavern.page_at(at)
			page_view.set_hovered(page_view.option_at(hit))
			clickable = page_view.hovered() >= 0
			magnifier.show_at(at, page_view.texture_at(hit), hit.get("uv", Vector2.ZERO))
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if clickable else Input.CURSOR_ARROW)


## step 0 schaltet die Lupe um, 1 und -1 (Mausrad) stellen sie stärker und schwächer.
func _use_magnifier(step: int) -> void:
	if step == 0:
		magnifier.toggle()
	else:
		magnifier.change(step)
	_refresh_hover()


## Eine Scheinwahl zerläuft, sobald man auf sie zeigt.
func _point_at(at: Vector2) -> void:
	if state == State.READING and not overlay.covers(at) and not _is_covered():
		_dissolve(page_view.option_at(tavern.page_at(at)))


## Nach einer Animation kann der Zeiger schon über etwas Anklickbarem stehen.
func _refresh_hover() -> void:
	_update_hover(get_viewport().get_mouse_position())


## Liegt ein Menü über Tisch und Buch?
func _is_covered() -> bool:
	return settings_menu.visible or editor.visible or achievements_menu.visible or way_panel.visible \
		or hero_panel.visible or party_panel.visible or update_panel.visible


#region Hauptmenü und Einstellungen

## sudden: beim Start steht die Kamera gleich im weiten Blick, sonst fährt sie dorthin zurück.
func _show_title(sudden: bool = false) -> void:
	state = State.TITLE
	tavern.show_room(true, sudden)
	tavern.set_hovered(-1)
	overlay.hide()
	var latest: int = _latest_book()
	title.open(library.stories[latest].title if latest >= 0 else "")
	speaker.announce(Narration.TITLE_HINT, [Narration.TITLE_HINT])
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _enter_table() -> void:
	if state != State.TITLE or _is_covered():
		return
	audio.play("click")
	title.close()
	tavern.show_room(false)
	overlay.show()
	state = State.MENU
	_announce_table()
	_refresh_hover()


## Direkt zurück in das zuletzt gelesene Buch.
func _continue_latest() -> void:
	var index: int = _latest_book()
	if state != State.TITLE or _is_covered() or index < 0:
		return
	_enter_table()
	_show_shelf_of(index)
	_saved_game = saves.load_state(library.stories[index])
	if _saved_game == null:
		_select_book(_book)
		return
	_count_forgotten_ending()
	_open(_saved_game)


## Nummer in der Bibliothek des Buches mit dem jüngsten Spielstand; -1 = keines.
func _latest_book() -> int:
	var out: int = -1
	var newest: int = 0
	for index: int in library.stories.size():
		var at: int = 0 if library.stories[index].sealed else saves.saved_at(library.stories[index])
		if at > newest:
			newest = at
			out = index
	return out


func _open_settings() -> void:
	if state not in [State.TITLE, State.MENU, State.READING] or _is_covered():
		return
	audio.play("click")
	page_view.rest()
	speaker.stop()
	title.show_content(false)
	settings_menu.open()
	_update_hover(Vector2(-1, -1))


func _on_settings_closed() -> void:
	if state == State.TITLE:
		title.show_content(true)
	elif state == State.READING:
		page_view.resume()
	_refresh_hover()


## Beim Start: Ton und Gameplay immer, Fenster und Grafik nur, wenn jemand sie verstellt hat.
func _apply_stored() -> void:
	for key: String in GameSettings.SPECS:
		if key.begins_with("ton/") or key.begins_with("spiel/") or key.begins_with("zugang/") or settings.is_stored(key):
			_apply(key)


func _apply(key: String) -> void:
	var value: Variant = settings.value(key)
	var world: Viewport = get_viewport()
	match key:
		"spiel/tempo", "spiel/kamera":
			if tavern.has_method("set_motion"):
				tavern.set_motion(settings.value("spiel/tempo"), settings.value("spiel/kamera"))
		"spiel/updates":
			if value and is_node_ready() and Updater.is_packaged():
				updater.check()
		"spiel/alle_buecher":
			if not is_node_ready():
				return
			if state in [State.TITLE, State.MENU]:
				_lay_out()
			else:
				_seals_stale = true
		"zugang/lesefenster", "zugang/groesse", "zugang/schrift", "zugang/farben":
			_apply_reader()
		"zugang/tinte":
			_book_view.bold_ink = value
		"zugang/vorlesen":
			speaker.enabled = value
			if value and settings_menu.visible:
				if not speaker.speak(Narration.ENABLED_HINT, [Narration.ENABLED_HINT]):
					overlay.show_toast("Auf diesem System wurde keine Sprachausgabe gefunden.")
			elif not value:
				speaker.stop()
		"zugang/stimme":
			speaker.voice = value
		"zugang/tempo":
			speaker.rate = value
		"spiel/lebendige_schrift":
			_book_view.living = value
			comic_view.living = value
		"anzeige/fenster":
			set_window_mode.call({"fenster": DisplayServer.WINDOW_MODE_WINDOWED, "vollbild": DisplayServer.WINDOW_MODE_FULLSCREEN,
				"exklusiv": DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN}[value])
			if value == "fenster" and settings.is_stored("anzeige/groesse"):
				_apply("anzeige/groesse")
		"anzeige/groesse":
			if settings.value("anzeige/fenster") == "fenster":
				var parts: PackedStringArray = (value as String).split("x")
				set_window_mode.call(DisplayServer.WINDOW_MODE_WINDOWED)
				set_window_size.call(Vector2i(parts[0].to_int(), parts[1].to_int()))
		"anzeige/vsync":
			DisplayServer.window_set_vsync_mode({"an": DisplayServer.VSYNC_ENABLED, "adaptiv": DisplayServer.VSYNC_ADAPTIVE,
				"aus": DisplayServer.VSYNC_DISABLED}[value])
		"anzeige/bildrate":
			Engine.max_fps = value
		"anzeige/helligkeit":
			if tavern.has_method("set_brightness"):
				tavern.set_brightness(value)
		"grafik/skalierung", "grafik/verfahren", "grafik/kanten":
			_apply_resolution(world)
		"grafik/schatten":
			world.positional_shadow_atlas_size = [2048, 4096, 8192][value]
			RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD,
				RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][value])
		"ton/lautstaerke", "ton/hintergrund":
			speaker.volume = settings.value("ton/lautstaerke")
			audio.set_volume(0.0 if _in_background and not settings.value("ton/hintergrund") else settings.value("ton/lautstaerke"))
		"ton/umgebung":
			audio.set_volume(value, GameAudio.AMBIENCE_BUS)
		"ton/draussen":
			audio.set_volume(value, GameAudio.OUTSIDE_BUS)
		"spiel/wetter":
			if tavern.has_method("set_weather"):
				tavern.set_weather(value)
		"spiel/zugluft":
			if tavern.has_method("set_weather_indoors"):
				tavern.set_weather_indoors(value)
		"zugang/blitze":
			if tavern.has_method("set_lightning"):
				tavern.set_lightning(value)
		"ton/effekte":
			audio.set_volume(value, GameAudio.EFFECTS_BUS)
		_:
			if key.begins_with("grafik/") and tavern.has_method("set_effect"):
				tavern.set_effect(key.trim_prefix("grafik/"), value)


## 3D-Auflösung, Hochrechnen und Kantenglättung hängen zusammen: FSR 2 glättet selbst, auch bei 100 %.
func _apply_resolution(world: Viewport) -> void:
	var scale: float = settings.value("grafik/skalierung")
	var method: String = settings.value("grafik/verfahren")
	var temporal: bool = method == "fsr2"
	if temporal:
		world.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	else:
		world.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if method == "fsr1" and scale < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	world.scaling_3d_scale = scale
	world.msaa_3d = Viewport.MSAA_DISABLED if temporal else {0: Viewport.MSAA_DISABLED, 1: Viewport.MSAA_2X, 2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X, 8: Viewport.MSAA_8X}[settings.value("grafik/kanten")]
	_smooth_over_time()
	world.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if temporal else Viewport.SCREEN_SPACE_AA_SMAA


## TAA mittelt über mehrere Bilder. Solange Blätter oder Würfel fliegen, würde die Schrift verwischen: Dann pausiert es.
func _smooth_over_time() -> void:
	if settings == null or not is_inside_tree():
		return
	var wanted: bool = settings.value("grafik/kanten") == 1 and settings.value("grafik/verfahren") != "fsr2" \
		and state in [State.TITLE, State.MENU, State.DIALOG, State.READING]
	if get_viewport().use_taa != wanted:
		get_viewport().use_taa = wanted


## Nie größer als der Bildschirm und wieder in dessen Mitte.
static func _center_window(size: Vector2i) -> void:
	var area: Rect2i = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var fitting: Vector2i = size.min(area.size) if area.size.x > 0 else size
	DisplayServer.window_set_size(fitting)
	DisplayServer.window_set_position(area.position + (area.size - fitting) / 2)


func _connect_menus() -> void:
	title.continue_pressed.connect(_continue_latest)
	title.books_pressed.connect(_enter_table)
	title.settings_pressed.connect(_open_settings)
	title.achievements_pressed.connect(_open_achievements)
	title.hero_pressed.connect(_open_hero)
	title.party_pressed.connect(_open_party)
	title.update_pressed.connect(_open_update)
	updater.found.connect(func() -> void: title.show_update(updater.offer["version"]))
	updater.handed_over.connect(_quit)
	update_panel.closed.connect(func() -> void: title.show_content(true))
	hero_panel.closed.connect(_on_hero_closed)
	party_panel.closed.connect(_on_party_closed)
	achievements_menu.closed.connect(func() -> void: title.show_content(true))
	reader.option_chosen.connect(func(index: int) -> void:
		if state == State.READING and not _is_covered():
			_select_option(index))
	get_viewport().gui_focus_changed.connect(_announce_focus)
	title.quit_pressed.connect(_quit)
	settings_menu.closed.connect(_on_settings_closed)
	title.editor_pressed.connect(_open_editor)
	title.sources_pressed.connect(_open_editor.bind(true))
	editor.books_changed.connect(func() -> void: _books_stale = true)
	editor.closed.connect(_on_editor_closed)
	editor.play_requested.connect(_try_out)
	editor.play_again_requested.connect(_try_out)
	settings.changed.connect(_apply)
	settings.changed.connect(_announce_setting) # nach dem Anwenden: Eine neue Stimme stellt sich selbst vor
	settings.save_failed.connect(func() -> void:
		overlay.show_toast("Die Einstellungen konnten nicht gespeichert werden."))

#endregion


#region Buchwerkstatt

func _open_editor(only_sources: bool = false) -> void:
	if state != State.TITLE or _is_covered():
		return
	audio.play("click")
	title.show_content(false)
	if only_sources:
		editor.open_sources()
	else:
		editor.open()


func _on_editor_closed() -> void:
	if _books_stale:
		_read_books()
	_show_title()


## last_ending: Endseite eines angenommenen früheren Durchgangs; leer = zum ersten Mal.
func _try_out(story_path: String, last_ending: String = "") -> void:
	_read_books()
	_celebrate(achievements.earn("buchbinder"))
	for index: int in library.stories.size():
		if library.stories[index].folder == story_path.get_base_dir():
			_trial = true
			_trial_memory = {} if last_ending.is_empty() else {"runs": 1, "last": last_ending}
			saves = SaveManager.new(user_dir.path_join("probespiel"))
			_enter_table()
			_show_shelf_of(index)
			_open(_new_game(library.stories[index]))
			overlay.show_toast("Probespiel: Dein richtiger Spielstand bleibt unberührt.")
			return
	_show_title()
	title.show_content(false)
	editor.open()
	editor.edit_book(story_path.get_base_dir().get_file())


## Zurück an die Seite, auf der das Probespiel aufgehört hat.
func _end_trial() -> void:
	_trial = false
	saves.erase(game.story.id)
	saves = SaveManager.new(user_dir)
	_show_title()
	title.show_content(false)
	editor.open()
	editor.edit_book(game.story.id, game.page_id)

#endregion


#region Tisch

## Bücher, die gerade auf dem Tisch liegen.
func _table() -> Array[Story]:
	var first: int = _shelf_start(_shelf)
	return library.stories.slice(first, _shelf_start(_shelf + 1))


func _shelves() -> int:
	return maxi(ceili((library.stories.size() - _extra_place()) / float(MAX_BOOKS)), 1)


## Zusätzliche Plätze beim ersten Stapel: ein Comicheft und das geheime Buch.
func _extra_place() -> int:
	var out: int = 0
	while out < MAX_EXTRAS and library.stories.size() > MAX_BOOKS + out and _is_extra(library.stories[MAX_BOOKS + out]):
		out += 1
	return out


func _is_extra(story: Story) -> bool:
	return story.comic or story.folder == secret_dir


func _shelf_start(shelf: int) -> int:
	return shelf * MAX_BOOKS + (_extra_place() if shelf > 0 else 0)


func _browse(direction: int) -> void:
	if state != State.MENU or _is_covered() or _shelves() < 2:
		return
	audio.play("page_turn")
	_shelf = posmod(_shelf + direction, _shelves())
	_lay_out()
	_refresh_hover()


## Legt den Stapel mit diesem Buch der Bibliothek auf den Tisch und merkt sich dessen Platz.
func _show_shelf_of(index: int) -> void:
	var shelf: int = 0
	while index >= _shelf_start(shelf + 1):
		shelf += 1
	_book = index - _shelf_start(shelf)
	if shelf != _shelf:
		_shelf = shelf
		_lay_out()


func _lay_out() -> void:
	_seals_stale = false
	var infos: Array[Dictionary] = []
	for story: Story in _table():
		infos.append({"title": story.title, "subtitle": story.subtitle, "cover_color": story.cover_color,
			"emblem": story.emblem, "sealed": story.sealed or _needed_book(story) != null, "cover_path": story.cover_path(),
			"comic": story.comic, "extra": _is_extra(story), "cover_picture": story.comic_cover() if story.comic else ""})
	_sealed_now.assign(infos.map(func(info: Dictionary) -> bool: return info["sealed"]))
	tavern.setup_books(infos)
	for index: int in infos.size():
		_show_traces(index)
	overlay.set_shelf(_shelf + 1, _shelves())
	_show_keepsakes()
	_prepare_first_pages()
	_show_book_caption(-1)


## Andenken aus beendeten Büchern.
func _show_keepsakes() -> void:
	tavern.set_keepsakes(Keepsakes.on_table(achievements, _bundled()), keepsakes.touched)


func _point_out(item: String) -> void:
	tavern.set_keepsake_hovered(item)
	if item != "":
		overlay.set_caption(Keepsakes.find(item)["title"], Keepsakes.find(item)["text"])


## Mit der Tabulatortaste geht es reihum durch die Andenken, die Eingabetaste berührt das gewählte.
func _choose_keepsake() -> void:
	var items: Array[String] = Keepsakes.on_table(achievements, _bundled())
	if _is_covered() or items.is_empty():
		return
	_chosen_item = items[(items.find(_chosen_item) + 1) % items.size()]
	_point_out(_chosen_item)
	speaker.announce(Keepsakes.find(_chosen_item)["title"] + ". " + Keepsakes.find(_chosen_item)["text"], Narration.keepsake(_chosen_item))


func _touch(item: String) -> void:
	speaker.announce(Keepsakes.find(item)["title"] + ". " + Keepsakes.find(item)["text"], Narration.keepsake(item))
	if achievements.earned.has(Keepsakes.ACHIEVEMENT) or Keepsakes.on_table(achievements, _bundled()).size() < Keepsakes.ORDER.size():
		audio.play("click")
		return
	audio.play("ink" if keepsakes.touch(item) else "whisper")
	_show_keepsakes()
	if keepsakes.is_solved():
		_wake_secret_book()


## Es wird dunkel, und danach liegt ein Buch mehr auf dem Tisch.
func _wake_secret_book() -> void:
	state = State.CLOSING
	var news: Array[Dictionary] = achievements.earn(Keepsakes.ACHIEVEMENT)
	await tavern.dim(func() -> void:
		audio.play("book_close")
		keepsakes.touched.clear()
		_shelf = 0
		_read_books())
	state = State.MENU
	_celebrate(news)
	_refresh_hover()


## Spuren des Endes, das dieses Buch zuletzt genommen hat.
func _show_traces(index: int) -> void:
	var story: Story = _table()[index]
	var traces: String = Keepsakes.traces(story, _ended[story.id], Keepsakes.on_table(achievements, _bundled())) if _ended.has(story.id) and story.pages.has(_ended[story.id]) else ""
	if traces != "" and tavern.has_method("set_aftermath"):
		tavern.set_aftermath(index, traces)


func _select_book(index: int) -> void:
	if index < 0 or index >= _book_count():
		return
	var story: Story = _table()[index]
	if story.sealed:
		overlay.show_toast("„%s“ ist versiegelt. Seine Zeit ist noch nicht gekommen." % story.title)
		tavern.shake_sealed(index)
		return
	var needed: Story = _needed_book(story)
	if needed != null:
		var hint: String = "„%s“ ist versiegelt. Erreiche erst ein Ende in „%s“." % [story.title, needed.title]
		overlay.show_toast(hint)
		speaker.announce(hint, [Narration.sealed_hint(needed)])
		tavern.shake_sealed(index)
		return
	_book = index
	_saved_game = saves.load_state(story)
	if _saved_game != null:
		_count_forgotten_ending()
		state = State.DIALOG
		tavern.set_hovered(-1)
		_confirming_restart = false
		_lock_dialog()
		overlay.show_dialog(story.title)
		speaker.announce("%s. %s 1: Weiterlesen. 2: Neu beginnen." % [story.title, overlay.dialog_text()],
			Narration.dialog(overlay.dialog_text(), "Weiterlesen", "Neu beginnen"))
		return
	if saves.last_status == SaveManager.Status.BROKEN:
		overlay.show_toast("Dein Lesezeichen war unbrauchbar und liegt nun beiseite. Das Abenteuer beginnt von vorn.")
	_open(_new_game(story))


func _continue_saved() -> void:
	if _dialog_ready():
		_open(_saved_game)


## Verwirft den Stand erst nach einer Rückfrage.
func _restart_saved() -> void:
	if not _dialog_ready():
		return
	if not _confirming_restart:
		_confirming_restart = true
		_lock_dialog()
		overlay.ask_restart()
		speaker.announce("%s 1: Doch weiterlesen. 2: Ja, neu beginnen." % overlay.dialog_text(),
			Narration.dialog(overlay.dialog_text(), "Doch weiterlesen", "Ja, neu beginnen"))
	else:
		_open(_new_game(_table()[_book]))


## Was das Buch von früheren Durchgängen weiß, gilt ab jetzt für den ganzen neuen.
func _new_game(story: Story) -> GameState:
	if _trial:
		return GameState.create(story, _trial_memory)
	return GameState.create(story, saves.load_memory(story) if story.remembers and settings.value("spiel/gedaechtnis") else {}, hero.for_book(story))


## Stände aus der Zeit, bevor das Buch sich etwas merkte, können schon auf einem Ende stehen.
func _count_forgotten_ending() -> void:
	var story: Story = _saved_game.story
	if story.remembers and _saved_game.page()["ending"] != "" and saves.load_memory(story)["runs"] == 0:
		saves.remember_ending(story, _saved_game.page_id)


func _lock_dialog() -> void:
	_dialog_unlocks_at = Time.get_ticks_msec() + dialog_lock_ms


func _dialog_ready() -> bool:
	return state == State.DIALOG and Time.get_ticks_msec() >= _dialog_unlocks_at


func _on_cancel_button() -> void:
	if _dialog_ready():
		_cancel_dialog()


func _cancel_dialog() -> void:
	if state == State.DIALOG:
		overlay.hide_dialog()
		state = State.MENU
		_refresh_hover()

#endregion


#region Buch

func _open(new_game: GameState) -> void:
	state = State.OPENING
	speaker.stop()
	game = new_game
	page_view = comic_view if game.story.comic else _book_view
	_chart()
	_save()
	audio.play("click")
	overlay.hide_dialog()
	overlay.set_reading(true)
	tavern.set_hovered(-1)
	_set_mood(game.story.mood)
	_update_dread()
	var pages: Array[Texture2D] = page_view.show_state(game)
	await tavern.open_book(_book, pages[0], pages[1])
	_animation_done()


func _select_option(index: int) -> void:
	var options: Array[Dictionary] = game.options()
	if index < 0 or index >= options.size() or not options[index]["enabled"]:
		return
	if options[index]["kind"] == "phantom":
		_dissolve(index)
		return
	index = _vote(index)
	if index < 0:
		return
	audio.play("click")
	match options[index]["kind"]:
		"close":
			_close()
		"reroll":
			game.reroll(roller.call())
			_roll()
		"restart":
			var old_page: int = _page_number()
			game = _new_game(game.story)
			_chart()
			_turn_from(old_page)
		_:
			var roll: int = roller.call() if game.needs_roll(index) else 0
			var old_page: int = _page_number()
			var from: String = game.page_id
			game.choose(index, roll)
			if game.page_id != from:
				_chart(from)
			if game.pending.is_empty():
				_turn_from(old_page)
			else:
				page_view.set_hovered(index)
				_roll()


## Tut nichts, wenn dort keine (unberührte) Scheinwahl steht.
func _dissolve(index: int) -> void:
	if game.fade_phantom(index):
		audio.play("whisper")
		if not _trial:
			_celebrate(achievements.earn("trugbild"))
		page_view.dissolve(index, game)
		reader.show_page(game)
		_refresh_hover()


func _turn_from(old_page: int) -> void:
	state = State.TURNING
	_leave_page()
	if game.page()["ending"] != "":
		if not _trial:
			_ended[game.story.id] = game.page_id
			_record_ending()
		if game.story.remembers and not _trial and not saves.remember_ending(game.story, game.page_id):
			overlay.show_toast("Das Buch konnte sich dieses Ende nicht merken.")
	_update_dread()
	_save()
	_set_mood(game.story.mood) # jede Seite kann ihren eigenen Schauplatz haben
	overlay.hide_result()
	tavern.hide_die()
	var distance: int = _page_number() - old_page
	var pages: Array[Texture2D] = page_view.show_state(game)
	await tavern.turn_page(pages[0], pages[1], distance >= 0, clampi(absi(distance), 1, MAX_SHEETS))
	_animation_done()


func _roll() -> void:
	state = State.ROLLING
	_leave_page()
	_save()
	_update_dread()
	if party.is_active():
		_show_party("%s würfelt" % party.next_roller())
	await tavern.roll_d20(game.pending["roll"])
	if state == State.CLOSING:
		return
	if not _trial and game.pending["roll"] in [1, 20]:
		_celebrate(achievements.earn("zwanzig" if game.pending["roll"] == 20 else "eins"))
	page_view.refresh(game)
	_show_result()
	_animation_done()


func _show_result() -> void:
	overlay.show_result("%s gegen SG %d" % [RightPage.result_line(game.pending), game.pending["dc"]],
		game.pending["success"], "Weiter → Seite %d" % game.story.page_number(game.pending["to"]), game.pending["note"])


func _animation_done() -> void:
	if state == State.CLOSING:
		return
	page_view.settle()
	state = State.READING
	if game.story.comic:
		audio.play(game.page()["comic"]["sound"])
	overlay.comic_hud.show_state(game)
	reader.show_page(game)
	if reader.visible:
		overlay.hide_result()
	party.votes.clear()
	_show_party()
	speaker.announce(Speaker.page_text(game), Narration.page(game), game.story.id)
	_prepare_next_pages()
	_refresh_hover()


func _close() -> void:
	state = State.CLOSING
	_leave_page()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	overlay.hide_result()
	tavern.hide_die()
	page_view.rest()
	_set_mood("")
	await tavern.close_book()
	page_view.stop()
	_show_traces(_book)
	if _seals_stale:
		_lay_out()
	_show_keepsakes()
	if game.page()["ending"] != "":
		tavern.set_unrest(game.story.mood in ["deep", "flesh"])
	_break_seals()
	state = State.MENU
	overlay.set_reading(false)
	_prepare_first_pages()
	if _trial:
		_end_trial()
		return
	_refresh_hover()


## Klang der offenen Seite. Licht ändern nur Bücher mit eigener Stimmung.
func _set_mood(mood: String) -> void:
	if state == State.CLOSING:
		audio.set_mood("")
	elif game.story.comic:
		audio.set_mood(game.page()["comic"]["ambience"])
	else:
		audio.set_mood(mood, game.page()["sound"])
	if game.story.mood != "" and tavern.has_method("set_mood") and _light != mood:
		_light = mood
		tavern.set_mood(mood)


## Bilder der Seiten vorladen, auf denen die offenen Bücher am Tisch aufgehen.
func _prepare_first_pages() -> void:
	var names: Array[String] = []
	for story: Story in _table():
		if story.sealed or _needed_book(story) != null:
			continue
		for page: String in [story.start, saves.peek_page(story)]:
			if story.has_page(page):
				names.append(story.page(page)["illustration"])
		if story.comic:
			names.append(story.comic_cover())
	PagePicture.prepare(names)


## Bilder aller Seiten vorladen, auf die es von hier gehen kann.
func _prepare_next_pages() -> void:
	var names: Array[String] = [game.page()["illustration"]]
	for page: String in game.story.targets(game.page_id) + ([game.story.start, game.story.death_page, game.story.madness_page] as Array[String]):
		if game.story.has_page(page):
			names.append(game.story.page(page)["illustration"])
	PagePicture.prepare(names)


## Je weniger Verstand, desto lauter wird es.
func _update_dread() -> void:
	if game.story.max_sanity > 0:
		audio.set_dread(1.0 - game.sanity / float(game.story.max_sanity))


func _page_number() -> int:
	return game.story.page_number(game.page_id)


func _save() -> void:
	if not saves.save_state(game):
		overlay.show_toast("Der Spielstand konnte nicht gespeichert werden.")

#endregion


#region Erfolge und Vorlesen

func _bundled() -> Array[Story]:
	return library.stories.filter(func(story: Story) -> bool: return story.folder == unlock_dir and not story.sealed)


## Comichefte und das geheime Buch: Sie zählen nicht zur Reihe der Siegel.
func _comics() -> Array[Story]:
	return library.stories.filter(_is_extra)


## Das Buch, in dem noch ein Ende fehlt, damit dieses aufgeht; null = offen.
func _needed_book(story: Story) -> Story:
	return null if settings.value("spiel/alle_buecher") else achievements.locked_by(story, _bundled())


func _record_ending() -> void:
	var bundled: Array[Story] = _bundled()
	var shut: Array[Story] = bundled.filter(func(story: Story) -> bool: return _needed_book(story) != null)
	_celebrate(achievements.record_ending(game.story, game.page_id, library.stories, bundled), true)
	for story: Story in shut:
		if _needed_book(story) == null:
			banner.push("Ein Siegel bricht", story.title, "Das Buch lässt sich jetzt aufschlagen.")


## Nimmt am Tisch die Siegel ab, die nicht mehr gelten.
func _break_seals() -> void:
	for index: int in _book_count():
		if _sealed_now[index] and not _table()[index].sealed and _needed_book(_table()[index]) == null:
			_sealed_now[index] = false
			tavern.unseal(index)
			audio.play("seal")


func _celebrate(news: Array[Dictionary], always_save: bool = false) -> void:
	for entry: Dictionary in news:
		banner.push("Erfolg", entry["title"], entry["text"])
	if (always_save or not news.is_empty()) and not achievements.save():
		overlay.show_toast("Die Erfolge konnten nicht gespeichert werden.")


func _open_hero() -> void:
	if state != State.TITLE or _is_covered():
		return
	audio.play("click")
	title.show_content(false)
	var marks: Array[Dictionary] = Hero.marks(achievements, library.stories)
	hero_panel.open(hero, marks.size(), Keepsakes.owned(achievements, _bundled()), marks)
	speaker.announce(hero_panel.text())


func _on_hero_closed() -> void:
	title.show_content(true)
	if not hero.save():
		overlay.show_toast("Dein Held konnte nicht gespeichert werden.")


func _open_update() -> void:
	if state != State.TITLE or _is_covered():
		return
	audio.play("click")
	title.show_content(false)
	update_panel.open()
	speaker.announce(update_panel.text())


## Reste des letzten Updates wegräumen, dann nach dem nächsten sehen.
func _look_for_updates() -> void:
	if not Updater.is_packaged():
		return
	updater.fell_through = OS.get_cmdline_user_args().has(UpdateInstaller.FAILED)
	for _try: int in 10:
		if UpdateInstaller.clean(OS.get_executable_path().get_base_dir()):
			break
		await get_tree().create_timer(1.0).timeout
	if settings.value("spiel/updates"):
		updater.check()


func _open_party() -> void:
	if state != State.TITLE or _is_covered():
		return
	audio.play("click")
	title.show_content(false)
	party_panel.open(party)


func _on_party_closed() -> void:
	title.show_content(true)
	if not party.save():
		overlay.show_toast("Die Runde konnte nicht gespeichert werden.")


## Schild der Runde: wer gerade abstimmt und wie es steht.
func _show_party(headline: String = "") -> void:
	if not party.is_active() or state == State.CLOSING:
		return
	var choices: int = game.options().filter(func(option: Dictionary) -> bool: return option["kind"] == "choice" and option["enabled"]).size()
	if headline == "" and choices > 1:
		headline = "%s stimmt ab" % party.voter()
	overlay.set_caption(headline, party.tally())


## Mit mehreren am Tisch zählt jeder Klick als Stimme. Liefert die beschlossene Entscheidung oder -1.
func _vote(index: int) -> int:
	var open_choices: Array[Dictionary] = game.options().filter(func(option: Dictionary) -> bool: return option["kind"] == "choice" and option["enabled"])
	if not party.is_active() or open_choices.size() < 2:
		return index
	var decided: int = party.vote(index)
	if decided < 0:
		audio.play("click")
		_show_party()
	elif party.was_tie:
		overlay.show_toast("Gleichstand. Das Los fällt auf %d." % (decided + 1))
	return decided


func _open_map() -> void:
	if state != State.READING or _is_covered():
		return
	audio.play("page_turn")
	magnifier.clear()
	way_panel.open(game.story, ways, game.page_id, achievements.found_endings(game.story).size())
	speaker.announce(way_panel.text())


## Probespiele aus der Werkstatt hinterlassen keine Spur auf der Karte.
func _chart(from: String = "") -> void:
	if not _trial and not ways.record(game.story, game.page_id, from):
		overlay.show_toast("Die Karte konnte nicht gespeichert werden.")


func _open_achievements() -> void:
	if state != State.TITLE or _is_covered():
		return
	audio.play("click")
	title.show_content(false)
	achievements_menu.open(achievements, _bundled(), settings.value("spiel/alle_buecher"), _comics())
	speaker.announce(achievements_menu.text())


func _apply_reader() -> void:
	reader.enabled = settings.value("zugang/lesefenster")
	reader.font_size = settings.value("zugang/groesse")
	reader.plain_font = settings.value("zugang/schrift") == "klar"
	reader.colors = settings.value("zugang/farben")
	if state != State.READING:
		return
	reader.show_page(game)
	if game.pending.is_empty():
		return
	if reader.visible:
		overlay.hide_result()
	else:
		_show_result()


## Beim Umblättern, Würfeln und Zuklappen.
func _leave_page() -> void:
	reader.close()
	magnifier.clear()
	speaker.stop()


## V: Seite oder Bücher vorlesen; noch einmal V hält an.
func _toggle_speech() -> void:
	if speaker.is_speaking():
		speaker.stop()
		return
	var heard: bool = speaker.speak(Speaker.page_text(game), Narration.page(game), game.story.id) if state == State.READING \
		else speaker.speak(_table_text(), _table_parts())
	if not heard:
		overlay.show_toast("Auf diesem System wurde keine Sprachausgabe gefunden.")


func _announce_table() -> void:
	speaker.announce(_table_text(), _table_parts())


func _table_parts() -> Array[String]:
	var sealed: Array[bool] = []
	for story: Story in _table():
		sealed.append(story.sealed or _needed_book(story) != null)
	return Narration.table(_table(), sealed)


func _table_text() -> String:
	var parts: PackedStringArray = ["Wähle ein Buch mit den Zifferntasten."]
	for index: int in _book_count():
		var story: Story = _table()[index]
		parts.append("%d: %s%s." % [index + 1, story.title, ", versiegelt" if story.sealed or _needed_book(story) != null else ""])
	return "\n".join(parts)


## Mit Tastatur angewählte Knöpfe und Einstellungen.
func _announce_focus(control: Control) -> void:
	if not speaker.enabled:
		return
	if control is Button:
		speaker.speak((control as Button).text, [Narration.button((control as Button).text)])
	elif settings_menu.visible:
		var key: String = settings_menu.row_key(control)
		speaker.speak(settings_menu.row_text(control),
			Narration.setting(GameSettings.SPECS[key], settings.value_text(key)) if key != "" else [] as Array[String])


func _announce_setting(key: String) -> void:
	if speaker.enabled and settings_menu.visible and key != "zugang/vorlesen":
		var value: String = settings.value_text(key)
		speaker.speak(value, [Narration.setting(GameSettings.SPECS[key], value)[1]])


## Aufschriften aller Knöpfe, die _announce_focus() vorliest (für tools/stimme).
func spoken_buttons() -> Array[String]:
	var out: Array[String] = ["Weiterlesen", "Neu beginnen", "Doch weiterlesen", "Ja, neu beginnen", "Zum Tisch", "Hauptmenü",
		"Gemeinsam spielen: An", "Gemeinsam spielen: Aus"]
	for menu: Node in [title, settings_menu, achievements_menu, hero_panel, party_panel, overlay]:
		for found: Node in menu.find_children("*", "Button", true, false):
			var text: String = (found as Button).text
			if text.length() > 2 and not out.has(text):
				out.append(text)
	return out

#endregion


## Esc: vom Tisch ins Hauptmenü, Dialog abbrechen oder das Buch schließen, auch mitten in einer Animation.
func _leave() -> void:
	match state:
		State.MENU:
			_show_title()
		State.DIALOG:
			_cancel_dialog()
		State.OPENING, State.READING, State.TURNING, State.ROLLING:
			_close()


func _exit_tree() -> void:
	PagePicture.forget_prepared()


## Erst den Ton auslaufen lassen, sonst meldet Godot beim Beenden belegte Ressourcen.
func _quit() -> void:
	if _quitting:
		return
	_quitting = true
	speaker.stop()
	set_process_unhandled_input(false)
	audio.stop_all()
	_book_view.stop()
	comic_view.stop()
	await get_tree().create_timer(0.1).timeout
	quitter.call()


func _toggle_fullscreen() -> void:
	var mode: int = get_window_mode.call()
	if mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]:
		_remember_window("fenster")
		set_window_mode.call(_mode_before_fullscreen)
	else:
		_mode_before_fullscreen = mode
		_remember_window("vollbild")


## Wirkt über _apply() auch gleich auf das Fenster.
func _remember_window(mode: String) -> void:
	settings.set_value("anzeige/fenster", mode)


func _show_book_caption(index: int) -> void:
	if index < 0 or index >= _book_count():
		overlay.set_caption("Wähle ein Buch" if _book_count() > 0 else "")
		return
	var story: Story = _table()[index]
	var needed: Story = _needed_book(story)
	if needed != null:
		overlay.set_caption(story.title, "Versiegelt · Erreiche ein Ende in „%s“" % needed.title)
	else:
		overlay.set_caption(story.title, "Versiegelt" if story.sealed else story.subtitle)


func _book_count() -> int:
	return _table().size()


func _read_arguments() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--user-dir="):
			user_dir = argument.trim_prefix("--user-dir=")
		elif argument == "--tisch":
			start_at_title = false
		elif argument.begins_with("--stories-dir="):
			story_dirs = [argument.trim_prefix("--stories-dir=")]


func _connect_overlay() -> void:
	overlay.continue_pressed.connect(_continue_saved)
	overlay.restart_pressed.connect(_restart_saved)
	overlay.cancel_pressed.connect(_on_cancel_button)
	overlay.leave_pressed.connect(_leave)
	overlay.settings_pressed.connect(_open_settings)
	overlay.map_pressed.connect(_open_map)
	way_panel.closed.connect(_refresh_hover)
	overlay.browse_pressed.connect(_browse)
	overlay.result_pressed.connect(func() -> void:
		if state == State.READING:
			_select_option(0))


func _load_books() -> void:
	if tavern == null:
		tavern = (load(TAVERN_SCENE) as PackedScene).instantiate() as Node3D
	add_child(tavern)
	tavern.sfx.connect(func(sound: String) -> void: audio.play(sound))
	if tavern.has_signal("outside"):
		tavern.outside.connect(audio.set_outside)
	# Nach der Kamerafahrt liegt unter dem ruhenden Zeiger vielleicht ein Buch
	tavern.arrived.connect(func() -> void:
		if state == State.MENU:
			_refresh_hover())
	_read_books()


## Mitgelieferte Bücher zuerst, dann die eigenen aus der Buchwerkstatt.
func _read_books() -> void:
	_books_stale = false
	var own: String = editor.store.dir
	var secret: Array[String] = []
	if achievements.earned.has(Keepsakes.ACHIEVEMENT):
		secret.append(secret_dir)
	library.load_dirs(story_dirs + ([own] as Array[String]) + secret)
	var bundled: Array[Story] = library.stories.filter(func(story: Story) -> bool: return not story.folder.begins_with(own))
	bundled.append_array(library.stories.filter(func(story: Story) -> bool: return story.folder.begins_with(own)))
	var comics: Array[Story] = bundled.filter(_is_extra)
	var hidden: Array[Story] = comics.filter(func(story: Story) -> bool: return not story.comic)
	comics = comics.filter(func(story: Story) -> bool: return story.comic)
	for story: Story in hidden:
		comics.insert(mini(1, comics.size()), story)
	bundled = bundled.filter(func(story: Story) -> bool: return not _is_extra(story))
	for comic: Story in comics: # zwei Hefte und das geheime Buch liegen beim ersten Stapel, weitere danach
		bundled.insert(mini(MAX_BOOKS + comics.find(comic), bundled.size()), comic)
	library.stories = bundled
	achievements.adopt(library.stories)
	achievements.evaluate(library.stories, _bundled())
	overlay.set_problems(library.problems)
	for problem: String in library.problems:
		print("Buch übersprungen – ", problem)
	_shelf = clampi(_shelf, 0, _shelves() - 1)
	_lay_out()
	if _book_count() == 0:
		overlay.show_toast("Auf dem Tisch liegt kein lesbares Buch.")
