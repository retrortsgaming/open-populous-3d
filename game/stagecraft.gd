extends RefCounted
# Things only a story scene needs: a pair of small shoes, a sewn sail, a coat
# on a mound, a line of embers, a crab with a lamp in its house. All of it is
# scenery on c.stage and leaves with the scene. Local axes of everything here:
# +z is the way it faces (map direction sin yaw, cos yaw), +y is up.
# Finished models and where things touch them: stage_models.gd.
const Cloud=preload("res://cloud_sea.gd")
const M=preload("res://stage_models.gd")
const Ground=preload("res://stage_ground.gd")

static func at(c,p:Vector2,yaw:float=.0,h:float=.0)->Transform3D:
	return Transform3D(c.w.frame(p).rotated(c.w.up(p),yaw),c.w.spot(p,h))

# How far the ground falls away within r of p: a heavy foot is dug in that deep,
# or its lower side hangs in the air on a beach.
static func dip(c,p:Vector2,r:float=.17)->float:
	var low=.0
	for k in 12:low=minf(low,c.w.altitude(p+Vector2.from_angle(k*TAU/12.)*r)-c.w.altitude(p))
	return minf(-low*1.1,.2)

static func node(c,xf:Transform3D)->Node3D:
	var o=Node3D.new()
	c.stage.add_child(o)
	o.transform=xf
	return o

static func paint(color:Color,rough:float=.9,emit:float=.0)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=rough
	m.metallic_specular=.25
	if emit>.0:
		m.emission_enabled=true
		m.emission=color
		m.emission_energy_multiplier=emit
	else:preload("res://land_coat.gd").over(m)
	return m

static func part(parent:Node3D,mesh:Mesh,mat:Material,pos:Vector3,turn:Vector3=Vector3.ZERO,grow:Vector3=Vector3.ONE)->MeshInstance3D:
	var o=MeshInstance3D.new()
	o.mesh=mesh
	o.material_override=mat
	parent.add_child(o)
	o.transform=Transform3D(Basis.from_euler(turn).scaled_local(grow),pos)
	return o

static func rod(r0:float,r1:float,long:float,sides:int=12)->CylinderMesh:
	var m=CylinderMesh.new()
	m.bottom_radius=r0
	m.top_radius=r1
	m.height=long
	m.radial_segments=sides
	m.rings=1
	return m

static func block(size:Vector3)->BoxMesh:
	var m=BoxMesh.new()
	m.size=size
	return m

static func ball(r:float,long:float=-1.)->SphereMesh:
	var m=SphereMesh.new()
	m.radius=r
	m.height=r*2. if long<.0 else long
	m.radial_segments=20
	m.rings=10
	return m

const WOOD=Color(.22,.145,.085)
const PALE_WOOD=Color(.36,.27,.17)

# Runs until the stage is gone, also while the last picture is held.
static func drive(c,o:Node,step:Callable):
	while is_instance_valid(o) and o.is_inside_tree():
		step.call()
		await c.g.get_tree().process_frame

# Follow somebody's hands, picked up from where it lies within `secs`.
# Free the node or call put_down to stop.
static func carry(c,o:Node3D,who,off:Vector3=Vector3(.0,.02,.05),secs:float=.0):
	var from=o.transform
	var t0=c.t
	o.set_meta("held",true)
	who.burden=o
	drive(c,o,func():
		if o.get_meta("held") and is_instance_valid(who.node):
			var b=who.node.basis.orthonormalized()
			var to=Transform3D((b*Basis(Vector3.UP,o.get_meta("turn",.0))).scaled_local(o.get_meta("grow",Vector3.ONE)),who.hand_point()+b*off)
			o.transform=glide(from,to,1. if secs<=.0 or c.fast else (c.t-t0)/secs))

static func glide(from:Transform3D,to:Transform3D,k:float)->Transform3D:
	if k>=1.:return to
	k=smoothstep(.0,1.,k)
	return Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(),k)).scaled_local(from.basis.get_scale().lerp(to.basis.get_scale(),k)),from.origin.lerp(to.origin,k))

# Out of the hands and onto the ground, never through a jump.
static func put_down(c,o:Node3D,to:Transform3D,secs:float=.7):
	o.set_meta("held",false)
	var from=o.transform
	var t0=c.t
	while c.running() and c.t<t0+secs:
		o.transform=glide(from,to,(c.t-t0)/secs)
		await c.beat
	o.transform=to

# A lantern goes from a hook or one pair of hands into another. It stays lit,
# or unlit, all the way.
static func pass_lamp(c,row:Dictionary,who,secs:float=.6):
	var from=row.get("now",row.get("at"))
	row.erase("who")
	row.at=from
	var t0=c.t
	while c.running() and c.t<t0+secs:
		var up=who.node.basis.y.normalized()
		var goal=who.hand_point()+up*(.19*row.size)+who.node.basis.z.normalized()*.035
		row.at=from.lerp(goal,smoothstep(.0,1.,(c.t-t0)/secs))
		await c.beat
	row.who=who

# --- mission 1: two small shoes ----------------------------------------------
static func shoes(c,xf:Transform3D,size:float=1.)->Node3D:
	var o=node(c,Transform3D(xf.basis.scaled_local(Vector3.ONE*size),xf.origin))
	o.set_meta("grow",Vector3.ONE*size)
	o.set_meta("probe","SHOES")
	var hide=paint(Color(.31,.125,.05),.72)
	var sole=paint(Color(.075,.045,.03),.9)
	var lace=paint(Color(.62,.52,.36),.9)
	var cuff=paint(Color(.45,.22,.1),.8)
	var inside=paint(Color(.03,.018,.012),1.)
	var art=M.find(c,"shoe")
	# Left is +x here, so of the finished pair child 1 is the left one.
	if !art.is_empty():o.set_meta("swap",1)
	for i in 2:
		var s=Node3D.new()
		o.add_child(s)
		s.position=Vector3(-.052+.104*i,.0,.012*i)
		s.rotation=Vector3(.0,-.16+.5*i,.0)
		if i==1:
			# One of them never stood up straight.
			s.rotation=Vector3(.1,.55,1.18)
			s.position=Vector3(.085,.028,.03)
			# The finished one lies flat on its outer side, where it comes to rest.
			if !art.is_empty():s.rotation=Vector3(.0,.55,1.62)
		if !art.is_empty():
			var m=M.put(s,art)
			if i==0:
				m.mesh=M.mirrored(art)
				m.transform=Transform3D.IDENTITY
			else:s.position.y=-M.low(art,s.basis)
			continue
		part(s,ball(.034),sole,Vector3(0,.007,.022),Vector3.ZERO,Vector3(1.,.24,2.05))
		part(s,ball(.032),hide,Vector3(0,.022,.044),Vector3.ZERO,Vector3(1.,.82,1.32))
		part(s,ball(.032),hide,Vector3(0,.03,-.016),Vector3.ZERO,Vector3(.96,1.05,1.1))
		part(s,rod(.028,.031,.052,16),hide,Vector3(0,.062,-.02))
		part(s,rod(.034,.034,.014,16),cuff,Vector3(0,.086,-.02))
		part(s,rod(.026,.026,.004,16),inside,Vector3(0,.0925,-.02))
		for k in 3:part(s,block(Vector3(.034,.004,.005)),lace,Vector3(0,.052+.013*k,.016-.005*k),Vector3(.5,.35*(1 if k%2 else -1),0))
		part(s,rod(.0025,.0025,.05,6),lace,Vector3(.018,.04,.03),Vector3(.9,.0,.7))
	return o

