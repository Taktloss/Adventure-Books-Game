class_name StoryLibrary
extends RefCounted
## Lädt alle Bücher eines oder mehrerer Ordner und überspringt unbrauchbare.
## Ein Buch ist eine .json-Datei oder ein Unterordner mit book.json (eigene Bücher, siehe BookStore).

var stories: Array[Story] = []
## Lesbare Meldungen zu übersprungenen Dateien.
var problems: PackedStringArray = []


func load_dirs(dirs: Array[String]) -> void:
	stories.clear()
	problems.clear()
	var ids: Dictionary = {}
	for dir: String in dirs:
		if not DirAccess.dir_exists_absolute(dir):
			continue
		var files: PackedStringArray = DirAccess.get_files_at(dir)
		files.sort()
		for file: String in files:
			if file.get_extension().to_lower() == "json":
				_load_book(dir.path_join(file), ids)
		var folders: PackedStringArray = DirAccess.get_directories_at(dir)
		folders.sort()
		for folder: String in folders:
			var path: String = dir.path_join(folder).path_join(Abook.BOOK)
			if not folder.begins_with(".") and FileAccess.file_exists(path):
				_load_book(path, ids)
	stories.sort_custom(func(a: Story, b: Story) -> bool:
		return a.order < b.order if a.order != b.order else a.id < b.id)


func _load_book(path: String, ids: Dictionary) -> void:
	var story: Story = Story.load_file(path)
	var reason: String = Story.last_error
	if story != null:
		var errors: PackedStringArray = story.errors()
		if not errors.is_empty():
			reason = errors[0]
		elif ids.has(story.id):
			reason = "id „%s“ ist schon vergeben" % story.id
	if not reason.is_empty():
		problems.append("%s: %s" % [path.get_file() if path.get_file() != Abook.BOOK else path.get_base_dir().get_file(), reason])
		return
	ids[story.id] = true
	stories.append(story)
