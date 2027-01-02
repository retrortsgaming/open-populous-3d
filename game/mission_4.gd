extends RefCounted

# Mission 4, The White Camps. What its three kinds share: the seven people we
# lead down, fires that burn without a guard, wolves that fear only fire, and
# the marks in the snow. Rules are pure functions of mission.state; the
# pictures are rebuilt from it after a load.
const HZ=40
const Kit=preload("res://m08_shore.gd")
const Art=preload("res://prop_art.gd")
# state.caravan holds them in this order until the last road sorts it.
const OSK=0
const WIFE=1
const HILD=2
const PER=3
const GIRL=4
const PIM=5
const JORY=6
const People=preload("res://people.gd")
# The two who are women, by their place in the list.
static func form(i):return "woman" if i in [WIFE,HILD] else ""
const FOLK=[["camp0",false],["camp0",false],["camp1",false],["camp1",false],["camp1",true],["camp2",true],["crown",true]]
const SHY=7.          # no wolf comes closer to a burning fire

static func who(v,i):
	var list=v.state.caravan
	return v.g.by_id(list[i]) if i<list.size() else null

static func band(v):
	var list=[]
	for id in v.state.caravan:
		var u=v.g.by_id(id)
		if u and !u.team:list.append(u)
	return list

static func seat(v,p,i,r=1.35):
	for k in 8:
		var q=p+Vector2.from_angle(i*2.4+k*.8)*r
		if v.w.passable(q):return q
	return p

# Cold, tired, never killed. Whoever is not being hurt gets their breath back.
static func tend(v):
	for u in band(v):
		if u.hp>2. and !u.foe:u.hp=minf(u.max,u.hp+.5)

static func lit_near(v,p,r):
	for z in v.g.council.circles.values():
		if z.lit>=0 and z.p.distance_squared_to(p)<r*r:return z
	return null

# Marks called fire* burn from `at` until `done`.
static func burn(v):
	var kept={}
	for m in v.state.marks:
		if m.id.begins_with("fire") and m.done==0 and v.w.passable(m.p) and v.w.altitude(m.p)>.2:kept[m.p]=m.at
	v.g.council.kept=kept

static func mark(v,id):
	for m in v.state.marks:
		if m.id==id:return m
	return null

# --- wolves ---------------------------------------------------------------------
static func embolden(v,on,sweep=true):
	var pack=v.g.wildlife
	if !pack:return
	if pack.bold!=on:
		pack.bold=on
		pack.mask=3
		pack.stamp.clear()
		pack.embers=[]
	if sweep:
		for a in pack.wolves:
			if a.hp>0.:a.leaving=true

static func wary(v,extra=[]):
	var pack=v.g.wildlife
	if !pack:return
	pack.embers=extra.duplicate()
	for z in v.g.council.circles.values():
		if z.lit>=0:pack.embers.append(Vector3(z.p.x,z.p.y,SHY))

static func wolf_at(v,p,slot):
	var pack=v.g.wildlife
	if !pack:return null
	# In the open if there is any open ground near, otherwise between the trees.
	for open in [true,false]:
		for r in [.0,.8,1.6,2.4]:
			for k in 6:
				var q=p+Vector2.from_angle(k*TAU/6.+slot)*r
				if pack.protected_at(q) or !pack.dry(q) or pack.trunk(q) or (open and !pack.roomy(q)):continue
				var a=pack.enter(q,slot%2)
				if a:return a
	return null

static func wolves(v):
	if !v.g.wildlife or v.state.aux.get("fled",0)>0:return []
	return v.g.wildlife.wolves.filter(func(a):return a.hp>0. and !a.leaving)

# The one that stands farthest from our people calls, nose up, for all to see.
static func howl(v,p):
	var best=null
	var far=-1.
	for a in wolves(v):
		var near=INF
		for u in v.g.units:
			if u.id not in v.state.caravan:near=minf(near,a.p.distance_squared_to(u.p))
		if !a.target and near>far:
			far=near
			best=a
	if best and v.g.wildlife.howl(best,true):return
	if v.g.wildlife.art:v.g.mixbus.wolf(p,1,"call",true)

# They turn and run for three seconds, then the snow has them.
static func scatter(v):
	var pack=v.g.wildlife
	var list=wolves(v)
	if list.is_empty():return
	for a in list:
		for k in 16:
			var q=a.p+Vector2.from_angle(a.id*1.7+k*TAU/16.)*6.
			if !pack.protected_at(q) and pack.dry(q) and pack.connected(a.p,q):
				a.den=q
				break
		pack.retreat(a)
	v.state.aux.fled=v.state.clock

