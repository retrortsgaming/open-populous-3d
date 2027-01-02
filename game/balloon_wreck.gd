extends RefCounted

# A rupture keeps all of the imported surface. Split the triangle index at
# the rim, crown and eight gores, duplicating only the vertices on a cut.
# The resulting mesh is shared across matches and drawn in one batch.
# Part 0 is wicker, 1..4 the four stays, 5 the burner, 6..13 the envelope.
const WRECK=preload("res://balloon_wreck.gdshader")
const PIECES=14
const LIFE=4.12
const RIP=.13
const GRAVITY=9.81
const META=&"torn_balloon_v1"
var views={}
var created=0
var wet=0
var cleared=0

static func _part(v:Vector3)->int:
	if v.y<-.61:return 0
	if v.y<-.32:return 1+int(v.x>.0)+2*int(v.z>.0)
	if v.y<-.224:return 5
	# Split octants against the axes and their diagonals. Classifying
	# complete faces prevents a vertex stretching between two strips.
	var i=int(absf(v.x)>absf(v.z))
	if v.z<.0:i=3-i
	if v.x<.0:i=7-i
	return 6+i

func _pattern(sheet:MeshInstance3D,scale0:Vector3):
	var source=sheet.mesh
	if source.has_meta(META):return source.get_meta(META)
	if source.get_surface_count()!=1:return null
	var data=source.surface_get_arrays(0)
	if data.size()!=Mesh.ARRAY_MAX:return null
	for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:
		if data[channel]==null:return null
	var pos:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var norm:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
	var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
	var idx:PackedInt32Array=data[Mesh.ARRAY_INDEX]
	if idx.is_empty() or pos.size()!=norm.size() or pos.size()!=uv.size():return null
	var bottom=-source.get_aabb().position.y
	var seen=PackedInt32Array()
	seen.resize(PIECES*pos.size())
	seen.fill(-1)
	var coords=PackedVector3Array()
	var axes=PackedVector3Array()
	var dyes=PackedVector2Array()
	var labels=PackedVector2Array()
	var faces=PackedInt32Array()
	var low=PackedVector3Array()
	var high=PackedVector3Array()
	var counts=PackedInt32Array()
	for i in PIECES:
		low.append(Vector3.ONE*INF)
		high.append(-Vector3.ONE*INF)
		counts.append(0)
	for k in range(0,idx.size(),3):
		var id=_part((pos[idx[k]]+pos[idx[k+1]]+pos[idx[k+2]])/3.)
		counts[id]+=1
		for j in 3:
			var a=idx[k+j]
			var key=id*pos.size()+a
			var target=seen[key]
			if target<0:
				target=coords.size()
				seen[key]=target
				var v=pos[a]
				v.y+=.21*smoothstep(-.65,-.34,v.y)
				coords.append(v)
				axes.append(norm[a])
				dyes.append(uv[a])
				labels.append(Vector2(id,.0))
				var point=(v+Vector3.UP*bottom)*scale0
				low[id]=low[id].min(point)
				high[id]=high[id].max(point)
			faces.append(target)
	if counts.has(0):return null
	var pivots=PackedVector4Array()
	for i in PIECES:
		var mid=(low[i]+high[i])*.5
		pivots.append(Vector4(mid.x,mid.y,mid.z,(i-5.5)*PI*.25))
	var shape=ArrayMesh.new()
	var surf=[]
	surf.resize(Mesh.ARRAY_MAX)
	surf[Mesh.ARRAY_VERTEX]=coords
	surf[Mesh.ARRAY_NORMAL]=axes
	surf[Mesh.ARRAY_TEX_UV]=dyes
	surf[Mesh.ARRAY_TEX_UV2]=labels
	surf[Mesh.ARRAY_INDEX]=faces
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surf)
	var pattern={"mesh":shape,"pivots":pivots,"counts":counts,"shape":Vector4(scale0.x,scale0.y,scale0.z,bottom)}
	source.set_meta(META,pattern)
	return pattern

func _fabric(g,pattern,texture,side=0):
	var mat=ShaderMaterial.new()
	mat.shader=WRECK
	mat.set_shader_parameter("map",texture)
	mat.set_shader_parameter("field",g.world.tex)
	mat.set_shader_parameter("cuts",pattern.pivots)
	mat.set_shader_parameter("fit",pattern.shape)
	mat.set_shader_parameter("red",side==1)
	if side>1:mat.set_shader_parameter("banner",g.tribes.BANNER[side])
	return mat

