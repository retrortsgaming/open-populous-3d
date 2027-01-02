extends RefCounted

# Clothes and tools of a Spy, and the yard of the Dye House. Everything is
# made with the same small mesh kit as the builders' axes and the priests'
# wands, and shares the vertex-colour material.
const Yard=preload("res://boatyard.gd")
const PLUM=Color("5a2f6b")
const DUSK=Color("3a2148")
const PITCH=Color("2a1d20")
const TEAM=[Color("1e4996"),Color("b63620"),Color("23934a"),Color("dba02a")]

static func skin_of(c,rings,from,to,n,tone,hem=null):
	# rings are [y, radius x, radius z, push z]. Zero angle looks forward.
	for i in n:
		var a=lerpf(from,to,float(i)/n)
		var b=lerpf(from,to,float(i+1)/n)
		for j in range(1,rings.size()):
			var low=rings[j-1]
			var high=rings[j]
			var p=Vector3(sin(a)*low[1],low[0],cos(a)*low[2]+low[3])
			var q=Vector3(sin(b)*low[1],low[0],cos(b)*low[2]+low[3])
			var r=Vector3(sin(a)*high[1],high[0],cos(a)*high[2]+high[3])
			var s=Vector3(sin(b)*high[1],high[0],cos(b)*high[2]+high[3])
			var shade=tone.lightened(.035*(i%3)) if j%2 else tone
			if hem!=null and j==1:shade=hem
			c.face(p,q,r,shade)
			c.face(q,s,r,shade)

static func make(c):
	if c.meshes.has("cowl0"):return
	for team in TEAM.size():
		# A deep hood in plum with one narrow band of the wearer's own side,
		# and a scarf over nose and mouth.
		c.start("cowl"+str(team))
		var side=[[-.115,.172,.152,.0],[-.03,.142,.14,.0],[.07,.15,.162,.0],[.15,.155,.17,.0],[.21,.153,.17,.0],[.262,.146,.166,.0]]
		var gaps=[.68,.82,.88,.84,.66,.3]
		for j in range(1,side.size()):
			for i in 18:
				var corner=[]
				for k in [[j-1,i],[j-1,i+1],[j,i],[j,i+1]]:
					var ring=side[k[0]]
					var a=lerpf(gaps[k[0]],TAU-gaps[k[0]],k[1]/18.)
					corner.append(Vector3(sin(a)*ring[1],ring[0],cos(a)*ring[2]))
				var tone=PLUM.lightened(.035*(i%3)) if j%2 else PLUM
				c.face(corner[0],corner[1],corner[2],tone)
				c.face(corner[1],corner[3],corner[2],tone)
		skin_of(c,[side[5],[.315,.118,.142,-.018],[.365,.072,.094,-.044],[.392,.02,.04,-.078]],.0,TAU,18,PLUM)
		skin_of(c,[[-.06,.13,.158,.012],[.02,.134,.178,.012],[.105,.13,.184,.012]],-1.05,1.05,10,DUSK)
		var path=[]
		for j in side.size():path.append(Vector3(-sin(gaps[j])*side[j][1],side[j][0],cos(gaps[j])*side[j][2]))
		path.append(Vector3(.0,.274,.166))
		for j in range(side.size()-1,-1,-1):path.append(Vector3(sin(gaps[j])*side[j][1],side[j][0],cos(gaps[j])*side[j][2]))
		for i in range(1,path.size()):c.stick(path[i-1],path[i],.0135,TEAM[team],.0135,6)
		c.stick(Vector3(.0,.372,-.066),Vector3(.0,.29,-.205),.034,PLUM,.008,7)
		c.done("cowl"+str(team))
		# A short travelling cape with a clasp. Worn on the chest bone.
		c.start("mantle"+str(team))
		skin_of(c,[[.0,.412,.294,.026],[.05,.406,.29,.026],[.13,.388,.274,.028],[.205,.32,.236,.034],[.268,.2,.178,.042],[.315,.138,.14,.05]],.0,TAU,20,PLUM,TEAM[team])
		var rows=[[.13,.28,-.24],[-.06,.305,-.274],[-.27,.33,-.3],[-.43,.35,-.332],[-.5,.36,-.35]]
		for j in range(1,rows.size()):
			for i in 10:
				var corner=[]
				for k in [[j-1,i],[j-1,i+1],[j,i],[j,i+1]]:
					var row=rows[k[0]]
					var x=k[1]/5.-1.
					var deep=k[0]/4.
					corner.append(Vector3(x*row[1],row[0]+.04*deep*x*x,row[2]+x*x*.11+.02*deep*(k[1]%2)))
				var tone=TEAM[team] if j==4 else (PLUM.darkened(.18) if i%2 else PLUM)
				c.face(corner[0],corner[1],corner[2],tone)
				c.face(corner[1],corner[3],corner[2],tone)
		c.stick(Vector3(.0,.186,.262),Vector3(.0,.192,.296),.036,c.BIND,.027,8)
		c.stick(Vector3(.0,.192,.294),Vector3(.0,.193,.305),.017,c.JADE,.012,6)
		c.done("mantle"+str(team))
	# The pitch torch sits in the same grip as the axe it replaces.
	c.start("brand")
	c.stick(Vector3(-.2,0,0),Vector3(.5,0,0),.036,c.WOOD,.044)
	for x in [-.12,-.06,.0]:c.stick(Vector3(x,0,0),Vector3(x+.03,0,0),.045,c.DARK)
	c.stick(Vector3(.46,0,0),Vector3(.74,0,0),.082,PITCH,.112,9)
	c.stick(Vector3(.74,0,0),Vector3(.785,0,0),.106,PITCH,.05,9)
	for x in [.5,.58,.66]:c.stick(Vector3(x,0,0),Vector3(x+.026,0,0),.1+.12*(x-.5),c.LINEN,.1+.12*(x-.5),9)
	c.done("brand")

