extends RefCounted
# THE WORLD SHOTS. Each function is one complete moving shot without people in the
# middle. Any scene:   const B=preload("res://broll.gd")
#                      c.say("m03_2"); await B.sunset_boat(c,{"secs":7.})
# It finds its own place, cuts to it, runs `secs` and returns what it built. What it
# built goes away by itself on the NEXT CUT of the scene, so cut (or call the next
# shot) right after it. A last picture simply stays.
#
# o is a Dictionary, every key optional, the same in every shot:
#   secs   length, 4 to 9         near   map point to look for a place round (BASE)
#   light  a mood of c.light, set at once ("" keeps the air as it is; each shot has
#          its own fitting default)    tint  extra of c.light {"night":.3,"exposure":1.}
#   dir    Vector2, where the lens looks (default: where the sun or moon stands)
#   flip   true mirrors the picture    seed  another place, another path, another bird
#   fov    lens (34)                   ease  "linear" "soft" "inout" "in" "out"
#   place  the return value of an earlier shot, to come back to the same spot
# Put a land shot between lone_tree and far_storm: both like the same headland, and the
# lens law counts two such shots in a row as one long one.
#
# sunset_boat  A sail runs into the low sun, lens low over its wake, then rising.
#              B.sunset_boat(c,{"crew":["brother","child"],"red":false,"high":2.6,"boat":true})
# lone_tree    A blurred tree at one side, sun or moon low over the sea behind it, a gull.
#              B.lone_tree(c,{"kind":"palm","light":"night","birds":2})  night = moon
# bird         The lens flies beside a gull from the sea over the coast to `to`.
#              B.bird(c,{"to":c.g.BASE,"birds":3,"osprey":false,"d":5.5})
# rock_reveal  Up from behind a blurred rock (kind "shrub" "fern" "fir"): the place opens.
#              B.rock_reveal(c,c.g.BASE,{"d":10.,"h":2.6,"yaw":.4})
# island_out   From a place out to the whole small planet.
#              B.island_out(c,c.g.BASE,{"secs":8.,"far":3.4})
# island_in    From the sky down to a place; ends at d, pitch, yaw.
#              B.island_in(c,p,{"d":11.,"pitch":20.})
# follow_light A lantern rises under free sky, the lens goes up and round with it.
#              B.follow_light(c,{"size":.6,"red":false,"more":10,"rise":7.})
# surf         Low along the beach, waves run up; "wreck":true, "steps":true (footprints).
#              B.surf(c,{"wreck":true,"steps":true})
# village_evening  High slow orbit; door lamps lit one by one, tiny people walk home.
#              B.village_evening(c,{"home":c.g.BASE,"folk":6,"to":"blue"})
# forest_light Between trunks, shafts of sun or moon, leaves or snow falling.
#              B.forest_light(c,{"light":"gold","fall":"leaf"})  fall "snow" "leaf" ""
# far_storm    Weather over the sea: curtains of rain, lightning, a headland slides by.
#              B.far_storm(c,{"bolts":3,"rain":3,"rock":true})
# track        Keeps what moves at one place of the picture, lens gliding beside it.
#              B.track(c,boat,{"d":8.,"at":.3,"turn":.4,"pitch":10})  thing or Array of people
#
# sun_side(c)  map direction of the sun or moon     sun_vec(c,p)  the same as Vector3
# foreground(c,kind,side,{"shot":shot})  a real tree or rock blurred near the lens of
#              that shot, side -1 left 1 right; call it BEFORE c.cam(shot,..)
# horizon(c,p,h,dir,{"sun":7.,"lift":4.})  a shot from p over the curved sea: sun so many
#              degrees over the waterline, waterline so many under the middle
# go(c,p,dir,d)  the map point d metres away (the map is stretched near the poles)
# hands(c)     call .tick(func(dt)) to move your own things before the lens, .own(node)
#              to have them taken away on the next cut
const S=preload("res://stagecraft.gd")
const Groves=preload("res://groves.gd")
const Feather=preload("res://flight_feather.gd")
const Birds=preload("res://flightlife.gd")
const SUN=Vector2(-.476,-.89)

# --- what a shot leaves behind --------------------------------------------------
# It stands in the row of boats, because those move after the script and before the
# lens: things never lag behind it, and nobody sees them go.
class Hands:
	var c
	var p=Vector2.ZERO
	var node
	var hull
	var sheet
	var lamp
	var span=.0
	var heading=.0
	var token=0
	var born=.0
	var things=[]
	var ticks=[]
	var kept=[]
	var done=false
	func spot(_h=.0):return node.position
	func own(o):
		things.append(o)
		return o
	# A Callable does not keep its object alive, so the hands do.
	func tick(f:Callable):
		ticks.append(f)
		kept.append(f.get_object())
		f.call(.0)
	func step(dt):
		if done:return
		if c.fresh_cut and c.t>born+.01:
			clear()
			return
		for f in ticks:f.call(dt)
	func clear():
		if done:return
		done=true
		ticks=[]
		kept=[]
		for o in things:
			if o is Node:
				if is_instance_valid(o):
					o.visible=false
					o.queue_free()
			elif o is Dictionary:
				c.lamps.erase(o)
				c.glows.erase(o)
				if o.has("node") and is_instance_valid(o.node):o.node.queue_free()
			elif o is Object and is_instance_valid(o.node):
				o.token+=1
				o.node.visible=false
				o.node.queue_free()
				if o in c.actors:
					c.drop_lamp(o)
					c.actors.erase(o)
				if o.get("lamp"):c.lamps.erase(o.lamp)
				later(o)
		things=[]
		node.queue_free()
		later(self)
	func later(o):
		var list=c.boats
		(func():list.erase(o)).call_deferred()

static func hands(c)->Hands:
	var h=Hands.new()
	h.c=c
	h.born=c.t
	h.p=Vector2(c.w.span*.5-1.,.0)
	h.node=Node3D.new()
	h.node.name="WorldShot"
	h.hull=h.node
	c.stage.add_child(h.node)
	c.boats.append(h)
	return h

# --- the small round world ------------------------------------------------------
static func go(c,p:Vector2,dir:Vector2,d:float)->Vector2:
	var b:Basis=c.w.frame(p)
	var f=(b.x*dir.x+b.z*dir.y).normalized()
	var a:float=d/c.w.R
	return c.w.coords(b.y*cos(a)+f*sin(a))

static func bear(c,p:Vector2,q:Vector2)->Vector2:
	var b:Basis=c.w.frame(p)
	var v:Vector3=c.w.up(q)
	return Vector2(v.dot(b.x),v.dot(b.z)).normalized()

static func gap(c,p:Vector2,q:Vector2)->float:return c.w.up(p).angle_to(c.w.up(q))*c.w.R

static func left(d:Vector2)->Vector2:return Vector2(d.y,-d.x)

static func rise_of(c)->float:
	var cl=c.g.climate
	if cl.grade==null:return .758-.626*c.mood_b[4]+.16*c.mood_b[0]
	var kept=[cl.state,cl.dusk]
	var m=c.mood_b
	cl.state=Vector4(m[0],m[1],m[2],m[3])
	cl.dusk=m[4]
	cl.grade.resolve(cl,.0,c.g.elapsed+c.t)
	var out:float=cl.grade.now.rise
	cl.state=kept[0]
	cl.dusk=kept[1]
	return out

# The game hangs its sun and its moon over the north-west of what the lens looks at.
static func sun_side(_c)->Vector2:return SUN.normalized()

static func sun_vec(c,p:Vector2)->Vector3:
	return (c.w.frame(p)*Vector3(SUN.x-.094*sin((c.g.elapsed+c.t)*.013),rise_of(c),SUN.y)).normalized()

static func dark(c)->bool:return c.mood_b[0]>.7

static func eye_at(c,p:Vector2,h:float)->Vector3:return c.w.up(p)*(c.w.R+maxf(.0,c.w.altitude(p))+h)

# From one point in space to another, as a shot of cinema.gd.
static func lens(c,eye:Vector3,aim:Vector3,extra:Dictionary={})->Dictionary:
	var b:Basis=c.w.frame(c.w.coords(aim))
	var v=eye-aim
	var n=v.normalized()
	var row={"p":aim,"h":.0,"d":v.length(),"yaw":atan2(n.dot(b.x),n.dot(b.z)),"pitch":rad_to_deg(asin(clampf(n.dot(b.y),-1.,1.))),"side":.0,"rise":.0}
	for k in ["fov","side","rise","roll"]:
		if extra.has(k):row[k]=extra[k]
	return row

# The sea bends away so fast that the waterline lies well under the eye. The sun
# hangs over the point that is looked AT: the farther that is, the lower the sun.
static func horizon(c,p:Vector2,h:float,dir:Vector2,o:Dictionary={})->Dictionary:
	var R:float=c.w.R
	var eye=eye_at(c,p,h)
	var H=eye.length()
	var dip=acos(clampf(R/H,-1.,1.))
	var far:float=o.get("far",12.)
	if o.has("sun"):
		var up=atan(rise_of(c)/SUN.length())
		far=clampf(R*(up+dip-deg_to_rad(o.sun)),6.,R*.62)
	var el=-dip+deg_to_rad(o.get("lift",4.))
	var a=far/R
	var s=H*tan(a)/maxf(.05,cos(el)-sin(el)*tan(a))
	var b:Basis=c.w.frame(p)
	var f=(b.x*dir.x+b.z*dir.y).normalized()
	return lens(c,eye,eye+(f*cos(el)+b.y*sin(el))*s,o)

