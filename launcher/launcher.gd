extends Control
## The launcher: pages on the left, the game library in the middle, your party on the right.
const Kit = preload("res://ui/kit.gd")
const Registry = preload("res://games/registry.gd")
const Code = preload("res://core/invite_code.gd")
const PartyPanel = preload("res://launcher/party_panel.gd")
const PublishPage = preload("res://launcher/publish_page.gd")
const LockerPage = preload("res://launcher/locker_page.gd")
const HEROES := ["f0442e", "3d8bff", "27c281", "8c4bb0", "f58a1f", "17a398"]

var party: Control
var _main := MarginContainer.new()
var _nav := {}
var _page := ""
var _open_id := ""
var _update: VBoxContainer
var _banner: PanelContainer
var _start: Button
var _bar: ProgressBar
var _bar_lbl: Label
var _solo := false
var _note := ""

func _ready() -> void:
	var bg := ColorRect.new(); bg.color = Kit.INK; add_child(bg); Kit.fill(bg)
	var rays := _Corners.new(); add_child(rays); Kit.fill(rays); rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Net.start_steam()
	if App.player_name == "" and Net.steam_ready(): App.player_name = Net.steam.getPersonaName().left(16); App.apply()
	var all := Kit.row(0); add_child(all); Kit.fill(all)
	all.add_child(_sidebar())
	for s in ["left", "right"]: _main.add_theme_constant_override("margin_" + s, 32)
	_main.add_theme_constant_override("margin_top", 32); _main.add_theme_constant_override("margin_bottom", 28)
	all.add_child(Kit.grow(_main))
	party = PartyPanel.new(); party.launcher = self; all.add_child(party)
	Net.party_opened.connect(func(): _note = ""; _reshow())
	Net.party_closed.connect(func(why): _solo = false; _note = why; _reshow())
	Net.roster_changed.connect(_reshow)
	Net.back_to_lobby.connect(_after_match)
	Net.open_together.connect(_offer)
	App.library.changed.connect(_reshow)
	Boot.changed.connect(_update_note)
	show_page("games")
	Boot.confirm()
	_dev()

func _after_match() -> void:
	if _solo: _solo = false; Net.leave.call_deferred("")
	else: _reshow()

class _Corners extends Control:
	func _draw() -> void:
		var s := size; var r := s.y * 0.42; var at := [Vector2.ZERO, Vector2(s.x, 0), Vector2(0, s.y), s]
		for i in 4: draw_circle(at[i], r * [1.0, 0.55, 0.5, 0.8][i], Color(Kit.SEATS[i], 0.13))
	func _notification(w: int) -> void:
		if w == NOTIFICATION_RESIZED: queue_redraw()

func _sidebar() -> Control:
	var p := Kit.panel(Kit.box(Color(0.06, 0.05, 0.085, 0.75), 0, 22)); p.custom_minimum_size.x = 236
	var v := Kit.col(8); p.add_child(v)
	var t := Kit.label("Grudge\nNight", 38, Kit.CREAM, true); t.add_theme_constant_override("line_spacing", -14); v.add_child(t); v.add_child(gap(14))
	for q in [["games", "Games"], ["locker", "Locker"], ["publish", "Publish"], ["settings", "Settings"]]:
		var b := Kit.button(q[1], show_page.bind(q[0]), false, 21); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; v.add_child(b); _nav[q[0]] = b
	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(sp)
	_update = Kit.col(8); v.add_child(_update); _update_note()
	var quit := Kit.button("Quit", func(): get_tree().quit()); quit.alignment = HORIZONTAL_ALIGNMENT_LEFT; v.add_child(quit)
	return p

static func gap(px: int) -> Control: var c := Control.new(); c.custom_minimum_size.y = px; return c

func _update_note() -> void:
	if _update == null: return
	for c in _update.get_children(): c.queue_free()
	match Boot.state:
		Boot.READY:
			if Boot.notes != "": _update.add_child(Kit.wrap(Kit.label("New: " + Boot.notes, 15, Kit.CREAM), 180))
			_update.add_child(Kit.button("Restart to update", Boot.restart, true, 16))
		Boot.DOWNLOADING: _update.add_child(Kit.wrap(Kit.label("Version %d. Getting an update..." % Boot.build, 15, Kit.DIM), 180))
		Boot.NEEDS_FULL: _update.add_child(Kit.wrap(Kit.label("There's a big new version. Download the zip again from GitHub.", 15, Kit.YELLOW), 180))
		_: _update.add_child(Kit.label("Version %d" % Boot.build, 15, Kit.DIM))

