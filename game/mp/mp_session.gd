extends RefCounted

# High-level Multiplayer Session & Lobby Coordinator for OpenPopulous3D.
# Bridges transport (ENet / WebRTC+Relay), protocol version negotiation,
# lobby state sync, out-of-band pause/resume, deterministic lockstep ticking,
# dynamic input delay, chat, rematch, ping monitoring, subsystem desync
# detection, reliable Host-to-Guest snapshot resync, and match reconnect.

const MpEnet = preload("res://mp/mp_enet.gd")
const MpWebRtc = preload("res://mp/mp_webrtc.gd")
const MpLockstep = preload("res://mp/mp_lockstep.gd")
const MpCommands = preload("res://mp/mp_commands.gd")

const PROTOCOL_VERSION: int = 3
const SNAPSHOT_VERSION: int = 3
const SIMULATION_VERSION: int = 3
const RESYNC_CHUNK_SIZE: int = 16384
const RESYNC_TIMEOUT_MS: int = 8000
const MAX_RESYNC_RETRIES: int = 2
const CONFIG_PATH: String = "user://mp.cfg"

signal lobby_updated()
signal status_updated(state: String, detail: String)
signal match_started()
signal match_ended(reason: String)
signal manual_token_updated(token: String)
signal chat_received(team: int, sender: String, text: String)
signal resync_state_changed(active: bool, detail: String)
signal countdown_updated(seconds_left: int)

var g # main.gd reference
var transport = null
var lockstep := MpLockstep.new()

var session_state: String = "idle" # idle, lobby, playing, disconnected
var status_text: String = "Not connected"
var status_kind: String = "idle"

# Lobby settings (authoritative on Host, mirrored to Guest)
var mode: String = "twin" # "twin" | "long"
var match_seed: int = 562
var host_team: int = 0 # 0 = Blue, 1 = Red
var input_delay: int = MpLockstep.DEFAULT_INPUT_DELAY
var auto_delay: bool = true
var local_ready: bool = false
var remote_ready: bool = false
var local_name: String = "Navigator"
var remote_name: String = ""
var last_ip: String = "127.0.0.1"
var last_port: int = MpEnet.DEFAULT_PORT
var last_signaling_url: String = MpWebRtc.DEFAULT_SIGNALING_URL

# 3-2-1 Start Countdown
var countdown_left: int = 0
var _countdown_next_ms: int = 0

# Chat log: Array of {team:int, sender:String, text:String, ts:int}
var chat_history: Array = []

# Runtime stats & dynamic delay
var ping_ms: int = 0
var _smooth_ping: float = 0.0
var _last_ping_ms: int = 0
var _last_delay_adjust_ms: int = 0
var _last_hash_sent: int = -1
var _synced_paused: bool = false
var opponent_disconnected: bool = false
var reconnect_count: int = 0
var _pending_rejoin_ready: bool = false

# Snapshot resync state
var resyncing: bool = false
var resync_failed: bool = false
var resync_failed_reason: String = ""
var resync_count: int = 0
var resync_failures: int = 0
var _resync_seq: int = 0
var _resync_snap_tick: int = -1
var _resync_started_ms: int = 0
var _resync_retries: int = 0
var _last_resync_ms: int = -20000
var _rx_resync_id: int = -1
var _rx_resync_total: int = 0
var _rx_resync_raw_size: int = 0
var _rx_resync_tick: int = 0
var _rx_resync_chunks: Array = []
var _rx_resync_got: int = 0

func _init(game) -> void:
	g = game
	match_seed = int(Time.get_ticks_usec() % 899999) + 100000
	load_prefs()
	lockstep.desync_detected.connect(_on_desync_detected)
	_init_world_ready_hook()

func _init_world_ready_hook() -> void:
	if g and g.has_signal("world_ready") and !g.world_ready.is_connected(_on_world_ready):
		g.world_ready.connect(_on_world_ready)

func _on_world_ready() -> void:
	if _pending_rejoin_ready and !is_host() and session_state == "playing":
		_pending_rejoin_ready = false
		resyncing = true
		_resync_started_ms = Time.get_ticks_msec()
		_send_packet({"m": "rejoin_ready"}, true)

func load_prefs() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	local_name = str(cfg.get_value("mp", "name", "Navigator")).strip_edges().substr(0, 20)
	if local_name == "":
		local_name = "Navigator"
	last_ip = str(cfg.get_value("mp", "ip", "127.0.0.1")).strip_edges()
	last_port = clampi(int(cfg.get_value("mp", "port", MpEnet.DEFAULT_PORT)), 1024, 65535)
	last_signaling_url = str(cfg.get_value("mp", "signaling_url", MpWebRtc.DEFAULT_SIGNALING_URL)).strip_edges()
	var m := str(cfg.get_value("mp", "mode", "twin"))
	if m in ["twin", "long"]:
		mode = m
	auto_delay = bool(cfg.get_value("mp", "auto_delay", true))
	input_delay = clampi(int(cfg.get_value("mp", "input_delay", MpLockstep.DEFAULT_INPUT_DELAY)), 2, 12)

