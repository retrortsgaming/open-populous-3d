extends RefCounted
# "Late". Two lights go up over the bay, and nothing answers. The day goes, the
# fire burns down. Then, far out, somebody who has always been late.
const S=preload("res://stagecraft.gd")
const B=preload("res://stagecraft_b.gd")
const Kit=preload("res://storm_kit.gd")
const Terrace=preload("res://terrace.gd")
const Clear=preload("res://clear_sky.gd")
const STILLS=[2.,4.,5.5,7.5,10.,12.,15.,16.5,18.,20.,22.5,24.5,27.,30.,33.,36.,39.]
const FOOT=Vector2(-37.9,10.4)       # the same west shore where the lamps stood
const SEA=Vector2(-1.,.0)
const FAR=Vector2(-57.5,12.6)
const HARBOUR=[Vector2(-2.1,-2.4),Vector2(-2.,2.9),Vector2(-2.3,5.6)]   # from the fire: off the sand
static func run(c):
	var g=c.g
	var w=c.w
	var beacon:Vector2=g.GATES[0]
	S.Ground.beach(c,[[FOOT+Vector2(.3,-4.2),FOOT+Vector2(.3,4.2),2.8]],3.)
	S.clear(c,FOOT+Vector2(1.,.0),5.)
	# The two lanterns rise before the ridge: no crown stands behind them. And one palm
	# down the coast stood on a bank this beach cuts away.
	for q in [Vector2(-32.4,7.95),Vector2(-28.85,5.47),Vector2(-31.5,9.76),Vector2(-43.02,5.73)]:c.clear(q,.35)
	c.fill(.3)
	c.music("m_still_hope",.6,1.)
	c.hand(.2)
	c.place("amb_shore_night",.22,1.)
	c.light([.16,.0,.0,.0,.96,.0,.0],0,{"exposure":.98})
	var kit=Kit.open(c)
	kit.low_sun={"dir":Vector2(-1.,-.30),"climb":.13,"color":Color(1.,.58,.30),"energy":2.2}
	var fire=c.fire(Terrace.hearth(c,FOOT+Vector2(.55,1.15),[[FOOT+Vector2(.95,.3),.3]]),.55)
	var joss=c.actor("brother",0,FOOT+Vector2(.05,.0),{"face":SEA})
	var nav=c.actor("navigator",0,FOOT+Vector2(.35,-.9),{"face":SEA})
	var bren=c.actor("elder",0,FOOT+Vector2(1.05,.35),{"face":SEA})
	S.stars(c)
	var tip=crest(c,beacon)
	var seat:Vector2=w.coords(tip)
	kit.beam(seat,tip.length()-w.R-maxf(.0,w.altitude(seat)),PI*1.96,-.30)
	var ray=kit.get_child(kit.get_child_count()-1)

	# 1. Two lanterns leave the beach, and the lens leaves with them.
	var one=S.aloft(c,FOOT+Vector2(-.45,-.25),.95,.62,1.55)
	var two=S.aloft(c,FOOT+Vector2(-.3,.45),.45,.62,1.5)
	var pair={"now":one.at}
	S.drive(c,c.stage,func():
		if one.has("now") and two.has("now"):pair.now=(one.now+two.now)*.5)
	c.look([joss,nav,bren],one)
	c.sound("lantern_go1",FOOT,.7)
	c.cam({"p":pair,"h":-.35,"yaw":c.behind(Vector2(1.,-.46)),"pitch":9,"d":9.,"fov":36},{"yaw":c.behind(Vector2(1.,-.12)),"pitch":-3,"d":9.6,"h":.1},3.1,"inout")
	c.focus(null,0,.02)
	kit.bird(w.spot(Vector2(-35.,17.),3.4),w.spot(Vector2(-37.,1.),4.6),6.4,1.2)
	await c.wait(3.)

	# 2. The western beacon burns now. Its light goes round over empty water.
	c.light([.30,.0,.0,.0,.90,.0,.0],4.,{"exposure":1.02})
	c.cam(S.shot(c,Vector2(-38.6,-10.2),3.,beacon+Vector2(-5.5,-.6),1.6,{"fov":40,"low":true}),S.shot(c,Vector2(-41.6,-14.6),6.2,beacon+Vector2(-7.,-1.),1.2,{"fov":42,"low":true}),2.7,"linear")
	kit.bird(w.spot(Vector2(-29.5,-15.),3.),w.spot(Vector2(-31.5,.5),4.4),6.,1.25,1.)
	await c.wait(2.6)

	# 3. A tree, three people, a fire. The day goes while they sit there.
	# The tree stands clear of the navigator, the lamp keeper beside the brother.
	var tree=Vector2(-35.2,8.85)
	bren.p=FOOT+Vector2(1.05,.95)
	S.clear(c,Vector2(-34.6,9.6),2.7)
	var crown=c.prop("oak",tree,.95,2.1)
	c.pose(nav,"kneel_low",.1)
	c.pose(bren,"stand",.1)
	c.pose(joss,"grieve",.1)
	c.light([.96,.0,.0,.0,.22,.0,.0],3.5,{"exposure":1.12})
	S.ramp_value(c,3.5,func(k):
		if kit.low_sun!=null:
			kit.low_sun.climb=.10-.16*k
			kit.low_sun.energy=1.9*(1.-smoothstep(.1,.75,k))+.35
			kit.low_sun.color=Color(1.,.5,.28).lerp(Color(.55,.66,1.),smoothstep(.35,.9,k))
			kit.low_sun.share=1.-smoothstep(.62,1.,k))
	S.ramp_value(c,3.5,func(k):fire.power=lerpf(.55,.13,k))
	c.cam(S.shot(c,Vector2(-31.2,13.2),2.5,FOOT+Vector2(-2.3,1.35),.7,{"fov":36,"low":true}),S.shot(c,Vector2(-31.,11.4),2.0,FOOT+Vector2(-2.7,.75),.8,{"fov":36,"low":true}),3.7,"linear")
	c.focus(joss,0,.05)
	await c.wait(3.6)
	kit.low_sun=null
	if is_instance_valid(crown):crown.queue_free()

	# 4. High over the black sea. Nothing. Nothing. There.
	var mist=B.mist(c,FAR+Vector2(1.5,.0),.55,Color(.40,.50,.68),.20)
	var second=B.mist(c,FAR+Vector2(-4.,1.),1.1,Color(.36,.46,.64),.16,{},6.)
	c.cam(S.shot(c,Vector2(-43.,9.),7.4,FAR+Vector2(4.5,-1.6),.4,{"fov":38,"low":true}),S.shot(c,Vector2(-44.6,11.2),4.6,FAR+Vector2(.6,-.5),1.3,{"fov":34,"low":true}),4.7,"inout")
	c.focus(null,0,.01)
	await c.wait(.7)
	var late=answer(c)
	late.first=true
	await c.wait(.7)
	c.say("e1_1","","",.1)
	await c.wait(2.)
	c.pose(nav,"stand",.6)
	await c.wait(.5)

	# 5. Back over the water, as fast as good news.
	fire.power=.3
	c.pose(joss,"stand",.1)
	c.look([joss,nav,bren],late)
	var runners=[]
	# Two of them pass the fire on its far side, nobody runs over the hearth.
	for q in [["villager",3.4,-1.7],["woman",3.9,3.],["child",3.2,-.4],["villager",4.,3.8],["woman",3.6,-2.9],["child",4.6,-2.2],["child",3.8,3.4],["person",4.3,.6],["woman",4.4,2.2]]:
		runners.append(c.actor(q[0],0,FOOT+Vector2(q[1],q[2]),{"face":SEA}))
	# Small lamps, held at the hip: the faces stay free.
	c.poses["low_lamp"]={"la":Vector3(.2,-.98,.06),"lf":Vector3(-.3,-.62,.78),"ra":Vector3(.2,-.98,.06),"rf":Vector3(-.3,-.62,.78),"head":.02}
	for i in [0,1,3,4]:
		runners[i].set_pose("low_lamp",.0)
		runners[i].snap_pose()
		c.give(runners[i],.26)
	S.stars(c)
	# Three boats lie at the water with their sails furled, and their people run to them.
	# Two of them wait down the beach: beside the crowd their hulls would hide it.
	var fleet=[]
	var crews=[]
	for q in [[-3.3,3],[5.6,2],[7.1,2]]:
		var y:float=FOOT.y+q[0]
		var p=Vector2(edge(c,y)-.62,y)
		var b=c.boat(p,SEA,{"sail":.0,"lantern":true})
		b.lamp.size=.5
		fleet.append(b)
		for k in q[1]:
			var a=c.actor(["villager","woman","person","villager"][(k+fleet.size())%4],0,p+Vector2(3.6+.7*k,[-.5,.9,.2][k]),{"face":SEA})
			crews.append([a,b,k])
			at(c,.2+.45*k+.2*fleet.size(),func():
				await c.walk(a,p+Vector2([.95,.35,1.1][k],[-.32,.36,.3][k]),true,[1.5,1.7,1.4][k]+.06*fleet.size())
				if c.running():c.face(a,b.p))
	# The lens starts on this side of the far light, it never flies through it.
	var back=[{"p":Vector2(-46.,11.6),"h":.7,"yaw":c.behind(Vector2(1.,-.16)),"pitch":7,"d":8.,"fov":42},{"p":FOOT+Vector2(-.1,-.1),"h":.5,"yaw":c.behind(Vector2(1.,.10)),"pitch":13,"d":8.2,"fov":38},5.2,"inout"]
	c.cam(back[0],back[1],back[2],back[3])
	# The first lanterns have just left the grass behind them. All that hang in the sky
	# later are these same ones, seen on their way up from here to the end.
	var along=[S.shot(c,FOOT+Vector2(-4.6,7.8),1.7,FOOT+Vector2(.1,1.2),.5,{"fov":38,"low":true}),S.shot(c,FOOT+Vector2(-7.4,4.2),2.5,FOOT+Vector2(.1,-.4),.8,{"fov":38,"low":true}),4.,"linear"]
	var leaving=[S.shot(c,Vector2(-52.5,3.6),2.8,FOOT+Vector2(-1.6,.6),.8,{"fov":40,"low":true}),S.shot(c,Vector2(-54.5,8.),5.8,FOOT+Vector2(-.6,-.2),2.4,{"fov":42,"low":true}),5.6,"inout"]
	var home=[S.shot(c,Vector2(-31.4,9.),5.,Vector2(-41.4,10.8),.0,{"fov":40,"low":true,"side":.18}),S.shot(c,Vector2(-26.6,6.6),12.6,Vector2(-43.4,11.1),.7,{"fov":44,"low":true,"side":.35}),9.6,"inout"]
	var spots=Kit.open_spots(c,FOOT+Vector2(2.4,.0),5.2,40,1.2)
	spots.append_array(Kit.open_spots(c,g.BASE,8.,60,1.6,9))
	climb(c,[[back,1.,.0],[along,1.5,4.7],[leaving,.0,8.6]],spots)
	c.say("e1_2")
	await c.wait(1.1)
	c.pose(nav,"point",.6)
	at(c,.6,func():c.walk(joss,FOOT+Vector2(-.55,-.1),true))
	for i in runners.size():
		var a=runners[i]
		var to=FOOT+Vector2(-.25+.18*(i%3),[-1.55,2.3,.75,3.1,-2.5,-1.95,2.72,-.55,1.75][i])
		at(c,[.1,.75,.0,1.3,.4,.55,.25,.9,.65][i],func():come(c,a,to,late,i))
	await c.wait(3.6)

	# 6. Beside them along the waterline. They wave with everything they have.
	c.pose(joss,"wave",.3)
	c.pose(nav,"stand",.4)
	at(c,.9,func():c.pose(bren,"wave",.5))
	# Words and children, not laughter: it follows on his own shout, never over it.
	at(c,.1,func():c.sound("shout_back1",FOOT,1.))
	# The full piece comes in with the shout, from where it no longer holds its breath.
	c.music("mu_end_m01",.72,.4)
	if is_instance_valid(c.song):c.song.seek(12.6)
	# 7. The crews are in, the sails go up, and the boats leave the sand under them.
	for q in crews:c.board(q[0],q[1],q[2],"row" if q[2]==0 else "bench")
	for i in fleet.size():
		var b=fleet[i]
		c.sail(b,b.p+Vector2(-1.1,.3 if i==0 else -.1),3.9+.25*i,"in")
		at(c,.2+.35*i,func():S.ramp_value(c,2.2,func(k):
			if is_instance_valid(b.sheet):open_up(b.sheet,k)))
	c.sound("yard_launch1",FOOT,.5)
	# And those who brought a light let it go after the others.
	for i in 4:at(c,.5+.62*i,func():
		var a=runners[[3,0,4,1][i]]
		a.token+=1
		a.moving=false
		a.lift=.0
		a.go("idle")
		c.release(a,1.5))
	c.cam(along[0],along[1],along[2],along[3])
	c.focus(joss,0,.02)
	await c.wait(3.3)
	# He is already telling it while they still jump.
	c.say("wonv1")
	await c.wait(.6)

	for q in [mist,second]:S.Cloud.put(q,"thick",.10)
	# 8. The boats go in.
	for i in fleet.size():
		var b=fleet[i]
		var p=FOOT+HARBOUR[i]
		b.p=p
		b.heading=-SEA.angle()
		c.sail(b,p+Vector2(-6.5-.9*i,.35*HARBOUR[i].y),17.,"linear")
	S.stars(c)
	# From here one would see the beam come out of a bare hill: its stone is behind it.
	if is_instance_valid(ray):ray.visible=false
	c.cam(leaving[0],leaving[1],leaving[2],leaving[3])
	c.focus(null,0,.01)
	await c.wait(5.5)

	# 9. The island, its lights, and far away the one that answered.
	c.light([.90,.0,.0,.0,.30,.0,.0],4.,{"exposure":1.16})
	# Seen from so far away it needs a little more of itself to be found.
	late.size=1.35
	# It has the middle of the sky to itself. The others are far off to the sides by now.
	apart(c,home,1.,late)
	c.cam(home[0],home[1],home[2],home[3])
	c.card("Somebody answered.",["One lantern, far across the water"])
	await c.wait(3.)
	# Where we go now, after one breath behind "he was alive".
	while c.running() and c.t<c.voice_until+.65:await c.beat
	c.song_goal=.58
	await c.next("next_1")
	await c.wait(.4)

