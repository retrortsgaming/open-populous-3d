extends RefCounted

# The other side of the Twin Gates. Red plays the same short match as the
# player: the same purse and the same prices, beds under every roof, one
# recruit at a time out of the hearth door, a Navigator with the player's
# ranges. It holds the sun gates, wins lost ones back, guards its home and
# marches on the blue hearth in growing waves.
# Decisions are staggered like those of opponent.gd: one pass over the people
# every .4 s, then one thing at a time. Everything that lasts is in s or on the
# people themselves (raid, raid_role, destination) and is saved. Test mode
# changes nothing here: Unlock all is a present for the player alone.
const A=preload("res://catalogue.gd")
const Crew=preload("res://twin_crew.gd")
const HZ=40
const BED=4
const ROOFS=7
const HOME=16.          # blue people this near raise the alarm
const HUSH=600.         # a raid set further off than this: a trial wants peace
# When the next house is wanted. The first two stand from the start.
const PLAN=[.0,.0,9.,62.,135.,225.,330.]
const YARD=45           # half metres across the yard where houses may stand
const CALL=30.          # a march gathers this long before it sets out
const REST=24.          # after a gate is won back, the next thought is the hearth
# Between two recruits. As long as many beds are empty the next volunteer comes
# at once, so losses are made good. A full village takes its time.
const PAUSE=[.2,14.]
const CALM=85.          # nobody is attacked by plan before this
const FIRE=300.         # Firestorm only from here, or when both gates are going
# Archers and healers. In the short match the player's village page offers
# them only while Unlock all is on, so red trains them only then.
const MIXED=false
var g
var w
var crew
var s
var hero
var troops=[]
var observed=[]
var nearby=[]
var roles={}
var debug=false
var plots=[]
var looked=[0,0]

func _init(game):
	g=game
	w=g.world
	s=fresh()
	crew=Crew.new(g,self)
	debug="--test-run" in OS.get_cmdline_user_args() and "ai_trace" in OS.get_cmdline_user_args()
	for u in g.units:
		if u.team==1 and u.hero:s.hero=u.id

static func fresh():
	return {"light":96.,"cool":{},"hero":0,"returning":.0,"train":{},"regen":.0,"houses":[],"built":0,"homes":2,"folk":8,"trained":0,
		"next_think":.6,"next_build":3.,"next_train":4.,"next_orders":1.2,"next_magic":20.,"cast_after":.0,"casts":{},"motor":0,"plans":0,"survey":0,"survey_at":0,
		"seen":[0,0],"seen_at":[.0,.0],"alert":.0,"march":{},"strike":{},"next_strike":CALM,"life":{},"bridges":0,"fallen":false,"marches":0,"strikes":0,"waited":.0}

func trace(event):
	if debug:print("EMBER ",snappedf(g.elapsed,.1)," ",event)

# --- saving -----------------------------------------------------------------

func snapshot():
	var houses=s.houses
	s.houses=[]
	var out=s.duplicate(true)
	s.houses=houses
	for l in houses:
		var row={"p":l.p,"time":l.time}
		if l.has("crew"):row.crew=l.crew.duplicate(true)
		out.houses.append(row)
	return out

static func valid(d,data)->bool:
	const F=preload("res://save_omens.gd")
	if !(d is Dictionary):return false
	if d.is_empty():return true
	var like=fresh()
	if data.long or d.size()!=like.size():return false
	for key in like:
		if !d.has(key):return false
		var v=d[key]
		if like[key] is float:
			if !F.real_number(v):return false
		elif typeof(v)!=typeof(like[key]):return false
		elif v is int and (v<0 or v>1000000000):return false
	if d.light<.0 or d.light>150.01:return false
	for key in ["cool","casts"]:
		for id in d[key]:
			if !A.ACTIONS.has(id) or !F.real_number(d[key][id]):return false
	if !d.train.is_empty() and (d.train.get("role") not in ["guardian","slinger","mender","mage"] or !F.real_number(d.train.get("left"))):return false
	if d.seen.size()!=2 or d.seen_at.size()!=2 or d.houses.size()>ROOFS:return false
	for i in 2:
		if !F.integer(d.seen[i],0,1024) or !F.real_number(d.seen_at[i]):return false
	if !d.march.is_empty() and (!F.point(d.march.get("p")) or !F.integer(d.march.get("lane"),0,1) or !F.real_number(d.march.get("until"))):return false
	if !d.strike.is_empty() and (!F.point(d.strike.get("p")) or !F.integer(d.strike.get("gate"),0,1) or !F.real_number(d.strike.get("until")) or !(d.strike.get("go") is bool)):return false
	for id in d.life:
		var row=d.life[id]
		if !(id is int) or !(row is Dictionary) or row.get("kind") not in ["fire","pray","walk"] or !F.point(row.get("spot")) or !F.point(row.get("face")):return false
		if !F.real_number(row.get("until")) or !(row.get("there") is bool):return false
	var ids=data.outposts.get("ids",{})
	for row in d.houses:
		if !(row is Dictionary) or !F.point(row.get("p")) or !F.real_number(row.get("time")) or row.time<.0 or !Crew.valid_crew(row):return false
		if row.has("crew") and (!(ids is Dictionary) or ids.get("ground:house:"+str(row.p.x)+":"+str(row.p.y))!=row.crew.site):return false
	return true

