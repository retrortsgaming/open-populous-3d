extends RefCounted
# "It did, you know". Grey morning on the hill, everyone asleep where they stopped.
# Then the wind comes over the sea, and the first colour of the day is a sail.
#   1 grey, the cloth hangs     2 a tree by the sea: the wind, the sun, gulls
#   3 along the blue            4 from below, two people under it
#   5 the boats that found the gap dip their sails
#   6 round the hill: everyone is awake and looks up at the three white houses
const S=preload("res://stagecraft.gd")
const M=preload("res://stage_models.gd")
const B=preload("res://broll.gd")
const E=preload("res://early_shots.gd")
const Home=preload("res://stage_home.gd")
const STILLS=[1.,3.4,5.2,6.6,8.8,11.,14.,16.8,18.4,21.,23.8,25.4,28.,30.4,33.,35.5]
# The pole and the cloth of story_props.gd: a tall man's height three times over.
const TALL=1.92
const HIGH=1.766
const CUT=.65
static func run(c):
	var g=c.g
	var top:Vector2=c.w.CROWN
	var p:Vector2=g.mission.pole_spot() if g.mission and g.mission.has_method("pole_spot") else top+Vector2(0,-2.1)
	var view=S.overlook(c,p)
	var side=Vector2(-view.y,view.x)
	# The player's own flag gives its place to the one that fills the lens.
	var pics=g.mission.get("sails") if g.mission else null
	if pics and pics.get("flag") is Dictionary and !pics.flag.is_empty():
		pics.flag.pole.visible=false
		pics.flag.cloth.visible=false
	var stand=S.flag_place(c,top,p)
	p=stand.p
	S.clear(c,p,10.)
	# A watchtower right behind the cloth looks as if the cloth hung on its rail, and
	# one down the slope leans sideways into the last picture.
	for post in c.g.climate.towers:
		if post.p.distance_to(p)>19.:continue
		for o in [post.tower,post.node]:
			if !is_instance_valid(o) or !o.visible:continue
			c.hidden_units.append([o,true])
			o.visible=false
		# Its fire is lit again every frame by the weather: under the ground with it.
		E.bury(c,post.node)
	# Where the last picture is taken: level sand and nothing but sea before it.
	var bay=wide_beach(c,p)
	S.clear(c,bay.p,10.)
	# Nor the strangers of the map, who belong to no list of people: one of them
	# lives on that beach and stood right before the lens.
	var strangers=g.omens.view
	if is_instance_valid(strangers) and strangers.visible:
		c.hidden_units.append([strangers,true])
		strangers.visible=false
	Home.clear(c,p,13.)
	# Grey before the sun.
	c.light("blue",0,{"night":.62,"sunset":.05,"rain":.12,"spring":.0,"exposure":.92})
	c.music("m_still_hope" if c.clip_of("m_still_hope") else "m_open_soft",.5,1.)
	S.place(c,"amb_summit",.2)
	S.Ground.green(c,[[p-S.right_of(stand.yaw)*3.6-S.into(stand.yaw)*1.2,p+S.right_of(stand.yaw)*2.1-S.into(stand.yaw)*.6,1.1]],3.)
	S.pole(c,p,TALL-.12)
	# The shrine belongs behind the cloth, never in front of it.
	var yaw=stand.yaw
	view=S.into(yaw)
	side=Vector2(-view.y,view.x)
	var right=S.right_of(yaw)
	var b:Basis=c.w.frame(p).rotated(c.w.up(p),yaw)
	var cloth=S.banner(c,p,b,HIGH,TALL-.12)
	# The cloth comes three metres long. It is drawn as long as the one people
	# sewed, and its six ties move up the wood with its edge.
	cloth.node.transform.basis*=CUT
	var ties=c.stage.get_children().slice(cloth.node.get_index()+1)
	# Each was wound for the wood lower down, which is thicker: new height, new turn.
	var wood=M.find(c,"flag_pole")
	var girth=func(y):return M.stout(wood,y/TALL,.05/TALL)*TALL+.012
	for j in ties.size():
		var old=HIGH-1.35*[0,7,14,22,29,36][j]/36.
		var now=HIGH-(HIGH-old)*CUT
		ties[j].position+=c.w.up(p)*(now-old)
		if wood.is_empty():continue
		var snug=girth.call(now)/girth.call(old)
		for turn in ties[j].get_children():turn.scale*=Vector3(snug,1.,snug)
	# The watch. Nobody got as far as a bed.
	c.poses["slump"]={"lu":Vector3(.24,.34,1.),"ll":Vector3(-.05,-.5,.86),"ru":Vector3(.3,.5,.94),"rl":Vector3(-.05,-.7,.7),"lt":Vector3(.05,.1,1.),"rt":Vector3(.05,-.1,1.),"la":Vector3(.16,-.7,.6),"lf":Vector3(-.5,-.1,.9),"ra":Vector3(.16,-.7,.6),"rf":Vector3(-.5,-.05,.9),"spine":.46,"head":.62,"turn":.3}
	var watch=[]
	var seats=[Vector2(-3.3,-.1),Vector2(-2.8,-.45),Vector2(3.6,1.0),Vector2(4.0,.2),Vector2(4.4,.5),Vector2(-3.9,2.0)]
	for i in seats.size():
		var q=p+right*seats[i].x-view*seats[i].y
		watch.append(c.actor(["guardian","slinger","slinger","guardian","villager","slinger"][i],0,q,{"face":(view+side*(.5 if i%2 else -.4)).normalized(),"pose":"slump"}))
	var maker=c.actor("woman",0,p+right*3.0-view*.8,{"cloth":Color(.46,.40,.26),"face":right,"pose":"sit"})
	var joss=c.actor("brother",0,p-right*4.7-view*1.1,{"face":right})
	S.stars(c)
	# 1. Stillness. The lens comes up over the grass to people who sleep and a cloth
	# that hangs like washing.
	var h=B.hands(c)
	c.hand(.2)
	var a1={"p":p+right*.4,"yaw":yaw+.62,"pitch":5.,"d":12.6,"h":.8,"fov":34,"side":.02,"rise":.0}
	B.foreground(c,"shrub",-1.,{"shot":a1,"dist":2.,"angle":.40,"hands":h})
	c.focus(p,0,.03)
	c.walk(joss,p-right*2.6-view*.9)
	await c.cam(a1,{"yaw":yaw+.12,"pitch":17.,"d":10.4},3.7,"inout")
	# 2. Somewhere on the coast the wind arrives, and the sun with it.
	c.light("gold",7.,{"night":.0,"sunset":.55,"exposure":.95})
	c.music("mu_end_m03",.72,.8)
	await lone_palm(c,p,1,2.8)
	# 3. Blue, with the sun behind it: a wave, a boat, one white house, two, three.
	h=B.hands(c)
	S.gust(cloth)
	S.fly(c,cloth,"sun",.0,.32,3.)
	# Nobody in this one: only blue, sun and birds, and the lens under it.
	E.show([joss,maker]+watch,false)
	var mid=c.w.spot(p,HIGH-.72*CUT)
	E.startle(c,h,p+view*5.-right*3.,(right*.8+view*.5).normalized(),6,.4,10.,3.2)
	c.focus(mid+b.x*1.,0,.03)
	c.cam({"p":mid+b.x*.45-b.y*.06,"h":.0,"yaw":yaw+.62,"pitch":-5.,"d":7.6,"fov":33.5,"side":-.05,"rise":.0},{"p":mid+b.x*1.45-b.y*.04,"yaw":yaw-.42,"pitch":3.,"d":7.7},7.8,"linear")
	await c.wait(.3)
	c.say("wonv3")
	await c.wait(7.5)
	# 4. She has been awake the whole time. Two small people under a large sail.
	h=B.hands(c)
	E.show([maker,watch[2]],true)
	E.set_at(c,maker,p+right*1.5-view*.8,p-right*.4,"sit")
	E.set_at(c,joss,p+right*.45-view*1.0,p+right*1.5)
	c.look(joss,maker)
	c.look(maker,joss)
	c.focus(maker,0,.03)
	c.cam({"p":p+right*.9-view*.8,"h":.95,"yaw":yaw-1.0,"pitch":2.,"d":8.8,"fov":34,"side":.40,"rise":-.04},{"yaw":yaw-.35,"pitch":19.,"d":11.,"side":.40},6.8,"linear")
	await c.wait(.2)
	c.say("e3_1")
	await c.wait(3.2)
	c.pose(joss,"look_up",1.)
	# The first of the sleepers lifts his head.
	c.face(watch[2],p)
	c.pose(watch[2],"sit",1.4)
	c.also(watch[2],"look_up",1.6)
	await c.wait(3.4)
	# 5. Down on the water, along the line of everyone who found the gap. One after
	# another they dip.
	h=B.hands(c)
	var n=clampi(int(S.memory(c,"boats3",8)),5,9)
	var row=B.begin(c,{"near":bay.berth,"light":""},"")
	var q0:Vector2=B.water(c,row,17.,3.)
	var run0=B.bear(c,q0,B.go(c,q0,row.dir,7.))
	var wide=B.left(run0)
	var boats=[]
	for i in n:
		var q=E.off(c,q0,wide,-2.9 if i%2 else 2.2,run0,1.6+1.85*i+.5*sin(i*2.3))
		var o=c.boat(q,run0,{"size":.98,"lantern":true})
		var who=c.actor(["villager","woman","person"][i%3],0,q)
		c.board(who,o,2)
		boats.append(o)
		h.own(who)
		h.own(o)
		E.voyage(c,o,q,B.go(c,q,run0,3.2),12.)
	c.focus(boats[mini(3,n-1)],0,.02)
	c.cam(E.from_to(c,E.off(c,q0,wide,-11.,run0,-3.),1.5,E.off(c,q0,wide,.0,run0,5.),.5,{"fov":34}),E.from_to(c,E.off(c,q0,wide,-12.5,run0,3.6),7.4,E.off(c,q0,wide,.8,run0,9.),.2,{"fov":34}),5.6,"linear")
	await c.wait(.6)
	for o in boats:
		dip(c,o)
		await c.wait(.36)
	await c.wait(5.-.36*n)
	# 6. Behind the sail again and up over it. The wind has woken them all, and they
	# look where the voice is: at three white houses on a hem.
	h=B.hands(c)
	var far=E.clear_side(c,p,4.5,view)
	E.show(watch,true)
	E.set_at(c,joss,E.off(c,p,far,.9,B.left(far),-3.2),p,"look_up")
	E.set_at(c,maker,E.off(c,p,far,.7,B.left(far),-3.9),p,"look_up")
	for i in watch.size():wake(c,watch[i],p,[-1.,1.3,-2.,-2.,.4,2.6][i],.0 if i==4 else .9)
	c.focus(null,0,.0)
	c.card("%d boats found the gap."%n,["The sailmaker","The families on the beach"])
	var fs=B.left(far)
	c.cam(E.from_to(c,E.off(c,p,far,-9.8,fs,.8),3.6,p,1.7,{"fov":34,"side":.10}),E.from_to(c,E.off(c,p,far,-10.5,fs,-1.),16.,E.off(c,p,far,9.,fs,.0),.5,{"fov":36,"side":.18}),9.4,"inout")
	await c.wait(.7)
	await c.next("next_3")
	await c.wait(1.2)