# The very tip of the stone. The star of the beacon sits on it, not over it.
static func crest(c,beacon:Vector2)->Vector3:
	for gate in c.g.gates:
		if gate.p.distance_to(beacon)>1. or !is_instance_valid(gate.node):continue
		var top:Vector3=c.w.spot(beacon,1.5)
		for m in gate.node.find_children("*","MeshInstance3D",true,false):
			var all:Transform3D=m.global_transform
			for v in m.mesh.get_faces():
				var q:Vector3=all*v
				if q.length()>top.length():top=q
		top+=top.normalized()*.05
		if is_instance_valid(gate.orb):
			S.drive(c,c.stage,func():
				if is_instance_valid(gate.orb):gate.orb.position=top)
		return top
	return c.w.spot(beacon,2.2)

# It comes up from behind the sea, already lit, then hangs over the edge of the world.
static func answer(c)->Dictionary:
	var eye:Vector3=c.g.cam.position
	var out:Vector2=(FAR-c.w.coords(eye)).normalized()
	# As far out as it takes for the sea to hide all of it from this lens.
	var far=.0
	while far<24. and !sunk(c,eye,c.w.spot(FAR+out*far,1.)):far+=.5
	far+=2.
	var row=c.lamp(FAR+out*far,.0,.66)
	var foot:Vector3=c.w.spot(FAR,.1)
	var up:Vector3=c.w.up(FAR)
	var t0=c.t
	row.at=c.w.spot(FAR+out*far,.1)
	row.flight=func(t:float)->Vector3:
		var k=t-t0
		var h=4.4*(1.-exp(-k/6.5))+.05*k
		var home:Vector3=foot+up*h+up.cross(Vector3.UP).normalized()*.12*sin(k*.5)
		var near=smoothstep(.0,4.4,k)
		return home if near>=1. else c.w.spot(FAR+out*far*(1.-near),.1+h).lerp(home,near)
	S.drive(c,c.stage,func():row.at=row.flight.call(c.t))
	return row

