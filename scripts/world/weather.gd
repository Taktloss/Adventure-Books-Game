class_name Weather
extends Node
## Wetter vor dem Fenster. Es wechselt langsam; TavernSet zeigt es, GameAudio lässt es hören.

signal heard(sound: String)              ## einzelner Laut von draußen
signal shifted(levels: Dictionary)       ## Schleife -> Lautstärke

const CHANGING: String = "wechselnd"
## Endwerte je Wetter, alle 0 bis 1.
const KINDS: Dictionary = {
	"klar": {"cloud": 0.10, "rain": 0.0, "snow": 0.0, "wind": 0.15, "storm": 0.0},
	"wolken": {"cloud": 0.70, "rain": 0.0, "snow": 0.0, "wind": 0.45, "storm": 0.0},
	"regen": {"cloud": 0.90, "rain": 0.65, "snow": 0.0, "wind": 0.40, "storm": 0.0},
	"gewitter": {"cloud": 1.0, "rain": 1.0, "snow": 0.0, "wind": 0.95, "storm": 1.0},
	"schnee": {"cloud": 0.55, "rain": 0.0, "snow": 1.0, "wind": 0.25, "storm": 0.0},
}
const NEXT: Dictionary = {
	"klar": ["wolken", "wolken", "schnee"],
	"wolken": ["regen", "regen", "klar", "schnee"],
	"regen": ["gewitter", "gewitter", "wolken"],
	"gewitter": ["regen", "wolken"],
	"schnee": ["klar", "wolken"],
}
const CALLS: Dictionary = {
	"klar": ["owl", "wolf", "bell", "hoofs"],
	"wolken": ["bell", "gust", "hoofs", "wolf"],
	"regen": ["gust", "hoofs", "bell"],
	"gewitter": ["gust"],
	"schnee": ["bell", "wolf", "owl"],
}
const BLEND_SECONDS: float = 16.0

var kind: String = "klar"
var now: Dictionary = KINDS["klar"].duplicate()
var settled: float = 0.0        ## Schnee, der auf den Sprossen liegen bleibt
var wet: float = 0.0            ## Nässe, die nach und nach hereindringt
var draught: float = 0.0        ## Zugluft im Raum, in Böen
var flash: float = 0.0          ## 0 bis 1, Helligkeit des Blitzes
var bolt: float = 0.5           ## wo er im Fenster steht
var lightning: bool = true      ## aus: es donnert nur

var _fixed: bool = false
var _hold: float = 50.0
var _call_in: float = 14.0
var _strike_in: float = 5.0
var _since_strike: float = 99.0
var _thunder_in: float = -1.0
var _thunder: String = ""
var _tell_in: float = 0.0
var _since_gust: float = 99.0
var _clock: float = 0.0
var _gusts: FastNoiseLite = FastNoiseLite.new()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_gusts.frequency = 0.22


## Festes Wetter oder CHANGING.
func choose(wanted: String) -> void:
	_fixed = KINDS.has(wanted)
	if _fixed:
		kind = wanted
	_hold = _rng.randf_range(40.0, 80.0)


func _process(delta: float) -> void:
	if not _fixed:
		_hold -= delta
		if _hold <= 0.0:
			_hold = _rng.randf_range(75.0, 150.0)
			kind = _pick(NEXT[kind])
	for part: String in now:
		now[part] = move_toward(now[part], KINDS[kind][part], delta / BLEND_SECONDS)
	settled = move_toward(settled, now["snow"], delta / (45.0 if now["snow"] > settled else 90.0))
	wet = move_toward(wet, now["rain"], delta / (40.0 if now["rain"] > wet else 120.0))
	_clock += delta
	_since_gust += delta
	var swell: float = 0.35 + 0.65 * smoothstep(-0.45, 0.45, _gusts.get_noise_1d(_clock))
	draught = clampf(now["wind"] * now["wind"] * swell + 0.45 * exp(-pow((_since_gust - 1.9) / 1.1, 2.0)), 0.0, 1.0)
	_storm(delta)
	_call_in -= delta
	if _call_in <= 0.0:
		_call_in = _rng.randf_range(22.0, 50.0)
		var call: String = _pick(CALLS[kind])
		if call == "gust": # im Ton kommt die Böe nach knapp zwei Sekunden
			_since_gust = 0.0
		heard.emit(call)
	_tell_in -= delta
	if _tell_in <= 0.0:
		_tell_in = 0.5
		shifted.emit(levels())


func levels() -> Dictionary:
	return {
		"rain_loop": 0.55 * now["rain"],
		"wind_loop": 0.42 * now["wind"],
		"night_loop": 0.26 * clampf(1.0 - 1.3 * now["cloud"] - now["snow"], 0.0, 1.0),
	}


func _storm(delta: float) -> void:
	_since_strike += delta
	# Zweimal kurz hintereinander und dann aus: nie mehr als zwei Blitze je Sekunde
	flash = (exp(-_since_strike * 9.0) + 0.7 * exp(-maxf(_since_strike - 0.42, 0.0) * 6.0) * float(_since_strike > 0.42)) if lightning else 0.0
	if _thunder_in > 0.0:
		_thunder_in -= delta
		if _thunder_in <= 0.0:
			heard.emit(_thunder)
	if now["storm"] < 0.5:
		return
	_strike_in -= delta
	if _strike_in <= 0.0:
		_strike_in = _rng.randf_range(9.0, 24.0)
		_since_strike = 0.0
		bolt = _rng.randf_range(0.2, 0.85)
		_thunder_in = _rng.randf_range(0.5, 3.6)
		_thunder = "thunder_near" if _thunder_in < 1.5 else "thunder_far"


func _pick(from: Array) -> String:
	return from[_rng.randi_range(0, from.size() - 1)]
