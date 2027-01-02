extends "res://kinds/base.gd"

# Mission 9. Families come past the blockade three at a time, and a man with
# a lamp walks behind the last of them. Every time his party is well on its
# way the lamp turns round and goes back for the next one. Each party has its
# own trouble: a band ahead on the road, or riders on the heels of whoever is
# still waiting at the far end. Nobody dies: who is hurt sits down until
# somebody stands beside them.
#
# TASKS: n walkers in parties of 3, from, site. caravan[0] is the lamp.
# aux: party (the one the lamp is with), goneK (cm), backK, upID, homeID.
const Oracle=preload("res://oracle.gd")
const PARTY=3
const PACE=.70
const TURN=.42          # he goes back when his party is this far along
const APART=1.35
# party, how far it has come when the raid starts, "ahead" or "chase", size
const RAIDS=[[0,.24,"ahead",5],[1,.0,"chase",6],[2,.0,"chase",7],[2,.2,"ahead",5],[3,.06,"chase",7]]
const PRICE=40.         # Tempest or Trance must be within reach
var line=PackedVector2Array()
var total=0.
var pair=[]
var mark

func parties():return int(task().n)/PARTY
func party():return aux("party")
func gone(k):return aux("gone%d"%k)*.01

func _line():
	if line.size():return
	line=Oracle.road(w,v.locate(task().get("from","east")),site())
	total=maxf(1.,Oracle.measure(line))

func wake():_line()

func enter():
	_line()
	Oracle.disband(v)
	s().caravan.clear()
	s().small.clear()
	s().aux.party=0
	s().aux.back=0
	var tam=v.guest(line[0]+Vector2(1.4,-.6))
	if tam:s().aux.tam=tam.id
	_gather(0)
	g.mana=maxf(g.mana,PRICE)
	v.checkpoint()

func _gather(k):
	for j in PARTY:
		var u=v.guest(line[0]+Vector2.from_angle(j*2.1+k)*(.8+.3*j),j==2 and k!=2,"woman" if j==1 else "")
		if u:s().aux["p%d"%u.id]=k
	s().aux["gone%d"%k]=0
	s().aux["set%d"%k]=0

func lamp():
	var u=g.by_id(aux("tam"))
	return u if u and !u.team else null

func members(k):
	var list=[]
	for id in s().caravan:
		if aux("p%d"%id,-1)!=k or id==aux("tam"):continue
		var u=g.by_id(id)
		if u and !u.team:list.append(u)
	return list

func down():
	for id in s().caravan:
		var u=g.by_id(id)
		if u and u.hp<=2.:return u
	return null

func step():
	_line()
	if s().clock%8:return
	s().foes=v.front.surviving(s().foes)
	var a=s().aux
	if aux("climb")>0:
		_climb()
		return
	var tam=lamp()
	if !tam:
		if s().clock%HZ==0:
			tam=v.guest(Oracle.along(line,gone(party())-3.))
			if tam:a.tam=tam.id
		return
	_wounds()
	# The lamp has to be at the far end before the next party sets out.
	var waiting=aux("back")==1
	if waiting:
		Oracle.walk(g,tam,line[0],1.6)
		if tam.p.distance_to(line[0])<3.4 and members(party()).all(func(u):return u.hp>2.):
			a.back=0
			a["set%d"%party()]=s().clock
	for k in party()+1:
		if k==party() and waiting:
			for u in members(k):
				if u.hp>2.:Oracle.walk(g,u,line[0]+Vector2.from_angle(u.id*2.4)*1.2,1.7)
			continue
		_lead(k)
	if !waiting and tam.hp>2.:
		var tail=members(party()).size()
		Oracle.walk(g,tam,Oracle.along(line,gone(party())-APART*(tail+.7)),.8)
		if party()<parties()-1 and gone(party())>=total*TURN and s().caravan.size()+PARTY<=8:
			a.party=party()+1
			a.back=1
			_gather(party())
			v.tale.event("turn%d"%party())
			g.mana=maxf(g.mana,PRICE)
	_arrivals()
	_ambush()
	if s().count>=int(task().n) and members(party()).is_empty():
		a.climb=s().clock
		v.tale.event("last")
		for id in s().foes:
			var foe=g.by_id(id)
			if foe and foe.p.distance_to(site())>16.:g.combat.unpin(foe)

