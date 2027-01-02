extends RefCounted
# "It's snowing". The last good evening. Doors, a road, the light between
# the trunks; then something pale falls, and it comes from the mountain. The last
# picture is his brother on the road, and what he asks of us.
const S=preload("res://stagecraft.gd")
const B=preload("res://stagecraft_b.gd")
const K=preload("res://broll.gd")
const M=preload("res://stage_m10.gd")
const STILLS=[1.,5.,7.5,10.5,13.,16.,18.,21.,24.,26.,29.,32.]

# Flakes and embers with a body of their own. The lens takes the depth of what it
# sees, and a see-through speck has none: before a far sky each one was blown up
# into a soft ball. These are drawn like any other thing, so they stay small and
# sharp, and they grow from nothing and shrink to nothing instead of fading.
static var flake:Shader
static var ember:Shader
static func solid(m:ShaderMaterial,hot:bool)->ShaderMaterial:
	var made=ember if hot else flake
	if made==null:
		made=Shader.new()
		var code=m.shader.code
		if hot:
			code=code.replace("render_mode unshaded,blend_add,cull_disabled,depth_draw_never;","render_mode unshaded,cull_disabled,shadows_disabled;")
			code=code.replace("(1.-life*.6);","smoothstep(.0,.05,life)*(1.-smoothstep(.15,.95,life));")
			code=code.replace("*exp(-r*r*4.)*(1.-smoothstep(.8,1.,r))*on*blink*3.*gain;","*blink*3.*gain;")
			code=code.replace("	ALPHA=1.;","	if(r>.9)discard;")
			ember=made
		else:
			code=code.replace("depth_draw_never,","")
			code=code.replace("float s=.009+.012*d.x;","float s=(.015+.019*d.x)*smoothstep(0.,.08,life)*(1.-smoothstep(.93,1.,life))*smoothstep(2.2,4.,far);")
			code=code.replace("	ALPHA=(1.-smoothstep(.45,1.,r))*show*.8;","	if(r>.85||show<.01)discard;")
			flake=made
		made.code=code
	m.shader=made
	return m

