extends RefCounted

# A simulation owns each trajectory from release to contact. Locked arrows
# predict travel once. A target running out of the landing point can evade.
var g
var w
var gear
var ribbon
var launches=0
var contacts=0
var misses=0
var cast_count=0
var tracking=[]
var trace=false
# Quiet bolts share three small lamps. The rest carry only their thread.
const Looks=preload("res://looks.gd")
const LAMPS=3
var quiet=false
var lit=[]
const ARROW_SPEED=11.8
const COIL_SPEED=13.7
const BOLT_SPEED=10.4

func _init(game):
	g=game
	w=g.world
	gear=g.craft
	gear.archery()
	ribbon=weave()

func weave():
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat=ShaderMaterial.new()
	quiet=Looks.on("priest_light")
	mat.shader=preload("res://bolt_thread.gdshader") if quiet else preload("res://filament.gdshader")
	tool.set_material(mat)
	for strand in 4:
		var axis=Vector3.RIGHT if strand%2==0 else Vector3.UP
		for j in 35:
			for tip in [0,1,2,2,3,0]:
				var side=-1. if tip in [0,3] else 1.
				var t=(j+int(tip>=2))/35.
				tool.set_uv(Vector2(side,t))
				tool.set_color(Color([.0,.03,.69,.97][strand],.0,.0))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(axis*side+Vector3.BACK*t)
	var mesh=tool.commit()
	mesh.custom_aabb=AABB(Vector3(-3,-3,-3),Vector3(6.,6.,22.))
	return mesh

func point(o,kind,ahead=.0):
	var p=o.p
	if kind=="tower":return w.spot(p,1.879*(.81 if o.has("outpost") else 1.))
	if kind=="site" or kind=="hearth":return w.spot(p,.86 if kind=="hearth" or o.kind=="hearth" else (.46 if o.state=="building" else .737))
	if kind=="craft":
		if ahead>.0 and o.phase=="moving" and o.index<o.route.size():p=p.move_toward(o.route[o.index],o.velocity*ahead)
		return w.up(p)*(w.R+o.alt+(.379 if o.air else .318))
	if kind=="basin":return w.spot(p,.456)
	if kind=="wolf":
		if ahead>.0:p=g.wildlife.predict(o,ahead)
		return w.spot(p,.24)
	var h=.56 if o.hero else .337
	if o.get("air",.0)>.0:h+=o.get("flight_height",.0)
	elif ahead>.0 and o.moving and o.index<o.route.size() and o.stun<=0.:p=p.move_toward(o.route[o.index],o.speed*ahead)
	return w.spot(p,h)

func lead(a,o,kind,speed,wait=.0):
	var plain=point(o,kind)
	if kind=="unit" and (!o.moving or o.air>.0 or o.stun>.0 or o.index>=o.route.size()):return plain
	if (kind=="craft" and o.phase!="moving") or kind in ["tower","site","hearth","basin"]:return plain
	var duration=clampf(plain.distance_to(a)/speed,.066,1.37)
	return point(o,kind,duration+wait)

func loft(a,b,arm,check=true):
	var length=a.distance_to(b)
	var rise=minf(.839,length*length*(.019 if arm=="volley" else (.024 if arm in ["arrow","arena"] else .0074)))
	if check and length>1.17:
		var slices=clampi(ceili(length*.93),3,10)
		for j in range(1,slices):
			var t=float(j)/slices
			var q=a.lerp(b,t)
			var ground=w.altitude(w.coords(q))
			rise=maxf(rise,(w.R+ground+.102-q.length())/(4.*t*(1.-t)))
	return (a+b).normalized()*minf(rise,1.83)

func angle(a,goal,arm):
	var first=goal-a+loft(a,goal,arm)*4.
	return asin(clampf(first.normalized().dot(a.normalized()),-1.,1.))

func flight(a,b,arc,speed,kind,id,arm,damage,side,source,hue):
	var length=a.distance_to(b)
	var age=maxf(.075,length/speed)
	var cast=arm in ["aid","flare"]
	if cast:age=maxf(.153,age)
	var f={"kind":kind,"from":a,"to":b,"arc":arc,"q":w.coords(b),"tint":hue,"target":id,"damage":damage,"age":.0,"duration":age,"arm":arm,"side":side,"caster":source,"cast":cast,"whistle":length>2.6 and !cast}
	g.add_flight(f)
	launches+=1
	if cast:cast_count+=1
	if trace:tracking.append(["release",g.elapsed,f.serial,source,kind,id,arm,a,b,arc])
	return f

