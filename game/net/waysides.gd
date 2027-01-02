extends Node3D

# Small temples and campfires beside the ways of a shared map. For the eye only:
# nobody is stopped by them, no rule reads them and the pointer never answers.
# They stand by the turn of the map like everything else, so every tribe passes
# the same ones. Always outside the ground for houses and away from the gates.
const Maps=preload("res://net/shared_maps.gd")
const Landmarks=preload("res://net/landmarks.gd")
# model, height in adults: what stands behind the fire, by the country
const STAND={"green":[["sanctum",2.4],["shrine",2.]],"snow":[["sanctum",2.4],["totem",2.6]],"desert":[["shrine",2.],["sanctum",2.4]],
	"coast":[["totem",2.6],["shrine",2.]],"volcano":[["totem",2.6],["sanctum",2.4]],"tropic":[["totem",2.6],["sanctum",2.4]],
	"autumn":[["shrine",2.],["totem",2.6]],"steppe":[["totem",2.6],["sanctum",2.4]]}
const FAR=70.
var g
var w
var sets=[]      # {p, parts:[[node, place]], fire, lamp}
var seen=-1

func _init(game):
	g=game
	w=g.world
	name="Waysides"
	# The flicker of a lamp comes from the numbers of climate.gd. They go on as if nothing had been here.
	var was=g.climate.rng.state
	var stands=STAND.get(w.match_map.look,STAND.green)
	var i=0
	for set0 in spots(w,g.worship.vigils.stones.map(func(s):return s.p)):
		for row in set0:_make(row[0],row[1],stands[i%stands.size()])
		i+=1
	g.climate.rng.state=was

# Groups of copies, each [place, direction to the way].
static func spots(w,stones:Array)->Array:
	var m=w.match_map
	var turns=Maps.TURNS[m.turn]
	var ways=Landmarks.roads(w)
	# People also walk to the landmark next to them.
	if !stones.is_empty():
		var goal=stones[0]
		for p in stones:
			if p.distance_squared_to(w.homes[0])<goal.distance_squared_to(w.homes[0]):goal=p
		var path=w.path(w.homes[0],goal)
		if !path.is_empty():ways.append(path)
	var want={2:3,3:2,4:2}[turns.size()]
	var tries=[]
	for path in ways:
		for k in range(1,path.size()):
			var a=path[k-1]
			var b=path[k]
			if a.distance_squared_to(b)<.04:continue
			var side=(b-a).normalized().orthogonal()
			for j in ceili(a.distance_to(b)/1.3):
				var q=a.move_toward(b,j*1.3)
				for off in [2.7,-2.7,3.5,-3.5,5.,-5.,7.,-7.,9.,-9.,11.,-11.]:tries.append([hash([q.snappedf(.25),off])%997+int(absf(off)*180.),q+side*off,-side*signf(off),absf(off)])
	# On an island the ways are short: anywhere outside the village, looking to it.
	if m.get("boats",false):
		var home=w.homes[0]
		for y in range(-30,31):
			for x in range(-30,31):
				var q=home+Vector2(x,y)*.8
				if q.distance_squared_to(home)<576. and q.distance_squared_to(home)>146.:tries.append([2000+hash([x,y])%997,q,q.direction_to(home),8.])
	tries.sort_custom(func(x,y):return x[0]<y[0] or x[0]==y[0] and (x[1].x<y[1].x or x[1].x==y[1].x and x[1].y<y[1].y))
	var out=[]
	# homes, gates, slope, trees, how far from the way at most
	for tier in [[14.5,8.6,.24,1.7,4.],[12.6,7.,.36,1.3,8.],[12.6,6.,.36,1.3,8.],[12.1,5.,.42,1.3,12.],[12.1,5.,.46,1.05,12.],[12.1,5.,.5,1.05,14.]]:
		for t in tries:
			if t[3]>tier[4] or out.any(func(o):return o.any(func(k):return k[0].distance_squared_to(t[1])<110.)):continue
			var set0=_fit(w,m,turns,ways,stones,t[1],t[2],tier)
			if set0.is_empty():continue
			out.append(set0)
			if out.size()>=want:return out
	return out

static func _fit(w,m,turns,ways,stones,p:Vector2,dir:Vector2,tier)->Array:
	var out=[]
	var at=Maps.back(turns[0],p)
	var to=Maps.back(turns[0],dir)
	for o in turns:
		var c=Maps.turn(o,at)
		if w.homes.any(func(k):return k.distance_squared_to(c)<tier[0]*tier[0]) or w.GATES.any(func(k):return k.distance_squared_to(c)<tier[1]*tier[1]):return []
		if stones.any(func(k):return k.distance_squared_to(c)<(37. if tier[0]>12.2 else 21.)) or w.occupied.any(func(k):return k[0].distance_to(c)<k[1]+1.7):return []
		if out.any(func(k):return k[0].distance_squared_to(c)<36.):return []
		if Landmarks.rough(w,c,1.5,.42)>tier[2] or Landmarks.trees(w,c,tier[3]) or Landmarks.off_road(ways,c)<2.3:return []
		if Maps.slope(w,c)>(.22 if tier[4]<9. else .4) or Landmarks.trees(w,c+Vector2(.0,1.5),1.1 if tier[3]>1.1 else .8):return []
		if absf(w.altitude(c)-_beside(w,ways,c))>(1.1 if tier[4]<14. else 2.2):return []
		# No trunk in the flames.
		var way=Maps.turn(o,to)
		if Landmarks.trees(w,c+way.rotated(.55)*.85,1.):return []
		out.append([c,way])
	return out

# How high the nearest way runs.
static func _beside(w,ways:Array,c:Vector2)->float:
	var best=c
	var d=INF
	for path in ways:
		for i in range(1,path.size()):
			var q=Geometry2D.get_closest_point_to_segment(c,path[i-1],path[i])
			if q.distance_squared_to(c)<d:
				d=q.distance_squared_to(c)
				best=q
	return w.altitude(best)

func _make(p:Vector2,dir:Vector2,what:Array):
	preload("res://net/shared_flora.gd").keep(p,1.8)
	var item={"p":p,"parts":[]}
	var back=p-dir*.35
	_part(item,what[0],back,what[1]*Landmarks.ADULT,PI*.5-dir.angle())
	for k in 2:
		var q=p+dir.rotated(-1.9+k*3.4)*(.95+.2*k)
		_part(item,"stones",q,.20+.07*k,k*2.1)
	item.fire=p+dir.rotated(.55)*.85
	item.lamp=g.climate.lamp(item.fire,.11,1.)
	sets.append(item)

func _part(item,model:String,p:Vector2,tall:float,angle:float):
	var o=g.asset(model)
	var scale0=tall/o.get_child(0).get_aabb().size.y
	o.free()
	var low=.0
	for i in 6:low=maxf(low,w.altitude(p)-w.altitude(p+Vector2.from_angle(i*TAU/6.)*tall*.4))
	var node=g.climate.draw_asset(model,p,scale0,angle,false,(minf(low,.2)+.03)/scale0)
	var mesh=node.get_child(0)
	mesh.visibility_range_end=FAR
	mesh.visibility_range_end_margin=4.
	item.parts.append([node,p])

# The powers may lift or sink the ground under them.
func render():
	if seen==w.revision and w.edits.is_empty():return
	seen=w.revision
	for item in sets:
		var dry=w.altitude(item.p)>.12
		item.lamp.doused=!dry
		for part in item.parts:
			part[0].visible=dry
			part[0].position=w.spot(part[1])
