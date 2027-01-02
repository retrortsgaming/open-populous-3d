extends RefCounted

# The far shore of mission 8, shared by its kinds: where the crews are shut
# up, where their boats lie, the way out through the narrows, and the few
# props that belong there. Chart metres, fixed for this island's seed.
const HZ=40
# Flat all round, the whole ring clear of the
# water, and open level ground in front of each gate. FACES is where it looks.
const CELLS=[Vector2(19.,20.5),Vector2(32.,1.),Vector2(48.5,.0)]
const FACES=[Vector2(.17,.985),Vector2(-.12,.993),Vector2(.12,.993)]
# Where the smaller cages of build 44 and 45 stood, for old saves.
const OLD_CELLS=[Vector2(19.5,20.5),Vector2(32.,1.5),Vector2(49.5,.5)]
# Where a crew steps into its boats, and where the boats wait.
const DOCKS=[Vector2(22.,22.5),Vector2(32.5,4.2),Vector2(52.,3.)]
const BERTHS=[Vector2(23.5,25.8),Vector2(34.4,7.6),Vector2(49.8,9.2)]
# Every way ends in the same water: past the point below the bell, through the
# strait where it is deepest, and out into the open sea.
const TRUNK=[Vector2(31.6,13.6),Vector2(31.24,14.73),Vector2(30.24,16.93),Vector2(29.95,17.35),Vector2(26.63,19.52),Vector2(26.08,19.86),Vector2(24.5,20.81),Vector2(23.87,21.43),Vector2(23.84,23.28),Vector2(23.45,25.8),Vector2(23.7,27.6),Vector2(23.8,29.4),Vector2(23.4,31.6),Vector2(20.4,35.2),Vector2(13.,38.2),Vector2(3.,39.),Vector2(-14.,38.5)]
# Out here nobody can stop a boat any more.
const GATE=Vector2(20.4,35.2)
# From each berth of the second and third mooring to the beginning of the trunk.
# In the order in which they leave: nobody has to pass in front of another.
const LEADS=[
	[[Vector2(31.9,8.6),Vector2(32.,10.6)],[Vector2(34.4,7.6),Vector2(33.9,10.),Vector2(32.86,12.2)],[Vector2(36.9,6.9),Vector2(36.4,9.3),Vector2(34.24,12.2)],[Vector2(39.4,6.7),Vector2(38.9,9.1),Vector2(35.6,12.2)]],
	[[Vector2(49.4,6.7),Vector2(45.8,7.6),Vector2(41.,10.6),Vector2(35.,12.)],[Vector2(49.8,9.2),Vector2(46.2,10.1),Vector2(41.,10.6),Vector2(35.,12.)],[Vector2(54.6,6.5),Vector2(51.,7.4),Vector2(45.4,9.6),Vector2(41.,10.6),Vector2(35.,12.)],[Vector2(55.,9.),Vector2(51.4,9.9),Vector2(45.4,9.6),Vector2(41.,10.6),Vector2(35.,12.)]]
]
const NARROWS=[Vector2(31.24,14.73),Vector2(30.,17.3),Vector2(28.3,18.4),Vector2(26.4,19.7),Vector2(24.2,21.4),Vector2(23.8,23.5),Vector2(23.5,25.8),Vector2(23.8,29.4),Vector2(23.4,31.6),Vector2(20.4,35.2)]
# Two burning rafts. The first drifts along the island and sinks under the bell,
# the second drifts across the way out.
const RAFTS=[
	[Vector2(46.,17.3),Vector2(41.5,17.1),Vector2(36.5,17.),Vector2(33.4,16.9),Vector2(31.5,16.2),Vector2(30.4,15.4)],
	[Vector2(39.,35.2),Vector2(33.,34.9),Vector2(28.,34.2),Vector2(24.,32.9),Vector2(19.4,31.9)]
]
# The rounds of the two red skiffs. They never touch the way of the boats.
const ROUNDS=[
	[Vector2(60,14.5),Vector2(52,15.),Vector2(44,15.1),Vector2(39.5,14.7),Vector2(36.9,14.9),Vector2(37.3,16.3),Vector2(41,16.7),Vector2(47,17.8),Vector2(54,19.),Vector2(60,18.)],
	[Vector2(41,36.6),Vector2(34,36.6),Vector2(28.2,34.9),Vector2(25.8,35.8),Vector2(26.6,37.6),Vector2(30,39.8),Vector2(36,41),Vector2(42,40)]
]
# Metres along each round where she lies off, far from everybody.
const AWAY=[39.5,14.5]
# The pilot's men lie here, off everybody's way, until they are needed.
const STATION=[Vector2(30.5,31.7),Vector2(1.,.12)]
# Where the keeper is taken off, on the point below the bell.
const STEP=Vector2(29.,13.5)
const SPEED=1.5
const EARTH=232./TAU   # the radius of this island's sea

