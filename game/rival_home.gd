extends RefCounted

# What the people of the rival village do between two orders of the Long Tide.
# Builders without a job look after the houses, spare ones take up arms, guards change their posts, and
# somebody is sent to the ivory camps before the player has taken them all in.
const CAMP=14.
const STORE=900 # there is always a tree to fell
const PLENTY=150 # from here on a few builders are enough
const CREW=4
var g
var w
var o

func _init(game,owner_ref):
	g=game
	w=g.world
	o=owner_ref

static func fresh():
	return {"id":0,"camp":-1,"until":.0,"next":128.,"joined":0}

# --- builders --------------------------------------------------------------

func chores():
	var v=o.v
	o.s.next_chore=g.elapsed+1.9
	enlist()
	for u in g.units:
		if u.role!="hand" or u.team!=1 or !v.accepts_work(u) or u.task!="" or u.cargo or u.stun>.0 or u.get("egress"):continue
		if u.index<u.route.size() or g.elapsed<u.get("roam_again",.0) or u.id==o.s.enlist.id:continue
		# A builder who had been told to stand by takes up work again.
		u.auto_work=true
		if !u.has("roam_again"):
			u.roam_again=g.elapsed+5.
			continue
		var turn=posmod(u.id*7+int(g.elapsed/19.),5)
		# The store is full. A bundle more is still better than standing about,
		# and it is what a player gets who sends a builder to a tree himself.
		if turn<4 and v.wood[1]<STORE and _cut(u):continue
		turn=posmod(turn+u.id,5)
		var p=v.piles[1]
		if turn<3 and !o.camps.is_empty():p=o.camps[posmod(u.id*5+int(g.elapsed/11.),o.camps.size())].p
		elif turn==3:p=g.RED
		var near=v.nearby(p,1,.1)
		var r=(near.r if near else .5)+.75
		var q=w.nearest(p+Vector2.from_angle(p.angle_to_point(u.p)+.7*((u.id%3)-1))*r,3)
		if q!=null and q.distance_squared_to(g.RED)<CAMP*CAMP:g.order(u,q)
		u.roam_again=g.elapsed+8.+float(u.id%5)*1.3

# With the store full the village needs fighters more than woodmen. A builder
# walks to the hearth, goes in and is trained for the price of any guardian. No
# bed is won by it, and the pair of hands is gone.
func enlist():
	var v=o.v
	var row=o.s.enlist
	if row.id:
		var u=g.by_id(row.id)
		if u==null or u.team!=1 or u.role!="hand":
			row.id=0
			return
		if !o.home_stands() or g.elapsed>row.until or !v.accepts_work(u) or o.s.alert:
			_dismiss(u)
			return
		if u.index<u.route.size() or u.get("egress"):return
		if u.p.distance_squared_to(u.goal)>1.4:_dismiss(u)
		elif o.s.trains.is_empty() and o.price("guardian"):
			_indoors(u)
			o.pay("guardian")
			o.s.trains.append({"role":"guardian","left":g.A.ACTIONS.guardian.duration})
			row.id=0
			o.trace("Builder %d takes up arms"%u.id)
		return
	if g.elapsed<240. or v.wood[1]<PLENTY or o.counts.hand<=CREW or o.counts.work or o.s.alert or !o.home_stands() or !o.price("guardian"):return
	var best=null
	for u in g.units:
		if u.role!="hand" or u.team!=1 or u.cargo or u.task not in ["","wood"] or !v.accepts_work(u) or u.stun>.0 or u.get("egress") or u.get("trance",.0)>.0:continue
		if best==null or o.nearer(u,best,g.RED):best=u
	if best==null:return
	var door=g.rally.exit_at(_home())
	if door==null:return
	v.clear_job(best)
	if !g.order(best,door,true):return
	best.auto_work=false
	best.raid_role="enlist"
	row.id=best.id
	row.until=g.elapsed+45.

func _home():
	for s in o.v.sites:
		if s.team==1 and s.kind=="hearth":return s
	return null

func _dismiss(u):
	o.s.enlist.id=0
	u.auto_work=true
	u.raid_role=""
	u.next_job=.0

# In through the door: gone from the field at once, the body walks the last
# steps and fades in the dark of the doorway.
func _indoors(u):
	o.v.disengage(u)
	if g.fleet:g.fleet.release(u)
	g.waypoints.cancel(u)
	u.hp=.0
	u.target=-1
	g.roster.erase(u.id)
	g.units.erase(u)
	u.halo.visible=false
	var door=g.rally.threshold(_home())
	u.yaw=PI*.5-u.p.angle_to_point(door)
	g.place_unit(u)
	u.anim.play("Running",.12,preload("res://stride.gd").pace(u))
	var span=maxf(.35,u.p.distance_to(door)/.9)
	var t=g.board.create_tween()
	t.tween_property(u.node,"position",w.spot(door),span)
	t.parallel().tween_method(func(x):g.rally.reveal(u,x),.0,1.,.33).set_delay(maxf(.0,span-.33))
	t.tween_callback(u.node.queue_free)

