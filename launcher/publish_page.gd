extends VBoxContainer
## Drop a game in, press Upload, and it's an icon for everyone. Also where the owner approves makers.
const Kit = preload("res://launcher/skin.gd")
const Pub = preload("res://core/publisher.gd")
const Lib = preload("res://core/library.gd")
const Registry = preload("res://games/registry.gd")
var _tab := "game"
var _body := Kit.col(14)
var _m := {}          # the game being added
var _d := {}          # what was dropped
var _step := "drop"   # drop, form, work, code, done
var _what := ""
var _box := {}
var _why := ""
var _code := ""
var _bar: ProgressBar
var _stop := false
var _owner_key := ""
var _card_text := ""
var _asks: Array = []
var _pic_id := ""   # the game getting a new picture
var _pic := ""      # the picture

func _ready() -> void:
	add_theme_constant_override("separation", 14); Pub.adopt(); _owner_key = Pub.owner_key(); _blank()
	var top := Kit.row(8); add_child(top); top.add_child(Kit.grow(Kit.label("Add a game", 36, Kit.CREAM, true)))
	for q in [["game", "Add or update"], ["pics", "Pictures"], ["maker", "My maker ID"], ["owner", "Admin"]]: top.add_child(Kit.button(q[1], _go.bind(q[0]), false, 16))
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; add_child(sc)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(_body); _draw()

func _go(tab: String) -> void:
	if _step in ["work", "code"]: return
	_tab = tab; _why = ""; _draw()
	if tab == "owner": _find_asks()
func _blank() -> void: _m = {"name": "", "line": "", "version": "1.0", "kind": "app", "folder": "", "only": "", "exe": "", "url": "", "players": "", "cover": "", "notes": "", "update": false}; _d = {}
func _text(t: String, c := Kit.DIM, bold := false, size := 18) -> void: _body.add_child(Kit.wrap(Kit.label(t, size, c, false, bold), 300))
func _big(t: String, go: Callable) -> Button: var b := Kit.button(t, go, true, 26); b.custom_minimum_size.y = 66; _body.add_child(b); return b

func _draw() -> void:
	if not is_node_ready() and not is_inside_tree(): return
	for c in _body.get_children(): _body.remove_child(c); c.queue_free()
	_bar = null
	match _tab:
		"maker": _maker()
		"owner": _owner()
		"pics": _pics()
		"game":
			match _step:
				"drop": _zone()
				"form": _form()
				"work": _work()
				"code": _sign_in_card()
				"done": _done()
	if _why != "" and _step != "done": _text(_why, Kit.GOLD, true)

# ---------------------------------------------------------------- 1. drop
func drop(files: PackedStringArray) -> void:
	if _step in ["work", "code"]: return
	_why = ""
	if files.size() == 1 and files[0].get_extension().to_lower() in ["png", "jpg", "jpeg", "webp"] and _step != "form" and (_tab == "pics" or not can_paint().is_empty()):
		_tab = "pics"; _take_pic(files[0]); return
	_tab = "game"
	for f in files:
		if f.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp"]: _set_cover(f); files.remove_at(files.find(f)); break
	if files.is_empty():
		if _step != "form": _why = "Got the picture. Now drop the game itself."
		_draw(); return
	var path := files[0]; _step = "work"; _what = "Looking at your game"; _box = {}; _draw()
	var out := {}
	var job := WorkerThreadPool.add_task(func(): out.merge(Pub.look_at(path)))
	while not WorkerThreadPool.is_task_completed(job): await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(job)
	if out.why != "": _why = out.why; _step = "drop"; _draw(); return
	_d = out; _m.kind = "app"; _m.folder = out.folder; _m.only = out.only; _m.exe = out.exes[0]; _why = out.warn
	# the same program as one of your games means it's a new version of it
	var mine: Array = Pub.feed().games; var old := {}
	for g in mine: if g.id == Lib.clean_id(out.name) or g.get("exe", "").get_file() == _m.exe.get_file(): old = g
	if not old.is_empty(): _from(old)
	elif _m.name == "": _m.name = out.name
	_step = "form"; _draw()

