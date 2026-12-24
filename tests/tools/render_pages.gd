extends SceneTree
## Rendert Buchseiten als PNG: env -u WAYLAND_DISPLAY xvfb-run -a godot --display-driver x11 --audio-driver Dummy --path . --script res://tests/tools/render_pages.gd -- <Zielordner> [Story] [Seite …]
## Zusätze zur Seite: ! volles Gepäck, ~ verstört, + zweiter Durchgang, * nach Verwandlungen und Scheinwahlen (z. B. 22!*)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var story: Story = Story.load_file(args[1] if args.size() > 1 else "res://tests/fixtures/gut/testbuch.json")
	var view: PageView = PageView.new()
	root.add_child(view)
	var state: GameState = GameState.create(story)
	var pages: PackedStringArray = args.slice(2) if args.size() > 2 else PackedStringArray(["1", "2"])
	for page_spec: String in pages:
		state = GameState.create(story, {"runs": 1, "last": "any"} if page_spec.contains("+") else {})
		if page_spec.contains("!"):  # voll beladener Heldenbogen
			state.items = ["Kurzschwert", "Brot", "Seil", "Silberglocke", "Sonnenklinge", "Reißzahn des Wolfs"]
			state.changes = ["−3 LP", "Silberglocke erhalten", "Brot verloren", "Verstand +1"]
			state.hp = 5
		if page_spec.contains("~"):  # verstört
			state.sanity = mini(story.mad_at, 3)
			state.entry_sanity = state.sanity
		state.page_id = page_spec.rstrip("!~+*")
		if state.page()["ending"] == "death":
			state.hp = 0
		elif state.page()["ending"] == "madness":
			state.sanity = 0
		await _shoot(view, state, args[0].path_join("seite_%s.png" % page_spec), 1, page_spec.contains("*"))
	if args.size() <= 2:
		state = GameState.create(story)
		state.choose(2, 14)
		await _shoot(view, state, args[0].path_join("probe.png"), -1)
		state.choose(0)
		await _shoot(view, state, args[0].path_join("ende.png"), 0)
	quit()


func _shoot(view: PageView, state: GameState, path: String, hover: int, later: bool = false) -> void:
	var textures: Array[Texture2D] = view.show_state(state)
	if later:  # nach allen Verwandlungen, Scheinwahlen zerlaufen
		view.settle()
		for index: int in state.options().size():
			if state.fade_phantom(index):
				view.dissolve(index, state)
		for _step: int in 40:
			view.right_page()._process(1.0)
	view.set_hovered(hover)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var sheet: Image = Image.create(2048, 1448, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.87, 0.79, 0.62))
	for side: int in 2:
		var image: Image = textures[side].get_image()
		image.convert(Image.FORMAT_RGBA8)
		sheet.blend_rect(image, Rect2i(0, 0, 1024, 1448), Vector2i(1024 * side, 0))
	sheet.save_png(path)
	print(path, " Schrift ", view.right_page().font_size)
