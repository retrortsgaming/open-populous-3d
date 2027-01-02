extends RefCounted

# Every strip, the wave sheet and the grit reuse a fixed surface. UV is
# a parameter domain, never a camera image. Simulation owns the geometry's
# anchor, age and contact row, so a save cannot restart the animation.
const PREVIEW=preload("res://storm_path.gdshader")
const FRONT=preload("res://breaker.gdshader")
const SHADOW=preload("res://storm_shade.gdshader")
const COLUMN=preload("res://funnel.gdshader")
const SPLINTER=preload("res://spindrift.gdshader")
static var templates={}
static var noise_map
var g
var w
var parent
var guide
var prepared={}
var timer=.0
var cursor_alpha=.0
var previous=.0
var previous_path={}
var density=1.

func _init(manager,game):
	parent=manager
	g=game
	w=g.world
	prepare_templates()
	# Resolve shader uniforms while loading the island. Subsequent
	# independent effects only need lightweight material instances.
	for shader in [FRONT,COLUMN,SPLINTER,SHADOW,PREVIEW]:
		prepared[shader]=prepare(shader)
	guide=material(PREVIEW)
	var mesh=surface(parent,templates.path,guide)
	mesh.visible=false
	parent.set_meta("breaker_path",mesh)

static func prepare_templates():
	if noise_map==null:
		var noise=FastNoiseLite.new()
		noise.seed=41927
		noise.frequency=.061
		noise.fractal_octaves=5
		noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		var field=noise.get_seamless_image(256,256,false,false,.11,true)
		field.generate_mipmaps()
		noise_map=ImageTexture.create_from_image(field)
		templates.body=grid(104,58,1,true)
		templates.shade=grid(32,32)
		templates.air=grid(64,34,4)
		templates.bits=carried_mesh()
		templates.contacts=contact_mesh()
		templates.foam=grid(1,5,754)
		templates.path=grid(64,64)

# Distinct layers never bridge strips with a diagonal triangle.
static func patch(v,idx,nx,ny,band):
	for j in ny+1:
		for i in nx+1:
			var p=v.size()
			v.append(Vector3(float(i)/nx,float(j)/ny,float(band)))
			if j==ny or i==nx:continue
			idx.append_array(PackedInt32Array([p,p+nx+1,p+1,p+1,p+nx+1,p+nx+2]))

static func grid(nx,ny,layers=1,deep=false):
	var v=PackedVector3Array()
	var idx=PackedInt32Array()
	# Integrate the low-resolution absorption volume first so that the
	# thinner breaking water and windblown foam always resolve on top.
	if deep:patch(v,idx,76,15,-1)
	for band in layers:patch(v,idx,nx,ny,band)
	return triangles(v,idx)

static func carried_mesh():
	# Long ground wisps need closer samples on a hillside. Short
	# splinters use fewer segments and do not pay for the denser arcs.
	var v=PackedVector3Array()
	var idx=PackedInt32Array()
	for band in 268:
		var steps=11 if band<64 else (8 if band<162 else 4)
		patch(v,idx,1,steps,band)
	return triangles(v,idx)

static func contact_mesh():
	var v=PackedVector3Array()
	var idx=PackedInt32Array()
	for band in 36:
		var steps=29 if band<2 else (6 if band<13 else 3)
		patch(v,idx,1,steps,band)
	return triangles(v,idx)

static func triangles(v,idx):
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v
	arr[Mesh.ARRAY_INDEX]=idx
	var m=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return m

func material(shader):
	return prepared[shader].duplicate()

func prepare(shader):
	var m=ShaderMaterial.new()
	m.shader=shader
	m.set_shader_parameter("field",w.tex)
	if shader!=PREVIEW and shader!=SHADOW:m.set_shader_parameter("curl_tex",noise_map)
	if shader==FRONT:
		for key in ["currents","overcast"]:
			m.set_shader_parameter(key,w.sea_mat.get_shader_parameter(key))
	return m

func surface(root,mesh,m):
	var o=MeshInstance3D.new()
	o.mesh=mesh
	o.custom_aabb=AABB(Vector3(-18,-18,-18),Vector3.ONE*36.)
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.material_override=m
	root.add_child(o)
	return o

