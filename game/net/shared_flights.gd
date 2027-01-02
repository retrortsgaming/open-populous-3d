extends RefCounted

# When birds come over a shared map, which ones, and on which way. One flock at a time:
# it comes from behind the hills, crosses what the player looks at or sits down for
# a little while, flies on, and then the sky is empty for four to six minutes.
# For the eye only and only for this PC: it looks at the camera and throws its own dice.
# The flight itself is drawn by shared_birds.gdshader, place() here is the same way.
const NEAR=9.           # no bird flies nearer to the lens (people are 1.0 tall)
const ROOM=12.5         # so much room has a way when it is chosen
const FIRST=[45.,130.]  # seconds of the match before the first ones
const REST=[240.,360.]  # empty sky between two visits
const MISSED=[40.,90.]  # the same when the player saw nothing of them
const FAR=76.            # from higher up nobody would see them
const SHY=4.6           # so near may people come to birds that sit
const LOOSE=.4
const ROUND=1200.       # the clock of the shader: down from .56 of it on, up again at its end
const DOWN=ROUND*.56
# how many come, at least and at most, and how many of them sit down together
const FLOCK={"gull":[2,7,3],"parrot":[2,5,3],"raven":[1,6,2],"crow":[2,7,4],"lark":[6,14,5],"dove":[4,8,3],"eagle":[1,2,0]}
const MIDDLE=Vector4(.5,.5,.0,.0) # a bird in the middle of the flock
const CALLS={"gull":true,"lark":false,"dove":false,"parrot":false} # by the sea or inland; no voice for the others

var host
var g
var w
var luck=RandomNumberGenerator.new()
var due=-1.
var last_kind=""
var v=null              # the visit that goes on
var plan=null           # the visit that is being thought out
var clock=-INF
var ticks=0
var eye=Vector3.ZERO
var lens:Transform3D
var tall=1.
var wide=1.

func _init(fauna):
	host=fauna
	g=fauna.g
	w=g.world
	luck.randomize()

func pick(a:Array)->float:return luck.randf_range(a[0],a[1])

# --- the way of one bird, as in the shader ----------------------------------------

func toward(o:Dictionary,who:Vector4,t:float)->Vector3:
	var c:Vector3=o.c
	var east=(Vector3(c.z,.0,-c.x)+Vector3.ONE*.00001).normalized()
	var south=east.cross(c)
	var a:float=o.way*o.pace*t/o.wide-o.way*(who.x-.5)*1.7*LOOSE+who.w*6.28*o.soar
	var r:float=o.wide*(1.+.16*sin(t*.19+who.w*3.))+(who.y-.5)*2.6*LOOSE+.35*sin(t*.63+who.x*17.)
	var at=Vector2(cos(a),sin(a)*.82)*r+Vector2(sin(t*.071),cos(t*.057))*o.wide*.35
	return (c*w.R+east*at.x+south*at.y).normalized()

func down(o:Dictionary,who:Vector4,t:float)->float:
	if who.z<.5:return .0
	var l=fposmod(t-o.began-who.x*1.3,ROUND)
	return smoothstep(DOWN,DOWN+3.6,l)*(1.-smoothstep(ROUND-1.9,ROUND,l))

func place(i:int,t:float)->Vector3:
	var o:Dictionary=v.leg
	var who:Vector4=v.who[i]
	var h=w.R+o.high+v.lift+.9*sin(t*.33+who.x*2.)+(fposmod(who.x*7.3,1.)-.5)*1.5*LOOSE+.18*sin(t*1.3+who.y*21.)
	var pos=toward(o,who,t)*h
	var b=down(o,who,t)
	if b>.0:
		pos=pos.lerp(v.seat[i],b)
		pos+=pos.normalized()*1.1*b*(1.-b)
	return pos

# --- what the player sees ---------------------------------------------------------

func look():
	lens=g.cam.global_transform.affine_inverse()
	eye=g.cam.global_position
	var size:Vector2=g.cam.get_viewport().get_visible_rect().size
	tall=tan(deg_to_rad(g.cam.fov)*.5)
	wide=tall*size.x/maxf(1.,size.y)

