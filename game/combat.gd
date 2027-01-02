extends RefCounted

# Attack-move is the ordinary order. An explicit target overrides acquisition.
# Forced travel never resets a weapon cooldown. Artists and UI may say Archer;
# "slinger" is the existing stable recruitment ID in saves and receipts.
const FLANKS=[0,1,-1,2,-2,3,-3,4]
const POSTS=[0,1,-1,2,-2,3,-3,4,-4,5,-5,6,-6,7,-7,8]
const REACH={"guardian":.348,"slinger":6.2,"mender":4.65,"navigator":5.1,"mage":6.9}
const HITS={"guardian":18.,"slinger":13.,"mender":15.,"navigator":23.,"mage":96.}
const DELAY={"guardian":1.46,"slinger":1.94,"mender":2.93,"navigator":1.28,"mage":5.}
const HEALTH={"guardian":92.,"slinger":58.,"mender":64.,"navigator":190.,"hand":48.,"echo":42.,"turncoat":44.,"mage":84.}
const UnitMotion=preload("res://unit_motion.gd")
var equipment=UnitMotion.new()
var g
var w
var v
var watch
var arrows
var hearth
var swings=0
var connects=0
var misses=0
var interrupted=0
var locks=0
var forced=0
var trace=false
var logs=[]

# Optional measurement only. Counters stay outside the match state.
var profile_enabled=false
var profile_sums={}
var profile_counts={}
func profile_reset():
	profile_sums.clear()
	profile_counts.clear()
	profile_enabled=true

func sampled(label,t0):
	var duration=Time.get_ticks_usec()-t0
	profile_sums[label]=profile_sums.get(label,0)+duration
	profile_counts[label]=profile_counts.get(label,0)+1

func profile_report():
	profile_enabled=false
	var parts=PackedStringArray()
	for label in profile_sums:
		parts.append("%s=%dus/%d" % [label,profile_sums[label],profile_counts[label]])
	print("COMBAT CPU "," ".join(parts))

func _init(game):
	g=game
	w=g.world
	v=g.village
	arrows=preload("res://trajectory.gd").new(game)
	watch=preload("res://tower.gd").new(game,arrows)
	hearth={"id":1,"team":0,"p":g.BASE,"r":.75,"kind":"hearth"}
	kin=g.tribes.side

var kin:Array # the alliance of every row: friends have the same number here


const Reaction=preload("res://unit_impact.gd")
const People=preload("res://people.gd")

# Four banners fight on two sides. Keep allegiance, target checks and
# saves independent of a regiment's colours. A change of allegiance can
# still restore the normal side through skin() and recolor().
func front(u,color_id:int):
	if u.hero or u.role=="echo" or u.team not in [0,1] or g.shared:return
	var palette=color_id if color_id==u.team+2 else u.team
	var kind=People.key(u)
	var key=kind+str(palette)
	if !g.mats.has(key):
		var source:ShaderMaterial=People.cloth(g,u,u.team)
		var dye:ShaderMaterial=source.duplicate()
		# A dyed green as deep as our blue and the rivals' red, and their gold.
		var banner=Vector3(.03,.175,.05) if palette==2 else Vector3(1.,.53,.008)
		if palette==2 and kind in People.FORMS:banner=People.GREEN
		dye.set_shader_parameter("banner",banner)
		if source.next_pass:
			dye.next_pass=source.next_pass.duplicate()
			dye.next_pass.set_shader_parameter("color",Color("66ef92") if palette==2 else Color("ffc44d"))
		g.mats[key]=dye
	u.body.material_override=g.mats[key]
	if u.get("ship",0):u.body.material_override=uniform_material(u,true)
	g.craft.recolor(u,palette)

# A passenger hides their occlusion outline. Restore the same cloth
# when they disembark, or if a fall hands their rig to the physics solver.
func uniform_material(u,aboard=false):
	var kind="keeper" if u.hero else People.key(u)
	var key=kind+str(1-u.team if u.get("coat",false) else u.team)
	if u.has("front") or u.get("mustered",false):
		var wing=kind+str(u.team+2)
		var worn=u.body.material_override
		if worn and (worn==g.mats.get(wing) or worn==g.mats.get("crew"+wing)):key=wing
	if aboard:
		if !g.mats.has("crew"+key):
			var cloth=g.mats[key].duplicate()
			cloth.next_pass=null
			g.mats["crew"+key]=cloth
		key="crew"+key
	return g.mats[key]

func motion(u):
	var model=u.model
	if model.has_meta("hit_pose"):return model.get_meta("hit_pose")
	var skeletons=model.find_children("*","Skeleton3D")
	if skeletons.is_empty():return null
	var modifier=Reaction.new()
	modifier.bind(g,u,skeletons[0])
	model.set_meta("hit_pose",modifier)
	return modifier

func flinch(u,amount,velocity=Vector2.ZERO,cause="impact"):
	if amount<=.0 or !u or !usable(u,true):return
	var driver=motion(u)
	if !driver:return
	var dir:Vector2=velocity
	if dir.length_squared()<.0001:dir=-Vector2(sin(u.yaw),cos(u.yaw))
	else:dir.x*=cos(u.p.y/w.R)
	var force=minf(.37,.078+.217*sqrt(amount/23.))
	var span=.342
	if cause=="punch":
		force=minf(.434,force*1.485)
		span=.407
	elif cause=="stoop":
		force=.438
		span=.455
	elif cause=="bite":
		# Teeth hold on: first it is dragged along, then it staggers back.
		if !g.crowd or !g.crowd.by_id.has(u.id):
			driver.clutch(dir,.3)
			return
		force=.40
		span=.56
	elif cause=="arrow":
		span=.265
	elif cause=="volley":
		force*=1.21
		span=.371
	elif cause=="flare":span=.392
	if u.hero:force*=.769
	if u.ward:force*=.594
	var side=1. if posmod(u.id*79+g.tick_count,7)>=3 else -1.
	driver.brace(dir,force,side*force*(.645 if cause in ["punch","stoop"] else .384),span)

# Where teeth close on this body, on the side that looks to `from`: 0 waist,
# 1 chest, 2 thigh. While it is dragged and shaken the point goes with it.
func bite_mark(u,from:Vector3,part:int,id=0,held=false):
	if u.get("ragdoll",false):
		var hold=g.bodies.lying(u.id,from)
		if hold:return hold[1]
	var driver=motion(u) if usable(u,true) else null
	if driver and g.cam.position.distance_squared_to(from)<900.:
		if g.crowd:g.crowd.wake(u)
		return driver.coat(from,part,id,held)
	var at:Vector3=w.spot(u.p,[.3,.4,.24][part])
	return at+(from-at).normalized()*.06

func recoil(u,o):
	var driver=motion(u)
	if !driver:return
	var bow=u.attack_style=="archer"
	var force=.102 if bow else (.06 if u.role=="mender" else .159)
	var kick:Vector2=u.p-o.p
	kick.x*=cos(u.p.y/w.R)
	driver.impulse(kick,force,force*(.489 if bow else -.261),.285 if bow else .359)

