extends RefCounted

# The Mage: one for each tribe. He stands still, lets a flame grow in his raised hand and
# throws it in a low arc. Where it lands people of other tribes are thrown away from it and
# walls, lookouts and boats catch fire. After he falls no new one can be trained for a minute.
# Everything here is counted in ticks and the same on every PC. Pictures are in mage_look.gd.
const A=preload("res://catalogue.gd")
const F=preload("res://save_omens.gd")
const Body=preload("res://mage_body.gd")
const REACH=6.9       # an archer: 6.2
const HEALTH=84.      # a guardian: 92, an archer: 58
const RECAST=5.       # seconds from one throw to the next
const WIND=.7         # seconds the flame grows
const CAST=1.         # seconds he stands still in all
const LOCK=2400       # ticks: 60 s
const SPEED=8.4       # of the ball, an arrow: 11.8
const RADIUS=1.75     # as one stone of a Firestorm: 1.76
const CORE=.5         # inside it the whole blow
const BLOW=96.
const RIM=24.
const HERO=44.        # the most a Navigator loses to one ball
const WALL=34.        # buildings and lookouts
const HULL=36.        # boats and balloons
const BURN=120        # ticks a hull goes on burning
const SCORCH=1.6      # health a hull loses each half second
const SHY=2.5         # closer than this he steps back while he cannot throw
const TETHER=4.5      # but never farther than this from where he was told to be
const SCAN=36

var g
var w
var look
var back=[]           # tick at which a tribe may train the next one
var living=[]         # id of the Mage of a tribe, 0 without
var mind={}           # id -> where he was told to stand, where he aims
var burning={}        # craft id -> ticks left
var thrown=0
var hits=0
var tally=[]          # only for the trials: trained, thrown, people struck, for each tribe

func _init(game):
	g=game
	w=g.world
	for r in maxi(2,g.tribes.n):
		back.append(0)
		living.append(0)
		tally.append([0,0,0])
	look=preload("res://mage_look.gd").new(self)

# --- one for each tribe ------------------------------------------------------------

func born(u):
	var r=g.tribes.root(u)
	if r<0 or r>=living.size():return
	living[r]=u.id
	tally[r][0]+=1
	mind[u.id]={"post":u.p,"goal":u.p,"aim":u.p,"calm":0,"away":false}

func alive(r):
	if r<0 or r>=living.size() or !living[r]:return null
	var u=g.roster.get(living[r])
	return u if u!=null and u.hp>.0 else null

func training(r)->bool:
	if g.tribes.led(r):return g.tribes.tribe(r).training.any(func(job):return job.role=="mage")
	if g.twin:return g.twin.s.train.get("role","")=="mage"
	if g.tide and g.tide.get("rival"):return g.tide.rival.s.trains.any(func(job):return job.role=="mage")
	return false

func wait(r)->int:
	if r<0 or r>=back.size():return 0
	return maxi(0,ceili((back[r]-g.tick_count)*.025))

# Why no Mage can be trained now, in the words of a player.
func why(r)->String:
	if alive(r)!=null:return "You already have a Mage. You can have one at a time."
	if training(r):return "Your Mage is in training. You can have one at a time."
	var left=wait(r)
	return "Your Mage fell. You can train a new one in %d s."%left if left>0 else ""

# What the button says in place of its price.
func note(r)->String:
	if alive(r)!=null or training(r):return "1 of 1"
	var left=wait(r)
	return "Back in %d s"%left if left>0 else ""

# 0 right after a throw, 1 when he can throw again.
func charge(u)->float:
	return 1.-clampf(u.cd/RECAST,.0,1.)

func step():
	for r in living.size():
		if living[r]:
			var u=g.roster.get(living[r])
			if u==null:
				mind.erase(living[r])
				living[r]=0
				back[r]=g.tick_count+LOCK
				if g.tribes.led(r) and g.state=="play":
					g.tribes.say(r,"mage_fallen",true)
					g.tribes.tell(r,"Your Mage fell   /   You can train a new one in %d seconds."%roundi(LOCK*.025),4.)
			elif (g.tick_count+r*3)%8==0:keep_away(u)
	if !burning.is_empty() and g.tick_count%20==0:hulls()

