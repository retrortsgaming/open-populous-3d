extends RefCounted

# What is seen and heard of the Mage's fire: the small flame on his palm, the one that grows in
# his raised hand, the ball with its tail, and the burst. Made of the parts Firestorm is made of
# (spells/spell_kit.gd, spells/firestorm_look.gd), so nothing new has to be loaded in a fight.
# Only pictures: nothing here is read by a rule.
const COAL=Color(.050,.042,.040)
const SOIL=Color("5b4229")
const EMBER=Color(1.,.42,.07)
const LIT=Color("ff8a35")
var m
var g
var w
var hands={}      # unit id -> skeleton, bone, lamp, next flame
var hulls={}      # craft id -> lamp, next flame
var balls={}      # serial of a flight -> lamp, next piece of the tail

func _init(mage):
	m=mage
	g=m.g
	w=g.world

func kit():return g.fx.kit

# --- the flame in his hand ---------------------------------------------------------

func palm(u,h)->Vector3:
	if h.rig==null or !is_instance_valid(h.rig):
		var rigs=u.model.find_children("*","Skeleton3D",true,false)
		if rigs.is_empty():return u.node.position
		h.rig=rigs[0]
		h.bone=h.rig.find_bone("mixamorig_RightHand")
	# A little above the fingers.
	return h.rig.global_transform*(h.rig.get_bone_global_pose(h.bone)*Vector3(.0,.17,.0))+w.up(u.p)*.02

func render():
	var k=kit()
	if k.thrift<=.0 or g.state!="play":return
	for r in m.living.size():
		var u=m.alive(r)
		if u==null:continue
		if !is_instance_valid(u.node) or !u.node.visible or u.ship or u.drown>.0 or u.ragdoll or u.air>.0 or g.distance>52. or !k.near(u.p) or !g.visible_at(u.p):continue
		if !hands.has(u.id):hands[u.id]={"rig":null,"bone":-1,"lamp":null,"next":-1.,"was":.0}
		flame(k,u,hands[u.id])
	for id in hands.keys():
		if !g.roster.has(id):hands.erase(id)
	for id in hulls.keys():
		if !m.burning.has(id):hulls.erase(id)
	for id in m.burning:hull(k,id)

# A boat or balloon he set alight: flames along it and a black trail of smoke.
func hull(k,id):
	var c=g.fleet.get_craft(id) if g.fleet else null
	var v=g.fleet.art.frames.get(id) if c!=null else null
	if !v or c.hp<=.0 or !is_instance_valid(v.node) or !k.near(c.p):return
	k.refresh()
	var left=m.burning[id]/float(m.BURN)
	if !hulls.has(id):hulls[id]={"next":.0,"lamp":k.light(v.node.global_position,LIT,2.7,3.4,m.BURN*.025,.1,.8)}
	var h=hulls[id]
	var up=w.up(c.p)
	var at=v.node.global_position+up*(.20 if c.air else .34)
	if !h.lamp.is_empty():h.lamp.p=at+up*.3
	if k.now<h.next:return
	h.next=k.now+.021
	var around=v.node.global_transform.basis.orthonormalized()
	var along=around.z*k.rnd(-.62,.62)+around.x*k.rnd(-.62,.62)
	var s=lerpf(.30,.78,left)
	k.card(k.FIRE,at+along,up*k.rnd(.7,1.3),s,s*.35,k.rnd(.35,.60),COAL,.95,1.2,1.1,k.rnd(-1.5,1.5),.28)
	if k.rng.randf()<.34:k.card(k.SOOT,at+along+up*.3,up*k.rnd(.7,1.1),.28,k.rnd(.8,1.2),k.rnd(.9,1.5),COAL,.62,.7,.6,k.rnd(-.6,.6))
	if k.rng.randf()<.30:k.card(k.SPARK,at+along,up*k.rnd(1.,2.)+along*.6,.028,.012,k.rnd(.4,.8),Color(4.6,1.5,.22),1.,.9,-.6)

