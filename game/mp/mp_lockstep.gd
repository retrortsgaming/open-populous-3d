extends RefCounted

# 40 Hz Deterministic Lockstep turn manager for OpenPopulous3D.
# Schedules local commands at (current_tick + input_delay), exchanges per-tick
# command bundles with the remote peer, gates sim(0.025) until both teams'
# commands for tick T have arrived, and verifies per-subsystem state checksums.

const DEFAULT_INPUT_DELAY: int = 4 # 4 ticks @ 40 Hz = 100 ms
const HASH_INTERVAL: int = 40 # 1.0 s

signal desync_detected(tick: int, local_hash: int, remote_hash: int, subsystems: Array)

var local_team: int = 0
var input_delay: int = DEFAULT_INPUT_DELAY
var turns: Dictionary = {} # tick:int -> {0: Array, 1: Array}
var pending_local_cmds: Array = []
var _cmd_seq: int = 0
var _max_cid: Array = [0, 0]
var _executed_cids: Array = [{}, {}]
var _local_cmd_log: Array = [] # Array of {tick:int, cmd:Dictionary} for rollback recovery
var last_sent_tick: int = -1
var min_valid_tick: int = 0
var waiting_for_peer: bool = false
var wait_ms: int = 0
var _wait_started_ms: int = 0

var local_hashes: Dictionary = {} # tick:int -> Dictionary {all, u, e, b, w}
var remote_hashes: Dictionary = {} # tick:int -> Dictionary {all, u, e, b, w}
var desync_count: int = 0
var last_desync_tick: int = -1
var last_desync_subsystems: Array = []
var last_verified_tick: int = -1

func pack_command_state(at_tick: int = -1) -> Dictionary:
	var exec_out: Array = [{}, {}]
	for s_i in 2:
		for cid in _executed_cids[s_i]:
			var t_exec: int = int(_executed_cids[s_i][cid])
			if at_tick < 0 or t_exec < at_tick:
				exec_out[s_i][int(cid)] = t_exec
	return {
		"executed": exec_out,
		"max_cid": _max_cid.duplicate()
	}

func reset(team: int, delay: int = DEFAULT_INPUT_DELAY, start_tick: int = 0, preserve_desyncs: bool = false, preserve_pending: bool = false, snapshot_cmd_state: Dictionary = {}) -> void:
	# If snapshot_cmd_state is supplied (from Host snapshot), roll back _executed_cids
	# to the exact tick of the snapshot AND sync _cmd_seq so even a freshly restarted
	# client process never collides with previously executed command IDs!
	if !snapshot_cmd_state.is_empty():
		var snap_exec = snapshot_cmd_state.get("executed", [{}, {}])
		if snap_exec is Array and snap_exec.size() >= 2:
			_executed_cids = [{}, {}]
			for s_i in 2:
				if snap_exec[s_i] is Dictionary:
					for cid in snap_exec[s_i]:
						_executed_cids[s_i][int(cid)] = int(snap_exec[s_i][cid])
		var snap_max = snapshot_cmd_state.get("max_cid", [0, 0])
		if snap_max is Array and snap_max.size() >= 2:
			for s_i in 2:
				_max_cid[s_i] = maxi(int(_max_cid[s_i]), int(snap_max[s_i]))
			_cmd_seq = maxi(_cmd_seq, int(_max_cid[team]))
	elif preserve_pending:
		# Trim any locally executed entries at or after start_tick (defensive rollback).
		for s_i in 2:
			for cid in _executed_cids[s_i].keys():
				if int(_executed_cids[s_i][cid]) >= start_tick:
					_executed_cids[s_i].erase(cid)

	var saved_pending: Array = []
	if preserve_pending:
		var seen_cids: Dictionary = {}
		# 1. Recover local commands that were already executed at tick >= start_tick (client ahead of host rollback!)
		for rec in _local_cmd_log:
			if int(rec.tick) >= start_tick:
				var cmd: Dictionary = rec.cmd
				var cid: int = int(cmd.get("_cid", 0))
				if cid > 0 and (_executed_cids[team].has(cid) or seen_cids.has(cid)):
					continue
				if cid > 0:
					seen_cids[cid] = true
				saved_pending.append(cmd.duplicate(true))
		# 2. Recover local commands still queued in future turns (t >= start_tick)
		var future_ticks: Array = []
		for t in turns.keys():
			if int(t) >= start_tick:
				future_ticks.append(int(t))
		future_ticks.sort()
		for t in future_ticks:
			var side_cmds = turns[t].get(team, [])
			for cmd in side_cmds:
				if !(cmd is Dictionary):
					continue
				var cid: int = int(cmd.get("_cid", 0))
				if cid > 0 and (_executed_cids[team].has(cid) or seen_cids.has(cid)):
					continue
				if cid > 0:
					seen_cids[cid] = true
				saved_pending.append(cmd.duplicate(true))
		# 3. Recover unsent pending_local_cmds
		for cmd in pending_local_cmds:
			if !(cmd is Dictionary):
				continue
			var cid: int = int(cmd.get("_cid", 0))
			if cid > 0 and (_executed_cids[team].has(cid) or seen_cids.has(cid)):
				continue
			if cid > 0:
				seen_cids[cid] = true
			saved_pending.append(cmd.duplicate(true))
	local_team = team
	input_delay = clampi(delay, 2, 12)
	turns.clear()
	pending_local_cmds.clear()
	local_hashes.clear()
	remote_hashes.clear()
	if !preserve_desyncs:
		desync_count = 0
		last_desync_tick = -1
		last_desync_subsystems.clear()
	if !preserve_pending and snapshot_cmd_state.is_empty():
		_executed_cids = [{}, {}]
		_max_cid = [0, 0]
		_cmd_seq = 0
		_local_cmd_log.clear()
	else:
		# Keep only log entries older than start_tick (re-queued ones will be logged again when executed)
		var kept_log: Array = []
		for rec in _local_cmd_log:
			if int(rec.tick) < start_tick:
				kept_log.append(rec)
		_local_cmd_log = kept_log
	last_verified_tick = start_tick if start_tick > 0 else -1
	min_valid_tick = start_tick
	waiting_for_peer = false
	wait_ms = 0
	_wait_started_ms = 0
	for t in range(start_tick, start_tick + input_delay):
		turns[t] = {0: [], 1: []}
	last_sent_tick = start_tick + input_delay - 1
	if preserve_pending and !saved_pending.is_empty():
		pending_local_cmds = saved_pending

