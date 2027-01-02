extends "res://kinds/base.gd"

# The old escort with a mast on its shoulder. The rules of the walk are the
# ones in voyage.gd. New here: whoever was in the other hull walks along, the
# wreckers come down the hill after their firewood, and the sea takes the low
# road behind us, sometimes with them on the wrong side of it.
const FLOODS=[40,62]
const CHASE=[24,52]
const PARTY=[5,6]

func enter():
	v._set_out()
	s().wave=0

func others():
	var list=[]
	for i in range(1,s().caravan.size()):
		var u=g.by_id(s().caravan[i])
		if u and !u.team:list.append(u)
	return list

func step():
	var lead=v._traveller()
	if !lead:return
	if s().clock%12==0:
		var i=0
		for u in others():
			i+=1
			u.hp=maxf(u.hp,u.max*.6)
			if u.p.distance_to(lead.p)<1.3+.9*i or u.foe or u.stun>.0:continue
			if u.index>=u.route.size() or u.goal.distance_to(lead.p)>2.4:g.order(u,lead.p)
	if s().clock%HZ:return
	s().foes=v.front.surviving(s().foes)
	var n=aux("chase")
	if n<CHASE.size() and s().clock-s().phase_at>=CHASE[n]*HZ and s().foes.size()<8 and !v.tale.breather() and lead.p.distance_to(site())>9.:
		# From behind: Crown first, then wherever the road is still dry.
		var from=w.nearest(lead.p+lead.p.direction_to(w.CROWN)*13.,9) if n>0 else w.nearest(w.CROWN,6)
		if from!=null and w.reachable(from,lead.p):
			var band=v.front.raid(from,lead.p,maxi(3,roundi(PARTY[n]*v.tale.raid_scale())))
			if !band.is_empty():
				s().foes.append_array(band)
				g.mixbus.spot("horn",from,.34,9.,877+n)
				g.inform("They want the mast back." if n==0 else "More of them, on the road behind us.",3.)
				v.tale.event("chase%d"%(n+1))
				v.trace(["chase",n+1,band.size(),from])
		s().aux.chase=n+1
	if aux("beach")==0 and s().leg>=v._waystops().size() and lead.p.distance_to(site())<15.:
		# The boat that will follow us home. Here is where she came from.
		s().aux.beach=1
		var spot=w.nearest(w.profile.landing.lerp(site(),.5),8)
		var band=v.front.raid(spot,lead.p,maxi(3,roundi(5*v.tale.raid_scale()))) if spot!=null else []
		s().foes.append_array(band)
		if !band.is_empty():
			g.mixbus.spot("horn",spot,.34,9.,879)
			g.inform("Red shields at Reach. They came in a cutter.",3.5)
			v.tale.event("beach")
			v.trace(["beach party",band.size(),spot])
	if aux("floods")>=FLOODS.size():return
	if s().clock-s().phase_at<FLOODS[aux("floods")]*HZ or s().clock-aux("flooded")<14*HZ or !w.edits.is_empty():return
	# Nobody is ever drowned or cut off by it: it waits until we are past.
	for u in g.units:
		if !u.team and !v.is_guest(u) and v.eligible(u) and u.p.distance_to(w.CROWN)<10. and w.reachable(u.p,w.CROWN):
			if s().clock%(10*HZ)==0:v.trace(["flood waits",u.id,u.role,u.p])
			return
	var q=v.Shore.behind(v,lead.p)
	if q==null:return
	s().aux.floods=aux("floods")+1
	s().aux.flooded=s().clock
	w.reshape(q,false)
	g.shake.hit("undertow",q)
	g.mixbus.spot("rift",q,.75,.3,869)
	g.fx.ritual(q,1,4.2)
	g.inform("The low road has gone under behind us." if aux("floods")==1 else "It's still coming. Keep going.",3.5)
	v.tale.event("flood%d"%aux("floods"))
	v.trace(["the road went under",q])

func done():
	if s().clock%4:return false
	return v._escort()
func leave():v._arrived()

func target():
	var guide=v._traveller()
	return v._guide_post(guide) if guide else s().head
func progress():return "%d of %d escorts"%[s().reached,v._companions()] if s().reached<v._companions() else "To "+str(task().site).capitalize()
func ratio():return float(s().leg)/(v._waystops().size()+1.)
func lacking():
	var guide=v._traveller()
	return guide!=null and v.short_handed(guide.p,v._companions())
func hint():
	if lacking():return v.more_over()
	if s().horn>s().clock:return "Stay beside the pilot until he can lift again."
	return "Bring %d escorts to the pilot in green."%v._companions() if s().reached<v._companions() else ""
func banner():return "Taking cover" if s().horn>s().clock else ""
