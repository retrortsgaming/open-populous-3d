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
var next_tick:Array=[0,0]
var posts={} # unit id -> {p: where they stood, foe: whom they were sent after, side: team}

func _init(game):
	g=game

func home_pos(side:int)->Vector2:
	return g.get_home(side) if g.has_method("get_home") else (g.RED if side else g.BASE)

func raiders(p,r,side:int=0)->Array:
	var out=[]
	for u in g.units:
		if u.team==side or u.hp<=.0 or u.ship or u.veil or u.untouchable or u.garrison or u.drown>.0:continue
		if u.p.distance_squared_to(p)<r*r:out.append(u)
	return out

func at_ease(u,side:int=0)->bool:
	if u.team!=side or u.hero or !g.combat.fighter(u) or u.pin or u.foe or u.order or u.index<u.route.size():return false
	if !u.chain.is_empty() or u.kneel or u.get("vow_on",false) or u.get("mustered",false) or u.get("trance",0) or u.stun>.0:return false
	if g.mission and g.mission.is_guest(u):return false
	if u.has("stay") and u.p.distance_squared_to(u.stay)<9.:return false
	return u.p.distance_squared_to(home_pos(side))<HOME*HOME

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
func alarm(p,side:int=0):
	if side!=0 and !g.mp_active:return
	var hpos:=home_pos(side)
	if g.tick_count<next_tick[side] or g.state!="play" or p.distance_squared_to(hpos)>HOME*HOME:return
	next_tick[side]=g.tick_count+HZ
	if g.mission and g.mission.truce():return
	var foes=raiders(p,NEAR,side)
	if foes.is_empty():return
	var list=g.units.filter(func(u):return at_ease(u,side))
	list.sort_custom(func(a,b):return a.p.distance_squared_to(p)<b.p.distance_squared_to(p))
	var sent=0
	for u in list.slice(0,foes.size()*2+2):
		if _send(u,foes,u.p,side):sent+=1
	if sent>1 and (!g.mp_active or side==g.local_team):g.mixbus.pick("move")

func _send(u,foes,post,side:int=0)->bool:
	var foe=nearest(u,foes)
	if !foe or !g.combat.lock(u,"unit",foe.id):return false
	posts[u.id]={"p":post,"foe":foe.id,"side":side}
	return true

func step():
	if posts.is_empty() or g.tick_count%20:return
	var foes_by_side:Array=[null,null]
	var ids:=posts.keys()
	ids.sort()
	for id in ids:
		var row=posts[id]
		var side:int=int(row.get("side",0))
		var hpos:=home_pos(side)
		var u=g.by_id(id)
		# Dead, aboard, or somebody gave a new order in the meantime.
		if u==null or !g.combat.fighter(u) or u.order or !u.chain.is_empty() or (u.pin and (u.pin!=row.foe or u.pin_type!="unit")):
			posts.erase(id)
			continue
		var foe=g.by_id(row.foe)
		if u.pin and foe and foe.hp>.0 and foe.p.distance_squared_to(hpos)<FAR*FAR:continue
		if u.pin:g.combat.unpin(u)
		if foes_by_side[side]==null:foes_by_side[side]=raiders(hpos,NEAR+4.,side)
		if !foes_by_side[side].is_empty() and _send(u,foes_by_side[side],row.p,side):continue
		posts.erase(id)
		g.combat.stop_attack(u)
		g.order(u,row.p)
