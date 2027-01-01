extends RefCounted
## Steam lobbies + Steam relay networking, through the Spacewar test app (480).
## Nobody needs to open ports: Steam relays the traffic.
## Joining is by invite code only. Steam's own invites are never listened to.
signal joined(handle: int)
signal left(handle: int)
signal packet(handle: int, bytes: PackedByteArray)
signal ready_to_talk()
signal failed(why: String)

const CHANNEL := 7
const SEND_UNRELIABLE := 0
const SEND_RELIABLE := 8
const AUTO_RESTART := 32
const LOBBY_INVISIBLE := 3 # not shown to friends; joinable by number
const MAX_IN_LOBBY := 8 # spare room, so a stranger on Spacewar can't block a seat
const Code = preload("res://core/invite_code.gd")

var steam: Object
var lobby := 0
var is_host := false
var me := 0
var owner_id := 0
var closed := false
var secret := ""
var _knocking := {} # people whose message arrived before Steam told us they joined

func _init(steam_api: Object) -> void:
	steam = steam_api
	me = steam.getSteamID()
	steam.lobby_created.connect(_on_created)
	steam.lobby_joined.connect(_on_joined)
	steam.lobby_chat_update.connect(_on_chat_update)
	steam.network_messages_session_request.connect(_on_request)
	steam.network_messages_session_failed.connect(_on_session_failed)

func host() -> void:
	is_host = true
	secret = Code.new_secret()
	steam.createLobby(LOBBY_INVISIBLE, MAX_IN_LOBBY)

func join(code: String) -> void:
	var c := Code.read(code)
	if c.is_empty():
		failed.emit.call_deferred("That code doesn't look right. It should look like K7QF-29XM-4RTB.")
		return
	secret = c.secret
	steam.joinLobby(c.lobby)

func _on_created(result: int, id: int) -> void:
	if closed or not is_host: return
	if result != 1:
		failed.emit("Steam couldn't create a lobby (code %d). Check you're online in Steam." % result)
		return
	lobby = id
	owner_id = me
	steam.setLobbyJoinable(id, true)
	ready_to_talk.emit()

func _on_joined(id: int, _perm: int, _locked: bool, response: int) -> void:
	if closed or is_host: return # hosts also get this for their own lobby
	if response != 1:
		var why: String = {2: "That party doesn't exist any more.", 4: "That party is full.",
			3: "Steam wouldn't let you join that party."}.get(response, "Steam couldn't join that party (code %d)." % response)
		failed.emit(why)
		return
	lobby = id
	owner_id = steam.getLobbyOwner(id)
	joined.emit(owner_id)
	ready_to_talk.emit()

func _on_chat_update(id: int, who: int, _by: int, state: int) -> void:
	if closed or id != lobby: return
	if state & 1: # they still have to say hello before they get a seat
		if _knocking.has(who): steam.acceptSessionWithUser(who)
		_knocking.erase(who)
		return
	if is_host or who == owner_id: left.emit(who)

func _member(id: int) -> bool:
	for i in steam.getNumLobbyMembers(lobby):
		if steam.getLobbyMemberByIndex(lobby, i) == id: return true
	return false

func _on_request(who: int) -> void:
	if closed or _quiet or lobby == 0: return
	if (is_host and _member(who)) or (not is_host and who == owner_id):
		steam.acceptSessionWithUser(who)
	elif is_host: _knocking[who] = true

## While quiet, a broken message session means nothing: only leaving the lobby counts.
var _quiet := false
var _calm_until := 0
func quiet(on: bool) -> void:
	_quiet = on; _calm_until = Time.get_ticks_msec() + 8000

func _on_session_failed(_reason: int, who: int, _state: int, _msg: String) -> void:
	if closed or _quiet or Time.get_ticks_msec() < _calm_until or dropped.has(who): return
	if is_host or who == owner_id: left.emit(who)

func poll() -> void:
	if closed: return
	while true:
		var got: Array = steam.receiveMessagesOnChannel(CHANNEL, 64)
		for m in got:
			var raw: PackedByteArray = m.get("payload", PackedByteArray())
			if raw.size() < 9: continue
			packet.emit(raw.decode_s64(0), raw.slice(8))
			if closed: return
		if got.size() < 64: break

func send(handle: int, bytes: PackedByteArray, reliable: bool) -> void:
	if closed: return
	var raw := PackedByteArray()
	raw.resize(8)
	raw.encode_s64(0, me)
	raw.append_array(bytes)
	dropped.erase(handle)
	steam.sendMessageToUser(handle, raw, (SEND_RELIABLE if reliable else SEND_UNRELIABLE) | AUTO_RESTART, CHANNEL)

func host_handle() -> int: return owner_id
var dropped := {} # sessions we closed ourselves
func drop(handle: int) -> void: dropped[handle] = true; steam.closeSessionWithUser(handle)
func code() -> String: return Code.make(lobby, secret)
func new_code() -> void: secret = Code.new_secret()
func set_open(open: bool) -> void:
	if is_host and lobby != 0: steam.setLobbyJoinable(lobby, open)

func close() -> void:
	if closed: return
	closed = true
	if lobby != 0:
		if is_host: steam.setLobbyJoinable(lobby, false)
		steam.leaveLobby(lobby)
	steam.lobby_created.disconnect(_on_created)
	steam.lobby_joined.disconnect(_on_joined)
	steam.lobby_chat_update.disconnect(_on_chat_update)
	steam.network_messages_session_request.disconnect(_on_request)
	steam.network_messages_session_failed.disconnect(_on_session_failed)
