extends "res://story_props.gd"

# Mission 5, The Far Shore. Where its things lie, and what they look like:
# the wrong boat on the rocks, the coat on the hill, two hulls at Crown, the
# lamp and the cutter. The mast on the way home is drawn by sky_lanterns.gd. Rules live in kinds/landfall, haul, coat,
# burning, carry and homeward. Nothing here is a unit and nothing here
# decides anything: every pose is a function of the saved mission state.
const Looks=preload("res://looks.gd")
const STRIPE_WRONG=Color("3f8a4d")
const STRIPE_OURS=Color("3d6fae")
const MAST=2.5

# --- places. Pure geography, the same after every load. ----------------------
static var known={}
static var late={}   # the same for a save whose land has already been changed

static func spot(v,key):
	var w=v.w
	var tag=[v.g.map_seed,key]
	if known.has(tag):return known[tag]
	if !w.edits.is_empty() and late.has(tag):return late[tag]
	var p
	match key:
		"wreck":p=_wreck(w)
		"grave":p=_grave(w,[spot(v,"hull_own"),spot(v,"hull_men")])
		"hull_own":p=_hull(w,key,w.CROWN+Vector2(-5,3),5.)
		"hull_men":p=_hull(w,key,w.CROWN+Vector2(6,-4),6.4)
		"pim":p=_ground(w,w.profile.cove-w.profile.cove.direction_to(w.profile.landing)*1.2,w.BASE)
		_:p=w.REACH
	if w.edits.is_empty():known[tag]=p
	else:late[tag]=p
	return p

# Which way a burning hull lies: her length on the chart.
const YAW={"hull_own":.6,"hull_men":2.4}
static func keel(key):return Vector2.from_angle(-YAW[key])

# Rise per metre under something r wide. Nothing we put down hangs on a bank.
static func _tilt(w,p,r):
	return Vector2(w.altitude(p+Vector2(r,0))-w.altitude(p-Vector2(r,0)),w.altitude(p+Vector2(0,r))-w.altitude(p-Vector2(0,r))).length()/(2.*r)

# How far the ground falls away or climbs anywhere under her, bow to stern.
static func _drop(w,q,axis):
	var most=0.
	for along in [-2.1,-1.6,-1.1,-.5,.5,1.1,1.6,2.1]:
		for side in [-.6,0.,.6]:most=maxf(most,absf(w.altitude(q+axis*along+axis.orthogonal()*side)-w.altitude(q)))
	return most

# Level open ground near `want`, long enough for a hull, with no trees over
# her and none in front of her: this fire has to be seen from Crown.
static func _hull(w,key,want,least):
	var best=null
	var merit=-INF
	var axis=keel(key)
	for r in 14:
		for i in 16:
			var q=want+Vector2.from_angle(TAU*i/16.)*r*.6
			if q.distance_to(w.CROWN)<least or !w.passable(q) or !w.reachable(w.CROWN,q) or !_clear(w,q,1.7):continue
			var value=(q-want).y*.2-r*.3-4.*_crowded(w,q,1.7)
			for along in [-1.2,0.,1.2]:value-=2.2*_crowded(w,q+axis*along+Vector2(0,1.5),.8)
			value-=1.5*absf(w.altitude(q+axis*1.4)-w.altitude(q-axis*1.4))
			value-=45.*maxf(0.,maxf(_tilt(w,q,.4),_tilt(w,q,.9))-.12)
			value-=30.*maxf(0.,_drop(w,q,axis)-.12)
			for side in [-1.4,1.4]:
				if !w.passable(q+axis*side):value-=2.
			if value>merit:
				merit=value
				best=q
	if best!=null and OS.is_debug_build():print("HULL ",key," ",best," drop ",snappedf(_drop(w,best,axis),.01)," tilt ",snappedf(_tilt(w,best,.9),.01))
	return best if best!=null else _ground(w,want,w.CROWN)

