extends RefCounted

# The war party of a computer tribe, after rival_war.gd: called together near
# home, marches as one, forms up outside bow range, strikes, goes on to the next
# place or home. Whom it strikes is weighed anew each time among all enemies:
# how strong they are there, how far away, how hurt their hearth is. Where no
# road leads, boats carry it across (bot_sea.gd).
const FORM=14.     # metres before the target
var g
var w
var b              # bot.gd

func _init(game,owner_ref):
	g=game
	w=g.world
	b=owner_ref

static func fresh()->Dictionary:
	return {"phase":"rest","kind":"","ids":[],"size":0,"gate":-1,"site":0,"foe":-1,"p":Vector2.ZERO,"gather":Vector2.ZERO,"form":Vector2.ZERO,
		"sea":false,"since":.0,"until":.0,"begun":.0,"next":-1.,"asked":.0,"quiet":.0,"parties":0,"won":0,"lost":0,"pressed":0,"sour":{}}

func m()->Dictionary:return b.s.war

# On an open plain nobody sends handfuls: a whole army comes, and the gate in the
# middle is where the armies meet.
func field()->bool:return !w.match_map.get("plain",[]).is_empty()

func massing()->bool:
	return m().phase=="rest" and _next()-g.elapsed<14. and b.spare().size()>=5

func _next()->float:
	if m().next<.0:m().next=b.level.first+b.dice(24)
	return m().next

# --- where to ------------------------------------------------------------------

# What stands around p for the defence, lookouts included.
func guard(p:Vector2,r:float)->float:
	var n=.0
	for u in b.foes:
		if u.p.distance_squared_to(p)<r*r:n+=b.worth(u)
	for t in g.climate.towers:
		if t.hp>.0 and g.tribes.is_enemy(b.row,t.team) and t.p.distance_squared_to(p)<r*r:n+=.5+.7*int(t.get("gunner",0)>0)
	return n

func plan(have:float)->Dictionary:
	var t=g.elapsed
	var best={}
	var value=-INF
	# With time everybody dares more: a match has to come to an end.
	var nerve=b.level.nerve*lerpf(1.,.55,clampf((t-b.level.siege*1.5)/480.,.0,1.))*(1. if t<b.level.siege*3. else .7)
	var options=[]
	for foe in b.enemies():
		var walk=w.reachable(b.home,foe.home)
		if !walk and !b.sea.usable():continue
		var there=guard(foe.home,15.)
		var all=.0
		for u in b.foes:
			if u.team==foe.row:all+=b.worth(u)
		# A hearth falls in ten seconds under eight pairs of hands. A party that
		# goes straight for it need not beat everybody who stands about.
		var need=(there*.7+maxf(.0,all-there)*.1)*nerve+3.
		var way=b.home.distance_to(foe.home)
		if t>=b.level.siege or need*1.6<have:
			options.append({"kind":"siege","gate":-1,"site":_hearth(foe.row),"foe":foe.row,"p":foe.home,"need":need,"sea":!walk,
				"prize":18.+(480.-foe.hp)*.03+minf(14.,maxf(.0,t-b.level.siege)*.03)-way*.05})
		var roof=_roof(foe.row)
		if roof and t<b.level.siege*1.6:
			var gd=guard(roof.p,8.)+there*.3
			options.append({"kind":"raid","gate":-1,"site":roof.id,"foe":foe.row,"p":roof.p,"need":gd*nerve+2.,"sea":!w.reachable(b.home,roof.p),"prize":8.-way*.05})
	for i in g.gates.size():
		var gate=g.gates[i]
		if b.ours(gate) or b.too_soon(i):continue
		var walk=w.reachable(b.home,gate.p)
		# A free gate on land is taken by a few people on foot (bot.gd _gates). Over
		# the water it is worth a landing of its own, before anybody else sits there.
		if gate.row<0 and (walk or b.s.errands.any(func(e):return e.i==i)):continue
		if !walk and !b.sea.usable():continue
		options.append({"kind":"gate","gate":i,"site":0,"foe":gate.row,"p":gate.p,"need":(b.at_gate[i][0]+.4*guard(gate.p,8.5))*nerve+1.5,"sea":!walk,
			"prize":b.prized()*(1. if gate.row<0 else 1.5)+(18. if gate.row<0 else 10.+2.*g.gates.filter(func(x):return x.row==gate.row).size())+8.*float(field() and gate.p==Vector2.ZERO)-b.home.distance_to(gate.p)*.05})
	for o in options:
		o.prize+=b.dice(30)*.1-minf(o.need,40.)*.22-7.*float(t<m().sour.get(o.kind+str(o.foe),.0))
		if o.need>have:continue
		if o.prize>value:
			value=o.prize
			best=o
	return best

