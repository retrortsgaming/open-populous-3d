extends "res://kinds/base.gd"

# Mission 6. Two lookouts with a lamp that swings over the road every eight
# seconds. A person in a red coat may stand in that light. Someone who keeps
# beside the ladder while the lamp looks away turns the crew: they put the
# lamp out and shoot at nobody. A hidden person or a Priest can do the same.
# Anything loud is seen by the other lookout, and that costs one alarm.
const SWING=8
const ARC=.95
const WIDTH=.4
const REACH=6.6
const BESIDE=2.9
# A Veil lasts eleven seconds and six of them are the walk to the ladder.
const NEED={"coat":4*HZ,"mender":6*HZ,"veil":2*HZ}
const NOTICE=36
const BAND=7
const AFTERMATH=45
# After an alarm nobody has to win a siege. A crew that has watched the other
# lamp go dark, or has burnt its oil for five minutes, leaves its ladder.
const NERVE=150
const OIL=300
# And when their patrol has been beaten, they don't wait for another one.
const DESERTED=75
const FORCE="Now bring down the lookouts. Firestorm does it from a distance."

static func facing(p,red,west,i,clock):
	# The rest direction is the road from West, away from their own fires.
	var base=(west-p).angle()
	return base+ARC*sin(TAU*(clock/(SWING*40.)+.37*i))

static func lit(p,i,clock,red,west,q):
	var d=q-p
	return d.length_squared()<REACH*REACH and absf(angle_difference(facing(p,red,west,i,clock),d.angle()))<WIDTH

# The two lookouts are there to be brought down.
func keeps():return []

func enter():
	var rows=v.state.posts if !v.state.posts.is_empty() else []
	for r in rows.slice(0,int(task().n)):
		# One that already fell in an earlier fight is old news to them.
		var t=g.combat.watch.get_id(r.id)
		s().marks.append({"id":"post%d"%r.id,"p":r.p,"at":0,"done":0 if t and t.hp>.0 else 2})
	_guards()

func posts():return s().marks.filter(func(m):return m.id.begins_with("post"))
func open_posts():return posts().filter(func(m):return m.done==0)
func tower(m):return g.combat.watch.get_id(int(m.id.substr(4)))
func loud():return aux("alarm")>0

# Two of them stroll on the high road between the villages. They have no
# lamp and no reason to look twice at their own colours.
func road(k):
	var way=w.path(v.locate("west"),g.RED)
	return way[clampi(int(way.size()*k),0,way.size()-1)] if !way.is_empty() else v.locate("west")

func _guards():
	var a=road(.62)
	var b=road(.36)
	var pair=v.front.raid(a,b,2)
	s().foes.append_array(pair)
	s().marks.append({"id":"beat_a","p":w.nearest(a,8),"at":0,"done":0})
	s().marks.append({"id":"beat_b","p":w.nearest(b,8),"at":0,"done":0})
	s().aux.pair=pair[0] if !pair.is_empty() else 0

func mark(id):
	for m in s().marks:
		if m.id==id:return m
	return null

func _stroll():
	var one=g.by_id(aux("pair"))
	if !one:return
	var goal=mark("beat_a" if aux("back") else "beat_b")
	if !goal:return
	if one.p.distance_squared_to(goal.p)<7. and one.index>=one.route.size():
		s().aux.back=1-aux("back")
		goal=mark("beat_a" if aux("back") else "beat_b")
		for id in s().foes:
			var job=v.front._row().get("orders",{}).get(id)
			if job and (id==one.id or id==one.id+1):
				job.post=goal.p
				job.goal=goal.p

func coats():
	return g.units.filter(func(u):return !u.team and u.role=="turncoat" and u.hp>.0 and !u.ship)

# near() counts who can hold ground. A coat holds none, but it can talk.
func folk(p,r):
	return g.units.filter(func(u):return !u.team and u.hp>.0 and !u.ship and u.role!="echo" and !u.get("mustered",false) and u.p.distance_squared_to(p)<r*r)

func hidden(u):
	return u.get("coat",false) or u.veil

func step():
	if s().clock%4:return
	if s().clock%HZ==0:
		s().foes=v.front.surviving(s().foes)
	if s().clock%20==0:_stroll()
	var row=posts()
	var seen=null
	var west=v.locate("west")
	for i in row.size():
		var m=row[i]
		if m.done>0:continue
		var t=tower(m)
		if t==null or t.hp<=.0:
			m.done=2
			g.fx.ritual(m.p,1,2.4)
			v.trace(["lookout down",m.id])
			if !open_posts().is_empty():_alarm(m.p)
			_count()
			continue
		if t.hp<t.max-.5 and !loud():_alarm(m.p)
		if g.get("covert") and g.covert.hushed.get(t.id,0)>g.tick_count:
			_turn(m,t)
			continue
		var work=0
		for u in folk(m.p,REACH):
			var beam=lit(m.p,i,s().clock,g.RED,west,u.p)
			if !hidden(u):
				if beam:seen=u
				if u.role!="mender":continue
			if u.p.distance_squared_to(m.p)>BESIDE*BESIDE*(1. if u.role!="mender" else 1.9) or u.moving:continue
			if u.foe:
				# Under the cloud a fighter keeps an eye on their Navigator but his hands off her.
				if !u.veil or u.reveal>0.:continue
				g.combat.unpin(u)
			# He does not talk while the light is on his own face.
			if beam and u.role=="turncoat":continue
			var need=NEED.coat if u.get("coat",false) else (NEED.mender if u.role=="mender" else NEED.veil)
			work=maxi(work,ceili(4.*1000./need))
		m.at=mini(1000,m.at+work) if work>0 else maxi(0,m.at-3)
		if m.at>=1000:_turn(m,t)
	if loud() and !open_posts().is_empty():
		var age=s().clock-aux("alarm")
		if patrol()>0:s().aux.erase("beaten")
		elif aux("beaten")==0:
			s().aux.beaten=s().clock
			g.inform("The patrol is beaten. Now bring down the lookouts.",4.)
		if aux("beaten")>0 and s().clock-aux("beaten")>DESERTED*HZ or age>OIL*HZ or (open_posts().size()<row.size() and age>NERVE*HZ):
			for m in open_posts():
				var t=tower(m)
				if t and t.hp>.0:_desert(m,t)
	if !loud():
		s().aux.noticed=mini(NOTICE,aux("noticed")+4) if seen else maxi(0,aux("noticed")-2)
		if aux("noticed")>=NOTICE:_alarm(seen.p)
	# A coat that walks past a guard is the first test of nerve.
	for u in coats():
		if !u.coat:continue
		for id in s().foes:
			var o=g.by_id(id)
			if o and o.p.distance_squared_to(u.p)<14.:v.tale.event("post1")

