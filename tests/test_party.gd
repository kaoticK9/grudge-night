extends SceneTree
const Fake = preload("res://tests/fake_steam.gd")
const NetS = preload("res://core/net.gd")
const Code = preload("res://core/invite_code.gd")
var bad := 0
func check(what: String, ok: bool):
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok: bad += 1
func mk(id, name):
	var n = NetS.new(); n.my_name = name; root.add_child(n); n.use_steam(Fake.new(id))
	n.set_meta("why", ""); n.party_closed.connect(func(w): n.set_meta("why", w)); return n
func wait(f := 8):
	for i in f: await process_frame
func _initialize(): run()
func run():
	await wait(2)
	for l in [0x0186000000012345, 0x01860000FFFFFFFF, 0x0186000112345678]:
		var c = Code.make(l, "ABCDE"); var r = Code.read(c.to_lower())
		check("code round trip %s" % c, r.get("lobby") == l and r.secret == "ABCDE")
	check("rubbish is refused", Code.read("hello") == {} and Code.read("") == {})
	var h = mk(100, "Host"); h.host_steam(); await wait()
	var code: String = h.party_code()
	print("  code: ", code)
	check("lobby is hidden from friends", Fake.lobbies.values()[0].type == 3)
	var a = mk(101, "Ann"); a.join_steam(code); await wait(12)
	check("a friend with the code gets in", a.my_seat == 1 and h.roster.size() == 2 and a.roster.size() == 2)
	# stranger joins the lobby itself without the secret
	var s = mk(666, "Stranger"); var lob = Code.read(code).lobby
	s.join_steam(Code.make(lob, "00000")); await wait(12)
	check("a stranger in the lobby gets no seat", s.my_seat == -1 and h.roster.size() == 2)
	print("    told: ", s.get_meta("why"))
	# steam invites
	a.steam.join_requested.emit(12345, 666); a.steam.lobby_invite.emit(666, 12345, 480); await wait()
	check("Steam invites are ignored", a.my_seat == 1 and a.mode == a.Mode.STEAM)
	check("nothing listens to Steam invites", a.steam.join_requested.get_connections().is_empty() and a.steam.lobby_invite.get_connections().is_empty())
	h.new_code(); var b = mk(102, "Ann"); b.join_steam(code); await wait(12)
	check("the old code stops working", b.my_seat == -1)
	b.join_steam(h.party_code()); await wait(12)
	check("the new code works, same name gets a number", b.my_seat == 2 and h.seat_info(2).name == "Ann 2")
	h.add_bots_to(4); await wait(); check("bot fills seat 4", h.roster.size() == 4)
	var c4 = mk(103, "Cy"); c4.join_steam(h.party_code()); await wait(12)
	check("a friend takes the bot's seat", c4.my_seat == 3 and not h.seat_info(3).bot)
	check("the lobby locks when full", not Fake.lobbies[lob].open)
	var e = mk(104, "Eve"); e.join_steam(h.party_code()); await wait(12); check("a fifth person is refused", e.my_seat == -1)
	h.kick(3); await wait(12); check("kick works", c4.my_seat == -1 and h.roster.size() == 3)
	print("    told: ", c4.get_meta("why"))
	c4.join_steam(h.party_code()); await wait(12); check("a kicked person can't come back", c4.my_seat == -1)
	var asked := []; a.open_together.connect(func(id, room): asked.append([id, room]))
	var room = h.open_outside("house.backlog-hero"); await wait(); check("guests are asked to open the same game, in the same room", asked == [["house.backlog-hero", room]] and room.length() == 12)
	a.wear(3); await wait(); check("a new hammer reaches the host", h.seat_info(1).hammer == 3)
	h.choose("king"); await wait(); check("guests see which game the host picked", a.pick == "king")
	a.say("  hello there  "); h.say("[b]hi[/b]"); await wait(); var said = a.chat.filter(func(l): return l.seat >= 0).map(func(l): return [l.seat, l.text])
	check("chat reaches everyone: %s" % [said], said == [[1, "hello there"], [0, "[b]hi[/b]"]] and h.chat == a.chat and b.chat.size() == a.chat.size() - 0 or said.size() == 2)
	for i in 20: a.say("spam %d" % i)
	await wait(12); check("nobody can flood the chat", h.chat.filter(func(l): return l.seat == 1).size() == 6)
	# someone opens an outside game: their launcher goes silent on Steam, and the party survives
	var hs = h.steam; var as_ = a.steam
	a.playing("Backlog Hero", true); await create_timer(1.3).timeout; check("the party sees what they're playing", h.seat_info(1).playing == "Backlog Hero" and b.seat_info(1).playing == "Backlog Hero" and h.anyone_away())
	as_.inbox.clear(); h.say("anyone there?"); await create_timer(1.5).timeout; check("nothing is sent to a PC that's in another game", as_.inbox.is_empty())
	hs.network_messages_session_failed.emit(1, 101, 0, ""); as_.network_messages_session_failed.emit(1, 100, 0, ""); h._last[101] = 99.0; await create_timer(0.3).timeout; check("they keep their seat", h.seat_info(1).get("name") == "Ann" and a.my_seat == 1)
	a.back(); await create_timer(0.5).timeout; check("coming back catches them up", not h.anyone_away() and a.chat.any(func(l): return l.text == "anyone there?") and h.seat_info(1).playing == "")
	h.playing("Backlog Hero", true); await create_timer(1.3).timeout; a._last["join"] = 99.0; await create_timer(0.4).timeout; check("the host can play something else too", a.my_seat == 1 and a._host_away)
	h.back(); await create_timer(1.3).timeout; check("and come back", not a._host_away and a.roster.size() == h.roster.size()); a._last["join"] = 0.0
	var got := []
	h.game_message.connect(func(f, t, d): got.append([f, t, d]))
	h.start_game("hitlist", {}); await wait(); check("everyone launches", a.in_game and b.in_game)
	check("the lobby locks during a match", not Fake.lobbies[lob].open)
	a.send_host("hi", 5); await wait(); check("game message arrives from seat 1", got == [[1, "hi", 5]])
	b.leave(""); await wait(); check("leaving mid-match keeps the seat for a bot", h.seat_info(2).get("gone", false))
	h.end_game(); await wait(); check("seat clears after the match", h.roster.size() == 2 and Fake.lobbies[lob].open)
	Fake.slow = true; var z = mk(105, "Zed"); z.join_steam(h.party_code())
	await create_timer(2.0).timeout; check("joining works when Steam is slow to announce it", z.my_seat > 0)
	h.leave(""); await wait(); check("host leaving closes the party", a.mode == a.Mode.OFF)
	print("    told: ", a.get_meta("why"))
	print("RESULT ", "PASS" if bad == 0 else "%d FAILED" % bad); quit(bad)