static func equip(u,c):
	# The builder's axe and pack are already on the rig.
	make(c)
	var rig=u.model.find_children("*","Skeleton3D",true,false)[0]
	var kit={}
	kit.cowl=c.socket(rig,"Head","cowl"+str(u.team),Vector3(.0,.045,.012))
	kit.mantle=c.socket(rig,"Spine1","mantle"+str(u.team),Vector3(.0,.0,.0))
	kit.wrap=null
	for item in u.model.find_children("*","MeshInstance3D",true,false):
		if item.get_meta("livery","")=="colors":kit.wrap=item
	kit.lit=.0
	kit.flame=null
	kit.axe=c.meshes.axe
	kit.brand=c.meshes.brand
	u.kit=kit

static func wear(u):
	var kit=u.get("kit")
	if !kit or !is_instance_valid(kit.cowl):return
	var hidden=u.get("coat",false)
	kit.cowl.visible=!hidden
	kit.mantle.visible=!hidden
	if is_instance_valid(kit.wrap):kit.wrap.visible=hidden
	if is_instance_valid(u.grip):u.grip.mesh=kit.axe if hidden else kit.brand

static func brand(u,g,lighting,dt):
	var kit=u.kit
	if !is_instance_valid(u.grip):return
	var working=!u.get("act",{}).is_empty() and u.index>=u.route.size()
	if working and u.get("coat",false):u.grip.mesh=kit.brand
	elif u.get("coat",false):u.grip.mesh=kit.axe
	kit.lit=move_toward(kit.lit,1. if lighting else .0,dt*(2.4 if lighting else 1.3))
	if kit.lit<=.001:
		if is_instance_valid(kit.flame):kit.flame.visible=false
		return
	if !is_instance_valid(kit.flame):
		kit.flame=g.fx.flame(u.grip,Color("ff9b3d"),.5,.72,1.5)
		kit.flame.position=Vector3(.84,.1,.0)
	kit.flame.visible=true
	var beat=.88+.12*sin(g.elapsed*17.+u.id)
	kit.flame.scale=Vector3(.82*beat,1.2*kit.lit,1.)

# ---- the Dye House yard -------------------------------------------------

# models/dye_yard.glb, in the hut's own metres: two racks of driftwood posts,
# three vats, a few jars ("yard", one draw), six cloths ("linenA", "linenB") and
# the dye itself ("bath"). The same pieces lie in it one by one as well, they are
# only needed when the house falls.
const FALLING=["rackA","rackB","linenA","linenB","vat0","vat1","vat2","bath0","bath1","bath2","jars"]

