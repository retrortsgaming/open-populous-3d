extends RefCounted

# Story objectives use the settlement, command, terrain and combat systems
# of the long match. Clocks below count fixed 25ms simulation steps.
const HZ=40
const CIRCUIT=[0,2,1,3]
const RADIUS=3.95
const STAND=[8,10,0,9,12,12,0,15,16,0]
const BLUE=[4,4,5,4,5,5,6,6,6,7]
const BUILDERS=[1,2,3,2,3,3,3,3,3,3]
const HOME=[0,1,1,2,2,2,2,3,3,4]
const PATROLS=[[2,1,1],[1,1],[],[0,0],[3,3],[2,2],[0,1,0,1],[1,1],[0,2,2,1,3],[0,2,1,3]]
const PLAN=[
	[],[],
	[[68,-1,3],[133,-1,7]],
	[[160,-1,5],[259,-1,8]],
	[[151,-1,5],[247,-1,8]],
	[[123,-1,4],[235,-1,8],[345,-1,11]],
	[[35,0,4],[97,1,5],[161,0,3],[161,1,3]],
	[[98,-1,4],[172,1,5],[278,-1,9],[345,-1,11]],
	[[86,-1,5],[135,2,4],[243,1,5],[332,-1,12]],
	[[79,2,4],[123,-1,6],[219,1,6],[305,-1,8],[345,-1,11],[476,2,5],[635,-1,9]]
]
const ALERT=14*HZ
const WATCH={
	"builder":["Train a builder","Click Builder in Train. Your first builder can join even when all beds are full."],
	"hall":["Build a hall","Choose Hall in Build. Click open ground near your hearth."],
	"finish":["Finish the hall","Click the timber count to select builders. Right-click the hall site."],
	"beds":["Build a lodge","Your archer needs a bed. Choose Lodge in Build and click a clearing near home."],
	"train":["Train an archer","Click Archer in Train. You need 5 timber and 17 Light."],
	"training":["Archer in training","Watch the hearth. Click your archer when training ends."],
	"tower":["Build a lookout","Choose Lookout in Build and click a clear spot at the village edge."],
	"construction":["Finish the lookout","Click the timber count to select builders. Right-click the lookout site."],
	"housing":["Finish the lodge","Click the timber count to select builders. Right-click the lodge site."],
	"return":["Wait for the archer","When the archer reaches the ground, select them and right-click a blue lookout."],
	"post":["Post an archer","Click your archer, then right-click a blue lookout. It holds up to four archers."],
	"climb":["Wait for the archer","Watch for the gold chevron above the lookout. It appears when the archer reaches the top."],
	"hold":["Repel both raids","Leave the archer on duty. Defend your hearth through both raids."]
}
const RULE_KEYS=["clock","hold","chain","warn","wave","next_spawn","next_plan","next_magic","next_build","next_train","first","next_vent","surges","pins","after_id","deployed","alarm_until","notice_at","barrier_until"]
const FLAGS=["house","guardian","opened","boat","entry_done","shield_open","vent_warning","end"]
const LISTS=["sites","posts","camps","named","line","marines","riders","orders"]
var g
var w
var town
var rival
var index=0
var entry={}
var state={}
var debug=false

func _init(game,stage):
	g=game
	w=g.world
	town=g.village
	index=int(stage.index) if stage is Dictionary else int(stage)
	entry=stage if stage is Dictionary else g.atlas.entry(index)
	debug="--test-run" in OS.get_cmdline_user_args() and "mission_log" in OS.get_cmdline_user_args()
	for key in RULE_KEYS:state[key]=0
	for key in FLAGS:state[key]=false
	for key in LISTS:state[key]=[]
	state.level=index
	state.schema=1
	state.next_vent=121*HZ
	state.next_build=20*HZ
	state.next_train=46*HZ
	state.next_magic=56*HZ
	state.message=""
	state.vent=Vector2.ZERO

func why(id):
	return g.atlas.why(id)

func snapshot():
	return state.duplicate(true)

static func safe_id(id):
	return id is int and id>0 and id<100000000

# Objective positions are chart landmarks. Unlike a camera in motion
# they are never unwrapped onto a second turn of longitude.
static func spot(p,span):
	return p is Vector2 and p.is_finite() and absf(p.x)<=span*.5+.001 and absf(p.y)<=span*.25-7.+.001

static func valid_snapshot(row,id):
	return preload("res://voyage_save.gd").valid(row,id,RULE_KEYS,FLAGS,LISTS)

func restore(row):
	if !valid_snapshot(row,index):return false
	for marked in row.sites:
		var s=town.registry.get(marked.id)
		if s and (!s.team or s.kind!="lodge" or s.p!=marked.p):return false
	state=row.duplicate(true)
	rival=g.tide.rival
	return true

func trace(note):
	if debug:print("CHAPTER ",index+1," tick ",state.clock," ",note)

# Only an original West-only checkpoint starts without the new patrols.
func legacy_beacon():
	return index==0 and w.profile.get("legacy_beacon",false)

func deploy():
	# The two new paired lessons can be completed using the starting stores.
	if index==2:town.wood[0]=27
	if index==5:town.wood[0]=40
	if index in [2,5]:town.update_pile(0)
	g.leader=g.spawn(g.BASE+Vector2(1.95,-1.5),0,true)
	for j in BLUE[index]:
		g.spawn(g.BASE+Vector2(2.4+(j%3)*.84,-.38+floor(j/3.)*.92),0)
	for j in BUILDERS[index]:
		g.spawn(town.piles[0]+Vector2(-1.3,1.05-j*1.04),0,false,"hand")
	for j in HOME[index]:
		g.spawn(g.RED+Vector2(-1.2+.8*j,2.38),1,false,"slinger" if index>=5 and j==1 else "guardian")
	if index>=5:
		g.spawn(g.RED+Vector2(-1.43,-2.14),1,true)
		if index>=6:
			for j in 2:g.spawn(town.piles[1]+Vector2(-1.3,1.05-j*1.04),1,false,"hand")
	var k=0
	for gate in ([] if legacy_beacon() else PATROLS[index]):
		var aim=g.gates[gate].p
		var point=aim+Vector2.from_angle(aim.angle_to_point(g.RED)+.84*(k%3-1))*2.28
		g.spawn(point,1,false,"slinger" if index>=5 and k%3==1 else "guardian")
		k+=1
	state.after_id=g.next_unit_id

