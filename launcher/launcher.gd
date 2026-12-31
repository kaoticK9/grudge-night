extends Control
## Main menu, party lobby and game shelf.
const Kit = preload("res://ui/kit.gd")
const Registry = preload("res://games/registry.gd")
const Code = preload("res://core/invite_code.gd")
var _page: Control
var _status: Label
var _seats: VBoxContainer
var _code_lbl: Label
var _start: Button
var _bots: Button
var _note := ""
var _update: HBoxContainer
var _shown := ""
var _busy := false
var _hide_code := false
var _shots := 0

func _ready() -> void:
	var bg := ColorRect.new(); bg.color = Kit.INK; add_child(bg); Kit.fill(bg)
	var rays := _Corners.new(); add_child(rays); Kit.fill(rays)
	Net.party_opened.connect(func(): _busy = false; _note = ""; _lobby())
	Net.party_closed.connect(func(why): _busy = false; _note = why; _home())
	Net.roster_changed.connect(_refresh)
	Net.back_to_lobby.connect(func(): _lobby())
	Net.start_steam()
	if App.player_name == "" and Net.steam_ready(): App.player_name = Net.steam.getPersonaName().left(16); App.apply()
	Boot.changed.connect(_update_note)
	_home()
	Boot.confirm()
	_dev()

class _Corners extends Control:
	## The four corners of the ring.
	func _draw() -> void:
		var s := size; var r := s.y * 0.42
		var at := [Vector2.ZERO, Vector2(s.x, 0), Vector2(0, s.y), s]
		for i in 4: draw_circle(at[i], r * [1.0, 0.55, 0.5, 0.8][i], Color(Kit.SEATS[i], 0.16))
	func _notification(w: int) -> void:
		if w == NOTIFICATION_RESIZED: queue_redraw()

func _new_page() -> MarginContainer:
	if _page: _page.queue_free()
	_seats = null; _update = null; _code_lbl = null; _start = null; _status = null
	var m := MarginContainer.new()
	for s in ["left", "right"]: m.add_theme_constant_override("margin_" + s, 72)
	for s in ["top", "bottom"]: m.add_theme_constant_override("margin_" + s, 48)
	add_child(m); Kit.fill(m); _page = m
	return m

# ---------------------------------------------------------------- main menu
func _home() -> void:
	var h := Kit.row(80); _new_page().add_child(h)
	var l := Kit.col(16); l.alignment = BoxContainer.ALIGNMENT_CENTER; l.custom_minimum_size.x = 640; h.add_child(l)
	var t := Kit.label("Grudge\nNight", 128, Kit.CREAM, true); t.add_theme_constant_override("line_spacing", -52); l.add_child(t)
	l.add_child(Kit.wrap(Kit.label("Little games for four friends who are about to stop being friends.", 26, Kit.DIM), 560))
	l.add_child(_gap(10))
	_update = Kit.row(16); l.add_child(_update); _update_note()
	var r := Kit.col(14); r.alignment = BoxContainer.ALIGNMENT_CENTER; h.add_child(Kit.grow(r))
	var p := Kit.panel(Kit.box(Kit.INK2, 14, 32)); r.add_child(p)
	var v := Kit.col(14); p.add_child(v)
	v.add_child(Kit.label("Your name", 18, Kit.DIM, false, true))
	var nm := Kit.field("What should friends see?", App.player_name, 16); v.add_child(nm)
	nm.text_changed.connect(func(x): App.player_name = x.strip_edges(); App.save())
	v.add_child(_gap(6))
	v.add_child(Kit.button("Host a party", _host_party, true, 30))
	v.add_child(_gap(6))
	v.add_child(Kit.label("Got an invite code?", 18, Kit.DIM, false, true))
	var jr := Kit.row(); v.add_child(jr)
	var code := Kit.field("K7QF-29XM-4RTB"); jr.add_child(Kit.grow(code))
	var go := func():
		if code.text.strip_edges() == "": _say("Paste the code your friend sent you."); return
		if Code.read(code.text).is_empty(): _say("That code doesn't look right. It should look like K7QF-29XM-4RTB."); return
		if _steam(): _wait("Joining the party"); Net.join_steam(code.text)
	code.text_submitted.connect(func(_x): go.call())
	jr.add_child(Kit.button("Paste", func(): code.text = DisplayServer.clipboard_get().strip_edges().left(40)))
	jr.add_child(Kit.button("Join", go, true))
	_status = Kit.wrap(Kit.label(_note, 18, Kit.YELLOW, false, true)); _status.custom_minimum_size.y = 50; v.add_child(_status)
	if _note == "" and not Net.steam_ready(): _status.text = "Steam isn't connected yet. Open Steam to play online."
	var more := Kit.row(); r.add_child(more)
	more.add_child(Kit.grow(Kit.button("Practice with bots", func(): Net.play_solo(); Net.add_bots_to(4))))
	more.add_child(Kit.grow(Kit.button("Same network", _lan)))
	more.add_child(Kit.grow(Kit.button("Settings", _settings)))
	more.add_child(Kit.grow(Kit.button("Quit", func(): get_tree().quit())))