func _from(g: Dictionary) -> void:
	for k in ["name", "line", "players"]: _m[k] = str(g.get(k, ""))
	_m.version = Pub.next_version(str(g.version)); _m.update = true
	if g.kind == "web": _m.kind = "web"; _m.url = g.url

func _set_cover(f: String) -> void:
	if Lib._picture(FileAccess.get_file_as_bytes(f)) == null: _why = "That picture can't be used. Try a PNG or JPG."
	else: _m.cover = f

func _zone() -> void:
	var p := Kit.panel(Kit.box(Color(Kit.INK2, 0.7), 20, 30, Kit.YELLOW, 3)); p.custom_minimum_size.y = 300; _body.add_child(p)
	var v := Kit.col(10); v.alignment = BoxContainer.ALIGNMENT_CENTER; p.add_child(v)
	for q in [["Drop your game here", 36, Kit.CREAM, true], ["Its folder, a .zip or an .exe. You can drop the cover picture too. Nothing uploads until you press Upload.", 18, Kit.DIM, false]]: var l := Kit.label(q[0], q[1], q[2], q[3]); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(l)
	var r := Kit.row(8); r.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_child(r)
	r.add_child(Kit.button("Choose a folder", func(): _pick(FileDialog.FILE_MODE_OPEN_DIR, [], func(f): drop([f])), false, 17)); r.add_child(Kit.button("Choose a file", func(): _pick(FileDialog.FILE_MODE_OPEN_FILE, ["*.zip,*.exe;Games"], func(f): drop([f])), false, 17))
	r.add_child(Kit.button("It's a web game", func(): _m.kind = "web"; _step = "form"; _draw(), false, 17))
	var mine: Array = Pub.feed().games
	if not mine.is_empty():
		_text("Your games", Kit.CREAM, true, 21)
		for g in mine:
			var row := Kit.panel(Kit.box(Kit.INK2, 12, 14)); _body.add_child(row); var h := Kit.row(10); row.add_child(h)
			h.add_child(Kit.grow(Kit.label("%s   version %s" % [g.name, g.version], 18, Kit.CREAM, false, true))); h.add_child(Kit.label("Drop the new version above to update it" if g.kind == "app" else "Web game", 15, Kit.DIM))

# ---------------------------------------------------------------- 2. a few words about it
func _ask(at: Container, title: String, key: String, hint := "", mx := 0) -> void:
	at.add_child(Kit.label(title, 16, Kit.DIM, false, true)); var f := Kit.field(hint, _m[key], mx); f.add_theme_font_size_override("font_size", 19); at.add_child(f); f.text_changed.connect(func(x): _m[key] = x.strip_edges())

