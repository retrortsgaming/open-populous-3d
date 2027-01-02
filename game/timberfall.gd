extends Node3D
# A tree's harvest and walkability state change immediately in bodies.gd.
# These joints and the splinters they shed are entirely visual. No rigid
# bodies, contact readbacks or view-dependent RNG enter the simulation.
const LIMIT=52
const MASKS=8
const LEAN=0
const SPLIT=1
const BURST=2
# Heights and offsets follow the two source meshes, in stem-local units.
# The lateral arms sit inside the flexible canopy edge. Negative radii
# scale with the individual crown's clearance.
const PALM_PROFILE=[
	Vector4(-.116,.245,.031,.067),Vector4(-.137,.343,.041,.067),
	Vector4(-.352,.602,.015,.13),Vector4(.313,.613,.013,.124),
	Vector4(-.073,.724,.26,.159),Vector4(.017,.755,-.224,.152),
	Vector4(.0,.84,.022,-1.)]
const OAK_PROFILE=[
	Vector4(.043,.229,.006,.071),Vector4(-.091,.318,.003,.064),
	Vector4(-.437,.42,.012,.09),Vector4(-.723,.511,.034,.119),
	Vector4(.701,.523,.031,.131),Vector4(-.532,.707,-.019,.166),
	Vector4(.457,.721,.006,.191),Vector4(.0,.865,-.03,-1.)]
var g
var w
var bits
var batches={}
var trunks=[]
var seats={} # material -> [where each of its trees stood, to be told]
var stats={"moved":0,"lean":0,"split":0,"burst":0,"land":0,"wet":0,"rerouted":0,"full":0,"max":0}
var changed=false
var creak=.0
var thud=.0

func _init(game,frags):
	g=game
	w=g.world
	bits=frags
func batch(mesh,mat,slot=0):
	var key=Vector2i(mat.get_instance_id() & 0x7fffffff,slot)
	if batches.has(key):return batches[key]
	if !slot:mat.set_shader_parameter("fallen_surface",w.tex)
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=true
	mm.mesh=mesh
	mm.instance_count=LIMIT if !slot else 1
	mm.visible_instance_count=0
	var obj=MultiMeshInstance3D.new()
	obj.custom_aabb=AABB(Vector3(-52.,-52.,-52.),Vector3.ONE*104.)
	obj.multimesh=mm
	obj.material_override=mat
	obj.set_instance_shader_parameter("fallen_tree",true)
	obj.set_instance_shader_parameter("fallen_base",LIMIT+slot-1 if slot else 0)
	add_child(obj)
	if !seats.has(mat):
		var none=PackedVector3Array()
		none.resize(LIMIT+MASKS)
		seats[mat]=[none,true]
	var b={"mat":mat,"mm":mm,"used":0,"node":obj,"slot":slot,"owner":0}
	batches[key]=b
	return b

func from_prop(o,i):
	var mat=w.plant_mats.get(o.get("skin",o.kind.resource_path))
	if !mat or !o.has("view_pose"):return null
	var proxy=g.sight.masks.get(i) if g.sight else null
	var fade=proxy.alpha if proxy else .0
	if g.sight and g.sight.has_method("release_prop"):fade=g.sight.release_prop(o,i)
	var tint=o.tint if o.has("tint") else proxy.tint if proxy else o.mm.get_instance_color(o.id)
	if tint.r+tint.g+tint.b<.001:tint=Color(.51,.48,.41)
	tint.a=1.
	return {"pose":o.view_pose,"mesh":o.mm.mesh,"mat":mat,"tint":tint,"opacity":fade}
func from_garden(t):
	if !is_instance_valid(t.node) or !t.node.get_child_count():return null
	var m=t.node.get_child(0)
	if !m.material_override:return null
	var fade=m.transparency
	if g.sight and g.sight.has_method("release_structure"):fade=maxf(fade,g.sight.release_structure(t.node))
	return {"pose":t.node.transform*m.transform,"mesh":m.mesh,"mat":m.material_override,"tint":Color.WHITE,"opacity":fade}

