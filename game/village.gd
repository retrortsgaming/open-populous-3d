extends Node3D
# All state is in simulation data. The view and its materials can be
# reconstructed without paying for a building or spawning another worker.
const A=preload("res://catalogue.gd")
const Yard=preload("res://boatyard.gd")
const HP={"hearth":480.,"lodge":192.,"hall":275.,"lookout":166.,"dyehouse":210.,"boatyard":178.}
const CAP=128 # Stop sending cutters at this stock. Inbound deliveries are honoured.
const CARRY=4
const ATTEND=2
const JOB_STEP=.2
const QUICK=8.6       # seconds a building takes in test mode, with builders or without
const LOAD_SEC=4.8
const REPAIR=24.
var g
var w
var gear
var mending
var homes
# One value for every tribe, by row.
var wood=[]
var beds=[]
var completed_lodges=[]
var halls=[]
var dyes=[]
var docks=[]
var wood_in=[]
var own_told=[] # the word that workers find work by themselves was said
var harms=[]
var spent=[]
var sites=[]
var registry={}
var visuals={}
var piles=[]
var racks=[]
var cottages=[]
var next_site=1
var groves=[]
var buckets={}
var needs=[]
var job_tick=0.
var show_lots=false
var selected=0
var warn_time=0.
var warn_work=0.
var hand_count=[]
var crew_marks=[0,0]
var last_delivered=0.
var red_health: # of the second hearth: tribes.gd holds it
	get:return g.tribes.list[1].hp
	set(v):g.tribes.list[1].hp=v
var last_rev=-1
var ui_tick=.0
var finished=[]
var healed=[]
func _init(game):
	g=game
	w=g.world
	gear=g.craft
	mending=preload("res://mending.gd").new(self)
	homes=w.homes
	red_health=480.
	for key in ["completed_lodges","halls","dyes","docks","wood_in","spent","hand_count","finished"]:set(key,g.tribes.row_of(0))
	for key in ["harms","healed"]:set(key,g.tribes.row_of(.0))
	own_told=g.tribes.row_of(false)
	wood=g.tribes.row_of(26)
	beds=g.tribes.row_of(12)
	needs=g.tribes.row_of([])
func setup():
	Yard.warm(g,gear)
	preload("res://turncoat_kit.gd").warm(g,gear)
	for entry in g.dwellings:
		var pos=entry.p
		var team=entry.team
		var kind="hearth" if pos==homes[team] else "lodge"
		var s=insert(kind,pos,team,entry.scale*.91,entry.angle,true)
		s.original=true
		visuals[s.id]={"node":entry.node,"foundation":null,"frame":[],"fill":[],"addon":null}
		if kind=="hearth":
			var town=g.town_of(team)
			var q=w.nearest(town.pile if town else pos+Vector2(-1.97,.91))
			if q==null:q=pos+Vector2(1.62,1.24)
			var root=Node3D.new()
			add_child(root)
			root.transform=Transform3D(w.frame(q).rotated(w.up(q),g.tribes.bearing(team,-.38)),w.spot(q))
			racks.append(gear.lumber(root))
			piles.append(q)
			w.block(q,.51)
	gather_sites()
	capacity()
func gather_sites():
	# A lot refers to an actual tree in the generated forest, by index.
	# Avoid ornamental bushes, the two open channels and buildings.
	groves.clear()
	for i in w.props.size():
		var prop=w.props[i]
		if prop.small or prop.kind not in [w.oak,w.trees] or prop.size<.57:continue
		var d=INF
		for home in w.homes:d=minf(d,prop.p.distance_to(home))
		# In a match every tree of the map can be cut when it is clicked.
		if d<6.45 or d>(21. if w.match_map.is_empty() else 200.) or !w.passable(prop.p) or w.altitude(prop.p)<.39:continue
		var clear=true
		for k in (2 if w.match_map.is_empty() else 0):
			var axis=g.BASE.direction_to(g.GATES[k])
			var off=prop.p-g.BRIDGES[k]
			if absf(off.dot(axis))<10.5 and absf(off.dot(axis.orthogonal()))<2.66:clear=false
		if !clear:continue
		var lot={"i":i,"p":prop.p,"stock":16,"grow":0.,"reserve":0,"base":prop.size}
		groves.append(lot)
		buckets[i]=lot
	print("GROVES ",groves.size()," near ",groves.filter(func(t):return t.p.distance_to(g.BASE)<12.).size()," / ",groves.filter(func(t):return t.p.distance_to(g.RED)<12.).size())
func insert(kind,p,team,r,angle,complete=false):
	var s={"id":next_site,"p":p,"team":team,"kind":kind,"r":r,"angle":angle,"hp":HP[kind] if complete else .28*HP[kind],"max":HP[kind],"state":"ready" if complete else "building","level":1,"progress":.0,"duration":.0 if complete else A.ACTIONS[kind].duration,"original":false,"paid":0,"paid_light":0,"wait":0.,"credit":.0,"builders":0,"touched":0.,"tier":0}
	next_site+=1
	sites.append(s)
	registry[s.id]=s
	return s
# Beds under the roof of the hearth. A match on a shared map starts with nothing else, so there
# it has room for the first people and three more.
const HEARTH=4
const HEARTH_SHARED=8
func capacity():
	beds=g.tribes.row_of(HEARTH_SHARED if g.shared and !g.world.match_map.is_empty() else HEARTH)
	completed_lodges=g.tribes.row_of(0)
	halls=g.tribes.row_of(0)
	dyes=g.tribes.row_of(0)
	docks=g.tribes.row_of(0)
	for s in sites:
		if s.state in ["building","ruin"]:continue
		if s.kind=="hall":halls[s.team]+=1
		if s.kind=="dyehouse":dyes[s.team]+=1
		if s.kind=="boatyard":docks[s.team]+=1
		if s.kind=="lodge":
			beds[s.team]+=4*s.level
			completed_lodges[s.team]+=1
	for t in g.tribes.list:
		if g.tribes.led(t.row):t.limit=g.tribes.Edge.room(t,beds[t.row])
	# Families we took in sleep here too, and never move out.
	if g.get("mission") and g.mission.has_method("lodgers"):g.limit-=g.mission.lodgers()
	for i in beds.size():update_pile(i)
func update_pile(side):
	if racks.size()<=side:return
	for j in 5:racks[side][j].visible=j==0 or wood[side]>(j-1)*11
func requirement(id):
	if !A.allowed(id):return "Switched off in rules.cfg."
	var side=g.row
	if id=="lookout" and lookout_count(side)>=LOOKOUT_LIMIT:
		var slot=false
		for i in g.gates.size():
			if g.tribes.holds(side,g.gates[i]) and !gate_post(i):
				slot=true
				break
		if !slot:return "Four home lookouts. Secure a new gate for an outpost."
	if g.testing:return ""
	var item=A.ACTIONS[id]
	if item.get("hall",false) and !halls[side]:return "Complete a hall first."
	if item.get("dye",false):
		if !dyes[side]:return "Build a dye house first."
		var full=g.covert.why() if g.get("covert") else ""
		if full!="":return full
	if item.get("wood",0)>wood[side]:return "You need "+str(item.wood)+" timber."
	if item.kind in ["build","upgrade"] and hand_count[side]==0:return "Train a builder to work on this site."
	if item.kind=="boat" and g.fleet!=null and g.fleet.count_side(side)>=6:return "Six craft already in service."
	return ""
# foes: the buildings of the enemies of side, not its own.
func nearby(p,side=-1,r=0.,foes=false):
	var best=null
	var d=INF
	for s in sites:
		if s.state=="ruin" or (side!=-1 and (!g.tribes.is_enemy(side,s.team) if foes else s.team!=side)):continue
		var dist=p.distance_to(s.p)
		if dist<s.r+r and dist<d:
			best=s
			d=dist
	return best
