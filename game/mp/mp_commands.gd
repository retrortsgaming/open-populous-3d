extends RefCounted

# Canonical deterministic command serializer and executor for OpenPopulous3D.
# All commands validate ownership (u.team == side, site.team == side, c.team == side)
# and execute identically on every peer on the exact same lockstep tick.

static func ids_of(units: Array, side: int) -> Array:
	var out: Array = []
	for u in units:
		if u is Dictionary and u.get("hp", 0.0) > 0.0 and int(u.get("team", -1)) == side:
			out.append(int(u.id))
	out.sort()
	return out

static func resolve_units(g, ids: Array, side: int) -> Array:
	var out: Array = []
	for raw_id in ids:
		var u = g.by_id(int(raw_id))
		if u != null and u.hp > 0.0 and u.team == side:
			out.append(u)
	return out

static func execute_turn(g, turn_data: Dictionary) -> void:
	# Never allow single-player test/cheat flags inside multiplayer execution.
	if g.testing:
		g.testing = false
	if g.free_play:
		g.free_play = false
	# Always execute Team 0 commands, then Team 1 commands for strict determinism.
	for side in [0, 1]:
		var cmds: Array = turn_data.get(side, [])
		for cmd in cmds:
			if cmd is Dictionary:
				execute(g, side, cmd)

static func execute(g, side: int, cmd: Dictionary) -> void:
	var kind: String = str(cmd.get("t", ""))
	match kind:
		"send":
			_exec_send(g, side, cmd)
		"halt":
			_exec_halt(g, side, cmd)
		"waypoint":
			_exec_waypoint(g, side, cmd)
		"train":
			_exec_train(g, side, cmd)
		"refund":
			g.refund(str(cmd.get("id", "")), side)
		"cast":
			_exec_cast(g, side, cmd)
		"abort_cast":
			var c = g.get_casting(side)
			if c and c.id != "":
				c.abort()
			var inc = g.get_incantation(side)
			if inc and inc.active():
				inc.interrupt("Chant cancelled.")
		"pour":
			if g.worship and g.worship.stores and g.worship.stores.has_method("toggle"):
				g.worship.stores.toggle(str(cmd.get("id", "")), side)
		"rally":
			_exec_rally(g, side, cmd)
		"cancel_site":
			if g.village:
				g.village.cancel_site(int(cmd.get("site", 0)), side)
		"ferry_board":
			_exec_ferry_board(g, side, cmd)
		"ferry_move":
			_exec_ferry_move(g, side, cmd)
		"work_call":
			if g.village:
				g.village.call_to_work(side)
		"spy_order":
			_exec_spy_order(g, side, cmd)
		"watch_garrison":
			_exec_watch_garrison(g, side, cmd)
		"watch_release":
			_exec_watch_release(g, side, cmd)
		"attack_wolf":
			_exec_attack_wolf(g, side, cmd)
		"pause":
			g.mp_toggle_pause_synced(side)
		"forfeit":
			if g.state == "play":
				g.mp_winner = 1 - side
				if g.expedition and g.tide:
					g.tide.ended = ("Blue" if side == 0 else "Red") + " forfeited the match."
				g.finish((1 - side) == g.local_team)

static func _vec2(cmd: Dictionary, key: String = "p"):
	if !cmd.has(key):
		return null
	var v = cmd[key]
	if v is Vector2:
		return v
	if v is Array and v.size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return null