# --- whom he throws at --------------------------------------------------------------

func counts(u,o)->bool:
	return !o.ship and !o.garrison and o.hp>.0 and !o.home_phase and o.drown<=.0 and !o.untouchable and g.tribes.side[o.team]!=g.tribes.side[u.team]

# The middle of the thickest group in reach. 0: nobody, or a building is worth more.
func find(u)->int:
	var near=[]
	# From a balloon he reaches further.
	var most:float=g.combat.reach(u) if u.ship else REACH
	var span=(most+RADIUS)*(most+RADIUS)
	for o in g.units:
		var d=u.p.distance_squared_to(o.p)
		if d>span or !counts(u,o) or (o.veil and d>2.1025):continue
		near.append(o)
	if near.is_empty():return 0
	var best=0
	var score=-INF
	var close=INF
	var stride=maxi(1,ceili(near.size()/float(SCAN)))
	for i in range(0,near.size(),stride):
		var o=near[i]
		var d=u.p.distance_to(o.p)
		if d>most:continue
		var sum=.0
		for q in near:
			var far=q.p.distance_squared_to(o.p)
			if far<RADIUS*RADIUS*.7:sum+=(1.4 if q.hero else (2.2 if q.role=="echo" else (.55 if q.role=="hand" else 1.)))*(1.-.25*far)
		sum-=d*.045
		close=minf(close,d)
		if sum>score:
			score=sum
			best=o.id
	if best and score<1.5 and close>3.1 and solid(u,most):return 0
	return best

# Something of another tribe that can burn stands in reach.
func solid(u,most=REACH)->bool:
	if g.combat.watch.near(u.p,u.team,most-.083):return true
	if !g.expedition:return false
	if g.fleet and g.fleet.near_enemy(u.p,u.team,most,false):return true
	for s in g.village.sites:
		if s.state=="ruin" or g.tribes.side[s.team]==g.tribes.side[u.team] or u.p.distance_to(s.p)-s.r>most:continue
		if g.village.health(s)>0 and !g.combat.protected_hearth(s):return true
	return false

# --- the throw ------------------------------------------------------------------------

func start(u,mark):
	u.cd=RECAST
	u.time=BLOW
	u.action_type=u.foe_type if u.foe_type!="" else "unit"
	u.target=mark.id
	u.delay=WIND
	u.cast=CAST
	u.attack_anim="mage_throw"
	u.anim.play("mage_throw",.12)
	u.reveal=2.3
	u.veil=false
	if mind.has(u.id):mind[u.id].aim=mark.p
	g.mixbus.spot("mage_charge",u.p,.40,.1,u.id)

# Told to go elsewhere, or struck down, before the ball has left his hand: he keeps most of it.
func broken(u):
	if u.delay>.0:u.cd=minf(u.cd,1.1)

func strike(u):
	var kind=u.action_type
	var o=g.combat.resolve(kind,u.target)
	u.target=-1
	if !g.combat.usable(u) or u.order or u.stun>.0:
		u.cd=minf(u.cd,1.1)
		return
	var start=muzzle(u)
	var end
	if o!=null and g.tribes.side[o.team]!=g.tribes.side[u.team] and u.p.distance_to(o.p)<REACH+2.:
		end=g.combat.arrows.lead(start,o,kind,SPEED)
		# People are hit at their feet, so that it throws them up and away.
		if kind=="unit" and o.air<=.0:end-=w.up(w.coords(end))*.2
	else:
		# Whoever he aimed at is gone. The ball still goes where he looked.
		var q=mind[u.id].aim if mind.has(u.id) else u.p
		if q.distance_to(u.p)<.3:return
		end=w.spot(q,.12)
	loose(u,start,end,kind,o.id if o!=null else 0)

func muzzle(u)->Vector3:
	var turned=w.frame(u.p).rotated(w.up(u.p),u.yaw)
	return w.spot(u.p,.012)+turned*Body.HAND*Body.size()

