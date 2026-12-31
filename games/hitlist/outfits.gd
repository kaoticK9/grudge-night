extends RefCounted
## Every disguise in Hitlist. Add one here and the whole game picks it up.
const Bag = preload("res://core/mesh_bag.gd")
const LIST := [
	{"name": "The Chef", "coat": "f7f3ea", "trim": "e23b2e", "legs": "3a3f4c", "hat": "toque"},
	{"name": "The Fisherman", "coat": "f6bf1f", "trim": "d99a0b", "legs": "2f4a46", "hat": "souwester"},
	{"name": "The Painter", "coat": "2b4c9b", "trim": "f4ead6", "legs": "e8dcc3", "hat": "beret"},
	{"name": "The Banker", "coat": "34323d", "trim": "c8a24a", "legs": "25232c", "hat": "topper"},
	{"name": "The Gardener", "coat": "3f8f4e", "trim": "c98a4b", "legs": "6b4a32", "hat": "straw"},
	{"name": "The Postie", "coat": "2f8fc4", "trim": "f2c94c", "legs": "22506e", "hat": "cap"},
	{"name": "The Wizard", "coat": "6a3fa0", "trim": "f3cf4a", "legs": "3d2463", "hat": "cone"},
	{"name": "The Disco King", "coat": "f07a1e", "trim": "ffe9b8", "legs": "8a3b12", "hat": "afro"},
	{"name": "The Cowboy", "coat": "a8643a", "trim": "5c2f1a", "legs": "44608c", "hat": "cowboy"},
	{"name": "The Pilot", "coat": "6d6f45", "trim": "e8d8b0", "legs": "4a4630", "hat": "goggles"},
	{"name": "The Jogger", "coat": "ef5d9a", "trim": "ffffff", "legs": "e04285", "hat": "headband"},
	{"name": "The Birthday Guest", "coat": "17a398", "trim": "ff5a4e", "legs": "f1e6d0", "hat": "party"},
	{"name": "The Astronaut", "coat": "e9edf5", "trim": "f58a1f", "legs": "d3d9e6", "hat": "helmet"},
	{"name": "The Pirate", "coat": "8f1f2d", "trim": "f2c94c", "legs": "2a2433", "hat": "tricorn"},
	{"name": "The Beekeeper", "coat": "f1e2b4", "trim": "2a2433", "legs": "e3cf96", "hat": "veil"},
	{"name": "The Frog", "coat": "5cb84a", "trim": "f6f0b8", "legs": "3f8f3a", "hat": "frog"},
]
const SKINS := ["f3cda8", "d9a06f", "a86c43", "6f4429"]
const HAIR := ["3a2418", "8a5a2b", "1f1a1d", "c9803a"]
## Outfit numbers from PROP up are objects, not people (the Actual Props modifier).
const PROP := 100
const PROPS := ["barrel", "plant", "crate"]
static var _cache := {}
static var big_heads := false

static func title(o: int) -> String: return LIST[o].name if o < PROP else "Hiding as an object"

