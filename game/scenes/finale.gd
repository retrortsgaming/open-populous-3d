extends RefCounted
# "Move up on the bench". Everybody who was helped sends up a light, and the
# last picture is an empty house with a lamp somebody has left burning.
# Every cut lands on a bar of mu_finale (72 BPM): 26, 42, 55, 72, 82.
const S=preload("res://stagecraft.gd")
const K=preload("res://broll.gd")
const M=preload("res://stage_m10.gd")
const H=preload("res://stage_home.gd")
const Clear=preload("res://clear_sky.gd")
const Way=preload("res://stage_way.gd")
const STILLS=[1.,4.5,6.5,8.6,10.5,16.,18.5,25.,27.5,33.,35.5,41.,43.5,48.,50.,54.,56.5,61.,63.,70.,73.,77.,80.5,83.5,85.,88.,90.6,92.5,94.5,97.]
static func run(c):
	S.M.ready(c,["bench_table","two_door_house","drum"])
	var g=c.g
	var w=c.w
	var bay=S.stage_shore(c,g.BASE)
	var sea:Vector2=bay.sea
	var side:Vector2=bay.side
	var p:Vector2=bay.crest
	# The whole festival ground at once, before anything stands on it.
	S.Ground.beach(c,[[p-side*3.6,p+side*4.6,3.],[p,p-sea*4.6+side*1.2,3.4]])
	H.clear(c,p,15.)
	# The bare hook of the scene before, set again on the ground of this one.
	for o in c.stage.get_children():
		if o.has_meta("post"):o.queue_free()
	var post:Vector2=p-side*.95-sea*.1
	S.hook(c,post,c.dir_yaw(side),.98)
	c.light("night",0,{"night":.94,"sunset":.1,"exposure":1.1})
	c.fill(.7)
	c.hand(.2)
	var t0=c.t
	c.music("mu_finale",.8,.3)
	S.place(c,"amb_shore_night",.14)

	# 1. Down past the third lantern: a fire, two men, and behind them a dark coast.
	# Straight on from the scene before: no long black between the two.
	c.fade(.0,.35)
	var hearth=c.fire(p+sea*.1+side*1.2,.55)
	# From up here a crab in the foam looked as wide as a man.
	preload("res://stage_way.gd").hide(c,c.g.board.get_node_or_null("Sand crabs"))
	var joss=c.actor("brother",0,p-side*.12,{"face":sea,"pose":"look_up"})
	var tam=c.actor("younger",0,p+side*.26+sea*.05,{"face":sea,"pose":"look_up"})
	var third=S.aloft(c,p+sea*2.6+side*.2,3.9,.5,.42)
	for q in [[4.6,-1.4,5.8],[5.4,1.7,6.5]]:S.aloft(c,p+sea*q[0]+side*q[1],q[2],.46,.5)
	H.easy(c)
	c.look([joss,tam],third)
	var spot=house_place(c,p+side*4.4,sea,p)
	var nellhome=H.flat_spot(c,p-sea*3.7-side*2.5,1.,[[spot.p,1.3],[p,1.9]],3.)
	var nf:Vector2=(p+sea*1.4-nellhome).normalized()
	var nr=Vector2(nf.y,-nf.x)
	var nellhouse=H.lodge(c,nellhome,c.dir_yaw(nf),1.)
	c.focus(third,0,.02)
	# She is heard before she is seen.
	M.after(c,4.3,func():c.say("f_nell"))
	var from1=M.line(c,M.off(c,p,side,-1.6,sea,9.4),8.2,M.off(c,p,sea,.4),1.5,{"fov":37})
	var to1=M.line(c,M.off(c,p,side,2.6,sea,12.6),4.2,M.off(c,p,sea,-.6),1.6,{"fov":36})
	open_air(c,from1,to1,5.2,[],true)
	await c.cam(from1,to1,5.2,"soft")

	# 2. Behind them a door opens. Seven children, seven lights.
	var nell=c.actor("mother",0,nellhome+nf*1.5,{"face":nf})
	var kids=[]
	for i in 3:kids.append(c.actor("child",0,nellhome+nf*(1.3+.1*i)+nr*[-.5,.55,.95][i],{"face":nf,"size":.17+.012*i}))
	c.glow(nellhome+nf*1.05,1.2,Color("ffb066"),.55,3.4,.1)
	c.sound("door_open",nellhome,.3)
	# Three in their hands, four lit on the grass beside them. They leave one by one.
	for i in 3:
		var who=[kids[1],nell,kids[2]][i]
		c.give(who,.36 if who==nell else .3)
		M.after(c,.1+.6*i,func():c.release(who))
	for i in 4:
		var l=S.aloft(c,nellhome+nf*[1.2,1.2,1.5,1.9][i]+nr*[-1.2,-1.8,1.4,1.9][i],.0,.36,.95)
		l.born=-1.
		M.after(c,.35+.55*i,func():l.born=c.t)
	c.look([nell]+kids)
	c.pose(kids[0],"point",.6)
	S.stars(c,[nell]+kids)
	M.show([joss,tam],false)
	c.focus(nellhome,0,.03)
	await c.cam(M.line(c,nellhome+nf*6.6-nr*8.8,1.7,nellhome+nf*.8,.9,{"fov":35,"side":.28}),M.line(c,nellhome+nf*9.6-nr*7.4,3.6,nellhome+nf*.6,1.3,{"fov":36,"side":.28}),4.,"linear")
	await H.at(c,t0,9.2)
	M.show([joss,tam],true)

	# 3. Along the houses. Every door sends one up.
	var row=H.street(c,p-sea*9.)
	var a:Vector2=row.dir
	var f:Vector2=row.front
	# The lens has the street's right hand on its right.
	if Vector2(cos(row.yaw),-sin(row.yaw)).dot(a)<.0:a=-a
	var o:Vector2=row.p
	S.Ground.green(c,[[o-a*5.6+f*.6,o+a*5.6+f*.6,1.9]])
	H.clear(c,o+f*1.5,11.)
	for x in [-4.6,.0,4.6]:H.lodge(c,o+a*x-f*.5,row.yaw,1.)
	for x in [-4.6,.0,4.6]:c.glow(o+a*x+f*.75,.95,Color("ffab57"),.6,3.,.1)
	var hild=c.actor("woman",0,o-a*4.85+f*1.15,{"cloth":Color(.05,.09,.26),"face":f})
	var per=c.actor("person",0,o-a*4.35+f*1.2,{"cloth":Color(.24,.22,.17),"face":f})
	var osk=c.actor("person",0,o+f*1.2,{"cloth":Color(.19,.20,.05),"face":f})
	var corin=c.actor("person",0,o+a*2.75+f*2.4,{"cloth":Color(.05,.11,.2),"face":f})
	if str(S.memory(c,"saved5","both"))=="mast":wraps(c,corin)
	for who in [per,osk,corin]:c.give(who,.4)
	var quiet=[]
	for q in [[-2.6,1.5,"villager"],[-2.15,1.35,"child"],[1.7,1.55,"mother"],[2.2,1.3,"child"],[-6.4,1.4,"elder"],[6.75,1.5,"woman"],[7.2,1.35,"villager"]]:
		var one=c.actor(q[2],0,o+a*q[0]+f*q[1],{"face":f})
		quiet.append(one)
		if q[2]!="child":c.give(one,.38)
	H.easy(c,[hild,quiet[1],quiet[3]])
	c.look(hild,per)
	S.stars(c,[hild,per])
	# It leaves crooked, exactly as she says.
	c.release(per)
	M.after(c,1.,func():c.say("f_hild"))
	M.after(c,3.2,func():c.release(quiet[0]))
	M.after(c,4.6,func():c.release(quiet[4]))
	c.lanterns(16,{"p":o-f*5.-a*5.,"r":4.,"over":7.,"from":"land","size":.55,"lift":.7})
	c.focus(null,0,.025)
	await c.cam(M.line(c,o-a*9.5+f*7.4,2.6,o-a*3.6+f*.6,.9,{"fov":35}),M.line(c,o-a*3.4+f*10.4,3.7,o-a*2.4+f*.4,1.5,{"fov":36}),7.9,"linear")
	# 4. From behind the roofs: what they see. Their own lights going out over the sea.
	await H.at(c,t0,17.1)
	c.release(osk)
	M.after(c,1.3,func():c.say("f_osk"))
	M.after(c,2.9,func():c.release(quiet[2]))
	M.after(c,3.6,func():c.release(corin))
	M.after(c,5.2,func():
		c.say("f_corin")
		c.release([quiet[5],quiet[6]]))
	c.lanterns(22,{"p":o+f*8.,"r":5.,"over":7.,"early":9.3,"from":"land","size":.55,"lift":.8})
	c.focus(o+f*1.2,0,.03)
	var from4=M.line(c,o+a*7.6-f*7.6,3.2,o+a*1.6+f*2.,.9,{"fov":36})
	var to4=M.line(c,o+a*1.4-f*10.6,6.4,o+a*1.+f*4.,1.6,{"fov":38})
	open_air(c,from4,to4,8.8,[[osk,1.05],[quiet[2],3.95],[corin,4.65],[quiet[5],6.9],[quiet[6],6.9],[per,-8.],[quiet[0],-4.],[quiet[4],-2.]])
	await c.cam(from4,to4,8.8,"linear")

	# 5. The long table. Two old men, one lantern.
	await H.at(c,t0,26.)
	for who in [nell,hild,per,osk,corin]+kids+quiet:c.dismiss(who)
	var feast=H.flat_spot(c,p-sea*4.6+side*2.6,1.7,[[spot.p,1.5],[p,1.6],[nellhome,1.4]],8.)
	S.Ground.green(c,[[feast,feast,1.9]],3.)
	H.clear(c,feast,5.)
	var look0=S.open_side(c,feast,.8,c.dir_yaw(sea),5.)
	var board=H.table(c,feast,look0,2.4)
	# From end to end of it, both benches and the boots before them, and the fire.
	S.Ground.level(c,[[feast-board.ax*1.1+board.az*.3,feast+board.ax*1.1+board.az*.3,1.7],[feast,feast-board.az*1.9+board.ax*2.1,1.1]],c.w.altitude(feast),4.5)
	var bonfire=c.fire(feast-board.az*1.9+board.ax*2.1,.7)
	var dov=c.actor("elder",0,feast,{"cloth":Color(.16,.2,.24),"face":board.az})
	var bren=c.actor("elder",0,feast,{"face":board.az})
	# Both on one bench: the long table is two of them, end to end.
	H.seat(c,board,dov,.64,1.,true)
	H.seat(c,board,bren,1.02,1.,true)
	var guests=[]
	for q in [[.34,-1.,"woman"],[1.32,-1.,"villager"],[2.,-1.,"child"],[3.,-1.,"mother"],[3.15,1.,"villager"]]:
		var one=c.actor(q[2],0,feast)
		H.seat(c,board,one,q[0],q[1])
		guests.append(one)
	S.stars(c)
	var pair:Vector2=(dov.p+bren.p)*.5
	# It is in Dov's hands. Bren takes it over, and then it may go.
	var both=c.give(dov,.36)
	c.also(dov,"offer",.0)
	dov.snap_pose()
	c.look(guests+[bren],dov)
	c.look(dov,both)
	M.after(c,1.1,func():c.say("f_dov"))
	M.after(c,3.7,func():c.say("f_bren"))
	M.after(c,3.5,func():c.also(bren,"offer",.7))
	M.after(c,4.2,func():
		c.look(bren,both)
		hand_over(c,both,dov,bren,.8))
	M.after(c,5.6,func():
		both.born=c.t
		both.speed=.8
		both.free=true
		c.look([dov,bren]+guests,both))
	M.show([joss,tam],false)
	c.focus(pair,0,.04)
	await c.cam(M.line(c,feast+board.az*7.4-board.ax*5.6,2.,feast,.6,{"fov":34,"side":-.3}),M.line(c,feast+board.az*7.8+board.ax*1.2,3.4,feast,1.2,{"fov":35,"side":-.3}),8.,"linear")

	# 6. Hanne at the sea door, seen from the water. The other door lights by itself.
	await H.at(c,t0,34.2)
	for who in [dov,bren]+guests:c.dismiss(who)
	H.clear(c,spot.p,6.)
	board.node.visible=spot.p.distance_to(feast)>4.
	bonfire.power=.6
	# Level all round its walls, or its foot hangs out over the beach.
	S.Ground.spot(c,spot.p,1.5,2.,c.w.altitude(spot.p))
	var home=H.two_doors(c,spot.p,spot.yaw,1.12)
	# The sea door stands wide open. The other one is shut, still, straight behind it.
	H.swing(c,home,0,150.)
	H.tread(c,spot.p,spot.p,1.15)
	# The finished house has its own doorstep.
	if S.M.find(c,"two_door_house").is_empty():S.step_plank(c,home.step+home.front*.02,spot.yaw,.9)
	var hanne=c.actor("mother",0,home.step+home.front*.5-home.right*1.5,{"cloth":Color(.13,.15,.2),"size":.283,"face":home.front})
	c.give(hanne,.42)
	S.stars(c,[hanne])
	S.shadow(c,spot.p,spot.yaw,Vector2(2.6,2.6),.5)
	# A fire indoors from the start: behind the open door it is warm, never white.
	c.glow(home.xf*Vector3(.12,.30,-.25),.75,Color("ff9a45"),.0,1.5,.05)
	home.pane.emission_energy_multiplier=.8
	c.release(hanne)
	M.after(c,2.,func():c.say("f_hanne"))
	M.after(c,5.6,func():
		# Somebody has come home by the back way.
		c.glow(home.xf*Vector3(0,.5,-.5),.18,Color("ffa654"),.0,2.4,.5)
		home.pane.emission_energy_multiplier=1.4
		c.sound("door_open",home.back,.2)
		H.swing(c,home,1,64.,1.5))
	M.after(c,6.4,func():c.face(hanne,(home.right*1.5-home.front*.7).normalized()))
	c.focus(home.step,0,.03)
	await c.cam(M.line(c,home.step+home.front*13.5+home.right*4.4,1.8,home.step,1.4,{"fov":35,"side":.6}),M.line(c,home.step+home.front*10.8+home.right*.4,2.4,home.step,1.,{"fov":33,"side":.62}),8.,"soft")

	# 7. The new shore across the water. Dark, and one red light.
	await H.at(c,t0,42.2)
	M.show([joss,tam],true)
	var kind=bool(S.memory(c,"boy7",true))
	var far=S.stage_shore(c,g.RED)
	H.clear(c,far.p,13.)
	var fp:Vector2=far.p.lerp(far.edge,.25)
	var out:Vector2=far.sea
	var fs:Vector2=far.side
	S.Ground.beach(c,[[fp-fs*5.6,fp+fs*5.6,2.]])
	var ask=c.actor("child" if kind else "guardian",1,fp,{"face":out,"size":.2,"cloth":Color(.4,.028,.02)} if kind else {"face":out})
	if kind:ask.set_pose("hold",.0)
	c.give(ask,.36).red=true
	var shore=[]
	for i in 15:
		var x=(i-7)*.86+.18*sin(i*5.1)
		if x>-1.7 and x<.7:x+=signf(x+.5)*1.6
		var q=fp+fs*x-out*(.25+.35*absf(sin(i*2.3)))
		# The coast bends away: back onto the land, and closer together if need be.
		for k in 40:
			if w.altitude(q)>=.06 and shore.all(func(o):return o.p.distance_to(q)>.42):break
			q=q-out*.3 if k%8<6 else q.lerp(fp-out*(.4+.2*(i%4)),.3)
		var one=c.actor(["villager","woman","slinger","mother","guardian","child","elder"][i%7],1,q,{"face":out})
		# Three have none: they only watch.
		if !(i in [1,5,10]):c.give(one,.3,false).red=true
		shore.append(one)
	var drummer=c.actor("old_woman",1,fp-out*1.2-fs*1.55,{"cloth":Color(.55,.54,.5),"size":.262,"face":out,"pose":"sit"})
	drum(c,drummer.p+fs*.36+out*.08)
	# What they can see from here: a whole coast already in the air.
	c.lanterns(110,{"p":fp+out*24.,"r":13.,"over":3.,"size":.8,"lift":.55,"thin":.15})
	S.stars(c)
	c.look([ask]+shore,fp+out*22.)
	c.fill(.45)
	M.after(c,1.,func():c.say("f_boy" if kind else "f_soldier"))
	M.after(c,5.,func():
		c.say("f_goes")
		c.release(ask,1.25))
	# Then everybody in their own time, from him outwards: who, and when it leaves.
	c.poses["let_low"]={"la":Vector3(.17,.08,.96),"lf":Vector3(-.3,.5,.8),"ra":Vector3(.17,.08,.96),"rf":Vector3(-.3,.5,.8),"head":-.2}
	c.poses["let_high"]={"la":Vector3(.2,.9,.42),"lf":Vector3(-.16,1.,.12),"ra":Vector3(.2,.9,.42),"rf":Vector3(-.16,1.,.12),"head":-.5,"spine":-.1}
	var line=range(15).filter(func(i):return !(i in [1,5,10]))
	line.sort_custom(func(i,j):return absf(i-6.6)+3.4*chance(i)<absf(j-6.6)+3.4*chance(j))
	for n in line.size():
		var i:int=line[n]
		# The last two forget to let go, for looking at the others.
		let_one(c,shore[i],7.2+.3*n+.22*chance(i+20)+(.9 if n>=line.size()-2 else .0),["let_low","raise","let_high","raise"][int(chance(i+40)*3.99)],.8+.5*chance(i+60))
	# One light and three lanterns are heard, the other ones only seen.
	M.after(c,5.3,func():
		for k in ["lamp_light","lantern_go"]:c.last_cue[k]=c.t+8.
		c.sound("lamp_light1",fp,.3))
	for q in [6.05,7.9,9.7]:M.after(c,q,func():c.sound("lantern_go2",fp,.32))
	c.focus(null,0,.02)
	await c.cam(M.line(c,fp-out*8.4-fs*4.4,1.7,fp+out*2.,.7,{"fov":34}),M.line(c,fp-out*11.-fs*.6,4.2,fp+out*5.,1.2,{"fov":36}),6.7,"linear")
	# 8. Then red ones, all along the new land, and the water has them too.
	c.pose(shore[5],"point",.7)
	c.pose([shore[1],shore[10]],"look_up",1.4)
	# First his, then theirs, and only then the ones from behind the beach.
	M.after(c,.3,func():c.lanterns(70,{"early":-2.4,"p":fp-out*8.,"r":7.,"over":2.4,"free":[fp,5.],"red":true,"from":"land","size":.62,"lift":1.9,"wind":out*.3,"thin":.15}))
	c.focus(null,0,.02)
	await c.cam(M.line(c,fp+out*8.-fs*6.,.8,fp,.8,{"fov":35}),M.line(c,fp+out*13.-fs*1.4,2.8,fp,2.6,{"fov":38}),5.9,"linear")

	# 9. Everyone. The water carries it twice.
	await H.at(c,t0,55.)
	for who in [ask,drummer]+shore:c.dismiss(who)
	# The song of the film, not an effect: as clear as words are.
	c.sound("mu_song3",null,.95)
	var voices=c.streams.back() if c.running() and !c.streams.is_empty() else null
	c.fill(.6)
	c.face(hanne,home.front,true)
	joss.p=p-side*.12+sea*.3
	tam.p=p+side*.26+sea*.35
	c.face(joss,(sea+side*.12).normalized(),true)
	c.face(tam,(sea-side*.45).normalized(),true)
	H.tread(c,p+sea*.1,p+sea*3.1+side*.5,1.15)
	c.poses["carry"]={"la":Vector3(.2,-.98,.06),"lf":Vector3(-.3,-.5,.86),"ra":Vector3(.2,-.98,.06),"rf":Vector3(-.3,-.5,.86),"head":.02}
	c.look([joss,tam])
	c.pose(joss,"easy",.05)
	c.pose(tam,"carry",.05)
	for who in [joss,tam]:who.snap_pose()
	c.give(tam,.36)
	var valley=c.crowd(26,p-sea*.35,4.2,{"face":sea,"lantern":.0,"inner":.75,"gap":.42,"arc":[(-sea).angle()-1.5,(-sea).angle()+1.5]})
	for who in valley:
		if who.p.distance_to(post)<.45:who.p=post+(who.p-post).normalized()*.45
	for i in valley.size():
		if i%2==0:c.give(valley[i],.38)
	H.easy(c,valley)
	board.node.visible=true
	bonfire.power=.5
	hearth.power=.4
	var more=c.fire(p-side*3.2-sea*.6,.7)
	var fleet=clampi(int(S.memory(c,"boats3",9))/2+int(S.memory(c,"boats8",12))/2,5,10)
	var masts=[]
	for i in fleet:
		# Bows to the beach, with a lane between them for the lens.
		var hand=1. if i%2 else -1.
		var b=c.boat(bay.berth+sea*(2.2+3.5*(i/2)+.5*(i%2))+side*hand*(3.1+.75*(i/2)),(-sea-side*hand*.45).normalized(),{"sail":1.})
		masts.append(b.p)
		for k in 2:c.board(c.actor(["person","woman","villager","mother","elder"][(i*2+k)%5],0,b.p),b,k)
	S.stars(c)
	sing(c,t0+55.)
	c.release(tam)
	M.after(c,2.6,func():
		H.dim(c,bonfire,1.,4.5)
		H.dim(c,hearth,.6,4.5)
		c.pose(joss,"look_up",1.8)
		c.release(valley.filter(func(q):return q.serial%4<2)))
	# The way the lens takes: a few pass close by, not a dozen.
	var path=[p+sea*7.,p+sea*11.,p+sea*15.,p+sea*19.]
	var sky={"eye":w.spot(p+sea*19.+side*.4,9.6),"aim":w.spot(p+sea*1.,3.6),"fov":47.,"age":9.8}
	M.after(c,4.,func():c.lanterns(masts.size()*3,{"points":masts,"over":2.4,"size":.62,"thin":.18,"lens":path}))
	c.lanterns(180,{"p":p-sea*9.,"r":8.,"from":"land","over":12.,"size":.68,"thin":.28,"lens":path})
	c.focus(null,0,.02)
	await c.cam(M.line(c,p+sea*8.8+side*1.1,2.9,p,.9,{"fov":34}),M.line(c,p+sea*15.2-side*.3,6.4,p-sea*.6,1.9,{"fov":40}),6.9,"linear")
	# 10. Up among them, higher than the trees, higher than the smoke.
	await H.at(c,t0,62.)
	c.lanterns(300,{"p":p-sea*1.,"r":15.,"over":9.,"from":"land","size":.68,"thin":.28,"lens":path,"sky":sky})
	c.release(valley.filter(func(q):return q.serial%4>=2))
	c.pose(valley.filter(func(q):return q.serial%5==0),"look_up",1.5)
	# Over open water they are in the air already: none begins where nobody is.
	sky=sky.merged({"age":15.6},true)
	c.lanterns(130,{"p":p+sea*7.,"r":13.,"over":7.,"early":7.6,"from":"sea","size":.6,"thin":.26,"lens":path,"sky":sky})
	if bool(S.memory(c,"quiet6",true)):
		# Two red lookouts who held their arrows send theirs from their hill.
		c.lanterns(2,{"p":p-sea*7.+side*5.,"r":1.4,"over":2.,"size":.8,"red":true})
	await c.cam(M.line(c,p+sea*20.-side*3.,3.4,p,2.4,{"fov":42}),M.line(c,p+sea*21.+side*2.5,11.,p+sea*1.,3.6,{"fov":46}),9.6,"linear")

	# 11. Keep rising until the world is round.
	await H.at(c,t0,71.6)
	var middle:Vector2=(g.BASE+w.CROWN)*.5
	c.light("night",3.,{"night":1.,"sunset":.0,"exposure":.98})
	c.focus(null,0,.0)
	c.fill(.0)
	# The town keeps its fires until the picture is dark. The game puts them out
	# all at once for a lens this high.
	var town={"on":true}
	keep_fires(c,p,town)
	# From this high a fire is one more light, not a white hole.
	for q in [bonfire,more,hearth]:H.dim(c,q,.15,2.5)
	# Nine places, in the order we came to them.
	var spots=[Vector2(-14,6),Vector2(-6,17),Vector2(3,-3),Vector2(12,11),Vector2(20,0),Vector2(9,-14),Vector2(-6,-16),Vector2(-19,-8),Vector2(-27,13)]
	for i in spots.size():
		var q:Vector2=middle+spots[i]
		q.y=clampf(q.y,-w.latitude_cap+4.,w.latitude_cap-4.)
		M.after(c,1.4+i*.7,func():c.lanterns(6,{"p":q,"r":1.8,"over":.4,"size":1.3,"lift":.02,"wind":Vector2.ZERO}))
	c.cam({"p":p,"h":1.,"yaw":c.behind(-sea)+.5,"pitch":44.,"d":30.,"fov":42,"side":.0,"rise":.0},{"p":middle,"h":-w.R*.97,"yaw":c.behind(-sea)-.2,"pitch":74.,"d":w.R*3.5,"fov":36},9.9,"in")
	await H.at(c,t0,81.2)
	c.fade(1.,.8)

	# 12. Blue hour. The same place, the same two people, cold ashes.
	await H.at(c,t0,82.1)
	town.on=false
	M.gone(c,c.boats.duplicate())
	board.node.visible=false
	for who in c.actors.duplicate():
		if who!=joss and who!=tam:c.dismiss(who)
	for s in c.swarms:
		s.goal=.0
		s.gain=.0
	H.gone(c,[bonfire,more])
	H.cold(c,hearth)
	home.node.visible=true
	H.swing(c,home,1,64.)
	nellhouse.visible=true
	c.lamps=c.lamps.filter(func(q):return false)
	c.light("first",0,{"night":.42,"sunset":.62,"exposure":1.04})
	c.light("dawn",14.)
	c.fill(.6)
	S.smoke(c,p+sea*.1+side*1.2,2.4,.5,.3)
	joss.p=p-side*.2
	tam.p=p+side*.3+sea*.03
	c.face([joss,tam],sea,true)
	c.look([joss,tam])
	c.pose([joss,tam],"sit",.05)
	for who in [joss,tam]:who.snap_pose()
	# A few of last night's are still up there, very small.
	for k in 5:S.aloft(c,p+sea*(15.+2.6*k)+side*(-5.+2.7*k),5.+.7*((k*3)%4),.34,.1)
	var dawn=K.hands(c)
	M.gulls(c,dawn,p+sea*9.+side*7.,(-side+sea*.15).normalized(),13.,7.,2.6,3)
	c.focus(null,0,.02)
	c.fade(.0,.8)
	M.after(c,2.4,func():c.pose(tam,"easy",.9,.8))
	await c.cam(M.line(c,p-sea*8.4+side*4.6,1.6,p+sea*3.,.9,{"fov":34}),M.line(c,p-sea*9.6-side*.6,3.3,p+sea*3.5,.8,{"fov":35}),3.9,"linear")
	# He walks. The other one stays a second longer, and follows. The day comes over them.
	joss.token+=1
	c.pose(joss,"easy",.6,.8)
	c.walk(tam,p-sea*4.4+side*1.9)
	M.after(c,1.,func():c.walk(joss,p-sea*3.8+side*1.5))
	M.after(c,3.2,func():c.fade(1.,.4))
	await c.cam(M.line(c,p+sea*11.+side*5.5,.8,p-sea*.6,.9,{"fov":35}),M.line(c,p+sea*14.-side*1.,3.6,p-sea*2.,1.2,{"fov":36}),3.6,"linear")

	# 13. Hanne's house, morning, both doors open. Nobody in the picture. The last
	# words of the story come from somewhere behind it, where the dishes are.
	await H.at(c,t0,89.7)
	for who in [joss,tam]:who.set_visible(false)
	H.gone(c,[hearth])
	c.lamps=c.lamps.filter(func(q):return false)
	for q in c.glows:q.energy=.0
	c.light("dawn",0,{"night":.12,"sunset":.8,"exposure":.96})
	c.light("late",40.,{"night":.0})
	home.pane.emission_energy_multiplier=.05
	H.stand_lamp(c,home.table,.34)
	c.glow(home.table,1.15,Color("ffa850"),.12,1.9,.1)
	H.prints(c,[home.step+home.front*.3,home.step+home.front*1.1+home.right*.12,home.step+home.front*1.8-home.right*.1],.24,.115).material_override.set_shader_parameter("sheen",.0)
	H.tread(c,home.step+home.front*.2,home.step+home.front*3.6+home.right*.3,.75)
	S.place(c,"amb_shore_night",.1)
	c.hand(.12)
	var last=S.shot(c,home.step+home.front*10.5+home.right*2.6,3.,home.step+home.front*.2,.6,{"fov":34,"side":.36})
	c.cam(last,S.shot(c,home.step+home.front*5.9+home.right*.0,1.25,home.step+home.front*.2,.5,{"fov":34,"side":.36}),10.,"soft")
	c.focus(home.step-home.front*.4,0,.03)
	c.fade(.0,.7)
	await H.at(c,t0,90.3)
	c.view_ui.title_x=.24
	c.title("The Third Lantern","",4.6)
	c.card("The lamp is for whoever comes late.",["Two brothers","A whole valley","One place kept at the table"])
	await H.at(c,t0,94.)
	c.say("f_now1")
	await H.at(c,t0,95.7)
	c.say("f_now2")
	await H.at(c,t0,97.4)
	c.music("mu_credits",.6,3.)
	await c.wait(1.2)
	# Skipped in the middle of the song: nobody sings on under the last picture.
	if c.fast and is_instance_valid(voices):voices.stop()