# Is the sea between the lens and this point? Sea level is a ball round the middle.
static func sunk(c,eye:Vector3,at:Vector3)->bool:
	var way=at-eye
	var u=way.normalized()
	return (eye+u*clampf(-eye.dot(u),.0,way.length())).length()<c.w.R

# Where the water begins on this line of the beach.
static func edge(c,y:float)->float:
	var x=FOOT.x+2.
	while x>FOOT.x-4. and c.w.altitude(Vector2(x,y))>.02:x-=.05
	return x

# One flock for all pictures of the beach. reel: [shot, pull, when it opens from now].
# Each leaves in the last moments before the first picture, at a moment with which it
# never passes behind a crown nor right before a lens. Else it stays at home.
static func climb(c,reel:Array,points:Array):
	if !c.running():return
	var seen=[]
	for q in reel:
		for see in views(c,q[0],q[1]):
			see.late+=q[2]
			seen.append(see)
	var swarm=c.lanterns(points.size(),{"points":points,"over":4.,"size":.62,"lift":LIFT,"wind":WIND})
	if swarm==null:return
	swarm.born=c.t
	var left=0
	for i in swarm.n:
		var row=swarm.rows[i]
		var own:float=row[1].g*7.
		row[1].r=9999.
		for turn in TURNS:
			var when=fposmod(own+turn/float(TURNS),1.)*3.8-3.2
			row[1].r=when
			if seen.all(func(see):return open_air(see,Clear.risen(row[2],row[1],LIFT,WIND,see.late),row[1].b)):
				left+=1
				break
			row[1].r=9999.
		for o in swarm.nodes:o.multimesh.set_instance_custom_data(i,row[1])
	print("SCENE lanterns ",left," of ",swarm.n)