const LOOKOUT_LIMIT=4
const LOOKOUT_FULL="Camp limit reached. Four lookouts are already standing or planned."
const OUTPOST_SCALE=.81
const OUTPOST_HEALTH=119.
const OUTPOST_RADIUS=.57

# Count reservations as soon as the plan exists, and completed towers only
# once. Capturable gate defenses and the outlying island are map fixtures.
# Legacy games may already be above the limit, and can keep their defenses.
static func standing_lookouts(game,side):
	var count=0
	if game.village:
		for site in game.village.sites:
			if site.team==side and site.kind=="lookout" and site.state!="ruin" and !site.has("outpost"):
				count+=1
	if side==0 and game.works:count+=game.works.towers()
	if !game.climate:return count
	for t in game.climate.towers:
		if t.get("site",0) or t.get("hp",1.)<=.0 or t.get("origin_team",int(t.red))!=side:continue
		var fixture=t.get("fixture",t.p)
		var island=fixture==game.world.ISLET+Vector2(-3.5,-1.7)
		var neutral=t.gate>=0 and fixture==game.gates[t.gate].p+Vector2(-3.,-2.)
		if island or neutral:
			# Only the original fixture is exempt. A lab replacement may
			# stand on the very same plot after a siege or a saved game.
			var replacement=false
			for record in game.lab_sites:
				if record.id=="tower" and record.p==t.p:
					replacement=true
					break
			if !replacement:continue
		count+=1
	return count

func lookout_count(side):
	return standing_lookouts(g,side)

func outpost_gate(p):
	if p==null:return -1
	var best=-1
	var radius=8.6
	for i in g.gates.size():
		var d=p.distance_to(g.gates[i].p)
		if d>=4.5 and d<=radius:
			best=i
			radius=d
	return best

func gate_post(i):
	if i<0:return null
	for s in sites:
		if s.get("outpost",-1)==i and s.state!="ruin":return s
	return null

func lookout_room(p,side):
	var i=outpost_gate(p)
	if i>=0:
		if !g.tribes.holds(side,g.gates[i]):return "Secure this gate before building an outpost."
		if gate_post(i):return "One outpost per gate. This gate already has one."
	elif lookout_count(side)>=LOOKOUT_LIMIT:return "Four home lookouts. Try an outpost by a gate you hold."
	return ""

func allowed_center(p,side,id):
	var home=homes[side]
	var dist=p.distance_to(home)
	if id=="lookout":
		if dist<5.4:return false
		if dist<=13.:return true
		for gate in g.gates:
			var d=p.distance_to(gate.p)
			if g.tribes.holds(side,gate) and d>=4.5 and d<=8.6:return true
		return false
	if id=="boatyard":return dist<=13.
	return dist<=11.
# People level small bumps before they build. The computer player keeps to
# ground that is good as it is, except where all have to play by one rule.
func levels(side):
	return !side or g.shared
func fits(p,id,side=g.row,factor=1.):
	return w.plot_ground(p,id,factor) if levels(side) else w.build_ground(p,id,factor)
const NO_LODGE="Click one of your finished lodges."
# The lodges that can still grow.
func growing()->Array:
	return sites.filter(func(s):return s.kind=="lodge" and s.state=="ready" and s.level<2)
func reason(p,id,side=g.row):
	if id=="lookout":
		var full=lookout_room(p,side)
		if full!="":return full
	var lab=g.testing and side==0
	if !w.edits.is_empty():return "Wait for the earth to settle."
	if id=="upgrade":
		var s=nearby(p,side,.54)
		if s==null or s.kind!="lodge":return NO_LODGE
		if s.level>=2:return "This lodge is already expanded."
		if s.state!="ready":return "Finish the current work first."
		return ""
	var r=OUTPOST_RADIUS if id=="lookout" and outpost_gate(p)>=0 else A.ACTIONS[id].radius
	# Both sides must build clear of free settlers. Only the player's
	# orders go through the cursor check in Main.
	if g.get("omens") and g.omens.reserved(p,r):return "Leave room around the settlers."
	if !lab and !allowed_center(p,side,id):
		if id=="lookout":return "Choose the perimeter, 6 to 13 steps from home or 5 to 8 from a held beacon."
		return "Build within %d steps of the hearth."%(13 if id=="boatyard" else 11)
	var h=w.altitude(p)
	if h<.41:return "Choose a dry building site."
	for pair in w.occupied:
		if p.distance_to(pair[0])<r+pair[1]+.17:return "Leave room around existing buildings."
	if !fits(p,id,side,OUTPOST_SCALE if id=="lookout" and outpost_gate(p)>=0 else 1.):
		if id=="lookout":return "Choose level ground under the whole tower."
		if !side and g.get("mission") and g.mission.why("terrace")!="":return "Find flatter ground by the hearth."
		return "Find flatter ground or cast Flatten Land."
	if id=="boatyard" and !Yard.shore(g,p):return "Choose a beach with deep water beside it."
	for u in g.units:
		if !u.ship and u.p.distance_to(p)<r+.13:return "Move the people off the site."
	for t in g.climate.woods:
		if !t.get("cleared",false) and p.distance_to(t.p)<r+.25:return "Leave a gap by the fence or tree."
	for lot in groves:
		if lot.reserve and p.distance_to(lot.p)<r+.57:return "A builder is working here."
	if !lab:
		if !w.reachable(homes[side],p):
			for u in g.units:
				if u.team==side and u.role=="hand" and !u.ship and w.reachable(u.p,p):return ""
			return "No land route for a builder. Bring one across by boat."
	return ""
func clear_trees(s):
	if g.get("bodies"):g.bodies.fell(s.p,s.r+.3)
	var slip=s.kind=="boatyard" and Yard.boats_built()
	for i in w.props.size():
		var prop=w.props[i]
		if prop.p.distance_to(s.p)>s.r+.3:
			if !slip or prop.get("cleared",false) or !Yard.in_the_way(w,s,prop):continue
			if g.get("bodies"):g.bodies.fell(prop.p,.06)
		prop.cleared=true
		w.position_prop(prop)
		if buckets.has(i):
			var lot=buckets[i]
			lot.stock=0
			lot.grow=-1.

# Only integer clocks and paid work are saved. The loose pieces, native
# opacity and mesh lists belong to the view and can be rebuilt at any tick.
const PEG_TICKS=14
const FINISH_TICKS=18
const RISE=[-.15,-.26,.19,.28]
const Rooms=preload("res://interiors.gd")
var assembling={}

func panel(root,mesh,opacity):
	var fade=clampf(1.-opacity,.0,1.)
	if g.sight:g.sight.panel(root,mesh,fade)
	else:mesh.transparency=fade

func set_frame(v,i,amount):
	if v.fill[i]==amount:return
	v.fill[i]=amount
	var mesh=v.frame[i]
	# Rigid poles rise from the foundation. The braces and roof lower
	# onto the posts. No part is scaled or deformed during assembly.
	mesh.visible=amount>.0001
	mesh.position.y=RISE[i]*(1.-amount)
	mesh.rotation.y=(.035 if i%2 else -.034)*(1.-amount)
	panel(v.foundation,mesh,amount)
	# The floor is laid once the walls stand round it, not as a loose disc in the frame.
	if i==2 and is_instance_valid(v.get("room")):panel(v.foundation,v.room,amount)

# A new exterior inherits the same foreground mask until the next
# sight check. Neither the annex nor the shell can flash in front of a
# camera that is already looking through the timber frame.
func inherit_shade(original,child):
	if !g.sight or !is_instance_valid(original) or !is_instance_valid(child):return
	var layer=g.sight.solid.get(original.get_instance_id())
	if layer:
		g.sight.group(child,maxf(.036,layer.goal),layer)
		g.sight.verify=.0

