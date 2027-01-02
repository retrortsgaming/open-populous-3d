extends RefCounted
# "Three lights". The night a boy took the boat out, what the sea gave back, and
# the light his brother still sends up. It ends in the player's own view.
const S=preload("res://stagecraft.gd")
const H=preload("res://stage_home.gd")
const B=preload("res://stagecraft_b.gd")
const Kit=preload("res://storm_kit.gd")
const Sea=preload("res://storm_sea.gd")
const STILLS=[1.7,3.6,6.,9.,13.6,15.6,17.2,20.,24.5,28.5,31.5,34.5,40.,43.,47.,50.,54.,58.,62.,66.,70.]
const OUT=Vector2(-50.,14.5)          # where the boat is caught
const FOOT=Vector2(-38.1,10.4)        # the two lamps on the west shore
const LAST=Vector2(-25.,22.9)         # the south shore, below the village
static func run(c):
	var g=c.g
	var home=c.view.duplicate()
	# The weather the battle itself begins with: the last picture ends in it.
	var held=g.climate.scene_mood
	g.climate.scene_mood=null
	var air0=g.climate.targets(g.elapsed).duplicate()
	g.climate.scene_mood=held
	# At the very first second of a game the air has not settled yet: without this the
	# battle opened at noon and fell into its sunset within a second.
	if g.elapsed<.1:c.kept.dusk=air0[4]
	if OS.get_cmdline_user_args().has("--test-run"):print("FILM air ",air0," kept ",c.mood," at ",g.elapsed)
	var light0:float=c.expose
	var stage=night(c)
	await storm(c,stage)
	await morning(c,stage)
	await evening(c)
	await flight(c,home,air0,light0)

# --- the night ----------------------------------------------------------------
static func night(c)->Dictionary:
	var w=c.w
	c.fill(.35)
	c.music("m_still_dread",.8,1.)
	c.light([.84,.0,.0,.95,.10,.0,.0],0,{"exposure":1.22})
	S.Ground.beach(c,[[FOOT+Vector2(.35,-3.6),FOOT+Vector2(.35,3.6),2.6]],3.)
	S.clear(c,FOOT+Vector2(.6,.0),4.6)
	S.clear(c,Vector2(-38.,6.8),2.)
	var kit=Kit.open(c)
	kit.rain=1.
	kit.blow=Vector2(1.,.12)
	var sea=Sea.spread(c,Vector2(-48.,13.),Vector2(1.,.12),1.)
	kit.sea=sea
	var post=H.post(c,FOOT,c.dir_yaw(Vector2(-1.,.0)),1.15)
	var lamps=[H.hang(c,post.left,.32,true,post.grain),H.hang(c,post.right,.32,true,post.grain)]
	var glow=c.glow(FOOT+Vector2(-.3,.0),1.1,Color("ffab57"),.8,3.4,.1)
	var b=c.boat(OUT,Vector2(-1.,.25),{"sail":.55,"lantern":true})
	b.lamp.size=.62
	var boy=c.actor("child",0,OUT,{"cloth":Color(.035,.21,.19),"size":.2})
	c.board(boy,b,0,"bench")
	var ride=sea.carry(b,{"spray":func(at,dir):
		kit.spray(at,-dir,1.05,1.,54)
		c.sound("tv_splash%d"%(1+int(c.t*7.)%3),at,.26)})
	sea.lantern=b.lamp
	# The torn sail: it fills and slaps empty again.
	S.drive(c,kit,func():
		if is_instance_valid(b.sheet):
			b.sheet.set_instance_shader_parameter("reef",.30+.15*sin(c.t*5.1)*sin(c.t*1.3)+.05*sin(c.t*17.)))
	return {"kit":kit,"sea":sea,"boat":b,"boy":boy,"ride":ride,"lamps":lamps,"glow":glow,"post":post}

# role, where they are when the picture opens (from the lamps), which way they look.
const RUSH=[["villager",Vector2(1.7,-4.6),Vector2(0,1)],["woman",Vector2(2.7,3.7),Vector2(-1,0)],
	["villager",Vector2(.85,6.),Vector2(0,-1)],["woman",Vector2(1.9,-2.3),Vector2(-1,0)],
	["child",Vector2(2.6,-3.1),Vector2(-1,0)],["elder",Vector2(2.9,1.1),Vector2(-1,0)],
	["person",Vector2(-.15,-4.2),Vector2(-1,0)],["woman",Vector2(-.3,1.2),Vector2(0,1)]]

