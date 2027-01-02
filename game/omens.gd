extends Node

# Orders and hits advance on the same 40 Hz clock as the rest of the
# match. The view owns no simulation data and can be rebuilt after a load.
const Osprey=preload("res://osprey.gd")
const TAME=720
const HOME=44
const PANIC=232         # ticks an enemy runs from the hornets
const FOLLOW=120        # and for so long of them the bees stay on them
const STING=20          # ticks between two stings
const VENOM=3.5         # health each: about 21 for one who gets away, 38 at most
const FLEE=[8.6,5.6,3.3,1.65]
const BIRD=840
const TALON_DAMAGE=32.
const RANGE=6.4
const CHASE=10.4
const COLORS={
	"shove":Color("f8ac52"),"kinship":Color("ffe7af"),"hornets":Color("e8ac36"),
	"trance":Color("b49cff"),"osprey":Color("ffe8a0"),"recall":Color("73eada"),"slack":Color("8fe6e0")
}
var g
var w
var view
var serial=1
var settlers=[]
var fields=[]

func _init(game):
	g=game
	w=g.world

# Two homes and a common fire identify each of the white settlements.
# The huts are ordinary, destructible structures. They never add beds
# to either army, and the residents retain their normal welcome rule.
func _household(center:Vector2,camp:int):
	var heading=[.32,-.18,-.51][camp]
	var axis=Vector2.from_angle(heading)
	var bend=axis.orthogonal()
	var width=1./cos(center.y/w.R)
	for i in 2:
		var hall=(i==camp-1)
		var size=1.09 if hall else (.87 if i==0 else .96)
		var offset=bend*(1.9 if i==camp%2 else 1.53)+axis*(1.67 if i==1 else -1.67)
		var p=center+offset*Vector2(width,1.)
		var angle=PI*.5-p.angle_to_point(center)
		var home=g.climate.draw_asset("longhouse",p,size,angle) if hall else g.building("house",p,size,-1,angle,false)
		var skin=home.get_child(0)
		var cloth=skin.material_override.duplicate()
		cloth.set_shader_parameter("banner",Vector3(.99,.88,.66))
		skin.material_override=cloth
		# Known to the weather, so its roof gets snow and rain like every other.
		g.climate.materials["camp%d_%d"%[camp,i]]=cloth
		g.outposts.register(home,p,"hall" if hall else "house",size,angle,-1)
		w.block(p,size*.95)
	g.climate.lamp(center+1.91*bend*Vector2(width,1.),.064,.74)

func setup():
	view=preload("res://omen_view.gd").new(g)
	add_child(view)
	# Occupants of a camp are outside the two armies until recruited.
	# Choose a complete group on dry land clear of the main paths.
	var sites=[g.BASE+Vector2(-5.4,1.3),g.GATES[0]+Vector2(-5.3,1.2),g.GATES[1]+Vector2(4.5,4.7)]
	# The camps lie near blue. A shared map goes without.
	if !w.match_map.is_empty():sites=[]
	if w.profile.get("voyage",false):
		sites=w.profile.camps
		if w.stage_index==3:
			for i in sites.size():_household(sites[i],i)
	# In a free match not in the home yard: builders on their way to the wood
	# would take them in before the player has seen them.
	var yard=7. if w.stage_index<0 else 4.92
	for camp in sites.size():
		var roll=(g.map_seed*41+camp*17)%137*.043
		var best=[]
		var score=INF
		for j in 248:
			var center=sites[camp]+Vector2.from_angle(roll+j*2.39996323)*sqrt(float(j))*.54
			if center.distance_squared_to(sites[camp])>59. or (camp==0 and center.distance_to(g.BASE)<yard):continue
			var h=w.altitude(center)
			if h<.38 or !w.passable(center):continue
			var slope=.0
			for i in 8:
				var q=center+Vector2.from_angle(PI*i*.25)*.96
				slope=maxf(slope,absf(w.altitude(q)-h))
			var grade=1.6*slope+.058*maxf(0.,h-.78)+.0045*sqrt(float(j))
			if grade>=score or !clear(center,.54):continue
			var group=[]
			for i in 3:
				var p=center+Vector2.from_angle(roll+TAU*i/3.)*.67
				if !clear(p,.33) or absf(w.altitude(p)-w.altitude(center))>.48:break
				group.append({"id":camp*3+i+1,"camp":camp,"p":p,"yaw":PI*.5-(center-p).angle(),"state":"free","sink":0})
			if group.size()==3:
				var base=g.BASE if camp==0 else g.GATES[camp-1]
				if w.path(center,base).is_empty():continue
				score=grade
				best=group
				if score<.18:break
		settlers.append_array(best)
	view.camps(settlers)

