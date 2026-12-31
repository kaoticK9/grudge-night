extends RefCounted
## King Thief rules, host only. Players move themselves; the host owns the crown, shoves, items,
## score and the changing arena. Same shape as Hitlist's sim: everything goes out through `out`.
signal out(seat: int, type: String, data: Variant, reliable: bool)
const Arena = preload("res://games/king/arena.gd")
const Playback = preload("res://core/playback.gd")
const TWISTS := {
	"ice": ["Ice Age", "The floor is frozen. Good luck stopping."],
	"moon": ["Moon Jump", "Gravity took the day off."],
	"bars": ["The Sweeper", "Jump the bar, or be on top of something."],
	"crumble": ["Crumble", "Red tiles are about to leave."],
	"cannon": ["Cannons", "Somebody out there doesn't like you."],
	"wind": ["Gale Force", "Hold on to your hats. And the crown."],
}
enum { GLOVE, BOMB, SWAP }
const REACH := 2.7
var arena := Arena.new()
var players: Array = []
var phase := "wait"
var left := 0.0
var length := 90.0
var round_i := -1
var rounds := 3
var now := 0.0
var holder := -1
var crown := Vector3.ZERO
var crown_v := Vector3.ZERO
var crown_free := 0.0   # nobody can grab it yet
var safe := 0.0         # the new holder can't be hit yet
var twist := ""
var twist_age := 0.0
var wind := Vector2.ZERO
var wind_from := 0.0
var balls: Array = []   # [from, velocity, age]
var boxes: Array = []   # {id, tile}
var gloves: Array = []  # {id, p, v, by, age}
var bombs: Array = []   # {id, p, v, age}
var tiles := {}         # tile -> seconds; warning while > 8, gone below that
var rng := RandomNumberGenerator.new()
var _order: Array = []
var _bag: Array = []
var _clock := {"snap": 0.0, "hud": 0.0, "twist": 10.0, "box": 4.0, "shot": 0.0}
var _id := 0

func start(roster: Array, opts: Dictionary) -> void:
	rng.randomize()
	if opts.has("seed"): rng.seed = opts.seed
	length = float(opts.get("length", 90)); _order = range(Arena.MAPS.size()); _shuffle(_order)
	for r in roster:
		players.append({"seat": r.seat, "name": r.name, "bot": r.bot, "b": Arena.body(Vector3.ZERO), "yaw": 0.0, "swing": 0.0, "cool": 0.0, "down": 0.0, "seq": 0,
			"play": Playback.new(0.08), "item": -1, "score": 0.0, "time": 0.0, "shoves": 0, "falls": 0, "hit_by": -1, "hit_t": 0.0, "path": [], "think": 0.0, "use_t": 0.0, "zap": 0.0, "wander": 0})
	_next_round()

func P(seat: int) -> Dictionary:
	for p in players:
		if p.seat == seat: return p
	return {}

func _next_round() -> void:
	round_i += 1
	if round_i >= rounds:
		phase = "final"; out.emit(-1, "final", table(), true); return
	arena.load_map(_order[round_i % _order.size()]); arena.build_nav()
	balls.clear(); boxes.clear(); gloves.clear(); bombs.clear(); tiles.clear()
	holder = -1; twist = ""; _clock.twist = 12.0; _clock.box = 5.0
	_crown_home()
	phase = "ready"; left = 5.0
	out.emit(-1, "round", {"i": round_i, "of": rounds, "map": arena.map, "secs": left}, true)
	for k in players.size():
		players[k].item = -1; out.emit(players[k].seat, "item", -1, true)
		_spawn(players[k], k)

func _spots() -> Array:
	var t := arena.solid_tiles().filter(func(q): return arena.base[q] < 0.5 and Vector2(Arena.centre(q).x, Arena.centre(q).z).length() > 9.0 and not tiles.has(q))
	return t if not t.is_empty() else arena.solid_tiles()

func _spawn(p: Dictionary, k := -1) -> void:
	var s := _spots()
	var at: int = s[rng.randi() % s.size()]
	if k >= 0: # one per side at the start
		var want := Vector2.from_angle(k * TAU / players.size() + 0.6) * 13.0; var bd := INF
		for q in s:
			var d := Vector2(Arena.centre(q).x, Arena.centre(q).z).distance_to(want)
			if d < bd: bd = d; at = q
	p.down = 0.0; p.path = []
	_put(p, arena.top(at) + Vector3(0, 0.1 if k >= 0 else 3.0, 0))

func _put(p: Dictionary, at: Vector3) -> void:
	p.b = Arena.body(at); p.seq += 1; p.play.clear(); p.yaw = atan2(at.x, at.z)
	out.emit(p.seat, "put", [at, p.yaw, p.seq], true)

