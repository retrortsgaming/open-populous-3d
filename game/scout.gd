extends RefCounted

# The battle scout: one balloon with one archer of ours in the basket. Never
# register it as a ferry, an army slot, a combat target or a gate occupant: it
# shoots, but nobody can shoot it down. The 40 Hz simulation owns its route, its
# aim and its arrows. What is drawn lies between the last two ticks, so it glides
# at any frame rate and at any game speed.
const CRUISE=4.62
const ACCEL=3.87
const BRAKE=5.56
const FIELD=9.75
const TICK=.025
# Turning: how fast at most, and how fast that may change.
const SWING=1.15
const SWING_UP=2.3
const NOSE=1.38
# Room between the basket and the land, looked for LOOKS times AHEAD seconds ahead.
const BERTH=1.4
const AHEAD=.17
const LOOKS=20
# How fast it can climb or sink, and how fast that may change.
const RISE=3.4
const LIFT_UP=7.
# One arrow of an ordinary archer, but only every 3.2 seconds instead of 1.94.
const SHOT=13.
const RELOAD=3.2
const RANGE=6.2
const DRAW=.575
const CAST=.938
const CLOSE=1.15
# Told to attack somebody it stops at this distance.
const HOLD=4.3
const SIZE=1.49
const FLOOR=.068*SIZE
const ARCHER=.299
const CALLER=840000
var g
var w
var p=Vector2.ZERO
var velocity=Vector2.ZERO
var target=null
var lift=3.04
var climb=.0
var hurdle=.0
var bearing=1.4
var spin=.0
var selected=false
# The archer: where they look, whom at, and the bow.
var aim=.0
var foe=0
var foe_kind=""
var prey=0
var prey_kind=""
var clock=.8
var draw=.0
var cast=.0
var slot=2
var scan=.0
var shots=0
# How often the land had to push the basket up. Only a test looks.
var bumps=0
var pace=.0
var pace_was=.0
# The tick before this one: place, height, bearing, aim.
var was=[]
# Land under the basket, only for the camera: a bumpy hill must not shake it.
var soil=.0
var soil_was=.0
var trail=null
var archer
var moving:bool:
	get:
		return target!=null and (p!=target or velocity!=Vector2.ZERO)
var radius:float:
	get:return reach()

func _init(game):
	g=game
	w=g.world
	patrol(g.elapsed)
	settle()

func settle():
	soil=maxf(.0,w.altitude(p))
	soil_was=soil
	pace=clampf(velocity.length()/CRUISE,.0,1.)
	pace_was=pace
	trail=null
	was=[p,lift,bearing,aim]

func patrol(t):
	var route=t*.032
	p=w.BASE+Vector2(8.7*cos(route)+1.4,6.9*sin(route)-1.96)
	bearing=wrapf(1.4+.16*route,-PI,PI)
	velocity=Vector2(-8.7*sin(route)*cos(p.y/w.R),6.9*cos(route))*.032
	# Over hills it follows their long line, not every bump, and has room to start.
	var land=.0
	for i in 9:
		var a=route+(i-4)*.035
		land+=w.altitude(w.BASE+Vector2(8.7*cos(a)+1.4,6.9*sin(a)-1.96))/9.
	lift=maxf(w.altitude(p)+BERTH,maxf(land+BERTH+.35,3.04+.26*sin(t*.71)))
	climb=.0
	hurdle=.0
	spin=.0

# Positions are wrapped map coordinates. Speeds are actual metres per
# second in the local tangent plane, including near the northern islands.
func advance(v):
	return Vector2(wrapf(p.x+v.x/maxf(.16,cos(p.y/w.R)),-w.span*.5,w.span*.5),clampf(p.y+v.y,-w.latitude_cap,w.latitude_cap))

func separation(point):
	return Vector2(wrapf(point.x-p.x,-w.span*.5,w.span*.5)*cos(p.y/w.R),point.y-p.y)

func step(dt):
	was=[p,lift,bearing,aim]
	soil_was=soil
	pace_was=pace
	_fly(dt)
	# The basket hangs back a little while it hurries. Never at once.
	pace=lerpf(pace,clampf(velocity.length()/CRUISE,.0,1.),1.-exp(-dt*3.))