# A doorstep: two worn planks on stones. Its top is .12 high.
static func step_plank(c,p:Vector2,yaw:float,long:float=1.1,deep:float=.3)->Node3D:
	var o=node(c,at(c,p,yaw,.0))
	if M.bench(c,o,long,.12,deep):return o
	for i in 2:part(o,block(Vector3(long-.07*i,.05,.17)),paint(PALE_WOOD*(1.-.15*i),.95),Vector3(.02*i,.095,-.09+.18*i),Vector3(.0,.012*(1-2*i),.0))
	for x in [-.38,.36]:part(o,ball(.1),paint(Color(.23,.22,.2),1.),Vector3(x*long,.02,.0),Vector3.ZERO,Vector3(1.1,.62,1.5))
	return o

# A post with an arm and hook, for the lamp nobody may light.
static func hook(c,p:Vector2,yaw:float,tall:float=1.)->Dictionary:
	var o=node(c,at(c,p,yaw))
	var wood=paint(WOOD,.95)
	var art=M.find(c,"lamp_post")
	if !art.is_empty():
		o.transform=at(c,p,yaw,-dip(c,p,.14))
		M.put(o,art,tall)
		part(o,rod(.024,.024,.3,7),wood,Vector3(0,-.15,0))
		return {"node":o,"tip":o.transform*(M.hook(art)*tall),"grain":o.basis.z.normalized(),"drop":.1}
	part(o,rod(.034,.026,tall+.2,9),wood,Vector3(0,tall*.5-.1,0),Vector3(.02,.0,.03))
	part(o,rod(.018,.015,.34,8),wood,Vector3(0,tall-.05,.15),Vector3(PI*.5,.0,.0))
	part(o,rod(.012,.012,.2,6),wood,Vector3(0,tall-.13,.08),Vector3(.8,.0,.0))
	return {"node":o,"tip":o.transform*Vector3(.0,tall-.06,.28)}

# A lamp on a short cord: the ring lies in the curl of the hook at `tip`, the
# lamp hangs straight below. grain = which way the hook's wood runs there.
# The cord goes as soon as somebody takes the lamp.
const CORD=.05
const RING=.0155
static func tie(c,row:Dictionary,tip:Vector3,grain:Vector3=Vector3.ZERO,long:float=CORD):
	var up=tip.normalized()
	if grain.length()<.5:grain=up.cross(Vector3(.3,.1,.9)).normalized()
	grain=grain.slide(up).normalized()
	var ring_at=tip-up*(RING-.004)
	var top=ring_at-up*RING
	row.at=top-up*(long+.262*row.size)
	var home:Vector3=row.at
	var o=node(c,Transform3D(Basis(up.cross(grain),up,grain).orthonormalized(),top))
	o.set_meta("probe","CORD")
	var hemp=paint(Color(.50,.37,.20),.95)
	var ring=TorusMesh.new()
	ring.inner_radius=RING-.0032
	ring.outer_radius=RING+.0032
	ring.rings=20
	ring.ring_segments=8
	part(o,ring,hemp,Vector3(0,RING,0),Vector3(PI*.5,0,0))
	part(o,ball(.0062),hemp,Vector3.ZERO)
	part(o,rod(.0033,.0033,long+.01,7),hemp,Vector3(0,-long*.5,0))
	# Its last turn round the crown of the lamp.
	part(o,ball(.0068),hemp,Vector3(0,-long+.002,0),Vector3.ZERO,Vector3(1.3,.8,1.3))
	var crown=TorusMesh.new()
	crown.inner_radius=.040*row.size
	crown.outer_radius=.062*row.size
	crown.rings=20
	crown.ring_segments=6
	part(o,crown,hemp,Vector3(0,-long-.008*row.size,0))
	drive(c,o,func():
		o.visible=!row.has("who") and row.at.distance_to(home)<.004 and row.power>.3 and c.lamps.any(func(q):return is_same(q,row)))
	return row

# What a thing standing on the ground does to the light just under it. Soft, and
# only as dark as the picture around it needs.
static var soft_spot
static func shadow(c,p:Vector2,yaw:float,size:Vector2,dark:float=.6)->MeshInstance3D:
	var o=patch(c,p,yaw,size,shade_mat(dark),10,.012)
	o.set_meta("probe","SHADOW")
	return o

static func shade_mat(dark:float)->StandardMaterial3D:
	if soft_spot==null:
		soft_spot=GradientTexture2D.new()
		soft_spot.gradient=Gradient.new()
		soft_spot.gradient.offsets=PackedFloat32Array([.0,.35,.7,1.])
		soft_spot.gradient.colors=PackedColorArray([Color(1,1,1,1.),Color(1,1,1,.78),Color(1,1,1,.24),Color(1,1,1,.0)])
		soft_spot.fill=GradientTexture2D.FILL_RADIAL
		soft_spot.fill_from=Vector2(.5,.5)
		soft_spot.fill_to=Vector2(1.,.5)
		soft_spot.width=128
		soft_spot.height=128
	var m=StandardMaterial3D.new()
	m.albedo_texture=soft_spot
	m.albedo_color=Color(.012,.010,.018,dark)
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

# Snow that has settled on whatever of a model looks up.
static func snowed(c,o:Node3D,deep:float=.012,least:float=.5):
	for m in o.find_children("*","MeshInstance3D",true,false):
		if m.has_meta("snow"):continue
		var twin=MeshInstance3D.new()
		twin.mesh=m.mesh
		twin.set_meta("snow",true)
		twin.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		twin.material_override=shade("res://stage_snow.gdshader",{"deep":deep,"least":least,"sky":o.global_basis.y.normalized()})
		m.get_parent().add_child(twin)
		twin.transform=m.transform

# White water round something that stands in the sea. rim(a) = how far its wall
# is from the middle at the water, a seen from its own front.
static func foam(c,xf:Transform3D,rim:Callable,wide:float=.34)->ShaderMaterial:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides=72
	var rows=5
	var reach=[]
	for i in sides:reach.append(rim.call(TAU*i/sides))
	for i in sides+1:
		# Water does not follow every notch of the stone.
		var r=(reach[(i-1+sides)%sides]+2.*reach[i%sides]+reach[(i+1)%sides])*.25
		var d=Vector3(sin(TAU*i/sides),.0,cos(TAU*i/sides))
		for j in rows:
			var v=float(j)/(rows-1)
			st.set_uv(Vector2(float(i)/sides,v))
			st.add_vertex(d*(r-.06+(wide+.06)*v))
	for i in sides:
		for j in rows-1:
			var k=i*rows+j
			for q in [k,k+1,k+rows,k+1,k+rows+1,k+rows]:st.add_index(q)
	st.generate_normals()
	var o=MeshInstance3D.new()
	o.mesh=st.commit()
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m=shade("res://stage_foam.gdshader")
	o.material_override=m
	c.stage.add_child(o)
	o.set_meta("probe","FOAM")
	var q=c.w.coords(xf.origin)
	drive(c,o,func():
		var wave=c.g.water.hull(q,xf.basis.orthonormalized(),1.2,c.g.elapsed+c.t)
		# It rides the swell, flat on the round sea.
		o.transform=Transform3D(xf.basis.orthonormalized(),wave.origin+xf.basis.y.normalized()*.035))
	return m

# --- cloth -------------------------------------------------------------------
# The blue sail, sewn. wind 0 hangs, 1 flies. Lying flat: lay=true.
static func sail(c,size:Vector2=Vector2(3.,1.35))->Dictionary:
	var sheet=PlaneMesh.new()
	sheet.size=size
	sheet.subdivide_width=72
	sheet.subdivide_depth=26
	sheet.orientation=PlaneMesh.FACE_Z
	var o=MeshInstance3D.new()
	o.mesh=sheet
	o.custom_aabb=AABB(Vector3(-size.x,-size.y*1.6,-1.),Vector3(size.x*2.,size.y*3.,2.))
	var m=ShaderMaterial.new()
	m.shader=preload("res://stage_sail.gdshader")
	m.set_shader_parameter("size",size)
	m.set_shader_parameter("map",load("res://stage_sail.jpg"))
	o.material_override=m
	c.stage.add_child(o)
	return {"node":o,"mat":m}

