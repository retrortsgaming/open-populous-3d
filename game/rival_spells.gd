extends RefCounted

# The rest of the rival Navigator's book in the Long Tide. The same prices,
# ranges, recharge times and rules of place as for the player. The heavy
# strikes land a second after her gesture, so that people can still scatter.
const WAIT=1.05
const HEAVY=["skyfire","firestorm","earthquake"]
var g
var w
var o

func _init(game,owner_ref):
	g=game
	w=g.world
	o=owner_ref

func step():
	var row=o.s.bolt
	if row.is_empty() or g.elapsed<row.at:return
	o.s.bolt={}
	_land(row.id,row.p,row.from)

func throw(id,p)->bool:
	if id not in HEAVY:return o.cast(id,p)
	if !o.s.bolt.is_empty() or !o.price(id) or p.distance_to(o.hero.p)>g.casting.reach(o.hero.p,id):return false
	if id=="earthquake" and g.keepout.why(id,p,1)!="":return false
	o.pay(id)
	o.chant(id,p)
	o.s.bolt={"id":id,"p":p,"from":o.hero.p,"at":g.elapsed+WAIT}
	return true

func _land(id,p,from):
	var r=g.A.ACTIONS[id].radius
	if g.distance_gain(p)>.35:g.inform("Enemies cast   /   "+g.A.ACTIONS[id].title,1.5)
	match id:
		"firestorm":
			g.climate.firestorm(p,1)
			g.mixbus.spot("meteor",p,.7,.2)
		"skyfire":
			if !g.climate.strike(p):g.fx.thunder(p)
			g.climate.thunderlight(p)
			g.aftermath.mark(p,"lightning",1.82,p-from)
			g.shake.hit("skyfire",p)
			g.bodies.blast(p,1.48,54.,Vector2.ZERO,1,false,true,null,"skyfire")
			g.mixbus.spot("storm",p,.75,.2)
			for u in g.units.duplicate():
				if u.ship or u.team or u.hp<=.0:continue
				var at=g.bodies.target_point(u)
				if at.distance_to(p)>=r:continue
				u.stun=1.6
				g.bodies.burst(u,p,4.35,1.16,.71,"skyfire")
				g.hurt(u,56.,false,(at-p).normalized(),"shock")
		"earthquake":
			if g.keepout.why(id,p,1)!="":return
			var tear=w.fracture(p,(p-from).angle())
			w.fault_glow=1.
			g.fx.kit.cast(id,p,tear,1)
			g.shake.hit("quake",p,1.,p-from)
			g.mixbus.spot("quake",p,.75,.2)
			var axis=Vector2.from_angle((p-from).angle()+PI*.5)
			var shaken={}
			for j in range(-4,5):
				var q=p+axis*j
				g.bodies.blast(q,1.29,78.,axis.orthogonal()*1.35,1,false,true,shaken,"quake")
				if w.altitude(q)>=.12:g.add_flight({"kind":"fissure","q":q,"age":-.19-abs(j)*.16,"duration":.0})
			for u in g.units.duplicate():
				if u.ship or u.team or u.hp<=.0:continue
				var at=g.bodies.target_point(u)
				if at.distance_to(p)>=r or absf((at-p).dot(axis.orthogonal()))>=2.1:continue
				u.stun=3.6
				g.bodies.burst(u,p,2.52,1.16,.75,"quake")
				g.hurt(u,38.,false,axis.orthogonal(),"quake")

# What makes sense now, the power used least often first. A crowd decides
# what is worth its price, so one stray person is never met with a caldera.
func choose(known,density,best,point,near)->bool:
	var t=g.elapsed
	var hero=o.hero
	var list=[]
	if density>=2:
		list.append(["tempest",.0,point-hero.p.direction_to(point)*1.76])
		if !best.ward:list.append(["gale",.0,point])
		if t>330.:list.append(["skyfire",.5,point])
	elif known.size() and (best.hero or best.role=="mender") and t>400.:list.append(["skyfire",1.,point])
	if density>=3:
		if !best.clean:list.append(["miasma",.0,point])
		if t>600. and !best.ward:list.append(["firestorm",.0,point])
		if t>420. and !best.ward:list.append(["hornets",.5,point])
	if density>=4 and t>560.:
		list.append(["caldera",.5,point])
		list.append(["earthquake",.5,point])
	if near>=3 and !known.is_empty():
		if !hero.rally:list.append(["rally",.5,hero.p])
		if !hero.ward:list.append(["ward",.5,hero.p])
		if t>300. and known.size()>=3:list.append(["echo",1.,hero.p.move_toward(point,hero.p.distance_to(point)*.55)])
	var order=[]
	for row in list:order.append([o.s.casts.get(row[0],0)+row[1],row])
	order.sort_custom(func(a,b):return a[0]<b[0] or (a[0]==b[0] and a[1][0]<b[1][0]))
	for item in order:
		if throw(item[1][0],item[1][2]):return true
	return false

# With a war party: mist for the last stretch, then fire for the roof.
func escort()->bool:
	var war=o.s.war
	if o.hero==null or o.hero.id not in war.ids:return false
	if war.phase=="march" and war.parties%4==0 and !o.hero.veil:
		var close=o.troops.filter(func(u):return u.id in war.ids and u.p.distance_squared_to(o.hero.p)<20.).size()
		if close>=3 and o.hero.p.distance_squared_to(war.form)<120. and throw("veil",o.hero.p):return true
	if war.phase!="assault" or war.gate>=0 or g.elapsed<600.:return false
	var ids=["skyfire","firestorm"] if o.s.motor%2 else ["firestorm","skyfire"]
	for id in ids:
		if throw(id,war.p):return true
	return false
