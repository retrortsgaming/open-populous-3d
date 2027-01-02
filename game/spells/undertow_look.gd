extends RefCounted
# The ground drops, the sea folds in from the rim and turns: a hollow of dark water,
# three foam arms, broken planks going round. The sea far around answers: rings of swell
# (water_motion.gd, tidefield.gdshaderinc), spray where they meet a coast. A boat that goes
# under, her pieces and her crew are carried round and down the hole: picture only, the
# match and the solvers never see it.
const WHIRL=preload("res://spells/whirl.gdshader")
const FOAM=Color(.90,.96,.98)
const DEEP=.40 # the hollow of whirl.gdshader, in shares of the disc's radius
const LIP=.64
const PLANKS=8
var life=13.7
var sea=null     # what the sea around does
var coast=[]     # [place, metres out, way out, steep, next ring]
var k
var c
var disc
var mat
var spin=.0
var bits=[]
var power=.0
var wide=4.0     # metres, radius of the disc
var home         # world to the plane of the disc
var eye=Vector3.UP
var sag=.0
var riders={}    # who and what goes round, by instance id
var wetwood=ShaderMaterial.new()
var piles={}     # one MultiMesh for each kind of broken timber, "+" for the look's own planks

func windup(kit,ct):
	k=kit
	sea=kit.g.water.stir(ct.p,kit.g.A.ACTIONS.undertow.radius,kit.now+ct.seconds)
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
	_wake_sea()
	# White water by day, sea green under the moon.
	var foam=FOAM.lerp(Color(.34,.60,.74),kit.dark())
	# On land foam arms show the reach from the first frame. At sea the first swell does that:
	# painted over it, at any strength, they lay on the water like smoke.
	var wet=kit.w.altitude(c.p)<-.05
	var sign0={} if wet else kit.edge("eddy",c.p,c.r,1.7,.40+.22*kit.dark(),.0,.08,.8,Color.WHITE,.0,kit.rng.randf()*TAU,1.5)
	if !sign0.is_empty():
		sign0.a=.85
		sign0.grow=Vector2.ONE*1.12
		sign0.span=1.2
		# Foam belongs on the sea and the low shore, not on grass or down a cliff.
		sign0.node.position=kit.w.up(c.p)*(kit.w.R-.08)
		sign0.depth=.9
		sign0.node.size.y=.9
		sign0.node.normal_fade=.72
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
	mat.set_shader_parameter("reach",c.r)
	disc.material_override=mat
	disc.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.transform=Transform3D(kit.w.frame(c.p),kit.w.up(c.p)*(kit.w.R+.075))
	kit.add_child(disc)
	sea.look=weakref(self)
	wetwood.shader=preload("res://shard.gdshader")
	wide=c.r*.94
	home=disc.transform.affine_inverse()
	# Broken timber of old wrecks, dark with water.
	for j in PLANKS:
		var kind="rib" if j%4 else "log"
		var size=Vector3(kit.rnd(.10,.15),kit.rnd(.42,.78),kit.rnd(.04,.055)) if j%4 else Vector3(.055,kit.rnd(.5,.75),.055)
		var tint=Color(["4a2b17","38200f","563319","2f1c10"][j%4]).srgb_to_linear()
		bits.append([kind,kit.rnd(wide*.50,wide*.86),kit.rng.randf()*TAU,size,tint,kit.rnd(-.5,.5),kit.rng.randf()])
	# The rim gives way: clods and a wall of water falling inward.
	for j in kit.many(20):
		var d=Vector2.from_angle(j*TAU/20.)
		var q=c.p+d*c.r*.72
		if kit.w.altitude(q)>.1:_clod(q,kit.dir(q,-d*1.4,kit.rnd(.6,2.2)),Vector3.ONE*kit.rnd(.12,.3),3.5,Color("6b5236"))
	kit.task(1.5,64.,func(t):
		var d=Vector2.from_angle(kit.rng.randf()*TAU)
		var q=c.p+d*c.r*lerpf(.92,.45,t)
		if kit.w.altitude(q)>.06:return
		# In front of dark rock big water cards look like blades of glass: drops and mist there.
		var rock=kit.w.altitude(q+d*1.3)>.2 or kit.w.altitude(q+d*2.4)>.2
		if rock:kit.card(kit.DUST,kit.at(q,.05),kit.dir(q,-d*kit.rnd(.8,1.8)+d.orthogonal()*1.2,kit.rnd(.3,.8)),.18,kit.rnd(.5,.8),kit.rnd(.5,.8),foam,.22,1.4,-1.2,kit.rnd(-.6,.6))
		else:kit.card(kit.WATER,kit.at(q,.05),kit.dir(q,-d*kit.rnd(1.4,3.4)+d.orthogonal()*1.6,kit.rnd(.8,2.1)*(1.-.4*t)),.14,kit.rnd(.26,.48),kit.rnd(.36,.6),foam,.62,.8,-5.6,kit.rnd(-1.,1.))
		kit.card(kit.SPARK,kit.at(q,.08),kit.dir(q,-d*kit.rnd(1.,3.)+d.orthogonal()*2.4,kit.rnd(1.6,3.8)),.035,.02,kit.rnd(.5,.8),Color(.9,1.05,1.15)*(1.-.45*k.dark()),.8,.6,-6.),.18)
	kit.task(6.,11.,func(t):
		var d=Vector2.from_angle(kit.rng.randf()*TAU)
		var q=c.p+d*kit.rnd(.3,1.1)
		kit.card(kit.SPARK,kit.at(q,.03),kit.dir(q,d.orthogonal()*1.4,kit.rnd(.8,1.7)),.030,.018,.5,Color(.9,1.05,1.15)*(1.-.45*k.dark()),.6*(1.-t),1.,-4.),1.2)
	# Wet soil, where there was any. On open water it only drew a circle.
	var f={} if wet else kit.mark("pressed",c.p,.7,Vector2.ONE*c.r*2.7,46.,.6,16.,Color(.42,.50,.55),.9,.0,1.,.5,1.6)
	if !f.is_empty():
		f.grow=Vector2.ONE*.5
		f.span=2.2

