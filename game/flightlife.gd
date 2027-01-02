extends RefCounted

# Small wildlife is presentation only. Birds are rare: one visit, gulls over a beach or
# macaws from a tree, then four to six minutes of empty sky (visit). When and where looks
# at the camera of this PC and throws dice of its own. Forest launches and startles are
# recorded in fixed simulation ticks. It never asks the match for random numbers.
# A shared map has its birds from net/shared_fauna.gd.
const Bird=preload("res://flight_feather.gd")
const Plumage=preload("res://flightlife.gdshader")
const SEA=8
const WOOD=16
const FLUSH=3
const SHY=264
const REST=1040
const NULL_TIME=-10000
const NEAR=9.           # no bird flies nearer to the lens (people are 1.0 tall)
const FIRST=[40.,120.]  # seconds before the first birds of a match
const CALM=[240.,360.]  # empty sky between two visits
const FRIGHT=4800       # ticks between two flocks that people or spells startle, at least
const STIRS={"shove":5.6,"skyfire":9.2,"fireball":6.2,"bridge":6.,"upwell":6.,
	"undertow":7.,"quake":10.,"crack":5.,"gust":6.,"tempest":8.6,
	"caldera":10.,"collapse":5.3,"breaker":7.3,"hull":6.3,"landfall":9.6,"wash":4.5}

static var models=[null,null]
var g
var w
var bays=[]
var roosts=[]
var gull
var parrot
var scene
var eye
var heading
var range0=.0
var ambient=.0
var tropical=.0
var coastal=.0
var raptor=Vector3.ZERO
var raptor_weight=.0
var menu=false
var gulls=0
var parrots=0
var spots=[]           # for the tests: who is drawn now and where
var luck=RandomNumberGenerator.new()
var due=-1.
var before=-INF
var passing=null        # the beach with gulls now
var frights=0           # no startled flock before this tick
var look_back=false     # the clock of a story scene: its beaches keep their old rhythm

func _init(game):
	g=game
	w=g.world
	luck.randomize()
	scene=Node3D.new()
	scene.name="IslandFlocks"
	g.board.add_child(scene)
	gull=batch(false,SEA*3,scene)
	parrot=batch(true,FLUSH*3,scene)
	var marks=[g.BASE,g.BRIDGES[0],g.BRIDGES[1],g.RED,g.GATES[0],g.GATES[1],w.REACH,w.BASIN]
	for j in marks.size():
		if absf(marks[j].y)<w.latitude_cap-4.:bay(marks[j],j)
	var woods=[]
	for o in w.props:
		if o.small or (o.kind!=w.trees and o.kind!=w.oak) or !o.has("view_pose"):continue
		if o.view_pose.basis.x.length()<.58 or absf(o.p.y)>w.latitude_cap-4.:continue
		woods.append(o)
	for j in range(7):
		var spot=marks[j]
		if j in [1,2]:spot=spot.lerp(g.BASE,.24)
		grove(spot,woods)
	# Additional groves between gates are widely spaced. Candidate order
	# depends solely on the seeded scenery, never on a camera or a save.
	for o in woods:
		if roosts.size()>=WOOD:break
		if o.p.distance_squared_to(g.BASE)<38. or fraction(o.spin*175.63)<.78:continue
		grove(o.p,woods,o)

func batch(macaw,count,parent):
	var group=MultiMesh.new()
	group.transform_format=MultiMesh.TRANSFORM_3D
	group.use_colors=true
	group.use_custom_data=true
	var model_index=1 if macaw else 0
	if !models[model_index]:models[model_index]=Bird.new().assemble(macaw)
	group.mesh=models[model_index]
	group.instance_count=count
	group.visible_instance_count=0
	var obj=MultiMeshInstance3D.new()
	obj.multimesh=group
	obj.name="Macaws" if macaw else "SilverGulls"
	var material=ShaderMaterial.new()
	material.shader=Plumage
	material.set_shader_parameter("macaw",macaw)
	obj.material_override=material
	obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var r=w.R+16.
	obj.custom_aabb=AABB(-Vector3.ONE*r,Vector3.ONE*r*2.)
	parent.add_child(obj)
	return group