func table() -> Array:
	var t := players.map(func(p): return {"seat": p.seat, "name": p.name, "score": int(p.score), "time": "%ds" % int(p.time), "shoves": p.shoves, "falls": p.falls, "award": ""})
	t.sort_custom(func(a, b): return a.score > b.score)
	for w in [["time", 20.0, "Heavy is the head"], ["falls", 3, "Frequent flyer"], ["shoves", 3, "Professional nuisance"]]:
		var top := {}
		for r in t:
			if r.award == "" and P(r.seat)[w[0]] >= w[1] and (top.is_empty() or P(r.seat)[w[0]] > P(top.seat)[w[0]]): top = r
		if not top.is_empty(): top.award = w[2]
	for r in t:
		if r.award == "": r.award = "Loyal subject"
	return t

# ---------------------------------------------------------------- players
func input(seat: int, type: String, d: Variant) -> void:
	var p := P(seat)
	if p.is_empty() or p.bot: return
	match type:
		"me":
			if d is Array and d.size() == 5 and d[4] == p.seq and p.down <= 0.0: p.play.push(float(d[0]), [d[1], float(d[2]), d[3]])
		"shove": shove(p, float(d) if d is float else p.yaw)
		"ouch": # a bar or cannonball on their screen
			if d is Vector3 and p.zap <= 0.0 and p.down <= 0.0 and twist in ["bars", "cannon"]: p.zap = 0.6; _knock(p, d, -1, false)
		"use": use(p, float(d) if d is float else p.yaw)

func seat_to_bot(seat: int) -> void:
	var p := P(seat)
	if p.is_empty() or p.bot: return
	p.bot = true; p.name += " (bot)"; p.b.v = Vector3.ZERO
	out.emit(-1, "feed", "%s left, so a bot took over." % p.name.trim_suffix(" (bot)"), true)

func _facing(yaw: float) -> Vector3: return Vector3(-sin(yaw), 0, -cos(yaw))

func shove(p: Dictionary, yaw: float) -> void:
	if phase != "play" or p.cool > 0.0 or p.down > 0.0 or holder == p.seat: return
	p.cool = 0.75; p.swing = 0.45; p.yaw = yaw
	out.emit(-1, "swing", p.seat, true)
	var f := _facing(yaw)
	for q in players:
		if q == p or q.down > 0.0: continue
		var d: Vector3 = q.b.p - p.b.p
		if d.length() > REACH or absf(d.y) > 1.7: continue
		var flat := Vector3(d.x, 0, d.z)
		if flat.length() > 0.6 and flat.normalized().dot(f) < 0.35: continue
		_knock(q, f * 10.0 + Vector3(0, 5.5, 0), p.seat)

## seat -1 as `by` means the arena did it.
func _knock(q: Dictionary, v: Vector3, by: int, tell := true) -> void:
	if q.seat == holder and safe > 0.0: return
	if by >= 0: q.hit_by = by; q.hit_t = 4.0
	if q.bot: q.b.v = v; q.b.ground = false; q.b.air = 1.0; q.b.reel = 0.5; q.path = []
	elif tell: out.emit(q.seat, "knock", v, true)
	out.emit(-1, "hit", q.seat, true)
	if q.seat == holder:
		_drop(Vector3(rng.randf_range(-3, 3), 8.5, rng.randf_range(-3, 3)) + v * 0.25)
		if by >= 0:
			var p := P(by); p.shoves += 1; p.score += 25
			out.emit(-1, "robbed", [by, q.seat], true)

func _drop(v: Vector3) -> void:
	var h := P(holder)
	crown = h.b.p + Vector3(0, 2.0, 0); crown_v = v; crown_free = 0.55; holder = -1
	out.emit(-1, "crown", -1, true)

func _crown_home() -> void:
	var mid := (Arena.N * Arena.N) / 2
	crown = Arena.centre(mid) + Vector3(0, arena.base[mid] + 0.7, 0); crown_v = Vector3.ZERO; crown_free = 0.6

func _take(p: Dictionary) -> void:
	holder = p.seat; safe = 0.9; p.path = []
	out.emit(-1, "crown", p.seat, true)