func make_frame(v,s):
	if is_instance_valid(v.foundation):return
	var o=Node3D.new()
	add_child(o)
	o.transform=Transform3D(w.frame(s.p).rotated(w.up(s.p),s.angle),w.spot(s.p))
	v.foundation=o
	var expanded=(s.state=="upgrading" and !s.has("frame_done")) or (s.level>1 and !s.has("base_done"))
	v.frame=gear.frame(o,s.kind,OUTPOST_SCALE if s.has("outpost") else (1.13 if expanded else 1.),s.team)
	v.fill=[-1.,-1.,-1.,-1.]
	v.room=Rooms.ground(g,o,s.kind) if !is_instance_valid(v.node) else null
	inherit_shade(v.node,v.foundation)

func clear_frame(v):
	if is_instance_valid(v.foundation):
		if g.sight:g.sight.release_structure(v.foundation)
		v.foundation.queue_free()
	v.foundation=null
	v.frame=[]
	v.fill=[]

func build_view(s):
	if s.has("frame_done"):return
	var v=visuals.get(s.id,{"node":null,"foundation":null,"frame":[],"fill":[],"addon":null})
	make_frame(v,s)
	visuals[s.id]=v
	if s.has("frame_birth"):assembling[s.id]=true
	stage(s)

func stage(s):
	if s.has("frame_done"):return
	var v=visuals[s.id]
	if s.state not in ["upgrading","building"]:return
	set_frame(v,0,smoothstep(.0,PEG_TICKS,s.get("frame_birth",PEG_TICKS)))
	var amount=s.progress/maxf(.1,s.duration)
	for i in range(1,v.frame.size()):
		set_frame(v,i,smoothstep(.25*i-.024,.25*i+.024,amount))

func finish_view(s,fade=true):
	var v=visuals.get(s.id,{"node":null,"foundation":null,"frame":[],"fill":[],"addon":null})
	if !is_instance_valid(v.node):
		var o
		if s.kind=="lookout":
			var tower=g.climate.lookout(s.p,s.team,false)
			o=tower.tower
			g.combat.watch.commissioned(tower,s)
		elif s.kind=="hall":
			o=g.climate.draw_asset("longhouse",s.p,1.44,s.angle,s.team,.073)
		elif s.kind=="boatyard":
			o=Node3D.new()
			g.board.add_child(o)
			o.transform=Transform3D(w.frame(s.p).rotated(w.up(s.p),s.angle),w.spot(s.p))
			Yard.slip(o,gear,s.team)
			Yard.ramp(o,gear,w,s)
		else:o=g.building("house",s.p,1.045,s.team,s.angle,false)
		v.node=o
	if s.level>1 and !is_instance_valid(v.addon):v.addon=gear.annex(v.node,s.team)
	if s.kind=="dyehouse" and !is_instance_valid(v.addon):v.addon=preload("res://turncoat_kit.gd").yard(v.node,gear,s.team)
	if s.level>1 or s.kind=="dyehouse":Rooms.furnish(g,v.node,"dye" if s.kind=="dyehouse" else "lodge2")
	visuals[s.id]=v
	if !fade:mending.restore(s)
	# A completed structure can be saved on its first standing tick.
	# Recreate both halves of the overlap, including an annex on an
	# existing lodge. Never fade the lived-in part of an upgraded home.
	# The player may order an expansion immediately, including while
	# test mode is on. The occupied part and the annex have different
	# entrance times, so the first layer keeps its own reveal clock.
	if fade:
		if s.has("frame_done"):
			s.base_done=s.frame_done
		elif s.has("frame_birth"):
			s.prefab=true
			clear_frame(v)
		s.frame_done=0
		s.erase("frame_birth")
	if !s.has("frame_done"):
		clear_frame(v)
		assembling.erase(s.id)
		return
	if !s.get("prefab",false):
		make_frame(v,s)
		inherit_shade(v.foundation,v.node)
	v.walls=[]
	v.base_walls=[]
	var meshes=v.node.find_children("*","MeshInstance3D",true,false)
	if v.node is MeshInstance3D:meshes.append(v.node)
	for mesh in meshes:
		if mesh.has_meta("shaft_alpha") or mesh.has_meta("repair_bench"):continue
		if s.level==1 or mesh==v.addon or v.addon.is_ancestor_of(mesh):
			v.walls.append(mesh)
		elif s.has("base_done"):
			v.base_walls.append(mesh)
	assembling[s.id]=true
	settle_frame(s,v)

func settle_frame(s,v):
	var t=clampf(float(s.frame_done)/FINISH_TICKS,.0,1.)
	v.appear=smoothstep(.0,.83,t)
	for mesh in v.walls:
		if is_instance_valid(mesh):panel(v.node,mesh,v.appear)
	if s.has("base_done"):
		t=clampf(float(s.base_done)/FINISH_TICKS,.0,1.)
		v.base_appear=smoothstep(.0,.83,t)
		for mesh in v.base_walls:
			if is_instance_valid(mesh):panel(v.node,mesh,v.base_appear)
		if s.base_done>=FINISH_TICKS:
			clear_frame(v)
			v.base_walls=[]
			s.erase("base_done")
			s.prefab=true
	for i in v.frame.size():
		var delay=(3-i)*.065
		set_frame(v,i,1.-smoothstep(.078+delay,.801+delay,t))
	if s.frame_done>=FINISH_TICKS:
		clear_frame(v)
		v.erase("walls")
		v.erase("base_walls")
		v.erase("base_appear")
		s.erase("frame_done")
		s.erase("base_done")
		s.erase("prefab")
		assembling.erase(s.id)
		if s.state=="upgrading" and s.has("frame_birth"):
			build_view(s)

func assembly_tick():
	for id in assembling.keys():
		var s=registry.get(id)
		if !s or !visuals.has(id) or s.state=="ruin":
			assembling.erase(id)
		elif s.has("frame_done"):
			s.frame_done+=1
			if s.has("base_done"):s.base_done+=1
			settle_frame(s,visuals[id])
		elif s.has("frame_birth"):
			s.frame_birth+=1
			stage(s)
			if s.frame_birth>=PEG_TICKS:
				s.erase("frame_birth")
				assembling.erase(id)
		else:assembling.erase(id)
func place(p,id,side=g.row):
	if id=="lookout" and lookout_room(p,side)!="":return false
	var item=A.ACTIONS[id]
	var site
	var upgrading=id=="upgrade"
	if upgrading:
		site=nearby(p,side,.54)
		if site==null or site.state!="ready" or site.kind!="lodge" or site.level>=2:return false
		site.state="upgrading"
		site.progress=.0
		site.duration=item.duration
	else:
		var angle=PI*.5-(homes[side]-p).angle()
		if id=="boatyard":
			# The slipway runs down into the nearest deep water.
			var deepest=INF
			for i in 24:
				var way=Vector2.from_angle(i*TAU/24.)
				var fall=w.altitude(p+way*2.2)+w.altitude(p+way*3.4)
				if fall<deepest:
					deepest=fall
					angle=PI*.5-way.angle()
			angle=PI*.5-Yard.face(g,p,Vector2.from_angle(PI*.5-angle)).angle()
		var gate=outpost_gate(p) if id=="lookout" else -1
		var size=OUTPOST_RADIUS if gate>=0 else item.radius
		var factor=OUTPOST_SCALE if gate>=0 else 1.
		if !fits(p,id,side,factor):return false
		if levels(side):w.prepare_plot(p,id,factor)
		site=insert(id,p,side,size,angle)
		if gate>=0:
			site.outpost=gate
			site.max=OUTPOST_HEALTH
			site.hp=.28*site.max
		w.block(p,size,w.ROOT_RADIUS*factor if id=="lookout" else .0)
		w.revision+=1
		clear_trees(site)
	site.paid=0 if g.testing and !side else item.wood
	site.paid_light=0 if g.testing and !side else item.light
	site.frame_birth=0
	build_view(site)
	call_near(site)
	if g.tribes.led(side):
		selected=site.id
		g.mixbus.fx("click",.33)
		var n=g.homelife.coming(site) if g.get("homelife") else site.builders
		var word="Quick build, with builders or without"
		if !g.testing:word="No free builder. Press K, then right-click the site." if !n else ("1 builder is on the way" if n==1 else "%d builders are on their way"%n)
		g.inform(("Gate outpost" if site.has("outpost") else item.title)+"   /   "+word,2.4 if n or g.testing else 4.)
	return true
