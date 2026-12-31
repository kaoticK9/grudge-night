extends Node3D
## What each player sees and does. The host also runs sim.gd, which makes the decisions.
const Kit = preload("res://ui/kit.gd")
const Plaza = preload("res://games/hitlist/plaza.gd")
const Rig = preload("res://games/hitlist/rig.gd")
const Hud = preload("res://games/hitlist/hud.gd")
const Sim = preload("res://games/hitlist/sim.gd")
const Outfits = preload("res://games/hitlist/outfits.gd")
const Playback = preload("res://core/playback.gd")
const Mods = preload("res://games/hitlist/modifiers.gd")
const Bag = preload("res://core/mesh_bag.gd")
const SEE_REACH := 2.4

var sim: RefCounted
var hud: CanvasLayer
var world: Node3D
var _built := []
var cam := Camera3D.new()
var rigs: Array = []
var play := Playback.new(0.12)
var me := -1
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var yaw := 0.0
var look := Vector2(0, -0.22)
var emote := 0
var alive := true
var phase := "wait"
var left := 0.0
var stunned := 0.0
var swing := 0.0
var respawn := 0.0
var cool := 0.0
var aimed := -1
var contract: Variant = null
var info := {}
var heart := 0.0
var seen := 0.0 # seconds left with a sign over our own head
var _ring: MeshInstance3D
var gadget := -1
var props := Node3D.new()   # crates, peels and smoke; emptied every round
var _things := {}           # id -> node
var _smokes: Array = []     # [pos, seconds left]
var _dark := 0.0
var mods: Array = []
var frozen := false
var swings := 1
var prop_secs := 0.0
var prop_left := 1
var voting := false
var _gold := -1
var _gold_mat: StandardMaterial3D
var _mark := {}
var _ready_seats := {}
var _options := {}
var _wait := 0.0
var _send := 0.0
var _step := 0.0
var _acc := 0.0
var _shake := 0.0
var _podium: Array = []
var _spin := 0.0
var _auto_t := 0.0

func begin(options: Dictionary) -> void:
	_options = options
	Plaza.setup()
	add_child(cam); cam.fov = 68; cam.position = Vector3(12, 9, 16); cam.look_at(Vector3(0, 1, -2)); cam.current = true
	hud = Hud.new(); add_child(hud)
	hud.shout("Hitlist", "Waiting for everyone to load", Kit.CREAM, 30.0)
	_set_world(false)
	var m := TorusMesh.new(); m.inner_radius = 0.5; m.outer_radius = 0.6; m.rings = 28; m.ring_segments = 6
	var mt := StandardMaterial3D.new(); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.albedo_color = Kit.CREAM
	_ring = MeshInstance3D.new(); _ring.mesh = m; _ring.material_override = mt; _ring.visible = false; _ring.scale.y = 0.25; add_child(_ring)
	add_child(props)
	Net.game_message.connect(_on_msg)
	Net.seat_left.connect(_on_seat_left)
	Sfx.crowd(true); Sfx.music(true)
	Net.send_host("ready")

func _on_seat_left(seat: int) -> void:
	if sim: sim.seat_to_bot(seat)

func _set_world(dusk: bool) -> void:
	if world: world.queue_free()
	world = Node3D.new(); add_child(world); Plaza.build(world, dusk)
	_built = [Plaza.current, dusk]

