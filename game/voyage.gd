extends "res://missions.gd"

# Each verb is resolved from the live world, including actions a player
# took before the relevant story beat. Voice playback never gates a win.
const ScriptBook=preload("res://voyage_lines.gd")
const Hosts=preload("res://war_front.gd")
const RECRUITS=[5,6,6,7,9,7,8,11,9,8]
const STORES=[28,46,54,60,78,79,98,98,100,103]
const PATH_VIA={
	"v2f":["crown","west"], "v3f":["crown"], "v4b":["west"],
	"v4h":["crown","west"], "v5f":["east"], "v5h":["east"],
	"v6f":["reach"], "v6i":["east","reach"], "v7i":["crown"],
	"v8d":["east"], "v8h":["crown","east"], "v9c":["crown"],
	"v9h":["east"], "v10h":["east","crown","west"]
}
const POSTS=["west","east","crown","reach"]
const CADENCE=[28,36,33,33,36,35,32,36,38,34]
const PACKS=[2,3,4,5,5,6,7,6,8,8]
const SIGNAL_DIST=7.6
const Director=preload("res://story_director.gd")
const Stones=preload("res://stone_book.gd")
const Shore=preload("res://far_shore.gd") # mission 5: its places and pictures
# Beats of these kinds start with a checkpoint of their own.
const SAFE=["doors","column","lava","arrivals","truce","bell","front","duel","sea_rescue","raise_land","vigil","rescue"]
var tale
const Camps=preload("res://white_camps.gd") # mission 4: what stays in its picture
var job=null
var job_page=""
var sails
const Sails=preload("res://story_props.gd")
var shore_view
var front
var route
var valley # mission 10 only: valley.gd

func _init(game,stage):
	super(game,stage)
	route=ScriptBook.ROUTES[index]
	state.schema=3
	state.merge({"phase":0,"phase_at":0,"begin_phase":false,"advance_at":0,
		"foes":[],"caravan":[],"reached":0,"hits":0,"leg":0,
		"head":g.BASE,"muster":g.BASE,"trip":0,"horn":0,"guardians":0,
		"front":{},"voyagers":{}})
	state.merge(Director.blank())
	front=Hosts.new(self)
	tale=Director.new(self)
	if index==9:valley=preload("res://valley.gd").new(self)

# From the eruption on nobody in the last valley is an enemy.
func truce():
	return valley!=null and valley.truce()

func legacy_beacon():
	return false

func restore(row):
	if !super.restore(row):return false
	if lodgers()>0:town.capacity()
	tale=Director.new(self)
	return front.restore()

# The scene object of the current beat, or null for the older kinds. It is
# made on demand, so a restored save and a fresh beat take the same path.
var dressed=false
func scene_job(fresh=false):
	if !dressed and !g.units.is_empty():
		dressed=true
		People.warm(g)
	if job_page==page() and !fresh:return job
	if job:job.close()
	job=null
	job_page=page()
	var path="res://kinds/"+action()+".gd"
	if action()!="base" and ResourceLoader.exists(path):
		job=load(path).new(self)
		if fresh:job.enter()
		job.wake()
	return job

# Beds that belong to the families of mission 7.
func lodgers():
	return state.pins if index==6 else 0

func strength():
	return 1.

func light_floor():
	# A spell the story needs is never locked by Light.
	if action()=="ford" or (index==1 and action() in ["beacon","march","rescue","defend"] and !tale.road_up()):return g.A.ACTIONS.upwell.light+1.
	if task_row().get("dark",false):return g.A.ACTIONS.skyfire.light+1.
	if action()=="moorings":return g.A.ACTIONS.earthquake.light+1.
	return 0.

func fought_beat():
	return action() in ["defend","rout","vigil","doors"]

func urgent():
	if silent():return true
	return !state.talk.is_empty() and ":tide" in str(tale.home.get(state.talk[0][0],""))

func remembers():
	return state.memory.duplicate()

func silent():
	var j=scene_job()
	return !state.end and j!=null and j.silent()

# Somebody walks with us: green clothes, no bed, no orders. form: "woman" by the
# story. Women and children have bodies of their own (people.gd).
const People=preload("res://people.gd")
# Seen by the player they come out of a door or in from outside the picture.
# doorway false: the caller has a way of its own for them (a boat, a prison).
func guest(p,child=false,form="",doorway=true):
	var spot=w.nearest(p,8)
	if spot==null:return null
	var person=g.spawn(spot,0)
	if !person:return null
	People.body(g,person,"child" if child else form)
	person.mustered=true
	g.player_count-=1
	g.combat.front(person,2)
	if state.caravan.size()<8:state.caravan.append(person.id)
	person.max=106.
	person.hp=person.max
	if doorway:g.porter.guest(person)
	if child and state.small.size()<8:state.small.append(person.id)
	_child_sizes()
	return person

func _child_sizes():
	for id in state.small:
		var u=g.by_id(id)
		if u and is_instance_valid(u.model) and !young(u):u.model.scale=Vector3.ONE*.205

# A child from an older save is still in his body: give them their own.
func young(u):return become(u,"child")

func become(u,form):
	if !People.has(form):return false
	if u.team or u.ragdoll or u.ship:return u.model.has_meta("form")
	var fresh=u.model.get_meta("form","")!=form
	if !People.body(g,u,form):return false
	if fresh:g.combat.front(u,2)
	return true

# Who walks with us, where the story says it is a woman: the sailmaker, the net
# maker, Hanne. Everybody else who is escorted is a man.
const WHO={"v3f":"woman","v3g":"woman","v4e":"woman","v7f":"woman","v7i":"woman","v7k":"woman"}

func fire_near(p,r=SIGNAL_DIST):
	var best=null
	for z in g.council.circles.values():
		if z.lit<0 or z.p.distance_squared_to(p)>r*r:continue
		if best==null or z.p.distance_squared_to(p)<best.distance_squared_to(p):best=z.p
	return best

func spell_landed(id,p):
	if state.end or g.testing:return false
	var j=scene_job()
	var kept=j!=null and j.power(id,p)==true
	if id=="skyfire" and task_row().get("dark",false):_sink_skiff(p)
	return kept # true: the story has used the spell up, the land stays as it is

# A kind may keep a building safe, or refuse a power aimed at people.
func spares(site):
	if state.end or g.testing:return false
	# Mission 8: the two lodges stand until we know who is inside.
	if index==7 and state.phase<route.find("v8f"):return state.sites.any(func(r):return r.id==site.id)
	var j=scene_job()
	return j!=null and j.has_method("spares") and j.spares(site)

func forbids(id,p):
	if state.end or g.testing:return ""
	var j=scene_job()
	return j.forbids(id,p) if j!=null and j.has_method("forbids") else ""

# --- the ground the story stands on (keepout.gd) ------------------------------
# What a mission has in store: the place, how wide it is, its name, and the
# beats from which it is known and after which it no longer matters.
const Moorings=preload("res://m08_shore.gd")
const UNKNOWN="a place the story needs"
func _store():
	match index:
		3:return range(3).map(func(i):return ["camp%d"%i,2.4,"the white camp","v4s","v4s"])
		4:return [["wreck",1.8,"the stranded boat","v5j","v5j"],["grave",1.2,"the coat on the hill","v5k","v5k"],
			["hull_own",2.2,"the boats at Crown","v5g","v5h"],["hull_men",2.2,"the boats at Crown","v5g","v5h"]]
		7:return range(3).map(func(i):return ["moor%d"%i,2.35,"the prison","v8j","v8j"])
	return []