# ---------------------------------------------------------------- items
func use(p: Dictionary, yaw: float) -> void:
	if phase != "play" or p.item < 0 or p.down > 0.0: return
	var it: int = p.item; var f := _facing(yaw)
	if it == SWAP and (holder < 0 or holder == p.seat): return
	p.item = -1; p.yaw = yaw; _id += 1
	out.emit(p.seat, "item", -1, true)
	match it:
		GLOVE: gloves.append({"id": _id, "p": p.b.p + Vector3(0, 0.95, 0) + f * 0.8, "v": f * 21.0, "by": p.seat, "age": 0.0}); out.emit(-1, "glove", [_id, gloves[-1].p, gloves[-1].v], true)
		BOMB: bombs.append({"id": _id, "p": p.b.p + Vector3(0, 1.4, 0), "v": f * 8.5 + Vector3(0, 7.0, 0), "by": p.seat, "age": 0.0}); out.emit(-1, "bomb", [_id, bombs[-1].p, bombs[-1].v], true)
		SWAP:
			var h := P(holder); var a: Vector3 = p.b.p; var b: Vector3 = h.b.p
			_put(p, b); _put(h, a); _take(p)
			out.emit(-1, "swap", [p.seat, h.seat, a, b], true)

func _items(dt: float) -> void:
	_clock.box -= dt
	if _clock.box <= 0.0 and boxes.size() < 3:
		_clock.box = rng.randf_range(5, 9); _id += 1
		var s := arena.solid_tiles().filter(func(t): return not tiles.has(t) and t != 84 and not boxes.any(func(b): return b.tile == t))
		var b := {"id": _id, "tile": s[rng.randi() % s.size()]}
		boxes.append(b); out.emit(-1, "box", [b.id, arena.top(b.tile)], true)
	for b in boxes.duplicate():
		if arena.gone.has(b.tile): boxes.erase(b); out.emit(-1, "gone", b.id, true); continue
		for p in players:
			if p.down <= 0.0 and p.item < 0 and p.b.p.distance_to(arena.top(b.tile)) < 1.3:
				var lead: bool = players.all(func(q): return q.score <= p.score)
				p.item = [GLOVE, GLOVE, BOMB, BOMB, BOMB if lead or players.size() < 2 else SWAP][rng.randi() % 5]; p.use_t = rng.randf_range(0.8, 5.0)
				boxes.erase(b); out.emit(-1, "gone", b.id, true); out.emit(p.seat, "item", p.item, true)
				break
	for g in gloves.duplicate():
		g.age += dt; g.p += g.v * dt
		var hit := false
		for q in players:
			if q.seat != g.by and q.down <= 0.0 and g.p.distance_to(q.b.p + Vector3(0, 0.9, 0)) < 1.2 and not hit:
				hit = true; _knock(q, g.v.normalized() * 15.0 + Vector3(0, 6, 0), g.by)
		if hit or g.age > 0.95 or arena.at(g.p.x, g.p.z) > g.p.y: gloves.erase(g); out.emit(-1, "gone", g.id, true)
	for b in bombs.duplicate():
		b.age += dt; b.v.y -= 20.0 * dt; b.p += b.v * dt
		var h := arena.at(b.p.x, b.p.z) + 0.3
		if b.p.y < h and b.p.y > h - 1.2: b.p.y = h; b.v = Vector3(b.v.x * 0.55, absf(b.v.y) * 0.3, b.v.z * 0.55)
		if b.age > 1.5:
			bombs.erase(b); out.emit(-1, "boom", [b.id, b.p], true)
			for q in players:
				var d: Vector3 = q.b.p - b.p
				if q.down <= 0.0 and d.length() < 4.3:
					var f := Vector3(d.x, 0, d.z).normalized() * 11.0
					_knock(q, Vector3(f.x, 9.0, f.z), b.by if q.seat != b.by else -1)

# ---------------------------------------------------------------- the arena misbehaving
func _arena(dt: float) -> void:
	twist_age += dt
	_clock.twist -= dt
	if _clock.twist <= 0.0:
		if twist == "": begin_twist("")
		else: _end_twist()
	if twist == "crumble": _crumble(dt)
	if twist == "wind": wind = Vector2.from_angle(wind_from + twist_age * 0.25) * (2.6 + sin(twist_age * 1.7) * 1.3)
	if twist == "cannon":
		_clock.shot -= dt
		if _clock.shot <= 0.0 and twist_age < 13.5:
			_clock.shot = 0.95
			var up := players.filter(func(q): return q.down <= 0.0)
			if not up.is_empty():
				var q: Dictionary = up[rng.randi() % up.size()]
				if holder >= 0 and rng.randf() < 0.45 and P(holder).down <= 0.0: q = P(holder)
				var aim: Vector3 = q.b.p + Vector3(q.b.v.x, 0, q.b.v.z) * 0.8 + Vector3(0, 0.9, 0)
				var from := aim + Vector3(cos(rng.randf() * TAU), 0, sin(rng.randf() * TAU)).normalized() * 25.0
				balls.append([from, (aim - from).normalized() * 14.0, 0.0]); out.emit(-1, "ball", [from, balls[-1][1]], true)
	for b in balls: b[2] += dt
	balls = balls.filter(func(b): return b[2] < 4.0)
	for t in tiles.keys():
		tiles[t] -= dt
		if tiles[t] < 8.0 and not arena.gone.has(t): arena.gone[t] = true; arena.build_nav(); out.emit(-1, "tile", [t, 2], true)
		if tiles[t] <= 0.0: tiles.erase(t); arena.gone.erase(t); arena.build_nav(); out.emit(-1, "tile", [t, 0], true)
	for p in players: # bots feel the hazards here; people work it out on their own screens
		if p.bot and p.down <= 0.0 and p.zap <= 0.0:
			var k := Vector3.ZERO
			if twist == "bars" and twist_age > 1.5: k = Arena.bar_hit(p.b.p, twist_age - 1.5)
			for b in balls:
				if k == Vector3.ZERO: k = Arena.ball_hit(p.b.p, b, b[2])
			if k != Vector3.ZERO: p.zap = 0.8; _knock(p, k, -1)