# ---------------------------------------------------------------- messages
func _on_msg(from: int, type: String, d: Variant) -> void:
	if type == "ready":
		if Net.is_host: _ready_seats[from] = true
		return
	if type in ["me", "hit", "stun", "use", "vote", "prop"]:
		if sim: sim.input(from, type, d)
		return
	if from != 0: return
	match type:
		"round": _round(d)
		"you":
			me = d.ent; pos = Vector2(d.x, d.z); yaw = d.yaw; vel = Vector2.ZERO; emote = 0
			look.x = yaw; alive = true; stunned = 0; hud.dim(0.0)
		"look":
			if d[0] < rigs.size():
				rigs[d[0]].dress(d[1], d[2])
				if d[0] == me and d[1] >= Outfits.PROP: hud.shout("You're a %s" % Outfits.PROPS[d[1] - Outfits.PROP], "Don't move a muscle", Kit.YELLOW, 2.2)
				elif d[0] == me and phase == "play": hud.feed("Your new disguise: %s" % Outfits.title(d[1]), Kit.YELLOW)
		"snap": play.push(d.decode_float(0), d)
		"contract":
			var fresh: bool = d != null and not d.get("swap", false)
			contract = d; hud.target(d)
			if d != null and phase == "play":
				if fresh: Sfx.play("contract", -4); hud.feed("New target: %s" % d.name)
				else: hud.feed(("%s is hiding as an object" if d.outfit >= Outfits.PROP else "%s changed disguise") % d.name, Kit.YELLOW)
		"hud": _on_hud(d)
		"go":
			phase = "play"; left = d.secs; hud.modifiers([]); Sfx.play("gong"); hud.shout("Hunt!", "Find %s before someone finds you" % (contract.name if contract else "your target"), Kit.YELLOW)
		"exposed": _expose(d[0], d[1], d[2])
		"kill": _kill(d)
		"wrong": _wrong(d)
		"stunned": _stunned(d)
		"missed_stun":
			_sound("wrong", d.ent)
			if d.by == Net.my_seat: hud.shout("Not your hunter", "Everyone can see you for a few seconds", Kit.RED)
			else: hud.feed("%s panicked and gave themselves away" % _name(d.by))
		"feed": hud.feed(d)
		"hammer": rigs[d[0]].hammer = d[1]
		"mission": hud.mission(d)
		"mission_done": hud.mission(""); Sfx.play("good", -8); hud.feed("Mission done: +%d" % d, Kit.YELLOW)
		"votes": hud.votes(d)
		"freeze":
			frozen = d == 2
			if d == 1: Sfx.play("whistle", -4); hud.shout("Get ready", "Stop when the crowd stops", Kit.CREAM, 1.6)
			elif d == 2: Sfx.play("freeze"); hud.shout("Freeze!", "Anyone who moves gives themselves away", Kit.YELLOW, 3.6)
			else: hud.feed("Carry on")
		"thunk":
			_sound("bonk", d[1], 0); _puff(rigs[d[1]].position, Color("9a5f36"))
			if d[0] == Net.my_seat: hud.shout("Thunk", "That one really is an object", Kit.CREAM, 2.0)
		"pop": _puff(rigs[d].position, Kit.CREAM); _sound("poof", d)
		"crate": _crate(d)
		"crate_gone", "peel_gone": _drop_thing(d)
		"gadget":
			gadget = d; hud.gadget(d)
			if d >= 0: Sfx.play("pickup", -4)
		"fx": _fx(d[0], d[1], Vector2(d[2], d[3]))
		"slip":
			_sound("slip", d[0], 3)
			if d[0] == me:
				stunned = d[1]; vel = Vector2.ZERO; _shake = 0.4; hud.shout("Whoops!", "Someone left a banana peel there", Kit.RED, 2.0)
		"event": _event(d[0], d[1], d[2])
		"gold":
			_sound("bonk", d.ent, 4); _puff(rigs[d.ent].position, Kit.YELLOW); _golden(-1)
			if d.by == Net.my_seat: Sfx.play("good"); hud.shout("Jackpot! +%d" % d.pts, "Everyone saw that, though", Kit.YELLOW)
			else: hud.feed("%s bonked the golden guest" % _name(d.by), Kit.YELLOW)
		"gold_gone": _golden(-1); hud.feed("The golden guest got away", Kit.YELLOW)
		"over":
			phase = "over"; left = d.secs; aimed = -1; gadget = -1; hud.gadget(-1); hud.mission(""); _lights(false); _golden(-1); heart = 0; _clear_marks()
			Sfx.play("gong")
			hud.hush(); seen = 0; hud.prompt("")
			if not d.last: hud.table(d.table, "Round over", "Next: %s" % Sim.ROUNDS[info.i + 1].title, false); hud.ballot(d.choices); voting = not d.choices.is_empty()
			else: hud.shout("Time!", "Counting up the bonks")
		"final": _final(d)

func _name(seat: int) -> String: return Net.seat_info(seat).get("name", "Someone")

func _round(d: Dictionary) -> void:
	mods = d.mods; Outfits.big_heads = "heads" in mods; frozen = false; swings = 1; prop_secs = 0; voting = false
	info = d; phase = "mingle"; left = d.secs; alive = true; stunned = 0; heart = 0
	contract = null; hud.target(null)
	if not hud.menu: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.clear_table(); hud.set_playing(true); _clear_marks(); play.clear(); seen = 0
	gadget = -1; hud.gadget(-1); hud.mission(""); _things.clear(); _smokes.clear(); _gold = -1; _lights(false, true)
	for c in props.get_children(): c.queue_free()
	if _built != [d.map, d.dusk]: Plaza.use(d.map); _set_world(d.dusk)
	for r in rigs: r.queue_free()
	rigs.clear()
	for e in d.outfits.size():
		var r := Rig.new(); add_child(r); r.dress(d.outfits[e], d.skins[e]); r.visible = false; rigs.append(r)
	hud.round_info("Round %d of %d%s%s" % [d.i + 1, d.of, ", double points" if d.mult > 1 else "", "" if mods.is_empty() else "\n" + Mods.names(mods)])
	hud.modifiers(mods)
	hud.shout(d.title, "%s. %s" % [Plaza.NAMES[d.map], d.rule], Kit.YELLOW, 6.0)

