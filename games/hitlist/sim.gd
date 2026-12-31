extends RefCounted
## Runs on the host only. Owns the crowd, the contracts, the score and every decision.
## Talks to the players purely through the `out` signal.
signal out(seat: int, type: String, data: Variant, reliable: bool) # seat -1 = everybody
signal finished()

const Plaza = preload("res://games/hitlist/plaza.gd")
const Outfits = preload("res://games/hitlist/outfits.gd")
const Playback = preload("res://core/playback.gd")
const Mods = preload("res://games/hitlist/modifiers.gd")
enum { IDLE, WAVE, DANCE, SWING, STUNNED, DEAD, HIDDEN, LOOK }

const CROWD := 58        # about twelve of them are out of the plaza at any time
const AWAY := 12
const WALK := 2.0
const RUN := 5.0
const REACH := 3.1        # a bit more than the player sees, to forgive lag
const ROUNDS := [
	{"title": "Opening Time", "rule": "A crowd in every kind of costume. Learn the ropes.", "mult": 1, "outfits": 12},
	{"title": "Dress Code", "rule": "Only four costumes in the whole crowd. Watch how people move.", "mult": 1, "outfits": 4},
	{"title": "Last Orders", "rule": "Closing time. Every point counts double.", "mult": 2, "outfits": 8},
]

## Gadgets: found in crates, one at a time, used with E.
enum { BOOMBOX, SMOKE, DECOY, CHANGE, BANANA }
const SMOKE_R := 4.5
const EVENTS := ["mob", "stampede", "dark", "golden"]

var length := 150.0
var crates: Array = []  # {id, at}
var smokes: Array = []  # [pos, seconds left]
var peels: Array = []   # {id, at, by, arm}
var event := ""
var event_t := 0.0
var golden := -1
var _bag: Array = []    # events still to come this match
var _cues: Array = []   # clock times this round when an event starts
var _crate_t := 0.0
var _come_t := 4.0
var _next_id := 0
var mods: Array = []        # this round's modifiers
var mods_mode := "vote"     # vote, random or off
var maps := "mix"           # mix, plaza or museum
var _maps := ["plaza", "museum", "fair"]
var forced: Array = []      # tests can fix the modifiers
var choices: Array = []
var votes := {}             # seat -> 0..2
var frozen := 0.0
var _whistle := 0.0         # time to the next freeze
var _warned := false
var pos: Array[Vector2] = []
var vel: Array[Vector2] = []
var yaw: Array[float] = []
var st: Array[int] = []
var outfit: Array[int] = []
var skin: Array[int] = []
var owner: Array[int] = []
var timer: Array[float] = []  # counts down to the end of swing / stun / dead
var mind: Array = []
var players: Array = []
var phase := "wait"
var left := 0.0
var round_i := -1
var now := 0.0
var wardrobe: Array = []
var rng := RandomNumberGenerator.new()
var _snap := 0.0
var _hud := 0.0

func start(roster: Array, opts: Dictionary) -> void:
	Plaza.setup()
	rng.randomize()
	if opts.has("seed"): rng.seed = opts.seed
	length = float(opts.get("length", 150))
	mods_mode = str(opts.get("mods", "vote"))
	forced = opts.get("force", [])
	maps = str(opts.get("map", "mix"))
	_shuffle(_maps)
	for r in roster:
		players.append({"seat": r.seat, "name": r.name, "bot": r.bot, "ent": -1, "score": 0, "kills": 0, "stuns": 0, "oops": 0, "best": 0,
			"target": -1, "alive": true, "respawn": 0.0, "cool": 0.0, "exposed": 0.0, "style": 0.0, "run": false,
			"play": Playback.new(0.1), "last": -1, "bot_t": 0.0, "gadget": -1, "use_t": 0.0, "nemesis": -1, "grudges": 0, "used": 0, "nerve": 0.0, "emote": 0, "swings": 1, "prop_left": 1, "prop": false, "was": 0, "prop_t": 0.0, "hammer": int(r.get("hammer", 0)), "mission": "", "m_t": 0.0, "m_n": 0, "missions": 0, "m_wait": 0.0, "still": Vector2.INF})
	_next_round()

func P(seat: int) -> Dictionary:
	for p in players:
		if p.seat == seat: return p
	return {}