# Analytic end of the held shaft at string release. Use the same dimensions
# as bow_clips, with no animation playback time or current skeleton reads.
func muzzle(p,yaw,slot,size):
	var aim=w.frame(p).rotated(w.up(p),yaw)
	return w.spot(p,.012)+muzzle_local(aim,slot,size)

func muzzle_local(aim,slot,size):
	var pitch=gear.solve.BINS[slot]
	var nose=aim.rotated(aim.x,-pitch)
	var hand=aim*Vector3(-.052,1.356,.119)+nose.z*gear.solve.extension(pitch)
	var nock=Vector3(-.059,.044,.944-.157)
	return (hand+nose*Basis(Vector3.BACK,-.08)*nock)*size

func throw_from(u,o,kind):
	var bow=u.attack_style=="archer"
	var mend=u.role=="mender"
	var arm="arrow" if bow else ("aid" if mend else "flare")
	var col=Color("78ffb4") if mend else g.tribes.glow(u.team,[Color("609dff"),g.FIRE])
	var shot=ARROW_SPEED if bow else COIL_SPEED
	var align=w.frame(u.p).rotated(w.up(u.p),u.yaw)
	var start=w.spot(u.p,.012)
	if bow:
		start=muzzle(u.p,u.yaw,u.bow_slot,.299)
	elif mend:
		start+=align*gear.solve.GEM_POINT*.299
	else:
		start+=align*Vector3(.0,.743,.192)
	var end=lead(start,o,kind,shot)
	if start.distance_to(end)<.073:
		start-=align.z*.112
	var arc=loft(start,end,arm)
	var facing=(end-start+4.*arc).normalized()
	if bow and facing.dot(align.z)<.143 and u.p.distance_to(o.p)>.65:return false
	if bow:g.mixbus.spot("launch",u.p,.42,.19,u.id)
	else:g.mixbus.spell_release(u.p,u.id,mend)
	flight(start,end,arc,shot,"aid" if mend else kind,o.id,arm,u.time,u.team,u.id,col)
	return true

func standalone(p,q,col,id,damage,h,kind):
	var a=w.spot(p,h)
	var b=w.spot(q,.382)
	var arc=loft(a,b,"flare")
	return flight(a,b,arc,COIL_SPEED,kind,id,"flare",damage,-1,0,col)

# Once contact has committed, the trailing light can run out through the
# landing point without holding a live flight or applying a second hit.
func afterglow(f):
	var group=g.flight_nodes.get(f.serial)
	if !is_instance_valid(group):return
	g.flight_nodes.erase(f.serial)
	var length=f.from.distance_to(f.to)
	var segment=minf(.92,1.98/maxf(.251,length))
	var span=maxf(.074,segment*f.duration)
	var lamp=group.get_child(0)
	var arm=.0 if f.arm=="aid" else 1.
	var age=f.age
	lamp.position=group.to_local(f.to)
	for i in range(dimming.size()-1,-1,-1):
		if !is_instance_valid(dimming[i]):dimming.remove_at(i)
	dimming.append(group)
	var tw=group.create_tween()
	tw.tween_method(func(t):group.set_instance_shader_parameter("travel",Vector4(length,1.+t*segment,age+t*span,arm)),.0,1.04,span)
	tw.parallel().tween_property(lamp,"light_energy",.0,span)
	tw.tween_callback(group.queue_free)

# Once contact has committed, the shaft is presentation-only. Pin a
# bolt into timber for a beat, let a parried arrow ricochet, and let a
# miss keep falling along the last tangent rather than vanishing midair.
var spent=[]
var dimming=[]
var closing=[]
var ended=false

func penetration(f):
	var inset=.0
	if f.kind=="tower":inset=.193
	elif f.kind=="site":inset=.411
	elif f.kind=="hearth":inset=.769
	return minf(inset,f.from.distance_to(f.to)*.49)

func terminal_tip(f):
	return f.to-(f.to-f.from-4.*f.arc).normalized()*penetration(f)

