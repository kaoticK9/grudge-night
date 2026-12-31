extends RefCounted
## Your stats, and the hammers they unlock. Saved on this PC.
const Bag = preload("res://core/mesh_bag.gd")
const FILE := "user://locker.cfg"
const HAMMERS := [ # id, name, stat it needs, how many
	["mallet", "Squeaky mallet", "", 0], ["pan", "Frying pan", "bonks", 10], ["baguette", "Stale baguette", "matches", 3], ["chicken", "Rubber chicken", "oops", 5],
	["lolly", "Giant lollipop", "missions", 5], ["fish", "Fresh fish", "bonks", 30], ["guitar", "Smashable guitar", "wins", 3], ["gold", "Golden mallet", "wins", 10]]
const WORDS := {"bonks": "bonks", "matches": "matches", "oops": "innocent people bonked", "missions": "secret missions", "wins": "wins"}
static var stats := {}
static var chosen := 0
static var _mesh := {}

static func load_all() -> void:
	var c := ConfigFile.new(); c.load(FILE)
	for k in ["matches", "wins", "bonks", "oops", "missions", "best", "crown"]: stats[k] = int(c.get_value("stats", k, 0))
	chosen = int(c.get_value("me", "hammer", 0))
	if not unlocked(chosen): chosen = 0
static func save() -> void:
	var c := ConfigFile.new()
	for k in stats: c.set_value("stats", k, stats[k])
	c.set_value("me", "hammer", chosen); c.save(FILE)
static func unlocked(i: int) -> bool: return i >= 0 and i < HAMMERS.size() and (HAMMERS[i][2] == "" or stats.get(HAMMERS[i][2], 0) >= HAMMERS[i][3])

## Adds a match's numbers. Returns the names of anything newly unlocked.
static func record(d: Dictionary) -> Array:
	var had := range(HAMMERS.size()).filter(unlocked)
	for k in d:
		if k == "best": stats.best = maxi(stats.get("best", 0), d[k])
		else: stats[k] = stats.get(k, 0) + int(d[k])
	save()
	return range(HAMMERS.size()).filter(func(i): return unlocked(i) and not i in had).map(func(i): return HAMMERS[i][1])

## Hangs from the hand, business end about 1.2 m down.
static func mesh(i: int) -> ArrayMesh:
	if _mesh.has(i): return _mesh[i]
	var b := Bag.new(); var side := Vector3(PI / 2, 0, 0)
	match HAMMERS[clampi(i, 0, HAMMERS.size() - 1)][0]:
		"mallet", "gold":
			var g: bool = HAMMERS[i][0] == "gold"
			b.cyl(Vector3(0, -0.75, 0), 0.04, 0.04, 0.8, Color("f2d49b") if not g else Color("fff1d6"), 8); b.cyl(Vector3(0, -1.2, 0), 0.24, 0.24, 0.62, Color("e8392c") if not g else Color("ffc928"), 14, side)
			for z in [-0.31, 0.31]: b.cyl(Vector3(0, -1.2, z), 0.27, 0.27, 0.09, Color("ffd23f") if not g else Color("fff0a8"), 14, side)
		"pan": b.cyl(Vector3(0, -0.72, 0), 0.05, 0.05, 0.6, Color("6b442c"), 8); b.cyl(Vector3(0, -1.32, 0), 0.42, 0.36, 0.12, Color("3a3843"), 20, side); b.cyl(Vector3(0, -1.32, -0.05), 0.34, 0.34, 0.06, Color("57545f"), 20, side)
		"baguette":
			b.pill(Vector3(0, -1.05, 0), 0.13, 1.35, Color("d99a4e"))
			for k in 5: b.box(Vector3(0, -0.6 - k * 0.22, -0.11), Vector3(0.17, 0.05, 0.06), Color("f6dcaa"), Vector3(0, 0, 0.5))
		"chicken":
			b.pill(Vector3(0, -0.75, 0), 0.07, 0.6, Color("ffd84a")); b.ball(Vector3(0, -1.2, 0), 0.26, Color("ffd84a"), Vector3(0.85, 1.25, 0.85)); b.ball(Vector3(0, -1.55, 0), 0.15, Color("ffd84a")); b.cyl(Vector3(0, -1.57, -0.18), 0.0, 0.07, 0.16, Color("f58a1f"), 6, Vector3(-PI / 2, 0, 0)); b.ball(Vector3(0, -1.7, 0.02), 0.08, Color("e8392c"), Vector3(0.5, 1, 1.4))
			for s in [-1, 1]: b.ball(Vector3(s * 0.08, -1.55, -0.12), 0.03, Color("1b1620"))
		"lolly":
			b.cyl(Vector3(0, -0.8, 0), 0.035, 0.035, 0.9, Color("fff6e6"), 8); b.cyl(Vector3(0, -1.45, 0), 0.4, 0.4, 0.12, Color("ff6fa8"), 24, side); b.cyl(Vector3(0, -1.45, 0), 0.28, 0.28, 0.14, Color("fff6e6"), 24, side); b.cyl(Vector3(0, -1.45, 0), 0.16, 0.16, 0.16, Color("ff6fa8"), 24, side)
		"fish":
			b.ball(Vector3(0, -1.05, 0), 0.24, Color("5fa8c9"), Vector3(0.65, 2.3, 1)); b.ball(Vector3(0, -1.1, -0.06), 0.2, Color("cfe8ee"), Vector3(0.68, 2.2, 0.9)); b.box(Vector3(0, -0.5, 0), Vector3(0.06, 0.3, 0.5), Color("3f7f9e")); b.box(Vector3(0, -1.0, 0.25), Vector3(0.05, 0.4, 0.2), Color("3f7f9e"), Vector3(0.3, 0, 0))
			for s in [-1, 1]: b.ball(Vector3(s * 0.12, -1.42, -0.06), 0.05, Color("1b1620"))
		"guitar":
			b.box(Vector3(0, -0.75, 0), Vector3(0.1, 0.8, 0.07), Color("6b442c")); b.box(Vector3(0, -0.33, 0), Vector3(0.17, 0.2, 0.07), Color("2a2127")); b.ball(Vector3(0, -1.2, 0), 0.26, Color("e8392c"), Vector3(1, 0.9, 0.35)); b.ball(Vector3(0, -1.5, 0), 0.34, Color("e8392c"), Vector3(1, 0.85, 0.35)); b.box(Vector3(0, -1.4, -0.11), Vector3(0.24, 0.34, 0.03), Color("fff6e6")); b.box(Vector3(0, -1.5, -0.13), Vector3(0.18, 0.04, 0.03), Color("2a2127"))
	_mesh[i] = b.commit(); return _mesh[i]
