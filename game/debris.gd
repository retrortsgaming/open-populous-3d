extends Node3D
const Maker=preload("res://cut.gd")
const Piece=preload("res://shard.gd")
const LIMIT=174
const DETAIL_LIMIT=112
const SPARK_LIMIT=94
const Kit=preload("res://ruin_kit.gd")
const MIST_LIMIT=98
const GUNWALE=.172
const CANVAS=.647
const SHADE={"arch":.302,"thatch":.585,"deck":.194,"stem":.014,"log":.09,"rib":.13,"plate":.31,"panel":.29,"shingle":.51,"petal":.78,"palm":.82}
const HUES={"arch":["a58562","b28a63","b18155"],"deck":["814824","905331","773a20","6f3a24"],"stem":["391f16","302116","291a13","412717"],"log":["66432a","724c32","76492e","99744a"],"rib":["925632","a26939","95683e"],"plate":["b09979","907856","987853"],"panel":["b3976f","be9a6d","89633d"],"shingle":["a67940","b69555","906135","917040"],"petal":["3d461a","4b5019","35401f","44451b"],"palm":["3d4c16","61611e","515922","716423"]}
var felling=preload("res://felling.gd").new()
var g
var w
var rng=RandomNumberGenerator.new()
var batches={}
var bodies=[]
var details=[]
var extra=false
var allowance=0
var sparks=[]
var fires=[]
var glow:MultiMesh
var cuts={}
var mist=[]
var veils:MultiMesh
var finish=ShaderMaterial.new()
var near_finish=ShaderMaterial.new()
var near_batches={}
var counts={"bits":0,"max_bits":0,"sparks":0,"plumes":0,"made":0,"settled":0,"wet":0,"hits":0,"impact":0,"max":0,"spared":0}
var centre:Vector3
var base:Basis
var kick:Vector3
var scale0:float
var palette:int
var palmwood=false
var dirty=false
var component=0
var failure=null
var sound_budget=.0
var last_patches:Array[Vector2i]=[]
func _init(game):
	g=game
	w=g.world
	if w.has_signal("changed_land"):w.changed_land.connect(land_done)
	rng.seed=g.map_seed+42791
	setup()
func land_done(area:Rect2i):
	# A final change no longer appears in World.edits. Remember the
	# patch until this fixed step has tested every resting piece.
	if !bodies.is_empty() or !details.is_empty():last_patches.append(area.get_center())

func group(mesh:Mesh,mat:Material,n:int,shadow:bool):
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=true
	mm.mesh=mesh
	mm.instance_count=n
	mm.visible_instance_count=0
	var obj=MultiMeshInstance3D.new()
	obj.multimesh=mm
	obj.material_override=mat
	obj.custom_aabb=AABB(Vector3(-52,-52,-52),Vector3.ONE*104)
	if !shadow:obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(obj)
	return mm
func setup():
	var cutter=Maker.new()
	finish.shader=preload("res://shard.gdshader")
	near_finish.shader=preload("res://shard_near.gdshader")
	for kind in SHADE:
		var mesh=cutter.make(kind)
		var mm=group(mesh,finish,LIMIT+DETAIL_LIMIT,true)
		batches[kind]={"mm":mm,"used":0}
		near_batches[kind]={"mm":group(mesh,near_finish,LIMIT+DETAIL_LIMIT,false),"used":0}
		cuts[kind]=PackedVector3Array(cutter.hull)
	var sheet=QuadMesh.new()
	sheet.size=Vector2.ONE
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://puff.gdshader")
	veils=group(sheet,mat,MIST_LIMIT,false)
	var coal=ShaderMaterial.new()
	coal.shader=preload("res://flying_coal.gdshader")
	glow=group(sheet,coal,SPARK_LIMIT,false)
	felling.prime(self)

func mote(pos:Vector3,velocity:Vector3,normal:Vector3,radius:float,tone:Color,alpha:float,span:float,water:bool):
	if mist.size()>=MIST_LIMIT:return
	mist.append({"p":pos,"prev":pos,"v":velocity,"n":normal,"radius":radius,"c":tone,"alpha":alpha,"span":span,"age":.0,"spin":rng.randf_range(.0,TAU),"water":water,"cover":failure})
	dirty=true
func spray(p,amount=1.,screened=.0):
	var origin=w.spot(p,.029+g.water.level(p,g.elapsed))
	var axis=w.frame(p)
	var day=1.-g.climate.state.x*.71
	var tone=Color("c4e6f4").srgb_to_linear()*day
	tone.a=1.
	for j in 6:
		var a=axis.rotated(axis.y,j*1.04+rng.randf_range(-.41,.4))
		var v=(a.x*rng.randf_range(.51,1.24)+a.y*rng.randf_range(.77,2.38))*amount
		mote(origin+a.x*(.061*amount),v,a.y,rng.randf_range(.21,.56)*amount,tone,.69*(1.-clampf(screened,.0,1.)*.86),.34+.21*rng.randf(),true)
