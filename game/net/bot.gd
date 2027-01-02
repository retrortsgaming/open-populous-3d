extends RefCounted

# The mind of one computer tribe in a shared match. It grew out of the rival of
# The Long Tide (opponent.gd): one matter at a time, war parties that march as
# one, boats with a job. New here: any row, several enemies, allies, and every
# deed is an order through orders.gd, as from a person. The single game keeps
# its own rival.
#   bot.gd        what it sees, the village, training, gates, guards, defence
#   bot_war.gd    the war party
#   bot_sea.gd    boats: crew, crossing, landing, way back, next trip
#   bot_magic.gd  the Navigator's powers
#   bot_kneel.gd  people for the landmarks
# s is all it remembers: plain values and ids.
const A=preload("res://catalogue.gd")
const Edge=preload("res://net/gate_edge.gd")
const War=preload("res://net/bot_war.gd")
const Sea=preload("res://net/bot_sea.gd")
const Magic=preload("res://net/bot_magic.gd")
const Kneel=preload("res://net/bot_kneel.gd")
const HOME=18.     # an enemy this close to the hearth is an attack
const REACH=8.     # who stands at a gate
const STUCK=14.    # seconds without a step nearer before a group is sent again
const TRUST=40.    # so long a gate is left alone after a failure
const LEAVE=60.    # what a player has ordered is finished first, for so long
const EARLY=150.   # the first people take free gates, the Navigator helps, one stays at home
const ROOF=60.     # until then timber is kept for the first lodge
var g
var w
var v
var f
var all           # bots.gd
var row=0
var level
var home=Vector2.ZERO
var war
var sea
var magic
var kneel
var s={}
# What it sees now, made new with every thought.
var tribe
var troops=[]
var hands=[]
var foes=[]        # enemies on foot who can be seen
var pals=[]        # fighters of allies
var at_gate=[]     # by gate: [their strength, ours, of allies]
var near_home=[]
var danger=0.
var counts={}
var works=0
var lots=[]

func _init(game,owner_ref,r:int,how:Dictionary,inherits:bool):
	g=game
	w=g.world
	v=g.village
	f=g.fleet
	all=owner_ref
	row=r
	level=how
	tribe=g.tribes.list[row]
	home=tribe.home
	s={"orders":0,"n":0,"due":{},"errands":[],"posts":{},"avoid":{},"kept":{},"trips":{},"war":War.fresh(),"sea":Sea.fresh(),"magic":Magic.fresh(),"kneel":Kneel.fresh(),
		"alert":false,"plans":0,"lodge_later":.0,"tower_later":.0,"yard_later":.0,"post_later":.0,"since":g.elapsed,"roads":{},"cut":{},"last_foe":home}
	war=War.new(g,self)
	sea=Sea.new(g,self)
	magic=Magic.new(g,self)
	kneel=Kneel.new(g,self)
	var t=g.elapsed
	# Each matter has its own time. The one that waits longest comes first.
	s.due={"army":t,"town":t,"train":t+1.,"hands":t+20.,"war":t,"sea":t+4.,"magic":t+3.,"watch":t+30.,"roads":t+9.}
	if inherits:_inherit()

# --- small helpers -----------------------------------------------------------

# The same number on every PC, another one with every call.
func dice(n:int)->int:
	s.n+=1
	return posmod(hash([g.map_seed,row,s.n]),n)

func give(k:String,extra={})->bool:
	var o={"k":k,"u":[],"p":[],"a":"","f":0,"t":0,"c":0,"s":0,"w":0}
	o.merge(extra,true)
	s.orders+=1
	var done=g.orders.apply(row,o)
	g.tribes.act(row)
	return done

static func ids(list)->Array:return list.map(func(u):return u.id)

func people(list)->Array:
	var out=[]
	for id in list:
		var u=g.by_id(id)
		if u and u.hp>.0 and u.team==row:out.append(u)
	return out

func by_distance(list:Array,p:Vector2):
	list.sort_custom(func(a,b):
		var x=a.p.distance_squared_to(p)
		var y=b.p.distance_squared_to(p)
		return x<y or (x==y and a.id<b.id))

func go(list:Array,p:Vector2,forced=false)->bool:
	var able=list.filter(func(u):return !u.ship and !u.transport and !u.garrison)
	if able.is_empty():return false
	return give("send",{"u":ids(able),"p":[p.x,p.y],"f":int(forced)})