# --- ways over the water ------------------------------------------------------------
# On a ball a metre is more of the chart the farther north it is. Every way is
# rounded once and measured in real metres: {"p":points,"d":metres,"long","ring"}.
static var ways={}

static func metres(a:Vector2,b:Vector2)->float:
	return Vector2((b.x-a.x)*cos((a.y+b.y)*.5/EARTH),b.y-a.y).length()

static func rounded(points:Array,ring:bool)->Dictionary:
	var line=points
	for turn in 3:
		var next=[] if ring else [line[0]]
		for i in range(0 if ring else 1,line.size()):
			var a:Vector2=line[i-1]
			var b:Vector2=line[i]
			if ring or i>1:next.append(a.lerp(b,.25))
			if ring or i<line.size()-1:next.append(a.lerp(b,.75))
		if !ring:next.append(line[-1])
		line=next
	if ring:line.append(line[0])
	var p=PackedVector2Array([line[0]])
	var d=PackedFloat32Array([0.])
	for i in range(1,line.size()):
		var far=metres(line[i-1],line[i])
		var n=maxi(1,int(far*4.))
		for k in range(1,n+1):
			p.append(line[i-1].lerp(line[i],float(k)/n))
			d.append(d[-1]+far/n)
	return {"p":p,"d":d,"long":d[-1],"ring":ring}

static func at(line:Dictionary,d:float)->Vector2:
	d=fposmod(d,line.long) if line.ring else clampf(d,0.,line.long)
	var i=clampi(line.d.bsearch(d),1,line.d.size()-1)
	return line.p[i-1].lerp(line.p[i],clampf((d-line.d[i-1])/maxf(.0001,line.d[i]-line.d[i-1]),0.,1.))

# [place, heading], the heading as it is seen on the ball.
static func pose(line:Dictionary,d:float)->Array:
	var a=at(line,d-.6)
	var b=at(line,d+.6)
	return [at(line,d),Vector2((b.x-a.x)*cos((a.y+b.y)*.5/EARTH),b.y-a.y).normalized()]

# How far along it a way comes nearest to p.
static func nearest(line:Dictionary,p:Vector2)->float:
	var best=INF
	var found=0.
	for i in line.p.size():
		var far=metres(line.p[i],p)
		if far<best:
			best=far
			found=line.d[i]
	return found

static func way(kind:String,i:int=0,k:int=0)->Dictionary:
	var key="%s%d%d"%[kind,i,k]
	if !ways.has(key):
		match kind:
			"trunk":ways[key]=rounded(TRUNK,false)
			"lead":ways[key]=rounded(LEADS[i-1][k]+TRUNK,false)
			"raft":ways[key]=rounded(RAFTS[i],false)
			"round":ways[key]=rounded(ROUNDS[i],true)
		if kind in ["trunk","lead"]:ways[key].gate=nearest(ways[key],GATE)
	return ways[key]

# The first four lie one behind the other in the strait itself, nearly a metre
# of water between them. Metres along the trunk.
const QUEUE=[19.4,14.8,10.2,5.6]
static func lane(i:int,k:int)->Dictionary:
	return way("trunk") if i==0 else way("lead",i,k)
static func start(i:int,k:int)->float:return QUEUE[k] if i==0 else 0.
# Metres from the berth until nobody can stop her any more.
static func to_gate(i:int,k:int)->float:return lane(i,k).gate-start(i,k)
static func to_end(i:int,k:int)->float:return lane(i,k).long-start(i,k)
# Boat k of mooring i once it has made good d metres: [p, heading].
static func under_way(i:int,k:int,d:float)->Array:return pose(lane(i,k),start(i,k)+d)
static func moored(i:int,k:int)->Array:return under_way(i,k,0.)

