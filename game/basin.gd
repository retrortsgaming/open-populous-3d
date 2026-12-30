extends Node3D
# The far side of the same planet. Companies fight over a shared source of light.
var g
var w
var center
var troops=[]
var convoys=[]
var escorts=[]
var foam              # wakes and seams of the convoys
var passengers=[]
const NearField=preload("res://near_field.gd")
var materials={}
var rng=RandomNumberGenerator.new()
var pulse=.0
var active=false
var facing=[2.36,-.785,-2.36,.785]
var colors=[Color(.023,.132,1.),Color(1.,.026,.009),Color(.018,.58,.045),Color(1.,.53,.008)]
var names=["Azure","Ember","Fern","Ochre"]
var score=[0,0,0,0]
var mode=0
var next=48.
var age=0.
var tick=0.
var dominant=0
var made=false
var report=""
func _init(game):
	g=game
	w=g.world
	center=w.BASIN
	foam=preload("res://boat_wake.gd").new(g)
	rng.seed=w.layout+1001
func close(p):
	return p.distance_to(center)<26.
func active_view():
	return center.distance_to(g.centre)<32.
func tint(o,kind,side):
	var key=kind+str(side)
	var skin=o.get_child(0) if kind!="guard" else o.find_children("*","MeshInstance3D")[0]
	if !materials.has(key):
		var mat
		if kind=="guard":
			mat=ShaderMaterial.new()
			mat.shader=load("res://team.gdshader")
			mat.set_shader_parameter("dye",skin.get_active_material(0).albedo_texture)
		else:mat=skin.material_override.duplicate()
		mat.set_shader_parameter("banner",Vector3(colors[side].r,colors[side].g,colors[side].b))
		materials[key]=mat
	skin.material_override=materials[key]
func props(kind,p,s,team,a=0.):
	var o=g.climate.draw_asset(kind,p,s,a,false,.079)
	o.reparent(self)
	tint(o,kind,team)
	return o
# The flame of a tower stands on the tip of its roof, not at a guessed height.
func seat(tower,row):
	row["tower"]=tower
	g.climate.seat_fire(row)
	row.erase("tower")

