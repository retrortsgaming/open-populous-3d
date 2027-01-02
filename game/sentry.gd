extends RefCounted

# A lookout holds up to four archers. Each walks to a real, reachable ladder
# and climbs it alone. He stays in the roster right through ascent and
# withdrawal. The first archer lives in the lookout's own fields, as he always
# did, the others in its "mates". A lone archer walks round the whole platform
# and shoots together with the big bow. From two on, each keeps to his own side
# of the platform and picks his own target.
const ROOM=4
const SEAT=["gunner","station","climb","step_angle","step_yaw","standing","draw","watch_elapsed","turn","side","called","aim_lock","aim_kind","aim_clock","aim_scan","aim_pan"]
const RANK={"manned":3,"climbing":2,"descending":1,"approaching":0}
const QUEUE=1.1       # the others wait this far from the ladder
const NEAR_SIDE=Vector2(.44,1.18)    # of two on one side: the one by the ladder
const FAR_SIDE=Vector2(1.95,2.79)    # and the one at the back
const WHOLE_SIDE=Vector2(.52,2.62)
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
		t.volley_damage=5.+sting(t)*on_duty(t) if held else 5.
	else:
		t.radius=HELD_RANGE if held else OPEN_RANGE
		t.volley_damage=7.+sting(t)*on_duty(t) if held else (7. if g.expedition else 9.)

# --- who is up there ------------------------------------------------------------

func seats(t)->Array:
	return [t]+t.mates if t.gunner else []

func count(t)->int:
	return int(t.gunner>0)+t.mates.size()

func room(t)->int:
	return ROOM-count(t)

func on_duty(t)->int:
	return maxi(1,seats(t).filter(func(s):return s.station=="manned").size())

func seat_of(t,id):
	for s in seats(t):
		if s.gunner==id:return s
	return null

# The archers standing on the platform.
func people(t)->Array:
	var out=[]
	for s in seats(t):
		var u=g.by_id(s.gunner)
		if u and s.station=="manned" and u.garrison==t.id:out.append(u)
	return out

# Nobody else is on the platform or on the ladder.
func alone(t,s)->bool:
	# The big bow is for archers. A Mage stands guard by himself.
	var who=g.roster.get(s.gunner) if s.gunner else null
	if who!=null and who.role=="mage":return false
	return t.mates.is_empty() or seats(t).all(func(o):return is_same(o,s) or o.station=="approaching")

func blank(s):
	s.gunner=0
	s.station=""
	s.climb=.0
	s.draw=.0
	s.watch_elapsed=.0
	s.turn=0
	s.side=0
	s.called=false
	s.aim_lock=0
	s.aim_kind="unit"
	s.aim_clock=.0
	s.aim_scan=.0
	s.aim_pan=.0

func copy_seat(from,to):
	for key in SEAT:to[key]=from[key]

# The lookout's own fields always describe the archer who is furthest along.
func settle(t):
	var best=null
	for s in t.mates:
		if RANK[s.station]>(RANK[t.station] if best==null else RANK[best.station]):best=s
	if best==null:return
	var first={}
	copy_seat(t,first)
	copy_seat(best,t)
	copy_seat(first,best)

func prepare(t):
	t.mates=[]
	t.landed=[]
	blank(t)
	armament(t)
	t.step_angle=.0
	t.step_yaw=.0
	t.hatch=.0
	t.hatch_p=t.p
	t.standing=t.p
	t.hatch_rev=w.revision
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
	var home:Vector2=g.tribes.list[g.tribes.nearest(t.p)].home-t.p if g.shared else g.BASE-t.p
	var preference=atan2(home.x,home.y)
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

# Archers keep watch, and so does the Mage: he throws his fire from up there.
static func guard(u)->bool:
	return u!=null and (u.role=="slinger" or u.role=="mage")

func eligible(u):
	return g.expedition and u!=null and u.hp>.0 and guard(u) and !u.ship and !u.transport and !u.garrison and !u.reserved_watch and !u.get("home_phase",0) and !u.get("panic",0) and !u.ragdoll and u.debark<=.0 and u.drown<=.0 and u.air<=.0 and u.get("trance",.0)<=.0

func accessible(t):
	return w.passable(t.hatch_p) and w.altitude(t.hatch_p)>.069 and absf(w.altitude(t.hatch_p)-w.altitude(t.p))<.79

