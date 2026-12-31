extends RefCounted
## Plays a stream of timestamped samples back smoothly, a fixed moment behind live.
var buf: Array = [] # [time, data]
var clock := -1.0
var delay := 0.12

func _init(d := 0.12) -> void: delay = d

func push(t: float, data: Variant) -> void:
	if not buf.is_empty() and t <= buf[-1][0]: return
	buf.append([t, data])
	if buf.size() > 40: buf.pop_front()

func clear() -> void:
	buf.clear()
	clock = -1.0

## Returns [older, newer, blend] or [].
func sample(dt: float) -> Array:
	if buf.is_empty(): return []
	var want: float = buf[-1][0] - delay
	if clock < 0.0 or absf(want - clock) > 0.6: clock = want
	else: clock += dt * (1.0 + clampf((want - clock) * 0.8, -0.12, 0.12))
	while buf.size() > 2 and buf[1][0] <= clock: buf.pop_front()
	if buf.size() == 1: return [buf[0][1], buf[0][1], 0.0]
	return [buf[0][1], buf[1][1], clampf((clock - buf[0][0]) / (buf[1][0] - buf[0][0]), 0.0, 1.0)]
