extends RefCounted
## The fairground: a turning carousel, game booths, and a hedge maze that's good for ambushes.
const Bag = preload("res://core/mesh_bag.gd")
const HEDGE := 2.3
const HEDGES := [ # a small maze in the south-east
	[Vector2(8.0, 12.0), Vector2(0.4, 3.6)], [Vector2(11.5, 8.4), Vector2(2.2, 0.4)], [Vector2(18.5, 8.4), Vector2(3.0, 0.4)], [Vector2(8.0, 19.8), Vector2(0.4, 2.2)], [Vector2(13.0, 21.6), Vector2(5.0, 0.4)],
	[Vector2(21.4, 13.0), Vector2(0.4, 4.4)], [Vector2(12.0, 14.6), Vector2(0.4, 3.0)], [Vector2(15.0, 12.0), Vector2(0.4, 2.0)], [Vector2(17.8, 15.8), Vector2(2.4, 0.4)], [Vector2(15.6, 18.4), Vector2(2.2, 0.4)]]
const BOOTHS := [[Vector2(-17, -11), 1, "ff5a4e"], [Vector2(-17, -4), 1, "2f8fc4"], [Vector2(-17, 4), 1, "ffb01f"], [Vector2(-17, 11), 1, "8c4bb0"], [Vector2(17.5, -11.5), -1, "17a398"], [Vector2(17.5, -4), -1, "ef5d9a"]]
const CARTS := [Vector2(-7.5, 12), Vector2(7.5, -10.5), Vector2(-8.5, -11), Vector2(2.5, 18)]
const POLES := [Vector2(-5.5, 7.5), Vector2(5.5, 7.5), Vector2(-5.5, -7.5), Vector2(6, -6.5), Vector2(-11, 0), Vector2(11.5, 1)]
const BENCHES := [[Vector2(-10.5, 6.5), false], [Vector2(-10.5, -6.5), false], [Vector2(11.6, -7), false], [Vector2(-3, 14.5), true], [Vector2(10.5, 5), true]]

static func obstacles(circles: Array, boxes: Array) -> void:
	circles.append([Vector2.ZERO, 4.3, 3.0])
	boxes.append([Vector2(0, -19.6), Vector2(5.2, 2.2), 1.0])
	for h in HEDGES: boxes.append([h[0], h[1], HEDGE])
	for b in BOOTHS: boxes.append([b[0], Vector2(1.1, 1.9), 3.0])
	for c in CARTS: boxes.append([c, Vector2(1.0, 0.65), 1.2])
	for p in POLES: circles.append([p, 0.25, 1.0])
	for b in BENCHES: boxes.append([b[0], Vector2(1.1, 0.35) if b[1] else Vector2(0.35, 1.1), 0.6])
	circles.append([Vector2(-15.5, 18.2), 2.2, 4.0]) # fortune teller's tent

static func spots() -> Array:
	var o := []
	for i in 14:
		var a := i * TAU / 14; o.append([Vector2.from_angle(a) * 5.6, Vector2.ZERO, "look"])
	for x in range(-5, 6):
		for z in [-15.6, -14.3, -13.0]: o.append([Vector2(x * 1.15, z), Vector2(0, -20), "show"])
	for b in BOOTHS:
		for z in [-1.2, 0.0, 1.2]: o.append([b[0] + Vector2(b[1] * 2.0, z), b[0] + Vector2(0, z), "shop"])
	for c in CARTS:
		for x in [-0.7, 0.7]: o.append([c + Vector2(x, 1.4), c + Vector2(x, 0), "shop"]); o.append([c + Vector2(x, -1.4), c, "chat"])
	for p in [Vector2(10, 11), Vector2(10, 16), Vector2(10, 19.5), Vector2(13.5, 10.2), Vector2(13.6, 16.6), Vector2(18, 10.4), Vector2(18.6, 13.4), Vector2(19.4, 18.2), Vector2(17.6, 20), Vector2(12.6, 20)]: o.append([p, p + Vector2(1, 0.4), "stand"])
	for k in 5: o.append([Vector2(-15.5, 18.2) + Vector2.from_angle(k * TAU / 5) * 3.0, Vector2(-15.5, 18.2), "look"])
	for b in BENCHES: o.append([b[0] + (Vector2(0, 1) if b[1] else Vector2(1, 0)), b[0] * 0.5, "chat"])
	for p in [Vector2(-3, 9.5), Vector2(4, 11), Vector2(-20.5, 0), Vector2(-20, -17), Vector2(12, -16), Vector2(20, -17), Vector2(20.5, 2), Vector2(14, 3), Vector2(-6, 19), Vector2(5, 21), Vector2(-9, 2)]: o.append([p, p * 0.4, "stand"])
	return o