func dust(p,amount=1.,leaves=false,floor0=.0,remaining=1):
	var origin=w.spot(p,.046+floor0)
	var axis=w.frame(p)
	var day=1.-g.climate.state.x*.79
	var tone=Color("9d8b63" if leaves else "c3a47d").srgb_to_linear().lerp(Color("aec1cf").srgb_to_linear(),g.climate.state.z)
	tone*=day
	tone.a=1.
	var count=9
	if leaves:
		count=clampi((MIST_LIMIT-22-mist.size())/remaining,1,5)
		if mist.size()>=48:count=mini(count,2)
	elif mist.size()>MIST_LIMIT-22:count=4
	for j in count:
		var a=axis.rotated(axis.y,j*2.39+rng.randf_range(-.34,.34))
		var v=(a.x*rng.randf_range(.77,2.26)+a.y*rng.randf_range(.19,1.33))*amount
		var point=origin+(a.x*rng.randf_range(.01,.49)+a.y*rng.randf_range(.03,.31))*amount
		var duration=rng.randf_range(.84,1.76)
		mote(point,v,a.y,rng.randf_range(.85,1.83)*amount,tone,.48 if leaves else .61,duration,false)
func collapse(p,kind,scale1,angle,velocity,side,profile):
	var stamp:int=Time.get_ticks_usec() if g.combat.profile_enabled else 0
	var previous=rng.state
	rng.seed=profile.seed
	# Profiles are shared with the intact shell even when it registers
	# later in the same fixed tick. Never write into a settlement record.
	failure=profile
	var plain=kind in ["mooring","tidestone","shrine","totem","stone","statue","spire"]
	profile.clock=.0
	profile.doused=profile.wave or plain or w.altitude(p)<-.012
	profile.ignited=profile.heat and !profile.doused
	profile.source=hash(Vector2i((p*3.).round()))%134217709
	profile.up=w.up(p)
	profile.origin=w.spot(p)
	profile.scale0=clampf(scale1,.04,2.62)
	profile.struck=false
	profile.bedded=false
	profile.loud=scale1>.5
	profile.plumes=9
	profile.leaves=0
	profile.light=.0
	var first=bodies.size()
	var first_trim=details.size()
	fracture(p,kind,scale1,angle,velocity,side)
	felling.queue(profile,bodies.slice(first),details.slice(first_trim),kick,side)
	if !profile.doused and fires.size()<24:fires.append(profile)
	extra=false
	failure=null
	rng.state=previous
	if stamp:g._sim_bucket("d_break",stamp)

func splinters(kind):
	var free=DETAIL_LIMIT-details.size()
	if free<5 or !failure:return
	# Keep space for another large fall when the wave reaches the next
	# row of houses. At most 112 smaller solids can ever be live.
	allowance=mini(free,58 if free>=72 else 42 if free>=50 else 23 if free>=28 else 12)
	if scale0<.72:allowance=mini(allowance,maxi(3,floori(53.*scale0)))
	extra=true
	Kit.dress(self,kind)
	extra=false

func fracture(p,kind,scale1=1.,angle=.0,velocity=Vector2.ZERO,side=0,remaining=1,orientation=null,cover=.0):
	var tree=kind in ["tree","oak"]
	var water=kind in ["skiff","airship","balloon","boat","air"]
	var key=hash(Vector2i((p*3.).round()))
	var source=key%134217709
	# A Quick lodge takes shape from the ground up. A newly placed base
	# has a much smaller silhouette than a standing dwelling.
	var small=kind in ["house","lodge"] and scale1<.76
	var amount=lerpf(.24,1.,smoothstep(.0,.76,scale1)) if small else 1.
	if tree:g.mixbus.spot("timber",p,.38,.54,source)
	elif !water:
		if g.mixbus.has_method("breaking"):g.mixbus.breaking(p,kind,scale1,source,.57*amount)
		else:g.mixbus.spot("collapse",p,.57*amount,.53,source)
	scale0=clampf(scale1,.04 if small else .13,2.62)
	palette=side
	palmwood=kind=="tree"
	base=orientation if orientation!=null else w.frame(p).rotated(w.up(p),angle)
	centre=w.spot(p,.056*minf(1.,scale0/.61) if small else .056)
	var axis=w.frame(p)
	kick=(axis.x*velocity.x+axis.z*velocity.y).limit_length(3.84)
	if w.altitude(p)<-.012:
		if !water:spray(p,minf(scale0,1.56))
	elif failure and failure.wave:
		spray(p,clampf(scale0*.62,.43*amount,1.23))
		dust(p,clampf(scale0*.33,.18*amount,.61),false,.0,remaining)
	else:dust(p,clampf(scale0*(.73 if tree else 1.),.29*amount,1.56),tree,.0,remaining)
	if bodies.size()>=LIMIT or (tree and bodies.size()>LIMIT-32):
		counts.spared+=1
		return
	component=0
	if tree:
		# Incoming waves can touch many small groups on successive ticks.
		# Save room for structures near the trailing edge of the surge.
		var live=bodies.size()
		var share=clampi((LIMIT-34-live)/remaining,2,10)
		var fresh=10 if live<76 else 5 if live<100 else 3 if live<120 else 2
		timber(kind=="oak",mini(share,fresh))
	elif kind in ["tower","watch","lookout","lantern","beacon"]:tower()
	elif kind in ["stockade","frame","fence"]:structure()
	elif water:
		var first=bodies.size()
		wreck(kind in ["airship","balloon","air"])
		if cover>.001:
			var shade={"cover":clampf(cover,.0,1.)}
			for i in range(first,bodies.size()):bodies[i].cutaway=shade
	elif kind in ["spire","stone","shrine","totem","statue","mooring","tidestone","gate","gatehouse"]:Kit.masonry(self,kind,false)
	else:house(kind in ["hall","hearth","longhouse"])
	if failure:
		splinters(kind)
		loose_sound(failure,p,"crack")
	elif g.mixbus.has_method("follow") and scale0>.61:g.mixbus.spot("splinter",p,.29,.45,source)
	dirty=true

