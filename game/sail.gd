extends RefCounted

var fleet
var g
var w
var gear
var frames={}
var foam       # wake and seam of every skiff
const NearField=preload("res://near_field.gd")
const Foam=preload("res://boat_wake.gd")
const Sailcloth=preload("res://sailcloth.gd")
const SAIL_SCALE=Vector3(1.94,1.71,2.50)
const AIR_SCALE=Vector3(2.08,1.91,2.08)
func _init(system):
	fleet=system
	g=fleet.g
	w=g.world
	gear=g.craft
	foam=Foam.new(g)
func prepare():
	if gear.meshes.has("gangway"):return
	# A boarding bridge in unit length and an axe-cut stern rudder.
	gear.start("gangway")
	for j in 5:
		var x=(j-2.)*.074
		gear.stick(Vector3(x,0.,0.),Vector3(x,.0,1.),.043,gear.LIGHT if j%2 else gear.WOOD,.043,5)
	for fraction in [.14,.78]:
		gear.stick(Vector3(-.2,.027,fraction),Vector3(.2,.027,fraction),.031,gear.BIND)
	gear.done("gangway")
	gear.start("blade_oar")
	gear.stick(Vector3(.0,.0,.0),Vector3(-.49,-.41,.0),.024,gear.WOOD)
	for i in 4:
		gear.stick(Vector3(-.305,-.245,(i-1.5)*.032),Vector3(-.52,-.419,(i-1.5)*.056),.033,gear.LIGHT,.025)
	gear.done("blade_oar")
	for side in 4:
		var dye=[Color("3488f1"),Color("df4022"),Color("35ad5a"),Color("eeb02c")][side]
		gear.start("jack"+str(side))
		gear.stick(Vector3.ZERO,Vector3(0,.62,0),.016,gear.DARK)
		gear.stick(Vector3(0,.61,0),Vector3(0,.694,0),.039,gear.BIND,.009)
		gear.face(Vector3(0,.57,0),Vector3(-.43,.44,.03),Vector3(0,.32,0),dye)
		gear.face(Vector3(.0,.57,0),Vector3(-.41,.448,.025),Vector3(-.35,.517,.01),gear.LINEN)
		gear.face(Vector3(-.08,.532,.007),Vector3(-.25,.44,.023),Vector3(-.08,.38,.008),gear.BONE)
		gear.done("jack"+str(side))
# The three seats of the skiff model: their middle and their top, at full size.
const BENCH=[Vector3(-.76,.206,.0),Vector3(.15,.193,.0),Vector3(.97,.21,.0)]
func hull_visual(c,parent):
	prepare()
	var art=g.climate.draw_asset("air" if c.air else "skiff",c.p,1.,c.get("heading",c.get("angle",.0)),c.team,.0 if c.air else .098)
	var body=Node3D.new()
	parent.add_child(body)
	art.reparent(body,false)
	art.transform=Transform3D(Basis.IDENTITY.scaled(AIR_SCALE if c.air else SAIL_SCALE),Vector3.ZERO)
	var flag=gear.spawn(body,"jack"+str(c.team),Vector3(.32,.43,.0) if c.air else Vector3(-1.60,.40,.0))
	var view={"node":body,"sheet":art.get_child(0),"flag":flag,"rudder":null,"ramp":null}
	if !c.air:
		view.rudder=gear.spawn(body,"blade_oar",Vector3(-1.39,.31,-.02))
	return view

func restore_wreck(b):
	# A save during a capsize must keep the same banner, bench planks and
	# rudder. Only the detached gangway and the wake have retired.
	var v=hull_visual(b,g.board)
	v.node.transform=b.pose
	v.flag.rotation.y=b.get("flag",.0)
	if !b.air:
		v.rudder.rotation.y=b.get("rudder",.0)
		Sailcloth.show(v.sheet,1.-b.get("reef",.0))
	return v.node