# The same sail tied to a pole, as thick cloth. o stands at the upper corner by
# the pole; clock = seconds in the simulated piece (see stage_cloth.gdshader):
# below 2 it hangs, at 2 the wind comes, from 10 on it flies for as long as one
# looks.
const MOVE={"grid":Vector3i(81,37,228),"low":Vector3(-.21888489,-2.73409605,-1.2649821),"span":Vector3(3.22237605,2.7595303,2.53669178),"loop":120.}
static func banner(c,p:Vector2,b:Basis,top:float,tall:float=3.)->Dictionary:
	var grid:Vector3i=MOVE.grid
	var v=PackedVector3Array()
	var uv=PackedVector2Array()
	var side=PackedVector2Array()
	var idx=PackedInt32Array()
	for face in [1.,-1.]:
		var from=v.size()
		for j in grid.y:
			for i in grid.x:
				var u=Vector2(float(i)/(grid.x-1),float(j)/(grid.y-1))
				v.append(Vector3(u.x*3.,-u.y*1.35,0))
				uv.append(u)
				side.append(Vector2(0,face))
		for j in grid.y-1:
			for i in grid.x-1:
				var a=from+j*grid.x+i
				var quad=[a,a+1,a+grid.x+1,a,a+grid.x+1,a+grid.x]
				if face<.0:quad.reverse()
				idx.append_array(PackedInt32Array(quad))
	# The edge between its two faces.
	var rim=[]
	for i in grid.x-1:rim.append(i)
	for j in grid.y-1:rim.append(j*grid.x+grid.x-1)
	for i in grid.x-1:rim.append((grid.y-1)*grid.x+grid.x-1-i)
	for j in grid.y-1:rim.append((grid.y-1-j)*grid.x)
	var n=grid.x*grid.y
	for k in rim.size():
		var a=rim[k]
		var d=rim[(k+1)%rim.size()]
		idx.append_array(PackedInt32Array([a,a+n,d+n,a,d+n,d]))
	var normal=PackedVector3Array()
	normal.resize(v.size())
	normal.fill(Vector3.BACK)
	var all=[]
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX]=v
	all[Mesh.ARRAY_NORMAL]=normal
	all[Mesh.ARRAY_TEX_UV]=uv
	all[Mesh.ARRAY_TEX_UV2]=side
	all[Mesh.ARRAY_INDEX]=idx
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,all)
	var o=MeshInstance3D.new()
	o.mesh=mesh
	o.custom_aabb=AABB(Vector3(-.3,-3.4,-3.1),Vector3(3.6,4.4,6.2))
	o.set_meta("probe","CLOTH")
	var m=shade("res://stage_cloth.gdshader")
	m.set_shader_parameter("map",load("res://stage_sail.jpg"))
	m.set_shader_parameter("move",load("res://stage_cloth_move.png"))
	m.set_shader_parameter("grid",grid)
	m.set_shader_parameter("low",MOVE.low)
	m.set_shader_parameter("span",MOVE.span)
	m.set_shader_parameter("loop_from",MOVE.loop)
	o.material_override=m
	c.stage.add_child(o)
	# Outside the wood, below the golden ball, each tie a turn of real rope.
	var art=M.find(c,"flag_pole")
	var whole=tall+.12
	var thick=.055 if art.is_empty() else M.stout(art,(top-.6)/whole,.05/whole)*whole
	var up:Vector3=c.w.up(p)
	o.transform=Transform3D(b,c.w.spot(p,top)+b.x*(thick+.012))
	var rope=M.cut(c,"mooring",.66,.77)
	if !rope.is_empty():
		for j in [0,7,14,22,29,36]:
			var y=top-1.35*j/36.
			var fat=.055 if art.is_empty() else M.stout(art,y/whole,.05/whole)*whole
			var band=node(c,Transform3D(b,c.w.spot(p,y-.02)))
			var grow=(fat+.012)/rope.r
			var turn=MeshInstance3D.new()
			turn.mesh=rope.mesh
			turn.material_override=rope.mat
			turn.transform=Transform3D(Basis.from_scale(Vector3(grow,.04/rope.long,grow)),Vector3.ZERO)
			band.add_child(turn)
	var row={"node":o,"mat":m,"clock":.0,"blow":false,"was":c.t}
	drive(c,o,func():
		var dt=maxf(.0,c.t-row.was)
		row.was=c.t
		# Until the wind comes it only breathes.
		if row.blow:row.clock+=dt
		else:row.clock=.8+.6*sin(c.t*.7)
		m.set_shader_parameter("moment",row.clock*12.))
	return row

# From hanging still into the wind without a jump.
static func gust(row:Dictionary):
	row.blow=true

static func fly(c,cloth:Dictionary,name0:String,from:float,to:float,secs:float):
	var t0=c.t
	while c.running() and c.t<t0+secs:
		cloth.mat.set_shader_parameter(name0,lerpf(from,to,smoothstep(.0,1.,(c.t-t0)/secs)))
		await c.beat
	cloth.mat.set_shader_parameter(name0,to)

static func pole(c,p:Vector2,tall:float=3.1)->Node3D:
	var o=node(c,at(c,p))
	var art=M.find(c,"flag_pole")
	if !art.is_empty():
		M.put(o,art,tall+.12)
		return o
	part(o,rod(.055,.034,tall+.3,12),paint(Color(.43,.32,.22),.86),Vector3(0,tall*.5-.15,0))
	part(o,ball(.07),paint(Color(.72,.52,.24),.4),Vector3(0,tall+.05,0))
	for k in 5:
		var a=k*TAU/5.
		part(o,ball(.15),paint(Color(.27,.26,.24)*(.8+.08*k),1.),Vector3(cos(a)*.2,.03,sin(a)*.2),Vector3(.0,a,.0),Vector3(1.,.7,1.1))
	return o

# --- ground pictures ---------------------------------------------------------
# A sheet that lies exactly on the ground. shape(q) -> extra height, <0 = nothing.
static func patch(c,p:Vector2,yaw:float,size:Vector2,mat:Material,cells:int=30,lift:float=.024,shape:Callable=Callable())->MeshInstance3D:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ax=Vector2(cos(yaw),-sin(yaw))
	var az=Vector2(sin(yaw),cos(yaw))
	for j in cells+1:
		for i in cells+1:
			var u=Vector2(float(i)/cells,float(j)/cells)
			var l=(u-Vector2(.5,.5))*size
			var q=p+ax*l.x+az*l.y
			st.set_uv(u)
			st.add_vertex(c.w.spot(q,lift+(maxf(.0,shape.call(l)) if shape.is_valid() else .0)))
	for j in cells:
		for i in cells:
			var k=j*(cells+1)+i
			for v in [k,k+1,k+cells+2,k,k+cells+2,k+cells+1]:st.add_index(v)
	st.generate_normals()
	st.generate_tangents()
	var o=MeshInstance3D.new()
	o.mesh=st.commit()
	o.material_override=mat
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.stage.add_child(o)
	return o

static func shade(path:String,params:Dictionary={})->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=load(path)
	for k in params:m.set_shader_parameter(k,params[k])
	return m

# Pictures drawn on the ground with a stick are in stage_drawing.gd.

# --- air ---------------------------------------------------------------------
# A thread of smoke that leans with the wind. Returns its material: "dens".
static func smoke(c,p:Vector2,tall:float=7.,wide:float=.9,dens:float=.8)->ShaderMaterial:
	var sheet=PlaneMesh.new()
	sheet.size=Vector2(1.,1.)
	sheet.subdivide_depth=24
	sheet.subdivide_width=2
	sheet.orientation=PlaneMesh.FACE_Z
	var o=MeshInstance3D.new()
	o.mesh=sheet
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.custom_aabb=AABB(Vector3(-tall,-1,-tall),Vector3(tall*2,tall*2,tall*2))
	var m=shade("res://stage_smoke.gdshader",{"tall":tall,"wide":wide,"dens":dens,"seed":c.rng.randf()*20.})
	o.material_override=m
	c.stage.add_child(o)
	o.transform=at(c,p,.0,.15)
	o.set_meta("probe","SMOKE")
	return m