# Where in the picture, -1 to 1 both ways, or null: outside, or behind the round of the world.
func shown(p:Vector3,edge:float=1.06):
	var q=lens*p
	if q.z>-.5:return null
	var at=Vector2(q.x/wide,q.y/tall)/-q.z
	if absf(at.x)>edge or absf(at.y)>edge:return null
	var way=p-eye
	var f=clampf(-eye.dot(way)/way.length_squared(),.0,1.)
	return null if (eye+way*f).length()<w.R-.2 else at

# --- choosing ---------------------------------------------------------------------

# The middle of a round that passes over `to` at the time t. False when there is none.
func over(o:Dictionary,to:Vector3,t:float)->bool:
	o.c=to
	for i in 7:
		var q=toward(o,MIDDLE,t)
		if q.dot(to)<.9999999:o.c=(Quaternion(q,to)*o.c).normalized()
	if beside(o,to,t)<1.:return true
	# Near the poles of the world that does not settle: look all around instead.
	# How far off the middle lies is known, only the side is not.
	o.c=to
	var far=toward(o,MIDDLE,t).angle_to(to)
	var a=to.cross(Vector3.RIGHT if absf(to.x)<.7 else Vector3.UP).normalized()
	var b=to.cross(a)
	var best=[INF,.0]
	var wide0=TAU/48.
	for i in 48:
		o.c=(to*cos(far)+(a*cos(i*wide0)+b*sin(i*wide0))*sin(far)).normalized()
		var d=beside(o,to,t)
		if d<best[0]:best=[d,i*wide0]
	for i in 9:
		wide0*=.5
		for turn in [best[1]-wide0,best[1]+wide0]:
			o.c=(to*cos(far)+(a*cos(turn)+b*sin(turn))*sin(far)).normalized()
			var d=beside(o,to,t)
			if d<best[0]:best=[d,turn]
	o.c=(to*cos(far)+(a*cos(best[1])+b*sin(best[1]))*sin(far)).normalized()
	return best[0]<1.

func beside(o:Dictionary,to:Vector3,t:float)->float:return toward(o,MIDDLE,t).angle_to(to)*w.R

func leg(kind:Dictionary,tune:float)->Dictionary:
	return {"c":Vector3.UP,"wide":luck.randf_range(13.,22.) if kind.get("soar",.0)>.0 else luck.randf_range(21.,40.),
		"way":1. if luck.randf()<.5 else -1.,"pace":kind.pace*tune,"soar":kind.get("soar",.0),"high":.0,"began":1.}

# Follows a way from t to both sides until it has left the picture. Says how good it is,
# 0 for never: too near to the lens, too long before the middle, nothing to see of it.
func judge(o:Dictionary,t:float,back:bool,span:float,extra:float)->float:
	var line=[]
	var top=-9.
	for k in range(-60 if back else 0,61):
		var u=toward(o,MIDDLE,t+k*.5)
		line.append([k*.5,u])
	# Over the highest ground of its way, or it would fly through a mountain.
	for k in range(0,line.size(),2):
		if line[k][1].angle_to(line[60 if back else 0][1])*w.R<34.:top=maxf(top,w.altitude(w.coords(line[k][1])))
	o.high=maxf(top,.6)+extra
	var zero=60 if back else 0
	var from=null
	var till=null
	var near=INF
	var mid=0
	var seen=0
	for side in ([1,-1] if back else [1]):
		var out=0
		var k=zero
		while k>=0 and k<line.size():
			var p:Vector3=line[k][1]*(w.R+o.high)
			var at=shown(p,1.0+span/maxf(6.,p.distance_to(eye)))
			var d=p.distance_to(eye)
			near=minf(near,d-span*.5)
			if at!=null:
				out=0
				seen+=1
				if absf(at.x)<.42 and absf(at.y)<.42:mid+=1
			else:
				out+=1
				# First it has to come into the picture at all, when it starts from a perch outside.
				if out>=3:break
			k+=side
		k=clampi(k,0,line.size()-1)
		if side>0:till=line[k][0]
		else:from=line[k][0]
		if out<3 and (line[k][1]*(w.R+o.high)).distance_to(eye)<40.:return .0
	if near<ROOM:return .0
	o.from=t+(from if from!=null else .0)
	o.till=t+till
	o.seen=seen*.5
	var score=1.+luck.randf()
	# From high up they are small, and the middle of the picture is wide.
	var most=4.+maxf(.0,g.distance-20.)*.6
	if mid>most:return .0
	return score-.56*mid/most