func clear(p,gap):
	if !w.passable(p) or w.altitude(p)<.33 or p.distance_squared_to(w.VENT)<29.16:return false
	for pair in w.occupied:
		if pair[0].distance_squared_to(p)<pow(pair[1]+gap+.41,2.):return false
	for u in g.units:
		if u.p.distance_squared_to(p)<2.7:return false
	for o in g.climate.woods:
		if o.p.distance_squared_to(p)<1.17:return false
	for s in w.props:
		if s.p.distance_squared_to(p)<.54:return false
	return true

func reserved(p,radius):
	for s in settlers:
		if s.state=="free" and s.p.distance_squared_to(p)<pow(radius+.29,2.):return true
	return false

func beds():
	return (96 if g.testing else g.limit)-g.player_count-g.training.size()-int(g.respawn>0.)

# Settlers never ask for a bed, only for a place among the 96 a village can have.
# Without a bed they live, work and fight like everybody. Nobody new can be
# trained or born until there are beds for all.
const FULL="Your village is full. It can have 96 people at most."
var told_full=-9999
func places():
	return 96-g.player_count-g.training.size()-int(g.respawn>0.)

func homeless():
	return 0 if g.testing else maxi(0,g.player_count+g.training.size()+int(g.respawn>0.)-g.limit)

func roofless(line):
	var n=homeless()
	if !n:return line
	return line+"   /   %s no bed. Build a lodge to train more people."%("1 person has" if n==1 else "%d people have"%n)

func ground(u):
	return u.hp>.0 and !u.ship and !u.garrison and !u.reserved_watch and u.debark<=.0 and !u.ragdoll and u.air<=.0 and u.drown<=.0 and u.role!="echo" and u.home_phase==0

func convertible_fighter(u):
	return g.tribes.is_enemy(g.row,u.team) and !u.hero and u.role in ["guardian","slinger","archer"] and !u.ward and !u.veil and !u.transport and ground(u)

func can_return(u):
	if g.mission and g.mission.truce() and g.mission.is_guide(u):return false
	return u.team==g.row and !u.trance and !u.transport and ground(u)

func valid(id,p):
	if id=="slack":return ""
	var r=g.A.ACTIONS[id].radius
	match id:
		"kinship":
			if places()<=0:return FULL
			for s in settlers:
				if s.state=="free" and w.passable(s.p) and s.p.distance_squared_to(p)<=r*r:return ""
			return "Aim at a camp of free settlers in white."
		"trance":
			for u in g.units:
				if u.p.distance_squared_to(p)<=r*r and convertible_fighter(u):return ""
			return "Target an unprotected enemy fighter on foot."
		"recall":
			for u in g.units:
				if u.p.distance_squared_to(p)<=r*r and can_return(u):return ""
			return "Target your people on land."
		"osprey":
			if !pick_prey(p):return "Mark an exposed enemy on foot."
		"hornets":
			if w.altitude(p)<.0 and !g.fleet:return "Choose a landing on the shore."
	return ""

func field(id,p,span):
	var f={"id":serial,"kind":id,"p":p,"age":0,"life":span}
	serial+=1
	fields.append(f)
	return f

func welcome(s):
	if s.state!="free" or !w.passable(s.p):return false
	var u=g.spawn(s.p,0,false,"hand" if g.expedition else "guardian")
	if u==null:return false
	u.yaw=s.yaw
	g.place_unit(u)
	view.welcome(s,u)
	s.state="joined"
	if !g.fx.hushed:g.fx.casting.grace(g.fx,u,COLORS["kinship"],2)
	return true

