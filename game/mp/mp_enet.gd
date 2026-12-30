extends "res://mp/mp_transport.gd"

# Stage 1 Transport: Godot built-in ENetMultiplayerPeer (UDP).
# Zero external dependencies. Works for localhost (127.0.0.1), LAN, and VPN.

const DEFAULT_PORT: int = 7777
var enet: ENetMultiplayerPeer = null
var _last_status: int = MultiplayerPeer.CONNECTION_DISCONNECTED

func get_transport_name() -> String:
	return "ENet (LAN / Direct IP)"

func host(port: int = DEFAULT_PORT) -> Error:
	close()
	enet = ENetMultiplayerPeer.new()
	var err := enet.create_server(port, 2)
	if err != OK:
		enet = null
		status_changed.emit("error", "Could not open UDP port %d (error %d)." % [port, err])
		return err
	_host = true
	_connected = false
	_remote_peer_id = 0
	_last_status = enet.get_connection_status()
	enet.peer_connected.connect(_on_peer_connected)
	enet.peer_disconnected.connect(_on_peer_disconnected)
	status_changed.emit("listening", "Hosting on UDP port %d. Waiting for opponent..." % port)
	return OK

func join(address: String = "127.0.0.1", port: int = DEFAULT_PORT) -> Error:
	close()
	var clean_addr := address.strip_edges()
	if clean_addr == "":
		clean_addr = "127.0.0.1"
	enet = ENetMultiplayerPeer.new()
	var err := enet.create_client(clean_addr, port)
	if err != OK:
		enet = null
		status_changed.emit("error", "Could not connect to %s:%d (error %d)." % [clean_addr, port, err])
		return err
	_host = false
	_connected = false
	_remote_peer_id = 0
	_last_status = enet.get_connection_status()
	enet.peer_connected.connect(_on_peer_connected)
	enet.peer_disconnected.connect(_on_peer_disconnected)
	status_changed.emit("connecting", "Connecting to %s:%d..." % [clean_addr, port])
	return OK

func _on_peer_connected(id: int) -> void:
	_remote_peer_id = id
	_connected = true
	status_changed.emit("connected", "Connected (peer %d)." % id)
	peer_connected.emit(id)

func _on_peer_disconnected(id: int) -> void:
	if id == _remote_peer_id or !_host:
		_connected = false
		_remote_peer_id = 0
		status_changed.emit("disconnected", "Opponent disconnected.")
		peer_disconnected.emit(id)

func poll() -> void:
	if enet == null:
		return
	enet.poll()
	var st := enet.get_connection_status()
	if st != _last_status:
		_last_status = st
		if st == MultiplayerPeer.CONNECTION_DISCONNECTED and !_host:
			var was_conn := _connected
			close()
			if was_conn:
				peer_disconnected.emit(1)
			status_changed.emit("disconnected", "Connection closed or timed out.")
			return
	while enet != null and enet.get_available_packet_count() > 0:
		var sender := enet.get_packet_peer()
		var pkt := enet.get_packet()
		if pkt.size() > 0:
			packet_received.emit(sender, pkt)

func send_reliable(data: PackedByteArray, target_peer: int = 0) -> Error:
	if enet == null or !_connected:
		return ERR_UNCONFIGURED
	enet.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	enet.transfer_channel = 0
	enet.set_target_peer(target_peer if target_peer > 0 else (_remote_peer_id if _remote_peer_id > 0 else 0))
	return enet.put_packet(data)

func send_unreliable(data: PackedByteArray, target_peer: int = 0) -> Error:
	if enet == null or !_connected:
		return ERR_UNCONFIGURED
	enet.transfer_mode = MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	enet.transfer_channel = 1
	enet.set_target_peer(target_peer if target_peer > 0 else (_remote_peer_id if _remote_peer_id > 0 else 0))
	return enet.put_packet(data)

func reject_peer(peer_id: int) -> void:
	if enet != null and _host and peer_id > 0:
		enet.disconnect_peer(peer_id, false)
	if peer_id == _remote_peer_id or peer_id <= 0:
		_connected = false
		_remote_peer_id = 0
	if _host:
		status_changed.emit("listening", "Rejected incompatible peer. Waiting for opponent...")

func close() -> void:
	if enet != null:
		enet.close()
		enet = null
	_last_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	super.close()
