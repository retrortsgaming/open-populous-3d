extends "res://kinds/base.gd"

# A beacon with a reason. Once the ring is ours and alight, a second boat
# steers in by it with the rest of the crew, and everybody else who can see
# the light comes too. While the light is out the boat waits off the rocks.
func secs():return int(task().secs)
func gate():return v.gate_index()
func lit():return v.secure(gate())
func sailing():return aux("lit")>0 and aux("in")==0
func sailed():return clampf(float(s().timer)/(secs()*HZ),0.,1.)

func step():
	var a=s().aux
	if s().clock%20==0:s().foes=v.front.surviving(s().foes)
	if aux("in")>0:return
	if !lit():return
	if aux("lit")==0:
		a.lit=s().clock
		v.tale.event("lit")
		g.fx.ritual(site(),4,2.6)
		g.inform("They've seen it. The second boat is coming in.",4.)
	s().timer+=1
	var t=s().timer
	var raids=task().raid
	if s().wave<raids.size() and t>=int(task().raid_at[s().wave])*HZ:
		var from=v.open_beach(site(),1+s().wave)
		var band=v.front.raid(from,site(),maxi(3,roundi(int(raids[s().wave])*v.tale.raid_scale())),false,"sea")
		if !band.is_empty():
			s().foes.append_array(band)
			s().wave+=1
			s().head=from
			v.tale.event("raid%d"%s().wave)
			g.mixbus.spot("horn",from,.34,9.,860+s().wave)
	if t>=secs()*HZ:_land()

func _land():
	s().aux["in"]=s().clock
	# They come with or without a free bed, like settlers. Only the 96 count.
	var room=clampi(g.omens.places(),0,int(task().crew))
	var keel=v.shore_view.second(1.) if v.shore_view else w.profile.landing.lerp(w.profile.cove,.075)
	for i in room:
		var u=g.spawn(w.profile.landing+Vector2(.3*i,-.8+.55*i),0,false,"mender" if i==1 else "guardian")
		if !u:continue
		# They came over by sea like the first eight, so they may sail the mast home.
		if !s().voyagers.is_empty():s().voyagers.landed.append(u.id)
		g.porter.from_boat(u,keel,w.profile.landing,18*i)
		g.order(u,site()+Vector2.from_angle(2.4*i)*2.2)
	g.mixbus.spot("launchboat",w.profile.landing,.5,.4,862)
	var said="The second boat is safe in. "+g.omens.FULL
	if room==1:said=g.omens.roofless("The second boat is in. 1 more of ours is ashore.")
	elif room>1:said=g.omens.roofless("%d more of ours are ashore. One of them is a Priest."%room)
	g.inform(said,4. if room and !g.omens.homeless() else 5.5)
	v.tale.event("boat1")
	v.trace(["second boat",room,g.player_count,g.limit])

func done():
	if aux("in")==0:return false
	var since=s().clock-aux("in")
	return since>=2*HZ and (s().foes.is_empty() or since>45*HZ)

func ratio():return sailed()
func progress():
	if aux("in")>0:return "Ashore"
	if aux("lit")==0:return "Reach   %d%%"%roundi(100.*maxf(0.,g.gates[gate()].v))
	return "Boat coming in   %d%%"%roundi(100.*sailed()) if lit() else "The boat is waiting"
func hint():
	if aux("in")>0:return "Drive the last raiders off the beach."
	if aux("lit")==0:return ""
	return "Hold Reach until the second boat is in. The red sails can see the light too." if lit() else "The light is out and the boat can't find the channel. Win Reach back."
func banner():return "Under attack" if !s().foes.is_empty() and foes(site(),12.)>0 else ""
func working():return aux("lit")>0 and lit()
