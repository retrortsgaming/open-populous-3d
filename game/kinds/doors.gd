extends "res://kinds/base.gd"
const Ice=preload("res://story_ice.gd")

# Three landings against a full village. The second one walks: the inlet has
# frozen over. Undertow opens the ice under them, Miasma on it stops them.
# Break it before they come and they need boats after all. The boy, if he was
# let in, tells where. TASKS: n, sizes, gap.
const WARN=20       # seconds between the ice closing and the first foot on it
const FIRST=12
const LONG=110      # after this a last straggler gives up and goes home

func enter():
	s().wave=0
	s().foes.clear()
	s().marks.clear()
	s().aux.next=s().clock+FIRST*HZ
	var spot=_inlet()
	s().marks.append({"id":"shore","p":spot[0],"at":0,"done":0})
	s().marks.append({"id":"ice","p":spot[1],"at":0,"done":0})
	s().marks.append({"id":"far","p":spot[2],"at":0,"done":0})

# A beach on the red side with open water to walk over.
func _inlet():
	var best=null
	var merit=-INF
	for k in 6:
		var b=v.open_beach(g.BASE,k)
		var lane=v.sea_lane(b)
		var out=(lane[1]-lane[0]).normalized()
		var edge=0.
		for i in 24:
			edge=i*.5
			if w.altitude(b+out*edge)<.08:break
		var mid=b+out*(edge+4.4)
		var far=b+out*(edge+8.2)
		if absf(far.x)>w.span*.5-1. or absf(far.y)>w.span*.25-7.5:continue
		var value=lane[0].distance_to(lane[1])*.4-b.distance_to(g.RED)*.12-edge
		if value>merit:
			merit=value
			best=[b,mid,far]
	if best==null:
		var b=v._approach(g.BASE,1)
		best=[b,b,b]
	return best

func place(id):
	for m in s().marks:
		if m.id==id:return m
	return null

func told():return s().memory.get("boy7",true)
func frozen():return place("ice").at>0 and place("ice").done==0
func ice_holds():
	var far=w.nearest(place("ice").p,2.)
	return far!=null and w.reachable(far,g.BASE)

func step():
	if s().clock%4:return
	s().foes=v.front.surviving(s().foes)
	if s().clock%12==0:v._patrol_report()
	var ice=place("ice")
	var next=aux("next")
	if s().wave==1 and ice.at==0 and s().clock>=next-WARN*HZ and w.edits.is_empty():
		ice.at=s().clock
		w.reshape(ice.p,true,place("shore").p)
		s().memory.ice7=Ice.pack(ice.p,place("shore").p.direction_to(ice.p))
		g.mixbus.spot("rift",ice.p,.45,.3,731)
		if told():
			g.clickmark=ice.p
			g.marking=3.
			g.inform("The boy was right. The inlet is freezing over. Undertow would open it.",6.)
		v.trace(["the ice closes",ice.p,"told",told()])
	if s().wave<int(task().n) and s().clock>=next and s().foes.size()<=5 and !v.tale.breather():_land()
	# Nobody has to hunt the last two through the woods in the snow.
	if s().wave>=int(task().n) and !s().foes.is_empty() and s().foes.size()<=2 and s().clock-aux("landed")>LONG*HZ:
		for id in s().foes.duplicate():v.front._retire(v.front._row(),id)
		s().foes.clear()

func wants(id,p):
	return Keepout.NEAR if id=="undertow" and frozen() and p.distance_to(place("ice").p)<6. else 0
func keeps():return []

func power(id,p):
	var ice=place("ice")
	if wants(id,p):
		ice.done=1
		s().aux.cracked=s().clock
		g.inform("The ice is open. Nobody is walking over that tonight.",4.)
		v.trace(["ice broken","wave",s().wave])

func _land():
	var k=s().wave
	var size0=task().sizes[mini(k,task().sizes.size()-1)]
	var from=v._approach(g.BASE,k+3)
	if k==1:
		if frozen() and ice_holds():from=w.nearest(place("ice").p.lerp(place("far").p,.5),3.)
		else:size0-=2
	if from==null:from=v._approach(g.BASE,k+3)
	size0=maxi(3,roundi(size0*v.tale.raid_scale()))
	var band=[]
	if k==int(task().n)-1 and size0>=8:
		# The last one comes from two sides at once.
		var other=v._approach(g.BASE,k+5)
		band=v.front.raid(other,g.BASE,size0/2,true,"sea")
		size0-=band.size()
		s().aux.both=1
	band.append_array(v.front.raid(from,g.BASE,size0,true,"" if k==1 and frozen() and ice_holds() else "sea"))
	if band.is_empty():
		s().aux.next=s().clock+HZ
		return
	s().foes.append_array(band)
	s().wave+=1
	s().head=from
	s().aux.landed=s().clock
	s().aux.next=s().clock+int(task().get("gap",38))*HZ
	g.mixbus.spot("horn",from,.36,9.,820+k)
	if k!=1 or (frozen() and ice_holds()):v.tale.event("raid%d"%s().wave)
	v.trace(["doors raid",s().wave,from,band.size()])

func done():
	return s().wave>=int(task().n) and s().foes.is_empty()

func target():
	if s().wave==1 and frozen() and told() and s().foes.is_empty():return place("ice").p
	var best=null
	for id in s().foes:
		var u=g.by_id(id)
		if u and g.visible_at(u.p) and (best==null or u.p.distance_squared_to(g.BASE)<best.distance_squared_to(g.BASE)):best=u.p
	return best if best!=null else g.BASE

func calls():
	return [{"p":place("ice").p,"h":.5}] if frozen() and told() and s().wave<2 else []

func progress():return "Raid %d / %d"%[s().wave,int(task().n)] if s().wave else "They're coming"
func ratio():return float(maxi(0,s().wave-int(!s().foes.is_empty())))/int(task().n)
func hint():
	if s().wave==0:return "Stand near the doors. A Decoy on an empty beach will draw the first boat away from the houses."
	if s().wave==1 and frozen() and told():return "They'll come over the ice. Undertow opens it. Poison Cloud on it slows them down."
	if s().wave==2 and frozen() and !s().foes.is_empty():return "They're on the ice. Undertow opens it under their feet."
	if s().wave==3 and aux("both")==1 and s().clock-aux("landed")<14*HZ:return "They're coming from both sides. Rally at the doors."
	return ""
func banner():return "Under attack" if !s().foes.is_empty() else ""

# Opened by hand: from the next beat on there is only water there.
func leave():
	if place("ice").done:s().memory.erase("ice7")