func create(c,fade=false):
	var view=hull_visual(c,fleet)
	var body=view.node
	if !c.air:
		view.ramp=gear.spawn(fleet,"gangway")
		view.ramp.visible=false
	var dims=AIR_SCALE if c.air else SAIL_SCALE
	view.lens=NearField.new(body,c.air,dims.x,dims.y,fade)
	if view.ramp:view.lens.components.append(view.ramp)
	frames[c.id]=view
	display(c)
# The rules move a boat 40 times a second, now and then two steps in one picture or
# none. She is drawn a little later than they have her, at her place between two of
# those steps, so she goes on evenly in every picture. live off: exactly where they
# have her.
func behind()->float:
	return ceilf(g.settings.speed)+2. if g.evening else 1.

func between(c,v,live:bool)->Dictionary:
	var now={"tick":g.tick_count,"p":c.p,"heading":c.heading,"alt":c.alt,"bank":c.bank,"velocity":c.velocity}
	var past:Array=v.get("past",[])
	v.past=past
	if !live or !past.is_empty() and (g.tick_count<past[-1].tick or g.tick_count-past[-1].tick>16 or past[-1].p.distance_squared_to(c.p)>4.):past.clear()
	if !past.is_empty() and past[-1].tick==g.tick_count:past[-1]=now
	else:past.append(now)
	var at:float=g.tick_count+g.step_bank*40.-behind()
	while past.size()>2 and past[1].tick<=at:past.pop_front()
	var a=past[0]
	var b=past[mini(1,past.size()-1)]
	var k=clampf((at-a.tick)/maxf(b.tick-a.tick,1.),.0,1.)
	var out={"heading":a.heading+angle_difference(a.heading,b.heading)*k}
	for key in ["p","alt","bank","velocity"]:out[key]=lerp(a[key],b[key],k)
	v.shown=out.p
	return out

# Where the picture has her: for a lens that follows.
func place(c)->Vector2:
	return frames[c.id].get("shown",c.p) if frames.has(c.id) else c.p