func prime(stack):
	# A true instanced mesh is required to prepare the shader variant.
	# The parent frees these two invisible singletons with the loading stack.
	for macaw in [false,true]:
		var group=batch(macaw,1,stack)
		group.set_instance_transform(0,Transform3D(Basis.IDENTITY,Vector3(.0,.0,-3.)))
		group.set_instance_custom_data(0,Color(.0,.0,.0,.0))
		group.set_instance_color(0,Color(1.,1.,1.,.0))
		group.visible_instance_count=1

static func fraction(x:float)->float:
	return x-floor(x)

func vary(index:int)->float:
	# Bounded integer hash, stable even on the large campaign seeds.
	var n=posmod(g.map_seed*7919+(index+19)*130363,104729)
	return float(posmod(n*n*19+n*373+7211,104729))/104729.

func bay(anchor,index):
	# Find the closest real sand/water crossing. This is done once on the
	# generated terrain, not by using preset points on a particular map.
	var best=21.
	var point=Vector2.ZERO
	var outward=Vector2.ZERO
	var metric=Vector2(1./maxf(.42,cos(anchor.y/w.R)),1.)
	var seed0=vary(index*11)
	var land=w.altitude(anchor)>.04
	for j in 12:
		var dir=Vector2.from_angle(seed0*TAU+j*TAU/12.)
		for k in range(1,12):
			var distance0=k*1.84
			if distance0>best+1.6:break
			var p=anchor+dir*metric*distance0
			if (w.altitude(p)>.04)==land:continue
			var n=dir if land else -dir
			p-=dir*metric*.92
			if absf(p.y)>w.latitude_cap-7. or absf(p.x)>w.span*.5-13.:break
			if w.altitude(p+n*metric*2.65)>-.08:break
			var quality=distance0+.84*maxf(.0,w.altitude(p+n.orthogonal()*6.*metric+n*1.62))
			for check in bays:
				if check.p.distance_squared_to(p)<145.:quality+=28.
			if quality<best:
				best=quality
				point=p
				outward=n
			break
	if best>=21.:return
	var id=bays.size()
	var s=vary(index*11+1)
	var duration=16.7+4.9*s
	var period=duration+18.4+22.*vary(index*11+2)
	var onset=duration*.464 if id==0 else period*vary(index*11+3)
	var tangent=outward.orthogonal()*(1. if vary(index*11+4)>.5 else -1.)
	var metric0=Vector2(1./maxf(.42,cos(point.y/w.R)),1.)
	bays.append({"id":id,"p":point,"u":outward*metric0,"v":tangent*metric0,"metric":metric0,
		"duration":duration,"period":period,"onset":onset,"s":s,"start":NULL_TIME,
		"count":2 if id==0 else (3 if seed0>.86 else (2 if seed0>.37 else 1)),"heard":-1,
		"begun":-INF,"many":1,"bent":1.,"long":1.,"rise":.0,"big":1.})

func perch(o):
	var bounds:AABB=g.sight.bounds[o.kind]
	var q=bounds.get_center()
	q.y=bounds.position.y+bounds.size.y*(.78 if o.kind==w.trees else .73)
	return o.view_pose*q

func grove(anchor,woods,exact=null):
	if roosts.size()>=WOOD:return
	for home in roosts:
		if home.p.distance_squared_to(anchor)<56.:return
	var start=exact
	if start==null:
		var near=211.
		for o in woods:
			var d=o.p.distance_squared_to(anchor)
			if d<near:
				near=d
				start=o
	if start==null:return
	for home in roosts:
		if home.p.distance_squared_to(start.p)<56.:return
	var id=roosts.size()
	var phase=vary(301+id*13)
	var aim=start.p+Vector2.from_angle(TAU*phase)*11.5
	var stop=null
	var best=INF
	for o in woods:
		var d=o.p.distance_squared_to(start.p)
		if d<48. or d>209.:continue
		if o.p.lerp(start.p,.5).distance_squared_to(w.VENT)<16.:continue
		var cost=aim.distance_squared_to(o.p)
		if cost<best:
			best=cost
			stop=o
	if stop==null:return
	var a:Vector3=perch(start)
	var b:Vector3=perch(stop)
	roosts.append({"id":id,"source":start,"end":stop,"a":a,"b":b,"p":start.p,
		"start":NULL_TIME,"cause":0,"shown":-INF,"s":phase,"heard":NULL_TIME,
		"flight":clampf(a.distance_to(b)*.306+.75,2.87,5.1),
		"count":3 if vary(304+id*13)>.55 else 2})

