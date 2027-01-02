extends RefCounted

# Workers with nothing to do. Half a minute on their feet without an order and a
# hand finds work by itself, wherever it was left: first a building site without
# enough hands, then a damaged building, else a tree near home, one tree each and
# one worker a second. Only with nothing left to do they sit down by a fire or
# kneel before the hearth. A new site without anybody does not wait that long.
# Any order ends it at once, and soldiers stay where they were put.
#
# In the camp of a mission everything stays as it was written: a full store stops
# the cutters, and some rest by the fire, where the story counts on them.
#
# What counts is kept on the person and saved with it:
#   idle      steps they have stood about
#   own_work  they found their work by themselves and keep away from enemies
#   flagged   the place by the rally flag they were sent to, no order of its own
# Who rests right now is not saved: they simply look for work again.
const HZ=40
const WAIT=30*HZ
const AGAIN=8*HZ # nothing to do anywhere: the next look
const CALL=3*HZ # standing that long is enough for a site without anybody
const NEAR=18. # as far as an empty site calls them
const SAFE=9. # no work with an enemy this close
const REST=50*HZ
const CAMP=12. # the main camp round the hearth
const SEATS=6
# A full store calls no more cutters (village.gd CAP). Who would only stand about
# brings in more all the same, but not in a mission. At 900 a whole village stood
# idle for the second half of a long match: this is as good as no end.
const STORE=9999
const WORD="Your workers found work by themselves."
const Hands=preload("res://watchfire.gd").WarmHands
var g
var w
var resting={} # unit id -> {kind,spot,face,until}
var gestures={}
var word=false # still to be said on this PC, once nothing else is

func _init(game):
	g=game
	w=game.world

# The computers of a shared match have plans of their own for their people.
func computer(row)->bool:return g.bots!=null and g.bots.leads(row)

# No part of a story, a prayer, a patrol or a fight, and nothing in hand.
func spare(u)->bool:
	if !g.tribes.led(u.team) or u.role!="hand" or !g.village.accepts_work(u):return false
	if u.garrison or u.reserved_watch or u.kneel or u.foe or u.stun>.0 or u.delay>.0 or u.cast>.0:return false
	if !u.chain.is_empty() or u.get("vow_on",false) or u.get("egress") or u.get("mustered",false) or u.get("trance",.0):return false
	if u.has("stay") and u.p.distance_squared_to(u.stay)<2.:return false
	return u.task==""

# Standing about: free, and nowhere to go.
func loose(u)->bool:
	return spare(u) and u.index>=u.route.size() and (at_home(u) or !computer(u.team))

func at_home(u)->bool:return u.p.distance_squared_to(hearth(u))<CAMP*CAMP

func hearth(u)->Vector2:return g.tribes.tribe(u.team).home

# Sent to the rally flag like every recruit. Any order of the player gives them
# another goal, and then this is over.
func by_flag(u)->bool:
	return u.has("flagged") and !u.auto_work and u.goal==u.flagged and !u.has("stay") and spare(u)

# A place the story is watching keeps the people who were sent there.
func wanted_here(u)->bool:
	if !g.mission or !g.mission.has_method("target"):return false
	var at=g.mission.target()
	var far=!at_home(u)
	if at is Vector2 and u.p.distance_squared_to(at)<(36. if far else 16.) and at.distance_squared_to(g.BASE)>4.:return true
	if !far:return false
	if u.has("front") or g.mission.has_method("is_guest") and g.mission.is_guest(u):return true
	var ring=g.mission.fireside() if g.mission.has_method("fireside") else {}
	return !ring.is_empty() and u.p.distance_squared_to(ring.p)<ring.r*ring.r

func step(dt):
	if !g.village or g.state!="play":return
	for id in resting.keys():_hold(id,dt)
	if word and g.expiry<=.0:
		word=false
		g.tribes.tell(g.me,WORD,3.4)
	if g.tick_count%HZ!=17:return
	_staff()
	var begun={} # one a second of every tribe, so they do not set off in a crowd
	for u in g.units:
		if u.role!="hand" or !g.tribes.led(u.team):continue
		var thinking=g.orders.waiting(u.id)
		if resting.has(u.id) or thinking or !loose(u) or wanted_here(u):
			u.idle=0
			continue
		u.idle=u.get("idle",0)+HZ
		if u.idle<=WAIT:continue
		if computer(u.team) or g.mission and at_home(u):
			u.idle=0
			_begin_old(u)
		elif !begun.has(u.team):
			begun[u.team]=true
			u.idle=0 if _begin(u) else WAIT-AGAIN

# --- who finds work --------------------------------------------------------

func _begin(u)->bool:
	var v=g.village
	var home=w.reachable(u.p,v.piles[u.team])
	# Somebody who was called away with wood on the shoulder brings it home first.
	if u.cargo>0:
		if !home:return false
		u.own_work=true
		u.auto_work=true
		u.next_job=.0
		return true
	for mend in [false,true]:
		var list=v.needs[u.team].filter(func(s):return (s.state=="ready")==mend and s.builders<v.ATTEND)
		list.sort_custom(func(a,b):
			var first=a.p.distance_squared_to(u.p)
			var second=b.p.distance_squared_to(u.p)
			return first<second or (first==second and a.id<b.id))
		for s in list:
			if _go(u,s):return _told(u)
	if !home:return false
	if _try(u,func():
			u.own_work=true
			return v.fetch_tree(u)):return _told(u)
	if !at_home(u):return _try(u,func():return _walk_home(u))
	return !danger(u.team,u.p) and _sit(u,["fire","pray"] if u.id%2 else ["pray","fire"])

