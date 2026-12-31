extends RefCounted
## King Thief's arenas and movement. An arena is a 13x13 grid of floating tiles; digits are
## heights, dots are holes. The same step() moves players on their own PC and bots on the host.
const Bag = preload("res://core/mesh_bag.gd")
const N := 13
const S := 2.4
const LEVEL := 1.1
const R := 0.42
const VOID := -100.0
const MAPS := [
	{"name": "The Keep", "line": "High ground in the middle, trouble on every side.", "rows": [
		"....00000....", "..000000000..", ".00100000100.", ".00000000000.", "0000011100000", "0000112110000", "0100122210010",
		"0000112110000", "0000011100000", ".00000000000.", ".00100000100.", "..000000000..", "....00000...."]},
	{"name": "Stepping Stones", "line": "Mind the gaps. All of them.", "rows": [
		"..000...000..", ".00000.00000.", ".00100000100.", ".00000.00000.", "..00..0..00..", "...0.111.0...", "..0.01210.0..",
		"...0.111.0...", "..00..0..00..", ".00000.00000.", ".00100000100.", ".00000.00000.", "..000...000.."]},
	{"name": "The Moat", "line": "Somebody dug a hole in the middle and put the crown in it.", "rows": [
		"...0000000...", "..001111100..", ".00100000100.", "0010000000100", "01000...00010", "0100..0..0010", "0100.010.0010",
		"0100..0..0010", "01000...00010", "0010000000100", ".00100000100.", "..001111100..", "...0000000..."]},
]
var base: Array = []   # height of every tile, VOID for holes
var gone := {}         # tile -> true while it has dropped away
var map := 0

func load_map(i: int) -> void:
	map = i; base.clear(); gone.clear()
	for row in MAPS[i].rows:
		for c in row: base.append(VOID if c == "." else int(c) * LEVEL)

static func tile_of(x: float, z: float) -> int:
	var i := floori(x / S + N * 0.5); var j := floori(z / S + N * 0.5)
	return -1 if i < 0 or j < 0 or i >= N or j >= N else j * N + i
static func centre(t: int) -> Vector3: return Vector3((t % N - N / 2) * S, 0, (t / N - N / 2) * S)

func height(t: int) -> float: return VOID if t < 0 or gone.has(t) else base[t]
func at(x: float, z: float) -> float: return height(tile_of(x, z))
func top(t: int) -> Vector3: var c := centre(t); c.y = base[t]; return c
func solid_tiles() -> Array: return range(N * N).filter(func(t): return height(t) > VOID)

static func body(p: Vector3) -> Dictionary: return {"p": p, "v": Vector3.ZERO, "ground": true, "air": 0.0, "reel": 0.0, "landed": false}

## wish: where they're steering (length 0..1). rule: "", "ice", "moon"... Moves b in place.
func step(b: Dictionary, wish: Vector2, jump: bool, slow: float, rule: String, wind: Vector2, dt: float) -> void:
	b.landed = false
	b.reel = maxf(0.0, b.reel - dt)
	var grip := 6.0 if rule == "ice" else 48.0
	if not b.ground: grip = 20.0
	if b.reel > 0.0: grip = 5.0
	var flat := Vector2(b.v.x, b.v.z).move_toward(wish * 6.6 * slow, grip * dt)
	b.v.x = flat.x; b.v.z = flat.y
	b.air = 0.0 if b.ground else b.air + dt
	if jump and b.air < 0.1 and b.v.y <= 0.1:
		b.v.y = 7.4 if rule == "moon" else 9.4
		b.ground = false; b.air = 1.0
	b.v.y -= (8.5 if rule == "moon" else 23.0) * dt
	var p: Vector3 = b.p
	p.x = _slide(p, Vector2((b.v.x + wind.x) * dt, 0)).x
	p.z = _slide(p, Vector2(0, (b.v.z + wind.y) * dt)).z
	p.y += b.v.y * dt
	var floor_y := under(p)
	if b.v.y <= 0.0 and p.y <= floor_y and p.y > floor_y - 0.9:
		b.landed = not b.ground
		p.y = floor_y; b.v.y = 0.0; b.ground = true
	elif p.y > floor_y + 0.05: b.ground = false
	b.p = p

