extends RefCounted
## The museum: a great hall with a dinosaur, four galleries, and marble people who aren't people.
const Bag = preload("res://core/mesh_bag.gd")
const WALL := 4.6
## [centre, half size]. Two broken cross-walls split the corners into galleries.
const WALLS := [
	[Vector2(-8.5, -10.5), Vector2(0.3, 3.0)], [Vector2(-8.5, -19), Vector2(0.3, 1.8)], [Vector2(-13.6, -7.5), Vector2(3.0, 0.3)], [Vector2(-21, -7.5), Vector2(1.8, 0.3)],
	[Vector2(8.5, -10.5), Vector2(0.3, 3.0)], [Vector2(8.5, -19), Vector2(0.3, 1.8)], [Vector2(13.6, -7.5), Vector2(3.0, 0.3)], [Vector2(21, -7.5), Vector2(1.8, 0.3)],
	[Vector2(-8.5, 10.5), Vector2(0.3, 3.0)], [Vector2(-8.5, 20), Vector2(0.3, 2.6)], [Vector2(-13.6, 7.5), Vector2(3.0, 0.3)], [Vector2(-21, 7.5), Vector2(1.8, 0.3)],
	[Vector2(8.5, 10.5), Vector2(0.3, 3.0)], [Vector2(8.5, 20), Vector2(0.3, 2.6)], [Vector2(13.6, 7.5), Vector2(3.0, 0.3)], [Vector2(21, 7.5), Vector2(1.8, 0.3)]]
const STATUES := [Vector2(-20.5, -13), Vector2(-15, -20.5), Vector2(-12, -12.5), Vector2(-19, -18.5), Vector2(-6, 5.8), Vector2(6, 5.8), Vector2(-6, -6.2), Vector2(6, -6.2)]
const CASES := [Vector2(13, -12.5), Vector2(18.5, -12.5), Vector2(13, -18), Vector2(18.5, -18), Vector2(-15.5, 1.8), Vector2(15.5, 1.8)]
const VASES := [Vector2(-13, 12), Vector2(-18.5, 12.5), Vector2(-13, 18), Vector2(-18.5, 18.5), Vector2(-15.8, 15.2)]
const SHOP := [[Vector2(14, 14), Vector2(1.9, 0.7)], [Vector2(14, 18.5), Vector2(1.9, 0.7)], [Vector2(20.3, 15), Vector2(0.7, 2.0)]]
const BENCHES := [[Vector2(0, 7.4), true], [Vector2(-13.8, 0), false], [Vector2(13.8, -2), false], [Vector2(0, 15), true]]

static func obstacles(circles: Array, boxes: Array) -> void:
	boxes.append([Vector2(0, 0), Vector2(5.0, 1.9), 0.8])     # dinosaur plinth
	boxes.append([Vector2(0, -19.6), Vector2(5.2, 2.2), 1.0]) # unveiling platform
	for w in WALLS: boxes.append([w[0], w[1], WALL])
	for s in STATUES: boxes.append([s, Vector2(0.55, 0.55), 1.0])
	for c in CASES: boxes.append([c, Vector2(0.9, 0.9), 1.0])
	for v in VASES: circles.append([v, 0.62, 1.0])
	for s in SHOP: boxes.append([s[0], s[1], 1.0])
	for b in BENCHES: boxes.append([b[0], Vector2(1.1, 0.35) if b[1] else Vector2(0.35, 1.1), 0.6])
	circles.append([Vector2(0, 18.6), 1.6, 1.1]) # ticket desk