func board(t,u,quiet=false):
	if !eligible(u) or !t or t.hp<=.0 or t.team!=u.team or room(t)<=0 or !accessible(t):return false
	# The enemy of the campaign keeps to one archer in each lookout.
	if t.gunner and !g.tribes.led(u.team):return false
	if w.path(g.rally.departure(u) if g.get("rally") else u.p,t.hatch_p).is_empty():return false
	g.waypoints.cancel(u)
	g.combat.unpin(u)
	g.combat.stop_attack(u)
	if !g.order(u,t.hatch_p,true):return false
	var turn=1
	for o in seats(t):turn=maxi(turn,o.turn+1)
	var s=t
	if t.gunner:
		s={"step_angle":t.hatch,"step_yaw":t.hatch,"standing":t.hatch_p}
		t.mates.append(s)
	else:t.landed=[]
	blank(s)
	s.gunner=u.id
	s.station="approaching"
	s.turn=turn
	u.reserved_watch=t.id
	if g.tribes.led(u.team) and !quiet:
		g.tribes.say(u.team,"climb")
		g.tribes.tell(u.team,"Archer moving to outpost" if t.has("outpost") else "Archer moving to lookout",1.9)
	return true

func clear(t,s=null):
	if s!=null and !is_same(s,t):
		for i in t.mates.size():
			if is_same(t.mates[i],s):
				t.mates.remove_at(i)
				break
	elif !t.mates.is_empty():
		# The next one takes over the lookout's own fields.
		var next=t.mates[0]
		for o in t.mates:
			if RANK[o.station]>RANK[next.station]:next=o
		copy_seat(next,t)
		clear(t,next)
		return
	else:
		blank(t)
		t.step_angle=t.hatch
	armament(t,t.station=="manned")

func cancel(u):
	if !u.reserved_watch:return
	var t=g.combat.watch.get_id(u.reserved_watch)
	var s=seat_of(t,u.id) if t else null
	if s:clear(t,s)
	u.reserved_watch=0

# Everybody comes down, or with one=true only the last who came: first somebody
# still on the way, then somebody on the ladder, then the one standing next to it.
func release(t,one=false):
	if !t or !t.gunner:return false
	if one:
		var s=next_down(t)
		return s!=null and withdraw(t,s)
	var done=false
	for id in seats(t).map(func(o):return o.gunner):
		var s=seat_of(t,id)
		if s and withdraw(t,s):done=true
	if done and count(t)>1 and g.tribes.here(t.team):g.tribes.tell(t.team,"Everybody comes down from the lookout",2.3)
	return done

func next_down(t):
	var best=null
	var rank=-1.
	for s in seats(t):
		if s.station=="descending":continue
		var r=s.turn+1000.*(3-RANK[s.station])
		if s.station=="manned" and s.side:r=10.*(PI-along(t,s))+.1*s.turn
		if r>rank:
			rank=r
			best=s
	return best

func withdraw(t,s):
	if s.station=="descending":return false
	var u=g.by_id(s.gunner)
	if !u:
		clear(t,s)
		return false
	if s.station=="approaching":
		cancel(u)
		u.order=false
		u.index=0
		u.route=PackedVector2Array()
		u.goal=u.p
		if g.tribes.here(u.team):g.tribes.tell(u.team,"Lookout order cancelled",1.62)
		return true
	s.draw=.0
	if u.role=="slinger":u.grip.carried=true
	if u.role=="slinger":u.grip.release_arrow()
	u.cast=.0
	s.station="descending"
	s.watch_elapsed=.0
	settle(t)
	armament(t,t.station=="manned")
	if g.tribes.here(u.team):g.tribes.tell(u.team,"Archer withdrawing from lookout",2.3)
	return true

func stranded(u,t,s=null):
	if s==null:s=t
	var angle=s.step_angle
	u.garrison=0
	u.reserved_watch=0
	if u.role=="slinger":u.grip.carried=false
	if u.role=="slinger":u.grip.release_arrow()
	u.flight_height=maxf(.0,place(t,s).length()-w.R-maxf(w.altitude(u.p),.0))
	u.air=.025
	u.order=false
	var push=Vector2(sin(angle),cos(angle))*1.49
	clear(t,s)
	g.bodies.launch(u,push,.381,.424,"tower")
	if !u.ward:g.hurt(u,18.,true)

