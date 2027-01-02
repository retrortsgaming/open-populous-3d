extends RefCounted

# What the rival does with the stones. It reads the same public rows as the
# player's map: which stones stand, who is praying, what they hold. It never
# reads hidden people or the player's orders.
const GIVE_UP=90.
var g
var o
var s=fresh()

func _init(game,owner_ref):
	g=game
	o=owner_ref

static func fresh():
	return {"stone":0,"until":.0,"next":150.,"party":0,"spent":0,"heard":0}

func pack():
	return {} if s==fresh() else s.duplicate(true)

static func valid(d):
	if !(d is Dictionary):return false
	if d.is_empty():return true
	const F=preload("res://save_omens.gd")
	return d.size()==6 and F.integer(d.get("heard"),0,1000) and F.integer(d.get("stone"),0,100000) and F.real_number(d.get("until")) and F.real_number(d.get("next")) and F.integer(d.get("party"),0,64) and F.integer(d.get("spent"),0,100000)

func restore(d):
	s=fresh()
	s.merge(d.duplicate(true),true)

func _want(row,hero):
	if !o.vigils.usable(row):return INF
	if row.kind in ["needle","raven"]:return INF
	if row.kind=="song" and (hero==null or o.vigils.knows(row.teach,1)):return INF
	if row.kind=="tide":
		var id=o.stores.RIVAL.get(row.gift,row.gift)
		if o.stores.gifts(id,1)>=o.stores.GIFT_LIMIT:return INF
	var d=row.p.distance_to(g.RED)
	# A half-filled stone, whoever filled it, is worth hurrying to.
	d-=14.*row.progress/row.ticks
	if row.kind=="weather":d+=9.
	if row.kind=="song":d+=6.
	return d

func _start(row,pool,need,guards,hero):
	var near=pool.filter(func(u):return u.role!="hand" and u.cast<=.0 and u.delay<=.0 and (row.kind=="song" and u==hero or !u.hero))
	if row.kind=="song" and hero not in near:return 0
	near.sort_custom(func(a,b):
		var x=a.p.distance_squared_to(row.p)-(1e6 if a.hero else .0)
		var y=b.p.distance_squared_to(row.p)-(1e6 if b.hero else .0)
		return x<y or (x==y and a.id<b.id))
	near=near.slice(0,need+guards)
	if near.size()<need:return 0
	if o.vigils.at_stone(row.id).is_empty():row.face=o.vigils.front(row,near[0].p)
	var taken=[]
	for u in o.vigils.at_stone(row.id):taken.append(u.vow_p)
	var spots=o.vigils.seats(row,row.p+Vector2.from_angle(row.face)*3.,near.size(),taken)
	var sent=0
	for i in mini(near.size(),spots.size()):
		var u=near[i]
		g.combat.unpin(u)
		if !o.vigils.assign(u,row,spots[i],i<need):continue
		u.raid_role="kneel"
		u.raid=false
		u.destination=row.p
		pool.erase(u)
		sent+=1
	return sent

# Called once per order cycle, before the rest of the army is posted.
# Wardens stay with their prisoners. Two people rest at a lodge while there
# is a bed for a child. The kneeling party is chosen last.
func reserve(ai,pool):
	var pens={}
	for row in o.cells.rows:
		if row.open<0 and row.holder==1:
			for id in row.guards:pens[id]=row
	for u in pool.duplicate():
		if u.raid_role!="jailer":continue
		var row=pens.get(u.id)
		if row==null:
			u.raid_role=""
			continue
		pool.erase(u)
		if !u.foe and !u.auto_chase and u.index>=u.route.size():
			if u.p.distance_to(row.p)>4.2:g.order(u,u.anchor)
			elif g.stage_index<0 and g.elapsed>=u.get("roam_again",.0):
				# They walk up and down before the gate of the prison.
				u.roam_again=g.elapsed+9.+float(u.id%4)
				var q=g.world.nearest(row.p+(u.anchor-row.p).rotated((.42 if u.id%2 else -.42)*(int(g.elapsed/10.)%3-1)),2)
				if q!=null and q.distance_to(row.p)<4.:g.order(u,q)
	if ai.s.alert:return
	# The stones of the campaign belong to its people. Red never prays there.
	if g.stage_index<0:party(ai,pool)
	if o.Rules.on("cradle"):_rest(ai,pool)
	if g.stage_index<0:_listen()

# The Song House stands on an island. A rival party that holds the ground
# around it long enough carries the song home to its Navigator.
func _listen():
	for row in o.vigils.stones:
		if row.kind!="song" or row.state!="open" or row.teach=="" or o.vigils.knows(row.teach,1):continue
		var n=0
		for u in g.units:
			if u.hp<=.0 or u.ship or u.p.distance_squared_to(row.p)>81.:continue
			if !u.team:return
			n+=1
		if n==0:continue
		s.heard+=1
		if s.heard<8:continue
		o.vigils.learned[1].append(row.teach)
		if row.teach in o.vigils.learned[0]:row.state="spent"
		g.inform("Enemies captured the Song House. "+o.vigils.theirs(row.teach,g.A.ACTIONS[row.teach].title),5.)

