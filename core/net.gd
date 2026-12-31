extends Node
## The party. It lives above every game, so your group stays together between games.
## The host is always seat 0. Games only ever use: send_host(), send_to(), send_all(),
## the game_message signal and the roster.

signal roster_changed()
signal party_opened()
signal party_closed(why: String)
signal launch(game_id: String, options: Dictionary)
signal back_to_lobby()
signal game_message(from_seat: int, type: String, data: Variant)
signal seat_left(seat: int)
signal open_together(game_id: String, room: String)  # the host started an outside game

const Enet = preload("res://core/transport_enet.gd")
const SteamT = preload("res://core/transport_steam.gd")
const MAX_PLAYERS := 4
const TIMEOUT := 15.0
const BOT_NAMES := ["Biscuit", "Moth", "Gravy"]

enum Mode { OFF, SOLO, LAN, STEAM }

var version := FileAccess.get_file_as_string("res://build.txt").strip_edges()
var mode := Mode.OFF
var is_host := false
var my_seat := -1
var my_name := "Player"
var my_hammer := 0
var roster: Array = [] # {seat, name, bot}
var in_game := false
var pick := "hitlist"  # the game the host has chosen
var steam: Object = null
var steam_error := ""

var _t: RefCounted
var _seat_of := {}   # handle -> seat
var _last := {}      # handle -> seconds since heard
var _ping := 0.0
var _hello := false
var _strikes := {}   # handle -> wrong codes; kicked people start at 99
var _steam_on := false

# ---------------------------------------------------------------- steam boot
func start_steam() -> bool:
	if _steam_on: return true
	if not Engine.has_singleton("Steam"):
		steam_error = "Steam support isn't available in this build."
		return false
	OS.set_environment("SteamAppId", "480")
	OS.set_environment("SteamGameId", "480")
	var s := Engine.get_singleton("Steam")
	var r: Dictionary = s.steamInitEx(480, false)
	if int(r.get("status", 1)) != 0:
		steam_error = "Steam isn't running. Open Steam, sign in, then try again."
		print("steamInitEx: ", r)
		return false
	use_steam(s)
	return true

func use_steam(s: Object) -> void:
	steam = s
	_steam_on = true
	steam_error = ""
	s.initRelayNetworkAccess()
	# Deliberately NOT connected: join_requested and lobby_invite. Codes are the only way in.

func steam_ready() -> bool: return _steam_on

func party_code() -> String:
	return _t.code() if mode == Mode.STEAM and _t.lobby != 0 else ""

# ---------------------------------------------------------------- opening / joining
func play_solo() -> void:
	leave("")
	mode = Mode.SOLO
	_become_host()

func host_steam() -> void: _host(Mode.STEAM, SteamT.new(steam))
func host_lan() -> void: _host(Mode.LAN, Enet.new())

func _host(m: Mode, t: RefCounted) -> void:
	leave("")
	mode = m
	_attach(t)
	t.host()

func join_steam(code: String) -> void: _join(Mode.STEAM, SteamT.new(steam), code)
func join_lan(address: String) -> void: _join(Mode.LAN, Enet.new(), address)

func _join(m: Mode, t: RefCounted, where: String) -> void:
	leave("")
	mode = m
	_attach(t)
	_last["join"] = 0.0
	t.join(where)

func _attach(t: RefCounted) -> void:
	_t = t
	t.packet.connect(_on_packet)
	t.left.connect(_on_left)
	t.failed.connect(func(why): if _t == t: leave(why))
	t.ready_to_talk.connect(func():
		if _t != t: return
		if t.is_host: _become_host()
		else: _say_hello())

func _become_host() -> void:
	is_host = true
	my_seat = 0
	roster = [{"seat": 0, "name": my_name, "bot": false, "hammer": my_hammer}]
	party_opened.emit()
	roster_changed.emit()

func _say_hello() -> void:
	_hello = true # repeated every second until the host answers
	_raw(_t.host_handle(), ["hello", {"v": version, "name": my_name, "hammer": my_hammer, "secret": _t.secret}], true)

