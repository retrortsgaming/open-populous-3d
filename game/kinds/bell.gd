extends "res://kinds/base.gd"

# Twelve boats leave through the strait below the bell. The keeper rings them
# out by himself: two strokes send them, one stops them while something red or
# burning goes by. Our part is to stand by him and to beat whoever lands. Every
# landing counts for itself: when the last of its own soldiers falls, the red
# skiffs keep off for a while and the next boat goes. If all have cast off
# already, those under way row faster instead. The bell can be rung by hand too,
# but nothing has to be.
#   somebody of ours near the bell   the boats go
#   nobody                           he rings alone and they go slowly
#   only soldiers                    they lie still until the bell is ours again
# marks b1..b12: p berth, at launch tick, done 0 waiting or under way,
# 1 through, 2 lost. aux, all whole numbers:
#   p<k> centimetres made good, h<k> tick of a hit, run centimetres sailed by
#   all, pace 0..15 how fast the boats go now, begun, hold 0 ours 1 nobody 2 theirs
#   q<i> centimetres along the round of a red skiff, away<i> until when she is off
#   f<i> ticks a raft has been burning, turn a stroke on its way, hush until when
#   our own stop holds, brave until when our own go does
#   threat 1,2 a skiff 3,4 a raft, next how many there were, calm ticks sailed since
#   band how many landings have been beaten; of landing n: from<n> and upto<n> the
#   first and the last number of her soldiers, men<n> how many, won<n> it is paid
#   rush until when they row faster
const Shore=preload("res://m08_shore.gd")
const NEAR=6.
const FULL=15           # centimetres in every fourth tick: Shore.SPEED
const SLOW=7
const HASTE=20          # after a long wait they put their backs into it
const RUSH=25           # and when a landing is beaten and nobody waits at a mooring
const SPACE=21.0        # metres between two boats that come through
const APART=5.4         # and never less than this between two of them
const SIGHT=5.          # a red skiff sees a moving boat from here
const ORDER=[0,0,0,0,1,2,1,2,2,1,1,2]   # the last one comes the longest way
const CRUISE=1.9        # a red skiff on her round, metres a second
const DRIFT=.5
const FLEE=2.8
const RAFT_SPEED=1.7
const FOUNDER=4.        # and then she burns through and goes down
# On the last metres to the gate: where a raft would touch a boat.
const FIRE=[[18.,27.],[-1.6,7.4]]
const MEET=[7.5,8.]     # metres a raft drifts before she is anywhere near them
const TURNS=[2,1,3,2,4,1]
const REST=8*HZ         # so long the boats sail before the next danger
const STAY=7*HZ         # our own stop ends by itself after this long
const RAIDS=[3,4,4,5,5]
const BEACHES=[Vector2(7.5,20.),Vector2(6.5,5.5)]   # west of East: no boat of ours passes there
const LULL=30           # seconds the skiffs keep off after a beaten party

func total():return int(task().n)
func through():return s().count+s().lost

func enter():
	s().marks.clear()
	for k in total():s().marks.append({"id":"b%d"%(k+1),"p":Shore.moored(ORDER[k],slot(k))[0],"at":0,"done":0})
	s().flag=false
	if s().memory.get("saved5","both") in ["men","both"]:s().aux.shield=1
	Shore.keeper(v,site())

func made(k):return aux("p%d"%k)*.01
func ours():return near(Shore.bell(v),NEAR)
func manned():return aux("hold")==0 if s().aux.has("hold") else !ours().is_empty()
func going():return s().flag

# Which of the four berths of its mooring boat k has.
const SLOTS=[0,1,2,3,0,0,1,1,2,2,3,3]
func slot(k):return SLOTS[k]
func gate(k):return Shore.to_gate(ORDER[k],slot(k))
func place(k,more=0.):return Shore.under_way(ORDER[k],slot(k),made(k)+more)
# Metres left until she is through. The water is the same for all of them, so
# this is also the order in which they pass.
func ahead(k):return gate(k)-made(k)
# So many metres all have to sail before boat k may cast off.
func due(k):return gate(0)+SPACE*k-gate(k)
func last(k):return k==total()-1

func step():
	if s().clock%4:return
	_wake_old()
	_hold()
	_keeper()
	_strokes()
	_skiffs()
	_drift_rafts()
	_threats()
	_sail()
	_archers()
	if s().clock%HZ==0:_raid()
	if s().clock%HZ==0:_clear_water()

func wake():
	if s().marks.size()==total():_wake_old()