func _form() -> void:
	var h := Kit.row(24); _body.add_child(h)
	var l := Kit.col(8); h.add_child(l)
	var b := Button.new(); b.custom_minimum_size = Vector2(230, 230); b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; l.add_child(b)
	for st in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(st, Kit.box(Kit.INK2, 30, 0, Kit.YELLOW if st == "hover" else Kit.RAISE, 3))
	b.pressed.connect(func(): _pick(FileDialog.FILE_MODE_OPEN_FILE, ["*.png,*.jpg,*.jpeg,*.webp;Pictures"], func(f): _set_cover(f); _draw()))
	if _m.cover != "":
		var t := TextureRect.new(); t.texture = ImageTexture.create_from_image(Lib._square(Lib._picture(FileAccess.get_file_as_bytes(_m.cover)))); t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(t); Kit.fill(t)
	else: var t: Label = Kit.wrap(Kit.label("Drop a picture here" if not _m.update else "Keeps the current picture, or drop a new one", 18, Kit.DIM, false, true)); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; b.add_child(t); Kit.fill(t, 20)
	var v := Kit.col(6); h.add_child(Kit.grow(v))
	_ask(v, "Name", "name", "", 40); _ask(v, "What is it, in one line?", "line", "", 200)
	if _m.kind == "web": _ask(v, "Web address", "url", "https://")
	var r := Kit.row(12); v.add_child(r)
	var a := Kit.col(6); a.custom_minimum_size.x = 120; r.add_child(a); _ask(a, "Version", "version", "", 24); var c := Kit.col(6); c.custom_minimum_size.x = 120; r.add_child(c); _ask(c, "Players", "players", "1-4", 12)
	var e := Kit.col(6); r.add_child(Kit.grow(e)); _ask(e, "What's new? (optional)", "notes", "", 600)
	if _m.kind == "app":
		var f := Kit.panel(Kit.box(Kit.INK2, 12, 14)); _body.add_child(f); var fr := Kit.row(12); f.add_child(fr)
		fr.add_child(Kit.grow(Kit.wrap(Kit.label("%s, %d %s, %s" % [_m.only if _m.only != "" else _m.folder.get_file() + " folder", _d.count, "file" if _d.count == 1 else "files", String.humanize_size(_d.size)], 17, Kit.CREAM, false, true), 200)))
		if _d.has("parts"): fr.add_child(Kit.button("Use its whole folder" if _m.only != "" else "Use only the .exe", func(): _d.only = "" if _m.only != "" else _d.exes[0]; _m.only = _d.only; Pub._measure(_d); _draw(), false, 15))
		if _d.exes.size() > 1:
			fr.add_child(Kit.label("Starts with", 16, Kit.DIM)); var o := OptionButton.new(); o.add_theme_font_size_override("font_size", 16); o.clip_text = true; o.custom_minimum_size.x = 220; fr.add_child(o)
			for x in _d.exes.slice(0, 20): o.add_item(x)
			o.selected = maxi(0, _d.exes.find(_m.exe)); o.item_selected.connect(func(i): _m.exe = _d.exes[i])
	_big("Upload the update" if _m.update else "Upload to the launcher", _start)
	_text("It goes on your public GitHub, where anyone can download it.", Kit.DIM, false, 15)
	var back := Kit.button("Start over", func(): _blank(); _why = ""; _step = "drop"; _draw(), false, 15); back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _body.add_child(back)

func _pick(mode: int, filters: Array, done: Callable) -> void:
	var d := FileDialog.new(); d.use_native_dialog = true; d.access = FileDialog.ACCESS_FILESYSTEM; d.file_mode = mode; d.filters = PackedStringArray(filters); add_child(d)
	d.dir_selected.connect(done); d.file_selected.connect(done); d.canceled.connect(d.queue_free); d.popup_centered(Vector2i(900, 600))

# ---------------------------------------------------------------- 3. pack and upload
func _start() -> void:
	_why = ""
	if Lib.clean_id(_m.name) == "": _why = "Give the game a name."
	elif _m.version == "": _why = "Give it a version, like 1.0."
	elif _m.kind == "web" and not (Lib.good_url(_m.url) and _m.url.begins_with("https://")): _why = "The web address needs to start with https://"
	if _why != "": _draw(); return
	var err := await _run()
	if not is_inside_tree(): return
	_why = err; _step = "done" if err == "" else "form"; _draw()

func _say(t: String) -> void: _step = "work"; _what = t; _box = {}; _draw()