# Where the rings will meet land, in every direction, on the sea as it is now.
func _wake_sea():
	sea=k.g.water.stir(c.p,c.r,k.now)
	var w=k.w
	for j in 52:
		var d=Vector2.from_angle((j+k.rng.randf()*.6)*TAU/52.)
		var wet=w.altitude(c.p+d*c.r*.7)<-.12
		var s=c.r*.7
		while s<c.r*3.5:
			s+=.25
			var h=w.altitude(c.p+d*s)
			if h<-.12:wet=true
			elif wet and h>.02:
				# The undertow itself takes this bank down a little: stay on the water side.
				var q=c.p+d*(s-.3)
				var rel=w.up(q)*w.R-sea.at
				var far=rel.length()+k.g.water.stir_bend(rel,sea.seed)
				# Rings are born at the rim. A bank inside it only sinks.
				if far<c.r*1.02:break
				coast.append([q,far,d,smoothstep(.25,1.1,w.altitude(c.p+d*(s+.6))),0])
				break
	# Wind of the turning water tears spray off the first rings.
	k.task(5.5,15.,func(t):
		var r=c.r*k.rnd(.95,2.1)
		var d=Vector2.from_angle(k.rng.randf()*TAU)
		var q=c.p+d*r
		if w.altitude(q)>-.15:return
		var lift=k.g.water.stirred(w.up(q)*w.R,-1.,k.now)
		if lift<.10:return
		k.card(k.WATER,k.at(q,lift),k.dir(q,d*k.rnd(.9,1.7)+d.orthogonal()*.5,k.rnd(.5,1.2)),.12,k.rnd(.35,.62),k.rnd(.4,.7),_white(),.50*(1.-.4*t),1.2,-3.6,k.rnd(-1.,1.)),.25)

# Clods of the rim fall on the ground as the spell leaves it (globe.gd reshape_plan), or into
# the water. Solved against the bank that is just sinking, they stayed hanging in the air.
func _clod(q,v,size,life0,tint):
	var w=k.w
	var up=w.up(q)
	var p0=k.at(q,.1)
	var T=.1
	var wet=false
	while T<3.2:
		var at=p0+v*T-up*4.6*T*T
		var m=w.coords(at)
		var h=w.altitude(m)
		h=lerpf(h,maxf(-2.2,minf(-.75,h-1.6)),1.-smoothstep(c.r*.4,c.r,m.distance_to(c.p)))
		wet=h<.05
		if at.length()<w.R+maxf(-.35,h)+size.y*.3:break
		T+=.07
	k.put(k.STONE,p0,v,size,T if wet else life0+T,T,.0,k.rnd(-9.,9.),tint)

