extends RefCounted

# Small contextual callouts for characters, towers and transport. Click tests
# are evaluated from the actual input, independently of hover timing.
var h
var g
var current=""
var box=Rect2()
var title=""
var detail=""
var since=0
var cursor_shape=Input.CURSOR_ARROW
var map_hint=""
var next_scan=0
var last_scan=Vector2(-1,-1)
var kind=""

func _init(hud):
	h=hud
	g=hud.game

func cursor_as(shape):
	if cursor_shape==shape:return
	cursor_shape=shape
	if !g.qa and !g.get("pointer"):Input.set_default_cursor_shape(shape)

func reset():
	current=""
	box=Rect2()
	map_hint=""
	kind=""
	next_scan=0
	cursor_as(Input.CURSOR_ARROW)

func scouting():
	return g.get("scout")!=null and g.scout.selected

func scout_chart(pivot,scale0):
	if !scouting():return
	var clip=h.mapbox.grow(-6.)
	var p=(pivot+g.scout.p*scale0).round()
	if clip.has_point(p):
		var radius=g.scout.radius*scale0.x
		if h.mapbox.grow(-radius-1.).has_point(p):h.brush.draw_arc(p,radius,0.,TAU,32,Color(h.JADE,.67),1.2,true)
		h.brush.draw_circle(p,4.7,h.SHADE,true,-1,true)
		h.brush.draw_circle(p,3.,h.JADE,true,-1,true)
	if g.scout.target==null:return
	var goal=(pivot+g.scout.target*scale0).round()
	if clip.has_point(goal):h.marked(goal,5.,h.JADE)

func scout_panel(x,y):
	var bar=Rect2(x-284,y-118,568,41)
	h.orders.context=bar
	h.strip(bar,.94)
	h.label(h.bold,"Battle scout",x-269,y-92,16,h.SHELL,0,108)
	var intel=g.scout.hint()
	if intel=="No foes in sight":intel="Archer on board"
	h.label(h.pen,intel,x-156,y-92,15,h.PALE,0,206)
	h.side_button("watch_scout",Rect2(x+58,y-114,107,33),"Release" if g.tracking else "Follow","T")
	h.side_button("leave_scout",Rect2(x+168,y-114,110,33),"Deselect","Esc")

func map_camp(screen):
	if !g.get("omens") or !h.mapbox.has_point(screen):return null
	var pivot=h.mapbox.get_center()
	var scale0=h.mapbox.size/g.world.view
	var clip=h.mapbox.grow(-4.)
	var seen={}
	for s in g.omens.settlers:
		if s.state!="free" or seen.has(s.camp):continue
		var p=(pivot+s.p*scale0).round()
		if !clip.has_point(p):continue
		seen[s.camp]=true
		var distance2=screen.distance_squared_to(p)
		if distance2>25.:continue
		# Keep a nearby gate and the hearth clickable even when the dots touch.
		for gate in g.gates:
			if screen.distance_squared_to((pivot+gate.p*scale0).round())<=distance2:return null
		for home in g.world.homes:
			if screen.distance_squared_to((pivot+home*scale0).round())<=distance2:return null
		return s
	return null

func settler_at(screen,ground):
	if g.distance>=54. or !g.get("omens"):return null
	var best=1.
	var hit=null
	var cam:Camera3D=g.cam
	for s in g.omens.settlers:
		if s.state!="free":continue
		if ground!=null and s.p.distance_squared_to(ground)>81.:continue
		if !g.visible_at(s.p):continue
		var top=g.world.spot(s.p,.78)
		if !cam.is_position_in_frustum(top):continue
		var up=cam.unproject_position(top)
		var base=g.position2(s.p,.07)
		var radius=clampf(up.distance_to(cam.unproject_position(top+cam.basis.x*.26)),7.,32.)
		var closest=Geometry2D.get_closest_point_to_segment(screen,base,up)
		var ratio=screen.distance_to(closest)/radius
		if ratio>=best:continue
		# An intervening ridge can occupy the same screen pixels.
		if ground!=null and ground.distance_squared_to(s.p)>1.21:
			if g.world.spot(ground).distance_squared_to(cam.position)<top.distance_squared_to(cam.position):continue
		hit=s
		best=ratio
	return hit

func friendly_at(screen):
	return g.pick_ally(screen)>0

func aim(screen,ground):
	if g.photo or screen.x<h.RAIL_WIDTH:return ground
	var s=settler_at(screen,ground)
	return s.p if s else ground