# Only a landed fist meets resistance. Keep the knuckles on their measured
# contact through the hit, then let the chest and striking shoulder give.
func rebound(u,o,kind):
	var driver=motion(u)
	if !driver:return
	var kick:Vector2=u.p-o.p
	kick.x*=cos(u.p.y/w.R)
	if kick.length_squared()<.00001:kick=-Vector2(sin(u.yaw),cos(u.yaw))
	var hard=kind in ["hearth","tower","site","craft"]
	var give=(.132 if hard else .081)*(1. if u.punch_step else 1.12)
	driver.impulse(kick,give,give*(.69 if u.punch_step else -.66),.312 if hard else .261)

# A group can finish an order on the very same tick. Offset the idle
# cycle at every arrival, rather than only when the unit first appears.
# Four shared clips add a slow, small glance without any live IK, changes
# to the actor's aim, or movement of the hips, feet or bow hand.
const REST_NAMES=["idle_west","idle_east","idle_low","idle_high"]
const REST_ANGLES=[-.182,.157,-.103,.109]
var idle_bank={}

# The combat bind pose deliberately removes horizontal hip offsets. Idle
# needs the original weight transfer, otherwise the planted foot glides
# under a stationary body. Centre it at the action clip's measured stance.
func planted_idle(hero):
	var original=g.asset("keeperidle" if hero else "guardidle")
	var player=original.get_node("AnimationPlayer")
	var clip=player.get_animation(player.get_animation_list()[0]).duplicate()
	preload("res://stride.gd").upright(clip,original)
	original.free()
	clip.loop_mode=Animation.LOOP_PINGPONG
	for track in clip.get_track_count():
		if clip.track_get_type(track)!=Animation.TYPE_POSITION_3D or !String(clip.track_get_path(track)).ends_with("Hips"):continue
		var anchor=clip.position_track_interpolate(track,1.98)*Vector3(1.,.0,1.)
		for key in clip.track_get_key_count(track):
			var value=clip.track_get_key_value(track,key)
			clip.track_set_key_value(track,key,value-anchor)
	preload("res://stride.gd").plant(clip,hero)
	return clip

func rest_library(u):
	var library=u.anim.get_animation_library("")
	if library.has_animation(REST_NAMES[0]):return
	if !idle_bank.has(u.hero):
		var source=planted_idle(u.hero)
		var all=[]
		for variant in 4:
			var clip=source.duplicate()
			for track in clip.get_track_count():
				if clip.track_get_type(track)!=Animation.TYPE_ROTATION_3D:continue
				var bone=String(clip.track_get_path(track))
				if !bone.ends_with("Neck") and !bone.ends_with("Head"):continue
				var weight=.603 if bone.ends_with("Neck") else .397
				for key in clip.track_get_key_count(track):
					var t=clip.track_get_key_time(track,key)/source.length
					var glance=smoothstep(.058,.388+.049*variant,t)*(1.-smoothstep(.608+.061*variant,.983,t))
					var yaw=REST_ANGLES[variant]*weight*(.163+.837*glance)
					var pitch=cos((1.+t)*PI+variant*1.738)*weight*.055
					var original=source.track_get_key_value(track,key)
					var offset=Quaternion(Vector3.UP,yaw)*Quaternion(Vector3.RIGHT,pitch)
					clip.track_set_key_value(track,key,(original*offset).normalized())
			all.append(clip)
		idle_bank[u.hero]=all
	for i in REST_NAMES.size():library.add_animation(REST_NAMES[i],idle_bank[u.hero][i])

func idling(u):
	var label=u.anim.current_animation
	return label=="idle" or label in REST_NAMES

func idle(u,blend=.17,fresh=false):
	var seed0=u.id+g.map_seed
	var variant=REST_NAMES[posmod(seed0,4)]
	var rate=.847+.151*fposmod(u.id*.41421356+g.map_seed*.071,1.)
	var phase=.026+.941*fposmod(u.id*.61803399+g.map_seed*.136,1.)
	u.anim.play(variant,blend,rate)
	u.anim.seek(phase*u.anim.get_animation(variant).length,fresh)

func travel_pose(u,moving:bool,fighting:bool,previous:Vector2,dt:float):
	if moving:
		var bias=UnitMotion.run(u,previous,dt,w.R)
		if absf(bias)>.008:
			var driver=motion(u)
			if driver:driver.steer(bias,dt)
		return
	var working=u.role=="hand" and u.get("swing",.0)>.0 and u.index>=u.route.size() and u.task in ["repair","wood","build"]
	if (fighting or working) and u.stun<=.0 and UnitMotion.guard_pose(u):return
	if !idling(u):idle(u)

func stats(u):
	if g.expedition:
		u.hp=HEALTH.get(u.role,u.hp)
		u.max=u.hp
	else:
		u.transport=0
		u.debark=.0
		g.craft.equip(u,true)
	u.timer=(u.id%6)*.025
	u.foe=0
	u.foe_type=""
	u.action_type=""
	u.escort=0
	u.auto_chase=false
	u.leash=u.p
	u.anchor=u.p
	u.pin_type=""
	u.pin=0
	u.retreat=0.
	u.activity="idle"
	u.garrison=0
	u.reserved_watch=0
	u.chase=.0
	u.goal_home=u.p
	u.attack_style=g.craft.style(u,!g.expedition)
	u.attack_anim=""
	u.punch_step=0
	u.bow_slot=2
	u.broken=0
	u.lock_wait=.0
	u.last_locked=u.p
	rest_library(u)
	equipment.register(u,g.craft.solve)
	if u.role=="mage":
		u.hp=HEALTH.mage
		u.max=u.hp
		u.cd=.0
		preload("res://mage_body.gd").dress(g,u)
		g.mage.born(u)
	idle(u,.0,true)

func restore_unit(u):
	g.craft.recolor(u)
	if u.attack_style=="archer":
		u.grip.carried=u.ship!=0
		u.grip.stow=1. if u.ship else .0
		u.grip.released=u.delay<=.0
		u.grip.tip_pitch=g.craft.solve.BINS[u.bow_slot]

func stop_attack(u):
	if u.delay>.0 or u.cast>.0:
		if u.role=="mage":g.mage.broken(u)
		interrupted+=1
		u.delay=.0
		u.target=-1
		if u.cast>.0 and u.attack_anim!="":
			u.cast=.0
			idle(u,.165)
	u.attack_anim=""
	u.action_type=""

func unpin(u):
	if u.reserved_watch:watch.crew.cancel(u)
	u.foe=0
	u.foe_type=""
	u.pin=0
	u.pin_type=""
	u.auto_chase=false
	u.goal_home=u.p
	u.chase=.0
	u.timer=.0
	u.broken=0
	u.lock_wait=.0

func reach(u):
	if u.get("ship",0) and g.fleet:
		var c=g.fleet.get_craft(u.ship)
		return g.fleet.basket.reach_of(c,u) if c and (u.role=="slinger" or u.role=="mage") else .0
	return 3.65 if !g.expedition and u.role=="guardian" else REACH.get(u.role,.0)

func usable(u,can_cancel=false):
	return !u.ship and !u.garrison and (!u.reserved_watch or can_cancel) and !u.get("home_phase",0) and !u.get("panic",0) and u.hp>.0 and !u.get("ragdoll",false) and u.get("drown",.0)<=.0 and u.air<=.0 and u.debark<=.0

func fighter(u,can_cancel=false):
	return u.role not in ["hand","echo","mender","turncoat"] and usable(u,can_cancel)