func _run() -> String:
	var gh: Node = App.github; _stop = false
	var e := await _sign_in()
	if e != "": return e
	if Pub.profile().is_empty():
		_say("Setting up your maker ID"); var nm: String = App.player_name if Lib.clean_id(App.player_name) != "" else gh.login
		if App.library.makers.any(func(x): return Lib.clean_id(x.name) == Lib.clean_id(nm)) or Lib.clean_id(nm) == "house": nm = gh.login # that name is taken
		var job := WorkerThreadPool.add_task(Pub.create.bind(nm, gh.login + "/kf-games"))
		while not WorkerThreadPool.is_task_completed(job): await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(job)
	var p := Pub.profile()
	_say("Checking your GitHub"); e = await gh.ready_repo(p.repo)
	if e != "": return e
	for at in Lib.feeds_of({"feed": Pub.feed_url(p.repo), "repo": p.repo}): Pub.use_live((await App.library._get_url(at)).get_string_from_utf8())
	if Pub.feed().games.any(func(g): return g.id == Lib.clean_id(_m.name) and g.version == _m.version): return "Version %s is already up. Use a higher version so everyone gets the update." % _m.version
	_say("Packing"); var box := {"part": 0.0, "why": "", "done": false}; _box = box
	var pack := WorkerThreadPool.add_task(Pub.pack.bind(_m.duplicate(), box))
	while not WorkerThreadPool.is_task_completed(pack): await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(pack)
	if box.why != "": return box.why
	_say("Uploading %s. Keep the launcher open" % String.humanize_size(int(box.game.get("size", 0))) if box.game.has("size") else "Uploading")
	e = await gh.release(p.repo, box.tag, "%s %s" % [_m.name, _m.version], _m.notes, box.files.map(func(f): return box.folder.path_join(f)))
	if e != "": return e
	Pub.keep(box.feed); _clean(box.folder)
	_say("Putting it in the launcher"); await App.library.refresh()
	if not _approved(): await gh.ask_approval(p.name, Pub.card())
	return ""

func _clean(dir: String) -> void: # the upload copy can be big
	for f in DirAccess.get_files_at(dir): if f.ends_with(".zip"): DirAccess.remove_absolute(dir.path_join(f))
	Pub._wipe(ProjectSettings.globalize_path(Pub.DIR + "drop"))

func _approved() -> bool:
	var k := Pub.key()
	return k != null and App.library.makers.any(func(m): return str(m.get("key", "")).strip_edges() == k.save_to_string(true).strip_edges())

func _work() -> void:
	_text(_what + "...", Kit.CREAM, true, 26)
	_bar = ProgressBar.new(); _bar.max_value = 1; _bar.step = 0.001; _bar.show_percentage = false; _bar.custom_minimum_size.y = 18; _bar.add_theme_stylebox_override("background", Kit.box(Kit.RAISE, 6, 0)); _bar.add_theme_stylebox_override("fill", Kit.box(Kit.YELLOW, 6, 0)); _body.add_child(_bar)
	if _what != "Packing": _bar.indeterminate = true

func _process(_dt: float) -> void:
	if _bar and is_instance_valid(_bar) and not _bar.indeterminate: _bar.value = _box.get("part", 0.0)

func _sign_in_card() -> void:
	_text("Sign in to GitHub", Kit.CREAM, true, 28); _text("Just this once. You'll sign in on GitHub's own site, and the launcher never sees your password.")
	if _code == "": _text("Getting a code...", Kit.YELLOW, true); return
	var p := Kit.panel(Kit.box(Kit.INK2, 16, 24)); _body.add_child(p); var l := Kit.label(_code, 54, Kit.CREAM, true); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; p.add_child(l)
	_big("Open GitHub and paste this code", func(): DisplayServer.clipboard_set(_code); OS.shell_open("https://github.com/login/device"))
	_text("The code is already copied. Once GitHub says you're connected, come back here and the upload carries on by itself. Only ever type in a code you can see here.")
	var c := Kit.button("Cancel", func(): App.github.cancel_sign_in(), false, 16); c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _body.add_child(c)

func _done() -> void:
	var g: Dictionary = App.library.find(Lib.clean_id(Pub.profile().name) + "." + Lib.clean_id(_m.name))
	if not _approved():
		_text("%s is uploaded" % _m.name, Kit.CREAM, true, 32); _text("One thing left: kaoticK9 has to approve you, just this once. Your request has been sent. As soon as it's approved, your game appears for everyone.", Kit.CREAM)
	elif App.library.hidden.has(Lib.clean_id(Pub.profile().name) + "." + Lib.clean_id(_m.name)):
		_text("%s is uploaded, but it was deleted from the list" % _m.name, Kit.CREAM, true, 32); _text("An admin took it off. Ask them to put it back.", Kit.CREAM)
	elif g.get("version", "") == _m.version:
		_text("%s is in the launcher" % _m.name, Kit.CREAM, true, 32); _text("Everyone with the launcher open sees it within a few minutes.", Kit.CREAM)
	else: _text("%s is uploaded" % _m.name, Kit.CREAM, true, 32); _text("GitHub can take a few minutes to show it. It will appear by itself.", Kit.CREAM)
	_big("See it on the home page", func(): App.library.refresh(); get_tree().current_scene.show_page("home"))
	var b := Kit.button("Add another game", func(): _blank(); _step = "drop"; _draw(), false, 17); b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _body.add_child(b)