func _update_note() -> void:
	if _update == null or not is_instance_valid(_update): return
	for c in _update.get_children(): c.queue_free()
	match Boot.state:
		Boot.READY:
			_update.add_child(Kit.button("Restart to update", Boot.restart, true, 22))
			if Boot.notes != "": _update.add_child(Kit.grow(Kit.wrap(Kit.label("New: " + Boot.notes, 18, Kit.CREAM))))
		Boot.DOWNLOADING: _update.add_child(Kit.label("Version %d. Downloading an update..." % Boot.build, 18, Kit.DIM))
		Boot.NEEDS_FULL: _update.add_child(Kit.wrap(Kit.label("There's a big new version. Ask your host for the new zip.", 18, Kit.YELLOW), 560))
		_: _update.add_child(Kit.label("Version %d" % Boot.build, 18, Kit.DIM))

func _host_party() -> void:
	if not _steam(): return
	_wait("Opening a party")
	Net.host_steam()
func _remove(seat: int, bot: bool) -> void:
	if bot: Net.remove_bot(seat)
	else: Net.kick(seat)
func _gap(px: int) -> Control:
	var c := Control.new(); c.custom_minimum_size.y = px; return c
func _say(t: String) -> void:
	if _status: _status.text = t
func _wait(t: String) -> void:
	_busy = true; _say(t + "...")
	await get_tree().create_timer(16.0).timeout
	if _busy and Net.my_seat < 0: Net.leave("Steam didn't answer. Check your connection and try again.")
func _steam() -> bool:
	if _busy: return false
	if Net.start_steam(): return true
	_say(Net.steam_error); return false

func _sheet(title: String) -> VBoxContainer:
	var shade := ColorRect.new(); shade.color = Color(Kit.INK, 0.8); _page.add_sibling(shade); Kit.fill(shade)
	var c := CenterContainer.new(); shade.add_child(c); Kit.fill(c)
	var p := Kit.panel(Kit.box(Kit.INK2, 14, 32)); c.add_child(p)
	var v := Kit.col(14); v.custom_minimum_size.x = 520; p.add_child(v)
	v.add_child(Kit.label(title, 34, Kit.CREAM, true))
	v.set_meta("shade", shade)
	return v

func _lan() -> void:
	var v := _sheet("Same network")
	var shut := func(): v.get_meta("shade").queue_free()
	v.add_child(Kit.wrap(Kit.label("For computers on the same Wi-Fi, without Steam. There's no invite code here, so only use it on a network you trust.", 19, Kit.DIM), 520))
	v.add_child(Kit.button("Host on this network", func(): shut.call(); Net.host_lan(), true))
	var ips := Array(IP.get_local_addresses()).filter(func(a): return a.begins_with("192.168.") or a.begins_with("10."))
	if not ips.is_empty(): v.add_child(Kit.label("Your address: %s" % ips[0], 18, Kit.DIM))
	var f := Kit.field("Host's address, like 192.168.1.20"); v.add_child(f)
	v.add_child(Kit.button("Join", func():
		if f.text.strip_edges().is_valid_ip_address(): shut.call(); _wait("Joining"); Net.join_lan(f.text.strip_edges())))
	v.add_child(Kit.button("Back", shut))

func _settings() -> void:
	var v := _sheet("Settings")
	for s in [["Volume", 0.0, 1.0, App.volume, func(x): App.volume = x; App.apply()], ["Mouse speed", 0.2, 3.0, App.look_speed, func(x): App.look_speed = x]]:
		v.add_child(Kit.label(s[0], 19, Kit.CREAM, false, true))
		var h := HSlider.new(); h.min_value = s[1]; h.max_value = s[2]; h.step = 0.05; h.value = s[3]; h.value_changed.connect(s[4]); v.add_child(h)
	var full := Kit.button("Full screen: on" if App.fullscreen else "Full screen: off", func(): pass)
	full.pressed.connect(func(): App.fullscreen = not App.fullscreen; App.apply(); full.text = "Full screen: on" if App.fullscreen else "Full screen: off")
	v.add_child(full)
	v.add_child(Kit.button("Done", func(): App.save(); v.get_meta("shade").queue_free(), true))

