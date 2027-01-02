extends RefCounted

# A column is a marching order, not a second combat simulation. Every member
# has a bed back on their own island, a body, a normal weapon and a way home.
# Nameplate colours distinguish allied houses without adding a third team to
# the damage, healing, Trance or capture rules.
const HZ=40
const BANNER=[0,2,1,3] # blue, green, red and gold in map order
const GROUND=["guardian","slinger"]
const MAX_ACTORS=1024
const BATTLE_BUDGET=352
const NORTH=Vector2(0,-4)
const SOUTH=Vector2(0,4)
const ROAD=Vector2(-4,0)
const GATE=Vector2(4,0)
const FIELDS=["wave","opened","released","cursor","peak","serial","last_help","next_spell","routed","aid","engaged","contact"]
const ORDERS=["army","group","post","goal","blocked","manual","home","fought"]
var g
var w
var chapter
var owner_ref

func _init(mission):
	owner_ref=weakref(mission)
	g=mission.g
	w=g.world
	chapter=mission.index

func _row():
	return owner_ref.get_ref().state.get("front",{})

func _clock():
	return owner_ref.get_ref().state.clock

func _ensure():
	var state=owner_ref.get_ref().state
	if !state.has("front"):state.front={}
	var row=state.front
	if row.is_empty():
		for key in FIELDS:row[key]=0
		row.done=false
		row.orders={}
		row.pack=[0,0,0,0]
	return row

# The normal mission snapshot owns this dictionary. Unit handles, routes,
# weapon counters and material resources never leak into the front record.
static func valid(row,id):
	if !(row is Dictionary) or !(id is int) or id<0 or id>9:return false
	if row.is_empty():return true
	if row.size()!=FIELDS.size()+3+int(row.has("secure"))+int(row.has("counter")):return false
	for key in FIELDS:
		if !(row.get(key) is int) or row[key]<0 or row[key]>100000000:return false
	if !(row.get("done") is bool) or row.wave>3 or (id<8 and row.wave>0):return false
	if row.done and row.wave!=3:return false
	if row.has("secure") and (row.wave!=3 or !(row.secure is int) or row.secure<0 or row.secure>14*HZ):return false
	if row.has("counter"):
		if row.wave!=3 or !(row.counter is Vector2) or !row.counter.is_finite() or row.counter.length_squared()>64.:return false
	if row.released>(4 if id==9 else 3) or row.peak>MAX_ACTORS or row.contact>row.peak:return false
	if !row.wave and (row.opened or row.released or row.peak or row.engaged):return false
	if row.done and row.released!=(4 if id==9 else 3):return false
	if !(row.get("pack") is Array) or row.pack.size()!=4:return false
	for size0 in row.pack:
		if !(size0 is int) or size0<0 or size0>96:return false
		if (!row.wave or row.done) and size0:return false
	if row.cursor>row.pack.max()*4:return false
	if !(row.get("orders") is Dictionary) or row.orders.size()>MAX_ACTORS:return false
	for uid in row.orders:
		if !(uid is int) or uid<1 or uid>100000000:return false
		var order=row.orders[uid]
		if !(order is Dictionary) or order.size()!=ORDERS.size():return false
		for field in ["army","group","blocked"]:
			if !(order.get(field) is int):return false
		if order.army< -1 or order.army>3 or order.group<0 or order.group>row.serial:return false
		if (order.army<0)!=(order.group>0) or (order.army>=0 and (!row.wave or row.done)):return false
		if order.blocked<0 or order.blocked>100000000:return false
		for field in ["post","goal"]:
			var p=order.get(field)
			if !(p is Vector2) or !p.is_finite() or absf(p.x)>128. or absf(p.y)>64.:return false
		for field in ["manual","home","fought"]:
			if !(order.get(field) is bool):return false
	return true

func restore():
	var row=_row()
	if !valid(row,chapter):return false
	for u in g.units:
		if u.has("front") and !u.trance and u.front in [0,1,2,3]:
			g.combat.front(u,BANNER[u.front])
	return true

func wave():
	return _row().get("wave",0)

func active():
	return wave()>0 and !won()

func won():
	return _row().get("done",false)

func raid_count():
	return _row().get("serial",0)

func peak():
	return _row().get("peak",0)

func engaged():
	return _row().get("engaged",0)

func _foe(uid):
	var u=g.by_id(uid)
	return u and u.hp>0. and u.get("home_team",u.team)==1

