extends RefCounted

# Decisions are staggered; movement, wound, payment and job resolution stay
# in the same fixed-step game systems that execute a human order. All
# persistent references are IDs. The short-lived roster cache is rebuilt
# after loading and is never serialized.
const A=preload("res://catalogue.gd")
const DEFENCE=18.
const War=preload("res://rival_war.gd")
const Spells=preload("res://rival_spells.gd")
const Homes=preload("res://rival_home.gd")
var g
var w
var v
var f
var s
var troops=[]
var observed=[]
var counts={}
var camps=[]
var nearby=[]
var hero
var debug=false
var credited_tick=-1
var war
var spells
var homes

func _init(game):
	g=game
	w=g.world
	v=g.village
	f=g.fleet
	war=War.new(g,self)
	spells=Spells.new(g,self)
	homes=Homes.new(g,self)
	debug="--test-run" in OS.get_cmdline_user_args() and "ai_trace" in OS.get_cmdline_user_args()
	s={"light":g.mana,"cool":A.fresh(),"returning":.0,"hero":0,"trains":[],"next_think":1.,"next_orders":.0,
		"next_battle":8.,"next_sail":6.,"next_raid":168.,"next_house":2.1,"next_train":5.3,"next_scout":19.,
		"land":[true,true,true,false],"paths":{},"world_revision":-1,"crossing":false,"maintenance":{},"detach":-1,"shapes":[0,0,0,0],
		"home_until":.0,"alert":false,"surveillance":{},"spotted":false,"defence":0,"motor":0,"plans":0,"issued":0,
		"last_known":g.BASE,"raids":0,"scouts":0,"surveyed":0,"walked":0,"assaults":0,"light_used":.0,"spent":0,"completed":0,
		"casts":{},"routes_fixed":0,"cast_after":.0,"craft_built":[0,0],"crew_landed":0,"failures":0,"quiet_until":.0,
		"next_watch":185.,"staffed":0,"intelligence":[0,0,0,0],
		"route_score":-1,"beachhead":null,"channel":0,"crossings":[0,0],"last_raised":-1,"raised_at":-90.,"last_reminder":-90.,
		"breaches":0,"flank_until":.0,"next_flank":.0,"flanks":0,"sea_raids":0,"landfall":0,"invasion":0,
		"observed_at":[-100.,-100.,-100.,-100.],"decay_at":[-100.,-100.,-100.,-100.],"staged":false,"gather_until":.0,"gather":null,"sprints":0,"stages":0,"contest_at":.0,
		"war":War.fresh(),"envoy":Homes.fresh(),"bolt":{},"next_chore":3.,"pincer":false,"enlist":{"id":0,"until":.0}}
	for i in range(4,g.gates.size()): # a shared map may have five
		for pair in [["intelligence",0],["shapes",0],["observed_at",-100.],["decay_at",-100.]]:s[pair[0]].append(pair[1])
	for u in g.units:
		if u.team and u.hero:s.hero=u.id
	for i in 3:s.paths[i]=w.path(g.RED,g.gates[i].p)

func snapshot():
	return s.duplicate(true)

func restore(data):
	credited_tick=-1
	s.merge(data.duplicate(true),true)
	if !data.has("decay_at"):s.decay_at=s.observed_at.duplicate()
	# Restore only timed actions. The untimed watchfire command must not
	# acquire a cooldown on the first load of a Long Tide checkpoint.
	s.cool.erase("campfire")
	for key in A.fresh():
		if !s.cool.has(key):s.cool[key]=.0
	# Restore only references. Replanning here would advance alerts,
	# alter surveillance and spend an extra decision tick on a load.
	hero=g.by_id(s.hero)

func retarget():
	s.next_orders=g.elapsed+.27
	s.next_sail=g.elapsed+.62
	s.next_scout=g.elapsed+7.
	s.route_score=-1
	s.world_revision=-1
	s.shapes=[0,0,0,0]
	s.beachhead=null
	s.staged=false
	s.gather=null
	s.gather_until=.0

func trace(event):
	if debug:print("EMBER ",snapped(g.elapsed,.1)," ",event)

func ready(u):
	return u.hp>.0 and !u.ship and !u.transport and !u.get("garrison",0) and !u.get("reserved_watch",0) and !u.get("panic",0) and !u.get("home_phase",0) and u.debark<=.0 and u.air<=.0 and u.stun<=.0 and !u.get("ragdoll",false) and u.get("drown",.0)<=.0

# During a crossing u.p is the footfall destination. Only the visible
# position may reveal a landing or draw the navigator's first response.
func sight_point(u):
	return g.bodies.target_point(u) if u.debark>.0 else u.p

func refresh():
	troops=[]
	observed=[]
	camps=[]
	nearby=[]
	counts={"hand":0,"guardian":0,"slinger":0,"mender":0,"navigator":0,"lodge":0,"hall":0,"lookout":0,"work":0,"people":0,"turncoat":0,"dyehouse":0,"boatyard":0,"mage":0}
	hero=g.by_id(s.hero)
	for slot in v.sites:
		if slot.team and slot.state!="ruin":
			camps.append(slot)
			counts[slot.kind]=counts.get(slot.kind,0)+1
			if slot.state!="ready":counts.work+=1
			# A small outpost at a gate does not guard the village.
			if !g.mission and slot.has("outpost"):counts.lookout-=1
	for u in g.units:
		if u.hp<=.0:continue
		# Trance changes orders for a short time. Beds and light still
		# belong to the village that supplied this person.
		if u.role!="echo" and u.get("home_team",u.team):
			counts.people+=1
			counts[u.role]=counts.get(u.role,0)+1
		if u.team:
			if u.role not in ["hand","echo","turncoat"] and ready(u):troops.append(u)
		elif !u.ship and !u.get("garrison",0) and !u.untouchable and !u.veil and !u.home_phase and u.drown<=.0:
			observed.append(u)
			if sight_point(u).distance_squared_to(g.RED)<DEFENCE*DEFENCE:nearby.append(u)
	# The nearest sentry passes a warning home. Look at direction of
	# travel, never at the player's private orders. A group just holding
	# a flag is no reason to abandon the other side of the island.
	var push=[]
	var seen_now={}
	s.spotted=false
	for blue in observed:
		var location=sight_point(blue)
		var dist=location.distance_to(g.RED)
		if dist>56.:continue
		var seen=dist<=DEFENCE
		if !seen:
			for u in troops:
				if u.p.distance_squared_to(location)<=119.:seen=true;break
		if !seen:
			for gate in g.gates:
				if gate.own==-1 and gate.p.distance_squared_to(location)<88.:seen=true;break
		if !seen:continue
		if dist<=50.:s.spotted=true
		var prior=s.surveillance.get(blue.id,dist)
		seen_now[blue.id]=dist
		if dist<38. and prior-dist>.07 and blue.role!="hand":push.append(blue)
	s.surveillance=seen_now
	if !nearby.is_empty() or push.size()>=3:
		if !s.alert:
			s.next_orders=g.elapsed
			s.next_battle=g.elapsed+.3
			trace("Recall raised")
		s.home_until=g.elapsed+11.
		var group=nearby if !nearby.is_empty() else push
		var closest=INF
		var witness=0
		for u in group:
			var spot=sight_point(u)
			var range2=spot.distance_squared_to(g.RED)
			if range2<closest or (range2==closest and u.id<witness):
				closest=range2
				witness=u.id
				s.last_known=spot
	s.alert=s.home_until>g.elapsed
	if s.alert:s.defence=mini(troops.size(),maxi(7,maxi(push.size(),nearby.size())+5))
	else:s.defence=clampi(2+floori(g.elapsed/400.),2,6)
	# Territorial knowledge is public. Bodies hidden by Veil do not
	# inform the counter-attack or become spell targets.
	for i in g.gates.size():
		var many=0
		var place=g.gates[i]
		var seen=place.own<0
		if !seen:
			for u in troops:
				if u.p.distance_squared_to(place.p)<117.:seen=true;break
		if seen:
			for blue in observed:
				if sight_point(blue).distance_squared_to(place.p)<39.:many+=1
			s.intelligence[i]=many
			s.observed_at[i]=g.elapsed
			s.decay_at[i]=g.elapsed
		elif g.elapsed>=maxf(s.observed_at[i],s.decay_at[i])+6.:
			# Losing confidence in an old report cannot make it a fresh
			# sighting fit to justify a runner through an archer line.
			s.intelligence[i]=maxi(1 if place.own==1 else 0,s.intelligence[i]-1)
			s.decay_at[i]=g.elapsed