# How high land stands over the waterline in that direction, in degrees.
static func skyline(c,p:Vector2,h:float,dir:Vector2,from:float=3.,to:float=24.,wide:float=.24)->float:
	var eye=eye_at(c,p,h)
	var dip=acos(clampf(c.w.R/eye.length(),-1.,1.))
	var most=.0
	for a in [-1.,-.5,.0,.5,1.]:
		var turned=dir.rotated(a*wide)
		var d=from
		while d<to:
			var q=go(c,p,turned,d)
			var tall:float=c.w.altitude(q)
			if tall>-.05:
				var v=c.w.up(q)*(c.w.R+tall+(1.1 if tall>.4 and d>4.5 else .0))-eye
				most=maxf(most,rad_to_deg(asin(clampf(v.normalized().dot(eye.normalized()),-1.,1.))+dip))
			d+=1.6
	return most

static func built(c,p:Vector2,r:float)->bool:
	for q in c.w.occupied:
		if q[0].distance_to(p)<q[1]+r:return true
	return false

static func steepness(c,p:Vector2,r:float)->float:
	var h:float=c.w.altitude(p)
	var most=.0
	for k in 8:most=maxf(most,absf(c.w.altitude(p+Vector2.from_angle(k*TAU/8.)*r)-h))
	return most

static func inside(c,p:Vector2)->bool:return absf(p.y)<c.w.latitude_cap-3. and p.distance_to(c.w.ISLET)>9. and p.distance_to(c.w.VENT)>7.

# Points round a centre, near ones first.
static func around(c,near:Vector2,reach:float,gap0:float,start:float=.0)->Array:
	var out=[]
	var n=int(pow(reach/gap0,2.))
	for i in n:
		var p=near+Vector2.from_angle(i*2.39996+start)*gap0*sqrt(i+.3)
		if inside(c,p):out.append(p)
	return out

# "units":true leaves the armies of the battle where they are.
static func empty(c,o:Dictionary,p:Vector2,r:float=15.):
	if !o.get("units",false):c.clear(p,r,false)

# Night, frost and heavy snowfall together push the sun of climate.gd below zero
# (2.19-1.28*night-.931*wet-.4*frost). Such a lamp takes light away: black specks
# where the moon should glitter, black boats and trees. So it snows a little less.
static func lit(c,least:float=.35):
	var m=c.mood_b
	var power:float=2.19-1.28*m[0]-.931*m[3]+.26*m[4]-.4*m[2]
	if power<least and m[3]>.0:c.light(m.duplicate(),.0,{"rain":maxf(.0,m[3]-(least-power)/.931),"exposure":c.expose_b})

static func begin(c,o:Dictionary,mood:String)->Dictionary:
	o=o.duplicate()
	var kind=o.get("light",mood)
	if kind!=null and !(kind is String and kind in ["","keep"]):c.light(kind,.0,o.get("tint",{}))
	elif o.has("tint"):c.light(c.mood.duplicate(),.0,o.tint)
	lit(c)
	o.secs=float(o.get("secs",7.))
	o.fov=float(o.get("fov",34.))
	o.sign=-1. if o.get("flip",false) else 1.
	o.near=o.get("near",c.g.BASE)
	o.seed=int(o.get("seed",0))
	o.dir=o.get("dir",sun_side(c)).normalized()
	c.hand(.25)
	c.focus(null,.0,.05)
	return o

# Open water on which something can run `long` metres along dir, sun behind it.
static func water(c,o:Dictionary,long:float,wide:float=1.8)->Vector2:
	var key="water%d"%absi(hash([o.near.snappedf(.5),o.dir.snappedf(.01),o.seed,roundi(long)]))
	if c.stage.has_meta(key):return c.stage.get_meta(key)
	var best=-INF
	var out:Vector2=o.near
	var side=left(o.dir)
	var skip=o.seed*3
	for p in around(c,o.near,46.,1.9,o.seed*1.3):
		if c.w.altitude(p)>-.3:continue
		var free=true
		var d=-1.5
		while free and d<long+3.:
			var q=go(c,p,o.dir,d)
			for x in [-wide,.0,wide]:
				if c.w.altitude(go(c,q,side,x))>-.24:
					free=false
					break
			d+=1.3
		if !free:continue
		if skip>0:
			skip-=1
			continue
		var score=-gap(c,p,o.near)*.05-skyline(c,p,1.3,o.dir,long,30.,.3)*.7
		if score>best:
			best=score
			out=p
	c.stage.set_meta(key,out)
	return out

# Level land at the edge of the sea with the sea in direction dir.
static func headland(c,o:Dictionary,back:float=3.6)->Vector2:
	var best=-INF
	var out:Vector2=o.near
	for p in around(c,o.near,52.,1.05,o.seed*2.1):
		var h:float=c.w.altitude(p)
		if h<.2 or h>2.4 or built(c,p,2.2):continue
		var score=-gap(c,p,o.near)*.05-steepness(c,p,.7)*3.-steepness(c,p,1.5)*.8
		if score<best:continue
		var first=99.
		for d in [.8,1.4,2.,2.7,3.5,4.4,5.5,7.]:
			if c.w.altitude(go(c,p,o.dir,d))<-.05:
				first=d
				break
		if first>8.:continue
		score-=first*.45+maxf(.0,.55-h)*.6
		for d in [1.2,2.4,back,back+1.]:
			var q=go(c,p,-o.dir,d)
			var e:float=c.w.altitude(q)
			score-=maxf(.0,absf(e-h)-.12*d)*1.6
			if e<.05:score-=.5
			if built(c,q,1.2):score-=2.
		if score<best:continue
		score-=skyline(c,go(c,p,-o.dir,back),1.3+maxf(.0,h-c.w.altitude(go(c,p,-o.dir,back))),o.dir,1.4,back+26.,.40)*.55
		score+=.25*sin(p.x*3.1+p.y*1.7+o.seed*2.)
		if score>best:
			best=score
			out=p
	return out

# Bushes and trees out of the way of a lens that goes from a to b and looks along dir.
static func open_way(c,a:Vector2,b:Vector2,dir:Vector2,deep:float=3.,r:float=1.5):
	for q in [a,a.lerp(b,.5),b]:
		c.clear(q,r)
		var d=1.6
		while d<=deep:
			c.clear(go(c,q,dir,d),r*.8)
			d+=1.4

# --- things ---------------------------------------------------------------------
static func plant_of(c,kind:String)->Dictionary:
	var w=c.w
	if kind in ["fir","shrub"]:
		var mat=w.plant_mats.get(kind,w.plant_mats.get("undergrowth") if kind=="shrub" else null)
		var mesh=Groves.FIR if kind=="fir" else Groves.SHRUB
		if mat==null:
			# Known to the weather, so it carries snow and rain like every tree around it.
			mat=Groves.paint(1 if kind=="fir" else 2,mesh)
			for other in w.plant_mats.values():
				for key in ["lay_map","climate"]:
					var value=other.get_shader_parameter(key)
					if value!=null:mat.set_shader_parameter(key,value)
				break
			w.plant_mats[kind]=mat
		return {"mesh":mesh,"mat":mat,"foot":-mesh.get_aabb().position.y,"tall":mesh.get_aabb().size.y}
	var art={"palm":w.trees,"oak":w.oak,"fern":w.fern,"rock":w.stones}.get(kind,w.trees)
	for q in w.props:
		if q.kind!=art or q.has("skin") or !q.has("mm"):continue
		var box:AABB=q.mm.mesh.get_aabb()
		return {"mesh":q.mm.mesh,"mat":w.plant_mats.get(art.resource_path),"foot":-box.position.y,"tall":box.size.y}
	return plant_of(c,"shrub") if kind!="fir" else {}

# What grows near a place, so that a foreground belongs to its island.
static func local_tree(c,p:Vector2)->String:
	if c.mood_b[2]>.5:return "fir"
	var best=INF
	var out="palm"
	for q in c.w.props:
		if q.small or !(q.kind==c.w.trees or q.kind==c.w.oak):continue
		var d=q.p.distance_squared_to(p)
		if d<best:
			best=d
			out="palm" if q.kind==c.w.trees else ("fir" if q.get("skin","")=="fir" else "oak")
	return out