func full():
	# Walking up to a camp is independent of lodge capacity. Reserved
	# places still count towards the hard limit in omens.meet_neighbours.
	return g.player_count+g.training.size()+int(g.respawn>0.)>=96

func offer(screen,command=false):
	if screen.x<h.RAIL_WIDTH or g.armed!="" or g.photo or g.state!="play" or g.basin.active_view():return false
	var ground=g.pointed if screen.is_equal_approx(g.cursor) else g.surface(screen)
	var s=settler_at(screen,ground)
	if !s or friendly_at(screen):return false
	if command and g.fleet and g.fleet.at_screen(screen,false):return false
	if g.expedition:
		var tower=g.combat.watch.pick(screen)
		if tower and g.tribes.mine(tower.team):return false
	if full():
		if command:return false
		g.reject(g.omens.FULL)
		return true
	if g.chosen.is_empty():
		g.inform("Click Army. Walk up to the settlers in white to recruit them.",3.)
		return true
	if g.village:g.village.selected=0
	g.send_to_settler(s.p)
	return true

func show_hint(id,heading,tip,shape=Input.CURSOR_POINTING_HAND):
	kind=id
	title=heading
	detail=tip
	cursor_as(shape)

func inspect_tower(t):
	var post="Outpost" if t.has("outpost") else "Lookout"
	if g.tribes.friend(t.team):
		show_hint("ally_post",g.tribes.called(t.team)+" "+post.to_lower(),"It belongs to your ally.",Input.CURSOR_HELP)
	elif g.tribes.foe(t.team):
		var action="Right-click to attack the tower." if !g.chosen.is_empty() else "Click Army, then right-click to attack."
		show_hint("enemy_post",g.tribes.called(t.team)+" "+post.to_lower(),action,Input.CURSOR_CROSS)
	elif t.team<0 and t.gate>=0:
		var target=g.gates[t.gate].name
		var order=("Right-click to send people. " if !g.chosen.is_empty() else "Select people and right-click. ")+("It can then hold up to 4 archers." if g.expedition else "It then shoots enemies for you.")
		show_hint("empty_post","%s gate  •  Neutral lookout"%target,order,Input.CURSOR_HELP)
	elif g.tribes.mine(t.team):
		if !g.expedition:
			show_hint("auto_post",post+"  •  Automatic","Post archers in The Long Tide.",Input.CURSOR_HELP)
		elif !t.gunner and h.campaign.restriction("slinger")!="":
			show_hint("auto_post",post+"  •  Automatic","It shoots by itself. Archers open in mission 3.",Input.CURSOR_HELP)
		elif t.gunner:
			var crew=g.combat.watch.crew
			var more=crew.count(t)>1
			var message="Click it, then press U to call "+("them" if more else "him")+" down."
			if t.station=="descending":message="The archers are climbing down." if more else "The archer is climbing down."
			elif crew.room(t)>0 and g.chosen.any(func(u):return g.combat.watch.eligible(u)):message="Right-click to send up to %d more."%crew.room(t)
			elif !crew.room(t):message="It is full. "+message
			show_hint("occupied",post+"  •  %d of %d archers"%[crew.count(t),crew.ROOM],message)
		else:
			for u in g.chosen:
				if g.combat.watch.eligible(u):
					show_hint("post",post+"  •  No archer yet","Right-click to send archers up. It holds up to 4.")
					return
			var notice="It holds up to 4 archers, who shoot harder and farther. Click it, then Select archer."
			if t==h.orders.focused_post():notice="Choose Select archer, then right-click here."
			show_hint("vacant",post+"  •  Empty",notice)

