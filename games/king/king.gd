extends Node3D
## What each King Thief player sees. The host also runs sim.gd.
const Kit = preload("res://ui/kit.gd")
const Arena = preload("res://games/king/arena.gd")
const Sim = preload("res://games/king/sim.gd")
const Hud = preload("res://games/hitlist/hud.gd")
const Rig = preload("res://games/hitlist/rig.gd")
const Outfits = preload("res://games/hitlist/outfits.gd")
const Bag = preload("res://core/mesh_bag.gd")
const Playback = preload("res://core/playback.gd")
const LOOKS := [3, 6, 1, 7] # banker, wizard, fisherman, disco king

var sim: RefCounted
var hud: CanvasLayer
var arena := Arena.new()
var cam := Camera3D.new()
var play := Playback.new(0.1)
var body: Dictionary = Arena.body(Vector3.ZERO)
var yaw := 0.0
var look := Vector2(0, -0.42)
var seq := 0
var down := false
var holder := -1
var phase := "wait"
var left := 0.0
var cool := 0.0
var swing := 0.0
var item := -1
var twist := ""
var age := 0.0
var wind := Vector2.ZERO
var hurt := 0.0
var _jump := 0.0
var _tiles := {}     # tile -> MeshInstance3D
var _shaking := {}   # tile -> seconds
var _rigs := {}      # seat -> rig
var _things := {}    # id -> [node, velocity]
var _balls: Array = [] # [from, velocity, age, node]
var _crown: MeshInstance3D
var _beam: MeshInstance3D
var _bars := Node3D.new()
var _streaks: CPUParticles3D
var _world := Node3D.new()
var _ready_seats := {}
var _options := {}
var _wait := 0.0
var _send := 0.0
var _shake := 0.0
var _spin := 0.0
var _podium: Array = []
var _auto := 0.0
var _worst := 0.0
var _wind_angle := 0.0

func begin(options: Dictionary) -> void:
	_options = options
	Outfits.big_heads = false
	add_child(cam); cam.fov = 66; cam.position = Vector3(0, 14, 22); cam.look_at(Vector3.ZERO); cam.current = true
	hud = Hud.new(); hud.lite = true; add_child(hud); hud.radar.visible = false
	hud.columns = [["Crown", "time"], ["Robberies", "shoves"], ["Falls", "falls"]]
	hud.GADGETS = [["Boxing glove", "Fires a long way"], ["Bomb", "Throw it, then run"], ["Swap", "Trade places and take the crown"]]
	hud.shout("King Thief", "Waiting for everyone to load", Kit.CREAM, 30.0)
	add_child(_world); Arena.scenery(self)
	_crown = MeshInstance3D.new(); _crown.mesh = Arena.crown_mesh(); add_child(_crown)
	var c := CylinderMesh.new(); c.top_radius = 0.35; c.bottom_radius = 0.35; c.height = 40
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(1, 0.82, 0.25, 0.28); c.material = m
	_beam = MeshInstance3D.new(); _beam.mesh = c; _beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(_beam)
	_make_bars(); _make_wind()
	Net.game_message.connect(_on_msg)
	Net.seat_left.connect(func(seat): if sim: sim.seat_to_bot(seat))
	Sfx.music(true)
	Net.send_host("ready")

func _make_bars() -> void:
	var b := Bag.new()
	for s in [-1, 1]:
		for k in 8: b.cyl(Vector3(s * (Arena.BAR_IN + 0.64 + k * 1.28), 0, 0), 0.32, 0.32, 1.28, Color("f0442e") if k % 2 else Color("fff1d6"), 12, Vector3(0, 0, PI / 2))
		b.ball(Vector3(s * Arena.BAR_IN, 0, 0), 0.5, Color("ffc21a")); b.ball(Vector3(s * Arena.BAR_OUT, 0, 0), 0.5, Color("ffc21a"))
	var m := MeshInstance3D.new(); m.mesh = b.commit(); _bars.add_child(m); _bars.position.y = Arena.BAR_Y; _bars.visible = false; add_child(_bars)

