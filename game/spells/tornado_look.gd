extends RefCounted
# A gale with a body: the air is marched through a small repeating volume
# (gale_funnel.gdshader), planks, stones, straw and leaves ride round it and are
# thrown out. It takes on the ground it stands on: grass, sand, snow, ash, sea.
# Picture only. Warning, reach, hits and flights stay in rites.gd and twister.gd:
#   .00 dust runs inward and the funnel comes down   .89 it touches the ground, the hit
#   3.45 the last rider is let go, the column thins into a rope, tears and drifts off
var life=10.5
const GONE=5.9
const FUNNEL=preload("res://spells/gale_funnel.gdshader")
const BITS=preload("res://spells/gale_bits.gdshader")
const SHADE=preload("res://spells/gale_shadow.gdshader")
const LENS=preload("res://spells/gale_lens.gdshader")
const AIR=preload("res://spells/gale_air.png")
const TALL=10.4
const GIRTH=6.4
const TOUCH=.89
const PIECES=84
const BURST=40
#             rim             core            foot
const TONES={
	"grass":[Color("8a7859"),Color("36281a"),Color("826d4b")],
	"sand":[Color("cda878"),Color("6e4c2f"),Color("c9a26d")],
	"snow":[Color("dfe6ee"),Color("7d8da1"),Color("f1f5fa")],
	"ash":[Color("75706b"),Color("2c2928"),Color("6d6660")],
	"sea":[Color("b4c6cd"),Color("4c6672"),Color("eef5f6")],
}
const LEAVES=["5f7d2b","7f9438","9a8a3a","49651f","b08a45"]
var kit
var c
var hull
var ride
var shade
var focus
static var tube
static var kinds
var mats=[]
var pieces=[]
var due=0
var squeeze=1.
var token=.0
var ground=.0
var wet=.0
var white=.0
var bare=.0
var high=.0

# What the place is made of, in shares.
static func soil(g,p:Vector2)->Dictionary:
	var w=g.world
	var h=.0
	for i in 9:h+=w.altitude(p+(Vector2.from_angle(i*TAU/8.)*1.6 if i else Vector2.ZERO))/9.
	var s=g.climate.state
	var dress=w.match_map.country.get("dress",[.0,.0]) if w.match_map.has("country") else [.0,.0]
	return {"sea":1.-smoothstep(-.12,.10,h),"sand":maxf(1.-smoothstep(.30,.80,h),float(dress[0])),"snow":clampf(s.z,.0,1.),"ash":clampf(maxf(float(dress[1]),s.y),.0,1.)}

static func tones(mix0:Dictionary)->Array:
	var out=[]
	for i in 3:
		var t:Color=TONES.grass[i].srgb_to_linear()
		for id in ["sand","ash","snow","sea"]:t=t.lerp(TONES[id][i].srgb_to_linear(),mix0[id])
		out.append(Vector3(t.r,t.g,t.b))
	return out

func windup(kit0,c0):
	var tone=tones(soil(kit0.g,c0.p))
	var dust=Color(tone[2].x,tone[2].y,tone[2].z).linear_to_srgb()
	kit0.task(c0.seconds,13.,func(t):
		var d=Vector2.from_angle(kit0.rng.randf()*TAU)
		var q=c0.p+d*kit0.rnd(2.5,kit0.g.A.ACTIONS.gale.radius)
		kit0.card(kit0.DUST,kit0.at(q,.12),kit0.dir(q,-d*(1.2+2.*t),.05),.25,.8,.9,dust,.30,.9,.0,kit0.rnd(-.4,.4)))