func _cost(p:Vector2,dir:Vector2,reach:float):
	# Swing clear of the hard footprint of nearby buildings, particularly
	# beside lookouts. A wall directly behind the trunk needn't stop a fall.
	var worst=.0
	for pair in w.occupied:
		var offset=pair[0]-p
		var distance=clampf(offset.dot(dir),.14,reach)
		if distance<.15:continue
		var into=pair[1]+.22-(offset-dir*distance).length()
		if into>worst:worst=into
	var slope=w.altitude(p+dir*reach)-w.altitude(p)
	return worst*4.7+maxf(.0,slope-.39)
func choose(p:Vector2,dir:Vector2,reach:float,sign0:float):
	var best=dir
	var cost=_cost(p,dir,reach)
	if cost<.18:return dir
	for turn in [.44,-.51,.91,-.97,1.42,-1.47,2.2,-2.36,3.01]:
		var aim=dir.rotated(turn*sign0)
		var loss=_cost(p,aim,reach)+absf(turn)*.12
		if loss<cost:
			cost=loss
			best=aim
			if cost<.23:break
	if best!=dir:stats.rerouted+=1
	return best

func _mask(mesh,mat,id):
	for slot in range(1,MASKS+1):
		var pending=batch(mesh,mat,slot)
		if pending.owner==0:
			pending.owner=id+1
			return pending
	return null
func _release(t):
	if t.faded:
		t.faded.owner=0
		t.faded=null
func _visibility(t,pose:Transform3D,dt:float):
	# A foreground trunk inherits the exact cutaway from the standing tree.
	# Its own new occlusion uses the same real-time fade as nearby buildings.
	t.review-=dt
	if t.review<=.0:
		t.review=.087
		var amount=.0
		var distance2=t.p.distance_squared_to(g.focus)
		var subject=distance2<.15 and g.chosen.is_empty() and g.armed.is_empty()
		if !subject and g.sight and g.sight.enabled and g.distance<22. and distance2<g.distance*g.distance+18.:
			amount=g.sight.block_level(pose,t.box,true)
		if !t.faded and (amount>.20 or t.mask>.005):
			t.faded=_mask(t.group.mm.mesh,t.group.node.material_override,t.id)
		if t.faded and !t.cut and amount>.20 and t.mask<.92:
			t.cut={"flow":.0,"hold":.0,"goal":amount,"alpha":.0}
		if t.cut:t.cut.goal=amount
	if !t.faded:return
	t.fade=t.mask
	if t.cut and g.sight:
		g.sight.level(t.cut,dt,false)
		t.fade=lerpf(t.mask,.92,t.cut.alpha)
		if t.cut.flow<=.0 and t.cut.goal<=.20:t.cut=null
	if !t.cut and t.mask<=.005:_release(t)
	else:t.faded.node.transparency=t.fade