# In test mode the match outlives the rival hearth. Nobody comes out of a ruin.
func home_stands()->bool:
	return g.mission!=null or v.red_health>.0

func price(id,reserve=0):
	if !A.ACTIONS.has(id) or g.elapsed<s.cool.get(id,.0):return false
	var item=A.ACTIONS[id]
	if item.get("hall",false) and !v.halls[1]:return false
	if item.get("dye",false) and !v.dyes[1]:return false
	if item.kind=="spell" and g.worship and g.worship.stores.gifts(id,1)>0 and g.worship.stores.ready(id,1):return true
	return s.light>=g.light_cost(id,1) and v.wood[1]>=item.get("wood",0)+reserve

func pay(id):
	var item=A.ACTIONS[id]
	if item.kind=="spell" and g.worship and g.worship.stores.gifts(id,1)>0 and g.worship.stores.ready(id,1):
		g.worship.stores.take(1,id)
		return
	var amount=item.get("wood",0)
	s.cool[id]=g.elapsed+item.cool
	var cost=g.light_cost(id,1)
	s.light-=cost
	s.light_used+=cost
	v.wood[1]-=amount
	s.spent+=amount
	if amount>0:v.update_pile(1)
	trace("%s    %d light    %d wood"%[id,int(s.light),v.wood[1]])

func reserve():
	return g.tide.PRICE if g.tide.until<51. and !s.alert else 0

func choose_site(kind):
	var tower=kind=="lookout"
	var facing=g.RED.angle_to_point(g.BASE)
	if tower:
		var corridor=[w.CROWN,g.GATES[1],g.GATES[0]][counts.lookout%3]
		if s.alert:corridor=s.last_known
		facing=g.RED.angle_to_point(corridor)
	else:facing+=PI+.48*(counts.lodge-2)
	var winner=null
	var value=INF
	# Small bounded set of candidates. A lookout covers an approach to
	# the village and must stay outside the hearth. Workshops stay back.
	for j in 6:
		var rung=float((j+int(s.plans))%3)
		var radius=6.9+1.43*rung if tower else 4.24+1.35*rung
		var off=((j+1)>>1)*(-1 if j%2 else 1)
		var x=facing+(.16 if tower else .46)*off+.33*sin(s.plans*2.7)
		var q=g.RED+Vector2.from_angle(x)*radius
		if v.reason(q,kind,1)!="":continue
		var cost=absf(angle_difference(facing,x))*(3.3 if tower else .34)+1.4*absf(w.altitude(q)-.9)
		for slot in camps:
			if tower and slot.kind=="lookout":
				cost+=maxf(.0,7.9-q.distance_to(slot.p))*2.45
			elif !tower and slot.kind=="lodge":
				cost+=maxf(.0,3.8-q.distance_to(slot.p))
		if cost<value:value=cost;winner=q
		if value<.49:break
	# Rough ground can refuse all six plots for good, and a camp without a
	# hall never grows. Walk one full ring around the hearth per attempt.
	if winner==null:
		var radius=(5.6 if tower else 4.3)+.83*(int(s.plans)%8)
		for j in 20:
			var x=facing+((j+1)>>1)*(-1 if j%2 else 1)*TAU/20.
			var q=g.RED+Vector2.from_angle(x)*radius
			if v.reason(q,kind,1)=="":
				winner=q
				break
	if winner==null and !g.mission:
		# A free match has room for a real town. Look over the whole ground
		# that belongs to the hearth, sixty plots an attempt.
		for j in 60:
			var k=float((j*7+int(s.plans)*11)%240)
			var q=g.RED+Vector2.from_angle(2.39996*k)*((5.6 if tower else 4.1)+.43*sqrt(k))
			if v.reason(q,kind,1)=="":
				winner=q
				break
	s.plans+=1
	return winner

func expand():
	s.next_house=g.elapsed+3.46
	var ample=!g.mission and counts.hand>=5 and v.wood[1]>=58
	if !counts.hand or counts.work>int(ample) or !w.edits.is_empty():return
	var id=""
	var target=null
	var free=v.beds[1]-counts.people-s.trains.size()-int(s.returning>.0)
	var desired=min(36,16+4*floori((g.elapsed+164.)/255.))
	if !g.mission:desired=min(56,16+4*floori((g.elapsed+70.)/112.))
	# No level ground for a tower must not stop every other project.
	var tower_later=g.elapsed<s.get("tower_later",.0)
	if !counts.lookout and (s.spotted or g.elapsed>89.) and !tower_later:id="lookout"
	elif s.alert:return
	elif (free<=2 or !g.mission and free<=6 and s.light>=110. and v.wood[1]>=60) and v.beds[1]<desired and g.elapsed>=s.get("lodge_later",.0):
		for lot in camps:
			if lot.kind=="lodge" and lot.level==1 and lot.state=="ready":
				target=lot.p
				id="upgrade"
				break
		if target==null:id="lodge"
	elif !counts.hall and g.elapsed>21.:id="hall"
	elif counts.lookout<1 and g.elapsed>109. and counts.people>=13 and !tower_later:id="lookout"
	elif g.covert and g.covert.wants_house(self):id="dyehouse"
	elif !counts.boatyard and A.allowed("boatyard") and !g.mission and counts.hall and g.elapsed>300. and s.craft_built[0]+s.craft_built[1]>0 and g.elapsed>=s.get("yard_later",.0):id="boatyard"
	elif counts.lookout<2 and !(tower_later and !g.mission) and g.elapsed>283. and counts.people>=17:id="lookout"
	elif counts.lookout<3+int(!g.mission and v.wood[1]>90) and !(tower_later and !g.mission) and g.elapsed>(687. if g.mission else 430.) and counts.people>=22:id="lookout"
	elif !g.mission and g.elapsed>240. and v.wood[1]>=45 and g.elapsed>=s.get("post_later",.0):
		target=homes.gate_site()
		s.post_later=g.elapsed+(21. if target==null else 74.)
		if target!=null:id="lookout"
	if id=="" or !price(id,reserve()):return
	if target==null:target=choose_site(id)
	if target==null or v.reason(target,id,1)!="":
		s.next_house+=4.57
		s.failures+=1
		trace("No ground for "+id)
		# Not every home has a beach. Ask again later.
		if id=="boatyard" and s.plans%8==0:s.yard_later=g.elapsed+150.
		if id=="lookout" and (s.failures%3==0 or !g.mission):s.tower_later=g.elapsed+48.
		# No ground left for a roof: turn to towers, outposts and boats.
		if id=="lodge" and !g.mission:s.lodge_later=g.elapsed+40.
		return
	if v.place(target,id,1):
		pay(id)
		s.next_house=g.elapsed+(7.4 if ample else 13.8)

