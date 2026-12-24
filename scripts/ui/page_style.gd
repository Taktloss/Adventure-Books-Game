class_name PageStyle
extends RefCounted
## Einzige Stelle für Schriften, Farben und gemeinsame Maße von Buchseiten und Bedienelementen.
## Schriftwechsel: Dateien hier austauschen, alle Maße richten sich nach der Schrift.
## (Die Initialen sind Bilder und hängen nicht davon ab, siehe assets/initials/generate.py.)

const FONT_DIR: String = "res://assets/fonts/"

## Lesetext und Entscheidungen: etwas gesperrt, weitere Wortabstände.
static var BODY: Font = _font("AlegreyaSans-MediumItalic.ttf", 1, 2)
## Kleine Zusätze.
static var SMALL: Font = _font("AlegreyaSans-Italic.ttf", 1, 1)
## Betonungen und Zahlenwerte.
static var STRONG: Font = _font("AlegreyaSans-BoldItalic.ttf")
## Überschriften und Namen: echte Kapitälchen; auf den Seiten über draw_title() schmaler gestellt.
static var TITLE: Font = _font("AlegreyaSC-Medium.ttf")
static var TITLE_BOLD: Font = _font("AlegreyaSC-Bold.ttf")

## Handschrift der Randnotizen (dünn, daher groß gesetzt).
static var HAND: Font = _font("LaBelleAurore.ttf")

const HAND_SIZE: int = 60
const TITLE_STRETCH: float = 0.9
const SIZE: Vector2i = Vector2i(1024, 1448)
const TOP: float = 104.0
const BOTTOM: float = 1330.0
const OUTER: float = 92.0
const SPINE: float = 116.0
const WIDTH: float = 1024.0 - OUTER - SPINE

const INK: Color = Color(0.2, 0.12, 0.065)
const RUBRIC: Color = Color(0.48, 0.1, 0.06)
const GREEN: Color = Color(0.16, 0.32, 0.13)
## Gesperrte Entscheidungen: blasser als INK, aber bequem lesbar.
const LOCKED: Color = Color(0.2, 0.12, 0.065, 0.74)
const FADED: Color = Color(0.2, 0.12, 0.065, 0.55)


static func paragraph(text: String, font: Font, size: int, width: float,
		alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> TextParagraph:
	var out: TextParagraph = TextParagraph.new()
	out.width = width
	out.alignment = alignment
	out.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	out.add_string(text, font, size, "de")
	return out


static func draw_page_number(canvas: CanvasItem, number: int, center_x: float) -> void:
	var line: TextLine = TextLine.new()
	line.add_string("–  %d  –" % number, STRONG, 34, "de")
	line.draw(canvas.get_canvas_item(), Vector2(center_x - line.get_size().x / 2.0, 1364), INK)


static func title_size(text: String, font: Font, size: int) -> Vector2:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size) * Vector2(TITLE_STRETCH, 1)


## Schmal gestellte Überschrift. Gestaucht wird die Zeichenfläche und nicht die Schrift,
## weil Godot bei FontVariation die Buchstabenabstände nicht mitstaucht. anchor: 0 links, 0.5 mittig.
static func draw_title(canvas: CanvasItem, text: String, font: Font, size: int, at: Vector2, color: Color, anchor: float) -> void:
	var line: TextLine = TextLine.new()
	line.add_string(text, font, size, "de")
	canvas.draw_set_transform(at - Vector2(title_size(text, font, size).x * anchor, 0), 0.0, Vector2(TITLE_STRETCH, 1))
	line.draw(canvas.get_canvas_item(), Vector2.ZERO, color)
	canvas.draw_set_transform(Vector2.ZERO)


## Höhe der Großbuchstaben.
static func cap_height(font: Font, size: int) -> float:
	var server: TextServer = TextServerManager.get_primary_interface()
	var base: RID = font.get_rids()[0]
	var key: Vector2i = Vector2i(size, 0)
	var glyph: int = server.font_get_glyph_index(base, size, "H".unicode_at(0), 0)
	server.font_render_glyph(base, key, glyph)
	return -server.font_get_glyph_offset(base, key, glyph).y


## Versalziffern statt Mediävalziffern, damit Werte und Seitenzahlen gut lesbar sind.
static func _font(file: String, letter_spacing: int = 0, word_spacing: int = 0) -> Font:
	var out: FontVariation = FontVariation.new()
	out.base_font = load(FONT_DIR + file) as FontFile
	out.spacing_glyph = letter_spacing
	out.spacing_space = word_spacing
	out.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("lnum"): 1}
	return out
