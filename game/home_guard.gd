extends RefCounted

# The hearth burns and nobody has to be told twice. Fighters who stand about at
# home run to whoever is attacking it, each to the nearest, and go back to
# where they stood once it is quiet. People with an order, a patrol, a prayer
# or a part in the story keep it, and the Navigator is never risked.
# Nothing here is saved: the next blow after a load calls them again.
const HZ=40
const HOME=26.
const NEAR=11.
const FAR=24.
var g
var next=0
var posts={} # unit id -> {p: where they stood, foe: whom they were sent after, air: that is a balloon}
var next_air=0

func _init(game):
	g=game

func raiders(p,r)->Array:
	var out=[]
	for u in g.units:
		if !g.tribes.is_enemy(g.row,u.team) or u.hp<=.0 or u.ship or u.veil or u.untouchable or u.garrison or u.drown>.0:continue
		if u.p.distance_squared_to(p)<r*r:out.append(u)
	return out

func at_ease(u)->bool:
	if u.team!=g.row or u.hero or !g.combat.fighter(u) or u.pin or u.foe or u.order or u.index<u.route.size():return false
	if !u.chain.is_empty() or u.kneel or u.get("vow_on",false) or u.get("mustered",false) or u.get("trance",0) or u.stun>.0:return false
	if g.mission and g.mission.is_guest(u):return false
	if u.has("stay") and u.p.distance_squared_to(u.stay)<9.:return false
	return u.p.distance_squared_to(g.tribes.now.home)<HOME*HOME

func nearest(u,foes):
	var best=null
	var d=INF
	for foe in foes:
		var far=foe.p.distance_squared_to(u.p)
		if far<d and g.world.reachable(u.p,foe.p):
			d=far
			best=foe
	return best

# Something of ours at home was hit at p.
func alarm(p):
	if g.tick_count<next or g.state!="play" or p.distance_squared_to(g.tribes.now.home)>HOME*HOME:return
	next=g.tick_count+HZ
	if g.mission and g.mission.truce():return
	var foes=raiders(p,NEAR)
	if foes.is_empty():return
	var list=g.units.filter(at_ease)
	list.sort_custom(func(a,b):return a.p.distance_squared_to(p)<b.p.distance_squared_to(p))
	var sent=0
	for u in list.slice(0,foes.size()*2+2):
		if _send(u,foes,u.p):sent+=1
	if sent>1:g.mixbus.pick("move")

# A balloon shoots at our people or houses at home, from farther than anybody on the
# ground reaches. Idle archers walk under it and shoot back. Only in a match with others.
const BOWS=4
func alarm_air(p,c):
	if g.tick_count<next_air or g.state!="play" or p.distance_squared_to(g.tribes.now.home)>HOME*HOME:return
	next_air=g.tick_count+HZ
	var list=g.units.filter(func(u):return u.role=="slinger" and at_ease(u))
	list.sort_custom(func(a,b):
		var da=a.p.distance_squared_to(c.p)
		var db=b.p.distance_squared_to(c.p)
		return da<db or da==db and a.id<b.id)
	var busy=posts.values().filter(func(row):return row.get("air",false) and row.foe==c.id).size()
	for u in list.slice(0,maxi(0,BOWS-busy)):_send_air(u,c,u.p)

func _send_air(u,c,post)->bool:
	var under=g.world.nearest(c.p.move_toward(u.p,g.combat.REACH.slinger*.67),3)
	if under==null or !g.world.reachable(u.p,under) or !g.combat.lock(u,"craft",c.id):return false
	posts[u.id]={"p":post,"foe":c.id,"air":true}
	return true

func _send(u,foes,post)->bool:
	var foe=nearest(u,foes)
	if !foe or !g.combat.lock(u,"unit",foe.id):return false
	posts[u.id]={"p":post,"foe":foe.id}
	return true

func step():
	if posts.is_empty() or g.tick_count%20:return
	var foes=null
	for id in posts.keys():
		var row=posts[id]
		var u=g.by_id(id)
		# Dead, aboard, or somebody gave a new order in the meantime.
		if u==null or !g.combat.fighter(u) or u.order or !u.chain.is_empty() or (u.pin and (u.pin!=row.foe or u.pin_type!=("craft" if row.get("air",false) else "unit"))):
			posts.erase(id)
			continue
		if row.get("air",false):
			var c=g.fleet.get_craft(row.foe) if g.fleet else null
			if u.pin and c and c.hp>.0 and c.p.distance_squared_to(g.tribes.now.home)<(HOME+12.)*(HOME+12.):continue
			if u.pin:g.combat.unpin(u)
			posts.erase(id)
			g.combat.stop_attack(u)
			g.order(u,row.p)
			continue
		var foe=g.by_id(row.foe)
		if u.pin and foe and foe.hp>.0 and foe.p.distance_squared_to(g.tribes.now.home)<FAR*FAR:continue
		if u.pin:g.combat.unpin(u)
		if foes==null:foes=raiders(g.tribes.now.home,NEAR+4.)
		if !foes.is_empty() and _send(u,foes,row.p):continue
		posts.erase(id)
		g.combat.stop_attack(u)
		g.order(u,row.p)