static func worth(u)->float:
	if u.role in ["hand","echo"]:return .0
	return (2. if u.hero else (.7 if u.role=="mender" else 1.))*clampf(u.hp/u.max,.25,1.)

static func strength(list)->float:
	var n=.0
	for u in list:n+=worth(u)
	return n

static func walking(u)->bool:return u.index<u.route.size()
static func fighting(u)->bool:return u.foe!=0 or u.pin!=0 or u.delay>.0

func ready(u)->bool:
	return u.hp>.0 and !u.ship and !u.transport and !u.garrison and !u.reserved_watch and !u.panic and !u.home_phase and u.debark<=.0 and u.air<=.0 and u.stun<=.0 and !u.ragdoll and u.drown<=.0 and !u.trance

func price(id:String,spare=0)->bool:
	return g.can_arm(id)=="" and v.wood[row]>=A.ACTIONS[id].get("wood",0)+spare

# With this gate all would be ours, and a minute later the match is over. Not in
# the first minutes, unless the strongest computer was asked for.
func too_soon(i:int)->bool:
	if g.elapsed>=level.last:return false
	for k in g.gates.size():
		if k!=i and !ours(g.gates[k]):return false
	return true

func enemies()->Array:
	return g.tribes.list.filter(func(t):return t.out<.0 and g.tribes.is_enemy(row,t.row))

# Gates give room for more people (net/gate_edge.gd), and it makes use of that.
func folk()->int:return level.folk+Edge.people*tribe.edge

# What one gate more is worth to it, in the points that gates and hearths are weighed with.
func prized()->float:return Edge.people*.6+Edge.pace*22.

# Another alliance holds more gates than ours: that is what has to change first.
func behind()->bool:return enemies().any(func(t):return t.edge>tribe.edge)

func ours(gate)->bool:return gate.row>=0 and g.tribes.is_ally(row,gate.row)

# --- a thought ----------------------------------------------------------------

func think():
	g.tribes.act(row)
	look()
	var t=g.elapsed
	for k in 2:
		var first=""
		for key in s.due:
			if s.due[key]<=t and (first=="" or s.due[key]<s.due[first]):first=key
		if first=="":break
		var wait=call("_"+first)
		s.due[first]=t+(wait if wait is float else 2.)*(level.pace if first!="war" else 1.)
	g.tribes.act(0)

func look():
	troops=[]
	hands=[]
	foes=[]
	pals=[]
	near_home=[]
	danger=.0
	at_gate=g.gates.map(func(_x):return [.0,.0,.0])
	counts={"hand":0,"guardian":0,"slinger":0,"mender":0,"navigator":0,"echo":0,"turncoat":0,"mage":0}
	for u in g.units:
		if u.hp<=.0 or u.team<0:continue
		var mine=u.team==row
		if mine:
			counts[u.role]=counts.get(u.role,0)+1
			if u.role=="hand":
				hands.append(u)
				continue
			if !ready(u) or u.role=="echo":continue
			troops.append(u)
		elif u.ship or u.garrison or u.drown>.0 or u.home_phase:continue
		elif g.tribes.is_ally(row,u.team):
			if u.role in ["hand","echo"]:continue
			pals.append(u)
		else:
			if u.veil or u.untouchable:continue
			foes.append(u)
			if u.p.distance_squared_to(home)<HOME*HOME and u.role!="hand":
				near_home.append(u)
				danger+=worth(u)
		var side=1 if mine else (2 if g.tribes.is_ally(row,u.team) else 0)
		for i in g.gates.size():
			if u.p.distance_squared_to(g.gates[i].p)<REACH*REACH:
				at_gate[i][side]+=worth(u)
				break
	lots=[]
	works=0
	for id in ["lodge","hall","lookout","boatyard","post"]:counts[id]=0
	for site in v.sites:
		if site.team!=row or site.state=="ruin":continue
		lots.append(site)
		var kind="post" if site.has("outpost") else site.kind
		counts[kind]=counts.get(kind,0)+1
		if site.state!="ready":works+=1
	for id in s.kept.keys():
		if !kept(id):s.kept.erase(id)
	var was=s.alert
	s.alert=!near_home.is_empty() and danger>=.6
	if s.alert:
		by_distance(near_home,home)
		s.last_foe=near_home[0].p
		if !was:s.due.army=g.elapsed

