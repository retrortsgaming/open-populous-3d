extends "res://kinds/column.gd"

# Mission 4. Seven people walk down from Crown to Reach in a snowfall, and
# only toward a fire they can see. A fire they have rested at burns on by
# itself, so the road behind them becomes a string of beads. Soldiers cut the
# road once, wolves come from behind once, on the dark stretch between two
# fires; no wolf enters the ring of a fire. The ring is five metres where they
# rest and round the fire they walk to, and half that round the ones they have
# left: with seven everywhere the lights covered the whole road, the pack
# found no place to stand and never came.
# Skyfire on a tree makes a fire too, for 90 seconds.
const Tale=preload("res://mission_4.gd")
const BLAZE=90*HZ
# Long enough to send two people ahead and light the next one meanwhile.
const SIT=18*HZ
# At the second fire they sing the whole verse before anybody gets up.
const SONG=16*HZ
const RING=5.
const LOW=2.5
const DARK=4.

func enter():
	Tale.embolden(v,true)
	var list=s().caravan.duplicate()
	while list.size()<int(task().n):
		var u=v.guest(Tale.seat(v,w.CROWN,list.size(),2.6),list.size()>=4,Tale.form(list.size()))
		if !u:break
		list.append(u.id)
	# The girl leads with her brother. The household whose fire died first
	# has walked furthest already and comes last.
	var order=[Tale.PIM,Tale.JORY,Tale.OSK,Tale.WIFE,Tale.HILD,Tale.PER,Tale.GIRL]
	var tail=[]
	match int(s().memory.get("cold4",-1)):
		0:tail=[Tale.OSK,Tale.WIFE]
		1:tail=[Tale.HILD,Tale.PER,Tale.GIRL]
		2:tail=[Tale.PIM,Tale.JORY]
	s().caravan.clear()
	for i in order:
		if i not in tail and i<list.size():s().caravan.append(list[i])
	for i in tail:
		if i<list.size():s().caravan.append(list[i])
	s().aux.gone=0
	s().aux.resting=0
	s().aux.stop=0
	s().aux.gather=s().clock
	_line()
	v.checkpoint()
	# The boy's ember, fed again while everyone comes up.
	var z=Tale.lit_near(v,w.CROWN,13.)
	s().marks.append({"id":"fire0","p":z.p if z else _flat(w.CROWN),"at":z.lit if z else s().clock,"done":0})
	wake()

func wake():
	Tale.embolden(v,true,false)
	Tale.burn(v)
	_rings()

func leave():
	for u in people():
		g.waypoints.cancel(u)
		u.anchor=u.p
		u.goal=u.p
		u.index=u.route.size()
	Tale.embolden(v,false)
	# They stay in our care until supper: state.caravan keeps their names.

func _rings():
	Tale.wary(v)
	if !g.wildlife or gathering():return
	for i in g.wildlife.embers.size():
		var e=g.wildlife.embers[i]
		if _beside(Vector2(e.x,e.y))<gone()-(6. if resting() else 1.):g.wildlife.embers[i].z=LOW
		else:g.wildlife.embers[i].z=RING

# How far down the road a fire burns. Measured once for each fire.
var places={}
func _beside(p):
	if places.has(p):return places[p]
	var best=INF
	var at=0.
	for k in ceili(total)+1:
		var d=along(k).distance_squared_to(p)
		if d<best:
			best=d
			at=float(k)
	places[p]=at
	return at

func _flat(p):
	for r in [2.6,3.2,2.,3.8]:
		for k in 12:
			var q=p+Vector2.from_angle(2.6+k*TAU/12.)*r
			if w.passable(q) and w.altitude(q)>.3 and absf(w.altitude(q)-w.altitude(p))<.4:return q
	return p

# The next fire down the road that nobody has sat at yet: walk level with it.
func fire_ahead():
	var best=null
	var used=beads()
	for z in g.council.circles.values():
		if z.lit<0 or used.any(func(m):return m.p==z.p and !m.id.begins_with("fireb")):continue
		var d=-1.
		var gap=4.5
		for k in 34:
			var at=gone()+2.+.5*k
			if at>total+.5:break
			var far=along(at).distance_to(z.p)
			if far<gap:
				gap=far
				d=at
		if d>0. and (best==null or d<best):best=d
	return best