# Eight people in the dark, each with a trouble of their own.
static func rush(c,folk:Array,b):
	c.poses["fallen"]={"lu":Vector3(.12,-.62,.8),"ll":Vector3(.0,-.04,-1.),"ru":Vector3(.12,-.62,.8),"rl":Vector3(.0,-.04,-1.),"lt":Vector3(.0,-.04,-1.),"rt":Vector3(.0,-.04,-1.),
		"la":Vector3(.3,-.62,.8),"lf":Vector3(.1,-.8,.6),"ra":Vector3(.3,-.62,.8),"rf":Vector3(.1,-.8,.6),"spine":.62,"head":-.35}
	# One arm up and out to the boat, the other hand at the mouth.
	c.poses["hail"]={"ra":Vector3(.62,.5,.6),"rf":Vector3(.45,.62,.64),"la":Vector3(.3,-.35,.85),"lf":Vector3(-.5,.85,.1),"head":-.1,"spine":-.05}
	# A lamp runs the other way, down the whole beach and out past the lens.
	c.walk(folk[0],FOOT+Vector2(1.5,6.4),true,1.85)
	# Somebody has been calling and waving at the edge of the water all along.
	c.pose(folk[6],"wave",.1)
	c.look(folk[6],b)
	# One comes down from the houses, reaches the water and can go no further.
	at(c,.35,func():
		await c.walk(folk[1],FOOT+Vector2(-.05,2.6),true,1.5)
		if !c.running():return
		c.face(folk[1],b.p)
		c.look(folk[1],b)
		c.pose(folk[1],"grieve",.5))
	# One falls over his own feet, gets up and runs on.
	at(c,.1,func():
		await c.walk(folk[2],FOOT+Vector2(.95,3.5),true,1.7,true)
		if !c.running():return
		folk[2].token+=1
		folk[2].moving=false
		folk[2].going_at=-1.
		folk[2].go("idle")
		c.pose(folk[2],"fallen",.22)
		await c.wait(.75)
		if !c.running():return
		c.pose(folk[2],"stand",.4)
		await c.walk(folk[2],FOOT+Vector2(1.05,-1.6),true,1.6))
	# A mother stops dead and points. Her child comes after her and stops where she does.
	at(c,.7,func():
		await c.walk(folk[3],FOOT+Vector2(.35,-1.9),true,1.4)
		if !c.running():return
		c.face(folk[3],b.p)
		c.pose(folk[3],"hail",.35))
	at(c,1.3,func():
		await c.walk(folk[4],FOOT+Vector2(.75,-2.45),true,1.7)
		if !c.running():return
		c.face(folk[4],b.p)
		c.look(folk[4],b))
	# The old one cannot run.
	c.look(folk[5],b)
	c.walk(folk[5],FOOT+Vector2(2.25,-.1),false,.36)
	at(c,2.3,func():c.also(folk[5],"shade",.6))
	# And one follows the lamp of the boat along the surf.
	at(c,.55,func():
		c.look(folk[7],b)
		await c.walk(folk[7],FOOT+Vector2(-.3,5.),true,1.45)
		if !c.running():return
		c.face(folk[7],b.p)
		c.pose(folk[7],"hail",.35))