func surviving(ids):
	var orders=_row().get("orders",{})
	var live=[]
	for uid in ids:
		if orders.has(uid) and _foe(uid):live.append(uid)
	return live

func living_foes():
	var count=0
	for uid in _row().get("orders",{}):
		if _foe(uid):count+=1
	return count

func target():
	var n=wave()
	if n==0 or won():return w.CROWN
	var offset=[NORTH,SOUTH,ROAD][n-1] if chapter==8 else [SOUTH,NORTH,GATE][n-1]
	var post=w.CROWN+_row().get("counter",offset)
	if w.passable(post):return post
	var bank=w.nearest(post,8)
	return w.CROWN if bank==null else bank

# The last sector is won by holding Crown for so long. When it has gone on for
# LONG, being there and not being outnumbered is enough, and after LAST being there is.
const SECURE=14
const LONG=130
const LAST=180
func status():
	if won():return "Crown is safe"
	var n=wave()
	if n==0:return ""
	if n==3 and !_led():return "Navigator to Crown"
	if n==3 and _row().get("secure",0)>0:return "Holding Crown %d of %d s"%[mini(SECURE,_row().secure/HZ),SECURE]
	if _row().has("counter"):return "Attack at the marker"
	var names=["North ridge","South pass","West road"] if chapter==8 else ["South pass","North ridge","East gate"]
	return "%s   %d/3"%[names[n-1],n]

func _led(radius=9.):
	# A contingent sent by the player can lead the relief if the
	# Navigator has fallen. Visiting allies cannot win on their own.
	var regulars=0
	for u in g.units:
		if u.team or u.get("mustered",false) or u.trance or u.ship or u.garrison or u.hp<=.0 or u.drown>.0:continue
		if u.home_phase or u.debark>.0 or u.air>.0 or u.p.distance_squared_to(w.CROWN)>radius*radius:continue
		if u.hero:return true
		if u.role in GROUND:
			regulars+=1
			if regulars>=6:return true
	return false

func _dispatch(row,u,post,army,group,home):
	var job={"army":army,"group":group,"post":post,"goal":u.p,"blocked":0,
		"manual":false,"home":home,"fought":false}
	row.orders[u.id]=job
	if u.team:
		u.raid=true
		u.raid_role="attack"
		u.destination=post
	_march(job,u)

func _march(job,u):
	if !g.combat.usable(u) or u.transport or u.stun>.0 or u.trance:return
	if u.pin or u.foe or u.auto_chase or u.delay>.0 or u.cast>.0:return
	var spot=w.nearest(job.post,6)
	if spot!=null and ((u.index>=u.route.size() and u.p.distance_squared_to(spot)<.56) or g.order(u,spot)):
		job.goal=spot
		u.anchor=spot
		job.blocked=0
		return
	if !job.blocked and w.edits.is_empty():job.blocked=maxi(1,_clock())

# Small contingents can be used on any island without starting the siege.
# An objective follows only its own group, so another battle elsewhere
# can neither stall that objective nor accidentally complete it.
# by, at, least: how they come (arrivals_gate.gd). "" from the land, "sea" in
# their boats, "lie" the same but they wait off the beach, "swap" out of the
# painted boat that has just touched the sand at `at`.
var eta=0.       # seconds until the last band sets foot on land
func raid(origin,aim,count,target_home=false,by="",at=null,least=1):
	var row=_ensure()
	var ids=[]
	var size0=clampi(count,0,mini(96,maxi(0,MAX_ACTORS-g.units.size())))
	if size0<=0:return ids
	eta=0.
	var plan=g.porter.arrange(origin,aim,size0,by,at,least)
	if plan.how=="none":return ids
	row.serial+=1
	origin=plan.p
	var angle=origin.angle_to_point(aim)
	for j in size0:
		var offset=Vector2.from_angle(angle+2.399963*j)
		var point=origin+offset*(.54*sqrt(float(j)))
		var p=w.nearest(point,6)
		if p==null:p=w.nearest(origin,6)
		if plan.how=="stay":p=plan.spots[mini(j,plan.spots.size()-1)]
		if p==null:continue
		var role="guardian"
		if j%4==2:role="slinger"
		if chapter>=5 and size0>=8 and j%12==7:role="mender"
		var u=g.spawn(p,1,false,role)
		if !u:continue
		var post=aim+offset*(1.16 if role=="guardian" else 2.15)
		if !w.passable(post):post=aim
		_dispatch(row,u,post,-1,row.serial,target_home)
		g.porter.settle(plan,j,u,row.serial)
		ids.append(u.id)
	eta=g.porter.off(plan)
	return ids

