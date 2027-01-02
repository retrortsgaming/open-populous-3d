extends Node3D
# Gameplay impulses use the fixed .025 s simulation. A visible body follows
# the *same* trajectory and carries its twist and momentum into contact.
# Cosmetic animation and debris never consume strategic random numbers.
const Rag=preload("res://ragdoll.gd")
const Rise=preload("res://unit_rise.gd")
const Lay=preload("res://unit_fall.gd")
const Timber=preload("res://timberfall.gd")
const Debris=preload("res://debris.gd")
const SINK_SECONDS=.875
const GRAVITY=14.75
var g
var w
var falls=[]
var shells=[]
var jolts={}
var incoming=null
var breaks=[]
var active={}
var fragments
var timber
var counters={"strikes":0,"rebounds":0,"deaths":0,"ground":0,"splash":0,"drowning":0,"saved":0,"fallen":0,"arena":0,"first":0}
var tree_map={}
var index_ready=false
func _init(game):
	g=game
	w=g.world
	fragments=Debris.new(g)
	add_child(fragments)
	timber=Timber.new(g,fragments)
	add_child(timber)
	index_trees()
func prime(u):
	u.ragdoll=false
	u.fallen=false
	u.hang=.0
	u.drown=.0
	u.loft=.0
	u.air_y=.0
	u.fall_speed=.0
	u.fall_gravity=GRAVITY
	u.flight_height=.0
	u.last_impact=""
	u.resume_order=false

func stop_action(u):
	u.moving=false
	u.speed=.0
	u.delay=.0
	u.target=-1
	u.cast=.0
	if u.has("attack_anim"):u.attack_anim=""
	if u.has("action_type"):u.action_type=""
	if u.has("debark"):u.debark=.0
	if u.has("swing"):u.swing=.0
	if u.has("bow"):u.bow=.0
	if u.has("transport") and u.transport and g.fleet:g.fleet.release(u)
	if u.has("task") and !u.task.is_empty() and g.village:
		# A body thrown off its path gives up this route. A surviving
		# carrier still owns the job queued after its current delivery.
		g.village.clear_job(u,u.hp>.0 and u.task=="return" and u.cargo>0)
	if u.hero and g.tribes.here(u.team) and g.armed!="" and g.A.ACTIONS[g.armed].kind=="spell":g.cancel_target()

# The gear of a front fighter never changes, so its meshes are listed once.
func worn(u,b)->Array:
	if !u.has("front") or !u.front is int or u.hero:return u.node.find_children("*","MeshInstance3D",true,false)
	var kept=u.node.get_meta("worn") if u.node.has_meta("worn") else null
	if kept==null or !is_instance_valid(kept[1]) or kept[1].get_parent()==null or kept[2]!=u.model:
		var found=u.model.find_children("*","Skeleton3D",true,false)
		if found.is_empty():return u.node.find_children("*","MeshInstance3D",true,false)
		kept=[u.node.find_children("*","MeshInstance3D",true,false),found[0],u.model]
		u.node.set_meta("worn",kept)
	b.rig=kept[1]
	# The list can hold a guest: a healing shimmer hangs on the same node for a
	# second and is freed. Touching it at the next fall crashed the game.
	for i in range(kept[0].size()-1,-1,-1):
		if !is_instance_valid(kept[0][i]):kept[0].remove_at(i)
	return kept[0].duplicate()

func _start(u,kick:Vector3,spin:Vector3,sinking=false,arena=false,neutral=false):
	if !arena and !neutral and g.get("crowd"):
		var light=_drop(u,kick,spin,sinking)
		if light:return light
		g.crowd.wake(u,true)
	var b=Rag.new() if arena or neutral else Rise.new()
	# The mask can belong to a ship, lookout or obstructing hill. Move
	# its current opacity to the body before capturing the initial pose.
	if !neutral and !arena and g.sight and g.sight.has_method("handoff"):
		b.media=worn(u,b)
		g.sight.handoff(u.node,b.media)
	if !arena and !neutral and u.get("egress") and g.get("rally"):g.rally.cancel(u,true)
	if !arena and !neutral:
		b.variation_seed=g.map_seed
		if !u.ragdoll and u.model.has_meta("hit_pose"):
			u.model.get_meta("hit_pose").yield_to_fall()
	if !b.setup(u,w,kick,spin,sinking,arena):
		push_error("Missing human rig for impact")
		return null
	falls.append(b)
	if u.get("grip") and u.grip.get("lay_down")!=null:u.grip.lay_down=true
	if arena:return b
	if neutral:
		b.neutral=true
		b.hint_gain=.0
		b.corpse=true
		b.lifetime=3.74+.61*absf(sin(u.id*4.49))
		return b
	active[u.id]=b
	u.ragdoll=true
	u.fallen=true
	# Dry, living units continue to read behind palms while midair.
	# Drowning and death fade their occlusion hints in the shader.
	var cloth=g.combat.uniform_material(u)
	var was_seated=u.body.material_override!=cloth
	u.body.material_override=cloth
	var prior=u.body.get_instance_shader_parameter("fall_visibility")
	b.hint_gain=.0 if was_seated else clampf(prior,.0,1.) if prior!=null else 1.
	u.body.set_instance_shader_parameter("fall_visibility",b.hint_gain)
	return b

# A soldier of the instanced crowd falls inside it: no rig to wake, no meshes
# to look up, nothing added to the tree. Null sends everybody else the long way.
func _drop(u,kick:Vector3,spin:Vector3,sinking:bool):
	var again:bool=g.crowd.fallen.has(u.id)
	var row=g.crowd.fall(u)
	if !row:return null
	var b=Lay.new()
	if !b.open(u,row,w,g.crowd,again):
		g.crowd.bury(row)
		return null
	b.variation_seed=g.map_seed
	if row.driver and is_instance_valid(row.driver):row.driver.quiet()
	b.setup(u,w,kick,spin,sinking)
	row.body=b
	falls.append(b)
	active[u.id]=b
	u.ragdoll=true
	u.fallen=true
	if again:b.hint_gain=row.hint
	b.show_hint()
	return b