# The last picture: of the flock only those stay that keep clear of the one light, the
# words and the lens, and a few have drifted far out over the water.
static func apart(c,shot:Array,pull:float,hero:Dictionary):
	if !c.running():return
	var seen=views(c,shot,pull,hero)
	var left=0
	for s in c.swarms:
		for i in s.n:
			var row=s.rows[i]
			if row[1].r>999.:continue
			if seen.all(func(see):return open_air(see,Clear.risen(row[2],row[1],LIFT,WIND,c.t-s.born+see.late),row[1].b)):
				left+=1
				continue
			row[1].r=9999.
			for o in s.nodes:o.multimesh.set_instance_custom_data(i,row[1])
	for q in c.lamps:
		if q.born>=.0:
			q.goal=.0
			q.power=.0
	print("SCENE lanterns kept ",left)
	aloft(c,seen,[Vector2(-52.,1.),Vector2(-55.5,3.),Vector2(-50.,-1.5),Vector2(-51.,21.),Vector2(-54.5,23.),Vector2(-49.,25.),Vector2(-57.,20.)],.62,WIND)

# What the lens will see of the crowns, twice a second. The last picture stays up
# behind the card after the lens has arrived.
const STAY=6.
static func views(c,shot:Array,pull:float,hero:Dictionary={})->Array:
	var w=c.w
	var blocks=Clear.columns(c.g,FOOT,34.,c.stage).filter(func(k):return k[4]==Clear.CROWN)
	var kept=c.pull
	c.pull=pull
	var a=c.resolve(shot[0])
	var b=c.resolve(shot[1])
	b.yaw=a.yaw+angle_difference(a.yaw,b.yaw)
	var out=[]
	var n=int(shot[2]/.5)
	for i in n+1+(0 if hero.is_empty() else int(STAY/.5)):
		var now=c.blend(a,b,c.eased(shot[3],minf(1.,float(i)/n)))
		var eye:Vector3=c.eye_of(now)
		var up:Vector3=w.up(now.p)
		var tall=tan(deg_to_rad(now.fov)*.5)
		var z:Vector3=(up*(w.R+now.base+now.h)-eye).normalized()
		var x:Vector3=z.cross(up).normalized()
		z=z.rotated(x.cross(z),atan(now.side*1.78*tall))
		x=z.cross(up).normalized()
		var see={"eye":eye,"x":x,"y":x.cross(z),"z":z,"late":shot[2]*i/n,"tall":tall,"rows":[]}
		if !hero.is_empty():see.hero=Clear.project(see,hero.flight.call(c.t+see.late))
		for k in blocks:
			var lo=Clear.project(see,w.up(k[0])*(w.R+k[2]))
			var hi=Clear.project(see,w.up(k[0])*(w.R+k[3]))
			var deep=minf(lo.z,hi.z)
			if deep<1. or absf(lo.x)>1.2:continue
			see.rows.append([[k[1]/deep,minf(lo.y,hi.y),maxf(lo.y,hi.y),k[4],lo.x,lo.y,(hi.x-lo.x)/maxf(.001,hi.y-lo.y)],deep])
		out.append(see)
	c.pull=kept
	return out

