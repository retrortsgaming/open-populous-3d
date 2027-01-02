extends RefCounted
# Air is drawn in low over the grass, everything holds its breath, then a wall of dust
# and torn leaves bursts outward and a leaning column of earth walks where it broke.
var life=6.
const TAN=Color(.40,.335,.225)
const LEAVES=["5f7d2b","7f9438","9a8a3a","49651f","b08a45"]

func windup(kit,c):
	kit.task(c.seconds,13.,func(t):
		var d=Vector2.from_angle(kit.rng.randf()*TAU)
		var q=c.p+d*kit.rnd(2.5,c_r(kit))
		kit.card(kit.DUST,kit.at(q,.12),kit.dir(q,-d*(1.2+2.*t),.05),.25,.8,.9,TAN,.35,.9,.0,kit.rnd(-.4,.4))
		if kit.rng.randf()<.4:kit.leaf(q,.1,kit.dir(q,-d*2.,.8),.11,Color(LEAVES[kit.rng.randi()%5]),1.6))

static func c_r(kit)->float:return kit.g.A.ACTIONS.gale.radius

func setup(kit,c):
	var r=c.r
	var p=c.p
	var wait=maxf(.0,.89-c.age)
	if c.age<.7:
		# The warning: blades of wind and low dust run round the true rim until it breaks.
		kit.edge("wind",p,r,wait+.45,1.6-.7*kit.dark(),.0,.12,.4,Color.WHITE,.0,kit.rng.randf()*TAU,-2.6)
		for j in kit.many(26):kit.orbit(kit.at(p,.10),r*.95,-1.7,.10,.0,.35,.75,wait+.25+kit.rnd(.0,.2),TAN.lightened(.12),.55,kit.rng.randf()*.12)
		kit.task(.66,44.,func(t):
			var d=Vector2.from_angle(kit.rng.randf()*TAU)
			var q=p+d*r*lerpf(1.05,.45,t)
			kit.card(kit.DUST,kit.at(q,.13),kit.dir(q,-d*4.6-d.orthogonal()*1.4,.1),.35,1.05,.62,TAN,.55,1.2,.0,kit.rnd(-.6,.6)))
	# The front: thick, low and faster than anyone can run.
	if c.age<.9:
		for ring in 2:
			for j in kit.many(24-ring*8):
				var d=Vector2.from_angle((j+kit.rng.randf()*.8)*TAU/(24-ring*8))
				var bias=.72+.42*maxf(.0,d.dot(c.dir))
				var q=p+d*(.4+.5*ring)
				kit.card(kit.DUST,kit.at(q,.30+.35*ring),kit.dir(q,(d+d.orthogonal()*-.45)*kit.rnd(8.2,10.5)*bias,kit.rnd(.4,1.4+ring)),.85,kit.rnd(1.9,2.8),kit.rnd(1.,1.6),TAN.lerp(Color(.52,.46,.35),ring*.6),.78,2.1,.15,kit.rnd(-.9,.9),.0,wait+ring*.10)
		for j in kit.many(70):
			var d=Vector2.from_angle(kit.rng.randf()*TAU)
			var q=p+d*kit.rnd(.2,2.2)
			kit.leaf(q,kit.rnd(.1,.8),kit.dir(q,(d-d.orthogonal()*.8)*kit.rnd(3.,8.),kit.rnd(2.,6.2)),kit.rnd(.10,.20),Color(LEAVES[kit.rng.randi()%5]),kit.rnd(2.8,4.6),wait+kit.rng.randf()*.25)
		for j in kit.many(16):
			var d=kit.disc(1.)
			kit.throw(p+d*.5,.05,kit.dir(p,d*6.,kit.rnd(2.,4.5)),Vector3.ONE*kit.rnd(.06,.15),5.,Color("6b5539"),.0,wait)
	kit.mark("swept",p,c.dir.angle(),Vector2.ONE*r*2.35,40.,.7,14.,Color.WHITE,1.,.0,1.,wait)
	# The column, made of the ground it tore up. Wide mouth, dark foot, leans with the wind.
	kit.task(maxf(.1,3.55-maxf(.0,c.age-.7)),38.,func(t):
		var up=kit.rng.randf()
		var fade=1.-smoothstep(.74,1.,t)
		var foot=p
		if up<.52:
			# Body: dust climbs the whole height and opens out with it.
			kit.orbit(kit.at(foot,kit.rnd(.0,.9)),kit.rnd(.30,.75),-kit.rnd(4.6,6.2),kit.rnd(3.4,5.4),kit.rnd(.35,.8),.8,kit.rnd(2.,3.1),kit.rnd(1.3,1.8),TAN.darkened(.16*kit.rng.randf()),.72*fade)
		elif up<.80:
			# Skirt: the cloud of torn earth round the foot.
			kit.orbit(kit.at(foot,.12),kit.rnd(.8,2.3),-kit.rnd(3.2,4.6),.5,.45,.8,2.4,kit.rnd(.9,1.4),TAN.darkened(.2),.70*fade)
		else:
			var d=Vector2.from_angle(kit.rng.randf()*TAU)
			var q=foot+d*r*kit.rnd(.6,.95)
			kit.card(kit.DUST,kit.at(q,.12),kit.dir(q,-d*3.6+d.rotated(PI*.5)*3.4,.1),.3,1.1,.8,TAN,.42*fade,1.,.0,kit.rnd(-.5,.5))
		# What it carries: clods, splinters and leaves, all the way up.
		for j in 2:
			var size=kit.rnd(.05,.13)
			var wood=kit.rng.randf()<.4
			kit.whirl(kit.at(foot,.1),kit.rnd(.5,1.5),-kit.rnd(4.2,6.),kit.rnd(1.8,3.6),kit.rnd(.12,.34),Vector3(size,size*.22,size*2.6) if wood else Vector3(size,size*.8,size),kit.rnd(1.4,2.3),Color("5a4329") if wood else Color("6b5539"))
		if fade>.3:kit.whirl(kit.at(foot,.2),kit.rnd(.7,1.9),-kit.rnd(3.8,5.4),kit.rnd(1.6,3.8),kit.rnd(.15,.4),Vector3(.15,.014,.09)*kit.rnd(.7,1.3),kit.rnd(1.5,2.4),Color(LEAVES[kit.rng.randi()%5])),wait+.04)