func complete(s):
	clear_requests(s)
	var upgrade=s.state=="upgrading"
	if upgrade:
		s.level=2
		s.max+=96.
		s.hp=minf(s.max,s.hp+96.)
	s.state="ready"
	s.progress=s.duration
	finished[s.team]+=1
	finish_view(s)
	capacity()
	g.fx.burst(s.p,g.GOLD,1.2,15,1.)
	g.mixbus.work_hit(s.p,s.id,"finish")
	if g.tribes.here(s.team):
		g.tribes.say(s.team,"camp")
		var hall_msg="Hall complete. Archers, priests, the Mage and balloons unlocked."
		if s.kind=="hall" and g.get("mission"):
			if g.mission.why("mender")!="":hall_msg="Hall complete. You can train archers."
			elif g.mission.why("airship")!="":hall_msg="Hall complete. You can train archers, priests and the Mage."
		g.tribes.tell(s.team,"Four new beds ready." if s.kind=="lodge" else ("Dye house ready. Train a spy in Train." if s.kind=="dyehouse" else ("Boatyard ready. Craft cost less light and are repaired here." if s.kind=="boatyard" else (hall_msg if s.kind=="hall" else ("Outpost ready. Right-click it with up to 4 archers." if s.has("outpost") else "Lookout ready. The perimeter is guarded.")))),3.7)
	for u in g.units:
		if u.role=="hand" and u.task=="build" and u.job==s.id:clear_job(u)
func health(s):
	if s.kind!="hearth":return s.hp
	return g.tribes.list[s.team].hp
func set_health(s,value):
	s.hp=clampf(value,.0,s.max)
	if s.kind=="hearth":g.tribes.list[s.team].hp=s.hp
func recoil(s,amount,velocity,cause):
	# A complete watchtower has its own articulated recoil and crew.
	# Until it is built, the vulnerable object is the timber frame.
	if s.kind=="lookout" and s.state=="ready":
		if g.combat.watch.has_method("jolt"):
			for t in g.climate.towers:
				if t.get("site",0)==s.id:
					g.combat.watch.jolt(t,amount,velocity,cause)
					break
		return
	if !g.bodies.has_method("jolt") or !visuals.has(s.id):return
	var v=visuals[s.id]
	for shell in [v.node,v.foundation]:
		if is_instance_valid(shell):g.bodies.jolt(shell,s.p,amount,velocity,cause)

func shield_home():
	for s in sites:
		if !s.team and s.kind=="hearth" and s.state!="ruin":
			set_health(s,s.max)
			s.erase("fall_velocity")
			s.erase("fall_cause")
			return

func damage(s,amount,velocity=Vector2.ZERO,cause="impact",contact_made=false):
	if s==null or s.state=="ruin" or health(s)<=0:return
	g.tribes.alarm(s.team,s.p)
	if g.testing and !s.team and s.kind=="hearth":return
	if s.team and s.kind=="hearth" and g.get("mission") and g.mission.shields_rival():
		g.mission.deflect()
		return
	if s.team and s.kind=="lodge" and g.get("mission") and g.mission.has_method("spares") and g.mission.spares(s):
		if cause!="smoulder":g.mission.deflect(s)
		return
	set_health(s,health(s)-amount)
	if s.hp>.0 and amount>.0:
		if cause=="smoulder":return
		g.rites.fires.strike("site",s,cause)
		recoil(s,amount,velocity,cause)
	s.touched=g.elapsed
	if s.kind=="hearth" and g.tribes.led(s.team):g.tribes.tribe(s.team).home_flash=.46
	if g.tribes.here(s.team):
		if s.kind=="hearth":
			if g.elapsed-g.hit_time>9.:
				g.hit_time=g.elapsed
				g.tribes.say(s.team,"danger",true)
				g.tribes.tell(s.team,"The hearth is burning!    Space   Home",4.)
		elif g.elapsed>warn_time:
			warn_time=g.elapsed+7.
			g.tribes.tell(s.team,"Your "+A.ACTIONS[s.kind].title.to_lower()+" is under attack.",2.7)
	if cause!="punch":g.mixbus.spot("hit",s.p,.55,.26,430000+s.id)
	if s.hp>.0 and !contact_made and g.visible_at(s.p) and !g.contact(s.p,cause,velocity,1.56,.14):
		g.fx.burst(s.p,Color("#d49e63"),.61,5,.35)
	if s.hp<=.0:
		if s.kind=="hearth":
			# Resolve both cores at the end of this fixed tick. End-of-tick
			# victory must still use the direction of the decisive blow.
			s.fall_velocity=velocity
			s.fall_cause=cause
		else:collapse(s,false,velocity,cause)
func disband(s,keep_ending=false):
	# A house can fall while a crew is still on the road. Release them
	# before the footprint opens or their next path will target a ruin.
	s.erase("frame_birth")
	if !keep_ending:
		assembling.erase(s.id)
		s.erase("frame_done")
		s.erase("base_done")
		s.erase("prefab")
	needs[s.team].erase(s)
	clear_requests(s)
	for u in g.units:
		if u.role=="hand" and u.job==s.id and u.task in ["build","repair"]:
			clear_job(u)
			u.next_job=.0

func fall_hearth(side):
	for s in sites:
		if s.kind!="hearth" or s.team!=side or s.state=="ruin" or health(s)>.0:continue
		collapse(s,false,s.get("fall_velocity",Vector2.ZERO),s.get("fall_cause","impact"))
		return true
	return false

