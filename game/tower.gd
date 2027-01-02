extends RefCounted

# Lookouts keep one simulation clock and a separate, pivoting wooden
# quarrel launcher. Pitches are positive uphill. Negative team is neutral.
const LIMIT=5.52
const BLIND=1.486
const RELOAD=6.4
const SILL=2.183
const MOUNT=1.122
const AXIS=.199
const SHAFT=.524
const PITCH_MIN=-1.569
const PITCH_MAX=1.569
var g
var w
var kit
var arrows
var next_id=1
var registry={}
var hovered=0
var focused=0
var crew
var neutral
var fired=0
var logs=[]
var trace=false
# Presentation data belongs to this scene, never to a save file.
var last_pose={}
var stationary={}

func _init(game,ammo):
	g=game
	w=g.world
	kit=g.craft
	crew=preload("res://sentry.gd").new(game)
	arrows=ammo
	for t in g.climate.towers:register(t)

func register(t):
	if t.has("id"):return
	t.id=next_id
	next_id+=1
	registry[t.id]=t
	t.team=t.get("dye",int(t.red))
	t.origin_team=t.team
	t.clock=1.69+.23*((t.id*7)%10)
	t.hp=171.
	t.max=t.hp
	t.touched=-100.
	t.pan=t.p.angle_to_point(Vector2.ZERO if g.shared else (w.RED if !t.team else w.BASE))*-1.+PI*.5
	t.tilt=.0
	t.recoil=.0
	t.lock=0
	t.lock_kind="unit"
	t.aim_age=.0
	t.scan=.016*(t.id%7)
	t.acquired=false
	t.shots=0
	t.applied=false
	t.yaw_deflect=.0
	t.kick=.0
	t.kick_yaw=t.pan
	t.kick_max=.029
	t.drum=kit.spawn(t.tower,"drum")
	t.bow=kit.spawn(t.drum,"ballista")
	t.quarrel=kit.spawn(t.bow,"shaft")
	t.rest=t.tower.transform
	t.color_state=-4
	crew.prepare(t)
	sync_one(t)
	pose(t)

# Unlike the pre-existing neutral gate lookout, this emplacement is built
# by a faction. It can be attacked after a change of ownership. It never
# contributes bodies to the gate's occupation count.
func commissioned(t,s):
	t.gate=-1
	t.site=s.id
	if s.has("outpost"):
		t.outpost=s.outpost
		t.height=2.18*1.92*crew.size_factor(t)
		t.lamp.omni_range=6.9*crew.size_factor(t)
		t.node.transform=Transform3D(w.frame(t.p).scaled(Vector3.ONE*crew.size_factor(t)),w.spot(t.p,t.height))
		crew.armament(t)
		crew.locate(t)
	var factor=crew.size_factor(t)
	var facing=w.frame(s.p).rotated(w.up(s.p),s.angle)
	t.tower.transform=Transform3D(facing.scaled(Vector3.ONE*(2.18*factor)).scaled_local(Vector3(1.1,1.,1.)),w.spot(s.p))
	t.rest=t.tower.transform
	g.climate.seat_fire(t)
	crew.align(t)
	sync_one(t)
	last_pose.erase(t.id)
	pose(t)

func get_id(id):
	return registry.get(id)

func forget(t,fall=true):
	last_pose.erase(t.id)
	stationary.erase(t.id)
	if fall and t.get("gunner",0):crew.lost(t)
	if focused==t.id:focused=0
	if registry.get(t.id)==t:registry.erase(t.id)
	if hovered==t.id:hovered=0

func remove_silent(t,fall=false):
	g.rites.fires.detach("tower",t.id)
	w.unblock(t.p)
	if fall:
		for i in range(g.lab_sites.size()-1,-1,-1):
			var record=g.lab_sites[i]
			if record.id=="tower" and record.p.is_equal_approx(t.p):g.lab_sites.remove_at(i)
	forget(t,fall)
	g.climate.towers.erase(t)
	g.climate.lamps.erase(t)
	if is_instance_valid(t.tower):
		if fall and g.bodies:g.bodies.retire(t.tower)
		else:t.tower.queue_free()
	if is_instance_valid(t.node):t.node.queue_free()

