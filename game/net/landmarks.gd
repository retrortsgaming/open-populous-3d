extends RefCounted

# The landmarks of the shared maps: one kind for every map, made to be captured.
# People kneel there, the stone fills, and the tribe gets free casts of a power
# that fits the place. Then it rests and anybody can take it again.
#   vigils.gd       people, seats, orders. A landmark is one of its rows
#   here            the table, where they stand, and the rules for 2 to 4 tribes
#   vigil_view.gd   how it looks, worship_hud.gd its plate and its mark on the map
#
# at     places in the drawing of the map (shared_maps.gd), repeated by the turn of the
#        map like everything else. In the middle between two homes both share one.
# model  game/models/<model>.glb. As long as it is missing, stand takes its place
# tall   height in adults (one adult is ADULT high). wide: no broader than so many metres.
#        The smaller of the two counts, so a new model never comes out too large
# r      how far nobody can walk, in map units. need, secs: people and time
# gift, n     free casts. good: what they do, for the plate
# more   the other copies of it on the same map, in the order of its turns, each with a
#        name of its own. Another gift only where every home has one of each about equally
#        near (four homes in a circle: what stands opposite gives the same)
const Maps=preload("res://net/shared_maps.gd")
const A=preload("res://catalogue.gd")
const ADULT=.52          # map units, 1.75 m
const METRE=ADULT/1.75
const REST=270           # seconds until it can be taken again
const BERTH=12.4         # from a hearth: outside the ground for houses
const ROOM=6.4           # from a gate, about whom people fight
const TABLE={
	"twin_valleys":{"model":"sleeping_giant","stand":"stonehead","title":"Sleeping Giant","at":[[2.,-20.]],"tall":5.,"wide":15.,"r":2.1,"need":6,"secs":30,"gift":"earthquake","n":2,"good":"Hurts enemies and stuns them for 3.6 s","more":[{"title":"Dreaming Giant"}]},
	"moon_lake":{"model":"moon_gate","stand":"needle","title":"Moon Gate","at":[[-2.,-30.]],"tall":5.,"wide":9.,"r":1.35,"need":5,"secs":30,"gift":"recall","n":2,"good":"Brings a group home in 1 second","more":[{"title":"Star Gate"}]},
	"long_caravan":{"model":"sunken_king","stand":"stonehead","title":"Sunken King","at":[[-6.,-10.]],"tall":4.6,"wide":10.5,"r":1.5,"need":5,"secs":30,"gift":"skyfire","n":3,"good":"Lightning hurts and stuns enemies","more":[{"title":"Buried King"}]},
	"two_shores":{"model":"storm_light","stand":"needle","title":"Storm Lighthouse","at":[[-30.,14.]],"tall":6.5,"wide":10.,"r":1.5,"need":5,"secs":30,"gift":"tempest","n":2,"good":"6 lightning strikes hit enemies","more":[{"title":"Old Lighthouse"}]},
	"three_peaks":{"model":"condor_temple","stand":"ravenstone","title":"Condor Temple","at":[[12.,-6.]],"tall":5.4,"wide":14.,"r":1.95,"need":6,"secs":30,"gift":"osprey","n":1,"good":"A giant bird grabs and kills enemies","more":[{"title":"Eagle Temple"},{"title":"Falcon Temple"}]},
	"fire_mountain":{"model":"fire_temple","stand":"sanctum","title":"Fire Temple","at":[[-14.,12.]],"tall":5.4,"wide":14.,"r":1.95,"need":6,"secs":30,"gift":"caldera","n":1,"good":"A volcano burns enemies 3 times","more":[{"title":"Ash Temple"},{"title":"Smoke Temple"}]},
	"coral_ring":{"model":"coral_crown","stand":"totem","title":"Coral Crown","at":[[31.,8.]],"tall":4.6,"wide":11.5,"r":1.65,"need":5,"secs":30,"gift":"tsunami","n":1,"good":"A big wave hits enemies and your own people","more":[{"title":"Pearl Crown"},{"title":"Shell Crown"}]},
	"dry_wells":{"model":"serpent_temple","stand":"sanctum","title":"Serpent Temple","at":[[8.,1.]],"tall":5.4,"wide":17.,"r":2.2,"need":5,"secs":30,"gift":"hornets","n":3,"good":"A swarm that drives enemies away","more":[{"title":"Viper Temple"},{"title":"Cobra Temple"}]},
	"three_rivers":{"model":"jungle_temple","stand":"sanctum","title":"Jungle Temple","at":[[15.,4.]],"tall":5.4,"wide":15.,"r":2.1,"need":5,"secs":30,"gift":"bloom","n":3,"good":"Heals your people","more":[{"title":"Vine Temple"},{"title":"Orchid Temple"}]},
	"the_wheel":{"model":"sun_stone","stand":"tidestone","title":"Sun Wheel","at":[[-32.,-2.]],"tall":5.,"wide":8.,"r":1.2,"need":6,"secs":30,"gift":"firestorm","n":2,"good":"Burning stones hit enemies for 4 s",
		"more":[{"title":"Cloud Wheel","gift":"ward","n":3,"good":"Your people take half damage for 12 s"},{"title":"Flame Wheel"},{"title":"Rain Wheel","gift":"ward","n":3,"good":"Your people take half damage for 12 s"}]},
	"white_pass":{"model":"frost_guard","stand":"stonehead","title":"Frost Guardian","at":[[-14.,.0]],"tall":5.,"wide":8.,"r":1.1,"need":5,"secs":30,"gift":"ward","n":3,"good":"Your people take half damage for 12 s","more":[{"title":"Snow Guardian"}]},
	"red_river":{"model":"tree_king","stand":"totem","title":"Tree King","at":[[.0,-18.]],"tall":5.6,"wide":10.7,"r":1.5,"need":5,"secs":30,"gift":"bloom","n":3,"good":"Heals your people","more":[{"title":"Oak King"}]},
	"great_plain":{"model":"plains_bull","stand":"stonehead","title":"Bison of the Plain","at":[[-12.,-5.]],"tall":4.4,"wide":11.,"r":1.55,"need":6,"secs":30,"gift":"earthquake","n":2,"good":"Hurts enemies and stuns them for 3.6 s",
		"more":[{"title":"Mother Bison","gift":"bloom","n":3,"good":"Heals your people"},{"title":"Thunder Bison"},{"title":"White Bison","gift":"bloom","n":3,"good":"Heals your people"}]},
	"trade_winds":{"model":"trade_wreck","stand":"tidestone","title":"Lost Trading Ship","at":[[-50.,-20.]],"tall":4.4,"wide":12.5,"r":1.75,"need":5,"secs":30,"gift":"upwell","n":3,"good":"Makes land, so you can cross the sea","more":[{"title":"Lost Spice Ship"},{"title":"Lost Silk Ship"},{"title":"Lost Pearl Ship"}]}}

