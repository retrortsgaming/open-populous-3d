extends RefCounted

# Body positions are on the curved world, in metres. Only joint rotations
# go back into the imported rig. Never write animation bone lengths or scale.
const NAMES=["Hips","Spine2","Head","LeftArm","LeftForeArm","LeftHand","RightArm","RightForeArm","RightHand","LeftUpLeg","LeftLeg","LeftFoot","RightUpLeg","RightLeg","RightFoot"]
const RIG_NAMES:Array[String]=["mixamorig_Hips","mixamorig_Spine2","mixamorig_Head","mixamorig_LeftArm","mixamorig_LeftForeArm","mixamorig_LeftHand","mixamorig_RightArm","mixamorig_RightForeArm","mixamorig_RightHand","mixamorig_LeftUpLeg","mixamorig_LeftLeg","mixamorig_LeftFoot","mixamorig_RightUpLeg","mixamorig_RightLeg","mixamorig_RightFoot"]
const LIMBS=[3,4,6,7,9,10,12,13]
const STARTS=[3,6,9,12]
const PAIRS=[0,1,1,2,0,2,3,6,9,12,0,3,0,6,1,3,1,6,2,3,2,6,0,9,0,12,1,9,1,12,3,9,6,12,3,12,6,9,3,4,4,5,6,7,7,8,9,10,10,11,12,13,13,14]
const BALLS=[.068,.068,.072,.041,.032,.037,.041,.032,.037,.045,.037,.044,.045,.037,.044]
const WEIGHT=[.46,.49,.59,.78,1.,1.24,.78,1.,1.24,.76,.98,1.08,.76,.98,1.08]
const STEP=.0125
# Drop the root over the physical hips. No bone position or skin scale is
# ever driven by the solver. Each motion starts in the actual blended pose.
var rig:Skeleton3D
var node:Node3D
var actor
var field
var media=[]
var entry=PackedFloat32Array()
var masked_exit=false
var shelter=-1.
var ref_root:Transform3D
var ref_hips:Vector3
var local_hips:Vector3
var points=PackedVector3Array()
var past=PackedVector3Array()
var before=PackedVector3Array()
var draw_points=PackedVector3Array()
var lengths=PackedFloat32Array()
var direction=PackedVector3Array()
var original=[]
var parents:Array[Quaternion]=[]
var reference:Array[Quaternion]=[]
var parent_inverse:Array[Quaternion]=[]
var bones=PackedInt32Array()
var sole=PackedFloat32Array()
var frame0=Basis.IDENTITY
var anchor:Vector3
var normal:Vector3
var plane:Vector3
var advanced=false
var wet=false
var final_water=false
var corpse=false
var viewer=false
var neutral=false
var struggling=false
var age=.0
var wet_age=.0
var takeoff=Vector3.ZERO
var age_offset=.0
var prior_blend=.0
var pose_clock=.0
var lifetime=4.05
var timeleft=.91
var growth=.0
var blend=.0
var touched=0

var dropped=false
var dirty=true
var asleep=false
var revision=-1
var incline=1.
var rough=false
var sampler=Vector2(1e6,0)

var bend=PackedVector2Array()

var impact=.0

var asleep_ticks=0
var report=false
var hint_gain=1.
static var sockets={}
# Carried by the shoulders: the two points they hang from and the share of the
# way to go this tick. Whoever holds the body sets it every tick, see hold().
var grip=null
var turned=false
# The speed of that flight, for whoever is let go before the holder opens up.
var tow=Vector2.ZERO
# Dropped out of the sky at this age: tumbles with loose limbs until it lands.
var loose_at=-1.
func basis_at(x:PackedVector3Array)->Basis:
	var spine=(x[1]-x[0]).normalized()
	var along_x=(x[3]-x[6]+x[9]-x[12]).normalized()
	var z=along_x.cross(spine)
	if z.length_squared()<.001:return frame0
	z=z.normalized()
	return Basis(spine.cross(z).normalized(),spine,z)