func restore(t,saved):
	forget(t,false)
	# A save from before knows one archer only.
	t.mates=[]
	t.landed=[]
	t.side=0
	t.called=false
	t.aim_lock=0
	for key in saved:
		if t.has(key) and t[key] is Object:continue
		t[key]=saved[key].duplicate(true) if saved[key] is Array else saved[key]
	registry[t.id]=t
	next_id=maxi(next_id,t.id+1)
	t.color_state=-4
	t.applied=true
	crew.restore(t)
	sync_one(t)
	pose(t)

func sync_one(t):
	var side=t.origin_team
	if t.gate>=0:
		side=g.tribes.gate_owner(g.gates[t.gate])
	if t.get("site",0) and g.village:
		var s=g.village.registry.get(t.site)
		if s and s.state!="ruin":
			side=s.team
			t.hp=g.village.health(s)
			t.max=s.max
			t.touched=s.touched
	if t.team!=side:
		t.team=side
		t.lock=0
		t.aim_age=.0
		t.acquired=false
		t.scan=.0
	t.red=t.team==1
	if t.color_state==side:return
	var m=t.tower.get_child(0)
	if g.sight:g.sight.release_coat(m)
	if side<0:
		if !neutral:
			neutral=m.material_override.duplicate()
			neutral.set_shader_parameter("red",false)
			neutral.set_shader_parameter("banner",Vector3(.38,.248,.106))
		m.material_override=neutral
	else:
		var key="lantern"+(str(side==1) if side<2 else str(side))
		if !g.climate.materials.has(key):
			var dye=m.material_override.duplicate()
			dye.set_shader_parameter("red",side==1)
			dye.set_shader_parameter("banner",g.tribes.BANNER[side])
			g.climate.materials[key]=dye
		m.material_override=g.climate.materials[key]
	t.color_state=side

func jolt(t,amount,velocity=Vector2.ZERO,_cause="impact"):
	if amount<=.0 or !t or t.hp<=.0:return
	var impulse=clampf(.012+amount*.00121,.016,.062)
	t.kick_max=maxf(t.kick*t.kick_max,impulse)
	t.kick_yaw=atan2(velocity.x,velocity.y) if velocity.length_squared()>.0001 else t.pan+PI
	t.kick=1.

func damage(t,amount,velocity=Vector2.ZERO,cause="impact",shown=false):
	if t==null or !registry.has(t.id) or t.hp<=.0 or amount<=.0:return
	t.touched=g.elapsed
	if t.get("site",0) and g.village:
		var site=g.village.registry.get(t.site)
		if !site:return
		g.village.damage(site,amount,velocity,cause,shown)
		t.hp=site.hp
		if t.hp<=.0:forget(t)
		return
	t.hp=maxf(.0,t.hp-amount)
	if cause=="smoulder" and t.hp>.0:return
	if t.hp>.0:g.rites.fires.strike("tower",t,cause)
	jolt(t,amount,velocity,cause)
	if cause!="punch":g.mixbus.spot("hit",t.p,.383,.18,850000+t.id)
	if !shown and g.distance_gain(t.p)>.06:
		if cause=="punch":
			var dir=velocity.normalized()
			var touch=t.p-dir*(.495*crew.size_factor(t)/maxf(.25,g.combat.tower_reach(t.p-dir,t.p)))
			g.fx.burst(touch,Color("d99653"),.197,4,.427)
		else:g.fx.burst(t.p,g.GOLD,.405,5,.79)
	if t.hp>.0:return
	remove_silent(t,true)
	if g.get("bodies"):
		g.bodies.destroy(t.p,"watch",2.18,t.pan,velocity,maxi(0,t.team),cause)
	else:
		g.fx.burst(t.p,g.GOLD,1.43,18,.66)
		g.mixbus.spot("collapse",t.p,.58,.394,850000+t.id)
	if g.tribes.here(t.team):g.tribes.tell(t.team,"Lookout lost   /   Defend the approach",2.84)
	elif t.team>=0 and (!g.shared or g.tribes.is_enemy(g.me,t.team)) and g.distance_gain(t.p)>.09:g.tribes.tell(g.me,"Enemy lookout destroyed",1.94)

