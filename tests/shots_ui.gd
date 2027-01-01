extends SceneTree
## Pictures of the launcher and the fairground. Needs a display and --fixed-fps 60.
var n := 0
func skip(s):
	RenderingServer.render_loop_enabled = false
	for i in int(s * 60): await process_frame
	RenderingServer.render_loop_enabled = true
func snap(name):
	for i in 6: await process_frame
	root.get_texture().get_image().save_png("/tmp/s/ui_%d_%s.png" % [n, name]); n += 1
func _initialize(): run()
func run():
	await skip(0.5); var app = root.get_node("App"); var net = root.get_node("Net"); app.player_name = "Riley"; net.my_name = "Riley"
	var L = load("res://core/locker.gd"); L.stats = {"matches": 7, "wins": 3, "bonks": 24, "oops": 6, "missions": 2, "best": 380}
	net.use_steam(load("res://tests/fake_steam.gd").new(100)); app.recent = ["king", "steam.440", "house.backlog-hero"]
	change_scene_to_file("res://launcher/main.tscn"); await skip(3); var c = current_scene; await snap("home")
	c.open_game("house.backlog-hero"); await skip(0.2); await snap("prompt_outside"); c.close_prompt(); net.host_steam(); await skip(0.5); net.add_bots_to(3); net.say("who's up for the fairground"); net._chat_line(1, "only if I get the rubber chicken"); net.seat_info(2)["playing"] = "Backlog Hero"; net._share_roster()
	c.open_game("hitlist"); await skip(0.2); await snap("prompt_hitlist"); c.close_prompt(); c.show_page("news"); await skip(0.2); await snap("news"); c.show_page("steam"); await skip(0.2); await snap("steam"); c.show_page("publish"); await skip(0.2); await snap("publish"); c._offer("house.backlog-hero", "x"); c.show_page("locker"); await skip(0.2); await snap("offer"); quit(); return
	net.start_game("hitlist", {"length": 200.0, "seed": 5, "map": "fair", "mods": "off"}); await skip(13); var g = app.game
	for q in g.sim.players: q.cool = 9999.0
	g.sim.P(0).mission = "stage"; g.hud.mission("Dance in front of the stage"); g.pos = Vector2(-1.5, 11); g.look = Vector2(-0.1, -0.12); await skip(0.3); await snap("fair"); g.pos = Vector2(10, 11); g.look = Vector2(-2.2, -0.15); await skip(0.3); await snap("maze"); quit()
