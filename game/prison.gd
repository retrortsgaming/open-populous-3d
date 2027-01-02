extends RefCounted

# How a prison works, for both of them: the cages of mission 8
# (kinds/moorings.gd) and the pen of the long match (cells.gd). A ring of
# stakes nobody can pass, one gate with a bar across it, three people at the
# gate for eight seconds. The bar drops, the door swings in, and everybody
# walks out through the doorway, one behind the other. The empty ring stands a
# little longer and then sinks. Until it is gone its ground stays closed.
#
# A pen here is plain data: c the middle, f the way the gate looks (metres,
# x east, y south), m chart steps per metre, g metres to the gate, wall metres
# nobody's feet get closer than, r the radius of the closed cells. more, if it
# is there: what stands beside the ring, as [local place, metres to keep off].
# side, if it is there: 1 or -1, the side the freed people leave to.
const People=preload("res://people.gd")
const HZ=40
const NEED=3
# Ticks after the lock gives.
const DROP=22       # the bar falls that long, once it is out of its rope
const SWING=[30,76] # the door opens
const FIRST=68      # the first one starts to walk
const GAP=30
const STAND=3*HZ    # the empty prison
const SINK=100
const PACE=1.02     # metres a second on the way out
const LANE=.035     # the open door leans on the left post, so they keep right
const HALF=.225     # half the doorway
const BAR=[.0,-.39,.39] # where the three stand at the bar, the second at its rope
const Clips=preload("res://gate_clips.gd")

static func metric(w,p)->Vector2:
	return Vector2(1./maxf(.44,cos(p.y/w.R)),1.)

static func pen(w,c:Vector2,f:Vector2,gate:float,wall:float,r:float)->Dictionary:
	return {"c":c,"f":f,"m":metric(w,c),"g":gate,"wall":wall,"r":r}

# x to the right of somebody who looks out of the gate's face from the front, y out of the gate.
static func at(pen,x:float,y:float)->Vector2:
	var f:Vector2=pen.f
	return pen.c+Vector2(f.y*x+f.x*y,-f.x*x+f.y*y)*pen.m

static func local(pen,p:Vector2)->Vector2:
	var d:Vector2=(p-pen.c)/pen.m
	var f:Vector2=pen.f
	return Vector2(d.x*f.y-d.y*f.x,d.dot(f))

# Closed cells form a circle on the chart. Far from the equator a metre is
# more of them to the east and west, so two more circles make up for it.
static func plots(pen)->Array:
	var list=[pen.c]
	var more:float=(pen.m.x-1.)*pen.r
	if more>.06:
		list.append(pen.c+Vector2(more,.0))
		list.append(pen.c-Vector2(more,.0))
	return list

static func shut(w,pen):
	var missing=[]
	for p in plots(pen):
		var there=false
		for pair in w.occupied.duplicate():
			if pair[0]!=p:continue
			if is_equal_approx(pair[1],pen.r):there=true
			else:w.unblock(p)
		if !there:missing.append(p)
	for p in missing:w.block(p,pen.r)

static func clear(w,pen):
	for p in plots(pen):w.unblock(p)

# Where the gate looks: level, open ground in front of it, best to the south,
# where the camera stands when a match begins, and not away from `to`.
static func face(w,c:Vector2,gate:float,wall:float,to:Vector2)->Vector2:
	var best=Vector2.DOWN
	var value=INF
	var h=w.altitude(c)
	for k in 16:
		var f=Vector2.DOWN.rotated((k+1)/2*(TAU/16.)*(1. if k%2 else -1.))
		var row={"c":c,"f":f,"m":metric(w,c),"g":gate,"wall":wall,"r":wall}
		var cost=.9*(1.-f.y)+.35*(1.-f.dot(to))
		for x in [-1.,-.5,.0,.5,1.]:
			for y in [.05,.6,1.2,1.8]:
				var p=at(row,x,wall+y)
				if !w.passable(p) or w.altitude(p)<.12:cost+=1.4 if y<1. else .7
				cost+=.5*absf(w.altitude(p)-h)
		if cost<value-.0001:
			value=cost
			best=f
	return best.snapped(Vector2(.0001,.0001)).normalized()

# --- people at the gate -----------------------------------------------------------

static func free_hand(u)->bool:
	return u.hp>.0 and !u.ship and !u.garrison and !u.reserved_watch and u.role!="echo" and u.air<=.0 and !u.ragdoll and u.debark<=.0 and u.drown<=.0 and !u.home_phase and !u.panic and !u.get("egress")