# The title may be a short game, with no Fleet yet. Its climate balloon
# and a player's ferry still share the same source Mesh resource.
func prime(g,stack):
	var air=g.asset("air")
	var sheet=air.get_child(0)
	var pattern=_pattern(sheet,preload("res://sail.gd").AIR_SCALE)
	if pattern:
		var m=MeshInstance3D.new()
		m.mesh=pattern.mesh
		var shader=_fabric(g,pattern,sheet.get_active_material(0).albedo_texture)
		var frames=PackedVector4Array()
		for i in PIECES:
			var c=pattern.pivots[i]
			frames.append(Vector4(1.,.0,.0,c.x))
			frames.append(Vector4(.0,1.,.0,c.y))
			frames.append(Vector4(.0,.0,1.,c.z))
			frames.append(Vector4.ZERO)
		shader.set_shader_parameter("motion",frames)
		m.material_override=shader
		m.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.031),Vector3(-.2,-.12,-1.27))
		stack.add_child(m)
	air.free()

# Each released centre follows dv/dt = g + drag * (wind - v). Smaller
# scraps stall in the air as the basket accelerates out of the shrouds.
# Solve against the globe under the projected touchdown, then dissipate
# the normal impulse in one short bounce and the slide in a damped skid.
static func _tau(t:float,k:float)->float:
	return (1.-exp(-k*t))/k

static func _fall(t:float,k:float,vy:float)->float:
	return vy*_tau(t,k)-GRAVITY*(t-_tau(t,k))/k

static func _offset(a,t:float)->Vector3:
	return a.wind*t+(a.vel-a.wind)*_tau(t,a.k)

func contact(g,b)->float:
	var height=b.pose.origin.length()-g.world.R-maxf(.0,g.world.altitude(b.p))
	# .054 is the increase in radial support as the basket rolls over.
	return .042+(.58+sqrt(.58*.58+2.*GRAVITY*maxf(.0,height-.054)))/GRAVITY

func _solve(g,b,a):
	if a.id==0:
		a.touch=contact(g,b)-a.delay
		return
	var w=g.world
	var t=.9
	var ground=0.
	for attempt in 4:
		var p:Vector3=b.pose*(a.origin+_offset(a,t))
		var level=maxf(.0,w.altitude(w.coords(p)))
		ground=w.R+level+a.support-p.length()
		var speed=minf(-.48,(a.vy+GRAVITY/a.k)*exp(-a.k*t)-GRAVITY/a.k)
		var diff=_fall(t,a.k,a.vy)-ground
		t=clampf(t-diff/speed,.03,3.54)
		if absf(diff)<.004:break
	a.touch=t

func _piece(g,b,pivot:Vector4,i:int):
	var seed=sin(float(173*b.id+i*63+17*b.team)*1.23)
	var phase=cos(float(317*b.id+i*137)*.79)
	var mid=Vector3(pivot.x,pivot.y,pivot.z)
	var radial=Vector3(sin(pivot.w),.0,cos(pivot.w))
	var vel:Vector3
	var delay:float
	var vy:float
	var damp:float
	var support:float
	var spin:Vector3
	var angle:float
	var side=1. if seed>.0 else -1.
	if i==0:
		delay=.042
		vy=.58
		damp=.024
		vel=Vector3(.126,.0,phase*.104)
		support=.429
		spin=Vector3(.37*phase,.0,side).normalized()
		angle=1.51
	elif i<5:
		delay=.082+.033*phase
		vy=.28+.38*seed
		damp=.86
		vel=Vector3(mid.x,.0,mid.z).normalized()*(1.56+.51*phase)
		support=.023
		spin=Vector3(-vel.z,.0,vel.x).normalized()*side
		angle=1.57+(PI if seed>.25 else .0)
	elif i==5:
		delay=.067
		vy=-.26
		damp=.24
		vel=Vector3(-.56,.0,.76*side)
		support=.281
		spin=Vector3(.53,.0,.83).normalized()*side
		angle=4.71
	else:
		delay=.074+.056*phase
		vy=1.34+.87*seed
		damp=1.65+.54*phase
		vel=radial*(2.48+.92*seed)+Vector3(radial.z,.0,-radial.x)*(.37*phase)
		support=.031
		spin=Vector3(radial.z,.0,-radial.x)
		angle=1.57+(PI if phase>.53 else .0)
	var local:Basis=b.pose.basis.transposed()*g.world.frame(b.p)
	# Geographic wind, so neighbouring gores drift downwind together
	# even as the pilot banks or the camera crosses a meridian.
	var wind:Vector3=local*Vector3(.83+.19*sin(b.p.y),.0,.29+.21*cos(b.p.x))
	var axis=local.y
	var a={"id":i,"origin":mid,"delay":delay,"vy":vy,"k":damp,"support":support,
		"vel":vel.slide(axis),"spin":spin,"wind":wind,"axis":axis,
		"angle":angle,"phase":phase,"twist":seed*.63,"touch":.0}
	a.age=.0
	a.waterlogged=false
	a.span=.463 if i==0 else .30 if i==5 else .241 if i<5 else .825
	a.conceal=b.get("fade",.0)
	a.centre=b.pose*mid
	a.cutaway={"cover":a.conceal}
	a.last_view=-1.
	_solve(g,b,a)
	return a

