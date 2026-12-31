extends Node
## Sfx.play("bonk") anywhere. Pass a position to hear it from a place in the world.
var _cache := {}
var _music := AudioStreamPlayer.new()
var _crowd := AudioStreamPlayer.new()

func _ready() -> void:
	add_child(_music); add_child(_crowd)

func _get_stream(n: String) -> AudioStream:
	if not _cache.has(n): _cache[n] = load("res://audio/%s.wav" % n)
	return _cache[n]

func play(n: String, vol := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = _get_stream(n); p.volume_db = vol; p.pitch_scale = pitch
	add_child(p); p.finished.connect(p.queue_free); p.play()

func play_at(n: String, parent: Node3D, at: Vector3, vol := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = _get_stream(n); p.volume_db = vol; p.pitch_scale = pitch; p.unit_size = 7.0; p.max_distance = 40.0
	parent.add_child(p); p.position = at; p.finished.connect(p.queue_free); p.play()

func _loop(pl: AudioStreamPlayer, n: String, vol: float) -> void:
	var s: AudioStreamWAV = _get_stream(n)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	pl.stream = s; pl.volume_db = vol; pl.play()

func music(on: bool) -> void:
	if on: _loop(_music, "music", -15.0)
	else: _music.stop()
func crowd(on: bool) -> void:
	if on: _loop(_crowd, "crowd", -17.0)
	else: _crowd.stop()