# Hand a body of the crowd to a real rig in the pose now on screen: for the
# end of a match, a scene, or anything else that needs its skeleton.
func thaw(b):
	var u=b.actor
	var i=falls.find(b)
	if b.dropped or i<0 or !is_instance_valid(u.node) or !is_instance_valid(u.model):
		g.crowd.bury(b.seat)
		return
	var data=b.snapshot()
	var mine:bool=active.get(u.id)==b
	var opacity:float=b.seat.veil
	b.dropped=true
	g.crowd.bury(b.seat,true)
	var rig=u.model.find_children("*","Skeleton3D",true,false)[0]
	u.node.global_transform=data.ref
	for j in rig.get_bone_count():rig.set_bone_pose(j,data.pose[j])
	var o=_start(u,Vector3.ZERO,Vector3.ZERO,data.wet)
	if !o:return
	falls.pop_back()
	falls[i]=o
	o.restore(data)
	for key in ["corpse","lifetime","final_water","asleep","asleep_ticks","touched","impact","advanced","grip","turned","tow"]:o.set(key,b.get(key))
	o.dirty=true
	if opacity>.0:
		for m in o.media:
			if is_instance_valid(m):m.transparency=opacity
	if !mine:active.erase(u.id)

func burst(u,p,power,loft,duration,source):
	var offset:Vector2=target_point(u)-p
	var d=offset.length()
	var axis=offset/d if d>.055 else Vector2.from_angle(2.4*u.id+g.elapsed)
	return launch(u,axis*power*clampf(1.09-.13*d,.59,1.04),loft,duration,source)
# During unloading u.p reserves the berth. Sample the passenger along
# the saved crossing at this tick, using the current map elevation.
# They are valid before drawing, between fixed steps and just after load.
func landing_origin(u,t:float)->Vector3:
	var normal=w.up(u.p)
	if u.ride_escape:
		return u.ride_from.lerp(w.spot(u.p,.012),g.fleet.art.walk_curve(t))+normal*sin(t*PI)*.36
	var peak=.396 if u.ride_air else .44
	if t<peak:
		var j=smoothstep(.04,peak,t)
		return u.ride_from.lerp(u.ride_way,j)+normal*sin(j*PI)*.093
	var k=g.fleet.art.walk_curve((t-peak)/(1.-peak))
	return u.ride_way.lerp(w.spot(u.p,.012),k)+normal*sin(k*PI)*(.122 if u.ride_air else .051)

func target_point(u)->Vector2:
	if u.get("debark",.0)<=.0:return u.p
	var t=clampf(1.-u.debark/u.ride_span,.0,1.)
	return w.coords(landing_origin(u,t))

# Height over the same ground point. Wards and non-launching spells can
# resolve a contact without interrupting an ongoing landing.
func target_height(u,p:Vector2)->float:
	if u.get("debark",.0)<=.0:return u.get("flight_height",.0)
	var t=clampf(1.-u.debark/u.ride_span,.0,1.)
	return maxf(.0,landing_origin(u,t).length()-w.R-maxf(.0,w.altitude(p)))

func disembarking(u):
	# Derive interruption at the current simulation tick. The last visible
	# frame can precede this step, or a headless match may never draw one.
	if u.get("debark",.0)<=.0:return false
	g.fleet.art.land_step(u,.0)
	var pos=u.node.position
	u.p=w.coords(pos)
	u.flight_height=maxf(.0,pos.length()-w.R-maxf(.0,w.altitude(u.p)))
	return true
func cast_off(u,craft):
	# A stricken skiff spills each row over its own gunwale. Sending
	# passengers through the centre would pass them through the sail.
	var frame:Basis=w.frame(craft.p)
	var deck=frame.rotated(frame.y,craft.heading)
	var offset:Vector3=u.ride_from-w.spot(craft.p)
	var along=offset.dot(deck.x)
	var flank=offset.dot(deck.z)
	if absf(flank)<.025:flank=-.03 if u.id%2 else .03
	var sea=Vector2(clampf(along*.79,-.67,.67),signf(flank))
	if craft.air:sea=Vector2(along,flank)
	var outward=sea.normalized().rotated(-craft.heading)
	var speed=1.79+.33*minf(1.,absf(along))
	outward.x/=maxf(.42,cos(craft.p.y/w.R))
	var span=.512+.045*along
	if !launch(u,outward*speed,.516+.081*along,span,"wreck"):return false
	# Passengers stayed hidden behind sails while seated. Keep the same
	# occlusion until they have cleared the vessel on their side.
	active[u.id].hint_gain=.0
	active[u.id].masked_exit=!active[u.id].entry.is_empty()
	u.body.set_instance_shader_parameter("fall_visibility",.0)
	return true

func launch(u,velocity:Vector2,loft=1.27,duration=.64,source="spell")->bool:
	if u.hp<=0 or u.ship or u.role=="echo" or u.drown>.02:return false
	# Protection does not leave a passenger standing on thin air once
	# the tower, balloon or boat supporting them has fallen away.
	if u.ward and source not in ["tower","wreck"]:return false
	if u.get("garrison",0):return false
	var was_air=u.air>0.
	var physical=disembarking(u)
	stop_action(u)
	if !_send(u,velocity,loft,duration,was_air or physical):return false
	u.stun=maxf(u.stun,u.hang+.92)
	u.resume_order=u.index<u.route.size()
	u.last_impact=source
	return true

# Somebody carried through the air is let go: they keep the speed of the flight
# and come down turning over, forward along it.
func let_go(u,speed:Vector2,rise=.0):
	u.gust=speed
	u.fall_speed=rise
	u.fall_gravity=11.
	u.air=1.
	var b=active.get(u.id)
	if b==null:return
	var axis=w.frame(u.p)
	var along=axis.x*speed.x+axis.z*speed.y
	var dir=along.normalized() if speed.length_squared()>.01 else axis.x
	b.cut_loose(along+axis.y*rise,axis.y.cross(dir)*(6.1+.9*sin(u.id*1.7))+dir*(1.9*sin(u.id*2.4))+axis.y*(1.3*cos(u.id*3.1)))

func toss_neutral(proxy,velocity:Vector2,loft=1.27,duration=.64)->bool:
	# A fatal release inherits the same skeleton, animation and cloth.
	# Settlers are never entered into the unit registry or a checkpoint.
	var o=proxy.node
	if !is_instance_valid(o) or o.is_queued_for_deletion():return false
	if !o.visible or o.position.length_squared()<400.:
		var frame=w.frame(proxy.p).rotated(w.up(proxy.p),proxy.yaw)
		o.transform=Transform3D(frame.scaled_local(Vector3.ONE*.299),w.spot(proxy.p,.012))
	proxy.hp=.0
	proxy.flight_height=.0
	if !_send(proxy,velocity,loft,duration,false,true):return false
	counters.deaths+=1
	return true

