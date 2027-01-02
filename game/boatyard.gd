extends RefCounted
const Looks=preload("res://looks.gd")

# A place on the shore where craft are cheaper and get patched up. It keeps
# no clock and no record of its own: everything follows from the finished
# building, so a save needs nothing new. Launching without one still works.
const KIND="boatyard"
const SHARE=.6     # a craft costs three fifths of its usual light
const REACH=7.     # moored this close, planks and seams are mended
const MEND=6.      # health a second

static func yards(g,side)->Array:
	if !g.village:return []
	return g.village.sites.filter(func(s):return s.kind==KIND and s.team==side and s.state=="ready")

static func light(g,id,side=0)->int:
	var item=g.A.ACTIONS[id]
	if item.kind!="boat" or !g.village or !g.village.docks[side]:return item.light
	return ceili(item.light*SHARE)

# A yard needs a real berth beside it, not just a puddle.
static func shore(g,p)->bool:
	if !g.fleet:return false
	for i in 12:
		var q=p+Vector2.from_angle(i*TAU/12.)*3.4
		if g.world.altitude(q)<-.05 and g.world.altitude(p+Vector2.from_angle(i*TAU/12.)*2.4)<.35:
			return g.fleet.deep.shore(q,3.8,null,true,null)!=null
	return false

# How far leaves and branches reach from the foot.
static func crown(w,o)->float:
	return .22 if o.small else o.size*(.98 if o.kind==w.oak else (.72 if o.kind==w.trees else .46))

# The trees that stand in the way of a new yard are felled with those on its plot.
static func in_the_way(w,s,o)->bool:
	if o.kind==w.fern:return false
	var way=Vector2.from_angle(PI*.5-s.angle)
	var q=o.p-s.p
	var z=q.dot(way)
	return z>.4 and z<6.4 and absf(q.dot(way.orthogonal()))<.62+crown(w,o)

# Which way the slipway of a new yard runs: down into deep water, and where there is
# a choice, to where a boat has room to run out and turn.
static func face(g,p,way0:Vector2)->Vector2:
	var w=g.world
	if !boats_built():return way0
	var best=null
	var most=-INF
	var high=w.altitude(p)
	var woods=[]
	for o in w.props:
		if o.kind!=w.fern and !o.get("cleared",false) and o.p.distance_squared_to(p)<81.:woods.append([o.p-p,crown(w,o)])
	for i in 72:
		var way=Vector2.from_angle(i*TAU/72.)
		var wide=way.orthogonal()*.45
		# Down over the bank, not through it.
		var bank=.0
		for k in 5:
			for x in [-.9,.0,.9]:bank=maxf(bank,w.altitude(p+way*(1.15+.35*k)+wide*x)-high)
		if bank>.09:continue
		# The same sum as launch_line: how short it can end, and how steep it is then.
		var far=.0
		var fall=9.
		for k in 22:
			var z=3.4+.15*k
			if -w.altitude(p+way*z)<.42:continue
			var m=slope_to(z,KEEL+high+.02+z*z*.5/w.R+DRAFT)
			if m>=fall:continue
			far=z
			fall=m
			if m<.60:break
		if far==.0:continue
		var room=-(far-3.4)*.55-2.*bank-1.5*maxf(.0,fall-.60)-(6. if fall>.80 else .0)
		for d in [.8,1.5,2.2,2.9,3.6,4.3,5.]:
			for x in [-1.,1.]:
				if w.altitude(p+way*(far+d)+wide*x)>-.28:room-=.55
		# Open water to both sides behind that.
		for a in [-1.3,-.7,.7,1.3]:
			for d in [2.,3.5,5.]:
				if g.fleet and g.fleet.deep.open(p+way*(far+2.)+way.rotated(a)*d):room+=.10
		for tree in woods:
			var z=tree[0].dot(way)
			if z>.4 and z<far+1.5 and absf(tree[0].dot(way.orthogonal()))<.55+tree[1]:room-=.6
		room+=.35*way.dot(way0)
		if room>most:
			most=room
			best=way
	return best if best!=null else way0

# Once a second.
static func mend(g):
	if g.village.docks.max()==0:return
	# The foot of a new way counts as a bank for other boats, once none is there.
	for id in g.world.lanes:
		var lane=g.world.lanes[id]
		if lane[2] or id<0 or lane[1].is_empty():continue
		if g.fleet.items.any(func(c):return !c.air and lane[0].any(func(k):return c.p.distance_squared_to(Vector2(k)*.5)<4.4)):continue
		lane[2]=true
		g.fleet.deep.edit(g.world.lane_box(lane[0]))
	for side in g.tribes.n:
		if !g.village.docks[side]:continue
		var posts=yards(g,side)
		for c in g.fleet.items:
			if c.team!=side or c.hp<=.0 or c.hp>=c.max or c.phase=="moving" or !g.fleet.afloat(c):continue
			for s in posts:
				if near(g,s,c.p):
					c.hp=minf(c.max,c.hp+MEND)
					if side==g.me and g.visible_at(c.p):g.mixbus.work_hit(c.p,c.id,"frame")
					break

# From the shed or from the foot of its way: a boat that was launched there lies
# off the end of it.
static func near(g,s,p,reach=REACH)->bool:
	if s.p.distance_squared_to(p)<reach*reach:return true
	if s.p.distance_squared_to(p)>(reach+7.)*(reach+7.):return false
	var v=g.village.visuals.get(s.id)
	if !v or !is_instance_valid(v.node) or !v.node.has_meta("way"):return false
	var pose=v.node.transform
	return over_sea(g.world,pose,pose.affine_inverse(),.0,v.node.get_meta("way").far-.6).distance_squared_to(p)<reach*reach