static func storm(c,o:Dictionary):
	var kit=o.kit
	var sea=o.sea
	var b=o.boat
	# Who is out on the shore that night. Joss is the one with a goal. Nobody else
	# does what the next one does: see rush().
	var joss=c.actor("brother",0,FOOT+Vector2(.35,4.9),{"face":Vector2(0,-1),"size":.272})
	var folk=[]
	for q in RUSH:folk.append(c.actor(q[0],0,FOOT+q[1],{"face":q[2]}))
	for i in [0,2]:c.give(folk[i],.30)
	S.stars(c)
	var m=sea.mark(b,.25,.45)

	# 1. Black. A voice. Lightning: a whole sea, and one lamp on it.
	kit.clouds=1.
	kit.rush=.3
	kit.warm(OUT+Vector2(.0,-2.))
	c.place("amb_storm_sea",.35,.6)
	c.hand(.5)
	c.focus(null,0,.02)
	c.cam({"p":m,"h":.1,"yaw":c.behind(Vector2(-.42,-1.)),"pitch":36,"d":25,"fov":42},{"yaw":c.behind(Vector2(-.12,-1.)),"pitch":15,"d":11.2,"h":.35,"fov":40},7.7,"inout")
	c.sail(b,OUT+Vector2(-1.2,-.1),8.2,"linear")
	c.say("p_1")
	# The first bolt and its thunder come after his words, never over them.
	await c.wait(.7)
	kit.part(1.,.0,2.9,1.5)
	await c.wait(3.75)
	kit.strike(OUT+Vector2(-2.5,-15.),{"top":15.,"power":1.15,"thunder":.3,"gain":.8})
	await c.wait(1.3)
	c.sound("storm_hull1",b,.5)
	await c.wait(1.75)

	# 2. Over the crests beside the boat, the two lamps of the shore behind it.
	at(c,.8,func():c.music("mu_prologue",.8,2.))
	c.sail(b,OUT+Vector2(-3.,-.3),12.,"linear")
	c.cam({"p":m,"h":.15,"yaw":c.behind(Vector2(1.,-.62)),"pitch":15,"d":12.4,"fov":38},{"yaw":c.behind(Vector2(1.,-.16)),"pitch":19,"d":10.6,"h":.3},4.7,"linear")
	c.say("o1_5")
	await c.wait(3.)
	kit.strike(Vector2(-33.,4.),{"top":15.,"power":.7,"near":false,"thunder":.6,"gain":.7})
	await c.wait(.9)
	# They are in full run when the next picture opens on them.
	at(c,.0,func():
		await c.walk(joss,FOOT+Vector2(.3,.75),true,1.6)
		if !c.running():return
		c.face(joss,FOOT)
		c.pose(joss,"raise",.6))
	rush(c,folk,b)
	await c.wait(.7)

	# 3. Along the surf with the one who runs. A rock goes past the lens.
	# A lower sea here: no crest may hide the legs of those who run.
	sea.power=.5
	var before=c.stage.get_children()
	S.skerry(c,Vector2(-43.7,11.9),.4,1.15,.72,Color(.10,.11,.13))
	var rock=c.stage.get_children().filter(func(q):return !(q in before))
	kit.spray(c.w.up(Vector2(-43.6,11.9))*(c.w.R+.5),Vector2(.6,-.3),1.2,.9,110)
	at(c,1.7,func():kit.spray(c.w.up(Vector2(-43.6,11.3))*(c.w.R+.5),Vector2(.6,-.3),1.3,1.,120))
	c.cam(S.shot(c,Vector2(-46.4,15.6),2.1,FOOT+Vector2(.3,2.9),.5,{"fov":38,"low":true}),S.shot(c,Vector2(-46.,10.2),2.4,FOOT+Vector2(.3,.3),.6,{"fov":38,"low":true}),5.1,"linear")
	c.focus(joss,0,.05)
	await c.wait(1.2)
	kit.strike(Vector2(-31.,3.),{"top":16.,"power":1.,"thunder":.35,"gain":.8})
	await c.wait(3.8)

	# 4. The mountain.
	for q in rock:
		if is_instance_valid(q):q.queue_free()
	sea.power=1.
	await mountain(c,o,joss,folk)

	# 5. The two lamps. Somebody small is with them, and then neither of them burns.
	# Inside the bay the sea runs lower: nothing may hide the lamps now.
	o.sea.power=.5
	joss.token+=1
	joss.p=FOOT+Vector2(-.12,.62)
	c.face(joss,FOOT,true)
	for q in folk:
		c.drop_lamp(q)
		q.set_visible(false)
	c.pose(joss,"raise",.25)
	c.cam(S.shot(c,Vector2(-46.4,13.2),3.3,FOOT+Vector2(.3,.0),.8,{"fov":34,"low":true}),S.shot(c,Vector2(-46.8,10.6),4.3,FOOT+Vector2(.5,.1),.8,{"fov":36,"low":true}),3.7,"linear")
	c.focus(joss,0,.02)
	await c.wait(.75)
	c.douse(o.lamps[0],.22)
	o.glow.energy=.5
	await c.wait(.75)
	c.douse(o.lamps[1],.22)
	o.glow.energy=.0
	o.glow.rate=4.
	c.pose(joss,"stand",.15)
	await c.wait(.25)
	c.walk(joss,FOOT+Vector2(3.4,1.6),true)
	await c.wait(1.8)

	# 6. Round the boat: her light is the only one left.
	o.sea.power=1.
	c.sail(b,OUT+Vector2(-3.8,.6),9.,"linear")
	c.cam({"p":m,"h":.2,"yaw":c.behind(Vector2(1.,-.55)),"pitch":18,"d":11.4,"fov":38},{"yaw":c.behind(Vector2(.40,-1.)),"pitch":19,"d":13.,"h":.4},4.6,"linear")
	c.light([.84,.0,.0,.95,.14,.35,.0],2.5,{"exposure":1.2})
	c.focus(null,0,.02)
	await c.wait(1.3)
	await c.say("p_3","","",.0)
	await c.wait(1.7)

	# 7. One wave higher than all the others.
	# The piece runs out by itself while the wave comes.
	c.look(o.boy,b.p+Vector2(-9.,.0))
	var here=sea.flat(b.p)
	var x:float=here.dot(sea.wind)
	var y:float=here.dot(Vector2(-sea.wind.y,sea.wind.x))
	sea.rise(x-15.,x+6.5,5.2,5.2,y,24.)
	c.light([.86,.0,.0,.95,.12,.10,.0],2.5,{"exposure":1.22})
	c.sound("storm_wave1",b,1.)
	c.cam({"p":m,"h":.9,"yaw":c.behind(Vector2(-1.,-.34)),"pitch":10,"d":12.,"fov":44},{"yaw":c.behind(Vector2(-1.,.14)),"pitch":21,"d":16.5,"h":1.3},6.4,"linear")
	await c.wait(1.1)
	kit.strike(OUT+Vector2(-15.,-1.5),{"top":15.,"power":1.25,"thunder":.4,"gain":.9})
	await c.wait(1.7)
	kit.strike(OUT+Vector2(-17.,2.5),{"top":15.,"power":1.,"thunder":.5,"gain":.6})
	await c.wait(.05)
	c.hush(.8)
	# It breaks over her. The crest carries her up whole, and she only goes under
	# once the spray is all round her.
	kit.spray(b.node.position+c.w.up(b.p)*.7,Vector2(1.,.1),1.9,3.2,340)
	S.ramp_value(c,.3,func(k):o.ride.lift=.06+.24*k)
	await c.wait(.3)
	c.sound("mast_break",b,.8)
	at(c,.2,func():kit.spray(b.node.position+c.w.up(b.p)*.3,Vector2(1.,.1),1.4,2.4,240))
	var t0=c.t
	while c.running() and c.t<t0+.8:
		var k=(c.t-t0)/.8
		o.ride.roll=1.1*k*k
		o.ride.sink=pow(maxf(.0,k-.45)/.55,2.)
		if k>.45:b.lamp.flame=.0;b.lamp.rate=9.
		await c.beat
	sea.riders.clear()
	o.boy.set_visible(false)
	b.node.visible=false
	b.lamp.goal=.0
	# The wave runs out. Rain on black water, and nothing on it.
	var high=sea.wall
	S.ramp_value(c,2.2,func(k):sea.wall=Vector4(high.x+4.*k,high.y,high.z*(1.-k),high.w))
	c.place("amb_storm_sea",.3,1.2)
	await c.wait(1.5)
	c.music("mu_open_soft",.5,1.6)
	c.fade(1.,.8)
	await c.wait(1.)