func landmarks():
	var list=[]
	if state.end:return list
	for q in w.profile.get("fronts",[]):list.append({"p":q,"size":2.,"name":"the battlefield","road":true})
	if w.profile.has("harbour"):
		list.append({"p":w.profile.harbour,"size":.8,"name":"the harbour","sea":true})
		# Boats come up to the sand of a landing: it is kept on both sides.
		for key in ["cove","landing"]:
			for sea in [false,true]:list.append({"p":w.profile[key],"size":1.2,"name":"the landing place","sea":sea})
	for row in _store():
		if state.phase>route.find(row[4]):continue
		list.append({"p":locate(row[0]),"size":row[1],"name":row[2] if state.phase>=route.find(row[3]) else UNKNOWN})
	if index==7:
		var known=state.phase>=route.find("v8j")
		for q in Moorings.DOCKS+[Moorings.STEP]:list.append({"p":q,"size":.7,"name":"the crews' boats" if known else UNKNOWN})
		for q in Moorings.BERTHS+Moorings.NARROWS:list.append({"p":q,"size":.7,"name":"the way out for the boats" if known else UNKNOWN,"sea":true})
		list.append({"p":Moorings.bell(self),"size":.9,"name":"the bell"})
	var j=scene_job()
	if j!=null:
		for q in j.keeps():list.append({"p":q,"size":.6,"name":UNKNOWN,"sea":w.altitude(q)<-.05})
	return list

func wants(id,p):
	var j=null if state.end or g.testing else scene_job()
	return j.wants(id,p) if j!=null else 0

# The road somebody is being led along, measured once for the whole walk.
func led_road()->PackedVector2Array:
	var j=null if state.end else scene_job()
	var line=j.get("line") if j!=null else null
	return line if line is PackedVector2Array else PackedVector2Array()

func turned_away(id,p):
	var j=scene_job()
	if j!=null and j.has_method("turned_away"):j.turned_away(id,p)

func click(screen,p):
	if state.end:return false
	var j=scene_job()
	return j!=null and j.click(screen,p)

# An order to a place where the story knows better where to stand.
func send(p):
	if state.end or p==null:return false
	var j=scene_job()
	return j!=null and j.has_method("send") and j.send(p)

func button():
	if state.end:return {}
	var j=scene_job()
	return j.button() if j else {}

func press_button():
	var j=scene_job()
	if j:
		g.mixbus.fx("click",.3)
		j.press()

func checkpoint():
	if g.archive and !g.testing:g.archive.next_auto=minf(g.archive.next_auto,g.elapsed)

func sky():
	return tale.sky()

func render(dt):
	if state.end:
		if index==3:Camps.of(self).bow()
		return
	tale.render(dt)
	if index==3 and tale.live():Camps.of(self).render(dt)
	var j=scene_job()
	if j:j.render(dt)
	if tale.live():
		if !sails:sails=Sails.new(self)
		sails.render(dt)
		if index==4:
			if !shore_view:shore_view=Shore.new(self)
			shore_view.render(dt)

# The rock in the narrows, on the edge of the raised road.
func girl_spot():
	var ford=w.BRIDGES[1]
	var far=ford.direction_to(locate("east"))
	for r in [1.6,2.4,3.4,.4]:
		var q=ford+far*r+Vector2(0,.7)
		if w.passable(q):return q
	var p=w.nearest(ford,8)
	return p if p!=null else ford

# Where the sailmaker's pole stands on Crown.
func pole_spot():
	for i in 16:
		var q=w.CROWN+Vector2.from_angle(-PI*.5+((i+1)>>1)*(1 if i%2 else -1)*TAU/16.)*2.1
		if w.passable(q) and w.occupied.all(func(b):return b[0].distance_to(q)>b[1]+.3):return q
	return w.CROWN

# Nobody who stands about has a leg in the ring of stones at the foot of the pole.
const POLE_FOOT=.42
func _beside_pole():
	var at=pole_spot()
	for u in g.units:
		var off=u.p-at
		var d=off.length()
		if d>=POLE_FOOT or u.moving or u.ship or u.garrison or u.ragdoll or u.hp<=.0 or u.flight_height>.0:continue
		var to=u.p+(off/d if d>.01 else Vector2.RIGHT)*minf(.02,POLE_FOOT-d)
		if w.passable(to):u.p=to

func completed(code):
	tale.finished()
	if job:job.leave()
	if valley:valley.send_on()
	if g.atlas_log and !g.testing:g.atlas_log.remember(remembers())
	super.completed(code)

func deploy():
	# The families expand their lodges for each sea voyage and the final muster.
	if index in [4,7,8,9]:
		for s in town.sites:
			if s.team or s.kind!="lodge" or !s.original or s.level>1:continue
			s.level=2
			s.max+=96.
			s.hp=s.max
			town.finish_view(s,false)
		town.capacity()
	town.wood[0]=STORES[index]
	town.update_pile(0)
	g.leader=g.spawn(g.BASE+Vector2(1.95,-1.5),0,true)
	for j in RECRUITS[index]:
		var role="guardian"
		if index>=3 and j%5==1:role="slinger"
		if index>=4 and j==4:role="mender"
		g.spawn(g.BASE+Vector2(2.4+(j%3)*.84,-.38+floor(j/3.)*.92),0,false,role)
	for j in BUILDERS[index]:
		g.spawn(town.piles[0]+Vector2(-1.3,1.05-j*1.04),0,false,"hand")
	for j in HOME[index]:
		g.spawn(g.RED+Vector2(-1.2+.8*j,2.38),1,false,"slinger" if index>=5 and j==1 else "guardian")
	if index>=5:
		g.spawn(g.RED+Vector2(-1.43,-2.14),1,true)
		if index>=6:
			for j in 2:g.spawn(town.piles[1]+Vector2(-1.3,1.05-j*1.04),1,false,"hand")
	state.after_id=g.next_unit_id

func begin():
	super.begin()
	# Count the actual built targets on this seed, independent of the
	# order in which the player elects to attack them.
	if index==7:
		state.sites.clear()
		for s in town.sites:
			if s.team and s.original and s.kind=="lodge" and s.hp>0.:state.sites.append({"id":s.id,"p":s.p})
		state.sites.sort_custom(func(a,b):return a.p.distance_squared_to(g.RED)<b.p.distance_squared_to(g.RED))
		state.sites=state.sites.slice(0,2)
	trace(["voyage",entry.name,"people",g.player_count,"beds",g.limit,"marks",state.sites,state.posts])
	state.memory.merge(g.atlas_log.memory if g.atlas_log else {},true)
	_enter()

func phase_index():
	return state.phase

func phase_count():
	return route.size()

func page():
	return route[state.phase]

# Filled only by tests, to play one kind on any beat.
var bench={}
func task_row():
	return bench if !bench.is_empty() else ScriptBook.TASKS[page()]

func action():
	return task_row().kind

func quota():
	return task_row().n

func gate_index():
	var idx=POSTS.find(task_row().site)
	return maxi(0,idx)

func locate(key):
	match key:
		"home":return g.BASE
		"red":return g.RED
		"ford":return w.BRIDGES[1]
		"port":return g.fleet.expedition_port()
		"front0","front1","front2","front3":return w.profile.fronts[int(key.right(1))]
		"shore":return g.fleet.expedition_shore()
		"wreck","grave","hull_own","hull_men":return Shore.spot(self,key)
		"moor0","moor1","moor2":return preload("res://m08_shore.gd").CELLS[int(key.right(1))]
		"camp0","camp1","camp2":
			var id=int(key.right(1))
			for c in state.camps:
				if c.id==id:return c.p
			return w.profile.camps[id]
		_:return g.gates[maxi(0,POSTS.find(key))].p

# Mission 6: a balloon on the summit has to wait until the wind is back.
func becalmed(c):
	return action()=="overlook" and scene_job().becalmed(c)

