extends "res://kinds/base.gd"

# Mission 9. Someone is singing in the fog. At every fork the next line of the
# verse comes out of the right mouth, and an echo of it out of the wrong ones:
# later, thinner. Standing still for two seconds makes it plain. The place
# where he last stood is the next fork. At the third he sings half a line and
# breaks off, once, so that one has to be remembered.
#
# state.marks: fork, then per fork its mouths a b c (at: opened, done: 1 right,
# 2 wrong). aux: fork (1..3), sung (tick), still (ticks), hush, wrong, prowl.
const Oracle=preload("res://oracle.gd")
const Ear=preload("res://kinds/song_ear.gd")
const Looks=preload("res://looks.gd")
const LINES=["song_2a","song_2b","song_2c"]
const FORK=Vector2(-34,8)
# Right mouth first. Each right mouth is the next fork; the last one is West.
const MOUTHS=[
	[Vector2(-20,7),Vector2(-32,-3),Vector2(-46,9)],
	[Vector2(-19,-9),Vector2(-8,4),Vector2(-29,1)],
	[Vector2(-28,-7),Vector2(-8,-8),Vector2(-19,-20)]]
const NEAR=4.6
const EVERY=14       # seconds between two lines
const PLAIN=25       # seconds until somebody is sure which way it was
const LETTERS="abc"
var ear
var glow             # the light where he sings: two cards and a lamp
var lit=0.           # 0..1, how far it is up
var lit_at           # the mouth it stands at

func enter():
	s().marks.clear()
	_mark("fork",FORK)
	for k in 3:
		for i in 3:_mark("m%d%s"%[k+1,LETTERS[i]],MOUTHS[k][i] if k<2 or i>0 else site())
	s().aux.fork=0
	s().aux.sung=0
	s().aux.still=0

func _mark(id,p):
	var q=w.nearest(p,8)
	s().marks.append({"id":id,"p":q if q!=null else p,"at":0,"done":0})

func fork():return aux("fork")
func mouth(k,i):return s().marks[1+(k-1)*3+i]
func here():
	if fork()<=1:return s().marks[0].p
	return mouth(fork()-1,0).p
func truth():return mouth(fork(),0)

# Builders wander where they like. They are not looking for him.
func _ours(p,r):return near(p,r).filter(func(u):return u.role!="hand")

func step():
	var a=s().aux
	if aux("hush")>0 or s().clock%4:return
	s().foes=v.front.surviving(s().foes)
	if fork()==0:
		if _ours(here(),5.).size()>0:_open(1)
		return
	_listen(a)
	if s().clock%8:return
	# Somebody has walked into one of the mouths.
	for i in 3:
		var m=mouth(fork(),i)
		if m.done or _ours(m.p,NEAR if i else 4.2).is_empty():continue
		# Chasing somebody past a mouth is not the same as choosing it.
		if i and foes(m.p,11.)>0:continue
		if i:
			m.done=2
			a.wrong=aux("wrong")+1
			v.tale.event("wrong" if a.wrong==1 else "wrong2")
			a.sung=maxi(1,mini(a.sung,s().clock-(EVERY-3)*HZ)) if fork()<3 else a.sung
			g.fx.burst(m.p,Color("b8c4cf"),.7,8)
			if fork()==2 and aux("prowl")<2:
				a.prowl=2
				_prowl(m.p,3)
			continue
		if fork()==3 and (aux("sung")==0 or s().clock<aux("sung")+roundi(span(3)*HZ)):continue
		if fork()<3:
			m.done=1
			_open(fork()+1)
			return
		if near(site(),5.3).size()>=int(task().n):
			m.done=1
			s().count=3
			a.hush=s().clock
			return
	# He is not the only one who hears it. Three red scouts come down the pass.
	if fork()==2 and aux("prowl")==0 and s().clock-truth().at>7*HZ:
		a.prowl=1
		_prowl(s().marks[0].p,3)
		g.inform("Red scouts in the fog. They can hear him too.",4.)

func _prowl(from,n):
	var spot=w.nearest(from,8)
	if spot!=null:s().foes.append_array(v.front.raid(spot,here(),n))

func _open(k):
	s().aux.fork=k
	s().aux.sung=0
	s().aux.still=0
	s().count=k-1
	for i in 3:mouth(k,i).at=s().clock
	v.trace(["the song",k,mouth(k,0).p])

