extends Node3D
var g
var w
var rng=RandomNumberGenerator.new()
var lamps=[]
var boats=[]
var foam              # wakes and seams of these boats
var balloon
var scout_meshes=[]
var scout_mask
var scout_idle
var scout_span=1.
const Looks=preload("res://looks.gd")
const NearField=preload("res://near_field.gd")
var scout_fade=0.
var scout=Vector2.ZERO
var towers=[]
var materials={}
var flames=[]
var weather=[]
var fumes=[]
var anchor
var orange
var molten
var rain
var snow
var ash
var time=0.
var state=Vector4.ZERO
var strength=1.
var rim_gain=1.
var banks: FogVolume
var bank_shade: ShaderMaterial
var rim_hot=true
var rim_sent=Vector4(0.,0.,0.,-1.)
var haze=0.
var wisps
var storm=0.
var dusk=0.
var spring=0.
var erupt=0.
var override_weather=0
var label="Summer"
var phase=0.
var woods=[]
var bilge=preload("res://bilge.gd").new()
const ReefWeights=preload("res://reef_weights.gd")
const Sailcloth=preload("res://sailcloth.gd")
var reef_mesh:ArrayMesh
var embers_time=0.
const Air=preload("res://atmosphere.gd")
var grade=preload("res://grade.gd").new() if Looks.on("grade") else null
var shaped=Looks.on("light_shape")
var eclipsed=false
var kept_shadow=true
var swell=Looks.on("swell")
var misty=Looks.on("low_mist")
var rainy=Looks.on("wet_weather")
var outside=preload("res://orbit_side.gd").new(self) if Looks.on("night_side") else null
var soak=0.
var strike_light:DirectionalLight3D
var strike_age=9.
var strike_gain=0.
var plume_mesh:QuadMesh
var relic
var tower_tick=0.
var ground_rev=0
var flash=0.
var had_snow=false
var lay # ways, melted places and drifts on the ground
func _exit_tree():
	if lay:lay.finish()
var mode_names=["Automatic","Green season","Rain","Dry sunset","Moonlight","Winter","Snowfall","Eruption","Drought","Spring"]
var forced=[
	[0.,0.,0.,0.,0.,0.,0.],
	[0.,0.,0.,0.,0.,0.,.65],
	[.09,0.,0.,1.,0.,0.,.38],
	[.03,.96,0.,0.,1.,0.,0.],
	[1.,0.,0.,0.,0.,0.,0.],
	[0.,0.,1.,0.,0.,0.,0.],
	[.18,0.,1.,1.,0.,0.,0.],
	[.13,.53,0.,0.,.75,1.,0.],
	[0.,1.,0.,0.,0.,0.,0.],
	[0.,0.,0.,0.,.19,0.,1.]]
func _init(game):
	g=game
	w=g.world
	rng.seed=5156
	foam=preload("res://boat_wake.gd").new(g)
func draw_asset(kind,p,scale0,angle=0.,red=false,sink=.09,wide=1.):
	var o=g.asset(kind)
	add_child(o)
	# red: true and false, or the row of a tribe.
	var side=int(red)
	red=side==1
	# "air2" is the ash of cloud().
	var key=kind+(str(red) if side<2 else "_%d"%side)
	var m=o.get_child(0)
	if !materials.has(key):
		var mat=ShaderMaterial.new()
		mat.shader=load("res://canvas.gdshader") if kind=="skiff" else load("res://landscape.gdshader")
		mat.set_shader_parameter("map",m.get_active_material(0).albedo_texture)
		mat.set_shader_parameter("detail",{"longhouse":1,"sanctum":2,"beacon":0,"lantern":3,"oak":4,"air":5}.get(kind,0))
		mat.set_shader_parameter("leaf",kind=="oak")
		if kind=="skiff":mat.set_shader_parameter("alive",Looks.on("cloth_life"))
		mat.set_shader_parameter("lived",kind=="longhouse" and Looks.on("lived_in"))
		mat.set_shader_parameter("hull",red)
		mat.set_shader_parameter("red",red)
		if side>1:mat.set_shader_parameter("banner",g.tribes.BANNER[side])
		materials[key]=mat
	if kind=="oak" and Looks.on("groves"):
		if !materials.has("leafy"):materials.leafy=w.Groves.paint(0,w.Groves.OAK,m.get_active_material(0).albedo_texture)
		m.mesh=w.Groves.OAK
		m.material_override=materials.leafy
		if !w.match_map.is_empty():
			materials.leafy.set_shader_parameter("turning",w.match_map.country.get("turning",.0))
			if w.match_map.country.get("trees","")=="fir":
				if !materials.has("fir"):materials.fir=w.Groves.paint(1,w.Groves.FIR)
				m.mesh=w.Groves.FIR
				m.material_override=materials.fir
	else:m.material_override=materials[key]
	if kind=="skiff":
		if !reef_mesh:
			reef_mesh=ReefWeights.build(m.mesh)
			if Looks.on("furled_sails"):
				var cloth=Sailcloth.weave(reef_mesh)
				if cloth!=reef_mesh:
					reef_mesh=cloth
					reef_mesh.set_meta("furls",true)
		m.mesh=reef_mesh
		bilge.install(m)
	m.position.y=-m.get_aabb().position.y-sink
	if kind=="skiff":m.transform*=preload("res://boatyard.gd").TURNED
	var b=w.frame(p).rotated(w.up(p),angle).scaled_local(Vector3(wide,1.,1.))
	o.transform=Transform3D(b.scaled(Vector3.ONE*scale0),w.spot(p))
	if kind=="longhouse" and wide==1.:preload("res://interiors.gd").furnish(g,o,"hall")
	if kind in ["stockade","oak"]:woods.append({"p":p,"node":o,"kind":kind,"scale":scale0,"angle":angle})
	return o
var tongue_mesh:QuadMesh
var homes
var yard_air
var pennons
var clash
var settling=false
func cloud(kind,num,parent,scale0=1.):
	var o=MultiMeshInstance3D.new()
	parent.add_child(o)
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	if kind==4:
		if !plume_mesh:
			plume_mesh=QuadMesh.new()
			plume_mesh.subdivide_depth=17
		mm.mesh=plume_mesh
		num=3
	elif kind==3:
		if !tongue_mesh:
			tongue_mesh=QuadMesh.new()
			tongue_mesh.subdivide_depth=7
		mm.mesh=tongue_mesh
		num=5
		# A flame draws after its own smoke and that of the fire next to it.
		# Not a render priority: that would put smoke behind far trees too.
		o.sorting_offset=2.
	else:mm.mesh=g.fx.bead
	mm.instance_count=num
	for j in num:mm.set_instance_transform(j,Transform3D.IDENTITY)
	o.multimesh=mm
	o.scale=Vector3.ONE*scale0
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.custom_aabb=AABB(Vector3(-25,-15,-25),Vector3(50,40,50)) if kind<=2 else AABB(Vector3(-1.,-.1,-1.),Vector3(3.,4.,3.))
	if kind==4:o.custom_aabb=AABB(Vector3(-1.5,-.05,-1.5),Vector3(3.6,3.8,3.))
	if kind in [6,7,8,10,11,12,13]:o.custom_aabb=AABB(Vector3(-6.,-1.,-6.),Vector3(12.,10.,12.))
	if !weather.has(kind):
		var m=ShaderMaterial.new()
		if kind==4:
			m.shader=preload("res://smoke_column.gdshader") if Looks.on("living_fire") else preload("res://plume.gdshader")
			m.set_shader_parameter("currents",Air.currents)
		elif kind==3:
			m.shader=preload("res://flame_tongue.gdshader")
			m.set_shader_parameter("currents",Air.currents)
			preload("res://lens.gd").stamp(m,"a>.3")
		else:
			m.shader=preload("res://shader_variant.gd").pick("res://embers.gdshader",["FINE_RAIN"] if kind==0 and rainy else [])
			m.set_shader_parameter("kind",kind)
		weather.append(kind)
		materials["air"+str(kind)]=m
	o.material_override=materials["air"+str(kind)]
	return o
