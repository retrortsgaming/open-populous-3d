extends Node3D

# Birds over the shared maps and fish in their water. For the eye only: nothing here
# is asked by a rule, nothing touches the ground, the props or the dice of the match.
# Places are found on the land of one tribe and turned with the map, so everybody has
# the same. Crabs and leaping fish are in tidepools.gd, wolves in net/shared_wolves.gd,
# corals in net/shared_reef.gd. When birds come, how many and on which way is decided in
# net/shared_flights.gd: one flock at a time, and most of the time none.
const Maps=preload("res://net/shared_maps.gd")
const Reef=preload("res://net/shared_reef.gd")
const Bird=preload("res://flight_feather.gd")
const Flights=preload("res://net/shared_flights.gd")
const PLUMAGE=preload("res://shared_birds.gdshader")
const SCHOOL=preload("res://fish_school.gdshader")
# size, dress and how much of it, where they sit, metres a second, how loose, soaring
const KINDS={
	"gull":{"size":1.12,"sit":"sand","pace":3.3,"loose":1.1,"beat":14.},
	"parrot":{"macaw":true,"size":1.22,"sit":"tree","pace":3.9,"loose":.8,"beat":25.},
	"raven":{"size":1.08,"coat":Color(.075,.08,.105),"dyed":.94,"sit":"tree","pace":3.1,"loose":1.,"beat":13.},
	"crow":{"size":1.0,"coat":Color(.13,.12,.13),"dyed":.92,"sit":"ground","pace":3.3,"loose":1.1,"beat":15.},
	"lark":{"size":.62,"coat":Color(.62,.42,.24),"dyed":.80,"sit":"ground","pace":4.4,"loose":1.25,"beat":27.},
	"dove":{"size":.80,"coat":Color(.80,.83,.92),"dyed":.75,"sit":"tree","pace":3.9,"loose":.9,"beat":21.},
	"eagle":{"size":2.0,"coat":Color(.36,.22,.12),"dyed":.86,"sit":"","pace":2.5,"loose":.3,"beat":7.,"soar":1.}}
# flocks  [kind, place, how many for each tribe, most birds, how wide the place, how high]
#         the kinds of the map and the places where a few of them may sit down
# fish    schools for each tribe, bright: how many of them are colourful reef fish
const TABLE={
	"twin_valleys":{"flocks":[["dove","wood",2,7,5.,4.6],["gull","coast",1,6,5.,4.2],["eagle","peak",1,2,7.,8.]],"fish":7},
	"moon_lake":{"flocks":[["raven","wood",2,7,5.,5.],["gull","coast",1,6,5.4,4.2]],"fish":6},
	"long_caravan":{"flocks":[["lark","plain",2,14,4.6,3.6],["eagle","peak",1,3,7.,8.],["gull","coast",1,6,5.,4.2]],"fish":6,"bright":2},
	"two_shores":{"flocks":[["gull","coast",3,9,5.6,4.2],["crow","wood",1,6,4.6,4.6]],"fish":9,"bright":2},
	"three_peaks":{"flocks":[["raven","wood",2,7,5.,5.4],["eagle","peak",1,2,7.,9.]],"fish":5},
	"fire_mountain":{"flocks":[["raven","wood",2,8,5.,5.],["crow","coast",1,8,5.,4.2]],"fish":5},
	"coral_ring":{"flocks":[["gull","coast",3,8,5.4,4.2],["parrot","wood",2,7,4.4,4.6]],"fish":14,"bright":8},
	"dry_wells":{"flocks":[["crow","ground",2,8,4.6,4.4],["eagle","peak",1,3,7.,8.],["gull","coast",1,6,5.,4.2]],"fish":6,"bright":3},
	"three_rivers":{"flocks":[["dove","wood",2,8,5.,4.8],["lark","plain",1,14,4.6,3.6],["gull","coast",1,6,5.,4.2]],"fish":7},
	"the_wheel":{"flocks":[["gull","coast",2,7,5.,4.2],["crow","wood",1,7,4.6,4.6]],"fish":6},
	"white_pass":{"flocks":[["raven","wood",2,8,5.,5.2],["eagle","peak",1,2,7.,9.]],"fish":3},
	"red_river":{"flocks":[["crow","wood",2,8,5.,4.8],["gull","coast",1,6,5.,4.2]],"fish":5},
	"great_plain":{"flocks":[["lark","plain",2,16,5.,3.6],["crow","plain",1,8,5.,4.4],["eagle","peak",1,2,7.,8.]],"fish":4},
	"trade_winds":{"flocks":[["gull","coast",3,7,5.4,4.2],["parrot","wood",1,7,4.4,4.6]],"fish":10,"bright":6}}