static func run(c):
	B.warm(c)
	# Built now, behind the black, and not on the cut that needs them.
	solid(B.ash(c,c.g.BASE,1,.1,.0),false)
	solid(S.sparks(c,c.g.BASE,1,.1,.1),true).set_shader_parameter("size",.0)
	B.poses(c)
	var g=c.g
	var w=c.w
	var vent:Vector2=w.VENT
	var home:Vector2=g.BASE
	var ahead=K.bear(c,home,vent)
	# Nothing green on the rim of a crater that is about to open.
	c.clear(vent,3.5)
	c.light("gold",0,{"sunset":.62,"dry":.06,"exposure":.95})
	c.music("m_open_soft",.6,1.)
	c.fill(.6)
	no_yard_flags(c)
	var smoke=S.smoke(c,vent,11.,2.8,.75)
	# 1. Up from the grass: roofs, doors, an evening like any other.
	M.after(c,.9,func():c.say("o10_1"))
	# Sharp on the near round house: the narrator speaks of the doors. The first
	# palms before the glass stay soft.
	M.after(c,.03,func():c.focus(K.go(c,home,Vector2(0,1),5.2),0,.0))
	# From the side where both lookouts stand behind the houses, not before them.
	await K.rock_reveal(c,home,{"kind":"shrub","yaw":.0,"d":12.5,"h":4.6,"secs":5.6,"rise":.02})
	# 2. Two men on the pale road, one of them talking. Everybody they pass has a door.
	var road=M.road(c,K.go(c,home,-ahead,3.),6.,13.)
	var dir:Vector2=road.dir
	S.Ground.green(c,[[road.a,road.b,1.3]])
	B.hold(c,road.a.lerp(road.b,.5),6.)
	var side=K.left(dir)
	# The lens stands on the side with the lower land behind the two.
	var mid:Vector2=road.a.lerp(road.b,.5)
	var flip=K.skyline(c,mid,1.4,side,3.,26.,.4)<K.skyline(c,mid,1.4,-side,3.,26.,.4)
	var look=side if flip else -side
	var tam=c.actor("younger",0,road.a,{"face":dir})
	var joss=c.actor("brother",0,M.off(c,road.a,side,.3,dir,-.42),{"face":dir})
	var folk=[]
	for i in 3:
		var q=M.off(c,K.go(c,road.a,dir,[2.4,3.1,5.2][i]),look,[1.5,1.7,1.3][i])
		folk.append(c.actor(["mother","child","elder"][i],0,q,{"face":-look,"pose":["hips","stand","fold"][i]}))
	c.look(joss,tam)
	c.look(folk,tam)
	c.walk(tam,road.b,false,.62)
	c.walk(joss,M.off(c,road.b,side,.3,dir,-.42),false,.575)
	M.after(c,1.6,func():c.pose(tam,"wave",.6))
	M.after(c,2.6,func():c.pose(folk[0],"wave",.6))
	M.after(c,3.6,func():c.pose(tam,"stand",.7))
	var a=M.line(c,M.off(c,K.go(c,road.a,dir,-1.2),look,-8.),2.9,K.go(c,road.a,dir,1.2),.45,{"fov":34})
	var b=M.line(c,M.off(c,K.go(c,road.a,dir,3.4),look,-8.2),3.5,K.go(c,road.a,dir,4.),.5,{"fov":34})
	K.foreground(c,"shrub",.9,{"shot":b,"dist":2.6,"angle":.4,"tall":1.3})
	S.stars(c)
	c.focus(tam,0,.02)
	await c.cam(a,b,5.,"linear")
	# 3. Evening sun between the trunks, and something pale begins to fall through it.
	M.show([tam,joss]+folk,false)
	await K.forest_light(c,{"near":home,"light":"","fall":"snow","n":170,"secs":3.4,"seed":1})
	# 4. She has never seen it before. High up over the meadow, and the gold goes grey.
	var field:Vector2=K.free_sky(c,K.go(c,home,ahead,4.),15.,3.)
	var turned:float=M.clear_yaw(c,field,10.,3.,c.behind(ahead),.35,.5)
	ahead=-Vector2(sin(turned),cos(turned))
	S.Ground.green(c,[[field,field,2.2]])
	B.hold(c,field,8.)
	# The air is full of it, over the meadow and right before the lens.
	for q in [[field,3500,9.],[K.go(c,field,-ahead,5.),200,5.]]:
		var flakes=solid(B.ash(c,q[0],q[1],q[2],1.),false)
		flakes.set_shader_parameter("tint",Color(.95,.93,.92))
		flakes.set_shader_parameter("high",6.)
	# The mountain is too far off to darken this sky: a lid of cloud does it, half
	# drawn on the cut and shut when she calls. A lid only, without its rain.
	dry(c)
	c.light("ash",0,{"night":.16,"sunset":.50,"vent":.2,"dry":.2,"rain":.42,"exposure":.95})
	c.light("ash",2.5,{"night":.28,"sunset":.42,"vent":.3,"dry":.2,"rain":.78,"exposure":.95})
	# In red: in her pale shirt she was one more flake.
	var pim=c.actor("child",0,M.off(c,field,K.left(ahead),-2.4,ahead,-.7),B.PIM.merged({"face":ahead,"cloth":Color(.50,.06,.04)},true))
	M.set_at(c,tam,M.off(c,field,K.left(ahead),3.1,ahead,2.5),field)
	M.set_at(c,joss,M.off(c,field,K.left(ahead),3.5,ahead,3.1),field)
	c.follow(pim,[M.off(c,field,K.left(ahead),-.4,ahead,.2),M.off(c,field,K.left(ahead),.5,ahead,-.2),M.off(c,field,K.left(ahead),.05,ahead,-.45)],true)
	M.after(c,2.6,func():
		c.pose(pim,"cheer",.6)
		c.look([tam,joss],w.spot(vent,3.)))
	M.after(c,.7,func():c.say("o10_2"))
	S.stars(c)
	# The men stand farther up: the lens keeps its distance from the tallest, and with
	# them in front she was a speck.
	c.walk(tam,M.off(c,field,K.left(ahead),2.,ahead,2.2),false,.5)
	c.focus(null,0,.03)
	await c.cam(M.line(c,M.off(c,field,K.left(ahead),.4,ahead,-6.2),1.8,field,.5,{"fov":35,"side":.3}),M.line(c,M.off(c,field,K.left(ahead),1.1,ahead,-6.2),2.4,K.go(c,field,ahead,.2),.45,{"fov":36,"side":.12}),4.8,"soft")
	ahead=K.bear(c,home,vent)
	# 5. His voice is easy. The lens has already gone past him.
	M.show([tam,joss,pim],false)
	var back:float=K.stand(c,vent,17.,2.4,c.behind(ahead))
	var out=Vector2(sin(back),cos(back))
	var fall=solid(B.ash(c,K.go(c,vent,out,12.),1500,8.,1.),false)
	fall.set_shader_parameter("high",6.)
	c.light("ash",6.,{"night":.34,"sunset":.66,"vent":1.,"dry":.3,"exposure":.95})
	# Soot, not mist: dark against the red, and wide where the wind has it.
	smoke.set_shader_parameter("tint",Vector3(.13,.11,.12))
	smoke.set_shader_parameter("wide",5.)
	S.ramp(c,smoke,"dens",.75,1.2,3.)
	# The crater's own embers are made for the view of the battle. Before this lens
	# they are glowing balls as big as a palm's crown: fine sparks take their place.
	var balls=g.climate.ash
	if is_instance_valid(balls):
		c.hidden_units.append([balls,balls.visible])
		balls.visible=false
	solid(S.sparks(c,vent,700,8.,1.6),true).set_shader_parameter("size",.9)
	c.glow(vent,3.,Color("ff5a20"),1.4,9.,4.)
	c.music("m_open_dread",.6,1.2)
	M.after(c,.5,func():c.say("o10_3"))
	var from=M.line(c,K.go(c,vent,out,18.),1.5,K.go(c,vent,out,3.),1.9,{"fov":38})
	K.foreground(c,"",-.8,{"shot":from,"dist":3.2,"angle":.60,"tall":2.4})
	c.focus(null,0,.06)
	await c.cam(from,M.line(c,M.off(c,vent,K.left(out),3.5,out,12.),5.4,vent,1.7,{"fov":36}),5.,"soft")
	# 6. The same road, the first grey on it, and his brother already walking: come on.
	fall.set_shader_parameter("grown",.0)
	c.light("ash",0,{"night":.12,"sunset":.62,"vent":.25,"dry":.2,"rain":.3,"exposure":.88})
	c.fill(.6)
	var to_doors:Vector2=dir if K.gap(c,road.b,home)<K.gap(c,road.a,home) else -dir
	var start:Vector2=road.a if to_doors==dir else road.b
	var left=K.left(to_doors)
	var grey=solid(B.ash(c,K.go(c,start,to_doors,3.),900,8.),false)
	grey.set_shader_parameter("high",5.)
	# Side by side: with him farther off behind the crest he looked like a child.
	M.set_at(c,tam,K.go(c,start,to_doors,.2),to_doors)
	M.set_at(c,joss,M.off(c,start,left,-.45,to_doors,-.1),to_doors)
	c.face(tam,joss,true)
	c.look(tam,joss)
	c.look(joss,tam)
	S.stars(c)
	c.task("v10n")
	M.after(c,.5,func():c.pose(tam,"wave",.5))
	M.after(c,2.2,func():
		c.pose(tam,"stand",.6)
		c.look(tam)
		c.walk(tam,K.go(c,start,to_doors,4.7),false,.7))
	M.after(c,3.1,func():c.walk(joss,M.off(c,start,left,-.45,to_doors,4.3),false,.72))
	var yaw:float=M.clear_yaw(c,K.go(c,start,to_doors,1.5),10.,2.6,c.behind(to_doors),.6)
	var back1=Vector2(sin(yaw),cos(yaw))
	# Nothing between us and the two on the road, and open sky for the words.
	for x in [2.5,5.5,8.5]:S.clear(c,K.go(c,start,back1,x),2.3,false)
	c.focus(null,0,.03)
	await c.cam(M.line(c,K.go(c,start,back1,7.6),2.3,K.go(c,start,to_doors,1.4),.8,{"fov":35}),M.line(c,M.off(c,start,K.left(back1),1.8,back1,9.2),4.,K.go(c,start,to_doors,3.4),1.,{"fov":36}),8.,"soft")

