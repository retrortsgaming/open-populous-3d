extends "res://kinds/base.gd"

# Two red lodges. The one by the water goes to the sea. The other has two
# lights in the window, and one more: people are shut in there. No power
# lands on that roof until three of ours have opened the door by hand. Which
# of the two comes first is up to the player.
# aux: held (site id), fell, door (work), out (tick), f<j> the people freed.
const Shore=preload("res://m08_shore.gd")
const AT_DOOR=2.7
const HOLD=6*HZ
const SOON=12*HZ
const BIG=["tsunami","earthquake","firestorm","skyfire","caldera","tempest","hornets","miasma","undertow"]
var lamps=[]

func enter():
	var a=s().aux
	# The house farther from the open shore is the one they locked.
	var best=-INF
	for row in v.state.sites:
		var gap=99.
		for i in 24:
			for r in [3.,4.5,6.,7.5,9.]:
				if w.altitude(row.p+Vector2.from_angle(TAU*i/24.)*r)<-.08:
					gap=minf(gap,r)
					break
		if gap>best:
			best=gap
			a.held=row.id
	if g.mana<51.:g.mana=51.
	if g.get("worship"):g.worship.stores.give(0,"tsunami",1)
	if !standing_held():a.out=s().clock

func house():
	for row in v.state.sites:
		if row.id==aux("held"):return row
	return {"id":0,"p":g.RED}
func standing_held():return v.standing().any(func(r):return r.id==aux("held"))
func other():
	for row in v.standing():
		if row.id!=aux("held"):return row
	return null
func opened():return aux("out")>0

func spares(site0):return !opened() and site0.id==aux("held")
func forbids(id,p):
	if opened() or id not in BIG or p.distance_to(house().p)>=6.:return ""
	return "Our people are locked in there. Open its door first."
func turned_away(id,p):
	if forbids(id,p)!="":v.tale.event("aim_held")

func at_door():return near(house().p,AT_DOOR+.75)

func step():
	var a=s().aux
	if aux("fell")==0 and other()==null:
		a.fell=s().clock
		_turn_out()
	if aux("fell")>0 and s().clock-a.fell>=SOON:v.tale.event("aim_held")
	if !opened():
		# Whoever stands there looks at the window first.
		if at_door().size()>=3:v.tale.event("aim_held")
		if at_door().size()>=3 and foes(house().p,4.)==0:
			a.door=aux("door")+1
			if int(a.door)%36==1:g.mixbus.spot("hut",house().p,.4,.3,7700)
			if a.door%20==0:
				for u in at_door():
					if u.auto_chase:g.combat.unpin(u)
			if a.door>=HOLD:_open()
	elif s().clock%4==0:Shore.hurry(v,"f",3,Shore.DOCKS[1],a.out,30)

# Whoever slept in the first house comes out of it angry.
func _turn_out():
	var row=null
	for r in v.state.sites:
		if r.id!=aux("held"):row=r
	if row==null:return
	var p=w.nearest(row.p+Vector2(0,-2.),6)
	s().foes.append_array(v.front.raid(p,house().p,maxi(3,roundi(5*v.tale.raid_scale()))))
	s().wave+=1
	v.trace(["turned out",row.id])

func _open():
	s().aux.out=s().clock
	var p=house().p
	var q=w.nearest(p+p.direction_to(Shore.DOCKS[1])*1.7,6)
	Shore.party(v,"f",3,q if q!=null else p)
	g.fx.burst(p,g.GOLD,1.2,14,.6)
	g.mixbus.spot("capture",p,.45,.4)
	g.inform("The door is open. They're out. Now the house can go.",4.)
	v.tale.event("door")
	v.trace(["the door",aux("held")])

func away():
	for j in 3:
		if aux("f%d"%j)>0:return false
	return true
func done():return opened() and v.standing().is_empty() and away()

func target():
	var o=other()
	if o!=null:return o.p
	return house().p
func working():return !opened() and aux("door")>0 and at_door().size()>=3
func lacking():return !opened() and v.short_handed(house().p,3)
func hint():
	if lacking():return v.more_over()
	if other()!=null:
		if opened():return "Everyone is out of the other one. Now bring down both lodges."
		if at_door().is_empty():return "Bring down the marked lodge. People are locked in the one with the lights: open its door with three of ours."
	if !opened():
		if foes(house().p,4.)>0 and near(house().p,9.).size()>0:return "First beat the soldiers around this house."
		return "People are locked in here. Keep three of ours at the door until they are out."
	return "Everyone is out. Now bring this house down." if standing_held() else "They're running for the boats."
# Nothing has moved for a while: the one thing to do now stays on the bottom line.
func banner():return hint() if v.tale.help_text()!="" else ""

func progress():
	if other()!=null and (opened() or at_door().is_empty()):return "%d of 2 lodges down"%(2-v.standing().size())
	if !opened():return "%d / 3 at the door"%mini(3,at_door().size())
	return "Bring it down" if standing_held() else "They're out"
func headline():return "" if other()!=null or opened() else "Two lights, and one more"
func ratio():
	var k=.0
	if aux("fell")>0:k+=.4
	k+=.4*clampf(float(aux("door"))/HOLD,0.,1.) if !opened() else .4
	if opened() and !standing_held():k+=.2
	return k
func calls():return [{"p":house().p,"h":2.2}] if other()==null and !opened() else []

func render(_dt):
	if Shore.blind():return
	if lamps.is_empty() and !opened():
		var p=house().p
		var to=(g.BASE-p).angle()
		for j in 3:
			var root=Node3D.new()
			g.board.add_child(root)
			nodes.append(root)
			# Two in the window, and one a little way off.
			var q=p+Vector2.from_angle(to+[-.32,.32,1.15][j])*.86
			root.transform=Transform3D(w.frame(q),w.spot(q,[.62,.62,.78][j]))
			var bulb=Shore.part(root,SphereMesh.new(),Shore.paint(Color("ffc277"),.5,.0,Color("ff9a3c"),3.),Vector3.ZERO)
			bulb.scale=Vector3(.14,.18,.14)
			var light=OmniLight3D.new()
			light.light_color=Color("ffb35a")
			light.omni_range=2.2
			light.shadow_enabled=false
			root.add_child(light)
			lamps.append([root,light])
	for j in lamps.size():
		if !is_instance_valid(lamps[j][0]):continue
		var on=!opened() and standing_held()
		lamps[j][0].visible=on
		if on:lamps[j][1].light_energy=1.2+.18*sin(g.elapsed*(7.+j)+j)