# ---- finished models ----------------------------------------------------

# A finished model replaces the timber kit as soon as its file is there. That
# is settled once, behind the loading picture. It wears the paint of the great
# halls: snow, rain, moonlight and the fade in front of the camera come along,
# and with dyed on the painted cloth and posts take the colour of their side.
static func paint(g,name,map,dyed):
	var paints=[]
	# These models outlive a match: the next one may have four tribes.
	for side in 4 if dyed else 1:
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://landscape.gdshader")
		mat.set_shader_parameter("detail",0)
		mat.set_shader_parameter("map",map)
		if dyed:mat.set_shader_parameter("yard",1+side)
		if dyed and side>1:mat.set_shader_parameter("banner",g.tribes.BANNER[side])
		g.mats[name+str(side)]=mat
		paints.append(mat)
	return paints

# Every piece in a file by its name, and the one picture they all wear.
static func pieces_of(g,name):
	if !ResourceLoader.exists("res://models/"+name+".glb"):return {}
	var o=g.asset(name)
	var out={}
	for m in o.find_children("*","MeshInstance3D",true,false):
		out[str(m.name)]=m.mesh
		var skin=m.get_active_material(0)
		if skin is BaseMaterial3D and skin.albedo_texture:out["map_"+str(m.name)]=skin.albedo_texture
	o.free()
	return out

static func take(g,name,dyed):
	if !ResourceLoader.exists("res://models/"+name+".glb"):return null
	var o=g.asset(name)
	var m=o.find_children("*","MeshInstance3D",true,false)[0]
	var pose=m.transform
	var over=m.get_parent()
	while over is Node3D:
		pose=over.transform*pose
		over=over.get_parent()
	var paints=paint(g,name,m.get_active_material(0).albedo_texture,dyed)
	var mesh=m.mesh
	mesh.set_meta("seat",pose)
	mesh.set_meta("paints",paints)
	o.free()
	return mesh

# The kit made in code carries no seat and stays as it was spawned.
static func wear(o,team):
	if o.mesh.has_meta("seat"):
		var paints=o.mesh.get_meta("paints")
		o.transform=o.mesh.get_meta("seat")
		o.material_override=paints[mini(team,paints.size()-1)]
	return o

const MIDDLE=.085  # the bow reaches further out than the stern
const SINK=.06     # a flat foot goes this deep, like the other houses

static func warm(g,c):
	if c.meshes.has("slipway0"):return
	var mesh=take(g,"boatyard",true)
	if !mesh:return
	var pose=mesh.get_meta("seat")
	var box=pose*mesh.get_aabb()
	var down=maxf(.0,SINK+box.position.y)
	pose=Transform3D(Basis.IDENTITY,Vector3(.0,-down,MIDDLE-box.get_center().z))*pose
	mesh.set_meta("seat",pose)
	# The ramp starts where the cradle ends. What stands on the sand is noted
	# too, so ramp() can prop it where the beach falls away.
	var low=box.position.y-down
	var front=.7
	var feet=[]
	for v in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var p=pose*v
		if p.y<.24 and absf(p.x)<.45:front=maxf(front,p.z)
		if p.y>low+.03 or low<-.2:continue
		var near=false
		for f in feet:
			if absf(f[0].x-p.x)<.24 and absf(f[0].z-p.z)<.24:
				f[1]+=p
				f[2]+=1
				near=true
				break
		if !near:feet.append([p,p,1])
	mesh.set_meta("front",minf(front-.03,1.25))
	mesh.set_meta("down",down)
	mesh.set_meta("feet",feet.map(func(f):return f[1]/f[2]))
	for side in 4:c.meshes["slipway"+str(side)]=mesh
	var kit=pieces_of(g,"slipway")
	if !kit.is_empty():
		var bank={"paints":paint(g,"slipway_paint",kit.map_plank0,true)}
		for key in kit:
			if key.begins_with("map_"):continue
			var a=kit[key].surface_get_arrays(0)
			bank[key]=[a[Mesh.ARRAY_VERTEX],a[Mesh.ARRAY_NORMAL],a[Mesh.ARRAY_TEX_UV],a[Mesh.ARRAY_INDEX]]
		mesh.set_meta("timber",bank)
	var falls=preload("res://felling.gd").library
	if boats_built():open_shed(g,c,mesh,pose,box)
	if !falls.has("boatyard0"):falls.boatyard0=pieces(mesh,pose)

# ---- a shed that opens -------------------------------------------------

# models/boatyard_kit.glb is the same yard, cut along its seams: what
# stands still, the awning with one blend shape (pushed back along its rails, in
# folds), and the half built hull fitted into the shape of the skiff, so the ribs
# on the cradle are the ribs of the boat that is ordered next. shipwright.gd
# moves them.
const CRADLE=1.2       # the middle of a boat on the cradle, along the yard
const KEEL=.22         # how high its keel lies there
const LIFT=.5513       # the skiff's water line over the middle of its file
const HULL=Vector3(1.94,1.71,2.50)
# In the file the carved head looks to -x, and every boat travels to +x. All who show
# the skiff turn it by this, so the head leads. AHEAD puts its first and last seat
# exactly where the last and first one were.
const AHEAD=.10825
const TURNED=Transform3D(Basis(Vector3.LEFT,Vector3.UP,Vector3.FORWARD),Vector3(AHEAD,.0,.0))
const SHORES=[[-.62,.23],[.60,.23],[-.60,.70],[.58,.70]]  # props under the bilge: foot x, z

static func boats_built()->bool:
	return Looks.on("boats_built") and ResourceLoader.exists("res://models/boatyard_kit.glb")

