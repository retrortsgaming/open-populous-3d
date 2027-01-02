extends RefCounted

# A Spy walks into the other camp in a borrowed coat. This file owns the
# coat, the work a Spy does there, everyone who can see through it, and
# the rival's own Spies. Fixed 40 Hz ticks only. Nothing here reads the
# clock, the camera or the random stream of the battle.
const A=preload("res://catalogue.gd")
const Kit=preload("res://turncoat_kit.gd")
const Fields=preload("res://save_omens.gd")
const ROLE="turncoat"
const HOUSE="dyehouse"
const LIMIT=3
# Bit 1 of u.untouchable. Target searches test this one integer.
const COAT=1

const QUIET=80       # ticks alone before the coat goes on
const ALONE=7.       # nobody hostile this close while changing
const EXPOSED=240    # an act or a discovery leaves a Spy bare for 6 s
const NOTICE=40      # one second under a watchful eye
const LIGHTING=120   # three seconds at the wall
const HUSH=12.       # a silenced lookout, in seconds
const BLAZE=960      # a set fire burns at most 24 s, or until put out
const POST_BLAZE=400  # a lookout is a small roof on poles: ten seconds
const SCORCH=3.      # health a second on top of the ordinary roof fire
const NEAR_HERO=1.8
const NEAR_SPY=1.8
const NEAR_POST=4.5
const NEAR_FIRE=3.4
const NEAR_PATROL=1.7
# The rival's own agent
const FIRST_HOUSE=400.
const FIRST_SPY=430.
const REST=1700      # ticks between two errands
const GIVE_UP=7200

var g
var w
var agents={}
var blazes={}
var posts={}         # the same for a lookout that belongs to no village site
var hushed={}
const NO_PLAN={}
const LOOK=8         # ticks between two looks around
var eyes=[[],[]]
var fades={}
var moving_self=false
var tally={"lit":[0,0],"silenced":[0,0],"found":[0,0]}

func _init(game):
	g=game
	w=g.world

static func fresh_unit(u):
	u.untouchable=0
	if u.role!=ROLE:return
	u.coat=false
	u.coat_at=0
	u.suspect=0
	u.found_until=0
	u.act={}
	u.errand={}

func enlist(u):
	if u.role==ROLE:agents[u.id]=true

func count(side):
	var n=0
	for id in agents:
		var u=g.by_id(id)
		if u and u.hp>.0 and u.team==side:n+=1
	return n

func queued():
	var n=0
	for job in g.training:
		if job.role==ROLE:n+=1
	return n

func why():
	if count(0)+queued()>=LIMIT:return "Three spies at most. One more would be a crowd."
	return ""

func disguised(u):
	return u!=null and u.get("coat",false)

# The colours this person is seen wearing, by everybody.
func worn(u)->int:
	return 1-u.team if u.get("coat",false) else u.team

# Player-side presentation. A rival in a borrowed coat must look like one
# of yours on the ground, on the map and to the pointer.
func state_name(u):
	if !u.act.is_empty():
		if u.index<u.route.size():return "On the way in"
		return "Setting the fire"
	if u.suspect>0 and u.coat:return "Somebody is staring"
	if u.coat:return "In disguise"
	if g.tick_count<u.found_until:return "Found"
	return "Changing coat" if u.coat_at>0 else "Too close to change"

func advice(crew):
	if crew.any(func(u):return u.suspect>0):return "Somebody is staring. Walk away before the ring closes."
	if crew.any(func(u):return !u.act.is_empty()):return "Stay out of sight. Navigators, manned lookouts, patrols and campfire guards see through the coat."
	if crew.all(func(u):return u.coat):return "Right-click an enemy house or lookout to set it on fire. A burning lookout does not shoot for twelve seconds."
	return "Your spy changes coat after two quiet seconds with nobody hostile close by."

func passes_for_ours(u):
	return u.team==1 and u.get("coat",false)

func unknown_at(p):
	for id in agents:
		var u=g.by_id(id)
		if u and passes_for_ours(u) and !u.ship and u.p.distance_squared_to(p)<.36:return u
	return null

# ---- orders -------------------------------------------------------------