func _send(u,velocity:Vector2,loft,duration,aloft:bool,neutral=false)->bool:
	var axis=w.frame(u.p)
	var speed=velocity.limit_length(15.)
	var dir:Vector3=(axis.x*speed.x+axis.z*speed.y).normalized()
	var amp=clampf(loft,.065,4.7)
	var hang=clampf(duration,.22,2.1)
	var spin_scale=clampf(4.85+.9*speed.length(),5.3,12.4)
	var spin=axis.y.cross(dir)*spin_scale+axis.y*(2.34*sin(u.id*2.36+g.elapsed))+.81*dir
	var kick=dir*speed.length()+axis.y*(4.*amp/hang)
	var b=active.get(u.id) if !neutral else null
	if b!=null:
		if b.blend>.0:
			# A second hit during recovery starts from what was just drawn.
			b.dropped=true
			active.erase(u.id)
			b=null
		else:b.release(kick,spin)
	if b==null:b=_start(u,kick,spin,false,false,neutral)
	if b==null:return false
	b.wet=false
	u.gust=speed
	u.hang=hang
	u.air=hang
	u.loft=amp
	u.air_y=maxf(.0,w.altitude(u.p))+(u.flight_height if aloft else .0)
	u.fall_speed=4.*amp/hang
	u.fall_gravity=8.*amp/(hang*hang)
	counters.strikes+=1
	return true

# Leave four metres around each pole and five centimetres at the map
# seam. Both campaign and standard worlds use half-metre walking cells.
static func edge_normal(p:Vector2,span:int)->Vector2:
	if absf(p.y)>=span*.25-4.:return Vector2(0.,-signf(p.y))
	if absf(p.x)>=span*.5-.05:return Vector2(-signf(p.x),0.)
	return Vector2.ZERO

# Navigation reserves circles on a half-metre walking grid. Use the
# obstacle's own radial normal for a glancing blow, rather than bouncing
# off axis-aligned stair steps. A shallow beach cell is not a wall.
func barrier(u,p:Vector2)->Vector2:
	var inward=edge_normal(p,w.span)
	if inward!=Vector2.ZERO:return inward
	var h=w.altitude(p)
	if h>.126 and !w.passable(p):
		var cell=(p*2.).round()*.5
		for site in w.occupied:
			if cell.distance_to(site[0])>=site[1]:continue
			var radial:Vector2=u.p-site[0]
			if radial.dot(u.gust)>=.0:
				# A collapsing site can release its own occupant. Allow
				# them to leave a footprint they already stand inside.
				if ((u.p*2.).round()*.5).distance_to(site[0])<site[1]:continue
				radial=u.p-cell
			if radial.dot(u.gust)<.0:return radial.normalized()
			return -u.gust.normalized()
	if h-u.air_y>.46 and h>w.altitude(u.p)+.16:
		var x=Vector2(.14,.0)
		var y=Vector2(.0,.14)
		var slope=Vector2(w.altitude(p-x)-w.altitude(p+x),w.altitude(p-y)-w.altitude(p+y))
		return slope.normalized() if slope.dot(u.gust)<-.001 else -u.gust.normalized()
	return Vector2.ZERO

func _advance(u,dt:float,body=null):
	var next:Vector2=u.p+u.gust*dt
	var wall=barrier(u,next)
	if wall!=Vector2.ZERO:
		var arrive=.0
		var stop=1.
		for i in 4:
			var probe=(arrive+stop)*.5
			if barrier(u,u.p.lerp(next,probe))==Vector2.ZERO:arrive=probe
			else:stop=probe
		u.p=u.p.lerp(next,arrive)
		var was:Vector2=u.gust
		var into=maxf(.0,-was.dot(wall))
		u.gust=(was+wall*into)*.86+wall*(.31*into)
		var away:Vector2=u.p+u.gust*((1.-arrive)*dt)
		if barrier(u,away)==Vector2.ZERO:u.p=away
		if body!=null:body.deflect(u.gust-was)
		if into>1.68:
			counters.rebounds+=1
			g.mixbus.spot("landbody",u.p,clampf(into*.043,.128,.362),.27,u.id)
	else:u.p=next
	u.gust*=exp(-.65*dt)
	u.air_y+=dt*(u.fall_speed-.5*u.fall_gravity*dt)
	u.fall_speed-=u.fall_gravity*dt
	u.flight_height=maxf(.0,u.air_y-maxf(.0,w.altitude(u.p)))
	var left=u.air-dt
	if u.flight_height<=.001 and u.fall_speed<=.0:
		u.air=.0
		u.flight_height=.0
		u.gust=Vector2.ZERO
		if u.hp>0:
			u.stun=maxf(u.stun,.9)
			if u.resume_order or u.index<u.route.size():u.rev=-1
			u.resume_order=false
	else:u.air=maxf(.001,left)
func flying(u,dt):
	if u.air<=.0:return false
	var body=active.get(u.id)
	_advance(u,dt,body)
	if body:body.advanced=true
	if u.air<=.0:
		if submerged(u,dt):return true
		if !u.ragdoll:g.place_unit(u)
	return true

func soaked(p:Vector2,h:float=NAN)->bool:
	if is_nan(h):h=w.altitude(p)
	return h<-.135 or (h<-.016 and !w.passable(p))
func splash(p,large=false):
	counters.splash+=1
	g.mixbus.spot("splash",p,.45 if large else .36,.27)
	fragments.spray(p,1.24 if large else .69)
func _immersion(u,neutral=false):
	var axis=w.frame(u.p)
	var heel=Vector2.from_angle(2.396*u.id+u.yaw)
	var curl=axis.x*heel.x+axis.z*heel.y
	var turn=1.+.26*sin(u.id*2.1)
	return _start(u,axis.y*.167+curl*.21,axis.y.cross(curl)*4.64*turn+axis.y*heel.x,true,false,neutral)

func sink_neutral(proxy,ticks=0)->bool:
	var o=proxy.node
	if !is_instance_valid(o) or o.is_queued_for_deletion():return false
	var frame=w.frame(proxy.p).rotated(w.up(proxy.p),proxy.yaw)
	o.transform=Transform3D(frame.scaled_local(Vector3.ONE*.299),w.spot(proxy.p,.012))
	proxy.hp=.0
	proxy.air=.0
	proxy.flight_height=.0
	var b=_immersion(proxy,true)
	if b==null:return false
	b.report=true
	b.struggling=true
	b.lifetime=56.*.025-.00001
	# A restored camp knows the number of immersion ticks already played.
	# Advance only this solver. No new splash or gameplay event on reload.
	var count=clampi(ticks,0,55)
	for i in count:
		var t=g.elapsed-.025*(count-i-1)
		b.simulate(.025,false,g.water.level(proxy.p,t) if g.water else .0)
	if count>0:b.render(1.)
	counters.deaths+=1
	return true