# What lies on this sea before the boats sail: [p, heading, red, lamp, sunk].
static func lying(v,lamps:Array)->Array:
	var list=[]
	for i in 3:
		for k in 4:list.append(moored(i,k)+[false,lamps[i],.0])
	for i in 2:list.append(pose(way("round",i),AWAY[i])+[true,1.1,.0])
	if v.state.memory.get("saved5","both") in ["men","both"]:list.append(STATION+[false,.4,.0])
	return list

# Pictures are skipped without a screen, unless a test asks for them.
static var paint_anyway=false
static func blind():return DisplayServer.get_name()=="headless" and !paint_anyway

static func bell(v):
	return v.g.gates[1].p+Vector2(3.05,2.75)

# How the frame stands there, and its four feet in its own metres. Whoever
# comes to rest in one of them takes a step aside, just as people do who stand
# too close to each other. Paths and blocked ground know nothing of the posts,
# so nothing about them is in a save.
const TURNED=.5
const BELL=.78     # the frame, its bell and the rope, against the metres below
const FEET=[Vector2(-.60,-.58),Vector2(.62,-.56),Vector2(-.64,.22),Vector2(.62,.32)]
const CLEAR=.34
static func beside_posts(v):
	var at=bell(v)
	var g=v.g
	for u in g.units:
		var off=u.p-at
		if absf(off.x)>1.5 or absf(off.y)>1.5:continue
		if u.moving or u.ship or u.garrison or u.ragdoll or u.hp<=.0 or u.flight_height>.0:continue
		for foot in FEET:
			var away=off-foot.rotated(-TURNED)*BELL
			var d=away.length()
			if d>=CLEAR:continue
			var to=u.p+(away/d if d>.01 else Vector2.RIGHT)*minf(.02,CLEAR-d)
			if v.w.passable(to):u.p=to
			break

# --- the bell keeper --------------------------------------------------------------
static func keeper(v,p=null):
	for id in v.state.caravan:
		var u=v.g.by_id(id)
		if u and !u.team and u.hp>.0 and u.get("mustered",false):
			u.hp=u.max
			return u
	if p==null:return null
	v.state.caravan.clear()
	return v.guest(p)

# --- guests who came only to reach a boat --------------------------------------------
static func embark(v,u):
	v.state.caravan.erase(u.id)
	v.state.small.erase(u.id)
	v.g.mixbus.spot("board",u.p,.4,.4,u.id)
	var boat=v.sails.nearest(u.p,6.) if v.sails else null
	v.g.porter.leave(u,"boat",boat.p if boat else null,boat)

# A small party that runs for the water. key: names its aux entries. Returns
# the number still on land.
static func hurry(v,key,n,to,since,limit=26):
	var left=0
	var s=v.state
	for j in n:
		var id=s.aux.get(key+str(j),0)
		if id<=0:continue
		var u=v.g.by_id(id)
		if !u or u.team or u.hp<=.0:
			s.aux[key+str(j)]=0
			continue
		u.hp=u.max
		# Still on the way out of the prison.
		if u.get("egress"):
			left+=1
			continue
		# Aboard at the water's edge, or where the others before them stop them.
		var far=u.p.distance_to(to)
		if far<.7 or (far<1.9 and u.index>=u.route.size()) or s.clock-since>limit*HZ:
			s.aux[key+str(j)]=0
			embark(v,u)
			continue
		left+=1
		if u.index>=u.route.size() and u.stun<=.0:
			var q=v.w.nearest(to,6)
			if q!=null:v.g.order(u,q)
	return left

static func party(v,key,n,p):
	for j in n:
		var u=v.guest(p+Vector2.from_angle(j*2.4)*.7,j==2,"woman" if j==1 else "")
		if u:v.state.aux[key+str(j)]=u.id

static func toll(v,n):
	var g=v.g
	var p=bell(v)
	for i in n:
		var clip="bell_ring" if ResourceLoader.exists("res://sound/c45_bell_ring1.ogg") else "capture"
		g.mixbus.spot(clip,p,.9,.0,8800+i)
	g.shake.hit("crack",p,.25)

# --- pictures ---------------------------------------------------------------------------
static func paint(color,rough=.86,metal=0.,glow=null,power=0.):
	var m=StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=rough
	m.metallic=metal
	if glow!=null:
		m.emission_enabled=true
		m.emission=glow
		m.emission_energy_multiplier=power
	else:preload("res://land_coat.gd").over(m)
	return m