# The mountain splits: light in the crater, a red seam towards the sea, and
# burning stones over the bay.
static func mountain(c,o:Dictionary,joss,folk):
	var kit=o.kit
	var top:Vector2=c.w.VENT
	var mouth:Vector3=c.w.up(top)*(c.w.R+c.w.altitude(top)+.9)
	c.cam(S.shot(c,Vector2(-46.4,13.6),2.4,Vector2(-39.2,1.6),2.0,{"fov":44,"low":true}),S.shot(c,Vector2(-48.,15.2),4.8,Vector2(-39.6,1.2),2.8,{"fov":46,"low":true}),6.2,"soft")
	c.focus(null,0,.02)
	await c.wait(.3)
	kit.strike(top+Vector2(.4,.3),{"top":15.,"h":2.6,"power":1.3,"thunder":.15,"gain":.9})
	await c.wait(.75)
	# First it is heard, then it is told: the lamps go out on the last words.
	c.sound("mountain_split",null,.8)
	at(c,1.2,func():c.say("o1_6"))
	c.hand(1.3)
	c.light([.80,.10,.0,.8,.24,.80,.0],.7,{"exposure":1.12})
	var seam=B.seam(c,top+Vector2(-.6,2.2),Vector2(-43.2,8.),5.2,1.5)
	var second=B.seam(c,top+Vector2(1.2,2.),Vector2(-36.8,8.),4.4,1.)
	for q in c.stage.get_children():
		if q is GeometryInstance3D and q.material_override in [seam,second]:q.set_meta("lava",true)
	S.ramp(c,seam,"grown",.0,1.05,2.4)
	S.ramp(c,second,"grown",.0,1.05,3.4)
	var coals=S.sparks(c,top,220,7.5,1.5)
	coals.set_shader_parameter("size",2.6)
	var plume=S.smoke(c,top,12.,3.2,.9)
	for q in c.stage.get_children():
		if q is GeometryInstance3D and q.material_override==coals:q.set_meta("lava",true)
		if q is GeometryInstance3D and q.material_override==plume:q.set_meta("tide",true)
	c.glow(mouth+c.w.up(top)*.8,5.,Color(1.,.34,.12),.0,14.,.25)
	c.glow(c.w.spot(Vector2(-41.6,6.4),1.6),2.4,Color(1.,.30,.10),.0,9.,1.6)
	# They see it one after the other, and not everybody runs.
	var away=[[1.5,Vector2(2.3,1.4),1.65],[.7,Vector2(3.2,.4),1.4],[1.1,Vector2(2.2,2.6),1.8],[1.9,Vector2(2.6,1.8),1.45],[2.05,Vector2(2.5,2.1),1.7],[.4,Vector2.ZERO,.0],[2.4,Vector2(1.6,3.2),1.45],[.9,Vector2.ZERO,.0]]
	for i in folk.size():
		var q=folk[i]
		at(c,.12+.17*((i*3)%8),func():
			q.token+=1
			q.moving=false
			q.go("idle")
			c.pose(q,"stand",.3)
			c.look(q,mouth)
			c.face(q,top))
		if away[i][2]>.0:at(c,.5+away[i][0],func():
			c.look(q)
			c.walk(q,q.p+away[i][1],true,away[i][2]))
	at(c,1.3,func():c.pose(folk[7],"fallen",.7))
	c.face(joss,top)
	var marks=[Vector2(-46.4,9.6),Vector2(-52.,9.),Vector2(-43.,12.6),Vector2(-54.5,14.),Vector2(-47.3,13.6),Vector2(-50.5,4.),Vector2(-56.,7.),Vector2(-44.6,9.),Vector2(-51.4,12.)]
	for i in marks.size():
		at(c,.15+.42*i,func():
			c.sound("meteor1",mouth,.36)
			kit.stone(mouth,marks[i],3.+1.4*(i%3)+.2*i,1.9+.16*(i%4),.17+.05*(i%3),1.7))
	await c.wait(4.7)

