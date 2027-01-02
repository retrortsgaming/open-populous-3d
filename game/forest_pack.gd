extends RefCounted

# Wolves have their own ID space. They do not enter either roster, reserve
# beds, count toward a raid or contribute to a gate. Decisions are made at
# 40 Hz, never from camera distance, audio admission or animation frames.
const HZ=40
const WAIT=90*HZ
const HEALTH=34.
const BITE=20
const CONTACT=13
const REACH=.73
const DEAD=4.2          # seconds a dead wolf lies there, about as long as dead people do
# A wolf is long: it keeps its distance along the whole line from rump to nose.
const NOSE=.27          # how far the nose is before its middle
const RUMP=.25          # and the hind end behind it
const ROOM=.21          # two wolves, line to line
const BODY=.19          # a wolf and the middle of a person
const STAND=.54         # where it stops before the one it hunts
const SIDE=1.3          # radians between two that hunt the same one
const SEEK=3.65
const LEASH=8.5
const GIVE_UP=7.6       # metres it runs after somebody before it lets go
# A pack hunts one together. It closes in on all sides, then goes in, two at a
# time, pulls its prey down and stays on it until it is over. Guests of a story
# and the Navigator are bitten but never pulled down.
const RING=1.42         # how far from its prey it circles
const CIRCLE=84         # ticks a ring takes at most to close
const RUSH=2.5          # metres a second behind somebody who walks away
const LUNGE=2.9         # metres a second in a leap
const PACK_REST=40      # ticks between two bites of a wolf that is not alone
const DOWN_STAND=.42    # it stands closer to one who lies there
const DOWN_REACH=.86
const TEETH={"guardian":6.,"navigator":5.}
const TOOTH=7.          # for everybody else
const TEAR=6.           # and for one on the ground
const FALLS=.56         # share of health at which two pull somebody down
const FALLS_ALONE=.4    # at which one manages it
const FALLS_FIGHTER=.3  # and at which a fighter goes down, for a pack only
const MEAL=124          # ticks over the fallen one
const DRAG=.55          # metres it drags the body
const FIRE=5.5          # no wolf comes closer to a burning fire
const PEACE=240*HZ      # nobody is attacked in the first four minutes of a match
# While snow lies there are more of them, and now and then a pack goes hunting:
# never in the first four minutes, and only after people out in the open.
const COLD_LIVE=8       # living in the wood at once, instead of four
const COLD_LAST=60      # and so many in one match at most
const COLD_WAKE=35*HZ
const HUNT_WAIT=PEACE
const HUNT_REST=200*HZ
const HUNT_LOOK=5*HZ     # nobody worth it out there: look again then
const STUCK=7*HZ         # a pack that comes no nearer for so long takes somebody else
const LONELY=3.5         # worth(): unarmed and nearly alone, what a pack looks for first
const EASY=7.            # and the most it sets out for
const FRIGHT=5.2         # metres from a bite at which workers drop their work and run
const PANIC=64           # ticks nobody can call them back
const CALM=130           # the longest a wolf stays calm, for the check of a save
const HUNT_AGAIN=40*HZ   # after a try at which nobody was bitten
const ARROW=1.35        # an arrow goes deep
const SHY=104            # ticks an arrow keeps it off
const PATIENCE=9*HZ      # how long it waits for somebody to come out again
const HUNT_TIME=55*HZ
const MOST=12
const MODES=["idle","walk","alert","chase","bite","return","fall","feed"]
const EMPTY=[]
const TILE=8.
const GROVE=4.5
var g
var land
var art
var wolves=[]
var next_id=1
var enabled=false
var wake=0
var cursor=0
var mask=0
# These indices are derived entirely from the chart. They hold no timers.
var trees=[]
var woods={}
var zones={}
var refuges={}           # the smaller ground a hunting pack still stays away from
var posts={}             # where the free settlers of a camp stood at first
var peace=PEACE
var warned=-9999         # tick of the last word about teeth, for the player only
var lanes=[]
var stamp=[]
# Mission 4 sets these from its own saved facts. Bold animals come out of
# the wood and respect nothing but fire: embers holds Vector3(x,y,radius).
var bold=false
var jaws=null           # where the teeth close while a bite lands, for its sparks
var embers=[]
# The pack that hunts: who, whom, until when, and how many hunts there were.
var hunt={}
var passed=true          # a wood was left out because it was in the picture
var fair=null            # the packs of a shared match, the same for every tribe

func _init(game,visible=true):
	g=game
	land=g.world
	enabled=g.stage_index not in [0,1]
	wake=g.tick_count+WAIT
	hunt=_quiet()
	# Index once while the map is loading. Do not scan the whole wood on
	# the first tick of an encounter.
	if enabled:index_trees()
	if g.shared:fair=preload("res://net/shared_wolves.gd").new(self)
	if enabled and visible and DisplayServer.get_name()!="headless":
		art=preload("res://grey_wolf.gd").new(g)
		art.warm()

func render(dt):
	if art:art.render(wolves,dt)

func get_id(id):
	for a in wolves:
		if a.id==id and a.hp>0.:return a
	return null

# It stands still with its nose up. The pause belongs to the simulation, pose
# and sound to the art, which lets it sing at night only.
func howl(a,story=false):
	if !a or a.hp<=.0 or a.target or a.mode in ["return","fall"]:return false
	rest(a)
	a.rest=230
	if art and g.climate.state.x>.35:art.howl(a.id,story)
	return true

func voice(a,kind):
	if g.mixbus and g.mixbus.has_method("wolf"):g.mixbus.wolf(a.p,a.id,kind)

# A building protects a border around its footprint from the frame's
# first tick. Recruited settlers still leave a permanent safe campsite.
func protect(p,r,near=0.):
	_guard(zones,p,r)
	if near>.0:_guard(refuges,p,near)

func _guard(zones,p,r):
	var lo=Vector2i(((p-Vector2.ONE*r)/TILE).floor())
	var hi=Vector2i(((p+Vector2.ONE*r)/TILE).floor())
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			var key=Vector2i(x,y)
			if !zones.has(key):zones[key]=[]
			zones[key].append(Vector3(p.x,p.y,r*r))

func refresh():
	var size0=g.village.next_site if g.village else 0
	var tower_id=g.combat.watch.next_id if g.combat else 0
	if (!stamp.is_empty() and stamp[0]==g.tick_count/HZ and stamp[1]==land.revision and stamp[2]==land.occupied.size()
		and stamp[3]==g.outposts.next and stamp[4]==g.outposts.broken and stamp[5]==size0
		and stamp[6]==tower_id and stamp[7]==g.climate.towers.size() and stamp[8]==g.omens.settlers.size()):return
	stamp=[g.tick_count/HZ,land.revision,land.occupied.size(),g.outposts.next,g.outposts.broken,size0,tower_id,g.climate.towers.size(),g.omens.settlers.size()]
	zones.clear()
	refuges.clear()
	lanes.clear()
	for home in land.homes:
		protect(home,12.,5.2)
		for gate in g.gates:lanes.append([home,gate.p])
	for gate in g.gates:protect(gate.p,7.5,7.5 if g.mission else 0.)
	for p in g.active_crossings:protect(p,6.)
	if land.match_map.is_empty():lanes.append([g.GATES[0],g.GATES[1]])
	else:
		for i in g.gates.size():
			for j in i:lanes.append([g.gates[j].p,g.gates[i].p])
	if g.expedition and land.match_map.is_empty():
		for gate in g.GATES:lanes.append([gate,land.CROWN])
		lanes.append([land.CROWN,land.REACH])
	protect(land.VENT,6.,6.)
	for guest in g.omens.settlers:
		# The camp is safe, not the one who has left it.
		if guest.state=="free" and !posts.has(guest.id):posts[guest.id]=guest.p
		if guest.state in ["free","joined"]:protect(guest.p if guest.state=="joined" else posts[guest.id],7.5 if bold or guest.state=="joined" else 3.6,3.6)
	for foot in land.occupied:protect(foot[0],5.5+foot[1])
	for r in g.outposts.records:
		if r.alive:protect(r.p,5.5+r.scale,2.+r.scale)
	for tower in g.climate.towers:
		if tower.hp>0.:protect(tower.p,6.6,6.6)
	if g.village:
		for site in g.village.sites:
			# A house is a refuge once it stands. Whoever still builds it is out in the open.
			if site.state!="ruin":protect(site.p,5.5+site.r,.0 if site.state=="building" else (6.6 if site.kind=="lookout" else .7+site.r))
	if g.council:
		for z in g.council.circles.values():
			if z.lit>=0:protect(z.p,FIRE,FIRE)

func safe(p):
	refresh()
	return protected_at(p)

func protected_at(p):
	if bold:
		for e in embers:
			if p.distance_squared_to(Vector2(e.x,e.y))<e.z*e.z:return true
		return false
	for area in zones.get(Vector2i((p/TILE).floor()),EMPTY):
		if p.distance_squared_to(Vector2(area.x,area.y))<=area.z:return true
	return false

