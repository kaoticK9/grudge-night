extends RefCounted
## Hitlist's maps: one list of obstacles drives collisions, crowd pathfinding and the visuals.
## use("plaza") or use("museum") switches map; everything else works on whichever is in use.
## 2D positions are (x, z) in metres.
const Bag = preload("res://core/mesh_bag.gd")
const Museum = preload("res://games/hitlist/museum.gd")
const Fair = preload("res://games/hitlist/fairground.gd")
const NAMES := {"plaza": "The market", "museum": "The museum", "fair": "The fairground"}
const EDGE := 23.0
const DOOR_HALF := 1.5
const DOOR_DEPTH := 4.0
const WALK_R := 0.36
## Archways people walk in and out through: outside spot, and which way is in.
const DOORS := [[Vector2(-26, 0), Vector2(1, 0)], [Vector2(26, 0), Vector2(-1, 0)], [Vector2(0, 26), Vector2(0, -1)],
	[Vector2(-13, -26), Vector2(0, 1)], [Vector2(13, -26), Vector2(0, 1)]]
const STALLS := [[Vector2(-17, -11), 1], [Vector2(-17, -4.5), 1], [Vector2(-17, 5), 1], [Vector2(-17, 11.5), 1],
	[Vector2(-10.5, -11), -1], [Vector2(-10.5, -4.5), -1], [Vector2(-10.5, 5), -1], [Vector2(-10.5, 11.5), -1]]
const TABLES := [Vector2(10.5, 6), Vector2(14.7, 5.2), Vector2(19, 6.3), Vector2(11, 10.6), Vector2(15.3, 10), Vector2(19.4, 11), Vector2(10.2, 15.2), Vector2(14.6, 15), Vector2(18.8, 15.8)]
const TREES := [Vector2(9.5, -5), Vector2(16, -5), Vector2(9.5, -11.5), Vector2(16, -11.5), Vector2(-6, 18), Vector2(6, 18.5), Vector2(-20, 19), Vector2(-20.3, -19)]
const BENCHES := [[Vector2(0, 7.6), true], [Vector2(6.6, 0), false], [Vector2(-6, 0), false], [Vector2(12.7, -8.2), true]]

static var circles: Array = [] # [pos, radius, height]
static var boxes: Array = []   # [pos, half size, height]
static var grid: AStarGrid2D
static var spots: Array = []   # [pos, face toward, kind]
static var current := ""
static var _made := {}

static func use(map: String) -> void:
	if current == map: return
	current = map
	if not _made.has(map):
		circles = []; boxes = []; spots = []; grid = null
		if map in ["museum", "fair"]:
			var m: GDScript = Museum if map == "museum" else Fair
			m.obstacles(circles, boxes)
			_make_grid()
			for s in m.spots(): _spot(s[0], s[1], s[2])
		else: _plaza()
		_made[map] = [circles, boxes, grid, spots]
	circles = _made[map][0]; boxes = _made[map][1]; grid = _made[map][2]; spots = _made[map][3]

static func setup() -> void:
	if current == "": use("plaza")

static func _plaza() -> void:
	circles.append([Vector2.ZERO, 3.1, 1.0])
	boxes.append([Vector2(0, -19.6), Vector2(5.2, 2.2), 1.0])
	for s in STALLS: boxes.append([s[0], Vector2(0.9, 1.7), 2.9])
	for t in TABLES: circles.append([t, 0.75, 1.0])
	for t in TREES: boxes.append([t, Vector2(0.95, 0.95), 1.0])
	for b in BENCHES: boxes.append([b[0], Vector2(1.1, 0.35) if b[1] else Vector2(0.35, 1.1), 0.6])
	circles.append([Vector2(2, 14), 1.35, 3.4]) # news kiosk
	_make_grid()
	for i in 12:
		var a := i * TAU / 12
		_spot(Vector2(cos(a), sin(a)) * 4.3, Vector2.ZERO, "look")
	for s in STALLS:
		for z in [-1.0, 0.0, 1.0]:
			_spot(s[0] + Vector2(s[1] * 1.7, z), s[0] + Vector2(0, z), "shop")
	for x in range(-5, 6):
		for z in [-15.6, -14.3, -13.0]: _spot(Vector2(x * 1.15, z), Vector2(0, -20), "show")
	for t in TABLES:
		for i in 3:
			var a: float = i * TAU / 3 + t.x
			_spot(t + Vector2(cos(a), sin(a)) * 1.35, t, "chat")
	for k in 4: _spot(Vector2(2, 14) + Vector2.from_angle(k * PI / 2) * 2.1, Vector2(2, 14), "shop")
	for b in BENCHES: _spot(b[0] + (Vector2(0, 1) if b[1] else Vector2(1, 0)), b[0] * 0.5, "look")
	for x in [-20.5, -14, -4, 4, 8, 20.5]:
		for z in [-8, 2.2, 8.4, 20.5]: _spot(Vector2(x, z), Vector2(x, z) * 0.4, "stand")