func setup():
	var c=g.climate
	var face=c.draw_asset("oracle",center,1.165,-.15,false,.12)
	w.block(center,.84)
	for k in [-1,1]:c.lamp(center+Vector2(2.4*k,1.1),.14,1.25)
	# Every house and tower stands on the plot that was levelled for it.
	var plots={}
	for o in w.basin_plots:plots[o.key]=o.p
	for i in 4:
		var theta=facing[i]
		var vec=Vector2.from_angle(theta)
		for j in range(-4,5):
			var a=theta+j*.155
			var p=center+Vector2.from_angle(a)*(15.35+.75*sin(j*8+i*3))
			if j in [-4,3]:
				if w.altitude(p)<.77:continue
				if w.Plots.ground(w,p,.4)[2]>LEAN:continue
				c.draw_asset("oak",p,1.14)
				w.block(p,.68)
				continue
			if !plots.has([i,j]):continue
			p=plots[[i,j]]
			if j in [-3,2]:
				seat(props("lantern",p,1.75,i,-a-PI*.5),c.lamp(p,3.33,.68,false))
			else:
				c.seat_home(c.lamp(p,1.63 if j==0 else 1.24,.45,false),props("longhouse",p,1.23 if j==0 else .94,i,-a-PI*.5),true,.45)
				c.fence(p-Vector2.from_angle(a)*1.03,a+PI*.5,2,true)
			w.block(p,.68)
		for sign0 in [-1,1]:
			var a=theta+sign0*.43
			if plots.has([i,10+sign0]):
				var pos=plots[[i,10+sign0]]
				seat(props("lantern",pos,1.52,i,-a-PI*.5),c.lamp(pos,2.88,.61,false))
				c.fence(pos+vec*.83,theta+PI*.5,3,true)
				w.block(pos,.53)
			var edge=center+Vector2.from_angle(a)*8.55
			if w.Plots.ground(w,edge,.4)[2]<=LEAN:c.draw_asset("oak",edge,1.1,a)
			if plots.has([i,20+sign0]):
				var post=plots[[i,20+sign0]]
				props("longhouse",post,1.05,i,-a-PI*.5)
				w.block(post,.74)
		for j in 3:
			var a=theta+.38*j-.4
			var obj=props("air",center+vec*17.,1.,i)
			crew(obj,i,true)
			convoys.append([obj,a,17.+2.37*j,true,.89+.18*(j%2)])
		for j in 4:
			var obj=props("skiff",center+vec*24.,1.,i)
			crew(obj,i,false)
			convoys.append([obj,theta+j*.144,23.75+sin(j*.8),false,1.39])
		for j in 2:
			var obj=props("skiff",center+vec*24.,.96,i)
			crew(obj,i,false)
			convoys.append([obj,PI*.5*i,13.4+4.3*j,false,1.,j])
	# Collect the whole vessel only after its wake, rigging and passenger
	# exist. Indices remain stable across both modes and restored worlds.
	for v in convoys:escorts.append(NearField.new(v[0],v[3],v[4],v[4]))
	# How far a boulder reaches from its own origin, which is not its middle.
	var pile=g.asset("stones")
	var box=pile.get_child(0).get_aabb()
	pile.free()
	var reach=Vector2(box.get_center().x,box.get_center().z).length()+maxf(box.size.x,box.size.z)*.42
	for j in 125:
		var a=j*2.4
		var point=center+Vector2.from_angle(a)*rng.randf_range(17.25,21.5)
		var h=w.altitude(point)
		if h<=.06:continue
		var kind="oak" if h>1.16 else "stones"
		# Both numbers are drawn in any case, so the rest of the map stays put.
		var size=rng.randf_range(.41,1.1)
		var spot=footing(point,.4 if kind=="oak" else size*reach)
		if spot==null:continue
		c.draw_asset(kind,spot,size,a)
		settled.append(spot)
	visible=false

# Where a tree or a boulder of the rim can really stand: here, or on the nearest
# gentle ground close by. The rim is mostly cliff, so many find no such place and
# are left out: a bare wall looks right, a boulder glued to it does not.
const LEAN=26.
var settled=[]
func footing(point:Vector2,r:float):
	for ring in 7:
		for i in (1 if ring==0 else 12):
			var p=point+Vector2.from_angle(i*TAU/12.+ring*.26)*w.Plots.wide(w,point)*ring*.45
			var h=w.altitude(p)
			if h<.1:continue
			# Four quick looks first, the exact one only where it may fit.
			if maxf(absf(w.altitude(p+Vector2(r,.0))-w.altitude(p-Vector2(r,.0))),absf(w.altitude(p+Vector2(.0,r))-w.altitude(p-Vector2(.0,r))))>r*1.1:continue
			if ring>0:
				# Moved: keep off the houses, towers and fences and off each other.
				if w.occupied.any(func(o):return o[0].distance_to(p)<o[1]+r+.55):continue
				if settled.any(func(o):return o.distance_to(p)<r+.9):continue
			if w.Plots.ground(w,p,r)[2]<=LEAN:return p
	return null
func crew(obj,side,flying):
	var member=g.asset("guardidle")
	obj.add_child(member)
	member.scale=Vector3.ONE*(.244 if flying else .213)
	member.position=Vector3(0,.122,0) if flying else Vector3(-.348,.127,.066)
	member.rotation.y=1.5
	tint(member,"guard",side)
	var idle=member.get_node("AnimationPlayer")
	var track=idle.get_animation_list()[0]
	var length=idle.get_animation(track).length
	var slot=passengers.size()+1
	var phase=length*fposmod(slot*.618034,1.)
	var pace=.651+.313*fposmod(slot*.41421356,1.)
	idle.play(track)
	idle.seek(phase,true)
	idle.pause()
	passengers.append({"anim":idle,"phase":phase,"length":length,"rate":pace,"last":phase})
