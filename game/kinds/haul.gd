extends "res://kinds/together.gd"

# Eight on the rope. The hull creeps while people pull and lifts with the
# swell: call the pull just then and she comes twice as far. Fewer than
# eight can do it, only slower. Nobody on the rope can fight.
const SWELL=7        # seconds from one swell to the next
const LIFT=2.2       # how long it holds her up
const HEAVE=4        # seconds of work one good pull is worth
const LEAST=3
# What comes up with her, before anyone can see whose she was.
const SEEN=[[.22,"She moves. The weed is coming off her by the armful."],[.76,"There's paint under the weed. Careful with her now."]]

func need():return secs()*HZ*int(task().n)
func hands():return mini(int(task().n),crew().size())
func working():return s().timer<need() and foes(site(),3.)==0 and crew().size()>=LEAST
func beat():return (s().clock-s().phase_at)%(SWELL*HZ)
func swell():return (s().clock-s().phase_at)/(SWELL*HZ)
func lifted():return beat()>=int((SWELL-LIFT)*HZ)

func enter():
	s().aux.heave=0

func step():
	var pulling=working()
	if pulling:
		var before=s().timer
		s().timer=mini(need(),s().timer+hands())
		if before*2<need() and s().timer*2>=need():v.tale.event("half")
		var known=aux("known")
		if known<SEEN.size() and s().timer>=need()*SEEN[known][0]:
			s().aux.known=known+1
			g.inform(SEEN[known][1],5.)
			v.trace(["on the rope",known])
		if s().clock%20==0:
			for u in crew():
				if u.auto_chase:g.combat.unpin(u)
			if foes(site(),6.)==0:_line_up()
		if beat()==int((SWELL-LIFT)*HZ):g.mixbus.spot("tv_tide%d"%(1+swell()%3),site(),.42,.3,863)
		elif s().clock%(3*HZ)==0:g.mixbus.spot("tv_effort%d"%(1+swell()%2),site(),.3,1.2,864)
	var raids=task().get("raid",[])
	var due=task().get("raid_at",[])
	if s().clock%20==0:s().foes=v.front.surviving(s().foes)
	# Seconds of eight people's work, so a slow crew gets the same breath.
	if s().wave<raids.size() and s().timer>=int(due[s().wave])*HZ*int(task().n):
		var from=v._approach(site(),s().wave+v.index)
		var band=v.front.raid(from,site(),maxi(2,roundi(raids[s().wave]*v.tale.raid_scale())),false,"sea")
		if !band.is_empty():
			s().foes.append_array(band)
			s().wave+=1
			v.tale.event("raid%d"%s().wave)
			g.mixbus.spot("horn",from,.34,9.,845+s().wave)

# Whoever stands idle at the wreck takes a place on the rope, in pairs, and
# faces the boat. An order from the player always comes first.
func _line_up():
	var line=v.Shore.rope(v)
	var i=0
	for u in crew():
		if i>=line.spots.size():break
		var q=line.spots[i]
		i+=1
		if u.index<u.route.size() or u.foe or !w.passable(q):continue
		if u.p.distance_to(q)>.55:g.order(u,q)
		else:u.yaw=PI*.5-(-line.dir).angle()

# The hull on its rope, and which way to pull.
func sign(board,p,ink):
	board.draw_line(p+Vector2(-9,0),p+Vector2(7,0),ink,2.,true)
	board.draw_polyline(PackedVector2Array([p+Vector2(-4,-5),p+Vector2(-9,0),p+Vector2(-4,5)]),ink,2.,true)
	board.draw_arc(p+Vector2(9,-1),4.5,0.,PI,10,ink,2.,true)

func press():
	if !working() or aux("heave")>swell():return
	s().aux.heave=swell()+1
	if !lifted():
		g.inform("Too soon. Wait until the swell lifts her.",2.2)
		return
	s().timer=mini(need(),s().timer+HEAVE*HZ*hands())
	s().count=mini(100,s().count+1)
	g.fx.burst(site()+w.REACH.direction_to(site())*1.6,g.CYAN,.9,9)
	g.mixbus.spot("ropes",site(),.8,.2,865)
	g.shake.hit("bridge",site(),.35)
	v.tale.event("heave%d"%s().count)

func click(screen,_p):
	if !working() or !g.visible_at(site()):return false
	var q=site()+w.REACH.direction_to(site())*2.
	if g.position2(q,.5).distance_to(screen)>38.:return false
	press()
	return true

func button():
	if !working():return {}
	return {"id":"pull","label":"Pull now!" if lifted() and aux("heave")<=swell() else "Wait for the swell","on":lifted() and aux("heave")<=swell()}

func done():return s().timer>=need()
func ratio():return clampf(float(s().timer)/need(),0.,1.)
func progress():
	var here=crew().size()
	return "%d / %d on the rope"%[mini(here,task().n),task().n] if here<LEAST else "%d on the rope   %d%%"%[hands(),int(100.*ratio())]
func lacking():return v.short_handed(site(),LEAST)
func hint():
	if lacking():return v.more_over()
	if crew().size()<LEAST:return ""
	if foes(site(),3.)>0:return "They're in among the haulers. Clear them off the rope."
	return "Choose Pull now when the swell lifts her. More hands pull faster, up to eight."
func banner():return "Clear the rope" if foes(site(),3.)>0 else ("Under attack" if foes(site(),12.)>0 else "")