# Where this wolf does not go. One that hunts comes much closer to the houses, but
# not to a fire, a lookout or a hearth.
func off_limits(a,p):
	if bold or !(hunts(a) or a.get("out",false)):return protected_at(p)
	return sheltered(p)

func sheltered(p):
	if bold:return protected_at(p)
	for area in refuges.get(Vector2i((p/TILE).floor()),EMPTY):
		if p.distance_squared_to(Vector2(area.x,area.y))<=area.z:return true
	return false

func in_lane(p,radius):
	if bold:return false
	for line in lanes:
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,line[0],line[1]))<radius*radius:return true
	return false

# The main trees precede all decorative undergrowth on every chart.
# Only immutable indices are cached. Check standing timber at the moment
# a den is chosen, and regularly afterwards if a cutter clears the wood.
func index_trees():
	for i in land.props.size():
		var o=land.props[i]
		if o.small:break
		if o.kind!=land.oak and o.kind!=land.trees:continue
		trees.append(i)
		var key=Vector2i((o.p/GROVE).floor())
		if !woods.has(key):woods[key]=[]
		woods[key].append(i)

func standing(o):
	return !o.get("cleared",false) and o.size>=.42 and land.prop_factor(o,land.altitude(o.p))>=.38

func timber(p,minimum):
	var key=Vector2i((p/GROVE).floor())
	var count=0
	for x in range(key.x-1,key.x+2):
		for y in range(key.y-1,key.y+2):
			for i in woods.get(Vector2i(x,y),EMPTY):
				var o=land.props[i]
				if p.distance_squared_to(o.p)>GROVE*GROVE or !standing(o):continue
				count+=1
				if count>=minimum:return true
	return false

# The field grid treats trees as permeable to formations. A stalking
# animal is narrow enough to wind around a trunk instead. Read the
# live scale so felling or flooding a tree opens the gap immediately.
func trunk(p):
	var lo=Vector2i(((p-Vector2.ONE*.32)/GROVE).floor())
	var hi=Vector2i(((p+Vector2.ONE*.32)/GROVE).floor())
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			for i in woods.get(Vector2i(x,y),EMPTY):
				var o=land.props[i]
				var r=.145+.125*o.size
				if p.distance_squared_to(o.p)<r*r and standing(o):return true
	return false

# A good place to stop: the whole animal stands in the open, with its head
# out of the crowns and all four paws on the same ground. Only the choice of
# where to pause asks this. Hunting and going home take any dry ground.
func roomy(p):
	var lo=Vector2i(((p-Vector2.ONE*1.3)/GROVE).floor())
	var hi=Vector2i(((p+Vector2.ONE*1.3)/GROVE).floor())
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			for i in woods.get(Vector2i(x,y),EMPTY):
				var o=land.props[i]
				var r=minf(1.3,.58+.42*o.size)
				if p.distance_squared_to(o.p)<r*r and standing(o):return false
	var h=land.altitude(p)
	for k in 8:
		var q=p+Vector2.from_angle(k*TAU/8.)*.5
		if !dry(q) or absf(land.altitude(q)-h)>.21:return false
	return true

func dry(p):
	return absf(p.y)<=land.latitude_cap and land.passable(p) and land.altitude(p)>=.16

# At less than six metres a forest pursuit has no reason to cross a
# channel, go around a mountain or cut diagonally through closed cells.
func connected(a,b):
	if a.distance_squared_to(b)>64.:return false
	var count=maxi(1,ceili(a.distance_to(b)*5.))
	var prev=Vector2i((a*2.).round())
	var h=land.altitude(a)
	var stride=maxf(.04,a.distance_to(b)/float(count))
	for i in range(1,count+1):
		var p=a.lerp(b,float(i)/float(count))
		var current=Vector2i((p*2.).round())
		if !land.passable(p) or trunk(p):return false
		if current.x!=prev.x and current.y!=prev.y:
			if land.nav.is_point_solid(Vector2i(prev.x,current.y)) or land.nav.is_point_solid(Vector2i(current.x,prev.y)):return false
		var height=land.altitude(p)
		if height<.16 or absf(height-h)>stride*.89+.018:return false
		h=height
		prev=current
	return true

# A straight way to somebody who stands at p. The last half metre does not count: a
# woodcutter leans at a trunk and a builder at a wall, and neither keeps teeth away.
func gets_to(from,p)->bool:
	return from.distance_squared_to(p)<.3 or connected(from,p.move_toward(from,.5))

func open_ground(p):
	return !protected_at(p) and land.passable(p) and land.altitude(p)>.38 and !in_lane(p,5.2) and !trunk(p)

# One bit for the land of every tribe that has a den.
func full()->int:return (1<<g.tribes.n)-1

func den_at(o,cold=false):
	if !standing(o):return false
	var axis=Vector2.from_angle(o.spin)
	var p=o.p+axis*.91
	var side=1 if p.distance_squared_to(g.BASE)<p.distance_squared_to(g.RED) else 2
	if g.shared:side=1<<g.tribes.nearest(p)
	if (!cold and mask&side) or !open_ground(p):return false
	# In sight of a camp of settlers perhaps, never in the middle of it.
	for guest in g.omens.settlers:
		if guest.state=="free" and guest.p.distance_squared_to(p)<5.2*5.2:return false
	var mate=p+axis.orthogonal()*1.08
	if !open_ground(mate) or protected_at(p.lerp(mate,.5)) or !connected(p,mate) or !timber(p,3):return false
	for a in wolves:
		if a.den.distance_squared_to(p)<(13.*13. if cold else 22.*22.):return false
	for u in g.units:
		if u.hp>0. and u.p.distance_squared_to(p)<9.*9.:return false
	# A retreat needs an open stretch of the same bank.
	if !connected(p,p+axis*1.35) or !connected(p,p-axis.orthogonal()*1.35):return false
	mask|=side
	spawn(p,p,0,cold)
	spawn(mate,p,1,cold)
	return true

func settle():
	if bold:return
	if mask==full() or g.tick_count<wake:return
	if trees.is_empty() or cursor>=trees.size():
		# Woods that were in the picture get another turn.
		if passed and !trees.is_empty():
			passed=false
			cursor=0
			wake=g.tick_count+HZ
		else:mask=full()
		return
	# Bound the search. One pair at most in each half of a world,
	# separated in space and time. A dead animal is never replaced.
	for i in 4:
		if cursor>=trees.size():break
		var n=posmod(g.map_seed*41+cursor,trees.size())
		cursor+=1
		# Not while the player looks at that very wood: try the next one. It used
		# to wait for this one, and a player who stayed there never met a wolf.
		if g.porter and g.porter.seen(land.props[trees[n]].p,2.5):
			passed=true
			continue
		if den_at(land.props[trees[n]]):
			wake=g.tick_count+(COLD_WAKE if snowy() else 135*HZ)
			break

# Snow on the ground by the match clock, not by what the camera shows.
func snowy()->bool:
	return g.climate.law(g.elapsed,!g.shared)[2]>=.5

func living()->int:
	var n=0
	for a in wolves:n+=int(a.hp>.0 and !a.leaving)
	return n

# Once a second while snow lies. The two pairs of every map come first.
func winter():
	if mask==full() and g.tick_count>=wake and !trees.is_empty() and living()<=COLD_LIVE-2 and next_id<COLD_LAST:
		for i in 6:
			cursor=(cursor+1)%trees.size()
			var o=land.props[trees[posmod(g.map_seed*41+cursor,trees.size())]]
			if g.porter and g.porter.seen(o.p,2.5):continue
			if den_at(o,true):
				wake=g.tick_count+COLD_WAKE
				break
	if hunt.ids.is_empty() and g.tick_count>=hunt.next:set_out()

func _quiet():return {"next":g.tick_count+HUNT_WAIT,"ids":[],"prey":0,"until":0,"n":0}

# The sides take turns, ours first. The Navigator, guests of a story and
# whoever stands near a house, a fire, a gate or a tower are left alone.
func game_for(side,most=12.):
	var list=[]
	for u in g.units:
		if u.team==side and !u.hero and !u.get("mustered",false) and eligible(u) and !u.ragdoll and dry(u.p) and !sheltered(u.p):
			if worth(u,most)<most:list.append(u)
	return list

# How little a pack wants somebody: the unarmed and the lonely first, nobody in the
# middle of fighters.
const TASTE={"hand":.0,"mender":3.,"turncoat":3.,"slinger":4.,"guardian":6.,"mage":6.}
# `most`: enough to know that it costs more than that.
func worth(u,most=INF)->float:
	var cost=TASTE.get(u.role,5.)
	if u.role=="hand" and u.get("task","") in ["wood","build","repair","return"]:cost-=1.5
	crowd()
	var key=Vector2i((u.p/4.).floor())
	for x in range(key.x-1,key.x+2):
		for y in range(key.y-1,key.y+2):
			for o in near_by.get(Vector2i(x,y),EMPTY):
				if o==u or o.hp<=.0 or !g.tribes.is_ally(o.team,u.team) or o.p.distance_squared_to(u.p)>16.:continue
				cost+=3.5 if o.role in ["guardian","slinger","navigator","mage"] else .8
				if cost>=most:return cost
	return cost