func leave(why := "") -> void:
	var was := mode != Mode.OFF
	if _t:
		if is_host:
			for h in _seat_of: _raw(h, ["bye", "The host closed the party."], true)
		elif my_seat >= 0:
			_raw(_t.host_handle(), ["bye", ""], true)
		var t := _t
		_t = null # first, so nothing arriving during the close can re-enter here
		t.close()
	mode = Mode.OFF
	is_host = false
	my_seat = -1
	in_game = false
	_hello = false
	roster = []
	_seat_of.clear()
	_last.clear()
	_strikes.clear()
	if was: party_closed.emit(why)

# ---------------------------------------------------------------- host controls
func add_bots_to(count: int) -> void:
	for n in BOT_NAMES:
		if roster.size() >= count: break
		if roster.any(func(r): return r.name == n): continue
		roster.append({"seat": _free_seat(), "name": n, "bot": true, "hammer": randi() % 7})
	_share_roster()

func remove_bot(seat: int) -> void:
	roster = roster.filter(func(r): return r.seat != seat or not r.bot)
	_share_roster()

func choose(id: String) -> void:
	if not is_host: return
	pick = id
	_share_roster()

## Tells everyone's launcher to offer this game now. They still press the button themselves.
func open_outside(id: String) -> String:
	var room := Crypto.new().generate_random_bytes(6).hex_encode()
	if is_host: _everyone(["open", [id, room]])
	return room

## Your hammer changed while you're in a party.
func wear(h: int) -> void:
	my_hammer = h
	if is_host and not roster.is_empty(): seat_info(0)["hammer"] = h; _share_roster()
	elif _t and my_seat >= 0: _raw(_t.host_handle(), ["hammer", h], true)

func start_game(game_id: String, options: Dictionary) -> void:
	if not is_host: return
	_everyone(["launch", [game_id, options, roster]])
	in_game = true
	_update_lock()
	launch.emit(game_id, options)

func end_game() -> void:
	if not is_host: return
	in_game = false
	_everyone(["lobby", null])
	roster = roster.filter(func(r): return not r.get("gone", false))
	_share_roster()
	back_to_lobby.emit()

func kick(seat: int) -> void:
	for h in _seat_of.keys():
		if _seat_of[h] == seat:
			_raw(h, ["bye", "The host removed you from the party."], true)
			_strikes[h] = 99
			if mode == Mode.STEAM: _t.new_code() # their old code dies with the seat
			_on_left(h, true)

func new_code() -> void:
	if is_host and mode == Mode.STEAM:
		_t.new_code()
		roster_changed.emit()

## Nobody new can even enter the Steam lobby while the party is full or playing.
func _update_lock() -> void:
	if _t and is_host: _t.set_open(not in_game and _seat_of.size() < MAX_PLAYERS - 1)

func seat_info(seat: int) -> Dictionary:
	for r in roster:
		if r.seat == seat: return r
	return {}

func _free_seat() -> int:
	for s in MAX_PLAYERS:
		if seat_info(s).is_empty(): return s
	return -1

func _share_roster() -> void:
	roster.sort_custom(func(a, b): return a.seat < b.seat)
	_everyone(["roster", roster, pick])
	_update_lock()
	roster_changed.emit()

# ---------------------------------------------------------------- game traffic
func send_host(type: String, data: Variant = null, reliable := true) -> void:
	if is_host: game_message.emit(0, type, data)
	elif _t: _raw(_t.host_handle(), ["g", type, data], reliable)

func send_to(seat: int, type: String, data: Variant = null, reliable := true) -> void:
	if seat == my_seat:
		game_message.emit(0, type, data)
		return
	for h in _seat_of:
		if _seat_of[h] == seat: _raw(h, ["g", type, data], reliable)

func send_all(type: String, data: Variant = null, reliable := true) -> void:
	_everyone(["g", type, data], reliable)
	game_message.emit(0, type, data)

func _everyone(msg: Array, reliable := true) -> void:
	for h in _seat_of: _raw(h, msg, reliable)

func _raw(handle: int, msg: Array, reliable: bool) -> void:
	if _t: _t.send(handle, var_to_bytes(msg), reliable)

# ---------------------------------------------------------------- incoming
func _process(dt: float) -> void:
	if _steam_on: steam.run_callbacks()
	if _t == null: return
	_t.poll()
	if _t == null: return
	_ping += dt
	if _ping > 1.0:
		_ping = 0.0
		if is_host: _everyone(["ping", null], false)
		elif my_seat >= 0: _raw(_t.host_handle(), ["ping", null], false)
		elif _hello: _say_hello()
	# A long hitch on this machine (loading) must not look like silence from the others.
	var step := minf(dt, 0.25)
	for h in _last.keys():
		_last[h] += step
		if _last[h] > TIMEOUT:
			if is_host: _on_left(h)
			else: leave("No answer from the host. Check they're still in the party.")
			return

