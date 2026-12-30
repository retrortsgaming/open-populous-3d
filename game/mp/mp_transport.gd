extends RefCounted

# Abstract transport interface for OpenPopulous3D multiplayer.
# Lockstep and session logic talk only to this contract, so ENet (LAN/IP),
# WebRTC (P2P NAT traversal) and WebSocket Room Relay are interchangeable.

signal peer_connected(peer_id: int)
signal peer_disconnected(peer_id: int)
signal packet_received(peer_id: int, data: PackedByteArray)
signal status_changed(state: String, detail: String)

var _host: bool = false
var _connected: bool = false
var _remote_peer_id: int = 0

func is_host() -> bool:
	return _host

func is_connected_peer() -> bool:
	return _connected

func get_remote_peer_id() -> int:
	return _remote_peer_id

func get_transport_name() -> String:
	return "base"

func poll() -> void:
	pass

func send_reliable(_data: PackedByteArray, _target_peer: int = 0) -> Error:
	return ERR_UNAVAILABLE

func send_unreliable(_data: PackedByteArray, _target_peer: int = 0) -> Error:
	return ERR_UNAVAILABLE

func reject_peer(_peer_id: int) -> void:
	pass

func close() -> void:
	_host = false
	_connected = false
	_remote_peer_id = 0