func pick(kind):
	var hues=HUES[kind]
	var c=Color(hues[rng.randi_range(0,hues.size()-1)]).srgb_to_linear()
	if kind=="stem" and palmwood:c=Color(["5a321f","61361e","50291a","653921"][component%4]).srgb_to_linear()
	if kind=="shingle" and palette==1:c=Color("ba925e").srgb_to_linear()
	return c
func part(kind:String,at:Vector3,size1:Vector3,turn:Basis,push:float,stock=.0):
	if (extra and allowance<=0) or (!extra and bodies.size()>=LIMIT):return
	component+=1
	var dims=size1*scale0
	var relative=base*at*scale0
	var outward=(base*Vector3(at.x,.0,at.z)).normalized()
	if outward.length_squared()<.2:outward=base.x.rotated(base.y,rng.randf_range(.0,TAU))
	var launch=rng.randf_range(.63,1.29)*push
	var v=kick+outward*launch+base.y*(rng.randf_range(.36,1.26)*launch+.38)
	var spin=(base.y.cross(outward)*rng.randf_range(2.5,6.1)+base.y*rng.randf_range(-4.4,4.4)+outward*rng.randf_range(-3.9,3.8))*clampf(.42*push,.62,1.44)
	var light=kind=="shingle"
	var foot=kind=="plate"
	if failure:
		var weight=.49 if foot else 1.13 if light else .85
		var m=failure
		var height=clampf(relative.dot(base.y)*(.31 if m.tall else .91),.0,1.)
		var drive=kick*weight*(.81+.22*height)
		var rise=base.y*v.dot(base.y)
		var spread=(v-kick-rise)*m.scatter
		if m.wind:
			spread+=base.y.cross(outward)*weight*(.43+.58*height)*signf(m.twist)
		elif m.heat and !m.shock:
			spread-=outward*height*.62
		var side=m.dir*(.079+.32*height)*weight
		if m.wave:side*=1.33
		if m.quake and foot:rise+=base.y*.84
		if m.wind and light:rise+=base.y*.61
		v=drive+side+spread+rise*m.lift
		spin*=clampf(weight*(1.17 if m.shock or m.wind else .84),.55,1.38)
		spin+=m.axis*(.14+height*1.41)
		if scale0<.76 and m.kind in ["house","lodge"]:
			v*=lerpf(.18,1.,sqrt(scale0/.76))
	var o=Piece.new()
	var band=SHADE[kind]
	if kind=="shingle" and palette==1:band=.549
	if kind=="panel" and component%3==0:band=.379 if palette==1 else .357
	var tint=pick(kind)
	if failure:
		if failure.wave:tint*=Color(.77,.83,.88)
		elif failure.heat:tint=tint.lerp(Color(.045,.024,.016),rng.randf_range(.16,.42))
	if stock>.0:
		band=stock
		if stock==.302:tint=Color(["b7a982","ab9e85","d0bf9a","9a9682"][component%4]).srgb_to_linear()
		if stock==.443:tint=Color(["996632","b78545","b17432","c89958"][component%4]).srgb_to_linear()
		if stock<.19 and kind=="arch":tint=Color("805334").srgb_to_linear()
		if stock==GUNWALE:tint=Color("63391e" if component%2 else "422519").srgb_to_linear()
		if stock==CANVAS:tint=Color("c53617" if palette==1 else "235cb8").srgb_to_linear()
		if stock==CANVAS and palette>1:
			var dye=g.tribes.BANNER[palette]
			tint=Color(dye.x,dye.y,dye.z)
	o.setup(kind,dims,cuts[kind],Transform3D(base*turn,centre+relative),v,spin,tint,rng.randf(),band)
	o.cutaway=failure
	o.life=rng.randf_range(3.6,5.6) if kind not in ["petal","palm"] else rng.randf_range(2.34,3.89)
	if failure and scale0<.76 and failure.kind in ["house","lodge"]:
		o.life*=lerpf(.37,1.,smoothstep(.0,.76,scale0))
	if kind=="stem" and size1.y<.53:o.life=lerpf(2.84,4.16,clampf((o.life-3.6)*.5,.0,1.))
	# A weaker fastener, higher roof or near-side impact changes when
	# this part lets go. Ground shocks release the footings first.
	if failure:
		var height0=3.64 if failure.tall else maxf(.04,scale0*1.18)
		var climb=clampf(relative.dot(base.y)/height0,.0,1.)
		var downwind=outward.dot(failure.dir)*.5+.5
		var split=.092+.231*climb+.167*downwind+.168*o.anchor
		if failure.shock:split=.061+.233*(1.-climb)+.128*downwind+.111*o.anchor
		elif failure.wind:split=.091+.289*(1.-climb)+.147*o.anchor+.051*downwind
		elif failure.heat:split=.084+.24*(1.-climb)+.179*downwind+.104*o.anchor
		if foot:split=minf(.164,split*.4)
		if extra:split+=rng.randf_range(-.055,.091)
		split=clampf(split,.024,.715)
		o.release=failure.life*split
		o.reveal=split
		o.origin_pose=Transform3D(o.rotation,o.centre)
		if kind in ["rib","log","deck","shingle"] or (kind=="arch" and band<.19):
			o.warmth=(.43+.51*o.anchor) if light else (.336+.436*o.anchor)
		if kind=="shingle":
			o.elasticity=.101
			o.skin="thatch"
			o.vertices=cuts.thatch
		if kind=="panel":o.elasticity=.127
		if kind=="plate":o.elasticity=.186
	if extra:
		o.detail=true
		o.life=rng.randf_range(2.31,4.16)
		o.spin*=rng.randf_range(1.05,1.42)
		details.append(o)
		counts.bits+=1
		counts.max_bits=maxi(counts.max_bits,details.size())
		allowance-=1
	else:
		bodies.append(o)
		counts.made+=1
		counts.max=maxi(counts.max,bodies.size())