func flame(k,u,h):
	k.refresh()
	var grow=.0
	if u.delay>.0 and u.attack_anim=="mage_throw":grow=clampf(1.-(u.delay-g.step_bank)/m.WIND,.0,1.)
	if grow<=.0 and (u.moving or u.cast>.0 or u.stun>.0):
		h.was=.0
		return
	var p=palm(u,h)
	if grow>.0 and h.was<=.0:
		# He lights himself and the ground at his feet.
		h.lamp=k.light(p,LIT,3.1,3.3,m.WIND*.9,.10,.16)
		h.lamp.flick=.25
	h.was=grow
	if h.lamp!=null and !h.lamp.is_empty() and grow>.0:h.lamp.p=p
	if k.now<h.next:return
	var up=w.up(u.p)
	if grow<=.0:
		# A small steady flame: everybody sees at once who he is. Weaker while it gathers again.
		var full=lerpf(.45,1.,smoothstep(.0,1.,m.charge(u)))
		h.next=k.now+.055
		k.card(k.FIRE,p-up*.005,up*.12,.085*full,.045*full,.30,COAL,.95,1.2,.55,.0,.36)
		if k.rng.randf()<.34:k.card(k.GLOW,p+up*.02,Vector3.ZERO,.34*full,.28*full,.26,Color(1.0,.34,.06),.34+.30*k.dark(),1.)
		return
	h.next=k.now+.017
	var s=lerpf(.10,.40,grow*grow*(3.-2.*grow))
	var side=Vector3(k.rnd(-1.,1.),k.rnd(-1.,1.),k.rnd(-1.,1.))
	k.card(k.FIRE,p+side*s*.14,up*k.rnd(.15,.5)+side*.10,s*.95,s*.45,k.rnd(.18,.28),COAL,.95,1.4,.9,k.rnd(-3.,3.),.30)
	k.card(k.FIRE,p+up*s*.1,up*(.5+.9*grow),s*.62,s*.20,.24,COAL,.9,1.,1.2,.0,.24)
	if k.rng.randf()<.45:k.card(k.GLOW,p,Vector3.ZERO,s*3.1,s*2.4,.12,Color(1.25,.42,.07),.42+.5*grow,1.)
	# Sparks are drawn in to the hand, then fly off it.
	if k.rng.randf()<.30+.4*grow:
		var from=side.normalized()*k.rnd(.22,.42)
		k.card(k.SPARK,p+from,-from*3.0+up*.25,.018,.010,.28,Color(4.4,1.5,.22),.95,.6,.2)

# --- the ball ------------------------------------------------------------------------------

func draw(f):
	var k=kit()
	var core=g.flight_nodes.get(f.serial)
	if core==null:
		core=Node3D.new()
		g.board.add_child(core)
		g.flight_nodes[f.serial]=core
		# The glowing stone of Firestorm, small, inside the fire.
		var stone=MeshInstance3D.new()
		stone.mesh=g.fx.casting.boulder
		stone.scale=Vector3.ONE*.78
		stone.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core.add_child(stone)
	var age=minf(f.age+minf(.0249,g.step_bank),f.duration)
	var t=age/f.duration
	core.position=m.along(f,t)
	core.get_child(0).set_instance_shader_parameter("stone",Vector2(.15+.8*t,float(f.serial%56)))
	if k.thrift<=.0 or g.state!="play":return
	sound(f,core.position)
	if !k.near(w.coords(core.position)):return
	k.refresh()
	if !balls.has(f.serial):
		balls[f.serial]={"from":age,"lamp":k.light(core.position,LIT,4.1,5.2,.03,f.duration+.4,.10)}
		balls[f.serial].lamp.flick=.2
		# The flash at his hand as it goes.
		k.card(k.GLOW,core.position,Vector3.ZERO,1.1,.7,.12,Color(1.6,.62,.14),.9,1.)
	var b=balls[f.serial]
	b.lamp.p=core.position
	var v=(f.to-f.from+f.arc*(4.*(1.-2.*t)))/f.duration
	var at=b.from
	var guard=0
	while at<age and guard<14:
		guard+=1
		at+=.0095
		piece(k,f,minf(at,age),v,age)
	b.from=age