func begin():
	rival=g.tide.rival
	state.entry_done=true
	if index==3:
		for camp in 3:
			var center=Vector2.ZERO
			var count=0
			for person in g.omens.settlers:
				if person.camp==camp:
					center+=person.p
					count+=1
			if count:state.camps.append({"id":camp,"p":center/float(count)})
	if index==5:
		var targets=[]
		for tower in g.climate.towers:
			if tower.get("gate",-1)>=0 or tower.get("site",0)>0 or tower.hp<=.0:continue
			if tower.get("team",-1)!=1 and !tower.get("red",false):continue
			targets.append({"id":tower.id,"p":tower.p})
		targets.sort_custom(func(a,b):
			var x=a.p.distance_squared_to(g.RED)
			var y=b.p.distance_squared_to(g.RED)
			return x<y or (x==y and a.id<b.id))
		state.posts=targets.slice(0,2)
	if index==7:
		for s in town.sites:
			if s.team and s.kind=="lodge" and s.original and s.p.distance_squared_to(g.RED)<=21.:state.sites.append({"id":s.id,"p":s.p})
	g.tide.mark=gate_index()
	trace([state.camps,state.sites,state.posts])

func gate_index():
	match index:
		0:return CIRCUIT[mini(2,state.chain)]
		1,7:return 1
		4:return 3
		5:return 2
		6:return 1 if secure(0) else 0
		8:return CIRCUIT[mini(3,state.chain)]
		9:
			for i in CIRCUIT:
				if !secure(i):return i
	return 0

func secure(i):
	var gate=g.gates[i]
	return gate.own==1 and !gate.fight

func truce():
	return false

# Mission 3 teaches how to post an archer. There nobody goes up unasked.
func lets_volunteer():
	return index!=2

func seals():
	var count=0
	for i in g.gates.size():
		if secure(i):count+=1
	return count

func eligible(u):
	return (!g.tide or g.tide.grounded(u)) and !u.get("trance",0) and !u.get("reserved_watch",0)

func occupy(i):
	if !secure(i):return false
	var strength=0
	for u in g.units:
		if !eligible(u) or u.p.distance_squared_to(g.gates[i].p)>=RADIUS*RADIUS:continue
		if u.team:return false
		strength+=2 if u.hero else 1
	return strength>=2

func hold_site(i,ready=true):
	if ready and occupy(i):state.hold+=1
	else:state.hold=0
	g.hold=float(state.hold)/HZ
	return state.hold>=STAND[index]*HZ

func standing():
	var records=state.posts if index==5 else state.sites
	var live=[]
	for row in records:
		if index==5:
			for tower in g.climate.towers:
				if tower.id==row.id and tower.hp>.0:
					live.append(row)
					break
		else:
			var s=town.registry.get(row.id)
			if s and s.state!="ruin" and s.hp>.0:live.append(row)
	return live

func held_gates():
	var count=0
	for gate in g.gates:
		if gate.own==1:count+=1
	return count

func shields_rival():
	# Two clear captures open the ward. Once open, a counterattack only
	# closes it after ownership of the final blue gate is actually lost.
	return !g.testing and (index!=9 or !state.shield_open or held_gates()==0)

func deflect(_site=null):
	if state.clock<state.barrier_until:return
	state.barrier_until=state.clock+3*HZ
	g.fx.ritual(g.RED,6,2.4)
	g.mixbus.spot("miss",g.RED,.38,.55,917)
	if index<9:g.inform("Protected hearth. "+headline()+".",2.86)
	else:g.inform("Hold two gates to break the shield." if !state.shield_open else "Retake one gate to break the shield.",2.86)

func banner():
	if state.alarm_until>state.clock:return state.message
	if state.vent_warning:return "Vent in %ds. Hold Crown."%ceili(float(state.next_vent-state.clock)/HZ)
	if index==9 and shields_rival():return "Enemy hearth shielded"
	return ""

func alert(text0,seconds=4,loud=false):
	# A raid warning and a vent result can share a tick. Preserve both
	# notices for the full reading window, with a single horn.
	if !loud and state.alarm_until==state.clock+5*HZ and state.message.begins_with("Raid in 14s."):
		text0=state.message+" "+text0
		seconds=5
	state.alarm_until=state.clock+seconds*HZ
	state.message=text0
	g.inform(text0,float(seconds))
	if loud:g.mixbus.fx("horn",.64,4.)
	trace(text0)

# Early orders are taught one at a time. Read the actual world so an
# existing lodge, queued recruit or early crossing never needs a replay.
func narrows_step():
	if !state.house:return "building" if project("lodge") else "lodge"
	if !state.guardian:
		for job in g.training:
			if job.role=="guardian":return "training"
		return "train"
	if !w.edits.is_empty() or (g.incantation.active() and g.incantation.pending.get("id","")=="upwell"):return "rising"
	if !w.reachable(g.BASE,g.gates[1].p):return "upwell"
	return "east"

func lodge_fraction():
	var site=project("lodge")
	return clampf(site.progress/maxf(.1,site.duration),.0,1.) if site else .0

func stage_pair():
	if !state.house:
		for s in town.sites:
			if !s.team and !s.original and s.kind=="lodge" and s.state=="ready":
				state.house=true
				break
	if !state.guardian:
		for u in g.units:
			if u.id>=state.after_id and u.role=="guardian" and u.get("home_team",u.team)==0:
				state.guardian=true
				break
	return state.house and state.guardian