func find_unit(u):
	if !profile_enabled:
		return monitor_find_unit(u)
	var t0=Time.get_ticks_usec()
	var result=monitor_find_unit(u)
	sampled("find_unit",t0)
	return result

# Stamps at key K cover [K-1, K+1) in cell space. Querying every
# other key tiles the search area exactly once. Nearest rings first
# let us skip whole blocks, even when both armies converge on one hill.
const SEEK_RINGS=[
	[Vector2i(0,0)],
	[Vector2i(-2,0),Vector2i(0,-2),Vector2i(0,2),Vector2i(2,0),
	 Vector2i(-2,-2),Vector2i(-2,2),Vector2i(2,-2),Vector2i(2,2)],
	[Vector2i(-4,0),Vector2i(0,-4),Vector2i(0,4),Vector2i(4,0),
	 Vector2i(-4,-2),Vector2i(-4,2),Vector2i(-2,-4),Vector2i(-2,4),
	 Vector2i(2,-4),Vector2i(2,4),Vector2i(4,-2),Vector2i(4,2),
	 Vector2i(-4,-4),Vector2i(-4,4),Vector2i(4,-4),Vector2i(4,4)]
]
var displaced_tick=-1

func grid_foe(list:Array,p:Vector2,team:int,raid:bool,range2:float)->int:
	var sx:=p.x*CELL_SCALE
	var sy:=p.y*CELL_SCALE
	var center:=Vector2i(floori(sx+.5),floori(sy+.5))
	var fx:=sx-center.x
	var fy:=sy-center.y
	var edge:=1.-maxf(absf(fx),absf(fy))
	var best:=-1
	var rank:=INF
	var bound:=(range2+.001)*CELL_SCALE*CELL_SCALE
	for ring:Array in SEEK_RINGS:
		for off:Vector2i in ring:
			var dx:=maxf(.0,absf(fx-off.x)-1.)
			var dy:=maxf(.0,absf(fy-off.y)-1.)
			if dx*dx+dy*dy>bound:continue
			var bucket:Array=cells.get(center+off,NO_NEIGHBOURS)
			for i:int in bucket:
				var d:=p.distance_squared_to(crowd[i])
				if d>range2:continue
				var o:Dictionary=list[i]
				if kin[team]==kin[o.team] or o.ship or o.garrison or o.home_phase or o.hp<=.0 or o.drown>.0 or o.untouchable:continue
				if o.veil and d>2.1025:continue
				if o.role=="mender":d*=.77
				elif o.role=="hand" and !raid:d*=1.43
				# Keep roster order on equal scores. A mender is the
				# only role that can beat a nearer fighter on distance.
				if d<rank or (d==rank and i<best):
					best=i
					rank=d
					range2=minf(range2,d/.77+.001)
					bound=(range2+.001)*CELL_SCALE*CELL_SCALE
		if edge*edge>bound:break
		edge+=2.
	return 0 if best<0 else list[best].id

func monitor_find_unit(u):
	if u.role=="hand" or u.role=="echo" or u.role=="turncoat":return 0
	if u.role=="mage":return g.mage.find(u)
	var mend=u.role=="mender"
	if army and in_step and !mend:return army.find(u)
	var best=0
	var rank=INF
	var radius:float=4.95 if u.attack_style=="guardian" else reach(u)
	var range2:=radius*radius
	var p:Vector2=u.p
	var team:int=u.team
	# Healing considers health first. Echoes have absolute priority.
	# Keep the roster walk for those, for a changed roster or passengers
	# thrown out of a destroyed tower/transport during this step.
	if indexed and !mend and !has_echo and radius*CELL_SCALE<4.49 and displaced_tick!=g.tick_count and g.units.size()==crowd.size():
		return grid_foe(g.units,p,team,u.raid,range2)
	for o in g.units:
		var d:=p.distance_squared_to(o.p)
		if d>range2 or (kin[team]==kin[o.team])!=mend:continue
		if o.ship or o.garrison or o.get("home_phase",0) or o.hp<=0 or o.get("drown",.0)>.0:continue
		if mend:
			if o.id==u.id or o.role=="echo" or o.max-o.hp<3.5:continue
			d=o.hp/o.max+d*.005
		else:
			if o.untouchable or (o.veil and d>2.1025):continue
			if o.role=="echo":return o.id
			if o.role=="mender":d*=.77
			if o.role=="hand" and !u.raid:d*=1.43
		if d<rank:
			rank=d
			best=o.id
	return best

func protected_hearth(site):
	# A mission may lock the opponent's hearth until its objective
	# is complete. Friendly repairs and ordinary skirmishes stay live.
	if site.team==1 and site.kind=="lodge" and g.get("mission") and g.mission.has_method("spares"):return g.mission.spares(site)
	return site.team==1 and site.kind=="hearth" and g.get("mission") and g.mission.shields_rival()

func resolve(kind,id):
	if !id:return null
	if kind=="unit" and in_step:
		var actor=g.roster.get(id)
		return null if actor==null or actor.hp<=0 or actor.ship or actor.garrison or actor.home_phase or actor.drown>.0 else actor
	match kind:
		"wolf":
			# Wolves have a separate, stable ID space. Never fall through to
			# a human with the same number after a wolf dies or despawns.
			return g.wildlife.get_id(id) if g.get("wildlife") else null
		"site":
			if !v:return null
			var s=v.registry.get(id)
			if s==null or s.state=="ruin" or v.health(s)<=0 or protected_hearth(s):return null
			return s
		"tower":
			var t=watch.get_id(id)
			return t if t and t.team>=0 and t.hp>.0 else null
		"craft":
			if !g.fleet:return null
			return g.fleet.get_craft(id)
		"hearth":return hearth if g.hp>.0 and !g.shared else null
		"basin":
			if id>g.basin.troops.size():return null
			return g.basin.troops[id-1]
	var u=g.by_id(id)
	return null if u==null or u.hp<=0 or u.ship or u.garrison or u.get("home_phase",0) or u.get("drown",.0)>.0 else u

func lock(u,kind,id):
	var mark=resolve(kind,id)
	if !mark or kin[mark.team]==kin[u.team] or !fighter(u,g.tribes.led(u.team)):return false
	if kind=="unit" and (mark.untouchable or (mark.veil and mark.p.distance_squared_to(u.p)>2.1025)):return false
	if kind=="craft" and u.attack_style=="guardian" and mark.air and mark.alt>w.altitude(u.p)+.783:return false
	if g.tribes.led(u.team) and g.get("waypoints"):g.waypoints.cancel(u)
	if u.pin==id and u.pin_type==kind:return true
	if u.delay>.0 and (u.target!=id or u.action_type!=kind):stop_attack(u)
	unpin(u)
	u.pin_type=kind
	u.pin=id
	u.order=false
	u.anchor=u.p
	u.last_locked=mark.p
	u.timer=.0
	u.index=0
	u.route=PackedVector2Array()
	locks+=1
	return true

