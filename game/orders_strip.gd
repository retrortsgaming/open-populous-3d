extends RefCounted

# Context controls and waypoint overlays use actual selected IDs. A tiny
# vessel strip keeps unloading, following and seat reservations visible.
var h
var g
var preview=[]
var context=Rect2()
var visible_project=0
var visible_producer=-1
var patrol=false
var routing=false
var eligible_recruits=0
var recruiting=[]
var leave_out=false
const COMPANY=["navigator","guardian","slinger","mender","hand","turncoat"]
const PLURAL={"navigator":"Navigator","guardian":"Guardians","slinger":"Archers","mender":"Priests","hand":"Builders","turncoat":"Spies"}

# A key press may arrive between a selection change and the next draw.
# Only allow selling the same project shown by the Cancel control.
func can_cancel_site():
	if !visible_project or !g.village or g.village.selected!=visible_project:return false
	if !h.visible or g.photo or g.armed!="" or g.state!="play":return false
	if g.basin.active_view() or h.hint!="" or !h.button_at("cancel_site").has_area():return false
	var site=g.village.registry.get(visible_project)
	return site!=null and !site.team and site.state in ["building","upgrading"]
func _init(hud):
	h=hud
	g=h.game
func to_chart(p,shift,ctrl,alt,camp=null):
	if h.discovery.scouting():
		g.scout.dispatch(p)
		return
	if producing():
		if g.mp_active and g.mp_session:
			var rsite=g.rally.current()
			if rsite:g.mp_session.submit_command({"t":"rally","prod":rsite.id,"p":p,"clear":p.distance_squared_to(rsite.p)<=rsite.r*rsite.r})
		else:g.rally.send(p)
		return
	# Recorded clicks carry their own modifiers. Direct HUD calls can
	# omit them and fall back to the current keyboard state.
	if g.village and !g.chosen.is_empty():g.village.selected=0
	var forced=Input.is_key_pressed(KEY_SHIFT) if shift==null else shift
	var queue=Input.is_key_pressed(KEY_CTRL) if ctrl==null else ctrl
	var loop=Input.is_key_pressed(KEY_ALT) if alt==null else alt
	if camp and !g.chosen.is_empty() and !forced and !queue and !loop and !h.discovery.full():
		g.send_to_settler(camp.p)
	elif !g.chosen.is_empty() and !forced and g.get("waypoints") and (queue or loop):
		if g.mp_active and g.mp_session:g.mp_session.submit_command({"t":"waypoint","u":g.MpCommands.ids_of(g.chosen,g.local_team),"p":p,"patrol":loop})
		else:g.waypoints.command(p,loop)
	else:g.send(p,forced)
func routes():
	preview.clear()
	routing=false
	if g.state!="play" or !g.get("waypoints") or g.chosen.is_empty() or g.armed!="" or g.drag!=null:return
	if Input.is_key_pressed(KEY_SHIFT):return
	patrol=Input.is_key_pressed(KEY_ALT)
	routing=patrol or Input.is_key_pressed(KEY_CTRL)
	# Also show a brief preview after accepted orders. The modifier
	# simply keeps the path visible when choosing the next stop.
	if !routing and g.marking<=.0:return
	var groups=[]
	var tagged=[]
	for u in g.chosen:
		if u.ship or u.hp<=0.:continue
		var points=g.waypoints.points(u)
		if points.is_empty():continue
		var merged=false
		for group in groups:
			if group.size()!=points.size():continue
			if group[0].distance_squared_to(points[0])<17. and group[-1].distance_squared_to(points[-1])<17.:
				merged=true
				break
		if merged:continue
		groups.append(points)
		var plan=u.get("chain",{})
		var cyc=plan.get("loop",false)
		var c=h.HONEY if cyc else h.JADE
		preview.append([u.p,points,c])
		# Number the planned stops. They are destinations, never a promise
		# of a straight path over an inlet. Map lines are a dotted preview.
		if g.distance<55.:
			var stops=plan.marks if cyc else points
			for i in stops.size():
				var p=stops[i]
				var spot=g.world.spot(p,.28)
				if !g.visible_at(p) or !g.cam.is_position_in_frustum(spot):continue
				var pos=g.cam.unproject_position(spot).round()
				if !Rect2(Vector2(241,80),h.size-Vector2(257,162)).has_point(pos):continue
				var crowded=false
				for other in tagged:
					if pos.distance_squared_to(other)<608.:
						crowded=true
						break
				if crowded:continue
				tagged.append(pos)
				h.brush.draw_circle(pos,10.,Color(h.SHADE,.86),true,-1,true)
				h.brush.draw_arc(pos,10.,0.,TAU,25,c,1.,true)
				h.label(h.bold,str(i+1),pos.x,pos.y+5,13,c,1)
		if groups.size()>=4:break
func chart(pivot,scale0):
	if preview.is_empty():return
	var mask=h.mapbox.grow(-4)
	for row in preview:
		var old=pivot+row[0]*scale0
		for p in row[1]:
			var next=pivot+p*scale0
			if mask.has_point(old) and mask.has_point(next):
				var i=old
				var d=old.direction_to(next)
				for k in ceili(old.distance_to(next)/5.):
					h.brush.draw_line(i,i.move_toward(next,2.9),Color(row[2],.79),1.4,true)
					i+=d*5.
			if mask.has_point(next):
				h.pip(next,1.18,h.SHADE)
				h.pip(next,.81,row[2])
			old=next