static func open_shed(g,c,mesh,pose,box):
	var kit=pieces_of(g,"boatyard_kit")
	for key in ["yard","awning","ribs"]:kit[key].resource_name="boatyard_"+key
	for id in mesh.get_meta_list():kit.yard.set_meta(id,mesh.get_meta(id))
	for side in 4:c.meshes["slipway"+str(side)]=kit.yard
	c.meshes.shed_awning=kit.awning
	c.meshes.keel_ribs=kit.ribs
	var bank=mesh.get_meta("timber")
	c.meshes.shore=timber([[bank.leg,Transform3D.IDENTITY,.86]])
	var falls=preload("res://felling.gd").library
	if falls.has("boatyard0"):return
	# What falls is what stood there: the yard with its cloth and these ribs.
	var out=[PackedVector3Array(),PackedVector3Array(),PackedVector2Array(),PackedColorArray(),PackedInt32Array()]
	var from=0
	for row in [[kit.yard,Transform3D.IDENTITY],[kit.awning,Transform3D.IDENTITY],[kit.ribs,pose.affine_inverse()*cradle()]]:
		var a=row[0].surface_get_arrays(0)
		if row[0]==kit.ribs:from=out[4].size()/3
		lay(out,[a[Mesh.ARRAY_VERTEX],a[Mesh.ARRAY_NORMAL],a[Mesh.ARRAY_TEX_UV],a[Mesh.ARRAY_INDEX]],row[1])
	falls.boatyard0=pieces(solid(out),pose,box,from)

# The hull on its cradle, in the frame of the yard: bow to the water.
static func cradle()->Transform3D:
	var b=Basis(Vector3.BACK,Vector3.UP,Vector3.LEFT)
	return Transform3D(b*Basis.from_scale(HULL),Vector3(.0,KEEL+.098*HULL.y,CRADLE))*Transform3D(Basis.IDENTITY,Vector3(.0,LIFT,.0))*TURNED

static func solid(out)->ArrayMesh:
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=out[0]
	arrays[Mesh.ARRAY_NORMAL]=out[1]
	arrays[Mesh.ARRAY_TEX_UV]=out[2]
	arrays[Mesh.ARRAY_COLOR]=out[3]
	arrays[Mesh.ARRAY_INDEX]=out[4]
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func timber(rows)->ArrayMesh:
	var out=[PackedVector3Array(),PackedVector3Array(),PackedVector2Array(),PackedColorArray(),PackedInt32Array()]
	for r in rows:lay(out,r[0],r[1],r[2])
	return solid(out)

# A prop from the ground to the turn of the hull. k 0 holds the boat, 1 lies
# flat on the ground beside it.
static func shore_pose(foot:Vector3,top:Vector3,k:float,size=1.)->Transform3D:
	var arm=top-foot
	var out=signf(foot.x)
	var lying=Vector3(out*arm.length(),.035,.0)
	var a=atan2(arm.x*out,arm.y)
	var b=atan2(lying.x*out,lying.y)
	var t=lerpf(a,b,k)
	var up=Vector3(out*sin(t),cos(t),arm.z/arm.length()*(1.-k)).normalized()
	var side=up.cross(Vector3.BACK).normalized()
	return Transform3D(Basis(side*.62,up*arm.length()*maxf(size,.02),side.cross(up)*.62),foot)

# Cloth, ribs and props that go with a finished yard. Named, so shipwright.gd
# finds them again.
static func fit_out(o,c,team):
	var pose=c.meshes.slipway0.get_meta("seat")
	var paint=c.meshes.slipway0.get_meta("paints")[team]
	var awning=c.spawn(o,"shed_awning")
	awning.name="Awning"
	awning.transform=pose
	awning.material_override=paint
	var ribs=c.spawn(o,"keel_ribs")
	ribs.name="Ribs"
	ribs.transform=cradle()
	ribs.material_override=paint
	var deck=KEEL-.085
	for i in SHORES.size():
		var row=SHORES[i]
		var prop=c.spawn(o,"shore")
		prop.name="Shore%d"%i
		prop.transform=shore_pose(Vector3(row[0],deck,row[1]),shore_top(row[0],row[1]-CRADLE,KEEL),.0)
		prop.material_override=c.meshes.slipway0.get_meta("timber").paints[team]

# Where a prop meets the hull, from the lines of the skiff (shipwright.gd).
static func shore_top(x,along,keel)->Vector3:
	var at=preload("res://shipwright.gd").girth(along/HULL.x,.46)
	return Vector3(signf(x)*(at.x+.035),keel+at.y,CRADLE+along)