func submerged(u,dt,h:float=NAN):
	if u.ship or u.air>0. or u.get("garrison",0):return false
	if is_nan(h):h=w.altitude(u.p)
	var wet=soaked(u.p,h)
	if u.drown<=.0 and !wet:return false
	if !wet and h>.054:
		if u.drown>0.:
			u.drown=.0
			counters.saved+=1
			var rag=active.get(u.id)
			if rag:rag.wet=false;rag.timeleft=.79
		return false
	if u.drown<=.0:
		if u.role=="echo":g.fade_echo(u);return true
		stop_action(u)
		u.order=false
		u.route=PackedVector2Array()
		u.index=0
		u.last_impact="water"
		var b=active.get(u.id)
		if b==null:b=_immersion(u)
		if b:b.wet=true;b.report=true;b.blend=.0
		splash(u.p,u.hero)
	u.drown+=dt
	u.stun=maxf(u.stun,1.)
	if u.drown>=SINK_SECONDS:
		counters.drowning+=1
		g.mixbus.spot("under",u.p,.29,.64,u.id)
		g.hurt(u,maxf(1000.,u.hp+1.),true)
	return true

# Use the same incoming direction as a non-lethal hit. The feet carry
# some running momentum while the shoulders tip away from the contact.
# This changes only the corpse. The unit has left the match roster.
func struck_down(u,velocity:Vector2,cause:String,rising=false):
	var frame=w.frame(u.p)
	var heading=frame.rotated(frame.y,u.yaw)
	var side=sin(u.id*2.455+g.elapsed)
	var kick=heading.z*(.74*u.speed-.39)+frame.y*.39+heading.x*side*.41
	var spin=heading.x*(-4.4+.88*side)+heading.z*side*3.1+heading.y*(2.*side)
	if velocity.length_squared()>.0001:
		var dir=(frame.x*velocity.x*cos(u.p.y/w.R)+frame.z*velocity.y).normalized()
		var pitch=frame.y.cross(dir)
		var mass=(.84 if u.hero else .9 if u.get("cargo",0)>0 else 1.)
		var drive=.94
		var torque=5.38
		match cause:
			"punch":drive=.78;torque=5.88
			"arrow":drive=.91;torque=4.97
			"volley","flare":drive=1.18;torque=6.01
			"shock","quake","meteor":drive=1.39;torque=6.56
		kick=(dir*(drive+.08*side)+pitch*(.14*side)+frame.y*(.31*drive))*mass
		kick+=heading.z*clampf(.27*u.speed,.0,.293)
		spin=(pitch*(torque-.61*side)+dir*side*2.01+frame.y*side*1.78)*mass
	elif rising:
		kick=frame.y*.34
		spin=frame.x*4.82
	return _start(u,kick,spin,soaked(u.p) and u.node.global_position.length()<w.R+.061)

func kill(u,velocity=Vector2.ZERO,cause="impact"):
	if disembarking(u):u.debark=.0
	var b=active.get(u.id)
	if b!=null and b.grip!=null:let_go(u,b.tow)
	counters.deaths+=1
	# A shoulder-slung bow stays slung. An archer cannot reach back to
	# unstrap it in mid-fall after a fatal blow on a ladder.
	if u.get("grip") and u.grip.get("fallen")!=null:u.grip.fallen=true
	if b==null:b=struck_down(u,velocity,cause)
	if b==null:
		retire(u.node)
		return
	if b.wet and !b.report:
		b.report=true
		splash(u.p,u.hero)
	active.erase(u.id)
	b.corpse=true
	b.lifetime=b.age+3.74+.61*absf(sin(u.id*4.49))
	# The wolf that killed him is not through with him yet.
	if cause=="bite":b.lifetime+=1.5
	if b.blend>0.:
		b.dropped=true
		b=struck_down(u,velocity,cause,true)
		active.erase(u.id)
		if b:b.corpse=true

# --- teeth in somebody who lies there -------------------------------------------
# Only what is seen: the rules know where the person is, never how the body lies.
const HOLDS=[3,6,1,9,12,10,13]
func fallen_body(id):
	var b=active.get(id)
	if b and !b.dropped:return b
	for i in range(falls.size()-1,-1,-1):
		b=falls[i]
		if !b.dropped and !b.neutral and !b.viewer and b.actor.id==id:return b
	return null

# [joint, place]: a shoulder, the breast or a leg, whichever is nearest to `from`. A
# joint already held is kept.
func lying(id,from:Vector3,joint=-1):
	var b=fallen_body(id)
	if !b or b.wet or b.points.size()<15:return null
	if joint<0:
		var best=INF
		for k in HOLDS:
			var d=b.points[k].distance_squared_to(from)
			if d<best:
				best=d
				joint=k
	var at:Vector3=b.before[joint].lerp(b.points[joint],clampf(g.step_bank/.025,.0,1.))
	return [joint,at+at.normalized()*.03]

# Drag it by that joint, a little every tick.
func haul(id,goal:Vector3,joint:int):
	var b=fallen_body(id)
	if !b or b.wet or joint<0 or joint>=b.points.size():return
	b.asleep=false
	b.asleep_ticks=0
	var way=(goal-b.points[joint]).limit_length(.02)
	b.points[joint]+=way
	b.points[0]+=way*.45
	b.dirty=true

# A bite makes the limb jerk.
func worry(id,from:Vector3,speed:Vector3):
	var b=fallen_body(id)
	var hold=lying(id,from) if b else null
	if hold==null:return
	b.asleep=false
	b.asleep_ticks=0
	b.past[hold[0]]-=speed*b.STEP
	b.past[1]-=speed*(.4*b.STEP)

func knock(u,velocity=Vector2.ZERO,cause="arrow"):
	# A dismissed arena fighter reuses its node on re-entry. Keep the node
	# visible until the collapse and fade are over. Never remove the rig.
	var axis=w.frame(u.p)
	if u.o.position.length()<20. or !g.basin.active:
		u.o.transform=Transform3D(axis.rotated(axis.y,-PI*.5-u.dir.angle()).scaled(Vector3.ONE*.39),w.spot(u.p,.012))
	var force=(axis.x*u.dir.x+axis.z*u.dir.y)
	var push=.67
	var loft=.72
	var turn=5.56
	if velocity.length_squared()>.0001:
		force=(axis.x*velocity.x*cos(u.p.y/w.R)+axis.z*velocity.y).normalized()
		match cause:
			"shock","skyfire","meteor","quake":
				push=1.88
				loft=2.57
				turn=8.67
			"wave","tsunami","gale","gust":
				push=2.17
				loft=2.36
				turn=7.63
			"punch":push=.72;loft=.38;turn=5.88
			"volley","flare":push=1.08;loft=.63;turn=6.01
			_:push=.92;loft=.47;turn=5.12
	var b=_start(u,force*push+axis.y*loft,axis.y.cross(force)*turn+axis.y*sin(u.phase),false,true)
	if b==null:return
	b.corpse=true
	b.lifetime=3.63
	counters.arena+=1
	if g.basin.active:g.mixbus.spot("fallen",u.p,.26,.56,u.o.get_instance_id())

