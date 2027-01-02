extends RefCounted

# The boats of a computer tribe. A trip is a whole job: fetch the crew if it
# stands elsewhere, take it aboard, cross, land it, see it ashore, sail home,
# take the next one. Every part has its own time limit, and whoever cannot be
# carried is set free again. People wait in s.sea.asks until a boat has room.
const SLOW=45.     # seconds without any progress
const TOGETHER={"gate":35.,"raid":80.,"siege":100.} # how long a full boat waits for the rest of a war fleet
var g
var w
var f
var b              # bot.gd
var kept={}        # the quay, looked up again when the land changes

func _init(game,owner_ref):
	g=game
	w=g.world
	f=g.fleet
	b=owner_ref

static func fresh()->Dictionary:
	return {"asks":[],"built":0,"landed":0,"home":0,"failed":0,"later":.0,"quiet":.0,"shy":[]}

func m()->Dictionary:return b.s.sea
func trips()->Dictionary:return b.s.trips

func fleet()->Array:return f.items.filter(func(c):return c.team==b.row and c.hp>.0)

# Only where the homes lie on islands of their own does anybody need boats.
func usable()->bool:return w.match_map.get("boats",false) and _port()!=null
func wants_yard()->bool:return usable()

func _port():
	if kept.get("rev")!=w.revision:
		if !w.edits.is_empty():return kept.get("port")
		kept={"rev":w.revision,"port":null}
		# Not every water leads anywhere: the pond behind the village has a shore
		# too. The quay lies on the sea that reaches a place no road leads to.
		var goals=g.gates.map(func(x):return x.p)+g.tribes.list.map(func(x):return x.home)
		for p in goals:
			if w.reachable(b.home,p):continue
			for far in [f.deep.shore(p,20.,null,false,p),f.deep.shore(p,24.,null,false,p,[],false,func(x):return x.land.distance_squared_to(p)>225.)]:
				if far==null:continue
				kept.far=far.sea
				kept.port=_berth([])
				if kept.port!=null:return kept.port
	return kept.port

# Boats may be launched up to 21 metres from the hearth (fleet.gd can_supply). A
# little farther out every order would be refused.
func _berth(taken:Array):
	return f.deep.shore(b.home,20.5,null,false,b.home,taken,false,func(x):return x.sea.distance_to(b.home)<=20.9 and f.deep.connected(x.sea,kept.far))

func quay()->Vector2:
	var port=_port()
	return port.land if port else b.home

# Where a party goes ashore: right at a gate, but well outside a village.
func beach(p:Vector2,gate:bool)->Vector2:
	if gate:return p
	var port=_port()
	if port==null:return Vector2.INF
	var there=f.deep.shore(p,24.,port.sea,false,p,f.nearby_ports(),false,func(x):return x.land.distance_squared_to(p)>132.)
	return there.land if there else Vector2.INF

# --- requests ---------------------------------------------------------------------

func ready_for(_i:int)->bool:
	return usable() and !m().asks.any(func(a):return a.tag=="gate") and !_any("gate")

func _any(tag:String)->bool:
	for id in trips():
		if trips()[id].tag==tag and trips()[id].stage!="home":return true
	return false

# A crew for the gate i across the water.
func ask(i:int,men:Array)->bool:
	if !ready_for(i):return false
	men=men.slice(0,10)
	b.errand(i,men,true)
	_ask("gate",b.ids(men),g.gates[i].p)
	b.go(men,quay())
	return true

func carry(list:Array,to:Vector2)->bool:
	if !usable():return false
	_ask("war",list.duplicate(),to)
	b.go(b.people(list),quay())
	return true

# Home again with people who stand on a foreign shore.
func fetch(list:Array):
	if list.is_empty() or !usable():return
	_ask("fetch",list.duplicate(),quay())

func _ask(tag:String,list:Array,to:Vector2):
	m().asks.append({"tag":tag,"ids":list,"to":to,"at":g.elapsed})

func drop(tag:String):
	m().asks=m().asks.filter(func(a):return a.tag!=tag)

# These people stay here, whatever boat they waited for.
func leave(list:Array):
	for a in m().asks:a.ids=a.ids.filter(func(id):return id not in list)
	m().asks=m().asks.filter(func(a):return !a.ids.is_empty())
	for id in trips().keys():
		var trip=trips()[id]
		if trip.stage not in ["go","board"]:continue
		var c=f.get_craft(id)
		if c and c.waiting.any(func(x):return x in list):b.give("halt",{"c":id})
		trip.ids=trip.ids.filter(func(x):return x not in list)
		if trip.ids.is_empty():trips().erase(id)

func moving(tag:String)->bool:
	return m().asks.any(func(a):return a.tag==tag and !a.ids.is_empty()) or _any(tag)

func waits(id:int)->bool:
	if m().asks.any(func(a):return id in a.ids):return true
	for c in trips():
		if trips()[c].stage in ["go","board","hold","sail"] and id in trips()[c].ids:return true
	return false

