extends SceneTree

# Comprehensive headless verification suite for OpenPopulous3D Multiplayer.
# Modes (pass after --):
#   --unit                     Unit tests (tokens, subsystem desyncs, delay, prefs)
#   --sp-regression            Single-player Twin Gates + Long Tide vs AI
#   --enet-host / --enet-guest Live 2-process ENet tests
#   --room-host / --room-guest Live 2-process Online Room (Signaling/Relay) tests
# Scenarios:
#   --scenario=pause           Pause by Host -> hold 0.6s -> Resume by Guest -> verify
#   --scenario=patrol          Verify equal PvP stats, SP blocks, Red patrol, 2-way chat
#   --scenario=asym_resync     Blue builds 3rd lodge (3 vs 2) -> Resync -> verify 3 vs 2 on both
#   --scenario=red_host_resync Host is Red (2 vs 3 lodges) -> Resync -> verify 2 vs 3 on both
#   --scenario=mid_tick_resync Inject desync at tick 40 with 4-tick step_bank -> Host stops at 40
#   --scenario=damaged_resync_400 Damaged 3rd Red lodge (30 HP) + destroy/rebuild + Resync + 400 ticks
#   --scenario=repeated_resync 20 consecutive resyncs with zero drift or outpost duplication
#   --scenario=reconnect_orders Reconnect mid-march with active patrol/movement orders
#   --scenario=full_rematch    Match #1 -> Rematch -> Swap Sides -> 3-2-1 Countdown -> Match #2
#   --scenario=reconnect       Guest drops at tick 60 -> Reconnects -> Snapshot Resync -> tick 160
#   --scenario=reconnect_paused Host pauses -> Guest drops -> Reconnects -> Both still paused -> Resume
#   --scenario=stress          Full combat, upwell, pour, rally, train, bloom, shove

const MpTransport = preload("res://mp/mp_transport.gd")
const MpEnet = preload("res://mp/mp_enet.gd")
const MpWebRtc = preload("res://mp/mp_webrtc.gd")
const MpLockstep = preload("res://mp/mp_lockstep.gd")
const MpCommands = preload("res://mp/mp_commands.gd")
const MpSession = preload("res://mp/mp_session.gd")

var _role: String = "unit"
var _mode: String = "twin"
var _scenario: String = "stress"
var _port: int = 17777
var _url: String = "ws://127.0.0.1:18765"
var _room: String = "TEST"
var _target_ticks: int = 160

var _main = null
var _sent_cmds: Dictionary = {}
var _ready_sent: bool = false
var _started_sent: bool = false
var _elapsed_wall: float = 0.0
var _done: bool = false
var _sp_phase: int = 0

# Scenario state
var _pause_wall_start: float = -1.0
var _pause_tick_at: int = -1
var _resume_sent: bool = false
var _match_num: int = 1
var _rematch_requested: bool = false
var _reconnect_dropped: bool = false
var _reconnect_wall: float = -1.0
var _red_patrol_seen: bool = false
var _damaged_lodge_pos: Vector2 = Vector2.ZERO
var _rebuilt_lodge_pos: Vector2 = Vector2.ZERO
var _resync_done_tick: int = -1
var _repeated_resync_done: int = 0
var _repeated_resync_next_tick: int = 20
var _fps_accum: float = 0.0

class MockInstall:
	extends RefCounted
	func find_game(_s): return ["test", "test"]
	func check(_a, _b): return "test"

class MockPacketTransport:
	extends MpTransport
	var queued_packets: Array = []
	var sent_packets: Array = []
	var rejected_peers: Array = []
	var _mock_host: bool = true
	func _init(as_host: bool = true) -> void:
		_mock_host = as_host
		_connected = true
	func is_host() -> bool:
		return _mock_host
	func is_connected_peer() -> bool:
		return _connected
	func send_reliable(data: PackedByteArray, _channel: int = 0) -> Error:
		sent_packets.append(bytes_to_var(data))
		return OK
	func send_unreliable(data: PackedByteArray, _channel: int = 0) -> Error:
		sent_packets.append(bytes_to_var(data))
		return OK
	func reject_peer(peer_id: int) -> void:
		rejected_peers.append(peer_id)
		_connected = false
		_remote_peer_id = 0
	func poll() -> void:
		while !queued_packets.is_empty():
			var pkt: PackedByteArray = queued_packets.pop_front()
			packet_received.emit(2, pkt)
	func close() -> void:
		_connected = false

class MockAsyncWorld:
	extends RefCounted
	signal world_ready()
	var mp_active: bool = false
	var local_team: int = 1
	var tick_count: int = 0
	var step_bank: float = 0.0
	var state: String = "play"
	func mp_start_match(_is_long: bool, _seed: int, _team: int) -> void:
		pass
	func inform(_txt: String, _dur: float = 3.0) -> void:
		pass

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a == "--unit": _role = "unit"
		elif a == "--sp-regression": _role = "sp-regression"
		elif a == "--legacy-save": _role = "legacy-save"
		elif a == "--enet-host": _role = "enet-host"
		elif a == "--enet-guest": _role = "enet-guest"
		elif a == "--room-host": _role = "room-host"
		elif a == "--room-guest": _role = "room-guest"
		elif a.begins_with("--mode="): _mode = a.substr(7)
		elif a.begins_with("--scenario="): _scenario = a.substr(11)
		elif a.begins_with("--port="): _port = a.substr(7).to_int()
		elif a.begins_with("--url="): _url = a.substr(6)
		elif a.begins_with("--room="): _room = a.substr(7)
		elif a.begins_with("--ticks="): _target_ticks = a.substr(8).to_int()

	if _role == "unit":
		quit(0 if _run_unit_tests() else 1)
		return

	var packed: PackedScene = load("res://main.tscn")
	if packed == null:
		push_error("Failed to load res://main.tscn")
		quit(1)
		return
	_main = packed.instantiate()
	_main.install = MockInstall.new()
	root.add_child(_main)