func save_prefs() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("mp", "name", local_name)
	cfg.set_value("mp", "ip", last_ip)
	cfg.set_value("mp", "port", last_port)
	cfg.set_value("mp", "signaling_url", last_signaling_url)
	cfg.set_value("mp", "mode", mode)
	cfg.set_value("mp", "auto_delay", auto_delay)
	cfg.set_value("mp", "input_delay", input_delay)
	cfg.save(CONFIG_PATH)

func set_player_name(raw: String) -> void:
	var clean := raw.strip_edges().substr(0, 20)
	if clean == "":
		clean = "Navigator"
	if clean == local_name:
		return
	local_name = clean
	save_prefs()
	if is_connected_peer():
		_send_packet({"m": "name", "n": local_name}, true)
	lobby_updated.emit()

func _sfx(clip: String, vol: float = .45) -> void:
	if g and g.get("mixbus") and DisplayServer.get_name() != "headless":
		g.mixbus.fx(clip, vol)

func is_active() -> bool:
	return session_state == "playing"

func is_connected_peer() -> bool:
	return transport != null and transport.is_connected_peer()

func is_host() -> bool:
	return transport != null and transport.is_host()

func get_local_team() -> int:
	if transport == null:
		return 0
	return host_team if transport.is_host() else (1 - host_team)

func get_remote_team() -> int:
	return 1 - get_local_team()

# --- Transport Setup ---------------------------------------------------------

func _attach_transport(t) -> void:
	disconnect_session()
	transport = t
	transport.peer_connected.connect(_on_peer_connected)
	transport.peer_disconnected.connect(_on_peer_disconnected)
	transport.packet_received.connect(_on_packet_received)
	transport.status_changed.connect(_on_transport_status)
	if transport.has_signal("manual_token_ready"):
		transport.manual_token_ready.connect(func(tok: String): manual_token_updated.emit(tok))
	session_state = "lobby"
	local_ready = false
	remote_ready = false
	remote_name = ""
	opponent_disconnected = false
	chat_history.clear()
	lobby_updated.emit()

func host_enet(port: int = MpEnet.DEFAULT_PORT) -> Error:
	last_port = clampi(port, 1024, 65535)
	save_prefs()
	var t := MpEnet.new()
	_attach_transport(t)
	return t.host(last_port)

func join_enet(address: String = "127.0.0.1", port: int = MpEnet.DEFAULT_PORT) -> Error:
	last_ip = address.strip_edges() if address.strip_edges() != "" else "127.0.0.1"
	last_port = clampi(port, 1024, 65535)
	save_prefs()
	var t := MpEnet.new()
	_attach_transport(t)
	return t.join(last_ip, last_port)

func host_online_room(url: String, code: String = "") -> Error:
	if url.strip_edges() != "":
		last_signaling_url = url.strip_edges()
		save_prefs()
	var t := MpWebRtc.new()
	_attach_transport(t)
	return t.host_room(last_signaling_url, code)

func join_online_room(url: String, code: String) -> Error:
	if url.strip_edges() != "":
		last_signaling_url = url.strip_edges()
		save_prefs()
	var t := MpWebRtc.new()
	_attach_transport(t)
	return t.join_room(last_signaling_url, code)

func host_manual_p2p() -> Error:
	var t := MpWebRtc.new()
	_attach_transport(t)
	return t.host_manual_p2p()

func join_manual_p2p(offer_token: String) -> Error:
	var t := MpWebRtc.new()
	_attach_transport(t)
	return t.join_manual_p2p(offer_token)

func accept_manual_answer(answer_token: String) -> Error:
	if transport is MpWebRtc:
		return transport.accept_manual_answer(answer_token)
	return ERR_UNCONFIGURED

func disconnect_session() -> void:
	if transport != null:
		transport.close()
		transport = null
	session_state = "idle"
	status_kind = "idle"
	status_text = "Not connected"
	local_ready = false
	remote_ready = false
	remote_name = ""
	ping_ms = 0
	_smooth_ping = 0.0
	_synced_paused = false
	opponent_disconnected = false
	_pending_rejoin_ready = false
	resyncing = false
	resync_failed = false
	resync_failed_reason = ""
	_resync_snap_tick = -1
	_resync_started_ms = 0
	countdown_left = 0
	if g:
		g.mp_active = false
		g.local_team = 0
	lobby_updated.emit()
	status_updated.emit(status_kind, status_text)

# --- Out-of-Band Synced Pause & Resume (works while simulation is paused) ----

func request_toggle_pause() -> void:
	if session_state != "playing" or !is_connected_peer():
		return
	var want_paused := !_synced_paused
	if is_host():
		_apply_pause_state(want_paused, get_local_team())
		_send_packet({"m": "pause_state", "p": want_paused, "by": get_local_team()}, true)
	else:
		_send_packet({"m": "pause_req", "p": want_paused}, true)

func _apply_pause_state(paused: bool, by_side: int) -> void:
	_synced_paused = paused
	if g:
		var who := "Blue" if by_side == 0 else "Red"
		g.inform((who + " paused the match.") if _synced_paused else (who + " resumed the match."), 3.0)

