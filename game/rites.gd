extends Node3D
# Temporary fields survive a save by value. Geometry is reconstructed from
# that data and may be off screen. Damage, travel and expiry are fixed-step.
const ART=preload("res://storm_art.gd")
const HAZE=preload("res://spell_haze.gdshader")
const STORM=preload("res://storm.gdshader")
const FRONTS=preload("res://spell_fronts.gd")
const STAGE_B=preload("res://spells/b_stage.gd")
const CLOUDS={"miasma":8,"veil":10,"caldera":11,"tempest":12}
const RIBBON=preload("res://vow.gdshader")
const Shore=preload("res://far_shore.gd")
const DURATIONS={"tsunami":7.,"gale":4.4,"ward":12.,"veil":11.,"terrace":1.85,"purify":8.,"caldera":6.2,"echo":14.,"tempest":6.6,"rally":2.7,"miasma":8.}
const TINT={"tsunami":"39d6cd","gale":"b4eff2","ward":"68bcff","veil":"aac5d5","terrace":"f2ca6f","purify":"a2ffbb","caldera":"ff651f","echo":"f7dc9e","tempest":"a9b5ff","rally":"ffd058","miasma":"a0be4e"}
var g
var w
var zones=[]
var visuals={}
static var shape
static var cloud_mesh
static var clouds={}
var ribbon=ShaderMaterial.new()
var sample_in=0.
var serial=1
var toxic=[]
var fires
var breaker
var weather
var contacts
const KIT=preload("res://spells/spell_kit.gd")
const TWISTER=preload("res://twister.gd")
var stage_b
func _init(game):
	g=game
	w=g.world
	fires=preload("res://fires.gd").new(game)
	breaker=preload("res://breaker.gd").new(game)
func _ready():
	prepare_visuals(g.fx.bead)
	stage_b=STAGE_B.new(g,self)
	weather=ART.new(self,g)
	contacts=preload("res://contacts.gd").new(self,g)
	g.fx.kit=KIT.new(g)
	g.fx.add_child(g.fx.kit)
	g.fx.fronts=FRONTS.new(self,g,ART.noise_map)
	ribbon.shader=RIBBON
	ribbon.set_shader_parameter("field",w.tex)

# Main-thread loading only. Shared meshes contain no world positions,
# energy or game time. New fields duplicate just their own uniforms.
static func prepare_visuals(_bead):
	if shape!=null:return
	ART.prepare_templates()
	FRONTS.prepare()
	cloud_mesh=MultiMesh.new()
	cloud_mesh.transform_format=MultiMesh.TRANSFORM_3D
	var sheet=QuadMesh.new()
	sheet.size=Vector2.ONE
	cloud_mesh.mesh=sheet
	cloud_mesh.instance_count=136
	for i in cloud_mesh.instance_count:
		cloud_mesh.set_instance_transform(i,Transform3D.IDENTITY)
	for id in CLOUDS:
		var material=ShaderMaterial.new()
		material.shader=STORM if id=="tempest" else HAZE
		material.set_shader_parameter("grain",ART.noise_map)
		if id!="tempest":material.set_shader_parameter("kind",CLOUDS[id])
		material.set_shader_parameter("power",.0)
		clouds[id]=material
	var v=PackedVector3Array()
	var idx=PackedInt32Array()
	for band in 9:
		for i in 97:
			var start=v.size()
			for side in [-1,0,1]:
				v.append(Vector3(TAU*i/96.,side,band))
			if i==96:continue
			for j in 2:
				var a=start+j
				idx.append_array(PackedInt32Array([a,a+1,a+3,a+3,a+1,a+4]))
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v
	arr[Mesh.ARRAY_INDEX]=idx
	shape=ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
func breaker_path(p):
	return breaker.path(p)
func valid(id,p,side=0):
	if id=="tsunami" and breaker_path(p).is_empty():
		return "Aim near an open shore, below the ridge."
	if g.keepout.shapes(id):return g.keepout.why(id,p,side)
	if id=="echo":
		if !w.passable(p) or w.altitude(p)<.2:return "Put the decoy on open ground."
		for u in g.units:
			if u.ship:continue
			# Keep both the occupied plank and the reserved berth clear.
			if u.p.distance_squared_to(p)<.34 or (u.get("debark",.0)>.0 and g.bodies.target_point(u).distance_squared_to(p)<.34):return "Somebody stands there. Put the decoy next to them."
	if id=="gale" and w.altitude(p)<-.22 and !Shore.prey(g,p):
		var bank=false
		for i in 12:
			if w.altitude(p+Vector2.from_angle(i*TAU/12.)*3.65)>.1:
				bank=true
				break
		if !bank:return "Aim the wind at people or at the shore."
	return ""
