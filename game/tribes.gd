extends RefCounted

# One record for every tribe, by row. In a free match and in a mission row 0 is
# the player and row 1 the rival, as before. In a shared match there are two to
# four, all of them alike.
#
# Four different things: the seat (a line to a person, net/match_link.gd), the
# row (a place at the table and the tribe number in the world), the colour
# (belongs to the row) and the alliance (who is with whom). Rules ask is_ally,
# is_enemy, led and tribe(row), never "team==0".
#
# g.row is the tribe that an order or a part of a step is about right now.
# g.mana, g.leader, g.hp, g.training, g.casting and the like are its values.
# Between the steps it is g.me, the tribe of the player at this PC: that is what
# the interface shows. A step begins with row 0 on every PC and never asks for
# g.me, except to decide what is said and heard here.
const A=preload("res://catalogue.gd")
const Planet=preload("res://globe.gd")
const Edge=preload("res://net/gate_edge.gd")
const NAMES=["Azure","Ember","Fern","Ochre"]
const COLORS=[Color("#6697fc"),Color("#ff5947"),Color("#4fd67a"),Color("#ffc44d")]
# The same colours for cloth and paint, as the shaders want them.
const BANNER=[Vector3.ZERO,Vector3.ZERO,Vector3(.03,.175,.05),Vector3(1.,.53,.008)]

class Tribe extends RefCounted:
	var row=0
	var home=Vector2.ZERO
	var home_node             # the hearth as it stands in the world
	var hp=480.               # of the hearth
	var mana=96.              # Light
	var leader                # the Navigator
	var respawn=0.            # seconds until the Navigator is back
	var training=[]
	var ready_time=A.fresh()  # cooldowns
	var regen=0.
	var limit=12              # beds
	var player_count=0
	var ranked=0              # gates
	var edge=0                # gates of its whole alliance in a shared match (net/gate_edge.gd)
	var dead=0
	var lost=0
	var home_flash=0.
	var alarm_until=-1        # an ally under attack blinks on the small map until this tick, for g.me only
	var alarm_hp=480.
	var few=false             # he had ten people once
	var told_few=false
	var casting
	var incantation
	var home_guard
	var out=-1.               # when the hearth fell, below zero: still in
	var beaten_by=-1

var g
var list=[]
var n=2
var now
var side=[0,1,2,3,-1]         # row -> alliance; side[-1] is for wolves and what belongs to nobody

func _init(game):
	g=game
	fresh()

# A new world. alliances: only in a shared match.
func fresh(count=2,alliances=[]):
	n=count
	alarm_next=0
	list=[]
	side=[0,1,2,3,-1]
	for r in n:
		var t=Tribe.new()
		t.row=r
		t.home=[Planet.DEFAULT_BASE,Planet.DEFAULT_RED,Vector2.ZERO,Vector2.ZERO][r]
		list.append(t)
		if !alliances.is_empty():side[r]=int(alliances[r])
	g.row=0
	now=list[0]

func act(row:int):
	g.row=row
	now=list[row]

func tribe(row:int):return list[row]

# For the loops of a step: the next row takes its turn, unless it is beaten.
func turn(row:int)->bool:
	act(row)
	return now.out<.0

func is_ally(a:int,b:int)->bool:return side[a]==side[b]
# Wolves and people without a tribe (row -1) are nobody's enemy here.
func is_enemy(a:int,b:int)->bool:return a>=0 and b>=0 and side[a]!=side[b]

# A tribe that is led by orders, with a Navigator, beds and wages like ours.
# In single player that is row 0 only: the rival has rules of its own.
func led(row:int)->bool:return row>=0 if g.shared else row==0

const BEATEN="Your tribe is beaten."
func alive(row:int)->bool:return row>=0 and row<n and list[row].out<.0

# Everything that is told and heard only by the player it is about.
func here(row:int)->bool:return row==g.me

func fallen_hearth(p:Vector2)->bool:
	for t in list:
		if t.out>=.0 and t.home.distance_squared_to(p)<.36:return true
	return false

func at_home(p:Vector2)->int:
	for t in list:
		if p==t.home:return t.row
	return -1

func nearest(p:Vector2)->int:
	var best=0
	for t in list:
		if p.distance_squared_to(t.home)<p.distance_squared_to(list[best].home):best=t.row
	return best

# --- gates: own is 1 or -1 in single player. In a shared match gate.row holds
# the owner, and own is only how the local player sees it -----------------------

func gate_owner(gate)->int:
	if g.shared:return gate.row
	return 0 if gate.own==1 else (1 if gate.own==-1 else -1)

func holds(row:int,gate)->bool:return gate_owner(gate)==row

# The colour of a gate on the chart and in the panels. One that nobody has is
# pale grey: gold and brown are too near to the fourth tribe.
const FREE=Color("dfe5e8")
func gate_ink(gate)->Color:return COLORS[gate.row] if gate.row>=0 else FREE

func color(row:int)->Color:return COLORS[row] if row>=0 and row<4 else g.GOLD

# --- words for the player at this PC -------------------------------------------

# How another tribe is called on screen.
func called(row:int)->String:return NAMES[row] if g.shared and row>=0 else "Enemy"