# The finished model comes apart along its own carpentry: four posts, four
# strips of cloth, the boat in three and the deck in four. Same packet as the
# prepared houses in courses.tres. The torn sides show dark end grain.
const ROLES=["base","base","base","base","column","column","column","column","thatch","thatch","thatch","thatch","gable","gable","gable"]
static func pieces(mesh,pose,shape=null,ribs=-1):
	var source=mesh.surface_get_arrays(0)
	var points=source[Mesh.ARRAY_VERTEX]
	var normals=source[Mesh.ARRAY_NORMAL]
	var uvs=source[Mesh.ARRAY_TEX_UV]
	var index=source[Mesh.ARRAY_INDEX]
	var box=shape if shape!=null else pose*mesh.get_aabb()
	var mid=box.get_center()
	var part_of=PackedInt32Array()
	var shared={}
	for i in range(0,index.size(),3):
		var q=pose*((points[index[i]]+points[index[i+1]]+points[index[i+2]])/3.)
		var u=(q-mid)/(box.size*.5)
		var h=(q.y-box.position.y)/box.size.y
		var corner=int(u.x>.0)+2*int(u.z>.0)
		var k
		if ribs>=0 and i>=ribs*3:k=12+clampi(int((q.z-CRADLE+1.84)/1.23),0,2)
		elif h<.15:k=corner
		elif absf(u.x)>.6 and absf(u.z)>.52 and (h<.66 or absf(u.x)>.74):k=4+corner
		elif h>.66 or (absf(u.x)>.6 and h>.5):k=8+corner
		else:k=12+clampi(int((u.z+1.)*1.5),0,2)
		part_of.append(k)
		for j in 3:
			var at=Vector3i((points[index[i+j]]*400.).round())
			shared[at]=shared.get(at,0)|(1<<k)
	var out=[]
	out.resize(Mesh.ARRAY_MAX)
	var v=PackedVector3Array()
	var n=PackedVector3Array()
	var t=PackedVector2Array()
	var t2=PackedVector2Array()
	var clouds=[]
	for k in ROLES.size():clouds.append({})
	for back in 2:
		for i in range(0,index.size(),3):
			var k=part_of[i/3]
			for j in [0,1,2] if !back else [0,2,1]:
				var p=points[index[i+j]]
				var bits=shared[Vector3i((p*400.).round())]
				v.append(p)
				n.append(normals[index[i+j]]*(-1. if back else 1.))
				t.append(uvs[index[i+j]])
				t2.append(Vector2(k,1. if back else (-1. if bits!=1<<k else .0)))
				clouds[k][Vector3i((p*400.).round())]=p
	var order=PackedInt32Array(range(v.size()))
	out[Mesh.ARRAY_VERTEX]=v
	out[Mesh.ARRAY_NORMAL]=n
	out[Mesh.ARRAY_TEX_UV]=t
	out[Mesh.ARRAY_TEX_UV2]=t2
	out[Mesh.ARRAY_INDEX]=order
	var parts=[]
	for k in ROLES.size():
		var cloud=clouds[k].values()
		if cloud.is_empty():return null
		var room=AABB(cloud[0],Vector3.ZERO)
		for p in cloud:room=room.expand(p)
		var pivot=room.get_center()
		var extent=room.size.max(Vector3.ONE*.03)
		var hull=PackedVector3Array()
		for a in [Vector3.RIGHT,Vector3.UP,Vector3.BACK,Vector3(1,1,1),Vector3(1,1,-1),Vector3(1,-1,1),Vector3(1,-1,-1)]:
			for way in [a,-a]:
				var best=cloud[0]
				for p in cloud:
					if way.dot((p-pivot)/extent)>way.dot((best-pivot)/extent):best=p
				best=(best-pivot)/extent
				if !hull.has(best):hull.append(best)
		parts.append({"role":ROLES[k],"pivot":pivot,"extent":extent,"hull":hull,"volume":extent.x*extent.y*extent.z*.24})
	var model=ArrayMesh.new()
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,out)
	return {"mesh":model,"parts":parts,"triangles":order.size()/3}

# ---- the slipway --------------------------------------------------------

const STRAKES=6
static func rib(t):
	# [along, half beam, keel height, sheer height]
	var fair=pow(sin(clampf(t*.9+.09,.0,1.)*PI),.6)
	return [lerpf(-.86,1.12,t),.02+.36*fair,.2+.2*pow(absf(t-.45)*1.75,2.8),.6+.17*pow(absf(t-.42)*1.7,2.)]

static func plank(r,a):
	return Vector3(r[1]*signf(a)*pow(absf(a),.6),lerpf(r[2],r[3],pow(absf(a),1.9)),r[0])

