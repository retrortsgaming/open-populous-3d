extends RefCounted

# Wolves of a shared match, part of its rules (forest_pack.gd). Every tribe has the
# same: dens at the same turned place of the map, equally far from its hearth, filled
# up at the same tick. The packs hunt the tribes in turn. All of it follows from the
# clock, the seed and the world, never from a camera (net/world_mark.gd checks it).
const Maps=preload("res://net/shared_maps.gd")
const HZ=40
# map: [dens of a tribe, wolves in each, do they go hunting]. Maps that are not here have none.
const PACKS={
	"twin_valleys":[2,3,true],"moon_lake":[2,3,true],
	"three_peaks":[1,4,true],"three_rivers":[1,4,true],
	"white_pass":[1,4,true],"red_river":[1,3,true],
	"long_caravan":[1,3,true],"fire_mountain":[1,3,true],
	"dry_wells":[1,3,true],
	"two_shores":[1,2,false],"great_plain":[1,2,false]}
const PEACE=240*HZ      # nobody is bitten before
const ROUND=220*HZ      # every tribe is hunted once in this time at most
const PATIENCE=45*HZ    # so long a pack waits for somebody out in the open
const REFILL=120*HZ     # a thinned pack is whole again at these ticks
const NEAR=19.          # metres from the hearth at least
const BEST=26.          # and about so far if the wood allows it
const RANGE=42.        # farther from the den nobody is hunted
var pack
var g
var plan=[]
var dens=[]             # [row][den] -> place, row by row the same place of the drawing
var refill=HZ
var turns=0

func _init(p):
	pack=p
	g=pack.g
	plan=PACKS.get(g.world.match_map.get("id",""),[])
	if !plan.is_empty():seek_dens()

func on()->bool:return !dens.is_empty()

func stamp()->Array:
	return [refill,turns,pack.next_id,pack.hunt.next,pack.hunt.ids,pack.hunt.prey,pack.hunt.until,pack.hunt.n]

# --- where they live -----------------------------------------------------------

func fit(p)->bool:
	if !pack.open_ground(p) or !pack.timber(p,3 if plan[2] else 1):return false
	for k in plan[1]:
		var q=bed(p,k)
		if !pack.dry(q) or pack.trunk(q) or pack.protected_at(q) or !pack.connected(p,q):return false
	return true

func bed(p,k)->Vector2:return p+(Vector2.from_angle(k*2.1)*1.12 if k else Vector2.ZERO)

# Trees come in copies, one for every tribe, so a place of the drawing that is good
# on all its copies gives everybody the same den.
func seek_dens():
	var m=g.world.match_map
	var ways:Array=Maps.TURNS[m.turn]
	var home=Vector2(m.home[0],m.home[1])
	pack.refresh()
	var found=[]
	for i in pack.trees:
		var o=g.world.props[i]
		var place=Maps.fold(m,o.p)
		if place[2]!=0:continue
		for k in 3:
			var q=(Vector2(place[0])+Vector2.from_angle(k*TAU/3.+.4)*1.05).snappedf(1./64.)
			var far=q.distance_to(home)
			if far<(NEAR if plan[2] else NEAR-3.) or absf(q.y)>48. or border(m,q)<(7. if plan[2] else 4.):continue
			var at=ways.map(func(way):return Maps.turn(way,q))
			if g.gates.any(func(gate):return at[0].distance_to(gate.p)<(9. if plan[2] else 7.)) or at.any(func(p):return !fit(p)):continue
			found.append([absf(far-BEST)-(4. if at.all(func(p):return pack.timber(p,6)) else .0),q,at])
			break
	found.sort_custom(func(a,b):return a[0]<b[0] or a[0]==b[0] and (a[1].x<b[1].x or a[1].x==b[1].x and a[1].y<b[1].y))
	var got=[]
	for f in found:
		if got.size()>=plan[0]:break
		if got.all(func(b):return b[1].distance_to(f[1])>14.):got.append(f)
	for row in ways.size() if !got.is_empty() else 0:dens.append(got.map(func(f):return f[2][row]))

# Metres to the land of the next tribe.
static func border(m:Dictionary,q:Vector2)->float:
	return minf(absf(q.x),absf(q.y)) if m.turn=="mirror" else Maps.fold(m,Maps.turn(Maps.TURNS[m.turn][0],q))[1]

