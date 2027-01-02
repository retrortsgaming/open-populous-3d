extends RefCounted
# A paper lantern needs a free column of air. One rule for every lantern that
# rises, in play and in the story scenes: it starts where nothing stands above
# it, climbs straight up until the tallest crown, roof or mast nearby is below
# it, and only then goes with the wind. Reads the board, writes nothing.
#
# A column of the board is [chart point, radius, foot, top, what]. Foot and top
# are heights over the sphere, so slopes and hills need no special case.
const ROOM=.24       # free air beside the widest part of a lantern
const WIDE=.17       # half the width of a lantern of size 1
const NEAR=7.        # as far as the wind takes one while it still climbs
const CROWN=0
const ROOF=1
const TOWER=2
const TOP=8.5        # nothing it has to clear is taller than this
const HOUSE=2.7
const SEARCH=[.45,.9,1.4,1.9,2.5,3.1,3.8,4.6]

static func need(size:float)->float:return WIDE*size+ROOM

static func away(w,a:Vector2,b:Vector2)->float:
	var d=a-b
	d.x=wrapf(d.x,-w.span*.5,w.span*.5)*cos(clampf(b.y/w.R,-1.4,1.4))
	return d.length()

# Everything that can stand in the way within reach of p. stage: the node that
# holds the set pieces of a story scene, or null. crowns: trees too.
static func columns(g,p:Vector2,reach:float=NEAR,stage=null,crowns:bool=true)->Array:
	var w=g.world
	var out=[]
	var wide=reach/maxf(.4,cos(p.y/w.R))
	if g.sight and crowns:
		var lo=Vector2i(((p-Vector2(wide,reach)-Vector2.ONE*2.)*.25).floor())
		var hi=Vector2i(((p+Vector2(wide,reach)+Vector2.ONE*2.)*.25).floor())
		for x in range(lo.x,hi.x+1):
			for y in range(lo.y,hi.y+1):
				var cell=Vector2i(x,y)
				for i in g.sight.cells.get(cell,[]):
					var o=w.props[i]
					if o.small or o.get("cleared",false) or o.has("staged") or o.kind not in [w.trees,w.oak] or !o.has("view_pose"):continue
					var pose:Transform3D=o.view_pose
					if pose.basis.x.length()<.12:continue
					crown(w,out,pose,o.mm.mesh.get_aabb(),p,reach,.42)
				for row in g.sight.copse.get(cell,[]):
					if row.get("cleared",false) or !is_instance_valid(row.node):continue
					for m in row.node.get_children():
						if m is MeshInstance3D and m.mesh:crown(w,out,row.node.transform*m.transform,m.mesh.get_aabb(),p,reach,.1)
	for post in w.occupied:
		if post[1]<.34 or away(w,post[0],p)>reach+post[1]:continue
		var low=maxf(.0,w.altitude(post[0]))
		# Eaves, and the cloth of a flag, stand out over the wall the ground is taken by.
		out.append([post[0],post[1]+.27,low-.5,low+HOUSE,ROOF])
	for t in g.climate.towers:
		if away(w,t.p,p)>reach+1.:continue
		var low=maxf(.0,w.altitude(t.p))
		out.append([t.p,.95,low-.5,low+float(t.get("height",2.5))+1.1,TOWER])
	# The scout's balloon circles over the village and is as good as a tower:
	# where it is now, and where it will be six seconds from now.
	var air=g.climate.balloon
	if is_instance_valid(air) and air.visible and !g.front:
		for at in g.climate.balloon_way():
			if away(w,at,p)>reach+1.1:continue
			var low=maxf(w.altitude(at)+1.4,3.04)
			out.append([at,1.1,low-.3,low+3.6,TOWER])
	if stage and is_instance_valid(stage):props(w,out,stage,p,reach)
	return out

static func crown(w,out:Array,pose:Transform3D,box:AABB,p:Vector2,reach:float,share:float):
	var mid=box.get_center()
	var at=pose*Vector3(mid.x,box.end.y,mid.z)
	var q=w.coords(at)
	var r=maxf(box.size.x,box.size.z)*.5*pose.basis.x.length()
	if away(w,q,p)>reach+r:return
	out.append([q,r,(pose*Vector3(mid.x,box.position.y+box.size.y*share,mid.z)).length()-w.R,at.length()-w.R,CROWN])