# ---------------------------------------------------------------- rounds
func _next_round() -> void:
	round_i += 1
	if round_i >= ROUNDS.size():
		phase = "final"
		out.emit(-1, "final", _table(), true)
		return
	var R: Dictionary = ROUNDS[round_i]
	_pick_mods()
	Plaza.use(_map())
	wardrobe = range(Outfits.LIST.size())
	_shuffle(wardrobe)
	wardrobe = wardrobe.slice(0, R.outfits)
	for a in [pos, vel, yaw, st, outfit, skin, owner, timer, mind]: a.clear()
	var total := CROWD + players.size()
	var ids := range(total); _shuffle(ids)
	for i in total:
		var s: Array = Plaza.spots[rng.randi() % Plaza.spots.size()]
		var at: Vector2 = s[0]
		for tries in 30:
			at = Plaza.push_out(Vector2(rng.randf_range(-21, 21), rng.randf_range(-16, 21)) if tries > 3 or i % 2 else s[0] + Vector2(rng.randf_range(-.4, .4), rng.randf_range(-.4, .4)))
			var ok := true
			for q in pos:
				if q.distance_squared_to(at) < 0.8: ok = false; break
			if ok: break
		pos.append(at); vel.append(Vector2.ZERO); yaw.append(rng.randf() * TAU); st.append(IDLE)
		outfit.append(wardrobe[i % wardrobe.size()]); skin.append(rng.randi() % 4)
		owner.append(-1); timer.append(0.0)
		mind.append({"mode": "idle", "t": rng.randf_range(0.2, 6.0), "path": PackedVector2Array(), "i": 0, "face": null, "kind": "stand", "run": 0.0, "stuck": 0.0, "at": at})
	if has("props"): # real scenery to hide among
		var tries := 0
		while pos.size() < total + 16 and tries < 600:
			tries += 1
			var at := Vector2(rng.randf_range(-21, 21), rng.randf_range(-15.5, 21))
			if not Plaza.is_open(at, 0.65) or at.length() < 5.0 or pos.any(func(q): return q.distance_squared_to(at) < 2.2): continue
			pos.append(at); vel.append(Vector2.ZERO); yaw.append(rng.randf() * TAU); st.append(IDLE); outfit.append(Outfits.PROP + rng.randi() % Outfits.PROPS.size())
			skin.append(0); owner.append(-2); timer.append(0.0); mind.append({"mode": "prop", "kind": "prop", "t": 0.0, "run": 0.0, "face": null})
	frozen = 0.0; _warned = false; _whistle = rng.randf_range(12, 16)
	for k in players.size():
		var p: Dictionary = players[k]
		p.swings = 1; p.prop_left = 1; p.prop = false
		p.ent = ids[k]; owner[p.ent] = p.seat
		p.alive = true; p.exposed = 0.0; p.cool = 0.0; p.style = 0.0; p.run = false; p.target = -1; p.emote = 0; p.gadget = -1; p.nemesis = -1
		p.play.clear(); p.mission = ""; p.m_wait = rng.randf_range(4, 9)
	crates.clear(); smokes.clear(); peels.clear(); golden = -1; event = ""; event_t = 0.0; _crate_t = 3.0
	_cues = [length * 0.68, length * 0.3]
	var out_now := 0
	for e in total:
		if owner[e] == -1 and out_now < 10: st[e] = HIDDEN; out_now += 1
	_come_t = 4.0
	phase = "mingle"
	left = 9.0 if mods.is_empty() else 12.0
	out.emit(-1, "round", {"i": round_i, "of": ROUNDS.size(), "title": R.title, "rule": R.rule, "mult": R.mult, "mods": mods, "map": Plaza.current, "dusk": round_i == ROUNDS.size() - 1,
		"outfits": PackedByteArray(outfit), "skins": PackedByteArray(skin), "secs": left}, true)
	for p in players: _tell_spawn(p)
	# everyone hunts the next person round a shuffled ring
	var ring := players.duplicate(); _shuffle(ring)
	for k in ring.size():
		if ring.size() > 1: _contract(ring[k], ring[(k + 1) % ring.size()].seat)
	_send_snap()

func _map() -> String:
	return _maps[round_i % 3] if maps == "mix" else maps

func has(m: String) -> bool: return m in mods

func _pick_mods() -> void:
	mods = []
	var pool: Array = Mods.LIST.keys(); _shuffle(pool)
	if not forced.is_empty(): mods = forced.duplicate()
	elif mods_mode == "random": mods = [pool[0]]
	elif mods_mode == "vote" and not choices.is_empty():
		var n := [0.0, 0.0, 0.0]
		for v in votes.values(): n[v] += 1.0
		for i in 3: n[i] += rng.randf() * 0.5 # settles ties
		mods = [choices[n.find(n.max())]]
	if round_i == ROUNDS.size() - 1 and forced.is_empty() and not mods.is_empty(): # the last round gets a surprise on top
		mods.append(pool.filter(func(m): return not m in mods)[0])
	choices = []; votes = {}

func _offer_vote() -> void:
	if mods_mode != "vote" or not forced.is_empty(): return
	var pool: Array = Mods.LIST.keys().filter(func(m): return not m in mods); _shuffle(pool)
	choices = pool.slice(0, 3)
	for p in players:
		if p.bot: p.use_t = rng.randf_range(1.5, 6.0)

func vote(p: Dictionary, i: int) -> void:
	if phase != "over" or choices.is_empty() or i < 0 or i > 2: return
	votes[p.seat] = i
	var n := [0, 0, 0]
	for v in votes.values(): n[v] += 1
	out.emit(-1, "votes", n, true)
	if votes.size() == players.size(): left = minf(left, 2.5)

func _table() -> Array:
	var t := players.map(func(p): return {"seat": p.seat, "name": p.name, "score": p.score, "kills": p.kills, "stuns": p.stuns, "oops": p.oops, "best": p.best, "missions": p.missions,
		"outfit": p.was if p.prop else outfit[p.ent], "skin": skin[p.ent], "award": ""})
	t.sort_custom(func(a, b): return a.score > b.score)
	# one silly award each, handed out in this order
	for w in [["oops", 2, "Menace to the public"], ["stuns", 1, "Eyes in the back of the head"], ["grudges", 1, "Never forgets a face"], ["missions", 3, "Double agent"], ["used", 3, "Gadget goblin"], ["best", 250, "Bonk connoisseur"], ["kills", 1, "Gets the job done"]]:
		var top: Dictionary = {}
		for r in t:
			if r.award == "" and P(r.seat)[w[0]] >= w[1] and (top.is_empty() or P(r.seat)[w[0]] > P(top.seat)[w[0]]): top = r
		if not top.is_empty(): top.award = w[2]
	for r in t:
		if r.award == "": r.award = "Just enjoyed the day out"
	return t

func _tell_spawn(p: Dictionary) -> void:
	out.emit(p.seat, "you", {"ent": p.ent, "x": pos[p.ent].x, "z": pos[p.ent].y, "yaw": yaw[p.ent]}, true)

func _contract(p: Dictionary, seat: int) -> void:
	p.target = seat
	p.style = 0.0
	p.nerve = rng.randf_range(45, 95)
	if seat < 0:
		out.emit(p.seat, "contract", null, true)
		return
	var t := P(seat)
	out.emit(p.seat, "contract", {"seat": seat, "name": t.name, "outfit": mini(outfit[t.ent], Outfits.PROP), "skin": skin[t.ent]}, true)