# A company can welcome a whole camp at hand-shaking distance. Check land,
# not a projected cursor, and take a snapshot of the existing roster so a
# newly recruited unit cannot chain across multiple camps on the same tick.
func meet_neighbours():
	var room=places()
	if room<=0 and g.tick_count-told_full<400:return
	var visitors=g.units.size()
	var army=g.combat.army if g.combat else null
	if army:army.sync()
	for s in settlers:
		if s.state!="free" or !w.passable(s.p):continue
		var reached=false
		if army and army.near(0,s.p,.9604)<0:continue
		for i in visitors:
			var u=g.units[i]
			if u.team or u.get("mustered",false) or u.p.distance_squared_to(s.p)>.9604:continue
			if u.trance or u.panic or u.transport or !ground(u):continue
			if !w.passable(s.p.lerp(u.p,.5)) or absf(w.altitude(s.p)-w.altitude(u.p))>.83:continue
			reached=true
			break
		if !reached:continue
		if room<=0:
			told_full=g.tick_count
			g.reject(FULL)
			return
		var n=0
		for peer in settlers:
			if peer.camp!=s.camp or peer.state!="free" or peer.p.distance_squared_to(s.p)>2.89:continue
			if !w.passable(peer.p.lerp(s.p,.5)):continue
			if welcome(peer):
				n+=1
				room-=1
			if room<=0:break
		if n:
			g.mixbus.welcome(s.p,"camp",n)
			g.inform(roofless(("A builder joined you" if g.expedition else "A guardian joined you") if n==1 else ("%d builders joined you" if g.expedition else "%d guardians joined you")%n),2.4 if !homeless() else 4.5)
		if room<=0:return

func cast(id,p):
	var r=g.A.ACTIONS[id].radius
	var count=0
	g.mixbus.hero(id,p,.68)
	match id:
		"shove":
			field(id,p,31)
			g.shake.hit(id,p)
			if g.wildlife:count+=g.wildlife.blast(p,r,13.,5.2,id,.95)
			for u in g.units.duplicate():
				if !g.tribes.is_enemy(g.row,u.team) or u.ward or u.ship or u.garrison:continue
				var at=g.bodies.target_point(u)
				if at.distance_squared_to(p)>r*r:continue
				if g.bodies.burst(u,p,5.55,1.18,.69,id):
					g.hurt(u,13.,false,(at-p).normalized(),"magic")
					count+=1
			g.fx.burst(p,COLORS[id],.68,9)
			g.inform("Shockwave   /   Enemies thrown away",1.3)
		"kinship":
			var joined=[]
			g.fx.ritual(p,6,r)
			for s in by_distance(settlers,p,r):
				if places()<=0:break
				if s.state!="free" or !w.passable(s.p):continue
				if welcome(s):
					count+=1
					joined.append(s.p)
			g.fx.kit.cast(id,p,p-g.leader.p if g.leader else Vector2.RIGHT,g.row,null,{"people":joined})
			if count:g.mixbus.welcome(p,"camp",count)
			g.inform(roofless("Call Settlers   /   %d joined your village"%count),2.4 if !homeless() else 4.5)
		"hornets":
			swarm(p,g.row)
			g.inform("Hornets   /   Enemies run away",1.6)
		"trance":
			g.fx.burst(p,COLORS[id],1.18,13)
			for u in by_distance(g.units,p,r):
				if convertible_fighter(u):
					swap(u,g.row)
					count+=1
					if count==2:break
			g.inform("Trance   /   %d fighting for you for 18 seconds"%count,2.2)
		"osprey":
			var f=field(id,p,BIRD)
			if g.shared:f.side=g.row
			f.target=0
			f.dest=p
			f.prey=0
			lock_prey(f,true)
			f.q=f.dest+Vector2.from_angle(f.id*.47)*3.23
			f.h=5.8
			f.yaw=-f.id*.47
			f.pitch=.0
			f.bank=.0
			f.hits=0
			f.start=f.q
			g.fx.burst(f.dest,COLORS[id],.95,9,1.8)
			g.inform("Osprey   /   The bird hunts enemies",1.8)
		"recall":
			var f=field(id,p,HOME)
			if g.shared:f.side=g.row
			f.ids=[]
			for u in by_distance(g.units,p,r):
				if !can_return(u):continue
				stop(u)
				u.home_goal=home_spot(count)
				if u.home_goal==null:
					u.home_goal=u.p
					continue
				u.home_phase=HOME
				u.stun=maxf(u.stun,1.1)
				f.ids.append(u.id)
				count+=1
			g.fx.burst(p,COLORS[id],1.22,18)
			if !view.STAGE_B.handles("recall"):g.fx.ritual(g.tribes.now.home,7,2.89)
			g.inform("Homeward   /   %d brought home"%count,2.)
	return count