static func at_gate(pen,u)->bool:
	var q=local(pen,u.p)
	return absf(q.x)<.95 and q.y>pen.wall-.2 and q.y<pen.wall+.8

static func idle(u)->bool:
	return !u.moving and u.index>=u.route.size() and !u.foe and u.stun<=.0

# One of the three places at the bar, near enough to lay hands on it. The
# walking grid may call such a place closed: hold_off() gives leave to stand.
static func bar(pen,k:int)->Vector2:
	return at(pen,BAR[k],pen.wall+.015)

# Places in front of the gate, the three at the bar first. The others stand
# behind them on both sides and leave the way out free.
static func seats(w,pen,n:int)->Array:
	var list=[]
	for k in 3:list.append(bar(pen,k))
	for row in 6:
		for k in 8:
			if list.size()>=n:return list
			var x=(.95+.62*(k>>1))*(1. if k%2 else -1.)
			_seat(w,pen,Vector2(x,pen.wall+.435+.62*row),list)
	return list

static func _seat(w,pen,q:Vector2,list):
	for j in 5:
		var p=at(pen,q.x,q.y+.1*j)
		if !w.passable(p) or w.altitude(p)<.1:continue
		if list.any(func(o):return o.distance_to(p)<.42):return
		list.append(p)
		return

# Everybody in `people` goes to the gate. Returns how many found a way.
static func gather(g,pen,people:Array)->int:
	var places=seats(g.world,pen,maxi(NEED,people.size()))
	var sent=0
	# The nearest one takes the nearest place at the bar.
	var left=people.duplicate()
	for q in places:
		if left.is_empty():break
		left.sort_custom(func(a,b):
			var d=a.p.distance_squared_to(q)
			var e=b.p.distance_squared_to(q)
			return a.id<b.id if d==e else d<e)
		if step_to(g,left[0],q):sent+=1
		left.pop_front()
	return sent

static func step_to(g,u,q:Vector2)->bool:
	var w=g.world
	var p=q
	if !w.passable(q):
		p=w.nearest(q,3)
		if p==null:return false
	if !g.order(u,p,u.role in ["hand","turncoat"]):return false
	if p!=q:u.route.append(q)
	u.goal=q
	u.anchor=q
	return true

static func _claimed(g,u,q:Vector2)->bool:
	return g.units.any(func(o):return o!=u and o.hp>.0 and !o.ship and !o.garrison and o.goal.distance_squared_to(q)<.09)

# People who came close but not to the gate walk up to the bar by themselves,
# as many as it takes. `have` stand there already.
static func lead(g,pen,idlers:Array,have:int,need:int):
	for u in idlers:
		if have>=need:return
		var best=null
		for k in 3:
			var q=bar(pen,k)
			if _claimed(g,u,q):continue
			if best==null or u.p.distance_squared_to(q)<u.p.distance_squared_to(best):best=q
		if best==null:return
		if step_to(g,u,best):have+=1

# The beat of the work, 0 to BEAT: all of them pull together. left: ticks until
# the lock gives. The pace is stretched a little, so that it gives at the
# height of a pull. state: {} at first, kept by the caller, never saved.
static func beat(state:Dictionary,left:float):
	var now:float=state.get("at",.0)
	var to=fposmod(Clips.PEAK-now,Clips.BEAT)
	var n=maxf(.0,roundf((left-to)/Clips.BEAT))
	state.rate=clampf((to+n*Clips.BEAT)/maxf(left,1.),.6,1.7)
	state.hit=now<Clips.DOWN and now+state.rate>=Clips.DOWN
	state.at=fposmod(now+state.rate,Clips.BEAT)

# The same between two ticks, for the picture.
static func beat_now(state:Dictionary,more:float)->float:
	return fposmod(state.get("at",.0)+more*state.get("rate",1.),float(Clips.BEAT))

