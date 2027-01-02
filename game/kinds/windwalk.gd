extends "res://kinds/base.gd"

# Mission 6. The road with the wind reader. She walks as long as two of ours
# keep her company. On the way out trouble depends on how loud we were at the
# lookouts. On the way back a patrol crosses the road in the dark: whoever
# stands still is not there, whoever moves is five fights richer.
const COMPANY=2
const NEAR=8.5
const HUSH_AT=.5
const HOLD=11           # seconds until the last of them is off the road
const GLARE=36          # ticks of movement they need to notice
const EYES=12.
const WALKERS=5
const SCOUT_AT=.13      # a balloon with a lamp comes over before that
const POOL=4.6          # its light on the ground
const CREW=3

func enter():
	var u=her()
	if u==null:_meet()
	s().leg=0
	s().reached=0
	s().hits=0
	s().trip=0
	s().aux.whole=maxi(1,roundi(_rest(her())*10.))
	# Those who come with us from the last beat keep their old quarrels.
	s().foes=v.front.surviving(s().foes)

func _meet():
	s().caravan.clear()
	var from=v.locate(task().get("from","west"))
	var spot=w.nearest(from+from.direction_to(g.RED)*2.4,10)
	var u=v.guest(spot if spot!=null else from,false,"woman")
	if u:
		s().head=u.egress.to if u.get("egress") else u.p
		s().muster=s().head

func her():
	if s().caravan.is_empty():return null
	var u=g.by_id(s().caravan[0])
	return u if u and !u.team else null

func _rest(u):
	if u==null:return 0.
	var way=w.path(u.p,site())
	var d=0.
	var p=u.p
	for q in way:
		d+=p.distance_to(q)
		p=q
	return d

func gone():return clampf(1.-aux("rest",aux("whole",1))/float(maxi(1,aux("whole",1))),0.,1.)
func hushing():return aux("hush")>0 and aux("over")==0
func hush_left():return maxi(0,ceili(HOLD-(s().clock-aux("hush"))/float(HZ)))

func step():
	if hushing() or aux("over")==1:_cover()
	if aux("scout")>0:_fly()
	if s().clock%8:return
	var u=her()
	if u==null:
		if s().clock%(4*HZ)==0:_meet()
		return
	if s().clock%HZ==0:
		s().foes=v.front.surviving(s().foes)
		s().aux.rest=roundi(_rest(u)*10.)
	s().reached=mini(255,v._anchored(u.p,NEAR))
	s().head=u.p
	if u.hp<=1.05:
		u.stun=maxf(u.stun,.55)
		s().horn=s().clock+2*HZ
		u.hp=2.
	if s().clock>s().horn:u.hp=minf(u.max,u.hp+.9)
	if hushing():
		_hold(u)
		_watch()
		return
	if _scouting(u):
		_hold(u)
		return
	if aux("over")>0 and !s().fired.has(v.page()+":hush+8"):
		# Said once they are past, or once the fight is over.
		var quiet=aux("over")==1 and s().clock-aux("ended")>=2*HZ
		if quiet or (aux("over")==2 and s().foes.is_empty() and s().clock-aux("ended")>=3*HZ):v.tale.event("hush+8")
	if s().reached<COMPANY or s().horn>s().clock:
		_hold(u)
		return
	_trouble(u)
	if task().get("hush",false) and aux("hush")==0 and gone()>=HUSH_AT and foes(u.p,14.)==0:
		_down(u)
		return
	v._repath_guide(u,site())
	if u.delay<=.0 and u.stun<=.0 and !u.foe and u.index>=u.route.size() and u.p.distance_squared_to(site())>6.:
		if !g.order(u,site()) and s().clock>s().notice_at and w.edits.is_empty():
			s().notice_at=s().clock+12*HZ
			g.inform("The road is cut. She needs a way round.",4.)
	if s().clock%24<8:_follow(u)

func _hold(u):
	s().hits=0
	if u.index<u.route.size() and !u.foe:
		u.index=u.route.size()
		u.order=false
		u.goal=u.p
		u.anchor=u.p

# The company closes up by itself. An order of the player always comes first.
func _follow(u):
	var ahead=ahead_of(u,3.2)
	for a in g.units:
		if a.team or a.role in ["hand","turncoat"] or a.get("mustered",false) or !v.eligible(a):continue
		if a.order or a.foe or a.pin or a.auto_chase or a.transport or !a.chain.is_empty():continue
		if a.cast>0. or a.delay>0. or a.index<a.route.size():continue
		if a.p.distance_squared_to(u.p)>64. or a.p.distance_squared_to(ahead)<8.:continue
		var spot=w.nearest(ahead+Vector2.from_angle(a.id*2.4)*1.7,4)
		if spot!=null:g.order(a,spot)

func ahead_of(u,distance):
	var p=u.p
	var way=u.route.slice(u.index) if u.index<u.route.size() else w.path(u.p,site())
	for q in way:
		if p.distance_to(q)>=distance:return p.move_toward(q,distance)
		distance-=p.distance_to(q)
		p=q
	return p