# The words stand under the recorded voices, line by line as they are sung:
# one young man, then ten, then everybody while the world turns round.
static func sing(c,from:float):
	var words=[]
	for id in ["song_3a","song_3b","song_3b"]:
		for q in str(c.lines.get(id,{}).get("text","")).split("\n"):words.append(q)
	var times=[[.0,2.85],[3.,3.4],[9.3,3.3],[12.75,3.5],[18.65,3.35],[22.15,3.6]]
	for i in mini(words.size(),times.size()):
		await c.wait(maxf(.0,from+times[i][0]-c.t))
		if !c.running():return
		c.voice_until=c.t+times[i][1]
		c.view_ui.speak(str(c.lines.song_3a.speaker),words[i],times[i][1])

# Always the same dice for the same person.
static func chance(i:int)->float:
	return fposmod(sin(i*12.9898+4.1)*43758.5453,1.)

# A flame, a look at it, and it leaves the hands `at` seconds from now, from as
# high as this one likes to hold it.
static func let_one(c,who,at:float,how:String,speed:float):
	var burn:float=.6+.6*speed
	await c.wait(maxf(.0,at-1.05-burn))
	if c.dead or !is_instance_valid(who.node):return
	c.kindle(who,.7)
	await c.wait(burn)
	if c.dead or !is_instance_valid(who.node):return
	c.release(who,speed)
	if how!="raise":c.pose(who,how,.95)

