extends RefCounted

# Nobody comes out of nothing and nobody goes into nothing. Every place that
# adds somebody to the field or takes somebody off it asks here how: in a boat
# from beyond the horizon, out of a door, or on foot from where the player is
# not looking. Leaving is the same backwards.
#
#   arrange / settle  a band of raiders: boats, doors or an unseen place
#   guest             one person who walks with the story
#   leave             in through a door, into a boat, or away until out of sight
#   sail_on           a painted story boat that is no longer needed
#
# People who arrive on foot or through a door walk a saved road of their own
# (u.egress with "road"), boats are ordinary red skiffs of the fleet with a few
# extra keys. Only the last steps of those who leave are a picture without
# rules: after a load they are simply gone.
const HZ=40
const PACE=1.75         # metres a second on the way in
const OFF=2.6           # a sail is wider than a man
const CREW=5
const MAST=2.6
const BODY=1.1
const LIE=7.5           # how far off the beach boats wait for the horn
const LINGER=5*HZ       # an empty boat stays at least that long
const Stride=preload("res://stride.gd")
const Prison=preload("res://prison.gd")
var g
var w
var log0=[]             # [tick, id, how, place]: what the tests read
var ghosts=[]           # people on their last steps
var drifters=[]         # painted boats on their way out
var frames=0
var blind=DisplayServer.get_name()=="headless" # no pictures
var held={}             # army -> [tick, place]: where a column of the siege forms up
var starved={}

func _init(game):
	g=game
	w=g.world

func fleet():return g.fleet
func note(id,how,p):
	log0.append([g.tick_count,id,how,p])
	if log0.size()>400:log0=log0.slice(200)

# --- what the player can see --------------------------------------------------

# Rock, trees and houses in front of a place do not count: a place is only
# unseen when it is outside the picture or behind the curve of the world.
func seen(p:Vector2,pad:=1.2,tall:=BODY)->bool:
	if g.shared:return near_people(p,pad)
	var cam=g.cam
	if !cam:return false
	var up:Vector3=w.up(p)
	var eye:Vector3=cam.global_position
	var far:float=eye.length()
	var bow:float=acos(clampf(up.dot(eye)/far,-1.,1.))
	if bow>acos(clampf(w.R/far,-1.,1.))+acos(w.R/(w.R+tall+maxf(0.,w.altitude(p)))):return false
	var local:Vector3=cam.global_transform.affine_inverse()*(up*(w.R+maxf(0.,w.altitude(p))+tall*.5))
	if local.z>-.05:return false
	var size0:Vector2=g.get_viewport().get_visible_rect().size
	var t:float=tan(deg_to_rad(cam.fov)*.5)
	var half:float=-local.z*t
	return absf(local.x)<half*size0.x/maxf(1.,size0.y)+pad and absf(local.y)<half+pad

# Every player of a shared match looks at something else, and what they look at
# must not change the world. There a place counts as seen when somebody of any
# tribe stands within sight of it.
const SIGHT=15.
func near_people(p:Vector2,pad:float)->bool:
	var far:float=(SIGHT+pad)*(SIGHT+pad)
	for u in g.units:
		if u.hp>.0 and p.distance_squared_to(u.p)<far:return true
	return false

func inside(p):return absf(p.x)<w.span*.5-1.5 and absf(p.y)<w.latitude_cap-1.

# Solid ground with a road to aim that nobody is looking at, about as far from
# aim as the place that was asked for.
func hidden(origin:Vector2,aim:Vector2,room=1.,most=30.)->Variant:
	var from=origin.distance_to(aim)
	var turn=(origin-aim).angle() if from>.6 else (g.RED-aim).angle()
	var best=null
	for r in [from,from+2.5,from+5.,from+8.,from+12.,from+17.,from+23.]:
		if r<5. or r>most:continue
		for i in 16:
			var q=aim+Vector2.from_angle(turn+ceilf(i*.5)*(1. if i%2 else -1.)*TAU/16.)*r
			if !inside(q):continue
			if !w.passable(q):
				q=w.nearest(q,2)
				if q==null:continue
			if w.altitude(q)<.13 or seen(q,room+BODY):continue
			var way=w.path(q,aim)
			if way.is_empty():continue
			if long(way)>r*1.7+9.:continue
			return q
	return best

static func long(way)->float:
	var d=0.
	for i in range(1,way.size()):d+=way[i-1].distance_to(way[i])
	return d

static func on(way,d:float)->Vector2:
	for i in range(1,way.size()):
		var leg=way[i-1].distance_to(way[i])
		if d<=leg:return way[i-1].lerp(way[i],clampf(d/maxf(leg,.0001),0.,1.))
		d-=leg
	return way[-1]

# Standing houses of one side with a road from their door to p, nearest first.
func houses(side:int,p:Vector2,most=14.):
	var list=[]
	if !g.village:return list
	for s in g.village.sites:
		if s.team!=side or s.kind not in ["lodge","hall","hearth"] or s.state not in ["ready","upgrading"] or s.hp<=0.:continue
		if s.p.distance_squared_to(p)>most*most:continue
		list.append(s)
	list.sort_custom(func(a,b):return a.p.distance_squared_to(p)<b.p.distance_squared_to(p))
	var good=[]
	for s in list:
		var out=g.rally.exit_at(s)
		if out==null:continue
		if out.distance_to(p)<1.2 or !w.path(out,p).is_empty():good.append(s)
		if good.size()>=3:break
	return good

# --- on foot --------------------------------------------------------------------