func train():
	s.next_train=g.elapsed+1.36
	if !s.trains.is_empty():return
	if counts.hand and counts.people+int(s.returning>0.)>=v.beds[1]:return
	if counts.hand>=3 and !v.halls[1] and counts.people>=14 and !s.alert:return
	var id="guardian"
	var work_demand=3+int(g.elapsed>40.)+int(g.elapsed>190.)+int(g.elapsed>554.)
	if !g.mission and v.wood[1]>=Homes.PLENTY:work_demand=mini(work_demand,Homes.CREW)
	if !counts.hand or (counts.hand<work_demand and (!s.alert or counts.hand<2)):id="hand"
	elif v.halls[1]:
		var forces=counts.slinger+counts.guardian+counts.mender
		if counts.slinger<2:id="slinger"
		elif counts.mender<1 or (counts.mender*7<forces and forces>11):id="mender"
		elif counts.guardian<4:id="guardian"
		elif counts.slinger*2<forces:id="slinger"
	# One Mage, once there is an army he can stand behind.
	if id!="hand" and !g.mission and v.halls[1] and g.elapsed>210. and g.mage.wanted(1,troops.size()):
		if price("mage",reserve()):id="mage"
		# He is dear: save for him as long as nobody is at the door.
		elif !s.alert and troops.size()>=10 and s.light<A.ACTIONS.mage.light+12.:return
	# A spy is a luxury. An army that has been beaten needs fighters first.
	if id!="hand" and g.covert and (g.mission or troops.size()>=8) and g.covert.wants_spy(self):id="turncoat"
	if !price(id,0 if id=="hand" else reserve()):return
	if id!="hand":
		if s.alert and s.light<A.ACTIONS[id].light+25.:return
		# Save one defensive cast for a contested ceremony without
		# keeping a depleted cohort from rebuilding.
		if !s.alert and troops.size()>=8 and g.tide.score[0]>g.tide.score[1] and g.tide.mark!=3 and g.tide.until<76. and hero and s.light<A.ACTIONS[id].light+26.:return
	s.trains.append({"role":id,"left":A.ACTIONS[id].duration})
	pay(id)

func recruit():
	var job=s.trains[0]
	var point=g.RED+Vector2(-1.32,-1.96)
	for j in 9:
		var p=g.RED+Vector2.from_angle(2.4*j+1.84)*2.21
		if !w.passable(p) or w.altitude(p)<.29:continue
		point=p
		var ok=true
		for u in g.units:
			if !u.ship and u.p.distance_squared_to(p)<.48:ok=false;break
		if ok:break
	var u=g.rally.red(job.role,point)
	if u:
		s.completed+=1
		s.trains.pop_front()
		g.fx.burst(u.p,g.FIRE,.69)
		g.mixbus.spot("hut",u.p,.24,.63,u.id)
	else:job.left=.3

# Both villages are paid from the same start-of-tick census before
# either village finishes a lodge, enrols a recruit or revives a leader.
func credit(dt):
	if (g.testing and g.mission) or credited_tick==g.tick_count:return
	credited_tick=g.tick_count
	var owned=0
	for gate in g.gates:
		if gate.own==-1:owned+=1
	var population:int=g.combat.army.folk() if g.combat and g.combat.army else -1
	if population<0:
		population=0
		for person in g.units:
			if person.get("home_team",person.team) and person.role!="echo":population+=1
	s.light=minf(150.,s.light+dt*g.tide.income(population,v.completed_lodges[1],owned))

func step(dt):
	# The player's test mode is his own. The rival keeps to the normal rules.
	if g.testing and g.mission:return
	spells.step()
	var home=home_stands()
	if !home:
		s.trains=[]
		s.returning=.0
	elif s.returning>0.:
		s.returning=maxf(.0,s.returning-dt)
		if s.returning<=.0:
			var u=g.spawn(g.RED+Vector2(-1.43,2.38) if w.match_map.is_empty() else g.near_home(1,Vector2(1.97,-1.7)),1,true)
			if u:
				s.hero=u.id
				if !g.porter.home_door(u):g.fx.burst(u.p,g.FIRE,1.32)
				if g.worship:g.worship.returned(u)
			else:s.returning=2.
	elif !g.by_id(s.hero):
		s.returning=A.RIVAL_RETURN
	credit(dt)
	if !s.trains.is_empty():
		s.trains[0].left-=dt
		if s.trains[0].left<=0:recruit()
	if g.elapsed<s.next_think:return
	if s.invasion:warn_flank()
	refresh()
	s.next_think=g.elapsed+.387
	if s.war.phase!="rest" and g.elapsed>=s.war.think:war.drive()
	elif g.elapsed>=s.next_chore:homes.chores()
	elif home and g.elapsed>=s.next_house:expand()
	elif home and g.elapsed>=s.next_train:train()
	elif g.elapsed>=s.next_sail:convoy()
	elif g.elapsed>=s.next_orders:orders()
	elif g.elapsed>=s.next_battle:magic()

func nearer(a,b,p):
	var first=a.p.distance_squared_to(p)
	var second=b.p.distance_squared_to(p)
	return first<second or (first==second and a.id<b.id)

func rank(u,p,work):
	var d=u.p.distance_to(p)
	if u.raid_role==work:d-=2.4
	if u.hp<u.max*.31:d+=3.4
	if work=="guard" and u.hero and g.elapsed>54.:d+=100.
	if work=="scout" and u.role in ["slinger","guardian"]:d-=6.
	return d

func position(u,p,n,job):
	var heading=p.angle_to_point(g.RED)
	var angle=heading
	var radius=1.94+(u.id%3)*.22
	if job in ["guard","patrol"]:
		angle=g.RED.angle_to_point(g.BASE)+([-.69,.58,.04,-1.23,.99,.31][n%6])
		radius=4.47+float(u.id%5)*.51
	elif job=="attack":
		# Keep the rear line behind the first contacts.
		angle+=.42*((n+1)>>1)*(-1 if n%2 else 1)
		radius=1.83 if u.role=="guardian" else 3.5
	elif job=="scout":radius=0.
	else:
		if u.role=="guardian":
			angle+=PI+((n%5)-2)*.423
		else:
			if u.role=="mender":radius=2.91
			angle+=((n%7)-3)*.46
		angle+=.29*sin(float(u.id)*3.2)
	return p+Vector2.from_angle(angle)*radius

