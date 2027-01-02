extends RefCounted

# A shore casts its own wave. The same chosen transect is shown while
# aiming, frozen on release, saved and followed at fixed simulation steps.
const SPEED=3.65
const WARNING=.82
const TAIL=1.38
const CUTOFF=3.25
const PROBES=28
const LENGTHS=[.64,1.56,2.52,3.55,4.76,6.03,7.42,8.85,10.45]
const WATER=[.62,1.34,2.05,2.86]
const BANK=[.67,1.7,2.65]
const SHOULDERS=[-3.6,-1.7,1.7,3.6]
var g
var w
var recent=null
var revision=-1
var cached={}
var directions=[]
var target_limit:Vector2

func _init(game):
	g=game
	w=g.world
	var extent=w.get("span")
	var metres=float(extent) if extent!=null else 256.
	# Leave one probe length to the chart seam, and two more metres
	# where the shoulders converge at the pole. Only targeting is gated.
	target_limit=Vector2(metres*.5-11.,metres*.25-13.)
	for j in PROBES:directions.append(Vector2.from_angle(j*TAU/PROBES))

func path(p):
	if p==null or absf(p.y)>target_limit.y or absf(p.x)>target_limit.x:return {}
	if recent==p and revision==w.revision and w.edits.is_empty():return cached
	recent=p
	cached={}
	revision=w.revision if w.edits.is_empty() else -1
	var height=w.altitude(p)
	if height>=CUTOFF:return cached
	var water=height<-.1
	var best=100.
	var pick=Vector2.ZERO
	var shore=.0
	var position=Vector2.ZERO
	# Equally short gulfs can be noisy as one moves the pointer. Prefer
	# room for the shoulders and depth at the source over a tiny pool.
	for dir in directions:
		var candidate=.0
		var behind=.0
		for distance in LENGTHS:
			if behind>=best:break
			var h=w.altitude(p+dir*distance)
			if (!water and h<-.11) or (water and h>.13 and h<CUTOFF):
				candidate=distance
				break
			if !water and h>=CUTOFF:break
			behind=distance
		if candidate==.0:continue
		var target=p+dir*candidate
		var start=p if water else target
		var inland=dir if water else -dir
		var bank=target if water else p
		var penalty=.0
		var water_run=0.
		var dry_run=0.
		for reach in WATER:
			var h=w.altitude(start-inland*reach)
			if h>-.055:break
			water_run=reach
		for length in BANK:
			var h=w.altitude(bank+inland*length)
			if h<.05 or h>CUTOFF:break
			dry_run=length
		if !water and water_run<.5:continue
		if water and dry_run<.5:continue
		penalty=.24*(2.86-water_run)+.22*(2.65-dry_run)
		if behind+penalty>=best:continue
		start-=inland*water_run
		var width=0
		for across in SHOULDERS:
			if w.altitude(start+inland.orthogonal()*across)<-.08:width+=1
		penalty+=.21*(4-width)
		if behind+penalty>=best:continue
		for f in 3:
			var half=(behind+candidate)*.5
			var mid=w.altitude(p+dir*half)
			if (mid<.0)==water:behind=half
			else:candidate=half
		if candidate+penalty>=best:continue
		best=candidate+penalty
		pick=inland
		position=start
		shore=water_run+candidate if water else (p-start).length()-candidate
	if pick.length_squared()<.3:return cached
	# A crest hits the chosen point and rolls five steps farther inland.
	var focus=(p-position).dot(pick)
	var travel=maxf(9.4,maxf(shore+5.25,focus+4.9))
	var limit=travel
	for step in range(1,ceili(travel*2.)):
		var h=w.altitude(position+pick*(step*.5))
		if h>=CUTOFF:
			limit=minf(travel,step*.5)
			break
	if limit<focus-.16 or limit<2.1:return cached
	cached={"start":position,"dir":pick,"travel":limit,"target":p,"shore":clampf(shore,.0,limit)}
	return cached

func begin(z):
	var plan=path(z.p)
	if plan.is_empty():return false
	z.merge(plan,true)
	z.p=z.start
	z.next=99.
	z.travelled=.0
	z.life=WARNING+z.travel/SPEED+TAIL
	z.hits={}
	z.rise=false
	z.struck=false
	z.doused=0
	z.toppled=0
	z.stamp_at=.0
	z.blocked=0
	return true

func strength(z,offset):
	var lane=clampi(roundi(offset/z.r*5.),-5,5)
	if z.blocked&(1<<(lane+5)):return .0
	return 1.-.32*smoothstep(.57,1.,absf(offset)/z.r)