# Poles, masts, roofs and boats of a story scene. People, flat things and the
# scenery that is as wide as the whole picture do not count.
static func props(w,out:Array,stage,p:Vector2,reach:float):
	var line=[stage]
	while !line.is_empty():
		var o=line.pop_back()
		if o is Skeleton3D or o is Node3D and !o.visible:continue
		line.append_array(o.get_children())
		if !(o is MeshInstance3D) or o.mesh==null or !o.is_inside_tree():continue
		var t:Transform3D=o.global_transform
		var box:AABB=o.mesh.get_aabb()
		var mid=t*box.get_center()
		var up=mid.normalized()
		if absf(mid.length()-w.R)>12.:continue
		var lo=INF
		var hi=-INF
		var r=.0
		for i in 8:
			var c=t*box.get_endpoint(i)
			lo=minf(lo,c.length())
			hi=maxf(hi,c.length())
			var d=c-mid
			r=maxf(r,(d-up*d.dot(up)).length())
		if hi-lo<.95 or r>4.:continue
		var q=w.coords(mid)
		if away(w,q,p)>reach+r:continue
		# The corners of a box stand out further than what is in it.
		out.append([q,r*.78,lo-w.R,hi-w.R,ROOF])

# How much free air a point has to the side. at: the height over the sphere a
# lantern starts from; what ends below that is no hindrance.
static func room(w,blocks:Array,p:Vector2,at:float)->float:
	var gap=9.
	for b in blocks:
		if b[3]>at:gap=minf(gap,away(w,b[0],p)-b[1])
	return gap

# The nearest point with a free column over it, p itself where that is good.
# fits: Callable(Vector2)->bool, ground the lantern may stand on.
static func start(w,blocks:Array,p:Vector2,size:float,fits:Callable=Callable(),lift:float=.3)->Vector2:
	var want=need(size)
	var best=room(w,blocks,p,maxf(.0,w.altitude(p))+lift)
	if best>=want:return p
	# Only what the search can meet, measured flat: this runs for hundreds of
	# lanterns in the frame that lets them go.
	var narrow=cos(clampf(p.y/w.R,-1.4,1.4))
	var near=[]
	for b in blocks:
		var d:Vector2=b[0]-p
		d.x=wrapf(d.x,-w.span*.5,w.span*.5)*narrow
		if d.length()<SEARCH[-1]+b[1]+want:near.append([d,b[1],b[3]])
	var out=p
	var turn=p.x*7.3+p.y*12.9
	for ring in SEARCH:
		for k in 14:
			var d:Vector2=Vector2.from_angle(k*TAU/14.+ring+turn)*ring
			var q=p+Vector2(d.x/narrow,d.y)
			if fits.is_valid() and !fits.call(q):continue
			var at=maxf(.0,w.altitude(q))+lift
			var gap=9.
			for b in near:
				if b[2]>at:
					gap=minf(gap,d.distance_to(b[0])-b[1])
					if gap<=best:break
			if gap>=want+.03:return q
			if gap>best+.02:
				best=gap
				out=q
	return out

# How far a lantern climbs from height `at` before the wind may have it.
static func hold(w,blocks:Array,p:Vector2,at:float,reach:float=NEAR)->float:
	var top=at
	for b in blocks:
		if away(w,b[0],p)<b[1]+reach:top=maxf(top,b[3])
	return .0 if top<=at else clampf(top-at+.35,.0,TOP)

# Seconds a climb of that height takes: speed*(t-lag*(1-exp(-t/lag))).
static func later(rise:float,speed:float,lag:float)->float:
	return .0 if rise<=.0 else rise/maxf(.02,speed)+lag

# The flight of cinema_rise.gdshaderinc, for whoever has to know where one is.
# pose carries the hold in the length of its upright axis.
static func risen(pose:Transform3D,row:Color,lift:float,wind:Vector2,age:float)->Vector3:
	var s=row.g
	var s2=fposmod(s*17.31+.37,1.)
	var up=maxf(.0,age-row.r)
	var speed=(.46+.34*s2)*lift
	var climb=speed*(up-1.7*(1.-exp(-up/1.7)))
	var free=maxf(.0,up-later(pose.basis.y.length()-1.,speed,1.7))
	var slide=wind*(.62+.76*fposmod(s*43.77+.11,1.))*(free-2.4*(1.-exp(-free/2.4)))
	return pose.origin+pose.basis.y.normalized()*(climb+.27*row.b)+pose.basis.x.normalized()*slide.x+pose.basis.z.normalized()*slide.y

# A lantern of a story scene that leaves a hand, a hook or the ground. Looks
# once, at the moment it is let go. Under a crown it first slips out sideways.
static func leave(c,row:Dictionary):
	var w=c.w
	var p=w.coords(row.at)
	var h=row.at.length()-w.R
	var blocks=columns(c.g,p,NEAR,c.stage)
	var q=start(w,blocks,p,row.size,Callable(),h+.35-maxf(.0,w.altitude(p)))
	row.hold=hold(w,blocks,q,h)
	row.bend=w.up(q)*(w.R+h)-row.at if q!=p else Vector3.ZERO
	# Nobody has seen it yet: then it simply starts in the open.
	if !row.has("now") and row.bend!=Vector3.ZERO:
		row.at+=row.bend
		row.bend=Vector3.ZERO

