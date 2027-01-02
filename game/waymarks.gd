extends Node3D
# Each patch uses the actual elevation cells and diagonal of the globe.
# Meshes and materials are shared. Per-instance parameters carry only
# the marker's colour, exposure and geometry.
const SHADER=preload("res://ring.gdshader")
const PICK=preload("res://ring_pick.gdshader")
const Looks=preload("res://looks.gd")
const FRIEND=Color("69c4ff")
const LEADER=Color("ffd371")
const FOE=Color("ff7456")
const NEUTRAL=Color("ffc671")
const OK=Color("8eeafa")
const NAMES=["west","east","crown","reach","fifth","gate5","gate6"] # a shared map may have five
var g
var w
var mats={}
var nets={}
var zones={}
var air_marks=[]
var age=.0
var range_age=.0
var last_order=.0
var last_spell=""
var hulls=[]        # a ring for every selected boat: [name of its zone, boat]
const MANY=14
var shade=.0
var strength=1.
var test_intensity=1.
var glow
func _init(game):
	g=game
	w=g.world
	glow=preload("res://build_glow.gd").new(g)
	if OS.get_cmdline_user_args().has("--test-run"):
		if OS.get_cmdline_user_args().has("faint"):test_intensity=.69
		if OS.get_cmdline_user_args().has("bold"):test_intensity=1.38
func patch(extent):
	if nets.has(extent):return nets[extent]
	var rows=extent*2+1
	var verts=PackedVector3Array()
	var ind=PackedInt32Array()
	for y in range(-extent,extent+1):
		for x in range(-extent,extent+1):
			var a=verts.size()
			verts.append(Vector3(float(x)*.5,.0,float(y)*.5))
			if x<extent and y<extent:ind.append_array(PackedInt32Array([a,a+1,a+rows,a+1,a+rows+1,a+rows]))
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_INDEX]=ind
	var surface=ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	nets[extent]=surface
	return surface
func create(parent,radius,mode):
	var extent=ceili((radius+.23)*2)+1
	var node=MeshInstance3D.new()
	node.mesh=patch(extent)
	if !mats.has(mode):
		var mat=ShaderMaterial.new()
		mat.shader=PICK if mode==0 and Looks.on("panel_bars") else SHADER
		mat.set_shader_parameter("field",w.tex)
		mat.set_shader_parameter("kind",mode)
		mats[mode]=mat
	node.material_override=mats[mode]
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin=2.2
	node.visible=false
	parent.add_child(node)
	return node
func boot():
	for i in g.gates.size():
		var marker=create(self,4.1,1)
		zones[NAMES[i]]=zone(marker,g.gates[i].p,3.95,.035,NEUTRAL,1)
	for i in g.active_crossings.size():
		zones["ford"+str(i)]=zone(create(self,.87,2),g.active_crossings[i],.67,.029,NEUTRAL,2)
	zones.move=zone(create(self,2.,2),g.BASE,1.,.04,FRIEND,2)
	zones.aim=zone(create(self,6.4,1),g.BASE,2.,.042,OK,1)
	zones.pending=zone(create(self,6.4,1),g.BASE,1.,.04,LEADER,1)
	zones.chant=zone(create(self,2.4,2),g.BASE,1.,.021,OK,2)
	var widest=g.A.ACTIONS.values().reduce(func(most,item):return maxf(most,item.get("range",.0)),.0)
	zones.range=zone(create(self,widest*(1.+preload("res://casting.gd").HILL),1),g.BASE,widest,.048,LEADER,1)
	zones.keep=zone(create(self,8.2,1),g.BASE,1.,.034,FOE,1)
	zones.ship=zone(create(self,2.4,2),g.BASE,1.86,.031,FRIEND,2)
	hulls=[["ship",0]]
	air_marks=[air_mark(0),air_mark(1)]