# A game that was saved before the keeper rang by himself. The boats had other ways
# then: each is put as far along hers as she was, one behind the other.
const OLD_GATE=[14.56,33.80,49.53]
func _wake_old():
	if s().aux.has("q0"):return
	var a=s().aux
	for i in 2:a["q%d"%i]=roundi(Shore.AWAY[i]*100.)
	var out=[]
	for k in total():
		var m=s().marks[k]
		if m.done==1:a["p%d"%k]=ceili(Shore.to_end(ORDER[k],slot(k))*100.)+1
		elif m.at>0:
			a["p%d"%k]=roundi(gate(k)*clampf(made(k)/OLD_GATE[ORDER[k]],0.,.97)*100.)
			if m.done==0:out.append(k)
	out.sort_custom(func(x,y):return ahead(x)<ahead(y))
	var front=-APART
	for k in out:
		var left=maxf(ahead(k),front+APART+.1)
		if left>gate(k)-.5:
			# No room out there yet: she is still at her mooring.
			s().marks[k].at=0
			a["p%d"%k]=0
			continue
		a["p%d"%k]=roundi((gate(k)-left)*100.)
		front=left
	a.run=0
	for k in total():
		if s().marks[k].at>0:a.run=maxi(a.run,roundi(due(k)*100.)+1)
	if a.run>0 or s().flag:a.begun=1
	a.pace=0
	for key in ["slip","stood","own","second","bare","fire_away","turn","seen0","seen1"]:a.erase(key)
	for i in 2:a["away%d"%i]=mini(aux("away%d"%i),s().clock+20*HZ)
	a.band=s().wave-(1 if !s().foes.is_empty() else 0)
	a.next_raid=maxi(aux("next_raid"),s().clock+8*HZ)

# Who holds the bell.
func _hold():
	var now=0
	if ours().is_empty():now=2 if foes(Shore.bell(v),NEAR-1.)>0 else 1
	var was=aux("hold")
	if now==was:
		s().aux.erase("shift")
		return
	# Nobody loses the bell for stepping aside, and nobody waits to win it back.
	s().aux["shift"]=aux("shift")+4
	if now>0 and s().aux["shift"]<2*HZ:return
	s().aux.erase("shift")
	s().aux.hold=now
	v.trace(["the bell",["ours","alone","theirs"][now]])
	if aux("begun")==0 or through()>=total() or aux("back")>0:return
	match now:
		0:g.inform("The bell is ours. The boats go on.",3.)
		1:g.inform("The keeper is alone and the boats are slow. Right-click the bell with your people.",4.)
		2:g.inform("Soldiers hold the bell and the boats have stopped. Right-click the bell with your people.",5.)

func _keeper():
	var u=Shore.keeper(v)
	if aux("gone")>0:return
	if !u:
		if s().clock%HZ==0:u=Shore.keeper(v,site())
		if !u:return
	var post=Shore.STEP if aux("back")>0 else Shore.bell(v)+Vector2(-.55,-.5)
	if aux("back")>0 and (u.p.distance_to(Shore.STEP)<1.9 or s().clock-aux("back")>11*HZ):
		s().aux.gone=s().clock
		Shore.embark(v,u)
		return
	if s().clock%20==0 and u.p.distance_to(post)>1.2 and u.index>=u.route.size():
		var q=w.nearest(post,5)
		if q!=null:g.order(u,q)

# --- the bell ------------------------------------------------------------------
# Two strokes send them, one stops them. The boats hear the last one.
func _ring(quick=false):
	s().aux.turn=s().clock+(20 if s().flag or quick else 44)
	s().aux.rung=s().clock
	Shore.toll(v,1)

func press(_own=true):
	if through()>=total() or aux("back")>0:return
	if aux("hold")>0:
		g.inform("Bring our people to the bell first.",2.5)
		return
	if aux("turn")>0:return
	var a=s().aux
	a.begun=maxi(1,aux("begun"))
	if s().flag:
		if s().clock<aux("sent")+12*HZ:
			g.inform("Let them get clear first.",2.)
			return
		a.hush=s().clock+STAY
		a.brave=0
	else:
		a.hush=0
		a.brave=s().clock+7*HZ
	_ring()

func click(screen,_p):
	if through()>=total() or !g.visible_at(Shore.bell(v)):return false
	for h in [.25,.65,1.05,1.45]:
		if g.position2(Shore.bell(v),h).distance_to(screen)<30.:
			press()
			return true
	return false

func button():
	if through()>=total() or aux("back")>0 or aux("hold")>0 or aux("begun")==0:return {}
	return {"id":"bell","label":"Stop the boats  (R)" if s().flag else "Send the boats  (R)","on":false}

# What the keeper wants the boats to do now.
func _wanted():
	if aux("hold")==2:return false
	if s().clock<aux("hush"):return false
	if s().clock<aux("brave"):return true
	return !danger()