static func ramp(c,mat:ShaderMaterial,name0:String,from:float,to:float,secs:float):
	var t0=c.t
	while c.running() and c.t<t0+secs:
		mat.set_shader_parameter(name0,lerpf(from,to,smoothstep(.0,1.,(c.t-t0)/secs)))
		await c.beat
	mat.set_shader_parameter(name0,to)

# Any other value over some seconds: set0 gets 0..1.
static func ramp_value(c,secs:float,set0:Callable):
	var t0=c.t
	while c.running() and c.t<t0+secs:
		set0.call((c.t-t0)/secs)
		await c.beat
	set0.call(1.)

# The big flames by a house go out of the picture, and come back after it.
static func dim_braziers(c,p:Vector2,reach:float=2.6):
	var gone=[]
	for a in c.g.climate.lamps:
		if a.has("tower") or a.p.distance_to(p)>reach or !is_instance_valid(a.node):continue
		# Climate decides every frame what is visible, so they go under the ground.
		gone.append([a,a.node.transform,a.lamp.visible])
		a.node.transform=Transform3D(a.node.basis.scaled(Vector3.ONE*.001),a.node.position*.8)
		a.lamp.visible=false
	var keep=node(c,Transform3D.IDENTITY)
	keep.tree_exiting.connect(func():
		for o in gone:
			if !is_instance_valid(o[0].node):continue
			o[0].node.transform=o[1]
			o[0].lamp.visible=o[2])

# Sparks climbing from a fire.
static func sparks(c,p:Vector2,n:int=60,tall:float=4.,spread:float=.35)->ShaderMaterial:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	var quad=QuadMesh.new()
	quad.size=Vector2.ONE
	mm.mesh=quad
	mm.instance_count=n
	for i in n:
		mm.set_instance_transform(i,Transform3D(c.w.frame(p),c.w.spot(p,.25)))
		mm.set_instance_custom_data(i,Color(c.rng.randf(),c.rng.randf(),c.rng.randf(),c.rng.randf()))
	var o=MultiMeshInstance3D.new()
	o.multimesh=mm
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.custom_aabb=AABB(-Vector3.ONE*(c.w.R+30.),Vector3.ONE*(c.w.R+30.)*2.)
	var m=shade("res://stage_spark.gdshader",{"tall":tall,"spread":spread})
	o.material_override=m
	c.stage.add_child(o)
	return m

# --- mission 5 ---------------------------------------------------------------
# A low mound of earth with a boy's coat laid on it, stones on the sleeves.
# A man is .53 tall: the boy who wore it reached up to his chest.
# "pegs": two places on the driftwood where a lamp can hang (see tie()).
const COAT=.47
static func mound(c,p:Vector2,yaw:float)->Dictionary:
	# Hardly wider than the coat, rounded: a small grave, not a shell.
	var half=Vector2(.28,.40)
	var hill=func(l:Vector2):return .058*pow(maxf(.0,1.-pow(l.x/half.x,2.)-pow(l.y/half.y,2.)),1.1)
	var soil=shade("res://stage_soil.gdshader",{"size":half*2.16,"half_size":half*1.06})
	if c.w.sea_mat:soil.set_shader_parameter("map_riverpath",c.w.sea_mat.get_shader_parameter("map_riverpath"))
	var o=patch(c,p,yaw,half*2.16,soil,40,.006,func(l):
		var e=1.-pow(l.x/half.x,2.)-pow(l.y/half.y,2.)
		return hill.call(l)+.009*(sin(l.x*37.+3.*sin(l.y*19.))+sin(l.y*43.+2.*sin(l.x*29.)))*.5*smoothstep(.0,.3,e))
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var coat=shade("res://stage_coat.gdshader")
	patch(c,p,yaw,Vector2(1.06,1.06)*COAT,coat,48,.014,func(l):return hill.call(l)+.008+.004*sin(l.x*45.+l.y*18.))
	var ax=Vector2(cos(yaw),-sin(yaw))
	var az=Vector2(sin(yaw),cos(yaw))
	var rocks=node(c,Transform3D(c.w.frame(p).rotated(c.w.up(p),yaw),c.w.spot(p)))
	for k in 4:
		var l=[Vector2(-.42,-.02),Vector2(.43,.0),Vector2(-.33,-.13),Vector2(.34,-.14)][k]*COAT
		part(rocks,ball(.021),paint(Color(.25,.235,.21)*(.85+.07*k),1.),rocks.transform.affine_inverse()*c.w.spot(p+ax*l.x+az*l.y,hill.call(l)+.021),Vector3(.08*k,.7*k,.05),Vector3(1.35,.5,1.05+.12*k))
	# A piece of driftwood stands at the head, so nobody takes it for a heap.
	var head=node(c,at(c,p-az*.52,yaw))
	var wood=paint(Color(.42,.35,.26),1.)
	part(head,rod(.028,.02,1.,9),wood,Vector3(.0,.14,.0),Vector3(.05,.0,.05))
	var pegs=[]
	for k in 2:
		var s=[-1.,1.][k]
		var high=[.57,.47][k]
		part(head,rod(.010,.007,.13,7),wood,Vector3(s*.055-.02,high,.02),Vector3(.0,.0,-s*1.35))
		pegs.append(head.transform*Vector3(s*.102-.02,high+.012,.02))
	rocks.set_meta("probe","MOUND")
	return {"ax":ax,"az":az,"p":p,"pegs":pegs}

# The hollow mast. burnt: the fire had it first. h = height of its middle.
static func mast(c,long:float=3.,burnt:bool=false)->Node3D:
	var o=Node3D.new()
	c.stage.add_child(o)
	var art=M.find(c,"hollow_mast")
	if !art.is_empty():
		var coat=art.mat
		if burnt:
			coat=coat.duplicate()
			coat.albedo_color=Color(.13,.112,.105)
			coat.roughness=.95
		M.put(o,art,long/3.,coat)
		# The dark inside: its hollow is only .36 deep and the bottom of it is pale.
		var hole=minf(art.row.hole,M.stout(art,.03,.085)*.75)*long/3.
		part(o,rod(hole,hole,.006,18),paint(Color(.012,.009,.007),1.),Vector3(0,.2,0))
		# How much higher a thicker mast has to lie.
		o.set_meta("lift",maxf(.0,M.stout(art,art.row.stout.y,art.row.stout.x)-art.row.stout.x)*long/3.)
		return o
	var skin=shade("res://stage_mast.gdshader",{"burnt":1. if burnt else .0})
	# Along +y, foot at the origin, the hollow end at the foot.
	part(o,rod(.085,.05,long,20),skin,Vector3(0,long*.5,0))
	part(o,rod(.062,.062,.006,18),paint(Color(.012,.009,.007),1.),Vector3(0,-.002,0))
	for y in [.62,.86]:part(o,rod(.098,.096,.05,18),paint(Color(.2,.19,.18),.5),Vector3(0,long*y,0))
	part(o,rod(.02,.02,.44,8),paint(WOOD,.9),Vector3(0,long*.8,0),Vector3(.0,.0,PI*.5))
	return o