func _hearth(row:int)->int:
	for site in b.v.sites:
		if site.team==row and site.kind=="hearth":return site.id
	return 0

# The house of theirs that is guarded least.
func _roof(row:int):
	var best=null
	var cost=INF
	for site in b.v.sites:
		if site.team!=row or site.state=="ruin" or site.kind in ["hearth","lookout"]:continue
		var c=guard(site.p,7.)*2.+site.p.distance_to(b.home)*.2-(2. if site.kind=="hall" else .0)
		if c<cost or (c==cost and site.id<best.id):
			cost=c
			best=site
	return best

func _along(road,far:float,back=false)->Vector2:
	var line=road.duplicate()
	if back:line.reverse()
	var at=line[0]
	for q in line:
		var span=at.distance_to(q)
		if span>=far:return at.move_toward(q,far)
		far-=span
		at=q
	return at

# An enemy who has just lost his people, an attack beaten off: now or never.
func _opening()->bool:
	if g.elapsed<b.level.siege or b.level.tricks<2:return false
	var have=b.strength(b.spare().filter(func(u):return u.hp>u.max*.5))
	if have<7.:return false
	for foe in b.enemies():
		if !w.reachable(b.home,foe.home) and !b.sea.usable():continue
		var all=2.
		for u in b.foes:
			if u.team==foe.row and u.role!="hand":all+=b.worth(u)
		if all*1.5<have:return true
	return false

# --- calling a party together ----------------------------------------------------

func _muster()->float:
	if b.s.alert:return 2.
	if b.sea.idle() and _next()-g.elapsed>4. and b.spare().size()>=8:m().next=g.elapsed+4.
	if _opening():
		if _next()>g.elapsed:m().next=g.elapsed
		_thin()
	if g.elapsed<_next():return 2.
	var pool=b.on_land(b.spare()).filter(func(u):return !u.hero and !b.fighting(u) and u.hp>u.max*.5)
	var keep=2 if pool.size()<14 else 3
	if g.elapsed<m().asked:return 2.
	m().asked=g.elapsed+5.
	var late=g.elapsed-_next()
	if pool.size()-keep<(9 if field() and late<90. else 4):
		# Too few at home: whoever sits at a quiet gate comes too, after a while.
		if late>60.:_thin()
		return 2.
	var hero=b.tribe.leader
	var leads=hero and b.ready(hero) and hero.hp>hero.max*.7 and !b.taken().has(hero.id) and (m().parties>=(4 if b.level.tricks<3 else 1) or g.elapsed>b.level.siege*1.4)
	b.by_distance(pool,b.home)
	var men=pool.slice(0,pool.size()-keep)
	var have=b.strength(men)+(2. if leads else .0)
	var aim=plan(have*(1. if late<100. else 1.35))
	if aim.is_empty():return 2.
	# Not more than it needs, but never a handful.
	var want=clampi(ceili(aim.need*1.5),5,men.size())
	if g.elapsed>b.level.siege or aim.kind=="siege" or field():want=men.size()
	# From now on hearths count. Rather a little later and with everybody. Boats
	# are not kept waiting for that: a gate over there is worth a trip too.
	var most=9+int((g.elapsed-b.level.siege)/110.)
	if aim.sea:most=mini(most,b.sea.seats())
	if g.elapsed>b.level.siege and late<(40. if aim.sea else 120.) and (aim.kind!="siege" and !aim.sea or men.size()<mini(most,b.troops.size()-3)):
		_thin()
		return 2.
	# A village across the sea is stormed with full boats or not at all: a
	# handful at the foreign beach is lost before the next one lands.
	if aim.sea and aim.kind=="siege" and late<240. and mini(men.size(),b.sea.seats())<mini(5*b.level.boats,b.troops.size()-3):
		_thin()
		return 2.
	men=_mixed(men,want)
	if leads and (!aim.sea or b.level.tricks>2 and men.size()>8):men.append(hero)
	return _start(aim,men)

