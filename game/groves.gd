extends Node3D

# Build 45, look "groves": which tree stands where, its crown, and the bushes in
# its shade. Tree positions, sizes, timber and save order stay exactly as they were.
const CANOPY=preload("res://canopy.gdshader")
const OAK=preload("res://models/leafy_oak.res")
const FIR=preload("res://models/fir.res")
const SHRUB=preload("res://models/shrub.res")
const Horizon=preload("res://atmosphere.gd")
const LIMIT=1800
const CELL=26.
var w
var brush=[]
var cells={}
var pending=false
static var woods_paint

static func paint(species:int,mesh:Mesh,atlas=null)->ShaderMaterial:
	var mat=ShaderMaterial.new()
	mat.shader=CANOPY
	mat.set_shader_parameter("species",species)
	mat.set_shader_parameter("leaf",true)
	mat.set_shader_parameter("mineral",Horizon.crown_light())
	if atlas:mat.set_shader_parameter("map",atlas)
	var box=mesh.get_aabb()
	var flex=[.62,.46,.74][species]
	mat.set_shader_parameter("crown_shape",Vector4(box.position.y,1./box.size.y,flex,2./maxf(box.size.x,box.size.z)))
	return mat

# Palms belong to the shore, broad crowns to the inland groves. The low noise
# keeps neighbours together, so a wood reads as one wood and not as a salad.
static func broad(world,p:Vector2,h:float,bias:float)->bool:
	var sea=0.
	for i in 8:
		var a=Vector2.from_angle(TAU*i/8.)
		if world.altitude(p+a*3.2)<.06:sea+=1.
		if world.altitude(p+a*7.)<.06:sea+=.55
	var grove=world.noise.get_noise_2d(p.x*.62+311.,p.y*.62-97.)
	var damp=clampf(sea/5.,0.,1.)
	# Slim palms around the two settlements, so yards and tower feet stay in sight.
	var home=1.-smoothstep(7.5,10.5,minf(p.distance_to(world.BASE),p.distance_to(world.RED)))
	return grove-.62*damp+.26*smoothstep(.7,1.7,h)+.17-.22*bias-1.6*home>.0

static func alpine(world,p:Vector2,h:float)->bool:
	return h+.55*world.noise.get_noise_2d(p.x*.5-60.,p.y*.5+200.)>1.42

static func meadow_flower(world,p:Vector2)->bool:
	return world.noise.get_noise_2d(p.x*1.1-40.,p.y*1.1+71.)>.06

func setup(world):
	w=world
	var rng=RandomNumberGenerator.new()
	rng.seed=hash([w.layout,"undergrowth"])
	var trees={}
	for o in w.props:
		if o.small or o.kind not in [w.trees,w.oak] or o.get("site_hush",false):continue
		var key=Vector2i((o.p/3.).floor())
		if !trees.has(key):trees[key]=[]
		trees[key].append(o)
	var seats=[]
	for key in trees:
		for o in trees[key]:
			var near=0
			for x in range(-1,2):
				for y in range(-1,2):
					for q in trees.get(key+Vector2i(x,y),[]):
						if q!=o and q.p.distance_squared_to(o.p)<9.:near+=1
			var count=0 if near==0 else (2 if near<2 else mini(6,2+near))
			for i in count:
				var p=o.p+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.30,1.55)
				seats.append([p,rng.randf_range(.17,.40)*(1.12 if near>2 else .92),rng.randf()*TAU,rng.randf()])
	# An even thinning keeps the budget without emptying one coast.
	var keep=minf(1.,float(LIMIT)/maxf(1.,seats.size()))
	if !w.match_map.is_empty():keep*=w.match_map.country.brush
	for s in seats:
		if rng.randf()>keep or !clear_ground(s[0],true):continue
		var item={"p":s[0],"size":s[1],"spin":s[2],"shade":s[3]}
		brush.append(item)
		var key=Vector2i((s[0]/CELL).floor())
		if !cells.has(key):cells[key]=[]
		cells[key].append(item)
	var mat=paint(2,SHRUB)
	w.plant_mats["undergrowth"]=mat
	if !w.match_map.is_empty():mat.set_shader_parameter("turning",minf(.0,w.match_map.country.get("turning",.0)))
	for key in cells:
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=SHRUB
		mm.instance_count=cells[key].size()
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.material_override=mat
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=.3
		add_child(node)
		for i in cells[key].size():
			var item=cells[key][i]
			item.mm=mm
			item.id=i
			var v=lerpf(.40,.60,item.shade)
			mm.set_instance_color(i,Color(v,v,v,1.))
			seat(item)
	print("UNDERGROWTH ",brush.size()," in ",cells.size()," groups")

