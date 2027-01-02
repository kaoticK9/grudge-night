extends Node
## Every game that lives outside the launcher: finding, installing, updating and starting them.
##
## Trust: catalog.json is signed with the launcher owner's key and lists the approved makers.
## Each maker has a games.json signed with THEIR key, listing their games and the exact checksum
## of every download. Nothing is installed unless both check out.
signal changed()
signal closed(id: String) # an outside game was shut

const Sign = preload("res://core/signing.gd")
const HOME_REPO := "kaoticK9/grudge-night"
const CACHE := "user://library/"
const MAX_ART := 6 * 1024 * 1024

var games: Array = []        # everything on offer, newest info
var makers: Array = []       # approved makers, from the catalog
var catalog := {}            # the raw catalog body, for the owner's tools
var installed := {}          # id -> {version, exe, size}
var busy := {}               # id -> {what, part} while installing
var errors := {}             # id -> message
var running := {}            # id -> pid
var offline := false
var steam_games: Array = []
var hidden := {}             # id -> [who deleted it from the list]; "owner" or a maker's slug
var gone: Array = []         # the games behind those ids, so they can be put back
var news: Array = []         # {title, text, date, game}
var _icons := {}
var _art := {}
var _check := 0.0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE + "art"))
	installed = _json(FileAccess.get_file_as_string(root().path_join("installed.json"))) if FileAccess.file_exists(root().path_join("installed.json")) else {}
	if FileAccess.file_exists(CACHE + "hidden.json"): hidden = _json(FileAccess.get_file_as_string(CACHE + "hidden.json"))
	refresh(); read_steam()

static func base_url() -> String:
	var test := OS.get_environment("GRUDGE_LIBRARY") # tests only: a server on this same PC
	if test.begins_with("http://127.0.0.1:"): return test
	var u: String = Boot._address()
	return u.get_base_dir() + "/" if u != "" else "https://raw.githubusercontent.com/%s/download/" % HOME_REPO

## Games live outside the launcher's own folder, so replacing the launcher never loses them.
static func root() -> String:
	var local := OS.get_environment("LOCALAPPDATA")
	var r := local.replace("\\", "/").path_join("GrudgeNight/Games") if local != "" else ProjectSettings.globalize_path("user://games")
	DirAccess.make_dir_recursive_absolute(r)
	return r

func find(id: String) -> Dictionary:
	for g in games:
		if g.id == id: return g
	for g in steam_games:
		if g.id == id: return g
	return {}

# ---------------------------------------------------------------- the list
var _refreshing := false
var _age := 0.0
func refresh() -> void:
	if _refreshing:
		while _refreshing: await get_tree().process_frame
		return
	_refreshing = true; _age = 0.0; var out := {}
	var c := await _signed(base_url() + "catalog.json", CACHE + "catalog.json", FileAccess.get_file_as_string(Boot.PUBLIC_KEY), "catalog")
	catalog = c; makers = c.get("makers", [])
	for id in _ids(c.get("hide", [])): out[id] = ["owner"]
	var first := games.is_empty(); var list: Array = []
	for g in c.get("games", []): _add(list, g, "house", str(g.get("maker", c.get("name", ""))) if g is Dictionary else "")
	if first: games = list.filter(func(g): return not hidden.has(g.id)); changed.emit()
	for m in makers:
		var slug := clean_id(str(m.get("name", "")))
		if slug == "" or not good_url(str(m.get("feed", ""))): continue
		var keep := CACHE + "feed-%s.json" % slug
		# a release, or a branch for AIs that can push files but not make releases. Whichever list is newer wins.
		for at in feeds_of(m): await _signed(at, keep, str(m.get("key", "")), "feed", false)
		var f := Sign.open(FileAccess.get_file_as_string(keep), str(m.get("key", "")), "feed") if FileAccess.file_exists(keep) else {}
		for g in f.get("games", []): _add(list, g, slug, str(m.name))
		for id in _ids(f.get("hide", [])): # makers can delete their own games, admins anyone's
			if id.begins_with(slug + ".") or (m.get("admin", false) is bool and m.get("admin", false)): out[id] = out.get(id, []) + [slug]
		if first: games = list.filter(func(g): return not hidden.has(g.id)); changed.emit()
	for g in list:
		if g.kind == "follow": await _follow(g)
	# a game the owner listed for someone gives way once they publish it themselves
	list = list.filter(func(g): return not (g.id.begins_with("house.") and list.any(func(o): return o.id == clean_id(g.maker) + "." + g.id.trim_prefix("house."))))
	for id in _ids(c.get("keep", [])): out.erase(id) # the owner has the last word
	hidden = out; _write(CACHE + "hidden.json", JSON.stringify(out)); gone = list.filter(func(g): return hidden.has(g.id)); list = list.filter(func(g): return not hidden.has(g.id))
	games = list # swapped in one go, so nothing blinks out while you're looking at it
	_make_news(); _refreshing = false; changed.emit()