func _spawn_view(z):
	_old_view(z)
	# Build 45: the new look owns the picture. The fields of build 44 stay
	# allocated but hidden, so saves, settling and clean-up keep one path.
	if !KIT.takes(z.id) or !visuals.has(z.token):return
	g.fx.kit.cast(z.id,z.p,z.dir,z.side,z)
	var v=visuals[z.token]
	v.look=true
	v.obj.visible=false
	if v.has("lamp"):v.lamp.visible=false
	if v.has("cloud"):v.cloud.visible=false
	if v.has("wind"):
		# The funnel is thicker and full of soil, without light hoops.
		# The marched funnel (look_tornado) needs none of it.
		if z.id=="gale" and !KIT.Looks.on("look_tornado"):v.wind.mat.set_shader_parameter("soil",KIT.knob("soil",1.))
		else:
			v.wind.obj.visible=false
			v.calm=true
func _old_view(z):
	if STAGE_B.handles(z.id):
		visuals[z.token]={"look_b":stage_b.begin(z.id,z,z.age)}
		return
	if z.id=="tsunami":
		visuals[z.token]=weather.create(z)
		return
	var node=MeshInstance3D.new()
	node.mesh=shape
	node.custom_aabb=AABB(Vector3(-54,-54,-54),Vector3.ONE*108)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m=ribbon.duplicate()
	m.set_shader_parameter("anchor",z.p)
	m.set_shader_parameter("effect",g.A.RITES.find(z.id))
	m.set_shader_parameter("span",z.r)
	m.set_shader_parameter("tint",Color(TINT[z.id]))
	m.set_shader_parameter("red",z.side==1)
	m.set_shader_parameter("age",z.age)
	m.set_shader_parameter("remaining",z.life-z.age)
	node.material_override=m
	add_child(node)
	var v={"obj":node,"mat":m}
	if z.id=="gale":
		v.wind=weather.create(z)
		v.lamp=v.wind.lamp
	if CLOUDS.has(z.id):
		var o=Node3D.new()
		o.transform=Transform3D(w.frame(z.p),w.spot(z.p,.08))
		add_child(o)
		var cloud=MultiMeshInstance3D.new()
		cloud.multimesh=cloud_mesh
		cloud.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cloud.custom_aabb=AABB(Vector3(-6.,-5.,-6.),Vector3(12.,17.,12.))
		cloud.material_override=clouds[z.id].duplicate()
		o.add_child(cloud)
		v.cloud=o
		v.gas=cloud.material_override
		v.gas.set_shader_parameter("field",w.tex)
		v.gas.set_shader_parameter("anchor",z.p)
		if z.id in ["caldera","tempest"]:v.crown=g.fx.fronts.make_crown(o,z.id=="caldera")
		if z.id=="caldera":
			var light=OmniLight3D.new()
			o.add_child(light)
			light.light_color=Color("ff7429")
			light.light_energy=0.
			light.omni_range=6.7
			light.position.y=2.3
			v.lamp=light
	if !v.has("lamp"):
		var col=Color(TINT[z.id]) if !z.side else Color(TINT[z.id]).lerp(Color("ff5f31"),.56)
		v.lamp=g.fx.radiance(self,col,z.r*1.14+1.79,0.,0.,1.43)
		v.lamp.position=w.spot(z.p,1.68)
	visuals[z.token]=v
