extends RefCounted

# A Navigator does not simply come back. Her light leaves the body, crosses
# the island, circles the hearth and is given a shape again. Whoever struck
# her down keeps a quarter of the Light she was holding.
const SHARE=.25
const HUSH=560
const WAKE=70
const PUSH=3.3
var g
var o
# One row a side: {p,h,at,took,back,home}
var rows=[]

func _init(game,owner_ref):
	g=game
	o=owner_ref
	for r in g.tribes.n:rows.append({})

func door(side):
	if g.shared:return g.tribes.place(side,Vector2(1.97,-1.7))
	return g.BASE+Vector2(1.97,-1.7) if !side else g.RED+Vector2(-1.43,2.38)

func fell(u):
	if !u.hero or u.get("mustered",false):return
	var side=u.team
	# The people of a beaten tribe fall with it: nobody comes back.
	if g.shared and !g.tribes.alive(side):return
	var took=.0
	# Drowning alone feeds nobody. Someone has to be there to take it.
	if g.shared:
		took=robbed(u)
	elif g.tide and g.stage_index<0 and u.drown<=.0:
		var near=false
		for v in g.units:
			if v.team!=side and v.hp>.0 and v.p.distance_squared_to(u.p)<196.:
				near=true
				break
		if near:
			if !side:
				took=g.mana*SHARE
				g.mana-=took
				g.tide.rival.s.light=minf(150.,g.tide.rival.s.light+took)
			else:
				took=g.tide.rival.s.light*SHARE
				g.tide.rival.s.light-=took
				g.mana=minf(150.,g.mana+took)
	rows[side]={"p":u.p,"at":g.tick_count,"took":took,"back":-1,"home":door(side)}
	g.climate.flash=maxf(g.climate.flash,.3)
	g.shake.hit("quake",u.p,.4)
	if g.shared:return
	if side:
		g.inform("The enemy Navigator has fallen."+("   /   You take %d of their Light"%roundi(took) if took>=1. else ""),4.5)
	elif took>=1.:
		g.inform("Your Navigator is on her way back. The enemy took %d of your Light."%roundi(took),5.)
	else:g.inform("Your Navigator is on her way back. Hold the hearth for 14 seconds.",5.)

# With several tribes the Light goes to the nearest enemy who stands there.
func robbed(u)->float:
	var thief=null
	var near=196.
	if u.drown<=.0:
		for v in g.units:
			if !g.tribes.is_enemy(v.team,u.team) or v.hp<=.0 or v.role=="echo":continue
			var d=v.p.distance_squared_to(u.p)
			if d<near:
				near=d
				thief=v
	var home=g.tribes.tribe(u.team)
	var took=home.mana*SHARE if thief else .0
	home.mana-=took
	var text="Your Navigator is on her way back. Hold the hearth for 14 seconds."
	if thief:
		var other=g.tribes.tribe(thief.team)
		other.mana=minf(150.,other.mana+took)
		g.tribes.tell(thief.team,"%s's Navigator has fallen.   /   You take %d of their Light"%[g.tribes.NAMES[u.team],roundi(took)],4.5)
		text="Your Navigator is on her way back. %s took %d of your Light."%[g.tribes.NAMES[thief.team],roundi(took)]
	g.tribes.tell(u.team,text,5.)
	return took

func returned(u):
	var side=u.team
	var row=rows[side]
	if row.is_empty():row={"p":u.p,"at":maxi(0,g.tick_count-HUSH),"took":.0,"back":-1,"home":door(side)}
	row.back=g.tick_count
	row.home=u.p
	rows[side]=row
	u.stun=maxf(u.stun,.5)
	# She arrives like a wave. Raiders at the hearth are thrown off it.
	for v in g.units.duplicate():
		if g.tribes.is_ally(v.team,side) or v.ship or v.garrison or v.hp<=.0 or v.ward:continue
		var at=g.bodies.target_point(v)
		if at.distance_to(u.p)>PUSH:continue
		if g.bodies.burst(v,u.p,4.4,1.,.6,"shove"):g.hurt(v,8.,false,(at-u.p).normalized(),"magic")
	g.shake.hit("skyfire",u.p,.6)
	g.mixbus.spot("heal",u.p,.8,.3)
	g.mixbus.spot("chorus",u.p,.5,.3)

func step():
	for side in rows.size():
		var row=rows[side]
		if row.is_empty():continue
		if row.back>=0 and g.tick_count-row.back>WAKE:rows[side]={}
		elif row.back<0 and g.tick_count-row.at>4000:rows[side]={}

func pack():
	return {} if rows.all(func(row):return row.is_empty()) else {"rev":1,"rows":rows.duplicate(true)}

static func valid(d,tick):
	if !(d is Dictionary):return false
	if d.is_empty():return true
	const F=preload("res://save_omens.gd")
	if d.get("rev")!=1 or !(d.get("rows") is Array) or d.rows.size()!=2:return false
	for r in d.rows:
		if !(r is Dictionary):return false
		if r.is_empty():continue
		if !F.point(r.get("p")) or !F.point(r.get("home")) or !F.integer(r.get("at"),0,tick) or !F.integer(r.get("back"),-1,tick) or !F.real_number(r.get("took")):return false
	return true

func restore(d):
	rows=[{},{}] if d.is_empty() else d.rows.duplicate(true)