func under(p: Vector3) -> float:
	var h := VOID
	for o in [Vector2.ZERO, Vector2(R, 0), Vector2(-R, 0), Vector2(0, R), Vector2(0, -R)]:
		var q := at(p.x + o.x * 0.7, p.z + o.y * 0.7)
		if q <= p.y + 0.4: h = maxf(h, q)
	return h

func _slide(p: Vector3, d: Vector2) -> Vector3:
	var to := Vector3(p.x + d.x, p.y, p.z + d.y)
	var ahead := Vector2(signf(d.x), signf(d.y)) * R
	var side := Vector2(ahead.y, ahead.x) * 0.7
	for k in [-1.0, 0.0, 1.0]:
		if at(to.x + ahead.x + side.x * k, to.z + ahead.y + side.y * k) > p.y + 0.4: return p
	return to

# ------------------------------------------------------------------ bots
var _nav := AStar2D.new()
func build_nav() -> void:
	_nav.clear()
	for t in solid_tiles(): _nav.add_point(t, Vector2(t % N, t / N), 1.0 + (0.6 if t % N in [0, 12] else 0.0))
	for t in _nav.get_point_ids():
		var x: int = t % N; var y: int = t / N
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			for hop in [1, 2]:
				var q: Vector2i = Vector2i(x, y) + d * int(hop)
				if q.x < 0 or q.y < 0 or q.x >= N or q.y >= N: break
				var u: int = q.y * N + q.x
				if _nav.has_point(u):
					if base[u] - base[t] < LEVEL * 1.5: _nav.connect_points(t, u, false)
					break
func route(a: Vector3, b: Vector3) -> Array:
	if _nav.get_point_count() == 0: return []
	return Array(_nav.get_id_path(_near(a), _near(b)))
func _near(p: Vector3) -> int: return _nav.get_closest_point(Vector2(p.x / S + N / 2, p.z / S + N / 2))

# ------------------------------------------------------------------ hazards everyone can work out for themselves
const BAR_IN := 6.8
const BAR_OUT := 17.0
const BAR_Y := 0.62
static func bar_angle(age: float) -> float: return age * 1.05 + age * age * 0.028
## Shove from the sweeping bars, or zero.
static func bar_hit(p: Vector3, age: float) -> Vector3:
	if p.y > BAR_Y + 0.4 or p.y < -0.5: return Vector3.ZERO
	for k in 2:
		var d := Vector2.from_angle(bar_angle(age) + k * PI)
		var f := Vector2(p.x, p.z)
		var along := f.dot(d)
		if along > BAR_IN and along < BAR_OUT and absf(f.dot(d.orthogonal())) < 0.72:
			var push := -d.orthogonal() * 9.5 + d * 2.0
			return Vector3(push.x, 7.0, push.y)
	return Vector3.ZERO
static func ball_at(b: Array, age: float) -> Vector3: return b[0] + b[1] * age
static func ball_hit(p: Vector3, b: Array, age: float) -> Vector3:
	var q := ball_at(b, age)
	if q.distance_to(p + Vector3(0, 0.9, 0)) > 1.45: return Vector3.ZERO
	var v: Vector3 = b[1].normalized() * 11.0
	return Vector3(v.x, 6.5, v.z)