func _fly(dt):
	hunt()
	if target==null:
		patrol(g.elapsed)
		_soil(dt)
		battle(dt)
		return
	if moving:
		var delta=separation(target)
		var gap=delta.length()
		var speed=minf(CRUISE,minf(gap*4.92,sqrt(2.*BRAKE*gap)))
		# In front of a wall it slows down until it is high enough to cross it.
		speed*=clampf(1.-hurdle*.8,.12,1.)
		var aim0=delta.normalized()*speed
		var slowing=velocity.dot(aim0)<velocity.length_squared()
		velocity=velocity.move_toward(aim0,dt*(BRAKE if slowing else ACCEL))
		if gap<.000163 and velocity.length_squared()<.000001:
			p=target
			velocity=Vector2.ZERO
			if selected and !prey:
				g.mixbus.fx("click",.22)
				g.inform("Battle scout   /   "+hint(),3.6)
		else:p=advance(velocity*dt)
	_turn(dt)
	_rise(dt)
	_soil(dt)
	battle(dt)

# The basket swings round like something heavy: it gathers way and loses it again.
func _turn(dt):
	var want=.0
	if velocity.length_squared()>.09:
		want=clampf(angle_difference(bearing,atan2(velocity.x,velocity.y)+NOSE)*1.5,-SWING,SWING)
	spin=move_toward(spin,want,dt*SWING_UP)
	bearing=wrapf(bearing+spin*dt,-PI,PI)

# Climb before a ridge is reached and sink slowly behind it, on a spring that
# never jumps. The last line only ever acts when the land itself is thrown up.
func _rise(dt):
	var floor0=maxf(.0,w.altitude(p))
	var ridge=floor0+BERTH+.08
	hurdle=.0
	if moving:
		# The way it will really fly, bend and all, in steps of AHEAD seconds.
		var at=separation(target)
		var go=velocity
		var here=Vector2.ZERO
		for i in LOOKS:
			var left=at-here
			var gap=left.length()
			go=go.move_toward(left/maxf(.001,gap)*minf(CRUISE,sqrt(2.*BRAKE*gap)),AHEAD*ACCEL)
			here+=go*AHEAD
			var need=w.altitude(advance(here))+BERTH
			ridge=maxf(ridge,need+.25)
			hurdle=maxf(hurdle,need-lift-RISE*.7*AHEAD*(i+1))
	var high=maxf(ridge,3.04+.26*sin(g.elapsed*.71))
	var pull=3.4 if high>lift else 1.7
	climb=clampf(climb+clampf(pull*pull*(high-lift)-2.*pull*climb,-LIFT_UP,LIFT_UP)*dt,-RISE,RISE)
	lift+=climb*dt
	if lift<floor0+BERTH:
		bumps+=1
		lift=floor0+BERTH
		climb=maxf(climb,.0)

func _soil(dt):
	soil=lerpf(soil,maxf(.0,w.altitude(p)),1.-exp(-dt*1.5))

# How far the drawn moment lies between the last two ticks. After a slow frame a
# tick can be owed: then the same line is simply drawn on.
func part()->float:
	return clampf(g.step_bank/TICK,.0,2.5)

func drawn_place(f:float)->Vector2:
	var a:Vector2=was[0]
	return Vector2(wrapf(a.x+wrapf(p.x-a.x,-w.span*.5,w.span*.5)*f,-w.span*.5,w.span*.5),a.y+(p.y-a.y)*f)

func pose(_t=.0):
	var f=part()
	var axis=w.frame(drawn_place(f))
	var swivel=axis.rotated(axis.y,was[2]+angle_difference(was[2],bearing)*f)
	var bank=lerpf(pace_was,pace,f)
	var now=g.elapsed+(f-1.)*TICK
	var lean=swivel.rotated(axis.x,sin(now*1.7)*.038).rotated(swivel.z,-bank*.046)
	return Transform3D(lean.orthonormalized().scaled(Vector3.ONE*SIZE),axis.y*(w.R+lerpf(was[1],lift,f)))

func focus_point():
	var f=part()
	var at=drawn_place(f)
	var offset=clampf((lerpf(was[1],lift,f)+1.16-lerpf(soil_was,soil,f))*.688,1.22,4.14)
	var v=-Vector2(sin(g.yaw),cos(g.yaw))*offset
	var point=Vector2(at.x+v.x/maxf(.16,cos(at.y/w.R)),clampf(at.y+v.y,-w.latitude_cap,w.latitude_cap))
	# Avoid a globe-wide pan when following across the longitude seam.
	point.x=g.centre.x+wrapf(point.x-g.centre.x,-w.span*.5,w.span*.5)
	return point

