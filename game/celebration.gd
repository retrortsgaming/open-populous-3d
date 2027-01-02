extends RefCounted
# A finishing camera and transient light. No orders, battle clock, ability
# charges, game random stream or saved outcome pass through this script.
const LIGHT=preload("res://celebration.gdshader")
const GLIDE=3.30
const HOLD=5.61
const RANGE=18.9
const FRAMING=.698
const SPARKS=58
const SIGNAL_START=GLIDE-1.11
static var surface:ArrayMesh

var g
var w
var delay=.0
var skipped=-1.
var entered=false
var origin=Vector2.ZERO
var route=Vector2.ZERO
var target=Vector2.ZERO
var yaw0=.0
var final_yaw=.0
var range0=.0
var raise_by=.0
var stage
var lights=[]
var home=false
var cheers=[]
var signal_ending=false
var watchfire=false
var folk=-1         # the tribe that cheers, -1: the one at this PC

# One reusable draw per site, including the terrain patch, the three
# curved banner strips, the lodestar, the faint halo and the fireflies.
static func mesh_bank():
	if surface:return surface
	var verts=PackedVector3Array()
	var ind=PackedInt32Array()
	for y in range(-20,21):
		for x in range(-20,21):
			var n=verts.size()
			verts.append(Vector3(x*.5,y*.5,-1.))
			if x<20 and y<20:
				ind.append_array(PackedInt32Array([n,n+1,n+41,n+1,n+42,n+41]))
	for k in range(5+SPARKS):
		var rows=42 if k<3 else 1
		for j in range(rows+1):
			var f=float(j)/rows if k<3 else float(j*2-1)
			var n=verts.size()
			verts.append(Vector3(-1.,f,k))
			verts.append(Vector3(1.,f,k))
			if j<rows:ind.append_array(PackedInt32Array([n,n+1,n+2,n+1,n+3,n+2]))
	var data=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=verts
	data[Mesh.ARRAY_INDEX]=ind
	surface=ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return surface

static func beacon(world,parent):
	var view=MeshInstance3D.new()
	view.mesh=mesh_bank()
	view.custom_aabb=AABB(Vector3(-14.,-10.,-14.),Vector3(28.,21.,28.))
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink=ShaderMaterial.new()
	ink.shader=LIGHT
	ink.set_shader_parameter("field",world.tex)
	view.material_override=ink
	parent.add_child(view)
	return view

# The parent frees its loading stack after this frame. Age below zero
# suppresses all energy while the exact transparent surface is prepared.
static func prime(game,stack):
	var view=beacon(game.world,stack)
	view.position=Vector3(.0,.0,-3.)

func victory_sites():
	# The last scene of a voyage belongs to the people the player
	# brought together. An earlier capture can be a whole island away.
	if g.mission and g.mission.state.end:
		var hearth=g.mission.gathering_place() if g.mission.action() in ["fire","supper"] else null
		if hearth!=null:
			watchfire=true
			target=hearth
			return [[target,1.56]]
		if g.mission.action()=="march":
			target=g.mission.destination()
			return [[target,2.35]]
	var sites=[]
	var best=-INF
	var sun:Vector3=g.sun.global_basis.z
	var here:Vector3=w.up(g.centre)
	var day=1.-g.climate.state.x
	for gate in g.gates:
		if gate.own!=1 or !is_instance_valid(gate.node):continue
		var point:Vector2=gate.p
		var normal:Vector3=w.up(point)
		var score=normal.dot(sun)*1.53*day-.058*normal.distance_to(here)*w.R
		if point.distance_squared_to(g.focus)<.5:score+=.49
		for u in g.units:
			if u.hp<=.0 or u.ship or u.p.distance_squared_to(point)>19.:continue
			score+=.073 if u.team==g.me else -.086
		var height=2.35
		if is_instance_valid(gate.orb):
			height=clampf(gate.orb.position.length()-w.spot(point).length(),.8,2.74)
		sites.append([point,height])
		if score>best:
			target=point
			best=score
	# Village, rescue and siege objectives can finish before any capture.
	# In that case celebrate at the surviving hearth, never an enemy gate.
	if sites.is_empty():
		target=g.BASE
		home=true
		sites.append([target,2.77])
	return sites