func begin(p:Vector2,kind:String,scale0:float,yaw:float,v:Vector2,cause:String,src)->bool:
	if src==null:return false
	if trunks.size()>=LIMIT:
		stats.full+=1
		return false
	var rr=RandomNumberGenerator.new()
	var id=hash([g.map_seed,Vector2i((p*100.).round()),kind,Vector2i((v*10.).round()),cause])
	rr.seed=id
	var oak=kind=="oak"
	var push=clampf(v.length()*.184,.0,1.)
	var wash=cause in ["wave","surf","tsunami","undertow"]
	var burn=cause in ["fire","meteor","skyfire","lava","fireball","volcano"]
	var shock=cause in ["meteor","skyfire","quake","volcano","blast"]
	var wind=cause in ["gale","tempest","tornado"]
	var burst=.37 if shock else .213 if burn else .096 if wash else .165 if wind else .13
	if cause=="harvest":burst=.036
	elif cause in ["undertow","flatten"]:burst=.0
	var roll=rr.randf()
	var style=BURST if burst>.0 and roll<burst+.048*push else SPLIT if roll<burst+.35 else LEAN
	var bounds=src.mesh.get_aabb()
	var base:Transform3D=src.pose
	var up=base.basis.y.normalized()
	var ground=w.altitude(p)
	var origin=up*(w.R+ground)
	var length=clampf((base.origin-origin).dot(up)+scale0*bounds.end.y,.168,3.13)
	var reach=length*(.815 if oak else .886)
	var aim=v.normalized() if v.length_squared()>.04 else Vector2.RIGHT.rotated(rr.randf_range(.0,TAU))
	var variance=.233 if cause=="undertow" else .47 if wash else .65 if wind else .93 if burn else .78
	aim=aim.rotated(rr.randf_range(-variance,variance))
	var dx=Vector2(.47,.0)
	var dz=Vector2(.0,.47)
	var downhill=Vector2(w.altitude(p-dx)-w.altitude(p+dx),w.altitude(p-dz)-w.altitude(p+dz))
	var pull=smoothstep(.193,.83,downhill.length())*(.715-.357*push)
	if pull>.0:aim=aim.rotated(aim.angle_to(downhill)*pull)
	aim=choose(p,aim,reach,1. if id%2 else -1.)
	var frame=w.frame(p)
	var travel=(frame.x*aim.x+frame.z*aim.y).normalized()
	var axis=up.cross(travel).normalized()
	var local_axis=base.basis.orthonormalized().transposed()*axis
	var delay=rr.randf_range(.007,.31 if burn else .197 if wash else .244)
	if style==BURST:delay*=.26
	var momentum=rr.randf_range(.57,1.82)+push*.72
	if wash:momentum+=.36
	var hinge=rr.randf_range(.291,.537)
	var bend=rr.randf_range(.291,.499) if style==SPLIT else .0
	var faded=_mask(src.mesh,src.mat,id) if src.opacity>.005 else null
	var state={
		"p":p,"kind":kind,"yaw":yaw,"id":id,"size":scale0,"v":v,"fire":burn,"wash":wash,"undertow":cause=="undertow",
		"origin":origin,"up":up,"axis":axis,"travel":travel,"local":local_axis,"facing":atan2(local_axis.z,local_axis.x),"pressure":.0,"last_pressure":.0,
		"reach":reach,"length":length,"clearance":scale0*rr.randf_range(.179,.291) if oak else scale0*rr.randf_range(.128,.233),
		"base":base,"tint":src.tint,"group":batch(src.mesh,src.mat),"faded":faded,"mask":src.opacity,
		"fade":src.opacity,"cut":null,"review":.013*posmod(id,6),"box":bounds,
		"style":style,"hinge":bounds.position.y+hinge*bounds.size.y,"hinge_frac":hinge,"snap":bend,
		"joint":.0,"old_joint":.0,"bend_v":.0,"stiff":rr.randf_range(19.,27.),
		"split_at":rr.randf_range(.39,.66),"snapped":false,
		"age":-delay,"delay":delay,"rate":momentum,"accel":clampf(11.9/length,5.7,17.1)*rr.randf_range(.82,1.29),
		"a":.0,"old":.0,"target":1.5,"rebound":rr.randf_range(.078,.223),"damp":rr.randf_range(2.33,4.14),
		"contacts":0,"sleep":false,"wet":false,"hit":false,"await_water":false,"break_at":rr.randf_range(.105,.251),
		"hold":rr.randf_range(2.95,4.65),"rest":.0,"age_at_land":.0,"dy":.0,"prev_y":.0,"lift":.0,"root_water":.0,
		"phase":rr.randf_range(.0,TAU),"rev":w.revision}
	# On ground that was flattened the trunks are soon out of the way.
	if cause=="flatten":state.hold*=.22
	state.stem=clampf((base*Vector3(0.,state.hinge,.0)-origin).dot(up),.053*reach,.944*reach)
	state.arms=support_arms(state) if style!=BURST else []
	find_support(state)
	trunks.append(state)
	stats.moved+=1
	stats[["lean","split","burst"][style]]+=1
	stats.max=maxi(stats.max,trunks.size())
	changed=true
	return true