# Where the story waits for people who come by balloon. Flown in there they get
# out by themselves. Anywhere else, and in every fight, they stay in the basket
# until the player says so.
func landing_ring():
	if state.end:return {}
	match action():
		"air":return {"p":w.CROWN,"r":11.} if !_done() else {}
		"overlook":return {"p":locate(task_row().get("seen_from","crown")),"r":9.}
		"weatherstone","beacon","visit","fire","lamps":return {"p":destination(),"r":5.3}
		"front":
			if front.wave()==3 and front.status()=="Navigator to Crown":return {"p":w.CROWN,"r":5.3}
	return {}

func destination():
	return locate(task_row().site)

func _anchored(point,radius,units_needed=999):
	var found=0
	for u in g.units:
		if u.team or u.get("mustered",false) or u.p.distance_squared_to(point)>radius*radius:continue
		if eligible(u):
			found+=1
			if found>=units_needed:return found
	return found

func _gathered():
	return gathering_place()!=null

# Whoever walks to the place of a fire lights it. The Guard menu still works,
# but nobody has to know it: a whole company once stood at home in the first
# mission and the story waited for ever for a fire no one had been told to set.
# {p,r,n,out}: where people have to stand, how many, how far the fire may be.
func fireside():
	match action():
		"fire","supper","telling","lastboat":
			if gathering_place()!=null:return {}
			return {"p":destination(),"r":11.,"n":quota(),"out":SIGNAL_DIST-.5}
		"truce","firewalk":
			var j=scene_job()
			var calls=j.calls() if j else []
			if action()=="truce" and state.aux.get("first",0)==0:return {}
			for c in calls:
				if hearth_company(c.p,4.6).size()>=2:return {"p":c.p,"r":4.6,"n":2,"out":3.4}
		"tracks":
			# The boy freezes. Once the wolves are gone they make him a fire.
			var j=scene_job()
			if j and j.arrived() and j.clear() and !j.warm():return {"p":j.site(),"r":5.6,"n":2,"out":4.4}
	return {}

# Our own people who stand there and are free, nearest first.
func hearth_company(p,r):
	var list=[]
	for u in g.units:
		if u.team or u.get("mustered",false) or u.p.distance_squared_to(p)>r*r:continue
		if !eligible(u) or !g.council.available(u) or u.foe or u.cargo or u.get("kneel",0) or u.index<u.route.size():continue
		if u.role=="hand" and u.auto_work and !(g.homelife and g.homelife.resting.has(u.id)):continue
		if !u.chain.is_empty():
			# Somebody already keeps a fire going there. They count, too.
			if !u.chain.has("fire") or u.chain.fire.distance_squared_to(p)>SIGNAL_DIST*SIGNAL_DIST:continue
		list.append(u)
	list.sort_custom(func(a,b):return a.p.distance_squared_to(p)<b.p.distance_squared_to(p))
	return list

func _kindle():
	if state.clock%8:return
	var row=fireside()
	var folk=hearth_company(row.p,row.r) if !row.is_empty() else []
	if row.is_empty() or folk.size()<row.n:
		state.aux.erase("fire_at")
		state.aux.fire_away=1
		return
	if !state.aux.has("fire_at"):
		state.aux.fire_at=state.clock
		return
	# Just come from somewhere: two seconds. Here all along: time to choose.
	if state.clock-state.aux.fire_at<(2 if state.aux.get("fire_away",0) else 25)*HZ:return
	state.aux.fire_at=state.clock+3*HZ
	var spot=_fire_spot(row,folk)
	if spot==null:
		# No level ground right here: look a little further before giving up.
		row.out+=1.
		spot=_fire_spot(row,folk)
	if spot==null:
		g.inform("No level ground for a fire here. Move them a few steps.",3.)
		return
	folk=folk.slice(0,8).filter(func(u):return w.reachable(u.p,spot))
	var lit=g.council.circles[spot].lit if g.council.circles.has(spot) else -1
	var free=folk.filter(func(u):return !u.chain.has("fire") or u.chain.fire!=spot)
	for slot in g.council.seats(spot,free,g.council.nearby(spot)) if !free.is_empty() else []:
		if free.is_empty():break
		free.sort_custom(func(a,b):return a.p.distance_squared_to(slot)<b.p.distance_squared_to(slot))
		g.waypoints.sentry(free.pop_front(),spot,slot,lit)
	g.council.sync(false)
	trace(["they light the fire",spot,folk.size()])

func _fire_spot(row,folk):
	# One that burns already is better than a second one next to it.
	for z in g.council.circles.values():
		if z.lit>=0 and z.p.distance_to(row.p)<=row.out:return z.p
	var mid=Vector2.ZERO
	for u in folk:mid+=u.p
	mid/=folk.size()
	if mid.distance_to(row.p)>row.out:mid=row.p+row.p.direction_to(mid)*row.out
	for from in [mid,row.p]:
		for ring in 15:
			for i in (1 if ring==0 else 14):
				var q=from+Vector2.from_angle(TAU*i/14.+ring*.4)*ring*.52
				if q.distance_to(row.p)>row.out or g.council.placement(q)!="":continue
				var bush=g.council.nearby(q)
				if !g.council.clear(q,.76,bush) or !w.reachable(folk[0].p,q):continue
				if g.council.seats(q,folk.slice(0,8),bush).size()>=mini(row.n,folk.size()):return q
	return null

func gathering_place():
	for z in g.council.circles.values():
		if z.lit<0 or z.p.distance_squared_to(destination())>SIGNAL_DIST*SIGNAL_DIST:continue
		var sat=0
		for u in z.members:
			if !u.team and !u.get("mustered",false) and eligible(u) and u.p.distance_squared_to(z.p)<7.84:sat+=1
		if sat>=quota():return z.p
	return null

func count_houses(upgraded=false):
	var result=0
	for s in town.sites:
		if s.team or s.kind!="lodge" or s.state not in ["ready","upgrading"] or s.hp<=.0:continue
		if (s.level>=2 if upgraded else !s.original):result+=1
	return result

func archers():
	var result=0
	for u in g.units:
		if !u.team and u.hp>.0 and u.role=="slinger" and !u.trance and !u.get("mustered",false):result+=1
	return result

func recruit_ready(u):
	if u.role=="guardian" and !u.team and !u.get("mustered",false):
		state.guardians+=1
		state.guardian=true

func _lookouts():
	for s in town.sites:
		if !s.team and s.kind=="lookout" and s.state=="ready" and s.hp>.0:return true
	for t in g.climate.towers:
		if !t.team and t.hp>.0 and t.get("gate",-1)<0 and t.get("site",0)>0:return true
	return false

func _air_log():
	# An altered shoreline does not count as a passenger flight.
	for c in g.fleet.items:
		if c.team or !c.air:continue
		for uid in c.passengers:
			if uid not in state.riders and uid not in state.marines and state.riders.size()<192:state.riders.append(uid)
	for j in range(state.riders.size()-1,-1,-1):
		var u=g.by_id(state.riders[j])
		if !u or u.team:
			state.riders.remove_at(j)
		elif !u.ship and eligible(u):
			if u.p.distance_squared_to(w.CROWN)<121. and w.reachable(u.p,w.CROWN):
				state.marines.append(u.id)
			state.riders.remove_at(j)

func _find_camps():
	for c in state.camps:
		if c.id in state.named:continue
		var free=0
		var p=Vector2.ZERO
		for u in g.omens.settlers:
			if u.camp!=c.id:continue
			if u.state=="joined":
				state.named.append(c.id)
				g.fx.ritual(c.p,4,2.4)
				break
			if u.state=="free":
				p+=u.p
				free+=1
		c.active=c.id in state.named or free>0
		if free:c.p=p/float(free)