static func slip(parent,c,team):
	var id="slipway"+str(team)
	if !c.meshes.has(id):
		c.start(id)
		var hue=Color("b63620") if team else Color("1e4996")
		# A skiff on its cradle, bow to the water (+Z). One side still
		# wants its upper planks, so the ribs show.
		var n=12
		for i in n:
			var a=rib(float(i)/n)
			var b=rib(float(i+1)/n)
			c.stick(Vector3(.0,a[2]-.02,a[0]),Vector3(.0,b[2]-.02,b[0]),.036,c.DARK,.036,6)
			for side in [-1,1]:
				for k in STRAKES:
					if side>0 and k>=4 and i>1 and i<9 and !(k==4 and i<4):continue
					var u=side*(k+.04)/float(STRAKES)
					var v=side*(k+.97)/float(STRAKES)
					var tone=[c.LIGHT,c.LIGHT.darkened(.12),c.WOOD.lightened(.1)][k%3].lightened(.03*(i/4%2))
					# Each strake laps a little over the one below.
					var lap=Vector3(side*.012,0,0)
					c.face(plank(a,u)+lap,plank(a,v),plank(b,u)+lap,tone)
					c.face(plank(a,v),plank(b,v),plank(b,u)+lap,tone)
				c.stick(plank(a,side),plank(b,side),.024,hue,.024,5)
			if i%2==1:
				var last=null
				for j in 9:
					var p=plank(a,lerpf(-1.,1.,j/8.))*Vector3(.95,1.,1.)+Vector3.UP*.012
					if last!=null:c.stick(last,p,.02,c.WOOD,.02,5)
					last=p
		var bow=rib(1.)
		var aft=rib(.0)
		c.stick(Vector3(.0,bow[2]-.04,bow[0]-.02),Vector3(.0,1.02,1.27),.04,c.WOOD,.024,6)
		c.stick(Vector3(.0,1.0,1.26),Vector3(.0,1.07,1.29),.034,hue,.02,6)
		c.stick(Vector3(.0,aft[2]-.04,aft[0]+.02),Vector3(.0,.86,-.95),.038,c.WOOD,.026,6)
		for z in [-.35,.35]:c.stick(Vector3(-.33,.54,z),Vector3(.33,.54,z),.034,c.LIGHT,.034,5)
		# Cradle and the timber bed it stands on.
		for z in [-.5,.1,.68]:
			for side in [-1,1]:
				c.stick(Vector3(.47*side,-.1,z),Vector3(.27*side,.44,z),.036,c.WOOD,.03,6)
			c.stick(Vector3(-.54,.07,z),Vector3(.54,.07,z),.042,c.DARK,.042,6)
		for side in [-1,1]:c.stick(Vector3(.26*side,.12,-.95),Vector3(.26*side,.1,1.02),.042,c.WOOD,.042,6)
		# An open shed over the stern: four posts and a striped awning.
		for x in [-.74,.74]:
			for z in [-.98,.16]:
				c.stick(Vector3(x,-.3,z),Vector3(x*.95,1.33,z),.052,c.WOOD,.043,7)
				c.stick(Vector3(x*.97,.92,z),Vector3(x*.62,1.41,z),.026,c.DARK,.024,5)
		for z in [-.98,-.41,.16]:
			for side in [-1,1]:c.stick(Vector3(.86*side,1.255,z),Vector3(.0,1.725,z),.034,c.DARK,.032,6)
		c.stick(Vector3(.0,1.755,-1.12),Vector3(.0,1.755,.3),.04,c.WOOD,.04,7)
		for side in [-1,1]:
			for i in 10:
				var z=-1.1+.138*i
				var tone=hue if i in [1,4,7] else (c.LINEN.darkened(.05) if i%2 else c.LINEN.darkened(.12))
				var rows=[Vector3(.0,1.825,z),Vector3(.5*side,1.535,z),Vector3(.95*side,1.32,z),Vector3(.965*side,1.2+.02*(i%2),z)]
				for k in 3:
					c.face(rows[k],rows[k+1],rows[k]+Vector3.BACK*.138,tone)
					c.face(rows[k+1],rows[k+1]+Vector3.BACK*.138,rows[k]+Vector3.BACK*.138,tone)
		# Stores: coiled rope, a tar barrel, spare oars against a post.
		for k in 3:c.hoop(Vector3(.72,.05+.05*k,.6),Vector3.RIGHT,Vector3.BACK,.15-.012*k,.031,c.LINEN.darkened(.34),12)
		c.stick(Vector3(-.74,-.1,.5),Vector3(-.74,.33,.5),.13,c.DARK,.14,10)
		for y in [.04,.24]:c.stick(Vector3(-.74,y,.5),Vector3(-.74,y+.03,.5),.146,c.IRON,.146,10)
		c.stick(Vector3(-.74,.32,.5),Vector3(-.74,.345,.5),.12,Color("1d1512"),.12,10)
		for k in 3:
			c.stick(Vector3(-1.02+.02*k,-.1,-.62+.1*k),Vector3(-.79,1.05,-.6+.09*k),.02,c.LIGHT,.018,5)
			c.stick(Vector3(-.79,1.03,-.6+.09*k),Vector3(-.75,1.27,-.6+.09*k),.05,hue,.028,5)
		c.done(id)
	var made=wear(c.spawn(parent,id),team)
	if c.meshes.has("shed_awning"):fit_out(parent,c,team)
	return made

# Rails and rollers from the cradle down to the water. The ground decides
# their length, so this part is made for each site.
static func ramp(parent,c,w,s):
	var way=Vector2.from_angle(PI*.5-s.angle)
	var back=parent.transform.affine_inverse()
	var bed=parent.get_child(0).mesh
	var near=bed.get_meta("front",1.)
	var far=1.5
	while far<4.3 and w.altitude(s.p+way*far)>-.16:far+=.15
	if c.meshes.has("shed_awning"):
		var way45=launch_way(parent,w,s,near)
		if way45:return way45
	if bed.has_meta("timber"):return way_down(parent,w,s,near,far)
	var steps=int(ceil((far-near)/.2))
	var from=.1
	var to=(back*w.spot(s.p+way*far)).y+.02
	var id="slip_here"
	c.start(id)
	var last=null
	for i in steps+1:
		var t=float(i)/steps
		var r=lerpf(near,far,t)
		var ground=(back*w.spot(s.p+way*r)).y
		var y=maxf(lerpf(from,to,t),ground+.07)
		var p=Vector3(.0,y,r)
		if last!=null:
			for side in [-1,1]:c.stick(last+Vector3(.26*side,.0,.0),p+Vector3(.26*side,.0,.0),.042,c.WOOD,.042,6)
			var mid=last.lerp(p,.5)+Vector3.UP*.055
			c.stick(mid+Vector3(-.38,0,0),mid+Vector3(.38,0,0),.034,c.LIGHT if i%2 else c.LIGHT.darkened(.2),.034,7)
			if y-ground>.16 and i%3==0:
				for side in [-1,1]:c.stick(Vector3(.3*side,ground-.2,r),Vector3(.27*side,y,r),.04,c.DARK,.036,6)
		last=p
	for side in [-1,1]:c.stick(last+Vector3(.42*side,-.5,.0),last+Vector3(.42*side,.42,.0),.045,c.WOOD,.04,6)
	c.done(id)
	var o=c.spawn(parent,id)
	c.meshes.erase(id)
	return o

# Beside the finished model the way to the water is laid from planks, hewn
# beams and round posts of the same painted wood. models/slipway.glb holds one
# of each, cut from the yard's own deck and from the bound foot of the flag pole.
# plank: long along x, 1 beam and 1 leg: one metre upright.
static func lay(out,part,at,tone=1.):
	var first=out[0].size()
	out[0].append_array(at*part[0])
	out[1].append_array(Transform3D(at.basis.inverse().transposed(),Vector3.ZERO)*part[1])
	out[2].append_array(part[2])
	var tint=PackedColorArray()
	tint.resize(part[0].size())
	tint.fill(Color(tone,tone,tone))
	out[3].append_array(tint)
	for i in part[3]:out[4].append(first+i)