# Every tick while the lock is worked on. Hands on the bar, all facing it, one
# pull after the other. An axe swings at the rope instead, in the same time.
static func labour(g,pen,crew:Array,state:Dictionary):
	var now:float=state.at
	var w=g.world
	var tick:int=g.tick_count
	if !state.has("tried"):state.tried={}
	var free=[bar(pen,0),bar(pen,1),bar(pen,2)]
	var ground:float=w.altitude(at(pen,.0,pen.g))
	for u in crew.slice(0,3):
		if u==null or u.hp<=.0 or u.moving or u.ragdoll:continue
		# The nearest free place at the bar is theirs.
		var best=0
		for k in free.size():
			if u.p.distance_squared_to(free[k])<u.p.distance_squared_to(free[best]):best=k
		var q:Vector2=free[best]
		free.remove_at(best)
		if ((u.p-q)/pen.m).length()>.25 and state.tried.get(u.id,-999)+160<tick:
			state.tried[u.id]=tick
			if step_to(g,u,q):continue
		else:_plant(g,u,q)
		var d:Vector2=(at(pen,.0,.0)-at(pen,.0,1.))/pen.m
		u.yaw=rotate_toward(u.yaw,PI*.5-d.angle(),.2)
		if u.hero:continue
		var label=u.anim.current_animation
		if u.role=="hand":
			if now<state.rate and u.anim.has_animation("hew"):u.anim.play("hew",.116,state.rate)
			if u.anim.current_animation=="hew":u.cast=.16
			continue
		if u.attack_style not in ["guardian","archer"]:continue
		u.cast=.16
		if u.attack_style=="archer":
			# Both hands are needed: the bow goes on the back.
			if !state.has("bows"):state.bows={}
			state.bows[u.id]=tick
			if !u.grip.carried:u.grip.carried=true
		var clip=Clips.fit(ground-w.altitude(u.p))
		if label!=clip:
			u.anim.play(clip,.18,state.rate)
			u.anim.seek(now*.025,false)
		else:
			u.anim.play(clip,-1.,state.rate)
			if absf(angle_difference(u.anim.current_animation_position*40./Clips.BEAT*TAU,now/Clips.BEAT*TAU))>.35:u.anim.seek(now*.025,false)

# They work shoulder to shoulder at q, closer than people stand otherwise: what
# their neighbours pushed them since the last tick is taken back.
static func _plant(g,u,q:Vector2):
	var tick:int=g.tick_count
	var last:int=u.get("pull",-9)
	if last==tick or u.p.distance_squared_to(q)>.09:return
	var p:Vector2=(u.pull_at if last==tick-1 else u.p).move_toward(q,.008)
	u.pull=tick
	u.pull_at=p
	if u.p==p:return
	u.p=p
	g.place_unit(u)

# Whoever does not pull any more has their bow back in the hand.
static func lay_off(g,state:Dictionary):
	if !state.has("bows"):return
	for id in state.bows.keys():
		if state.bows[id]>=g.tick_count-1:continue
		var u=g.by_id(id)
		if u and !u.ship and u.get("grip"):u.grip.carried=false
		state.bows.erase(id)
	if state.bows.is_empty():state.erase("bows")

# The lock gives: hands off, two short steps back.
static func let_go(g,pen):
	for u in _crowd(g,pen):
		if u.hero or u.moving or u.cast<=.0 or !at_gate(pen,u) or !(u.anim.current_animation=="hew" or u.anim.current_animation.begins_with("heave")):continue
		u.anim.play("recoil",.09)
		u.cast=.60

# t: ticks since then.
static func step_back(g,pen,t:int):
	if t<1 or t>Clips.LONG:return
	var far=Clips.BACK*(Clips.slid(t)-Clips.slid(t-1))
	if far<=.0:return
	for u in _crowd(g,pen):
		if u.moving or u.anim.current_animation!="recoil":continue
		var q=local(pen,u.p)
		u.p=at(pen,q.x,q.y+far)
		u.goal=u.p
		u.anchor=u.p
		g.place_unit(u)

static func _crowd(g,pen)->Array:
	return g.units.filter(func(u):return absf(u.p.y-pen.c.y)<5. and absf(u.p.x-pen.c.x)<7. and free_hand(u))

# Whoever stands in the way out goes aside, to the side the freed people do not
# take if there is room.
static func make_way(g,pen):
	var w=g.world
	var side:float=pen.get("side",1.)
	for u in _crowd(g,pen):
		# Not the freed crew: they are on their way to the boats.
		if u.cast>.05 or u.get("mustered",false):continue
		var q=local(pen,u.p if idle(u) else u.goal)
		var x=q.x*side
		if x<-.80 or x>1.15 or q.y<pen.g or q.y>pen.wall+(1.7 if x<.8 else 1.):continue
		for off in [Vector2(-1.2,.4),Vector2(-1.25,1.),Vector2(-1.85,.55),Vector2(-1.8,1.2),Vector2(-2.4,.8),Vector2(2.3,.9),Vector2(2.9,.6),Vector2(2.6,1.5),Vector2(-1.2,1.9)]:
			var p=at(pen,off.x*side,pen.wall+off.y)
			if !w.passable(p) or w.altitude(p)<.1 or !_vacant(g,p,u):continue
			if step_to(g,u,p):break

