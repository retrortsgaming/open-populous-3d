extends RefCounted

# A watch is a collection of normal, cancellable attack-move routes.
# Their endpoints and shared ignition tick are authoritative. The fire,
# view and arm gestures can all be rebuilt without a new save section.
const SEAT=.39
const MIN_BANK=.24
const TAIL=.88
# The ring as wide as one and a third adults. Seats, warmth, light and the
# place you click are rules and stay where they were.
const RING=.73
const FLAME=.83
var g
var w
var circles={}
var ashes=[]
var gestures={}
var planted={}
var forest={}
var mapped=false
var hearth
var starts=0
var quenched=0
# Fires that burn without a guard, position -> tick they were lit. The
# mission that owns them fills this from its saved marks.
var kept={}

func _init(game):
	g=game
	w=g.world

func available(u):
	var inc=g.get_incantation(u.team) if g.has_method("get_incantation") else g.incantation
	return (g.mp_active or !u.team) and u.role!="echo" and !u.transport and !u.get("egress") and g.combat.usable(u) and u.stun<=.0 and !(u.hero and inc and inc.active())

func anchor(p):
	for at in circles:
		if at.distance_squared_to(p)<.33:return at
	return p

func nearby(p):
	# Keep references to props, so clearing a tree immediately opens its
	# ground. Build the small index only on first placement, never at boot.
	if !mapped:
		mapped=true
		for o in w.props:
			if o.small:continue
			var cell=Vector2i((o.p/6.).floor())
			if !forest.has(cell):forest[cell]=[]
			forest[cell].append(o)
	var result=[]
	var center=Vector2i((p/6.).floor())
	for j in range(-1,2):
		for i in range(-1,2):
			var k=center+Vector2i(i,j)
			if !forest.has(k):continue
			for o in forest[k]:
				if !o.get("cleared",false) and o.p.distance_squared_to(p)<42.25:result.append(o)
	# The village rails are scenery, so neither the navigation grid nor
	# occupied building footprints describe them. Read the live panels
	# here, including added rails and excluding those already destroyed.
	for detail in g.climate.woods:
		if !detail.get("cleared",false) and detail.p.distance_squared_to(p)<42.25:result.append(detail)
	return result

func clear(p,r,bush,origin=null):
	if g.omens and g.omens.reserved(p,r):return false
	for b in w.occupied:
		if b[0].distance_squared_to(p)<(b[1]+r)*(b[1]+r):return false
	for lamp in g.climate.lamps:
		if lamp.p.distance_squared_to(p)<(r+.4)*(r+.4):return false
	for a in g.gates:
		if a.p.distance_squared_to(p)<(r+1.23)*(r+1.23):return false
	for o in bush:
		if o.has("angle") and o.has("node"):
			if o.kind=="stockade":
				var length0=clampf(o.scale*1.38,.36,1.56)
				var edge=Vector2.from_angle(-o.angle)*length0
				var near_end=o.p-edge
				var far_end=o.p+edge
				if Geometry2D.get_closest_point_to_segment(p,near_end,far_end).distance_squared_to(p)<(r+.09)*(r+.09):return false
				if origin!=null and Geometry2D.segment_intersects_segment(origin,p,near_end,far_end)!=null:return false
			elif o.p.distance_squared_to(p)<(r+.3)*(r+.3):return false
			continue
		var pad=r+clampf(o.size*(.21 if o.kind in [w.oak,w.trees] else .49),.17,.92)
		if o.p.distance_squared_to(p)<pad*pad:return false
	return true

func metric(p):
	return Vector2(1./maxf(.44,cos(p.y/w.R)),1.)

func placement(p):
	if p==null:return "Choose a dry clearing."
	if absf(p.x)>w.span*.5-1.6 or absf(p.y)>w.latitude_cap-1.6 or g.basin.close(p):return "Choose an open spot on the island."
	if w.altitude(p)<MIN_BANK or g.rites.fires.soaked(p):return "Choose dry ground above the water."
	if !w.passable(p) or p.distance_squared_to(w.VENT)<16.:return "Choose a clear patch of ground."
	for at in circles:
		if at!=p and at.distance_squared_to(p)<11.56:return "Join the existing watch or move farther away."
	var h=w.altitude(p)
	if g.waypoints.grade(p,h,true)>.138:return "Find flatter ground for a fire."
	var scale0=metric(p)
	for k in 8:
		var q=p+Vector2.from_angle(k*TAU/8.)*scale0*.52
		var here=w.altitude(q)
		if !w.passable(q) or here<.15 or absf(here-h)>.19:return "Leave level ground around the fire."
	return ""