func inspect_craft(c):
	var name0="Balloon" if c.air else "Skiff"
	if g.tribes.friend(c.team):
		show_hint("ally_boat",g.tribes.called(c.team)+" "+name0.to_lower(),"It belongs to your ally.",Input.CURSOR_HELP)
		return
	if !g.tribes.mine(c.team):
		show_hint("rival_boat",g.tribes.called(c.team)+" "+name0.to_lower(),"Select the army and right-click to attack.",Input.CURSOR_CROSS)
		return
	var seats=maxi(0,g.fleet.available(c))
	var message="Select people and right-click to board." if g.chosen.is_empty() else "Right-click to board."
	if c.air:
		var archers=g.fleet.basket.crew(c).size()
		if c.phase=="unloading":message="Everyone is getting out."
		elif !g.chosen.is_empty():
			if c.phase=="moving":message="Let it stop before anyone boards."
			elif seats<=0:message="Full. Select it and press U to let them out."
		elif c.phase=="boarding" and !c.waiting.is_empty():message="Boarding. Right-click the place to fly to."
		elif !c.passengers.is_empty():
			message=("Right-click: fly there. Right-click it or U: get out." if g.fleet.is_picked(c) else "Click to select the balloon and all aboard.")
			if archers:message+=" In the air its archers shoot twice as far and half again as hard."
		elif g.chosen.is_empty():message="Seats two. Archers in the air shoot twice as far and half again as hard."
		show_hint("boat","Balloon  •  "+(g.fleet.manifest(c) if !c.passengers.is_empty() else "%d of %d seats free"%[seats,c.cap]),message)
		return
	if c.phase=="unloading":message="Wait for everyone to step off."
	elif c.phase=="beached":message="Aground. Restore water beside the hull."
	elif c.phase=="moving":message="Bring it to a stop before boarding."
	elif c.dock==null:message="Bring it to the shore before boarding."
	elif seats<=0:message="Select this craft and press U to unload."
	elif c.phase=="boarding":message="Right-click a destination after boarding."
	elif g.fleet.is_picked(c) and !c.passengers.is_empty():message="Right-click a destination. U unloads."
	show_hint("boat",name0+"  •  %d of %d seats free"%[seats,c.cap],message)

func scenic_boat(screen):
	if g.distance>=54.:return false
	var cam:Camera3D=g.cam
	for b in g.climate.boats:
		if b.get("lost",false) or b.lens.amount>.8 or !is_instance_valid(b.node) or !b.node.is_visible_in_tree():continue
		var p:Vector3=b.node.global_position
		var up=p.normalized()
		if up.dot(cam.position)<=g.world.R-.1 or !cam.is_position_in_frustum(p):continue
		var lower=cam.unproject_position(p)
		var upper=cam.unproject_position(p+up*1.35)
		var d=Geometry2D.get_closest_point_to_segment(screen,lower,upper).distance_to(screen)
		var radius=clampf(lower.distance_to(cam.unproject_position(p+cam.basis.x*.78)),8.,90.)
		if d<radius:return true
	return false

# Real village workshops and homes have economy effects. The fixed huts
# in Twin Gates are landmarks and have no recruitment or income logic.
func rival_site(site):
	if !site or g.tribes.mine(site.team) or site.team<0 or site.state=="ruin":return false
	var visual=g.village.visuals.get(site.id)
	if visual and h.obstructed(visual.node,.80):return false
	var name0=""
	var tip=""
	match site.kind:
		"lodge":
			name0="Enemy lodge"
			var beds=4*site.level
			tip="Gives the enemy %d beds and Light."%beds
			if site.state=="building":tip="When finished, it gives the enemy four beds and Light."
		"hall":
			name0="Enemy hall"
			tip="The enemy trains archers and priests here and needs it for balloons."
		"boatyard":
			name0="Enemy boatyard"
			tip="Enemy boats and balloons cost less here and are repaired."
		"dyehouse":
			name0="Enemy dye house"
			tip="Trains spies who walk into your village in your colours and set fire to a roof."
		"hearth":
			name0="Enemy hearth"
			tip="The enemy trains builders and guardians here. Destroy it to win."
			if h.campaign.mission and h.campaign.mission.shields_rival():
				tip="Protected. Follow the objective above to win this mission."
				if h.campaign.mission.index==9:tip="Capture two gates at once to break its shield."
		"lookout":
			name0="Enemy outpost" if site.has("outpost") else "Enemy lookout"
			tip="Fires arrows at your people in range."
		_:return false
	if g.shared:
		name0=name0.replace("Enemy",g.tribes.called(site.team))
		tip={"lodge":"Gives beds and Light.","hall":"Trains archers and priests.","boatyard":"Builds and repairs boats.","hearth":"Its tribe is out when it falls.","lookout":"Shoots at enemies in range."}.get(site.kind,"")
		if g.tribes.friend(site.team):name0+=", ally"
	if site.state=="building":name0+="   /   Building"
	elif site.state=="upgrading":name0+="   /   Expanding"
	var hp=maxi(0,ceili(g.village.health(site)))
	show_hint("enemy_"+site.kind,name0+"    •    %d / %d"%[hp,int(site.max)],tip,Input.CURSOR_HELP)
	return true