static func _vacant(g,p,u,gap=.46)->bool:
	for o in g.units:
		if o==u or o.hp<=.0 or o.ship or o.garrison:continue
		if o.p.distance_squared_to(p)<gap*gap or o.goal.distance_squared_to(p)<gap*gap:return false
	return true

# --- the way out ------------------------------------------------------------------

# The last place on the way: the first open ground in front of the gate.
static func doorstep(w,pen)->Vector2:
	for j in 16:
		var p=at(pen,LANE,pen.wall+.1+.08*j)
		if w.passable(p) and w.altitude(p)>=.1:return p
	var q=w.nearest(at(pen,LANE,pen.wall+.4),6)
	return q if q!=null else at(pen,LANE,pen.wall+.4)

# u starts inside at `from` and is out after `wait` ticks and the walk. Uses
# the way recruits leave a house (muster_flag.gd), with a road of its own.
# own: they wear their colours already.
static func send_out(g,pen,u,from:Vector2,wait:int,own=false):
	var out=doorstep(g.world,pen)
	var way=[from,at(pen,LANE,pen.g-.75),at(pen,LANE,pen.g+.12),out]
	# Round the end of the open door.
	var q=local(pen,from)
	if q.x<-.15 and q.y>pen.g-.62:way.insert(1,at(pen,minf(q.x,-.42),pen.g-.78))
	elif absf(q.x-LANE)<.12 and q.y>pen.g-.75:way[1]=from.lerp(way[2],.5)
	var long=.0
	var door=.0
	for i in way.size()-1:
		long+=((way[i+1]-way[i])/pen.m).length()
		if i==way.size()-3:door=long
	var total=clampi(roundi(long*HZ/PACE),8,390)
	var there=clampi(roundi(door*HZ/PACE),1,total)
	if own:
		# Not into the back of somebody who is in the doorway just then.
		for k in 40:
			if !g.units.any(func(o):return o!=u and o.get("egress",{}).has("way") and o.egress.way[-1].distance_to(out)<.02 and absf(o.egress.door-o.egress.tick-there-wait)<24):break
			wait+=6
	u.egress={"id":0,"from":way[0],"to":way[-1],"total":total,"tick":-wait,"way":way,"door":there}
	if own:u.egress.own=true
	u.p=from
	u.goal=out
	u.anchor=out
	u.goal_home=out
	u.leash=out
	u.route=PackedVector2Array()
	u.index=0
	u.speed=.0
	u.moving=false
	if !own:
		g.craft.recolor(u)
		dress(g,u)
	g.place_unit(u)
	return wait+total

# d metres along the way, its corners rounded.
static func along(way,share:float)->Vector2:
	var long=.0
	for i in range(1,way.size()):long+=way[i-1].distance_to(way[i])
	var d=clampf(share,.0,1.)*long
	var soft=minf(.2,minf(d,long-d))
	return (_on(way,d-soft)+_on(way,d-soft*.5)+_on(way,d)+_on(way,d+soft*.5)+_on(way,d+soft))/5.

static func _on(way,d:float)->Vector2:
	for i in range(1,way.size()):
		var leg=way[i-1].distance_to(way[i])
		if d<=leg:return way[i-1].lerp(way[i],clampf(d/maxf(leg,.0001),.0,1.))
		d-=leg
	return way[-1]

static func valid_way(step)->bool:
	if step.has("road"):return load("res://arrivals_gate.gd").valid_road(step)
	const F=preload("res://save_omens.gd")
	if step.size()!=(8 if step.has("own") else 7) or !(step.get("own",true) is bool):return false
	if !F.integer(step.get("id"),0,0) or !(step.get("way") is Array) or step.way.size() not in [4,5]:return false
	if !F.integer(step.get("total"),8,390) or !F.integer(step.get("tick"),-1200,step.total-1) or !F.integer(step.get("door"),1,step.total):return false
	for p in step.way:
		if !F.point(p) or p.distance_squared_to(step.way[0])>64.:return false
	return step.get("from")==step.way[0] and step.get("to")==step.way[-1]

