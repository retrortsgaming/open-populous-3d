extends RefCounted

# A chain contains only local destinations and a direction, never scene
# references or a cached navigation corridor. A patrol retraces the same
# sequence in reverse, avoiding shortcuts across newly opened water.
const MAX_MARKS=8
const REACH=.39
const WAIT=4.
var g
var w
var owners={}
var active=0
var warning=.0

func _init(game):
	g=game
	w=g.world

# Men stand upright on this small globe. A flank steeper than 42
# degrees can leave a boot buried and another hanging over the slope.
# Only adjust explicit ground orders. The nav grid, attacks, builders,
# shrine assignments, surviving paths and transport jobs stay exact.
const HALF_SOLE=.115
const EAST=Vector2(HALF_SOLE,.0)
const SOUTH=Vector2(.0,HALF_SOLE)
const DIRECTIONS=[
	Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP,
	Vector2(.707107,.707107),Vector2(-.707107,.707107),Vector2(-.707107,-.707107),Vector2(.707107,-.707107),
	Vector2(.92388,.382683),Vector2(-.382683,.92388),Vector2(-.92388,-.382683),Vector2(.382683,-.92388),
	Vector2(.382683,.92388),Vector2(-.92388,.382683),Vector2(-.382683,-.92388),Vector2(.92388,-.382683)]

func grade(p:Vector2,h:float,check_edges=false)->float:
	var e=w.altitude(p+EAST)
	var west=w.altitude(p-EAST)
	var s=w.altitude(p+SOUTH)
	var n=w.altitude(p-SOUTH)
	# Scale the local grid by latitude and elevation. The squared
	# tangent avoids per-candidate normalized vectors or angle calls.
	var dy=HALF_SOLE*2.*(1.+h/w.R)
	var dx=dy*maxf(.04,cos(p.y/w.R))
	var x=(maxf(.0,e)-maxf(.0,west))/dx
	var y=(maxf(.0,s)-maxf(.0,n))/dy
	if check_edges:
		# A sharp ridge can look level if the toes hang on both sides.
		if minf(minf(e,west),minf(s,n))<.09:return 10.
		if maxf(absf(e-h),absf(west-h))>dx*.47 or maxf(absf(n-h),absf(s-h))>dy*.47:return 10.
	return x*x+y*y

func same_bank(p:Vector2,q:Vector2)->bool:
	# A nearby beach across even a single-cell cut is not equivalent.
	# Follow the same diagonal corner rule as the walkable grid.
	var cell=Vector2i((p*2.).round())
	var count=maxi(1,ceili(p.distance_to(q)*5.))
	for k in count:
		var step=p.lerp(q,(k+1.)/count)
		if !w.passable(step) or w.altitude(step)<.13:return false
		var b=Vector2i((step*2.).round())
		if b.x!=cell.x and b.y!=cell.y:
			if w.nav.is_point_solid(Vector2i(b.x,cell.y)) or w.nav.is_point_solid(Vector2i(cell.x,b.y)):return false
		cell=b
	return true

func stance(raw:Vector2)->Vector2:
	if !w.passable(raw):return raw
	var h=w.altitude(raw)
	if h<.13 or grade(raw,h)<.81073:return raw
	var best=raw
	var best_cost=INF
	# Prefer level positions within one and a half map units. A moderate
	# slope is a fallback. Resolve ties in fixed compass order.
	for radius in [.30,.57,.86,1.16,1.48]:
		if best_cost<radius*radius:break
		for heading in DIRECTIONS:
			var q:Vector2=raw+heading*radius
			if !w.passable(q):continue
			var y=w.altitude(q)
			if y<.13 or absf(h-y)>1.65:continue
			var incline=grade(q,y,true)
			if incline>.61:continue
			var cost=radius*radius+.34*(h-y)*(h-y)+.34*incline
			if incline>.39:cost+=.68
			if cost>=best_cost or !same_bank(raw,q):continue
			best=q
			best_cost=cost
	return best

func cancel(u):
	if u.get("chain",{}).is_empty():return
	owners.erase(u.id)
	active=owners.size()
	u.chain={}

func resume():
	owners.clear()
	for u in g.units:
		var plan=u.get("chain",{})
		if plan.is_empty():continue
		if (!g.mp_active and u.team) or u.ship or u.transport or u.get("garrison",0) or u.get("reserved_watch",0) or u.role=="echo" or plan.get("marks",[]).is_empty() or plan.index< -1 or plan.index>=plan.marks.size():
			u.chain={}
			continue
		owners[u.id]=true
		if !plan.has("version"):plan.version=w.revision
		if !plan.has("check"):plan.check=g.elapsed
	active=owners.size()

func badge(u):
	var plan=u.get("chain",{})
	if plan.is_empty():return ""
	if plan.waiting:return "Route blocked"
	if plan.has("stone"):return "Kneeling" if u.kneel else ("At the stone" if u.p.distance_squared_to(plan.actual)<=REACH*REACH else "To the stone")
	if plan.has("fire"):return "On watch" if plan.lit>=0 else "To camp"
	if plan.loop:return "Patrol "+str(plan.marks.size())
	return "Route "+str(plan.marks.size()-plan.index)