# Nothing to do out there: they wait in the camp, not where they were left.
func _walk_home(u)->bool:
	var p=w.nearest(hearth(u).move_toward(u.p,4.+(u.id%4)*.7),5)
	return p!=null and g.order(u,p,true)

func _told(u)->bool:
	var v=g.village
	if v.own_told[u.team]:return true
	v.own_told[u.team]=true
	if g.tribes.here(u.team):word=true
	return true

func _go(u,s)->bool:
	if danger(u.team,s.p) or !w.reachable(u.p,s.p):return false
	return _try(u,func():
		if !g.village.assign_build(u,s):return false
		u.own_work=true
		return true)

# A job whose way leads past enemies is given back, and they stay where they are.
func _try(u,job:Callable)->bool:
	var goal=u.goal
	var auto=u.auto_work
	var own=u.get("own_work",false)
	var walking=u.index<u.route.size()
	var done=job.call()
	if done:
		if !_risky(u):return true
		g.village.clear_job(u)
	u.auto_work=auto
	u.own_work=own
	if walking and u.index>=u.route.size():g.order(u,goal,true)
	u.goal=goal
	return false

func _risky(u)->bool:
	var last=u.p
	for i in range(u.index,u.route.size()):
		var n=maxi(1,ceili(last.distance_to(u.route[i])/3.))
		for k in n:
			if danger(u.team,last.lerp(u.route[i],(k+1.)/n),5.):return true
		last=u.route[i]
	return false

func danger(team,p,r=SAFE)->bool:
	for o in g.units:
		if o.hp>.0 and o.role!="hand" and g.tribes.is_enemy(team,o.team) and !o.garrison and !o.veil and o.drown<=.0 and o.p.distance_squared_to(p)<r*r:return true
	for t in g.climate.towers:
		if t.get("hp",1.)>.0 and g.tribes.is_enemy(team,t.get("team",-1)) and t.p.distance_squared_to(p)<r*r:return true
	if g.get("wildlife"):
		for a in g.wildlife.wolves:
			if a.hp>.0 and a.p.distance_squared_to(p)<36.:return true
	return false

# --- a building site without hands ------------------------------------------

func _staff():
	for row in g.village.needs.size():
		if !g.tribes.led(row) or computer(row):continue
		for s in g.village.needs[row]:
			if s.state!="ready" and coming(s)<g.village.ATTEND:call_to(s)

# Whoever was only sent to the rally flag comes from there or from the way to it.
# Somebody the player has moved and left comes too, if he stands close by. With
# wood on the shoulder they bring it home first.
func call_to(s):
	if !g.tribes.led(s.team) or computer(s.team):return
	var list=[]
	for u in g.units:
		if u.team!=s.team or u.role!="hand" or u.auto_work or g.orders.waiting(u.id):continue
		if by_flag(u) or (u.get("idle",0)>CALL and u.p.distance_squared_to(s.p)<NEAR*NEAR and loose(u)):
			if !wanted_here(u):list.append(u)
	_call(s,list)

# The ones who carry wood right now and have no other job after it.
func call_carriers(s):
	if !g.tribes.led(s.team) or computer(s.team):return
	_call(s,g.units.filter(func(u):return u.team==s.team and u.role=="hand" and u.cargo>0 and u.auto_work and u.task in ["","return"] and u.get("after_delivery",{}).is_empty() and g.village.accepts_work(u)))

func _call(s,list):
	if list.is_empty() or danger(s.team,s.p):return
	list.sort_custom(func(a,b):
		var first=a.p.distance_squared_to(s.p)
		var second=b.p.distance_squared_to(s.p)
		return first<second or (first==second and a.id<b.id))
	for u in list:
		if coming(s)>=g.village.ATTEND:return
		if u.cargo<=0:_go(u,s)
		elif g.village.queue_delivery(u,"site",s.id):u.own_work=true

# How many work there, walk there or come once their wood is delivered.
func coming(s)->int:
	var n=s.builders
	for u in g.units:
		if u.team!=s.team or u.role!="hand":continue
		var job=u.get("after_delivery",{})
		if job.get("kind")=="site" and job.get("id")==s.id:n+=1
	return n

# --- resting ----------------------------------------------------------------

# The computers of a shared match and the camp of a mission.
func _begin_old(u):
	if u.cargo>0:
		u.auto_work=true
		u.next_job=.0
		return
	# Everybody gets a different turn, and the next time another one.
	var turn=posmod(u.id*7+int(g.tick_count/WAIT),5)
	if turn==3 and _sit(u,["fire","pray"]):return
	if turn==4 and _sit(u,["pray","fire"]):return
	if g.village.fetch_tree(u):
		if !computer(u.team):_told(u)
		return
	if turn<3 and _sit(u,["fire","pray"]):return
	# Nothing free. They look for work the usual way from now on.
	u.auto_work=true