func by_distance(list,p,r):
	var found=[]
	for item in list:
		if item.p.distance_squared_to(p)<=r*r:found.append(item)
	found.sort_custom(func(a,b):
		var d=a.p.distance_squared_to(p)
		var e=b.p.distance_squared_to(p)
		return a.id<b.id if d==e else d<e)
	return found

func stop(u):
	g.waypoints.cancel(u)
	g.combat.stop_attack(u)
	g.combat.unpin(u)
	if g.fleet:g.fleet.release(u)
	if g.expedition and u.role=="hand":g.village.clear_job(u)
	if u.hero and g.tribes.led(u.team) and u==g.tribes.tribe(u.team).leader:g.tribes.tribe(u.team).casting.clear(false)
	u.index=0
	u.route=PackedVector2Array()
	u.order=false
	u.speed=.0
	u.goal=u.p
	u.anchor=u.p
	u.moving=false

func swap(u,side):
	stop(u)
	g.chosen.erase(u)
	for party in g.groups.values():party.erase(u)
	u.lit=.0
	u.halo.visible=false
	# Somebody who is borrowed twice still belongs to the first tribe.
	if g.shared:
		var from=int(u.get("home_team",u.team))
		if from==side:u.erase("home_team")
		else:u.home_team=from
		u.trance=TAME if from!=side else 0
	else:
		u.home_team=1
		u.trance=TAME if side==0 else 0
	u.team=side
	u.panic=0
	u.ward=false
	u.veil=false
	u.rally=.0
	u.stun=maxf(.19,u.stun)
	u.reveal=1.35
	g.skin(u.body,preload("res://people.gd").key(u),side)
	g.craft.recolor(u)
	g.fx.burst(u.p,(COLORS.trance if side==0 else g.FIRE) if !g.shared else (COLORS.trance if u.trance else g.tribes.color(side)),.88,10)
	if side==0 or g.shared and u.trance:_tame(u,side)

func _tame(u,side):
	var f=field("trance",u.p,TAME)
	f.owner=u.id
	if g.shared:f.side=side

func home_spot(which):
	for j in 31:
		var q=g.tribes.tribe(g.row).home+Vector2.from_angle(.08+(which+j)*2.39996)*(2.02+.36*((which+j)%5))
		if !w.passable(q) or w.altitude(q)<.16:continue
		var ok=true
		for pair in w.occupied:
			if pair[0].distance_to(q)<pair[1]+.28:
				ok=false
				break
		if !ok:continue
		for v in g.units:
			if (v.home_goal if v.home_phase>0 else v.p).distance_squared_to(q)<.285:
				ok=false
				break
		if ok:return q
	return w.nearest(g.tribes.place(g.row,Vector2(2.05,-1.7)),16)

func journey(u):
	if u.ragdoll or u.drown>.0 or u.ship:
		u.home_phase=0
		view.return_scale(u)
		return
	u.home_phase-=1
	if u.home_phase==HOME/2:
		var dst=u.home_goal
		if dst==null or !w.passable(dst) or w.altitude(dst)<.1:dst=home_spot(u.id)
		if dst!=null:
			u.p=dst
			stop(u)
			g.place_unit(u)
			u.rev=w.revision
			g.fx.burst(dst,COLORS.recall,.62,5)
	view.return_scale(u)

func emergency(c):
	# A balloon forced down at sea still needs a real landing site.
	# Spiral outward in increasing distance, with the same tie order
	# every time. Never move a basket or passenger instantly.
	var fleet=g.fleet
	var closest=null
	for j in 17:
		for i in 12:
			if j==0 and i>0:break
			var q=c.p+Vector2.from_angle(i*TAU/12.+j*.173)*j*.92
			if fleet.dry(q,c.id):
				closest=q
				break
		if closest!=null:break
	if closest==null:
		for hub in ([g.RED,g.BASE,w.CROWN,w.REACH]+g.GATES if w.match_map.is_empty() else w.homes+g.GATES):
			for j in 12:
				var q=hub+Vector2.from_angle(j*2.39996)*(.6+j*.39)
				if closest!=null and q.distance_squared_to(c.p)>=closest.distance_squared_to(c.p):continue
				if fleet.dry(q,c.id):closest=q
	if closest==null:return false
	if !fleet.navigate(c,closest,false):return false
	c.queued=null
	c.action="diverted"
	c.wait_until=g.elapsed+7.5
	g.mixbus.spot("ropes",c.p,.54,.32,c.id)
	return true