func _strokes():
	var a=s().aux
	if aux("back")>0:return
	if aux("begun")==0:
		# First he says what the strokes mean.
		if age()<5*HZ or age()<24*HZ and (v.tale.talking() or s().clock<s().hold_until):return
		a.begun=1
	if aux("turn")>0:
		if s().clock<a.turn:return
		a.turn=0
		s().flag=!s().flag
		if s().flag:
			Shore.toll(v,1)
			a.sent=s().clock
			if aux("sent0")==0:a.sent0=s().clock
		else:a.stopped=s().clock
		v.tale.event("go" if s().flag else "stop")
		v.trace(["bell","go" if s().flag else "stop",roundi(aux("run")*.01)])
	var want=_wanted()
	if want==s().flag:return
	# No nervous ringing: what is stopped stays stopped for a moment.
	if want and s().clock<aux("stopped")+2*HZ and aux("brave")<=s().clock:return
	if aux("hold")==2:
		# Nobody rings: the rope has dropped out of his hands.
		s().flag=false
		a.stopped=s().clock
		return
	_ring()

# Would a red skiff see one of them, or is one about to meet a fire?
func danger():
	for i in 2:
		if aux("threat")!=i+1 or !watching(i):continue
		var at=skiff_at(i)[0]
		var next=Shore.at(Shore.way("round",i),aux("q%d"%i)*.01+3.)
		for k in total():
			if !_out(k):continue
			var p=place(k)[0]
			var d=Shore.metres(at,p)
			if d<SIGHT+.5 or d<SIGHT+4.5 and Shore.metres(next,p)<d-.5:return true
	# Not before the fire is close: whoever is past that place already goes on.
	for i in 2:
		if _burning(i) and aux("f%d"%i)*RAFT_SPEED/HZ>MEET[i]-2.:
			for k in total():
				if _out(k) and !_past_fire(i,k) and ahead(k)<FIRE[i][1]+2.5:return true
	return false

func _out(k):return s().marks[k].at>0 and s().marks[k].done==0 and !(last(k) and aux("back")>0)

# --- red skiffs and rafts ---------------------------------------------------------
func skiff_at(i,more=0.):return Shore.pose(Shore.way("round",i),aux("q%d"%i)*.01+more)
func patrolling(i):return s().clock>=aux("away%d"%i)
# Close enough to look for boats, and not on the run.
func watching(i):return patrolling(i) and aux("q%d"%i)*.01<Shore.AWAY[i]
func drive_off(i,seconds=25,tell=true):
	s().aux["away%d"%i]=maxi(aux("away%d"%i),s().clock+seconds*HZ)
	s().aux["seen%d"%i]=0
	if tell:g.inform("That patrol turns away. The boats can go on.",3.)

func power(id,p):
	if id not in ["skyfire","firestorm","tempest","gale"]:return
	for i in 2:
		if patrolling(i) and skiff_at(i)[0].distance_to(p)<4.:drive_off(i)

# Two bows on the shore are enough to spoil a patrol's evening.
func _archers():
	for i in 2:
		if !watching(i):continue
		var at=skiff_at(i)[0]
		var bows=0
		for u in near(at,9.5):
			if u.role=="slinger":bows+=1
		var key="seen%d"%i
		s().aux[key]=aux(key)+4 if bows>=2 else maxi(0,aux(key)-2)
		if s().aux[key]>=2*HZ:drive_off(i)

# One round when it is her turn, else she lies off at the far end of it.
func _skiffs():
	for i in 2:
		moved["q%d"%i]=0
		var way=Shore.way("round",i)
		var q=aux("q%d"%i)
		var long=roundi(way.long*100.)
		var home=roundi(Shore.AWAY[i]*100.)
		var speed=DRIFT
		if q<home:speed=FLEE if !patrolling(i) else CRUISE
		elif aux("threat")==i+1:speed=CRUISE
		elif q>long-300:continue
		if aux("threat")==i+1 and q<home and q+roundi(speed*10.)>=home:_over()
		if _barred(skiff_at(i),skiff_at(i,.6),2.2):
			# She can't come in. Her turn is over, and somebody else has the next one.
			if aux("threat")==i+1:
				s().aux.hung=aux("hung")+4
				if s().aux.hung>8*HZ:_over()
			continue
		var on=roundi(speed*10.)
		moved["q%d"%i]=on
		s().aux["q%d"%i]=(q+on)%long
		# Driven off while she was only on her way in: she does not come in at all.
		if !patrolling(i) and aux("threat")==i+1 and q>=home:_over()

func raft_time(i):return Shore.way("raft",i).long/RAFT_SPEED
# The second one is past the way out before she goes down, the first one is not.
const PAST=[2.,0.]
# She hung somewhere and burns out right there: nobody passes until she is down.
func _burning(i):return aux("f%d"%i)>0 and aux("f%d"%i)<(raft_time(i)+(FOUNDER if aux("sunk%d"%i)>0 else PAST[i]))*HZ
func raft_at(i,ticks=-1.):
	if ticks<0.:ticks=aux("f%d"%i)
	if ticks<=0. or ticks>(raft_time(i)+FOUNDER)*HZ:return null
	var gone=minf(ticks/HZ,raft_time(i))
	if aux("sunk%d"%i)>0:gone=minf(gone,aux("sunk%d"%i)/float(HZ))
	return Shore.pose(Shore.way("raft",i),gone*RAFT_SPEED)