# Everybody by squares of four metres, made once in a tick that asks for it. Four
# hundred people are not measured against four hundred.
var near_by={}
var near_tick=-1
func crowd():
	if near_tick==g.tick_count:return
	near_tick=g.tick_count
	near_by.clear()
	for o in g.units:
		if o.hp<=.0:continue
		var key=Vector2i((o.p/4.).floor())
		if !near_by.has(key):near_by[key]=[]
		near_by[key].append(o)

func set_out():
	refresh()
	if g.mission and (g.mission.truce() or !g.mission.state.get("caravan",EMPTY).is_empty()):return
	var list=[]
	# Somebody unarmed and alone, on either side. Only without one a lone fighter.
	for most in [LONELY,EASY]:
		for k in g.tribes.n:
			list=game_for((hunt.n+k)%g.tribes.n,most)
			if !list.is_empty():break
		if !list.is_empty():break
	hunt.next=g.tick_count+HUNT_LOOK
	if list.is_empty():return
	# One of the four it would like best.
	var cost={}
	for v in list:cost[v.id]=worth(v)
	list.sort_custom(func(a,b):return cost[a.id]<cost[b.id] or cost[a.id]==cost[b.id] and a.id<b.id)
	var u=list[posmod(g.map_seed+g.tick_count/HZ,mini(4,list.size()))]
	var looks=0
	var size0=4
	if living()+size0>MOST or next_id+size0>COLD_LAST:return
	for k in 24:
		var p=u.p+Vector2.from_angle(TAU*posmod(k*7+hunt.n*5+g.tick_count/HUNT_LOOK*3,24)/24.)*(13.+2.5*(k%4))
		if !dry(p) or protected_at(p) or trunk(p) or !timber(p,2) or !land.reachable(p,u.p):continue
		if g.porter and g.porter.seen(p,2.):continue
		looks+=1
		if looks>5:return
		if !clear_way(p,u.p):continue
		var ids=[]
		var first=next_id
		for i in 9:
			if ids.size()>=size0:break
			var q=p+(Vector2.from_angle(i*TAU/8.)*1.1 if i else Vector2.ZERO)
			if trunk(q) or !dry(q) or !connected(p,q):continue
			var a=spawn(q,p,ids.size()%2,true)
			if a:ids.append(a.id)
		if ids.size()<3:
			for a in wolves.filter(func(b):return b.id in ids):wolves.erase(a)
			next_id=first # a place too small costs the winter no wolves
			continue
		hunt={"next":g.tick_count+HUNT_REST,"ids":ids,"prey":u.id,"until":g.tick_count+HUNT_TIME,"n":hunt.n+1}
		voice(get_id(ids[0]),"warn")
		herald(get_id(ids[0]),u)
		return

# A way a pack can really go: not past a fire or through a village, and no long way round.
func clear_way(from,to)->bool:
	var way=land.path(from,to)
	if way.is_empty():return false
	var l=.0
	var most=from.distance_to(to)*1.6+5.
	var last=from
	for q in way:
		var d=last.distance_to(q)
		l+=d
		if l>most:return false
		for i in range(1,ceili(d)+1):
			if sheltered(last.lerp(q,float(i)/ceili(d))):return false
		last=q
	return true

# A howl from the wood before anybody is bitten, and a word to the one it concerns.
func herald(a,u):
	if !g.tribes.here(u.team):return
	if g.mixbus and g.mixbus.has_method("wolf"):g.mixbus.wolf(a.p,a.id,"call",true)
	g.tribes.tell(u.team,"Wolves are hunting your people.   /   Click to look",5.,u.p)

func cry(u):
	if u.has("camp") or !g.tribes.here(u.team) or g.tick_count-warned<25*HZ or bold:return
	warned=g.tick_count
	g.tribes.tell(u.team,"Wolves attack your people.   /   Click to look",6.,u.p)

func hunts(a)->bool:return a.id in hunt.ids

# The den of a hunting wolf walks along with it, a few steps ahead. All the
# rest, the warning, the bite and the fear of houses, is as in the wood.
func track():
	if g.tick_count%20:return
	if !g.by_id(hunt.prey) and wolves.any(func(a):return a.mode=="feed" and hunts(a) and a.hp>.0):return
	var u=g.by_id(hunt.prey)
	var pack=wolves.filter(func(a):return hunts(a) and a.hp>.0 and !a.leaving)
	if !pack.is_empty() and !bold and g.tick_count<hunt.until:
		# Gone into a house or behind a fire: there are others. With nobody about they
		# wait a little at the edge of the wood.
		if !eligible(u) or sheltered(u.p):
			var v=fair.turn_to(pack) if fair else turn(pack)
			if v:
				u=v
				hunt.prey=v.id
			elif pack[0].get("wait",0)<PATIENCE:
				pack[0].wait=pack[0].get("wait",0)+20
				return
		else:pack[0].wait=0
	if pack.is_empty() or !eligible(u) or bold or g.tick_count>=hunt.until or sheltered(u.p):
		if fair:
			fair.call_off(pack)
			return
		# Nobody was bitten: that was no hunt, the next try comes soon.
		if !pack.is_empty() and !pack.any(func(a):return a.get("bit",0)>0 or a.get("fed",0)>0):hunt.next=mini(hunt.next,g.tick_count+HUNT_AGAIN)
		for a in pack:
			if (a.target or a.mode=="feed") and g.tick_count<hunt.until+200:continue
			retreat(a)
			a.leaving=true
		if pack.all(func(a):return a.leaving):hunt.ids=[]
		return
	if stuck(pack,u):
		var v=fair.turn_to(pack,u) if fair else turn(pack,u)
		if v:
			hunt.prey=v.id
			u=v
		else:
			hunt.until=g.tick_count
			return
	# They arrive together: whoever is far ahead of the others only trots.
	var last=.0
	for a in pack:last=maxf(last,a.p.distance_to(u.p))
	for a in pack:
		var d=a.p.distance_to(u.p)
		a.pace=140 if d<last-3.2 else (240 if d>5. else 184)
		if a.target:
			if !sheltered(a.p):a.den=a.p
			continue
		if a.calm>60 or a.get("toss",0)>0 or a.mode=="feed":continue
		if d<SEEK*.9 and gets_to(a.p,u.p) or d<6. and a.get("eager",0)<27 and !gathered(a):
			a.den=a.p
			a.calm=0
			a.look=0
			rest(a)
			continue
		if lead(a,u.p):a.calm=0

# None of them has come nearer to its prey for a while, and none is at somebody.
func stuck(pack,u)->bool:
	var all0=true
	for a in pack:
		var d=a.p.distance_to(u.p)
		if a.get("after",0)!=u.id or d<a.best-.7 or d<SEEK or a.target or a.mode=="feed" or a.calm>60 or a.get("toss",0)>0:
			a.after=u.id
			a.best=d
			a.gain=g.tick_count
		if g.tick_count-a.gain<STUCK:all0=false
	return all0

# A few steps along the way to p, as the next den.
func lead(a,p)->bool:
	var ahead=p
	for q in land.path(a.p,p):
		if q.distance_squared_to(a.p)>4.:
			ahead=q
			break
	var jam=a.get("jam",0)
	var turns=[.0,.5,-.5,1.,-1.,1.6,-1.6] if jam<1 else ([.8,-.8,1.4,-1.4,2.,-2.,.0] if (jam+a.id)%2 else [-.8,.8,-1.4,1.4,-2.,2.,.0])
	for turn in turns:
		var q=a.p+(ahead-a.p).limit_length(2.6 if jam<1 else 1.3).rotated(turn)
		if off_limits(a,q) or !(connected(a.p,q) or hunts(a) and dry(q) and !trunk(q)):continue
		a.den=q
		a.goal=q
		a.mode="return"
		if jam>0 and g.tick_count%80==0:a.jam=0
		return true
	if hunts(a):a.jam=jam+1
	return false

func spawn(p,den,slot,cold=false):
	var many=living()
	if !enabled or (!fair and next_id>(120 if bold else (COLD_LAST if cold else 4))) or many>(3 if bold or !cold else MOST-1) or wolves.size()>=MOST or safe(p) or !dry(p):return null
	var a={"id":next_id,"team":-1,"p":p,"den":den,"slot":slot,
		"hp":HEALTH,"max":HEALTH,"yaw":.65+PI*slot,"speed":.0,"velocity":Vector2.ZERO,
		"goal":p,"mode":"idle","target":0,"attack":-1.,"hit":.0,"death":-1.,"fade":.0,
		"elapsed":.0,"gait":.0,"charge":0,"cd":0,"rest":54+slot*7,"turn":0,
		"look":0,"flinch":0,"recoil":Vector2.ZERO,"calm":0,"leaving":false}
	next_id+=1
	wolves.append(a)
	return a