func post(u,p,job,n=0,urgent=false):
	if !ready(u):return false
	var same=u.raid_role==job and u.get("destination",u.p).distance_squared_to(p)<.98
	if same:
		if u.index<u.route.size() and !u.auto_chase:return true
		if job=="patrol":
			if g.elapsed<u.get("roam_again",.0):return true
			n=posmod(u.get("sector",n)+1,6)
		elif u.p.distance_squared_to(p)<(8.9*8.9 if job=="guard" else 3.63*3.63):
			# In the free match a post is walked, not slept on.
			if g.mission or job not in ["guard","beacon","outpost"] or u.foe or u.pin:return true
			if !u.has("roam_again"):u.roam_again=g.elapsed+7.+float(u.id%6)
			if g.elapsed<u.roam_again:return true
			n+=1+int(g.elapsed/9.)
		if u.cast>0. or u.delay>0. or u.auto_chase:return true
	if u.delay>.0 or u.cast>.3 or (!urgent and u.auto_chase):return false
	var q=position(u,p,n,job)
	if !w.passable(q):
		var near=w.nearest(q,3)
		q=near if near!=null and near.distance_to(p)<4. else p
	g.combat.unpin(u)
	if !g.order(u,q) and !g.order(u,p):return false
	u.raid_role=job
	u.raid=job=="attack"
	u.destination=p
	if !g.mission and job in ["guard","beacon","outpost"]:u.roam_again=g.elapsed+13.+1.7*float(u.id%6)
	if job=="patrol":
		u.roam_again=g.elapsed+12.+float(u.id%5)
		u.sector=n
		u.on_walk=true
	if job=="scout":
		u.watch_until=g.elapsed+86.
		u.recon=false
	if job=="attack":u.was_near=false
	u.anchor=u.goal
	s.issued+=1
	return true

func assign(pool,p,n,job,urgent=false):
	if n<=0:return 0
	pool.sort_custom(func(a,b):
		var first=rank(a,p,job)
		var second=rank(b,p,job)
		return first<second or (first==second and a.id<b.id))
	var i=0
	for u in pool.duplicate():
		if post(u,p,job,i,urgent):
			i+=1
			pool.erase(u)
			if i>=n:break
	return i

func scout(pool):
	if g.elapsed<s.next_scout or pool.is_empty():return
	s.next_scout=g.elapsed+44.+float(s.scouts%5)*3.
	var k=(s.scouts+g.map_seed)%2
	var p=g.BRIDGES[k]+g.BASE.direction_to(g.GATES[k])*5.4
	if assign(pool,p,1,"scout"):
		s.scouts+=1
		trace("Scout moving to channel "+str(k))

func alarm(gate=-1):
	# Warn once per sortie, after troops actually set out.
	if g.elapsed<s.quiet_until:return
	s.quiet_until=g.elapsed+88.
	g.mixbus.fx("horn",.56,6.)
	if gate>=0:
		g.inform("Enemies are marching on the %s gate."%g.gates[gate].name,4.)
		return
	g.inform("Enemies are marching on your hearth. Space to return.",4.)


func channel_plan(i):
	# A crest washed away by Undertow leaves a discontinuity in a
	# previously usable march. Sample the old path front to back so a
	# storm farther inland cannot make a caster walk through an earlier gap.
	var lane=s.paths.get(i,PackedVector2Array())
	var open=[]
	var start=null
	var far=null
	var origin=null
	var last=g.RED
	var cut=false
	var done=false
	for q in lane:
		var pieces=ceili(last.distance_to(q)*2.)
		for n in range(1,pieces+1):
			var p=last.lerp(q,float(n)/pieces)
			var dry=w.altitude(p)>=.13 and w.passable(p)
			if !cut:
				if dry:
					open.append(p)
					if open.size()>15:open.pop_front()
				elif w.altitude(p)<.12:
					start=p
					far=p
					cut=true
			elif dry:
				if p.distance_to(start)<.58:
					open.append(p)
					cut=false
					start=null
					continue
				done=true
				break
			elif p.distance_to(start)<8.:far=p
			else:
				done=true
				break
		if done:break
		last=q
	if start==null or far==null or open.is_empty():return {}
	var bridge_p=start.lerp(far,.5)
	if w.altitude(bridge_p)>=.12:bridge_p=start
	for j in range(open.size()-1,-1,-1):
		var pos=open[j]
		if pos.distance_to(start)<1.17 and j>0:continue
		if w.altitude(pos)<.24 or !w.reachable(g.RED,pos):continue
		origin=pos
		break
	if origin==null:return {}
	if g.keepout.why("upwell",bridge_p,1)!="":return {}
	return {"p":bridge_p,"start":origin,"attempts":0}

# A shore that keeps disappearing is a bad route for a column.
# Prefer the other bank and allow guards to regroup before trying again.
func lost_crossing():
	var old=s.last_raised
	if old<0:return
	if g.elapsed-s.raised_at>93.:
		s.last_raised=-1
		s.breaches=maxi(0,s.breaches-1)
		return
	if s.crossing or w.altitude(g.BRIDGES[old])>=.12:return
	s.last_raised=-1
	s.channel=1-old
	s.breaches+=1
	s.beachhead=null
	s.next_raid=maxf(s.next_raid,g.elapsed+minf(141.,24.+19.*s.breaches))
	# Offer a returning transport a raid only after both approaches
	# were denied. Never borrow the crew bound for an island tide.
	if s.breaches>=2 and g.elapsed>=s.next_flank:s.flank_until=g.elapsed+268.
	trace("Crossing lost "+str(old)+", withdraw until "+str(snapped(s.next_raid,.1)))

func bridge_post():
	if w.altitude(g.BRIDGES[s.channel])>=.12 or !s.land[0 if !s.channel else 2]:
		s.channel=1-s.channel
	return g.GATES[0] if !s.channel else w.CROWN

func road_check():
	if !w.edits.is_empty() or s.world_revision==w.revision:return
	s.world_revision=w.revision
	s.land=[]
	for i in 3:
		var road=w.path(g.RED,g.gates[i].p)
		s.land.append(!road.is_empty())
		if !road.is_empty():s.paths[i]=road
	s.land.append(false)
	var before=s.crossing
	s.crossing=w.reachable(g.RED,g.BASE)
	if s.crossing!=before:trace("Road to the rival hearth "+("open" if s.crossing else "closed"))
	lost_crossing()
	if s.crossing:s.beachhead=null
	s.maintenance={}
	s.detach=-1
	var check=g.tide.mark
	if check!=3 and !s.land[check]:
		s.maintenance=channel_plan(check)
		s.detach=check
		trace("Road cut "+g.gates[check].name+" "+str(s.maintenance))

func bridge_crew(pool):
	if s.alert or s.detach<0 or s.shapes[s.detach]>=3 or s.maintenance.is_empty() or !hero or hero not in pool:return
	if !w.edits.is_empty() or s.maintenance.attempts>=2:return
	var repair=s.maintenance
	if hero.p.distance_to(repair.start)>1.12:
		if hero.raid_role!="shaper" or hero.index>=hero.route.size():
			g.combat.unpin(hero)
			if !g.order(hero,repair.start):return
			hero.raid_role="shaper"
			hero.anchor=hero.goal
		pool.erase(hero)
		return
	if !ready(hero) or g.elapsed<s.cast_after or !price("upwell") or hero.cast>.02 or hero.delay>.0:return
	if hero.p.distance_to(repair.p)>g.casting.reach(hero.p,"upwell"):return
	if w.altitude(repair.p)>=.12 or g.keepout.why("upwell",repair.p,1)!="":
		s.maintenance={}
		return
	pool.erase(hero)
	repair.attempts+=1
	s.shapes[s.detach]+=1
	open_road(repair.p)

func open_road(p):
	var axis=w.reshape(p,true,hero.p)
	pay("upwell")
	chant("upwell",p)
	if axis!=null:g.climate.spray(p,axis)
	g.fx.burst(p,g.GOLD,1.3)
	g.shake.hit("bridge",p)
	g.mixbus.spot("rise",p,.67,.39)
	s.routes_fixed+=1
	if g.elapsed>=s.last_reminder+46.:
		s.last_reminder=g.elapsed
		g.inform("The enemy Navigator is making a land bridge.",2.89)