# --- where they stand ----------------------------------------------------------

# All copies of one place of the drawing. Two that fall together are one.
static func copies(m:Dictionary,p:Vector2)->Array:
	var out=[]
	for o in Maps.TURNS[m.turn]:
		var q=Maps.turn(o,p)
		if m.turn=="three":q=q.snappedf(1./64.)
		if !out.any(func(k):return k.distance_squared_to(q)<.01):out.append(q)
	return out

# The rise and fall of the ground under p out to r, or INF where nobody can stand.
static func rough(w,p:Vector2,r:float,least=.36)->float:
	var h=w.altitude(p)
	if h<least or !w.passable(p):return INF
	var most=.0
	for far in [r*.5,r]:
		for i in 12:
			var q=p+Vector2.from_angle(i*TAU/12.)*far
			if !w.passable(q):return INF
			most=maxf(most,absf(w.altitude(q)-h))
	return most

# The view starts from the south: a rock there would stand before it.
static func hidden(w,p:Vector2)->float:
	var most=.0
	for far in [4.,5.5,7.,8.5]:most=maxf(most,w.altitude(p+Vector2(.0,far))-w.altitude(p)-.7)
	return most

static func roads(w)->Array:
	var out=[]
	for goal in w.GATES:
		var path=w.path(w.homes[0],goal)
		if !path.is_empty():out.append(path)
	return out

static func off_road(ways:Array,p:Vector2)->float:
	var d=INF
	for path in ways:
		for i in range(1,path.size()):d=minf(d,Geometry2D.get_closest_point_to_segment(p,path[i-1],path[i]).distance_squared_to(p))
	return sqrt(d)

static func trees(w,p:Vector2,r:float)->int:
	var n=0
	for o in w.props:
		if !o.small and !o.get("cleared",false) and o.p.distance_squared_to(p)<r*r:n+=1
	return n

