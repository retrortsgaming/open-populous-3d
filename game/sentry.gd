extends RefCounted

# A lookout owns one reservation. An archer walks to a real, reachable
# ladder. The unit stays in the roster right through ascent and withdrawal.
const DECK=1.398
const TRACK=.767
const EDGE=1.061
const ASCENT=preload("res://bow_clips.gd").LADDER_SPAN
const DESCENT=2.86
const OUTPOST_SCALE=preload("res://village.gd").OUTPOST_SCALE
const OPEN_RANGE=5.52
const HELD_RANGE=7.45
var g
var w
var gear
var cedar

func _init(game):
	g=game
	w=g.world
	gear=g.craft

# Keep the crew full size. Only the lookout, its track and its weapons
# shrink. Sentries still need real hand, foot and arrow clearances.
func size_factor(t):
	return OUTPOST_SCALE if t.has("outpost") else 1.

func armament(t,held=false):
	if t.has("outpost"):
		t.radius=5.84 if held else 4.36
		t.volley_damage=9. if held else 5.
	else:
		t.radius=HELD_RANGE if held else OPEN_RANGE
		t.volley_damage=13. if held else (7. if g.expedition else 9.)

func prepare(t):
	t.gunner=0
	t.station=""
	t.climb=.0
	armament(t)
	t.step_angle=.0
	t.step_yaw=.0
	t.hatch=.0
	t.hatch_p=t.p
	t.standing=t.p
	t.hatch_rev=w.revision
	t.watch_elapsed=.0
	t.draw=.0
	if !g.expedition:return
	locate(t)
	scaffold(t)

# The stockade is a row of short panels. The walk grid only represents
# thick obstacles. Keep both the ladder feet and the last stride clear.
func buffer(center,p):
	var dist=2.
	for r in g.outposts.records:
		if !r.alive or r.p.distance_squared_to(p)>5.29:continue
		if r.kind=="stockade":
			var edge=Vector2.from_angle(-r.angle)*.522
			var foot=Geometry2D.get_closest_point_to_segment(p,r.p-edge,r.p+edge)
			dist=minf(dist,foot.distance_to(p)-.085)
			var rail=p.move_toward(center,.215)
			dist=minf(dist,Geometry2D.get_closest_point_to_segment(rail,r.p-edge,r.p+edge).distance_to(rail))
		else:dist=minf(dist,r.p.distance_to(p)-r.scale*.79)
	return dist

func locate(t):
	var best=INF
	var frame=w.frame(t.p)
	var origin=w.spot(t.p)
	var preference=atan2((g.BASE-t.p).x,(g.BASE-t.p).y)
	var reach=1.319*size_factor(t)
	for i in 28:
		var angle=preference+i*TAU/28.
		var p=w.coords(origin+frame.rotated(frame.y,angle).z*reach)
		if !w.passable(p) or w.altitude(p)<.12:continue
		var d=absf(w.altitude(p)-w.altitude(t.p))
		var gap=buffer(t.p,p)
		var rank=d+.045*absf(angle_difference(angle,preference))
		rank+=maxf(.0,.44-gap)*4.
		var step_out=p+(p-t.p).normalized()*.51
		rank+=maxf(.0,.335-buffer(t.p,step_out))*2.
		if !w.passable(step_out):rank+=.4
		if rank<best:
			best=rank
			t.hatch=angle
			t.hatch_p=p
	if best==INF:
		t.hatch=.0
		t.hatch_p=w.coords(origin+frame.z*reach)
	t.step_angle=t.hatch

# A closed hoop has no end caps between timbers. Neighbouring sectors
# use identical rim positions, so no sky appears through a seam at low
# camera angles, even during ballista recoil.
func band(center,r,rod,hue,n):
	var rim=[]
	for j in n:
		var phi=TAU*j/n
		var radial=Vector3(sin(phi),.0,cos(phi))
		for edge in 8:
			var section=TAU*edge/8.
			rim.append(center+radial*(r+cos(section)*rod)+Vector3.UP*(sin(section)*rod))
	for j in n:
		var base=8*j
		var next=8*((j+1)%n)
		var shade=hue.lerp(gear.DARK,.052+.041*sin(j*2.347))
		for edge in 8:
			var after=(edge+1)%8
			var part=shade.darkened(.112 if edge>=4 else .0)
			gear.face(rim[base+edge],rim[next+edge],rim[base+after],part)
			gear.face(rim[base+after],rim[next+edge],rim[next+after],part)