func outpost_at(screen,ground):
	if !g.get("outposts"):return null
	var found=null
	var best=1.
	for row in g.outposts.records:
		if !row.alive or row.lab or g.tribes.mine(row.side):continue
		if row.kind not in ["house","hearth","mooring","tidestone"]:continue
		if ground!=null and row.p.distance_squared_to(ground)>289.:continue
		if !g.visible_at(row.p) or !is_instance_valid(row.node) or h.obstructed(row.node,.8):continue
		var height=2.21 if row.kind=="hearth" else 1.49*row.scale
		var high=g.world.spot(row.p,height)
		if !g.cam.is_position_in_frustum(high):continue
		if ground!=null and row.p.distance_squared_to(ground)>4.*row.scale*row.scale:
			if g.world.spot(ground).distance_squared_to(g.cam.position)<high.distance_squared_to(g.cam.position):continue
		var upper=g.cam.unproject_position(high)
		var lower=g.position2(row.p,.09)
		var mid=Geometry2D.get_closest_point_to_segment(screen,lower,upper)
		var edge=g.cam.unproject_position(high+g.cam.basis.x*row.scale*.68)
		var ratio=mid.distance_to(screen)/maxf(5.,upper.distance_to(edge))
		if ratio<best:
			found=row
			best=ratio
	return found

func outpost_hint(row):
	var name0=""
	var tip=""
	match row.kind:
		"hearth":
			name0="Enemy hearth"
			tip="Marks the enemy village. Hold both gates to win, even if this building falls."
		"house":
			name0="Enemy house"
			tip="Area spells can damage this house. It provides no beds or light in Twin Gates."
		"mooring":
			name0="Old mooring"
			tip="A neutral landing marker. It does not launch boats."
		"tidestone":
			name0="Tide marker"
			tip="A neutral landmark by the crossing."
		_:return
	show_hint("landmark_"+row.kind,name0+"    •    %d / %d"%[ceili(row.hp),ceili(row.max)],tip,Input.CURSOR_HELP)

func scan(screen):
	kind=""
	# Real passenger craft have precedence over background traffic.
	var craft=g.fleet.at_screen(screen,false) if g.fleet else null
	if craft:
		inspect_craft(craft)
		return
	if g.get("scout") and g.scout.at_screen(screen):
		var instruction="Right-click land to fly there, or a red fighter, boat or lookout to attack. T follows." if scouting() else "Shoots reds in range by itself. Nobody can shoot it down. Click, then right-click to fly."
		show_hint("scout","Battle scout  •  Archer on board",instruction)
		return
	if g.distance>=54.:return
	var watch=g.combat.watch
	var tower=watch.get_id(watch.hovered) if watch.hovered else null
	if !g.expedition and g.chosen.is_empty():tower=watch.pick(screen)
	if tower:
		inspect_tower(tower)
		return
	if g.get("covert") and g.pointed!=null and g.covert.unknown_at(g.pointed):
		show_hint("stranger","A builder  •  Nobody here knows this one","Bring your Navigator close, send a patrol past, or man a lookout nearby.",Input.CURSOR_HELP)
		return
	var s=settler_at(screen,g.pointed)
	if !friendly_at(screen):
		var spot=s.p if s else g.pointed
		var jail=preload("res://prison.gd").sign_at(g,spot)
		# A prison with guards has a tip over it that counts (worship_hud.gd).
		var cell=g.worship.cells.near(spot,.35) if !jail.is_empty() and g.worship else null
		if cell!=null and cell.holder:return
		if !jail.is_empty():
			show_hint("prison",jail[0],jail[1])
			return
	if s and !friendly_at(screen):
		if full():
			show_hint("camp_full","Free settlers","The village limit is 96 people.",Input.CURSOR_HELP)
			return
		var heading="Free settlers  •  Click Army to select your fighters" if g.chosen.is_empty() else "Free settlers  •  Click to approach"
		show_hint("settler",heading,"Walk your people here to recruit them.")
		return
	if !friendly_at(screen):
		if !g.expedition and g.get("rally") and g.rally.home_at(screen):
			show_hint("rally_hearth","Hearth","Select the hearth, then right-click a rally point for new guardians.")
			return
		if g.village:
			var site=h.pick_site(screen,g.pointed)
			if rival_site(site):return
			if g.get("rally") and site and g.tribes.mine(site.team) and site.state=="ready" and site.kind in ["hall","hearth","dyehouse"]:
				show_hint("rally_"+site.kind,{"hall":"Hall","dyehouse":"Dye house"}.get(site.kind,"Hearth"),"Select this building, then right-click a rally point for new recruits.")
				return
		var record=outpost_at(screen,g.pointed)
		if record:
			outpost_hint(record)
			return
	if !g.expedition and g.get("construction"):
		for l in g.lodges:
			if l.time<=0. or !g.visible_at(l.p):continue
			var d=Geometry2D.get_closest_point_to_segment(screen,g.position2(l.p),g.position2(l.p,1.9)).distance_to(screen)
			if d>clampf(640./g.distance,12.,80.):continue
			var status=g.construction.status(l)
			if status!="":show_hint("lodge","Lodge  •  "+status,"%ds of work left. Adds four beds."%ceili(l.time),Input.CURSOR_HELP)
			return
	if scenic_boat(screen):
		var tip="Shift + 5 builds a skiff for your people." if g.expedition else "Build and board skiffs in The Long Tide."
		if h.campaign.restriction("skiff")!="":tip="Skiffs open in mission 5."
		show_hint("passing_boat","Passing boat  •  No boarding",tip,Input.CURSOR_HELP)