func available(tree):
	return !tree.get("cleared",false) and tree.view_pose.basis.x.length()>.23

# Birds were here: for two to four minutes nobody scares up others.
func calm(tick):frights=maxi(frights,tick+FRIGHT+roundi(FRIGHT*vary(tick%997)))

func launch(row,cause):
	var tick=g.tick_count
	if tick-row.start<REST:return false
	if cause!=0:
		# Somebody scares them up now and then, not at every step, and never beside gulls.
		if tick<frights or passing!=null:return false
	if !available(row.source) or !available(row.end):return false
	var count=0
	for other in roosts:
		if tick-other.start<256:
			if other.p.distance_squared_to(row.p)<128.:return false
			count+=1
	if count>=FLUSH:return false
	row.start=tick
	row.cause=cause
	calm(tick)
	if cause!=0:due=maxf(due,tick*.025+90.)
	row.a=perch(row.source)
	row.b=perch(row.end)
	return true

func impact(p,name0):
	if !STIRS.has(name0):return
	var radius=STIRS[name0]
	if g.fauna:g.fauna.impact(p,radius)
	var closest=null
	var best=radius*radius
	for row in roosts:
		if g.tick_count-row.start<REST:continue
		var d=row.p.distance_squared_to(p)
		if d<best and available(row.source) and available(row.end):
			best=d
			closest=row
	if closest:launch(closest,2)
	for route in bays:
		if g.tick_count-route.start<SHY or p.distance_squared_to(route.p)>676.:continue
		var t=g.tick_count*.025-route.begun
		if t>=.0 and t<=route.duration and seaway(route,t).distance_squared_to(p)<(radius+1.7)*(radius+1.7):
			route.start=g.tick_count

func elsewhere()->bool:return g.fauna!=null and !g.fauna.flocks.is_empty()

func step():
	if elsewhere():return
	var tick=g.tick_count
	var army=g.combat.army if g.combat else null
	if army:army.sync()
	# A rotating, fixed-tick proximity pass. No camera state, component
	# queries, navigation work or random draws on the common path.
	for row in roosts:
		if tick-row.start<REST:continue
		if (tick+row.id)%16!=0:continue
		if army:
			if army.walker(row.p,6.13,false):launch(row,1)
			continue
		for u in g.units:
			if !u.moving or u.ship or u.garrison or u.hp<=.0 or u.ragdoll or u.role=="echo":continue
			if u.p.distance_squared_to(row.p)<6.13:
				launch(row,1)
				break
	if tick%8!=0:return
	for route in bays:
		if tick-route.start<SHY:continue
		var t=tick*.025-route.begun
		if t<.0 or t>route.duration:continue
		var p=seaway(route,t)
		if army:
			if army.walker(p,6.76,true):route.start=tick
			continue
		for u in g.units:
			if u.hp<=.0 or u.garrison or u.ragdoll:continue
			if (u.moving or u.ship) and u.p.distance_squared_to(p)<6.76:
				route.start=tick
				break

# Compact, detached cosmetic event records. No mesh, instance, mutable
# gameplay object, camera state or audio scheduler enters this payload.
func snapshot():
	var air=[]
	var grove0=[]
	for r in bays:
		if g.tick_count-r.start<SHY:air.append([r.id,r.start])
	for r in roosts:
		if g.tick_count-r.start<REST:grove0.append([r.id,r.start,r.cause,r.a,r.b])
	if air.is_empty() and grove0.is_empty():return {}
	return {"air":air,"grove":grove0}