# Trees that a lantern would cross as the lens sees it are not in this shot, even
# when it passes far in front of them. who: [actor, seconds until it leaves].
static func open_air(c,a:Dictionary,b:Dictionary,secs:float,who:Array,hung:bool=false):
	var ms=Time.get_ticks_msec()
	var w=c.w
	var from:Dictionary=c.resolve(a)
	var to:Dictionary=c.resolve(b)
	# The short way round, as the lens goes.
	to.yaw=from.yaw+angle_difference(from.yaw,to.yaw)
	var seen=[]
	for n in 12:
		var k=n/11.
		var at:float=c.t+secs*k
		var shot:Dictionary=c.blend(from,to,k)
		var eye:Vector3=c.eye_of(shot)
		var aim:Vector3=w.up(shot.p)*(w.R+shot.base+shot.h)
		var look=Transform3D(Basis.looking_at(aim-eye,w.up(shot.p)),eye).affine_inverse()
		var tall=tan(deg_to_rad(shot.fov)*.5)*1.1
		var flying=[]
		for q in who:
			var up:float=secs*k-q[1]
			var frame:Basis=w.frame(q[0].p)
			flying.append(w.spot(q[0].p,.5)+frame.y*.5*maxf(.0,up-1.7*(1.-exp(-maxf(.0,up)/1.7)))+frame.x*.2*maxf(.0,up-2.4))
		if hung:
			for row in c.lamps:
				if row.get("free",false):flying.append(row.get("now",row.at)+w.up(shot.p)*float(row.get("speed",.0))*secs*k*.5)
		for s in c.swarms:
			for row in s.rows:
				if at-s.born>row[1].r:flying.append(Clear.risen(row[2],row[1],s.lift,s.wind,at-s.born))
		for q in flying:
			var v:Vector3=look*q
			if v.z<-1. and absf(v.y)<-v.z*tall and absf(v.x)<-v.z*tall*1.78:seen.append([eye,q])
	var gone=[]
	var mid:Vector2=(from.p+to.p)*.5
	var trees=Clear.columns(c.g,mid,34.).filter(func(q):return q[4]==Clear.CROWN)
	# The small bushes on the ridge too: the list above knows only trees.
	for o in w.props:
		if o.has("staged") or o.get("cleared",false) or !o.has("mm") or o.p.distance_to(mid)>34.:continue
		var bush=[]
		Clear.crown(w,bush,o.mm.get_instance_transform(o.id),o.mm.mesh.get_aabb(),mid,34.,.05)
		if !bush.is_empty() and bush[0][3]-maxf(.0,w.altitude(bush[0][0]))>.3:trees.append(bush[0])
	for tree in trees:
		var ground:float=maxf(.0,w.altitude(tree[0]))
		var heart:Vector3=w.up(tree[0])*(w.R+(ground+tree[3])*.5)
		var round0:float=(tree[3]-ground)*.5+tree[1]+.3
		for q in seen:
			var hit=false
			var far:Vector3=heart-q[0]
			if (q[1]-q[0]).angle_to(far)>atan(round0/far.length()):continue
			for i in 6:
				var h=lerpf(ground,tree[3],i/5.)
				var wide:float=(tree[1] if h>=tree[2]-.1 else .15)+.22
				var line:Vector3=w.up(tree[0])*(w.R+h)-q[0]
				if (q[1]-q[0]).angle_to(line)<atan(wide/line.length()) and over_land(w,q[0],q[0]+line):hit=true
			if hit:
				gone.append(tree[0])
				break
	for q in gone:H.clear(c,q,.35)
	print("SCENE open air takes ",gone.map(func(q):return q.snappedf(.1))," in ms ",Time.get_ticks_msec()-ms)