# Where the camera has to aim during a frame of dt seconds so that it glides
# behind the balloon at one distance, however uneven the frames are. Aiming at the
# balloon itself makes the gap breathe with every long and short frame.
func follow_point(dt:float)->Vector2:
	var now:Vector2=focus_point()
	if trail==null or dt<=.0 or now.distance_to(trail)>4.:
		trail=now
		return now
	var step0:Vector2=now-trail
	step0.x=wrapf(step0.x,-w.span*.5,w.span*.5)
	trail=now
	var e=exp(-dt*9.)
	return now+step0*(e/(1.-e)-1./(dt*9.))

# --- the archer -------------------------------------------------------------

# From up there an arrow carries farther, by the same rule as a power from a hill.
func reach()->float:
	return RANGE*(1.+minf(.22,maxf(.0,lift-1.2)*.0373))

func quiet()->bool:
	return g.combat==null or g.state!="play" or (g.mission!=null and g.mission.truce())

func valid(o,kind)->bool:
	if o==null or o.team!=(-1 if kind=="wolf" else 1) or o.hp<=.0:return false
	if kind=="unit" and (o.ship or o.garrison or o.get("home_phase",0) or o.veil or o.untouchable or o.get("drown",.0)>.0):return false
	return true

func within(o)->bool:
	var d=separation(o.p).length_squared()
	return d>CLOSE*CLOSE and d<reach()*reach()

func choose():
	foe=0
	var best=INF
	if prey:
		var o=g.combat.resolve(prey_kind,prey)
		if valid(o,prey_kind) and within(o):
			foe=prey
			foe_kind=prey_kind
			return
	var army=g.combat.army
	if army:army.sync()
	var wide=pow(reach()/maxf(.16,cos(p.y/w.R)),2.)
	var i=-1
	while true:
		i=army.near(i+1,p,wide) if army else i+1
		if i<0 or i>=g.units.size():break
		var o=g.units[i]
		if !valid(o,"unit") or !within(o):continue
		var d=separation(o.p).length_squared()
		if d<best:
			best=d
			foe=o.id
			foe_kind="unit"
	if foe:return
	if g.fleet:
		for o in g.fleet.items:
			if !valid(o,"craft") or !within(o):continue
			var d=separation(o.p).length_squared()
			if d<best:
				best=d
				foe=o.id
				foe_kind="craft"
	if foe:return
	if g.wildlife:
		for o in g.wildlife.wolves:
			if g.wildlife.gone(o) or !valid(o,"wolf") or !within(o):continue
			var d=separation(o.p).length_squared()
			if d<best:
				best=d
				foe=o.id
				foe_kind="wolf"
	if foe:return
	for o in g.climate.towers:
		if !valid(o,"tower") or !within(o):continue
		var d=separation(o.p).length_squared()
		if d<best:
			best=d
			foe=o.id
			foe_kind="tower"

func facing_to(q:Vector2)->float:
	var d=separation(q)
	return atan2(d.x,d.y)

func feet()->Vector3:
	return w.up(p)*(w.R+lift+FLOOR)

func battle(dt):
	clock=maxf(.0,clock-dt)
	cast=maxf(.0,cast-dt)
	scan=maxf(.0,scan-dt)
	var o=null
	if quiet():
		foe=0
		draw=.0
	else:
		if foe:
			o=g.combat.resolve(foe_kind,foe)
			if !valid(o,foe_kind) or !within(o):
				foe=0
				o=null
			elif foe_kind=="wolf" and foe!=prey and draw<=.0 and scan<=.0:
				# A wolf is let go as soon as people or a boat come within reach.
				scan=.2
				choose()
				if foe_kind=="wolf":foe=o.id
				else:o=g.combat.resolve(foe_kind,foe)
		if !foe and scan<=.0:
			scan=.2
			choose()
			if foe:o=g.combat.resolve(foe_kind,foe)
	var want=facing_to(o.p) if o else wrapf(bearing-NOSE,-PI,PI)
	var gap=angle_difference(aim,want)
	aim=wrapf(aim+clampf(gap*(1.-exp(-dt*7.)),-dt*4.2,dt*4.2),-PI,PI)
	if draw>.0:
		draw=maxf(.0,draw-dt)
		if draw<=.0:
			if o:loose(o)
			else:clock=minf(clock,.6)
		return
	if o and clock<=.0 and cast<=.0 and absf(gap)<.2:
		var arrows=g.combat.arrows
		var from=feet()+w.up(p)*.42
		slot=g.craft.solve.choose(arrows.angle(from,arrows.lead(from,o,foe_kind,arrows.ARROW_SPEED,.386),"arrow"))
		draw=DRAW
		cast=CAST
		clock=RELOAD
		if archer:
			archer.grip.released=false
			archer.grip.tip_pitch=g.craft.solve.BINS[slot]