func _build(g,b,node):
	if node.get_child_count()<2:return null
	var shell=node.get_child(0)
	var sheet=shell.get_child(0)
	var pattern=_pattern(sheet,shell.scale)
	if !pattern:return null
	var mat=_fabric(g,pattern,sheet.material_override.get_shader_parameter("map"),b.team)
	var torn=MeshInstance3D.new()
	torn.mesh=pattern.mesh
	torn.material_override=mat
	torn.extra_cull_margin=14.
	var flag=node.get_child(1)
	var pennant=MeshInstance3D.new()
	pennant.mesh=flag.mesh
	pennant.material_override=flag.material_override
	pennant.transform=flag.transform
	node.add_child(pennant)
	var states=[]
	for i in PIECES:states.append(_piece(g,b,pattern.pivots[i],i))
	var a={"mesh":torn,"original":shell,"flag":flag,"pennant":pennant,"pole":pennant.transform,
		"pattern":pattern,"states":states,"motion":PackedVector4Array(),"paint":mat,
		"revision":g.world.revision,"fade":.0,"impact_age":.0}
	a.motion.resize(4*PIECES)
	node.add_child(torn)
	views[b.id]=a
	created+=PIECES
	return a

func _progress(g,b,v,a,bank:PackedVector4Array):
	var age=maxf(.0,b.age-a.delay)
	var free_t=minf(age,a.touch)
	var after=maxf(.0,age-a.touch)
	var phase=clampf(free_t/a.touch,.0,1.)
	var glide=free_t+.141*(1.-exp(-after*7.1))
	var centre:Vector3=a.origin+_offset(a,glide)
	var where:Vector3=b.pose*centre
	var w=g.world
	var chart=w.coords(where)
	var bed:float=w.altitude(chart)
	var sea=bed<.0
	var level=bed if !sea else g.water.surface(w.up(chart)*w.R,bed,g.elapsed)
	var sink=.0
	var spring=.0
	var bounce=.0
	var heavy=a.id==0 or a.id==5
	if after>.0:
		if sea:
			if !a.waterlogged:
				a.waterlogged=true
				wet+=1
			# The basket takes on water, while fabric spreads across it.
			sink=(1.34 if heavy else .21)*smoothstep(.0,1.35 if heavy else 2.45,after)
			spring=.061*exp(-2.01*after)*sin(after*13.)
		else:
			var flight=.316 if heavy else .226
			var u=clampf(after/flight,.0,1.)
			bounce=4.*u*(1.-u)*smoothstep(.13,.74,a.touch)
			spring=bounce*(.115 if heavy else .047)
	# Use elapsed time rather than frame history, including after reload.
	# Softer panels first bend away from the escaping air, then flatten.
	var roll=a.angle*phase
	if a.id==0:
		roll=a.angle*phase*phase-.2*bounce+.065*sin(after*13.)*exp(-6.*after)
	elif a.id>=6:
		roll+=sin(phase*PI)*(.4+.56*a.phase)+.114*sin(age*12.+a.phase)*sin(phase*PI)
	var turn=Basis(Vector3.UP,a.twist*phase)*Basis(a.spin,roll)
	var radial:Vector3=b.pose.basis.transposed()*where.normalized()
	if phase>.59:
		# End on the local tangent. The rigid base and burner use the
		# slope across their rims. Soft pieces drape in the vertex shader.
		var up=radial
		if heavy and !sea:
			var frame:Basis=w.frame(chart)
			var dx=Vector2(.31/maxf(.37,cos(chart.y/w.R)),.0)
			var dz=Vector2(.0,.31)
			var along=maxf(.0,w.altitude(chart+dx))-maxf(.0,w.altitude(chart-dx))
			var over=maxf(.0,w.altitude(chart+dz))-maxf(.0,w.altitude(chart-dz))
			up=b.pose.basis.transposed()*(frame.y*.62-frame.x*along-frame.z*over).normalized()
		var rest=Quaternion(Vector3.UP,up.normalized())
		turn=Basis(Quaternion.IDENTITY.slerp(rest,smoothstep(.59,1.,phase)))*turn
	var drop=_fall(free_t,a.k,a.vy) if a.id!=0 else a.vy*free_t-.5*GRAVITY*free_t*free_t
	var floor_y=w.R+level+a.support+spring-sink-where.length()
	# Correct only the residual floor error. Blending the whole drop
	# toward the floor would decelerate a heavy basket before it hits.
	var y=maxf(drop,floor_y)
	if phase>.82:
		var expected=_fall(a.touch,a.k,a.vy) if a.id!=0 else a.vy*a.touch-.5*GRAVITY*a.touch*a.touch
		y=maxf(floor_y,drop+(floor_y-expected)*smoothstep(.82,1.,phase))
	if a.id==0:
		# Preserve the exact live offset, even when a moored basket
		# is sitting only a few centimetres above the ground.
		y=lerpf(drop,y,smoothstep(.0,.38,phase))
	centre+=a.axis*y
	# Perspective on a small planet puts the contact normal several
	# degrees off launch up after a long gust. Remove the residual gap.
	if phase>.82:
		var rest_height=w.R+level+a.support+spring-sink
		centre+=radial*(rest_height-(b.pose*centre).length())*smoothstep(.82,1.,phase)
	var index=a.id*4
	bank[index]=Vector4(turn.x.x,turn.x.y,turn.x.z,centre.x)
	bank[index+1]=Vector4(turn.y.x,turn.y.y,turn.y.z,centre.y)
	bank[index+2]=Vector4(turn.z.x,turn.z.y,turn.z.z,centre.z)
	a.age=b.age
	a.centre=b.pose*centre
	var sight=g.sight if g.sight and g.sight.enabled and g.distance<23.28 else null
	var veil=g.bodies.fragments.coverage(a,Transform3D(turn,a.centre),1.,sight)
	bank[index+3]=Vector4(age,phase,a.phase,veil)
	if a.id==0:
		v.pennant.transform=Transform3D(turn,centre-turn*a.origin)*v.pole
		v.impact_age=a.delay+a.touch

