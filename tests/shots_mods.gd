extends SceneTree
## Pictures of the modifiers. Needs a display and --fixed-fps 60 (drawing is off between shots).
var g; var n := 0
func skip(s):
	RenderingServer.render_loop_enabled = false
	for i in int(s * 60): await process_frame
	RenderingServer.render_loop_enabled = true
func snap(name):
	for i in 4: await process_frame
	root.get_texture().get_image().save_png("/tmp/s/mod_%d_%s.png" % [n, name]); n += 1
func match_with(f):
	root.get_node("Net").start_game("hitlist", {"length": 60.0, "seed": 5, "force": f}); await skip(0.5); g = root.get_node("App").game
	for q in g.sim.players: q.cool = 9999.0
	g.sim._cues.clear()
func _initialize(): run()
func run():
	await skip(0.3); var net = root.get_node("Net")
	change_scene_to_file("res://launcher/main.tscn"); await skip(0.3); net.my_name = "Riley"
	net.play_solo(); net.add_bots_to(4); await snap("lobby")
	await match_with(["heads", "props"]); g.pos = Vector2(-4, 12); g.look = Vector2(0, -0.25); await skip(4); await snap("cards")
	await skip(10); g.pos = Vector2(-4, 12); g.look = Vector2(-0.3, -0.25); await skip(0.3); await snap("heads")
	net.send_host("prop"); await skip(0.8); await snap("prop")
	await match_with(["statues"]); await skip(12); g.pos = Vector2(-2, 11); g.look = Vector2(0, -0.25)
	while g.sim.frozen <= 0: await skip(0.1)
	await skip(1.0); await snap("freeze")
	await match_with([]); await skip(9); g.sim.left = 0.05; await skip(1); g._unhandled_input(key(KEY_2)); await skip(3); await snap("vote"); quit()
func key(k): var e = InputEventKey.new(); e.physical_keycode = k; e.pressed = true; return e