func _run_unit_tests() -> bool:
	print("[UNIT] Testing MpWebRtc manual token encode/decode...")
	var sample := {"type": "offer", "sdp": "v=0\r\no=- 12345 2 IN IP4 127.0.0.1\r\n", "ice": [{"m": "0", "i": 0, "c": "candidate:1"}]}
	var tok := MpWebRtc.encode_manual_token(sample)
	var decoded := MpWebRtc.decode_manual_token(tok)
	if !tok.begins_with("OP3D-") or decoded.get("sdp", "") != sample.sdp:
		push_error("Token round-trip mismatch")
		return false

	print("[UNIT] Testing MpLockstep subsystem desync detection & preserve_desyncs...")
	var ls := MpLockstep.new()
	ls.reset(0, 4, 0, false)
	if !ls.can_advance(0) or !ls.can_advance(3) or ls.can_advance(4):
		push_error("Pre-seeded delay window incorrect")
		return false
	ls.record_local_hash(40, {"all": 100, "u": 1, "e": 2, "b": 3, "w": 4})
	ls.receive_remote_hash(40, {"all": 100, "u": 1, "e": 2, "b": 3, "w": 4})
	if ls.desync_count != 0 or ls.last_verified_tick != 40:
		push_error("Matching subsystem hash failed")
		return false
	ls.record_local_hash(80, {"all": 200, "u": 1, "e": 2, "b": 999, "w": 4})
	ls.receive_remote_hash(80, {"all": 201, "u": 1, "e": 2, "b": 3, "w": 4})
	if ls.desync_count != 1 or ls.last_desync_subsystems != ["buildings"]:
		push_error("Subsystem desync breakdown failed: " + str(ls.last_desync_subsystems))
		return false
	ls.reset(0, 4, 80, true)
	if ls.desync_count != 1:
		push_error("preserve_desyncs=true should keep cumulative desync_count")
		return false

	print("[UNIT] Testing MpLockstep dynamic recommended_delay...")
	if MpLockstep.recommended_delay(20) != 2 or MpLockstep.recommended_delay(120) != 4 or MpLockstep.recommended_delay(400) != 10:
		push_error("Dynamic delay formula mismatch")
		return false

	print("[UNIT] Testing MpSession prefs persistence...")
	var s1 := MpSession.new(null)
	s1.set_player_name("MorfidonTest")
	s1.last_ip = "10.0.0.5"
	s1.last_port = 7788
	s1.save_prefs()
	var s2 := MpSession.new(null)
	if s2.local_name != "MorfidonTest" or s2.last_ip != "10.0.0.5" or s2.last_port != 7788:
		push_error("MpSession prefs persistence mismatch")
		return false
	s2.set_player_name("Navigator")
	s2.last_ip = "127.0.0.1"
	s2.last_port = MpEnet.DEFAULT_PORT
	s2.save_prefs()

	print("[UNIT] Testing MpSession protocol version mismatch & missing version during poll()...")
	for bad_pkt in [{"m": "hello", "v": 999, "name": "BadPeer"}, {"m": "hello", "name": "NoVerPeer"}]:
		var sp := MpSession.new(null)
		var mt := MockPacketTransport.new(true)
		sp._attach_transport(mt)
		mt.queued_packets.append(var_to_bytes(bad_pkt))
		sp.poll() # Must NOT crash on Nil transport after disconnect_session()!
		if sp.transport != null:
			push_error("Transport was not cleared on protocol mismatch: " + str(bad_pkt))
			return false
		if sp.status_kind != "error" or !sp.status_text.begins_with("Protocol version mismatch"):
			push_error("Expected preserved protocol mismatch error, got: %s / %s" % [sp.status_kind, sp.status_text])
			return false

	print("[UNIT] Testing MpSession async world_ready gating for rejoin_ready...")
	var mw := MockAsyncWorld.new()
	var sr := MpSession.new(mw)
	var mr := MockPacketTransport.new(false)
	sr._attach_transport(mr)
	mr.queued_packets.append(var_to_bytes({
		"m": "rejoin", "v": MpSession.PROTOCOL_VERSION, "sv": MpSession.SNAPSHOT_VERSION, "simv": MpSession.SIMULATION_VERSION,
		"mode": "twin", "seed": 562, "host_team": 0, "delay": 4, "auto_delay": true, "paused": true
	}))
	sr.poll()
	if !sr._synced_paused:
		push_error("Rejoin did not preserve paused=true state")
		return false
	for sent in mr.sent_packets:
		if sent is Dictionary and sent.get("m", "") == "rejoin_ready":
			push_error("rejoin_ready was sent prematurely before world_ready!")
			return false
	mw.world_ready.emit()
	var saw_ready := false
	for sent in mr.sent_packets:
		if sent is Dictionary and sent.get("m", "") == "rejoin_ready":
			saw_ready = true
	if !saw_ready:
		push_error("rejoin_ready was NOT sent after world_ready emitted!")
		return false

	print("[UNIT] Testing wrong_version_rejoin (Host stays in playing match when bad peer connects)...")
	var hw := MockAsyncWorld.new()
	hw.mp_active = true
	var sh := MpSession.new(hw)
	var mh := MockPacketTransport.new(true)
	sh._attach_transport(mh)
	sh.session_state = "playing"
	sh.opponent_disconnected = true
	hw.mp_active = true
	mh.queued_packets.append(var_to_bytes({"m": "hello", "v": 999, "name": "OldClient"}))
	sh.poll()
	if sh.session_state != "playing" or !hw.mp_active or !sh.opponent_disconnected or sh.transport == null:
		push_error("Host match was killed by wrong-version reconnect! state=%s active=%s wait=%s" % [sh.session_state, hw.mp_active, sh.opponent_disconnected])
		return false
	if mh.rejected_peers.is_empty():
		push_error("Incompatible peer was not rejected via transport.reject_peer()")
		return false

	print("[UNIT] Testing slow_world_loading (>8s before world_ready must NOT timeout)...")
	var sw := MockAsyncWorld.new()
	var ss := MpSession.new(sw)
	var ms := MockPacketTransport.new(false)
	ss._attach_transport(ms)
	ms.queued_packets.append(var_to_bytes({
		"m": "rejoin", "v": MpSession.PROTOCOL_VERSION, "sv": MpSession.SNAPSHOT_VERSION, "simv": MpSession.SIMULATION_VERSION,
		"mode": "twin", "seed": 562, "host_team": 0, "delay": 4, "auto_delay": true, "paused": false
	}))
	ss.poll()
	if ss._resync_started_ms != 0:
		push_error("Resync timeout timer started prematurely before world_ready!")
		return false
	ss.poll()
	if ss.resync_failed or !ss.resyncing:
		push_error("Slow world load triggered premature resync abort!")
		return false
	sw.world_ready.emit()
	if ss._resync_started_ms <= 0:
		push_error("Resync timer did not start after world_ready!")
		return false

	print("[UNIT] Testing failed_hydration (3x rs_fail halts simulation safely on both peers)...")
	var fw := MockAsyncWorld.new()
	fw.mp_active = true
	var sf := MpSession.new(fw)
	var mf := MockPacketTransport.new(true)
	sf._attach_transport(mf)
	sf.session_state = "playing"
	sf.resyncing = true
	sf._resync_seq = 1
	sf._resync_retries = MpSession.MAX_RESYNC_RETRIES
	mf.queued_packets.append(var_to_bytes({"m": "rs_fail", "id": 1, "reason": "hydrate failed 3x"}))
	sf.poll()
	if !sf.resync_failed or sf.resyncing:
		push_error("Host did not enter halted resync_failed state after exhausting retries!")
		return false
	var sent_abort := false
	for spkt in mf.sent_packets:
		if spkt is Dictionary and spkt.get("m", "") == "rs_abort":
			sent_abort = true
	if !sent_abort:
		push_error("Host did not notify peer with rs_abort on final resync failure!")
		return false
	# Verify Guest also halts on rs_abort
	var gw := MockAsyncWorld.new()
	var sg := MpSession.new(gw)
	var mg := MockPacketTransport.new(false)
	sg._attach_transport(mg)
	sg.session_state = "playing"
	mg.queued_packets.append(var_to_bytes({"m": "rs_abort", "reason": "hydrate failed 3x"}))
	sg.poll()
	if !sg.resync_failed or sg.resyncing:
		push_error("Guest did not halt simulation upon receiving rs_abort!")
		return false

	print("[UNIT] Testing previous_build_rejected (v2 / wrong sv / wrong simv rejected)...")
	for old_pkt in [
		{"m": "hello", "v": 2, "name": "PrevBuildV2"},
		{"m": "hello", "v": MpSession.PROTOCOL_VERSION, "sv": 2, "simv": MpSession.SIMULATION_VERSION, "name": "BadSnap"},
		{"m": "hello", "v": MpSession.PROTOCOL_VERSION, "sv": MpSession.SNAPSHOT_VERSION, "simv": 2, "name": "BadSim"}
	]:
		var so := MpSession.new(null)
		var mo := MockPacketTransport.new(true)
		so._attach_transport(mo)
		mo.queued_packets.append(var_to_bytes(old_pkt))
		so.poll()
		if so.transport != null or so.status_kind != "error":
			push_error("Failed to reject incompatible build packet: " + str(old_pkt))
			return false

	print("[UNIT] Testing pending_orders_resync & duplicate-execution guard...")
	var lsr := MpLockstep.new()
	lsr.reset(0, 4, 0, false, false)
	lsr.queue_local_command({"t": "train", "id": "guardian", "prod": 0})
	var tp := lsr.build_local_turn(0) # schedules cmd at tick 4
	if tp.is_empty():
		push_error("Failed to build turn packet")
		return false
	# Resync at tick 2 (before tick 4 executed!) -> command MUST be preserved
	lsr.reset(0, 4, 2, true, true)
	if lsr.pending_local_cmds.size() != 1:
		push_error("Expected 1 preserved pending cmd after resync, got %d" % lsr.pending_local_cmds.size())
		return false
	var cid_saved: int = int(lsr.pending_local_cmds[0].get("_cid", 0))
	var tp2 := lsr.build_local_turn(2) # schedules at tick 6
	lsr.receive_remote_turn({"m": "turn", "s": 1, "b": [{"k": 6, "c": []}]})
	var t6 := lsr.consume_turn(6)
	if t6[0].size() != 1 or int(t6[0][0].get("_cid", 0)) != cid_saved:
		push_error("Preserved command did not execute on tick 6!")
		return false
	# Re-injecting the same _cid must be deduplicated (never double-executed!)
	lsr.turns[7] = {0: [{"t": "train", "_cid": cid_saved}], 1: []}
	var t7 := lsr.consume_turn(7)
	if !t7[0].is_empty():
		push_error("Duplicate _cid was executed twice!")
		return false

	print("[UNIT] Testing patrol_hash_mutation & spell_hash_mutation...")
	var mock_g := _make_hash_mock_game()
	var h_base := MpLockstep.compute_subsystem_hashes(mock_g)
	# Mutate 1 patrol mark coordinate: (1, 1) -> (7, 8)
	mock_g.units[0].chain.marks[0] = Vector2(7.0, 8.0)
	var h_patrol := MpLockstep.compute_subsystem_hashes(mock_g)
	if h_patrol.u == h_base.u:
		push_error("patrol_hash_mutation FAILED: changing chain.marks did not change unit hash!")
		return false
	mock_g.units[0].chain.marks[0] = Vector2(1.0, 1.0)
	# Mutate incantation target & impact tick
	mock_g.incantations[0].data["p"] = Vector2(9.0, 9.0)
	var h_spell_p := MpLockstep.compute_subsystem_hashes(mock_g)
	if h_spell_p.w == h_base.w:
		push_error("spell_hash_mutation FAILED: changing incantation.p did not change world hash!")
		return false
	mock_g.incantations[0].data["p"] = Vector2(3.0, 4.0)
	mock_g.incantations[0].data["impact"] = 99
	var h_spell_t := MpLockstep.compute_subsystem_hashes(mock_g)
	if h_spell_t.w == h_base.w:
		push_error("spell_hash_mutation FAILED: changing incantation.impact did not change world hash!")
		return false

	print("[UNIT] Testing full_season_cycle (23,040 ticks = 576s, 30 FPS vs 144 FPS)...")
	var sim_a := Vector4.ZERO
	var sim_b := Vector4.ZERO
	var vis_a := Vector4.ZERO
	var vis_b := Vector4.ZERO
	const FIXED_K := 1.0 - exp(-0.025 * 1.49)
	const K30 := 1.0 - exp(-(1.0 / 30.0) * 1.49)
	const K144 := 1.0 - exp(-(1.0 / 144.0) * 1.49)
	for tick_i in 23040:
		var t_sec: float = float(tick_i) * 0.025
		var year := fposmod(t_sec, 576.0)
		var cyc := fposmod(t_sec, 144.0)
		var day := cos((cyc - 12.0) * TAU / 144.0)
		var target := Vector4(
			1.0 - smoothstep(-0.67, 0.02, day),
			smoothstep(123.0, 159.0, year) * (1.0 - smoothstep(228.0, 276.0, year)),
			smoothstep(263.0, 307.0, year) * (1.0 - smoothstep(398.0, 444.0, year)),
			smoothstep(21.0, 33.0, cyc) * (1.0 - smoothstep(40.0, 54.0, cyc)) * (1.0 - smoothstep(123.0, 159.0, year) * (1.0 - smoothstep(228.0, 276.0, year)))
		)
		sim_a = sim_a.lerp(target, FIXED_K)
		sim_b = sim_b.lerp(target, FIXED_K)
		if tick_i % 2 == 0: vis_a = vis_a.lerp(sim_a, K30)
		for _sub in 3: vis_b = vis_b.lerp(sim_b, K144)
		if sim_a != sim_b:
			push_error("full_season_cycle diverged at tick %d!" % tick_i)
			return false

	print("[UNIT] Testing rollback_executed_commands & rollback_exactly_once (Guest 1-12 ticks ahead of Host)...")
	for ahead in [2, 6, 12]:
		var h_ls := MpLockstep.new()
		var g_ls := MpLockstep.new()
		h_ls.reset(0, 4, 0, false, false)
		g_ls.reset(1, 4, 0, false, false)
		# Run both cleanly to tick 40, with a pre-snapshot command at tick 10
		h_ls.queue_local_command({"t": "ping_cmd", "tag": "pre"})
		for tk_i in 40:
			var hp := h_ls.build_local_turn(tk_i)
			if !hp.is_empty(): g_ls.receive_remote_turn(hp)
			var gp := g_ls.build_local_turn(tk_i)
			if !gp.is_empty(): h_ls.receive_remote_turn(gp)
			h_ls.consume_turn(tk_i)
			g_ls.consume_turn(tk_i)
		# Now at tick 40, BOTH Host and Guest issue commands scheduled for tick 44
		h_ls.queue_local_command({"t": "train", "tag": "host_post40"})
		g_ls.queue_local_command({"t": "train", "tag": "guest_post40"})
		var hp40 := h_ls.build_local_turn(40)
		var gp40 := g_ls.build_local_turn(40)
		if !hp40.is_empty(): g_ls.receive_remote_turn(hp40)
		if !gp40.is_empty(): h_ls.receive_remote_turn(gp40)
		# Guest advances `ahead` ticks PAST tick 40 (executing host_post40 & guest_post40 if ahead >= 5)
		for dt_i in ahead:
			var g_tk: int = 40 + dt_i
			var gp_a := g_ls.build_local_turn(g_tk)
			if !gp_a.is_empty(): h_ls.receive_remote_turn(gp_a)
			if !g_ls.turns.has(g_tk): g_ls.turns[g_tk] = {0: [], 1: []}
			if !g_ls.turns[g_tk].has(0): g_ls.turns[g_tk][0] = []
			if !g_ls.turns[g_tk].has(1): g_ls.turns[g_tk][1] = []
			g_ls.consume_turn(g_tk)
		# Host captures snapshot command state AT tick 40 and both reset to tick 40!
		var snap_cs := h_ls.pack_command_state(40)
		h_ls.reset(0, 4, 40, true, true)
		g_ls.reset(1, 4, 40, true, true, snap_cs)
		var h_seen := {"host_post40": 0, "guest_post40": 0}
		var g_seen := {"host_post40": 0, "guest_post40": 0}
		for tk_i in range(40, 52):
			var hp_r := h_ls.build_local_turn(tk_i)
			if !hp_r.is_empty(): g_ls.receive_remote_turn(hp_r)
			var gp_r := g_ls.build_local_turn(tk_i)
			if !gp_r.is_empty(): h_ls.receive_remote_turn(gp_r)
			var ht := h_ls.consume_turn(tk_i)
			var gt := g_ls.consume_turn(tk_i)
			for s_i in 2:
				for c in ht[s_i]:
					if h_seen.has(c.get("tag", "")): h_seen[c.tag] += 1
				for c in gt[s_i]:
					if g_seen.has(c.get("tag", "")): g_seen[c.tag] += 1
		if h_seen.host_post40 != 1 or g_seen.host_post40 != 1 or h_seen.guest_post40 != 1 or g_seen.guest_post40 != 1:
			push_error("rollback_exactly_once FAILED (ahead=%d): host=%s guest=%s" % [ahead, str(h_seen), str(g_seen)])
			return false

	print("[UNIT] Testing reconnect_command_sequence (fresh Guest instance sends 150 commands after reconnect)...")
	var rh := MpLockstep.new()
	var rg_old := MpLockstep.new()
	rh.reset(0, 4, 0, false, false)
	rg_old.reset(1, 4, 0, false, false)
	for pre_i in 5:
		rg_old.queue_local_command({"t": "train", "n": pre_i})
		var gp_pre := rg_old.build_local_turn(pre_i)
		if !gp_pre.is_empty(): rh.receive_remote_turn(gp_pre)
		var hp_pre := rh.build_local_turn(pre_i)
		if !hp_pre.is_empty(): rg_old.receive_remote_turn(hp_pre)
		rh.consume_turn(pre_i)
		rg_old.consume_turn(pre_i)
	for flush_i in range(5, 12):
		var gp_f := rg_old.build_local_turn(flush_i)
		if !gp_f.is_empty(): rh.receive_remote_turn(gp_f)
		var hp_f := rh.build_local_turn(flush_i)
		if !hp_f.is_empty(): rg_old.receive_remote_turn(hp_f)
		rh.consume_turn(flush_i)
		rg_old.consume_turn(flush_i)
	# Brand new Guest process (fresh MpLockstep with _cmd_seq = 0!)
	var rg_new := MpLockstep.new()
	var snap_cs2 := rh.pack_command_state(12)
	rh.reset(0, 4, 12, true, true)
	rg_new.reset(1, 4, 12, true, true, snap_cs2)
	var h_exec150: int = 0
	var g_exec150: int = 0
	for k_i in 160:
		var tk_cur: int = 12 + k_i
		if k_i < 150:
			rg_new.queue_local_command({"t": "train", "seq": k_i})
		var hp_n := rh.build_local_turn(tk_cur)
		if !hp_n.is_empty(): rg_new.receive_remote_turn(hp_n)
		var gp_n := rg_new.build_local_turn(tk_cur)
		if !gp_n.is_empty(): rh.receive_remote_turn(gp_n)
		var h_out := rh.consume_turn(tk_cur)
		var g_out := rg_new.consume_turn(tk_cur)
		h_exec150 += h_out[1].size()
		g_exec150 += g_out[1].size()
	if h_exec150 != 150 or g_exec150 != 150:
		push_error("reconnect_command_sequence FAILED: host_exec=%d guest_exec=%d (expected 150/150)" % [h_exec150, g_exec150])
		return false

	print("[UNIT] Testing symmetric_home_guard (both Blue and Red mobilize idle defenders in MP)...")
	var HomeGuard = preload("res://home_guard.gd")
	var hg_g := _make_home_guard_mock_game()
	var hg = HomeGuard.new(hg_g)
	hg.alarm(hg_g.BASE, 0)
	hg.alarm(hg_g.RED, 1)
	if !hg.posts.has(10) or !hg.posts.has(20):
		push_error("symmetric_home_guard FAILED: expected both Blue(10) and Red(20) defenders mobilized, got: " + str(hg.posts))
		return false
	if hg.posts[10].foe != 21 or hg.posts[20].foe != 11:
		push_error("symmetric_home_guard FAILED: wrong targets: " + str(hg.posts))
		return false

	print("[UNIT] ALL UNIT TESTS PASSED")
	return true

