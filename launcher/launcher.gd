extends Control
## KFLauncher. A home page of game icons; click one, launch it. Your party and chat stay on the right.
const Kit = preload("res://launcher/skin.gd")
const Brand = preload("res://core/brand.gd")
const Registry = preload("res://games/registry.gd")
const PartyPanel = preload("res://launcher/party_panel.gd")
const Pub = preload("res://core/publisher.gd")
const Lib = preload("res://core/library.gd")
const PublishPage = preload("res://launcher/publish_page.gd")
const LockerPage = preload("res://launcher/locker_page.gd")
const HUES := ["3b6fd8", "c2543a", "2c8f6b", "7a55c7", "b8812b", "24889c", "b34a7c"]
const ICON := 148

var party: Control
var _main := MarginContainer.new()
var _nav := {}
var _page := ""
var _open_id := ""
var _update: VBoxContainer
var _banner: PanelContainer
var _prompt: Control
var _prompt_state := ""
var _start: Button
var _bar: ProgressBar
var _bar_lbl: Label
var _solo := false
var _note := ""
var _find := ""
var _shelf: VBoxContainer
var _friends: HBoxContainer

func _ready() -> void:
	DisplayServer.window_set_title(Brand.NAME)
	var bg := ColorRect.new(); bg.color = Kit.INK; add_child(bg); Kit.fill(bg)
	Net.start_steam()
	if App.player_name == "" and Net.steam_ready(): App.player_name = Net.steam.getPersonaName().left(16); App.apply()
	var all := Kit.row(0); add_child(all); Kit.fill(all)
	all.add_child(_sidebar())
	_main.add_theme_constant_override("margin_left", 36); _main.add_theme_constant_override("margin_right", 28); _main.add_theme_constant_override("margin_top", 30); _main.add_theme_constant_override("margin_bottom", 0)
	all.add_child(Kit.grow(_main))
	party = PartyPanel.new(); party.launcher = self; all.add_child(party)
	Net.party_opened.connect(func(): _note = ""; _changed())
	Net.party_closed.connect(func(why): _solo = false; _note = why; _changed())
	Net.roster_changed.connect(_changed)
	Net.back_to_lobby.connect(_after_match)
	Net.open_together.connect(_offer)
	App.library.changed.connect(_changed)
	App.library.closed.connect(func(_id): Net.back())
	App.friends.changed.connect(_draw_friends)
	Boot.changed.connect(_update_note)
	get_window().files_dropped.connect(_dropped)
	show_page("home")
	Boot.confirm()
	_dev()

## Drop a game anywhere on the launcher to add it.
func _dropped(files: PackedStringArray) -> void:
	if Net.in_game or files.is_empty(): return
	close_prompt()
	if _page != "publish": show_page("publish")
	_main.get_child(0).drop(files)

func _after_match() -> void:
	if _solo: _solo = false; Net.leave.call_deferred("")
	else: _changed()

func _sidebar() -> Control:
	var p := Kit.panel(Kit.box(Color("0b1018"), 0, 20)); p.custom_minimum_size.x = 208
	var v := Kit.col(6); p.add_child(v)
	var r := Kit.row(10); v.add_child(r)
	var m := Kit.panel(Kit.box(Kit.YELLOW, 10, 0)); m.custom_minimum_size = Vector2(46, 46); r.add_child(m)
	var ml := Kit.label(Brand.SHORT, 23, Color("0b1018"), true); ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; ml.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; m.add_child(ml)
	var n := Kit.label("Launcher", 23, Kit.CREAM, true); n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; r.add_child(n); v.add_child(gap(16))
	for q in [["home", "Home"], ["steam", "Steam games"], ["news", "News"], ["publish", "Add a game"], ["settings", "Settings"]]:
		var b := Kit.button(q[1], show_page.bind(q[0]), false, 19); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; v.add_child(b); _nav[q[0]] = b
	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(sp)
	_update = Kit.col(8); v.add_child(_update); _update_note()
	var quit := Kit.button("Quit", func(): get_tree().quit(), false, 17); quit.alignment = HORIZONTAL_ALIGNMENT_LEFT; v.add_child(quit)
	return p