static func _make_grid() -> void:
	grid = AStarGrid2D.new()
	grid.region = Rect2i(-27, -27, 55, 55)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for x in range(-27, 28):
		for z in range(-27, 28):
			if not is_open(Vector2(x, z), 0.5): grid.set_point_solid(Vector2i(x, z))

static func _spot(p: Vector2, f: Vector2, k: String) -> void:
	if is_open(p, 0.42): spots.append([p, f, k])

static func is_open(p: Vector2, r: float) -> bool:
	return push_out(p, r).distance_squared_to(p) < 0.0001

static func push_out(p: Vector2, r := WALK_R) -> Vector2:
	for c in circles:
		var d: Vector2 = p - c[0]
		var need: float = c[1] + r
		if d.length_squared() < need * need:
			p = c[0] + (d.normalized() if d.length_squared() > 0.0001 else Vector2.RIGHT) * need
	for b in boxes:
		var d: Vector2 = p - b[0]
		var near := d.clamp(-b[1], b[1])
		var o := d - near
		if o == Vector2.ZERO:
			var px: float = b[1].x - absf(d.x); var py: float = b[1].y - absf(d.y)
			if px < py: p.x = b[0].x + (b[1].x + r) * (1.0 if d.x >= 0 else -1.0)
			else: p.y = b[0].y + (b[1].y + r) * (1.0 if d.y >= 0 else -1.0)
		elif o.length_squared() < r * r: p = b[0] + near + o.normalized() * r
	return _bounds(p, r)

static func _bounds(p: Vector2, r: float) -> Vector2:
	var e := EDGE - r
	if absf(p.x) <= e and absf(p.y) <= e: return p
	for d in DOORS:
		var inward: Vector2 = d[1]
		var side := Vector2(inward.y, inward.x).abs()
		var off: float = (p - d[0]).dot(side)
		var depth: float = (p - d[0]).dot(inward)
		if absf(off) < DOOR_HALF and depth < 3.6 + r:
			off = clampf(off, -DOOR_HALF + r, DOOR_HALF - r)
			return d[0] + side * off + inward * maxf(depth, -0.6)
	return p.clamp(Vector2(-e, -e), Vector2(e, e))

## True if something tall (a wall, a stall, the kiosk) stands between two people.
static func blocked(a: Vector2, b: Vector2) -> bool:
	for i in range(1, 9):
		var q := a.lerp(b, i / 9.0)
		for c in circles:
			if c[2] > 2.0 and q.distance_squared_to(c[0]) < c[1] * c[1]: return true
		for x in boxes:
			if x[2] > 2.0 and absf(q.x - x[0].x) < x[1].x and absf(q.y - x[0].y) < x[1].y: return true
	return false

static func clear_line(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / 0.4) + 1
	for i in n + 1:
		if not is_open(a.lerp(b, float(i) / n), 0.42): return false
	return true

static func path(a: Vector2, b: Vector2) -> PackedVector2Array:
	if clear_line(a, b): return PackedVector2Array([b])
	var s := _open_cell(a); var e := _open_cell(b)
	var raw := grid.get_point_path(s, e)
	if raw.is_empty(): return PackedVector2Array([b])
	raw.append(b)
	var out := PackedVector2Array()
	var at := a; var i := 0
	while i < raw.size():
		var j := mini(raw.size() - 1, i + 9)
		while j > i and not clear_line(at, raw[j]): j -= 1
		out.append(raw[j]); at = raw[j]; i = j + 1
	return out