func zone(node,p,r,width,c,kind):
	node.position=w.spot(p)
	return {"node":node,"p":p,"r":r,"size0":r,"width":width,"color":c,"alpha":.0,"level":.0,"kind":kind,"count":56.}
func unit(node):
	return create(node,.52,0)
func display(node,r,width,count,color,power):
	node.visible=power>.003
	if !node.visible:return
	var hue=color.srgb_to_linear()
	node.set_instance_shader_parameter("paint",Vector4(hue.r,hue.g,hue.b,test_intensity*power))
	node.set_instance_shader_parameter("extent",Vector3(r,width,count))
# Nobody chosen and every ring faded out: nothing to do for a whole army.
var glowing=true
func animate_units(dt):
	if g.chosen.is_empty() and !glowing:return
	glowing=false
	var pulse=1.+.017*sin(age*2.67)
	var reach=1.-smoothstep(41.,55.,g.distance)
	var sun=1.-.19*g.climate.state.x
	# Selection can include an entire army. Compare the stable roster
	# keys once instead of repeatedly comparing full unit dictionaries.
	var chosen:Array=g.chosen
	var marked={}
	if chosen.size()>=16:
		for u in chosen:marked[u.id]=true
	for u in g.units:
		if u.team!=g.me or u.ship or u.garrison or u.home_phase or u.role=="echo":
			if u.lit>0.:
				u.lit=.0
				u.halo.visible=false
			continue
		var selected=marked.has(u.id) if !marked.is_empty() else chosen.has(u)
		var goal=reach if selected and !g.photo and !u.get("fallen",false) and u.air<.02 and u.get("debark",.0)<=.0 else .0
		if goal<=0. and u.lit<=.0:continue
		u.lit=move_toward(u.lit,goal,dt*(6.9 if goal>u.lit else 4.5))
		glowing=true
		var fade=smoothstep(.0,1.,u.lit)
		var radius=(.445 if u.hero else .349)*pulse*(.933+fade*.067)
		var width=.0111 if u.hero else .0094
		display(u.halo,radius,width,0.,LEADER if u.hero else FRIEND,(.65 if u.hero else .583)*fade*sun)
# Reserve two reusable rings so switching craft can ease the old one away
# in place. A positive key belongs to a ferry. Only -1 is the wind scout.
func air_mark(index):
	var mesh=create(self,1.14,3)
	mesh.name="BasketRing"+str(index)
	return {"node":mesh,"key":0,"phase":.0}

func clear_air(mark):
	mark.node.visible=false
	mark.phase=.0
	mark.key=0

func air_selection(dt,shown,near,picked):
	var keys=[]
	if shown and !g.front and near>.0:
		for craft in picked:
			if craft.air and craft.team==g.me and craft.hp>.0 and keys.size()<MANY:keys.append(craft.id)
		if keys.is_empty() and g.scout and g.scout.selected:keys.append(-1)
	for key in keys:
		if air_marks.any(func(mark):return mark.key==key):continue
		# A free ring, a new one for a large group, or the one that is fading already.
		var slot=null
		for mark in air_marks:
			if mark.key==0 and slot==null:slot=mark
		if slot==null and keys.size()>1 and air_marks.size()<MANY+2:
			slot=air_mark(air_marks.size())
			air_marks.append(slot)
		for mark in air_marks:
			if slot==null and !(mark.key in keys):slot=mark
		if slot==null:continue
		clear_air(slot)
		slot.key=key
	for mark in air_marks:
		if mark.key==0:continue
		if !shown or g.front or near<=.0:
			clear_air(mark)
			continue
		var active=mark.key in keys
		mark.phase=move_toward(mark.phase,1. if active else .0,dt*(6.9 if active else 4.5))
		if mark.phase<=.0 and !active:
			clear_air(mark)
			continue
		if mark.key<0:
			# The patrol and directed flight share this rig. Use its last
			# rendered pose, including the fraction after the fixed tick.
			basket(mark,g.climate.balloon,g.climate.scout_mask,near,.836)
		else:
			var ship=g.fleet.get_craft(mark.key) if g.fleet else null
			var art=g.fleet.art.frames.get(mark.key) if ship else null
			if !art or !ship.air or ship.team!=g.me or ship.hp<=.0:
				clear_air(mark)
				continue
			basket(mark,art.node,art.lens,near,1.13)