## Everything except arms and legs, as one mesh. Feet at y=0, faces -Z.
static func body(o: int, skin: int) -> ArrayMesh:
	if o >= PROP: return _prop(o)
	var key := o * 10 + skin + (100000 if big_heads else 0)
	if _cache.has(key): return _cache[key]
	var d: Dictionary = LIST[o]
	var coat := Color(d.coat); var trim := Color(d.trim); var sk := Color(SKINS[skin]); var hair := Color(HAIR[skin])
	var b := Bag.new()
	b.cyl(Vector3(0, 0.78, 0), 0.23, 0.36, 0.62, coat, 14)
	b.ball(Vector3(0, 1.08, 0), 0.232, coat, Vector3(1, 0.6, 1), 14)
	b.cyl(Vector3(0, 0.5, 0), 0.362, 0.352, 0.07, trim, 14)
	b.cyl(Vector3(0, 1.17, 0), 0.16, 0.19, 0.09, trim, 12)
	for i in 3: b.ball(Vector3(0, 0.66 + i * 0.15, -0.325 + i * 0.043), 0.028, trim, Vector3.ONE, 6)
	b.ball(Vector3(0, 1.46, 0), 0.29, sk, Vector3(1, 0.98, 0.96), 16)
	for s in [-1, 1]:
		b.ball(Vector3(s * 0.1, 1.49, -0.262), 0.034, Color("1b1620"), Vector3(1, 1.5, 0.6), 8)
		b.ball(Vector3(s * 0.285, 1.45, 0), 0.05, sk, Vector3.ONE, 6)
	b.ball(Vector3(0, 1.42, -0.29), 0.045, sk.darkened(0.12), Vector3.ONE, 8)
	b.box(Vector3(0, 1.335, -0.258), Vector3(0.1, 0.018, 0.03), sk.darkened(0.45))
	if not d.hat in ["afro", "souwester", "frog"]:
		b.ball(Vector3(0, 1.5, 0.045), 0.293, hair, Vector3(1.0, 0.95, 0.93), 14)
	var top := 1.62
	match d.hat:
		"toque":
			b.cyl(Vector3(0, top + 0.1, 0), 0.24, 0.23, 0.26, coat, 14)
			for i in 6:
				var a := i * TAU / 6
				b.ball(Vector3(cos(a) * 0.17, top + 0.31, sin(a) * 0.17), 0.16, coat, Vector3.ONE, 8)
			b.ball(Vector3(0, top + 0.38, 0), 0.19, coat, Vector3.ONE, 8)
		"souwester":
			b.ball(Vector3(0, 1.62, 0.07), 0.3, coat, Vector3(1.02, 0.85, 1), 14)
			b.cyl(Vector3(0, 1.66, 0.05), 0.3, 0.46, 0.09, trim, 16, Vector3(0.1, 0, 0))
		"beret":
			b.ball(Vector3(0.07, top + 0.06, 0.02), 0.34, Color("d8322a"), Vector3(1, 0.36, 1), 14)
			b.cyl(Vector3(0.07, top + 0.2, 0.02), 0.02, 0.025, 0.08, Color("d8322a"), 6)
		"topper":
			b.cyl(Vector3(0, top + 0.02, 0), 0.42, 0.42, 0.04, coat, 18)
			b.cyl(Vector3(0, top + 0.27, 0), 0.27, 0.24, 0.48, coat, 16)
			b.cyl(Vector3(0, top + 0.09, 0), 0.253, 0.25, 0.09, trim, 16)
		"straw":
			b.cyl(Vector3(0, top + 0.0, 0), 0.5, 0.58, 0.05, Color("e3c078"), 18)
			b.ball(Vector3(0, top + 0.02, 0), 0.27, Color("e3c078"), Vector3(1, 0.75, 1), 14)
			b.cyl(Vector3(0, top + 0.05, 0), 0.27, 0.275, 0.07, coat, 16)
		"cap":
			b.cyl(Vector3(0, top + 0.09, 0), 0.33, 0.27, 0.14, coat, 16)
			b.cyl(Vector3(0, top + 0.0, 0), 0.277, 0.28, 0.07, Color("1d3345"), 16)
			b.box(Vector3(0, top - 0.02, -0.3), Vector3(0.34, 0.03, 0.18), Color("1d3345"), Vector3(-0.2, 0, 0))
			b.ball(Vector3(0, top + 0.09, -0.29), 0.045, trim, Vector3.ONE, 8)
		"cone":
			b.cyl(Vector3(0, top + 0.0, 0), 0.4, 0.46, 0.05, coat, 18)
			b.cyl(Vector3(0, top + 0.37, 0.04), 0.02, 0.27, 0.72, coat, 14, Vector3(0.1, 0, 0))
			b.cyl(Vector3(0, top + 0.07, 0), 0.265, 0.275, 0.08, trim, 14)
		"afro":
			b.ball(Vector3(0, 1.68, 0.07), 0.44, Color("2a1712"), Vector3(1.06, 0.92, 0.98), 14)
		"cowboy":
			b.ball(Vector3(0, top + 0.02, 0), 0.5, trim, Vector3(1.12, 0.1, 0.9), 16)
			b.cyl(Vector3(0, top + 0.17, 0), 0.2, 0.27, 0.32, trim, 12)
			b.cyl(Vector3(0, top + 0.08, 0), 0.263, 0.272, 0.05, Color("e8c36a"), 12)
		"goggles":
			b.ball(Vector3(0, 1.58, 0.075), 0.305, Color("5b3a22"), Vector3(1.02, 0.95, 0.98), 14)
			b.cyl(Vector3(0, 1.64, 0), 0.31, 0.315, 0.06, Color("2b2320"), 14)
			for s in [-1, 1]: b.cyl(Vector3(s * 0.12, 1.65, -0.29), 0.085, 0.085, 0.07, Color("9fd8e8"), 12, Vector3(PI / 2, 0, 0))
		"headband":
			b.cyl(Vector3(0, 1.62, 0.0), 0.277, 0.292, 0.09, trim, 16)
			b.ball(Vector3(0, 1.72, 0.27), 0.14, hair, Vector3.ONE, 10)
		"helmet":
			b.cyl(Vector3(0, 1.2, 0), 0.33, 0.36, 0.12, trim, 16); b.ball(Vector3(0, 1.62, 0.1), 0.38, coat, Vector3(1, 0.95, 0.9), 16); b.cyl(Vector3(0, 1.74, -0.17), 0.33, 0.36, 0.1, trim, 16, Vector3(-0.5, 0, 0))
			b.box(Vector3(0, 0.9, 0.34), Vector3(0.42, 0.55, 0.22), Color("c3cad9")); b.cyl(Vector3(0.3, 2.05, 0.1), 0.015, 0.015, 0.3, trim, 5); b.ball(Vector3(0.3, 2.22, 0.1), 0.05, trim)
		"tricorn":
			for k in 3: b.box(Vector3(sin(k * TAU / 3) * 0.24, top + 0.13, -cos(k * TAU / 3) * 0.24 + 0.02), Vector3(0.62, 0.26, 0.06), Color("2a2433"), Vector3(-0.35, -k * TAU / 3, 0))
			b.ball(Vector3(0, top + 0.08, 0), 0.27, Color("2a2433"), Vector3(1, 0.8, 1), 12); b.ball(Vector3(0, top + 0.16, -0.31), 0.07, Color("fff6e6")); b.cyl(Vector3(0.1, 1.5, -0.27), 0.075, 0.075, 0.04, Color("1b1620"), 10, Vector3(PI / 2, 0, 0))
		"veil":
			b.cyl(Vector3(0, top, 0), 0.52, 0.58, 0.05, Color("e9d9a0"), 18); b.ball(Vector3(0, top + 0.03, 0), 0.28, Color("e9d9a0"), Vector3(1, 0.7, 1), 12); b.cyl(Vector3(0, top + 0.05, 0), 0.285, 0.29, 0.07, trim, 14)
			for k in 12: b.cyl(Vector3(cos(k * TAU / 12) * 0.42, 1.4, sin(k * TAU / 12) * 0.42), 0.012, 0.012, 0.44, trim, 4)
			for y in [1.2, 1.36, 1.5]: b.cyl(Vector3(0, y, 0.0), 0.43, 0.43, 0.012, trim, 18)
		"frog":
			b.ball(Vector3(0, 1.58, 0.07), 0.33, coat, Vector3(1.02, 0.95, 0.95), 14)
			for q in [-1, 1]: b.ball(Vector3(q * 0.17, 1.9, -0.04), 0.13, coat, Vector3.ONE, 10); b.ball(Vector3(q * 0.17, 1.92, -0.13), 0.085, Color("ffffff"), Vector3.ONE, 8); b.ball(Vector3(q * 0.17, 1.92, -0.2), 0.045, Color("1b1620"), Vector3.ONE, 6)
		"party":
			b.cyl(Vector3(0, top + 0.27, 0), 0.015, 0.21, 0.48, trim, 14)
			b.cyl(Vector3(0, top + 0.2, 0), 0.115, 0.15, 0.08, Color("ffe066"), 14)
			b.ball(Vector3(0, top + 0.52, 0), 0.07, Color("ffe066"), Vector3.ONE, 8)
	if big_heads:
		for i in b.v.size():
			if b.v[i].y > 1.225: b.v[i] = (b.v[i] - Vector3(0, 1.225, 0)) * 1.85 + Vector3(0, 1.225, 0)
	_cache[key] = b.commit()
	return _cache[key]