static func _open_cell(p: Vector2) -> Vector2i:
	var c := Vector2i(p.round()).clamp(Vector2i(-26, -26), Vector2i(26, 26))
	if not grid.is_point_solid(c): return c
	var best := c; var bd := INF
	for x in range(-3, 4):
		for z in range(-3, 4):
			var q := (c + Vector2i(x, z)).clamp(Vector2i(-26, -26), Vector2i(26, 26))
			var d := Vector2(q).distance_squared_to(p)
			if not grid.is_point_solid(q) and d < bd: bd = d; best = q
	return best

## Keeps the camera out of stalls, the kiosk and the walls.
static func camera_clear(from: Vector3, to: Vector3) -> Vector3:
	var n := 24
	var last := from
	for i in range(1, n + 1):
		var q := from.lerp(to, float(i) / n)
		var f := Vector2(q.x, q.z)
		if absf(f.x) > EDGE - 0.4 or absf(f.y) > EDGE - 0.4:
			if _bounds(f, 0.3).distance_to(f) > 0.05: return last
		for c in circles:
			if q.y < c[2] and f.distance_to(c[0]) < c[1] + 0.25: return last
		for b in boxes:
			var d: Vector2 = (f - b[0]).abs() - b[1]
			if q.y < b[2] and d.x < 0.25 and d.y < 0.25: return last
		last = q
	return to

