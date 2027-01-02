extends RefCounted

# A computer tribe at the landmarks: now and then, when it is quiet, it sends as
# many free people as one needs, lets them kneel until they have the gift, and
# calls them back when enemies come. How often: level.pray.
var g
var w
var b              # bot.gd

func _init(game,owner_ref):
	g=game
	w=g.world
	b=owner_ref

static func fresh()->Dictionary:
	return {"id":0,"ids":[],"since":.0,"until":.0,"at":.0,"next":-1.,"sent":0,"won":0}

func stones()->Array:
	return g.worship.vigils.stones.filter(func(s):return s.kind=="landmark") if g.worship else []

# Enemies who can fight, so near to p.
func threat(p:Vector2,r:float)->float:
	var n=.0
	for u in b.foes:
		if u.p.distance_squared_to(p)<r*r:n+=b.worth(u)
	return n

# How are those who are out?
func watch():
	var m=b.s.kneel
	if !m.id:return
	var s=g.worship.vigils.by_id(m.id)
	var crew=b.people(m.ids)
	m.ids=b.ids(crew)
	if s==null or s.rest>0 or crew.is_empty() or g.elapsed>m.until:
		var ours=s!=null and s.rest>0 and s.get("last",-1)==b.row
		m.won+=int(ours)
		return _leave(crew,b.level.pray[1] if ours else 45.)
	if b.s.alert and b.danger>=3. and crew[0].p.distance_to(b.home)<45.:return _leave(crew,60.)
	if threat(s.p,9.)>b.strength(crew)*1.3+1. or crew.size()*2<s.need:return _leave(crew,60.)
	# After a fight, or when a way was closed, they need to hear it again.
	if g.elapsed-m.at<7.:return
	var lazy=crew.filter(func(u):return u.vow!=s.id and !b.walking(u) and !b.fighting(u) and b.ready(u))
	if lazy.is_empty():return
	m.at=g.elapsed
	b.go(lazy,s.p)

func _leave(crew:Array,pause:float):
	var m=b.s.kneel
	m.id=0
	m.ids=[]
	m.next=g.elapsed+pause+b.dice(20)
	var free=crew.filter(func(u):return b.ready(u) and !b.fighting(u))
	if !free.is_empty():b.go(free,b._guard_place(),true)

func send(pool:Array)->bool:
	var m=b.s.kneel
	if m.next<.0:m.next=b.level.pray[0]+b.dice(30)
	if m.id or b.s.alert or g.elapsed<m.next:return false
	m.next=g.elapsed+9.
	var men=pool.filter(func(u):return !u.hero and !b.fighting(u) and u.hp>u.max*.45)
	var best=null
	var cost=INF
	for s in stones():
		if !g.worship.vigils.usable(s) or b.all.praying(b.row,s.id) or men.size()<s.need:continue
		if g.worship.stores.gifts(s.gift,b.row)>=g.worship.stores.KEEP.get(s.gift,1) or !w.reachable(b.home,s.p):continue
		var d=b.home.distance_to(s.p)
		if d<cost and threat(s.p,12.)<1.5:
			cost=d
			best=s
	if best==null:return false
	b.by_distance(men,best.p)
	var crew=men.slice(0,best.need)
	if !b.go(crew,best.p):return false
	m.id=best.id
	m.ids=b.ids(crew)
	m.since=g.elapsed
	m.at=g.elapsed
	m.until=g.elapsed+cost*1.7+best.ticks*.025*2.+20.
	m.sent+=1
	return true