# The nearest lookout of an enemy of side.
func near(p,side=0,extra=.0):
	var best=null
	var d2=(.798+extra)*(.798+extra)
	for t in g.climate.towers:
		if !g.tribes.is_enemy(side,t.team) or t.hp<=.0:continue
		var d=t.p.distance_squared_to(p)
		if d<d2:
			best=t
			d2=d
	return best

func pick(screen):
	if g.front or g.state!="play":return null
	var found=null
	var best=1.
	var cam:Camera3D=g.cam
	for t in g.climate.towers:
		if t.hp<=.0 or (g.sight and g.sight.fraction(t.tower)>.8):continue
		var normal:Vector3=w.up(t.p)
		if normal.dot(cam.position)<=w.R-.1:continue
		var surface:float=w.R+maxf(.0,w.altitude(t.p))
		if cam.is_position_behind(normal*surface) or cam.is_position_behind(normal*(surface+t.height)):continue
		var factor:float=crew.size_factor(t)
		var crown:=normal*(surface+2.77*factor)
		var up:=cam.unproject_position(crown)
		var lower:=cam.unproject_position(normal*(surface+.195))
		var upper:=cam.unproject_position(normal*(surface+t.height*.94))
		var radius=clampf(up.distance_to(cam.unproject_position(crown+cam.basis.x*(.946*factor))),8.,160.)
		var d=screen.distance_to(Geometry2D.get_closest_point_to_segment(screen,up,upper))/radius
		d=minf(d,screen.distance_to(Geometry2D.get_closest_point_to_segment(screen,lower,up))/(radius*.518))
		if d<best:
			found=t
			best=d
	return found

func selected():
	if !g.expedition or !focused or !g.chosen.is_empty() or (g.fleet and g.fleet.current):return null
	var t=registry.get(focused)
	return t if t and t.team==g.row and t.hp>.0 else null

func focus(t):
	if !g.expedition or !t or t.team!=g.me or t.hp<=.0:return false
	if g.fleet:g.fleet.deselect()
	g.village.selected=0
	g.chosen.clear()
	g.cancel_target()
	focused=t.id
	g.mixbus.pick("tower")
	return true

func select_at(screen):
	var t=pick(screen)
	if !t or t.team!=g.me:return false
	# On the ground, prioritize a nearby soldier under the same cursor.
	var foot=g.position2(t.p,.195)
	if screen.distance_to(foot)<maxf(17.,920./g.distance):
		for u in g.units:
			if u.team!=g.me or u.ship or u.garrison or u.p.distance_squared_to(t.p)>4.:continue
			if g.position2(u.p,.46).distance_to(screen)<17:return false
	return focus(t)

func eligible(u):
	return crew.eligible(u)

func board(t,u,quiet=false):
	if !t or registry.get(t.id)!=t or !crew.board(t,u,quiet):return false
	t.relieved=false
	if g.tribes.here(u.team):focus(t)
	return true

# An idle archer beside an empty lookout of ours goes up without an order, as the
# rival's archers do. Never one who is selected, in a number group, on an errand
# or at a campfire, and never into a post the player has just emptied.
const CALL_RANGE=5.
const CALL_WAIT=6.
func volunteer(t,dt):
	if !g.expedition or !g.tribes.led(t.team) or t.gunner or t.hp<=.0 or t.get("relieved",false) or (g.mission and !g.mission.lets_volunteer()):return
	t.vacant=t.get("vacant",.0)+dt
	if t.vacant<CALL_WAIT:return
	t.vacant-=1.
	var who=null
	var best=CALL_RANGE*CALL_RANGE
	for u in g.units:
		if u.team!=t.team or u.role!="slinger" or !crew.eligible(u):continue
		var d=u.p.distance_squared_to(t.hatch_p)
		if d>=best or !spare(u):continue
		best=d
		who=u
	if who and crew.board(t,who):t.vacant=.0

