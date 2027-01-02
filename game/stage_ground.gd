extends RefCounted
# The ground a scene plays on. Nobody stands on a wall: for as long as a scene
# runs, the land under its people is worn down to a gentle beach, or evened out
# to a green one can put a table on. The coastline stays where it is, houses
# keep the ground they stand on, and close() of cinema.gd puts every height
# back bit by bit as it was. Rules, paths and saves never see any of it: the
# battle is held while a scene runs, and nothing here touches the walking grid.
const EASE=.13    # metres of rise per metre where people stand: 7.5 degrees
const WILD=1.7    # and where the bed meets the land as it was
const NEAR=1.3    # this close to a house the land may be steeper: it has to meet the walls
const SHELF=.32  # how the sand goes on under the water
const WET=.05     # the last strip of sand before the water
const DRY=.2     # sand no wave reaches
const POND=60     # cells of half a metre: more than that is a lake of its own
var w
var was={}        # Vector2i -> height before the scene
var moved=[]      # [node, transform before, transform while the scene runs]
var plants=[]
var brush=[]
var beds=[]
# Test word "wild": everything as it was before this file, for pictures side by side.
static var wild=OS.get_cmdline_user_args().has("wild")

static func of(c):
	if !c.stage.has_meta("ground"):
		var one=new()
		one.w=c.w
		c.stage.set_meta("ground",one)
	return c.stage.get_meta("ground")

# On the tops of the hills the land is bare rock, however level it is. Round
# these people it is turf while the scene runs.
static func turf(c,p:Vector2,r:float):
	if wild or c.w.sea_mat==null:return
	of(c)
	c.w.sea_mat.set_shader_parameter("lawn",Vector3(p.x,p.y,r*.45))

static func back(c):
	if is_instance_valid(c.w) and c.w.sea_mat!=null:c.w.sea_mat.set_shader_parameter("lawn",Vector3(0,0,-99))
	if is_instance_valid(c.stage) and c.stage.has_meta("ground"):
		c.stage.get_meta("ground").undo()
		# A spell that was still at work when the scene began makes the climate seat
		# its trees, palisades and lamps on lent ground. Back with them, too.
		var sky=c.g.climate
		if is_instance_valid(sky) and !wild:
			for o in sky.woods:
				if is_instance_valid(o.node):o.node.position=c.w.spot(o.p)
			for o in sky.lamps:
				if !o.has("rest") and is_instance_valid(o.node):o.node.position=c.w.spot(o.p,o.height)
		c.stage.remove_meta("ground")

# A beach: rows of [from, to, radius]. Banks are worn down, nothing is raised but
# a hollow the sea could never have run into: worn down round it, that would be a
# puddle of surf in the middle of the stage.
static func beach(c,rows:Array,blend:float=5.):
	of(c).shape(c,rows,blend,null)

# A green: the same, at the height of the place itself, filled up where it falls away.
static func green(c,rows:Array,blend:float=4.,high=null):
	var o=of(c)
	if high==null:
		var list=[]
		for q in rows:
			for k in 13:list.append(c.w.altitude(q[0].lerp(q[1],.5)+Vector2.from_angle(k*2.4)*.45*float(q[2])*sqrt(k/12.)))
		list.sort()
		high=maxf(.2,list[list.size()/2])
		# A house in the middle of it cannot move, so the green comes to the house.
		var near=1.2
		for q in c.w.occupied:
			if float(q[1])<.5:continue
			var d=away(q[0],rows)-float(q[1])
			if d<near and c.w.altitude(q[0])>.2:
				near=d
				high=c.w.altitude(q[0])
	o.shape(c,rows,blend,high)

# A floor: truly flat, for long furniture. A green still rolls by a hand's
# breadth, and a table that bridges it leaves its feet and its guests in the air.
static func level(c,rows:Array,high:float,blend:float=3.):
	of(c).shape(c,rows,blend,high,.0)

# One round place.
static func spot(c,p:Vector2,r:float,blend:float=4.,high=null):
	green(c,[[p,p,r]],blend,high)

# Too steep to stand on: more than 12 degrees under two feet.
static func steep(w,q:Vector2)->bool:
	if wild:return false
	return maxf(absf(w.altitude(q+Vector2(.14,0))-w.altitude(q-Vector2(.14,0))),absf(w.altitude(q+Vector2(0,.14))-w.altitude(q-Vector2(0,.14))))>.052

