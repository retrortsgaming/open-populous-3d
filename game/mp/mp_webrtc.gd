extends "res://mp/mp_transport.gd"

# Stage 2 Transport: Online Room & NAT Traversal.
# Supports:
#   1) WebRTC P2P DataChannel via WebSocket room-code signaling (STUN/ICE).
#   2) Automatic WebSocket Room Relay fallback when native WebRTC is absent
#      on desktop builds or blocked by symmetric NATs.
#   3) Serverless Manual P2P SDP Offer/Answer token copy-paste mode.

const DEFAULT_SIGNALING_URL: String = "ws://127.0.0.1:8765"
const P2P_FALLBACK_TIMEOUT_MS: int = 6000
const DEFAULT_STUN_SERVERS: Array = [
	"stun:stun.l.google.com:19302",
	"stun:stun1.l.google.com:19302"
]

signal manual_token_ready(token: String)

var ws: WebSocketPeer = null
var rtc: Object = null # WebRTCPeerConnection when available
var dc_reliable: Object = null # WebRTCDataChannel
var dc_unreliable: Object = null # WebRTCDataChannel

var signaling_url: String = DEFAULT_SIGNALING_URL
var room_code: String = ""
var use_relay_fallback: bool = false
var manual_mode: bool = false
var _ws_opened: bool = false
var _joined_room: bool = false
var _rtc_available: bool = false
var _local_sdp: Dictionary = {}
var _local_candidates: Array = []
var _manual_token_emitted: bool = false
var _manual_gather_ticks: int = 0
var _rtc_started_ms: int = 0

func _init() -> void:
	_rtc_available = _probe_webrtc()

static func _probe_webrtc() -> bool:
	if OS.has_feature("web"):
		return true
	if !ClassDB.class_exists("WebRTCPeerConnection") or !ClassDB.can_instantiate("WebRTCPeerConnection"):
		return false
	# On desktop, native WebRTC requires the webrtc-native GDExtension.
	# Without it, create_data_channel returns null and we automatically use
	# the built-in WebSocket Room Relay over the same signaling server.
	var has_ext := false
	for ext in GDExtensionManager.get_loaded_extensions():
		if str(ext).to_lower().contains("webrtc"):
			has_ext = true
			break
	if !has_ext:
		return false
	var test: Object = ClassDB.instantiate("WebRTCPeerConnection")
	if test == null:
		return false
	var dc: Object = test.create_data_channel("probe")
	test.close()
	return dc != null

func has_native_webrtc() -> bool:
	return _rtc_available

func get_transport_name() -> String:
	if manual_mode:
		return "WebRTC P2P (Direct Code)"
	if use_relay_fallback or !_rtc_available:
		return "Online Room (WebSocket Relay)"
	return "Online Room (WebRTC P2P)"

static func generate_room_code() -> String:
	const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var out := ""
	for i in 4:
		out += ALPHABET[rng.randi_range(0, ALPHABET.length() - 1)]
	return out

# --- Mode A: WebSocket Room Code Signaling (+ WebRTC or Relay) ---------------

func host_room(url: String = DEFAULT_SIGNALING_URL, code: String = "") -> Error:
	close()
	_host = true
	manual_mode = false
	signaling_url = url.strip_edges()
	if signaling_url == "":
		signaling_url = DEFAULT_SIGNALING_URL
	room_code = code.strip_edges().to_upper()
	if room_code == "":
		room_code = generate_room_code()
	use_relay_fallback = !_rtc_available
	return _connect_signaling()

func join_room(url: String, code: String) -> Error:
	close()
	_host = false
	manual_mode = false
	signaling_url = url.strip_edges()
	if signaling_url == "":
		signaling_url = DEFAULT_SIGNALING_URL
	room_code = code.strip_edges().to_upper()
	if room_code == "":
		status_changed.emit("error", "Enter a room code to join.")
		return ERR_INVALID_PARAMETER
	use_relay_fallback = !_rtc_available
	return _connect_signaling()

func _connect_signaling() -> Error:
	ws = WebSocketPeer.new()
	ws.outbound_buffer_size = 1024 * 1024
	ws.inbound_buffer_size = 1024 * 1024
	var err := ws.connect_to_url(signaling_url)
	if err != OK:
		ws = null
		status_changed.emit("error", "Signaling connection failed (%d)." % err)
		return err
	_ws_opened = false
	_joined_room = false
	status_changed.emit("connecting", "Connecting to room %s..." % room_code)
	return OK