func timber():
	if gear.meshes.has("balcony"):return
	cedar=ShaderMaterial.new()
	cedar.shader=preload("res://lookout_wood.gdshader")
	gear.start("balcony")
	var n=22
	for i in n:
		var a=(i-.5)*TAU/n
		var b=(i+.5)*TAU/n
		var l=Vector3(sin(a),.0,cos(a))
		var r=Vector3(sin(b),.0,cos(b))
		var top=gear.LIGHT if i%3 else gear.WOOD
		var j=l*.187
		var k=r*.187
		var v=l*EDGE
		var u=r*EDGE
		gear.face(j,v,k,top)
		gear.face(k,v,u,top)
		gear.face(j,k,v-Vector3.UP*.036,gear.WOOD)
		gear.face(k,u-Vector3.UP*.036,v-Vector3.UP*.036,gear.WOOD)
		gear.stick(v-Vector3.UP*.022,u-Vector3.UP*.022,.041,gear.DARK,.041,5)
		gear.stick(j-Vector3.UP*.027,v-Vector3.UP*.027,.019,gear.DARK,.019,4)
		if i%2==0:
			gear.stick(l*.274-Vector3.UP*.487,l*.933-Vector3.UP*.053,.042,gear.WOOD,.037,5)
			var heel=l*.516+Vector3.UP*(.108-DECK)
			var nose=l*.452+Vector3.UP*(.488-DECK)
			gear.stick(heel,nose,.041,gear.WOOD,.037,5)
			gear.stick(heel.lerp(nose,.748),heel.lerp(nose,.864),.044,gear.BIND,.044,5)
		if i>0:
			var crest=Vector3.UP*.126
			gear.stick(v+crest,u+crest,.022,gear.LIGHT,.022,5)
			if i%2==1 or i==n-1:
				gear.stick(v-.049*Vector3.UP,v+crest*1.36,.028,gear.DARK,.03,5)
				gear.stick(v+crest*.69,v+crest*.942,.031,gear.BIND,.031,5)
	# The post tapers from .31 m at the lower brace anchor to .21 m
	# under the planks. Close those inner edges with continuous timber.
	band(Vector3.UP*.018,.244,.034,gear.DARK,n)
	band(Vector3.UP*.04,.245,.016,gear.BIND,n)
	band(Vector3.UP*(-.487),.318,.041,gear.WOOD,n)
	band(Vector3.UP*(.417-DECK),.461,.042,gear.DARK,n)
	band(Vector3.UP*(.376-DECK),.471,.026,gear.BIND,n)
	band(Vector3.UP*(.158-DECK),.499,.039,gear.DARK,n)
	gear.done("balcony").surface_set_material(0,cedar)
	gear.start("rungs")
	for i in [-1,1]:
		var d=Vector3.RIGHT*.145*i
		gear.stick(d+Vector3.UP*-.047,d+Vector3.UP*1.094,.026,gear.WOOD,.024,6)
		gear.stick(d+Vector3.UP*1.024,d+Vector3.UP*1.087,.027,gear.DARK,.027,6)
		for y in [1.015,1.074]:
			gear.stick(d+Vector3.UP*y,d+Vector3.UP*(y+.017),.029,gear.BIND,.029,7)
		for j in [1,4,8]:
			var end=d+Vector3.UP*(j/8.-.019)
			gear.stick(end,end+Vector3.UP*.038,.034,gear.BIND,.034,6)
	for i in range(1,9):
		var point=Vector3.UP*i/8.
		gear.stick(point-Vector3.RIGHT*.161,point+Vector3.RIGHT*.161,.017,gear.LIGHT,.017,6)
	gear.done("rungs")