# Where eight people stand to pull her: four pairs along one line that runs up
# the beach at a slant, so nobody has to look at the rope end on. "end" says
# which end of her it is made fast to.
static func rope(v):
	var tag=[v.g.map_seed,"rope"]
	if known.has(tag):return known[tag]
	if !v.w.edits.is_empty() and late.has(tag):return late[tag]
	var w=v.w
	var p=spot(v,"wreck")
	var sea=w.REACH.direction_to(p)
	var axis=Vector2.from_angle(sea.angle()-PI*.5-.3)
	var best=null
	var merit=-INF
	for end in [-1.,1.]:
		var at=p-sea*.7-axis*end*.85
		var dir=(p+sea*1.9+axis*end*1.28).direction_to(at)
		var row={"at":at,"dir":dir,"end":end,"spots":[]}
		var value=0.
		for k in 4:
			for side in [-1.,1.]:
				var q=at+dir*(-1.2+.75*k)+dir.orthogonal()*side*.3
				row.spots.append(q)
				value+=1. if w.passable(q) else -1.
				value-=.5*_crowded(w,q,.4)
		if value>merit:
			merit=value
			best=row
	if w.edits.is_empty():known[tag]=best
	else:late[tag]=best
	return best

static func _ground(w,p,from):
	for r in 9:
		for i in 16:
			var q=p+Vector2.from_angle(TAU*i/16.)*r*.6
			if w.passable(q) and w.reachable(from,q) and _clear(w,q,1.7):return q
	var q=w.nearest(p,10)
	return q if q!=null else p

static func _clear(w,p,r):
	return w.occupied.all(func(b):return b[0].distance_to(p)>b[1]+r)

# Trees and boulders standing in a circle. Felled ones count too, so a save
# finds the same place again.
static func _crowded(w,p,r):
	var n=0.
	for o in w.props:
		if o.small:continue
		var gap=o.p.distance_to(p)-r-.3*o.size
		if gap<0.:n+=minf(1.,.4-gap)
	return n

# A strip of low beach away from the landing with the sea right behind it. A
# cliff edge has sea behind it too, but nobody can see a boat under one, and
# a beach on the far side of the island hides her behind its own palms.
static func _wreck(w):
	var best=null
	var merit=-INF
	for i in 48:
		var dir=Vector2.from_angle(TAU*i/48.)
		for r in [6.,7.,8.,9.,10.,11.,12.,13.]:
			var p=w.REACH+dir*r
			if !w.passable(p) or p.distance_to(w.profile.landing)<5.6:continue
			if !w.reachable(w.REACH,p) or !_clear(w,p,2.):continue
			var room=0
			for k in 12:
				if w.passable(p+Vector2.from_angle(TAU*k/12.)*2.4):room+=1
			var sea=0
			for k in 5:
				if w.altitude(p+dir*(2.2+k))<-.02:sea+=1
			if room<7 or sea<2:continue
			var value=room*1.+sea*1.3-r*.45+dir.y*3.5
			value-=8.*maxf(0.,w.altitude(p)-.45)+7.*maxf(0.,w.altitude(p+dir*1.3)-.22)
			value-=_crowded(w,p,1.9)+1.2*_crowded(w,p+dir*1.6,1.3)
			value-=40.*maxf(0.,maxf(_tilt(w,p,.4),_tilt(w,p,.9))-.16)
			if value>merit:
				merit=value
				best=p
	return best if best!=null else _ground(w,w.REACH+Vector2(5,5),w.REACH)

# The highest quiet ground a short climb from Crown.
static func _grave(w,hulls):
	var best=null
	var merit=-INF
	for i in 32:
		for r in [10.,11.5,13.]:
			var p=w.CROWN+Vector2.from_angle(TAU*i/32.)*r
			if !w.passable(p) or !w.reachable(w.CROWN,p) or !_clear(w,p,1.6):continue
			if hulls.any(func(q):return p.distance_to(q)<5.5):continue
			# Out of sight of the red village, and no long way round.
			if p.distance_to(w.RED)<17.:continue
			var road=0.
			var last=p
			for q in w.path(p,w.CROWN):
				road+=last.distance_to(q)
				last=q
			if road>r*1.7:continue
			var value=w.altitude(p)*3.-absf(r-11.5)*.3-4.*_crowded(w,p,1.1)-14.*maxf(0.,maxf(_tilt(w,p,.4),_tilt(w,p,.8))-.14)
			if value>merit:
				merit=value
				best=p
	return best if best!=null else _ground(w,w.CROWN+Vector2(0,7),w.CROWN)