# The seed of a match moves the hills a little. So the place of the table is only
# where the search begins: the best ground close by that is good for every copy.
static func places(w,ways=null)->Array:
	var m=w.match_map
	var spec=TABLE.get(m.get("id",""),{})
	if spec.is_empty():return []
	if ways==null:ways=roads(w)
	var wide=spec.r+1.55 # two rows of people
	var steps=[]
	for y in range(-14,15):
		for x in range(-14,15):steps.append(Vector2(x,y)*.5)
	steps.sort_custom(func(a,b):
		var x=a.length_squared()
		var y=b.length_squared()
		return x<y or x==y and (a.y<b.y or a.y==b.y and a.x<b.x))
	var out=[]
	for at in spec.at:
		var anchor=Vector2(at[0],at[1])
		var best=null
		var least=INF
		# Seldom needed: looks farther when the walk is not the same for all.
		for room in [1.3,4.]:
			var value=INF
			var found=[]
			for off in steps:
				if off.length()*.18>=value+room:break
				# A place between two homes stays between them.
				if m.turn=="mirror" and (anchor.x==.0 and off.x!=.0 or anchor.y==.0 and off.y!=.0):continue
				var set0=copies(m,anchor+off)
				var cost=off.length()*.18
				for i in set0.size():
					var p=set0[i]
					if w.homes.any(func(k):return k.distance_squared_to(p)<BERTH*BERTH) or w.GATES.any(func(k):return k.distance_squared_to(p)<ROOM*ROOM):cost=INF
					elif w.occupied.any(func(k):return k[0].distance_to(p)<k[1]+wide) or (out+set0.slice(0,i)).any(func(k):return k.distance_squared_to(p)<49.):cost=INF
					if cost>=value+room:break
					var slope=rough(w,p,wide)
					if slope>.62:cost=INF
					else:cost+=(hidden(w,p)+2.7*slope+.15*trees(w,p,wide)+1.2*maxf(.0,spec.r+1.6-off_road(ways,p)))/set0.size()
					if cost>=value+room:break
				if cost>=value+room or !w.reachable(w.homes[0],set0[0]):continue
				value=minf(value,cost)
				found.append([cost,found.size(),set0])
			if found.is_empty():
				continue
			# People walk in eight directions and houses stand in the way: of the best
			# places the first one that is equally far for everybody.
			found.sort_custom(func(a,b):return a[0]<b[0] or a[0]==b[0] and a[1]<b[1])
			for row in found.slice(0,60 if room<2. else 400):
				var gap=uneven(w,row[2],spec.r)
				if gap<least-.004:
					least=gap
					best=row[2]
				if least<.05:break
			if least<.07:break
		if best==null:
			print("LANDMARK no place on ",m.id," near ",at)
			continue
		out.append_array(best)
	return out

# From the door of the hearth of row to its side of the ring.
static func walk(w,row:int,p:Vector2,r:float)->float:
	return Maps.reach(w,Maps.spot(w.match_map,row,Maps.DOOR),p+p.direction_to(w.homes[row])*(r+.75),.3)

# How much farther the one who has it worst walks to his nearest one, and to the next.
static func uneven(w,set0:Array,r:float)->float:
	var walks=[]
	for i in w.homes.size():
		var near=set0.duplicate()
		near.sort_custom(func(a,b):return a.distance_squared_to(w.homes[i])<b.distance_squared_to(w.homes[i]))
		var row=near.slice(0,2).map(func(p):return walk(w,i,p,r))
		row.sort()
		walks.append(row)
	var most=.0
	for k in mini(2,set0.size()):
		var row=walks.map(func(a):return a[k])
		if row.all(is_finite):most=maxf(most,1.-row.min()/row.max())
		elif k==0 or row.any(is_finite):return 1.
	return most

# The rows for vigils.gd. On every PC in the same order.
static func rows(w)->Array:
	var spec=TABLE.get(w.match_map.get("id",""),{})
	var out=[]
	for p in places(w):
		# It looks to the south like the other stones, and a little to the middle.
		var angle=clampf(wrapf(PI*.5-(-p).angle(),-PI,PI),-.42,.42)
		var one=copy(spec,out.size())
		out.append({"p":p,"to":p,"angle":angle if angle!=.0 else .001,"r":spec.r,"need":spec.need,"ticks":spec.secs*40,
			"gift":one.gift,"count":one.n,"title":one.title,"good":one.good,"land":w.match_map.id,"work":[],"heads":[]})
	return out

# Name and gift of the copy i of a landmark.
static func copy(spec:Dictionary,i:int)->Dictionary:
	var one={"title":spec.title,"gift":spec.gift,"n":spec.n,"good":spec.good}
	var more=spec.get("more",[])
	if i>0 and i<=more.size():one.merge(more[i-1],true)
	return one

