extends RefCounted

# A cursor previews the first real command at the point. In particular a
# green door means the selected group contains an archer who can
# use this ladder. A simple hand means click for details or selection.
const A=preload("res://catalogue.gd")
var g
var h
var cached=false
var current_key=[]
var current_kind=""
var next_sample=0
var work_key=[]
var next_work=0
var work_kind=""
var ship_key=[]
var next_ship=0
var ship_aim=Vector2.ZERO
var ship_still=0
var ship_kind=""
var way_key=[]
var next_way=0
var way_kind=""

func _init(game):
	g=game
	h=game.hud

func resolve(s,shift=false,ctrl=false,alt=false,throttle=false):
	cached=throttle
	if g.exit_requested or g.booting or g.constructing or (g.port and g.port.visible):
		return "wait"
	if g.lobby and g.lobby.visible:
		for pair in g.lobby.buttons:
			if pair[1].has_point(s):return "hand"
		if g.lobby.covering() or g.lobby.ends.bar.has_point(s):return "arrow"
	if g.state in ["won","lost"] and g.ending_alpha()<.8:return "arrow"
	if g.lesson and g.lesson.is_open() and g.lesson.bounds.has_point(s):
		return "hand" if g.lesson.hit(s)!="" else "arrow"
	if g.state=="play" and !h.book.showing():
		if g.rotating:return "rotate"
		if g.drag!=null and s.distance_squared_to(g.drag)>36.:return "drag"
	if h.visible and !g.photo:
		for pair in h.buttons:
			if h.hit(pair[0],pair[1],s):
				if g.state!="play" or h.book.showing():return "hand"
				return button(pair[0],s,shift,ctrl,alt)
	if g.state!="play" or !h.visible or h.book.showing() or g.photo:return "arrow"
	if s.x<h.RAIL_WIDTH or h.orders.context.has_point(s):return "arrow"
	var p=g.pointed if s.is_equal_approx(g.cursor) else g.surface(s)
	if g.armed!="":
		if !s.is_equal_approx(g.cursor):
			if g.armed=="upgrade":p=h.project_point(s,p)
			elif g.armed=="kinship":p=h.recruit_point(s,p)
		var spell=A.ACTIONS[g.armed].kind=="spell"
		var reason=h.aim_status() if throttle and s.is_equal_approx(g.cursor) else g.reason(p,g.armed)
		if reason!="" and !(spell and g.later.soon(g.armed,reason)):return "forbidden" if spell else "invalid"
		return "target" if spell else "build"
	if !throttle:return world(s,p,shift,ctrl,alt)
	# Re-query an unmoving pointer for new arrivals and deaths. Never use a
	# cached command when the user changes selection, modifiers or position.
	var stamp=Time.get_ticks_msec()
	var key=[s,p,shift,ctrl,alt,g.world.get_instance_id(),g.world.revision,unstable(),ownership()]
	if key!=current_key or stamp>=next_sample:
		current_key=key
		next_sample=stamp+43
		current_kind=world(s,p,shift,ctrl,alt)
	return current_kind

# During live reshaping, reachable() must temporarily fall back to a
# full A* solve. Hover never spends one of those solves per selected person.
# Only presentation pauses. Input and its exact path query stay immediate.
func unstable():
	return cached and (g.world.probing or !g.world.edits.is_empty())

func ownership():
	var stamp=1 if h.discovery.scouting() else 0
	if h.orders.producing():stamp+=3127+h.orders.producer_id()*4547
	if g.fleet:stamp+=hash(g.fleet.squad)
	for u in g.chosen:stamp=(stamp*397+u.id)&0x7fffffff
	return stamp

func button(id,s,shift,ctrl,alt):
	if id=="map":return chart(s,shift,ctrl,alt)
	if id in ["withdraw_watch","withdraw_one","leave_scout"]:return "exit"
	if id=="unload" and g.fleet:
		var c=g.fleet.selected()
		if c and c.dock!=null and g.world.passable(c.dock):return "exit"
		return "hand"
	if id=="hero" and (g.respawn>0. or g.leader==null):return "invalid"
	if id=="expand_site":
		var site=g.village.registry.get(g.village.selected) if g.village else null
		if !site or site.team!=g.me or site.state!="ready":return "invalid"
		return "build" if g.reason(site.p,"upgrade")=="" else "invalid"
	if A.ACTIONS.has(id) and g.armed!=id and g.shows(id)!="":
		if A.ACTIONS[id].kind=="train" and g.training.any(func(job):return job.role==id):return "hand"
		return "invalid"
	return "hand"