static func gap(px: int) -> Control: var c := Control.new(); c.custom_minimum_size.y = px; return c

func _update_note() -> void:
	if _update == null: return
	for c in _update.get_children(): c.queue_free()
	match Boot.state:
		Boot.READY:
			if Boot.notes != "": _update.add_child(Kit.wrap(Kit.label("New: " + Boot.notes, 14, Kit.CREAM), 160))
			_update.add_child(Kit.button("Restart to update", Boot.restart, true, 15))
		Boot.DOWNLOADING: _update.add_child(Kit.wrap(Kit.label("Version %d. Getting an update..." % Boot.build, 14, Kit.DIM), 160))
		Boot.NEEDS_FULL: _update.add_child(Kit.wrap(Kit.label("There's a big new version. Download the zip again from GitHub.", 14, Kit.GOLD), 160))
		_: _update.add_child(Kit.label("Version %d" % Boot.build, 14, Kit.DIM))

# ---------------------------------------------------------------- pages
func show_page(name: String) -> void:
	_page = name; _find = ""
	for k in _nav:
		_nav[k].add_theme_stylebox_override("normal", Kit.box(Color("24406e") if k == name else Color.TRANSPARENT, 8, 11)); _nav[k].get_theme_stylebox("normal").content_margin_left = 16
	for c in _main.get_children(): _main.remove_child(c); c.queue_free()
	_shelf = null; _friends = null
	match name:
		"home": _main.add_child(_home())
		"steam": _main.add_child(_steam_page())
		"news": _main.add_child(_news_page())
		"publish": _main.add_child(PublishPage.new())
		"locker": _main.add_child(LockerPage.new())
		"settings": _main.add_child(_settings())

## Something changed: refresh only what shows it, so typing and scrolling aren't interrupted.
func _changed() -> void:
	if not is_inside_tree(): return
	if party.is_node_ready(): party.refresh()
	if _shelf and is_instance_valid(_shelf): _fill_shelf()
	elif _page == "news": show_page("news")
	if _prompt: _prompt_refresh()

func find(id: String) -> Dictionary:
	var g := Registry.find(id)
	return g if not g.is_empty() else App.library.find(id)
func _ours() -> Array: return (Registry.GAMES + App.library.games).filter(func(g): return not App.library.hidden.has(g.id))

func _scroll(inside: Control) -> ScrollContainer:
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; sc.add_child(Kit.grow(inside)); return sc

func _search(hint: String) -> LineEdit:
	var f := Kit.field(hint); f.add_theme_font_size_override("font_size", 18); f.custom_minimum_size.x = 280; f.text_changed.connect(func(x): _find = x.strip_edges().to_lower(); _fill_shelf()); return f

func _home() -> Control:
	var v := Kit.col(16)
	var top := Kit.row(); v.add_child(top)
	top.add_child(Kit.grow(Kit.label("Hey, %s" % App.player_name if App.player_name != "" else "Welcome", 36, Kit.CREAM, true))); top.add_child(_search("Search your games"))
	_shelf = Kit.col(12); var in_scroll := Kit.col(20); _friends = Kit.row(8); in_scroll.add_child(_friends); in_scroll.add_child(_shelf); in_scroll.add_child(gap(20))
	v.add_child(_scroll(in_scroll)); _draw_friends(); _fill_shelf()
	return v

func _steam_page() -> Control:
	var v := Kit.col(16); var top := Kit.row(); v.add_child(top)
	top.add_child(Kit.grow(Kit.label("Steam games", 36, Kit.CREAM, true))); top.add_child(_search("Search Steam games"))
	_shelf = Kit.col(12); v.add_child(_scroll(_shelf)); _fill_shelf(); return v