static func spots() -> Array:
	var o := []
	for x in range(-5, 6, 2):
		for s in [-1, 1]: o.append([Vector2(x, s * 3.4), Vector2(x * 0.8, 0), "look"])
	for x in range(-5, 6):
		for z in [-15.6, -14.3, -13.0]: o.append([Vector2(x * 1.15, z), Vector2(0, -20), "show"])
	for q in [[STATUES, 1.6], [CASES, 1.9], [VASES, 1.6]]:
		for c in q[0]:
			for k in 3: o.append([c + Vector2.from_angle(k * TAU / 3 + c.x) * q[1], c, "look"])
	for z in [-19, -15, -11]: # paintings on the outer walls
		o.append([Vector2(21.4, z), Vector2(23, z), "look"]); o.append([Vector2(-21.4, z + 1), Vector2(-23, z + 1), "look"])
	for z in [11, 15, 19]: o.append([Vector2(-21.4, z), Vector2(-23, z), "look"])
	for x in [-18, -12, 12, 18]: o.append([Vector2(x, 21.4), Vector2(x, 23), "look"])
	for x in [12.6, 14, 15.4]:
		for z in [12.6, 15.4, 17.1, 19.9]: o.append([Vector2(x, z), Vector2(x, 14 if z < 16 else 18.5), "shop"])
	for k in 6: o.append([Vector2(0, 18.6) + Vector2.from_angle(k * TAU / 6) * 2.4, Vector2(0, 18.6), "chat"])
	for b in BENCHES: o.append([b[0] + (Vector2(0, 1) if b[1] else Vector2(1, 0)), b[0] * 0.5, "chat"])
	for p in [Vector2(-18, -3), Vector2(-18, 4), Vector2(18, -4), Vector2(18, 4), Vector2(-3, 11), Vector2(4, 11), Vector2(-11, 3), Vector2(11, -3), Vector2(11, 4)]: o.append([p, p * 0.4, "stand"])
	return o

# ------------------------------------------------------------------ looks
static func _bones(b: Bag) -> void:
	var c := Color("f3e6cb"); var y := 2.9
	b.box(Vector3(0, 0.4, 0), Vector3(10, 0.8, 3.8), Color("3a2c33")); b.box(Vector3(0, 0.82, 0), Vector3(9.7, 0.06, 3.5), Color("c9a877"))
	for i in 15: # spine from tail to neck
		var u := i / 14.0; var x := lerpf(-4.6, 2.6, u); var h := y - pow(absf(u - 0.62) * 1.7, 2.0) * 0.9
		b.ball(Vector3(x, h, 0), lerpf(0.09, 0.24, minf(1, u * 1.5)), c, Vector3.ONE, 8); b.cyl(Vector3(x, h + 0.25, 0), 0.02, 0.07, 0.35 * minf(1, u * 1.6), c, 5)
	for i in 6: # ribs
		var x := -0.4 + i * 0.42
		for s in [-1, 1]:
			b.pill(Vector3(x, y - 0.45, s * 0.42), 0.055, 0.95, c, Vector3(s * 0.75, 0, 0)); b.pill(Vector3(x, y - 1.05, s * 0.5), 0.05, 0.6, c, Vector3(-s * 0.35, 0, 0))
	for s in [-1, 1]:
		b.pill(Vector3(-0.7, 2.15, s * 0.5), 0.14, 1.3, c, Vector3(0, 0, -0.45)); b.pill(Vector3(-0.75, 1.35, s * 0.55), 0.1, 1.15, c, Vector3(0, 0, 0.4)); b.box(Vector3(-0.75, 0.92, s * 0.55), Vector3(0.75, 0.12, 0.35), c)
		b.pill(Vector3(2.2, 2.2, s * 0.4), 0.06, 0.55, c, Vector3(0, 0, 0.7))
	for i in 4: b.ball(Vector3(2.8 + i * 0.25, 2.95 + i * 0.25, 0), 0.19, c, Vector3.ONE, 8)
	b.box(Vector3(4.2, 4.0, 0), Vector3(1.3, 0.5, 0.65), c, Vector3(0, 0, -0.12)); b.ball(Vector3(3.65, 4.05, 0), 0.44, c, Vector3(1, 0.9, 0.85), 10); b.box(Vector3(4.15, 3.5, 0), Vector3(1.15, 0.16, 0.55), c, Vector3(0, 0, -0.38))
	for i in 5:
		for s in [-1, 1]: b.cyl(Vector3(3.95 + i * 0.2, 3.7 - i * 0.02, s * 0.28), 0.06, 0.0, 0.22, Color("ffffff"), 5)
	for s in [-1, 1]: b.ball(Vector3(3.95, 4.12, s * 0.33), 0.12, Color("2a1f2b"), Vector3.ONE, 8)
	for x in [-3.0, 0.6]: b.cyl(Vector3(x, 1.8, 0), 0.03, 0.03, 2.0, Color("5a4a48"), 6)

