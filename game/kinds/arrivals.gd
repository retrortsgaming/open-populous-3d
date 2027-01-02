extends "res://kinds/base.gd"

# Boats full of people, one after another, on three beaches. A family goes to
# a door and needs a bed for every one of them. No bed: they wait by a fire or
# at the hearth, and a clock runs that only a tended fire can stop. Housed
# families give back whoever wants to help. TASKS: n, beaches, gap, patience.
# Stage of a boat (marks.done): 0 at sea, 1 walking up, 2 waiting, 3 housed,
# 4 on the way to the reeds, 5 gone, 6 the boy, waiting for an answer.
const FAMILIES=[
	{"n":3,"gift":["hand"],"tell":"They're in. One of them knows how to build."},
	{"n":2,"gift":[],"tell":"They've gone straight up the stairs."},
	{"n":3,"gift":["slinger"],"tell":"The tired woman has put her pack down. She's kept a bow."},
	{"n":5,"gift":["slinger","guardian"],"tell":"Two families, one room. Two of them want to stand watch."},
	{"n":1,"gift":[],"tell":"The boy is asleep on his feet. Someone carried him in."},
	{"n":3,"gift":["mender"],"tell":"A Priest came in with them. He asked who was hurt."},
	{"n":3,"gift":["guardian","guardian"],"tell":"The fishermen won't lie down. They asked where to stand."}]
const BOY=4
const SAIL=13
const ANSWER=25
var card

func total():return int(task().n)
func boats():return s().marks.filter(func(m):return m.id.begins_with("boat"))
func number(m):return int(m.id.substr(4))-1

func enter():
	s().count=0
	s().lost=0
	s().pins=0
	s().marks.clear()
	for k in int(task().get("beaches",3)):
		s().marks.append({"id":"beach%d"%k,"p":v.open_beach(g.BASE,k),"at":0,"done":0})
	var reeds=v._approach(v.locate("reach").lerp(g.BASE,.8),2)
	if reeds.distance_to(g.BASE)<11. or !w.reachable(reeds,g.BASE):reeds=s().marks[-1].p
	s().marks.append({"id":"reeds","p":reeds,"at":0,"done":0})

func place(id):
	for m in s().marks:
		if m.id==id:return m.p
	return g.BASE

func folk(m):
	var list=[]
	var first=aux("f%d"%number(m))
	if first==0:return list
	for j in FAMILIES[number(m)].n:
		var u=g.by_id(first+j)
		if u and !u.team and u.get("mustered",false):list.append(u)
	return list

# Settlers who joined when every bed was taken sleep outside. A new bed goes to
# the family at the door first, so taking them in turns no family away.
func rooms():return g.limit-g.player_count-g.training.size()-int(g.respawn>0)+aux("outside")

func _count_outside():
	var joined=g.omens.settlers.filter(func(o):return o.state=="joined").size()
	var fresh=joined-aux("joined")
	if fresh<=0:return
	s().aux.joined=joined
	s().aux.outside=aux("outside")+mini(fresh,maxi(0,-rooms()))

func step():
	if s().clock%4:return
	_count_outside()
	var rows=boats()
	if rows.size()<total() and age()>=(4+rows.size()*int(task().gap))*HZ:
		var k=rows.size()
		s().marks.append({"id":"boat%d"%(k+1),"p":place("beach%d"%(k%int(task().get("beaches",3)))),"at":s().clock,"done":0})
		v.trace(["boat sails in",k+1])
	for m in rows:
		match m.done:
			0:
				if s().clock>=m.at+SAIL*HZ:_land(m)
			1:_walk_up(m)
			2:_wait(m)
			4:_go_on(m)
			6:
				if s().clock>=aux("ask")+ANSWER*HZ:answer(true)
				for u in folk(m):u.hp=u.max