# --- Mode B: Serverless Manual Copy-Paste SDP P2P ----------------------------

func host_manual_p2p() -> Error:
	close()
	if !_rtc_available:
		status_changed.emit("error", "Native WebRTC plugin not installed. Use Online Room or LAN (ENet).")
		return ERR_UNAVAILABLE
	_host = true
	manual_mode = true
	use_relay_fallback = false
	_setup_rtc(true)
	status_changed.emit("gathering", "Generating P2P invite code...")
	return OK

func join_manual_p2p(offer_token: String) -> Error:
	close()
	if !_rtc_available:
		status_changed.emit("error", "Native WebRTC plugin not installed. Use Online Room or LAN (ENet).")
		return ERR_UNAVAILABLE
	var payload := decode_manual_token(offer_token)
	if payload.is_empty() or !payload.has("sdp"):
		status_changed.emit("error", "Invalid P2P invite code.")
		return ERR_INVALID_PARAMETER
	_host = false
	manual_mode = true
	use_relay_fallback = false
	_setup_rtc(false)
	rtc.set_remote_description(payload.get("type", "offer"), payload.sdp)
	for cand in payload.get("ice", []):
		if cand is Dictionary:
			rtc.add_ice_candidate(cand.get("m", ""), int(cand.get("i", 0)), cand.get("c", ""))
	status_changed.emit("gathering", "Generating P2P response code...")
	return OK

func accept_manual_answer(answer_token: String) -> Error:
	if rtc == null or !_host or !manual_mode:
		return ERR_UNCONFIGURED
	var payload := decode_manual_token(answer_token)
	if payload.is_empty() or !payload.has("sdp"):
		status_changed.emit("error", "Invalid P2P response code.")
		return ERR_INVALID_PARAMETER
	rtc.set_remote_description(payload.get("type", "answer"), payload.sdp)
	for cand in payload.get("ice", []):
		if cand is Dictionary:
			rtc.add_ice_candidate(cand.get("m", ""), int(cand.get("i", 0)), cand.get("c", ""))
	status_changed.emit("connecting", "Connecting P2P...")
	return OK

static func encode_manual_token(payload: Dictionary) -> String:
	var raw := JSON.stringify(payload).to_utf8_buffer()
	var comp := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	var header := PackedByteArray()
	header.resize(4)
	header.encode_u32(0, raw.size())
	var buf := PackedByteArray()
	buf.append_array(header)
	buf.append_array(comp)
	return "OP3D-" + Marshalls.raw_to_base64(buf)

static func decode_manual_token(token: String) -> Dictionary:
	var clean := token.strip_edges()
	if clean.begins_with("OP3D-"):
		clean = clean.substr(5)
	var buf := Marshalls.base64_to_raw(clean)
	if buf.size() < 5:
		return {}
	var orig_size := buf.decode_u32(0)
	if orig_size <= 0 or orig_size > 262144:
		return {}
	var raw := buf.slice(4).decompress(orig_size, FileAccess.COMPRESSION_DEFLATE)
	if raw.is_empty():
		return {}
	var parsed = JSON.parse_string(raw.get_string_from_utf8())
	return parsed if parsed is Dictionary else {}

# --- WebRTC Setup ------------------------------------------------------------

func _setup_rtc(create_offer: bool) -> void:
	if !_rtc_available:
		return
	if dc_reliable != null:
		dc_reliable.close()
		dc_reliable = null
	if dc_unreliable != null:
		dc_unreliable.close()
		dc_unreliable = null
	if rtc != null:
		rtc.close()
		rtc = null
	rtc = ClassDB.instantiate("WebRTCPeerConnection")
	rtc.initialize({"iceServers": [{"urls": DEFAULT_STUN_SERVERS}]})
	rtc.session_description_created.connect(_on_sdp_created)
	rtc.ice_candidate_created.connect(_on_ice_created)
	dc_reliable = rtc.create_data_channel("reliable", {"ordered": true, "negotiated": true, "id": 1})
	dc_unreliable = rtc.create_data_channel("unreliable", {"ordered": false, "maxRetransmits": 0, "negotiated": true, "id": 2})
	_local_sdp = {}
	_local_candidates = []
	_manual_token_emitted = false
	_manual_gather_ticks = 0
	if create_offer:
		rtc.create_offer()