func scaffold(t):
	timber()
	t.deck=gear.spawn(t.tower,"balcony")
	t.ladder=gear.spawn(t.tower,"rungs")
	align(t)

func align(t):
	# Fit the original flared foot inside the climbable cedar belts.
	# Quick outposts have no belts and retain the original shape.
	var shell=t.tower.get_child(0)
	var rise=(t.tower.basis*shell.basis).y.length()
	var base_y=t.tower.basis.y.length()*shell.position.y
	shell.set_instance_shader_parameter("sentry_frame",Vector2(base_y,rise))
	# Mount it in physical metres, despite the imported tower's local scale.
	var up=w.up(t.p)
	var frame=w.frame(t.p).rotated(up,t.hatch)
	var foot=w.spot(t.hatch_p,.012)
	var factor=size_factor(t)
	var deck=w.spot(t.p,DECK*factor)
	var base=t.tower.transform.affine_inverse()
	var lower=foot-frame.z*.16
	var sweep=deck+frame.z*(EDGE*factor)-lower
	if sweep.length_squared()<.01:sweep=up*.14
	var out=frame.x.cross(sweep).normalized()
	t.deck.transform=base*Transform3D(frame.scaled(Vector3.ONE*factor),deck)
	t.ladder.transform=base*Transform3D(Basis(frame.x,sweep,out),lower)

func eligible(u):
	return g.expedition and u!=null and u.hp>.0 and u.role=="slinger" and !u.ship and !u.transport and !u.garrison and !u.reserved_watch and !u.get("home_phase",0) and !u.get("panic",0) and !u.ragdoll and u.debark<=.0 and u.drown<=.0 and u.air<=.0 and u.get("trance",.0)<=.0

func accessible(t):
	return w.passable(t.hatch_p) and w.altitude(t.hatch_p)>.069 and absf(w.altitude(t.hatch_p)-w.altitude(t.p))<.79

func board(t,u):
	if !eligible(u) or !t or t.hp<=.0 or t.team!=u.team or t.gunner or !accessible(t):return false
	if w.path(g.rally.departure(u) if g.get("rally") else u.p,t.hatch_p).is_empty():return false
	g.waypoints.cancel(u)
	g.combat.unpin(u)
	g.combat.stop_attack(u)
	if !g.order(u,t.hatch_p,true):return false
	t.gunner=u.id
	t.station="approaching"
	t.watch_elapsed=.0
	t.climb=.0
	t.draw=.0
	u.reserved_watch=t.id
	if !u.team:
		g.mixbus.say("climb")
		g.inform("Archer moving to outpost" if t.has("outpost") else "Archer moving to lookout",1.9)
	return true

func clear(t):
	t.gunner=0
	t.station=""
	t.climb=.0
	t.draw=.0
	armament(t)
	t.watch_elapsed=.0
	t.step_angle=t.hatch

func cancel(u):
	if !u.reserved_watch:return
	var t=g.combat.watch.get_id(u.reserved_watch)
	if t and t.gunner==u.id:clear(t)
	u.reserved_watch=0

func release(t):
	if !t or !t.gunner or t.station=="descending":return false
	var u=g.by_id(t.gunner)
	if !u:
		clear(t)
		return false
	if t.station=="approaching":
		cancel(u)
		u.order=false
		u.index=0
		u.route=PackedVector2Array()
		u.goal=u.p
		if !u.team:g.inform("Lookout order cancelled",1.62)
		return true
	t.draw=.0
	u.grip.carried=true
	u.grip.release_arrow()
	u.cast=.0
	armament(t)
	t.station="descending"
	t.watch_elapsed=.0
	if !u.team:g.inform("Archer withdrawing from lookout",2.3)
	return true

func stranded(u,t):
	var angle=t.step_angle
	u.garrison=0
	u.reserved_watch=0
	u.grip.carried=false
	u.grip.release_arrow()
	u.flight_height=maxf(.0,place(t).length()-w.R-maxf(w.altitude(u.p),.0))
	u.air=.025
	u.order=false
	var push=Vector2(sin(angle),cos(angle))*1.49
	clear(t)
	g.bodies.launch(u,push,.381,.424,"tower")
	if !u.ward:g.hurt(u,18.,true)