func producing():
	return g.get("rally")!=null and g.rally.selected()

func producer_id():
	if !producing():return -1
	var site=g.rally.current()
	return site.id if site else 0

func rally_hint():
	if !producing():return ""
	var site=g.rally.current()
	var who="Guardians"
	if site and g.village:who={"hall":"Archers and priests","dyehouse":"Spies"}.get(site.kind,"Guardians and builders")
	return who+" will gather here. Right-click the ground or minimap to move the flag." if g.rally.has_point() else "Right-click the ground or minimap to set where new recruits gather."

func rally_strip(x,top):
	var site=g.rally.current()
	visible_producer=site.id if site else 0
	var hp=g.village.health(site) if g.village and site else g.get_hp(g.local_team)
	var capacity=site.max if site else 480.
	var damaged=g.expedition and hp<capacity-.1
	var placed=g.rally.has_point()
	var span=404+(121 if placed else 0)+(108 if damaged else 0)
	var left=roundf(x-span*.5)
	var r=Rect2(left,top,span,43)
	context=r
	h.strip(r,.94)
	h.label(h.bold,g.rally.label(),left+15,top+23,16,h.SHELL,0,96)
	h.meter(left+15,top+30,91,3,clampf(hp/capacity,.0,1.),h.COOL if hp>capacity*.38 else h.RED)
	var at=Vector2(left+130,top+21)
	var color=h.JADE if placed else h.HONEY
	h.brush.draw_line(at-Vector2(0,10),at+Vector2(0,10),h.BRASS,2.,true)
	h.brush.draw_colored_polygon(PackedVector2Array([at-Vector2(0,9),at+Vector2(13,-4),at+Vector2(0,1)]),color)
	h.label(h.bold,"Rally point set" if placed else "Set a rally point",left+154,top+27,16,color,0,141)
	var xx=left+305
	h.side_button("train_rally",Rect2(xx,top+5,93,33),"Train" if g.expedition else "Village")
	xx+=99
	if placed:
		h.side_button("clear_rally",Rect2(xx,top+5,115,33),"Clear rally")
		xx+=121
	if damaged:h.side_button("builders",Rect2(xx,top+5,102,33),"Builders","K")

func panel(x,y):
	if h.discovery.scouting():
		h.discovery.scout_panel(x,y)
		return
	if producing():
		rally_strip(x,y-118)
		return
	if !g.chosen.is_empty() and company(x,y-118):return
	if !g.village:return
	var c=g.fleet.selected() if g.fleet else null
	var top=y-118
	if c and c.has("raise"):
		context=Rect2(x-217,top,434,41)
		h.strip(context,.91)
		g.fleet.raising.strip(h,x,top,c)
		return
	if c and c.air:
		balloon_strip(c,x,top)
		return
	if c:
		var r=Rect2(x-261,top,522,41)
		context=r
		h.strip(r,.91)
		var movement={"boarding":"Boarding","moving":"Flying" if c.air else "Sailing","idle":("Landed" if c.air else "Docked") if c.dock!=null else ("Hovering" if c.air else "Waiting"),"unloading":"Landing","beached":"Aground"}.get(c.phase,"Ready")
		h.label(h.bold,movement,x-245,top+26,16,h.SHELL,0,85)
		h.label(h.bold,"%d / %d"%[c.passengers.size(),c.cap],x-136,top+26,16,h.PALE,1,53)
		var used=c.passengers.size()
		for j in c.cap:
			var slot=Vector2(x-99+j*15,top+21)
			var filled=j<used
			var pending=j>=used and j<used+c.waiting.size()
			h.pip(slot,1.69,h.HONEY if pending else (h.JADE if filled else h.SOFT))
			if !filled:h.pip(slot,.78 if pending else 1.11,h.INK)
		var hold=c.phase=="unloading" or (c.passengers.is_empty() and c.waiting.is_empty() and c.dock!=null)
		if hold:
			var button=Rect2(x-8,top+4,94,33)
			h.ridge(button,false,false)
			h.label(h.bold,"Land" if c.phase=="unloading" else "Empty",button.get_center().x,top+26,14,h.SOFT,1,89)
		else:h.side_button("unload",Rect2(x-8,top+4,94,33),"Land","U")
		h.side_button("follow",Rect2(x+89,top+4,89,33),"Release" if g.tracking else "Follow","T")
		h.side_button("cycle",Rect2(x+181,top+4,75,33),"Next","O")
		return
	var watch=focused_post()
	if watch:
		post_panel(watch,x,top)
		return
	var s=g.village.registry.get(g.village.selected)
	if !s or s.team or s.state=="ruin":return
	var working=s.state in ["building","upgrading"]
	if !working and !g.chosen.is_empty():return
	var ready=s.kind=="lodge" and s.state=="ready" and s.level==1
	if !working and !ready and g.village.health(s)>=s.max:return
	var name0="Hearth" if s.kind=="hearth" else h.A.ACTIONS[s.kind].title
	if s.has("outpost"):name0="Outpost"
	var r=Rect2(x-217,top,434,41)
	context=r
	h.strip(r,.91)
	if working:
		visible_project=s.id
		var built=clampf(s.progress/maxf(.25,s.duration),.0,1.)
		var labor="%d builder%s"%[s.builders,"" if s.builders==1 else "s"] if s.builders else "Unstaffed"
		if s.state=="upgrading":name0="Lodge upgrade"
		h.label(h.bold,name0,x-202,top+23,16,h.SHELL,0,120)
		h.label(h.pen,labor,x-73,top+23,15,h.PALE if s.builders else h.HONEY,0,85)
		h.label(h.bold,"%d%%"%floori(100.*built),x+49,top+23,15,h.JADE,2,36)
		h.meter(x-202,top+30,251,3,built,h.HONEY)
		h.side_button("cancel_site",Rect2(x+65,top+4,147,33),"Cancel","Del")
	else:
		h.label(h.bold,name0,x-202,top+26,17,h.SHELL,0,90)
		var hp=g.village.health(s)
		h.label(h.bold,"%d / %d"%[ceili(hp),ceili(s.max)],x-83,top+26,15,h.PALE,0,135)
		if ready:h.side_button("expand_site",Rect2(x+65,top+4,147,33),"Expand")
		else:h.side_button("builders",Rect2(x+65,top+4,147,33),"Builders","K")
