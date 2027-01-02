extends RefCounted

# A permanent lake. Everything reads the match clock, including spatter,
# and can therefore be reconstructed immediately after a pause or load.
const PERIOD=[2.97,3.83,4.39,3.43]
const OFFSET=[.61,1.48,2.27,3.82]
const HEIGHT=2.69
const DROPS=48
const HALF_G=7.85
const Lake=preload("res://molten.gdshader")
const Spray=preload("res://spatter.gdshader")
const Air=preload("res://atmosphere.gd")
var g
var w
var skin:ShaderMaterial
var fragments:ShaderMaterial
var pool:MeshInstance3D
var spray:MultiMeshInstance3D
var drops:MultiMesh
var place:Transform3D
var events=PackedVector4Array()
var rocks=[null,null,null,null]
var prior=-99.
var seen=false
var was_close=false
var distant=-1.
var pulse=.0
var bursts=0
var bounces=0
var flood:ShaderMaterial # the streams of a shared map

func _init(parent):
	g=parent.g
	w=g.world
	place=Transform3D(w.frame(w.VENT),w.up(w.VENT)*(w.R+HEIGHT+w.match_map.get("lift",.0)))
	events.resize(4)
	var bed=PlaneMesh.new()
	bed.size=Vector2(5.36,5.36)
	bed.subdivide_width=71
	bed.subdivide_depth=71
	skin=ShaderMaterial.new()
	skin.shader=Lake
	if Air.currents:skin.set_shader_parameter("currents",Air.currents)
	pool=MeshInstance3D.new()
	pool.name="MoltenLake"
	pool.mesh=bed
	pool.material_override=skin
	pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.extra_cull_margin=1.3
	pool.transform=place
	parent.add_child(pool)
	var bead=SphereMesh.new()
	bead.radius=1.
	bead.height=2.
	bead.radial_segments=8
	bead.rings=5
	fragments=ShaderMaterial.new()
	fragments.shader=Spray
	drops=MultiMesh.new()
	drops.transform_format=MultiMesh.TRANSFORM_3D
	drops.use_custom_data=true
	drops.mesh=bead
	drops.instance_count=DROPS+4
	for j in DROPS:drops.set_instance_transform(j,Transform3D.IDENTITY)
	for j in 4:hide_rock(j)
	spray=MultiMeshInstance3D.new()
	spray.name="Spatter"
	spray.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.multimesh=drops
	spray.material_override=fragments
	spray.custom_aabb=AABB(Vector3(-5.,-1.,-5.),Vector3(10.,6.,10.))
	pool.add_child(spray)
	_streams(parent)

# Molten rock between banks, on the maps that have it (net/shared_maps.gd). The strip
# follows the round of the planet; where the ground is higher it hides the rim.
const LEVEL=.21
func _streams(parent):
	for s in w.SharedMaps.streams(w.match_map):
		if flood==null:
			flood=skin.duplicate()
			flood.set_shader_parameter("stream",1.)
		var axis:Vector2=s[0].direction_to(s[1])
		var length:float=s[0].distance_to(s[1])
		var middle:Vector2=s[0].lerp(s[1],.5)+axis.orthogonal()*s[3]
		var seat=Transform3D(w.frame(middle),w.up(middle)*(w.R+LEVEL))
		var into=seat.affine_inverse()
		var half:float=s[2]+1.7
		var rows=ceili((length+2.*half)/.24)
		var cols=ceili(2.*half/.24)
		var at=PackedVector3Array()
		var index=PackedInt32Array()
		for i in rows+1:
			var along=lerpf(-half,length+half,float(i)/rows)
			var bend=s[3]*sin(PI*clampf(along/length,.0,1.))
			for j in cols+1:
				var p:Vector2=s[0]+axis*along+axis.orthogonal()*(bend+lerpf(-half,half,float(j)/cols))
				at.append(into*(w.up(p)*(w.R+LEVEL)))
				if i<rows and j<cols:
					var k=i*(cols+1)+j
					index.append_array([k,k+1,k+cols+1,k+1,k+cols+2,k+cols+1])
		# Seen from above, whichever way the stream runs.
		if (at[index[1]]-at[index[0]]).cross(at[index[2]]-at[index[0]]).y>.0:index.reverse()
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=at
		arrays[Mesh.ARRAY_INDEX]=index
		var mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var node=MeshInstance3D.new()
		node.name="MoltenStream"
		node.mesh=mesh
		node.material_override=flood
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.transform=seat
		parent.add_child(node)
		for k in [.2,.8]:
			var lamp=OmniLight3D.new()
			lamp.light_color=Color("#ff6322")
			lamp.light_energy=1.1
			lamp.omni_range=6.5
			lamp.position=into*(w.up(s[0].lerp(s[1],k)+axis.orthogonal()*s[3]*sin(PI*k))*(w.R+LEVEL+1.3))
			node.add_child(lamp)