static func at(c,late:float,what:Callable):
	await c.wait(late)
	if c.running():what.call()

# --- the morning after ----------------------------------------------------------
static func morning(c,o:Dictionary):
	var w=c.w
	var kit=o.kit
	kit.rain=.12
	# The storm has gone, and with it its sea.
	kit.sea=null
	o.sea.queue_free()
	for q in c.stage.get_children():
		if q.has_meta("lava"):q.queue_free()
	for a in c.actors:a.set_visible(false)
	for q in c.glows:q.energy=.0;q.rate=8.
	c.light([.22,.0,.0,.62,.34,.0,.0],0,{"exposure":1.06})
	kit.low_sun={"dir":Vector2(1.,-.55),"climb":.42,"color":Color(1.,.80,.56),"energy":2.1}
	c.place("amb_storm_after",.5,.8)
	var line=FOOT+Vector2(-.62,.9)
	# What the tide brought in.
	for q in [[-.35,-1.3,.5,.45],[-.05,-1.75,1.2,.35]]:
		var plank=S.part(S.node(c,S.at(c,line+Vector2(q[0]+.35,q[1]),q[2],.006)),S.block(Vector3(q[3],.03,.06)),S.paint(Color(.24,.18,.12),1.),Vector3.ZERO,Vector3(.05,.0,.04))
		plank.get_parent().set_meta("tide",true)
	var spar=S.mast(c,1.5)
	spar.transform=S.at(c,line+Vector2(.35,1.75),.35,.07)*Transform3D(Basis(Vector3.RIGHT,PI*.5),Vector3.ZERO)
	spar.set_meta("tide",true)
	S.shoes(c,S.at(c,line+Vector2(.30,.06),1.9,.012),.65).set_meta("tide",true)
	beam_over(c,line)
	var joss=c.actor("brother",0,line+Vector2(2.7,-.5),{"face":Vector2.LEFT,"size":.272})
	# The whole village stands along the water and looks out over it. West is the sea:
	# a direction for c.actor must not be longer than 1, or it is taken for a place.
	var far=[]
	for q in [["woman",.35,-2.9],["child",.42,-2.55],["elder",.5,2.7],["villager",.75,4.2],["woman",.3,-5.6],["villager",.55,-4.3],["old_woman",.6,5.1],["woman",.95,1.75]]:
		far.append(c.actor(q[0],0,by_water(c,line.y+q[2],q[1]),{"face":Vector2.LEFT.rotated(.13*sin(q[2]*3.))}))
	for i in far.size():c.look(far[i],Vector2(-62.,far[i].p.y+2.5*sin(i*2.1)))
	c.pose(far[0],"heart",.1)
	c.pose(far[3],"shade",.1)
	c.pose(far[7],"grieve",.1)
	for a in far:a.snap_pose()
	# Two of them search the waterline, slowly, each in a different direction.
	c.walk(far[2],by_water(c,line.y+3.75,.32),false,.19)
	c.walk(far[4],by_water(c,line.y-3.5,.3),false,.25)
	S.stars(c)
	c.fade(.0,1.1)
	c.fill(.6)
	c.hand(.2)
	# 8. Down from the slope of the mountain to the beach.
	c.cam(S.shot(c,Vector2(-43.6,3.2),8.6,line+Vector2(.2,1.6),.2,{"fov":38,"low":true}),S.shot(c,Vector2(-42.6,6.6),3.1,line+Vector2(.3,.1),.2,{"fov":36,"low":true}),5.8,"inout")
	c.focus(line,0,.03)
	kit.bird(w.spot(Vector2(-41.,20.),2.2),w.spot(Vector2(-47.,9.),3.),6.,1.3)
	await c.wait(1.)
	# Down on both knees, bent over them: on one knee he seemed to hop on this slope.
	c.poses["at_shoes"]={"la":Vector3(.16,-.72,.68),"lf":Vector3(-.12,-.72,.68),"ra":Vector3(.16,-.8,.6),"rf":Vector3(-.12,-.8,.6),"spine":.34,"head":.22}
	c.walk(joss,line+Vector2(.70,.0),false,.62)
	await c.wait(3.2)
	c.pose(far[5],"shade",.9)
	await c.wait(.5)
	c.say("o1_7")
	await c.wait(1.)
	c.pose(joss,"at_shoes",1.1)
	c.also(joss,"kneel_low",1.1)
	# 9. And away from him.
	c.cam(S.shot(c,Vector2(-43.2,12.8),2.4,line+Vector2(.4,.2),.25,{"fov":36,"low":true}),S.shot(c,Vector2(-49.5,16.5),7.4,line+Vector2(.8,-1.2),.4,{"fov":40,"low":true}),4.4,"inout")
	at(c,1.4,func():c.pose(far[3],"stand",1.1))
	await c.wait(4.3)