static func _ids(v: Variant) -> Array: return v.filter(func(x): return x is String) if v is Array else []

func _make_news() -> void:
	news = []
	for n in catalog.get("news", []): if n is Dictionary: news.append({"title": str(n.get("title", "")).left(90), "text": str(n.get("text", "")).left(1200), "date": str(n.get("date", "")).left(10), "game": str(n.get("game", "")).left(60)})
	for g in games:
		if g.version != "" and g.date != "": news.append({"title": "%s %s" % [g.name, g.version], "text": g.notes if g.notes != "" else "A new version is out.", "date": g.date, "game": g.id})
	news.sort_custom(func(a, b): return a.date > b.date)

# ---------------------------------------------------------------- your Steam games
const SteamLib = preload("res://core/steam_library.gd")
func read_steam() -> void:
	var box := {"list": []}
	var job := WorkerThreadPool.add_task(func(): box.list = SteamLib.read())
	while not WorkerThreadPool.is_task_completed(job): await get_tree().create_timer(0.1).timeout
	WorkerThreadPool.wait_for_task_completion(job); steam_games = box.list; changed.emit()

func _add(list: Array, raw: Variant, slug: String, maker: String) -> void:
	if not raw is Dictionary: return
	var g := {"id": slug + "." + clean_id(str(raw.get("id", ""))), "maker": maker, "outside": true}
	for k in ["name", "line", "kind", "version", "url", "sha256", "exe", "art", "follow", "version_file", "players", "notes", "date", "icon"]: g[k] = str(raw.get(k, "")).left(1200)
	g.size = int(raw.get("size", 0))
	if g.name == "" or not g.kind in ["app", "web", "follow"]: return
	if g.kind == "web" and not good_url(g.url): return
	if g.kind == "app" and (not good_url(g.url) or safe_path(g.exe) == "" or g.sha256.length() != 64): return
	if g.kind == "follow" and (not good_url(g.follow) or safe_path(g.exe) == ""): return
	list.append(g)

## Games that already publish their own latest.json {version, downloadUrl, sha256}.
func _follow(g: Dictionary) -> void:
	var keep: String = CACHE + "follow-%s.json" % g.id
	var got := await _get_url(g.follow)
	var j := _json(got.get_string_from_utf8())
	if j.has("version") and j.has("downloadUrl"): _write(keep, JSON.stringify(j))
	elif FileAccess.file_exists(keep): j = _json(FileAccess.get_file_as_string(keep))
	g.date = str(j.get("publishedAt", "")).left(10); g.notes = str(j.get("notes", g.notes)).left(1200)
	g.version = str(j.get("version", "")); g.url = str(j.get("downloadUrl", "")); g.sha256 = str(j.get("sha256", "")).to_lower()
	if not good_url(g.url) or g.sha256.length() != 64: g.version = ""

static func feeds_of(m: Dictionary) -> Array:
	var r := str(m.get("repo", "")); var out := [str(m.feed)]
	if RegEx.create_from_string("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$").search(r) and str(m.feed).begins_with("https://github.com/"): out.append("https://raw.githubusercontent.com/%s/kflauncher/games.json" % r)
	return out

func _signed(url: String, keep: String, key: String, what: String, main := true) -> Dictionary:
	var got := (await _get_url(url)).get_string_from_utf8()
	var fresh := Sign.open(got, key, what)
	var old := Sign.open(FileAccess.get_file_as_string(keep), key, what) if FileAccess.file_exists(keep) else {}
	if main: offline = got == ""
	if fresh.is_empty() or int(fresh.get("seq", 0)) < int(old.get("seq", 0)): return old # never go backwards
	_write(keep, got)
	return fresh

# ---------------------------------------------------------------- state of one game
func state(g: Dictionary) -> String:
	if busy.has(g.id): return "busy"
	if is_running(g.id): return "running"
	if g.kind in ["web", "steam", "built"]: return "play"
	if not installed.has(g.id): return "install" if g.version != "" else "unavailable"
	return "update" if g.version != "" and have_version(g) != g.version else "play"