func branches(p:Vector2,origin:Vector3,oak:bool,velocity:Vector2,size0:float,source:int,snap=false):
	# A glancing impact shakes twigs and leaves loose from the current
	# crown position. Reserve space for any structures behind this tree.
	if bodies.size()>LIMIT-35:return
	var previous_seed=rng.state
	rng.state=source
	base=w.frame(p).rotated(w.up(p),rng.randf_range(.0,TAU))
	var plane=w.frame(p)
	centre=origin
	kick=(plane.x*velocity.x+plane.z*velocity.y).limit_length(2.6)
	scale0=clampf(size0,.19,1.7)
	component=0
	palette=0
	palmwood=!oak
	var turns=Basis(Vector3.RIGHT,rng.randf_range(-1.3,1.3))
	part("stem",Vector3(.0,.0,-.061),Vector3(.063,.50,.058) if snap else Vector3(.052,.302,.044),turns,.74 if snap else .48)
	part("petal" if oak else "palm",Vector3(.11,.076,.065),Vector3(.37,.21,.23) if oak else Vector3(.129,.472,.261),turns*Basis(Vector3.BACK,1.27),.72)
	if bodies.size()<71 and (snap or rng.randf()<.31):
		part("petal" if oak else "palm",Vector3(-.14,.033,.1),Vector3(.226,.167,.229) if oak else Vector3(.111,.353,.152),turns*Basis(Vector3.BACK,-1.23),.83)
	rng.state=previous_seed
	dirty=true
func timber(oak,budget):
	# A jointed trunk, spreading limbs and thicker palm fronds. Each one
	# has a closed broken end and falls with its own mass and angular rate.
	var lower=Basis(Vector3.RIGHT,-.293 if oak else -.264)
	var upper=Basis(Vector3.RIGHT,.469 if oak else .361)
	if budget<4:
		part("stem",Vector3(.0,.579,-.069),Vector3(.155,1.23,.139),Basis(Vector3.RIGHT,-.081),.83)
	else:
		part("stem",Vector3(.0,.31,-.069),Vector3(.181 if oak else .187,.71,.167),lower,.61)
		part("stem",Vector3(.0,.91,-.071),Vector3(.122,.66,.109),upper,1.02)
	var count=mini(4 if oak else 5,budget-component)
	var arms=budget-component-count
	for i in count:
		var yaw=Basis(Vector3.UP,TAU*i/count+.104*sin(i*3.86))
		if oak:
			var tilt=-1.07+.22*sin(i*1.9)
			if i<arms:part("stem",yaw*Vector3(.211,1.11,.024),Vector3(.083,.54+.13*sin(i*2.9),.073),yaw*Basis(Vector3.BACK,tilt),.89)
			part("petal",yaw*Vector3(.377,1.343+.12*sin(i*2.9),.0),Vector3(.695,.57,.621),yaw*Basis(Vector3.RIGHT,.29+.3*cos(i)),1.28)
		else:
			part("palm",yaw*Vector3(.274,1.336,.0),Vector3(.184,.78,.316),yaw*Basis(Vector3.BACK,-1.37+.21*sin(i))*Basis(Vector3.UP,1.56+.21*cos(i)),1.56)
	if !oak and component<budget:part("palm",Vector3(.022,1.49,.0),Vector3(.162,.47,.146),Basis(Vector3.BACK,.368),1.14)