# The balloon says what it is, who is in it and how they get out again.
func balloon_strip(c,x,top):
	var r=Rect2(x-310,top,620,41)
	context=r
	h.strip(r,.91)
	h.label(h.bold,"Balloon",x-295,top+26,16,h.SHELL,0,74)
	var crew=g.fleet.manifest(c)
	if !c.waiting.is_empty():crew="%d of %d aboard"%[c.passengers.size(),c.passengers.size()+c.waiting.size()]
	elif c.passengers.is_empty():crew=("Landed" if c.dock!=null else ("Flying" if c.phase=="moving" else "Hovering"))+", empty"
	h.label(h.pen,crew,x-218,top+26,15,h.PALE,0,196)
	var cell=Rect2(x-18,top+4,154,33)
	var nobody=c.passengers.is_empty() and c.waiting.is_empty()
	if c.phase=="unloading" or (nobody and c.dock!=null):
		h.ridge(cell,false,false)
		h.label(h.bold,"Getting out" if c.phase=="unloading" else "Nobody aboard",cell.get_center().x,top+26,14,h.SOFT,1,148)
	else:h.side_button("unload",cell,"Land" if nobody else "Land and get out","U")
	h.side_button("follow",Rect2(x+139,top+4,89,33),"Release" if g.tracking else "Follow","T")
	h.side_button("cycle",Rect2(x+231,top+4,75,33),"Next","O")

func balloon_help(c):
	var archers=!g.fleet.basket.crew(c).is_empty()
	if c.phase=="boarding" and !c.waiting.is_empty():return "Boarding    /    Right-click where to fly. It leaves when they are in."
	if c.passengers.is_empty():return "Empty balloon    /    Select people, then right-click it to board."
	return "Right-click: fly there"+("    /    Right-click a rival: shoot from the air" if archers else "")+"    /    U: land and get out"

# Who is in this group? One chip for each kind of person, in the order of
# the Train page. The chips also sort a mixed group without a new drag.
func company(x,top):
	if !preload("res://rules.gd").on("company"):return false
	if g.fleet and g.fleet.selected():return false
	if focused_post():return false
	if g.village and g.village.selected:
		var plan=g.village.registry.get(g.village.selected)
		if plan and !plan.team and plan.state in ["building","upgrading"]:return false
	var counts={}
	for u in g.chosen:
		if u.hp>.0:counts[u.role]=counts.get(u.role,0)+1
	if counts.size()<2:return false
	var kinds=COMPANY.filter(func(role):return counts.has(role))
	const STEP=58.
	var span=STEP*kinds.size()+10.
	var r=Rect2(roundf(x-span*.5),top,span,41)
	context=r
	h.strip(r,.91)
	var xx=r.position.x+5.
	for role in kinds:
		var id="only_"+role
		var cell=Rect2(xx,top+4,STEP,33)
		var hot=cell.has_point(h.cursor)
		h.buttons.append([id,cell])
		if hot:h.ridge(cell.grow_individual(-1,0,-1,0),false,true)
		# The leader is drawn as dark ink for the gold rail. Lift it on slate.
		h.rail.mark("hero" if role=="navigator" else role,Vector2(xx+18,top+20),27. if hot else 25.,Color(4.1,7.6,4.9) if role=="navigator" and !h.skinned else Color.WHITE)
		h.label(h.bold,str(counts[role]),xx+36,top+26,16,h.HONEY if hot else h.PALE,0,21)
		if role!=kinds[-1]:h.rect(xx+STEP-1,top+11,1,19,Color(h.BRASS,.36))
		xx+=STEP
	return true

func sort_company(role,without=false):
	if g.get("journal_hook"):g.trace_intent("company",null,role,without)
	var group=g.chosen.filter(func(u):return (u.role==role)!=without)
	if group.is_empty():return
	g.chosen=group
	g.mixbus.pick("group",group.size(),true)