func _sit(u,order)->bool:
	for kind in order:
		var place=_place(u,kind)
		if place.is_empty() or !g.order(u,place.spot,true):continue
		u.auto_work=true
		u.next_job=REST/float(HZ)
		resting[u.id]={"kind":kind,"spot":place.spot,"face":place.face,"until":g.tick_count+REST,"there":false}
		return true
	return false

func fires(home)->Array:
	var out=[]
	for a in g.climate.lamps:
		if a.burn and !a.has("tower") and !a.get("doused",false) and a.get("wet",.0)<=.0 and a.p.distance_squared_to(home)<CAMP*CAMP:out.append(a.p)
	return out

func _taken(spot)->bool:
	for row in resting.values():
		if row.spot.distance_squared_to(spot)<.3:return true
	return false

func _place(u,kind)->Dictionary:
	var rows=[]
	var home=hearth(u)
	if kind=="fire":
		for p in fires(home):
			for i in SEATS:rows.append([p+Vector2.from_angle(TAU*i/SEATS+.4)*.92,p])
	else:
		# Before the hearth, on the side they are standing on already.
		var a=(u.p-home).angle()
		for i in 12:rows.append([home+Vector2.from_angle(a+(i+1)/2*.27*(1. if i%2 else -1.))*(2.5+.55*(i%3)),home])
	var best={}
	var near=INF
	for row in rows:
		var q=row[0]
		var d=q.distance_squared_to(u.p)
		if d>=near or !w.passable(q) or _taken(q) or absf(w.altitude(q)-w.altitude(row[1]))>.3:continue
		if !w.reachable(u.p,q):continue
		near=d
		best={"spot":q,"face":row[1]}
	return best

# A building that wants hands calls people away, but only somebody who can get
# to it and finds room there. Otherwise they would sit down and stand up for ever.
func _called(u)->bool:
	if (g.tick_count+u.id)%HZ:return false
	for s in g.village.needs[u.team]:
		if s.builders<g.village.ATTEND and g.village.assign_build(u,s):return true
	return false

func _hold(id,dt):
	var row=resting[id]
	var u=g.by_id(id)
	# A new goal is somebody's order. A task is work that could not wait.
	if u==null or u.hp<=.0 or u.role!="hand" or !g.village.accepts_work(u) or u.task!="" or u.foe or u.stun>.0 or u.goal.distance_squared_to(row.spot)>.001 or !u.chain.is_empty() or u.kneel:
		return _end(id,u)
	if g.tick_count>=row.until or _called(u):
		u.next_job=.0
		return _end(id,u)
	if u.index<u.route.size() or u.moving:return
	var off=u.p-row.spot
	if off.length_squared()>1.2:return _end(id,u)
	row.there=true
	if off.length_squared()>.0144:
		var to=row.spot+off.normalized()*.12
		if w.passable(to):u.p=to
	var inward=(row.face-u.p)/Vector2(1./maxf(.44,cos(u.p.y/w.R)),1.)
	u.yaw=rotate_toward(u.yaw,PI*.5-inward.angle(),dt*4.4)

func _end(id,u):
	resting.erase(id)
	if u:u.at_rest=false

func label(u)->String:
	if !resting.has(u.id):return ""
	return "praying" if resting[u.id].kind=="pray" else "by the fire"

# The gestures of the watchfire and the praying stones, on the person's own
# rig, for whoever is close enough to be seen.
func render(dt):
	if resting.is_empty() and gestures.is_empty():return
	var now=g.tick_count*.025+(minf(.025,g.step_bank) if g.state=="play" else .0)
	for id in resting:
		var row=resting[id]
		var u=g.by_id(id)
		if u==null:continue
		var show=row.there and g.distance<34. and u.p.distance_squared_to(g.centre)<700. and !u.ragdoll
		u.at_rest=show
		if !show or !u.model.visible:continue
		if !is_instance_valid(gestures.get(id)):
			var rigs=u.model.find_children("*","Skeleton3D",true,false)
			if rigs.is_empty():continue
			var driver=Hands.new()
			driver.bind(rigs[0],u,true)
			gestures[id]=driver
		var hand=gestures[id]
		hand.wanted=true
		# By the fire half of them kneel down and half warm their hands standing.
		hand.pray=row.kind=="pray" or id%2==0
		if hand.pray:hand.ground(w,u,Vector2(1./maxf(.44,cos(u.p.y/w.R)),1.))
		if is_instance_valid(u.get("grip")):u.grip.visible=false
	for id in gestures.keys():
		var driver=gestures[id]
		if !is_instance_valid(driver):
			gestures.erase(id)
			continue
		var up=driver.wanted
		driver.update(now,dt,g.state=="play")
		if up:continue
		var u=g.by_id(id)
		if u and is_instance_valid(u.get("grip")):u.grip.visible=true
		if !driver.active:
			driver.queue_free()
			gestures.erase(id)