# ---------------------------------------------------------------- pictures
## Games whose picture you can change: your own, and the launcher's if you're the owner.
func can_paint() -> Array:
	var out: Array = []
	if not Pub.profile().is_empty(): for g in Pub.feed().games: out.append({"id": Lib.clean_id(Pub.profile().name) + "." + g.id, "name": g.name, "mine": true, "kind": g.kind, "art": g.get("art", ""), "icon": g.get("icon", "")})
	if _owner_key != "": for g in Registry.GAMES + App.library.games.filter(func(x): return x.id.begins_with("house.")): out.append(g)
	return out

func paint(id: String) -> void: _tab = "pics"; _step = "drop"; _pic_id = id; _pic = ""; _draw()
func _take_pic(f: String) -> void:
	if Lib._picture(FileAccess.get_file_as_bytes(f)) == null: _why = "That picture can't be used. Try a PNG or JPG."
	else: _pic = f
	_draw()

func _pics() -> void:
	match _step:
		"work": _work(); return
		"code": _sign_in_card(); return
	var list := can_paint(); var on := list.filter(func(g): return g.id == _pic_id)
	if _pic != "" and not on.is_empty():
		_text("New picture for %s" % on[0].name, Kit.CREAM, true, 28)
		var h := Kit.row(28); _body.add_child(h)
		for q in [["Now", null], ["New", _pic]]:
			var v := Kit.col(6); h.add_child(v); v.add_child(Kit.label(q[0], 16, Kit.DIM, false, true)); var t := _thumb(230); v.add_child(t)
			if q[1] == null: App.library.icon(on[0], func(x): if is_instance_valid(t): t.texture = x)
			else: t.texture = ImageTexture.create_from_image(Lib._square(Lib._picture(FileAccess.get_file_as_bytes(_pic))))
		_big("Use this picture", _upload_pic)
		var r := Kit.row(8); _body.add_child(r); r.add_child(Kit.button("Choose another picture", _pick_pic, false, 16)); r.add_child(Kit.button("Cancel", func(): _pic = ""; _pic_id = ""; _why = ""; _draw(), false, 16)); return
	_text("Which game is this picture for?" if _pic != "" else "Pick a game, or drop a picture here. Everyone gets the new one within a few minutes, and nobody has to download the game again.", Kit.CREAM if _pic != "" else Kit.DIM, _pic != "")
	var f := HFlowContainer.new(); f.add_theme_constant_override("h_separation", 18); f.add_theme_constant_override("v_separation", 16); _body.add_child(f)
	for g in list:
		var v := Kit.col(6); v.custom_minimum_size.x = 150; f.add_child(v); var t := _thumb(150); v.add_child(t); App.library.icon(g, func(x): if is_instance_valid(t): t.texture = x)
		var n := Kit.label(g.name, 16, Kit.CREAM, false, true); n.clip_text = true; v.add_child(n)
		v.add_child(Kit.button("Use it here" if _pic != "" else "Change", func(): _pic_id = g.id; _why = ""; if _pic == "": _pick_pic() else: _draw(), _pic != "" or g.id == _pic_id, 16))
	if list.is_empty(): _text("You haven't uploaded a game yet. Once you have, you can change its picture here.")
	if _owner_key == "":
		_text("Own this launcher? Choose your key to change the pictures of Hitlist, King Thief and the other built-in games.", Kit.DIM, false, 15); _key_button()

func _thumb(size: int) -> TextureRect:
	var t := TextureRect.new(); t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; t.custom_minimum_size = Vector2(size, size); t.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; return t