func collapse(s,salvage=false,velocity=Vector2.ZERO,cause="impact"):
	if s.state=="ruin":return
	g.rites.fires.detach("site",s.id)
	disband(s)
	mending.retire(s)
	var v=visuals[s.id]
	if !salvage and g.get("bodies"):
		var size=clampf(s.r/.91,.82,1.56)
		if s.kind=="lookout" and s.state=="ready":size=2.18*(OUTPOST_SCALE if s.has("outpost") else 1.)
		# A fresh lodge reserves a larger plot than its roof. Break the
		# visible shell at its own scale, even during an extension.
		if s.kind in ["lodge","dyehouse"] and s.state!="building" and is_instance_valid(v.node):
			size=v.node.transform.basis.x.length()
		g.bodies.destroy(s.p,"frame" if s.state=="building" else ("lodge" if s.kind in ["dyehouse","boatyard"] else s.kind),size,s.angle,velocity,s.team,cause)
	s.state="ruin"
	if g.get("rally"):g.rally.lost(s.id)
	w.unblock(s.p)
	if w.lanes.has(s.id):
		var freed=w.release_lane(s.id)
		if freed!=null and g.fleet:g.fleet.deep.edit(freed)
	if !salvage:
		if !g.get("bodies"):g.mixbus.spot("shatter",s.p,.86,.27,430000+s.id)
		if cause not in ["wave","tsunami","surf"] and w.altitude(s.p)>=.13:
			g.climate.blaze(s.p,.03,.87,3.8)
		if !g.get("bodies"):g.fx.burst(s.p,g.FIRE,.73,13,.58)
	if s.kind=="lookout":
		for t in g.climate.towers.duplicate():
			if t.get("site",0)==s.id:
				if g.combat and g.combat.get("watch"):g.combat.watch.forget(t)
				g.climate.towers.erase(t)
				g.climate.lamps.erase(t)
				t.node.queue_free()
	if s.kind=="dyehouse" and !salvage and is_instance_valid(v.addon):preload("res://turncoat_kit.gd").topple(g,gear,v.addon,s.p)
	for o in [v.node,v.foundation]:
		if is_instance_valid(o):
			if g.get("bodies"):
				g.bodies.retire(o)
				continue
			if g.sight:g.sight.release_structure(o)
			var fall=create_tween()
			fall.tween_property(o,"position",w.spot(s.p,-3.6),1.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			fall.tween_callback(o.queue_free)
	if selected==s.id:selected=0
	visuals.erase(s.id)
	capacity()
func unspent_refund(s)->Vector2i:
	if !s or !g.tribes.led(s.team) or s.kind=="hearth" or s.state not in ["building","upgrading"] or s.duration<=.0:return Vector2i.ZERO
	var unspent=clampf(1.-s.progress/s.duration,.0,1.)
	return Vector2i(floori(s.paid*unspent*.8),floori(s.paid_light*unspent*.8))

func salvage(s)->Vector2:
	var raw=unspent_refund(s)
	return Vector2(raw.x,minf(raw.y,maxf(.0,150.-g.tribes.list[s.team].mana)))

func refund_label(amount)->String:
	if amount>.0 and amount<.01:return "<0.01"
	var cents=roundi(amount*100.)
	if cents%100==0:return str(roundi(amount))
	if cents%10==0:return "%.1f"%amount
	return "%.2f"%amount

func bring_back(s):
	if !g.tribes.led(s.team) or s.kind=="hearth" or s.state not in ["building","upgrading"]:return
	# Keep the actual credit in double precision. A display vector
	# could leave 149.999999 light instead of reaching the cap.
	var value=unspent_refund(s)
	var lumber=value.x
	var home=g.tribes.tribe(s.team)
	var before=home.mana
	wood[s.team]+=lumber
	home.mana=minf(150.,home.mana+value.y)
	var light=refund_label(home.mana-before)
	if s.state=="upgrading":
		var pending=s.has("frame_done")
		disband(s,pending)
		s.state="ready"
		if !pending:
			var v=visuals[s.id]
			if g.get("bodies"):g.bodies.retire(v.foundation)
			else:clear_frame(v)
			v.foundation=null
			v.frame=[]
			v.fill=[]
	else:collapse(s,true)
	update_pile(s.team)
	g.mixbus.spot("carry",s.p,.42,.3)
	g.inform("Site cancelled   /   %d timber and %s light salvaged"%[lumber,light])
func cancel_site():
	if g.orders.hold("cancel_site"):return true
	if g.get("journal_hook"):g.trace_intent("cancel_site")
	if !registry.has(selected):return false
	var site=registry[selected]
	if site.team!=g.row or site.state not in ["building","upgrading"]:return false
	bring_back(site)
	return true

# Builder tasks carry stable lot and structure IDs. The reserve is released
# on reassignment, boarding, death, terrain changes or a lost route.
func setup_unit(u):
	u.task=""
	u.job=0
	u.auto_work=true
	u.cargo=0
	u.effort=.0
	u.next_job=.0
	u.work_p=u.p
	u.contact=.0
	u.hit_kind=""
	u.appointed=false
	u.swing=.0
	u.chase=.0
	u.goal_home=u.p
	u.locked=0
	u.stride=1.
	u.bow=.0
	u.transport=0
	u.ferry_slot=-1
	u.debark=.0
	u.ride=.0
	u.ride_from=Vector3.ZERO
	u.ship_target=0
	u.raid_role=""
	u.fight_until=.0
	if u.role=="hand":
		u.after_delivery={}
		u.haul_blocked=false
		hand_count[u.team]+=1
	gear.equip(u)

func disengage(u):
	# A save is possible immediately after a fatal hit. Start the
	# opposing return timer on that tick, even before its next decision.
	if u.hero and !g.tribes.led(u.team) and u.hp<=.0 and g.tide:
		g.tide.rival.s.returning=A.RIVAL_RETURN
	if u.role!="hand":return
	hand_count[u.team]=maxi(0,hand_count[u.team]-1)
	clear_job(u)
func fit_tool(u):
	if u.role=="hand" and is_instance_valid(u.get("grip")):
		u.grip.mesh=gear.meshes.mallet if u.task in ["build","repair"] else gear.meshes.axe

func release_claim(u):
	u.haul_blocked=false
	if u.task=="wood" and buckets.has(u.job) and buckets[u.job].reserve==u.id:
		buckets[u.job].reserve=0
	if u.task in ["build","repair"] and registry.has(u.job):
		var s=registry[u.job]
		s.builders=maxi(0,s.builders-1)
	u.task=""
	fit_tool(u)
	u.job=0
	u.effort=.0
	u.hit_kind=""
	u.contact=.0
	u.swing=.0
	u.appointed=false
func clear_job(u,preserve_delivery=false):
	if !preserve_delivery:u.after_delivery={}
	release_claim(u)
	u.route=PackedVector2Array()
	u.index=0
	u.order=false
func task_name(u):
	if u.ship:return "aboard"
	if u.transport:return "boarding"
	var rest=g.homelife.label(u) if g.get("homelife") else ""
	if rest!="":return rest
	if !u.auto_work:return "standing by"
	if u.cargo and u.get("haul_blocked",false):return "haul blocked"
	var request=u.get("after_delivery",{})
	if request.get("kind")=="wood":return "haul then cut"
	if request.get("kind")=="site":
		var site=registry.get(request.id)
		if site:return "haul then mend" if site.state=="ready" else "haul then build"
	return {"wood":"cutting","build":"building","repair":"repairing","return":"hauling","":"available"}.get(u.task,"working")
func accepts_work(u):
	return u.role=="hand" and u.hp>.0 and !u.ship and !u.transport and !u.home_phase and !u.panic and u.debark<=.0 and u.air<=.0 and !u.ragdoll and u.drown<=.0
# Match the edge to its fitted hand pose at the contact tick. The
# lowered worker hip moves every attachment down by .04765 * .299 m.
const HEW_STROKE=.488
const HEW_RATE=HEW_STROKE/(20.*.025)
const EDGE=Vector3(-.146603,.303536,.328261)
const STAND=.3595
# Horizontal bark sections at fixed local heights on the two tree
# meshes. Both trunks lean, particularly the lower bend of a palm.
# Use the fixed profile here, never a camera-dependent render pose.
const OAK_CUT=[
	Vector3(-.016,.010,.121),Vector3(-.004,.001,.097),Vector3(.014,.006,.085),
	Vector3(.057,.011,.092),Vector3(.047,.011,.086),Vector3(0,.006,.085),
	Vector3(-.056,-.003,.085),Vector3(-.084,-.007,.089),Vector3(-.107,-.011,.081)]
const PALM_CUT=[
	Vector3(-.028,.017,.099),Vector3(-.049,.016,.090),Vector3(-.079,.023,.081),
	Vector3(-.115,.034,.081),Vector3(-.156,.037,.072),Vector3(-.175,.036,.068),
	Vector3(-.177,.032,.063),Vector3(-.167,.034,.058),Vector3(-.131,.031,.056)]

func trunk(prop,height):
	var base=w.altitude(prop.p)
	var size=maxf(.01,prop.size*smoothstep(-.05,.42,base))
	var profile=OAK_CUT if prop.kind==w.oak else PALM_CUT
	var k=clampf(((height+.13-base)/size-.125)/.075,.0,8.)
	var i=mini(7,floori(k))
	var section=profile[i].lerp(profile[i+1],k-i)*size
	var across=Vector2(section.x,section.y).rotated(-prop.spin)
	var p=w.up(prop.p)*(w.R+height)+w.frame(prop.p)*Vector3(across.x,.0,across.y)
	return [p,section.z]

func cut_stance(prop,a):
	var face=Vector2.from_angle(a)
	var base=w.frame(prop.p)*Vector3(face.x,.0,face.y)
	var floor0=w.altitude(prop.p)
	var foot=prop.p
	# Refit on a slope. Cutting height depends on the worker's ground
	# and the trunk bends across that height.
	for i in 3:
		var cut=trunk(prop,floor0+.012+EDGE.y)
		foot=w.coords(cut[0]+base*(STAND+.44*cut[1]))
		floor0=w.altitude(foot)
	return foot

func tool_contact(u,p):
	var edge=w.spot(u.p,.012)+u.node.transform.basis*EDGE
	var point=w.coords(edge)
	var height=clampf(edge.length()-w.R-w.altitude(point),.04,.68)
	g.contact(point,"timber",p.direction_to(u.p),.36,height)

# Give each working hand a real upright to dress. The nav footprint is
# a disk but the timber frame is rectangular. Stopping at the edge of
# that disk left some workers chopping thin air at the end of a hall.
func peg(s,where):
	var span=gear.frame_size(s.kind)*(OUTPOST_SCALE if s.has("outpost") else (1.13 if s.state=="upgrading" else 1.))
	var basis=w.frame(s.p).rotated(w.up(s.p),s.angle)
	var origin=w.spot(s.p)
	var local=basis.transposed()*(w.spot(where)-origin)
	return origin+basis*Vector3(span.x*signf(local.x),.0,span.z*signf(local.z))

func work_edge(u,s):
	var span=gear.frame_size(s.kind)*(OUTPOST_SCALE if s.has("outpost") else (1.13 if s.state=="upgrading" else 1.))
	var origin=w.spot(s.p)
	var basis=w.frame(s.p).rotated(w.up(s.p),s.angle)
	var shortest=INF
	var selected_foot=null
	var fixtures=mending.obstructions(s)
	var beside=null
	for other in g.units:
		if other.id!=u.id and other.role=="hand" and other.task=="build" and other.job==s.id:
			beside=other.work_p
			break
	for sx in [-1,1]:
		for sz in [-1,1]:
			var corner=Vector3(sx*span.x,.0,sz*span.z)
			var direction=corner.normalized()
			for angle in [.0,.48,-.48,.81,-.81]:
				var foot=w.coords(origin+basis*(corner+direction.rotated(Vector3.UP,angle)*.415))
				var dist=u.p.distance_squared_to(foot)
				if dist>=shortest or !w.passable(foot):continue
				if beside!=null and foot.distance_squared_to(beside)<.66:continue
				var close_by=false
				for other in g.units:
					if other.id!=u.id and !other.ship and other.p.distance_squared_to(foot)<.47:
						close_by=true
						break
				var station=w.spot(foot)
				if mending.clearance(fixtures,station)<.052:continue
				var limit=basis.y.dot(station-origin)+.33
				var incline=maxf(.0,maxf(limit-.49,-.375-limit))
				var costly=100000.+incline*3000. if incline>.0 else .0
				var weight=dist+(.53*absf(angle))+(50. if close_by else .0)+costly
				if weight>=shortest or !w.reachable(u.p,foot):continue
				shortest=weight
				selected_foot=foot
	if selected_foot==null or !g.order(u,selected_foot,true):return false
	if u.task!="build" or u.job!=s.id:release_claim(u)
	u.work_p=selected_foot
	return true

func destination(u,p,rad,tree=null,preview=false):
	# Approach from the current side of the site. Try a second edge when
	# two builders would otherwise keep pushing their coworker away.
	var d=(u.p-p).angle()
	# Main.order clears a route on failure. Check reachability before
	# replacing a paid assignment, a pending walk or a swing in progress.
	var busy=u.task!="" or u.order or u.index<u.route.size()
	for offset in [.0,.62,-.62,1.3,-1.3,PI]:
		var a=d+offset+((u.id%3)-1)*.34
		var target=cut_stance(tree,a) if tree else p+Vector2.from_angle(a)*(rad+.36)
		if tree and !w.passable(target):continue
		var q=w.nearest(target,2)
		if q==null or q.distance_to(p)>rad+.81:continue
		if (busy or preview) and !w.reachable(u.p,q):continue
		if preview:return true
		if g.order(u,q,true):
			release_claim(u)
			u.work_p=q
			return true
	return false
# During a live final hold ordinary maintenance can use surplus
# timber and any repair credit the village already paid for. A direct
# player order or a damaged hearth still takes priority over scoring.
func reserve(side=0)->int:
	var t=g.tide
	if !t or g.shared or (g.testing and (!side or g.mission)) or t.until>t.HOLD+.0001 or t.held[side]<=.0:return 0
	if t.held[side]+t.until<t.HOLD-.0001 or t.force[side]<t.WEIGHT or t.force[1-side]:return 0
	if g.gates[t.mark].own!=1-2*side:return 0
	return t.PRICE

func repair_funds(s,manual=false)->bool:
	if s.credit>.0:return true
	var saved=0 if manual or s.kind=="hearth" else reserve(s.team)
	return wood[s.team]>saved

func assign_build(u,s,forced=false,preview=false):
	if u.cargo or u.team!=s.team or !accepts_work(u):return false
	if s.builders>=ATTEND and !(u.job==s.id and u.task in ["build","repair"]):return false
	if s.state=="ruin" or health(s)<=.0:return false
	var can_repair=health(s)<s.max-.1 and repair_funds(s,forced)
	if s.state=="ready" and !can_repair:return false
	if u.task in ["build","repair"] and u.job==s.id:
		if !preview:u.appointed=u.appointed or forced
		return true
	# Check access to the site, reserving exact hammer and footing
	# placement for a confirmed order when nearby bodies may have moved.
	if preview:return w.reachable(u.p,s.p)
	var reached=mending.position(u,s) if s.state=="ready" else work_edge(u,s)
	if !reached and (s.state=="ready" or !destination(u,s.p,s.r)):return false
	u.task="repair" if s.state=="ready" else "build"
	fit_tool(u)
	u.job=s.id
	u.appointed=forced
	u.auto_work=true
	s.builders+=1
	return true
func call_near(s):
	# Those who only stand about go first, then the ones at the trees.
	if g.get("homelife"):g.homelife.call_to(s)
	var ready=[]
	for u in g.units:
		if u.team!=s.team or u.role!="hand" or !u.auto_work or u.cargo or u.transport or u.ship:continue
		if u.task in ["build","repair"] or u.appointed:continue
		ready.append(u)
	ready.sort_custom(func(a,b):
		var first=a.p.distance_squared_to(s.p)
		var second=b.p.distance_squared_to(s.p)
		return first<second or (first==second and a.id<b.id))
	for u in ready:
		if s.builders>=ATTEND:break
		if g.get("homelife") and g.homelife.coming(s)>=ATTEND:break
		assign_build(u,s)
	if s.state!="ready" and g.get("homelife"):g.homelife.call_carriers(s)
func assign_wood(u,lot,forced=false,preview=false):
	if lot.reserve and lot.reserve!=u.id:return false
	if lot.stock<=0 or w.altitude(lot.p)<.29 or w.props[lot.i].get("cleared",false):return false
	if u.cargo or !accepts_work(u):return false
	if u.task=="wood" and u.job==lot.i and lot.reserve==u.id:
		if !preview:u.appointed=u.appointed or forced
		return true
	if !destination(u,lot.p,.14,w.props[lot.i],preview):return false
	if preview:return true
	u.task="wood"
	u.job=lot.i
	u.auto_work=true
	u.appointed=forced
	lot.reserve=u.id
	return true
func work_group(all_land=false)->Array:
	var eligible=func(u):return u.team==g.row and accepts_work(u) and u.stun<=.0 and !u.garrison and !u.reserved_watch
	var group=g.chosen.filter(eligible)
	return g.units.filter(eligible) if all_land or group.is_empty() else group

func call_to_work():
	var group=work_group()
	if group.is_empty():
		g.reject("No builders available on land.")
		return
	for u in group:
		# Returning idle hands to work must not reassign active ones or
		# discard a delivery instruction, a grove or a half-finished cut.
		if !u.auto_work:
			g.waypoints.cancel(u)
			clear_job(u)
			u.auto_work=true
		u.own_work=false
		if u.task=="":u.next_job=.0
	g.mixbus.say("jobs")
	g.inform("Builders at work   /   %d"%group.size())
	g.mixbus.fx("click",.5)
# New maritime chapters can use their established beachhead as a supply
# point. Keep the existing village piles and harvest radius everywhere else.
func supply_point(u,fallback):
	if !g.tribes.led(u.team) or !w.profile.has("harbour") or !g.fleet:return fallback
	return g.fleet.passage.supply_point(u,fallback)

func queue_delivery(u,kind,id,preview=false):
	# A carrying hand must deliver the bundle before accepting a new
	# job. A change of mind does not restart this trip or reserve a
	# distant tree while somebody else can still use it.
	if !u.cargo or !accepts_work(u):return false
	var store=supply_point(u,piles[u.team])
	if !w.reachable(u.p,store):return false
	if kind=="site":
		var site=registry.get(id)
		if !site or site.team!=u.team or site.state=="ruin" or health(site)<=.0:return false
		if !w.reachable(store,site.p):return false
	elif kind=="wood":
		var lot=buckets.get(id)
		if !lot or lot.stock<=0 or !w.reachable(store,lot.p):return false
	else:return false
	if preview:return true
	if u.task!="return":clear_job(u)
	g.waypoints.cancel(u)
	u.auto_work=true
	u.next_job=.0
	u.own_work=false
	u.after_delivery={"kind":kind,"id":id}
	return true

func follow_up(u,request):
	if request.is_empty():return
	if request.kind=="site":
		var s=registry.get(request.id)
		if s and assign_build(u,s,true):return
	else:
		var lot=buckets.get(request.id)
		if lot and (assign_wood(u,lot,true) or fetch_tree(u,lot.p,true)):return
	u.next_job=.0
	if g.tribes.here(u.team) and g.elapsed>warn_work:
		warn_work=g.elapsed+5.
		g.tribes.tell(u.team,"Job unavailable after delivery. Builder looking for work.",2.7)

func clear_requests(site):
	for u in g.units:
		if u.role!="hand":continue
		var request=u.get("after_delivery",{})
		if request.get("kind")=="site" and request.id==site.id:u.after_delivery={}

func work_preview(p)->String:
	return work_at(p,true)

func work_order(p):
	return work_at(p,false)

func work_at(p,preview):
	var group=g.chosen.filter(func(u):return u.role=="hand" and !u.ship)
	if group.is_empty():return "" if preview else false
	var site=nearby(p,g.row,.62)
	if site and site.state=="ready" and health(site)>=site.max:site=null
	var lot=lot_at(p) if !site else null
	if !site and !lot:return "" if preview else false
	var action="gather" if !site else ("repair" if site.state=="ready" else "build")
	var now=0
	var queued=0
	for u in group:
		if u.cargo:continue
		var accepted=assign_build(u,site,true,preview) if site else (assign_wood(u,lot,true,preview) or fetch_tree(u,lot.p,true,preview))
		if accepted:
			if preview:return action
			g.waypoints.cancel(u)
			u.own_work=false
			now+=1
	for u in group:
		if !u.cargo:continue
		if site and site.builders+queued>=ATTEND:break
		if queue_delivery(u,"site" if site else "wood",site.id if site else lot.i,preview):
			if preview:return action
			queued+=1
	if preview:return "invalid"
	if now+queued==0:
		if site and site.builders>=ATTEND:g.reject("Two builders are already on this job.")
		elif site:g.reject("Builders need a clear route. Repairs need spare timber.")
		else:g.reject("That grove is busy or unreachable.")
		return true
	var title="Builders assigned" if site else "Harvesting timber"
	var note=str(now) if !queued else ("%d now, %d after delivery"%[now,queued] if now else "%d after delivery"%queued)
	g.inform(title+"   /   "+note,2.4)
	g.mixbus.say("jobs")
	return true
func lot_at(p):
	var distance=.94
	var nearest=null
	for lot in groves:
		var d=lot.p.distance_to(p)
		if d<distance and lot.stock>0:
			distance=d
			nearest=lot
	return nearest
func own_store()->int:
	return CAP if g.get("mission") else g.homelife.STORE
func fetch_tree(u,preferred=null,forced=false,preview=false):
	var own=u.get("own_work",false)
	if !forced and wood[u.team]>=(CAP if !own else own_store()):return false
	var center=preferred if preferred!=null else supply_point(u,homes[u.team])
	var nearby_lots=[]
	for lot in groves:
		if lot.reserve or lot.stock<=0 or lot.p.distance_squared_to(center)>(26. if forced else 420.):continue
		if w.altitude(lot.p)<.33:continue
		var value=lot.p.distance_squared_to(center)*.63+lot.p.distance_squared_to(u.p)*.37
		nearby_lots.append([value,lot])
	nearby_lots.sort_custom(func(a,b):return a[0]<b[0] or (a[0]==b[0] and a[1].i<b[1].i))
	var tries=0
	for j in mini(24 if own else 9,nearby_lots.size()):
		if own and !forced and g.homelife.danger(u.team,nearby_lots[j][1].p):continue
		if assign_wood(u,nearby_lots[j][1],forced,preview):return true
		tries+=1
		if tries>=9:break
	return false
func find_work(u):
	var side=u.team
	if u.cargo>0:
		if destination(u,supply_point(u,piles[side]),.45):
			u.task="return"
			return
		u.haul_blocked=true
		u.next_job=3.
		return
	for s in needs[side]:
		if u.get("own_work",false) and g.homelife.danger(side,s.p):continue
		if s.builders<ATTEND and assign_build(u,s):return
	if !fetch_tree(u):u.next_job=3.+.16*(u.id%7)
func grow(dt):
	for lot in groves:
		if lot.grow<=0.:continue
		lot.grow=maxf(0.,lot.grow-dt)
		if lot.grow>11.:continue
		var prop=w.props[lot.i]
		prop.size=lot.base*lerpf(.18,1.,smoothstep(.0,11.,11.-lot.grow))
		w.position_prop(prop)
		if lot.grow<=0.:lot.stock=16
func sweep():
	# A wave or a burst can fell a reserved tree before its cutter
	# arrives. Release the claim on the existing job clock.
	for u in g.units:
		if u.role!="hand" or u.task!="wood":continue
		var lot=buckets.get(u.job)
		if lot and lot.stock>0 and lot.reserve==u.id and w.altitude(lot.p)>=.27:continue
		clear_job(u)
		u.next_job=.0
	needs=g.tribes.row_of([])
	for s in sites:
		if s.state=="ruin" or health(s)<=.0:continue
		if s.state!="ready":
			needs[s.team].append(s)
		elif health(s)<s.max-.1 and repair_funds(s):
			if s.kind=="hearth":needs[s.team].push_front(s)
			else:needs[s.team].append(s)
	for side in needs.size():update_pile(side)
func act(u,task,p,dt):
	var aim=w.spot(p)
	if task=="wood":aim=trunk(w.props[u.job],w.altitude(u.p)+.012+EDGE.y)[0]
	elif task=="build":aim=peg(registry[u.job],u.work_p)
	var d=w.frame(u.p).transposed()*(aim-w.spot(u.p))
	if d.length_squared()>.002:
		var heading=atan2(d.x,d.z)-atan2(EDGE.x,EDGE.z)
		u.yaw=rotate_toward(u.yaw,heading,dt*9.5)
		u.node.transform.basis=w.frame(u.p).rotated(w.up(u.p),u.yaw)
	u.swing-=dt
	if u.swing<=.0:
		u.swing=1.22+.061*(u.id%5)
		u.cast=.86
		u.anim.play("hew",.116,HEW_RATE)
		u.contact=HEW_STROKE
		u.hit_kind=task
	if u.contact>0.:
		u.contact-=dt
		if u.contact<=.0:
			g.mixbus.work_hit(u.p,u.id,"cut" if task=="wood" else "hammer")
			if task in ["wood","build","repair"]:tool_contact(u,p)
func build_rate(count)->float:
	return .88 if count>=2 else 1.

func work(u,dt):
	if u.get("egress"):return
	if u.ship or u.transport or !u.auto_work or u.stun>0 or u.air>0 or u.debark>0 or u.get("ragdoll",false) or u.get("panic",0) or u.get("home_phase",0) or u.drown>.0:return
	u.next_job=maxf(.0,u.next_job-dt)
	if u.task=="":
		if u.next_job<=.0:find_work(u)
		return
	if u.index<u.route.size():return
	if u.p.distance_squared_to(u.work_p)>1.51:
		u.next_job=.55
		clear_job(u,u.task=="return")
		return
	var side=u.team
	if u.task=="return":
		if u.p.distance_to(supply_point(u,piles[side]))>1.91:
			clear_job(u,true)
			return
		u.effort+=dt
		if u.effort<.53:return
		var amount=u.cargo
		wood[side]+=amount
		wood_in[side]+=amount
		u.cargo-=amount
		u.pack.visible=u.cargo>0
		update_pile(side)
		g.mixbus.spot("carry",u.p,.32,.5,u.id)
		if side==g.me:last_delivered=g.elapsed
		var request=u.get("after_delivery",{})
		clear_job(u)
		follow_up(u,request)
		return
	if u.task=="wood":
		var lot=buckets[u.job]
		if lot.stock<=0 or w.altitude(lot.p)<.27 or u.p.distance_to(lot.p)>1.25 or lot.reserve!=u.id:
			clear_job(u)
			return
		# A passing carrier can shoulder a cutter to the far side of
		# the trunk. Recover with a short, bounded step on walkable land.
		var gap=u.work_p.distance_squared_to(u.p)
		if gap>.0025:
			u.contact=.0
			u.hit_kind=""
			u.swing=.0
			if !w.passable(u.work_p) or !g.order(u,u.work_p,true):clear_job(u)
			return
		if gap>.000025:
			var foot=u.p.move_toward(u.work_p,dt*.63)
			if w.passable(foot):u.p=foot
		act(u,"wood",lot.p,dt)
		u.effort+=dt
		if u.effort>=LOAD_SEC:
			u.cargo=mini(CARRY,lot.stock)
			lot.stock-=u.cargo
			if lot.stock<=0:lot.grow=109.+posmod(lot.i,35)
			var o=w.props[lot.i]
			if lot.stock<=0 and g.get("bodies"):
				g.bodies.destroy(lot.p,"oak" if o.kind==w.oak else "tree",o.size,o.spin,(lot.p-u.p).normalized()*.6)
			# Keep the standing tree rooted while taking bundles. Its
			# replacement is a seedling after the trunk is actually down.
			if lot.stock<=0:
				o.size=lot.base*.18
				w.position_prop(o)
			u.pack.visible=true
			clear_job(u)
		return
	var s=registry.get(u.job)
	# Homes of a shared match lie far out, where a step on the map is shorter on
	# the ground: the far corner of a frame was out of reach there.
	if s==null or s.state=="ruin" or u.p.distance_to(s.p)>s.r+(1.95 if g.shared else 1.21):
		clear_job(u)
		return
	if u.task=="build":
		var gap=u.work_p.distance_squared_to(u.p)
		if gap>.009:
			u.contact=.0
			u.hit_kind=""
			u.swing=.0
			if !work_edge(u,s) and (!w.passable(u.work_p) or !g.order(u,u.work_p,true)):clear_job(u)
			return
		if gap>.000025:
			var foot=u.p.move_toward(u.work_p,dt*.63)
			if w.passable(foot):u.p=foot
	elif u.task=="repair":
		if health(s)<=.0 or health(s)>=s.max or s.state!="ready":
			clear_job(u)
			return
		var gap=u.work_p.distance_squared_to(u.p)
		if gap>.0025:
			u.contact=.0
			u.hit_kind=""
			u.swing=.0
			if !mending.position(u,s) and (!w.passable(u.work_p) or !g.order(u,u.work_p,true)):clear_job(u)
			return
		if gap>.000025:
			var foot=u.p.move_toward(u.work_p,dt*.63)
			if w.passable(foot):u.p=foot
		if !repair_funds(s,u.appointed):
			clear_job(u)
			return
		if !mending.touch(s,u):return
	act(u,u.task,s.p,dt)
	if u.task=="build":
		if s.state not in ["building","upgrading"]:clear_job(u);return
		# In test mode the site goes up by itself, see quicken(). They only help it look so.
		if !g.testing or side:advance(s,dt*build_rate(s.builders)*g.tribes.pace(side))
	elif u.task=="repair":
		if s.credit<=.0:
			wood[side]-=1
			s.credit=REPAIR
		var amount=minf(minf(4.5*dt,s.credit),s.max-health(s))
		if s.kind=="hearth" and s.touched>g.elapsed-2.:amount*=.55
		s.credit-=amount
		healed[side]+=amount
		set_health(s,health(s)+amount)
		if amount>.0:g.rites.fires.mend("site",s.id)
func advance(s,effort):
	var tier=clampi(floori(4.*s.progress/s.duration),0,3)
	s.progress+=effort
	var reached=clampi(floori(4.*s.progress/s.duration),0,3)
	if reached>tier:g.mixbus.work_hit(s.p,s.id,"lift" if reached==3 else "beam")
	if s.state=="building":s.hp=minf(s.max,s.hp+effort*s.max*.72/s.duration)
	stage(s)
	if s.progress>=s.duration:complete(s)

# Test mode: free and quick, but through the same stages, and nobody has to come.
func quicken(dt):
	for s in sites:
		if !s.team and s.state in ["building","upgrading"] and !(s.has("frame_done") and s.state=="upgrading"):advance(s,dt*s.duration/QUICK)

func step(dt):
	if g.testing:quicken(dt)
	if !assembling.is_empty():assembly_tick()
	job_tick-=dt
	if job_tick<=0.:
		job_tick+=JOB_STEP
		sweep()
		grow(JOB_STEP)
		if w.revision!=last_rev:
			last_rev=w.revision
			# Always anchor to the recorded plot. Visual recoil must not
			# accumulate into a shift of the terrain contact point.
			for id in visuals:
				var v=visuals[id]
				var base=w.spot(registry[id].p)
				for shell in [v.node,v.foundation]:
					if is_instance_valid(shell):
						shell.position=base
						Rooms.settle(g,shell)
	var army=g.combat.army if g.combat else null
	if army:
		var i:int=army.hand(0)
		while i>=0:
			var u=g.units[i]
			if u.role=="hand" and u.hp>0:work(u,dt)
			i=army.hand(i+1)
	else:
		for u in g.units:
			if u.role=="hand" and u.hp>0:work(u,dt)
	if !mending.live.is_empty():mending.step()
func priority(side):
	return needs[side].front() if !needs[side].is_empty() else null
