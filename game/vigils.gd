extends RefCounted

# Kneeling stones. People kneel on a ring of fixed seats, the stone fills on
# the 40 Hz clock, and the planet answers. This file owns the rules only.
# vigil_view.gd can be thrown away and rebuilt from these rows at any time.
#
# A row: {id,kind,p,angle,need,ticks,side,progress,state,at,rest,gift,count,
#         effect,to,teach,line,done:[blue,red],face}
# state: "open" "rising" "sinking" "sunk" "spent"
const A=preload("res://catalogue.gd")
const KINDS={
	"tide":{"title":"Tide Stone","r":.68,"need":4,"ticks":800,"hero":false},
	"weather":{"title":"Weather Stone","r":.62,"need":2,"ticks":480,"hero":false,"rest":3600},
	"needle":{"title":"The Needle","r":.5,"need":1,"ticks":320,"hero":true},
	"song":{"title":"Song House","r":1.02,"need":1,"ticks":600,"hero":true},
	"raven":{"title":"Raven Stone","r":.6,"need":1,"ticks":400,"hero":true,"rest":4800}
}
const LIMIT=12
# How far a face may turn from the opening view, and how much further round a
# stone stands whose face is not in the middle of its front.
const SHOWN=.42
const LOOK={"raven":.62}
const SEAT=.42
const ROUSED=80
const RISE=150
const SINK=132
# A Tide Stone that has given its gift comes up again two tides later.
const RETURN=11520
const STORM=208
# What the stones of a skirmish may hold, and how many casts of it.
const GIFTS=[["firestorm",2],["tempest",3],["tsunami",1],["osprey",1],["earthquake",2],["caldera",1]]
const SKIES=["storm","harvest","road"]
const EFFECT_TEXT={
	"storm":"Lightning hunts your enemies",
	"harvest":"The groves grow back and the wounded mend",
	"road":"A drowned road rises",
	"drown":"The sea takes a road",
	"embers":"Fire falls from the sky",
	"ravens":"Three hunters wake"
}
var g
var w
var stones=[]
var members={}
var jobs=[]
var learned=[[],[]]
var serial=1
var finished=0
var announced=0

func _init(game):
	g=game
	w=g.world

func title(s):
	return KINDS[s.kind].title

func by_id(id):
	for s in stones:
		if s.id==id:return s
	return null

func usable(s):
	return s!=null and s.state=="open" and s.rest<=0

func knows(id,side=0):
	return id in learned[side]

# Work done in one tick by n people at a stone that wants `need`. Each missing
# person halves the pace. More than enough gives no bonus.
static func pace(n:int,need:int)->float:
	if n<=0:return .0
	return 1. if n>=need else pow(.5,need-n)

# ---------------------------------------------------------------- placement

func add(kind,p,extra={}):
	if stones.size()>=LIMIT or !KINDS.has(kind):return null
	var k=KINDS[kind]
	var s={"id":serial,"kind":kind,"p":p,"angle":.0,"need":k.need,"ticks":k.ticks,"side":-1,"progress":.0,
		"state":"open","at":0,"rest":0,"gift":"","count":0,"effect":"","to":p,"teach":"","line":"","done":[0,0],"face":.0,"turn":0}
	s.merge(extra,true)
	# Every stone has a face. It looks towards the people it waits for.
	if s.angle==.0:
		var towards=g.BASE if g.stage_index>=0 else (g.BASE+g.RED)*.5
		s.angle=PI*.5-((towards-p)/metric(p)).angle()
		# In a free match it also has to be recognised: the view starts from the
		# south, so the face turns there and only leans towards its people.
		if g.stage_index<0:s.angle=clampf(wrapf(s.angle,-PI,PI),-SHOWN,SHOWN)+LOOK.get(kind,.0)
		if s.angle==.0:s.angle=.001
	s.face=PI*.5-s.angle
	serial+=1
	stones.append(s)
	w.block(p,k.r)
	# A stone of the campaign stands alone in its circle, nothing grows inside.
	_clearing(p,k.r+(1.3 if g.stage_index<0 else 2.3))
	# Nor may a crown hide its face from the opening view.
	_clearing(p+Vector2(.0,k.r+(1.5 if g.stage_index<0 else 2.4))*metric(p),1.5)
	return s