func _fill_shelf() -> void:
	if _shelf == null or not is_instance_valid(_shelf): return
	for c in _shelf.get_children(): _shelf.remove_child(c); c.queue_free()
	var hit := func(g): return _find == "" or _find in g.name.to_lower()
	var steam: Array = App.library.steam_games.filter(hit)
	if _page == "steam":
		if steam.is_empty(): _shelf.add_child(Kit.label("Nothing matches that." if _find != "" else "No installed Steam games found on this PC.", 19, Kit.DIM))
		_icons(steam); return
	if App.library.offline: _shelf.add_child(Kit.label("Can't reach the game list right now, so this is what was here last time.", 16, Kit.GOLD, false, true))
	if _find == "":
		var back: Array = App.recent.map(find).filter(func(g): return not g.is_empty()).slice(0, 5)
		if not back.is_empty(): _heading("Jump back in"); _icons(back)
	var ours := _ours().filter(hit)
	if not ours.is_empty(): _heading("Our games"); _icons(ours, _find == "")
	if not steam.is_empty(): _heading("On Steam", func(): show_page("steam")); _icons(steam.slice(0, 10 if _find == "" else 30))
	if ours.is_empty() and steam.is_empty(): _shelf.add_child(Kit.label("Nothing matches that.", 19, Kit.DIM))

func _heading(t: String, more := Callable()) -> void:
	var r := Kit.row(); _shelf.add_child(r); r.add_child(Kit.grow(Kit.label(t, 23, Kit.CREAM, true)))
	if more.is_valid(): r.add_child(Kit.button("See all", more, false, 15))

func _icons(list: Array, add := false) -> void:
	var f := HFlowContainer.new(); f.add_theme_constant_override("h_separation", 18); f.add_theme_constant_override("v_separation", 16); _shelf.add_child(f)
	for g in list: f.add_child(_tile(g))
	if add: f.add_child(_add_tile())

func _add_tile() -> Control:
	var b := Button.new(); b.custom_minimum_size = Vector2(ICON + 12, ICON + 66); b.pressed.connect(show_page.bind("publish")); b.mouse_entered.connect(func(): Sfx.play("hover"))
	for st in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(st, Kit.box(Kit.INK2 if st != "normal" else Color.TRANSPARENT, 16, 0))
	var v := Kit.col(3); b.add_child(v); Kit.fill(v, 6); v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := Kit.panel(Kit.box(Color(Kit.INK2, 0.6), ICON / 7, 8, Kit.RAISE, 3)); p.custom_minimum_size = Vector2(ICON, ICON); p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; p.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(p)
	var t := Kit.label("+", 64, Kit.DIM, true); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; p.add_child(t)
	v.add_child(Kit.label("Add your game", 16, Kit.CREAM, false, true)); v.add_child(Kit.label("Drop it anywhere", 14, Kit.DIM)); return b

func _tile(g: Dictionary) -> Control:
	var b := Button.new(); b.custom_minimum_size = Vector2(ICON + 12, ICON + 66)
	for st in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(st, Kit.box(Kit.INK2 if st in ["hover", "pressed"] else Color.TRANSPARENT, 16, 0, Kit.YELLOW, 2 if st == "focus" else 0))
	b.pressed.connect(func(): Sfx.play("click"); open_game(g.id)); b.mouse_entered.connect(func(): Sfx.play("hover"))
	var v := Kit.col(3); b.add_child(v); Kit.fill(v, 6); v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_icon(g, ICON))
	var n := Kit.label(g.name, 16, Kit.CREAM, false, true); n.clip_text = true; n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; v.add_child(n)
	var st := _state_words(g); var s := Kit.label(st[0], 14, st[1]); s.clip_text = true; s.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; v.add_child(s)
	return b