func beads():return s().marks.filter(func(m):return m.id.begins_with("fire"))
func resting():return s().clock<aux("resting") or gathering()
func gathering():return aux("gather")>0

func _together():
	var band=people()
	var here=0
	for u in band:
		# Until they set off, wherever the first fire burns is the place to be.
		if u.p.distance_to(along(gone()))<9. or gathering() and u.p.distance_to(beads()[0].p)<4.5:here+=1
	return here==band.size()

func step():
	_line()
	if s().clock%8:return
	var band=people()
	if band.is_empty():return
	s().foes=v.front.surviving(s().foes)
	Tale.tend(v)
	Tale.tidy(v)
	Tale.burn(v)
	_rings()
	var hurt=_wounded(band)
	var head=along(gone())
	if gathering():
		_sit(band,beads()[0].p)
		if _together() or s().clock-s().aux.gather>50*HZ:
			s().aux.gather=0
			_rise(band)
		else:return
	var guarded=near(head,18.).size()>=2
	if !resting() and aux("stop")==0:
		var next=fire_ahead()
		if next!=null:s().aux.stop=roundi(next*100.)
	var goal=aux("stop")*.01
	if total-gone()<8.:goal=total
	if aux("sitting")>0 and !resting():
		s().aux.sitting=0
		_rise(band)
	if !resting() and guarded and hurt==0 and goal>gone() and !_huddle(band,head):
		s().aux.gone=roundi(minf(goal,gone()+PACE*8./HZ)*100.)
		if s().aux.gone>=roundi(goal*100.) and goal<total:_arrive(band)
	if !resting():
		for j in band.size():
			var u=band[j]
			if u.hp<=2. or u.stun>.5:continue
			var post=along(gone()-APART*j)
			# The last steps are not a queue any more: into the light, all of them.
			if gone()>=total-1.:post=Tale.seat(v,site(),j,2.+.25*j)
			if u.p.distance_to(post)>.7 and (u.index>=u.route.size() or u.goal.distance_to(post)>1.4):g.order(u,post)
	_ambush(head,band)
	_hunt(band)
	_kindness()
	s().aux.lost_wave=s().wave
	if gone()/maxf(1.,total)>.86:v.tale.event("last")

# Nobody walks into spears, and nobody walks on while something has hold of
# the last one. They bunch up and wait for us, but not for ever.
func _huddle(band,head):
	var trouble=s().foes.any(func(uid):
		var u=g.by_id(uid)
		return u!=null and u.team==1 and u.p.distance_to(head)<9.)
	if !trouble:
		for a in Tale.wolves(v):
			if band.any(func(u):return u.p.distance_to(a.p)<5.):trouble=true
	if !trouble:
		s().aux.huddle=0
		return false
	s().aux.huddle=aux("huddle")+8
	return aux("huddle")<45*HZ

# Halfway down the sick man's legs give out. He needs a shoulder, not a cure.
func _falter(band):
	if aux("fell")>0 or resting() or gone()/maxf(1.,total)<.5:return
	s().aux.fell=s().clock
	var ill=band.filter(func(u):return u.id not in s().small and u.id>s().caravan.min())
	var u=ill[ill.size()-1] if !ill.is_empty() else band[-1]
	u.hp=1.5
	s().aux.faint=u.id
	g.inform("The net maker's husband has sat down in the snow.",4.)
	v.trace(["sat down",u.id])

func _wounded(band):
	_falter(band)
	var a=s().aux
	var hurt=0
	for u in band:
		if u.hp>2.:continue
		u.hp=1.5
		hurt+=1
		v.tale.event("down")
		u.stun=.4
		if near(u.p,2.2).size()>0 or aux("gather")>0 or (u.id==aux("faint") and s().clock-aux("fell")>30*HZ):
			a["up%d"%u.id]=aux("up%d"%u.id)+8
			if a["up%d"%u.id]>=3*HZ:
				u.hp=u.max*.5
				a.erase("up%d"%u.id)
	if hurt==band.size():
		a.sat=aux("sat")+8
		if a.sat>25*HZ:
			a.sat=0
			for u in band:u.hp=u.max*.5
			for id in s().foes:
				var foe=g.by_id(id)
				if foe:g.hurt(foe,999.,true)
			Tale.scatter(v)
	else:a.erase("sat")
	return hurt