func _make_wind() -> void:
	_streaks = CPUParticles3D.new(); _streaks.amount = 70; _streaks.lifetime = 1.6; _streaks.emitting = false; _streaks.local_coords = false
	var m := BoxMesh.new(); m.size = Vector3(0.04, 0.04, 1.6)
	var mt := StandardMaterial3D.new(); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mt.albedo_color = Color(1, 1, 1, 0.55); m.material = mt
	_streaks.mesh = m; _streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; _streaks.emission_box_extents = Vector3(16, 4, 16); _streaks.gravity = Vector3.ZERO; _streaks.spread = 3
	_streaks.initial_velocity_min = 14; _streaks.initial_velocity_max = 20; _streaks.direction = Vector3(0, 0, -1); _streaks.position.y = 3
	add_child(_streaks)

# ---------------------------------------------------------------- messages
func _name(seat: int) -> String: return Net.seat_info(seat).get("name", "Someone")
func _mine() -> bool: return holder == Net.my_seat

func _on_msg(from: int, type: String, d: Variant) -> void:
	if type == "ready":
		if Net.is_host: _ready_seats[from] = true
		return
	if type in ["me", "shove", "use", "ouch"]:
		if sim: sim.input(from, type, d)
		return
	if from != 0: return
	match type:
		"round": _round(d)
		"put":
			var far: bool = body.p.distance_to(d[0]) > 0.1
			body = Arena.body(d[0]); yaw = d[1]; seq = d[2]; down = false
			if far: look.x = yaw
		"snap": play.push(d[0], d)
		"go": phase = "play"; left = d; Sfx.play("gong"); hud.shout("Grab the crown!", "Hold it to score. Knock it off anyone else.", Kit.YELLOW)
		"hud":
			left = d[0]
			var names := {}
			for r in Net.roster: names[r.seat] = r.name
			hud.scores(d[1], Net.my_seat, names)
		"crown":
			holder = d
			if d >= 0:
				Sfx.play("crown", -2 if d == Net.my_seat else -8)
				if _mine(): hud.shout("You're the king!", "Run. You can't swing while you're wearing it.", Kit.YELLOW, 2.0)
				else: hud.feed("%s has the crown" % _name(d), Kit.SEATS[d].lightened(0.3))
		"robbed": hud.feed("%s knocked the crown off %s" % [_name(d[0]), _name(d[1])], Kit.SEATS[d[0]].lightened(0.3))
		"swing":
			if d != Net.my_seat: _at("swing", d)
		"knock": _reel(d)
		"hit":
			_at("bonk", d); _puff(_rig(d).position + Vector3(0, 0.6, 0), Kit.CREAM)
			if d == Net.my_seat: _shake = 0.35
		"fell":
			_puff(_rig(d[0]).position, Kit.SEATS[d[0]])
			if d[0] == Net.my_seat: down = true; Sfx.play("wrong", -4); hud.shout("Off you go", "%s sent you flying" % _name(d[1]) if d[1] >= 0 and d[1] != Net.my_seat else "Mind the edge", Kit.RED, 1.7)
			elif d[1] == Net.my_seat: hud.feed("You sent %s flying: 15 points" % _name(d[0]), Kit.YELLOW)
		"twist": _twist(d[0]); _wind_angle = d[1]
		"tile": _tile(d[0], d[1])
		"ball":
			var n := MeshInstance3D.new(); var b := Bag.new(); b.ball(Vector3.ZERO, 0.85, Color("3a3346"), Vector3.ONE, 14); b.ball(Vector3(0.25, 0.35, 0.45), 0.42, Color("6a6080"), Vector3.ONE, 8); n.mesh = b.commit(); _world.add_child(n)
			n.position = d[0]; _balls.append([d[0], d[1], 0.0, n]); Sfx.play_at("cannon", self, d[0].lerp(Vector3.ZERO, 0.5), 4)
		"box": _box(d[0], d[1])
		"gone":
			if _things.has(d): _puff(_things[d][0].position, Kit.YELLOW); _things[d][0].queue_free(); _things.erase(d)
		"item":
			item = d; hud.gadget(d)
			if d >= 0: Sfx.play("pickup", -4)
		"glove":
			var b := Bag.new(); b.ball(Vector3.ZERO, 0.42, Kit.RED, Vector3(1, 0.9, 1.15), 12); b.ball(Vector3(0.32, 0.05, 0.1), 0.2, Kit.RED); b.cyl(Vector3(0, 0, 0.5), 0.27, 0.3, 0.3, Kit.CREAM, 12, Vector3(PI / 2, 0, 0))
			var n := _thing(d[0], b.commit(), d[1], d[2]); n.look_at(d[1] + d[2]); Sfx.play_at("swing", self, d[1], 8)
		"bomb":
			var b := Bag.new(); b.ball(Vector3.ZERO, 0.38, Color("2a2433"), Vector3.ONE, 12); b.cyl(Vector3(0, 0.42, 0), 0.06, 0.09, 0.18, Color("ffc21a"), 8); b.ball(Vector3(0, 0.56, 0), 0.1, Kit.RED, Vector3.ONE, 6)
			_thing(d[0], b.commit(), d[1], Vector3.ZERO).set_meta("fall", d[2]); Sfx.play_at("swing", self, d[1], 4)
		"boom":
			if _things.has(d[0]): _things[d[0]][0].queue_free(); _things.erase(d[0])
			Sfx.play_at("cannon", self, d[1], 10); _puff(d[1], Kit.YELLOW, 3.0); _puff(d[1], Kit.RED, 2.0)
			if d[1].distance_to(body.p) < 12: _shake = 0.5
		"swap":
			_puff(d[2], Kit.CREAM); _puff(d[3], Kit.CREAM); Sfx.play("poof"); hud.feed("%s swapped places with %s" % [_name(d[0]), _name(d[1])], Kit.YELLOW)
		"feed": hud.feed(d)
		"over":
			phase = "over"; left = d.secs; _twist(""); Sfx.play("gong"); hud.hush(); hud.prompt("")
			if d.last: hud.shout("Time!", "Counting the crown jewels")
			else: hud.table(d.table, "Round over", "The next arena is on its way", false)
		"final": _final(d)

