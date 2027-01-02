extends RefCounted
## The maker's side: your identity on this PC, packing a game, and (for the launcher's owner) approving makers.
const Sign = preload("res://core/signing.gd")
const Lib = preload("res://core/library.gd")
const DIR := "user://publisher/"
const CARD := "GRUDGE-MAKER:"
const SKIP := [".git", ".vs", ".svn", "node_modules", "__pycache__"]
const SECRET := [".pem", ".key", ".pfx", ".env"]
const MAX := 2000 * 1024 * 1024 # GitHub's limit for one release file is just over this

static func profile() -> Dictionary: return Lib._json(FileAccess.get_file_as_string(DIR + "profile.json")) if FileAccess.file_exists(DIR + "profile.json") else {}

static func good_repo(r: String) -> bool:
	var p := r.split("/")
	if p.size() != 2: return false
	for part in p:
		if part == "" or part.begins_with("."): return false
		for c in part: if not c.to_lower() in "abcdefghijklmnopqrstuvwxyz0123456789-_.": return false
	return true

## Uses the identity the command-line tool made, so the launcher and your AI are the same maker.
static func adopt() -> void:
	if FileAccess.file_exists(DIR + "maker-key.pem"): return
	var home := OS.get_environment("KF_HOME")
	if home == "": home = (OS.get_environment("USERPROFILE") if OS.has_feature("windows") else OS.get_environment("HOME")).replace("\\", "/").path_join(".kflauncher")
	var k := CryptoKey.new(); var p := Lib._json(FileAccess.get_file_as_string(home.path_join("profile.json"))) if FileAccess.file_exists(home.path_join("profile.json")) else {}
	if not p.has("name") or not good_repo(str(p.get("repo", ""))) or k.load(home.path_join("maker-key.pem")) != OK: return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR)); k.save(DIR + "maker-key.pem"); Lib._write(DIR + "profile.json", JSON.stringify({"name": str(p.name).left(24), "repo": p.repo}))

## What a dropped file or folder looks like: {folder, only, exes, name, size, count, warn} or {why}.
static func look_at(path: String) -> Dictionary:
	path = path.replace("\\", "/"); var d := {"folder": path, "only": "", "exes": [], "warn": "", "why": "", "size": 0, "count": 0}
	if not DirAccess.dir_exists_absolute(path):
		match path.get_extension().to_lower():
			"zip":
				var to := ProjectSettings.globalize_path(DIR + "drop"); _wipe(to); DirAccess.make_dir_recursive_absolute(to); var box := {"ok": false, "why": "", "part": 0.0, "size": 0}
				Lib._unpack(path, to, box)
				if box.why != "": return {"why": box.why}
				d.folder = to
			"exe":
				d.folder = path.get_base_dir(); d.only = path.get_file(); d.exes = [d.only]
				# an .exe with its parts beside it needs the lot; a lone one in Downloads doesn't
				var near := DirAccess.get_files_at(d.folder)
				d.parts = near.size() < 400 and (Array(near).any(func(f): return f.get_extension().to_lower() in ["dll", "pck"] ) or DirAccess.dir_exists_absolute(path.get_basename() + "_Data"))
				if d.parts: d.only = ""
			_: return {"why": "Drop the game's folder, a .zip or an .exe."}
	# a zip or folder that only holds one folder: step inside
	while d.only == "" and DirAccess.get_files_at(d.folder).is_empty() and DirAccess.get_directories_at(d.folder).size() == 1: d.folder = d.folder.path_join(DirAccess.get_directories_at(d.folder)[0])
	if path.get_extension().to_lower() != "exe": d.exes = programs(d.folder)
	for x in d.exes: # the one named after the game, if there is one
		if Lib.clean_id(x.get_basename()) == Lib.clean_id(d.folder.get_file()): d.exes.erase(x); d.exes.push_front(x); break
	_measure(d)
	var top := Array(DirAccess.get_files_at(d.folder)); var dirs := Array(DirAccess.get_directories_at(d.folder))
	if d.only == "" and (top.any(func(f): return f.get_extension().to_lower() in ["sln", "csproj", "uproject"] or f == "project.godot") or "ProjectSettings" in dirs): d.warn = "This looks like the project you make the game in, not the finished game. Drop the built version instead."
	if d.exes.is_empty(): return {"why": d.warn if d.warn != "" else "There's no .exe in there. Drop the finished Windows game."}
	d.name = nice_name(path.get_file().get_basename() if path.get_extension().to_lower() in ["zip", "exe"] else path.get_file(), d.exes[0])
	return d

