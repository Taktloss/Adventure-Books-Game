class_name GameSettings
extends RefCounted
## Alle Einstellungen: Beschreibung (SPECS), Werte und Datei (<Basis>/einstellungen.cfg).
## In der Datei steht nur, was jemand wirklich verstellt hat; alles andere folgt der Vorgabe.
## Neue Einstellung: hier eintragen, dann in Main._apply() wirken lassen. Das Menü baut sich selbst.

## Meldet jede Änderung, auch die einzelnen einer Grafikstufe.
signal changed(key: String)
signal save_failed

const FILE: String = "einstellungen.cfg"
## Reiter in dieser Reihenfolge: Abschnitt -> Beschriftung.
const SECTIONS: Dictionary = {"spiel": "Gameplay", "zugang": "Barrierefrei", "anzeige": "Anzeige", "grafik": "Grafik", "ton": "Audio"}
const ON_OFF: Array = [[true, "An"], [false, "Aus"]]
const PRESET: String = "grafik/stufe"
const CUSTOM: String = "eigene"

## options = Auswahl aus [Wert, Beschriftung]; sonst Regler mit min, max, step.
const SPECS: Dictionary = {
	"spiel/tempo": {"label": "Tempo der Animationen", "default": 1.0, "options": [[0.7, "Gemütlich"], [1.0, "Normal"], [1.6, "Flott"]],
		"hint": "Wie schnell Bücher aufschlagen, Seiten blättern und der Würfel rollt."},
	"spiel/lebendige_schrift": {"label": "Lebendige Schrift", "default": true, "options": ON_OFF,
		"hint": "Manche Sätze verwandeln sich, während du liest."},
	"spiel/gedaechtnis": {"label": "Bücher erinnern sich", "default": true, "options": ON_OFF,
		"hint": "Bücher spielen auf frühere Durchgänge an. Gilt ab dem nächsten neuen Abenteuer."},
	"spiel/kamera": {"label": "Kamera atmet", "default": true, "options": ON_OFF,
		"hint": "Sanfte Bewegung am Tavernentisch. Aus, wenn dir davon flau wird."},
	"spiel/wetter": {"label": "Wetter vor dem Fenster", "default": "wechselnd",
		"options": [["wechselnd", "Wechselnd"], ["klar", "Klar"], ["wolken", "Wolken"], ["regen", "Regen"], ["gewitter", "Gewitter"], ["schnee", "Schnee"]],
		"hint": "Wechselnd: Alle paar Minuten zieht etwas anderes auf."},
	"spiel/zugluft": {"label": "Wetter wirkt im Raum", "default": true, "options": ON_OFF,
		"hint": "Bei Sturm flackern die Flammen, die Laterne schaukelt, der Nebel zieht schneller, Regen macht nass."},
	"spiel/alle_buecher": {"label": "Alle Bücher öffnen", "default": false, "options": ON_OFF,
		"hint": "Öffnet versiegelte Bücher sofort, ohne vorher ein anderes zu beenden."},
	"spiel/updates": {"label": "Nach Updates suchen", "default": true, "options": ON_OFF,
		"hint": "Fragt beim Start bei GitHub nach einer neuen Fassung. Geladen wird nur, wenn du zustimmst."},
	"zugang/lesefenster": {"label": "Lesefenster", "default": false, "options": ON_OFF,
		"hint": "Zeigt jede Seite groß über dem Buch. Beim Lesen schaltet auch die Taste L um."},
	"zugang/groesse": {"label": "Schriftgröße", "default": 36, "options": [[28, "Normal"], [36, "Groß"], [46, "Sehr groß"], [60, "Riesig"]],
		"hint": "Gilt im Lesefenster."},
	"zugang/schrift": {"label": "Schriftart", "default": "buch", "options": [["buch", "Buchschrift"], ["klar", "Klar und gerade"]],
		"hint": "Gerade Buchstaben mit mehr Abstand lesen sich oft leichter. Gilt im Lesefenster."},
	"zugang/farben": {"label": "Farben", "default": "pergament",
		"options": [["pergament", "Pergament"], ["weiss", "Schwarz auf Weiß"], ["schwarz", "Weiß auf Schwarz"], ["gelb", "Gelb auf Schwarz"]],
		"hint": "Gilt im Lesefenster."},
	"zugang/tinte": {"label": "Kräftige Tinte", "default": false, "options": ON_OFF,
		"hint": "Dunklere Schrift auf den Buchseiten."},
	"zugang/vorlesen": {"label": "Vorlesen", "default": false, "options": ON_OFF,
		"hint": "Liest Seiten, Menüs und Bücher vor. Die Taste V liest beim Spielen jederzeit vor oder hält an."},
	"zugang/stimme": {"label": "Stimme", "default": "erzaehlerin",
		"options": [["erzaehlerin", "Erzählerin"], ["erzaehler", "Erzähler"], ["system", "Betriebssystem"]],
		"hint": "Wer vorliest. Für selbst gebaute Bücher springt die Stimme des Betriebssystems ein."},
	"zugang/tempo": {"label": "Vorlesetempo", "default": 1.0, "options": [[0.75, "Langsam"], [1.0, "Normal"], [1.4, "Schnell"], [1.9, "Sehr schnell"]],
		"hint": "Wie schnell vorgelesen wird."},
	"zugang/blitze": {"label": "Blitze", "default": true, "options": ON_OFF,
		"hint": "Aus: Bei Gewitter donnert es nur, ohne Aufleuchten."},
	"anzeige/fenster": {"label": "Fenstermodus", "default": "fenster",
		"options": [["fenster", "Fenster"], ["vollbild", "Vollbild"], ["exklusiv", "Exklusives Vollbild"]],
		"hint": "F11 wechselt jederzeit zwischen Fenster und Vollbild."},
	"anzeige/groesse": {"label": "Fenstergröße", "default": "1600x900",
		"options": [["1280x720", "1280 × 720"], ["1600x900", "1600 × 900"], ["1920x1080", "1920 × 1080"], ["2560x1440", "2560 × 1440"]],
		"hint": "Gilt nur im Fenster. Im Vollbild zählt die Auflösung des Bildschirms."},
	"anzeige/vsync": {"label": "VSync", "default": "an", "options": [["an", "An"], ["adaptiv", "Adaptiv"], ["aus", "Aus"]],
		"hint": "Verhindert zerrissene Bilder."},
	"anzeige/bildrate": {"label": "Bildrate begrenzen", "default": 0,
		"options": [[0, "Unbegrenzt"], [30, "30 FPS"], [60, "60 FPS"], [120, "120 FPS"], [144, "144 FPS"], [240, "240 FPS"]],
		"hint": "Weniger Bilder schonen Grafikkarte und Lüfter."},
	"anzeige/helligkeit": {"label": "Helligkeit", "default": 1.0, "min": 0.7, "max": 1.4, "step": 0.05,
		"hint": "Hellt die ganze Szene auf oder dunkelt sie ab."},
	"grafik/stufe": {"label": "Grafikstufe", "default": "hoch",
		"options": [["niedrig", "Niedrig"], ["mittel", "Mittel"], ["hoch", "Hoch"], ["ultra", "Ultra"]],
		"hint": "Setzt alle Werte darunter auf einmal."},
	"grafik/skalierung": {"label": "3D-Auflösung", "default": 1.0, "min": 0.5, "max": 1.0, "step": 0.05,
		"hint": "Der stärkste Hebel für mehr Bilder pro Sekunde. Unter 100 % hält FSR das Bild schärfer."},
	"grafik/verfahren": {"label": "FSR", "default": "aus", "options": [["aus", "Aus"], ["fsr1", "FSR 1"], ["fsr2", "FSR 2.2"]],
		"hint": "FSR 1 schärft nur unter 100 % 3D-Auflösung. FSR 2.2 wirkt immer, kann beim Blättern leicht wischen."},
	"grafik/kanten": {"label": "Kantenglättung", "default": 4, "options": [[0, "Aus"], [2, "MSAA 2×"], [4, "MSAA 4×"], [8, "MSAA 8×"], [1, "TAA"]],
		"hint": "Glättet Treppchen. TAA gibt das ruhigste Bild. Mit FSR 2.2 ohne Wirkung."},
	"grafik/schatten": {"label": "Schatten", "default": 1, "options": [[0, "Einfach"], [1, "Weich"], [2, "Sehr weich"]],
		"hint": "Auflösung und Weichheit der Schatten."},
	"grafik/licht": {"label": "Indirektes Licht", "default": true, "options": ON_OFF,
		"hint": "Kerzenlicht prallt von Holz und Wänden ab. Kostet viel Leistung."},
	"grafik/spiegelungen": {"label": "Spiegelungen", "default": true, "options": ON_OFF,
		"hint": "Der Raum spiegelt sich in Lack, Messing und nassem Holz."},
	"grafik/umgebungsschatten": {"label": "Kontaktschatten", "default": true, "options": ON_OFF,
		"hint": "Feine Schatten in Ritzen und unter Gegenständen."},
	"grafik/nebel": {"label": "Dunst im Licht", "default": true, "options": ON_OFF,
		"hint": "Sichtbare Luft um Kerzen und in der Tiefe."},
	"grafik/schwaden": {"label": "Nebel auf dem Tisch", "default": 0.7, "min": 0.0, "max": 1.0, "step": 0.1,
		"hint": "Wie dicht der Nebel zwischen den Büchern zieht. 0 % schaltet ihn aus."},
	"grafik/leuchten": {"label": "Leuchten", "default": true, "options": ON_OFF, "hint": "Schein um Flammen und helles Gold."},
	"grafik/tiefe": {"label": "Tiefenunschärfe", "default": true, "options": ON_OFF, "hint": "Der Hintergrund verschwimmt wie in einem Foto."},
	"ton/lautstaerke": {"label": "Gesamtlautstärke", "default": 0.8, "min": 0.0, "max": 1.0, "step": 0.05, "hint": "Regelt alles gemeinsam."},
	"ton/umgebung": {"label": "Umgebung", "default": 1.0, "min": 0.0, "max": 1.0, "step": 0.05,
		"hint": "Kaminfeuer, Brandung, Herzschlag und Gemurmel."},
	"ton/draussen": {"label": "Draußen", "default": 1.0, "min": 0.0, "max": 1.0, "step": 0.05,
		"hint": "Wind, Regen, Donner und Laute aus der Nacht."},
	"ton/effekte": {"label": "Effekte", "default": 1.0, "min": 0.0, "max": 1.0, "step": 0.05, "hint": "Seiten, Würfel, Siegel und Tinte."},
	"ton/hintergrund": {"label": "Ton im Hintergrund", "default": true, "options": ON_OFF,
		"hint": "Aus: Das Spiel verstummt, sobald ein anderes Fenster vorn ist."},
}