# A place on the road behind the mast where the low ground can go under, with
# nobody near it and nobody of ours left beyond it.
static func behind(v,p):
	var w=v.w
	var road=w.path(p,w.CROWN)
	var gone=0.
	var last=p
	for q0 in road:
		var steps=ceili(last.distance_to(q0)/.5)
		for j in range(1,steps+1):
			var q=last.lerp(q0,float(j)/steps)
			gone+=last.distance_to(q0)/steps
			if gone<8.5 or gone>19.:continue
			if w.altitude(q)>1.5 or !_clear(w,q,3.2):continue
			if v.g.units.any(func(u):return u.hp>.0 and u.p.distance_to(q)<6.):continue
			return q
		last=q0
	return null

# Wind on a pursuer's sail is allowed in open water, but only there.
static func prey(g,p):
	var m=g.mission
	if !(m is Object) or !m.has_method("scene_job") or m.index!=4:return false
	var j=m.scene_job()
	return j!=null and j.has_method("cutter_near") and j.cutter_near(p,6.)

# --- pictures -----------------------------------------------------------------
var things={}
var tiny={}

func on():return DisplayServer.get_name()!="headless"
func at(id):return v.route.find(id)

func _paint(color,rough=.86):
	var key=str(color)+str(rough)
	if !tiny.has(key):
		var m=StandardMaterial3D.new()
		m.albedo_color=color
		m.roughness=rough
		tiny[key]=preload("res://land_coat.gd").over(m)
	return tiny[key]

func _part(parent,mesh,color,p,turn=Vector3.ZERO):
	var n=MeshInstance3D.new()
	n.mesh=mesh
	n.material_override=_paint(color)
	n.position=p
	n.rotation=turn
	parent.add_child(n)
	return n

func _rod(r0,r1,h,sides=9):
	var m=CylinderMesh.new()
	m.top_radius=r0
	m.bottom_radius=r1
	m.height=h
	m.radial_segments=sides
	m.rings=1
	return m

# The mast of their first boat. Its blue ring has been out in the weather too.
func _worn(art):
	Art.weather(g,art,"hollow_mast")
	g.climate.materials.snow_hollow_mast.set_shader_parameter("worn",1.)
	return art

func _node(id):
	var n=Node3D.new()
	n.name="Shore_"+id
	g.board.add_child(n)
	things[id]=n
	return n

# A fishing boat that is only planks by now: wreck_hull.glb, which is the skiff
# without mast, sail and rail. What is left of her paint tells whose she was.
# meta "planks" is her material; burn there chars her and eats the upper strakes.
func _hulk(id,stripe):
	var root=_node(id)
	var art=g.asset("wreck_hull")
	root.add_child(art)
	art.scale=HULL*1.12
	art.position.y=.552*art.scale.y
	var paint=ShaderMaterial.new()
	paint.shader=preload("res://story_hull.gdshader")
	paint.set_shader_parameter("map",art.get_child(0).get_active_material(0).albedo_texture)
	var old=stripe.srgb_to_linear()
	paint.set_shader_parameter("paint",Vector3(old.r,old.g,old.b))
	art.get_child(0).material_override=paint
	root.set_meta("planks",paint)
	return root

func _place(node,p,yaw,lean=0.,sink=0.,roll=0.):
	var b=w.frame(p)
	b=b.rotated(b.y,yaw)
	if roll!=0.:b=b.rotated(b.x.normalized(),roll)
	if lean!=0.:b=b.rotated(b.z.normalized(),lean)
	# In the shallows a hull floats, it doesn't lie on the sea bed.
	node.transform=Transform3D(b,w.up(p)*(w.R+maxf(w.altitude(p),-.02)-sink))