func spare(u):
	if u.order or u.moving or u.index<u.route.size() or u.foe or u.pin or u.auto_chase or u.stun>.0 or !u.chain.is_empty() or u.get("egress") or u.get("mustered",false) or u.kneel or u.has("stay"):return false
	if g.shared:return !g.orders.waiting(u.id) # a selection is known on one PC only
	if g.chosen.has(u) or (g.mission and g.mission.is_guest(u)):return false
	for party in g.groups.values():
		if party.has(u):return false
	return true

# Everybody comes down, or only one of them.
func release(t,one=false):
	if !t or !registry.has(t.id):return false
	if g.orders.hold("leave_watch",null,"",one,t.id):return true
	if g.tribes.led(t.team):t.relieved=true
	if g.get("journal_hook"):g.trace_intent("leave_watch",null,"",one,t.id)
	return crew.release(t,one)

func call_archer(t):
	# As many of the selected archers as fit, the nearest first. The others wait
	# in front of it.
	var able=[]
	for u in g.chosen:
		if !eligible(u) or u.team!=t.team:continue
		var origin=g.rally.departure(u) if g.get("rally") else u.p
		able.append([origin.distance_squared_to(t.hatch_p),able.size(),u,origin])
	able.sort_custom(func(a,b):return a[0]<b[0] or (a[0]==b[0] and a[1]<b[1]))
	if able.is_empty():
		if !g.chosen.any(func(u):return crew.guard(u)):return false
		g.reject("They can't reach the ladder.")
		return true
	if crew.room(t)<=0:
		g.reject("This lookout is full: %d of %d archers."%[crew.count(t),crew.ROOM])
		return true
	var up=0
	var rest=[]
	var cut=true
	for row in able:
		if crew.room(t)<=0:rest.append(row[2])
		elif !w.path(row[3],t.hatch_p).is_empty():
			cut=false
			if board(t,row[2],up>0):up+=1
	if !up:g.reject("They can't reach the ladder." if cut else "Clear a dry path to the ladder.")
	elif up+rest.size()>1:
		for i in rest.size():
			g.waypoints.cancel(rest[i])
			g.combat.unpin(rest[i])
			if g.order(rest[i],crew.front(t,i),true):rest[i].stay=rest[i].goal
		var words="%d archers climb up"%up if up>1 else ("The Mage climbs up" if able[0][2].role=="mage" else "One archer climbs up")
		if !rest.is_empty():words+=". The lookout is full, %d wait%s in front"%[rest.size(),"s" if rest.size()==1 else ""]
		if g.tribes.here(t.team):g.tribes.tell(t.team,words+".",2.6)
	return true

func direct(screen):
	if g.chosen.is_empty():return false
	var t=pick(screen)
	if t==null:return false
	if t.team<0:
		if t.gate>=0:g.send(g.gates[t.gate].p);return true
		return false
	if t.team==g.row and g.expedition:
		var archers=g.chosen.any(func(u):return crew.guard(u))
		if archers and g.orders.hold("man_watch",null,"",false,t.id):return true
		if g.get("journal_hook") and archers:g.trace_intent("man_watch",null,"",false,t.id)
		return call_archer(t)
	if !g.tribes.is_enemy(g.row,t.team):return false
	if g.orders.hold("attack_watch",null,"",false,t.id):return true
	if g.get("journal_hook"):g.trace_intent("attack_watch",null,"",false,t.id)
	return g.combat.direct("tower",t)

