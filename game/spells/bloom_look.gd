extends RefCounted
# Pollen gathers, the ground darkens as if watered, then shoots break the soil from the
# centre outward. Flowers and long grass stay for a minute and a half.
const PLANTS=preload("res://spells/plants.gdshader")
const TINTS=["f4efe0","f2c744","e9862f","d95a7a","b78be0","f7e9a8"]
static var plant
var life=92.
var field
var mat
var k
var held=[]   # [person, band slot]
var roots=[]  # every shoot: [place, axes at full size, size, height it stands at]
var soil=0    # globe.gd counts every change of the ground

func windup(kit,c):
	kit.mark("lush",c.p,c.p.x,Vector2.ONE*c_r(kit)*2.15,c.seconds+3.,c.seconds,2.6,Color.WHITE,.7)
	kit.task(c.seconds,26.,func(t):
		var d=Vector2.from_angle(kit.rng.randf()*TAU)
		var q=c.p+d*kit.rnd(1.6,4.4)
		kit.card(kit.GLOW,kit.at(q,kit.rnd(.2,1.1)),kit.dir(q,-d*kit.rnd(1.,2.2)*(.5+t),.1),.075,.05,.9,Color(1.3,1.15,.24),.9,.8,.1))

static func c_r(kit)->float:return kit.g.A.ACTIONS.bloom.radius

func setup(kit,c):
	k=kit
	var r=c.r
	kit.mark("lush",c.p,c.p.x,Vector2.ONE*r*2.3,96.,.5,16.,Color.WHITE,.95)
	kit.light(kit.at(c.p,1.3),Color("e2f08c"),r*1.6,2.2,.25,1.5,2.6)
	# Arrival: vines of light run out to the true rim, the ground answers with one bright breath.
	var sign0=kit.edge("roots",c.p,r,3.0,1.15-.2*kit.dark(),2.8,.05,1.2,Color.WHITE,.0,kit.rng.randf()*TAU)
	if !sign0.is_empty():
		sign0.grow=Vector2.ONE*.12
		sign0.span=.55
	kit.light(kit.at(c.p,1.0),Color("d9f27a"),r*1.8,5.,.04,.22,.5)
	field=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=true
	mm.mesh=stem()
	var n=kit.many(440)
	mm.instance_count=n
	mm.custom_aabb=AABB(Vector3.ONE*-(kit.w.R+8.),Vector3.ONE*(kit.w.R+8.)*2.)
	for i in n:
		# One in three stands in a wreath on the rim, so the reach can be read. The rest
		# grows in tufts with open ground between, not as a carpet.
		var wreath=i%3==0
		var d=r*kit.rnd(.90,1.) if wreath else r*.84*sqrt((i/8+.5)*8./n)
		var q=c.p+Vector2.from_angle(i*2.39996 if wreath else (i/8)*2.39996)*d+kit.disc(.10 if wreath else .34)
		var s=kit.rnd(.24,.40)*(1.3 if i%8==1 else 1.)
		roots.append([q,kit.w.frame(q)*Basis(Vector3.UP,kit.rng.randf()*TAU),s,INF])
		seat(mm,i)
		mm.set_instance_custom_data(i,Color(kit.now+.05+d*.06+kit.rng.randf()*.12,84.+kit.rng.randf()*7.,kit.rng.randf(),s))
		var tint=Color(TINTS[posmod(int(q.x*.9)+int(q.y*.7),TINTS.size())]) if kit.rng.randf()<.7 else Color(TINTS[kit.rng.randi()%TINTS.size()])
		tint=tint.srgb_to_linear()
		# Two in five carry a blossom, the rest is long grass around them.
		tint.a=kit.rnd(.42,.72) if kit.rng.randf()<(.85 if wreath else kit.knob("flowers",.42)) else .0
		mm.set_instance_color(i,tint)
	soil=kit.w.soil
	field.multimesh=mm
	mat=ShaderMaterial.new()
	mat.shader=PLANTS
	field.material_override=mat
	field.custom_aabb=mm.custom_aabb
	field.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.set_shader_parameter("clock",kit.now)
	kit.add_child(field)
	# Soil crumbs as the shoots come through, then petals on the wind.
	kit.task(.75,60.,func(t):
		var q=c.p+Vector2.from_angle(kit.rng.randf()*TAU)*r*t
		kit.throw(q,.02,kit.dir(q,kit.disc(.5),kit.rnd(1.,2.)),Vector3.ONE*kit.rnd(.035,.08),1.5,Color("4a3522"))
		if kit.rng.randf()<.4:kit.card(kit.DUST,kit.at(q,.05),kit.dir(q,kit.disc(.4),.5),.14,.5,.7,Color(.25,.21,.13),.4,2.))
	kit.task(3.4,17.,func(_t):
		var q=c.p+kit.disc(r*.9)
		kit.leaf(q,kit.rnd(.25,.5),kit.dir(q,kit.disc(.9),kit.rnd(1.1,2.3)),kit.rnd(.07,.12),Color(TINTS[kit.rng.randi()%TINTS.size()]),4.5)
		if kit.rng.randf()<.6:kit.card(kit.GLOW,kit.at(q,.2),kit.dir(q,kit.disc(.3),.55),.06,.045,2.2,Color(1.2,1.1,.25),.75,.4,.1),.35)
	# Pollen climbs out of the whole patch: the part that reads from far away and at night.
	kit.task(2.6,46.,func(t):
		var q=c.p+kit.disc(r*(.45+.5*minf(1.,t*3.)))
		kit.card(kit.GLOW,kit.at(q,kit.rnd(.05,.4)),kit.dir(q,kit.disc(.35),kit.rnd(.5,1.3)),kit.rnd(.07,.12),.045,kit.rnd(1.1,2.),Color(.85,1.20,.22)*kit.rnd(.7,1.2),.85*(1.-.5*t),.5,.12),.08)
	var m=0
	for u in kit.g.units:
		if u.ship or u.team!=c.side or m>15:continue
		var q:Vector2=kit.g.bodies.target_point(u)
		if q.distance_squared_to(c.p)>r*r:continue
		m+=1
		# Who is healed: a breath of light from the feet and motes that climb the body.
		kit.card(kit.GLOW,kit.at(q,.18),kit.dir(q,Vector2.ZERO,.7),.60,.40,1.1,Color(.18,.55,.09),.8,1.,.0,.0,.0,.05)
		# Two green bands wind up the body and go along with it.
		held.append([u,kit.coil(kit.at(q),.42,.80,1.5,1.35,.050,Color(.34,1.25,.24),1.,.75,.04+.10*q.distance_to(c.p)/r)])
		for j in 5:kit.card(kit.GLOW,kit.at(q+kit.disc(.18),.05+j*.08),kit.dir(q,kit.disc(.12),.95),.11,.06,1.1,Color(.95,1.25,.28),.95,.6,.0,.0,.0,.1+j*.09)