var staged=[]
var fittings={}
var fading={}
var pressure=PackedInt32Array()
var salvos=0
var contacts=0
var dodges=0

func soldier(i,j):
	var o=g.asset("guardrun")
	add_child(o)
	tint(o,"guard",i)
	var anim=o.get_node("AnimationPlayer")
	var lib=anim.get_animation_library("")
	if !anim.has_animation("idle"):lib.add_animation("idle",g.clips.guard.get_animation("idle"))
	anim.play("Running")
	anim.seek(fmod((j+2*i+1)*.141,.59))
	anim.set_meta("base_rate",1.)
	anim.speed_scale=g.settings.speed if g.get("settings") else 1.
	var v=Vector2.from_angle(facing[i])
	var d=floori(j/6.)
	var across=(j%6-2.5)*.765+.197*sin(4.91*j+1.69*i)
	var unit={"o":o,"side":i,"p":center,"anim":anim,"dir":v,"start":center+v*(9.6+d*.756)+v.orthogonal()*across,"end":center+v*(.93+d*.63+.183*sin(2.4*j+.327*i))+v.orthogonal()*across*(.84+.061*d),"phase":fmod(1.973*j+.576*i,6.2),"down":0.,"hp":62.,"fire":2.44+.075*((19*j+7*i)%39)}
	unit.role="slinger"
	unit.hero=false
	unit.ragdoll=false
	unit.attack_style="slinger"
	unit.cast=.0
	unit.ship=0
	unit.model=o
	unit.team=i
	unit.slot=i*36+j+1
	unit.id=2000000+unit.slot
	unit.windup=.0
	unit.aim=-PI*.5-unit.dir.angle()
	unit.yaw=unit.aim
	unit.target_idx=0
	unit.bow_slot=2
	unit.stride=.793+.016*((j+i)%9)
	unit.arrive=.0
	unit.appear=.0
	unit.body=o.find_children("*","MeshInstance3D")[0]
	g.craft.equip(unit,false,true)
	fittings[unit.slot]=o.find_children("*","MeshInstance3D",true,false)
	unit.anim.active=false
	unit.o.visible=false
	staged.append(unit)

func warm(count):
	if made or staged.size()>=144:return
	for i in range(staged.size(),mini(144,staged.size()+count)):
		soldier(floori(i/36.),i%36)

func muster():
	if made:return
	warm(144)
	troops=staged
	staged=[]
	pressure.resize(145)
	pressure.fill(0)
	made=true
	for u in troops:
		if u.down<=.0:
			u.anim.active=active
			u.o.visible=true
			u.appear=.29
			fading[u.slot]=true
			u.p=u.start
			play(u,"Running")

func play(u,label):
	if u.anim.current_animation==label:return
	u.anim.play(label,.112,u.stride if label=="Running" else 1.)
# Only actors in a nearby, visible battle receive a pose modifier.
# No impulses, camera state or particle timing feed the order of fire.
func close_action(u):
	return active and g.distance<33. and g.distance_gain(u.p)>.12 and g.visible_at(u.p)

func respond(u,axis,cause):
	var driver=g.combat.motion(u)
	if !driver:return
	driver.arena=true
	var force=.214
	var duration=.278
	match cause:
		"loose":force=.111
		"meteor","shock":
			force=.334
			duration=.367
		"miasma":
			force=.104
			duration=.356
	var side=1. if u.slot%2 else -1.
	driver.impulse(axis if axis!=Vector2.ZERO else u.dir,force,side*force*.383,duration)

func quiet(u):
	if u.o.has_meta("hit_pose"):u.o.get_meta("hit_pose").quiet()

