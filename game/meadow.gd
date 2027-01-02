extends RefCounted

# A moving window of world cells. The GPU reads the actual height field, so the
# roots move with the planet and with spells. A cell retains its jitter forever.
const Looks=preload("res://looks.gd")
var rings
var pressure:Image
var stamp:ImageTexture
var tips:MultiMeshInstance3D
var mat:ShaderMaterial
var kind=-1
var last=-1.
var marks={}
var prev={}
var sweep_clock=-1.
var seen_tick=-1
# Frame of the last writing. The panels then wait one frame.
var wrote=-1
func sync(w,g,now:float):
	var next=g.settings.MEADOWS.find(g.settings.meadow)
	if next!=kind:
		kind=next
		w.sea_mat.set_shader_parameter("meadow_kind",kind)
		if tips:tips.visible=false
		if rings:
			for ring in rings.rings:ring[0].visible=false
		if kind==0:
			marks.clear()
			prev.clear()
			last=-1.
			return
		if !pressure:
			pressure=Image.create_empty(1024,512,false,Image.FORMAT_RGB8)
			stamp=ImageTexture.create_from_image(pressure)
			w.sea_mat.set_shader_parameter("trample",stamp)
		if kind>1 and !tips:setup(w)
	if kind<1:return
	var climate=g.climate.state
	# Trodden grass is written on a frame without a battle step where there is one.
	var resting=g.front or g.tick_count==seen_tick
	seen_tick=g.tick_count
	if last<0. or now<last or now-last>=(.068 if resting else .118)*(1.+g.strain):
		if last<0. or now<last:
			pressure.fill(Color.BLACK)
			marks.clear()
			prev.clear()
			stamp.update(pressure)
		last=now
		if !g.front:traces(g,now)
		wrote=Engine.get_process_frames()
	if Looks.on("grass_far"):
		if !rings:rings=preload("res://turf_rings.gd").new()
		var showing=kind>1 and tips!=null and climate.z<.42 and rings.subject(w,g)[1]<27. and !g.front
		rings.sync(w,g,1.-smoothstep(11.,27.,rings.subject(w,g)[1]) if showing else 0.)
	if !tips:return
	var touring=g.front and g.overflight!=null and g.sight!=null and g.sight.last.is_finite()
	var where=rings.subject(w,g) if rings else [g.centre,g.distance]
	var distance=g.sight.previous_distance if touring else where[1]
	tips.visible=kind>1 and distance<(27. if climate.z<.42 else 15.) and (touring or !g.front)
	if !tips.visible:return
	mat.set_shader_parameter("centre",g.sight.last if touring else where[0])
	mat.set_shader_parameter("climate",climate)
	mat.set_shader_parameter("wild",kind==3)
	mat.set_shader_parameter("view_range",distance)
	mat.set_shader_parameter("proximity",1.-smoothstep(11.,27.,distance))
	for key in ["spring","turf_sun","sites","site_count","yards","yard_ways","aftermath_map","aftermath_live","aftermath_fade","lay_map"]:
		var x=w.sea_mat.get_shader_parameter(key)
		if x!=null:mat.set_shader_parameter(key,x)

func traces(g,now):
	var did=!marks.is_empty()
	var seen={}
	for u in g.units:
		if u.hp<=0 or u.ship or u.get("transport",0) or u.garrison or u.air>.02 or u.drown>0:continue
		if u.p.distance_squared_to(g.centre)>240.:continue
		var delta:Vector2=u.p-prev.get(u.id,u.p)
		seen[u.id]=u.p
		if delta.length_squared()<.00002:continue
		var locus:Vector2=u.p*4.+Vector2(511.5,255.5)
		var base=Vector2i(locus.round())
		var dir=delta.normalized()*.49+Vector2(.5,.5)
		for y in range(-1,2):
			for x in range(-1,2):
				var at=base+Vector2i(x,y)
				if at.x<0 or at.x>=1024 or at.y<0 or at.y>=512:continue
				var lift=1.-smoothstep(.27,1.75,locus.distance_to(Vector2(at)))
				if lift<.02:continue
				var expiry=now+1.26*lift
				if !marks.has(at) or marks[at].z<expiry:marks[at]=Vector3(dir.x,dir.y,expiry)
	prev=seen
	if !did and marks.is_empty():return
	for at in marks.keys():
		var v=marks[at]
		var power=smoothstep(.0,1.26,v.z-now)
		pressure.set_pixelv(at,Color(v.x,v.y,power))
		if v.z<=now:marks.erase(at)
	stamp.update(pressure)

func setup(w):
	mat=ShaderMaterial.new()
	mat.shader=preload("res://meadow.gdshader")
	mat.set_shader_parameter("field",w.tex)
	mat.set_shader_parameter("grain_table",w.sea_mat.get_shader_parameter("grain_table"))
	mat.set_shader_parameter("trample",stamp)
	mat.set_shader_parameter("currents",w.sea_mat.get_shader_parameter("currents"))
	mat.set_shader_parameter("villages",Vector4(w.BASE.x+2.,w.BASE.y+1.15,w.RED.x-2.,w.RED.y+1.5))
	mat.set_shader_parameter("basin",w.BASIN)
	mat.set_shader_parameter("map_grassland",w.sea_mat.get_shader_parameter("map_grassland"))
	mat.set_shader_parameter("look_ground",Looks.on("ground_material"))
	if w.stage_index>=0 or !w.match_map.is_empty():
		var tint=w.profile.ecology if w.stage_index>=0 else w.match_map.tint
		mat.set_shader_parameter("tint",Vector3(tint[0],tint[1],tint[2]))
	var surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Root pair, bent shoulder pair and one tip. Six different azimuths.
	for k in 6:
		for v in [0,1,2,2,1,3,2,3,4]:
			var edge=[-1.,1.,-.53,.53,0.][v]
			var rise=[0.,0.,.54,.54,1.][v]
			surface.add_vertex(Vector3(edge,rise,k))
	surface.index()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=surface.commit()
	mm.instance_count=128*128
	var buf=PackedFloat32Array()
	buf.resize(mm.instance_count*12)
	for i in mm.instance_count:
		buf[i*12]=1.
		buf[i*12+5]=1.
		buf[i*12+10]=1.
	mm.buffer=buf
	tips=MultiMeshInstance3D.new()
	tips.multimesh=mm
	tips.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tips.custom_aabb=AABB(Vector3(-60,-60,-60),Vector3(120,120,120))
	tips.material_override=mat
	w.add_child(tips)