func refresh():
	map_hint=""
	box=Rect2()
	var screen=h.cursor
	if g.photo or g.booting or g.drag!=null or g.rotating or g.armed!="" or h.hint!="" or g.basin.active_view() or h.orders.producing():
		reset()
		return
	if g.get("lesson") and g.lesson.bounds.has_point(screen):
		reset()
		return
	if h.mapbox.has_point(screen):
		current=""
		kind=""
		next_scan=0
		if scouting():map_hint="Battle scout    /    Right-click the map to send it ahead. Its archer shoots reds in range."
		elif map_camp(screen):
			if full():map_hint="Free settlers    /    Your village has reached its limit of 96 people."
			elif g.chosen.is_empty():map_hint="Free settlers    /    Click Army. Walk up to the settlers to recruit them."
			elif h.campaign.restriction("kinship")!="":map_hint="Free settlers    /    Right-click the dot. Walk up to the settlers to recruit them."
			else:map_hint="Free settlers    /    Right-click the dot to send your people. Call Settlers works from far away."
		cursor_as(Input.CURSOR_POINTING_HAND)
		return
	if screen.x<h.RAIL_WIDTH or h.orders.context.has_point(screen) or h.orders.routing or Input.is_key_pressed(KEY_SHIFT):
		reset()
		return
	for pair in h.buttons:
		if pair[1].position.x>=h.RAIL_WIDTH and h.hit(pair[0],pair[1],screen):
			reset()
			return
	# Never throttle clicks. Resample stationary-pointer hover up to 24 Hz.
	var tick=Time.get_ticks_msec()
	if tick>=next_scan or screen.distance_squared_to(last_scan)>9.:
		last_scan=screen
		next_scan=tick+42
		scan(screen)
		if kind!=current:
			current=kind
			since=tick
	if kind=="":
		cursor_as(Input.CURSOR_ARROW)
		return
	if tick-since<90:return
	# A long word of explanation comes in two lines.
	var lines=detail.split("\n")
	var w=ceilf(maxf(h.width(h.bold,title,16),lines_width(lines)))+28.
	var tall=55.+19.*(lines.size()-1)
	var x=screen.x+22.
	if x+w>h.size.x-12.:x=screen.x-w-18.
	var y=screen.y+24. if screen.y<202 else screen.y-78.
	box=Rect2(roundf(clampf(x,h.RAIL_WIDTH+11.,h.size.x-w-12.)),roundf(clampf(y,62.,h.size.y-130.-tall)),w,tall)
	if g.testing and box.intersects(Rect2(237,58,360,144)):box.position.y=210
	if g.get("lesson") and g.lesson.active:
		var area=g.lesson.bounds
		if !area.has_area():area=Rect2(240,61,h.size.x-240,142)
		if box.intersects(area):
			var below=area.end.y+8.
			box.position.y=below if below+box.size.y<h.size.y-123. else area.position.y-box.size.y-8.
	if h.skinned:h.Carve.sheet(h.brush,box,"parchment")
	else:
		h.slab(box.grow(1.),Color(h.rail.INK,.82))
		h.slab(box,Color("ffe5a0"))
	h.rect(box.position.x+2,box.position.y+6,3,tall-12.,Color("ce702a"))
	h.label(h.bold,title,box.position.x+14,box.position.y+22,16,h.rail.INK)
	for i in lines.size():h.label(h.pen,lines[i],box.position.x+14,box.position.y+43+19*i,15,h.rail.UMBER)

func lines_width(lines):
	var most=.0
	for line in lines:most=maxf(most,h.width(h.pen,line,15))
	return most