func step(dt):
	if !falls.is_empty():
		var many=falls.size()>18
		var result=g.state in ["won","lost"]
		for i in range(falls.size()-1,-1,-1):
			var b=falls[i]
			# Recovery interrupted by a second launch replaces the actor's
			# solver. A kill after combat movement can transfer ownership too.
			# Neither handoff should consume an extra tick in the air.
			if b.dropped:
				falls.remove_at(i)
				continue
			if (b.corpse or result) and !b.viewer and !b.advanced and b.actor.air>.0:_advance(b.actor,dt,b)
			b.advanced=false
			# The result camera keeps moving after commands and combat stop.
			# Finish an existing immersion, or an airborne landing in water,
			# without inflicting more damage or changing the frozen score.
			if result and !b.viewer and !b.corpse and !b.final_water and b.actor.air<=.0:
				if b.wet or soaked(b.actor.p):
					if !b.wet:
						b.report=true
						splash(b.actor.p,b.actor.hero)
					b.wet=true
					b.final_water=true
					b.blend=.0
			# Nobody carries on after the last moment of a match.
			if result and b.grip!=null:let_go(b.actor,b.tow)
			var far=b.points[0].distance_squared_to(g.cam.position)>2200.
			var waterline=g.water.level(w.coords(b.points[0]),g.elapsed) if b.wet else .0
			b.simulate(dt,many or far,waterline)
			if b.wet and !(b is Lay) and !b.dropped and !far:w.mirrors.below.wader(w,b.actor.model)
			if b.dropped:
				if !b.corpse and active.get(b.actor.id)==b:active.erase(b.actor.id)
				falls.remove_at(i)
				continue
			if !b.report and b.touched>0:
				if b.wet:
					b.report=true
					splash(w.coords(b.points[0]))
				elif b.impact>1.47 and b.age>.07:
					b.report=true
					counters.ground+=1
					if !far and g.mixbus.has_method("follow"):
						g.mixbus.spot("landbody",w.coords(b.points[0]),clampf(b.impact*.081,.17,.42),.235,b.node.get_instance_id())
	if !breaks.is_empty():breaks.clear()
	if !jolts.is_empty():settle(dt)
	if !w.edits.is_empty():undercut(dt)
	# Finish the same gradual retirement before the 5.68s result freeze,
	# even for a balloon that reaches the beach well after the final hit.
	var remaining=5.28-g.final_t if g.state in ["won","lost"] else INF
	timber.step(dt,remaining)
	fragments.step(dt,remaining)
	for i in range(shells.size()-1,-1,-1):
		var s=shells[i]
		if !is_instance_valid(s.node):shells.remove_at(i);continue
		s.age+=dt
		var m=s.impact
		var t=clampf(s.age/m.life,.0,1.)
		var drive=t*t*(1.9-.9*t)
		var dip=drive*drive
		var tilt=m.angle*drive
		var motion=m.axis.rotated(s.normal,m.twist*drive)
		var turn=s.pose.basis.rotated(motion,tilt).rotated(s.normal,m.twist*drive*.31)
		var shift=(m.dir*drive*m.drift-s.normal*(drive*.35+dip*.65)*m.sink)*s.height
		s.node.transform=Transform3D(turn,s.pose.origin+shift)
		for j in s.parts.size():
			var piece=s.parts[j]
			if is_instance_valid(piece):piece.transparency=lerpf(s.occlusion[j],1.,smoothstep(.064,.982,t))
		if t>=1.:
			if s.reclaim:s.node.queue_free()
			else:s.node.hide()
			shells.remove_at(i)

func render():
	var alpha=clampf(g.step_bank/.025,.0,1.)
	var whirls=g.water.whirls() if g.water and !falls.is_empty() else []
	for b in falls:
		if b.neutral and is_instance_valid(b.node):b.node.visible=g.distance<70. and g.visible_at(b.actor.p)
		var ahead=null
		if b.wet and !whirls.is_empty():
			var at=b.before[0].lerp(b.points[0],alpha)
			for l in whirls:
				ahead=l.adrift(b.get_instance_id(),at)
				if ahead!=null:break
		if ahead!=null:
			# Only the picture goes round with the whirlpool. The solver gets its own points back.
			var was=[b.before,b.points]
			b.before=ahead*b.before
			b.points=ahead*b.points
			b.render(alpha,null)
			b.before=was[0]
			b.points=was[1]
			continue
		b.render(alpha,g.sight if b.masked_exit and g.distance<23.28 else null)
	timber.render(alpha)
	fragments.draw(alpha)

# This validator is also used while listing saves on the title screen.
# It cannot touch scene instances, the current map or a running match.
static func valid_snapshot(data,ids:Dictionary)->bool:
	if !(data is Dictionary):return false
	var rows=data.get("actors",[])
	if !(rows is Array) or rows.size()>ids.size():return false
	var seen={}
	for row in rows:
		if !(row is Dictionary) or typeof(row.get("id"))!=TYPE_INT:return false
		if seen.has(row.id) or !ids.has(row.id):return false
		var u=ids[row.id]
		if !(u is Dictionary) or u.get("ship",0) or u.get("role","")=="echo" or !u.get("ragdoll",true):return false
		if !Rag.valid_pose(row):return false
		var stand=row.get("display",{}).get("stand",.0)
		if typeof(stand)!=TYPE_FLOAT or !is_finite(stand) or stand<.0 or stand>1.:return false
		seen[row.id]=true
	for id in ids:
		if ids[id].get("ragdoll",false) and !seen.has(id):return false
	return true

# Camp identities stay outside the unit table. A short-lived struggle can
# be checkpointed by its negative actor ID with its exact displayed pose.
func neutral_snapshot()->Array:
	var rows=[]
	for b in falls:
		if !b.neutral or !b.struggling or b.dropped:continue
		var row=b.snapshot()
		var fade=PackedFloat32Array()
		for m in b.media:fade.append(m.transparency if is_instance_valid(m) else .0)
		row.display.opacity=fade
		rows.append(row)
	return rows