func cast(id,p,origin,side=0):
	var r=g.A.ACTIONS[id].radius
	var direction=(p-origin).normalized()
	if direction.length_squared()<.3:direction=Vector2.RIGHT
	var z={"id":id,"p":p,"start":p,"dir":direction,"side":side,"age":0.,"life":DURATIONS[id],"r":r,"next":0.,"pulse":0,"token":serial,"unit":0}
	serial+=1
	if id=="tsunami" and !breaker.begin(z):return
	if id=="echo":
		var u=g.spawn(p,side,false,"echo")
		if u==null:return
		z.unit=u.id
		g.fx.burst(p,Color(TINT[id]),.85,9)
	if id=="purify":
		for gas in zones:
			if gas.id=="miasma" and gas.p.distance_to(p)<r+gas.r:
				gas.life=minf(gas.life,gas.age+.55)
				gas.next=gas.life+1.
		for u in g.units:
			if !u.ship and g.tribes.is_ally(u.team,side) and g.bodies.target_point(u).distance_to(p)<r:
				u.stun=0.
				u.clean=8.
	if id=="rally":
		for u in g.units:
			if u.ship or !g.tribes.is_ally(u.team,side):continue
			var point:Vector2=g.bodies.target_point(u)
			if point.distance_to(p)<r:
				u.rally=13.
				g.fx.burst(point,Color(TINT[id]),.33,3,.28+g.bodies.target_height(u,point))
	if id=="terrace":
		g.bodies.clear_ring(p,r,side)
		w.sculpt(p,false)
	if id=="caldera":z.next=1.65
	if id=="gale":
		z.next=.89
		z.hits={}
	if id=="tempest":z.next=.83
	if id in ["gale","tempest","caldera"] and side==0 and !g.shared:
		# Telegraph before impact. Computer defenders near the rim can escape.
		for u in g.units:
			if u.team!=1 or u.ship or u.stun>0. or u.ward:continue
			var point:Vector2=g.bodies.target_point(u)
			var d=point.distance_to(p)
			if d<r and d>r-1.6:
				var escape=p+(point-p).normalized()*(r+.72)
				if w.passable(escape):g.order(u,escape,true)
	zones.append(z)
	_spawn_view(z)
	sample_in=0.
	if id=="miasma":
		w.sea_mat.set_shader_parameter("marsh",p)
		toxic.append(z)
	var cue="mist" if id=="miasma" else id
	if id=="tsunami":
		if side==g.me:g.mixbus.hero("tsunami",z.start,.61,.2)
		else:
			g.mixbus.spot("tsunami",z.start,.61,.2,z.token)
			g.mixbus.s45.release(g.mixbus,"tsunami",z.start,.8)
	elif side==g.me:g.mixbus.hero(cue,p,.57,.19)
	else:
		g.mixbus.spot(cue,p,.51,.19)
		g.mixbus.s45.release(g.mixbus,cue,p,.8)
	if side==g.me:g.tribes.tell(side,g.A.ACTIONS[id].title+"   /   "+short_effect(id),2.3)
	# The mountain of a mission erupts by itself: nobody cast that.
	elif g.distance_gain(p)>.35 and (g.shared or origin!=g.world.VENT):g.tribes.tell(g.me,"%s cast   /   "%(g.tribes.NAMES[side] if g.shared else "Enemies")+g.A.ACTIONS[id].title,1.5)
func short_effect(id):
	return {"tsunami":"Big wave! Get away from the shore","gale":"Throws enemies up in one second","ward":"Half damage for 12 s","veil":"Enemies cannot see you for 11 s","terrace":"Flat ground, no trees, room to build","purify":"Poison and stun are gone","caldera":"Get away! It erupts soon","echo":"Enemies shoot at it, not at you","tempest":"6 lightning strikes","rally":"Faster for 13 s","miasma":"Hurts and slows enemies for 8 s"}[id]
func remove_zone(z):
	if z.id=="gale":TWISTER.finish(g,z)
	var v=visuals[z.token]
	if v.has("look"):g.fx.kit.release(z.token)
	if v.has("look_b"):v.look_b.finish()
	else:
		v.obj.queue_free()
		if z.id not in ["caldera","gale","tsunami"]:v.lamp.queue_free()
	if v.has("wind"):v.wind.obj.queue_free()
	if v.has("mark"):v.mark.queue_free()
	if v.has("cloud"):v.cloud.queue_free()
	visuals.erase(z.token)
	if z.id=="caldera":w.sea_mat.set_shader_parameter("magma",Vector4.ZERO)
	zones.erase(z)
	if z.id=="miasma":
		toxic.erase(z)
		if toxic.is_empty():w.sea_mat.set_shader_parameter("vapour",.0)
		else:w.sea_mat.set_shader_parameter("marsh",toxic.back().p)
	if z.id=="echo":
		var u=g.by_id(z.unit)
		if u!=null:g.fade_echo(u)
	sample_in=0.
func restore_fields():
	toxic=[]
	for z in zones:
		_spawn_view(z)
		if z.id=="miasma":
			toxic.append(z)
			w.sea_mat.set_shader_parameter("marsh",z.p)
		serial=maxi(serial,z.token+1)
	sample_in=0.
