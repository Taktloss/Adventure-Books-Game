class_name FlickerLight
extends OmniLight3D
## Kerzen- oder Feuerlicht mit unregelmaessigem Flackern.

var base_energy := 1.0
var amount := 0.16
var speed := 1.0
var unrest := 0.0 ## 1 = flackert, als ginge jemand vorbei
var draught := 0.0 ## 0 bis 1, Zugluft vom Wetter
var damp := 1.0
var voice := 0 ## eigener Startwert, sonst flackern alle im Gleichtakt
var partner: Light3D ## flackert im selben Takt mit, etwa die leuchtende Kaminoeffnung zum Feuer
var partner_share := 1.0 ## Staerke des Partners je Einheit eigener Staerke
var _t := 0.0
var _home := Vector3.ZERO
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.seed = voice * 71 + 5
	_noise.frequency = 0.9
	_t = float(voice) * 13.7
	_home = position


func _process(delta: float) -> void:
	_t += delta * speed * (1.0 + 0.7 * unrest + 0.4 * draught)
	var slow := _noise.get_noise_1d(_t * 1.3)
	var fast := _noise.get_noise_1d(_t * 6.0 + 100.0)
	light_energy = base_energy * damp * (1.0 + amount * (1.0 + 1.6 * unrest + 1.0 * draught) * (slow * 1.2 + fast * 0.6))
	if unrest > 0.0: # ab und zu duckt sich die Flamme
		light_energy *= 1.0 - 0.55 * unrest * smoothstep(0.30, 0.55, _noise.get_noise_1d(_t * 0.35 + 900.0))
	if partner:
		partner.light_energy = light_energy * partner_share
		partner.light_color = light_color
	if shadow_enabled:
		return # ruhende Lichter: Schattenkarte bleibt im Zwischenspeicher
	position = _home + Vector3(_noise.get_noise_1d(_t * 2.0 + 40.0), fast * 0.5, _noise.get_noise_1d(_t * 2.0 + 80.0)) * 0.012