func _start(aim:Dictionary,men:Array)->float:
	var s=m()
	for key in ["kind","gate","site","foe","p","sea"]:s[key]=aim[key]
	s.ids=b.ids(men)
	s.size=men.size()
	s.parties+=1
	s.pressed=0
	s.quiet=.0
	s.begun=g.elapsed
	if s.sea:
		s.gather=b.sea.quay()
		s.form=b.sea.beach(s.p,s.kind=="gate")
		if s.form==Vector2.INF or !b.sea.carry(s.ids,s.form):
			_rest()
			s.next=g.elapsed+30.
			return 2.
		_phase("sail",150.+40.*ceili(s.size/5.))
		return 2.
	var road=w.path(b.home,s.p)
	if road.size()<2:
		_rest()
		return 2.
	var long0=.0
	for i in range(1,road.size()):long0+=road[i-1].distance_to(road[i])
	s.gather=_along(road,minf(9.5,long0*.35))
	s.form=_along(road,FORM,true) if long0>32. else s.gather
	_phase("gather",18.)
	_send(men,s.gather,b.home,true)
	return 1.6

# A front line, bows behind it, a priest for every six.
func _mixed(men:Array,n:int)->Array:
	var room={"mage":1,"mender":1+n/7,"slinger":ceili(n*.5),"guardian":n}
	var out=[]
	for round0 in 2:
		for u in men:
			if out.size()>=n:break
			if u in out or round0==0 and room.get(u.role,0)<=0:continue
			room[u.role]=room.get(u.role,0)-1
			out.append(u)
	return out

# Those at gates nobody looks at go home for the next party.
func _thin():
	for i in b.s.posts.keys():
		if b.at_gate[i][0]>.0 or b.s.posts[i].size()<2 or !w.reachable(b.home,g.gates[i].p):continue
		b.s.posts[i]=b.s.posts[i].slice(0,1)
		return

# Help for an ally: the same party with another aim.
func aid(pool:Array,ally:int,p:Vector2,threat:float):
	var men=pool.filter(func(u):return !u.hero and !b.fighting(u) and u.hp>u.max*.4)
	var n=mini(men.size()-2,ceili(threat*1.2)+2)
	if n<3:return
	b.by_distance(men,p)
	var s=m()
	var next=_next()
	_start({"kind":"aid","gate":-1,"site":0,"foe":ally,"p":p,"sea":false},men.slice(0,n))
	if s.phase=="rest":return
	s.next=maxf(next,g.elapsed+40.)
	_phase("march",60.)
	_send(b.people(s.ids),s.p,b.home)

# --- on the way --------------------------------------------------------------------

func _phase(name:String,span:float):
	var s=m()
	s.phase=name
	s.since=g.elapsed
	s.until=g.elapsed+span

func _rest():
	var s=m()
	s.phase="rest"
	s.ids=[]
	s.gate=-1
	s.sea=false
	b.sea.drop("war")

# Fighters to p, bows a little behind them, priests and the Navigator last.
func _send(crew:Array,p:Vector2,from:Vector2,forced=false):
	var line=[[],[],[]]
	for u in crew:
		if !b.ready(u):continue
		line[0 if u.role=="guardian" else (1 if u.role in ["slinger","mage"] else 2)].append(u)
	var back=p.direction_to(from) if p.distance_squared_to(from)>1. else Vector2.ZERO
	for i in 3:
		if line[i].is_empty():continue
		var q=p+back*[.0,2.6,5.2][i]
		if i and (!w.passable(q) or w.altitude(q)<.2):q=p
		b.go(line[i],q,forced)

