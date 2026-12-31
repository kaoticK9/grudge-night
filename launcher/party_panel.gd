extends PanelContainer
## Your party, always on the right.
const Kit = preload("res://ui/kit.gd")
const Code = preload("res://core/invite_code.gd")
var launcher: Control
var _v := Kit.col(12)
var _status: Label
var _busy := false
var _hide := false
var _typed := ""
var _was := -99
var _lan_open := false

func _ready() -> void:
	add_theme_stylebox_override("panel", Kit.box(Color(0.06, 0.05, 0.085, 0.75), 0, 26)); custom_minimum_size.x = 390
	add_child(_v)
	Net.party_opened.connect(func(): _busy = false)
	Net.party_closed.connect(func(_w): _busy = false)
	refresh()

func refresh() -> void:
	# don't rebuild the join form while someone is typing in it
	if Net.mode == Net.Mode.OFF and _was == Net.mode and _status and launcher._note == "": return
	_was = Net.mode
	for c in _v.get_children(): _v.remove_child(c); c.queue_free()
	_v.add_child(Kit.label("Party", 32, Kit.CREAM, true))
	if Net.mode == Net.Mode.OFF or Net.my_seat < 0: _join_form()
	else: _members()

func _join_form() -> void:
	if App.player_name == "":
		_v.add_child(Kit.label("Your name", 17, Kit.DIM, false, true))
		var nm := Kit.field("What should friends see?", "", 16); _v.add_child(nm); nm.text_changed.connect(func(x): App.player_name = x.strip_edges(); App.save())
	_v.add_child(Kit.button("Host a party", _host, true, 26))
	_v.add_child(launcher.gap(4)); _v.add_child(Kit.label("Got an invite code?", 17, Kit.DIM, false, true))
	var code := Kit.field("K7QF-29XM-4RTB", _typed); _v.add_child(code); code.text_changed.connect(func(x): _typed = x)
	var r := Kit.row(8); _v.add_child(r)
	code.text_submitted.connect(func(_x): _join(code.text))
	r.add_child(Kit.button("Paste", func(): code.text = DisplayServer.clipboard_get().strip_edges().left(40); _typed = code.text, false, 18)); r.add_child(Kit.grow(Kit.button("Join", func(): _join(code.text), true, 20)))
	_status = Kit.wrap(Kit.label(launcher._note, 17, Kit.YELLOW, false, true), 330); _status.custom_minimum_size.y = 66; _v.add_child(_status)
	launcher._note = ""
	if _status.text == "" and not Net.steam_ready(): _status.text = "Steam isn't connected. Open Steam to play online."
	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; _v.add_child(sp)
	if not _lan_open: _v.add_child(Kit.button("Play over the same network", func(): _lan_open = true; _was = -99; refresh(), false, 16))
	else:
		_v.add_child(Kit.wrap(Kit.label("No Steam or invite code needed, so only use this on a network you trust.", 16, Kit.DIM), 330))
		_v.add_child(Kit.button("Host on this network", func(): Net.host_lan(), false, 18))
		var f := Kit.field("Host's address, like 192.168.1.20"); f.add_theme_font_size_override("font_size", 18); _v.add_child(f)
		_v.add_child(Kit.button("Join this address", _lan.bind(f), false, 18))

func _host() -> void:
	if _steam(): _wait("Opening a party"); Net.host_steam()
func _lan(f: LineEdit) -> void:
	if f.text.strip_edges().is_valid_ip_address(): _wait("Joining"); Net.join_lan(f.text.strip_edges())
func _join(text: String) -> void:
	if text.strip_edges() == "": _say("Paste the code your friend sent you."); return
	if Code.read(text).is_empty(): _say("That code doesn't look right. It should look like K7QF-29XM-4RTB."); return
	if _steam(): _wait("Joining the party"); Net.join_steam(text)
func _say(t: String) -> void:
	if _status and is_instance_valid(_status): _status.text = t
func _wait(t: String) -> void:
	_busy = true; _say(t + "...")
	await get_tree().create_timer(16.0).timeout
	if _busy and Net.my_seat < 0: Net.leave("No answer. Check your connection and try again.")
func _steam() -> bool:
	if _busy: return false
	if Net.start_steam(): return true
	_say(Net.steam_error); return false

func _members() -> void:
	_status = null
	var ips := Array(IP.get_local_addresses()).filter(func(a): return a.begins_with("192.168.") or a.begins_with("10."))
	if Net.mode == Net.Mode.STEAM and Net.is_host:
		var cp := Kit.panel(Kit.box(Kit.CREAM, 10, 14)); _v.add_child(cp)
		var cv := Kit.col(8); cp.add_child(cv); cv.add_child(Kit.label("Invite code", 16, Color("8a5a48"), false, true))
		cv.add_child(Kit.label("••••-••••-••••" if _hide else Net.party_code(), 25, Kit.INK, true))
		var cr := Kit.row(6); cv.add_child(cr)
		var copy := Kit.button("Copy", func(): pass, true, 16); cr.add_child(copy)
		copy.pressed.connect(func(): DisplayServer.clipboard_set(Net.party_code()); copy.text = "Copied")
		cr.add_child(Kit.button("Show" if _hide else "Hide", func(): _hide = not _hide; refresh(), false, 16)); cr.add_child(Kit.button("New code", func(): Net.new_code(), false, 16))
	elif Net.mode == Net.Mode.LAN and Net.is_host: _v.add_child(Kit.wrap(Kit.label("Friends on this network join with your address: %s" % ", ".join(ips), 17, Kit.DIM), 330))
	for s in 4:
		var i := Net.seat_info(s); var on := not i.is_empty()
		var st := Kit.box(Kit.INK if on else Color(Kit.INK, 0.4), 8, 8); st.border_width_left = 8; st.border_color = Kit.SEATS[s] if on else Color("463a5c"); st.content_margin_left = 18
		var p := Kit.panel(st); p.custom_minimum_size.y = 56; _v.add_child(p); var r := Kit.row(); p.add_child(r)
		var tag := ""
		if on: tag = " (you)" if s == Net.my_seat else (" (host)" if s == 0 else (" (bot)" if i.bot else ""))
		var n := Kit.label(i.get("name", "Empty seat") + tag, 20, Kit.CREAM if on else Color("8a7d92"), false, true); n.clip_text = true; r.add_child(Kit.grow(n))
		if Net.is_host and s > 0 and on: r.add_child(Kit.button("Remove" if i.bot else "Kick", (Net.remove_bot if i.bot else Net.kick).bind(s), false, 15))
	if Net.is_host and Net.roster.size() < 4: _v.add_child(Kit.button("Fill with bots", func(): Net.add_bots_to(4), false, 18))
	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; _v.add_child(sp)
	if not Net.is_host: _v.add_child(Kit.wrap(Kit.label("Waiting for the host to start something.", 18, Kit.YELLOW, false, true), 330))
	_v.add_child(Kit.button("Leave party", func(): Net.leave(""), false, 18))