# --- a tribe taken over --------------------------------------------------------

# Whoever is on the way, on patrol, at a post or fighting for a player who has
# left goes on with that. Queue, buildings, boats, muster points and timers are
# those of the tribe and are not touched.
func _inherit():
	for u in g.units:
		if u.team!=row or u.hp<=.0 or u.ship:continue
		if walking(u) or fighting(u) or !u.chain.is_empty() or u.has("stay") or u.garrison or u.reserved_watch:s.kept[u.id]=g.elapsed+LEAVE
	sea.inherit()
	s.war.next=maxf(level.first,g.elapsed+45.)

func kept(id)->bool:
	var u=g.by_id(id)
	if u==null or u.hp<=.0 or u.team!=row or g.elapsed>s.kept[id]:return false
	return walking(u) or fighting(u) or !u.chain.is_empty() or u.has("stay")

# --- the village ---------------------------------------------------------------

func beds_free()->int:return g.tribes.room(row)

# Towards the nearest enemy.
func front()->float:
	var best=null
	for t in enemies():
		if best==null or home.distance_squared_to(t.home)<home.distance_squared_to(best.home):best=t
	return home.angle_to_point(best.home) if best else home.angle_to_point(Vector2.ZERO)

func _town():
	var wait=3.4
	if hands.is_empty() or !w.edits.is_empty():return wait
	var ample=hands.size()>=4 and v.wood[row]>=50
	if works>int(ample):return wait
	var t=g.elapsed
	var id=""
	var p=null
	if s.alert and danger>3.:return wait
	# Nothing stands but the hearth at the start: a roof first, then the hall.
	if !counts.lodge and t>=s.lodge_later:id="lodge"
	elif !counts.hall and t>18.:id="hall"
	elif sea.wants_yard() and !counts.boatyard and counts.hall and t>=s.yard_later:id="boatyard"
	elif beds_free()<=(5 if v.wood[row]>=45 and tribe.mana>=70. else 2) and tribe.limit<folk()+4 and t>=s.lodge_later:
		for lot in lots:
			if lot.kind=="lodge" and lot.level==1 and lot.state=="ready":
				id="upgrade"
				p=lot.p
				break
		if p==null:id="lodge"
	elif counts.lookout<_towers() and t>=s.tower_later:id="lookout"
	elif t>200. and v.wood[row]>=40 and t>=s.post_later:
		p=_gate_plot()
		s.post_later=t+(24. if p==null else 70.)
		if p!=null:id="lookout"
	if id=="" or !price(id):return wait
	if p==null:p=_plot(id)
	if p==null or v.reason(p,id,row)!="":
		if id=="boatyard":s.yard_later=t+25.
		elif id=="lookout":s.tower_later=t+45.
		elif id=="lodge":s.lodge_later=t+20.
		return wait+3.
	give("invoke",{"a":id,"p":[p.x,p.y]})
	return 6. if ample else 11.

# No home has one at the start. The first comes with the first attacks (LEVELS), when the
# army has a hall behind it.
func _towers()->int:
	var t=g.elapsed-level.first
	return int(t>-60.)+int(t>60.)+(int(t>200.)+int(t>450.) if level.tricks>1 else 0)

func _plot(id:String):
	s.plans+=1
	var face=front()
	if id=="boatyard":return _shore_plot()
	var tower=id=="lookout"
	var best=null
	var cost=INF
	for j in 14:
		var off=((j+1)>>1)*(-1 if j%2 else 1)
		var angle=face+(.4*off if tower else PI+.45*off)+.3*sin(s.plans*2.7)
		var p=home+Vector2.from_angle(angle)*((7.+1.3*((j+s.plans)%3)) if tower else (4.6+1.5*((j+s.plans)%4)))
		if v.reason(p,id,row)!="":continue
		# Not under the crown of the two old trees of a village (shared_maps.gd OAKS).
		if g.climate.woods.any(func(o):return o.kind=="oak" and !o.get("cleared",false) and p.distance_to(o.p)<A.ACTIONS[id].radius+o.scale):continue
		var c=absf(angle_difference(face+(0. if tower else PI),angle))*(2. if tower else .3)+absf(w.altitude(p)-.9)
		for lot in lots:
			if tower==(lot.kind=="lookout"):c+=maxf(.0,(7.5 if tower else 3.6)-p.distance_to(lot.p))*(2. if tower else 1.)
		if c<cost:
			cost=c
			best=p
	if best!=null:return best
	# Look over the whole ground of the village, a part of it each time.
	for j in 50:
		var k=float((j*7+s.plans*11)%240)
		var p=home+Vector2.from_angle(2.39996*k)*((5.6 if tower else 4.1)+.43*sqrt(k))
		if v.reason(p,id,row)=="":return p
	return null