# One tree, bush or rock of the island at p. tall in metres.
static func plant(c,h:Hands,kind:String,p:Vector2,tall:float,spin:float=.0,lean:float=.0)->MultiMeshInstance3D:
	var a=plant_of(c,kind)
	if a.is_empty() or a.mat==null:return null
	var size=tall/a.tall
	var b:Basis=c.w.frame(p)
	var up=b.y
	if lean!=.0:b=b.rotated(b.z.normalized(),lean)
	b=b.rotated(b.y.normalized(),spin).scaled_local(Vector3.ONE*size)
	var sink=(.14 if kind=="rock" else .05)*tall
	var low:float=S.dip(c,p,.22*tall if kind=="rock" else .12)
	var xf=Transform3D(b,up*(c.w.R+maxf(-.3,c.w.altitude(p))-sink-low)+b.y*a.foot)
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=a.mesh
	mm.instance_count=1
	mm.set_instance_transform(0,xf)
	mm.set_instance_color(0,Color(.27,.41,.50) if kind=="rock" else Color(.50,.47,.40))
	var n=MultiMeshInstance3D.new()
	n.multimesh=mm
	n.material_override=a.mat
	n.extra_cull_margin=.7
	n.set_meta("dots",[xf])
	n.set_meta("order",[-1.])
	c.stage.add_child(n)
	return h.own(n)

static func foreground(c,kind:String="",side:float=1.,o:Dictionary={}):
	var shot=c.resolve(o.get("shot",c.view))
	var up:Vector3=c.w.up(shot.p)
	var b:Basis=c.w.frame(shot.p).rotated(up,shot.yaw)
	var a=deg_to_rad(shot.pitch)
	var aim:Vector3=up*(c.w.R+shot.base+shot.h)
	var eye:Vector3=aim+(b.y*sin(a)+b.z*cos(a))*shot.d
	var from:Vector2=c.w.coords(eye)
	var dir=bear(c,from,c.w.coords(aim))
	var d:float=o.get("dist",1.9)
	var q=go(c,from,dir.rotated(side*o.get("angle",.36)),d)
	# A tree does not grow in the sea: it comes nearer, as big in the picture as asked.
	var share=1.
	if kind!="rock":
		while d*share>1.9 and c.w.altitude(q)<.15:
			share-=.06
			q=go(c,from,dir.rotated(side*o.get("angle",.36)),d*share)
	var ground:float=maxf(.0,c.w.altitude(q))
	var tall0:float=eye.length()-c.w.R-ground
	if kind=="":kind=local_tree(c,q) if c.w.altitude(q)>.15 else "rock"
	if kind!="rock" and c.w.altitude(q)<.1:kind="rock"
	if kind=="rock" and tall0>1.7 and !o.has("tall"):return null
	var tall:float=o.get("tall",clampf(tall0*.98,.45,1.6) if kind in ["rock","shrub","fern"] else maxf(1.7,tall0*1.7))
	if kind!="rock":tall*=share
	var h=o.get("hands")
	if h==null:h=hands(c)
	return plant(c,h,kind,q,tall,o.get("spin",1.+side))

# A gull (or several) on a way through space. path(t) gives metres, t in seconds.
#
# The way is read at fixed moments and flown as one soft curve through them, so its
# speed, its heading and its bank never step. Read straight, two things shook every
# flock: a bird that waited for its start moved only up and down, its heading was
# rounding noise, and its place beside the others (metres to the left or right of
# that heading) changed sides from frame to frame; and over land each half metre of
# the height chart was a small kick. Who has not started yet comes flying in from
# behind, over the ground.
class Flock:
	const STEP=.35
	var p=Vector2.ZERO
	var node
	var c
	var mm
	var n=1
	var path:Callable
	var size=1.
	var t0=.0
	var token=0
	var wake=-INF
	var origin=Vector3.ZERO
	var pace=Vector3.ZERO
	var marks={}
	var sides=[]
	func spot(_h=.0):return node.position
	# When does it really move over the ground? Before that it has no heading.
	func start():
		var last:Vector3=path.call(-3.)
		for i in range(1,64):
			var t=-3.+i*.25
			var now:Vector3=path.call(t)
			var gone=(now-last).slide(now.normalized())
			last=now
			if gone.length()<.04:continue
			if i>1:
				wake=t
				origin=now
				pace=(path.call(t+.25)-now).slide(now.normalized())/.25
			return
	func mark(i:int)->Vector3:
		if !marks.has(i):
			var t=i*STEP
			var at:Vector3
			if t>=wake:at=path.call(t)
			else:
				var a=(wake-t)*pace.length()/c.w.R
				at=(origin.normalized()*cos(a)-pace.normalized()*sin(a))*origin.length()
				var least:float=c.w.R+maxf(.0,c.w.altitude(c.w.coords(at)))+.55
				if at.length()<least:at=at.normalized()*least
			marks[i]=at
		return marks[i]
	func place(_dt=.0):
		var t:float=c.t-t0
		var rows=[]
		for i in n:
			var late=.0 if i==0 else i*.34+.2*sin(i*5.)
			# A uniform cubic B-spline: place, speed and pull are all continuous.
			var x0=(t-late)/STEP
			var i0=floori(x0)
			var f=x0-i0
			var a=mark(i0-1)
			var b=mark(i0)
			var d=mark(i0+1)
			var e=mark(i0+2)
			var m:Vector3=(a*(1.-f)*(1.-f)*(1.-f)+b*(3.*f*f*f-6.*f*f+4.)+d*(-3.*f*f*f+3.*f*f+3.*f+1.)+e*f*f*f)/6.
			var go0:Vector3=((b-a)*(1.-f)*(1.-f)+(d-b)*(1.+2.*f-2.*f*f)+(e-d)*f*f)*.5/STEP
			var pull:Vector3=((a-b*2.+d)*(1.-f)+(b-d*2.+e)*f)/(STEP*STEP)
			var up=m.normalized()
			var x=up.cross(go0)
			# Straight up or at rest: it keeps the side it had.
			if x.length()<.02:
				x=sides[i] if i<sides.size() else up.cross(Vector3.UP)
			x=x.slide(up).normalized()
			if i<sides.size():sides[i]=x
			else:sides.append(x)
			var ahead=x.cross(up)
			var fwd=(ahead*maxf(.02,go0.dot(ahead))+up*go0.dot(up)).normalized()
			var off=Vector3.ZERO if i==0 else x*(.95*(1. if i%2 else -1.)*ceilf(i*.5)+.12*sin(t*.7+i))+up*(.2*sin(t*.53+i*2.))
			var bank=clampf(-pull.dot(x)*.13,-.6,.6)+.05*sin(t*1.3+i)
			var beat=t*13.+i*2.1
			var burst=fposmod(t+i*1.7,4.6)
			var effort=.05+.68*smoothstep(.0,.4,burst)*(1.-smoothstep(1.7,2.5,burst))
			var body=Basis(x,fwd.cross(x).normalized(),fwd).rotated(fwd,-bank)
			var at=m+off-up*.02*effort*sin(beat)
			var xf=Transform3D(body.scaled(Vector3.ONE*size*(1.+.07*sin(i*3.))),at)
			rows.append(xf)
			mm.set_instance_transform(i,xf)
			mm.set_instance_custom_data(i,Color(fposmod(beat,TAU),effort,.0,.4))
			if i==0:
				node.position=m
				p=c.w.coords(m)
		node.get_child(0).set_meta("dots",rows)

static func flock(c,h:Hands,path:Callable,n:int=1,size:float=.8)->Flock:
	var f=Flock.new()
	f.c=c
	f.n=n
	f.path=path
	f.size=size
	f.t0=c.t
	f.start()
	if !Birds.models[0]:Birds.models[0]=Feather.new().assemble(false)
	f.mm=MultiMesh.new()
	f.mm.transform_format=MultiMesh.TRANSFORM_3D
	f.mm.use_colors=true
	f.mm.use_custom_data=true
	f.mm.mesh=Birds.models[0]
	f.mm.instance_count=n
	for i in n:f.mm.set_instance_color(i,Color.WHITE)
	f.node=Node3D.new()
	c.stage.add_child(f.node)
	var o=MultiMeshInstance3D.new()
	o.top_level=true
	o.multimesh=f.mm
	var m=ShaderMaterial.new()
	m.shader=Birds.Plumage
	m.set_shader_parameter("macaw",false)
	o.material_override=m
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.custom_aabb=AABB(-Vector3.ONE*(c.w.R+30.),Vector3.ONE*(c.w.R+30.)*2.)
	var order=[]
	for i in n:order.append(-1.)
	o.set_meta("order",order)
	f.node.add_child(o)
	h.own(f.node)
	h.tick(f.place)
	return f