func _look(e: int, o: int, face := -1) -> void:
	outfit[e] = o
	skin[e] = rng.randi() % 4 if face < 0 else face
	out.emit(-1, "look", [e, outfit[e], skin[e]], true)
	for p in players: # a hunter always knows the current disguise
		if p.target >= 0 and P(p.target).ent == e and phase != "wait":
			out.emit(p.seat, "contract", {"seat": p.target, "name": P(p.target).name, "outfit": mini(outfit[e], Outfits.PROP), "skin": skin[e], "swap": true}, true)

## Prefers a costume that is running low, never the one just worn.
func _fresh(not_this: int) -> int:
	var n := {}
	for o in wardrobe: n[o] = rng.randf() * 2.0
	for e in outfit.size():
		if st[e] != HIDDEN and st[e] != DEAD: n[outfit[e]] = n.get(outfit[e], 0.0) + 1.0
	var best := -1
	for o in wardrobe:
		if o != not_this and (best < 0 or n[o] < n[best]): best = o
	return best

# ---------------------------------------------------------------- input from players
func input(seat: int, type: String, d: Variant) -> void:
	var p := P(seat)
	if p.is_empty() or p.bot or p.ent < 0: return
	match type:
		"me":
			if d is Array and d.size() == 6 and d[5] == p.ent and p.alive and st[p.ent] != STUNNED:
				p.play.push(float(d[0]), [Vector2(d[1], d[2]), float(d[3])])
				p.emote = int(d[4]) & 3
				p.run = (int(d[4]) & 4) != 0
		"hit": if d is int: strike(p, d)
		"stun": if d is int: stun(p, d)
		"use": use(p)
		"vote": if d is int: vote(p, d)
		"prop":
			if p.prop: unprop(p)
			else: hide_as_prop(p)

func seat_to_bot(seat: int) -> void:
	var p := P(seat)
	if p.is_empty() or p.bot: return
	p.bot = true
	p.name += " (bot)"
	out.emit(-1, "feed", "%s left, so a bot took over." % p.name.trim_suffix(" (bot)"), true)

# ---------------------------------------------------------------- the big decisions
func _can_act(p: Dictionary, e: int) -> bool:
	return phase == "play" and p.alive and p.cool <= 0.0 and st[p.ent] != STUNNED and e >= 0 and e < pos.size() and e != p.ent \
		and st[e] != DEAD and st[e] != HIDDEN and pos[e].distance_to(pos[p.ent]) <= (REACH + 0.6 if has("heads") else REACH) and not p.prop and not in_tunnel(pos[e]) and not Plaza.blocked(pos[e], pos[p.ent]) and not in_smoke(pos[e]) and not in_smoke(pos[p.ent])

func _score(p: Dictionary, n: int) -> int:
	var before: int = p.score
	p.score = maxi(0, p.score + n * int(ROUNDS[round_i].mult))
	return p.score - before

func _expose(p: Dictionary, secs: float) -> void:
	p.exposed = maxf(p.exposed, secs)
	out.emit(-1, "exposed", [p.seat, p.ent, secs], true)

func _aim(e: int, at: Vector2) -> void:
	var d := at - pos[e]
	if d.length_squared() > 0.001: yaw[e] = atan2(-d.x, -d.y)

func strike(p: Dictionary, e: int) -> void:
	if not _can_act(p, e): return
	if has("onebonk"):
		if p.swings <= 0: return
		p.swings = 0
	p.cool = 1.4
	out.emit(-1, "hammer", [p.ent, p.hammer], true)
	st[p.ent] = SWING; timer[p.ent] = 0.55
	_aim(p.ent, pos[e])
	var who: int = owner[e]
	var clothes := outfit[e]
	var face := skin[e]
	if who == -2: # just a barrel
		p.cool = 2.5; p.style = 0.0
		out.emit(-1, "thunk", [p.seat, e], true)
		_startle(pos[e], 4.0)
		return
	if who >= 0 and P(who).prop: clothes = P(who).was
	if who == p.target and who >= 0:
		var v := P(who)
		var style: float = p.style
		var pts := _score(p, int(round((100 + style * 2.0) / 10.0)) * 10)
		p.swings = 1
		if has("onebonk"): pts += _score(p, 100)
		var grudge: bool = p.nemesis == who
		if grudge: pts += _score(p, 50); p.grudges += 1; p.nemesis = -1
		v.nemesis = p.seat
		p.kills += 1; p.best = maxi(p.best, pts)
		var rank := "Masterpiece" if style >= 95 else ("Smooth" if style >= 60 else ("Decent" if style >= 25 else "Sloppy"))
		_flatten(e)
		v.alive = false; v.respawn = 4.0
		out.emit(-1, "kill", {"by": p.seat, "who": who, "ent": e, "pts": pts, "rank": rank, "grudge": grudge}, true)
		# ring: the killer inherits the victim's target; the victim rejoins on respawn
		var next: int = v.target
		v.target = -1
		if next != p.seat and next >= 0: _contract(p, next)
		else: _contract(p, -1)
	elif e == golden:
		golden = -1; p.swings = 1
		var pts := _score(p, 200)
		_flatten(e)
		_expose(p, 4.0)
		out.emit(-1, "gold", {"by": p.seat, "ent": e, "pts": pts}, true)
	elif who >= 0:
		p.oops += 1; p.cool = 2.5
		var lost := _score(p, -50)
		_expose(p, 6.0)
		out.emit(-1, "wrong", {"by": p.seat, "who": who, "pts": lost, "ent": e}, true)
	else:
		p.oops += 1; p.cool = 2.5
		var lost := _score(p, -50)
		_flatten(e)
		_expose(p, 7.0)
		out.emit(-1, "wrong", {"by": p.seat, "who": -1, "pts": lost, "ent": e}, true)
	p.style = 0.0
	if has("theft") and st[e] == DEAD:
		outfit[p.ent] = clothes; _look(p.ent, clothes, face)
	_startle(pos[e], 7.0)