func _wrong_boat():
	if v.state.phase<at("v5b"):return
	if !things.has("wreck"):_hulk("wreck",STRIPE_WRONG)
	var p=spot(v,"wreck")
	var sea=w.REACH.direction_to(p)
	var k=0.
	if v.state.phase>at("v5j"):k=1.
	elif v.page()=="v5j":k=v.scene_job().ratio() if v.scene_job() else 0.
	# Off the rocks a hand's breadth at a time. She turns over only at the end.
	var shake=.0
	if v.page()=="v5j" and v.scene_job() and v.scene_job().working():shake=.012*sin(g.elapsed*13.)
	var spotted=p+sea*lerpf(2.6,1.2,smoothstep(0.,1.,k))
	# Broadside to the beach, so her stripe is what we look at.
	_place(things.wreck,spotted,-sea.angle()+PI*.5+.3,.12*(1.-k)+shake,.12*(1.-k),lerpf(-.95,.42,smoothstep(.86,1.,k)))
	_rope(spotted,Vector2.from_angle(sea.angle()-PI*.5-.3),v.page()=="v5j",shake!=0.)

# From her stern, down in a slack curve to the first pair of hands, through
# all four pairs and a loose end behind the last. It tightens while they pull.
func _rope(q,axis,show0,taut):
	if !things.has("rope"):
		var made=_node("rope")
		for i in 8:_part(made,_rod(.034,.034,1.,6),Color("dcc48c"),Vector3.ZERO)
	var n=things.rope
	n.visible=show0
	if !show0:return
	var line=rope(v)
	var tie=w.spot(q+axis*line.end*1.28,.46)
	var first=w.spot(line.at-line.dir*1.3,.29)
	var last=w.spot(line.at+line.dir*1.35,.29)
	var up0=w.up(q)
	slack=lerpf(slack,.05 if taut else .3,.06)
	var pts=[]
	for i in 5:pts.append(tie.lerp(first,i/4.)-up0*slack*4.*(i/4.)*(1.-i/4.))
	for i in range(1,4):pts.append(first.lerp(last,i/3.)-up0*.035*(i%2))
	pts.append(w.spot(line.at+line.dir*1.95,.03))
	for i in 8:_pole(n.get_child(i),pts[i],pts[i+1])

var slack=.3
func _pole(n,a,b):
	var y=(b-a)
	var l=maxf(.05,y.length())
	y/=l
	var x=y.cross(a.normalized()).normalized()
	n.transform=Transform3D(Basis(x,y*l,x.cross(y)),(a+b)*.5)

# The grave, a little longer than the man it is for, laid on the slope as it
# is there: every point of the model rides on the ground under it, and its rim
# goes into the turf.
const GRAVE=1.5
func _drape(n):
	var place=n.transform
	var back=place.affine_inverse()
	var rows=[]
	for j in 7:
		for i in 9:
			var q=w.spot(w.coords(place*Vector3((i-4)*.2,0.,(j-3)*.2)))
			rows.append((back*q).y)
	# A house built elsewhere counts as a change of land as well.
	var old=n.get_meta("rows",[])
	if !old.is_empty() and range(63).all(func(i):return absf(old[i]-rows[i])<.012):return
	n.set_meta("rows",rows)
	var part=n.get_meta("bed")
	var k=part.get_parent().scale.x
	var data=n.get_meta("plain").duplicate(true)
	var spots=data[Mesh.ARRAY_VERTEX]
	for i in spots.size():
		var q=spots[i]
		var x=clampf(q.x*k/.2+4.,0.,7.999)
		var z=clampf(q.z*k/.2+3.,0.,5.999)
		var a=int(x)+9*int(z)
		var y=lerpf(lerpf(rows[a],rows[a+1],x-int(x)),lerpf(rows[a+9],rows[a+10],x-int(x)),z-int(z))
		var rim=smoothstep(.74,1.,Vector2(q.x/1.2,q.z/.806).length())
		spots[i].y=q.y*(1.-.55*rim)-.16*rim+y/k
	data[Mesh.ARRAY_VERTEX]=spots
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	part.mesh=mesh