func _init(game,collapse_delay=.0):
	g=game
	w=g.world
	delay=collapse_delay
	signal_ending=g.lanterns and g.mission and g.stage_index in [0,5,8,9]
	stage=Node3D.new()
	stage.name="FirstLight"
	g.board.add_child(stage)
	var sites=victory_sites()
	var k=0
	for site in sites:
		var p:Vector2=site[0]
		var hero=p==target
		var crown=beacon(w,stage)
		crown.transform=Transform3D(w.frame(p),w.spot(p))
		var ink=crown.material_override
		var tone=(1.-.33*g.climate.state.x-.23*g.climate.state.z)
		# The living fire already lights the faces. Leave some room for
		# the orange lanterns to take over as the ribbons dissolve.
		if watchfire:tone*=.63 if signal_ending else .77
		ink.set_shader_parameter("anchor",p)
		ink.set_shader_parameter("height0",site[1])
		ink.set_shader_parameter("phase",float(k)*2.39996)
		ink.set_shader_parameter("frost",g.climate.state.z)
		ink.set_shader_parameter("gain",tone*(1. if hero else .79))
		var light=OmniLight3D.new()
		light.light_color=Color("ffbf64")
		light.light_specular=.22
		light.shadow_enabled=false
		light.light_energy=.0
		light.omni_range=6.4
		light.omni_attenuation=1.26
		crown.add_child(light)
		light.position.y=site[1]-.59
		var shift=.17*k
		if hero:shift=.06+.82*smoothstep(14.,55.,w.spot(p).distance_to(w.spot(g.centre)))
		lights.append({"ink":ink,"lamp":light,"shift":shift,"gain":tone*(1. if hero else .74)})
		k+=1
	prepare_cheers(sites)

# Test actual silhouettes, including the scout balloon. Collect the nearby
# tree cells once. Unrelated island scenery never enters this short search.
func obstructions():
	var blocks=[]
	var cell=Vector2i((target*.25).floor())
	for x in range(-3,4):
		for y in range(-3,4):
			var key=cell+Vector2i(x,y)
			for i in g.sight.cells.get(key,[]):
				var o=w.props[i]
				if !o.has("view_pose") or o.small or o.get("cleared",false) or o.kind not in [w.trees,w.oak]:continue
				var pose:Transform3D=o.view_pose
				var scale0=pose.basis.x.length()
				if scale0<.19:continue
				var box:AABB=g.sight.bounds[o.kind]
				var pos=box.get_center()
				pos.y=box.position.y+box.size.y*.77
				blocks.append([pose*pos,.46*scale0*maxf(box.size.x,box.size.z)])
			for c in g.sight.copse.get(key,[]):
				if !c.get("cleared",false):blocks.append([w.spot(c.p,1.97),1.11])
	for post in w.occupied:
		if target.distance_squared_to(post[0])>142. or target.distance_squared_to(post[0])<.135:continue
		blocks.append([w.spot(post[0],1.2),maxf(.42,post[1])])
	for post in g.climate.towers:
		if target.distance_squared_to(post.p)<169.:
			blocks.append([w.spot(post.p,post.height*.89),1.02])
	if is_instance_valid(g.climate.balloon):
		var b=g.climate.balloon
		blocks.append([b.position+b.basis.y*.99,1.07])
	return blocks

func bearing_to_site(blocks):
	var top:Vector3=w.spot(target,1.61)
	var frame:Basis=w.frame(target)
	var sun:Vector3=g.sun.global_basis.z
	var best=-INF
	var picked=yaw0
	for offset in [.26,-.26,.0,.59,-.59,.94,-.94,1.31,-1.31,1.79,-1.79,2.28,-2.28,2.77,-2.77]:
		var bearing=yaw0+offset
		var b=frame.rotated(frame.y,bearing)
		var angle=1.04
		var aim=(b.y*cos(angle)+b.z*sin(angle)).normalized()
		var cost=absf(offset)*.34
		for obstacle in blocks:
			var delta:Vector3=obstacle[0]-top
			var depth=delta.dot(aim)
			if depth<.12 or depth>RANGE+.57:continue
			var miss=(delta-aim*depth).length()
			cost+=3.8*(1.-smoothstep(obstacle[1]*.61,obstacle[1]+.82,miss))
			if signal_ending:
				# Keep the call and reply visible beside the stone, too.
				for x in [-2.4,2.81]:
					var side=(delta-aim*depth-b.x*x).length()
					cost+=.69*(1.-smoothstep(obstacle[1]*.63,obstacle[1]+.67,side))
		var base=w.spot(target,.31)
		cost+=g.sight.incline(base,b,angle,RANGE)*3.1
		var face=absf(cos(bearing+.18))
		var quality=face*1.27+.42*aim.dot(sun)-cost
		if quality>best:
			picked=bearing
			best=quality
	return picked

