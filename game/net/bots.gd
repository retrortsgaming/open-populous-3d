extends RefCounted

# The computer players of a shared match, by row. Every PC runs all of them on
# the same step, from the state of the world and from what they remember, so
# nothing about them travels through the link. A row gets one at the start (the
# room says so) or later, when its player has left for good (link.takeovers).
# They give the same orders as a person, through orders.gd, at the same prices.
#
# Never read here or in bot*.gd: g.me, gate.own, gate.v, camera, selection,
# settings, the clock of this PC, randi(). Whoever is sorted is sorted down to
# the id.
const Bot=preload("res://net/bot.gd")
const EVERY=16  # steps between two thoughts of one tribe, each tribe at its own step
const START=40  # nobody acts in the first second
# What the host picks in the room. All pay the same; the slower one thinks and
# grows more slowly, comes later and in smaller numbers, and knows fewer powers.
#  pace    seconds between two looks at the same matter, times this
#  folk    how many people it wants
#  first   when the first war party sets out, then every  raid  seconds. Everybody
#          begins with four builders and has to raise a village and an army by then
#  siege   from here on it goes for a hearth
#  errands groups on the way to gates at the same time
#  pray    when it first sends people to a landmark, then every so many seconds
#  cast    seconds between two powers, tricks: how many of them it knows
const LEVELS={
	"easy":{"pace":2.1,"folk":30,"first":490.,"raid":190.,"siege":870.,"last":690.,"errands":1,"cast":21.,"tricks":1,"boats":1,"nerve":1.45,"pray":[420.,300.],"hands":4},
	"normal":{"pace":1.2,"folk":46,"first":295.,"raid":125.,"siege":540.,"last":390.,"errands":2,"cast":11.,"tricks":2,"boats":2,"nerve":1.25,"pray":[260.,170.],"hands":5},
	"hard":{"pace":.8,"folk":60,"first":210.,"raid":85.,"siege":405.,"last":.0,"errands":3,"cast":6.5,"tricks":3,"boats":3,"nerve":1.1,"pray":[170.,80.],"hands":6}}
const WORDS={"easy":"Easy","normal":"Normal","hard":"Hard"}
const RULE="computer" # the word in the rules of the room
var g
var level="normal"
var list=[null,null,null,null]

func _init(game,setup:Dictionary):
	g=game
	level=named(setup.get("rules",{}))
	var bots=setup.get("bots",[])
	var seats=setup.get("seats",[])
	for r in mini(4,bots.size()):
		if bots[r] and (r>=seats.size() or seats[r]<0):list[r]=true # made when the world stands

static func named(rules:Dictionary)->String:
	var word=str(rules.get(RULE,"normal"))
	return word if LEVELS.has(word) else "normal"

func leads(r:int)->bool:return r>=0 and r<4 and list[r]!=null

# The player of this row has left. The tribe goes on as it stands. Never a
# second leader for a row, and none for a tribe that is beaten.
func take(r:int):
	if leads(r) or !g.tribes.alive(r):return
	list[r]=Bot.new(g,self,r,LEVELS[level],true)
	g.orders.minded[r]=[] # nobody looks at these people any more
	g.tribes.tell(g.me,"The computer now leads the %s tribe."%g.tribes.NAMES[r],6.)

func step(n:int):
	if n<START or g.state!="play":return
	for r in g.tribes.n:
		if list[r]==null or n%EVERY!=r*4:continue
		if !g.tribes.alive(r):
			list[r]=null
			continue
		if list[r] is bool:list[r]=Bot.new(g,self,r,LEVELS[level],false)
		list[r].think()

# Is an allied computer already on its way to this gate, or waiting there?
func reserved(row:int,i:int)->bool:
	for r in g.tribes.n:
		if r==row or !(list[r] is RefCounted) or !g.tribes.is_ally(r,row):continue
		if list[r].s.errands.any(func(e):return e.i==i) or list[r].s.war.phase!="rest" and list[r].s.war.gate==i:return true
	return false

# Is an allied computer already kneeling there, or on its way?
func praying(row:int,id:int)->bool:
	for r in g.tribes.n:
		if r!=row and list[r] is RefCounted and g.tribes.is_ally(r,row) and list[r].s.kneel.id==id:return true
	return false

# For the world mark: what they remember has to be the same everywhere too.
func stamp()->Array:
	var out=[]
	for r in 4:
		var b=list[r]
		if b is RefCounted:out.append_array([r,b.s.orders,b.s.war.phase,b.s.war.ids,b.s.errands.size(),b.s.trips.size(),b.s.kneel.id,b.s.kneel.ids])
	return out
