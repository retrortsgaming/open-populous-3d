extends RefCounted

# Slack Water. Between two tides the sea stops, and for once nobody can
# leave. Both sides stand up on the same ground and the match is settled.
#   call   the song crosses the island. Everyone hears it.
#   lift   the fighters are taken up and set down in two arcs.
#   duel   nobody else moves, no gate counts, no help comes.
#   fall   the water comes back in, then the tide records the result.
const COST=110
const TIDE=8
# The strip above counts the first tide as 1, so this is the number to say.
const FROM=TIDE+1
const CALL=100
const LIFT=150
const LIMIT=6000
const FALL=130
const RING=12.5
const EACH=40
const ALLOWED=["shove","bloom","ward"]
var g
var w
var o
var s={}
var used=[false,false]
var on=false
var folk={}
var lag=.0
var counts=[0,0]

func _init(game,owner_ref):
	g=game
	w=g.world
	o=owner_ref

func why():
	if !g.expedition:return "This spell only works in The Long Tide."
	if !o.vigils.knows("slack"):return "First capture the Song House with your Navigator."
	if used[0]:return "You already used it. Once per match."
	if on:return "The Final Battle is already on."
	if early():return "You can cast it from tide %d."%FROM
	return ""

func early()->bool:return g.tide!=null and g.tide.turns<TIDE

func fighter(u):
	return u.hp>.0 and !u.ship and !u.transport and !u.garrison and !u.reserved_watch and !u.get("mustered",false) and u.role in ["guardian","slinger","mender","mage"] and !u.ragdoll and u.air<=.0 and u.debark<=.0 and u.drown<=.0 and !u.home_phase

# The ground both sides can reach with the most room on it.
func ground():
	var best=null
	var room=-1
	for p in [w.CROWN]+g.GATES:
		var n=0
		for spot in spots(p):n+=1
		if n>room:
			room=n
			best=p
		if room>=EACH*2+20:break
	return best

func spots(p):
	var list=[]
	var scale0=o.vigils.metric(p)
	for y in range(-13,14):
		for x in range(-13,14):
			var d=Vector2(x+.5*absi(y%2),y)*.8
			if d.length_squared()>10.4*10.4:continue
			var q=p+d*scale0
			if !w.passable(q) or w.altitude(q)<.22:continue
			var ok=true
			for pair in w.occupied:
				if pair[0].distance_squared_to(q)<pow(pair[1]+.3,2.):
					ok=false
					break
			if ok:list.append([q,d])
	return list

func begin(side):
	if on or used[side]:return false
	used[side]=true
	var p=ground()
	on=true
	s={"phase":"call","at":g.tick_count,"p":p,"side":side,"ids":[[],[]],"heroes":[0,0],"won":-1,"next":0}
	g.shake.hit("quake",p,.5)
	g.climate.flash=.35
	g.mixbus.spot("tide",p,.8,1.)
	g.mixbus.hero("rift",p,.55)
	g.inform(("Final Battle!" if !side else "Enemies cast Final Battle!")+" Up to %d fighters from each army go to one place."%EACH,4.)
	if !g.casting==null:g.casting.clear(false)
	if g.armed!="":g.cancel_target()
	return true