# ------------------------------------------------------------------ looks
static func build(parent: Node3D, dusk: bool) -> void:
	setup()
	if current == "museum": Museum.build(parent, dusk); return
	if current == "fair": Fair.build(parent, dusk); return
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var b := Bag.new(); var glow := Bag.new()
	var stone := Color("dcb98e"); var stone2 := Color("cfa677"); var cream := Color("fbeccb"); var wood := Color("8a5836")
	b.box(Vector3(0, -0.1, 0), Vector3(56, 0.2, 56), Color("c99a6b"))
	# big soft paving pattern
	for x in range(-11, 12):
		for z in range(-11, 12):
			b.box(Vector3(x * 2.08, 0.005, z * 2.08), Vector3(1.98, 0.03, 1.98), (stone if (x + z) % 2 == 0 else stone2).lightened(rng.randf() * 0.07))
	for r in [[8.8, "c4683f"], [8.3, "eacb9d"], [5.2, "c4683f"], [4.8, "f0d6ac"]]:
		b.cyl(Vector3(0, 0.022 + (9.0 - r[0]) * 0.002, 0), r[0], r[0], 0.02, Color(r[1]), 48)
	# fountain
	b.cyl(Vector3(0, 0.35, 0), 3.1, 3.2, 0.7, Color("efe2cd"), 32)
	b.cyl(Vector3(0, 0.71, 0), 2.75, 2.75, 0.04, Color("3fb4c9"), 32)
	b.cyl(Vector3(0, 1.2, 0), 0.35, 0.6, 1.4, Color("efe2cd"), 14)
	b.cyl(Vector3(0, 1.95, 0), 1.4, 0.4, 0.35, Color("efe2cd"), 24)
	b.cyl(Vector3(0, 2.13, 0), 1.22, 1.22, 0.03, Color("59c8da"), 24)
	b.pill(Vector3(0, 2.75, 0), 0.24, 1.3, Color("e0a43a")); b.ball(Vector3(0, 3.55, 0), 0.34, Color("e0a43a"))
	b.box(Vector3(0.45, 3.1, 0), Vector3(0.7, 0.14, 0.14), Color("e0a43a"), Vector3(0, 0, 0.7))
	# stalls
	var awn := ["e23b2e", "2f7fc2", "f0a51e", "2f9a5b", "8c4bb0", "e2577f", "17a398", "e23b2e"]
	for i in STALLS.size():
		var p := Vector3(STALLS[i][0].x, 0, STALLS[i][0].y); var f: float = STALLS[i][1]
		b.box(p + Vector3(0, 0.48, 0), Vector3(1.7, 0.96, 3.3), wood)
		b.box(p + Vector3(f * 0.1, 0.99, 0), Vector3(1.9, 0.08, 3.5), Color("b47a4c"))
		for k in range(-2, 3): # goods
			var goods := Color.from_hsv(fposmod(i * 0.137 + k * 0.045, 1.0), 0.7, 0.92)
			b.box(p + Vector3(f * 0.35, 1.08, k * 0.64), Vector3(0.8, 0.14, 0.54), Color("6d4429"))
			for g in 5: b.ball(p + Vector3(f * (0.12 + 0.13 * (g % 4)), 1.19, k * 0.64 + (g % 3 - 1) * 0.15), 0.1, goods.lightened(rng.randf() * 0.2), Vector3.ONE, 6)
		for x in [-0.8, 0.8]:
			for z in [-1.6, 1.6]: b.cyl(p + Vector3(x, 1.45, z), 0.045, 0.045, 2.9, Color("f4e3c4"), 6)
		for k in 7:
			var col := Color(awn[i]) if k % 2 == 0 else cream
			b.box(p + Vector3(f * 0.15, 2.72, (k - 3) * 0.52), Vector3(2.5, 0.07, 0.52), col, Vector3(0, 0, -f * 0.2))
			b.cyl(p + Vector3(f * 1.37, 2.4, (k - 3) * 0.52), 0.26, 0.26, 0.05, col, 10, Vector3(0, 0, PI / 2))
	# stage
	b.box(Vector3(0, 0.5, -19.6), Vector3(10.4, 1.0, 4.4), Color("7a3b2c")); b.box(Vector3(0, 1.02, -19.6), Vector3(10.6, 0.06, 4.6), Color("b9764a"))
	for k in 14: b.box(Vector3((k - 6.5) * 0.76, 3.1, -21.7), Vector3(0.7, 4.2, 0.25 if k % 2 else 0.4), Color("c22f2c") if k % 2 else Color("d63e35"))
	for x in [-5.2, 5.2]: b.box(Vector3(x, 2.8, -21.4), Vector3(0.5, 5.6, 0.7), Color("e9b949"))
	b.box(Vector3(0, 5.5, -21.4), Vector3(11.4, 0.9, 0.8), Color("e9b949"))
	for k in 12: glow.ball(Vector3((k - 5.5) * 0.92, 5.5, -20.95), 0.13, Color("fff2c0"), Vector3.ONE, 8)
	# cafe
	for i in TABLES.size():
		var p := Vector3(TABLES[i].x, 0, TABLES[i].y)
		b.cyl(p + Vector3(0, 0.42, 0), 0.06, 0.2, 0.84, Color("5a4a48"), 8); b.cyl(p + Vector3(0, 0.86, 0), 0.75, 0.75, 0.06, Color("fff6e6"), 20)
		b.cyl(p + Vector3(0, 1.8, 0), 0.04, 0.04, 2.0, Color("f4e3c4"), 6)
		for k in 8:
			var a := k * TAU / 8
			b.box(p + Vector3(cos(a) * 0.72, 2.78, sin(a) * 0.72), Vector3(1.5, 0.05, 1.16 * 0.8), Color(["e2577f", "f0a51e", "17a398"][i % 3]) if k % 2 == 0 else cream, Vector3(0, -a, 0) + Vector3(0, 0, -0.2))
		b.cyl(p + Vector3(0.2, 0.94, 0.15), 0.07, 0.05, 0.1, Color("e23b2e"), 8); b.cyl(p + Vector3(-0.25, 0.94, -0.1), 0.07, 0.05, 0.1, Color("2f7fc2"), 8)
	# trees in planters
	for t in TREES:
		var p := Vector3(t.x, 0, t.y)
		b.box(p + Vector3(0, 0.3, 0), Vector3(1.9, 0.6, 1.9), Color("c4683f")); b.box(p + Vector3(0, 0.6, 0), Vector3(1.6, 0.06, 1.6), Color("5a3a28"))
		b.cyl(p + Vector3(0, 1.7, 0), 0.12, 0.2, 2.3, Color("74492e"), 8)
		for k in 6:
			var a: float = k * TAU / 6 + t.x
			b.ball(p + Vector3(cos(a) * 0.75, 3.3 + (k % 3) * 0.35, sin(a) * 0.75), 0.85 + rng.randf() * 0.2, Color("4f9d4a").lightened(rng.randf() * 0.18), Vector3.ONE, 10)
			b.ball(p + Vector3(cos(a) * 1.15, 3.1 + (k % 3) * 0.5, sin(a) * 1.15), 0.12, Color("f58a1f"), Vector3.ONE, 6)
		b.ball(p + Vector3(0, 4.3, 0), 0.95, Color("6bb757"), Vector3.ONE, 10)
	for q in BENCHES:
		var p := Vector3(q[0].x, 0, q[0].y); var sz := Vector3(2.2, 0.1, 0.6) if q[1] else Vector3(0.6, 0.1, 2.2)
		b.box(p + Vector3(0, 0.5, 0), sz, wood); b.box(p + Vector3(0, 0.24, 0), sz * Vector3(0.7, 4.4, 0.7), Color("5a4a48"))
	# kiosk
	b.cyl(Vector3(2, 1.3, 14), 1.25, 1.3, 2.6, Color("2f6f63"), 10); b.cyl(Vector3(2, 2.75, 14), 1.65, 1.65, 0.14, Color("e9b949"), 10)
	b.cyl(Vector3(2, 3.4, 14), 0.05, 1.5, 1.2, Color("2f6f63"), 10); b.ball(Vector3(2, 4.05, 14), 0.16, Color("e9b949"))
	for k in 10:
		var a := k * TAU / 10 + 0.31
		b.box(Vector3(2 + cos(a) * 1.25, 1.5, 14 + sin(a) * 1.25), Vector3(0.05, 0.8, 0.55), Color.from_hsv(k * 0.1, 0.5, 0.95), Vector3(0, -a, 0))
	_buildings(b, glow, rng)
	# strings of lamps from the fountain to the walls
	for k in 10:
		var a := k * TAU / 10 + 0.2
		var end := Vector3(cos(a), 0, sin(a)) * 23.0 / maxf(absf(cos(a)), absf(sin(a))) + Vector3(0, 6.4, 0)
		var start := Vector3(0, 6.2, 0)
		var prev := start
		for s in range(1, 15):
			var u := s / 14.0
			var q := start.lerp(end, u) - Vector3(0, sin(u * PI) * 1.4, 0)
			var mid := (prev + q) / 2
			var tr := Transform3D(Basis.looking_at(q - prev), mid)
			var m := BoxMesh.new(); m.size = Vector3(0.03, 0.03, prev.distance_to(q)); b.add(m, tr, Color("54403c"))
			glow.ball(q - Vector3(0, 0.14, 0), 0.12, Color(["ffe9a8", "ffc36b", "ff9d7a"][s % 3]), Vector3.ONE, 6)
			prev = q
	b.cyl(Vector3(0, 4.9, 0), 0.05, 0.05, 2.8, Color("e0a43a"), 6)
	var mi := MeshInstance3D.new(); mi.mesh = b.commit(); parent.add_child(mi)
	var gm := StandardMaterial3D.new(); gm.vertex_color_use_as_albedo = true; gm.vertex_color_is_srgb = true
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var gi := MeshInstance3D.new(); gi.mesh = glow.commit(); gi.material_override = gm; gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; parent.add_child(gi)
	_light(parent, dusk)