func fit(u):
	return u and u.role==ROLE and u.hp>.0 and !u.ship and !u.transport and !u.garrison and !u.home_phase and !u.panic and u.debark<=.0 and u.air<=.0 and !u.ragdoll and u.drown<=.0

func target(kind,id):
	if kind=="site":
		var s=g.village.registry.get(id)
		return s if s and s.state in ["ready","upgrading"] and g.village.health(s)>.0 else null
	var t=g.combat.watch.get_id(id)
	return t if t and t.hp>.0 and t.team>=0 else null

func refusal(u,kind,o):
	if !o or o.team==u.team:return "Choose an enemy building."
	if kind=="site":
		if o.kind=="hearth":return "Their hearth is never left alone. Choose another roof."
		if o.kind=="lookout":return ""
		if o.kind not in g.rites.fires.SITE_ROOFS:return "That will not burn. Choose a house, a hall or a lookout."
		if aflame("site",o.id):return "That roof is already burning."
		if g.rites.fires.rainy():return "Nothing catches in the rain."
		if g.rites.fires.soaked(o.p):return "The walls are too wet to burn."
	return ""

# A roof that glows because the house is badly hurt can still be set on fire.
func aflame(domain,id)->bool:
	var f=g.rites.fires
	return f.burning(domain,id) and !(f.roofs[domain][id].has("heat") and f.roofs[domain][id].age>=f.HELD)

func edge(u,o,kind):
	var r=o.r if kind=="site" else .52
	var from=(u.p-o.p).angle()
	var best=null
	for turn in [.0,.7,-.7,1.4,-1.4,2.2,-2.2,PI]:
		var q=o.p+Vector2.from_angle(from+turn)*(r+.34)
		if !w.passable(q):q=w.nearest(q,2)
		if q==null or q.distance_to(o.p)>r+.95 or w.altitude(q)<.09:continue
		if w.reachable(u.p,q):
			best=q
			break
	return best

func assign(u,kind,id)->bool:
	if !fit(u):return false
	var o=target(kind,id)
	if refusal(u,kind,o)!="":return false
	var q=edge(u,o,kind)
	if q==null:return false
	g.waypoints.cancel(u)
	g.combat.unpin(u)
	moving_self=true
	var ok=g.order(u,q,true)
	moving_self=false
	if !ok:return false
	u.act={"kind":kind,"id":id,"left":LIGHTING,"at":q}
	return true

func drop(u):
	if u.get("act",{}).is_empty():return
	u.act={}
	if u.anim.current_animation=="renew":g.combat.idle(u,.2)

# Any other order ends the job. The same destination after a change of
# terrain is only a new way round.
func rerouted(u,p):
	if moving_self or u.act.is_empty() or p.is_equal_approx(u.act.at):return
	drop(u)

func aim(screen,p):
	var t=g.combat.watch.pick(screen)
	if t and t.team==1:return ["tower",t]
	if !g.village:return []
	var s=g.hud.pick_site(screen,p)
	if s and s.team==1:
		if s.kind=="lookout":
			for post in g.climate.towers:
				if post.get("site",0)==s.id:return ["tower",post]
			return []
		return ["site",s]
	return []

func band():
	return g.chosen.filter(func(u):return fit(u) and !u.team)

# Right-click. Spies peel off to do their work while the rest of a mixed
# group carries on with the ordinary order. True only if nobody is left.
func direct(screen,p)->bool:
	var crew=band()
	if crew.is_empty():return false
	var pair=aim(screen,p)
	if pair.is_empty():return false
	return send(crew,pair[0],pair[1])

func send(crew,kind,o)->bool:
	if g.orders.hold("sabotage",null,kind,false,o.id):return crew.size()==g.chosen.size()
	if g.get("journal_hook"):g.trace_intent("sabotage",null,kind,false,o.id)
	var alone=crew.size()==g.chosen.size()
	var sent=0
	var why_not=""
	for u in crew:
		var reason=refusal(u,kind,o)
		if reason!="":
			why_not=reason
			continue
		if assign(u,kind,o.id):sent+=1
		else:why_not="No quiet way to that wall."
	if !sent:
		if alone:g.reject(why_not)
		return alone
	g.clickmark=o.p
	g.marking=1.25
	g.mixbus.pick("move")
	g.mixbus.say(ROLE)
	g.inform("Setting a fire   /   Walk in, three seconds at the wall, walk out",2.6)
	return alone