# A one metre piece from a to b, thick times as stout as it was cut.
static func span(out,part,a,b,thick,turn,tone=1.):
	var up=(b-a).normalized()
	var side=up.cross(Vector3.RIGHT if absf(up.x)<.8 else Vector3.BACK).normalized().rotated(up,turn)
	lay(out,part,Transform3D(Basis(side*thick,b-a,side.cross(up)*thick),a),tone)

static func way_down(parent,w,s,near,far):
	var bed=parent.get_child(0).mesh
	var bank=bed.get_meta("timber")
	var way=Vector2.from_angle(PI*.5-s.angle)
	var back=parent.transform.affine_inverse()
	var under=func(p):return (back*w.spot(w.coords(parent.transform*p))).y
	var out=[PackedVector3Array(),PackedVector3Array(),PackedVector2Array(),PackedColorArray(),PackedInt32Array()]
	# Two yards never lay the same boards, one yard always lays its own.
	var dice=RandomNumberGenerator.new()
	dice.seed=hash(Vector2i((s.p*8.).round()))
	for p in bed.get_meta("feet"):
		var ground=under.call(p)
		if ground<p.y:span(out,bank.leg,Vector3(p.x,ground-.18,p.z),p+Vector3.UP*.04,1.35,p.x*9.,.86)
	# The first board tucks in under the edge of the deck.
	var from=.09-bed.get_meta("down")
	var to=under.call(Vector3(.0,.0,far))+.03
	var steps=int(ceil((far-near)/.15))
	var line=[]
	for i in steps+1:
		var r=lerpf(near,far,float(i)/steps)
		line.append(Vector3(.0,maxf(lerpf(from,to,float(i)/steps),(back*w.spot(s.p+way*r)).y+.1),r))
	# The bearers are straight, so the boards on them lie straight as well: a
	# few knots, raised until no ground comes through between two of them.
	var knots=[0]
	while knots[-1]<steps:knots.append(steps if steps-knots[-1]<8 else knots[-1]+5)
	var high=knots.map(func(i):return line[i].y)
	for n in knots.size()-1:
		var over=.0
		for i in range(knots[n],knots[n+1]+1):over=maxf(over,line[i].y-lerpf(high[n],high[n+1],float(i-knots[n])/(knots[n+1]-knots[n])))
		if n:high[n]+=over
		high[n+1]+=over
	for n in knots.size()-1:
		for i in range(knots[n],knots[n+1]+1):line[i].y=lerpf(high[n],high[n+1],float(i-knots[n])/(knots[n+1]-knots[n]))
	var last=-1
	for i in steps:
		var a=line[i]
		var b=line[i+1]
		var along=(b-a).normalized()
		var up=along.cross(Vector3.RIGHT).normalized()
		var kind=dice.randi()%6
		if kind==last:kind=(kind+1+dice.randi()%4)%6
		last=kind
		# Laid by hand: none quite square, none quite level, no two as long.
		var lie=Basis(Vector3.RIGHT,up,Vector3.RIGHT.cross(up))
		lie=lie.rotated(up,dice.randf_range(-.055,.055)+(PI if dice.randf()<.5 else .0)).rotated(along,dice.randf_range(-.03,.03))
		lie=lie*Basis.from_scale(Vector3(dice.randf_range(.93,1.05),1.,a.distance_to(b)/.143))
		var seat=a.lerp(b,.5)+up*(.052+dice.randf_range(-.004,.007))+Vector3.RIGHT*dice.randf_range(-.035,.035)
		lay(out,bank["plank"+str(kind)],Transform3D(lie,seat),dice.randf_range(.72,1.))
	# Two bearers under the boards and a kerb on top along each side.
	for side in [-1,1]:
		for n in knots.size()-1:
			var i=knots[n]
			var j=knots[n+1]
			var a=line[i]
			var b=line[j]
			var slack=(b-a).normalized()*.05
			span(out,bank.beam,a+Vector3(.31*side,-.03,.0)-slack,b+Vector3(.31*side,-.03,.0)+slack,1.05,i,.84)
			var edge=Vector3((.395+dice.randf_range(-.006,.006))*side,.098,.0)
			span(out,bank.beam,a+edge+slack*.2,b+edge+slack*.7,.62,i*1.7,dice.randf_range(.86,1.))
	for i in range(3,steps+1):
		var end=i==steps
		if !end and (i%5!=3 or steps-i<3):continue
		var p=line[i]
		for side in [-1,1]:
			var foot=Vector3((.47 if end else .34)*side,.0,p.z-(.03 if end else .0))
			var ground=minf(under.call(foot),p.y-.1)
			var top=Vector3(foot.x-.01*side,p.y+(.03 if end else -.01),foot.z)
			span(out,bank.leg,Vector3(foot.x+.03*side,ground-.24,foot.z),top,1.12 if end else .95,i+side,.8)
			if end:
				# The bound posts of the yard once more, where the boats are held.
				lay(out,bank.post,Transform3D(Basis(Vector3.UP,1.9*side+s.id).scaled(Vector3(.92,.8,.92)),top-Vector3.UP*.02))
			elif p.y-ground>.17:
				lay(out,bank.collar,Transform3D(Basis(Vector3.UP,i*1.3+side),top-Vector3.UP*.09))
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=out[0]
	arrays[Mesh.ARRAY_NORMAL]=out[1]
	arrays[Mesh.ARRAY_TEX_UV]=out[2]
	arrays[Mesh.ARRAY_COLOR]=out[3]
	arrays[Mesh.ARRAY_INDEX]=out[4]
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var o=MeshInstance3D.new()
	o.mesh=mesh
	o.material_override=bank.paints[s.team]
	parent.add_child(o)
	w.mirrors.below.way(w,parent.transform,o,bank.paints[s.team].get_shader_parameter("map"))
	return o