static func build(parent: Node3D, dusk: bool) -> void:
	var b := Bag.new(); var glow := Bag.new(); var rng := RandomNumberGenerator.new(); rng.seed = 12
	b.box(Vector3(0, -0.1, 0), Vector3(150, 0.2, 150), Color("5f9145")); b.box(Vector3(0, 0.0, 0), Vector3(56, 0.06, 56), Color("699c4c"))
	for q in [[7.6, "e2c48f"], [7.2, "d9bd8b"]]: b.cyl(Vector3(0, 0.035 + (8 - q[0]) * 0.01, 0), q[0], q[0], 0.02, Color(q[1]), 40)
	for r in [[Vector3(-13, 0.04, 0), Vector3(5, 0.03, 40)], [Vector3(0, 0.04, -13.5), Vector3(30, 0.03, 6)], [Vector3(0, 0.04, 15), Vector3(5, 0.03, 20)], [Vector3(13, 0.04, 0), Vector3(22, 0.03, 5)], [Vector3(-15, 0.04, 0), Vector3(18, 0.03, 4)]]: b.box(r[0], r[1], Color("d9bd8b"))
	for i in 220: b.ball(Vector3(rng.randf_range(-22, 22), 0.06, rng.randf_range(-22, 22)), 0.06, Color(["fff1d6", "ff8fa8", "ffd23f", "c98be0"][i % 4]), Vector3.ONE, 5)
	b.cyl(Vector3(0, 0.2, 0), 4.2, 4.3, 0.4, Color("c22f2c"), 32); b.cyl(Vector3(0, 0.42, 0), 4.0, 4.0, 0.05, Color("f3dcae"), 32); b.cyl(Vector3(0, 2.0, 0), 0.9, 0.9, 3.4, Color("f7e0b4"), 14)
	for i in 14:
		var a := i * TAU / 14; var col := Color("e23b2e") if i % 2 else Color("fff1d6")
		b.cyl(Vector3(cos(a) * 2.35, 4.25, sin(a) * 2.35), 0.0, 1.12, 1.0, col, 4, Vector3(0, -a, 0)); glow.ball(Vector3(cos(a) * 4.4, 3.72, sin(a) * 4.4), 0.13, Color("ffe9a8"), Vector3.ONE, 6)
	b.cyl(Vector3(0, 4.2, 0), 0.3, 4.5, 1.1, Color("e23b2e"), 14); b.cyl(Vector3(0, 3.6, 0), 4.5, 4.5, 0.22, Color("ffc21a"), 28); b.cyl(Vector3(0, 5.1, 0), 0.05, 0.3, 0.9, Color("ffc21a"), 10); b.box(Vector3(0.45, 5.5, 0), Vector3(0.9, 0.4, 0.05), Color("3d8bff"))
	for h in HEDGES:
		b.box(Vector3(h[0].x, HEDGE / 2, h[0].y), Vector3(h[1].x * 2, HEDGE, h[1].y * 2), Color("3f8a45"))
		var n := int(maxf(h[1].x, h[1].y) * 2 / 0.9)
		for i in n + 1:
			var u := (float(i) / n - 0.5) * 2; var p := Vector3(h[0].x + (h[1].x * u if h[1].x > h[1].y else 0.0), HEDGE, h[0].y + (h[1].y * u if h[1].y >= h[1].x else 0.0))
			b.ball(p, 0.5, Color("55a554").lightened(rng.randf() * 0.1), Vector3(1, 0.6, 1), 8)
			if i % 3 == 0: b.ball(p + Vector3(0.2, -0.7, 0.42 if h[1].x > h[1].y else 0.0), 0.12, Color("ff8fa8"), Vector3.ONE, 6)
	for i in BOOTHS.size():
		var q: Array = BOOTHS[i]; var p := Vector3(q[0].x, 0, q[0].y); var f: float = q[1]; var c := Color(q[2])
		b.box(p + Vector3(f * 0.7, 0.5, 0), Vector3(0.7, 1.0, 3.8), c); b.box(p + Vector3(f * 0.7, 1.03, 0), Vector3(0.9, 0.07, 3.9), Color("fff1d6")); b.box(p + Vector3(-f * 1.0, 1.5, 0), Vector3(0.15, 3.0, 3.8), c.darkened(0.25))
		for z in [-1.85, 1.85]: b.box(p + Vector3(0, 1.5, z), Vector3(2.1, 3.0, 0.12), c.darkened(0.12))
		for k in 7: b.box(p + Vector3(f * 0.2, 3.05, (k - 3) * 0.58), Vector3(2.7, 0.08, 0.58), c if k % 2 else Color("fff1d6"), Vector3(0, 0, -f * 0.12)); b.cyl(p + Vector3(f * 1.5, 2.75, (k - 3) * 0.58), 0.28, 0.28, 0.05, c if k % 2 else Color("fff1d6"), 10, Vector3(0, 0, PI / 2))
		for k in 6: # prizes
			var u := p + Vector3(-f * 0.75, 1.3 + (k % 2) * 0.75, (k - 2.5) * 0.55)
			if i % 2: b.ball(u, 0.22, Color.from_hsv(k * 0.16, 0.6, 0.95)); b.ball(u + Vector3(0, 0.27, 0), 0.15, Color.from_hsv(k * 0.16, 0.6, 0.95)); 
			else: b.cyl(u, 0.22, 0.22, 0.06, Color("e23b2e") if k % 2 else Color("fff1d6"), 14, Vector3(0, 0, PI / 2)); b.cyl(u + Vector3(f * 0.04, 0, 0), 0.1, 0.1, 0.06, Color("ffc21a"), 10, Vector3(0, 0, PI / 2))
	for i in CARTS.size():
		var p := Vector3(CARTS[i].x, 0, CARTS[i].y); var c := Color(["ef5d9a", "ffb01f", "2f8fc4", "27c281"][i])
		b.box(p + Vector3(0, 0.75, 0), Vector3(1.9, 0.8, 1.2), c); b.box(p + Vector3(0, 1.18, 0), Vector3(2.0, 0.07, 1.3), Color("fff1d6"))
		for x in [-0.6, 0.6]: b.cyl(p + Vector3(x, 0.35, 0.66), 0.35, 0.35, 0.1, Color("4a3a40"), 14, Vector3(PI / 2, 0, 0)); b.cyl(p + Vector3(x, 1.7, 0), 0.04, 0.04, 1.1, Color("fff1d6"), 6)
		b.cyl(p + Vector3(0, 2.4, 0), 0.05, 1.4, 0.5, c, 10)
		for k in 6: # candyfloss, or balloons
			if i % 2 == 0: b.cyl(p + Vector3((k - 2.5) * 0.28, 1.35, 0.2), 0.02, 0.02, 0.35, Color("fff1d6"), 5); b.ball(p + Vector3((k - 2.5) * 0.28, 1.6, 0.2), 0.17, Color("ffb3d1") if k % 2 else Color("a9dcff"))
			else: b.ball(p + Vector3((k - 2.5) * 0.3, 3.2 + (k % 3) * 0.4, -0.5), 0.27, Color.from_hsv(k * 0.16, 0.7, 0.95), Vector3(1, 1.2, 1), 10); b.cyl(p + Vector3((k - 2.5) * 0.3, 2.2 + (k % 3) * 0.2, -0.5), 0.012, 0.012, 2.0, Color("fff1d6"), 4)
	for i in POLES.size():
		var p := Vector3(POLES[i].x, 0, POLES[i].y); b.cyl(p + Vector3(0, 2.4, 0), 0.07, 0.12, 4.8, Color("fff1d6"), 8); glow.ball(p + Vector3(0, 4.9, 0), 0.3, Color("ffe9a8"), Vector3.ONE, 10)
	for i in POLES.size(): # strings of lamps
		var u := Vector3(POLES[i].x, 4.6, POLES[i].y); var v := Vector3(0, 5.0, 0)
		for k in range(1, 9): var w := u.lerp(v, k / 9.0) - Vector3(0, sin(k / 9.0 * PI) * 0.6, 0); glow.ball(w, 0.1, Color(["ff9d7a", "ffe9a8", "a9dcff"][k % 3]), Vector3.ONE, 6)
	for q in BENCHES:
		var p := Vector3(q[0].x, 0, q[0].y); var sz := Vector3(2.2, 0.1, 0.6) if q[1] else Vector3(0.6, 0.1, 2.2); b.box(p + Vector3(0, 0.5, 0), sz, Color("c98a4b")); b.box(p + Vector3(0, 0.24, 0), sz * Vector3(0.7, 4.4, 0.7), Color("5a4a48"))
	b.cyl(Vector3(-15.5, 1.3, 18.2), 1.9, 2.2, 2.6, Color("6a3fa0"), 10); b.cyl(Vector3(-15.5, 3.5, 18.2), 0.05, 2.4, 1.9, Color("8c5cc8"), 10); b.box(Vector3(-13.6, 1.1, 17.2), Vector3(0.3, 2.1, 1.0), Color("2a1f3b"), Vector3(0, 0.5, 0)); b.ball(Vector3(-15.5, 4.6, 18.2), 0.2, Color("ffc21a"))
	b.box(Vector3(0, 0.5, -19.6), Vector3(10.4, 1.0, 4.4), Color("7a3b2c")); b.box(Vector3(0, 1.02, -19.6), Vector3(10.6, 0.06, 4.6), Color("d9a467"))
	for k in 14: b.box(Vector3((k - 6.5) * 0.76, 3.1, -21.8), Vector3(0.7, 4.2, 0.3), Color("ffc21a") if k % 2 else Color("e23b2e"))
	b.box(Vector3(0, 5.5, -21.5), Vector3(11.4, 0.9, 0.8), Color("2f6fb0"))
	for k in 12: glow.ball(Vector3((k - 5.5) * 0.92, 5.5, -21.0), 0.13, Color("fff2c0"), Vector3.ONE, 8)
	# fence, gates and hills
	for side in 4:
		var bs := Basis(Vector3.UP, side * PI / 2); var gaps: Array = [[-13.0, 13.0], [0.0], [0.0], [0.0]][side]; var x := -26.0
		for g in gaps + [100.0]:
			var e := minf(26.0, g - 1.5); var n := maxi(1, int((e - x) / 1.2))
			_w(b, bs, Vector3((x + e) / 2, 1.5, -23.4), Vector3(e - x, 3.0, 0.7), Color("3b7f43"))
			for k in n + 1: b.add(_sphere(0.62), Transform3D(bs, bs * Vector3(lerpf(x, e, float(k) / n), 3.0, -23.4)), Color("4f9d4a").lightened((k % 3) * 0.05))
			x = e + 3.0
			if x > 26: break
			for s in [-1, 1]: _w(b, bs, Vector3(g + s * 1.7, 2.0, -23.0), Vector3(0.45, 4.0, 0.6), Color("e23b2e")); _w(b, bs, Vector3(g + s * 1.6, 1.6, -26), Vector3(0.2, 3.2, 5), Color("8c5a3a"))
			_w(b, bs, Vector3(g, 4.1, -23.0), Vector3(4.2, 0.8, 0.6), Color("ffc21a")); _w(b, bs, Vector3(g, 3.2, -26), Vector3(3.4, 0.2, 5), Color("6b442c")); _w(b, bs, Vector3(g, 1.5, -28.4), Vector3(3.4, 3.4, 0.2), Color("2a1f2b")); _w(b, bs, Vector3(g, 0.05, -26), Vector3(3, 0.05, 6), Color("d9bd8b"))
	for i in 12:
		var a := i * TAU / 12 + 0.2; b.ball(Vector3(cos(a) * 62, -6, sin(a) * 62), 17 + (i % 3) * 5, Color("5b9143").lightened((i % 4) * 0.05), Vector3(1.3, 0.75, 1), 14)
	for i in 5: # the big top and friends, outside the fence
		var a := 0.5 + i * 1.3; var p := Vector3(cos(a) * 40, 0, sin(a) * 40); var c := Color(["e23b2e", "3d8bff", "8c4bb0", "ffb01f", "17a398"][i]); b.cyl(p + Vector3(0, 3, 0), 7, 7, 6, Color("fff1d6"), 14); b.cyl(p + Vector3(0, 8.5, 0), 0.2, 8, 5.5, c, 14); b.box(p + Vector3(1, 12, 0), Vector3(2, 0.9, 0.1), c)
	var mi := MeshInstance3D.new(); mi.mesh = b.commit(); parent.add_child(mi)
	var gm := StandardMaterial3D.new(); gm.vertex_color_use_as_albedo = true; gm.vertex_color_is_srgb = true; gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var gi := MeshInstance3D.new(); gi.mesh = glow.commit(); gi.material_override = gm; gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; parent.add_child(gi)
	_turning(parent)
	load("res://games/hitlist/plaza.gd")._light(parent, dusk)