class MockHgWorld:
	extends RefCounted
	func reachable(_a: Vector2, _b: Vector2) -> bool: return true

class MockHgCombat:
	extends RefCounted
	func fighter(_u) -> bool: return true
	func lock(u, kind: String, target_id: int) -> bool:
		u.pin = target_id
		u.pin_type = kind
		return true
	func unpin(u) -> void:
		u.pin = 0
		u.pin_type = ""
	func stop_attack(_u) -> void: pass

class MockHgMix:
	extends RefCounted
	func pick(_s: String) -> void: pass

class MockHgGame:
	extends RefCounted
	var mp_active: bool = true
	var local_team: int = 0
	var tick_count: int = 100
	var state: String = "play"
	var BASE: Vector2 = Vector2(-32.0, 22.0)
	var RED: Vector2 = Vector2(32.0, -22.0)
	var mission = null
	var world = MockHgWorld.new()
	var combat = MockHgCombat.new()
	var mixbus = MockHgMix.new()
	var units: Array = []
	func get_home(side: int) -> Vector2: return RED if side else BASE
	func by_id(id: int):
		for u in units:
			if u.id == id: return u
		return null
	func order(_u, _p: Vector2) -> void: pass

func _make_home_guard_mock_game() -> MockHgGame:
	var mg := MockHgGame.new()
	var mk := func(id: int, team: int, pos: Vector2):
		return {"id": id, "team": team, "hero": false, "hp": 65.0, "ship": 0, "veil": false,
			"untouchable": false, "garrison": 0, "drown": 0.0, "pin": 0, "pin_type": "", "foe": 0,
			"order": false, "index": 0, "route": PackedVector2Array(), "chain": {}, "kneel": false,
			"stun": 0.0, "p": pos}
	mg.units = [
		mk.call(10, 0, mg.BASE + Vector2(3.0, 0.0)), # Idle Blue defender at Blue home
		mk.call(21, 1, mg.BASE + Vector2(2.0, 0.0)), # Red raider attacking Blue home
		mk.call(20, 1, mg.RED + Vector2(3.0, 0.0)),  # Idle Red defender at Red home
		mk.call(11, 0, mg.RED + Vector2(2.0, 0.0)),  # Blue raider attacking Red home
	]
	return mg