# Both deck collapse and a direct fatal hit transfer the displayed
# recoil pose. Keep the simulation point and heading on the fixed tick.
func handoff(t,u,s=null):
	var drawn=u.node.transform
	position(t,u,s)
	if t.applied and drawn.origin.distance_squared_to(u.node.position)<.16:u.node.transform=drawn

func lost(t):
	for id in seats(t).map(func(o):return o.gunner):
		var s=seat_of(t,id)
		if !s:continue
		var u=g.by_id(id)
		if !u:clear(t,s)
		elif s.station=="approaching":withdraw(t,s)
		else:
			handoff(t,u,s)
			stranded(u,t,s)

func casualty(u):
	if u.reserved_watch:cancel(u)
	if !u.garrison:return
	var t=g.combat.watch.get_id(u.garrison)
	u.garrison=0
	if u.role=="slinger":u.grip.carried=false
	var s=seat_of(t,u.id) if t else null
	if s:
		handoff(t,u,s)
		clear(t,s)

func restore(t):
	if !g.expedition:return
	align(t)
	for s in seats(t):
		if s.station=="approaching":continue
		var u=g.by_id(s.gunner)
		if u and u.garrison==t.id:
			if u.role=="slinger":u.grip.carried=s.station!="manned"
			if u.role=="slinger":u.grip.stow=1. if u.grip.carried else .0
			if u.role=="slinger":u.grip.released=s.draw<=.0
			if u.role=="slinger":u.grip.tip_pitch=g.craft.solve.BINS[u.bow_slot]
			position(t,u,s)

# A saved lookout. Older saves know one archer and no "mates".
static func valid_crew(saved)->bool:
	var mates=saved.get("mates",[])
	if !(mates is Array) or mates.size()>=ROOM:return false
	if !mates.is_empty() and !saved.get("gunner",0):return false
	var seen={saved.get("gunner",0):true}
	for s in mates:
		if !(s is Dictionary) or s.size()!=SEAT.size() or !s.has_all(SEAT):return false
		if !(s.gunner is int) or s.gunner<=0 or seen.has(s.gunner) or !(s.station is String) or !RANK.has(s.station):return false
		if !(s.standing is Vector2) or !s.standing.is_finite() or !(s.turn is int) or s.side not in [-1,0,1] or !(s.called is bool):return false
		if !(s.aim_lock is int) or s.aim_kind not in ["unit","craft","wolf"]:return false
		for key in ["climb","step_angle","step_yaw","draw","watch_elapsed","aim_clock","aim_scan","aim_pan"]:
			if !(s[key] is float) or !is_finite(s[key]):return false
		seen[s.gunner]=true
	return true

func place(t,s=null):
	if s==null:s=t
	var factor=size_factor(t)
	var origin=w.spot(t.p,(DECK+.018)*factor)
	var normal=w.up(t.p)
	var frame=w.frame(t.p)
	if s.climb>=1.:
		return origin+frame.rotated(normal,s.step_angle).z*(TRACK*factor*(1.-.4*squeeze(t,s)))
	var step=frame.rotated(normal,t.hatch)
	var foot=w.spot(s.standing,.012)
	var base=w.spot(t.hatch_p,.012)-step.z*.039
	var top=origin+step.z*(EDGE*factor+.098)
	var m=clampf((s.climb-.054)/.808,.0,1.)
	var toe=foot.lerp(base,smoothstep(.0,.08,s.climb))
	var pos=toe.lerp(top,m)
	if s.climb>.862:
		var over=smoothstep(.862,1.,s.climb)
		pos=top.lerp(origin+step.z*(TRACK*factor),over)+normal*.074*sin(over*PI)
	return pos

# The deck and occupant move together through recoil. The simulation
# retains its original anchor. Each frame starts from the level pose.
func sway(t,origin,flex):
	var frame=w.frame(t.p)
	for s in seats(t):
		if s.climb<=.0:continue
		var u=g.by_id(s.gunner)
		if u and u.garrison==t.id:
			var heading=frame.rotated(frame.y,s.step_yaw)
			u.node.transform=Transform3D(flex*heading,origin+flex*(place(t,s)-origin))

func position(t,u,s=null):
	if s==null:s=t
	var point=place(t,s)
	u.p=w.coords(point)
	u.yaw=s.step_yaw
	var normal=w.up(t.p)
	u.node.transform=Transform3D(w.frame(t.p).rotated(normal,s.step_yaw),point)

