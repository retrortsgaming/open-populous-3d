extends RefCounted

# What stands on the far shore of mission 8 for the whole mission: the bell
# at East and a dozen boats at three moorings. Pictures only.
const Shore=preload("res://m08_shore.gd")
var owner_ref
var v:
	get:return owner_ref.get_ref()
var g
var bell={}
var burning=[]

func _init(mission):
	owner_ref=weakref(mission)
	g=mission.g

func render(_dt,sails):
	var job=v.scene_job()
	if bell.is_empty():
		bell=Shore.make_bell(v)
		Shore.stand(v,bell.root,Shore.bell(v),Shore.TURNED)
		_room()
		load("res://prop_art.gd").open_view(g.world,Shore.bell(v),.95,1.7)
		# The cages come later in the mission. Their art is read now, not then.
		for id in ["sea_cell","prison_stakes","slipway","lamp_post"]:
			if ResourceLoader.exists("res://models/"+id+".glb"):g.asset(id).free()
	bell.root.visible=g.visible_at(Shore.bell(v))
	var swing=job.swing() if job and job.has_method("swing") else .015*sin(g.elapsed*.8)
	bell.swing.rotation.x=swing
	# The rope hangs straight down again whatever the bell does, only later.
	bell.rope.rotation.x=-.72*swing
	_rafts(job.rafts(sails.now()) if job and job.has_method("rafts") else [])
	if job and job.has_method("boats"):
		for b in job.boats(sails.now()):sails.show(b[0],b[1],b[2],b[3],b[4])
		return
	for b in resting(v):sails.show(b[0],b[1],b[2],b[3],b[4])

# How they lie before anybody rings: [p, heading, red, lamp, sunk].
static func resting(v)->Array:
	# Dark until the crews are aboard, one small lamp each while they wait.
	# After the first stroke in years the heads come up, and the lamps with them.
	var lamp=.8 if v.state.phase>v.route.find("v8k") else .35 if v.state.phase>v.route.find("v8j") else .0
	return Shore.lying(v,[lamp,lamp,lamp])

# Every hull of this sea by the rules, seen or not, as [place, heading]. The boats
# of the fleet keep clear of them (arrivals_gate.gd). Kept for one tick.
static var held=[0,-1,[],-1]
static func hulls(v)->Array:
	if held[0]==v.get_instance_id() and held[1]==v.state.clock and held[3]==v.state.phase:return held[2]
	var job=v.scene_job()
	var list=[]
	if job and job.has_method("hulls"):list=job.hulls()
	else:
		for b in (job.boats(float(v.state.clock)) if job and job.has_method("boats") else resting(v)):list.append([b[0],-b[1].angle()])
	held=[v.get_instance_id(),v.state.clock,list,v.state.phase]
	return list

# How large a raft is, against the metres of its own file. Its fire shrinks less.
const HULL=.8
const BLAZE=.9
# Two rafts of tarred logs, set alight and left to the current. Built once,
# the first time one is due, and shown wherever the saved clock says.
func _rafts(rows):
	if burning.is_empty():
		if rows.is_empty() or (rows[0]==null and rows[1]==null):return
		for i in 2:burning.append(_raft(i))
	for i in 2:
		var o=burning[i]
		var row=rows[i] if i<rows.size() else null
		o.node.visible=row!=null and g.visible_at(row[0])
		if !o.node.visible:continue
		var w=g.world
		var basis=w.frame(row[0])
		basis=basis.rotated(basis.y,-row[1].angle())
		var wave=g.water.hull(row[0],basis,1.2*HULL,g.elapsed)
		var turn=wave.basis.rotated(wave.basis.x.normalized(),row[3]*.5)
		o.node.transform=Transform3D(turn,wave.origin-basis.y*(.9*row[3]+.5*(1.-smoothstep(0.,.4,row[2]))))
		var fire=row[2]*(1.-smoothstep(.1,.75,row[3]))
		for j in o.flames.size():o.flames[j].scale=Vector3.ONE*maxf(.001,o.sizes[j]*BLAZE*fire)
		for f in o.flames:f.visible=fire>.01
		o.spark.visible=fire>.4
		o.glint.scale=Vector3(3.4,3.2,1.)*BLAZE*maxf(.001,fire)
		o.smoke.visible=fire>.01
		o.smoke.set_instance_shader_parameter("density",fire*1.2)
		o.smoke.set_instance_shader_parameter("column",1.)
		var t=g.elapsed+i*3.7
		o.lamp.light_energy=fire*(1.7+.26*sin(t*9.1)+.18*sin(t*14.3))
		o.fire_shade.set_shader_parameter("time",g.elapsed)
		o.fire_shade.set_shader_parameter("power",.5)
		o.smoke_shade.set_shader_parameter("time",g.elapsed)
		o.coal.set_shader_parameter("time",t)
		o.coal.set_shader_parameter("power",fire)
		_froth(o,row,1.-smoothstep(0.,.5,row[3]))
		o.smoke_shade.set_shader_parameter("power",.8)

