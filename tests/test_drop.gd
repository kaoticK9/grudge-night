extends SceneTree
## Drops games onto the real launcher window and follows them to the home page, with a stand-in for GitHub. See test_drop.sh.
var Pub; var Lib; var Sign; var bad := 0; var F := OS.get_environment("FAKE"); var web := OS.get_environment("WEB") + "/"; var W := OS.get_environment("WORK")
func check(w, ok): print(("  ok   " if ok else "  FAIL ") + w); bad += 0 if ok else 1
func put(p, t): DirAccess.make_dir_recursive_absolute(p.get_base_dir()); FileAccess.open(p, FileAccess.WRITE).store_string(t)
func until(f, secs := 20.0):
	for i in int(secs * 10):
		if f.call(): return true
		await create_timer(0.1).timeout
	return false
func text(n) -> String:
	var t := ""; for c in n.get_children(): t += (c.text + "\n" if c is Label or c is Button else "") + text(c)
	return t
func _initialize(): run()
func run():
	Pub = load("res://core/publisher.gd"); Lib = load("res://core/library.gd"); Sign = load("res://core/signing.gd"); await create_timer(0.3).timeout
	var app = root.get_node("App"); app.player_name = "SamaLam"; change_scene_to_file("res://launcher/main.tscn"); await create_timer(1.0).timeout; var L = current_scene
	for q in [["SockWizard", "SockWizard.exe", "Sock Wizard"], ["build", "GetOut.exe", "Get Out"], ["my_game-win64", "x.exe", "my game"], ["Sock Wizard v1.2.3", "a.exe", "Sock Wizard"], ["GETOUT", "GETOUT.exe", "GETOUT"]]: check("name for '%s': %s" % [q[0], Pub.nice_name(q[0], q[1])], Pub.nice_name(q[0], q[1]) == q[2])
	check("next versions", Pub.next_version("1.0") == "1.1" and Pub.next_version("0.1.33-alpha") == "0.1.34-alpha" and Pub.next_version("1.9") == "1.10" and Pub.next_version("beta") == "beta.1")
	put(W + "/SockWizard/SockWizard.exe", "MZ one"); put(W + "/SockWizard/data/a.txt", "a"); put(W + "/src/Game.sln", ""); put(W + "/src/bin/Game.exe", "x"); put(W + "/Downloads/GETOUT.exe", "MZ"); put(W + "/Downloads/taxes.pdf", "private"); put(W + "/empty/readme.txt", "")
	Image.create(400, 300, false, Image.FORMAT_RGB8).save_png(W + "/cover.png")
	L._dropped([W + "/empty"]); await until(func(): return L._page == "publish" and L._main.get_child(0)._step == "drop"); var P = L._main.get_child(0); check("a folder with no game says so: " + P._why, ".exe" in P._why)
	P.drop([W + "/src"]); await until(func(): return P._step == "form"); check("warns about a source project", "project you make the game in" in P._why)
	P.drop([W + "/Downloads/GETOUT.exe"]); await until(func(): return P._step == "form" and P._d.count == 1); check("a lone .exe doesn't drag the folder along", P._m.only == "GETOUT.exe" and P._d.count == 1)
	P._blank(); P._step = "drop"; L._dropped([W + "/SockWizard", W + "/cover.png"]); await until(func(): return P._step == "form"); check("drop on the window fills the form in: %s %s" % [P._m.name, P._m.version], P._m.name == "Sock Wizard" and P._m.version == "1.0" and P._m.cover != "" and P._m.exe == "SockWizard.exe")
	P._m.line = "Match the socks."; P._start(); check("asks to sign in, with the code", await until(func(): return P._step == "code" and P._code == "AB12-CD34")); check("the code is on screen", "AB12-CD34" in text(P))
	put(F + "/authorized", ""); check("carries on by itself after sign-in", await until(func(): return P._step == "done", 60)); print("     ", P._why)
	check("made a repo and a maker ID", FileAccess.file_exists(F + "/repo") and Pub.profile() == {"name": "SamaLam", "repo": "samlam/kf-games"})
	check("uploaded the game, cover and list", ["sock-wizard-1-0.zip", "sock-wizard-1-0.jpg", "games.json"].all(func(f): return FileAccess.file_exists(web + f)))
	check("not approved yet, so it asked", "approve you" in text(P) and Pub.CARD in FileAccess.get_file_as_string(F + "/issue")); check("the big copy is cleaned up", not FileAccess.file_exists(Pub.DIR + "upload/sock-wizard-1-0/sock-wizard-1-0.zip"))
	# the owner's side
	var body = FileAccess.get_file_as_string(F + "/issue"); var lib = app.library
	check("a request from someone else's account doesn't count", P.asks_from([{"body": body, "user": {"login": "stranger"}, "number": 1}], lib.makers).is_empty()); var asks = P.asks_from([{"body": body, "user": {"login": "SamLam"}, "number": 7}, {"body": "hello", "user": {"login": "x"}}], lib.makers); check("the real request shows up", asks.size() == 1 and asks[0].card.name == "SamaLam")
	P._asks = asks; P._owner_key = OS.get_environment("GRUDGE_KEY"); P._approve(asks[0].card, 7); check("one click approves: " + P._why, await until(func(): return P._why.begins_with("Done"))); var j = JSON.parse_string(FileAccess.get_file_as_string(F + "/put.json"))
	var cat = Marshalls.base64_to_utf8(j.content); var c = Sign.open(cat, FileAccess.get_file_as_string("res://core/update_public.pem"), "catalog"); check("the new list is signed and goes on the download branch", c.makers.size() == 1 and j.branch == "download" and j.sha == "sha123" and "issue close 7" in FileAccess.get_file_as_string(F + "/log"))
	c.makers[0].feed = OS.get_environment("GRUDGE_LIBRARY") + "games.json"; var k = CryptoKey.new(); k.load(OS.get_environment("GRUDGE_KEY")); c.seq += 1; put(web + "catalog.json", Sign.seal(c, k, "catalog")); await lib.refresh(); L.show_page("home"); await create_timer(0.3).timeout
	check("the game is on the home page", "Sock Wizard" in text(L._shelf) and "Not installed" in text(L._shelf))
	# updating: drop the new build
	put(W + "/new build/SockWizard.exe", "MZ two"); L._dropped([W + "/new build"]); await create_timer(0.5).timeout; P = L._main.get_child(0); await until(func(): return P._step == "form"); check("dropping a new build is an update: %s %s" % [P._m.name, P._m.version], P._m.update and P._m.name == "Sock Wizard" and P._m.version == "1.1" and P._m.line == "Match the socks.")
	put(F + "/broken", ""); P._start(); await until(func(): return P._step == "form" and P._why != ""); check("a failed upload says so and changes nothing: " + P._why, "502" in P._why and Pub.feed().games[0].version == "1.0"); DirAccess.remove_absolute(F + "/broken")
	P._start(); check("trying again works, no second sign-in", await until(func(): return P._step == "done", 30)); await create_timer(0.3).timeout; check("live as 1.1, same picture", lib.find("samalam.sock-wizard").version == "1.1" and lib.find("samalam.sock-wizard").art.ends_with("sock-wizard-1-0.jpg") and "is in the launcher" in text(P))
	# pictures: your own game
	Image.create(600, 300, false, Image.FORMAT_RGBA8).save_png(W + "/new.png"); L._dropped([W + "/new.png"]); await create_timer(0.4).timeout; P = L._main.get_child(0); check("a lone picture asks which game it's for", "Which game is this picture for?" in text(P) and "Sock Wizard" in text(P))
	P._pic_id = "samalam.sock-wizard"; P._draw(); check("shows now and new", "New picture for Sock Wizard" in text(P)); var was = lib.picture_url(lib.find("samalam.sock-wizard")); P._upload_pic(); check("new picture goes up: " + P._why, await until(func(): return P._step == "drop" and P._why.begins_with("Sock Wizard has"), 20)); var g = lib.find("samalam.sock-wizard"); check("new picture address, same version, no game re-upload", g.art != was and "-picture-" in g.art and g.version == "1.1")
	# the owner: key from above
	check("a wrong key is refused", not Pub.set_owner_key(ProjectSettings.globalize_path(Pub.DIR + "maker-key.pem"))); check("the owner's key is accepted", Pub.set_owner_key(OS.get_environment("GRUDGE_KEY")) and Pub.may("hitlist", lib.makers) == "owner"); P._owner_key = Pub.owner_key()
	P.paint("hitlist"); P._pic = W + "/cover.png"; P._upload_pic(); await until(func(): return P._why.begins_with("Hitlist has"), 20); check("owner repaints Hitlist: " + P._why, "/download/covers/hitlist-" in lib.picture_url(load("res://games/registry.gd").find("hitlist")) and JSON.parse_string(FileAccess.get_file_as_string(F + "/cover.json")).branch == "download")
	# deleting, by the owner
	var live = func(): put(web + "catalog.json", Marshalls.base64_to_utf8(JSON.parse_string(FileAccess.get_file_as_string(F + "/put.json")).content))
	P.set_listed(lib.find("samalam.sock-wizard"), false); await until(func(): return "off the list" in P._why, 20); live.call(); await lib.refresh(); L.show_page("home"); check("the owner deletes a game, and it leaves the home page", not "Sock Wizard" in text(L._shelf) and lib.gone.size() == 1); check("the new picture survives that", "covers/hitlist" in lib.picture_url(load("res://games/registry.gd").find("hitlist")))
	L.show_page("publish"); P = L._main.get_child(0); P._go("owner"); check("it's in the put-back list", "Put back" in text(P)); P.set_listed(lib.gone[0], true); await until(func(): return "back in the list" in P._why, 20); live.call(); await lib.refresh(); check("and comes back", not lib.find("samalam.sock-wizard").is_empty())
	# by an admin, without the owner's key
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Pub.DIR + "owner-key-path.txt")); P._owner_key = ""; check("a maker can't touch other people's games", Pub.may("hitlist", lib.makers) == "" and Pub.may("samalam.sock-wizard", lib.makers) == "maker")
	var bx = {}; Pub.set_hidden("hitlist", true, bx); DirAccess.copy_absolute(bx.folder + "games.json", web + "games.json"); Pub.keep(bx.feed); await lib.refresh(); check("even by editing their own list", not lib.hidden.has("hitlist"))
	c = lib.catalog.duplicate(true); c.makers[0].admin = true; c.seq += 1; put(web + "catalog.json", Sign.seal(c, k, "catalog")); await lib.refresh(); check("made admin, the same list counts", lib.hidden.has("hitlist") and Pub.may("hitlist", lib.makers) == "admin"); L.show_page("home"); check("Hitlist is off the home page", not "Hitlist" in text(L._shelf))
	L.show_page("publish"); P = L._main.get_child(0); await create_timer(1.1).timeout; P.set_listed(load("res://games/registry.gd").find("hitlist"), true); await until(func(): return P._step == "drop" and P._why != "", 20); check("the admin puts it back: " + P._why, not lib.hidden.has("hitlist"))
	check("no private key left this PC", not "PRIVATE" in FileAccess.get_file_as_string(F + "/log") + body + cat)
	put(Pub.DIR + "profile.json", JSON.stringify({"name": "SamaLam", "repo": "other/games"})); check("can't upload to someone else's repo: " + await app.github.ready_repo("other/games"), "can't upload" in await app.github.ready_repo("other/games"))
	# the command-line tool's identity is picked up
	for f in ["profile.json", "maker-key.pem", "feed.json"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(Pub.DIR + f))
	Pub.adopt(); check("uses the ID their AI already made", Pub.profile().get("repo") == "fewer/getout" and Pub.read_card(FileAccess.get_file_as_string(W + "/pycard")).key.strip_edges() == Pub.key().save_to_string(true).strip_edges())
	print("RESULT ", "PASS" if bad == 0 else "%d FAILED" % bad); quit(bad)