# way: from the first step to the last. door: the first steps are under a roof
# or in a hull, so the body shows itself there and not in the open.
func walk_in(u,way,wait=0,door=false,pace=PACE):
	var road=[]
	for p in way:
		if road.is_empty() or road[-1].distance_to(p)>.03:road.append(p)
	if road.size()<2:return
	while road.size()>60:
		for i in range(road.size()-2,0,-2):road.remove_at(i)
	var total=clampi(roundi(long(road)*HZ/pace),4,3000)
	u.egress={"id":0,"from":road[0],"to":road[-1],"total":total,"tick":-mini(1000,wait),"way":road,"door":1 if door else 0,"own":true,"road":true}
	u.p=road[0]
	u.goal=road[-1]
	u.anchor=road[-1]
	u.goal_home=road[-1]
	u.leash=road[-1]
	u.route=PackedVector2Array()
	u.index=0
	u.speed=pace
	u.moving=true
	u.yaw=PI*.5-road[0].angle_to_point(road[1])
	u.anim.play("Running",.0,Stride.pace(u))
	u.anim.seek(.0,true)
	g.place_unit(u)
	if door:g.rally.reveal(u,1.)

static func valid_road(step)->bool:
	const F=preload("res://save_omens.gd")
	if step.size()!=9 or step.get("road")!=true or step.get("own")!=true:return false
	if !F.integer(step.get("id"),0,0) or !(step.get("way") is Array) or step.way.size()<2 or step.way.size()>64:return false
	if !F.integer(step.get("total"),4,3000) or !F.integer(step.get("tick"),-1000,step.total-1) or !F.integer(step.get("door"),0,1):return false
	for p in step.way:
		if !F.point(p):return false
	return step.get("from")==step.way[0] and step.get("to")==step.way[-1]

func door_way(site,to=null):
	var first=g.rally.threshold(site)
	var out=g.rally.exit_at(site,true)
	if out==null:out=first+site.p.direction_to(first)*.38
	var way=[first,g.rally.porch(site.p,first,out),out]
	if to!=null and out.distance_to(to)>.4:way.append_array(Array(w.path(out,to)))
	return way

func queue(site):
	var wait=0
	var first=g.rally.threshold(site)
	for u in g.units:
		var step=u.get("egress")
		if step and step.has("road") and step.from.distance_squared_to(first)<.04:wait=maxi(wait,24-step.tick)
	return wait

# u already stands where it belongs. When the player is looking there it comes
# out of the nearest door instead, or walks in from outside the picture.
func guest(u,wait=0):
	if !u or !g.expedition or !seen(u.p) or opening():return
	var to=u.p
	var near=houses(int(u.team),to,13.)
	if !near.is_empty():
		var site=near[0]
		walk_in(u,door_way(site,to),maxi(wait,queue(site)),true)
		note(u.id,"door",site.p)
		return
	var from=hidden(to,to,1.,34.)
	if from!=null:
		walk_in(u,Array(w.path(from,to)),wait)
		note(u.id,"walk",from)
		return
	near=houses(int(u.team),to,46.)
	if !near.is_empty():
		walk_in(u,door_way(near[0],to),maxi(wait,queue(near[0])),true,2.4)
		note(u.id,"door",near[0].p)
		return
	note(u.id,"open",to)

# Out of a hull that is only a picture, through the surf and up to a place.
func from_boat(u,sea,beach,wait=0):
	if !u:return
	var to=u.p
	var way=[sea]
	if beach.distance_to(to)>.5:
		way.append(beach)
		way.append_array(Array(w.path(beach,to)))
	way.append(to)
	walk_in(u,way,wait,true,1.45)
	note(u.id,"boat",sea)

# Somebody who was only just made at home: out of a door. Where there are no
# houses (the short match) they walk in from outside the picture.
func home_door(u,wait=0):
	if !u:return false
	var near=houses(int(u.team),u.p,16.)
	if near.is_empty():
		if !seen(u.p):return true
		var from=hidden(u.p,u.p,1.,34.)
		if from==null:return false
		walk_in(u,Array(w.path(from,u.p)),wait)
		note(u.id,"walk",from)
		return true
	walk_in(u,door_way(near[0],u.p),maxi(wait,queue(near[0])),true)
	note(u.id,"door",near[0].p)
	return true

# The first picture of a match: everybody already stands where they live.
func opening():
	if g.state!="play":return true
	var m=g.mission
	return m!=null and m.state.clock<=2

# --- a band of raiders ------------------------------------------------------------

# by "": from the land. "sea": they come over the water. "lie": they come and
# wait off the beach. "swap": a painted boat has just touched at `at`. "stay":
# people who are there already change sides, `at` lists where they are.
func arrange(origin:Vector2,aim:Vector2,n:int,by:="",at=null,least:=1):
	if by=="stay":return {"how":"stay","p":origin,"spots":at if !at.is_empty() else [origin]}
	var spread=.54*sqrt(float(n))
	if by!="":
		var plan=_fleet(origin,aim,n,by,at,least)
		if plan!=null:return plan
		# Red sails that wait off a beach come over the water or not at all.
		if g.mission:g.mission.trace(["no berth",by,origin,n])
		if by=="lie":return {"how":"none","p":origin}
	if opening() or !seen(origin,spread+BODY):return {"how":"walk","p":origin}
	var spot=hidden(origin,aim,spread)
	if spot!=null:return {"how":"walk","p":spot}
	if by=="":
		var plan=_fleet(origin,aim,n,"sea",null,1)
		if plan!=null:return plan
	var near=houses(1,aim,40.)
	if !near.is_empty():return {"how":"door","sites":near,"p":near[0].p}
	# The whole land lies in the picture. The far end of it, then.
	return {"how":"walk","p":_farthest(origin,aim)}

func _farthest(origin,aim):
	var best=origin
	var merit=-INF
	for r in [18.,24.,31.]:
		for i in 12:
			var q=w.nearest(aim+Vector2.from_angle(TAU*i/12.)*r,2)
			if q==null or !inside(q) or w.path(q,aim).is_empty():continue
			var value=g.cam.global_position.distance_to(w.spot(q))
			if value>merit:
				merit=value
				best=q
	return best

# --- room for a hull --------------------------------------------------------------
# From the carved head to the flag at the stern a skiff is 4.1 m long and .8 m
# wide: a thick line, KEEL either way from her middle.
const KEEL=1.64
const BEAM=.8
const BERTH=1.3         # between two such lines: half a metre of open water