func _rig(seat: int) -> Node3D:
	if not _rigs.has(seat):
		var r := Rig.new(); add_child(r); r.dress(LOOKS[seat], seat); r.hammer = Net.seat_info(seat).get("hammer", 0); _rigs[seat] = r
		var l := Label3D.new(); l.text = _name(seat); l.font = Kit.head(); l.font_size = 48; l.outline_size = 18; l.pixel_size = 0.0055; l.modulate = Kit.SEATS[seat].lightened(0.15); l.outline_modulate = Kit.INK
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.position.y = 2.55; l.visible = seat != Net.my_seat; r.add_child(l)
		var t := TorusMesh.new(); t.inner_radius = 0.42; t.outer_radius = 0.54; t.rings = 24; t.ring_segments = 6
		var mt := StandardMaterial3D.new(); mt.albedo_color = Kit.SEATS[seat]; mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; t.material = mt
		var o := MeshInstance3D.new(); o.mesh = t; o.position.y = 0.05; o.scale.y = 0.3; r.add_child(o)
	return _rigs[seat]

func _round(d: Dictionary) -> void:
	phase = "ready"; left = d.secs; holder = -1; item = -1; down = false; hud.gadget(-1); hud.clear_table(); play.clear(); _twist("")
	if not hud.menu: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for c in _world.get_children(): c.queue_free()
	_tiles.clear(); _shaking.clear(); _things.clear(); _balls.clear()
	arena.load_map(d.map)
	for t in arena.solid_tiles():
		var m := MeshInstance3D.new(); m.mesh = Arena.tile_mesh(arena.base[t], t); m.position = arena.top(t); _world.add_child(m); _tiles[t] = m
	for r in Net.roster: _rig(r.seat)
	hud.round_info("Round %d of %d" % [d.i + 1, d.of])
	hud.shout(Arena.MAPS[d.map].name, Arena.MAPS[d.map].line, Kit.YELLOW, 4.5)

