extends SceneTree
const Sim = preload("res://games/hitlist/sim.gd")
const Plaza = preload("res://games/hitlist/plaza.gd")
func _init():
	var bad := 0
	for n in [2, 3, 4]:
		var s = Sim.new(); var ev := {}; var roster := []
		for i in n: roster.append({"seat": i, "name": "B%d" % i, "bot": true})
		s.out.connect(func(_q, t, _d, _r): ev[t] = ev.get(t, 0) + 1)
		s.start(roster, {"length": 150, "seed": n, "map": OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "mix"})
		var back := {"n": 0, "alone": 0, "no_twin": 0, "near": 0.0}; var groups := [0]
		s.out.connect(func(seat, t, d, _r):
			if t != "you" or s.phase != "play": return
			var me: int = d.ent; var pals := 0; var twin := 0
			for e in s.pos.size():
				if e != me and s.owner[e] < 0 and s.st[e] < 5 and s.pos[e].distance_to(s.pos[me]) < 3.5 and Sim.in_tunnel(s.pos[e]):
					pals += 1
					if s.outfit[e] == s.outfit[me]: twin += 1
			back.n += 1; back.alone += int(pals < 2); back.no_twin += int(twin == 0))
		var t0 := Time.get_ticks_usec(); var steps := 0; var inside := 0; var ring_bad := 0; var no_target := 0.0; var moving := 0
		var gone := 0; var crowd := [99, 0]
		while s.phase != "final" and steps < 40000:
			s.tick(1.0 / 30); steps += 1
			if steps % 30 == 0:
				var on := 0
				for q in s.players: gone += int(q.alive and s.st[q.ent] == 6)
				for e in s.pos.size(): on += int(s.st[e] != 6)
				crowd = [mini(crowd[0], on), maxi(crowd[1], on)]
				for e in s.pos.size():
					if s.st[e] < 5 and Plaza.push_out(s.pos[e], 0.3).distance_to(s.pos[e]) > 0.05: inside += 1
					if s.vel[e].length() > 1: moving += 1
				if s.phase == "play":
					var hunted := {}
					for p in s.players:
						if p.alive and p.target < 0: no_target += 1
						if p.target == p.seat: ring_bad += 1
						if p.target >= 0:
							if hunted.has(p.target): ring_bad += 1
							hunted[p.target] = 1
		var us := float(Time.get_ticks_usec() - t0) / steps
		print("%d players: %d steps, %.2f ms/step, inside-walls=%d broken-ring=%d waiting-for-target=%ds avg-moving=%.1f" % [n, steps, us / 1000, inside, ring_bad, no_target, moving / (steps / 30.0)])
		print("   came back %d times: %d with fewer than 2 companions, %d with no lookalike" % [back.n, back.alone, back.no_twin])
		print("   living players missing from the plaza: ", gone)
		if gone > 0: bad += 1
		if back.alone > back.n / 10: bad += 1
		print("   people in the plaza: %d to %d" % crowd)
		for p in s.players: print("   ", p.name, " score ", p.score, " kills ", p.kills, " stuns ", p.stuns, " oops ", p.oops)
		if inside > 8 or ring_bad > 0 or s.phase != "final": bad += 1
	print("spots: ", Plaza.spots.size())
	print("RESULT ", "PASS" if bad == 0 else "FAILED"); quit(bad)