# ---------------------------------------------------------------- lobby
func _lobby() -> void:
	var h := Kit.row(56); _new_page().add_child(h)
	var l := Kit.col(18); h.add_child(Kit.grow(l)); l.size_flags_stretch_ratio = 1.5
	l.add_child(Kit.label("Tonight's card", 44, Kit.CREAM, true))
	var g: Dictionary = Registry.find(Net.pick)
	if g.is_empty(): g = Registry.GAMES[0]
	_shown = Net.pick
	var hero := Kit.panel(Kit.box(Kit.RED, 14, 0)); hero.clip_contents = true; hero.size_flags_vertical = Control.SIZE_EXPAND_FILL; l.add_child(hero)
	if ResourceLoader.exists(g.art):
		var art := TextureRect.new(); art.texture = load(g.art); art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; hero.add_child(art)
	var foot := Kit.panel(Kit.box(Color(Kit.INK, 0.88), 0, 22)); foot.size_flags_vertical = Control.SIZE_SHRINK_END; hero.add_child(foot)
	var fv := Kit.col(0); foot.add_child(fv)
	fv.add_child(Kit.label(g.name, 52, Kit.YELLOW, true)); fv.add_child(Kit.label(g.line, 21))
	var shelf := Kit.row(14); l.add_child(shelf)
	for o in Registry.GAMES:
		if o.id == Net.pick: continue
		var built: bool = o.script != ""
		var c := Kit.panel(Kit.box(Color("3d3158") if built else Kit.INK2, 10, 16, Kit.YELLOW, 2 if built else 0)); shelf.add_child(Kit.grow(c))
		if built and Net.is_host:
			c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			c.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: Sfx.play("click"); Net.choose(o.id))
		var cv := Kit.col(4); c.add_child(cv)
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(Kit.label(o.name, 22, Kit.CREAM if built else Kit.DIM, true)); cv.add_child(Kit.wrap(Kit.label(("Click to play this instead" if Net.is_host else "Also on the card") if built else "Not built yet", 17, Kit.YELLOW if built else Color("9c8ea2"))))
	# party
	var r := Kit.panel(Kit.box(Kit.INK2, 14, 28)); r.custom_minimum_size.x = 500; h.add_child(r)
	var v := Kit.col(12); r.add_child(v)
	v.add_child(Kit.label("Your party", 34, Kit.CREAM, true))
	if Net.mode == Net.Mode.STEAM and Net.is_host:
		var cp := Kit.panel(Kit.box(Kit.CREAM, 10, 14)); v.add_child(cp)
		var cv := Kit.col(8); cp.add_child(cv)
		cv.add_child(Kit.label("Invite code", 17, Color("8a5a48"), false, true))
		_code_lbl = Kit.label("", 31, Kit.INK, true); cv.add_child(_code_lbl)
		var cr := Kit.row(8); cv.add_child(cr)
		var copy := Kit.button("Copy", func(): pass, true, 18); cr.add_child(copy)
		copy.pressed.connect(func():
			DisplayServer.clipboard_set(Net.party_code()); copy.text = "Copied"
			await get_tree().create_timer(1.5).timeout
			if is_instance_valid(copy): copy.text = "Copy")
		cr.add_child(Kit.button("Hide" if not _hide_code else "Show", func(): _hide_code = not _hide_code; _lobby(), false, 18))
		cr.add_child(Kit.button("New code", func(): Net.new_code(), false, 18))
	elif Net.mode == Net.Mode.LAN and Net.is_host:
		v.add_child(Kit.wrap(Kit.label("Friends on this network can join with your address: %s" % ", ".join(Array(IP.get_local_addresses()).filter(func(a): return a.begins_with("192.168.") or a.begins_with("10."))), 18, Kit.DIM), 440))
	_seats = Kit.col(8); v.add_child(_seats)
	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(sp)
	if Net.is_host:
		var opt := Kit.row(8); v.add_child(opt)
		_bots = Kit.button("Add bots", func(): Net.add_bots_to(4)); opt.add_child(Kit.grow(_bots))
		var len_b := Kit.button("", func(): pass)
		var show_len := func(): len_b.text = "%s min rounds" % String.num(App.minutes, 1)
		show_len.call()
		len_b.pressed.connect(func(): App.minutes = {1.5: 2.5, 2.5: 4.0}.get(App.minutes, 1.5); App.save(); show_len.call())
		opt.add_child(Kit.grow(len_b))
		var words := {"vote": "Modifiers: everyone votes", "random": "Modifiers: surprise us", "off": "Modifiers: off"}
		var mod_b := Kit.button(words[App.mods], func(): pass)
		mod_b.pressed.connect(func(): App.mods = {"vote": "random", "random": "off", "off": "vote"}[App.mods]; App.save(); mod_b.text = words[App.mods])
		if Net.pick == "hitlist":
			v.add_child(mod_b)
			var maps := {"mix": "Map: a new one each round", "plaza": "Map: the market", "museum": "Map: the museum"}
			var map_b := Kit.button(maps[App.map], func(): pass)
			map_b.pressed.connect(func(): App.map = {"mix": "plaza", "plaza": "museum", "museum": "mix"}[App.map]; App.save(); map_b.text = maps[App.map])
			v.add_child(map_b)
		_start = Kit.button("Start", func(): Net.start_game(Net.pick, {"length": App.minutes * 60.0, "mods": App.mods, "map": App.map}), true, 30); v.add_child(_start)
	else: v.add_child(Kit.label("Waiting for the host to start", 20, Kit.YELLOW, false, true))
	v.add_child(Kit.button("Leave party" if Net.mode != Net.Mode.SOLO else "Back to menu", func(): Net.leave("")))
	_refresh()