const PRESETS: Dictionary = {
	"niedrig": {"skalierung": 0.7, "verfahren": "fsr1", "kanten": 0, "schatten": 0, "licht": false, "spiegelungen": false, "umgebungsschatten": false,
		"nebel": false, "schwaden": 0.0, "leuchten": true, "tiefe": false},
	"mittel": {"skalierung": 0.85, "verfahren": "fsr1", "kanten": 2, "schatten": 1, "licht": true, "spiegelungen": false, "umgebungsschatten": true,
		"nebel": false, "schwaden": 0.7, "leuchten": true, "tiefe": true},
	"hoch": {"skalierung": 1.0, "verfahren": "aus", "kanten": 4, "schatten": 1, "licht": true, "spiegelungen": true, "umgebungsschatten": true,
		"nebel": true, "schwaden": 0.7, "leuchten": true, "tiefe": true},
	"ultra": {"skalierung": 1.0, "verfahren": "aus", "kanten": 8, "schatten": 2, "licht": true, "spiegelungen": true, "umgebungsschatten": true,
		"nebel": true, "schwaden": 0.7, "leuchten": true, "tiefe": true},
}

var _path: String
var _set: Dictionary = {}


func _init(base_dir: String = "user://") -> void:
	_path = base_dir.path_join(FILE)
	var config: ConfigFile = ConfigFile.new()
	if config.load(_path) != OK:
		return
	for key: String in SPECS:
		if key != PRESET and config.has_section_key(key.get_slice("/", 0), key.get_slice("/", 1)):
			var value: Variant = _checked(key, config.get_value(key.get_slice("/", 0), key.get_slice("/", 1), null))
			if value != null:
				_set[key] = value


