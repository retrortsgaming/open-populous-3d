extends "res://kinds/base.gd"

# Slack water. The sea has stopped, and everyone who can still stand goes up
# to the stone: two half circles, a breath, then they meet. After secs the
# mountain decides, whatever the score. It can't be lost, only survived by
# more or fewer. TASKS: n, secs, line (seconds until they meet), side (most
# people of one side in the ring). Events: line, meet, half, last.
const ARC=8.2
func secs():return int(task().get("secs",60))
func line0():return int(task().get("line",14))
func side0():return int(task().get("side",30))

func enter():
	s().timer=0
	v.valley.brothers(w.CROWN+Vector2(-9.,1.))
	var reds=theirs()
	# The ones who had already turned for home come back up the hill.
	var need=clampi(ours().size()+near(w.CROWN,24.).size(),18,side0())-reds.size()
	# The night of the truce is remembered. Eight of them have had enough.
	if v.state.memory.get("truce7",true) and need>12:
		need-=8
		s().aux.sat=1
	if need>3:
		var from=w.nearest(w.CROWN.move_toward(g.RED,15.),8)
		if from!=null:v.front.raid(from,w.CROWN+Vector2(ARC,0),mini(34,need))
	s().aux.began=theirs().size()

func theirs():return g.units.filter(func(u):return u.team==1 and u.hp>.0 and !u.hero and u.role in ["guardian","slinger"] and !u.garrison and !u.ship and u.p.distance_squared_to(w.CROWN)<42.*42.)
func ours():return g.units.filter(func(u):return !u.team and u.hp>.0 and !u.hero and !u.trance and u.role in ["guardian","slinger"] and !u.garrison and !u.ship and !v.is_guest(u) and u.p.distance_squared_to(w.CROWN)<24.*24.)

# Place j of n on the half circle of one side, two deep, bows behind.
func place(j,n,red):
	var row=j%2
	var k=(float(j>>1)+.5)/maxf(1.,ceilf(n*.5))
	var a=lerpf(-1.18,1.18,k)+(0. if red else PI)
	var q=w.CROWN+Vector2.from_angle(a)*(ARC+1.15*row)
	return q if w.passable(q) else w.nearest(q,3)

func step():
	s().timer+=1
	var t=s().timer
	if t==HZ*2:v.tale.event("line")
	if t==HZ*9 and aux("sat")>0:g.inform("Eight of theirs sat down beside the road. They won't get up again tonight.",5.)
	if t==line0()*HZ:
		v.tale.event("meet")
		g.mixbus.spot("horn",w.CROWN,.4,9.,866)
	if t==secs()*HZ/2:v.tale.event("half")
	if t==(secs()-6)*HZ:v.tale.event("last")
	# The ring never empties before the mountain speaks: those who had turned
	# for home hear the horn and come back up, a dozen at a time.
	if t>line0()*HZ and t<(secs()-7)*HZ and t%(5*HZ)==0 and aux("again")<4 and theirs().size()<11:
		var from=w.nearest(w.CROWN.move_toward(g.RED,13.),8)
		if from!=null:
			s().aux.again=aux("again")+1
			v.front.raid(from,w.CROWN+Vector2(2.,0),12)
			g.mixbus.spot("horn",from,.3,9.,867)
			v.trace(["more of theirs come back",t/HZ])
	if t%16:return
	var met=t>=line0()*HZ
	var red=theirs()
	red.sort_custom(func(a,b):return a.id<b.id)
	for j in red.size():_stand(red[j],j,mini(red.size(),side0()),true,met,j>=side0())
	# Our own people are the player's to place. Green comes by itself.
	var green=ours().filter(func(u):return u.get("mustered",false))
	green.sort_custom(func(a,b):return a.id<b.id)
	for j in green.size():_stand(green[j],j,mini(green.size(),side0()),false,met,j>=side0())
	var a=v.valley.tam()
	if a and a.hp<30.:
		if a.foe:g.combat.unpin(a)
		a.stun=maxf(a.stun,.5)
	elif a:v.valley.go(a,w.CROWN+Vector2(-ARC+1.6 if !met else -3.4,.6),1.2)
	v.valley.go(v.valley.joss(),w.CROWN+Vector2(-ARC+1.4,1.9),1.2)

func _stand(u,j,n,red,met,spare):
	if u.order or u.pin or u.delay>.0 or u.cast>.0 or u.ragdoll or u.stun>.0:return
	if met and u.foe:return
	var q=place(j%maxi(1,n),n,red)
	if q==null:return
	if spare:q=w.CROWN+(q-w.CROWN)*1.55
	elif met:q=w.CROWN+(q-w.CROWN)*(.16 if u.role=="guardian" else .52)
	if u.p.distance_to(q)<.9 or (u.index<u.route.size() and u.goal.distance_to(q)<1.1):return
	var spot=w.nearest(q,3)
	if spot==null:return
	if red:u.destination=spot
	g.order(u,spot)

func left():return maxi(0,secs()-s().timer/HZ)
func done():return s().timer>=secs()*HZ

func target():return w.CROWN
func progress():
	if s().timer<line0()*HZ:return "They're taking their places"
	return "Still standing: %d"%(ours().size()+near(w.CROWN,14.).size())
func ratio():return clampf(float(s().timer)/(secs()*HZ),0.,1.)
func hint():
	return "" if s().timer<line0()*HZ else "Heal helps a whole group. Shield halves the damage."
