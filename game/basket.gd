extends RefCounted

# Archers and the Mage shoot from the basket of a balloon, landed or flying, and from
# the deck of a boat. Height is power: twice as far as on the ground (the Mage half as
# far again) and half as much harm again while the basket hangs in the air. From a boat
# all is as on the ground. The arrow, the ball of fire, their sound and rhythm are the
# ones of everybody else. Guardians, priests and the rest only ride along. Rival craft
# of the story carry their people and do not shoot, so no mission got harder by this.
#
# A clock per passenger lives in the record of the craft ("bow"), and so does
# the target the player pointed at ("mark"), so both are in every save. A save
# from before has neither and starts with fresh ones.
const RANGE=2.            # times the reach of an archer on the ground
const HARM=1.5            # times the harm of his arrow
const THROW=1.5           # times the reach of the Mage
const ALOFT=.8            # metres under the basket that count as height
const DRAW=.575           # the string is let go here, see bow_clips.gd
const POSE=.938
const SCAN=.31            # seconds between two looks round, never every tick
const KINDS=["unit","craft","tower","site","wolf","hearth"]
var g
var w
var fired=0

func _init(game):
	g=game
	w=g.world

static func archer(u):
	return u!=null and u.role=="slinger" and u.hp>.0

static func shooter(u):
	return u!=null and (u.role=="slinger" or u.role=="mage") and u.hp>.0

# The reach of a passenger. combat.gd asks this for everybody aboard.
static func reach(c,base:float,ground:float,more:float=RANGE)->float:
	return base*more if up(c,ground) else base

# How near the craft has to come so that everybody aboard can shoot.
func span(c)->float:
	var far=INF
	for u in crew(c):far=minf(far,reach(c,g.combat.REACH[u.role],-9.,THROW if u.role=="mage" else RANGE))
	return far if far<INF else .0

static func up(c,ground:float)->bool:
	return c.air and c.alt-ground>ALOFT

# What one arrow does when it leaves the string now.
func harm_of(c)->float:
	return g.combat.HITS.slinger*(HARM if up(c,maxf(.0,w.altitude(c.p))) else 1.)

func reach_of(c,u=null)->float:
	var mage=u!=null and u.role=="mage"
	return reach(c,g.combat.REACH.mage if mage else g.combat.REACH.slinger,maxf(.0,w.altitude(c.p)),THROW if mage else RANGE)

func crew(c):
	var list=[]
	for id in c.passengers:
		var u=g.by_id(id)
		if shooter(u):list.append(u)
	return list

# Where the feet of a seat are, and which way that seat looks. Only the clock
# of the simulation decides, never the picture of the swinging basket.
# Archers stand on a step, or the rim would hide the bow.
static func seat(slot:int,bow=false)->Vector3:
	return Vector3(.153 if slot%2 else -.153,.315 if bow else .197,.082 if slot%2 else -.082)

static func outlook(c,slot:int)->float:
	return wrapf(c.heading+PI*.5+(.105 if slot%2 else -.105),-PI,PI)

func foot(c,slot:int)->Vector3:
	var up=w.up(c.p)
	return up*(w.R+c.alt)+w.frame(c.p).rotated(up,c.heading)*(seat(slot,true) if c.air else bench(slot))

# The same for a boat: two on each of the three benches, see sail.gd.
static func bench(slot:int)->Vector3:
	return Vector3([-.76,.15,.97][clampi(slot>>1,0,2)],.2,.164 if slot%2 else -.164)

func clock(c,u):
	if !(c.get("bow") is Dictionary):c.bow={}
	var row=c.bow.get(u.id)
	if !(row is Dictionary) or !row.has_all(["cool","draw","pose","scan"]):
		row={"cool":maxf(u.cd,.4+.05*(u.id%5)),"draw":.0,"pose":.0,"scan":.0}
		c.bow[u.id]=row
	return row

# Does this passenger have a shot in hand? Then nobody else moves the figure.
func busy(c,u)->bool:
	var rows=c.get("bow")
	return rows is Dictionary and rows.has(u.id) and rows[u.id].pose>.0