static func _measure(d: Dictionary) -> void:
	d.size = 0; d.count = 0
	if d.only != "": d.count = 1; d.size = FileAccess.open(d.folder.path_join(d.only), FileAccess.READ).get_length(); return
	_walk(d.folder, "", func(_r, n): d.size += n; d.count += 1)

static func nice_name(from: String, exe: String) -> String:
	var n := from
	if Lib.clean_id(n) in ["", "build", "builds", "bin", "release", "debug", "publish", "windows", "win64", "win-x64", "export", "dist", "output", "game", "app", "drop"]: n = exe.get_file().get_basename()
	n = RegEx.create_from_string("(?i)[-_ ]*(win(dows)?[-_ ]?(x?64|x?86|32)?|x64|release|build|v?\\d+(\\.\\d+)+)(?=$|[-_ ])").sub(n, "", true).replace("_", " ").replace("-", " ").strip_edges()
	n = RegEx.create_from_string("([a-z])([A-Z])").sub(n, "$1 $2", true)
	return n.left(40) if n != "" else exe.get_file().get_basename()

static func next_version(v: String) -> String:
	var m := RegEx.create_from_string("^(.*?)(\\d+)(\\D*)$").search(v)
	return m.get_string(1) + str(m.get_string(2).to_int() + 1) + m.get_string(3) if m else v + ".1"

static func _wipe(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d) or not d.begins_with(ProjectSettings.globalize_path(DIR)): return
	for f in DirAccess.get_files_at(d): DirAccess.remove_absolute(d.path_join(f))
	for s in DirAccess.get_directories_at(d): _wipe(d.path_join(s)); DirAccess.remove_absolute(d.path_join(s))