static func tidy(v):
	var since=v.state.aux.get("fled",0)
	if since==0 or v.state.clock-since<3*HZ:return
	v.state.aux.erase("fled")
	for a in v.g.wildlife.wolves:
		if a.hp>0.:a.leaving=true

# --- pictures ---------------------------------------------------------------------
# Feet pressed into the snow along a path: one MultiMesh of soft blue ovals.
static func prints(v,line,kind,from=0.,_gap=.44):
	# Pressed into the snow by the ground itself (globe.gd): a child's bare
	# foot is as long as a hand, one step after the other, and a wolf beside.
	var w=v.w
	var spots=[]
	var paw=kind=="paw"
	var gap=.21 if paw else .27
	var due=from
	var gone=0.
	var side=1.
	for i in range(1,line.size()):
		var a=line[i-1]
		var b=line[i]
		var len0=a.distance_to(b)
		if len0<.001:continue
		while due<=gone+len0 and spots.size()<420:
			var p=a.lerp(b,(due-gone)/len0)
			var dir=(b-a)/len0
			# Nobody small walks a straight line through deep snow.
			p+=dir.orthogonal()*(.12*sin(due*1.1)+.05*sin(due*2.9+1.)+(.24+.10*sin(due*.7) if paw else 0.))
			spots.append([p+dir.orthogonal()*side*(.042 if paw else .030),dir.angle()+.16*sin(due*4.7)-side*.08,side<.0])
			side=-side
			due+=gap
		gone+=len0
	var node=w.tell(spots,w.TALE_PAW if paw else w.TALE_SMALL)
	v.g.board.add_child(node)
	return node

static func solid(color,rough=.9):
	var mat=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=rough
	return preload("res://land_coat.gd").over(mat)

static func part(parent,mesh,mat,at=Vector3.ZERO,turn=Vector3.ZERO,size=Vector3.ONE):
	var node=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=mat
	node.position=at
	node.rotation=turn
	node.scale=size
	parent.add_child(node)
	return node

static func prop(v,p,yaw=0.):
	var node=Node3D.new()
	v.g.board.add_child(node)
	var b=v.w.frame(p)
	node.transform=Transform3D(b.rotated(b.y,yaw),v.w.up(p)*(v.w.R+v.w.altitude(p)))
	return node

static func mitten(v,p):
	var root=prop(v,p,.6)
	var wool=solid(Color("b8322b"))
	var palm=CapsuleMesh.new()
	palm.radius=.13
	palm.height=.42
	part(root,palm,wool,Vector3(0,.07,0),Vector3(PI*.5,0,0),Vector3(1.,1.,.55))
	var thumb=CapsuleMesh.new()
	thumb.radius=.055
	thumb.height=.2
	part(root,thumb,wool,Vector3(.15,.07,-.02),Vector3(PI*.5,-.7,0))
	var cuff=CylinderMesh.new()
	cuff.top_radius=.12
	cuff.bottom_radius=.135
	cuff.height=.1
	part(root,cuff,solid(Color("efe3cd")),Vector3(0,.07,.2),Vector3(PI*.5,0,0),Vector3(1.,1.,.6))
	return root

static func torch(v,p):
	var root=prop(v,p,-.8)
	var rod=CylinderMesh.new()
	rod.top_radius=.03
	rod.bottom_radius=.024
	rod.height=.62
	part(root,rod,solid(Color("5b4330")),Vector3(0,.05,0),Vector3(PI*.5,0,.05))
	var knob=SphereMesh.new()
	knob.radius=.075
	knob.height=.17
	part(root,knob,solid(Color("17120f")),Vector3(0,.06,-.33))
	return root

# Flat open ground beside p, clear of houses and people.
static func clearing(v,p):
	var w=v.w
	for r in [2.2,2.8,3.4,1.6]:
		for k in 12:
			var q=p+Vector2.from_angle(k*TAU/12.+.4)*r
			if w.passable(q) and absf(w.altitude(q)-w.altitude(p))<.4 and w.occupied.all(func(b):return b[0].distance_to(q)>b[1]+.8) and v.g.omens.settlers.all(func(o):return o.p.distance_to(q)>1.1):return q
	return p

# Nothing taller than a child within r of q.
static func bare(w,q,r):
	return w.occupied.all(func(b):return b[0].distance_to(q)>b[1]+r) and w.props.all(func(o):return o.small or o.p.distance_to(q)>r+.3*o.size)

