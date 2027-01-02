extends RefCounted
# "Show me". Low over the water past hull after hull, every sail rolled up and tied. Then
# one drops open, and the others follow it like a wave. And then somebody asks a question, and
# behind the sea a light goes up that belongs to none of them.
const S=preload("res://stagecraft.gd")
const K=preload("res://stagecraft_b.gd")
const B=preload("res://broll.gd")
const V=preload("res://shots_sf.gd")
const STILLS=[1.5,4.5,6.5,9.,11.,14.,18.,20.,23.,25.5,28.,31.,34.,37.]
static func run(c):
	var g=c.g
	K.poses(c)
	var n=clampi(int(K.recall(c,"boats8",12)),6,12)
	var bay=S.stage_shore(c,g.BASE)
	var sea:Vector2=bay.sea
	var side:Vector2=bay.side
	S.Ground.beach(c,[[V.off(c,bay.p,sea,.0,side,3.),V.off(c,bay.p,sea,.0,side,7.),2.6]])
	K.hold(c,bay.p,13.)
	# The last light of the day: dark hulls on a dark sea, nobody could count them. It
	# grows lighter when the sails open.
	c.light("blue",0,{"night":.9,"sunset":.32,"exposure":.88})
	c.music("m_still_hope",.6,.8)
	K.air0(c,"amb_harbour1",.16)
	c.fill(.4)
	no_crabs(c)
	no_outlines(c,bay.p)
	# The headland of the last picture is looked for now, not in the middle of the scene.
	var spot=V.lookout(c,g.BASE,13.,2.8,B.sun_side(c))
	# Two long files, bows to the beach, a boat's length of water behind each stern.
	var line=[]
	for i in n:
		var q=V.off(c,bay.berth,sea,1.7+4.8*(i/2)+1.9*(i%2),side,(1.45 if i%2 else -1.35)+.2*sin(i*1.9))
		var b=c.boat(q,-sea,{"sail":.0,"lantern":false})
		var hand=c.actor(["person","villager","woman"][i%3],0,q)
		c.board(hand,b,0,"bench")
		if i%2==0:c.board(c.actor(["child","elder","woman"][i%3],0,q),b,1,"bench")
		line.append({"b":b,"art":signed(c,b),"rope":K.at_the_line(c,b,hand)})
		c.sail(b,V.off(c,q,sea,-1.05),13.,"out")
	var p:Vector2=V.off(c,bay.p,sea,.25)
	var hanne=c.actor("mother",0,p,K.HANNE.merged({"face":sea,"pose":"hips"}))
	var kid=c.actor("child",0,V.off(c,p,sea,-.6,side,-.6),K.PIM.merged({"face":sea}))
	var joss=c.actor("brother",0,V.off(c,p,sea,-.2,side,-2.),{"face":sea})
	var nav=c.actor("navigator",0,V.off(c,p,sea,-.45,side,-2.7),{"face":sea})
	# Two old brothers, far enough apart that everybody knows why.
	var bren=c.actor("elder",0,V.off(c,p,sea,-.2,side,4.3),{"face":sea})
	c.give(bren,.3)
	var dov=c.actor("elder",0,V.off(c,p,sea,-.3,side,7.),{"face":sea,"cloth":Color(.12,.13,.2)})
	c.pose(dov,"fold",.1)
	var folk=[]
	for q in [["villager",.5,-1.1],["woman",1.1,-1.6],["villager",1.5,-.5],["child",1.9,.1],["woman",-1.1,-1.3],["villager",2.3,-1.3],["elder",.3,-2.3],["villager",-1.5,-2.2],["child",.7,-.3]]:
		var who=c.actor(q[0],0,V.off(c,p,sea,q[2],side,q[1]),{"face":sea})
		who.yaw+=c.rng.randf_range(-.22,.22)
		folk.append(who)
	c.place("amb_shore_night",.12)
	c.fire(V.off(c,p,sea,-3.2,side,-1.),1.)
	S.stars(c)

	# 1. At speed: hull after hull, none of them says who it is.
	var far=2.25*n+4.
	c.hand(.45)
	await c.cam(V.see(c,V.off(c,bay.berth,sea,far-3.,side,8.8),2.,V.off(c,bay.berth,sea,far-13.),.4,{"fov":42.,"roll":2.}),V.see(c,V.off(c,bay.berth,sea,11.,side,8.),1.6,V.off(c,p,side,-.2),.6,{"fov":40.}),4.2,"inout")

	# 2. The whole village on the sand, and one woman who wants to see for herself.
	c.hand(.2)
	c.look([hanne,kid],line[n-1].b)
	V.later(c,.2,func():c.say("e8_1"))
	c.cam(V.see(c,V.off(c,p,sea,6.4,side,-15.8),1.4,V.off(c,p,sea,.6,side,-.4),.6,{"fov":38.}),V.see(c,V.off(c,p,sea,2.6,side,-16.4),3.,V.off(c,p,sea,1.8,side,.4),.5,{"fov":38.}),4.2,"linear")
	c.focus(hanne,0,.03)
	await c.wait(4.1)

	# 3. Up from behind them and round to the side, where a sail shows its three lanterns:
	# one after the other, out to where the sea bends away. The music opens with the first.
	c.cam(V.see(c,V.off(c,p,sea,-6.2,side,-4.5),1.9,V.off(c,p,sea,5.),.6,{"fov":38.}),V.see(c,V.off(c,p,sea,-3.,side,-9.2),5.9,V.off(c,p,sea,7.),.0,{"fov":40.}),9.6,"inout")
	c.focus(V.off(c,p,sea,5.),0,.0)
	c.look(folk+[kid,joss,nav,bren],line[0].b)
	c.light("blue",8.4,{"night":.66,"sunset":.62,"exposure":1.1})
	await c.wait(.4)
	c.music("m_end_m08",.6,.4)
	for i in n:
		drop_open(c,line[i].b,line[i].art,-side,1.45,line[i].rope,i<4 or i%3==0)
		if i==0:
			c.pose(hanne,"stand",.8)
			# The first one opens before the words, all of them are open under "three lanterns".
			await c.wait(.9)
			c.say("wonv8")
			await c.wait(.1)
		elif i==2:c.pose(kid,"cheer",.6)
		elif i==4:
			# Not all of them, and not all at once.
			for k in folk.size():
				if k%3!=1:V.later(c,.35*(k%5)+.1*k,func():c.pose(folk[k],["wave","cheer","wave"][k%3],.8))
		await c.wait(.13+.04*(i%2))
	await c.until(func():return c.voice_until+.15<c.t and c.t>=c.move.t0+9.2,10.)

	# 4. The two who don't speak look at the same thing. From behind them on the grass:
	# no headland and no mast before the lens, and the sails they look at in the picture.
	c.hand(.15)
	c.pose(dov,"stand",.6)
	# The village is glad, and nobody is speaking now.
	V.later(c,.4,func():c.effect("crowd_joy",V.off(c,p,side,1.),.95,6.))
	V.later(c,.2,func():c.walk(dov,V.off(c,p,sea,-.25,side,4.95),false,.6))
	V.later(c,3.5,func():
		c.face(dov,sea)
		c.look(bren,dov))
	c.cam(V.see(c,V.off(c,p,sea,-5.4,side,9.4),2.2,V.off(c,p,side,3.),.7,{"fov":38.}),V.see(c,V.off(c,p,sea,-3.9,side,10.9),3.,V.off(c,p,side,2.7),.7,{"fov":38.}),4.9,"linear")
	c.focus(bren,0,.0)
	await c.wait(4.8)

	# 5. The whole bay is a street of lamps. And one man has done the sum.
	c.pose(folk+[kid],"stand",.8)
	c.pose(hanne,"heart",1.)
	c.song_goal=.45
	V.later(c,.35,func():c.say("e8_2"))
	var mid:Vector2=V.off(c,bay.berth,sea,7.)
	c.focus(null,0,.0)
	c.cam({"p":mid,"h":.0,"yaw":c.behind(sea)+1.15,"pitch":24.,"d":19.,"fov":36.,"side":.0},{"yaw":c.behind(sea)+.35,"pitch":46.,"d":31.},5.6,"linear")
	await c.wait(1.)
	await c.until(func():return c.voice_until+.1<c.t,8.)

	# 6. A headland, two small people, an empty sea. Somebody sings the answer, far
	# behind it.
	c.light("blue",0,{"night":.8,"sunset":.5,"exposure":1.06})
	var dir:Vector2=B.sun_side(c)
	var cape:Vector2=spot.p if !spot.is_empty() else B.headland(c,{"near":g.BASE,"dir":dir,"seed":0})
	if !spot.is_empty():dir=spot.dir
	var left=B.left(dir)
	K.hold(c,cape,5.)
	K.hold(c,V.off(c,cape,dir,-7.),5.)
	S.Ground.green(c,[[V.off(c,cape,dir,-1.6),V.off(c,cape,dir,.1),1.5]],3.)
	for a in [[joss,.0],[nav,.72]]:
		a[0].p=V.off(c,cape,dir,-.5,left,-a[1])
		c.face(a[0],dir,true)
		c.pose(a[0],"stand",.0)
		c.look(a[0])
	# No tower and no roof beside the empty sea: the one light is the one that answers.
	S.vacate(c,cape,cape,9.)
	# In the gap between the hills, over open water.
	var answer:Vector2=V.off(c,cape,dir,17.,left,1.6)
	far_rock(c,answer,dir)
	c.card("%d boats are home."%n,["Somebody out there is still singing"])
	c.cam(V.see(c,V.off(c,cape,dir,-12.,left,1.4),2.8,V.off(c,cape,dir,3.),1.6,{"side":.38}),V.see(c,V.off(c,cape,dir,-13.6,left,.9),4.3,V.off(c,cape,dir,3.),1.8,{"side":.42}),5.,"linear")
	c.focus(null,0,.0)
	# Sung words count as speech: nobody talks over them.
	if c.running():
		c.song_goal=.25
		c.sound("song_2a",null,.6)
		c.voice_until=c.t+3.45
	V.later(c,2.,func():c.look([joss,nav],answer))
	await c.wait(3.5)
	await c.say("e8_3","","",.2)

	# 7. Out over the water, towards the one light. That is where we go now.
	c.song_goal=.55
	c.cam(B.horizon(c,V.off(c,cape,dir,1.6,left,3.2),3.,dir.rotated(-.13),{"lift":5.,"fov":34.}),B.horizon(c,V.off(c,cape,dir,4.,left,.6),4.4,dir.rotated(-.17),{"lift":3.6,"fov":34.}),7.,"linear")
	c.focus(null,0,.0)
	await c.wait(.3)
	await c.next("next_8")
	await c.wait(.3)