# ---------------------------------------------------------------- pages
func show_page(name: String) -> void:
	_page = name; _open_id = ""; _reshow()

func _reshow() -> void:
	if not is_inside_tree(): return
	if _page == "game" and Net.mode != Net.Mode.OFF and not Net.is_host and not find(Net.pick).is_empty() and find(Net.pick).get("kind") == "built": _open_id = Net.pick # guests look at what the host picked
	for k in _nav:
		var on: bool = k == _page or k == "games" and _page == "game"
		_nav[k].add_theme_stylebox_override("normal", Kit.box(Color("4a3a6b") if on else Color.TRANSPARENT, 8, 12)); _nav[k].get_theme_stylebox("normal").content_margin_left = 18
	if party.is_node_ready(): party.refresh()
	# pages with typing in them look after themselves
	if _page in ["publish", "settings", "locker"] and _main.get_child_count() > 0 and _main.get_child(0).get_meta("page", "") == _page: return
	for c in _main.get_children(): _main.remove_child(c); c.queue_free()
	_start = null; _bar = null; _bar_lbl = null
	var c: Control
	match _page:
		"games": c = _games()
		"game": c = _game(find(_open_id))
		"publish": c = PublishPage.new()
		"locker": c = LockerPage.new()
		"settings": c = _settings()
	c.set_meta("page", _page); _main.add_child(c)

func find(id: String) -> Dictionary:
	var g := Registry.find(id)
	return g if not g.is_empty() else App.library.find(id)

func _all() -> Array: return Registry.GAMES.filter(func(g): return g.script != "") + App.library.games + Registry.GAMES.filter(func(g): return g.script == "")

func open_game(id: String) -> void:
	if find(id).is_empty(): return
	if Net.is_host and Net.mode != Net.Mode.OFF and find(id).get("kind") == "built" and Net.pick != id: Net.pick = id; Net.choose(id)
	_page = "game"; _open_id = id; _reshow()

func _cover(g: Dictionary, size: int) -> Control:
	var h := absi(hash(g.id))
	var p := Kit.panel(Kit.box(Color(HEROES[h % HEROES.size()]).darkened(0.25), 0, 0)); p.clip_contents = true; p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := Kit.wrap(Kit.label(g.name, size, Color(1, 1, 1, 0.92), true)); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; p.add_child(t)
	if g.get("art", "") != "":
		App.library.art(g, func(tex):
			if not is_instance_valid(p): return
			var r := TextureRect.new(); r.texture = tex; r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; r.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(r); t.visible = false)
	return p

func _games() -> Control:
	var v := Kit.col(18)
	var top := Kit.row(); v.add_child(top)
	top.add_child(Kit.grow(Kit.label("Games", 44, Kit.CREAM, true)))
	top.add_child(Kit.button("Check for new games", func(): App.library.refresh(), false, 17))
	if App.library.offline: v.add_child(Kit.label("Can't reach the game list right now. Showing what was here last time.", 17, Kit.YELLOW, false, true))
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; v.add_child(sc)
	var g := GridContainer.new(); g.columns = 3; g.add_theme_constant_override("h_separation", 18); g.add_theme_constant_override("v_separation", 18); sc.add_child(Kit.grow(g))
	for x in _all(): g.add_child(_tile(x))
	return v

