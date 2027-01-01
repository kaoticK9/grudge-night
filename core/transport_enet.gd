extends RefCounted
## Direct connection over your own network. Used for LAN play and for testing.
signal joined(handle: int)
signal left(handle: int)
signal packet(handle: int, bytes: PackedByteArray)
signal ready_to_talk()
signal failed(why: String)

const PORT := 27480
var peer := ENetMultiplayerPeer.new()
var is_host := false
var secret := ""

func host() -> void:
	is_host = true
	if peer.create_server(PORT, 6) != OK:
		failed.emit.call_deferred("Port %d is already in use. Is another copy hosting?" % PORT)
		return
	_wire()
	ready_to_talk.emit.call_deferred()

func join(address: String) -> void:
	if peer.create_client(address, PORT) != OK:
		failed.emit.call_deferred("That doesn't look like a valid address.")
		return
	_wire()

func _wire() -> void:
	peer.peer_connected.connect(func(id):
		joined.emit(id)
		if not is_host: ready_to_talk.emit())
	peer.peer_disconnected.connect(func(id): left.emit(id))

func poll() -> void:
	if peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED: return
	peer.poll()
	while peer.get_available_packet_count() > 0:
		var from := peer.get_packet_peer()
		packet.emit(from, peer.get_packet())
	if not is_host and peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		failed.emit("Couldn't reach that computer.")

func send(handle: int, bytes: PackedByteArray, reliable: bool) -> void:
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return
	if is_host and peer.host != null and not _has(handle): return
	peer.set_target_peer(handle)
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	peer.put_packet(bytes)

func _has(id: int) -> bool:
	var p := peer.get_peer(id)
	return p != null and p.get_state() == ENetPacketPeer.STATE_CONNECTED

func host_handle() -> int: return 1
func drop(handle: int) -> void:
	if _has(handle): peer.get_peer(handle).peer_disconnect_later()
func close() -> void:
	if peer.host != null: peer.host.flush()
	peer.close()
func set_open(_open: bool) -> void: pass
func quiet(_on: bool) -> void: pass