# Input and hover use the same projected body. Screen picking never feeds
# automatic targeting or a replay. Those use only the resolved wolf ID.
func wolf_at(screen:Vector2):
	var pack=g.get("wildlife")
	if !pack or g.front or g.state!="play" or pack.wolves.is_empty():return null
	var cam:Camera3D=g.cam
	var chosen=null
	var best=1.
	for wolf in pack.wolves:
		if wolf.hp<=.0 or wolf.fade<.28 or !g.visible_at(wolf.p):continue
		var point:Vector3=w.spot(wolf.p,.24)
		var heading:Vector3=w.frame(wolf.p)*Vector3(sin(wolf.yaw),0.,cos(wolf.yaw))
		var center:=cam.unproject_position(point)
		var radius=clampf(center.distance_to(cam.unproject_position(point+cam.basis.x*.21)),7.,74.)
		var rear:=cam.unproject_position(point-heading*.23)
		var nose:=cam.unproject_position(point+heading*.26)
		var d=screen.distance_to(Geometry2D.get_closest_point_to_segment(screen,rear,nose))/radius
		if d>=best:continue
		# A mountainside can hide an animal on the visible hemisphere.
		var ground=w.pick(cam,center)
		if ground!=null and cam.position.distance_to(w.spot(ground))+.16<cam.position.distance_to(point):continue
		best=d
		chosen=wolf
	return chosen

func direct_wolf(screen:Vector2):
	if g.chosen.is_empty():return false
	var wolf=wolf_at(screen)
	if !wolf:return false
	if g.orders.hold("attack_wolf",null,"",false,wolf.id):return true
	if g.get("journal_hook"):g.trace_intent("attack_wolf",null,"",false,wolf.id)
	return attack_wolf(wolf.id)

func attack_wolf(id):
	var wolf=resolve("wolf",id)
	if !wolf or g.chosen.is_empty():return false
	if !g.chosen.any(func(u):return fighter(u,true)):
		g.reject("Select guardians, archers or the Navigator to attack a wolf." if g.expedition else "Select guardians or the Navigator to attack a wolf.")
		return true
	if g.leader in g.chosen and g.casting:g.casting.clear()
	return direct("wolf",wolf)

func defend_or_ordered(u,wolf):
	if u.pin_type=="wolf" and u.pin==wolf.id:return true
	return g.wildlife.hostile(wolf,u)

func direct(kind,foe):
	if kind=="site" and protected_hearth(foe):
		g.mission.deflect(foe)
		return true
	var count=0
	var helpers=[]
	for u in g.chosen:
		if u.ship or (kind=="wolf" and u.role=="hand"):continue
		if g.fleet:g.fleet.release(u)
		if u.role=="mender":helpers.append(u)
		elif lock(u,kind,foe.id):count+=1
	if count==0:
		if kind=="tower":
			g.reject("Select fighters or archers to attack a lookout.")
			return true
		return false
	for u in helpers:g.order(u,foe.p+foe.p.direction_to(u.p)*3.16)
	g.clickmark=foe.p
	g.marking=1.48
	if g.mixbus.has_method("order_attack"):g.mixbus.order_attack(count)
	else:g.mixbus.say("move")
	g.mixbus.pick("move")
	var message="Attacking lookout" if kind=="tower" else "Attacking"
	if kind=="wolf":message="Attacking wolf"
	g.inform(message+"   /   "+str(count),1.8)
	return true

func pick(u):
	if !profile_enabled:
		monitor_pick(u)
		return
	var t0=Time.get_ticks_usec()
	monitor_pick(u)
	sampled("pick",t0)

func monitor_pick(u):
	if u.pin:
		var marked=resolve(u.pin_type,u.pin)
		if marked and kin[marked.team]!=kin[u.team] and (u.pin_type!="unit" or (!marked.untouchable and (!marked.veil or marked.p.distance_squared_to(u.p)<=2.1025))):
			u.foe_type=u.pin_type
			u.foe=u.pin
			return
		unpin(u)
		u.index=0
		u.route=PackedVector2Array()
	u.foe=find_unit(u)
	u.foe_type="unit"
	if u.role=="mender" or u.foe:return
	pick_other(u)

# Nobody within reach. Look for beasts, lookouts, boats and buildings.
func pick_other(u):
	if g.mission and g.mission.truce():return
	var fist=u.attack_style=="guardian"
	var limit=5.1 if fist else reach(u)
	# Human opponents keep priority. Defend workers and allies against
	# active attacks, but do not hunt idle or retreating animals.
	var pack=g.get("wildlife")
	if pack and !pack.wolves.is_empty():
		var wolf=pack.threat(u,4.95 if fist else limit)
		if wolf:
			u.foe_type="wolf"
			u.foe=wolf.id
			return
	var lookout=watch.near(u.p,u.team,limit-.083)
	if lookout:
		u.foe_type="tower"
		u.foe=lookout.id
		return
	if !g.expedition:
		if u.raid and u.team and u.p.distance_squared_to(g.BASE)<19.36:
			u.foe_type="hearth"
			u.foe=1
		return
	if g.fleet:
		var boat=g.fleet.near_enemy(u.p,u.team,limit,fist)
		if boat:
			u.foe_type="craft"
			u.foe=boat.id
			return
	var pos:Vector2=u.p
	var team:int=u.team
	for s in v.sites:
		var d:float=pos.distance_to(s.p)-s.r
		if d>limit or kin[s.team]==kin[team] or s.state=="ruin":continue
		if s.kind=="lookout" and s.state=="ready":continue
		if v.health(s)<=0 or protected_hearth(s):continue
		u.foe_type="site"
		u.foe=s.id
		limit=d

func gap(o,kind):
	if kind=="wolf":return .36
	if kind=="site" or kind=="hearth":return o.r
	if kind=="tower":return .447 if o.has("outpost") else .54
	if kind=="craft":return .397 if o.air else .655
	return .0

func disengage(u):
	if !u.auto_chase:return
	var dest=u.anchor
	u.auto_chase=false
	if u.p.distance_to(dest)>.24:g.order(u,dest)
	else:u.route=PackedVector2Array();u.index=0

# The grid is equirectangular. A fixed number of cells corresponds to
# different physical reaches depending on latitude and slope.
func facing(u,enemy):
	# Near the poles longitudes converge. Aim the fist along the actual
	# surface tangent at the fighter's feet when striking a plinth.
	if u.attack_style=="guardian" and u.foe_type=="tower" and absf(u.p.y)>26.:
		var ground=w.frame(u.p)
		var ray=w.up(enemy.p)
		return atan2(ground.x.dot(ray),ground.z.dot(ray))
	return PI*.5-(enemy.p-u.p).angle()

func tower_reach(point,at):
	var tangent=w.frame(at).transposed()*(w.spot(point,.42)-w.spot(at,.42))
	return Vector2(tangent.x,tangent.z).length()

func close_enough(u,mark,kind,distance:float=-1.):
	if !profile_enabled:
		return monitor_close_enough(u,mark,kind,distance)
	var t0=Time.get_ticks_usec()
	var result=monitor_close_enough(u,mark,kind,distance)
	sampled("close_enough",t0)
	return result