# --- the clock -----------------------------------------------------------------

func step():
	if g.tick_count%20==0:
		for a in pack.wolves:
			if a.get("out",false) and a.hp>.0 and !a.leaving and !pack.hunts(a):homeward(a)
	if g.tick_count%HZ:return
	if g.tick_count>=refill:fill()
	if plan[2] and g.tick_count>=PEACE and pack.hunt.ids.is_empty():take_turn()

func of(row,den=-1)->Array:
	return pack.wolves.filter(func(a):return a.tribe==row and (den<0 or a.lair==den) and a.hp>.0 and !a.leaving)

# All packs in one go or none, so nobody's wood stays empty because another's was full.
func fill():
	var need=0
	for row in dens.size():
		for k in dens[row].size():need+=plan[1]-of(row,k).size()
	if pack.wolves.size()+need>pack.MOST or !pack.hunt.ids.is_empty():
		refill+=10*HZ
		return
	refill+=REFILL
	for row in dens.size():
		for k in dens[row].size():
			var p=dens[row][k]
			if !fit(p) or g.porter.near_people(p,-6.):continue
			for n in range(of(row,k).size(),plan[1]):
				var a=pack.spawn(bed(p,n),p,n%2,true)
				if !a:continue
				a.tribe=row
				a.lair=k

# --- the hunt ------------------------------------------------------------------

func hunted()->int:return posmod(turns+g.map_seed,g.tribes.n)

# One tribe after the other. A turn nobody can be hunted in is over all the same.
func take_turn():
	var slot=ROUND/g.tribes.n
	var began=PEACE+turns*slot
	if g.tick_count<began:return
	var row=hunted()
	if g.tick_count>=began+PATIENCE or !g.tribes.alive(row):
		turns+=1
		return
	var team=[]
	for k in dens[row].size():
		team=of(row,k).filter(func(a):return !a.get("out",false) and !a.target and a.mode!="fall")
		if team.size()>=2:break
	if team.size()<2:return
	var den=team[0].den
	var u=prey_of(row,den,RANGE)
	if !u:return
	team=team.slice(0,3)
	for a in team:a.out=true
	turns+=1
	pack.hunt={"next":PEACE+turns*slot,"ids":team.map(func(a):return a.id),"prey":u.id,"until":g.tick_count+pack.HUNT_TIME,"n":turns}
	pack.voice(team[0],"warn")
	if g.tribes.here(row):g.tribes.tell(row,"Wolves are hunting your people.   /   Click to look",5.,u.p)

# Whoever is nearest and stands where wolves can get at him.
func prey_of(row,from,far,but=null):
	var best=null
	for u in pack.game_for(row):
		if u==but:continue
		var d=u.p.distance_squared_to(from)
		if d<far*far and (!best or d<best.p.distance_squared_to(from)) and in_reach(u.p) and g.world.reachable(from,u.p):best=u
	return best

func in_reach(p)->bool:
	var n=0
	for k in 8:n+=int(pack.connected(p+Vector2.from_angle(k*TAU/8.)*1.3,p))
	return n>=3

# Their man got home or up a rock: another of his people out there will do. Until
# one comes they wait where they are.
func turn_to(team,but=null):
	if team.is_empty() or g.tick_count>=pack.hunt.until:return null
	var u=prey_of(team[0].tribe,team[0].p,26.,but)
	if u:pack.hunt.prey=u.id
	return u

# The hunt is over: back into the wood, the way they came.
func call_off(team):
	var busy=false
	for a in team:
		if (a.target or a.mode=="feed") and g.tick_count<pack.hunt.until+200:busy=true
		elif a.target:pack.retreat(a)
	if !busy:pack.hunt.ids=[]

func homeward(a):
	var den=dens[a.tribe][a.lair]
	if a.target or a.mode=="feed" or a.get("toss",0)>0:return
	if a.p.distance_squared_to(den)<9. and pack.connected(a.p,den):
		a.den=den
		a.out=false
		a.mode="return"
		return
	a.calm=50 # nobody is hunted on the way home
	# Shut in, or walking on the spot: it fades, the pack is whole again later.
	a.lost=a.get("lost",0)+1 if !pack.lead(a,den) or a.p.distance_squared_to(a.get("mark",a.p+Vector2.ONE))<.04 else 0
	a.mark=a.p
	if a.lost>12:a.leaving=true