func _cut(u)->bool:
	var v=o.v
	var best=null
	var value=INF
	for lot in v.groves:
		if lot.reserve or lot.stock<=0 or lot.p.distance_squared_to(g.RED)>CAMP*CAMP:continue
		var d=lot.p.distance_squared_to(u.p)
		if d<value:
			value=d
			best=lot
	if best==null or !v.assign_wood(u,best):return false
	u.roam_again=g.elapsed+6.
	return true

# --- a lookout at a gate they hold -----------------------------------------

func gate_site():
	for i in [g.tide.next_mark(),0,1,2]:
		if i==3 or g.gates[i].own!=-1 or !o.s.land[i] or o.s.intelligence[i]>0 or o.v.gate_post(i):continue
		var p=g.gates[i].p
		var face=p.angle_to_point(g.BASE)
		for j in 14:
			var q=p+Vector2.from_angle(face+((j+1)>>1)*(-1 if j%2 else 1)*.45)*(5.3+.8*(j%4))
			if o.v.outpost_gate(q)==i and o.v.reason(q,"lookout",1)=="":return q
	return null

# --- ivory camps ------------------------------------------------------------

func _camp():
	var best={}
	var value=INF
	for camp in 3:
		var folk=g.omens.settlers.filter(func(s):return s.camp==camp and s.state=="free")
		if folk.is_empty() or g.worship and g.worship.cells.near(folk[0].p):continue
		var p=folk[0].p
		if p.distance_to(g.BASE)<15. or !w.reachable(g.RED,p):continue
		if o.observed.any(func(b):return o.sight_point(b).distance_squared_to(p)<49.):continue
		var d=p.distance_to(g.RED)
		if d<value:
			value=d
			best={"camp":camp,"p":p,"folk":folk}
	return best

func envoy(pool):
	var row=o.s.envoy
	var u=g.by_id(row.id) if row.id else null
	if row.id:
		if u==null or u.team!=1 or g.elapsed>row.until or !o.ready(u) or u.foe:
			row.id=0
			row.next=g.elapsed+40.
			if u:u.raid_role=""
			return
		pool.erase(u)
		var folk=g.omens.settlers.filter(func(s):return s.camp==row.camp and s.state=="free")
		if folk.is_empty():
			row.id=0
			u.raid_role=""
			return
		folk.sort_custom(func(a,b):return a.p.distance_squared_to(u.p)<b.p.distance_squared_to(u.p))
		if folk[0].p.distance_squared_to(u.p)>1.7:
			if u.index>=u.route.size() and !g.order(u,folk[0].p,true):row.until=.0
			return
		var room=_beds()
		var n=0
		for s in folk:
			if n>=room or s.p.distance_squared_to(folk[0].p)>4.:continue
			var guest=g.spawn(s.p,1,false,"hand")
			if guest==null:continue
			guest.yaw=s.yaw
			g.place_unit(guest)
			g.omens.view.welcome(s,guest)
			s.state="joined"
			n+=1
		row.joined+=n
		row.id=0
		row.next=g.elapsed+90.
		u.raid_role=""
		if n:g.inform("%d free settler%s joined the enemy."%[n,"" if n==1 else "s"],3.4)
		o.trace("Camp %d joins, %d people"%[row.camp,n])
		return
	if g.elapsed<row.next or o.s.alert or pool.size()<5:return
	row.next=g.elapsed+15.
	if _beds()<1:return
	var camp=_camp()
	if camp.is_empty():return
	var men=pool.filter(func(x):return !x.hero and x.role in ["guardian","slinger"] and x.delay<=.0)
	if men.is_empty():return
	men.sort_custom(func(a,b):return o.nearer(a,b,camp.p))
	u=men[0]
	g.combat.unpin(u)
	if !g.order(u,camp.p,true):return
	pool.erase(u)
	u.raid_role="envoy"
	u.raid=false
	u.destination=camp.p
	row.id=u.id
	row.camp=camp.camp
	row.until=g.elapsed+70.
	o.trace("Envoy %d to camp %d"%[u.id,camp.camp])

func _beds()->int:
	return o.v.beds[1]-o.counts.people-o.s.trains.size()-int(o.s.returning>.0)
