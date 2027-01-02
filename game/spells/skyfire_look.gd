extends RefCounted
# The sky darkens, a thin leader feels its way down, then one heavy stroke and its
# return. What stays is a black star of fused ground that glows and cools.
const BOLT=preload("res://spells/bolt.gdshader")
var life=1.1
var k
var c
var bolt
var begun=.0

func windup(kit,ct):
	k=kit
	c=ct
	begun=kit.now
	for j in kit.many(9):
		var q=c.p+Vector2.from_angle(j*2.4)*(.3+3.4*sqrt(j/9.))
		kit.card(kit.SOOT,kit.at(q,kit.rnd(9.7,11.2)),kit.dir(q,kit.disc(.3)),1.8,kit.rnd(3.6,5.),c.seconds+kit.rnd(1.8,2.8),Color(.13,.145,.18),.82,1.,.0,kit.rnd(-.1,.1),.0,kit.rng.randf()*c.seconds*.4)
	kit.task(c.seconds,16.,func(t):
		var q=c.p+kit.disc(2.4)
		kit.card(kit.SPARK,kit.at(q,.05),kit.dir(q,kit.disc(.4),1.4+2.*t),.020,.012,.35,Color(1.5,2.2,5.),.4+.5*t,1.2))
	bolt=build(kit,c.p,.12)
	bolt.set_instance_shader_parameter("beat",Vector4(.0,.0,.0,.3))
	# The channel waits for its leader: nothing of it shows while the chant runs.
	bolt.visible=false

func gather(t,_dt):
	var f=clampf((t-begun-c.seconds+.30)/.30,.0,1.)
	if !is_instance_valid(bolt):return
	bolt.visible=f>.0
	bolt.set_instance_shader_parameter("beat",Vector4(f*.96,.03*f,.26*f,.3))

func step(t,_dt):
	if !is_instance_valid(bolt):return
	# Stroke, dark, return stroke, then the channel cools.
	var a=t
	var first=exp(-a*26.)
	var second=exp(-pow((a-.13)*34.,2.))*.85+(exp(-(a-.13)*13.)*.6 if a>.13 else .0)
	var core=minf(1.,first+second)
	bolt.set_instance_shader_parameter("beat",Vector4(1.1,core,minf(1.3,core*1.1+.35*exp(-a*7.)),.3+floorf(a*24.)*.17))
	bolt.visible=a<.62

func setup(kit,ct):
	k=kit
	c=ct
	var h=c.get("h",.0)
	# Whom it hits: side strokes jump from the foot to every body in reach.
	# The player's own rite reaches c.r and strikes the other side. The same stroke called
	# by a shrine is smaller (vigils.gd): 1.5 m.
	var rite:bool=kit.g.fx.hushed
	var reach:float=c.r if rite else 1.5
	var hits=[]
	if h<1.:
		for u in kit.g.units:
			if u.ship or hits.size()>13 or (rite and u.team==c.side):continue
			var q:Vector2=kit.g.bodies.target_point(u)
			if q.distance_squared_to(c.p)<reach*reach:hits.append(q)
	bolt=build(kit,c.p,h,13.5,hits)
	bolt.set_instance_shader_parameter("beat",Vector4(1.1,1.,1.2,.3))
	var foot=kit.at(c.p,h+.9)
	kit.light(foot,Color("cfdcff"),12.,5.,.001,.05,.20)
	kit.light(foot,Color("aec6ff"),10.,5.,.012,.03,.42,.12)
	kit.card(kit.GLOW,kit.at(c.p,h+.35),Vector3.ZERO,1.2,1.7,.16,Color(.30,.42,.95),.35)
	kit.sparks(c.p,h+.1,24,9.4,Color(.62,.76,1.),.038,.75)
	if h>1.:
		kit.sparks(c.p,h,24,6.,Color(1.,.55,.16),.04,1.)
		return
	if kit.w.altitude(c.p)<.05:
		for j in 14:kit.card(kit.WATER,kit.at(c.p,.05),kit.dir(c.p,kit.disc(2.2),kit.rnd(2.5,6.)),.3,kit.rnd(1.,1.9),1.1,Color(.9,.95,1.),.95,.6,-6.5)
		return
	# Reach: the figure lightning burns into the ground, out to the true radius.
	var figure=kit.edge("arcs",c.p,reach,1.0,2.3,.60,.002,.45,Color.WHITE,.0,kit.rng.randf()*TAU)
	if !figure.is_empty():
		figure.grow=Vector2.ONE*.30
		figure.span=.09
	kit.earth_fan(c.p,20,7.6,.15,Color("4b3826"),.0)
	kit.dust_ring(c.p,16,.35,6.2,1.15,1.5,Color(.27,.235,.19),.72,.02)
	for j in kit.many(4):
		kit.card(kit.DUST,kit.at(c.p,.3),kit.dir(c.p,kit.disc(.7),kit.rnd(2.2,4.2)),.7,kit.rnd(1.7,2.5),kit.rnd(1.6,2.6),Color(.22,.20,.18),.72,2.,.35,kit.rnd(-.6,.6),.0,.03)
	kit.task(3.6,5.,func(t):
		var q=c.p+kit.disc(.8)
		kit.card(kit.DUST,kit.at(q,.1),kit.dir(q,kit.disc(.15),.8),.22,1.,1.6,Color(.62,.65,.68),.34*(1.-t),.8,.35),.5)
	kit.mark("star",c.p,kit.rng.randf()*TAU,Vector2.ONE*6.2,40.,.02,12.,Color(.26,.25,.29),1.,4.,1.8)
	# A burst off each body it touched, then arcs that crawl on it.
	for q in hits:
		kit.card(kit.GLOW,kit.at(q,.42),Vector3.ZERO,.65,.80,.22,Color(.36,.54,1.5),.55,1.)
		for j in 9:kit.card(kit.SPARK,kit.at(q,.42),kit.dir(q,kit.disc(4.2),kit.rnd(-.5,3.2)),.040,.018,kit.rnd(.16,.30),Color(2.6,3.6,7.),1.,2.4,-2.)
		for j in 3:kit.card(kit.SPARK,kit.at(q,kit.rnd(.12,.55)),kit.dir(q,kit.disc(1.8),kit.rnd(-1.,2.2)),.022,.016,kit.rnd(.12,.34),Color(2.2,3.,6.5),1.,3.,.0,.0,.0,kit.rng.randf()*.22)