func setup(kit0,c0):
	kit=kit0
	c=c0
	var w=kit.w
	var p:Vector2=c.p
	var mix0=soil(kit.g,p)
	wet=mix0.sea
	white=mix0.snow*(1.-wet)
	bare=maxf(mix0.sand,mix0.ash)
	squeeze=cos(p.y/w.R)
	token=fposmod(c.token*.618033988,1.)*TAU
	ground=maxf(.0,w.altitude(p))
	for i in 16:high=maxf(high,maxf(.0,w.altitude(p+Vector2.from_angle(i*2.4)*(1.1+.24*i)))-ground)
	var frame:Basis=w.frame(p)
	var up:Vector3=w.up(p)
	var tone=tones(mix0)
	var drum=CylinderMesh.new()
	drum.top_radius=1.
	drum.bottom_radius=1.
	drum.height=1.
	drum.radial_segments=20
	drum.rings=0
	var m=paint(FUNNEL)
	m.render_priority=1
	m.set_shader_parameter("air",AIR)
	m.set_shader_parameter("field",w.tex)
	m.set_shader_parameter("anchor",p)
	m.set_shader_parameter("rise",minf(high,3.))
	m.set_shader_parameter("girth",GIRTH)
	m.set_shader_parameter("rim_tone",tone[0])
	m.set_shader_parameter("core_tone",tone[1])
	m.set_shader_parameter("foot_tone",tone[2])
	m.set_shader_parameter("wet",wet)
	kit.mats.append(m)
	hull=MeshInstance3D.new()
	hull.mesh=drum
	hull.material_override=m
	hull.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A little wider than the cylinder the shader reckons with: its sides are flat.
	hull.transform=Transform3D(frame.scaled_local(Vector3(GIRTH*1.03,TALL+3.2,GIRTH*1.03)),up*(w.R+ground+(TALL-2.6)*.5+.1))
	kit.add_child(hull)
	shade=MeshInstance3D.new()
	shade.mesh=sleeve()
	shade.material_override=paint(SHADE)
	shade.material_override.set_shader_parameter("air",AIR)
	shade.custom_aabb=AABB(Vector3.ONE*-64.,Vector3.ONE*128.)
	shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shade.visible=wet<.5
	kit.add_child(shade)
	focus=MeshInstance3D.new()
	focus.mesh=sleeve()
	focus.material_override=paint(LENS)
	focus.material_override.render_priority=preload("res://lens.gd").LAST
	focus.custom_aabb=shade.custom_aabb
	focus.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.add_child(focus)
	_load(w)
	var wait=maxf(.0,TOUCH-c.age)
	if c.age<.7:
		# The warning: blades of wind run round the true rim until it breaks.
		kit.edge("wind",p,c.r,wait+.45,1.6-.7*kit.dark(),.0,.12,.4,Color.WHITE,.0,kit.rng.randf()*TAU,-2.6)
	if c.age<.9:
		if wet>.5:
			for j in kit.many(46):
				var d=Vector2.from_angle(kit.rng.randf()*TAU)
				kit.card(kit.WATER,kit.at(p+d*kit.rnd(.4,1.3),.1),kit.dir(p,(d+d.orthogonal())*kit.rnd(1.5,4.4),kit.rnd(1.6,4.2)),.25,kit.rnd(.7,1.2),kit.rnd(.7,1.1),Color(.86,.93,.95),.8,.9,-4.6,kit.rnd(-.6,.6),.0,wait+kit.rng.randf()*.3)
	if wet<.5 and white<.4:kit.mark("swept",p,c.dir.angle(),Vector2.ONE*c.r*2.1,34.,.9,14.,Color.WHITE,.42,.0,1.,wait)
	step(c.age,.0)

# Stone, plank and leaf in one mesh; the shader shows the one a piece asks for.
static func shapes()->Mesh:
	if kinds:return kinds
	var box=BoxMesh.new()
	box.size=Vector3.ONE
	var blade=PlaneMesh.new()
	blade.size=Vector2.ONE
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n=0
	for m in [preload("res://spells/spell_kit.gd").rock_mesh(),box,blade]:
		var arr=m.surface_get_arrays(0)
		var idx=arr[Mesh.ARRAY_INDEX]
		if idx==null or idx.is_empty():idx=range(arr[Mesh.ARRAY_VERTEX].size())
		for i in idx:
			st.set_normal(arr[Mesh.ARRAY_NORMAL][i])
			st.set_uv(Vector2(n,.0))
			st.add_vertex(arr[Mesh.ARRAY_VERTEX][i])
		n+=1
	kinds=st.commit()
	return kinds

# Two sleeves of 18 by 16 steps for the shadow alone.
static func sleeve()->Mesh:
	if tube:return tube
	var v=PackedVector3Array()
	var uv=PackedVector2Array()
	var idx=PackedInt32Array()
	for s in 2:
		for j in 17:
			for i in 19:
				v.append(Vector3(i/18.,j/16.,s))
				uv.append(Vector2(i/18.,j/16.))
				if i==18 or j==16:continue
				var n=s*323+j*19+i
				idx.append_array(PackedInt32Array([n,n+1,n+19,n+1,n+20,n+19]))
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v
	arr[Mesh.ARRAY_TEX_UV]=uv
	arr[Mesh.ARRAY_INDEX]=idx
	tube=ArrayMesh.new()
	tube.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return tube