func pointer_kind(screen,p)->String:
	if band().is_empty():return ""
	var pair=aim(screen,p)
	if pair.is_empty():return ""
	return "attack" if refusal(band()[0],pair[0],pair[1])=="" else "invalid"

# ---- coat ---------------------------------------------------------------

func dress(u,fade=false):
	if u.role!=ROLE or !is_instance_valid(u.get("body")):return
	var side=worn(u)
	u.untouchable=(u.untouchable&~COAT)|(COAT if u.coat else 0)
	var before=u.body.material_override
	g.skin(u.body,preload("res://people.gd").key(u),side)
	if u.ship:u.body.material_override=g.combat.uniform_material(u,true)
	g.craft.recolor(u)
	Kit.wear(u)
	if fade and before is ShaderMaterial and DisplayServer.get_name()!="headless":
		var mat=u.body.material_override.duplicate()
		fades[u.id]={"mat":mat,"goal":u.body.material_override,"age":.0,"side":side}
		u.body.material_override=mat

func put_on(u):
	u.coat=true
	u.coat_at=0
	u.suspect=0
	dress(u,true)
	g.fx.burst(u.p,Color("8a6aa8"),.5,7,.42)
	if !u.team:g.mixbus.spot("spycoat",u.p,.42,.9,u.id)

func bare(u,ticks=EXPOSED):
	u.found_until=maxi(u.found_until,g.tick_count+ticks)
	u.coat_at=0
	u.suspect=0
	if !u.coat:return false
	u.coat=false
	dress(u,true)
	return true

# Somebody saw through it. The job is over and everybody may strike.
func found(u,by):
	leave_torch(u)
	drop(u)
	if !bare(u):return
	tally.found[u.team]+=1
	g.fx.burst(u.p,Color("ff6a4a"),.62,9,.7)
	g.mixbus.spot("hit",u.p,.3,.3,620000+u.id)
	if !u.team:
		g.mixbus.fx("warn",.42,3.)
		g.mixbus.say("spyfound",true)
		g.inform({"hero":"Their Navigator knows every face. Your spy is found.","spy":"Their own spy knew the trick. Yours is found.","post":"The lookout saw your spy. Run!",
			"patrol":"A patrol stopped your spy. Run!","hit":"Your spy is hurt and the coat is torn."}.get(by,"Your spy is found. Run!"),3.2)
	else:
		g.mixbus.fx("warn",.5,3.)
		g.mixbus.say("stranger",true)
		g.inform({"hero":"Your Navigator found a stranger in your colours!","spy":"Your spy knew the trick. An enemy spy is found!","post":"Your lookout found a stranger in your colours!",
			"fire":"A stranger by your campfire. Enemy spy found!","patrol":"Your patrol stopped an enemy spy!"}.get(by,"An enemy spy is found!"),3.6)

func wounded(u):
	if u.role!=ROLE or u.hp<=.0:return
	leave_torch(u)
	if u.coat:found(u,"hit")
	else:drop(u)

# Struck down at the wall. The torch stays where it was put.
func fallen(u):
	if u.role==ROLE:leave_torch(u)

# From half way on the wall itself is alight, whatever becomes of the spy.
func leave_torch(u):
	var job=u.get("act",{})
	if job.is_empty() or job.left>LIGHTING/2 or u.index<u.route.size():return
	var o=target(job.kind,job.id)
	u.act={}
	if o and o.team!=u.team:kindle(u,job.kind,o)

# ---- who is looking -----------------------------------------------------

func clear_view(p,eye,q)->bool:
	var top=w.altitude(p)+eye
	var low=w.altitude(q)+.4
	var n=maxi(2,ceili(p.distance_to(q)*1.6))
	for i in range(1,n):
		var t=float(i)/n
		if w.altitude(p.lerp(q,t))>lerpf(top,low,t):return false
	return true