# Nothing of the fire can reach her: through already, or she gets through in time.
func _past_fire(i,k):
	var left=ahead(k)
	if left<FIRE[i][0]:return true
	if left<FIRE[i][1]-.2:return true
	return aux("f%d"%i)*RAFT_SPEED/HZ+(left-FIRE[i][0]+1.5)/Shore.SPEED*RAFT_SPEED<MEET[i]

func _drift_rafts():
	for i in 2:
		moved["f%d"%i]=0
		if aux("f%d"%i)<=0 or aux("f%d"%i)>(raft_time(i)+FOUNDER)*HZ:continue
		var here=raft_at(i)
		var next=raft_at(i,aux("f%d"%i)+16.)
		if next!=null and aux("f%d"%i)<raft_time(i)*HZ:
			# Somebody lies in her way: she hangs on the current until they are gone.
			var hung=_barred(here,next,1.7)
			for k in total():
				if s().marks[k].at>0 and s().marks[k].done<2 and Shore.metres(next[0],place(k)[0])<3.4 and Shore.metres(next[0],place(k)[0])<Shore.metres(here[0],place(k)[0]):hung=true
			for k in 2:
				var red=skiff_at(k)[0]
				if Shore.metres(next[0],red)<3.9 and Shore.metres(next[0],red)<Shore.metres(here[0],red):hung=true
			if hung:
				# Not for ever. A raft that can't go on burns out where she is.
				s().aux["hang%d"%i]=aux("hang%d"%i)+4
				if aux("hang%d"%i)<10*HZ:continue
				s().aux["sunk%d"%i]=aux("f%d"%i)
				s().aux["f%d"%i]=ceili(raft_time(i)*HZ/4.)*4
		moved["f%d"%i]=4
		s().aux["f%d"%i]+=4
		if aux("f%d"%i)>=(raft_time(i)+FOUNDER)*HZ and aux("threat")==i+3:_over()

func _over():
	s().aux.threat=0
	s().aux.calm=0
	s().aux.erase("hung")

# One danger at a time, and always some open sailing between two of them.
func _threats():
	if aux("threat")>0 or aux("back")>0 or !s().flag or aux("hold")==2:return
	s().aux.calm=aux("calm")+4
	if s().aux.calm<REST or s().marks[1].at==0:return
	var n=aux("next")
	var one=TURNS[n] if n<TURNS.size() else 2-(n%2)
	if one>2:
		# Never while the last boat waits for the keeper, nor beside a skiff that is
		# still on her way out.
		if s().marks[total()-1].at>0 or [0,1].any(func(i):return aux("q%d"%i)*.01<Shore.AWAY[i]):
			# One that hangs somewhere on her way out keeps no raft waiting for ever.
			if s().marks[total()-1].at>0 or s().aux.calm>REST+12*HZ:s().aux.next=n+1
			return
		# The fourth boat lies where the first raft ends: she has to be gone by then.
		if one==3 and ahead(3)>FIRE[0][0]-1.:return
		s().aux["f%d"%(one-3)]=4
		for key in ["sunk%d","hang%d"]:s().aux.erase(key%(one-3))
		g.inform("A burning raft on the current. The keeper waits until it is past.",4.)
		g.mixbus.spot("horn",Shore.RAFTS[one-3][0],.36,9.,870+one-3)
		v.tale.event("raft%d"%(one-2))
	elif !patrolling(one-1):
		s().aux.next=n+1
		return
	s().aux.next=n+1
	s().aux.threat=one
	v.trace(["danger",one])

# --- the boats ----------------------------------------------------------------------
# What every hull did in the last step, for the pictures in between. Never a rule.
var moved={}
var blocked=false

func _pace():
	var goal=0
	if aux("back")>0:goal=FULL
	elif s().flag:goal=RUSH if s().clock<aux("rush") else SLOW if aux("hold")==1 else HASTE if s().clock-maxi(aux("when"),aux("sent0"))>8*HZ else FULL
	return move_toward(aux("pace"),goal,1 if goal>aux("pace") else 2)

