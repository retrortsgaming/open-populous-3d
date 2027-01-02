extends RefCounted
# Small helpers for the scenes of missions 8 and 9: places in metres, a lens from
# one place to another, a dark fleet, a light that rises behind the sea.
const S=preload("res://stagecraft.gd")
const K=preload("res://stagecraft_b.gd")
const B=preload("res://broll.gd")

# From p so many metres along dir and so many to the side.
static func off(c,p:Vector2,dir:Vector2,d:float,side:Vector2=Vector2.ZERO,x:float=.0)->Vector2:
	var q=B.go(c,p,dir,d) if absf(d)>.001 else p
	return B.go(c,q,side,x) if absf(x)>.001 else q

# A lens h0 over the ground (or sea) at from, looking at a point h1 over to.
static func see(c,from:Vector2,h0:float,to:Vector2,h1:float,extra:Dictionary={})->Dictionary:
	var row=B.lens(c,B.eye_at(c,from,h0),B.eye_at(c,to,h1),extra)
	if !row.has("fov"):row.fov=34.
	return row

# What pass_by and flock of broll.gd want to know.
static func way(dir:Vector2,secs:float,seed0:int=0,flip:bool=false)->Dictionary:
	return {"dir":dir.normalized(),"secs":secs,"seed":seed0,"sign":-1. if flip else 1.}

static func gulls(c,p:Vector2,dir:Vector2,d:float,secs:float,n:int=2,high:float=2.,flip:bool=false):
	return B.pass_by(c,B.hands(c),p,way(dir,secs,0,flip),d,n,high)

# Out along dir until a keel floats.
static func float_at(c,q:Vector2,dir:Vector2,deep:float=-.3)->Vector2:
	for i in 24:
		if c.w.altitude(q)<deep:break
		q=B.go(c,q,dir,.25)
	return q

# Boats without a sail or a light (a struck sail leaves its spars straight only when
# it hung open before), bows to the land, two rows of them.
static func dark_fleet(c,berth:Vector2,sea:Vector2,side:Vector2,n:int=12)->Array:
	var out=[]
	for i in n:
		var row=i/6
		var q=float_at(c,off(c,berth,sea,.9+4.7*row,side,(i%6-2.5)*1.75+.6*row),sea)
		# No hull inside another one where the bay bends.
		var to=(-sea).rotated(.07*sin(i*2.3))
		for turn in 30:
			if !out.any(func(o):return c.g.porter.abreast(q,-to.angle(),o.p,o.heading)<1.25):break
			q=off(c,q,sea,.25,side,-.05)
		var b=c.boat(q,to,{"sail":1.,"lantern":false})
		K.strike(c,b)
		out.append(b)
	return out

# A lantern far away: it comes up from behind the sea, slower and slower, and
# stays in the sky for as long as the picture is held.
static func far_light(c,p:Vector2,from:float,to:float,secs:float,size:float=1.2)->Dictionary:
	var row=c.lamp(p,.0,size)
	row.power=1.
	var t0=c.t
	S.drive(c,c.stage,func():
		var k=c.t-t0
		row.at=c.w.up(p)*(c.w.R+maxf(.0,c.w.altitude(p))+lerpf(from,to,1.-exp(-k/secs))+.05*sin(k*.6)))
	row.at=c.w.up(p)*(c.w.R+from)
	return row

# Runs beside the scene after a while, unless the scene is over by then.
static func later(c,secs:float,what:Callable):
	await c.wait(secs)
	if !c.dead:what.call()

# A beach nobody has built on: the shore of seven winters ago. Level sand, open
# water, no roof within `free` metres if the island has such a place.
static func lonely_shore(c,near:Vector2,free:float=9.)->Dictionary:
	var spots=[]
	for q in B.around(c,near,44.,5.):
		var room=INF
		for o in c.w.occupied:
			if o[1]>.5:room=minf(room,o[0].distance_to(q)-o[1])
		var wet=.0
		for k in 8:
			if c.w.altitude(q+Vector2.from_angle(k*TAU/8.)*4.)<-.05:wet+=1.
		if wet<2. or wet>6.:continue
		spots.append([minf(room,free)-.05*q.distance_to(near)-absf(c.w.altitude(q)-.3),q])
	spots.sort_custom(func(a,b):return a[0]>b[0])
	var best=-INF
	var bay={}
	for i in mini(4,spots.size()):
		var one=S.stage_shore(c,spots[i][1],7.,7.,false)
		var room=INF
		for o in c.w.occupied:
			if o[1]>.5:room=minf(room,o[0].distance_to(one.p-one.sea*3.)-o[1])
		var score=minf(room,free)+float(one.get("open",.5))*6.-2.*B.steepness(c,one.p,1.6)
		if score>best:
			best=score
			bay=one
	if bay.is_empty():return S.stage_shore(c,near)
	S.Ground.beach(c,[[bay.p-bay.side*3.2,bay.p+bay.side*3.2,3.6],[bay.p,bay.p-bay.sea*6.,3.4]])
	return bay

# How free the view is from a lens h0 over a to a point h1 over b: the smallest
# height of the line over the land between them (the planet bends away below it).
static func room_between(c,a:Vector2,h0:float,b:Vector2,h1:float)->float:
	var from:Vector3=B.eye_at(c,a,h0)
	var to:Vector3=B.eye_at(c,b,h1)
	var least=INF
	for i in range(1,13):
		var q:Vector3=from.lerp(to,i/13.)
		var m:Vector2=a.lerp(b,i/13.)
		least=minf(least,q.length()-c.w.R-maxf(.0,c.w.altitude(m)))
	return least