# Straight from p over open ground to where the player is not looking.
func offstage(p,turn=0)->Variant:
	for r in [7.,10.,13.,17.,21.,26.]:
		for k in 20:
			var q=p+Vector2.from_angle(TAU*k/20.+turn)*r
			if g.porter.seen(q,1.,.8) or protected_at(q) or !dry(q) or trunk(q) or !_open_way(p,q):continue
			return q
	return null

func _open_way(a,b):
	var n=ceili(a.distance_to(b)/6.)
	for i in n:
		if !connected(a.lerp(b,float(i)/n),a.lerp(b,float(i+1)/n)):return false
	return true

# A wolf the story needs at p. Seen from above it comes trotting in.
func enter(p,slot)->Variant:
	if !g.porter or g.porter.opening() or !g.porter.seen(p,.8,.8):return spawn(p,p,slot)
	var from=offstage(p,slot)
	if from==null:return null
	var a=spawn(from,p,slot)
	if a:
		a.fade=1.
		a.mode="return"
		a.goal=p
	return a

func predict(a,ahead):
	if !a or a.hp<=0.:return a.p if a else Vector2.ZERO
	var travel=a.velocity*clampf(ahead,.0,.7)
	var point=a.p+travel.limit_length(a.p.distance_to(a.goal))
	return point if dry(point) else a.p

func eligible(u):
	if u!=null and prone(u):return true
	return u!=null and u.hp>0. and !u.ship and !u.garrison and !u.ragdoll and !u.home_phase and u.drown<=.0 and u.air<=.0 and u.debark<=.0 and u.role!="echo" and !u.veil

# Settlers who belong to nobody have numbers of their own. A wolf remembers
# them with this much added, so they never mix with a soldier's number.
const WILD=1000000
func victim(id):
	if id<WILD:return g.by_id(id)
	for s in g.omens.settlers:
		if s.id==id-WILD:return s if s.state=="free" else null
	return null

func name_of(u):return u.id+(WILD if u.has("camp") else 0)

# One of a camp at most: the others stay to be found.
func stray(s):
	if s.state!="free" or bold:return false
	var left=0
	for peer in g.omens.settlers:
		if peer.camp==s.camp and peer.state=="free":left+=1
	return left>2

func quarry(a,u):
	if u!=null and u.has("camp"):
		return stray(u) and u.p.distance_squared_to(a.den)<=LEASH*LEASH and !protected_at(u.p) and !protected_at(a.p)
	if !eligible(u) or absf(u.p.y)>land.latitude_cap or u.p.distance_squared_to(a.den)>LEASH*LEASH:return false
	if off_limits(a,u.p) or off_limits(a,a.p):return false
	return hunts(a) or (!in_lane(u.p,1.9) and !in_lane(a.p,1.9))

func hostile(a,u):
	if !a or !u or a.hp<=.0:return false
	# Whoever comes to help does not leave it alone with the body.
	if a.mode=="feed":return a.p.distance_squared_to(u.p)<25.
	if a.mode not in ["alert","chase","bite"]:return false
	var prey=victim(a.target)
	# Our own people also help settlers who are still nobody's.
	if !prey or (u.team!=0 if prey.has("camp") else !g.tribes.is_ally(prey.team,u.team)):return false
	refresh()
	return quarry(a,prey)

func threat(u,radius):
	var best=null
	var limit=radius*radius
	for a in wolves:
		if !a.target and a.mode!="feed" or a.hp<=.0:continue
		var d=a.p.distance_squared_to(u.p)
		if d>limit or (best and d==limit and a.id>best.id):continue
		if hostile(a,u):
			limit=d
			best=a
	return best

func seek(a):
	if fair and g.tick_count<fair.PEACE:return
	if a.calm>0 or a.elapsed<1.6 or a.look>0:return
	a.look=10+(a.id%4)
	if hunts(a) and !gathered(a):return
	var nearest=null
	var best=SEEK*SEEK
	for u in g.units:
		var d=a.p.distance_squared_to(u.p)
		if d>best or (nearest and d==best and u.id>nearest.id):continue
		if !quarry(a,u) or !gets_to(a.p,u.p) or !gets_to(a.den,u.p):continue
		best=d
		nearest=u
	for s in g.omens.settlers:
		var d=a.p.distance_squared_to(s.p)
		if s.state!="free" or d>=best or !quarry(a,s) or !connected(a.p,s.p) or !connected(a.den,s.p):continue
		best=d
		nearest=s
	if nearest:alert(a,nearest)

func alert(a,u):
	if !a or a.hp<=0. or a.calm>0 or a.mode in ["return","feed"]:return false
	refresh()
	if !quarry(a,u) or a.p.distance_squared_to(u.p)>SEEK*SEEK or !gets_to(a.p,u.p):return false
	a.mode="alert"
	a.target=name_of(u)
	a.goal=u.p
	a.rest=22+a.slot*5
	a.attack=-1.
	a.charge=0
	a.ring=0
	a.erase("flank")
	rouse(a,u)
	voice(a,"warn")
	return true

func drop_target(a):
	a.target=0
	a.attack=-1.
	a.charge=0
	a.rest=0

func retreat(a):
	if !a or a.hp<=.0:return
	drop_target(a)
	a.mode="return"
	a.goal=a.den
	a.calm=24 if hunts(a) else 100
	a.look=16

# Nobody spins on the spot: quick in the hunt, in small steps otherwise.
func face(a,p):
	if a.p.distance_squared_to(p)<.0001:return
	var rate=.15 if a.mode in ["chase","bite"] else (.1 if a.mode in ["alert","return"] else .07)
	a.yaw=rotate_toward(a.yaw,PI*.5-(p-a.p).angle(),rate)

func barred(a,next):
	if absf(next.y)>land.latitude_cap or (off_limits(a,next) and !off_limits(a,a.p)):return true
	if a.mode!="return" and !hunts(a) and in_lane(next,1.9):return true
	return !connected(a.p,next)

# It goes where its nose points and turns while it goes, slower the more it has
# to turn. Where the bend does not fit it takes the straight line.
func walk(a,goal,speed):
	var to=around(a,goal)
	face(a,to)
	var direction=to-a.p
	if direction.length_squared()<.0001:return true
	var off=absf(angle_difference(a.yaw,PI*.5-direction.angle()))
	if off>1.2:return true
	var stride=minf(speed/HZ*cos(off),direction.length())
	var next=a.p+heading(a)*stride
	if direction.length()<.12 or barred(a,next):
		next=a.p.move_toward(to,stride)
		if to!=goal and barred(a,next):next=a.p.move_toward(goal,stride)
		if barred(a,next):return hunts(a) and slip(a,to,stride)
	a.p=next
	return true

# A pack on its way does not stop at a trunk or a steep bank: it goes round, always
# on the side it began with. People walk the same ground.
func slip(a,to,stride):
	var way=(to-a.p).angle()
	var hand=-1. if a.id%2 else 1.
	for turn in [.0,.45,-.45,.9,-.9,1.35,-1.35,1.8,-1.8]:
		var dir=Vector2.from_angle(way+turn*hand)
		var next=a.p+dir*stride
		if !dry(next) or trunk(next) and !trunk(a.p) or trunk(a.p+dir*.26) and !trunk(a.p) or (off_limits(a,next) and !off_limits(a,a.p)):continue
		a.p=next
		face(a,a.p+dir)
		return true
	return false

# Whether this wolf can get at p: in a straight line, or, for a pack on the hunt, at
# all.
func gets_at(a,p)->bool:
	return gets_to(a.p,p) or hunts(a) and land.reachable(a.p,p)

# A pack waits for its last ones before anybody shows himself.
func gathered(a)->bool:
	var u=g.by_id(hunt.prey)
	if !u:return true
	var here=0
	var all0=0
	for b in wolves:
		if b.hp<=.0 or b.leaving or !hunts(b):continue
		all0+=1
		here+=int(b.p.distance_squared_to(u.p)<56.)
	if here>=mini(3,all0):return true
	a.eager=a.get("eager",0)+1
	return a.eager>26

func heading(a):return Vector2(sin(a.yaw),cos(a.yaw))

# Past the people and the wolves on the way, not through them.
func around(a,goal):
	var way=goal-a.p
	var l=way.length()
	if l<.3:return goal
	var dir=way/l
	var stop=[]
	if a.get("near",0):
		var u=g.by_id(a.near)
		if u:stop.append([u.p,.36])
	for b in wolves:
		if b.id!=a.id:stop.append([b.p,.38 if b.hp>.0 else .3])
		# and nobody steps on what another one eats
		if b.id!=a.id and b.mode=="feed" and a.get("meal",0)!=b.get("meal",0):stop.append([b.goal,.42])
	if a.target:
		var u=victim(a.target)
		if u:stop.append([u.p,.46])
	var bent=false
	for o in stop:
		var d=o[0]-a.p
		var far=d.length()
		var ahead=d.dot(dir)
		if ahead<=.0 or ahead>minf(l,1.2) or far<.05:continue
		var off=dir.cross(d)
		if absf(off)>=o[1]:continue
		dir=(d/far).rotated(-(1. if off>=.0 else -1.)*asin(minf(1.,o[1]/far)))
		bent=true
	if !bent:return goal
	var to=a.p+dir*minf(l,.6)
	return goal if barred(a,a.p+dir*.1) else to