func _sample():
	for u in g.units:
		u.ward=false
		u.veil=false
	for z in zones:
		if z.id not in ["veil","ward","purify"]:continue
		for u in g.units:
			if !g.tribes.is_ally(u.team,z.side) or u.ship or g.bodies.target_point(u).distance_squared_to(z.p)>z.r*z.r:continue
			if z.id=="ward":u.ward=true
			elif z.id=="veil" and u.reveal<=0.:u.veil=true
			elif z.id=="purify":u.clean=maxf(u.clean,.24)
func _gust(z):
	if z.pulse==0:
		if g.get("aftermath"):g.aftermath.mark(z.p,"gale",z.r*.86,z.dir)
		g.shake.hit("gust",z.p)
		g.mixbus.spot("gust",z.p,.59,.18,z.token)
		g.bodies.blast(z.p,z.r*.79,59.,z.dir*3.69,z.side,false,true,z.hits,"gale")
	var reach=z.r if z.pulse==0 else z.r*maxf(.22,.58-z.pulse*.053)
	if g.wildlife:g.wildlife.blast(z.p,reach,13.,z.dir*4.6,"gale",1.1,z.hits)
	for u in g.units.duplicate():
		if g.tribes.is_ally(u.team,z.side) or u.ship or u.ward or z.hits.has(u.id):continue
		var offset:Vector2=g.bodies.target_point(u)-z.p
		var d=offset.length()
		if d>reach:continue
		z.hits[u.id]=true
		TWISTER.catch_one(g,z,u)
func _resolve(z):
	var id=z.id
	if id=="gale":
		_gust(z)
		if z.side==g.me and z.pulse==0:g.tribes.tell(g.me,"Gale   /   Enemies fly up",1.24)
		z.next=z.next+.2 if z.pulse<6 else 99.
	elif id=="miasma":
		z.next+=.5
		if !g.shared and z.side==0 and g.basin.close(z.p):g.basin.strike(z.p,z.r,4.,"miasma")
		if g.wildlife:g.wildlife.blast(z.p,z.r,4.,.0,"miasma")
		for u in g.units.duplicate():
			if u.ship or g.tribes.is_ally(u.team,z.side) or u.clean>0.:continue
			var offset:Vector2=g.bodies.target_point(u)-z.p
			if offset.length()<z.r:
				u.stun=maxf(.16,u.stun)
				g.hurt(u,4.,false,offset,"miasma")
	elif id=="caldera" and z.pulse<3:
		if z.pulse==0 and !w.edits.is_empty():
			z.next+=.12
			z.life+=.12
			return
		if z.pulse==0:
			w.sculpt(z.p,true)
			fires.lava(z.p,z.side)
			if z.side==g.me:g.tribes.tell(g.me,"Volcano   /   It erupts!",2.)
		var radius=z.r*(.64+.18*z.pulse)
		if visuals[z.token].has("look_b"):visuals[z.token].look_b.pulse(z.pulse,z.p,.0)
		else:g.fx.fronts.hit(z.p,g.fx.fronts.VENT,radius,z.dir.angle())
		if g.get("aftermath"):g.aftermath.mark(z.p,"caldera",radius*.78,z.dir)
		g.fx.burst(z.p,Color(1.72,.45,.05),1.85,19,1.1)
		g.shake.hit("caldera",z.p,1.3 if z.pulse==0 else 1.)
		g.mixbus.spot("impact",z.p,.54,.38,z.token)
		for j in 6:
			var q=z.p+Vector2.from_angle(j*TAU/6.+.48*z.pulse)*radius*.69
			if w.altitude(q)>.12:g.climate.blaze(q,.04,.62,1.9)
		fires.trees.ignite(z.p,radius*1.45,10)
		if g.wildlife:g.wildlife.blast(z.p,radius,31.,4.4,"caldera",1.)
		for u in g.units.duplicate():
			if u.ship or g.tribes.is_ally(u.team,z.side):continue
			var offset:Vector2=g.bodies.target_point(u)-z.p
			if offset.length()<radius:
				g.bodies.launch(u,offset.normalized()*3.84,1.34,.69,"caldera")
				g.hurt(u,31.,false,offset,"caldera")
				u.stun=maxf(.37,u.stun)
		z.next+=1.34
	elif id=="tempest" and z.pulse<6:
		z.next+=.96
		var best=null
		var q:Vector2=z.p
		var d=z.r
		for u in g.units:
			if u.ship or g.tribes.is_ally(u.team,z.side):continue
			var point:Vector2=g.bodies.target_point(u)
			var distance=point.distance_to(z.p)
			if distance<d or (distance==d and best!=null and u.id<best.id):
				best=u
				q=point
				d=distance
		var wolf=g.wildlife.closest(z.p,d) if g.wildlife else null
		if wolf:
			best=null
			q=wolf.p
		if g.get("aftermath"):g.aftermath.mark(q,"tempest",1.24,z.dir)
		var height=.14 if best==null else .14+g.bodies.target_height(best,q)
		g.fx.thunder(q,height,false,z.p)
		if visuals[z.token].has("look_b"):
			visuals[z.token].look_b.pulse(z.pulse,q,height)
			g.fx.bolts.live.back().obj.hide()
		g.shake.hit("tempest",q)
		g.climate.flash=.26
		g.climate.thunderlight(q,.55)
		g.mixbus.spot("zap",q,.34,.55,z.token)
		if best!=null:
			best.stun=maxf(best.stun,.48)
			g.bodies.launch(best,z.dir*1.94,.39,.33,"tempest")
			g.hurt(best,23.,false,z.dir,"tempest")
		elif wolf:
			g.wildlife.toss(wolf,z.dir*2.2,.35)
			g.wildlife.damage(wolf,23.,z.dir,"tempest")
	else:z.next=99.
	z.pulse+=1