func _land(m):
	var k=number(m)
	var first=0
	# The boy is a question to the player: he stands where they can see him.
	var at=_open_ground(m.p) if k==BOY else m.p
	for j in FAMILIES[k].n:
		var u=v.guest(at+Vector2.from_angle(j*2.4+k)*(.35+.3*j),j==2 or j==4 or k==BOY,_form(k,j),false)
		if !u:continue
		s().caravan.erase(u.id)
		g.porter.from_boat(u,v.Sails.family_shore(v,k)[0],m.p,16*j)
		if first==0:first=u.id
	if first==0:return
	s().aux["f%d"%k]=first
	m.done=6 if k==BOY else 1
	if k==BOY:s().aux.ask=s().clock
	if k!=BOY:g.fx.ritual(m.p,0,1.4)
	g.mixbus.spot("tv_board%d"%(1+k%3),m.p,.6,.3,700+k)
	v.tale.event("boat%d"%(k+1))
	v.trace(["boat lands",k+1,"rooms",rooms()])

# Bare ground a few steps inland, as far from any tree as this beach allows.
func _open_ground(p):
	var inland=p.angle_to_point(g.BASE)
	for room in [2.4,1.8,1.2]:
		for ring in [2.,2.6,3.2,4.]:
			for i in 9:
				var q=p+Vector2.from_angle(inland+ceilf(i*.5)*.24*(1. if i%2 else -1.))*ring
				if w.reachable(q,g.BASE) and g.council.clear(q,room,g.council.nearby(q)):return q
	return p

# Where people stand while they wait: round the nearest fire, else the hearth.
func warm_place():
	var p=v.fire_near(g.BASE,15.)
	return p if p!=null else null

func _send(list,p,ring=1.):
	for j in list.size():
		var u=list[j]
		u.hp=u.max
		if u.index<u.route.size() and u.goal.distance_to(p)<ring+1.6:continue
		if u.p.distance_to(p)<ring+.9:continue
		var q=w.nearest(p+Vector2.from_angle(j*2.4+u.id)*ring,4)
		if q!=null:g.order(u,q)

func _walk_up(m):
	var list=folk(m)
	_send(list,g.BASE,3.)
	var there=list.any(func(u):return u.p.distance_to(g.BASE)<6.2)
	if there or s().clock-m.at>(SAIL+75)*HZ:
		if !_house(m):
			m.done=2
			g.inform("No bed for them yet. Build, expand, or light a fire near the hearth.",5.)

func patience(m):
	return int(task().patience)*HZ-aux("w%d"%number(m))

# A fire with one of ours beside it stops the clock. The tired woman's family
# only asks for the fire.
func kept_warm(m):
	var p=warm_place()
	if p==null:return false
	return number(m)==2 or !near(p,4.).is_empty()

func _wait(m):
	if _house(m):return
	var list=folk(m)
	var p=warm_place()
	_send(list,p if p!=null else g.BASE,2.5 if p!=null else 3.)
	if kept_warm(m):return
	var key="w%d"%number(m)
	s().aux[key]=aux(key)+4
	if patience(m)<=0:_turn_away(m)

func _turn_away(m):
	m.done=4
	s().aux["go%d"%number(m)]=s().clock
	s().lost+=1
	g.inform("They've gone on to the camp in the reeds, with a lantern.",4.5)
	v.trace(["sent on",m.id,s().count,s().lost])

func _go_on(m):
	var list=folk(m)
	var p=place("reeds")
	_send(list,p,.6)
	if list.is_empty() or list.any(func(u):return u.p.distance_to(p)<2.6) or s().clock-aux("go%d"%number(m))>60*HZ:
		for u in list:g.porter.leave(u,"away")
		m.done=5