func _flatten(e: int) -> void:
	if e == golden: golden = -1
	if owner[e] >= 0 and P(owner[e]).prop: unprop(P(owner[e]))
	st[e] = DEAD; timer[e] = 3.2; vel[e] = Vector2.ZERO

func stun(p: Dictionary, e: int) -> void:
	if not _can_act(p, e): return
	p.cool = 1.2
	_aim(p.ent, pos[e])
	var h := P(owner[e]) if owner[e] >= 0 else {}
	if not h.is_empty() and h.target == p.seat:
		st[e] = STUNNED; timer[e] = 4.5; vel[e] = Vector2.ZERO
		if h.prop: unprop(h)
		h.style = 0.0; h.play.clear()
		var pts := _score(p, 100)
		p.stuns += 1
		out.emit(-1, "stunned", {"by": p.seat, "who": h.seat, "ent": e, "secs": 4.5, "pts": pts}, true)
		_look(p.ent, _fresh(outfit[p.ent])) # a puff of smoke and a new disguise
		_startle(pos[e], 5.0)
	else:
		p.cool = 5.0
		_expose(p, 4.0)
		out.emit(-1, "missed_stun", {"by": p.seat, "ent": e}, true)

func _startle(at: Vector2, r: float) -> void:
	for e in pos.size():
		if owner[e] != -1 or st[e] >= SWING and st[e] != LOOK: continue
		if pos[e].distance_to(at) > r: continue
		var m: Dictionary = mind[e]
		if rng.randf() < 0.35: # leg it
			var away := pos[e] + (pos[e] - at).normalized().rotated(rng.randf_range(-.6, .6)) * rng.randf_range(5, 9)
			_walk_to(e, Plaza.push_out(away.clamp(Vector2(-22, -17), Vector2(22, 22))), null, "stand")
			m.run = rng.randf_range(1.2, 2.4)
		else:
			m.mode = "idle"; m.t = rng.randf_range(1.2, 3.0); m.face = at; st[e] = LOOK

func _respawn(p: Dictionary) -> void:
	p.alive = true; p.swings = 1; p.prop_left = 1; p.prop = false
	p.play.clear(); p.style = 0.0; p.exposed = 0.0; p.run = false; p.emote = 0
	_arrive(p)
	_tell_spawn(p)
	# rejoin the ring behind whichever hunter has made the least progress
	var hunters := players.filter(func(q): return q != p and q.target >= 0)
	if hunters.is_empty():
		for q in players:
			if q != p and q.alive: # two players: straight back at each other
				_contract(q, p.seat); _contract(p, q.seat)
				return
		return
	var idle := players.filter(func(q): return q != p and q.target < 0 and q.alive)
	if not idle.is_empty(): # someone has been waiting for a contract
		var q: Dictionary = idle[0]
		_contract(q, p.seat)
		var hunted := players.filter(func(h): return h.target >= 0).map(func(h): return h.target)
		for r in players:
			if r != p and not r.seat in hunted: _contract(p, r.seat); return
		_contract(p, q.seat)
		return
	hunters.sort_custom(func(a, b): return a.style + (60 if a.seat == p.last else 0) < b.style + (60 if b.seat == p.last else 0))
	var h: Dictionary = hunters[0]
	var was: int = h.target
	p.last = h.seat
	_contract(h, p.seat)
	_contract(p, was)

## People only ever come in as a group. A returning player is just one of the group, and at
## least one of the others wears the same costume, so watching a tunnel tells you very little.
func _arrive(p: Dictionary = {}) -> void:
	var away := range(pos.size()).filter(func(e): return owner[e] == -1 and st[e] == HIDDEN and e != golden)
	_shuffle(away)
	var group: Array = away.slice(0, rng.randi_range(3, 5))
	var door := rng.randi() % Plaza.DOORS.size()
	var twin := -1
	if not p.is_empty():
		var far := -1.0 # come back well away from the other players
		for i in Plaza.DOORS.size():
			var near := 99.0
			for q in players:
				if q != p and q.alive: near = minf(near, pos[q.ent].distance_to(Plaza.DOORS[i][0]))
			near = minf(near, 22.0) + rng.randf() * 9.0
			if near > far: far = near; door = i
		if not group.is_empty(): twin = group[0]
		group.append(p.ent)
	elif rng.randf() < 0.6 and group.size() > 1: twin = group[0] # ordinary groups have lookalikes too
	_shuffle(group)
	var D: Array = Plaza.DOORS[door]
	var side := Vector2(D[1].y, D[1].x)
	for i in group.size():
		var e: int = group[i]
		pos[e] = D[0] + side * (0.65 if i % 2 else -0.65) + D[1] * (i * 0.55)
		yaw[e] = atan2(-D[1].x, -D[1].y); vel[e] = Vector2.ZERO; st[e] = IDLE; timer[e] = 0.0
		var m: Dictionary = mind[e]
		m.mode = "idle"; m.kind = "look"; m.face = null; m.run = 0.0; m.t = (group.size() - i) * 0.35 + rng.randf_range(0.0, 1.2)
		if e != twin: _look(e, _fresh(outfit[e]))
	if twin >= 0:
		var like: int = p.ent if not p.is_empty() else (group[0] if group[0] != twin else group[1])
		_look(twin, outfit[like])

## Nobody can be bonked while they're still in a tunnel.
static func in_tunnel(at: Vector2) -> bool: return absf(at.x) > Plaza.EDGE - 0.2 or absf(at.y) > Plaza.EDGE - 0.2

func _away() -> int:
	var n := 0
	for e in pos.size():
		if owner[e] == -1 and (st[e] in [HIDDEN, DEAD] or mind[e].kind == "leave" and mind[e].mode == "walk"): n += 1
	return n