func house(hall):
	var a=.942 if hall else .765
	var b=.489 if hall else .637
	var crown=1.07 if hall else 1.26
	var ring=8 if bodies.size()<112 else 6 if bodies.size()<135 else 4 if bodies.size()<151 else 3
	if !hall and scale0<.67:ring=mini(ring,3 if scale0<.24 else 4 if scale0<.41 else 6)
	for i in ring:
		var angle=i*TAU/ring+rng.randf_range(-.047,.047)
		var yaw=Basis(Vector3.UP,atan2(b*sin(angle),a*cos(angle)))
		var ray=Vector3(sin(angle)*a,.0,cos(angle)*b)
		var h=rng.randf_range(.448,.547) if hall else rng.randf_range(.487,.632)
		part("panel",ray*.88+Vector3.UP*(h*.46),Vector3(.51,h,.134),yaw,.84)
		var flap=rng.randf_range(.83,1.07)
		var course=yaw*Basis(Vector3.RIGHT,-.649+rng.randf_range(-.167,.167))*Basis(Vector3.BACK,rng.randf_range(-.117,.143))
		var width=.583+.069*sin(i*2.39+angle*1.63)
		part("shingle",ray*.72+Vector3.UP*(.75*crown+.063*sin(i*4.84)),Vector3(width,.815*flap,.094),course,1.28*flap)
		if i%2==0 and (hall or scale0>=.24):
			part("rib",ray*.66+Vector3.UP*.43,Vector3(.087,.91,.085),yaw,1.26)
			part("plate",ray*.74+Vector3.UP*.098,Vector3(.37,.26,.23),yaw,.97)
	if hall:part("log",Vector3(.0,1.13,.0),Vector3(.127,1.46,.11),Basis(Vector3.BACK,PI*.5),.95)
func tower():
	# Grounded slivers from the paired lime-and-paint shaft, curved sectors
	# of the circular viewing deck, then the cage struts and the rush roof.
	# Independently vary each break line while retaining the source profile.
	var h=(1.68 if failure and failure.kind=="beacon" else 2.18)/maxf(.16,scale0)
	var sides=4 if bodies.size()<128 else 3 if bodies.size()<148 else 2
	var coat=.379 if palette==1 else .357
	for i in sides:
		var yaw=Basis(Vector3.UP,i*TAU/sides+rng.randf_range(-.091,.091))
		var low=i%2==0
		var seam=rng.randf_range(-.032,.043)
		var upper=rng.randf_range(.932,1.077)
		var wall=Vector3(.158,.411+.54*seam,.126) if low else Vector3(.131,.404-.57*seam,.108)
		var center=Vector3(.052,.227+seam*.5,.0) if low else Vector3(.043,.645+seam*.5,.0)
		var lean=yaw*Basis(Vector3.BACK,.096 if low else -.074)
		part("plate",yaw*center*h,wall*h,lean,.782 if low else .91,coat)
		var deck=Vector3(.507,.048,.314)*h
		part("deck",yaw*Vector3(.0,.944,.227)*h,deck,yaw,.83*upper)
		var post=yaw*Basis(Vector3.RIGHT,-.147)
		part("rib",yaw*Vector3(.0,1.222,.239)*h,Vector3(.036,.612,.039)*h,post,1.271*upper)
		var pitch=yaw*Basis(Vector3.RIGHT,rng.randf_range(-.924,-.806))
		part("shingle",yaw*Vector3(.0,1.641,.183)*h,Vector3(.384,.437*upper,.079)*h,pitch,1.473*upper)
func structure():
	if failure and failure.kind=="frame":
		for i in 6:
			var yaw=Basis(Vector3.UP,i*TAU/6.)
			part("log",yaw*Vector3(.0,.442,.58),Vector3(.091,.932,.091),yaw,.88)
		for j in [-1,1]:
			part("rib",Vector3(.0,.25,.49*j),Vector3(.089,1.123,.059),Basis(Vector3.BACK,1.53),.73)
		return
	for i in 6:
		part("log",Vector3(.344*(i-2.5),.513,.0),Vector3(.156,1.138+.091*sin(i),.124),Basis(Vector3.RIGHT,.08*sin(i)),1.11)
	for j in 2:part("rib",Vector3(.0,.24+j*.46,.0),Vector3(.1,1.25,.069),Basis(Vector3.BACK,PI*.5),1.25)
func wreck(air):
	# A boat runs along local X. Separate port and starboard strakes
	# directly off that hull, with three cross thwarts and a broken boom.
	if air:
		for i in 4:
			var yaw=Basis(Vector3.UP,i*PI*.5)
			part("rib",yaw*Vector3(.0,.13,.245),Vector3(.197,.493,.045),yaw*Basis(Vector3.BACK,1.61),1.08,GUNWALE)
			part("rib",yaw*Vector3(.248,.344,.223),Vector3(.044,.562,.042),yaw*Basis(Vector3.RIGHT,.32),1.41)
			part("shingle",yaw*Vector3(.0,.874,.374),Vector3(.435,.67,.019),yaw*Basis(Vector3.RIGHT,.67),1.13,CANVAS)
		return
	# The intact mast is still visible on the capsizing sail. Only torn
	# gunwales, cross seats, the paddle and the broken boom drift away.
	for side in [-1.,1.]:
		for i in 3:
			var x=(i-1)*.674
			var start=Vector3(x,.043+absf(x)*.122,side*(.223-.086*absf(x)))
			var tilt=Basis(Vector3.UP,x*side*.241)*Basis(Vector3.BACK,-1.543+x*.246)*Basis(Vector3.UP,-.48*side)
			part("rib",start,Vector3(.126,.631+.094*side*cos(i),.047),tilt,.98+.161*i,GUNWALE)
	for i in 3:
		var x=[-.548,-.095,.413][i]
		part("rib",Vector3(x,.079,-.016),Vector3(.107,.443,.047),Basis(Vector3.RIGHT,1.547-.108*i),1.31)
	part("rib",Vector3(-1.164,.097,.047),Vector3(.084,.427,.036),Basis(Vector3.BACK,1.16),1.03,GUNWALE)
	part("log",Vector3(-.811,.094,.084),Vector3(.041,.47,.041),Basis(Vector3.BACK,1.28),1.25)
	part("log",Vector3(.258,.268,-.045),Vector3(.047,.789,.047),Basis(Vector3.BACK,-1.48),1.19)
	part("shingle",Vector3(-.273,.312,.061),Vector3(.448,.561,.017),Basis(Vector3.RIGHT,1.17)*Basis(Vector3.BACK,-.461),.81,CANVAS)