func _rest(ai,pool):
	var mine=pool.filter(func(u):return u.raid_role=="rest")
	var want=2 if pool.size()>=7 and o.cradle.room(1)>0 and !ai.march_due(pool) else 0
	for u in mine:
		if want>0:
			want-=1
			pool.erase(u)
		else:u.raid_role=""
	if want<2 or !mine.is_empty():return
	for s in o.cradle.lodges():
		if !s.team:continue
		var idle=pool.filter(func(u):return !u.hero and u.raid_role in ["guard","patrol",""] and u.cast<=.0 and u.p.distance_to(s.p)<14.)
		if idle.size()<2:return
		for i in 2:
			var u=idle[i]
			g.combat.unpin(u)
			var q=g.world.nearest(s.p+s.p.direction_to(g.RED).rotated(-.5+i)*(s.r+.7),3)
			if q==null or !g.order(u,q):continue
			u.raid_role="rest"
			u.destination=s.p
			u.anchor=u.goal
			pool.erase(u)
		return

func party(ai,pool):
	var mine=[]
	for u in pool.duplicate():
		if u.raid_role=="kneel" and u.vow:
			mine.append(u)
			pool.erase(u)
	var row=o.vigils.by_id(s.stone) if s.stone else null
	if row!=null:
		# People who have hardly begun get up again when the army is due to march.
		# A stone that raises a road is part of the march.
		var called=ai.march_due(pool) and row.progress<.6*row.ticks and !(row.kind=="weather" and row.effect=="road" and !ai.s.crossing)
		if o.vigils.usable(row) and mine.size()>=1 and g.elapsed<s.until and !called:return
		s.stone=0
		s.next=g.elapsed+(26. if g.elapsed<s.until else 55.)
	for u in mine:
		o.vigils.drop(u)
		u.raid_role=""
		pool.append(u)
	if g.elapsed<s.next or pool.size()<5 or ai.march_due(pool):return
	s.next=g.elapsed+17.
	var best=null
	var value=INF
	for stone in o.vigils.stones:
		var d=_want(stone,ai.hero if ai.hero in pool else null)
		if d<value and g.world.reachable(g.RED,stone.p):
			value=d
			best=stone
	if best==null:return
	# Never send so many that the hearth and the marked gate stand empty.
	if pool.size()<best.need+3:return
	var guards=clampi(pool.size()-best.need-3,0,2)
	var sent=_start(best,pool,best.need,guards,ai.hero)
	if sent<best.need:return
	s.stone=best.id
	s.party=sent
	s.until=g.elapsed+GIVE_UP
	ai.trace("Vigil %s with %d"%[best.kind,sent])

# In the quick game red has no planner. Every second raid sends four people
# past the stone first. If they finish, the fire they are given falls on the
# nearest blue crowd, and the four rejoin the raid.
func raiders():
	if g.expedition or g.stage_index>=0 or o.vigils.stones.is_empty():return
	var row=o.vigils.stones[0]
	var mine=g.units.filter(func(u):return u.team==1 and u.get("raid_role","")=="kneel")
	if !mine.is_empty():
		if row.state=="open" and g.elapsed<s.until:return
		for u in mine:
			o.vigils.drop(u)
			u.raid_role=""
			u.raid=true
		s.stone=0
		return
	if row.state!="open" or g.wave<2 or g.wave%2 or s.party==g.wave or !g.world.reachable(g.RED,row.p):return
	var pool=g.units.filter(func(u):return u.team==1 and u.raid and !u.panic and !u.foe and !u.ship and u.air<=.0 and u.stun<=.0)
	if pool.size()<5:return
	if _start(row,pool,row.need,0,null)<row.need:return
	s.party=g.wave
	s.stone=row.id
	s.until=g.elapsed+GIVE_UP

func answered(row):
	if g.expedition or row.kind!="tide":return false
	var best=g.BASE
	var most=0
	for u in g.units:
		if u.team or u.ship or u.p.distance_to(g.BASE)<7.:continue
		var n=0
		for other in g.units:
			if !other.team and !other.ship and other.p.distance_squared_to(u.p)<12.:n+=1
		if n>most:
			most=n
			best=u.p
	if !most:best=g.gates[0].p if g.gates[0].own==1 else g.gates[1].p
	o.vigils.jobs.append({"kind":"embers","p":row.p,"to":best,"side":1,"age":-160,"n":0})
	g.inform("Enemies cast a free Firestorm. Run apart!",5.)
	return true

# --- battle -----------------------------------------------------------------

func any()->bool:
	return g.tick_count>=o.stores.sides[1].gap and !o.stores.sides[1].gifts.is_empty()

func spend(ai,known,density,best,point):
	if !any():return false
	var gifts=o.stores.sides[1].gifts
	if gifts.has("tsunami") and density>=3 and ai.safe_wave(point,known) and ai.cast("tsunami",point):return _count()
	if density<3 and !(density>=2 and ai.s.alert):return false
	if gifts.has("caldera") and density>=4 and ai.cast("caldera",point):return _count()
	if gifts.has("firestorm") and !best.ward:
		if point.distance_to(ai.hero.p)>g.casting.reach(ai.hero.p,"firestorm"):return false
		o.stores.take(1,"firestorm")
		ai.chant("firestorm",point)
		g.climate.firestorm(point,1)
		return _count()
	for id in ["tempest","gale","miasma"]:
		if gifts.has(id) and ai.cast(id,point):return _count()
	return false

func _count():
	s.spent+=1
	return true