func _sail():
	var a=s().aux
	a.pace=int(_pace())
	if s().flag or aux("back")>0:a.run=aux("run")+a.pace
	# A hull that does not go away in all this time does not stop them for ever.
	if blocked:a.bar=mini(aux("bar")+4,20*HZ)
	elif aux("bar")>0:a.bar-=4
	blocked=false
	for k in total():
		moved[k]=0
		var m=s().marks[k]
		if m.done==2:continue
		if m.at==0:
			if a.run>roundi(due(k)*100.) and s().flag and _may_leave(k):
				m.at=s().clock
				v.trace(["boat out",k+1])
				if last(k) and s().memory.get("homes7",0)>0:g.inform("The families from the reeds are rowing the last boat.",4.)
			continue
		if m.done==0 and last(k) and _turns_back(k):continue
		var on=_way_on(k)
		if on<=0:continue
		moved[k]=on
		a["p%d"%k]=aux("p%d"%k)+on
		if m.done:continue
		if ahead(k)<=0.:
			m.done=1
			m.at=s().clock   # from here on: when she came through
			s().count+=1
			a.when=s().clock
			g.mixbus.spot("splash",place(k)[0],.4,.3,8810)
			v.tale.event("count%d"%s().count)
			v.trace(["boat through",s().count,s().lost])
			continue
		if last(k) and aux("gone")>0:continue
		_danger(k,m)

# Casting off right in front of another boat, or before the one beside her?
func _may_leave(k):
	for j in total():
		if j==k:continue
		var o=s().marks[j]
		if o.at==0:
			if ORDER[j]==ORDER[k] and slot(j)<slot(k):return false
			continue
		if o.done<2 and absf(ahead(k)-ahead(j))<APART+1.:return false
	return true

# Centimetres for this step. She keeps her distance from the boat ahead, and
# from every hull and fire that is in her way.
func _way_on(k):
	var m=s().marks[k]
	if m.done and made(k)>=Shore.to_end(ORDER[k],slot(k)):return 0
	var on=FULL if m.done else aux("pace")
	for i in 2:
		if !_burning(i):continue
		if _past_fire(i,k):
			# Out from in front of it, whatever the bell says.
			if ahead(k)>FIRE[i][0] and ahead(k)<FIRE[i][1]:on=maxi(on,FULL-3)
		elif ahead(k)<FIRE[i][1]+.4:return 0
	if on<=0:return 0
	var mine=ahead(k)
	for j in total():
		var o=s().marks[j]
		if j==k or o.done==2 or o.at==0 and ORDER[j]>0:continue
		var gap=mine-ahead(j)
		if gap<0. or gap==0. and j>k or o.done and made(j)>=Shore.to_end(ORDER[j],slot(j)):continue
		on=mini(on,int((RUSH if s().clock<aux("rush") else HASTE)*clampf((gap-APART)/2.,0.,1.)))
	if on<=0:return 0
	if aux("bar")<14*HZ and (_barred(place(k),place(k,.8),1.75) or _barred(place(k),place(k,2.),1.5)):
		blocked=true
		return 0
	return on

# Boats of the fleet, ours and theirs: the story does not sail through them.
func _barred(here,next,room):
	if !g.fleet or !g.porter:return false
	for c in g.fleet.items:
		if c.air or c.hp<=.0 or !g.fleet.afloat(c) or g.porter.metres(c.p,here[0])>9.:continue
		var gap=g.porter.abreast(next[0],-next[1].angle(),c.p,c.heading)
		if gap<room and gap<g.porter.abreast(here[0],-here[1].angle(),c.p,c.heading)+.001:return true
	return false

# The last crew has counted heads, and they are one short.
func mark():return Shore.to_gate(0,0)+Shore.QUEUE[0]-1.5
func _turns_back(k):
	if aux("gone")>0:return s().clock-aux("gone")<HZ
	# The old man sets out while she is still coming, so nobody waits for long.
	if ahead(k)>mark()+7.:return false
	if aux("back")==0:
		s().aux.back=s().clock
		s().aux.turn=0
		if aux("threat") in [1,2]:_over()
		for i in 2:drive_off(i,60,false)
		v.tale.event("last")
	return ahead(k)<=mark()

func _danger(k,m):
	if s().lost>=total()-int(task().least) or moved[k]<4:return
	var p=place(k)[0]
	var hit=""
	for i in 2:
		if watching(i) and Shore.metres(skiff_at(i)[0],p)<SIGHT-.4:hit="patrol"
	if hit=="":return
	var key="h%d"%k
	if aux("shield")>0:
		s().aux.shield=0
		s().aux.ward=s().clock
		s().aux.brave=0
		g.inform("The pilot's men draw their arrows off. That boat is safe.",4.)
		g.mixbus.spot("shatter",Shore.STATION[0],.6,.2,884)
		g.fx.burst(Shore.STATION[0],g.FIRE,.9)
		return
	if s().clock-aux("ward")<6*HZ and aux("ward")>0:return
	if aux(key)==0:
		s().aux[key]=s().clock
		s().aux.brave=0
		g.fx.burst(p,g.FIRE,.8)
		g.mixbus.spot("shatter",p,.6,.2,884)
		g.inform("A patrol has seen that boat. The keeper stops them.",3.5)
		v.trace(["boat hit",k+1,hit])
	elif s().clock-aux(key)>4*HZ:
		m.done=2
		s().lost+=1
		s().aux.when=s().clock
		s().aux[key]=s().clock
		g.fx.burst(p,g.FIRE,1.3)
		g.mixbus.spot("shatter",p,.9,.2,885)
		g.inform("She's gone. The crew's swimming for East, swearing.",4.)
		v.trace(["boat lost",k+1,hit])