func _tile(g: Dictionary) -> Control:
	var soon: bool = g.get("kind", "") == ""
	var b := Button.new(); b.custom_minimum_size = Vector2(0, 268); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.clip_contents = true; b.disabled = soon
	for st in ["normal", "hover", "pressed", "focus", "disabled"]: b.add_theme_stylebox_override(st, Kit.box(Kit.INK2 if st != "hover" else Color("3a2f52"), 12, 0, Kit.YELLOW if st in ["hover", "focus"] else Color.TRANSPARENT, 3 if st in ["hover", "focus"] else 0))
	b.pressed.connect(func(): Sfx.play("click"); open_game(g.id)); b.mouse_entered.connect(func(): if not soon: Sfx.play("hover"))
	var v := Kit.col(0); b.add_child(v); Kit.fill(v, 4); v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c := _cover(g, 26); c.custom_minimum_size.y = 150; c.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(c)
	var m := MarginContainer.new(); m.mouse_filter = Control.MOUSE_FILTER_IGNORE; for s in ["left", "right"]: m.add_theme_constant_override("margin_" + s, 14)
	m.add_theme_constant_override("margin_top", 10); m.add_theme_constant_override("margin_bottom", 10); v.add_child(m)
	var w := Kit.col(2); w.mouse_filter = Control.MOUSE_FILTER_IGNORE; m.add_child(w)
	var n := Kit.label(g.name, 21, Kit.CREAM, true); n.clip_text = true; w.add_child(n)
	var r := Kit.row(); r.mouse_filter = Control.MOUSE_FILTER_IGNORE; w.add_child(r)
	var by := Kit.label("by %s" % g.maker if not soon else "Coming later", 16, Kit.DIM); by.clip_text = true; r.add_child(Kit.grow(by))
	if g.get("outside", false):
		var st: String = {"install": "Not installed", "update": "Update ready", "busy": "Installing", "running": "Playing", "unavailable": "Unavailable", "play": "Web" if g.kind == "web" else "Installed"}[App.library.state(g)]
		r.add_child(Kit.label(st, 16, Kit.YELLOW if st in ["Update ready", "Installing", "Playing"] else Kit.DIM, false, true))
	if soon: b.modulate.a = 0.55
	return b

# ---------------------------------------------------------------- one game
func _game(g: Dictionary) -> Control:
	var v := Kit.col(16)
	if g.is_empty(): v.add_child(Kit.label("That game isn't in the list any more.", 22)); return v
	var back := Kit.button("Back to games", show_page.bind("games"), false, 17); back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; v.add_child(back)
	var c := _cover(g, 64); c.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(c)
	var h := Kit.row(24); v.add_child(h)
	var l := Kit.col(4); h.add_child(Kit.grow(l))
	l.add_child(Kit.label(g.name, 46, Kit.YELLOW, true))
	l.add_child(Kit.wrap(Kit.label(g.line, 20), 200))
	var bits := ["by %s" % g.maker]
	if g.get("players", "") != "": bits.append("%s players" % g.players)
	if g.get("outside", false):
		if g.version != "": bits.append("version %s" % g.version)
		if g.size > 0: bits.append("%d MB download" % (g.size / 1048576))
	l.add_child(Kit.label("     ".join(bits), 17, Kit.DIM, false, true))
	var r := Kit.col(10); r.custom_minimum_size.x = 330; r.alignment = BoxContainer.ALIGNMENT_END; h.add_child(r)
	if g.kind == "built": _built_buttons(g, r, l)
	else: _outside_buttons(g, r, l)
	return v

func _built_buttons(g: Dictionary, r: VBoxContainer, l: VBoxContainer) -> void:
	var opts := {"length": App.minutes * 60.0, "mods": App.mods, "map": App.map}
	if Net.mode != Net.Mode.OFF and not Net.is_host:
		r.add_child(Kit.wrap(Kit.label("%s picks the game and starts it." % Net.seat_info(0).get("name", "The host"), 19, Kit.YELLOW, false, true), 300)); return
	_cycle(r, "%s min rounds", "minutes", [1.5, 2.5, 4.0], {})
	if g.id == "hitlist":
		_cycle(r, "%s", "mods", ["vote", "random", "off"], {"vote": "Modifiers: everyone votes", "random": "Modifiers: surprise us", "off": "Modifiers: off"})
		_cycle(r, "%s", "map", ["mix", "plaza", "museum", "fair"], {"mix": "Map: a new one each round", "plaza": "Map: the market", "museum": "Map: the museum", "fair": "Map: the fairground"})
	if Net.mode == Net.Mode.OFF:
		_start = Kit.button("Play with bots", func(): _solo = true; Net.play_solo(); Net.add_bots_to(4); _go(g.id), true, 28); r.add_child(_start)
		r.add_child(Kit.wrap(Kit.label("To play with friends, host a party first.", 16, Kit.DIM), 300))
	else:
		_start = Kit.button("Start %s" % g.name, func(): _go(g.id), true, 28); _start.disabled = Net.roster.size() < 2; r.add_child(_start)
		if _start.disabled: r.add_child(Kit.label("Needs 2 or more. You can add bots.", 16, Kit.DIM))