static func _prop(o: int) -> ArrayMesh:
	if _cache.has(o): return _cache[o]
	var b := Bag.new()
	match PROPS[o - PROP]:
		"barrel":
			b.cyl(Vector3(0, 0.3, 0), 0.48, 0.38, 0.6, Color("9a5f36"), 14); b.cyl(Vector3(0, 0.9, 0), 0.38, 0.48, 0.6, Color("9a5f36"), 14)
			for y in [0.22, 0.98]: b.cyl(Vector3(0, y, 0), 0.462, 0.462, 0.09, Color("4a4552"), 14)
			b.cyl(Vector3(0, 1.2, 0), 0.34, 0.34, 0.03, Color("7c4a28"), 14)
		"plant":
			b.cyl(Vector3(0, 0.32, 0), 0.42, 0.3, 0.64, Color("c4683f"), 12); b.cyl(Vector3(0, 0.62, 0), 0.47, 0.47, 0.1, Color("d57a4d"), 12)
			for i in 7:
				var a := i * TAU / 7
				b.ball(Vector3(cos(a) * 0.27, 0.95 + (i % 3) * 0.17, sin(a) * 0.27), 0.27, Color("4f9d4a").lightened((i % 3) * 0.08), Vector3.ONE, 8)
				b.ball(Vector3(cos(a) * 0.42, 1.05 + (i % 3) * 0.17, sin(a) * 0.42), 0.07, Color("f2577f"), Vector3.ONE, 6)
			b.ball(Vector3(0, 1.4, 0), 0.28, Color("6bb757"), Vector3.ONE, 8)
		"crate":
			b.box(Vector3(0, 0.45, 0), Vector3(0.86, 0.86, 0.86), Color("b9834f"))
			for x in [-0.4, 0.4]:
				for z in [-0.4, 0.4]: b.box(Vector3(x, 0.45, z), Vector3(0.13, 0.92, 0.13), Color("8a5836"))
			for y in [0.06, 0.84]:
				for q in [-0.4, 0.4]: b.box(Vector3(0, y, q), Vector3(0.92, 0.13, 0.13), Color("8a5836")); b.box(Vector3(q, y, 0), Vector3(0.13, 0.13, 0.92), Color("8a5836"))
	_cache[o] = b.commit()
	return _cache[o]

static func leg(o: int) -> ArrayMesh:
	var key := "l%d" % o
	if not _cache.has(key):
		var b := Bag.new()
		b.cyl(Vector3(0, -0.2, 0), 0.1, 0.09, 0.4, Color(LIST[o].legs), 8)
		b.ball(Vector3(0, -0.43, -0.05), 0.12, Color("2a2127"), Vector3(0.9, 0.6, 1.35), 8)
		_cache[key] = b.commit()
	return _cache[key]

static func arm(o: int, skin: int) -> ArrayMesh:
	var key := "a%d_%d" % [o, skin]
	if not _cache.has(key):
		var b := Bag.new()
		b.pill(Vector3(0, -0.17, 0), 0.075, 0.42, Color(LIST[o].coat).darkened(0.06))
		b.ball(Vector3(0, -0.4, 0), 0.085, Color(SKINS[skin]), Vector3.ONE, 8)
		_cache[key] = b.commit()
	return _cache[key]