const PAPER={
"moon":"""shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
uniform float gain=1.;
float hash(vec2 p){vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));z+=dot(z,z.yzx+33.33);return fract((z.x+z.y)*z.z);}
float noise(vec2 q){vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);}
void fragment(){
	vec2 q=(UV*2.-1.)/.30;
	float r=length(q);
	float disc=1.-smoothstep(.95,1.02,r);
	float mare=noise(q*1.7+3.1)*.6+noise(q*3.9+8.)*.3+noise(q*9.)*.1;
	float limb=sqrt(max(0.,1.-r*r));
	vec3 face=mix(vec3(.62,.70,.86),vec3(1.12,1.10,1.0),smoothstep(.3,.62,mare))*(.62+.5*limb);
	float halo=exp(-max(0.,r-1.)*1.9)*.30*(1.-smoothstep(2.4,3.3,r));
	ALBEDO=(face*disc*1.25+vec3(.42,.56,1.)*halo*(1.-disc*.8))*gain;
}""",
"rain":"""shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
uniform vec3 tint=vec3(.30,.37,.46);
uniform float thick=.5;
uniform float seed=0.;
uniform float slant=.22;
float hash(vec2 p){vec3 z=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));z+=dot(z,z.yzx+33.33);return fract((z.x+z.y)*z.z);}
float noise(vec2 q){vec2 i=floor(q);vec2 f=fract(q);f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);}
void fragment(){
	float y=1.-UV.y;
	float x=UV.x*2.-1.-slant*(1.-y);
	float veil=noise(vec2(x*2.3+seed,y*.8-TIME*.10))*.6+noise(vec2(x*6.+seed*2.,y*1.4-TIME*.25))*.4;
	float fine=noise(vec2(x*120.+seed*7.,y*5.-TIME*3.6))*.6+noise(vec2(x*230.,y*9.-TIME*6.))*.4;
	float edge=1.-smoothstep(.35,.9,abs(x)+.25*(veil-.5));
	float a=edge*smoothstep(.12,.75,veil+.25)*(.80+.30*(fine-.5));
	a*=smoothstep(1.,.62,y)*mix(.75,1.,smoothstep(0.,.18,y));
	ALBEDO=tint*(.93+.16*fine);
	ALPHA=clamp(a*thick,0.,.92);
}""",
"bolt":"""shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
uniform float gain=0.;
void fragment(){
	float x=abs(UV.x);
	ALBEDO=(vec3(1.,.97,1.)*exp(-x*x*26.)*9.+vec3(.42,.52,1.)*exp(-x*x*5.)*(1.-smoothstep(.7,1.,x))*.9)*gain*UV.y;
}""",
"glare":"""shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
uniform float gain=0.;
uniform vec3 tint=vec3(.42,.5,.8);
void fragment(){
	vec2 q=UV*2.-1.;
	float r=length(q);
	ALBEDO=tint*exp(-r*r*3.4)*(1.-smoothstep(.6,1.,r))*gain;
}""",
"shaft":"""shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
// A ray: one long card turned to the lens round its own line (model y).
uniform vec3 tint=vec3(1.,.78,.44);
uniform float gain=.3;
instance uniform float seed=0.;
varying float near;
void vertex(){
	vec3 at=(MODEL_MATRIX*vec4(0.,VERTEX.y,0.,1.)).xyz;
	vec3 line=normalize(MODEL_MATRIX[1].xyz);
	vec3 side=normalize(cross(line,CAMERA_POSITION_WORLD-at));
	near=length(CAMERA_POSITION_WORLD-at);
	vec3 p=at+side*VERTEX.x*length(MODEL_MATRIX[0].xyz)*(1.+.5*UV.y);
	VERTEX=(inverse(MODEL_MATRIX)*vec4(p,1.)).xyz;
}
void fragment(){
	float x=UV.x*2.-1.;
	float body=exp(-x*x*4.5)*(1.-smoothstep(.6,1.,abs(x)));
	float along=smoothstep(0.,.22,UV.y)*(1.-smoothstep(.55,1.,UV.y));
	float live=.72+.28*sin(TIME*.55+seed*9.+x*1.7);
	ALBEDO=tint*body*along*live*gain*smoothstep(1.4,3.4,near);
}""",
"fall":"""shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
uniform float age=0.;
uniform vec3 box=vec3(7.,4.,7.);
uniform float size=.036;
uniform float snow=0.;
uniform float light=1.;
varying vec3 dye;
varying float show;
void vertex(){
	vec4 d=INSTANCE_CUSTOM;
	float life=fract(age*mix(.10,.105,snow)*(.7+.6*d.x)+d.y);
	float a=age*(.9+1.6*d.z)+d.w*6.283;
	vec3 off=vec3((d.x-.5)*box.x+sin(a*.8)*.3+life*.9,(1.-life)*box.y,(fract(d.z*7.31+d.w)-.5)*box.z+cos(a*.6)*.25);
	vec3 at=(MODEL_MATRIX*vec4(off,1.)).xyz;
	float far=length(at-CAMERA_POSITION_WORLD);
	float s=size*(.6+.8*d.w)*mix(1.,.42,snow);
	vec2 q=vec2(VERTEX.x,VERTEX.y*mix(.25+.75*abs(sin(a*1.7)),1.,snow));
	q=vec2(q.x*cos(a)-q.y*sin(a),q.x*sin(a)+q.y*cos(a))*s*2.;
	VERTEX=(inverse(MODEL_MATRIX)*vec4(at+INV_VIEW_MATRIX[0].xyz*q.x+INV_VIEW_MATRIX[1].xyz*q.y,1.)).xyz;
	dye=mix(mix(vec3(.62,.36,.07),vec3(.36,.46,.10),step(.55,d.x)),vec3(.86,.92,1.),snow)*(.75+.5*abs(sin(a)));
	show=smoothstep(0.,.08,life)*(1.-smoothstep(.93,1.,life))*smoothstep(.9,2.2,far);
}
void fragment(){
	vec2 q=UV*2.-1.;
	float leaf=1.-smoothstep(.72,.95,length(vec2(q.x,q.y*(1.6+.9*q.x))));
	float dot0=1.-smoothstep(.3,1.,length(q));
	ALBEDO=dye*light;
	ALPHA=mix(leaf,dot0*.9,snow)*show;
}"""}
static var shaders={}
static func ink(id:String,params:Dictionary={})->ShaderMaterial:
	if !shaders.has(id):
		var s=Shader.new()
		s.code=PAPER[id]
		shaders[id]=s
	var m=ShaderMaterial.new()
	m.shader=shaders[id]
	for k in params:m.set_shader_parameter(k,params[k])
	return m

static func card(c,h:Hands,at:Vector3,size:Vector2,mat:Material,to:Vector3,up:Vector3)->MeshInstance3D:
	var q=QuadMesh.new()
	q.size=size
	var o=MeshInstance3D.new()
	o.mesh=q
	o.material_override=mat
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.stage.add_child(o)
	o.transform=Transform3D(Basis.looking_at(at-to,up),at)
	return h.own(o)

# The night sky of the game has a moonlight but no moon. up: degrees over the water.
static func moon(c,h:Hands,p:Vector2,eye_h:float,dir:Vector2,up:float=8.,size:float=1.)->MeshInstance3D:
	var eye=eye_at(c,p,eye_h)
	var dip=acos(clampf(c.w.R/eye.length(),-1.,1.))
	var b:Basis=c.w.frame(p)
	var el=deg_to_rad(up)-dip
	var v=(b.x*dir.x+b.z*dir.y).normalized()*cos(el)+b.y*sin(el)
	return card(c,h,eye+v*90.,Vector2.ONE*90.*.24*size,ink("moon",{"gain":clampf((c.mood_b[0]-.3)*1.6,.0,1.)}),eye,b.y)

# --- the shots --------------------------------------------------------------------
static func sunset_boat(c,o:Dictionary={})->Dictionary:
	o=begin(c,o,"dusk")
	var h=hands(c)
	var run:float=o.secs*o.get("speed",.62)
	var p:Vector2=o.place.p if o.has("place") else water(c,o,run+8.)
	var side=left(o.dir)*o.sign
	var from=go(c,go(c,p,o.dir,4.8),side,.4)
	var to=go(c,from,bear(c,p,go(c,p,o.dir,9.)).rotated(.10*o.sign),run)
	var b=o.get("boat",true)
	if b is bool:
		b=c.boat(from,bear(c,from,to),{"sail":1.,"lantern":true,"red":o.get("red",false)})
		h.own(b)
		var crew=o.get("crew",["villager"])
		for i in crew.size():
			var who=c.actor(crew[i],1 if o.get("red",false) else 0,from)
			c.board(who,b,i)
			h.own(who)
	c.sail(b,to,o.secs+3.,"linear")
	var deep=horizon(c,p,.75,o.dir,{"sun":o.get("sun",6.5),"lift":2.6,"fov":o.fov,"side":.12*o.sign})
	var last=horizon(c,go(c,go(c,p,o.dir,run*.22),side,1.3),o.get("high",2.5),o.dir.rotated(-.05*o.sign),{"sun":o.get("sun",6.5)-1.6,"lift":.6,"fov":o.fov,"side":.02})
	if o.get("moon",dark(c)):moon(c,h,go(c,p,o.dir,run*.3),1.5,o.dir,7.5)
	if o.get("birds",1)>0:pass_by(c,h,p,o,9.,o.get("birds",1))
	c.focus(b,.0,.04)
	await c.cam(deep,last,o.secs,o.get("ease","inout"))
	return {"p":p,"boat":b,"dir":o.dir}

