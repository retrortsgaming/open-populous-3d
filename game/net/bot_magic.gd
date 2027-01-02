extends RefCounted

# The Navigator of a computer tribe: which power, and where. The same reach,
# prices and pauses as for everybody, and she casts from where she stands. What
# is thrown depends on how many stand together, and the power used least often
# comes first (after rival_spells.gd).
const A=preload("res://catalogue.gd")
var g
var w
var b              # bot.gd

func _init(game,owner_ref):
	g=game
	w=g.world
	b=owner_ref

static func fresh()->Dictionary:
	return {"next":.0,"used":{}}

func cast()->float:
	var m=b.s.magic
	var hero=b.tribe.leader
	if g.elapsed<m.next or hero==null or !b.ready(hero) or hero.cast>.0 or b.tribe.casting.id!="" or b.tribe.incantation and b.tribe.incantation.active():return 1.
	# Free casts from a landmark cost no Light, so every level uses them.
	var gifts={}
	if g.worship and g.tick_count>=g.worship.stores.sides[b.row].gap:gifts=g.worship.stores.sides[b.row].gifts
	if b.tribe.mana<14. and gifts.is_empty():return 2.
	# Light that is being saved for the Mage, for half a minute at most.
	if b.saving() and b.tribe.mana<A.ACTIONS.mage.light+14. and gifts.is_empty():return 1.5
	var known=b.foes.filter(func(u):return u.role!="echo" and u.p.distance_squared_to(hero.p)<330.)
	var near=b.troops.filter(func(u):return u.p.distance_squared_to(hero.p)<27.)
	var hurt=null
	var low=.0
	for u in near:
		var gone=u.max-u.hp
		if gone>low:
			low=gone
			hurt=u
	if hurt and low>40. and (known.size()<5 or hurt.hero) and _throw("bloom",hurt.p):return 2.
	for zone in g.rites.zones:
		if zone.id!="miasma" or !g.tribes.is_enemy(b.row,zone.side) or zone.p.distance_squared_to(hero.p)>300.:continue
		if b.troops.filter(func(u):return u.p.distance_squared_to(zone.p)<zone.r*zone.r).size()>=2 and _throw("purify",zone.p):return 2.
	if gifts.has("recall") and b.s.alert and near.size()>=4 and hero.p.distance_to(b.home)>26. and _throw("recall",hero.p):return 2.
	if known.is_empty():return _roof(hero)
	# The thickest crowd.
	var most=0
	var best=null
	var point=Vector2.ZERO
	for u in known:
		var n=0
		var middle=Vector2.ZERO
		for o in known:
			if o.p.distance_squared_to(u.p)<12.:
				n+=1
				middle+=o.p
		if n>most or n==most and u.id<best.id:
			most=n
			best=u
			point=middle/n
	if !gifts.is_empty() and _gift(gifts,near,most,best,point):return 2.
	var list=[]
	var level=b.level.tricks
	var t=g.elapsed
	if most>=2:
		list.append(["tempest",.0,point-hero.p.direction_to(point)*1.76])
		if !best.ward:list.append(["gale",.0,point])
		if level>1 or t>500.:list.append(["skyfire",.5,point])
	elif level>1 and (best.hero or best.role=="mender"):list.append(["skyfire",1.,point])
	if most>=3:
		if !best.clean:list.append(["miasma",.0,point])
		if level>1 and !best.ward:
			list.append(["firestorm",.0,point])
			list.append(["hornets",.5,point])
		if level>2 and best.role in ["guardian","slinger"]:list.append(["trance",.5,best.p])
	if most>=4 and level>2:
		list.append(["caldera",.5,point])
		list.append(["earthquake",.5,point])
	if near.size()>=4 and level>1:
		if hero.rally<=.0:list.append(["rally",.5,hero.p])
		if !hero.ward:list.append(["ward",.5,hero.p])
	if _least(list):return 2.
	return _roof(hero)

# What a landmark gave is kept for a crowd it is good against.
const CROWD={"caldera":3,"tsunami":3,"earthquake":2,"firestorm":2,"tempest":2,"hornets":2,"skyfire":1}
func _gift(gifts:Dictionary,near:Array,most:int,best,point:Vector2)->bool:
	var hero=b.tribe.leader
	var list=[]
	for id in CROWD:
		if !gifts.has(id) or most<CROWD[id]:continue
		# The wave takes our own people with it.
		if id=="tsunami" and near.any(func(u):return u.p.distance_squared_to(point)<36.):continue
		list.append([id,.0,point])
	if gifts.has("osprey") and (best.hero or most>=2):list.append(["osprey",.0,best.p])
	if gifts.has("ward") and near.size()>=3 and most>=2 and !hero.ward:list.append(["ward",.0,hero.p])
	return !list.is_empty() and _least(list)

func _least(list:Array)->bool:
	var used=b.s.magic.used
	list.sort_custom(func(x,y):
		var a=used.get(x[0],0)+x[1]
		var c=used.get(y[0],0)+y[1]
		return a<c or (a==c and x[0]<y[0]))
	for x in list:
		if _throw(x[0],x[2]):return true
	return false

# With a party before the walls: fire for the roof.
func _roof(hero)->float:
	var war=b.s.war
	if war.phase!="assault" or war.gate>=0 or hero.id not in war.ids or b.level.tricks<2:return 2.
	if hero.p.distance_squared_to(war.p)<280.:_least([["skyfire",.0,war.p],["firestorm",.0,war.p]])
	return 2.

func _throw(id:String,p:Vector2)->bool:
	var hero=b.tribe.leader
	if !b.price(id) or p.distance_to(hero.p)>b.tribe.casting.reach(hero.p,id)-.05 or g.reason(p,id)!="":return false
	b.give("invoke",{"a":id,"p":[p.x,p.y]})
	var used=b.s.magic.used
	used[id]=used.get(id,0)+1
	b.s.magic.next=g.elapsed+b.level.cast*(.8+.05*b.dice(9))
	return true