static func is_valid(data,tick=-1):
	if !(data is Dictionary):return false
	if data.is_empty():return true
	if data.size()!=2:return false
	for key in ["air","grove"]:
		var sea=key=="air"
		var limit=SEA if sea else WOOD
		if !(data.get(key) is Array) or data[key].size()>limit:return false
		var seen=0
		for item in data[key]:
			if !(item is Array) or item.size()!=(2 if sea else 5):return false
			if !(item[0] is int) or item[0]<0 or item[0]>=limit:return false
			if (seen & (1<<item[0]))!=0:return false
			seen|=(1<<item[0])
			if !(item[1] is int) or item[1]<0 or item[1]>2147483647:return false
			if tick>=0 and (item[1]>tick or tick-item[1]>=(SHY if sea else REST)):return false
			if sea:continue
			if !(item[2] is int) or item[2]<0 or item[2]>2:return false
			for i in [3,4]:
				if !(item[i] is Vector3) or !item[i].is_finite():return false
				if item[i].length_squared()<400. or item[i].length_squared()>3600.:return false
			if item[3].distance_squared_to(item[4])>484.:return false
	return true

func restore(data={}):
	if !is_valid(data,g.tick_count):return false
	for r in bays:
		r.start=NULL_TIME
		r.heard=-1
		r.begun=-INF
	passing=null
	due=-1.
	frights=0
	for r in roosts:
		r.start=NULL_TIME
		r.heard=NULL_TIME
	for item in data.get("air",[]):
		if item[0]<bays.size():bays[item[0]].start=item[1]
	for item in data.get("grove",[]):
		if item[0]>=roosts.size():continue
		var row=roosts[item[0]]
		row.start=item[1]
		row.heard=row.start
		row.cause=item[2]
		row.a=item[3]
		row.b=item[4]
		if row.cause!=0:frights=maxi(frights,row.start+FRIGHT)
	return true

# Start offshore, curve past the beach, then climb out over open sea. The
# differing envelopes make this a passage, not a tight orbit above a hut.
func seaway(route,t):
	var a=TAU*t/route.duration
	var coast=cos(a)
	var out=2.69+4.5*coast+.46*sin(3.*a+route.s*TAU)+10.6*pow(maxf(.0,coast),3.)
	var along=(8.1+route.s*1.49)*sin(a)-.77*sin(2.*a)
	return route.p+route.u*out+route.v*along*route.bent*route.long

func enter(group,slot,location,forward,bank,scale0,beat,effort,tuck,variety,visibility):
	var delta:Vector3=location-eye
	var depth=delta.dot(heading)
	if depth<2.6 or depth>64.:return 0
	# Keep the point of focus clear and taper out rather than flying
	# through the near plane or turning a close bird into a screen wipe.
	var off=delta.length_squared()-depth*depth
	if off>depth*depth*3.1:return 0
	var opacity=visibility*smoothstep(2.6,5.6,depth)*(1.-smoothstep(42.,64.,depth))
	if depth<range0-1.:
		opacity*=.23+.77*smoothstep(.03,1.27,off)
	if raptor_weight>.001:
		opacity*=1.-raptor_weight*(1.-smoothstep(6.25,43.,raptor.distance_squared_to(location)))
	if !look_back:opacity*=smoothstep(NEAR,NEAR+2.5,delta.length())
	if opacity<.012:return 0
	if opacity>.25:spots.append(["gull" if group==gull else "parrot",location])
	var up:Vector3=location.normalized()
	var z:Vector3=forward.normalized()
	var x=up.cross(z).normalized()
	if x.length_squared()<.95:return 0
	var body=Basis(x,z.cross(x).normalized(),z).rotated(z,-bank)
	group.set_instance_transform(slot,Transform3D(body.scaled(Vector3.ONE*scale0),location))
	group.set_instance_custom_data(slot,Color(beat,effort,tuck,variety))
	group.set_instance_color(slot,Color(1.,1.,1.,opacity))
	return 2 if (opacity>.64 and off<depth*depth*.18 and depth<32.) else 1