func eligible(p,first=false):
	var units=[]
	for u in g.chosen:
		if !available(u) or !w.reachable(u.p,p):continue
		units.append(u)
		if first:break
	return units

func reason(p)->String:
	if p==null or g.chosen.is_empty():return "Select people on land to keep watch."
	p=anchor(p)
	var why=placement(p)
	if why!="":return why
	var bush=nearby(p)
	if !clear(p,.76,bush):return "Leave space for fences, trees and buildings."
	var group=eligible(p,true)
	if group.is_empty():return "Select people who can walk here."
	if seats(p,group,bush,true).is_empty():return "Make room around the fire for a guard."
	return ""

func seats(p,group,bush,probe=false):
	var taken=[]
	for id in g.waypoints.owners:
		var other=g.by_id(id)
		if other and other.chain.has("fire") and other not in group:taken.append(other.chain.actual)
	var result=[]
	var scale0=metric(p)
	var base=((group.front().p-p)/scale0).angle()
	for layer in 4:
		var radius=1.27+.88*layer
		var n=mini(9+6*layer,group.size()-result.size())
		if n<=0:break
		for j in n:
			var angle=base+(j+.5*layer)*TAU/n
			for shift in [.0,.18,-.18,.39,-.39,.69,-.69,1.31,-1.31,2.25,-2.25,PI]:
				var slot=p+Vector2.from_angle(angle+shift/radius)*radius*scale0
				if absf(slot.x)>w.span*.5 or absf(slot.y)>w.latitude_cap or !w.passable(slot):continue
				var good=true
				for b in taken:
					if ((slot-b)/scale0).length_squared()<.61:
						good=false
						break
				if !good or !clear(slot,.23,bush,p):continue
				var h=w.altitude(slot)
				if h<.15 or absf(h-w.altitude(p))>.27*radius or g.waypoints.grade(slot,h,true)>.36:continue
				if !g.waypoints.same_bank(p,slot):continue
				result.append(slot)
				if probe:return result
				taken.append(slot)
				break
	return result

func post(p):
	var why=reason(p)
	if why!="":
		g.reject(why)
		return false
	p=anchor(p)
	var group=eligible(p)
	var positions=seats(p,group,nearby(p))
	var lit=circles[p].lit if circles.has(p) else -1
	var assigned=0
	for slot in positions:
		var choice=0
		var best=INF
		for j in group.size():
			var dist=group[j].p.distance_squared_to(slot)
			if dist<best:
				choice=j
				best=dist
		var u=group.pop_at(choice)
		if !g.waypoints.sentry(u,p,slot,lit):continue
		assigned+=1
	if !assigned:
		g.reject("No clear path to this watch.")
		return false
	sync(false)
	g.clickmark=p
	g.marking=1.25
	g.mixbus.pick("move")
	g.inform("Keeping watch   /   %d of %d   /   Backspace to leave"%[assigned,g.chosen.size()],2.65)
	return true

func idle(u,a):
	return !a.waiting and !u.auto_chase and !u.foe and !u.moving and u.delay<=.0 and u.cast<=.0 and u.index>=u.route.size() and u.p.distance_squared_to(a.actual)<=SEAT*SEAT and available(u)