func shields_rival():
	return !g.testing and !state.shield_open

func deflect(site=null):
	if state.clock<state.barrier_until:return
	state.barrier_until=state.clock+5*HZ
	if site is Dictionary and site.get("kind","")=="lodge":
		g.fx.ritual(site.p,6,1.8)
		g.inform(_spared(),4.)
		return
	g.fx.ritual(g.RED,6,2.4)
	g.inform("The red hearth can't be hurt yet. Follow the goal at the top first.",3.5)

# Why a red lodge takes no harm now, and what to do instead (mission 8).
func _spared():
	if action()=="windows":return "People are locked in there. Stand three of ours at the door."
	if state.phase<=route.find("v8j"):return "That lodge can wait. Free the crews first."
	return "That lodge can wait. Take the bell at East first."

func _enter():
	state.begin_phase=true
	state.phase_at=state.clock
	state.foes.clear()
	state.wave=0
	state.leg=0
	state.muster=destination()
	state.head=state.muster
	state.advance_at=state.clock
	state.horn=0
	state.trip=0
	state.hits=0
	state.count=0
	state.lost=0
	state.timer=0
	state.flag=false
	state.marks.clear()
	state.sub.clear()
	state.aux.clear()
	g.tide.mark=gate_index()
	match action():
		"rout":
			state.foes=front.raid(destination()+Vector2(1.58,-.32),destination(),quota())
			state.wave=1 if !state.foes.is_empty() else 0
		"defend":
			# The landing is visible while still some way off the beach.
			state.advance_at=state.clock+roundi(task_row().get("lead",2)*HZ)
		"homeward":
			state.opened=false
			state.riders.clear()
			g.fleet.expedition_pickup()
		"march":_set_out()
		"fire":
			if page()=="v9f":_set_out()
		"front":front.start()
		"hearth":
			state.shield_open=true
			g.fx.ritual(g.RED,6,2.5)
	scene_job(true)
	tale.entered()
	if action() in SAFE:checkpoint()
	trace(["story",page(),action(),destination()])

func _finish_beat():
	var last=state.phase==phase_count()-1
	if last:
		completed(entry.ending)
		return
	tale.finished()
	if job:job.leave()
	if state.scene!="":checkpoint()
	if action()=="hearth":town.fall_hearth(1)
	if action()=="march":_arrived()
	if state.clock-state.phase_at>=6*HZ and g.mixbus.s45.takes:g.mixbus.fx("step_done",.36,1.)
	if state.clock-state.phase_at>=6*HZ and g.fx:
		var point=destination()
		if action() in ["march","visit","defend","rout"]:
			g.fx.ritual(point,4,1.95)
		if action() in ["defend","rout","march"]:
			g.mixbus.spot("capture",point,.33,5.,55000+state.phase)
	state.phase+=1
	_enter()

# The guide keeps their own path. Escorts can go on ahead to meet an
# ambush, then turn back to collect anyone who had to take cover.
func is_guest(u):
	return u.get("mustered",false) and !u.has("front")

func is_guide(u):
	return is_guest(u) and u.id in state.caravan

# A guide cannot die, so whoever shot at one who lies at the last of his strength
# stood there for ever, and a step that waits for the last enemy never ended
# (mission 5, the wreckers). Enemies leave him alone until he is on his feet again.
const SPARED=2      # bit 2 of u.untouchable, bit 1 is the Spy's coat
func _spare_guides():
	for u in g.units:
		var had:bool=(u.untouchable&SPARED)!=0
		var now:bool=u.hp>.0 and (u.hp<=1. or (had and u.hp<u.max*.3)) and is_guide(u)
		if had!=now:u.untouchable^=SPARED

func escort_speed():
	if page()=="v5h":return .5 # with a mast on his shoulder
	return .81 if index in [0,2,6,9] else .72

func _companions():
	return 2 if index<4 else 3

func _waystops():
	return PATH_VIA.get(page(),[])

func _next_road():
	var via=_waystops()
	if state.leg<via.size():return locate(via[state.leg])
	return destination()

func _traveller():
	if state.caravan.is_empty():return null
	return g.by_id(state.caravan[0])

func _set_out():
	var earlier=ScriptBook.TASKS[route[state.phase-1]]
	var last=locate(earlier.site)
	# West to East follows the old rim road, skirting the isolated
	# summit. The final journey starts where the war drum fell quiet.
	if page()=="v9h":last=w.CROWN
	var person=_traveller()
	if !person or person.team:
		state.caravan.clear()
		var p=w.nearest(last+last.direction_to(_next_road())*1.83,10)
		if p==null:p=w.nearest(last,16)
		if p==null:return
		person=g.spawn(p,0)
		if !person:return
		People.body(g,person,WHO.get(page(),""))
		person.mustered=true
		g.player_count-=1
		g.combat.front(person,2)
		state.caravan.append(person.id)
		person.max=106.
		person.hp=person.max
		state.head=person.p
		g.porter.guest(person)
	else:state.head=person.p
	if WHO.has(page()):become(person,WHO[page()])
	state.muster=state.head
	state.hits=0
	state.reached=0
	state.next_spawn=state.clock+3*HZ
	state.advance_at=state.clock
	state.horn=0

func _arrived():
	var person=_traveller()
	if person:
		g.waypoints.cancel(person)
		person.anchor=person.p
		person.goal=person.p
		person.index=person.route.size()
		person.order=false
		person.hp=person.max
	# An ally who travels twice waits for the company at the end of
	# their earlier walk. Never respawn the brother at a distant gate.
	if page() in ["v3f","v5f","v6f","v7f","v8d","v10c","v10e"]:return
	state.caravan.clear()

func _guide_post(u):
	var aim=_next_road()
	if u.p.distance_squared_to(aim)<15.:return aim
	if state.reached<_companions() or state.horn>state.clock:return u.p
	var p=u.p
	# Draw the marker just ahead on the walkable path so the escort
	# does not bunch up behind the guide or cut across a winding cliff.
	var distance=3.35
	for j in range(u.index,u.route.size()):
		var end=u.route[j]
		if p.distance_to(end)>=distance:return p.move_toward(end,distance)
		distance-=p.distance_to(end)
		p=end
	return p

# On a march, muster is the last position that showed measurable forward
# movement. Reuse the saved per-phase counter so reloading cannot lose a jam.
# A packed return party can block the same approach indefinitely. Repath to
# another dry approach inside the real arrival ring, never move the guide by
# hand or waive the requirement for companions at the destination.
func _repath_guide(person,aim):
	if "--test-run" in OS.get_cmdline_user_args() and "no_repath" in OS.get_cmdline_user_args():return
	if person.p.distance_squared_to(state.muster)>.36:
		state.muster=person.p
		state.hits=0
		return
	if person.foe or person.stun>0. or person.cast>0. or person.delay>0. or person.p.distance_squared_to(aim)>144.:
		state.hits=0
		return
	state.hits+=1
	if state.hits<20:return
	state.hits=0
	var axis=aim.direction_to(person.p)
	for angle in [.94,-.94,.46,-.46,1.56,-1.56]:
		var alternate=aim+axis.rotated(angle)*2.42
		if !w.passable(alternate) or w.path(person.p,alternate).is_empty():continue
		if g.order(person,alternate):return