## Die Grafikstufe ergibt sich aus den Einzelwerten; passt keine, ist es CUSTOM.
func value(key: String) -> Variant:
	if key == PRESET:
		for preset: String in PRESETS:
			if PRESETS[preset].keys().all(func(part: String) -> bool: return is_same_value(value("grafik/" + part), PRESETS[preset][part])):
				return preset
		return CUSTOM
	return _set.get(key, SPECS[key]["default"])


## Hat jemand das je verstellt?
func is_stored(key: String) -> bool:
	return _set.has(key)


func set_value(key: String, new_value: Variant) -> void:
	var parts: Dictionary = {}
	if key == PRESET:
		for part: String in PRESETS.get(new_value, {}):
			parts["grafik/" + part] = PRESETS[new_value][part]
	else:
		parts[key] = _checked(key, new_value)
	_store(parts)


func reset(section: String) -> void:
	var parts: Dictionary = {}
	for key: String in keys_of(section):
		if key != PRESET:
			parts[key] = SPECS[key]["default"]
	_store(parts)


static func keys_of(section: String) -> Array[String]:
	var out: Array[String] = []
	for key: String in SPECS:
		if key.begins_with(section + "/"):
			out.append(key)
	return out


func value_text(key: String) -> String:
	var current: Variant = value(key)
	if not SPECS[key].has("options"):
		return "%d %%" % roundi(current * 100.0)
	for option: Array in SPECS[key]["options"]:
		if is_same_value(option[0], current):
			return option[1]
	return "Eigene"