func display(c,live=false):
	var v=frames[c.id]
	var node=v.node
	var clock=g.elapsed+(g.step_bank-behind()*.025 if live else .0)
	var riding=clock*1.67+c.id*1.36
	if fleet.slips and fleet.slips.live.has(c.id):
		fleet.slips.show(c,v,riding)
		return
	if c.air and c.has("raise"):
		fleet.raising.show(c,v,riding)
		return
	var pose=between(c,v,live)
	var normal=w.up(pose.p)
	var basis=w.frame(pose.p).rotated(normal,pose.heading)
	var vertical=pose.alt
	if c.air:
		basis=basis.rotated(basis.x,sin(riding*.73)*.033+pose.bank*.28)
		basis=basis.rotated(basis.z,.025*cos(riding*.6)-.024*pose.velocity)
		vertical+=sin(riding*.87)*(.075 if c.dock==null else .024)
	else:
		var wave=g.water.hull(pose.p,basis,SAIL_SCALE.x,clock,live)
		basis=wave.basis.rotated(wave.basis.x,sin(riding*1.23)*.016-pose.bank*.19)
		basis=basis.rotated(basis.z,.009*cos(riding*1.63)+.007*pose.velocity)
		vertical+=wave.origin.length()-w.R-maxf(.0,w.altitude(pose.p))+sin(riding*1.86)*.007
		v.rudder.rotation.y=pose.bank*1.56+.04*sin(riding*.74)
	node.transform=Transform3D(basis,normal*(w.R+vertical))
	v.flag.rotation.y=.118*sin(riding*1.68)
	if !c.air:
		# The rules are done with it in half a second. A sail takes longer to come down
		# and to go up: the picture follows them at its own pace.
		var open0=1.-smoothstep(.0,1.,c.reef)
		var gone:float=clock-v.get("sail_clock",-INF)
		v.sail_clock=clock
		v.open=move_toward(v.open,open0,gone*(.62 if v.open<.4 else 1.)) if v.has("open") and gone>=.0 and gone<1. else open0
		Sailcloth.show(v.sheet,v.open)
		v.ramp.visible=c.hatch>.006 and c.dock!=null and c.dock.distance_to(c.p)>.56
		if v.ramp.visible:
			var land=w.spot(c.dock,.045)
			var start=rail(c,node.transform,land,.0)-basis.y*.037
			var z=land-start
			var right=normal.cross(z.normalized()).normalized()
			if right!=Vector3.ZERO:
				var up=z.normalized().cross(right)
				v.ramp.transform=Transform3D(Basis(right,up,z*smoothstep(.0,1.,c.hatch)),start)
	for id in c.passengers:
		var u=g.by_id(id)
		if u==null:continue
		var i=u.ferry_slot
		var seat
		if c.air:
			seat=fleet.Basket.seat(i,g.tribes.led(c.team) and fleet.Basket.shooter(u))
		else:
			seat=BENCH[i>>1]+Vector3(.0,-.006,.164 if i%2 else -.164)
		var home=node.transform*seat
		var ready=basis.rotated(basis.y,PI*.5+(.105 if i%2 else -.105))
		if u.ride>=1.:
			# An archer in a balloon of ours turns to the mark, see basket.gd.
			# The Navigator turns to her spell in either craft, see fleet.gd.
			if u.hero or (g.tribes.led(c.team) and fleet.Basket.shooter(u)):ready=basis.rotated(basis.y,u.yaw-pose.heading)
			u.node.transform=Transform3D(ready,home)
			continue
		# Rig and body stay live. The first step reaches the foot of the
		# gangway, then the heel lifts over the side and settles on the bench.
		var P=u.ride_from
		var foot=u.ride_enter
		var edge=rail(c,node.transform,foot,i)
		var pos=home
		var heading=ready
		var t=u.ride
		var clear=normal*(.075 if !c.air else .055)
		var arrive=.23 if !c.air else .206
		var reach=.64 if !c.air else .58
		var final_step=smoothstep(reach,1.,t)
		var stride=walk_curve(clampf(t/maxf(.001,arrive),.0,1.))
		if t<arrive:
			pos=P.lerp(foot,stride)+normal*.021*sin(stride*PI)
		elif t<reach:
			# Step over the wicker lip, or stride up the plank.
			var j=walk_curve((t-arrive)/(reach-arrive))
			pos=foot.lerp(edge,j)+normal*(.052 if !c.air else .156)*sin(j*PI)
		else:
			pos=edge.lerp(home,final_step)+clear*sin(final_step*PI)
		var approach=turn(P,foot,normal,u.ride_start)
		var stride_dir=turn(foot,edge,normal,approach)
		var step_dir=turn(edge,home,normal,stride_dir)
		var a=u.ride_start.slerp(approach,smoothstep(.0,arrive*.93,t))
		a=a.slerp(stride_dir,smoothstep(.042,arrive+.175,t))
		a=a.slerp(step_dir,smoothstep(reach-.17,reach+.153,t))
		heading=a.slerp(ready,smoothstep(reach-.041,.992,t))
		u.node.transform=Transform3D(heading,pos)

func walk_curve(t):
	# A short acceleration and braking section leaves most of the
	# boarding stride at a constant, believable pace.
	return lerpf(t,t*t*(3.-2.*t),.43)
func turn(a,b,normal,neutral):
	var ahead=(b-a).slide(normal)
	if ahead.length_squared()<.001:return neutral
	ahead=ahead.normalized()
	return Basis(normal.cross(ahead).normalized(),normal,ahead)
func rail(c,t,foot,i):
	if c.air:
		var course=(foot-t.origin).slide(t.basis.y).normalized()
		if course.length_squared()<.3:course=t.basis.x*(1. if i%2 else -1.)
		return t.origin+course*.377+t.basis.y*.566
	return t.origin+t.basis.y*.281+(foot-t.origin).slide(t.basis.y).normalized()*.317