func _escort():
	var person=_traveller()
	# On the way to the place where we meet.
	if person and person.get("egress"):return false
	if !person or person.team:
		if state.clock>=state.next_spawn:
			_set_out()
			state.next_spawn=state.clock+4*HZ
		return false
	if state.clock<state.advance_at:return false
	state.advance_at=state.clock+8
	if WHO.has(page()) and person.model.get_meta("form","")!=WHO[page()]:become(person,WHO[page()])
	var aim=_next_road()
	state.reached=mini(255,_anchored(person.p,8.5))
	var traveling=state.reached>=_companions()
	if !traveling:
		state.hits=0
		if person.index<person.route.size() and !person.foe:
			person.index=person.route.size()
			person.order=false
			person.goal=person.p
			person.anchor=person.p
		return false
	if person.hp<=1.05:
		person.stun=maxf(person.stun,.55)
		state.horn=state.clock+2*HZ
		person.hp=2.
	if state.clock<state.horn:return false
	person.hp=minf(person.max,person.hp+.9)
	var delta=state.head.distance_to(person.p)
	state.trip+=mini(2000,roundi(delta*100.))
	state.head=person.p
	var arrived=person.p.distance_squared_to(aim)<10.9
	if arrived:
		if state.leg>=_waystops().size():return _anchored(aim,7.,_companions())>=_companions()
		state.leg+=1
		state.hits=0
		aim=_next_road()
		person.index=person.route.size()
		person.order=false
	_repath_guide(person,aim)
	if person.delay<=.0 and person.stun<=.0 and !person.foe and person.index>=person.route.size():
		if !g.order(person,aim) and state.clock>state.notice_at and w.edits.is_empty():
			state.notice_at=state.clock+12*HZ
			g.inform("The road has flooded. Raise a crossing for the escort.",4.)
	if index>=2 and state.clock>=state.next_spawn and state.trip>=(13+(12 if index==4 else 25)*state.wave)*100 and person.p.distance_to(aim)>8.:
		var spot=w.nearest(person.p.move_toward(aim,9.),9)
		if spot!=null and w.reachable(spot,person.p):
			var band=front.raid(spot,person.p,2 if index<6 else 3)
			state.foes.append_array(band)
			state.wave+=1
		state.next_spawn=state.clock+25*HZ
	# A company given an escort order stays with its guide. A subsequent
	# individual order, posted sentry or watchfire always takes precedence.
	if state.clock%24<8:
		var aim0=_guide_post(person)
		for ally in g.units:
			if ally.team or ally.role=="hand" or ally.get("mustered",false) or !eligible(ally):continue
			if ally.order or ally.foe or ally.pin or ally.auto_chase or ally.transport or !ally.chain.is_empty():continue
			if ally.cast>0. or ally.delay>0. or ally.index<ally.route.size():continue
			if ally.p.distance_squared_to(person.p)>60.84 or ally.p.distance_squared_to(aim0)<9.:continue
			var offset=Vector2.from_angle(ally.id*2.4)*1.7
			var mark=w.nearest(aim0+offset,4)
			if mark!=null:g.order(ally,mark)
	return false

# Advance columns originate on the current land mass. Choose the next
# beach from the actual shoreline so a raised bridge can change an attack.
func _open_water(p):
	for i in 12:
		for r in [3.,6.]:
			if w.altitude(p+Vector2.from_angle(TAU*i/12.)*r)>-.05:return false
	return true

# Beaches with real sea in front of them, not the still water of a lagoon.
var beaches={}
func open_beach(center,serial):
	if !beaches.has(center):
		var found=[]
		for k in 9:
			var p=_approach(center,k)
			for push in [.0,2.,-2.,4.]:
				var q=p+center.direction_to(p)*push
				if !w.passable(q):continue
				var lane=sea_lane(q)
				var room=lane[0].distance_to(lane[1])
				if room>=11. and _open_water(lane[1]) and found.all(func(b):return b.distance_to(q)>6.):
					found.append(q)
					break
		beaches[center]=found
	var list=beaches[center]
	return list[serial%list.size()] if !list.is_empty() else _approach(center,serial)

func _approach(center,serial):
	var angle=atan2(g.RED.y-center.y,g.RED.x-center.x)+serial*2.4
	var best=center
	var merit=-INF
	for j in 17:
		var side=Vector2.from_angle(angle+2.39996323*j)
		for radius in [17.5,13.,9.,6.]:
			var p=center+side*radius
			if absf(p.x)>w.span*.5-2. or absf(p.y)>w.span*.25-9.:continue
			if !w.passable(p) or !w.reachable(p,center):continue
			var coast=w.altitude(p+side*2.)<.08
			var value=radius+float(int(coast))*4.5-j*.66
			if value>merit:
				merit=value
				best=p
			break
	return best

func _hostile():
	var nearest=null
	var distance=INF
	for uid in state.foes:
		var u=g.by_id(uid)
		if !u or !u.team or u.hp<=.0 or u.trance:continue
		var d=u.p.distance_squared_to(state.muster)
		if d<distance:
			distance=d
			nearest=u
	return nearest

func raider():
	if action() not in ["defend","rout"] or state.end:return null
	var enemy=_hostile()
	if !enemy or enemy.veil or enemy.ragdoll or enemy.air>0.:return null
	if !g.visible_at(enemy.p):return null
	return enemy

func last_raider():
	return state.foes.size()==1 and (action()=="rout" or state.wave>=quota()) and raider()!=null

func _pack():
	var sizes=task_row().get("sizes",[])
	var pack=PACKS[index]
	if state.wave==quota()-1:pack+=1
	if state.wave==0 and index>1:pack-=1
	if state.wave<sizes.size():pack=sizes[state.wave]
	return maxi(3 if pack>3 else pack,roundi(pack*tale.raid_scale()))

# Red sails that come in sight and wait off the beach for the horn. In front of
# a landing they carry its first band, elsewhere they are only passing.
# False when no boat can come in there: then nobody is sighted either.
func red_sails(where,n)->bool:
	var crew=[]
	if action()=="defend" and state.wave==0:
		crew=front.raid(_approach(destination(),state.wave+index+state.phase),destination(),_pack(),task_row().site=="home","lie",null,n)
	else:
		var p=locate(where)
		crew=front.raid(_approach(p,index),p,n*2,false,"lie",null,n)
	trace(["red sails",where,n,"aboard",crew.size()])
	return !crew.is_empty()

func _attack():
	var home=task_row().site=="home"
	var center=destination()
	var origin=_approach(center,state.wave+index+state.phase)
	var pack=_pack()
	var inland=task_row().get("home_raid",0)==state.wave+1
	if inland:
		# This band comes ashore beside the ring and runs for the village.
		home=true
		center=g.BASE
		origin=_approach(destination(),state.wave+index+state.phase)
	var arrivals=[]
	if state.wave==0:
		arrivals=g.porter.call_in(origin,center)
		front.eta=6.
	if arrivals.is_empty():arrivals=front.raid(origin,center,pack,home,"sea")
	if arrivals.is_empty():
		state.advance_at=state.clock+HZ
		return
	state.foes.append_array(arrivals)
	state.wave+=1
	state.advance_at=state.clock+HZ*CADENCE[index]+roundi(HZ*front.eta*.6)
	state.notice_at=state.clock+4*HZ
	state.muster=destination()
	state.head=origin
	if inland:
		state.aux.inland=state.clock
		state.aux.band=arrivals[0]
	tale.event("raid%d"%state.wave)
	if state.wave==1 or state.wave==quota():g.mixbus.spot("horn",origin,.36,9.,820+state.phase)
	# Replenishment during a siege comes from the camps, never from a
	# clock-based victory. The squad on the field still has to fight.
	if state.wave>1 and index>=2:
		town.wood[0]=mini(town.CAP,town.wood[0]+5)
		town.update_pile(0)
	trace(["landing",state.wave,origin,arrivals.size()])

