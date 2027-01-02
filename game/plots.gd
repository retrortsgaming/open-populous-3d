extends RefCounted
# Level plots. Houses, towers and fences of the design stand where the map was
# drawn, and the hills there are drawn by noise: some of them would lean over a
# cliff. So the ground under every plot is evened out once, right after the
# rock shelves are cut and before anything is planted: flat under the walls,
# a natural shoulder round it, neighbours on almost the same height. Ground that
# is good already stays as it is to the last millimetre, water stays water, and
# the same call on a finished map changes nothing.
const SOFT=1.35      # metres from the foot of the walls back to the wild ground
const STEP=.055      # how much neighbours may differ, metres a metre
const DRY=.13
# What still counts as level: metres down, metres up, degrees.
const DROP=.16
const RISE=.2
const GRADE=17.
# The steepest edge that may lie under something built during play, and how far
# the walls of each reach.
const EDGE=23.5
const UNDER={"lodge":.9,"dyehouse":.9,"hall":1.1,"longhouse":1.1,"tower":.8,"lookout":.8,"boatyard":.8,"shrine":.85,"statue":.85,"beacon":.45,"fence":.35}

# Where the first lodges and fences of a tribe stand, seen from its hearth: the
# same as for blue in main.gd make_settlement() and climate.gd setup().
const LODGES=[Vector2(-2.95,-.85),Vector2(1.05,3.2)]
const FENCES=[[Vector2(-2.884,-2.2),0.,3],[Vector2(-4.3,-.784),PI*.5,3],[Vector2(-1.85,1.38),-.02,3],[Vector2(1.066,4.52),0.,3],[Vector2(-.35,3.576),PI*.5,2],[Vector2(3.426,4.52),0.,2],[Vector2(2.482,3.576),PI*.5,2],[Vector2(-4.3,1.576),PI*.5,2]]

# Test runs with the word plots_watch hear of everything that is put on a slope
# later on, by a story step or by the rival.
static var watching=OS.get_cmdline_user_args().has("plots_watch")
static func report(w,p:Vector2,r:float):
	var m=ground(w,p,r*.9)
	if m[0]>.24 or m[1]>.3 or m[2]>24.:print("PLOT LATE at ",p.snappedf(.01)," r ",r," down %.2f up %.2f grade %.0f"%m," ",get_stack().slice(2,5).map(func(s):return s.source.get_file()+":"+str(s.line)))

# From here to good() and in the last part of this file every value has its type
# written out. Several threads run this at once, and the engine only settles an
# untyped sum the first time it meets it: two threads there together can crash.
static func wide(w,p:Vector2)->Vector2:
	var R:float=w.R
	return Vector2(1./maxf(.3,cos(p.y/R)),1.)

# [falls away, climbs, steepest grade in degrees] under a round footprint.
static func ground(w,p:Vector2,r:float)->Array:
	var m:Vector2=wide(w,p)
	var h:float=maxf(.0,w.altitude(p))
	var down:float=.0
	var up:float=.0
	var steep:float=.0
	for part:float in [.45,.75,1.]:
		for i in 24:
			var z:float=maxf(.0,w.altitude(p+Vector2.from_angle(i*TAU/24.)*m*r*part))
			down=maxf(down,h-z)
			up=maxf(up,z-h)
	var n:int=ceili(r/.25)
	for y in range(-n,n+1):
		for x in range(-n,n+1):
			var o:Vector2=Vector2(x,y)*.25
			if o.length()>r:continue
			var a:float=maxf(.0,w.altitude(p+(o-Vector2(.2,.0))*m))-maxf(.0,w.altitude(p+(o+Vector2(.2,.0))*m))
			var b:float=maxf(.0,w.altitude(p+(o-Vector2(.0,.2))*m))-maxf(.0,w.altitude(p+(o+Vector2(.0,.2))*m))
			steep=maxf(steep,rad_to_deg(atan(Vector2(a,b).length()/.4)))
	return [down,up,steep]

static func good(w,p:Vector2,r:float)->bool:
	var m=ground(w,p,r)
	return m[0]<=DROP and m[1]<=RISE and m[2]<=GRADE

