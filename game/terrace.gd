extends RefCounted
# A stage has to be level, and the player owns the land: the coast of a mission
# can be a bank, a cliff or a crater by the time its ending plays. So a scene may
# lay a level floor for itself while the picture is still black. The land is the
# player's own again when the scene leaves. Only the shape changes: no path, no
# plant and no rule hears of it, and nothing within reach of a building moves.
const S=preload("res://stagecraft.gd")

# A normal beach: sand that falls a hand's breadth to the water, the length of
# two boats, a low bank behind it. It is laid where the coast already comes
# closest to that. p = in the middle of the sand, edge = the wet line.
#   half = how far it is level to both sides   deep = from the bank to the water
#   The bank behind it climbs no steeper than somebody would carry a boat up.
static func strand(c,near:Vector2,half:float=3.3,deep:float=3.2,reach:float=26.)->Dictionary:
	var w=c.w
	var best=INF
	var out={}
	for ring in int(reach/1.):
		for k in 24:
			var p=near+Vector2.from_angle(k*TAU/24.+ring*.41)*(2.+ring)
			if absf(p.y)>w.latitude_cap-6.:continue
			var h=w.altitude(p)
			if h<.02 or h>.75:continue
			var keep=.0
			for q in w.occupied:keep+=1.-smoothstep(1.,3.6,q[0].distance_to(p)-q[1]-half)
			if keep>1.2:continue
			for j in 16:
				var sea=Vector2.from_angle(j*TAU/16.)
				if w.altitude(p+sea*2.6)>-.25:continue
				var side=Vector2(-sea.y,sea.x)
				var cost=ring*.05+keep*2.
				# Sea as far as the lens looks, also a little to both sides.
				for turn in [-.6,-.3,.0,.3,.6]:
					for d in [4.,6.,9.,13.]:
						if w.altitude(p+sea.rotated(turn)*d)>-.05:cost+=.35
				for x in [-1.,-.5,.0,.5,1.]:
					for y in [-2.4,-1.4,-.5,.3,1.2]:
						cost+=absf(w.altitude(p+side*x*half+sea*y)-fall(y))*.35
					# Land behind, or there is nothing for the bank to be.
					if w.altitude(p+side*x*half-sea*(deep+1.5))<.35:cost+=.6
				if cost<best:
					best=cost
					out={"edge":p,"sea":sea,"side":side,"cost":cost}
	if out.is_empty():return S.stage_shore(c,near)
	var edge:Vector2=out.edge
	var sea:Vector2=out.sea
	var side:Vector2=out.side
	shape(c,edge-sea*deep*.5,maxf(half,deep)+4.6,func(q:Vector2,h:float):
		var x=absf((q-edge).dot(side))
		var y=(q-edge).dot(sea)
		# How much of the beach is here: all of it on the sand, none past its ends.
		var k=1.-smoothstep(half,half+2.4,x)
		k*=smoothstep(-deep-4.5,-deep-1.5,y)*(1.-smoothstep(.9,3.4,y))
		return lerpf(h,fall(y) if y>-deep else minf(maxf(h,fall(y)),fall(-deep)+.16*(-deep-y)),k))
	out.p=edge-sea*1.3
	out.yaw=c.behind(sea)
	out.crest=edge-sea*2.6
	out.berth=edge+sea*1.6
	if OS.get_cmdline_user_args().has("--test-run"):print("STAGE strand ",edge," sea ",sea," from ",near," cost ",snappedf(out.cost,.01)," along ",[-2.4,-1.2,.0,1.2,2.4].map(func(x):return snappedf(w.altitude(out.p+side*x),.001))," down ",[2.6,2.,1.3,.6,.0,-.6,-1.4,-2.4].map(func(d):return snappedf(w.altitude(edge-sea*d),.01)))
	return out

# Height of the sand y seaward of the wet line.
static func fall(y:float)->float:
	return .055-.06*y if y<.0 else .055-.14*y-.05*y*y