# Where the shirt flies: open snow beside the third camp, on the seaward side.
# Worked out from the land alone, so rules, pictures and saves agree.
static func pole(v):
	var w=v.w
	var p=v.locate("camp2")+Vector2(1.5,-1.2)
	for r in [2.2,2.8,3.4,1.6]:
		for k in 12:
			var q=p+Vector2.from_angle(k*TAU/12.+.4)*r
			if w.passable(q) and absf(w.altitude(q)-w.altitude(p))<.4 and w.occupied.all(func(b):return b[0].distance_to(q)>b[1]+.8):return q
	return p

# The fire each family sits at is the one between their huts.
static func hearth(v,i):
	var p=v.locate("camp%d"%i)
	for a in v.g.climate.lamps:
		if a.burn and !a.has("tower") and a.p.distance_to(p)<2.9:return a
	return null

# The way the girl keeps walking: to the edge of the wood on the Crown side,
# where he went, and back beside her own prints.
static func vigil(v):
	var w=v.w
	var from=w.nearest(pole(v),8)
	var to=w.nearest(w.CROWN,8)
	if from==null or to==null:return PackedVector2Array()
	var out=PackedVector2Array([from])
	var line=w.path(from,to)
	var room=13.
	for i in range(1,line.size()):
		var step0=line[i-1].distance_to(line[i])
		if step0<.001:continue
		out.append(line[i-1].move_toward(line[i],room))
		room-=step0
		if room<=0.:break
	if out.size()<2:return out
	var back=PackedVector2Array()
	for i in range(out.size()-1,-1,-1):
		var a=out[maxi(0,i-1)]
		var b=out[mini(out.size()-1,i+1)]
		back.append(out[i]+a.direction_to(b).orthogonal()*.5)
	out.append_array(back)
	return out

# Beside the last stretch of the road into Reach, first the one nearest home.
static func lamp_spots(v,n):
	var w=v.w
	var line=w.path(w.nearest(v.locate("reach"),10),w.nearest(w.CROWN,10))
	var list=[]
	var due=2.6
	var gone=0.
	for i in range(1,line.size()):
		var a=line[i-1]
		var b=line[i]
		var step0=a.distance_to(b)
		while step0>.001 and due<=gone+step0 and list.size()<n:
			var p=a.lerp(b,(due-gone)/step0)
			var side=(b-a).normalized().orthogonal()*(.95 if list.size()%2 else -.95)
			# Where the road runs along a bank, the evenest place beside it.
			var on=(b-a).normalized()
			var best=null
			var least=INF
			for q in [p+side,p-side,p+side*1.4,p-side*1.4,p+side+on*.6,p-side+on*.6,p+side-on*.6,p-side-on*.6,p+side+on*1.1,p-side+on*1.1,p+side-on*1.1,p-side-on*1.1]:
				if !w.passable(q) or w.altitude(q)<=.2 or !bare(w,q,.35):continue
				if list.any(func(o):return o.distance_to(q)<1.7):continue
				var lean=Vector2(w.altitude(q+Vector2(.2,0))-w.altitude(q-Vector2(.2,0)),w.altitude(q+Vector2(0,.2))-w.altitude(q-Vector2(0,.2))).length()
				if lean<.08:lean=.0
				if lean<least-.001:
					least=lean
					best=q
			if best!=null:list.append(best)
			due+=2.3
		gone+=step0
	return list

# What is left of his fire: a handful of coals on black sticks.
# What is left of a small fire: the stones and charred wood of the game's own
# hearth at half size, a bed that glows and one low flame.
static func coals(g):
	var root=Node3D.new()
	var heat=StandardMaterial3D.new()
	heat.albedo_color=Color("2a0d07")
	heat.emission_enabled=true
	heat.emission=Color("ff4a16")
	var ring=MeshInstance3D.new()
	ring.mesh=g.council.hearth_mesh()
	ring.scale=Vector3.ONE*.52
	ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var lump=SphereMesh.new()
	lump.radius=.024
	lump.height=.030
	lump.radial_segments=7
	lump.rings=3
	for i in 9:
		var q=Vector2.from_angle(i*2.4)*(.022+.013*i)
		part(root,lump,heat,Vector3(q.x,.030,q.y),Vector3(.3*i,i,0.),Vector3.ONE*(1.15-.07*i))
	var flame=g.climate.cloud(3,5,root,.9)
	flame.position.y=.06
	var sparks=g.climate.cloud(5,7,root,.6)
	sparks.position.y=.05
	root.set_meta("heat",heat)
	root.set_meta("flame",flame)
	root.set_meta("reach",.72)
	root.add_to_group("ground_fire")
	return root