# Gulls crossing the picture, some way off.
static func pass_by(c,h:Hands,p:Vector2,o:Dictionary,d:float,n:int=1,high:float=2.):
	var way=-o.sign*(1. if o.seed%2==0 else -1.)
	var side=left(o.dir)*way
	var mid=go(c,p,o.dir,d)
	var secs=o.secs
	var path=func(t:float)->Vector3:
		var k=t/secs-.42
		var q=go(c,go(c,mid,side,k*d*1.25),o.dir,1.6*sin(k*2.2))
		return c.w.up(q)*(c.w.R+maxf(.0,c.w.altitude(q))*.4+high+.45*sin(k*3.+1.))
	return flock(c,h,path,n,.85)

static func lone_tree(c,o:Dictionary={})->Dictionary:
	o=begin(c,o,"dusk")
	var h=hands(c)
	var p:Vector2=o.place.p if o.has("place") else headland(c,o)
	var kind=o.get("kind",local_tree(c,p))
	var tall:float=o.get("tall",{"palm":2.3,"oak":2.3,"fir":2.4}.get(kind,1.2))
	c.clear(p,3.4)
	plant(c,h,kind,p,tall,o.seed*1.7+.6,.10*o.sign if kind=="palm" else .0)
	var side=left(o.dir)*o.sign
	var foot:float=maxf(.0,c.w.altitude(p))
	var back:float=o.get("back",2.8)
	# The tree stands a third from the edge and drifts across while the lens slides by.
	var shots=[]
	for k in [0,1]:
		var q=go(c,go(c,p,-o.dir,back+.5*k),side,[.62,1.75][k])
		open_way(c,q,q,o.dir,4.6)
		var up:float=maxf(foot+tall*[.60,.74][k]-maxf(.0,c.w.altitude(q)),.55)
		shots.append(horizon(c,q,up,o.dir.rotated([-.03,.05][k]*o.sign),{"sun":o.get("sun",7.5)-1.5*k,"lift":2.6,"fov":o.fov}))
		if k==0 and dark(c):moon(c,h,go(c,q,side,.6),up,o.dir,8.5)
	if o.get("birds",1)>0:pass_by(c,h,p,o,8.5,o.get("birds",1),foot+1.7)
	c.focus(null,.0,.06)
	await c.cam(shots[0],shots[1],o.secs,o.get("ease","linear"))
	return {"p":p,"dir":o.dir}

static func bird(c,o:Dictionary={})->Dictionary:
	o=begin(c,o,"gold")
	var h=hands(c)
	var to:Vector2=o.get("to",c.g.BASE)
	var long:float=o.secs*o.get("speed",1.75)
	empty(c,o,to)
	# In from the open sea: the side with the most water in front of the place.
	var dir:Vector2=o.dir
	if !o.has("place"):
		var best=-INF
		for k in 24:
			var d=Vector2.from_angle(k*TAU/24.+o.seed*.9)
			var q=go(c,to,-d,long*.92)
			if !inside(c,q):continue
			var wet=.0
			for i in 9:
				var z=go(c,to,-d,long*(.35+.07*i))
				wet+=clampf(-c.w.altitude(z)*2.,-1.,.6)
				wet-=maxf(.0,c.w.altitude(z)-1.6)
			# With the light from the side or ahead.
			wet+=1.3*d.dot(sun_side(c))
			if wet>best:
				best=wet
				dir=d
	else:dir=o.place.dir
	if o.has("dir0"):dir=o.dir0
	var start=go(c,to,-dir,long*.92)
	dir=bear(c,start,to)
	var side=left(dir)*o.sign
	# Height over the land along the way, smoothed: no gull climbs stairs.
	var n=30
	var line=[]
	for i in n+1:
		var q=go(c,go(c,start,dir,lerpf(-1.5,long+3.,float(i)/n)),side,1.1*sin(i*.24+o.seed))
		var top=.0
		for x in [-1.,.0,1.]:
			for z in [.0,1.5]:top=maxf(top,c.w.altitude(go(c,go(c,q,side,x),dir,z)))
		if built(c,q,1.2):top+=1.4
		line.append([q,top])
	var high=[]
	for i in n+1:
		var sum=.0
		for j in range(-4,5):sum+=line[clampi(i+j,0,n)][1]
		var most=line[i][1]
		high.append(maxf(sum/9.,most-.3)+o.get("high",2.8))
	for turn in 3:
		var was=high.duplicate()
		for i in range(1,n):high[i]=(was[i-1]+was[i]*2.+was[i+1])*.25
	var secs:float=o.secs
	var path=func(t:float)->Vector3:
		var x=clampf((t/secs*long+1.5)/(long+4.5),.0,1.)*n
		var i=mini(int(x),n-1)
		var f=x-i
		var a:Vector3=c.w.up(line[i][0])*(c.w.R+high[i])
		var b:Vector3=c.w.up(line[i+1][0])*(c.w.R+high[i+1])
		var pre:Vector3=c.w.up(line[maxi(0,i-1)][0])*(c.w.R+high[maxi(0,i-1)])
		var post:Vector3=c.w.up(line[mini(n,i+2)][0])*(c.w.R+high[mini(n,i+2)])
		return a.cubic_interpolate(b,pre,post,f)
	var f=flock(c,h,path,o.get("birds",3),o.get("size",1.))
	var yaw:float=c.behind(dir)
	c.focus(f,.0,.04)
	var a={"p":f,"h":.0,"yaw":yaw-.85*o.sign,"pitch":13.,"d":o.get("d",5.2),"fov":o.fov,"side":-.2*o.sign,"rise":.16}
	await c.cam(a,{"yaw":yaw-.12*o.sign,"pitch":27.,"d":o.get("d",5.2)*1.55,"side":.0,"rise":.3},o.secs,o.get("ease","linear"))
	return {"p":to,"dir":dir,"bird":f}

# Where a lens can stand and look at p over low ground. Returns a yaw.
static func stand(c,p:Vector2,d:float,h:float,want,more:Callable=Callable())->float:
	var best=INF
	var out=.0
	for k in 24:
		var yaw=k*TAU/24.
		var back=Vector2(sin(yaw),cos(yaw))
		var q=go(c,p,back,d)
		if !inside(c,q):continue
		var e:float=c.w.altitude(q)
		var cost=steepness(c,q,.8)*1.5+(2.5 if built(c,q,1.6) else .0)+(1.2 if e<.05 else .0)
		cost+=absf(e-c.w.altitude(p))*.35
		if want!=null:cost+=absf(angle_difference(yaw,want))*1.4
		var eye=eye_at(c,q,h)
		var aim=eye_at(c,p,.5)
		for i in range(1,12):
			var z=eye.lerp(aim,i/12.)
			var at:Vector2=c.w.coords(z)
			cost+=2.5*maxf(.0,c.w.altitude(at)+.12-(z.length()-c.w.R))
			for t in c.props_near(at,.7):
				if !t.small:cost+=.12
		if more.is_valid():cost+=more.call(yaw)
		if cost<best:
			best=cost
			out=yaw
	return out

static func rock_reveal(c,p:Vector2,o:Dictionary={})->Dictionary:
	o=begin(c,o,"")
	var h=hands(c)
	var d:float=o.get("d",9.5)
	var want=o.get("yaw")
	if want==null and o.get("sunward",true):want=c.behind(sun_side(c))
	var yaw:float=o.yaw if o.has("yaw") else stand(c,p,d,2.,want)
	var back=Vector2(sin(yaw),cos(yaw))
	var side=left(-back)*o.sign
	var q0=go(c,p,back,d)
	var q1=go(c,go(c,p,back,d*.90),side,-1.1)
	c.clear(go(c,q0,-back,1.2),1.8)
	var top:float=o.get("h",3.1)
	empty(c,o,p,o.get("free",9.))
	var low:float=maxf(.0,c.w.altitude(q0))
	var a=lens(c,eye_at(c,q0,.52),eye_at(c,p,.9),{"fov":o.fov,"side":.0})
	var b=lens(c,c.w.up(q1)*(c.w.R+maxf(low,c.w.altitude(q1))+top),eye_at(c,p,.35),{"fov":o.fov,"side":o.get("side",.0),"rise":o.get("rise",.08)})
	var kind=o.get("kind","rock")
	foreground(c,kind,-.55*o.sign,{"shot":a,"dist":1.45,"angle":.30,"tall":o.get("tall",.74),"hands":h,"spin":o.seed*1.3+.4})
	foreground(c,o.get("kind2","fern" if kind=="rock" else kind),.9*o.sign,{"shot":a,"dist":1.6,"angle":.40,"tall":.55,"hands":h,"spin":o.seed+2.})
	c.focus(p,.0,.05)
	await c.cam(a,b,o.secs,o.get("ease","inout"))
	return {"p":p,"yaw":yaw}

class Sinker:
	var p=Vector2.ZERO
	var node
	func spot(_h=.0):return node.position

# Looks at p while the lens is near, at the middle of the planet when it is far.
static func sinker(c,h:Hands,p:Vector2,secs:float,from:float,to:float,out:bool)->Sinker:
	var o=Sinker.new()
	o.p=p
	o.node=Node3D.new()
	c.stage.add_child(o.node)
	h.own(o.node)
	var t0:float=c.t
	var up:Vector3=c.w.up(p)
	var top:float=c.w.R+maxf(.0,c.w.altitude(p))+.6
	h.tick(func(_dt):
		var k=clampf((c.t-t0)/secs,.0,1.)
		if !out:k=1.-k
		o.node.position=up*lerpf(top,c.w.R*.06,smoothstep(from,to,k)))
	return o