# A quiet point of land with open sea before it and a place for a lens `back`
# metres behind it that really sees it. Returns the point and the way to the sea.
static func lookout(c,near:Vector2,back:float,h0:float,want:Vector2)->Dictionary:
	var clock=Time.get_ticks_msec()
	var best=-INF
	var out={}
	for p in B.around(c,near,50.,1.9):
		var h:float=c.w.altitude(p)
		if h<.2 or h>1.8 or B.built(c,p,2.4):continue
		var rough:float=B.steepness(c,p,1.2)
		if rough>.5:continue
		for k in 12:
			var dir=Vector2.from_angle(k*TAU/12.)
			var first=99.
			for d in [1.5,2.5,3.5,5.]:
				if c.w.altitude(B.go(c,p,dir,d))<-.05:
					first=d
					break
			if first>5.:continue
			var dry=0
			for d in [7.,11.,15.,19.]:
				if c.w.altitude(B.go(c,p,dir,d))>-.1:dry+=1
			if dry:continue
			var a:Vector2=B.go(c,p,-dir,back)
			if B.built(c,a,2.):continue
			var room=room_between(c,a,h0,p,.3)
			if room<.12:continue
			var side:Vector2=B.left(dir)
			var walls=.0
			for d in [6.,11.]:
				for s in [-1.,1.]:
					walls+=maxf(.0,c.w.altitude(B.go(c,B.go(c,p,dir,d-8.),side,s*d*.5))-h-1.)
			var score=minf(room,.8)*1.5-rough*2.-first*.12-walls*.35+dir.dot(want)*.7-B.gap(c,p,near)*.012-maxf(.0,.4-h)
			if score>best:
				best=score
				out={"p":p,"dir":dir,"room":room}
	print("SHOTS lookout ",out," score ",best," in ms ",Time.get_ticks_msec()-clock)
	return out

# A lens over a that sees b: h0 over the ground, or as much higher as the land between asks.
static func over(c,a:Vector2,h0:float,b:Vector2,h1:float,extra:Dictionary={},free:float=.35)->Dictionary:
	var h=h0
	for i in 16:
		if room_between(c,a,h,b,h1)>=minf(free,h1*.8):break
		h+=.4
	return see(c,a,h,b,h1,extra)

# A strip of level land along open water, a village's walk long: p, the way to the
# sea, the way along the shore. The land behind is low enough for a lens.
static func strand(c,near:Vector2,want:Vector2,long:float=8.)->Dictionary:
	var clock=Time.get_ticks_msec()
	var best=-INF
	var out={}
	for p in B.around(c,near,90.,2.1):
		var h:float=c.w.altitude(p)
		if h<.18 or h>1.5 or B.built(c,p,1.8):continue
		for k in 16:
			var sea=Vector2.from_angle(k*TAU/16.)
			if sea.dot(want)<.2:continue
			if c.w.altitude(B.go(c,p,sea,5.))>-.05 or c.w.altitude(B.go(c,p,sea,10.))>-.1 or c.w.altitude(B.go(c,p,sea,16.))>-.1:continue
			for turn in [-1.,1.]:
				var ahead:Vector2=B.left(sea)*turn
				var score=sea.dot(want)*.8-B.gap(c,p,near)*.008
				for d in [-3.,-1.5,1.5,3.,4.5,6.,7.5,9.,10.5]:
					var q=B.go(c,p,ahead,d)
					var e:float=c.w.altitude(q)
					score-=maxf(.0,absf(e-h)-.12)*1.1+(1.3 if e<.08 else .0)+(1.5 if B.built(c,q,1.1) else .0)
				var there=B.go(c,p,ahead,long)
				for j in 8:
					var e:float=c.w.altitude(B.go(c,there,Vector2.from_angle(j*TAU/8.),2.6))
					score-=maxf(.0,absf(e-h)-.2)*.6+(.35 if e<.08 else .0)
				# The sun goes down behind open water, not behind a hill.
				for d in [3.,5.5,8.,11.,14.]:score-=maxf(.0,c.w.altitude(B.go(c,p,want,d))-h-.1)*.8
				if score<best:continue
				if c.w.altitude(B.go(c,there,sea,8.))>-.05:score-=.7
				score+=minf(room_between(c,B.go(c,p,-sea,13.),2.2,p,.3),.5)*2.
				score+=minf(room_between(c,B.go(c,p,ahead,-14.),3.,p,.3),.5)
				score+=minf(room_between(c,B.go(c,there,ahead,13.),2.4,there,.3),.5)
				for o in c.w.occupied:
					var gap=o[0].distance_to(there)-o[1]
					if o[1]>.6 and gap>3. and gap<9.:
						score+=.25
						break
				if score<best:continue
				# No house and no tower stands before any lens of the scene, or beside it.
				for lane in [[p,12.4,3.4],[p,19.,1.],[p,9.4,-8.6],[p,11.6,-4.],[p,3.6,-13.5],[p,5.,-18.],[there,14.,4.6],[there,14.2,-2.6]]:
					var from=B.go(c,B.go(c,lane[0],-sea,lane[1]),ahead,lane[2])
					for t in [.25,.5,.75,1.]:
						if B.built(c,lane[0].lerp(from,t),1.7):
							score-=.4
							break
				if score>best:
					best=score
					out={"p":p,"sea":sea,"dir":ahead}
	print("SHOTS strand ",out," score ",best," in ms ",Time.get_ticks_msec()-clock)
	return out