func _shore_plot():
	var quay=sea.quay()
	for j in 90:
		var k=float((j*7+s.plans*13)%360)
		var p=home+Vector2.from_angle(2.39996*k)*(5.2+.41*sqrt(k))
		if p.distance_squared_to(quay)<100. and v.reason(p,"boatyard",row)=="":return p
	return null

# A lookout beside a gate that is held.
func _gate_plot():
	for i in g.gates.size():
		var gate=g.gates[i]
		if gate.row!=row or at_gate[i][0]>.0 or v.gate_post(i) or !w.reachable(home,gate.p):continue
		var face=home.angle_to_point(gate.p)
		for j in 14:
			var q=gate.p+Vector2.from_angle(face+((j+1)>>1)*(-1 if j%2 else 1)*.45)*(5.3+.8*(j%4))
			if v.outpost_gate(q)==i and v.reason(q,"lookout",row)=="":return q
	return null

# For half a minute, then a minute and a half as always, until he can be paid.
func saving()->bool:
	return !s.alert and g.elapsed-s.get("mage_wish",-99.)<35. and g.mage.wanted(row,7)

func _train():
	var t=g.elapsed
	if tribe.training.size()>=2 or beds_free()<=0 and !hands.is_empty():return 1.3
	var want=mini(level.hands,4+int(t>100.)+int(t>300.))
	var id="guardian"
	if hands.is_empty() or hands.size()<want and !tribe.training.any(func(j):return j.role=="hand") and !(s.alert and hands.size()>1):id="hand"
	elif v.halls[row]:
		var army=counts.guardian+counts.slinger+counts.mender
		if counts.slinger<2:id="slinger"
		elif counts.mender<1 or counts.mender*7<army and army>10:id="mender"
		elif counts.guardian<5:id="guardian"
		elif counts.slinger*2<army:id="slinger"
		# One Mage behind a real army. An easy computer thinks of him late.
		if army>=7 and t>330.-60.*level.tricks and g.mage.wanted(row,army):
			if price("mage"):id="mage"
			else:
				if t-s.get("mage_wish",-99.)>90.:s.mage_wish=t
				if saving() and tribe.mana<A.ACTIONS.mage.light:return 1.3
	if tribe.player_count>=folk() and id!="hand":return 3.
	if !price(id):return 1.3
	# A grown army keeps something back for a power, and a village without a
	# hall saves for it.
	if id!="hand" and !s.alert:
		if troops.size()>=12 and tribe.leader and tribe.mana<A.ACTIONS[id].light+26.:return 1.3
		if !counts.lodge and t<ROOF and !price(id,A.ACTIONS.lodge.wood):return 1.3
		if !counts.hall and t>18. and t<300. and troops.size()>=4 and (tribe.mana<A.ACTIONS[id].light+32. or !price(id,A.ACTIONS.hall.wood)):return 1.3
	give("arm",{"a":id})
	return 1.3

# Builders who stand about get work again, a boat may have left them somewhere.
func _hands():
	var idle=hands.filter(func(u):return !u.auto_work and u.task=="" and !walking(u) and !u.ship and !s.kept.has(u.id))
	if !idle.is_empty():give("arm",{"a":"work","u":ids(idle)})
	return 6.

# An archer for a lookout without one, if there are enough. A tribe rich in
# archers fills its lookouts further: one in six of them may stand up there.
func _watch():
	var pool=spare().filter(func(u):return u.role=="slinger" and !fighting(u))
	if counts.slinger<4 or pool.is_empty() or troops.size()<9:return 9.
	var crew=g.combat.watch.crew
	var manned=0
	var up=0
	for t in g.climate.towers:
		if t.team==row and t.hp>.0 and t.get("gunner",0):
			manned+=1
			up+=crew.count(t)
	var more=manned>=(1 if troops.size()<16 else 2)
	if more and (troops.size()<16 or (up+1)*6>counts.slinger):return 15.
	for t in g.climate.towers:
		if t.team!=row or t.hp<=.0 or !t.get("site",0):continue
		if (crew.room(t)<=0 or t.station!="manned") if more else (t.get("gunner",0) or t.get("station","")!=""):continue
		by_distance(pool,t.p)
		for u in pool:
			if u.p.distance_squared_to(t.p)>196. or !g.combat.watch.eligible(u):continue
			give("man_watch",{"u":[u.id],"t":t.id})
			return 12.
	return 12.