# Ambient heat is visual only. New fires, spread, damage and extinguishing
# belong to the simulation. An existing blaze may have been started just
# before or after this collapse, so read its state on the first few ticks.
func update_heat(dt):
	for i in range(fires.size()-1,-1,-1):
		var m=fires[i]
		m.clock+=dt
		if m.clock>1.56 or m.doused:
			m.light=.0
			fires.remove_at(i)
			continue
		var field=g.rites.fires if g.rites else null
		if w.altitude(m.p)<-.012 or (field and field.soaked(m.p)):
			m.doused=true
			m.light=.0
			fires.remove_at(i)
			continue
		if field and m.clock<.19 and !m.ignited:
			for z in field.spots:
				if z.out<=.0 and z.p.distance_squared_to(m.p)<.29:
					m.ignited=true
					break
		if m.ignited:m.light=smoothstep(.0,.13,m.clock)*(1.-smoothstep(.57,1.56,m.clock))
		elif m.clock>.19:fires.remove_at(i)

func scatter(b,m):
	if !m.ignited or m.doused or b.wet or b.warmth<.36:return
	var seed0=b.anchor
	var count=1 if b.detail else (2 if seed0<.62 else 3)
	var cap=26 if m.get("roof_slot",-1)>=0 and !m.roof_hit else 31
	for i in count:
		if sparks.size()>=SPARK_LIMIT or m.leaves>=cap:return
		var k=fposmod(5.43*seed0+.43*i,1.)
		var launch=b.v*.44+b.up*(1.31+1.47*k)+b.rotation.x*((seed0-.5)*1.5)
		var origin=b.centre+b.rotation.y*((.36-.61*k)*b.size.y)
		sparks.append({"pos":origin,"old":origin,"v":launch,"age":.0,"span":.363+.711*seed0,"up":b.up,"heat":m,"seed":k})
		counts.sparks+=1
		m.leaves+=1
		dirty=true

func cool(dt):
	for i in range(sparks.size()-1,-1,-1):
		var s=sparks[i]
		s.age+=dt*(6. if s.heat.doused else 1.)
		if s.age>=s.span:
			sparks.remove_at(i)
			continue
		s.old=s.pos
		var drift=s.up.cross(s.heat.dir)*sin(s.seed*25.+s.age*11.)
		s.v+=(s.up*.99+drift*1.86-s.v*2.35)*dt
		s.pos+=s.v*dt

func ash(t):
	glow.visible_instance_count=sparks.size()
	for i in sparks.size():
		var s=sparks[i]
		var point=s.old.lerp(s.pos,t)
		var length0=s.v.length()
		var up=s.v/maxf(.0001,length0)
		var right=up.cross(Vector3.RIGHT if absf(up.x)<.84 else Vector3.BACK).normalized()
		var dims=.047+.033*s.seed
		var streak=Basis(right*dims,up*(.022+.021*length0),right.cross(up)*dims)
		var cover=1.-s.heat.cover*.89
		var power=cover*(.8+.2*s.seed)
		glow.set_instance_transform(i,Transform3D(streak,point))
		glow.set_instance_custom_data(i,Color(s.age/s.span,power,s.seed,1.))

func loose_dust(b,m,impact):
	if m.wave or b.wet or m.plumes<=0 or mist.size()>MIST_LIMIT-12:return
	if b.detail or b.anchor<.38:return
	var point=b.hit_point if impact else b.centre
	if point.length()<w.R-.02:return
	var radius=(.39 if impact else .685)*clampf(m.scale0,.29,1.51)
	var c=Color("645346" if m.ignited else "c3a47d").srgb_to_linear()
	c=c.lerp(Color("aab6cb").srgb_to_linear(),g.climate.state.z*.71)
	c*=1.-g.climate.state.x*.77
	c.a=1.
	var previous=failure
	failure=m
	mote(point,b.v*.19+b.up*(.31+.47*b.anchor),b.up,radius,c,.44 if impact else .278,.512+.321*b.anchor,false)
	failure=previous
	m.plumes-=1
	counts.plumes+=1

func loose_sound(m,p,kind):
	if !m.loud or !g.mixbus.has_method("structure"):return
	g.mixbus.structure(p,kind,m.source,m.energy if kind=="roof" else 1.)