func _coat():
	# Laid out on the first picture of the mission, shown when we get there:
	# fitting it to the hill is work for a quiet moment.
	if !things.has("coat"):
		var n=_node("coat")
		var art=Kit.model(g,"coat_grave",0,GRAVE,-.05)
		n.add_child(art)
		var part=art.get_child(0)
		if !g.climate.materials.has("coat_grave"):
			var paint=ShaderMaterial.new()
			paint.shader=preload("res://story_grave.gdshader")
			paint.set_shader_parameter("map",part.get_active_material(0).albedo_texture)
			g.climate.materials.coat_grave=paint
		part.material_override=g.climate.materials.coat_grave
		n.set_meta("bed",part)
		n.set_meta("plain",part.mesh.surface_get_arrays(0))
		# The pilot's own lamp. Somebody has said good night here for years.
		# It stands on the bare earth between sleeve and stones.
		var lamp=Art.lantern(g,n,Vector3(-.36,.045,.29),.21,true)
		lamp.rotation.y=.5
		n.set_meta("lantern",lamp)
		var glow=OmniLight3D.new()
		glow.light_color=Color("ff9f58")
		glow.omni_range=1.5
		glow.omni_attenuation=1.5
		glow.shadow_enabled=false
		glow.position=Vector3(-.28,.26,.36)
		n.add_child(glow)
		n.set_meta("glow",glow)
		Art.open_view(w,spot(v,"grave"),.9,1.8)
	var n=things.coat
	n.visible=v.state.phase>=at("v5f")
	# It is a small light: enough for the coat, never for the whole hill.
	var beat=1.+.05*sin(g.elapsed*6.1)+.03*sin(g.elapsed*13.3)
	var dark=maxf(g.climate.state.x,.6*g.climate.dusk)
	n.get_meta("glow").light_energy=(.05+.40*dark)*beat
	Art.light(n.get_meta("lantern"),(.35+.65*dark)*beat)
	var p=spot(v,"grave")
	if n.get_meta("rev",-1)==w.revision:return
	n.set_meta("rev",w.revision)
	_place(n,p,-p.direction_to(w.CROWN).angle()+PI)
	n.transform=Kit.lie(w,n.transform,.55,.36)
	_drape(n)
	if !n.has_meta("grown"):
		n.set_meta("grown",true)
		_tufts(n)

# The turf of the hill closes over the rim: tufts of grass in two rows.
func _tufts(n):
	var one=g.asset("grass_tuft")
	var mesh=one.get_child(0).mesh
	one.free()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=mesh
	mm.instance_count=46
	for i in 46:
		var a=TAU*(i+.6*sin(i*5.1))/46.
		var s=.75+.35*sin(i*2.7)
		var r=Vector2(.67,.45)*(1.+.09*sin(i*3.3)+.05*(i%2))
		var at=Vector3(cos(a)*r.x,0.,sin(a)*r.y)
		var ground=n.transform.affine_inverse()*w.spot(w.coords(n.transform*at))
		mm.set_instance_transform(i,Transform3D(Basis(Vector3.UP,i*2.4).scaled(Vector3(s,s,s)),Vector3(at.x,ground.y-.012,at.z)))
		mm.set_instance_color(i,Color(.95,1.,.8).lerp(Color(1.25,1.1,.7),.5+.5*sin(i*4.7)))
	var o=MultiMeshInstance3D.new()
	o.multimesh=mm
	var paint=StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo=true
	paint.cull_mode=BaseMaterial3D.CULL_DISABLED
	paint.roughness=.95
	o.material_override=preload("res://land_coat.gd").over(paint)
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(o)

# A hull on uneven ground: along the slope under her whole length, and never
# deeper in the turf than her second strake.
func _settle(node):
	var at=Kit.lie(w,node.transform,1.2,.42)
	var spots=[]
	for i in 7:
		var q=at*Vector3((i-3)*.6,0.,0.)
		spots.append((at.affine_inverse()*w.spot(w.coords(q))).y)
	var tilt=0.
	var high=-INF
	for i in 7:tilt+=(i-3)*.6*spots[i]
	tilt/=.36*28.
	for i in 7:high=maxf(high,spots[i]-tilt*(i-3)*.6)
	at.basis=at.basis.rotated(at.basis.z.normalized(),atan(tilt))
	at.origin+=at.basis.y.normalized()*(high-.10)
	node.transform=at