static var birds={}     # the two bodies, with simpler ones for further away
static var shoal=[]
var g
var w
var reef
var flocks=[]
var sky                 # when they come (net/shared_flights.gd)
var paints={}
var water
var schools=[]
var before=-1.

func _init(game):
	g=game
	w=g.world
	name="SharedFauna"
	var id:String=w.match_map.id
	g.board.add_child(self)
	if Reef.grows(id):reef=Reef.new(g)
	if !TABLE.has(id):return
	var plan=TABLE[id]
	for row in plan.flocks:gather(row)
	if !flocks.is_empty():sky=Flights.new(self)
	swim(plan)

static func dice(i:int,k:int)->float:return Reef.dice(i,k)
static func seen()->bool:return DisplayServer.get_name()!="headless"

# --- places ---------------------------------------------------------------------

# Points on the land of the first tribe that are good for this, the first one near its
# hearth so that everybody meets them soon, the others as far apart as they can be.
func places(what:String,many:int)->Array:
	var m=w.match_map
	var way:Array=Maps.TURNS[m.turn][0]
	var home=Vector2(m.home[0],m.home[1])
	var list=[]
	if what=="wood":
		for o in w.props:
			if o.small:break
			if o.kind!=w.trees and o.kind!=w.oak or o.size<.6:continue
			var fold=Maps.fold(m,o.p)
			if fold[2]==0 and fold[1]>3.:list.append(fold[0])
	elif what=="peak":
		for r in m.hill:list.append(Vector2(r[0],r[1]))
		for r in m.ridge:list.append(Vector2(r[0]+r[2],r[1]+r[3])*.5)
		if list.is_empty():list.append(home*.6)
	else:
		for y in range(-24,25):
			for x in range(-34,35):
				var q=Vector2(x,y)*2.
				if absf(q.x)>m.shore:continue
				var fold=Maps.fold(m,q)
				if fold[2]!=0 and m.turn=="mirror" or fold[0].distance_to(q)>.01 and m.turn!="three":continue
				q=fold[0]
				if fold[1]<2.5:continue
				var h=w.altitude(Maps.turn(way,q))
				if what=="coast":
					if h<.12 or h>.5:continue
					var wet=0
					for k in 8:wet+=int(w.altitude(Maps.turn(way,q+Vector2.from_angle(k*TAU/8.)*3.))<-.3)
					if wet<2:continue
				elif h<.6 or h>2. or what=="plain" and Maps.open_ground(m,q)<.6 and !m.plain.is_empty():continue
				elif q.distance_to(home)<9.:continue
				list.append(q)
	var got=[]
	while got.size()<many and !list.is_empty():
		var best=null
		var most=-INF
		for q in list:
			var far=INF
			for p in got:far=minf(far,p.distance_to(q))
			var score=-absf(q.distance_to(home)-14.) if got.is_empty() else minf(far,26.)-.12*q.distance_to(home)
			if score>most:
				most=score
				best=q
		if !got.is_empty() and got.any(func(p):return p.distance_to(best)<8.):break
		got.append(best)
	return got

func gather(row:Array):
	var m=w.match_map
	var kind:Dictionary=KINDS[row[0]]
	for q in places(row[1],row[2]):
		for way in Maps.TURNS[m.turn]:
			var at=Maps.turn(way,q)
			var n=flocks.size()
			var top=.0
			for k in 12:top=maxf(top,w.altitude(at+Vector2.from_angle(k*TAU/12.)*row[4]))
			top=maxf(top,w.altitude(at))
			var sit=seats(kind.sit,at,int(row[3]),n)
			var f={"kind":row[0],"p":at,"wide":row[4],"high":top+row[5],"count":int(row[3]),"seats":sit,"way":1.}
			flocks.append(f)
			if seen():paint_flock(f,kind,n)