const CALM=.40
func lamp(p,height,s=1.,burn=true):
	var a=Node3D.new()
	add_child(a)
	a.transform=Transform3D(w.frame(p),w.spot(p,height))
	if burn:
		var pit=g.asset("stones")
		a.add_child(pit)
		pit.scale=Vector3.ONE*.245
		pit.position.y=-.018
	var l=OmniLight3D.new()
	a.add_child(l)
	l.light_color=Color("#ff9a43")
	l.omni_range=4.49*s
	l.omni_attenuation=1.37
	l.light_specular=.29
	l.light_volumetric_fog_energy=.31
	l.position.y=.69
	l.light_energy=.45
	# The flame has its own body now. The halo only softens the air around it.
	var glint=g.fx.flame(a,Color("ff7b32"),1.7*s,1.83*s,.19 if Looks.on("living_fire") else .47)
	glint.position.y=.208*s
	var flame=cloud(3,14,a,s)
	var smoke=cloud(4,17,a,s)
	var spark=cloud(5,14,a,s)
	# A lamp on a sound roof is one small tongue without a column of smoke,
	# so that only a burning roof looks like one.
	var calm=!burn and Looks.on("living_fire")
	if calm:
		flame.multimesh.visible_instance_count=1
		glint.position.y=.07*s
	var item={"node":a,"glint":glint,"fade":.0,"p":p,"height":height,"lamp":l,"flame":flame,"smoke":smoke,"spark":spark,"power":s*(CALM if calm else 1.),"n":rng.randf_range(0,8.),"burn":burn,"timer":0.,"calm":calm}
	if burn and height>.10:
		# The stones lie on the ground, not at the height of the light.
		var drop=height-.09
		for part in [a.get_child(0),glint,flame,smoke,spark]:part.position.y-=drop
	lamps.append(item)
	return item
# The straw comes to a point that is not quite over the middle of the tower.
# The flame stands on that very point, however the tower is turned or scaled.
var roof_tip=null
func seat_fire(t):
	var m=t.tower.get_child(0)
	if roof_tip==null:
		var top=m.get_aabb().end.y
		var sum=Vector3.ZERO
		var n=0
		for i in m.mesh.get_surface_count():
			for v in m.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				if v.y>top-.012:
					sum+=v
					n+=1
		roof_tip=sum/maxi(1,n)
		roof_tip.y=top
	_seat(t,t.node.transform.affine_inverse()*(t.tower.transform*(m.transform*roof_tip)),.88)

func _seat(t,at:Vector3,s):
	at.y-=.035
	t.flame.position=at
	t.spark.position=at
	t.smoke.position=at
	t.glint.position=at+Vector3.UP*.07*s

# The same for a house: its fire burns in the smoke hole, a long house has it
# in the chimney (see homes.gd).
const SMOKE_HOLE=Vector3(.0,.84,.0)
const CHIMNEY=Vector3(.50,.42,.0)
func seat_home(t,node,long_house,s):
	var body=node.get_child(0)
	_seat(t,t.node.global_transform.affine_inverse()*(node.global_transform*(body.transform*(CHIMNEY if long_house else SMOKE_HOLE))),s)

func lookout(p,red=false,reserve=true):
	var ht=2.18
	var obj=draw_asset("lantern",p,ht,rng.randf_range(-.72,.72),red,.062,1.1)
	var t=lamp(p,ht*1.92,.88,false)
	t["tower"]=obj
	# Seat the main light in the lantern cage. Its roof fire retains
	# the ember emitter. The old radius ended above the terrain.
	t.lamp.position.y=-1.42
	t.lamp.omni_range=6.9
	t.lamp.omni_attenuation=1.73
	t["red"]=int(red)==1
	if g.shared:t["dye"]=int(red)
	t["clock"]=.025*(68+posmod(roundi(p.x*53.+p.y*137.),85))
	t["gate"]=-1
	for j in g.gates.size():
		if g.gates[j].p.distance_to(p)<4.3:t.gate=j
	seat_fire(t)
	if reserve:w.block(p,.47,w.ROOT_RADIUS)
	towers.append(t)
	if g.combat:g.combat.watch.register(t)
	return t
# level: no panel on a cliff. Its number stays taken, so that an older save
# still finds every other post under the number it knew.
func fence(p,bearing,count,level=false):
	for i in count:
		var point=p+Vector2.from_angle(bearing)*(i-(count-1)*.5)*.944
		if w.altitude(point)>.45:
			if level and _steep(point,Vector2.from_angle(bearing)):
				g.outposts.next+=1
				continue
			var panel=draw_asset("stockade",point,.37,-bearing,false,.115,1.36)
			g.outposts.register(panel,point,"stockade",.37,-bearing,g.tribes.nearest(point),false)
func _steep(p,along)->bool:
	var low=INF
	var high=-INF
	for off in [along*.47,along*-.47,along.orthogonal()*.35,along.orthogonal()*-.35]:
		var h=w.altitude(p+off)
		low=minf(low,h)
		high=maxf(high,h)
	# The same measure for all.
	var m=w.Plots.ground(w,p,.4)
	return high-low>.5 or m[0]>.22 or m[1]>.28 or m[2]>23.
# Preserve the design point as a stable identity across old saves. A
# gate can change hands and a home guard can die and be replaced.
func seed_guard(anchor,off,near,far,red=false,town=null):
	var avoid=[w.BASE+Vector2(-5.3,-1.9),w.BASE+Vector2(-3.89,3.46),w.RED+Vector2(4,4),w.GATES[0]+Vector2(-4.4,1.6)]
	if town:avoid=town.oaks.duplicate()
	for o in woods:
		if o.p.distance_to(anchor)<far+1.1:avoid.append(o.p)
	var p=w.watch_plot(anchor,off,near,far,avoid)
	if p==null:return
	var post=lookout(p,red)
	post.fixture=anchor+off
	post.anchor=anchor
	post.district=Vector2(near,far)

# The two yard lamps and the oaks of one tribe on a shared map. No lodge, tower
# or fence stands there at the start.
func _town(town:Dictionary):
	for i in 2:lamp(town.lamps[i],.11,[.98,1.07][i])
	for q in town.oaks:
		if w.altitude(q)>.62:draw_asset("oak",q,1.35,.25)