func loose(u,a,b,kind,id):
	var length=a.distance_to(b)
	var arc=g.combat.arrows.loft(a,b,"arrow")
	arc+=arc.normalized()*.1
	var f={"kind":"fireball","on":kind,"target":id,"from":a,"to":b,"arc":arc,"q":w.coords(b),"age":.0,"duration":maxf(.1,length/SPEED),"damage":u.time,"side":u.team,"caster":u.id,"cast":false}
	g.add_flight(f)
	thrown+=1
	if u.team<tally.size():tally[u.team][1]+=1
	g.mixbus.spot("mage_throw",u.p,.46,.1,u.id)
	g.combat.recoil(u,{"p":f.q,"id":id})
	return f

static func along(f,t:float)->Vector3:
	return f.from.lerp(f.to,t)+f.arc*(4.*t*(1.-t))

# How hard it hits somebody d away from the middle.
static func blow(d:float,full:float)->float:
	return lerpf(full,RIM,smoothstep(CORE,RADIUS,d))

func land(f):
	if g.state!="play":return
	var p:Vector2=f.q
	var side:int=f.side
	var h=maxf(.0,f.to.length()-w.R-maxf(.0,w.altitude(p)))
	var wet=w.altitude(p)<.07
	hits+=1
	look.burst(p,h,f.get("on","")=="craft")
	g.shake.hit("splash" if wet else "fireball",p,.36,"meteor")
	g.mixbus.spot("mage_hit",p,.60,.1,f.serial)
	if g.basin.close(p):g.basin.strike(p,RADIUS,f.damage,"meteor")
	if g.wildlife:g.wildlife.blast(p,RADIUS,60.,3.6,"meteor",.6)
	# High in the air, at a balloon, it harms nobody on the ground.
	if h<1.25:
		if !wet and h<.6:
			g.aftermath.mark(p,"meteor",.94)
			g.rites.fires.manner="soft"
			g.climate.blaze(p,h,.62,2.3)
			g.rites.fires.manner=""
			g.rites.fires.trees.ignite(p,RADIUS,4)
		for u in g.units.duplicate():
			if u.ship or u.hp<=.0 or g.tribes.is_ally(u.team,side):continue
			var at=g.bodies.target_point(u)
			var d=at.distance_to(p)
			if d>=RADIUS:continue
			var pain=blow(d,f.damage)
			if u.hero:pain=minf(pain,HERO)
			if side<tally.size():tally[side][2]+=1
			g.bodies.burst(u,p,3.7,.86,.58,"firestorm")
			g.hurt(u,pain,false,(at-p).normalized() if d>.03 else Vector2.RIGHT,"meteor")
	g.bodies.blast(p,1.05,WALL,Vector2.ZERO,side,false,false,null,"meteor")
	if g.fleet:
		for c in g.fleet.items.duplicate():
			if c.hp<=.0 or g.tribes.is_ally(c.team,side) or c.p.distance_to(p)>RADIUS*.8+g.combat.gap(c,"craft")*.5:continue
			if absf(c.alt+(.379 if c.air else .318)-(f.to.length()-w.R))>1.15:continue
			burning[c.id]=BURN
			g.fleet.damage(c,HULL)

# A hull he set alight goes on burning for three seconds. Rain puts it out.
func hulls():
	for id in burning.keys():
		burning[id]-=20
		var c=g.fleet.get_craft(id) if g.fleet else null
		if c==null or c.hp<=.0 or burning[id]<=0 or g.rites.fires.soaked(c.p):
			burning.erase(id)
			continue
		g.fleet.damage(c,SCORCH)

# --- he keeps his distance -----------------------------------------------------------------

