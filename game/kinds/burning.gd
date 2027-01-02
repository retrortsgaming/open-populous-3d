extends "res://kinds/base.gd"

# Two hulls on fire and one Navigator. Undertow drowns one of them at once,
# and then has to be gathered again. Four people beside a hull smother it by
# hand. Wreckers near a hull feed it. When both are settled one way or the
# other, the pilot cuts the mast free and the place has to be held for that.
const FULL=96000      # one fire, in small whole steps
const START=42000
const NEAR=2.6
const QUENCH=4.
const HAND=26         # what one person beats out in a tick
const CREW=4
const HULLS=["hull_own","hull_men"]

func hull(id):
	for m in s().marks:
		if m.id==id:return m
	return null

func enter():
	s().marks.clear()
	for id in HULLS:
		s().marks.append({"id":id,"p":v.locate(id),"at":s().clock,"done":0})
		s().aux[id]=START
	s().aux.free=0
	# A spell the story needs is never locked by Light.
	g.mana=maxf(g.mana,g.A.ACTIONS.undertow.light+1.)
	v.checkpoint()

func heat(id):
	var m=hull(id)
	if m==null or m.done==1:return 0.
	if m.done==2:return .22*clampf(1.-float(s().clock-m.at)/(20.*HZ),0.,1.)
	return clampf(float(aux(id))/FULL,.08,1.)
func lost(id):
	var m=hull(id)
	return m!=null and m.done==2
func saved(id):
	var m=hull(id)
	return m!=null and m.done==1
func settled():return HULLS.all(func(id):return hull(id)==null or hull(id).done>0)
func helpers(id):return near(hull(id).p,NEAR)

func rise():return maxi(1,roundi(float(FULL-START)/(int(task().secs)*HZ)))

func step():
	if s().clock%20==0:
		s().foes=v.front.surviving(s().foes)
		# A question that has been answered is not asked again.
		var over=(["m5_choose","m5_drown"] if s().count>0 or settled() else [])+(["m5_help"] if hull("hull_men").done>0 else [])
		if !over.is_empty() and !s().talk.is_empty():s().talk=s().talk.filter(func(row):return row[0] not in over)
		for id in HULLS:_stand_back(id)
	_wreckers()
	for m in s().marks:
		if m.id not in HULLS or m.done>0:continue
		var n=mini(CREW,helpers(m.id).size())
		var red=foes(m.p,3.)
		var change=rise()*(2 if red>0 else 1)
		if red==0:change-=HAND*n
		s().aux[m.id]=clampi(aux(m.id)+change,0,FULL)
		if aux(m.id)<=0:_out(m,1)
		elif aux(m.id)>=FULL:_out(m,2)
	if s().clock%20==0:
		for id in HULLS:
			if hull(id).done>0:continue
			for u in helpers(id):
				if u.auto_chase and foes(hull(id).p,5.)==0:g.combat.unpin(u)
	if settled() and s().clock-aux("settled")>2*HZ and s().aux.free<cut():
		var p=hull("hull_own").p
		# Alone he cuts at half the speed.
		if foes(p,3.2)==0 and (!near(p,4.5).is_empty() or s().clock%2==0):
			s().aux.free+=1
			if s().aux.free%(3*HZ)==0:g.mixbus.spot("chop",p,.5,.3,867)

# Nobody fights a fire from inside it. Whoever ends up between the ribs goes
# to the nearer side, and there they turn to face her.
func _stand_back(id):
	var p=hull(id).p
	var axis=v.Shore.keel(id)
	var side=axis.orthogonal()
	for u in g.units:
		if u.team or u.hp<=0. or u.foe or u.ship or u.index<u.route.size() or u.p.distance_squared_to(p)>6.8:continue
		var x=(u.p-p).dot(axis)
		var y=(u.p-p).dot(side)
		if absf(x)<1.75 and absf(y)<.8:
			var way=signf(y) if absf(y)>.1 else (1. if u.id%2 else -1.)
			for turn in [way,-way]:
				var q=p+axis*clampf(x,-1.3,1.3)+side*turn*1.1
				if !w.passable(q):continue
				g.order(u,q)
				break
		elif hull(id).done==0:u.yaw=PI*.5-u.p.angle_to_point(p)

func cut():return int(task().get("cut",40))*HZ

func _wreckers():
	var raids=task().raid
	var due=task().raid_at
	if s().wave>=raids.size() or s().clock-s().phase_at<int(due[s().wave])*HZ or v.tale.breather():return
	if s().foes.size()>9:return
	# The mast is safe in our hands before the last of them come: let it be.
	if aux("free")>=cut():return
	var id=HULLS[(s().wave+1)%2]
	var aim=hull(id).p if hull(id).done==0 else hull("hull_own").p
	var from=v._approach(site(),s().wave+v.index)
	var band=v.front.raid(from,aim,maxi(3,roundi(raids[s().wave]*v.tale.raid_scale())),false,"sea")
	if band.is_empty():return
	s().foes.append_array(band)
	s().wave+=1
	s().aux.landed=s().clock
	s().head=from
	v.tale.event("raid%d"%s().wave)
	g.mixbus.spot("horn",from,.34,9.,850+s().wave)
	v.trace(["wreckers",s().wave,band.size(),aux("hull_own"),aux("hull_men")])