# --- Lobby Controls ----------------------------------------------------------

func set_mode(new_mode: String) -> void:
	if !is_host() or new_mode not in ["twin", "long"]:
		return
	mode = new_mode
	save_prefs()
	_send_lobby_state()
	lobby_updated.emit()

func set_seed(new_seed: int) -> void:
	if !is_host():
		return
	match_seed = clampi(new_seed, 1, 999999)
	_send_lobby_state()
	lobby_updated.emit()

func randomize_seed() -> void:
	if !is_host():
		return
	match_seed = int((Time.get_ticks_usec() + randi()) % 899999) + 100000
	_send_lobby_state()
	lobby_updated.emit()

func swap_teams() -> void:
	if !is_host():
		return
	host_team = 1 - host_team
	_send_lobby_state()
	lobby_updated.emit()

func set_input_delay(delay: int) -> void:
	if !is_host():
		return
	input_delay = clampi(delay, 2, 12)
	save_prefs()
	_send_lobby_state()
	lobby_updated.emit()

func set_auto_delay(enabled: bool) -> void:
	if !is_host():
		return
	auto_delay = enabled
	save_prefs()
	_send_lobby_state()
	lobby_updated.emit()

func toggle_ready() -> void:
	if !is_connected_peer():
		return
	local_ready = !local_ready
	if !local_ready and countdown_left > 0:
		cancel_countdown()
	_sfx("click", .45)
	_send_packet({"m": "ready", "r": local_ready, "n": local_name}, true)
	lobby_updated.emit()

func can_start_match() -> bool:
	return is_host() and is_connected_peer() and local_ready and remote_ready and session_state == "lobby" and countdown_left == 0

func cancel_countdown() -> void:
	if countdown_left <= 0:
		return
	countdown_left = 0
	_send_packet({"m": "cd_cancel"}, true)
	countdown_updated.emit(0)
	lobby_updated.emit()

func host_start_match(immediate: bool = false) -> bool:
	if !can_start_match():
		return false
	if !immediate:
		countdown_left = 3
		_countdown_next_ms = Time.get_ticks_msec() + 1000
		_sfx("click", .55)
		_send_packet({"m": "cd", "s": 3}, true)
		countdown_updated.emit(3)
		lobby_updated.emit()
		return true
	return _host_commit_start()

func _host_commit_start() -> bool:
	if !is_host() or !is_connected_peer() or session_state != "lobby":
		return false
	countdown_left = 0
	var pkt := {
		"m": "start",
		"v": PROTOCOL_VERSION,
		"sv": SNAPSHOT_VERSION,
		"simv": SIMULATION_VERSION,
		"mode": mode,
		"seed": match_seed,
		"host_team": host_team,
		"delay": input_delay,
		"auto_delay": auto_delay
	}
	_send_packet(pkt, true)
	_sfx("capture", .48)
	_launch_match(mode, match_seed, host_team, input_delay, auto_delay)
	return true

func _launch_match(m: String, s: int, h_team: int, delay: int, auto_d: bool = true, is_rejoin: bool = false, initial_paused: bool = false) -> void:
	mode = m
	match_seed = s
	host_team = h_team
	input_delay = clampi(delay, 2, 12)
	auto_delay = auto_d
	session_state = "playing"
	_synced_paused = initial_paused
	opponent_disconnected = false
	_pending_rejoin_ready = is_rejoin
	resyncing = is_rejoin
	resync_failed = false
	resync_failed_reason = ""
	# Do NOT start the resync timeout clock until world_ready emits and rejoin_ready is sent
	# (otherwise slow world loading > 8s would trigger a premature timeout).
	_resync_started_ms = 0
	countdown_left = 0
	_last_hash_sent = -1
	var my_team := get_local_team()
	lockstep.reset(my_team, input_delay, 0, false)
	if g:
		g.mp_start_match(mode == "long", match_seed, my_team)
	match_started.emit()
	lobby_updated.emit()

# --- Chat & Rematch ----------------------------------------------------------

func send_chat(raw_text: String) -> void:
	var txt := raw_text.strip_edges().substr(0, 180)
	if txt == "":
		return
	var my_team := get_local_team()
	var who := local_name if local_name != "" else ("Blue" if my_team == 0 else "Red")
	_record_chat(my_team, who, txt)
	if is_connected_peer():
		_send_packet({"m": "chat", "s": my_team, "n": who, "txt": txt}, true)

func _record_chat(team: int, sender: String, text: String) -> void:
	chat_history.append({"team": team, "sender": sender, "text": text, "ts": Time.get_ticks_msec()})
	if chat_history.size() > 40:
		chat_history.pop_front()
	chat_received.emit(team, sender, text)

func request_rematch() -> void:
	if !is_connected_peer():
		return
	_send_packet({"m": "rematch"}, true)
	# Flush packet onto the wire before g.menu() blocks for globe rebuild.
	if transport != null:
		transport.poll()
	_enter_rematch_lobby()

