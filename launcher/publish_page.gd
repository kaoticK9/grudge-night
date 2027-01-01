extends VBoxContainer
## Add or update your own games. Also where the launcher's owner approves other makers.
const Kit = preload("res://launcher/skin.gd")
const Pub = preload("res://core/publisher.gd")
const Lib = preload("res://core/library.gd")
var _tab := "game"
var _body := Kit.col(12)
var _m := {"name": "", "line": "", "version": "1.0", "kind": "app", "folder": "", "exe": "", "url": "", "players": "", "cover": "", "notes": ""}
var _exes: Array = []
var _box := {}
var _bar: ProgressBar
var _why := ""
var _card_text := ""
var _owner_key := ""
var _catalog_out := ""

func _ready() -> void:
	add_theme_constant_override("separation", 14)
	add_child(Kit.label("Publish", 36, Kit.CREAM, true))
	var t := Kit.row(8); add_child(t)
	for q in [["game", "My games"], ["maker", "My maker card"], ["owner", "Approve makers"]]: t.add_child(Kit.button(q[1], func(): _tab = q[0]; _why = ""; _draw_tab(), false, 18))
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; add_child(sc)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(_body)
	_draw_tab()

func _text(t: String, c := Kit.DIM, bold := false) -> void: _body.add_child(Kit.wrap(Kit.label(t, 18, c, false, bold), 300))
func _ask(title: String, key: String, hint := "", mx := 0) -> void:
	_body.add_child(Kit.label(title, 18, Kit.CREAM, false, true)); var f := Kit.field(hint, _m[key], mx); _body.add_child(f); f.text_changed.connect(func(x): _m[key] = x.strip_edges())

func _draw_tab() -> void:
	for c in _body.get_children(): _body.remove_child(c); c.queue_free()
	_bar = null
	match _tab:
		"game": _games() if not Pub.profile().is_empty() else _setup()
		"maker": _maker() if not Pub.profile().is_empty() else _setup()
		"owner": _owner()
	if _why != "": _text(_why, Kit.YELLOW, true)

func _setup() -> void:
	_text("Set this up once. Your games get stored in a public GitHub repo of your own, and signed with a key that never leaves this PC.")
	_body.add_child(Kit.label("Your maker name", 18, Kit.CREAM, false, true)); var n := Kit.field("Shown on your games", App.player_name, 24); _body.add_child(n)
	_body.add_child(Kit.label("Your GitHub repo", 18, Kit.CREAM, false, true)); var r := Kit.field("your-name/my-games"); _body.add_child(r)
	_text("Make one at github.com/new: set it to Public and tick Add a README.")
	var b := Kit.button("Create my maker card", func(): pass, true, 22); b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _body.add_child(b)
	b.pressed.connect(func():
		var repo := r.text.strip_edges().trim_prefix("https://github.com/").trim_suffix("/").trim_suffix(".git")
		if Lib.clean_id(n.text) in ["", "house"]: _why = "Pick a maker name with letters or numbers in it."; _draw_tab(); return
		if not Pub.good_repo(repo): _why = "The repo should look like your-name/my-games."; _draw_tab(); return
		b.disabled = true; b.text = "Making your key..."
		await get_tree().process_frame
		var job := WorkerThreadPool.add_task(Pub.create.bind(n.text.strip_edges(), repo))
		while not WorkerThreadPool.is_task_completed(job): await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(job); _why = ""; _tab = "maker"; _draw_tab())

func _maker() -> void:
	var p := Pub.profile(); var ok: bool = App.library.makers.any(func(m): return m.get("key", "") == Pub.key().save_to_string(true))
	_text("%s, publishing from github.com/%s" % [p.name, p.repo], Kit.CREAM, true)
	_text("You're approved. Your games show up for everyone." if ok else "Not approved yet. Send this card to the launcher's owner. It's safe to share.", Kit.YELLOW, true)
	var t := Kit.field("", Pub.card()); t.editable = false; _body.add_child(t)
	var r := Kit.row(8); _body.add_child(r)
	var c := Kit.button("Copy my maker card", func(): pass, true, 20); c.pressed.connect(func(): DisplayServer.clipboard_set(Pub.card()); c.text = "Copied"); r.add_child(c)
	r.add_child(Kit.button("Back up my key", func(): OS.shell_open(ProjectSettings.globalize_path(Pub.DIR)), false, 18))
	_text("Copy maker-key.pem somewhere safe and never share it. Without it you can't update your games, and you'd have to be approved again with a new one.")