# --- landings -------------------------------------------------------------------------
func living():
	s().foes=v.front.surviving(s().foes)
	return s().foes.size()

# No more of them than our people can handle, and never one landing on another.
func _strength():
	var n=0
	for u in g.units:
		if !u.team and u.hp>.0 and u.role not in ["hand","echo"] and !u.get("mustered",false) and v.eligible(u) and u.p.distance_to(Shore.bell(v))<30.:n+=1
	return n

# How many soldiers of landing n are still on their feet.
func left(n):
	var list=0
	for id in s().foes:
		if id>=aux("from%d"%n) and id<=aux("upto%d"%n):list+=1
	return list

# The oldest landing that is not beaten yet, 0 if there is none.
func landing():
	for n in range(1,s().wave+1):
		if aux("won%d"%n)==0:return n
	return 0

# A game saved before every landing counted for itself: whoever is there belongs to
# the last one, and those before it are over.
func _old_landings():
	var a=s().aux
	if s().wave==0 or a.has("men%d"%s().wave):return
	for n in range(1,s().wave):
		if !a.has("men%d"%n):a["won%d"%n]=1
	var n=s().wave
	a["men%d"%n]=s().foes.size()
	a["from%d"%n]=s().foes.min() if !s().foes.is_empty() else 0
	a["upto%d"%n]=s().foes.max() if !s().foes.is_empty() else 0
	if s().foes.is_empty() and aux("band")>=n:a["won%d"%n]=1

func _raid():
	var alive=living()
	_old_landings()
	for n in range(1,s().wave+1):
		if aux("won%d"%n)==0 and left(n)==0:_beaten(n)
	if through()>=total() or aux("back")>0 or aux("begun")==0 or s().wave>=RAIDS.size() or v.tale.breather():return
	if s().clock<aux("next_raid") or alive>2:return
	var n=s().wave
	var from=BEACHES[n%2]
	var size=clampi(ceili(_strength()*.34*v.tale.raid_scale()),2,RAIDS[n])
	var band=v.front.raid(from,site(),size,false,"sea")
	if band.is_empty():
		s().aux.next_raid=s().clock+5*HZ
		return
	s().foes.append_array(band)
	s().wave+=1
	s().aux["from%d"%s().wave]=band.min()
	s().aux["upto%d"%s().wave]=band.max()
	s().aux["men%d"%s().wave]=band.size()
	s().head=from
	s().muster=site()
	s().aux.next_raid=s().clock+42*HZ
	g.mixbus.spot("horn",from,.3,9.,830+n)
	g.inform("Red sails in the west. Soldiers are coming for the bell.",4.)
	v.tale.event("raid%d"%s().wave)

# The next boat that still lies at her mooring, -1 if all are under way.
func waiting():
	for k in total():
		if s().marks[k].at==0:return k
	return -1

# What a beaten landing does right now. Only what is true is promised.
func _prize():
	if waiting()<0:return "the boats row faster"
	if [0,1].any(_burning):return "the next boat goes after the raft"
	return "the next boat goes"

# What a won fight is worth: open water, and the next boat right away.
func _beaten(n):
	var a=s().aux
	a["won%d"%n]=1
	a.band=aux("band")+1
	if s().foes.is_empty():a.next_raid=maxi(s().clock+12*HZ,mini(aux("next_raid"),s().clock+16*HZ))
	if through()>=total():return
	if aux("back")>0:
		# The last boat is already on her way in for the keeper.
		g.inform("Landing beaten! The way is clear for the keeper and the last boat.",4.5)
		g.fx.ritual(Shore.bell(v),4,2.2)
		v.trace(["party beaten",n,"keeper"])
		return
	for i in 2:drive_off(i,LULL,false)
	if aux("threat") in [1,2] and !watching(aux("threat")-1):_over()
	var next=waiting()
	if next<0:a.rush=s().clock+20*HZ
	else:a.run=maxi(aux("run")+roundi(SPACE*50.),ceili(due(next)*100.)+1)
	a.hush=0
	a.begun=1
	g.inform("Landing beaten! The patrols turn away and %s."%_prize(),4.5)
	g.fx.ritual(Shore.bell(v),4,2.2)
	v.trace(["party beaten",n,"boat",next+1])
	v.tale.event("won%d"%a.band)

# --- our own skiffs -------------------------------------------------------------------
# While the boats leave, this water belongs to them. A skiff of ours that lies in it
# makes room by herself, and no order takes one across it (fleet.gd route_preview).
const CLOSED="Those waters belong to the fishing boats now. Wait until they are through."