func raise_crossing():
	if !hero or !ready(hero) or hero.cast>.02 or hero.delay>.0 or g.elapsed<s.cast_after or !w.edits.is_empty() or !price("upwell"):return false
	for i in 2:
		if i>0 and s.breaches>0:return false
		var channel=(s.channel+i)%2
		var p=g.BRIDGES[channel]
		if hero.p.distance_to(p)>g.casting.reach(hero.p,"upwell") or w.altitude(p)>=.12:continue
		if g.keepout.why("upwell",p,1)!="":continue
		open_road(p)
		trace("Upwell raises channel "+str(channel))
		s.last_raised=channel
		s.channel=channel
		s.crossings[channel]+=1
		s.raised_at=g.elapsed
		return true
	return false

# A march has its hour. From half a minute before it the army stays together:
# the kneeling stones must not take the people the crossing and the raid need.
func march_due(pool):
	return !s.alert and s.war.phase=="rest" and g.elapsed>=s.next_raid-16. and pool.size()>=5

# The Navigator opens the way while the party is still being called together.
func siege(pool):
	# Mending the way to the marked gate comes first, but not for ever.
	if s.detach>=0 and !s.maintenance.is_empty() and s.maintenance.attempts<2 and s.shapes[s.detach]<3:return
	if s.alert or s.crossing or s.war.phase!="rest" or g.elapsed<s.next_raid-War.LEAD:return
	if raise_crossing():return
	if g.elapsed>s.next_raid+75. and g.elapsed>=s.next_flank and g.elapsed>240.:
		# No way across on foot. Go by boat or balloon instead.
		s.flank_until=g.elapsed+64.
		s.pincer=true
	if hero and ready(hero):
		var destination=bridge_post()
		if !w.reachable(hero.p,destination):
			s.route_score=0
			return
		if post(hero,destination,"bridge",0,true):
			pool.erase(hero)
			s.beachhead=destination

# A gate of ours that somebody has just been seen at gets help at once, the
# marked one first. The rest of the army keeps its posts.
func relieve(pool):
	for i in [g.tide.mark,0,1,2]:
		if i==3 or !s.land[i] or g.gates[i].own!=-1 or s.intelligence[i]<1 or g.elapsed-s.observed_at[i]>3.:continue
		var there=0
		for u in troops:
			if u.p.distance_squared_to(g.gates[i].p)<49.:there+=1
		var need=mini(8,s.intelligence[i]+2)-there
		if need>0:assign(pool,g.gates[i].p,mini(need,maxi(0,pool.size()-2)),"beacon" if i==g.tide.mark else "outpost",true)
		return

# A permanent archer in each tower would drain the field party. Staff
# one home lookout when the cohort can spare it, two in the late game.
func staff_lookout(pool):
	s.next_watch=g.elapsed+13.17
	var watch=g.combat.watch
	if counts.slinger<3 or pool.size()<7:return
	var spare=2 if counts.slinger>=8 and pool.size()>=15 else 1
	var posts=[]
	for tower in g.climate.towers:
		if tower.team!=1 or tower.hp<=.0:continue
		if tower.get("gunner",0):
			spare-=1
		elif tower.get("site",0)>0 and tower.station=="" and watch.crew.accessible(tower):posts.append(tower)
	if spare<=0 or posts.is_empty():return
	var best=null
	var archer=null
	var cost=INF
	for tower in posts:
		for u in pool:
			if u.role!="slinger" or u.raid_role=="attack" or u.pin or u.foe or u.auto_chase:continue
			if u.get("trance",.0)>.0 or !ready(u) or !watch.eligible(u):continue
			var distance=u.p.distance_to(tower.p)
			if distance>13.2:continue
			var rank0=distance-(.3 if u.raid_role=="guard" else .0)
			if rank0<cost or (rank0==cost and (u.id<archer.id or (u.id==archer.id and tower.id<best.id))):
				cost=rank0
				best=tower
				archer=u
	if !archer or !watch.board(best,archer):return
	pool.erase(archer)
	archer.raid_role="sentry"
	s.staffed+=1
	trace("Archer "+str(archer.id)+" takes watch at "+str(best.id))

# Build up outside bow range instead of feeding a superior force one
# recruit at a time. Only a recent report from a scout or gate can
# trigger this. Both sides see the time and which gate comes next.
func muster(pool,site):
	var i=g.tide.mark
	if !s.staged and s.intelligence[i]>=maxi(6,pool.size()-1) and site.own==1 and g.tide.until>57.:
		var path=s.paths.get(i,PackedVector2Array())
		var point=site.p
		var distance=13.7
		for j in range(path.size()-1,-1,-1):
			var span=point.distance_to(path[j])
			point=point.move_toward(path[j],distance)
			distance-=span
			if distance<=.001:break
		var pos=w.nearest(point,4)
		if pos!=null and pos.distance_to(site.p)>8.:
			s.staged=true
			s.gather=pos
			s.gather_until=g.elapsed+minf(32.,g.tide.until-43.)
			s.stages+=1
			trace("Gather for "+site.name+" at "+str(pos))
	if !s.staged or s.gather==null or g.elapsed>=s.gather_until or site.own!=1:return
	var group=[]
	for u in pool:
		if u.p.distance_squared_to(site.p)<16. or u.auto_chase:continue
		group.append(u)
	if group.size()<2:return
	for u in group:
		if post(u,s.gather,"muster",u.id%6):pool.erase(u)

func cut_in(pool,site):
	var tide=g.tide
	# A last-ditch sprint exposes the runner to archers. Risk it only
	# to recover a deficit or prevent a deciding point, on a fresh
	# sighting, with a second fighter nearby to back the charge.
	var at_stake=tide.score[0]>=tide.GOAL-1 or (tide.turns>=tide.LAST-1 and tide.score[0]==tide.score[1])
	if tide.score[0]<=tide.score[1] and !at_stake:return
	if g.elapsed-s.observed_at[tide.mark]>3.25 or s.intelligence[tide.mark]<1:return
	if g.elapsed<s.contest_at or tide.until>46. or tide.until<1.6 or tide.force[1] or tide.held[0]+tide.until<tide.HOLD-.01:return
	var runners=[]
	for u in pool:
		if u.role!="guardian" or u.hp<=u.max*.39 or u.stun>.0 or u.delay>.0 or u.pin:continue
		if u.p.distance_squared_to(site.p)<=21.*21.:runners.append(u)
	if runners.size()<2:return
	runners.sort_custom(func(a,b):return nearer(a,b,site.p))
	for u in runners:
		if u.p.distance_to(site.p)>minf(21.,tide.until+2.):break
		var pos=site.p+site.p.direction_to(u.p)*2.91
		var finish=w.nearest(pos,2)
		if finish==null or finish.distance_to(site.p)>3.57 or !w.reachable(u.p,finish):continue
		g.combat.unpin(u)
		if !g.order(u,finish,true):continue
		u.raid=false
		u.raid_role="runner"
		u.destination=site.p
		u.anchor=finish
		pool.erase(u)
		s.sprints+=1
		s.contest_at=g.elapsed+maxf(19.,tide.until+.1)
		trace("Break for "+site.name+" with "+str(u.id))
		return