func _on_hud(d: Dictionary) -> void:
	hud.mission_progress(d.mission)
	swings = d.swings; prop_secs = d.prop; prop_left = d.prop_left
	left = d.left; respawn = d.respawn; cool = d.cool; heart = d.heart
	hud.radar.warm = d.warm; hud.radar.dir = d.dir; hud.style(d.style)
	var names := {}
	for r in Net.roster: names[r.seat] = r.name
	hud.scores(d.scores, Net.my_seat, names)

func _sound(n: String, e: int, vol := 0.0) -> void:
	if e >= 0 and e < rigs.size(): Sfx.play_at(n, self, rigs[e].position + Vector3.UP, vol, randf_range(0.93, 1.07))

func _kill(d: Dictionary) -> void:
	_sound("bonk", d.ent, 4)
	_puff(rigs[d.ent].position, Kit.SEATS[d.by])
	hud.feed("%s bonked %s: %s, %d" % [_name(d.by), _name(d.who), d.rank.to_lower(), d.pts], Kit.SEATS[d.by].lightened(0.3))
	if d.by == Net.my_seat:
		_shake = 0.35; Sfx.play("good", -3); hud.shout("%s +%d" % [d.rank, d.pts], ("Grudge settled! You got %s back" if d.grudge else "You bonked %s") % _name(d.who), Kit.YELLOW)
	if d.who == Net.my_seat:
		alive = false; respawn = 4.0; _shake = 0.6; hud.dim(0.45); aimed = -1
		hud.shout("Bonked!", "%s got you. Back in a moment with a new disguise." % _name(d.by), Kit.RED, 3.6)

func _pts(n: int) -> String: return " %d" % n if n != 0 else ""

func _wrong(d: Dictionary) -> void:
	_sound("bonk", d.ent, 2)
	if d.who < 0: _puff(rigs[d.ent].position, Kit.DIM)
	if d.by == Net.my_seat:
		Sfx.play("wrong"); _shake = 0.3
		if d.who < 0: hud.shout("Innocent!" + _pts(d.pts), "Everyone can see you now. Walk away. Quickly.", Kit.RED)
		else: hud.shout("Wrong person!" + _pts(d.pts), "That's %s, but they're not your target." % _name(d.who), Kit.RED)
	elif d.who == Net.my_seat: hud.shout("Ow!", "%s hit you by mistake. You're not their target." % _name(d.by))
	else: hud.feed("%s bonked %s" % [_name(d.by), "an innocent bystander" if d.who < 0 else _name(d.who) + " by mistake"])

func _stunned(d: Dictionary) -> void:
	_sound("stun", d.ent, 2)
	hud.feed("%s caught %s sneaking up" % [_name(d.by), _name(d.who)], Kit.SEATS[d.by].lightened(0.3))
	if d.by == Net.my_seat:
		_puff(Vector3(pos.x, 0, pos.y), Kit.CREAM); Sfx.play("poof"); hud.shout("Got them! +%d" % d.pts, "New disguise on. Blend in before they recover.", Kit.YELLOW)
	if d.who == Net.my_seat:
		stunned = d.secs; vel = Vector2.ZERO; _shake = 0.5; hud.dim(0.8); hud.shout("Stunned!", "They saw you coming, and they've changed disguise", Kit.RED, 3.0)

# ---------------------------------------------------------------- gadgets and surprises
func _thing(id: int, mesh: Mesh, at: Vector2, y: float) -> MeshInstance3D:
	var m := MeshInstance3D.new(); m.mesh = mesh; m.position = Vector3(at.x, y, at.y); props.add_child(m)
	_things[id] = m
	return m

func _crate(d: Array) -> void:
	var b := Bag.new()
	b.box(Vector3.ZERO, Vector3(0.6, 0.6, 0.6), Color("7a4fd0"))
	for r in [0.0, PI / 2]: b.box(Vector3.ZERO, Vector3(0.63, 0.63, 0.15), Kit.YELLOW, Vector3(0, r, 0))
	for s in [-1, 1]: b.ball(Vector3(s * 0.13, 0.38, 0), 0.13, Kit.YELLOW, Vector3(1.2, 0.75, 0.6), 8)
	_thing(d[0], b.commit(), Vector2(d[1], d[2]), 0.75).set_meta("spin", true)

func _drop_thing(id: int) -> void:
	if not _things.has(id): return
	_puff(_things[id].position - Vector3(0, 0.6, 0), Kit.YELLOW)
	_things[id].queue_free(); _things.erase(id)