# ---------------------------------------------------------------- ticking
func tick(dt: float) -> void:
	now += dt
	if phase in ["wait", "final"]: return
	left -= dt
	if left <= 0.0:
		match phase:
			"mingle":
				phase = "play"; left = length
				out.emit(-1, "go", {"secs": left}, true)
			"play":
				phase = "over"; frozen = 0.0
				if round_i < ROUNDS.size() - 1: _offer_vote()
				left = 14.0 if not choices.is_empty() else 8.0
				out.emit(-1, "over", {"table": _table(), "last": round_i == ROUNDS.size() - 1, "secs": left, "choices": choices}, true)
			"over":
				_next_round()
				return
	if phase == "over" and not choices.is_empty():
		for p in players:
			p.use_t -= dt
			if p.bot and p.use_t <= 0.0 and not votes.has(p.seat): vote(p, rng.randi() % 3)
	if has("statues") and phase == "play": _statues(dt)
	_come_t -= dt
	if _come_t <= 0.0:
		_come_t = rng.randf_range(3.5, 7.0)
		if range(pos.size()).filter(func(e): return owner[e] == -1 and st[e] == HIDDEN).size() >= 8: _arrive()
	for p in players:
		p.cool -= dt; p.exposed -= dt
		if p.prop:
			p.prop_t -= dt
			if p.prop_t <= 0.0 or phase != "play": unprop(p)
		if not p.alive and phase == "play":
			p.respawn -= dt
			if p.respawn <= 0.0:
				# wait up to two more seconds for enough company to come back with
				var pals := range(pos.size()).filter(func(e): return owner[e] == -1 and st[e] == HIDDEN).size()
				if pals >= 3 or p.respawn < -2.0: _respawn(p)
	for e in pos.size():
		if timer[e] > 0.0:
			timer[e] -= dt
			if timer[e] <= 0.0:
				if st[e] == DEAD:
					st[e] = HIDDEN
				elif st[e] == HIDDEN: pass
				else: st[e] = IDLE
		if st[e] in [DEAD, HIDDEN, STUNNED]: continue
		if owner[e] == -2 or frozen > 0.0 and (owner[e] == -1 or P(owner[e]).bot): continue
		if owner[e] == -1: _think(e, dt)
		else:
			var p := P(owner[e])
			if p.bot: _bot(p, dt)
			else: _human(p, dt)
	if phase == "play": _props(dt); _events(dt); _missions(dt)
	_style(dt)
	_snap += dt; _hud += dt
	if _snap >= 0.05: _snap = 0.0; _send_snap()
	if _hud >= 0.2: _hud = 0.0; _send_hud()

func _human(p: Dictionary, dt: float) -> void:
	var s: Array = p.play.sample(dt)
	if s.is_empty(): return
	var e: int = p.ent
	var to: Vector2 = s[0][0].lerp(s[1][0], s[2])
	# trust the player's own movement, but not teleports
	pos[e] = pos[e].move_toward(to, RUN * 2.2 * dt)
	if st[e] != SWING:
		yaw[e] = lerp_angle(s[0][1], s[1][1], s[2])
		st[e] = p.emote

func _style(dt: float) -> void:
	if phase != "play": return
	var free_run := event == "stampede" and event_t > 0.0
	for p in players:
		if not p.alive or p.target < 0: continue
		var t := P(p.target)
		if p.run and not free_run: p.style = maxf(0.0, p.style - 55.0 * dt)
		elif t.alive and pos[p.ent].distance_to(pos[t.ent]) < 13.0: p.style = minf(100.0, p.style + 9.0 * dt)

func _send_snap() -> void:
	var b := PackedByteArray()
	b.resize(4 + pos.size() * 6)
	b.encode_float(0, now)
	for e in pos.size():
		var o := 4 + e * 6
		b.encode_u16(o, int(clampf((pos[e].x + 30.0) * 1000.0, 0, 65535)))
		b.encode_u16(o + 2, int(clampf((pos[e].y + 30.0) * 1000.0, 0, 65535)))
		b.encode_u8(o + 4, int(fposmod(yaw[e], TAU) / TAU * 256.0) & 255)
		b.encode_u8(o + 5, st[e])
	out.emit(-1, "snap", b, false)

func _send_hud() -> void:
	var scores := players.map(func(p): return [p.seat, p.score])
	for p in players:
		if p.bot: continue
		var d := {"left": left, "scores": scores, "style": p.style, "warm": -1.0, "dir": null, "heart": 0.0, "respawn": p.respawn if not p.alive else 0.0, "cool": maxf(0, p.cool), "mission": p.m_t / MISSIONS[p.mission][1] if p.mission != "" else 0.0, "gadget": p.gadget, "swings": p.swings, "prop": p.prop_t if p.prop else 0.0, "prop_left": p.prop_left}
		if p.target >= 0 and P(p.target).alive and p.alive:
			var v: Vector2 = pos[P(p.target).ent] - pos[p.ent]
			d.warm = clampf(1.0 - (v.length() - 2.0) / 32.0, 0.0, 1.0)
			if v.length() > 7.0: d.dir = snappedf(atan2(v.x, -v.y), PI / 6)
		if p.alive and phase == "play":
			for h in players:
				if h.target == p.seat and h.alive and st[h.ent] != STUNNED:
					d.heart = clampf(1.0 - (pos[h.ent].distance_to(pos[p.ent]) - 2.0) / 9.0, 0.0, 1.0)
		out.emit(p.seat, "hud", d, false)

# ---------------------------------------------------------------- gadgets
func in_smoke(at: Vector2) -> bool:
	return smokes.any(func(q): return q[0].distance_to(at) < SMOKE_R)