func play(u,label,rate=1.):
	if u.anim.current_animation==label and (u.anim.get_playing_speed()>=.0)==(rate>=.0):return
	u.anim.play(label,.133,rate,rate<.0)

func around(t,s,u,goal,dt):
	var diff=angle_difference(s.step_angle,goal)
	var walking=absf(diff)>.165
	if walking:
		var final=s.step_angle+PI*.5*signf(diff)
		s.step_yaw=rotate_toward(s.step_yaw,final,dt*7.8)
		if absf(angle_difference(s.step_yaw,final))<.96:
			s.step_angle=rotate_toward(s.step_angle,goal,dt*1.86)
		play(u,"Running",.94*size_factor(t))
		return false
	s.step_angle=rotate_toward(s.step_angle,goal,dt*1.86)
	var face=goal+PI if s.station=="descending" else goal
	s.step_yaw=rotate_toward(s.step_yaw,face,dt*9.41)
	if s.draw<=.0 and u.cast<=.0:play(u,"idle",.83)
	return absf(angle_difference(s.step_yaw,face))<.115 and absf(angle_difference(s.step_angle,goal))<.001

func mount(t,s,u):
	sides(t,s)
	g.chosen.erase(u)
	g.combat.stop_attack(u)
	u.reserved_watch=0
	g.combat.unpin(u)
	u.garrison=t.id
	if u.role=="slinger":u.grip.carried=true
	if u.role=="slinger":u.grip.release_arrow()
	u.order=false
	u.speed=.0
	u.moving=false
	u.route=PackedVector2Array()
	u.index=0
	u.goal=u.p
	s.standing=u.p
	s.step_angle=t.hatch
	s.step_yaw=u.yaw
	s.station="climbing"
	s.watch_elapsed=.0
	g.mixbus.spot("walk",u.p,.228,.462,u.id)
	play(u,"idle",.945)

# Each weight transfer occurs on the baked ladder cycle. Sound follows
# simulation phase even if the actor is distant or the game is restored.
func rung(u,before,after):
	var prior=floori(clampf((before-.054)/.808,.0,1.)*8.)
	var now=floori(clampf((after-.054)/.808,.0,1.)*8.)
	if prior!=now:g.mixbus.spot("rung" if g.mixbus.pools.has("rung") else "walk",u.p,.228,.213,u.id)

func climb_pose(t,s,u,down):
	var speed=(-ASCENT/DESCENT if down else 1.)/size_factor(t)
	if u.anim.current_animation=="ladder" and (u.anim.get_playing_speed()<.0)==down:return
	u.anim.play("ladder",.123,speed,down)
	u.anim.seek(s.climb*ASCENT)

func dismount(t,s,u):
	if !accessible(t):
		stranded(u,t,s)
		return
	u.garrison=0
	if u.role=="slinger":u.grip.carried=false
	u.p=s.standing if w.passable(s.standing) and w.altitude(s.standing)>.069 else t.hatch_p
	u.goal=u.p
	u.anchor=u.p
	u.speed=.0
	u.moving=false
	u.yaw=s.step_yaw
	g.place_unit(u)
	play(u,"idle",.94)
	var more=!alone(t,s)
	if !t.landed.has(u.id):t.landed.append(u.id)
	clear(t,s)
	g.mixbus.spot("walk",u.p,.198,.46,u.id)
	if more:
		# Room for the next one at the foot of the ladder.
		if seats(t).any(func(o):return o.station=="descending"):g.order(u,front(t,t.landed.size()),true)
	elif g.tribes.here(u.team) and g.combat.watch.focused==t.id and g.chosen.is_empty():
		var down=t.landed.map(func(id):return g.by_id(id)).filter(func(o):return o!=null and o.team==u.team and eligible(o) and o.p.distance_squared_to(t.hatch_p)<9.)
		if down.is_empty():down=[u]
		g.combat.watch.focused=0
		g.chosen=down
		g.tribes.tell(u.team,"Archer ready" if down.size()<2 else "%d archers ready"%down.size(),1.65)