func _fx(kind: int, id: int, at: Vector2) -> void:
	var p3 := Vector3(at.x, 0, at.y)
	match kind:
		Sim.BOOMBOX:
			Sfx.play_at("boombox", props, p3 + Vector3.UP, 6)
			var b := Bag.new()
			b.box(Vector3.ZERO, Vector3(0.9, 0.5, 0.28), Color("2b2733")); b.box(Vector3(0, 0.36, 0), Vector3(0.6, 0.06, 0.06), Color("b9a9b8"))
			for x in [-0.26, 0.26]:
				for z in [-0.15, 0.15]: b.cyl(Vector3(x, 0, z), 0.17, 0.17, 0.04, Kit.YELLOW, 14, Vector3(PI / 2, 0, 0))
			var m := _thing(id, b.commit(), at, 0.27)
			var t := m.create_tween().set_loops(16)
			t.tween_property(m, "scale", Vector3.ONE * 1.25, 0.1); t.tween_property(m, "scale", Vector3.ONE, 0.34)
			get_tree().create_timer(7.0).timeout.connect(_drop_thing.bind(id))
			if at.distance_to(pos) < 11.0: hud.shout("Boombox!", "The crowd here is dancing. Press 2 or stick out.", Kit.YELLOW, 2.4)
			else: hud.feed("Someone switched on a boombox")
		Sim.SMOKE:
			Sfx.play_at("poof", props, p3, 8); hud.feed("Someone threw a smoke bomb"); _smokes.append([at, 6.0])
			var holder := Node3D.new(); holder.position = p3; props.add_child(holder)
			var mt := StandardMaterial3D.new(); mt.albedo_color = Color(0.93, 0.9, 0.95, 0.9); mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.cull_mode = BaseMaterial3D.CULL_DISABLED
			var sm := SphereMesh.new(); sm.radius = 1.5; sm.height = 3.0; sm.radial_segments = 14; sm.rings = 7; sm.material = mt
			for i in 16:
				var q := MeshInstance3D.new(); q.mesh = sm; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var a := i * 2.4; var r := sqrt(i / 16.0) * 3.6
				q.position = Vector3(cos(a) * r, 0.9 + (i % 3) * 0.55, sin(a) * r); q.scale = Vector3.ONE * 0.01; holder.add_child(q)
				var t := q.create_tween()
				t.tween_property(q, "scale", Vector3.ONE * (0.85 + (i % 4) * 0.12), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				t.tween_interval(4.9); t.tween_property(q, "scale", Vector3.ONE * 0.01, 0.7)
			var gone := holder.create_tween(); gone.tween_interval(6.1); gone.tween_callback(holder.queue_free)
		Sim.BANANA:
			var b := Bag.new()
			for i in 4: b.pill(Vector3(cos(i * PI / 2) * 0.17, 0.05, sin(i * PI / 2) * 0.17), 0.06, 0.38, Color("ffd83a"), Vector3(PI / 2, PI / 2 - i * PI / 2, 0))
			b.cyl(Vector3(0, 0.12, 0), 0.03, 0.08, 0.16, Color("e8b820"), 8)
			_thing(id, b.commit(), at, 0.02)

func _event(kind: String, secs: float, e: int) -> void:
	Sfx.play("gong", -5)
	match kind:
		"mob": Sfx.play("boombox", -4); hud.shout("Flash mob!", "Everyone's dancing. Press 2 or you'll stick out.", Kit.YELLOW, 3.5)
		"stampede": hud.shout("Stampede!", "The whole crowd is running. Run all you like.", Kit.YELLOW, 3.5)
		"dark": _dark = secs; _lights(true); hud.shout("Lights out!", "Somebody forgot to pay the bill", Kit.YELLOW, 3.0)
		"golden": _golden(e); hud.shout("Golden guest!", "First to bonk them gets a bonus, but everyone will see", Kit.YELLOW, 3.5)

func _golden(e: int) -> void:
	if _gold >= 0 and _gold < rigs.size(): rigs[_gold].tint(null)
	_gold = e
	if e < 0 or e >= rigs.size(): return
	if _gold_mat == null:
		_gold_mat = StandardMaterial3D.new(); _gold_mat.albedo_color = Color("ffc928"); _gold_mat.roughness = 0.3
		_gold_mat.emission_enabled = true; _gold_mat.emission = Color("d98a00"); _gold_mat.emission_energy_multiplier = 0.5
	rigs[e].tint(_gold_mat)

func _lights(off: bool, now := false) -> void:
	if not off: _dark = 0.0
	for c in world.get_children():
		if c is DirectionalLight3D: _dim_to(c, "light_energy", 0.04, off, now)
		elif c is WorldEnvironment:
			_dim_to(c.environment, "ambient_light_energy", 0.14, off, now)
			_dim_to(c.environment, "background_energy_multiplier", 0.06, off, now)

func _dim_to(o: Object, prop: String, low: float, off: bool, now: bool) -> void:
	if not o.has_meta(prop): o.set_meta(prop, o.get(prop))
	var to: float = low if off else o.get_meta(prop)
	if now: o.set(prop, to)
	else: create_tween().tween_property(o, prop, to, 0.5)

func _in_smoke(at: Vector2) -> bool:
	return _smokes.any(func(q): return q[0].distance_to(at) < Sim.SMOKE_R)

func _puff(at: Vector3, col: Color) -> void:
	var p := CPUParticles3D.new(); p.one_shot = true; p.explosiveness = 0.95; p.amount = 26; p.lifetime = 0.8
	var m := SphereMesh.new(); m.radius = 0.16; m.height = 0.32; m.radial_segments = 8; m.rings = 4
	var mt := StandardMaterial3D.new(); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.albedo_color = col.lightened(0.35); m.material = mt
	p.mesh = m; p.direction = Vector3.UP; p.spread = 80; p.initial_velocity_min = 2; p.initial_velocity_max = 5; p.gravity = Vector3(0, -6, 0)
	var c := Curve.new(); c.add_point(Vector2(0, 1)); c.add_point(Vector2(1, 0)); p.scale_amount_curve = c
	add_child(p); p.position = at + Vector3(0, 0.7, 0); p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)