func loose(o):
	var arrows=g.combat.arrows
	if archer:archer.grip.release_arrow()
	var frame0=w.frame(p).rotated(w.up(p),aim)
	var from=feet()+arrows.muzzle_local(frame0,slot,ARCHER)
	var to=arrows.lead(from,o,foe_kind,arrows.ARROW_SPEED)
	shots+=1
	g.mixbus.spot("launch",p,.42,.19,CALLER)
	arrows.flight(from,to,arrows.loft(from,to,"arrow"),arrows.ARROW_SPEED,foe_kind,o.id,"arrow",SHOT,0,CALLER,Color("609dff"))

# An order to attack: fly within range of that one foe and stay there.
func hunt():
	if !prey:return
	var o=g.combat.resolve(prey_kind,prey) if g.combat else null
	if !valid(o,prey_kind) or quiet():
		prey=0
		target=advance(velocity*velocity.length()/(2.*BRAKE))
		if selected:g.inform("Battle scout   /   "+hint(),2.4)
		return
	var d=separation(o.p)
	var far=d.length()
	if far>reach()-.5 or far<2.2 or (moving and velocity.length()>.4):
		target=_stand(o.p)

# On the line to the foe, HOLD metres short of it.
func _stand(q:Vector2)->Vector2:
	var d=separation(q)
	var way=d.normalized() if d.length()>.05 else Vector2.DOWN
	return advance(d-way*HOLD)

# The game's own archer stands in the basket. Built once the first soldier has
# taught the skeleton to idle and to run.
func board():
	var c=g.climate
	if archer or !c or !is_instance_valid(c.balloon) or !g.clips.has("guard"):return
	var old=c.scout_idle.get_parent()
	var model=g.asset("guardrun")
	c.balloon.add_child(model)
	model.name="Archer"
	model.scale=Vector3.ONE*(ARCHER/SIZE)
	model.position=Vector3(.0,FLOOR/SIZE,.0)
	var skin=model.find_children("*","MeshInstance3D")[0]
	g.skin(skin,"guard",0)
	skin.material_override=g.mats.crewguard0
	var anim=model.get_node("AnimationPlayer")
	var lib=anim.get_animation_library("")
	for id in ["idle","cast"]:
		if !lib.has_animation(id):lib.add_animation(id,g.clips.guard.get_animation(id))
	archer={"id":CALLER,"role":"slinger","hero":false,"team":0,"model":model,"anim":anim,"body":skin}
	g.craft.equip(archer)
	anim.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim.play("idle")
	old.free()
	c.scout_idle=anim
	c.scout_span=maxf(.01,anim.get_animation("idle").length)
	c.scout_mask=c.NearField.new(c.balloon,true,SIZE,SIZE)
	c.scout_meshes=c.scout_mask.components
	act(true)

# The pose is a function of the match clock, so a pause, a save and three times
# the speed all show the right moment of the draw.
var shown_at=.0
func act(fresh=false):
	if !archer or !is_instance_valid(archer.model):return
	var f=part()
	archer.model.rotation.y=angle_difference(was[2]+angle_difference(was[2],bearing)*f,was[3]+angle_difference(was[3],aim)*f)
	var now=g.elapsed+(f-1.)*TICK
	var dt=clampf(now-shown_at,.0,.1)
	shown_at=now
	if g.distance>62. and !fresh:return
	var anim=archer.anim
	var label="idle"
	var span:float=g.climate.scout_span
	var at=fposmod(now,2.*span)
	at=minf(at,2.*span-at)
	if cast>.0:
		label="loose"+str(slot)
		at=clampf(CAST-cast+(f-1.)*TICK,.0,CAST)
	if anim.current_animation!=label:anim.play(label,.14)
	if fresh or dt<=.0 or at<=dt:anim.seek(at,true)
	else:
		anim.seek(at-dt,false)
		anim.advance(dt/maxf(.01,anim.speed_scale))

# --- orders -----------------------------------------------------------------

func clear_aim():
	if g.armed!="" and g.get("journal_hook"):g.trace_intent("cancel")
	g.cancel_target()