func finish():
	if is_instance_valid(bolt):bolt.queue_free()

static func warm(kit)->Array:
	var o=build(kit,Vector2.ZERO,.0)
	kit.remove_child(o)
	return [o]

# The same point always gets the same channel, so leader and stroke share one path.
static func build(kit,p,h,top=13.5,hits=[]):
	var r=RandomNumberGenerator.new()
	r.seed=hash(Vector2i((p*8.).round()))
	var v=PackedVector3Array()
	var n=PackedVector3Array()
	var uv=PackedVector2Array()
	var uv2=PackedVector2Array()
	var idx=PackedInt32Array()
	var main=walk(r,Vector3(r.randf_range(-2.2,2.2),top,r.randf_range(-1.6,1.6)),Vector3.ZERO,34,.80)
	strand(v,n,uv,uv2,idx,main,.078,.066,.0,1.,.0)
	for j in 2:
		var m=9+j*8+r.randi_range(0,3)
		var a=r.randf()*TAU
		var from=main[m]
		var to=from+Vector3(cos(a)*r.randf_range(1.8,3.),-from.y*r.randf_range(.38,.62),sin(a)*r.randf_range(1.8,3.))
		var fork=walk(r,from,to,14,.42)
		strand(v,n,uv,uv2,idx,fork,.042,.010,m/34.,.4,.55)
		var tw=fork[6]
		var twig=walk(r,tw,tw+Vector3(r.randf_range(-1.3,1.3),-1.4,r.randf_range(-1.3,1.3)),7,.24)
		strand(v,n,uv,uv2,idx,twig,.026,.006,m/34.+.17,.2,.9)
	var here=Transform3D(kit.w.frame(p),kit.at(p,h)).affine_inverse()
	for q in hits:
		var to=here*kit.at(q,.42)
		if to.length()<.5:continue
		var way=walk(r,Vector3(.0,.25,.0),to+Vector3.UP*.02,maxi(5,int(to.length()*4.)),.34)
		# A side stroke arches a little over the grass.
		for i in way.size():way[i].y=maxf(way[i].y,.12)+.35*sin(PI*i/(way.size()-1.))
		strand(v,n,uv,uv2,idx,way,.036,.020,1.,.03,.15)
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v
	arr[Mesh.ARRAY_NORMAL]=n
	arr[Mesh.ARRAY_TEX_UV]=uv
	arr[Mesh.ARRAY_TEX_UV2]=uv2
	arr[Mesh.ARRAY_INDEX]=idx
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var o=MeshInstance3D.new()
	o.mesh=mesh
	var mat=ShaderMaterial.new()
	mat.shader=BOLT
	mat.render_priority=4
	mat.set_shader_parameter("gain",kit.knob("bolt",1.))
	mat.set_shader_parameter("grain",kit.grain())
	o.material_override=mat
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.custom_aabb=AABB(Vector3(-7,-1,-7),Vector3(14,17,14))
	o.transform=Transform3D(kit.w.frame(p),kit.at(p,h))
	kit.add_child(o)
	return o

static func walk(r,a:Vector3,b:Vector3,n:int,rough:float)->PackedVector3Array:
	var pts=PackedVector3Array()
	var drift=Vector3.ZERO
	for i in n+1:
		var t=float(i)/n
		drift=drift*.72+Vector3(r.randf_range(-1.,1.),r.randf_range(-.4,.4),r.randf_range(-1.,1.))*rough*.52
		pts.append(a.lerp(b,t)+drift*sin(PI*minf(1.,t*1.02)))
	pts[0]=a
	pts[n]=b
	return pts

static func strand(v,n,uv,uv2,idx,pts,w0,w1,s0,span,rank):
	var base=v.size()
	var m=pts.size()
	for i in m:
		var d=(pts[mini(i+1,m-1)]-pts[maxi(i-1,0)]).normalized()
		var t=float(i)/(m-1)
		for s in [-1.,1.]:
			v.append(pts[i])
			n.append(d)
			uv.append(Vector2(s,lerpf(w0,w1,t)))
			uv2.append(Vector2(s0+span*t,rank))
		if i<m-1:
			var q=base+i*2
			idx.append_array(PackedInt32Array([q,q+1,q+2,q+2,q+1,q+3]))
