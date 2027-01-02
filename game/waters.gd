extends RefCounted

# A half-step chart uses the same sampling points as the terrain. Inflate
# shoals for the hull, then join each usable landing to a real walkable
# beach. Docks are indexed by the water square, never a cached Node.
const DOMAIN=Rect2i(-168,-96,310,193)
const OFFSETS=[Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0),Vector2i(0,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(1,-1),Vector2i(-1,-1)]
const INSET=[Vector2i(0,0),Vector2i(2,0),Vector2i(-2,0),Vector2i(0,2),Vector2i(0,-2),Vector2i(1,1),Vector2i(-1,1),Vector2i(1,-1),Vector2i(-1,-1),Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0),Vector2i(0,-1)]
var wet=AStarGrid2D.new()
const Links=preload("res://island_paths.gd")
var wet_links=Links.new()
var land_links=Links.new()
var ports={}
var sectors={}
var w
var reach=[]
var altered=Rect2i()
var pressure=0
var ready=false
func _init(world):
	w=world
	var begin=Time.get_ticks_usec()
	wet.region=DOMAIN
	wet.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	wet.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	wet.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	wet.update()
	for y in range(-5,6):
		for x in range(-5,6):
			var q=Vector2i(x,y)
			if q.length_squared()>=5 and q.length_squared()<=25:reach.append(q)
	reach.sort_custom(func(a,b):return a.length_squared()<b.length_squared() if a.length_squared()!=b.length_squared() else (a.y<b.y if a.y!=b.y else a.x<b.x))
	rebuild(DOMAIN)
	ready=true
	w.changed_land.connect(edit)
	print("SEA map ",ports.size()," landings, ",Time.get_ticks_usec()-begin," us")
func edit(box):
	var area=box.grow(7).intersection(DOMAIN)
	if !area.has_area():return
	altered=altered.merge(area) if altered.has_area() else area
func sync():
	if !altered.has_area():return false
	rebuild(altered)
	altered=Rect2i()
	pressure+=1
	return true
func rebuild(area):
	var scan=area.grow(2).intersection(DOMAIN)
	var row=scan.size.x
	var bounds=scan.end
	var bank=PackedByteArray()
	bank.resize(scan.get_area())
	# Work entirely from one copy of the signed heights, rather than doing
	# a separate noise or screen-space water test for every path request.
	var heights=w.heights.get_data().to_float32_array()
	var origins=(scan.position.y+128)*w.W+scan.position.x+256
	var i=0
	for y in scan.size.y:
		var first=origins+y*w.W
		for x in row:
			bank[i]=int(heights[first+x]>-.155)
			i+=1
	# The foot of a boatyard's way stands in the water like a bank.
	for lane in w.lanes.values():
		if !lane[2]:continue
		for cell in lane[0]:
			if scan.has_point(cell):bank[cell.x-scan.position.x+(cell.y-scan.position.y)*row]=1
	# No boat floats on molten rock.
	for cell in w.lava:
		if scan.has_point(cell):bank[cell.x-scan.position.x+(cell.y-scan.position.y)*row]=1
	var displacements=PackedInt32Array()
	for o in INSET:displacements.append(o.x+o.y*row)
	for y in range(area.position.y,area.end.y):
		var base=(y-scan.position.y)*row-scan.position.x
		for x in range(area.position.x,area.end.x):
			var k=Vector2i(x,y)
			var solid=x<DOMAIN.position.x+2 or x>=DOMAIN.end.x-2 or y<DOMAIN.position.y+2 or y>=DOMAIN.end.y-2
			if !solid:
				var pos=base+x
				for d in displacements:
					if bank[pos+d]:
						solid=true
						break
			wet.set_point_solid(k,solid)
			wet_links.stamp(x,y,solid)
			if ready and ports.has(k):
				ports.erase(k)
				sectors[sector(k)].erase(k)
	for y in range(maxi(area.position.y,DOMAIN.position.y+2),mini(area.end.y,DOMAIN.end.y-2)):
		for x in range(maxi(area.position.x,DOMAIN.position.x+2),mini(area.end.x,DOMAIN.end.x-2)):
			var k=Vector2i(x,y)
			if wet.is_point_solid(k):continue
			var edge=false
			for n in OFFSETS:
				if wet.is_point_solid(k+n):
					edge=true
					break
			if !edge:continue
			for n in reach:
				var land=k+n
				var h=heights[(land.y+128)*w.W+land.x+256]
				if h<.14 or h>.82:continue
				if !w.passable(Vector2(land)*.5):continue
				var beach=Vector2(land)*.5
				ports[k]={"land":beach,"sea":Vector2(k)*.5,"key":k}
				var slot=sector(k)
				if !sectors.has(slot):sectors[slot]=[]
				sectors[slot].append(k)
				break
# The two charts both forbid diagonal travel past a blocked corner.
# Every legal diagonal therefore has two legal cardinal paths. Test only
# component membership while hovering, without asking A* for a path.
# The water chart is stamped by rebuild() on creation and after terrain
# changes, including when restoring a saved campaign.
func connected(a,b):
	if !open(a) or !open(b):return false
	var start=Vector2i((a*2).round())
	wet_links.remember(start)
	return !wet_links.blocked(start,Vector2i((b*2).round()))

