extends RefCounted

# The one rule for powers that move the ground: Upwell, Undertow, Earthquake,
# Terrace and Caldera. It is asked with the pointer, at the click, again when
# the chant ends, and by the rival. How far each power really moves the ground
# is "ground" in catalogue.gd; the size of a place is written with the place.
#
# 1. Key places (your hearth, beacons, stones, camps, prisons, landings and
#    whatever the story needs) must lie outside that circle. Houses and
#    lookouts, and the other side's hearth, only keep their foundations: a
#    village can still be attacked from its edge.
# 2. Undertow is the only power that takes away ground to walk on. It may not
#    cut a key place off from any other it is joined to, nor flood a road
#    somebody is being led along. The gold ripples count as raised for this:
#    a flooded crossing can always be raised again there.
# 3. What the story asks for is let through by wants() in its scene.
const A=preload("res://catalogue.gd")
const Paths=preload("res://island_paths.gd")
const FOUNDATION=.5
# A harbour, a berth or a slipway is only spoilt by land that rises out of the
# sea, and that reaches a little farther than anybody sees on a hillside.
const FILL=6.
const RIPPLE=1.9 # main.gd aims an Upwell this near a gold ripple right at it
# How far wants() goes: the place may be close, or the land will not even move.
const NEAR=1
const ALL=2
# The dry crown of a raised crossing, a little shorter than it really is.
const CROSSING=4.9
var g
var w
var asked=[]
var answer=""

func _init(game):
	g=game
	w=g.world

func shapes(id)->bool:
	return A.ACTIONS[id].has("ground")

# "" or the reason. One question a tick is remembered, for a resting pointer.
func why(id,p,side=0)->String:
	var now=[id,p,side,g.tick_count,w.revision,w.occupied.size(),w.edits.size()]
	if now!=asked:
		asked=now
		answer=_why(id,p,side)
	return answer

func _why(id,p,side):
	var cone=id in ["terrace","caldera"]
	if id=="earthquake" and w.altitude(p)<.29:return "Open the fault on land."
	if cone and w.altitude(p)<.33:return "Choose a dry patch of land."
	if p.distance_to(w.VENT)<(3.7 if cone else 3.3):return "Too close to the volcano. Aim farther away."
	if !w.edits.is_empty():return "Wait for the earth to settle."
	var asks=wants(id,p,side)
	if asks==ALL:return ""
	# A fault runs round a foundation, and may be aimed right at a house.
	if id!="earthquake":
		for pair in w.occupied:
			if p.distance_to(pair[0])<pair[1]+FOUNDATION:return farther(id,"this building")
	if asks==0:
		var hit=nearest(id,p,side)
		if !hit.is_empty() and hit.gap<.0:return farther(id,hit.name)
	return cuts(p,side) if id=="undertow" else ""

# The ring is drawn round the place while the power is held (waymarks.gd).
static func farther(id,name)->String:
	return "%s must land farther from %s. Move outside the red ring."%[A.ACTIONS[id].title,name]

# What the ring is drawn round: the building that refuses here, else the nearest place.
func fence(id,p,side=0)->Dictionary:
	if id!="earthquake":
		for pair in w.occupied:
			var r=pair[1]+FOUNDATION
			if p.distance_to(pair[0])<r:return {"p":pair[0],"name":"this building","r":r,"gap":p.distance_to(pair[0])-r}
	return nearest(id,p,side) if wants(id,p,side)==0 else {}

func wants(id,p,side):
	if id=="upwell" and g.active_crossings.any(func(q):return q.distance_to(p)<RIPPLE):return NEAR
	return g.mission.wants(id,p) if g.mission and side==0 else 0

# --- places ------------------------------------------------------------------

# {p, size, name}. sea: a place on the water. road: only has to stay in reach.
# loose: not even that.
func places(side=0)->Array:
	var list=[{"p":g.BASE,"size":1.3,"name":"your hearth" if side==0 else "the hearth","road":side!=0,"home":true},
		{"p":g.RED,"size":1.2,"name":"the enemy hearth","road":side==0}]
	# In a free match the rival's road may be flooded: that navigator has Upwell.
	list[1].loose=g.stage_index<0
	if g.shared:
		list=[]
		for t in g.tribes.list:
			if t.out>=.0:continue
			var own=t.row==side
			list.append({"p":t.home,"size":1.3,"name":"your hearth" if own else "the hearth of the %s tribe"%g.tribes.NAMES[t.row],"road":!own,"loose":!own})
			if own:list.back().home=true
	for gate in g.gates:
		list.append({"p":gate.p,"size":1.35,"name":"the beacon at "+gate.name if g.stage_index>=0 else "the %s gate"%gate.name})
	if g.worship:
		var vigils=g.worship.vigils
		for s in vigils.stones:
			if s.state!="sunk":list.append({"p":s.p,"size":vigils.radius_of(s),"name":"the "+vigils.title(s).trim_prefix("The ")})
		for row in g.worship.cells.rows:
			if g.worship.cells.standing(row):list.append({"p":row.p,"size":2.35,"name":"the prison"})
	if g.omens:
		var camps={}
		for s in g.omens.settlers:
			if s.state=="free":camps.get_or_add(s.camp,[]).append(s.p)
		for people in camps.values():
			var middle=Vector2.ZERO
			for q in people:middle+=q/people.size()
			list.append({"p":middle,"size":1.,"name":"the settlers' camp"})
	for id in w.lanes:
		if id<0:continue
		var middle=Vector2.ZERO
		for cell in w.lanes[id][0]:middle+=Vector2(cell)*.5/w.lanes[id][0].size()
		list.append({"p":middle,"size":.6,"name":"the boatyard's slipway","sea":true})
	if g.mission:list.append_array(g.mission.landmarks())
	return list