# ---- the way a new boat takes ---------------------------------------------

const REEVE=.145   # from the line of the bearers to the top of the skids
const DRAFT=.30    # the way ends this deep, a new hull floats before that

# Level under the boat, over a round shoulder, then straight down into deep
# water. Null where the beach gives no such way: the old ramp stands there and
# boats are built on the sand.
static var refused=""
const CREST=1.62   # the way begins to fall here
static func slope_to(z:float,drop:float)->float:
	var run=z-CREST
	var r=minf(1.5,run*run*.5/maxf(drop,.1)*.96)
	return (run-sqrt(maxf(.0,run*run-2.*r*drop)))/r

static func launch_line(under,sea,depth,near):
	# As short as a slope of 31 degrees allows, longer only where the bank is high.
	var far=.0
	var crest=CREST
	var bend=1.5
	var fall=9.
	# Behind the end she needs water under her whole length, if the bay allows it.
	for room in [[.7,1.5,2.3,3.1],[.7,1.5,2.3],[.7]]:
		if fall<=.82:break
		far=.0
		fall=9.
		for i in 22:
			var z=3.4+.15*i
			if depth.call(z)<.42 or room.any(func(d):return depth.call(z+d)<.27):continue
			var drop=KEEL-(sea.call(z)-DRAFT)
			var m=slope_to(z,drop)
			if m>=fall:continue
			far=z
			bend=minf(1.5,(z-CREST)*(z-CREST)*.5/maxf(drop,.1)*.96)
			fall=m
			if m<.60:break
	if far==.0 or fall>.82:
		refused="far %.2f fall %.2f"%[far,fall]
		return null
	var line=PackedFloat32Array()
	var steps=int(ceil((far-near)/.15))
	for i in steps+1:
		var z=lerpf(near,far,float(i)/steps)
		var d=maxf(z-crest,.0)
		var y=KEEL-(d*d*.5/bend if d<fall*bend else fall*(d-fall*bend*.5))
		var low=under.call(z)
		if low>KEEL-.10:
			refused="sand %.2f at %.2f"%[low,z]
			return null
		line.append(minf(KEEL,maxf(y,low+.245)))
	return {"far":far,"line":line,"steps":steps,"fall":fall}

# The place on the chart that lies at the water line over (x,z) of a frame. The
# world is round: down at the end of the way is not down in the yard.
static func over_sea(w,pose,back,x,z)->Vector2:
	var y=.0
	var p=Vector2.ZERO
	for i in 3:
		p=w.coords(pose*Vector3(x,y,z))
		y=(back*(w.up(p)*w.R)).y
	return p