# How far the lines of two hulls are from each other, 0 when they cross.
func abreast(p:Vector2,h:float,q:Vector2,h2:float)->float:
	var flat=Vector2(cos((p.y+q.y)*.5/w.R),1.)
	var a=Vector2.from_angle(-h)*KEEL
	var b=Vector2.from_angle(-h2)*KEEL
	var o=(q-p)*flat
	if o.length_squared()>25.:return o.length()-KEEL*2.
	if Geometry2D.segment_intersects_segment(-a,a,o-b,o+b)!=null:return 0.
	var near=Geometry2D.get_closest_points_between_segments(-a,a,o-b,o+b)
	return near[0].distance_to(near[1])

# She lies along the beach, not head on (fleet.dock_angle).
static func lying(port)->Array:return [port.sea,PI*.5-(port.land-port.sea).angle()]

# Where every boat of the fleet lies or is about to lie, as [place, heading].
func moored(but=0)->Array:
	var f=fleet()
	var list=[]
	for c in f.items:
		if c.air or c.id==but or c.hp<=0. or c.get("action","")=="home" and c.phase=="moving":continue
		if c.dst==null:list.append([c.aside.home if c.has("aside") else c.p,f.dock_angle(c)])
		elif c.loading!=null:list.append([c.dst,PI*.5-(c.loading-c.dst).angle()])
		else:list.append([c.dst,c.heading])
	return list

# The story's own people come in by boat too, and their place is not taken.
func guests_at_sea()->Array:
	var m=g.mission
	if !m or !m.get("sails") and m.get("index") not in [6,7]:return []
	# The families of mission 7 lie where the rules put them, seen or not.
	if m.get("index")==6:return m.Sails.families(m)
	# So do the fishing boats, the red skiffs and the burning rafts of mission 8.
	if m.get("index")==7:return preload("res://m08_props.gd").hulls(m)
	var list=m.valley.stops(m.sails) if m.get("valley") else []
	for b in m.sails.pool:
		if b.live and !b.red and b.deep<.1:list.append([b.at,b.yaw])
	return list

# No berth there: boats of the fleet, the families, and the way those come in by.
func taken(but=0)->Array:
	var list=moored(but)
	for o in guests_at_sea():
		for d in [0.,3.5,7.]:list.append([o[0]-Vector2.from_angle(-o[1])*d,o[1]])
	if g.mission and g.mission.get("sails"):list.append_array(g.mission.sails.strait())
	var job=g.mission.scene_job() if g.mission and g.mission.has_method("scene_job") else null
	if job and job.has_method("lanes"):list.append_array(job.lanes())
	return list

func clear_of(hulls,p,h,room=BERTH)->bool:
	for o in hulls:
		if abreast(p,h,o[0],o[1])<room:return false
	return true

# At a berth she swings round on the spot, so there has to be room for that too.
const SWING=4.2
func metres(a:Vector2,b:Vector2)->float:
	return ((b-a)*Vector2(cos((a.y+b.y)*.5/w.R),1.)).length()

func room_for(hulls,p,h)->bool:
	for o in hulls:
		if metres(p,o[0])<SWING:return false
	return clear_of(hulls,p,h)

# The way over the water round every boat that lies there.
func passage(a:Vector2,b:Vector2,hulls,room=1.5)->PackedVector2Array:
	var f=fleet()
	var grid=f.deep.wet
	var ends=[Vector2i((a*2).round()),Vector2i((b*2).round())]
	var shut=[]
	for o in hulls:
		var axis=Vector2.from_angle(-o[1])*KEEL
		var mid=Vector2i((o[0]*2).round())
		var flat=Vector2(cos(o[0].y/w.R),1.)
		# Far north a metre is more of the grid's columns.
		var wide=ceili(9./maxf(flat.x,.3))
		for y in range(-9,10):
			for x in range(-wide,wide+1):
				var k=mid+Vector2i(x,y)
				if k in ends or !f.deep.DOMAIN.has_point(k) or grid.is_point_solid(k):continue
				var p=Vector2(k)*.5
				# She has to get away from where she lies, and into where she is going.
				if p.distance_squared_to(a)<1.3 or p.distance_squared_to(b)<1.3:continue
				var q=(p-o[0])*flat
				if Geometry2D.get_closest_point_to_segment(q,-axis,axis).distance_squared_to(q)>room*room:continue
				shut.append(k)
				grid.set_point_solid(k,true)
	var way=f.deep.route(a,b)
	for k in shut:grid.set_point_solid(k,false)
	return way if !way.is_empty() else f.deep.route(a,b)

# Water that leads somewhere, not a pond behind the beach.
var ponds={}
func _seaward(p:Vector2)->bool:
	var key=Vector3(p.x,p.y,w.revision)
	if !ponds.has(key):
		if ponds.size()>400:ponds.clear()
		ponds[key]=false
		for i in 40:
			var q=p+Vector2.from_angle(TAU*i/20.)*(19. if i<20 else 27.)
			if absf(q.x)<w.span*.5-2. and absf(q.y)<w.latitude_cap-1.5 and fleet().deep.connected(p,q):
				ponds[key]=true
				break
	return ponds[key]

# The nearest berth to p with room for a whole hull beside all others.
func berth(p,aim,hulls,shun=[],from=null,far=26.)->Variant:
	var f=fleet()
	var avoid=shun.duplicate()
	for lane in w.lanes.values():avoid.append_array(lane[1])
	var fits=func(port):
		var o=lying(port)
		return room_for(hulls,o[0],o[1]) and _seaward(port.sea)
	for r in [5.,9.,14.,19.,26.]:
		if r>far:break
		var port=f.deep.shore(p,r,from,false,aim,avoid,false,fits)
		if port!=null:return port
	return null