func chart(s,shift,ctrl,alt):
	# A left map click focuses the camera. It never casts an armed spell.
	if g.armed!="":return "hand"
	var p=(s-h.mapbox.get_center())/h.mapbox.size*g.world.view
	if h.discovery.scouting():return "fly"
	if h.orders.producing():
		for gate in g.gates:
			if p.distance_to(gate.p)<5.4:p=gate.p
		return "go" if g.rally.preview(p)=="" else "invalid"
	if g.chosen.is_empty() and !(g.fleet and g.fleet.current):return "hand"
	if !shift and !ctrl and !alt and !g.chosen.is_empty() and !h.discovery.full():
		var camp=h.discovery.map_camp(s)
		if camp:return travel(camp.p,false,true)
	for gate in g.gates:
		if p.distance_to(gate.p)<5.4:p=gate.p
	if (shift or alt) and !g.chosen.is_empty():return way(p,alt)
	return ground(p,ctrl)

func world(s,raw,shift,ctrl,alt):
	var p=raw
	# main._input snaps visible gate heads to the flag on right click.
	for gate in g.gates:
		if g.visible_at(gate.p) and (g.position2(gate.p,1.45).distance_to(s)<maxf(21.,1450./g.distance) or g.position2(gate.p,3.2).distance_to(s)<38.):p=gate.p
	if h.discovery.scouting():
		return "fly" if p is Vector2 and p.is_finite() and !g.front else "invalid"
	if h.orders.producing():
		if g.rally.is_reset(s,p):return "hand"
		return "go" if p!=null and g.rally.preview(p)=="" else "invalid"
	var people=!g.chosen.is_empty()
	# From here on "shift" means: go there and do not stop to fight. That is Ctrl.
	if shift and !alt and p!=null and (people or g.fleet and g.fleet.current):return point(s,p)
	if people and alt and p!=null:return way(p,true)
	shift=ctrl
	ctrl=false
	if people and !shift and g.covert and g.expedition and p!=null:
		var secret=g.covert.pointer_kind(s,p)
		if secret!="":return secret
	if !shift and !ctrl and !alt and (people or g.fleet and g.fleet.current):
		var pair=g.foe_under(s,raw)
		if g.can_strike(pair):return "attack"
	var watch0=g.combat.watch.crew
	var tower=g.combat.watch.pick(s) if !shift and (people or g.expedition) else null
	if tower and people:
		if tower.team<0 and tower.gate>=0:return ground(g.gates[tower.gate].p,false)
		if g.tribes.is_enemy(g.me,tower.team):return attack("tower",tower)
		if tower.team==g.me and g.expedition and g.chosen.any(func(u):return watch0.guard(u)):
			return ladder(tower)
	if people and !shift and !ctrl and !alt:
		var wolf=g.combat.wolf_at(s)
		if wolf:return attack("wolf",wolf)
	var c=g.fleet.at_screen(s,false) if g.fleet else null
	if people and !shift and c:
		if c.team==g.me:return boarding(c)
		return hostile(c.p,true)
	if people and !shift and !ctrl and !alt and !g.basin.active_view() and !(g.expedition and tower and tower.team==g.me):
		var settler=h.discovery.settler_at(s,raw)
		if settler and !h.discovery.friendly_at(s):
			if h.discovery.full():return "invalid"
			return travel(settler.p,false,true)
	if !shift and !ctrl and !alt and !(g.fleet and g.fleet.current):
		var prize=prize_at(s,raw)
		if prize!=null:return travel(prize,true,true) if people else "recruit"
	if g.fleet and g.fleet.current:
		var own=g.fleet.selected()
		if own and own.air and !people and !shift and g.fleet.picked().any(func(o):return o.air and !o.passengers.is_empty() and g.fleet.on_balloon(o,s)):return "land_air"
		if !people:return ground(p,shift)
	if people and !shift and g.fleet:p=h.project_point(s,p)
	# Selection takes the place of a generic move arrow over your own
	# people and buildings. Explicit work, attack and transit take priority.
	if people and p!=null:
		var kind=ground(p,shift)
		if kind!="go" or shift:return kind
	if c and c.team==g.me:return "select"
	if g.scout and g.scout.at_screen(s):return "select"
	if tower and g.expedition and tower.team==g.me:return "select"
	if h.discovery.friendly_at(s):return "select"
	if !people and !shift and !g.basin.active_view() and h.discovery.settler_at(s,raw):
		return "invalid" if h.discovery.full() else "recruit"
	if !g.expedition and g.get("rally") and g.rally.home_at(s):return "select"
	if g.village and (!shift or !people) and h.pick_site(s,raw):return "select"
	return ("go" if p!=null else "invalid") if people else "arrow"