func start_camera():
	origin=g.centre
	route=target-origin
	route.x=wrapf(route.x,-w.span*.5,w.span*.5)
	yaw0=g.yaw
	var blocks=obstructions()
	final_yaw=bearing_to_site(blocks)
	if signal_ending:g.lanterns.prepare_signal(target,final_yaw,blocks)
	range0=g.distance
	# Rise over intervening terrain, retaining the current lens near
	# the start. The island remains in view on a long trip across the sea.
	var path=w.up(origin).distance_to(w.up(target))*w.R
	raise_by=clampf(path*.46-1.2,.0,31.)*(1.-smoothstep(41.,93.,range0))
	entered=true

func camera(t,dt):
	var f=clampf(t/GLIDE,.0,1.)
	var blend=smoothstep(.0,1.,f)
	var arc=sin(PI*f)
	var p=origin+route*blend
	p.x=wrapf(p.x,-w.span*.5,w.span*.5)
	p.y=clampf(p.y,-w.latitude_cap,w.latitude_cap)
	var yaw=lerp_angle(yaw0,final_yaw,blend)
	var d=lerpf(range0,RANGE,blend)+raise_by*arc*arc
	g.centre=p
	g.yaw=yaw
	g.distance=d
	var b=w.frame(p).rotated(w.up(p),yaw)
	var angle=lerpf(1.105,.035,smoothstep(15.,73.,d))
	angle+=.165*smoothstep(23.,36.,d)*(1.-smoothstep(41.,55.,d))
	angle-=.05*blend
	g.sight.place(p,b,angle,d,dt)
	# Tilt a little above the stone, then leave the left for the result.
	# With the vertical FOV locked, this maps the pivot to the same part
	# of the frame on a laptop, 16:9 screen or ultrawide.
	var rect=g.cam.get_viewport().get_visible_rect().size
	var aspect=rect.x/maxf(1.,rect.y)
	var right=atan((2.*FRAMING-1.)*aspect*tan(deg_to_rad(g.cam.fov)*.5))
	var turn=smoothstep(.13,.96,f)
	g.cam.rotate_object_local(Vector3.RIGHT,.064*turn)
	g.cam.rotate_object_local(Vector3.UP,right*turn)
	g.sky.environment.sky.sky_material.set_shader_parameter("origin",g.cam.position)

func length()->float:return GLIDE

func skip():
	# Do not fast-forward the actual match clock, debris or exit timers.
	if skipped<.0:skipped=g.final_t

func step(result_time,dt):
	var time=result_time-delay
	if skipped>=.0:time=HOLD+maxf(.0,result_time-skipped)
	if time<.0:
		g.camera_step(dt)
		return
	if !entered:start_camera()
	camera(time,dt)
	if signal_ending:g.lanterns.signal_age=time-SIGNAL_START
	cheer(time)
	for site in lights:
		var k=maxf(.0,time-site.shift)
		site.ink.set_shader_parameter("age",k)
		var peak=smoothstep(.0,1.42,k)*(1.-.73*smoothstep(2.07,4.14,k))
		site.lamp.light_energy=site.gain*(2.94+.11*sin(k*2.08))*peak