func _expose(seat: int, e: int, secs: float) -> void:
	if seat == Net.my_seat:
		seen = secs
		return
	if _mark.has(e): _mark[e][0].queue_free()
	var l := Label3D.new(); l.text = "%s\n▼" % _name(seat); l.font = Kit.head(); l.font_size = 72; l.outline_size = 26; l.pixel_size = 0.0055
	l.modulate = Kit.SEATS[seat]; l.outline_modulate = Kit.INK; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.fixed_size = false
	l.position.y = 2.9; rigs[e].add_child(l); _mark[e] = [l, secs]

func _clear_marks() -> void:
	for e in _mark:
		if is_instance_valid(_mark[e][0]): _mark[e][0].queue_free()
	_mark.clear()

# ---------------------------------------------------------------- frame
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.physical_keycode == KEY_ESCAPE and phase != "final": _toggle_menu(); return
		if voting and phase == "over" and ev.physical_keycode in [KEY_1, KEY_2, KEY_3]:
			hud.mine = ev.physical_keycode - KEY_1; Net.send_host("vote", hud.mine); Sfx.play("click"); return
		if alive and stunned <= 0:
			if ev.physical_keycode == KEY_Q and "props" in mods and phase == "play" and not hud.menu: vel = Vector2.ZERO; Net.send_host("prop"); return
			if prop_secs > 0: return
			match ev.physical_keycode:
				KEY_1: emote = 0 if emote == 1 else 1
				KEY_2: emote = 0 if emote == 2 else 2
				KEY_E:
					if gadget >= 0 and phase == "play" and not hud.menu: Net.send_host("use")
	if hud.menu or phase == "final": return
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look.x -= ev.relative.x * 0.0026 * App.look_speed
		look.y = clampf(look.y - ev.relative.y * 0.0022 * App.look_speed, -1.1, 0.35)
	if ev is InputEventMouseButton and ev.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; return
		if ev.button_index == MOUSE_BUTTON_LEFT: _act("hit")
		elif ev.button_index == MOUSE_BUTTON_RIGHT: _act("stun")

func _toggle_menu() -> void:
	hud.toggle_menu(_toggle_menu, func():
		App.save()
		if Net.is_host: Net.end_game()
		else: Net.leave("You left the party."))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if hud.menu else Input.MOUSE_MODE_CAPTURED

func _act(what: String) -> void:
	if phase != "play" or aimed < 0 or not alive or stunned > 0 or cool > 0: return
	if what == "hit" and "onebonk" in mods and swings <= 0: Sfx.play("wrong", -8); hud.shout("No hammer!", "Grab a present to get another", Kit.RED, 1.8); return
	Net.send_host(what, aimed)
	cool = 0.6; swing = 0.4; emote = 0
	if what == "hit": Sfx.play("swing", -6)
	var d := Vector2(rigs[aimed].position.x, rigs[aimed].position.z) - pos
	yaw = atan2(-d.x, -d.y)