# So many metres up the sand from where the water ends.
static func by_water(c,y:float,up:float)->Vector2:
	var x=FOOT.x+2.2
	while x>FOOT.x-4. and c.w.altitude(Vector2(x,y))>.07:x-=.06
	return Vector2(x+up,y)

# A hole in the clouds just there.
static func beam_over(c,line:Vector2):
	var beam=SpotLight3D.new()
	beam.light_color=Color(1.,.86,.62)
	beam.light_energy=12.
	beam.spot_range=16.
	beam.spot_angle=9.
	beam.spot_angle_attenuation=.7
	beam.shadow_enabled=true
	beam.set_meta("tide",true)
	c.stage.add_child(beam)
	beam.look_at_from_position(c.w.spot(line,9.)+c.w.frame(line).x*3.,c.w.spot(line),c.w.frame(line).z)

# --- seven winters later -------------------------------------------------------
static func evening(c):
	var w=c.w
	var kit=null
	for q in c.stage.get_children():
		if q.get_script()==Kit:kit=q
		elif q.get_script()==Sea or q.has_meta("tide") or str(q.get_meta("probe",""))=="POST":q.queue_free()
	for a in c.actors:a.set_visible(false)
	c.lamps.clear()
	c.light([.06,.0,.0,.0,.95,.0,.1],0,{"exposure":.94})
	kit.low_sun={"dir":Vector2(-1.,-.27),"climb":.10,"color":Color(1.,.62,.30),"energy":2.5,"disc":1.,"over":.10}
	c.fill(.2)
	c.place("amb_shore_night",.16,1.)
	# 10. A tree near the lens, the sun behind it, a sail far out.
	kit.rain=.0
	var tree=Vector2(-38.6,12.95)
	S.clear(c,tree,3.6)
	S.clear(c,Vector2(-35.4,12.6),2.6)
	c.prop("oak",tree,1.35,.7)
	var far=c.boat(Vector2(-49.9,6.),Vector2(0,1),{"lantern":true,"size":.72})
	# Two people sail her, as big as this boat allows.
	for q in [["person",0,"bench"],["villager",2,"row"]]:
		c.board(c.actor(q[0],0,far.p,{"size":.299*.8}),far,q[1],q[2])
	c.sail(far,Vector2(-50.3,9.6),14.,"linear")
	c.cam(S.shot(c,Vector2(-33.9,10.5),2.35,Vector2(-47.,9.9),1.3,{"fov":36,"low":true}),S.shot(c,Vector2(-33.4,11.9),2.8,Vector2(-47.,10.6),1.2,{"fov":36,"low":true}),4.9,"linear")
	c.focus(far,0,.045)
	kit.bird(w.spot(Vector2(-44.,3.5),2.4),w.spot(Vector2(-44.6,18.),3.8),6.2,1.7)
	at(c,.7,func():kit.bird(w.spot(Vector2(-45.5,3.),2.2),w.spot(Vector2(-46.2,18.),3.2),6.4,1.6,2.))
	# The words stand beside the mast, not on it.
	c.view_ui.title_x=.40
	c.title("Seven winters later","",4.)
	await c.wait(4.8)
	c.view_ui.title_x=.5
	# 11. The same man on the shore, a village behind him, one light in his hands.
	S.clear(c,LAST,4.2)
	S.clear(c,LAST+Vector2(.4,-4.),2.4)
	S.Ground.beach(c,[[LAST-Vector2(2.6,0),LAST+Vector2(2.6,0),2.2]],3.)
	c.light([.34,.0,.0,.0,.92,.0,.0],0,{"exposure":1.})
	kit.low_sun={"dir":Vector2(-1.,.10),"climb":.16,"color":Color(1.,.56,.30),"energy":1.7}
	var joss=c.actor("brother",0,LAST,{"face":Vector2(0,1)})
	var row=c.give(joss,.32)
	row.power=1.
	S.stars(c)
	c.cam(S.shot(c,LAST+Vector2(-3.6,8.6),1.5,LAST+Vector2(.3,-1.2),.7,{"fov":36,"low":true}),S.shot(c,LAST+Vector2(-.6,8.),3.4,LAST+Vector2(.2,-2.4),1.7,{"fov":38,"low":true}),6.1,"inout")
	c.focus(joss,0,.02)
	windows(c)
	at(c,.7,func():c.release(joss,1.55))
	await c.wait(.5)
	c.say("o1_8")
	await c.wait(5.5)
	c.stage.set_meta("light",row)
	c.stage.set_meta("kit",kit)