# Everybody who can see through a coat, gathered once for all spies. Lives
# for one look only: nothing here is state.
func gather():
	var out=[[],[]]
	for o in g.units:
		var role=o.role
		if role=="hand" or role=="echo":continue
		if role!=ROLE and !o.hero:
			var plan=o.get("chain",NO_PLAN)
			if plan.is_empty():
				if o.get("raid_role","")!="patrol":continue
			elif !plan.has("fire") and !plan.get("loop",false) and o.get("raid_role","")!="patrol":continue
		if o.hp<=.0 or o.ship or o.garrison or o.team<0 or o.team>1:continue
		out[o.team].append(o)
	return out

func watcher(u)->String:
	var other=1-u.team
	for t in g.climate.towers:
		if t.team!=other or t.hp<=.0 or t.get("station","")!="manned" or hushed.get(t.id,0)>g.tick_count:continue
		if t.p.distance_squared_to(u.p)<NEAR_POST*NEAR_POST and clear_view(t.p,1.9,u.p):return "post"
	for o in eyes[other]:
		var d=o.p.distance_squared_to(u.p)
		if d>NEAR_FIRE*NEAR_FIRE:continue
		if o.hero:
			if d<NEAR_HERO*NEAR_HERO and !o.home_phase and o.stun<=.0:return "hero"
			continue
		if o.role==ROLE:
			if d<NEAR_SPY*NEAR_SPY:return "spy"
			continue
		if o.role in ["hand","echo"]:continue
		var plan=o.get("chain",{})
		if plan.has("fire"):
			if plan.lit>=0 and o.p.distance_squared_to(plan.actual)<1.6:return "fire"
		elif d<NEAR_PATROL*NEAR_PATROL and (plan.get("loop",false) or (o.team==1 and o.get("raid_role","")=="patrol")):return "patrol"
	return ""

func alone(u)->bool:
	for o in g.units:
		if o.team==u.team or o.hp<=.0 or o.ship or o.role=="echo" or o.get("untouchable",0):continue
		if o.p.distance_squared_to(u.p)<ALONE*ALONE:return false
	return true

func watch(u):
	if u.ship:return
	if u.coat:
		if u.clean>.0 and cleansed(u):
			found(u,"purify")
			return
		var by=watcher(u)
		if by=="":
			u.suspect=maxi(0,u.suspect-LOOK/2)
			return
		u.suspect+=LOOK
		if u.suspect>=NOTICE:found(u,by)
	elif g.tick_count>=u.found_until and u.act.is_empty() and alone(u):
		u.coat_at+=LOOK
		if u.coat_at>=QUIET:put_on(u)
	else:u.coat_at=0

# Purify washes the dye out of a stranger. It never undresses your own.
func cleansed(u)->bool:
	for z in g.rites.zones:
		if z.id=="purify" and z.side!=u.team and z.p.distance_squared_to(u.p)<z.r*z.r:return true
	return false

# ---- the work itself ----------------------------------------------------

func labour(u):
	var job=u.act
	var o=target(job.kind,job.id)
	if !fit(u) or !o or o.team==u.team:
		drop(u)
		return
	if u.index<u.route.size() or u.stun>.0:return
	var r=o.r if job.kind=="site" else .52
	if u.p.distance_to(o.p)>r+1.05:
		# Pushed off the wall by a crowd. Step back up to it.
		moving_self=true
		var ok=g.order(u,job.at,true)
		moving_self=false
		if !ok:drop(u)
		return
	u.yaw=rotate_toward(u.yaw,g.combat.facing(u,o),.24)
	g.place_unit(u)
	if job.left==LIGHTING:g.mixbus.spot("spytorch",u.p,.46,.5,640000+u.id)
	job.left-=1
	pose(u)
	if job.left>0:return
	u.act={}
	g.combat.idle(u,.2)
	kindle(u,job.kind,o)
	bare(u)

# A lookout goes dark at once and burns if it is dry. The fire itself belongs
# to the building: nothing here asks for the spy again.
func kindle(u,kind,o):
	if kind!="tower":
		ignite(u,"site",o)
		return
	silence(u,o)
	var s=g.village.registry.get(o.site) if o.get("site",0) else null
	if s:ignite(u,"site",s)
	else:ignite(u,"tower",o)