func _defence():
	state.foes=front.surviving(state.foes)
	if task_row().has("tide"):_flood()
	if task_row().get("dark",false):return _dark_defence()
	if state.wave<quota() and state.clock>=state.advance_at and !tale.breather():
		var ready=_anchored(destination(),10.,2)>=2
		if (!state.wave and !ready) or state.foes.size()>2*PACKS[index]:return false
		_attack()
	if state.wave<quota() or !state.foes.is_empty():return false
	if task_row().has("tide") and (state.aux.get("ebb",0)==0 or state.clock<state.aux.ebb+7*HZ):return false
	return _anchored(destination(),11.,1)>0

# Mission 2. Some of them run for the village over the road we raised. When
# the first is near it the sea is called back, and everyone gets a warning.
func _flood():
	var a=state.aux
	if a.get("ebb",0)>0:
		if state.clock>=a.ebb+2*HZ:tale.event("tide+5")
		return
	if a.get("inland",0)==0:return
	var ford=w.BRIDGES[1]
	if a.get("turn",0)==0:
		var close=!tale.road_up() or state.clock-a.inland>40*HZ
		for uid in state.foes:
			var u=g.by_id(uid)
			if u and u.p.distance_to(ford)<12.:close=true
		if !close:return
		a.turn=state.clock
		tale.event("tide-8")
		g.mixbus.spot("horn",ford,.3,9.,870)
		return
	if state.clock-a.turn<8*HZ:return
	if a.get("called",0)==0:
		a.called=state.clock
		if tale.road_up():tale.sink()
		# Cut off from the village, they go back for the ring at East.
		for uid in state.foes:
			var u=g.by_id(uid)
			var job0=front._row().orders.get(uid)
			if u and job0 and !w.reachable(g.BASE,u.p) or (u and job0 and u.p.distance_to(destination())<u.p.distance_to(g.BASE)):
				job0.post=destination()
				job0.home=false
				u.destination=destination()
				g.combat.unpin(u)
				front._march(job0,u)
	if !tale.sinking() and w.edits.is_empty():
		a.ebb=state.clock

# Mission 3. Five skiffs in a black bay, seen only when the sky lights up.
# Each one that Skyfire finds is a boat that never lands.
const FLEET=[2,2,1]
const CREW=[2,2,3]
const ROW=20
const FLASH=9
func _dark_defence():
	if state.clock%4:return false
	_overhear()
	var launched=0
	var sailing=0
	for m in state.marks:
		if !m.id.begins_with("skiff"):continue
		launched+=1
		if m.done==0:sailing+=1
	if state.clock%(FLASH*HZ)<4 and sailing>0:tale.event("strike1")
	if state.wave<quota() and state.clock>=state.advance_at and sailing==0 and state.aux.get("rowed",0)<=state.wave and state.foes.size()<=4 and !tale.breather():
		if state.wave==0 and _anchored(destination(),12.,2)<2:return false
		var beach=open_beach(destination(),state.wave)
		for j in FLEET[mini(state.wave,2)]:
			state.marks.append({"id":"skiff%d"%(launched+j),"p":beach+Vector2.from_angle(2.4*j)*.9*j,"at":state.clock+j*2*HZ,"done":0})
		state.aux.rowed=state.wave+1
		state.head=beach
		var heard=Stones.listening(self)
		if heard or _ridge_watch():
			g.clickmark=beach
			g.marking=2.
			g.mixbus.spot("horn",locate("west"),.5,2.,881)
			g.inform("The Needle hums. Boats, down there." if heard else "A shout from the ridge. Boats, down there.",4.)
		trace(["skiffs",state.wave+1,beach])
		return false
	var due=false
	for m in state.marks:
		if m.done==0 and m.id.begins_with("skiff") and state.clock>=m.at+ROW*HZ:
			m.done=1
			g.mixbus.spot("boat_ground",m.p,.62,.8,882)
			due=true
			var band=front.raid(w.nearest(m.p,6),destination(),maxi(2,roundi(CREW[mini(state.wave,2)]*(2 if quota()-1==state.wave else 1)*(.5 if state.wave==2 and g.hp<192. else 1.)*tale.raid_scale())),true,"swap",touch_down(m.p))
			state.foes.append_array(band)
	if due:tale.event("raid%d"%(state.wave+1))
	if state.aux.get("rowed",0)>state.wave and !state.marks.any(func(m):return m.id.begins_with("skiff") and m.done==0):
		state.wave+=1
		state.muster=destination()
		state.advance_at=state.clock+HZ*36
		if state.wave==1 or state.wave==quota():g.mixbus.spot("horn",state.head,.36,9.,820+state.phase)
		trace(["landing",state.wave,state.foes.size()])
	if state.wave<quota() or !state.foes.is_empty():return false
	return _anchored(destination(),12.,1)>0

# Whoever listened at the Needle knows the next beach while the boats are still
# far out, in time to walk there.
func _overhear():
	if state.wave>=quota() or state.aux.get("overheard",0)>state.wave or state.aux.get("rowed",0)>state.wave or !Stones.listening(self):return
	state.aux.overheard=state.wave+1
	g.clickmark=open_beach(destination(),state.wave)
	g.marking=2.4
	g.inform("Enemy boats will land on the marked beach. Send your people there!",5.)
	trace(["overheard",state.wave+1,g.clickmark])

func _ridge_watch():
	for id in g.waypoints.owners:
		var u=g.by_id(id)
		if u and !u.team and u.hp>.0 and u.chain.get("loop",false):return true
	return false

func skiff_at(m,clock=-1.):
	var lane=sea_lane(m.p)
	var now=float(state.clock) if clock<0. else clock
	var ends=berth_at(m.p)
	return lane[1].lerp(ends.sea if ends else m.p,clampf((now-m.at)/(ROW*HZ),0.,1.))

# The painted boat that makes for p gives its place to a real one.
# {"port":{land,sea},"from":where she is right now}
func touch_down(p):
	var ends=berth_at(p)
	if !ends:return null
	var at=sails.give_up(ends.sea) if sails else null
	trace(["touch down",ends.sea,"picture",at])
	return {"port":ends,"from":at if at!=null else ends.sea}

# Where a boat that makes for beach p lies when her keel touches: {land,sea}.
var berthing={}
func berth_at(p)->Variant:
	var key=Vector3(snappedf(p.x,.1),snappedf(p.y,.1),w.revision)
	if !berthing.has(key):
		berthing[key]=null
		# Two boats of one wave do not lie in each other.
		var taken=g.porter.moored() if g.fleet else []
		for m in state.marks:
			var other=berthing.get(Vector3(snappedf(m.p.x,.1),snappedf(m.p.y,.1),w.revision)) if m.p.distance_squared_to(p)>.01 else null
			if other!=null and m.done==0:taken.append(g.porter.lying(other))
		if g.fleet:berthing[key]=g.porter.berth(p,p,taken,[],null,19.)
	return berthing[key]

var lanes={}
# From a beach straight out over the most open water. Pure geography.
func sea_lane(p):
	var key=Vector3(snappedf(p.x,.25),snappedf(p.y,.25),w.revision)
	if lanes.has(key):return lanes[key]
	var best=[p,p]
	var merit=-INF
	for i in 32:
		var dir=Vector2.from_angle(TAU*i/32.)
		var open=0.
		var last=p
		for step0 in range(2,25):
			var q=p+dir*step0
			if absf(q.x)>w.span*.5-1. or absf(q.y)>w.span*.25-7.5:break
			if w.altitude(q)>-.05:
				if open>0. or step0>6:break
				continue
			open+=1.
			last=q
		if open>merit:
			merit=open
			best=[p,last]
	lanes[key]=best
	return best