func pose(g,b,node)->bool:
	var v=views.get(b.id)
	if !v or !is_instance_valid(v.mesh) or v.mesh.get_parent()!=node:v=_build(g,b,node)
	if !v:
		if !node.has_meta(META):
			node.set_meta(META,true)
			push_warning("Missing balloon seam data in imported air mesh")
		return false
	node.transform=b.pose
	var update=v.revision!=g.world.revision
	for a in v.states:
		if update:_solve(g,b,a)
		_progress(g,b,v,a,v.motion)
	v.revision=g.world.revision
	v.fade=smoothstep(LIFE-1.08,LIFE-.045,b.age)
	v.paint.set_shader_parameter("motion",v.motion)
	v.paint.set_shader_parameter("veil",v.fade)
	v.paint.set_shader_parameter("age",b.age)
	v.paint.set_shader_parameter("climate",g.climate.state)
	var flag_fade=lerpf(v.states[0].conceal,1.,v.fade)
	if b.get("depth",false) and g.sight:g.sight.cut(v.pennant,flag_fade)
	elif g.sight:g.sight.shade_only(v.pennant,flag_fade)
	else:v.pennant.transparency=flag_fade
	# All parts now have the live transform, material and occlusion.
	v.original.hide()
	v.flag.hide()
	node.visible=v.fade<.99999
	return true

func release(id):
	var v=views.get(id)
	if v:
		cleared+=v.states.size()
		views.erase(id)