func set_input_delay(delay: int) -> void:
	input_delay = clampi(delay, 2, 12)

static func recommended_delay(rtt_ms: int) -> int:
	return clampi(ceili((float(rtt_ms) * 0.5 + 35.0) / 25.0), 2, 12)

func queue_local_command(cmd: Dictionary) -> void:
	var copy := cmd.duplicate(true)
	if !copy.has("_cid"):
		_cmd_seq = maxi(_cmd_seq, int(_max_cid[local_team])) + 1
		copy["_cid"] = _cmd_seq
	_max_cid[local_team] = maxi(int(_max_cid[local_team]), int(copy["_cid"]))
	pending_local_cmds.append(copy)

func build_local_turn(current_tick: int) -> Dictionary:
	var target_tick := current_tick + input_delay
	if target_tick <= last_sent_tick:
		return {}
	var batch: Array = []
	for t in range(last_sent_tick + 1, target_tick + 1):
		var cmds: Array = pending_local_cmds.duplicate(true) if t == target_tick else []
		if !turns.has(t):
			turns[t] = {}
		turns[t][local_team] = cmds
		batch.append({"k": t, "c": cmds})
	pending_local_cmds.clear()
	last_sent_tick = target_tick
	return {"m": "turn", "s": local_team, "b": batch}

func receive_remote_turn(packet: Dictionary) -> void:
	var side: int = int(packet.get("s", 1 - local_team))
	var batch: Array = packet.get("b", [])
	for entry in batch:
		if !(entry is Dictionary):
			continue
		var t: int = int(entry.get("k", -1))
		if t < min_valid_tick:
			continue
		if !turns.has(t):
			turns[t] = {}
		turns[t][side] = entry.get("c", [])

func can_advance(tick: int) -> bool:
	var ready: bool = turns.has(tick) and turns[tick].has(0) and turns[tick].has(1)
	if !ready:
		if !waiting_for_peer:
			waiting_for_peer = true
			_wait_started_ms = Time.get_ticks_msec()
		wait_ms = Time.get_ticks_msec() - _wait_started_ms
	else:
		waiting_for_peer = false
		wait_ms = 0
	return ready