func _props(dt: float) -> void:
	for q in smokes: q[1] -= dt
	smokes = smokes.filter(func(q): return q[1] > 0.0)
	_crate_t -= dt
	if _crate_t <= 0.0 and crates.size() < 4:
		_crate_t = rng.randf_range(5.0, 9.0)
		for i in 40:
			var at := Vector2(rng.randf_range(-20, 20), rng.randf_range(-15, 20))
			if not Plaza.is_open(at, 0.8) or crates.any(func(c): return c.at.distance_to(at) < 9.0): continue
			_next_id += 1
			crates.append({"id": _next_id, "at": at})
			out.emit(-1, "crate", [_next_id, at.x, at.y], true)
			break
	for c in crates.duplicate():
		for e in pos.size():
			if st[e] >= DEAD and st[e] != LOOK or pos[e].distance_to(c.at) > 0.85: continue
			if owner[e] >= 0:
				var p := P(owner[e])
				if p.prop: continue
				if p.gadget >= 0 and p.swings > 0: continue
				p.swings = 1
				if p.mission == "present": p.m_t = 1.0
				if p.gadget < 0:
					p.gadget = _gift(p); p.use_t = rng.randf_range(3, 14)
					out.emit(p.seat, "gadget", p.gadget, true)
			elif owner[e] == -2 or mind[e].kind != "crate": continue
			crates.erase(c)
			out.emit(-1, "crate_gone", c.id, true)
			break
	for b in peels.duplicate():
		b.arm -= dt
		if b.arm < -45.0: _peel_gone(b); continue
		for e in pos.size():
			if owner[e] == -2 or st[e] >= STUNNED and st[e] != LOOK or pos[e].distance_to(b.at) > 0.6: continue
			if b.arm > 0.0 and e == b.by: continue
			_peel_gone(b)
			st[e] = STUNNED; timer[e] = 2.4; vel[e] = Vector2.ZERO
			if owner[e] >= 0: P(owner[e]).play.clear()
			out.emit(-1, "slip", [e, 2.4], true)
			_startle(b.at, 3.5)
			break

func _peel_gone(b: Dictionary) -> void:
	peels.erase(b)
	out.emit(-1, "peel_gone", b.id, true)

## Whoever is losing gets the stronger toys more often.
func _gift(p: Dictionary) -> int:
	var ahead := players.filter(func(q): return q.score > p.score).size()
	var w := [2.0, 2.0 + ahead, 2.0 + ahead, 1.0 + ahead, 3.0]
	var roll: float = rng.randf() * (w[0] + w[1] + w[2] + w[3] + w[4])
	for i in 5:
		roll -= w[i]
		if roll <= 0.0: return i
	return BANANA

func use(p: Dictionary) -> void:
	if phase != "play" or not p.alive or p.gadget < 0 or p.prop or st[p.ent] == STUNNED: return
	var g: int = p.gadget
	var at := pos[p.ent]
	p.gadget = -1; p.used += 1
	out.emit(p.seat, "gadget", -1, true)
	_next_id += 1
	match g:
		BOOMBOX: _party(at, 11.0, 7.0)
		SMOKE: smokes.append([at, 6.0])
		DECOY:
			var near := range(pos.size()).filter(func(e): return owner[e] == -1 and st[e] < SWING and pos[e].distance_to(at) < 14.0)
			near.sort_custom(func(a, b): return pos[a].distance_to(at) < pos[b].distance_to(at))
			for i in mini(3, near.size()):
				var e: int = near[i]
				outfit[e] = outfit[p.ent]; skin[e] = skin[p.ent]
				out.emit(-1, "look", [e, outfit[e], skin[e]], true)
				_wander(e)
				mind[e].run = [3.5, 0.0, 0.0][i] # one legs it, two stroll
		CHANGE: _look(p.ent, _fresh(outfit[p.ent]))
		BANANA:
			var back := Vector2(sin(yaw[p.ent]), cos(yaw[p.ent])) * 0.7
			at = Plaza.push_out(at + back)
			peels.append({"id": _next_id, "at": at, "by": p.ent, "arm": 2.0})
	# everyone sees the effect, but not who did it
	out.emit(-1, "fx", [g, _next_id, at.x, at.y], true)

func _party(at: Vector2, r: float, secs: float) -> void:
	for e in pos.size():
		if owner[e] != -1 or st[e] >= SWING and st[e] != LOOK or pos[e].distance_to(at) > r: continue
		var m: Dictionary = mind[e]
		m.mode = "idle"; m.t = secs + rng.randf_range(-0.6, 0.6); m.face = null; m.kind = "look"; st[e] = DANCE

# ---------------------------------------------------------------- secret missions
## id: what the player is told, how long or how often, and it's private to them.
const MISSIONS := {
	"stage": ["Dance in front of the stage", 4.0], "wave": ["Wave right next to your target", 0.8], "present": ["Open a present", 1.0], "crowd": ["Stand still in a group of three or more", 7.0],
	"shadow": ["Stay close to your target", 12.0], "calm": ["Don't run for a while", 35.0], "party": ["Dance beside someone who's dancing", 4.0], "tour": ["Visit both ends of the map", 2.0]}

func _missions(dt: float) -> void:
	for p in players:
		if p.bot or not p.alive: continue
		if p.mission == "":
			p.m_wait -= dt
			if p.m_wait > 0.0: continue
			var pool := MISSIONS.keys().filter(func(m): return m != p.get("m_last", ""))
			p.mission = pool[rng.randi() % pool.size()]; p.m_last = p.mission; p.m_t = 0.0; p.m_n = 0
			out.emit(p.seat, "mission", MISSIONS[p.mission][0], true)
			continue
		var at := pos[p.ent]; var moving: bool = p.has("m_at") and at.distance_to(p.m_at) > 0.4 * dt; p.m_at = at
		var t := P(p.target) if p.target >= 0 else {}
		var near := pos[t.ent].distance_to(at) if not t.is_empty() and t.alive else 99.0
		var ok := false
		match p.mission:
			"stage": ok = st[p.ent] == DANCE and at.distance_to(Vector2(0, -15)) < 6.5
			"wave": ok = st[p.ent] == WAVE and near < 3.5
			"shadow": ok = near < 6.0
			"calm":
				ok = true
				if p.run: p.m_t = 0.0
			"crowd", "party":
				var n := 0
				for e in pos.size():
					if e != p.ent and owner[e] != -2 and st[e] < DEAD and pos[e].distance_to(at) < 2.6 and (p.mission == "crowd" or st[e] == DANCE): n += 1
				ok = (n >= 2 and not moving) if p.mission == "crowd" else (n >= 1 and st[p.ent] == DANCE)
			"tour":
				if at.y < -12.0: p.m_n |= 1
				if at.y > 16.0: p.m_n |= 2
				p.m_t = float((p.m_n & 1) + (p.m_n >> 1))
		if ok: p.m_t += dt
		if p.m_t >= MISSIONS[p.mission][1]:
			p.mission = ""; p.m_wait = rng.randf_range(10, 18); p.missions += 1
			out.emit(p.seat, "mission_done", _score(p, 75), true)