func orders():
	s.next_orders=g.elapsed+(1.6 if s.alert else 4.42)
	var site=g.gates[g.tide.mark]
	road_check()
	var pool=[]
	for u in troops:
		if war.holds(u):continue
		if u.raid_role=="counter" and !s.alert and u.pin:g.combat.unpin(u)
		if u.raid_role=="runner" and !s.alert and u.order and u.index<u.route.size() and u.get("destination",g.RED)==site.p:continue
		if u.raid_role=="patrol" and u.get("on_walk",false) and u.p.distance_squared_to(u.goal)<1.:
			s.walked+=1
			u.on_walk=false
		if u.raid_role=="scout" and !s.alert and g.elapsed<u.get("watch_until",.0):
			if !u.get("recon",false) and u.p.distance_squared_to(u.destination)<1.96:
				u.recon=true
				s.surveyed+=1
				u.watch_until=g.elapsed+12.
			if u.get("recon",false) or u.index<u.route.size():continue
		if u.raid_role=="coastal":
			# Land outside the hearth. The raiders must make their last
			# approach on foot through the actual perimeter defenses.
			if u.p.distance_squared_to(g.BASE)<26.*26.:
				if post(u,g.BASE,"attack",u.id%4,true):
					s.landfall+=1
					trace("Landed flank "+str(u.id)+" at "+str(u.p))
				continue
			u.raid=false
			u.raid_role=""
		if u.raid_role=="attack" and !s.alert:
			if u.p.distance_to(g.BASE)<9.:
				if !u.get("was_near",false):
					s.assaults+=1
					u.was_near=true
				if !u.foe and !u.pin and !u.auto_chase and u.index>=u.route.size() and u.p.distance_squared_to(g.BASE)>=25.:
					# An impact or an invalidated route can leave a survivor
					# past the perimeter but too far out to hit the hearth.
					if post(u,g.BASE,"attack",u.id%4):u.was_near=true
				elif u.role!="mender" and u.foe==0:
					for h in v.sites:
						if h.kind=="hearth" and !h.team:
							if u.p.distance_to(h.p)<5.:g.combat.lock(u,"site",h.id)
							break
				continue
			if u.index<u.route.size() or u.auto_chase:continue
		# A landing party or a raider caught behind a collapsed
		# causeway cannot join a formation back on the main island.
		# Keep its local fight and finish the march on this bank.
		if !s.crossing and u.p.distance_squared_to(g.BASE)<18.*18.:
			if u.order and u.index<u.route.size():continue
			if u.auto_chase or u.delay>.0 or u.cast>.0:continue
			if w.reachable(u.p,g.BASE):
				if u.raid_role!="attack" or u.index>=u.route.size():
					post(u,g.BASE,"attack",u.id%4)
				continue
		if u.p.distance_squared_to(w.REACH)<75.:
			if g.tide.mark==3 or !g.mission:post(u,w.REACH,"beacon",u.id%5)
			continue
		pool.append(u)
	war.call_up(pool)
	var massing=war.massing()
	homes.envoy(pool)
	if g.worship:g.worship.rival.reserve(self,pool)
	if g.elapsed>=s.next_watch:staff_lookout(pool)
	bridge_crew(pool)
	if s.detach>=0:
		# Protect an isolated gate with any local detachment while a
		# reinforcement vessel or safe causeway is being prepared.
		for u in pool.duplicate():
			if u.p.distance_squared_to(site.p)<85. and w.reachable(u.p,site.p):
				if post(u,site.p,"beacon",u.id%6):pool.erase(u)
	var behind=g.tide.score[0]>g.tide.score[1]
	if s.crossing:s.beachhead=null
	elif !s.alert and hero and hero in pool and s.detach<0 and g.elapsed>=s.next_raid-War.LEAD:s.beachhead=bridge_post()
	if s.beachhead!=null and hero and hero in pool and !s.alert:
		post(hero,s.beachhead,"bridge",0,true)
		pool.erase(hero)
	if s.alert:
		var goal=s.last_known
		var dist=g.RED.distance_to(goal)
		if dist>10.:
			# Cut off the column instead of following its rear.
			var path=w.path(g.RED,goal)
			var at=g.RED
			var left=6.6
			for point in path:
				var span=at.distance_to(point)
				at=at.move_toward(point,left)
				left-=span
				if left<=0.:break
			goal=at
		if dist<=10. and !nearby.is_empty():
			var n=0
			for u in pool.duplicate():
				if u.role=="mender" or u.p.distance_to(goal)>15. or u.delay>0 or u.cast>.0:continue
				var target=nearby[0]
				var value=INF
				for foe in nearby:
					var here=sight_point(foe)
					var d=here.distance_to(u.p)+.45*here.distance_to(g.RED)
					if foe.hero:d-=2.2
					if foe.role=="mender":d-=1.4
					if foe.hp<26.:d-=1.3
					if d<value or (d==value and foe.id<target.id):value=d;target=foe
				if g.combat.lock(u,"unit",target.id):
					u.raid=false
					u.raid_role="counter"
					pool.erase(u)
					n+=1
			assign(pool,goal,maxi(0,s.defence-n),"counter",true)
		else:assign(pool,goal,s.defence,"counter",true)
	else:
		if !massing:relieve(pool)
		var guards=mini(s.defence,maxi(0,pool.size()-3))
		if behind and counts.lookout:guards=mini(guards,clampi(floori(pool.size()*.14),1,3))
		assign(pool,g.RED,guards,"guard")
		if g.tide.mark!=3 and s.land[g.tide.mark]:cut_in(pool,site)
		# A weaker army can earn light back by retaking an open gate.
		if behind and !massing and pool.size()>=5 and g.tide.until>38.:
			for k in [g.tide.next_mark(),1,2,0]:
				if k==3 or k==g.tide.mark or !s.land[k] or g.gates[k].own==-1 or s.intelligence[k]>2:continue
				var candidates=pool.filter(func(u):return !u.hero and u.role!="mender")
				assign(candidates,g.gates[k].p,2,"outpost")
				for u in pool.duplicate():
					if u.raid_role=="outpost" and u.get("destination",g.RED)==g.gates[k].p and u not in candidates:pool.erase(u)
				break
		if g.mission and g.tide.mark!=3 and s.land[g.tide.mark] and g.elapsed>121.:
			muster(pool,site)
	if pool.is_empty():return
	var demand=clampi(3+floori(g.elapsed/390.)+s.intelligence[g.tide.mark],3,13)
	if g.tide.until<72.:demand+=2
	if g.elapsed<54.:demand=2
	if !g.mission:
		# Nobody is fed to a stronger guard one by one. What cannot win the gate
		# together stays home and grows into the next party.
		var there=s.intelligence[g.tide.mark]
		var able=pool.size()-2
		if site.own==1 and there>0 and (massing or able<there+1):demand=0
		elif massing:demand=mini(demand,2)
	if g.tide.mark!=3:
		if s.land[g.tide.mark]:
			if !s.alert and hero and hero in pool and g.elapsed>54. and s.beachhead==null and (g.mission or demand>0):
				post(hero,site.p,"beacon",6)
				pool.erase(hero)
				demand-=1
			assign(pool,site.p,demand,"beacon",g.tide.until<53.)
			s.route_score=1
		else:s.route_score=0
	if s.beachhead!=null and hero and hero in pool:
		post(hero,s.beachhead,"bridge",0,true)
		pool.erase(hero)
	siege(pool)
	if pool.size()>=2 and !massing:scout(pool)
	for idx in [g.tide.next_mark(),1,0,2]:
		if pool.is_empty() or idx==g.tide.mark or idx==3 or !s.land[idx]:continue
		var n=1 if g.gates[idx].own==-1 else 2
		if massing or !g.mission and g.gates[idx].own==1 and s.intelligence[idx]>1:n=0
		assign(pool,g.gates[idx].p,n,"outpost")
	if pool.is_empty():return
	if g.tide.mark!=3 and s.route_score==1 and (g.mission or demand>2):
		assign(pool,site.p,maxi(0,mini(pool.size()-2,5)),"beacon")
	assign(pool,g.RED,pool.size(),"patrol")