func level(p,radius,slack):
	var h=w.altitude(p)
	if h<.36:return false
	for i in 10:
		var q=p+Vector2.from_angle(i*TAU/10.)*radius
		if !w.passable(q) or absf(w.altitude(q)-h)>slack:return false
	return true

func free_plot(p,radius,berth=5.):
	if absf(p.x)>w.span*.5-4. or absf(p.y)>w.latitude_cap-4. or g.basin.close(p):return false
	if !w.passable(p) or p.distance_squared_to(w.VENT)<20.:return false
	for pair in w.occupied:
		if pair[0].distance_squared_to(p)<pow(pair[1]+radius+.5,2.):return false
	for gate in g.gates:
		if gate.p.distance_squared_to(p)<berth*berth:return false
	for ford in w.BRIDGES:
		if ford.distance_squared_to(p)<16.:return false
	for s in g.omens.settlers:
		if s.p.distance_squared_to(p)<pow(radius+1.5,2.):return false
	for u in g.units:
		if !u.ship and u.p.distance_squared_to(p)<pow(radius+.4,2.):return false
	return true

func trees(p,radius):
	var n=0
	for o in w.props:
		if !o.small and !o.get("cleared",false) and o.p.distance_squared_to(p)<radius*radius:n+=1
	return n

# Walk outward from a design point. `balance` asks for ground equally far from
# both hearths, so neither side starts closer to a gift.
func find_site(anchor:Vector2,near:float,far:float,balance:float,radius=2.,berth=5.,rough=.62):
	var best=null
	var value=INF
	var turn=fposmod(float(g.map_seed)*.6180339,1.)*TAU
	for j in 260:
		var r=near+(far-near)*sqrt(float(j)/260.)
		var p=((anchor+Vector2.from_angle(turn+j*2.39996323)*r)*2.).round()*.5
		if !free_plot(p,radius,berth):continue
		var slope=.0
		if level(p,radius,.34):slope=.0
		elif level(p,radius,rough):slope=1.6
		else:continue
		# A stone leans on nothing. Level ground right under it comes first.
		if !w.Plots.good(w,p,.7):slope+=1.1
		var cost=slope+.55*trees(p,radius+.2)+(9. if timber_near(p,1.7) else .0)+.045*absf(r-near)
		cost+=balance*absf(p.distance_to(g.BASE)-p.distance_to(g.RED))
		# Two stones side by side read as one heap, and their signs overlap.
		for s in stones:cost+=.9*maxf(.0,6.5-((s.p-p)/metric(p)).length())
		if cost>=value or !w.reachable(p,anchor):continue
		value=cost
		best=p
	return best

# Nothing may grow through a stone or between the people who kneel there.
# The match record already keeps the list of cleared plants.
func _clearing(p,radius):
	for i in w.props.size():
		var o=w.props[i]
		if o.get("cleared",false) or o.p.distance_squared_to(p)>radius*radius:continue
		if g.village and g.village.buckets.has(i):
			if o.p.distance_squared_to(p)>pow(radius-(.8 if g.stage_index<0 else .2),2.):continue
			g.village.buckets[i].stock=0
			g.village.buckets[i].grow=-1.
		o.cleared=true
		w.position_prop(o)

func timber_near(p,radius):
	if !g.village:return false
	for lot in g.village.groves:
		if lot.p.distance_squared_to(p)<radius*radius:return true
	return false

