extends RefCounted
# The people a gale has caught. They are drawn in, circle up the column and are let
# go near the top; from there they fall as every thrown body does. Places come
# from the zone's own clock, so a save in the middle of a ride goes on with it.
const HEIGHT=8.2
const RIDE=1.8
const LAST=3.42
const FALL=11.
const HARM=13.

# The axis of the column. wind_shape.gdshaderinc bends the drawn one by the same sum.
static func axis(z,h:float,t:float)->Vector2:
	var k=fposmod(z.token*.618033988,1.)*TAU
	var s=clampf(h/HEIGHT,.0,1.)
	var tilt=Vector2(.62*sin(1.37*t+2.6*s+k),.46*cos(2.8*s+1.12*t-k))
	return z.p+s*tilt-z.dir*(s*s*.95)

static func dry(w,p:Vector2)->bool:return w.passable(p) and w.altitude(p)>.02

# Straight and open: no water, no wall, no cliff.
static func open(w,a:Vector2,b:Vector2)->bool:
	var n=maxi(1,ceili(a.distance_to(b)/.3))
	var top=w.altitude(a)+.9
	for i in n+1:
		var p=a.lerp(b,float(i)/n)
		if !dry(w,p) or w.altitude(p)>top:return false
	return true

static func catch_one(g,z,u):
	var from:Vector2=g.bodies.target_point(u)
	var spin=(from-z.p).normalized().rotated(1.2) if from.distance_squared_to(z.p)>.001 else z.dir
	var speed=spin*2.4
	var lift=g.bodies.launch(u,speed,.5,.5,"gale")
	u.stun=maxf(u.stun,.98)
	u.delay=0.
	u.target=-1
	u.cast=.15
	# Whoever cannot live through it still makes the flight and dies of the fall.
	if lift and u.hp<=HARM:_seat(g,z,u,true)
	else:
		g.hurt(u,HARM,false,speed,"gale")
		if lift and u.hp>.0:_seat(g,z,u,false)

static func _seat(g,z,u,fatal:bool):
	var w=g.world
	var seed0=fposmod(u.id*.618033988,1.)
	# A Navigator weighs more on the match than on the wind: short and low.
	var secs=1.05 if u.hero else minf(RIDE-.35*fposmod(seed0*7.,1.),LAST-z.age)
	var top=2.1 if u.hero else 3.5+1.9*fposmod(seed0*5.,1.)
	var away=z.age+secs
	var hub=axis(z,top,away)
	var ring=1.5+.65*fposmod(seed0*3.,1.)
	var from:Vector2=u.p
	var home=from if dry(w,from) else w.nearest(from,24)
	var mark=home
	var leave=home
	# Out along the tangent to open ground, first where no water lies between
	# it and the place they were taken from.
	for strict in [true,false]:
		for i in 24:
			var reach=[3.6,2.9,4.3][i%3]
			var a=seed0*TAU+i*2.39996
			var spot=hub+Vector2.from_angle(a)*reach
			var rim=hub+Vector2.from_angle(a-acos(ring/reach))*ring
			if !open(w,rim,spot+rim.direction_to(spot)*.45) or strict and !open(w,home,spot):continue
			mark=spot
			leave=rim
			break
		if mark!=home:break
	var base=maxf(.0,w.altitude(leave))
	var fall=sqrt(2.*maxf(.3,top+base-maxf(.0,w.altitude(mark)))/FALL)
	var pace=(mark-leave)*(.65/(1.-exp(-.65*fall)))
	var a0=(from-axis(z,.0,z.age)).angle()
	var r1=maxf(.05,leave.distance_to(hub))
	var end=pace.length()/r1
	var turn=fposmod((leave-hub).angle()-a0,TAU)
	while turn<secs*2.9:turn+=TAU
	var seats=z.get("riders",{})
	seats[u.id]={"t":z.age,"secs":secs,"a":a0,"turn":turn,"end":end*secs/turn,"r0":from.distance_to(axis(z,.0,z.age)),"r1":r1,"base":maxf(.0,w.altitude(from))+u.flight_height,"over":base,"top":top,"y":maxf(.0,w.altitude(from))+u.flight_height,"pace":pace,"leave":leave,"home":home,"fatal":fatal,"down":false}
	z.riders=seats
	g.bodies.let_go(u,Vector2.ZERO)
	_hold(g,z,u,seats[u.id],.0)

static func _hold(g,z,u,r,s:float):
	var rise=s*s*(3.-2.*s)
	var h=r.top*rise
	# It starts at rest and ends with exactly the pace of the throw.
	var a=r.a+r.turn*(s*s*s*(4.-3.*s)+r.end*(s*s*s*s-s*s*s))
	# Drawn in at first, then the coil widens with the funnel.
	var waist=.75+.27*h
	var wide=lerpf(lerpf(r.r0,waist,smoothstep(.0,.5,s)),r.r1,smoothstep(.4,1.,s))
	u.p=axis(z,h,z.age)+Vector2.from_angle(a)*wide
	u.gust=Vector2.ZERO
	u.air=1.
	u.fall_speed=.0
	u.fall_gravity=.0
	# The height runs over the ground of the start and of the end, not over every
	# hedge between them. A rise in the way lifts them early and softly.
	var ground=maxf(.0,g.world.altitude(u.p))
	var free=lerpf(r.base,r.over,rise)+h
	var least=ground+.4*(1.-exp(-1.8*h))
	least=.5*(free+least+sqrt((free-least)*(free-least)+.36*minf(h*h,1.)))
	r.y=lerpf(r.y,least,.4)
	u.air_y=maxf(ground,r.y)
	u.flight_height=u.air_y-ground
	u.stun=maxf(u.stun,.5)

static func step(g,z):
	if !z.has("riders"):return
	for id in z.riders.keys():
		var r=z.riders[id]
		var u=g.by_id(id)
		if u==null or u.hp<=.0:
			z.riders.erase(id)
			continue
		if r.down:
			if u.air<=.0:_landed(g,z,u,r)
			continue
		var s=(z.age-r.t)/r.secs
		if s<1.:
			_hold(g,z,u,r,s)
			continue
		release(g,z,u,r)

static func release(g,z,u,r):
	var w=g.world
	r.down=true
	_hold(g,z,u,r,1.)
	var pace:Vector2=r.pace
	# Land can sink or be built on during the ride.
	if !dry(w,u.p) or !open(w,u.p,r.leave):
		u.p=w.nearest(r.home,24)
		u.flight_height=maxf(.0,u.air_y-maxf(.0,w.altitude(u.p)))
		pace=Vector2.ZERO
	g.bodies.let_go(u,pace)

static func _landed(g,z,u,r):
	z.riders.erase(u.id)
	if g.bodies.fragments and !g.bodies.soaked(u.p):g.bodies.fragments.dust(u.p,.3)
	if r.fatal:g.hurt(u,HARM,false,r.pace.limit_length(1.5),"gale")

# The zone is gone before everybody is down: a match that ends, a cleared field.
static func finish(g,z):
	for id in z.get("riders",{}).keys():
		var r=z.riders[id]
		var u=g.by_id(id)
		if u==null or u.hp<=.0:continue
		if !r.down:release(g,z,u,r)
		if r.fatal:g.hurt(u,HARM,false,Vector2.ZERO,"gale")
	z.erase("riders")