# --- trouble on the way out -----------------------------------------------------
func _trouble(u):
	var list=task().get("trouble",[]) if s().memory.get("quiet6",true) else task().get("loud",[])
	var n=aux("trouble")
	if n>=list.size() or gone()<list[n][0] or gone()>.93:return
	var spot=w.nearest(ahead_of(u,9.5),6)
	if spot==null or !w.reachable(spot,u.p):return
	s().foes.append_array(v.front.raid(spot,u.p,maxi(2,roundi(list[n][1]*v.tale.raid_scale()))))
	s().aux.trouble=n+1
	g.mixbus.spot("horn",spot,.26,6.,888+n)
	g.inform("Soldiers on the road ahead. Keep her behind you." if n==0 else "More of them. They heard the warning fire.",4.)
	v.trace(["road",n+1,spot,s().foes.size()])

# --- the lamp in the sky -----------------------------------------------------------
# On the way home a scout balloon drifts along the road first. Its pool of
# light teaches the rule: what stands still up here is only a stone.
func scout():
	return g.fleet.get_craft(aux("scout")) if aux("scout")>0 else null

func _scouting(u):
	if !task().get("hush",false):return false
	if aux("scouted")==0 and gone()>=SCOUT_AT:
		var from=w.nearest(ahead_of(u,21.),12)
		var road=from
		if from!=null and g.porter.seen(from,3.,4.):
			var away=g.porter.hidden(from,u.p,2.,38.)
			if away!=null:from=away
		if from==null:
			s().aux.scouted=s().clock
			return false
		var c=g.fleet.insert("airship",from,1)
		c.dock=from
		g.fleet.art.create(c,true)
		c.alt=w.altitude(from)+2.6
		# From further off it comes a little faster, so it is here in time.
		c.swift=clampf(from.distance_to(u.p)/21.,1.,1.8)
		var past=w.nearest(u.p+road.direction_to(u.p)*7.,8)
		s().marks.append({"id":"past","p":past if past!=null else u.p,"at":0,"done":0})
		s().aux.scout=c.id
		s().aux.scouted=s().clock
		g.inform("A balloon with a lamp, coming down the road. Stand still when the light goes over you.",5.)
		v.trace(["scout balloon",c.id,from])
	var c=scout()
	return c!=null and aux("warned")==0 and c.p.distance_to(u.p)<11. and s().clock-aux("scouted")<26*HZ

func _fly():
	var c=scout()
	if c==null or c.hp<=0. or c.action=="diverted":
		if c==null or c.hp<=0. or c.action=="diverted":
			s().aux.scout=0
			g.inform("It's down. Keep walking before anybody comes to look.",3.5)
			v.trace(["scout down"])
		return
	var goal=mark("past")
	if s().clock%20==0 and c.phase!="moving":
		if goal and goal.done==0 and c.p.distance_squared_to(goal.p)>9.:g.fleet.navigate(c,goal.p,false)
		elif goal and goal.done==0:
			goal.done=1
			g.fleet.navigate(c,g.RED+Vector2(-5,2),false)
		else:
			s().aux.scout=0
			return
	if aux("warned")>0 or s().clock%8:return
	var bad=null
	for o in near(c.p,POOL):
		if o.moving and !_under(o):bad=o
	s().aux.glint=aux("glint")+8 if bad else maxi(0,aux("glint")-4)
	if aux("glint")<GLARE:return
	s().aux.warned=s().clock
	var spot=w.nearest(ahead_of(her(),11.),8) if her() else null
	if spot!=null:s().foes.append_array(v.front.raid(spot,bad.p,CREW))
	g.mixbus.spot("horn",c.p,.4,6.,891)
	g.inform("The lamp has stopped on us. They're coming to look!",3.5)
	v.trace(["caught in the lamp",bad.id])

# --- nobody breathe ---------------------------------------------------------------
func _down(u):
	var p=ahead_of(u,8.5)
	var dir=(ahead_of(u,10.5)-ahead_of(u,6.5)).normalized().orthogonal()
	var a=_edge(p,dir)
	var b=_edge(p,-dir)
	# They come from the lower side and go up to the northern shore.
	if a.y<b.y:
		var c=a
		a=b
		b=c
	s().aux.hush=s().clock
	s().aux.glare=0
	s().marks.append({"id":"from","p":a,"at":0,"done":0})
	s().marks.append({"id":"to","p":b,"at":0,"done":0})
	for o in near(u.p,EYES+2.):
		g.combat.unpin(o)
		_hold(o)
	var band=v.front.raid(a,b,WALKERS)
	s().foes.append_array(band)
	s().aux.first=band[0] if !band.is_empty() else 0
	_hold(u)
	# The cloud is on them before anybody can loose an arrow.
	_cover()
	g.mixbus.spot("tv_splash2",a,.3,.4,889)
	v.tale.event("hush")
	v.trace(["hush",a,b,gone()])