func step(dt):
	fires.step(dt)
	if zones.is_empty() and sample_in<0:return
	sample_in-=dt
	if sample_in<=0:
		_sample()
		sample_in=.10 if !zones.is_empty() else -1.
	for z in zones.duplicate():
		z.age+=dt
		if z.id=="tempest":z.p=z.start+z.dir*(z.age*1.58)
		if z.id=="echo" and g.by_id(z.unit)==null:z.life=minf(z.life,z.age+.26)
		if z.age>=z.life:
			remove_zone(z)
			continue
		if z.id=="tsunami":breaker.process(z,fires)
		if z.id=="gale" and g.mixbus.has_method("follow"):
			g.mixbus.follow("twister",z.p,smoothstep(.04,.77,z.age)*smoothstep(.0,.97,z.life-z.age),z.token)
		if z.id=="gale":TWISTER.step(g,z)
		if z.age>=z.next:
			g.fx.hushed=KIT.takes(z.id)
			_resolve(z)
			g.fx.hushed=false
func render():
	g.fx.kit.render()
	contacts.render()
	g.fx.fronts.render()
	fires.render()
	weather.preview()
	stage_b.render()
	for z in zones:
		var v=visuals[z.token]
		if v.has("look_b"):continue
		if z.id=="tsunami":
			weather.update(z,v)
			continue
		if v.has("look"):
			if z.id=="gale" and !v.has("calm"):weather.update(z,v.wind)
			continue
		v.mat.set_shader_parameter("age",z.age)
		v.mat.set_shader_parameter("remaining",z.life-z.age)
		if z.id=="tempest":v.mat.set_shader_parameter("anchor",z.p)
		if z.id=="echo":
			var lure=g.by_id(z.unit)
			if lure:v.mat.set_shader_parameter("anchor",lure.p)
		if z.id=="gale":
			weather.update(z,v.wind)
			continue
		if z.id!="caldera":
			var power={"miasma":1.1,"ward":3.4,"veil":.95,"purify":2.4,"echo":1.3,"tempest":3.79,"gale":2.1,"rally":3.2,"terrace":2.24}
			v.lamp.position=w.spot(z.p,1.68+.17*cos(z.age*2.))
			var envelope=smoothstep(.0,.25,z.age)*smoothstep(.0,.83,z.life-z.age)
			envelope*=1.+.39*(1.-smoothstep(.28,1.18,z.age))
			v.lamp.light_energy=g.fx.test_gain*power.get(z.id,2.)*envelope*(.86+.14*cos(z.age*3.1))
		if v.has("gas"):
			var strength=smoothstep(0.,.67,z.age)*smoothstep(.0,1.12,z.life-z.age)
			v.gas.set_shader_parameter("power",strength)
			v.gas.set_shader_parameter("time",z.age)
			var glow=g.fx.fronts.charge(v.crown,z,strength) if v.has("crown") else .0
			if z.id=="miasma" and z==toxic.back():w.sea_mat.set_shader_parameter("vapour",strength)
			if z.id=="tempest":
				v.lamp.position=w.spot(z.p,2.14)
				v.lamp.light_energy*=.81+1.03*glow
				v.cloud.transform=Transform3D(w.frame(z.p),w.spot(z.p,.1))
				v.gas.set_shader_parameter("anchor",z.p)
			if z.id=="caldera":
				var delay=maxf(.0,z.life-DURATIONS.caldera)
				var age=maxf(.0,z.age-delay)
				v.mat.set_shader_parameter("age",age)
				v.gas.set_shader_parameter("delay",delay)
				v.gas.set_shader_parameter("strikes",float(z.pulse))
				var burn=strength*smoothstep(1.635,2.10,age) if z.pulse>0 else .0
				v.cloud.position=w.spot(z.p,.1)
				v.lamp.light_energy=g.fx.test_gain*(6.48+1.12*sin(z.age*6.9)+1.41*glow)*burn
				w.sea_mat.set_shader_parameter("magma",Vector4(z.p.x,z.p.y,burn,z.age))