# Every lantern gets a moment of leaving with which it never passes behind a crown nor
# right before the lens, and is in the picture for most of it. Else it stays at home.
const FIRST=16.
const TURNS=10
const LIFT=.8
const WIND=Vector2(.16,.10)
const ALONE=.24      # sky kept free round the one light, one metre before the eye
static func aloft(c,seen:Array,points:Array,size:float,wind:Vector2):
	var swarm=c.lanterns(points.size(),{"points":points,"over":8.,"size":size,"lift":LIFT,"wind":wind})
	if swarm==null:return
	swarm.born=c.t-FIRST
	var left=0
	for i in swarm.n:
		var row=swarm.rows[i]
		var own:float=row[1].g*FIRST*7.
		var best=0
		var when=9999.
		for turn in TURNS:
			row[1].r=fposmod(own+turn*FIRST/TURNS,FIRST-.5)
			var n=0
			for see in seen:
				var at=Clear.risen(row[2],row[1],LIFT,wind,FIRST+see.late)
				if !open_air(see,at,row[1].b):
					n=0
					break
				var q=Clear.project(see,at)
				if q.z>1. and absf(q.x)<1.7*see.tall and absf(q.y)<.7*see.tall:n+=1
			if n>best:
				best=n
				when=row[1].r
			if n>=seen.size()*.7:break
		row[1].r=when
		if best:left+=1
		for o in swarm.nodes:o.multimesh.set_instance_custom_data(i,row[1])
	print("SCENE lanterns ",left," of ",swarm.n)