func sync(advance):
	for z in circles.values():z.members.clear()
	for p in kept:
		if !circles.has(p):circles[p]={"p":p,"token":-9000000-(roundi(p.x*64.)+8192)*8193-roundi(p.y*64.),"lit":kept[p],"members":[],"view":null,"revision":-1}
	for id in g.waypoints.owners:
		var u=g.by_id(id)
		if !u or !u.chain.has("fire"):continue
		var a=u.chain
		var p=a.fire
		if !circles.has(p):
			var token=-9000000-(roundi(p.x*64.)+8192)*8193-roundi(p.y*64.)
			circles[p]={"p":p,"token":token,"lit":a.lit,"members":[],"view":null,"revision":-1}
		var z=circles[p]
		z.members.append(u)
		if z.lit<0 and a.lit>=0:z.lit=a.lit
	for z in circles.values():
		if z.members.is_empty() and !kept.has(z.p):
			retire(z,false)
			continue
		if !advance:continue
		var wet=w.altitude(z.p)<.145 or g.rites.fires.soaked(z.p)
		if wet or !w.passable(z.p):
			kept.erase(z.p)
			for u in z.members:
				g.waypoints.cancel(u)
				if !u.auto_chase:
					u.index=0
					u.route=PackedVector2Array()
					u.order=false
					u.goal=u.p
					u.anchor=u.p
			retire(z,wet)
			continue
		if z.lit<0:
			for u in z.members:
				if !idle(u,u.chain):continue
				z.lit=g.tick_count
				starts+=1
				g.mixbus.circle_start(z.p,z.token)
				for member in z.members:member.chain.lit=z.lit
				break
		# Remember only settled guards, before this tick's crowd pass. This
		# scratch data is never read across a tick boundary or serialized.
		if z.lit>=0:
			for u in z.members:
				if idle(u,u.chain):planted[u.id]=u.p
		if z.lit>=0 and (g.tick_count-z.lit)%7==0 and g.state=="play" and g.distance<49. and g.centre.distance_squared_to(z.p)<1100.:
			g.mixbus.follow("bonfire",z.p,.83,z.token)

func retire(z,wet):
	circles.erase(z.p)
	if z.lit<0:return
	if wet:
		quenched+=1
		g.rites.fires.extinguish_at(z.p,z.token)
	if z.view!=null:
		z.left=g.tick_count
		z.wet=wet
		z.members.clear()
		ashes.append(z)

func step():
	if !planted.is_empty():planted.clear()
	if !circles.is_empty():sync(true)
	for i in range(ashes.size()-1,-1,-1):
		if g.tick_count-ashes[i].left>=36:
			ashes[i].view.node.queue_free()
			ashes.remove_at(i)

func rebuild():
	planted.clear()
	for z in circles.values()+ashes:
		if z.view:z.view.node.queue_free()
	circles.clear()
	ashes.clear()
	for driver in gestures.values():
		if is_instance_valid(driver):
			driver.active=false
			driver.queue_free()
	gestures.clear()
	sync(false)
	render(.0)

# A passing ally can nudge a planted guard, but should not push them
# outside their post and retrigger a walk order every few ticks. Only
# limit outward separation on this step. Never pull someone across a
# gap or override a hostile push, attack, landing or changed terrain.
func hold_ground(u):
	var before=planted.get(u.id)
	if before==null or before==u.p or !g.combat.in_step:return
	var seat=u.chain.actual
	var give=maxf(.143,before.distance_to(seat))
	var offset=u.p-seat
	if offset.length_squared()<=give*give:return
	if before.distance_squared_to(u.p)>.0225 or !w.passable(before):return
	for actor in g.units:
		if actor.team!=u.team and !actor.ship and !actor.garrison and before.distance_squared_to(actor.p)<.49:return
	var limit=seat+offset.normalized()*give
	if w.passable(limit):u.p=limit

func pose(u,dt):
	if !u.chain.has("fire"):return
	if !idle(u,u.chain):return
	hold_ground(u)
	var inward=(u.chain.fire-u.p)/metric(u.p)
	var scan=.19*sin(g.elapsed*1.03+u.id*7.7)
	u.yaw=rotate_toward(u.yaw,PI*.5-inward.angle()+scan,dt*4.4)

# The imported mesh has a soil-level origin and a single embedded material.
# Share it across watches. Only the stones and logs tilt with the ground.
func hearth_mesh():
	if hearth:return hearth
	var scene=g.asset("hearthring")
	var part=scene if scene is MeshInstance3D else scene.find_children("*","MeshInstance3D",true,false)[0]
	hearth=part.mesh
	var material=part.get_active_material(0)
	if material!=hearth.surface_get_material(0):hearth.surface_set_material(0,material)
	scene.free()
	return hearth