func _enter_rematch_lobby() -> void:
	session_state = "lobby"
	local_ready = false
	remote_ready = false
	_synced_paused = false
	opponent_disconnected = false
	_pending_rejoin_ready = false
	resyncing = false
	resync_failed = false
	resync_failed_reason = ""
	_resync_snap_tick = -1
	_resync_started_ms = 0
	countdown_left = 0
	if g:
		g.mp_active = false
		if g.state != "menu":
			g.menu()
		if g.mp_lobby:
			g.mp_lobby.open_lobby()
	if is_host():
		randomize_seed()
	lobby_updated.emit()

# --- Snapshot Resync (Host -> Guest, unified outposts & abort safety) --------

func retry_resync() -> bool:
	if session_state != "playing" or !is_connected_peer():
		return false
	if is_host():
		resync_failed = false
		resync_failed_reason = ""
		_resync_retries = 0
		return host_trigger_resync(false)
	_send_packet({"m": "rs_req"}, true)
	return true

func host_trigger_resync(is_retry: bool = false) -> bool:
	if !is_host() or session_state != "playing" or !is_connected_peer() or g == null or !g.archive:
		return false
	if resyncing and !is_retry:
		return false
	if !is_retry:
		_resync_retries = 0
	resyncing = true
	resync_failed = false
	resync_failed_reason = ""
	_resync_seq += 1
	_resync_snap_tick = g.tick_count
	g.step_bank = 0.0
	_resync_started_ms = Time.get_ticks_msec()
	_last_resync_ms = _resync_started_ms
	resync_state_changed.emit(true, "Capturing snapshot...")
	var snap: Dictionary = g.archive.world_io.capture()
	var mp_state := {
		"sv": SNAPSHOT_VERSION,
		"simv": SIMULATION_VERSION,
		"tick": _resync_snap_tick,
		"paused": _synced_paused,
		"cmd_state": lockstep.pack_command_state(_resync_snap_tick),
		"team_mana": g.team_mana.duplicate(),
		"team_hp": g.team_hp.duplicate(),
		"team_respawn": g.team_respawn.duplicate(),
		"team_ready_time": g.team_ready_time.duplicate(true),
		"team_training": g.team_training.duplicate(true),
		"team_regen": g.team_regen.duplicate(),
		"team_limit": g.team_limit.duplicate(),
		"team_count": g.team_count.duplicate(),
		"team_hold": g.team_hold.duplicate(),
		"team_ranked": g.team_ranked.duplicate(),
		"leader_ids": [
			g.team_leader[0].id if g.team_leader[0] != null else 0,
			g.team_leader[1].id if g.team_leader[1] != null else 0
		],
		"incantations": [
			g.incantations[0].pack().duplicate(true) if g.incantations.size() > 0 and g.incantations[0] else {},
			g.incantations[1].pack().duplicate(true) if g.incantations.size() > 1 and g.incantations[1] else {}
		],
		"castings": [
			g.castings[0].pack().duplicate(true) if g.castings.size() > 0 and g.castings[0] else {},
			g.castings[1].pack().duplicate(true) if g.castings.size() > 1 and g.castings[1] else {}
		]
	}
	var payload := {"snap": snap, "mp": mp_state}
	var raw: PackedByteArray = var_to_bytes(payload)
	var comp: PackedByteArray = raw.compress(FileAccess.COMPRESSION_DEFLATE)
	var total := maxi(1, ceili(float(comp.size()) / float(RESYNC_CHUNK_SIZE)))
	if _send_packet({"m": "rs_begin", "id": _resync_seq, "n": total, "sz": raw.size(), "tick": _resync_snap_tick}, true) != OK:
		_abort_resync("Failed to send resync header.")
		return false
	for i in total:
		var start := i * RESYNC_CHUNK_SIZE
		var end := mini(comp.size(), start + RESYNC_CHUNK_SIZE)
		if _send_packet({"m": "rs_chunk", "id": _resync_seq, "i": i, "d": comp.slice(start, end)}, true) != OK:
			_abort_resync("Failed to send resync chunk %d/%d." % [i + 1, total])
			return false
	resync_state_changed.emit(true, "Sent resync (%d KB), waiting for peer..." % ceili(comp.size() / 1024.0))
	if g:
		g.inform("Resyncing match state...", 3.0)
	return true

func _abort_resync(reason: String, notify_peer: bool = true) -> void:
	resyncing = false
	resync_failed = true
	resync_failed_reason = reason
	_resync_started_ms = 0
	resync_failures += 1
	push_warning("MP RESYNC ABORTED (simulation halted): " + reason)
	if notify_peer and is_connected_peer():
		_send_packet({"m": "rs_abort", "reason": reason}, true)
	resync_state_changed.emit(false, "Resync failed: " + reason)
	if g:
		g.inform("Resync failed — simulation paused. Click Retry Resync or Leave.", 6.0)