func _wounds():
	var a=s().aux
	for id in s().caravan:
		var u=g.by_id(id)
		if !u or u.team:continue
		if u.hp>2.:
			Oracle.tend(u)
			continue
		u.hp=1.5
		u.stun=.4
		v.tale.event("down")
		var key="up%d"%u.id
		# The man with the lamp gets up by himself. He always did.
		a[key]=aux(key)+(8 if id==aux("tam") or near(u.p,2.2).size()>0 else 1)
		if a[key]>=3*HZ:
			u.hp=u.max*.5
			a.erase(key)

func _lead(k):
	var band=members(k)
	if band.is_empty():return
	var head=Oracle.along(line,gone(k))
	var safe=foes(head,4.4)==0 and band.all(func(u):return u.hp>2.)
	# They wait for whoever fell behind.
	if safe and band[0].p.distance_to(head)<3.2:
		s().aux["gone%d"%k]=roundi(minf(total,gone(k)+PACE*8./HZ)*100.)
	# Nobody of ours for half a minute: the raiders take what lies on the road
	# and go. It costs time, never a family.
	var key="stuck%d"%k
	if safe or near(head,12.).size()>0:s().aux.erase(key)
	else:
		s().aux[key]=aux(key)+8
		if aux(key)>30*HZ:
			s().aux.erase(key)
			for uid in s().foes.duplicate():
				var foe=g.by_id(uid)
				if foe and foe.p.distance_to(head)<12.:v.front._retire(v.front._row(),uid)
	for j in band.size():
		if band[j].hp>2. and safe:Oracle.walk(g,band[j],Oracle.along(line,gone(k)-APART*j))
		elif !safe and band[j].hp>2.:Oracle.halt(band[j])

func _arrivals():
	for id in s().caravan.duplicate():
		if id==aux("tam"):continue
		var u=g.by_id(id)
		if !u or u.team:
			s().caravan.erase(id)
			s().small.erase(id)
			s().count=mini(int(task().n),s().count+1)
			continue
		if gone(aux("p%d"%id))<total-.5 or u.p.distance_squared_to(site())>46.:continue
		s().caravan.erase(id)
		s().small.erase(id)
		s().aux.erase("p%d"%id)
		u.hp=u.max
		var seat=w.nearest(site()+Vector2.from_angle(s().count*2.4)*(2.4+.22*s().count),6)
		if seat!=null:g.order(u,seat)
		s().count+=1
		v.tale.event("count%d"%s().count)
		if s().count*2>=int(task().n):v.tale.event("half")
		g.fx.burst(u.p,g.GOLD,.5,6)

func _ambush():
	if s().wave>=RAIDS.size() or v.tale.breather():return
	var row=RAIDS[s().wave]
	if party()<row[0]:return
	if party()==row[0] and row[1]>0. and gone(party())<total*row[1]:return
	if s().foes.size()>9:return
	var origin=null
	var aim=Oracle.along(line,gone(party()))
	if row[2]=="ahead":
		var spot=Oracle.along(line,minf(total-6.,gone(party())+12.))
		var side=(spot-aim).orthogonal().normalized()
		for r in [7.,-7.,4.,-4.,0.]:
			origin=w.nearest(spot+side*r,3)
			if origin!=null and w.reachable(origin,aim):break
	else:
		# Down the road from the red village, on their heels.
		var back=Oracle.road(w,line[0],g.RED)
		origin=Oracle.along(back,13.)
		aim=line[0].lerp(aim,.5) if aux("back")==0 else line[0]
	if origin==null:origin=v._approach(aim,s().wave)
	var post=w.nearest(aim,6)
	var band=v.front.raid(origin,post if post!=null else aim,maxi(3,roundi(row[3]*v.tale.raid_scale())))
	if band.is_empty():return
	s().foes.append_array(band)
	s().wave+=1
	s().head=origin
	v.tale.event("raid%d"%s().wave)
	g.mixbus.spot("horn",origin,.34,9.,850+s().wave)
	g.clickmark=origin
	g.marking=1.6
	g.inform("Riders on the road behind them." if row[2]=="chase" else "They're waiting for them on the road ahead.",4.)