# A place in front of the ladder for the i-th who waits there.
func front(t,i)->Vector2:
	var out=(t.hatch_p-t.p).normalized()
	var taken=[]
	# In rings, straight ahead first. Water, trees and steep ground are left out,
	# and the foot of the ladder stays free.
	for ring in [1.35,2.05,2.75,3.45]:
		for turn in [0.,-.5,.5,-1.,1.]:
			var p=g.waypoints.stance(t.hatch_p+out.rotated(turn)*ring)
			if !w.passable(p) or p.distance_to(t.hatch_p)<.9 or absf(w.altitude(p)-w.altitude(t.hatch_p))>.9:continue
			if taken.any(func(o):return o.distance_to(p)<.55) or w.path(t.hatch_p,p).is_empty():continue
			if taken.size()==i:return p
			taken.append(p)
	return taken[i%taken.size()] if !taken.is_empty() else t.hatch_p+out*.5

# --- two or more on the platform --------------------------------------------------

# The platform has a left and a right side, seen from the ladder. Each side takes
# two. Whoever comes up stands nearest to the ladder, the other goes to the back,
# so nobody ever walks through somebody else.
func sides(t,s):
	var used={1:0,-1:0}
	var up=seats(t).filter(func(o):return !is_same(o,s) and o.station!="approaching")
	for o in up:
		# A lone archer went where he liked until now.
		if !o.side or up.size()==1:
			o.side=1 if angle_difference(t.hatch,o.step_angle)>=.0 else -1
			o.aim_clock=maxf(t.clock,.6)
			o.aim_lock=0
		used[o.side]+=1
	s.side=(1 if used[1]<=used[-1] else -1) if used[1]+used[-1] else 0

# How far round his side he stands: 0 at the ladder, PI at the back.
func along(t,s)->float:
	return angle_difference(t.hatch,s.step_angle)*s.side

func neighbour(t,s):
	for o in seats(t):
		if !is_same(o,s) and o.side==s.side and o.station in ["climbing","manned"]:return o
	return null

# Someone who has to get past his neighbour goes round him on the inside.
func squeeze(t,s)->float:
	if t.mates.is_empty() or s.station!="descending" or !s.side:return .0
	var o=neighbour(t,s)
	return 1.-smoothstep(.25,.9,absf(along(t,o)-along(t,s))) if o and o.station=="manned" else .0

# May this one step onto the ladder? One at a time. The next may follow up as soon
# as the one before is at the top. Going down comes first, nearest first.
func ladder_free(t,s)->bool:
	var x=along(t,s)
	for o in seats(t):
		if is_same(o,s) or o.station in ["approaching","manned"]:continue
		if s.station=="descending":
			if o.station=="climbing":return false
			if o.climb<1.:
				if o.climb>.1:return false
			else:
				var y=along(t,o)
				if y<x or (y==x and o.turn>s.turn):return false
		elif o.station=="descending" or o.climb<.8:return false
	return true

# His stretch of the platform, in the same measure as along().
func stretch(t,s)->Vector2:
	var span=WHOLE_SIDE
	var o=neighbour(t,s)
	if o:
		var x=along(t,s)
		var y=along(t,o)
		span=FAR_SIDE if o.station=="climbing" or x>y or (x==y and s.turn<o.turn) else NEAR_SIDE
	# Keep the top of the ladder clear while somebody uses it.
	if seats(t).any(func(r):return r.station in ["climbing","descending"]):span.x=maxf(span.x,.79)
	return span