func _hulls():
	var on0=at("v5g")
	if v.state.phase<at("v5f"):return
	for id in ["hull_own","hull_men"]:
		var own=id=="hull_own"
		var p=spot(v,id)
		if !things.has(id):
			_hulk(id,STRIPE_OURS if own else Color("a8583a"))
			Art.open_view(w,p,1.7,2.4)
			# Nothing grows through her planks.
			for along in [-1.6,-.8,0.,.8,1.6]:Art.open_view(w,p+keel(id)*along,.55,0.,true)
		var node=things[id]
		# Dragged up for good: flat on the slope as it is, down in the turf to
		# her second strake, and heeled so that you look into her.
		if node.get_meta("rev",-1)!=w.revision:
			node.set_meta("rev",w.revision)
			_place(node,p,YAW[id])
			_settle(node)
			node.basis=node.basis.rotated(node.basis.x.normalized(),.20 if own else -.26)
		var lost=v.state.phase>on0 and (v.state.memory.get("saved5","both")=="men" if own else false)
		var j=v.scene_job() if v.state.phase==on0 else null
		var heat=j.heat(id) if j else 0.
		if j and j.lost(id):lost=true
		var planks=node.get_meta("planks")
		planks.set_shader_parameter("burn",1. if lost else heat*.6)
		planks.set_shader_parameter("time",g.elapsed)
		_blaze(id,p,heat)
	var mast=v.state.phase in [on0]
	if !things.has("mast_up"):
		var n=_node("mast_up")
		var art=Kit.model(g,"hollow_mast",1,1.,-.5)
		# _pole() below stretches y to the full length, so x and z get it here.
		art.scale*=Vector3(MAST,1.,MAST)
		n.add_child(_worn(art))
	things.mast_up.visible=mast or v.state.phase<on0
	if things.mast_up.visible:
		# Stepped in her keel, as true as she lies.
		var hull0=things.hull_own.transform
		var foot=hull0*Vector3(.18,-.12,0.)
		var way=(hull0.basis.y.normalized()+w.up(spot(v,"hull_own"))*.8+hull0.basis.x.normalized()*.10).normalized()
		_pole(things.mast_up,foot,foot+way*MAST)

# The fire of a hull. Low and thin round the mast, so that you see what is
# burning; it feeds at the two ends of her.
const FIRES=[[-.30,1.1,1.05],[1.30,1.6,1.6],[-1.15,1.7,1.45]]
var pyres={}
func _blaze(id,p,heat):
	if heat<=.0 and !pyres.has(id):return
	if !pyres.has(id):
		var rows=[]
		for row in FIRES:
			var z={"p":p+keel(id)*float(row[0]),"lit":0,"token":31+rows.size()*7,"view":null,"revision":-1,"row":row}
			g.council.make_view(z)
			z.view.pit.visible=false
			rows.append(z)
		pyres[id]=rows
	var t=g.elapsed
	for i in pyres[id].size():
		var z=pyres[id][i]
		var f=clampf(heat*1.5-.24*i,.0,1.)*(.92+.08*sin(t*7.+i*2.1))
		z.view.node.visible=f>.01
		if f<=.01:continue
		z.view.node.transform=Transform3D(w.frame(z.p),things[id].transform*Vector3(z.row[0],-.02,0.))
		z.view.fire.scale=Vector3(z.row[1],z.row[2],z.row[1])*f
		z.view.motes.scale=Vector3.ONE*f*2.
		z.view.halo.scale=Vector3(1.9,1.8,1.)*f
		z.view.plume.visible=i>0
		z.view.plume.scale=Vector3.ONE*(.9+.7*f)
		z.view.plume.set_instance_shader_parameter("density",f*.85)
		z.view.light.light_energy=f*(3.2+.4*sin(t*9.+i)) if i==0 else .0