# What the landmarks of a map give, for the page where the map is chosen.
static func prizes(spec:Dictionary)->String:
	for one in spec.get("more",[]):
		if one.get("gift",spec.gift)!=spec.gift:return "Some give %s, the others %s."%[words(spec.gift,spec.n),words(one.gift,one.n)]
	return "%s: %s."%[words(spec.gift,spec.n),spec.good.left(1).to_lower()+spec.good.substr(1)]

# --- the rules, for up to four tribes ----------------------------------------------

# Work done in one step. Half the people need twice the time. More than enough
# give no bonus. (A mission has its own pace, vigils.gd.)
static func pace(n:int,need:int)->float:return clampf(float(n)/need,.0,1.)

# n: how many of each tribe kneel. Allies fill it together, enemies stop each other.
static func fill(g,v,s,n:Array):
	var camp=-1
	var sum=0
	var first=-1
	for r in n.size():
		if n[r]<=0:continue
		if camp>=0 and g.tribes.side[r]!=camp:return
		camp=g.tribes.side[r]
		sum+=n[r]
		if first<0:first=r
	if camp<0:
		s.progress=maxf(.0,s.progress-.5)
		if s.progress<=.0:_empty(g,s)
		return
	var gain=pace(sum,s.need)
	if s.side>=0 and g.tribes.side[s.side]!=camp:
		# What the others have done has to be undone first.
		s.progress=maxf(.0,s.progress-gain)
		if s.progress<=.0:_empty(g,s)
		return
	if s.side<0:
		_empty(g,s)
		_begin(g,v,s,first)
	# Of allies, whoever did most of the work gets the gift. A beaten tribe needs none.
	if s.side>=0 and !g.tribes.alive(s.side):s.work[s.side]=0
	for r in n.size():s.work[r]+=n[r]
	var lead=first
	for r in n.size():
		if n[r]>0 and s.work[r]>s.work[lead]:lead=r
	if s.side<0 or s.work[lead]>s.work[s.side]:s.side=lead
	s.progress+=gain
	if s.progress>=s.ticks:_finish(g,v,s,s.side)

static func _empty(g,s):
	s.side=-1
	s.work=g.tribes.row_of(0)

static func _begin(g,v,s,row:int):
	g.mixbus.spot("tide",s.p,.34,3.,s.id+7100)
	# Only words on this PC, so the pause between two of them is no matter of the rules.
	if g.tribes.foe(row) and g.tribes.alive(g.me) and g.tick_count>v.announced:
		v.announced=g.tick_count+1200
		g.tribes.tell(g.me,"The %s tribe kneels at the %s%s. Stop them."%[g.tribes.NAMES[row],s.title,where(g,s)],4.)

static func _finish(g,v,s,row:int):
	s.done[row]+=1
	s.last=row
	s.progress=.0
	s.at=g.tick_count
	s.rest=REST*40
	_empty(g,s)
	v.finished+=1
	var had=g.worship.stores.gifts(s.gift,row)
	g.worship.stores.give(row,s.gift,s.count)
	g.shake.hit("quake",s.p,.45)
	g.fx.ritual(s.p,4,3.4)
	var ring=g.fx.spells.back() if !g.fx.spells.is_empty() else null
	if ring and ring.kind==4 and ring.p==s.p:ring.m.set_shader_parameter("tint",Color("fff0a0")*.45)
	g.fx.burst(s.p,g.tribes.color(row),1.7,20,1.5)
	g.mixbus.spot("capture",s.p,.62,.5,s.id+7200)
	g.tribes.tell(g.me,taken(g,s,row,had),6. if row==g.me else 4.5)

static func awake(g,v,s):
	# The one next to our home is enough, there may be four.
	var home=g.tribes.list[g.me].home
	for o in v.stones:
		if o.kind=="landmark" and o.p.distance_squared_to(home)<s.p.distance_squared_to(home)-1.:return
	g.tribes.tell(g.me,"The %s works again. It gives %s"%[s.title,gives(s)+"."],3.5)

# --- words -----------------------------------------------------------------------

static func words(id,n:int)->String:
	var word:String=A.ACTIONS[id].title
	if id=="recall" and n!=1:return "%s, %d times free"%[word,n]
	if n!=1 and !word.ends_with("s"):word+="es" if word.ends_with("o") else "s"
	return "%d free %s"%[n,word]

static func casts(s)->String:return words(s.gift,s.count)
static func gives(s)->String:return casts(s)