static func island_out(c,p:Vector2,o:Dictionary={})->Dictionary:
	o=begin(c,o,"")
	var yaw:float=o.get("yaw",c.behind(sun_side(c)))
	var R:float=c.w.R
	c.focus(null,.0,.0)
	c.hand(.1)
	empty(c,o,p,24.)
	var at=sinker(c,hands(c),p,o.secs,.50,1.,true)
	await c.cam({"p":at,"h":.0,"yaw":yaw,"pitch":o.get("pitch",20.),"d":o.get("d",9.),"fov":o.fov,"side":.0,"rise":.0},
		{"yaw":yaw+o.get("turn",.75)*o.sign,"pitch":o.get("top",83.),"d":R*o.get("far",3.5),"fov":36.,"side":o.get("side",.0)},o.secs,o.get("ease","in"))
	return {"p":p,"yaw":yaw}

static func island_in(c,p:Vector2,o:Dictionary={})->Dictionary:
	o=begin(c,o,"")
	var yaw:float=o.get("yaw",c.behind(sun_side(c)))
	var R:float=c.w.R
	c.focus(null,.0,.0)
	c.hand(.1)
	empty(c,o,p,24.)
	var at=sinker(c,hands(c),p,o.secs,.50,1.,false)
	await c.cam({"p":at,"h":.0,"yaw":yaw-o.get("turn",.9)*o.sign,"pitch":o.get("top",83.),"d":R*o.get("far",3.4),"fov":36.,"side":.0,"rise":.0},
		{"yaw":yaw,"pitch":o.get("pitch",19.),"d":o.get("d",10.),"fov":o.fov,"side":o.get("side",.0)},o.secs,o.get("ease","out"))
	return {"p":p,"yaw":yaw}

# Level ground, no crown and no roof over it, the sea not far.
static func free_sky(c,near:Vector2,reach:float=24.,r:float=2.6)->Vector2:
	var best=INF
	var out=near
	for p in around(c,near,reach,.8):
		var e:float=c.w.altitude(p)
		if e<.12 or e>2.6 or !c.w.passable(p):continue
		var cost=gap(c,p,near)*.10+steepness(c,p,.7)*3.+(3. if built(c,p,1.1) else .0)+(4. if built(c,p,4.4) else .0)
		if cost>=best:continue
		for q in c.props_near(p,r+1.):
			if !q.small:cost+=1.6*(1.-smoothstep(r*.55,r+1.,q.p.distance_to(p)))
		if cost<best:
			best=cost
			out=p
	return out

static func follow_light(c,o:Dictionary={})->Dictionary:
	o=begin(c,o,"blue")
	var h=hands(c)
	var p:Vector2=o.place.p if o.has("place") else (o.at if o.has("at") else free_sky(c,o.near))
	c.clear(p,1.1)
	empty(c,o,p,12.)
	var row=h.own(c.lamp(p,.0,o.get("size",.62)))
	if o.get("red",false):row.red=true
	row.power=1.
	row.first=true
	var t0:float=c.t
	var rise:float=o.get("rise",6.5)
	var drift:Vector2=o.get("wind",-o.dir)
	var base:float=c.w.R+maxf(.0,c.w.altitude(p))+.3
	var secs:float=o.secs
	h.tick(func(_dt):
		var k=(c.t-t0)/secs
		var up=rise*(k*k*(1.6-.6*k) if k<1. else 1.+(k-1.)*1.3)
		var q=go(c,p,drift,up*.36+.12*sin(k*5.))
		row.at=c.w.up(q)*(base+up))
	# In the picture, too, the light keeps clear of every crown behind or before it.
	var crowns=[]
	for t in c.w.props:
		if !t.small and !t.get("cleared",false) and gap(c,p,t.p)<28.:crowns.append(c.w.up(t.p)*(c.w.R+maxf(.0,c.w.altitude(t.p))+1.15))
	var over=func(turn:float)->float:
		var cost=.0
		for k in [.0,.15,.3,.45]:
			var up=rise*k*k*(1.6-.6*k)
			var q=go(c,p,drift,up*.36)
			var at:Vector3=c.w.up(q)*(base+up)
			var f:Basis=c.w.frame(q)
			var y=turn+lerpf(-.5,.45,k)*o.sign
			var lean=deg_to_rad(lerpf(15.,24.,k))
			var eye=at+((f.x*sin(y)+f.z*cos(y))*cos(lean)+f.y*sin(lean))*lerpf(5.6,11.,k)
			var ray=(at-eye).normalized()
			for z in crowns:
				var to:Vector3=z-eye
				var l=to.length()
				if l<26. and l>.5:cost+=3.*(1.-smoothstep(1.2,2.3,ray.angle_to(to)*l/1.15))
		return cost
	var yaw:float=o.yaw if o.has("yaw") else stand(c,p,6.5,1.7,c.behind(o.dir),over)
	if o.get("more",9)>0:
		var pts=[]
		for q in around(c,p,17.,1.5,o.seed):
			if pts.size()>=o.get("more",9)*2:break
			if gap(c,q,p)<3.2 or c.w.altitude(q)<.1 or built(c,q,1.):continue
			var free=true
			for t in c.props_near(q,2.2):
				if !t.small:free=false
			if free:pts.append(q)
		if !pts.is_empty():
			var s=c.lanterns(o.get("more",9),{"points":pts,"over":secs*1.2,"size":.5,"red":o.get("red",false),"lift":.8})
			if s:
				for n in s.nodes:h.own(n)
				h.own({"node":null})
				c.swarms.erase(s)
				h.tick(func(_dt):for m in s.mats:m.set_shader_parameter("age",c.t-s.born))
	c.focus(row,.0,.05)
	await c.cam({"p":row,"h":.0,"yaw":yaw-.5*o.sign,"pitch":15.,"d":5.6,"fov":o.fov,"side":.12*o.sign,"rise":-.12},
		{"yaw":yaw+.45*o.sign,"pitch":o.get("pitch",24.),"d":o.get("d",11.),"side":-.05*o.sign,"rise":.18},o.secs,o.get("ease","linear"))
	return {"p":p,"lamp":row}

# A straight stretch of open beach. {"p","sea","side","edge"}
static func strand(c,o:Dictionary)->Dictionary:
	var best=-INF
	var out={}
	for p in around(c,o.near,54.,1.1,o.seed*1.7):
		var e:float=c.w.altitude(p)
		if e<.05 or e>.32:continue
		for j in 12:
			var sea=Vector2.from_angle(j*TAU/12.)
			if c.w.altitude(go(c,p,sea,1.5))>-.05:continue
			var side=left(sea)*o.sign
			var cost=gap(c,p,o.near)*.03
			for x in [-3.6,-2.4,-1.2,1.2,2.4,3.6,5.,6.5]:
				var q=go(c,p,side,x)
				cost+=minf(1.5,absf(c.w.altitude(q)-e)*2.)
				if c.w.altitude(go(c,q,sea,2.))>-.05:cost+=.8
				if c.w.altitude(go(c,q,-sea,1.6))<.1:cost+=.3
				cost+=maxf(.0,c.w.altitude(go(c,q,-sea,1.6))-.7)*1.1+maxf(.0,c.w.altitude(go(c,q,-sea,3.))-1.2)*.5
			if -cost+.7<best:continue
			var look=side.rotated(.42*o.sign)
			cost+=.30*skyline(c,go(c,p,side,-3.),.9,look.rotated(.12*o.sign),2.6,24.,.42)-.6*look.dot(sun_side(c))
			if built(c,p,1.6):cost+=1.
			if -cost>best:
				best=-cost
				out={"p":p,"sea":sea,"side":side}
	if out.is_empty():
		var bay=c.shore(o.near)
		out={"p":bay.p,"sea":bay.sea,"side":bay.side*o.sign}
	return out

static func edge_of(c,p:Vector2,sea:Vector2,level:float=.03)->Vector2:
	for i in 60:
		var q=go(c,p,sea,-2.+i*.1)
		if c.w.altitude(q)<level:return q
	return p

