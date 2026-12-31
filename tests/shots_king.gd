extends SceneTree
## Pictures of King Thief, and its launcher art. Needs a display and --fixed-fps 60.
var g; var n := 0
func skip(s):
	RenderingServer.render_loop_enabled = false
	for i in int(s * 60): await process_frame
	RenderingServer.render_loop_enabled = true
func snap(name):
	for i in 4: await process_frame
	root.get_texture().get_image().save_png("/tmp/s/king_%d_%s.png" % [n, name]); n += 1
func _initialize(): run()
func run():
	await skip(0.3); var net = root.get_node("Net")
	change_scene_to_file("res://launcher/main.tscn"); await skip(0.3); net.my_name = "Riley"
	net.play_solo(); net.add_bots_to(4); net.choose("king"); await skip(0.2); await snap("lobby")
	net.start_game("king", {"length": 200.0, "seed": 2}); await skip(3); g = root.get_node("App").game; await snap("ready"); await skip(6)
	for t in ["bars", "crumble", "ice", "cannon"]:
		g.sim._bag = [t]; if g.sim.twist != "": g.sim._end_twist()
		g.sim.begin_twist(t); await skip(4.5)
		if g.down: await skip(2.5)
		await snap(t)
	# launcher art: a wide view of the scramble
	g.hud.visible = false; g.set_process(false); g.set_physics_process(false); g.cam.fov = 40
	g.sim._end_twist()
	var spots = [Vector3(0, 2.2, 0), Vector3(-2.2, 1.1, 1.6), Vector3(2.4, 1.1, 1.9), Vector3(0.6, 1.1, 3.4)]
	if g._rigs.size() == 4:
		for i in 4:
			var r = g._rig(i); r.visible = true; r.position = spots[i]; r.scale = Vector3.ONE * (1.25 if i == 0 else 1.0); r.rotation.y = PI + 0.2 if i == 0 else atan2(spots[i].x, spots[i].z); r.set_state(1 if i == 0 else 3); r.speed = 0
			for c in r.get_children(): if c is Label3D: c.visible = false
			for k in 12: r.animate(0.012)
	g._crown.position = spots[0] + Vector3(0, 2.1, 0); g._beam.visible = false; g._bars.visible = false
	g.cam.look_at_from_position(Vector3(4.2, 4.0, 12.5), Vector3(0.2, 2.5, 0)); await snap("art"); quit()