func start_crossing(c,u):
	# The way aboard takes as long as it is. Between two steps the picture has
	# people elsewhere on every PC, so a shared match measures from their place.
	if g.shared:u.node.transform=Transform3D(w.frame(u.p).rotated(w.up(u.p),u.yaw),w.spot(u.p,.012))
	var vehicle=frames[c.id].node.transform
	var normal=vehicle.basis.y
	u.ride_start=u.node.basis.orthonormalized()
	u.ride_from=u.node.position
	var dock=w.spot(c.dock,.099)
	if c.air:
		var step=(u.ride_from-vehicle.origin).slide(normal)
		if step.length_squared()<.003:step=vehicle.basis.x*(-1. if u.ferry_slot%2==0 else 1.)
		dock=vehicle.origin+step.normalized()*.603-normal*.041
	u.ride_enter=dock
	var mount=rail(c,vehicle,dock,u.ferry_slot)
	var s=u.ride_from.distance_to(dock)+dock.distance_to(mount)
	u.ride_span=clampf(.78+.53*s,1.13,2.38)
	u.ride_air=c.air
	u.ride=0.
	frames[c.id].lens.rider(u)
	u.anim.play("Running",.14,.91)
func start_landing(c,u,escape):
	frames[c.id].lens.leaves(u,fleet)
	var vehicle=frames[c.id].node.transform
	var normal=w.up(u.p)
	var finish=w.spot(u.p,.012)
	var rail_pos=rail(c,vehicle,finish,u.ferry_slot)
	u.ride_air=c.air
	u.ride_from=u.node.position
	u.ride_start=u.node.basis.orthonormalized()
	u.ride_way=rail_pos
	u.ride_escape=escape
	u.ride_span=clampf(.77+.49*rail_pos.distance_to(finish),1.13,2.15) if !escape else clampf(.65+.16*finish.distance_to(u.ride_from),.68,1.42)
	u.debark=u.ride_span
	u.ride_turn=turn(u.ride_from,rail_pos,normal,u.ride_start)
	u.ride_out=turn(rail_pos,finish,normal,u.ride_turn)
	var e=w.frame(u.p)
	u.yaw=atan2(e.x.dot(u.ride_out.z),e.z.dot(u.ride_out.z))
	u.stun=u.ride_span+(.6 if escape else .0)
	u.anim.play("Running",.27,.85)
	u.ride=0.
func land_step(u,dt):
	u.debark=maxf(0.,u.debark-dt)
	var t=clampf(1.-u.debark/u.ride_span,0.,1.)
	var normal=w.up(u.p)
	var finish=w.spot(u.p,.012)
	var origin=g.bodies.landing_origin(u,t)
	var facing=u.ride_start.slerp(u.ride_turn,smoothstep(.0,.32,t))
	facing=facing.slerp(u.ride_out,smoothstep(.243,.59,t))
	u.node.transform=Transform3D(facing,origin)
	if u.debark<=0.:
		u.node.transform=Transform3D(w.frame(u.p).rotated(normal,u.yaw),finish)
		if u.index>=u.route.size():u.anim.play("idle",.19,.74)
func resume():
	for c in fleet.items:
		if !frames.has(c.id):create(c)
		for id in c.passengers:
			var u=g.by_id(id)
			if u==null:continue
			costume(u,true,true)
			frames[c.id].lens.rider(u)
			# save_match.movie has already restored the ride clip and its
			# phase. A fixed seat threshold would override walkers partway
			# along a long gangplank. Continue with the recorded pose.
		display(c)
	for u in g.units:
		if !u.ship and u.debark>0.:land_step(u,.0)
func render(dt=.0):
	if fleet.slips:fleet.slips.draw(dt)
	if fleet.raising:fleet.raising.draw()
	foam.tick()
	for c in fleet.items:
		display(c,dt>.0 and g.state=="play")
		if !c.air:
			var L=fleet.slips.live.get(c.id) if fleet.slips else null
			var v=frames[c.id]
			var speed=c.velocity if c.phase=="moving" else .0
			if L:speed=fleet.slips.pace(L)
			foam.run(c.id,v.node.transform,speed,L!=null and L.mode!="come",clampf(maxf(v.lens.shown,v.lens.intro),.0,1.),dt)
		if c.has("raise"):continue
		# A boat that sails in finished shows itself far out, like any other.
		if fleet.slips and fleet.slips.live.has(c.id) and fleet.slips.live[c.id].mode!="come":continue
		var lens=frames[c.id].lens
		lens.step(g,dt,fleet.is_picked(c))
	foam.draw()

