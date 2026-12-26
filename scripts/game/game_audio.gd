class_name GameAudio
extends Node
## Spielt die Töne aus assets/audio. Fehlende Dateien bleiben einfach stumm.
## Grundklang ist das Kaminfeuer; Bücher mit eigener Stimmung blenden stattdessen ihre Schleifen ein.

const DIR: String = "res://assets/audio"
const SOUNDS: Array[String] = ["page_turn", "book_open", "book_close", "dice_roll", "seal", "click", "ink", "whisper",
	"comic_crash", "comic_clang", "comic_screech", "comic_boom", "comic_splash", "comic_thunder"]
const AMBIENCE: String = "fire_loop"
## Je Stimmung: Schleife -> (Lautstärke bei klarem Kopf, bei Verstand 0), linear.
const MOODS: Dictionary = {
	"": {"fire_loop": Vector2(0.28, 0.28)},
	"deep": {"surf_loop": Vector2(0.2, 0.17), "drip_loop": Vector2(0.09, 0.12), "breath_loop": Vector2(0.07, 0.4)},
	"flesh": {"heart_loop": Vector2(0.09, 0.4), "murmur_loop": Vector2(0.03, 0.24)},
	# Schauplätze der Comicseiten
	"storm": {"rain_loop": Vector2(0.30, 0.30)},
	"hall": {"fire_loop": Vector2(0.12, 0.12), "murmur_loop": Vector2(0.09, 0.09), "rain_loop": Vector2(0.05, 0.05)},
	"crypt": {"drip_loop": Vector2(0.14, 0.14), "murmur_loop": Vector2(0.06, 0.06), "surf_loop": Vector2(0.05, 0.05)},
	"sea": {"surf_loop": Vector2(0.24, 0.24), "drip_loop": Vector2(0.09, 0.09), "breath_loop": Vector2(0.10, 0.10)},
}

## Schauplatz einer Seite (Feld sound): Schleife -> Lautstärke. In Büchern ohne Stimmung ersetzt er den Kamin,
## sonst klingt er zusätzlich. "still" lässt den Kamin verstummen.
const PLACES: Dictionary = {
	"kamin": {"fire_loop": 0.28},
	"taverne": {"fire_loop": 0.24, "murmur_loop": 0.09},
	"nacht": {"night_loop": 0.22, "wind_loop": 0.08},
	"wald": {"wind_loop": 0.16, "night_loop": 0.09, "drip_loop": 0.05},
	"wind": {"wind_loop": 0.30},
	"dorf": {"wind_loop": 0.15, "murmur_loop": 0.04},
	"regen": {"rain_loop": 0.26},
	"sturm": {"rain_loop": 0.24, "wind_loop": 0.26},
	"fluss": {"stream_loop": 0.22, "wind_loop": 0.08},
	"flut": {"stream_loop": 0.36, "drip_loop": 0.08},
	"meer": {"surf_loop": 0.26, "wind_loop": 0.08},
	"hoehle": {"drip_loop": 0.14, "wind_loop": 0.05},
	"gruft": {"drip_loop": 0.08, "wind_loop": 0.06, "murmur_loop": 0.05},
	"gesang": {"chant_loop": 0.16, "wind_loop": 0.05},
	"sterne": {"chime_loop": 0.20, "wind_loop": 0.06},
	"still": {"wind_loop": 0.03},
}

## Laute aus der Nacht, gedämpft vom Fenster links; die Schleifen dazu steuert das Wetter.
const OUTSIDE: Array[String] = ["owl", "wolf", "bell", "hoofs", "gust", "thunder_far", "thunder_near"]
const OUTSIDE_LOOPS: Array[String] = ["rain_loop", "wind_loop", "night_loop"]
const OUTSIDE_BUS: String = "Draussen"
## So viel dringt durch, wenn eine Buchseite ihren eigenen Schauplatz hat.
const OUTSIDE_WHILE_AWAY: float = 0.25

const AMBIENCE_BUS: String = "Umgebung"
const EFFECTS_BUS: String = "Effekte"

var fade_seconds: float = 2.5

var _outside: Dictionary = {}  ## Schleife -> Spieler
var _outside_goal: Dictionary = {}
var _players: Dictionary = {}
var _loops: Dictionary = {}
var _tweens: Dictionary = {}
var _mood: String = ""
var _place: String = ""
var _dread: float = 0.0


func _ready() -> void:
	for bus: String in [AMBIENCE_BUS, EFFECTS_BUS]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	_build_outside()
	for sound: String in SOUNDS:
		var stream: AudioStream = _load(sound)
		if stream != null:
			_players[sound] = _add_player(stream, EFFECTS_BUS)
	for scene: Dictionary in MOODS.values() + PLACES.values():
		for sound: String in scene:
			if _loops.has(sound):
				continue
			var loop: AudioStreamWAV = _load(sound) as AudioStreamWAV
			if loop != null:
				_looped(loop)
				_loops[sound] = _add_player(loop, AMBIENCE_BUS)
				_loops[sound].volume_linear = 0.0