# Both deck collapse and a direct fatal hit transfer the displayed
# recoil pose. Keep the simulation point and heading on the fixed tick.
func handoff(t,u):
	var drawn=u.node.transform
	position(t,u)
	if t.applied and drawn.origin.distance_squared_to(u.node.position)<.16:u.node.transform=drawn

func lost(t):
	if !t.gunner:return
	var u=g.by_id(t.gunner)
	if !u:clear(t)
	elif t.station=="approaching":release(t)
	else:
		handoff(t,u)
		stranded(u,t)

func casualty(u):
	if u.reserved_watch:cancel(u)
	if !u.garrison:return
	var t=g.combat.watch.get_id(u.garrison)
	u.garrison=0
	u.grip.carried=false
	if t and t.gunner==u.id:
		handoff(t,u)
		clear(t)

func restore(t):
	if !g.expedition:return
	align(t)
	if t.gunner and t.station!="approaching":
		var u=g.by_id(t.gunner)
		if u and u.garrison==t.id:
			u.grip.carried=t.station!="manned"
			u.grip.stow=1. if u.grip.carried else .0
			u.grip.released=t.draw<=.0
			u.grip.tip_pitch=g.craft.solve.BINS[u.bow_slot]
			position(t,u)

func place(t):
	var factor=size_factor(t)
	var origin=w.spot(t.p,(DECK+.018)*factor)
	var normal=w.up(t.p)
	var frame=w.frame(t.p)
	if t.climb>=1.:
		return origin+frame.rotated(normal,t.step_angle).z*(TRACK*factor)
	var step=frame.rotated(normal,t.hatch)
	var foot=w.spot(t.standing,.012)
	var base=w.spot(t.hatch_p,.012)-step.z*.039
	var top=origin+step.z*(EDGE*factor+.098)
	var m=clampf((t.climb-.054)/.808,.0,1.)
	var toe=foot.lerp(base,smoothstep(.0,.08,t.climb))
	var pos=toe.lerp(top,m)
	if t.climb>.862:
		var over=smoothstep(.862,1.,t.climb)
		pos=top.lerp(origin+step.z*(TRACK*factor),over)+normal*.074*sin(over*PI)
	return pos

# The deck and occupant move together through recoil. The simulation
# retains its original anchor. Each frame starts from the level pose.
func sway(t,origin,flex):
	var u=g.by_id(t.gunner)
	if u and u.garrison==t.id:
		var frame=w.frame(t.p)
		var heading=frame.rotated(frame.y,t.step_yaw)
		u.node.transform=Transform3D(flex*heading,origin+flex*(place(t)-origin))

func position(t,u):
	var point=place(t)
	u.p=w.coords(point)
	u.yaw=t.step_yaw
	var normal=w.up(t.p)
	u.node.transform=Transform3D(w.frame(t.p).rotated(normal,t.step_yaw),point)

func play(u,label,rate=1.):
	if u.anim.current_animation==label and (u.anim.get_playing_speed()>=.0)==(rate>=.0):return
	u.anim.play(label,.133,rate,rate<.0)

func around(t,u,goal,dt):
	var diff=angle_difference(t.step_angle,goal)
	var walking=absf(diff)>.165
	if walking:
		var final=t.step_angle+PI*.5*signf(diff)
		t.step_yaw=rotate_toward(t.step_yaw,final,dt*7.8)
		if absf(angle_difference(t.step_yaw,final))<.96:
			t.step_angle=rotate_toward(t.step_angle,goal,dt*1.86)
		play(u,"Running",.94*size_factor(t))
		return false
	t.step_angle=rotate_toward(t.step_angle,goal,dt*1.86)
	var face=goal+PI if t.station=="descending" else goal
	t.step_yaw=rotate_toward(t.step_yaw,face,dt*9.41)
	if t.draw<=.0 and u.cast<=.0:play(u,"idle",.83)
	return absf(angle_difference(t.step_yaw,face))<.115 and absf(angle_difference(t.step_angle,goal))<.001