static func _statue(b: Bag, p: Vector2, i: int) -> void:
	# the same proportions as a real guest, so a glance isn't enough
	var c := Color("d9dbe4"); var o := Vector3(p.x, 0.95, p.y); var f := 1.0 if p.y < 0 else -1.0
	b.box(Vector3(p.x, 0.47, p.y), Vector3(1.1, 0.95, 1.1), Color("8f8797")); b.box(Vector3(p.x, 0.93, p.y), Vector3(1.2, 0.08, 1.2), Color("a79fb0"))
	for s in [-1, 1]: b.cyl(o + Vector3(s * 0.15, 0.25, 0), 0.1, 0.1, 0.5, c, 8)
	b.cyl(o + Vector3(0, 0.78, 0), 0.23, 0.36, 0.62, c, 14); b.ball(o + Vector3(0, 1.08, 0), 0.232, c, Vector3(1, 0.6, 1), 12); b.ball(o + Vector3(0, 1.46, 0), 0.29, c, Vector3.ONE, 14); b.ball(o + Vector3(0, 1.42, f * 0.29), 0.045, c)
	var up := i % 3
	b.pill(o + Vector3(-0.34, 0.9 if up != 0 else 1.35, 0), 0.075, 0.42, c, Vector3(0, 0, -0.2 if up != 0 else 0.5)); b.pill(o + Vector3(0.34, 0.9 if up != 1 else 1.35, 0), 0.075, 0.42, c, Vector3(0, 0, 0.2 if up != 1 else -0.5))
	match i % 4:
		0: b.cyl(o + Vector3(0, 1.8, 0), 0.24, 0.24, 0.34, c, 12); b.cyl(o + Vector3(0, 1.64, 0), 0.4, 0.4, 0.05, c, 14)
		1: b.cyl(o + Vector3(0, 1.92, 0), 0.02, 0.26, 0.6, c, 12)
		2: b.ball(o + Vector3(0, 1.62, 0), 0.36, c, Vector3(1, 0.5, 1), 12)
		3: b.ball(o + Vector3(0, 1.66, 0.04), 0.4, c, Vector3(1, 0.9, 1), 12)

static func _painting(b: Bag, at: Vector3, face: float, i: int) -> void:
	var bs := Basis(Vector3.UP, face); var w := 2.0 + (i % 3) * 0.5; var h := 1.5 + (i % 2) * 0.4
	var put := func(off: Vector3, size: Vector3, c: Color): var m := BoxMesh.new(); m.size = size; b.add(m, Transform3D(bs, at + bs * off), c)
	put.call(Vector3.ZERO, Vector3(w + 0.24, h + 0.24, 0.08), Color("d9a441")); put.call(Vector3(0, 0, 0.03), Vector3(w, h, 0.08), Color.from_hsv(fposmod(i * 0.23, 1), 0.35, 0.95))
	for k in 5: # our own bold shapes
		var c := Color.from_hsv(fposmod(i * 0.23 + k * 0.17 + 0.3, 1), 0.7, 0.85); var x := (fposmod(i * 0.37 + k * 0.29, 1) - 0.5) * w * 0.7; var y := (fposmod(i * 0.53 + k * 0.41, 1) - 0.5) * h * 0.65
		put.call(Vector3(x, y, 0.06 + k * 0.004), Vector3(w * (0.12 + 0.07 * (k % 3)), h * (0.16 + 0.1 * ((k + i) % 3)), 0.05), c)