static func trestle(c,p:Vector2,yaw:float,tall:float=.42,thick:float=.078)->Node3D:
	var o=node(c,at(c,p,yaw))
	var log0=M.cut(c,"lamp_post",.10,.66)
	if !log0.is_empty():
		# Two old logs crossed and lashed. `tall` is how high the middle of what
		# lies in their fork is; `thick` is its radius.
		var lean=.66
		var r=.034
		var cross=maxf(.05,tall-(thick+r)/sin(lean))
		var foot=(cross+.05)/cos(lean)
		var head=(tall-cross)/cos(lean)+.03
		for x in [-1.,1.]:
			var b=Basis(Vector3.RIGHT,x*lean)
			var grow=(foot+head)/log0.long
			var fat=r/log0.r
			var m=part(o,log0.mesh,log0.mat,Vector3(x*r*.95,cross,.0)+b.y*(head-foot)*.5)
			m.basis=b*Basis(Vector3.UP,1.9*x)*Basis.from_scale(Vector3(fat,grow,fat))
		var rope=M.cut(c,"mooring",.66,.77)
		if !rope.is_empty():
			for x in [-1.,1.]:
				var m=part(o,rope.mesh,rope.mat,Vector3(.0,cross,.0))
				m.basis=Basis(Vector3.RIGHT,x*lean)*Basis.from_scale(Vector3(r*2.35/rope.r,.055/rope.long,r*1.35/rope.r))
		return o
	var wood=paint(WOOD*1.2,.95)
	for x in [-1.,1.]:
		part(o,rod(.024,.024,tall*1.32,7),wood,Vector3(0,tall*.52,x*.02),Vector3(x*.52,.0,.0))
	part(o,rod(.018,.018,.2,6),wood,Vector3(0,tall*.32,0),Vector3(PI*.5,.0,.0))
	return o

# A moonlit sea of cloud at height h over p. moon: towards it, x and z along the
# frame of p turned by yaw. rocks: [[place in the world, radius],..] that stand in it.
# phase: how far it has drifted when the scene spreads it. Tried out per scene,
# so that no bank ever lies between the lens and what it looks at.
static func cloud_sea(c,p:Vector2,h:float,moon:Vector3,phase:float=.0,rocks:Array=[],params:Dictionary={},yaw:float=.0)->ShaderMaterial:
	var up:Vector3=c.w.up(p)
	var m=Cloud.spread(c.stage,Transform3D(c.w.frame(p).rotated(up,yaw),up*(c.w.R+h)),moon,c.g.settings.video.quality,params,rocks)
	var beat=node(c,Transform3D.IDENTITY)
	var t0=c.t
	drive(c,beat,func():Cloud.put(m,"clock",phase+c.t-t0))
	return m

# seat: where its flat top is, as a share of size.y. turn: only for the model.
static func crag(c,xf:Transform3D,size:Vector3,seed0:int=3,color:Color=Color(.25,.25,.28),seat:float=.8,turn:float=.0)->MeshInstance3D:
	var art=M.find(c,"crag")
	if !art.is_empty():
		# Never stretched: what is too tall goes down into the cloud or the sea.
		var skin=art.mat.duplicate()
		skin.albedo_color=Color(color.r*3.45,color.g*3.45,color.b*3.45).clamp()
		var rock=M.put(c.stage,art,size.x,skin)
		var b=xf.basis.rotated(xf.basis.y.normalized(),turn)
		rock.transform=Transform3D(b,xf.origin+b.y*(seat*size.y-art.top*size.x))*rock.transform
		return rock
	var noise=FastNoiseLite.new()
	noise.seed=seed0
	noise.frequency=.8
	noise.fractal_octaves=4
	var base=ball(1.)
	base.radial_segments=64
	base.rings=40
	var tool=SurfaceTool.new()
	tool.create_from(base,0)
	var arrays=tool.commit_to_arrays()
	var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var q=v[i]
		var ridge=1.-absf(noise.get_noise_3dv(q*1.3))*1.7
		var k=.72+.34*ridge+.16*noise.get_noise_3dv(q*4.1)
		var y=q.y*k
		# Broken into rough shelves, flat where somebody could stand.
		y=lerpf(y,roundf(y*5.)/5.,.55)
		v[i]=Vector3(q.x*k*(1.12-.4*maxf(.0,y)),minf(y,.8),q.z*k*(1.12-.4*maxf(.0,y)))
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_NORMAL]=null
	arrays[Mesh.ARRAY_TANGENT]=null
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	tool.create_from(mesh,0)
	tool.deindex()
	tool.generate_normals()
	var o=MeshInstance3D.new()
	o.mesh=tool.commit()
	o.material_override=paint(color,1.)
	c.stage.add_child(o)
	o.transform=Transform3D(xf.basis.scaled_local(size),xf.origin)
	return o

# The same stone standing in the sea: `high` of it looks out, the rest goes down
# past the bottom, and the water breaks round it.
static func skerry(c,p:Vector2,yaw:float,wide:float,high:float,color:Color)->MeshInstance3D:
	var art=M.find(c,"crag")
	var b:Basis=c.w.frame(p).rotated(c.w.up(p),yaw)
	var sea:Vector3=c.w.up(p)*c.w.R
	var rock=crag(c,Transform3D(b,sea),Vector3(wide,high,wide),0,color,1.)
	var line=art.top-high/wide
	foam(c,Transform3D(b,sea),func(a):return minf(M.wall(art,a,line,1.,99.),1.2)*wide,.42)
	return rock

# Somebody holds a thing before the body with both hands on its sides. off is in
# the frame of the body, at size .3; side = half its width, up = where the hands
# are on it. They let go with put_down and a.let_go().
static func cradle(c,o:Node3D,who,off:Vector3,side:float,up:float,secs:float=.0):
	var from=o.transform
	var t0=c.t
	o.set_meta("held",true)
	who.burden=o
	drive(c,o,func():
		if o.get_meta("held") and is_instance_valid(who.node):
			var b=who.node.basis.orthonormalized()
			var to=Transform3D((b*Basis(Vector3.UP,o.get_meta("turn",.0))).scaled_local(o.get_meta("grow",Vector3.ONE)),who.node.position+b*(off*who.size/.3))
			o.transform=glide(from,to,1. if secs<=.0 or c.fast else (c.t-t0)/secs))
	# Left is +x in the frame of a body that looks along +z.
	var hold=func(s:float):
		if !is_instance_valid(o) or !is_instance_valid(who.node):return null
		var b=who.node.basis.orthonormalized()
		return o.transform.origin+b.x*s*side+b.y*up-b.z*side*.15
	who.reach(hold.bind(1.),hold.bind(-1.),maxf(secs,.02))

# Both hands round a pole. along() = how far from its foot, r = how thick it is
# there. The palms lie on the side that looks at the body.
static func grip(c,who,o:Node3D,along:Callable,r:float,secs:float=.5,apart:float=.06):
	var hold=func(s:float):
		if !is_instance_valid(o) or !is_instance_valid(who.node):return null
		var y=o.transform.basis.y.normalized()
		var at:Vector3=o.transform.origin+y*(along.call()+s*apart)
		var body:Vector3=who.node.position+who.node.basis.y.normalized()*.42*who.size/.3
		var out=(body-at).slide(y).normalized()
		var wide=y.cross(out)*s*r*.75
		return at+out*r*.7+wide
	who.reach(hold.bind(1.),hold.bind(-1.),secs)