# Until the doorway they wear the pale shirt of somebody who belongs to nobody,
# and carry nothing: a prisoner has no bow and no axe. In the doorway a light
# goes up, the shirt takes on the colour of our people under it, and there is
# the headband and what this person works or fights with.
const TURN=[-16,6] # ticks round the doorway in which that happens
# form: whose body wears it, "guard" for the men (people.gd).
static func linen(g,side:int,form="guard"):
	var id="linen"+("" if form=="guard" else form)+str(side)
	if !g.mats.has(id):
		var mat=g.mats[form+str(side)].duplicate()
		mat.next_pass=null
		mat.set_shader_parameter("banner",Vector3(.92,.74,.43))
		g.mats[id]=mat
	return g.mats[id]

static func shirt(g,u):
	var form=People.key(u)
	if form!="guard" and !g.mats.has(form+str(u.team)):People.paint(g,u.body,form,u.team)
	return linen(g,u.team,form)

static func dress(g,u):
	var step=u.egress
	if step.has("own") or !is_instance_valid(u.body) or !g.mats.has("guard"+str(u.team)):return
	var k=clampf((step.tick-step.door-TURN[0])/float(TURN[1]-TURN[0]),.0,1.)
	if k<=.0 and step.tick!=step.door+TURN[0]-7 and u.body.material_override==shirt(g,u):return
	if step.tick==step.door+TURN[0]-7 and !g.fx.hushed:g.fx.casting.grace(g.fx,u,Color("ffdc6b"),2)
	if k>=1.:
		joined(g,u)
		return
	u.body.material_override=shirt(g,u)
	u.body.set_instance_shader_parameter("pale",1.-smoothstep(.0,1.,k))
	_carry(u,smoothstep(.25,1.,k))

# What hangs on the skeleton besides the body, shown by so much.
static func _carry(u,share:float):
	for item in u.body.get_parent().get_children():
		if !(item is Node3D) or item==u.body:continue
		if share>=1.:
			if !item.has_meta("bare"):continue
			item.visible=item.get_meta("bare")
			item.remove_meta("bare")
		else:
			if !item.has_meta("bare"):item.set_meta("bare",item.visible)
			item.visible=item.get_meta("bare") and share>.0
		for m in [item]+item.find_children("*","GeometryInstance3D",true,false):
			if m is GeometryInstance3D:m.transparency=1.-share

static func joined(g,u):
	if u.egress.has("own") or !is_instance_valid(u.body):return
	if u.body.material_override!=shirt(g,u):return
	People.paint(g,u.body,People.key(u),u.team)
	g.craft.recolor(u)
	u.body.set_instance_shader_parameter("pale",1.)
	_carry(u,1.)

# Where somebody goes who has just come out: not back into the way.
static func spread(g,pen,u):
	var w=g.world
	var side:float=pen.get("side",1.)
	for row in 3:
		for x in [1.2,1.85,2.5,3.1]:
			var p=at(pen,x*side,pen.wall+.6+.62*row)
			if !w.passable(p) or w.altitude(p)<.12 or !_vacant(g,p,u,.5):continue
			if g.order(u,p,true):
				u.anchor=u.goal
				return true
	return false

# What pointing at a prison says, or [] when there is none under p.
static func sign_at(g,p)->Array:
	if p==null:return []
	var row=null
	if g.get("worship"):row=g.worship.cells.near(p,.35)
	if row==null:
		var job=g.mission.scene_job() if g.get("mission") and g.mission.has_method("scene_job") else null
		var i=job.prison_at(p) if job!=null and job.has_method("prison_at") else -1
		if i<0:return []
		return [NAME,HELP if job.WORK[i]==8*HZ else ROCK%(job.WORK[i]/HZ)]
	elif !row.holder:return [NAME,"Your people hold these prisoners."]
	return [NAME,HELP]
const NAME="Prison"
const HELP="Free the prisoners and they join you. Beat the guards,\nthen keep 3 people at the gate for 8 seconds."
const ROCK="Free the prisoners and they join you. Beat the guards, then keep\n3 people at the gate for %d seconds, or cast Earthquake on it."

# --- nobody through the stakes ------------------------------------------------------