func setup():
	var plan=w.profile.get("vigils",null)
	if plan!=null:
		for row in plan:
			var p=row.get("p",g.BASE)
			var extra=row.duplicate()
			extra.erase("kind")
			add(row.kind,p,extra)
		return
	if g.stage_index>=0:return
	var pick=posmod(g.map_seed*7+3,GIFTS.size())
	if !g.expedition:
		var mid=(g.GATES[0]+g.GATES[1])*.5
		var p=null
		for anchor in [mid,g.GATES[0],g.GATES[1]]:
			p=find_site(anchor,5.4,11.,.12)
			if p!=null:break
		if p!=null:_plant("tide",p,{"gift":"firestorm","count":1,"turn":pick})
		return
	for i in 2:
		var p=find_site(g.GATES[i],6.,13.,.12)
		var gift=GIFTS[(pick+i*2)%GIFTS.size()]
		if p!=null:_plant("tide",p,{"gift":gift[0],"count":gift[1],"turn":(pick+i*2)%GIFTS.size()})
	var sky=find_site(w.CROWN,6.,13.,.04)
	if sky!=null:_plant("weather",sky,{"effect":SKIES[g.map_seed%SKIES.size()],"turn":g.map_seed%SKIES.size(),"to":w.BRIDGES[g.map_seed%2]})
	# Reach is an island with little flat ground. Ask for less until it fits.
	var house=null
	for ask in [[6.,13.,2.4,5.,.62],[4.4,12.,2.1,4.1,.8],[3.2,12.,1.8,3.1,1.1]]:
		house=find_site(w.REACH,ask[0],ask[1],.0,ask[2],ask[3],ask[4])
		if house!=null:break
	if house!=null:_plant("song",house,{"teach":"slack"})
	# One stone helps nobody in particular. It stands in the open middle, as
	# far from one hearth as from the other.
	var crag=null
	for ask in [[12.,22.,1.8,5.,.62],[10.,26.,1.6,4.,.95]]:
		crag=find_site(w.CROWN,ask[0],ask[1],.12,ask[2],ask[3],ask[4])
		if crag!=null:break
	if crag!=null:_plant("raven",crag)

# A stone of a free match, on ground made level for it.
func _plant(kind,p,extra={}):
	w.level_plot(p,maxf(.75,KINDS[kind].r+.1))
	return add(kind,p,extra)

# ---------------------------------------------------------------- orders

func near(p,margin=.6):
	var best=null
	var d=INF
	if p==null:return null
	for s in stones:
		if s.state=="sunk":continue
		var gap=s.p.distance_to(p)
		if gap<KINDS[s.kind].r+margin and gap<d:
			d=gap
			best=s
	return best

func metric(p):
	return Vector2(1./maxf(.44,cos(p.y/w.R)),1.)

func radius_of(s):
	return KINDS[s.kind].r+.66

# Kneelers take an even arc on the side they came from. The second and third
# rows are for people who stand guard.
func seats(s,from:Vector2,count:int,taken=[]):
	var result=[]
	var scale0=metric(s.p)
	var base=((from-s.p)/scale0).angle()
	for row in 4:
		var radius=radius_of(s)+.86*row
		var step=clampf(.92/radius,.21,1.05)
		var places=floori(TAU/step)
		for j in places:
			if result.size()>=count:return result
			var k=(j+1)>>1
			var angle=base+step*(k if j%2 else -k)+(.5*step if row%2 else .0)
			var p=s.p+Vector2.from_angle(angle)*radius*scale0
			if !w.passable(p) or w.altitude(p)<.15 or absf(w.altitude(p)-w.altitude(s.p))>.42*radius:continue
			var ok=true
			for q in taken+result:
				if ((p-q)/scale0).length_squared()<.38:
					ok=false
					break
			for pair in w.occupied:
				if pair[0]!=s.p and pair[0].distance_squared_to(p)<pow(pair[1]+.2,2.):
					ok=false
					break
			if ok:result.append(p)
	return result

func at_stone(id,side=-1):
	var list=[]
	for uid in members:
		if members[uid]!=id:continue
		var u=g.by_id(uid)
		if u and (side<0 or u.team==side):list.append(u)
	return list