func setup(who,planet,impulse:Vector3,spin:Vector3,submerged:bool,arena=false)->bool:
	field=planet
	actor=who
	viewer=arena
	node=who.o if arena else who.node
	var model=who.o if arena else who.model
	if rig==null:
		var skeleton=model.find_children("*","Skeleton3D",true,false)
		if skeleton.is_empty():return false
		rig=skeleton[0]
	rig.force_update_all_bone_transforms()
	# A falling body has no reactions to blend. Left on idle, the rig runs its
	# whole modifier pass every frame, even for a body that lies still.
	rig.modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	normal=field.up(who.p)
	anchor=field.spot(who.p)
	growth=model.scale.x/.299
	if media.is_empty():media=node.find_children("*","MeshInstance3D",true,false)
	var total=rig.get_bone_count()
	for b in total:original.append(rig.get_bone_pose(b))
	var stand:Transform3D=rig.global_transform
	# Everybody shares one rig, so the names are looked up once per rig.
	var known=sockets.get(total)
	if known==null or rig.get_bone_name(known[0])!=RIG_NAMES[0] or rig.get_bone_name(known[-1])!=RIG_NAMES[-1]:
		known=[]
		for label in RIG_NAMES:
			var b:int=rig.find_bone(label)
			if b<0:return false
			known.append(b)
		sockets[total]=known
	for b:int in known:
		bones.append(b)
		var t:Transform3D=stand*rig.get_bone_global_pose(b)
		points.append(t.origin)
		var parent:int=rig.get_bone_parent(b)
		var parent_basis:Basis=stand.basis
		if parent>=0:parent_basis=parent_basis*rig.get_bone_global_pose(parent).basis
		var q=parent_basis.orthonormalized().get_rotation_quaternion()
		var rest:Quaternion=original[b].basis.get_rotation_quaternion()
		parents.append(q)
		reference.append(rest)
		parent_inverse.append((q*rest).inverse())
	ref_root=node.global_transform
	ref_hips=points[0]
	local_hips=ref_root.affine_inverse()*ref_hips
	frame0=basis_at(points)
	for i in points.size():
		if i in LIMBS:direction.append((points[i+1]-points[i]).normalized())
		else:direction.append(Vector3.ZERO)
		sole.append(BALLS[i]*growth)
	for j in range(0,PAIRS.size(),2):
		lengths.append(points[PAIRS[j]].distance_to(points[PAIRS[j+1]]))
	for a in STARTS:
		var l1=points[a+1].distance_to(points[a])
		var l2=points[a+2].distance_to(points[a+1])
		bend.append(Vector2(l1,l2))
	wet=submerged
	past=points.duplicate()
	before=points.duplicate()
	draw_points=points.duplicate()
	release(impulse,spin)
	who.anim.pause()
	return true

func deflect(change:Vector2):
	# A side impact changes momentum, not joint locations. The shoulders
	# receive a little more of the blow so the torso rolls off the wall.
	var frame:Basis=field.frame(actor.p)
	var force=(frame.x*change.x+frame.z*change.y).limit_length(13.6)
	var turn=frame.y.cross(force)*.72
	for i in points.size():
		var radial=points[i]-points[0]
		past[i]-=(force+turn.cross(radial))*STEP

func release(impulse:Vector3,spin:Vector3):
	capture_visibility()
	# A second impact inherits the existing body. Keep its arm pose and
	# instantaneous offset from the world trajectory through its next leap.
	takeoff=ref_hips-ref_root.origin if viewer else points[0]-field.spot(actor.p,actor.flight_height)
	age_offset=minf(.15,age_offset+age)
	pose_clock=.0
	prior_blend=.0
	var along=field.frame(actor.p)
	for i in points.size():
		var radial=points[i]-points[0]
		var speed=impulse+spin.cross(radial)
		if i in [5,8,11,14]:speed+=along.x*(.66 if i in [5,11] else -.66)
		past[i]=points[i]-speed*STEP
	asleep=false
	age=.0
	blend=.0
	touched=0
	report=false
	timeleft=.87
	if loose_at>=.0:loose_at=.0
func drift(delta:Vector3):
	for i in points.size():
		points[i]+=delta
		past[i]+=delta
func gravity(motion:Vector3,damp:float):
	for i in points.size():
		var a=points[i]
		var v=(a-past[i])*damp
		past[i]=a
		points[i]=a+v+motion