# --- mission 2: a crab with a lamp in its house ------------------------------
class LitCrab:
	var c
	var p=Vector2.ZERO
	var yaw=.0
	var size=.8
	var gait=.0
	var body
	var pool
	var house
	var light
	var beams=[]
	var lit=.0
	var goal=.0
	var inside=.0
	var sit=.0
	var art
	var dark
	var token=0
	var halt=false
	func step(dt):
		lit=move_toward(lit,goal,dt*.7)
		sit=move_toward(sit,inside,dt*1.1)
		var w=c.w
		var b=w.frame(p).rotated(w.up(p),yaw)
		var bob=absf(sin(gait*TAU))*.006*size
		body.transform=Transform3D(b.scaled_local(Vector3.ONE*size),w.spot(p,-.004))
		dark.transform=Transform3D(b.scaled_local(Vector3(.62,1.,.5 if inside<=.0 else .56)*size),w.spot(p,.007))
		pool.set_instance_custom_data(0,Color(fposmod(gait,1.),.105,.0,.7))
		if house and inside>.0:
			var h=smoothstep(.0,1.,sit)
			house.transform=Transform3D(b.rotated(b.x.normalized(),-.1*h).rotated(b.z.normalized(),.05*sin(gait*TAU)*h),w.spot(p,.074*size*h+bob)+b.z*(-.05*size*h))
		var flick=.92+.06*sin(c.t*9.)+.03*sin(c.t*17.3)
		if house:
			light.light_energy=lit*flick*.42
			house.get_meta("pane").emission_energy_multiplier=.02+2.6*lit*flick
			house.get_meta("shell").set_shader_parameter("lit",lit*flick)
			var hb=house.transform.basis.orthonormalized()
			light.position=house.transform.origin+hb.y*.225*size
			for i in beams.size():
				var o=beams[i]
				var side=[1.,-1.][i]
				# Each window throws its own small square on the sand.
				var out=Vector3(sin(.62*side),.0,cos(.62*side))
				var q=w.coords(house.transform.origin+hb*out*.65*size)
				var bb=w.frame(q)
				var fwd=(hb*out-bb.y*(hb*out).dot(bb.y)).normalized()
				o.transform=Transform3D(Basis(bb.y.cross(fwd),bb.y,fwd),w.spot(q,.02))
				# Window light falls on sand. Over the water there is none to see.
				var dry=smoothstep(.0,.14,minf(w.altitude(q),w.altitude(w.coords(house.transform.origin+hb*out*1.1*size))))
				o.material_override.set_shader_parameter("gain",lit*flick*dry*.6)

static func shell_house(c,p:Vector2,yaw:float,size:float=1.)->Node3D:
	var o=node(c,at(c,p,yaw,.0))
	var art=M.find(c,"shell_house")
	# A fat top shell: turns that narrow, one lip, a door at the front.
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows=44
	var sides=40
	for j in rows+1:
		var k=float(j)/rows
		for i in sides+1:
			var a=TAU*i/sides
			var turn=fposmod(k*3.6-a/TAU,1.)
			var r=.158*pow(1.-k,.72)*(1.+.13*sin(turn*PI))+.003
			var y=.02+.25*pow(k,.92)
			st.set_uv(Vector2(float(i)/sides,k))
			st.add_vertex(Vector3(cos(a)*r,y,sin(a)*r)*size)
	for j in rows:
		for i in sides:
			var n=j*(sides+1)+i
			for v in [n,n+sides+1,n+1,n+1,n+sides+1,n+sides+2]:st.add_index(v)
	st.generate_normals()
	var coat
	if art.is_empty():
		coat=shade("res://stage_shell.gdshader")
		part(o,st.commit(),coat,Vector3.ZERO)
	else:
		coat=shade("res://stage_shell_art.gdshader",{"map":art.mat.albedo_texture,"foot":art.mesh.get_aabb().position.y,"tall":art.mesh.get_aabb().size.y,"glass":PackedVector4Array(art.row.glass)})
		M.put(o,art,size,coat)
	var pane=paint(Color(1.,.67,.26),1.,.05)
	# Dark glass until somebody lives behind it.
	pane.albedo_color=Color(.03,.022,.018)
	var frame0=paint(Color(.2,.12,.07),.95)
	# The finished shell has windows of its own, its shader lights them.
	for side in [1.,-1.] if art.is_empty() else []:
		var out=Vector3(sin(.62*side),.17,cos(.62*side)).normalized()
		var hold=Node3D.new()
		o.add_child(hold)
		hold.position=Vector3(sin(.62*side)*.139,.098,cos(.62*side)*.139)*size
		hold.basis=Basis.looking_at(-out,Vector3.UP).scaled_local(Vector3.ONE*size)
		part(hold,block(Vector3(.064,.064,.012)),pane,Vector3(0,0,.006))
		for k in 4:
			var a=k*PI*.5
			part(hold,block(Vector3(.082,.011,.02)),frame0,Vector3(-sin(a)*.036,cos(a)*.036,.01),Vector3(0,0,a))
		part(hold,block(Vector3(.006,.064,.016)),frame0,Vector3(0,0,.01))
		part(hold,block(Vector3(.064,.006,.016)),frame0,Vector3(0,0,.01))
	# Its own lamp lights the sand, never the wall it stands behind.
	for mesh in o.find_children("*","MeshInstance3D",true,false):mesh.layers=1<<19
	o.set_meta("probe","SHELL")
	o.set_meta("pane",pane)
	o.set_meta("shell",coat)
	return o

static func crab(c,p:Vector2,yaw:float,size:float=.8)->LitCrab:
	var k=LitCrab.new()
	k.c=c
	k.p=p
	k.yaw=yaw
	k.size=size
	var Art=load("res://shore_crab.gd")
	k.art=Art.new(c.g)
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=k.art.mesh
	mm.instance_count=1
	mm.set_instance_transform(0,Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO))
	k.pool=mm
	var o=MultiMeshInstance3D.new()
	o.multimesh=mm
	o.material_override=k.art.paint
	o.custom_aabb=AABB(-Vector3.ONE,Vector3.ONE*2.)
	c.stage.add_child(o)
	o.set_meta("probe","CRAB")
	k.body=o
	# Its own shade on the sand, or it hovers.
	k.dark=MeshInstance3D.new()
	var quad=PlaneMesh.new()
	quad.size=Vector2.ONE
	k.dark.mesh=quad
	k.dark.material_override=shade_mat(.72)
	k.dark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.stage.add_child(k.dark)
	drive(c,o,func():k.step(c.lapse))
	return k

static func house_crab(c,k:LitCrab,shell:Node3D):
	k.house=shell
	k.light=OmniLight3D.new()
	k.light.light_color=Color("ffae58")
	k.light.omni_range=1.9
	k.light.light_cull_mask=0xFFFFF&~(1<<19)
	k.light.omni_attenuation=1.2
	k.light.light_energy=.0
	c.stage.add_child(k.light)
	for i in 2:
		var o=MeshInstance3D.new()
		var q=PlaneMesh.new()
		q.size=Vector2(.84,1.04)*k.size
		o.mesh=q
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		o.material_override=shade("res://stage_window.gdshader")
		c.stage.add_child(o)
		k.beams.append(o)

# Crabs go sideways and stop to think about it. Behind the story card this one
# still walks on to where it was going: only a skip puts it there at once.
static func scuttle(c,k:LitCrab,to:Vector2,speed:float=.24,turn:float=PI*.5):
	k.token+=1
	var mine=k.token
	while !c.dead and !c.fast and k.token==mine and k.p.distance_to(to)>.012:
		var dt=c.lapse
		var d=to-k.p
		k.yaw=lerp_angle(k.yaw,atan2(d.x,d.y)+turn,1.-exp(-dt*3.))
		var pace=speed*(.72+.28*signf(sin(c.t*2.3+.4)))
		k.p=k.p.move_toward(to,pace*dt)
		k.gait+=pace*dt/(.21*k.size)
		await c.beat
	if k.token==mine and !c.dead:k.p=to

# --- places ------------------------------------------------------------------
# Grass lies down under whatever a scene puts on it, and stands up again when
# the scene leaves. The same pressure map feet use, four texels to a metre.
static func flatten(c,p:Vector2,yaw:float,size:Vector2):
	var m=c.w.get("meadow")
	if m==null or m.pressure==null:return
	var ax=Vector2(cos(yaw),-sin(yaw))
	var az=Vector2(sin(yaw),cos(yaw))
	var done=[]
	var reach=ceili(size.length()*2.)+2
	var base=Vector2i((p*4.+Vector2(511.5,255.5)).round())
	for y in range(-reach,reach+1):
		for x in range(-reach,reach+1):
			var at0=base+Vector2i(x,y)
			if at0.x<0 or at0.x>=1024 or at0.y<0 or at0.y>=512:continue
			var d=(Vector2(at0)-Vector2(511.5,255.5))*.25-p
			var over=maxf(absf(d.dot(ax))-size.x*.5,absf(d.dot(az))-size.y*.5)
			if over>.3:continue
			m.pressure.set_pixelv(at0,Color(.5,.5,1.-smoothstep(.0,.3,over)))
			done.append(at0)
	m.stamp.update(m.pressure)
	var keep=node(c,Transform3D.IDENTITY)
	keep.tree_exiting.connect(func():
		for at0 in done:
			if !m.marks.has(at0):m.pressure.set_pixelv(at0,Color.BLACK)
		m.stamp.update(m.pressure))

