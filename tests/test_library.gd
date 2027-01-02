extends SceneTree
## The whole life of an outside game, with a real local web server:
## a maker sets up, packs a game, gets approved; someone installs it, plays it, updates it. Then the attacks.
## Needs GRUDGE_KEY (the owner's private key), LOCALAPPDATA and GRUDGE_LIBRARY. See tests/test_library.sh.
var Pub; var Lib # loaded late, once the autoloads exist
const Sign = preload("res://core/signing.gd")
var bad := 0; var web := OS.get_environment("WEB") + "/"
func check(w, ok): print(("  ok   " if ok else "  FAIL ") + w); bad += 0 if ok else 1
func put(name, text): FileAccess.open(web + name, FileAccess.WRITE).store_string(text)
func publish(lib): # what "drag the files onto the release page" does
	var d: String = Pub.DIR + "upload/"
	for t in DirAccess.get_directories_at(d):
		for f in DirAccess.get_files_at(d + t): DirAccess.copy_absolute(ProjectSettings.globalize_path(d + t + "/" + f), web + f)
func local(feed_text, key): # point the packed links at the local server
	var body = Sign.open(feed_text, key.save_to_string(true), "feed")
	for g in body.games:
		if g.has("url") and g.kind == "app": g.url = OS.get_environment("GRUDGE_LIBRARY") + g.url.get_file()
		if g.has("art"): g.art = OS.get_environment("GRUDGE_LIBRARY") + g.art.get_file()
	return Sign.seal(body, key, "feed")