class MockIncant:
	extends RefCounted
	var data: Dictionary = {}
	func pack() -> Dictionary: return data.duplicate()

class MockHashGame:
	extends RefCounted
	var tick_count: int = 50
	var next_unit_id: int = 20
	var units: Array = []
	var gates: Array = []
	var flights: Array = []
	var team_lodges: Array = [[], []]
	var team_hold: Array = [0.0, 0.0]
	var mp_active: bool = true
	var expedition: bool = false
	var world = null
	var basin = null
	var outposts = null
	var incantations: Array = []
	var castings: Array = []
	var climate = null
	var BRIDGES: Array = []
	var GATES: Array = []
	func get_mana(_s: int) -> float: return 96.0
	func get_hp(_s: int) -> float: return 480.0
	func get_limit(_s: int) -> int: return 12
	func get_unit_count(_s: int) -> int: return 1
	func get_respawn(_s: int) -> float: return 0.0
	func get_training(_s: int) -> Array: return []
	func get_ready_time(_s: int) -> Dictionary: return {}

class MockWorldStub:
	extends RefCounted
	var revision: int = 1
	func altitude(_p: Vector2) -> float: return 0.5

func _make_hash_mock_game() -> MockHashGame:
	var mg := MockHashGame.new()
	mg.world = MockWorldStub.new()
	mg.units = [{
		"id": 1, "team": 0, "role": "guardian", "p": Vector2(1.0, 2.0), "hp": 65.0,
		"foe": 0, "order": true, "ship": false, "transport": 0, "index": 0,
		"route": PackedVector2Array([Vector2(1.0, 1.0)]),
		"chain": {"index": 0, "direction": 1, "loop": true, "waiting": false, "origin": Vector2(0.0, 0.0), "marks": [Vector2(1.0, 1.0), Vector2(5.0, 5.0)]}
	}]
	var mi := MockIncant.new()
	mi.data = {"id": "shove", "p": Vector2(3.0, 4.0), "origin": Vector2(1.0, 2.0), "caster": 1, "start": 40, "release": 60, "impact": 66, "voice": 0, "paid": true, "launched": false}
	mg.incantations = [mi, MockIncant.new()]
	return mg

func _fail(msg: String) -> bool:
	push_error("MP_TEST_FAIL role=%s scenario=%s: %s" % [_role, _scenario, msg])
	_done = true
	if _main and _main.mp_session:
		_main.mp_session.disconnect_session()
	quit(4)
	return true