func _apply_resync_payload(comp: PackedByteArray, raw_size: int, seq: int) -> void:
	if session_state != "playing" or g == null:
		resyncing = false
		return
	var raw := comp.decompress(raw_size, FileAccess.COMPRESSION_DEFLATE)
	if raw.is_empty():
		_send_packet({"m": "rs_fail", "id": seq, "reason": "Decompression failed"}, true)
		_abort_resync("Resync decompression failed.", false)
		return
	var payload = bytes_to_var(raw)
	if !(payload is Dictionary) or !payload.has("snap") or !payload.has("mp"):
		_send_packet({"m": "rs_fail", "id": seq, "reason": "Corrupt snapshot"}, true)
		_abort_resync("Invalid resync snapshot.", false)
		return
	var snap: Dictionary = payload.snap
	var mp: Dictionary = payload.mp
	if int(mp.get("sv", -1)) != SNAPSHOT_VERSION or int(mp.get("simv", -1)) != SIMULATION_VERSION:
		_send_packet({"m": "rs_fail", "id": seq, "reason": "Snapshot version mismatch"}, true)
		_abort_resync("Incompatible snapshot version.", false)
		return
	var my_team := get_local_team()
	var saved_focus: Vector2 = g.focus
	var saved_centre: Vector2 = g.centre
	var saved_zoom: float = g.zoom
	var saved_bearing: float = g.bearing

	g.mp_active = true
	g.local_team = my_team
	g.archive.reload_match(snap)
	var hydrated: bool = g.archive.world_io.hydrate(snap)
	if !hydrated:
		_send_packet({"m": "rs_fail", "id": seq, "reason": "world_io.hydrate returned false"}, true)
		_abort_resync("Failed to hydrate snapshot.", false)
		return
	g.mp_active = true
	g.local_team = my_team
	g.team_mana = mp.team_mana.duplicate()
	g.team_hp = mp.team_hp.duplicate()
	g.team_respawn = mp.team_respawn.duplicate()
	g.team_ready_time = mp.team_ready_time.duplicate(true)
	g.team_training = mp.team_training.duplicate(true)
	g.team_regen = mp.team_regen.duplicate()
	g.team_limit = mp.team_limit.duplicate()
	g.team_count = mp.team_count.duplicate()
	g.team_hold = mp.team_hold.duplicate()
	g.team_ranked = mp.team_ranked.duplicate()
	var lids: Array = mp.get("leader_ids", [0, 0])
	g.team_leader = [g.by_id(int(lids[0])) if int(lids[0]) > 0 else null, g.by_id(int(lids[1])) if int(lids[1]) > 0 else null]
	var incs: Array = mp.get("incantations", [{}, {}])
	for s_i in 2:
		if g.incantations.size() > s_i and g.incantations[s_i] != null:
			g.incantations[s_i].restore(incs[s_i])
	var casts: Array = mp.get("castings", [{}, {}])
	for s_i in 2:
		if g.castings.size() > s_i and g.castings[s_i] != null:
			g.castings[s_i].restore(casts[s_i])
	g.sync_local_aliases()
	g.focus = saved_focus
	g.centre = saved_centre
	g.zoom = saved_zoom
	g.bearing = saved_bearing
	g.camera_step(.01)

	var restored_tick: int = int(mp.tick)
	g.tick_count = restored_tick
	g.step_bank = 0.0
	_synced_paused = bool(mp.get("paused", false))
	var cmd_st: Dictionary = mp.get("cmd_state", {})
	lockstep.reset(my_team, input_delay, restored_tick, true, true, cmd_st)
	_last_hash_sent = restored_tick
	resyncing = false
	resync_failed = false
	resync_failed_reason = ""
	_resync_started_ms = 0
	resync_count += 1
	_send_packet({"m": "rs_ack", "id": seq, "tick": restored_tick}, true)
	resync_state_changed.emit(false, "Resynced at tick %d" % restored_tick)
	g.inform("Match resynced cleanly at tick %d." % restored_tick, 3.0)

# --- Commands & Lockstep Tick Driving ----------------------------------------

func submit_command(cmd: Dictionary) -> void:
	if session_state != "playing" or _synced_paused or resyncing or resync_failed or opponent_disconnected:
		return
	lockstep.queue_local_command(cmd)

func poll() -> void:
	if transport == null:
		return
	transport.poll()
	# transport may have been closed & cleared during packet handling (e.g. protocol mismatch).
	if transport == null:
		return
	var now := Time.get_ticks_msec()
	if resyncing and _resync_started_ms > 0 and now - _resync_started_ms >= RESYNC_TIMEOUT_MS:
		if is_host() and _resync_retries < MAX_RESYNC_RETRIES and is_connected_peer():
			_resync_retries += 1
			push_warning("MP RESYNC TIMEOUT — retrying (%d/%d)..." % [_resync_retries, MAX_RESYNC_RETRIES])
			host_trigger_resync(true)
		else:
			_abort_resync("Resync timed out.")
	if transport.is_connected_peer():
		if is_host() and session_state == "lobby" and countdown_left > 0 and now >= _countdown_next_ms:
			countdown_left -= 1
			if countdown_left > 0:
				_countdown_next_ms = now + 1000
				_sfx("click", .55)
				_send_packet({"m": "cd", "s": countdown_left}, true)
				countdown_updated.emit(countdown_left)
				lobby_updated.emit()
			else:
				_host_commit_start()
		if now - _last_ping_ms >= 1000:
			_last_ping_ms = now
			_send_packet({"m": "ping", "ts": now}, false)
		if is_host() and auto_delay and session_state == "playing" and !resyncing and !_synced_paused and _smooth_ping > 0.0 and now - _last_delay_adjust_ms >= 5000:
			var rec := MpLockstep.recommended_delay(roundi(_smooth_ping))
			if absi(rec - input_delay) >= 1 and (rec > input_delay or _smooth_ping < float(input_delay - 1) * 50.0 - 45.0):
				_last_delay_adjust_ms = now
				input_delay = rec
				lockstep.set_input_delay(rec)
				_send_packet({"m": "delay", "d": rec}, true)