func pose(u):
	var t=1.-float(u.act.left)/LIGHTING
	if u.anim.current_animation!="renew":u.anim.play("renew",.18,.03)
	u.anim.seek(.31*smoothstep(.0,.3,t)+.018*sin(t*19.),false)

func ignite(u,domain,s):
	var post=domain=="tower" or s.kind=="lookout"
	g.rites.fires.strike(domain,s,"torch")
	if !g.rites.fires.burning(domain,s.id):
		if post:
			g.rites.fires.extinguish_at(s.p,900000+s.id)
			g.inform("Too wet to burn. The lookout is dark for twelve seconds." if !u.team else "Your lookout has gone dark!",3.)
		elif !u.team:g.reject("The fire would not take.")
		return
	(blazes if domain=="site" else posts)[s.id]={"since":g.tick_count,"side":u.team}
	tally.lit[u.team]+=1
	harm(domain,s,18.,(s.p-u.p).normalized()*.4,"smoulder")
	s.touched=g.elapsed
	g.mixbus.spot("spythatch",s.p,.6,.4,430000+s.id)
	if post:
		if !u.team:
			g.mixbus.say("spylit",true)
			g.inform("The lookout is burning and cannot shoot for twelve seconds.",3.)
		else:
			g.mixbus.say("danger",true)
			g.inform("Someone set fire to your lookout!",4.2)
		return
	if !u.team:
		g.mixbus.say("spylit",true)
		g.inform("The roof has caught. Bring your spy home.",3.)
	else:
		g.mixbus.say("danger",true)
		g.inform("Someone set fire to your "+A.ACTIONS[s.kind].title.to_lower()+". Builders can put it out.",4.2)

func harm(domain,s,amount,push,cause):
	if domain=="site":g.village.damage(s,amount,push,cause,true)
	else:g.combat.watch.damage(s,amount,push,cause,true)

func silence(u,t):
	hushed[t.id]=g.tick_count+roundi(HUSH*40.)
	t.clock=maxf(t.clock,HUSH)
	t.lock=0
	t.aim_age=.0
	t.timer=.0
	tally.silenced[u.team]+=1

# The flame is an ordinary roof fire. A repair, rain or a wave puts it
# out. Left alone it is fed for as long as the arson lasts.
func smoulder():
	_feed("site",blazes)
	_feed("tower",posts)

func _feed(domain,rows):
	for id in rows.keys():
		var b=rows[id]
		var s=g.rites.fires.owner(domain,id)
		var roof=g.rites.fires.roofs[domain].get(id)
		if !s or s.get("state","")=="ruin" or !roof or roof.out>.0 or g.tick_count-b.since>=(POST_BLAZE if domain=="tower" or s.kind=="lookout" else BLAZE):
			rows.erase(id)
			continue
		# No longer an enemy building (a turned lookout in mission 6): it is put out.
		if s.team!=1-b.side:
			g.rites.fires.quench(domain,id)
			rows.erase(id)
			continue
		if roof.age>4.:roof.age-=3.
		if (g.tick_count-b.since)%40==39:
			var left=g.village.health(s) if domain=="site" else s.hp
			harm(domain,s,SCORCH,Vector2.ZERO,"fire" if left<=SCORCH else "smoulder")

# ---- the rival ----------------------------------------------------------

func rival_allowed()->bool:
	if (g.testing and g.mission) or !g.village or !g.tide or !A.allowed(ROLE):return false
	if !g.mission:return true
	return w.profile.get("spies",false)

func wants_house(plan)->bool:
	return rival_allowed() and !plan.counts.get(HOUSE,0) and plan.counts.hall>0 and g.elapsed>=FIRST_HOUSE and !plan.s.alert

func wants_spy(plan)->bool:
	if !rival_allowed() or plan.s.alert or g.village.dyes[1]<1 or g.elapsed<maxf(FIRST_SPY,plan.s.get("next_spy",.0)):return false
	return count(1)<(1 if g.elapsed<900. else 2) and plan.counts.guardian+plan.counts.slinger>=5