## Nächste (1) oder vorige (-1) Möglichkeit; an den Enden geht es vorn bzw. hinten weiter.
func step(key: String, direction: int) -> void:
	var spec: Dictionary = SPECS[key]
	if not spec.has("options"):
		set_value(key, value(key) + spec["step"] * direction)
		return
	var options: Array = spec["options"]
	var at: int = -1
	for index: int in options.size():
		if is_same_value(options[index][0], value(key)):
			at = index
	if at < 0:
		at = 0 if direction < 0 else -1
	set_value(key, options[posmod(at + direction, options.size())][0])


static func is_same_value(a: Variant, b: Variant) -> bool:
	return is_equal_approx(a, b) if a is float and b is float else typeof(a) == typeof(b) and a == b


func _store(parts: Dictionary) -> void:
	var altered: Array[String] = []
	for key: String in parts:
		if parts[key] != null and not is_same_value(value(key), parts[key]):
			_set[key] = parts[key]
			altered.append(key)
	if altered.is_empty():
		return
	for key: String in altered:
		changed.emit(key)
	var config: ConfigFile = ConfigFile.new()
	for key: String in _set:
		config.set_value(key.get_slice("/", 0), key.get_slice("/", 1), _set[key])
	DirAccess.make_dir_recursive_absolute(_path.get_base_dir())
	if config.save(_path) != OK:
		save_failed.emit()


## Passender Wert oder null, wenn die Datei Unsinn enthält.
static func _checked(key: String, raw: Variant) -> Variant:
	var spec: Dictionary = SPECS[key]
	if spec.has("options"):
		for option: Array in spec["options"]:
			if is_same_value(option[0], raw):
				return raw
		return null
	if not (raw is float or raw is int) or not is_finite(raw):
		return null
	# Auf Hundertstel gerundet, damit aus 0,3 nicht 0,30000000000000004 wird.
	return roundf(clampf(snappedf(raw, spec["step"]), spec["min"], spec["max"]) * 100.0) / 100.0
