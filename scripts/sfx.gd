extends Node
## Autoload "Sfx": tiny pooled sound player.

const NAMES := ["punch", "zap", "orb", "boom_small", "boom_big", "slam", "dash", "field", "hit", "click", "beep", "go", "spawn", "fanfare", "pickup", "fall"]
const VOLUME := {"zap": -9.0, "hit": -6.0, "click": -8.0, "field": -6.0, "orb": -5.0}

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	for n in NAMES:
		_streams[n] = load("res://assets/sfx/%s.wav" % n)
	for i in 16:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


func play(n: String, pitch_jitter: float = 0.06, vol_db: float = 0.0) -> void:
	if not _streams.has(n):
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _streams[n]
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.volume_db = VOLUME.get(n, 0.0) + vol_db
	p.play()