# The ground can move under them: another spell, or the bed of a story scene.
func reseat():
	if !is_instance_valid(field) or soil==k.w.soil:return
	soil=k.w.soil
	for i in roots.size():seat(field.multimesh,i)

func seat(mm,i:int):
	var o=roots[i]
	var h:float=k.w.altitude(o[0])
	if absf(h-o[3])<.004:return
	o[3]=h
	# Nothing of it grows in the water.
	mm.set_instance_transform(i,Transform3D(o[1].scaled(Vector3.ONE*(o[2] if h>=.12 else .001)),k.at(o[0],-.01)))

func step(age,_dt):
	if age<1.5:
		for h in held:
			if is_instance_valid(h[0]):k.carry(h[1],k.at(k.g.bodies.target_point(h[0])))
	elif !held.is_empty():held.clear()
	mat.set_shader_parameter("clock",k.now)

func finish():
	if is_instance_valid(field):field.queue_free()

static func warm(kit)->Array:
	var o=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=true
	mm.mesh=stem()
	mm.instance_count=1
	mm.set_instance_transform(0,Transform3D())
	o.multimesh=mm
	var s=ShaderMaterial.new()
	s.shader=PLANTS
	o.material_override=s
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return [o]

static func stem():
	if plant:return plant
	# Three curved blades and a five-petalled head. UV.y height, UV.x 2 marks the flower.
	var v=PackedVector3Array()
	var n=PackedVector3Array()
	var uv=PackedVector2Array()
	var idx=PackedInt32Array()
	for b in 4:
		var a=b*TAU/4.+.4
		var out0=Vector3(cos(a),0.,sin(a))
		var across=Vector3(-sin(a),0.,cos(a))
		var tall=[1.,.72,.86,.60][b]
		var base=v.size()
		for i in 4:
			var t=i/3.
			var c=out0*(.05+.42*t*t)*tall+Vector3.UP*tall*(t-.18*t*t)*.95
			var wide=.085*(1.-t*t)+.004
			for s in [-1.,1.]:
				v.append(c+across*wide*s)
				n.append((Vector3.UP*.5-out0*.6).normalized())
				uv.append(Vector2(.0,t))
			if i<3:
				var q=base+i*2
				idx.append_array(PackedInt32Array([q,q+1,q+2,q+2,q+1,q+3]))
	var base=v.size()
	for i in 2:
		for s in [-1.,1.]:
			v.append(Vector3(s*.018,float(i),.0))
			n.append(Vector3.BACK)
			uv.append(Vector2(.0,float(i)*.6))
	idx.append_array(PackedInt32Array([base,base+1,base+2,base+2,base+1,base+3]))
	for p in 5:
		var a=p*TAU/5.
		var d=Vector3(cos(a),0.,sin(a))
		var side=Vector3(-sin(a),0.,cos(a))
		var q=v.size()
		var c=Vector3.UP
		for e in [[c,.15],[c+d*.30+side*.20+Vector3.UP*.07,.8],[c+d*.30-side*.20+Vector3.UP*.07,.8],[c+d*.52+Vector3.UP*.03,1.]]:
			v.append(e[0])
			n.append((Vector3.UP+d*.35).normalized())
			uv.append(Vector2(2.,e[1]))
		idx.append_array(PackedInt32Array([q,q+1,q+2,q+2,q+1,q+3]))
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v
	arr[Mesh.ARRAY_NORMAL]=n
	arr[Mesh.ARRAY_TEX_UV]=uv
	arr[Mesh.ARRAY_INDEX]=idx
	plant=ArrayMesh.new()
	plant.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return plant