func start():
	if chapter not in [8,9] or wave()>0:return false
	var row=_ensure()
	row.next_spell=_clock()+13*HZ
	_open(row,1)
	return true

func _open(row,n):
	row.wave=n
	row.opened=_clock()
	row.released=0
	row.last_help=row.opened
	# Survivors change fronts on foot. A selection that already received
	# a player order stays assigned to the player's chosen destination.
	for uid in row.orders:
		var job=row.orders[uid]
		if job.army<0 or job.manual:continue
		var u=g.by_id(uid)
		if u and u.hp>.0:
			job.post=_post(job.army,uid,u.role,0)

func _post(army,j,role,phase):
	var side=-1. if army<2 else 1.
	var lane=1. if army in [0,3] else -1.
	var rear=-.86 if role=="guardian" else (2.13 if role=="mender" else 3.27)
	# The two wings converge on the first arrival. Later, an outer file
	# wheels in behind the opposing archers while the vanguard engages.
	var spread=1.82 if phase==0 else .9
	var depth=rear+float(floori(j/9.)%4)*.54
	if phase>0 and (j%3 or wave()==2):
		spread=3.23
		depth-=1.52
	var spot=target()+Vector2(side*depth,lane*spread+((j%9)-4)*.574)
	return spot if w.passable(spot) else target()

func _force(row,counts):
	# Count the existing village and every survivor. If the player brought
	# a full army, reduce all houses in proportion instead of dropping
	# whichever flank happens to be last in the save format.
	var slots=maxi(0,BATTLE_BUDGET-g.units.size())
	var total=counts[0]+counts[1]+counts[2]+counts[3]
	var fraction=minf(1.,float(slots)/maxi(1,total))
	for i in 4:
		row.pack[i]=clampi(floori(counts[i]*fraction),0,96)
	row.cursor=0

func _column(row,counts):
	# A fresh main line is joined by every survivor, rather than stacking
	# a full second army on top of a flank the player kept alive.
	var battalions=[
		[65,65,71,71],
		[53,47,56,66] if chapter==8 else [48,57,70,53],
		[63,60,74,72] if chapter==8 else [66,65,82,81]
	]
	var pulse=row.released
	var n=row.wave
	var quota=[0,0,0,0]
	if pulse==0:
		for i in 4:quota[i]=maxi(0,battalions[n-1][i]-counts[i])
	else:
		var south=(n==2)==(chapter==8)
		if pulse==2:south=!south
		var attacker=3 if south else 2
		var wing=0 if south else 1
		var weight=6 if chapter==9 else 0
		quota[attacker]=24+2*n+weight
		quota[wing]=clampi(18+n+weight+counts[attacker]-counts[wing],8,34)
		# A second thrust up the road cuts across the previous one.
		if pulse==3 or (n==3 and pulse==2):
			quota[5-attacker]=19+weight
			quota[1-wing]=15+weight
		# Never send a fresh file into an already overcrowded sector.
		for i in 4:quota[i]=mini(quota[i],maxi(0,88-counts[i]))
	_force(row,quota)
	row.released+=1

func _deploy(row):
	# Interleave the four houses. Only one new model and one path query
	# are needed per tick, including the first arrival after loading.
	while row.cursor<row.pack.max()*4:
		var army=row.cursor%4
		var j=row.cursor>>2
		row.cursor+=1
		if j>=row.pack[army]:continue
		var starts=w.profile.get("fronts",[])
		var origin=starts[army] if starts.size()==4 else [g.BASE,g.BASE,g.RED,g.RED][army]
		# They form up where nobody is looking. While the whole land lies in the
		# picture they wait a moment, and then they come out of the houses.
		var form=g.porter.muster(army,origin,w.CROWN)
		var late=false
		if form==null:
			var since=g.porter.starved.get(army,-1)
			if since<0:
				g.porter.starved[army]=g.tick_count
				since=g.tick_count
			if g.tick_count-since<6*HZ:
				row.cursor-=1
				return
			late=true
		else:origin=form
		var line=origin.direction_to(w.CROWN)
		var rank0=floori((row.pack[army]-1)/9.)
		var point=origin+line*(.72*(rank0*.5-floori(j/9.)))+line.orthogonal()*(.72*((j%9)-4))
		var p=w.nearest(point,5)
		if p==null:p=w.nearest(origin)
		if p==null or g.units.size()>=BATTLE_BUDGET:continue
		var role="guardian"
		if j%14==11:role="mender"
		elif j%5==3 or j*6>=row.pack[army]*5:role="slinger"
		var side=1 if army>=2 else 0
		var u=g.spawn(p,side,false,role)
		if !u:continue
		u.front=army
		if !side:
			u.mustered=true
			g.player_count-=1
		g.combat.front(u,BANNER[army])
		_dispatch(row,u,_post(army,j,role,row.released-1),army,0,false)
		if late:g.porter.column_door(army,u)
		else:g.porter.note(u.id,"walk",u.p)
		return
	row.pack=[0,0,0,0]
	row.cursor=0