func _state_words(g: Dictionary) -> Array:
	match App.library.state(g):
		"busy": return ["Installing", Kit.YELLOW]
		"running": return ["Playing", Color("3fd488")]
		"install": return ["Not installed", Kit.DIM]
		"update": return ["Update ready", Kit.GOLD]
		"unavailable": return ["Unavailable", Kit.DIM]
	if g.kind == "steam": return ["%d hours" % (g.minutes / 60) if g.minutes >= 120 else ("%d minutes" % g.minutes if g.minutes > 0 else "Not played yet"), Kit.DIM]
	return ["by %s" % g.maker, Kit.DIM]

func _icon(g: Dictionary, size: int) -> Control:
	var p := Kit.panel(Kit.box(Color(HUES[absi(hash(g.id)) % HUES.size()]), size / 7, 8)); p.custom_minimum_size = Vector2(size, size); p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := Kit.wrap(Kit.label(g.name.left(36), 21 if g.name.length() < 16 else 16, Color.WHITE, true)); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; p.add_child(t)
	App.library.icon(g, func(tex):
		if not is_instance_valid(p): return
		p.add_theme_stylebox_override("panel", StyleBoxEmpty.new()); t.visible = false
		var r := TextureRect.new(); r.texture = tex; r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS; r.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(r))
	return p

# ---------------------------------------------------------------- friends
func _draw_friends() -> void:
	if _friends == null or not is_instance_valid(_friends): return
	for c in _friends.get_children(): _friends.remove_child(c); c.queue_free()
	var l: Array = App.friends.list; _friends.visible = not l.is_empty()
	for f in l.slice(0, 9):
		var v := Kit.col(2); v.custom_minimum_size.x = 92; _friends.add_child(v)
		var box := CenterContainer.new(); v.add_child(box); var ring := Color("3fd488") if f.appid > 0 else (Kit.YELLOW if f.state == 1 else Color("52627a"))
		var p := Kit.panel(Kit.box(Kit.RAISE, 34, 3, ring, 3)); p.custom_minimum_size = Vector2(66, 66); box.add_child(p); p.tooltip_text = f.name
		if App.friends.faces.has(f.id):
			var r := TextureRect.new(); r.texture = App.friends.faces[f.id]; r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; p.add_child(r)
		else: var i := Kit.label(f.name.left(1).to_upper(), 26, Kit.CREAM, true); i.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; i.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; p.add_child(i)
		for q in [[f.name, 14, Kit.CREAM], [f.game if f.game != "" else ("Online" if f.state == 1 else "Away"), 12, Color("3fd488") if f.game != "" else Kit.DIM]]:
			var t := Kit.label(q[0], q[1], q[2], false, true); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; t.clip_text = true; t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; v.add_child(t)

# ---------------------------------------------------------------- the launch prompt
func open_game(id: String) -> void:
	if find(id).is_empty(): return
	if Net.is_host and Net.mode != Net.Mode.OFF and find(id).kind == "built" and Net.pick != id: Net.pick = id; Net.choose(id)
	_open_id = id; _prompt_state = ""
	if _prompt: _prompt.queue_free()
	_prompt = Control.new(); add_child(_prompt); Kit.fill(_prompt); _prompt_refresh()

func close_prompt() -> void:
	if _prompt: _prompt.queue_free()
	_prompt = null; _start = null; _bar = null; _open_id = ""

func _unhandled_key_input(ev: InputEvent) -> void:
	if _prompt and ev.is_pressed() and ev.keycode == KEY_ESCAPE: close_prompt(); get_viewport().set_input_as_handled()