func _pick_pic() -> void: _pick(FileDialog.FILE_MODE_OPEN_FILE, ["*.png,*.jpg,*.jpeg,*.webp;Pictures"], _take_pic)
func _key_button() -> void:
	var b := Kit.button("Choose update_private.pem", func(): _pick(FileDialog.FILE_MODE_OPEN_FILE, ["*.pem;Key"], _use_key), false, 16); b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _body.add_child(b)

func _upload_pic() -> void:
	var g: Dictionary = can_paint().filter(func(x): return x.id == _pic_id)[0]; var e := await _send_pic(g)
	if not is_inside_tree(): return
	_step = "drop"; _tab = "pics"
	if e == "": _pic = ""; _pic_id = ""
	_why = "%s has its new picture. It reaches everyone in a few minutes." % g.name if e == "" else e; _draw()

func _send_pic(g: Dictionary) -> String:
	var gh: Node = App.github; var e := await _sign_in()
	if e != "": return e
	if g.get("mine", false):
		var p := Pub.profile(); _say("Checking your GitHub"); e = await gh.ready_repo(p.repo)
		if e != "": return e
		for at in Lib.feeds_of({"feed": Pub.feed_url(p.repo), "repo": p.repo}): Pub.use_live((await App.library._get_url(at)).get_string_from_utf8())
		_say("Uploading the picture"); var box := {}; Pub.repaint(g.id.get_slice(".", 1), _pic, box)
		if box.get("why", "") != "": return box.why
		e = await gh.release(p.repo, box.tag, "New picture for %s" % box.name, "", box.files.map(func(f): return box.folder.path_join(f)))
		if e == "": Pub.keep(box.feed); await App.library.refresh()
		return e
	_say("Uploading the picture"); await App.library.refresh()
	var id: String = g.id.trim_prefix("house."); var b := Pub.jpg(_pic); var path := "covers/%s-%d.jpg" % [id, int(Time.get_unix_time_from_system())]
	if App.library.catalog.is_empty(): return "Can't read the current list, so it can't be changed yet. Check your connection."
	var t := Pub.new_catalog(App.library.catalog, App.library.makers, _owner_key, {id: "https://raw.githubusercontent.com/%s/download/%s" % [Lib.HOME_REPO, path]})
	if t == "": return "That key doesn't belong to this launcher."
	e = await gh.put_file(path, b, "New picture for %s" % g.name)
	if e == "": e = await gh.put_catalog(t)
	if e == "": App.library.take_catalog(t)
	return e

## Gets GitHub's tool and signs in if needed. "" when ready.
func _sign_in() -> String:
	var gh: Node = App.github; _say("Getting ready"); var e: String = await gh.ready_tool()
	if e != "" or await gh.check_login(): return e
	_code = ""; _step = "code"; _draw()
	if not await gh.sign_in(func(c): _code = c; DisplayServer.clipboard_set(c); _draw()): return "You're not signed in to GitHub yet, so nothing was uploaded."
	return ""

# ---------------------------------------------------------------- your identity
func _maker() -> void:
	if Pub.profile().is_empty(): _text("You'll get a maker ID the first time you upload a game. There's nothing to set up."); return
	var p := Pub.profile()
	_text("%s, uploading to github.com/%s" % [p.name, p.repo], Kit.CREAM, true, 22); _text("Approved. Your games show up for everyone." if _approved() else "Waiting for kaoticK9 to approve you.", Kit.YELLOW, true)
	var r := Kit.row(8); _body.add_child(r)
	var c := Kit.button("Copy my maker card", func(): pass, false, 17); c.pressed.connect(func(): DisplayServer.clipboard_set(Pub.card()); c.text = "Copied"); r.add_child(c)
	r.add_child(Kit.button("Back up my key", func(): OS.shell_open(ProjectSettings.globalize_path(Pub.DIR)), false, 17))
	_text("Copy maker-key.pem somewhere safe and never share it. Without it you can't update your games, and you'd have to be approved again.")