func _physics_process(dt: float) -> void:
	if Net.is_host and sim == null and phase == "wait":
		_wait += dt
		var all := Net.roster.all(func(r): return r.bot or r.get("gone", false) or _ready_seats.has(r.seat))
		if all or _wait > 20.0:
			sim = Sim.new()
			sim.out.connect(func(seat, type, d, rel):
				if seat < 0: Net.send_all(type, d, rel)
				else: Net.send_to(seat, type, d, rel))
			sim.start(Net.roster.map(func(r): return {"seat": r.seat, "name": r.name, "bot": r.bot or r.get("gone", false), "hammer": r.get("hammer", 0)}), _options)
	if sim:
		_acc += dt
		while _acc >= 1.0 / 30.0: _acc -= 1.0 / 30.0; sim.tick(1.0 / 30.0)

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	if phase == "final": _podium_cam(dt); return
	if phase == "wait": return
	left -= dt; cool -= dt; seen -= dt; swing -= dt; hud.clock(left)
	hud.radar.facing = -look.x
	hud.heart(heart if alive else 0.0, dt)
	if stunned > 0:
		stunned -= dt
		if stunned <= 0: hud.dim(0.0)
	for q in _smokes: q[1] -= dt
	_smokes = _smokes.filter(func(q): return q[1] > 0)
	if _dark > 0:
		_dark -= dt
		if _dark <= 0: _lights(false)
	for id in _things:
		if _things[id].has_meta("spin"):
			_things[id].rotation.y += dt * 1.8
			_things[id].position.y = 0.75 + sin(Time.get_ticks_msec() * 0.003 + id) * 0.09
	_move(dt)
	_draw_people(dt)
	_aim()
	_camera(dt)
	for e in _mark.keys():
		_mark[e][1] -= dt
		if _mark[e][1] <= 0 or not is_instance_valid(_mark[e][0]):
			if is_instance_valid(_mark[e][0]): _mark[e][0].queue_free()
			_mark.erase(e)

func _is_prop() -> bool: return me >= 0 and me < rigs.size() and rigs[me].outfit >= Outfits.PROP

func _key(k: int) -> float: return 1.0 if Input.is_physical_key_pressed(k) else 0.0

func _move(dt: float) -> void:
	if me < 0: return
	var wish := Vector2.ZERO; var run := false
	if alive and stunned <= 0 and not hud.menu and phase in ["mingle", "play"]:
		if App.args.has("autoplay"):
			var a := _autoplay(dt); wish = a[0]; run = a[1]
		else:
			var i := Vector2(_key(KEY_D) - _key(KEY_A), _key(KEY_S) - _key(KEY_W)).limit_length(1)
			wish = i.rotated(-look.x)
			run = Input.is_physical_key_pressed(KEY_SHIFT) and wish != Vector2.ZERO
	if swing > 0: wish = Vector2.ZERO
	if _is_prop(): # objects can't walk, and the crowd can't shove them
		vel = Vector2.ZERO
		_send += dt
		if _send >= 0.05 and alive: _send = 0; Net.send_host("me", [Time.get_ticks_msec() / 1000.0, pos.x, pos.y, yaw, 0, me], false)
		return
	if "feet" in mods and wish != Vector2.ZERO: wish = wish.rotated(Sim.sway(Time.get_ticks_msec() / 1000.0))
	if wish != Vector2.ZERO: emote = 0
	vel = vel.move_toward(wish * (Sim.RUN if run else Sim.WALK), 14.0 * dt)
	var push := Vector2.ZERO
	for e in rigs.size(): # gently slide round people, the same way the crowd does
		if e == me or not rigs[e].visible or rigs[e].state == Rig.DEAD: continue
		var d := pos - Vector2(rigs[e].position.x, rigs[e].position.z)
		var l := d.length()
		if l < 0.72 and l > 0.01: push += d / l * (0.85 - l) * 3.0
	pos = Plaza.push_out(pos + (vel + (push if alive else Vector2.ZERO)) * dt)
	if vel.length() > 0.4: yaw = lerp_angle(yaw, atan2(-vel.x, -vel.y), 1.0 - exp(-dt * 10.0))
	_send += dt
	if _send >= 0.05 and alive:
		_send = 0
		Net.send_host("me", [Time.get_ticks_msec() / 1000.0, pos.x, pos.y, yaw, emote | (4 if run else 0), me], false)
	if vel.length() > 1.0:
		_step += dt * vel.length()
		if _step > 1.35: _step = 0; Sfx.play("step", -16 if vel.length() < 3 else -9, randf_range(.85, 1.15))

func _draw_people(dt: float) -> void:
	var s := play.sample(dt)
	if s.is_empty(): return
	var a: PackedByteArray = s[0]; var b: PackedByteArray = s[1]; var f: float = s[2]
	if a.size() != 4 + rigs.size() * 6 or b.size() != a.size(): return
	for e in rigs.size():
		var o := 4 + e * 6; var r: Node3D = rigs[e]
		var st: int = b[o + 5] if f > 0.5 else a[o + 5]
		if e == me:
			if swing > 0 and st < Rig.SWING: st = Rig.SWING
			elif st <= Rig.DANCE: st = emote
			r.set_state(st if alive or st >= Rig.DEAD else Rig.DEAD)
			r.visible = st != Rig.HIDDEN
			r.position = Vector3(pos.x, 0, pos.y); r.rotation.y = yaw; r.speed = vel.length(); r.animate(dt)
			continue
		var p0 := Vector2(a.decode_u16(o), a.decode_u16(o + 2)) / 1000.0 - Vector2(30, 30)
		var p1 := Vector2(b.decode_u16(o), b.decode_u16(o + 2)) / 1000.0 - Vector2(30, 30)
		var p := p1 if p0.distance_to(p1) > 1.5 else p0.lerp(p1, f)
		var was := Vector2(r.position.x, r.position.z)
		r.set_state(st)
		r.visible = st != Rig.HIDDEN # every frame: someone who never changes pose must still be drawn
		r.position = Vector3(p.x, 0, p.y)
		r.rotation.y = lerp_angle(a[o + 4] / 256.0 * TAU, b[o + 4] / 256.0 * TAU, f)
		r.speed = lerpf(r.speed, minf(6.0, was.distance_to(p) / maxf(dt, 0.001)), 1.0 - exp(-dt * 12.0))
		if st != Rig.HIDDEN and not (frozen and r.speed < 0.3 and st <= Rig.DANCE or frozen and st == Rig.LOOK): r.animate(dt)
	if App.args.has("autoplay"): _self_check(b, a)