func wreck(c):
	if !frames.has(c.id):return
	var v=frames[c.id]
	v.lens.detach()
	frames.erase(c.id)
	if v.ramp:
		if v.ramp.visible:
			var fall=fleet.create_tween()
			fall.tween_property(v.ramp,"transparency",1.,.28)
			fall.tween_callback(v.ramp.queue_free)
		else:v.ramp.queue_free()
	g.water.sink(c.p,c.heading,1.15 if c.air else 1.26,c.air,c.team,v.node,-1,v.lens.shown,smoothstep(.0,1.,c.reef),v.flag.rotation.y,v.rudder.rotation.y if v.rudder else .0)

# The imported mesh is shared but a seated passenger must not inherit the
# terrain-occlusion helper. Reuse one seated material per uniform.
func tool_fade(alpha,u,aboard):
	# A dismounted or falling actor may have handed its gear to the
	# physics rig while the old boarding animation is still running.
	if u.ragdoll or u.hp<=.0 or bool(u.ship)!=aboard:return
	if is_instance_valid(u.grip):u.grip.transparency=alpha

func costume(u,aboard,instant=false):
	u.body.material_override=g.combat.uniform_material(u,aboard)
	if u.has("grip") and is_instance_valid(u.grip):
		if u.grip.get("carried")!=null:
			u.grip.carried=aboard
		elif u.grip is MeshInstance3D:
			u.grip.visible=true
			if instant:u.grip.transparency=1. if aboard else 0.
			else:
				var tw=u.grip.create_tween()
				tw.tween_method(tool_fade.bind(u,aboard),u.grip.transparency,1. if aboard else .0,.28).set_trans(Tween.TRANS_SINE)
static func sit(u):
	var lib=u.anim.get_animation_library("")
	if !lib.has_animation("aboard"):
		var rig=u.model.find_children("*","Skeleton3D")[0]
		var leg=rig.get_meta("leg",1.)
		var clip=lib.get_animation("idle").duplicate()
		# Rotate thighs in the world-forward plane, then bring shins
		# back underneath. The pelvis rests on the board. Feet stay
		# below the seat and the spine retains the original breathing.
		for j in clip.get_track_count():
			var path=clip.track_get_path(j)
			if !path.get_subname_count():continue
			var raw=String(path.get_subname(0))
			var label=raw.trim_prefix("mixamorig_")
			var bone=rig.find_bone(raw)
			if bone<0:continue
			var mode=clip.track_get_type(j)
			if label=="Hips" and mode==Animation.TYPE_POSITION_3D:
				for k in clip.track_get_key_count(j):
					var p=clip.track_get_key_value(j,k)
					p.y=leg*(.136+.11*(p.y/leg-1.+clip.get_meta("sole_drop",.0)))
					clip.track_set_key_value(j,k,p)
			elif mode==Animation.TYPE_ROTATION_3D:
				var turn=.0
				if label.ends_with("UpLeg"):turn=-1.396
				elif label.ends_with("Leg"):turn=1.38
				elif label.ends_with("ForeArm"):turn=-.51
				elif label.ends_with("Arm"):turn=-.28
				elif label=="Spine":turn=.1
				else:continue
				var parent=rig.get_bone_parent(bone)
				var axis=(rig.get_bone_global_rest(parent).basis.orthonormalized().inverse()*Vector3.RIGHT).normalized()
				for k in clip.track_get_key_count(j):
					var q=clip.track_get_key_value(j,k)
					clip.track_set_key_value(j,k,(Quaternion(axis,turn)*q).normalized())
		lib.add_animation("aboard",clip)
	if u.anim.current_animation!="aboard":u.anim.play("aboard",.32,.68)