# Only the already frozen skeleton is posed. The real actor stays planted at
# its last exact location. Use one of its measured idle poses for the finish,
# so a runner does not hang in mid-stride with an arm in the air.
func prepare_cheers(sites):
	var near=[]
	for u in g.units:
		if u.team!=(folk if folk>=0 else g.me) or u.ship or u.garrison or u.hp<=.0 or u.ragdoll or u.role=="echo":continue
		if u.air>.0 or u.drown>.0 or u.debark>.0 or u.panic or u.home_phase or u.stun>.0:continue
		if !is_instance_valid(u.model) or !u.model.is_visible_in_tree() or w.altitude(u.p)<.024:continue
		# An arrow already resting on a bow cannot follow a waving fist.
		if u.attack_style=="archer" and String(u.anim.current_animation).begins_with("loose"):continue
		var distance0=INF
		for site in sites:distance0=minf(distance0,u.p.distance_to(site[0]))
		if distance0>7.:continue
		near.append([distance0+(.0 if u.p.distance_to(target)<7. else 4.),u,distance0])
	near.sort_custom(func(a,b):return a[0]<b[0])
	for i in mini(near.size(),16):
		var u=near[i][1]
		var rigs=u.model.find_children("*","Skeleton3D",true,false)
		if rigs.is_empty() or !u.anim.has_animation("idle"):continue
		var rig:Skeleton3D=rigs[0]
		var left=rig.find_bone("mixamorig_LeftArm")
		var right=rig.find_bone("mixamorig_RightArm")
		if left<0 or right<0:continue
		var seed0=float(u.id)*.618034
		var clip=u.anim.get_animation("idle")
		if u.anim.has_animation("idle_west"):clip=u.anim.get_animation("idle_west")
		var sample0=clip.length*(.18+.61*fposmod(seed0,1.))
		var rest=[]
		var initial=[]
		for j in rig.get_bone_count():
			initial.append(rig.get_bone_pose(j))
		rest=initial.duplicate()
		for j in clip.get_track_count():
			var path=clip.track_get_path(j)
			if path.get_subname_count()!=1:continue
			var idx=rig.find_bone(path.get_subname(0))
			if idx<0:continue
			if clip.track_get_type(j)==Animation.TYPE_ROTATION_3D:
				rest[idx].basis=Basis(clip.rotation_track_interpolate(j,sample0)).scaled(rest[idx].basis.get_scale())
			elif clip.track_get_type(j)==Animation.TYPE_POSITION_3D:
				rest[idx].origin=clip.position_track_interpolate(j,sample0)
		var inverse:Basis=rig.global_basis.orthonormalized().transposed()*u.node.global_basis.orthonormalized()
		var up:Vector3=inverse.y
		var front:Vector3=inverse.z
		var across:Vector3=rig.get_bone_global_pose(right).origin-rig.get_bone_global_pose(left).origin
		var sign0=1. if across.dot(inverse.x)>.0 else -1.
		var limbs=[]
		for side in [-1,1]:
			var arm=left if side<0 else right
			var name0="mixamorig_Left" if side<0 else "mixamorig_Right"
			var lower=rig.find_bone(name0+"ForeArm")
			var hand=rig.find_bone(name0+"Hand")
			if lower<0 or hand<0:continue
			var reach=1. if side==1 or u.id%3==0 else .44
			if u.attack_style=="archer" and side<0:reach=.12
			if u.role=="hand":reach=1. if side<0 else .08
			limbs.append([arm,lower,hand,inverse.x*sign0*side,reach])
		var start=.55+.106*near[i][2]+.35*fposmod(seed0,1.)
		var span=1.57+.34*fposmod(seed0*2.7,1.)
		cheers.append({"rig":rig,"initial":initial,"rest":rest,"start":start,"span":span,
			"up":up,"front":front,"limbs":limbs,"chest":rig.find_bone("mixamorig_Spine1"),
			"sway":seed0*TAU,"settled":false})

func lift_arm(c,bone,child,goal,weight):
	var rig:Skeleton3D=c.rig
	var parent=rig.get_bone_parent(bone)
	if parent<0:return
	var axis=rig.get_bone_global_pose(parent).basis.orthonormalized().transposed()*goal.normalized()
	var rest:Basis=c.rest[bone].basis.orthonormalized()
	var dir:Vector3=rest*c.rest[child].origin.normalized()
	if dir.length_squared()<.96:return
	var base=rest.get_rotation_quaternion()
	var delta=Quaternion(dir.normalized(),axis.normalized())
	rig.set_bone_pose_rotation(bone,base.slerp((delta*base).normalized(),weight))

func cheer(t):
	for c in cheers:
		var rig:Skeleton3D=c.rig
		if !is_instance_valid(rig):continue
		if !c.settled:
			var settle=smoothstep(.0,.49,t)
			for j in c.rest.size():
				rig.set_bone_pose(j,c.initial[j].interpolate_with(c.rest[j],settle))
			c.settled=settle>=1.
		var a=(t-c.start)/c.span
		if a<=.0:continue
		var lift=smoothstep(.0,.32,a)*(1.-smoothstep(.66,1.,a))
		var rebound=1.-.24*exp(-136.*(a-.48)*(a-.48))
		var swing=lift*rebound
		if c.chest>=0:
			var breath=.022*sin(t*2.6+c.sway)*smoothstep(.0,.42,a)
			var curl=Quaternion(Vector3.RIGHT,breath-.124*swing+.069*smoothstep(.0,.09,a)*(1.-smoothstep(.09,.24,a)))
			var chest:Basis=c.rest[c.chest].basis
			rig.set_bone_pose_rotation(c.chest,(chest.get_rotation_quaternion()*curl).normalized())
		if c.limbs.is_empty():continue
		for limb in c.limbs:
			var hand=swing*limb[4]
			var away:Vector3=limb[3]
			var wave=.19*sin(c.sway+12.6*a)
			lift_arm(c,limb[0],limb[1],away*.57+c.front*.32+c.up*(.95+wave),hand)
			lift_arm(c,limb[1],limb[2],away*(wave-.13)+c.front*.15+c.up,hand)
		if a>=1.:c.limbs.clear()