func _edge(p,dir):
	var best=p
	for r in range(1,15):
		var q=p+dir*(r*.8)
		if !w.passable(q) or !w.reachable(q,p):break
		best=q
	return best

func walkers():
	var first=aux("first")
	if first==0:return []
	return s().foes.filter(func(id):return id>=first and id<first+WALKERS).map(func(id):return g.by_id(id)).filter(func(u):return u!=null)

# The cloud lies on the road and does the rest, for anybody who lets it.
func _cover():
	var early=hushing() and s().clock-aux("hush")<HZ*3/2
	for o in _ours():
		if early or !o.moving:o.veil=true
	var u=her()
	if u:u.veil=true

func _ours():
	var u=her()
	return near(u.p,EYES+4.) if u else []

func _under(o):
	for z in g.rites.zones:
		if z.id=="veil" and z.side==0 and z.p.distance_squared_to(o.p)<z.r*z.r:return true
	return false

func _watch():
	var row=walkers()
	var t=s().clock-aux("hush")
	var bad=null
	if t>HZ*3/2:
		for o in _ours():
			if !o.moving or _under(o):continue
			for e in row:
				if e.p.distance_squared_to(o.p)<EYES*EYES:
					bad=o
					break
			if bad:break
	s().aux.glare=aux("glare")+8 if bad else maxi(0,aux("glare")-4)
	var struck=false
	for e in row:
		if e.hp<e.max:
			# An arrow that was already in the air when they came is forgiven.
			if t<=HZ*3/2:e.hp=e.max
			else:struck=true
		elif e.foe:
			# A glance at somebody the cloud has already taken is no alarm.
			var o=g.by_id(e.foe)
			if o and (o.veil or t<HZ*3/2):
				g.combat.unpin(e)
				v.front._march(v.front._row().orders[e.id],e)
			else:struck=true
	if struck:v.trace(["they met somebody",row.map(func(e):return [e.id,e.p,e.foe,e.hp])])
	if aux("glare")>=GLARE or struck:
		_seen(bad if bad else her())
	elif t>=HOLD*HZ or row.is_empty():
		s().aux.over=1
		s().aux.ended=s().clock
		_send_off(row)
		g.inform("They're past.",2.5)
		v.trace(["they walked on"])

func _send_off(row):
	var shore=mark("to")
	for e in row:
		var job=v.front._row().get("orders",{}).get(e.id)
		if job and shore:job.post=shore.p

func mark(id):
	for m in s().marks:
		if m.id==id:return m
	return null

func _seen(o):
	s().aux.over=2
	s().aux.ended=s().clock
	for e in walkers():
		var job=v.front._row().get("orders",{}).get(e.id)
		if job:
			job.post=o.p
			job.goal=o.p
		g.order(e,o.p)
	g.mixbus.spot("horn",o.p,.4,6.,890)
	g.inform("They've seen us! Stand by her.",3.5)
	v.trace(["seen on the road",o.id])

func done():
	if s().clock%4:return false
	var u=her()
	if u==null or hushing():return false
	if s().talk.size()>0 or v.tale.speaking():
		if age()<150*HZ:return false
	return u.p.distance_squared_to(site())<11. and v._anchored(site(),7.5,COMPANY)>=COMPANY and foes(u.p,7.)==0

func leave():
	var u=her()
	if u:
		u.anchor=u.p
		u.goal=u.p
		u.index=u.route.size()
		u.order=false
		u.hp=u.max
	# The patrol that never saw us has gone home by another road.
	if aux("over")==1:
		for e in walkers():
			if near(e.p,14.).is_empty():
				v.front._row().orders.erase(e.id)
				s().foes.erase(e.id)
				g.porter.leave(e,"away")
	s().marks.clear()

# --- the card -----------------------------------------------------------------------
func target():
	var u=her()
	if u==null:return s().head
	return u.p if s().reached<COMPANY or hushing() or _lamp_near() else ahead_of(u,3.2)

func headline():return "Nobody breathe" if hushing() else ""
func progress():
	if hushing():return "Hold still   %d s"%hush_left()
	if s().horn>s().clock:return "Taking cover"
	if s().reached<COMPANY:return "She waits for two of you"
	return "%s   %d%%"%[str(task().site).capitalize(),roundi(gone()*100.)]
func ratio():return gone()
func banner():
	if hushing() or _lamp_near():return "Stand still"
	var u=her()
	if u and foes(u.p,8.)>0:return "Under attack"
	return "Taking cover" if s().horn>s().clock else ""
func _lamp_near():
	var c=scout()
	return c!=null and aux("warned")==0 and her()!=null and c.p.distance_to(her().p)<11.
func hint():
	if _lamp_near():return "Let the light go over you. Or bring the balloon down with Hornets."
	if hushing():return "Give no orders until they have passed. In a Hiding Mist you may move."
	if s().horn>s().clock:return "Stand beside her until she can walk again."
	if s().reached<COMPANY:return "Bring two people to the wind reader in green. She won't walk alone."
	return ""