func basket(mark,rig,lens,near,radius):
	var mesh=mark.node
	# Don't register the effect as another mesh in the lens, or the
	# cutaway would apply twice and the ring would survive a wreck.
	var visible_part=1.-clampf(lens.shown,.0,1.)
	if !is_instance_valid(rig) or !rig.is_visible_in_tree() or visible_part<=.001:
		mesh.visible=false
		return
	var base=rig.global_position
	if g.cam.is_position_behind(base):
		mesh.visible=false
		return
	var eye=g.cam.global_position-base
	var range2=eye.length_squared()
	if range2<.16:
		mesh.visible=false
		return
	# Reject a whole globe between the eye and the basket, never just
	# the ground below it. The scene depth buffer clips the actual rim.
	var closest=base+eye*clampf(-base.dot(eye)/range2,.0,1.)
	if closest.length()<w.R-radius-.18:
		mesh.visible=false
		return
	var radial=base.normalized()
	var lifted=1.
	if mark.key>0:
		var clearance=base.length()-w.R-maxf(.0,w.altitude(w.coords(base)))
		lifted=smoothstep(.10,.59,clearance)
	# A level plane steadies the basket's small pendulum swings. Keep
	# a readable ellipse where the eye is level with the pilot.
	var up=radial.lerp(rig.global_basis.y.normalized(),.43*lifted).normalized()
	var view=eye.normalized()
	var tilt=up.dot(view)
	var axis=rig.global_basis.x.slide(up).normalized()
	var frame=Basis(axis,up,axis.cross(up))
	if absf(tilt)<.18:
		# Flatten the depth through zero, leaving a continuous outline on
		# both sides of the horizon. Never flip a tilted disk in one frame.
		var across=up.cross(view).normalized()
		var depth=(2.*smoothstep(-.18,.18,tilt)-1.)*sqrt(1.-tilt*tilt)
		var along=view*depth-view.cross(across)*.18
		frame=Basis(across,along.cross(across).normalized(),along)
	mesh.global_transform=Transform3D(frame,base-radial*(.092*lifted))
	var fade=smoothstep(.0,1.,mark.phase)
	var pulse=1.+.013*sin(age*2.67)
	var power=.66*fade*visible_part*near*(1.-.18*g.climate.state.x)
	display(mesh,radius*pulse*(.941+.059*fade),.018,lifted,FRIEND,power)

func trace_stop(p:Vector2):
	# A stroke curls in to 78% of its outer radius. Leave a small
	# margin at the nearest exposed edge without moving the aim.
	var stop=.31
	for plot in w.occupied:
		var r:float=plot[1]
		var d2=p.distance_squared_to(plot[0])
		if d2<r*r:stop=maxf(stop,(r-sqrt(d2)+.13)/.78)
	return minf(stop,2.1)
func chant_trace(d,near):
	if !g.visible_at(d.p):return
	var mark=zones.chant
	if mark.get("began",-1)!=d.start:
		mark.alpha=.0
		mark.began=d.start
		mark.p=d.p
		mark.color=Color(g.fx.casting.STYLE.get(d.id,"83cbff"))
		# This is a point of aim, never a substitute for the actual
		# blast radius or the directed breaker warning.
		mark.inner=trace_stop(d.p)
		mark.size0=maxf(mark.inner+.40,clampf(g.A.ACTIONS[d.id].radius*.31,.81,1.29))
	var ticks=g.tick_count-d.start+clampf(g.step_bank*40.,.0,.999)
	var phase=clampf(ticks/maxf(1.,d.impact-d.start),.0,1.)
	var close=smoothstep(.0,1.,phase)
	var distant=smoothstep(14.,42.,g.distance)
	mark.r=lerpf(mark.size0,mark.inner,close)+.19*distant
	mark.width=.019+.006*close+.005*distant
	mark.level=(.56+.067*sin(PI*phase))*near*(.42 if g.armed!="" else 1.)
	mark.level*=1.-.49*smoothstep(.87,.99,phase)
	mark.node.set_instance_shader_parameter("charge_progress",1.+phase)