# Jitter the pop times within disjoint intervals. No stochastic state,
# no duplicate sound when seeking, loading, or revisiting the volcano.
static func cycle(i,t):
	return floori((t-OFFSET[i]+1.)/PERIOD[i])

static func pop_time(i,k):
	return OFFSET[i]+k*PERIOD[i]+.19*sin(k*7.371+i*1.73+.82)

static func event(i,k,t,erupt):
	var key=3.625*k+1.764*i+.58
	var bearing=1.571*i+.69*sin(1.63*key)
	var center=Vector2.from_angle(bearing)*(.74+.40*cos(key*.94))
	var size=clampf(.61+.23*cos(key*2.39)+(.18 if i==0 else .0)+.19*erupt,.32,1.)
	if i==2:size*=.78+.22*erupt
	if i==3:size*=erupt
	return Vector4(center.x,center.y,t-pop_time(i,k),size)

# The tangent frame sits at the liquid level. Sample the live spherical
# terrain, including the raised rim, only when planning a new rock.
func ground(q:Vector2):
	var p=w.coords(place*Vector3(q.x,0.,q.y))
	return maxf(.0,place.basis.y.dot(w.spot(p)-place.origin))

func arc(point:Vector3,v:Vector3,t:float):
	return point+v*t-Vector3.UP*(HALF_G*t*t)

func clearance(point:Vector3,v:Vector3,t:float,r:float):
	var q=arc(point,v,t)
	return q.y-r-ground(Vector2(q.x,q.z))

func land(point:Vector3,v:Vector3,r:float,until:float):
	# A rising lip may intercept the rock short of its intended destination.
	var a=.0
	var b=.0
	for j in 12:
		b=until*(j+1)/12.
		if clearance(point,v,b,r)<=.0:break
		a=b
	for _j in 7:
		var mid=(a+b)*.5
		if clearance(point,v,mid,r)>.0:a=mid
		else:b=mid
	return b

func trajectory(i,k,e):
	var q=Vector2(e.x,e.y)
	var phi=2.464*k+1.73*i
	var size=.084+.029*cos(phi)
	var origin=Vector3(q.x,.18,q.y)
	var dest=q.normalized().rotated(.35*sin(phi))*(2.48+.29*sin(phi*1.147))
	var aim=Vector3(dest.x,ground(dest)+size,dest.y)
	var travel=.822+.087*cos(phi*.94)
	var v=(aim-origin)/travel+Vector3.UP*(HALF_G*travel)
	var hit=land(origin,v,size,travel+.075)
	var at=arc(origin,v,hit)
	var a=Vector2(at.x,at.z)
	var across=Vector2(.095,0.)
	var along=Vector2(0.,.095)
	var n=Vector3(ground(a-across)-ground(a+across),.19,ground(a-along)-ground(a+along)).normalized()
	var approach=v-Vector3.UP*(2.*HALF_G*hit)
	var normal=n*minf(-.1,approach.dot(n))
	var bounce=(approach-normal)*.48-normal*.31
	bounce.y=maxf(1.25,bounce.y)
	var rest=land(at,bounce,size,.59)
	return {"k":k,"a":origin,"v":v,"impact":at,"hit":hit,"rebound":bounce,"rest":rest,"radius":size,"axis":Vector3(cos(phi),.56,sin(phi)).normalized()}