func _at(sound: String, seat: int) -> void: Sfx.play_at(sound, self, _rig(seat).position + Vector3.UP, 2, randf_range(0.92, 1.08))

func _reel(v: Vector3) -> void:
	body.v = v; body.ground = false; body.air = 1.0; body.reel = 0.5; _shake = 0.4

func _twist(which: String) -> void:
	twist = which; age = 0.0; _bars.visible = false; _streaks.emitting = false; wind = Vector2.ZERO
	for t in _tiles: _tiles[t].material_override = null
	if which == "": return
	Sfx.play("whistle", -6); hud.shout(Sim.TWISTS[which][0], Sim.TWISTS[which][1], Kit.YELLOW, 2.8)
	if which == "ice":
		var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = false; m.albedo_color = Color("9fd3ee"); m.metallic = 0.0; m.roughness = 0.12
		for t in _tiles: _tiles[t].material_override = m
	if which == "wind": _streaks.emitting = true

func _tile(t: int, st: int) -> void:
	if not _tiles.has(t): return
	var m: MeshInstance3D = _tiles[t]
	match st:
		1:
			var r := StandardMaterial3D.new(); r.albedo_color = Color("ff5a48"); m.material_override = r; _shaking[t] = 1.7
		2:
			_shaking.erase(t); arena.gone[t] = true
			var tw := m.create_tween(); tw.tween_property(m, "position:y", arena.base[t] - 26.0, 0.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		0:
			m.material_override = null; m.position = arena.top(t) - Vector3(0, 8, 0)
			var tw := m.create_tween(); tw.tween_property(m, "position:y", arena.base[t], 0.35).set_ease(Tween.EASE_OUT)
			arena.gone.erase(t)

func _thing(id: int, mesh: Mesh, at: Vector3, v: Vector3) -> MeshInstance3D:
	var n := MeshInstance3D.new(); n.mesh = mesh; _world.add_child(n); n.position = at; _things[id] = [n, v]
	return n

func _box(id: int, at: Vector3) -> void:
	var b := Bag.new(); b.box(Vector3.ZERO, Vector3(0.7, 0.7, 0.7), Color("7a4fd0"))
	for r in [0.0, PI / 2]: b.box(Vector3.ZERO, Vector3(0.73, 0.73, 0.17), Kit.YELLOW, Vector3(0, r, 0))
	_thing(id, b.commit(), at + Vector3(0, 0.8, 0), Vector3.ZERO).set_meta("spin", true)

func _puff(at: Vector3, col: Color, size := 1.0) -> void:
	var p := CPUParticles3D.new(); p.one_shot = true; p.explosiveness = 0.95; p.amount = 24; p.lifetime = 0.7
	var m := SphereMesh.new(); m.radius = 0.16 * size; m.height = 0.32 * size; m.radial_segments = 8; m.rings = 4
	var mt := StandardMaterial3D.new(); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.albedo_color = col.lightened(0.3); m.material = mt
	p.mesh = m; p.direction = Vector3.UP; p.spread = 90; p.initial_velocity_min = 2 * size; p.initial_velocity_max = 5 * size; p.gravity = Vector3(0, -6, 0)
	var c := Curve.new(); c.add_point(Vector2(0, 1)); c.add_point(Vector2(1, 0)); p.scale_amount_curve = c
	add_child(p); p.position = at; p.emitting = true
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)

# ---------------------------------------------------------------- input
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.physical_keycode == KEY_ESCAPE and phase != "final": _menu(); return
		if hud.menu: return
		if ev.physical_keycode == KEY_SPACE: _jump = 0.12
		if ev.physical_keycode == KEY_E: _use()
	if hud.menu or phase == "final": return
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look.x -= ev.relative.x * 0.0026 * App.look_speed
		look.y = clampf(look.y - ev.relative.y * 0.0022 * App.look_speed, -1.3, 0.25)
	if ev is InputEventMouseButton and ev.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; return
		if ev.button_index == MOUSE_BUTTON_LEFT: _shove()
		if ev.button_index == MOUSE_BUTTON_RIGHT: _use()