func _white()->Color:return FOAM.lerp(Color(.34,.60,.74),k.dark())

# A ring runs up against the coast: water jumps on a cliff, washes low over a beach.
func _surf(age):
	var W=k.g.water
	var front=W.stir_front(c.r,age)
	var gap=TAU/W.STIR_K
	for e in coast:
		var due=e[1]+e[4]*gap-.35
		if front<due:continue
		e[4]+=1
		var strong=(1.-smoothstep(c.r*1.25,c.r*4.15,e[1]))*(1.-smoothstep(7.4,11.,age))*(1.35 if e[4]==1 else 1.)
		if strong<.12 or !k.near(e[0]):continue
		var side=e[2].orthogonal()
		for j in k.many(3) if e[3]>.4 else 0:
			var q=e[0]+side*k.rnd(-.7,.7)
			var jump=lerpf(k.rnd(.6,1.1),k.rnd(1.7,3.2),e[3])*sqrt(strong)
			k.card(k.WATER,k.at(q,.08),k.dir(q,-e[2]*k.rnd(.0,.5)*e[3]+e[2]*k.rnd(.3,.8)*(1.-e[3])+side*k.rnd(-.4,.4),jump),.12,lerpf(.22,.40,minf(1.,strong))*k.rnd(.7,1.15),k.rnd(.34,.52),_white(),.26+.28*minf(1.,strong),1.1,-6.,k.rnd(-1.,1.),.0,k.rnd(.0,.16))
		k.card(k.DUST,k.at(e[0],.10),k.dir(e[0],e[2]*-.2,lerpf(.25,.8,e[3])),.22,lerpf(.7,1.0,e[3]),k.rnd(.7,1.1),_white(),.26*minf(1.,strong),1.6,-.5,k.rnd(-.6,.6))
		if e[3]>.4:
			for j in k.many(6):
				var q=e[0]+side*k.rnd(-.6,.6)
				k.card(k.SPARK,k.at(q,.1),k.dir(q,-e[2]*k.rnd(.0,.7)+side*k.rnd(-.7,.7),k.rnd(2.,3.7)*sqrt(strong)),.032,.018,k.rnd(.5,.85),Color(.9,1.05,1.15)*(1.-.45*k.dark()),.75,.6,-6.)

# --- what goes round. All places below are local to the disc: x and z along the sea, y up.
func sunk(r)->float:return -r*r/(2.*k.w.R)-sag*exp(-r*r/(c.r*c.r))
func hollow(r)->float:return DEEP*wide*(1.-smoothstep(.0,LIP,r/wide))*power

# The hollow is painted on the sea, there is no hole for things to sink into. What rides down
# its wall is drawn nearer to the lens on the same line of sight, and smaller by as much: it
# covers the very same picture and lies over the sea. x: how much smaller. y: 0 behind the lip.
func lens(L:Vector3,r:float)->Array:
	var way=eye-L
	var D=way.length()
	var d=way/D
	var deep=maxf(.0,sunk(r)-L.y)
	var edge=1.-smoothstep(.86,1.02,r/wide)
	var pull=minf((deep+.32)*edge/maxf(.12,d.y),D*.6)
	var gap=.1
	if deep>.15:
		var span=deep/maxf(.12,d.y)
		for j in 5:
			var q=L+d*(span*(j+1)*.19)
			var a=Vector2(q.x,q.z).length()
			gap=minf(gap,q.y-sunk(a)+hollow(a))
	var dry=k.w.altitude(k.w.coords(disc.transform*L))
	return [L+d*pull,(D-pull)/D,smoothstep(-.12,.02,gap)*(1.-smoothstep(-.08,.02,dry))]