func valid(t,o,kind):
	if !o:return false
	var d=o.p.distance_squared_to(t.p)
	if d>t.radius*t.radius or d<BLIND*BLIND or g.tribes.is_ally(o.team,t.team) or o.hp<=.0:return false
	if kind=="unit" and (o.ship or o.garrison or o.get("home_phase",0) or o.veil or o.untouchable or o.get("drown",.0)>.0):return false
	if d<5.29:
		# Longitude contracts at higher latitudes. Never lock a target
		# inside the firing ring, where the shaft cannot turn to face it.
		var local=w.frame(t.p).transposed()*(arrows.point(o,kind)-w.spot(t.p))
		if local.x*local.x+local.z*local.z<1.418:return false
	return true

func choose(t):
	if !g.combat.profile_enabled:
		monitor_choose(t)
		return
	var t0=Time.get_ticks_usec()
	monitor_choose(t)
	g.combat.sampled("watch_choose",t0)

func monitor_choose(t):
	t.lock=0
	t.lock_kind="unit"
	t.aim_age=.0
	var dmin=INF
	var army=g.combat.army
	var i:=-1
	if army:army.sync()
	while true:
		# The kernel names only those in range, in roster order.
		i=army.near(i+1,t.p,t.radius*t.radius) if army else i+1
		if i<0 or i>=g.units.size():break
		var o=g.units[i]
		if !valid(t,o,"unit"):continue
		var d=t.p.distance_squared_to(o.p)
		if o.role=="echo":d=.0
		if d<dmin:
			t.lock=o.id
			dmin=d
	if !t.lock and g.fleet:
		for o in g.fleet.items:
			if !valid(t,o,"craft"):continue
			var d=t.p.distance_squared_to(o.p)
			if d<dmin:
				t.lock=o.id
				t.lock_kind="craft"
				dmin=d
	# People and boats first. A wolf in reach is shot even if it hunts nobody.
	if !t.lock and g.get("wildlife"):
		for o in g.wildlife.wolves:
			if g.wildlife.gone(o) or !valid(t,o,"wolf"):continue
			var d=t.p.distance_squared_to(o.p)
			if d<dmin:
				t.lock=o.id
				t.lock_kind="wolf"
				dmin=d

# The launcher rolls on a circular track. Solve the line of fire from
# the tip of the loaded shaft, including its rise above the wooden rails.
# A gate outpost has a smaller footprint but a full-size archer. Raise
# its rotating arm and firing pivot together for overhead bow clearance.
func sill_at(factor):
	return SILL*factor+.67*(1.-factor)

func muzzle(radial,pivot,pitch,factor=1.):
	return pivot+radial.rotated(radial.x,-pitch)*(Vector3(.0,.052,SHAFT-.153)*factor)

func solution(t,o):
	if !g.combat.profile_enabled:
		return monitor_solution(t,o)
	var t0=Time.get_ticks_usec()
	var result=monitor_solution(t,o)
	g.combat.sampled("watch_solution",t0)
	return result

func monitor_solution(t,o):
	# A stationary archer on undisturbed land has the same trajectory
	# until the target moves. Terrain editing bypasses the cached arc.
	var anchored=t.lock_kind=="unit" and !o.moving and o.air<=.0 and w.edits.is_empty()
	if anchored:
		var old=stationary.get(t.id)
		if old and old[0]==o.p and old[1]==o.hero and old[2]==t.p and old[3]==w.revision:return old[4]
	var base:Basis=w.frame(t.p)
	var up:=base.y
	var factor=crew.size_factor(t)
	var p:Vector3=up*(w.R+maxf(.0,w.altitude(t.p))+(sill_at(factor)+AXIS*factor))
	var to=arrows.lead(p,o,t.lock_kind,arrows.BOLT_SPEED)
	var delta=base.transposed()*(to-p)
	var yaw=atan2(delta.x,delta.z)
	var radial=base.rotated(up,yaw)
	var pivot=p+radial.z*(MOUNT*factor)
	var pitch=arrows.angle(pivot,to,"volley")
	var at=muzzle(radial,pivot,pitch,factor)
	to=arrows.lead(at,o,t.lock_kind,arrows.BOLT_SPEED)
	var arc=arrows.loft(at,to,"volley")
	var front=radial.transposed()*(to-at+4.*arc)
	var elevation=atan2(front.y,front.z)
	var result=[yaw,elevation,at,to,arc]
	if anchored:stationary[t.id]=[o.p,o.hero,t.p,w.revision,result]
	return result