func holds()->Array:
	var out=[]
	for a in m().asks:out.append_array(a.ids)
	for id in trips():
		if trips()[id].stage!="home":out.append_array(trips()[id].ids)
	return out

# Fighters of ours who stand where no road leads home and have no job there.
func lost(list:Array):
	if !usable():return
	var no=b.taken()
	var men=list.filter(func(u):return !no.has(u.id) and !b.fighting(u))
	if !men.is_empty():fetch(b.ids(men.slice(0,10)))

# How many people all boats together take across at once.
func seats()->int:return 5*maxi(1,fleet().size())

# A boat that lies at home without work for a while: the next party may go.
func idle()->bool:
	return m().quiet>25.

# --- a tribe taken over ---------------------------------------------------------------

# Boats under way finish what their player wanted.
func inherit():
	for c in fleet():
		if c.passengers.is_empty() and c.waiting.is_empty() and c.phase!="moving":continue
		var to=c.queued if c.queued!=null else (c.drop if c.drop!=null else c.target)
		trips()[c.id]={"tag":"kept","stage":"sail" if c.waiting.is_empty() else "board","ids":c.passengers+c.waiting,"to":to if to!=null else c.p,"since":g.elapsed,"at":g.elapsed,"seen":-1,"tries":0}

# --- every two seconds -----------------------------------------------------------------

func drive()->float:
	var own=fleet()
	for id in trips().keys():
		var c=f.get_craft(id)
		if c==null or c.hp<=.0:
			trips().erase(id)
			m().failed+=1
	for a in m().asks.duplicate():
		a.ids=a.ids.filter(func(id):return !b.people([id]).is_empty())
		if a.ids.is_empty() or a.tag=="fetch" and g.elapsed-a.at>240.:m().asks.erase(a)
	for c in own:
		if !f.afloat(c):continue
		if trips().has(c.id):_trip(c,trips()[c.id])
		else:_assign(c)
	_build(own)
	m().quiet=m().quiet+3. if !own.is_empty() and trips().is_empty() and m().asks.is_empty() and !b.s.alert else .0
	return 1.6 if !trips().is_empty() or !m().asks.is_empty() else 3.

func _build(own:Array):
	if !usable() or b.s.alert or g.elapsed<m().later or !w.edits.is_empty():return
	if g.elapsed<150. and !b.counts.boatyard:return # the yard first, it makes boats cheaper
	if own.filter(func(c):return !c.air).size()>=_wanted() or !b.price("skiff"):return
	m().later=g.elapsed+6.
	# Not again at a beach from where no boat gets out to sea.
	var port=_berth(f.nearby_ports()+m().shy)
	var place=f.plan(port.sea,"skiff",b.row)[0] if port else null
	if place==null or !f.deep.connected(place.sea,kept.far):
		m().later=g.elapsed+(8. if port else 20.)
		if port:m().shy.append(port.sea)
		else:m().shy.clear()
		return
	b.give("invoke",{"a":"skiff","p":[port.sea.x,port.sea.y]})
	m().built+=1

func _sail(c,p:Vector2):b.give("send",{"c":c.id,"p":[p.x,p.y]})

func _assign(c):
	if c.phase!="idle":return
	if !c.passengers.is_empty():
		# Somebody is still aboard without an aim: put them ashore.
		b.give("unload",{"c":c.id})
		return
	if c.air:return
	for a in m().asks:
		var crew=b.people(a.ids).filter(func(u):return b.ready(u) and !b.fighting(u))
		if crew.is_empty():continue
		b.by_distance(crew,c.p)
		var first=crew[0]
		crew=crew.filter(func(u):return w.reachable(first.p,u.p)).slice(0,c.cap)
		var list=b.ids(crew)
		a.ids=a.ids.filter(func(id):return id not in list)
		var trip={"tag":a.tag,"stage":"board","ids":list,"to":a.to,"since":g.elapsed,"at":g.elapsed,"seen":-1,"tries":0}
		trips()[c.id]=trip
		if a.ids.is_empty():m().asks.erase(a)
		if c.dock!=null and w.reachable(first.p,c.dock):_board(c,trip)
		else:
			trip.stage="go"
			_sail(c,first.p)
		return
	if c.p.distance_squared_to(quay())>200.:
		trips()[c.id]={"tag":"home","stage":"home","ids":[],"to":quay(),"since":g.elapsed,"at":g.elapsed,"seen":-1,"tries":0}
		_sail(c,quay())

func _board(c,trip:Dictionary):
	trip.stage="board"
	trip.at=g.elapsed
	b.give("ferry",{"u":trip.ids,"t":c.id})
	# A war party does not cross in handfuls: its boats fill first, then all go.
	if trip.tag!="war":_sail(c,trip.to)