func have_version(g: Dictionary) -> String:
	if g.version_file != "": # some games update themselves; believe what they say
		var f := folder(g.id).path_join("app").path_join(safe_path(g.version_file))
		if FileAccess.file_exists(f): return FileAccess.get_file_as_string(f).strip_edges()
	return str(installed.get(g.id, {}).get("version", ""))

func folder(id: String) -> String: return root().path_join(clean_id(id.replace(".", "-")))

# ---------------------------------------------------------------- installing
func install(g: Dictionary) -> void:
	if busy.has(g.id) or not g.kind in ["app", "follow"] or g.version == "": return
	errors.erase(g.id)
	busy[g.id] = {"what": "Downloading", "part": 0.0}; changed.emit()
	var why := await _install(g)
	busy.erase(g.id)
	if why != "": errors[g.id] = why
	changed.emit()

func _install(g: Dictionary) -> String:
	var dir := folder(g.id); var zip := dir.path_join("download.zip"); var app := dir.path_join("app")
	DirAccess.make_dir_recursive_absolute(app)
	var h := HTTPRequest.new(); h.use_threads = true; h.download_file = zip; h.body_size_limit = -1; h.timeout = 0.0; add_child(h)
	if h.request(g.url) != OK: h.queue_free(); return "Couldn't start the download."
	var out := []
	h.request_completed.connect(func(r, code, _h, _b): out.append([r, code]))
	var idle := 0.0; var last := 0
	while out.is_empty():
		await get_tree().create_timer(0.2).timeout
		var total := h.get_body_size() if h.get_body_size() > 0 else int(g.size); var got := h.get_downloaded_bytes()
		busy[g.id] = {"what": "Downloading", "part": float(got) / total if total > 0 else 0.0}
		idle = 0.0 if got != last else idle + 0.2; last = got
		if idle > 45.0: h.cancel_request(); break
	h.queue_free()
	if out.is_empty() or out[0][0] != HTTPRequest.RESULT_SUCCESS or out[0][1] != 200:
		_erase(zip); return "The download didn't finish. Check your connection and try again."
	busy[g.id] = {"what": "Checking", "part": 1.0}
	var box := {"ok": false, "why": "", "part": 0.0, "size": 0}
	var job := WorkerThreadPool.add_task(func():
		if FileAccess.get_sha256(zip).to_lower() != g.sha256.to_lower(): box.why = "The file didn't match what its maker published, so it wasn't installed."; return
		if g.url.get_extension().to_lower() == "exe": _place(zip, app.path_join(safe_path(g.exe)), box)
		else: _unpack(zip, app, box))
	while not WorkerThreadPool.is_task_completed(job):
		await get_tree().create_timer(0.1).timeout
		busy[g.id] = {"what": "Unpacking" if box.part > 0 else "Checking", "part": box.part}
	WorkerThreadPool.wait_for_task_completion(job)
	_erase(zip)
	if box.why != "": return box.why
	if not FileAccess.file_exists(app.path_join(safe_path(g.exe))): return "The download is missing its program (%s)." % g.exe
	installed[g.id] = {"version": g.version, "exe": g.exe, "size": box.size, "name": g.name}
	_write(root().path_join("installed.json"), JSON.stringify(installed, "  "))
	return ""