# Victory and defeat leave a short moving scene behind the panel.
# Advance only material clocks and residual spray. No extra strike,
# ignition, wetness, cooldown or simulation tick can happen here.
func settle(final_t):
	g.fx.kit.render(maxf(.0,final_t))
	if !visible and !fires.afterglow:return
	var tail=maxf(.0,final_t)
	var fade=1.-smoothstep(.0,.86,tail)
	fires.settle(tail,fade)
	if !visible:return
	contacts.render(tail)
	g.fx.fronts.render(tail)
	get_meta("breaker_path").visible=false
	stage_b.render(tail)
	for z in zones:
		var v=visuals[z.token]
		if v.has("look_b"):continue
		if !v.has("last_light"):v.last_light=v.lamp.light_energy
		v.lamp.light_energy=v.last_light*fade
		var clock=z.age+tail
		if z.id!="tsunami":
			v.mat.set_shader_parameter("age",clock)
			v.mat.set_shader_parameter("remaining",minf(.86-tail,z.life-clock))
		if z.id=="tsunami" or z.id=="gale":
			var storm=v if z.id=="tsunami" else v.wind
			if storm.has("mark"):storm.mark.visible=false
			for mat in [storm.mat,storm.shade,storm.bits]:
				mat.set_shader_parameter("phase_time",clock)
				mat.set_shader_parameter("left",maxf(.0,z.life-clock))
				mat.set_shader_parameter("density",weather.density*fade*smoothstep(.0,.16,z.age))
		if v.has("gas"):
			if !v.has("last_cloud"):v.last_cloud=v.gas.get_shader_parameter("power")
			var strength=v.last_cloud*fade
			v.gas.set_shader_parameter("power",strength)
			v.gas.set_shader_parameter("time",clock)
			if v.has("crown"):g.fx.fronts.charge(v.crown,z,strength,tail)
			if z.id=="miasma" and z==toxic.back():w.sea_mat.set_shader_parameter("vapour",strength)
			if z.id=="caldera":
				var age=maxf(.0,z.age-maxf(.0,z.life-DURATIONS.caldera))
				v.mat.set_shader_parameter("age",age+tail)
				var burn=strength*smoothstep(1.635,2.10,age) if z.pulse>0 else .0
				w.sea_mat.set_shader_parameter("magma",Vector4(z.p.x,z.p.y,burn,clock) if burn>.0 else Vector4.ZERO)
	if fade<=.0:visible=false

func snapshot():
	return {"zones":zones.duplicate(true),"next":serial,"clock":sample_in,"fires":fires.snapshot()}

func restore(saved):
	visible=true
	stage_b.clear()
	for old in visuals.values():
		if old.has("look_b"):continue
		if is_instance_valid(old.obj):old.obj.queue_free()
		if old.has("wind"):old.wind.obj.queue_free()
		if old.has("mark"):old.mark.queue_free()
		if old.has("cloud") and is_instance_valid(old.cloud):old.cloud.queue_free()
		if old.has("lamp") and is_instance_valid(old.lamp) and old.lamp.get_parent()==self:old.lamp.queue_free()
	visuals.clear()
	contacts.clear()
	g.fx.kit.clear()
	g.fx.fronts.clear()
	g.fx.fronts.restore_bridge()
	g.fx.bolts.clear()
	zones=saved.get("zones",[]).duplicate(true)
	serial=saved.get("next",1)
	w.sea_mat.set_shader_parameter("vapour",.0)
	w.sea_mat.set_shader_parameter("magma",Vector4.ZERO)
	restore_fields()
	fires.restore(saved.get("fires",{}))
	# The archive restores buffs as they stood on this tick. Resampling
	# now would grant early protection to anyone entering a ward.
	sample_in=saved.get("clock",.0)
	render()