# A line now and then; sooner once everyone has stopped to listen.
func _listen(a):
	var crowd=_ours(here(),10.)
	var quiet=crowd.size()>=2 and crowd.all(func(u):return u.index>=u.route.size() and !u.foe)
	a.still=mini(aux("still")+4,60*HZ) if quiet else 0
	var since=s().clock-aux("sung")
	if fork()==3:
		# Once. He waits until somebody is really listening.
		if aux("sung")==0 and (still() and s().clock-truth().at>2*HZ or s().clock-truth().at>8*HZ):_sing(a)
		return
	if aux("sung")==0:
		if s().clock-truth().at>HZ:_sing(a)
	elif since>EVERY*HZ or (still() and since>8*HZ):_sing(a)

func _sing(a):
	a.sung=s().clock
	s().timer=s().clock
	v.trace(["sings",LINES[fork()-1],truth().p])

func still():return aux("still")>2*HZ
func span(k):return maxf(2.6,v.Director.span(LINES[k-1])/float(HZ))
# 0..1 while a line is in the air.
func ringing():
	if fork()==0 or aux("sung")==0:return -1.
	var t=float(s().clock-aux("sung"))/HZ
	return t if t<span(fork())+1.6 else -1.
func certain():return fork()>0 and s().clock-truth().at>PLAIN*HZ
func open_mouths():
	if fork()==0:return []
	var list=[]
	for i in 3:
		if mouth(fork(),i).done==0:list.append(mouth(fork(),i))
	return list

func done():return aux("hush")>0 and s().clock-aux("hush")>=3*HZ
func silent():return aux("hush")>0
func leave():
	Oracle.disband(v)
	Oracle.lift(g)

func target():
	if fork()==0:return here()
	return truth().p if certain() else here()
func headline():return "" if fork()<3 or aux("sung")==0 else "He stopped"
# At the last mouth all six have to stand there, and he has to have sung.
func arrived():
	if fork()<3 or aux("sung")==0 or s().clock<aux("sung")+roundi(span(3)*HZ):return 0
	return near(site(),5.3).size()
func hint():
	if arrived()>0:return "This is the right way. Bring all %d of ours here."%int(task().n)
	if fork()==0:return "Bring six people to the %s. Stand still and listen."%("light in the fog" if Looks.on("song_fog") else "fork")
	if certain():return "The sound came from the marked mouth. Take all six there."
	if fork()==3 and aux("sung")>0 and ringing()<0.:return "He broke off. Which way was it? Take all six there."
	if !still() and ringing()<0.:return "Stand still to hear it better."
	return "Follow the singing. The echo comes later and thinner."
func progress():
	if fork()==0:return "Into the fog"
	if arrived()>0:return "%d of %d here"%[mini(int(task().n),arrived()),int(task().n)]
	return "Turning %d / 3"%fork()
func ratio():return (s().count+(.5 if fork()>0 and !silent() else 0.))/3.5
func working():return ringing()>=0. or !s().foes.is_empty()
func calls():
	if ringing()>=0.:return []
	return open_mouths().map(func(m):return {"p":m.p,"h":1.})

# Where the light in the fog is: at the fork until someone gets there, then at
# his mouth while a line is in the air, like the gold rings. Between the lines
# it is dark, so listening still decides. Later it stays with the marked mouth.
func beam():
	if silent():return null
	if fork()==0:return here()
	return truth().p if ringing()>=0. or certain() else null

func _light(dt):
	if !Looks.on("song_fog"):lit=0.
	var p=beam() if Looks.on("song_fog") else null
	if p!=null and (lit_at==null or lit<.01):lit_at=p
	lit=move_toward(lit,1. if p!=null and p==lit_at else 0.,dt/(.9 if p!=null else 1.6))
	if lit_at==null:return 0.
	if !glow:
		glow=Oracle.make_glow(g)
		nodes.append_array(glow)
	var gap=INF
	for u in g.units:
		if !u.team and u.hp>0. and v.eligible(u):gap=minf(gap,u.p.distance_squared_to(lit_at))
	Oracle.hold_glow(g,glow,lit_at,lit*smoothstep(0.,3.,age()/float(HZ)),1.-smoothstep(5.,20.,sqrt(gap)))
	var aim=w.up(lit_at)*(w.R+w.altitude(lit_at))-g.cam.global_position
	return lit*smoothstep(.55,.98,-g.cam.global_basis.z.dot(aim.normalized()))

func render(dt):
	if !ear:
		ear=Ear.new(self)
		g.hud.add_child(ear)
		nodes.append(ear)
	ear.step(dt)
	Oracle.mist(g,smoothstep(0.,3.,age()/float(HZ)),_light(dt))