func rest(a):
	drop_target(a)
	a.mode="idle"
	a.rest=72+posmod(a.turn*67+a.id*101+g.map_seed,197)
	a.goal=a.p

func roam(a):
	if a.mode=="idle" and a.rest<=0:
		a.turn+=1
		if !a.slot and a.turn%9==2 and howl(a):return
		var phase=TAU*posmod(g.map_seed*41+a.id*73+a.turn*389,997)/997.
		var r=1.35+.37*posmod(a.id*7+a.turn*3,5)
		# Eight ways round the den. The first open one wins; in a wood too
		# thick for that the first passable one has to do.
		var dest=null
		for k in 8:
			var q=a.den+Vector2.from_angle(phase+k*TAU/8.)*r
			if protected_at(q) or in_lane(q,2.1) or !connected(a.p,q) or !connected(a.den,q):continue
			if roomy(q):
				dest=q
				break
			if dest==null:dest=q
		if dest==null or (!roomy(dest) and roomy(a.p)):
			a.rest=38
			return
		for other in wolves:
			if other.id!=a.id and other.hp>.0 and other.p.distance_squared_to(dest)<1.:
				a.rest=55
				return
		a.goal=dest
		a.mode="walk"
	if a.mode=="walk":
		if !walk(a,a.goal,.77) or a.p.distance_squared_to(a.goal)<.01:rest(a)

func leave(a):
	# A new building can occupy the den. Withdraw towards the nearest
	# clear wood on the same bank. Never blink across a changed shoreline.
	for j in 18:
		var angle=TAU*posmod(j*5+a.id*3,18)/18.
		var p=a.p+Vector2.from_angle(angle)*(2.2+1.85*(j%3))
		if protected_at(p) or in_lane(p,2.) or !dry(p):continue
		if !connected(a.p,p) or !timber(p,2):continue
		a.den=p
		retreat(a)
		return true
	return false

func back(a):
	var home=a.den+Vector2.from_angle(a.id*2.4)*.69
	if off_limits(a,home) or !connected(a.den,home):home=a.den
	if off_limits(a,a.den) or !dry(a.den):
		if !leave(a):a.leaving=true
		return
	if a.p.distance_squared_to(home)<.04:
		rest(a)
		return
	a.goal=home
	if hunts(a):
		# On the way to its prey. A trunk in the way is no reason to give up: it stops
		# for a moment and track() finds another side.
		if walk(a,home,a.get("pace",184)*.01):return
		a.jam=a.get("jam",0)+1
		a.den=a.p
		rest(a)
		a.rest=8
		return
	if !walk(a,home,1.84) and !leave(a):a.leaving=true

func pursue(a):
	var u=victim(a.target)
	if !quarry(a,u) or !dry(u.p) or !hunts(a) and a.p.distance_squared_to(a.den)>LEASH*LEASH:
		retreat(a)
		return
	var distance=a.p.distance_to(u.p)
	if distance>GIVE_UP:
		retreat(a)
		return
	a.goal=u.p
	var down=prone(u)
	var pack=team(a)
	var many=pack.size()
	if down and distance<1.3:pin(u)
	if a.mode=="alert":
		face(a,u.p)
		if a.rest<=0:a.mode="chase"
		return
	if a.mode=="bite":
		a.charge+=1
		if a.charge==2:voice(a,"snarl")
		a.attack=float(a.charge)/BITE
		face(a,u.p)
		# It leaps after somebody who walks on, or nobody on the move is ever caught.
		var gap0=distance-(DOWN_STAND if down else STAND)
		if a.charge<=CONTACT and gap0>.02:
			var next=a.p.move_toward(u.p,minf(gap0,LUNGE/HZ))
			if !barred(a,next) or hunts(a) and dry(next) and !off_limits(a,next):a.p=next
			distance=a.p.distance_to(u.p)
		if a.charge==CONTACT and distance<=(DOWN_REACH if down else REACH) and absf(land.altitude(a.p)-land.altitude(u.p))<.6 and land.passable(a.p.lerp(u.p,.5)):
			voice(a,"bite")
			jaws=art.teeth(a.id) if art else null
			if u.has("camp"):g.omens.bitten(u,a.p.direction_to(u.p))
			else:
				cry(u)
				startle(u)
				for b in pack:b.bit=1
				if down and g.bodies:g.bodies.worry(u.id,land.spot(a.p+heading(a)*.3,.05),land.frame(a.p)*Vector3(-heading(a).x,.35,-heading(a).y)*1.5)
				g.hurt(u,TEAR if down else TEETH.get(u.role,TOOTH),false,a.p.direction_to(u.p),"bite")
				if u.hp>.0 and !down:
					# Two of them hold an unarmed one fast. A fighter keeps his feet.
					if many>1 and !u.hero and u.role in ["hand","mender","turncoat"]:u.stun=maxf(u.stun,.5)
					if pull_down(a,u,many):
						voice(a,"snarl")
						for b in pack:b.cd=mini(b.cd,16+b.id%4*9)
			jaws=null
			if u.has("camp"):
				if u.state!="free":
					retreat(a)
					return
			elif u.hp<=.0:
				took(a,u)
				return
		elif a.charge==CONTACT:voice(a,"snap")
		if a.charge>=BITE:
			a.charge=0
			a.attack=-1.
			a.mode="chase"
		return
	if (g.tick_count+a.id)%8==0 and (!gets_at(a,u.p) or !hunts(a) and !gets_to(a.den,u.p)):
		retreat(a)
		return
	if a.get("ring",0)>0:
		if !down and many>1 and u.hp>=u.max*.98:
			surround(a,u,pack,distance)
			return
		a.ring=0
		a.erase("flank")
	# Everybody comes from a side of his own. One who stands too close to the
	# next goes round, but not when it is his turn to bite anyway.
	var stand=DOWN_STAND if down else STAND
	var shift=.0
	if distance<2.4:shift=crowding(a,u)
	# Two at a time and never in the same moment: nobody jumps while the teeth of
	# another are about to close.
	var turn1=!a.cd
	if turn1:
		var busy=0
		for b in pack:
			if b!=a and b.mode=="bite" and b.charge<CONTACT+3:
				busy+=1
				if busy>1 or b.charge<7:turn1=false
	# Whose turn it is does not shuffle about for a better place.
	var ripe=turn1 and distance<stand+.3 and absf(shift)<1.
	if !ripe and (distance>stand+.08 or absf(shift)>.45):
		var aim=u.p
		if distance<2.4:
			var place=u.p+Vector2.from_angle((a.p-u.p).angle()+clampf(shift,-.9,.9))*stand
			if !off_limits(a,place) and connected(a.p,place):aim=place
		if hunts(a) and distance>1.2:
			var turn0=way_round(a,u)
			if turn0!=u.p:aim=turn0
		if aim!=u.p or distance>stand+.08:
			if yields(a):return
			if !walk(a,aim,(RUSH if distance>1.1 else 1.65) if distance>stand+.08 else 1.):
				# A trunk or another wolf in the way. A pack does not lose its prey over it.
				a.jam=a.get("jam",0)+1
				if !hunts(a) or a.jam>80:retreat(a)
				else:face(a,u.p)
			else:a.jam=0
			return
	face(a,u.p)
	if turn1 and absf(angle_difference(a.yaw,PI*.5-(u.p-a.p).angle()))<.22:
		a.mode="bite"
		a.charge=0
		a.cd=61+a.slot*4 if many<2 else PACK_REST+a.id%4*3
		a.attack=.0

# Something solid between them: the way people would walk, looked up four times a
# second. Without that it is the prey itself.
func way_round(a,u)->Vector2:
	if (g.tick_count+a.id)%10==0 or !a.has("via"):
		a.via=u.p
		if !gets_to(a.p,u.p):
			# The farthest bend it can go to in a straight line, so it does not turn back
			# for one it has just left.
			var first=true
			for q in land.path(a.p,u.p):
				if q.distance_squared_to(a.p)<=.16:continue
				var free=connected(a.p,q)
				if first or free:a.via=q
				if !free and !first:break
				first=false
	return a.via if a.via.distance_squared_to(u.p)>.25 else u.p