func tick_drive(dt: float) -> void:
	if session_state != "playing" or g == null:
		return
	if _synced_paused or resyncing or resync_failed or opponent_disconnected:
		return
	g.frame_pace = lerpf(g.frame_pace, minf(dt, .1), .12)
	g.watch_pace(dt)
	g.step_bank = minf(g.step_bank + minf(dt, .15), .25)
	var before: int = g.tick_count
	var max_steps := 4
	while g.step_bank >= .025 and max_steps > 0 and g.state == "play" and !resyncing and !resync_failed and !_synced_paused and !opponent_disconnected:
		var turn_pkt := lockstep.build_local_turn(g.tick_count)
		if !turn_pkt.is_empty():
			_send_packet(turn_pkt, true)
		if !lockstep.can_advance(g.tick_count):
			g.step_bank = minf(g.step_bank, .05)
			break
		max_steps -= 1
		g.step_bank -= .025
		var turn_data := lockstep.consume_turn(g.tick_count)
		MpCommands.execute_turn(g, turn_data)
		if g.state != "play" or resyncing or resync_failed or _synced_paused or opponent_disconnected:
			g.step_bank = 0.0
			break
		g.sim(.025)
		if g.tick_count > 0 and g.tick_count % MpLockstep.HASH_INTERVAL == 0 and g.tick_count != _last_hash_sent:
			_last_hash_sent = g.tick_count
			var hashes := MpLockstep.compute_subsystem_hashes(g)
			lockstep.record_local_hash(g.tick_count, hashes)
			_send_packet({"m": "hash", "k": g.tick_count, "h": hashes}, true)
			if resyncing or resync_failed or _synced_paused or opponent_disconnected:
				g.step_bank = 0.0
				break
	if !resyncing and !resync_failed and !_synced_paused and !opponent_disconnected:
		var extra_pkt := lockstep.build_local_turn(g.tick_count)
		if !extra_pkt.is_empty():
			_send_packet(extra_pkt, true)
	g.calm = g.tick_count == before
	if g.world and g.world.stale:
		g.world.dress()
	if g.state == "play" and g.combat and g.combat.army and g.Looks.on("smooth_walk"):
		g.combat.army.glide(clampf(g.step_bank * 40.0, 0.0, 1.0))

# --- Packet Serialization & Dispatch -----------------------------------------

func _send_packet(dict: Dictionary, reliable: bool) -> Error:
	if transport == null or !transport.is_connected_peer():
		return ERR_UNCONFIGURED
	var bytes := var_to_bytes(dict)
	if reliable:
		return transport.send_reliable(bytes)
	return transport.send_unreliable(bytes)

func _send_lobby_state() -> void:
	if !is_host() or !is_connected_peer():
		return
	_send_packet({
		"m": "lobby",
		"v": PROTOCOL_VERSION,
		"sv": SNAPSHOT_VERSION,
		"simv": SIMULATION_VERSION,
		"mode": mode,
		"seed": match_seed,
		"host_team": host_team,
		"delay": input_delay,
		"auto_delay": auto_delay,
		"ready": local_ready,
		"name": local_name
	}, true)

func _on_peer_connected(_peer_id: int) -> void:
	countdown_left = 0
	_sfx("ready", .45)
	if is_host() and session_state == "playing" and opponent_disconnected:
		# Wait for Guest's "hello" packet so protocol version is verified once before sending "rejoin".
		opponent_disconnected = false
		reconnect_count += 1
		if g:
			g.inform("Opponent reconnected! Verifying handshake...", 4.0)
		lobby_updated.emit()
		return
	local_ready = false
	remote_ready = false
	if is_host():
		_send_lobby_state()
	else:
		_send_packet({"m": "hello", "v": PROTOCOL_VERSION, "sv": SNAPSHOT_VERSION, "simv": SIMULATION_VERSION, "name": local_name}, true)
	lobby_updated.emit()

func _on_peer_disconnected(_peer_id: int) -> void:
	remote_ready = false
	resyncing = false
	if session_state == "playing":
		if is_host():
			opponent_disconnected = true
			if g:
				g.inform("Opponent disconnected — waiting for reconnect (or click Leave).", 8.0)
		else:
			session_state = "disconnected"
			if g:
				g.inform("Disconnected from Host.", 6.0)
			match_ended.emit("Disconnected from Host. You can rejoin the same IP/Room if Host is still waiting.")
	lobby_updated.emit()

