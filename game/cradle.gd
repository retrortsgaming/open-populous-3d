extends RefCounted

# Warm beds. People left beside a finished lodge rest there: they mend, a
# little more Light gathers, and two or more of them bring a new family.
const NEAR=2.5
const WAIT=4.
const HEAL=1.5
const LIGHT=.02
const FIRST=70.
const FULL=45.
const ROOM=4
const CROWD=60
var g
var o
var progress={}
var resting={}
var births=[]
var born=[]
var idle={}

func _init(game,owner_ref):
	g=game
	o=owner_ref
	born=g.tribes.row_of(0)

func lodges():
	return g.village.sites.filter(func(s):return s.kind=="lodge" and s.state=="ready" and g.village.health(s)>.0) if g.village else []

func near(p):
	if p==null:return null
	for s in lodges():
		if s.team==g.row and s.p.distance_to(p)<s.r+.7:return s
	return null

func command(site,group):
	var people=group.filter(func(u):return u.team==g.row and !u.ship and u.role!="echo" and !u.garrison and u.hp>.0 and !u.get("mustered",false))
	if people.is_empty() or people.any(func(u):return u.role=="hand"):return false
	var sent=0
	var base=PI*.5-site.angle
	var taken=[]
	for u in people:
		var q=null
		for j in 22:
			var k=(j+1)>>1
			var at=site.p+Vector2.from_angle(base+(k if j%2 else -k)*.42)*(site.r+.62+.55*floorf(sent/9.))*o.vigils.metric(site.p)
			if !g.world.passable(at) or taken.any(func(t):return t.distance_squared_to(at)<.3):continue
			q=at
			break
		if q==null:break
		taken.append(q)
		g.waypoints.cancel(u)
		g.combat.unpin(u)
		if g.fleet:g.fleet.release(u)
		if g.order(u,q,u.hero):
			u.anchor=u.goal
			sent+=1
	if !sent:return false
	g.clickmark=site.p
	g.marking=1.25
	g.mixbus.pick("move")
	g.inform("Resting at the lodge   /   They heal here. With 2 or more, a new builder comes",3.)
	return true

func room(side):
	if g.shared:return g.tribes.room(side)
	if !side:return g.limit-g.player_count-g.training.size()-int(g.respawn>.0)
	var n=0
	for u in g.units:
		if u.role!="echo" and u.get("home_team",u.team):n+=1
	return g.village.beds[1]-n-g.tide.rival.s.trains.size()-int(g.tide.rival.s.returning>.0)

func people(side):
	var n=0
	for u in g.units:
		if u.role!="echo" and u.team==side:n+=1
	return n

# Runs twice a second. Everything here is slow on purpose.
func step():
	if g.tick_count%20 or !g.expedition or g.stage_index>=0:return
	var homes=lodges()
	resting={}
	if homes.is_empty():
		progress={}
		return
	var now={}
	for u in g.units:
		if u.ship or u.garrison or u.moving or u.foe or u.kneel or u.role in ["hand","echo"] or u.hp<=.0 or u.stun>.0 or u.home_phase:continue
		for s in homes:
			if s.team!=u.team or s.p.distance_squared_to(u.p)>pow(s.r+NEAR-1.,2.):continue
			var list=resting.get(s.id,[])
			if list.size()>=ROOM:continue
			now[u.id]=idle.get(u.id,g.tick_count)
			if (g.tick_count-now[u.id])*.025<WAIT:break
			list.append(u.id)
			resting[s.id]=list
			if u.hp<u.max:u.hp=minf(u.max,u.hp+HEAL*.5)
			if g.tribes.led(u.team):
				var home=g.tribes.tribe(u.team)
				home.mana=minf(150.,home.mana+LIGHT*.5)
			else:g.tide.rival.s.light=minf(150.,g.tide.rival.s.light+LIGHT*.5)
			break
	idle=now
	for s in homes:
		var n=resting.get(s.id,[]).size()
		if n<2:continue
		if room(s.team)<=0:continue
		progress[s.id]=progress.get(s.id,.0)+.5/wait(n,s.team)
		if progress[s.id]>=1.:
			progress[s.id]=.0
			_birth(s)
	for id in progress.keys():
		if !homes.any(func(s):return s.id==id):progress.erase(id)

# Seconds until n people at a lodge bring somebody new.
func wait(n,side)->float:
	return (FULL if n>=4 else FIRST)*(2. if people(side)>=CROWD else 1.)

func _birth(s):
	var q=null
	for j in 14:
		var at=s.p+Vector2.from_angle(PI*.5-s.angle+j*2.4)*(s.r+.75)
		if g.world.passable(at) and g.world.altitude(at)>.2:
			q=at
			break
	if q==null:return
	var u=g.spawn(q,s.team,false,"hand") if g.tribes.led(s.team) else g.rally.red("hand",q)
	if u==null:return
	born[s.team]+=1
	births.append({"p":s.p,"at":g.tick_count,"team":s.team})
	if births.size()>6:births.pop_front()
	g.fx.casting.grace(g.fx,u,Color("ffd68a"),2)
	if g.tribes.here(s.team):
		var was=g.row
		g.tribes.act(s.team)
		g.mixbus.welcome(u.p,"hand")
		g.inform("New builder   /   Came to your lodge for free",3.4)
		g.tribes.act(was)

func pack():
	# The rest clock counts too: a loaded match must not start it again.
	return {} if progress.is_empty() and born.max()==0 and idle.is_empty() else {"rev":1,"progress":progress.duplicate(),"born":born.duplicate(),"idle":idle.duplicate()}

static func valid(d,tick):
	if !(d is Dictionary):return false
	if d.is_empty():return true
	const F=preload("res://save_omens.gd")
	if d.get("rev")!=1 or !(d.get("progress") is Dictionary) or !(d.get("idle") is Dictionary) or !(d.get("born") is Array) or d.born.size()!=2:return false
	for id in d.progress:
		if !F.integer(id,1,100000) or !F.real_number(d.progress[id]) or d.progress[id]<.0 or d.progress[id]>1.:return false
	for id in d.idle:
		if !F.integer(id,1,1000000000) or !F.integer(d.idle[id],0,tick):return false
	return F.integer(d.born[0],0,100000) and F.integer(d.born[1],0,100000)

func restore(d):
	progress={} if d.is_empty() else d.progress.duplicate()
	idle={} if d.is_empty() else d.idle.duplicate()
	born=g.tribes.row_of(0) if d.is_empty() else d.born.duplicate()
	resting={}
	births=[]