# Open water nobody is looking at, with a way from there to the berth.
# off: places other boats of the same band start from.
func offing(sea:Vector2,least=11.,most=66.,off=[])->Variant:
	var f=fleet()
	if !f or !f.deep.open(sea):return null
	for r in [least,least+4.,least+9.,least+15.,least+22.,least+30.,least+40.,most]:
		var found=[]
		for i in 20:
			var q=sea+Vector2.from_angle(TAU*(i+.5*fposmod(r,2.))/20.)*r
			if absf(q.x)>w.span*.5-2. or absf(q.y)>w.latitude_cap-1.5 or !f.deep.connected(sea,q):continue
			if seen(q,OFF,MAST) or off.any(func(o):return o.distance_squared_to(q)<21.):continue
			# More water ahead of her is better than a gap between two rocks.
			found.append(q)
		var best:Variant=null
		var short=INF
		for q in found.slice(0,9):
			var way=f.deep.route(q,sea)
			if way.is_empty():continue
			var d=long([q]+Array(way))
			if d<short and d<r*2.4+6.:
				short=d
				best=[q,way,d]
			if short<r*1.15:break
		if best!=null:return best
	return null

func _fleet(origin,aim,n,by,at,least)->Variant:
	var f=fleet()
	if !f or !w.edits.is_empty() and by!="swap":return null
	var need=ceili(float(n)/CREW)
	var boats=clampi(maxi(least,need),1,5)
	var hulls=taken()
	# Where others are about to be, out there.
	var busy=hulls.map(func(o):return o[0])
	for c in f.items:
		if !c.air:busy.append_array([c.p] if c.dst==null else [c.p,c.dst])
	var rows=[]
	var shun=[]
	if at is Dictionary:
		# Exactly where she was heading, unless somebody lies there already.
		var o=lying(at.port)
		if room_for(hulls,o[0],o[1]):
			rows.append({"port":at.port,"boat":null,"start":at.from})
			hulls.append(o)
		origin=at.port.land
	var tries=0
	while rows.size()<boats and tries<boats+4:
		tries+=1
		var port=_next_berth(origin,aim,hulls,rows,shun)
		if port==null:break
		var row={"port":port,"boat":null}
		var from=offing(port.sea,11.,66.,rows.map(func(o):return o.start)+busy)
		if from==null:
			# No open water in front of it. Along the coast, then.
			shun.append(port.sea)
			continue
		row.start=from[0]
		row.route=from[1]
		row.far=from[2]
		rows.append(row)
		hulls.append(lying(port))
	# Fewer boats than wished for will do, as long as everybody has a seat.
	if rows.size()<need:return null
	_untangle(rows)
	var lie=moored()+guests_at_sea()
	for row in rows:
		if !row.has("route"):continue
		row.route=passage(row.start,row.port.sea,lie+rows.filter(func(o):return o!=row).map(func(o):return lying(o.port)))
		row.far=long([row.start]+Array(row.route))
	return {"how":"boat","by":by,"rows":rows,"p":rows[0].port.land,"count":n}

# On this beach, else beside the first boat, else wherever there is room.
func _next_berth(origin,aim,hulls,rows,shun=[],from=null):
	var port=berth(origin,aim,hulls,shun,from,14.)
	if port==null and !rows.is_empty():port=berth(rows[0].port.land,aim,hulls,shun,from,14.)
	if port==null:port=berth(origin,aim,hulls,shun,from)
	return port

# Who starts where: the shortest ways taken together never cross.
func _untangle(rows):
	var sea=rows.filter(func(o):return o.has("route"))
	for turn in 6:
		var better=false
		for i in sea.size():
			for j in i:
				var a=sea[i]
				var b=sea[j]
				if a.start.distance_to(a.port.sea)+b.start.distance_to(b.port.sea)<=b.start.distance_to(a.port.sea)+a.start.distance_to(b.port.sea)+.01:continue
				if !fleet().deep.connected(a.start,b.port.sea) or !fleet().deep.connected(b.start,a.port.sea):continue
				var port=a.port
				a.port=b.port
				b.port=port
				better=true
		if !better:return

# Member j of the band, already made and with orders, takes the way that was
# arranged for all of them.
func settle(plan,j,u,serial):
	match plan.how:
		"walk","stay":note(u.id,plan.how,u.p)
		"door":
			var site=plan.sites[j%plan.sites.size()]
			walk_in(u,door_way(site),queue(site),true)
			note(u.id,"door",site.p)
		"boat":
			var row=plan.rows[j%plan.rows.size()]
			if row.boat==null:_launch(plan,row,serial)
			var c=row.boat
			u.ferry_slot=c.passengers.size()
			c.dock=row.port.land
			fleet().embark(c,u)
			c.dock=null if row.has("route") else row.port.land
			u.ride=1.
			c.boarding=0.
			c.delay=0.
			c.rest=0.
			note(u.id,"boat",c.p)

func _launch(plan,row,serial):
	var f=fleet()
	var c=f.insert("skiff",row.start,1)
	c.raid=serial
	c.action="raid"
	c.leg=g.mission.state.phase if g.mission and g.mission.state.has("phase") else 0
	c.swift=1.
	row.boat=c
	if !row.has("route"):
		# The painted boat has just touched here.
		c.dock=row.port.land
		c.heading=f.dock_angle(c)
	else:
		c.heading=-(row.route[0]-c.p).angle() if row.route.size() else 0.
		# About as long under way from anywhere: ten to fifteen seconds.
		c.swift=clampf(row.far/(f.TYPE.skiff.speed*12.),1.,2.6)
	c.dock=row.port.land
	f.art.create(c,false)
	note(-c.id,"boat",c.p)
	if g.mission:g.mission.trace(["red sail",c.id,plan.by,c.p,"to",row.port.land,"far",snappedf(row.get("far",0.),.1),"crew",plan.count])