static func open_air(see:Dictionary,at:Vector3,size:float)->bool:
	if at.distance_to(see.eye)<5.5:return false
	var q=Clear.project(see,at)
	if q.z<1. or absf(q.x)>.9:return true
	# To the eye it also flies through a crown that stands far behind it.
	var deep=5. # and it makes the whole crown behind it glow
	var wide=Clear.WIDE*size/q.z
	if see.has("hero"):
		deep=60.
		wide+=.02
		if Vector2(q.x-see.hero.x,q.y-see.hero.y).length()<ALONE:return false
		if absf(q.x)<.5*see.tall and q.y>.5*see.tall:return false
	return !see.rows.any(func(k):return k[1]<q.z+deep and Clear.cuts(q,q,k[0],wide))

static func come(c,a,to:Vector2,light,i:int):
	await c.walk(a,to,true,[1.55,1.4,1.65,1.75,1.45,1.7,1.8,1.6,1.35][i])
	if !c.running():return
	c.face(a,SEA)
	c.look(a,light)
	if c.carries(a):
		if i%3==0:hop(c,a,.05,2.5)
		return
	c.pose(a,"point" if i in [5,7] else "cheer",.35)
	hop(c,a,.10,1.55+.13*i)

# Up and down for joy, everybody to a beat of their own, with a breath in between.
static func hop(c,a,high:float,pace:float):
	var t0=c.t
	var mine=a.token
	while c.running() and a.token==mine and c.t<t0+9.:
		var k=(c.t-t0)*pace
		var rest=.55+.45*sin(k*.9+a.serial)
		a.lift=high*rest*maxf(.0,sin(PI*k))
		await c.beat
	if a.token==mine:a.lift=.0

static func at(c,late:float,what:Callable):
	await c.wait(late)
	if c.running():what.call()

# Tied up at first, then it drops and fills, and stays a little shortened.
static func open_up(sheet,k:float):
	const Sailcloth=preload("res://sailcloth.gd")
	if !Sailcloth.ready(sheet):
		sheet.set_instance_shader_parameter("reef",1.-.75*smoothstep(.0,1.,k))
		return
	Sailcloth.furl(sheet,1.-minf(k*1.35,1.))
	sheet.set_instance_shader_parameter("reef",.25*smoothstep(.3,1.,k))