# ---------------------------------------------------------------- owner
## People who uploaded a game and are waiting. Each request is an issue on the launcher's repo.
func _find_asks() -> void:
	var j := JSON.new(); var t: String = (await App.library._get_url("https://api.github.com/repos/%s/issues?state=open&per_page=50" % Lib.HOME_REPO)).get_string_from_utf8()
	_asks = asks_from(j.data if j.parse(t) == OK else null, App.library.makers)
	if is_inside_tree() and _tab == "owner": _draw()

static func asks_from(issues: Variant, makers: Array) -> Array:
	var out := []
	if not issues is Array: return out
	var rx := RegEx.create_from_string("GRUDGE-MAKER:[A-Za-z0-9+/=]+")
	for i in issues:
		if not i is Dictionary or i.has("pull_request"): continue
		var m := rx.search(str(i.get("body", ""))); var c := Pub.read_card(m.get_string()) if m else {}
		# only count it if the person asking owns the repo on the card
		if c.is_empty() or str(i.get("user", {}).get("login", "")).to_lower() != c.repo.get_slice("/", 0).to_lower(): continue
		if makers.any(func(x): return x.key == c.key) or out.any(func(x): return x.card.key == c.key): continue
		out.append({"card": c, "who": i.user.login, "number": int(i.get("number", 0))})
	return out

func _use_key(f: String) -> void:
	if Pub.set_owner_key(f): _owner_key = f; _why = ""
	else: _why = "That key doesn't belong to this launcher."
	_draw()

func _owner() -> void:
	if _step == "work": _work(); return
	if _step == "code": _sign_in_card(); return
	var what := Pub.may("", App.library.makers)
	if what in ["owner", "admin"]:
		_text("Games in the list", Kit.CREAM, true, 21)
		for g in Registry.GAMES + App.library.games: if not App.library.hidden.has(g.id): _row("%s, by %s" % [g.name, g.maker], "Delete", func(): _ask_delete(g))
		var off: Array = App.library.gone + Registry.GAMES.filter(func(g): return App.library.hidden.has(g.id))
		if not off.is_empty(): _text("Deleted from the list", Kit.CREAM, true, 21)
		for g in off: _row("%s, by %s" % [g.name, g.maker], "Put back", func(): set_listed(g, true))
	if _owner_key == "":
		_text("You're an admin. You can delete games from the list and put back ones you deleted." if what == "admin" else "For the launcher's owner. Choose your key file to approve people and manage the list."); _key_button(); return
	_text("Waiting for you", Kit.CREAM, true, 21)
	if _asks.is_empty(): _text("Nobody right now.")
	for a in _asks: _row("%s, github.com/%s" % [a.card.name, a.who], "Approve", func(): _approve(a.card, a.number))
	_text("People", Kit.CREAM, true, 21); _text("Makers can add games to everyone's launcher, so only approve people you know. Admins can also delete any game from the list.", Kit.DIM, false, 15)
	for m in App.library.makers:
		var ad: bool = m.get("admin", false); var b := _row("%s, github.com/%s%s" % [m.name, m.repo, "   (admin)" if ad else ""], "Remove", func(): _seal(App.library.makers.filter(func(x): return x != m), 0))
		b.add_child(Kit.button("Stop being admin" if ad else "Make admin", func(): _seal(App.library.makers.map(func(x): return x.merged({"admin": not ad}, true) if x == m else x), 0), false, 16)); b.move_child(b.get_child(-1), 1)
	_text("Or paste a maker card", Kit.CREAM, true, 21); var f := Kit.field("GRUDGE-MAKER:...", _card_text); _body.add_child(f); f.text_changed.connect(func(x): _card_text = x)
	var c := Kit.button("Approve this card", func(): _approve(Pub.read_card(_card_text), 0), false, 17); c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _body.add_child(c)

func _row(t: String, act: String, go: Callable) -> Control:
	var p := Kit.panel(Kit.box(Kit.INK2, 12, 12)); _body.add_child(p); var r := Kit.row(10); p.add_child(r); r.add_child(Kit.grow(Kit.label(t, 18, Kit.CREAM, false, true))); r.add_child(Kit.button(act, go, act == "Approve", 16)); return r