static func _exec_send(g, side: int, cmd: Dictionary) -> void:
	var p = _vec2(cmd, "p")
	if p == null:
		return
	var forced: bool = bool(cmd.get("f", false))
	var meet: bool = bool(cmd.get("m", false))
	var group := resolve_units(g, cmd.get("u", []), side)
	if group.is_empty():
		return
	var lead = g.get_leader(side)
	if lead != null and group.has(lead):
		var c = g.get_casting(side)
		if c:
			c.clear()
	# Worship stones / cells / cradle interaction
	if !meet and !forced and g.worship:
		var s = g.worship.vigils.near(p, .75)
		if s != null and s.state not in ["sinking", "spent"]:
			g.worship.vigils.command(s, group)
			return
		var pen = g.worship.cells.near(p)
		if pen != null:
			g.worship.cells.command(pen, group)
			return
		if g.expedition and g.stage_index < 0:
			var home = g.worship.cradle.near(p, side)
			if home != null and g.worship.cradle.command(home, group):
				return
	var at_gate := false
	for gate in g.gates:
		if !meet and p.distance_to(gate.p) < 2.7:
			p = gate.p
			at_gate = true
			break
	if !at_gate and !forced and !meet:
		if g.village and g.village.work_order(p, side, group):
			return
		if g.mark_foe(p, side, group):
			return
	if !at_gate and g.world.altitude(p) < .1:
		if side == g.local_team:
			g.reject("Deep water. Use Upwell to raise a path.")
		return
	var accepted := 0
	var anchor = p if at_gate or meet else g.waypoints.stance(p)
	var marker = p
	for i in group.size():
		var u = group[i]
		if u.ship:
			continue
		g.waypoints.cancel(u)
		g.combat.unpin(u)
		if g.expedition:
			if g.fleet:
				g.fleet.release(u)
			if u.role == "hand":
				g.village.clear_job(u)
				u.auto_work = false
		var radial := Vector2.from_angle(2.4 * i) * (1.85 + minf(1.59, .094 * i) if at_gate else .52 * sqrt(i))
		var goal = p + radial
		if !at_gate:
			goal = anchor if i == 0 else g.waypoints.stance(goal)
		var direct: bool = forced or u.role in ["hand", "turncoat"]
		if g.order(u, goal, direct) or (goal != anchor and g.order(u, anchor, direct)):
			accepted += 1
			if !at_gate and group.size() == 1:
				marker = u.goal
			if g.expedition:
				u.anchor = u.goal
	if side == g.local_team:
		if accepted == 0:
			g.reject("No land route yet. Raise the seabed across the gap.")
			return
		g.clickmark = marker
		g.marking = 1.25
		g.mixbus.say("move")
		g.mixbus.pick("move")
		g.inform(("Meeting settlers" if meet else ("Moving" if forced else ("Securing the sun gate" if at_gate else "Attack move"))) + "    /    " + str(accepted) + " moving", 1.6)

static func _exec_halt(g, side: int, cmd: Dictionary) -> void:
	var craft_id: int = int(cmd.get("craft", 0))
	if craft_id > 0 and g.fleet:
		var craft = g.fleet.get_craft(craft_id)
		if craft != null and craft.team == side:
			var prev = g.fleet.current
			g.fleet.current = craft_id
			g.fleet.halt()
			g.fleet.current = prev
			return
	var group := resolve_units(g, cmd.get("u", []), side)
	var lead = g.get_leader(side)
	if lead != null and group.has(lead):
		var c = g.get_casting(side)
		if c:
			c.clear()
		var inc = g.get_incantation(side)
		if inc:
			inc.interrupt()
	for u in group:
		if u.ship or u.garrison:
			continue
		if g.covenant and u.role == "mender":
			g.covenant.interrupt(u)
		if g.covert and u.role == "turncoat":
			g.covert.drop(u)
		g.waypoints.cancel(u)
		g.combat.unpin(u)
		if g.expedition:
			if g.fleet:
				g.fleet.release(u)
			if u.role == "hand":
				g.village.clear_job(u)
				u.auto_work = false
		u.index = 0
		u.route = PackedVector2Array()
		u.order = false
		g.combat.stop_attack(u)
		u.goal = u.p
		u.speed = 0.0
		u.stay = u.p
	if side == g.local_team:
		g.mixbus.fx("click", .28)
		g.inform("Holding here", 1.3)

static func _exec_waypoint(g, side: int, cmd: Dictionary) -> void:
	var p = _vec2(cmd, "p")
	if p == null:
		return
	var group := resolve_units(g, cmd.get("u", []), side)
	if group.is_empty():
		return
	var patrol: bool = bool(cmd.get("patrol", false))
	g.waypoints.command(p, patrol, side, group)

static func _exec_train(g, side: int, cmd: Dictionary) -> void:
	var id: String = str(cmd.get("id", ""))
	var why: String = g.can_arm(id, side)
	if why != "":
		if side == g.local_team:
			g.reject(why)
		return
	var item = g.A.ACTIONS[id]
	if item.kind != "train":
		return
	var producer: int = int(cmd.get("prod", 0))
	if producer <= 0 and g.rally:
		producer = g.rally.source_id(id, side)
	g.charge(id, side)
	var queue: Array = g.get_training(side)
	queue.append({
		"role": id,
		"producer": producer,
		"left": .075 if g.testing else item.duration,
		"light": 0 if g.testing else item.light,
		"wood": item.get("wood", 0) if g.expedition and !g.testing else 0
	})
	if side == g.local_team:
		g.mixbus.fx("click", .55)
		g.inform(item.title + " training   /   " + str(queue.size()) + " in queue")