# --- who is free -----------------------------------------------------------------

func taken()->Dictionary:
	var out={}
	for id in s.war.ids:out[id]=true
	for e in s.errands:
		for id in e.ids:out[id]=true
	for i in s.posts:
		for id in s.posts[i]:out[id]=true
	for id in s.kept:out[id]=true
	for id in sea.holds():out[id]=true
	for id in s.kneel.ids:out[id]=true
	return out

func spare()->Array:
	var no=taken()
	return troops.filter(func(u):return !no.has(u.id))

# Of these, who can walk home. The rest needs a boat.
func on_land(list:Array)->Array:
	return list.filter(func(u):return w.reachable(u.p,home))

# --- gates, guards, defence ---------------------------------------------------------

func _army():
	_posts()
	_errands()
	kneel.watch()
	var pool=spare()
	if s.alert:
		_defend(pool)
		return 1.4
	var here=on_land(pool)
	if _urgent(here):return 2.5
	if kneel.send(here):here=on_land(spare())
	if !war.massing():_gates(here)
	pool=spare()
	_help(on_land(pool))
	_settle(on_land(spare()))
	return 2.6

# Everybody at home first, then those who are out, as many as it takes.
func _defend(pool:Array):
	var need=danger*1.25+2.
	var men=on_land(pool)
	if strength(men)<need:
		for e in s.errands.duplicate():
			var crew=people(e.ids)
			if e.get("sea",false) or crew.is_empty() or crew[0].p.distance_to(home)>40.:continue
			s.errands.erase(e)
			men.append_array(crew.filter(ready))
	if strength(men)<need:
		for i in s.posts.keys():
			var crew=people(s.posts[i])
			if crew.is_empty() or !w.reachable(crew[0].p,home) or crew[0].p.distance_to(home)>34.:continue
			s.posts.erase(i)
			men.append_array(crew.filter(ready))
	if strength(men)<need*.9:men.append_array(war.call_home(danger))
	men=men.filter(ready)
	if men.is_empty():return
	var p=s.last_foe
	# Meet a column on its way in, not behind it.
	if p.distance_to(home)>10.:
		var q=w.nearest(home.move_toward(p,8.),5)
		if q!=null:p=q
	var idle=men.filter(func(u):return !fighting(u) and !(walking(u) and u.goal.distance_squared_to(p)<25.) and !(u.hero and u.hp<u.max*.4))
	if !idle.is_empty():go(idle.slice(0,12),p)

# Somebody holds every gate and will win in a minute: the weakest one is taken
# back with all there is. And when it is us, everybody helps to keep them.
func _urgent(pool:Array)->bool:
	var lord=g.tide.master()
	if lord<0:return false
	var own:bool=lord==g.tribes.side[row]
	var best=-1
	var cost=INF
	for i in g.gates.size():
		var c=at_gate[i][0]*2.+home.distance_to(g.gates[i].p)*.1
		if own:c=home.distance_to(g.gates[i].p)*.1+at_gate[i][1]-at_gate[i][0]*3.
		if !w.reachable(home,g.gates[i].p):c+=30.
		if c<cost:
			cost=c
			best=i
	if own:war.halt_plans()
	elif w.reachable(home,g.gates[best].p):
		war.turn_to_gate(best)
		pool+=war.ashore(g.gates[best].p)
	var men=pool.filter(func(u):return !fighting(u) and !walking(u) and u.p.distance_squared_to(g.gates[best].p)>16.)
	if men.size()<2:return false
	by_distance(men,g.gates[best].p)
	if w.reachable(home,g.gates[best].p):errand(best,men.slice(0,maxi(2,men.size()-2)))
	else:sea.ask(best,men)
	return true