func _prompt_refresh() -> void:
	var g := find(_open_id)
	if g.is_empty(): close_prompt(); return
	var now := "%s %s %s %s %s" % [App.library.state(g), Net.roster, App.library.errors.get(g.id, ""), g.version if g.has("version") else "", Net.mode]
	if now == _prompt_state: return
	_prompt_state = now; _start = null; _bar = null
	for c in _prompt.get_children(): _prompt.remove_child(c); c.queue_free()
	var shade := ColorRect.new(); shade.color = Color(0.02, 0.03, 0.05, 0.78); _prompt.add_child(shade); Kit.fill(shade)
	shade.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: close_prompt())
	var c := CenterContainer.new(); _prompt.add_child(c); Kit.fill(c); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := Kit.panel(Kit.box(Kit.INK2, 20, 30)); c.add_child(p); var v := Kit.col(20); v.custom_minimum_size.x = 720; p.add_child(v)
	var h := Kit.row(26); v.add_child(h); h.add_child(_icon(g, 220))
	var l := Kit.col(8); l.alignment = BoxContainer.ALIGNMENT_CENTER; h.add_child(Kit.grow(l))
	l.add_child(Kit.wrap(Kit.label(g.name, 40, Kit.CREAM, true), 420))
	if g.line != "": l.add_child(Kit.wrap(Kit.label(g.line, 19, Kit.CREAM), 420))
	var bits := [] if g.kind == "steam" else ["by %s" % g.maker]
	if g.get("players", "") != "": bits.append("%s player%s" % [g.players, "" if str(g.players) == "1" else "s"])
	if g.get("version", "") != "": bits.append("version %s" % g.version)
	if g.get("size", 0) > 0: bits.append("%d MB" % (g.size / 1048576))
	if g.kind == "steam": bits.append_array(["On Steam", _state_words(g)[0]])
	l.add_child(Kit.wrap(Kit.label("   ".join(bits), 16, Kit.DIM, false, true), 420))
	if App.library.errors.has(g.id): l.add_child(Kit.wrap(Kit.label(App.library.errors[g.id], 17, Kit.GOLD, false, true), 420))
	var foot := Kit.col(12); v.add_child(foot)
	if g.kind == "built": _built_buttons(g, foot)
	else: _outside_buttons(g, foot)
	var may := Pub.may(g.id, App.library.makers) if g.kind != "steam" else ""
	if may != "":
		var r := Kit.row(8); v.add_child(r)
		if may != "admin" and not (may == "owner" and g.kind != "built" and not g.id.begins_with("house.")) or g.id.begins_with(Lib.clean_id(Pub.profile().get("name", "-")) + "."): r.add_child(Kit.button("Change the picture", func(): close_prompt(); show_page("publish"); _main.get_child(0).paint(g.id), false, 15))
		r.add_child(Kit.button("Delete from the list", func(): close_prompt(); show_page("publish"); _main.get_child(0)._go("owner"); _main.get_child(0)._ask_delete(g), false, 15))

func _guest() -> bool: return Net.mode != Net.Mode.OFF and not Net.is_host

func _big(text: String, go: Callable) -> Button:
	var b := Kit.button(text, go, true, 30); b.custom_minimum_size.y = 76; return b

func _ask_host(g: Dictionary, v: VBoxContainer) -> void:
	v.add_child(_big("Ask %s to launch it" % Net.seat_info(0).get("name", "the host"), func(): Net.say("wants to play %s" % g.name); close_prompt()))

func _built_buttons(g: Dictionary, v: VBoxContainer) -> void:
	if _guest(): _ask_host(g, v); return
	var o := Kit.row(8); v.add_child(o)
	_cycle(o, "%s min rounds", "minutes", [1.5, 2.5, 4.0], {})
	if g.id == "hitlist":
		_cycle(o, "%s", "mods", ["vote", "random", "off"], {"vote": "Modifiers: vote", "random": "Modifiers: random", "off": "Modifiers: off"})
		_cycle(o, "%s", "map", ["mix", "plaza", "museum", "fair"], {"mix": "Map: all of them", "plaza": "Map: market", "museum": "Map: museum", "fair": "Map: fairground"})
	o.add_child(Kit.button("Hammers", func(): close_prompt(); show_page("locker"), false, 16))
	if Net.mode == Net.Mode.OFF:
		_start = _big("Launch with bots", func(): close_prompt(); _solo = true; Net.play_solo(); Net.add_bots_to(4); _go(g.id)); v.add_child(_start)
		v.add_child(Kit.label("Host a party on the right to play it with friends.", 16, Kit.DIM))
	else:
		_start = _big("Launch for the party", func(): close_prompt(); _go(g.id)); v.add_child(_start)
		if Net.roster.size() < 2: _start.disabled = true; v.add_child(Kit.label("It needs two or more. Invite someone, or add bots.", 16, Kit.DIM))
		elif Net.anyone_away(): _start.disabled = true; v.add_child(Kit.label("Someone in the party is still in another game.", 16, Kit.GOLD))

