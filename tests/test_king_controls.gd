extends SceneTree
## Presses real keys in a King Thief match.
var bad := 0
func check(w, ok): print(("  ok   " if ok else "  FAIL ") + w); bad += 0 if ok else 1
func key(k, down): var e = InputEventKey.new(); e.physical_keycode = k; e.pressed = down; Input.parse_input_event(e)
func wait(s): await create_timer(s).timeout
func _initialize(): run()
func run():
	await wait(0.5); var net = root.get_node("Net"); var app = root.get_node("App")
	change_scene_to_file("res://launcher/main.tscn"); await wait(0.5)
	net.play_solo(); net.add_bots_to(4); await wait(0.2); current_scene.open_game("king"); await wait(0.2); check("the lobby switches game", current_scene._start.text == "Launch for the party")
	net.start_game("king", {"length": 60.0, "seed": 1}); await wait(5.5); var g = app.game; var s = g.sim
	s._clock.twist = 999.0
	for q in s.players: if q.bot: q.cool = 9999.0; q.item = -1
	var mid = g.arena.top(84)
	s._put(s.P(0), g.arena.top(s._spots()[20])); await wait(0.3); var y0 = g.body.p.y; key(KEY_SPACE, true); key(KEY_SPACE, false); var hi := 0.0
	for i in 20: await wait(0.03); hi = maxf(hi, g.body.p.y - y0)
	check("space jumps %.1f m" % hi, hi > 1.3); await wait(0.6)
	s.holder = -1; s._crown_home(); s.crown_free = 0.0; s._put(s.P(0), mid); await wait(0.4); check("touching the crown takes it", s.holder == 0 and g.holder == 0)
	var sc = s.P(0).score; await wait(1.0); check("wearing it scores (+%d)" % int(s.P(0).score - sc), s.P(0).score - sc > 7)
	g._shove(); await wait(0.1); check("no swinging while wearing it", s.P(0).swing <= 0)
	var v = s.P(1); s.holder = 1; s.safe = 0; g.holder = 1; v.b.p = mid; s._put(s.P(0), mid + Vector3(0, 0, 1.6)); g.look.x = 0; await wait(0.15); v.b.p = g.body.p + Vector3(0, 0, -1.5); s.holder = 1; s.safe = 0; g.holder = 1; g.cool = 0; g._shove(); await wait(0.2)
	check("a swing knocks the crown loose", s.P(0).shoves == 1)
	s.P(0).item = 1; s.out.emit(0, "item", 1, true); await wait(0.1); key(KEY_E, true); key(KEY_E, false); await wait(0.2); check("E throws the bomb", s.bombs.size() == 1 and g.item == -1)
	s._put(s.P(0), Vector3(100, 0, 0)); await wait(1.6); check("falling off counts", s.P(0).falls >= 1); await wait(2.2); check("and you come back", not g.down and g.body.p.y > -1)
	net.end_game(); await wait(0.3); check("back in the lobby", app.game == null); print("RESULT ", "PASS" if bad == 0 else "FAILED"); quit(bad)