# At a fire: everybody sits round it and it burns on after they leave.
func _arrive(band):
	s().aux.resting=s().clock+(SONG if s().count==1 else SIT)
	s().aux.stop=0
	s().aux.sitting=1
	s().aux.rested=s().aux.gone
	s().count+=1
	var z=Tale.lit_near(v,along(gone()),5.)
	# A burning tree they have sat at becomes a proper fire.
	for m in s().marks:
		if z and m.p==z.p and m.id.begins_with("fireb"):m.id="fire"+m.id.substr(5)
	if z and beads().size()<16 and !beads().any(func(m):return m.p==z.p and m.done==0):
		s().marks.append({"id":"fire%d"%(beads().size()),"p":z.p,"at":z.lit,"done":0})
		Tale.burn(v)
	_sit(band,z.p if z else along(gone()))
	v.tale.event("rest%d"%s().count)
	v.trace(["rest",s().count,snappedf(gone()/total,.01)])

func _sit(band,p):
	if !g.council.circles.has(p):return
	var idle=band.filter(func(u):return u.hp>2. and !u.foe and u.get("chain",{}).is_empty() and u.p.distance_to(p)<12.)
	for u in band:
		if u.p.distance_to(p)>=12. and !u.foe and (u.index>=u.route.size() or u.goal.distance_to(p)>4.):g.order(u,Tale.seat(v,p,u.id,2.2))
	if idle.is_empty():return
	var slots=g.council.seats(p,idle,g.council.nearby(p))
	for i in mini(slots.size(),idle.size()):g.waypoints.sentry(idle[i],p,slots[i],g.council.circles[p].lit)

func _rise(band):
	for u in band:
		g.waypoints.cancel(u)
		u.index=u.route.size()

# Out of the last fire's light and not yet at the next one, with road to go.
func _dark():
	if resting() or gone()-aux("rested")*.01<DARK or total-gone()<6.:return false
	if aux("stop")>0 and aux("stop")*.01-gone()<DARK:return false
	return !g.wildlife or _straggler(people())!=null

# The last one who walks outside every ring of light.
func _straggler(band):
	for i in range(band.size()-1,-1,-1):
		if band[i].hp>2. and !g.wildlife.protected_at(band[i].p):return band[i]
	return null

# Seven metres off, behind or beside them, with a straight way to them.
func _lair(u):
	var back=along(gone()-2.).direction_to(along(gone()-6.))
	for turn in [0.,.6,-.6,1.2,-1.2,1.8,-1.8]:
		for far in [7.,5.5]:
			var p=u.p+back.rotated(turn)*far
			if !g.wildlife.protected_at(p) and g.wildlife.dry(p) and g.wildlife.connected(p,u.p):return p
	return null

func _ambush(head,band):
	var plan=task().get("ambush",[])
	if s().wave>=plan.size() or (s().wave==1 and !_dark()) or gone()/maxf(1.,total)<plan[s().wave]:return
	var size0=maxi(3,roundi(int(task().get("size",6))*v.tale.raid_scale()))
	if s().wave==0:
		var spot=w.nearest(along(gone()+11.),9)
		if spot!=null:s().foes.append_array(v.front.raid(spot,head,size0))
		g.mixbus.spot("horn",head,.3,9.,850)
	else:
		s().aux.pack=4
		s().aux.packed=s().clock
		if g.mixbus.has_method("wolf"):g.mixbus.wolf(along(gone()-APART*band.size()-7.),1,"call",true)
	s().wave+=1
	v.tale.event("raid%d"%s().wave)
	v.trace(["ambush",s().wave])