# Every one of them takes a side of its own and they go round it at a trot. When they
# stand on all sides they go in at once.
func surround(a,u,pack,distance):
	if distance<RING+.7 or g.tick_count%2:a.ring-=1
	if !a.has("flank") or pack.any(func(b):return !b.has("flank")):flanks(u,pack)
	var round0=1. if u.id%2 else -1.
	a.flank=wrapf(a.flank+round0*.010,-PI,PI)
	var there=0
	for b in pack:there+=int(b.p.distance_squared_to(u.p)<4. and b.has("flank") and absf(angle_difference((b.p-u.p).angle(),b.flank))<.55)
	if a.ring<=0 or there>=pack.size():
		for i in pack.size():
			pack[i].ring=0
			pack[i].erase("flank")
			pack[i].cd=mini(pack[i].cd,i*7)
			if pack[i].mode=="alert":pack[i].rest=0
		voice(a,"snarl")
		startle(u)
		return
	if yields(a):return
	if hunts(a) and distance>RING+.4:
		var corner=way_round(a,u)
		if corner!=u.p:
			walk(a,corner,RUSH)
			return
	var now=(a.p-u.p).angle()
	var off=angle_difference(now,a.flank)
	# Far off it heads for its side at once, close by it keeps to the ring.
	var place=u.p+Vector2.from_angle(now+clampf(off,-.8,.8))*(RING+.25*minf(1.,absf(off)))
	if off_limits(a,place) or !connected(a.p,place):
		# No room on that side. From afar it comes closer all the same.
		if distance<RING+.4 or !walk(a,u.p,RUSH):face(a,u.p)
		return
	walk(a,place,RUSH if distance>2.6 or absf(off)>.6 else 1.5)

# The sides are dealt out in the order in which they come, so nobody crosses over: the
# ones at the ends of the line go all the way round.
func flanks(u,pack):
	var middle=Vector2.ZERO
	for b in pack:middle+=(b.p-u.p).normalized()
	var base=middle.angle() if middle.length_squared()>.01 else (pack[0].p-u.p).angle()
	var list=pack.duplicate()
	var at={}
	for b in list:at[b.id]=angle_difference(base,(b.p-u.p).angle())
	list.sort_custom(func(x,y):return at[x.id]<at[y.id] or at[x.id]==at[y.id] and x.id<y.id)
	for i in list.size():list[i].flank=wrapf(base+(i-(list.size()-1)*.5)*TAU/list.size(),-PI,PI)

# As long as they are on somebody he does not get up again.
func pin(u):
	var body=g.bodies.active.get(u.id) if g.bodies else null
	if body and u.air<=.0:body.timeleft=maxf(body.timeleft,.8)
	u.stun=maxf(u.stun,.9)

# How far round the victim this one has to go to have its own side of it.
func crowding(a,u):
	var at=(a.p-u.p).angle()
	var shift=.0
	for b in wolves:
		if b.id==a.id or b.target!=a.target or b.hp<=.0 or b.p.distance_squared_to(u.p)>5.8:continue
		var d=angle_difference((b.p-u.p).angle(),at)
		if absf(d)<SIDE:shift+=(SIDE-absf(d))*(1. if d>.0 or (d==.0 and a.id>b.id) else -1.)
	return shift

# Two that run across each other's way do not meet nose to nose: the younger one
# waits a moment until the other is past.
func yields(a):
	var h=heading(a)
	var nose=a.p+h*(NOSE+.12)
	for b in wolves:
		if b.id>=a.id or b.hp<=.0 or b.speed<.3 or a.p.distance_squared_to(b.p)>1.4:continue
		var own=line(b)
		var q=Geometry2D.get_closest_point_to_segment(nose,own[0],own[1]+heading(b)*.1)
		if q.distance_squared_to(nose)<.078 and (q-a.p).dot(h)>.0:return true
	return false

# Nose and rump. In a lunge the head is already at the one it bites.
func line(a):
	var h=heading(a)
	var nose=NOSE
	if a.mode=="bite":
		var u=victim(a.target)
		if u:nose=maxf(nose,a.p.distance_to(u.p)-.12)
	return [a.p-h*RUMP,a.p+h*nose]

# Animals are not ghosts: they step aside for each other and for people, nose,
# flank and hind end. One that bites or eats holds its ground and the others give way.
func spread(a):
	var push=Vector2.ZERO
	var own=line(a)
	for b in wolves:
		if b.id==a.id or a.p.distance_squared_to(b.p)>1.7:continue
		var other=line(b)
		var pair=Geometry2D.get_closest_points_between_segments(own[0],own[1],other[0],other[1])
		var d=pair[0]-pair[1]
		var l=d.length()
		var room=ROOM if b.hp>.0 else ROOM*.8
		if l>=room:continue
		if l<.03:
			d=a.p-b.p
			d=d.normalized() if d.length()>.01 else Vector2.from_angle(a.id*2.4)
		else:d/=l
		var share=.5
		var firm=a.mode in ["bite","feed"]
		if firm and b.mode not in ["bite","feed"]:share=.0
		elif !firm and b.mode in ["bite","feed"] or b.hp<=.0:share=1.
		push+=d*(room-l)*share
	var prey=victim(a.target) if a.target else null
	var near=[prey if prey and !prone(prey) else null]
	# Everybody else is looked for eight times a second only.
	if (g.tick_count+a.id)%5==0:
		a.near=0
		var best=1.1
		for u in g.units:
			var d=a.p.distance_squared_to(u.p)
			if d<best and u.id!=a.target and u.hp>.0 and !u.ship:
				best=d
				a.near=u.id
	if a.get("near",0):near.append(g.by_id(a.near))
	for u in near:
		if !u:continue
		var tip=own[1] if a.mode!="bite" else a.p+heading(a)*NOSE
		var d=Geometry2D.get_closest_point_to_segment(u.p,own[0],tip)-u.p
		var l=d.length()
		if l>=BODY:continue
		if l<.03:d=(a.p-u.p).normalized() if a.p!=u.p else Vector2.from_angle(a.id*2.4)
		else:d/=l
		push+=d*(BODY-l)
	if push.length_squared()<.00001:return
	var next=a.p+push.limit_length(2.2/HZ)
	if (!off_limits(a,next) or off_limits(a,a.p)) and connected(a.p,next):a.p=next

func fall(a,quiet=false):
	drop_target(a)
	a.mode="fall"
	a.hp=.0
	a.speed=.0
	a.velocity=Vector2.ZERO
	a.death=.0
	a.recoil=Vector2.ZERO
	if !quiet:voice(a,"fall")

# A power lands. Every wolf inside is hurt and thrown like people are; no side
# owns them, so everybody's powers do it. `push` is the throw in metres per
# second at the middle, a vector for wind and waves; `once` remembers who was hit.
# On its way out it is still there for as long as one can see it.
func gone(a):return a.leaving and a.fade<.25

func blast(p,r,amount,push,cause,loft=.6,once=null):
	var n=0
	for a in wolves.duplicate():
		if a.hp<=.0 or gone(a) or a.p.distance_squared_to(p)>r*r:continue
		if once!=null:
			var key="wolf_"+str(a.id)
			if once.has(key):continue
			once[key]=true
		var off=a.p-p
		var dir=off.normalized() if off.length()>.05 else Vector2.from_angle(a.id*2.4)
		toss(a,push if push is Vector2 else dir*push*(1.-.45*off.length()/r),loft)
		damage(a,amount,push if push is Vector2 else dir,cause)
		n+=1
	return n

# The one a single bolt or bird would choose, or null.
func closest(p,r):
	var best=null
	for a in wolves:
		if a.hp>.0 and !gone(a) and a.p.distance_squared_to(p)<r*r:
			best=a
			r=a.p.distance_to(p)
	return best

# Off its paws: a flat arc over a good half second, wherever it lands.
const FLIGHT=26
func toss(a,speed:Vector2,loft):
	if speed.length_squared()<.04:return
	drop_target(a)
	a.mode="idle"
	a.toss=FLIGHT
	a.loft=clampf(loft,.1,1.4)
	a.push=speed.limit_length(6.)

func soar(a):
	a.toss-=1
	var next=a.p+a.push/HZ
	var free=absf(next.y)<=land.latitude_cap and (land.passable(next) or land.altitude(next)<.16) and !trunk(next) and land.altitude(next)-land.altitude(a.p)<.3
	if free:a.p=next
	else:a.push*=-.25
	a.push*=.965
	a.goal=a.p
	a.speed=.0
	a.velocity=Vector2.ZERO

func lift(a)->float:
	var t=1.-clampf(float(a.get("toss",0))/FLIGHT,.0,1.)
	return 4.*a.get("loft",.0)*t*(1.-t)

# A swarm in the ears: nothing but home.
func scare(p,r):
	for a in wolves:
		if a.hp>.0 and !a.leaving and a.mode!="return" and a.p.distance_squared_to(p)<=r*r:
			voice(a,"hurt")
			retreat(a)

func damage(a,amount,velocity=Vector2.ZERO,cause="impact"):
	if !a or a.hp<=.0 or amount<=.0 or g.state!="play":return false
	# Two arrows are enough for a wolf: archers who stand together keep a pack off.
	if cause in ["arrow","volley"]:amount*=ARROW
	a.hp=maxf(.0,a.hp-amount)
	a.hit=1.
	if a.hp<=.0:
		fall(a)
		if hunts(a) and wolves.filter(func(b):return b.hp>.0 and hunts(b)).size()*2<=hunt.ids.size():disband()
		return true
	a.flinch=5
	a.recoil=velocity.normalized()*.018
	voice(a,"hurt")
	# An arrow in the side: it breaks off and comes again from somewhere else.
	if cause in ["arrow","volley"] and (a.mode in ["alert","chase","feed"] or a.mode=="bite" and a.charge<CONTACT-3):
		var out=a.p+velocity.normalized().rotated(.5 if a.id%2 else -.5)*2.6
		retreat(a)
		if hunts(a) and !off_limits(a,out) and connected(a.p,out):
			a.den=out
			a.goal=out
		a.calm=SHY
	return true