func strike(p,r,d,cause="shock"):
	if !made:muster()
	for u in troops:
		if u.side==0 or u.down>0. or u.p.distance_to(p)>r:continue
		u.hp-=d
		if u.hp<=0.:
			knock(u,0,u.p-p,cause)
		elif active and close_action(u):
			respond(u,u.p-p,cause)
			g.contact(u.p,cause,u.p-p,.63 if cause=="miasma" else .909,.386)

func knock(u,team,velocity=Vector2.ZERO,cause="arrow"):
	u.down=6.75+.125*(u.slot%15)
	u.target_idx=0
	u.windup=.0
	u.grip.lay_down=true
	quiet(u)
	g.bodies.knock(u,velocity,cause)
	score[team]+=1
	if active and cause!="arrow" and close_action(u):g.contact(u.p,cause,velocity,1.036,.414)
func resolve():
	var victor=score.find(score.max())
	if score.count(score.max())==1:
		if g.mp_active and victor in [0,1]:
			g.set_mana(victor,minf(150.,g.get_mana(victor)+55.))
			g.set_hp(victor,minf(480.,g.get_hp(victor)+48.))
			report=names[victor]+" wins the round   /   +55 light, +48 hearth"
		else:
			if victor==0:
				g.mana=minf(150.,g.mana+55.)
				g.hp=minf(480.,g.hp+48.)
			report=names[victor]+" wins the round"+("   /   +55 light, +48 hearth" if victor==0 else "")
	else:report="Stalemate at the oracle"
	if active or victor==(g.local_team if g.mp_active else 0):g.inform(report,4.)
	score=[0,0,0,0]
	next=age+48.
func contact(f):
	var target=f.target-1
	if target<0 or target>=troops.size():return
	var u=troops[target]
	if u.down>0. or u.side==f.side:return
	if f.to.distance_to(w.spot(u.p,.456))>.471:
		dodges+=1
		if active:g.mixbus.arrow_hit(f.q,u.id,"soil",.127)
		return
	u.hp-=f.damage
	contacts+=1
	var axis=f.q-w.coords(f.from) if active or u.hp<=.0 else Vector2.ZERO
	if active:
		var nearby=close_action(u)
		if nearby and u.hp>.0:respond(u,axis,"arrow")
		if nearby or pulse<=.0 or u.hp<=.0:g.contact(f.q,"arrow",axis,.873,.456)
		if pulse<=.0:pulse=.154
		g.mixbus.arrow_hit(f.q,u.id,"flesh",.221)
	if u.hp<=0.:knock(u,f.side,axis)

func attack(u,o):
	var ar=g.combat.arrows
	var p=ar.muzzle(u.p,u.yaw,u.bow_slot,.39)
	var to=w.spot(o.p,.456)
	var rise=ar.loft(p,to,"arena")
	ar.flight(p,to,rise,12.41,"basin",o.slot,"arena",15.86-clampf(p.distance_to(to)*.349,.0,3.8),u.side,u.id,colors[u.side])
	if active:
		if close_action(u):respond(u,u.p-o.p,"loose")
		g.mixbus.spot("launch",u.p,.223,.326,u.id)
	salvos+=1
	u.fire=3.12+.114*(u.slot%6)

func pick_target(u):
	# A flight is fixed at release. Spread fire between live opponents
	# using stable slot order, distance, current facing and volley pressure.
	var best=0
	var cost=INF
	pressure.fill(0)
	for mate in troops:
		if mate.target_idx>0 and mate.down<=.0:pressure[mate.target_idx]+=1
	for o in troops:
		if o.side==u.side or o.down>.0 or o.p.distance_squared_to(center)>=65.:continue
		var d2=u.p.distance_squared_to(o.p)
		var difference=absf(angle_difference(u.yaw,PI*.5-(o.p-u.p).angle()))
		var rank=d2+1.41*difference+pressure[o.slot]*5.6
		if rank<cost:
			cost=rank
			best=o.slot
	return best

