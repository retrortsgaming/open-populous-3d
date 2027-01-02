extends RefCounted

# A spell that is clicked while the Navigator cannot cast for a moment: another spell
# is still on its way, she was knocked over, she climbs into a balloon. Her magic stays
# lit, the click is kept and sent the moment she can cast again. It is an ordinary
# order then, so nothing here is a rule. This PC only.
const A=preload("res://catalogue.gd")
const MOST=14.     # seconds a click is kept
var g
var id=""
var p=Vector2.ZERO
var until=0

func _init(game):g=game

# Why she cannot cast this moment, "" if she can: one reason for each thing that
# can hold her. Walking to a boat or a balloon is none, she stops and casts.
static func why(u,chant=null)->String:
	if u==null:return ""
	if u.home_phase:return "Your Navigator is on her way home."
	if chant and chant.active():return "Your Navigator is still casting."
	if u.ship and u.ride<1.:return "Your Navigator is climbing aboard."
	if u.drown>0.:return "Your Navigator is in the water."
	if u.garrison:return "Your Navigator is in a lookout. Click it and press U to call her down."
	if u.debark>0.:return "Your Navigator is getting out. One moment."
	if u.ragdoll or u.air>0.:return "Your Navigator is in the air. Wait until she lands."
	if u.stun>0.:return "Your Navigator is stunned, %d s."%maxi(1,ceili(u.stun))
	return ""

func brief(said:String)->bool:
	var u=g.leader
	return g.row==g.me and u!=null and u.hp>0. and g.respawn<=0. and said!="" and said==why(u,g.incantation)

# The spell may be chosen already.
func soon(what:String,said:String)->bool:
	return A.ACTIONS.has(what) and A.ACTIONS[what].kind=="spell" and brief(said)

func keep(what:String,at:Vector2,said:String)->bool:
	if !soon(what,said):return false
	id=what
	p=at
	until=g.tick_count+int(MOST*40.)
	g.armed=""
	g.inform("%s    /    Your Navigator casts it in a moment"%A.ACTIONS[id].title,2.2)
	g.mixbus.fx("click",.45)
	return true

func frame():
	if id=="":return
	# Another spell in the hand, or too late: the player has moved on.
	if g.armed!="" or g.tick_count>until or g.leader==null or g.leader.hp<=0. or g.respawn>0.:
		id=""
		return
	if why(g.leader,g.incantation)!="":return
	var what=id
	id=""
	if what=="slack":
		g.arm(what)
		return
	g.armed=what
	g.invoke(p)
	g.armed=""