func _go(id: String) -> void: Net.start_game(id, {"length": App.minutes * 60.0, "mods": App.mods, "map": App.map})

func _cycle(r: Control, text: String, key: String, values: Array, words: Dictionary) -> void:
	var say := func(): var x: Variant = App.get(key); return text % (words.get(x, String.num(x, 1) if x is float else x))
	var b := Kit.button(say.call(), func(): pass, false, 16); r.add_child(Kit.grow(b))
	b.pressed.connect(func(): App.set(key, values[(values.find(App.get(key)) + 1) % values.size()]); App.save(); b.text = say.call())

func _outside_buttons(g: Dictionary, v: VBoxContainer) -> void:
	var lib: Node = App.library; var st: String = lib.state(g); var together: bool = g.kind != "steam" and Net.is_host and Net.mode != Net.Mode.OFF and not _solo and Net.roster.any(func(r): return not r.bot and r.seat != 0)
	match st:
		"busy":
			_bar_lbl = Kit.label("", 18, Kit.CREAM, false, true); v.add_child(_bar_lbl)
			_bar = ProgressBar.new(); _bar.max_value = 1; _bar.step = 0.001; _bar.show_percentage = false; _bar.custom_minimum_size.y = 16; _bar.add_theme_stylebox_override("background", Kit.box(Kit.RAISE, 6, 0)); _bar.add_theme_stylebox_override("fill", Kit.box(Kit.YELLOW, 6, 0)); v.add_child(_bar)
		"running": v.add_child(Kit.label("It's running. Have fun!", 24, Color("3fd488"), true))
		"unavailable": v.add_child(Kit.label("Can't reach this game's download right now.", 19, Kit.GOLD))
		"install":
			v.add_child(Kit.wrap(Kit.label("This is a separate program made by %s, and it can do anything other programs on your PC can. Only install games from people you trust." % g.maker, 16, Kit.DIM), 700))
			_start = _big("Install", func(): lib.install(g)); v.add_child(_start)
		"update", "play":
			if st == "update": _start = _big("Update to %s" % g.version, func(): lib.install(g)); v.add_child(_start)
			else: _start = _big("Open in browser" if g.kind == "web" else ("Launch for the party" if together else "Launch"), func(): _open(g, together)); v.add_child(_start)
			if together: v.add_child(Kit.label("Everyone else gets asked to launch it too.", 16, Kit.DIM))
			if g.kind == "web": v.add_child(Kit.label(g.url.left(90), 15, Kit.DIM))
			if g.kind in ["app", "follow"]:
				var r := Kit.row(8); v.add_child(r)
				if st == "update": r.add_child(Kit.button("Launch the old version", func(): _open(g, together), false, 16))
				r.add_child(Kit.button("Uninstall", func(): confirm("Uninstall %s?" % g.name, "This also deletes any saves the game keeps in its own folder.", "Uninstall", func(): lib.uninstall(g.id)), false, 16))

func _open(g: Dictionary, together: bool, room := "") -> void:
	App.library.errors.erase(g.id)
	if together: room = Net.open_outside(g.id)
	var why: String = App.library.play(g, room)
	if why != "": App.library.errors[g.id] = why; _prompt_refresh(); return
	App.played(g.id); close_prompt()
	if g.kind != "web": Net.playing(g.name, g.kind in ["app", "follow"])
	_changed()