func drive()->float:
	var s=m()
	if s.phase=="rest":return _muster()
	var crew=b.people(s.ids)
	s.ids=b.ids(crew)
	if crew.is_empty():
		_lost()
		return 2.
	match s.phase:
		"gather":return _gather(crew)
		"march":return _march(crew)
		"sail":return _sail(crew)
		"assault":return _assault(crew)
		"back":return _back(crew)
	return 2.

func _lost():
	var s=m()
	s.lost+=1
	s.sour[s.kind+str(s.foe)]=g.elapsed+240.
	_rest()
	s.next=maxf(s.next,g.elapsed+b.level.raid*.8)

func _near(crew:Array,p:Vector2,r:float)->int:
	return crew.filter(func(u):return u.p.distance_squared_to(p)<pow(r+(5. if u.hero or u.role=="mender" else .0),2.)).size()

# Whoever was held up or thrown aside comes on again.
func _again(crew:Array,p:Vector2,r:float,from:Vector2,forced=false):
	var late=crew.filter(func(u):return b.ready(u) and !b.walking(u) and !b.fighting(u) and u.cast<=.0 and u.p.distance_squared_to(p)>pow(r+(5. if u.hero or u.role=="mender" else (2.6 if u.role in ["slinger","mage"] else .0)),2.))
	if !late.is_empty():_send(late,p,from,forced)

func _gather(crew:Array)->float:
	var s=m()
	_again(crew,s.gather,5.,b.home,true)
	if _near(crew,s.gather,5.5)<ceili(crew.size()*.75) and g.elapsed<s.until:return 1.2
	_phase("march",40.+s.gather.distance_to(s.form)*1.6)
	s.next=g.elapsed+b.level.raid+b.dice(20)
	_send(crew,s.form,s.gather)
	return 1.6

func _march(crew:Array)->float:
	var s=m()
	if s.kind=="aid":
		if _near(crew,s.p,9.)*2>=crew.size() or g.elapsed>=s.until:_phase("assault",70.)
		else:_again(crew,s.p,6.,b.home)
		return 1.6
	_again(crew,s.form,5.,s.gather)
	# Held up on the way: they fight it out, and go on together.
	var hot=crew.filter(b.fighting).size()
	if hot*3>=crew.size() and g.elapsed<s.since+200.:s.until=maxf(s.until,g.elapsed+12.)
	if crew.size()<=s.size*.4 and s.kind!="aid":
		s.lost+=1
		return _home(crew)
	if _near(crew,s.form,6.)>=ceili(crew.size()*.75) or g.elapsed>=s.until:
		_phase("assault",{"raid":60.,"gate":75.,"siege":130.}[s.kind])
		_send(crew,_mark(),s.form)
	return 1.4

func _sail(crew:Array)->float:
	var s=m()
	var over=crew.filter(func(u):return !u.ship and !u.transport and u.debark<=.0 and w.reachable(u.p,s.form))
	var busy=b.sea.moving("war")
	# Under attack at the beach nobody waits for the last boat.
	var hot=over.size()*10>=crew.size()*6 and over.any(b.fighting)
	if over.size()>=crew.size() or hot or (over.size()>=4 or !busy) and g.elapsed>=s.until or !busy and over.size()>0:
		if over.size()<2:
			b.sea.fetch(b.ids(over))
			_rest()
			return 2.
		# Who is still landing under fire comes after them.
		s.ids=b.ids(crew if hot else over)
		s.size=over.size()
		b.sea.drop("war")
		s.next=g.elapsed+b.level.raid*.6
		s.gather=s.form
		_phase("assault",{"raid":80.,"gate":80.,"siege":170.}[s.kind])
		_send(over,_mark(),s.form)
	elif !busy or g.elapsed>=s.until+60.:_rest()
	return 2.

