extends RefCounted
# The whirlpool as it was before the look "undertow_sea" (looks.gd): drawn while that is off.
# The ground drops, the sea folds in from the rim and turns: a hollow of dark water,
# three foam arms, planks and leaves going round.
const WHIRL=preload("res://spells/whirl_44.gdshader")
const FOAM=Color(.90,.96,.98)
var life=9.5
var k
var c
var disc
var mat
var wood
var spin=.0
var bits=[]

func windup(kit,ct):
	kit.task(ct.seconds,34.,func(t):
		var a=kit.rng.randf()*TAU
		var d=Vector2.from_angle(a)
		var q=ct.p+d*kit.rnd(1.6,3.9)
		var wet=kit.w.altitude(q)<.05
		var v=kit.dir(q,(-d*1.5+d.orthogonal()*1.2)*(.5+t),.25)
		kit.card(kit.WATER if wet else kit.DUST,kit.at(q,.06),v,.10,.36,.8,FOAM if wet else Color(.33,.28,.19),.6,1.4,-.4))

static func warm(kit)->Array:
	var o=MeshInstance3D.new()
	var m=PlaneMesh.new()
	o.mesh=m
	var s=ShaderMaterial.new()
	s.shader=WHIRL
	s.set_shader_parameter("grain",kit.grain())
	o.material_override=s
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return [o]

func setup(kit,ct):
	k=kit
	c=ct
	# White water by day, sea green under the moon.
	var foam=FOAM.lerp(Color(.34,.60,.74),kit.dark())
	# From the first frame: foam arms lie over land and sea alike and are drawn to the middle.
	var sign0=kit.edge("eddy",c.p,c.r,1.7,.40+.22*kit.dark(),.0,.08,.8,Color.WHITE,.0,kit.rng.randf()*TAU,1.5)
	if !sign0.is_empty():
		sign0.a=.85
		sign0.grow=Vector2.ONE*1.12
		sign0.span=1.2
		# Foam belongs on the sea and the low shore, not on grass or down a cliff.
		sign0.node.position=kit.w.up(c.p)*(kit.w.R-.08)
		sign0.depth=.9
		sign0.node.size.y=.9
	# On land the reach shows as earth that starts to slide toward the middle.
	kit.task(1.1,48.,func(t):
		var d=Vector2.from_angle(kit.rng.randf()*TAU)
		var q=c.p+d*c.r*kit.rnd(.90,1.)
		if kit.w.altitude(q)<.35:return
		kit.card(kit.DUST,kit.at(q,.08),kit.dir(q,-d*kit.rnd(.8,1.6)+d.orthogonal()*.9,.25),.20,kit.rnd(.55,.9),kit.rnd(.8,1.2),Color(.47,.39,.26),.62*(1.-.5*t),1.6,.0,kit.rnd(-.8,.8)))
	disc=MeshInstance3D.new()
	var m=PlaneMesh.new()
	m.size=Vector2.ONE*2.*c.r*.94
	m.subdivide_width=18
	m.subdivide_depth=18
	disc.mesh=m
	mat=ShaderMaterial.new()
	mat.shader=WHIRL
	mat.set_shader_parameter("grain",kit.grain())
	mat.set_shader_parameter("power",.0)
	mat.set_shader_parameter("night",kit.dark())
	mat.set_shader_parameter("froth",kit.knob("froth",.78))
	disc.material_override=mat
	disc.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.transform=Transform3D(kit.w.frame(c.p),kit.w.up(c.p)*(kit.w.R+.075))
	kit.add_child(disc)
	wood=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	var box=BoxMesh.new()
	box.size=Vector3(.52,.055,.10)
	mm.mesh=box
	mm.instance_count=22
	wood.multimesh=mm
	var paint=StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo=true
	paint.roughness=.7
	wood.material_override=preload("res://land_coat.gd").over(paint)
	wood.transform=disc.transform
	kit.add_child(wood)
	for j in 22:
		var leafy=j>8
		bits.append([kit.rnd(.9,c.r*.86),kit.rng.randf()*TAU,kit.rnd(.8,1.2),Vector3(.34,.5,1.1) if leafy else Vector3(kit.rnd(.6,1.3),1.,kit.rnd(.7,1.3)),kit.rnd(-1.,1.)])
		mm.set_instance_color(j,Color("5d7a2c") if leafy else Color("6e4c2c").lightened(kit.rng.randf()*.2))
	# The rim gives way: clods and a wall of water falling inward.
	for j in kit.many(20):
		var d=Vector2.from_angle(j*TAU/20.)
		var q=c.p+d*c.r*.72
		if kit.w.altitude(q)>.1:kit.throw(q,.1,kit.dir(q,-d*1.4,kit.rnd(.6,2.2)),Vector3.ONE*kit.rnd(.12,.3),3.5,Color("6b5236"))
	kit.task(1.5,64.,func(t):
		var d=Vector2.from_angle(kit.rng.randf()*TAU)
		var q=c.p+d*c.r*lerpf(.92,.45,t)
		kit.card(kit.WATER,kit.at(q,.05),kit.dir(q,-d*kit.rnd(1.4,3.4)+d.orthogonal()*1.6,kit.rnd(1.,3.1)*(1.-.4*t)),.24,kit.rnd(.5,1.0),kit.rnd(.45,.8),foam,.80,.8,-5.6,kit.rnd(-1.,1.))
		kit.card(kit.SPARK,kit.at(q,.08),kit.dir(q,-d*kit.rnd(1.,3.)+d.orthogonal()*2.4,kit.rnd(1.6,3.8)),.035,.02,kit.rnd(.5,.8),Color(.9,1.05,1.15)*(1.-.45*k.dark()),.8,.6,-6.),.18)
	kit.task(6.,11.,func(t):
		var d=Vector2.from_angle(kit.rng.randf()*TAU)
		var q=c.p+d*kit.rnd(.3,1.1)
		kit.card(kit.WATER,kit.at(q,.03),kit.dir(q,d.orthogonal()*1.4,kit.rnd(.5,1.3)),.14,.42,.5,foam,.5*(1.-t),1.,-3.),1.2)
	var f=kit.mark("pressed",c.p,.7,Vector2.ONE*c.r*2.7,46.,.6,16.,Color(.42,.50,.55),.9,.0,1.,.5,1.6)
	if !f.is_empty():
		f.grow=Vector2.ONE*.5
		f.span=2.2