func _games() -> void:
	if _box.get("done", false): _upload(); return
	var mine: Array = Pub.feed().games
	if not mine.is_empty():
		_text("Update one of yours:", Kit.CREAM, true); var r := HFlowContainer.new(); r.add_theme_constant_override("h_separation", 8); r.add_theme_constant_override("v_separation", 8); _body.add_child(r)
		for g in mine: r.add_child(Kit.button("%s  %s" % [g.name, g.version], func():
			for k in ["name", "line", "version", "kind", "players"]: _m[k] = str(g.get(k, ""))
			_m.url = g.url if g.kind == "web" else ""; _m.exe = g.get("exe", ""); _m.folder = ""; _exes = []; _draw_tab(), false, 17))
		_text("Or fill this in for a new one.")
	var k := Kit.row(8); _body.add_child(k)
	for q in [["app", "Windows game"], ["web", "Web game"]]: k.add_child(Kit.button(q[1], func(): _m.kind = q[0]; _draw_tab(), _m.kind == q[0], 18))
	_ask("Name", "name", "Backlog Hero", 40); _ask("One line about it", "line", "What do you do in it?", 200)
	if _m.kind == "app":
		_body.add_child(Kit.label("The game's folder", 18, Kit.CREAM, false, true)); var r := Kit.row(10); _body.add_child(r)
		r.add_child(Kit.button("Choose folder", func(): _pick(FileDialog.FILE_MODE_OPEN_DIR, [], func(d): _m.folder = d; _exes = Pub.programs(d); _m.exe = _m.exe if _m.exe in _exes else (_exes[0] if not _exes.is_empty() else ""); _draw_tab()), false, 18)); r.add_child(Kit.label(_m.folder if _m.folder != "" else "The built game, not its source code", 17, Kit.DIM))
		if not _exes.is_empty():
			_body.add_child(Kit.label("Which program starts it?", 18, Kit.CREAM, false, true)); var o := OptionButton.new(); o.add_theme_font_size_override("font_size", 18); _body.add_child(o)
			for e in _exes.slice(0, 20): o.add_item(e)
			o.selected = maxi(0, _exes.find(_m.exe)); o.item_selected.connect(func(i): _m.exe = _exes[i])
	else: _ask("Web address", "url", "https://")
	_ask("Version", "version", "1.0", 24); _ask("What's new in this version?", "notes", "Shown on the news page", 600); _ask("Players (optional)", "players", "1-4", 12)
	var cr := Kit.row(10); _body.add_child(cr); cr.add_child(Kit.button("Choose cover picture", func(): _pick(FileDialog.FILE_MODE_OPEN_FILE, ["*.png,*.jpg,*.jpeg,*.webp;Pictures"], func(f): _m.cover = f; _draw_tab()), false, 18)); cr.add_child(Kit.label(_m.cover.get_file() if _m.cover != "" else "Wide pictures look best, like 1280x720", 17, Kit.DIM))
	var b := Kit.button("Pack it up", _pack, true, 26); b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _body.add_child(b)
	_bar = ProgressBar.new(); _bar.max_value = 1; _bar.step = 0.001; _bar.visible = false; _bar.custom_minimum_size.y = 18; _body.add_child(_bar)

func _pick(mode: int, filters: Array, done: Callable) -> void:
	var d := FileDialog.new(); d.use_native_dialog = true; d.access = FileDialog.ACCESS_FILESYSTEM; d.file_mode = mode; d.filters = PackedStringArray(filters); add_child(d)
	d.dir_selected.connect(done); d.file_selected.connect(done); d.canceled.connect(d.queue_free); d.popup_centered(Vector2i(900, 600))

func _pack() -> void:
	_why = ""
	if Lib.clean_id(_m.name) == "": _why = "Give the game a name."
	elif Pub.feed().games.any(func(g): return g.id == Lib.clean_id(_m.name) and g.version == _m.version): _why = "You've already published version %s. Raise the version number so everyone gets the update." % _m.version
	elif _m.kind == "app" and _m.folder == "": _why = "Choose the game's folder."
	elif _m.kind == "app" and _m.exe == "": _why = "There's no .exe in that folder. Choose the built game, or publish it as a web game."
	elif _m.kind == "web" and not Lib.good_url(_m.url): _why = "The web address needs to start with https://"
	if _why != "": _draw_tab(); return
	_box = {"part": 0.0, "why": "", "done": false}; _bar.visible = true
	Pub.use_live((await App.library._get_url(Pub.feed_url(Pub.profile().repo))).get_string_from_utf8())
	var job := WorkerThreadPool.add_task(Pub.pack.bind(_m.duplicate(), _box))
	while not WorkerThreadPool.is_task_completed(job):
		if _bar and is_instance_valid(_bar): _bar.value = _box.part
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(job); _why = _box.why; _draw_tab()