# The edge of the closest place this power has to leave alone, once the
# pointer comes near it. Only one ring, never a map of circles.
const SOFT=4.2
func keep_clear():
	# What the story asks for gets no ring: it would warn of the very target.
	if g.keepout.wants(g.armed,g.pointed,g.me)==g.keepout.ALL:return
	var place=g.keepout.fence(g.armed,g.pointed,g.me)
	if place.is_empty() or place.gap>SOFT or (place.gap>=.0 and !g.visible_at(place.p)):return
	var ring=zones.keep
	if ring.p!=place.p:ring.alpha=.0
	ring.p=place.p
	ring.r=place.r
	ring.count=clampf(roundf(place.r*16.1),21.,120.)
	ring.color=FOE if place.gap<.0 else LEADER
	ring.width=.034 if place.gap>=.0 else .075
	ring.level=.36*(1.-smoothstep(.0,SOFT,place.gap)) if place.gap>=.0 else .95

# Expand in the hand: every lodge that can still grow has a bright ring.
func lodges(near):
	var k=0
	for s in g.village.growing():
		if s.team!=g.me or !g.visible_at(s.p):continue
		var name0="grow%d"%k
		k+=1
		if !zones.has(name0):zones[name0]=zone(create(self,2.9,1),s.p,1.,.05,OK,1)
		var a=zones[name0]
		if a.p!=s.p:a.alpha=.0
		a.p=s.p
		a.r=g.A.ACTIONS.lodge.radius+.45
		a.count=48.
		a.level=near*(.78+.12*sin(age*3.4))

