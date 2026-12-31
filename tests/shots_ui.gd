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
	change_scene_to_file("res://launcher/main.tscn"); await skip(3); var c = current_scene
	print(app.library.games.size(), " outside games"); await snap("games"); c.show_page("locker"); await skip(0.2); await snap("locker")
	c.open_game("hitlist"); net.use_steam(load("res://tests/fake_steam.gd").new(100)); net.host_steam(); await skip(0.5); net.add_bots_to(3); await skip(0.2); await snap("hitlist")
	for g in app.library.games: c.open_game(g.id); await skip(0.2); await snap("outside"); break
	var P = load("res://core/publisher.gd"); P.create("Riley", "riley/my-games"); c.show_page("games"); c.show_page("publish"); var pg = c._main.get_child(0)
	pg._m.name = "Sock Wizard"; pg._m.line = "Match the socks before the dryer explodes."; pg._m.folder = "C:/Games/SockWizard"; pg._exes = ["SockWizard.exe", "tools/crash.exe"]; pg._draw_tab(); await skip(0.2); await snap("form")
	pg._box = {"done": true, "files": ["games.json", "sock-wizard-1-0.zip", "sock-wizard-1-0.jpg"], "folder": "", "page": ""}; pg._draw_tab(); await snap("upload"); pg._tab = "maker"; pg._draw_tab(); await snap("maker"); pg._owner_key = "x"; pg._tab = "owner"; pg._draw_tab(); await snap("owner")
	c._offer("house.backlog-hero", "abc"); await snap("offer")
	net.start_game("hitlist", {"length": 200.0, "seed": 5, "map": "fair", "mods": "off"}); await skip(13); var g = app.game
	for q in g.sim.players: q.cool = 9999.0
	g.sim.P(0).mission = "stage"; g.hud.mission("Dance in front of the stage"); g.pos = Vector2(-1.5, 11); g.look = Vector2(-0.1, -0.12); await skip(0.3); await snap("fair"); g.pos = Vector2(10, 11); g.look = Vector2(-2.2, -0.15); await skip(0.3); await snap("maze"); quit()