# Everybody is in their seat: off they go. Returns seconds until the keel
# touches, 0 when they come on foot.
func off(plan)->float:
	if plan.how!="boat":return 0.
	var f=fleet()
	var most=0.
	var riding=[]
	for row in plan.rows:
		var c=row.boat
		if c==null:continue
		if !row.has("route"):
			if c.p.distance_to(row.port.sea)>1.2 and _steer(c,row.port.sea,row.port.land):continue
			f.arrive(c,row.port.land,row.port.land)
			continue
		if plan.by=="lie":
			var way=[c.p]+Array(row.route)
			var total=long(way)
			var stop=null
			for back in [LIE,LIE+1.5,LIE-1.5,LIE+3.,LIE+4.5,LIE+6.]:
				var d=maxf(total*.3,total-back)
				var q=f.deep.nearby(on(way,d))
				if q==null:continue
				var h=-(on(way,d)-on(way,maxf(0.,d-1.))).angle()
				if stop==null:stop=[q,h]
				if !clear_of(riding,q,h):continue
				stop=[q,h]
				break
			if stop==null:stop=[c.p,c.heading]
			riding.append(stop)
			_steer(c,stop[0],null)
			c.action="lie"
		else:
			_steer(c,row.port.sea,row.port.land,row.route)
		most=maxf(most,row.far/(f.TYPE.skiff.speed*c.swift)+1.5)
	return most

func _steer(c,sea,land,route=null):
	if route==null:route=passage(c.p,sea,moored(c.id)+guests_at_sea())
	if route.is_empty() and c.p.distance_to(sea)>.6:return false
	c.erase("aside")
	c.phase="moving"
	c.target=land if land!=null else sea
	c.dst=sea
	c.route=route
	c.index=0
	c.dock=null
	c.loading=land
	c.drop=land
	c.queued=null
	return true

# The boats that waited off the beach come in, to where their berths were looked
# up when they were sighted. Returns who is aboard.
func call_in(origin,aim):
	var ids=[]
	var f=fleet()
	if !f:return ids
	var rows=[]
	# They all leave the places where they wait.
	var waiting=f.items.filter(func(c):return c.get("action","")=="lie" and c.hp>0.)
	var hulls=taken().filter(func(o):return !waiting.any(func(c):return o[0]==(c.p if c.dst==null else c.dst)))
	for c in waiting:
		var near=_next_berth(origin,aim,hulls,rows,[],c.p)
		if near==null:near=berth(c.p,aim,hulls,[],c.p)
		# A beach full of boats: better in the second row than out there for good.
		if near==null:near=f.deep.shore(c.p,26.,c.p,false,aim,f.nearby_ports(c.id))
		if near==null:continue
		hulls.append(lying(near))
		rows.append({"boat":c,"start":c.p,"port":near,"route":[]})
	_untangle(rows)
	for row in rows:
		var c=row.boat
		if !_steer(c,row.port.sea,row.port.land):continue
		c.action="raid"
		c.swift=maxf(c.swift,1.2)
		if g.mission:g.mission.trace(["red sail comes in",c.id,row.port.sea,"to",row.port.land])
		ids.append_array(c.passengers)
	return ids

# Beaten raiders who cannot walk home go back to their boat.
func fetch(u,serial):
	if serial<=0 or !fleet():return false
	for c in fleet().items:
		if c.get("raid",0)!=serial or c.hp<=0. or c.dock==null or c.phase not in ["idle","boarding"] or c.action!="raid":continue
		if fleet().request(c,[u],true)>0:return true
	return false

func _boats():
	var f=fleet()
	if !f:return
	var orders=g.mission.front._row().get("orders",{}) if g.mission and g.mission.get("front") else {}
	for c in f.items.duplicate():
		if !c.has("raid") or c.hp<=0.:continue
		if c.action=="lie":
			if g.mission and g.mission.state.phase!=c.leg:_home(c)
			continue
		if c.action=="home":
			if !seen(c.p,OFF,MAST) and (c.phase=="idle" and c.dock==null or w.nearest(c.p,4)==null):_gone(c)
			elif c.phase=="idle":_home(c)
			continue
		if c.phase!="idle" or !c.passengers.is_empty() or !c.waiting.is_empty() or c.dock==null and c.moored<2.:continue
		if c.moored*HZ<LINGER:continue
		var busy=false
		if c.moored<70.:
			for uid in orders:
				if orders[uid].group==c.raid and g.by_id(uid):
					busy=true
					break
		if !busy and !_neighbour_leaves(c):_home(c)

# One after the other, so that they do not turn into each other.
func _neighbour_leaves(c):
	return fleet().items.any(func(o):return o!=c and !o.air and o.phase=="moving" and o.get("action","")=="home" and o.p.distance_squared_to(c.p)<36.)

func _home(c):
	var others=fleet().items.filter(func(o):return o!=c and o.get("action","")=="home").map(func(o):return o.dst if o.dst!=null else o.p)
	var way=offing(c.p,12.,66.,others) if w.edits.is_empty() else null
	c.action="home"
	if way==null:return
	# The way out is the way in backwards.
	var route=passage(c.p,way[0],moored(c.id)+guests_at_sea())
	if route.is_empty():return
	c.swift=clampf(way[2]/(fleet().TYPE.skiff.speed*13.),1.,2.)
	_steer(c,way[0],null,route)

func _gone(c):
	var f=fleet()
	for id in c.passengers+c.waiting:
		var u=g.by_id(id)
		if !u:continue
		if u.ship:
			if g.mission and g.mission.get("front"):g.mission.front._row().get("orders",{}).erase(id)
			if g.mission:g.mission.state.foes.erase(id)
			_strike(u)
			u.node.queue_free()
		else:f.release(u)
	note(-c.id,"horizon",c.p)
	f.items.erase(c)
	f.registry.erase(c.id)
	var view=f.art.frames.get(c.id)
	if view:
		f.art.frames.erase(c.id)
		if view.ramp:view.ramp.queue_free()
		view.node.queue_free()
	if g.mission:g.mission.trace(["red sail over the horizon",c.id])