func paint(shader):
	var m=ShaderMaterial.new()
	m.shader=shader
	m.set_shader_parameter("turf",kit.w.frame(c.p))
	m.set_shader_parameter("lift",kit.w.R+ground)
	m.set_shader_parameter("token",token)
	m.set_shader_parameter("heading",c.dir)
	m.set_shader_parameter("squeeze",squeeze)
	m.set_shader_parameter("slim",lerpf(1.,.80,wet))
	mats.append(m)
	return m

func _leaf()->Color:return Color(LEAVES[kit.rng.randi()%5]) if bare<.6 else Color("a5894e")

# What it picks up: a third stones and clods, some wood, the rest straw and leaves.
func _load(w):
	if wet>.5:return
	var n=kit.many(PIECES)
	for j in n:
		var kind=j%6
		var size=Vector3.ONE*kit.rnd(.05,.12)
		var tint=Color("6b5539") if white<.5 else Color("e4ebf2")
		var form=.0
		if kind==0:
			size=Vector3(kit.rnd(.05,.08),.022,kit.rnd(.22,.42))
			tint=Color("6d5133").lerp(Color("8a6b45"),kit.rng.randf())
			form=1.
		elif kind==1 and white<.5:
			size=Vector3(.018,.012,kit.rnd(.16,.30))
			tint=Color("c2a35a")
			form=1.
		elif kind>3 and white<.5:
			size=Vector3(.13,.012,.08)*kit.rnd(.7,1.35)
			tint=_leaf()
			form=2.
		else:size.y*=.8
		var born=lerpf(TOUCH-.12,2.35,pow(float(j)/n,1.25))
		var secs=kit.rnd(.95,1.55)
		if born+secs<c.age:continue
		pieces.append({"b":born,"s":secs,"a":kit.rng.randf()*TAU,"size":size,"top":kit.rnd(1.6,6.8),"ring":kit.rnd(.85,1.30),"from":kit.rnd(1.2,3.8),"turn":kit.rnd(5.2,7.6),"tint":tint,"shape":form})
	# The first blow throws the loose leaves outward, a few on every frame.
	for j in kit.many(int(BURST*(1.-white))):
		var born=TOUCH-.1+.3*float(j)/BURST
		if born+.15<c.age:continue
		var a=kit.rng.randf()*TAU
		var out=(Vector2.from_angle(a)+Vector2.from_angle(a+PI*.5)*.8)*kit.rnd(3.,7.)
		pieces.append({"b":born,"s":.15,"a":a,"size":Vector3(.13,.012,.08)*kit.rnd(.7,1.35),"top":kit.rnd(.1,.6),"ring":kit.rnd(.5,1.1),"from":kit.rnd(.4,1.4),"turn":5.,"tint":_leaf(),"shape":2.,"v":Vector3(out.x,kit.rnd(2.,5.4),out.y)})
	if pieces.is_empty():return
	pieces.sort_custom(func(a,b):return a.b+a.s<b.b+b.s)
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=true
	mm.mesh=shapes()
	mm.instance_count=pieces.size()
	for i in pieces.size():
		var o=pieces[i]
		mm.set_instance_transform(i,Transform3D(Basis(Vector3(o.b,o.s,o.a),o.size,Vector3(o.top,o.ring,o.from)),Vector3.ZERO))
		mm.set_instance_custom_data(i,Color(o.turn,kit.rnd(-9.,9.),kit.rng.randf(),o.shape))
		var t=o.tint.srgb_to_linear()
		mm.set_instance_color(i,t)
	ride=MultiMeshInstance3D.new()
	ride.multimesh=mm
	ride.material_override=paint(BITS)
	ride.custom_aabb=AABB(Vector3.ONE*-64.,Vector3.ONE*128.)
	ride.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.add_child(ride)

# The same sums as gale_shape.gdshaderinc and gale_bits.gdshader.
func axis(h:float,t:float)->Vector2:
	var s=h/8.2
	var q=s*Vector2(.62*sin(1.37*t+2.6*s+token),.46*cos(2.8*s+1.12*t-token))-c.dir*(s*s*.95)
	q+=smoothstep(.2,2.4,h)*.13*Vector2(sin(1.55*h-3.3*t+token),cos(1.27*h-2.8*t))
	return q*Vector2(squeeze,1.)

