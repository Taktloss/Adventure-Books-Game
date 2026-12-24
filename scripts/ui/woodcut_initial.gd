class_name WoodcutInitial
extends TextureRect
## Initiale als Holzschnitt aus assets/initials (vorab erzeugt mit generate.py).
## Unterordner mit dem Namen eines Emblems (deep, flesh) enthalten die Fassung für diese Bücher.

const DIR: String = "res://assets/initials"
const FILES: Dictionary = {"Ä": "Ae", "Ö": "Oe", "Ü": "Ue"}


func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


static func path_for(letter: String, style: String = "") -> String:
	var upper: String = letter.to_upper()
	var file: String = "%s.png" % FILES.get(upper, upper)
	var themed: String = "%s/%s/%s" % [DIR, style, file]
	return themed if not style.is_empty() and ResourceLoader.exists(themed) else "%s/%s" % [DIR, file]


static func exists_for(letter: String) -> bool:
	return letter.length() == 1 and letter.is_valid_filename() and ResourceLoader.exists(path_for(letter))


func setup(letter: String, box: float, style: String = "") -> void:
	texture = load(path_for(letter, style)) as Texture2D
	size = Vector2(box, box)