func setup():
	var peaceful=g.stage_index in [0,1]
	if !w.match_map.is_empty():
		for t in g.tribes.list:_town(g.town_of(t.row))
	for red in ([false,true] if w.match_map.is_empty() else []):
		var base=w.RED if red else w.BASE
		# Panels are .944 apart. Two rows of one yard share their corner post: no
		# row runs on past it, none crosses another, none runs into a hut (the
		# huts stand at -2.95,-.85 and 1.05,3.2).
		fence(base+Vector2(-2.884,-2.2),0.,3,true)
		fence(base+Vector2(-4.3,-.784),PI*.5,3,true)
		fence(base+Vector2(-1.85,1.38),-.02,3,true)
		if !red:
			fence(base+Vector2(1.066,4.52),0.,3,true)
			fence(base+Vector2(-.35,3.576),PI*.5,2,true)
			fence(base+Vector2(3.426,4.52),0.,2,true)
			fence(base+Vector2(2.482,3.576),PI*.5,2,true)
			fence(base+Vector2(-4.3,1.576),PI*.5,2,true)
		for off in [Vector2(-3.45,-3.),Vector2(3.97,-3.36)]:
			if (!peaceful or !red) and w.altitude(base+off)>.43:
				seed_guard(base,off,3.25,5.85,red)
		lamp(base+Vector2(-.99,.91),.11,.98)
		lamp(base+Vector2(1.03,.93),.11,1.07)
		var cottage=base+Vector2(-2.7,-1.7) if red else base+Vector2(-2.95,-.85)
		var chimney=lamp(cottage,1.58*(.82 if red else 1.045),.78,false)
		chimney.eave=6 if red else 2
		chimney.old_chimney=base+Vector2(-3.,-.81)
	for p in (w.GATES+[w.CROWN,w.REACH] if g.expedition and w.match_map.is_empty() else w.GATES):
		for side in [-1,1]:
			lamp(p+Vector2(side*.86,.91),.37,1.)
		var b=p+Vector2(-3.,-2.)
		# On a shared map the gates belong to nobody.
		if w.match_map.is_empty() and !peaceful and w.altitude(b)>.48:seed_guard(p,b-p,2.46,4.14,true)
	# The two cut banks preserve the old ferry's moorings and tide marks.
	var ferry=preload("res://crossing_relics.gd").new()
	for i in 2:
		if peaceful or (!w.profile.is_empty() and i not in w.profile.channels):continue
		var dir=(w.GATES[i]-w.BASE).normalized()
		var p2=w.BRIDGES[i]+dir*6.3+dir.orthogonal()*3.05
		if w.altitude(p2)>.4:
			var stone=ferry.place(self,"tidestone",p2,1.58,-.8)
			g.outposts.register(stone,p2,"tidestone",1.58,-.8,-1)
			w.block(p2,.47)
		var hp=w.BRIDGES[i]+dir*7.42-dir.orthogonal()*3.
		if w.altitude(hp)>.55:
			var capstan=ferry.place(self,"mooring",hp,.92,-.38)
			w.block(hp,.92*.91)
			g.outposts.register(capstan,hp,"mooring",.92,-.38,-1)
			g.outposts.refresh()
	w.shelter_yards(g.dwellings,g.outposts.records)
	# Outlying island, visible at the end of the western sweep.
	var p=w.ISLET
	draw_asset("sanctum",p,2.4,-.14,false,.056)
	w.block(p,1.08)
	w.block(p+Vector2(3.,-2.8),1.25)
	relic=g.fx.make(g.fx.beam,Color(1.6,.68,.13))
	relic.scale=Vector3.ONE*.32
	if w.match_map.is_empty():seed_guard(p,Vector2(-3.5,-1.7),2.6,4.55)
	var island_hall=draw_asset("longhouse",p+Vector2(3.,-2.8),1.32,-.4)
	g.outposts.register(island_hall,p+Vector2(3.,-2.8),"hall",1.32,-.4,1 if w.match_map.is_empty() else -1)
	lamp(p+Vector2(0,1.64),.25,1.16)
	for j in 17:
		var q=p+Vector2.from_angle(j*2.4)*rng.randf_range(4.7,7.3)
		if w.altitude(q)>.56:draw_asset("oak",q,rng.randf_range(.62,1.02),rng.randf_range(-1.,1.))
	for q in ([w.BASE+Vector2(-5.3,-1.9),w.BASE+Vector2(-3.89,3.46),w.RED+Vector2(4,4),w.GATES[0]+Vector2(-4.4,1.6)] if w.match_map.is_empty() else []):
		if w.altitude(q)>.62:draw_asset("oak",q,1.35,.25)
	for k in 3:
		var angle=1.1+k*.34
		var q=p+Vector2.from_angle(angle)*9.85
		var b=draw_asset("skiff",q,1.27,0.,k==2,.11)
		boats.append({"node":b,"phase":angle,"red":k==2,"lens":NearField.new(b,false,1.27,1.27)})
	balloon=draw_asset("air",w.BASE,1.66,0.,false,0.)
	var rider=g.asset("guardidle")
	balloon.add_child(rider)
	rider.scale=Vector3.ONE*.224
	rider.position=Vector3(0,.068,0)
	rider.rotation.y=-1.38
	var skin=rider.find_children("*","MeshInstance3D")[0]
	g.skin(skin,"guard",0)
	# A passenger belongs to the whole craft, including when that craft
	# cuts across the camera. Never draw the over-terrain unit highlight.
	if !g.mats.has("crewguard0"):
		var cloth=skin.material_override.duplicate()
		cloth.next_pass=null
		g.mats.crewguard0=cloth
	skin.material_override=g.mats.crewguard0
	var idle=rider.get_node("AnimationPlayer")
	var track=idle.get_animation_list()[0]
	idle.get_animation(track).loop_mode=Animation.LOOP_PINGPONG
	idle.play(track)
	idle.pause()
	scout_idle=idle
	scout_span=maxf(.01,idle.get_animation(track).length)
	scout_mask=NearField.new(balloon,true,1.49,1.49)
	scout_meshes=scout_mask.components
	anchor=Node3D.new()
	add_child(anchor)
	anchor.transform=Transform3D(w.frame(w.VENT),w.spot(w.VENT,.07))
	orange=OmniLight3D.new()
	anchor.add_child(orange)
	orange.light_color=Color("#ff6322")
	orange.omni_range=7.6
	orange.position.y=1.41
	molten=preload("res://caldera_lake.gd").new(self)
	ash=cloud(2,104,anchor)
	for i in 7:
		var o=cloud(4,17,anchor,2.48+.43*i)
		o.position=Vector3(sin(i)*.67,.51,cos(i)*.67)
		fumes.append(o)
	rain=cloud(0,2550,self)
	# Slow snow needs more of it to read as a snowfall. Its flakes are rounder than they
	# need to be as beads: with a third of the faces all of them cost what the few did.
	snow=cloud(1,1510 if !Looks.on("calm_snow") else 7000,self)
	if Looks.on("calm_snow"):
		var speck=SphereMesh.new()
		speck.radius=g.fx.bead.radius
		speck.height=g.fx.bead.height
		speck.radial_segments=8
		speck.rings=2
		snow.multimesh.mesh=speck
	materials.air1.set_shader_parameter("hasty",!Looks.on("calm_snow"))
	homes=preload("res://homes.gd").new(self)
	yard_air=preload("res://yard_air.gd").new(self)
	pennons=preload("res://pennons.gd").new(self)
	if Looks.on("clash_dust") and DisplayServer.get_name()!="headless":
		clash=preload("res://clash_dust.gd").new(self)
		add_child(clash)
	if DisplayServer.get_name()!="headless":wisps=preload("res://shore_mist.gd").new(self,w)
	update(1.,true)
# The colours the water mirrors. With the colour script they are the very
# colours of the dome; without it, the build 44 dome is approximated.
func sea_light(fire):
	var night=state.x
	var wet=state.w
	var low
	var away
	var top
	var fluff
	var key
	if grade:
		var n=grade.now
		low=n.horizon;away=n.away;top=n.zenith.lerp(n.mid,.35);fluff=n.cloud*.95
		key=n.key*n.power
	else:
		low=Color(.393,.613,.877).lerp(Color(1.42,.394,.084),dusk).lerp(Color(.184,.254,.336),wet).lerp(Color(.027,.057,.127),night).lerp(Color(1.331,.148,.019),fire)
		away=Color(.393,.613,.877).lerp(Color(.422,.141,.231),dusk).lerp(Color(.184,.254,.336),wet).lerp(Color(.027,.057,.127),night).lerp(Color(1.331,.148,.019),fire)
		top=Color(.02,.12,.38).lerp(Color(.06,.05,.18),dusk).lerp(Color(.02,.04,.08),wet).lerp(Color(.002,.007,.026),night)
		fluff=Color(1.,1.,1.).lerp(Color(.87,.26,.14),dusk).lerp(Color(.2,.28,.36),wet).lerp(Color(.03,.05,.1),night)
		key=g.sun.light_color.srgb_to_linear()*g.sun.light_energy
	for pair in [["sea_horizon",low],["sea_away",away],["sea_zenith",top],["sea_cloud",fluff],["sea_glint",key]]:
		w.sea_mat.set_shader_parameter(pair[0],Vector3(pair[1].r,pair[1].g,pair[1].b))
	if rainy:w.sea_mat.set_shader_parameter("wet_sky",Vector3(low.r,low.g,low.b).lerp(Vector3(top.r,top.g,top.b),.3))
	w.sea_mat.set_shader_parameter("sea_level",.95-.35*dusk-.25*wet-.62*night)

# Daylight outshines a fire. The flame stays; the pool of light around it fades.
func ember_level()->float:
	if !shaped:return 1.
	var dark=clampf(maxf(state.x,maxf(.62*dusk,maxf(.34*state.w,.5*erupt))),.0,1.)
	return lerpf(.13,1.,smoothstep(.0,.9,dark))
# One short flash of directional light from the side of the bolt. It has no
# shadow pass, exists only while it burns and falls away in a quarter second.
func thunderlight(p:Vector2,power=1.):
	if !shaped or DisplayServer.get_name()=="headless":return
	if !strike_light:
		strike_light=DirectionalLight3D.new()
		strike_light.shadow_enabled=false
		strike_light.light_color=Color("#bfd4ff")
		strike_light.light_specular=.6
		strike_light.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		add_child(strike_light)
	var frame=w.frame(p)
	var here=g.centre if !g.front else p
	var side=frame.transposed()*(w.up(p)*w.R-w.up(here)*w.R)
	var from=(frame*(Vector3(side.x,.0,side.z).limit_length(1.)*.8+Vector3(.12,.62,.09))).normalized()
	strike_light.look_at(-from,frame.x if absf(from.y)>.98 else Vector3.UP)
	strike_age=.0
	strike_gain=2.6*power
	strike_light.visible=true
