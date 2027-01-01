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
		var list := []; _walk(m.folder, "", func(rel, size): list.append([rel, size]))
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
	f.games = f.games.filter(func(x): return x.id != id); f.games.append(g); f.seq = maxi(int(f.seq) + 1, int(Time.get_unix_time_from_system()))
	Lib._write(out + "games.json", Sign.seal(f, k, "feed")); Lib._write(DIR + "feed.json", JSON.stringify(f))
	box.folder = ProjectSettings.globalize_path(out); box.files = files; box.tag = tag; box.repo = p.repo
	box.page = "https://github.com/%s/releases/new?tag=%s&title=%s" % [p.repo, tag, ("%s %s" % [g.name, g.version]).uri_encode()]
	box.done = true

# ---------------------------------------------------------------- owner only
## Returns the new signed catalog text, or "" if the key isn't the launcher's.
static func new_catalog(old: Dictionary, makers: Array, key_file: String) -> String:
	var k := CryptoKey.new()
	if k.load(key_file) != OK: return ""
	var c := old.duplicate(true); c.makers = makers; c.seq = maxi(int(c.get("seq", 0)) + 1, int(Time.get_unix_time_from_system()))
	var t := Sign.seal(c, k, "catalog")
	return t if not Sign.open(t, FileAccess.get_file_as_string("res://core/update_public.pem"), "catalog").is_empty() else ""
