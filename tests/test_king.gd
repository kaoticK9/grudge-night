extends SceneTree
const Sim = preload("res://games/king/sim.gd")
const Arena = preload("res://games/king/arena.gd")
var bad := 0
func check(w, ok): print(("  ok   " if ok else "  FAIL ") + w); bad += 0 if ok else 1
func _init():
	var a = Arena.new()
	for i in 3:
		for r in Arena.MAPS[i].rows: if r.length() != 13: check("row length " + r, false)
		a.load_map(i); a.build_nav(); var cut := 0
		for t in a.solid_tiles(): if a.route(a.top(t), a.top(84)).is_empty(): cut += 1
		check("%s: %d tiles, %d can't reach the crown" % [Arena.MAPS[i].name, a.solid_tiles().size(), cut], cut == 0)
	a.load_map(0); var b = Arena.body(a.top(84 + 13 * 5)); var hi := 0.0
	for i in 60: a.step(b, Vector2.ZERO, i == 0, 1.0, "", Vector2.ZERO, 1.0 / 60); hi = maxf(hi, b.p.y)
	check("jump clears one step, not two (%.2f m)" % hi, hi > Arena.LEVEL + 0.2 and hi < Arena.LEVEL * 2 - 0.1)
	b = Arena.body(a.top(84 + 13 * 5)); for i in 60: a.step(b, Vector2(1, 0), false, 1.0, "", Vector2.ZERO, 1.0 / 60)
	check("running speed %.1f m/s" % b.v.x, b.v.x > 6.0)
	b = Arena.body(a.top(84 + 13 * 3)); for i in 90: a.step(b, Vector2(0, -1), false, 1.0, "", Vector2.ZERO, 1.0 / 60)
	check("walls stop you without a jump (height %.1f)" % b.p.y, b.p.y < 0.1 and b.p.z > 4.0)
	for n in [2, 4]:
		var s = Sim.new(); var ev := {}; var tw := {}; var ros := []
		for i in n: ros.append({"seat": i, "name": "B%d" % i, "bot": true})
		s.out.connect(func(_q, t, d, _r):
			ev[t] = ev.get(t, 0) + 1
			if t == "twist" and d[0] != "": tw[d[0]] = 1)
		s.start(ros, {"length": 90, "seed": n}); var steps := 0; var t0 = Time.get_ticks_usec(); var held := 0
		while s.phase != "final" and steps < 20000: s.tick(1.0 / 60); steps += 1; held += int(s.holder >= 0 and s.phase == "play")
		print("%d bots, %.2f ms/step, crown held %d%%, twists seen %d/6" % [n, (Time.get_ticks_usec() - t0) / 1000.0 / steps, held * 100 / (270 * 60), tw.size()]); print("   ", ev)
		for p in s.table(): print("   ", p)
		check("match finishes and the crown changes hands", s.phase == "final" and ev.get("robbed", 0) > 5 and held > 4000 and tw.size() == 6)
	print("RESULT ", "PASS" if bad == 0 else "FAILED"); quit(bad)