# Your own spies wear the other side's colours, so they always carry this
# small hood. It fills with red as somebody grows suspicious.
func spy_mark(u,pos):
	if g.distance>=54.:return
	var at=pos-Vector2(0,17)
	var exposed=!u.coat
	var tone=Color("d9a4f2") if !exposed else (h.RED if g.tick_count<u.found_until else h.HONEY)
	var hood=PackedVector2Array([at+Vector2(-7,6),at+Vector2(-6,-2),at+Vector2(0,-9),at+Vector2(6,-2),at+Vector2(7,6)])
	h.brush.draw_colored_polygon(hood,Color(h.SHADE,.9))
	h.brush.draw_polyline(hood+PackedVector2Array([hood[0]]),h.SHADE,4.4,true)
	h.brush.draw_polyline(hood+PackedVector2Array([hood[0]]),tone,2.,true)
	var eyes=h.SHELL if u.coat else Color(tone,.75)
	h.brush.draw_line(at+Vector2(-2.7,.2),at+Vector2(-1.1,1.),eyes,1.5,true)
	h.brush.draw_line(at+Vector2(2.7,.2),at+Vector2(1.1,1.),eyes,1.5,true)
	var level=-1.
	var ring=h.RED
	if u.suspect>0 and u.coat:level=float(u.suspect)/g.covert.NOTICE
	elif !u.act.is_empty() and u.act.left<g.covert.LIGHTING:
		level=1.-float(u.act.left)/g.covert.LIGHTING
		ring=h.HONEY
	elif !u.coat and u.coat_at>0:
		level=float(u.coat_at)/g.covert.QUIET
		ring=Color("d9a4f2")
	if level>=.0:
		var centre=at-Vector2(0,1)
		h.brush.draw_arc(centre,13.,.0,TAU,32,Color(h.SHADE,.75),4.,true)
		h.brush.draw_arc(centre,13.,-PI*.5,-PI*.5+TAU*clampf(level,.02,1.),32,ring,2.3,true)

func action(id):
	if id.begins_with("only_"):
		sort_company(id.substr(5),leave_out)
		return true
	match id:
		"train_rally":
			if visible_producer>=0 and visible_producer==producer_id():g.deck(3 if g.expedition else 2)
		"clear_rally":
			if visible_producer>=0 and visible_producer==producer_id() and g.rally.has_point():
				if g.mp_active and g.mp_session:g.mp_session.submit_command({"t":"rally","prod":visible_producer,"clear":true})
				else:g.rally.clear()
		"unlock_all":
			if g.testing and g.has_method("toggle_free_play"):g.toggle_free_play()
		"watch_scout":
			if h.discovery.scouting():
				if g.tracking:g.tracking=false
				else:g.scout.follow()
		"leave_scout":
			if h.discovery.scouting():g.scout.deselect()
		"cycle":
			if g.fleet:g.fleet.cycle()
		"follow":g.tracking=!g.tracking
		"unload":
			if g.fleet:
				if g.mp_active and g.mp_session and g.fleet.current:g.mp_session.submit_command({"t":"ferry_move","craft":g.fleet.current,"unload":true})
				else:g.fleet.unload()
		"withdraw_watch":
			var t=focused_post()
			if t and t.get("gunner",0):
				if g.mp_active and g.mp_session:g.mp_session.submit_command({"t":"watch_release","tower":t.id})
				else:g.combat.watch.release(t)
		"pick_archer":
			var t=focused_post()
			if t and !t.get("gunner",0):select_archer(t)
		"cancel_site":
			if can_cancel_site():
				if g.mp_active and g.mp_session:g.mp_session.submit_command({"t":"cancel_site","site":g.village.selected})
				else:g.village.cancel_site()
		"cancel_craft":g.fleet.raising.cancel()
		"expand_site":
			var s=g.village.registry.get(g.village.selected) if g.village else null
			if s and s.team==g.local_team and s.state=="ready":
				g.arm("upgrade")
				if g.armed=="upgrade":
					g.invoke(s.p)
					if g.armed=="upgrade":
						if g.get("journal_hook"):g.trace_intent("cancel")
						g.armed=""
		_:return false
	return true
func delivery_hint(u):
	if !g.village or !u or u.role!="hand" or !u.has("after_delivery") or u.ship:return ""
	if u.cargo>0 and u.get("haul_blocked",false):return "No path to the woodpile. Raise a crossing or ferry this builder home."
	var order=u.after_delivery
	if order.is_empty():
		return "Carrying timber. Right-click a tree or a project to queue work after delivery." if u.cargo>0 else ""
	if order.kind=="wood":return "After delivering this timber, the builder will cut more at the chosen grove."
	var site=g.village.registry.get(order.id)
	if !site or site.state=="ruin":return "That project is gone. Right-click a tree or a new project."
	var title="hearth" if site.kind=="hearth" else h.A.ACTIONS[site.kind].title.to_lower()
	var job="repair" if site.state=="ready" else ("expand" if site.state=="upgrading" else "build")
	return "After delivering this timber, the builder will "+job+" the "+title+"."
func bed_help():
	if h.campaign.restriction("lodge")!="":return "Lodges open in mission 2"
	if g.village and h.campaign.restriction("upgrade")=="":
		for s in g.village.sites:
			if s.team==0 and s.kind=="lodge" and s.state=="ready" and s.level==1:
				return "Expand a lodge (Shift + 4)"
	return "Build a lodge (Shift + 1)"
func timber_hint():
	if g.get("free_play"):return "Unlimited timber. Press K to select builders."
	var crew=g.village.work_group(true)
	var count=crew.size()
	var halted=0
	for u in crew:
		if !u.auto_work:halted+=1
	var stock="%d timber"%g.village.wood[g.local_team]
	if g.tide and !h.campaign.active():
		var gate=g.gates[g.tide.mark].name
		var reserve=g.village.reserve()
		if reserve:
			var detail="Automatic repairs leave up to %d for %s. Your orders and hearth repairs can spend it."%[reserve,gate]
			return stock+"    /    "+detail+("    /    K   Select builders" if count else "")
		stock+="    /    Keep %d for %s gate"%[g.tide.PRICE,gate]
	if count==0:
		return stock+"    /    "+("No builder available right now" if g.village.hand_count[g.local_team] else "Alt + 2   Hire a builder")
	if halted:return stock+"    /    %d stopped    /    K selects builders, Alt + 5 resumes work"%halted
	return stock+"    /    Click or press K to select "+("one builder" if count==1 else "%d builders"%count)