# Called every tick while the ring stands. The people near it are looked up
# four times less often. Whoever would step into the wood is led round it.
# since: ticks after the lock gave, or -1. until: how long people may still be
# sent out. Returns the tick after the lock gave at which the last of those
# who were found inside is out, or 0.
static func hold_off(g,pen,cache:Dictionary,since:int,until:int)->int:
	var last=0
	var tick:int=g.tick_count
	var wall:float=pen.wall
	for u in _near(g,pen,cache,wall+.7):
		if !_afoot(u):continue
		for thing in pen.get("more",[]):
			var q=local(pen,u.p)-thing[0]
			if q.length_squared()>=thing[1]*thing[1]:continue
			# A little to the side as well, so nobody walks against it for ever.
			q=(q.normalized() if q.length_squared()>.0001 else Vector2.DOWN).rotated(.06)*thing[1]+thing[0]
			_shift(g,u,at(pen,q.x,q.y),pen)
		var d:Vector2=(u.p-pen.c)/pen.m
		var r=d.length()
		if r<pen.g:
			# Inside: a prisoner who was knocked over on the way out, or somebody
			# a blast threw in. The stakes hold them as well, the gate lets them out.
			if since>=0 and since<until:
				var wait=maxi(0,SWING[1]-6-since)+ceili(u.stun*HZ)
				last=maxi(last,since+send_out(g,pen,u,u.p,wait,true))
				if !u.get("mustered",false):spread(g,pen,u)
				continue
			u.yard=tick
			if u.index<u.route.size():
				u.route=PackedVector2Array()
				u.index=0
			if r>pen.g-.26:_shift(g,u,pen.c+d*(pen.g-.26)/r*pen.m,pen)
			continue
		if u.index<u.route.size():
			# A turn of the road that lies too close is moved out as well.
			var e:Vector2=(u.route[u.index]-pen.c)/pen.m
			if e.length_squared()<wall*wall and e.length_squared()>.01:
				var turn:Vector2=pen.c+e.normalized()*(wall+.004)*pen.m
				if u.index==u.route.size()-1:u.goal=turn
				u.route[u.index]=turn
		var q=local(pen,u.p)
		# The three at the bar may stand closer than the walking grid allows.
		if absf(q.x)<.9 and q.y>.0 and q.y<wall+.6:
			u.yard=tick
			# Whoever has come to a place at the bar is not crowded out of it again.
			if since<0 and idle(u) and range(3).any(func(k):return u.goal.distance_squared_to(bar(pen,k))<.0004):
				_plant(g,u,u.goal)
		if r<wall:_shift(g,u,pen.c+d.normalized()*wall*pen.m,pen)
	return last

static func _near(g,pen,cache:Dictionary,far:float)->Array:
	if !cache.has("near") or g.tick_count%4==0:
		var list=[]
		var x:float=far*pen.m.x
		var c:Vector2=pen.c
		for u in g.units:
			var p:Vector2=u.p
			if absf(p.y-c.y)<far and absf(p.x-c.x)<x:list.append(u)
		cache.near=list
	return cache.near

static func _afoot(u)->bool:
	return u.hp>.0 and !u.ship and !u.garrison and u.air<=.0 and !u.ragdoll and !u.get("egress") and u.debark<=.0

# A walker is stopped at once, somebody who gets up in the wood moves out of it
# step by step.
static func _shift(g,u,to:Vector2,pen):
	var d:Vector2=(to-u.p)/pen.m
	u.p=to if d.length()<.07 else u.p+d.normalized()*.05*pen.m
	g.place_unit(u)

# What an Earthquake leaves standing: the gate, the lamp and the stakes behind
# it. Nobody walks through that either, until it is gone. span: [a, b, metres].
static func ruin_plots(pen)->Array:
	return [.0,.33,.66,1.].map(func(t):
		var q=pen.span[0].lerp(pen.span[1],t)
		return at(pen,q.x,q.y))

static func hold_ruin(g,pen,cache:Dictionary):
	var a:Vector2=pen.span[0]
	var b:Vector2=pen.span[1]
	for u in _near(g,pen,cache,pen.wall+.7):
		if !_afoot(u):continue
		var q=local(pen,u.p)
		var c=Geometry2D.get_closest_point_to_segment(q,a,b)
		var d=q-c
		if d.length()>=pen.span[2]:continue
		d=(d.normalized() if d.length_squared()>.0001 else Vector2.DOWN).rotated(.05)*pen.span[2]+c
		_shift(g,u,at(pen,d.x,d.y),pen)