func mine(row:int)->bool:return row==g.me
# Somebody to attack, seen from this PC. The rival has row 1 in single player.
func foe(row:int)->bool:return is_enemy(g.me,row)
func friend(row:int)->bool:return row!=g.me and row>=0 and is_ally(g.me,row)

# Whose gate it is.
func holder(gate,none="Open",ours="Ours",theirs="Enemy")->String:
	if !g.shared:return ours if gate.own>0 else (theirs if gate.own<0 else none)
	if gate.row<0:return none
	return ours if gate.row==g.me else NAMES[gate.row]+(", ally" if friend(gate.row) else "")

# --- places: turned with the land of a shared map, so that all start alike ---

# An offset from the hearth of row, as the village of row 0 in a free match has it.
func place(row:int,offset:Vector2)->Vector2:return g.near_home(row,offset)

func way(row:int,offset:Vector2)->Vector2:
	return Planet.SharedMaps.facing(g.world.match_map,row,offset) if g.world and !g.world.match_map.is_empty() else offset

# The angle of a building that would stand at `angle` in the village of row 0.
func bearing(row:int,angle:float)->float:
	if g.world.match_map.is_empty():return angle
	return PI*.5-way(row,Vector2.from_angle(PI*.5-angle)).angle()

# --- people ------------------------------------------------------------------

# Whose bed somebody sleeps in: Trance only borrows people.
func root(u)->int:return int(u.get("home_team",u.team))

func fell(u):
	var from=root(u)
	if g.shared:
		if from>=0 and u.role!="echo":
			list[from].player_count-=1
			list[from].lost+=1
		return
	list[0].dead+=int(from==1)
	if from==0 and !u.get("mustered",false):list[0].player_count-=1

# --- words and sounds for the player of one tribe only -------------------------

# place: where it happens, a click on the line goes there.
func tell(row:int,text:String,seconds=3.,place=null):
	var was=g.row
	act(row)
	g.inform(text,seconds)
	if place!=null and g.notice==text:g.notice_at=place
	act(was)

# An ally in trouble is told once in half a minute, with the place to click on.
# For the player at this PC only: nothing here is a rule or part of the match.
const ALARM_REST=1200        # ticks
const ALARM_R=18.            # as net/bot.gd, where the computers decide to help
var alarm_next=0
func watch_allies():
	if !alive(g.me):return
	var now0=g.tick_count
	for t in list:
		if t.row==g.me or t.out>=.0 or !is_ally(t.row,g.me):continue
		var threat=.0
		var people=0
		for u in g.units:
			if u.hp<=.0:continue
			if u.team==t.row:
				if u.role!="echo":people+=1
			elif is_enemy(u.team,t.row) and u.role not in ["hand","echo"] and !u.ship and !u.garrison and !u.get("veil",false) and u.p.distance_squared_to(t.home)<ALARM_R*ALARM_R:
				threat+=(2. if u.hero else (.7 if u.role=="mender" else 1.))*clampf(u.hp/u.max,.25,1.)
		var hurt=t.hp<t.alarm_hp-.01
		t.alarm_hp=t.hp
		if people>=10:t.few=true
		if threat<1.8 and !hurt:continue
		t.alarm_until=now0+120
		var few=t.few and people<10 and !t.told_few
		# Our own hearth comes first, and a fresh line is not wiped away.
		if now0<alarm_next or list[g.me].home_flash>.0:continue
		alarm_next=now0+ALARM_REST
		if few:t.told_few=true
		tell(g.me,("Your ally %s has only %d people left. Click here to help."%[NAMES[t.row],people]) if few else "Your ally %s is under attack. Click here to look."%NAMES[t.row],5.,t.home)
		say(g.me,"watch",true)

func goal()->String:
	return "Break every enemy hearth, or hold all gates for %d seconds."%int(g.tide.KEEP)

func say(row:int,line:String,urgent=false):
	if g.shared and row!=g.me:return
	# Inside a step nobody acts, and mix.gd deaf() would take it for another tribe's.
	var was=g.row
	act(row)
	g.mixbus.say(line,urgent)
	act(was)

# A list with one value for every tribe: [0,0] in single player.
func row_of(value)->Array:
	var out=[]
	for r in n:out.append(value.duplicate() if value is Array or value is Dictionary else value)
	return out

# How fast this tribe trains and builds: gates help in a shared match.
func pace(row:int)->float:return Edge.speed(list[row]) if g.shared and row>=0 else 1.

# Free beds.
func room(row:int)->int:
	var t=list[row]
	return t.limit-t.player_count-t.training.size()-int(t.respawn>.0)

# pair: the old light blue and red of an effect.
func glow(row:int,pair)->Color:return pair[row] if row>=0 and row<2 else color(row)

# Something at home was hit: whoever stands about there runs to help.
func alarm(row:int,p:Vector2):
	if !led(row):return
	var was=g.row
	act(row)
	if g.home_guard:g.home_guard.alarm(p)
	act(was)

# The same for somebody who is shot at out of a balloon.
func alarm_air(row:int,p:Vector2,c):
	if !led(row):return
	var was=g.row
	act(row)
	if g.home_guard:g.home_guard.alarm_air(p,c)
	act(was)

# Does a blow of by leave team whole? friendly: it strikes its own as well, the
# great wave for example, but even then never an ally.
func spares(by:int,team:int,friendly=false)->bool:
	return is_ally(by,team) and (!friendly or by!=team)