func constrain(rounds:int):
	# A braced torso, four hinged chains, and hard limits for elbow and
	# knee fold. Inverse masses bias corrections toward the lighter link.
	for turn in rounds:
		var j=0
		for i in lengths.size():
			var a:int=PAIRS[j]
			var b:int=PAIRS[j+1]
			j+=2
			var d=points[b]-points[a]
			var len=d.length()
			if len<.0001:continue
			var wa:float=WEIGHT[a]
			var wb:float=WEIGHT[b]
			var change=d*((1.-lengths[i]/len)/(wa+wb))
			points[a]+=change*wa
			points[b]-=change*wb
		for a in STARTS:
			var d=points[a+2]-points[a]
			var mind=(.064 if a<9 else .102)*growth
			if d.length_squared()<mind*mind and d.length_squared()>.00001:
				points[a+2]=points[a]+d.normalized()*mind
		# Legs cannot fold across each other and the wrists cannot
		# tunnel through the rib cage.
		var gap=points[10]-points[13]
		if gap.length_squared()<.0072*growth*growth:
			var sep=gap.normalized()*(.085*growth-gap.length())*.5
			points[10]+=sep
			points[13]-=sep
		for a in [4,5,7,8]:
			var d=points[a]-points[1]
			if d.length_squared()<.0064*growth*growth:points[a]=points[1]+d.normalized()*.08*growth
func tread():
	# One short asymmetric pull of each arm, driven by forces at the
	# wrists rather than moving any bones out of their sockets.
	var beat=wet_age*11.6+actor.id*2.39
	var strength=(1.-smoothstep(.42,.82,wet_age))*growth*STEP*STEP
	var side=(points[3]-points[6]).normalized()
	var reach=side.cross(normal).normalized()
	var pull=sin(beat)
	var roll=cos(beat)
	points[5]+=(side*6.4+normal*(5.2+18.2*pull)+reach*(11.2*roll))*strength
	points[8]-=(side*6.4+normal*(-4.4+17.9*pull)+reach*(10.3*roll))*strength
	points[11]-=(normal*3.1+reach*(7.8*pull))*strength
	points[14]-=(normal*3.4-reach*(7.1*pull))*strength
# Hang on two points, left and right as the holder sees them. The nearer
# shoulder goes to each, so nobody is wrung round; the first ticks close the gap.
func hold(a:Vector3,b:Vector3,ticks:int,speed:Vector2):
	tow=speed
	if grip==null:turned=(points[3]-points[6]).dot(b-a)<.0
	grip=[a,b,1./maxi(1,6-ticks)] if turned else [b,a,1./maxi(1,6-ticks)]

func half_width()->float:return lengths[3]*.5

# Let go. Every point keeps the way it swings, the speed of the flight and the
# spin come on top. So the body still slides and rolls where it lands.
func cut_loose(speed:Vector3,spin:Vector3):
	grip=null
	loose_at=age
	takeoff=points[0]-field.spot(actor.p,actor.flight_height)
	var mean=Vector3.ZERO
	for i in points.size():mean+=points[i]-past[i]
	mean/=points.size()
	for i in points.size():past[i]+=mean-(speed+spin.cross(points[i]-points[0]))*STEP
	dirty=true

# Weight pulls the body straight under the grip, the flight makes it swing and
# trail. Legs tread the air and the hands reach about, a little. Most of the way
# the body is taken along whole: a person torn from standing to full flight in one
# tick would loop round the claws like a flail.
const TAKEN=.72
func dangle():
	before=points.duplicate()
	normal=points[0].normalized()
	var way=(grip[0]+grip[1]-points[3]-points[6])*(.5*grip[2]*.5*TAKEN)
	var from=[points[3],points[6]]
	var fall=-normal*(13.28*STEP*STEP)
	for j in 2:
		drift(way)
		gravity(fall,.993)
		var ahead=(points[3]-points[6]).cross(normal).normalized()
		var beat=(age+j*STEP)*8.6+actor.id*2.39
		var kick=STEP*STEP*growth*(.75+.25*sin(age*3.1+actor.id))
		points[11]+=ahead*(8.5*sin(beat)*kick)
		points[14]-=ahead*(8.5*sin(beat)*kick)
		points[10]+=ahead*((5.+6.*sin(beat+.9))*kick)
		points[13]+=ahead*((5.-6.*sin(beat+.9))*kick)
		points[5]+=(ahead*(9.*cos(beat*.83))+normal*(8.+8.*sin(beat*1.13)))*kick
		points[8]+=(ahead*(9.*sin(beat*.71+1.))+normal*(8.+8.*cos(beat*.94)))*kick
		var share=.5*(j+1)*grip[2]
		var left=from[0].lerp(grip[0],share)
		var right=from[1].lerp(grip[1],share)
		for k in 5:
			constrain(1)
			points[3]=left
			points[6]=right
		# However hard the bird turns, nobody swings up into its belly.
		var root=(left+right)*.5
		var hang=points[0]-root
		var far=hang.length()
		var down=-hang.dot(normal)
		if down<far*.8 and far>.001:
			var out=(hang+normal*down).normalized()
			var back=(root+(out*.6-normal*.8)*far-points[0])*.5
			for i in [0,9,10,11,12,13,14]:
				points[i]+=back
				past[i]+=back*.8
		arms_down()