func wants()->bool:
	if g.cinema and g.cinema.on_stage() or g.distance>FAR:return false
	# They sleep at night and hide from the worst rain.
	var air=g.climate.state
	return air.x<.55 and air.w<.9

func begin():
	var kinds=[]
	for f in host.flocks:
		if f.kind!=last_kind and !kinds.has(f.kind):kinds.append(f.kind)
	if kinds.is_empty():
		if host.flocks.is_empty():return
		kinds=[last_kind]
	var name0:String=kinds[luck.randi()%kinds.size()]
	plan={"kind":name0,"rest":FLOCK[name0][2]>0 and luck.randf()<.34,"tries":0,"tune":luck.randf_range(.88,1.16)}
	plan.f=nearest(name0)

# The flock of this kind whose place is nearest to what the player looks at.
func nearest(name0:String):
	var best=null
	for f in host.flocks:
		if f.kind==name0 and (best==null or f.p.distance_squared_to(g.centre)<best.p.distance_squared_to(g.centre)):best=f
	return best

func free_seats(f:Dictionary)->Array:
	var out=[]
	for s in f.seats:
		if s==null or out.size()>=FLOCK[f.kind][2]:continue
		var at:Vector3=s[0]
		if s[1]!=null:
			if fallen(s[1]):continue
		else:
			if w.altitude(s[2])<.09 or absf(w.altitude(s[2]+Vector2(.4,.0))-w.altitude(s[2]))>.35 or !w.passable(s[2]):continue
			at=w.spot(s[2],.05)
		out.append([at,s[1]])
	return out

func fallen(tree)->bool:return tree.get("cleared",false) or tree.view_pose.basis.x.length()<.2
func people(p:Vector2,far:float)->bool:
	for u in g.units:
		if u.hp>.0 and !u.garrison and u.p.distance_squared_to(p)<far*far:return true
	return false

# One thought for each picture, so that no picture has to wait for it.
func think():
	look()
	var f=plan.f
	plan.tries+=1
	var kind:Dictionary=host.KINDS[plan.kind]
	var o=leg(kind,plan.tune)
	var t=luck.randf_range(60.,600.)
	if plan.rest and plan.tries==1:
		plan.seats=free_seats(f)
		var d=f.p.distance_to(g.centre)
		if plan.seats.size()<2 or d>32. or people(f.p,SHY+4.) or w.spot(f.p).distance_to(eye)<NEAR+4.:plan.rest=false
		# Not right before the middle of the picture either, where one gives orders.
		var at=shown(w.spot(f.p))
		if at!=null and absf(at.x)<.3 and absf(at.y)<.3:plan.rest=false
	var p:Vector2
	if plan.rest:p=f.p
	else:
		# Beside what one looks at, or behind it.
		var b=w.frame(g.centre).rotated(w.up(g.centre),g.yaw)
		var ahead=luck.randf_range(-3.,26.)
		var aside=luck.randf_range(5. if ahead<14. else .0,20.)*(1. if luck.randf()<.5 else -1.)
		p=w.coords((w.up(g.centre)*w.R-b.z*ahead+b.x*aside).normalized())
	var met=over(o,w.up(p),t)
	var extra=luck.randf_range(3.4,7.6)+(3. if kind.get("soar",.0)>.0 else .0)
	var score=judge(o,t,true,6.,extra)
	if score>.0 and !plan.rest and o.seen<5.:score=.0
	if plan.rest and (!met or o.high-maxf(.0,w.altitude(f.p))>12.):score=.0
	if score<=.0:
		if plan.tries>=70:
			plan=null
			due=clock+12.
		elif plan.tries>=35:plan.rest=false
		return
	start(o,t)

