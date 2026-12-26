class_name StartScreen
extends CanvasLayer
## Ladebild: Emblem und Balken, bis die Taverne wirklich fertig gezeichnet ist.
##
## Dateien laden ist der kleinere Teil. Beim ersten Start übersetzt die Grafikkarte alle Shader, das
## dauert bis zu einer halben Minute. Tavern.unveil() zeigt deshalb hinter diesem Bild ein Stück nach dem anderen.

## Hier keine Klassen des Spiels nennen (Main, Tavern): Godot lüde sie sonst samt Bildern, bevor das Ladebild steht.
const MAIN_SCENE: String = "res://scenes/main.tscn"
const TAVERN_SCENE: String = "res://scenes/tavern.tscn"
## Anteile am Balken: Dateien, Aufbau, erstes Zeichnen.
const LOADED: float = 0.22
const BUILT: float = 0.36
const LINES: Array[String] = ["Die Bücher werden abgestaubt …", "Der Tisch wird gedeckt …", "Die Kerzen werden angezündet …",
	"Der Krug wird gefüllt …", "Der Nebel zieht auf …"]
## Merkt sich Grafikkarte und Engine, für die schon einmal alles übersetzt wurde.
const KNOWN: String = "user://grafik_bereit.txt"
const BAR: Vector2 = Vector2(620, 18)
const BRASS: Color = Color(0.70, 0.53, 0.27)

var progress: float = 0.0
var _shown: float = 0.0
var _root: Control = Control.new()
var _bar: Control = Control.new()
var _line: Label = _label(PageStyle.BODY, 30, Color(0.88, 0.79, 0.62))
var _hint: Label = _label(PageStyle.SMALL, 22, Color(0.62, 0.53, 0.40))


func _init() -> void:
	layer = 100
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var back: ColorRect = ColorRect.new()
	back.color = Color(0.035, 0.022, 0.015)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	center.add_child(column)
	var emblem: TextureRect = TextureRect.new()
	emblem.texture = load("res://assets/title/emblem.png")
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	emblem.custom_minimum_size = Vector2(440, 440)
	column.add_child(emblem)
	_bar.custom_minimum_size = BAR
	_bar.draw.connect(_draw_bar)
	column.add_child(_bar)
	column.add_child(_line)
	column.add_child(_hint)
	_hint.text = " " if FileAccess.get_file_as_string(KNOWN) == _machine() else "Der erste Start dauert etwas länger, danach geht es schnell."
	_step(0.0)


func _ready() -> void:
	if UpdateInstaller.wanted():
		_install_update()
	else:
		_run()


## Diese Fassung liegt noch im Austauschordner: erst an den richtigen Platz kopieren, dann dort neu starten.
func _install_update() -> void:
	_hint.text = "Bitte nicht ausschalten."
	_line.text = "Das Update wird eingespielt …"
	var program: String = OS.get_executable_path()
	var target: String = UpdateInstaller.target_of(program)
	var installer: UpdateInstaller = UpdateInstaller.new()
	await get_tree().create_timer(1.0).timeout # das alte Spiel beendet sich gerade
	var thread: Thread = Thread.new()
	thread.start(installer.install.bind(program.get_base_dir(), target))
	while thread.is_alive():
		progress = installer.progress
		await get_tree().process_frame
	var trouble: String = thread.wait_to_finish()
	if trouble != "":
		printerr("Update: ", trouble)
	OS.create_process(target.path_join(program.get_file()), [] if trouble == "" else ["--", UpdateInstaller.FAILED])
	get_tree().quit()


## Während des Ladens kommt nichts bei den Menüs darunter an.
func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouse:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# Nach einem langen Bild nicht springen, sondern aufholen
	_shown = move_toward(_shown, progress, minf(delta, 0.05) * maxf(1.2, (progress - _shown) * 8.0))
	_bar.queue_redraw()


func _run() -> void:
	var files: Array[String] = [MAIN_SCENE, TAVERN_SCENE]
	for file: String in files:
		ResourceLoader.load_threaded_request(file, "", true)
	for i: int in files.size():
		var part: Array = [0.0]
		while ResourceLoader.load_threaded_get_status(files[i], part) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_step(LOADED * (i + float(part[0])) / files.size())
			await get_tree().process_frame
	var scene: PackedScene = ResourceLoader.load_threaded_get(MAIN_SCENE)
	var room: PackedScene = ResourceLoader.load_threaded_get(TAVERN_SCENE)
	_step(LOADED)
	await _drawn()
	var main: Node = scene.instantiate()
	var tavern: Node3D = room.instantiate()
	main.set("tavern", tavern)
	tavern.call("veil")
	get_tree().root.add_child(main)
	get_tree().root.move_child(self, -1) # Eingaben zuerst hier
	get_tree().current_scene = main
	_step(BUILT)
	await tavern.call("unveil", func(part: float) -> void: _step(lerpf(BUILT, 1.0, part)))
	_step(1.0)
	while _shown < 0.999:
		await get_tree().process_frame
	set_process_input(false)
	var file: FileAccess = FileAccess.open(KNOWN, FileAccess.WRITE)
	if file:
		file.store_string(_machine())
		file.close()
	var tween: Tween = create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, 0.7)
	await tween.finished
	queue_free()


static func _machine() -> String:
	return "%s / %s" % [RenderingServer.get_video_adapter_name(), Engine.get_version_info()["string"]]


func _step(part: float) -> void:
	progress = maxf(progress, part)
	_line.text = LINES[mini(int(progress * LINES.size()), LINES.size() - 1)]


## Zwei Bilder abwarten: Dann steht der neue Balken sicher auf dem Schirm, bevor es kurz hakt.
func _drawn() -> void:
	for i: int in 2:
		await get_tree().process_frame


func _draw_bar() -> void:
	var box: Rect2 = Rect2(Vector2.ZERO, _bar.size)
	_bar.draw_rect(box, Color(0.09, 0.055, 0.032))
	var fill: Rect2 = Rect2(Vector2(4, 4), Vector2((box.size.x - 8) * _shown, box.size.y - 8))
	if fill.size.x > 1.0:
		_bar.draw_polygon(PackedVector2Array([fill.position, Vector2(fill.end.x, fill.position.y), fill.end, Vector2(fill.position.x, fill.end.y)]),
				PackedColorArray([Color(0.62, 0.24, 0.05), Color(1.0, 0.72, 0.28), Color(0.80, 0.42, 0.10), Color(0.38, 0.12, 0.03)]))
	_bar.draw_rect(box, BRASS, false, 2.0)
	for x: float in [0.0, box.size.x]: # Nieten an den Enden
		_bar.draw_circle(Vector2(x, box.size.y / 2.0), 9.0, BRASS)
		_bar.draw_circle(Vector2(x - 2.0, box.size.y / 2.0 - 2.0), 4.0, Color(0.92, 0.77, 0.47))


static func _label(font: Font, size: int, color: Color) -> Label:
	var out: Label = Label.new()
	out.add_theme_font_override("font", font)
	out.add_theme_font_size_override("font_size", size)
	out.add_theme_color_override("font_color", color)
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return out