# ------------------------------------------------------------------ looks
static func tile_mesh(h: float, t: int) -> ArrayMesh:
	var b := Bag.new()
	var lvl := roundi(h / LEVEL)
	var top_col := Color(["8cc45c", "e3cda5", "ea9fb0"][clampi(lvl, 0, 2)])
	if (t % N + t / N) % 2: top_col = top_col.darkened(0.07)
	b.box(Vector3(0, -0.11, 0), Vector3(S - 0.05, 0.22, S - 0.05), top_col)
	b.box(Vector3(0, -0.75 - h * 0.5, 0), Vector3(S - 0.12, 1.1 + h, S - 0.12), Color("b98f74") if lvl == 0 else Color("cdb79c"))
	b.cyl(Vector3(0, -1.9 - h, 0), S * 0.62, 0.25, 1.3, Color("93705f"), 5, Vector3(0, t * 0.7, 0))
	if lvl == 0 and t % 5 == 0:
		for k in 3: b.ball(Vector3(cos(t + k * 2.1) * 0.8, 0.05, sin(t * 1.7 + k * 2.1) * 0.8), 0.09, Color(["fff1d6", "ff8fa8", "ffd23f"][k]), Vector3.ONE, 6)
	return b.commit()

static func crown_mesh() -> ArrayMesh:
	var b := Bag.new(); var gold := Color("ffc928")
	b.cyl(Vector3(0, 0.1, 0), 0.36, 0.32, 0.2, gold, 16)
	for i in 6:
		var a := i * TAU / 6; var q := Vector3(cos(a) * 0.33, 0.32, sin(a) * 0.33)
		b.cyl(q, 0.0, 0.12, 0.3, gold, 6); b.ball(q + Vector3(0, 0.17, 0), 0.055, Color("fff6c8"), Vector3.ONE, 6)
		b.ball(Vector3(cos(a + 0.5) * 0.35, 0.1, sin(a + 0.5) * 0.35), 0.055, Color(["f0442e", "3d8bff", "27c281"][i % 3]), Vector3.ONE, 6)
	return b.commit()

static func scenery(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	var b := Bag.new()
	for i in 26: # clouds, well below and around
		var a := rng.randf() * TAU; var r := rng.randf_range(24, 70); var c := Vector3(cos(a) * r, rng.randf_range(-22, -7), sin(a) * r)
		for k in 5: b.ball(c + Vector3((k - 2) * 2.6, sin(k * 1.9) * 0.8, rng.randf_range(-1.5, 1.5)), rng.randf_range(2.0, 3.6), Color("fff6f0").darkened(rng.randf() * 0.05), Vector3(1.2, 0.62, 1), 12)
	for i in 7: # far-off floating islands with little towers
		var a := i * TAU / 7 + 0.3; var c := Vector3(cos(a) * 46, rng.randf_range(-7, 6), sin(a) * 46)
		b.cyl(c, 5.0, 0.6, 7.0, Color("a77f6c"), 7); b.cyl(c + Vector3(0, 3.6, 0), 5.1, 5.0, 0.6, Color("9ccf6a"), 7)
		b.cyl(c + Vector3(0, 7, 0), 1.3, 1.5, 6.5, Color("f3e3cb"), 10); b.cyl(c + Vector3(0, 11.4, 0), 0.0, 2.0, 2.8, Color(["f0442e", "3d8bff", "27c281", "ffc21a"][i % 4]), 10)
		b.box(c + Vector3(0.7, 13.2, 0), Vector3(1.4, 0.7, 0.06), Color("fff1d6"))
	var m := MeshInstance3D.new(); m.mesh = b.commit(); m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; parent.add_child(m)
	var sun := DirectionalLight3D.new(); sun.rotation = Vector3(-0.95, 0.7, 0); sun.light_color = Color("fff0dc"); sun.light_energy = 0.55
	sun.shadow_enabled = true; sun.directional_shadow_max_distance = 60.0; sun.shadow_opacity = 0.75; parent.add_child(sun)
	var sky := ProceduralSkyMaterial.new(); sky.sky_top_color = Color("6f8fe8"); sky.sky_horizon_color = Color("ffd9d2"); sky.ground_horizon_color = Color("ffd9d2"); sky.ground_bottom_color = Color("b9a5e6")
	var e := Environment.new(); e.background_mode = Environment.BG_SKY; e.sky = Sky.new(); e.sky.sky_material = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color("d9d6ff"); e.ambient_light_energy = 0.4
	var w := WorldEnvironment.new(); w.environment = e; parent.add_child(w)