# The island's fires take their pattern from where they stand. This one
# travels, so its flames and smoke carry a number of their own instead.
func _afloat(path,from,number):
	var shade=Shader.new()
	var code=load(path).code
	if from not in code:push_warning("Raft fire: %s has changed"%path)
	shade.code=code.replace(from,"%.3f"%number)
	var mat=ShaderMaterial.new()
	mat.shader=shade
	mat.set_shader_parameter("currents",g.climate.Air.currents)
	return mat

# The wood of raft i, burning from the brushwood outward. The second one lies
# the other way round in the water. Returns [model, material].
func _logs(i,root):
	var art=Shore.model(g,"fire_raft",0,2.8*HULL,-.19*HULL)
	art.rotation.y=PI*i
	var coal=ShaderMaterial.new()
	coal.shader=preload("res://story_raft.gdshader")
	coal.set_shader_parameter("map",art.get_child(0).get_active_material(0).albedo_texture)
	art.get_child(0).material_override=coal
	root.add_child(art)
	return [art,coal]

# White water round her: a sheet of 8 by 5 points that lies on the waves.
const LONG=[-3.6,-2.7,-1.9,-1.1,-.3,.5,1.2,2.]
const WIDE=[-1.7,-1.,0.,1.,1.7]
static var sheet:ArrayMesh
func _foam(root):
	if !sheet:
		var spots=PackedVector3Array()
		var ups=PackedVector3Array()
		var uvs=PackedVector2Array()
		var tri=PackedInt32Array()
		var step0=4   # every field is cut once more, so the shader can bend it
		for j in 4*step0+1:
			for i in 7*step0+1:
				var a=mini(i/step0,6)
				var b=mini(j/step0,3)
				var x=lerpf(LONG[a],LONG[a+1],float(i-a*step0)/step0)
				var z=lerpf(WIDE[b],WIDE[b+1],float(j-b*step0)/step0)
				spots.append(Vector3(x,0.,z))
				ups.append(Vector3.UP)
				uvs.append(Vector2(x,z))
				if i<7*step0 and j<4*step0:
					var k=j*(7*step0+1)+i
					tri.append_array([k,k+1,k+7*step0+2,k,k+7*step0+2,k+7*step0+1])
		var data=[]
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX]=spots
		data[Mesh.ARRAY_NORMAL]=ups
		data[Mesh.ARRAY_TEX_UV]=uvs
		data[Mesh.ARRAY_INDEX]=tri
		# Which of the 40 measured heights a point lies between.
		var where=PackedFloat32Array()
		for j in 4*step0+1:
			for i in 7*step0+1:where.append_array([float(i)/step0,float(j)/step0])
		data[Mesh.ARRAY_CUSTOM0]=where
		sheet=ArrayMesh.new()
		sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},Mesh.ARRAY_CUSTOM_RG_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		sheet.custom_aabb=AABB(Vector3(-3.6,-.6,-1.7),Vector3(5.6,1.2,3.4))
	var o=MeshInstance3D.new()
	o.mesh=sheet
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint=ShaderMaterial.new()
	paint.shader=preload("res://story_foam.gdshader")
	o.material_override=paint
	o.sorting_offset=-1.
	root.add_child(o)
	return o