func meet(camp):
	if camp.id in state.named:return
	var active=false
	var joined=false
	var position=Vector2.ZERO
	var count=0
	for person in g.omens.settlers:
		if person.camp!=camp.id:continue
		if person.state=="joined":joined=true
		if person.state=="free":
			active=true
			position+=person.p
			count+=1
	camp.active=active or joined
	if count:camp.p=position/float(count)
	# The regular camp system confirms touch or a paid Kinship. A nearby
	# column on another bank cannot be counted before recruitment.
	if joined:
		state.named.append(camp.id)
		g.fx.ritual(camp.p,4,2.4)
		alert("Camp reached. Move to West." if camps_ready() else "Camp reached. Visit another white camp.",3)

func available_camps():
	var count=0
	for camp in state.camps:
		if camp.get("active",true) or camp.id in state.named:count+=1
	return mini(2,count)

func camps_ready():
	return state.named.size()>=available_camps()

func landing():
	if state.marines.size()>=3:return true
	state.boat=false
	for ship in g.fleet.items:
		if !ship.team and !ship.air:state.boat=true
	for u in g.units:
		if u.team or u.get("trance",0) or u.role=="echo" or u.id in state.marines:continue
		if u.ship:
			var c=g.fleet.get_craft(u.ship)
			if c and !c.team and !c.air and c.p.distance_to(g.gates[3].p)>9. and u.id not in state.riders:state.riders.append(u.id)
		elif u.id in state.riders and eligible(u):
			state.riders.erase(u.id)
			if u.p.distance_to(g.gates[3].p)<10.5 and w.reachable(u.p,g.gates[3].p):
				state.marines.append(u.id)
				trace(["landed",u.id,u.p])
				if state.marines.size()==3:
					alert("The landing party is ashore. Hold Reach.",4)
					return true
	# Keep pending passenger IDs bounded even if a vessel is sunk.
	if state.clock%HZ==0:
		for id in state.riders.duplicate():
			if !g.by_id(id):state.riders.erase(id)
	return false

func vent():
	var gap=state.next_vent-state.clock
	if gap==ALERT:
		state.vent=g.gates[2].p.move_toward(w.VENT,3.8)
		for j in 18:
			var site=g.gates[2].p+Vector2.from_angle(g.gates[2].p.angle_to_point(w.VENT)+1.322*j)*4.12
			if g.rites.valid("caldera",site,1)=="":
				state.vent=site
				break
		state.vent_warning=true
		alert("Eruption in 14s. Control Crown to seal the vent.",5,true)
		g.fx.ritual(state.vent,1,3.8)
	if gap>0:return
	state.vent_warning=false
	state.next_vent+=136*HZ
	if secure(2):
		g.fx.ritual(g.gates[2].p,4,3.35)
		g.mixbus.notice("defended",g.gates[2].p)
		alert("Crown sealed the vent.",3)
		return
	if g.rites.valid("caldera",state.vent,1)=="":
		g.rites.cast("caldera",state.vent,w.VENT,1)
		state.surges+=1
		alert("Clear the vent above Crown!",4)

func circuit():
	vent()
	if !hold_site(gate_index()):return false
	var p=g.gates[gate_index()].p
	state.chain+=1
	state.hold=0
	g.hold=.0
	g.fx.ritual(p,4,3.85)
	g.mixbus.notice("scored",p)
	if state.chain>=4:return true
	alert("Flame carried. Next gate is "+g.gates[gate_index()].name+".",4)
	return false

func open_shield():
	var count=held_gates() if state.shield_open else seals()
	if !state.shield_open and count>=2:
		state.shield_open=true
		# Breaking the seal earns a single opening. Taking back a lone
		# gate later restores access without disabling their magic twice.
		rival.s.cast_after=maxf(rival.s.cast_after,g.elapsed+14.)
		g.fx.ritual(g.RED,4,3.8)
		alert("Shield down. Enemies cannot cast for 14s. Keep a gate.",5)
		g.mixbus.notice("secured",g.RED)
	elif state.shield_open and state.pins and !count:
		alert("The shield returned. Retake a gate.",4,true)
	elif state.shield_open and !state.pins and count:
		alert("You can attack the enemy hearth again.",3)
	state.pins=count

# A reservation or a climb cannot guard the village. Read both ends of
# the live assignment, so a fallen tower or a recall is not a victory.
func staffed():
	for t in g.climate.towers:
		if t.team!=0 or t.hp<=.0 or t.station!="manned" or !t.gunner:continue
		for u in g.combat.watch.crew.people(t):
			if !u.team and u.hp>.0 and u.role=="slinger" and u.id>=state.after_id and !u.trance:return true
	return false

func watch_site():
	var best=null
	var score=INF
	for t in g.climate.towers:
		if t.team!=0 or t.hp<=.0:continue
		if t.station in ["approaching","climbing"]:return t
		if t.gunner or !g.combat.watch.crew.accessible(t):continue
		var home=t.p.distance_squared_to(g.BASE)
		var rank=t.p.distance_squared_to(g.RED) if home<81. else 10000.+home
		if rank<score:
			score=rank
			best=t
	return best

func project(kind):
	for site in town.sites:
		if !site.team and site.kind==kind and site.state=="building":return site
	return null

func watch_step():
	if staffed():return "hold"
	for u in g.units:
		if u.team or u.hp<=.0 or u.role!="slinger" or u.trance:continue
		if u.reserved_watch:return "climb"
		if u.garrison:
			var seat=g.combat.watch.get_id(u.garrison)
			return "climb" if seat and seat.station=="climbing" else "return"
		if watch_site():return "post"
		if !town.hand_count[0]:return "builder"
		return "construction" if project("lookout") else "tower"
	for request in g.training:
		if request.role=="slinger":return "training"
	var full=g.player_count+g.training.size()+int(g.respawn>0)>=g.limit
	if !town.hand_count[0] and (!town.halls[0] or full):return "builder"
	if !town.halls[0]:
		return "finish" if project("hall") else "hall"
	if full:return "housing" if project("lodge") else "beds"
	return "train"