func site_hint():
	if !visible_project or !g.village:return ""
	var s=g.village.registry.get(visible_project)
	if !s or s.builders:return ""
	if !g.village.hand_count[g.local_team]:return "Alt + 2   Train a builder. Your first builder needs no spare bed."
	return "K   Select builders and right-click the site. Up to two can work together."
# Use current positions and live routes. A stale goal survives a blocked path,
# death, retreat or spell interruption and cannot justify a direction hint.
func twin_guide():
	var held=g.gates[0] if g.gates[0].own==1 else g.gates[1]
	var next=g.gates[1] if g.gates[0].own==1 else g.gates[0]
	var suffix="    /    T   Release camera" if g.tracking and !g.chosen.is_empty() else ""
	if held.fight or held.get("alert",false):return held.name+" needs defenders"+suffix
	if next.fight:return next.name+" contested"+suffix
	const ZONE=3.95*3.95
	var heading=false
	for u in g.chosen:
		if u.team or u.hp<=.0 or u.ship or u.ragdoll or u.garrison or u.panic or u.home_phase or u.role=="echo" or u.air>.0 or u.debark>.0 or u.drown>.0:continue
		if u.p.distance_squared_to(next.p)<ZONE:
			if u.index>=u.route.size() or u.goal.distance_squared_to(next.p)<ZONE:return "Securing "+next.name+suffix
			continue
		if u.index>=u.route.size() or u.auto_chase or u.stun>0. or u.speed<=.0:continue
		if u.goal.distance_squared_to(next.p)<ZONE and u.route[-1].distance_squared_to(next.p)<ZONE:heading=true
	if heading:return "Heading for "+next.name+suffix
	if suffix!="":return "Following your people"+suffix
	return "Leave guards at %s. Drag-select a second group and right-click %s."%[held.name,next.name]

