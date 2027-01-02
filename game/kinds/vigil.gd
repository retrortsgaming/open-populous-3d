extends "res://kinds/base.gd"

# A flag in the dark. While it flies, boats find the gap in the reef and
# raiders find the hill. While it is down, both wait, but not for ever. Once the
# last boat that may turn back has done so, the rest come in whatever happens at
# the pole, as long as two of ours stand there, and the flag goes up by itself.
const HOLD=3.
const EVERY_RAID=24
const PASS=15        # seconds one boat takes to slip through

func enter():
	s().count=0
	s().lost=0
	s().flag=true
	s().marks.clear()
	s().aux.next_raid=s().clock+10*HZ

func post():return v.pole_spot()
func keeps():return [post()]
# People sent to the pole stop round the stone it stands beside, wherever there
# is room. Everybody at the stone counts.
func manned():return near(w.CROWN,3.95).size()>=2
func flying():return s().flag and aux("flew")==1
func through():return s().count+s().lost
func patience():return int(task().patience)
func spent():return s().lost>=int(task().n)-int(task().least)
const LOWERED=12*HZ

func click(screen,_p):
	if through()>=int(task().n) or !g.visible_at(post()):return false
	for h in [.3,.8,1.3,1.8]:
		if g.position2(post(),h).distance_to(screen)<30.:
			press()
			return true
	return false

func press():
	s().flag=!s().flag
	g.mixbus.spot("ropes",post(),.8,.2,821)
	if !s().flag:v.tale.event("down1")

func button():
	if through()>=int(task().n):return {}
	return {"id":"flag","label":"Drop the flag" if s().flag else "Raise the flag","on":!s().flag}

func living():
	s().foes=v.front.surviving(s().foes)
	return s().foes.size()

func step():
	var a=s().aux
	if s().clock%4:return
	var total=int(task().n)
	if through()>=total:
		if s().clock%HZ==0:living()
		return
	if !s().flag and spent() and aux("down")>=LOWERED:
		s().flag=true
		g.mixbus.spot("ropes",post(),.8,.2,821)
		g.inform("The last boats can't wait. The flag goes up again.",4.)
	var up=s().flag and manned() and (spent() or foes(post(),HOLD)==0)
	if up!=(aux("flew")==1):
		a.flew=int(up)
		if !up and s().count>0:v.tale.event("down1")
	if up:
		a.down=0
		a.up=aux("up")+4
		if a.up>=int(task().every)*HZ:
			a.up=0
			_boat(false)
	else:
		a.down=aux("down")+4
		if a.down>=patience()*HZ:
			a.down=0
			if s().lost<total-int(task().least):_boat(true)
			elif s().clock-s().phase_at>60*HZ:v.tale.event("waiting")
	if s().clock%HZ:return
	var alive=living()
	if up and s().clock>=aux("next_raid") and alive<10 and !v.tale.breather():
		var n=aux("raids")
		var size0=5 if (n+1)%3 else 7
		# The first climbers are few, so the rule can be learned.
		if n==0:size0=3
		size0=maxi(3,roundi(size0*v.tale.raid_scale()*v.strength()))
		var from=v._approach(site(),n%3)
		var band=v.front.raid(from,post(),size0,false,"sea")
		if !band.is_empty():
			s().foes.append_array(band)
			a.raids=n+1
			a.next_raid=s().clock+EVERY_RAID*HZ
			s().wave=n+1
			s().head=from
			g.mixbus.spot("horn",from,.3,9.,830+n)
			v.trace(["climbers",n+1,size0,"boats",s().count,s().lost])

func _boat(turned):
	if turned:s().lost+=1
	else:s().count+=1
	s().aux.last_boat=s().clock
	if s().marks.size()<24:s().marks.append({"id":"boat%d"%through(),"p":site(),"at":s().clock,"done":2 if turned else 1})
	if turned:
		v.tale.event("turned%d"%s().lost)
		g.inform("One of the boats is turning back." if !spent() else "No more boats turn back. Keep two people at the pole and the rest come through.",3. if !spent() else 5.)
	else:
		v.tale.event("count%d"%s().count)
		g.mixbus.spot("tv_paper1",post(),.4,.3,840)
	v.trace(["boat",s().count,s().lost])

func done():
	if through()<int(task().n):return false
	return s().foes.is_empty() or s().clock-aux("last_boat")>25*HZ

func leave():
	s().memory.boats3=clampi(s().count,int(task().least),9)

func target():return post()
# The arrow over the golden ball: from high up the pole stands behind the shrine.
func calls():return [{"p":post(),"h":2.12}] if through()<int(task().n) else []
func progress():return "%d of %d boats%s"%[s().count,int(task().n)," in" if s().lost==0 else ", %d lost"%s().lost]
func blocked():return !spent() and foes(post(),HOLD)>0
func ratio():return float(through())/float(task().n)
func headline():return ""
func hint():
	if through()>=int(task().n):return ""
	if !s().flag:
		var left=patience()-aux("down")/HZ
		return "The flag is down. A boat turns back in %d s. Click the pole to raise it."%maxi(0,left) if left<=25 else "The flag is down. No more climbers. Click the pole when you're ready."
	if !manned():return "Bring two people to the pole. The flag won't fly without them."
	if blocked():return "Clear the raiders off the pole. No boat passes while they are there."
	return "Keep two people at the pole. A boat comes through every %d seconds."%int(task().every)
func banner():
	if through()>=int(task().n):return ""
	if s().flag and !manned():return "Bring two people to the pole. The flag won't fly without them."
	if s().flag and blocked():return "Clear the raiders off the pole. No boat passes while they are there."
	return "Under attack" if s().foes.size()>0 and foes(post(),9.)>0 else ""