func ladder(t):
	var watch=g.combat.watch
	if watch.crew.room(t)<=0 or !watch.crew.accessible(t):return "invalid"
	for u in g.chosen:
		if u.team!=t.team or !watch.eligible(u):continue
		if unstable() or g.world.reachable(u.p,t.hatch_p):return "enter"
	return "invalid"

func boarding(c):
	var spot=c.dock
	# A balloon in flight waits for them as soon as they are sent to her.
	if c.air and (spot==null or c.phase=="moving") and c.phase in ["idle","moving"]:spot=c.p if g.fleet.dry(c.p,c.id) else null
	if c.phase in ["unloading","beached"] or c.phase=="moving" and !c.air or spot==null or !g.world.passable(spot):return "invalid"
	for u in g.chosen:
		if u.hp<=0 or u.ship or u.transport==c.id or u.team!=c.team or u.role=="echo" or u.garrison or u.reserved_watch or u.get("trance",.0)>.0 or u.home_phase or u.panic or u.debark>0. or u.drown>.0:continue
		if unstable():return "board_air" if c.air else "board"
		if g.fleet.available(c)<=0 and !g.fleet.accepts_reserve(c,u):continue
		if g.world.reachable(u.p,spot):return "board_air" if c.air else "board"
	return "invalid"

func navigation(c,p):
	# While the ground moves or the way is not known yet: what it will most likely be.
	var guess="fly" if c.air else ("sail" if g.world.altitude(p)<-.05 else "arrow")
	if unstable():return guess
	if (c.air or g.world.altitude(p)<.13) and !g.fleet.basket.crew(c).is_empty():
		var foe=g.foe_at(p)
		if foe and !(foe[0]=="site" and g.combat.protected_hearth(foe[1])):return "attack"
	var now=Time.get_ticks_msec()
	var key=[g.world.get_instance_id(),g.world.revision,c.id,c.phase,c.passengers.size(),Vector2i((p*2.).round()),g.world.altitude(p)>=.13]
	if cached and !ship_key.is_empty() and ship_key[0]==key[0] and ship_key[2]==c.id:
		# A single safe position must not flash on and off as the pointer
		# sweeps across an inlet. Ask for the new route once the aim settles.
		if p.distance_squared_to(ship_aim)>.002:
			ship_aim=p
			ship_still=now+58
		if key!=ship_key and now<ship_still:return guess
		if now<next_ship:return ship_kind if key==ship_key else guess
	var route=g.fleet.route_preview(c,p,true)
	var id="fly" if c.air else "sail"
	if route.error!="":id="invalid"
	elif route.pending:id=guess
	elif !route.queued and route.is_land and !c.passengers.is_empty():id="land_air" if c.air else "land"
	if cached:
		ship_key=key
		ship_aim=p
		ship_still=0
		next_ship=now+104
		ship_kind=id
	return id

# What a route point there would be.
func point(s,p):
	var tower=g.combat.watch.pick(s)
	if tower and g.tribes.is_enemy(g.me,tower.team) or g.combat.wolf_at(s):return "attack"
	var c=g.fleet.at_screen(s,false) if g.fleet else null
	if c and c.team!=g.me:return "attack"
	if c and !g.chosen.is_empty():return "board_air" if c.air else "board"
	if !g.foe_at(p).is_empty():return "attack"
	if g.fleet and g.fleet.current and (g.chosen.is_empty() or g.world.altitude(p)<.12):return navigation(g.fleet.selected(),p)
	if g.worship and g.worship.at_screen(s) or g.village and g.village.work_preview(p) not in ["","invalid"]:return "go"
	return way(p,false)

func way(p,patrol):
	if unstable():
		if g.basin.close(p):return "invalid"
		for gate in g.gates:
			if gate.p.distance_squared_to(p)<7.29:return "go"
		return "invalid" if g.world.altitude(p)<.12 else "go"
	var now=Time.get_ticks_msec()
	var key=[g.world.get_instance_id(),g.world.revision,p,patrol,ownership()]
	if cached and key==way_key and now<next_way:return way_kind
	var id="go" if g.waypoints.preview(p,patrol) else "invalid"
	if cached:
		way_key=key
		next_way=now+106
		way_kind=id
	return id