func hint():
	if h.rail.HEART.has_point(h.cursor):
		if g.get("free_play"):return "Hearth    /    Protected while Unlock all is on."
		var my_hp=g.get_hp(g.local_team)
		var health="Hearth   %d / 480"%maxi(0,ceili(my_hp))
		if g.village and my_hp<480.:return health+"    /    Select builders and right-click the hearth to repair it with timber."
		return health+"    /    Space takes you home. Defend the hearth to stay in the match."
	if h.rail.LIGHT.has_point(h.cursor):
		if g.testing:return "Test mode    /    Light never runs out."
		var rate=g.light_income()
		if g.armed!="" and h.rail.light_spend(150).y>0:
			var item=h.A.ACTIONS[g.armed]
			return "Gold marks %d Light for %s. %d will remain.    /    +%.2f per second"%[g.light_cost(g.armed),item.title,floori(g.mana-g.light_cost(g.armed)),rate]
		if g.mana>=150.:return "Light is full    /    Collect +%.2f per second once below 150."%rate
		return "Light   %d / 150    /    +%.2f per second    /    People, lodges and captured gates increase income."%[int(g.mana),rate]
	if !g.training.is_empty() and h.rail.SELECTION.has_point(h.cursor):
		var pending="Training    /    "+h.training_summary()+"    /    "
		if g.armed!="":return pending+"Cancel targeting before changing the queue."
		return pending+"Right-click a recruit on "+("Train" if g.expedition else "Village")+" to remove the last one queued."
	if g.village and g.armed=="" and !g.chosen.is_empty() and h.rail.SELECTION.has_point(h.cursor):
		if g.chosen.size()==1:
			var next=delivery_hint(g.chosen[0])
			if next!="":return next
		if g.chosen[0].role=="hand" and g.chosen.all(func(u):return u.role=="hand"):
			return "Right-click a tree, project or damaged building. Alt + 5 returns builders to automatic work."
	if g.village and g.covert and g.armed=="" and h.cursor.x>h.RAIL_WIDTH and !g.chosen.is_empty() and g.chosen.all(func(u):return u.role=="turncoat"):
		if g.expiry<=0. and !routing:return g.covert.advice(g.chosen)
	if h.population_box(g).has_point(h.cursor):
		var capacity=96 if g.testing else g.limit
		var left=maxi(0,capacity-g.player_count-g.training.size()-int(g.respawn>0.))
		var detail=str(g.player_count)+" in play"
		if !g.training.is_empty():detail+="    /    %d in training"%g.training.size()
		if g.respawn>0.:detail+="    /    1 returning"
		detail+="    /    "+("1 free bed" if left==1 else "%d free beds"%left)
		if left==0:detail+="    /    "+bed_help()
		elif !g.expedition and !g.testing:
			var next_guard=maxi(1,ceili(maxf(17.,36.-2.*g.completed_lodges())-g.regen))
			detail+="    /    Free guardian in %ds if a bed stays open"%next_guard
		return detail
	if routing:
		if g.expiry>0. and g.expiry<=2.6:return g.notice
		return "Alt + right-click   Patrol out and back     /     Backspace   Stop" if patrol else "Ctrl + right-click   Queue up to eight stops     /     Alt + right-click   Patrol"
	for pair in h.buttons:
		if !h.hit(pair[0],pair[1],h.cursor):continue
		if pair[0].begins_with("only_"):
			var who=PLURAL.get(pair[0].substr(5),"")
			return "Click to select only %s     /     Shift + click to leave them out"%(who if who=="Navigator" else who.to_lower())
		match pair[0]:
			"unlock_all":
				if g.get("free_play"):return "Turn off Unlock all. Test tools stay active."
				return "Bypass research, protect the hearth and keep resources full." if g.expedition else "Open every village card, protect the hearth and keep your resources full."
			"train_rally":return "Open Train. The hearth trains guardians and builders. Halls train archers and priests. Dye houses train spies." if g.expedition else "Open Village to train a guardian."
			"clear_rally":return "Remove this flag. New recruits will stay at the building."
			"watch_scout":return "T   Follow the battle scout or release the camera."
			"leave_scout":return "Esc   Deselect the battle scout. Backspace stops it in place."
			"views":return "Hide the map controls." if h.rail.opened else "Find a gate, watch Oracle Basin or visit the scout."
			"magic":
				if g.page_index in h.rail.MAGIC:return "Powers   1 to 9     /     Rites   Ctrl + number     /     Omens   Ctrl + Shift + number     /     F2   Cycle pages"
				var hint0=" Find Upwell under Powers." if h.campaign.restriction("upwell")=="" else ""
				return "Return to "+h.A.LABELS[h.rail.magic_page()]+"."+hint0+" F2 cycles all pages."
			"guide":return "?   Pause and open the field guide."
			"pause":return h.stamp(g.elapsed)+"    /    P   Pause the game. Change settings, save or return to the main menu."
			"builders":return timber_hint() if pair[1].position.x<h.RAIL_WIDTH else "K   Select builders. Right-click a damaged building to repair it with timber."
			"home":return "Space   Return to the hearth."
			"hero":
				if g.respawn>0.:return "Your navigator returns to the hearth in %ds."%ceili(g.respawn)
				return "H   Select the navigator or find their craft."
			"all":return "Drag over fighters, or click Army. "+("Builders keep working. " if g.expedition else "")+"Ctrl+A selects everyone on land."
			"objective","objective_top","tide":
				if h.campaign.mission:
					var mission=h.campaign.mission
					var total=maxi(1,mission.phase_count())
					var leg=clampi(mission.phase_index()+1,1,total)
					var detail=mission.hint()
					if detail=="":detail=mission.headline()
					return "Click to find    /    %d of %d     %s"%[leg,total,detail]
				if g.tide and g.tide.extra:return "Exact tie. The next point wins. Hold with two for the last 26 seconds and keep 12 timber."
				if g.tide and g.tide.turns>=g.tide.LAST-4:
					return "Tiebreaker   /   Time holding marked gates     You   %s      Rivals   %s"%[h.stamp(g.tide.bank[0]),h.stamp(g.tide.bank[1])]
				return "Y   Find the marked gate. Hold it with two people for the last 26s and keep 12 timber."
			"expand_site":
				var order=h.A.ACTIONS.upgrade
				var why=g.can_arm("upgrade")
				if why!="":return h.barrier(order,why)
				if g.testing:return "Expand this lodge for free. Adds four beds."
				return "Expand this lodge for %d light and %d timber. Adds four beds."%[order.light,order.wood]
			"cancel_craft":return g.fleet.raising.tip()
			"cancel_site":
				var site=g.village.registry.get(visible_project)
				if !site:return ""
				var refund=g.village.salvage(site)
				return "Cancel now to recover %d timber and %s light. The refund falls as work progresses."%[int(refund.x),g.village.refund_label(refund.y)]
			"pick_archer":return "Select the nearest available archer, then right-click the lookout to post them."
			"withdraw_watch":return "U   Return the archer to the ground. The lookout keeps its regular attack."
			"cycle":return "O   Select and visit your next craft."
			"unload":
				var craft=g.fleet.selected() if g.fleet else null
				if craft and craft.phase=="boarding":return "U   Cancel boarding and let everyone off."
				return "U   Land here and let everyone out. A right-click on the balloon does the same." if craft and craft.air else "U   Land at the nearest reachable shore."
			"follow":return "T   Follow the selected craft or release the camera."
			"map":
				if producing():return "Right-click to set the rally point for "+g.rally.label()+". Left-click to look."
				if h.discovery.map_hint!="":return h.discovery.map_hint
				return "Left-click to look. Right-click to send your selection. Ivory dots mark free settlers." if g.get("omens") else "Left-click to look. Right-click to send your selection."
			"sky":return "N   Change the weather."
			"oracle":return "Oracle Basin    /    Click again or press Space to go home." if h.rail.at_oracle() else "G    /    Watch Oracle Basin."
			"campfire":return "Set a campfire on dry ground. Your group gathers to guard it. Give them a new order to leave."
			"basin":return "G   Watch Oracle Basin." if h.campaign.mission else "G   Watch Oracle Basin. Support blue with Skyfire, Firestorm or Miasma."
			"scout":return "J   Battle scout, a balloon with one archer. Right-click to fly or attack. It shoots reds in range by itself."
			"west","east","crown","reach":
				for gate in g.gates:
					if gate.name.to_lower()==pair[0]:
						var state="Contested" if gate.fight else ("Yours" if gate.own>0 else ("Enemy" if gate.own<0 else "Neutral"))
						return "%s gate     /     %s    %d%%     /     Click to visit"%[gate.name,state,roundi(absf(gate.v)*100)]
			"deck0":return "1 to 9   Powers. Choose Upwell to raise a crossing." if h.campaign.restriction("upwell")=="" else "1 to 9   Powers. Upwell opens in mission 2."
			"deck1":return "Ctrl + number   Rites"
			"deck2":return "Shift + number   Build" if g.expedition else "Shift + number   Village"+("    /    "+h.training_summary() if !g.training.is_empty() else "")
			"deck3":return "Alt + number   Train"+("    /    "+h.training_summary() if !g.training.is_empty() else "")
			"deck4":return "Ctrl + Shift + number   Omens"
	return ""