# A match saved before this opponent existed has no record. It takes over the
# people it finds; its Navigator arrives a quarter of a minute later.
func restore(data):
	var houses=s.houses
	s=fresh()
	s.next_think=g.elapsed+.2
	s.merge(data.duplicate(true),true)
	s.houses=houses
	hero=g.by_id(s.hero)
	if g.homelife:
		for id in s.life:
			if s.life[id].kind!="walk":g.homelife.resting[id]=s.life[id]

# --- what red owns ----------------------------------------------------------

func home_stands()->bool:
	return g.outposts.post(g.RED,1)!=null

func roofs()->int:
	var n=0
	for r in g.outposts.records:
		if r.alive and r.side==1 and r.kind=="house":n+=1
	return n

func building()->bool:
	return s.houses.any(func(l):return l.time>.0)

func unfinished(p)->bool:
	return s.houses.any(func(l):return l.time>.0 and l.p==p)

func beds()->int:
	return BED+BED*s.homes

func income()->float:
	var owned=0
	for gate in g.gates:owned+=int(gate.own==-1)
	return .44+.045*s.folk+.105*s.homes+.3*owned

# From outposts.gd: a red house came down. True while it was only a frame.
func house_lost(node,silent)->bool:
	for l in s.houses.duplicate():
		if l.node!=node:continue
		var frame=l.time>.0
		crew.demolish(l,silent)
		s.houses.erase(l)
		return frame
	return false

func price(id)->bool:
	return g.elapsed>=s.cool.get(id,.0) and s.light>=g.light_cost(id,1)

func pay(id):
	s.light-=g.light_cost(id,1)
	s.cool[id]=g.elapsed+A.ACTIONS[id].cool

# --- one tick ---------------------------------------------------------------

func step(dt):
	if g.next_wave>g.elapsed+HUSH:return
	s.light=minf(150.,s.light+dt*income())
	crew.step(dt)
	_rest(dt)
	if home_stands():_births(dt)
	elif !s.fallen:
		s.fallen=true
		s.train={}
		g.inform("The enemy hearth has fallen. No more people will come from it.",5.)
	if g.elapsed<s.next_think:return
	s.next_think=g.elapsed+.4
	refresh()
	if g.elapsed>=s.next_orders:orders()
	elif g.elapsed>=s.next_magic:magic()
	elif g.elapsed>=s.next_build:build()
	elif g.elapsed>=s.next_train:train()

func _births(dt):
	if s.returning>.0:
		s.returning=maxf(.0,s.returning-dt)
		if s.returning<=.0:
			var u=g.spawn(g.RED+Vector2(-1.43,2.38),1,true)
			if u:
				s.hero=u.id
				g.fx.burst(u.p,g.FIRE,1.32)
				if g.worship:g.worship.returned(u)
			else:s.returning=2.
	elif !g.by_id(s.hero):s.returning=A.RIVAL_RETURN
	if !s.train.is_empty():
		s.train.left-=dt
		if s.train.left<=.0:
			if _enter(s.train.role):s.train={}
			else:s.train.left=.5
	# A free guardian now and then, on the player's own clock at first.
	s.regen+=dt
	if s.regen>maxf(17.,36.-2.*s.homes)*lerpf(1.,2.4,_crowded()):
		s.regen=.0
		if s.folk+int(!s.train.is_empty())+int(s.returning>.0)<beds():_enter("guardian")