# --- in the picture -----------------------------------------------------------
# A lantern can have free air and still cross a lit tower in the picture, which
# looks as if it flew through it. So whoever may choose a place also asks how the
# climb looks in the usual view: north up, the distance a mission starts with,
# and the same turned a little either way.
const VIEW=25.
const TURNS=[0.,-.2,.2]
const HIGH=.424      # half the height of the picture, one metre before the eye
const BROAD=.76

# Ground taken by a stone, a post or a trunk: in the way of a lantern beside it,
# but no roof that shows behind one.
static func low(k:Array)->bool:return k[4]==ROOF and k[1]<.9

# The usual views of a place, each with the outline of every column in it.
static func views(g,blocks:Array,focus:Vector2)->Array:
	var w=g.world
	var out=[]
	# The tilt main.gd gives the camera at this distance (camera_step).
	var tilt=lerpf(1.105,.035,smoothstep(15.,73.,VIEW))+.165*smoothstep(23.,36.,VIEW)
	var pivot=w.up(focus)*(w.R+maxf(.85,w.altitude(focus)+.246))
	for turn in TURNS:
		var b:Basis=w.frame(focus).rotated(w.up(focus),turn)
		# A hill before the eye lifts the camera (sight.gd).
		var lean=tilt-(clampf(g.sight.incline(pivot,b,tilt,VIEW),.0,tilt-.39) if g.sight else .0)
		var eye:Vector3=pivot+(b.y*cos(lean)+b.z*sin(lean))*VIEW
		var ahead:Vector3=(pivot-eye).normalized()
		var see={"eye":eye,"x":b.x,"y":b.x.cross(ahead),"z":ahead,"turn":turn,"rows":[]}
		for k in blocks:
			if low(k):continue
			var up:Vector3=w.up(k[0])
			var lo=project(see,up*(w.R+k[2]))
			var hi=project(see,up*(w.R+k[3]))
			if minf(lo.z,hi.z)<1.:continue
			var r=k[1]/minf(lo.z,hi.z)
			# Half its width, how far it reaches up and down, what it is, and its
			# middle line: away from the middle of the picture things lean.
			var box=[r,maxf(-HIGH,minf(lo.y,hi.y)-r*.5),minf(HIGH,maxf(lo.y,hi.y)),k[4],lo.x,lo.y,(hi.x-lo.x)/maxf(.001,hi.y-lo.y)]
			if absf(hi.x)<BROAD+r and box[1]<box[2]:see.rows.append(box)
		out.append(see)
	return out

static func project(see:Dictionary,at:Vector3)->Vector3:
	var d=at-see.eye
	var z=maxf(.1,d.dot(see.z))
	return Vector3(d.dot(see.x)/z,d.dot(see.y)/z,z)

# How badly a climb through these points of the world is crossed in the picture:
# 0 not at all, 1 a crown or roof in a turned view, 2 one in the straight view,
# 4 a tower in any of them.
static func crossed(seen:Array,path:Array,size:float)->int:
	var worst=0
	for see in seen:
		var line=path.map(func(at):return project(see,at))
		for i in line.size()-1:
			var a:Vector3=line[i]
			var b:Vector3=line[i+1]
			var side=WIDE*size/minf(a.z,b.z)+.004
			for box in see.rows:
				var bad=4 if box[3]==TOWER else 2 if see.turn==0. else 1
				if worst&bad or !cuts(a,b,box,side):continue
				if bad==4:return 4
				worst|=bad
	return worst

# Does the line a-b enter the box, widened by side?
static func cuts(a:Vector3,b:Vector3,box:Array,side:float)->bool:
	var lo=.0
	var hi=1.
	# Measured from its middle line.
	var x=a.x-box[4]-(a.y-box[5])*box[6]
	var x2=b.x-box[4]-(b.y-box[5])*box[6]
	for k in 2:
		var d=b.y-a.y if k else x2-x
		var near=(box[1]-a.y if k else -box[0]-x)-side
		var far=(box[2]-a.y if k else box[0]-x)+side
		if absf(d)<.00001:
			if near>.0 or far<.0:return false
			continue
		lo=maxf(lo,minf(near/d,far/d))
		hi=minf(hi,maxf(near/d,far/d))
		if lo>hi:return false
	return true