func points(u):
	var a=[]
	var plan=u.get("chain",{})
	if plan.is_empty():return a
	if plan.has("stone") and u.p.distance_squared_to(plan.actual)<=REACH*REACH:return a
	if plan.has("fire") and plan.lit>=0 and u.p.distance_squared_to(plan.actual)<=REACH*REACH:return a
	if plan.direction>0:
		for i in range(plan.index,plan.marks.size()):
			if i>=0:a.append(plan.marks[i])
		if plan.loop:
			for i in range(plan.marks.size()-2,-1,-1):a.append(plan.marks[i])
			a.append(plan.origin)
	else:
		for i in range(plan.index,-1,-1):a.append(plan.marks[i])
		a.append(plan.origin)
		for p in plan.marks:a.append(p)
	return a

func destination(plan):
	return plan.origin if plan.index<0 else plan.marks[plan.index]

func blocked(u,plan):
	u.index=0
	u.route=PackedVector2Array()
	u.order=false
	var new_block=!plan.waiting
	plan.waiting=true
	plan.version=w.revision
	plan.retry=g.elapsed+WAIT+.072*(u.id%11)
	if new_block and g.elapsed>=warning:
		warning=g.elapsed+8.
		g.inform("Route blocked. Reopen the way or press Backspace to stop.",3.1)
		g.mixbus.fx("warn",.38,4.)

func dispatch(u,plan):
	var to=destination(plan)
	plan.version=w.revision
	plan.check=g.elapsed+.09
	# If builders cover a marked point, reach the edge of that
	# foundation. Never skip a point that was swallowed by water.
	var end=to
	if w.altitude(to)<.09:
		blocked(u,plan)
		return false
	if !w.passable(to):
		var radius=.75
		for pair in w.occupied:
			if pair[0].distance_to(to)<=pair[1]+.15:
				radius=pair[1]+.78
				break
		end=w.nearest(to,ceili(2.*radius))
		if end==null or end.distance_to(to)>radius:
			blocked(u,plan)
			return false
	if !g.order(u,end,u.role=="hand"):
		blocked(u,plan)
		return false
	plan.waiting=false
	plan.actual=end
	u.anchor=end
	return true

# A sentry uses a normal attack-move order. The single mark is a
# personal spot at the fire, including after an automatic pursuit.
func sentry(u,center,spot,lit):
	g.combat.unpin(u)
	if g.village and u.role=="hand":
		g.village.clear_job(u)
		u.auto_work=false
	if !g.order(u,spot,u.role=="hand"):return false
	u.anchor=spot
	u.chain={"origin":u.p,"marks":[spot],"index":0,"direction":1,"loop":false,"actual":spot,
		"version":w.revision,"check":g.elapsed+.09,"waiting":false,"retry":.0,"fire":center,"lit":lit}
	owners[u.id]=true
	active=owners.size()
	return true

func join(u,p,patrol,preview=false,side=-1):
	var team_side:int=side if side>=0 else (g.local_team if g.mp_active else 0)
	if u.team!=team_side or u.ship or u.get("garrison",0) or u.get("reserved_watch",0) or u.role=="echo" or u.hp<=0 or u.get("drown",.0)>0. or u.get("panic",0) or u.get("home_phase",0):return -1
	var old=u.get("chain",{})
	# Appending to a permanent stop would silently strand the new order.
	var leaving=old.has("fire") or old.has("stone")
	if leaving:old={}
	var fresh=old.is_empty()
	var lifted=u.air>.0 or u.ragdoll or u.debark>.0
	if fresh and lifted:return -5
	var inherit=fresh and !leaving and !u.transport and u.role!="hand" and !u.pin and (u.auto_chase or u.index<u.route.size())
	var plan=old.duplicate(true) if !fresh else {"origin":u.p,"marks":[],"index":0,"direction":1,"loop":false,"actual":u.p,
		"version":w.revision,"check":g.elapsed,"waiting":false,"retry":.0}
	if inherit:
		var previous=u.anchor if u.auto_chase else u.goal
		var point=w.nearest(previous,3)
		if point!=null and u.p.distance_squared_to(point)>.16:
			plan.marks.append(point)
			plan.actual=point
		else:inherit=false
	if !fresh and !plan.loop and plan.index>0:
		# Appending to the remaining route during a fall is fine, but
		# patrols can only turn back at an established ground position.
		plan.origin=plan.marks[plan.index-1] if lifted else u.p
		plan.marks=plan.marks.slice(plan.index)
		plan.index=0
	var last=plan.marks.back() if !plan.marks.is_empty() else u.p
	var same=p.distance_squared_to(last)<.23
	if same and (!patrol or plan.marks.is_empty() or plan.loop):return -2
	if !same:
		if plan.marks.size()>=MAX_MARKS:return -3
		if !w.reachable(last,p):return -4
		plan.marks.append(p)
	if patrol:plan.loop=true
	if preview:return plan.marks.size()
	if fresh:
		if !inherit or !u.auto_chase:g.combat.unpin(u)
		if g.fleet and u.transport:g.fleet.release(u)
		if g.village and u.role=="hand":
			g.village.clear_job(u)
			u.auto_work=false
	u.chain=plan
	owners[u.id]=true
	if fresh and !inherit:dispatch(u,plan)
	elif fresh:
		plan.check=g.elapsed+.08
		u.anchor=plan.actual
	return plan.marks.size()