## Test runs only: is everyone drawn, and does the host agree where I am?
var _worst := [0, 0.0, 0]
var _calm := 0
func _self_check(a: PackedByteArray, was: PackedByteArray) -> void:
	for e in rigs.size():
		if a[4 + e * 6 + 5] != Rig.HIDDEN and was[4 + e * 6 + 5] != Rig.HIDDEN and e != me and not rigs[e].visible: _worst[0] += 1
	_calm = _calm + 1 if alive and stunned <= 0 and phase == "play" else 0
	if _calm > 90:
		_worst[1] = maxf(_worst[1], pos.distance_to(Vector2(a.decode_u16(4 + me * 6), a.decode_u16(6 + me * 6)) / 1000.0 - Vector2(30, 30)))
	_worst[2] += 1

func _aim() -> void:
	aimed = -1
	if phase == "play" and alive and stunned <= 0 and me >= 0 and not _in_smoke(pos) and not _is_prop():
		var fwd := Vector2(-sin(look.x), -cos(look.x)); var best := 99.0
		for e in rigs.size():
			if e == me or rigs[e].state >= Rig.DEAD and rigs[e].state != Rig.LOOK or not rigs[e].visible: continue
			var d := Vector2(rigs[e].position.x, rigs[e].position.z) - pos
			if d.length() > (SEE_REACH + 0.6 if "heads" in mods else SEE_REACH) or _in_smoke(pos + d) or Sim.in_tunnel(pos + d) or Plaza.blocked(pos, pos + d): continue
			var ang := absf(fwd.angle_to(d))
			if ang > 1.15: continue
			var s := ang * 1.4 + d.length() * 0.5
			if s < best: best = s; aimed = e
	_ring.visible = aimed >= 0
	if aimed >= 0:
		_ring.position = rigs[aimed].position + Vector3(0, 0.06, 0)
		var ok: bool = contract != null and rigs[aimed].outfit == contract.outfit
		_ring.material_override.albedo_color = Kit.RED if ok else Kit.CREAM
		hud.prompt("Left click: bonk     Right click: stun if they're hunting you" if cool <= 0 else "Catching your breath")
	elif phase == "over": hud.prompt("")
	elif seen > 0: hud.prompt("Everyone can see you for %d more" % ceili(seen))
	elif prop_secs > 0: hud.prompt("You're an object for %d more. Press Q to pop out." % ceili(prop_secs))
	elif not alive: hud.prompt("Back in %d" % maxi(1, ceili(respawn)))
	elif phase == "mingle": hud.prompt("WASD to walk, Shift to run, 1 to wave, 2 to dance. Blend in!")
	elif "onebonk" in mods and swings <= 0: hud.prompt("No hammer. Find a present!")
	elif "props" in mods and prop_left > 0 and phase == "play": hud.prompt("Q: hide as an object, once per life")
	else: hud.prompt("")

func _camera(dt: float) -> void:
	if me < 0: return
	respawn -= dt
	var head := Vector3(pos.x, 1.55, pos.y)
	var b := Basis.from_euler(Vector3(look.y, look.x, 0))
	var shoulder := Plaza.camera_clear(head, head + b * Vector3(0.5, 0, 0))
	var want := Plaza.camera_clear(shoulder, shoulder + b * Vector3(0, 0.15, 3.7))
	want.y = maxf(want.y, 0.35)
	cam.position = want if cam.position.distance_to(want) > 6 else cam.position.lerp(want, 1.0 - exp(-dt * 30.0))
	cam.basis = b
	_shake = maxf(0, _shake - dt)
	if _shake > 0: cam.rotate_object_local(Vector3.FORWARD, sin(_shake * 70) * _shake * 0.09)
	if stunned > 0: cam.rotate_object_local(Vector3.FORWARD, sin(stunned * 3.0) * 0.12)
	# people standing right in front of the lens are skipped, so the crowd never blocks the view
	var eye := Vector2(cam.position.x, cam.position.z)
	for e in rigs.size():
		if e == me: continue
		var q := Vector2(rigs[e].position.x, rigs[e].position.z)
		var gap := q.distance_to(eye)
		rigs[e].set_shown(gap > 1.1 and not (gap < eye.distance_to(pos) - 0.35 and Geometry2D.get_closest_point_to_segment(q, eye, pos).distance_to(q) < 0.5))
	# hide our own body when the camera is squeezed right up against it
	rigs[me].visible = rigs[me].state != Rig.HIDDEN and cam.position.distance_to(head) > 0.8
	cam.fov = lerpf(cam.fov, 74.0 if vel.length() > 3 else 68.0, 1.0 - exp(-dt * 6))

