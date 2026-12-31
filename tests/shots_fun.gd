extends SceneTree
## Stages the gadgets and events and saves a picture of each. Needs a display and --fixed-fps 60.
var g; var n := 0
func skip(s): 
	RenderingServer.render_loop_enabled = false
	for i in int(s * 60): await process_frame
	RenderingServer.render_loop_enabled = true
func snap(name):
	for i in 4: await process_frame
	root.get_texture().get_image().save_png("/tmp/s/fun_%d_%s.png" % [n, name]); n += 1
func _initialize(): run()
func run():
	await skip(0.3); var net = root.get_node("Net"); var app = root.get_node("App")
	change_scene_to_file("res://launcher/main.tscn"); await skip(0.3)
	net.play_solo(); net.add_bots_to(4); net.start_game("hitlist", {"length": 150.0, "seed": 5}); await skip(0.5)
	g = app.game
	for q in g.sim.players: q.cool = 9999.0
	g.sim._cues.clear(); g.pos = Vector2(0, 11); g.look = Vector2(0.15, -0.2)
	await skip(10); await snap("crowd"); var p = g.sim.P(0)
	g.sim.begin_event("golden"); var e = g.sim.golden; await skip(3)
	g.pos = g.sim.pos[e] + Vector2(1.2, 3.0); var d = g.sim.pos[e] - g.pos; g.look.x = atan2(-d.x, -d.y); await skip(0.2); await snap("golden")
	g.pos = Vector2(-4, 10); g.look = Vector2(0, -0.5); g.sim.crates = [{"id": 900, "at": Vector2(-3, 7.6)}]; g._crate([900, -3, 7.6]); g._fx(4, 901, Vector2(-4.6, 8.2)); g._fx(0, 902, Vector2(-2, 9)); await skip(0.5); await snap("things")
	g._fx(1, 903, Vector2(-3, 4)); await skip(1.0); await snap("smoke"); quit()