func _sink_skiff(p):
	for m in state.marks:
		if m.done!=0 or !m.id.begins_with("skiff") or state.clock<m.at:continue
		var q=skiff_at(m)
		if q.distance_to(p)>3.1:continue
		m.done=2
		state.aux[m.id]=state.clock
		g.fx.burst(q,g.FIRE,1.1)
		g.mixbus.spot("shatter",q,.8,.2,883)
		g.mixbus.spot("hull_roll",q,.6,1.,884)
		g.inform("Hit! That boat won't land.",2.5)
		trace(["skiff sunk",m.id])


func _east_sentry():
	var post=town.gate_post(1)
	if !post or post.team or post.state!="ready":return null
	for tower in g.climate.towers:
		if tower.team or tower.hp<=.0 or tower.get("outpost",-1)!=1:continue
		if tower.get("site",0)==post.id:return tower
	return null

func _bell_guarded():
	if !secure(1):return false
	var t=_east_sentry()
	if !t or t.station!="manned" or !t.gunner:return false
	return g.combat.watch.crew.people(t).any(func(guard):return !guard.team and guard.hp>.0 and guard.role=="slinger" and !guard.trance and !guard.get("mustered",false))

func _done():
	var j=scene_job()
	if j:return j.done()
	match action():
		"visit":return _anchored(destination(),5.3,quota())>=quota()
		"beacon":return secure(gate_index())
		"fire":return _gathered()
		"march":return _escort()
		"defend":return _defence()
		"rout":
			state.foes=front.surviving(state.foes)
			if state.wave==0 and state.clock%HZ==0:
				state.foes=front.raid(destination(),destination(),quota())
				if !state.foes.is_empty():state.wave=1
			return state.wave>0 and state.foes.is_empty()
		"camps":return int(task_row().site.right(1)) in state.named
		"lodges":return count_houses()>=quota()
		"upgrade":return count_houses(true)>=quota()
		"guardian":return state.guardians>=quota()
		"hall":return town.halls[0]>0
		"archers":return archers()>=quota()
		"lookout":return _lookouts()
		"sentinel":return _bell_guarded()
		"homeward":return g.fleet.expedition_returned()>0
		"staffed":return staffed()
		"ford":return w.edits.is_empty() and w.reachable(g.BASE,g.gates[1].p)
		"skiff":return g.fleet.expedition_built()>0
		"landed":return g.fleet.expedition_count()>=quota()
		"air":return state.marines.size()>=quota()
		"posts","settlement":return standing().is_empty()
		"front":return front.won()
		"hearth":return town.red_health<=.0
	return false

func step(dt):
	if g.testing or state.end or g.state!="play":return
	state.clock+=1
	if state.clock%8==0:_spare_guides()
	front.step(dt)
	var j=scene_job()
	if j:j.step()
	tale.step()
	_kindle()
	if valley:valley.step()
	if state.scene!="" and state.clock-state.phase_at>4:
		var id=state.scene
		state.scene=""
		if g.has_method("scene"):g.scene(id)
	if state.clock%HZ==0 and !state.small.is_empty():_child_sizes()
	if index==3 and state.named.size()<3:_find_camps()
	if index==7 and state.clock%2==0:preload("res://m08_shore.gd").beside_posts(self)
	if index==2 and state.clock%2==0:_beside_pole()
	if index==5 and state.marines.size()<2:_air_log()
	if index>=5 and town.red_health>.0 and action()!="front" and !truce():
		replenish(dt)
		if state.clock>=state.next_magic:
			state.next_magic=state.clock+10*HZ
			rival.refresh()
			if action() in ["posts","settlement","hearth"]:red_magic()
	if action()=="defend" or action()=="rout":
		if state.clock%12==0:_patrol_report()

func _patrol_report():
	state.orders.clear()
	for uid in state.foes:
		if !g.by_id(uid):continue
		state.orders.append({"id":uid,"gate":-1 if task_row().site=="home" else gate_index(),"born":state.phase_at,"blocked":0})

func resolve(_dt):
	if g.testing or g.state!="play" or state.end:return
	if g.hp<=.0:
		state.end=true
		g.tide.victory(1,g.BASE,"Your hearth fell.")
		return
	# Battle census and target checks are independent of frame rate. A
	# queued order may satisfy several later beats in the very same tick.
	if action() in ["front","march","defend","rout"] and (state.clock&3)!=0:return
	while !state.end and _done() and _settled():
		state.orders.clear()
		_finish_beat()

# The last beat of a chapter is never cut off in the middle of a sentence,
# and a fire gets a few seconds to be looked at before the story moves on.
func _settled():
	if state.clock-state.phase_at<task_row().get("hold",0)*HZ:return false
	if !tale.live() or state.phase<phase_count()-1:return true
	var age=state.clock-state.phase_at
	return age>=8*HZ and (!tale.talking() or age>40*HZ)

func target():
	var j=scene_job()
	if j and j.has_method("lacking") and j.lacking():return ferry_point()
	if j:return j.target()
	match action():
		"march":
			var guide=_traveller()
			if guide and short_handed(guide.p,_companions()):return ferry_point()
			if guide:return _guide_post(guide)
			return state.head
		"homeward":return g.fleet.homeward_target()
		"sentinel":
			var post=town.gate_post(1)
			if post and secure(1):return post.p
		"front":return front.target()
		"rout":
			var foe=raider()
			if foe:return foe.p
		"defend":
			if state.wave==quota() and !state.foes.is_empty():
				var foe=raider()
				if foe and foe.p.distance_squared_to(destination())>100.:return foe.p
		"settlement","posts":
			var objects=standing()
			if !objects.is_empty():return objects[0].p
		"staffed":
			var t=watch_site()
			if t:return t.p
		"hall","lookout","lodges":
			var work=project("lodge" if action()=="lodges" else action())
			if work:return work.p
		"air":
			var c=transport(true)
			if !c and !town.halls[0]:return g.BASE
			if c and c.passengers.is_empty() and c.p.distance_squared_to(w.CROWN)>121.:return c.p
		"landed":
			if !transport(false):return g.fleet.expedition_port()
	return destination()

func headline():
	var j=scene_job()
	if j and j.headline()!="":return j.headline()
	return ScriptBook.COPY[page()][0]

func _queued():
	var role="slinger" if action() in ["staffed","archers"] else "guardian"
	for job in g.training:
		if job.role==role:return true
	return false

func _working():
	var j=scene_job()
	if j:return j.working()
	match action():
		"homeward":return g.fleet.homeward_committed()
		"lodges":return project("lodge")!=null
		"lookout","hall":return project(action())!=null
		"upgrade":
			for s in town.sites:
				if !s.team and s.state=="upgrading":return true
		"guardian","archers":return _queued()
		"sentinel":
			var t=_east_sentry()
			return t!=null and t.station in ["approaching","climbing"] and secure(1)
		"staffed":
			if _queued() and !archers():return true
			for t in g.climate.towers:
				if !t.team and t.station in ["approaching","climbing"]:return true
		"ford":return !w.edits.is_empty() or (g.incantation.active() and g.incantation.pending.get("id","")=="upwell")
		"fire":
			for z in g.council.circles.values():
				if z.p.distance_squared_to(destination())<=SIGNAL_DIST*SIGNAL_DIST and z.members.size()>=2:return true
	return false

# Nothing has moved for a while, and somebody can do something about it.
func stalled():
	return !state.end and !silent() and tale.stuck()

# How many of ours can walk to p, or are on the water already. Counted once a second.
var walkers=[-1,Vector2.ZERO,0]
func on_shore(p):
	var now=int(state.clock)/HZ
	if walkers[0]!=now or walkers[1].distance_squared_to(p)>4.:
		var n=0
		for u in g.units:
			if u.team or u.hp<=.0 or u.role=="echo" or u.get("mustered",false):continue
			if u.ship or w.reachable(u.p,p):n+=1
		walkers=[now,p,n]
	return walkers[2]