func move_one(a):
	a.elapsed+=1./HZ
	a.hit=maxf(.0,a.hit-.08)
	if a.get("toss",0)>0:
		soar(a)
		if a.toss<=0:
			if land.altitude(a.p)<.06:
				if g.bodies:g.bodies.splash(a.p)
				if a.hp>.0:fall(a,true)
			elif a.hp>.0:retreat(a)
		if a.hp>.0:return
	if a.hp<=.0:
		a.death+=1./HZ
		a.fade=minf(a.fade,1.-smoothstep(3.1,DEAD,a.death))
		if a.death>=DEAD:wolves.erase(a)
		return
	if a.leaving:
		# In plain sight it runs for the edge of the picture first.
		if g.porter and dry(a.p) and g.porter.seen(a.p,.9,.7):
			var from=a.p
			if a.rest<=0 or a.p.distance_squared_to(a.goal)<.2:
				var out=offstage(a.p,a.id)
				a.rest=80
				a.goal=out if out!=null else a.p+Vector2.from_angle(a.id*2.4+g.tick_count*.07)*3.
				a.goal.y=clampf(a.goal.y,-land.latitude_cap,land.latitude_cap)
			a.rest-=1
			if !walk(a,a.goal,2.5):a.rest=mini(a.rest,12)
			a.velocity=(a.p-from)*HZ
			a.speed=a.velocity.length()
			a.gait+=a.speed/HZ
			return
		# A new solid footprint may completely enclose this clearing.
		a.speed=.0
		a.velocity=Vector2.ZERO
		a.fade=maxf(.0,a.fade-(.018 if !dry(a.p) else .34))
		if a.fade<=.0:wolves.erase(a)
		return
	if land.altitude(a.p)<.06:
		fall(a,true)
		return
	if a.mode!="return":
		a.fade=minf(1.,a.fade+.025)
		if off_limits(a,a.p) or (a.target and !quarry(a,victim(a.target))):
			retreat(a)
		elif !hunts(a) and !a.get("out",false) and (g.tick_count+a.id*13)%100==0 and (!dry(a.den) or protected_at(a.den) or !timber(a.den,2)):
			if !leave(a):
				retreat(a)
				a.leaving=true
				return
	if a.cd>0:a.cd-=1
	if a.calm>0:a.calm-=1
	if a.rest>0:a.rest-=1
	# The pause between two looks has to run out, or a wolf looks round once in
	# its life, 1.6 s after it appears, and never hunts again.
	if a.look>0:a.look-=1
	var before=a.p
	if a.flinch>0:
		a.flinch-=1
		var hit=a.p+a.recoil
		if !protected_at(hit) and connected(a.p,hit):a.p=hit
		a.recoil*=.81
	elif a.mode=="return":back(a)
	elif a.mode=="feed":feast(a)
	else:
		if !a.target and (bold or hunts(a) or g.tick_count>=peace):seek(a)
		if a.target:pursue(a)
		else:roam(a)
	if !a.flinch:spread(a)
	a.velocity=(a.p-before)*HZ
	a.speed=a.velocity.length()
	# Whoever drags something walks backwards, and so do its legs.
	if a.mode=="feed" and a.velocity.dot(heading(a))<.0:a.gait=maxf(.0,a.gait-a.speed/HZ)
	else:a.gait+=a.speed/HZ

func step():
	if !enabled or g.state!="play":return
	if fair:
		if !fair.on():return
		refresh()
		fair.step()
		if !hunt.ids.is_empty():track()
		for i in range(wolves.size()-1,-1,-1):
			move_one(wolves[i])
		return
	var cold=g.tick_count%HZ==0 and !bold and snowy()
	if wolves.is_empty() and !cold and hunt.ids.is_empty() and (mask==full() or g.tick_count<wake):return
	refresh()
	settle()
	if cold:winter()
	if !hunt.ids.is_empty():track()
	for i in range(wolves.size()-1,-1,-1):
		move_one(wolves[i])

func snapshot():
	return {"schema":1,"wake":wake,"cursor":cursor,"mask":mask,"next_id":next_id,"wolves":wolves.duplicate(true),"hunt":hunt.duplicate(true)}

static func valid_snapshot(row,chapter=-1):
	if !(row is Dictionary):return false
	if row.is_empty():return true
	# Saves from before the winter packs have no hunt.
	if row.has("hunt"):
		var h=row.hunt
		if !(h is Dictionary) or h.size()!=5 or !(h.get("ids") is Array) or h.ids.size()>4:return false
		for key in ["next","prey","until","n"]:
			if !(h.get(key) is int) or h[key]<0 or h[key]>100000000:return false
		for id in h.ids:
			if !(id is int) or id<1 or !(row.get("next_id") is int) or id>=row.next_id:return false
	if row.size()!=6+int(row.has("hunt")) or row.get("schema")!=1 or !(row.get("wolves") is Array):return false
	if row.wolves.size()>MOST or (chapter in [0,1] and !row.wolves.is_empty()):return false
	for key in ["wake","cursor","mask","next_id"]:
		if !(row.get(key) is int) or row[key]<0 or row[key]>100000000:return false
	if row.mask>3 or row.cursor>3150 or row.next_id<1 or row.next_id>125:return false
	var span=256 if chapter<0 else 176+8*chapter
	var previous=0
	for a in row.wolves:
		if !(a is Dictionary) or !(a.get("leaving") is bool) or a.get("mode") not in MODES or a.get("team")!=-1 or a.get("max")!=HEALTH:return false
		for field in ["p","den","goal"]:
			var v=a.get(field)
			if !(v is Vector2) or !v.is_finite() or absf(v.x)>span*.5+.01 or absf(v.y)>span*.25-6.99:return false
		for field in ["recoil","velocity"]:
			var v=a.get(field)
			if !(v is Vector2) or !v.is_finite() or v.length_squared()>(16. if field=="recoil" else 36.):return false
		for key in ["id","slot","target","charge","cd","rest","turn","look","flinch","calm"]:
			if !(a.get(key) is int) or a[key]<0 or a[key]>100000000:return false
		for key in ["hp","yaw","speed","attack","hit","death","fade","elapsed","gait"]:
			if typeof(a.get(key)) not in [TYPE_FLOAT,TYPE_INT] or !is_finite(a[key]):return false
		if a.id<=previous or a.id>=row.next_id or a.slot>1:return false
		previous=a.id
		if a.hp<.0 or a.hp>HEALTH or a.elapsed<.0 or a.gait<.0 or a.speed<.0 or a.speed>6.:return false
		if !(a.get("toss",0) is int) or a.get("toss",0)<0 or a.get("toss",0)>FLIGHT:return false
		if typeof(a.get("loft",.0)) not in [TYPE_FLOAT,TYPE_INT] or !(a.get("loft",.0)>=.0 and a.get("loft",.0)<=1.4):return false
		if !(a.get("push",Vector2.ZERO) is Vector2) or !a.get("push",Vector2.ZERO).is_finite() or a.get("push",Vector2.ZERO).length_squared()>37.:return false
		if a.get("toss",0)>0 and !a.has("push"):return false
		for key in ["ring","fed","meal","wait","bit","jam","pace","eager","near","after","gain"]:
			if !(a.get(key,0) is int) or a.get(key,0)<0 or a.get(key,0)>100000000:return false
		for key in ["flank","best"]:
			if a.has(key) and !(a[key] is float and is_finite(a[key])):return false
		if a.has("hold") and !(a.hold is int):return false
		if a.has("via") and !(a.via is Vector2 and a.via.is_finite()):return false
		if a.get("ring",0)>CIRCLE or !(a.get("dragged",.0) is float) or !(a.get("dragged",.0)>=.0 and a.get("dragged",.0)<=1.):return false
		if a.charge>BITE or a.cd>65 or a.flinch>5 or a.calm>CALM or a.rest>300 or a.look>16:return false
		if a.hit<.0 or a.hit>1. or a.fade<.0 or a.fade>1. or a.attack< -1. or a.attack>1.:return false
		if (a.mode in ["alert","chase","bite"])!=(a.target>0):return false
		if (a.mode=="bite")!=(a.attack>=.0):return false
		if a.mode=="fall":
			if a.hp!=.0 or a.death<.0 or a.death>DEAD:return false
		elif a.hp<=.0 or a.death!= -1.:return false
	return true

func restore(row):
	if !valid_snapshot(row,g.stage_index):return false
	if row.is_empty():
		wake=g.tick_count+WAIT
		next_id=1
		cursor=0
		mask=0
		wolves=[]
		hunt=_quiet()
	else:
		wake=row.wake
		next_id=row.next_id
		cursor=row.cursor
		mask=row.mask
		wolves=row.wolves.duplicate(true)
		hunt=row.hunt.duplicate(true) if row.has("hunt") else _quiet()
	stamp.clear()
	if !wolves.is_empty():
		refresh()
	if art:art.render(wolves,.0)
	return true