func leave(c,u):
	if c.get("bow") is Dictionary and c.bow.has(u.id):
		if u.role=="mage":u.cd=maxf(u.cd,c.bow[u.id].get("cool",.0))
		c.bow.erase(u.id)
		if is_instance_valid(u.get("grip")) and u.grip.has_method("release_arrow"):u.grip.release_arrow()
		u.target=-1
		u.foe=0

# --- the target the player pointed at -------------------------------------------
func mark(c):
	var row=c.get("mark")
	if !(row is Array) or row.size()!=2 or !(row[0] in KINDS) or !(row[1] is int):return null
	var o=g.combat.resolve(row[0],row[1])
	return null if o==null or g.tribes.is_ally(o.team,c.team) or (row[0]=="unit" and (o.untouchable or o.veil)) else o

func in_reach(c,o,kind,slack=.0,u=null)->bool:
	return c.p.distance_to(o.p)<=reach_of(c,u)+g.combat.gap(o,kind)+slack

# --- one passenger ----------------------------------------------------------------
func step(c,dt):
	if !g.tribes.led(c.team):return
	for id in c.passengers.duplicate():
		var u=g.by_id(id)
		if shooter(u):_man(c,u,dt)

func _man(c,u,dt):
	var row=clock(c,u)
	row.cool=maxf(.0,row.cool-dt)
	row.pose=maxf(.0,row.pose-dt)
	var home=outlook(c,u.ferry_slot)
	var ready=u.ride>=1. and u.stun<=.0 and c.phase in ["idle","moving"]
	var armed=u.ride>=1.
	if u.role=="slinger" and u.grip.carried==armed:u.grip.carried=!armed
	if u.ride<1.:u.yaw=home
	if !ready:
		if row.draw>.0:_drop(u,row)
		u.yaw=rotate_toward(u.yaw,home,dt*4.)
		return
	if row.draw>.0:
		var o=g.combat.resolve(u.action_type,u.target)
		if o==null or g.tribes.is_ally(o.team,u.team) or !in_reach(c,o,u.action_type,.5,u):
			_drop(u,row)
			return
		u.yaw=rotate_toward(u.yaw,g.combat.facing(u,o),dt*7.)
		row.draw-=dt
		if row.draw<=.00001:
			row.draw=.0
			if u.role=="mage":throw(u,foot(c,u.ferry_slot),o,u.action_type,harm_of(c)/g.combat.HITS.slinger)
			else:loose(u,foot(c,u.ferry_slot),o,u.action_type,harm_of(c))
			if g.shared:_wake(c,o)
			u.target=-1
		return
	row.scan-=dt
	if row.scan<=.0:
		row.scan=SCAN+.013*(u.id%7)
		_look(c,u)
	var foe=g.combat.resolve(u.foe_type,u.foe) if u.foe else null
	if foe==null or g.tribes.is_ally(foe.team,u.team) or !in_reach(c,foe,u.foe_type,.0,u):
		if row.pose<=.0:u.yaw=rotate_toward(u.yaw,home,dt*2.2)
		return
	var aim=g.combat.facing(u,foe)
	u.yaw=rotate_toward(u.yaw,aim,dt*6.)
	if row.cool<=.0 and row.pose<=.0 and absf(angle_difference(u.yaw,aim))<.24:_draw(c,u,row,foe)

func _look(c,u):
	var o=mark(c)
	if o!=null and in_reach(c,o,c.mark[0],.0,u):
		u.foe_type=c.mark[0]
		u.foe=c.mark[1]
		return
	u.foe_type="unit"
	u.foe=g.combat.find_unit(u)
	if u.foe:return
	# People come first. Then every wolf in reach, also one that hunts nobody.
	var wolf=null if g.mission and g.mission.truce() else g.wildlife.closest(c.p,reach_of(c,u)) if g.wildlife else null
	if wolf:
		u.foe_type="wolf"
		u.foe=wolf.id
	else:_other(c,u)