# Not behind the round of the world.
static func over_land(w,eye:Vector3,at:Vector3)->bool:
	for i in range(1,16):
		var q=eye.lerp(at,i/16.)
		if q.length()-w.R<w.altitude(w.coords(q))-.05:return false
	return true

# The fires of the houses and towers round p, lit for a lens at any height.
static func keep_fires(c,p:Vector2,town:Dictionary):
	var again=func():
		if c.dead or !town.on or !is_instance_valid(c.g.climate):return
		c.g.climate.light_lamps(.0,c.g.elapsed+c.t,p,1.,c.mood[0],false)
		Way.halos(c)
	while c.running() and town.on:
		# After the weather of this frame has had its say.
		again.call_deferred()
		await c.beat

# Cloth round both hands of a man who held on to a burning mast.
static func wraps(c,who):
	for bone in ["mixamorig_LeftHand","mixamorig_RightHand"]:
		var o=S.node(c,Transform3D.IDENTITY)
		S.part(o,S.ball(.03,.075),S.paint(Color(.62,.57,.47),1.),Vector3.ZERO)
		S.drive(c,o,func():
			if is_instance_valid(who.node):o.transform=who.rig.global_transform.orthonormalized()*Transform3D(Basis.IDENTITY,Vector3.ZERO)
			if is_instance_valid(who.node):o.position=who.rig.global_transform*who.rig.get_bone_global_pose(who.rig.find_bone(bone)).origin
			else:o.visible=false)