func _on_sdp_created(type: String, sdp: String) -> void:
	if rtc == null:
		return
	rtc.set_local_description(type, sdp)
	_local_sdp = {"type": type, "sdp": sdp}
	if !manual_mode and ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws_send_json({"type": "signal", "room": room_code, "kind": "sdp", "sdp_type": type, "sdp": sdp})

func _on_ice_created(media: String, index: int, cand: String) -> void:
	if cand == "":
		return
	_local_candidates.append({"m": media, "i": index, "c": cand})
	if !manual_mode and ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws_send_json({"type": "signal", "room": room_code, "kind": "ice", "m": media, "i": index, "c": cand})

# --- Signaling Messages ------------------------------------------------------

func _ws_send_json(obj: Dictionary) -> void:
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(obj))

func _handle_ws_text(text: String) -> void:
	var msg = JSON.parse_string(text)
	if !(msg is Dictionary):
		return
	var kind: String = str(msg.get("type", ""))
	match kind:
		"joined":
			_joined_room = true
			if _host:
				status_changed.emit("listening", "Room %s ready. Share this code with your opponent." % room_code)
			else:
				status_changed.emit("connecting", "Joined room %s. Handshaking..." % room_code)
		"peer_joined":
			_remote_peer_id = 2 if _host else 1
			var negotiated_mode: String = str(msg.get("mode", "relay" if use_relay_fallback else "webrtc"))
			use_relay_fallback = (negotiated_mode == "relay") or !_rtc_available
			if use_relay_fallback:
				_connected = true
				status_changed.emit("connected", "Connected via Room %s (Relay)." % room_code)
				peer_connected.emit(_remote_peer_id)
			else:
				_rtc_started_ms = Time.get_ticks_msec()
				status_changed.emit("connecting", "Opponent found in %s. Negotiating P2P..." % room_code)
				_setup_rtc(_host)
		"fallback_relay":
			if !use_relay_fallback and !manual_mode:
				_switch_to_relay("Peer requested Relay fallback.")
		"peer_left":
			if _connected:
				_connected = false
				var old_id := _remote_peer_id
				_remote_peer_id = 0
				status_changed.emit("disconnected", "Opponent left room %s." % room_code)
				peer_disconnected.emit(old_id)
		"signal":
			if use_relay_fallback:
				return
			if rtc == null:
				_setup_rtc(false)
			var skind: String = str(msg.get("kind", ""))
			if skind == "sdp":
				rtc.set_remote_description(str(msg.get("sdp_type", "")), str(msg.get("sdp", "")))
			elif skind == "ice":
				rtc.add_ice_candidate(str(msg.get("m", "")), int(msg.get("i", 0)), str(msg.get("c", "")))
		"error":
			status_changed.emit("error", str(msg.get("message", "Signaling error.")))

# --- Poll & Send -------------------------------------------------------------