# Level ground for a circle of people: nothing rises or falls inside r, and no
# drop begins close behind anybody's back. Levelled only if there is none.
static func lawn(c,near:Vector2,r:float=2.2,reach:float=9.,keep:Array=[],soft:float=2.2,floor_h:float=NAN)->Vector2:
	var w=c.w
	var best=INF
	var worst=.0
	var out=near
	for ring in int(reach/.6):
		for k in (1 if ring==0 else 20):
			var p=near+Vector2.from_angle(k*TAU/20.+ring*.4)*ring*.6
			var h=w.altitude(p)
			if h<.3 or !w.passable(p):continue
			var far=.0
			var drop=.0
			for j in 24:
				var dir=Vector2.from_angle(j*TAU/24.)
				for d in [.45,1.]:far=maxf(far,absf(w.altitude(p+dir*r*d)-h))
				drop=maxf(drop,h-w.altitude(p+dir*(r+1.1)))
			var cost=ring*.012+far*3.+maxf(.0,drop-.12)*1.2
			if !is_nan(floor_h):cost+=maxf(.0,absf(h-floor_h)-.08)*3.
			for q in w.occupied:cost+=4.*(1.-smoothstep(.0,.9,q[0].distance_to(p)-q[1]-r))
			for q in keep:cost+=4.*(1.-smoothstep(.0,.8,q[0].distance_to(p)-q[1]-r))
			if cost<best:
				best=cost
				worst=far
				out=p
	if worst>.06:
		var h0=w.altitude(out)
		var sum=.0
		for j in 16:sum+=w.altitude(out+Vector2.from_angle(j*TAU/16.)*r*.6)
		h0=maxf(.5,lerpf(h0,sum/16.,.6))
		shape(c,out,r+soft+.4,func(q:Vector2,h:float):return lerpf(h0,h,smoothstep(r,r+soft,q.distance_to(out))))
	if OS.get_cmdline_user_args().has("--test-run"):print("STAGE lawn ",out," from ",near," varied ",snappedf(worst,.001)," now ",snappedf(varies(c,out,r),.001))
	return out

# Where a small fire can stand beside people: as near as it was meant, but level,
# and on the floor of the people it belongs to, if that is given.
static func hearth(c,near:Vector2,keep:Array=[],reach:float=1.8,floor_h:float=NAN)->Vector2:
	return lawn(c,near,.6,reach,keep,1.2,floor_h)

static func varies(c,p:Vector2,r:float)->float:
	var lo=c.w.altitude(p)
	var hi=lo
	for j in 32:
		var h=c.w.altitude(p+Vector2.from_angle(j*TAU/16.)*r*(1. if j<16 else .5))
		lo=minf(lo,h)
		hi=maxf(hi,h)
	return hi-lo

# to(place, height now) -> height for the length of the scene.
static func shape(c,p:Vector2,r:float,to:Callable):
	var w=c.w
	var near=w.occupied.filter(func(q):return q[0].distance_to(p)<r+q[1]+2.)
	var was={}
	var o=Vector2i((p*2.).round())
	var n=ceili(r*2.)+1
	for y in range(-n,n+1):
		for x in range(-n,n+1):
			var at=o+Vector2i(x,y)
			if at.y<-124 or at.y>124:continue
			var q=Vector2(at)*.5
			var h:float=w.raw(at.x,at.y)
			var goal:float=to.call(q,h)
			# Houses keep the ground they were built on.
			for b in near:goal=lerpf(h,goal,smoothstep(b[1]+.6,b[1]+1.8,q.distance_to(b[0])))
			if absf(goal-h)<.002:continue
			was[at]=[h,goal]
			lay(w,at,goal)
	if was.is_empty():return
	settle(w)
	S.node(c,Transform3D.IDENTITY).tree_exiting.connect(func():
		if !is_instance_valid(w):return
		for at in was:
			# Land that something else moved meanwhile is not ours to put back.
			if absf(w.raw(at.x,at.y)-was[at][1])<.0005:lay(w,at,was[at][0])
		settle(w))

static func lay(w,at:Vector2i,h:float):
	var col:int=posmod(at.x+256,w.W)
	var row:int=clampi(at.y+128,0,w.H-1)
	w.heights.set_pixel(col,row,Color(h,0,0))
	if !w._samples.is_empty():w._samples[row*w.W+col]=h
	if w.army:w.army.raise(row*w.W+col,h)

static func settle(w):
	w.shown()