static func warm(g,c):
	if c.meshes.has("dye_yard"):return
	var kit=Yard.pieces_of(g,"dye_yard")
	if kit.is_empty():return
	var paint=Yard.paint(g,"dye_yard",kit.map_yard,false)[0]
	var linen=ShaderMaterial.new()
	linen.shader=preload("res://dye_cloth.gdshader")
	linen.set_shader_parameter("map",kit.map_linenA)
	g.mats.dye_linen=linen
	var bath=ShaderMaterial.new()
	bath.shader=preload("res://dye_bath.gdshader")
	g.mats.dye_bath=bath
	c.meshes.dye_yard=kit.yard
	c.meshes.dye_bath=kit.bath
	for key in FALLING:c.meshes["dye_"+key]=kit[key]
	for key in kit:
		if !key.begins_with("map_"):kit[key].set_meta("paint",linen if key.begins_with("linen") else (bath if key.begins_with("bath") else paint))

static func piece(parent,c,key):
	var o=c.spawn(parent,key)
	o.material_override=o.mesh.get_meta("paint")
	return o

static func yard(parent,c,_team):
	var yard0=piece(parent,c,"dye_yard")
	for key in ["dye_linenA","dye_linenB"]:piece(yard0,c,key).extra_cull_margin=.2
	piece(yard0,c,"dye_bath").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return yard0

# The hut breaks into its own timber. What stands around it goes over with it:
# the racks fall outward with their cloth, the vats are shoved and rock back.
# Only a picture, nothing here is asked by the match.
static func topple(g,c,addon,p):
	if !is_instance_valid(addon) or !c.meshes.has("dye_rackA"):return
	var from=addon.global_transform
	addon.visible=false
	if g.sight and g.sight.fraction(addon.get_parent())>.5:return
	var root=Node3D.new()
	g.board.add_child(root)
	root.transform=g.board.global_transform.affine_inverse()*from
	var up=(from.basis.inverse()*g.world.up(p)).normalized()
	var all=[]
	for row in [["rackA",["linenA"],Vector3(-1.06,.0,.0),Vector3.LEFT,1.49,.62],["rackB",["linenB"],Vector3(-.1,.0,-.99),Vector3.FORWARD,1.46,.78],
			["vat0",["bath0"],Vector3(1.05,.0,.72),Vector3(.8,.0,.6),.20,.34],["vat1",["bath1"],Vector3(1.29,.0,.03),Vector3.RIGHT,.16,.28],
			["vat2",["bath2"],Vector3(1.08,.0,-.60),Vector3(.85,.0,-.5),.24,.38],["jars",[],Vector3(-.75,.0,.95),Vector3(-.4,.0,.9),.10,.25]]:
		var pivot=Node3D.new()
		root.add_child(pivot)
		pivot.position=row[2]
		for key in [row[0]]+row[1]:
			var o=piece(pivot,c,"dye_"+key)
			o.position=-row[2]
			all.append(o)
		var axis=up.cross(row[3]).normalized()
		var heavy=row[4]<1.
		var lean=func(a):pivot.transform.basis=Basis(axis,a)
		var fall=root.create_tween()
		if heavy:
			# Shoved, up on its edge, and back with a knock.
			fall.tween_method(lean,.0,row[4],row[5]*.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			fall.tween_method(lean,row[4],.0,row[5]*.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			fall.tween_method(lean,.0,row[4]*.25,row[5]*.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			fall.tween_method(lean,row[4]*.25,.0,row[5]*.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		else:
			fall.tween_interval(.12)
			fall.tween_method(lean,.0,row[4],row[5]).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			fall.tween_method(lean,row[4],row[4]-.10,.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			fall.tween_method(lean,row[4]-.10,row[4],.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var rest=root.create_tween()
	rest.tween_interval(3.1)
	rest.tween_method(func(t):
		root.transform=g.board.global_transform.affine_inverse()*from.translated(-g.world.up(p)*.42*t*t)
		for o in all:o.transparency=smoothstep(.25,1.,t),.0,1.,1.7)
	rest.tween_callback(root.queue_free)
	return root