func monitor_close_enough(u,mark,kind,distance:float=-1.):
	var here:Vector2=u.p
	var there:Vector2=mark.p
	var d:=distance if distance>=.0 else here.distance_to(there)
	if kind=="unit":
		if d>reach(u):return false
		if u.attack_style!="guardian":return true
		return mark.air<=.0 and w.altitude(here.lerp(there,.4))>=.055 and absf(w.altitude(here)-w.altitude(there))<=.327
	var gap0=gap(mark,kind)
	if kind=="tower" and mark.has("outpost") and u.attack_style=="guardian":gap0=.54
	if d>reach(u)+gap0:return false
	if u.attack_style!="guardian":return true
	if kind=="craft":return !mark.air or mark.alt<=w.altitude(u.p)+.61
	if kind=="tower":
		var span=tower_reach(u.p,mark.p)
		var inset=.093 if mark.has("outpost") else .0
		if span<.658-inset or span>.754-inset or absf(w.altitude(u.p)-w.altitude(mark.p))>.24:return false
	if w.altitude(u.p.lerp(mark.p,.4))<.055:return false
	if kind=="wolf" and absf(w.altitude(u.p)-w.altitude(mark.p))>.34:return false
	return true

func approach(u,mark,kind):
	if !profile_enabled:
		monitor_approach(u,mark,kind)
		return
	var t0=Time.get_ticks_usec()
	monitor_approach(u,mark,kind)
	sampled("approach",t0)

func monitor_approach(u,mark,kind):
	if !u.auto_chase:
		u.auto_chase=true
		u.leash=u.p
		u.anchor=u.goal if u.index<u.route.size() else u.p
	var at=mark.p
	var distance=u.p.distance_to(at)
	var melee=u.attack_style=="guardian"
	var radius=gap(mark,kind)
	var start=at.angle_to_point(u.p)
	var set_back=.234 if melee else reach(u)*.673
	u.last_locked=at
	u.chase=(.236 if melee and distance<1.6 else .61)+.014*(u.id%9)
	var route=false
	if radius>.0:
		var siege=melee and kind=="tower"
		var bearings=POSTS if siege else FLANKS
		for j in bearings:
			var dir=Vector2.from_angle(start+j*(TAU/16. if siege else .781))
			var q=at+dir*(radius+set_back)
			if siege:
				var scale0=tower_reach(at+dir,at)
				var inset=.093 if mark.has("outpost") else .0
				q=at+dir*minf(.842,(.703-inset)/maxf(.55,scale0))
				# Graticule cells get narrower near the poles. The route
				# is in map coordinates, but the fist travels in metres.
				# A short east/west stance can sit inside the plinth
				# forever. Try the next flank before committing to it.
				if tower_reach(q,at)<.676-inset:continue
				if absf(w.altitude(q)-w.altitude(at))>.219 or w.altitude(q.lerp(at,.4))<.055:continue
			if melee and kind=="wolf" and absf(w.altitude(q)-w.altitude(at))>.34:continue
			if w.passable(q) and g.order(u,q):route=true;break
	if !route:
		if radius==.0 or !melee:route=g.order(u,at)
		elif kind!="tower":
			# Some legal perimeter cells are closer than a full grid spacing.
			var q=w.nearest(at,5)
			if q!=null and q.distance_to(at)<=radius+.348:route=g.order(u,q)
	if route:
		u.broken=0
		return
	if u.pin and g.tribes.led(u.team):g.tribes.tell(u.team,"No route to that target. Raise a crossing.",1.8)
	u.pin=0
	u.foe=0
	u.timer=1.23
	u.chase=1.6
	disengage(u)

func targets(u,dt):
	if !profile_enabled:
		return monitor_targets(u,dt)
	var t0=Time.get_ticks_usec()
	var result=monitor_targets(u,dt)
	sampled("targets",t0)
	return result

func monitor_targets(u:Dictionary,dt:float):
	if u.order or u.stun>0 or u.transport or u.role=="hand" or u.role=="echo" or u.role=="turncoat" or u.reserved_watch:return null
	# In advance(), step_unit has already filtered dead, aboard, flying,
	# drowned, downed, returning and panicked actors. A completed strike
	# may still have knocked this attacker airborne.
	if in_step:
		if u.air>.0 or u.debark>.0 or u.hp<=.0:return null
	elif !usable(u):return null
	u.timer-=dt
	u.chase-=dt
	# The flame in his hand is thrown where he aimed, whoever has fallen meanwhile.
	if u.role=="mage" and u.delay>.0:return resolve(u.action_type,u.target)
	if u.delay>.0 and u.target>0:
		var current=resolve(u.action_type,u.target)
		if current and (kin[current.team]==kin[u.team])==(u.role=="mender") and (u.action_type!="wolf" or defend_or_ordered(u,current)):
			return current
		stop_attack(u)
	if u.timer<=.0:
		pick(u)
		u.timer=.158+.011*(u.id%6)
	return target_mark(u)

func target_mark(u:Dictionary):
	if !u.foe and !u.auto_chase:return null
	var mark=resolve(u.foe_type,u.foe)
	if u.foe_type=="wolf" and (!mark or !defend_or_ordered(u,mark)):
		if u.pin_type=="wolf":
			unpin(u)
			u.index=0
			u.route=PackedVector2Array()
		else:
			u.foe=0
			u.timer=.0
			disengage(u)
		return null
	if mark==null or (kin[mark.team]==kin[u.team])!=(u.role=="mender") or (u.foe_type=="unit" and kin[mark.team]!=kin[u.team] and mark.untouchable):
		disengage(u)
		return null
	var here:Vector2=u.p
	var there:Vector2=mark.p
	var dist:=here.distance_to(there)
	if dist>1.45:
		if u.veil and u.role!="mender":return null
		if u.foe_type=="unit" and kin[mark.team]!=kin[u.team] and mark.veil:return null
	if u.auto_chase and !u.pin and (there.distance_to(u.leash)>5.75 or here.distance_to(u.leash)>6.):
		u.foe=0
		u.timer=1.2
		disengage(u)
		return null
	if close_enough(u,mark,u.foe_type,dist):return mark
	if u.foe_type=="tower" and u.auto_chase and u.index<u.route.size() and u.last_locked==mark.p:return null
	if u.chase<=.0 and (u.pin or u.attack_style=="guardian"):
		approach(u,mark,u.foe_type)
	return null

func start(u,mark):
	if !profile_enabled:
		monitor_start(u,mark)
		return
	var t0=Time.get_ticks_usec()
	monitor_start(u,mark)
	sampled("start",t0)

func monitor_start(u,mark):
	if !mark or u.delay>.0 or u.cd>.0:return
	if u.role!="mender":g.mixbus.battle(u,u.p)
	if u.role=="mage":
		g.mage.start(u,mark)
		return
	var mode=u.attack_style
	u.cd=DELAY[u.role] if g.expedition else (1.28 if u.hero else 1.62)
	u.time=HITS[u.role] if g.expedition else (23. if u.hero else (10. if u.team==1 else 12.))
	u.action_type=u.foe_type if u.foe_type!="" else "unit"
	u.target=mark.id
	u.attack_anim="renew" if mode=="mender" else "cast"
	u.delay=.325
	u.cast=.86
	if mode=="guardian":
		u.punch_step=1-u.punch_step
		u.attack_anim="jab" if u.punch_step else "hook"
		u.delay=.4
		u.cast=.87
		swings+=1
		if g.mixbus.has_method("follow"):g.mixbus.spot("swipe",u.p,.197,.238,u.id)
	elif mode=="archer":
		var a=w.spot(u.p,.432)
		var b=arrows.lead(a,mark,u.action_type,arrows.ARROW_SPEED,.386)
		var tilt=arrows.angle(a,b,"arrow")
		u.grip.released=false
		u.bow_slot=g.craft.solve.choose(tilt)
		u.grip.tip_pitch=g.craft.solve.BINS[u.bow_slot]
		u.attack_anim="loose"+str(u.bow_slot)
		u.delay=.575
		u.cast=.938
	u.anim.play(bow_pose(u) if mode=="archer" else u.attack_anim,.107,2.1 if u.attack_anim=="cast" else 1.)
	u.reveal=2.3
	u.veil=false
	if trace:logs.append(["start",g.elapsed,u.id,u.attack_anim,u.target,u.action_type,u.cd])