func consume_turn(tick: int) -> Dictionary:
	var raw: Dictionary = turns.get(tick, {0: [], 1: []})
	turns.erase(tick)
	min_valid_tick = maxi(min_valid_tick, tick + 1)
	var out: Dictionary = {0: [], 1: []}
	for s_i in 2:
		for cmd in raw.get(s_i, []):
			if cmd is Dictionary:
				var cid: int = int(cmd.get("_cid", 0))
				if cid > 0:
					if _executed_cids[s_i].has(cid):
						continue
					_executed_cids[s_i][cid] = tick
					_max_cid[s_i] = maxi(int(_max_cid[s_i]), cid)
					if _executed_cids[s_i].size() > 256:
						var oldest_key = _executed_cids[s_i].keys()[0]
						_executed_cids[s_i].erase(oldest_key)
					if s_i == local_team:
						_local_cmd_log.append({"tick": tick, "cmd": cmd.duplicate(true)})
						if _local_cmd_log.size() > 128:
							_local_cmd_log.pop_front()
			out[s_i].append(cmd)
	return out

func record_local_hash(tick: int, h) -> void:
	local_hashes[tick] = h if h is Dictionary else {"all": int(h)}
	_compare_hash(tick)

func receive_remote_hash(tick: int, h) -> void:
	remote_hashes[tick] = h if h is Dictionary else {"all": int(h)}
	_compare_hash(tick)

func _compare_hash(tick: int) -> void:
	if !local_hashes.has(tick) or !remote_hashes.has(tick):
		return
	var lh: Dictionary = local_hashes[tick]
	var rh: Dictionary = remote_hashes[tick]
	local_hashes.erase(tick)
	remote_hashes.erase(tick)
	var la: int = int(lh.get("all", 0))
	var ra: int = int(rh.get("all", 0))
	if la != ra:
		var bad: Array = []
		for pair in [["u", "units"], ["e", "economy"], ["b", "buildings"], ["w", "world"]]:
			if lh.has(pair[0]) and rh.has(pair[0]) and int(lh[pair[0]]) != int(rh[pair[0]]):
				bad.append(pair[1])
		desync_count += 1
		last_desync_tick = tick
		last_desync_subsystems = bad
		desync_detected.emit(tick, la, ra, bad)
	else:
		last_verified_tick = tick