static func rod(low,high,tall,sides=8):
	var mesh=CylinderMesh.new()
	mesh.bottom_radius=low
	mesh.top_radius=high
	mesh.height=tall
	mesh.radial_segments=sides
	mesh.rings=1
	return mesh

static func part(root,mesh,mat,at,turn=Vector3.ZERO):
	var o=MeshInstance3D.new()
	o.mesh=mesh
	o.material_override=mat
	o.position=at
	o.rotation=turn
	root.add_child(o)
	return o

static func stand(v,root,p,yaw=0.):
	var w=v.w
	var b=w.frame(p)
	root.transform=Transform3D(b.rotated(b.y,yaw),w.spot(p))

# The painted lamp post is as stout as a man: its shaft is drawn slimmer.
const SLIM={"lamp_post":.77}

# A finished model in place of shapes made in code: models/<id>.glb as soon as
# the game has it, scaled until it is `size` along one axis (0 x, 1 y, 2 z),
# its lowest point at y. Null until then, and the old shapes stay.
static func model(g,id,axis,size,y=0.):
	if !ResourceLoader.exists("res://models/"+id+".glb"):return null
	var o=g.asset(id)
	var box=o.get_child(0).transform*o.get_child(0).get_aabb()
	var k=size/box.size[axis]
	o.scale=Vector3(SLIM.get(id,1.),1.,SLIM.get(id,1.))*k
	o.position.y=y-box.position.y*k
	return o

# Lowest and highest point of such a model in a column round p between two
# heights: what a bell or a lamp hangs from or stands on. Null if there is none.
static func span(o,p,r,from,to):
	var part0=o.get_child(0)
	var place=o.transform*part0.transform
	var ends=null
	for q in part0.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		q=place*q
		if q.y<from or q.y>to or Vector2(q.x,q.z).distance_to(p)>r:continue
		ends=Vector2(q.y,q.y) if ends==null else Vector2(minf(ends.x,q.y),maxf(ends.y,q.y))
	return ends

# On sloping ground: the same place, tilted until it lies on the ground under
# its four sides, half as long as x and half as wide as z.
static func lie(w,at,x,z):
	var o=at.origin
	var s=[]
	for d in [at.basis.x*x,-at.basis.x*x,at.basis.z*z,-at.basis.z*z]:s.append(w.spot(w.coords(o+d)))
	var bx=(s[0]-s[1]).normalized()
	var by=(s[2]-s[3]).cross(bx).normalized()
	return Transform3D(Basis(bx,by,bx.cross(by)),(s[0]+s[1]+s[2]+s[3])*.25)

# Half the width of such a model's shaft at height y: where a cloth begins.
static func girth(o,y):
	var ring=load("res://stage_models.gd").slice(o.transform*o.get_child(0).transform*o.get_child(0).mesh.get_faces(),y)
	return (ring.size.x+ring.size.y)*.25

# The bronze bell under its tarred frame: rope wound round the beam, an iron
# hook in it, the loop of the bell in the hook, and from the clapper a rope
# with a knot to hold on to. Returns {root,swing,rope}.
static func make_bell(v):
	var g=v.g
	var root=Node3D.new()
	root.name="ShoreBell"
	g.board.add_child(root)
	var body=Node3D.new()
	body.scale=Vector3.ONE*BELL
	root.add_child(body)
	var frame=model(g,"bell_frame",1,1.95,-.07)
	body.add_child(frame)
	var Art=load("res://prop_art.gd")
	Art.weather(g,frame,"bell_frame",.12)
	var gear=g.asset("bell_tackle")
	Art.cloth(gear,{"thin":0.,"along":Vector3(0.,-1.,0.),"across":Vector3(1.,0.,0.),"waves":3.,"speed":1.7,"reach":.03})
	frame.add_child(gear)
	# The bowl of the hook is at 1.204 in the metres of the frame.
	var swing=Node3D.new()
	swing.position=Vector3(.0,1.204*frame.scale.y+frame.position.y,.0)
	swing.position.z=-.03*frame.scale.y
	body.add_child(swing)
	swing.add_child(model(g,"bell",1,.72,-.70))
	var rope=gear.find_child("pull*",true,false)
	rope.reparent(swing,false)
	rope.transform=Transform3D(Basis.IDENTITY.scaled(Vector3(1.,.92,1.)),Vector3(0.,-.675,0.))
	return {"root":root,"swing":swing,"rope":rope}