# 0 while red is short of people, 1 when hardly a bed is left.
func _crowded()->float:
	return smoothstep(.5,.92,s.folk/float(maxi(1,beds())))

# Everybody walks out of the hearth door.
func _enter(role)->bool:
	var u=g.rally.red(role,g.RED+Vector2(-1.3,1.8))
	if u==null:return false
	s.folk+=1
	s.trained+=1
	g.mixbus.spot("hut",u.p,.2,.6,u.id)
	return true

func ready(u)->bool:
	return u.hp>.0 and !u.ship and !u.garrison and !u.panic and !u.home_phase and u.air<=.0 and u.stun<=.0 and !u.ragdoll and u.drown<=.0 and !u.get("egress")

func refresh():
	troops=[]
	observed=[]
	nearby=[]
	roles={}
	hero=g.by_id(s.hero)
	s.folk=0
	s.homes=roofs()
	for l in s.houses:s.homes-=int(l.time>.0)
	var red=[0,0]
	var blue=[0,0]
	for u in g.units:
		if u.hp<=.0 or u.role=="echo":continue
		if u.get("home_team",u.team)==1:s.folk+=1
		if u.team==1:
			roles[u.role]=roles.get(u.role,0)+1
			if u.hero or !ready(u):continue
			troops.append(u)
			for i in 2:red[i]+=int(u.p.distance_squared_to(g.gates[i].p)<132.)
		elif !u.garrison and !u.untouchable and !u.veil and !u.home_phase and u.drown<=.0:
			observed.append(u)
			for i in 2:blue[i]+=int(u.p.distance_squared_to(g.gates[i].p)<42.)*(2 if u.hero else 1)
			if u.p.distance_squared_to(g.RED)<HOME*HOME:nearby.append(u)
	# Red knows how many stand at a gate only while somebody can see them.
	for i in 2:
		if red[i] or g.gates[i].own==-1:
			s.seen[i]=blue[i]
			s.seen_at[i]=g.elapsed
		elif g.elapsed-s.seen_at[i]>18.:
			s.seen[i]=maxi(2 if g.gates[i].own==1 else 0,s.seen[i]-1)
			s.seen_at[i]=g.elapsed-9.
	if !nearby.is_empty():
		if g.elapsed>=s.alert:s.next_orders=g.elapsed
		s.alert=g.elapsed+7.

# --- houses and people ------------------------------------------------------

func build():
	s.next_build=g.elapsed+2.2
	if building() or !home_stands() or roofs()>=ROOFS or !w.edits.is_empty() or g.elapsed<PLAN[roofs()] or !price("lodge"):return
	if s.survey_at!=w.revision+1:
		s.survey_at=w.revision+1
		s.survey=0
	# Level ground is rare up here. The whole yard is looked over once, a
	# strip at a time, and remembered until the land changes. How far the look
	# has come is saved, the list itself is found again after a load.
	if s.survey<YARD*YARD:
		s.survey+=75
		s.next_build=g.elapsed+.3
		_look()
		return
	_look()
	plots.sort_custom(func(a,b):return a.distance_squared_to(g.RED)<b.distance_squared_to(g.RED) or (a.distance_squared_to(g.RED)==b.distance_squared_to(g.RED) and a<b))
	for p in plots:
		if !crew.fits(p) or !crew.raise(p,A.ACTIONS.lodge.duration):continue
		pay("lodge")
		s.plans+=1
		s.next_build=g.elapsed+6.
		trace("House %d at %s"%[roofs(),str(p)])
		return
	s.next_build=g.elapsed+7.

func _look():
	if looked[0]!=s.survey_at or looked[1]>s.survey:
		looked=[s.survey_at,0]
		plots=[]
	for k in range(looked[1],mini(s.survey,YARD*YARD)):
		var p=g.RED+Vector2(k%YARD-YARD/2,k/YARD-YARD/2)*.5
		if p.distance_squared_to(g.RED)<=121. and w.altitude(p)>=.52 and w.build_ground(p,"lodge"):plots.append(p)
	looked[1]=s.survey