func loose(t,o,damage):
	var radial=w.frame(t.p).rotated(w.up(t.p),t.pan)
	var factor=crew.size_factor(t)
	var pivot=w.spot(t.p,(sill_at(factor)+AXIS*factor))+radial.z*(MOUNT*factor)
	var at=muzzle(radial,pivot,t.tilt,factor)
	var target=arrows.lead(at,o,t.lock_kind,arrows.BOLT_SPEED)
	var arc=arrows.loft(at,target,"volley")
	arrows.flight(at,target,arc,arrows.BOLT_SPEED,t.lock_kind,t.lock,"volley",damage,t.team,850000+t.id,g.tribes.glow(t.team,[g.CYAN,g.FIRE]))

func step(dt):
	if !g.combat.profile_enabled:
		monitor_step(dt)
		return
	var t0=Time.get_ticks_usec()
	monitor_step(dt)
	g.combat.sampled("watch_step",t0)

func monitor_step(dt):
	for t in g.climate.towers:
		sync_one(t)
		crew.step(t,dt)
		if !t.gunner:volunteer(t,dt)
		var before=t.clock
		t.clock=maxf(.0,t.clock-dt)
		t.scan-=dt
		t.recoil=maxf(.0,t.recoil-dt)
		t.kick=maxf(.0,t.kick-dt*2.7)
		if t.team<0 or t.hp<=.0 or (g.mission and g.mission.truce()):continue
		# From the end of pull to a seated bolt, matching pose(). No
		# fabricated reload when a watch post starts with a ready weapon.
		if t.shots>0 and before>.76 and t.clock<=.76:
			g.mixbus.spot("sx_windlass",t.p,.211,.629,850000+t.id)
		var o=g.combat.resolve(t.lock_kind,t.lock) if t.lock else null
		if !valid(t,o,t.lock_kind):
			t.lock=0
			t.aim_age=.0
			t.acquired=false
			if t.scan>.0:continue
			t.scan=.168+.01*(t.id%7)
			choose(t)
			if !t.lock:continue
			o=g.combat.resolve(t.lock_kind,t.lock)
			if !o:continue
		elif t.lock_kind=="wolf" and t.scan<=.0:
			# A wolf is let go as soon as people or a boat come within reach.
			t.scan=.168+.01*(t.id%7)
			var wolf=t.lock
			var aimed=t.aim_age
			choose(t)
			if t.lock_kind=="wolf":
				t.lock=wolf
				t.aim_age=aimed
			else:
				t.acquired=false
				o=g.combat.resolve(t.lock_kind,t.lock)
				if !o:continue
		if t.recoil>.284:continue
		var line=solution(t,o)
		t.pan=rotate_toward(t.pan,line[0],dt*2.77)
		t.tilt=rotate_toward(t.tilt,clampf(line[1],PITCH_MIN,PITCH_MAX),dt*2.36)
		var gap=absf(angle_difference(t.pan,line[0]))
		var pitch=absf(angle_difference(t.tilt,line[1]))
		t.acquired=gap<.041 and pitch<.055
		if !t.acquired:
			t.aim_age=.0
			continue
		t.aim_age+=dt
		# A lone archer shoots with the big bow. Several shoot for themselves.
		var paired=t.station=="manned" and crew.alone(t,t)
		if paired:crew.take_aim(t,o)
		if t.clock>.0 or t.aim_age<.193:continue
		if paired and t.aim_age<2.8 and crew.seeking(t):continue
		if trace:logs.append([t.id,o.id,g.elapsed,gap,pitch,t.aim_age,t.lock_kind])
		t.recoil=.584
		t.aim_age=.0
		t.clock=crew.pace(t,true) if paired else (7.25 if t.has("outpost") else RELOAD)
		t.shots+=1
		fired+=1
		var damage=5. if t.has("outpost") else (7. if g.expedition else 9.)
		if paired:crew.assist(t,o)
		loose(t,o,damage)
		var sound="volley" if g.mixbus.has_method("follow") else "launch"
		g.mixbus.spot(sound,t.p,.441,.19,850000+t.id)