# The hull footprint can be wider than its pivot. Near the fringe
# give a survivor a glancing blow instead of killing it on first touch.
func contact(z,p,margin=.0):
	if !z.rise or z.age>z.life-TAIL+.022:return .0
	var q=p-z.p
	var x=q.dot(z.dir)
	var y=z.dir.cross(q)
	if x<-.83-margin or x>.68+margin or absf(y)>z.r+margin:return .0
	if w.altitude(p)>=CUTOFF:return .0
	return strength(z,y)
func velocity(z,off,scale0):
	return z.dir.rotated(.129*off/z.r)*scale0

func shore_hit(z):
	z.struck=true
	g.shake.hit("landfall",z.p,1.,z.dir)
	g.mixbus.spot("splash",z.p,.55,.49,z.token)
	g.mixbus.s45.struck(g.mixbus,"wave",z.p,.55,z.token)
	if g.tribes.here(z.side):g.tribes.tell(z.side,"Tsunami   /   The breaker reached land",1.3)

func process(z,fires):
	if g.mixbus.has_method("follow"):
		g.mixbus.follow("wave",z.p,smoothstep(.0,.63,z.age)*smoothstep(.0,1.54,z.life-z.age),z.token)
	if z.age<WARNING:return
	if !z.rise:
		z.rise=true
		g.shake.hit("breaker",z.start,1.,z.dir)
	var next=(z.age-WARNING)*SPEED
	if next>z.travel+.07:return
	z.travelled=minf(z.travel,next)
	z.p=z.start+z.dir*z.travelled
	if !z.struck and z.travelled>=z.shore:shore_hit(z)
	var tangent=Vector2(-z.dir.y,z.dir.x)
	# Kick a lane out of the wave if high ground interrupts the rush.
	# Each foot of the front solves its own contact with the terrain.
	if z.travelled>=z.stamp_at:
		z.stamp_at=z.travelled+.42
		for k in range(-5,6):
			var across=z.r*k*.2
			var p=z.p+tangent*across
			if w.altitude(p)>=CUTOFF:z.blocked|=1<<(k+5)
			var power=strength(z,across)
			if power<=0.:continue
			z.toppled+=g.bodies.blast(p,.693,89.*power,velocity(z,across,4.38),z.side,true,true,z.hits,"wave")
		if g.get("aftermath"):g.aftermath.sweep(z)
	# Test exact sweeps of the moving front. Touch each body only once.
	# Ship passengers remain sheltered until the craft itself fails.
	for u in g.units.duplicate():
		if u.hp<=0 or u.ship or z.hits.has(u.id) or g.tribes.spares(z.side,u.team,true):continue
		var point:Vector2=g.bodies.target_point(u)
		var q=point-z.p
		var drift=q.dot(z.dir)
		if drift<-.72 or drift>.54:continue
		var across=q.dot(tangent)
		if absf(across)>z.r:continue
		var k=strength(z,across)
		if k<=0. or w.altitude(point)>=CUTOFF:continue
		z.hits[u.id]=true
		var speed=velocity(z,across,6.3*k)
		g.bodies.launch(u,speed,1.16*k,.81,"tsunami")
		g.hurt(u,41.*k,false,speed,"wave")
	if g.wildlife:
		for a in g.wildlife.wolves.duplicate():
			var key="wolf_"+str(a.id)
			if a.hp<=.0 or z.hits.has(key):continue
			var q=a.p-z.p
			var drift=q.dot(z.dir)
			var across=q.dot(tangent)
			if drift<-.72 or drift>.54 or absf(across)>z.r:continue
			var k=strength(z,across)
			if k<=0. or w.altitude(a.p)>=CUTOFF:continue
			z.hits[key]=true
			var speed=velocity(z,across,6.3*k)
			g.wildlife.toss(a,speed,1.*k)
			g.wildlife.damage(a,41.*k,speed,"wave")
	if g.water:g.water.scenery_hit(z)
	if g.fleet:
		for c in g.fleet.items.duplicate():
			var key="hull_"+str(c.id)
			if c.hp<=.0 or z.hits.has(key) or g.tribes.spares(z.side,c.team,true):continue
			if c.air and c.alt>maxf(.0,w.altitude(c.p))+1.64:continue
			var power=contact(z,c.p,.37)
			if power<=.0:continue
			z.hits[key]=true
			# A new shipwreck already accounts for escaping passengers.
			for id in c.passengers:z.hits[id]=true
			var direct=!c.air and power>=.82
			g.fleet.damage(c,c.max+1. if direct else 93.*power)
			g.rites.contacts.hit(c.p,"wave",z.dir,1.98 if direct else 1.57,.14)
			g.shake.hit("hull",c.p,1. if direct else .49,z.dir)
	z.doused+=fires.wash(z)