func train():
	s.next_train=g.elapsed+.7
	if !s.train.is_empty() or !home_stands() or s.folk+int(s.returning>.0)>=beds():return
	var id="guardian"
	var bows=roles.get("slinger",0)
	if MIXED or g.free_play:
		if g.elapsed>150. and roles.get("mender",0)<1+floori(s.folk/14.):id="mender"
		elif g.elapsed>95. and bows*3<roles.get("guardian",0):id="slinger"
	if g.elapsed>210. and g.mage.wanted(1,troops.size()):id="mage"
	# A house that is due comes first, and some Light stays for the Navigator.
	var keep=0
	if roofs()<ROOFS and g.elapsed>=PLAN[roofs()] and !building():keep=A.ACTIONS.lodge.light
	elif g.elapsed>150. and s.folk>9:keep=22
	if !price(id) or s.light<g.light_cost(id,1)+keep:return
	pay(id)
	s.train={"role":id,"left":float(A.ACTIONS[id].duration)}
	s.next_train=g.elapsed+s.train.left+lerpf(PAUSE[0],PAUSE[1],_crowded()*smoothstep(150.,480.,g.elapsed))

# --- orders -----------------------------------------------------------------

func _free(u):
	if s.life.has(u.id):
		s.life.erase(u.id)
		if g.homelife and g.homelife.resting.has(u.id):g.homelife._end(u.id,u)

# A post is walked, not slept on: every quarter of a minute whoever has nobody
# to fight goes on a few steps round the place, never out of its circle.
func _pace(u,p):
	if u.cast>.0 or u.delay>.0 or u.pin or u.moving:return
	# Not while somebody is coming.
	for i in 2:
		if g.gates[i].p==p and s.seen[i]>0 and g.elapsed-s.seen_at[i]<1.:return
	if !u.has("roam_again"):
		u.roam_again=g.elapsed+3.+1.9*float(u.id%6)
		return
	if g.elapsed<u.roam_again:return
	u.roam_again=g.elapsed+10.+1.3*float(u.id%6)
	var turn=int(g.elapsed/9.)+u.id
	var a=p.angle_to_point(u.p)+(.75+.16*(turn%4))*(1. if int(turn/5)%2 else -1.)
	for k in 3:
		var q=p+Vector2.from_angle(a+k*(1.3 if k%2 else -1.3))*(1.7+.45*((turn+k)%4))
		if !w.passable(q) or w.altitude(q)<.13 or !g.order(u,q):continue
		u.anchor=u.goal
		return

func post(u,p,job,urgent=false)->bool:
	if u.get("raid_role","")==job and u.get("destination",Vector2.INF).distance_squared_to(p)<1.:
		if u.index<u.route.size() or u.auto_chase or u.foe:return true
		if u.p.distance_squared_to(p)<14.:
			if job.begins_with("gate") or job=="home":_pace(u,p)
			return true
	if u.delay>.0 or u.cast>.3 or (u.foe and !urgent):return false
	var a=p.angle_to_point(g.RED)+.52*((u.id%9)-4)
	var q=w.nearest(p+Vector2.from_angle(a)*(1.9+.55*(u.id%3)+(.9 if u.role=="mender" else .0)),3)
	_free(u)
	g.combat.unpin(u)
	if (q==null or !g.order(u,q)) and !g.order(u,p):return false
	u.raid=false
	u.raid_role=job
	u.destination=p
	u.anchor=u.goal
	return true

func assign(pool,p,n,job,urgent=false)->int:
	if n<=0:return 0
	var cost={}
	for u in pool:cost[u.id]=u.p.distance_to(p)-(9. if u.get("raid_role","")==job else .0)+(5. if u.hp<u.max*.35 else .0)
	pool.sort_custom(func(a,b):return cost[a.id]<cost[b.id] or (cost[a.id]==cost[b.id] and a.id<b.id))
	var done=0
	for u in pool.duplicate():
		if done>=n:break
		if !post(u,p,job,urgent):continue
		pool.erase(u)
		done+=1
	return done

# A point on the way from the red hearth to p, so many metres before the end.
func before(p,metres)->Vector2:
	var at=p
	var way=w.path(g.RED,p)
	for i in range(way.size()-1,-1,-1):
		var d=at.distance_to(way[i])
		if d>=metres:
			at=at.move_toward(way[i],metres)
			break
		metres-=d
		at=way[i]
	var q=w.nearest(at,4)
	return q if q!=null else p

func alarmed()->bool:
	return g.elapsed<s.alert

func guards()->int:
	return 1 if g.elapsed<60. or s.folk<12 else (2 if s.folk<22 else 3)