func begin_twist(which: String) -> void:
	if which == "":
		if _bag.is_empty(): _bag = TWISTS.keys(); _shuffle(_bag)
		which = _bag.pop_back()
	twist = which; twist_age = 0.0; _clock.twist = 15.0; _clock.shot = 1.2; _clock.crumb = 0.5
	wind = Vector2.ZERO; wind_from = rng.randf() * TAU
	out.emit(-1, "twist", [which, wind_from], true)

func _end_twist() -> void:
	twist = ""; wind = Vector2.ZERO; _clock.twist = 7.0
	out.emit(-1, "twist", ["", 0.0], true)

func _crumble(dt: float) -> void:
	_clock.crumb -= dt
	if _clock.crumb > 0.0: return
	_clock.crumb = 1.6
	var s := arena.solid_tiles().filter(func(t): return not tiles.has(t) and arena.base[t] < 1.5 and t != 84)
	_shuffle(s)
	if s.size() < 40: return
	for t in s.slice(0, 7): tiles[t] = 9.7; out.emit(-1, "tile", [t, 1], true)

# ---------------------------------------------------------------- tick
func tick(dt: float) -> void:
	now += dt
	if phase in ["wait", "final"]: return
	left -= dt
	if left <= 0.0:
		match phase:
			"ready": phase = "play"; left = length; out.emit(-1, "go", left, true)
			"play": phase = "over"; left = 7.0; twist = ""; wind = Vector2.ZERO; out.emit(-1, "over", {"table": table(), "last": round_i == rounds - 1, "secs": left}, true)
			"over": _next_round(); return
	if phase == "play": _arena(dt); _items(dt)
	for p in players:
		p.cool -= dt; p.swing -= dt; p.zap -= dt; p.hit_t -= dt
		if p.down > 0.0:
			p.down -= dt
			if p.down <= 0.0: _spawn(p)
			continue
		if p.bot:
			if phase == "play": _bot(p, dt)
			else: arena.step(p.b, Vector2.ZERO, false, 1.0, "", Vector2.ZERO, dt)
		else:
			var s: Array = p.play.sample(dt)
			if not s.is_empty():
				var was: Vector3 = p.b.p
				p.b.p = s[0][0].lerp(s[1][0], s[2]) if s[0][0].distance_to(s[1][0]) < 4.0 else s[1][0]
				p.b.v = p.b.v.lerp((p.b.p - was) / dt, 0.4); p.yaw = lerp_angle(s[0][1], s[1][1], s[2])
		if p.b.p.y < -9.0: _fell(p)
	_crown(dt)
	_clock.snap += dt; _clock.hud += dt
	if _clock.snap >= 0.05: _clock.snap = 0.0; _snapshot()
	if _clock.hud >= 0.25:
		_clock.hud = 0.0
		out.emit(-1, "hud", [left, players.map(func(p): return [p.seat, int(p.score)])], false)

func _fell(p: Dictionary) -> void:
	p.down = 1.8; p.falls += 1; p.play.clear()
	if holder == p.seat: holder = -1; out.emit(-1, "crown", -1, true); _crown_home()
	var by: int = p.hit_by if p.hit_t > 0.0 else -1
	if by >= 0 and by != p.seat: P(by).score += 15
	out.emit(-1, "fell", [p.seat, by], true)