# Nobody on foot about: lookouts, craft and houses, as far as the arrow really goes.
func _other(c,u):
	if g.mission and g.mission.truce():return
	var far=reach_of(c,u)
	for t in g.climate.towers:
		if t.hp<=.0 or !g.tribes.is_enemy(u.team,t.team):continue
		var d=c.p.distance_to(t.p)
		if d>far+g.combat.gap(t,"tower") or u.foe and u.foe_type=="tower" and d>=c.p.distance_to(g.combat.resolve("tower",u.foe).p):continue
		u.foe_type="tower"
		u.foe=t.id
	if u.foe:return
	if g.fleet:
		var boat=g.fleet.near_enemy(c.p,u.team,far,false)
		if boat:
			u.foe_type="craft"
			u.foe=boat.id
			return
	if g.village:
		var near=INF
		for s in g.village.sites:
			if s.state=="ruin" or !g.tribes.is_enemy(u.team,s.team) or g.combat.protected_hearth(s):continue
			var d=c.p.distance_to(s.p)-g.combat.gap(s,"site")
			if d<=far and d<near:
				near=d
				u.foe_type="site"
				u.foe=s.id

# In a match with others: who is shot at from above calls the archers of that home.
func _wake(c,o):
	var team=o.get("team",-1)
	if team is int and g.tribes.led(team) and g.tribes.is_enemy(c.team,team):g.tribes.alarm_air(team,o.p,c)

func _drop(u,row):
	row.draw=.0
	row.pose=.0
	u.target=-1
	if u.role=="slinger":u.grip.release_arrow()
	else:row.cool=minf(row.cool,1.1)

func _draw(c,u,row,o):
	g.mixbus.battle(u,u.p)
	if u.role=="mage":
		row.cool=g.mage.RECAST
		row.draw=g.mage.WIND
		row.pose=g.mage.CAST
		u.action_type=u.foe_type
		u.target=o.id if o.has("id") else u.foe
		flame(u)
		u.reveal=2.3
		u.veil=false
		return
	row.cool=g.combat.DELAY.slinger
	row.draw=DRAW
	row.pose=POSE
	u.action_type=u.foe_type
	u.target=o.id if o.has("id") else u.foe
	nock(u,foot(c,u.ferry_slot),o,u.action_type)
	u.reveal=2.3
	u.veil=false

# --- the shot itself. Any basket can use these two: they only want to know
# where the feet are and which way (u.yaw) the archer looks. ------------------------
# The Mage lets the flame grow, then throws it from where he stands.
func flame(u):
	u.cd=g.mage.RECAST
	u.attack_anim="mage_throw"
	u.anim.play("mage_throw",.12)
	g.mixbus.spot("mage_charge",u.p,.40,.1,u.id)

func throw(u,feet:Vector3,o,kind,more=1.):
	var p=w.coords(feet)
	var from=feet+w.frame(p).rotated(w.up(p),u.yaw)*g.mage.Body.HAND*g.mage.Body.size()
	var to=g.combat.arrows.lead(from,o,kind,g.mage.SPEED)
	if kind=="unit" and o.air<=.0:to-=w.up(w.coords(to))*.2
	u.time=g.mage.BLOW*more
	g.mage.loose(u,from,to,kind,o.id if o.has("id") else 0)
	fired+=1

func nock(u,feet:Vector3,o,kind):
	var arrows=g.combat.arrows
	var from=feet+w.up(w.coords(feet))*.42
	var to=arrows.lead(from,o,kind,arrows.ARROW_SPEED,.386)
	u.bow_slot=g.craft.solve.choose(arrows.angle(from,to,"arrow"))
	u.attack_anim="loose"+str(u.bow_slot)
	u.grip.released=false
	u.grip.tip_pitch=g.craft.solve.BINS[u.bow_slot]
	u.anim.play(g.combat.bow_pose(u),.107)

func loose(u,feet:Vector3,o,kind,harm=-1.):
	var arrows=g.combat.arrows
	var p=w.coords(feet)
	var from=feet+arrows.muzzle_local(w.frame(p).rotated(w.up(p),u.yaw),u.bow_slot,.299)
	var to=arrows.lead(from,o,kind,arrows.ARROW_SPEED)
	u.grip.release_arrow()
	g.mixbus.spot("launch",p,.42,.19,u.id)
	arrows.flight(from,to,arrows.loft(from,to,"arrow"),arrows.ARROW_SPEED,kind,o.id if o.has("id") else 1,"arrow",harm if harm>.0 else g.combat.HITS.slinger,u.team,u.id,g.tribes.glow(u.team,[Color("609dff"),g.FIRE]))
	g.combat.recoil(u,o)
	fired+=1