func orders():
	s.next_orders=g.elapsed+(1.6 if alarmed() else 3.)
	if g.worship and g.wave>0:g.worship.rival.raiders()
	var pool=[]
	var out=[]
	var crisis=g.gates[0].own==1 and g.gates[1].own==1
	for u in troops:
		var job=u.get("raid_role","")
		if job=="kneel":continue
		if u.raid:
			# The gates count for more than a hearth that is still far away.
			if crisis and u.p.distance_squared_to(g.BASE)>26.*26.:u.raid=false
			else:
				_advance(u)
				out.append(u)
				continue
		if job=="counter" and !alarmed():
			g.combat.unpin(u)
			u.raid_role=""
		pool.append(u)
	if alarmed():_defend(pool)
	if !crisis:_garrison(pool)
	_strike(pool,crisis)
	if !crisis and !alarmed():_march(pool)
	elif !s.march.is_empty():
		s.march={}
		g.next_wave=maxf(g.next_wave,g.elapsed+40.)
	for u in pool:_live(u)
	_lead(out,crisis)

func _defend(pool):
	var close=pool.filter(func(u):return u.p.distance_squared_to(g.RED)<30.*30.)
	close.sort_custom(func(a,b):return a.id<b.id)
	for u in close.slice(0,nearby.size()*2+3):
		if u.role=="mender" or u.delay>.0 or u.cast>.0:continue
		var best=null
		var d=INF
		for foe in nearby:
			var far=foe.p.distance_squared_to(u.p)
			if far<d and w.reachable(u.p,foe.p):
				d=far
				best=foe
		if best==null:continue
		_free(u)
		if g.combat.lock(u,"unit",best.id):
			u.raid_role="counter"
			u.raid=false
			pool.erase(u)

# Gates that burn red, or nobody's, get a watch. More people where blue shows.
func _garrison(pool):
	for i in 2:
		var gate=g.gates[i]
		if gate.own==1 or gate.v>.05 or !w.reachable(g.RED,gate.p):continue
		var want=(3 if g.elapsed<150. else 2)+(0 if s.seen[i]==0 else int(g.elapsed>170.)+int(g.elapsed>330.))
		if s.seen[i]>0 and g.elapsed>45.:want=maxi(want,s.seen[i]+2)
		# Nobody is fed one by one to a crowd while the other gate still burns red.
		if s.seen[i]>3 and g.gates[1-i].own==-1:
			var there=troops.filter(func(u):return u.p.distance_squared_to(gate.p)<100.).size()
			if there+pool.size()-guards()<s.seen[i]:continue
		# The last gate. Once both are blue only a minute is left, so everybody
		# comes here before that, not after.
		if s.seen[i]>0 and g.gates[1-i].own==1:
			assign(pool,gate.p,maxi(want,pool.size()-1),"gate%d"%i,gate.fight)
			continue
		assign(pool,gate.p,mini(want,maxi(mini(2,pool.size()),pool.size()-guards())),"gate%d"%i,gate.fight)

# One gate at a time is won back. The party gathers out of bowshot first.
func _strike(pool,crisis):
	if s.strike.is_empty():
		if (g.elapsed<s.next_strike or !s.march.is_empty()) and !crisis:return
		var best=-1
		var cost=INF
		for i in 2:
			var gate=g.gates[i]
			if (gate.own!=1 and gate.v<=.05) or !w.reachable(g.RED,gate.p):continue
			var c=s.seen[i]+.04*gate.p.distance_to(g.RED)
			if c<cost:
				cost=c
				best=i
		if best<0:return
		var need=clampi(s.seen[best]+1,3,12)
		if pool.size()-(0 if crisis else guards())<(2 if crisis else need):return
		s.strike={"gate":best,"p":before(g.gates[best].p,12.5),"go":false,"until":g.elapsed+(4. if crisis else 40.)}
		s.strikes+=1
		trace("Strike at %s, %d seen, %d free"%[g.gates[best].name,s.seen[best],pool.size()])
	var plan=s.strike
	var gate=g.gates[plan.gate]
	if gate.own==-1:
		s.strike={}
		s.next_strike=g.elapsed+REST
		return
	if !plan.go:
		var here=0
		var mine=0
		for u in troops:
			if u.get("raid_role","")!="strike":continue
			mine+=1
			here+=int(u.p.distance_squared_to(plan.p)<30.)
		if (mine>1 and here*4>=mine*3) or g.elapsed>=plan.until or (crisis and g.hold>14.):plan.go=true
	var want=pool.size() if crisis else mini(pool.size()-guards(),clampi(s.seen[plan.gate]+3,3,13))
	var sent=assign(pool,gate.p if plan.go else plan.p,want,"strike",plan.go)
	if sent<2 and !crisis:
		s.strike={}
		s.next_strike=g.elapsed+16.