# Half metres of the chart where a hull, whichever way it lies, would be in the way:
# half a hull and what the others ask for between two keels (see _barred).
static var field={}
static func _field()->Dictionary:
	if !field.is_empty():return field
	var rows=[[Shore.lane(0,0),0.,3.6],[Shore.way("round",0),0.,4.9],[Shore.way("round",1),0.,4.9],[Shore.way("raft",0),0.,4.9],[Shore.way("raft",1),0.,4.9]]
	for i in [1,2]:
		for k in 4:rows.append([Shore.lane(i,k),Shore.way("trunk").long,3.6])
	for row in rows:
		var d=0.
		while d<=row[0].long-row[1]:
			_stamp(Shore.at(row[0],d),row[2])
			d+=1.
	_stamp(Shore.STATION[0],4.)
	for i in 2:_stamp(Shore.at(Shore.way("raft",i),Shore.way("raft",i).long),6.2)
	return field
static func _stamp(p,r):
	var flat=cos(p.y/Shore.EARTH)
	var wide=ceili(r*2./flat)
	for y in range(-ceili(r*2.),ceili(r*2.)+1):
		for x in range(-wide,wide+1):
			if Vector2(x*flat,y).length()<=r*2.:field[Vector2i((p*2.).round())+Vector2i(x,y)]=true
func _in_lane(p)->bool:return _field().has(Vector2i((p*2.).round()))

# More water than usual between a skiff of ours and each of hulls(): a patrol wants a lot.
func room()->Array:
	var list=[]
	for row in _shown(s().clock):
		if row[4]<.1:list.append(1.35 if row[2] else .3)
	for i in 2:
		if raft_at(i)!=null:list.append(.8)
	return list

func busy():return through()<total()
# Does this way come into that water, other than on the way out of it?
func bars(from,route)->bool:
	if !busy():return false
	var p=from
	var inside=_in_lane(p)
	for q in route:
		for i in range(1,maxi(1,ceili(p.distance_to(q)*2.))+1):
			var now=_in_lane(p.lerp(q,float(i)/maxi(1,ceili(p.distance_to(q)*2.))))
			if now and !inside:return true
			inside=now
		p=q
	return inside

func _clear_water():
	if !g.fleet or !busy():return
	for c in g.fleet.items:
		if c.team or c.air or c.hp<=.0 or !g.fleet.afloat(c) or c.has("aside"):continue
		if c.phase=="moving":
			if !bars(c.p,c.route.slice(c.index)):continue
		elif !_in_lane(c.p):continue
		if c.phase=="unloading" or !c.waiting.is_empty() and s().clock%(6*HZ)>=HZ:continue
		var way=PackedVector2Array()
		if _in_lane(c.p):
			way=g.fleet.feel_way(c,func(p):return -1 if _in_lane(p) else 0,4000)
			if way.is_empty():continue
		for id in c.waiting.duplicate():
			var u=g.by_id(id)
			if u:g.fleet.release(u)
		c.phase="idle"
		c.dst=null
		c.target=null
		c.route=PackedVector2Array()
		c.index=0
		c.dock=null
		c.loading=null
		c.drop=null
		c.queued=null
		if !way.is_empty():c.aside={"by":0,"home":way[-1],"route":way,"index":0,"spot":way[-1],"there":false,"back":true,"until":0,"berth":false}
		g.inform("Our skiff makes room for the fishing boats.",3.)
		v.trace(["skiff makes room",c.id,c.p,way[-1] if !way.is_empty() else c.p])

# --- what the player is told -------------------------------------------------------------
func done():
	if through()<total():return false
	return living()==0 or s().clock-aux("when")>10*HZ

func leave():
	s().memory.boats8=clampi(s().count,int(task().least),12)
	var u=Shore.keeper(v)
	if u:Shore.embark(v,u)
	s().caravan.clear()

func target():return Shore.bell(v)
func working():return s().flag and aux("hold")==0
func progress():return "%d of %d boats through%s"%[s().count,total(),"" if s().lost==0 else ", %d lost"%s().lost]
func ratio():return float(through())/total()
func threatened():return !s().foes.is_empty() and foes(site(),9.)>0
# Soldiers of a landing are ashore: how many of it are left, and what it is worth.
func fighting():
	if landing()==0 or aux("back")>0 or through()>=total():return false
	for id in s().foes:
		var u=g.by_id(id)
		if u and !u.ship and u.p.distance_to(site())<16.:return true
	return false
func _fight():
	var n=landing()
	return "Landing %d: %d of %d soldiers left. Beat them and %s."%[n,left(n),aux("men%d"%n),_prize()]