# There is a belly right above whoever hangs in the claws: elbows and hands reach
# out and down, not up through it.
func arms_down():
	for a in [3,6]:
		for i in [a+1,a+2]:
			var up=(points[i]-points[a]).dot(normal)
			if up<=.0:continue
			points[i]-=normal*up
			past[i]-=normal*(up*.8)

# The hips follow the trajectory of the throw, as in every flight. The rest
# turns over them, and the wind of the fall tears at hands and feet. It hardly
# lifts them: more of that slows the turning.
func tumble(rounds=2):
	before=points.duplicate()
	normal=points[0].normalized()
	var t=age-loose_at
	var aim=field.spot(actor.p,actor.flight_height)+takeoff.lerp(normal*(.205*growth),smoothstep(.0,.4,t))
	var fall=-normal*(actor.fall_gravity*STEP*STEP)
	var wind=clampf(-actor.fall_speed*.12,.0,1.2)
	for j in 2:
		gravity(fall,.997)
		var side=(points[3]-points[6]).normalized()
		var ahead=side.cross((points[1]-points[0]).normalized())
		for i in [5,8,11,14]:
			var beat=(t+j*STEP)*(9.+i%4*1.7)+i*2.1+actor.id
			points[i]+=(normal*(1.6*wind)+(ahead*sin(beat)+side*cos(beat*.83))*(6.+7.*wind))*(STEP*STEP*growth)
		constrain(rounds)
		# Until the bird is clear of them.
		if t<.3:arms_down()
		drift((aim-points[0])*(.81 if j else .42))
	# Hands or a head that come down first fold on the ground, not in it.
	if actor.flight_height>.45:return
	for i in points.size():
		var deep=field.R+maxf(.0,field.altitude(field.coords(points[i])))+sole[i]-points[i].length()
		if deep>.0 and deep<.5:points[i]+=normal*deep

func ground(waterline:float):
	var pos=field.coords(points[0])
	if revision!=field.revision or sampler.distance_squared_to(pos)>.00172 or !field.edits.is_empty():
		revision=field.revision
		sampler=pos
		var b=field.frame(pos)
		normal=b.y
		var h=field.altitude(pos)
		anchor=normal*(field.R+maxf(.0,h))
		var east=maxf(.0,field.altitude(pos+Vector2(.23,0)))
		var west=maxf(.0,field.altitude(pos-Vector2(.23,0)))
		var south=maxf(.0,field.altitude(pos+Vector2(0,.23)))
		var north=maxf(.0,field.altitude(pos-Vector2(0,.23)))
		var dx=.46*maxf(.28,cos(pos.y/field.R))*(field.R+maxf(h,.0))/field.R
		var slope_x=clampf((east-west)/dx,-1.46,1.46)
		var slope_y=clampf((south-north)/.46,-1.46,1.46)
		plane=(normal-b.x*slope_x-b.z*slope_y).normalized()
		incline=plane.dot(normal)
		var curve=maxf(absf(east+west-h*2.),absf(north+south-h*2.))
		rough=incline<.937 or curve>.042
		if h<-.038 and corpse and !wet:
			# Land contact and a subsequent fall into water are two
			# distinct impacts, each with its own sound and spray.
			wet=true
			report=false
	var submerge=(.032+.78*smoothstep(.04,1.26,wet_age)-waterline) if wet else .0
	if field.army:
		impact=field.army.rest(points,past,sole,anchor,plane,submerge,incline,rough and !wet,growth,impact)
		touched+=field.army.landed()
		return
	for i in points.size():
		var depth=sole[i]-(points[i]-anchor).dot(plane)-submerge
		# Across a crest, the hands or head can rest on a different
		# facet from the hips. Resolve near limbs on the actual height
		# field. Keep the one-plane fast path on ordinary flat ground.
		if rough and !wet and depth>-.36*growth:
			var floor0=maxf(.0,field.altitude(field.coords(points[i])))
			depth=sole[i]-(points[i].length()-field.R-floor0)*incline
		if depth<=0:continue
		touched+=1
		var v=points[i]-past[i]
		points[i]+=plane*minf(depth,.106)
		var speed=v.dot(plane)
		impact=maxf(impact,-speed/STEP)
		past[i]=points[i]-(v-plane*speed)*(.68 if i==0 else .77)-plane*(maxf(.0,-speed)*.175)
