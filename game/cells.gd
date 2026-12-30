extends RefCounted

# The prison of the long match. A ring of tarred stakes with a gate, people
# locked in behind it and somebody on guard. Three people at the gate break
# its lock in eight seconds, one takes much longer, and nobody can work while
# an enemy stands close. How the gate works is in prison.gd.
const Prison=preload("res://prison.gd")
const NEED=Prison.NEED
const TICKS=320
const NEAR=3.75
const CLEAR=5.3
# Metres from the middle: the ring of stakes with its gate, where feet stay
# out, the closed cells.
const GATE=2.07
const WALL=2.34
const R=2.28
var g
var w
var o
var rows=[]

func _init(game,owner_ref):
	g=game
	w=g.world
	o=owner_ref

func add(p,camp=-1,held=[],holder=1):
	var row={"id":rows.size()+1,"p":p,"camp":camp,"held":held.duplicate(),"holder":holder,"work":.0,"open":-1,"guards":[]}
	rows.append(row)
	row.f=Prison.face(w,p,GATE,WALL,p.direction_to(g.RED if holder else g.BASE))
	Prison.shut(w,pen(row))
	o.vigils._clearing(p,R+1.3)
	for x in [-1.,.0,1.]:o.vigils._clearing(Prison.at(pen(row),x,WALL+.9),1.3)
	return row

func pen(row):
	return Prison.pen(w,row.p,row.f,GATE,WALL,R)

# Ticks until the last one is out, and until the ring is gone from the ground.
func gone_at(row):
	return row.open+row.out+Prison.STAND+Prison.SINK

func setup():
	var plan=w.profile.get("cells",null)
	if plan!=null:
		for c in plan:add(c.p,c.get("camp",-1),c.get("held",[]),c.get("holder",1))
		return
	if g.stage_index>=0 or !g.expedition:return
	# The white camp closest to the rivals starts the match behind stakes.
	var best=-1
	var d=INF
	var centre=Vector2.ZERO
	for camp in [1,2]:
		var folk=g.omens.settlers.filter(func(s):return s.camp==camp and s.state=="free")
		if folk.size()<3:continue
		var mid=(folk[0].p+folk[1].p+folk[2].p)/3.
		var gap=mid.distance_to(g.RED)
		if gap<d:
			d=gap
			best=camp
			centre=mid
	if best<0:return
	for s in o.vigils.stones:
		if s.p.distance_to(centre)<4.6:return
	for gate in g.gates:
		if gate.p.distance_to(centre)<3.4:return
	# On a corner of the walking grid the ground closes evenly round the ring,
	# and the camp stands where that ring lies level and dry.
	var shift=_plot(centre)-centre
	for s in g.omens.settlers:
		if s.camp==best and s.state=="free":s.p+=shift
	var row=add(centre+shift,best)
	for i in 2:
		# Beside the gate, where they leave the way to it open.
		var q=w.nearest(Prison.at(pen(row),1.05*(i*2-1),WALL+.45),4)
		if q==null:continue
		var u=g.spawn(q,1,false,"guardian")
		if u==null:continue
		u.raid_role="jailer"
		u.anchor=q
		u.yaw=atan2(row.f.x,row.f.y)
		g.place_unit(u)
		row.guards.append(u.id)

# The most level ground for the whole ring close to where the camp was.
func _plot(centre:Vector2)->Vector2:
	var best=(centre*2.).round()*.5
	var value=INF
	for y in range(-7,8):
		for x in range(-7,8):
			var p=((centre+Vector2(x,y)*.5)*2.).round()*.5
			var cost=.10*p.distance_to(centre)
			if cost>=value:continue
			if w.occupied.any(func(b):return b[0].distance_to(p)<b[1]+WALL+.6):continue
			if o.vigils.stones.any(func(s):return s.p.distance_to(p)<4.6) or g.gates.any(func(s):return s.p.distance_to(p)<4.4):continue
			if w.BRIDGES.any(func(s):return s.distance_to(p)<4.) or g.basin.close(p):continue
			if g.omens.settlers.any(func(s):return s.p.distance_to(p)<WALL+.5 and s.p.distance_to(centre)>2.6):continue
			var h=w.altitude(p)
			var k=Prison.metric(w,p)
			var worst=.0
			for i in 16:
				for r in [1.1,GATE,WALL+.6]:
					var q=p+Vector2.from_angle(i*TAU/16.)*r*k
					var here=w.altitude(q)
					worst=maxf(worst,absf(here-h)*(.7 if r>GATE else 1.))
					if here<.3 or !w.passable(q):cost+=.5
			cost+=3.*worst
			if cost<value:
				value=cost
				best=p
	return best