func covered(p)->bool:
	for t in g.climate.towers:
		if t.team==0 and t.hp>.0 and t.get("station","")=="manned" and t.p.distance_squared_to(p)<5.7*5.7:return true
	for o in g.units:
		if o.team or o.hp<=.0 or o.ship:continue
		if o.get("chain",{}).has("fire") and o.p.distance_squared_to(p)<4.4*4.4:return true
	return false

func claimed(id,u)->bool:
	for other in agents:
		var o=g.by_id(other)
		if o and o!=u and o.team==u.team and o.act.get("kind","")=="site" and o.act.id==id:return true
	return false

func victim(u):
	var best=null
	var score=-INF
	for s in g.village.sites:
		if s.team or s.kind not in ["lodge","hall",HOUSE,"boatyard"] or s.state not in ["ready","upgrading"]:continue
		if g.rites.fires.burning("site",s.id) or covered(s.p) or claimed(s.id,u):continue
		var value=s.p.distance_to(g.BASE)*1.3-s.p.distance_to(u.p)*.12+(1.4 if s.kind=="hall" else .0)
		if value>score:
			best=s
			score=value
	return best

func plot(u):
	# One plain decision a second for each rival agent.
	var e=u.errand
	if e.is_empty():
		e={"phase":"wait","until":g.tick_count+160}
		u.errand=e
	if !fit(u):return
	var home=u.p.distance_squared_to(g.RED)<49.
	match e.phase:
		"wait":
			if g.tick_count<e.until or !u.coat:return
			if g.rites.fires.rainy():
				e.until=g.tick_count+400
				return
			var s=victim(u)
			if s and assign(u,"site",s.id):
				u.errand={"phase":"go","until":g.tick_count+GIVE_UP}
				g.tide.rival.trace("Spy %d walks to %s %d"%[u.id,s.kind,s.id])
			else:e.until=g.tick_count+600
		"go":
			if !u.act.is_empty() and g.tick_count<e.until:return
			flee(u)
		"home":
			if home or g.tick_count>=e.until:
				u.errand={"phase":"wait","until":g.tick_count+REST}
			elif u.index>=u.route.size():flee(u)

func flee(u):
	drop(u)
	u.errand={"phase":"home","until":g.tick_count+GIVE_UP}
	var q=w.nearest(g.RED+Vector2(-1.8+.6*(u.id%4),2.7),4)
	if q!=null:g.order(u,q,true)

# ---- step, drawing and saves --------------------------------------------

func step():
	if !blazes.is_empty() or !posts.is_empty():smoulder()
	for id in hushed.keys():
		if hushed[id]<=g.tick_count:hushed.erase(id)
	if agents.is_empty():return
	var look=g.tick_count%LOOK==0
	if look:eyes=gather()
	for id in agents.keys():
		var u=g.by_id(id)
		if !u or u.hp<=.0:
			if u==null and g.tide and g.tide.rival:g.tide.rival.s.next_spy=maxf(g.tide.rival.s.get("next_spy",.0),g.elapsed+45.)
			agents.erase(id)
			continue
		if look:watch(u)
		if !u.act.is_empty():labour(u)
		if u.team==1 and (g.tick_count+id*7)%40==0 and rival_allowed():
			if !u.coat and u.errand.get("phase","")=="go" and u.act.is_empty():flee(u)
			plot(u)
	if look:eyes=[[],[]]

func render(dt):
	for id in fades.keys():
		var f=fades[id]
		var u=g.by_id(id)
		if !u or !is_instance_valid(u.body) or u.body.material_override!=f.mat:
			fades.erase(id)
			continue
		f.age+=dt
		var t=smoothstep(.0,.55,f.age)
		if t>=1.:
			u.body.material_override=f.goal
			fades.erase(id)
			continue
		# The same two colours as the cloth itself. Without the people look the
		# banner channel is brighter than plain cloth, so there they are deeper.
		var hues=[Vector3(.016,.19,1.08),Vector3(1.06,.04,.014)] if f.mat.get_shader_parameter("read") else [Vector3(.012,.045,.36),Vector3(.5,.036,.014)]
		var wet=Vector3(.05,.018,.075)*(2.4 if f.mat.get_shader_parameter("read") else 1.)
		var hue=hues[1-f.side].lerp(wet,smoothstep(.0,.5,t)).lerp(hues[f.side],smoothstep(.5,1.,t))
		f.mat.set_shader_parameter("banner",hue)
	for id in agents:
		var u=g.by_id(id)
		if u and u.has("kit"):Kit.brand(u,g,!u.act.is_empty() and u.act.left<LIGHTING,dt)