# 4:3 and taller screens have room for a concise reference. On broad
# displays the same instructions stay in the guide or on hover.
func key_list(y,available):
	var c=g.fleet.selected() if g.fleet else null
	var rows=[
		["Right-click","Attack move"],["Shift + click","Add a unit"],
		["Ctrl + right","Queue"],["Alt + right","Patrol"],["Backspace","Stop"],
		["B","Find crossing"],["Q / E","Turn"],["T","Follow"],
		["Tab","Globe"],["F2","Cycle pages"],["Esc","Cancel"]]
	var section="FIELD KEYS"
	if h.discovery.scouting() and g.armed=="":
		section="WIND SCOUT"
		rows=[["Right-click","Set course"],["Backspace","Stop"],["T","Follow"],["Esc","Deselect"],["Tab","Globe"]]
	elif c and g.armed=="":
		section="TRANSPORT"
		rows=[["Right-click","Fly there" if c.air else "Set course"],["U","Get out" if c.air else "Land"],["O","Next craft"],["T","Follow"],
			["H","Navigator"],["K","Builders"],["F","Land army"],["Backspace","Stop"],["Tab","Globe"]]
	elif g.armed!="":
		section="TARGETING"
		rows=[["Left-click","Confirm"],["Right-click","Cancel"],["Esc","Cancel"],
			["1 to 9","Powers"],["Ctrl + 1-8","Rites"],["Ctrl Shift","1-6 Omens"],["F2","Cycle pages"],["H","Navigator"]]
	if h.campaign.mission and section=="FIELD KEYS":rows.push_front(["Y","Objective"])
	var lines=mini(rows.size(),floori((available-45.)/26.))
	if lines<=0:return
	var dy=clampf((available-42.)/lines,25.,35.)
	var base=y+minf(44.,maxf(0.,(available-dy*lines-42.)*.5))
	h.rail.rule(base+6)
	h.label(h.bold,section,115,base+29,14,h.rail.rail_quiet(),1,165)
	for i in lines:
		var baseline=base+29+roundf((i+1)*dy)
		h.label(h.bold,rows[i][0],21,baseline,14,h.rail.rail_quiet(),0,81)
		h.label(h.pen,rows[i][1],209,baseline,14,h.rail.rail_ink(),2,89)

# Free settlements use an ivory dot, distinct from the gate diamonds.
# One mark per camp on the chart. Flag individuals only when recruiting.
func camps(pivot,scale0):
	if !g.get("omens"):return
	var seen={}
	var clip=h.mapbox.grow(-4.)
	for settler in g.omens.settlers:
		if settler.state!="free" or seen.has(settler.camp):continue
		var point=(pivot+settler.p*scale0).round()
		if !clip.has_point(point):continue
		seen[settler.camp]=true
		h.chart_dot(point,4)
		if g.armed=="kinship" or h.mapbox.has_point(h.cursor):h.marked(point,6.,h.PALE)

func target_count():
	if !g.get("omens") or g.pointed==null:return ""
	var id=g.armed
	if id=="kinship":
		if eligible_recruits<=0:return ""
		if recruiting.size()<eligible_recruits:return "    /    %d of %d can join"%[recruiting.size(),eligible_recruits]
		return "    /    1 settler" if eligible_recruits==1 else "    /    %d settlers"%eligible_recruits
	if id not in ["trance","recall"]:return ""
	var radius=h.A.ACTIONS[id].radius
	var count=0
	for u in g.units:
		if u.p.distance_squared_to(g.pointed)>radius*radius:continue
		if id=="trance":
			if g.omens.convertible_fighter(u):count+=1
			if count>=2:break
		elif g.omens.can_return(u):count+=1
	if id=="trance":return "    /    1 fighter" if count==1 else "    /    %d fighters"%count
	return "    /    1 ally" if count==1 else "    /    %d allies"%count

func recruits():
	eligible_recruits=0
	recruiting.clear()
	if !g.get("omens"):return
	# Match the spell's nearest-first rule, including held beds.
	if g.pointed!=null and h.cursor.x>=h.RAIL_WIDTH and g.reason(g.pointed,"kinship")=="":
		var beds=g.omens.beds()
		var radius=h.A.ACTIONS.kinship.radius
		for s in g.omens.by_distance(g.omens.settlers,g.pointed,radius):
			if s.state!="free" or !g.world.passable(s.p):continue
			eligible_recruits+=1
			if recruiting.size()<beds:recruiting.append(s.id)
	var clip=Rect2(Vector2(241,63),h.size-Vector2(251,144))
	var placed=[]
	for settler in g.omens.settlers:
		if settler.state!="free" or !g.visible_at(settler.p):continue
		var point=g.position2(settler.p,1.08).round()
		if !clip.has_point(point):continue
		var hidden=false
		for previous in placed:
			if point.distance_squared_to(previous)<110.:
				hidden=true
				break
		if hidden:continue
		placed.append(point)
		if settler.id in recruiting:
			h.brush.draw_circle(point,6.6,h.INK,true,-1,true)
			h.brush.draw_circle(point,5.,h.JADE,true,-1,true)
			h.brush.draw_polyline(PackedVector2Array([point+Vector2(-3,0),point+Vector2(-1,2),point+Vector2(3,-2)]),h.INK,1.6,true)
		else:
			h.brush.draw_circle(point,4.,h.WOOD,true,-1,true)
			h.brush.draw_circle(point,2.4,h.PALE,true,-1,true)