# ---------------------------------------------------------------- podium
func _final(d: Array) -> void:
	if App.args.has("autoplay"): print("CHECK undrawn=%d worst-position-gap=%.2fm frames=%d" % _worst); print("FINAL ", d.map(func(p): return [p.name, p.score, p.kills, p.stuns, p.oops]))
	phase = "final"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if hud.menu: hud.toggle_menu(Callable(), Callable())
	for i in d.size():
		if d[i].seat == Net.my_seat: App.record({"matches": 1, "wins": int(i == 0 and d[i].score > 0), "bonks": d[i].kills, "oops": d[i].oops, "missions": d[i].missions, "best": d[i].best}, hud)
	_ring.visible = false; hud.set_playing(false); hud.heart(0, 1); hud.dim(0)
	Sfx.play("win")
	var hs := [1.25, 0.85, 0.5, 0.0]; var xs := [0.0, -1.7, 1.7, 3.3]
	for i in d.size():
		var h: float = hs[i]
		if h > 0:
			var m := BoxMesh.new(); m.size = Vector3(1.5, h, 1.5)
			var mt := StandardMaterial3D.new(); mt.albedo_color = Kit.SEATS[d[i].seat]; m.material = mt
			var b := MeshInstance3D.new(); b.mesh = m; b.position = Vector3(xs[i], 1.05 + h / 2, -19.4); add_child(b)
		var r := Rig.new(); add_child(r); r.dress(d[i].outfit, d[i].skin); r.position = Vector3(xs[i], 1.05 + h, -19.4); r.rotation.y = PI
		r.set_state([Rig.DANCE, Rig.WAVE, Rig.IDLE, Rig.STUNNED][i]); _podium.append(r)
		var l := Label3D.new(); l.text = d[i].name; l.font = Kit.head(); l.font_size = 64; l.outline_size = 22; l.pixel_size = 0.005; l.modulate = Kit.SEATS[d[i].seat].lightened(0.2); l.outline_modulate = Kit.INK
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.position.y = 2.75; r.add_child(l)
	var bs := []
	if Net.is_host:
		bs.append(Kit.button("Play again", func(): Net.start_game("hitlist", _options), true)); bs.append(Kit.button("Back to lobby", func(): Net.end_game()))
	else: bs.append(Kit.label("Waiting for the host", 20, Kit.DIM, false, true))
	var tie: bool = d.size() > 1 and d[0].score == d[1].score
	hud.table(d, "It's a tie!" if tie else "%s wins!" % d[0].name, "Best single bonk: %d points" % d.map(func(p): return p.best).max(), true, bs)

func _podium_cam(dt: float) -> void:
	_spin += dt
	cam.fov = 50
	cam.look_at_from_position(Vector3(3.9 + sin(_spin * 0.4) * 0.8, 3.3, -8.4), Vector3(3.9, 2.3, -19.4))
	for r in _podium: r.animate(dt)
	for r in rigs: r.animate(dt)

# ---------------------------------------------------------------- self-playing copy, for tests
func _autoplay(dt: float) -> Array:
	_auto_t -= dt
	if contract == null or phase != "play": return [Vector2.ZERO, false]
	var goal := Vector2.ZERO; var bd := INF; var who := -1
	for e in rigs.size():
		if e != me and rigs[e].visible and rigs[e].outfit == contract.outfit and rigs[e].state < Rig.DEAD:
			var q := Vector2(rigs[e].position.x, rigs[e].position.z); var dd := q.distance_to(pos)
			if dd < bd: bd = dd; goal = q; who = e
	if who < 0: return [Vector2.ZERO, false]
	var next: Vector2 = Plaza.path(pos, goal)[0]
	look.x = lerp_angle(look.x, atan2(-(goal - pos).x, -(goal - pos).y), 1.0 - exp(-dt * 4))
	if bd < 1.8 and aimed == who and _auto_t <= 0: _auto_t = randf_range(3, 8); _act("hit" if randf() < 0.8 else "stun")
	return [(next - pos).normalized() if bd > 1.4 else Vector2.ZERO, bd > 14]