func _out(m,how):
	if m.done>0:return
	m.done=how
	m.at=s().clock
	s().aux[m.id]=0
	var men=m.id=="hull_men"
	if how==1:
		g.fx.ritual(m.p,1,3.)
		g.mixbus.spot("douse",m.p,.7,.3,866)
		if s().count==0:v.tale.event("first_men" if men else "first_own")
		s().count+=1
		g.inform("The hatch is open. All three of them are out." if men else "The boat is wet through and the mast still stands.",3.5)
	else:
		g.mixbus.spot("tv_collapse1",m.p,.6,.3,868)
		if men:
			# He was never going to leave them in there.
			s().aux.mast=1
			g.inform("The pilot has gone in after them.",3.5)
		else:g.inform("She's gone. The foot of the mast is all that's left.",3.5)
	if men:
		for i in 3:v.guest(m.p+v.Shore.keel(m.id).orthogonal()*1.3+v.Shore.keel(m.id)*(i-1)*.7)
	v.trace(["hull",m.id,"saved" if how==1 else "burnt",s().clock-s().phase_at])
	if settled():
		s().aux.settled=s().clock
		if saved("hull_own") and saved("hull_men"):s().aux.both=1
		v.tale.event("settled")

func wants(id,p):
	var here=id=="undertow" and s().marks.any(func(m):return m.id in HULLS and m.done==0 and m.p.distance_to(p)<QUENCH)
	return Keepout.ALL if here else 0

func power(id,p):
	var hit=false
	for m in s().marks:
		if m.id not in HULLS or m.done>0:continue
		var d=m.p.distance_to(p)
		if id=="undertow" and d<QUENCH:
			_out(m,1)
			hit=true
		elif id=="gale" and d<5.:
			s().aux[m.id]=maxi(FULL/20,aux(m.id)-FULL*3/10)
	if hit:
		# The sea comes up through the ground and goes again. Crown stays land.
		g.fx.ritual(p,1,g.A.ACTIONS.undertow.radius)
		g.fx.burst(p,g.CYAN,1.55)
		g.shake.hit("undertow",p)
		g.mixbus.hero("rift",p)
		g.aftermath.mark(p,"wash",2.32,p-g.leader.p if g.leader else Vector2.RIGHT,.8)
		g.inform("The sea comes up through the ground.",2.)
	return hit

func done():
	if !settled() or aux("free")<cut():return false
	# Whoever ran off into the hills no longer matters.
	if s().foes.is_empty():return true
	var since=s().clock-aux("landed")
	return (since>14*HZ and foes(site(),15.)==0) or (since>60*HZ and foes(site(),9.)==0)

func leave():
	var own=saved("hull_own")
	var men=saved("hull_men")
	s().memory.saved5="both" if own and men else ("mast" if own else "men")
	# The pilot goes first, whatever order they came out in.
	var u=v._traveller()
	if u:u.hp=u.max

func calls():
	return s().marks.filter(func(m):return m.done==0).map(func(m):return {"p":m.p,"h":1.5})
func target():
	if settled():
		# Only the last of them left: show where they are.
		if aux("free")>=cut():
			var near0=null
			for uid in s().foes:
				var u=g.by_id(uid)
				if u and u.hp>.0 and (near0==null or u.p.distance_squared_to(site())<near0.distance_squared_to(site())):near0=u.p
			if near0!=null:return near0
		return hull("hull_own").p
	var best=null
	for m in s().marks:
		if m.done==0 and (best==null or aux(m.id)>aux(best.id)+FULL/12):best=m
	return best.p if best else site()
func share(id):
	var m=hull(id)
	return "safe" if m.done==1 else ("gone" if m.done==2 else "%d%%"%roundi(100.*aux(id)/FULL))
func progress():
	if settled():
		if aux("free")>=cut():return "Drive them off"
		return ("Cutting the mast free   %d%%" if !near(hull("hull_own").p,4.5).is_empty() else "He cuts alone, slowly   %d%%")%roundi(100.*aux("free")/cut())
	return "Boat %s   Men %s"%[share("hull_own"),share("hull_men")]
func ratio():
	var n=0.
	for id in HULLS:n+=.3 if hull(id) and hull(id).done>0 else 0.
	return clampf(n+.4*aux("free")/cut(),0.,1.)
func hint():
	if settled():
		if aux("free")<cut() and foes(hull("hull_own").p,3.2)>0:return "Clear the wreckers off the boat. He can't cut while they are there."
		if aux("free")<cut():return "Stay beside the boat while he cuts the mast out of her. Alone he is slow."
		return "Drive off the last of the wreckers."
	return "Undertow on a burning hull puts it out at once. Four people beside the other can smother it."
func banner():
	if settled() and aux("free")<cut():
		if foes(hull("hull_own").p,3.2)>0:return "Clear the wreckers off the boat. He can't cut while they are there."
		if near(hull("hull_own").p,4.5).is_empty():return "The pilot is alone at the boat. Send people to stand beside him."
	return "Fire" if !settled() else ("Under attack" if !s().foes.is_empty() and foes(site(),14.)>0 else "")
func working():return settled() and aux("free")<cut() and !near(hull("hull_own").p,4.5).is_empty()