func _menu() -> void:
	hud.toggle_menu(_menu, func():
		App.save()
		if Net.is_host: Net.end_game()
		else: Net.leave("You left the party."))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if hud.menu else Input.MOUSE_MODE_CAPTURED

func _shove() -> void:
	if phase != "play" or down or cool > 0 or _mine(): return
	cool = 0.75; swing = 0.45; yaw = look.x; Sfx.play("swing", -6); Net.send_host("shove", look.x)
func _use() -> void:
	if phase == "play" and item >= 0 and not down: yaw = look.x; Net.send_host("use", look.x)
func _key(k: int) -> float: return 1.0 if Input.is_physical_key_pressed(k) else 0.0

# ---------------------------------------------------------------- frame
func _physics_process(dt: float) -> void:
	if Net.is_host and sim == null and phase == "wait":
		_wait += dt
		if _wait > 20.0 or Net.roster.all(func(r): return r.bot or r.get("gone", false) or _ready_seats.has(r.seat)):
			sim = Sim.new()
			sim.out.connect(func(seat, type, d, rel):
				if seat < 0: Net.send_all(type, d, rel)
				else: Net.send_to(seat, type, d, rel))
			sim.start(Net.roster.map(func(r): return {"seat": r.seat, "name": r.name, "bot": r.bot or r.get("gone", false)}), _options)
	if sim: sim.tick(dt)
	if phase in ["wait", "final"]: return
	age += dt; cool -= dt; swing -= dt; hurt -= dt; _jump -= dt
	_hazards(dt)
	if down: return
	var wish := Vector2.ZERO
	if not hud.menu and phase == "play":
		if App.args.has("autoplay"): wish = _autoplay(dt)
		else: wish = Vector2(_key(KEY_D) - _key(KEY_A), _key(KEY_S) - _key(KEY_W)).limit_length(1).rotated(-look.x)
	arena.step(body, wish, _jump > 0.0, 0.86 if _mine() else 1.0, twist, wind, dt)
	if body.air >= 1.0 and _jump > 0.0: _jump = 0.0; Sfx.play("jump", -12, randf_range(0.95, 1.05))
	if body.landed: Sfx.play("step", -8, 0.7)
	if wish != Vector2.ZERO and swing <= 0: yaw = lerp_angle(yaw, atan2(-wish.x, -wish.y), 1.0 - exp(-dt * 14.0))
	_send += dt
	if _send >= 0.05: _send = 0; Net.send_host("me", [Time.get_ticks_msec() / 1000.0, body.p, yaw, 0, seq], false)