# After a cut nobody sleeps any more. late -1: on his feet already, -2: sits and
# looks up. Otherwise he gets up that many seconds from now and, on the open side, takes a few steps.
static func wake(c,a,p:Vector2,late:float,far:float):
	E.set_at(c,a,a.p,p,"stand" if late==-1. else "sit")
	c.also(a,"look_up",.0)
	a.snap_pose()
	if late<.0:return
	await c.wait(late)
	c.pose(a,"stand",1.1)
	await c.wait(1.2)
	if far>.0:await c.walk(a,a.p.move_toward(p,far))
	c.face(a,p)
	c.pose(a,"look_up",.9)

# One whole palm by the sea, sharp, before a bright waterline. The lens slides past
# it a little higher than its crown: B.lone_tree looks up at a tree from so near
# that only half of it is in the picture.
static func lone_palm(c,near:Vector2,seed0:int,secs:float=5.2,deep:float=3.6):
	var h=B.hands(c)
	var o=B.begin(c,{"near":near,"light":"","secs":secs,"seed":seed0,"flip":true},"")
	var q:Vector2=B.headland(c,o,deep)
	var tall=1.8
	c.clear(q,3.4)
	B.plant(c,h,"palm",q,tall,.6,-.10)
	var side=B.left(o.dir)*o.sign
	var foot=maxf(.0,c.w.altitude(q))
	var shots=[]
	for k in 2:
		var eye=B.go(c,B.go(c,q,-o.dir,5.+.5*k),side,[.75,1.8][k])
		B.open_way(c,eye,eye,o.dir,5.4)
		var up:float=foot+tall*[1.12,1.25][k]-maxf(.0,c.w.altitude(eye))
		shots.append(B.horizon(c,eye,up,o.dir.rotated([-.03,.05][k]*o.sign),{"sun":7.5-1.5*k,"lift":[3.,2.4][k],"fov":34.}))
	B.pass_by(c,h,q,o,8.5,5,foot+1.9)
	c.focus(c.w.spot(q,tall*.7),.0,.02)
	await c.cam(shots[0],shots[1],secs,"inout")

