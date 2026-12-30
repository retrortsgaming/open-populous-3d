extends RefCounted

# A tide is one full day. The point belongs to the group still present
# when the water turns, never to the last group to brush a flag.
const GOAL=12
const LAST=24
const TICKS=40
const FIRST=216.
const DAY=144.
const HOLD=26.
const PRICE=12
const WEIGHT=2
const RADIUS=3.95
const ORDER=[0,2,1,3,2,0,3,1,0,1,2,3]
const Rival=preload("res://opponent.gd")
var g
var rival
var score=[0,0]
var bank=[.0,.0]
var bank_ticks=[0,0]
var extra=false
var mark=0
var turns=0
var until=FIRST
var held=[.0,.0]
var force=[0,0]
var ended=""
var final_focus=Vector2.ZERO
var last_point=-1
var close_notice=false
var dawn_warned=false
var own_message=false
var contest=false

func _init(game):
	g=game
	rival=Rival.new(g)

# Identical light economy on both shores. Unoccupied beacons still
# help finance a journey, but a lost foothold must be recoverable.
func income(people,completed_lodges,gates):
	return .65+.045*people+.105*completed_lodges+.15*gates

func next_mark():
	return ORDER[(turns+1)%ORDER.size()]

func snapshot():
	return {"score":score.duplicate(),"bank_ticks":bank_ticks.duplicate(),"extra":extra,"mark":mark,"turns":turns,"until":until,"held":held.duplicate(),
		"force":force.duplicate(),"last_point":last_point,"close_notice":close_notice,"dawn_warned":dawn_warned,
		"own_message":own_message,"contest":contest,"ended":ended,"final_focus":final_focus,"rival":rival.snapshot()}

func restore(saved):
	for key in ["score","bank_ticks","extra","mark","turns","until","held","force","last_point","close_notice","dawn_warned","own_message","contest","ended","final_focus"]:
		if saved.has(key):set(key,saved[key])
	for side in 2:bank[side]=bank_ticks[side]/float(TICKS)
	rival.restore(saved.get("rival",{}))

func need(side=0):
	if force[1-side] and force[side]:return "Contested"
	if force[1-side]:return "Drive them out"
	if force[side]<WEIGHT:return "Bring two" if !force[side] else "Send one more"
	if g.gates[mark].own!=(1-2*side):return "Capturing"
	if held[side]+until<HOLD-.0001:return "Too late to hold"
	if g.village.wood[side]<PRICE:return "Need 12 timber"
	if held[side]<HOLD:return "Hold  %ds"%ceili(HOLD-held[side])
	return "Hold until tide"

func visit():
	var site=g.gates[mark]
	g.tracking=false
	g.focus=site.p
	g.zoom=23.
	g.bearing=0.
	g.marking=1.1
	g.clickmark=site.p
	g.mixbus.fx("click",.28)
	g.inform(site.name+"   /   Two defenders for the last 26s. Each point costs 12 timber.",4.)

func step(dt):
	if !g.mp_active:rival.step(dt)
	# In test mode the match loop settles nothing. The tides still turn.
	if g.testing:resolve(dt)

func victory(side,p,cause):
	if g.state!="play" or g.testing:return
	final_focus=p
	ended=cause
	if g.hp<=.0:g.village.fall_hearth(0)
	if g.village.red_health<=.0:g.village.fall_hearth(1)
	g.mp_winner=side
	g.finish(side==g.local_team)

func grounded(u):
	# Nobody can say whose ground it is while the coat is on.
	return u.hp>.0 and !u.get("untouchable",0) and !u.ship and !u.get("garrison",0) and !u.get("panic",0) and !u.get("home_phase",0) and !u.ragdoll and u.role!="echo" and u.air<=.0 and u.debark<=.0 and u.drown<=.0

func occupy(dt):
	force[0]=0
	force[1]=0
	var site=g.gates[mark]
	for u in g.units:
		if u.p.distance_squared_to(site.p)>=RADIUS*RADIUS or !grounded(u):continue
		force[u.team]+=2 if u.hero else 1
	contest=force[0]>0 and force[1]>0
	for side in 2:
		var eligible=site.own==1-side*2 and force[side]>=WEIGHT and !force[1-side]
		held[side]=minf(HOLD,held[side]+dt) if eligible else .0
		if eligible and !extra:
			bank_ticks[side]+=roundi(dt*TICKS)
			bank[side]=bank_ticks[side]/float(TICKS)
	g.hold=held[g.local_team if g.mp_active else 0]