func _on_transport_status(state: String, detail: String) -> void:
	status_kind = state
	status_text = detail
	status_updated.emit(state, detail)
	lobby_updated.emit()

func _on_desync_detected(tick: int, local_h: int, remote_h: int, subsystems: Array) -> void:
	var sub_str := ",".join(subsystems) if !subsystems.is_empty() else "unknown"
	push_warning("MP DESYNC at tick %d [%s]: local=%d remote=%d" % [tick, sub_str, local_h, remote_h])
	if g:
		g.inform("Sync mismatch at tick %d (%s) — resyncing..." % [tick, sub_str], 4.0)
	if is_host() and Time.get_ticks_msec() - _last_resync_ms >= 10000:
		host_trigger_resync()

func _check_protocol(msg: Dictionary, peer_id: int = 0) -> bool:
	var v: int = int(msg.get("v", -1))
	var sv: int = int(msg.get("sv", -1))
	var simv: int = int(msg.get("simv", -1))
	var ok: bool = msg.has("v") and v == PROTOCOL_VERSION and msg.has("sv") and sv == SNAPSHOT_VERSION and msg.has("simv") and simv == SIMULATION_VERSION
	if !ok:
		var err_msg := "Protocol version mismatch (local v%d/s%d/sim%d vs peer %s/%s/%s)." % [
			PROTOCOL_VERSION, SNAPSHOT_VERSION, SIMULATION_VERSION,
			("v%d" % v) if msg.has("v") else "missing",
			("s%d" % sv) if msg.has("sv") else "missing",
			("sim%d" % simv) if msg.has("simv") else "missing"
		]
		# If Host is already in an active match (waiting for opponent to reconnect),
		# reject ONLY the incompatible peer and keep Host's match & waiting state intact!
		if is_host() and session_state == "playing":
			if transport != null and transport.is_connected_peer():
				_send_packet({"m": "proto_err", "v": PROTOCOL_VERSION, "reason": err_msg}, true)
				transport.poll()
			if transport != null:
				transport.reject_peer(peer_id)
			opponent_disconnected = true
			resyncing = false
			if g:
				g.inform("Rejected peer: " + err_msg, 5.0)
			lobby_updated.emit()
			return false
		disconnect_session()
		status_kind = "error"
		status_text = err_msg
		status_updated.emit(status_kind, status_text)
		lobby_updated.emit()
		return false
	return true