# One place that is swung out, goes round with the streaks and is drawn in. low, high: the
# shares of the disc between which it goes. Null: it is not in the whirl.
func ride(id,at:Vector3,left:float,low:float,high:float):
	var L:Vector3=home*at
	var s=riders.get(id)
	if s==null:
		var r0=Vector2(L.x,L.z).length()
		if power<.35 or r0>wide*.97 or L.y>sunk(r0)+.16 or left<.12:return null
		var a0=atan2(L.z,L.x)
		s={"r":r0,"a":a0,"a0":a0,"y":L.y,"v":.0,"t":k.now,"born":k.now,"span":clampf(left*.97,.5,3.4),"out":clampf(r0,wide*lerpf(low,high,fposmod(posmod(id,1009)*.618034,1.)),wide)}
		riders[id]=s
	var dt=clampf(k.now-s.t,.0,.1)
	s.t=k.now
	var u=clampf((k.now-s.born)/s.span,.0,1.)
	s.r=lerpf(s.r,lerpf(s.out,minf(s.out,wide*low*.35),smoothstep(.25,1.,u)),1.-exp(-dt*4.5))
	s.a+=dt*_rate()*.80/(.35+.42*s.r)
	s.v-=9.8*dt
	var wall=sunk(s.r)-hollow(s.r)
	s.y+=s.v*dt
	if s.y<=wall:
		s.y=wall
		s.v=.0
	s.u=u
	return s

func _rate()->float:return lerpf(4.4,.7,smoothstep(.8,8.5,k.now-get_meta("t",k.now)))

# A piece of a wreck (debris.gd). True: it is drawn here.
func tow(b,pose:Transform3D,shown:float)->bool:
	var s=ride(b.get_instance_id(),pose.origin,b.life-b.age,.24,.40)
	if s==null:return false
	var L=Vector3(cos(s.a)*s.r,s.y+.03,sin(s.a)*s.r)
	var seen=lens(L,s.r)
	var size=seen[1]*seen[2]*(1.-smoothstep(.80,1.,s.u))*shown
	if size>.01:_pile(b.skin,Transform3D(_turned(s,pose.basis)*size,disc.transform*seen[0]),b.shade,Color(b.anchor,b.medium,1.,1.))
	return true

func _turned(s,b:Basis)->Basis:
	var axis:Vector3=disc.transform.basis.y
	# It leans with the wall it lies on.
	var lean=atan((hollow(s.r-.12)-hollow(s.r+.12))/.24)*.8
	var out=disc.transform.basis*Vector3(cos(s.a),.0,sin(s.a))
	return Basis(axis.cross(out).normalized(),-lean)*Basis(axis,s.a0-s.a)*b

# Somebody in the water: the turn and shift their body is drawn with, or null.
func adrift(id,at:Vector3):
	var s=ride(id,at,1.75,.40,.52)
	if s==null:return null
	var L=Vector3(cos(s.a)*s.r,s.y,sin(s.a)*s.r)
	# The solver lets the body go under by itself.
	var own=clampf((home*at).y-sunk(s.r),-.24,.16)*smoothstep(.0,.25,k.now-s.born)
	var place=disc.transform*(lens(L,s.r)[0]+Vector3(.0,own,.0))
	var turn=Basis(disc.transform.basis.y,s.a0-s.a)
	return Transform3D(turn,place-turn*at)

# The boat herself turns as she goes under, and goes down into the middle of the hole: she is
# gone before she could lie across the near lip. age: seconds since she broke.
func founder(id,pose:Transform3D,age:float)->Transform3D:
	var L:Vector3=home*pose.origin
	var r=Vector2(L.x,L.z).length()
	if r>wide*.8 or power<.05:return pose
	var s=riders.get(-id)
	if s==null:
		s={"spin":spin}
		riders[-id]=s
	var turn=Basis(Vector3.UP,(s.spin-spin)*.45*(1.-smoothstep(wide*.4,wide*.8,r)))
	var down=smoothstep(.35,1.25,age)*minf(1.,power*2.)
	L=turn*L
	L.x*=1.-.9*down
	L.z*=1.-.9*down
	r*=1.-.9*down
	# As deep as the hollow is, no deeper: her own fall is made for flat water.
	L.y=maxf(L.y-1.2*down,sunk(r)-maxf(.6,hollow(r))*1.05)
	var seen=lens(L,r)
	var on=smoothstep(.0,.35,sunk(r)-L.y)
	var b=disc.transform.basis*turn*disc.transform.basis.inverse()*pose.basis
	return Transform3D(b*(lerpf(1.,seen[1],on)*lerpf(1.,.22*seen[2],down)),disc.transform*L.lerp(seen[0],on))