func start(o:Dictionary,t:float):
	var f=plan.f
	var kind:Dictionary=host.KINDS[plan.kind]
	var few=FLOCK[plan.kind]
	# Mostly middling flocks, now and then a single pair or a big one.
	var n=clampi(roundi(lerpf(few[0],few[1],luck.randf())),1,f.count)
	if plan.rest:n=clampi(luck.randi_range(2,few[2]),1,plan.seats.size())
	v={"kind":plan.kind,"f":f,"n":n,"leg":o,"zero":clock-o.from,"lift":.0,"size":luck.randf_range(.86,1.14),
		"who":[],"seat":[],"tree":[],"each":[],"drawn":[],"spin":[],"rest":plan.rest,"sits":false,"leaves":INF,"seen":.0,"called":-99.,"calls":0,"age":.0,"fade":.0,"gone":false,"next":null}
	if plan.rest:
		o.began=t-DOWN-1.
		o.till=INF
		v.leaves=t+6.5+luck.randf_range(14.,38.)
	# A loose bunch, a slanting line, or a wedge.
	var shape=luck.randi()%3 if n>2 and kind.get("soar",.0)==.0 else 0
	var gap=(1.05+.25*luck.randf())*kind.size*v.size
	for i in n:
		var back=(i-.5*(n-1))*gap+luck.randf_range(-.22,.22)*gap
		var side=luck.randf_range(-2.1,2.1)
		if shape==0:back*=.72
		if shape==1:side=back*.45*o.way+luck.randf_range(-.2,.2)
		if shape==2:
			var j=(i+1)/2
			back=(j-.25*n)*gap*1.1+luck.randf_range(-.15,.15)
			side=j*gap*.62*(1. if i%2 else -1.)
		v.who.append(Vector4(clampf(.5+back/(1.7*LOOSE*o.wide),.05,.95),.5+clampf(side,-2.6,2.6)/(2.6*LOOSE),1. if plan.rest else .0,
			2.0944 if kind.get("macaw",false) and luck.randf()<.4 else .0))
		v.seat.append(plan.seats[i][0] if plan.rest else w.up(f.p)*(w.R+o.high))
		v.tree.append(plan.seats[i][1] if plan.rest else null)
		v.each.append(kind.size*v.size*luck.randf_range(.92,1.08))
		v.spin.append(luck.randf()*TAU)
		v.drawn.append(-1.)
	last_kind=plan.kind
	plan=null
	if f.has("node"):
		f.mm.visible_instance_count=n
		for i in n:
			var who:Vector4=v.who[i]
			f.mm.set_instance_custom_data(i,Color(who.x,who.y,who.z,who.w))
		f.node.custom_aabb=AABB(-Vector3.ONE*(w.R+30.),Vector3.ONE*(w.R+30.)*2.)
		f.node.visible=true
	tell()

func tell():
	var f=v.f
	if !f.has("node"):return
	var o=v.leg
	var c:Vector3=o.c*w.R
	f.node.set_instance_shader_parameter("ring",Vector4(c.x,c.y,c.z,o.wide))
	f.node.set_instance_shader_parameter("habit",Vector4(o.way,o.pace,LOOSE,o.soar))
	f.node.set_instance_shader_parameter("clockwork",Vector4(o.began,ROUND,1. if v.rest else .0,o.high+v.lift))

func finish():
	if v.f.has("node"):v.f.node.visible=false
	due=clock+(pick(MISSED) if v.seen<2. else pick(REST))
	v=null

# --- what goes on -----------------------------------------------------------------

# A blow or a spell, or people come too near: who sits takes off and does not come back.
func impact(p:Vector2,far:float):
	if v and v.rest and v.f.p.distance_to(p)<far+4.:v.leaves=minf(v.leaves,clock-v.zero)

func step(now:float):
	if now==clock:return
	if now<clock or now>clock+20.: # another match, or a saved one
		if v:finish()
		plan=null
		due=-1.
	var dt=clampf(now-clock,.0,.25)
	clock=now
	if due<.0:due=now+pick(FIRST)
	if v:
		fly(dt)
		return
	if now<due:return
	if !wants():
		plan=null
		due=now+5.
		return
	if plan==null:begin()
	if plan:think()