func coast_pass(route,clock):
	var local=clock+route.onset
	var age=fposmod(local,route.period) if look_back else clock-route.begun
	if age<.0 or age>route.duration+1.1+.6*route.many:return
	var pass_id=floori(local/route.period) if look_back else floori(route.begun)
	var jolt=clock-route.start*.025
	var panic=.0
	if !menu and jolt>=.0 and jolt<5.4:
		panic=smoothstep(.0,.91,jolt)*(1.-smoothstep(1.13,5.4,jolt))
	for j in route.count if look_back else route.many:
		var t=age-j*(.422+route.s*.115)
		if t<=.0 or t>=route.duration:continue
		var m=[.0,1.,-1.,1.9,-1.9][j]
		var seed0=route.s*TAU+2.331*j
		var mid=seaway(route,t)
		var behind=seaway(route,t-.13)
		var ahead=seaway(route,t+.13)
		var v=(ahead-behind)/(.26*route.metric)
		var accel=(ahead+behind-2.*mid)/(.0169*route.metric)
		var turn=clampf(-v.cross(accel)/maxf(1.,v.length())*.148,-.66,.66)
		var dir=v.normalized()
		var wind=Vector2.from_angle(.36+.24*sin(.095*clock)+.11*sin(.274*clock))
		var breeze=wind.dot(dir.orthogonal())
		var p=mid+dir.orthogonal()*route.metric*(m*(.76+.15*sin(t*.71+seed0))+.39*panic)
		var frame=w.frame(p)
		var a=.73*t+seed0*.32
		var base=3.4+.66*sin(a)+.21*cos(t*1.66+seed0)+.33*m
		var level=w.altitude(p)+1.62
		# Smooth maximum holds clearance over a newly raised beach.
		var gap=level-base
		var lift=base+.5*(gap+sqrt(gap*gap+.29))
		var beat=t*(16.93+.49*m)+seed0
		var burst=fposmod(t+seed0*.27,6.21+route.s*2.08)
		var strokes=smoothstep(.0,.3,burst)*(1.-smoothstep(.85,1.32,burst))
		var effort=.022+.73*maxf(strokes,panic)
		var alt=lift+route.rise+panic*(1.71+.21*m)-.026*effort*sin(beat-.4)
		var spot=frame.y*(w.R+alt)
		var pitch=.113*cos(a)-.078*sin(t*1.66+seed0)+.036*strokes+panic*(.43-.13*jolt)
		var forward=frame.x*dir.x+frame.z*dir.y+frame.y*pitch
		var bank=turn+.046*sin(t*1.57+seed0)+breeze*.14+panic*.118
		var visible=coastal*smoothstep(.0,1.37,t)*(1.-smoothstep(route.duration-1.49,route.duration,t))
		if visible<=.01:continue
		var size0=(1.03+.09*sin(seed0*2.77))*route.big
		var slot=gulls
		var shown=enter(gull,slot,spot,forward,bank,size0,fposmod(beat,TAU),effort,.0,route.s,visible)
		if shown==2:
			if !menu and g.state=="play" and route.heard!=pass_id:
				route.heard=pass_id
				song(p,true,route.id+pass_id*SEA)
		if shown:gulls+=1

# Cross the canopy between two actual trees, taking off from within
# the first crown and folding the wings as the feet meet the second.
func flush_point(row,t,side,phase):
	var a:Vector3=row.a
	var b:Vector3=row.b
	var right=a.cross(b).normalized()
	var f=lerpf(t,smoothstep(.0,1.,t),.53)
	var bend=sin(PI*t)
	var bow=sin(TAU*t+phase*.21)*.62+1.12*(row.s-.5)
	var offset=side*(.29+.59*bend)+bow*bend
	var panic=.51 if row.cause==2 else .0
	var peak=2.34+.87*row.s+panic+.37*side
	var h=lerpf(a.length(),b.length(),f)+bend*(peak+.44*cos(PI*t))
	var axis=a.lerp(b,f)+right*offset
	return axis.normalized()*h