# How many go in the next wave. Never many in the first minutes: whoever is
# still learning the game must have time to see what is coming.
func party(spare)->int:
	return clampi(mini(maxi(3+2*g.wave,roundi(spare*.6)),3+floori(maxf(.0,g.elapsed-170.)/38.)),3,17)

func _march(pool):
	var held=g.gates[0].own==-1 and g.gates[1].own==-1
	if s.march.is_empty():
		if g.elapsed<g.next_wave-CALL:return
		var spare=pool.size()-guards()
		# Three people against a village are only lost people. Red waits for more
		# as long as beds are free, but not for ever.
		if s.waited<=.0:s.waited=g.elapsed
		var few=spare<mini(party(spare),6) and g.elapsed<s.waited+75. and _crowded()<.9
		if spare<3 or few or !s.strike.is_empty():
			g.next_wave=maxf(g.next_wave,g.elapsed+CALL)
			return
		s.waited=.0
		var lane=g.wave%2
		for i in 2:
			if w.altitude(g.BRIDGES[i])>=.12 and w.altitude(g.BRIDGES[1-i])<.12:lane=i
		var gate=g.gates[lane]
		var p=before(gate.p,14.) if gate.own==1 else w.nearest(gate.p.move_toward(g.BRIDGES[lane],4.6),5)
		s.march={"p":p if p!=null else gate.p,"lane":lane,"until":maxf(g.next_wave,g.elapsed+12.)}
		trace("Wave %d gathers, %d of %d"%[g.wave+1,mini(spare,party(spare)),pool.size()])
	var plan=s.march
	var free=pool.size()-guards()
	assign(pool,plan.p,mini(party(free),free),"gather")
	# The clock on the screen tells when they really set out: as soon as two in
	# three have come together.
	var way=[]
	for u in troops:
		if u.get("raid_role","")=="gather":way.append(u.p.distance_to(plan.p))
	way.sort()
	var far=way[ceili(way.size()*.67)-1] if !way.is_empty() else .0
	if far>7. and g.elapsed<plan.until+14.:g.next_wave=maxf(g.next_wave,g.elapsed+(far-5.)*.9)
	if g.elapsed<g.next_wave:return
	var band=troops.filter(func(u):return u.get("raid_role","")=="gather")
	var here=band.filter(func(u):return u.p.distance_squared_to(plan.p)<49.).size()
	var open=w.reachable(plan.p,g.BASE+Vector2(1.9,.0))
	if band.size()<2 or g.elapsed>plan.until+48.:
		s.march={}
		g.next_wave=g.elapsed+CALL+10.
		return
	if !open or (here*3<band.size()*2 and g.elapsed<plan.until+14.):return
	g.wave+=1
	s.marches+=1
	s.march={}
	g.next_wave=g.elapsed+maxf(54.,80.-5.*g.wave)-(8. if held else .0)
	for u in band:
		u.raid=true
		u.raid_role="march"
		_advance(u)
	g.inform("Raid "+str(g.wave)+" approaching",3.6)
	g.mixbus.fx("warn",.51)
	trace("Wave %d of %d marches"%[g.wave,band.size()])

func _advance(u):
	if u.panic or u.foe or u.auto_chase or u.p.distance_squared_to(g.BASE)<9.9:return
	if u.index<u.route.size() and u.goal.distance_squared_to(g.BASE)<16.:return
	_free(u)
	var q=g.BASE+Vector2.from_angle(u.id*2.4)*2.1
	if !g.order(u,q) and !g.order(u,g.BASE) and u.p.distance_squared_to(g.BASE)>400.:
		u.raid=false
		u.raid_role=""

# --- the Navigator ----------------------------------------------------------