# The fleet has left with these people, the others stay at home.
func embarked(list:Array):
	var s=m()
	s.ids=list.duplicate()
	s.size=list.size()
	_phase("sail",150.)

# The point the line goes to: beside the walls, so that people come first.
func _mark()->Vector2:
	var s=m()
	var site=_target()
	if site==null:return s.p
	var from=s.form if s.form.distance_squared_to(site.p)>4. else b.home
	var q=site.p+site.p.direction_to(from)*(site.r+1.2)
	return q if w.passable(q) else site.p

func _target():
	var s=m()
	var site=b.v.registry.get(s.site) if s.site else null
	return site if site and site.state!="ruin" and b.v.health(site)>.0 else null

func _assault(crew:Array)->float:
	var s=m()
	var middle=Vector2.ZERO
	for u in crew:middle+=u.p/crew.size()
	var own=b.strength(crew)
	var them=.0
	for u in b.foes:
		if u.p.distance_squared_to(middle)<121.:them+=b.worth(u)
	for u in b.pals:
		if u.p.distance_squared_to(middle)<121.:own+=b.worth(u)
	var hero=b.tribe.leader
	if hero and hero.id in s.ids and hero.hp<hero.max*.42:
		s.ids.erase(hero.id)
		b.go([hero],b.home.move_toward(s.gather,3.),true)
	# Beaten: less than half still stand and the others are more.
	var bold=1.6 if g.elapsed>b.level.siege*2. else 1.
	if crew.size()<=s.size*.5 and them>own*bold or them>own*2.2*bold+1.5:
		s.lost+=1
		s.sour[s.kind+str(s.foe)]=g.elapsed+180.
		return _home(crew)
	if s.kind=="aid":
		var list=b.foes.filter(func(u):return u.role!="hand" and u.p.distance_squared_to(g.tribes.list[s.foe].home)<400.)
		if list.is_empty():
			s.quiet+=1.6
			if s.quiet>8. or !g.tribes.alive(s.foe):
				s.won+=1
				return _home(crew)
			return 1.6
		s.quiet=.0
		b.by_distance(list,middle)
		_again(crew,list[0].p,5.,b.home)
		return 1.6
	if s.gate>=0:
		var gate=g.gates[s.gate]
		_again(crew,gate.p,3.4,s.form)
		if b.ours(gate) and b.at_gate[s.gate][0]<=.0:
			s.won+=1
			if gate.row==b.row:
				var stay=crew.filter(func(u):return !u.hero)
				b._garrison(s.gate,stay)
				for id in b.s.posts.get(s.gate,[]):s.ids.erase(id)
			return _press(b.people(s.ids))
	else:
		var site=_target()
		if site==null or !g.tribes.alive(s.foe):
			s.won+=1
			return _press(crew)
		# Nobody disputes the walls: down with them. Before a hearth the front
		# line does not wait for that, once it has learned how matches are won.
		var storm:bool=s.kind=="siege" and g.elapsed>b.level.siege*(2.-.33*b.level.tricks)
		var free0=[]
		for u in crew:
			if !b.ready(u) or u.delay>.0 or u.cast>.0 or u.role not in ["guardian","slinger","mage"]:continue
			var close=b.foes.any(func(x):return x.p.distance_squared_to(u.p)<30.)
			if (!close or storm and u.role=="guardian") and !(u.pin==site.id and u.pin_type=="site") and (u.p.distance_squared_to(site.p)<144. or !b.walking(u)):free0.append(u)
		if !free0.is_empty():b.go(free0,site.p)
		_again(crew.filter(func(u):return u.role not in ["guardian","slinger","mage"]),_mark(),4.,s.form)
	if g.elapsed<s.until:return 1.5
	if s.kind=="siege" and own>them and crew.size()>2 and middle.distance_squared_to(s.p)<400. and g.elapsed<s.begun+420.:
		s.until=g.elapsed+20.
		return 1.5
	return _home(crew)