# The world direction that meets the picture at x,y (0..1 of the whole frame).
static func ray(c,row:Dictionary,x:float,y:float)->Dictionary:
	var one=c.resolve(row)
	var kept:float=c.pull
	c.pull=c.pull_for(one)
	var eye:Vector3=c.eye_of(one)
	c.pull=kept
	var up:Vector3=c.w.up(one.p)
	var b=Basis.looking_at(up*(c.w.R+one.base+one.h)-eye,up)
	var tall=tan(deg_to_rad(one.fov)*.5)
	return {"eye":eye,"dir":(b*Vector3((x*2.-1.)*tall*16./9.,(1.-y*2.)*tall,-1.)).normalized()}

# A brow with a free view out over the water and nothing but grass behind it.
static func brow(c,top:Vector2,near:float=3.,far:float=11.)->Dictionary:
	var best=INF
	var out={"p":top+Vector2(0,near),"view":Vector2(0,1)}
	var r=near
	while r<=far:
		for k in 28:
			var off=Vector2.from_angle(k*TAU/28.+r)
			var p=top+off*r
			if !c.w.passable(p) or absf(p.y)>c.w.latitude_cap-5.:continue
			var h=c.w.altitude(p)
			if h<.5:continue
			for turn in [-1.2,-.8,-.4,.0,.4,.8,1.2]:
				var view=off.rotated(turn)
				var side=Vector2(-view.y,view.x)
				var cost=r*.05+.2*absf(turn)-.35*minf(h,3.)
				for q in [side*1.3,-side*1.3,view*1.2,-view*1.2]:cost+=3.*absf(c.w.altitude(p+q)-h)
				for d in [2.,4.,6.,8.]:cost+=2.*maxf(.0,absf(c.w.altitude(p-view*d)-h)-.25)
				for d in [3.,5.,8.,11.,14.,18.]:
					var e=c.w.altitude(p+view*d)
					cost+=1.2*maxf(.0,e-h+.1)
					if d>6. and e<-.05:cost-=.8
				for b in c.w.occupied:
					var l=b[0]-p
					var deep=l.dot(view)
					if deep>-10. and deep<13.:cost+=4.*(1.-smoothstep(.0,1.2,absf(l.dot(side))-b[1]-.6-.18*maxf(.0,deep)))
				if cost<best:
					best=cost
					out={"p":p,"view":view}
		r+=1.
	if OS.get_cmdline_user_args().has("--test-run"):print("STAGE brow ",out.p," from ",top," cost ",snappedf(best,.01)," high ",snappedf(c.w.altitude(out.p),.01))
	return out

# The way the land falls from a high place, with sea at the end of the view.
static func overlook(c,p:Vector2)->Vector2:
	var best=-INF
	var out=Vector2(0,-1)
	var h=c.w.altitude(p)
	for k in 32:
		var dir=Vector2.from_angle(k*TAU/32.)
		var score=.0
		for spread in [-.3,.0,.3]:
			for d in [1.5,3.,5.,8.,12.,17.,23.]:
				var e=c.w.altitude(p+dir.rotated(spread)*d)
				score+=clampf(h-e,-1.6,1.4)
				if d>4. and e<-.05:score+=.7
				if e>h+.2:score-=1.4
		score-=.2*dir.y
		if score>best:
			best=score
			out=dir
	return out

static func right_of(yaw:float)->Vector2:
	return Vector2(cos(yaw),-sin(yaw))

# From the lens toward the picture.
static func into(yaw:float)->Vector2:
	return Vector2(-sin(yaw),-cos(yaw))

static func memory(c,key:String,plain):
	var m=c.g.mission
	if m and m.get("state") is Dictionary:
		var row=m.state.get("memory",{})
		if row is Dictionary and row.has(key):return row[key]
	return plain

static func place(c,kind:String,gain:float=.14):
	if c.has_method("place"):c.place(kind,gain)

# A shot written the way a cameraman says it: stand here, look there.
static func shot(c,from:Vector2,h0:float,to:Vector2,h1:float,extra:Dictionary={})->Dictionary:
	var w=c.w
	# A dune in the way: the lens climbs until it looks over it.
	if !extra.get("low",false):
		for i in 34:
			if sees(c,from,h0,to,minf(h1,.14)) and extra.get("over",[]).all(func(q):return sees(c,from,h0,q,.1)):break
			h0+=.12
	var eye:Vector3=w.spot(from,h0)
	var aim:Vector3=w.spot(to,h1)
	var b:Basis=w.frame(to)
	var v=eye-aim
	var n=v.normalized()
	var row={"p":aim,"h":.0,"d":v.length(),"yaw":atan2(n.dot(b.x),n.dot(b.z)),"pitch":rad_to_deg(asin(clampf(n.dot(b.y),-1.,1.)))}
	row.merge(extra,true)
	row.erase("low")
	row.erase("over")
	return row

static func radius_of(c,p:Vector2)->float:
	for q in c.w.occupied:
		if q[0].distance_to(p)<.3:return q[1]
	return 1.2

# A lantern already in the air when the picture opens.
static func aloft(c,p:Vector2,h:float,size:float,speed:float=1.):
	var row=c.lamp(p,h,size)
	row.power=1.
	row.born=c.t
	row.free=true
	row.speed=speed
	return row

static func home_fire(c)->Vector2:
	return c.meadow(c.g.BASE+Vector2(3.2,1.6),1.7,9.)

# A light on the edge of the world. It climbs straight up, slower than wind.
static func far_lamp(c,p:Vector2,size:float,climb:float)->Dictionary:
	var row=c.lamp(p,.0,size)
	var foot:Vector3=c.w.spot(p,.1)
	var up:Vector3=c.w.up(p)
	var t0=c.t
	row.at=foot
	drive(c,c.stage,func():
		var k=c.t-t0
		row.at=foot+up*climb*(k-1.6*(1.-exp(-k/1.6)))+up.cross(Vector3.UP).normalized()*.05*sin(k*.5))
	return row

# These people are the picture: nobody of them steps aside for the lens.
static func stars(c,list=null):
	for a in (c.actors if list==null else list):a.star=true