# The villages round the oracle, as basin.gd builds them.
# {p, r, kind, team, turn, size}, always in the same order.
static func basin(w)->Array:
	var out=[]
	var facing=[2.36,-.785,-2.36,.785]
	for i in 4:
		var theta=facing[i]
		var vec=Vector2.from_angle(theta)
		for j in range(-4,5):
			if j in [-4,3]:continue
			var a=theta+j*.155
			var p=w.BASIN+Vector2.from_angle(a)*(15.35+.75*sin(j*8+i*3))
			var tower=j in [-3,2]
			out.append({"p":p,"r":.8 if tower else (1.02 if j==0 else .82),"key":[i,j],"gate":.77})
		for sign0 in [-1,1]:
			var a=theta+sign0*.43
			out.append({"p":w.BASIN+Vector2.from_angle(a)*11.76,"r":.86,"key":[i,10+sign0],"gate":.7})
			out.append({"p":w.BASIN+Vector2.from_angle(a)*8.55+vec*1.47,"r":.92,"key":[i,20+sign0],"gate":-9.})
	return out

# The two home villages, the stones of the old ferry and the hall on the islet.
static func homes(w,long:bool)->Array:
	var out=[[w.BASE,1.35],[w.RED,1.25]]
	if !w.match_map.is_empty():return tribes(w)
	for gate in w.GATES:out.append([gate,1.1])
	for q in [Vector2(-2.95,-.85),Vector2(1.05,3.2)]:out.append([w.BASE+q,.98])
	for q in [Vector2(3,1),Vector2(-2.7,-1.7)]:out.append([w.RED+q,.8])
	for red in [false,true]:
		var base=w.RED if red else w.BASE
		# The same rows as in climate.gd setup().
		var rows=[[Vector2(-2.884,-2.2),0.,3],[Vector2(-4.3,-.784),PI*.5,3],[Vector2(-1.85,1.38),-.02,3]]
		if !red:rows+=[[Vector2(1.066,4.52),0.,3],[Vector2(-.35,3.576),PI*.5,2],[Vector2(3.426,4.52),0.,2],[Vector2(2.482,3.576),PI*.5,2],[Vector2(-4.3,1.576),PI*.5,2]]
		for row in rows:
			for i in row[2]:out.append([base+row[0]+Vector2.from_angle(row[1])*(i-(row[2]-1)*.5)*.944,.46])
	for i in 2:
		if !w.profile.is_empty() and i not in w.profile.channels:continue
		var dir=(w.GATES[i]-w.BASE).normalized()
		out.append([w.BRIDGES[i]+dir*6.3+dir.orthogonal()*3.05,.5])
		out.append([w.BRIDGES[i]+dir*7.42-dir.orthogonal()*3.,.78])
	out.append([w.ISLET,1.2])
	out.append([w.ISLET+Vector2(3.,-2.8),1.2])
	return out.map(func(row):return {"p":row[0],"r":row[1],"gate":.4})

# A shared match: every tribe has the blue village of the free map, turned like
# its land (net/shared_maps.gd village).
static func tribes(w)->Array:
	var out=[]
	for gate in w.GATES:out.append([gate,1.1])
	for i in w.homes.size():
		var town=w.SharedMaps.village(w.match_map,i)
		out.append([town.hearth,1.35])
		for q in town.lodges:out.append([q,.98])
		for row in town.fences:
			for q in row[3]:out.append([q,.46])
	out.append([w.ISLET,1.2])
	out.append([w.ISLET+Vector2(3.,-2.8),1.2])
	return out.map(func(row):return {"p":row[0],"r":row[1],"gate":.4})