func preview(p,patrol=false)->bool:
	return propose(p,patrol,true)

func command(p,patrol=false,side=-1,unit_group=null):
	if g.get("journal_hook"):g.trace_intent("waypoint",p,"",patrol)
	propose(p,patrol,false,side,unit_group)

func propose(p,patrol,probe,side=-1,unit_group=null)->bool:
	var team_side:int=side if side>=0 else (g.local_team if g.mp_active else 0)
	var src:Array=unit_group if unit_group!=null else g.chosen
	if p==null or src.is_empty():return false
	if g.basin.close(p):
		if !probe and team_side==(g.local_team if g.mp_active else 0):g.reject("Choose an island outside Oracle Basin.")
		return false
	var shrine=false
	for gate in g.gates:
		if gate.p.distance_squared_to(p)<7.29:
			p=gate.p
			shrine=true
			break
	if !shrine and w.altitude(p)<.12:
		if !probe and team_side==(g.local_team if g.mp_active else 0):g.reject("Mark dry ground. Raise a crossing first.")
		return false
	var largest=0
	var accepted=0
	var refused=-1
	var target=p
	var source=src.duplicate()
	for j in source.size():
		var radial=Vector2.from_angle(2.4*j)*(1.85+minf(1.59,.094*j) if shrine else .52*sqrt(j))
		var aim=w.nearest(p+radial,3)
		if aim==null or w.altitude(aim)<.12 or aim.distance_to(p)>(3.68 if shrine else maxf(1.8,radial.length()+.46)):
			aim=w.nearest(p,4)
		if aim==null or w.altitude(aim)<.12:continue
		if !shrine:
			aim=stance(aim)
			if source.size()==1:target=aim
		var n=join(source[j],aim,patrol,probe,team_side)
		if n>0:
			if probe:return true
			accepted+=1
			largest=maxi(largest,n)
		else:refused=mini(refused,n)
	if probe:return false
	active=owners.size()
	if !accepted:
		if team_side==(g.local_team if g.mp_active else 0):
			g.reject({-5:"Wait for landing or recovery to start a route.",-4:"No route between those points. Raise a crossing.",-3:"Route full. Eight stops per person.",-2:"Choose a point farther along."}.get(refused,"Select people standing on land."))
		return false
	if team_side==(g.local_team if g.mp_active else 0):
		g.clickmark=target
		g.marking=1.25
		g.mixbus.say("move")
		g.mixbus.pick("move")
		var title="Patrol" if patrol else "Queued"
		var stops="1 stop" if largest==1 else str(largest)+" stops"
		g.inform("%s   /   %d of %d   /   %s   /   Backspace to halt"%[title,accepted,source.size(),stops],2.3)
	return true

func step(_dt):
	if !active:return
	for id in owners.keys():
		var u=g.by_id(id)
		if !u:
			owners.erase(id)
			continue
		var a=u.get("chain",{})
		if a.is_empty():
			owners.erase(id)
			continue
		if (!g.mp_active and u.team) or u.ship or u.transport or u.get("garrison",0) or u.get("reserved_watch",0) or u.pin or u.hp<=0 or (u.role=="hand" and u.auto_work):
			cancel(u)
			continue
		if a.check>g.elapsed:continue
		a.check=g.elapsed+.11
		if u.air>0 or u.debark>0 or u.stun>0 or u.get("drown",.0)>0. or u.get("ragdoll",false) or u.get("panic",0) or u.get("home_phase",0) or u.auto_chase or u.delay>.0 or u.cast>.0:continue
		if a.waiting:
			if a.version!=w.revision or g.elapsed>=a.retry:dispatch(u,a)
			continue
		if u.index<u.route.size():continue
		var target=destination(a)
		var moved=a.version!=w.revision and (w.altitude(target)<.09 or a.actual==null or a.actual.distance_squared_to(target)>.58)
		if moved or a.actual==null or u.p.distance_squared_to(a.actual)>REACH*REACH:
			dispatch(u,a)
			continue
		if a.has("fire") or a.has("stone"):
			u.anchor=a.actual
			continue
		a.index+=a.direction
		if a.index>=a.marks.size():
			if !a.loop:
				cancel(u)
				continue
			a.direction=-1
			a.index=a.marks.size()-2
		elif a.index< -1:
			a.direction=1
			a.index=0
		dispatch(u,a)
	active=owners.size()