# Somebody has to hold the oar. He is part of the boat, not of the army.
func _mates():
	var f=fleet()
	for c in f.items:
		if !c.has("raid"):continue
		var view=f.art.frames.get(c.id)
		if !view or view.has("mate"):continue
		var one=g.asset("guardrun")
		view.node.add_child(one)
		view.mate=one
		_seat(one,1,Vector3(-1.2,.2,.02),PI*.5)

func _seat(one,side,at,turn):
	one.scale=Vector3.ONE*.299
	g.skin(one.find_children("*","MeshInstance3D")[0],"guard",side)
	var player=one.get_node("AnimationPlayer")
	var lib=player.get_animation_library("")
	if !lib.has_animation("idle"):lib.add_animation("idle",g.clips.guard.get_animation("idle"))
	g.fleet.art.sit({"model":one,"anim":player})
	player.play("aboard",0.)
	player.seek(.7,true)
	player.process_mode=Node.PROCESS_MODE_DISABLED
	one.transform=Transform3D(Basis(Vector3.UP,turn).scaled(Vector3.ONE*.299),at)

# --- the columns of the siege --------------------------------------------------------

# Where army forms up. Null: nowhere yet, ask again next tick.
func muster(army,origin,aim)->Variant:
	var old=held.get(army)
	if old!=null and g.tick_count-old[0]<60 and !seen(old[1],5.):return old[1]
	var spot=origin if !seen(origin,5.) or opening() else hidden(origin,aim,4.,52.)
	if spot!=null:
		held[army]=[g.tick_count,spot]
		starved.erase(army)
	return spot

# The whole land lies in the picture for a long time: out of the houses, then.
func column_door(army,u):
	var side=1 if army>=2 else 0
	var near=houses(side,g.RED if side else g.BASE,24.)
	if near.is_empty():return false
	var site=near[u.id%near.size()]
	walk_in(u,door_way(site),mini(queue(site),900),true)
	note(u.id,"door",site.p)
	return true

# --- on their way out --------------------------------------------------------------------

# Off the field and out of every list, without anybody being hurt. The body is
# still there: see leave().
func _strike(u):
	if u.garrison or u.reserved_watch:g.combat.watch.crew.casualty(u)
	if g.village:g.village.disengage(u)
	if g.fleet:g.fleet.release(u)
	g.waypoints.cancel(u)
	g.combat.unpin(u)
	g.chosen.erase(u)
	for party in g.groups.values():party.erase(u)
	if u.get("home_team",u.team)==0 and !u.get("mustered",false) and u.role!="echo":g.player_count-=1
	if g.mission:
		for key in ["caravan","small"]:
			if g.mission.state.has(key):g.mission.state[key].erase(u.id)
	u.hp=0.
	u.target=-1
	g.roster.erase(u.id)
	g.units.erase(u)
	u.halo.visible=false
	# Out of the drawn crowd first: it still holds this body.
	if g.get("crowd"):g.crowd.wake(u)

# Somebody else gets up in the very same place in the same moment.
func swap(u):
	note(u.id,"stay",u.p)
	_strike(u)
	u.node.queue_free()

# how "door": the house nearest to them, or `to`. "boat": the hull at `to`.
# "away": on along the road until nobody can see them.
func leave(u,how="door",to=null,boat=null):
	if !u or !g.by_id(u.id):return
	var at=u.p
	var team=int(u.team)
	_strike(u)
	note(u.id,how,at)
	if blind or !seen(at) or u.ship:
		u.node.queue_free()
		return
	var way=[at]
	var site=null
	if how=="door":
		var near=houses(team,to if to!=null else at,16.)
		if near.is_empty() and team<2:near=houses(1-team,at,12.)
		if near.is_empty():how="away"
		else:
			site=near[0]
			var back=door_way(site)
			back.reverse()
			way.append_array(Array(w.path(at,back[0])))
			way.append_array(back)
	elif how=="boat" and to!=null:
		var beach=w.nearest(to,4)
		if beach!=null:way.append_array(Array(w.path(at,beach)))
		way.append(to)
	if how=="away":way=_away(at)
	for mesh in u.node.find_children("*","MeshInstance3D",true,false):
		if mesh!=u.halo:mesh.set_meta("was",mesh.transparency)
	u.anim.play("Running",.15,Stride.pace(u))
	ghosts.append({"u":u,"way":way,"d":0.,"len":long(way),"end":how,"boat":boat,"yaw":u.yaw,"age":0.})

func _away(at):
	var to=hidden(at,at,1.,40.)
	return [at]+Array(w.path(at,to)) if to!=null else [at]

func _ghosts(dt):
	for i in range(ghosts.size()-1,-1,-1):
		var o=ghosts[i]
		var u=o.u
		if !is_instance_valid(u.node):
			ghosts.remove_at(i)
			continue
		o.age+=dt
		if o.has("seat"):continue
		o.d=minf(o.len,o.d+dt*1.5)
		var p=on(o.way,o.d)
		var next=on(o.way,o.d+.25)
		if next.distance_to(p)>.01:o.yaw=rotate_toward(o.yaw,PI*.5-p.angle_to_point(next),dt*9.)
		var b=w.frame(p)
		u.node.transform=Transform3D(b.rotated(b.y,o.yaw),w.spot(p,.012))
		var left=o.len-o.d
		if o.end=="door":g.rally.reveal(u,1.-clampf(left/.3,0.,1.))
		if left>.02:
			if o.end=="away" and o.age>.4 and !seen(p):_free(i)
			continue
		match o.end:
			"door":_free(i)
			"boat":
				if o.boat!=null and is_instance_valid(o.boat.node) and o.boat.get("live",true):
					var n=o.boat.get("seats",0)
					o.boat.seats=n+1
					u.node.reparent(o.boat.node,false)
					u.model.top_level=false
					u.node.transform=Transform3D(Basis(Vector3.UP,PI*.5+(.1 if n%2 else -.1)),[Vector3(-.76,.2,.16),Vector3(.15,.187,-.16),Vector3(.97,.204,.16),Vector3(.15,.187,.16),Vector3(-.76,.2,-.16),Vector3(.97,.204,-.16)][n%6])
					g.fleet.art.sit(u)
					o.boat.get_or_add("riders",[]).append(u.node)
					ghosts.remove_at(i)
				else:
					o.end="away"
					o.way=_away(p)
					o.len=long(o.way)
					o.d=0.
			_:
				if !seen(p):_free(i)
				elif o.age>2.:
					o.age=0.
					o.way=_away(p)
					o.len=long(o.way)
					o.d=0.
					if o.len<.5 and u.anim.current_animation=="Running":u.anim.play("idle",.2,.8)
					elif o.len>=.5:u.anim.play("Running",.15,Stride.pace(u))