# Of the beaches all round the island the one with the most open water before it.
static func wide_beach(c,p:Vector2)->Dictionary:
	var best=-1.
	var near=p
	for k in 8:
		var bay=S.stage_shore(c,p+Vector2.from_angle(k*TAU/8.)*20.,4.,12.,false)
		var free=.0
		for x in range(-6,7):
			for d in [4.,6.,8.,10.,12.]:
				if c.w.altitude(bay.berth+bay.sea*d+bay.side*x*1.4)<-.2:free+=1.
		if free>best+.5:
			best=free
			near=bay.p
	return S.stage_shore(c,near,4.,8.)

const Sailcloth=preload("res://sailcloth.gd")
# The whole sail comes down to the boom's rope and the mast bows with it: a dip
# that is read across a mile of water. It stays down for a breath.
static func dip(c,o):
	var t0=c.t
	var level:Basis=o.hull.basis
	while c.running() and c.t<t0+3. and is_instance_valid(o.sheet):
		var k=smoothstep(.0,.9,c.t-t0)*(1.-smoothstep(1.8,3.,c.t-t0))
		Sailcloth.show(o.sheet,1.-.95*k)
		o.hull.basis=Basis(Vector3.RIGHT,-.24*k)*level
		await c.beat
	if is_instance_valid(o.sheet):
		Sailcloth.show(o.sheet,1.)
		o.hull.basis=level