# Resolve the local shaft centreline and canopy at the actual hinge, then
# store each arm as a circle around the root's horizontal axis. A palm's
# curved trunk can make ground contact well before its leaves do.
func support_arms(t):
	var points=OAK_PROFILE if t.kind=="oak" else PALM_PROFILE
	var hinge=Vector3.UP*t.hinge
	var arms=[]
	for point in points:
		var y=t.box.position.y+t.box.size.y*point.y
		var point0=Vector3(point.x,y,point.z)
		var radius=Vector2(point.x,point.z).length()*.794
		var arc=t.snap*smoothstep(-.11-radius,.16+radius,y-t.hinge)
		if arc>.0001:point0=hinge+(point0-hinge).rotated(t.local,arc)
		var local=t.base*point0-t.origin
		var up=local.dot(t.up)
		var forward=local.dot(t.travel)
		if up<.079:continue
		var length=Vector2(up,forward).length()
		var shell=t.size*point.w if point.w>.0 else t.clearance*(-point.w)
		arms.append(Vector4(length,atan2(forward,up),local.dot(t.axis),shell))
	return arms
func find_support(t):
	var current_ground=w.altitude(t.p)
	t.root_water=current_ground
	t.lift=w.R+maxf(-.03,current_ground)-t.origin.length()
	var root=t.origin+t.up*t.lift
	var radius=root.length()
	var lowest=2.392
	var contact=Vector4.ZERO
	for arm in t.arms:
		var anchor=root+t.axis*arm.z
		var square=radius*radius+arm.x*arm.x+arm.z*arm.z
		var inv=.5/(radius*arm.x)
		var h=w.altitude(w.coords(anchor+t.travel*arm.x))
		var boundary=w.R+maxf(-.064,h)+arm.w
		var phase=acos(clampf((boundary*boundary-square)*inv,-1.,1.))
		# Sloping ground changes the effective horizontal reach. Refine
		# only where that difference is appreciable. Bracket by residual
		# to avoid alternating across steep banks.
		if arm.x*(1.-sin(phase))>.019:
			var prior=PI*.5
			var prev=sqrt(square)-boundary
			for turn in 2:
				var tip=anchor+(t.travel*sin(phase)+t.up*cos(phase))*arm.x
				h=w.altitude(w.coords(tip))
				var error=tip.length()-w.R-maxf(-.064,h)-arm.w
				if absf(error)<.006 or absf(prev-error)<.0001:break
				var next=clampf(phase-error*(prior-phase)/(prev-error),.11,2.77)
				prior=phase
				prev=error
				phase=next
		if phase-arm.y<lowest:
			lowest=phase-arm.y
			contact=arm
	t.target=clampf(lowest,.49,2.271)
	t.contact=contact
	# An overhanging branch can be high above sea level when the stem
	# rests against the top of a cliff. Only a physical contact can splash.
	var tip=root+t.up.rotated(t.axis,t.target)*t.stem+t.up.rotated(t.axis,t.target+t.snap)*(t.reach-t.stem)
	var support=root+t.axis*contact.z+t.up.rotated(t.axis,t.target+contact.y)*contact.x
	t.tip_wet=tip.length()-w.R<t.clearance+.113 and w.altitude(w.coords(tip))<-.05
	t.base_wet=support.length()-w.R<contact.w+.099 and w.altitude(w.coords(support))<-.05
	t.wet=t.tip_wet or t.base_wet or current_ground<-.05
	t.rev=w.revision
func position_at(t,angle:float,y:float):
	var spin=Basis(t.axis,angle)
	return Transform3D(spin*t.base.basis,t.origin+t.up*y+spin*(t.base.origin-t.origin))