func _free(i):
	var node=ghosts[i].u.node
	ghosts.remove_at(i)
	node.queue_free()

# --- painted boats -------------------------------------------------------------------------

# Boats that leave keep clear of each other and of every other hull. Which way
# one goes and when she starts is found out beforehand: the whole way is sailed
# in thought against all the others. One course is laid per picture, and who has
# none yet lies still. Pictures only, no rule ever reads this.
const WIDE=1.7          # between two hulls (abreast) where a course is laid
const TIGHT=1.25        # rather than this close she waits
const GLANCE=.4         # seconds between two looks along the way
const AHEAD=36.         # and how far ahead she looks
const STARTS=[0.,2.,4.5,7.5,11.]

# b: a row of story_props.gd whose story is over. She turns and goes.
func sail_on(b):
	drifters.append({"b":b,"way":[b.p],"len":0.,"d":0.,"speed":0.,"yaw":b.yaw,"wait":0.,"late":0.,"held":0.,"plan":true})
	note(-1,"sails",b.p)

# One moment of a boat under way: o has way, len, d, speed, yaw, late.
func _glide(o,dt):
	if o.late>0.:
		o.late-=dt
		return
	var p=on(o.way,o.d)
	var next=on(o.way,minf(o.len,o.d+.8))
	var turn=0.
	if next.distance_to(p)>.02:
		turn=angle_difference(o.yaw,-p.angle_to_point(next))
		o.yaw=rotate_toward(o.yaw,-p.angle_to_point(next),dt*.9)
	o.speed=move_toward(o.speed,2.5*clampf(1.4-absf(turn),0.,1.) if o.d<o.len-.1 else 0.,dt*1.2)
	o.d=minf(o.len,o.d+o.speed*dt)

# Where a boat will be, look by look: [[place, heading], ...].
func _foresee(way,late,yaw,speed=0.,d=0.)->Array:
	var o={"way":way,"len":long(way),"d":d,"speed":speed,"yaw":yaw,"late":late}
	var list=[[on(way,d),yaw]]
	for n in ceili(AHEAD/GLANCE):
		# In small steps: she turns while she gathers way.
		for i in 2:_glide(o,GLANCE*.5)
		list.append([on(way,o.d),o.yaw])
		if o.d>=o.len-.1:break
	return list

# The boats of the story and of the fleet: {id, p, h, v}. v is how they move.
var wakes={}
func _hulls_about(dt)->Array:
	var list=[]
	var m=g.mission
	if m and m.get("sails"):
		for b in m.sails.pool:
			if !b.live or b.deep>.12:continue
			var row={"id":b.node.get_instance_id(),"p":b.at,"h":b.yaw}
			if b.left>0. and b.way.size()>1:row.way=[b.way,b.left,minf(b.quick,5.5)]
			list.append(row)
	if fleet():
		for c in fleet().items:
			if !c.air and c.hp>.0 and fleet().afloat(c):list.append({"id":-c.id,"p":c.p,"h":c.heading})
	var now={}
	for row in list:
		var was=wakes.get(row.id)
		row.v=(row.p-was)/dt if was!=null and dt>0. and was.distance_to(row.p)<1. else Vector2.ZERO
		now[row.id]=row.p
	wakes=now
	return list

func _later(row,t):
	if row.has("way"):
		var full=long(row.way[0])
		var d=full-maxf(0.,row.way[1]-row.way[2]*t)
		var to=on(row.way[0],minf(full,d+.6))
		var p=on(row.way[0],d)
		return [p,-p.angle_to_point(to) if to.distance_to(p)>.05 else row.h]
	return [row.p+row.v*minf(t,9.),row.h]

# Out of sight, by several ways: nearest first.
func _ways_out(sea:Vector2,still:Array)->Array:
	var f=fleet()
	var list=[]
	for r in [12.,16.,21.,27.,34.,42.,52.,66.]:
		var here=[]
		for i in 20:
			var q=sea+Vector2.from_angle(TAU*(i+.5*fposmod(r,2.))/20.)*r
			if absf(q.x)>w.span*.5-2. or absf(q.y)>w.latitude_cap-1.5 or seen(q,OFF,MAST) or !f.deep.connected(sea,q):continue
			here.append(q)
		# A few of them, spread over all sides.
		var every=maxi(1,ceili(here.size()/6.))
		for i in range(0,here.size(),every):
			var way=passage(sea,here[i],still,WIDE+.2)
			if way.is_empty():continue
			var d=long([sea]+Array(way))
			if d<r*2.4+6.:list.append([d,[sea]+Array(way)])
		if list.size()>=5:break
	list.sort_custom(func(a,b):return a[0]<b[0])
	return list.slice(0,8)