func _initialize(): run()
func run():
	Pub = load("res://core/publisher.gd"); Lib = load("res://core/library.gd")
	await create_timer(0.3).timeout
	var lib = root.get_node("App").library; var owner = CryptoKey.new(); owner.load(OS.get_environment("GRUDGE_KEY"))
	for p in ["../x", "a/../../x", "/etc/x", "C:\\x", "a//b", "a\\..\\b", "", "a%b", "x /y"]: check("refuses the path '%s'" % p, Lib.safe_path(p) == "")
	check("accepts backslash zips", Lib.safe_path("App\\Game\\x.dll") == "App/Game/x.dll")
	Pub.create("Test Maker", "someone/my-games"); var card = Pub.read_card("  " + Pub.card() + "\n")
	check("maker card survives copy and paste", card.get("repo") == "someone/my-games" and card.key == Pub.key().save_to_string(true)); check("card holds no private key", not "PRIVATE" in Marshalls.base64_to_utf8(Pub.card().trim_prefix(Pub.CARD)))
	# a pretend game: a script that writes down what the launcher told it
	var src = OS.get_environment("LOCALAPPDATA") + "/src"; DirAccess.make_dir_recursive_absolute(src + "/data/deep"); DirAccess.make_dir_recursive_absolute(src + "/.git")
	for v in [["/Game.exe", "#!/bin/sh\necho \"$GRUDGE_PLAYER $GRUDGE_ROOM $GRUDGE_HOST\" > \"$(dirname \"$0\")/ran.txt\"\nsleep 3\n"], ["/data/deep/level.txt", "one"], ["/.git/config", "secret"], ["/my.pem", "secret"], ["/UnityCrashHandler64.exe", "x"]]: FileAccess.open(src + v[0], FileAccess.WRITE).store_string(v[1])
	check("finds the right program", Pub.programs(src)[0] == "Game.exe")
	Image.create(320, 180, false, Image.FORMAT_RGB8).save_png(src + "/../cover.png")
	var m = {"name": "Test Game!", "line": "hi", "version": "1.0", "kind": "app", "folder": src, "exe": "Game.exe", "cover": src + "/../cover.png"}; var box = {}
	Pub.pack(m, box); Pub.keep(box.feed); check("packs: %s" % [box.get("files", box.get("why"))], box.get("done", false) and box.files.size() == 3)
	check("release page is prefilled", box.page == "https://github.com/someone/my-games/releases/new?tag=test-game-1-0&title=Test%20Game%21%201.0")
	publish(lib); put("games.json", local(FileAccess.get_file_as_string(web + "games.json"), Pub.key()))
	var cat = Sign.open(FileAccess.get_file_as_string(web + "catalog.json"), owner.save_to_string(true), "catalog"); lib.catalog = cat
	await lib.refresh(); check("not approved, so not listed", lib.find("test-maker.test-game").is_empty())
	card.feed = OS.get_environment("GRUDGE_LIBRARY") + "games.json"
	check("only the owner's key can approve", Pub.new_catalog(cat, [card], Pub.DIR + "maker-key.pem") == "")
	put("catalog.json", Pub.new_catalog(cat, [card], OS.get_environment("GRUDGE_KEY"))); await lib.refresh()
	var id = "test-maker.test-game"; var g = lib.find(id); check("approved and listed", g.get("name") == "Test Game!" and lib.state(g) == "install")
	var tex = []; await lib.art(g, func(t): tex.append(t)); check("cover loads", tex.size() == 1)
	await lib.install(g); check("installs %s" % lib.errors, lib.state(g) == "play"); var app = lib.folder(id) + "/app/"
	check("all the files are there, and no secrets", FileAccess.get_file_as_string(app + "data/deep/level.txt") == "one" and not FileAccess.file_exists(app + ".git/config") and not FileAccess.file_exists(app + "my.pem"))
	root.get_node("Net").my_name = "Riley"; var why = lib.play(g, "room42"); check("starts %s" % why, why == "" and lib.state(g) == "running"); await create_timer(1.0).timeout
	check("the game is told who and where: " + FileAccess.get_file_as_string(app + "ran.txt").strip_edges(), "Riley room42" in FileAccess.get_file_as_string(app + "ran.txt")); await create_timer(4.0).timeout; check("notices when it closes", lib.state(g) == "play")
	FileAccess.open(app + "save.dat", FileAccess.WRITE).store_string("my save"); FileAccess.open(src + "/data/deep/level.txt", FileAccess.WRITE).store_string("two"); await create_timer(1.1).timeout
	m.version = "1.1"; m.cover = ""; var b2 := {}; Pub.pack(m, b2); Pub.keep(b2.feed); publish(lib); DirAccess.copy_absolute(ProjectSettings.globalize_path(Pub.DIR + "upload/test-game-1-1/games.json"), web + "games.json"); var v11 = local(FileAccess.get_file_as_string(web + "games.json"), Pub.key()); put("games.json", v11); await lib.refresh(); g = lib.find(id)
	check("sees the update, keeps the old cover", lib.state(g) == "update" and g.art != ""); await lib.install(g); check("updates and keeps the save", FileAccess.get_file_as_string(app + "data/deep/level.txt") == "two" and FileAccess.get_file_as_string(app + "save.dat") == "my save" and lib.state(g) == "play")
	# attacks
	var other = Crypto.new().generate_rsa(2048); var b = Sign.open(v11, Pub.key().save_to_string(true), "feed"); b.seq += 100; b.games[0].version = "9.9"; put("games.json", Sign.seal(b, other, "feed")); await lib.refresh(); check("a list signed by someone else is ignored", lib.find(id).version == "1.1")
	b.seq = 1; put("games.json", Sign.seal(b, Pub.key(), "feed")); await lib.refresh(); check("an old list can't replace a newer one", lib.find(id).version == "1.1")
	b.seq = int(Time.get_unix_time_from_system()) + 500; put("games.json", Sign.seal(b, Pub.key(), "feed")); var z = web + "test-game-1-1.zip"; var by = FileAccess.get_file_as_bytes(z); by[by.size() / 2] ^= 255; FileAccess.open(z, FileAccess.WRITE).store_buffer(by); await lib.refresh(); await lib.install(lib.find(id)); check("a changed download is refused: " + lib.errors.get(id, ""), "didn't match" in lib.errors.get(id, "") and FileAccess.get_file_as_string(app + "save.dat") == "my save")
	var ev = ZIPPacker.new(); ev.open(web + "evil.zip"); ev.start_file("../../evil.txt"); ev.write_file("x".to_utf8_buffer()); ev.close_file(); ev.close(); b.seq += 1; b.games[0].url = OS.get_environment("GRUDGE_LIBRARY") + "evil.zip"; b.games[0].sha256 = FileAccess.get_sha256(web + "evil.zip"); put("games.json", Sign.seal(b, Pub.key(), "feed")); await lib.refresh(); await lib.install(lib.find(id)); check("a zip that escapes its folder is refused", "unsafe" in lib.errors.get(id, "") and not FileAccess.file_exists(Lib.root() + "/evil.txt"))
	put("catalog.json", "nonsense"); await lib.refresh(); check("still works offline from the last good list", not lib.find(id).is_empty())
	lib.uninstall(id); check("uninstalls", not DirAccess.dir_exists_absolute(lib.folder(id)) and lib.installed.is_empty())
	print("RESULT ", "PASS" if bad == 0 else "%d FAILED" % bad); quit(bad)