func roof_contact(b,m):
	if !b.crown or m.roof_hit or b.splashed or b.age>2.6:return
	var p=b.contact_at
	if w.altitude(p)<-.012:return
	m.roof_hit=true
	m.roof_at=p
	m.roof_time=b.age
	var force=smoothstep(1.71,7.19,b.hit)
	var weight=.23+.37*force
	if m.tall:weight=.53+.47*force
	elif m.kind in ["longhouse","hall","hearth"]:weight=.369+.452*force
	if m.wave:weight*=.846
	m.energy=weight
	felling.count.beats+=1
	if g.shake and g.shake.has_method("roof"):g.shake.roof(p,m.kind,weight)
	loose_sound(m,p,"roof")
	# Let the broad upper piece push a short, low sweep of dust out
	# of the contact. Ground direction comes from this actual impact.
	if m.wave or (g.rites and g.rites.fires and g.rites.fires.soaked(p)):
		if mist.size()<=MIST_LIMIT-12:spray(p,.369+.32*weight)
		return
	var before=failure
	failure=m
	var dirt=Color("805437" if m.ignited else "c3a47d").srgb_to_linear()
	dirt=dirt.lerp(Color("bfd0da").srgb_to_linear(),g.climate.state.z*.83)
	dirt*=1.-g.climate.state.x*.73
	dirt.a=1.
	var forward=m.dir.slide(b.up).normalized()
	var side=b.up.cross(forward)
	for sign0 in [-1.,1.,.0]:
		if mist.size()>=MIST_LIMIT:break
		var forward_speed=.511+.931*weight
		var wind=forward*forward_speed+side*sign0*(.672+weight*.69)
		var rise=b.up*(.294+.135*weight)
		var place=b.hit_point+rise*.163
		mote(place,wind+rise,b.up,.271+.53*weight,dirt,.216+.078*weight,.577+.19*weight,false)
		counts.plumes+=1
	failure=before

func step(dt,remaining=INF):
	if bodies.is_empty() and details.is_empty() and mist.is_empty() and sparks.is_empty() and fires.is_empty():return
	dirty=true
	sound_budget=maxf(.0,sound_budget-dt)
	var stamp:int=Time.get_ticks_usec() if g.combat.profile_enabled else 0
	felling.bind(self)
	if stamp:stamp=g._sim_bucket("d_bind",stamp)
	update_heat(dt)
	cool(dt)
	advance_group(bodies,dt,remaining)
	advance_group(details,dt,remaining)
	if !last_patches.is_empty():last_patches.clear()
	if !felling.active.is_empty():felling.update(dt)
	if stamp:stamp=g._sim_bucket("d_pieces",stamp)
	for i in range(mist.size()-1,-1,-1):
		var m=mist[i]
		m.age+=dt
		if m.age>=m.span:
			mist.remove_at(i)
			continue
		m.prev=m.p
		if m.water:m.v-=m.n*dt*9.73
		else:m.v*=1.-dt*1.63
		m.p+=m.v*dt

func advance_group(parts,dt,remaining):
	for i in range(parts.size()-1,-1,-1):
		var b=parts[i]
		if remaining<6.:b.life=minf(b.life,b.age+remaining)
		var settled=b.rest
		var held=b.release>=.0 and b.tether(dt)
		if !held:b.advance(w,dt,g.water,g.elapsed,last_patches)
		var m=b.cutaway if b.cutaway and b.cutaway.has("ignited") else null
		if m and !b.detached and b.release<.0:
			b.detached=true
			scatter(b,m)
			if b.shape in ["shingle","panel","plate"]:loose_dust(b,m,false)
		if b.first and !b.detail:
			counts.wet+=1
			var entry=w.coords(b.centre)
			if mist.size()<MIST_LIMIT-22:spray(entry,.38)
			g.mixbus.spot("splash",entry,.17,.42)
		if b.hit>1.8 and b.points==0:
			b.points=1
			b.contact_at=w.coords(b.hit_point)
			if !b.detail:counts.impact+=1
			if m:
				if b.crown:roof_contact(b,m)
				if !b.detail and !b.crown and b.hit>2.8 and b.age>.13 and !m.struck:
					m.struck=true
					loose_sound(m,b.contact_at,"debris")
				if b.hit>2.6:
					loose_dust(b,m,true)
					if m.light>.15 and (b.crown or b.anchor>.58):scatter(b,m)
			elif b.hit>3.1 and b.medium<.56 and sound_budget<=.0:
				sound_budget=.33
				g.mixbus.spot("hit",b.contact_at,.17,.36)
				mote(w.spot(b.contact_at,.036),b.up*.51,b.up,.45,Color("94724e").srgb_to_linear(),.29,.57,false)
		if b.rest and !settled:
			if !b.detail:counts.settled+=1
			if m and b.age>.69 and !b.detail and !m.bedded and (m.get("roof_slot",-1)<0 or m.roof_hit or b.age>1.54):
				m.bedded=true
				loose_sound(m,w.coords(b.centre),"settle")
		if b.age>=b.life:
			if !b.detail:counts.hits+=b.contacts
			parts.remove_at(i)