func hide_rock(i):
	drops.set_instance_transform(DROPS+i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.001),Vector3.DOWN*1.25))

func slab(i,k,e,level):
	var age:float=e.z
	var index=DROPS+i
	if age<=.0 or age>=1.76 or level<.003:
		if rocks[i]!=null:
			hide_rock(i)
			rocks[i]=null
		return
	var z=rocks[i]
	if z==null or z.k!=k:
		z=trajectory(i,k,e)
		rocks[i]=z
	var second=age-z.hit
	var pos:Vector3
	if second<.0:pos=arc(z.a,z.v,age)
	else:
		pos=arc(z.impact,z.rebound,minf(z.rest,second))
		if !z.has("reached"):
			z.reached=true
			bounces+=1
	var settle=smoothstep(.0,.28,second-z.rest)
	var radius=z.radius*level*smoothstep(.0,.072,age)*(1.-settle)
	pos.y-=settle*.155
	var spin=Basis(z.axis,age*(8.+i*.93)+maxf(.0,second)*4.)
	drops.set_instance_transform(index,Transform3D(spin.scaled_local(Vector3(1.,.79,1.29)*maxf(.0001,radius)),pos))
	drops.set_instance_custom_data(index,Color(1.-smoothstep(.13,1.21,age),1.-smoothstep(.0,.11,absf(second)),level,1.))

func update(t,erupt,state,instant=false):
	var cam=g.cam
	var to_eye=cam.global_position-place.origin
	var dist=to_eye.length()
	var visible_side=to_eye.dot(place.basis.y)>-3.8
	var close=visible_side and dist<49. and !cam.is_position_behind(place.origin)
	var active=close and dist<34.
	if flood:flood.set_shader_parameter("motion",Vector4(t,erupt,state.x,.0))
	var continuous=seen and active and t>prior and t-prior<.19 and !instant
	pool.visible=visible_side
	spray.visible=active
	if !close:
		if was_close or prior<.0:
			skin.set_shader_parameter("pops",PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO]))
		if was_close or prior<.0 or (visible_side and absf(t-distant)>.061):
			distant=t
			skin.set_shader_parameter("motion",Vector4(t,erupt,state.x,state.z))
		was_close=false
		seen=false
		prior=t
		return .0
	was_close=true
	var intensity=1.-smoothstep(25.,34.,dist)
	var cold=clampf(state.z*.77+state.w*.52,.0,1.)
	var motion=Vector4(t,erupt,state.x,cold)
	pulse=.0
	for i in 4:
		var k=cycle(i,t)
		var e=event(i,k,t,erupt)
		e.w*=1.-smoothstep(27.,48.,dist)
		events[i]=e
		if !active:continue
		pulse=maxf(pulse,e.w*smoothstep(-.24,.0,e.z)*(1.-smoothstep(.0,.26,e.z)))
		var power=smoothstep(.47,.79,e.w)*intensity
		slab(i,k,e,power)
		if continuous and e.z>=.0 and prior<pop_time(i,k) and e.w>.24 and g.state=="play" and !g.front:
			bursts+=1
			if g.mixbus and g.mixbus.has_method("lava_burst"):
				var p=w.coords(place*Vector3(e.x,0.,e.y))
				g.mixbus.lava_burst(p,64+4*k+i,e.w*intensity)
	skin.set_shader_parameter("motion",motion)
	skin.set_shader_parameter("pops",events)
	if active:
		fragments.set_shader_parameter("motion",motion)
		fragments.set_shader_parameter("pops",events)
		fragments.set_shader_parameter("near_strength",intensity)
	prior=t
	seen=active
	return pulse