func crown(t):
	var stem=t.stem
	var end=t.reach-stem
	return t.origin+t.up*t.dy+t.up.rotated(t.axis,t.a)*stem+t.up.rotated(t.axis,t.a+t.joint)*end
func arm_at(t):
	var arm=t.contact
	return t.origin+t.up*t.dy+t.axis*arm.z+t.up.rotated(t.axis,t.a+arm.y)*arm.x
func wet_contact(t,p):
	stats.wet+=1
	bits.spray(p,clampf(t.size*.51,.32,.71))
	if thud<=.0:
		g.mixbus.spot("splash",p,.29,.45,t.id)
		thud=.26
func land(t):
	var spot=crown(t)
	var p=w.coords(arm_at(t))
	var chips=t.v*.19+Vector2(t.travel.dot(w.frame(p).x),t.travel.dot(w.frame(p).z))*.45
	if !t.snapped:bits.branches(w.coords(spot),spot,t.kind=="oak",chips,t.size,t.id)
	if t.base_wet:
		wet_contact(t,p)
	elif t.tip_wet:
		wet_contact(t,w.coords(spot))
	elif t.undertow:
		# The sloping rim can stop a crown before the trunk enters.
		# Hold spray until water has actually reached the torn roots.
		t.await_water=true
	else:
		bits.dust(p,clampf(t.size*.43,.21,.56),true,.0,maxi(1,trunks.size()/2))
		if thud<=.0:
			g.mixbus.spot("splinter",p,.21,.38,t.id)
			thud=.19
	stats.land+=1
	t.hit=true
	t.age_at_land=t.age
func _changing(t):
	for edit in w.edits:
		var center=Vector2(edit[2])*.5
		if center.distance_squared_to(t.p)<225.:return true
	return false
func step(dt,remaining=INF):
	if trunks.is_empty():return
	changed=true
	creak=maxf(.0,creak-dt)
	thud=maxf(.0,thud-dt)
	for i in range(trunks.size()-1,-1,-1):
		var t=trunks[i]
		t.old=t.a
		t.old_joint=t.joint
		t.prev_y=t.dy
		t.last_pressure=t.pressure
		t.age+=dt
		if t.age<.0:
			t.joint=-.011*sin(PI*(1.+t.age/t.delay))
			continue
		if t.age<dt and t.style!=BURST and creak<=.0:
			g.mixbus.spot("timber",t.p,.31,.52,t.id)
			creak=.184
		if t.rev!=w.revision or (!w.edits.is_empty() and _changing(t)):
			find_support(t)
			if absf(t.target-t.a)>.018:t.sleep=false
		if t.style==BURST and t.age>=t.break_at:
			# Short violent impacts crack the trunk where it actually stood.
			var pivot=position_at(t,t.a,t.dy).basis.orthonormalized()
			bits.fracture(t.p,t.kind,t.size,t.yaw,t.v,0,maxi(1,trunks.size()/2),pivot)
			_release(t)
			trunks.remove_at(i)
			continue
		if !t.sleep:
			t.rate+=dt*t.accel*sin(t.a+.153)
			var next=t.a+t.rate*dt
			if next>=t.target:
				var hit_speed=maxf(.0,t.rate)
				if t.a>t.target+.07:t.a-=.07
				else:
					t.a=t.target
					t.contacts+=1
					if !t.hit:land(t)
					t.bend_v+=clampf(hit_speed*1.25,.0,5.23)
					t.rate=-hit_speed*t.rebound
					if t.contacts>=2 or absf(t.rate)<.23:
						t.rate=.0
						t.sleep=true
			else:t.a=next
			if t.style==SPLIT and !t.snapped and t.a>=t.target*t.split_at:
				t.snapped=true
				t.bend_v+=3.14
				t.rate*=.81
				var origin=t.origin+t.up*t.dy+t.up.rotated(t.axis,t.a)*t.stem
				bits.branches(t.p,origin,t.kind=="oak",t.v*.26,t.size,t.id,true)
				if thud<=.0:
					g.mixbus.spot("splinter",t.p,.285,.37,t.id)
					thud=.177
		if t.await_water and t.root_water<-.011:
			t.await_water=false
			wet_contact(t,t.p)
		var goal=(t.snap if t.snapped else .0)-t.rate*.026
		var damping=t.damp*(2.1 if t.hit else 1.4)
		t.bend_v+=((goal-t.joint)*t.stiff*t.stiff-2.*damping*t.bend_v)*dt
		t.bend_v=clampf(t.bend_v,-6.7,6.7)
		t.joint=clampf(t.joint+dt*t.bend_v,-.215,.559)
		if t.sleep:t.rest+=dt
		var hold=t.hold*(.58 if t.undertow and t.wet else .73 if t.wet else 1.)
		if remaining<6.:hold=minf(hold,t.rest+remaining-1.42)
		var sink=smoothstep(hold,hold+1.23,t.rest)
		var weight=.0 if t.root_water<-.05 else smoothstep(.19,.89,t.a/t.target)*(1.-smoothstep(.0,.38,sink))
		t.pressure=move_toward(t.pressure,weight,dt*7.7)
		var drift=.0
		if t.wet and t.hit and t.root_water<-.05:
			var displacement=g.water.surface(t.up*w.R,t.root_water,g.elapsed)
			var draft=.124 if t.undertow else .042
			drift=(displacement+.022*sin(4.1*t.age+t.phase)-draft*t.size)*smoothstep(.0,.36,t.age-t.age_at_land)
		var depth=sink*maxf(1.11,t.length+1.51*t.size)+t.size*.048*smoothstep(.0,.25,t.rest)
		t.dy=move_toward(t.dy,t.lift+drift-depth,dt*maxf(2.84,4.1*t.size))
		if sink>=1. and t.dy<=t.lift-depth+.1:
			_release(t)
			trunks.remove_at(i)