func closed(row):
	return row.open<0

func standing(row):
	return row.open<0 or !row.get("gone",false)

func near(p,margin=.7):
	for row in rows:
		if closed(row) and p!=null and ((p-row.p)/Prison.metric(w,row.p)).length()<R+margin:return row
	return null

func command(row,group):
	var door=pen(row)
	var step=Prison.doorstep(w,door)
	var side:int=group[0].team if (g.mp_active and !group.is_empty()) else 0
	var people=group.filter(func(u):return u.team==side and !u.ship and u.role!="echo" and !u.garrison and u.hp>.0 and w.reachable(u.p,step))
	if people.is_empty():
		if side==(g.local_team if g.mp_active else 0):g.reject("No land route to the prison.")
		return false
	for u in people:
		g.waypoints.cancel(u)
		g.combat.unpin(u)
		if g.fleet:g.fleet.release(u)
		if g.village and u.role=="hand":
			g.village.clear_job(u)
			u.auto_work=false
	if !Prison.gather(g,door,people):
		g.reject("No clear path to the gate.")
		return false
	g.clickmark=step
	g.marking=1.25
	g.mixbus.pick("move")
	g.inform("To the prison gate   /   Three people break the lock in eight seconds",3.2)
	return true

# How many are breaking the lock, or -1 while somebody guards it. Whoever
# rests near the ring but not at its gate is led there.
func workers(row):
	var door=pen(row)
	var crew=[]
	var idlers=[]
	for u in g.units:
		if !Prison.free_hand(u):continue
		var d=u.p.distance_squared_to(row.p)
		if u.team==row.holder:
			# Whoever is shut up in there themselves guards nothing.
			if d<CLEAR*CLEAR and Prison.local(door,u.p).length()>GATE:return -1
		elif d<NEAR*NEAR and Prison.idle(u):
			if Prison.at_gate(door,u):crew.append(u)
			elif u.role!="echo" and !u.kneel and !u.transport:idlers.append(u)
	if crew.size()<NEED and !idlers.is_empty() and (g.tick_count+row.id)%20<4:Prison.lead(g,door,idlers,crew.size(),NEED)
	row.crew=crew.slice(0,4).map(func(u):return u.id)
	return crew.size()

func step():
	for row in rows:
		if row.get("gone",false):continue
		var door=pen(row)
		if !near_cache.has(row.id):near_cache[row.id]={}
		var since=-1 if closed(row) else g.tick_count-row.open
		var last=Prison.hold_off(g,door,near_cache[row.id],since,row.out+Prison.STAND if since>=0 else 0)
		if last>0:row.out=mini(maxi(row.out,last),4000)
		if !beats.has(row.id):beats[row.id]={}
		Prison.lay_off(g,beats[row.id])
		if since>=0:
			_empty(row,door)
			continue
		if (g.tick_count+row.id)%4==0:row.hands=workers(row)
		var n=row.get("hands",0)
		if n<=0:
			if n==0:row.work=maxf(.0,row.work-.5)
			continue
		var pace:float=o.vigils.pace(n,NEED)
		Prison.beat(beats[row.id],(TICKS-row.work)/pace)
		Prison.labour(g,door,row.get("crew",[]).map(func(id):return g.by_id(id)).filter(func(u):return u!=null),beats[row.id])
		row.work+=pace
		if beats[row.id].hit:g.mixbus.spot("cell_work",Prison.at(door,.0,GATE),.34,.5,row.id+7600)
		if row.work>=TICKS:_open(row)
var near_cache={}
# Where each crew is in its pull. Not saved: a loaded match starts a new one.
var beats={}

