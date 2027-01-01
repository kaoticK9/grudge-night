extends RefCounted
## Stand-in for the Steam plugin with the same function names and argument counts, so the
## Steam connection code can be tested without Steam. All fakes share one "cloud".
signal lobby_created(connect: int, lobby_id: int)
signal lobby_joined(lobby: int, permissions: int, locked: bool, response: int)
signal lobby_chat_update(lobby_id: int, changed_id: int, making_change_id: int, chat_state: int)
signal network_messages_session_request(remote_steam_id: int)
signal network_messages_session_failed(reason: int, remote_steam_id: int, connection_state: int, debug_message: String)
signal join_requested(lobby_id: int, steam_id: int)
signal lobby_invite(inviter: int, lobby: int, game: int)
static var users := {}
static var lobbies := {}
static var slow := false # Steam tells the host about new members late
static var next := 0x0186000000012345
var id: int
var inbox := []
var ok := {}
func _init(i): id = i; users[i] = self
func getSteamID() -> int: return id
func initRelayNetworkAccess(): pass
func run_callbacks(): pass
func createLobby(type: int, mx: int):
	next += 77
	lobbies[next] = {"owner": id, "members": [id], "max": mx, "open": true, "type": type}
	lobby_created.emit.call_deferred(1, next)
	lobby_joined.emit.call_deferred(next, 0, false, 1)
func setLobbyJoinable(l: int, o: bool) -> bool: lobbies[l].open = o; return true
func joinLobby(l: int):
	if not lobbies.has(l): lobby_joined.emit.call_deferred(l, 0, false, 2); return
	var L = lobbies[l]
	if not L.open: lobby_joined.emit.call_deferred(l, 0, false, 3); return
	if L.members.size() >= L.max: lobby_joined.emit.call_deferred(l, 0, false, 4); return
	var others = L.members.duplicate()
	if slow:
		Engine.get_main_loop().create_timer(0.3).timeout.connect(func():
			L.members.append(id)
			for m in others: users[m].lobby_chat_update.emit(l, id, id, 1))
	else:
		L.members.append(id)
		for m in others: users[m].lobby_chat_update.emit.call_deferred(l, id, id, 1)
	lobby_joined.emit.call_deferred(l, 0, false, 1)
func leaveLobby(l: int):
	if not lobbies.has(l): return
	lobbies[l].members.erase(id)
	for m in lobbies[l].members: users[m].lobby_chat_update.emit.call_deferred(l, id, id, 2)
func getLobbyOwner(l: int) -> int: return lobbies[l].owner
func getNumLobbyMembers(l: int) -> int: return lobbies[l].members.size()
func getLobbyMemberByIndex(l: int, i: int) -> int: return lobbies[l].members[i]
func acceptSessionWithUser(o: int) -> bool: ok[o] = true; return true
func closeSessionWithUser(o: int) -> bool: ok.erase(o); return true
func sendMessageToUser(to: int, data: PackedByteArray, _flags: int, _ch: int) -> int:
	ok[to] = true
	var u = users[to]
	if not u.ok.has(id): u.network_messages_session_request.emit(id)
	if u.ok.has(id): u.inbox.append({"payload": data})
	return 1
func receiveMessagesOnChannel(_c: int, n: int) -> Array:
	var o = inbox.slice(0, n); inbox = inbox.slice(n); return o
func getPersonaName() -> String: return "Riley"
signal avatar_loaded(id: int, size: int, data: Array)
const PEOPLE := [["Moth", 1, 480], ["Gravy", 1, 440], ["Biscuit", 1, 0], ["Sock Wizard", 3, 0], ["Pepper", 1, 0]]
func getFriendCount(_f: int) -> int: return PEOPLE.size()
func getFriendByIndex(i: int, _f: int) -> int: return 900 + i
func getFriendPersonaState(i: int) -> int: return PEOPLE[i - 900][1]
func getFriendPersonaName(i: int) -> String: return PEOPLE[i - 900][0]
func getFriendGamePlayed(i: int) -> Dictionary: return {"id": PEOPLE[i - 900][2]} if PEOPLE[i - 900][2] else {}
func getPlayerAvatar(_s: int, i: int) -> void:
	if i % 2: return
	var d := []
	for p in 64 * 64: d.append_array([60 + (i * 37) % 180, 90 + (p % 64), 160, 255])
	avatar_loaded.emit.call_deferred(i, 64, d)