func _on_packet_received(peer_id: int, data: PackedByteArray) -> void:
	var msg = bytes_to_var(data)
	if !(msg is Dictionary):
		return
	var kind: String = str(msg.get("m", ""))
	match kind:
		"proto_err":
			var err_msg := str(msg.get("reason", "Protocol version mismatch."))
			disconnect_session()
			status_kind = "error"
			status_text = err_msg
			status_updated.emit(status_kind, status_text)
			lobby_updated.emit()
		"hello":
			if !_check_protocol(msg, peer_id):
				return
			remote_name = str(msg.get("name", "Opponent"))
			if is_host():
				if session_state == "playing":
					_send_packet({
						"m": "rejoin",
						"v": PROTOCOL_VERSION,
						"sv": SNAPSHOT_VERSION,
						"simv": SIMULATION_VERSION,
						"mode": mode,
						"seed": match_seed,
						"host_team": host_team,
						"delay": input_delay,
						"auto_delay": auto_delay,
						"paused": _synced_paused
					}, true)
				else:
					_send_lobby_state()
			lobby_updated.emit()
		"name":
			remote_name = str(msg.get("n", remote_name)).strip_edges().substr(0, 20)
			lobby_updated.emit()
		"cd":
			countdown_left = maxi(0, int(msg.get("s", 0)))
			if countdown_left > 0:
				_sfx("click", .55)
			countdown_updated.emit(countdown_left)
			lobby_updated.emit()
		"cd_cancel":
			countdown_left = 0
			countdown_updated.emit(0)
			lobby_updated.emit()
		"lobby":
			if !_check_protocol(msg):
				return
			if !is_host():
				mode = str(msg.get("mode", "twin"))
				match_seed = int(msg.get("seed", 562))
				host_team = int(msg.get("host_team", 0))
				input_delay = int(msg.get("delay", MpLockstep.DEFAULT_INPUT_DELAY))
				auto_delay = bool(msg.get("auto_delay", true))
				remote_ready = bool(msg.get("ready", false))
				remote_name = str(msg.get("name", "Host"))
				lobby_updated.emit()
		"ready":
			remote_ready = bool(msg.get("r", false))
			if msg.has("n"):
				remote_name = str(msg.get("n", remote_name))
			if !remote_ready and countdown_left > 0:
				cancel_countdown()
			_sfx("click", .42)
			lobby_updated.emit()
		"start":
			if !_check_protocol(msg):
				return
			if !is_host() and session_state == "lobby":
				countdown_left = 0
				_sfx("capture", .48)
				_launch_match(
					str(msg.get("mode", "twin")),
					int(msg.get("seed", 562)),
					int(msg.get("host_team", 0)),
					int(msg.get("delay", MpLockstep.DEFAULT_INPUT_DELAY)),
					bool(msg.get("auto_delay", true))
				)
		"rejoin":
			if !_check_protocol(msg):
				return
			if !is_host():
				reconnect_count += 1
				_init_world_ready_hook()
				_launch_match(
					str(msg.get("mode", "twin")),
					int(msg.get("seed", 562)),
					int(msg.get("host_team", 0)),
					int(msg.get("delay", MpLockstep.DEFAULT_INPUT_DELAY)),
					bool(msg.get("auto_delay", true)),
					true,
					bool(msg.get("paused", false))
				)
				if g == null or !g.has_signal("world_ready"):
					_on_world_ready()
		"rejoin_ready":
			if is_host() and session_state == "playing":
				opponent_disconnected = false
				host_trigger_resync()
		"pause_req":
			if is_host() and session_state == "playing":
				var want_p := bool(msg.get("p", !_synced_paused))
				_apply_pause_state(want_p, get_remote_team())
				_send_packet({"m": "pause_state", "p": want_p, "by": get_remote_team()}, true)
		"pause_state":
			if session_state == "playing":
				_apply_pause_state(bool(msg.get("p", false)), int(msg.get("by", 0)))
		"chat":
			_sfx("clickb", .38)
			_record_chat(int(msg.get("s", get_remote_team())), str(msg.get("n", "Opponent")), str(msg.get("txt", "")))
		"rematch":
			_enter_rematch_lobby()
		"delay":
			var new_d := clampi(int(msg.get("d", input_delay)), 2, 12)
			input_delay = new_d
			lockstep.set_input_delay(new_d)
		"rs_begin":
			if !is_host() and session_state == "playing":
				resyncing = true
				_resync_started_ms = Time.get_ticks_msec()
				_rx_resync_id = int(msg.get("id", 0))
				_rx_resync_total = int(msg.get("n", 0))
				_rx_resync_raw_size = int(msg.get("sz", 0))
				_rx_resync_tick = int(msg.get("tick", 0))
				_rx_resync_chunks = []
				_rx_resync_chunks.resize(_rx_resync_total)
				_rx_resync_got = 0
				resync_state_changed.emit(true, "Receiving resync snapshot...")
		"rs_chunk":
			if !is_host() and resyncing and int(msg.get("id", -1)) == _rx_resync_id:
				var idx: int = int(msg.get("i", -1))
				if idx >= 0 and idx < _rx_resync_total and _rx_resync_chunks[idx] == null:
					_rx_resync_chunks[idx] = msg.get("d", PackedByteArray())
					_rx_resync_got += 1
					if _rx_resync_got >= _rx_resync_total:
						var full := PackedByteArray()
						for part in _rx_resync_chunks:
							full.append_array(part)
						_apply_resync_payload(full, _rx_resync_raw_size, _rx_resync_id)
		"rs_ack":
			if is_host() and resyncing and int(msg.get("id", -1)) == _resync_seq:
				var ack_tick: int = int(msg.get("tick", -1))
				if _resync_snap_tick >= 0 and (ack_tick != _resync_snap_tick or (g and g.tick_count != _resync_snap_tick)):
					push_warning("MP RESYNC TICK MISMATCH: ack=%d snap=%d host=%d — re-triggering" % [ack_tick, _resync_snap_tick, g.tick_count if g else -1])
					host_trigger_resync(true)
					return
				lockstep.reset(get_local_team(), input_delay, ack_tick, true, true)
				_last_hash_sent = ack_tick
				if g:
					g.step_bank = 0.0
				resyncing = false
				resync_failed = false
				resync_failed_reason = ""
				_resync_started_ms = 0
				resync_count += 1
				resync_state_changed.emit(false, "Resynced at tick %d" % ack_tick)
				if g:
					g.inform("Match resynced cleanly at tick %d." % ack_tick, 3.0)
		"rs_fail":
			if is_host() and resyncing and int(msg.get("id", -1)) == _resync_seq:
				var why: String = str(msg.get("reason", "unknown"))
				if _resync_retries < MAX_RESYNC_RETRIES:
					_resync_retries += 1
					host_trigger_resync(true)
				else:
					_abort_resync("Peer failed to hydrate: " + why)
		"rs_abort":
			_abort_resync(str(msg.get("reason", "Resync aborted by peer.")), false)
		"rs_req":
			if is_host() and session_state == "playing":
				retry_resync()
		"turn":
			lockstep.receive_remote_turn(msg)
		"hash":
			lockstep.receive_remote_hash(int(msg.get("k", -1)), msg.get("h", {}))
		"ping":
			_send_packet({"m": "pong", "ts": int(msg.get("ts", 0))}, false)
		"pong":
			var sent: int = int(msg.get("ts", 0))
			if sent > 0:
				ping_ms = maxi(0, Time.get_ticks_msec() - sent)
				_smooth_ping = float(ping_ms) if _smooth_ping <= 0.0 else lerpf(_smooth_ping, float(ping_ms), 0.25)