func canopy(row,age):
	if age<=.0 or age>row.flight+.68:return
	for j in row.count:
		if parrots>=FLUSH*3:return
		var side=1. if j==1 else (-1. if j==2 else .0)
		var local=age-(.136+.083*row.s)*j
		var span=row.flight+.089*j
		var t=local/span
		if t<=.0 or t>=1.:continue
		var seed0=row.s*TAU+2.31*j
		var pos=flush_point(row,t,side,seed0)
		var lead=flush_point(row,minf(t+.014,1.),side,seed0)
		var tail=flush_point(row,maxf(t-.014,.0),side,seed0)
		var flight=lead-tail
		var wind=sin(PI*2.*t+row.s*.73)
		var bank=.31*wind+.11*sin(TAU*t+seed0*.26)
		var beat=local*(27.6+1.44*side)+seed0
		var glide=smoothstep(.24,.41,t)*(1.-smoothstep(.51,.68,t))
		var effort=.97-glide*(.64+.23*row.s)
		var tuck=1.-smoothstep(.0,.26,local)*smoothstep(.0,.31,span-local)
		var opacity=tropical*smoothstep(.0,.145,local)*smoothstep(.0,.18,span-local)
		if t>.55 and !available(row.end):
			# The destination tree fell during flight. Pull up beyond it
			# rather than alighting in newly emptied space.
			var escape=smoothstep(.55,1.,t)
			pos+=pos.normalized()*2.9*escape
			flight+=pos.normalized()*.17*escape
			opacity*=1.-smoothstep(.68,.995,t)
			tuck=.0
		var accent=(.086+.37*smoothstep(.78,.97,t))*flight.length()
		var normal=pos.normalized()
		var forward=flight+normal*accent
		pos-=normal*(.024*effort*sin(beat-.23))
		var size0=1.01+.083*sin(seed0)
		var variety=fraction(row.s+.618034*j)
		var shown=enter(parrot,parrots,pos,forward,bank,size0,fposmod(beat,TAU),effort,tuck,variety,opacity)
		if shown==2:
			if !menu and g.state=="play" and row.heard!=row.start:
				row.heard=row.start
				song(w.coords(pos),false,row.id+row.start*WOOD)
		if shown:parrots+=1

# --- when they come ---------------------------------------------------------------

func rests(a):due=before+luck.randf_range(a[0],a[1])

# Is this way through the air good to look at: in the picture, and never near the lens?
# `step` seconds from one point to the next, the last bird comes `tail` seconds after the first.
func good(way:Array,step0:float,tail:float)->bool:
	var seen=0
	var middle=0
	var size:Vector2=g.cam.get_viewport().get_visible_rect().size
	for p in way:
		if p.distance_to(eye)<NEAR+2.:return false
		if !g.cam.is_position_in_frustum(p) or p.distance_to(eye)>60.:continue
		seen+=int(p.distance_to(eye)<50.)
		var at:Vector2=g.cam.unproject_position(p)/size-Vector2(.5,.5)
		middle+=int(absf(at.x)<.23 and absf(at.y)<.23)
	return seen*4>=way.size() and (middle==0 or middle*step0+tail<=4.5)

func visit(clock):
	if passing!=null:
		if clock-passing.begun<=passing.duration+1.1+.6*passing.many:return
		passing=null
		rests(CALM)
		if !menu:calm(g.tick_count)
		return
	if clock<due:return
	due=clock+6. # nothing suits: look again soon
	if range0>46. or roosts.any(func(r):return clock-r.start*.025<8. and !menu):return
	var eyes=w.coords(eye-eye.normalized()*.01) if menu else g.centre
	var far=900. if menu else 1000.
	if luck.randf()<.38 and tropical>.3 or coastal<=.3:
		if tropical<=.3:return
		for row in shuffled(roosts):
			if row.p.distance_squared_to(eyes)>far or !available(row.source) or !available(row.end):continue
			if !good(range(9).map(func(k):return flush_point(row,k/8.,.0,row.s*TAU)),row.flight/8.,.0):continue
			if menu:row.shown=clock
			elif !launch(row,0):continue
			rests(CALM)
			return
		return
	for route in shuffled(bays):
		if route.p.distance_squared_to(eyes)>far:continue
		route.bent=1. if luck.randf()<.5 else -1.
		route.long=luck.randf_range(.72,1.45)
		route.rise=luck.randf_range(-.3,3.2)
		route.many=[1,1,2,2,3,3,4,5][luck.randi()%8]
		var way=[]
		for k in range(1,33):
			var p=seaway(route,route.duration*k/33.)
			way.append(w.spot(p,maxf(3.4,w.altitude(p)+1.9)+route.rise))
		if !good(way,route.duration/33.,.5*(route.many-1)):continue
		route.big=luck.randf_range(.88,1.14)
		route.begun=clock
		route.start=NULL_TIME
		passing=route
		return