func render(alpha:float):
	if !changed:return
	var seconds=clampf(g.get_process_delta_time(),.0,.075)
	for batch0 in batches.values():batch0.used=0
	for t in trunks:
		var a=lerpf(t.old,t.a,alpha)
		var y=lerpf(t.prev_y,t.dy,alpha)
		var bend=lerpf(t.old_joint,t.joint,alpha)
		var pose=position_at(t,a,y)
		_visibility(t,pose,seconds)
		var b=t.faded if t.faded else t.group
		var index=b.used
		b.used+=1
		var m=b.mm
		m.set_instance_transform(index,pose)
		var row=seats[b.mat]
		var place=LIMIT+b.slot-1 if b.slot else index
		if row[0][place]!=t.base.origin:
			row[0][place]=t.base.origin
			row[1]=true
		m.set_instance_custom_data(index,Color(t.facing,lerpf(t.last_pressure,t.pressure,alpha),bend,t.hinge))
		var tint=t.tint
		if t.kind=="tree":
			# The palm bark is painted red on the underside. Mute its
			# newly exposed roots as the trunk rolls out of the sun.
			var arc=smoothstep(.22,1.26,a)
			tint*=Color(1.-.56*arc,1.-.119*arc,1.-.157*arc)
		if t.hit:tint=tint.lerp(Color(.079,.067,.046),smoothstep(.0,.41,t.rest)*.16)
		if t.fire:tint=tint.lerp(Color(.063,.033,.021),smoothstep(.04,1.52,t.age)*.82)
		if t.wet:tint=tint.lerp(Color(.081,.091,.092),smoothstep(.0,1.3,t.rest)*.37)
		m.set_instance_color(index,tint)
	for b in batches.values():
		if b.mm.visible_instance_count!=b.used:b.mm.visible_instance_count=b.used
	for mat in seats:
		if seats[mat][1]:
			seats[mat][1]=false
			mat.set_shader_parameter("fallen_seats",seats[mat][0])
	changed=!trunks.is_empty()