func errand(i:int,men:Array,by_sea=false):
	if men.is_empty():return
	var p=g.gates[i].p
	s.errands.append({"i":i,"ids":ids(men),"since":g.elapsed,"at":g.elapsed,"best":INF,"tries":0,"sea":by_sea})
	if !by_sea:go(men,p)

# A group on its way to a gate: still alive, still getting nearer, still strong
# enough, already there?
func _errands():
	for e in s.errands.duplicate():
		var crew=people(e.ids)
		e.ids=ids(crew)
		var gate=g.gates[e.i]
		if crew.is_empty():
			s.errands.erase(e)
			s.avoid[e.i]=g.elapsed+(12. if at_gate[e.i][0]<2. else TRUST)
			continue
		if e.sea and crew.any(func(u):return u.ship or u.transport or sea.waits(u.id)):
			e.at=g.elapsed
			continue
		var there=0
		var far=.0
		for u in crew:
			var d=u.p.distance_to(gate.p)
			far+=d/crew.size()
			there+=int(d<REACH)
		var foe=at_gate[e.i][0]
		if ours(gate) and foe<=.0 and (gate.row==row or at_gate[e.i][2]>.0):
			s.errands.erase(e)
			if gate.row==row:_garrison(e.i,crew)
			continue
		if foe>strength(crew)*1.7+1. and there<crew.size():
			s.errands.erase(e)
			s.avoid[e.i]=g.elapsed+TRUST
			if !e.sea:go(crew,_guard_place(),true)
			continue
		if far<e.best-.8 or there>=crew.size() and (foe>.0 or gate.w<1. or gate.fight):
			e.best=minf(e.best,far)
			e.at=g.elapsed
		var lazy=crew.filter(func(u):return !walking(u) and !fighting(u) and ready(u) and u.p.distance_squared_to(gate.p)>12.)
		if g.elapsed-e.at>STUCK or !lazy.is_empty() and lazy.size()*2>=crew.size() and g.elapsed-e.since>4.:
			e.tries+=1
			if e.tries>5 or g.elapsed-e.at>STUCK*2.5:
				s.errands.erase(e)
				s.avoid[e.i]=g.elapsed+TRUST
				continue
			go(lazy if !lazy.is_empty() else crew,gate.p)

# Two stay at a gate that was taken, more where enemies are about.
func _garrison(i:int,crew:Array):
	var stay=crew.filter(func(u):return !u.hero)
	by_distance(stay,g.gates[i].p)
	var n=2
	if troops.size()<9:n=1
	if !w.reachable(home,g.gates[i].p):n=5
	var old=people(s.posts.get(i,[]))
	s.posts[i]=ids(old+stay.slice(0,maxi(0,n-old.size())))

func _posts():
	for i in s.posts.keys():
		var crew=people(s.posts[i])
		s.posts[i]=ids(crew)
		var gate=g.gates[i]
		if crew.is_empty() or gate.row!=row:
			s.posts.erase(i)
			if !crew.is_empty() and at_gate[i][0]<=strength(crew)*1.3:errand(i,crew,!w.reachable(crew[0].p,home))
			continue
		var back=crew.filter(func(u):return ready(u) and !walking(u) and !fighting(u) and u.p.distance_squared_to(gate.p)>30. and w.reachable(u.p,gate.p))
		if !back.is_empty():go(back,gate.p)