# The nearest place somebody can stand on, for whoever would end up on a bank
# beside a house. Level places stay exactly what the scene asked for.
static func foothold(w,p:Vector2)->Vector2:
	if w.altitude(p)<.05 or !steep(w,p):return p
	for k in range(1,9):
		for i in 12:
			var q=p+Vector2.from_angle(i*TAU/12.)*k*.15
			if w.altitude(q)>.05 and w.passable(q) and !steep(w,q):return q
	return p

static func away(q:Vector2,rows:Array)->float:
	var d=INF
	for row in rows:d=minf(d,Geometry2D.get_closest_point_to_segment(q,row[0],row[1]).distance_to(q)-float(row[2]))
	return maxf(.0,d)

func away_all(q:Vector2)->float:
	return INF if beds.is_empty() else away(q,beds)

func shape(c,rows:Array,blend:float,high,roll:float=EASE*.5):
	if wild:return
	beds.append_array(rows)
	var box=Rect2(rows[0][0],Vector2.ZERO)
	for row in rows:
		for q in [row[0],row[1]]:
			box=box.expand(q-Vector2.ONE*(float(row[2])+blend))
			box=box.expand(q+Vector2.ONE*(float(row[2])+blend))
	var from=Vector2i((box.position*2.).floor())
	var wide=int(ceil(box.size.x*2.))+2
	var tall=int(ceil(box.size.y*2.))+2
	from.y=clampi(from.y,-126,126)
	tall=mini(tall,126-from.y)
	var houses=[]
	for q in w.occupied:
		# Braziers and stones are light: they go down with the land (stood).
		if float(q[1])<.5:continue
		# Next to a house on the same height there is nothing to bridge.
		if box.grow(float(q[1])+2.).has_point(q[0]):houses.append([q[0],float(q[1]),high!=null and absf(w.altitude(q[0])-high)<.2])
	var h=PackedFloat32Array()
	var old=PackedFloat32Array()
	var steep=PackedFloat32Array()
	for y in tall:
		for x in wide:
			var at=from+Vector2i(x,y)
			var q=Vector2(at)*.5
			var e=w.raw(at.x,at.y)
			old.append(e)
			var d=away(q,rows)
			var m=INF if d>=blend else lerpf(EASE,WILD,smoothstep(.0,1.,d/blend))
			var built=INF
			for b in houses:built=minf(built,b[0].distance_to(q)-b[1]+(NEAR if b[2] and b[0].distance_to(q)>b[1]-.05 else .0))
			if built<.35:m=INF
			elif built<NEAR:m=maxf(m,lerpf(WILD,EASE,smoothstep(.35,NEAR,built)))
			steep.append(m)
			if high!=null and m<INF:
				# Within a cone round the green: nothing much higher, nothing much lower.
				var t=d/blend
				var room=roll+EASE*d+(WILD-EASE)*blend*(t*t*t-.5*t*t*t*t)
				if built<NEAR:room+=WILD*(NEAR-built)
				e=minf(e,high+room)
				# Filled up fully where people stand, and less and less toward the water:
				# one cell raised beside one left alone is a saw against the sea.
				if e<high-room:e=lerpf(e,high-room,maxf(1.-smoothstep(.3,.9,d),smoothstep(-.1,.3,e)))
			h.append(e)
	puddles(h,steep,wide,tall)
	# Every step up is at most as steep as its place allows, seen from every side.
	var hops=[[Vector2i(-1,0),.5],[Vector2i(0,-1),.5],[Vector2i(-1,-1),.7072],[Vector2i(1,-1),.7072]]
	for pass0 in 6:
		var turn=1 if pass0%2==0 else -1
		var changed=false
		for y0 in tall:
			var y=y0 if turn>0 else tall-1-y0
			for x0 in wide:
				var x=x0 if turn>0 else wide-1-x0
				var i=y*wide+x
				var m=steep[i]
				var e=h[i]
				if m==INF or e<=.02:continue
				for hop in hops:
					var nx=x+hop[0].x*turn
					var ny=y+hop[0].y*turn
					if nx<0 or nx>=wide or ny<0 or ny>=tall:continue
					var top=maxf(h[ny*wide+nx],.0)+m*float(hop[1])
					if top<e:e=top
				if e<h[i]-.00001:
					h[i]=e
					changed=true
		if !changed and pass0>1:break
	if high==null:
		# The sand goes on under the water, or the last step is a kerb.
		for pass0 in 4:
			var turn=1 if pass0%2==0 else -1
			for y0 in tall:
				var y=y0 if turn>0 else tall-1-y0
				for x0 in wide:
					var x=x0 if turn>0 else wide-1-x0
					var i=y*wide+x
					if steep[i]==INF or old[i]>=.0:continue
					for hop in hops:
						var nx=x+hop[0].x*turn
						var ny=y+hop[0].y*turn
						if nx<0 or nx>=wide or ny<0 or ny>=tall:continue
						var by=h[ny*wide+nx]
						h[i]=maxf(h[i],minf(-.004,minf(by,WET)-((EASE if by>-.07 else SHELF)+steep[i]-EASE)*float(hop[1])))
	var edits=[]
	for y in tall:
		for x in wide:
			var i=y*wide+x
			if absf(h[i]-old[i])>.0005:edits.append([from+Vector2i(x,y),h[i]])
	if edits.is_empty():return
	# What stands on this land goes down, or up, with it.
	var stands=[]
	for o in c.g.board.get_children()+c.g.climate.get_children()+c.stage.get_children():stood(c,o,box,stands)
	for row in edits:
		if !was.has(row[0]):was[row[0]]=w.raw(row[0].x,row[0].y)
		w.lend(row[0].x,row[0].y,row[1])
	w.shown()
	for row in stands:
		var lift=maxf(.0,w.altitude(row[1]))-row[2]
		if absf(lift)<.004:continue
		var o=row[0]
		var old0=o.transform
		o.position+=o.position.normalized()*lift
		moved.append([o,old0,o.transform])
	dress(box)