# A red knitted cap with a pale rim and bobble, and a scarf of the same wool, so
# red is what you see from above. Both are cut to the body that wears them:
# hair and shoulders were measured, and "cap" and "cape" stand in the file.
# The rim sits on the forehead, the face stays free.
static func cap(g,u):
	var rigs=u.model.find_children("*","Skeleton3D",true,false)
	if rigs.is_empty():return null
	var fit=People.info(g,People.key(u))
	var wool=solid(Color("c4281f"),1.)
	wool.emission_enabled=true
	wool.emission=Color("7a120d")
	wool.emission_energy_multiplier=.35
	var pale=solid(Color("f0e4cc"),1.)
	var dome=SphereMesh.new()
	dome.radius=1.
	dome.height=1.
	dome.is_hemisphere=true
	dome.radial_segments=24
	dome.rings=8
	var rim=TorusMesh.new()
	rim.inner_radius=.93
	rim.outer_radius=1.07
	rim.rings=24
	rim.ring_segments=8
	var knob=SphereMesh.new()
	knob.radius=.25
	knob.height=.5
	knob.radial_segments=14
	knob.rings=7
	# The rim sits where a headband would, high on the brow: from the raised
	# camera of play a lower one hides the eyes.
	var c=fit.cap
	var head=worn(rigs[0],"Head",Transform3D(Basis(Vector3.RIGHT,-c[5]-.14),Vector3(0,c[0]+c[3]*.3,c[1])))
	part(head,dome,wool,Vector3.ZERO,Vector3.ZERO,Vector3(c[2],c[3]*.74,c[4]))
	part(head,rim,pale,Vector3.ZERO,Vector3.ZERO,Vector3(c[2],c[2]*1.7,c[4]))
	part(head,knob,pale,Vector3(0,c[3]*.74+.12*c[2],0),Vector3.ZERO,Vector3.ONE*c[2])
	# One turn of scarf lies on the shoulders, one end hangs down the chest.
	c=fit.cape
	var loop=TorusMesh.new()
	loop.inner_radius=.62
	loop.outer_radius=1.38
	loop.rings=24
	loop.ring_segments=10
	var end=CapsuleMesh.new()
	end.radius=.5
	end.height=2.
	end.radial_segments=12
	end.rings=4
	var scarf=worn(rigs[0],"Spine2",Transform3D(Basis(Vector3.RIGHT,.16),Vector3(0,c[0]+c[3]*.74,c[1])))
	part(scarf,loop,wool,Vector3.ZERO,Vector3.ZERO,Vector3(c[2]*.47,c[2]*.5,c[4]*.6))
	part(scarf,end,wool,Vector3(c[2]*.2,-c[3]*.62,c[4]*.72),Vector3(.0,.0,.1),Vector3(c[2]*.36,c[3]*.42,c[4]*.22))
	part(scarf,end,pale,Vector3(c[2]*.26,-c[3]*.98,c[4]*.72),Vector3(.0,.0,.1),Vector3(c[2]*.37,c[3]*.09,c[4]*.24))
	return head.get_parent()

# Something that moves with one bone, placed where it belongs on the standing body.
static func worn(rig,bone,at:Transform3D):
	var hold=BoneAttachment3D.new()
	hold.bone_name="mixamorig_"+bone
	rig.add_child(hold)
	var seat0=Node3D.new()
	seat0.transform=rig.get_bone_global_rest(rig.find_bone(hold.bone_name)).affine_inverse()*at
	hold.add_child(seat0)
	return seat0

# A shirt far too big for her, tied to a pole on the ridge, and under it the
# red scarf that goes with his mittens. Old linen, so it shows against snow.
static func shirt(v,p):
	var root=prop(v,p,.3)
	var pole=Kit.model(v.g,"flag_pole",1,2.5,-.05)
	root.add_child(Art.weather(v.g,pole,"flag_pole",.3))
	Art.open_view(v.w,p,.6,2.4)
	var linen=v.g.asset("white_shirt")
	pole.add_child(linen)
	var wool=v.g.asset("red_scarf")
	pole.add_child(wool)
	# The shirt hangs from its yard and swings; the scarf flies from its knot.
	var shades=Art.cloth(linen,{"along":Vector3(0.,-1.,0.),"across":Vector3(0.,0.,1.),"waves":3.4,"speed":2.7,"reach":.095})
	shades.append_array(Art.cloth(wool,{"along":Vector3(.8,-.6,0.),"waves":8.5,"speed":6.,"reach":.075}))
	root.set_meta("shades",shades)
	return root