# Even them all out. put=w.put, or w.lend where no walking grid may hear of it.
# Returns the plots that were built on, each with its place. slide: a plot at the
# water's edge may move that far to dry ground.
static func seat(w,rows:Array,slide:float=.0,force=false)->Array:
	var live=rows.filter(func(o):return w.altitude(o.p)>=o.gate)
	if slide>.0:
		for o in live:o.p=_dry(w,o,live,slide)
	var work=live.filter(func(o):return force or !good(w,o.p,o.r))
	if work.is_empty():return live
	# A repaired plot carries its neighbours along, or it would stand on a step.
	var near=work.duplicate()
	for o in live:
		if o not in near and work.any(func(x):return _gap(w,o,x)<.7):near.append(o)
	for o in near:
		var sum=.0
		var n=0
		for ring in [.0,.4,.8,1.15]:
			for i in 16:
				var z=w.altitude(o.p+Vector2.from_angle(i*TAU/16.)*wide(w,o.p)*o.r*ring)
				if z<DRY:continue
				sum+=z
				n+=1
		o.h=maxf(.62,sum/maxi(1,n))
	for turn in 60:
		for i in near.size():
			for k in range(i+1,near.size()):
				var a=near[i]
				var b=near[k]
				var gap=_gap(w,a,b)
				if gap>SOFT*1.4:continue
				var most=STEP*(a.r+b.r+gap) if gap>.0 else .02
				var over=absf(a.h-b.h)-most
				if over<=.0:continue
				var push=signf(a.h-b.h)*over*.5
				a.h-=push
				b.h+=push
	var goal={}
	for o in near:
		var m=wide(w,o.p)
		var reach=o.r+.25+SOFT
		var from=Vector2i(((o.p-m*reach)*2.).floor())
		var to=Vector2i(((o.p+m*reach)*2.).ceil())
		for y in range(from.y,to.y+1):
			for x in range(from.x,to.x+1):
				var d=((Vector2(x,y)*.5-o.p)/m).length()
				var k=1.-smoothstep(o.r+.25,reach,d)
				if k<=.0:continue
				var at=Vector2i(x,y)
				var row=goal.get(at,[.0,.0,.0])
				row[0]=maxf(row[0],k)
				row[1]+=k*k*k*o.h
				row[2]+=k*k*k
				goal[at]=row
	for at in goal:
		var h:float=w.raw(at.x,at.y)
		if h<DRY:continue
		var row=goal[at]
		w.put(at.x,at.y,maxf(DRY+.05,lerpf(h,row[1]/row[2],row[0])))
	return live

static func _gap(w,a,b)->float:
	return ((a.p-b.p)/wide(w,a.p)).length()-a.r-b.r

static func _dry(w,o,all:Array,reach:float)->Vector2:
	var m=wide(w,o.p)
	var best=o.p
	var least=INF
	for ring in ceili(reach/.2)+1:
		for i in (1 if ring==0 else 6*ring):
			var p=o.p+Vector2.from_angle(i*TAU/maxi(1,6*ring)+ring*.3)*m*ring*.2
			var cost=ring*.05
			for k in 20:
				var z=w.altitude(p+Vector2.from_angle(k*TAU/20.)*m*(o.r+.45))
				if z<DRY+.3:cost+=1.
			for x in all:
				if x!=o and ((x.p-p)/m).length()<x.r+o.r-.15:cost+=5.
			if cost<least:
				least=cost
				best=p
		if least<ring*.05+.3:break
	return best

# --- during play -------------------------------------------------------------
# Radius, metres down, metres up. The one table for the click, for the green
# ground (build_glow.gd) and for the rival.
const ROOTS=.88
const SHAPES={"lodge":[1.15,.18,.23],"dyehouse":[1.15,.18,.23],"boatyard":[.95,.24,.3],"hall":[1.34,.18,.23],"longhouse":[1.34,.18,.23],
	"statue":[1.05,.165,.22],"shrine":[1.05,.165,.22],"beacon":[.54,.11,.14],"fence":[.4,.103,.15],"lookout":[ROOTS,.102,.125],"tower":[ROOTS,.102,.125]}

static func holds(w,p:Vector2,kind:String,factor:float=1.)->bool:
	if SHAPES.has(kind):
		var s:Array=SHAPES[kind]
		var radius:float=s[0]
		var drop:float=s[1]
		var rise:float=s[2]
		# Only a lookout comes in two sizes.
		var k:float=factor if kind=="lookout" or kind=="tower" else 1.
		if !firm(w,p,radius*k,drop*k,rise*k):return false
	if !UNDER.has(kind):return true
	# Little height in all, but no steep step under the walls either.
	var reach:float=UNDER[kind]
	var steep:float=ground(w,p,reach)[2]
	return steep<=EDGE

static func firm(w,p:Vector2,radius:float,drop:float,rise:float)->bool:
	var h:float=w.altitude(p)
	var cap:float=w.latitude_cap
	if h<.41 or absf(p.y)>cap:return false
	var low:float=maxf(.28,h-drop)
	var high:float=h+rise
	var R:float=w.R
	# A metre of east/west travel covers more chart cells near the poles.
	var step:Vector2=Vector2(1./maxf(.14,cos(p.y/R)),1.)
	var edge:Vector2=radius*step
	for i in 24:
		var z:float=w.altitude(p+Vector2.from_angle(i*TAU/24.)*edge)
		if z<low or z>high:return false
	# Catch holes and ridges under the interior as well as a bad rim.
	var first:Vector2i=Vector2i(((p-edge)*2.).ceil())
	var last:Vector2i=Vector2i(((p+edge)*2.).floor())
	for y in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			if ((Vector2(x,y)*.5-p)/step).length_squared()>radius*radius:continue
			var z:float=w.raw(x,y)
			if z<low or z>high:return false
	return true