static func valid_neutral(rows,settlers)->bool:
	if !(rows is Array) or !(settlers is Array) or rows.size()>settlers.size():return false
	var pending={}
	for s in settlers:
		if !(s is Dictionary) or !s.has_all(["state","id","sink"]):return false
		if s.state!="sinking":continue
		if typeof(s.id)!=TYPE_INT or s.id<=0 or typeof(s.sink)!=TYPE_INT or s.sink<0 or s.sink>=56:return false
		pending[-s.id]=s.sink
	if pending.size()!=rows.size():return false
	for row in rows:
		if !(row is Dictionary) or typeof(row.get("id"))!=TYPE_INT or !pending.has(row.id):return false
		if !Rag.valid_pose(row) or !row.wet or !row.has("display") or !row.display.has("opacity"):return false
		if absf(row.wet_age-pending[row.id]*.025)>.0001 or absf(row.age-row.wet_age)>.0001:return false
		var fade=row.display.opacity
		if !(fade is PackedFloat32Array) or fade.size()>256:return false
		for v in fade:
			if !is_finite(v) or v<.0 or v>1.:return false
		pending.erase(row.id)
	return pending.is_empty()

func restore_neutral(rows)->int:
	if !g.omens or !valid_neutral(rows,g.omens.settlers):return 0
	var data={}
	for row in rows:data[row.id]=row
	var restored=0
	for i in falls.size():
		var b=falls[i]
		if !b.neutral or !b.struggling or b.dropped:continue
		var proxy=b.actor
		var row=data.get(proxy.id)
		if !row or row.pose.size()!=b.rig.get_bone_count():continue
		proxy.node.global_transform=row.ref
		for j in row.pose.size():b.rig.set_bone_pose(j,row.pose[j])
		var rig=Rag.new()
		if !rig.setup(proxy,w,Vector3.ZERO,Vector3.ZERO,true):continue
		rig.neutral=true
		rig.struggling=true
		rig.corpse=true
		rig.lifetime=b.lifetime
		rig.entry.clear()
		rig.restore(row)
		for j in mini(rig.media.size(),row.display.opacity.size()):
			if is_instance_valid(rig.media[j]):rig.media[j].transparency=row.display.opacity[j]
		rig.dirty=false
		b.dropped=true
		falls[i]=rig
		restored+=1
	return restored

func snapshot():
	var data=[]
	for b in active.values():
		if !b.dropped and !b.corpse:data.append(b.snapshot())
	return {"actors":data}
func restore(data):
	for one in data.get("actors",[]):
		var u=g.by_id(one.id)
		if !u or u.ship or u.hp<=0.:continue
		var rig=u.model.find_children("*","Skeleton3D",true,false)[0]
		if rig.get_bone_count()!=one.pose.size():continue
		u.node.global_transform=one.ref
		for j in rig.get_bone_count():rig.set_bone_pose(j,one.pose[j])
		var b=_start(u,Vector3.ZERO,Vector3.ZERO,one.wet)
		if b:b.restore(one)
	for u in g.units:
		if u.ragdoll and !active.has(u.id):u.ragdoll=false;u.fallen=false

func jolt(o,p:Vector2,amount:float,velocity=Vector2.ZERO,cause="impact"):
	if !is_instance_valid(o) or !(o is Node3D) or amount<=.0:return
	if cause in ["wave","tsunami","surf"] and g.shake:g.shake.hit("wash",p)
	var k=o.get_instance_id()
	var record=jolts.get(k)
	var m=Vector2i((p*100.).round())
	var id=hash([g.map_seed,m,cause,roundi(amount)])
	var strength=clampf(.42*sqrt(amount)+velocity.length()*.38,.7,7.5)
	var frame=w.frame(p)
	var dir=velocity.normalized() if !velocity.is_zero_approx() else Vector2.RIGHT.rotated(posmod(id,360)*.017453293)
	var axis=frame.x*dir.y-frame.z*dir.x
	if !record:
		record={"o":o,"rest":o.basis,"last":o.basis,"angle":Vector3.ZERO,"omega":Vector3.ZERO,"rate":16.+posmod(id,7),"drag":7.6+posmod(id,6)*.38}
		jolts[k]=record
	var impact=axis.rotated(frame.y,.01*(posmod(id,32)-16))*strength*.38
	record.omega=(record.omega+impact).limit_length(3.2)
func settle(dt):
	for key in jolts:
		var b=jolts[key]
		var o=b.o
		if !is_instance_valid(o) or o.is_queued_for_deletion():continue
		if !o.basis.is_equal_approx(b.last):
			# Preserve a construction or weather rescale done since the last tick.
			var changed=o.basis
			if changed.orthonormalized().is_equal_approx(b.last.orthonormalized()):
				# Updating Node3D.scale keeps its current tilt. Reapply the
				# new signed lengths to the original upright basis instead.
				changed=b.rest.orthonormalized().scaled_local(changed.get_scale())
			b.rest=changed
		b.omega-=(b.angle*b.rate*b.rate+b.omega*(2.*b.drag))*dt
		b.angle=(b.angle+b.omega*dt).limit_length(.103)
		if b.angle.length_squared()+b.omega.length_squared()*.002<.0000006:
			o.basis=b.rest
			b.o=null
			continue
		var length=b.angle.length()
		o.basis=b.rest.rotated(b.angle/length,length) if length>.000001 else b.rest
		b.last=o.basis
	for key in jolts.keys():
		var o=jolts[key].o
		if !is_instance_valid(o) or o.is_queued_for_deletion():jolts.erase(key)