func struck_shell(f,mark):
	if !mark:return null
	if f.kind=="tower":return mark.tower
	if f.kind=="hearth":return g.home_node
	if f.kind=="site" and g.village:
		var art=g.village.visuals.get(mark.id)
		if art:return art.node if is_instance_valid(art.node) else art.foundation
	return null

func spend(f):
	var mesh=g.flight_nodes.get(f.serial)
	if !is_instance_valid(mesh):return
	if f.kind=="basin" and !g.basin.active:return
	if !g.visible_at(f.q) or (g.state!="menu" and g.distance_gain(f.q)<.04):return
	for i in range(spent.size()-1,-1,-1):
		if !is_instance_valid(spent[i]):spent.remove_at(i)
	if spent.size()>=26:return
	var dir=(f.to-f.from-4.*f.arc).normalized()
	if dir==Vector3.ZERO:return
	var up=f.to.normalized()
	var right=up.cross(dir).normalized()
	if right.length_squared()<.2:right=w.frame(f.q).x
	var size=.554 if f.arm=="volley" else (.39 if f.arm=="arena" else .299)
	var shaft=.944*size
	var target=resolved(f,f.kind)
	var hard=f.kind in ["tower","hearth","site"]
	var tolerance=.894 if hard or f.kind=="craft" else (.471 if f.kind=="basin" else .399)
	var hit=target and point(target,f.kind).distance_to(f.to)<=tolerance
	var side=1. if f.serial%2 else -1.
	var tw=mesh.create_tween()
	tw.set_speed_scale(g.settings.speed)
	g.flight_nodes.erase(f.serial)
	spent.append(mesh)
	var frame=Basis(Quaternion(Vector3.BACK,dir))
	var origin=terminal_tip(f)
	mesh.transform=Transform3D(frame.scaled(Vector3.ONE*size),origin-dir*shaft)
	if hard and hit:
		# The last shaft can outlive a collapsing target. Capture a weak
		# reference, so a deleted node is never passed into the callback.
		var mount=struck_shell(f,target)
		var pin=weakref(mount) if is_instance_valid(mount) else null
		var inverse=mount.global_transform.affine_inverse() if pin else Transform3D.IDENTITY
		var rest=.417 if f.kind=="tower" else .356
		var sway=func(t):
			var shell=pin.get_ref() if pin else null
			if !is_instance_valid(shell):
				mesh.transparency=1.
				return
			var bend=sin(t*31.)*exp(-9.*t)*.084
			var axis=dir.rotated(right,bend)
			var pose=Transform3D((Basis(right,bend)*frame).scaled(Vector3.ONE*size),origin-axis*shaft)
			mesh.global_transform=shell.global_transform*inverse*pose
			var cover=g.sight.fraction(shell) if g.sight else .0
			if shell.get_child_count()>0 and shell.get_child(0) is GeometryInstance3D:
				cover=maxf(cover,shell.get_child(0).transparency)
			mesh.transparency=lerpf(cover,1.,smoothstep(.404,1.,t))
		sway.call(.0)
		tw.tween_method(sway,.0,1.,rest)
	else:
		var lift=.67 if hit else minf(-.12,dir.dot(up)*3.76)
		var walk=dir-up*dir.dot(up)
		var velocity=walk*(-.841 if hit else 3.61)+right*(.497*side if hit else .0)
		var floor0=maxf(.0,w.altitude(f.q))
		var gap=maxf(.024,f.to.length()-w.R-floor0)
		var span=clampf((lift+sqrt(lift*lift+26.*gap))/13.,.11,.54)
		var ray=velocity*span
		var limit=w.coords(origin+ray)
		var ground=w.up(limit)*(w.R+maxf(.0,w.altitude(limit))+.018)
		var end=ground if gap<1.53 else origin+ray+up*(lift*span-6.5*span*span)
		var roll=right*(.845*side)
		var stop=(walk*.396+roll).normalized() if hit else (walk-up*1.52).normalized()
		var angle=dir.angle_to(stop)
		var pivot=dir.cross(stop).normalized()
		if pivot==Vector3.ZERO:pivot=right
		var toss=func(t):
			var axis=Basis(pivot,angle*smoothstep(.0,1.,t))
			var tip=origin.lerp(end,t)+up*(6.5*span*span*t*(1.-t))
			mesh.transform=Transform3D((axis*frame).scaled(Vector3.ONE*size),tip-axis*dir*shaft)
			mesh.transparency=smoothstep(.69,1.,t)
		tw.tween_method(toss,.0,1.,span)
	tw.tween_callback(mesh.queue_free)