# Four grey shapes behind the last lamp. They follow until they are beaten
# off or the line reaches a fire.
func _hunt(band):
	if aux("packed")==0 or !g.wildlife:return
	var prey=_straggler(band)
	var tail=prey.p if prey else along(gone()-APART*band.size())
	if aux("pack")>0:
		var at=_lair(prey) if prey else null
		if at!=null and Tale.wolf_at(v,at+Vector2.from_angle(aux("pack")*1.9)*1.2,aux("pack")):s().aux.pack-=1
		elif s().clock-s().aux.packed>12*HZ:s().aux.pack=0
	if resting() and s().clock-s().aux.packed>6*HZ:Tale.scatter(v)
	for a in Tale.wolves(v):
		if prey and a.target==0 and a.p.distance_to(tail)>2.6 and a.mode!="return":
			# The den of a hunting pack is wherever the last walker is.
			if g.wildlife.connected(a.den,a.den.move_toward(tail,.5)):a.den=a.den.move_toward(tail,.5)
			a.goal=a.den+Vector2.from_angle(a.id*2.4)*.8
			a.mode="walk"
	if s().clock-s().aux.packed>80*HZ:Tale.scatter(v)

# Three small things on the way, so the road is never only a road.
func _kindness():
	var a=s().aux
	if !a.has("mitten") and gone()>2.2:
		a.mitten=s().clock
		g.inform("Pim gives Jory his mitten back. It's still inside out.",5.)
		g.mixbus.spot("tv_paper2",along(gone()),.4,.4,852)
		v.trace(["the mitten"])
	# Only when the wolves are gone, or for the very last steps.
	var part0=gone()/maxf(1.,total)
	if !a.has("lamps") and (part0>.93 or part0>.74 and s().wave>=2 and s().foes.is_empty() and Tale.wolves(v).is_empty() and aux("pack")==0):
		a.lamps=s().clock
		g.inform("Somebody at Reach is putting lamps out along the road for them.",5.)
		v.trace(["lamps at Reach"])
	if a.has("lamps"):
		var k=s().clock-a.lamps
		var row=Tale.lamp_spots(v,3) if k<140 and k%48<8 else []
		if k/48<row.size():g.mixbus.spot("lamp_light",row[k/48],.7,.2,853+k/48)

func power(id,p):
	if id!="skyfire":return
	if Tale.wolves(v).any(func(a):return a.p.distance_to(p)<5.):Tale.scatter(v)
	# A struck tree burns, and a burning tree is as good as a campfire.
	if beads().size()>=16 or !g.council.nearby(p).any(func(o):return o.p.distance_to(p)<3.2):return
	var spot=w.nearest(p,3)
	if spot==null or Tale.lit_near(v,spot,3.5)!=null:return
	s().marks.append({"id":"fireb%d"%beads().size(),"p":spot,"at":g.tick_count,"done":0})
	Tale.burn(v)

func done():
	if s().clock%8:return false
	for m in beads():
		if m.id.begins_with("fireb") and m.done==0 and g.tick_count-m.at>BLAZE:m.done=s().clock
	var band=people()
	return !band.is_empty() and band.all(func(u):return u.p.distance_squared_to(site())<64.)

func target():
	_line()
	if gathering():return along(9.)
	if aux("stop")==0 and total-gone()>8.:return along(gone()+11.)
	return along(gone()+2.5)
func headline():return ""
func progress():
	if gathering():return "Everyone is coming up"
	if people().any(func(u):return u.hp<=2.):return "Someone is down"
	if s().clock<aux("resting"):return "Resting"
	if near(along(gone()),18.).size()<2:return "Bring two to the front"
	if aux("stop")==0 and total-gone()>8.:return "Light the next fire"
	return "%d%% of the way"%int(100.*gone()/maxf(1.,total))
func working():return !resting() and aux("stop")>0 and near(along(gone()),18.).size()>=2
func hint():
	if people().any(func(u):return u.hp<=2.):return "Stand beside the one who sat down. They'll get up again."
	if gathering() or resting():return "Send two people ahead now and light the next fire on the road."
	if near(along(gone()),18.).size()<2:return "Bring two of ours to the front of the line."
	if aux("stop")==0 and total-gone()>8.:return "They can't see a fire. Send two people to the mark on the road. They light one there."
	return ""
func calls():return [{"p":along(gone()+11.),"h":.7}] if aux("stop")==0 and total-gone()>8. else []
func banner():
	if !Tale.wolves(v).is_empty():return "Wolves behind the last one"
	return "Under attack" if !s().foes.is_empty() else ""