func up(u):
	u.erase("last_step")
	u.hp=62.
	u.p=u.start
	u.yaw=-PI*.5-u.dir.angle()
	u.o.transform=Transform3D(w.frame(u.p).rotated(w.up(u.p),u.yaw).scaled(Vector3.ONE*.39),w.spot(u.p,.012))
	u.target_idx=0
	u.windup=.0
	u.appear=.344
	fading[u.slot]=true
	u.grip.lay_down=false
	u.anim.active=active
	if active:play(u,"Running")
	for item in fittings[u.slot]:item.transparency=.998
	u.o.visible=true

func march(dt):
	pressure.fill(0)
	for u in troops:
		if u.down>0.:continue
		if u.p==center:u.p=u.start
		if g.climate.state.z>.32 and active:w.foot(u)
		var at=u.end+Vector2.from_angle(age*.8+u.phase)*.327
		u.marching=u.p.distance_squared_to(u.end)>.181
		var rate=1.38+.20*cos(u.phase)
		if u.marching:u.p=u.p.move_toward(at,dt*rate)
		elif u.target_idx==0 and u.windup<=.0:u.p=u.p.move_toward(at,dt*.257)

func step(dt):
	if !made:return
	age+=dt
	if age>=next:resolve()
	tick-=dt
	pulse-=dt
	if tick<=.00001:
		var delta=.10
		tick=delta
		march(delta)
	for u in troops:
		if u.down>0.:
			u.down-=dt
			if u.down<=.0:up(u)
			continue
		u.appear=maxf(.0,u.appear-dt)
		u.fire-=dt
		if u.get("marching",true):
			if active:play(u,"Running")
			continue
		if u.fire>.238:
			if active and u.fire<2.22:play(u,"idle")
			continue
		if u.target_idx==0:u.target_idx=pick_target(u)
		if !u.target_idx:
			if active:play(u,"idle")
			continue
		var foe=troops[u.target_idx-1]
		if foe.down>0. or foe.side==u.side:
			u.target_idx=0
			u.windup=.0
			u.fire=.373
			if active:play(u,"idle")
			continue
		u.aim=PI*.5-(foe.p-u.p).angle()
		u.yaw=rotate_toward(u.yaw,u.aim,dt*9.3)
		if u.windup<=.0:
			if u.fire>.0 or absf(angle_difference(u.yaw,u.aim))>.164:continue
			var ar=g.combat.arrows
			var pitch=ar.angle(w.spot(u.p,.568),w.spot(foe.p,.456),"arena")
			u.grip.released=false
			u.bow_slot=g.craft.solve.choose(pitch)
			u.grip.tip_pitch=g.craft.solve.BINS[u.bow_slot]
			if active:play(u,"loose"+str(u.bow_slot))
			u.windup=.575
		else:
			u.windup-=dt
			if u.windup<=.00001:
				u.grip.release_arrow()
				if absf(angle_difference(u.yaw,u.aim))<.173:attack(u,foe)
				else:u.fire=.667
				u.windup=.0
				u.target_idx=0
func restored():
	if !made:return
	pressure.resize(145)
	pressure.fill(0)
	for u in troops:
		if u.down>.0:
			u.o.visible=false
			u.anim.active=false
			continue
		u.grip.tip_pitch=g.craft.solve.BINS[u.bow_slot]
		u.o.transform=Transform3D(w.frame(u.p).rotated(w.up(u.p),u.yaw).scaled(Vector3.ONE*.39),w.spot(u.p,.012))
		u.anim.active=active
		pose(u)

func pose(u):
	u.grip.released=u.windup<=.0
	var label="Running" if u.get("marching",true) else "idle"
	if u.windup>.00001:
		label="loose"+str(u.bow_slot)
		play(u,label)
		u.anim.seek(.575-u.windup,true)
	else:play(u,label)