## Carousel horses and the big wheel, spinning on their own.
static func _turning(parent: Node3D) -> void:
	var h := Bag.new()
	for i in 8:
		var a := i * TAU / 8; var p := Vector3(cos(a) * 3.0, 1.35 + (i % 2) * 0.3, sin(a) * 3.0); var bs := Basis(Vector3.UP, -a); var c := Color(["fff6e6", "ffb3d1", "a9dcff", "ffe08a"][i % 4])
		var put := func(off: Vector3, r: float, sq: Vector3, col: Color): h.add(_sphere(r), Transform3D(bs * Basis.from_scale(sq), p + bs * off), col)
		put.call(Vector3.ZERO, 0.32, Vector3(0.8, 0.85, 1.5), c); put.call(Vector3(0, 0.38, -0.5), 0.2, Vector3(0.8, 1.6, 0.9), c); put.call(Vector3(0, 0.68, -0.68), 0.17, Vector3(0.8, 0.8, 1.6), c); put.call(Vector3(0, 0.2, 0), 0.24, Vector3(1.15, 0.5, 0.9), Color("e23b2e")); put.call(Vector3(0, 0.05, 0.55), 0.13, Vector3(0.6, 1.5, 0.8), Color("8a5836"))
		for x in [-0.15, 0.15]:
			for z in [-0.3, 0.3]: h.cyl(p + bs * Vector3(x, -0.42, z), 0.06, 0.05, 0.5, c, 6)
		h.cyl(Vector3(p.x, 2.0, p.z), 0.04, 0.04, 3.2, Color("ffc21a"), 6)
	_spinner(parent, h, Vector3.ZERO, Vector3.UP, 9.0)
	var w := Bag.new(); var cars := 12
	for i in cars:
		var a := i * TAU / cars; var a2 := (i + 1) * TAU / cars
		for z in [-0.9, 0.9]:
			var p := Vector3(cos(a) * 11, sin(a) * 11, z); var q := Vector3(cos(a2) * 11, sin(a2) * 11, z); w.box((p + q) / 2, Vector3(0.25, p.distance_to(q), 0.25), Color("ffc21a"), Vector3(0, 0, (a + a2) / 2)); w.box(p / 2 + Vector3(0, 0, z / 2), Vector3(11, 0.12, 0.12), Color("fff1d6"), Vector3(0, 0, a))
		w.ball(Vector3(cos(a) * 11, sin(a) * 11, 0), 1.0, Color.from_hsv(i / 12.0, 0.65, 0.95), Vector3(1, 1, 1.1), 10)
	_spinner(parent, w, Vector3(-8, 14, -38), Vector3.BACK, 40.0)
	var legs := Bag.new()
	for s in [-1, 1]: legs.box(Vector3(-8 + s * 3.5, 7, -38 + 1.4), Vector3(0.5, 15.5, 0.4), Color("e23b2e"), Vector3(0, 0, s * 0.46)); legs.box(Vector3(-8 + s * 3.5, 7, -38 - 1.4), Vector3(0.5, 15.5, 0.4), Color("e23b2e"), Vector3(0, 0, s * 0.46))
	var m := MeshInstance3D.new(); m.mesh = legs.commit(); parent.add_child(m)

static func _spinner(parent: Node3D, bag: Bag, at: Vector3, axis: Vector3, secs: float) -> void:
	var m := MeshInstance3D.new(); m.mesh = bag.commit(); m.position = at; parent.add_child(m)
	m.tree_entered.connect(func():
		var t := m.create_tween().set_loops(); t.tween_method(func(a): m.basis = Basis(axis, a), 0.0, TAU, secs))
	if m.is_inside_tree(): var t := m.create_tween().set_loops(); t.tween_method(func(a): m.basis = Basis(axis, a), 0.0, TAU, secs)

static func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new(); m.radius = r; m.height = r * 2; m.radial_segments = 8; m.rings = 5; return m
static func _w(b: Bag, bs: Basis, p: Vector3, s: Vector3, c: Color) -> void:
	var m := BoxMesh.new(); m.size = s; b.add(m, Transform3D(bs, bs * p), c)