func make_view(z):
	var node=Node3D.new()
	node.name="GuardHearth"
	g.climate.add_child(node)
	var pit=MeshInstance3D.new()
	pit.mesh=hearth_mesh()
	pit.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(pit)
	var fire=g.climate.cloud(3,19,node,1.15)
	var motes=g.climate.cloud(5,13,node,1.18)
	var plume=g.climate.cloud(4,3,node,1.)
	var halo=g.fx.flame(node,Color("ff8735"),1.94*FLAME,1.97*FLAME,.40)
	var light=g.fx.radiance(node,Color("ff943f"),3.73,.56,.0,1.45)
	light.light_specular=.28
	halo.position.y=.29
	fire.position.y=.115
	motes.position.y=.09
	plume.position.y=.16
	z.view={"node":node,"pit":pit,"fire":fire,"motes":motes,"plume":plume,"halo":halo,"light":light}
	fit(z)

func fit(z):
	var p=z.p
	var v=z.view
	var dx=w.altitude(p+Vector2(.38,0))-w.altitude(p-Vector2(.38,0))
	var dz=w.altitude(p+Vector2(0,.38))-w.altitude(p-Vector2(0,.38))
	var normal=Vector3(-dx*metric(p).x,.76,-dz).normalized()
	v.node.transform=Transform3D(w.frame(p),w.spot(p,.004))
	v.pit.basis=Basis(Quaternion(Vector3.UP,normal)).scaled(Vector3.ONE*RING)
	z.revision=w.revision

func show(z,now):
	var near=(1.-smoothstep(41.,60.,g.distance))*(1.-smoothstep(20.,34.,z.p.distance_to(g.centre)))
	var age=now-z.lit*.025
	var tail=now-z.left*.025 if z.has("left") else .0
	if near<.001 or tail>=TAIL:
		if z.view:z.view.node.visible=false
		return
	if !z.view:make_view(z)
	if z.revision!=w.revision or !w.edits.is_empty():fit(z)
	var v=z.view
	v.node.visible=true
	var wet=z.get("wet",false)
	var sparks=near*smoothstep(.04,.56,age)*(1.-smoothstep(.0,.115 if wet else .46,tail))
	var foundation=near*smoothstep(.0,.33,age)*(1.-smoothstep(.24,TAIL,tail))
	var f=maxf(.001,sparks)
	v.pit.position.y=-.24*(1.-foundation)
	# A scene lets a fire die by its power. Its last flame stays one you can see.
	var low=clampf(float(z.get("power",1.)),.0,1.)
	var held=1. if low<.03 or low>.4 else .52/maxf(.05,smoothstep(-.04,.5,low))
	v.fire.scale=Vector3.ONE*f*1.21*maxf(1.,held)
	v.motes.scale=Vector3.ONE*f*1.02
	v.halo.scale=Vector3(1.94*FLAME,1.97*FLAME,1.)*f
	var vapor=near*smoothstep(.0,.46,age)*(1.-smoothstep(.23,TAIL,tail))
	v.plume.visible=vapor>.003
	v.plume.set_instance_shader_parameter("density",vapor*(1.12 if wet else .78))
	v.plume.set_instance_shader_parameter("steam",smoothstep(.0,.12,tail) if wet else .0)
	var t=now*8.46+float(z.token%97)
	v.light.light_energy=g.fx.test_gain*sparks*(2.54+.218*sin(t)+.171*cos(1.76*t)+.087*sin(3.49*t))
	v.light.position.x=.054*sin(t*.71)
	v.light.position.y=.51+.037*sin(t)