# A wall can already be completely masked when it breaks. Hand off that
# opacity, then reveal pieces only as they move clear of the view. Ordinary
# fragments keep their opaque, shadow-casting path. Only the near-field
# transition uses a second shared batch, regardless of the number of pieces.
func coverage(b,pose:Transform3D,alpha:float,sight)->float:
	var initial=b.cutaway.cover if b.cutaway else .0
	var clock=maxf(.0,b.age-.025*(1.-alpha))
	var shade=initial*(1.-smoothstep(.067,.51,clock))
	if sight and b.span>.117:
		var v=sight.view*pose.origin
		var depth=-v.z
		var radius=b.span
		if depth> -radius and depth<g.distance+radius and absf(v.x)<depth*.69+radius:
			var to_eye=(1.-smoothstep(.091,.46*g.distance,depth-radius))
			var focus=1.-smoothstep(.51*g.distance,.89*g.distance,depth-.37*radius)
			var diag=Vector2(v.x,v.y).length()
			if initial>.005:
				var aperture=1.-smoothstep(.085*depth+radius,.184*depth+radius+.11,diag)
				shade=maxf(shade,initial*focus*aperture)
			if to_eye>.005:
				shade=maxf(shade,to_eye*(1.-smoothstep(.18*depth+radius,.57*depth+radius+.37,diag)))
			if depth<sight.farthest-.083 and radius>.21 and shade<.996:
				for ray in sight.rays:
					if ray.z<depth+.083:continue
					var d=Vector2(v.x+v.z*ray.x,v.y+v.z*ray.y).length()
					var arc=radius+ray.w*clampf(depth/ray.z,.38,1.)
					if d>=arc*1.38:continue
					var blocked=1.-smoothstep(.77,1.38,d/arc)
					shade=maxf(shade,blocked*smoothstep(.083,radius*.57+.479,ray.z-depth))
					if shade>.996:break
	if b.last_view<.0:
		b.conceal=initial
		b.last_view=.0
	var dt=clampf(clock-b.last_view,.0,.27)
	b.last_view=clock
	var prior=b.conceal
	if shade>b.conceal:b.conceal=lerpf(b.conceal,shade,1.-exp(-dt*13.4))
	elif b.conceal>.0001:b.conceal=lerpf(b.conceal,shade,1.-exp(-dt*6.86))
	if initial>.005:b.conceal=move_toward(prior,b.conceal,dt*4.86)
	return b.conceal
func draw(t):
	if !dirty:return
	var watch=g.qa.timing if g.qa else null
	if watch:watch.mark("falls")
	finish.set_shader_parameter("climate",g.climate.state)
	near_finish.set_shader_parameter("climate",g.climate.state)
	for batch in batches.values():batch.used=0
	for batch in near_batches.values():batch.used=0
	var sight=g.sight if g.sight and g.sight.enabled and g.distance<23.28 else null
	if !felling.active.is_empty():felling.render(self,t,sight)
	# In an open whirlpool pieces go round and down the hole (spells/undertow_look.gd).
	var whirls=g.water.whirls() if g.water else []
	for l in whirls:l.tow_begin()
	submit(bodies,t,sight,whirls)
	submit(details,t,sight,whirls)
	for l in whirls:l.tow_end()
	ash(t)
	for batch in batches.values():
		if batch.mm.visible_instance_count!=batch.used:batch.mm.visible_instance_count=batch.used
	for batch in near_batches.values():
		if batch.mm.visible_instance_count!=batch.used:batch.mm.visible_instance_count=batch.used
	veils.visible_instance_count=mist.size()
	for i in mist.size():
		var m=mist[i]
		var progress=m.age/m.span
		var radius=m.radius*(.22+1.23*sqrt(progress))
		var dims=Vector3(radius,radius*(1.63 if m.water else .87),radius)
		veils.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(dims),m.prev.lerp(m.p,t)))
		veils.set_instance_color(i,m.c)
		var visibility=1.-m.cover.cover*.81 if m.cover else 1.
		veils.set_instance_custom_data(i,Color(progress,m.alpha*visibility,m.spin,1.))
	if mist.is_empty() and bodies.is_empty() and details.is_empty() and sparks.is_empty() and fires.is_empty():dirty=false
	if watch:watch.mark("debris")

func submit(parts,t,sight,whirls=[]):
	for b in parts:
		if !b.course.is_empty():continue
		var pose=b.transform_at(t)
		var amount=coverage(b,pose,t,sight) if sight or b.cutaway or b.conceal>.0001 else .0
		# Each piece fades in along its own break line. The final row
		# is visible before the intact shell reaches its hiding point.
		if b.reveal>.0 and b.age<.42 and b.cutaway.get("attached",false):
			var time=maxf(.0,b.age-.025*(1.-t))/b.cutaway.life
			var start=.042+.378*b.reveal
			var end=.521+.376*b.reveal
			if b.shape=="shingle":start+=.057
			amount=1.-(1.-amount)*smoothstep(start,end,time)
		b.drawn=1.-amount
		if amount>.996:continue
		if !whirls.is_empty() and b.wet:
			var towed=false
			for l in whirls:
				if l.tow(b,pose,1.-amount):
					towed=true
					break
			if towed:continue
		var batch=near_batches[b.skin] if amount>.007 else batches[b.skin]
		var mm:MultiMesh=batch.mm
		var idx=batch.used
		batch.used+=1
		# Flooded wreckage sinks intact. Dry rubble beds into the local
		# slope during its final second, with only a short hidden tail.
		var k=1.-amount if amount>.007 else 1.
		if !b.wet and b.age>b.life-.174:k*=1.-smoothstep(b.life-.174,b.life,b.age)
		mm.set_instance_transform(idx,pose)
		mm.set_instance_color(idx,b.shade)
		var firelight=b.warmth*b.cutaway.light if b.warmth>.0 else .0
		mm.set_instance_custom_data(idx,Color(b.anchor,b.medium,1. if b.wet else minf(.94,firelight),k))