# The same swarm for either side. The rival throws it too, see rival_spells.gd.
func swarm(p,side):
	var f=field("hornets",p,224)
	f.side=side
	f.fled=[]
	f.landed=[]
	scatter(f)

# Whoever ran from this swarm has the bees on them for a while, and whoever is
# still inside the ring as well. Many small stings, never one blow.
func sting(f):
	var side=f.get("side",0)
	for u in g.units.duplicate():
		if g.tribes.is_ally(u.team,side) or u.ward or !ground(u) or !(u.id in f.fled):continue
		if u.panic<=PANIC-FOLLOW and u.p.distance_squared_to(f.p)>14.44:continue
		g.fx.burst(u.p,Color("3a2508"),.24,5,.34)
		g.hurt(u,VENOM,false,u.p-f.p,"sting")

func scatter(f):
	var side=f.get("side",0)
	if g.wildlife and g.wildlife.has_method("scare"):g.wildlife.scare(f.p,3.8)
	if g.fleet:
		for c in g.fleet.items:
			if g.tribes.is_ally(c.team,side) or !c.air or c.hp<=0 or c.id in f.landed or c.phase in ["boarding","unloading"]:continue
			if c.dock!=null and c.phase!="moving":continue
			if c.p.distance_squared_to(f.p)<=14.44 and emergency(c):f.landed.append(c.id)
	for u in g.units:
		if g.tribes.is_ally(u.team,side) or u.ward or !ground(u) or u.p.distance_squared_to(f.p)>14.44 or u.id in f.fled:continue
		f.fled.append(u.id)
		var away=(u.p-f.p).angle() if u.p!=f.p else u.id*2.39996
		stop(u)
		# Far away first. Only where nothing else is open they stop sooner.
		for j in 20:
			var k=j%5
			var dir=Vector2.from_angle(away+(.43*ceili(k*.5) if k%2 else -.43*ceili(k*.5)))
			var q=w.nearest(u.p+dir*FLEE[j/5],3)
			if q==null or q.distance_squared_to(f.p)<u.p.distance_squared_to(f.p)+1.4:continue
			if g.order(u,q,true):break
		u.panic=PANIC
		u.reveal=maxf(u.reveal,3.2)
		g.fx.burst(u.p,COLORS.hornets,.35,4)

func prey_ok(u,p,radius=RANGE,wild=false):
	# Hunters from the Raven Stone belong to nobody. They take fighters and
	# builders of either side and leave both Navigators alone.
	# Nobody the story walks with is prey either.
	if wild:return u!=null and !u.hero and !(g.mission and g.mission.is_guest(u)) and !u.ward and !u.veil and !u.get("transport",0) and ground(u) and u.p.distance_squared_to(p)<=radius*radius
	# A red passenger, echo, submerged unit, protected fighter or a
	# fighter already in a tower is never a payable ground target.
	return u!=null and g.tribes.is_enemy(g.row,u.team) and !u.untouchable and !u.ward and !u.veil and !u.get("transport",0) and ground(u) and u.p.distance_squared_to(p)<=radius*radius

func pick_prey(p,radius=RANGE,wild=null):
	var claimed=[]
	if wild:
		for other in fields:
			if other.id!=wild.id and other.get("wild",false):claimed.append(other.target)
	var best=null
	var score=INF
	for u in g.units:
		if !prey_ok(u,p,radius,wild!=null) or u.id in claimed:continue
		# Resolve equal distances the same way after restoring a save.
		var cost=p.distance_squared_to(u.p)
		if best==null or cost<score or (cost==score and u.id<best.id):
			best=u
			score=cost
	return best

func hunt_signal(f,event):
	if g.mixbus.has_method("osprey_dive"):
		g.mixbus.osprey_dive(f.dest,event,f.id*8+floori(f.age/136.))

func lock_prey(f,initial=false):
	# Stay with a marked runner until they fall, escape the wider hunting
	# ground or find cover. Never spread six strikes across six healthy foes.
	var u=g.by_id(f.prey) if f.prey and !initial else null
	var wild=f if f.get("wild",false) else null
	if !prey_ok(u,f.p,CHASE,wild!=null):u=pick_prey(f.p,RANGE,wild)
	if !u and !initial:u=pick_prey(f.p,CHASE,wild)
	f.target=0
	if !u:return null
	f.target=u.id
	f.dest=u.p
	hunt_signal(f,"lock")
	return u

