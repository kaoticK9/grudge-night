extends SceneTree
## One direct check per modifier rule, then a full bot match with every pair of modifiers.
const Sim = preload("res://games/hitlist/sim.gd")
const Outfits = preload("res://games/hitlist/outfits.gd")
const Mods = preload("res://games/hitlist/modifiers.gd")
var bad := 0; var log := []
func check(w, ok): print(("  ok   " if ok else "  FAIL ") + w); bad += 0 if ok else 1
func mk(force: Array, mode := "vote", humans := 4):
	log = []; var s = Sim.new(); var r := []
	for i in 4: r.append({"seat": i, "name": "P%d" % i, "bot": i >= humans})
	s.out.connect(func(q, t, d, _r): log.append([q, t, d]))
	s.start(r, {"length": 60, "seed": 11, "force": force, "mods": mode, "map": "plaza"}); return s
func go(s, secs): for i in int(secs * 30): s.tick(1.0 / 30)
func to_play(s): while s.phase != "play": s.tick(1.0 / 30)
func said(t): return log.filter(func(x): return x[1] == t).size()
func beside(s, a, b): s.pos[a] = Vector2(-4, 10); s.pos[b] = Vector2(-4, 11.5)
func npc(s): for e in s.pos.size(): if s.owner[e] == -1 and s.st[e] < 3: return e
func _init():
	var s = mk(["statues"]); to_play(s); s._cues.clear(); var p = s.P(0)
	while s.frozen <= 0: s.tick(1.0 / 30)
	go(s, 0.7); var before = s.pos.duplicate(); go(s, 1.0); var moved := 0
	for e in s.pos.size(): if s.owner[e] == -1 and s.st[e] != 6 and before[e].distance_to(s.pos[e]) > 0.01: moved += 1
	check("statues: the crowd stands still (%d moved)" % moved, moved == 0)
	check("statues: standing still is safe", said("exposed") == 0)
	s.pos[p.ent] += Vector2(0.6, 0); go(s, 0.3); check("statues: moving exposes you", said("exposed") == 1); go(s, 5); check("statues: it ends", s.frozen <= 0)

	s = mk(["props"]); to_play(s); p = s.P(0); s.pos[p.ent] = Vector2(-4, 10); var was = s.outfit[p.ent]
	check("props: scenery is there (%d)" % s.owner.count(-2), s.owner.count(-2) >= 12)
	s.input(0, "prop", null); check("props: you become an object", s.outfit[p.ent] >= 100)
	var hunter = s.players.filter(func(q): return q.target == 0)[0]
	var card = log.filter(func(x): return x[0] == hunter.seat and x[1] == "contract")[-1][2]
	check("props: your hunter isn't told which kind", card.outfit == 100)
	go(s, 1); s.input(0, "prop", null); check("props: Q brings you back in the same clothes", s.outfit[p.ent] == was)
	s.input(0, "prop", null); check("props: only once per life", s.outfit[p.ent] < 100)
	var barrel = s.owner.find(-2); beside(s, p.ent, barrel); var sc = p.score; s.strike(p, barrel); check("props: hitting real scenery costs nothing but time", said("thunk") == 1 and p.score == sc and p.cool > 2)
	var q1 = s.P(1); s.pos[q1.ent] = Vector2(5, 10); s.hide_as_prop(q1); var h1 = s.players.filter(func(q): return q.target == 1)[0]; h1.cool = 0; beside(s, h1.ent, q1.ent); s.strike(h1, q1.ent)
	check("props: a player hiding as an object can be bonked", said("kill") == 1 and not q1.prop and s.outfit[q1.ent] < 100)

	s = mk(["theft"]); to_play(s); p = s.P(0); var n = npc(s)
	s.outfit[n] = (s.outfit[p.ent] + 1) % 12; beside(s, p.ent, n); s.strike(p, n); check("theft: you wear the victim's clothes", s.outfit[p.ent] == s.outfit[n])

	s = mk(["onebonk"]); to_play(s); p = s.P(0); n = npc(s); beside(s, p.ent, n); s.strike(p, n); p.cool = 0
	var t = s.P(p.target).ent; beside(s, p.ent, t); s.strike(p, t); check("one bonk: no second swing after a miss", said("kill") == 0)
	s.crates = [{"id": 5, "at": s.pos[p.ent]}]; s._props(0.01); check("one bonk: a present gives the hammer back", p.swings == 1)
	beside(s, p.ent, t); s.strike(p, t); check("one bonk: a hit pays 100 extra and keeps the hammer", p.score == 200 and p.swings == 1)

	s = mk(["heads"]); to_play(s); p = s.P(0); t = s.P(p.target).ent; s.pos[p.ent] = Vector2(-4, 10); s.pos[t] = Vector2(-4, 13.5); check("big heads: longer reach", s._can_act(p, t))
	Outfits.big_heads = false; var small = Outfits.body(3, 0).get_aabb().size.y; Outfits.big_heads = true; var big = Outfits.body(3, 0).get_aabb().size.y; Outfits.big_heads = false
	check("big heads: %.1f m tall becomes %.1f m" % [small, big], big > small * 1.3)
	check("two left feet: the sway is real", range(60).map(func(i): return absf(Sim.sway(i * 0.1))).max() > 0.5)

	const Plaza = preload("res://games/hitlist/plaza.gd")
	Plaza.use("museum"); check("no bonking through walls", Plaza.blocked(Vector2(-9.4, -10), Vector2(-7.6, -10)) and not Plaza.blocked(Vector2(-7, -10), Vector2(-5, -10))); Plaza.use("plaza")
	# secret missions: set each one up by hand and see it pay out
	for id in Sim.MISSIONS:
		s = mk([], "off"); to_play(s); s._cues.clear(); p = s.P(0); p.mission = id; p.m_t = 0.0; p.m_n = 0; p.score = 0
		var tt = s.P(p.target).ent; s.pos[p.ent] = Vector2(-1, -14); var need: float = Sim.MISSIONS[id][1]
		for i in int((need + 1.0) * 30):
			if p.mission != id: break
			p.emote = {"stage": 2, "party": 2, "wave": 1}.get(id, 0); s.st[p.ent] = p.emote
			if id in ["wave", "shadow"]: s.pos[tt] = s.pos[p.ent] + Vector2(1.5, 0)
			if id in ["crowd", "party"]:
				var k := 0
				for e in s.pos.size():
					if s.owner[e] == -1 and k < 3: s.pos[e] = s.pos[p.ent] + Vector2.from_angle(k * 2.0) * 1.3; s.st[e] = 2; k += 1
			if id == "present": s.crates = [{"id": 1, "at": s.pos[p.ent]}]; s._props(0.01)
			if id == "tour" and i == 10: s.pos[p.ent] = Vector2(0, 17.5)
			s._missions(1.0 / 30)
		check("mission: %s pays %d" % [Sim.MISSIONS[id][0], p.score], p.missions == 1 and p.score == 75)
	s = mk([], "vote"); while s.phase != "over": s.tick(1.0 / 30)
	check("vote: three choices", s.choices.size() == 3); var pick = s.choices[2]
	for i in 3: s.input(i, "vote", 2)
	s.input(3, "vote", 0); check("vote: ends early once everyone has voted", s.left <= 2.5)
	while s.phase == "over": s.tick(1.0 / 30)
	check("vote: the winner is used", s.mods == [pick]); while s.round_i < 2: s.tick(1.0 / 30)
	check("last round has two: %s" % Mods.names(s.mods), s.mods.size() == 2 and s.mods[0] != s.mods[1])
	s = mk([], "off"); while s.phase != "final": s.tick(1.0 / 30)
	check("off means off", log.filter(func(x): return x[1] == "round" and not x[2].mods.is_empty()).is_empty())
	var ids = Mods.LIST.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			s = mk([ids[i], ids[j]], "vote", 0); var guard := 0; var lost := 0
			while s.phase != "final" and guard < 30000:
				s.tick(1.0 / 30); guard += 1
				for q in s.players: if q.alive and s.st[q.ent] == 6: lost += 1
			check("full match, %s: %d bonks" % [Mods.names([ids[i], ids[j]]), said("kill")], s.phase == "final" and lost == 0 and said("kill") > 0)
	print("RESULT ", "PASS" if bad == 0 else "%d FAILED" % bad); quit(bad)