func _lead(out,crisis):
	if hero==null or !ready(hero) or hero.cast>.1 or hero.delay>.0:return
	var p=g.RED+g.RED.direction_to(g.BASE)*2.9
	var job="home"
	if hero.hp<hero.max*.4:job="rest"
	elif alarmed() and !nearby.is_empty():
		job="guard"
		p=g.RED.move_toward(nearby[0].p,maxf(2.,g.RED.distance_to(nearby[0].p)-5.))
	elif !s.march.is_empty() and !w.reachable(g.RED,g.BASE+Vector2(1.9,.0)):
		job="bridge"
		p=g.gates[s.march.lane].p if g.gates[s.march.lane].own!=1 else s.march.p
		if _road(s.march.lane):return
	elif !s.strike.is_empty():
		job="strike"
		p=before(g.gates[s.strike.gate].p,5.5) if s.strike.go else s.strike.p
	elif out.size()>=3 and g.wave>=2:
		job="march"
		p=before(g.BASE,10.5)
	elif g.elapsed>70.:
		var i=0 if s.seen[0]>s.seen[1] or (s.seen[0]==s.seen[1] and g.wave%2==0) else 1
		if g.gates[i].own!=1 and w.reachable(g.RED,g.gates[i].p):
			job="gate"
			p=g.gates[i].p
	if hero.foe and job not in ["rest","bridge"]:return
	if job!="march" or w.reachable(hero.p,p):post(hero,p,job,job in ["rest","bridge"])

# Upwell from the bank, for the player's price and from the player's distance.
func _road(lane)->bool:
	if g.elapsed<s.cast_after or !w.edits.is_empty() or !price("upwell"):return false
	for k in [lane,1-lane]:
		var p=g.BRIDGES[k]
		if hero.p.distance_to(p)>g.casting.reach(hero.p,"upwell") or w.altitude(p)>=.12 or g.keepout.why("upwell",p,1)!="":continue
		pay("upwell")
		var axis=w.reshape(p,true,hero.p)
		chant("upwell",p)
		if axis!=null:g.climate.spray(p,axis)
		g.fx.burst(p,g.GOLD,1.3)
		g.shake.hit("bridge",p)
		g.mixbus.spot("rise",p,.67,.39)
		s.bridges+=1
		g.inform("The enemy Navigator is making a land bridge.",3.)
		return true
	return false

func chant(id,p):
	hero.cast=.84
	hero.anim.play("cast",.12,2.)
	g.aim_ritual(hero,p,id)
	hero.reveal=1.6
	s.casts[id]=s.casts.get(id,0)+1
	s.motor+=1
	s.cast_after=g.elapsed+(8.6 if g.elapsed>240. else 11.)+float(s.motor%3)*1.4
	trace("Cast "+id)
	if g.mixbus.has_method("rival_cast"):g.mixbus.rival_cast(id,hero.p)

func cast(id,p)->bool:
	if !price(id) or p.distance_to(hero.p)>g.casting.reach(hero.p,id) or g.rites.valid(id,p,1)!="":return false
	pay(id)
	chant(id,p)
	if id=="bloom":g.bloom(p,1)
	elif id=="firestorm":g.climate.firestorm(p,1)
	else:g.rites.cast(id,p,hero.p,1)
	return true

func magic():
	s.next_magic=g.elapsed+1.7
	if hero==null or !ready(hero) or g.elapsed<s.cast_after or hero.delay>.0 or hero.cast>.3 or s.light<14.:return
	var hurt=null
	var low=44.
	var near=0
	for u in troops+[hero]:
		if hero.p.distance_squared_to(u.p)>37.:continue
		near+=1
		if u.max-u.hp>low or (u.hero and u.max-u.hp>70.):
			low=u.max-u.hp
			hurt=u
	if hurt and cast("bloom",hurt.p):return
	if g.elapsed<CALM and !alarmed():return
	for zone in g.rites.zones:
		if zone.id=="miasma" and !zone.side and hero.p.distance_squared_to(zone.p)<196. and troops.filter(func(u):return u.p.distance_squared_to(zone.p)<zone.r*zone.r).size()>=2:
			if cast("purify",zone.p):return
	var known=[]
	for b in observed:
		var d=hero.p.distance_squared_to(b.p)
		if d<289. or (d<400. and troops.any(func(u):return u.p.distance_squared_to(b.p)<82.)):known.append(b)
	if known.is_empty():return
	var best=null
	var many=0
	var point=Vector2.ZERO
	for b in known:
		var n=0
		var mid=Vector2.ZERO
		for other in known:
			if other.p.distance_squared_to(b.p)<12.:
				n+=1
				mid+=other.p
		if n>many:
			many=n
			best=b
			point=mid/n
	var turn=s.motor%4
	# The strong words wait, unless both gates are about to be lost.
	var urgent=g.gates[0].own==1 and g.gates[1].own==1
	if many>=(3 if urgent else 4) and (urgent or (g.elapsed>FIRE and turn!=1)) and !best.ward and cast("firestorm",point):return
	if many>=3 and turn==1 and !best.clean and cast("miasma",point):return
	if many>=2 and (urgent or g.elapsed>150.) and turn!=2 and cast("tempest",point-hero.p.direction_to(point)*1.76):return
	if near>3 and !hero.rally and turn==2 and cast("rally",hero.p):return
	if near>2 and !hero.ward and turn==3 and cast("ward",hero.p):return
	if many>=2 and !best.ward:cast("gale",point)