# A building can fall in the same tick, before smoulder() has looked again.
func standing(domain,rows):
	var kept={}
	for id in rows:
		if g.rites.fires.owner(domain,id):kept[id]=rows[id].duplicate()
	return kept

func snapshot():
	return {"rev":1,"blazes":standing("site",blazes),"posts":standing("tower",posts),"hushed":hushed.duplicate(),"tally":tally.duplicate(true)}

func restore(row):
	blazes=row.get("blazes",{}).duplicate(true)
	posts=row.get("posts",{}).duplicate(true)
	hushed=row.get("hushed",{}).duplicate()
	tally=row.get("tally",{"lit":[0,0],"silenced":[0,0],"found":[0,0]}).duplicate(true)
	fades.clear()
	agents.clear()
	for u in g.units:
		if u.role==ROLE:
			enlist(u)
			dress(u)

static func valid_actor(u,tick)->bool:
	if u.role!=ROLE:
		for key in ["coat","coat_at","suspect","found_until","act","errand"]:
			if u.has(key):return false
		# 2: a story guide at the end of his strength, see voyage.gd
		return u.get("untouchable",0) is int and u.get("untouchable",0) in [0,2]
	if typeof(u.get("coat"))!=TYPE_BOOL or !Fields.integer(u.get("coat_at"),0,QUIET+4) or !Fields.integer(u.get("suspect"),0,NOTICE+4):return false
	if !Fields.integer(u.get("found_until"),0,tick+EXPOSED):return false
	if u.get("untouchable")!=(COAT if u.coat else 0):return false
	var job=u.get("act")
	if !(job is Dictionary):return false
	if !job.is_empty():
		if job.get("kind") not in ["site","tower"] or !(job.get("id") is int) or job.id<1:return false
		if !Fields.integer(job.get("left"),1,LIGHTING) or !Fields.point(job.get("at")):return false
	var e=u.get("errand")
	if !(e is Dictionary):return false
	return e.is_empty() or (u.team==1 and e.get("phase") in ["wait","go","home"] and e.get("until") is int)

static func valid_snapshot(row,data)->bool:
	if !(row is Dictionary):return false
	if row.is_empty():return true
	if !data.long or row.get("rev")!=1 or !(row.get("blazes") is Dictionary) or !(row.get("hushed") is Dictionary) or !(row.get("tally") is Dictionary):return false
	var tick=data.get("tick",0)
	var sites={}
	for s in data.village.sites:sites[s.id]=s
	for id in row.blazes:
		var b=row.blazes[id]
		if !sites.has(id) or !(b is Dictionary) or !Fields.integer(b.get("since"),0,tick) or tick-b.since>BLAZE or b.get("side") not in [0,1]:return false
	# Saves from before lookouts burned have no posts.
	var towers={}
	for t in data.climate.towers:towers[t.id]=t
	if !(row.get("posts",{}) is Dictionary):return false
	for id in row.get("posts",{}):
		var b=row.posts[id]
		if !towers.has(id) or !(b is Dictionary) or !Fields.integer(b.get("since"),0,tick) or tick-b.since>POST_BLAZE or b.get("side") not in [0,1]:return false
	for id in row.hushed:
		if !(id is int) or !Fields.integer(row.hushed[id],0,tick+roundi(HUSH*40.)):return false
	for key in ["lit","silenced","found"]:
		var pair=row.tally.get(key)
		if !(pair is Array) or pair.size()!=2 or !pair.all(func(n):return n is int and n>=0):return false
	return true