func collapse_profile(p:Vector2,kind:String,velocity:Vector2,cause:String):
	var seed0=hash([g.map_seed,Vector2i((p*50.).round()),kind,Vector2i((velocity*12.).round()),cause])
	var rr=RandomNumberGenerator.new()
	rr.seed=seed0
	var frame=w.frame(p)
	var dir=velocity.normalized()
	if velocity.length_squared()<.001:
		dir=incoming.p.direction_to(p) if incoming else Vector2.ZERO
		if dir.length_squared()<.1:dir=Vector2.from_angle(rr.randf_range(.0,TAU))
	dir=dir.rotated(rr.randf_range(-.177,.177))
	var forward=frame.x*dir.x+frame.z*dir.y
	var tall=kind in ["tower","watch","lookout","lantern"]
	var stone=kind in ["spire","stone","shrine","totem","beacon","statue"]
	var wave=cause in ["wave","tsunami","surf"]
	var wind=cause in ["gale","tempest","tornado"]
	var quake=cause in ["quake","rift","volcano"]
	var shock=cause in ["meteor","skyfire","fireball","blast"]
	var heat=cause in ["fire","lava"] or shock
	var force=clampf(velocity.length()*.166,.0,1.)
	# Tall structures hinge at the foot before dropping. Ground shocks
	# lift the base, water carries upper timbers along the front and an
	# inward roof failure pulls the loose parts toward the fire.
	var duration=rr.randf_range(.29,.375) if tall else rr.randf_range(.222,.311)
	var lean=rr.randf_range(.362,.536) if tall else rr.randf_range(.154,.31)
	if stone:lean*=.64
	if wave or wind:lean+=force*.137
	if quake:lean*=.81
	if shock:duration*=.83
	var lift=1.28 if shock else 1.54 if wind else 1.21 if quake else .51 if wave else .71 if heat else .97
	var scatter=1.21 if shock else .78 if wind else .644 if wave else .81 if quake else .66 if heat else .93
	var sink=rr.randf_range(.748,.979) if !stone else rr.randf_range(.53,.72)
	return {"seed":seed0,"cover":.0,"p":p,"kind":kind,"life":duration,"angle":lean,"dir":forward,"axis":frame.y.cross(forward).normalized(),
		"drift":rr.randf_range(.027,.091)+force*.081,"twist":rr.randf_range(-.291,.291),"sink":sink,
		"wave":wave,"wind":wind,"quake":quake,"heat":heat,"shock":shock,"tall":tall,"stone":stone,
		"lift":lift*rr.randf_range(.88,1.15),"scatter":scatter*rr.randf_range(.84,1.16),"force":force}
func destroy(p,kind,scale0=1.,heading=.0,velocity=Vector2.ZERO,side=0,cause="impact",cover=.0):
	if kind in ["tree","oak"]:
		# The final log from a harvest is removed before the village shrinks
		# the lot. Capture its current shape while its trunk is still standing.
		for i in tree_map.get(Vector2i((p*.25).floor()),[]):
			var prop=w.props[i]
			if prop.p.distance_squared_to(p)>.0001:continue
			var size0=w.prop_factor(prop,w.altitude(prop.p))
			if size0>.115 and timber.begin(p,kind,size0,heading,velocity,"harvest",timber.from_prop(prop,i)):return
	elif kind not in ["skiff","airship","balloon","boat","air"]:
		if incoming:
			if cause=="impact":cause=incoming.cause
			if velocity.is_zero_approx():velocity=incoming.v
		var new_build=kind in ["house","lodge"] and scale0<.76
		var strength=lerpf(.18,1.,smoothstep(.0,.76,scale0)) if new_build else 1.
		if g.shake:g.shake.hit("collapse",p,strength,kind)
		if g.get("aftermath")!=null and w.altitude(p)>.059:
			g.aftermath.mark(p,"collapse",clampf(1.09*scale0,.23 if new_build else .77,1.67),velocity,.63*strength)
		var profile=collapse_profile(p,kind,velocity,cause)
		# Watchtowers retire before the site damage callback finishes,
		# while a village ordinarily removes its frame afterward.
		breaks.append(profile)
		for shell in shells:
			if shell.age<=.0 and shell.p.distance_squared_to(p)<.026:
				profile.cover=maxf(profile.cover,shell.impact.cover)
				profile.attached=true
				shell.impact=profile
		fragments.collapse(p,kind,scale0,heading,velocity,side,profile)
		return
	fragments.fracture(p,kind,scale0,heading,velocity,side,1,null,cover)
func retire(o,reclaim=true):
	# A building's intact shell slumps into the first rush of dust while the
	# beams already have momentum. No stretching of the original triangles.
	if !is_instance_valid(o):return
	jolts.erase(o.get_instance_id())
	var shade=g.sight.release_structure(o) if g.sight else .0
	var meshes=o.find_children("*","MeshInstance3D",true,false)
	if o is MeshInstance3D:meshes.append(o)
	var occlusion=PackedFloat32Array()
	for m in meshes:occlusion.append(m.transparency)
	var original=o.transform
	var p=w.coords(original.origin)
	var impact=null
	for profile in breaks:
		if profile.p.distance_squared_to(p)<.026:impact=profile;break
	if !impact:impact=collapse_profile(p,"frame",Vector2.ZERO,"salvage")
	impact.cover=maxf(shade,impact.cover)
	impact.attached=true
	var height=original.basis.y.length()
	var normal=original.origin.normalized()
	shells.append({"node":o,"parts":meshes,"occlusion":occlusion,"pose":original,"age":.0,"normal":normal,"height":height,"p":p,"impact":impact,"reclaim":reclaim})
func index_trees():
	tree_map.clear()
	for i in w.props.size():
		var o=w.props[i]
		if o.small or o.kind not in [w.trees,w.oak]:continue
		var key=Vector2i((o.p*.25).floor())
		if !tree_map.has(key):tree_map[key]=[]
		tree_map[key].append(i)
	index_ready=true
func _finish_height(cells:Dictionary,p:Vector2):
	var key=Vector2i((p*2.).floor())
	var a=p*2.-Vector2(key)
	return lerpf(lerpf(cells.get(key,w.raw(key.x,key.y)),cells.get(key+Vector2i.RIGHT,w.raw(key.x+1,key.y)),a.x),lerpf(cells.get(key+Vector2i.DOWN,w.raw(key.x,key.y+1)),cells.get(key+Vector2i.ONE,w.raw(key.x+1,key.y+1)),a.x),a.y)
func undercut(dt):
	# A lower spell arrives over several ticks. Predict each plant's final
	# bilinear soil height from this edit exactly once. Leave the protected
	# shore around buildings standing, including after a checkpoint reload.
	for edit in w.edits:
		if edit[0]<.000001 or edit[0]>dt+.000001:continue
		var cells={}
		var submerged=false
		for point in edit[1]:
			cells[Vector2i(point[0],point[1])]=point[3]
			if point[3]<-.01 and point[3]<point[2]:submerged=true
		if !submerged:continue
		var p=Vector2(edit[2])*.5
		fell(p,5.25,Vector2.ZERO,"undertow",cells)
# A heavy uprooted crown leaves a small patch of disturbed earth. Sort
# a copy so soil effects cannot change trunk order or the debris budget.
func root_patches(trees:Array)->Array:
	var candidates=trees.filter(func(row):return row[2]>.73 and w.altitude(row[0])>.14)
	candidates.sort_custom(func(a,c):return a[2]>c[2])
	var chosen=[]
	for row in candidates:
		var close=false
		for other in chosen:
			if other[0].distance_squared_to(row[0])<1.53:
				close=true
				break
		if close:continue
		chosen.append(row)
		if chosen.size()>=6:break
	return chosen