static func taken(g,s,row:int,had:=0)->String:
	var now=g.worship.stores.gifts(s.gift,row)
	if row==g.me and now<had+s.count:return "You took the %s. You now have %s, the most you can keep."%[s.title,words(s.gift,now)]
	if row==g.me:return "You took the %s: %s. Find %s under Magic."%[s.title,casts(s),"it" if s.count==1 else "them"]
	var who="%s %s took the %s"%["Your ally" if g.tribes.friend(row) else "The",g.tribes.NAMES[row]+("" if g.tribes.friend(row) else " tribe"),s.title]
	var got=now-had
	return who+(" and got %s."%words(s.gift,got) if got>0 else ".")

# Which one of several, seen from the middle of the map.
static func where(g,s)->String:
	if g.worship.vigils.stones.size()<2 or s.p.length()<4.:return ""
	return " in the "+Maps.COMPASS[posmod(roundi(s.p.angle()/(PI*.25)),8)].to_lower()

# One line early in the match: that there is such a thing, and why to want it.
static func hint(g)->String:
	var best=null
	var home=g.tribes.list[g.me].home
	for s in g.worship.vigils.stones:
		if s.kind=="landmark" and (best==null or s.p.distance_squared_to(home)<best.p.distance_squared_to(home)):best=s
	return "" if best==null else "%s%s: %s. Send %d people to kneel there."%[best.title,where(g,best),casts(best),best.need]

static func clock(ticks:int)->String:
	var left=ceili(ticks*.025)
	return "%d:%02d"%[left/60,left%60]

# Who kneels there: our side, the others, and the first tribe of the others.
static func _who(g,s)->Array:
	var row=[0,0,-1]
	for r in s.heads.size():
		if s.heads[r]<=0:continue
		if g.tribes.is_ally(r,g.me):row[0]+=s.heads[r]
		else:
			row[1]+=s.heads[r]
			if row[2]<0:row[2]=r
	return row

static func _theirs(g,s)->bool:return s.side>=0 and !g.tribes.is_ally(s.side,g.me)

# What is missing there, for the plate. Empty while the clock of a full ring runs.
static func state_line(g,s)->String:
	if s.rest>0:return "You took it" if s.get("last",-1)==g.me else ("%s took it"%g.tribes.NAMES[s.last] if s.get("last",-1)>=0 else "")
	var n=_who(g,s)
	if n[1]:return "Drive %s away"%g.tribes.NAMES[n[2]]
	if n[0] and _theirs(g,s):return "Undoing the work of %s"%g.tribes.NAMES[s.side]
	if n[0]>=s.need:return ""
	var going=0
	for u in g.worship.vigils.at_stone(s.id):going+=int((u.kneel==s.id or u.vow_on) and g.tribes.is_ally(u.team,g.me))
	var left0=s.need-maxi(n[0],going)
	if n[0]:return "%d of %d people, %s left. More people are faster"%[n[0],s.need,clock(wait(s,n[0]))]
	if left0<s.need:return "On their way"
	return "Send %d people to kneel %d s"%[s.need,roundi(s.ticks*.025)]

# The steps it still takes with so many people.
static func wait(s,people:int)->int:return ceili((s.ticks-s.progress)/pace(people,s.need)-.001)

# How long it still takes, once nothing is missing.
static func left(g,s)->String:
	if s.rest>0:return "Again in "+clock(s.rest)
	var n=_who(g,s)
	return "%d s"%ceili(wait(s,n[0])*.025) if n[0]>=s.need and !n[1] and !_theirs(g,s) else ""

# --- the look ----------------------------------------------------------------------

# [model, scale, how deep it stands in the ground], measured on the model itself.
static func art(g,s)->Array:
	var spec=TABLE[s.land]
	var model=spec.model if ResourceLoader.exists("res://models/%s.glb"%spec.model) else spec.stand
	var o=g.asset(model)
	var mesh=o.get_child(0)
	var box=mesh.get_aabb().size*mesh.scale
	o.free()
	var size0=minf(spec.tall*ADULT/box.y,spec.wide*METRE/maxf(box.x,box.z))
	# On a gentle slope it goes in as deep as the lowest ground round its foot.
	var low=.0
	var foot=minf(spec.r,maxf(box.x,box.z)*.5*size0)
	for i in 12:low=maxf(low,g.world.altitude(s.p)-g.world.altitude(s.p+Vector2.from_angle(i*TAU/12.)*foot))
	return [model,size0,(minf(low,.3)+.04)/size0]