static func _buildings(b: Bag, glow: Bag, rng: RandomNumberGenerator) -> void:
	var cols := ["f3c178", "ee9d73", "f7e0b4", "e88570", "f2b48a", "d9d2a6", "e7a3a0", "9fc7bd"]
	for side in 4:
		var rot := side * PI / 2
		var bs := Basis(Vector3.UP, rot)
		var doors := []
		for d in DOORS: # doors along this wall, in wall coordinates
			var out := Vector3(-d[1].x, 0, -d[1].y)
			if out.dot(bs * Vector3(0, 0, -1)) > 0.9: doors.append(Vector3(d[0].x, 0, d[0].y).dot(bs * Vector3.RIGHT))
		var x := -28.0; var i := 0
		while x < 28.0:
			var w := 7.0
			var h := 8.0 + rng.randf() * 4.0
			var col := Color(cols[(i * 3 + side * 2) % cols.size()])
			var parts := [[x, x + w]]
			for dx in doors:
				var next := []
				for q in parts:
					if dx + 1.5 > q[0] and dx - 1.5 < q[1]:
						if dx - 1.5 > q[0]: next.append([q[0], dx - 1.5])
						if dx + 1.5 < q[1]: next.append([dx + 1.5, q[1]])
					else: next.append(q)
				parts = next
			for q in parts: _wb(b, bs, Vector3((q[0] + q[1]) / 2, 1.6, -26), Vector3(q[1] - q[0], 3.2, 6), col)
			_wb(b, bs, Vector3(x + w / 2, 3.2 + (h - 3.2) / 2, -26), Vector3(w, h - 3.2, 6), col)
			_wb(b, bs, Vector3(x + w / 2, h + 0.15, -25.8), Vector3(w + 0.3, 0.35, 6.4), col.darkened(0.25))
			_wb(b, bs, Vector3(x + w / 2, 3.45, -22.95), Vector3(w, 0.16, 0.2), Color("fbeccb"))
			var shutter := Color(["2f7f78", "3f6fa8", "7d9a4a", "a8483a"][(i + side) % 4])
			for wx in [1.5, 3.5, 5.5]:
				for wy in [4.9, 7.4]:
					if wy + 1.0 > h: continue
					var p := Vector3(x + wx, wy, -22.97)
					var lit := rng.randf() < 0.35
					var g := Color("ffdf94") if lit else Color("4b5a6b")
					(glow if lit else b).add(_bm(Vector3(0.8, 1.3, 0.06)), Transform3D(bs, bs * p), g)
					for s in [-1, 1]: _wb(b, bs, p + Vector3(s * 0.62, 0, 0.03), Vector3(0.4, 1.4, 0.08), shutter)
					_wb(b, bs, p + Vector3(0, -0.76, 0.1), Vector3(1.1, 0.12, 0.3), Color("fbeccb"))
			x += w; i += 1
		for dx in doors:
			for s in [-1, 1]: _wb(b, bs, Vector3(dx + s * 1.62, 1.6, -22.9), Vector3(0.3, 3.2, 0.4), Color("fbeccb"))
			_wb(b, bs, Vector3(dx, 3.15, -22.9), Vector3(3.6, 0.5, 0.45), Color("fbeccb"))
			_wb(b, bs, Vector3(dx, 1.5, -28.0), Vector3(3.4, 3.4, 0.2), Color("2a1f2b"))
			_wb(b, bs, Vector3(dx, 0.02, -26), Vector3(3.0, 0.06, 6), Color("8d6a50"))