func _hazards(dt: float) -> void:
	var v := Vector3.ZERO
	if twist == "bars":
		_bars.visible = true; _bars.rotation.y = -Arena.bar_angle(maxf(0, age - 1.5)); _bars.position.y = lerpf(-3.0, Arena.BAR_Y, clampf(age / 1.4, 0, 1))
		if age > 1.5: v = Arena.bar_hit(body.p, age - 1.5)
	if twist == "wind":
		wind = Vector2.from_angle(_wind_angle + age * 0.25) * (2.6 + sin(age * 1.7) * 1.3)
		_streaks.rotation.y = atan2(-wind.x, -wind.y)
	for b in _balls:
		b[2] += dt; b[3].position = Arena.ball_at(b, b[2]); b[3].rotation.x += dt * 8
		if v == Vector3.ZERO: v = Arena.ball_hit(body.p, b, b[2])
		if b[2] > 4.0: b[3].queue_free()
	_balls = _balls.filter(func(b): return b[2] <= 4.0)
	if v != Vector3.ZERO and hurt <= 0 and not down and phase == "play": hurt = 0.8; _reel(v); Net.send_host("ouch", v)
	for t in _shaking: _tiles[t].position = arena.top(t) + Vector3(randf_range(-.05, .05), 0, randf_range(-.05, .05))

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	if phase == "final": _podium_cam(dt); return
	if phase == "wait": return
	left -= dt; hud.clock(left)
	var s := play.sample(dt)
	if not s.is_empty():
		var a: Array = s[0]; var b: Array = s[1]; var f: float = s[2]
		for i in range(2, a.size(), 4):
			var seat: int = a[i]; var r := _rig(seat); var flags: int = b[i + 3]
			var me := seat == Net.my_seat
			var p: Vector3 = body.p if me else (a[i + 1].lerp(b[i + 1], f) if a[i + 1].distance_to(b[i + 1]) < 4 else b[i + 1])
			if me and App.args.has("autoplay") and not down and not flags & 1 and phase == "play" and body.reel <= 0: _worst = maxf(_worst, minf(9.9, p.distance_to(b[i + 1])))
			var v := (p - r.position) / maxf(dt, 0.001)
			r.visible = not (down if me else (flags & 1) != 0)
			r.position = p; r.rotation.y = yaw if me else lerp_angle(a[i + 2], b[i + 2], f)
			r.speed = lerpf(r.speed, minf(7.0, Vector2(v.x, v.z).length()) * 0.8, 1.0 - exp(-dt * 12))
			r.set_state(Rig.SWING if (swing > 0 if me else (flags & 2) != 0) else (Rig.STUNNED if (body.reel > 0 if me else (flags & 4) != 0) else Rig.IDLE))
			r.scale = r.scale.lerp(Vector3.ONE * (1.25 if seat == holder else 1.0), 1.0 - exp(-dt * 8))
			r.animate(dt)
		if holder >= 0 and _rigs.has(holder):
			_crown.position = _rigs[holder].position + Vector3(0, 2.15 + sin(Time.get_ticks_msec() * 0.005) * 0.04, 0); _crown.visible = _rigs[holder].visible
		else: _crown.position = a[1].lerp(b[1], f); _crown.visible = true
		_crown.rotation.y += dt * 1.6; _crown.scale = Vector3.ONE * 1.25
		_beam.position = _crown.position + Vector3(0, 20.5, 0); _beam.visible = not _mine()
	for id in _things:
		var n: Node3D = _things[id][0]
		if n.has_meta("spin"): n.rotation.y += dt * 1.8
		elif n.has_meta("fall"):
			var v: Vector3 = n.get_meta("fall"); v.y -= 20.0 * dt; n.position += v * dt
			var h := arena.at(n.position.x, n.position.z) + 0.3
			if n.position.y < h and n.position.y > h - 1.2: n.position.y = h; v = Vector3(v.x * 0.55, absf(v.y) * 0.3, v.z * 0.55)
			n.set_meta("fall", v); n.scale = Vector3.ONE * (1.0 + absf(sin(Time.get_ticks_msec() * 0.02)) * 0.2)
		else: n.position += _things[id][1] * dt
	hud.prompt("" if phase != "play" else ("Run! You can't swing while wearing the crown" if _mine() else ("E: use your item" if item >= 0 else "Left click: swing     Space: jump")))
	_camera(dt)

func _camera(dt: float) -> void:
	var b := Basis.from_euler(Vector3(look.y, look.x, 0))
	var head: Vector3 = body.p + Vector3(0, 1.7, 0)
	if down: head.y = maxf(head.y, 0)
	var want: Vector3 = head + b * Vector3(0, 0.6, 6.6)
	want.y = maxf(want.y, arena.at(want.x, want.z) + 0.4)
	cam.position = want if cam.position.distance_to(want) > 9 else cam.position.lerp(want, 1.0 - exp(-dt * 22)); cam.basis = b
	_shake = maxf(0, _shake - dt)
	if _shake > 0: cam.rotate_object_local(Vector3.FORWARD, sin(_shake * 70) * _shake * 0.08)