func fly(dt:float):
	look()
	ticks+=1
	var t=clock-v.zero
	var o:Dictionary=v.leg
	v.age+=dt
	if v.rest and !v.gone and !v.sits and t>=o.began+DOWN+5.:v.sits=true
	if v.sits:
		if ticks%12==0 and (people(v.f.p,SHY) or v.tree.any(func(a):return a!=null and fallen(a))):v.leaves=minf(v.leaves,t)
		if t>=v.leaves:leave(t)
	var sitting:bool=v.sits
	o=v.leg
	# Who comes near the lens goes over it or under it.
	var near=INF
	var seen=false
	var first=null
	for i in v.n:
		var p=place(i,t)
		var d=p.distance_to(eye)
		var b=down(v.leg,v.who[i],t)
		if b<.5:near=minf(near,d)
		var at=shown(p)
		if at!=null and d<FAR+24.:
			seen=true
			if first==null:first=p
		paint(i,v.fade*lerpf(smoothstep(NEAR+.1,NEAR+1.7,d),1.,smoothstep(.9,1.,b)))
	if seen:v.seen+=dt
	if near<ROOM+2. and !sitting:
		var p=toward(o,MIDDLE,t)
		var h=w.R+o.high+v.lift
		var up=1. if h>eye.length()-1. else -1.
		var floor0=w.altitude(w.coords(p))+2.4-o.high
		v.lift=clampf(v.lift+up*dt*3.2,minf(.0,floor0),9.)
		tell()
	# Small and far away they appear; in front of somebody they never vanish.
	var ends=t>=o.till and (!seen or v.age>o.till-o.from+25.)
	v.fade=clampf(v.fade+(-dt if ends else dt)*.8,.0,1.)
	if first!=null and CALLS.has(v.kind) and v.calls<2 and clock>v.called+9. and !sitting:
		v.called=clock-8.
		if g.mixbus and g.mixbus.bird_pass(w.coords(first),CALLS[v.kind],770000+ticks):
			v.calls+=1
			v.called=clock
	if v.f.has("node"):host.paints[v.kind].set_shader_parameter("now",t)
	if ends and (!seen or v.fade<=.0):finish()

func paint(i:int,much:float):
	var s=maxf(.0001,v.each[i]*much)
	if absf(s-v.drawn[i])<.004 and (much<1. or v.drawn[i]==s):return
	v.drawn[i]=s
	if !v.f.has("mm"):return
	var at:Vector3=v.seat[i]
	var b:Basis=w.frame(w.coords(at))
	v.f.mm.set_instance_transform(i,Transform3D(b.rotated(b.y,v.spin[i]).scaled(Vector3.ONE*s),at))

# From the perch into another round that goes away over it. One thought for each picture.
func leave(t:float):
	var kind:Dictionary=host.KINDS[v.kind]
	var o=leg(kind,luck.randf_range(.95,1.15))
	var met=over(o,w.up(v.f.p),t+1.3)
	var score=judge(o,t+1.3,false,4.,luck.randf_range(3.2,6.))
	v.tries=v.get("tries",0)+1
	# A way over a mountain would throw them up like stones.
	if !met or o.high-maxf(.0,w.altitude(v.f.p))>(8.5 if v.tries<60 else 12.):score=.0
	if score>.0 and (v.next==null or score>v.next[1]):v.next=[o,score]
	# Never before the lens: who finds no way stays until the camera has gone on.
	if v.next==null or v.tries<6:return
	o=v.next[0]
	o.from=t
	o.began=t-(ROUND-1.9)
	v.leg=o
	v.sits=false
	v.leaves=INF
	v.age=.0
	v.lift=.0
	v.gone=true
	tell()

# For the tests: [kind, place, sits] of every bird that is drawn.
func spots()->Array:
	var out=[]
	if v:
		for i in v.n:
			if v.drawn[i]>v.each[i]*.25:out.append([v.kind,place(i,clock-v.zero),down(v.leg,v.who[i],clock-v.zero)>.5])
	return out

func say()->String:
	return "nobody" if v==null else "%s %d%s, round %.0f, high %.1f, size %.2f"%[v.kind,v.n," to sit down" if v.rest else "",v.leg.wide,v.leg.high,v.size]