# ---------------------------------------------------------------- modifiers
func hide_as_prop(p: Dictionary) -> void:
	if not has("props") or phase != "play" or not p.alive or p.prop or p.prop_left <= 0 or st[p.ent] >= SWING or in_tunnel(pos[p.ent]): return
	p.prop_left -= 1; p.prop = true; p.prop_t = 20.0; p.was = outfit[p.ent]; p.run = false; p.emote = 0
	_look(p.ent, Outfits.PROP + rng.randi() % Outfits.PROPS.size(), skin[p.ent])

func unprop(p: Dictionary) -> void:
	if not p.prop: return
	p.prop = false; p.prop_t = 0.0
	_look(p.ent, p.was, skin[p.ent])
	out.emit(-1, "pop", p.ent, true)

func _statues(dt: float) -> void:
	if frozen > 0.0:
		frozen -= dt
		if frozen < 3.4: # after a moment's grace, moving gives you away
			for p in players:
				if not p.alive or p.prop or st[p.ent] >= SWING: p.still = Vector2.INF; continue
				if p.still == Vector2.INF: p.still = pos[p.ent]
				elif (p.still.distance_to(pos[p.ent]) > 0.25 or p.emote != 0) and p.exposed <= 0.0: _expose(p, 4.0)
		if frozen <= 0.0: _whistle = rng.randf_range(13, 19); _warned = false; out.emit(-1, "freeze", 0, true)
		return
	_whistle -= dt
	if _whistle < 1.6 and not _warned: _warned = true; out.emit(-1, "freeze", 1, true)
	if _whistle <= 0.0:
		frozen = 4.0
		for p in players: p.still = Vector2.INF
		for e in pos.size():
			if owner[e] < 0: vel[e] = Vector2.ZERO
		out.emit(-1, "freeze", 2, true)

# ---------------------------------------------------------------- surprises
func _events(dt: float) -> void:
	event_t -= dt
	if event_t <= 0.0 and event != "":
		if golden >= 0: out.emit(-1, "gold_gone", golden, true)
		event = ""; golden = -1
	if _cues.is_empty() or left > _cues[0]: return
	_cues.pop_front()
	if _bag.is_empty(): _bag = EVENTS.duplicate(); _shuffle(_bag)
	begin_event(_bag.pop_back())

func begin_event(name: String) -> void:
	event = name
	event_t = {"mob": 9.0, "stampede": 8.0, "dark": 12.0, "golden": 25.0}[name]
	match name:
		"mob": _party(Vector2.ZERO, 99.0, event_t)
		"stampede":
			for e in pos.size():
				if owner[e] == -1 and (st[e] < SWING or st[e] == LOOK): _wander(e); mind[e].run = event_t
		"golden":
			var c := range(pos.size()).filter(func(e): return owner[e] == -1 and st[e] < SWING)
			golden = c[rng.randi() % c.size()]
			_wander(golden)
	out.emit(-1, "event", [name, event_t, golden], true)

# ---------------------------------------------------------------- crowd
func _walk_to(e: int, to: Vector2, face: Variant, kind: String) -> void:
	var m: Dictionary = mind[e]
	m.path = Plaza.path(pos[e], to)
	m.i = 0; m.mode = "walk"; m.face = face; m.kind = kind; m.stuck = 0.0; m.at = pos[e]
	st[e] = IDLE

func _wander(e: int) -> void:
	var m: Dictionary = mind[e]
	var roll := rng.randf()
	if roll < 0.35 and owner[e] == -1 and e != golden and _away() < AWAY: # heading home
		var D: Array = Plaza.DOORS[rng.randi() % Plaza.DOORS.size()]
		for k in 2:
			var D2: Array = Plaza.DOORS[rng.randi() % Plaza.DOORS.size()]
			if D2[0].distance_squared_to(pos[e]) < D[0].distance_squared_to(pos[e]): D = D2
		_walk_to(e, D[0] + D[1] * 0.4 + Vector2(D[1].y, D[1].x) * rng.randf_range(-0.7, 0.7), null, "leave")
		return
	roll = rng.randf()
	if roll > 0.982 and not crates.is_empty(): # the crowd likes presents too, so taking one proves nothing
		_walk_to(e, crates[rng.randi() % crates.size()].at, null, "crate")
	elif roll < 0.12: # just mill about, like a person deciding where to go
		_walk_to(e, Plaza.push_out(pos[e] + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.5, 5.0)), null, "stand")
	else:
		var s: Array = Plaza.spots[rng.randi() % Plaza.spots.size()]
		if rng.randf() < 0.5: # half the time prefer somewhere close
			for k in 5:
				var s2: Array = Plaza.spots[rng.randi() % Plaza.spots.size()]
				if s2[0].distance_squared_to(pos[e]) < s[0].distance_squared_to(pos[e]): s = s2
		_walk_to(e, s[0] + Vector2(rng.randf_range(-.35, .35), rng.randf_range(-.35, .35)), s[1], s[2])
	if rng.randf() < 0.05: m.run = rng.randf_range(0.8, 2.2) # late for something