## Slow (a few seconds): makes your key. Run it on a thread.
static func create(name: String, repo: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	if not FileAccess.file_exists(DIR + "maker-key.pem"): Crypto.new().generate_rsa(3072).save(DIR + "maker-key.pem")
	Lib._write(DIR + "profile.json", JSON.stringify({"name": name.left(24), "repo": repo}))

static func key() -> CryptoKey:
	var k := CryptoKey.new()
	return k if k.load(DIR + "maker-key.pem") == OK else null

## What you send the launcher's owner once. It has nothing secret in it.
static func card() -> String:
	var p := profile(); var k := key()
	if p.is_empty() or k == null: return ""
	return CARD + Marshalls.utf8_to_base64(JSON.stringify({"name": p.name, "repo": p.repo, "key": k.save_to_string(true)}))

static func read_card(text: String) -> Dictionary:
	text = text.strip_edges().replace("\n", "").replace("\r", "").replace(" ", "")
	if not text.begins_with(CARD): return {}
	var d := Lib._json(Marshalls.base64_to_utf8(text.trim_prefix(CARD))); var k := CryptoKey.new()
	if not good_repo(str(d.get("repo", ""))) or Lib.clean_id(str(d.get("name", ""))) in ["", "house"] or k.load_from_string(str(d.get("key", "")), true) != OK: return {}
	return {"name": str(d.name).left(24), "repo": d.repo, "key": d.key, "feed": feed_url(d.repo)}

static func feed_url(repo: String) -> String: return "https://github.com/%s/releases/latest/download/games.json" % repo
static func feed() -> Dictionary:
	var d := Lib._json(FileAccess.get_file_as_string(DIR + "feed.json")) if FileAccess.file_exists(DIR + "feed.json") else {}
	return d if d.has("games") else {"seq": 0, "games": []}

## Starts from whatever is live, in case you last published from another PC or with the command-line tool.
static func use_live(text: String) -> void:
	var k := key(); var live := Sign.open(text, k.save_to_string(true), "feed") if k else {}
	if live.has("games") and int(live.get("seq", 0)) > int(feed().seq): Lib._write(DIR + "feed.json", JSON.stringify(live))

## Programs in a folder, most likely one first.
static func programs(folder: String) -> Array:
	var out := []; _walk(folder, "", func(rel, size): if rel.get_extension().to_lower() == "exe": out.append([rel, size]))
	var dull := ["unitycrashhandler", "createdump", "unins", "crashpad", "updater", "setup", "redist", "console"]
	out.sort_custom(func(a, b):
		var da: bool = dull.any(func(w): return w in a[0].get_file().to_lower()); var db: bool = dull.any(func(w): return w in b[0].get_file().to_lower())
		if da != db: return db
		return a[0].count("/") < b[0].count("/") if a[0].count("/") != b[0].count("/") else a[1] > b[1])
	return out.map(func(x): return x[0])

static func _walk(base: String, rel: String, each: Callable) -> void:
	var at := base.path_join(rel) if rel != "" else base
	var d := DirAccess.open(at)
	if d == null: return
	d.include_hidden = true
	for f in d.get_files():
		if "." + f.get_extension().to_lower() in SECRET or f == ".env": continue
		var r := rel.path_join(f) if rel != "" else f; var h := FileAccess.open(base.path_join(r), FileAccess.READ)
		if h: each.call(r, h.get_length())
	for s in d.get_directories(): if not s.to_lower() in SKIP and not d.is_link(s): _walk(base, rel.path_join(s) if rel != "" else s, each)

## Packs one game. m: {name, line, version, kind, folder, exe, url, players, cover}. Fills box as it goes. Run on a thread.
static func pack(m: Dictionary, box: Dictionary) -> void:
	var p := profile(); var k := key()
	if p.is_empty() or k == null: box.why = "Set up your maker name first."; return
	var id := Lib.clean_id(m.name); var ver := Lib.clean_id(str(m.version).replace(".", "-")); var tag := "%s-%s" % [id, ver]
	if id == "" or ver == "": box.why = "Give the game a name and a version."; return
	var out := DIR + "upload/" + tag + "/"; DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var from := "https://github.com/%s/releases/download/%s/" % [p.repo, tag]
	var g := {"id": id, "name": str(m.name).left(40), "line": str(m.line).left(200), "version": str(m.version).left(24), "kind": m.kind, "players": str(m.get("players", "")).left(12), "notes": str(m.get("notes", "")).left(1200), "date": Time.get_date_string_from_system()}
	var files := ["games.json"]
	if m.kind == "app":
		var list := []
		if m.get("only", "") != "": list = [[m.only, 0]]
		else: _walk(m.folder, "", func(rel, size): list.append([rel, size]))
		if list.is_empty(): box.why = "That folder is empty."; return
		var total := 0; for f in list: total += f[1]
		var zip := out + tag + ".zip"; var z := ZIPPacker.new()
		if z.open(zip) != OK: box.why = "Couldn't create the zip."; return
		var done := 0
		for f in list:
			var h := FileAccess.open(m.folder.path_join(f[0]), FileAccess.READ)
			if h == null: box.why = "Couldn't read %s. Is the game still running?" % f[0]; z.close(); return
			z.start_file(f[0])
			while h.get_position() < h.get_length(): var part := h.get_buffer(1 << 20); z.write_file(part); done += part.size(); box.part = float(done) / maxi(1, total)
			z.close_file()
		z.close()
		g.exe = m.exe; g.url = from + tag + ".zip"; g.sha256 = FileAccess.get_sha256(zip); g.size = FileAccess.open(zip, FileAccess.READ).get_length()
		if g.size > MAX: box.why = "The packed game is over 2 GB, which is more than GitHub accepts in one file."; return
		files.append(tag + ".zip")
	else: g.url = m.url
	var f := feed(); var before: Dictionary = {}
	for x in f.games: if x.id == id: before = x
	if str(m.get("cover", "")) != "":
		var im := Lib._picture(FileAccess.get_file_as_bytes(m.cover))
		if im == null: box.why = "The cover needs to be a PNG, JPG or WebP picture."; return
		if im.get_width() > 1280: im.resize(1280, 1280 * im.get_height() / im.get_width(), Image.INTERPOLATE_LANCZOS)
		im.convert(Image.FORMAT_RGB8); im.save_jpg(out + tag + ".jpg", 0.88); g.art = from + tag + ".jpg"; files.append(tag + ".jpg")
	elif before.has("art"): g.art = before.art
	if f.has("hide"): f.hide = f.hide.filter(func(x): return x != Lib.clean_id(p.name) + "." + id) # deleted it once, and now it's back
	f.games = f.games.filter(func(x): return x.id != id); f.games.append(g); f.seq = maxi(int(f.seq) + 1, int(Time.get_unix_time_from_system()))
	Lib._write(out + "games.json", Sign.seal(f, k, "feed"))
	box.feed = f # kept only once it's really uploaded
	box.folder = ProjectSettings.globalize_path(out); box.files = files; box.tag = tag; box.repo = p.repo
	box.page = "https://github.com/%s/releases/new?tag=%s&title=%s" % [p.repo, tag, ("%s %s" % [g.name, g.version]).uri_encode()]
	box.game = g; box.done = true

static func keep(f: Dictionary) -> void: Lib._write(DIR + "feed.json", JSON.stringify(f))

# ---------------------------------------------------------------- owner only
## Returns the new signed catalog text, or "" if the key isn't the launcher's.
## A new picture for a game you've already published. The game itself isn't uploaded again.
static func repaint(id: String, picture: String, box: Dictionary) -> void:
	var p := profile(); var k := key(); var f := feed().duplicate(true); var g := {}
	for x in f.games: if x.id == id: g = x
	if g.is_empty() or k == null: box.why = "That game isn't in your list."; return
	var stamp := int(Time.get_unix_time_from_system()); var tag := "%s-picture-%d" % [id, stamp]; var out := DIR + "upload/" + tag + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var b := jpg(picture)
	if b.is_empty(): box.why = "That picture can't be used. Try a PNG or JPG."; return
	var w := FileAccess.open(out + tag + ".jpg", FileAccess.WRITE); w.store_buffer(b); w.close()
	g.erase("icon"); g.art = "https://github.com/%s/releases/download/%s/%s.jpg" % [p.repo, tag, tag]; f.seq = maxi(int(f.seq) + 1, stamp)
	Lib._write(out + "games.json", Sign.seal(f, k, "feed"))
	box.feed = f; box.tag = tag; box.name = g.name; box.folder = ProjectSettings.globalize_path(out); box.files = [tag + ".jpg", "games.json"]; box.done = true

## Deletes a game from the list, or puts it back. For your own games, or anyone's if you're an admin.
static func set_hidden(id: String, off: bool, box: Dictionary) -> void:
	var k := key(); var f := feed().duplicate(true)
	if k == null: box.why = "Set up your maker ID first, by uploading a game."; return
	f.hide = Lib._ids(f.get("hide", [])).filter(func(x): return x != id)
	if off: f.hide.append(id)
	var stamp := int(Time.get_unix_time_from_system()); var tag := "list-%d" % stamp; var out := DIR + "upload/" + tag + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out)); f.seq = maxi(int(f.seq) + 1, stamp)
	Lib._write(out + "games.json", Sign.seal(f, k, "feed")); box.feed = f; box.tag = tag; box.folder = ProjectSettings.globalize_path(out); box.files = ["games.json"]; box.done = true