func kneeling(s,side):
	var n=0
	for uid in members:
		if members[uid]!=s.id:continue
		var u=g.by_id(uid)
		if u and u.team==side and u.kneel==s.id:n+=1
	return n

func can_kneel(u,s):
	if u.role=="echo" or u.ship or u.transport or u.hp<=.0 or u.get("mustered",false):return false
	if KINDS[s.kind].hero and !u.hero:return false
	return true

# Whoever comes, from wherever, kneels before the face.
func front(s,from):
	return PI*.5-s.angle if s.angle!=.0 else ((from-s.p)/metric(s.p)).angle()

func refuse(s):
	if s.state=="sunk" or s.state=="sinking":return "The stone has gone under."
	if s.state=="rising":return "Wait for the stone to settle."
	if s.state=="spent":return "This stone has nothing more to give."
	if s.rest>0:return "The %s is resting. Ready in %ds."%[title(s),ceili(s.rest*.025)]
	return ""

func command(s,group):
	var why=refuse(s)
	if why!="":
		if group.is_empty() or group[0].team==(g.local_team if g.mp_active else 0):g.reject(why)
		return false
	var side:int=group[0].team if (g.mp_active and !group.is_empty()) else 0
	var people=group.filter(func(u):return u.team==side and u.role!="echo" and !u.ship and !u.garrison and !u.reserved_watch and u.hp>.0 and !(g.mission and g.mission.is_guest(u)) and w.reachable(u.p,s.p))
	if people.is_empty():
		if side==(g.local_team if g.mp_active else 0):g.reject("No land route to the %s."%title(s))
		return false
	if KINDS[s.kind].hero and !people.any(func(u):return u.hero):
		if side==(g.local_team if g.mp_active else 0):g.reject("Only your Navigator can kneel at the %s."%title(s))
		return false
	var centre=Vector2.ZERO
	for u in people:
		centre+=u.p
		if members.has(u.id):drop(u)
	centre/=people.size()
	if at_stone(s.id).is_empty():s.face=front(s,centre)
	var taken=[]
	var places=s.need
	for u in at_stone(s.id):
		taken.append(u.vow_p)
		if u.vow_on and u.team==side:places-=1
	var spots=seats(s,s.p+Vector2.from_angle(s.face)*3.,people.size(),taken)
	var sent=0
	var kneel=0
	for q in spots:
		if people.is_empty():break
		var hero_first=KINDS[s.kind].hero and kneel<places
		var best=-1
		var d=INF
		for i in people.size():
			var u=people[i]
			if hero_first and !u.hero:continue
			var gap=u.p.distance_squared_to(q)
			if gap<d:
				d=gap
				best=i
		if best<0:break
		var u=people.pop_at(best)
		var knees=kneel<places and can_kneel(u,s)
		if !assign(u,s,q,knees):continue
		sent+=1
		if knees:kneel+=1
	if !sent:
		g.reject("No clear path to the %s."%title(s))
		return false
	g.clickmark=s.p
	g.marking=1.25
	g.mixbus.pick("move")
	var note="%d to kneel"%kneel
	if sent>kneel:note+=", %d on guard"%(sent-kneel)
	g.inform("%s   /   %s   /   Backspace to leave"%[title(s),note],2.8)
	return true

func assign(u,s,q,knees):
	if u.team:
		if !g.order(u,q,true):return false
	else:
		g.waypoints.cancel(u)
		g.combat.unpin(u)
		if g.fleet:g.fleet.release(u)
		if g.village and u.role=="hand":
			g.village.clear_job(u)
			u.auto_work=false
		if u.hero:
			var c_obj=g.get_casting(u.team)
			if c_obj:c_obj.clear(false)
		if !g.order(u,q,u.role=="hand" or u.hero):return false
		u.chain={"origin":u.p,"marks":[q],"index":0,"direction":1,"loop":false,"actual":q,
			"version":w.revision,"check":g.elapsed+.09,"waiting":false,"retry":.0,"stone":s.id}
		g.waypoints.owners[u.id]=true
		g.waypoints.active=g.waypoints.owners.size()
	u.anchor=q
	u.vow=s.id
	u.vow_p=q
	u.vow_on=knees
	u.roused=0
	members[u.id]=s.id
	return true