# The next place within reach while the party is still strong.
func _press(crew:Array)->float:
	var s=m()
	if crew.size()<maxi(3,ceili(s.size*.5)) or s.pressed>=4:return _home(crew)
	var have=b.strength(crew)
	var middle=crew[0].p
	var best={}
	var cost=INF
	for foe in b.enemies():
		if !w.reachable(middle,foe.home) or g.elapsed<b.level.siege and guard(foe.home,15.)*1.6>have:continue
		var need=guard(foe.home,15.)*b.level.nerve+1.
		var c=middle.distance_to(foe.home)+need
		if need<=have and c<cost:
			cost=c
			best={"kind":"siege","gate":-1,"site":_hearth(foe.row),"foe":foe.row,"p":foe.home}
	for i in g.gates.size():
		var gate=g.gates[i]
		if b.ours(gate) or b.too_soon(i) or !w.reachable(middle,gate.p):continue
		var c=middle.distance_to(gate.p)+b.at_gate[i][0]*2.
		if b.at_gate[i][0]*b.level.nerve+1.<=have and c<cost and c<45.:
			cost=c
			best={"kind":"gate","gate":i,"site":0,"foe":gate.row,"p":gate.p}
	if best.is_empty():return _home(crew)
	for key in best:s[key]=best[key]
	s.form=middle
	s.pressed+=1
	_phase("assault",50.+middle.distance_to(s.p)*1.2)
	_send(crew,_mark(),middle)
	return 1.6

func _home(crew:Array)->float:
	var s=m()
	_phase("back",70.)
	if crew.is_empty():
		_rest()
		return 2.
	if !w.reachable(crew[0].p,b.home):
		# They wait at the beach for a boat.
		b.go(crew,s.form,true)
		b.sea.fetch(s.ids)
		_rest()
		return 2.
	_send(crew,b._guard_place(),s.p,true)
	return 2.

func _back(crew:Array)->float:
	var s=m()
	var p=b._guard_place()
	_again(crew,p,9.,s.p,true)
	if _near(crew,p,12.)>=crew.size() or g.elapsed>=s.until:_rest()
	return 2.

# --- calls from the brain -------------------------------------------------------------

# The village is attacked by more than it can hold.
func call_home(danger:float)->Array:
	var s=m()
	if s.phase in ["rest","sail"] or s.kind=="aid" and s.phase=="assault":return []
	var crew=b.people(s.ids)
	if crew.is_empty():return []
	var far=crew[0].p.distance_to(b.home)
	if s.phase!="gather" and far>45. and (danger<6. or s.kind=="siege" and s.phase=="assault"):return []
	if !w.reachable(crew[0].p,b.home):return []
	_rest()
	s.next=g.elapsed+25.
	return crew

# A party that still waits for its boats is needed on this side of the water.
func ashore(p:Vector2)->Array:
	var s=m()
	if s.phase!="sail":return []
	var crew=b.people(s.ids).filter(func(u):return !u.ship and w.reachable(u.p,p) and u.p.distance_squared_to(b.sea.quay())<400.)
	if crew.is_empty():return []
	var list=b.ids(crew)
	b.sea.leave(list)
	s.ids=s.ids.filter(func(id):return id not in list)
	if s.ids.is_empty():_rest()
	s.next=maxf(s.next,g.elapsed+20.)
	return crew

func halt_plans():
	if m().phase=="rest":m().next=maxf(_next(),g.elapsed+12.)

# Somebody holds every gate: a party that is out turns there.
func turn_to_gate(i:int):
	var s=m()
	if s.phase not in ["gather","march","assault"] or s.sea or s.gate==i or s.kind=="siege" and s.phase=="assault" and g.tide.held.max()<30.:return
	var crew=b.people(s.ids)
	if crew.is_empty() or !w.reachable(crew[0].p,g.gates[i].p):return
	s.kind="gate"
	s.gate=i
	s.site=0
	s.foe=g.gates[i].row
	s.p=g.gates[i].p
	s.form=crew[0].p
	_phase("assault",60.+crew[0].p.distance_to(s.p)*1.3)
	_send(crew,s.p,s.form)
