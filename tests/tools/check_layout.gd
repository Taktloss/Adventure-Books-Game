extends SceneTree
## Prüft ein Buch, auch außerhalb von stories/: Validierung und Schriftgrad aller Fassungen jeder Seite.
## godot --headless --audio-driver Dummy --path . --script res://tests/tools/check_layout.gd -- <buch.json> [<buch.json> …]

const PageViewTests: GDScript = preload("res://tests/test_page_view.gd")
const Extras: GDScript = preload("res://tests/test_extras.gd")
const GOOD_SIZE: int = 40


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view: PageView = PageView.new()
	root.add_child(view)
	for path: String in OS.get_cmdline_user_args():
		_check(path, view)
	quit()


func _check(path: String, view: PageView) -> void:
	var story: Story = Story.load_file(path)
	if story == null:
		print("%s: %s" % [path, Story.last_error])
		return
	print("== %s" % path)
	for problem: String in story.validate():
		print("  ", problem)
	var sizes: Dictionary = {}
	var count: int = 0
	for page_id: String in story.pages:
		for state: GameState in PageViewTests.variants(story, page_id):
			view.show_state(state)
			var page: RightPage = view.right_page()
			var label: String = "Seite %s (Verstand %d, letztes Ende „%s“, %d Wahlen)" % [
				page_id, state.entry_sanity, state.last_ending, page.option_rects.size()]
			count += 1
			sizes[page.font_size] = int(sizes.get(page.font_size, 0)) + 1
			if page.font_size < GOOD_SIZE:
				print("  %s: Schrift nur %d, %d Zeichen Text" % [label, page.font_size, state.page_text().length()])
			if page.set_text() != " ".join(state.page_text().replace("\n", " ").split(" ", false)):
				print("  %s: Text unvollständig" % label)
			if page.note_rects().size() < state.page_notes().size():
				print("  %s: kein Platz für alle Notizen" % label)
			if page.ready_shifts() < state.page_shifts().size():
				print("  %s: eine Verwandlung passt nicht" % label)
			var notes: RefCounted = Extras.new()
			Extras.expect_notes_free(notes, page, label)
			for failure: String in notes.failures:
				print("  ", failure)
	print("  %d Fassungen, Schriftgrade: %s" % [count, sizes])