func _final(d: Array) -> void:
	if App.args.has("autoplay"): print("CHECK worst-position-gap=%.2fm" % _worst); print("FINAL ", d.map(func(p): return [p.name, p.score, p.time, p.shoves, p.falls]))
	phase = "final"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if hud.menu: hud.toggle_menu(Callable(), Callable())
	for i in d.size():
		if d[i].seat == Net.my_seat: App.record({"matches": 1, "wins": int(i == 0 and d[i].score > 0), "bonks": d[i].shoves}, hud)
	hud.set_playing(false); hud.prompt(""); Sfx.play("win"); _world.visible = false; _beam.visible = false
	for r in _rigs.values(): r.visible = false
	var hs := [1.6, 1.1, 0.7, 0.35]; var xs := [0.0, -1.8, 1.8, 3.6]
	for i in d.size():
		var m := BoxMesh.new(); m.size = Vector3(1.6, hs[i], 1.6); var mt := StandardMaterial3D.new(); mt.albedo_color = Kit.SEATS[d[i].seat]; m.material = mt
		var b := MeshInstance3D.new(); b.mesh = m; b.position = Vector3(xs[i], hs[i] / 2, 0); add_child(b)
		var r := Rig.new(); add_child(r); r.dress(LOOKS[d[i].seat], d[i].seat); r.position = Vector3(xs[i], hs[i], 0); r.rotation.y = PI; r.set_state([Rig.DANCE, Rig.WAVE, Rig.IDLE, Rig.STUNNED][i]); _podium.append(r)
		var l := Label3D.new(); l.text = d[i].name; l.font = Kit.head(); l.font_size = 60; l.outline_size = 20; l.pixel_size = 0.005; l.modulate = Kit.SEATS[d[i].seat].lightened(0.2); l.outline_modulate = Kit.INK; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.position.y = 2.9; r.add_child(l)
	var g := Bag.new(); g.cyl(Vector3(0.9, -0.3, 0), 6.5, 6.2, 0.6, Color("9ccf6a"), 24); g.cyl(Vector3(0.9, -2.6, 0), 6.0, 0.8, 4.0, Color("a77f6c"), 9)
	var n := MeshInstance3D.new(); n.mesh = g.commit(); add_child(n)
	_crown.visible = true; _crown.position = Vector3(0, hs[0] + 1.85, 0)
	var bs := []
	if Net.is_host: bs = [Kit.button("Play again", func(): Net.start_game("king", _options), true), Kit.button("Back to lobby", func(): Net.end_game())]
	else: bs = [Kit.label("Waiting for the host", 20, Kit.DIM, false, true)]
	hud.table(d, "%s takes the crown!" % d[0].name if d.size() < 2 or d[0].score != d[1].score else "It's a tie!", "Final standings", true, bs)

func _podium_cam(dt: float) -> void:
	_spin += dt; cam.fov = 50; _crown.rotation.y += dt
	cam.look_at_from_position(Vector3(4.0 + sin(_spin * 0.4) * 0.8, 2.9, 11.0), Vector3(4.0, 1.7, 0))
	for r in _podium: r.animate(dt)

# ---------------------------------------------------------------- self-playing copy, for tests
func _autoplay(dt: float) -> Vector2:
	_auto -= dt
	var goal := _crown.position
	if _mine(): goal = Vector3(-body.p.z, 0, body.p.x) * 1.2
	if arena._nav.get_point_count() == 0: arena.build_nav()
	var path := arena.route(body.p, goal)
	var to := goal
	if path.size() > 1: to = arena.top(path[1])
	var d := Vector2(to.x - body.p.x, to.z - body.p.z)
	var w := d.normalized() if d.length() > 0.2 else Vector2.ZERO
	if body.ground and (arena.at(body.p.x + w.x, body.p.z + w.y) == Arena.VOID or to.y > body.p.y + 0.5): _jump = 0.1
	look.x = lerp_angle(look.x, atan2(-w.x, -w.y), 1.0 - exp(-dt * 6))
	if _auto <= 0 and body.p.distance_to(goal) < 3.0: _auto = 0.9; _shove(); _use()
	return w