# Our three lanterns are painted on the cloth from the start: only their light comes up
# when the sail has dropped. The sun of the shipped sail never shows here.
static func signed(c,b)->Dictionary:
	var art=K.painted(c,b)
	sail_at(art,b,.0,null)
	return art

# loud: a dozen sails are heard as a few.
static func drop_open(c,b,art:Dictionary,to:Vector2,secs:float,rope:Dictionary={},loud:bool=true):
	var t0=c.t
	var light=beside(c,b,to,.0)
	K.slip_line(c,rope)
	var heard=!loud
	while c.running() and c.t<t0+secs+.7:
		if !heard and c.t>t0+.2*secs:
			heard=true
			K.cue(c,"sail_drop%d"%(1+c.rng.randi()%3),b,.6)
		sail_at(art,b,(c.t-t0)/secs,light)
		await c.beat
	sail_at(art,b,2.,light)

# k may run past 1: the lanterns come up in cloth that already stands in the wind.
static func sail_at(art:Dictionary,b,k:float,light):
	K.open_sail(b,art,minf(k,1.))
	art.mat.set_shader_parameter("lit",1.)
	var glow=smoothstep(.78,1.4,k)
	art.mat.set_shader_parameter("glim",lerpf(.08,1.,glow))
	if light:light.energy=.8*glow