func tick(dt):
	dt=minf(dt,.075)
	age+=dt
	var shown=g.state=="play" and !g.photo
	var near=1.-smoothstep(43.,62.,g.distance)
	var picked=g.fleet.picked() if g.fleet else []
	air_selection(dt,shown,near,picked)
	for kind in mats:
		if kind==3 and !air_marks.any(func(mark):return mark.node.visible):continue
		var material=mats[kind]
		g.water.upload(material,g.elapsed)
		material.set_shader_parameter("clock",age)
		material.set_shader_parameter("snow",g.climate.state.z)
		material.set_shader_parameter("far_k",clampf((g.distance-9.)/28.,.0,1.))
	animate_units(dt)
	for a in zones.values():a.level=.0
	if shown:
		if g.incantation and g.incantation.active():chant_trace(g.incantation.pending,near)
		for j in g.gates.size():
			var gate=g.gates[j]
			var a=zones[NAMES[j]]
			var ring=FRIEND if gate.own>0 else (FOE if gate.own<0 else NEUTRAL)
			if g.shared and gate.row>=0:ring=g.tribes.color(gate.row)
			a.color=a.color.lerp(ring,1.-exp(-dt*5.2))
			var hover=g.pointed!=null and gate.p.distance_squared_to(g.pointed)<20.
			if g.visible_at(gate.p):
				var emphasis=gate.fight or hover or (abs(gate.v)>.01 and abs(gate.v)<.99)
				a.level=near*(.355 if emphasis else .218)*(.3 if g.armed!="" else 1.)
				a.count=60.
		if g.ranked<1 and g.elapsed<115.:
			for i in g.active_crossings.size():
				var p=g.active_crossings[i]
				if w.altitude(p)>=.0 or !g.visible_at(p):continue
				var a=zones["ford"+str(i)]
				a.r=.61+sin(age*3.)*.076
				a.level=.87*near
		if g.marking>.0:
			var a=zones.move
			if g.marking>last_order+.04:a.alpha=.0
			a.p=g.clickmark
			a.r=.36+.82*(1.-pow(clampf(g.marking/1.25,0.,1.),3.))
			a.level=1.-smoothstep(.15,.98,1.-g.marking/1.25)
		last_order=g.marking
		if g.casting and g.casting.id!="" and g.visible_at(g.casting.target):
			var queued=zones.pending
			queued.p=g.casting.target
			queued.r=g.A.ACTIONS[g.casting.id].radius
			queued.level=(.52+.13*sin(age*4.))*(.2 if g.armed!="" else 1.)
			queued.count=clampf(queued.r*13.,18.,83.)
		if g.armed=="upgrade" and g.village:lodges(near)
		if g.armed!="" and g.pointed!=null and g.cursor.x>g.hud.RAIL_WIDTH:
			var aim=zones.aim
			var why0=g.reason(g.pointed,g.armed)
			var valid=why0=="" or g.later.soon(g.armed,why0)
			if last_spell!=g.armed:
				aim.alpha=.0
				range_age=.0
			aim.p=g.pointed
			if valid and g.fleet and g.A.ACTIONS[g.armed].kind=="boat" and g.fleet.preview:aim.p=g.fleet.preview.sea
			aim.size0=g.A.ACTIONS[g.armed].radius
			if g.armed=="lookout" and g.village and g.village.outpost_gate(g.pointed)>=0:
				aim.size0=preload("res://village.gd").OUTPOST_RADIUS
			aim.r=aim.size0
			var walks=valid and g.casting.distant(g.armed,g.pointed)
			aim.color=(LEADER if walks else OK) if valid else FOE
			aim.count=clampf(roundf(aim.r*16.1),21.,105.)
			if g.keepout.shapes(g.armed):keep_clear()
			aim.level=.645 if valid else .71
			if valid and g.armed=="tsunami":aim.level=.0
			# A building has its ring from the same pen as the ground it may stand on.
			if glow.holo and glow.fits(g.armed):
				aim.level=.0
				glow.ring=[aim.p,aim.r,valid]
			range_age+=dt
			if g.A.ACTIONS[g.armed].kind=="spell" and g.respawn<=0 and !g.testing and !g.basin.active_view():
				var reach=zones.range
				reach.p=g.leader.p
				reach.count=160.
				reach.r=g.casting.reach(g.leader.p,g.armed)
				# It stays bright while the pointer is outside it.
				reach.level=.61*(1. if walks else 1.-.52*smoothstep(1.71,2.24,range_age))
		var boats=picked.filter(func(c):return !c.air and g.visible_at(c.p)).slice(0,MANY)
		for c in boats:
			var ring=null
			for row in hulls:if row[1]==c.id:ring=row
			for row in hulls:
				if ring==null and !boats.any(func(o):return o.id==row[1]):ring=row
			if ring==null:
				ring=["ship"+str(hulls.size()),0]
				zones[ring[0]]=zone(create(self,2.4,2),c.p,1.86,.031,FRIEND,2)
				hulls.append(ring)
			if ring[1]!=c.id:
				zones[ring[0]].alpha=.0
				ring[1]=c.id
			zones[ring[0]].p=c.p
			zones[ring[0]].level=near*.53
	last_spell=g.armed
	glow.tick(dt,shown)
	for key in zones:
		var z=zones[key]
		if z.level==0. and z.alpha==0.:continue
		z.alpha=move_toward(z.alpha,z.level,dt*(7.4 if z.level>z.alpha else 3.91))
		var out=smoothstep(0.,1.,z.alpha) if z.kind!=1 else z.alpha
		z.node.position=w.spot(z.p)
		var r=z.r
		if key=="aim" and range_age<.19:r*=1.-.16*pow(1.-range_age/.19,3.)
		display(z.node,r,z.width,z.count,z.color,out*(1.-g.climate.state.x*.18))