func drop(u):
	members.erase(u.id)
	u.kneel=0
	u.vow=0
	u.vow_on=false

# A blow brings a kneeler to their feet. They defend themselves for two
# seconds, then go back to the ring if nobody has told them otherwise.
func rouse(u):
	u.kneel=0
	u.roused=g.tick_count+ROUSED
	if u.anim.current_animation=="idle":return
	g.combat.idle(u,.14)

func _loyal(u):
	if u.team:return u.get("raid_role","")=="kneel"
	return u.chain.get("stone",0)==u.vow

func _settled(u):
	return g.tick_count>=u.roused and !u.moving and u.index>=u.route.size() and !u.auto_chase and u.delay<=.0 and u.cast<=.0 and u.stun<=.0 and u.air<=.0 and u.debark<=.0 and u.drown<=.0 and !u.ragdoll and !u.panic and !u.home_phase and u.p.distance_squared_to(u.vow_p)<=SEAT*SEAT

func _people():
	for uid in members.keys():
		var u=g.by_id(uid)
		if u==null:
			members.erase(uid)
			continue
		var s=by_id(u.vow)
		if !_loyal(u) or s==null or s.state in ["sinking","sunk","spent"]:
			if s!=null and s.state in ["sinking","spent"] and !u.team and u.chain.has("stone"):g.waypoints.cancel(u)
			drop(u)
			continue
		if !_settled(u):
			u.kneel=0
			continue
		# Foes in plain sight keep a new arrival on their feet. Someone
		# already praying stays down until they are struck.
		if !u.kneel and u.foe:continue
		if u.vow_on and s.rest<=0 and u.kneel==0:
			u.kneel=s.id
			g.mixbus.spot("point",u.p,.2,3.,s.id+7000)
		elif s.rest>0:u.kneel=0
	# A guard takes the place of anyone who fell on the ring.
	if g.tick_count%20:return
	for s in stones:
		if s.state!="open":continue
		for side in 2:
			var ring=0
			var spare=null
			for u in at_stone(s.id,side):
				if u.vow_on:ring+=1
				elif can_kneel(u,s) and _settled(u) and !u.foe:spare=u
			if spare and ring<s.need:
				var taken=[]
				for u in at_stone(s.id):
					if u!=spare:taken.append(u.vow_p)
				var q=seats(s,s.p+Vector2.from_angle(s.face)*3.,1,taken)
				if !q.is_empty():assign(spare,s,q[0],true)

func hold(u,dt):
	# Neighbours may brush past, never push someone off their knees.
	var off=u.p-u.vow_p
	if off.length_squared()>.0144:
		var to=u.vow_p+off.normalized()*.12
		if w.passable(to):u.p=to
	var s=by_id(u.kneel)
	if s==null:return
	var inward=(s.p-u.p)/metric(u.p)
	u.yaw=rotate_toward(u.yaw,PI*.5-inward.angle(),dt*4.4)

# ---------------------------------------------------------------- the clock

func step(dt):
	if stones.is_empty() and jobs.is_empty():return
	if !members.is_empty():_people()
	for s in stones:
		match s.state:
			"rising":
				if g.tick_count-s.at>=RISE:s.state="open"
				continue
			"sinking":
				if g.tick_count-s.at>=SINK:
					s.state="sunk"
					w.unblock(s.p)
				continue
			"sunk":
				if s.kind=="tide" and g.stage_index<0 and g.tick_count-s.at>=RETURN:_return(s)
				continue
			"spent":continue
		if s.rest>0:
			s.rest-=1
			if s.rest==0:g.inform("The %s is awake again."%title(s),2.6)
			continue
		var n=[0,0]
		if !members.is_empty():
			for uid in members:
				if members[uid]!=s.id:continue
				var u=g.by_id(uid)
				if u and u.kneel==s.id:n[u.team]+=1
		s.heads=n
		_fill(s,n)
	if !jobs.is_empty():_weather()