func chant(id,p):
	hero.cast=.84
	hero.anim.play("cast",.12,2.)
	g.aim_ritual(hero,p,id)
	hero.reveal=1.6
	s.casts[id]=s.casts.get(id,0)+1
	trace("Cast "+id)
	s.cast_after=g.elapsed+7.7+float(s.motor%3)*1.44
	s.motor+=1
	if g.mixbus.has_method("rival_cast"):g.mixbus.rival_cast(id,hero.p)

func cast(id,p):
	if !price(id) or p.distance_to(hero.p)>g.casting.reach(hero.p,id):return false
	if g.rites.valid(id,p,1)!="":return false
	pay(id)
	chant(id,p)
	if id=="bloom":g.bloom(p,1)
	elif id=="hornets":
		g.mixbus.spot("hornets",p,.6,.2)
		g.omens.swarm(p,1)
	else:g.rites.cast(id,p,hero.p,1)
	return true

func in_breaker(path,p,width,margin):
	var d=p-path.start
	if absf(path.dir.cross(d))>width+margin:return false
	var along=d.dot(path.dir)
	return along>=-.83-margin and along<=path.travel+.68+margin

func safe_wave(p,known):
	if !A.ACTIONS.has("tsunami") or !g.rites.has_method("breaker_path"):return false
	var path=g.rites.breaker_path(p)
	if path.is_empty():return false
	var seen=0
	for person in known:
		var delta=sight_point(person)-path.start
		if absf(delta.dot(path.dir.orthogonal()))<5. and delta.dot(path.dir)>.0 and delta.dot(path.dir)<path.travel:seen+=1
	if seen<4:return false
	# The breaker is indiscriminate. A worker, an injured runner or a
	# waiting transport counts even when absent from the combat roster.
	var width=A.ACTIONS.tsunami.radius
	for ally in g.units:
		if !ally.team or ally.ship or ally.hp<=.0 or ally.role=="echo":continue
		if in_breaker(path,ally.p,width,.34):return false
		if ally.debark>.0 and in_breaker(path,sight_point(ally),width,.34):return false
	for hull in f.items:
		if !hull.team or hull.hp<=.0:continue
		if hull.air and hull.alt>maxf(.0,w.altitude(hull.p))+1.64:continue
		if in_breaker(path,hull.p,width,.37):return false
	for camp in camps:
		if in_breaker(path,camp.p,width,.693+camp.r*.76):return false
	for tower in g.climate.towers:
		if tower.team==1 and tower.hp>.0 and !tower.get("site",0) and in_breaker(path,tower.p,width,1.163):return false
	return true

func magic():
	s.next_battle=g.elapsed+1.81
	if !hero or !ready(hero) or g.elapsed<s.cast_after or hero.delay>0 or hero.cast>.39 or (s.light<14. and !(g.worship and g.worship.rival.any())):return
	# Visibility is local to a scout, lookout, beacon or the navigator.
	var known=[]
	var far=pow(g.casting.reach(hero.p,"tempest"),2)
	for b in observed:
		var location=sight_point(b)
		var d=hero.p.distance_squared_to(location)
		if d>far or b.role=="echo":continue
		if d<324.:
			known.append(b)
			continue
		for u in troops:
			if u.p.distance_squared_to(location)<82.:
				known.append(b)
				break
	if g.worship and g.worship.Rules.on("slack") and g.worship.slack.consider(self):return
	if !g.mission and known.size()<3 and spells.escort():return
	if known.is_empty() and !s.alert:return
	# Counter harmful fields before healing. A spreading gas cloud is
	# worth clearing even if the enemy has already withdrawn.
	for zone in g.rites.zones:
		if zone.id=="miasma" and !zone.side and hero.p.distance_squared_to(zone.p)<196.:
			var trapped=0
			for u in troops:
				if u.p.distance_squared_to(zone.p)<zone.r*zone.r:trapped+=1
			if trapped>=2 and cast("purify",zone.p):return
	var hurt=null
	var low=0.
	var near=0
	for u in troops:
		if hero.p.distance_squared_to(u.p)>37.:continue
		near+=1
		var amount=u.max-u.hp
		if amount>low:low=amount;hurt=u
	if hurt and low>45. and (known.size()<5 or hurt.hero) and cast("bloom",hurt.p):return
	if known.is_empty():return
	var density=0
	var best=null
	var point=Vector2.ZERO
	var points=PackedVector2Array()
	for u in known:points.append(sight_point(u))
	for i in known.size():
		var b=known[i]
		var n=0
		var centre=Vector2.ZERO
		for position in points:
			if position.distance_squared_to(points[i])<12.:
				n+=1
				centre+=position
		if n>density or (n==density and best and b.id<best.id):
			density=n
			best=b
			point=centre/float(n)
	if !best:return
	# Gifts from the stones take turns with the spells of the book, so three
	# given Tempests are not thrown one after the other at the same crowd.
	var presents=g.worship!=null and g.worship.rival.any()
	if presents and s.motor%2==0 and g.worship.rival.spend(self,known,density,best,point):return
	if !g.mission:
		if density>=4 and g.elapsed>460. and s.motor%3==0 and safe_wave(point,known) and cast("tsunami",point):return
		if spells.choose(known,density,best,point,near):return
		if presents and s.motor%2:g.worship.rival.spend(self,known,density,best,point)
		return
	if s.alert and density>=3 and cast("miasma",point):return
	if g.tide.score[0]>g.tide.score[1] and density>=5 and !best.clean and cast("miasma",point):return
	if near>=3 and !hero.ward and density>=3 and s.motor%4==1 and cast("ward",hero.p):return
	if density>=4 and g.elapsed>460. and safe_wave(point,known) and cast("tsunami",point):return
	if density>=3 and !best.ward and s.motor%3==0 and cast("gale",point):return
	if density>=3 and !best.clean and s.motor%4==2 and cast("miasma",point):return
	if density>=2 and s.motor%3==1:
		var head=point-hero.p.direction_to(point)*1.76
		if cast("tempest",head):return
	if near>3 and !hero.rally and cast("rally",hero.p):return
	if density>=2 and !best.ward and cast("gale",point):return
	if near>2 and !hero.ward and cast("ward",hero.p):return
	if presents and s.motor%2:g.worship.rival.spend(self,known,density,best,point)

func home_boat():
	# Prefer a real berth with a navigable sea route and no reserved
	# approach. Launch() repeats the player's cost-independent checks.
	var shore=f.deep.shore(g.RED,19.5,null,false,g.RED,f.nearby_ports())
	if !shore:return null
	var destination=g.gates[s.detach].p if s.detach>=0 else w.REACH
	if !f.deep.shore(destination,12.,shore.sea,false,destination):return null
	return shore.sea