static func launch_way(parent,w,s,near):
	var back=parent.transform.affine_inverse()
	var pose=parent.transform
	var under=func(p):
		var q=over_sea(w,pose,back,p.x,p.z)
		return (back*(w.up(q)*(w.R+w.altitude(q)))).y
	var sea=func(z):
		return (back*(w.up(over_sea(w,pose,back,.0,z))*w.R)).y
	var depth=func(z):return -w.altitude(over_sea(w,pose,back,.0,z))
	var ground=func(z):return maxf(under.call(Vector3(.0,.0,z)),maxf(under.call(Vector3(-.4,.0,z)),under.call(Vector3(.4,.0,z))))
	var plan=launch_line(ground,sea,depth,near)
	if plan==null:return null
	var bed=parent.get_child(0).mesh
	var bank=bed.get_meta("timber")
	var out=[PackedVector3Array(),PackedVector3Array(),PackedVector2Array(),PackedColorArray(),PackedInt32Array()]
	var dice=RandomNumberGenerator.new()
	dice.seed=hash(Vector2i((s.p*8.).round()))
	for p in bed.get_meta("feet"):
		var low=under.call(p)
		if low<p.y:span(out,bank.leg,Vector3(p.x,low-.18,p.z),p+Vector3.UP*.04,1.35,p.x*9.,.86)
	var steps=plan.steps
	var line=[]
	for i in steps+1:line.append(Vector3(.0,plan.line[i]-REEVE,lerpf(near,plan.far,float(i)/steps)))
	# Straight bearers from knot to knot, raised until the whole line lies under them.
	var knots=[0]
	while knots[-1]<steps:knots.append(steps if steps-knots[-1]<5 else knots[-1]+3)
	var high=knots.map(func(i):return line[i].y)
	for n in knots.size()-1:
		var over=.0
		for i in range(knots[n],knots[n+1]+1):over=maxf(over,line[i].y-lerpf(high[n],high[n+1],float(i-knots[n])/(knots[n+1]-knots[n])))
		if n:high[n]+=over
		high[n+1]+=over
	# Never uphill: where the shoulder asks for more, it starts a little lower.
	for n in range(1,high.size()):high[n]=minf(high[n],high[n-1]-(.0 if n<2 else .004))
	for n in knots.size()-1:
		for i in range(knots[n],knots[n+1]+1):line[i].y=lerpf(high[n],high[n+1],float(i-knots[n])/(knots[n+1]-knots[n]))
	var last=-1
	for i in steps:
		var a=line[i]
		var b=line[i+1]
		var along=(b-a).normalized()
		var up=along.cross(Vector3.RIGHT).normalized()
		var kind=dice.randi()%6
		if kind==last:kind=(kind+1+dice.randi()%4)%6
		last=kind
		var lie=Basis(Vector3.RIGHT,up,Vector3.RIGHT.cross(up))
		lie=lie.rotated(up,dice.randf_range(-.05,.05)+(PI if dice.randf()<.5 else .0)).rotated(along,dice.randf_range(-.02,.02))
		lie=lie*Basis.from_scale(Vector3(dice.randf_range(1.10,1.21),1.,a.distance_to(b)/.143))
		var seat=a.lerp(b,.5)+up*(.044+dice.randf_range(-.004,.004))+Vector3.RIGHT*dice.randf_range(-.02,.02)
		lay(out,bank["plank"+str(kind)],Transform3D(lie,seat),dice.randf_range(.72,1.))
	for side in [-1,1]:
		for n in knots.size()-1:
			var a=line[knots[n]]
			var b=line[knots[n+1]]
			var slack=(b-a).normalized()*.05
			span(out,bank.beam,a+Vector3(.36*side,-.03,.0)-slack,b+Vector3(.36*side,-.03,.0)+slack,1.05,knots[n],.84)
			var edge=Vector3((.492+dice.randf_range(-.005,.005))*side,.088,.0)
			span(out,bank.beam,a+edge+slack*.2,b+edge+slack*.7,.62,knots[n]*1.7,dice.randf_range(.86,1.))
	# Greased skids across the boards. The keel runs over these and touches
	# nothing else. Three blocks on the deck carry on the same height.
	var tops=PackedVector2Array([Vector2(-2.4,KEEL+.012)])
	for z in [.05,.45,.86]:cross(out,bank.beam,z,KEEL,.30,.86)
	tops.append(Vector2(near,line[0].y+REEVE+.012))
	for n in range(1,knots.size()):tops.append(Vector2(line[knots[n]].z,line[knots[n]].y+REEVE+.012))
	for i in range(1,steps):
		if i%3!=0 and !(i-1 in knots):continue
		var up=(line[i+1]-line[i-1]).normalized().cross(Vector3.RIGHT).normalized()
		cross(out,bank.beam,line[i].z,line[i].y+REEVE,.36,.70,up)
	for i in range(2,steps+1):
		var end=i==steps
		if !end and (i%5!=3 or steps-i<3):continue
		var p=line[i]
		for side in [-1,1]:
			var foot=Vector3((.585 if end else .40)*side,.0,p.z-(.03 if end else .0))
			var low=minf(under.call(foot),(back*(w.up(w.coords(pose*foot))*(w.R+w.altitude(w.coords(pose*foot))))).y)
			low=minf(low,p.y-.1)
			var top=Vector3(foot.x-.01*side,p.y+(.03 if end else -.01),foot.z)
			span(out,bank.leg,Vector3(foot.x+.03*side,low-.24,foot.z),top,1.12 if end else .95,i+side,.8)
			if end:lay(out,bank.post,Transform3D(Basis(Vector3.UP,1.9*side+s.id).scaled(Vector3(.92,.8,.92)),top-Vector3.UP*.02))
			elif p.y-low>.17:lay(out,bank.collar,Transform3D(Basis(Vector3.UP,i*1.3+side),top-Vector3.UP*.09))
	var o=MeshInstance3D.new()
	o.name="Way"
	o.mesh=solid(out)
	o.material_override=bank.paints[s.team]
	parent.add_child(o)
	w.mirrors.below.way(w,parent.transform,o,bank.paints[s.team].get_shader_parameter("map"))
	parent.set_meta("way",{"far":plan.far,"tops":tops,"fall":plan.fall})
	keep_clear(parent,w,s,plan.far)
	return o

# A skid from side to side whose upper edge lies at the height y.
static func cross(out,beam,z,y,half,thick,up=Vector3.UP):
	var r=beam_half(beam)*thick
	var at=Vector3(.0,y,z)-up*r
	span(out,beam,at+Vector3(-half,.0,.0),at+Vector3(half,.0,.0),thick,.0,.8)

static var beam_radius=.0
static func beam_half(beam)->float:
	if beam_radius==.0:
		for v in beam[0]:beam_radius=maxf(beam_radius,maxf(absf(v.x),absf(v.z)))
	return beam_radius

# Nobody walks across the way and no other boat lies over its end. Not saved:
# it follows from the building, like the ramp itself.
static func keep_clear(parent,w,s,far):
	var cells={}
	var pose=parent.transform
	for i in range(6,int(far/.25)+2):
		for x in [-.5,-.25,.0,.25,.5]:cells[Vector2i((w.coords(pose*Vector3(x,.0,i*.25))*2.).round())]=true
	var front=[]
	for d in [-2.4,-1.2,.0,1.2,2.6,3.9]:front.append(over_sea(w,pose,pose.affine_inverse(),.0,far+d))
	w.reserve_lane(s.id,cells.keys(),front)
	for o in w.props:
		if o.get("site_hush",false) or o.p.distance_squared_to(s.p)>49.:continue
		var q=pose.affine_inverse()*w.spot(o.p)
		if absf(q.x)<.55+(crown(w,o) if o.kind!=w.fern else .5*o.size) and q.z>.8 and q.z<far+.5:
			o.site_hush=true
			w.position_prop(o)
	if w.groves:
		for o in w.groves.brush:
			if o.p.distance_squared_to(s.p)>49.:continue
			var q=pose.affine_inverse()*w.spot(o.p)
			if absf(q.x)<.55+.6*o.size and q.z>.0 and q.z<far+.5:
				o.trim=.0
				w.groves.seat(o)