# The warm light of a sail stands beside the boat. Inside the hull it touched the
# canvas and burnt a white spot into it. to: the way from the boat to the lens.
static func beside(c,b,to:Vector2,energy:float,secs:float=.1):
	var x=1.15*signf(b.node.basis.z.dot(c.w.spot(b.p+to.normalized())-c.w.spot(b.p)))
	var at={"at":b.node.transform*Vector3(.1,.75,x)}
	S.drive(c,b.node,func():at.at=b.node.transform*Vector3(.1,.75,x))
	var row=c.glow(at,energy,Color("ffb35c"),.0,3.2,secs)
	# No sparks of it on the water.
	if row:row.node.light_specular=.0
	return row

# Who answers sits on a rock far out, with a fire on it. It stands still and burns.
static func far_rock(c,p:Vector2,dir:Vector2):
	const HIGH=1.95
	var side=B.left(dir)
	var grey=Color(.20,.20,.24)
	S.skerry(c,p,.6,.85,HIGH,grey)
	S.skerry(c,V.off(c,p,dir,1.,side,1.45),2.3,.65,1.15,grey)
	S.skerry(c,V.off(c,p,dir,.5,side,-1.35),4.1,.5,.6,grey)
	# It has been burning for a while: no sound of a flame that takes.
	c.last_cue["torch_set"]=c.t
	var row=c.fire(p,1.,1.05)
	if row==null:return
	var top=Node3D.new()
	c.stage.add_child(top)
	top.position=c.w.up(p)*(c.w.R+HIGH-.03-row.view.node.transform.origin.length())
	row.holder.reparent(top,false)

# The crabs of the game are drawn for a lens on a hill: beside a child one is as
# long as her arm. The beach is theirs again when the scene is over.
static func no_crabs(c):
	var pool=c.g.tidepools
	if pool==null or pool.crabs==null:return
	S.drive(c,c.stage,func():pool.crabs.visible_instance_count=0)

# The game shows its people through a hill as coloured outlines. Those of the
# village behind the beach stood between the two old men.
static func no_outlines(c,p:Vector2):
	c.clear(p,26.,false)
	var last=[c.t]
	S.drive(c,c.stage,func():
		if c.t<last[0]+.25:return
		last[0]=c.t
		c.clear(p,26.,false))