# This is a scenic crew. The matched clip comes from the same clock as
# its craft, so the first frame after a pan, pause or load has the same
# pose. Only nearby and visible actors need a fresh skeleton evaluation.
func deck_pose(i,t,dt):
	var lens=escorts[i]
	var root=lens.body
	var eye=g.cam.position-root.position
	var sq=eye.length_squared()
	if sq<2153. or lens.hold>.0 or lens.ease>.0:
		lens.step(g,dt)
	if sq>729. and lens.shown<=.0:return
	var z=eye.dot(g.cam.basis.z)
	if lens.shown<=.0 and (z< -2. or absf(eye.dot(g.cam.basis.x))>z*1.35+2.):return
	sample_deck(i,t)

func sample_deck(i,t):
	var crew0=passengers[i]
	var mark=pingpong(crew0.phase+t*crew0.rate,crew0.length)
	if mark==crew0.last:return
	crew0.last=mark
	crew0.anim.seek(mark,true)

func render(t):
	var near=g.centre.distance_to(center)<50. and !g.front
	# Prewarm hidden art in small slices. Simulation begins
	# on explicit player activation, never because a camera drew one frame.
	if !made and g.elapsed>.44 and staged.size()<144:warm(1)
	if active!=near:
		active=near
		visible=active
		for u in troops:
			u.anim.active=near and u.down<=.0
			if u.anim.active:pose(u)
			else:quiet(u)
		if !active:foam.clear()
	if !active:return
	for key in materials:
		materials[key].set_shader_parameter("climate",g.climate.state)
		if str(key).begins_with("skiff"):materials[key].set_shader_parameter("time",t)
	for u in troops:
		if u.down>.0:continue
		if fading.has(u.slot):
			var veil=smoothstep(.0,.314,u.appear)
			for item in fittings[u.slot]:item.transparency=veil
			if veil<=.002:fading.erase(u.slot)
		var pos=w.spot(u.p,.012)
		if u.o.position.length()>30 and u.o.position.distance_to(pos)<1.:pos=u.o.position.lerp(pos,1.-exp(-g.get_process_delta_time()*16.))
		u.o.transform=Transform3D(w.frame(u.p).rotated(w.up(u.p),u.yaw).scaled(Vector3.ONE*.39),pos)
	var dt=g.get_process_delta_time() if g.state=="play" else .0
	foam.tick_at(t)
	for i in convoys.size():
		var v=convoys[i]
		var way=course(.0,v,t)
		var a=way[1]
		var q=way[0]
		var b=way[2]
		var sea=null
		if !v[3] and g.get("water"):
			var xform=g.water.hull(q,b,v[4],t)
			sea=xform
			v[0].transform=Transform3D(xform.basis.scaled(Vector3.ONE*v[4]),xform.origin)
		else:
			var h=3.8+.43*sin(t*.71+a*3.) if v[3] else .03*cos(t*3.1+a)
			v[0].transform=Transform3D(b.scaled(Vector3.ONE*v[4]),w.spot(q,h))
		deck_pose(i,t,dt)
		if sea!=null:
			# The two in the inner water swing out and drift back: white water on the way out.
			foam.scenic(i,sea,1.1 if v.size()<6 else .8*cos(t*.19),v[4],.079,clampf(escorts[i].shown,.0,1.),dt,was.bind(v,t))
	foam.draw()

# Place, angle and bearing of one craft of the convoys, so many seconds ago. The skiffs
# go round the other way than the balloons, bow first like them.
func course(ago,v,t)->Array:
	t-=ago
	var a=v[1]+t*(.014 if v[3] else -.024)
	if v.size()>5:a=v[1]
	var q=center+Vector2.from_angle(a)*(v[2]+(sin(t*.19)*1.5 if v.size()>5 else 0.))
	var turn=.0 if v.size()>5 else (-PI*.5 if v[3] else PI*.5)
	return [q,a,w.frame(q).rotated(w.up(q),turn-a)]

func was(ago,v,t)->Transform3D:
	var way=course(ago,v,t)
	return Transform3D(way[2],w.up(way[0])*w.R)