func _pile(kind,pose:Transform3D,tint:Color,data:Color):
	var p=piles.get(kind)
	if p==null:
		var store=k.g.bodies.fragments
		var form=kind.trim_prefix("+")
		if !store.batches.has(form):return
		var o=MultiMeshInstance3D.new()
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.use_custom_data=true
		mm.mesh=store.batches[form].mm.mesh
		mm.instance_count=72
		mm.visible_instance_count=0
		o.multimesh=mm
		o.material_override=wetwood
		o.custom_aabb=AABB(Vector3.ONE*-64.,Vector3.ONE*128.)
		# Drawn nearer than it lies, so its shadow would fall in the wrong place.
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		k.add_child(o)
		p={"node":o,"mm":mm,"own":kind!=form,"n":0}
		piles[kind]=p
	if p.n>=72:return
	p.mm.set_instance_transform(p.n,pose)
	p.mm.set_instance_color(p.n,tint)
	p.mm.set_instance_custom_data(p.n,data)
	p.n+=1

# debris.gd draws its pieces once a frame: these two stand round that.
func tow_begin(own=false):
	eye=home*k.g.cam.global_position
	for p in piles.values():
		if p.own==own:p.n=0
func tow_end(own=false):
	for p in piles.values():
		if p.own==own:p.mm.visible_instance_count=p.n

func _planks(age):
	tow_begin(true)
	# They come up as the hollow opens and stay behind on the water as it closes.
	var s=smoothstep(.45,1.0,age)*(1.-smoothstep(7.6,9.2,age))
	for j in PLANKS if s>.01 else 0:
		var b=bits[j]
		var r=b[1]*lerpf(1.,.36,smoothstep(.6,6.5,age)*(1. if j%3 else .45))
		var a=b[2]+spin*.62/(.35+r*.42)
		var L=Vector3(cos(a)*r,sunk(r)-hollow(r)+.02+.02*sin(age*4.+j),sin(a)*r)
		var seen=lens(L,r)
		var lie=Basis(Vector3.UP,-a+b[5]+sin(age*1.3+j)*.3)*Basis(Vector3.RIGHT,PI*.5+.13*sin(age*2.+j))*Basis(Vector3.UP,b[6]*.5)
		var lean=atan((hollow(r-.12)-hollow(r+.12))/.24)*.8
		var pose=disc.transform.basis*Basis(Vector3(-sin(a),.0,cos(a)),lean)*lie
		_pile("+"+b[0],Transform3D((pose*(s*seen[1]*seen[2])).scaled_local(b[3]),disc.transform*seen[0]),b[4],Color(b[6]*.5,.13,1.,1.))
	tow_end(true)

func step(age,dt):
	k.g.water.stir_now=k.now
	_surf(age)
	if age>9.4:
		disc.visible=false
		for p in piles.values():p.node.visible=false
		power=.0
		return
	power=smoothstep(.0,.5,age)*(1.-smoothstep(6.2,9.2,age))
	spin+=dt*lerpf(4.4,.7,smoothstep(.8,8.5,age))
	sag=.20*smoothstep(.0,.5,age)*(1.-smoothstep(6.2,10.,age))
	sea.turn=spin
	mat.set_shader_parameter("power",power)
	mat.set_shader_parameter("turn",spin)
	mat.set_shader_parameter("age",age)
	mat.set_shader_parameter("sag",sag)
	# No snow lies on timber that turns under water.
	var air=k.g.climate.state
	wetwood.set_shader_parameter("climate",Vector4(air.x,air.y,.0,air.w))
	_planks(age)

func finish():
	# Only a chant has no whirlpool yet. Its impact takes the same water up again.
	if disc==null:
		if sea:k.g.water.unstir(sea,k.now)
		return
	if is_instance_valid(disc):disc.queue_free()
	for p in piles.values():
		if is_instance_valid(p.node):p.node.queue_free()
	piles.clear()
