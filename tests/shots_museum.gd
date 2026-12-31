extends SceneTree
## Pictures of the museum. Needs a display and --fixed-fps 60.
var g; var n := 0
func skip(s):
	RenderingServer.render_loop_enabled = false
	for i in int(s * 60): await process_frame
	RenderingServer.render_loop_enabled = true
func snap(name, p, l):
	g.pos = p; g.look = l; g.phase = "play"; await skip(0.25)
	for i in 4: await process_frame
	root.get_texture().get_image().save_png("/tmp/s/mus_%d_%s.png" % [n, name]); n += 1
func _initialize(): run()
func run():
	await skip(0.3); var net = root.get_node("Net")
	change_scene_to_file("res://launcher/main.tscn"); await skip(0.3); net.my_name = "Riley"; net.play_solo(); net.add_bots_to(4)
	net.start_game("hitlist", {"length": 200.0, "seed": 5, "map": "museum", "mods": "off"}); await skip(13); g = root.get_node("App").game
	for q in g.sim.players: q.cool = 9999.0
	await snap("hall", Vector2(1.5, 10), Vector2(0.15, -0.16)); await snap("gallery", Vector2(-13, -10), Vector2(0.5, -0.2)); await snap("cases", Vector2(12, -9.5), Vector2(-0.5, -0.25)); await snap("shop", Vector2(12, 10), Vector2(3.7, -0.25))
	g.sim.round_i = 1; g.sim._next_round(); await skip(14); await snap("night", Vector2(1.5, 10), Vector2(0.15, -0.16))
	g.sim._next_round(); await skip(1); g.pos = Vector2.ZERO
	for i in 4: await process_frame
	root.get_texture().get_image().save_png("/tmp/s/mus_5_final.png"); quit()