func _refresh() -> void:
	if _seats == null or not is_instance_valid(_seats): return
	if _shown != Net.pick: _lobby(); return
	if _code_lbl: _code_lbl.text = "••••-••••-••••" if _hide_code else Net.party_code()
	for c in _seats.get_children(): c.queue_free()
	for s in 4:
		var i := Net.seat_info(s)
		var st := Kit.box(Kit.INK if not i.is_empty() else Color(Kit.INK, 0.4), 8, 12); st.content_margin_top = 6; st.content_margin_bottom = 6; st.border_width_left = 8; st.border_color = Kit.SEATS[s] if not i.is_empty() else Color("463a5c"); st.content_margin_left = 20
		var p := Kit.panel(st); p.custom_minimum_size.y = 62; _seats.add_child(p)
		var r := Kit.row(); p.add_child(r)
		var tag := ""
		if not i.is_empty():
			if s == Net.my_seat: tag = " (you)"
			elif s == 0: tag = " (host)"
			elif i.bot: tag = " (bot)"
		var n := Kit.label(i.get("name", "Empty seat") + tag, 22, Kit.CREAM if not i.is_empty() else Color("8a7d92"), false, true); n.clip_text = true; r.add_child(Kit.grow(n))
		if Net.is_host and s > 0 and not i.is_empty():
			r.add_child(Kit.button("Remove" if i.bot else "Kick", _remove.bind(s, i.bot), false, 16))
	if _start:
		_start.disabled = Net.roster.size() < 2
		_start.text = "Start %s" % Registry.find(Net.pick).name if Net.roster.size() >= 2 else "Need 2 or more"
		_bots.disabled = Net.roster.size() >= 4

# ---------------------------------------------------------------- developer switches
func _dev() -> void:
	var a: Dictionary = App.args
	if a.has("fake-steam"): # screenshots of the Steam lobby without Steam
		Net.use_steam(load("res://tests/fake_steam.gd").new(100))
		Net.host_steam()
		await get_tree().create_timer(0.3).timeout
		Net.add_bots_to(3)
	if a.has("update-test"): # prints what the updater does, and presses its button
		print("MENU build ", Boot.build)
		for i in 60:
			await get_tree().create_timer(0.1).timeout
			if Boot.state == Boot.READY: print("READY ", Boot.notes); Boot.restart(); return
			if Boot.state == Boot.IDLE and i > 10: break
		print("DONE build ", Boot.build, " ", Boot.problem); get_tree().quit()
	if a.has("solo"): Net.play_solo(); Net.add_bots_to(4)
	if a.has("lan-host"): Net.host_lan()
	if a.has("lan-join"): Net.join_lan(a["lan-join"])
	if a.has("start"):
		while Net.roster.size() < int(a.start): await get_tree().create_timer(0.2).timeout
		await get_tree().create_timer(0.5).timeout
		Net.start_game(a.get("game", "hitlist"), {"map": a.get("map", "mix"), "length": float(a.get("length", "30")), "mods": a.get("mods", "vote"), "force": Array(a.force.split(",")) if a.has("force") else []})
