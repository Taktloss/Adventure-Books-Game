extends "res://tests/test_case.gd"

const Extras: GDScript = preload("res://tests/test_extras.gd")
const PAGE: Rect2 = Rect2(0, 0, 1024, 1448)

var story: Story
var state: GameState
var view: PageView


func before() -> void:
	story = Story.load_file("res://tests/fixtures/gut/testbuch.json")
	state = GameState.create(story)
	view = PageView.new()
	tree.root.add_child(view)


func after() -> void:
	view.queue_free()
	await tree.process_frame


func test_fonts_cover_german() -> void:
	for font: Font in [PageStyle.BODY, PageStyle.SMALL, PageStyle.STRONG, PageStyle.TITLE, PageStyle.TITLE_BOLD]:
		for character: String in "äöüÄÖÜß„“‚‘’–—…→·−+éè":
			ok(font.has_char(character.unicode_at(0)), "%s hat %s" % [(font as FontVariation).base_font.resource_path, character])


func test_textures_and_double_buffer() -> void:
	var first: Array[Texture2D] = view.show_state(state)
	eq(first.size(), 2, "links und rechts")
	eq(first[1].get_size(), Vector2(1024, 1448), "Größe")
	var old_page: RightPage = view.right_page()
	var old_rects: Array[Rect2] = old_page.option_rects.duplicate()
	state.choose(0)
	var second: Array[Texture2D] = view.show_state(state)
	for texture: Texture2D in second:
		ok(not first.has(texture), "neue Seite nutzt eigene Texturen")
	eq(old_page.option_rects, old_rects, "alte Seite unverändert")
	ok(view.right_page() != old_page, "neue Seite aktiv")
	state.choose(0)
	eq(view.show_state(state), first, "Puffer wechseln sich ab")


func test_hits() -> void:
	view.show_state(state)
	var rects: Array[Rect2] = view.right_page().option_rects
	eq(rects.size(), 4, "vier Wahlen")
	for index: int in rects.size():
		ok(PAGE.encloses(rects[index]), "auf der Seite")
		eq(view.option_at({"side": 1, "uv": rects[index].get_center() / PAGE.size}), index, "Treffer %d" % index)
		eq(view.option_at({"side": 0, "uv": rects[index].get_center() / PAGE.size}), -1, "linke Seite")
		if index > 0:
			ok(not rects[index].intersects(rects[index - 1]), "keine Überlappung")
	eq(view.option_at({}), -1, "neben dem Buch")
	eq(view.option_at({"side": 1, "uv": Vector2(0.5, 0.05)}), -1, "im Text")


func test_long_text_shrinks_and_stays_above_choices() -> void:
	view.show_state(state)
	var normal: int = view.right_page().font_size
	for repeat: int in [6, 14, 60]:
		story.pages["1"]["text"] = "\n\n".join(PackedStringArray(range(repeat).map(func(_i: int) -> String:
			return "Übermütige Zwerge fraßen süße Äpfel und erzählten Geschichten von Königen, Drachen und längst versunkenen Städten.")))
		view.show_state(state)
		var page: RightPage = view.right_page()
		ok(page.font_size < normal, "Schrift schrumpft bei %d Absätzen" % repeat)
		ok(page.text_rect.end.y <= page.option_rects[0].position.y, "Text endet über den Wahlen (%d)" % repeat)
		ok(PAGE.encloses(page.option_rects[3]), "letzte Wahl sichtbar")


func test_many_long_choices_fit() -> void:
	for choice: Dictionary in story.pages["1"]["choices"]:
		choice["text"] = "Eine sehr ausführlich beschriebene Entscheidung, die über mehrere Zeilen reicht und trotzdem Platz finden muss"
	view.show_state(state)
	ok(PAGE.encloses(view.right_page().option_rects[3]), "passt")
	ok(view.right_page().text_rect.end.y <= view.right_page().option_rects[0].position.y, "überlappt nicht")


func test_result_and_hover() -> void:
	view.show_state(state)
	view.set_hovered(1)
	eq(view.right_page().hovered, 1, "Hover")
	view.set_hovered(3)
	eq(view.right_page().hovered, -1, "gesperrte Wahl leuchtet nicht")
	var page: RightPage = view.right_page()
	state.choose(2, 14)
	view.refresh(state)
	eq(view.right_page(), page, "Ergebnis erscheint auf derselben Seite")
	eq(page.option_rects.size(), 1, "nur Weiter")
	eq(RightPage.result_line(state.pending), "14 + 2 = 16", "Rechnung")
	eq(RightPage.result_line({"roll": 5, "modifier": -2}), "5 − 2 = 3", "negatives Attribut")


## Jede Zeile bleibt in der Breite, und zusammen ergeben sie genau den Ausgangstext.
func test_typesetting_loses_no_letters() -> void:
	var library: StoryLibrary = StoryLibrary.new()
	library.load_dirs(["res://stories", "res://geheim"])
	var texts: Array[String] = ["Kurz.", "Donaudampfschifffahrtsgesellschaftskapitänsmützenabzeichen glänzt", "a  b"]
	for book: Story in library.stories:
		for page_id: String in book.pages:
			for variant: String in [book.page(page_id)["text"], book.page(page_id)["mad_text"]] + book.page(page_id)["again"].values():
				texts.append(variant.replace("\n\n", " "))
	for text: String in texts:
		for size: int in [24, 40]:
			var block: Typesetter = Typesetter.new(text, PageStyle.BODY, size, 800.0, 120.0, 3)
			var plain: String = ""
			for line: Dictionary in block.lines:
				plain += line["text"].trim_suffix("-") if line["hyphen"] else line["text"] + " "
				ok(line["right"] <= 800.5, "Zeile zu breit: " + line["text"])
			eq(plain.strip_edges(), " ".join(text.split(" ", false)), "Text vollständig")
			ok(block.lines.size() < 2 or block.lines[0]["left"] == 120.0, "Einzug neben der Initiale")