func _fill(s,n):
	if n[0]>0 and n[1]>0:return
	var side=0 if n[0]>0 else (1 if n[1]>0 else -1)
	if side<0:
		if s.progress<=.0:return
		s.progress=maxf(.0,s.progress-.5)
		if s.progress<=.0:s.side=-1
		return
	var gain=pace(n[side],s.need)
	if s.side!=side and s.progress>.0:
		s.progress=maxf(.0,s.progress-gain)
		if s.progress<=.0:s.side=side
		return
	if s.progress<=.0:_begin(s,side)
	s.side=side
	s.progress+=gain
	if s.progress>=s.ticks:_finish(s,side)

func _begin(s,side):
	g.mixbus.spot("tide",s.p,.34,3.,s.id+7100)
	if side and g.distance_gain(s.p)>.2:g.inform("They are kneeling at the %s."%title(s),2.6)
	elif side and g.tick_count>announced:
		announced=g.tick_count+2400
		g.inform("The rivals have begun to wake a %s."%title(s),3.)

func _finish(s,side):
	s.done[side]+=1
	s.side=-1
	s.progress=.0
	s.at=g.tick_count
	s.last=side
	finished+=1
	g.shake.hit("quake",s.p,.55)
	g.fx.ritual(s.p,4,3.4)
	# The beam and the stone tell the story. Its hoops keep half their light.
	var ring=g.fx.spells.back() if !g.fx.spells.is_empty() else null
	if ring and ring.kind==4 and ring.p==s.p:ring.m.set_shader_parameter("tint",Color("fff0a0")*.45)
	g.fx.burst(s.p,g.GOLD if !side else g.FIRE,1.7,20,1.5)
	g.mixbus.spot("capture",s.p,.62,.5,s.id+7200)
	match s.kind:
		"tide":
			var gift=s.gift
			if side and g.worship.rival.answered(s):
				s.state="sinking"
				return
			g.worship.stores.give(side,gift,s.count)
			var name0=A.ACTIONS[gift].title if A.ACTIONS.has(gift) else gift
			if !side:g.inform("The Tide Stone answers   /   %s, %d free cast%s"%[name0,s.count,"" if s.count==1 else "s"],5.)
			else:g.inform("The rivals took %s from the Tide Stone."%name0,4.)
			s.state="sinking"
		"weather":
			s.rest=KINDS.weather.rest
			_answer(s,side)
		"needle":
			s.state="spent"
			g.inform(s.line if s.line!="" else "The Needle hums. Something hidden shows on your map.",6.)
			g.clickmark=s.to
			g.marking=1.25
		"raven":
			s.rest=KINDS.raven.rest
			jobs.append({"kind":"ravens","p":s.p,"to":s.p,"side":side,"age":-120,"n":0})
			g.inform("The Raven Stone wakes. Its hunters know no friends. Get your people away!" if !side else "The rivals woke the Raven Stone. Three hunters are coming.",5.)
		"song":
			if s.teach!="" and !knows(s.teach,side):learned[side].append(s.teach)
			if g.stage_index>=0 or (learned[0].size() and learned[1].size()):s.state="spent"
			var name0=A.ACTIONS[s.teach].title if A.ACTIONS.has(s.teach) else "a forgotten song"
			if !side:
				g.inform("Your Navigator has learned %s. It will not be forgotten."%name0,6.)
				if s.teach=="slack":g.mixbus.tutor("slacksong")
			else:g.inform("The rival Navigator has learned %s."%name0,5.)

func _return(s):
	if !w.edits.is_empty() or !free_plot(s.p,1.4) or w.altitude(s.p)<.3:return
	var next=GIFTS[(s.turn+1)%GIFTS.size()]
	s.turn=(s.turn+1)%GIFTS.size()
	s.gift=next[0]
	s.count=next[1]
	s.state="rising"
	s.at=g.tick_count
	w.block(s.p,KINDS.tide.r)
	g.shake.hit("quake",s.p,.7)
	g.mixbus.spot("rise",s.p,.6,.6,s.id+7300)
	g.inform("A Tide Stone has risen again. It holds %s."%A.ACTIONS[s.gift].title,4.5)