func seat(o,t:float)->Vector3:
	var k=(t-o.b)/o.s
	var h=.10+o.top*k*k*(3.-2.*k)
	var ring=lerpf(o.from,(.90+.70*exp(-h*1.5)+3.2*pow(h/TALL,1.7))*o.ring,smoothstep(.0,.42,k))
	var q=axis(h,t)*smoothstep(.0,.3,k)+Vector2.from_angle(o.a+o.turn*(t-o.b)*(.55+.45*k))*ring
	return Vector3(q.x,h,q.y)

# The ride ends: from here the piece flies on at its own pace, lands and lies.
func let_go(i:int):
	var o=pieces[i]
	var t=o.b+o.s
	var q=seat(o,t-.0001)
	var v=(q-seat(o,t-.02))/.0199
	var out=Vector2(q.x,q.z).normalized()
	v=Vector3(v.x+out.x*1.8,clampf(v.y,.0,2.4)+.6,v.z+out.y*1.8).limit_length(8.)
	var leaf=o.shape>1.5
	if leaf:v*=.8
	if o.has("v"):v=o.v
	var at=_place(q)
	var drag=1.5 if leaf else .12
	var w=kit.w
	var T=.1
	while T<3.6:
		var p=at+v*(1.-exp(-drag*T))/drag
		p.y-=(1.05 if leaf else 4.6)*T*T
		var over=p.y+(p.x*p.x+p.z*p.z)/(2.*(w.R+ground))
		# Only its last stretch asks the land.
		if over<high+.8 and over<maxf(.0,w.altitude(c.p+Vector2(p.x/squeeze,p.z)))-ground+.01:break
		T+=.06
	ride.multimesh.set_instance_transform(i,Transform3D(Basis(v,o.size,Vector3(t,T,-1.)),at))

func _place(q:Vector3)->Vector3:
	var lift=kit.w.R+ground
	var wide=(lift+q.y)/lift
	return Vector3(q.x*wide,q.y-(q.x*q.x+q.z*q.z)/(2.*lift),q.z*wide)

func step(age,_dt):
	for m in mats:m.set_shader_parameter("age",age)
	# Nobody sees it from behind the planet; from high up longer strides will do.
	var w=kit.w
	var eye:Vector3=kit.g.cam.position
	var seen=w.up(c.p).dot(eye)>w.R-11.
	if age>GONE:
		hull.visible=false
		shade.visible=false
		focus.visible=false
		return
	hull.visible=seen
	shade.visible=seen and wet<.5
	focus.visible=seen
	if !seen:return
	var m=mats[0]
	var far=eye.distance_to(hull.position)
	m.set_shader_parameter("stride",(1.4 if kit.g.settings and kit.g.settings.video.quality=="Low" else 1.)*(1.+.45*smoothstep(17.,12.,far)+.95*smoothstep(7.,4.,far)+.7*smoothstep(22.,55.,far)))
	var fall=clampf((age-.06)/.84,.0,1.)
	var stage=Vector4(smoothstep(.0,.6,age),fall*fall*(3.-2.*fall),smoothstep(3.4,4.75,age),clampf((age-4.0)/1.8,.0,1.))
	m.set_shader_parameter("stage",stage)
	shade.material_override.set_shader_parameter("stage",stage)
	focus.material_override.set_shader_parameter("stage",stage)
	m.set_shader_parameter("night",kit.dark())
	m.set_shader_parameter("dusk",clampf(kit.g.climate.dusk,.0,1.))
	var air=kit.g.sky.environment
	var veil=air.fog_light_color.srgb_to_linear()*air.fog_light_energy
	m.set_shader_parameter("haze",Vector4(veil.r,veil.g,veil.b,air.fog_density if air.fog_enabled else .0))
	var k=clampf((age-TOUCH+.04)/.80,.0,1.)
	m.set_shader_parameter("front",Vector2(.5+4.3*(1.-(1.-k)*(1.-k)),smoothstep(.0,.10,k)*pow(1.-k,1.1)))
	m.set_shader_parameter("skirt",lerpf(c.r,3.0,smoothstep(1.3,2.3,age)))
	while due<pieces.size() and pieces[due].b+pieces[due].s<=age:
		let_go(due)
		due+=1

func finish():
	for m in mats:kit.mats.erase(m)
	for o in [hull,ride,shade,focus]:
		if is_instance_valid(o):o.queue_free()
	hull=null
	ride=null
	shade=null
	focus=null