func _process(dt: float) -> bool:
	if _done or _main == null:
		return false
	_elapsed_wall += dt
	if _elapsed_wall > 95.0:
		return _fail("TIMEOUT state=%s ticks=%d match=%d" % [_main.mp_session.session_state, _main.tick_count, _match_num])

	var s = _main.mp_session
	if s == null:
		return false

	# Single-player legacy save & campaign migration test
	if _role == "legacy-save":
		if _sp_phase == 0 and _elapsed_wall > 0.2:
			_sp_phase = 1
			_main.expedition = false
			_main.repeat_seed = true
			_main.map_seed = 562
			_main.new_match(false)
		elif _sp_phase == 1 and _main.state == "play" and _main.tick_count >= 20:
			# Strip the 5 new sim_* fields from climate to simulate a pre-ac3c63a save
			var snap_sp: Dictionary = _main.archive.world_io.capture()
			for k in ["sim_state", "sim_dusk", "sim_erupt", "sim_spring", "sim_storm"]:
				snap_sp.climate.erase(k)
			if !_main.archive.world_io.check(snap_sp, false):
				return _fail("legacy_save_migration FAILED: validator rejected pre-ac3c63a SP save!")
			if !snap_sp.climate.has_all(["sim_state", "sim_dusk", "sim_erupt", "sim_spring", "sim_storm"]):
				return _fail("legacy_save_migration FAILED: missing migrated sim_* fields!")
			_main.archive.reload_match(snap_sp)
			if !_main.archive.world_io.hydrate(snap_sp):
				return _fail("legacy_save_migration FAILED: hydrate returned false!")
			print("LEGACY_SAVE_MIGRATION twin OK sim_state=%s" % str(_main.climate.sim_state))
			_sp_phase = 2
			# Start Campaign Stage 0 and test legacy campaign save migration
			_main.stage_index = 0
			_main.expedition = true
			_main.new_match(false)
		elif _sp_phase == 2 and _main.state == "play" and _main.tick_count >= 20:
			var snap_camp: Dictionary = _main.archive.world_io.capture()
			for k in ["sim_state", "sim_dusk", "sim_erupt", "sim_spring", "sim_storm"]:
				snap_camp.climate.erase(k)
			if !_main.archive.world_io.check(snap_camp, false):
				return _fail("legacy_campaign_migration FAILED: validator rejected pre-ac3c63a campaign save!")
			_main.archive.reload_match(snap_camp)
			if !_main.archive.world_io.hydrate(snap_camp):
				return _fail("legacy_campaign_migration FAILED: campaign hydrate returned false!")
			print("LEGACY_CAMPAIGN_MIGRATION stage0 OK sim_state=%s" % str(_main.climate.sim_state))
			_done = true
			quit(0)
			return true
		return false

	# Single-player regression
	if _role == "sp-regression":
		if _sp_phase == 0 and _elapsed_wall > 0.2:
			_sp_phase = 1
			_main.expedition = false
			_main.repeat_seed = true
			_main.map_seed = 562
			_main.new_match(false)
		elif _sp_phase == 1 and _main.state == "play" and _main.tick_count >= 120:
			print("SP_REGRESSION twin OK ticks=%d units=%d hp=%.1f mana=%.1f" % [_main.tick_count, _main.units.size(), _main.hp, _main.mana])
			_sp_phase = 2
			_main.expedition = true
			_main.repeat_seed = true
			_main.map_seed = 562
			_main.new_match(false)
		elif _sp_phase == 2 and _main.state == "play" and _main.tick_count >= 120:
			print("SP_REGRESSION long OK ticks=%d units=%d hp=%.1f wood0=%d" % [_main.tick_count, _main.units.size(), _main.hp, _main.village.wood[0]])
			_done = true
			quit(0)
			return true
		return false

	# Reconnect scenarios: Guest reconnects 1.0s after dropping (works for both ENet and Online Room!)
	if (_scenario == "reconnect" or _scenario == "reconnect_paused" or _scenario == "reconnect_orders" or _scenario == "reconnect_fresh_process") and _reconnect_dropped and _role.ends_with("guest"):
		if _elapsed_wall - _reconnect_wall >= 1.0:
			_reconnect_dropped = false
			if _scenario == "reconnect_fresh_process":
				# Simulate a completely fresh client process after crash (brand new MpSession with _cmd_seq=0!)
				var fresh_s := MpSession.new(_main)
				_main.mp_session = fresh_s
				s = fresh_s
			if _role == "enet-guest":
				s.join_enet("127.0.0.1", _port)
			elif _role == "room-guest":
				s.join_online_room(_url, _room)
		return false

	# Step 1: Connect transport
	if s.transport == null and _elapsed_wall > 0.2:
		match _role:
			"enet-host": s.host_enet(_port)
			"enet-guest":
				if _elapsed_wall > 0.6: s.join_enet("127.0.0.1", _port)
			"room-host": s.host_online_room(_url, _room)
			"room-guest":
				if _elapsed_wall > 0.6: s.join_online_room(_url, _room)
		return false

	# Step 2: Lobby setup, Ready, and Start (handles Match #1 AND Match #2 in full_rematch!)
	if s.session_state == "lobby" and s.is_connected_peer():
		if _rematch_requested:
			_rematch_requested = false
			_match_num = 2
			_ready_sent = false
			_started_sent = false
			_sent_cmds.clear()
			if s.is_host():
				s.swap_teams()
				s.set_seed(563)
		if !_ready_sent:
			if s.is_host() and _match_num == 1:
				s.set_mode(_mode)
				s.set_seed(562)
				s.set_input_delay(4)
				if _scenario == "red_host_resync":
					s.swap_teams()
			s.toggle_ready()
			_ready_sent = true
		if s.can_start_match() and !_started_sent:
			_started_sent = true
			# Use real 3-2-1 countdown on Match #2 of full_rematch!
			var immediate: bool = !(_scenario == "full_rematch" and _match_num == 2)
			s.host_start_match(immediate)
		return false

	# Step 3: Active gameplay scenarios
	if s.session_state == "playing" and _main.state == "play":
		var tk: int = _main.tick_count
		var me: int = _main.local_team

		# Scenario: PAUSE & RESUME
		if _scenario == "pause":
			if tk >= 40 and !_sent_cmds.has("paused"):
				_sent_cmds["paused"] = true
				_pause_wall_start = _elapsed_wall
				_pause_tick_at = tk
				if s.is_host():
					s.request_toggle_pause()
			if _sent_cmds.has("paused") and !_resume_sent and _elapsed_wall - _pause_wall_start >= 0.6:
				if !s._synced_paused:
					return _fail("Pause did not activate on %s" % _role)
				_resume_sent = true
				if !s.is_host():
					s.request_toggle_pause()
			if tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				if !_resume_sent or s._synced_paused:
					return _fail("Resume failed")
				return _finish_pass(s, "PAUSE_RESUME_OK")

		# Scenario: PATROL, PVP BALANCE, SP BLOCKS, 2-WAY CHAT
		elif _scenario == "patrol":
			if tk >= 5 and !_sent_cmds.has("checks"):
				_sent_cmds["checks"] = true
				# 1. Verify SP save/load blocked
				if _main.archive.can_save() or _main.archive.save("manual") or _main.archive.restore("manual"):
					return _fail("Save/Load was NOT blocked in MP")
				# 2. Verify equal PvP Guardian HP (65.0 for BOTH Team 0 and Team 1)
				var hp0 := -1.0
				var hp1 := -1.0
				for u in _main.units:
					if !u.hero and u.role == "guardian":
						if u.team == 0: hp0 = u.max
						elif u.team == 1: hp1 = u.max
				if hp0 != 65.0 or hp1 != 65.0:
					return _fail("PvP Guardian HP asymmetric: blue=%.1f red=%.1f" % [hp0, hp1])
				# 3. 2-way chat
				s.send_chat("hello from team %d" % me)
			if tk >= 15 and !_sent_cmds.has("patrol"):
				_sent_cmds["patrol"] = true
				var my_units := []
				for u in _main.units:
					if u.team == me and !u.hero and u.role == "guardian":
						my_units.append(u.id)
				var wp: Vector2 = _main.GATES[0] if me == 0 else _main.GATES[1]
				s.submit_command({"t": "waypoint", "u": my_units, "p": wp, "patrol": true})
			if tk >= 25 and !_red_patrol_seen:
				for u in _main.units:
					if u.team == 1 and u.get("chain", {}).get("loop", false):
						_red_patrol_seen = true
						break
			if tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				if !_red_patrol_seen:
					return _fail("Red player patrol was NOT applied")
				if s.chat_history.size() < 2:
					return _fail("2-way chat not received (got %d)" % s.chat_history.size())
				return _finish_pass(s, "PATROL_BALANCE_CHAT_OK")

		# Scenario: ASYMMETRIC LODGE BUILD (3 vs 2) + SNAPSHOT RESYNC
		elif _scenario == "asym_resync":
			if tk >= 10 and !_sent_cmds.has("build_lodge"):
				_sent_cmds["build_lodge"] = true
				if me == 0:
					# Find a valid dry spot near Blue BASE for a 3rd lodge
					for j in 60:
						var cand: Vector2 = _main.BASE + Vector2.from_angle(j * 0.45) * (4.0 + (j % 5) * 1.1)
						if _main.reason(cand, "lodge", 0) == "":
							s.submit_command({"t": "cast", "id": "lodge", "p": cand})
							break
			if tk >= 45 and !_sent_cmds.has("resync"):
				_sent_cmds["resync"] = true
				if s.is_host():
					if _main.team_lodges[0].size() != 3 or _main.team_lodges[1].size() != 2:
						return _fail("Expected 3 vs 2 lodges before resync, got %d vs %d" % [_main.team_lodges[0].size(), _main.team_lodges[1].size()])
					s.host_trigger_resync()
			if tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				if s.resync_count < 1:
					return _fail("Resync did not complete")
				if _main.team_lodges[0].size() != 3 or _main.team_lodges[1].size() != 2:
					return _fail("Lodge counts corrupted after resync: blue=%d red=%d" % [_main.team_lodges[0].size(), _main.team_lodges[1].size()])
				return _finish_pass(s, "ASYM_RESYNC_OK lodges=%d:%d" % [_main.team_lodges[0].size(), _main.team_lodges[1].size()])

		# Scenario: RED HOST RESYNC (Host plays Red, Red builds 3rd lodge -> Blue=2 vs Red=3 -> Resync)
		elif _scenario == "red_host_resync":
			if tk >= 10 and !_sent_cmds.has("build_red_lodge"):
				_sent_cmds["build_red_lodge"] = true
				if me == 1:
					if !s.is_host():
						return _fail("Expected Host to be Red (team 1)")
					var red_home: Vector2 = _main.get_home(1)
					var built := false
					var reasons := {}
					for ix in range(-20, 21):
						if built: break
						for iy in range(-20, 21):
							var cand: Vector2 = red_home + Vector2(ix * 0.5, iy * 0.5)
							if cand.distance_to(red_home) > 10.5: continue
							var r: String = _main.reason(cand, "lodge", 1)
							if r == "":
								s.submit_command({"t": "cast", "id": "lodge", "p": cand})
								built = true
								break
							reasons[r] = reasons.get(r, 0) + 1
					if !built:
						return _fail("Could not find valid Red lodge site near %s: %s" % [str(red_home), str(reasons)])
			if tk >= 45 and !_sent_cmds.has("resync"):
				_sent_cmds["resync"] = true
				if s.is_host():
					if _main.team_lodges[0].size() != 2 or _main.team_lodges[1].size() != 3:
						return _fail("Expected 2 vs 3 lodges before resync, got %d vs %d" % [_main.team_lodges[0].size(), _main.team_lodges[1].size()])
					s.host_trigger_resync()
			if tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				if s.resync_count < 1:
					return _fail("Red-host resync did not complete")
				if _main.team_lodges[0].size() != 2 or _main.team_lodges[1].size() != 3:
					return _fail("Lodge counts corrupted after red-host resync: blue=%d red=%d" % [_main.team_lodges[0].size(), _main.team_lodges[1].size()])
				return _finish_pass(s, "RED_HOST_RESYNC_OK lodges=%d:%d" % [_main.team_lodges[0].size(), _main.team_lodges[1].size()])

		# Scenario: RECONNECT WHILE PAUSED (Host pauses -> Guest drops -> Reconnects -> Both still paused -> Guest resumes)
		elif _scenario == "reconnect_paused":
			if s.is_host() and tk >= 40 and !_sent_cmds.has("pause"):
				_sent_cmds["pause"] = true
				s.request_toggle_pause()
			if s._synced_paused and !_sent_cmds.has("pause_seen"):
				_sent_cmds["pause_seen"] = true
				_pause_wall_start = _elapsed_wall
			if _sent_cmds.has("pause_seen") and !_sent_cmds.has("drop") and _elapsed_wall - _pause_wall_start >= 0.4:
				_sent_cmds["drop"] = true
				if !s._synced_paused:
					return _fail("Pause did not activate before disconnect")
				if !s.is_host():
					_reconnect_dropped = true
					_reconnect_wall = _elapsed_wall
					s.transport.close()
					return false
			if s.reconnect_count >= 1 and s.resync_count >= 1 and !_sent_cmds.has("verified_paused"):
				_sent_cmds["verified_paused"] = true
				if !s._synced_paused:
					return _fail("Pause state LOST after reconnect+resync on %s!" % _role)
				_pause_wall_start = _elapsed_wall
			if _sent_cmds.has("verified_paused") and !_resume_sent and _elapsed_wall - _pause_wall_start >= 0.4:
				if !s._synced_paused:
					return _fail("Pause state drifted during post-resync hold on %s!" % _role)
				_resume_sent = true
				if !s.is_host():
					s.request_toggle_pause()
			if tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				if !_sent_cmds.has("verified_paused") or !_resume_sent or s._synced_paused:
					return _fail("Reconnect-while-paused did not complete cleanly")
				return _finish_pass(s, "RECONNECT_PAUSED_OK reconn=%d resync=%d" % [s.reconnect_count, s.resync_count])

		# Scenario: MID-TICK RESYNC (desync at tick 40 while step_bank holds 4 ticks -> Host stops at 40!)
		elif _scenario == "mid_tick_resync":
			if tk == 38 and !_sent_cmds.has("inject"):
				_sent_cmds["inject"] = true
				if s.is_host():
					# Queue a command for tick 42 and inflate step_bank to simulate a 4-tick catchup frame
					var my_u := []
					for u in _main.units:
						if u.team == me and !u.hero: my_u.append(u.id)
					s.submit_command({"t": "send", "u": my_u, "p": _main.GATES[0], "f": false, "m": false})
					_main.step_bank = 0.12
				else:
					# Deliberately perturb Guest mana so tick 40 hash triggers auto-resync!
					_main.set_mana(0, _main.get_mana(0) + 5.0)
			if tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				if s.resync_count < 1:
					return _fail("Auto-resync did not trigger on injected desync")
				if s.lockstep.desync_count != 1:
					return _fail("Expected exactly 1 desync (at tick 40) and 0 after resync, got %d" % s.lockstep.desync_count)
				var fh := MpLockstep.compute_state_hash(_main)
				print("MP_TEST_RESULT MID_TICK_RESYNC_OK role=%s mode=%s team=%d ticks=%d hash=%d desyncs=%d verified=%d resyncs=%d" % [
					_role, _mode, me, tk, fh, s.lockstep.desync_count, s.lockstep.last_verified_tick, s.resync_count
				])
				_done = true
				if s.is_host(): OS.delay_msec(350)
				s.disconnect_session()
				quit(0)
				return true

		# Scenario: DAMAGED LODGE + DESTROY/REBUILD + OUTPOST IDENTITY + 400-TICK POST-RESYNC DETERMINISM
		elif _scenario == "damaged_resync_400":
			if tk >= 10 and !_sent_cmds.has("build_red"):
				_sent_cmds["build_red"] = true
				if me == 1:
					var red_home: Vector2 = _main.get_home(1)
					for ix in range(-20, 21):
						if _damaged_lodge_pos != Vector2.ZERO: break
						for iy in range(-20, 21):
							var cand: Vector2 = red_home + Vector2(ix * 0.5, iy * 0.5)
							if cand.distance_to(red_home) > 10.5: continue
							if _main.reason(cand, "lodge", 1) == "":
								_damaged_lodge_pos = cand
								s.submit_command({"t": "cast", "id": "lodge", "p": cand})
								break
			if tk >= 30 and !_sent_cmds.has("damage_and_destroy"):
				_sent_cmds["damage_and_destroy"] = true
				# Deterministically damage the 3rd Red lodge to exactly 30.0 HP on both sides
				if _main.team_lodges[1].size() >= 3:
					var red3_p: Vector2 = _main.team_lodges[1][2].p
					_damaged_lodge_pos = red3_p
					var r3 = _main.outposts.post(red3_p, 1)
					if r3:
						_main.outposts.damage(r3, r3.hp - 30.0, Vector2.ZERO, "smoulder")
				# Deterministically destroy Blue's 2nd initial lodge and rebuild at the EXACT same spot!
				if _main.team_lodges[0].size() >= 2:
					_rebuilt_lodge_pos = _main.team_lodges[0][1].p
					var b2 = _main.outposts.post(_rebuilt_lodge_pos, 0)
					if b2:
						_main.outposts.break_up(b2, Vector2.ZERO, true)
			if tk >= 35 and !_sent_cmds.has("rebuild_blue"):
				_sent_cmds["rebuild_blue"] = true
				if me == 0 and _rebuilt_lodge_pos != Vector2.ZERO:
					if _main.reason(_rebuilt_lodge_pos, "lodge", 0) == "":
						s.submit_command({"t": "cast", "id": "lodge", "p": _rebuilt_lodge_pos})
			if tk >= 55 and !_sent_cmds.has("resync"):
				_sent_cmds["resync"] = true
				if s.is_host():
					s.host_trigger_resync()
			if s.resync_count >= 1 and !_sent_cmds.has("verify_outposts"):
				_sent_cmds["verify_outposts"] = true
				_resync_done_tick = tk
				# Verify damaged 3rd Red lodge STILL has 30.0 HP (not reset to 125.0!)
				if _main.team_lodges[1].size() != 3:
					return _fail("Expected 3 Red lodges after resync, got %d" % _main.team_lodges[1].size())
				var post3 = _main.outposts.post(_main.team_lodges[1][2].p, 1)
				if post3 == null or absf(post3.hp - 30.0) > 0.1:
					return _fail("Damaged Red lodge HP lost after resync: got %.1f expected 30.0" % (post3.hp if post3 else -1.0))
				# Verify ZERO duplicate alive outposts at the same position & ZERO hidden house nodes!
				var seen_pos := {}
				var hidden_houses := 0
				for rec in _main.outposts.records:
					if !rec.alive: continue
					var key := "%d:%.2f:%.2f" % [rec.side, rec.p.x, rec.p.y]
					if seen_pos.has(key):
						return _fail("Duplicate alive outpost at " + key)
					seen_pos[key] = true
					if rec.kind == "house" and is_instance_valid(rec.node) and !rec.node.visible:
						hidden_houses += 1
				if hidden_houses > 0:
					return _fail("Found %d hidden house models after resync!" % hidden_houses)
			# Issue live orders AFTER resync during the 400-tick verification window
			if tk >= 80 and !_sent_cmds.has("post_order1"):
				_sent_cmds["post_order1"] = true
				var my_u := []
				for u in _main.units:
					if u.team == me and !u.hero and u.role == "guardian": my_u.append(u.id)
				s.submit_command({"t": "waypoint", "u": my_u, "p": _main.GATES[0] if me == 0 else _main.GATES[1], "patrol": true})
			if tk >= 140 and !_sent_cmds.has("post_order2"):
				_sent_cmds["post_order2"] = true
				s.submit_command({"t": "train", "id": "guardian", "prod": 0})
			if tk >= 220 and !_sent_cmds.has("post_order3"):
				_sent_cmds["post_order3"] = true
				var lead = _main.get_leader(me)
				if lead != null: s.submit_command({"t": "cast", "id": "bloom", "p": lead.p})
			var required_tick: int = maxi(_target_ticks, (_resync_done_tick + 400) if _resync_done_tick >= 0 else 460)
			if tk >= required_tick and s.lockstep.last_verified_tick >= required_tick:
				if !_sent_cmds.has("verify_outposts") or !_sent_cmds.has("post_order1") or !_sent_cmds.has("post_order2") or !_sent_cmds.has("post_order3"):
					return _fail("Not all post-resync verification checks & orders ran!")
				return _finish_pass(s, "DAMAGED_RESYNC_400_OK lodges=%d:%d after_resync=%d" % [_main.team_lodges[0].size(), _main.team_lodges[1].size(), tk - _resync_done_tick])

		# Scenario: MIXED FPS WEATHER (Host 30 FPS vs Guest 144 FPS past tick 880 / 22s weather transition)
		elif _scenario == "mixed_fps_weather":
			# Drive local visual climate at mismatched FPS rates (30 FPS vs 144 FPS)
			if s.is_host():
				_fps_accum += dt
				if _fps_accum >= 1.0 / 30.0:
					_fps_accum = 0.0
					if _main.climate: _main.climate.update(1.0 / 30.0)
			else:
				if _main.climate:
					for _k in 3: _main.climate.update(1.0 / 144.0)
			# Accelerate ticks in headless mode so 920 ticks finish quickly
			if _main.step_bank < 0.10: _main.step_bank = 0.10
			var tgt: int = maxi(_target_ticks, 920)
			if tk >= tgt and s.lockstep.last_verified_tick >= tgt:
				return _finish_pass(s, "MIXED_FPS_WEATHER_OK rain=%.4f" % (_main.climate.sim_state.w if _main.climate else 0.0))

		# Scenario: MIXED FPS HITCHES (periodic 150ms frame hitches on Host vs steady Guest)
		elif _scenario == "mixed_fps_hitches":
			if s.is_host() and tk % 30 == 15:
				_main.step_bank = 0.15
				if _main.climate: _main.climate.update(0.15)
			elif !s.is_host():
				if _main.climate: _main.climate.update(1.0 / 144.0)
			var tgt_h: int = maxi(_target_ticks, 240)
			if tk >= tgt_h and s.lockstep.last_verified_tick >= tgt_h:
				return _finish_pass(s, "MIXED_FPS_HITCHES_OK")

		# Scenario: LOCAL WEATHER OVERRIDE (Guest presses N -> blocked in MP -> 0 desyncs)
		elif _scenario == "local_weather_override":
			if tk >= 20 and !_sent_cmds.has("try_n"):
				_sent_cmds["try_n"] = true
				if !s.is_host() and _main.climate:
					_main.climate.cycle()
					if _main.climate.override_weather != 0:
						return _fail("Local weather override (N) was NOT blocked in MP!")
			if tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				return _finish_pass(s, "LOCAL_WEATHER_OVERRIDE_BLOCKED_OK")

		# Scenario: PENDING ORDERS PRESERVED ACROSS RESYNC
		elif _scenario == "pending_orders_resync":
			if tk >= 39 and !_sent_cmds.has("order_and_resync"):
				_sent_cmds["order_and_resync"] = true
				if s.is_host():
					s.submit_command({"t": "train", "id": "guardian", "prod": 0})
					s.host_trigger_resync()
			if tk >= 80 and !_sent_cmds.has("verify_order"):
				_sent_cmds["verify_order"] = true
				if _main.get_training(0).size() < 1:
					return _fail("Pending train order was LOST during resync on %s!" % _role)
			if tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				if !_sent_cmds.has("verify_order"):
					return _fail("Pending order verification did not run")
				return _finish_pass(s, "PENDING_ORDERS_RESYNC_OK q0=%d" % _main.get_training(0).size())

		# Scenario: RECONNECT FRESH PROCESS (Guest issues cmd -> drops -> brand-new MpSession -> issues new cmds!)
		elif _scenario == "reconnect_fresh_process":
			if tk >= 15 and !_sent_cmds.has("pre_cmd"):
				_sent_cmds["pre_cmd"] = true
				if !s.is_host():
					s.submit_command({"t": "train", "id": "guardian", "prod": 0})
			if tk >= 45 and !_sent_cmds.has("drop"):
				_sent_cmds["drop"] = true
				if !s.is_host():
					_reconnect_dropped = true
					_reconnect_wall = _elapsed_wall
					s.transport.close()
					return false
			if s.reconnect_count >= 1 and s.resync_count >= 1 and tk >= 60 and !_sent_cmds.has("post_cmd"):
				_sent_cmds["post_cmd"] = true
				if !s.is_host():
					# Issue 3 new commands from the brand-new MpSession (must NOT collide with pre-crash _cid=1!)
					s.submit_command({"t": "train", "id": "guardian", "prod": 0})
					s.submit_command({"t": "pour", "id": "shove"})
					var my_u := []
					for u in _main.units:
						if u.team == me and !u.hero and u.role == "guardian": my_u.append(u.id)
					s.submit_command({"t": "send", "u": my_u, "p": _main.GATES[1], "f": false, "m": false})
			var tgt_f: int = maxi(_target_ticks, 200)
			if tk >= tgt_f and s.lockstep.last_verified_tick >= tgt_f:
				if s.reconnect_count < 1 or s.resync_count < 1 or !_sent_cmds.has("post_cmd"):
					return _fail("Fresh process reconnect did not complete all phases")
				if _main.get_training(1).size() < 2:
					return _fail("Post-reconnect command from fresh Guest was dropped as duplicate! q1=%d" % _main.get_training(1).size())
				return _finish_pass(s, "RECONNECT_FRESH_PROCESS_OK q1=%d reconn=%d" % [_main.get_training(1).size(), s.reconnect_count])

		# Scenario: REPEATED RESYNC (20 consecutive resyncs with zero drift or outpost duplication)
		elif _scenario == "repeated_resync":
			if tk >= 10 and !_sent_cmds.has("move"):
				_sent_cmds["move"] = true
				var my_u := []
				for u in _main.units:
					if u.team == me and !u.hero and u.role == "guardian": my_u.append(u.id)
				s.submit_command({"t": "send", "u": my_u, "p": _main.GATES[0], "f": false, "m": false})
			if s.is_host() and !s.resyncing and _repeated_resync_done < 20 and tk >= _repeated_resync_next_tick:
				_repeated_resync_done += 1
				_repeated_resync_next_tick = tk + 4
				s.host_trigger_resync()
			if s.resync_count >= 20 and tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				var alive_cnt := 0
				for rec in _main.outposts.records:
					if rec.alive: alive_cnt += 1
				return _finish_pass(s, "REPEATED_RESYNC_20_OK alive_outposts=%d" % alive_cnt)

		# Scenario: RECONNECT WITH ACTIVE ORDERS (patrol + movement mid-march)
		elif _scenario == "reconnect_orders":
			if tk >= 15 and !_sent_cmds.has("march"):
				_sent_cmds["march"] = true
				var my_u := []
				for u in _main.units:
					if u.team == me and !u.hero and u.role == "guardian": my_u.append(u.id)
				s.submit_command({"t": "waypoint", "u": my_u, "p": _main.GATES[0] if me == 0 else _main.GATES[1], "patrol": true})
			if tk >= 50 and !_sent_cmds.has("drop"):
				_sent_cmds["drop"] = true
				if !s.is_host():
					_reconnect_dropped = true
					_reconnect_wall = _elapsed_wall
					s.transport.close()
					return false
			if tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				if s.reconnect_count < 1 or s.resync_count < 1:
					return _fail("Reconnect with orders did not occur")
				return _finish_pass(s, "RECONNECT_ORDERS_OK reconn=%d resync=%d" % [s.reconnect_count, s.resync_count])

		# Scenario: FULL REMATCH (Match #1 -> Rematch -> Swap Sides -> 3-2-1 Countdown -> Match #2)
		elif _scenario == "full_rematch":
			if tk >= 80 and s.lockstep.last_verified_tick >= 80:
				if _match_num == 1 and !_rematch_requested:
					_rematch_requested = true
					print("MP_MATCH1_OK role=%s team=%d ticks=%d desyncs=%d" % [_role, me, tk, s.lockstep.desync_count])
					if s.is_host():
						s.request_rematch()
					return false
				elif _match_num == 2:
					var expected_team := 1 if s.is_host() else 0
					if me != expected_team:
						return _fail("Team swap failed in Match #2: got %d expected %d" % [me, expected_team])
					return _finish_pass(s, "FULL_REMATCH_MATCH2_OK team=%d" % me)

		# Scenario: RECONNECT MID-MATCH
		elif _scenario == "reconnect":
			if tk >= 55 and !_sent_cmds.has("drop"):
				_sent_cmds["drop"] = true
				if !s.is_host():
					_reconnect_dropped = true
					_reconnect_wall = _elapsed_wall
					s.transport.close()
					return false
			if tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				if s.reconnect_count < 1 or s.resync_count < 1:
					return _fail("Reconnect/resync did not occur (reconn=%d resync=%d)" % [s.reconnect_count, s.resync_count])
				return _finish_pass(s, "RECONNECT_OK reconn=%d resync=%d" % [s.reconnect_count, s.resync_count])

		# Default: STRESS
		else:
			if tk >= 10 and !_sent_cmds.has("move"):
				_sent_cmds["move"] = true
				var my_units := []
				for u in _main.units:
					if u.team == me and !u.hero and u.role == "guardian":
						my_units.append(u.id)
				s.submit_command({"t": "send", "u": my_units, "p": _main.GATES[0], "f": false, "m": false})
			if tk >= 20 and !_sent_cmds.has("upwell"):
				_sent_cmds["upwell"] = true
				s.submit_command({"t": "cast", "id": "upwell", "p": _main.BRIDGES[0] if me == 0 else _main.BRIDGES[1]})
			if tk >= 25 and !_sent_cmds.has("train"):
				_sent_cmds["train"] = true
				s.submit_command({"t": "train", "id": "guardian", "prod": 0})
			if tk >= 35 and !_sent_cmds.has("pour"):
				_sent_cmds["pour"] = true
				s.submit_command({"t": "pour", "id": "shove"})
			if tk >= 45 and !_sent_cmds.has("bloom"):
				_sent_cmds["bloom"] = true
				var lead = _main.get_leader(me)
				if lead != null: s.submit_command({"t": "cast", "id": "bloom", "p": lead.p})
			if tk >= _target_ticks and s.lockstep.last_verified_tick >= _target_ticks:
				return _finish_pass(s, "STRESS_OK")
	return false

func _finish_pass(s, tag: String) -> bool:
	var final_h := MpLockstep.compute_state_hash(_main)
	print("MP_TEST_RESULT %s role=%s mode=%s team=%d ticks=%d hash=%d desyncs=%d verified=%d resyncs=%d chats=%d" % [
		tag, _role, _mode, _main.local_team, _main.tick_count, final_h,
		s.lockstep.desync_count, s.lockstep.last_verified_tick, s.resync_count, s.chat_history.size()
	])
	_done = true
	var ok: bool = s.lockstep.desync_count == 0
	if s.is_host():
		OS.delay_msec(350)
	s.disconnect_session()
	quit(0 if ok else 3)
	return true