func _go(id: String) -> void: Net.start_game(id, {"length": App.minutes * 60.0, "mods": App.mods, "map": App.map})

func _cycle(r: VBoxContainer, text: String, key: String, values: Array, words: Dictionary) -> void:
	var say := func(): var x: Variant = App.get(key); return text % (words.get(x, String.num(x, 1) if x is float else x))
	var b := Kit.button(say.call(), func(): pass, false, 18); r.add_child(b)
	b.pressed.connect(func(): App.set(key, values[(values.find(App.get(key)) + 1) % values.size()]); App.save(); b.text = say.call())

func _outside_buttons(g: Dictionary, r: VBoxContainer, l: VBoxContainer) -> void:
	var lib: Node = App.library; var st: String = lib.state(g); var together: bool = Net.is_host and Net.mode != Net.Mode.OFF and not _solo
	if lib.errors.has(g.id): l.add_child(Kit.wrap(Kit.label(lib.errors[g.id], 18, Kit.YELLOW, false, true), 200))
	match st:
		"busy":
			_bar_lbl = Kit.label("", 18, Kit.CREAM, false, true); r.add_child(_bar_lbl)
			_bar = ProgressBar.new(); _bar.max_value = 1; _bar.step = 0.001; _bar.show_percentage = false; _bar.custom_minimum_size = Vector2(300, 16); _bar.add_theme_stylebox_override("background", Kit.box(Color("463a5c"), 6, 0)); _bar.add_theme_stylebox_override("fill", Kit.box(Kit.YELLOW, 6, 0)); r.add_child(_bar)
		"running": r.add_child(Kit.label("Playing now", 24, Kit.YELLOW, true))
		"unavailable": r.add_child(Kit.wrap(Kit.label("Can't reach this game's download right now.", 18, Kit.DIM), 300))
		"install", "update":
			_start = Kit.button("Install" if st == "install" else "Update", func(): _install(g, st == "update"), true, 28); r.add_child(_start)
			if st == "update": r.add_child(Kit.button("Play the old version", func(): _open(g, together), false, 18))
		"play":
			_start = Kit.button("Open in browser" if g.kind == "web" else "Play", func(): _open(g, together), true, 28); r.add_child(_start)
	if together and st in ["play", "update"]: r.add_child(Kit.wrap(Kit.label("Your party will be asked to open it too.", 16, Kit.DIM), 300))
	if g.kind != "web" and st in ["play", "update"]: r.add_child(Kit.button("Uninstall", func(): confirm("Uninstall %s?" % g.name, "This also deletes any saves the game keeps in its own folder.", "Uninstall", func(): lib.uninstall(g.id)), false, 16))

func _install(g: Dictionary, again: bool) -> void:
	if again: App.library.install(g); return
	confirm("Install %s?" % g.name, "It's a separate program made by %s, and it can do anything other programs on your PC can. Only install games from people you trust." % g.maker, "Install", func(): App.library.install(g))

func _open(g: Dictionary, together: bool, room := "") -> void:
	if together: room = Net.open_outside(g.id)
	if g.kind == "web": confirm("Open %s?" % g.name, "This opens %s in your browser." % g.url.left(90), "Open", func(): App.library.play(g, room)); return
	var why: String = App.library.play(g, room)
	if why != "": App.library.errors[g.id] = why; _reshow()

## The host opened an outside game. Offer it; never start it by ourselves.
func _offer(id: String, room: String) -> void:
	var g := find(id)
	if _banner: _banner.queue_free()
	_banner = Kit.panel(Kit.box(Kit.CREAM, 12, 18)); add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 30); _banner.grow_horizontal = Control.GROW_DIRECTION_BOTH; _banner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var r := Kit.row(18); _banner.add_child(r); Sfx.play("contract")
	var host: String = Net.seat_info(0).get("name", "The host")
	r.add_child(Kit.label("%s opened %s" % [host, g.name] if not g.is_empty() else "%s opened a game you don't have in your list yet" % host, 21, Kit.INK, false, true))
	var shut := func(): if _banner: _banner.queue_free(); _banner = null
	if not g.is_empty():
		if App.library.state(g) in ["play", "update"]: r.add_child(Kit.button("Join in", func(): shut.call(); _open(g, false, room), true, 19))
		else: r.add_child(Kit.button("See the game", func(): shut.call(); open_game(id), true, 19))
	r.add_child(Kit.button("Not now", shut, false, 17))