# One hunter leaves the stone for the nearest people nobody else is hunting.
func loose(from,n):
	if fields.size()>40:return null
	var f=field("osprey",from,BIRD)
	f.wild=true
	f.target=0
	f.dest=from
	f.prey=0
	f.start=from
	f.hits=0
	f.pitch=.0
	f.bank=.0
	var u=pick_prey(from,30.,f)
	if u:f.p=u.p
	lock_prey(f,true)
	f.q=from+Vector2.from_angle(n*2.1)*.6
	f.h=2.4
	f.yaw=n*2.1
	return f

func stoop(f,dt):
	# Where it was a tick ago: the bird is drawn between the two, like the body
	# in its claws.
	f.was=[f.q,f.h,f.yaw,f.pitch,f.bank]
	# Six runs on the fixed clock. Acquire immediately, then follow a
	# moving foe out past the cast circle. Try another exposed foe if the
	# first dies, changes side, hides or boards during the approach.
	var t=f.age%136
	var a=float(f.age)*TAU/136.+f.id*.47
	var axis=Vector2.from_angle(a)
	var u=null
	if f.age<=760 and t<=80:
		if t==0:
			u=lock_prey(f)
		elif f.target:
			u=g.by_id(f.target)
			if !prey_ok(u,f.p,CHASE,f.get("wild",false)):
				u=null
				f.target=0
				if t<58:u=lock_prey(f)
		elif t<58 and t%5==0:
			u=lock_prey(f)
		if u:
			f.dest=u.p
			if t==43:hunt_signal(f,"dive")
	elif t==0:
		f.target=0

	var q=f.p+axis*(4.17+.54*sin(2.*a))
	var height=3.56+.26*sin(a*1.41)+2.24*(1.-smoothstep(.0,28.,f.age))+4.5*smoothstep(790.,840.,f.age)
	if t==42:f.start=f.q
	if f.target:
		if t<42:
			q=f.dest+axis*3.23
		elif t<=80:
			var s=(t-42.)/38.
			# Curve into the dive from the tangent of the banking orbit.
			# The horizontal derivative stays positive THROUGH contact.
			var path=f.start-f.dest
			var tangent=Vector2(-path.y,path.x).normalized()
			var drop=s*s*(1.72-.72*s)
			q=f.start.lerp(f.dest,drop)+tangent*(1.41*sin(PI*s)*(1.-.84*s))
			# It comes in higher for somebody it will lift, claws at the shoulders.
			var floor0=.794 if u and u.hero else .76 if u and f.hits%2==1 and _light(f,u) else .588
			height=lerpf(height,floor0,smoothstep(.03,.97,s))
		elif f.get("cargo",0):
			# With a load it flies on and comes round in a wide bend.
			var home=f.q.direction_to(f.dest+axis*3.23)
			var course=rotate_toward(PI*.5-f.yaw,home.angle(),dt*(.55 if !f.dropped else 1.7))
			q=f.q+Vector2.from_angle(course)*(4.9*dt)
		else:
			var s=(t-80.)/55.
			var attack=f.start.direction_to(f.dest)
			if attack==Vector2.ZERO:attack=axis
			var through=f.dest+attack*(3.25*s*(2.-s))
			q=through.lerp(f.dest+axis*3.23,smoothstep(.18,.75,s))
			height=lerpf(f.h if t==81 else (.79 if f.h>.769 else .611),height,smoothstep(.0,.646,s))

	# Cap lateral motion on a retarget, especially across a distant bank.
	# Caps prevent a frozen or defeated target from producing a teleport.
	q=f.q.move_toward(q,dt*(12.8 if f.target and t>=42 and t<=80 else 8.8))
	var motion=q-f.q
	var yaw0=PI*.5-motion.angle() if motion.length_squared()>.000004 else f.yaw
	var diff=angle_difference(f.yaw,yaw0)
	var roll=clampf(diff*1.78,-.89,.89)
	f.bank=move_toward(f.bank,roll,dt*3.24)
	f.yaw=rotate_toward(f.yaw,yaw0,dt*7.9)
	var ground_delta=maxf(.0,w.altitude(q))-maxf(.0,w.altitude(f.q))
	if f.get("cargo",0) and !f.get("dropped",0):
		# Labours up at first and levels off before the claws open.
		var held=float(f.age-f.cargo_at)
		height=maxf(height,f.h+CLIMB*dt*(.4+.6*smoothstep(.0,9.,held))*(1.-smoothstep(HOLD_TICKS-11.,HOLD_TICKS-1.,held)))
	# It opens its feet and glides on, and does not overtake what it dropped.
	var sink=1.6 if f.get("dropped",0) and f.age-f.dropped<40 else 7.21
	var dh=clampf(height-f.h+ground_delta,-sink*dt,6.1*dt)
	# Falling ground does not pull it down on the head of its catch.
	if f.get("cargo",0) and (!f.dropped or f.age-f.dropped<16):dh=maxf(dh,.0)
	var h=maxf(.57,f.h+dh-ground_delta)
	var pitch=-atan2(dh,maxf(.026,motion.length()))
	f.pitch=move_toward(f.pitch,clampf(pitch,-.52 if f.get("cargo",0) else -.815,.994),dt*5.68)
	if t==80 and u and u.p.distance_squared_to(q)<.3025 and h<1.17:
		f.hits+=1
		f.prey=u.id
		# An oncoming runner can cross the launch line mid-dive. Use
		# the actual approach at the talons for flinch and fly-through.
		# Reuse the saved start point as the recovery bearing.
		var heading=motion.normalized()
		if heading==Vector2.ZERO:heading=Vector2(sin(f.yaw),cos(f.yaw))
		f.start=f.dest-heading*2.52
		g.mixbus.spot("stoop",u.p,.64,.28,f.id)
		g.combat.stop_attack(u)
		u.stun=maxf(.46 if u.hero else .87,u.stun)
		u.reveal=maxf(u.reveal,1.08)
		if f.hits%2==0 and _light(f,u) and _seize(f,u,heading):pass
		else:g.hurt(u,TALON_DAMAGE,false,heading,"stoop")
	elif t==80:
		# No hit, flash or paid contact cue on an empty patch of ground.
		f.target=0
	f.q=q
	f.h=h
	if f.get("cargo",0):_carry(f,motion/dt)