# Keep the action key, bow slot, simulation timer and flight origin intact.
# The separate fitted posture also works with a lookout's local AnimationPlayer.
func bow_pose(u)->String:
	var key="loose"+str(u.bow_slot)
	var down=key+"_drop"
	return down if u.anim.has_animation(down) else key

func strike(u):
	if !profile_enabled:
		monitor_strike(u)
		return
	var t0=Time.get_ticks_usec()
	monitor_strike(u)
	sampled("strike",t0)

# A dust puff belongs on the visible hand, including the inherited pose
# on the way out of a run. Authoritative aim, hit timing, victim and
# damage never read the skeleton. At low frame rates, fall back to the
# baked sixteen-tick contact when the corresponding pose was skipped.
func knuckle_fx(u):
	if g.crowd:g.crowd.pose(u)
	if u.anim.current_animation==u.attack_anim and absf(u.anim.current_animation_position-.4)<=.054:
		if !u.model.has_meta("punch_socket"):
			var rigs=u.model.find_children("*","Skeleton3D")
			if !rigs.is_empty():
				var rig=rigs[0]
				u.model.set_meta("punch_socket",[rig,rig.find_bone("mixamorig_LeftHand"),rig.find_bone("mixamorig_RightHand")])
		if u.model.has_meta("punch_socket"):
			var grip=u.model.get_meta("punch_socket")
			var hand=grip[1+u.punch_step]
			if hand>=0 and is_instance_valid(grip[0]):
				return grip[0].global_transform*grip[0].get_bone_global_pose(hand)*Vector3(.0,.193,.0)
	var pose=w.frame(u.p).rotated(w.up(u.p),u.yaw)
	return w.spot(u.p,.012)+pose*(g.craft.solve.knuckles[u.punch_step]*.299)

func monitor_strike(u):
	if u.role=="mage":
		g.mage.strike(u)
		return
	if u.attack_style=="archer":u.grip.release_arrow()
	var kind=u.action_type
	var o=resolve(kind,u.target)
	u.target=-1
	if o==null or !usable(u) or u.order or u.stun>.0 or (kin[u.team]==kin[o.team])!=(u.role=="mender"):
		interrupted+=1
		return
	# The contact tick can precede targets() on the same step. Check
	# hostility again before a defender releases an arrow or a fist.
	if kind=="wolf" and !defend_or_ordered(u,o):
		interrupted+=1
		return
	var d=u.p.distance_to(o.p)
	var fist=u.attack_style=="guardian"
	var aim=facing(u,o)
	var aligned=d<.108 or absf(angle_difference(u.yaw,aim))<(.62 if fist else .287)
	# At Reach an east-west step is about 70% as wide as a north-south
	# one. A fist already lined up with the plinth must pass the same
	# physical test on contact as it did when beginning the swing.
	var compact=fist and kind=="tower" and o.has("outpost")
	var far=!close_enough(u,o,kind) if compact else d>reach(u)+gap(o,kind)+(.047 if fist else .476)
	if !aligned or far or (kind=="unit" and o.veil and d>1.45):
		misses+=1
		return
	if trace:logs.append(["fire",g.elapsed,u.id,u.attack_anim,o.id,kind,d])
	if fist:
		if !compact and !close_enough(u,o,kind) and (kind=="wolf" or d>.395+gap(o,kind) or kind=="unit" and o.air>0):return
		g.mixbus.fist(u.p,u.id,kind,o,u.attack_anim=="hook")
		connects+=1
		var tip=Vector3.ZERO
		if kind in ["tower","site","craft"]:
			tip=knuckle_fx(u)
		rebound(u,o,kind)
		impact(kind,o.id,u.time,(o.p-u.p).normalized(),"punch",tip)
		return
	if arrows.throw_from(u,o,kind):recoil(u,o)

# A decisive blow can knock a living fighter over. Crossing a health
# band rather than rolling every tick avoids a chain of stuns in a crowd.
func stagger(u,before,velocity):
	if u.hero or u.ward or u.role not in ["guardian","slinger","mender"] or !usable(u):return
	if u.transport or u.stun>.0 or u.get("egress") or velocity.length_squared()<.001:return
	var variation=posmod(u.id*17+g.map_seed,7)
	var threshold=u.max*(.487+.031*variation)
	if before<=threshold or u.hp>threshold:return
	var heading=velocity.normalized()
	var distance=.301+.024*variation
	var end=u.p+heading*distance
	if !w.passable(end) or absf(w.altitude(end)-w.altitude(u.p))>.213:return
	if g.bodies.launch(u,heading*(distance/.251),.087+.007*variation,.267,"punch"):
		if trace:logs.append(["knockdown",g.elapsed,u.id,u.hp,u.p])
func impact(kind,id,amount,velocity=Vector2.ZERO,cause="impact",tip=Vector3.ZERO):
	var o=resolve(kind,id)
	if o==null:return
	var shown=false
	if kind in ["tower","site","craft"]:
		if indexed:displaced_tick=g.tick_count
		var point=o.p
		var height=.45
		# Use the actual final tip, including the timber inset and any
		# terrain difference at the near edge of a building or boat.
		if tip!=Vector3.ZERO:
			point=w.coords(tip)
			height=maxf(.012,tip.length()-w.R-maxf(.0,w.altitude(point)))
		elif kind=="tower" and cause=="punch":
			var dir=velocity.normalized()
			point-=dir*(.495*watch.crew.size_factor(o)/maxf(.25,tower_reach(point-dir,point)))
		if trace:logs.append(["solid",g.elapsed,id,point,height,cause])
		shown=g.contact(point,cause,velocity,1.31,height)
	match kind:
		"aid":
			o.hp=minf(o.max,o.hp+amount)
			if arrows.quiet:g.fx.shimmer(o)
			else:g.fx.burst(o.p,Color("79f6ad"),.41,6,.46)
		"wolf":g.wildlife.damage(o,amount,velocity,cause)
		"site":v.damage(o,amount*.79,velocity,cause,shown)
		"tower":watch.damage(o,amount*.862,velocity,cause,shown)
		"craft":g.fleet.damage(o,amount)
		"hearth":
			if g.home_guard:g.home_guard.alarm(g.BASE)
			g.hp=maxf(0,g.hp-amount)
			g.home_flash=.45
			if g.hp>.0 and is_instance_valid(g.home_node):
				g.bodies.jolt(g.home_node,g.BASE,amount,velocity,cause)
			elif g.hp<=.0 and !g.testing and !g.expedition:
				var home=g.outposts.post(g.BASE,0)
				if home:g.outposts.break_up(home,velocity,false,cause)
			if g.elapsed-g.hit_time>12:
				g.hit_time=g.elapsed
				g.mixbus.say("danger",true)
				g.inform("The hearth is under attack!   /   Space to return",4.)
			var axis=velocity.normalized()
			var edge=axis*(.823/maxf(.25,tower_reach(g.BASE-axis,g.BASE)))
			if !g.contact(g.BASE-edge,cause,velocity,1.51,.425 if cause=="punch" else .973):g.fx.burst(g.BASE,g.FIRE,1.)
			if cause!="punch":g.mixbus.spot("hit",g.BASE,.45,.18,510000)
		_:
			var before=o.hp
			g.hurt(o,amount,false,velocity,cause)
			if kind=="unit" and cause=="punch" and o.hp>0.:stagger(o,before,velocity)