static func build(parent: Node3D, dusk: bool) -> void:
	var b := Bag.new(); var glow := Bag.new()
	b.box(Vector3(0, -0.1, 0), Vector3(56, 0.2, 56), Color("6f5a5f"))
	for x in range(-11, 12):
		for z in range(-11, 12): b.box(Vector3(x * 2.08, 0.005, z * 2.08), Vector3(2.02, 0.03, 2.02), Color("cdbfae") if (x + z) % 2 else Color("8d5f55"))
	b.box(Vector3(0, 0.03, 12.5), Vector3(3.2, 0.03, 19), Color("a8283a")); b.box(Vector3(0, 0.03, -10), Vector3(3.2, 0.03, 13), Color("a8283a"))
	for s in [-1, 1]: b.box(Vector3(s * 1.5, 0.035, 12.5), Vector3(0.12, 0.03, 19), Color("e9b949")); b.box(Vector3(s * 1.5, 0.035, -10), Vector3(0.12, 0.03, 13), Color("e9b949"))
	_bones(b)
	var tints := [Color("3f6a78"), Color("7a4660"), Color("4f7a5a"), Color("8a5a3c")]
	for w in WALLS:
		var q: int = (0 if w[0].x < 0 else 1) + (0 if w[0].y < 0 else 2)
		b.box(Vector3(w[0].x, WALL / 2, w[0].y), Vector3(w[1].x * 2, WALL, w[1].y * 2), tints[q]); b.box(Vector3(w[0].x, WALL + 0.08, w[0].y), Vector3(w[1].x * 2 + 0.2, 0.16, w[1].y * 2 + 0.2), Color("f1e3cc")); b.box(Vector3(w[0].x, 0.14, w[0].y), Vector3(w[1].x * 2 + 0.1, 0.28, w[1].y * 2 + 0.1), Color("f1e3cc"))
	# outer walls with door gaps
	for side in 4:
		var bs := Basis(Vector3.UP, side * PI / 2); var gaps: Array = [[-13.0, 13.0], [0.0], [0.0], [0.0]][side]
		var x := -28.0
		for g in gaps + [100.0]:
			var e := minf(28.0, g - 1.5)
			_w(b, bs, Vector3((x + e) / 2, 3.5, -24.5), Vector3(e - x, 7, 3), Color("4a5470")); _w(b, bs, Vector3((x + e) / 2, 0.2, -22.97), Vector3(e - x, 0.4, 0.12), Color("f1e3cc")); x = e + 3.0
			if x > 28.0: break
			_w(b, bs, Vector3(g, 5.1, -24.5), Vector3(3, 3.8, 3), Color("4a5470")); _w(b, bs, Vector3(g, 1.5, -28), Vector3(3.4, 3.4, 0.2), Color("1a1522")); _w(b, bs, Vector3(g, 0.03, -25.5), Vector3(3, 0.05, 5), Color("a8283a"))
			for s in [-1, 1]: _w(b, bs, Vector3(g + s * 1.65, 1.6, -22.9), Vector3(0.35, 3.2, 0.4), Color("f1e3cc")); _w(b, bs, Vector3(g + s * 1.55, 1.6, -26), Vector3(0.12, 3.2, 4), Color("2b2436"))
			_w(b, bs, Vector3(g, 3.35, -22.9), Vector3(3.9, 0.45, 0.45), Color("f1e3cc")); _w(glow, bs, Vector3(g, 3.85, -22.88), Vector3(1.5, 0.34, 0.08), Color("6ff0a8"))
		_w(b, bs, Vector3(0, 7.1, -24.4), Vector3(56, 0.4, 3.4), Color("f1e3cc"))
	var n := 0
	for z in [-19.0, -15.0, -11.0]: _painting(b, Vector3(22.9, 2.4, z), -PI / 2, n); _painting(b, Vector3(-22.9, 2.4, z + 1), PI / 2, n + 1); n += 2
	for z in [11.0, 15.0, 19.0]: _painting(b, Vector3(-22.9, 2.4, z), PI / 2, n); n += 1
	for x in [-18.0, -12.0, 12.0, 18.0]: _painting(b, Vector3(x, 2.4, 22.9), PI, n); n += 1
	for s in [-1, 1]:
		for z in [-9.8, 9.8]: _painting(b, Vector3(s * 8.15, 2.4, z), -s * PI / 2, n); n += 1
	for i in STATUES.size(): _statue(b, STATUES[i], i)
	for i in CASES.size():
		var p := Vector3(CASES[i].x, 0, CASES[i].y)
		b.box(p + Vector3(0, 0.45, 0), Vector3(1.8, 0.9, 1.8), Color("51303a")); b.box(p + Vector3(0, 0.92, 0), Vector3(1.86, 0.08, 1.86), Color("e9b949"))
		for x in [-0.86, 0.86]:
			for z in [-0.86, 0.86]: b.cyl(p + Vector3(x, 1.55, z), 0.03, 0.03, 1.2, Color("e9b949"), 6)
		b.box(p + Vector3(0, 2.16, 0), Vector3(1.8, 0.05, 1.8), Color("e9b949"))
		match i % 4:
			0: b.cyl(p + Vector3(0, 1.25, 0), 0.0, 0.42, 0.55, Color("5fe0d0"), 5); b.cyl(p + Vector3(0, 0.99, 0), 0.42, 0.3, 0.1, Color("5fe0d0"), 5)
			1: b.ball(p + Vector3(0, 1.32, 0), 0.36, Color("e8d9b8")); b.ball(p + Vector3(0.1, 1.36, -0.3), 0.09, Color("2a1f2b")); b.ball(p + Vector3(-0.14, 1.36, -0.29), 0.09, Color("2a1f2b"))
			2: b.cyl(p + Vector3(0, 1.3, 0), 0.32, 0.12, 0.45, Color("ffc928"), 12); b.cyl(p + Vector3(0, 1.02, 0), 0.08, 0.2, 0.14, Color("ffc928"), 10)
			3: b.box(p + Vector3(0, 1.25, 0), Vector3(0.9, 0.5, 0.12), Color("c9835a"), Vector3(-0.3, 0.3, 0)); b.box(p + Vector3(0, 1.0, 0), Vector3(0.7, 0.08, 0.5), Color("3a2c33"))
	for i in VASES.size():
		var p := Vector3(VASES[i].x, 0, VASES[i].y); var c := Color(["3d8bff", "f0442e", "27c281", "f7f3ea", "8c4bb0"][i])
		b.cyl(p + Vector3(0, 0.35, 0), 0.5, 0.58, 0.7, Color("e6d8c4"), 12); b.ball(p + Vector3(0, 1.15, 0), 0.42, c, Vector3(1, 1.05, 1), 14); b.cyl(p + Vector3(0, 1.68, 0), 0.26, 0.15, 0.34, c, 12); b.cyl(p + Vector3(0, 1.15, 0), 0.435, 0.435, 0.12, Color("fff1d6"), 14)
	for i in SHOP.size():
		var q: Array = SHOP[i]; var p := Vector3(q[0].x, 0, q[0].y)
		b.box(p + Vector3(0, 0.46, 0), Vector3(q[1].x * 2, 0.92, q[1].y * 2), Color("2f6f63")); b.box(p + Vector3(0, 0.95, 0), Vector3(q[1].x * 2 + 0.1, 0.07, q[1].y * 2 + 0.1), Color("fff1d6"))
		for k in 9: b.ball(p + Vector3((fposmod(k * 0.37, 1) - 0.5) * q[1].x * 1.7, 1.12, (fposmod(k * 0.61, 1) - 0.5) * q[1].y * 1.5), 0.14, Color.from_hsv(k * 0.11, 0.65, 0.95), Vector3(1, 1.1, 1), 8)
	_w(b, Basis.IDENTITY, Vector3(15.5, 3.6, 22.7), Vector3(4.2, 0.9, 0.2), Color("2f6f63"))
	for q in BENCHES:
		var p := Vector3(q[0].x, 0, q[0].y); var sz := Vector3(2.2, 0.16, 0.7) if q[1] else Vector3(0.7, 0.16, 2.2)
		b.box(p + Vector3(0, 0.5, 0), sz, Color("7a2436")); b.box(p + Vector3(0, 0.22, 0), sz * Vector3(0.8, 2.6, 0.8), Color("3a2c33"))
	b.cyl(Vector3(0, 0.5, 18.6), 1.6, 1.5, 1.0, Color("51303a"), 20); b.cyl(Vector3(0, 1.04, 18.6), 1.7, 1.7, 0.08, Color("e9b949"), 20); b.cyl(Vector3(0, 1.3, 18.6), 0.05, 0.05, 0.5, Color("e9b949"), 6); b.ball(Vector3(0, 1.6, 18.6), 0.16, Color("e9b949"))
	# unveiling platform, which is also the winners' stage
	b.box(Vector3(0, 0.5, -19.6), Vector3(10.4, 1.0, 4.4), Color("51303a")); b.box(Vector3(0, 1.02, -19.6), Vector3(10.6, 0.06, 4.6), Color("cdbfae"))
	for k in 14: b.box(Vector3((k - 6.5) * 0.76, 3.1, -21.9), Vector3(0.7, 4.2, 0.25 if k % 2 else 0.4), Color("2f4f8f") if k % 2 else Color("3a60aa"))
	b.box(Vector3(0, 5.4, -21.8), Vector3(11.4, 0.5, 0.8), Color("e9b949"))
	# hanging lamps
	for p in [Vector2(-15.5, -14.5), Vector2(15.5, -14.5), Vector2(-15.5, 15), Vector2(15.5, 15), Vector2(-4, -8), Vector2(4, 8), Vector2(-15, 0), Vector2(15, 0)]:
		b.cyl(Vector3(p.x, 6.6, p.y), 0.03, 0.03, 2.6, Color("2b2436"), 6); b.cyl(Vector3(p.x, 5.4, p.y), 0.25, 0.9, 0.5, Color("e9b949"), 14); glow.ball(Vector3(p.x, 5.2, p.y), 0.42, Color("fff0c4"), Vector3(1.4, 0.5, 1.4), 12)
	var mi := MeshInstance3D.new(); mi.mesh = b.commit(); parent.add_child(mi)
	var gm := StandardMaterial3D.new(); gm.vertex_color_use_as_albedo = true; gm.vertex_color_is_srgb = true; gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var gi := MeshInstance3D.new(); gi.mesh = glow.commit(); gi.material_override = gm; gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; parent.add_child(gi)
	var sun := DirectionalLight3D.new(); sun.rotation = Vector3(deg_to_rad(-62), deg_to_rad(28), 0) # moonlight through the skylight
	sun.light_color = Color("a9b8ff") if dusk else Color("ffeeda"); sun.light_energy = 0.28 if dusk else 0.6; sun.shadow_enabled = true; sun.shadow_opacity = 0.7
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; sun.directional_shadow_max_distance = 45; parent.add_child(sun)
	var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color("1c2140") if dusk else Color("8fb4d8")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color("7f86d8") if dusk else Color("dcd8ff"); e.ambient_light_energy = 0.42
	var we := WorldEnvironment.new(); we.environment = e; parent.add_child(we)
	for p in [Vector3(-15.5, 4.6, -14.5), Vector3(15.5, 4.6, -14.5), Vector3(-15.5, 4.6, 15), Vector3(15.5, 4.6, 15), Vector3(0, 5.5, -13), Vector3(0, 5.5, 6)]:
		var o := OmniLight3D.new(); o.position = p; o.light_color = Color("ffd9a0"); o.omni_range = 12; o.light_energy = 1.5 if dusk else 0.45; parent.add_child(o)

static func _w(b: Bag, bs: Basis, p: Vector3, s: Vector3, c: Color) -> void:
	var m := BoxMesh.new(); m.size = s; b.add(m, Transform3D(bs, bs * p), c)