func _ask_delete(g: Dictionary) -> void:
	get_tree().current_scene.confirm("Delete %s from the list?" % g.name, "It disappears from everyone's home page within a few minutes. Copies people already installed stay on their PCs, and you can put it back later.", "Delete", func(): set_listed(g, false))

## Takes a game off everyone's list, or puts it back.
func set_listed(g: Dictionary, on: bool) -> void:
	if _step in ["work", "code"]: return
	_why = ""; _tab = "owner"; var e := await _send_listed(g, on)
	if not is_inside_tree(): return
	_step = "drop"; _tab = "owner"; _why = ("%s is back in the list." if on else "%s is off the list.") % g.name if e == "" else e; _draw()

func _send_listed(g: Dictionary, on: bool) -> String:
	var gh: Node = App.github; var what := Pub.may(g.id, App.library.makers); var lib: Node = App.library
	if what == "": return "Only the owner, an admin or the game's maker can do that."
	var e := await _sign_in()
	if e != "": return e
	_say("Updating the list"); await lib.refresh()
	if what == "owner":
		if lib.catalog.is_empty(): return "Can't read the current list, so it can't be changed yet. Check your connection."
		var hide: Array = Lib._ids(lib.catalog.get("hide", [])).filter(func(x): return x != g.id); var keep: Array = Lib._ids(lib.catalog.get("keep", [])).filter(func(x): return x != g.id)
		if not on: hide.append(g.id)
		elif lib.hidden.get(g.id, []).any(func(w): return w != "owner"): keep.append(g.id)
		var t := Pub.new_catalog(lib.catalog, lib.makers, _owner_key, {}, {"hide": hide, "keep": keep})
		if t == "": return "That key doesn't belong to this launcher."
		e = await gh.put_catalog(t)
		if e == "": lib.take_catalog(t); await lib.refresh()
		return e
	var p := Pub.profile(); var me := Lib.clean_id(p.name)
	if on and lib.hidden.get(g.id, []).any(func(w): return w != me): return "Someone else deleted this one. Ask them or the owner to put it back."
	e = await gh.ready_repo(p.repo)
	if e != "": return e
	for at in Lib.feeds_of({"feed": Pub.feed_url(p.repo), "repo": p.repo}): Pub.use_live((await lib._get_url(at)).get_string_from_utf8())
	var box := {}; Pub.set_hidden(g.id, not on, box)
	if box.get("why", "") != "": return box.why
	e = await gh.release(p.repo, box.tag, "Game list", "", box.files.map(func(f): return box.folder.path_join(f)))
	if e == "": Pub.keep(box.feed); await lib.refresh()
	return e

func _approve(c: Dictionary, number: int) -> void:
	if c.is_empty(): _why = "That isn't a complete maker card."; _draw(); return
	if App.library.makers.any(func(m): return Lib.clean_id(m.name) == Lib.clean_id(c.name) and m.key != c.key): _why = "Someone else already uses the name %s. Remove them first, or ask for a different name." % c.name; _draw(); return
	_seal(App.library.makers.filter(func(m): return m.key != c.key) + [c], number)

func _seal(list: Array, number: int) -> void:
	if App.library.catalog.is_empty(): _why = "Can't read the current list, so it can't be changed yet. Check your connection."; _draw(); return
	var t := Pub.new_catalog(App.library.catalog, list, _owner_key); var gh: Node = App.github
	if t == "": _why = "That key doesn't belong to this launcher."; _draw(); return
	_tab = "owner"; var e := await _sign_in()
	if e == "": _say("Updating the list"); e = await gh.put_catalog(t)
	if e == "" and number > 0: await gh.run(["issue", "close", str(number), "--repo", Lib.HOME_REPO, "--comment", "Approved. Your games will show up in the launcher."])
	if e == "": App.library.take_catalog(t); _asks = _asks.filter(func(a): return a.number != number)
	_step = "drop"; _tab = "owner"; _why = "Done. It reaches everyone in a few minutes." if e == "" else e; _draw()