func step(age,dt):
	var p=smoothstep(.0,.5,age)*(1.-smoothstep(6.2,9.2,age))
	spin+=dt*lerpf(4.4,.7,smoothstep(.8,8.5,age))
	mat.set_shader_parameter("power",p)
	mat.set_shader_parameter("turn",spin)
	mat.set_shader_parameter("age",age)
	var mm=wood.multimesh
	for j in bits.size():
		var b=bits[j]
		var r=b[0]*lerpf(1.,.42,smoothstep(.6,6.5,age)*(1. if j%3 else .3))
		var a=b[1]+spin*b[2]/(.35+r*.42)*.62
		var sink=smoothstep(7.,9.2,age)
		var h=.02-.42*(1.-smoothstep(.02,.62,r/c.r))+.03*sin(age*4.+j)-r*r/(2.*k.w.R)-.35*sink
		var s=smoothstep(.55,1.1,age)
		mm.set_instance_transform(j,Transform3D(Basis(Vector3.UP,-a+PI*.5+b[4]*.5+sin(age*1.3+j)*.3).rotated(Vector3(cos(a),0.,sin(a)),.22*sin(age*2.+j)).scaled_local(b[3]*maxf(.001,s)),Vector3(cos(a)*r,h,sin(a)*r)))

func finish():
	if is_instance_valid(disc):disc.queue_free()
	if is_instance_valid(wood):wood.queue_free()