# The last child is over. The lamp turns round, and goes up the hill.
func _climb():
	var tam=lamp()
	if !tam:return
	tam.hp=maxf(tam.hp,tam.max*.5)
	tam.stun=0.
	var top=v.locate("crown")+Vector2(.4,2.6)
	var foot=w.nearest(top,6)
	Oracle.walk(g,tam,foot if foot!=null else top,1.2)

func done():
	return s().clock%8==0 and aux("climb")>0 and s().clock-aux("climb")>=9*HZ

func leave():
	Oracle.disband(v)
	s().small.clear()
	s().caravan.clear()
	var tam=lamp()
	if tam:s().caravan.append(tam.id)

func target():
	if aux("climb")>0:
		var tam=lamp()
		return tam.p if tam else site()
	var hurt=down()
	if hurt:return hurt.p
	if !s().foes.is_empty():
		var best=null
		for uid in s().foes:
			var u=g.by_id(uid)
			if u and u.hp>0. and (best==null or u.p.distance_squared_to(s().head)>best.p.distance_squared_to(s().head)):best=u
		if best:return best.p
	if aux("back")==1:return line[0] if line.size() else v.locate("east")
	return Oracle.along(line,gone(party())+2.)
func headline():return "The lamp turns round" if aux("climb")>0 else ""
func progress():
	if down():return "Someone is down"
	if aux("climb")>0 or aux("back")==1 or total<=0.:return "%d of %d across"%[s().count,task().n]
	return "Party %d at %d%%, %d of %d"%[party()+1,roundi(100.*gone(party())/total),s().count,task().n]
# Whoever is on the road and has soldiers right in front of them.
func halted():
	for k in party()+1:
		if k==party() and aux("back")==1 or members(k).is_empty():continue
		if foes(Oracle.along(line,gone(k)),4.4)>0:return true
	return false
func ratio():return clampf(s().count/float(task().n),0.,1.)
func banner():
	if aux("climb")>0 or line.is_empty():return ""
	if down():return "Stand beside the one who sat down. They'll get up again."
	if halted():return "They have stopped. Clear the soldiers off the road in front of them."
	if !s().foes.is_empty():return "Under attack"
	return "The lamp goes back for party %d of %d"%[party()+1,parties()] if aux("back")==1 else ""
func working():return aux("climb")>0 or aux("back")==1 and s().foes.is_empty()
func hint():
	if aux("climb")>0:return "Everyone is across. He isn't coming down. He's going up."
	if down():return "Stand beside the one who sat down. They'll get up again."
	if halted():return "They walk on when no soldier is close to them. Clear the road in front of them."
	if !s().foes.is_empty():return "Trance turns the men who chase them. Tempest closes the road behind them."
	if aux("back")==1:return "He's gone back for the next ones. Cover East until they set out."
	return ""
func calls():
	var hurt=down()
	return [{"p":hurt.p,"h":1.}] if hurt else []

func render(dt):
	if pair.is_empty():
		pair=Oracle.make_lamp(g)
		nodes.append_array(pair)
	Oracle.hold_lamp(g,pair,lamp())
	var walkers=[]
	for id in s().caravan:
		var u=g.by_id(id)
		if u and !u.team and id!=aux("tam"):walkers.append(u)
	mark=Oracle.sign(self,mark,dt,lamp(),walkers)