# The beach a camera can work on: level sand to both sides, open water ahead,
# no dune, wall or roof between the people and a lens standing behind them.
# For the length of the scene its banks are worn down (stage_ground.gd), also
# where a player has torn the coast. bed=false: only look, touch nothing.
static func stage_shore(c,near:Vector2,behind:float=7.,reach:float=36.,bed:bool=true)->Dictionary:
	var w=c.w
	var best=INF
	var out={}
	for ring in int(reach/1.1):
		for k in 26:
			var p=near+Vector2.from_angle(k*TAU/26.+ring*.41)*(2.+ring*1.1)
			if absf(p.y)>w.latitude_cap-4.:continue
			var h=w.altitude(p)
			if h<.14 or h>.62 or !w.passable(p):continue
			var room=.0
			for q in w.occupied:room+=1.-smoothstep(.0,2.2,q[0].distance_to(p)-q[1])
			if room>.9:continue
			for j in 16:
				var sea=Vector2.from_angle(j*TAU/16.)
				if w.altitude(p+sea*2.4)>-.05:continue
				var side=Vector2(-sea.y,sea.x)
				var wide=.0
				for spread in [-.5,-.25,.0,.25,.5]:
					for d in [3.4,5.,7.,9.5,12.,15.]:
						if w.altitude(p+sea.rotated(spread)*d)<-.05:wide+=1./30.
						else:break
				if wide<.6:continue
				var cost=ring*.035-wide*1.6+room*1.5-.25*absf(sea.x)
				for x in [-2.4,-1.2,1.2,2.4]:
					cost+=absf(w.altitude(p+side*x)-h)*(1.5 if absf(x)<2. else .9)
					cost+=maxf(.0,absf(w.altitude(p+side*x-sea*1.4)-w.altitude(p-sea*1.4))-.05)
				for d in [1.,2.,3.,4.5,6.,7.5]:
					if d<=behind+.6:
						for x in [-.8,.8]:cost+=2.*maxf(.0,w.altitude(p-sea*d+side*x)-h-.22-.13*d)
				for q in w.occupied:cost+=2.*(1.-smoothstep(.0,1.2,q[0].distance_to(p-sea*behind*.6)-q[1]-behind*.32))
				if cost<best:
					best=cost
					out={"p":p,"sea":sea,"side":side,"yaw":c.behind(sea),"open":wide}
	if out.is_empty():out=c.shore(near)
	if bed:Ground.beach(c,[[out.p-out.side*3.2,out.p+out.side*3.2,3.6],[out.p,out.p-out.sea*clampf(behind-1.,2.5,6.),3.4]])
	out.edge=out.p
	for i in 40:
		out.edge=out.p+out.sea*i*.1
		if w.altitude(out.edge)<.05:break
	out.berth=out.edge
	for i in 40:
		out.berth=out.edge+out.sea*i*.1
		if w.altitude(out.berth)<-.26:break
	# The top of the bank: flat behind, the whole sea in front.
	var top=-INF
	for i in 36:top=maxf(top,w.altitude(out.p-out.sea*i*.1))
	for i in 36:
		out.crest=out.p-out.sea*i*.1
		if w.altitude(out.crest)>=top-.05:break
	if OS.get_cmdline_user_args().has("--test-run"):print("STAGE shore ",out.p," from ",near," cost ",snappedf(best,.01)," along ",[-2.4,-1.2,.0,1.2,2.4].map(func(x):return snappedf(w.altitude(out.p+out.side*x),.01))," back ",[1.,2.,3.5,5.,7.].map(func(d):return snappedf(w.altitude(out.p-out.sea*d),.01)))
	return out

# The side of a house with nothing in front of it for a lens or a walk.
static func open_side(c,home:Vector2,r:float,want:float,far:float=6.)->float:
	var best=INF
	var out=want
	var h=c.w.altitude(home)
	for k in 32:
		var yaw=want+k*TAU/32.
		var dir=-into(yaw)
		var right=right_of(yaw)
		var cost=.35*absf(wrapf(yaw-want,-PI,PI))
		for d in [1.,2.,3.,4.,5.,far]:
			for x in [-1.5,.0,1.5]:
				var q=home+dir*(r+d)+right*x
				cost+=absf(c.w.altitude(q)-h)*.8
				if c.w.altitude(q)<.1:cost+=.6
				for b in c.w.occupied:
					if b[0].distance_to(home)>.3:cost+=2.*(1.-smoothstep(.0,1.,b[0].distance_to(q)-b[1]))
		if cost<best:
			best=cost
			out=yaw
	return out

# A place near `top` for a tall pole with a wide cloth on its right: the
# outward side is open for a lens, and nothing grows through the cloth.
static func flag_place(c,top:Vector2,want:Vector2)->Dictionary:
	var best=INF
	var out={"p":want,"yaw":.0}
	for ring in 5:
		for k in 24:
			var off=Vector2.from_angle(k*TAU/24.)
			var p=top+off*(2.4+ring*.7)
			if !c.w.passable(p):continue
			for turn in [-.5,-.25,.0,.25,.5]:
				var yaw=atan2(off.x,off.y)+turn
				var dir=-into(yaw)
				var right=right_of(yaw)
				var cost=ring*.25+absf(turn)*.6+.12*p.distance_to(want)
				var h=c.w.altitude(p)
				for b in c.w.occupied:
					for x in [.0,1.,2.,3.]:cost+=4.*(1.-smoothstep(.0,.7,b[0].distance_to(p+right*x)-b[1]))
					for d in [1.5,3.,4.5,6.,7.]:cost+=4.*(1.-smoothstep(.0,.9,b[0].distance_to(p+dir*d+right*.6)-b[1]))
				for d in [1.5,3.,4.5,6.,7.]:cost+=1.2*maxf(.0,absf(c.w.altitude(p+dir*d)-h)-.12)
				if cost<best:
					best=cost
					out={"p":p,"yaw":yaw}
	return out

# Like c.clear, and also the big trees and palisades that belong to the
# weather's own list. They come back with everything else.
static func clear(c,p:Vector2,r:float,fences:bool=true):
	c.clear(p,r)
	for o in c.g.climate.woods:
		if !is_instance_valid(o.node) or o.p.distance_to(p)>r or !o.node.visible:continue
		if o.kind=="stockade" and !fences:continue
		c.hidden_units.append([o.node,true])
		o.node.visible=false

# The houses and towers that stand where the lens has to go, all but the one at `home`.
# Gone for the whole scene: a roof must not come or go before one's eyes.
static var S_TESTS=OS.get_cmdline_user_args().has("--test-run")
static func vacate(c,home:Vector2,p:Vector2,r:float):
	var lights=[]
	for b in c.g.dwellings+c.g.climate.towers:
		var body=b.get("tower",b.node)
		if !is_instance_valid(body) or !body.visible or b.p.distance_to(home)<.6 or b.p.distance_to(p)>r:continue
		if S_TESTS:print("WAY ",c.id," does without ",b.p)
		c.hidden_units.append([body,true])
		body.visible=false
		if !b.has("tower"):continue
		# Climate shows and hides its fire every frame: under the ground with it.
		lights.append([b,b.node.transform])
		b.node.transform=Transform3D(b.node.basis.scaled(Vector3.ONE*.001),b.node.position*.8)
	if S_TESTS:print("WAY ",c.id," looked round ",p)
	if lights.is_empty():return
	node(c,Transform3D.IDENTITY).tree_exiting.connect(func():
		for q in lights:
			if is_instance_valid(q[0].node):q[0].node.transform=q[1])

# Can an eye h0 above one place see a point h1 above another, over the land?
static func sees(c,from:Vector2,h0:float,to:Vector2,h1:float)->bool:
	var w=c.w
	var a:Vector3=w.spot(from,h0)
	var b:Vector3=w.spot(to,h1)
	for i in range(1,30):
		var q=a.lerp(b,i/30.)
		if q.length()-w.R<w.altitude(w.coords(q))-.01:return false
	return true

# Open water that a high place really looks down on. {"p","dir","side","n"}
static func vista(c,from:Vector2,h:float,want:Vector2,wide:float=4.5)->Dictionary:
	var best=-INF
	var out={"p":from+want*14.,"dir":want}
	for k in 17:
		var dir=want.rotated(((k+1)/2)*.13*(1. if k%2 else -1.))
		var side=Vector2(-dir.y,dir.x)
		var d=5.
		while d<26.:
			var q=from+dir*d
			var score=.0
			for x in [-1.,-.6,-.3,.0,.3,.6,1.]:
				for y in [-1.4,.0,1.6]:
					var o=q+side*x*wide+dir*y
					if c.w.altitude(o)<-.22 and sees(c,from,h,o,.25):score+=1.
			score-=absf(d-13.)*.14+(k+1)/2*.1
			if score>best:
				best=score
				out={"p":q,"dir":dir,"n":score}
			d+=1.
	out.side=Vector2(-out.dir.y,out.dir.x)
	return out