func repel():
	return state.wave>=PLAN[index].size() and state.line.is_empty() and state.orders.is_empty()

# Each completed beacon is remembered. Only a complete, uncontested watch
# advances the route. Old West-only saves already have chain=0.
func first_beacon():
	var gate=gate_index()
	if !hold_site(gate):return
	if legacy_beacon():
		completed("West is lit.")
		return
	state.chain+=1
	g.fx.ritual(g.gates[gate].p,4,3.35)
	trace(["beacon",gate,state.hold])
	if state.chain==3:
		completed("All three beacons are lit.")
		return
	state.hold=0
	g.hold=.0
	alert(g.gates[gate].name+" is lit. Light "+active_gate_name()+".",3)

func completed(code):
	state.end=true
	g.tide.ended=code
	trace(["end",code])
	g.tide.final_focus=target()
	g.finish(true)

func resolve(dt):
	if g.testing or g.state!="play" or state.end:return
	if g.hp<=.0:
		state.end=true
		g.tide.victory(1,g.BASE,"Your hearth fell.")
		return
	if index==9 and town.red_health<=.0:
		state.end=true
		g.tide.victory(0,g.RED,"The enemy hearth fell.")
		return
	match index:
		0:first_beacon()
		1:
			if hold_site(1,stage_pair()):completed("The new village holds East.")
		2:
			if repel() and staffed():completed("Both raids were turned back.")
		3:
			for camp in state.camps:meet(camp)
			if hold_site(0,camps_ready()):completed("The trail to West is safe.")
		4:
			if hold_site(3,landing()):completed("The landing party holds Reach.")
		5,7:
			if hold_site(gate_index(),standing().is_empty()):
				completed("The lookouts fell. Crown is secure." if index==5 else "The enemy shore is open.")
		6:
			if !state.opened and secure(0) and secure(1):
				state.opened=true
				state.first=state.clock
				alert("Both gates lit. The first raid is gathering.",5)
			elif state.opened and repel() and secure(0) and secure(1):completed("Both gates weathered the raids.")
		8:
			if circuit():completed("All four flames are lit.")
		9:open_shield()
	g.tide.mark=gate_index()

func schedule_squad(gate,count):
	for j in count:
		var role="guardian"
		if j==count-1 and (state.wave or index>2):role="slinger"
		if j==2 and count>=5 and index>=6:role="mender" if index>=7 else "slinger"
		state.line.append({"role":role,"gate":gate})

func raid_tick():
	var waiting=index==6 and !state.opened
	var timed=[] if waiting else PLAN[index]
	# The three gate assaults wait for the player. A camp left alone
	# for minutes is still within marching distance of the rival.
	if waiting:
		if state.clock in [166*HZ,268*HZ,331*HZ]:alert("Hearth raid in 14s. The gates are still waiting.",5,true)
		if state.clock in [180*HZ,282*HZ,345*HZ]:
			schedule_squad(-1,6 if state.clock==180*HZ else (9 if state.clock==282*HZ else 11))
			alert("Enemies march on your hearth.",4,true)
	var passed=state.clock-state.first
	if state.warn<timed.size() and passed+ALERT>=timed[state.warn][0]*HZ:
		var at=timed[state.warn]
		var where="your hearth" if at[1]<0 else g.gates[at[1]].name
		state.warn+=1
		if state.warn<timed.size() and timed[state.warn][0]==at[0]:
			where="both gates"
			state.warn+=1
		alert("Raid in 14s. Defend "+where+".",5,true)
	while state.wave<timed.size() and passed>=timed[state.wave][0]*HZ:
		var at=timed[state.wave]
		schedule_squad(at[1],at[2])
		state.wave+=1
		if state.wave>=timed.size() or timed[state.wave][0]!=at[0]:
			var destination="your hearth" if at[1]<0 else g.gates[at[1]].name
			if state.wave>1 and timed[state.wave-2][0]==at[0]:destination="both gates"
			alert("Enemies march on "+destination+".",4,true)
	if state.line.is_empty() or state.clock<state.next_spawn:return
	# Expeditionary reinforcements leave the rival village one by one.
	# Each has its own travel time, attack order, and physical risks.
	var call=state.line[0]
	var aim=g.BASE if call.gate<0 else g.gates[call.gate].p
	var start=null
	var heading=g.RED.angle_to_point(aim)
	for j in 17:
		var p=g.RED+Vector2.from_angle(heading+(.38+state.deployed*.52)+j*2.39)*(2.06+(j%3)*.51)
		if !w.passable(p) or w.altitude(p)<.29:continue
		if !w.reachable(g.RED,p):continue
		start=p
		var busy=false
		for u in g.units:
			if !u.ship and u.p.distance_squared_to(p)<.37:
				busy=true
				break
		if !busy:break
	if start==null:start=w.nearest(g.RED,9)
	state.next_spawn=state.clock+22
	if start==null:
		if !state.wave or timed.is_empty() or passed>timed[state.wave-1][0]*HZ+15*HZ:state.line.pop_front()
		return
	var unit=g.rally.red(call.role,start)
	if !unit:return
	state.line.pop_front()
	state.deployed+=1
	state.orders.append({"id":unit.id,"gate":call.gate,"born":state.clock,"blocked":0})
	g.fx.burst(unit.p,g.FIRE,.62,8,.35)
	rival.post(unit,aim,"attack" if call.gate<0 else "rally",state.deployed,true)
	trace(["raid",state.wave,unit.id,call.role,call.gate])