# No flag and no pole beside a grown house (annex in craft.gd) as long as the scene
# lasts. The wall and its posts stay.
static func no_yard_flags(c):
	var was=[]
	for v in c.g.village.visuals.values():
		var o=v.get("addon")
		if !is_instance_valid(o) or !(o is MeshInstance3D) or !(o.mesh is ArrayMesh):continue
		var made=ArrayMesh.new()
		for i in o.mesh.get_surface_count():
			var arr=o.mesh.surface_get_arrays(i)
			var at:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var idx=arr[Mesh.ARRAY_INDEX]
			if idx==null or idx.is_empty():idx=PackedInt32Array(range(at.size()))
			var kept=PackedInt32Array()
			for k in range(0,idx.size(),3):
				if maxf(at[idx[k]].y,maxf(at[idx[k+1]].y,at[idx[k+2]].y))>.72:continue
				kept.append_array([idx[k],idx[k+1],idx[k+2]])
			if kept.is_empty():continue
			arr[Mesh.ARRAY_INDEX]=kept
			made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
			made.surface_set_material(made.get_surface_count()-1,o.mesh.surface_get_material(i))
		was.append([o,o.mesh])
		o.mesh=made
		if o.has_node("Flag"):o.get_node("Flag").visible=false
	if OS.get_cmdline_user_args().has("--test-run"):print("STAGE flags taken down ",was.size())
	S.node(c,Transform3D.IDENTITY).tree_exiting.connect(func():
		for q in was:
			if is_instance_valid(q[0]):
				q[0].mesh=q[1]
				if q[0].has_node("Flag"):q[0].get_node("Flag").visible=true)

# No drop falls and no rain is heard until the scene is over.
static func dry(c):
	var rain=c.g.climate.rain
	if !is_instance_valid(rain):return
	var was:int=rain.multimesh.visible_instance_count
	rain.multimesh.visible_instance_count=0
	var keep=S.node(c,Transform3D.IDENTITY)
	keep.tree_exiting.connect(func():
		if is_instance_valid(rain):rain.multimesh.visible_instance_count=was)
	S.drive(c,keep,func():
		if c.g.mixbus and c.on_stage():c.g.mixbus.scene_world=.0)