## Remembers where the owner's key file is (never what's in it), and only if it's the right one.
static func owner_key() -> String:
	var at := FileAccess.get_file_as_string(DIR + "owner-key-path.txt") if FileAccess.file_exists(DIR + "owner-key-path.txt") else ""
	return at if at != "" and FileAccess.file_exists(at) else ""
static func set_owner_key(path: String) -> bool:
	var k := CryptoKey.new(); var pub := CryptoKey.new(); pub.load_from_string(FileAccess.get_file_as_string("res://core/update_public.pem"), true)
	if k.load(path) != OK or k.save_to_string(true).strip_edges() != pub.save_to_string(true).strip_edges(): return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR)); Lib._write(DIR + "owner-key-path.txt", path); return true

## owner, admin, maker or "": what you may do with this game.
static func may(id: String, makers: Array) -> String:
	if owner_key() != "": return "owner"
	var k := key()
	if k == null: return ""
	var mine := k.save_to_string(true).strip_edges()
	for m in makers:
		if str(m.get("key", "")).strip_edges() == mine: return "admin" if m.get("admin", false) else ("maker" if id.begins_with(Lib.clean_id(m.name) + ".") else "")
	return ""

static func jpg(path: String) -> PackedByteArray:
	var im := Lib._picture(FileAccess.get_file_as_bytes(path))
	if im == null: return PackedByteArray()
	var big := maxi(im.get_width(), im.get_height())
	if big > 1280: im.resize(maxi(1, im.get_width() * 1280 / big), maxi(1, im.get_height() * 1280 / big), Image.INTERPOLATE_LANCZOS)
	if im.detect_alpha() != Image.ALPHA_NONE: # see-through parts go on the launcher's dark blue, not black
		im.convert(Image.FORMAT_RGBA8); var back := Image.create(im.get_width(), im.get_height(), false, Image.FORMAT_RGBA8); back.fill(Color("1b2433")); back.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i.ZERO); im = back
	im.convert(Image.FORMAT_RGB8); return im.save_jpg_to_buffer(0.9)

static func new_catalog(old: Dictionary, makers: Array, key_file: String, covers := {}, change := {}) -> String:
	var k := CryptoKey.new()
	if k.load(key_file) != OK: return ""
	var c := old.duplicate(true); c.makers = makers; c.covers = c.get("covers", {}).merged(covers, true); c.merge(change, true); c.seq = maxi(int(c.get("seq", 0)) + 1, int(Time.get_unix_time_from_system()))
	var t := Sign.seal(c, k, "catalog")
	return t if not Sign.open(t, FileAccess.get_file_as_string("res://core/update_public.pem"), "catalog").is_empty() else ""