# Every second strike the talons hold. The bird climbs with its catch, lets go
# high up, and nobody survives the fall. The body is the ordinary one of a
# throw: it hangs by the shoulders in the claws and tumbles when they open.
const HOLD_TICKS=40
const CLIMB=5.6
func _light(f,u)->bool:
	return !f.get("wild",false) and !u.hero and !u.ward and !(g.mission and g.mission.is_guest(u))

func _seize(f,u,heading)->bool:
	if !g.bodies.launch(u,heading*2.,.6,1.,"osprey"):return false
	f.cargo=u.id
	f.cargo_at=f.age
	f.dropped=0
	return true

func _carry(f,speed):
	var u=g.by_id(f.cargo)
	if u==null or u.hp<=.0:
		# Shot dead in the claws: they open as they do for a drop.
		if !f.dropped:f.dropped=f.age
		elif f.age-f.dropped>12:f.cargo=0
		return
	var held=f.age-f.cargo_at
	if !f.dropped:
		if held>=HOLD_TICKS or u.air<=.0 and held>2:
			f.dropped=f.age
			g.bodies.let_go(u,speed.limit_length(5.5),-.7)
			return
		u.p=f.q
		u.gust=Vector2.ZERO
		u.air=1.
		u.fall_speed=.0
		u.fall_gravity=.0
		u.flight_height=maxf(.05,f.h-.75)
		var b=g.bodies.active.get(u.id)
		if b:
			var feet=Osprey.talons(w,f.q,f.h,f.yaw,f.pitch,f.bank,b.half_width())
			b.hold(feet[0],feet[1],held,speed.limit_length(5.5))
		u.air_y=maxf(.0,w.altitude(u.p))+u.flight_height
	# The last catch of a bird is lost with it, even a moment above the ground.
	elif u.air<=.0 or held>240 or f.age>=f.life:
		f.cargo=0
		if u.air<=.0 and !g.bodies.soaked(u.p):g.bodies.fragments.dust(u.p,.34)
		g.hurt(u,maxf(1000.,u.hp+1.),true,speed.limit_length(1.5),"fall")