func pressure():
	var active={}
	for order in state.orders.duplicate():
		var u=g.by_id(order.id)
		# Trance keeps the original side. A priest's permanent conversion
		# retires the raider even if a checkpoint captured the same tick.
		if !u or u.hp<=.0 or !u.get("home_team",u.team):
			state.orders.erase(order)
			continue
		active[u.id]=true
		if !u.team or !rival.ready(u):continue
		var target0=g.BASE if order.gate<0 else g.gates[order.gate].p
		var distance=u.p.distance_to(target0)
		var accessible=w.reachable(u.p,target0)
		if accessible:order.blocked=0
		elif w.edits.is_empty():order.blocked+=24
		var stalled=order.blocked>=16*HZ
		var tired=state.clock-order.born>=111*HZ and distance>8.
		if stalled or tired:
			g.combat.unpin(u)
			rival.post(u,g.RED,"guard",order.id,true)
			state.orders.erase(order)
			if state.orders.is_empty() and state.line.is_empty():alert("The surviving raiders are withdrawing.",3)
			continue
		if !accessible:continue
		# Siege parties can commit to the hearth as a player can. Keep
		# one rear guard fighting and leave the healer free to support it.
		if order.gate<0 and u.role!="mender" and distance<10.5 and (u.id%4 or distance<4.2):
			var site=town.nearby(g.BASE,0,.01)
			if site and g.combat.lock(u,"site",site.id):continue
		if u.auto_chase or u.foe:continue
		if distance>3.32:rival.post(u,target0,"attack" if order.gate<0 else "rally",u.id,true)
	return active

func red_magic():
	var hero=rival.hero
	if !hero or !rival.ready(hero) or hero.cast>.02 or hero.delay>.0 or g.elapsed<rival.s.cast_after:return
	if index==9 and !rival.nearby.is_empty():
		# Use the ordinary paid counterspells only against a force
		# actually seen by the navigator or one of its defenders.
		rival.magic()
		if rival.s.cast_after>g.elapsed:
			state.next_magic=state.clock+10*HZ
			return
	var weak=null
	var loss=29.
	for u in rival.troops:
		if u.p.distance_squared_to(hero.p)>121.:continue
		if u.max-u.hp>loss:
			weak=u
			loss=u.max-u.hp
	if weak and rival.cast("bloom",weak.p):
		state.next_magic=state.clock+31*HZ
		return
	if index<7:return
	var nearest=196.
	var mark=null
	for u in rival.observed:
		if u.role=="echo":continue
		var d=hero.p.distance_squared_to(rival.sight_point(u))
		if d<nearest:
			nearest=d
			mark=u
	if !mark:return
	var aim=rival.sight_point(mark)
	var group=0
	for blue in rival.observed:
		if rival.sight_point(blue).distance_squared_to(aim)<15.:group+=1
	if group<2:return
	var spell="tempest" if index==9 and rival.s.motor%3==2 else "gale"
	if rival.cast(spell,aim):state.next_magic=state.clock+(36-index)*HZ

func approach_bridge():
	# Both channels start under water in the last chapter. A standing
	# army still has to walk a navigator down to its own bank and pay
	# Upwell before it can march against an untouched village.
	if state.clock<80*HZ or !w.edits.is_empty() or w.reachable(g.RED,g.BASE):return
	var hero=rival.hero
	if !hero or !rival.ready(hero) or hero.delay>.0 or hero.cast>.02:return
	if g.elapsed<rival.s.cast_after or !rival.price("upwell"):return
	for i in [1,0]:
		var crossing=g.BRIDGES[i]
		if w.altitude(crossing)>=.12:continue
		var point=w.nearest(crossing.move_toward(g.GATES[i],7.),5)
		if point==null or !w.reachable(hero.p,point):continue
		if hero.p.distance_to(crossing)>g.casting.reach(hero.p,"upwell")-.2:
			rival.post(hero,point,"bridge",0,true)
		else:
			rival.s.channel=i
			if rival.raise_crossing():trace(["bridge",i,hero.p])
		return

func red_deployment(active):
	var pool=[]
	for u in rival.troops:
		if !active.has(u.id) and !u.hero and !u.get("trance",0):pool.append(u)
	if index==9 and !rival.s.alert:approach_bridge()
	if rival.s.alert:
		# A fresh witness can draw defenders away from a gate. Split the
		# line to face the approach rather than chasing unseen orders.
		var line=pool.filter(func(u):return w.reachable(u.p,rival.s.last_known))
		var count=mini(line.size(),rival.nearby.size()+2)
		if index==9 and rival.nearby.size()>=3:
			# Meet a charge on the approach to the door. Marching beyond
			# the attackers lets a pinned siege column walk past the guard.
			var screen=g.RED.move_toward(rival.s.last_known,3.2)
			rival.assign(line,screen,line.size(),"rally",true)
		else:rival.assign(line,rival.s.last_known,count,"guard",true)
	if index<5 or pool.is_empty():return
	if g.elapsed>=rival.s.next_watch:rival.staff_lookout(pool)
	if rival.s.alert or pool.is_empty():return
	var aim=g.gates[gate_index()].p
	if index==7 and !standing().is_empty():aim=standing()[0].p
	if index==9 and state.shield_open:aim=g.RED
	var forward=1 if index==5 else 2
	if index==6 and !state.opened:forward=1
	if pool.size()>2 and w.reachable(g.RED,aim):rival.assign(pool,aim,mini(forward,pool.size()-2),"rally")
	if pool.size()>0:
		# Keep island guards on their own shore. Reissuing unreachable
		# orders would cancel a real attack and discard a combat target.
		var local=pool.filter(func(u):return w.reachable(u.p,g.RED))
		if !local.is_empty():rival.assign(local,g.RED,local.size(),"guard")

func replenish(dt):
	var enemy=rival.s
	if index>=5 and !g.by_id(enemy.hero):
		if enemy.returning<=.0:enemy.returning=preload("res://catalogue.gd").RIVAL_RETURN
		enemy.returning=maxf(.0,enemy.returning-dt)
		if enemy.returning<=.00001:
			var u=g.spawn(g.RED+Vector2(-1.43,-2.14),1,true)
			if u:
				enemy.hero=u.id
				enemy.returning=.0
				if !g.porter.home_door(u):g.fx.burst(u.p,g.FIRE,1.1)
			else:enemy.returning=2.
	if !enemy.trains.is_empty():
		enemy.trains[0].left-=dt
		if enemy.trains[0].left<=.0:rival.recruit()