func mooring():
	for j in 17:
		var p=g.RED+Vector2.from_angle(2.4*j-.38)*(.43*j+3.1)
		if f.plan(p,"airship",1)[0]!=null:return p
	return null

func launch(air):
	var id="airship" if air else "skiff"
	if f.count_side(1)>=4 or !price(id,reserve()) or !w.edits.is_empty():return null
	var near=mooring() if air else home_boat()
	if near==null:return null
	var c=f.launch(near,id,1)
	if c:
		pay(id)
		c.plan="reach"
		c.patrol=g.tide.turns
		c.action="assembling"
		s.craft_built[int(air)]+=1
		return c
	return null

func board(c,target,returning=false,flank=false):
	var people=[]
	for u in troops:
		if !ready(u) or war.holds(u) or u.get("trance",.0)>.0 or u.raid_role in ["attack","coastal","envoy"] or u.p.distance_squared_to(c.dock)>26.*26.:continue
		if !returning and u.hero:continue
		if flank and u.role=="mender" and c.air:continue
		if returning and u.p.distance_squared_to(w.REACH)>72.:continue
		if !returning and w.reachable(u.p,c.dock):people.append(u)
		if returning:people.append(u)
	if people.is_empty():return false
	people.sort_custom(func(a,b):return nearer(a,b,c.dock))

	if flank and people.size()<2:return false
	var amount=f.request(c,people.slice(0,c.cap))
	if amount<=0:return false
	if (flank and amount<2) or !f.navigate(c,target,false):
		f.clear_line(c)
		return false
	for id in c.waiting:
		var crew=g.by_id(id)
		if crew:
			crew.raid_role="coastal" if flank else "sailing"
			crew.raid=flank
			if flank:crew.was_near=false
	if flank:s.invasion=c.id
	if !returning:c["post"]=target
	c.action="return" if returning else "outbound"
	c.patrol=g.tide.turns
	trace("Boarding "+str(amount)+" aboard "+c.kind+" to "+str(target))
	return true

func warn_flank():
	var c=f.get_craft(s.invasion)
	if !c or c.phase!="boarding":
		s.invasion=0
		if !c or c.phase!="moving" or c.action=="diverted" or c.passengers.is_empty():return
		s.sea_raids+=1
		g.mixbus.fx("horn",.54,6.)
		g.inform("An enemy "+("balloon" if c.air else "skiff")+" is approaching your hearth. Space to return.",4.1)

func coastal_target(c):
	if !c.air:
		var port=f.deep.shore(g.BASE,15.2,c.p,false,g.BASE,f.nearby_ports(c.id))
		if port and port.land.distance_squared_to(g.BASE)>48.:return port.land
		return null
	# Avoid flying through the center of the settlement to unload.
	# Pick a passable clearing with a land route behind the tree line.
	var bearing=g.BASE.angle_to_point(c.p)
	var side=1. if s.flanks%2==0 else -1.
	for angle in [1.57,1.33,1.85,1.06,2.1]:
		for sign0 in [side,-side]:
			var p=g.BASE+Vector2.from_angle(bearing+angle*sign0)*13.84
			var q=w.nearest(p,4)
			if q==null or !f.dry(q,c.id) or !w.reachable(q,g.BASE):continue
			var nearest=Geometry2D.get_closest_point_to_segment(g.BASE,c.p,q)
			if nearest.distance_to(g.BASE)>10.5:return q
	return null

func sea_raid(c):
	if !s.flank_until or g.elapsed>s.flank_until or g.elapsed<s.next_flank:return
	# The second front of a march does not need a broken road.
	if s.alert or (!s.pincer and (s.crossing or troops.size()<15 or g.tide.until<44.)) or troops.size()<11:return
	if !c and s.pincer:c=launch(bool(v.halls[1]))
	if !c:return
	var beach=coastal_target(c)
	if beach==null or !board(c,beach,false,true):
		trace("No flank with "+c.kind+(": no beach" if beach==null else ": no crew"))
		return
	s.flank_until=.0
	s.flanks+=1
	s.next_flank=g.elapsed+(150. if s.pincer else 271.)
	if !s.pincer:s.next_raid=maxf(s.next_raid,g.elapsed+131.)
	s.pincer=false
	s.beachhead=null
	trace("Coastal flank booked aboard "+str(c.id))

func convoy():
	s.next_sail=g.elapsed+7.86
	if s.alert or !w.edits.is_empty():return
	var cut=s.detach>=0 and s.detach==g.tide.mark
	if !cut and g.elapsed<256.:return
	var soon=g.tide.next_mark()==3 and g.tide.until<83.
	var due=g.tide.mark==3
	var mission=soon or due or cut
	var destination=g.gates[s.detach].p if cut else w.REACH
	var enough=0
	for person in troops:
		if person.p.distance_squared_to(destination)<56.:enough+=1
	var in_service=[0,0]
	var losses=f.wrecks[1]
	var ready_ship=null
	for c in f.items:
		if !c.team or c.has("raid"):continue
		in_service[int(c.air)]+=1
		if c.action=="diverted" and g.elapsed<c.wait_until:continue
		if c.phase=="beached":
			if c.dock!=null and !c.passengers.is_empty():f.arrive(c,c.dock,c.dock)
			continue
		if c.phase in ["moving","boarding","unloading"]:
			if c.action=="outbound" and c.get("post",w.REACH)==destination:enough+=c.passengers.size()+c.waiting.size()
			continue
		if !c.passengers.is_empty():
			var post0=c.get("post",w.REACH) if c.action=="outbound" else g.RED
			if !f.navigate(c,post0,false):
				if c.air:
					var zone=f.landing(post0,c.id,7.)
					if zone!=null:f.navigate(c,zone,false)
				else:
					var safe=f.deep.shore(c.p,16.,c.p,false,null,f.nearby_ports(c.id))
					if safe:f.navigate(c,safe.land,false)
			continue
		var field=c.get("post",w.REACH)
		if c.p.distance_squared_to(field)<182.:
			if c.action=="outbound":
				s.crew_landed+=c.group.size()
				c.action="landed"
			if field==w.REACH and (!mission or cut) and c.dock!=null and board(c,g.RED,true):continue
			if !due or enough<2:
				if f.navigate(c,g.RED,false):c.action="recover"
		elif c.dock!=null and c.dock.distance_squared_to(g.RED)<22.*22.:
			if !ready_ship or c.cap>ready_ship.cap:ready_ship=c
		elif f.navigate(c,g.RED,false):c.action="recover"
	if !mission or s.pincer:
		var before=s.flanks
		sea_raid(ready_ship)
		if !mission or s.flanks>before:return
	var requirement=mini(9,4+s.intelligence[s.detach if cut else 3])
	if enough>=requirement and (enough>=6 or !due):return
	if !ready_ship:
		var prefer_air=in_service[0]>0 or losses>=2 or (cut and v.halls[1] and !in_service[1])
		if !prefer_air or !in_service[1]:ready_ship=launch(prefer_air)
		if !ready_ship and !prefer_air:ready_ship=launch(true)
	if !ready_ship:return
	if board(ready_ship,destination):return
	# Move detached guards to the departure side if the boat arrived
	# before the crew. Never assign them directly into a cabin.
	var locals=[]
	for u in troops:
		if u.hero or war.holds(u) or u.get("trance",.0)>.0 or u.raid_role=="attack" or u.p.distance_squared_to(w.REACH)<86.:continue
		locals.append(u)
	assign(locals,ready_ship.dock,ready_ship.cap,"muster")
