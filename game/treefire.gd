extends RefCounted

# Trees that burn. What falls from the sky in flames, lightning, the Mage's fire, lava and
# the gas out of an earthquake set the trees around on fire. Each burns for some seconds at
# its own pace, may light a neighbour, then falls as dead wood. In a wood somebody still
# needs it grows back in time, as after every other power.
# Counted in ticks and the same on every PC. The flames themselves are those of fires.gd.
const MOST=34         # trees burning at a time
const SPREAD=1.25     # metres to a neighbour that may catch fire
const KIN=2           # how often the fire may jump on
var g
var w
var rows=[]           # [index in world.props, or -1-index in climate.woods, tick it falls, tick it lights others, jump]
var lit={}
var burnt=0           # only for the trials

func _init(game):
	g=game
	w=g.world

func tree(i:int):
	if i>=0:return w.props[i] if i<w.props.size() else null
	return g.climate.woods[-1-i] if -1-i<g.climate.woods.size() else null

func alive(i:int)->bool:
	var o=tree(i)
	if o==null or o.get("cleared",false):return false
	if i<0:return o.get("kind","")=="oak"
	var lot=g.village.buckets.get(i) if g.village else null
	return !(lot and lot.stock<=0) and w.prop_factor(o,w.altitude(o.p))>=.12

static func dice(p:Vector2,salt:int)->int:
	return absi(hash(Vector3i(roundi(p.x*50.),roundi(p.y*50.),salt)))

# The trees in the ring catch fire, the nearest first.
func ignite(p:Vector2,radius:float,most=6,jump=0)->int:
	if rows.size()>=MOST or !g.bodies:return 0
	var b=g.bodies
	if !b.index_ready:b.index_trees()
	var near=[]
	var tl=Vector2i(((p-Vector2.ONE*radius)*.25).floor())
	var br=Vector2i(((p+Vector2.ONE*radius)*.25).floor())
	for x in range(tl.x,br.x+1):
		for y in range(tl.y,br.y+1):
			for i in b.tree_map.get(Vector2i(x,y),[]):
				var d=w.props[i].p.distance_squared_to(p)
				if d<=radius*radius and !lit.has(i) and alive(i):near.append([d,i])
	for k in g.climate.woods.size():
		var d=g.climate.woods[k].p.distance_squared_to(p)
		if d<=radius*radius and !lit.has(-1-k) and alive(-1-k):near.append([d,-1-k])
	near.sort_custom(func(a,c):return a[0]<c[0] or a[0]==c[0] and a[1]<c[1])
	var n=0
	for row in near:
		if n>=most or rows.size()>=MOST:break
		var q:Vector2=tree(row[1]).p
		if w.altitude(q)<.05 or g.rites.fires.soaked(q):continue
		var die=dice(q,g.tick_count)
		var last=190+die%150
		rows.append([row[1],g.tick_count+last,g.tick_count+last*2/5,jump])
		lit[row[1]]=true
		flames(q,last*.025,die)
		n+=1
	return n

func flames(q:Vector2,secs:float,die:int):
	var turn=Vector2.from_angle(die%63*.1)
	g.climate.blaze(q,.62,1.05,secs)
	g.climate.blaze(q+turn*.56,.16,.5,secs*.8)

func step():
	if rows.is_empty():return
	for i in range(rows.size()-1,-1,-1):
		var row=rows[i]
		if !alive(row[0]):
			lit.erase(row[0])
			rows.remove_at(i)
			continue
		var q:Vector2=tree(row[0]).p
		if g.tick_count%10==0 and g.rites.fires.soaked(q):
			# A wave puts it out.
			lit.erase(row[0])
			rows.remove_at(i)
			continue
		if g.tick_count==row[2] and row[3]<KIN and dice(q,7)%100<46:ignite(q,SPREAD,1,row[3]+1)
		if g.tick_count>=row[1]:
			lit.erase(row[0])
			rows.remove_at(i)
			burnt+=1
			g.bodies.fell(q,.05,Vector2.from_angle(dice(q,3)%63*.1)*.3,"fire")

# An entry of climate.woods is taken out: those behind it move up by one.
func gone(k:int):
	lit={}
	for i in range(rows.size()-1,-1,-1):
		if rows[i][0]==-1-k:
			rows.remove_at(i)
			continue
		if rows[i][0]<-1-k:rows[i][0]+=1
		lit[rows[i][0]]=true

func clear():
	rows=[]
	lit={}

func snapshot()->Array:
	return rows.map(func(r):return [r[0],r[1]-g.tick_count,r[2]-g.tick_count,r[3]])

func restore(list):
	clear()
	if !(list is Array):return
	for r in list:
		if r is Array and r.size()==4 and r.all(func(v):return v is int) and alive(r[0]) and !lit.has(r[0]) and rows.size()<MOST:
			rows.append([r[0],g.tick_count+clampi(r[1],1,900),g.tick_count+r[2],clampi(r[3],0,KIN)])
			lit[r[0]]=true

func stamp()->Array:
	return [rows.size(),rows.back() if !rows.is_empty() else []]