# Far panes that are lit one after the other while the light goes over.
static func windows(c):
	var rows=[]
	var i=0
	for q in c.g.dwellings:
		if q.p.distance_to(c.g.BASE)>12.:continue
		for k in 3:
			var a=PI*.5+(k-1)*.75
			rows.append([q.p+Vector2.from_angle(a)*(S.radius_of(c,q.p)*.92),.42+.05*k,1.+.8*i+.3*k,.15])
		i+=1
	if rows.is_empty():return
	# As warm as every other flame of the village.
	var panes=B.lights(c,rows)
	panes.set_shader_parameter("gain",.45)
	panes.set_shader_parameter("tint",Color("ff8f38"))

# --- with the light ------------------------------------------------------------
# One after the other they notice it, each in their own way, and turn with it as it passes.
static func see_it(c,a,row,i:int):
	await c.wait(.15+.21*((i*4)%11))
	if !c.running():return
	c.look(a,row)
	if i in [1,6]:
		# Two of them go after it for a few steps.
		at(c,.5,func():c.walk(a,a.p+(Vector2(-.3,-1.2) if i==1 else Vector2(.5,-1.5)),i==6,.55 if i==1 else 1.2))
	else:c.pose(a,["look_up","shade","hail","look_up","wave","point"][i%6],.5+.09*i)
	var mine=c.t+6.
	while c.running() and c.t<mine:
		if !a.moving:c.face(a,c.w.coords(row.at))
		await c.wait(.4)