func _crown(dt: float) -> void:
	crown_free -= dt; safe -= dt
	if holder >= 0:
		var h := P(holder)
		crown = h.b.p + Vector3(0, 2.3, 0)
		if phase == "play": h.score += 10.0 * dt; h.time += dt
		return
	if crown_v != Vector3.ZERO or arena.at(crown.x, crown.z) == Arena.VOID:
		crown_v.y -= 20.0 * dt; crown += crown_v * dt
		var h := arena.at(crown.x, crown.z) + 0.7
		if crown.y <= h and crown.y > h - 1.6 and crown_v.y <= 0.0:
			crown.y = h
			crown_v = Vector3(crown_v.x * 0.5, -crown_v.y * 0.45, crown_v.z * 0.5)
			if crown_v.length() < 1.6: crown_v = Vector3.ZERO
		if crown.y < -9.0: _crown_home(); out.emit(-1, "crown", -2, true)
	if crown_free > 0.0 or phase != "play": return
	var best := {}; var bd := 1.5
	for p in players:
		var d: float = (p.b.p + Vector3(0, 0.7, 0)).distance_to(crown)
		if p.down <= 0.0 and d < bd: bd = d; best = p
	if not best.is_empty(): _take(best)

func _snapshot() -> void:
	var a := [now, crown]
	for p in players: a.append_array([p.seat, p.b.p, p.yaw, (1 if p.down > 0.0 else 0) | (2 if p.swing > 0.0 else 0) | (4 if p.b.reel > 0.0 else 0)])
	out.emit(-1, "snap", a, false)

# ---------------------------------------------------------------- bots
func _bot(p: Dictionary, dt: float) -> void:
	var b: Dictionary = p.b
	p.think -= dt; p.use_t -= dt
	var mine: bool = holder == p.seat
	if p.think <= 0.0 and b.ground:
		p.think = rng.randf_range(0.25, 0.55)
		var goal := crown
		if mine: # run to wherever is furthest from everyone
			var bd := -INF
			for t in arena.solid_tiles():
				if tiles.has(t) or rng.randf() < 0.6: continue
				var c := arena.top(t); var near := INF
				for q in players:
					if q != p and q.down <= 0.0: near = minf(near, c.distance_to(q.b.p))
				near -= c.distance_to(b.p) * 0.35
				if near > bd: bd = near; goal = c
		elif p.item < 0 and holder >= 0 and not boxes.is_empty() and rng.randf() < 0.3: goal = arena.top(boxes[0].tile)
		p.path = arena.route(b.p, goal)
		if p.path.size() > 1: p.path.pop_front()
	var wish := Vector2.ZERO; var jump := false
	var t := {}
	if holder >= 0 and not mine: t = P(holder)
	else:
		for q in players:
			if q != p and q.down <= 0.0 and q.b.p.distance_to(b.p) < REACH - 0.4: t = q
	if not p.path.is_empty():
		var to := arena.top(p.path[0]); var d := Vector2(to.x - b.p.x, to.z - b.p.z)
		if d.length() < 0.7 and p.path.size() > 1: p.path.pop_front(); to = arena.top(p.path[0]); d = Vector2(to.x - b.p.x, to.z - b.p.z)
		if d.length() > 0.25: wish = d.normalized()
		var gap := arena.at(b.p.x + wish.x * 1.0, b.p.z + wish.y * 1.0) == Arena.VOID
		jump = b.ground and (gap or to.y > b.p.y + 0.5 and d.length() < 2.6)
	if not t.is_empty():
		var d: Vector3 = t.b.p - b.p
		if d.length() < 2.6 and absf(d.y) < 1.5 and not mine:
			wish = Vector2(d.x, d.z).normalized()
			if p.cool <= 0.0 and rng.randf() < dt * 5.0: shove(p, atan2(-d.x, -d.z))
		if p.item >= 0 and p.use_t <= 0.0 and (d.length() < 13.0 or p.item == SWAP): use(p, atan2(-d.x, -d.z))
	if twist == "bars" and twist_age > 1.2 and b.ground and b.p.y < 0.9:
		var f := Vector2(b.p.x, b.p.z)
		for k in 2:
			var ahead := Vector2.from_angle(Arena.bar_angle(twist_age - 1.5 + 0.2) + k * PI)
			if f.dot(ahead) > Arena.BAR_IN - 0.5 and absf(f.dot(ahead.orthogonal())) < 1.0 and rng.randf() < 0.5: jump = true
	arena.step(b, wish, jump, 0.86 if mine else 0.94, twist, wind, dt)
	if wish != Vector2.ZERO: p.yaw = lerp_angle(p.yaw, atan2(-wish.x, -wish.y), 1.0 - exp(-dt * 12.0))

func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1); var t: Variant = a[i]; a[i] = a[j]; a[j] = t