func poll() -> void:
	if ws != null:
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			if !_ws_opened:
				_ws_opened = true
				_ws_send_json({
					"type": "join",
					"room": room_code,
					"role": "host" if _host else "guest",
					"webrtc": _rtc_available,
					"relay": use_relay_fallback
				})
			while ws != null and ws.get_available_packet_count() > 0:
				var pkt := ws.get_packet()
				if ws.was_string_packet():
					_handle_ws_text(pkt.get_string_from_utf8())
				elif _connected and use_relay_fallback and pkt.size() > 0:
					packet_received.emit(_remote_peer_id, pkt)
		elif st == WebSocketPeer.STATE_CLOSED:
			var was_conn := _connected
			var old_id := _remote_peer_id
			ws = null
			if was_conn and use_relay_fallback:
				_connected = false
				_remote_peer_id = 0
				status_changed.emit("disconnected", "Signaling server disconnected.")
				peer_disconnected.emit(old_id)
			elif !_connected:
				status_changed.emit("error", "Could not reach signaling server at %s." % signaling_url)

	if rtc != null:
		rtc.poll()
		if !manual_mode and !_connected and !use_relay_fallback and _rtc_started_ms > 0 and Time.get_ticks_msec() - _rtc_started_ms >= P2P_FALLBACK_TIMEOUT_MS:
			_ws_send_json({"type": "fallback_relay", "room": room_code})
			_switch_to_relay("P2P timed out; switched to Room Relay.")
			return
		if manual_mode and !_manual_token_emitted and !_local_sdp.is_empty():
			_manual_gather_ticks += 1
			# Wait ~0.6s for ICE candidates to gather before emitting compact token.
			if _manual_gather_ticks >= 25 or _local_candidates.size() >= 3:
				_manual_token_emitted = true
				var token := encode_manual_token({
					"type": _local_sdp.type,
					"sdp": _local_sdp.sdp,
					"ice": _local_candidates
				})
				status_changed.emit("token_ready", "Copy and send this code to your opponent.")
				manual_token_ready.emit(token)
		if dc_reliable != null:
			dc_reliable.poll()
			var rstate: int = dc_reliable.get_ready_state()
			if rstate == 1 and !_connected: # STATE_OPEN == 1
				_connected = true
				_remote_peer_id = 2 if _host else 1
				status_changed.emit("connected", "Connected via WebRTC P2P!")
				peer_connected.emit(_remote_peer_id)
			elif rstate == 3 and _connected: # STATE_CLOSED == 3
				_connected = false
				var old := _remote_peer_id
				_remote_peer_id = 0
				status_changed.emit("disconnected", "WebRTC P2P connection closed.")
				peer_disconnected.emit(old)
			while dc_reliable != null and dc_reliable.get_available_packet_count() > 0:
				var pkt: PackedByteArray = dc_reliable.get_packet()
				if pkt.size() > 0:
					packet_received.emit(_remote_peer_id, pkt)
		if dc_unreliable != null:
			dc_unreliable.poll()
			while dc_unreliable != null and dc_unreliable.get_available_packet_count() > 0:
				var pkt2: PackedByteArray = dc_unreliable.get_packet()
				if pkt2.size() > 0:
					packet_received.emit(_remote_peer_id, pkt2)

func _switch_to_relay(reason: String) -> void:
	if dc_reliable != null:
		dc_reliable.close()
		dc_reliable = null
	if dc_unreliable != null:
		dc_unreliable.close()
		dc_unreliable = null
	if rtc != null:
		rtc.close()
		rtc = null
	use_relay_fallback = true
	_rtc_started_ms = 0
	if !_connected and ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_connected = true
		_remote_peer_id = 2 if _host else 1
		status_changed.emit("connected", "%s (Room %s)" % [reason, room_code])
		peer_connected.emit(_remote_peer_id)

func send_reliable(data: PackedByteArray, _target_peer: int = 0) -> Error:
	if !_connected:
		return ERR_UNCONFIGURED
	if !use_relay_fallback and dc_reliable != null and dc_reliable.get_ready_state() == 1:
		return dc_reliable.put_packet(data)
	if use_relay_fallback and ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		return ws.send(data, WebSocketPeer.WRITE_MODE_BINARY)
	return ERR_UNAVAILABLE

func send_unreliable(data: PackedByteArray, _target_peer: int = 0) -> Error:
	if !_connected:
		return ERR_UNCONFIGURED
	if !use_relay_fallback and dc_unreliable != null and dc_unreliable.get_ready_state() == 1:
		return dc_unreliable.put_packet(data)
	return send_reliable(data, _target_peer)

func reject_peer(_peer_id: int) -> void:
	if dc_reliable != null:
		dc_reliable.close()
		dc_reliable = null
	if dc_unreliable != null:
		dc_unreliable.close()
		dc_unreliable = null
	if rtc != null:
		rtc.close()
		rtc = null
	_connected = false
	_remote_peer_id = 0
	if _host:
		status_changed.emit("listening", "Rejected incompatible peer. Waiting for opponent...")

func close() -> void:
	if dc_reliable != null:
		dc_reliable.close()
		dc_reliable = null
	if dc_unreliable != null:
		dc_unreliable.close()
		dc_unreliable = null
	if rtc != null:
		rtc.close()
		rtc = null
	if ws != null:
		ws.close()
		ws = null
	_ws_opened = false
	_joined_room = false
	_manual_token_emitted = false
	_manual_gather_ticks = 0
	_local_sdp = {}
	_local_candidates = []
	super.close()