# --- the people at home -----------------------------------------------------

# Nobody just stands there. Who is not called for walks the rounds, warms the
# hands at a brazier or kneels before the hearth, always for a short while.
func _live(u):
	if u.get("raid_role","")!="home" or !s.life.has(u.id):
		if u.delay>.0 or u.cast>.0 or u.foe or u.auto_chase:return
		_free(u)
		g.combat.unpin(u)
		u.raid=false
		u.raid_role="home"
		u.destination=g.RED
		_next(u)

func _next(u):
	_free(u)
	var turn=posmod(u.id*7+floori(g.elapsed/11.),5)
	var kind=["walk","fire","walk","pray","fire"][turn]
	var spot=_place(u,kind)
	if spot==null:
		kind="walk"
		spot=_place(u,kind)
	if spot==null or !g.order(u,spot):return
	u.anchor=u.goal
	var face=g.RED
	if kind=="fire":face=g.RED+Vector2(-.99 if spot.x<g.RED.x else 1.03,.92)
	elif kind=="walk":face=spot+g.RED.direction_to(spot)*3.
	s.life[u.id]={"kind":kind,"spot":spot,"face":face,"until":g.elapsed+60.,"there":false}
	if kind!="walk" and g.homelife:g.homelife.resting[u.id]=s.life[u.id]

func _place(u,kind):
	var around=(u.p-g.RED).angle()
	for i in 12:
		var q
		if kind=="fire":
			var fire=g.RED+[Vector2(-.99,.91),Vector2(1.03,.93)][(i+u.id)%2]
			q=fire+Vector2.from_angle(TAU*(i>>1)/6.+.4)*.92
		elif kind=="pray":q=g.RED+Vector2.from_angle(1.2+i*.3)*(2.6+.5*(i%3))
		else:q=g.RED+Vector2.from_angle(around+(.9+.23*i)*(1. if u.id%2 else -1.))*(5.4+1.1*((u.id+i)%4))
		if !w.passable(q) or w.altitude(q)<.13 or !w.reachable(u.p,q):continue
		if s.life.values().any(func(row):return row.spot.distance_squared_to(q)<.4):continue
		return q
	return null

func _rest(dt):
	if s.life.is_empty():return
	var beat=g.tick_count%10==0
	for id in s.life.keys():
		var row=s.life[id]
		var u=g.by_id(id)
		if u==null or u.team!=1 or u.get("raid_role","")!="home":
			if u:_free(u)
			else:
				s.life.erase(id)
				if g.homelife:g.homelife._end(id,null)
			continue
		if u.foe or u.pin or u.auto_chase or u.stun>.0 or u.panic or u.air>.0:
			row.there=false
			row.until=minf(row.until,g.elapsed+2.)
			continue
		if u.index<u.route.size() or u.moving:continue
		if !row.there:
			if u.p.distance_squared_to(row.spot)<1.:
				row.there=true
				row.until=g.elapsed+(3.+u.id%3 if row.kind=="walk" else 10.+float(u.id%5))
			elif beat:_next(u)
			continue
		var d=(row.face-u.p)/Vector2(1./maxf(.44,cos(u.p.y/w.R)),1.)
		u.yaw=rotate_toward(u.yaw,PI*.5-d.angle(),dt*4.4)
		if beat and g.elapsed>=row.until:_next(u)