# One of several: he walks to the end of his stretch that is nearest to his
# enemy, turns to him and shoots. He hits as hard as on the ground.
func stand_guard(t,s,u,dt):
	s.aim_clock=maxf(.0,s.aim_clock-dt)
	s.aim_scan-=dt
	var calm=t.team<0 or u.stun>.0 or (g.mission and g.mission.truce())
	var foe=g.combat.resolve(s.aim_kind,s.aim_lock) if s.aim_lock and !calm else null
	if foe and !g.combat.watch.valid(t,foe,s.aim_kind):foe=null
	if s.draw<=.0 and s.aim_scan<=.0 and !calm:
		s.aim_scan=.17+.01*(s.gunner%7)
		if !foe or s.aim_kind=="wolf" or spent(t,s,foe,s.aim_kind):
			pick(t,s)
			foe=g.combat.resolve(s.aim_kind,s.aim_lock) if s.aim_lock else null
	if !foe:s.aim_lock=0
	var span=stretch(t,s)
	var goal=(span.x+span.y)*.5
	var face:float=s.step_angle
	if foe:
		var local=w.frame(t.p).transposed()*(g.combat.arrows.point(foe,s.aim_kind)-w.spot(t.p))
		var b=wrapf(atan2(local.x,local.z)-t.hatch,-PI,PI)*s.side
		if b<.0 and t.mates.is_empty() and u.role=="mage" and s.draw<=.0:
			# Nobody else is up here: he goes round to the other side.
			s.side=-s.side
			b=-b
		if b>=.0:goal=clampf(b,span.x,span.y)
		else:goal=span.x if span.x-b<TAU+b-span.y else span.y
		local=w.frame(t.p).transposed()*(g.combat.arrows.point(foe,s.aim_kind)-place(t,s))
		s.aim_pan=atan2(local.x,local.z)
		face=s.aim_pan
	else:
		# He looks over his side, a while in each direction.
		var look=(floori((s.watch_elapsed+1.3*s.turn)/5.36)+s.turn)%3-1
		goal=clampf(goal+.2*look,span.x,span.y)
		face=t.hatch+s.side*goal+.55*look
	if s.draw>.0:
		s.step_yaw=rotate_toward(s.step_yaw,face,dt*6.8)
		s.draw=maxf(.0,s.draw-dt)
		if foe and u.cast>.0 and u.cast<=(.3 if u.role=="mage" else .394):
			shoot(t,s,u,foe,s.aim_kind)
			s.draw=.0
			s.aim_clock=g.mage.RECAST if u.role=="mage" else pace(t)
		elif !foe or s.draw<=.0:
			s.draw=.0
			if u.role=="slinger":u.grip.release_arrow()
		return
	if u.cast>.0:return
	var x=along(t,s)
	var gap=goal-x
	if absf(gap)>.165 or (absf(gap)>.001 and u.anim.current_animation=="Running"):
		var ahead=s.step_angle+PI*.5*signf(gap)*s.side
		s.step_yaw=rotate_toward(s.step_yaw,ahead,dt*7.8)
		if absf(angle_difference(s.step_yaw,ahead))<.96:s.step_angle=t.hatch+s.side*move_toward(x,goal,dt*1.86)
		play(u,"Running",.94*size_factor(t))
		return
	s.step_yaw=rotate_toward(s.step_yaw,face,dt*9.41)
	play(u,"idle",.83)
	if !foe or u.stun>.0 or s.aim_clock>.575 or absf(angle_difference(s.step_yaw,face))>.2:return
	if spent(t,s,foe,s.aim_kind):
		s.aim_lock=0
		return
	nock(t,s,u,foe,s.aim_kind)

# The nearest enemy in reach who is not dead already once the arrows in the air
# have landed. People first, then boats, then wolves, as the big bow does.
func pick(t,s):
	var watch=g.combat.watch
	var best=INF
	s.aim_lock=0
	s.aim_kind="unit"
	var army=g.combat.army
	var i:=-1
	if army:army.sync()
	while true:
		i=army.near(i+1,t.p,t.radius*t.radius) if army else i+1
		if i<0 or i>=g.units.size():break
		var o=g.units[i]
		var d=.0 if o.role=="echo" else t.p.distance_squared_to(o.p)
		if d>=best or !watch.valid(t,o,"unit") or spent(t,s,o,"unit"):continue
		best=d
		s.aim_lock=o.id
	if s.aim_lock:return
	for kind in ["craft","wolf"]:
		var list=(g.fleet.items if g.fleet else []) if kind=="craft" else (g.wildlife.wolves if g.get("wildlife") else [])
		for o in list:
			if kind=="wolf" and g.wildlife.gone(o):continue
			var d=t.p.distance_squared_to(o.p)
			if d>=best or !watch.valid(t,o,kind) or spent(t,s,o,kind):continue
			best=d
			s.aim_lock=o.id
			s.aim_kind=kind
		if s.aim_lock:return

# An archer of a player hits as hard from up here as on the ground, shoots farther
# and takes only a little longer. Before, he had the slow pace of the big bow and was
# worth seven times less than beside the lookout. Enemies of the story stay as they were.
func quick(t)->bool:
	return g.shared or t.team==g.me
func sting(t)->float:
	if quick(t):return g.combat.HITS.slinger
	return 4. if t.has("outpost") else 6.
# Seconds from arrow to arrow: several shoot for themselves, a lone one with the big bow.
func pace(t,lone=false)->float:
	var small:bool=t.has("outpost")
	if !quick(t):return 7.25 if small else g.combat.watch.RELOAD
	if lone:return 5. if small else 4.4
	return 3.3 if small else 2.9