func render(dt):
	if circles.is_empty() and ashes.is_empty() and gestures.is_empty():return
	var now=g.tick_count*.025+(g.final_t if g.state in ["won","lost"] else minf(.025,g.step_bank))
	for z in circles.values():
		if z.lit<0:continue
		show(z,now)
		if g.state!="play" or g.distance>18. or z.p.distance_squared_to(g.centre)>262.:continue
		var settled=0
		for u in z.members:
			if !u.chain.has("fire") or !idle(u,u.chain):continue
			if !gestures.has(u.id):
				var rigs=u.model.find_children("*","Skeleton3D",true,false)
				if rigs.is_empty():continue
				var driver=WarmHands.new()
				driver.bind(rigs[0],u)
				gestures[u.id]=driver
			var watcher=gestures[u.id]
			watcher.wanted=true
			# Leave the lookout, bow and staff hands free. Keep a stable
			# mix of kneeling and standing for each settled watch.
			if u.attack_style=="guardian" and !u.hero and u.role=="guardian":
				watcher.pray=settled%2==0 and z.members.size()>1
				settled+=1
				if watcher.pray:watcher.ground(w,u,metric(u.p))
	for z in ashes:show(z,now)
	for id in gestures.keys():
		var driver=gestures[id]
		if !is_instance_valid(driver):
			gestures.erase(id)
			continue
		driver.update(now,dt,g.state=="play")
		if !driver.active:
			driver.queue_free()
			gestures.erase(id)