# Wet cells of the bed with land all round them are filled up to dry sand.
func puddles(h:PackedFloat32Array,steep:PackedFloat32Array,wide:int,tall:int):
	var seen=PackedByteArray()
	seen.resize(h.size())
	for from in h.size():
		if seen[from]!=0 or h[from]>=DRY:continue
		var pool=[from]
		seen[from]=1
		var shut=true
		var deep=false
		var i=0
		while i<pool.size():
			var j:int=pool[i]
			i+=1
			var x=j%wide
			var y=j/wide
			# The sea, a lake, or ground this bed has nothing to say about.
			if h[j]<-.5:deep=true
			if x==0 or y==0 or x==wide-1 or y==tall-1 or steep[j]==INF:
				shut=false
				if x==0 or y==0 or x==wide-1 or y==tall-1:continue
			for n in [j-1,j+1,j-wide,j+wide]:
				if seen[n]==0 and h[n]<DRY:
					seen[n]=1
					pool.append(n)
		if shut and pool.size()<=(POND/3 if deep else POND):
			for j in pool:h[j]=DRY

func stood(c,o,box:Rect2,out:Array):
	if !(o is Node3D) or o==c.stage or o==w or !o.visible or o is Camera3D or o.position.length()<w.R-1. or o.position.length()>w.R+9.:return
	var p=w.coords(o.position)
	if box.has_point(p):out.append([o,p,maxf(.0,w.altitude(p))])

func dress(box:Rect2):
	for o in w.props:
		if !box.has_point(o.p) or o.has("staged") or o.get("cleared",false) or !o.has("mm"):continue
		w.position_prop(o)
		plants.append(o)
	if is_instance_valid(w.groves):
		for o in w.groves.brush:
			if !box.has_point(o.p) or o.has("staged") or !o.has("mm"):continue
			w.groves.seat(o)
			brush.append(o)

func undo():
	if !is_instance_valid(w):return
	for at in was:w.lend(at.x,at.y,was[at])
	if !was.is_empty():w.shown()
	was={}
	for i in range(moved.size()-1,-1,-1):
		var row=moved[i]
		if is_instance_valid(row[0]) and row[0].transform.origin.distance_to(row[2].origin)<.02:row[0].transform=row[1]
	moved=[]
	for o in plants:
		if !o.has("staged"):w.position_prop(o)
	for o in brush:
		if is_instance_valid(w.groves) and !o.has("staged"):w.groves.seat(o)
	plants=[]
	brush=[]