func strike_step(dt):
	if !strike_light or !strike_light.visible:return
	strike_age+=dt
	strike_light.light_energy=strike_gain*exp(-strike_age*11.)*(.72+.28*cos(strike_age*61.))
	if strike_age>.45:strike_light.visible=false

func strike(p):
	for t in towers:
		if t.p.distance_to(p)<1.17:
			t.timer=7.6
			t.clock=18.
			flash=1.
			g.fx.thunder(t.p,t.height)
			return true
	return false
func cycle():
	override_weather=(override_weather+1)%mode_names.size()
	var title=mode_names[override_weather]
	# The day of a match goes on for everybody. Another sky is only a picture on this screen.
	if !w.match_map.is_empty():title=("The day of this match" if !override_weather else title+", on your screen only")
	g.inform("Sky   /   "+title+"      N   Next",3.3)
# A date always names the same season, even immediately after a load.
# The falling dry and snow envelopes have a short gap before the next peak.
func season_name(t):
	if override_weather:return mode_names[override_weather]
	if g.mission and !g.front and g.mission.sky()!=null:return g.mission.tale.hour()
	if !w.match_map.is_empty() and !g.front:return w.SharedMaps.hour_word(w.match_map,match_time())
	var year=fposmod(t,576.)
	if year<141. or year>=561.:return "Summer"
	if year<254.:return "Dry season"
	if year<285.:return "Cooling"
	if year<422.:return "Winter"
	if year<439.:return "Thaw"
	return "Spring"
# A story scene paints its own hour. Null during every ordinary battle.
var scene_mood=null
# allow_forced: with the weather this player chose with N. In a match with others
# rules must not ask for that.
# The weather for rules. The maps of a match differ only for the eye: no rain puts
# out a fire there, no snow wakes the wolves, whatever falls from the sky.
func law(t,allow_forced=true):
	if !w.match_map.is_empty() and !g.front:return w.SharedMaps.LAW
	return targets(t,allow_forced)
# How long a match runs: its ticks, the same on every PC, and the part of the next one
# that this picture has already seen, so that the light never moves in steps.
var day_shift=.0          # tests look at other hours with it
func match_time()->float:return g.tick_count*.025+clampf(g.step_bank,.0,.025)+day_shift
var day_at=-1.
var day_now={}
# The light of the map of a match at this moment, null everywhere else and under a sky of one's own (N).
func hour():
	if w.match_map.is_empty() or g.front or override_weather or scene_mood!=null:return null
	return match_day()
func match_day()->Dictionary:
	var t=match_time()
	if t!=day_at or day_now.is_empty():
		day_at=t
		day_now=w.SharedMaps.day(w.match_map,t)
	return day_now
func targets(t,allow_forced=true):
	if scene_mood!=null:return scene_mood
	if allow_forced and override_weather>0:return forced[override_weather]
	if g.mission and !g.front:
		var told=g.mission.sky()
		if told!=null:return told
	if !w.match_map.is_empty() and !g.front:return w.SharedMaps.sky(w.match_map,t,match_day())
	var year=fposmod(t,576.)
	var cycle0=fposmod(t,144.)
	var day=cos((cycle0-12.)*TAU/144.)
	var night=1.-smoothstep(-.67,.02,day)
	var sunset=1.-smoothstep(.03,.53,abs(day+.015))
	var dry=smoothstep(123.,159.,year)*(1.-smoothstep(228.,276.,year))
	var frost=smoothstep(263.,307.,year)*(1.-smoothstep(398.,444.,year))
	var fresh=smoothstep(422.,459.,year)*(1.-smoothstep(542.,575.,year))
	var rain0=smoothstep(21.,33.,cycle0)*(1.-smoothstep(40.,54.,cycle0))*(1.-dry)
	var vent=smoothstep(47.,55.,cycle0)*(1.-smoothstep(68.,75.,cycle0))
	return [night,dry,frost,rain0,sunset,vent,fresh]

# The light volume counts in whole-number pictures. A graphics chip that cannot
# (older Macs, virtual machines) would stop the game, so it goes without.
static var air_able=-1
static func can_air():
	if air_able<0:
		var rd=RenderingServer.get_rendering_device()
		air_able=int(rd!=null and rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_R32_UINT,RenderingDevice.TEXTURE_USAGE_STORAGE_BIT|RenderingDevice.TEXTURE_USAGE_STORAGE_ATOMIC_BIT))
	return air_able==1

# A short shadowed light volume for close views. Keep the tactical
# foreground clear, and hand the whole globe back to its own sky.
func air_light(amb,focus,t,near,wet,frost,night,fire):
	if DisplayServer.get_name()=="headless" or !can_air():return
	var high=g.settings.video.quality=="High"
	var weight=strength*(1.-(smoothstep(34.,66.,g.distance) if misty else smoothstep(27.,53.,g.distance))) if high else .0
	# From afar the volume thins to nothing but stays switched on: throwing the
	# switch on the way out to the planet greyed the whole sky for one frame.
	var enabled=high and strength>.0
	if amb.volumetric_fog_enabled!=enabled:amb.volumetric_fog_enabled=enabled
	if weight<=.001:
		amb.volumetric_fog_density=.0
		if banks:banks.visible=false
		return
	if !banks:
		banks=FogVolume.new()
		banks.name="ValleyAir"
		banks.size=Vector3(62.,12.,62.) if misty else Vector3(41.,11.,41.)
		bank_shade=ShaderMaterial.new()
		bank_shade.shader=preload("res://air_mist.gdshader") if misty else preload("res://valley_air.gdshader")
		if misty and w.mirrors.crowns:bank_shade.set_shader_parameter("crowns",w.mirrors.crowns)
		bank_shade.set_shader_parameter("radius",w.R)
		bank_shade.set_shader_parameter("field",w.tex)
		bank_shade.set_shader_parameter("currents",w.sea_mat.get_shader_parameter("currents"))
		banks.material=bank_shade
		add_child(banks)
		amb.volumetric_fog_length=60. if misty else 35.
		amb.volumetric_fog_detail_spread=1.42
		amb.volumetric_fog_gi_inject=.0
		amb.volumetric_fog_temporal_reprojection_enabled=true
		amb.volumetric_fog_temporal_reprojection_amount=.54
		amb.volumetric_fog_sky_affect=.086
		amb.volumetric_fog_ambient_inject=.19
	banks.visible=true
	var tint=Color("#b2d8fa").lerp(Color("#ffe2c4"),dusk*.82).lerp(Color("#8facc7"),wet).lerp(Color("#829ae8"),night*.78)
	amb.volumetric_fog_albedo=tint
	amb.volumetric_fog_density=(.00219+.00216*wet+.00110*dusk+.00067*frost-.00071*night)*weight
	amb.volumetric_fog_anisotropy=.405+.041*dusk-.12*wet
	g.sun.light_volumetric_fog_energy=1.055+.045*dusk
	var level=(.014+.021*wet+.013*dusk+.007*frost+.004*fire)*weight*(1.-.52*night)
	if misty:
		# Thickest at first light, thin at noon, blown away by rain and wind.
		var first=dusk*(smoothstep(80.,92.,fposmod(t,144.)))
		var lie=(.05+.20*first+.16*dusk+.60*night+.22*frost)*(1.-.45*wet)*(1.-.8*fire)
		bank_shade.set_shader_parameter("mist",Vector3(lie,(.01+.03*first+.16*night+.22*frost+.03*dusk)*(1.-.7*wet),night)*Vector3(weight,weight,1.))
		var air=hour()
		if air!=null:
			first=dusk*air.dawn
			# The sun burns it away: gone two minutes into the morning, back before the next one.
			var clock=fposmod(match_time()*w.SharedMaps.PACE,w.SharedMaps.ROUND)
			var early=air.mist*(1.-smoothstep(75.,190.,clock)*(1.-smoothstep(820.,920.,clock)))
			lie=(.05+.20*first+.10*dusk+.30*night+.16*frost+.45*early)*(1.-.45*wet)*(1.-.8*fire)
			bank_shade.set_shader_parameter("mist",Vector3(lie,(.01+.03*first+.10*night+.12*frost+.03*dusk+.12*early)*(1.-.7*wet),night)*Vector3(weight,weight,1.))
		if grade:
			tint=grade.now.veil.linear_to_srgb().lerp(Color.WHITE,.25).lerp(Color("#8ea6e2"),.8*night)
			amb.volumetric_fog_albedo=tint
		amb.volumetric_fog_density*=.55
	var axis=w.frame(focus)
	banks.transform=Transform3D(axis,axis.y*(w.R+.08))
	bank_shade.set_shader_parameter("tint",Vector3(tint.r,tint.g,tint.b))
	bank_shade.set_shader_parameter("eye",g.cam.position)
	bank_shade.set_shader_parameter("air",Vector3(t,level,dusk))