# Positions are only a broad phase. Exact overlaps still read the live
# unit, in roster order, after each preceding unit's move in this tick.
var crowd=PackedVector2Array()
var in_step=false
# Each fighter stamps four adjacent cells in roster order. The query grid is
# shifted half a cell, so a single lookup covers its .912 avoidance radius.
# The same order matters for route turns, passing and floating point pushes.
const CELL_SCALE=.545
const NO_NEIGHBOURS=[]
const CELLS=[Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]
var cells={}
var indexed=false
var has_echo=false
var stamp_count=-1
var next_step={}
func cell(p:Vector2)->Vector2i:
	return Vector2i(floori(p.x*CELL_SCALE),floori(p.y*CELL_SCALE))

func crowd_snapshot():
	var list:Array=g.units.duplicate()
	# Buckets are sorted roster indices. Consecutive snapshots usually
	# differ only at the few cell boundaries crossed between ticks.
	if stamp_count==list.size() and stamp_count>=76 and crowd.size()==stamp_count:
		indexed=true
		has_echo=false
		for i in list.size():
			var unit:Dictionary=list[i]
			if unit.role=="echo":has_echo=true
			if crowd[i]!=unit.p:moved(unit,i)
		in_step=true
		return list
	stamp_count=list.size()
	crowd.resize(list.size())
	# Below this point a flat scan is cheaper than stamping the grid.
	indexed=list.size()>=76
	if indexed:
		cells.clear()
		has_echo=false
		for i in list.size():
			var p:Vector2=list[i].p
			if list[i].get("role","")=="echo":has_echo=true
			crowd[i]=p
			var key:=cell(p)
			for offset:Vector2i in CELLS:
				var q:=key+offset
				if !cells.has(q):cells[q]=[]
				cells[q].append(i)
	else:
		for i in list.size():crowd[i]=list[i].p
	in_step=true
	return list

func moved(u:Dictionary,i:int):
	if !indexed:
		crowd[i]=u.p
		return
	var p:Vector2=u.p
	if crowd[i]!=p:
		var old:=cell(crowd[i])
		var key:=cell(p)
		if old!=key:
			for offset:Vector2i in CELLS:
				cells[old+offset].erase(i)
			for offset:Vector2i in CELLS:
				var q:=key+offset
				if !cells.has(q):cells[q]=[]
				var bucket:Array=cells[q]
				bucket.insert(bucket.bsearch(i),i)
	crowd[i]=p

func close_indices(p:Vector2)->Array:
	return cells.get(Vector2i(floori(p.x*CELL_SCALE+.5),floori(p.y*CELL_SCALE+.5)),NO_NEIGHBOURS)

func crowd_clear():
	in_step=false
	indexed=false

# ---- The same loop in C++ (native/ArmyKernel.cpp), on the same dictionaries.
# Ordinary fighters stay in the kernel. It calls back here, at the same point
# of the roster, for every blow, order, new route, hero, worker and passenger.
# "script_army" in a test run keeps this file's own loop for comparison.
var army=null
var army_ready=false
var army_relief=-1
func enlist():
	army_ready=true
	if !ClassDB.class_exists("ArmyKernel"):return
	var args=OS.get_cmdline_user_args()
	if "--test-run" in args and "script_army" in args:return
	army=ClassDB.instantiate("ArmyKernel")
	w.quick=null
	if army and !army.bind(self,g,w,g.mixbus,w.nav,float(w.R),bool(g.expedition),float(reach({"role":"guardian"})),float(REACH.slinger)):army=null
	if army and army.has_method("sides"):army.sides(kin[0],kin[1],kin[2],kin[3],g.shared)
	elif g.shared:army=null
	w.army=army

func kernel_advance(dt:float):
	if army_relief!=w.relief:
		army_relief=w.relief
		w.quick=army if army.ground(w._samples) else null
	var size:int=g.units.size()
	indexed=size>=76
	var stagger:bool=indexed and size>=105 and g.mission!=null and g.mission.front.active()
	var previous:Dictionary=next_step
	if stagger or !previous.is_empty():next_step={}
	var mix=g.mixbus
	# 1: the kernel follows each running clip. 2: an instanced crowd has its own
	# clock, so ask the mixer about half of the walkers each tick.
	var heard:int=0
	if !mix.muted and mix.vol>.001 and mix.effects>.001 and mix.altitude_gain>=.08:heard=2 if g.get("crowd") else 1
	# Slack Water freezes whole armies. Only the script knows who is held.
	var worship=g.get("worship")
	army.by_hand(worship!=null and worship.slack.on)
	in_step=true
	army.advance(dt,g.tick_count,stagger,g.mission.state.clock&1 if stagger else 0,previous,next_step,g.climate.state.z>.32,mix.clock,heard)
	crowd_clear()

func kernel_step(u,dt):g.step_unit(u,dt)
func kernel_shore(u,dt,ground):ashore(u,dt,ground)
func kernel_route(u):g.reroute(u)
func kernel_run(u,previous,dt):travel_pose(u,true,false,previous,dt)
func kernel_steer(u,bias,dt):
	var driver=motion(u)
	if driver:driver.steer(bias,dt)
func kernel_guard(u)->bool:return UnitMotion.guard_pose(u)
func kernel_idle(u):
	if !idling(u):idle(u)
func kernel_sway(u,push,dt):
	if u.get("pull",-9)>=g.tick_count-1:return
	var driver=motion(u)
	if driver:driver.balance(push,dt)
func kernel_pray(u,dt):
	if g.council:g.council.pose(u,dt)
func kernel_print(u):w.foot(u)

func advance(dt:float):
	if !army_ready:enlist()
	if army:
		kernel_advance(dt)
		return
	var list:Array=crowd_snapshot()
	var stagger:bool=indexed and list.size()>=105 and g.mission!=null and g.mission.front.active()
	var previous:Dictionary=next_step
	if stagger or !previous.is_empty():next_step={}
	var parity:int=g.mission.state.clock&1 if stagger else 0
	for i in list.size():
		var u:Dictionary=list[i]
		if u.hp<=0:continue
		var delta:=dt
		# Stagger only the reinforcement ranks at 20 Hz. Commands, magic,
		# projectiles, airborne reactions and the regular army stay at 40 Hz.
		# A deferred actor gets its exact unspent dt even when the fight ends.
		if u.has("front"):
			if previous.has(u.id):delta+=dt
			elif stagger and (u.id&1)==parity and u.role in ["guardian","slinger"] and !u.panic and !u.ragdoll and !u.ship and !u.garrison and !u.transport and !u.trance and u.air<=.0 and u.drown<=.0 and u.stun<=.0 and (!u.delay or u.delay>dt) and !u.order:
				next_step[u.id]=true
				continue
		g.step_unit(u,delta)
		if crowd[i]!=u.p:moved(u,i)
	crowd_clear()