# The sheet keeps level while the raft rocks in it.
func _froth(o,row,power):
	var w=g.world
	var basis=w.frame(row[0])
	basis=basis.rotated(basis.y,-row[1].angle())
	var up=w.up(row[0])
	var middle=up*w.R
	o.foam.global_transform=Transform3D(basis*Basis.from_scale(Vector3(HULL,1.,HULL)),middle)
	var swell=PackedFloat32Array()
	for z in WIDE:
		for x in LONG:
			var q=w.coords(middle+(basis.x*x+basis.z*z)*HULL)
			# The sea is a ball: seen from the raft it falls away a little.
			swell.append((w.up(q)*(w.R+g.water.level(q,g.elapsed))-middle).dot(up)+.018)
	o.foam.material_override.set_shader_parameter("swell",swell)
	o.foam.material_override.set_shader_parameter("now",g.elapsed)
	o.foam.material_override.set_shader_parameter("power",power)

func _raft(i):
	var root=Node3D.new()
	root.name="FireRaft%d"%i
	g.board.add_child(root)
	var wood=_logs(i,root)
	var foam=_foam(root)
	var flames=[]
	# They come out of the brushwood: every foot lies a hand deep in it.
	var sizes=[1.55,1.2,1.05,1.15,.8]
	var roots=[Vector3(.05,.27,.08),Vector3(.44,.31,.36),Vector3(-.36,.20,-.30),Vector3(.52,.33,-.42),Vector3(-.30,.20,.38)]
	var tongues=g.climate.Looks.on("living_fire")
	var shade=_afloat("res://flame_tongue.gdshader","floor(dot(foot,vec3(7.3,3.7,5.9))*4.)*.173",1.7+2.9*i)
	var fume=_afloat("res://smoke_column.gdshader","dot(foot,vec3(3.43,7.53,5.24))",2.3+1.9*i)
	for j in 5:
		var f=g.climate.cloud(3,14,root,sizes[j])
		f.position=HULL*roots[j].rotated(Vector3.UP,PI*i)
		f.rotation.y=j*1.3
		if tongues:f.material_override=shade
		flames.append(f)
	var smoke=g.climate.cloud(4,17,root,1.4)
	smoke.position.y=.85
	if tongues:smoke.material_override=fume
	smoke.custom_aabb=AABB(Vector3(-4.,-.1,-4.),Vector3(10.,9.,8.))
	var spark=g.climate.cloud(5,20,root,2.3)
	spark.position=HULL*Vector3(.2,.35,0.).rotated(Vector3.UP,PI*i)
	var glint=g.fx.flame(root,Color("ff7321"),2.9,2.6,.13)
	glint.position.y=.5
	var lamp=OmniLight3D.new()
	lamp.light_color=Color("ff8a35")
	lamp.omni_range=7.
	lamp.omni_attenuation=1.3
	lamp.light_specular=.6
	lamp.shadow_enabled=false
	lamp.position.y=1.1
	root.add_child(lamp)
	return {"node":root,"coal":wood[1],"foam":foam,"flames":flames,"sizes":sizes,"smoke":smoke,"spark":spark,"glint":glint,"lamp":lamp,"fire_shade":shade,"smoke_shade":fume}

# The families set their lamps down on this lawn, and the village sends its
# evening lanterns up from it. Not between the posts.
func _room():
	if !g.lanterns:return
	var at=Shore.bell(v)
	if g.lanterns.signs:
		var row=g.lanterns.signs.hearths
		for i in row.size():
			if row[i].distance_to(at)>=1.5:continue
			var best=-INF
			for k in 24:
				var q=at+Vector2.from_angle(TAU*k/24.)*2.1
				var room=minf(2.4,q.distance_to(g.gates[1].p))-2.*absf(g.world.altitude(q)-g.world.altitude(at))
				for block in g.world.occupied:room=minf(room,block[0].distance_to(q)-block[1]+.6)
				if room>best:
					best=room
					row[i]=q
	for zone in g.lanterns.zones:
		for slot in zone.slots:
			if slot.p.distance_to(at)>=1.5:continue
			var out=slot.p-at
			slot.p=at+(out.normalized() if out.length()>.1 else Vector2.RIGHT)*1.7
			slot.height=maxf(.0,g.world.altitude(slot.p))