# Ordinary movement and Halt are taken at the instant a player's
# order succeeds. An automatic pursuit may end at a different anchor,
# so a changed destination alone is never proof of a player's order.
func player_order(u):
	if u.team or u.trance or u.ship or u.garrison or u.home_phase or !u.get("mustered",false):return
	var job=_row().get("orders",{}).get(u.id)
	if job and job.army in [0,1]:job.manual=true

func _yielded(u):
	if u.team:return false
	if u.pin or u.garrison or u.reserved_watch or u.ship or u.transport or u.home_phase:return true
	return (u.order and !u.panic) or !u.get("chain",{}).is_empty()

func _retire(row,uid):
	var u=g.by_id(uid)
	var group=row.orders.get(uid,{}).get("group",0)
	row.orders.erase(uid)
	if !u or !u.team or u.hp<=.0 or u.trance:return
	row.routed+=1
	u.raid=false
	u.raid_role="guard"
	u.destination=g.RED
	if !g.combat.usable(u) or u.transport:return
	g.combat.unpin(u)
	# The defeated rear guard retreats to the enemy village. It can
	# still be intercepted or encountered during the next assault.
	if w.reachable(u.p,g.RED):g.order(u,g.RED,true)
	else:g.porter.fetch(u,group)

func _restore_gold(u):
	if u.get("front",-1)!=3 or u.trance or !u.team:return
	var cloth="crewguard3" if u.ship else "guard3"
	if u.body.material_override!=g.mats.get(cloth):g.combat.front(u,3)

func _orders(row,now):
	# Each soldier receives an occasional independent route check.
	# Stagger them to avoid a whole-army pathfinding spike.
	var slice=(now>>2)%8
	for uid in row.orders.keys():
		if (uid&7)!=slice:continue
		var job=row.orders[uid]
		var u=g.by_id(uid)
		var expected=0 if job.army in [0,1] else 1
		if !u or u.hp<=.0 or u.get("home_team",u.team)!=expected or (job.army>=0 and !u.has("front")):
			row.orders.erase(uid)
			continue
		if u.trance:continue
		if job.army==3:_restore_gold(u)
		if job.manual:continue
		if _yielded(u):
			job.manual=true
			continue
		var shifted=job.army>=0 and job.goal.distance_squared_to(job.post)>16.
		if u.foe or u.pin or u.auto_chase or u.delay>.0 or u.cast>.0 or (u.index<u.route.size() and !shifted):
			job.blocked=0
			continue
		if !g.combat.usable(u) or u.transport or u.stun>.0:continue
		# With the last file through, idle bowmen close the gap. If the
		# front ranks have fallen, neither back line can wait forever
		# just outside the other one's reach.
		if job.army>=0 and u.role=="slinger" and row.released==(4 if chapter==9 else 3) and row.pack.max()==0:
			var advance=target()+Vector2(1.37 if expected else -1.37,((uid%9)-4)*.48)
			if w.passable(advance):job.post=advance
		if job.home and u.role in GROUND and u.p.distance_squared_to(g.BASE)<81.:
			var hearth=g.village.nearby(g.BASE,0,.01)
			if hearth and g.combat.lock(u,"site",hearth.id):continue
		if job.blocked and now-job.blocked>=30*HZ and w.edits.is_empty() and !w.reachable(u.p,job.post):
			_retire(row,uid)
			continue
		if shifted or u.p.distance_squared_to(job.post)>2.25:_march(job,u)

func _withdraw_medics(row):
	# A support party cannot storm a gate after all its escorts are gone.
	# Bring it back alive, without crediting the player with extra kills.
	var guards={}
	var medics={}
	for uid in row.orders:
		var job=row.orders[uid]
		if job.army>=0:continue
		var u=g.by_id(uid)
		if !u or !u.get("home_team",u.team):continue
		if u.role=="mender":medics[uid]=job.group
		else:guards[job.group]=true
	for uid in medics:
		if !guards.has(medics[uid]):_retire(row,uid)