# The round the balloon makes over the village while nobody sends it anywhere.
func balloon_round(t)->Vector2:
	var route=t*.032
	return w.BASE+Vector2(8.7*cos(route)+1.4,6.9*sin(route)-1.96)

func balloon_way()->Array:
	if g.scout and g.scout.target!=null:return [g.scout.p]
	return [balloon_round(g.elapsed),balloon_round(g.elapsed+6.)]

func update(dt,instant=false):
	light(dt,instant)
	things(dt,instant)

# Sun, sky, haze and every colour of the light. The sun hangs over the place the camera looks at,
# on a planet this small: two metres of a pan turn it by almost three degrees. So this runs with
# every picture. When it ran with every second one, as things() may, all shade on the ground
# jumped behind the camera, worst under a low sun.
const LOW_BLUR=1.85
var rise=.758
var shade=1.
var moon=.0
func light(dt,instant=false):
	var t=g.flytime if g.front else g.elapsed
	# The part of the next tick that this picture already shows. Clouds and sun drift evenly with it.
	if g.state=="play" and !g.front:t+=clampf(g.step_bank,.0,.025)
	var p=w.coords(g.cam.position.normalized())
	var focus=w.coords(g.cam.position-g.cam.global_basis.z*g.distance) if g.front else g.centre
	if g.front:focus=w.coords(g.cam.position-g.cam.global_basis.z*19.)
	var v=targets(t)
	# The last duel is fought in the last light, whatever the hour.
	if g.worship and g.worship.slack.on and !g.front:v[4]=1.
	var k=1. if instant else 1.-exp(-dt*1.49)
	state=state.lerp(Vector4(v[0],v[1],v[2],v[3]),k)
	dusk=lerpf(dusk,v[4],k)
	erupt=lerpf(erupt,v[5],k)
	spring=lerpf(spring,v[6],k)
	var night=state.x
	var frost=state.z
	if had_snow and frost<.31:w.clear_snow()
	had_snow=frost>=.31
	w.snowing=state.w*frost
	if !lay:lay=preload("res://snow_lay.gd").new(self)
	if !g.front:lay.step(dt,instant)
	var dry=state.y
	var wet=state.w
	var nearvent=1.-smoothstep(8.,34.,focus.distance_to(w.VENT))
	var fire=erupt*nearvent
	var near=1.-smoothstep(34.,68.,g.distance)
	var amb=g.sky.environment
	# Shaded edges take their tone from the sky and low sun. The distant
	# veil appears around sunrise and sunset, well away from the globe view.
	haze=strength*smoothstep(.22,.96,dusk)*near*(1.-.86*wet)*(1.-.84*fire)*(1.-.71*night)*(.96-.28*dry)
	var bounce=Vector3(.88,.96,1.10).lerp(Vector3(1.34,.83,.44),dusk)
	bounce=bounce.lerp(Vector3(.24,.36,.63),night)*strength*(1.-.32*wet)
	RenderingServer.global_shader_parameter_set("bounce",Vector4(bounce.x,bounce.y,bounce.z,haze))
	amb.ambient_light_color=Color("#d0e0ff").lerp(Color("#afbdff"),night).lerp(Color("#eac5de"),dusk*.49)
	amb.ambient_light_energy=.439-.188*night-.055*frost-.044*wet+flash*.46
	amb.glow_intensity=.385+.067*night+.039*dusk
	amb.glow_strength=1.095
	amb.glow_hdr_threshold=1.14
	amb.glow_bloom=.007
	amb.fog_enabled=true
	amb.fog_mode=Environment.FOG_MODE_EXPONENTIAL # mission 9 may draw its mist over this
	amb.fog_light_color=Color("#8bbbec").lerp(Color("#ebae98"),dusk).lerp(Color("#293464"),night)
	amb.fog_density=(.00132+.0031*wet+.0011*frost)*near+.0015*haze
	# However thin, haze colours the sky at full strength, so its share goes with it.
	amb.fog_sky_affect=.062*near
	amb.fog_sun_scatter=.12+.112*dusk
	amb.adjustment_enabled=true
	amb.adjustment_contrast=1.079
	amb.adjustment_saturation=1.115
	g.sun.light_color=Color("#ffe6b9").lerp(Color("#d4e4ff"),maxf(frost,wet)).lerp(Color("#ffb261"),dusk).lerp(Color("#899aff"),night).lerp(Color("#ff892b"),fire*.75)
	g.sun.light_energy=2.19-1.28*night-.931*wet+.26*dusk-.4*frost+flash*1.52
	# Snow throws the moonlight about, so shadows on it are lighter and blue.
	g.sun.shadow_opacity=1.-.34*frost*night-.10*frost
	var ang=t*.013
	var light_frame=w.frame(focus)
	var east=light_frame.x
	# One moving source for shadows, glints, the sky and transmitted light.
	var climb=.758-.626*dusk+.16*night
	var here=hour()
	var sway=.094*sin(ang)
	# Over a match the sun goes down for good and the moon takes over high up, while no light
	# comes from either (shared_maps.gd day()). Elsewhere the day is as it always was.
	if here!=null:climb=here.rise
	if !w.match_map.is_empty() and !g.front:
		sway=.094*sin(match_time()*TAU/w.SharedMaps.ROUND)
	rise=lerpf(rise,climb,k)
	shade=lerpf(shade,here.shade if here!=null else 1.,k)
	moon=lerpf(moon,here.moon if here!=null else .0,k)
	if !w.match_map.is_empty() and !g.front:climb=rise
	g.sun.light_energy*=lerpf(.72,1.,shade)
	g.sun.shadow_opacity*=shade
	# Under a low sun one dot of the shadow picture is stretched over a hand's breadth of ground.
	# With every step of a pan its hard edge jumped from dot to dot, so the shade seemed to tremble.
	# A softer edge glides.
	g.sun.shadow_blur=g.settings.video.sun_blur*lerpf(LOW_BLUR,1.,smoothstep(.18,.60,climb))
	amb.ambient_light_energy+=.10*(1.-shade)
	if grade:
		grade.resolve(self,fire,t)
		climb=grade.now.rise
	var away=outside.level() if outside else 0.
	if away>.0:climb=lerpf(climb,lerpf(.60,-1.35,smoothstep(.2,.9,night)),away)
	var star=(light_frame*Vector3(-.476-sway,climb,-.89)).normalized()
	var ray=-star
	g.sun.look_at(ray,east if abs(ray.y)>.98 else Vector3.UP)
	if grade:grade.paint(self,amb,g.sun,near,flash,dt,instant)
	if away>.0:
		# From outside the night is a real shadow: a dawn crescent on one limb.
		g.sun.light_color=g.sun.light_color.lerp(Color("#ffd3a0"),away*night)
		# The globe draws its own crescent. A sun below the horizon would shine
		# through the planet onto every tree and roof of the dark side.
		# So it goes out first, and only then a moon rises behind the viewer.
		var turn=away*night
		g.sun.light_energy*=1.-smoothstep(.0,.5,turn)
		if turn>.5:
			var moon=(light_frame*Vector3(-.62,.95,.30)).normalized()
			g.sun.look_at(-moon,east if abs(moon.y)>.98 else Vector3.UP)
			g.sun.light_color=Color("#a9bcf0")
			g.sun.light_energy=outside.moon*smoothstep(.5,1.,turn)
	if outside:
		# A sun behind the world throws no shadow worth drawing.
		var eclipse=away*night>.5
		if eclipse!=eclipsed:
			eclipsed=eclipse
			if eclipse:kept_shadow=g.sun.shadow_enabled
			g.sun.shadow_enabled=false if eclipse else kept_shadow
		amb.ambient_light_color=amb.ambient_light_color.lerp(Color("#6379b0"),away*.8)
		amb.ambient_light_energy=lerpf(amb.ambient_light_energy,lerpf(.60,outside.fill,night),away)
	if rainy:
		# Showers wet the ground in seconds; it takes 45 s to dry.
		soak=wet*(1.-frost) if instant else move_toward(soak,wet*(1.-frost),dt*(.16 if wet>soak else 1./45.))
		w.sea_mat.set_shader_parameter("soak",soak*near)
		amb.fog_density+=.0020*wet*near*(1.-.5*frost)
	if misty:amb.fog_aerial_perspective=.62*near
	# Mist lies low between trees and over water (air_mist.gdshader). As fog of the whole air it
	# laid a grey sheet over everything the player sees, near things too.
	if shaped:strike_step(dt)
	# What globe.gdshader adds at the rim of the land, for all that stands on it.
	var hazy:float=(haze*.34 if grade else haze)*.96
	var clear:float=1.-.75*night
	RenderingServer.global_shader_parameter_set("land_mist",Vector4(.029*clear+.174*hazy,.044*clear+.096*hazy,.065*clear+.073*hazy,away))
	RenderingServer.global_shader_parameter_set("land_day",Vector4(star.x,star.y,star.z,w.R))
	air_light(amb,focus,t,near,wet,frost,night,fire)
	if outside:outside.update(dt,star,t,instant)
	if wisps:wisps.update(dt,t,self,star,instant)
	var incident=g.cam.global_basis.transposed()*star
	var amber=(.71+.61*dusk-.28*frost)*(1.-.70*wet)*(1.-.51*night)*near*rim_gain*strength
	amber*=(1.-.68*maxf(0.,incident.z))*lerpf(.45,1.,shade)
	if grade:amber*=grade.now.rim
	var tint=Vector4(incident.x,incident.y,incident.z,.225)*amber
	if instant or tint!=rim_sent:
		rim_sent=tint
		RenderingServer.global_shader_parameter_set("amber_edge",tint)
		var gold=Vector3(1.,.823,.485).lerp(Vector3(1.,.438,.098),dusk)
		gold=gold.lerp(Vector3(.414,.725,1.),maxf(frost,wet)).lerp(Vector3(.361,.61,1.),night)
		RenderingServer.global_shader_parameter_set("sun_color",Vector4(gold.x,gold.y,gold.z,dusk))
	flash=maxf(0.,flash-dt*3.1)
	var skies=amb.sky.sky_material
	skies.set_shader_parameter("climate",state)
	skies.set_shader_parameter("disc",star)
	w.sea_mat.set_shader_parameter("sunlight",star)
	w.sea_mat.set_shader_parameter("turf_sun",-ray)
	w.sea_mat.set_shader_parameter("dusk",dusk)
	if swell or rainy:sea_light(fire)
	skies.set_shader_parameter("dusk",dusk)
	if grade:grade.sky(skies)
	skies.set_shader_parameter("eruption",fire)
	skies.set_shader_parameter("smoke",w.match_map.country.get("smoke",.0) if !w.match_map.is_empty() and !g.front else .0)
	skies.set_shader_parameter("gilt",here.gold if here!=null else .0)
	skies.set_shader_parameter("hours",t)
	skies.set_shader_parameter("orb",shade)
	skies.set_shader_parameter("moonlit",moon)
	w.sea_mat.set_shader_parameter("climate",state)
	w.sea_mat.set_shader_parameter("eruption",erupt)
	w.sea_mat.set_shader_parameter("spring",spring)
	# Firelight too: lit anew in every second picture only, its pool on the ground twitched at dusk.
	light_lamps(dt,t,w.coords(g.cam.position-g.cam.global_basis.z*19.) if g.front else focus,near,night,instant)