# The bar has dropped. The door swings, they come out one behind the other,
# and the empty ring sinks into the ground.
func _empty(row,door):
	var t=g.tick_count-row.open
	Prison.step_back(g,door,t)
	if t==Prison.SWING[0]:g.mixbus.spot("door_open",Prison.at(door,.0,GATE),.55,.4,row.id+7640)
	if t<row.out and t>=24 and t%8==0:Prison.make_way(g,door)
	if t==row.out+Prison.STAND:g.mixbus.spot("collapse",row.p,.34,.4,row.id+7680,"sx_framefall")
	if g.tick_count>=gone_at(row):
		row.gone=true
		near_cache.erase(row.id)
		beats.erase(row.id)
		Prison.clear(w,door)

func _open(row):
	var door=pen(row)
	var lock=Prison.at(door,.4,GATE)
	row.open=g.tick_count
	row.out=Prison.SWING[1]
	row.erase("crew")
	g.shake.hit("crack",lock,.5)
	g.fx.burst(lock,g.GOLD,.9,12,.6)
	g.mixbus.spot("ropes",lock,.6,.2)
	g.mixbus.spot("hut",lock,.5,.2,row.id+7620)
	g.mixbus.spot("capture",row.p,.5,.4)
	Prison.let_go(g,door)
	var side=1-row.holder
	var freed=[]
	if row.camp>=0:
		for s in g.omens.settlers:
			if s.camp!=row.camp or s.state!="free" or ((g.mp_active or side==0) and g.get_unit_count(side)>=96):continue
			var u=g.spawn(s.p,side,false,"hand" if g.expedition else "guardian")
			if u==null:continue
			u.yaw=s.yaw
			s.state="joined"
			g.omens.view.welcome(s,u)
			freed.append([u,s.p])
	for i in row.held.size():
		var u=g.spawn(row.p,side,false,row.held[i])
		if u:freed.append([u,Prison.at(door,(.42+.05*(i%3))*sin(i*2.4+.6),-.35-.6*fposmod(i*.618,1.))])
	# Whoever stands closest to the door goes first.
	freed.sort_custom(func(a,b):return Prison.local(door,a[1]).y>Prison.local(door,b[1]).y)
	var n=freed.size()
	for i in n:
		row.out=maxi(row.out,Prison.send_out(g,door,freed[i][0],freed[i][1],Prison.FIRST+Prison.GAP*i))
		Prison.spread(g,door,freed[i][0])
	if !side and n:g.mixbus.welcome(row.p,"camp",n)
	g.inform("The gate is open   /   %d people are free and with you"%n if !side else "The rivals have freed their people.",4.5)

func pack():
	return {} if rows.is_empty() else {"rev":1,"rows":rows.duplicate(true)}

static func valid(d,tick):
	if !(d is Dictionary):return false
	if d.is_empty():return true
	const F=preload("res://save_omens.gd")
	if d.get("rev")!=1 or !(d.get("rows") is Array) or d.rows.size()>8:return false
	for r in d.rows:
		if !(r is Dictionary) or !F.integer(r.get("id"),1,8) or !F.point(r.get("p")) or !F.integer(r.get("camp"),-1,2) or !F.integer(r.get("holder"),0,1):return false
		if !F.real_number(r.get("work")) or r.work<.0 or r.work>TICKS+1. or !F.integer(r.get("open"),-1,tick):return false
		if !F.references(r.get("guards")) or !(r.get("held") is Array) or r.held.size()>12:return false
		for role in r.held:
			if role not in ["hand","guardian","slinger","mender"]:return false
		# A prison saved before it had a gate says nothing about one.
		if r.has("f") and (!F.point(r.f) or absf(r.f.length()-1.)>.01):return false
		if r.has("out") and !F.integer(r.out,0,4000):return false
		if r.has("gone") and !(r.gone is bool):return false
		if r.has("crew") and !F.references(r.crew):return false
	return true

func restore(d):
	rows=[] if d.is_empty() else d.rows.duplicate(true)
	near_cache.clear()
	beats.clear()
	for row in rows:
		if !row.has("f"):
			row.f=Prison.face(w,row.p,GATE,WALL,row.p.direction_to(g.RED if row.holder else g.BASE))
			# In the old way the whole ring fell at once.
			if row.open>=0:row.gone=true
		if !row.has("out"):row.out=0
		if standing(row):Prison.shut(w,pen(row))