# Across the sea, and too few of us left there to do what the step asks for.
func short_handed(p,need):
	return index in [4,7] and on_shore(p)<need
func more_over():
	return "Too few of ours across the water. Sail more over from home." if transport(false) else "Too few of ours across the water. Build a skiff at home and sail more over."
func ferry_point():
	var c=transport(false)
	return c.p if c else g.fleet.expedition_port()

func hint():
	var j=scene_job()
	if j:
		var own=j.hint()
		if own!="":return own
	if index==1 and action() in ["beacon","march","defend"] and w.edits.is_empty() and !tale.road_up() and !w.reachable(g.BASE,destination()):
		if action()!="march" or !_road_ahead():return "The road is under water. Raise it again with Upwell."
	# What is exactly right for this moment comes before the general help.
	var plain=tale.help_text()
	var exact=_exact_hint(plain!="")
	if exact!="":return exact
	return plain if plain!="" else ScriptBook.POINTER[page()]

func _exact_hint(stuck):
	match action():
		"homeward":return g.fleet.homeward_hint()
		"sentinel":
			if !secure(1):return "Win back the bell at East before the boats come through."
			var post=town.gate_post(1)
			if !post:
				for u in g.units:
					if !u.team and u.role=="hand" and eligible(u) and w.reachable(u.p,destination()):
						return "Build a lookout on flat land just outside the ring at East."
				return "Ferry a builder to the bell keeper's shore to raise a lookout."
			if post.team:return "Clear the enemy outpost by the bell at East."
			if post.state!="ready":return "Have a builder finish the lookout beside the bell."
			if !archers():return "Train an Archer to keep watch over the channel."
			return "Send an Archer into the outpost beside the bell at East."
		"lodges","hall","lookout":
			if _working():return "Assign builders to the frame to finish construction."
		"archers","air":
			if !town.halls[0]:return "Build a hall at home to train and equip the crew."
			if action()=="air" and transport(true):
				if !transport(true).passengers.is_empty():return "Click the balloon, then right-click Crown. They step out there by themselves."
				return "Select two people and right-click the balloon."
		"staffed":
			if !_lookouts():return "Rebuild your lookout on level ground near home."
			if !archers() and !town.halls[0]:return "Rebuild the hall to train another Archer."
			if archers():return "Select an Archer and send them into the blue lookout."
		"camps":
			if g.omens.places()<=0:return g.omens.FULL
		"march":
			var person=_traveller()
			if person and short_handed(person.p,_companions()):return more_over()
			if state.horn>state.clock:return "Stay beside the traveller until they can walk again."
			if state.reached<_companions():return "Bring %d escorts to the traveller in green."%_companions()
		"landed":
			if !transport(false):return "Launch another skiff at the cove beside your village."
			if !stuck:return g.fleet.expedition_status()+". Board at home and land at Reach."
		"defend":
			if state.wave==0:return "Bring two defenders to the marked position."
			if state.wave==quota() and !_hostile():return "Return to the shelter to make sure everyone is safe."
		"front":
			if front.wave()==3 and front.status()=="Navigator to Crown":return "Bring the Navigator or six of your own fighters to Crown."
	return ""

func instruction():
	if state.end:return {}
	var label=ScriptBook.COPY[page()]
	var tag=label[2]
	if action() in ["air","archers"] and !town.halls[0]:tag="hall"
	if action()=="staffed" and archers():tag="site"
	if action()=="air" and transport(true):tag="boat"
	if action() in ["landed","homeward"] and !transport(false):tag="skiff"
	if action()=="sentinel" and town.gate_post(1):tag="site"
	var task=cue(page(),label[0],hint(),target(),tag,progress())
	if _working() or tale.talking():task.quiet=true
	if silent():
		task.quiet=true
		task.silent=true
	return task

# The guide can still walk on when only our own way home is cut.
func _road_ahead():
	var person=_traveller()
	return person!=null and w.reachable(person.p,_next_road())

func progress():
	var goal=quota()
	if state.end:return "Home again" if index==9 else "Journey complete"
	var j=scene_job()
	if j:return j.progress()
	match action():
		"visit":return "%d / %d here"%[_anchored(destination(),5.3,goal),goal]
		"beacon":return "%s   %d%%"%[task_row().site.capitalize(),roundi(100.*maxf(0.,g.gates[gate_index()].v))]
		"march":
			if state.reached<_companions():return "%d of %d escorts"%[mini(state.reached,_companions()),_companions()]
			return "To "+task_row().site.capitalize()
		"defend":return "Raid %d / %d"%[state.wave,goal] if state.wave else "Take position"
		"rout":return "%d left"%state.foes.size()
		"lodges":return "%d / %d built"%[count_houses(),goal]
		"guardian":return "%d / %d trained"%[state.guardians,goal]
		"archers":return "%d / %d Archers"%[archers(),goal]
		"homeward":return g.fleet.homeward_status()
		"sentinel":return "Post an Archer" if _east_sentry() else "Outpost at East"
		"staffed":return "Post an Archer" if archers() else "Train an Archer"
		"landed":return "%d / %d ashore"%[g.fleet.expedition_count(),goal]
		"air":return "%d / %d landed"%[state.marines.size(),goal]
		"camps":return "%d / 3 rescued"%state.named.size()
		"posts","settlement":return "%d still stand"%standing().size()
		"front":return front.status() if front.wave() else "To the Oracle"
		"hearth":return "%d%% remaining"%maxi(0,ceili(100.*town.red_health/480.))
		"fire":return "Light the fire"
		"ford":return "Raise the road"
		"skiff":return "Build a skiff"
		"hall","upgrade","lookout":return "Building" if _working() else task_row().kind.capitalize()
	return "In progress"

# The step in plain words where it is one single job, for the pause page.
# Everywhere else progress() already tells how far it is.
func plain_task():
	match action():
		"skiff","fire","ford","staffed":return progress()
		"hall","lookout":return "Build a "+action()
		"upgrade":return "Expand a lodge"
	return ""

func ratio():
	if state.end:return 1.
	var share=.0
	var j=scene_job()
	if j:share=j.ratio()
	match action():
		"beacon":share=maxf(.0,g.gates[gate_index()].v)
		"defend":share=float(maxi(0,state.wave-int(!state.foes.is_empty())))/quota()
		"rout":share=1.-float(state.foes.size())/quota()
		"guardian":share=float(state.guardians)/quota()
		"archers":share=float(archers())/quota()
		"lodges":share=float(count_houses())/quota()
		"landed":share=float(g.fleet.expedition_count())/quota()
		"air":share=float(state.marines.size())/quota()
		"front":share=maxi(0,front.wave()-1)/3.
		"hearth":share=1.-town.red_health/480.
		"march":share=float(state.leg)/(_waystops().size()+1.)
	return (state.phase+clampf(share,0.,1.))/phase_count()

func banner():
	if state.end:return ""
	var j=scene_job()
	if j and j.banner()!="":return j.banner()
	if tale.sinking():return "The sea is coming back"
	if action()=="defend" and state.wave and !state.foes.is_empty():return "Under attack"
	if action()=="march" and state.horn>state.clock:return "Taking cover"
	return ""

func visit():
	var at=target()
	g.tracking=false
	g.focus=at
	g.zoom=14. if action()=="ford" else (17. if action() in ["landed","homeward","sentinel","march","fire"] else 23.)
	g.bearing=-PI*.5 if action()=="ford" else .0
	g.marking=1.1
	g.clickmark=at
	if g.hud and g.hud.campaign:g.hud.campaign.locate()
	g.mixbus.fx("click",.28)