# All that lives in this light: materials, snow and rain, balloon and boats. In a picture
# with a battle step it may wait for the next one (main.gd).
func things(dt,instant=false):
	var t=g.flytime if g.front else g.elapsed
	var focus=w.coords(g.cam.position-g.cam.global_basis.z*19.) if g.front else g.centre
	var night=state.x
	var frost=state.z
	var wet=state.w
	var near=1.-smoothstep(34.,68.,g.distance)
	var nearvent=1.-smoothstep(8.,34.,focus.distance_to(w.VENT))
	var fire=erupt*nearvent
	for bank in [materials,g.mats,w.plant_mats]:
		for id in bank:
			if !str(id).begins_with("air"):bank[id].set_shader_parameter("climate",state)
	if homes:
		for id in ["longhousetrue","longhousefalse","longhouse_2","longhouse_3"]:
			if materials.has(id):materials[id].set_shader_parameter("time",t)
		for id in ["house0","house1","hall0","hall1","house2","house3","hall2","hall3"]:
			if g.mats.has(id):g.mats[id].set_shader_parameter("time",t)
		settling=instant
		pennons.step(dt,instant)
		homes.step(dt if !instant else 9.,focus,near,night,frost)
		yard_air.step(dt if !instant else 9.,focus,near,night,dusk,frost)
	if clash:clash.step(.0 if instant else dt,focus,near,wet,frost)
	for id in ["skifftrue","skifffalse","skiff_2","skiff_3"]:
		if materials.has(id):materials[id].set_shader_parameter("time",t)
	for id in weather:
		if id<2:continue # see falling()
		var air=materials["air"+str(id)]
		air.set_shader_parameter("time",t)
		if air.next_pass:air.next_pass.set_shader_parameter("time",t)
	var shower=wet*(1.-frost)*near
	var flurry=wet*frost*near
	materials.air0.set_shader_parameter("power",shower)
	if rainy:
		var lit=(1.-.80*night)+flash*2.4
		materials.air0.set_shader_parameter("tone",Vector3(.50,.60,.70)*lit)
		materials.air0.set_shader_parameter("slant",2.6+1.5*sin(t*.41)+.8*sin(t*1.13))
	materials.air1.set_shader_parameter("power",flurry)
	materials.air2.set_shader_parameter("power",erupt*.81)
	materials.air3.set_shader_parameter("power",.41+night*.28)
	materials.air4.set_shader_parameter("power",.7+.3*night)
	materials.air5.set_shader_parameter("power",.76)
	rain.visible=shower>.015
	snow.visible=flurry>.015
	falling(.0)
	var pop=molten.update(t,erupt,state,instant)
	orange.light_energy=(.83+erupt*1.89+.63*pop+.34*night)*(.997+.052*sin(t*2.9)+.026*sin(t*7.6))
	# Thin heat plumes keep the vent alive between eruptions. They
	# follow the crater only while it is near the active camera.
	var smoulder=nearvent*near*(.196+.051*sin(.87*t)+.042*sin(1.59*t))
	for j in fumes.size():
		var rising=smoothstep(.0,.24,erupt-float(j)*.119)
		var residual=smoulder*(1.-.33*j) if j<3 else .0
		fumes[j].visible=rising>.004 or residual>.004
		if fumes[j].visible:
			fumes[j].set_instance_shader_parameter("density",lerpf(residual,.77,rising))
			fumes[j].set_instance_shader_parameter("steam",(.156+.28*wet)*(1.-rising))
	var surface_moved=w.revision!=ground_rev or !w.edits.is_empty() or instant
	if surface_moved:
		ground_rev=w.revision
		for tree in woods:
			tree.node.position=w.spot(tree.p)
			tree.node.visible=!tree.get("cleared",false) and w.altitude(tree.p)>.2
	relic.transform=Transform3D(w.frame(w.ISLET).rotated(w.up(w.ISLET),t*.85).rotated(w.frame(w.ISLET).x,.7).scaled(Vector3.ONE*.31),w.spot(w.ISLET,4.4+.12*sin(2*t)))
	# The recoil rig drives the tower torch in the same transform as
	# its roof. Only stationary lamps need a new ground sample.
	if surface_moved:
		for a in lamps:
			if !a.has("rest"):a.node.position=w.spot(a.p,a.height)
	if g.scout and !g.front:fly_scout()
	else:
		var route=t*.032
		scout=balloon_round(t)
		var rot_air=w.frame(scout).rotated(w.up(scout),1.4+.16*route).rotated(w.frame(scout).x,sin(t*1.7)*.038)
		balloon.transform=Transform3D(rot_air.scaled(Vector3.ONE*1.49),w.up(scout)*(w.R+maxf(w.altitude(scout)+1.4,3.04+.26*sin(t*.71))))
	# The rider keeps the same breathing pose at each saved time.
	if scout_idle and !(g.scout and g.scout.archer):
		var breath_phase=fposmod(t,2.*scout_span)
		scout_idle.seek(minf(breath_phase,2.*scout_span-breath_phase),true)
	var lens_dt=dt/(g.settings.speed if !g.front and g.state=="play" else 1.)
	keep_clear(lens_dt)
	g.water.render(t)
	foam.tick_at(t)
	for b in boats:
		if b.get("lost",false) or !b.node.visible:continue
		var a=b.phase+t*.037
		var point=w.ISLET+Vector2.from_angle(a)*10.75
		var up=w.up(point)
		var rot=w.frame(point).rotated(up,-a-PI/2).rotated(up,.044*sin(t*2.72))
		var frame=g.water.hull(point,rot,1.27,t,true)
		b.node.transform=Transform3D(frame.basis.scaled(Vector3.ONE*1.27),frame.origin)
		if !b.has("crew") and g.clips.has("guard"):man(b)
		b.lens.step(g,lens_dt)
		foam.scenic(b.phase,frame,1.1,1.27,.11,clampf(b.lens.shown,.0,1.),lens_dt,islet_way.bind(b.phase,t))
	foam.draw()
	label=season_name(t)
	g.mixbus.airs=Vector4(shower,flurry+frost*.26,fire,night*(1.-frost))
	keep_light()