func simulate(dt:float,economy:bool,waterline=.0):
	if dropped:return
	age+=dt
	prior_blend=blend
	if !viewer and !neutral:
		var end=smoothstep(.18,.67,age) if corpse else .0
		if wet:end=maxf(end,smoothstep(.04,.31,wet_age))
		var opacity=move_toward(hint_gain,1.-end,dt*4.8)
		if corpse:opacity=minf(hint_gain,opacity)
		if opacity!=hint_gain:
			hint_gain=opacity
			show_hint()
	if wet:wet_age+=dt
	else:wet_age=.0
	if final_water and wet_age>=1.8:
		dispose()
		return
	if corpse and (age>=lifetime or (wet and wet_age>=1.8)):
		dispose()
		return
	if !corpse and (actor.ship or actor.hp<=0):dispose();return
	var moving=!viewer and actor.air>.0
	if !corpse and !final_water and !moving and actor.drown<=0.:
		timeleft-=dt
		if timeleft<=.49:
			blend=1.-smoothstep(.0,.49,timeleft)
			dirty=true
		if timeleft<=0.:
			dispose()
			return
	if !corpse and actor.drown>0.:wet=true
	if asleep and !moving and !wet and field.revision==revision and field.edits.is_empty():
		if age>lifetime-.87:dirty=true
		return
	asleep=false
	work(economy,waterline,moving)
	if corpse and !wet and !moving and age>.68 and touched>3 and points[0].distance_squared_to(before[0])<.000003 and points[2].distance_squared_to(before[2])<.000003:
		asleep_ticks+=1
		if asleep_ticks>8:asleep=true
	else:asleep_ticks=0
	dirty=true

func work(economy:bool,waterline:float,moving:bool):
	if moving and (grip!=null or loose_at>=.0):
		touched=0
		if grip!=null:dangle()
		else:tumble(1 if economy else 2)
		return
	before=points.duplicate()
	var pressure=1 if economy else 2
	var fall=-normal*(4.4 if wet else 13.28)*(STEP*STEP)
	var shift=Vector3.ZERO
	if moving:shift=takeoff.lerp(normal*(.205*growth),smoothstep(.0,.235,age))
	var aim=field.spot(actor.p,actor.flight_height)+shift if moving else Vector3.ZERO
	var damp=.978 if moving else .994
	if wet:damp=.924
	touched=0
	for j in 2:
		var treading:bool=wet and (!corpse or struggling) and wet_age<.82
		if treading or !field.army or !field.army.flex(points,past,lengths,growth,fall,damp,pressure):
			gravity(fall,damp)
			if treading:tread()
			constrain(pressure)
		if moving:
			var correction=aim-points[0]
			drift(correction*(.81 if j else .42))
		else:ground(waterline)