func _place():
	var p=s.p
	var axis=((g.BASE-g.RED)/o.vigils.metric(p)).normalized()
	if axis.length_squared()<.1:axis=Vector2.LEFT
	var free=spots(p)
	for side in 2:
		var face=axis if !side else -axis
		var team=g.units.filter(func(u):return u.team==side and fighter(u))
		team.sort_custom(func(a,b):
			var x=(0 if a.role=="guardian" else 1)
			var y=(0 if b.role=="guardian" else 1)
			return x<y or (x==y and a.id<b.id))
		team=team.slice(0,EACH)
		var hero=null
		for u in g.units:
			if u.hero and u.team==side and u.hp>.0 and !u.ragdoll and !u.home_phase:hero=u
		var rows=[]
		for cell in free:
			var along=cell[1].dot(face)
			var across=cell[1].dot(face.orthogonal())
			# A shallow arc, bowed back at the ends.
			var front=4.1+.028*across*across
			if along<front-.45 or absf(across)>9.:continue
			rows.append([along-front+.05*absf(across),cell])
		rows.sort_custom(func(a,b):return a[0]<b[0] or (a[0]==b[0] and a[1][0].x+a[1][0].y*300.<b[1][0].x+b[1][0].y*300.))
		for i in team.size():
			var u=team[i]
			if i>=rows.size():break
			s.ids[side].append(u.id)
			_lift(u,rows[i][1][0],4+floori(float(i)*70./maxf(1.,team.size())))
			free.erase(rows[i][1])
		if hero:
			var best=null
			var d=INF
			for cell in free:
				var gap=cell[1].distance_squared_to(face*8.6)
				if gap<d:
					d=gap
					best=cell
			if best!=null:
				s.heroes[side]=hero.id
				_lift(hero,best[0],0)
				free.erase(best)
	_index()

func _lift(u,q,delay):
	if u.vow:o.vigils.drop(u)
	if g.fleet:g.fleet.release(u)
	g.omens.stop(u)
	u.home_goal=q
	u.slack_at=g.tick_count+delay
	u.stun=maxf(u.stun,.4)

func _index():
	folk={}
	if s.is_empty():return
	for side in 2:
		for id in s.ids[side]:folk[id]=side
		if s.heroes[side]:folk[s.heroes[side]]=side

func frozen(u):
	return on and s.phase!="call" and !folk.has(u.id)

func shielded(u):
	return on and u.hero

func stands(u):
	return u!=null and u.hp>.0 and !u.ragdoll and u.drown<=.0 and !u.hero

func tally():
	counts=[0,0]
	var life=[.0,.0]
	for side in 2:
		for id in s.ids[side]:
			var u=g.by_id(id)
			if !stands(u):continue
			# Someone taken by Trance fights for the side that holds them.
			counts[u.team]+=1
			life[u.team]+=u.hp
	return life

func step(dt):
	if !on:return
	lag+=dt*(1. if s.phase!="fall" else 1.-minf(1.,(g.tick_count-s.at)/float(FALL)))
	g.water.lag=lag
	var age=g.tick_count-s.at
	match s.phase:
		"call":
			if age>=CALL:
				s.phase="lift"
				s.at=g.tick_count
				_place()
				g.mixbus.spot("rise",s.p,.9,.3)
		"lift":
			for id in folk:
				var u=g.by_id(id)
				if u and u.get("slack_at",0) and g.tick_count>=u.slack_at:
					u.slack_at=0
					u.home_phase=g.omens.HOME
				elif u and u.home_phase:g.omens.journey(u)
			if age>=LIFT:
				s.phase="duel"
				s.at=g.tick_count
				s.next=g.tick_count
				tally()
				g.mixbus.spot("capture",s.p,.8,.4)
				g.shake.hit("quake",s.p,.8)
				g.inform("Fight! The last side standing wins the match.",3.)
				if !s.side:g.mixbus.tutor("slackbegin")
		"duel":
			var life=tally()
			if counts[0]==0 or counts[1]==0 or age>=LIMIT:
				if counts[0]==0 and counts[1]==0:s.won=s.side
				elif counts[0]==0:s.won=1
				elif counts[1]==0:s.won=0
				else:s.won=0 if life[0]>=life[1] else 1
				s.phase="fall"
				s.at=g.tick_count
				g.mixbus.hero("tsunami",s.p,.7,.2)
				g.shake.hit("tsunami",s.p,.9)
				g.inform("You won the Final Battle!" if !s.won else "You lost the Final Battle.",3.)
				if !s.won:g.mixbus.tutor("slackover")
				return
			if g.tick_count>=s.next:
				s.next=g.tick_count+30
				_press()
		"fall":
			if age>=FALL:
				on=false
				var p=s.p
				g.tide.victory(s.won,p,"You won the Final Battle." if !s.won else "You lost the Final Battle.")