func _on_packet(handle: int, bytes: PackedByteArray) -> void:
	var msg: Variant = bytes_to_var(bytes)
	if not (msg is Array) or msg.is_empty() or not (msg[0] is String): return
	if is_host: _from_client(handle, msg)
	elif handle == _t.host_handle(): _from_host(msg)

func _from_client(handle: int, msg: Array) -> void:
	if msg[0] == "hello":
		if _seat_of.has(handle) or msg.size() < 2 or not (msg[1] is Dictionary): return
		if _strikes.get(handle, 0) >= 5: return # stop answering
		if str(msg[1].get("secret", "")) != _t.secret:
			_strikes[handle] = _strikes.get(handle, 0) + 1
			_raw(handle, ["no", "That code isn't valid any more. Ask the host for the current one."], true)
			return
		if str(msg[1].get("v")) != version:
			_raw(handle, ["no", "You and the host are on different versions. Both of you should restart the game to update."], true)
			return
		if in_game:
			_raw(handle, ["no", "They're in the middle of a match. Try again when it ends."], true)
			return
		var seat := _free_seat()
		if seat < 0: # a real friend always beats a bot to the seat
			for r in roster:
				if r.bot: seat = r.seat
			if seat >= 0: roster = roster.filter(func(r): return r.seat != seat)
		if seat < 0:
			_raw(handle, ["no", "That party already has four players."], true)
			return
		_seat_of[handle] = seat
		_last[handle] = 0.0
		roster.append({"seat": seat, "name": _clean(str(msg[1].get("name", ""))), "bot": false, "hammer": clampi(int(msg[1].get("hammer", 0)), 0, 99)})
		_raw(handle, ["welcome", seat], true)
		_share_roster()
		return
	if not _seat_of.has(handle): return
	_last[handle] = 0.0
	match msg[0]:
		"g":
			if msg.size() == 3 and in_game: game_message.emit(_seat_of[handle], str(msg[1]), msg[2])
		"hammer":
			if msg.size() > 1 and msg[1] is int and not in_game: seat_info(_seat_of[handle])["hammer"] = clampi(msg[1], 0, 99); _share_roster()
		"bye": _on_left(handle)

func _clean(n: String) -> String:
	n = n.strip_edges().left(16)
	if n == "": n = "Player"
	var base := n
	var i := 2
	while roster.any(func(r): return r.name == n):
		n = "%s %d" % [base, i]
		i += 1
	return n

func _from_host(msg: Array) -> void:
	_last["join"] = 0.0
	match msg[0]:
		"welcome":
			_hello = false
			my_seat = msg[1]
			party_opened.emit()
		"no": leave(str(msg[1]))
		"bye": leave(str(msg[1]))
		"roster":
			roster = msg[1]
			if msg.size() > 2: pick = str(msg[2])
			roster_changed.emit()
		"open":
			if msg.size() > 1 and msg[1] is Array and msg[1].size() == 2: open_together.emit(str(msg[1][0]), str(msg[1][1]))
		"launch":
			roster = msg[1][2]
			in_game = true
			launch.emit(msg[1][0], msg[1][1])
		"lobby":
			in_game = false
			back_to_lobby.emit()
		"g":
			if in_game: game_message.emit(0, str(msg[1]), msg[2])

func _on_left(handle: int, kicked := false) -> void:
	if not is_host:
		if _t and handle == _t.host_handle(): leave("The host left, so the party closed.")
		return
	if not _seat_of.has(handle): return
	var seat: int = _seat_of[handle]
	_seat_of.erase(handle)
	_last.erase(handle)
	# After a kick, leave the line open a moment so the goodbye arrives.
	if kicked:
		var t := _t
		get_tree().create_timer(1.0).timeout.connect(func(): t.drop(handle))
	else: _t.drop(handle)
	if in_game:
		# Keep the seat until the match ends; the game hands it to a bot.
		seat_info(seat)["gone"] = true
		seat_left.emit(seat)
	else:
		roster = roster.filter(func(r): return r.seat != seat)
		_share_roster()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST: leave("")