# Rain and snow run on a clock of their own that every drawn frame moves on. The
# battle clock steps 40 times a second, and the rest of the weather may skip a frame.
var fall_time=.0
var snow_time=.0     # snow does not hurry when the game runs faster
var sky_frame=null   # axes of the air over the lens, carried along without a twist
var sky_at=Vector2.ZERO
# Spells and lightning dim or lift the sun after this step, every picture. On a
# picture where the sky waits they must start from the clean light again, or the
# whole land flickers between dimmed once and dimmed twice.
var clean_light=null
func keep_light():
	var amb=g.sky.environment
	clean_light=[g.sun.light_energy,g.sun.light_color,amb.ambient_light_energy,amb.ambient_light_color]

func hold_light():
	if clean_light==null:return
	var amb=g.sky.environment
	g.sun.light_energy=clean_light[0]
	g.sun.light_color=clean_light[1]
	amb.ambient_light_energy=clean_light[2]
	amb.ambient_light_color=clean_light[3]

func falling(dt,own=dt):
	fall_time+=dt
	snow_time+=own if Looks.on("calm_snow") else dt
	if !rain or !(rain.visible or snow.visible):return
	var p=w.coords(g.cam.position.normalized())
	var focus=w.coords(g.cam.position-g.cam.global_basis.z*19.) if g.front else g.centre
	var q=focus.lerp(p,.24)
	if rain.visible:
		materials.air0.set_shader_parameter("time",fall_time)
		rain.transform=Transform3D(w.frame(focus),w.spot(q))
	if !snow.visible:return
	var n:Vector3=w.up(q)
	if sky_frame==null:sky_frame=w.frame(q)
	var turn:float=sky_frame.y.angle_to(n)
	if turn>.00001 and turn<3.:
		var way:Vector3=(n-sky_frame.y*n.dot(sky_frame.y)).normalized()
		sky_at+=Vector2(way.dot(sky_frame.x),way.dot(sky_frame.z))*turn*w.R
		sky_at=Vector2(fposmod(sky_at.x,36.),fposmod(sky_at.y,36.))
		sky_frame=sky_frame.rotated(sky_frame.y.cross(n).normalized(),turn).orthonormalized()
	var high=maxf(.0,w.altitude(q))
	var air=materials.air1
	air.set_shader_parameter("time",snow_time)
	air.set_shader_parameter("sky_at",sky_at)
	air.set_shader_parameter("sky_high",high)
	air.set_shader_parameter("globe",w.R)
	snow.transform=Transform3D(sky_frame,n*(w.R+high))

# Where embers.gdshader draws flake i, in the axes of the snow node.
static func flake(i:int,t:float,at:Vector2,high:float,R:float,hasty:bool=false)->Vector3:
	var k=i+1.
	var h=func(p):return fposmod(sin(p*213.31)*12391.247,1.)
	var a:float=h.call(k+20.1)
	var c:float=h.call(k+.9)
	var top:float=17.-h.call(k+10.2)*22.
	var rise=fposmod(top-t*(2.9+1.1*h.call(k+5.5))-high,22.)
	var m=Vector2((a-.5)*36.+t*.41+sin(t*1.72+k)*.42,(c-.5)*36.+sin(t*1.13+k*2.)*.25)-at
	if !hasty:
		var lot=func(p):
			p=fposmod(p*.1031,1.)
			p*=p+33.33
			p*=p+p
			return fposmod(p,1.)
		a=lot.call(k+20.1)
		c=lot.call(k*2.11+.9)
		top=17.-lot.call(k*1.37+10.2)*22.
		var slow=.45+.35*a
		rise=fposmod(top-t*(.50+.42*a+.10*c)-.10*sin(t*slow*1.3+k*3.)-high,22.)
		m=Vector2((a-.5)*36.+sin(t*slow+k)*.34+sin(t*slow*.43+k*1.7)*.30,(c-.5)*36.+cos(t*slow*.81+k*2.)*.30)-at
		m+=Vector2(.22*t+.50*sin(.29*t)+.16*sin(.71*t+1.),.35*sin(.23*t+2.))*(1.2-.45*a)
	m=Vector2(fposmod(m.x+18.,36.)-18.,fposmod(m.y+18.,36.)-18.)
	var s=maxf(m.length(),.0001)
	var up=R+high+rise-5.
	return Vector3(m.x/s*sin(s/R)*up,cos(s/R)*up-R-high,m.y/s*sin(s/R)*up)

# Nobody sails an empty boat. Two people on the first and the last seat, sat
# down like passengers of the fleet, one steering and one looking ahead. The
# short match has no fleet, and its boats are not empty either.
const Sail=preload("res://sail.gd")
func man(b):
	b.crew=[]
	for i in 2:
		var one=g.asset("guardrun")
		b.node.add_child(one)
		g.skin(one.find_children("*","MeshInstance3D")[0],"guard",1 if b.red else 0)
		var player=one.get_node("AnimationPlayer")
		var lib=player.get_animation_library("")
		if !lib.has_animation("idle"):lib.add_animation("idle",g.clips.guard.get_animation("idle"))
		Sail.sit({"model":one,"anim":player})
		player.play("aboard",0.)
		player.seek(.5*i+b.phase,true)
		player.process_mode=Node.PROCESS_MODE_DISABLED
		one.transform=Transform3D(Basis(Vector3.UP,PI*.5+[.12,-.1][i]).scaled(Vector3.ONE*.299/1.27),Vector3([-.39,.077][i],.107,[.03,-.03][i]))
		b.crew.append(one)
	# The lens fades hull and people together.
	b.lens=NearField.new(b.node,false,1.27,1.27)

# Where a boat of the islet was so many seconds ago.
func islet_way(ago,phase,t)->Transform3D:
	var a=phase+(t-ago)*.037
	var point=w.ISLET+Vector2.from_angle(a)*10.75
	var up=w.up(point)
	return Transform3D(w.frame(point).rotated(up,-a-PI/2),up*w.R)

# The camera can continue over a frozen board. Refresh presentation
# without advancing weather, gameplay timers, fire or the damage model.
func final_lamps(dt,time):
	light_lamps(dt,g.elapsed+time,g.centre,1.-smoothstep(34.,68.,g.distance),state.x,false)