func shuffled(list:Array)->Array:
	var out=list.duplicate()
	for i in range(out.size()-1,0,-1):
		var j=luck.randi()%(i+1)
		var o=out[i]
		out[i]=out[j]
		out[j]=o
	return out

func song(p,sea,token):
	if g.booting or (g.archive and g.archive.restoring):return
	if g.mixbus and g.mixbus.has_method("bird_pass"):g.mixbus.bird_pass(p,sea,token)

func render():
	menu=g.front
	eye=g.cam.global_position
	heading=-g.cam.global_basis.z
	range0=18. if menu else g.distance
	ambient=g.flytime if menu else (g.tick_count*.025+minf(.025,g.step_bank))
	if g.state=="won" or g.state=="lost":ambient=g.tick_count*.025+g.final_t
	raptor_weight=.0
	if g.omens and !menu:
		for field in g.omens.fields:
			if field.kind!="osprey":continue
			raptor=w.spot(field.q,field.h)
			raptor_weight=smoothstep(.0,22.,field.age)*smoothstep(.0,29.,field.life-field.age)
			break
	var climate=g.climate.state
	var lens=1.-smoothstep(32.,53.,range0)
	var night=1.-smoothstep(.12,.77,climate.x)
	var storm=1.-smoothstep(.21,.89,climate.w)
	coastal=lens*night*storm*(1.-.25*climate.z)
	tropical=lens*night*storm*(1.-smoothstep(.14,.66,climate.z))
	if !w.match_map.is_empty() and w.match_map.look!="tropic":tropical=.0
	gulls=0
	parrots=0
	spots.clear()
	# A scene after the battle keeps the gulls it was made with.
	if look_back!=(g.cinema!=null and g.cinema.on_stage()):
		look_back=!look_back
		passing=null
		for route in bays:
			route.begun=-INF
			route.bent=1.
			route.long=1.
			route.rise=.0
			route.big=1.
	if ambient<before or ambient>before+20.:
		passing=null
		for route in bays:route.begun=-INF
		for row in roosts:row.shown=-INF
		before=ambient
		rests([8.,24.] if menu else FIRST)
	before=ambient
	if elsewhere():
		if gull.visible_instance_count:gull.visible_instance_count=0
		if parrot.visible_instance_count:parrot.visible_instance_count=0
		return
	if !look_back and (menu or g.state=="play"):visit(ambient)
	if coastal>.012:
		for route in bays:
			if w.up(route.p).dot(eye)<w.R-17.:continue
			coast_pass(route,ambient)
	if tropical>.012:
		for row in roosts:
			if menu:
				if !available(row.source) or !available(row.end):continue
				canopy(row,ambient-row.shown)
			else:
				canopy(row,ambient-row.start*.025)
	if gull.visible_instance_count!=gulls:gull.visible_instance_count=gulls
	if parrot.visible_instance_count!=parrots:parrot.visible_instance_count=parrots

# Hidden inspection hook. Reports rendered poses without advancing the
# match clock, invoking weather, triggering a call or changing the shot.
func probe():
	var poses=[]
	for group in [gull,parrot]:
		var family=[]
		for j in group.visible_instance_count:
			family.append([group.get_instance_transform(j),group.get_instance_custom_data(j)])
		poses.append(family)
	return {"bays":bays.size(),"roosts":roosts.size(),"gulls":gulls,
		"parrots":parrots,"poses":poses,"state":snapshot()}