func _upload() -> void:
	_text("%s is packed. One step left: put it on your GitHub." % _m.name, Kit.CREAM, true)
	_text("1. Press the button. It opens your release page and the folder with your files.\n2. Drag these onto the page: %s\n3. Wait for them to finish uploading, then press Publish release." % ", ".join(_box.files))
	var r := Kit.row(8); _body.add_child(r)
	r.add_child(Kit.button("Open GitHub and my files", func(): OS.shell_open(_box.folder); OS.shell_open(_box.page), true, 22))
	var c := Kit.button("Check it's live", func(): pass, false, 18); r.add_child(c)
	c.pressed.connect(func():
		c.text = "Checking..."; await App.library.refresh()
		var p := Pub.profile(); var g: Dictionary = App.library.find(Lib.clean_id(p.name) + "." + Lib.clean_id(_m.name))
		_why = "It's live. Everyone will see it next time they open the launcher." if g.get("version", "") == _m.version else ("Not there yet. Check the release is published with all the files, and that your maker card is approved.")
		_draw_tab())
	_body.add_child(Kit.button("Publish something else", func(): _box = {}; _why = ""; _m.folder = ""; _m.cover = ""; _exes = []; _draw_tab(), false, 18))

# ---------------------------------------------------------------- owner
func _owner() -> void:
	_text("Only for the launcher's owner. Approving someone lets them add and update their own games for everybody, so only approve people you trust.")
	_text("Approved makers", Kit.CREAM, true)
	if App.library.makers.is_empty(): _text("Nobody yet.")
	for m in App.library.makers:
		var r := Kit.row(10); _body.add_child(r); r.add_child(Kit.grow(Kit.label("%s, from github.com/%s" % [m.name, m.repo], 18)))
		if _owner_key != "": r.add_child(Kit.button("Remove", func(): _seal(App.library.makers.filter(func(x): return x != m)), false, 16))
	var kr := Kit.row(10); _body.add_child(kr); kr.add_child(Kit.button("Choose update_private.pem", func(): _pick(FileDialog.FILE_MODE_OPEN_FILE, ["*.pem;Key"], func(f): _owner_key = f; _draw_tab()), false, 18)); kr.add_child(Kit.label("Key chosen" if _owner_key != "" else "The key file only you have", 17, Kit.DIM))
	if _owner_key == "": return
	_body.add_child(Kit.label("Paste their maker card", 18, Kit.CREAM, false, true)); var f := Kit.field("GRUDGE-MAKER:...", _card_text); _body.add_child(f); f.text_changed.connect(func(x): _card_text = x)
	var b := Kit.button("Approve this maker", func():
		var c := Pub.read_card(_card_text)
		if c.is_empty(): _why = "That isn't a complete maker card."; _draw_tab(); return
		if App.library.makers.any(func(m): return Lib.clean_id(m.name) == Lib.clean_id(c.name) and m.key != c.key): _why = "Someone else already uses the name %s. Remove them first, or ask for a different name." % c.name; _draw_tab(); return
		_seal(App.library.makers.filter(func(m): return m.key != c.key) + [c]), true, 20); b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _body.add_child(b)
	if _catalog_out != "":
		_text("Ready. Press the button, then drag catalog.json onto the page and press Commit changes.", Kit.CREAM, true)
		_body.add_child(Kit.button("Open GitHub and the file", func(): OS.shell_open(_catalog_out.get_base_dir()); OS.shell_open("https://github.com/%s/upload/download" % Lib.HOME_REPO), true, 20))

func _seal(list: Array) -> void:
	if App.library.catalog.is_empty(): _why = "Can't change the list while the current one can't be read. Check your connection and try again."; _draw_tab(); return
	var t := Pub.new_catalog(App.library.catalog, list, _owner_key)
	if t == "": _why = "That key doesn't belong to this launcher."; _draw_tab(); return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Pub.DIR + "owner")); Lib._write(Pub.DIR + "owner/catalog.json", t)
	_catalog_out = ProjectSettings.globalize_path(Pub.DIR + "owner/catalog.json"); _why = ""; _draw_tab()