func fell(p:Vector2,radius:float,velocity=Vector2.ZERO,cause="impact",cells=null)->int:
	if !index_ready:index_trees()
	var trees=[]
	var tl=Vector2i(((p-Vector2.ONE*radius)*.25).floor())
	var br=Vector2i(((p+Vector2.ONE*radius)*.25).floor())
	for x in range(tl.x,br.x+1):
		for y in range(tl.y,br.y+1):
			for i in tree_map.get(Vector2i(x,y),[]):
				var o=w.props[i]
				if o.get("cleared",false) or o.p.distance_squared_to(p)>radius*radius:continue
				if cells!=null and _finish_height(cells,o.p)>.013:continue
				var lot=g.village.buckets.get(i) if g.village else null
				if lot and lot.stock<=0:continue
				var scale0=w.prop_factor(o,w.altitude(o.p))
				if scale0<.12:continue
				var src=timber.from_prop(o,i)
				if lot:
					lot.stock=0
					lot.grow=132.+posmod(i,31)
					o.size=lot.base*.18
				else:o.cleared=true
				w.position_prop(o)
				trees.append([o.p,"oak" if o.kind==w.oak else "tree",scale0,o.spin,.55,src])
	for t in g.climate.woods:
		if t.get("cleared",false) or t.p.distance_squared_to(p)>radius*radius:continue
		if t.get("kind","")!="oak":continue
		if cells!=null and (w.altitude(t.p)<.17 or _finish_height(cells,t.p)>.013):continue
		t.cleared=true
		var model=t.node
		var src=timber.from_garden(t)
		trees.append([t.p,"oak",t.scale,t.angle,.67,src])
		if src:model.hide()
		else:retire(model,false)
	# Count the entire impact first. Every trunk in a mass collapse
	# shares the remaining piece budget, regardless of iteration order.
	for i in trees.size():
		var cut=trees[i]
		var push=velocity+p.direction_to(cut[0])*cut[4]
		if cause=="undertow":
			# Water pulls trunks along the new shore, not all toward one
			# point. Keep the centre of the whirlpool legible for swimmers.
			var spin=1. if hash(Vector2i((p*2.).round()))%2 else -1.
			push=push.rotated(spin*1.837)*1.46
		if !timber.begin(cut[0],cut[1],cut[2],cut[3],push,cause,cut[5]):
			fragments.fracture(cut[0],cut[1],cut[2],cut[3],push,0,trees.size()-i)
	if trees and cause not in ["undertow","harvest","flatten"] and g.get("aftermath")!=null:
		for root in root_patches(trees):
			var direction=velocity+p.direction_to(root[0])*root[4]
			g.aftermath.mark(root[0],"uproot",clampf(.427*root[2],.39,.59),direction,.38)
	counters.fallen+=trees.size()
	return trees.size()
# Flatten Land: whatever grows or lies in the ring is gone for good, so there is room to
# build at once. Trees topple, the rest sinks. Nobody gets wood for it. Buildings, fences
# and landmarks are no plants and stay. Only the wood round the hearth of a living enemy
# grows back in time, as after every other power: nobody can take his last trees this way.
func clear_ring(p:Vector2,radius:float,side=0)->int:
	var inside=[]
	var low=[]
	for i in w.props.size():
		var o=w.props[i]
		if o.get("cleared",false) or o.p.distance_squared_to(p)>radius*radius:continue
		inside.append(i)
		var lot=g.village.buckets.get(i) if g.village else null
		if o.has("view_pose") and (o.small or o.kind not in [w.trees,w.oak] or lot and lot.stock<=0):low.append([o,o.view_pose,i])
	var n=fell(p,radius,Vector2.ZERO,"flatten")
	for i in inside:
		var o=w.props[i]
		var lot=g.village.buckets.get(i) if g.village else null
		if lot:
			if _enemy_wood(o.p,side):continue
			lot.stock=0
			lot.grow=-1.
		o.cleared=true
		w.position_prop(o)
	var puffs=0
	for row in low:
		if !row[0].get("cleared",false):continue
		if g.sight and g.sight.has_method("release_prop"):g.sight.release_prop(row[0],row[2])
		w.sink(row[0],row[1],.05+.3*row[0].p.distance_to(p)/radius)
		if row[0].kind!=w.fern and row[1].basis.y.length()>.3 and puffs<7:
			fragments.dust(row[0].p,.34,true,.0,7)
			puffs+=1
	w.clearings.append([p,radius,w.phase])
	if w.groves:w.groves.clear_ring(p,radius)
	return n

const ENEMY_WOOD=18.
func _enemy_wood(p:Vector2,side:int)->bool:
	var best=0
	for k in w.homes.size():
		if p.distance_squared_to(w.homes[k])<p.distance_squared_to(w.homes[best]):best=k
	return p.distance_to(w.homes[best])<ENEMY_WOOD and g.tribes.alive(best) and !g.tribes.is_ally(best,side)

func blast(p:Vector2,radius:float,damage:float,velocity=Vector2.ZERO,side=0,friendly=false,trees=true,touched=null,cause="impact")->int:
	var count=0
	if trees:
		# Fire does not cut trees down, it burns them.
		if cause in ["meteor","skyfire"]:g.rites.fires.trees.ignite(p,radius+.45,5)
		else:
			fell(p,radius,velocity,cause)
			if cause=="quake":g.rites.fires.trees.ignite(p,radius+1.5,3)
	var previous=incoming
	incoming={"p":p,"v":velocity,"cause":cause}
	if g.village:
		for s in g.village.sites.duplicate():
			if s.state=="ruin" or g.tribes.spares(side,s.team,friendly):continue
			if s.p.distance_squared_to(p)>pow(radius+s.r*.76,2.):continue
			var key="body_c"+str(s.id)
			if touched!=null:
				if touched.has(key):continue
				touched[key]=true
			g.village.damage(s,damage,velocity,cause)
			count+=1
	if g.combat and g.combat.get("watch")!=null:
		for t in g.climate.towers.duplicate():
			if t.get("site",0) or t.hp<=.0 or g.tribes.spares(side,t.team,friendly):continue
			if t.p.distance_squared_to(p)>pow(radius+.47,2.):continue
			var key="body_t"+str(t.id)
			if touched!=null:
				if touched.has(key):continue
				touched[key]=true
			var shown=g.contact(t.p,cause,velocity,1.56,.14)
			g.combat.watch.damage(t,damage,velocity,cause,shown)
			count+=1
	incoming=previous
	if g.get("outposts")!=null:
		var n=g.outposts.damage_area(p,radius,damage,velocity,side,touched,cause,friendly)
		if n is int:count+=n
	return count