func work(p):
	if unstable():
		var s=g.village.nearby(p,g.me,.62)
		if s and (s.state!="ready" or g.village.health(s)<s.max):return "arrow"
		return "arrow" if g.village.lot_at(p) else ""
	var now=Time.get_ticks_msec()
	var key=[g.world.get_instance_id(),g.world.revision,p,ownership()]
	if cached and key==work_key and now<next_work:return work_kind
	var id=g.village.work_preview(p)
	if cached:
		work_key=key
		next_work=now+108
		work_kind=id
	return id

func hostile(p,strict=false):
	var pair=g.foe_at(p)
	var kind=attack(pair[0],pair[1]) if pair else ""
	return "invalid" if strict and kind=="" else kind

func attack(kind,foe):
	var mark=g.combat.resolve(kind,foe.id)
	if mark:
		for u in g.chosen:
			if g.tribes.is_ally(mark.team,u.team) or !g.combat.fighter(u,u.team==g.me):continue
			if kind=="unit" and mark.veil and mark.p.distance_squared_to(u.p)>2.1025:continue
			if kind=="craft" and u.attack_style=="guardian" and mark.air and mark.alt>g.world.altitude(u.p)+.783:continue
			return "attack"
	if kind in ["tower","wolf"] or (kind=="site" and g.combat.protected_hearth(foe)):return "invalid"
	return ""

# Everything on the map one can win over by going there: gates that are not
# ours, every worship stone that still gives, the pens with people in them and
# the places a story step asks for. They all show the taking hand, with or
# without a group selected. Free people have it already, see settler_at.
func prize_at(s,raw):
	if g.basin.active_view() or h.discovery.friendly_at(s):return null
	var near=maxf(21.,1450./g.distance)
	for gate in g.gates:
		if gate.own==1 or !g.visible_at(gate.p):continue
		if g.position2(gate.p,1.45).distance_to(s)<near or g.position2(gate.p,3.2).distance_to(s)<38. or (raw!=null and raw.distance_to(gate.p)<2.7):return gate.p
	if g.get("worship"):
		var stone=g.worship.at_screen(s)
		if stone==null and raw!=null:stone=g.worship.vigils.near(raw,.75)
		if stone!=null and stone.state not in ["sinking","spent","sunk"]:
			# With people selected the hand is a promise: not on a stone that rests,
			# and not on one that only listens to the Navigator without them.
			if g.chosen.is_empty():return stone.p
			if g.worship.vigils.refuse(stone)=="" and (!g.worship.vigils.KINDS[stone.kind].hero or g.chosen.any(func(u):return u.hero)):return stone.p
			return null
		if raw!=null and !g.worship.slack.on:
			var pen=g.worship.cells.near(raw)
			if pen!=null:return pen.p
	if g.get("mission") and g.mission.has_method("scene_job") and !g.mission.state.end:
		var job=g.mission.scene_job()
		for c in job.calls() if job else []:
			if g.visible_at(c.p) and (g.position2(c.p,c.get("h",.5)).distance_to(s)<40. or (raw!=null and raw.distance_to(c.p)<1.1)):return c.p
	return null

func ground(p,forced):
	if p==null or g.basin.close(p):return "invalid"
	if g.fleet:
		var current=g.fleet.selected()
		if current and (g.chosen.is_empty() or g.world.altitude(p)<.1 and hostile(p)==""):return navigation(current,p)
		if !g.chosen.is_empty():
			for c in g.fleet.items:
				if c.team==g.me and c.p.distance_to(p)<1.18:return boarding(c)
	if g.chosen.is_empty():return "hand"
	for gate in g.gates:
		if p.distance_to(gate.p)<2.7:return travel(gate.p,true,gate.own!=1)
	if !forced:
		if g.village and g.chosen.any(func(u):return u.role=="hand" and !u.ship):
			var job=work(p)
			if job!="":return job
		var mark=hostile(p)
		if mark!="":return mark
	return travel(p)

func travel(p,gate=false,meet=false):
	if !gate and g.world.altitude(p)<.1:return "invalid"
	if g.basin.close(p):return "invalid"
	var ok="recruit" if meet else "go"
	if unstable():return ok
	var anchor=p if gate or meet else g.waypoints.stance(p)
	for i in g.chosen.size():
		var u=g.chosen[i]
		if u.ship or u.drown>0. or u.garrison or u.home_phase or u.panic:continue
		if g.world.reachable(u.p,anchor):return ok
		if gate or i>0:
			var radius=1.85+minf(1.59,.094*i) if gate else .52*sqrt(i)
			var goal=p+Vector2.from_angle(2.4*i)*radius
			if !gate:goal=g.waypoints.stance(goal)
			if g.world.reachable(u.p,goal):return ok
	return "invalid"