# One beat of the tail: head, tongues that fall behind, smoke and sparks.
func piece(k,f,at,v,age):
	var p=m.along(f,at/f.duration)
	var back=at-age
	var off=Vector3(k.rnd(-1.,1.),k.rnd(-1.,1.),k.rnd(-1.,1.))
	# White heat right round the stone. It flies along.
	k.card(k.FIRE,p+off*.030,v*.93,k.rnd(.36,.44),.20,.13,COAL,1.,.1,.0,k.rnd(-7.,7.),.30,back)
	# Tongues, torn off by the wind of the flight.
	k.card(k.FIRE,p+off*.055,v*k.rnd(.34,.60)+off*.30,k.rnd(.34,.43),.18,k.rnd(.20,.36),COAL,.95,1.6,.5,k.rnd(-4.,4.),.25,back)
	var roll=k.rng.randf()
	if roll<.30:k.card(k.SOOT,p-v*.030+off*.05,v*.10+off*.12,.15,k.rnd(.40,.58),k.rnd(.55,.95),Color(.10,.085,.078),.50,1.5,.35,k.rnd(-.8,.8),.0,back+.05)
	elif roll<.62:k.card(k.SPARK,p+off*.09,v*.25+off*1.2,.026,.012,k.rnd(.30,.62),Color(4.6,1.5,.22),1.,1.1,-2.6,.0,.0,back)
	elif roll<.84:k.card(k.GLOW,p,v,1.45,1.25,.11,Color(1.2,.38,.06),.62,.05,.0,.0,.0,back)

# It is heard while it flies, louder as it comes near.
func sound(f,p):
	var q=w.coords(p)
	var near=g.distance_gain(q)
	if near<.05:return
	g.mixbus.s45.feed(g.mixbus,"mage_fly",near*(.55+.45*sin(PI*clampf(f.age/f.duration,.0,1.))),g.mixbus.pan_for(g,q,near),near)

# --- where it lands ---------------------------------------------------------------------------

func burst(p:Vector2,h:float,craft=false):
	var k=kit()
	if k.thrift<=.0 or !k.near(p):return
	k.refresh()
	var fire=k.script_of("firestorm") if k.takes("firestorm") else null
	if fire==null:
		g.contact(p,"meteor",Vector2.ZERO,1.52,h)
		g.fx.ground_strike(p,"meteor",h)
		return
	if w.altitude(p)<.07 and h<.5 and !craft:
		for j in 9:
			k.card(k.WATER,k.at(p,.05),k.dir(p,k.disc(1.3),k.rnd(2.,4.2)),.25,k.rnd(.8,1.4),k.rnd(.7,1.1),Color(.9,.96,.98),.9,.6,-6.)
		k.card(k.SOOT,k.at(p,.2),k.dir(p,Vector2.ZERO,1.2),.5,1.7,1.5,Color(.72,.76,.78),.5,1.,.3,.3)
		return
	fire.burst(k,p,h,1.02)
	# Tongues low over the ground, out to where people are thrown.
	for j in k.many(10):
		var a=Vector2.from_angle((j+k.rng.randf()*.6)*TAU/10.)
		k.card(k.FIRE,k.at(p+a*.25,h+.10),k.dir(p,a*k.rnd(3.2,4.4),k.rnd(.3,.9)),.36,k.rnd(.66,.92),k.rnd(.34,.52),COAL,.95,2.6,.6,k.rnd(-2.,2.),.24)
	for j in k.many(3):
		k.card(k.SOOT,k.at(p+k.disc(.3),h+.4),k.dir(p,k.disc(.4),k.rnd(1.1,1.9)),.55,k.rnd(1.5,2.1),k.rnd(1.5,2.3),COAL,.72,1.,.5,k.rnd(-.5,.5),.0,.10+j*.05)
	k.sparks(p,h+.15,18,5.6,EMBER,.040,.9)
	if h>.6 or w.altitude(p)<.07:return
	k.earth_fan(p,9,5.0,.14,SOIL,1.1)
	k.dust_ring(p,9,.30,4.6,.85,1.05,Color(.27,.20,.145),.66)
	# The ring runs out as far as the blow reaches.
	var ring=k.mark("shock",p,k.rng.randf()*TAU,Vector2.ONE*m.RADIUS*2./.9,.62,.02,.34,Color("ff8b3a"),1.,5.5,.55,.0,3.)
	if !ring.is_empty():ring.merge({"grow":Vector2.ONE*.16,"span":.34},true)
	k.mark("crater",p,k.rng.randf()*TAU,Vector2.ONE*2.15,46.,.05,14.,Color.WHITE,.94,3.2,4.5)

# The match is decided while a ball is in the air: it flies on and goes out.
func finish(f,group,t,gone):
	group.position=m.along(f,clampf(t,.0,1.))
	group.scale=Vector3.ONE*maxf(.001,1.-gone)

func drop(serial):
	if balls.has(serial):
		var lamp=balls[serial].lamp
		if !lamp.is_empty():lamp.h=.0
		balls.erase(serial)