func step(f):
	if f.age>=f.duration:
		if f.cast:afterglow(f)
		else:spend(f)
	# Start the air pass just before halfway. Its fletching peak is
	# 80 to 117 ms into the sample, ahead of the actual impact.
	if f.whistle and f.age>=maxf(.013,f.duration*.5-.093):
		f.whistle=false
		if f.age<f.duration and (f.kind!="basin" or g.basin.active):
			g.mixbus.spot("arrow",w.coords(f.from.lerp(f.to,.5)),.126 if f.kind=="basin" else .184,.266,f.caster)

func resolved(f,kind):
	var target=g.combat.resolve(kind,f.target)
	if target==null:return null
	if kind=="basin":return target if target.down<=.0 and target.side!=f.side else null
	if kind=="tower" and target.team<0:return null
	var aid=kind=="aid"
	var kin=g.tribes.side
	if f.side>=0 and (kin[target.team]==kin[f.side])!=aid:return null
	# Allegiances may change after release. Honour both the original and
	# current faction without erasing a fallen archer's final arrow.
	if f.side>=0 and f.caster>0:
		var actor=g.combat.watch.get_id(f.caster-850000) if f.caster>=850000 else g.by_id(f.caster)
		if actor and actor.team!=f.side and (actor.team<0 or (kin[target.team]==kin[actor.team])!=aid):return null
	return target

func missed_shaft(f):
	if w.altitude(f.q)<.09:
		g.mixbus.spot("splash",f.q,.19,.38,f.caster)
	else:
		g.mixbus.arrow_hit(f.q,f.caster,"soil",.216)

func shaft_surface(kind,target):
	if kind=="wolf":return "flesh"
	if kind=="unit":return "shield" if target.ward else "flesh"
	if kind=="hearth" or (kind=="site" and target.kind=="hearth"):return "stone"
	return "timber"

func landed(f):
	var kind=f.kind
	if trace:tracking.append(["contact",g.elapsed,f.serial,f.target])
	if kind=="basin":
		g.basin.contact(f)
		return
	if kind=="bolt" and f.target==0:kind="hearth";f.target=1
	var target=resolved(f,kind)
	if target==null:
		if !f.cast:missed_shaft(f)
		return
	if !f.cast:
		var d=point(target,kind).distance_to(f.to)
		var tol=.399 if kind not in ["craft","site","tower"] else .894
		if d>tol:
			misses+=1
			missed_shaft(f)
			return
		var point0=w.coords(terminal_tip(f)) if kind in ["tower","site","hearth"] else f.q
		g.mixbus.arrow_hit(point0,f.caster,shaft_surface(kind,target))
	else:
		g.mixbus.spell_contact(f.q,f.caster,kind=="aid")
	contacts+=1
	var velocity=f.q-w.coords(f.from)
	velocity.x=wrapf(velocity.x,-w.span*.5,w.span*.5)
	var tip=terminal_tip(f) if kind in ["site","tower","craft"] else Vector3.ZERO
	# Suppress only the generic hit inside this one synchronous damage
	# callback. Its visible flinch, material break and death still fire.
	g.mixbus.shaft_contact=true
	g.combat.impact(kind,f.target,f.damage,velocity.normalized(),f.arm,tip)
	g.mixbus.shaft_contact=false