func hint():
	if through()>=total():return "The boats are through. Beat the last soldiers at East." if !s().foes.is_empty() else "The boats are through."
	if aux("back")>0:return "The last boat takes the keeper aboard. Keep the soldiers away from him."
	if aux("hold")==2:return "Soldiers hold the bell and the boats have stopped. Select everyone and right-click the bell at East."
	if aux("hold")==1:return "The keeper is alone and the boats are slow. Send your people to the bell at East."
	if fighting():return _fight()
	if aux("begun")==0:return "Stay at the bell. The keeper sends the boats in a moment."
	if !s().flag:
		if s().clock<aux("hush"):return "You have stopped the boats. The keeper sends them on in a moment."
		return "Stay at the bell. The boats wait for the %s to pass, then the keeper sends them on."%("raft" if aux("threat")>2 else "patrol")
	return "Keep your people at the bell and beat whoever lands. The boats go by themselves."
# What stays on the bottom line of the screen, without asking for it.
func banner():
	if through()>=total() or aux("back")>0:return ""
	if aux("begun")>0:
		if aux("hold")==2:return "Soldiers hold the bell and the boats have stopped. Right-click the bell with your people."
		if aux("hold")==1:return "The keeper is alone and the boats are slow. Right-click the bell with your people."
	if fighting():return _fight()
	if through()==0 and aux("begun")>0:return "Stay at the bell and beat whoever lands. The boats go by themselves."
	for i in 2:
		if _burning(i):return "A burning raft in the channel"
	return ""
func calls():return [{"p":Shore.bell(v),"h":1.85}] if aux("hold")>0 and through()<total() and aux("back")==0 else []

# --- pictures -------------------------------------------------------------------
# The ways of all these boats as [place, heading]: no raider moors in them
# (arrivals_gate.gd).
func lanes():
	var list=[]
	for row in [[0,0],[1,0],[1,3],[2,0],[2,1]]:
		var line=Shore.lane(row[0],row[1])
		for d in range(0,int(line.long)+1,2):
			var at=Shore.pose(line,float(d))
			list.append([at[0],-at[1].angle()])
	return list

# Where every hull is by the rules, as [place, heading]: for the boats that have
# to keep clear of them.
func hulls()->Array:
	var list=[]
	for row in _shown(s().clock):
		if row[4]<.1:list.append([row[0],-row[1].angle()])
	for i in 2:
		var at=raft_at(i)
		if at!=null:list.append([at[0],-at[1].angle()])
	return list

func boats(now):return _shown(now)

func _shown(now):
	var list=[]
	# They are moved every fourth tick; the picture fills in between.
	var late=1.-clampf((now-(s().clock-s().clock%4))/4.,0.,1.)
	for k in total():
		var m=s().marks[k]
		if m.done==2:
			var t=(now-aux("h%d"%k))/HZ
			if t<6.:list.append(place(k)+[false,.0,t*.3])
			continue
		# Out past the point and into the dark.
		if m.done==1 and made(k)>=Shore.to_end(ORDER[k],slot(k)):continue
		var at=place(k,-moved.get(k,0)*.01*late)
		if last(k) and aux("back")>0:at[1]=_nosed(at,now)
		list.append(at+[false,1.2 if m.done else (1.5 if s().flag or aux("back")>0 else .12) if m.at>0 else .5,.0])
	# The pilot's men lie off the mouth of the channel until they are needed.
	if aux("shield")>0 or aux("ward")>0:list.append(Shore.STATION+[false,1.2 if aux("shield")>0 else .3,.0])
	for i in 2:list.append(skiff_at(i,-moved.get("q%d"%i,0)*.01*late)+[true,1.1,.0])
	return list

# The last boat puts her bow towards the old man, and back into the channel.
func _nosed(at,now):
	var k=1.-smoothstep(mark(),mark()+2.5,ahead(total()-1))
	if aux("gone")>0:k*=1.-smoothstep(0.,2.,(now-aux("gone"))/HZ)
	var to=Shore.STEP-at[0]
	return at[1].rotated(at[1].angle_to(to)*.4*k)

# Two burning rafts: [p, heading, 0..1 how far she is lit, 0..1 how far sunk].
func rafts(now):
	var list=[]
	var late=1.-clampf((now-(s().clock-s().clock%4))/4.,0.,1.)
	for i in 2:
		var ticks=aux("f%d"%i)-moved.get("f%d"%i,0)*late
		var at=raft_at(i,maxf(.01,ticks)) if aux("f%d"%i)>0 else null
		if at==null:
			list.append(null)
			continue
		var t=ticks/HZ
		list.append([at[0],at[1],smoothstep(0.,2.4,t),smoothstep(0.,FOUNDER,t-raft_time(i))])
	return list

func swing():
	var since=(s().clock-aux("rung"))/float(HZ) if aux("rung")>1 else 9.
	return .55*exp(-since*.7)*sin(since*6.5) if since<6. else .02*sin(g.elapsed)