func _magic(row,now):
	# A rival Navigator must make the trip, survive, see an opponent,
	# and pay for a spell. Nothing is cast from an invisible wave timer.
	if now<row.next_spell:return
	row.next_spell=now+2*HZ
	var rival=g.tide.rival
	var hero=g.by_id(rival.s.hero)
	if !hero or !rival.ready(hero) or hero.delay>.0 or hero.cast>.0:return
	rival.hero=hero
	var center=target()
	if hero.p.distance_squared_to(center)>206.:
		if hero.index>=hero.route.size() and !hero.auto_chase and !hero.foe:
			var bank=w.nearest(center+Vector2(9.,0),7)
			if bank!=null:g.order(hero,bank)
		return
	if rival.s.cast_after>g.elapsed:return
	var hurt=null
	var loss=42.
	var enemy=null
	var close0=361.
	for u in g.units:
		if u.hp<=.0 or u.ship or u.garrison or u.debark>.0 or u.drown>.0 or u.veil:continue
		var distance=u.p.distance_squared_to(hero.p)
		if u.team:
			if distance<225. and u.max-u.hp>loss:
				hurt=u
				loss=u.max-u.hp
		elif u.role!="echo" and distance<close0:
			enemy=u
			close0=distance
	if !enemy:return
	var density=0
	for u in g.units:
		if !u.team and !u.ship and !u.garrison and !u.veil and u.hp>.0 and u.p.distance_squared_to(enemy.p)<12.25:density+=1
	var cast=false
	if density>=4:
		var spell="gale" if (rival.s.motor+row.wave)%2 else ("tempest" if chapter==9 else "miasma")
		cast=rival.cast(spell,enemy.p)
	if !cast and hurt:cast=rival.cast("bloom",hurt.p)
	if cast:row.next_spell=now+HZ*(18 if chapter==9 else 22)

func contact():
	# Living fighters in the battle basin when all four houses have
	# active attacks. Excludes Priests, camps, heroes and previous waves
	# ordered away by the player.
	return _row().get("contact",0)

func _census(row):
	var counts=[0,0,0,0]
	var live=0
	var close0=0
	var cover=0
	var pressure=0
	var clash=0
	var attacks=0
	var armed=0
	var in_field=0
	# Twice a second over the whole front, all in one step: typed and lean.
	var orders:Dictionary=row.orders
	var roster:Dictionary=g.roster
	var crown:Vector2=w.CROWN
	for uid in orders:
		var job:Dictionary=orders[uid]
		var army:int=job.army
		if army<0:continue
		var known=roster.get(uid)
		if !known:continue
		var u:Dictionary=known
		if u.hp<=.0 or !u.has("front"):continue
		counts[army]+=1
		var fights:bool=u.role in GROUND
		if !fights:continue
		if army>=2:armed+=1
		if u.ship or u.garrison or u.drown>.0 or u.trance:continue
		live+=1
		var place:Vector2=u.p
		var d:float=place.distance_squared_to(crown)
		if d<=18.*18.:
			close0+=1
			if army>=2:in_field+=1
			if u.cd>.0 and u.action_type=="unit":
				attacks+=1
				clash|=1<<army
				if !job.fought:
					row.engaged+=1
					job.fought=true
		if d<11.*11.:
			if army<2:cover+=1
			else:pressure+=1
	row.peak=maxi(row.peak,live)
	if clash==15:row.contact=maxi(row.contact,close0)
	return [counts,cover,pressure,attacks,armed,in_field]

func _relief(row,now,counts,cover,pressure):
	# The road is still open behind the defenders. If a wing falls,
	# a smaller column marches up that road. It obeys all terrain and
	# travel rules and can be cut off before reaching the village.
	if pressure<4 or cover*3>=pressure*2:return
	# Relief must be able to meet a returning leader on the road,
	# before hostile archers can deny the inner ring altogether.
	if now-row.last_help<18*HZ or !_led(20.):return
	if counts[0]+counts[1]>=108:return
	var left=clampi(ceili((pressure-cover)*.57)+5,10,58)
	var right=clampi(ceili((pressure-cover)*.5),8,52)
	_force(row,[left,right,0,0] if counts[0]<counts[1] else [right,left,0,0])
	row.last_help=now
	row.aid+=1