func make(f):
	var group=MeshInstance3D.new()
	group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.board.add_child(group)
	if f.cast:
		group.mesh=ribbon
		group.position=f.from
		var forward=f.from.direction_to(f.to)
		if forward==Vector3.ZERO:forward=Vector3.BACK
		group.basis=Basis(Quaternion(Vector3.BACK,forward))
		group.set_instance_shader_parameter("arch",group.basis.inverse()*f.arc)
		group.set_instance_shader_parameter("hue",f.tint)
		var light=g.fx.radiance(group,f.tint,2.1,.0,1.38)
		light.omni_attenuation=1.36
		if quiet:
			for i in range(lit.size()-1,-1,-1):
				if !is_instance_valid(lit[i]) or lit[i].is_queued_for_deletion():lit.remove_at(i)
			light.light_color=Color("a6f08c") if f.arm=="aid" else f.tint.lerp(Color("ffb066"),.12)
			light.light_energy=g.fx.test_gain*(.34 if f.arm=="aid" else .62)
			light.omni_range=1.5
			light.visible=lit.size()<LAMPS
			if light.visible:lit.append(light)
	else:group.mesh=gear.meshes["shaft"]
	g.flight_nodes[f.serial]=group
	return group

func draw(f):
	if f.kind=="basin" and !g.basin.active:return
	var group=g.flight_nodes.get(f.serial)
	if !group:group=make(f)
	var t=clampf((f.age+minf(.024,g.step_bank))/f.duration,.0,1.)
	pose(f,group,t,f.age)

func pose(f,group,t,time):
	var p=f.from.lerp(f.to,t)+f.arc*(4.*t*(1.-t))
	if f.cast:
		group.set_instance_shader_parameter("travel",Vector4(f.from.distance_to(f.to),t,time,0. if f.arm=="aid" else 1.))
		group.get_child(0).position=group.to_local(p)
		return
	var dir=(f.to-f.from+4.*f.arc*(1.-2.*t)).normalized()
	if dir==Vector3.ZERO:dir=Vector3.BACK
	p-=dir*penetration(f)*smoothstep(.0,1.,t)
	var frame=Basis(Quaternion(Vector3.BACK,dir))
	var scale0=.554 if f.arm=="volley" else (.39 if f.arm=="arena" else .299)
	group.transform=Transform3D(frame.scaled(Vector3.ONE*scale0),p-dir*(.944*scale0))

# Keep only the rendered geometry moving once the simulation has ended.
# A regular pause never enters here. No impacts, score or sound callbacks.
func settle(t):
	if !ended:
		ended=true
		for group in spent+dimming:
			if is_instance_valid(group):group.process_mode=Node.PROCESS_MODE_ALWAYS
		for f in g.flights:
			var group=g.flight_nodes.get(f.serial)
			if !is_instance_valid(group) or !f.has("from") or !f.has("to"):continue
			var meteor=f.kind in ["rock","fireball"]
			var span=maxf(.1,f.duration-f.age)
			var glow=.0
			var decay=.12
			if !meteor and f.cast:
				glow=group.get_child(0).light_energy
				var length=f.from.distance_to(f.to)
				decay=maxf(.11,(minf(.92,1.98/maxf(.251,length))+.05)*f.duration)
			closing.append([group,f,span,decay,glow])
	for i in range(closing.size()-1,-1,-1):
		var scene=closing[i]
		var group=scene[0]
		var f=scene[1]
		var span=scene[2]
		var decay=scene[3]
		if !is_instance_valid(group) or group.is_queued_for_deletion() or t>=span+decay:
			if is_instance_valid(group):group.queue_free()
			g.flight_nodes.erase(f.serial)
			closing.remove_at(i)
			continue
		var progress=lerpf(clampf(f.age/f.duration,.0,1.),1.,clampf(t/span,.0,1.))
		if f.kind=="fireball":g.mage.look.finish(f,group,progress,smoothstep(span*.94,span+decay,t))
		elif f.kind=="rock":
			group.position=f.from.lerp(f.to,progress)
			g.fx.casting.rock_pose(group,progress,f.serial)
			var opacity=1.-smoothstep(span*.94,span+decay,t)
			group.scale=Vector3.ONE*maxf(.001,opacity)
			for part in group.get_children():
				if part is GeometryInstance3D:part.transparency=1.-opacity
		elif f.cast:
			pose(f,group,progress,f.age+t)
			if t>span:
				var segment=t-span
				var arc=Vector4(f.from.distance_to(f.to),1.+segment/f.duration,f.age+t,0. if f.arm=="aid" else 1.)
				group.set_instance_shader_parameter("travel",arc)
				group.get_child(0).light_energy=scene[4]*(1.-smoothstep(.0,decay,segment))
		else:
			pose(f,group,progress,f.age+t)
			group.transparency=smoothstep(span*.93,span+decay,t)