static func flight(c,home:Dictionary,air0:Array,light0:float):
	var w=c.w
	var kit=c.stage.get_meta("kit")
	var old=c.stage.get_meta("light")
	old.goal=.0
	old.power=.0
	var beacon:Vector2=c.g.GATES[0]
	var village:Vector2=c.g.BASE
	# Nobody has lit it yet: no fire at its foot, no star over it.
	S.dim_braziers(c,beacon,4.5)
	for gate in c.g.gates:
		if gate.p.distance_to(beacon)<1. and is_instance_valid(gate.orb) and gate.orb.visible:
			c.hidden_units.append([gate.orb,true])
			gate.orb.visible=false
	# The way over the roofs, high enough for every crown.
	var way=[[LAST+Vector2(.3,-1.2),5.4],[village+Vector2(.9,3.6),5.6],[village+Vector2(-.6,-5.5),5.6],[beacon+Vector2(.6,6.2),5.8],[beacon+Vector2(.4,.6),4.6],[beacon+Vector2(.2,-7.),6.6]]
	var row=c.lamp(way[0][0],way[0][1],.40)
	row.power=1.
	row.first=true
	var curve=Curve3D.new()
	for i in way.size():
		var p:Vector3=w.up(way[i][0])*(w.R+way[i][1])
		var a:Vector3=w.up(way[maxi(0,i-1)][0])*(w.R+way[maxi(0,i-1)][1])
		var b:Vector3=w.up(way[mini(way.size()-1,i+1)][0])*(w.R+way[mini(way.size()-1,i+1)][1])
		curve.add_point(p,(a-b)/6.,(b-a)/6.)
	var whole=curve.get_baked_length()
	var t0=c.t
	var leg={"from":.0,"t":t0,"pace":1.72}
	S.drive(c,c.stage,func():
		if leg.has("last"):
			var k=1.-exp(-(c.t-leg.t)/1.9)
			row.at=leg.last.sample_baked(leg.last.get_baked_length()*k)+w.up(beacon)*.05*sin(c.t*1.3)
		else:row.at=curve.sample_baked(minf(whole,leg.from+(c.t-leg.t)*leg.pace)))
	# The troop of the battle steps out of this picture: it stood there in rows and
	# looked at nobody. In its place the village, and every one of them sees the light.
	var troop=c.hidden_units.size()
	c.clear(village,9.,false)
	var folk=[]
	for q in [["villager",2.3,-.5],["woman",3.4,.7],["child",3.75,.35],["person",4.5,-1.1],["elder",2.9,-2.1],["child",2.,1.9],["woman",-2.5,2.3],["villager",-4.3,2.6],["child",-2.1,2.75],["villager",1.6,-3.4],["old_woman",4.2,2.1]]:
		var p=village+Vector2(q[1],q[2])
		if !w.passable(p):continue
		var a=c.actor(q[0],0,p,{"face":(LAST-p).normalized().rotated(.5*sin(folk.size()*2.3))})
		folk.append(a)
		see_it(c,a,row,folk.size())
	kit.low_sun={"dir":Vector2(-1.,.05),"climb":.15,"color":Color(1.,.55,.32),"energy":1.5}
	c.light([.50,.0,.0,.0,.80,.0,.0],2.,{"exposure":1.08})
	# 12. Behind it, over the village.
	c.cam({"p":row,"h":-1.7,"yaw":.42,"pitch":20,"d":7.6,"fov":42},{"yaw":-.18,"pitch":29,"d":9.6,"h":-1.6},5.5,"inout")
	c.focus(null,0,.0)
	await c.wait(5.5)
	# 13. The beacon nobody has lit. Then back, to where one can do something about it.
	c.cam({"p":beacon+Vector2(.3,1.6),"h":2.1,"yaw":.55,"pitch":20,"d":10.5,"fov":38},{"yaw":.18,"pitch":23,"d":11.5},3.9,"linear")
	# It comes in over the hill and stays above the cold stone: that is the place, and it
	# never flies through the words of the order. High over the palms, then straight down.
	var last=Curve3D.new()
	last.add_point(w.up(beacon+Vector2(1.1,5.2))*(w.R+5.35),Vector3.ZERO,(w.up(beacon)-w.up(beacon+Vector2(.6,5.)))*w.R*.35)
	last.add_point(w.up(beacon)*(w.R+3.6),w.up(beacon)*1.2,Vector3.ZERO)
	leg.t=c.t
	leg.last=last
	# The troop is back at its post before the lens turns home.
	for a in folk:a.set_visible(false)
	for q in c.hidden_units.slice(troop):q[0].visible=q[1]
	c.hidden_units.resize(troop)
	c.task("v1a")
	await c.wait(3.8)
	c.fill(.0)
	c.light(air0,4.4,{"exposure":light0})
	var end=home.duplicate()
	c.focus(null,1.,.0)
	c.cam(null,{"p":end.p,"h":end.h,"yaw":end.yaw,"pitch":end.pitch,"d":end.d,"fov":end.fov},4.6,"soft")
	S.ramp_value(c,4.2,func(k):if kit.low_sun!=null:kit.low_sun.share=1.-smoothstep(.0,1.,k))
	await c.wait(4.6)