func light_lamps(dt,t,focus,near,night,instant):
	var fade_rate=1. if instant else 1.-exp(-dt*7.9)
	for a in lamps:
		var range_k=1.-smoothstep(27.,43.,focus.distance_to(a.p))
		var close=range_k>.004 and near>.075
		if close and g.rites and g.rites.fires.w==w and g.rites.fires.lamp_blocked(a):close=false
		if a.node.visible!=close:a.node.visible=close
		if close:
			var dry_lamp=a.get("wet",.0)<=.0
			var fire_on=dry_lamp and (a.burn or a.timer>.15 or night>.16 or dusk>.53)
			if a.has("tower") and a.clock>8. and a.timer<=0.:fire_on=false
			if a.get("doused",false):fire_on=false
			if !fire_on and a.fade==.0 and dry_lamp and a.get("quiet",false):continue
			var intensity=(1.02+.17*sin(t*11.+a.n)+.08*cos(t*19.+a.n))
			var tower=a.has("tower")
			a.fade=lerpf(a.fade,1. if fire_on else .0,fade_rate)
			if a.fade<.0004:a.fade=.0
			elif a.fade>.9996:a.fade=1.
			a.quiet=dry_lamp and !fire_on and a.fade==.0
			a.flame.visible=a.fade>.008
			a.spark.visible=a.fade>.008 and !a.calm
			# Seen from ever farther away a fire shrinks to nothing. It never goes out in one frame.
			var seen=a.fade*smoothstep(.075,.3,near)
			if seen!=a.get("shown",-1.):
				a.shown=seen
				var uniform_size=Vector3.ONE*maxf(.001,a.power*seen)
				a.flame.scale=uniform_size
				a.spark.scale=uniform_size
			var result_age=g.final_t if g.state in ["won","lost"] else .0
			var steam=.0 if dry_lamp else smoothstep(17.91,18.86,a.wet-result_age)
			var smoke=maxf(.0 if a.calm else a.fade,steam)*range_k*near
			a.smoke.visible=smoke>.006
			if a.smoke.visible:
				a.smoke.set_instance_shader_parameter("density",smoke)
				a.smoke.set_instance_shader_parameter("steam",steam)
			var amount=(.81+night*1.63+dusk*.82+a.timer*.13)*intensity
			if tower:amount=(1.68+night*4.68+dusk*2.23+a.timer*.18)*intensity
			if shaped:amount*=ember_level()*(1.+.05*sin(t*2.3+a.n*3.)+.03*sin(t*7.9+a.n))/intensity
			a.lamp.light_energy=g.fx.test_gain*amount*a.fade*range_k*near*(1.-g.sight.fraction(a.node) if g.sight else 1.)
			a.glint.visible=seen>.005
			a.glint.scale=Vector3(1.,1.24,1.)*a.power*(1.30+.26*intensity)*maxf(.001,seen)
			# A halo needs the dark: by day only the flame itself is left.
			if shaped:a.glint.scale*=lerpf(.5,1.,ember_level())

# The balloon moves with every picture. The weather above may wait for a frame when
# a battle step was due: that alone made it stutter at every rate over 40.
func fly_scout():
	scout=g.scout.p
	balloon.transform=g.scout.pose()
	g.scout.act()

# The complete ambient scout, its rider and all ropes share one crossfade.
func keep_clear(dt):
	scout_mask.step(g,dt,g.scout!=null and g.scout.selected)
	scout_fade=scout_mask.amount

func aim(screen):
	var best=clampf(510./g.distance,10.,52.)
	var target=null
	for t in towers:
		if !g.visible_at(t.p):continue
		var point=Geometry2D.get_closest_point_to_segment(screen,g.position2(t.p,.38),g.position2(t.p,t.height))
		var d=screen.distance_to(point)
		if d<best:
			best=d
			target=t.p
	return target
func defend(dt):
	if g.combat:g.combat.watch.step(dt)

func spray(p,axis):
	if g.fx.kit and g.fx.kit.cast("upwell",p,axis,0,null,{"bridge":true}):return
	if g.fx.fronts and g.fx.fronts.bridge(p,axis):return
	var spout=Node3D.new()
	add_child(spout)
	cloud(6,375,spout)
	spout.visible=false
	var tw=create_tween()
	tw.tween_interval(.33)
	tw.tween_method(func(t):
		spout.visible=true
		var point=p+axis*(t*9.4-4.7)
		var rot=w.frame(point).rotated(w.up(point),-axis.angle()+PI*.5)
		spout.transform=Transform3D(rot.scaled(Vector3.ONE*(.09+1.18*pow(maxf(0.,sin(PI*t)),.55))),w.spot(point,.057)),0.,1.,1.62)
	tw.tween_callback(spout.queue_free)
func blaze(p,height,size0,life):
	return g.rites.fires.blaze(p,height,size0,life)
func firestorm(p,side=0):
	g.fx.kit.cast("firestorm",p,Vector2.RIGHT,side)
	for j in 23:
		var q=p+Vector2.from_angle(2.4*j)*(.06+4.26*sqrt(float(j)/23.))
		g.add_flight({"kind":"rock","q":q,"h":.13,"age":-.141*j-.013*posmod(7*j+3,11),"duration":1.18,"side":side})
func impact(p,h,side=0):
	if g.state!="play":return
	g.shake.hit("fireball" if w.altitude(p)>.07 else "splash",p,1.,"meteor")
	if g.basin.close(p):g.basin.strike(p,1.76,26.,"meteor")
	var neo=g.fx.kit.takes("firestorm")
	if neo:g.fx.kit.script_of("firestorm").strike(g.fx.kit,p,h)
	else:
		g.contact(p,"meteor",Vector2.ZERO,1.52,h)
		g.fx.ground_strike(p,"meteor",h)
	if w.altitude(p)>.07:
		g.aftermath.mark(p,"meteor",1.24)
		g.rites.fires.manner="soft" if neo else ""
		blaze(p,h,.88,3.35)
		g.rites.fires.manner=""
		g.mixbus.spot("impact",p,.33,.458)
	else:g.mixbus.spot("splash",p,.35,.37)
	if g.wildlife:g.wildlife.blast(p,1.76,26.,3.6,"meteor",.6)
	for u in g.units.duplicate():
		if u.ship or g.tribes.is_ally(u.team,side) or u.hp<=.0:continue
		var at=g.bodies.target_point(u)
		if at.distance_to(p)<1.76:
			g.bodies.burst(u,p,3.54,.81,.56,"firestorm")
			g.hurt(u,26.,false,(at-p).normalized(),"meteor")
	for t in towers:
		if (g.tribes.is_enemy(side,t.team) if g.shared else t.red==(side==0)) and t.p.distance_to(p)<1.81:t.timer=5.;t.clock=14.
	g.bodies.blast(p,1.26,27.,Vector2.ZERO,side,false,true,null,"meteor")
func quake(p,side=0):
	var axis=Vector2.from_angle((p-g.leader.p).angle()+PI*.5)
	var shaken={}
	for j in range(-4,5):
		var q=p+axis*j
		g.bodies.blast(q,1.29,78.,axis.orthogonal()*1.35,side,false,true,shaken,"quake")
		if w.altitude(q)<.12:continue
		# Defer the physical crack on the fixed clock so a mid-quake save
		# carries the remaining shocks, including their ground marks.
		g.add_flight({"kind":"fissure","q":q,"age":-.19-abs(j)*.16,"duration":.0})
	if g.wildlife:
		for a in g.wildlife.wolves.duplicate():
			if a.hp>.0 and a.p.distance_to(p)<5.4 and absf((a.p-p).dot(axis.orthogonal()))<2.1:
				g.wildlife.toss(a,p.direction_to(a.p)*2.6,.7)
				g.wildlife.damage(a,38.,axis.orthogonal(),"quake")
	for u in g.units.duplicate():
		if u.ship or !g.tribes.is_enemy(side,u.team) or u.hp<=.0:continue
		var at=g.bodies.target_point(u)
		if at.distance_to(p)<5.4 and absf((at-p).dot(axis.orthogonal()))<2.1:
			u.stun=3.6
			g.bodies.burst(u,p,2.52,1.16,.75,"quake")
			g.hurt(u,38.,false,axis.orthogonal(),"quake")
func fissure(q):
	if g.state!="play":return
	g.aftermath.mark(q,"quake",1.34)
	g.shake.hit("crack",q,1.,"fault")
	var neo=g.fx.kit.takes("earthquake")
	if neo:g.fx.kit.script_of("earthquake").crack(g.fx.kit,q)
	else:
		g.contact(q,"quake",Vector2.ZERO,1.43)
		g.fx.ground_strike(q,"quake")
	g.rites.fires.manner="none" if neo else ""
	blaze(q,-.22,.84,4.35)
	g.rites.fires.manner=""