func hinges(frame:Basis):
	# A render-only two-link reconstruction. Choose the correct half-plane
	# for both knees and elbows even on a face-down impact, retaining the
	# original limb lengths. The feet and wrists remain free to swing.
	var w=0
	for a in STARTS:
		var len:Vector2=bend[w]
		w+=1
		var b:int=a+1
		var c:int=b+1
		var ac=draw_points[c]-draw_points[a]
		if ac.length_squared()<.000001:continue
		var axis=ac.normalized()
		var l=clampf(ac.length(),maxf(.023,absf(len.x-len.y)+.002),len.x+len.y-.0005)
		var at=(len.x*len.x-len.y*len.y+l*l)*.5/l
		var rise=sqrt(maxf(.0,len.x*len.x-at*at))
		var tangent=draw_points[b]-draw_points[a]
		tangent-=axis*tangent.dot(axis)
		var pole=frame.z if a>8 else frame.x*(.61 if a==3 else -.61)-frame.z*.63
		pole-=axis*pole.dot(axis)
		var p2=pole.normalized()
		if tangent.length_squared()<.000001:tangent=p2
		else:tangent=tangent.normalized()
		if pole.length_squared()>.01:
			var n=tangent.dot(p2)
			if n<.21:tangent=(tangent-p2*(n-.21)).normalized()
		draw_points[b]=draw_points[a]+axis*at+tangent*rise
		draw_points[c]=draw_points[a]+axis*l

func render(alpha:float,sight=null):
	if !dirty or dropped:return
	if asleep:dirty=false
	if !is_instance_valid(node):return
	for i in points.size():draw_points[i]=before[i].lerp(points[i],alpha)
	var frame=basis_at(draw_points)
	var rot=(frame*frame0.transposed()).orthonormalized()
	var base=Transform3D(rot,draw_points[0]-rot*ref_hips)*ref_root
	var time=maxf(.0,age-STEP*2.*(1.-alpha))
	var dt=clampf(time-pose_clock,.0,.165)
	pose_clock=time
	var rise=lerpf(prior_blend,blend,alpha)
	var brace=.0
	if !corpse and rise>.0:
		var goal=Transform3D(field.frame(actor.p).rotated(field.up(actor.p),actor.yaw),field.spot(actor.p,.012))
		# Roll around the physical hips while standing back up. Pivoting at
		# the feet instead sends the pelvis through the ground halfway up.
		# Get a shoulder up first, plant one knee, then drive the hips up.
		brace=smoothstep(.04,.53,rise)*(1.-smoothstep(.59,1.,rise))
		var upright=rise+.142*brace
		base=base.interpolate_with(goal,upright)
		base.basis=base.basis*Basis(Vector3.RIGHT,.192*brace)
		var center=draw_points[0].lerp(goal*local_hips,rise-.029*brace)
		base.origin=center-base.basis*local_hips
	# An off-centre hit on a steep face can reverse the torso's measured
	# roll within one contact. Follow it without jerking the whole model.
	var old_rot=node.global_basis.orthonormalized().get_rotation_quaternion()
	var new_rot=base.basis.orthonormalized().get_rotation_quaternion()
	var turn=old_rot.angle_to(new_rot)
	if turn>20.7*dt and turn>.0001:
		var pivot=base*local_hips
		base.basis=Basis(old_rot.slerp(new_rot,20.7*dt/turn)).scaled_local(base.basis.get_scale())
		base.origin=pivot-base.basis*local_hips
	node.global_transform=base
	hinges(frame)
	var weight=smoothstep(.0,.103,age_offset+time)*(1.-rise)
	# Carry rotations straight through the chain in quaternion space.
	# Compute inverse bind rotations once at impact, not once per frame.
	var torso=rot.get_rotation_quaternion()
	for i in STARTS:
		var parent_rotation=torso
		for j in 2:
			var b:int=i+j
			var dir=draw_points[b+1]-draw_points[b]
			if dir.length_squared()<.00001:continue
			dir=dir.normalized()
			var b0=parent_rotation*parents[b]
			var world_aim=parent_rotation*direction[b]
			var q=Quaternion(world_aim.normalized(),dir)
			# Shortest angular path. Limit shoulder and hip extremes.
			var limit=2.28 if b==i else 2.45
			var angle=q.get_angle()
			if angle>limit:q=Quaternion.IDENTITY.slerp(q,limit/angle)
			var local=b0.inverse()*q*b0
			var rest=reference[b]
			var target=(local*rest).normalized()
			if weight<.99999:target=rest.slerp(target,weight)
			if brace>.001:
				var pitch=.0
				if i>=9:
					var forward_leg=(actor.id%2==0)==(i==9)
					pitch=(-.837 if forward_leg else -.389) if j==0 else (1.29 if forward_leg else 1.07)
				else:
					pitch=-.378 if j==0 else -.609
				var side_axis=parents[b].inverse()*ref_root.basis.x.normalized()
				target=(Quaternion(side_axis.normalized(),pitch*brace)*target).normalized()
			# Near a fully folded joint the geometric pole can flip sides.
			# Bound angular speed in radians per simulated second, allowing
			# the smaller joints to respond faster than a shoulder or hip.
			var prior=rig.get_bone_pose_rotation(bones[b])
			var arc=prior.angle_to(target)
			var span=dt*(20.6 if b==i else 24.7)
			if arc>span and arc>.0001:target=prior.slerp(target,span/arc)
			rig.set_bone_pose_rotation(bones[b],target)
			if b==i:parent_rotation=(b0*target*parent_inverse[b]).normalized()
	if masked_exit and !entry.is_empty():guard_exit(sight,dt)
	if corpse or final_water or !entry.is_empty():visibility(time)