static func surf(c,o:Dictionary={})->Dictionary:
	o=begin(c,o,"dusk")
	var h=hands(c)
	var s:Dictionary=o.place if o.has("place") else strand(c,o)
	# A gentle beach for as long as the scene runs, as under the people of every scene.
	if o.get("bed",true):S.Ground.beach(c,[[go(c,s.p,s.side,-4.),go(c,s.p,s.side,7.),2.6]])
	var a=edge_of(c,go(c,s.p,s.side,-3.6),s.sea,.02)
	var b=edge_of(c,go(c,s.p,s.side,-.7),s.sea,.02)
	c.clear(s.p,5.)
	var look=bear(c,a,edge_of(c,go(c,s.p,s.side,5.6),s.sea,.02)).lerp(s.sea,.10).normalized()
	if o.get("wreck",false):
		var q=edge_of(c,go(c,s.p,s.side,5.6),s.sea,.06)
		var hull=c.prop("wreck_hull",q,1.,-look.angle()+.55)
		hull.scale=Vector3(1.94,1.71,2.5)*.92
		hull.transform.basis=hull.transform.basis.rotated(look.x*c.w.frame(q).x+look.y*c.w.frame(q).z,.42)
		h.own(hull)
	if o.get("steps",false):
		var way=[]
		for i in 9:way.append(go(c,edge_of(c,go(c,s.p,s.side,-2.+i*.95),s.sea,.13),-s.sea,.22+.12*sin(i*1.3)))
		h.own(load("res://stage_home.gd").prints(c,way,.23))
	if o.get("birds",2)>0:
		var row=o.duplicate()
		row.dir=look
		pass_by(c,h,s.p,row,7.,o.get("birds",2),1.7)
	var from=horizon(c,go(c,a,s.sea,-.05),.62,look,{"far":9.,"lift":-1.5,"fov":o.fov})
	var to=horizon(c,go(c,b,s.sea,-.35),1.15,look.rotated(.06*o.sign),{"far":9.,"lift":.5,"fov":o.fov})
	c.focus(go(c,s.p,s.side,3.),.0,.05)
	await c.cam(from,to,o.secs,o.get("ease","linear"))
	return s

static func village_evening(c,o:Dictionary={})->Dictionary:
	o=begin(c,o,"dusk")
	var h=hands(c)
	var home:Vector2=o.get("home",c.g.BASE)
	var team:int=o.get("team",0)
	empty(c,o,home,16.)
	var doors=[]
	if c.g.climate.homes:
		for row in c.g.climate.homes.roster():
			if row[2]!=team or gap(c,row[3],home)>o.get("reach",13.):continue
			var b:Basis=c.w.frame(row[3])
			var z:Vector3=row[5].global_transform.basis.z
			var out=Vector2(z.dot(b.x),z.dot(b.z)).normalized()
			doors.append([go(c,row[3],out,S.radius_of(c,row[3])+.12),out,row[3]])
	doors.sort_custom(func(x,y):return x[0].distance_squared_to(home)<y[0].distance_squared_to(home))
	# Lamps beside the doors, one after another.
	for i in doors.size():
		var q=go(c,doors[i][0],left(doors[i][1]),.34)
		var row=h.own(c.lamp(q,.02,.30,false))
		row.power=1.
		light_later(c,row,.7+i*minf(1.1,(o.secs-2.)/maxf(1.,doors.size())))
	if o.get("smoke",true):
		for i in mini(doors.size(),5):
			S.smoke(c,doors[i][2],3.6,.6,.55)
			var sheet=h.own(c.stage.get_child(c.stage.get_child_count()-1))
			sheet.position+=c.w.up(doors[i][2])*1.05
	# Small people on their way home. They are still walking when the shot is over.
	var roles=["villager","woman","child","villager","elder","woman","villager","child"]
	var folk=[]
	if !doors.is_empty():
		for i in o.get("folk",6):
			var d=doors[i%doors.size()]
			var pace=.44+.05*(i%3)
			var from=go(c,d[0],d[1].rotated(.5*sin(i*2.4)),pace*(o.secs+1.)+.4+.5*(i/doors.size()))
			if c.w.altitude(from)<.12 or !c.w.passable(from) or steepness(c,from,.5)>.35 or built(c,from,.35):continue
			var who=c.actor(roles[(i+o.seed)%roles.size()],team,from,{"face":d[0],"lantern":i%3==0})
			folk.append(h.own(who))
			c.walk(who,go(c,d[0],d[1],.35),false,pace)
	if o.get("to","blue")!="":
		# Evening comes, but the snow stays and a night does not turn back to day.
		var late:Dictionary=o.get("to_tint",{}).duplicate()
		if c.mood_b[2]>.3:late.merge({"frost":c.mood_b[2],"rain":c.mood_b[3]})
		if dark(c):late.merge({"night":c.mood_b[0],"sunset":.0})
		c.light(o.get("to","blue"),o.secs*.95,late)
	var yaw:float=o.get("yaw",c.behind(sun_side(c))+.35*o.sign)
	c.focus(home,.0,.05)
	await c.cam({"p":home,"h":.5,"yaw":yaw-.38*o.sign,"pitch":o.get("pitch",27.),"d":o.get("d",13.5),"fov":o.fov,"side":.0,"rise":.0},
		{"yaw":yaw+.38*o.sign,"pitch":o.get("pitch",27.)-7.,"d":o.get("d",13.5)*.86},o.secs,o.get("ease","linear"))
	return {"p":home,"doors":doors,"folk":folk}

static func light_later(c,row,secs:float):
	await c.wait(secs)
	if !c.dead:c.kindle(row,.7)

static func forest_light(c,o:Dictionary={})->Dictionary:
	o=begin(c,o,"gold")
	var h=hands(c)
	var side=left(o.dir)*o.sign
	var trees=[]
	for q in c.w.props:
		if !q.small and !q.get("cleared",false) and !q.has("staged") and (q.kind==c.w.trees or q.kind==c.w.oak):trees.append(q)
	var p:Vector2=o.near
	var best=-INF
	if o.has("place"):p=o.place.p
	else:
		for i in trees.size():
			if (i+o.seed)%2:continue
			var q:Vector2=trees[i].p
			if !inside(c,q) or c.w.altitude(q)<.4:continue
			var score=-gap(c,q,o.near)*.045-steepness(c,q,2.)*.5
			if score+4.<best:continue
			var eye=go(c,q,-o.dir,4.4)
			if c.w.altitude(eye)<.15 or built(c,eye,1.5) or built(c,q,2.):continue
			for x in [-1.6,1.6]:score-=absf(c.w.altitude(go(c,eye,side,x))-c.w.altitude(q))*.9
			for t in trees:
				var away=t.p-q
				if absf(away.x)>7. or absf(away.y)>7.:continue
				var deep=away.dot(o.dir)
				if absf(away.dot(side))<2.2+.3*maxf(.0,deep+4.) and deep>-3.:score+=.34 if deep<4. else .22
			if score>best:
				best=score
				p=q
	var eye0=go(c,go(c,p,-o.dir,4.6),side,-1.7)
	var eye1=go(c,go(c,p,-o.dir,3.9),side,1.7)
	var kind=o.get("kind",local_tree(c,p))
	# Trunks close to the glass slide through the picture on both sides.
	for i in 3:
		var k=[.12,.55,1.05][i]
		var q=go(c,go(c,eye0.lerp(eye1,k),o.dir,[1.7,1.5,1.8][i]),side,[-.45,.15,.75][i])
		if c.w.altitude(q)>.2:plant(c,h,kind,q,[3.4,3.0,3.6][i],i*2.1+o.seed)
	var night=dark(c)
	var ray=sun_vec(c,p)
	var up:Vector3=c.w.up(p)
	# They must come down steeply enough to be seen as rays under a crown.
	ray=(ray+up*maxf(.0,.62-ray.dot(up))).normalized()
	var paint=ink("shaft",{"tint":Vector3(.42,.58,1.) if night else (Vector3(.8,.86,1.) if c.mood_b[2]>.5 else Vector3(1.,.76,.42)),"gain":o.get("rays",.85)*(.55 if night else 1.)})
	for i in 11:
		var q=go(c,go(c,p,o.dir,-1.7+.62*i+.4*sin(i*7.)),side,3.1*sin(i*2.4+o.seed+1.))
		var sheet=QuadMesh.new()
		sheet.size=Vector2(1.,1.)
		sheet.subdivide_depth=1
		var card0=MeshInstance3D.new()
		card0.mesh=sheet
		card0.material_override=paint
		card0.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		card0.extra_cull_margin=4.
		c.stage.add_child(card0)
		var long=4.6+.8*sin(i*3.)
		var wide=.34+.26*absf(sin(i*1.9))
		var x=ray.cross(up).normalized()
		card0.transform=Transform3D(Basis(x*wide,ray*long,x.cross(ray).normalized()),c.w.spot(q,.1)+ray*long*.44)
		card0.set_instance_shader_parameter("seed",i*.37)
		h.own(card0)
	var fall=o.get("fall","snow" if c.mood_b[2]>.5 else "leaf")
	if fall!="":falling(c,h,go(c,p,-o.dir,1.6),o.get("n",110),fall=="snow",{"light":.5 if night else 1.})
	c.focus(p,.0,.05)
	var a=lens(c,eye_at(c,eye0,.95),eye_at(c,p,1.05),{"fov":o.fov})
	var b=lens(c,eye_at(c,eye1,1.2),eye_at(c,p,1.0),{"fov":o.fov})
	await c.cam(a,b,o.secs,o.get("ease","linear"))
	return {"p":p}