# Comprehensive per-subsystem 64-bit FNV-1a checksums covering:
#   u: units (id, team, role, pos, hp, foe, order, goal, route, chain)
#   e: economy & spells (mana, hp, limits, training queues, cooldowns, wood, tide)
#   b: buildings, gates & fleet (team_lodges[0..1], gates, village sites, crafts)
#   w: world, projectiles & RNG (terrain samples, revision, flights, RNG states)
static func compute_subsystem_hashes(g) -> Dictionary:
	const SEED := -3750763034362895579
	var hu: int = _mix(_mix(SEED, int(g.tick_count)), int(g.next_unit_id))
	hu = _mix(hu, int(g.units.size()))
	for u in g.units:
		hu = _mix(hu, int(u.id))
		hu = _mix(hu, int(u.team))
		hu = _mix(hu, hash(u.role))
		hu = _mix(hu, roundi(u.p.x * 100.0))
		hu = _mix(hu, roundi(u.p.y * 100.0))
		hu = _mix(hu, roundi(u.hp * 10.0))
		hu = _mix(hu, int(u.get("foe", 0)))
		hu = _mix(hu, 1 if u.get("order", false) else 0)
		hu = _mix(hu, 1 if u.get("ship", false) else 0)
		hu = _mix(hu, int(u.get("transport", 0)))
		hu = _mix(hu, int(u.get("index", 0)))
		var rt_pts = u.get("route")
		if rt_pts is PackedVector2Array:
			hu = _mix(hu, rt_pts.size())
			for pt in rt_pts:
				hu = _mix(hu, roundi(pt.x * 100.0))
				hu = _mix(hu, roundi(pt.y * 100.0))
		var ch = u.get("chain", {})
		if ch is Dictionary and !ch.is_empty():
			hu = _mix(hu, int(ch.get("index", -9)))
			hu = _mix(hu, int(ch.get("direction", 1)))
			hu = _mix(hu, 1 if ch.get("loop", false) else 0)
			hu = _mix(hu, 1 if ch.get("waiting", false) else 0)
			var corig = ch.get("origin", Vector2.ZERO)
			if corig is Vector2:
				hu = _mix(hu, roundi(corig.x * 100.0))
				hu = _mix(hu, roundi(corig.y * 100.0))
			var cpts = ch.get("marks", [])
			if cpts is Array or cpts is PackedVector2Array:
				hu = _mix(hu, cpts.size())
				for cpt in cpts:
					if cpt is Vector2:
						hu = _mix(hu, roundi(cpt.x * 100.0))
						hu = _mix(hu, roundi(cpt.y * 100.0))
		else:
			hu = _mix(hu, -9)

	var he: int = SEED
	for s_i in 2:
		he = _mix(he, roundi(g.get_mana(s_i) * 100.0))
		he = _mix(he, roundi(g.get_hp(s_i) * 10.0))
		he = _mix(he, int(g.get_limit(s_i)))
		he = _mix(he, int(g.get_unit_count(s_i)))
		he = _mix(he, roundi(g.get_respawn(s_i) * 100.0))
		var q: Array = g.get_training(s_i)
		he = _mix(he, q.size())
		for job in q:
			he = _mix(he, hash(job.role))
			he = _mix(he, roundi(job.left * 100.0))
		var rt: Dictionary = g.get_ready_time(s_i)
		var keys := rt.keys()
		keys.sort()
		for k in keys:
			if float(rt[k]) > 0.0:
				he = _mix(he, hash(k))
				he = _mix(he, roundi(float(rt[k]) * 100.0))
	if g.expedition and g.village:
		he = _mix(he, int(g.village.wood[0]))
		he = _mix(he, int(g.village.wood[1]))
	if g.expedition and g.tide:
		he = _mix(he, int(g.tide.score[0]))
		he = _mix(he, int(g.tide.score[1]))
		he = _mix(he, int(g.tide.turns))
		he = _mix(he, roundi(g.tide.until * 10.0))
	elif g.mp_active:
		he = _mix(he, roundi(g.team_hold[0] * 100.0))
		he = _mix(he, roundi(g.team_hold[1] * 100.0))

	var hb: int = SEED
	for gate in g.gates:
		hb = _mix(hb, int(gate.own))
		hb = _mix(hb, roundi(gate.v * 1000.0))
	if g.get("team_lodges") is Array and g.team_lodges.size() >= 2:
		for s_i in 2:
			hb = _mix(hb, g.team_lodges[s_i].size())
			for l in g.team_lodges[s_i]:
				hb = _mix(hb, roundi(l.p.x * 100.0))
				hb = _mix(hb, roundi(l.p.y * 100.0))
				hb = _mix(hb, roundi(l.time * 100.0))
	if g.get("outposts") != null and g.outposts.get("records") is Array:
		var alive_posts: int = 0
		hb = _mix(hb, int(g.outposts.next))
		hb = _mix(hb, int(g.outposts.broken))
		for r in g.outposts.records:
			if !r.alive:
				continue
			alive_posts += 1
			hb = _mix(hb, int(r.id))
			hb = _mix(hb, int(r.side))
			hb = _mix(hb, hash(r.kind))
			hb = _mix(hb, roundi(r.p.x * 100.0))
			hb = _mix(hb, roundi(r.p.y * 100.0))
			hb = _mix(hb, roundi(r.hp * 10.0))
			hb = _mix(hb, roundi(r.max * 10.0))
		hb = _mix(hb, alive_posts)
	if g.expedition and g.village:
		hb = _mix(hb, g.village.sites.size())
		for site in g.village.sites:
			hb = _mix(hb, int(site.id))
			hb = _mix(hb, int(site.team))
			hb = _mix(hb, hash(site.state))
			hb = _mix(hb, roundi(site.hp * 10.0))
			hb = _mix(hb, roundi(site.progress * 100.0))
	if g.expedition and g.fleet:
		hb = _mix(hb, g.fleet.items.size())
		for c in g.fleet.items:
			hb = _mix(hb, int(c.id))
			hb = _mix(hb, int(c.team))
			hb = _mix(hb, roundi(c.p.x * 100.0))
			hb = _mix(hb, roundi(c.p.y * 100.0))
			hb = _mix(hb, roundi(c.hp * 10.0))
			hb = _mix(hb, c.passengers.size())
			for pax in c.passengers:
				hb = _mix(hb, int(pax.id) if pax is Dictionary and pax.has("id") else int(pax))

	var hw: int = _mix(SEED, int(g.world.revision))
	if g.world and g.world.get("rng"):
		hw = _mix(hw, int(g.world.rng.state))
	if g.basin and g.basin.get("rng"):
		hw = _mix(hw, int(g.basin.rng.state))
	hw = _mix(hw, g.flights.size())
	for f in g.flights:
		hw = _mix(hw, hash(f.get("kind", "")))
		var fq = f.get("q", Vector2.ZERO)
		if fq is Vector2:
			hw = _mix(hw, roundi(fq.x * 100.0))
			hw = _mix(hw, roundi(fq.y * 100.0))
	if g.get("incantations") is Array:
		for inc in g.incantations:
			if inc != null and inc.has_method("pack"):
				var ip: Dictionary = inc.pack()
				hw = _mix(hw, hash(str(ip.get("id", ""))))
				if !ip.is_empty():
					hw = _mix(hw, int(ip.get("caster", 0)))
					hw = _mix(hw, int(ip.get("start", 0)))
					hw = _mix(hw, int(ip.get("release", 0)))
					hw = _mix(hw, int(ip.get("impact", 0)))
					hw = _mix(hw, int(ip.get("voice", 0)))
					hw = _mix(hw, 1 if ip.get("launched", false) else 0)
					hw = _mix(hw, 1 if ip.get("paid", false) else 0)
					var ipos = ip.get("p", Vector2.ZERO)
					if ipos is Vector2:
						hw = _mix(hw, roundi(ipos.x * 100.0))
						hw = _mix(hw, roundi(ipos.y * 100.0))
					var iorig = ip.get("origin", Vector2.ZERO)
					if iorig is Vector2:
						hw = _mix(hw, roundi(iorig.x * 100.0))
						hw = _mix(hw, roundi(iorig.y * 100.0))
	if g.get("castings") is Array:
		for cst in g.castings:
			if cst != null and cst.has_method("pack"):
				var cp: Dictionary = cst.pack()
				hw = _mix(hw, hash(str(cp.get("id", ""))))
				if !cp.is_empty():
					hw = _mix(hw, int(cp.get("caster", 0)))
					hw = _mix(hw, int(cp.get("tries", 0)))
					hw = _mix(hw, int(cp.get("expires", 0)))
					var cpos = cp.get("p", Vector2.ZERO)
					if cpos is Vector2:
						hw = _mix(hw, roundi(cpos.x * 100.0))
						hw = _mix(hw, roundi(cpos.y * 100.0))
					var cgoal = cp.get("goal", Vector2.ZERO)
					if cgoal is Vector2:
						hw = _mix(hw, roundi(cgoal.x * 100.0))
						hw = _mix(hw, roundi(cgoal.y * 100.0))
	if g.get("climate") != null:
		# Hash ONLY the deterministic 40 Hz simulation climate (never FPS-dependent render interpolation).
		var cs = g.climate.get("sim_state")
		if cs is Vector4:
			hw = _mix(hw, roundi(cs.x * 1000.0))
			hw = _mix(hw, roundi(cs.y * 1000.0))
			hw = _mix(hw, roundi(cs.z * 1000.0))
			hw = _mix(hw, roundi(cs.w * 1000.0))
		hw = _mix(hw, roundi(float(g.climate.get("sim_dusk")) * 1000.0))
		hw = _mix(hw, roundi(float(g.climate.get("sim_erupt")) * 1000.0))
		hw = _mix(hw, roundi(float(g.climate.get("sim_spring")) * 1000.0))
		hw = _mix(hw, roundi(float(g.climate.get("sim_storm")) * 1000.0))
	# Sample terrain altitudes at bridges & key coordinates to catch land-bridge/quake drift.
	for bp in g.BRIDGES:
		hw = _mix(hw, roundi(g.world.altitude(bp) * 1000.0))
	for gp in g.GATES:
		hw = _mix(hw, roundi(g.world.altitude(gp) * 1000.0))

	var hall: int = _mix(_mix(_mix(_mix(SEED, hu), he), hb), hw)
	return {"all": hall, "u": hu, "e": he, "b": hb, "w": hw}

static func compute_state_hash(g) -> int:
	return int(compute_subsystem_hashes(g).all)

static func _mix(h: int, val: int) -> int:
	h = (h ^ val) * 1099511628211
	return h