func show_hint():
	actor.body.set_instance_shader_parameter("fall_visibility",hint_gain)

func capture_visibility():
	# A lookout, passenger or camp visitor may emerge while its camera
	# cutaway is still active. Start every mesh at its last actual opacity.
	var faded=false
	entry.resize(media.size())
	for i in media.size():
		var m=media[i]
		entry[i]=m.transparency if is_instance_valid(m) else .0
		faded=faded or entry[i]>.0001
	if !faded:entry.clear()
# A passenger can tumble between the camera and its subject as the
# balloon falls. Keep the inherited screen cut only while crossing the
# near field. It must not outlive the obstruction or affect trajectory.
func guard_exit(sight,dt:float):
	var keep=.0
	if sight and sight.enabled:
		var eye=sight.view*draw_points[0]
		var depth=-eye.z
		if depth>-.31 and depth<4.64:
			var gap=Vector2(eye.x,eye.y).length()
			for ray in sight.rays:
				if ray.z<depth+.54:continue
				gap=minf(gap,Vector2(eye.x+eye.z*ray.x,eye.y+eye.z*ray.y).length())
			var width=.311+.081*maxf(.0,depth)
			keep=(1.-smoothstep(2.94,4.64,depth))*(1.-smoothstep(width,width+.491,gap))
	# The first draw can follow multiple ticks. Start from the inherited
	# coverage even when the first contact is rendered at 20 fps or less.
	if shelter<.0:shelter=keep
	else:shelter=move_toward(shelter,keep,dt*(5.2 if keep>shelter else 3.94))

func visibility(time:float):
	var fade=smoothstep(.86,1.53,wet_age) if final_water else .0
	if corpse:
		fade=smoothstep(.83,1.35,wet_age) if struggling else smoothstep(lifetime-.87,lifetime-.025,age)
		if wet:fade=maxf(fade,smoothstep(1.13,1.72,wet_age))
	if !entry.is_empty():
		var opacity=maxf(shelter,1.-smoothstep(.0,.273,time))
		for i in media.size():
			var m=media[i]
			if is_instance_valid(m):m.transparency=maxf(fade,entry[i]*opacity)
		if opacity<.00001 and (!masked_exit or time>1.):entry.clear()
	elif fade>.001:
		for m in media:
			if is_instance_valid(m):m.transparency=fade

func dispose():
	if dropped:return
	dropped=true
	if !is_instance_valid(node):return
	if corpse and !viewer:node.queue_free();return
	if viewer or final_water:node.visible=false
	if actor.get("grip") and actor.grip.get("lay_down")!=null:actor.grip.lay_down=false
	for m in media:
		if is_instance_valid(m):m.transparency=.0
	for b in LIMBS:rig.set_bone_pose_rotation(bones[b],reference[b])
	rig.modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
	if !viewer:
		actor.air=0.
		actor.flight_height=.0
		actor.ragdoll=false
		actor.fallen=false
		actor.body.set_instance_shader_parameter("fall_visibility",1.)
		if !actor.ship and !final_water:
			actor.node.transform=Transform3D(field.frame(actor.p).rotated(field.up(actor.p),actor.yaw),field.spot(actor.p,.012))
			actor.anim.play("idle",.14)
	else:actor.anim.play("Running",.11)

