extends Node
class_name Music

## Three generated loops — explore, combat, shrine — crossfaded, never cut
## mid-bar. Mode choice is a pure function so it can be asserted headlessly.

const TRACKS := ["explore", "combat", "shrine"]
const FADE := 1.4

var streams := {}
var players: Array = []
var mode := ""
var missing: Array = []
var _next := 0

func _ready() -> void:
	for t in TRACKS:
		var path := "res://assets/music/%s.wav" % t
		if not ResourceLoader.exists(path):
			missing.append(t)
			continue
		var s = load(path)
		if s is AudioStreamWAV:
			# loop the whole file, so the track never stops at the end
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(s.get_length() * s.mix_rate)
		streams[t] = s
	for i in range(2):
		var p := AudioStreamPlayer.new()
		p.volume_db = -60.0
		p.autoplay = false
		add_child(p)
		players.append(p)

static func decide_mode(enemies_engaged: int, shrine_active: bool) -> String:
	if shrine_active:
		return "shrine"
	if enemies_engaged > 0:
		return "combat"
	return "explore"

func set_mode(m: String, force: bool = false) -> void:
	if (m == mode and not force) or players.is_empty():
		return
	if not streams.has(m):
		return
	mode = m
	var incoming: AudioStreamPlayer = players[_next % players.size()]
	_next += 1
	var outgoing: AudioStreamPlayer = players[(_next - 2 + players.size() * 2) % players.size()]
	if outgoing == incoming:
		outgoing = null

	incoming.stream = streams[m]
	incoming.volume_db = -60.0
	incoming.play()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(incoming, "volume_db", -12.0, FADE)
	if outgoing != null and outgoing.playing:
		tw.tween_property(outgoing, "volume_db", -60.0, FADE)
		tw.chain().tween_callback(func(): outgoing.stop())

func playing_mode() -> String:
	return mode