static func drum(c,q:Vector2):
	var o=S.node(c,S.at(c,q,.4))
	var art=S.M.find(c,"drum")
	if !art.is_empty():
		S.M.put(o,art,.2/art.top)
		sticks(o)
		return
	S.part(o,S.rod(.15,.19,.25,20),S.paint(Color(.25,.08,.05),.8),Vector3(0,.125,0))
	S.part(o,S.rod(.186,.186,.012,20),S.paint(Color(.6,.5,.36),.8),Vector3(0,.254,0))
	for k in 10:S.part(o,S.rod(.006,.006,.27,5),S.paint(Color(.5,.4,.27),.9),Vector3(sin(k*TAU/10.)*.178,.13,cos(k*TAU/10.)*.178),Vector3(.0,.0,.0))
	sticks(o)

static func sticks(o:Node3D):
	S.part(o,S.rod(.01,.012,.3,6),S.paint(S.PALE_WOOD,.8),Vector3(.02,.21,.0),Vector3(PI*.5,.6,.0))
	S.part(o,S.rod(.01,.012,.3,6),S.paint(S.PALE_WOOD,.8),Vector3(-.05,.21,.02),Vector3(PI*.5,.9,.0))

# Level sand close to the water, wide enough for a house and a lens.
static func house_place(c,near:Vector2,sea:Vector2,keep:Vector2)->Dictionary:
	var w=c.w
	var best=INF
	var out={"p":near,"yaw":c.dir_yaw(sea)}
	for ring in 13:
		for k in 16:
			var q=near+Vector2.from_angle(k*TAU/16.+ring*.4)*ring*.85
			var h=w.altitude(q)
			if h<.16 or !w.passable(q):continue
			for j in 5:
				var dir=sea.rotated((j-2)*.25)
				var right=Vector2(dir.y,-dir.x)
				var cost=ring*.07+.2*absf(j-2)
				for e in [Vector2(1.1,0),Vector2(-1.1,0),Vector2(0,1.1),Vector2(0,-1.1),Vector2(.8,1.6),Vector2(0,2.2)]:cost+=2.*absf(w.altitude(q+right*e.x+dir*e.y)-h)
				# The sea should be a few steps from the door.
				cost+=1.2*absf(w.altitude(q+dir*5.4)+.05)+2.4*maxf(.0,h-.4)
				for d in [3.,4.5,6.]:cost+=2.*maxf(.0,w.altitude(q+dir*d+right*d*.5)-h-.05)
				cost+=2.5*(1.-smoothstep(1.6,3.4,q.distance_to(keep)))
				for b in w.occupied:cost+=3.*(1.-smoothstep(.0,1.8,b[0].distance_to(q)-b[1]-1.1))
				if cost<best:
					best=cost
					out={"p":q,"yaw":c.dir_yaw(dir)}
	if OS.get_cmdline_user_args().has("--test-run"):print("STAGE sea house ",out," h ",range(8).map(func(i):return snappedf(w.altitude(out.p+Vector2(sin(out.yaw),cos(out.yaw))*i),.01))," cost ",snappedf(best,.01))
	return out

# A lantern goes from one pair of hands into another, seated or not.
static func hand_over(c,row,from,to,secs:float):
	if !row.has("who"):return
	var flat:Basis=c.w.frame(from.p)
	var ahead:Vector3=from.node.basis.z.normalized()
	row.spin=atan2(ahead.dot(flat.x),ahead.dot(flat.z))
	row.erase("who")
	var t0:float=c.t
	S.drive(c,c.stage,func():
		if row.born>=.0 or !is_instance_valid(from.node) or !is_instance_valid(to.node):return
		var up:Vector3=to.node.basis.y.normalized()
		row.at=from.hand_point().lerp(to.hand_point(),smoothstep(.0,secs,c.t-t0))+up*(.19*row.size)+to.node.basis.z.normalized()*.035)
	await c.wait(secs)
	if from.layers.has("offer"):from.layers.offer.goal=.0