func step(dt):
	if g.testing or state.end or g.state!="play":return
	state.clock+=1
	if !PLAN[index].is_empty():raid_tick()
	if index<2:return
	replenish(dt)
	if state.clock<state.next_plan:return
	state.next_plan=state.clock+24
	rival.refresh()
	var active=pressure()
	if index<5:return
	if index>=6 and state.clock>=state.next_build:
		state.next_build=state.clock+23*HZ
		if index>=7:rival.expand()
	elif index>=6 and state.clock>=state.next_train:
		state.next_train=state.clock+maxi(17,44-3*index)*HZ
		if rival.counts.people<index+3:rival.train()
	elif state.clock>=state.next_magic:
		state.next_magic=state.clock+4*HZ
		red_magic()
	if state.clock>=state.notice_at:
		state.notice_at=state.clock+4*HZ
		red_deployment(active)

func raid_label():
	if state.orders.size()==1:
		var unit=raider()
		if unit:
			var gate=state.orders[0].gate
			var p=g.BASE if gate<0 else g.gates[gate].p
			if unit.p.distance_squared_to(p)<169.:return raider_name(unit)+" by "+("home" if gate<0 else g.gates[gate].name)
	if state.line.size()+state.orders.size()>0:return "One raider left" if state.line.size()+state.orders.size()==1 else "%d raiders left"%(state.line.size()+state.orders.size())
	if state.wave<PLAN[index].size():
		var until=PLAN[index][state.wave][0]*HZ+state.first-state.clock
		return "Raid %d in %ds"%[state.wave+1,maxi(0,ceili(float(until)/HZ))]
	return "Raids repelled"

func active_gate_name():
	return g.gates[gate_index()].name

# The banner, map marker and optional mouse cue must describe the same
# action. This view is derived from the live world, including old saves.
func cue(id,heading,tip,p,tag,label):
	return {"id":id,"heading":heading,"tip":tip,"p":p,"tag":tag,"label":label}

func build_cue(id,site,name0):
	var percent=floori(100.*site.progress/maxf(.1,site.duration))
	var tip="Builders are raising the "+name0+"." if site.builders>0 else "Select builders. Right-click the frame."
	return cue(id,"Finish the "+name0,tip,site.p,"site","%d%% complete"%percent)

func builder_cue():
	if g.training.any(func(job):return job.role=="hand"):
		return cue("builder","Builder in training","Your builder is training at the hearth.",g.BASE,"site","Training")
	return cue("builder","Train a builder","Choose Builder in Train. The first needs no bed.",g.BASE,"hand","Train")

func course_cue():
	# Either channel may be used. Follow a cast on the other route too.
	# Do not impose a bridge on a party that got across another way.
	if state.shield_open:return {}
	if held_gates():
		if secure(1) and held_gates()==1:
			return cue("second","Capture a second gate","Leave a guard at East. Send a group to Crown.",g.gates[2].p,"crown","1 / 2 gates")
		return {}
	for point in g.BRIDGES:
		var approaching=g.casting.id=="upwell" and g.casting.target.distance_squared_to(point)<4.
		var spell=g.incantation.pending
		var chanting=spell.get("id","")=="upwell" and spell.p.distance_squared_to(point)<4.
		if approaching or chanting:
			return cue("last","Raise the crossing","Your Navigator is on the way." if approaching else "Upwell is underway.",point,"ripple","Upwell")
	for edit in w.edits:
		var p=Vector2(edit[2])*.5
		for point in g.BRIDGES:
			if p.distance_squared_to(point)<4.:
				return cue("last","Let the ground rise","The road is rising.",point,"ripple","Upwell")
	if !w.edits.is_empty():return {}
	# The eastern path connects to West via Crown. Prefer its near end
	# when the player chose to raise this crossing first.
	if w.altitude(g.BRIDGES[1])>=.13 and w.altitude(g.BRIDGES[0])<.13 and w.reachable(g.BASE,g.gates[1].p):
		return cue("last","Capture East","Drag over your fighters. Right-click East.",g.gates[1].p,"east","0 / 2 gates")
	if w.reachable(g.BASE,g.gates[0].p) or w.reachable(g.BASE,g.gates[1].p):return {}
	for u in g.units:
		if !u.team and eligible(u) and u.p.distance_squared_to(g.BASE)>196. and w.reachable(u.p,g.gates[0].p):return {}
	return cue("last","Raise a crossing","Magic, Powers, Upwell. Click the gold ripple.",g.BRIDGES[0],"ripple","Powers")

func transport(air):
	var best=null
	for c in g.fleet.items:
		if c.team or c.air!=air or c.hp<=.0:continue
		if !best or c.passengers.size()>best.passengers.size() or (c.passengers.size()==best.passengers.size() and c.waiting.size()>best.waiting.size()):best=c
	return best

func crown_party():
	var p=g.gates[2].p
	if !w.edits.is_empty():return occupy(2)
	if w.reachable(g.BASE,p):return true
	var strength=0
	for u in g.units:
		if u.team or !eligible(u) or u.p.distance_squared_to(p)>121. or !w.reachable(u.p,p):continue
		strength+=2 if u.hero else 1
		if strength>=2:return true
	return false