# Feet on a closed cell, a house corner or a cliff edge. Step back to open
# ground. Someone nudged off their line would then walk into the same corner
# again, and be put back again, for ever: the step back is longer than the
# step forward. This held the traveller of mission 10 a few paces from home.
# So also take the road up again from the middle of the open cell. From there
# every leg runs along the grid the road was found on.
func ashore(u,dt,ground):
	var shore=w.nearest(u.p,4)
	if shore==null or ground<.0:return
	u.p=u.p.move_toward(shore,dt*2.7)
	if u.index>=u.route.size():return
	var cell0=Vector2((u.p*2).round())*.5
	if !w.passable(cell0):
		cell0=w.nearest(u.p,4)
		if cell0==null:return
	if u.route[u.index].is_equal_approx(cell0):return
	var road=w.path(u.p,u.goal)
	if road.is_empty():return
	road.insert(0,cell0)
	u.route=road
	u.index=0

# A marching unit owns its route. Steer around a planted neighbour on
# clear ground instead of pushing them ahead like a moving wall. Keep a
# strictly positive component along the route, including in narrow gaps.
func clear_pass(a:Vector2,b:Vector2)->bool:
	var n=ceili(a.distance_to(b)/.12)
	for k in range(1,n+1):
		if !w.passable(a.lerp(b,float(k)/n)):return false
	return true

func pass_step(u,step:Vector2,travel:float)->Vector2:
	if army and in_step:return army.pass_step(u,step,travel)
	var here:Vector2=u.p
	var straight:=here.move_toward(step,travel)
	var v:=step-here
	if v.length_squared()<.0049 or !in_step or crowd.size()!=g.units.size():return straight
	var ahead:=v.normalized()
	var across:=ahead.orthogonal()
	var nearest:=.795
	var give:=.0
	for i:int in (close_indices(here) if indexed else crowd.size()):
		var delta:Vector2=crowd[i]-here
		if delta.length_squared()>.83:continue
		var dist:=delta.dot(ahead)
		if dist<=.0 or dist>=nearest:continue
		var side:=delta.dot(across)
		if absf(side)>.412:continue
		var other:Dictionary=g.units[i]
		if other.id==u.id or other.moving or other.hp<=.0 or other.ship or other.garrison or other.air>.0 or other.ragdoll:continue
		if u.foe==other.id and u.foe_type=="unit":continue
		var clear=.392 if (u.hero or other.hero) else .326
		if absf(side)>=clear:continue
		if other.p.distance_squared_to(step)<clear*clear:
			# A turn on the navigation grid can lie inside the bystander's
			# stance. Curve that corner outwards. Never change the destination.
			if u.index+1>=u.route.size():continue
			var offset:Vector2=step-other.p
			var away=offset.normalized() if offset.length_squared()>.0001 else across
			var around=other.p+away*(clear+.112)
			var next_point:Vector2=u.route[u.index+1]
			if !clear_pass(here,around) or !clear_pass(around,next_point) or !keeps_dry(here,around):continue
			u.route[u.index]=around
			step=around
			v=step-here
			straight=here.move_toward(step,travel)
			ahead=v.normalized()
			across=ahead.orthogonal()
			dist=delta.dot(ahead)
			side=delta.dot(across)
			if absf(side)>=clear:continue
		nearest=dist
		var dodge=signf(side) if absf(side)>.004 else (1. if u.id%2 else -1.)
		give=-dodge*minf(1.37,(clear-absf(side))/maxf(.106,dist)*1.57)*(1.-smoothstep(.52,.795,dist))
	if absf(give)<.008:return straight
	var dir=(ahead+across*give).normalized()
	var goal=here+dir*travel
	if w.passable(goal) and w.passable(here+dir*minf(.19,v.length())) and keeps_dry(here,goal):return goal
	return straight

# An open cell of the navigation grid can have a corner under water, deep enough
# to drown in. Where people make room for each other in a shared match, nobody
# steps from the beach into the sea; out of the water is always allowed.
# native/ArmyKernel.cpp keepsDry is the same rule.
func keeps_dry(from:Vector2,to:Vector2)->bool:
	if !g.shared:return true
	var low:float=w.altitude(to)
	return low>=-.016 or low>=w.altitude(from)

func separate(u:Dictionary,dt:float):
	# Shoulder to shoulder at the bar of a prison (prison.gd).
	if u.get("pull",-9)>=g.tick_count-1:return
	var t0=Time.get_ticks_usec() if profile_enabled else 0
	var p:Vector2=u.p
	var push:=Vector2.ZERO
	# Resolve overlaps between settled units only. A passing worker
	# takes their own avoidance step even against a rival.
	# Keep the navigator's feet at the cast origin while her friends
	# pass. A hostile hit and all airborne motion retain their force.
	var planted=u.get("hero",false) and g.tribes.led(u.team) and u.get("spell_left",.0)>.0
	var anchored=planted or u.get("role","")=="hand" and u.swing>.0 and u.index>=u.route.size() and p.distance_squared_to(u.work_p)<.0025 and u.task in ["repair","build","wood"]
	var list:Array=g.units
	if army and in_step:push=army.press(u,bool(anchored))
	# Death, summons or a standalone step can change the unit array.
	# In that case the live list is the only authoritative reference.
	elif in_step and list.size()==crowd.size():
		for i:int in (close_indices(p) if indexed else crowd.size()):
			if p.distance_squared_to(crowd[i])>=.48:continue
			var other:Dictionary=list[i]
			if other.id==u.id or other.ship or other.garrison or other.moving or other.ragdoll or other.hp<=.0 or (anchored and kin[other.team]==kin[u.team]):continue
			var sep:Vector2=p-other.p
			var space:float=separation(u,other)
			if sep.length_squared()<space*space:push+=sep.normalized()*(space-sep.length())
	else:
		for other in list:
			var sep:Vector2=p-other.p
			if sep.length_squared()>=.48:continue
			if other.id==u.id or other.ship or other.garrison or other.moving or other.ragdoll or other.hp<=.0 or (anchored and kin[other.team]==kin[u.team]):continue
			var space:float=separation(u,other)
			if sep.length_squared()<space*space:push+=sep.normalized()*(space-sep.length())
	if push!=Vector2.ZERO:
		var nxt:Vector2=p+push*dt*4.
		if w.passable(nxt) and keeps_dry(p,nxt):
			u.p=nxt
			if (nxt-p).length_squared()>dt*dt*.009 and !u.ragdoll and u.stun<=.0:
				var driver=motion(u)
				if driver:driver.balance(nxt-p,dt)
	if profile_enabled:sampled("separate",t0)

func separation(u:Dictionary,o:Dictionary)->float:
	if u.attack_style=="guardian" or o.attack_style=="guardian":
		if kin[u.team]!=kin[o.team]:return .302
		if u.auto_chase or o.auto_chase or u.foe or o.foe:return .328
	return .688