## The host launched an outside game. Offer it; never start it by ourselves.
func _offer(id: String, room: String) -> void:
	var g := find(id)
	if _banner: _banner.queue_free()
	_banner = Kit.panel(Kit.box(Color("24406e"), 14, 18)); add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 30); _banner.grow_horizontal = Control.GROW_DIRECTION_BOTH; _banner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var r := Kit.row(18); _banner.add_child(r); Sfx.play("contract")
	var host: String = Net.seat_info(0).get("name", "The host")
	r.add_child(Kit.label("%s launched %s" % [host, g.name] if not g.is_empty() else "%s launched a game you don't have in your list yet" % host, 20, Kit.CREAM, false, true))
	if not g.is_empty():
		if App.library.state(g) in ["play", "update"]: r.add_child(Kit.button("Launch", func(): _shut_banner(); _open(g, false, room), true, 19))
		else: r.add_child(Kit.button("Get the game", func(): _shut_banner(); open_game(id), true, 19))
	r.add_child(Kit.button("Not now", _shut_banner, false, 17))
func _shut_banner() -> void:
	if _banner: _banner.queue_free()
	_banner = null

## Updates put themselves on. Just after opening, the launcher restarts into the new version by itself.
## Later on it only shows the button, so it never closes on someone who's in the middle of something.
const AUTO_SECONDS := 90.0
const CHECK_EVERY := 600.0
const AUTO_FILE := "user://update/auto_restarted"
var _up := 0.0
var _looked := 0.0
var _touched := 0.0
func _input(e: InputEvent) -> void:
	if e is InputEventKey or e is InputEventMouseButton: _touched = _up

func can_restart() -> bool:
	if Net.mode != Net.Mode.OFF or Net.in_game or not App.library.busy.is_empty() or not App.library.running.is_empty(): return false
	return _page != "publish" or _main.get_child_count() == 0 or _main.get_child(0)._step == "drop"

func _keep_updated(dt: float) -> void:
	_up += dt; _looked += dt
	if _looked > CHECK_EVERY and Boot.state == Boot.IDLE and not Net.in_game: _looked = 0.0; Boot._ready() # looks again
	if Boot.state != Boot.READY or _up > AUTO_SECONDS or _up - _touched < 2.0 or not can_restart(): return
	var b := str(int(Boot._manifest(Boot.DIR + "next.json").get("build", 0)))
	_touched = INF # only ever one go per run
	if FileAccess.file_exists(AUTO_FILE) and FileAccess.get_file_as_string(AUTO_FILE) == b: return # tried already, so leave it to the button
	var f := FileAccess.open(AUTO_FILE, FileAccess.WRITE)
	if f == null: return
	f.store_string(b); f.close(); Boot.restart()

func _process(dt: float) -> void:
	_keep_updated(dt)
	if _bar and is_instance_valid(_bar) and App.library.busy.has(_open_id):
		var b: Dictionary = App.library.busy[_open_id]; _bar.value = b.part; _bar_lbl.text = "%s, %d%%" % [b.what, b.part * 100]

# ---------------------------------------------------------------- news and settings
func _news_page() -> Control:
	var v := Kit.col(16); v.add_child(Kit.label("News", 36, Kit.CREAM, true)); var l := Kit.col(14)
	for n in App.library.news:
		var p := Kit.panel(Kit.box(Kit.INK2, 14, 20)); l.add_child(p); var r := Kit.row(18); p.add_child(r)
		var g := find(n.game) if n.game != "" else {}
		if not g.is_empty(): r.add_child(_icon(g, 84))
		var c := Kit.col(4); r.add_child(Kit.grow(c)); c.add_child(Kit.label(n.title, 23, Kit.CREAM, true)); c.add_child(Kit.label(n.date, 14, Kit.DIM, false, true)); c.add_child(Kit.wrap(Kit.label(n.text, 17, Color("cdd7e4")), 300))
		if not g.is_empty(): var b := Kit.button("See it", open_game.bind(g.id), false, 16); b.size_flags_vertical = Control.SIZE_SHRINK_CENTER; r.add_child(b)
	if App.library.news.is_empty(): l.add_child(Kit.label("No news yet.", 19, Kit.DIM))
	l.add_child(gap(20)); v.add_child(_scroll(l)); return v