## Alle unterscheidbaren Fassungen einer Seite: erster Durchgang, jeder Verstand, nach jedem erwähnten Ende,
## ohne Gepäck und mit allem, wonach Notizen, Verwandlungen und Wahlen fragen.
static func variants(book: Story, page_id: String) -> Array[GameState]:
	var out: Array[GameState] = []
	var seen: Dictionary = {}
	var wanted: Dictionary = {"item": [], "flag": []}
	for list: String in ["notes", "shifts", "choices"]:
		for entry: Dictionary in book.page(page_id)[list]:
			for key: String in ["item", "flag"]:
				if entry["requires"].has(key):
					wanted[key].append(entry["requires"][key])
	for ending: String in [""] + book.page(page_id)["again"].keys():
		for mind: int in ([0] if book.max_sanity == 0 else range(1, book.max_sanity + 1)):
			for loaded: bool in [false, true]:
				var reader: GameState = GameState.create(book, {} if ending == "" else {"runs": 1, "last": ending})
				reader.page_id = page_id
				reader.sanity = mind
				reader.entry_sanity = mind
				reader.items.assign(wanted["item"] if loaded else [])
				reader.flags.assign(wanted["flag"] if loaded else [])
				var signature: String = str([reader.page_text(), reader.page_notes(), reader.page_shifts(), reader.mad, reader.options()])
				if not seen.has(signature):
					seen[signature] = true
					out.append(reader)
	return out


## Initiale, Anführungszeichen und Blocksatz ergeben zusammen genau den Text der Story, in jeder Fassung.
func test_every_shipped_page_is_complete() -> void:
	var library: StoryLibrary = StoryLibrary.new()
	library.load_dirs(["res://stories", "res://geheim"])
	for book: Story in library.stories:
		for page_id: String in book.pages:
			for reader: GameState in variants(book, page_id):
				view.show_state(reader)
				var page: RightPage = view.right_page()
				var label: String = "%s, Seite %s (Verstand %d, Ende %s)" % [book.id, page_id, reader.entry_sanity, reader.last_ending]
				eq(page.set_text(), " ".join(reader.page_text().replace("\n", " ").split(" ", false)), label + " vollständig")
				ok(page.text_rect.end.y <= page.header_top(), label + " passt")
				ok(page.font_size >= 40, "%s gut lesbar (Schrift %d)" % [label, page.font_size])
				eq(page.note_rects().size(), reader.page_notes().size(), label + ": alle Notizen haben Platz")
				Extras.expect_notes_free(self, page, label)


func test_initials_exist_and_are_sharp() -> void:
	for letter: String in "ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ0123456789äz":
		ok(WoodcutInitial.exists_for(letter), letter + " vorhanden")
		var image: Image = (load(WoodcutInitial.path_for(letter)) as Texture2D).get_image()
		ok(image.get_width() >= 512 and image.get_width() == image.get_height(), letter + " groß und quadratisch")
		ok(image.has_mipmaps(), letter + " mit Mipmaps, sonst flimmert es in Lesegröße")
		ok(image.detect_alpha() != Image.ALPHA_NONE, letter + " transparent")
	for other: String in ["É", "…", "/", ""]:
		eq(WoodcutInitial.exists_for(other), false, "ohne Bild: " + other)



func test_horror_books_have_their_own_initials() -> void:
	for style: String in ThemedOrnaments.STYLES:
		for letter: String in "ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ":
			var path: String = WoodcutInitial.path_for(letter, style)
			ok(path.contains("/%s/" % style), "%s eigens für %s" % [letter, style])
			ok((load(path) as Texture2D).get_image().has_mipmaps(), "%s (%s) mit Mipmaps" % [letter, style])
		eq(WoodcutInitial.path_for("7", style), WoodcutInitial.path_for("7"), "Ziffern wie gewohnt")
	eq(WoodcutInitial.path_for("D", "dragon"), WoodcutInitial.path_for("D"), "Drachenbuch behält das Flechtwerk")

func test_opening_quote_stands_before_the_box() -> void:
	eq(RightPage.split_opening("„Na also“"), PackedStringArray(["„", "N", "a also“"]), "mit Anführungszeichen")
	eq(RightPage.split_opening("Über"), PackedStringArray(["", "Ü", "ber"]), "Umlaut")
	eq(RightPage.split_opening("… und"), PackedStringArray(["", "", "… und"]), "kein Buchstabe, keine Initiale")
	eq(RightPage.split_opening("Élan"), PackedStringArray(["", "", "Élan"]), "ohne Bild normaler Textanfang")


func test_titles_fit_the_banner() -> void:
	for title: String in ["Wald", "Die alte Straße", "Die Brücke über die Schlucht", "",
			"Die unfassbar lange Überschrift eines Kapitels, das einfach kein Ende nehmen will",
			"Donaudampfschifffahrtsgesellschaftskapitänsmützenabzeichen"]:
		var layout: Dictionary = LeftPage.title_layout(title)
		ok(layout["lines"].size() <= 2, title + ": höchstens zwei Zeilen")
		eq(" ".join(PackedStringArray(layout["lines"])), title, "Titel vollständig")
		ok(layout["size"].x <= LeftPage.TITLE_WIDTH and layout["size"].y <= LeftPage.TITLE_HEIGHT, title + ": passt")