# A full boat of the war fleet lies at the quay until the others are full too.
func _hold(c,trip:Dictionary):
	var s=b.s.war
	if s.phase!="sail":
		_give_up(c,trip) # called off: ashore again
		return
	var all=trips().keys().filter(func(id):return trips()[id].tag=="war" and trips()[id].stage in ["go","board","hold"])
	var full=all.filter(func(id):return trips()[id].stage=="hold")
	var left=m().asks.any(func(a):return a.tag=="war" and !a.ids.is_empty())
	var more=left and fleet().filter(func(x):return !x.air and x.id not in full).size()+int(_wanted()>fleet().size())>0
	var since=g.elapsed
	for id in full:since=minf(since,trips()[id].held)
	if (full.size()<all.size() or more) and g.elapsed-since<TOGETHER.get(s.kind,60.):return
	var aboard=[]
	for id in full:
		var boat=f.get_craft(id)
		var way=trips()[id]
		way.ids=boat.passengers.duplicate()
		way.stage="sail"
		way.at=g.elapsed
		way.tries=0
		aboard.append_array(way.ids)
		_sail(boat,way.to)
	# Who found no room stays at home. The strike waits only for these.
	drop("war")
	for id in all:
		if id not in full:_give_up(f.get_craft(id),trips()[id])
	b.war.embarked(aboard)

# How many boats this tribe would like to have right now.
func _wanted()->int:
	var people=0
	for a in m().asks:people+=a.ids.size()
	for id in trips():
		if trips()[id].tag=="war" and trips()[id].stage in ["go","board","hold"]:people+=trips()[id].ids.size()
	# The fleet lies ready before hearths count, and grows in a long match.
	return clampi(ceili(people/5.),b.level.boats if g.elapsed>b.level.siege*1.2 else 1,b.level.boats+(int(g.elapsed>b.level.siege*2.)+int(g.elapsed>b.level.siege*3.) if b.level.boats>1 else 0))

func _give_up(c,trip:Dictionary):
	m().failed+=1
	trip.ids=[]
	trip.stage="home"
	trip.at=g.elapsed
	b.give("halt",{"c":c.id})
	_sail(c,quay())

func _trip(c,trip:Dictionary):
	var t=g.elapsed
	# Progress is a person more aboard or ashore, or a metre made good.
	var sign0=c.passengers.size()*100-c.waiting.size()
	if c.phase=="moving":sign0=1000+int(c.p.distance_to(c.dst if c.dst!=null else trip.to))
	if sign0!=trip.seen:
		trip.seen=sign0
		trip.at=t
	var stuck:bool=t-trip.at>SLOW
	match trip.stage:
		"go":
			var crew=b.people(trip.ids)
			if crew.is_empty():_give_up(c,trip)
			elif c.phase=="idle":
				if c.dock!=null and w.reachable(crew[0].p,c.dock):_board(c,trip)
				elif trip.tries<2:
					trip.tries+=1
					_sail(c,crew[0].p)
				else:_give_up(c,trip)
			elif stuck:_give_up(c,trip)
		"board":
			if c.phase in ["moving","unloading"]:trip.stage="sail"
			elif c.phase=="idle":
				if !c.passengers.is_empty():
					if trip.tag=="war":
						trip.stage="hold"
						trip.held=t
						trip.at=t
					else:
						trip.stage="sail"
						_sail(c,trip.to)
				elif trip.tries<2:
					trip.tries+=1
					_board(c,trip)
				else:_give_up(c,trip)
			elif stuck or t-trip.since>110.:
				# Those who made it aboard go, the others are free.
				b.give("halt",{"c":c.id})
				trip.at=t
				if c.passengers.is_empty():_give_up(c,trip)
				elif trip.tag=="war":
					trip.ids=c.passengers.duplicate()
					trip.stage="hold"
					trip.held=t
				else:
					trip.ids=c.passengers.duplicate()
					trip.stage="sail"
					_sail(c,trip.to)
		"hold":
			if c.passengers.is_empty():_give_up(c,trip)
			else:_hold(c,trip)
		"sail":
			if c.passengers.is_empty() and c.phase=="idle":
				var over=b.people(trip.ids).filter(func(u):return !u.ship)
				m().landed+=over.size()
				if trip.tag=="fetch":m().home+=over.size()
				trip.ids=[]
				trip.stage="home"
				trip.tries=0
				trip.at=t
				if c.p.distance_squared_to(quay())>100. or c.dock==null:_sail(c,quay())
			elif c.phase=="idle" or stuck:
				trip.tries+=1
				trip.at=t
				if trip.tries==1:_sail(c,trip.to)
				elif trip.tries==2:b.give("unload",{"c":c.id})
				elif trip.tries==3:_sail(c,quay())
				elif trip.tries>4:trips().erase(c.id)
		"home":
			if c.phase=="idle":
				if c.p.distance_squared_to(quay())<=300. or trip.tries>1:trips().erase(c.id)
				else:
					trip.tries+=1
					_sail(c,quay())
			elif stuck:
				trips().erase(c.id)
				b.give("halt",{"c":c.id})