func spent(t,s,foe,kind)->bool:
	var left:float=foe.hp
	if left>sting(t)*ROOM+40.:return false
	for o in seats(t):
		if !is_same(o,s) and o.draw>.0 and o.aim_lock==foe.id and o.aim_kind==kind:left-=sting(t)
	for f in g.flights:
		if f.get("target",0)==foe.id and f.get("kind")==kind and f.get("arm","") in ["arrow","volley"] and f.get("side")!=foe.team:left-=f.damage
		if left<=.0:break
	return left<=.0


func step(t,dt):
	if !g.expedition:return
	if t.hatch_rev!=w.revision:
		t.hatch_rev=w.revision
		if !t.gunner and !accessible(t):locate(t)
		align(t)
	if t.gunner==0:return
	if t.mates.is_empty():
		if alone(t,t):t.side=0
		elif !t.side:t.side=1
		step_seat(t,t,dt)
		return
	for id in seats(t).map(func(o):return o.gunner):
		var s=seat_of(t,id)
		if s:step_seat(t,s,dt)
	if !t.mates.is_empty():settle(t)

# With others about, one goes to the foot of the ladder and the rest wait a step
# away. True while he has to wait.
func queue(t,s,u)->bool:
	if s.called:return false
	if u.p.distance_squared_to(t.hatch_p)>QUEUE*QUEUE and u.index<u.route.size():return false
	var others=seats(t).any(func(o):return !is_same(o,s) and o.station=="approaching" and o.called)
	if others or !ladder_free(t,s):
		u.index=0
		u.route=PackedVector2Array()
		u.order=false
		u.goal=t.hatch_p
		s.watch_elapsed=.0
		return true
	s.called=true
	u.goal=t.hatch_p
	if !g.order(u,t.hatch_p,true):withdraw(t,s)
	return true

func step_seat(t,s,dt):
	var u=g.by_id(s.gunner)
	if !u or u.hp<=.0:clear(t,s);return
	s.watch_elapsed+=dt
	if s.station=="approaching":
		if u.reserved_watch!=t.id:
			clear(t,s)
			return
		if u.get("home_phase",0) or u.get("panic",0) or u.ship or u.debark>.0 or u.ragdoll or u.drown>.0 or u.transport or u.air>.0 or u.goal.distance_squared_to(t.hatch_p)>.015625:
			u.reserved_watch=0
			clear(t,s)
			return
		# Losing this gate, or washing out the foot of the ladder, must
		# stop only this journey. Preserve a new order given in the interim.
		if u.team!=t.team or !accessible(t):
			withdraw(t,s)
			return
		if u.stun>.0 or u.get("egress"):return
		if !t.mates.is_empty() and queue(t,s,u):return
		if u.p.distance_squared_to(t.hatch_p)<.0108:
			if ladder_free(t,s):mount(t,s,u)
		elif u.index>=u.route.size() or s.watch_elapsed>111.:
			if s.watch_elapsed>111. or !g.order(u,t.hatch_p,true):withdraw(t,s)
		return
	if (t.team!=u.team or u.get("home_phase",0) or u.get("panic",0)) and s.station!="descending":
		withdraw(t,s)
		s=seat_of(t,u.id)
	if s.station=="climbing":
		s.step_yaw=rotate_toward(s.step_yaw,t.hatch+PI,dt*9.36)
		if absf(angle_difference(s.step_yaw,t.hatch+PI))<.23:
			climb_pose(t,s,u,false)
			var before=s.climb
			s.climb=minf(1.,s.climb+dt/(ASCENT*size_factor(t)))
			rung(u,before,s.climb)
		if s.climb>=1.:
			s.station="manned"
			if alone(t,s):t.clock=maxf(t.clock,1.386)
			s.aim_clock=1.386+.31*(s.turn%4)
			settle(t)
			s=seat_of(t,u.id)
			armament(t,true)
			s.watch_elapsed=.0
			t.scan=.0
			if u.role=="slinger":u.grip.carried=false
			play(u,"idle",.86)
			if g.tribes.here(u.team):g.tribes.tell(u.team,("Outpost manned" if t.has("outpost") else "Lookout manned") if count(t)<2 else "%d of %d archers up"%[on_duty(t),ROOM],1.58)
	elif s.station=="descending":
		if w.altitude(t.hatch_p)<=.0:
			position(t,u,s)
			stranded(u,t,s)
			return
		if s.climb>=1. and !alone(t,s) and !ladder_free(t,s):
			# He waits for his turn where he stands.
			s.step_yaw=rotate_toward(s.step_yaw,s.step_angle,dt*9.41)
			play(u,"idle",.83)
			position(t,u,s)
			return
		if s.climb>=1. and !around(t,s,u,t.hatch,dt):
			position(t,u,s)
			return
		if s.climb>=1.:s.standing=t.hatch_p
		s.step_yaw=rotate_toward(s.step_yaw,t.hatch+PI,dt*9.36)
		climb_pose(t,s,u,true)
		var after=s.climb
		s.climb=maxf(.0,s.climb-dt/(DESCENT*size_factor(t)))
		rung(u,after,s.climb)
		if s.climb<=.0:
			position(t,u,s)
			dismount(t,s,u)
			return
	elif s.station=="manned" and !alone(t,s):
		stand_guard(t,s,u,dt)
	elif s.station=="manned":
		# A sentry scans successive sides, then waits. Movement follows
		# the simulation clock, even across a map view or saved game.
		var sector=floori((s.watch_elapsed+3.36+float(t.id%4)*.253)/5.36)
		var goal=t.pan if t.lock else t.hatch+(sector%4)*PI*.5
		if s.draw<=.0 and u.cast<=.0:around(t,s,u,goal,dt)
		if s.draw>.0:
			s.step_yaw=rotate_toward(s.step_yaw,goal,dt*6.8)
			s.draw=maxf(.0,s.draw-dt)
			if !t.lock or s.draw<=.0:
				if u.role=="slinger":u.grip.release_arrow()
	position(t,u,s)