## A game that is just one .exe.
static func _place(from: String, to: String, box: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(to.get_base_dir()); box.size = FileAccess.open(from, FileAccess.READ).get_length()
	if DirAccess.copy_absolute(from, to) != OK: box.why = "Couldn't write %s. Close the game if it's still running." % to.get_file()

## Unpacks over the old version, so save files a game keeps beside itself survive an update.
static func _unpack(zip: String, to: String, box: Dictionary) -> void:
	var z := ZIPReader.new()
	if z.open(zip) != OK: box.why = "The download isn't a working zip."; return
	var files := z.get_files(); var n := 0
	for f in files:
		n += 1; box.part = float(n) / files.size()
		if f.ends_with("/") or f.ends_with("\\"): continue
		var p := safe_path(f)
		if p == "": box.why = "The zip has an unsafe file name in it (%s)." % f.left(60); break
		DirAccess.make_dir_recursive_absolute(to.path_join(p).get_base_dir())
		var o := FileAccess.open(to.path_join(p), FileAccess.WRITE)
		if o == null: box.why = "Couldn't write %s. Close the game if it's still running." % p.get_file(); break
		var data := z.read_file(f); o.store_buffer(data); box.size += data.size(); o.close()
	z.close()

func uninstall(id: String) -> void:
	if busy.has(id) or is_running(id): return
	_erase_dir(folder(id)); installed.erase(id)
	_write(root().path_join("installed.json"), JSON.stringify(installed, "  ")); changed.emit()

# ---------------------------------------------------------------- playing
## Games can read these to join up with the party (see docs/CONNECT-A-GAME.md).
func play(g: Dictionary, room := "") -> String:
	if g.kind == "web":
		OS.shell_open(g.url); return ""
	if g.kind == "steam":
		OS.shell_open("steam://rungameid/%d" % g.appid); return ""
	if is_running(g.id): return ""
	var exe := safe_path(str(installed.get(g.id, {}).get("exe", g.exe)))
	var dir := folder(g.id); var full := dir.path_join("app").path_join(exe)
	if exe == "" or not FileAccess.file_exists(full): return "%s isn't installed properly. Uninstall it and try again." % g.name
	for kv in [["GRUDGE_PLAYER", Net.my_name], ["GRUDGE_ROOM", room], ["GRUDGE_SEAT", str(maxi(0, Net.my_seat))], ["GRUDGE_HOST", "1" if Net.is_host or room == "" else "0"], ["GRUDGE_PLAYERS", str(maxi(1, Net.roster.filter(func(r): return not r.bot).size()))]]:
		OS.set_environment(kv[0], kv[1])
	var pid := -1
	if OS.has_feature("windows"):
		# A small .bat, because many games need to start inside their own folder.
		var sub := ("app/" + exe).get_base_dir().replace("/", "\\")
		_write(dir.path_join("start.bat"), "@echo off\r\nchcp 65001 >nul\r\ncd /d \"%%~dp0%s\"\r\n\"%s\"\r\n" % [sub, exe.get_file()])
		pid = OS.create_process("cmd.exe", ["/d", "/c", dir.path_join("start.bat").replace("/", "\\")])
	else:
		OS.execute("chmod", ["+x", full]); pid = OS.create_process(full, [])
	if pid <= 0: return "Windows wouldn't start %s. Your antivirus may have blocked it." % g.name
	running[g.id] = pid; Sfx.music(false); changed.emit()
	return ""

func is_running(id: String) -> bool: return running.has(id)

func _process(dt: float) -> void:
	_check += dt; _age += dt
	if _age > 240.0 and not _refreshing and not Net.in_game and busy.is_empty() and running.is_empty(): refresh() # new games appear while it's open
	if _check < 1.0: return
	_check = 0.0
	for id in running.keys():
		if not OS.is_process_running(running[id]):
			running.erase(id); closed.emit(id); changed.emit()

# ---------------------------------------------------------------- covers
func art(g: Dictionary, done: Callable) -> void:
	var url: String = g.get("art", "")
	if url.begins_with("res://"): done.call(load(url)); return
	if not good_url(url): return
	if not _art.has(url):
		var keep := CACHE + "art/" + url.sha256_text().left(24) + "." + url.get_extension().left(4).to_lower()
		if not FileAccess.file_exists(keep):
			var got := await _get_url(url, MAX_ART)
			if got.is_empty(): return
			var f := FileAccess.open(keep, FileAccess.WRITE)
			if f: f.store_buffer(got); f.close()
		var im := _picture(FileAccess.get_file_as_bytes(keep))
		if im == null: _erase(ProjectSettings.globalize_path(keep)); return
		if im.get_width() > 1600: im.resize(1600, 1600 * im.get_height() / im.get_width())
		_art[url] = ImageTexture.create_from_image(im)
	if done.is_valid(): done.call(_art[url])

## A square, round-cornered icon for any game.
func icon(g: Dictionary, done: Callable) -> void:
	var from := picture_url(g); var key: String = g.id + "|" + from # a new picture has a new address, so it shows straight away
	if _icons.has(key): done.call(_icons[key]); return
	var src: Image = null
	if g.kind == "steam": src = await _steam_art(g)
	else:
		var box := []; var h := {"art": from}
		await art(h, func(t): box.append(t))
		if not box.is_empty(): src = box[0].get_image()
	if src == null: return
	_icons[key] = ImageTexture.create_from_image(_square(src))
	if done.is_valid(): done.call(_icons[key])

## The owner can put a new picture on the launcher's own games. Makers change theirs in their own list.
func picture_url(g: Dictionary) -> String:
	if g.id.begins_with("house.") or g.kind == "built":
		var covers = catalog.get("covers", {}); var c := str(covers.get(g.id.trim_prefix("house."), "")) if covers is Dictionary else ""
		if good_url(c): return c
	return g.get("icon", "") if g.get("icon", "") != "" else g.get("art", "")

## Uses a list the owner just published, without waiting for GitHub to start serving it.
func take_catalog(text: String) -> void:
	var c := Sign.open(text, FileAccess.get_file_as_string(Boot.PUBLIC_KEY), "catalog")
	if c.is_empty(): return
	_write(CACHE + "catalog.json", text); catalog = c; makers = c.get("makers", []); changed.emit()

static func _square(im: Image) -> Image:
	im = im.duplicate()
	if im.is_compressed(): im.decompress()
	im.clear_mipmaps(); im.convert(Image.FORMAT_RGBA8)
	var s := mini(im.get_width(), im.get_height()); var tall := im.get_height() > im.get_width()
	im = im.get_region(Rect2i((im.get_width() - s) / 2, int((im.get_height() - s) * (0.25 if tall else 0.5)), s, s)); im.resize(288, 288, Image.INTERPOLATE_LANCZOS)
	var r := 40
	for x in r:
		for y in r:
			var a := clampf(r + 0.5 - Vector2(r - x - 0.5, r - y - 0.5).length(), 0.0, 1.0)
			if a < 1.0:
				for q in [[x, y], [287 - x, y], [x, 287 - y], [287 - x, 287 - y]]: var c := im.get_pixel(q[0], q[1]); c.a *= a; im.set_pixel(q[0], q[1], c)
	im.generate_mipmaps()
	return im

func _steam_art(g: Dictionary) -> Image:
	if g.get("file", "") != "":
		var im := _picture(FileAccess.get_file_as_bytes(g.file))
		if im: return im
	var keep := CACHE + "art/steam-%d.jpg" % g.appid
	if not FileAccess.file_exists(keep):
		for n in ["library_600x900.jpg", "header.jpg"]:
			var got := await _get_url("https://cdn.cloudflare.steamstatic.com/steam/apps/%d/%s" % [g.appid, n], MAX_ART)
			if _picture(got) != null:
				var f := FileAccess.open(keep, FileAccess.WRITE)
				if f: f.store_buffer(got); f.close()
				break
	return _picture(FileAccess.get_file_as_bytes(keep)) if FileAccess.file_exists(keep) else null

static func _picture(b: PackedByteArray) -> Image:
	if b.size() < 12: return null
	var im := Image.new(); var e := ERR_INVALID_DATA
	if b[0] == 0x89: e = im.load_png_from_buffer(b)
	elif b[0] == 0xFF: e = im.load_jpg_from_buffer(b)
	elif b[0] == 0x52: e = im.load_webp_from_buffer(b)
	return im if e == OK and im.get_width() > 0 else null

# ---------------------------------------------------------------- small safe helpers
static func good_url(u: String) -> bool:
	return u.begins_with("https://") and not "\"" in u and not " " in u or u.begins_with("http://127.0.0.1:")
static func clean_id(s: String) -> String:
	var o := ""
	for c in s.to_lower().replace(" ", "-"): if c in "abcdefghijklmnopqrstuvwxyz0123456789-": o += c
	return o.left(48).trim_prefix("-")
## A relative path that stays inside its folder, or "". Accepts zips made with backslashes.
static func safe_path(p: String) -> String:
	p = p.replace("\\", "/")
	if p == "" or p.begins_with("/") or ":" in p or "\"" in p or "%" in p: return ""
	for part in p.split("/"): if part in ["", ".", ".."] or part.ends_with(" ") or part.ends_with("."): return ""
	return p
static func _json(t: String) -> Dictionary:
	var j := JSON.new(); return j.data if j.parse(t) == OK and j.data is Dictionary else {}
static func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string(text)
static func _erase(path: String) -> void:
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
static func _erase_dir(d: String) -> void:
	if not d.begins_with(root()) or d.length() <= root().length() + 1: return
	for f in DirAccess.get_files_at(d): DirAccess.remove_absolute(d.path_join(f))
	for s in DirAccess.get_directories_at(d): _erase_dir(d.path_join(s))
	DirAccess.remove_absolute(d)
func _get_url(url: String, limit := 2 * 1024 * 1024) -> PackedByteArray:
	var h := HTTPRequest.new(); h.use_threads = true; h.timeout = 20.0; h.body_size_limit = limit; add_child(h)
	if h.request(url) != OK: h.queue_free(); return PackedByteArray()
	var r: Array = await h.request_completed
	h.queue_free()
	return r[3] if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200 else PackedByteArray()