func _count():
	s().count=posts().filter(func(m):return m.done==1).size()

func _desert(m,t):
	_dark(m,t)
	m.done=2
	_count()
	g.inform("The last crew have climbed down and run for the valley. Their lamp is out.",4.)
	v.trace(["lookout deserted",m.id])

func _turn(m,t):
	_dark(m,t)
	_count()
	# The greeting is only told by somebody who was there to say it.
	if s().count==1 and coats().any(func(u):return u.p.distance_squared_to(m.p)<REACH*REACH):v.tale.event("post1")
	g.mixbus.spot("tv_paper1",m.p,.7,.3,886)
	g.inform("They have put the lamp out. They'll look the other way." if !open_posts().is_empty() else "Both lamps are out. The valley is open.",4.)
	v.trace(["lookout turned",m.id])

func _dark(m,t):
	m.done=1
	m.at=1000
	# Nobody's lookout now: their lamp burns low and gold, and they shoot at no one.
	t.origin_team=-1
	t.lock=0
	t.aim_age=.0
	g.combat.watch.sync_one(t)
	g.fx.ritual(m.p,4,2.2)

func _alarm(at):
	if loud():return
	s().aux.alarm=s().clock
	s().memory.quiet6=false
	v.tale.event("alarm")
	var from=w.nearest(g.RED+Vector2(-3.4,2.6),8)
	var post=open_posts()
	var fire=post[0].p if !post.is_empty() else at
	g.fx.burst(fire,g.FIRE,1.6,16)
	g.mixbus.spot("horn",fire,.6,9.,887)
	var aim=w.nearest(at,6)
	if from!=null and aim!=null:s().foes.append_array(v.front.raid(from,aim,maxi(3,roundi(BAND*v.tale.raid_scale()))))
	g.inform("The warning fire is lit. A patrol is coming down the road!",4.)
	v.trace(["alarm",at,s().foes.size()])

func patrol():
	return s().foes.filter(func(id):return id!=aux("pair") and id!=aux("pair")+1).size()

func done():
	if posts().is_empty():return true
	if !open_posts().is_empty():return false
	return !loud() or patrol()==0 or s().clock-aux("alarm")>AFTERMATH*HZ

func leave():
	s().memory.quiet6=!loud()

# --- the card -------------------------------------------------------------------
func working():
	return posts().any(func(m):return m.done==0 and m.at>60)

func target():
	var row=open_posts()
	if row.is_empty():return g.RED
	var from=g.BASE
	var list=coats()
	if !list.is_empty():from=list[0].p
	row.sort_custom(func(a,b):return a.p.distance_squared_to(from)<b.p.distance_squared_to(from))
	return row[0].p

func calls():
	return open_posts().map(func(m):return {"p":m.p,"h":3.3})

func progress():
	var row=posts()
	for m in row:
		if m.done==0 and m.at>60:return "Talking them round   %d%%"%roundi(m.at*.1)
	return "%d of %d lookouts out"%[row.size()-open_posts().size(),row.size()]

func ratio():
	var row=posts()
	if row.is_empty():return 1.
	var total=0.
	for m in row:total+=1. if m.done>0 else m.at*.0009
	return total/row.size()

func banner():
	if loud() and patrol()>0:return "Alarm. Beat the patrol first."
	if loud() and !open_posts().is_empty():return FORCE
	if aux("noticed")>8 and !loud():return "Their lamp is on you"
	return ""

func hint():
	if loud():return "They know. Beat the patrol, then bring the lookouts down. Firestorm does it from a distance." if patrol()>0 else FORCE
	var list=coats()
	if list.is_empty():
		if !s().aux.has("told") and g.village.dyes[0]<1:return "Hide two people in Hiding Mist at the foot of each lookout. Or come with an army."
		return "Train another Spy at the Dye House. Or bring the lookouts down by force."
	var bare=list.filter(func(u):return !u.coat)
	if bare.size()==list.size():return "The coat is off. Walk the Spy away from everyone. It goes back on after two quiet seconds."
	for m in open_posts():
		if m.at>0:return "Stay beside the lookout. He talks while the lamp is looking the other way."
		for u in list:
			if u.p.distance_squared_to(m.p)<120.:return "Stop right beside the lookout. Keep well away from their Navigator. She knows every face."
	return "Send only the Spy down the high road past West. Everyone else stays out of the lamplight."