func _house(m):
	var k=number(m)
	var row=FAMILIES[k]
	if rooms()<row.n:return false
	var door=g.BASE
	var list=folk(m)
	for u in list:
		door=u.p
		g.porter.leave(u,"door")
	m.done=3
	s().count+=1
	s().pins+=row.n-row.gift.size()
	g.village.capacity()
	for role in row.gift:
		var u=g.spawn(door,0,false,role)
		if u:g.porter.home_door(u,70)
	g.fx.ritual(door,4,1.7)
	g.mixbus.spot("hut",door,.4,.3,720+k)
	g.inform(row.tell,4.5)
	v.tale.event("open%d"%s().count)
	v.trace(["housed",m.id,s().count,"rooms",rooms()])
	return true

# The tired woman comes third, the fishermen last. Families have a mother.
func _form(k,j):return "woman" if (k==2 and j==0) or (j==1 and k not in [5,6]) else ""

# --- the boy in the red coat ---------------------------------------------------
func asking():
	for m in boats():
		if m.done==6:return m
	return null

func answer(yes):
	var m=asking()
	if m==null:return
	s().aux.boy=1 if yes else 2
	v.tale.event("boy_in" if yes else "boy_out")
	if yes:m.done=1
	else:_turn_away(m)
	v.trace(["the boy","in" if yes else "reeds"])

func click(screen,_p):
	if !card or !is_instance_valid(card) or asking()==null:return false
	var pick=card.pick(screen)
	if pick<0:return false
	g.mixbus.fx("click",.3)
	answer(pick==0)
	return true

func left():return maxi(0,ANSWER-(s().clock-aux("ask"))/HZ)

# --- goal ------------------------------------------------------------------------
func done():
	return s().count+s().lost>=total() and boats().all(func(m):return m.done in [3,5])

func leave():
	s().memory.homes7=clampi(s().count,0,7)
	s().memory.boy7=aux("boy",1)==1
	s().small.clear()

func waiting():return boats().filter(func(m):return m.done==2)

func target():
	var m=asking()
	if m==null:
		var list=waiting()
		if !list.is_empty():m=list[0]
	if m==null:
		for row in boats():
			if row.done in [0,1]:m=row
	if m==null:return g.BASE
	var people=folk(m)
	return people[0].p if !people.is_empty() else m.p

func calls():
	var list=[]
	for m in boats():
		if m.done in [2,6]:
			var people=folk(m)
			if !people.is_empty():list.append({"p":people[0].p,"h":1.05})
	return list

func progress():return "%d / %d housed%s"%[s().count,total(),"" if s().lost==0 else ", %d gone on"%s().lost]
func ratio():return float(s().count+s().lost)/total()
func working():return false

func hint():
	if asking()!=null:return "A boy in a red coat stands on the beach. Decide in %d s, or he comes in."%left()
	var list=waiting()
	if !list.is_empty():
		var m=list[0]
		var need=FAMILIES[number(m)].n-rooms()
		var beds="%d more bed%s"%[need,"" if need==1 else "s"]
		if kept_warm(m):return "They're warm by the fire. They still need %s. Build or expand a lodge."%beds
		return "They need %s, and they'll move on in %d s. Two people at a campfire near the hearth buy time."%[beds,patience(m)/HZ]
	if rooms()<3:return "Beds are running out. Build a lodge or expand one before the next boat. Flatten Land makes flat ground."
	return ""

func banner():return "Somebody is waiting outside" if !waiting().is_empty() else ""

# --- pictures ------------------------------------------------------------------------
func dress_red(u):
	if !is_instance_valid(u.body):return
	var cloth=preload("res://people.gd").cloth(g,u,1)
	if u.body.material_override!=cloth:
		u.body.material_override=cloth
		for item in u.model.find_children("*","MeshInstance3D",true,false):
			var key=item.get_meta("livery","")
			if key!="":item.mesh=g.craft.meshes[key+"1"]

func render(_dt):
	if DisplayServer.get_name()=="headless":return
	for m in boats():
		if number(m)==BOY:
			for u in folk(m):dress_red(u)
	if asking()!=null and !card:
		card=preload("res://kinds/arrivals_card.gd").new(self)
		g.hud.add_child(card)
		nodes.append(card)

func close():
	card=null
	super.close()
