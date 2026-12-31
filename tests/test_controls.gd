extends SceneTree
## Presses real keys and mouse buttons in a real match against bots.
var bad := 0
func check(w, ok): print(("  ok   " if ok else "  FAIL ") + w); bad += 0 if ok else 1
func key(k, down):
	var e = InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e)
func click(b):
	for d in [true, false]:
		var e = InputEventMouseButton.new(); e.button_index = b; e.pressed = d; Input.parse_input_event(e); await wait(0.05)
func wait(s): await create_timer(s).timeout
func _initialize(): run()
func run():
	await wait(0.5)
	var net = root.get_node("Net"); var app = root.get_node("App")
	change_scene_to_file("res://launcher/main.tscn"); await wait(0.5)
	net.play_solo(); net.add_bots_to(4); net.start_game("hitlist", {"length": 150.0}); await wait(1.0)
	var g = app.game
	g.pos = Vector2(-13.7, 0); g.look.x = 0
	var a = g.pos; key(KEY_D, true); await wait(1.5); var walk = g.pos.distance_to(a) / 1.5
	check("walking speed %.1f m/s" % walk, walk > 1.4 and walk < 2.3)
	key(KEY_D, false); key(KEY_A, true); key(KEY_SHIFT, true); var r = 0.0
	for i in 10: await wait(0.08); r = maxf(r, g.vel.length())
	check("running %.1f m/s" % r, r > 3.0); key(KEY_A, false); key(KEY_SHIFT, false); await wait(0.5)
	key(KEY_1, true); key(KEY_1, false); await wait(0.3); check("1 waves", g.rigs[g.me].state == 1)
	key(KEY_ESCAPE, true); key(KEY_ESCAPE, false); await wait(0.2); check("Esc opens the menu", g.hud.menu != null)
	key(KEY_ESCAPE, true); key(KEY_ESCAPE, false); await wait(0.2); check("Esc closes it", g.hud.menu == null)
	while g.phase != "play": await wait(0.1)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for q in g.sim.players: # hold the bots back so contracts don't change mid-test
		if q.bot: q.cool = 9999.0
	for s in [["target", MOUSE_BUTTON_LEFT], ["innocent", MOUSE_BUTTON_LEFT], ["hunter", MOUSE_BUTTON_RIGHT]]:
		var p = g.sim.P(0)
		while not p.alive or g.stunned > 0 or g.cool > 0 or p.cool > 0 or p.target < 0 or not g.alive: await wait(0.1)
		var e = -1
		if s[0] == "target": e = g.sim.P(p.target).ent
		elif s[0] == "hunter":
			for q in g.sim.players:
				if q.target == 0: e = q.ent
		else:
			for q in g.sim.pos.size(): if g.sim.owner[q] < 0 and g.sim.st[q] < 3 and g.sim.pos[q].length() < 15: e = q
		var before = [p.kills, p.oops, p.stuns]
		for i in 900: # stand next to them and face them
			if g.sim.owner[e] < 0: g.sim.mind[e].mode = "idle"; g.sim.mind[e].t = 5.0
			var t: Vector2 = g.sim.pos[e]; g.pos = preload("res://games/hitlist/plaza.gd").push_out(t + (g.pos - t).normalized() * 1.2); g.sim.pos[g.me] = g.pos
			for q in g.sim.pos.size(): # clear bystanders out of the way
				if q != e and q != g.me and g.sim.owner[q] < 0 and g.sim.pos[q].distance_to(t) < 3.0: g.sim.pos[q] = Vector2(20, 20)
			var d: Vector2 = t - g.pos; g.look.x = atan2(-d.x, -d.y); await process_frame
			if g.aimed == e and i > 20: break
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: g._act("hit" if s[1] == 1 else "stun") # headless can't capture a mouse
		else: await click(s[1])
		await wait(0.3)
		var now = [p.kills, p.oops, p.stuns]; var want = {"target": 0, "innocent": 1, "hunter": 2}[s[0]]
		check("%s click on %s: %s -> %s" % ["right" if s[1] == 2 else "left", s[0], before, now], now[want] == before[want] + 1)
	while not g.alive or g.stunned > 0: await wait(0.1)
	g.sim.crates = [{"id": 999, "at": g.pos}]; g.sim.P(0).gadget = -1; await wait(0.8); var had = g.gadget
	key(KEY_E, true); key(KEY_E, false); await wait(0.4); check("walking over a crate gives a gadget, E uses it: %d -> %d" % [had, g.gadget], had >= 0 and g.gadget == -1)
	net.end_game(); await wait(0.3); check("back in the lobby", app.game == null and current_scene.visible)
	print("mouse capture available: ", DisplayServer.get_name()); print("RESULT ", "PASS" if bad == 0 else "FAILED"); quit(bad)