func create(z):
	var wet=z.id=="tsunami"
	var o=Node3D.new()
	parent.add_child(o)
	var main=material(FRONT if wet else COLUMN)
	var particles=material(SPLINTER)
	var shade=material(SHADOW)
	shade.render_priority=-2
	# Fading hulls enter the transparent pass. Cover them before the spray.
	if wet:main.render_priority=2
	shade.set_shader_parameter("water",wet)
	var shadow=surface(o,templates.shade,shade)
	var piece=surface(o,templates.body if wet else templates.air,main)
	var air=surface(o,templates.foam if wet else templates.bits,particles)
	air.sorting_offset=.57
	particles.render_priority=3
	particles.set_shader_parameter("water",wet)
	var v={"obj":o,"mat":main,"bits":particles,"spray":air,"skin":piece,"shade":shade,"shadow":shadow}
	for m in [main,particles,shade]:
		m.set_shader_parameter("forward_axis",z.dir)
		m.set_shader_parameter("breadth",z.r)
		if m==shade:continue
		m.set_shader_parameter("variant",fposmod(z.token*.618033988,1.)*TAU)
		m.set_shader_parameter("red",z.side==1)
	if wet:
		var warning=material(PREVIEW)
		warning.set_shader_parameter("guide",false)
		warning.set_shader_parameter("source",z.start)
		warning.set_shader_parameter("axis",z.dir)
		warning.set_shader_parameter("breadth",z.r)
		warning.set_shader_parameter("travel",z.travel)
		warning.set_shader_parameter("enemy",g.tribes.foe(z.side))
		v.notice=warning
		v.mark=surface(parent,templates.path,warning)
		v.mark.position=w.spot(z.start+z.dir*(z.travel*.5))
		v.lamp=g.fx.radiance(o,Color("65e9ef"),4.83,0.,0.,1.21)
	else:
		v.lamp=g.fx.radiance(o,Color("ffd393") if !z.side else Color("ee7043"),4.21,.0,.0,1.05)
	update(z,v)
	return v

func preview():
	var mesh=parent.get_meta("breaker_path")
	var dt=clampf(g.elapsed-previous,.0,.09)
	previous=g.elapsed
	var active=g.armed=="tsunami" and g.pointed!=null and !g.photo and g.cursor.x>202 and g.state=="play"
	var path={}
	if active and g.reason(g.pointed,"tsunami")=="":path=parent.breaker_path(g.pointed)
	active=!path.is_empty()
	cursor_alpha=move_toward(cursor_alpha,1. if active else .0,dt*(8. if active else 6.))
	if active:
		if !previous_path.is_empty() and previous_path.start.distance_squared_to(path.start)>4.:
			cursor_alpha=minf(cursor_alpha,.19)
		previous_path=path
		mesh.position=w.spot(path.start+path.dir*(path.travel*.5))
		guide.set_shader_parameter("source",path.start)
		guide.set_shader_parameter("axis",path.dir)
		guide.set_shader_parameter("breadth",g.A.ACTIONS.tsunami.radius)
		guide.set_shader_parameter("travel",path.travel)
	mesh.visible=cursor_alpha>.002
	if mesh.visible:
		if g.water:g.water.upload(guide,g.elapsed)
		timer+=dt
		guide.set_shader_parameter("clock",timer)
		guide.set_shader_parameter("level",cursor_alpha)
	else:previous_path={}

func update(z,v):
	var wet=z.id=="tsunami"
	var up=w.up(z.p)
	v.obj.position=w.spot(z.p)
	v.obj.visible=w.up(z.p).dot(g.cam.position)>w.R-11.
	if wet:
		var warning=1.-smoothstep(.76,1.72,z.age)
		v.mark.visible=warning>.001 and !g.photo
		if v.mark.visible:
			if g.water:g.water.upload(v.notice,g.elapsed)
			v.notice.set_shader_parameter("clock",z.age)
			v.notice.set_shader_parameter("level",warning*smoothstep(.0,.13,z.age))
		# The visible sun disc is distinct from the overhead directional light.
		var star=w.sea_mat.get_shader_parameter("sunlight")
		if star is Vector3:
			v.mat.set_shader_parameter("disc",star)
			v.bits.set_shader_parameter("disc",star)
		v.mat.set_shader_parameter("dusk",g.climate.dusk)
		v.bits.set_shader_parameter("dusk",g.climate.dusk)
		v.mat.set_shader_parameter("hours",g.elapsed)
		v.mat.set_shader_parameter("run",z.travelled)
		v.mat.set_shader_parameter("reach",z.travelled-z.shore)
		v.bits.set_shader_parameter("reach",z.travelled-z.shore)
		v.mat.set_shader_parameter("blocked",z.blocked)
		v.shade.set_shader_parameter("blocked",z.blocked)
		v.bits.set_shader_parameter("blocked",z.blocked)
	if !v.obj.visible:return
	# The rules move forty times a second. The wind turns with every drawn frame.
	var age=z.age if wet else maxf(.0,z.age-.025+clampf(g.step_bank,.0,.025))
	var remaining=z.life-age
	var power=smoothstep(.0,.74,z.age)*smoothstep(.0,.95,remaining)
	v.lamp.light_energy=g.fx.test_gain*power*(1.72 if wet else .72)
	v.lamp.position=up*(1.08 if wet else .73)
	for m in [v.mat,v.bits,v.shade]:
		if (wet or m!=v.mat) and g.water:g.water.upload(m,g.elapsed)
		m.set_shader_parameter("phase_time",age)
		m.set_shader_parameter("left",remaining)
		m.set_shader_parameter("anchor",z.p)
		if m!=v.shade:m.set_shader_parameter("climate",g.climate.state)
		m.set_shader_parameter("sun",g.sun.global_transform.basis.z)
		m.set_shader_parameter("density",density)