# The animation modifier bows the spine and folds both legs in rig space.
# The actor stays at their real sentry position and can respond to danger.
class WarmHands:
	extends SkeletonModifier3D

	var wanted=false
	var blend=.0
	var t=.0
	var phase=.0
	var owner_u
	var axes:Basis
	var chest=-1
	var limbs=[]
	var legs=[]
	var pelvis=-1
	var head=-1
	var pray=false
	var settled_for=.0
	var fold=.0
	var grade=Vector2.ZERO

	func ground(world,u,metric0):
		var face=Vector2(sin(u.yaw),cos(u.yaw))
		var width=face.orthogonal()
		var base=world.altitude(u.p)
		# Pitch and roll at the scale of this guard's bent knee.
		grade.x=clampf((world.altitude(u.p+face*metric0*.106)-base)/.106,-.31,.31)
		grade.y=clampf((world.altitude(u.p+width*metric0*.075)-base)/.075,-.31,.31)

	func bind(rig,u,both=false):
		owner_u=u
		phase=fposmod(float(u.id)*2.39996323,TAU)
		chest=rig.find_bone("mixamorig_Spine1")
		pelvis=rig.find_bone("mixamorig_Hips")
		head=rig.find_bone("mixamorig_Head")
		axes=rig.global_basis.orthonormalized().transposed()*u.node.global_basis.orthonormalized()
		for side in ["Left","Right"]:
			var name0="mixamorig_"+side
			var leg=[]
			for joint in ["UpLeg","Leg","Foot","ToeBase"]:
				leg.append(rig.find_bone(name0+joint))
			if -1 not in leg:legs.append(leg)
			var arm=rig.find_bone(name0+"Arm")
			var elbow=rig.find_bone(name0+"ForeArm")
			var hand=rig.find_bone(name0+"Hand")
			if arm<0 or elbow<0 or hand<0:continue
			if (side=="Left" and u.attack_style=="archer") or (side=="Right" and u.role=="hand" and !both):continue
			var out=axes.x
			if rig.get_bone_global_pose(arm).origin.dot(out)<.0:out=-out
			limbs.append([arm,elbow,hand,out])
		active=false
		rig.add_child(self)

	func update(now,dt,playing):
		t=now
		var can=playing and owner_u.hp>0 and !owner_u.ship and !owner_u.garrison and !owner_u.ragdoll and owner_u.air<=.0 and owner_u.drown<=.0
		blend=move_toward(blend,1. if wanted else .0,(2.17 if wanted else 7.)*dt) if can else .0
		if wanted and dt<=.0 and can:blend=1.
		var ready=wanted and pray and can and legs.size()==2 and pelvis>=0
		settled_for=settled_for+dt if ready else .0
		var kneel=ready and settled_for>.28+phase*.102
		fold=move_toward(fold,1. if kneel else .0,dt*(1.12 if kneel else (5.8 if !wanted else 1.64))) if can else .0
		if dt<=.0 and ready:
			settled_for=2.
			fold=1.
		active=blend>.0001 or fold>.0001
		wanted=false

	func adjust(rig:Skeleton3D,bone,delta:Quaternion,level:float):
		var p=rig.get_bone_parent(bone)
		if p<0:return
		var ref=rig.get_bone_global_pose(p).basis.orthonormalized().get_rotation_quaternion()
		var base=rig.get_bone_pose_rotation(bone)
		rig.set_bone_pose_rotation(bone,base.slerp((ref.inverse()*delta*ref*base).normalized(),level))

	func lift(rig:Skeleton3D,bone,tip,goal,level):
		var current=rig.get_bone_global_pose(tip).origin-rig.get_bone_global_pose(bone).origin
		if current.length_squared()>.00001:adjust(rig,bone,Quaternion(current.normalized(),goal.normalized()),level)

	func kneel_down(rig:Skeleton3D,amount:float,nod:float):
		# Kneecaps finish just over the surface and shins fold back with
		# toes tucked under. Use the existing limb lengths on both sides.
		var hips=rig.get_bone_global_pose(pelvis).origin
		var height=.538+.204*grade.x+.018*nod
		var shift=axes.y*(height-hips.dot(axes.y))-axes.z*(.166+.024*nod)-axes.x*hips.dot(axes.x)*.83
		var parent=rig.get_bone_parent(pelvis)
		if parent>=0:shift=rig.get_bone_global_pose(parent).basis.inverse()*shift
		rig.set_bone_pose_position(pelvis,rig.get_bone_pose_position(pelvis)+shift*amount)
		for j in 2:
			var leg=legs[j]
			var side=1. if j==0 else -1.
			var root=rig.get_bone_global_pose(leg[0]).origin
			var thigh=root.distance_to(rig.get_bone_global_pose(leg[1]).origin)
			var low=.096+.13*grade.x+.176*side*grade.y
			var down=clampf((root.dot(axes.y)-low)/maxf(thigh,.01),.31,.96)
			var front=sqrt(maxf(.0,1.-down*down-.018))
			lift(rig,leg[0],leg[1],axes.z*front-axes.y*down+axes.x*.134*side,amount)
			lift(rig,leg[1],leg[2],-axes.z+axes.y*(.31-grade.x)+axes.x*.057*side,amount)
			lift(rig,leg[2],leg[3],-axes.y-axes.z*.37+axes.x*.094*side,amount)
		if head>=0:adjust(rig,head,Quaternion(axes.x,.196+.13*nod),amount)

	func _process_modification_with_delta(_dt:float):
		if !active:return
		var rig=get_skeleton()
		if !rig:return
		var beat=sin(t*3.37+phase)
		var sway=sin(t*1.68+phase)
		var cheer=smoothstep(.527,.975,cos(t*.744+phase*1.271))
		var warmth=smoothstep(.02,.84,sin(t*.83+phase*2.7))*(1.-cheer)
		var strength=smoothstep(.0,1.,blend)
		var prayer=smoothstep(.0,1.,fold)
		var nod=.5-.5*cos(t*1.48+phase)
		if prayer>.0001:
			kneel_down(rig,prayer,nod)
			cheer*=1.-prayer
			warmth*=1.-prayer
		if chest>=0:
			var bow=Quaternion(axes.x,.034+.078*warmth-.075*cheer+.033*beat)
			adjust(rig,chest,bow*Quaternion(axes.z,sway*(.063+.031*cheer)),strength*(1.-prayer))
			if prayer>.0:adjust(rig,chest,Quaternion(axes.x,.223+.154*nod),prayer)
		for limb in limbs:
			var out=limb[3]
			var rise=cheer*(.72+.28*beat)
			var level=strength*(.22+.61*warmth+.71*cheer)
			var upper=out*(.22+.33*rise)+axes.z*(.33+.24*warmth)+axes.y*(-.86+1.54*rise)
			var lower=axes.z*(.86+.11*warmth)+axes.y*(.24+.17*beat+.84*rise)-out*.16
			if prayer>.0:
				# Draw the elbows in, palms held together near the chin.
				upper=upper.lerp(axes.z*(.48+.109*nod)-axes.y*.83-out*.216,prayer)
				lower=lower.lerp(axes.z*(.24+.19*nod)+axes.y*.77-out*.46,prayer)
				level=lerpf(level,1.,prayer)
			lift(rig,limb[0],limb[1],upper,level)
			lift(rig,limb[1],limb[2],lower,level)