func mount(t,u):
	g.chosen.erase(u)
	g.combat.stop_attack(u)
	u.reserved_watch=0
	g.combat.unpin(u)
	u.garrison=t.id
	u.grip.carried=true
	u.grip.release_arrow()
	u.order=false
	u.speed=.0
	u.moving=false
	u.route=PackedVector2Array()
	u.index=0
	u.goal=u.p
	t.standing=u.p
	t.step_angle=t.hatch
	t.step_yaw=u.yaw
	t.station="climbing"
	t.watch_elapsed=.0
	g.mixbus.spot("walk",u.p,.228,.462,u.id)
	play(u,"idle",.945)

# Each weight transfer occurs on the baked ladder cycle. Sound follows
# simulation phase even if the actor is distant or the game is restored.
func rung(u,before,after):
	var prior=floori(clampf((before-.054)/.808,.0,1.)*8.)
	var now=floori(clampf((after-.054)/.808,.0,1.)*8.)
	if prior!=now:g.mixbus.spot("rung" if g.mixbus.pools.has("rung") else "walk",u.p,.228,.213,u.id)

func climb_pose(t,u,down):
	var speed=(-ASCENT/DESCENT if down else 1.)/size_factor(t)
	if u.anim.current_animation=="ladder" and (u.anim.get_playing_speed()<.0)==down:return
	u.anim.play("ladder",.123,speed,down)
	u.anim.seek(t.climb*ASCENT)

func dismount(t,u):
	if !accessible(t):
		stranded(u,t)
		return
	u.garrison=0
	u.grip.carried=false
	u.p=t.standing if w.passable(t.standing) and w.altitude(t.standing)>.069 else t.hatch_p
	u.goal=u.p
	u.anchor=u.p
	u.speed=.0
	u.moving=false
	u.yaw=t.step_yaw
	g.place_unit(u)
	play(u,"idle",.94)
	clear(t)
	g.mixbus.spot("walk",u.p,.198,.46,u.id)
	if u.team==(g.local_team if g.mp_active else 0) and g.combat.watch.focused==t.id and g.chosen.is_empty():
		g.combat.watch.focused=0
		g.chosen=[u]
		g.inform("Archer ready",1.65)