# A settler is independent until a visit or Kinship. Don't put temporary actors into
# the roster or charge an army a death. Choose an escape lane from actual
# wave fronts only. This must also work during a restore with no view.
func incoming(s,dt):
	var escape=null
	var nearest=INF
	for z in g.rites.zones:
		if z.id!="tsunami":continue
		var b=g.rites.breaker
		var rel=s.p-z.p
		var x=z.dir.dot(rel)
		var y=z.dir.cross(rel)
		if absf(y)>z.r+.4 or x<-.83 or x>4.5:continue
		var k=b.contact(z,s.p)
		if k>.0:
			var key="settler_"+str(s.id)
			if z.hits.has(key):continue
			z.hits[key]=true
			var speed=b.velocity(z,y,6.3*k)
			view.swept(s,speed,1.16*k,.81)
			g.mixbus.spot("fallen",s.p,.31,.51,-s.id)
			g.contact(s.p,"wave",speed,1.,.04)
			g.shake.hit("wash",s.p,.89)
			s.state="lost"
			return
		if x<.61 or x>z.travel-z.travelled+.62 or x>=nearest:continue
		if w.altitude(s.p)>=b.CUTOFF or b.strength(z,y)<=.0:continue
		var side=signf(y)
		if is_zero_approx(side):side=1. if s.id%2 else -1.
		escape=(z.dir*.61+Vector2(-z.dir.y,z.dir.x)*side).normalized()
		nearest=x
	if escape==null:return
	for turn in [.0,.49,-.49]:
		var dir=escape.rotated(turn)
		var p=s.p+dir*(1.46*dt)
		if !w.passable(p) or w.altitude(p)<.12:continue
		var clash=false
		for other in settlers:
			if other.id!=s.id and other.state=="free" and p.distance_squared_to(other.p)<.245:
				clash=true
				break
		if clash:continue
		var heading=PI*.5-dir.angle()
		s.yaw=rotate_toward(s.yaw,heading,dt*12.5)
		if absf(angle_difference(s.yaw,heading))<.64:s.p=p
		return

# A wolf got through to somebody who belongs to nobody. The third bite kills.
func bitten(s,dir):
	s.bites=int(s.get("bites",0))+1
	g.mixbus.wound(s.p,-s.id,"bite")
	g.contact(s.p,"bite",dir,.92,.3)
	if s.bites<3:return
	s.state="lost"
	view.swept(s,dir*1.6,.35,.5)
	g.mixbus.spot("fallen",s.p,.31,.51,-s.id)

func step(dt):
	for s in settlers:
		if s.state=="free" and w.altitude(s.p)<-.06:
			s.state="sinking"
			g.bodies.splash(s.p)
			view.submerge(s)
		if s.state=="free" and !g.rites.zones.is_empty():incoming(s,dt)
		if s.state=="sinking":
			s.sink+=1
			if s.sink>=56:s.state="lost"
	if g.tick_count%4==0:meet_neighbours()
	for f in fields.duplicate():
		f.age+=1
		if g.shared:g.tribes.act(f.get("side",0)) # the power goes on for the tribe that cast it
		match f.kind:
			"hornets":
				if f.age%9==0 and f.age<202:scatter(f)
				if f.age%STING==0:sting(f)
				g.mixbus.follow("hive",f.p,smoothstep(.0,18.,f.age)*(1.-smoothstep(156.,224.,f.age)),f.id)
			"osprey":stoop(f,dt)
			"trance":
				var u=g.by_id(f.owner)
				if u==null or !u.trance:f.age=f.life
				else:
					u.trance=maxi(0,f.life-f.age)
					if !u.trance:swap(u,g.tribes.root(u) if g.shared else 1)
			"recall":
				for id in f.ids:
					var u=g.by_id(id)
					if u and u.home_phase:journey(u)
		if f.age>=f.life:
			fields.erase(f)
			view.retire(f.id)
	if g.shared:g.tribes.act(0)

func render():
	view.draw(settlers,fields)

func pack():
	return {"version":1,"serial":serial,"settlers":settlers.duplicate(true),"fields":fields.duplicate(true)}

func restore(data):
	view.reset()
	if data.get("version",0)==1:
		serial=data.serial
		settlers=data.settlers.duplicate(true)
		fields=data.fields.duplicate(true)
	view.camps(settlers)
	for u in g.units:
		if u.home_phase:view.return_scale(u)
	render()