static func _bm(s: Vector3) -> BoxMesh:
	var m := BoxMesh.new(); m.size = s; return m
static func _wb(b: Bag, bs: Basis, p: Vector3, s: Vector3, c: Color) -> void:
	b.add(_bm(s), Transform3D(bs, bs * p), c)

static func _light(parent: Node3D, dusk: bool) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-24 if dusk else -48), deg_to_rad(-38), 0)
	sun.light_color = Color("ffb58c") if dusk else Color("fff0d2")
	sun.light_energy = 0.6 if dusk else 0.72
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_opacity = 0.8
	parent.add_child(sun)
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("35306b") if dusk else Color("4aa3df")
	sky.sky_horizon_color = Color("ff9e78") if dusk else Color("fbe6c4")
	sky.ground_horizon_color = sky.sky_horizon_color
	sky.ground_bottom_color = Color("8a5f4c")
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new(); e.sky.sky_material = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("8f9cf0") if dusk else Color("cfe0ff")
	e.ambient_light_energy = 0.62 if dusk else 0.4
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new(); we.environment = e; parent.add_child(we)
	if dusk:
		for p in [Vector3(-13.7, 4, -7), Vector3(-13.7, 4, 8), Vector3(0, 5, -15), Vector3(15, 4, 10), Vector3(0, 5, 5), Vector3(13, 4, -9)]:
			var o := OmniLight3D.new(); o.position = p; o.light_color = Color("ffc27a"); o.omni_range = 13; o.light_energy = 1.6; parent.add_child(o)