# How much a building that is there holds the ground near it: 0 all, 1 nothing.
static func weight(q:Vector2,pair:Array,start:float,end:float,R:float)->float:
	var middle:Vector2=pair[0]
	var offset:Vector2=q-middle
	if pair.size()==3 and typeof(pair[2])==TYPE_FLOAT:
		offset.x*=cos(middle.y/R)
		var roots:float=pair[2]
		var outer:float=clampf(roots,.0,ROOTS)+.72
		return smoothstep(outer,outer+.57,offset.length())
	var radius:float=pair[1]
	return smoothstep(radius+start,radius+end,offset.length())

# The heights of one moment, to think about without touching the world. Safe on
# a worker thread. over: heights as they would be.
class Land extends RefCounted:
	var R:float
	var latitude_cap:float
	var occupied:Array
	var samples:PackedFloat32Array
	var over:Dictionary={}
	func _init(w):
		R=w.R
		latitude_cap=w.latitude_cap
		occupied=w.occupied
		samples=w._samples
	func raw(x:int,y:int)->float:
		var k:int=(clampi(y+128,0,255)<<9)+((x+256)&511)
		return over[k] if over.has(k) else samples[k]
	func altitude(p:Vector2)->float:
		var a:Vector2=p*2
		var x:int=floori(a.x)
		var y:int=floori(a.y)
		var fx:float=a.x-x
		if !over.is_empty():return lerpf(lerpf(raw(x,y),raw(x+1,y),fx),lerpf(raw(x,y+1),raw(x+1,y+1),fx),a.y-y)
		var left:int=(x+256)&511
		var right:int=(x+257)&511
		var top:int=clampi(y+128,0,255)<<9
		var bottom:int=clampi(y+129,0,255)<<9
		return lerpf(lerpf(samples[top+left],samples[top+right],fx),lerpf(samples[bottom+left],samples[bottom+right],fx),a.y-y)

# What the builders level by themselves: up to this much earth away or added
# under the walls, about to the knee. The middle keeps its height, houses
# nearby keep their ground, and the finished plot has to pass holds().
# Returns [x, y, height] of every point that changes, nothing where it cannot be
# done. A yard keeps its beach as it is.
const LEVEL=.3
static func level(l:Land,p:Vector2,kind:String,factor:float=1.)->Array:
	if kind=="boatyard" or !SHAPES.has(kind):return []
	var h0:float=l.altitude(p)
	if h0<.41 or absf(p.y)>l.latitude_cap:return []
	var m:Vector2=wide(l,p)
	var s:Array=SHAPES[kind]
	var flat:float=s[0]
	if kind=="lookout" or kind=="tower":flat*=factor
	flat+=.1
	var a:Vector2i=Vector2i(((p-m*flat)*2.).ceil())
	var b:Vector2i=Vector2i(((p+m*flat)*2.).floor())
	for y in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			if ((Vector2(x,y)*.5-p)/m).length_squared()<=flat*flat and absf(l.raw(x,y)-h0)>LEVEL:return []
	var reach:float=flat+.15+SOFT
	var near:Array[Array]=[]
	for pair:Array in l.occupied:
		var middle:Vector2=pair[0]
		var radius:float=pair[1]
		if p.distance_to(middle)<radius+m.x*reach+1.5:near.append(pair)
	a=Vector2i(((p-m*reach)*2.).floor())
	b=Vector2i(((p+m*reach)*2.).ceil())
	var points:Array=[]
	l.over={}
	for y in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			var q:Vector2=Vector2(x,y)*.5
			var d:float=((q-p)/m).length()
			var k:float=1.-smoothstep(flat+.15,reach,d)
			var h:float=l.raw(x,y)
			if k<=.0 or h<DRY:continue
			for pair:Array in near:k*=weight(q,pair,.14,.71,l.R)
			if k<=.001:continue
			var to:float=lerpf(h,h0,k)
			points.append([x,y,to])
			l.over[(clampi(y+128,0,255)<<9)+((x+256)&511)]=to
	var fine:bool=absf(l.altitude(p)-h0)<.01 and holds(l,p,kind,factor)
	l.over={}
	if !fine:points.clear()
	return points