func travel_cue(air):
	var shore=g.gates[2 if air else 3].p
	if air:
		if !standing().is_empty() or crown_party():return {}
	elif state.marines.size()>=3:return {}
	var c=transport(air)
	if !c:
		if !air:return cue("reach","Launch a skiff","Choose Skiff in Build. Click water by the beach.",g.BASE.move_toward(shore,9.2),"skiff","Build")
		if !town.halls[0]:
			if !town.hand_count[0]:return builder_cue()
			var hall=project("hall")
			if hall:return build_cue("balloon",hall,"hall")
			return cue("balloon","Build a hall","Choose Hall in Build. Click a clearing near home.",g.BASE,"hall","Build")
		return cue("silk","Launch a balloon","Choose Balloon in Build. Click a clearing near home.",g.BASE,"airship","Build")
	var needed=2 if air else 3-state.marines.size()
	var aboard=0
	for uid in c.passengers:
		if uid not in state.marines:aboard+=1
	var board="basket" if air else "crew"
	var move="lift" if air else "skiff"
	var where="Crown" if air else "Reach"
	var destination="crown" if air else "reach"
	var label="%d / %d aboard"%[mini(needed,aboard),needed]
	if c.has("raise"):return cue(board,"The balloon is being raised" if air else "The skiff is being built","Your people can board as soon as it is ready.",c.p,"boat",label)
	if c.phase=="unloading" and c.p.distance_squared_to(shore)<121.:
		return cue(move,"Land at "+where,"Wait for your people to step ashore.",shore,destination,"Landing")
	if c.phase=="boarding" and (!c.waiting.is_empty() or c.boarding>.0):
		return cue(board,"Board the balloon" if air else "Board the skiff","Wait for your people to climb aboard.",c.p,"boat",label)
	if c.phase=="moving" and c.drop!=null and c.drop.distance_squared_to(shore)<121. and aboard>0:
		return cue(move,"Land at "+where,"Follow the balloon to Crown." if air else "Follow the skiff to Reach.",shore,destination,"In flight" if air else "Under sail")
	if aboard<needed:
		var count=needed-aboard
		var what="basket" if air else "sail"
		var tip="Select %d people. Right-click the %s."%[count,what] if count>1 else "Select one more person. Right-click the "+what+"."
		return cue(board,"Board the balloon" if air else "Board the skiff",tip,c.p,"boat",label)
	return cue(move,"Fly to Crown" if air else "Sail to Reach","Click the balloon. Right-click land beside Crown. They step out there." if air else "Click the skiff. Right-click the beach beside Reach.",shore,destination,label)

func instruction():
	match index:
		1:
			var step0=narrows_step()
			if step0 in ["lodge","building"] and !town.hand_count[0]:return builder_cue()
			if step0=="building":return build_cue("yard",project("lodge"),"lodge")
			if step0=="training":return cue("recruit","Guardian in training","Your guardian is training at the hearth.",g.BASE,"site","Training")
			if step0=="train" and g.player_count+g.training.size()+int(g.respawn>0)>=g.limit:
				if !town.hand_count[0]:return builder_cue()
				var house=project("lodge")
				if house:return build_cue("yard",house,"lodge")
				return cue("yard","Build a lodge","Choose Lodge in Build to make room for a guardian.",g.BASE,"lodge","Beds full")
		2:
			if raider():return {}
			match watch_step():
				"builder":return builder_cue()
				"finish":return build_cue("watch",project("hall"),"hall")
				"housing":return build_cue("beds",project("lodge"),"lodge")
				"construction":return build_cue("tower",project("lookout"),"lookout")
				"training":return cue("trainbow","Archer in training","Your archer is training at the hearth.",g.BASE,"site",raid_label())
				"climb":
					var site=watch_site()
					if site:return cue("post","Post an archer","Wait for the gold chevron over the lookout.",site.p,"site",raid_label())
		4,5:return travel_cue(index==5)
		9:return course_cue()
	return {}

func headline():
	var task=instruction()
	if task:return task.heading
	if last_raider():return "Stop the last raider"
	match index:
		0:return "Light West to finish" if legacy_beacon() else "Light "+active_gate_name()
		1:
			match narrows_step():
				"lodge":return "Build a lodge"
				"building":return "Finish the lodge"
				"train":return "Train a guardian"
				"training":return "Guardian in training"
				"upwell":return "Raise a crossing"
				"rising":return "Let the ground rise"
		2:return WATCH[watch_step()][0]
		3:
			if !camps_ready():return "Visit a white camp" if state.named.is_empty() else "Visit the next white camp"
		5:
			if !standing().is_empty():return "Destroy the marked lookout"
		6:
			if !state.opened:return "Capture "+active_gate_name()
			if !repel():return "Repel three raids"
			return "Retake "+active_gate_name()
		7:
			if !standing().is_empty():return "Destroy the marked lodge"
		9:
			if !state.shield_open:return "Capture a gate" if !seals() else "Capture a second gate"
			if shields_rival():return "Retake a gate"
			return "Destroy the enemy hearth"
	return "Hold "+active_gate_name()

func progress():
	if index==2:return raid_label()
	var task=instruction()
	if task:return task.label
	match index:
		1:
			match narrows_step():
				"lodge":return "Build"
				"building":return "%d%% complete"%floori(lodge_fraction()*100.)
				"train":return "Train"
				"training":return "At the hearth"
				"upwell":return "Powers"
				"rising":return "Upwell"
		3:
			if !camps_ready():return "%d / %d camps"%[state.named.size(),available_camps()]
		5,7:
			var count=standing().size()
			if count:return "%d targets left"%count if count>1 else "One target left"
		6:
			if state.opened and !repel():return raid_label()
			return "%d / 2 gates"%(int(secure(0))+int(secure(1)))
		9:
			if shields_rival():return "%d / %d gates"%[seals(),1 if state.shield_open else 2]
			return "Enemy hearth %d%%"%ceili(town.red_health*100./480.)
	var seconds=floori(float(state.hold)/HZ)
	if index==8:return "%d/4   %ds / %ds"%[mini(state.chain+1,4),seconds,STAND[index]]
	return "%ds / %ds"%[seconds,STAND[index]]

func defended():
	var raids=PLAN[index].size()
	if !raids:return .0
	if repel():return 1.
	var active=0
	for order in state.orders:active+=1
	var sent=0
	for i in state.wave:sent+=PLAN[index][i][2]
	var total=0
	for group in PLAN[index]:total+=group[2]
	return clampf(float(sent-active-state.line.size())/maxi(1,total),.0,.97)