# Where each of them comes down: [place in the world, tree or null], or null.
func seats(what:String,p:Vector2,many:int,n:int)->Array:
	var out=[]
	if what=="tree":
		var near=[]
		for o in w.props:
			if o.small:break
			if (o.kind==w.trees or o.kind==w.oak) and o.has("view_pose") and o.p.distance_squared_to(p)<64. and o.size>.5:near.append(o)
		near.sort_custom(func(a,b):return a.p.distance_squared_to(p)<b.p.distance_squared_to(p))
		for i in many:
			if near.is_empty():
				out.append(null)
				continue
			var o=near[i%near.size()]
			var box:AABB=g.sight.bounds[o.kind] if g.sight and g.sight.bounds.has(o.kind) else AABB(Vector3(-.5,.0,-.5),Vector3(1.,2.,1.))
			var q=box.get_center()
			q.y=box.position.y+box.size.y*(.90 if i<near.size() else .80)
			q+=Vector3(dice(n*31+i,5)-.5,.0,dice(n*31+i,6)-.5)*box.size*(.10 if i<near.size() else .34)
			out.append([o.view_pose*q,o])
	elif what!="":
		for i in many*6:
			if out.size()>=many:break
			var q=p+Vector2.from_angle(TAU*dice(n*17+i,7))*(.5+2.6*sqrt(dice(n*17+i,8)))
			var h=w.altitude(q)
			if h<.09 or Maps.slope(w,q)>.6 or out.any(func(s):return s[1]==null and s[2].distance_to(q)<.42):continue
			out.append([w.spot(q,.05),null,q])
	while out.size()<many:out.append(null)
	return out

# --- the picture ------------------------------------------------------------------

func body(macaw:bool)->Mesh:
	if !birds.has(macaw):
		var maker=ImporterMesh.new()
		var arrays=Bird.new().assemble(macaw).surface_get_arrays(0)
		# One part after the other: wings, feet, tail, body.
		var rows=[[],[],[],[]]
		var idx=arrays[Mesh.ARRAY_INDEX]
		for i in range(0,idx.size(),3):rows[clampi(roundi(arrays[Mesh.ARRAY_TEX_UV][idx[i]].y),0,3)].append_array([idx[i],idx[i+1],idx[i+2]])
		arrays[Mesh.ARRAY_INDEX]=PackedInt32Array(rows[1]+rows[3]+rows[2]+rows[0])
		maker.add_surface(Mesh.PRIMITIVE_TRIANGLES,arrays)
		maker.generate_lods(60.,-1.,[])
		birds[macaw]=maker.get_mesh()
	return birds[macaw]

func paint_flock(f:Dictionary,kind:Dictionary,n:int):
	if !paints.has(f.kind):
		var m=ShaderMaterial.new()
		m.shader=PLUMAGE
		m.set_shader_parameter("macaw",kind.get("macaw",false))
		m.set_shader_parameter("beat",kind.beat)
		var c:Color=kind.get("coat",Color.WHITE)
		m.set_shader_parameter("coat",Vector3(c.r,c.g,c.b))
		m.set_shader_parameter("dyed",kind.get("dyed",.0))
		paints[f.kind]=m
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=body(kind.get("macaw",false))
	mm.instance_count=f.count
	var up:Vector3=w.up(f.p)
	for i in f.count:
		var s=f.seats[i]
		var at:Vector3=s[0] if s else up*(w.R+f.high)
		var b:Basis=w.frame(w.coords(at))
		var size:float=kind.size*lerpf(.90,1.10,dice(n*13+i,9))
		mm.set_instance_transform(i,Transform3D(b.rotated(b.y,TAU*dice(n*13+i,10)).scaled(Vector3.ONE*size),at))
		mm.set_instance_custom_data(i,Color(dice(n*13+i,11),dice(n*13+i,12),1. if s else .0,dice(n*13+i,13)))
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.material_override=paints[f.kind]
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var middle=up*(w.R+f.high)
	var r=Vector3.ONE*(f.wide*1.8+f.high*.5+3.)
	node.custom_aabb=AABB(middle-r,r*2.)
	add_child(node)
	node.set_instance_shader_parameter("ring",Vector4(middle.x-up.x*f.high,middle.y-up.y*f.high,middle.z-up.z*f.high,f.wide))
	node.set_instance_shader_parameter("habit",Vector4(f.way,kind.pace,kind.loose,kind.get("soar",.0)))
	node.visible=false
	f.node=node
	f.mm=mm