func resolve(dt):
	if g.state!="play" or (g.testing and g.mission):return
	# A test goes on without the rival hearth, but the hearth does fall.
	if g.testing and g.village.red_health<=.0 and g.village.fall_hearth(1):
		g.inform("The rival hearth has fallen. No more people will come from it.",5.)
	# Nobody wins or loses a test, but the tides and the rival go on.
	if g.hp<=0. and !g.testing:
		victory(1,g.BASE,"Blue hearth fell." if g.mp_active else "Your hearth fell.")
		return
	if g.village.red_health<=0. and !g.testing:
		victory(0,g.RED,"Red hearth fell." if g.mp_active else "The rival hearth fell.")
		return
	var site=g.gates[mark]
	occupy(dt)
	until=maxf(.0,until-dt)
	var me=g.local_team
	var foe=1-me
	if until<56. and !dawn_warned:
		dawn_warned=true
		g.mixbus.fx("tide",.57,2.)
		g.inform("The tide is rising   /   Y to visit "+site.name+". Hold with two and save 12 timber.",4.)
	elif until<15. and !close_notice:
		close_notice=true
		if held[me]+until>=HOLD-.0001:
			g.inform("Keep "+site.name+" clear. Save 12 timber for the tide.",3.1)
		elif held[foe]+until>=HOLD-.0001:
			g.inform("Contest "+site.name+" now to deny the rival a point.",3.1)
	elif !own_message and held[me]>=HOLD:
		own_message=true
		g.mixbus.notice("secured",site.p)
		g.inform(site.name+" secured. Keep two there and save 12 timber.",3.)
	if until<=.00001:turn(site)

func turn(site):
	last_point=-1
	var text0="No point this tide"
	for side in 2:
		if held[side]<HOLD-.0001:continue
		if g.village.wood[side]<PRICE:
			text0="Short of timber" if !side else "Rivals lacked timber"
			continue
		last_point=side
		g.village.wood[side]-=PRICE
		g.village.update_pile(side)
		score[side]=mini(score[side]+1,GOAL-1 if g.testing else GOAL)
		text0=site.name+(" scored" if !side else " lost")+"   /   %d to %d"%[score[0],score[1]]
		g.fx.burst(site.p,g.CYAN if !side else g.FIRE,1.52,18,1.3)
		g.fx.ritual(site.p,4,3.8)
		g.mixbus.notice("scored" if !side else "conceded",site.p)
		if (score[side]>=GOAL or extra) and !g.testing:
			victory(side,site.p,site.name+" decided the tide.   %d to %d"%[score[0],score[1]])
			return
		break
	turns+=1
	# A test has no last sunset.
	if g.testing and turns>=LAST-1:turns-=ORDER.size()
	# Twelve points can be won in thirty minutes. On the last sunset
	# decide a protracted contest by points, then by actual control time.
	# Count fixed ticks, so the tie does not depend on frame cadence.
	if turns==LAST:
		if score[0]!=score[1]:
			victory(0 if score[0]>score[1] else 1,site.p,"Final tide.   %d to %d"%[score[0],score[1]])
			return
		if bank_ticks[0]!=bank_ticks[1]:
			var winner=0 if bank_ticks[0]>bank_ticks[1] else 1
			victory(winner,site.p,"Tied on points. "+("You held" if !winner else "They held")+" the gates longer.")
			return
		extra=true
		text0="Exact tie. Next point wins"
	elif turns==LAST-1:text0+="   /   Final tide"
	if last_point>=0:g.mixbus.say("bank" if !last_point else "rival",true)
	mark=ORDER[turns%ORDER.size()]
	until=DAY
	held=[.0,.0]
	occupy(.0)
	close_notice=false
	dawn_warned=false
	own_message=false
	var next=g.gates[mark]
	if last_point<0:g.mixbus.spot("tide",next.p,.63,.61)
	g.inform(text0+"   /   Next   "+next.name+"    Y to visit",5.)
	if !g.mp_active:rival.retarget()