func ratio():
	if state.end and g.state=="won":return 1.
	var held=clampf(float(state.hold)/maxi(1,HZ*STAND[index]),.0,1.)
	match index:
		0:return held
		1:
			match narrows_step():
				"building":return lodge_fraction()
				"east":return held
			return .0
		2:return .75*defended()+(.25 if staffed() else .0)
		3:return (mini(2,state.named.size())+held)/float(1+maxi(1,available_camps()))
		4:return (.18 if state.boat else .0)+.16*mini(3,state.marines.size())+.34*held
		5,7:return (2.-standing().size()+held)/3.
		6:
			var share=.5*(int(secure(0))+int(secure(1)))
			return .25*share if !state.opened else .25+.57*defended()+.18*share
		8:return minf(1.,(state.chain+held)/4.)
		9:return .17*mini(seals(),2) if !state.shield_open else .34+.66*clampf(1.-town.red_health/480.,.0,1.)
	return held

# Choose the same exposed opponent for the map, the banner and Y. The
# ally or gate must actually be near an approaching party. Camera position
# is deliberately irrelevant, since Y is how the player finds that party.
func raider():
	if index not in [2,6] or state.end or (index==6 and !state.opened):return null
	if !state.line.is_empty() or !state.orders.size() or state.orders.size()>2:return null
	var mark=null
	var best=INF
	for order in state.orders:
		var u=g.combat.resolve("unit",order.id)
		if !u or !u.team or u.veil or u.trance or u.ragdoll or u.air>.0 or u.debark>.0:continue
		var place=g.BASE if order.gate<0 else g.gates[order.gate].p
		var d=u.p.distance_squared_to(place)
		var known=d<=169. and (order.gate<0 or g.gates[order.gate].own==1)
		if !known:
			for ally in g.units:
				if ally.team or ally.hp<=.0 or ally.ship or ally.drown>.0 or ally.home_phase:continue
				if u.p.distance_squared_to(ally.p)<=144.:
					known=true
					break
		if !known or d>best or (d==best and mark and u.id>mark.id):continue
		best=d
		mark=u
	return mark

func last_raider():
	return state.orders.size()==1 and state.wave==PLAN[index].size() and raider()!=null

func raider_name(u):
	return "Archer" if u.role=="slinger" else ("Mender" if u.role=="mender" else "Guardian")

func target():
	var step0=instruction()
	if step0:return step0.p
	var foe=raider()
	if foe:return foe.p
	match index:
		1:
			match narrows_step():
				"building":return project("lodge").p
				"lodge","train","training":return g.BASE
				"upwell","rising":return g.BRIDGES[1]
		2:
			var task=watch_step()
			if task in ["post","climb"]:
				var tower=watch_site()
				if tower:return tower.p
			if task=="finish":return project("hall").p
			if task=="housing":return project("lodge").p
			if task=="construction":return project("lookout").p
			return g.BASE
		3:
			if !camps_ready():
				for site in state.camps:
					if site.id not in state.named and site.get("active",true):return site.p
		5,7:
			var left=standing()
			if !left.is_empty():return left[0].p
		9:
			if !shields_rival():return g.RED
	return g.gates[gate_index()].p

func hint():
	var task=instruction()
	if task:return task.tip
	var enemy=raider()
	if enemy:
		var name0=raider_name(enemy).to_lower()
		if state.orders.size()==1:return "Click the objective above. Right-click the marked "+name0+" with your fighters selected."
		return "Click the objective above. Right-click the marked raider or cast Skyfire."
	match index:
		0:
			if occupy(gate_index()):return "Leave two people inside the ring until the beacon lights."
			if state.chain==0:return "Hold the left mouse button and drag around your people. Right-click West on the map."
			if state.chain==1:return "Right-click Crown on the map. Your fighters will attack its guard as they approach."
			return "Drag over your fighters and right-click East. Heal in Powers gives them health back."
		1:
			match narrows_step():
				"lodge":return "Choose Lodge in Build. Click open ground near your hearth."
				"building":return "Builders walk to the site. To send more, click the timber count and right-click the lodge."
				"train":return "Click Guardian in Train."
				"training":return "Watch the hearth for your new guardian."
				"upwell":return "Click the objective to find the crossing. Choose Upwell in Powers and click the gold ripple."
				"rising":return "Wait for dry ground to connect the two banks."
			return "Drag over your fighters and right-click East on the map. Leave two inside the ring."
		2:return WATCH[watch_step()][1]
		3:
			if !camps_ready():return "Click a fighter. Right-click a white dot on the map. Walk up to the settlers to recruit for free."
		4:return "Keep two people inside the ring at Reach. Your Navigator counts as two."
		5:
			if !standing().is_empty():return "Drag over your fighters and right-click the marked lookout."
			return "Keep two people inside the ring at Crown. Your Navigator counts as two."
		6:
			if !state.opened:return "Drag over a group and right-click "+active_gate_name()+" on the map."
			return "Send your fighters to "+active_gate_name()+"." if repel() else "Defend your gates against the raiders."
		7:
			if !standing().is_empty():return "Choose Tsunami in Rites. Aim at the marked lodge from dry land."
		8:return "Send your group to "+active_gate_name()+". Leave two inside the ring until the flame catches."
		9:
			if !state.shield_open:return "Drag over your fighters. Right-click the marked gate." if !seals() else "Keep one gate blue while capturing a second to break the shield."
			if shields_rival():return "Retake 1 gate to break the shield again. Only the first break stops enemy spells."
			return "Keep one gate blue. Drag over your fighters and right-click the enemy hearth."
	return "Keep 2 people inside the blue ring. Drive enemies out. Your Navigator counts as 2."

func visit():
	var p=target()
	g.tracking=false
	g.focus=p
	var task=instruction()
	var tag=task.get("tag","")
	g.zoom=14. if tag=="ripple" else (16. if tag=="boat" else 23.)
	g.bearing=-PI*.5 if tag=="ripple" else .0
	g.marking=1.1
	g.clickmark=p
	g.mixbus.fx("click",.28)
	g.inform(hint(),4.7)