# A zero-scale or collapsed joint cannot be converted to a rotation on
# load. Compare normalized volume so scaled rest bones stay admissible.
static func valid_frame(value)->bool:
	if !(value is Transform3D) or !value.is_finite():return false
	var b:Basis=value.basis
	var x=b.x.length()
	var y=b.y.length()
	var z=b.z.length()
	var volume=x*y*z
	if !is_finite(volume) or minf(x,minf(y,z))<=.00001:return false
	var det=b.determinant()
	return is_finite(det) and absf(det)>volume*.00001

static func valid_pose(row:Dictionary)->bool:
	if !row.has_all(["ref","pose","points","past","before","wet","wet_age","age","blend","getup","report"]):return false
	if !valid_frame(row.ref) or absf(row.ref.basis.determinant())<.01:return false
	if !(row.pose is Array) or row.pose.size()<NAMES.size() or row.pose.size()>512:return false
	for pose in row.pose:
		if !valid_frame(pose):return false
	for name in ["points","past","before"]:
		var x=row[name]
		if !(x is PackedVector3Array) or x.size()!=NAMES.size():return false
		for point in x:
			if !point.is_finite():return false
	for key in ["wet_age","age","age_offset","blend","getup","loose"]:
		var value=row.get(key,.0)
		if typeof(value)!=TYPE_FLOAT or !is_finite(value) or value<.0:return false
	if typeof(row.wet)!=TYPE_BOOL or typeof(row.report)!=TYPE_BOOL or row.blend>1. or row.getup>1.25:return false
	if row.has("takeoff") and (!(row.takeoff is Vector3) or !row.takeoff.is_finite()):return false
	if row.has("display"):
		var view=row.display
		if !(view is Dictionary) or !view.has_all(["base","rotations","time","rise","hint"]):return false
		if !valid_frame(view.base) or absf(view.base.basis.determinant())<.01:return false
		if !(view.rotations is Array) or view.rotations.size()!=LIMBS.size():return false
		for q in view.rotations:
			if !(q is Quaternion) or !q.is_finite() or !q.is_normalized():return false
		for key in ["time","rise","hint"]:
			if typeof(view[key])!=TYPE_FLOAT or !is_finite(view[key]) or view[key]<.0:return false
		if view.time>row.age+.001 or view.rise>1. or view.hint>1.:return false
		if view.has("entry"):
			if !(view.entry is PackedFloat32Array) or view.entry.size()>256:return false
			for value in view.entry:
				if !is_finite(value) or value<.0 or value>1.:return false
	return true

func snapshot():
	# Preserve the exact last interpolated human pose. The kinematic state
	# remains separate from this optional visual layer.
	var turns=[]
	for i in LIMBS:turns.append(rig.get_bone_pose_rotation(bones[i]))
	var display={"base":node.global_transform,"rotations":turns,"time":pose_clock,"rise":prior_blend,"hint":hint_gain}
	if !entry.is_empty():display.entry=entry.duplicate()
	var row={"id":actor.id,"ref":ref_root,"pose":original.duplicate(),"points":points.duplicate(),"past":past.duplicate(),"before":before.duplicate(),"wet":wet,"wet_age":wet_age,"age":age,"blend":blend,"getup":timeleft,"report":report,"takeoff":takeoff,"age_offset":age_offset,"display":display}
	if loose_at>=.0:row.loose=loose_at
	return row
func restore(data):
	points=data.points.duplicate()
	past=data.past.duplicate()
	before=data.before.duplicate()
	wet=data.wet
	wet_age=data.wet_age
	age=data.age
	age_offset=data.get("age_offset",.0)
	loose_at=data.get("loose",-1.)
	takeoff=data.get("takeoff",takeoff)
	prior_blend=data.blend
	timeleft=data.getup
	blend=data.blend
	report=data.report
	if !data.has("display"):
		render(1.)
		return
	var view=data.display
	pose_clock=view.time
	prior_blend=view.rise
	hint_gain=view.hint
	if view.has("entry") and view.entry.size()==media.size():
		entry=view.entry.duplicate()
		visibility(view.time)
	node.global_transform=view.base
	if !neutral:actor.body.set_instance_shader_parameter("fall_visibility",hint_gain)
	for j in LIMBS.size():rig.set_bone_pose_rotation(bones[LIMBS[j]],view.rotations[j])
	rig.force_update_all_bone_transforms()