func walk_zone(p):
	# All candidate beaches are passable. The other end must match
	# Globe.path's nearest(b,5), including its deterministic tie order.
	var target=w.nearest(p,5)
	if target==null:return null
	if land_links.shore!=w.routes.shore:
		land_links.shore=w.routes.shore.duplicate()
		land_links.components.clear()
	var finish=Vector2i((target*2).round())
	land_links.remember(finish)
	return finish

func joins_land(mark,zone):
	return zone!=null and !land_links.blocked(Vector2i((mark*2).round()),zone)

func open(p):
	var cell=Vector2i((p*2).round())
	return DOMAIN.has_point(cell) and !wet.is_point_solid(cell)
func nearby(q,r=1.85):
	var cell=Vector2i((q*2.).round())
	if !DOMAIN.has_point(cell):return null
	if open(q):return q
	var radius=ceili(r*2)
	var mark=null
	var best=r*r+.0001
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var k=cell+Vector2i(x,y)
			if !DOMAIN.has_point(k) or wet.is_point_solid(k):continue
			var p=Vector2(k)*.5
			var d=p.distance_squared_to(q)
			if d<best:mark=p;best=d
	return mark
func route(a,b):
	var path=PackedVector2Array()
	if !open(a) or !open(b):return path
	var ids=wet.get_id_path(Vector2i((a*2).round()),Vector2i((b*2).round()))
	for i in range(1,ids.size()-1):
		if ids[i]-ids[i-1]!=ids[i+1]-ids[i]:path.append(Vector2(ids[i])*.5)
	if !ids.is_empty():path.append(b)
	return path
# A shoreline can include a half-metre pocket left by a raised causeway.
# Only allow new launches into a connected body of navigable water.
# Run this small cardinal flood on the shortlisted cell, never on every
# coastal cell. This uses the same corner rule as route after terraforming.
func launchable(k:Vector2i)->bool:
	var seen={k:true}
	var edge=[k]
	var next=0
	while next<edge.size():
		var p:Vector2i=edge[next]
		next+=1
		for i in 4:
			var n:Vector2i=p+OFFSETS[i]
			if seen.has(n) or !DOMAIN.has_point(n) or wet.is_point_solid(n):continue
			seen[n]=true
			edge.append(n)
			if edge.size()>=12:return true
	return false
# Index by water cell in eight-metre sectors. A port's land coordinate
# lies no more than five half-cells from its water cell, by reach above.
func sector(k:Vector2i)->Vector2i:
	return Vector2i(k.x>>4,k.y>>4)

func port_keys(q:Vector2,r:float,water:bool)->Array:
	var pad=r+(.0002 if water else 2.5002)
	var matches=[]
	for y in range(floori((q.y-pad)*.125),floori((q.y+pad)*.125)+1):
		for x in range(floori((q.x-pad)*.125),floori((q.x+pad)*.125)+1):
			var slot=Vector2i(x,y)
			if sectors.has(slot):matches.append_array(sectors[slot])
	return matches

func shore(q,r,origin=null,waterside=false,walk=null,exclude=[],hover_only=false,want=null):
	# A promise of landing includes a real walk from the gangway. Try the
	# next beach if the nearest coast belongs to a different island.
	var candidates=[]
	var first=null
	var lowest=INF
	var scope:Variant=ports
	if hover_only:scope=port_keys(q,r,waterside)
	for k in scope:
		var port=ports[k]
		var d=q.distance_squared_to(port.sea if waterside else port.land)
		if d>r*r or !w.passable(port.land):continue
		var taken=false
		for point in exclude:
			if point.distance_squared_to(port.sea)<3.05:
				taken=true
				break
		if taken:continue
		var extra=origin.distance_to(port.sea)*.074 if origin!=null else 0.
		var cost=d+extra
		if hover_only and cost<=lowest and (want==null or want.call(port)):
			if first==null or cost<lowest or k.y<first.key.y or (k.y==first.key.y and k.x<first.key.x):
				first=port
				lowest=cost
		candidates.append([cost,k])
	var checked={}
	var zone=walk_zone(walk) if hover_only and walk!=null and !candidates.is_empty() else null
	if hover_only and walk!=null and zone==null:return null
	# Try the exact cheapest eligible port on hover. Only a blocked
	# first choice needs the full sort. Committed orders always sort.
	if hover_only and origin!=null and first!=null:
		if (walk==null or joins_land(first.land,zone)) and connected(origin,first.sea):
			return first
	candidates.sort_custom(func(a,b):return a[0]<b[0] if a[0]!=b[0] else (a[1].y<b[1].y if a[1].y!=b[1].y else a[1].x<b[1].x))
	for i in mini(32 if want==null else 170,candidates.size()):
		var mark=ports[candidates[i][1]]
		if want!=null and !want.call(mark):continue
		if origin==null and !launchable(mark.key):continue
		if walk!=null:
			if !checked.has(mark.land):
				checked[mark.land]=joins_land(mark.land,zone) if hover_only else !w.path(mark.land,walk).is_empty()
			if !checked[mark.land]:continue
		if origin!=null:
			var clear=connected(origin,mark.sea) if hover_only else !route(origin,mark.sea).is_empty()
			if !clear:continue
		return mark
	return null