func take_aim(t,foe):
	var u=g.by_id(t.gunner)
	if !u or u.stun>.0 or u.cast>.0 or t.clock>.575 or t.draw>.0:return
	if absf(angle_difference(t.step_angle,t.pan))>.169 or absf(angle_difference(t.step_yaw,t.pan))>.24:return
	nock(t,t,u,foe,t.lock_kind)
	t.clock=maxf(t.clock,.575)

func nock(t,s,u,foe,kind):
	if u.role=="mage":
		u.cast=g.mage.CAST
		s.draw=g.mage.WIND+.1
		g.fleet.basket.flame(u)
		return
	var arrows=g.combat.arrows
	var factor=size_factor(t)
	var height=DECK*factor+.428
	var point=w.spot(t.p,height)+w.frame(t.p).rotated(w.up(t.p),s.step_angle).z*(TRACK*factor)
	var to=arrows.lead(point,foe,kind,arrows.ARROW_SPEED,.521)
	u.bow_slot=gear.solve.choose(arrows.angle(point,to,"arrow"))
	u.grip.released=false
	u.grip.tip_pitch=gear.solve.BINS[u.bow_slot]
	u.cast=.949
	s.draw=.575
	play(u,g.combat.bow_pose(u))

func seeking(t):
	var u=g.by_id(t.gunner)
	if !u or u.stun>.0:return false
	return u.cast<=.0 or u.cast>.394 or absf(angle_difference(t.step_yaw,t.pan))>.31

func assist(t,foe):
	var u=g.by_id(t.gunner)
	if !u or u.stun>.0 or u.cast<=.0 or u.cast>.394:return false
	if absf(angle_difference(t.step_yaw,t.pan))>.31:return false
	t.draw=.0
	shoot(t,t,u,foe,t.lock_kind)
	return true

func shoot(t,s,u,foe,kind):
	if u.role=="mage":
		u.yaw=s.step_yaw
		g.fleet.basket.throw(u,place(t,s),foe,kind)
		return
	var arrows=g.combat.arrows
	if u.role=="slinger":u.grip.release_arrow()
	var point=place(t,s)
	var frame=w.frame(t.p).rotated(w.up(t.p),s.step_yaw)
	var shaft=arrows.muzzle_local(frame,u.bow_slot,.299)+point
	var to=arrows.lead(shaft,foe,kind,arrows.ARROW_SPEED)
	var loft=arrows.loft(shaft,to,"arrow")
	arrows.flight(shaft,to,loft,arrows.ARROW_SPEED,kind,foe.id,"arrow",sting(t),u.team,u.id,g.tribes.glow(u.team,[g.CYAN,g.FIRE]))
	g.mixbus.spot("launch",t.p,.31,.173,u.id)