# Nobody waits at the edge. A fighter with nothing to do walks to the
# nearest enemy, and nobody leaves the ring.
func _press():
	var scale0=o.vigils.metric(s.p)
	for id in folk:
		var u=g.by_id(id)
		if u==null or u.hp<=.0 or u.hero or u.ragdoll or u.home_phase:continue
		var off=(u.p-s.p)/scale0
		if off.length()>RING-.6:
			g.order(u,s.p+off.normalized()*8.*scale0)
			continue
		if u.foe or u.cast>.0 or u.delay>.0 or u.index<u.route.size() or u.auto_chase:continue
		var best=null
		var d=INF
		for other in folk:
			var v=g.by_id(other)
			if v==null or v.team==u.team or v.hero or v.hp<=.0 or v.veil:continue
			var gap=v.p.distance_squared_to(u.p)
			if gap<d:
				d=gap
				best=v
		if best:
			var stop=1.4 if u.role=="guardian" else 4.6
			if sqrt(d)>stop:g.order(u,best.p+best.p.direction_to(u.p)*stop*.8)
	_rival()

func _rival():
	var ai=g.tide.rival
	var hero=g.by_id(s.heroes[1])
	if hero==null or hero.cast>.1 or g.elapsed<ai.s.cast_after:return
	var worst=null
	var low=38.
	for id in folk:
		var u=g.by_id(id)
		if u and u.team==1 and !u.hero and u.max-u.hp>low:
			low=u.max-u.hp
			worst=u
	if worst==null:return
	ai.hero=hero
	if ai.cast("bloom",worst.p):return
	ai.cast("ward",worst.p)

# The rival sings only when it is losing the match and thinks it can win
# the fight. It counts people it has seen, not people it has not.
func consider(ai):
	if on or used[1] or !o.vigils.knows("slack",1) or g.tide.turns<TIDE or g.tide.score[0]-g.tide.score[1]<3:return false
	if ai.s.light<COST or !ai.hero or ai.hero.ship:return false
	var mine=.0
	var n=0
	for u in g.units:
		if u.team==1 and fighter(u):
			mine+=u.hp
			n+=1
	if n<14:return false
	var theirs=.0
	for u in ai.observed:
		if fighter(u):theirs+=u.hp
	theirs=maxf(theirs,42.*maxi(6,ai.s.surveillance.size()))
	if mine<1.35*theirs:return false
	ai.s.light-=COST
	ai.chant("tsunami",ai.hero.p)
	return begin(1)

func pack():
	if !on and !used[0] and !used[1] and lag<=.0:return {}
	return {"rev":1,"s":s.duplicate(true) if on else {},"used":used.duplicate(),"lag":lag}

static func valid(d,ids,tick):
	if !(d is Dictionary):return false
	if d.is_empty():return true
	const F=preload("res://save_omens.gd")
	if d.get("rev")!=1 or !(d.get("used") is Array) or d.used.size()!=2 or typeof(d.used[0])!=TYPE_BOOL or typeof(d.used[1])!=TYPE_BOOL:return false
	if !F.real_number(d.get("lag")) or d.lag<.0 or !(d.get("s") is Dictionary):return false
	if d.s.is_empty():return true
	var r=d.s
	if r.get("phase") not in ["call","lift","duel","fall"] or !F.integer(r.get("at"),0,tick) or !F.point(r.get("p")) or !F.integer(r.get("side"),0,1):return false
	if !F.integer(r.get("won"),-1,1) or !F.integer(r.get("next"),0,tick+4000):return false
	for key in ["ids","heroes"]:
		if !(r.get(key) is Array) or r[key].size()!=2:return false
	for side in 2:
		if !F.integer(r.heroes[side],0,1000000000) or !F.references(r.ids[side]) or r.ids[side].size()>EACH:return false
	for id in ids:
		if !F.integer(ids[id].get("slack_at",0),0,tick+4000):return false
	return true

func restore(d):
	s={}
	on=false
	used=[false,false]
	lag=.0
	folk={}
	if !d.is_empty():
		used=d.used.duplicate()
		lag=float(d.lag)
		if !d.s.is_empty():
			s=d.s.duplicate(true)
			on=true
			_index()
			tally()
	if g.water:g.water.lag=lag