# How far from a place the aim has to stay, 0 where this power does no harm.
func berth(id,place,p)->float:
	if place.get("road",false):return .0
	if place.get("sea",false):return FILL+place.size if id=="upwell" else .0
	# Out on the water Upwell raises a road, which spoils nothing on land. And
	# Terrace is there to mend the ground round your own hearth.
	if (id=="upwell" and w.altitude(p)<.12) or (id=="terrace" and place.has("home")):return .0
	return A.ACTIONS[id].ground+place.size

# The place whose edge is closest to p: {p, name, r, gap}. Inside it gap < 0.
func nearest(id,p,side=0)->Dictionary:
	var best={}
	for place in places(side):
		var r=berth(id,place,p)
		if r<=.0:continue
		var gap=p.distance_to(place.p)-r
		if best.is_empty() or gap<best.gap:best={"p":place.p,"name":place.name,"r":r,"gap":gap}
	return best

# --- roads -------------------------------------------------------------------

# Twelve cells round a place where people stand when they come to it.
func _ring(place)->Array:
	var cells=[]
	for i in 12:
		var cell=Vector2i(((place.p+Vector2.from_angle(i*TAU/12.)*(place.size+.8))*2.).round())
		if w.nav.is_in_boundsv(cell) and !w.nav.is_point_solid(cell):cells.append(cell)
	return cells

# Which land the most of these cells lie on: [its number in roots, how many].
static func _land(paths,roots,cells)->Array:
	var best=[-1,0]
	for k in roots.size():
		paths.remember(roots[k])
		var n=0
		for cell in cells:n+=int(!paths.blocked(roots[k],cell))
		if n>best[1]:best=[k,n]
		if n==cells.size():break
	for cell in cells:
		if best[1]*2>=cells.size():break
		var known=false
		for root in roots:
			paths.remember(root)
			known=known or !paths.blocked(root,cell)
		if known:continue
		paths.remember(cell)
		roots.append(cell)
		var n=0
		for other in cells:n+=int(!paths.blocked(cell,other))
		if n>best[1]:best=[roots.size()-1,n]
	return best

func cuts(p,side=0)->String:
	var hole=[]
	for c in w.reshape_plan(p,false,g.tribes.tribe(side).home)[0]:
		var cell=Vector2i(c[0],c[1])
		if c[3]<.13 and w.nav.is_in_boundsv(cell) and !w.nav.is_point_solid(cell):hole.append(cell)
	if hole.is_empty():return ""
	var road=g.mission.led_road() if g.mission else PackedVector2Array()
	for i in range(1,road.size()):
		if Geometry2D.get_closest_point_to_segment(p,road[i-1],road[i]).distance_to(p)>A.ACTIONS.undertow.radius:continue
		for cell in hole:
			var q=Vector2(cell)*.5
			if Geometry2D.get_closest_point_to_segment(q,road[i-1],road[i]).distance_squared_to(q)<.3:return "They still have to walk this road."
	var after=Paths.new()
	after.shore=w.routes.shore.duplicate()
	for cell in hole:after.stamp(cell.x,cell.y,true)
	for i in (w.profile.get("channels",[0,1]) if w.match_map.is_empty() else []):
		var axis=(w.GATES[i]-w.BASE).normalized()
		var plots=w.plots_near(w.BRIDGES[i],CROSSING+1.,.0)
		for along in range(-12,13):
			for off in range(-1,2):
				var cell=Vector2i(((w.BRIDGES[i]+axis*(along*CROSSING/12.)+axis.orthogonal()*(off*.45))*2.).round())
				if !plots.any(func(pair):return pair[0].distance_to(Vector2(cell)*.5)<pair[1]):after.stamp(cell.x,cell.y,false)
	# Whoever is joined now has to stay joined, with half the room round it.
	var roots=[]
	var lands={}
	for place in places(side):
		if place.get("sea",false) or place.get("loose",false):continue
		var cells=_ring(place)
		if cells.is_empty():continue
		var now=_land(w.routes,roots,cells)
		lands.get_or_add(now[0],[]).append([place,cells,mini(6,now[1])])
	for group in lands.values():
		var ends=[]
		var homes=[]
		for row in group:homes.append(_land(after,ends,row[1].filter(func(cell):return after.open(cell))))
		# The land most of them end up on is the one that counts.
		var votes={}
		var main=-1
		for spot in homes:
			votes[spot[0]]=votes.get(spot[0],0)+1
			if spot[0]>=0 and (main<0 or votes[spot[0]]>votes[main]):main=spot[0]
		for j in group.size():
			if homes[j][0]!=main or homes[j][1]<group[j][2]:return "This would cut off %s."%group[j][0].name
	return ""