func select():
	if g.state!="play" or g.front:return false
	if g.rally:g.rally.blur()
	if g.fleet:g.fleet.deselect()
	if g.village:g.village.selected=0
	g.combat.watch.focused=0
	g.chosen.clear()
	g.drag=null
	g.tracking=false
	clear_aim()
	selected=true
	g.mixbus.pick("scout")
	g.inform("Battle scout   /   Archer on board   /   Right-click to fly or attack",3.)
	return true

func follow():
	if g.front or g.state!="play":return
	if !selected and !select():return
	clear_aim()
	g.tracking=true
	g.focus=focus_point()
	trail=null
	g.zoom=17.
	g.inform("Following the battle scout   /   Right-click to fly or attack",2.4)

func deselect():
	if g.orders.busy:g.orders.unscout=true
	if !selected:return
	selected=false
	g.tracking=false

func dispatch(point):
	if g.front or g.state!="play" or !(point is Vector2) or !point.is_finite():return false
	var goal=Vector2(wrapf(point.x,-w.span*.5,w.span*.5),clampf(point.y,-w.latitude_cap,w.latitude_cap))
	if g.orders.hold("scout",goal):return true
	if g.get("journal_hook"):g.trace_intent("scout",goal)
	target=goal
	prey=0
	# On a red fighter, boat or lookout it is an attack. Houses are left to the army.
	var pair=g.foe_at(goal) if g.combat else []
	if !pair.is_empty() and pair[0]!="site" and valid(pair[1],pair[0]):
		prey_kind=pair[0]
		prey=pair[1].id
		foe=0
		scan=.0
		target=_stand(pair[1].p)
	if selected:
		g.mixbus.pick("move")
		g.inform("Battle scout attacks" if prey else ("Battle scout on its way" if moving else "Battle scout   /   "+hint()),1.72)
	return true

func hold():
	if !selected:return false
	if g.orders.hold("scout_hold"):return true
	var coast=velocity*velocity.length()/(2.*BRAKE)
	prey=0
	target=advance(coast)
	g.mixbus.pick("move")
	g.inform("Battle scout holds here",1.72)
	return true

func nearby(point):
	return separation(point).length_squared()<=FIELD*FIELD

func hint():
	if moving:
		var left=separation(target).length()
		return "Settling" if left<.14 else "Flying   "+str(ceili(left))+" m"
	var fighters=0
	var posts=0
	var craft=0
	for u in g.units:
		if u.team!=1 or u.hp<=.0 or u.ship or u.garrison or u.role=="echo" or u.veil or u.untouchable or u.drown>.0:continue
		if nearby(u.p):fighters+=1
	for t in g.climate.towers:
		if t.team==1 and t.hp>.0 and nearby(t.p):posts+=1
	if g.fleet:
		for c in g.fleet.items:
			if c.team==1 and c.hp>.0 and nearby(c.p):craft+=1
	if !fighters and !posts and !craft:return "No foes in sight"
	var info=[]
	if fighters:info.append(str(fighters)+(" foe" if fighters==1 else " foes"))
	if posts:info.append(str(posts)+(" tower" if posts==1 else " towers"))
	if craft:info.append(str(craft)+" craft")
	return ", ".join(info)

# Only visible clicks count. Test the envelope and the rope/basket
# separately, in projected pixels, with a small minimum at globe zoom.
# Does a frame drawn with the mouse touch the envelope or the basket?
func boxed(rect:Rect2)->bool:
	if g.front or g.state!="play" or !g.climate:return false
	var body=g.climate.balloon
	if !is_instance_valid(body) or !body.visible or g.climate.scout_fade>.73:return false
	for row in [[.141,.25],[1.57,.726]]:
		var at=body.position+body.basis.y*row[0]
		if g.cam.is_position_behind(at) or g.cam.global_position.dot(at.normalized())<w.R:continue
		var s=g.cam.unproject_position(at)
		if s.distance_to(s.clamp(rect.position,rect.end))<=g.cam.unproject_position(at+g.cam.basis.x*row[1]).distance_to(s):return true
	return false

func at_screen(cursor):
	if g.front or g.state!="play" or !g.climate:return false
	var body=g.climate.balloon
	if !is_instance_valid(body) or !body.visible or g.climate.scout_fade>.73:return false
	var cam=g.cam
	var base=body.position
	var up=body.basis.y
	var cap=base+up*1.57
	if cam.is_position_behind(cap) or cam.is_position_behind(base):return false
	var a=cam.unproject_position(cap)
	var b=cam.unproject_position(base+up*.141)
	var r=maxf(8.,a.distance_to(cam.unproject_position(cap+cam.basis.x*.726)))
	if cursor.distance_to(a)>r*1.16 and Geometry2D.get_closest_point_to_segment(cursor,a,b).distance_to(cursor)>maxf(7.,r*.47):return false
	# A mountain or the back of the globe can obscure a distant scout.
	var ground=w.pick(cam,cursor)
	if ground!=null:
		var cut=w.spot(ground)
		var eye=cam.position
		if eye.distance_to(cut)+.57<minf(eye.distance_to(base),eye.distance_to(cap)):return false
	return true