func step(t,dt):
	if !g.expedition:return
	if t.hatch_rev!=w.revision:
		t.hatch_rev=w.revision
		if !t.gunner and !accessible(t):locate(t)
		align(t)
	if t.gunner==0:return
	var u=g.by_id(t.gunner)
	if !u or u.hp<=.0:clear(t);return
	t.watch_elapsed+=dt
	if t.station=="approaching":
		if u.reserved_watch!=t.id:
			clear(t)
			return
		if u.get("home_phase",0) or u.get("panic",0) or u.ship or u.debark>.0 or u.ragdoll or u.drown>.0 or u.transport or u.air>.0 or u.goal.distance_squared_to(t.hatch_p)>.015625:
			u.reserved_watch=0
			clear(t)
			return
		# Losing this gate, or washing out the foot of the ladder, must
		# stop only this journey. Preserve a new order given in the interim.
		if u.team!=t.team or !accessible(t):
			release(t)
			return
		if u.stun>.0 or u.get("egress"):return
		if u.p.distance_squared_to(t.hatch_p)<.0108:mount(t,u)
		elif u.index>=u.route.size() or t.watch_elapsed>111.:
			if t.watch_elapsed>111. or !g.order(u,t.hatch_p,true):release(t)
		return
	if (t.team!=u.team or u.get("home_phase",0) or u.get("panic",0)) and t.station!="descending":release(t)
	if t.station=="climbing":
		t.step_yaw=rotate_toward(t.step_yaw,t.hatch+PI,dt*9.36)
		if absf(angle_difference(t.step_yaw,t.hatch+PI))<.23:
			climb_pose(t,u,false)
			var before=t.climb
			t.climb=minf(1.,t.climb+dt/(ASCENT*size_factor(t)))
			rung(u,before,t.climb)
		if t.climb>=1.:
			t.station="manned"
			armament(t,true)
			t.clock=maxf(t.clock,1.386)
			t.watch_elapsed=.0
			t.scan=.0
			u.grip.carried=false
			play(u,"idle",.86)
			if !u.team:g.inform("Outpost manned" if t.has("outpost") else "Lookout manned",1.58)
	elif t.station=="descending":
		if w.altitude(t.hatch_p)<=.0:
			position(t,u)
			stranded(u,t)
			return
		if t.climb>=1. and !around(t,u,t.hatch,dt):
			position(t,u)
			return
		if t.climb>=1.:t.standing=t.hatch_p
		t.step_yaw=rotate_toward(t.step_yaw,t.hatch+PI,dt*9.36)
		climb_pose(t,u,true)
		var after=t.climb
		t.climb=maxf(.0,t.climb-dt/(DESCENT*size_factor(t)))
		rung(u,after,t.climb)
		if t.climb<=.0:
			position(t,u)
			dismount(t,u)
			return
	elif t.station=="manned":
		# A sentry scans successive sides, then waits. Movement follows
		# the simulation clock, even across a map view or saved game.
		var sector=floori((t.watch_elapsed+3.36+float(t.id%4)*.253)/5.36)
		var goal=t.pan if t.lock else t.hatch+(sector%4)*PI*.5
		if t.draw<=.0 and u.cast<=.0:around(t,u,goal,dt)
		if t.draw>.0:
			t.step_yaw=rotate_toward(t.step_yaw,goal,dt*6.8)
			t.draw=maxf(.0,t.draw-dt)
			if !t.lock or t.draw<=.0:
				u.grip.release_arrow()
	position(t,u)

func take_aim(t,foe):
	var u=g.by_id(t.gunner)
	if !u or u.stun>.0 or u.cast>.0 or t.clock>.575 or t.draw>.0:return
	if absf(angle_difference(t.step_angle,t.pan))>.169 or absf(angle_difference(t.step_yaw,t.pan))>.24:return
	var arrows=g.combat.arrows
	var factor=size_factor(t)
	var height=DECK*factor+.428
	var point=w.spot(t.p,height)+w.frame(t.p).rotated(w.up(t.p),t.step_angle).z*(TRACK*factor)
	var to=arrows.lead(point,foe,t.lock_kind,arrows.ARROW_SPEED,.521)
	u.bow_slot=gear.solve.choose(arrows.angle(point,to,"arrow"))
	u.grip.released=false
	u.grip.tip_pitch=gear.solve.BINS[u.bow_slot]
	u.cast=.949
	t.draw=.575
	t.clock=maxf(t.clock,.575)
	play(u,g.combat.bow_pose(u))

func seeking(t):
	var u=g.by_id(t.gunner)
	if !u or u.stun>.0:return false
	return u.cast<=.0 or u.cast>.394 or absf(angle_difference(t.step_yaw,t.pan))>.31

func assist(t,foe):
	var u=g.by_id(t.gunner)
	if !u or u.stun>.0 or u.cast<=.0 or u.cast>.394:return false
	if absf(angle_difference(t.step_yaw,t.pan))>.31:return false
	var arrows=g.combat.arrows
	u.grip.release_arrow()
	t.draw=.0
	var point=place(t)
	var frame=w.frame(t.p).rotated(w.up(t.p),t.step_yaw)
	var shaft=arrows.muzzle_local(frame,u.bow_slot,.299)+point
	var to=arrows.lead(shaft,foe,t.lock_kind,arrows.ARROW_SPEED)
	var loft=arrows.loft(shaft,to,"arrow")
	arrows.flight(shaft,to,loft,arrows.ARROW_SPEED,t.lock_kind,foe.id,"arrow",4. if t.has("outpost") else 6.,u.team,u.id,g.FIRE if u.team else g.CYAN)
	g.mixbus.spot("launch",t.p,.31,.173,u.id)
	return true