# A blow or a spell: birds that sit round it take off.
func impact(p:Vector2,far:float):
	if sky:sky.impact(p,far)

func render():
	if !seen():return
	var t:float=g.elapsed+clampf(g.step_bank,.0,.024999)
	if reef:reef.render(t)
	if t==before:return
	before=t
	if sky:sky.step(t)
	if water:
		g.water.upload(water,t)
		water.set_shader_parameter("field",w.tex)
		water.set_shader_parameter("climate",g.climate.state)

# --- fish -------------------------------------------------------------------------

func swim(plan:Dictionary):
	var m=w.match_map
	var way:Array=Maps.TURNS[m.turn][0]
	var got=[]
	for i in 5000:
		if got.size()>=plan.fish:break
		var fold=Maps.fold(m,Vector2(dice(i,21)*2.-1.,dice(i,22)*2.-1.)*Vector2(minf(m.shore,70.),50.))
		var q:Vector2=fold[0]
		if fold[1]<3.:continue
		var wide=1.5+1.1*dice(i,23)
		var h=w.altitude(Maps.turn(way,q))
		if h>-.35 or h<-1.7 and i<3500 or got.any(func(o):return o[0].distance_to(q)<7.):continue
		var clear=true
		for k in 8:clear=clear and w.altitude(Maps.turn(way,q+Vector2.from_angle(k*TAU/8.)*(wide+1.1)))<-.25
		if clear:got.append([q,wide,dice(i,24)])
	for o in got:
		for turned in Maps.TURNS[m.turn]:schools.append([Maps.turn(turned,o[0]),o[1],o[2],schools.size()/Maps.TURNS[m.turn].size()<plan.get("bright",0)])
	if schools.is_empty() or !seen():return
	if shoal.is_empty():shoal=[school(false),school(true)]
	water=ShaderMaterial.new()
	water.shader=SCHOOL
	for bright in [false,true]:
		var list=schools.filter(func(s):return s[3]==bright)
		if list.is_empty():continue
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.mesh=shoal[int(bright)]
		mm.instance_count=list.size()
		for i in list.size():
			var s=list[i]
			mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,w.up(s[0])*w.R))
			mm.set_instance_custom_data(i,Color(s[2],s[1],.48 if bright else .74,.0))
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.material_override=water
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=5.
		add_child(node)

# One school as a single flat mesh: slim bodies with a forked tail.
func school(bright:bool)->Mesh:
	var pos=PackedVector3Array()
	var ink=PackedColorArray()
	var uv=PackedVector2Array()
	var own=PackedVector2Array()
	var idx=PackedInt32Array()
	const RIBS=[[.25,.0],[.17,.055],[.05,.082],[-.09,.060],[-.21,.018],[-.33,.095]]
	var dyes=[Color("ffc21a"),Color("ff7a22"),Color("ffd84a"),Color("ff4f6e"),Color("fff0c8")]
	for i in 20 if bright else 30:
		var place=Vector2((dice(i,31)-.5)*2.3,(dice(i,32)-.5)*1.05)
		var c:Color=(dyes[i%5].srgb_to_linear() if bright else Color(.004,.050,.075))
		c.a=.80 if bright else .50
		var start=pos.size()
		for r in RIBS:
			for side in [-1.,.0,1.]:
				var x=r[0] if r[0]>-.3 or side!=.0 else -.25
				pos.append(Vector3(x,.0,r[1]*side))
				ink.append(c)
				uv.append(Vector2(side,.0))
				own.append(place)
		for k in RIBS.size()-1:
			for j in 2:
				var a=start+k*3+j
				idx.append_array(PackedInt32Array([a,a+1,a+4,a,a+4,a+3]))
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_COLOR]=ink
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=own
	arrays[Mesh.ARRAY_INDEX]=idx
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