# ---------------------------------------------------------------- the answer

func _answer(s,side):
	var text=EFFECT_TEXT.get(s.effect,"The sky turns")
	g.inform(("The Weather Stone answers   /   " if !side else "The rivals woke the Weather Stone   /   ")+text,4.5)
	jobs.append({"kind":s.effect,"p":s.get("aim",s.p),"to":s.to,"side":side,"age":0,"n":0})
	if s.effect=="storm":
		g.climate.flash=.6
		g.mixbus.spot("storm",s.p,.7,.4)
	# The next prayer brings the next kind of weather, shown on its plate.
	if g.stage_index<0:
		s.turn=(s.turn+1)%SKIES.size()
		s.effect=SKIES[s.turn]
		if s.effect=="road":s.to=w.BRIDGES[1-w.BRIDGES.find(s.to)] if s.to in w.BRIDGES else w.BRIDGES[0]

func _weather():
	for i in range(jobs.size()-1,-1,-1):
		var j=jobs[i]
		j.age+=1
		match j.kind:
			"storm":
				if j.age>=20 and (j.age-20)%16==0:_bolt(j)
				if j.age>=STORM:jobs.remove_at(i)
			"road","drown":
				if !w.edits.is_empty():continue
				var up=j.kind=="road"
				var axis=w.reshape(j.to,up,j.p)
				g.aftermath.mark(j.to,"wash",2.32,j.to-j.p,.8)
				g.shake.hit("bridge" if up else "undertow",j.to)
				if axis!=null:g.climate.spray(j.to,axis)
				else:g.fx.ritual(j.to,0 if up else 1,5.)
				g.mixbus.spot("rise" if up else "rift",j.to,.8,.3)
				jobs.remove_at(i)
			"embers":
				if j.age<0:continue
				g.climate.firestorm(j.to,j.side)
				g.mixbus.spot("meteor",j.to,.8,.3)
				jobs.remove_at(i)
			"ravens":
				if j.age<0:continue
				if j.age%34==0 and j.n<3:
					g.omens.loose(j.p,j.n)
					j.n+=1
					g.shake.hit("quake",j.p,.3)
				if j.n>=3:jobs.remove_at(i)
			"harvest":
				if j.age%8==0:
					# Sixteen rings of growth pass out over the island.
					var r=j.age*.25
					for u in g.units:
						if u.team==j.side and !u.ship and u.p.distance_to(j.p)<r and u.p.distance_to(j.p)>=r-2.:
							u.hp=minf(u.max,u.hp+40.)
							if u.hp<u.max or g.distance_gain(u.p)>.3:g.fx.casting.grace(g.fx,u,Color("8dff9a"),1)
					if g.village:
						for lot in g.village.groves:
							var d=lot.p.distance_to(j.p)
							if d<r and d>=r-2. and lot.stock>0:lot.stock=16
				if j.age>=128:jobs.remove_at(i)
			_:jobs.remove_at(i)

# One bolt every .4 s finds an enemy near the stone, then near the front.
func _bolt(j):
	var best=null
	var score=INF
	for u in g.units:
		if u.team==j.side or u.ship or u.garrison or u.hp<=.0 or u.role=="echo":continue
		var d=u.p.distance_to(j.p)
		if d>34.:continue
		d+=float(posmod(u.id*31+j.n*17,13))*1.7
		if d<score:
			score=d
			best=u
	var at=j.p+Vector2.from_angle(j.n*2.4+.6)*(3.2+.5*j.n)
	if best:at=g.bodies.target_point(best)
	j.n+=1
	if !g.climate.strike(at):g.fx.thunder(at)
	g.climate.flash=.74
	g.shake.hit("skyfire",at,.6)
	g.mixbus.spot("zap",at,.6,.2)
	g.aftermath.mark(at,"lightning",1.3,Vector2.ZERO)
	for u in g.units.duplicate():
		if u.team==j.side or u.ship or u.hp<=.0:continue
		var spot=g.bodies.target_point(u)
		if spot.distance_to(at)>1.5:continue
		u.stun=maxf(u.stun,.9)
		g.bodies.burst(u,at,2.9,.9,.5,"skyfire")
		g.hurt(u,34.,false,(spot-at).normalized(),"shock")