# --- a pack at work --------------------------------------------------------------

# The others that are after the same one, itself among them, by number.
func team(a):
	var list=[]
	for b in wolves:
		if b.hp>.0 and !b.leaving and (b==a or b.target and b.target==a.target):list.append(b)
	return list

# Those who would come if one of them gives tongue.
func mates(a):
	var list=[]
	for b in wolves:
		if b==a or b.hp<=.0 or b.leaving or b.mode in ["fall","feed"] or b.get("toss",0)>0 or b.p.distance_squared_to(a.p)>=100.:continue
		if hunts(b) if hunts(a) else bold or b.den.distance_squared_to(a.den)<9.:list.append(b)
	return list

func rouse(a,u):
	var list=mates(a)
	if list.is_empty():return
	a.ring=CIRCLE
	a.erase("flank")
	for b in list:
		if b.target:continue
		if !quarry(b,u) or b.p.distance_squared_to(u.p)>64. or !gets_at(b,u.p):continue
		b.mode="alert"
		b.target=name_of(u)
		b.goal=u.p
		b.rest=8+b.id%4*5
		b.attack=-1.
		b.charge=0
		b.calm=0
		b.ring=CIRCLE
		b.erase("flank")

# Somebody its pack has pulled down. He is as good as caught, not a fallen soldier.
func prone(u):
	return u.get("ragdoll",false) and u.hp>.0 and !u.ship and u.drown<=.0 and u.last_impact=="wolf"

func spared(u):return u.has("camp") or u.hero or g.mission and g.mission.is_guest(u)

func pull_down(a,u,many):
	if spared(u) or u.ward or prone(u):return false
	var share=u.hp/u.max
	var fighter=u.role=="guardian"
	if share>(FALLS_FIGHTER if fighter else FALLS if many>1 else FALLS_ALONE) or fighter and many<2:return false
	return g.bodies.launch(u,a.p.direction_to(u.p)*.95,.1,.27,"wolf")

# It is over for one of them. The one that did it stays with the body and drags it a
# little, the others are after the next, until the pack has had enough.
func took(a,u):
	var all=team(a)
	var pack=hunts(a)
	for b in wolves if pack else all:
		if !pack or hunts(b):b.fed=b.get("fed",0)+1
	var enough=!pack or a.fed>=appetite()
	var next=null if enough and pack else another(a,u)
	if pack and next:hunt.prey=next.id
	var place=u.p
	var sits=[a]
	all.sort_custom(func(x,y):return x==a and y!=a or (y!=a and x.p.distance_squared_to(place)<y.p.distance_squared_to(place)) if x!=y else false)
	for b in all:
		if b!=a and next and quarry(b,next) and b.p.distance_squared_to(next.p)<64. and gets_at(b,next.p):
			b.target=name_of(next)
			b.mode="alert"
			b.rest=6+b.id%4*4
			b.goal=next.p
			b.attack=-1.
			b.charge=0
			b.ring=CIRCLE
			b.erase("flank")
			continue
		drop_target(b)
		# Two find room at a body, from two sides. The others keep watch.
		var side0=absf(angle_difference((b.p-place).angle(),(a.p-place).angle()))
		if b!=a and (sits.size()>1 or side0<1.75):
			rest(b)
			b.calm=MEAL
			b.rest=MEAL+30
			if hunts(b):away(b,place)
			continue
		if b!=a:sits.append(b)
		b.mode="feed"
		b.meal=u.id
		b.goal=place
		b.rest=MEAL+(0 if b==a else 10+b.id%3*6)
		b.dragged=.0 if b==a else DRAG
		b.erase("hold")

# A few steps back from a body others are at, then it looks about.
func away(b,place):
	var out=(b.p-place).normalized()
	for turn in [.0,.6,-.6,1.2,-1.2]:
		var q=b.p+out.rotated(turn)*.8
		if !dry(q) or trunk(q) or off_limits(b,q) or !connected(b.p,q):continue
		b.mode="walk"
		b.goal=q
		return

# So many are enough for the whole pack.
func appetite()->int:return maxi(1,hunt.ids.size()-1)

func another(a,gone):
	var best=null
	var cost=14.
	for u in g.units:
		if u==gone or u.hero or u.get("mustered",false) or !quarry(a,u) or u.p.distance_squared_to(a.p)>81.:continue
		var c=worth(u)+u.p.distance_to(gone.p)*.7
		if c<cost and gets_at(a,u.p):
			cost=c
			best=u
	return best

func feast(a):
	if a.rest<=0:
		a.meal=0
		if hunts(a) and a.get("fed",0)>=appetite():
			disband()
			return
		if hunts(a):rest(a)
		else:retreat(a)
		return
	face(a,a.goal)
	var d=a.p.distance_to(a.goal)
	if a.dragged<DRAG and a.rest<MEAL-34:
		# Backwards, with the body between its teeth.
		var step=.42/HZ*smoothstep(.0,.12,minf(a.dragged+.02,DRAG-a.dragged+.02))
		var next=a.p-heading(a)*step
		if d>.7 or off_limits(a,next) or !connected(a.p,next):a.dragged=DRAG
		else:
			a.p=next
			a.goal-=heading(a)*step
			if g.bodies:
				var mouth=land.spot(a.p+heading(a)*.36,.12)
				if !a.has("hold"):
					var hold=g.bodies.lying(a.meal,mouth)
					a.hold=hold[0] if hold else -1
				g.bodies.haul(a.meal,mouth,a.hold)
			a.dragged+=step
			for b in wolves:
				if b!=a and b.mode=="feed" and b.get("meal",0)==a.meal:b.goal=a.goal
	elif d>DOWN_STAND+.05:walk(a,a.goal+(a.p-a.goal).normalized()*DOWN_STAND,.9)

# Half of them dead, or fed: the pack turns back into the wood.
func disband():
	for a in wolves:
		if a.hp<=.0 or !hunts(a):continue
		retreat(a)
		if !a.get("out",false):a.leaving=true
	hunt.ids=[]

# Somebody else within reach of a pack whose prey got away.
func turn(pack,but=null):
	var list=[]
	var cost={}
	for side in g.tribes.n:
		for u in game_for(side,9.):
			var d=u.p.distance_to(pack[0].p)
			if u==but or d>26.:continue
			cost[u.id]=worth(u)+d*.4
			list.append(u)
	list.sort_custom(func(a,b):return cost[a.id]<cost[b.id] or cost[a.id]==cost[b.id] and a.id<b.id)
	for u in list.slice(0,4):
		if clear_way(pack[0].p,u.p):return u
	return null

# Whoever works beside the one they are at lets go of everything and runs: to a house
# or to fighters if there are any, else away. Not those the player has sent somewhere
# or told to stay, and nobody a story counts on.
func startle(prey):
	if bold:return
	for u in g.units:
		if u==prey or u.role!="hand" or u.hp<=.0 or u.p.distance_squared_to(prey.p)>FRIGHT*FRIGHT:continue
		if u.panic or u.order and !u.auto_work or u.has("stay") or u.get("mustered",false) or u.get("transport",0) or u.stun>.0 or u.get("trance",0) or u.get("egress") or !eligible(u) or u.ragdoll or sheltered(u.p):continue
		var to=haven(u,prey.p)
		if to==null:continue
		g.omens.stop(u)
		if !g.order(u,to,true):continue
		u.panic=PANIC
		if u.has("next_job"):u.next_job=maxf(u.next_job,3.5)

func haven(u,from):
	var best=null
	var near0=15.
	for s in g.village.sites if g.village else EMPTY:
		if s.state!="ready" or !g.tribes.is_ally(s.team,u.team):continue
		var d=u.p.distance_to(s.p)-s.r
		if d>=near0 or (s.p-u.p).normalized().dot((from-u.p).normalized())>.35:continue
		var q=land.nearest(s.p+(u.p-s.p).normalized()*(s.r+.45),3)
		if q==null or !land.reachable(u.p,q):continue
		near0=d
		best=q
	for o in g.units:
		if o.hp<=.0 or o.role not in ["guardian","slinger","mage"] or o.ship or !g.tribes.is_ally(o.team,u.team):continue
		var d=u.p.distance_to(o.p)
		if d<1.5 or d>=near0 or (o.p-u.p).normalized().dot((from-u.p).normalized())>.35:continue
		var q=land.nearest(o.p+(o.p-from).normalized()*.7,3)
		if q==null or !land.reachable(u.p,q):continue
		near0=d
		best=q
	if best!=null:return best
	var away=(u.p-from).angle()
	for r in [6.,4.,2.5]:
		for k in [.0,.45,-.45,.9,-.9,1.35,-1.35]:
			var q=land.nearest(u.p+Vector2.from_angle(away+k)*r,3)
			if q!=null and q.distance_to(from)>u.p.distance_to(from)+1. and land.reachable(u.p,q):return q
	return null