func pose(t):
	if !is_instance_valid(t.tower):return
	var still=t.recoil<=.0 and t.kick<=.0 and !t.applied and w.edits.is_empty()
	if still:
		# The cord is slack above 2.38 s, loaded below .339 s.
		var stage=clampf(t.clock,.339,2.38)
		var key=last_pose.get(t.id)
		if key and key[0]==t.pan and key[1]==t.tilt and key[2]==stage and key[3]==t.team and key[4]==w.revision and key[5]==t.tower.transform and key[6]==t.p:return
		last_pose[t.id]=[t.pan,t.tilt,stage,t.team,w.revision,t.tower.transform,t.p]
	else:last_pose.erase(t.id)
	var base:Basis=w.frame(t.p)
	var up:=base.y
	var facing=base.rotated(up,t.pan)
	var wave=.0
	var knock=.0
	if t.recoil>.0:
		var age=.584-t.recoil
		wave=-sin(age*31.)*exp(-age*5.87)*.051
		knock=sin(clampf(age/.264,.0,1.)*PI)*.145
	var bend=.0
	if t.kick>.0:bend=sin((1.-t.kick)*9.66)*t.kick*t.kick*t.kick_max
	var factor=crew.size_factor(t)
	if !t.applied:t.rest=t.tower.transform
	var origin:Vector3=up*(w.R+maxf(.0,w.altitude(t.p)))
	var flex=Basis(facing.x,wave)
	if absf(bend)>.00001:flex=Basis(base.rotated(up,t.kick_yaw).x,bend)*flex
	if absf(wave)>.00001 or absf(bend)>.00001 or t.applied or !origin.is_equal_approx(t.tower.position):
		t.tower.transform=Transform3D(flex*t.rest.basis,origin)
		t.node.transform=Transform3D((flex*base).scaled(Vector3.ONE*factor),origin+flex*up*t.height)
		t.applied=absf(wave)>.00001 or absf(bend)>.00001
		if t.gunner:crew.sway(t,origin,flex)
	var radial=Transform3D((flex*facing).scaled(Vector3.ONE*factor),origin+flex*up*sill_at(factor))
	t.drum.transform=t.tower.transform.affine_inverse()*radial
	var barrel=Basis(Vector3.RIGHT,-t.tilt-.103*knock)
	t.bow.transform=Transform3D(barrel,Vector3(.0,AXIS,MOUNT)-barrel.z*knock)
	var load_in=1.-smoothstep(.339,1.01,t.clock)
	var pull=.189*(1.-smoothstep(.76,2.38,t.clock)) if t.team>=0 else .0
	t.bow.set_instance_shader_parameter("tension",pull)
	t.quarrel.visible=load_in>.001 and t.team>=0
	t.quarrel.scale=Vector3.ONE*(SHAFT/.944)
	var alpha=1.-smoothstep(.0,.72,load_in)
	t.quarrel.set_meta("shaft_alpha",alpha)
	if g.sight:g.sight.cut(t.quarrel,g.sight.fraction(t.tower),alpha)
	else:t.quarrel.transparency=alpha
	t.quarrel.position=Vector3(.0,.052-.096*(1.-load_in), .036-pull-.321*(1.-load_in))

func render():
	if !g.combat.profile_enabled:
		monitor_render()
		return
	var t0=Time.get_ticks_usec()
	monitor_render()
	g.combat.sampled("watch_render",t0)

func monitor_render():
	if neutral:neutral.set_shader_parameter("climate",g.climate.state)
	if !g.photo and g.armed=="" and g.state=="play" and (g.expedition or !g.chosen.is_empty()):
		var hit=pick(g.cursor)
		hovered=hit.id if hit else 0
	else:hovered=0
	for t in g.climate.towers:pose(t)