# Leaves or flakes over a place, in the air for as long as the shot lasts.
static func falling(c,h:Hands,p:Vector2,n:int,snow:bool,more:Dictionary={})->ShaderMaterial:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=QuadMesh.new()
	mm.instance_count=n
	for i in n:
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_custom_data(i,Color(c.rng.randf(),c.rng.randf(),c.rng.randf(),c.rng.randf()))
	var o=MultiMeshInstance3D.new()
	o.multimesh=mm
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.custom_aabb=AABB(-Vector3.ONE*12.,Vector3.ONE*24.)
	var m=ink("fall",{"snow":1. if snow else .0})
	for k in more:m.set_shader_parameter(k,more[k])
	o.material_override=m
	c.stage.add_child(o)
	o.set_meta("dots",[])
	o.set_meta("order",[])
	o.transform=S.at(c,p)
	h.own(o)
	var t0:float=c.t
	h.tick(func(_dt):m.set_shader_parameter("age",30.+c.t-t0))
	return m

static func far_storm(c,o:Dictionary={})->Dictionary:
	o=begin(c,o,"storm")
	var h=hands(c)
	var p:Vector2=o.place.p if o.has("place") else headland(c,o,2.)
	var side=left(o.dir)*o.sign
	c.clear(p,2.6)
	var foot:float=maxf(.0,c.w.altitude(p))
	var eye0=go(c,go(c,p,-o.dir,1.4),side,-.8)
	var eye1=go(c,go(c,p,-o.dir,1.1),side,.9)
	open_way(c,eye0,eye1,o.dir,4.6,1.9)
	var up0=maxf(foot+1.15-maxf(.0,c.w.altitude(eye0)),.6)
	var up1=maxf(foot+1.65-maxf(.0,c.w.altitude(eye1)),.6)
	var a=horizon(c,eye0,up0,o.dir.rotated(.10*o.sign),{"far":13.,"lift":5.,"fov":o.fov})
	var b=horizon(c,eye1,up1,o.dir.rotated(-.06*o.sign),{"far":13.,"lift":4.2,"fov":o.fov})
	if o.get("rock",true):
		foreground(c,o.get("kind","rock"),.8*o.sign,{"shot":a,"dist":2.3,"angle":.37,"hands":h,"spin":o.seed+.7})
		foreground(c,o.get("kind2",local_tree(c,p)),-1.*o.sign,{"shot":b,"dist":3.6,"angle":.46,"tall":o.get("tall",2.1),"hands":h,"spin":o.seed+2.7})
	var eye=eye_at(c,p,1.4)
	var night:float=c.mood_b[0]
	for i in o.get("rain",3):
		var q=go(c,p,o.dir.rotated([-.30,.24,.02,.42][i%4]*o.sign),[15.,19.,23.,17.][i%4])
		var tint=Vector3(.20,.27,.36).lerp(Vector3(.05,.08,.15),night)
		var m=ink("rain",{"thick":[.86,.74,.62,.7][i%4],"seed":i*3.7+o.seed,"tint":tint,"slant":.24*o.sign})
		var wide=[8.,10.,13.,7.][i%4]
		var sheet=card(c,h,c.w.up(q)*(c.w.R+4.4),Vector2(wide,9.4),m,eye,c.w.up(q))
		var way:Vector3=sheet.basis.x.normalized()*(.28+.1*i)*o.sign
		var from=sheet.position
		var t0:float=c.t
		h.tick(func(_dt):sheet.position=from+way*(c.t-t0))
	for i in o.get("bolts",3):
		var when:float=o.secs*([.14,.52,.80,.34][i%4]+.1*(i/4))
		thunder(c,h,go(c,p,o.dir.rotated([.16,-.20,.05,-.06][(i+o.seed)%4]*o.sign),[20.,17.,23.,21.][i%4]),eye,when,i+o.seed*5)
	c.focus(null,.0,.03)
	await c.cam(a,b,o.secs,o.get("ease","linear"))
	return {"p":p,"dir":o.dir}

# One far stroke of lightning with its cloud lit from inside, thunder after it.
static func thunder(c,h:Hands,q:Vector2,eye:Vector3,when:float,seed0:int=0,power:float=1.):
	var dice=RandomNumberGenerator.new()
	dice.seed=hash([seed0,"bolt"])
	var up:Vector3=c.w.up(q)
	var sea:Vector3=up*(c.w.R+maxf(.0,c.w.altitude(q)))
	var side=up.cross(eye-sea).normalized()
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var far=(eye-sea).length()
	var strand0=func(from:Vector3,to:Vector3,wide:float,rough:float,dim:float)->Array:
		var pts=[from,to]
		for turn in 5:
			var row=[pts[0]]
			for i in pts.size()-1:
				var long=pts[i].distance_to(pts[i+1])
				row.append((pts[i]+pts[i+1])*.5+(side*dice.randfn()+up*dice.randfn()*.3)*long*rough)
				row.append(pts[i+1])
			pts=row
		for i in pts.size()-1:
			var across=(pts[i+1]-pts[i]).cross(eye-pts[i]).normalized()*wide*1.5*far*(1.-.35*float(i)/pts.size())
			var q0=[pts[i]-across,pts[i]+across,pts[i+1]+across,pts[i+1]-across]
			for k in [0,1,2,0,2,3]:
				st.set_uv(Vector2(-1. if k in [0,3] else 1.,dim))
				st.add_vertex(q0[k])
		return pts
	var cloud=sea+up*(7.6+dice.randf())+side*dice.randf_range(-1.6,1.6)
	var main=strand0.call(cloud,sea,.0042,.13,1.)
	for i in 4:
		var at=main[4+i*5]
		strand0.call(at,at-up*dice.randf_range(1.2,2.6)+side*dice.randf_range(1.,2.4)*(1. if i%2 else -1.),.0024,.15,.5)
	var o=MeshInstance3D.new()
	o.mesh=st.commit()
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m=ink("bolt")
	o.material_override=m
	o.visible=false
	c.stage.add_child(o)
	h.own(o)
	var g0=ink("glare")
	var glare=card(c,h,cloud+up*.3,Vector2(15.,7.5),g0,eye,up)
	glare.visible=false
	var t0:float=c.t+when
	var state={"hit":false}
	# On its own, so that a cut never takes the thunder away from its lightning.
	roll(c,when,power,seed0)
	h.tick(func(_dt):
		var k:float=c.t-t0
		if k<.0:return
		if !state.hit:
			state.hit=true
			c.g.climate.thunderlight(q,.9*power)
			c.g.climate.flash=maxf(c.g.climate.flash,.42*power)
		# Two strokes down the same channel, then it is gone.
		var glow=exp(-k*13.)+.75*exp(-absf(k-.17)*22.)+.35*exp(-absf(k-.31)*26.)
		m.set_shader_parameter("gain",glow*power)
		g0.set_shader_parameter("gain",(exp(-k*6.)+.8*exp(-absf(k-.17)*12.))*1.1*power)
		o.visible=k<.6
		glare.visible=k<1.
)

static func roll(c,when:float,power:float,seed0:int):
	await c.wait(when+.55)
	# A soft natural roll, 4 s long. The old crack ("storm") was a burst of white noise.
	if c.running():c.sound("thunder_far%d"%(1+absi(seed0)%2),null,1.2*clampf(power,.7,1.))

# The middle of several people, as one thing the lens can follow.
class Middle:
	var p=Vector2.ZERO
	var node
	var list=[]
	func spot(h=.44):return node.position+node.position.normalized()*h
	func place(_dt=.0):
		var sum=Vector3.ZERO
		for a in list:sum+=a.node.position
		node.position=sum/maxi(1,list.size())

static func track(c,thing,o:Dictionary={})->Dictionary:
	o=begin(c,o,"")
	var dir:Vector2
	var one=thing[0] if thing is Array else thing
	if o.has("way"):dir=o.way
	elif one is Object and one.get("hull"):dir=Vector2.from_angle(-one.heading)
	elif one is Object and one.get("goal_yaw")!=null:
		var yaw0:float=one.yaw if is_nan(one.goal_yaw) else one.goal_yaw
		dir=Vector2(sin(yaw0),cos(yaw0))
	else:dir=o.dir
	if thing is Array:
		var h=hands(c)
		var m=Middle.new()
		m.list=thing
		m.node=Node3D.new()
		c.stage.add_child(m.node)
		h.own(m.node)
		h.tick(func(dt):
			m.place(dt)
			m.p=c.w.coords(m.node.position))
		thing=m
	# Beside it and a little behind, the way ahead open in the picture.
	var yaw:float=o.get("yaw",c.behind(dir)+1.15*o.sign)
	var turn:float=o.get("turn",.42)*o.sign
	var at:float=o.get("at",.26)*o.sign
	var d:float=o.get("d",8.)
	c.focus(thing,.0,.05)
	await c.cam({"p":thing,"h":o.get("h",.5),"yaw":yaw+turn*.5,"pitch":o.get("pitch",9.),"d":d,"fov":o.fov,"side":-at,"rise":o.get("rise",-.1)},
		{"yaw":yaw-turn*.5,"pitch":o.get("pitch_to",o.get("pitch",9.)+5.),"d":o.get("d_to",d*1.2),"side":-at,"rise":o.get("rise",-.1)},o.secs,o.get("ease","linear"))
	return {"thing":thing,"dir":dir}