func play(sound: String) -> bool:
	if not _players.has(sound):
		return false
	var player: AudioStreamPlayer = _players[sound]
	player.pitch_scale = randf_range(0.94, 1.06)
	if sound in OUTSIDE:
		player.volume_linear = _nearness()
	player.play()
	return true


## Eigene Spur für draußen: dumpf und von links, wo das Fenster ist.
func _build_outside() -> void:
	if AudioServer.get_bus_index(OUTSIDE_BUS) < 0:
		var index: int = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index, OUTSIDE_BUS)
		AudioServer.set_bus_send(index, AMBIENCE_BUS)
		var wall: AudioEffectLowPassFilter = AudioEffectLowPassFilter.new()
		wall.cutoff_hz = 2600.0
		wall.resonance = 0.3
		AudioServer.add_bus_effect(index, wall)
		var side: AudioEffectPanner = AudioEffectPanner.new()
		side.pan = -0.35
		AudioServer.add_bus_effect(index, side)
	for sound: String in OUTSIDE:
		var stream: AudioStream = _load(sound)
		if stream != null:
			_players[sound] = _add_player(stream, OUTSIDE_BUS)
	for sound: String in OUTSIDE_LOOPS:
		var loop: AudioStreamWAV = _load(sound) as AudioStreamWAV
		if loop != null:
			_looped(loop)
			_outside[sound] = _add_player(loop, OUTSIDE_BUS)
			_outside[sound].volume_linear = 0.0


## Schleife -> Lautstärke; was fehlt, verstummt.
func set_outside(levels: Dictionary) -> void:
	_outside_goal = levels


func _nearness() -> float:
	return 1.0 if _mood == "" and _place == "" else OUTSIDE_WHILE_AWAY


func _process(delta: float) -> void:
	for sound: String in _outside:
		var player: AudioStreamPlayer = _outside[sound]
		var goal: float = _outside_goal.get(sound, 0.0) * _nearness()
		var volume: float = move_toward(player.volume_linear, goal, delta * 0.12)
		if volume > 0.001 and not player.playing:
			player.play()
		elif volume <= 0.001 and player.playing:
			player.stop()
		player.volume_linear = volume


static func _looped(loop: AudioStreamWAV) -> void:
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)


func start_ambience() -> bool:
	if not _loops.has(AMBIENCE):
		return false
	_loops[AMBIENCE].volume_linear = MOODS[""][AMBIENCE].x
	_loops[AMBIENCE].play()
	return true


func ambience_loops() -> bool:
	return _loops.has(AMBIENCE) and (_loops[AMBIENCE].stream as AudioStreamWAV).loop_end > 0


## Blendet weich zu den Schleifen einer Stimmung und eines Schauplatzes; "" und unbekannte Namen sind das Kaminfeuer.
func set_mood(mood: String, place: String = "") -> void:
	_mood = mood if MOODS.has(mood) else ""
	_place = place if PLACES.has(place) else ""
	_blend()


## 0 = klarer Kopf, 1 = kein Verstand mehr.
func set_dread(dread: float) -> void:
	_dread = clampf(dread, 0.0, 1.0)
	if _mood != "":
		_blend()


func playing_loops() -> Array[String]:
	var out: Array[String] = []
	for sound: String in _loops:
		if _loops[sound].playing:
			out.append(sound)
	return out


func loop_volume(sound: String) -> float:
	return _loops[sound].volume_linear


func _wanted(sound: String) -> float:
	var out: float = PLACES[_place].get(sound, 0.0) if _place != "" else 0.0
	if MOODS[_mood].has(sound) and (_mood != "" or _place == ""):
		out = maxf(out, lerpf(MOODS[_mood][sound].x, MOODS[_mood][sound].y, _dread))
	return out


func _blend() -> void:
	for sound: String in _loops:
		var player: AudioStreamPlayer = _loops[sound]
		var target: float = _wanted(sound)
		if _tweens.has(sound):
			_tweens[sound].kill()
			_tweens.erase(sound)
		if target > 0.0 and not player.playing:
			player.play()
		elif not player.playing:
			continue
		var tween: Tween = create_tween()
		_tweens[sound] = tween
		tween.tween_property(player, "volume_linear", target, fade_seconds)
		if target == 0.0:
			tween.tween_callback(player.stop)


## bus: "Master" für alles, AMBIENCE_BUS oder EFFECTS_BUS; volume 0 bis 1.
func set_volume(volume: float, bus: String = "Master") -> void:
	var index: int = AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index, volume <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.001)))


func _exit_tree() -> void:
	stop_all()


func stop_all() -> void:
	for sound: String in _tweens:
		_tweens[sound].kill()
	_tweens.clear()
	_outside_goal = {}
	for child: Node in get_children():
		(child as AudioStreamPlayer).stop()


func _load(sound: String) -> AudioStream:
	var path: String = "%s/%s.wav" % [DIR, sound]
	return load(path) as AudioStream if ResourceLoader.exists(path) else null


func _add_player(stream: AudioStream, bus: String) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	player.max_polyphony = 4
	add_child(player)
	return player
