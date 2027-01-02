extends RefCounted

# A light check of the world for a match between several PCs. Six short
# numbers: clock, people, land, camps, craft, magic. The first one that differs
# says where to look. It reads the
# rules only: no selection, groups, camera, armed power, sound or picture.
static var level={} # the height map of one revision: reading it each time would cost most
const PARTS=["clock","people","land","camps","craft","magic"]

static func text(g)->String:
	var out=PackedStringArray()
	for part in parts(g):out.append("%08x"%part)
	return "-".join(out)

static func parts(g)->Array:
	return [hash(clock(g)),hash(people(g)),hash(land(g)),hash(camps(g)),hash(craft(g)),hash(magic(g))]

static func clock(g)->Array:
	if g.shared:return tribes(g)
	var a=[g.tick_count,g.state in ["won","lost"],g.elapsed,g.mana,g.hp,g.hold,g.regen,g.respawn,g.limit,g.player_count,g.dead,g.ai_timer,
		g.next_unit_id,g.next_shot,g.wave,g.next_wave,g.map_seed,g.leader.id if g.leader else 0,g.orders.minded,g.ready_time]
	for job in g.training:a.append_array([job.role,job.producer,job.left])
	for gate in g.gates:a.append_array([gate.v,gate.own])
	if g.mage:a.append_array(g.mage.stamp())
	return a

# A shared match: the same for every tribe, whoever sits at this PC. What
# belongs to the local player only (own and v of a gate) stays out.
static func tribes(g)->Array:
	var a=[g.tick_count,g.state in ["won","lost"],g.elapsed,g.hold,g.next_unit_id,g.next_shot,g.map_seed,g.orders.minded]
	for t in g.tribes.list:
		a.append_array([t.row,g.tribes.side[t.row],t.hp,t.mana,t.regen,t.respawn,t.limit,t.edge,t.player_count,t.dead,t.lost,t.out,t.beaten_by,t.leader.id if t.leader else 0,t.ready_time])
		for job in t.training:a.append_array([job.role,job.producer,job.left])
	for gate in g.gates:a.append_array([gate.row,gate.side,gate.w])
	if g.bots:a.append_array(g.bots.stamp())
	if g.mage:a.append_array(g.mage.stamp())
	return a

static func people(g)->Array:
	var a=[]
	for u in g.units:
		a.append_array([u.id,u.team,u.role,u.p,u.hp,u.goal,u.index,u.route.size(),u.order,u.air,u.stun,u.cast,u.delay,u.ship,u.target])
		if g.shared:a.append_array([u.get("vow",0),u.get("vow_on",false),u.get("kneel",0)])
		if g.shared and !u.chain.is_empty():a.append_array([u.chain.index,u.chain.direction,u.chain.marks,u.chain.get("acts"),u.chain.get("hunt"),u.chain.waiting])
		if u.role=="hand":a.append_array([u.get("task"),u.get("job"),u.get("cargo"),u.get("auto_work"),u.get("idle",0),u.get("own_work",false),u.get("flagged"),u.get("stay"),u.get("after_delivery",{}).get("id",0)])
	if g.shared and g.wildlife:
		for w in g.wildlife.wolves:
			a.append_array([w.id,w.p,w.hp,w.target,w.goal,w.leaving,w.get("out",false)])
			a.append_array([w.mode,w.den,w.calm,w.get("ring",0),w.get("fed",0),w.get("meal",0),w.get("eager",0),w.get("flank",.0),w.get("via",Vector2.ZERO)])
		if g.wildlife.fair:a.append_array(g.wildlife.fair.stamp())
	return a

static func land(g)->Array:
	var w=g.world
	# Flatten Land clears trees: the wood that is left decides what builders do.
	return [w.revision,w.edits.size(),w.occupied.size(),_height(w),w.clearings.size(),w.clearings[-1].slice(0,2) if w.clearings else []]+([g.roads.keys()] if g.shared else [])

# The ground changes only with a new revision, so it is read once for each.
static func _height(w)->int:
	var key=[w.get_instance_id(),w.revision,w.edits.size()]
	if level.get("key")!=key:
		level.key=key
		level.value=hash(w.heights.get_data())
	return level.value

static func camps(g)->Array:
	var a=[]
	if g.village:
		var v=g.village
		a.append_array([v.wood,v.beds,v.halls,v.next_site,g.tribes.list[1].hp,v.hand_count,v.spent])
		for s in v.sites:a.append_array([s.id,s.team,s.kind,s.state,s.level,s.hp,s.progress,s.builders])
	for l in g.lodges:a.append_array([l.p,l.time])
	for t in g.climate.towers:
		a.append_array([t.id,t.team,t.hp,t.get("gunner",0)])
		# The archers in a lookout: who, where on the ladder or the platform, at whom.
		if g.shared:a.append_array([t.get("station",""),t.get("climb",.0),t.get("step_angle",.0),t.clock,t.lock])
		for s in t.get("mates",[]):a.append_array([s.gunner,s.station,s.climb,s.step_angle,s.side,s.called,s.aim_lock,s.aim_clock])
		if !t.get("mates",[]).is_empty():a.append_array([t.side,t.called,t.aim_lock,t.aim_clock])
	if g.rally:a.append(g.rally.points)
	if g.shared and g.tide:a.append(g.tide.held)
	elif g.tide:a.append_array([g.tide.score,g.tide.bank_ticks,g.tide.turns,g.tide.until])
	return a

static func craft(g)->Array:
	var a=[]
	if g.fleet:
		a.append(g.fleet.next_id)
		for c in g.fleet.items:a.append_array([c.id,c.team,c.p,c.hp,c.phase,c.alt,c.index,c.passengers,c.waiting,c.delay,c.boarding])
		# Who makes way for whom, and how she lies: that decides where boats go next.
		if g.shared:
			for c in g.fleet.items:a.append_array([c.heading,c.velocity,c.dst,c.get("held",0),c.get("aside"),c.target,c.queued,c.get("mark"),c.get("legs"),c.get("bow")])
	if g.scout:a.append_array([g.scout.p,g.scout.target])
	return a

static func magic(g)->Array:
	var a=[]
	for t in (g.tribes.list if g.shared else [g.tribes.now]):a.append_array([t.casting.id,t.casting.target,t.casting.caster])
	a.append(g.flights.size())
	for t in (g.tribes.list if g.shared else [g.tribes.now]):
		if t.incantation:a.append(t.incantation.pending)
	for f in g.flights:
		a.append_array([f.get("p"),f.get("q")])
		if f.kind=="fireball":a.append_array([f.age,f.duration,f.to,f.side])
	if g.rites:a.append_array([g.rites.zones.size(),g.rites.fires.trees.stamp()])
	if g.worship:
		a.append(g.worship.stores.sides)
		for s in g.worship.vigils.stones:
			a.append_array([s.id,s.state])
			if g.shared:a.append_array([s.p,s.side,s.progress,s.rest,s.at,s.done,s.get("work",[]),s.gift,s.count])
	return a