func confirm(title: String, text: String, yes: String, go: Callable) -> void:
	var shade := ColorRect.new(); shade.color = Color(0.02, 0.03, 0.05, 0.8); add_child(shade); Kit.fill(shade)
	var c := CenterContainer.new(); shade.add_child(c); Kit.fill(c)
	var p := Kit.panel(Kit.box(Kit.INK2, 18, 30)); c.add_child(p)
	var v := Kit.col(16); v.custom_minimum_size.x = 520; p.add_child(v)
	v.add_child(Kit.wrap(Kit.label(title, 30, Kit.CREAM, true), 520)); v.add_child(Kit.wrap(Kit.label(text, 18, Kit.DIM), 520))
	var r := Kit.row(); v.add_child(r)
	r.add_child(Kit.button(yes, func(): shade.queue_free(); go.call(), true)); r.add_child(Kit.button("Cancel", shade.queue_free))

func _settings() -> Control:
	var v := Kit.col(14); v.custom_minimum_size.x = 520; v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(Kit.label("Settings", 36, Kit.CREAM, true))
	v.add_child(Kit.label("Your name", 18, Kit.CREAM, false, true))
	var nm := Kit.field("What should friends see?", App.player_name, 16); v.add_child(nm); nm.text_changed.connect(func(x): App.player_name = x.strip_edges(); App.save())
	for s in [["Volume", 0.0, 1.0, App.volume, func(x): App.volume = x; App.save()], ["Mouse speed in Hitlist and King Thief", 0.2, 3.0, App.look_speed, func(x): App.look_speed = x; App.save()]]:
		v.add_child(Kit.label(s[0], 18, Kit.CREAM, false, true))
		var h := HSlider.new(); h.min_value = s[1]; h.max_value = s[2]; h.step = 0.05; h.value = s[3]; h.value_changed.connect(s[4]); v.add_child(h)
	var full := Kit.button("Full screen: on" if App.fullscreen else "Full screen: off", func(): pass)
	full.pressed.connect(func(): App.fullscreen = not App.fullscreen; App.save(); full.text = "Full screen: on" if App.fullscreen else "Full screen: off"); v.add_child(full)
	var left: Array = App.library.installed.keys().filter(func(id): return App.library.find(id).is_empty())
	if not left.is_empty(): v.add_child(Kit.label("Installed, but no longer in the list", 17, Kit.DIM, false, true))
	for id in left:
		var n := str(App.library.installed[id].get("name", id)); var lr := Kit.row(10); v.add_child(lr); lr.add_child(Kit.grow(Kit.label(n, 18, Kit.CREAM, false, true)))
		lr.add_child(Kit.button("Uninstall", func(): confirm("Uninstall %s?" % n, "This also deletes any saves the game keeps in its own folder.", "Uninstall", func(): App.library.uninstall(id); show_page("settings")), false, 16))
	v.add_child(Kit.button("Check for new games and updates", func(): App.library.refresh(); App.library.read_steam()))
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
	if a.has("say-build"): print("MENU build ", Boot.build)
	if a.has("solo"): Net.play_solo(); Net.add_bots_to(4)
	if a.has("lan-host"): Net.host_lan()
	if a.has("lan-join"): Net.join_lan(a["lan-join"])
	if a.has("start"):
		while Net.roster.size() < int(a.start): await get_tree().create_timer(0.2).timeout
		await get_tree().create_timer(0.5).timeout
		Net.start_game(a.get("game", "hitlist"), {"map": a.get("map", "mix"), "length": float(a.get("length", "30")), "mods": a.get("mods", "vote"), "force": Array(a.force.split(",")) if a.has("force") else []})