func _process(_dt: float) -> void:
	if _bar and App.library.busy.has(_open_id):
		var b: Dictionary = App.library.busy[_open_id]; _bar.value = b.part; _bar_lbl.text = "%s, %d%%" % [b.what, b.part * 100]

# ---------------------------------------------------------------- bits
func confirm(title: String, text: String, yes: String, go: Callable) -> void:
	var shade := ColorRect.new(); shade.color = Color(Kit.INK, 0.8); add_child(shade); Kit.fill(shade)
	var c := CenterContainer.new(); shade.add_child(c); Kit.fill(c)
	var p := Kit.panel(Kit.box(Kit.INK2, 14, 32)); c.add_child(p)
	var v := Kit.col(16); v.custom_minimum_size.x = 540; p.add_child(v)
	v.add_child(Kit.wrap(Kit.label(title, 32, Kit.CREAM, true), 540)); v.add_child(Kit.wrap(Kit.label(text, 19, Kit.DIM), 540))
	var r := Kit.row(); v.add_child(r)
	r.add_child(Kit.button(yes, func(): shade.queue_free(); go.call(), true)); r.add_child(Kit.button("Cancel", shade.queue_free))

func _settings() -> Control:
	var v := Kit.col(14); v.custom_minimum_size.x = 520; v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(Kit.label("Settings", 44, Kit.CREAM, true))
	v.add_child(Kit.label("Your name", 19, Kit.CREAM, false, true))
	var nm := Kit.field("What should friends see?", App.player_name, 16); v.add_child(nm); nm.text_changed.connect(func(x): App.player_name = x.strip_edges(); App.save())
	for s in [["Volume", 0.0, 1.0, App.volume, func(x): App.volume = x; App.save()], ["Mouse speed", 0.2, 3.0, App.look_speed, func(x): App.look_speed = x; App.save()]]:
		v.add_child(Kit.label(s[0], 19, Kit.CREAM, false, true))
		var h := HSlider.new(); h.min_value = s[1]; h.max_value = s[2]; h.step = 0.05; h.value = s[3]; h.value_changed.connect(s[4]); v.add_child(h)
	var full := Kit.button("Full screen: on" if App.fullscreen else "Full screen: off", func(): pass)
	full.pressed.connect(func(): App.fullscreen = not App.fullscreen; App.save(); full.text = "Full screen: on" if App.fullscreen else "Full screen: off"); v.add_child(full)
	v.add_child(Kit.button("Open the folder games are installed in", func(): OS.shell_open(App.library.root())))
	return v

# ---------------------------------------------------------------- developer switches
func _dev() -> void:
	var a: Dictionary = App.args
	if a.has("page"): show_page(a.page)
	if a.has("open"): await get_tree().create_timer(1.5).timeout; open_game(a.open)
	if a.has("update-test"): # prints what the updater does, and presses its button
		print("MENU build ", Boot.build)
		for i in 60:
			await get_tree().create_timer(0.1).timeout
			if Boot.state == Boot.READY: print("READY ", Boot.notes); Boot.restart(); return
			if Boot.state == Boot.IDLE and i > 10: break
		print("DONE build ", Boot.build, " ", Boot.problem); get_tree().quit()
	if a.has("fake-steam"): # screenshots of the Steam lobby without Steam
		Net.use_steam(load("res://tests/fake_steam.gd").new(100)); Net.host_steam()
		await get_tree().create_timer(0.3).timeout
		Net.add_bots_to(3)
	if a.has("solo"): Net.play_solo(); Net.add_bots_to(4)
	if a.has("lan-host"): Net.host_lan()
	if a.has("lan-join"): Net.join_lan(a["lan-join"])
	if a.has("start"):
		while Net.roster.size() < int(a.start): await get_tree().create_timer(0.2).timeout
		await get_tree().create_timer(0.5).timeout
		Net.start_game(a.get("game", "hitlist"), {"map": a.get("map", "mix"), "length": float(a.get("length", "30")), "mods": a.get("mods", "vote"), "force": Array(a.force.split(",")) if a.has("force") else []})
