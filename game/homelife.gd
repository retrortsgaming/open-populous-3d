extends RefCounted

# Workers with nothing to do. Half a minute in the main camp without an order
# and a hand looks for something by itself: most go back to the trees, some sit
# down by a fire, some kneel before the hearth. Any order, any new building
# site and any blow ends it at once. Soldiers stay where they were put.
#
# Nothing here is saved. After a load the half minute simply begins again.
const HZ=40
const WAIT=30*HZ
const REST=50*HZ
const CAMP=12. # the main camp round the hearth
const SEATS=6
const Hands=preload("res://watchfire.gd").WarmHands
var g
var w
var since={} # unit id -> tick since when they have stood about
var resting={} # unit id -> {kind,spot,face,until}
var gestures={}

func _init(game):
	g=game
	w=game.world

# Standing about: on their feet, nowhere to go, nothing in hand and no part
# of a story, a prayer, a patrol or a fight.
func loose(u)->bool:
	if u.team or u.role!="hand" or !g.village.accepts_work(u):return false
	if u.garrison or u.reserved_watch or u.kneel or u.foe or u.stun>.0 or u.delay>.0 or u.cast>.0:return false
	if !u.chain.is_empty() or u.get("vow_on",false) or u.get("egress") or u.get("mustered",false) or u.get("trance",.0):return false
	if u.has("stay") and u.p.distance_squared_to(u.stay)<2.:return false
	return u.task=="" and u.index>=u.route.size() and u.p.distance_squared_to(g.BASE)<CAMP*CAMP

# A place the story is watching keeps the people who were sent there.
func wanted_here(u)->bool:
	if !g.mission or !g.mission.has_method("target"):return false
	var at=g.mission.target()
	return at is Vector2 and u.p.distance_squared_to(at)<16. and at.distance_squared_to(g.BASE)>4.

func step(dt):
	if !g.village or g.state!="play":return
	for id in resting.keys():_hold(id,dt)
	if g.tick_count%HZ!=17:return
	var seen={}
	for u in g.units:
		if u.team or u.role!="hand":continue
		if resting.has(u.id) or !loose(u) or wanted_here(u):continue
		seen[u.id]=since.get(u.id,g.tick_count)
		# Somebody you still have selected waits twice as long for your word.
		if g.tick_count-seen[u.id]>=(WAIT*2 if !g.mp_active and g.chosen.any(func(o):return o.id==u.id) else WAIT):
			seen.erase(u.id)
			_begin(u)
	since=seen

func _begin(u):
	# Somebody who was called away with wood on the shoulder brings it home first.
	if u.cargo>0:
		u.auto_work=true
		u.next_job=.0
		return
	# Everybody gets a different turn, and the next time another one.
	var turn=posmod(u.id*7+int(g.tick_count/WAIT),5)
	var order=["wood","fire","pray"]
	if turn==3:order=["fire","pray","wood"]
	elif turn==4:order=["pray","fire","wood"]
	for kind in order:
		if kind=="wood":
			if g.village.fetch_tree(u):return
			continue
		var place=_place(u,kind)
		if place.is_empty() or !g.order(u,place.spot,true):continue
		u.auto_work=true
		u.next_job=REST/float(HZ)
		resting[u.id]={"kind":kind,"spot":place.spot,"face":place.face,"until":g.tick_count+REST,"there":false}
		return
	# Nothing free. They look for work the usual way from now on.
	u.auto_work=true

func fires()->Array:
	var out=[]
	for a in g.climate.lamps:
		if a.burn and !a.has("tower") and !a.get("doused",false) and a.get("wet",.0)<=.0 and a.p.distance_squared_to(g.BASE)<CAMP*CAMP:out.append(a.p)
	return out

func _taken(spot)->bool:
	for row in resting.values():
		if row.spot.distance_squared_to(spot)<.3:return true
	return false

func _place(u,kind)->Dictionary:
	var rows=[]
	if kind=="fire":
		for p in fires():
			for i in SEATS:rows.append([p+Vector2.from_angle(TAU*i/SEATS+.4)*.92,p])
	else:
		# Before the hearth, on the side they are standing on already.
		var a=(u.p-g.BASE).angle()
		for i in 12:rows.append([g.BASE+Vector2.from_angle(a+(i+1)/2*.27*(1. if i%2 else -1.))*(2.5+.55*(i%3)),g.BASE])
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
	for s in g.village.needs[0]:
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