func _think(e: int, dt: float) -> void:
	var m: Dictionary = mind[e]
	if m.mode == "idle":
		m.t -= dt
		_steer(e, Vector2.ZERO, 0.0, dt)
		if m.face != null: _turn(e, m.face - pos[e], dt)
		if m.t <= 0.0:
			if st[e] == LOOK: st[e] = IDLE
			if st[e] == IDLE and rng.randf() < 0.3 and m.kind != "look":
				m.t = rng.randf_range(1.5, 3.5); st[e] = WAVE if m.kind == "chat" or rng.randf() < 0.4 else IDLE
				if m.kind == "show": st[e] = DANCE; m.t = rng.randf_range(3, 9)
				m.kind = "look"
			else: _wander(e)
		return
	_follow(e, dt)

## Returns true on arrival.
func _follow(e: int, dt: float) -> bool:
	var m: Dictionary = mind[e]
	if m.i >= m.path.size(): m.mode = "idle"; m.t = 0.3; return true
	var d: Vector2 = m.path[m.i] - pos[e]
	var last: bool = m.i == m.path.size() - 1
	if d.length() < (0.25 if last else 0.5):
		m.i += 1
		if last:
			m.mode = "idle"
			if m.kind == "leave": st[e] = HIDDEN; m.kind = "look"; return true
			m.t = rng.randf_range(1.0, 8.0)
			if m.kind == "show": st[e] = DANCE if rng.randf() < 0.55 else IDLE; m.t += 4.0
			elif m.kind == "chat" and rng.randf() < 0.3: st[e] = WAVE
			return true
		return false
	m.run -= dt
	_steer(e, d.normalized(), RUN if m.run > 0.0 else WALK, dt)
	m.stuck += dt
	if m.stuck > 1.2:
		if pos[e].distance_to(m.at) < 0.5: m.mode = "idle"; m.t = rng.randf_range(0.1, 1.0); m.face = null; return true
		m.stuck = 0.0; m.at = pos[e]
	return false

## How far off course somebody with two left feet is walking right now.
static func sway(t: float) -> float: return sin(t * 1.3) * 0.55 + sin(t * 2.9 + 1.0) * 0.3

func _turn(e: int, d: Vector2, dt: float) -> void:
	if d.length_squared() > 0.01: yaw[e] = lerp_angle(yaw[e], atan2(-d.x, -d.y), 1.0 - exp(-dt * 10.0))

func _steer(e: int, dir: Vector2, speed: float, dt: float) -> void:
	if has("feet") and dir != Vector2.ZERO: dir = dir.rotated(sway(now + e * 1.7))
	var push := Vector2.ZERO
	var at := pos[e]
	for o in pos.size():
		if o == e: continue
		var d: Vector2 = at - pos[o]
		var l := d.length_squared()
		if l < 0.72 and l > 0.0001 and st[o] < DEAD:
			var r := sqrt(l)
			push += d / r * (0.85 - r)
			if dir != Vector2.ZERO and d.dot(dir) < 0: push += Vector2(-dir.y, dir.x) * 0.35 # both step to the same side
	vel[e] = vel[e].move_toward(dir * speed, 14.0 * dt)
	pos[e] = Plaza.push_out(at + (vel[e] + push * (3.0 if dir != Vector2.ZERO else 1.2)) * dt)
	if vel[e].length() > 0.4: _turn(e, vel[e], dt)

# ---------------------------------------------------------------- bot players
func _bot(p: Dictionary, dt: float) -> void:
	var e: int = p.ent
	var m: Dictionary = mind[e]
	if st[e] == SWING: return
	if p.prop: return
	if has("props") and p.prop_left > 0 and phase == "play" and rng.randf() < dt * 0.02: hide_as_prop(p); p.prop_t = rng.randf_range(6, 14); return
	p.bot_t -= dt; p.use_t -= dt
	var t := P(p.target) if p.target >= 0 else {}
	if phase == "play":
		for h in players: # spot a hunter who is acting oddly up close
			if h.target == p.seat and h.alive and st[h.ent] != STUNNED and p.cool <= 0.0:
				var near := pos[h.ent].distance_to(pos[e])
				if near < 2.4 and rng.randf() < dt * (1.6 if h.run or h.exposed > 0 else 0.10): stun(p, h.ent); return
		if not t.is_empty() and t.alive:
			var d := pos[t.ent].distance_to(pos[e])
			if d < 1.9 and p.cool <= 0.0 and (p.swings > 0 or not has("onebonk")) and p.style >= p.nerve:
				var e2: int = t.ent
				if rng.randf() < 0.14: # bots make mistakes too
					for q in pos.size():
						if q != e and owner[q] == -1 and outfit[q] == outfit[e2] and st[q] < SWING and pos[q].distance_to(pos[e]) < 2.4: e2 = q
				strike(p, e2)
				return
			if p.gadget >= 0 and p.use_t <= 0.0: use(p)
			if p.bot_t <= 0.0:
				p.bot_t = rng.randf_range(0.8, 1.8)
				if p.gadget < 0 and p.style < p.nerve * 0.6 or has("onebonk") and p.swings <= 0:
					for c in crates:
						if c.at.distance_to(pos[e]) < 11.0: _walk_to(e, c.at, null, "crate"); p.bot_t = 4.0; break
					if p.bot_t == 4.0: _think(e, dt); return
				# closes in once it feels stylish enough; otherwise shadows from a distance
				var want := pos[t.ent]
				if p.style < p.nerve * 0.8: want = Plaza.push_out(want + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.0, 7.0))
				if p.style >= p.nerve * 0.8 or m.mode == "idle" and rng.randf() < 0.6: _walk_to(e, want, null, "stand")
	_think(e, dt)
	p.run = m.run > 0.0 and m.mode == "walk"

func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: Variant = a[i]; a[i] = a[j]; a[j] = t