static func _exec_cast(g, side: int, cmd: Dictionary) -> void:
	var id: String = str(cmd.get("id", ""))
	var p = _vec2(cmd, "p")
	if id == "":
		return
	if id == "slack":
		var lead = g.get_leader(side)
		if !lead or lead.ship:
			if side == g.local_team:
				g.reject("Bring your navigator ashore first.")
			return
		var why_slack: String = g.can_arm(id, side)
		if why_slack != "":
			if side == g.local_team:
				g.reject(why_slack)
			return
		g.apply_cast(id, lead.p, side)
		return
	if p != null and id == "upwell":
		for ford in g.active_crossings:
			if ford.distance_to(p) < g.keepout.RIPPLE:
				p = ford
	if id == "campfire":
		var group := resolve_units(g, cmd.get("u", []), side)
		if group.is_empty():
			return
		var saved_chosen = g.chosen
		g.chosen = group
		if g.council and g.council.reason(p) == "":
			g.council.post(p)
		g.chosen = saved_chosen
		return
	var why: String = g.reason(p, id, side)
	if why != "":
		if side == g.local_team:
			g.reject(why)
		return
	var item = g.A.ACTIONS[id]
	if item.kind == "spell":
		var c = g.get_casting(side)
		if c and c.distant(id, p):
			c.begin(id, p)
			return
		if c:
			c.clear()
	if side == g.local_team:
		g.armed = ""
	g.apply_cast(id, p, side)

static func _exec_rally(g, side: int, cmd: Dictionary) -> void:
	if !g.rally:
		return
	var prod: int = int(cmd.get("prod", 0))
	if bool(cmd.get("clear", false)):
		g.rally.points.erase(prod)
		if side == g.local_team:
			g.inform("Rally point cleared.", 1.6)
		return
	var p = _vec2(cmd, "p")
	if p != null:
		g.rally.assign(prod, p, side)

static func _exec_ferry_board(g, side: int, cmd: Dictionary) -> void:
	if !g.fleet:
		return
	var c = g.fleet.get_craft(int(cmd.get("craft", 0)))
	if c == null or c.team != side:
		return
	var group := resolve_units(g, cmd.get("u", []), side)
	if !group.is_empty():
		g.fleet.request(c, group)

static func _exec_ferry_move(g, side: int, cmd: Dictionary) -> void:
	if !g.fleet:
		return
	var craft_id: int = int(cmd.get("craft", 0))
	var c = g.fleet.get_craft(craft_id)
	if c == null or c.team != side:
		return
	var prev = g.fleet.current
	g.fleet.current = craft_id
	if bool(cmd.get("unload", false)):
		g.fleet.unload()
	else:
		var p = _vec2(cmd, "p")
		if p != null:
			g.fleet.intent(p)
	g.fleet.current = prev

static func _exec_spy_order(g, side: int, cmd: Dictionary) -> void:
	if !g.covert:
		return
	var group := resolve_units(g, cmd.get("u", []), side)
	var crew := group.filter(func(u): return u.role == "turncoat")
	if crew.is_empty():
		return
	var kind: String = str(cmd.get("kind", ""))
	var tid: int = int(cmd.get("tid", 0))
	var target = g.combat.watch.get_id(tid) if kind == "tower" else (g.village.registry.get(tid) if g.village else null)
	if target == null:
		return
	var saved_chosen = g.chosen
	g.chosen = group
	g.covert.send(crew, kind, target)
	g.chosen = saved_chosen

static func _exec_watch_garrison(g, side: int, cmd: Dictionary) -> void:
	if !g.combat or !g.combat.watch:
		return
	var group := resolve_units(g, cmd.get("u", []), side)
	if group.is_empty():
		return
	var t = g.combat.watch.get_id(int(cmd.get("tower", 0)))
	if t == null:
		return
	if t.team == side and g.expedition:
		var saved_chosen = g.chosen
		g.chosen = group
		g.combat.watch.call_archer(t)
		g.chosen = saved_chosen
	elif t.team == 1 - side:
		g.combat.direct("tower", t, group, side)

static func _exec_watch_release(g, side: int, cmd: Dictionary) -> void:
	if !g.combat or !g.combat.watch:
		return
	var t = g.combat.watch.get_id(int(cmd.get("tower", 0)))
	if t != null and t.team == side:
		g.combat.watch.release(t)

static func _exec_attack_wolf(g, side: int, cmd: Dictionary) -> void:
	if !g.combat:
		return
	var group := resolve_units(g, cmd.get("u", []), side)
	if group.is_empty():
		return
	var wolf = g.combat.resolve("wolf", int(cmd.get("wolf", 0)))
	if wolf == null:
		return
	var lead = g.get_leader(side)
	if lead != null and group.has(lead):
		var c = g.get_casting(side)
		if c:
			c.clear()
	g.combat.direct("wolf", wolf, group, side)
