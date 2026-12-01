extends Node
class_name Sfx

## Plays the generated WAVs. Pitch is randomised a few percent per shot so a
## repeated swing never sounds like a machine gun.

const NAMES := ["swing", "hit", "death", "hurt", "shrine", "quest", "arrow"]
const VOICES := 10

var streams := {}
var missing: Array = []
var players: Array = []
var _next := 0
var played := 0

func _ready() -> void:
	for n in NAMES:
		var path := "res://assets/audio/%s.wav" % n
		if ResourceLoader.exists(path):
			var s = load(path)
			if s != null:
				streams[n] = s
			else:
				missing.append(n)
		else:
			missing.append(n)
	for i in range(VOICES):
		var p := AudioStreamPlayer.new()
		p.volume_db = -7.0
		add_child(p)
		players.append(p)

func has_sound(n: String) -> bool:
	return streams.has(n)

func play(n: String, pitch_variance: float = 0.07) -> bool:
	if not streams.has(n) or players.is_empty():
		return false
	var p: AudioStreamPlayer = players[_next % players.size()]
	_next += 1
	p.stream = streams[n]
	p.pitch_scale = 1.0 + randf_range(-pitch_variance, pitch_variance)
	p.play()
	played += 1
	return true