func snapshot():
	return {"p":p,"target":target,"velocity":velocity,"lift":lift,"bearing":bearing,"selected":selected,
		"climb":climb,"hurdle":hurdle,"spin":spin,"aim":aim,"lean":[pace_was,pace],"was":was.duplicate(),"foe":[foe_kind,foe],"prey":[prey_kind,prey],"bow":[clock,draw,cast,slot,scan]}

static func valid_point(v,span=256.,latitude_cap=57.):
	return v is Vector2 and v.is_finite() and absf(v.x)<=span*.5 and absf(v.y)<=latitude_cap

static func number(v,low:float,high:float)->bool:
	return (v is float or v is int) and is_finite(v) and v>=low and v<=high

static func valid_snapshot(row,span=256.,latitude_cap=57.):
	if !(row is Dictionary) or !row.has_all(["p","target","velocity","lift","bearing","selected"]):return false
	if !valid_point(row.p,span,latitude_cap) or (row.target!=null and !valid_point(row.target,span,latitude_cap)):return false
	if !(row.velocity is Vector2) or !row.velocity.is_finite() or row.velocity.length()>CRUISE+.01:return false
	if !(row.lift is float) or !is_finite(row.lift) or row.lift<1.38 or row.lift>24.:return false
	if !(row.bearing is float) or !is_finite(row.bearing) or absf(row.bearing)>PI+.001:return false
	# Everything below came with the archer. A save from before that has none of it.
	if !number(row.get("climb",.0),-60.,60.) or !number(row.get("hurdle",.0),.0,60.) or !number(row.get("spin",.0),-4.,4.) or !number(row.get("aim",.0),-3.15,3.15):return false
	if row.has("was"):
		var o=row.was
		if !(o is Array) or o.size()!=4 or !valid_point(o[0],span,latitude_cap):return false
		if !number(o[1],1.,24.) or !number(o[2],-3.15,3.15) or !number(o[3],-3.15,3.15):return false
	if row.has("lean"):
		var o=row.lean
		if !(o is Array) or o.size()!=2 or !number(o[0],.0,1.) or !number(o[1],.0,1.):return false
	for key in ["foe","prey"]:
		if !row.has(key):continue
		var o=row[key]
		if !(o is Array) or o.size()!=2 or o[0] not in ["","unit","craft","tower","wolf"] or !(o[1] is int) or o[1]<0:return false
	if row.has("bow"):
		var o=row.bow
		if !(o is Array) or o.size()!=5 or !number(o[0],.0,RELOAD) or !number(o[1],.0,DRAW) or !number(o[2],.0,CAST) or !number(o[3],0,9) or !number(o[4],.0,1.):return false
	return row.selected is bool

func restore(row):
	prey=0
	foe=0
	draw=.0
	cast=.0
	clock=.8
	scan=.0
	slot=2
	if row==null:
		target=null
		selected=false
		patrol(g.elapsed)
		settle()
		return true
	if !valid_snapshot(row,w.span,w.latitude_cap):return false
	p=row.p
	target=row.target
	velocity=row.velocity
	lift=row.lift
	bearing=row.bearing
	selected=row.selected
	climb=row.get("climb",.0)
	hurdle=row.get("hurdle",.0)
	spin=row.get("spin",.0)
	aim=row.get("aim",.0)
	foe_kind=row.get("foe",["",0])[0]
	foe=row.get("foe",["",0])[1]
	prey_kind=row.get("prey",["",0])[0]
	prey=row.get("prey",["",0])[1]
	if row.has("bow"):
		clock=float(row.bow[0])
		draw=float(row.bow[1])
		cast=float(row.bow[2])
		slot=int(row.bow[3])
		scan=float(row.bow[4])
	settle()
	if row.has("was"):was=row.was.duplicate()
	if row.has("lean"):
		pace_was=row.lean[0]
		pace=row.lean[1]
	if archer:
		archer.grip.released=draw<=.0
		archer.grip.tip_pitch=g.craft.solve.BINS[slot]
	act(true)
	return true