func _lay(o,about):
	o.plan=false
	o.held=0.
	o.wait=0.
	var p=on(o.way,o.d)
	var f=fleet()
	var start=f.deep.nearby(p,3.) if f else null
	o.way=[p]
	o.len=0.
	o.d=0.
	o.speed=0.
	o.late=0.
	if start==null:return
	# Everybody else, look by look.
	var others=[]
	var still=[]
	for row in about:
		if row.p.distance_to(p)>50.:continue
		if row.v.length()<.05 and !row.has("way"):still.append([row.p,row.h])
		others.append(range(ceili(AHEAD/GLANCE)+1).map(func(n):return _later(row,n*GLANCE)))
	for e in drifters:
		if e==o or !is_instance_valid(e.b.node):continue
		others.append(_foresee(e.way,e.late,e.yaw,e.speed,e.d))
		if e.plan:still.append([on(e.way,e.d),e.yaw])
	var best=null
	var most=-1.
	for late in STARTS:
		for way in _choices(o,start,still):
			var mine=_foresee(way,late,o.yaw)
			var room=_least(mine,others)
			if room>most+.01:
				most=room
				best=[way,late]
			if room>=WIDE:break
		if most>=WIDE:break
	o.erase("ways")
	if best==null:return
	o.way=best[0]
	o.late=best[1]
	o.len=long(o.way)

func _choices(o,start,still):
	if !o.has("ways"):o.ways=_ways_out(start,still).map(func(row):return [o.way[0]]+row[1])
	return o.ways

# The least room between her and all the others while she is on her way. Whoever
# is closer than that from the beginning only must not come closer still.
func _least(mine,others)->float:
	var least=9.
	for line in others:
		var first=abreast(mine[0][0],mine[0][1],line[0][0],line[0][1])
		for n in range(1,mine.size()):
			var q=line[mini(n,line.size()-1)]
			if absf(q[0].y-mine[n][0].y)>6.:continue
			var d=abreast(mine[n][0],mine[n][1],q[0],q[1])
			if d<first-.02 or d>=WIDE:least=minf(least,d)
			first=maxf(minf(first,WIDE),d) if d<WIDE else WIDE
	return least

# Would she come too close to somebody there?
func _crowded(o,p,yaw,at,h,about)->bool:
	for row in about:
		var d=abreast(p,yaw,row.p,row.h)
		if d<TIGHT and d<abreast(at,h,row.p,row.h)-.0005:return true
	for e in drifters:
		if e==o:continue
		var q=on(e.way,e.d)
		var d=abreast(p,yaw,q,e.yaw)
		if d<TIGHT and d<abreast(at,h,q,e.yaw)-.0005:return true
	return false

# A boat of the story or the fleet comes right at her while she waits. They know
# nothing of her, so she gives way: to the side, as if somebody pushed her off.
const SHOVE=1.2
func _give_way(o,dt,about)->bool:
	var at=on(o.way,o.d)
	var close=about.filter(func(row):return row.v.length()>.05 and absf(row.p.y-at.y)<6. and abreast(at,o.yaw,row.p,row.h)<TIGHT)
	if close.is_empty():
		o.erase("shove")
		return false
	var room=func(p):
		var least=INF
		for row in about:
			if absf(row.p.y-p.y)<6.:least=minf(least,abreast(p,o.yaw,row.p,row.h)+.05*metres(p,row.p))
		for e in drifters:
			if e!=o:least=minf(least,abreast(p,o.yaw,on(e.way,e.d),e.yaw)+.05*metres(p,on(e.way,e.d)))
		return least
	var f=fleet()
	var best=null
	var most=room.call(at)
	for i in 16:
		var dir=Vector2.from_angle(TAU*i/16.)/Vector2(maxf(.3,cos(at.y/w.R)),1.)
		if f and !f.deep.open(at+dir*.5):continue
		var space=room.call(at+dir*.3)
		if space>most+.001:
			most=space
			best=dir
	if best==null:return false
	o.shove=move_toward(o.get("shove",0.),SHOVE,dt*2.)
	o.way=[at+best*o.shove*dt]
	o.len=0.
	o.d=0.
	o.speed=0.
	o.late=0.
	o.plan=false
	# As soon as the other one is past she looks for a new way out.
	o.wait=2.5
	return true

func _drift(dt):
	for i in range(drifters.size()-1,-1,-1):
		var o=drifters[i]
		if is_instance_valid(o.b.node):
			if seen(on(o.way,o.d),OFF,MAST):continue
			o.b.node.queue_free()
		drifters.remove_at(i)
	if drifters.is_empty():
		wakes.clear()
		return
	var about=_hulls_about(dt)
	for o in drifters:
		if !o.plan:continue
		_lay(o,about)
		break
	for o in drifters:
		var was=[o.d,o.yaw,o.speed,o.late]
		var at=on(o.way,o.d)
		var pushed=_give_way(o,dt,about)
		if !o.plan and !pushed:_glide(o,dt)
		if !pushed and (o.d!=was[0] or o.yaw!=was[1]) and _crowded(o,on(o.way,o.d),o.yaw,at,was[1],about):
			o.d=was[0]
			o.yaw=was[1]
			o.speed=maxf(0.,was[2]-dt*4.)
			o.held+=dt
			# They wait for each other, or somebody has lain down in her way.
			if o.held>5.:o.plan=true
		var p=on(o.way,o.d)
		o.b.p=p
		pose(o.b,p,o.yaw)
		if !o.plan and o.late<=0. and o.d>=o.len-.1:
			o.wait+=dt
			# The camera came along. Further out.
			if o.wait>3.:o.plan=true

func pose(b,p,yaw):
	var basis=w.frame(p)
	basis=basis.rotated(basis.y,yaw)
	var wave=g.water.hull(p,basis,1.94,g.elapsed)
	b.node.transform=wave

# --- clock -------------------------------------------------------------------------------------

func step():
	if g.tick_count%10==0:_boats()
func render(dt):
	frames+=1
	if blind:return
	if g.state=="pause":return
	if g.cinema and g.cinema.playing:
		# A cut: whoever was on the way out has gone.
		for o in ghosts:
			if is_instance_valid(o.u.node):o.u.node.queue_free()
		for o in drifters:
			if is_instance_valid(o.b.node):o.b.node.queue_free()
		ghosts.clear()
		drifters.clear()
		return
	if fleet():_mates()
	if !ghosts.is_empty():_ghosts(dt)
	if !drifters.is_empty():_drift(dt)