# The lookout card is driven entirely by the station's live state.
func focused_post():
	if !g.village or !g.combat or !g.combat.watch.has_method("selected"):return null
	var t=g.combat.watch.selected()
	if !t or t.team!=0 or t.hp<=.0 or !t.has("station"):return null
	return t
func select_archer(t):
	var best=null
	var span=INF
	if !g.combat.watch.crew.accessible(t):
		g.reject("Clear dry ground at the foot of the ladder.")
		return
	var available_archer=false
	for u in g.units:
		if u.team or !g.combat.watch.eligible(u):continue
		available_archer=true
		var distance0=u.p.distance_squared_to(t.hatch_p)
		if distance0<span or (distance0==span and best and u.id<best.id):
			if g.world.path(u.p,t.hatch_p).is_empty():continue
			best=u
			span=distance0
	if !best:
		if available_archer:
			g.reject("No archer can reach the ladder. Raise a crossing or ferry one over.")
			return
		if h.campaign.restriction("slinger")!="":
			g.inform("Archers open in mission 3.",3.)
			return
		if !g.testing and !g.village.halls[0]:
			g.deck(2)
			g.inform("No free archer. Build a hall with Shift + 2, then train with Alt + 3.",4.)
		else:
			g.deck(3)
			g.inform("No free archer. Train one with Alt + 3.",4.)
		return
	g.combat.watch.focused=0
	g.village.selected=0
	if g.fleet:g.fleet.deselect()
	if h.discovery.scouting():g.scout.deselect()
	if producing():g.rally.blur()
	g.chosen=[best]
	g.tracking=false
	g.focus=t.p
	g.zoom=clampf(g.zoom,11.,23.)
	g.mixbus.pick("unit",1,true)
	g.inform("Archer selected. Right-click the lookout to post them.",3.8)
func post_panel(t,x,top):
	var r=Rect2(x-286,top,572,43)
	context=r
	h.strip(r,.94)
	var icon=Rect2(x-280,top+5,33,33)
	h.relief(icon,false,t.station=="manned")
	h.brush.draw_texture_rect(h.images.slinger if t.gunner else h.images.lookout,icon.grow(-2),false)
	h.label(h.bold,"Outpost" if t.has("outpost") else "Lookout",x-237,top+24,16,h.SHELL,0,90)
	h.meter(x-237,top+30,70,3,t.hp/t.max,h.COOL)
	var text0={"approaching":"On the way","climbing":"Climbing","manned":"Archer on duty","descending":"Descending"}.get(t.station,"No archer")
	var active=t.station=="manned"
	var moving=t.station in ["climbing","descending"]
	h.label(h.bold,text0,x-145,top+(24 if moving else 27),15,h.JADE if active else h.PALE,0,114)
	if moving:h.meter(x-145,top+30,94,3,t.climb,h.HONEY)
	h.label(h.pen,"%.1f range   /   %d damage"%[t.radius,t.volley_damage],x-18,top+27,15,h.JADE if active else h.SOFT,0,160)
	var box=Rect2(x+151,top+5,129,33)
	if t.station=="descending":
		h.ridge(box,false,false)
		h.label(h.bold,"Returning",box.get_center().x,top+27,14,h.SOFT,1,118)
	elif t.gunner:h.side_button("withdraw_watch",box,"Withdraw","U")
	elif h.campaign.restriction("slinger")!="":h.label(h.pen,"From mission 3",box.get_center().x,top+27,15,h.SOFT,1,125)
	else:h.side_button("pick_archer",box,"Select archer")
func post_hint(t):
	if t.station=="manned":return "The archer extends this post's range and damage. Press U to withdraw."
	if t.station=="descending":return "The archer will join your army on reaching the ground."
	if t.gunner:return "One archer is assigned here. Press U to recall them."
	if h.campaign.restriction("slinger")!="":return "This post fires automatically. Archers open in mission 3."
	return "Choose Select archer, then right-click this post. An archer extends its range and damage."
func crew_mark(point,k=1.):
	var crest=PackedVector2Array([point+Vector2(-4,2)*k,point+Vector2(0,-1.7)*k,point+Vector2(4,2)*k])
	h.brush.draw_polyline(crest,h.SHADE,4.*k,true)
	h.brush.draw_polyline(crest,h.SHELL,1.9*k,true)
func watch_map(pivot,scale0):
	if !g.expedition:return
	for t in g.climate.towers:
		if !t.get("gunner",0) or t.team or t.station!="manned":continue
		var point=(pivot+t.p*scale0).round()-Vector2(0,5)
		if h.mapbox.grow(-5.).has_point(point):crew_mark(point,.95)