# While the flame is not ready he steps back from whoever comes at him with a sword, and goes
# back to his place when it is quiet. A player's order always comes first.
func keep_away(u):
	var m=mind.get(u.id)
	if m==null:return
	if u.goal!=m.goal:
		# Somebody sent him elsewhere.
		m.post=u.goal
		m.goal=u.goal
		m.away=false
	if u.order and !m.away or u.cast>.0 or u.delay>.0 or u.stun>.0 or u.kneel or !g.combat.usable(u) or u.transport:return
	var foe=null
	var best=SHY*SHY
	for o in g.units:
		if !counts(u,o) or o.role in ["hand","mender","slinger","echo","turncoat","mage"]:continue
		var d=u.p.distance_squared_to(o.p)
		if d<best:
			best=d
			foe=o
	if foe!=null:
		m.calm=0
		if u.cd<.9 or u.order or u.get("stay",false):return
		var away=foe.p.direction_to(u.p)
		if away==Vector2.ZERO:away=Vector2.from_angle(u.id)
		for turn in [.0,.6,-.6,1.2,-1.2]:
			var q=u.p+away.rotated(turn)*2.3
			if q.distance_to(m.post)>TETHER or !w.passable(q) or w.altitude(q)<.13:continue
			if go(u,q):
				m.away=true
				return
		return
	if !m.away or u.order:return
	m.calm+=1
	if m.calm<15 or u.foe:return
	m.calm=0
	if u.p.distance_squared_to(m.post)>.4:go(u,m.post,false)
	m.away=false

func go(u,q,hurry=true)->bool:
	if !g.order(u,q,hurry):return false
	u.anchor=q
	mind[u.id].goal=u.goal
	return true

# --- the computers --------------------------------------------------------------------------

# Whether the village of this row may train one now, apart from the price.
func wanted(r,army:int,least=7)->bool:
	return army>=least and alive(r)==null and !training(r) and wait(r)==0

# --- saves and the check between PCs ------------------------------------------------------------

func stamp()->Array:
	var a=[]
	for r in living.size():a.append_array([living[r],back[r]])
	for r in living.size():
		var u=alive(r)
		if u!=null:
			var m=mind.get(u.id,{})
			a.append_array([u.cd,m.get("post"),m.get("goal"),m.get("aim"),m.get("calm"),m.get("away")])
	for id in burning:a.append_array([id,burning[id]])
	return a

func snapshot()->Dictionary:
	var left=[]
	for r in back.size():left.append(maxi(0,back[r]-g.tick_count))
	return {"left":left,"mind":mind.duplicate(true),"burning":burning.duplicate()}

static func valid(d,ids)->bool:
	if !(d is Dictionary):return false
	if d.is_empty():return true
	if !(d.get("left") is Array) or d.left.size()!=2 or !(d.get("mind") is Dictionary) or !(d.get("burning") is Dictionary):return false
	for n in d.left:
		if !F.integer(n,0,LOCK):return false
	if d.mind.size()>2 or d.burning.size()>64:return false
	for id in d.mind:
		var m=d.mind[id]
		if !ids.has(id) or ids[id].role!="mage" or !(m is Dictionary) or !(m.get("away") is bool) or !F.integer(m.get("calm"),0,1000):return false
		for key in ["post","goal","aim"]:
			if !F.point(m.get(key)):return false
	for id in d.burning:
		if typeof(id)!=TYPE_INT or !F.integer(d.burning[id],0,BURN):return false
	return true

# One flight of a save.
static func valid_ball(f)->bool:
	for key in ["from","to","arc"]:
		if !(f.get(key) is Vector3) or !f[key].is_finite():return false
	if !F.point(f.get("q")) or !F.real_number(f.get("age")) or !F.real_number(f.get("duration")) or f.duration<=.0 or f.duration>3.:return false
	return F.real_number(f.get("damage")) and f.damage>=.0 and f.damage<=BLOW*1.5+.01 and F.integer(f.get("side"),0,1)

func restore(d):
	for r in back.size():
		back[r]=0
		living[r]=0
	mind={}
	burning={}
	for u in g.units:
		if u.role=="mage":born(u)
	if d.is_empty():return
	for r in back.size():back[r]=g.tick_count+d.left[r] if d.left[r]>0 else 0
	for id in d.mind:
		if mind.has(id):mind[id]=d.mind[id].duplicate()
	burning=d.burning.duplicate()