# Which gates are open to us, the nearest and least guarded first. Two allied
# computers never run for the same one.
func _gates(pool:Array):
	var home_guard=int(troops.size()>3) if g.elapsed<EARLY else (2 if troops.size()<14 else 3)
	# Later the people are kept together for the hearths of the enemies.
	var most=level.errands+int(g.elapsed<EARLY)
	if g.elapsed>=level.siege:
		if troops.size()<(7 if Edge.people>0 and behind() else 10):return
		most=1+int(Edge.people>0 and behind() and troops.size()>=16)
	for round0 in 2:
		if s.errands.size()>=most:return
		var best=-1
		var cost=INF
		for i in g.gates.size():
			var gate=g.gates[i]
			var foe=at_gate[i][0]
			if ours(gate) and foe<=.0 or g.elapsed<s.avoid.get(i,.0) and !(gate.row==row and foe>.0):continue
			if s.errands.any(func(e):return e.i==i) or all.reserved(row,i) or too_soon(i):continue
			if gate.row!=row and at_gate[i][2]>foe and foe>.0:continue
			var c=home.distance_to(gate.p)*.12+foe*1.5-(3. if gate.row==row else .0)-(1. if gate.row<0 else .0)
			if !w.reachable(home,gate.p):
				if !sea.ready_for(i):continue
				# Several free islands: not every fleet makes for the same one.
				c+=6.+dice(60)*.1
			if c<cost:
				cost=c
				best=i
		if best<0:return
		var gate=g.gates[best]
		var foe=at_gate[best][0]
		if !w.reachable(home,gate.p):
			var crew=pool.filter(func(u):return !u.hero and !fighting(u))
			if crew.size()-home_guard<mini(5,maxi(3,ceili(foe*level.nerve)+1)):return
			by_distance(crew,home)
			crew=crew.slice(0,mini(crew.size()-home_guard,maxi(5,ceili(foe*level.nerve)+1)))
			if !sea.ask(best,crew):return
			for u in crew:pool.erase(u)
			continue
		var need=maxf(2. if g.elapsed>60. else 3.,foe*level.nerve+1.)
		var men=pool.filter(func(u):return !fighting(u) and (!u.hero or g.elapsed<EARLY and s.errands.is_empty()) and u.hp>u.max*.45)
		by_distance(men,gate.p)
		var crew=[]
		for u in men:
			if strength(crew)>=need or pool.size()-crew.size()<=home_guard:break
			crew.append(u)
		if strength(crew)<need*.95:
			s.avoid[best]=g.elapsed+7.
			continue
		for u in crew:pool.erase(u)
		errand(best,crew)

# An ally whose village is under attack gets help as long as ours is quiet.
func _help(pool:Array):
	if pool.size()<4 or s.war.phase!="rest":return
	for t in g.tribes.list:
		if t.row==row or t.out>=.0 or !g.tribes.is_ally(row,t.row):continue
		var list=foes.filter(func(u):return u.role!="hand" and u.p.distance_squared_to(t.home)<HOME*HOME)
		var threat=strength(list)
		if threat<1.8 or !w.reachable(home,t.home):continue
		by_distance(list,t.home)
		war.aid(pool,t.row,list[0].p,threat)
		return

# Where the guard of the village stands: outside, on the side of the enemy.
func _guard_place()->Vector2:
	var q=w.nearest(home+Vector2.from_angle(front())*6.6,5)
	return q if q!=null else home

func _settle(pool:Array):
	var p=_guard_place()
	var far=pool.filter(func(u):return !walking(u) and !fighting(u) and u.p.distance_squared_to(home)>169.)
	if !far.is_empty():go(far.slice(0,10),p)
	var hurt=pool.filter(func(u):return u.hero and u.hp<u.max*.35 and u.p.distance_squared_to(home)>80. and !walking(u))
	if !hurt.is_empty():go(hurt,home.move_toward(p,3.),true)
	sea.lost(troops.filter(func(u):return !w.reachable(u.p,home)))

# --- roads --------------------------------------------------------------------------

# A power of the enemy may drown a road that was there at the start. The
# Navigator raises it again.
func _roads():
	if !w.edits.is_empty():return 3.
	var marks=[]
	for i in g.gates.size():marks.append(["g%d"%i,g.gates[i].p])
	for t in enemies():marks.append(["h%d"%t.row,t.home])
	for m in marks:
		var open=w.reachable(home,m[1])
		if open:
			if !s.roads.has(m[0]):s.roads[m[0]]=w.path(home,m[1])
			s.cut.erase(m[0])
		elif s.roads.has(m[0]):
			if s.cut.get(m[0],0)<4 and tribe.leader and ready(tribe.leader) and !s.alert and price("upwell"):
				var gap=_gap(s.roads[m[0]])
				if gap!=null and g.reason(gap,"upwell")=="":
					s.cut[m[0]]=s.cut.get(m[0],0)+1
					give("invoke",{"a":"upwell","p":[gap.x,gap.y]})
					return 9.
	return 8.

func _gap(road):
	var from=null
	var last=home
	for q in road:
		var n=ceili(last.distance_to(q)*2.)
		for j in range(1,n+1):
			var p=last.lerp(q,float(j)/n)
			var wet=w.altitude(p)<.12
			if wet and from==null:from=p
			elif !wet and from!=null:return from.lerp(p,.5)
		last=q
	return from

func _war():return war.drive()
func _sea():return sea.drive()
func _magic():return magic.cast()