# Eight feet of fir on one man's shoulder. The furled sail on his back is
# drawn by sky_lanterns.gd; this is what you can see from up here.
var lifted=0.
func _timber(dt):
	var u=v._traveller() if v.page()=="v5h" and Looks.on("shore_timber") else null
	var up0=u!=null and !u.ship and !u.ragdoll and u.hp>0. and g.visible_at(u.p)
	if !things.has("timber"):
		if !up0:return
		var n=_node("timber")
		var art=Kit.model(g,"hollow_mast",1,2.1,-.93)
		n.add_child(_worn(art))
	lifted=move_toward(lifted,1. if up0 else 0.,dt*2.)
	things.timber.visible=lifted>.01 and u!=null
	if !things.timber.visible:return
	var b=u.node.basis.orthonormalized()
	var along=(b.z*.985+b.y*.17).normalized()
	var x=along.cross(b.y).normalized()
	var sway=.014*sin(g.elapsed*7.)
	things.timber.transform=Transform3D(Basis(x,along,x.cross(along)).scaled_local(Vector3(1.,smoothstep(0.,1.,lifted),1.)),u.node.position+b.y*(.47+sway)+b.x*.1)

# The lamp she lent him, at the stern. Shaded, it leaves only a red line.
func _lamp(dt):
	if v.page()!="v5r":
		if things.has("lamp"):things.lamp.visible=false
		return
	if !things.has("lamp"):
		var n=_node("lamp")
		var light=OmniLight3D.new()
		light.light_color=Color("ffb35a")
		light.omni_range=5.4
		light.shadow_enabled=false
		light.position=Vector3(0,.16,0)
		n.add_child(light)
		n.set_meta("light",light)
		n.set_meta("glass",Art.lantern(g,n,Vector3(0,.2,0),.32))
		n.set_meta("glow",1.)
	var n=things.lamp
	var j=v.scene_job()
	var c=j.craft() if j else null
	n.visible=c!=null and g.visible_at(c.p)
	if !n.visible:return
	var glow=move_toward(n.get_meta("glow"),.05 if j.dark() else 1.,dt*1.4)
	n.set_meta("glow",glow)
	var dir=Vector2.from_angle(-c.heading)
	var p=c.p-dir*.95
	n.position=w.up(p)*(w.R+.86)
	n.get_meta("light").light_energy=glow*(2.7+.2*sin(g.elapsed*8.)+.13*sin(g.elapsed*15.))
	Art.light(n.get_meta("glass"),glow)

func _chase():
	if v.page()!="v5r":return
	var j=v.scene_job()
	if !j:return
	var m=j.cutter()
	if m==null:return
	var c=j.craft()
	var aim=j.bearing(m)
	var gone=(now()-v.state.aux.get("cut_end",0))/HZ if m.done>0 else 0.
	if m.done>0 and gone>9.:return
	show(m.p,aim,true,0.,.5*smoothstep(0.,5.,gone)+1.6*smoothstep(4.,9.,gone) if m.done==2 else 0.,gone<4. or m.done!=2)

func _incoming():
	if v.page()!="v5c":return
	var j=v.scene_job()
	if !j or (!j.sailing() and j.aux("in")==0):return
	var ashore=j.aux("in")>0
	show(second(1. if ashore else j.sailed()),w.profile.landing-w.profile.cove,false,1.5,0.,!ashore)

# Where the second boat is after such a share of her way. She stays on the sand.
func second(k):
	var lane=[w.profile.landing.lerp(w.profile.cove,.66),w.profile.landing.lerp(w.profile.cove,.075)]
	var side=lane[0].direction_to(lane[1]).orthogonal()*2.9
	return course(lane[0]+side,lane[1]+side*.4,smoothstep(0.,1.,k),.05)

func render(dt):
	if !on():return
	frame=dt if g.state!="pause" else 0.
	used=0
	_wrong_boat()
	_coat()
	_hulls()
	_timber(dt)
	_lamp(dt)
	_chase()
	_incoming()
	settle()