func clear_ground(p:Vector2,first=false)->bool:
	var h=w.altitude(p)
	if h<.42:return false
	var e=.3
	var grade=Vector2(w.altitude(p+Vector2(e,0))-w.altitude(p-Vector2(e,0)),w.altitude(p+Vector2(0,e))-w.altitude(p-Vector2(0,e))).length()/(2.*e)
	if grade>.72:return false
	for pair in w.occupied:
		if p.distance_squared_to(pair[0])<pow(pair[1]+.62,2.):return false
	if !first:return true
	if w.homes.any(func(home):return p.distance_to(home)<5.2) or p.distance_to(w.VENT)<4.:return false
	for gate in w.GATES:
		if p.distance_to(gate)<3.4:return false
	for i in 2:
		var dir=(w.GATES[i]-w.BASE).normalized()
		var line=p-w.BRIDGES[i]
		if absf(line.dot(dir.orthogonal()))<2.66 and absf(line.dot(dir))<10.5:return false
	# Trodden ways stay open.
	var sites=w.sea_mat.get_shader_parameter("sites")
	var n=w.sea_mat.get_shader_parameter("site_count")
	var yards=w.sea_mat.get_shader_parameter("yards") if !w.match_map.is_empty() else null
	if sites!=null and n!=null:
		for i in mini(n,sites.size()):
			var a:Vector2=sites[i]
			var home=w.BASE+Vector2(2.,1.15) if a.x<0. else w.RED+Vector2(-2.,1.5)
			if yards!=null:home=yards[i]
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,home))<1.1:return false
	return w.stage_index<0 or !w.Maps.clear_plot(w.profile,p,true)

func seat(item):
	if item.has("staged") or item.has("sinks"):return
	item.mm.set_instance_transform(item.id,pose_of(item))

func pose_of(item)->Transform3D:
	var size=maxf(.001,item.size*item.get("trim",1.)) if !item.get("gone",false) and clear_ground(item.p) else .001
	var axes=w.frame(item.p)
	return Transform3D(axes.rotated(axes.y,item.spin).scaled(Vector3.ONE*size),w.up(item.p)*(w.R+w.altitude(item.p)+.40*size-.03))

# Flatten Land takes the bushes of its ring for good.
func clear_ring(p:Vector2,r:float):
	for item in brush:
		if item.get("gone",false) or item.p.distance_squared_to(p)>r*r:continue
		var from=pose_of(item)
		item.gone=true
		w.sink(item,from,.05+.3*item.p.distance_to(p)/r)
# After a save was loaded: the bushes as its clearings say.
func reclear():
	for item in brush:
		item.gone=!w.clearings.is_empty() and w.bare(item.p)
		seat(item)

func disturb(p:Vector2,reach:float):
	if brush.is_empty():return
	var lo=Vector2i(((p-Vector2.ONE*reach)/CELL).floor())
	var hi=Vector2i(((p+Vector2.ONE*reach)/CELL).floor())
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			for item in cells.get(Vector2i(x,y),[]):
				if item.p.distance_squared_to(p)<reach*reach:seat(item)