# ---------------------------------------------------------------- saving

func pack():
	if stones.is_empty() and learned==[[],[]]:return {}
	return {"rev":1,"serial":serial,"stones":stones.duplicate(true),"jobs":jobs.duplicate(true),"learned":learned.duplicate(true)}

static func valid(d,ids,tick):
	if !(d is Dictionary):return false
	if d.is_empty():return true
	const F=preload("res://save_omens.gd")
	if d.get("rev")!=1 or !F.integer(d.get("serial"),1,100000) or !(d.get("stones") is Array) or d.stones.size()>LIMIT:return false
	if !(d.get("jobs") is Array) or d.jobs.size()>24 or !(d.get("learned") is Array) or d.learned.size()!=2:return false
	var seen={}
	for s in d.stones:
		if !(s is Dictionary) or !KINDS.has(s.get("kind")) or !F.integer(s.get("id"),1,d.serial-1) or seen.has(s.id):return false
		seen[s.id]=s
		if !F.point(s.get("p")) or !F.point(s.get("to")) or !F.real_number(s.get("angle")) or !F.real_number(s.get("face")):return false
		if s.has("aim") and !F.point(s.aim):return false
		if !F.integer(s.get("need"),1,24) or !F.integer(s.get("ticks"),1,40000) or !F.integer(s.get("side"),-1,1):return false
		if !F.real_number(s.get("progress")) or s.progress<.0 or s.progress>s.ticks:return false
		if s.get("state") not in ["open","rising","sinking","sunk","spent"]:return false
		if !F.integer(s.get("at"),0,tick) or !F.integer(s.get("rest"),0,40000) or !F.integer(s.get("count"),0,4) or !F.integer(s.get("turn"),0,64):return false
		for key in ["gift","effect","teach","line"]:
			if typeof(s.get(key))!=TYPE_STRING:return false
		if s.gift!="" and !A.ACTIONS.has(s.gift):return false
		if !(s.get("done") is Array) or s.done.size()!=2 or !F.integer(s.done[0],0,9999) or !F.integer(s.done[1],0,9999):return false
	for j in d.jobs:
		if !(j is Dictionary) or !EFFECT_TEXT.has(j.get("kind")) or !F.point(j.get("p")) or !F.point(j.get("to")):return false
		if !F.integer(j.get("side"),0,1) or !F.integer(j.get("age"),-200,40000) or !F.integer(j.get("n"),0,64):return false
	for side in d.learned:
		if !(side is Array) or side.size()>24:return false
		for id in side:
			if typeof(id)!=TYPE_STRING or !A.ACTIONS.has(id):return false
	for id in ids:
		var u=ids[id]
		var vow=u.get("vow",0)
		if !F.integer(vow,0,100000) or !F.integer(u.get("kneel",0),0,100000) or (u.get("kneel",0) and u.kneel!=vow):return false
		if vow and (!seen.has(vow) or !F.point(u.get("vow_p")) or typeof(u.get("vow_on"))!=TYPE_BOOL):return false
	return true

func restore(d):
	stones=[]
	jobs=[]
	learned=[[],[]]
	members={}
	if !d.is_empty():
		serial=d.serial
		stones=d.stones.duplicate(true)
		jobs=d.jobs.duplicate(true)
		learned=d.learned.duplicate(true)
	for u in g.units:
		if u.vow and by_id(u.vow)!=null:members[u.id]=u.vow
		else:
			u.vow=0
			u.kneel=0
