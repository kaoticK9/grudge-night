extends SceneTree
## Everyone who is in the plaza must be drawn on screen, whether or not they've done anything yet.
func _initialize(): run()
func run():
	await create_timer(0.5).timeout
	var net = root.get_node("Net"); var app = root.get_node("App")
	change_scene_to_file("res://launcher/main.tscn"); await create_timer(0.5).timeout
	net.play_solo(); net.add_bots_to(4); net.start_game("hitlist", {"length": 20.0})
	var worst := 0; var players := 0
	for i in 8:
		await create_timer(1.0).timeout
		var g = app.game; var missing := 0
		for e in g.rigs.size():
			if g.sim.st[e] != 6 and not g.rigs[e].visible and e != g.me:
				missing += 1
				if g.sim.owner[e] >= 0: players += 1
		worst = maxi(worst, missing); print("second %d: %d of %d people not drawn" % [i + 1, missing, g.rigs.size()])
	print("players seen missing: ", players); print("RESULT ", "PASS" if worst == 0 else "FAILED"); quit(worst)
