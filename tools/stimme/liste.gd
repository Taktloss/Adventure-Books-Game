extends SceneTree
## Schreibt alle Stücke, die aufgenommen werden sollen, als {Buch: [Text]} in eine JSON-Datei:
## godot --headless --path . --script res://tools/stimme/liste.gd -- <Zieldatei>

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var main: Main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.tavern = (load("res://tests/fake_tavern.gd") as GDScript).new()
	main.user_dir = args[0].get_base_dir().path_join("leer")
	main.story_dirs = main.story_dirs + ([Keepsakes.SECRET_DIR] as Array[String]) # das geheime Buch wird mit aufgenommen
	root.add_child(main)
	await process_frame
	var out: Dictionary = {}
	for story: Story in main.library.stories:
		out[story.id] = Narration.all_of(story)
	out["menue"] = Narration.menu(main.library.stories, main.spoken_buttons())
	FileAccess.open(args[0], FileAccess.WRITE).store_string(JSON.stringify(out, " "))
	quit()