# A line of archers can fall back beyond the road they were meant
# to take. Press the strongest remaining wing once our own line has
# a foothold. Keep the marker inside the Crown so the leader can
# command this advance without abandoning the people being defended.
func _counter(row):
	if row.has("counter"):return
	var force=Vector2.ZERO
	var strength=0
	for uid in row.orders:
		var job=row.orders[uid]
		if job.army<2:continue
		var u=g.by_id(uid)
		if !u or !u.team or u.hp<=.0 or u.ship or u.garrison or u.role not in GROUND:continue
		var v=u.p-w.CROWN
		if v.length_squared()>22.*22.:continue
		force+=v
		strength+=1
	if strength<5 or force.length()<strength*5.:return
	var offset=force.normalized()*7.65
	if !w.passable(w.CROWN+offset):return
	row.counter=offset
	# Keep individual paths staggered and leave manual orders alone.
	# Bowmen follow behind the push through the usual order checks.
	for uid in row.orders:
		var job=row.orders[uid]
		if job.army<0 or job.manual:continue
		var u=g.by_id(uid)
		if u and u.hp>.0:job.post=_post(job.army,uid,u.role,1)

func _finish(row):
	row.done=true
	for uid in row.orders.keys():
		var army=row.orders[uid].army
		if army>=2:_retire(row,uid)
		elif army>=0:row.orders.erase(uid)
	var rival=g.tide.rival
	var hero=g.by_id(rival.s.hero)
	if hero and rival.ready(hero) and w.reachable(hero.p,g.RED):
		g.combat.unpin(hero)
		g.order(hero,g.RED,true)

func _strategy(row,now):
	var tally=_census(row)
	var counts=tally[0]
	var cover=tally[1]
	var pressure=tally[2]
	var occupied=row.pack.max()>0
	if occupied:return
	var age=now-row.opened
	var arrivals=[0,21,44] if chapter==8 else [0,22,44,65]
	if row.released<arrivals.size():
		if age>=arrivals[row.released]*HZ:_column(row,counts)
		else:_relief(row,now,counts,cover,pressure)
		return
	var host=counts[2]+counts[3]
	# After the last column arrives, take the fight to the next sector
	# with the survivors. No hunting down a single fugitive or unarmed
	# healer on the other side of a collapsed bridge.
	var beaten=!tally[4] or host<=4 or (host<=11 and cover>=host*2 and pressure<=5)
	var carried=age>=(arrivals.back()+23)*HZ and pressure<=3 and tally[5]<=6 and tally[3]<=8
	if row.wave<3:
		# The pass can fall. When the following column arrives we give
		# ground and fight at the next approach with every survivor.
		# Only the difference between the remaining force and the next
		# company's strength will march in from its assembly ground.
		var advance_at=76 if chapter==8 else 94
		if beaten or carried or age>=advance_at*HZ:
			_open(row,row.wave+1)
			return
	else:
		var led=_led()
		if beaten or carried:
			if led:_finish(row)
			return
		# Win the ground, not a head count on the far hillside. A
		# renewed attack or the departure of our leader breaks control.
		# Any beaten survivors visibly retreat to their own village.
		if age>=(arrivals.back()+23)*HZ:
			if led and cover>=pressure:_counter(row)
			var dominant=cover>=8 and cover>=pressure*2 and pressure<=12 and tally[5]<=maxi(24,cover)
			if age>=LONG*HZ:dominant=dominant or cover>=pressure
			if age>=LAST*HZ:dominant=true
			if led and dominant:
				row.secure=mini(SECURE*HZ,row.get("secure",0)+20)
				if row.secure>=SECURE*HZ:
					_finish(row)
					return
			# One bad moment does not take back everything.
			elif row.get("secure",0)>0:row.secure=maxi(0,row.secure-10)
	_relief(row,now,counts,cover,pressure)

func step(_dt=.025):
	var row=_row()
	if row.is_empty():return
	var now=_clock()
	if (now&3)==0 and !row.orders.is_empty():_orders(row,now)
	if now%40==0 and row.serial and !row.orders.is_empty():_withdraw_medics(row)
	if row.wave==0:return
	if row.done:
		# A final Trance may outlive the fighting. Restore an original
		# gold house after the temporary player command has expired.
		if now%40==0:
			for u in g.units:_restore_gold(u)
		return
	if row.pack.max()>0:_deploy(row)
	if now%20==0:
		_strategy(row,now)
		if !row.done:_magic(row,now)
