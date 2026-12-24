extends "res://tests/test_case.gd"

const GOOD: String = "res://tests/fixtures/gut/testbuch.json"


func test_loads_and_normalises() -> void:
	var story: Story = Story.load_file(GOOD)
	ok(story != null, "Testbuch lädt: " + Story.last_error)
	eq(story.id, "testbuch", "id")
	eq(story.pages.size(), 6, "Seitenzahl")
	eq(story.max_hp, 10, "LP")
	eq(story.page("5")["choices"], [], "Ende ohne choices bekommt leere Liste")
	eq(story.page_number("9"), 9, "Seitennummer")
	eq(story.errors(), PackedStringArray(), "keine schweren Fehler")


func test_sealed_without_pages() -> void:
	var story: Story = Story.load_file("res://tests/fixtures/gut/siegel.json")
	ok(story != null and story.sealed, "versiegelt lädt ohne pages")
	eq(story.validate(), PackedStringArray(), "keine Meldungen")


func test_broken_files_return_null() -> void:
	for file: String in ["a_syntax", "b_liste", "c_typen", "e_pfad"]:
		eq(Story.load_file("res://tests/fixtures/kaputt/%s.json" % file) == null, true, file)
		ok(not Story.last_error.is_empty(), file + " nennt einen Grund")
	eq(Story.load_file("res://gibt/es/nicht.json") == null, true, "fehlende Datei")


func test_validate_finds_problems() -> void:
	var dead: Story = Story.load_file("res://tests/fixtures/kaputt/d_tot.json")
	ok("77" in "\n".join(dead.errors()), "toter Verweis")
	var warn: String = "\n".join(Story.load_file("res://tests/fixtures/warnungen.json").validate())
	for part: String in ["gibtsnicht", "Seite 2", "Seite 3", "Seite 4", "effekts"]:
		ok(part in warn, "Meldung zu %s in: %s" % [part, warn])


func test_library_skips_broken_books() -> void:
	var library: StoryLibrary = StoryLibrary.new()
	library.load_dirs(["res://tests/fixtures/gut", "res://tests/fixtures/kaputt"])
	eq(library.stories.size(), 2, "nur gute Bücher")
	eq(library.problems.size(), 5, "je kaputte Datei eine Meldung")
	eq(library.stories[0].id, "testbuch", "Sortierung nach order")
	library.load_dirs(["res://tests/fixtures/gut", "res://tests/fixtures/gut"])
	eq(library.stories.size(), 2, "doppelte ids übersprungen")


func test_shipped_stories_are_clean() -> void:
	var library: StoryLibrary = StoryLibrary.new()
	library.load_dirs(["res://stories", "res://geheim"])
	eq(library.problems, PackedStringArray(), "mitgelieferte Bücher laden")
	ok(library.stories.size() >= 1, "mindestens ein Buch")
	for story: Story in library.stories:
		eq(story.validate(), PackedStringArray(), story.id)
