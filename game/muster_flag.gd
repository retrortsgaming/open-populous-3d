extends RefCounted

# A flag belongs to a producer, never to the current camera or selection.
# Bind that producer when the job is queued, read its latest orders at birth.
const A=preload("res://catalogue.gd")
const HOME=1
const EXIT=Vector2(1.83,1.4)
const Prison=preload("res://prison.gd")
const SIDES=[0,1,-1,2,-2,3,-3,4,-4,5,-5,6,-6]
var g
var w
var points={}
var home_selected=false
var quick
var quick_red
var last_hover=[]
var hover_result=""
var display_key=[]
var trail=PackedVector3Array()
var blocked=false
var warning=.0

func _init(game):
	g=game
	w=g.world
	quick={"id":HOME,"team":0,"kind":"hearth","state":"ready","p":g.BASE,"r":1.2831,"angle":.0,"hp":480.,"max":480.}
	quick_red={"id":2,"team":1,"kind":"hearth","state":"ready","p":g.RED,"r":1.28*.91,"angle":.28,"hp":480.,"max":480.}

func producer(id,side=-1):
	var team_side=side if side>=0 else g.local_team
	if id<=0:return null
	if !g.expedition:
		var want=2 if team_side==1 else HOME
		if id!=want or g.get_hp(team_side)<=.0:return null
		var q=quick_red if team_side==1 else quick
		q.hp=g.get_hp(team_side)
		return q
	if !g.village:return null
	var site=g.village.registry.get(id)
	if !site or site.team!=team_side or site.state!="ready" or site.kind not in ["hearth","hall","dyehouse"]:return null
	return site if g.village.health(site)>.0 else null

func available(id,side=-1):
	return producer(id,side)!=null

func current():
	if !g.chosen.is_empty() or (g.scout and g.scout.selected) or (g.fleet and g.fleet.current):return null
	if g.combat and g.combat.watch.focused:return null
	if g.expedition:return producer(g.village.selected,g.local_team) if g.village else null
	return producer(2 if g.local_team==1 else HOME,g.local_team) if home_selected else null

func selected():
	return current()!=null

func label():
	var site=current()
	if site and site.kind=="dyehouse":return "Dye house"
	return "Hall" if site and site.kind=="hall" else "Hearth"

func has_point():
	var site=current()
	return site!=null and points.has(site.id)

func hearth_id(side=-1):
	var team_side=side if side>=0 else g.local_team
	if g.expedition and g.village:
		for site in g.village.sites:
			if site.kind=="hearth" and site.team==team_side:return site.id
	return 2 if team_side==1 else HOME

func source_id(role,side=-1):
	var team_side=side if side>=0 else g.local_team
	var workshop="dyehouse" if A.ACTIONS[role].get("dye",false) else "hall"
	if !g.expedition or !(A.ACTIONS[role].get("hall",false) or workshop=="dyehouse"):return hearth_id(team_side)
	var site=current() if team_side==g.local_team else null
	if site and site.kind==workshop:return site.id
	# Never depend on iteration order when multiple Halls were restored.
	var first=0
	var flagged=0
	for candidate in g.village.sites:
		if candidate.kind!=workshop or !available(candidate.id,team_side):continue
		if !first or candidate.id<first:first=candidate.id
		if points.has(candidate.id) and (!flagged or candidate.id<flagged):flagged=candidate.id
	if flagged:return flagged
	return first if first else hearth_id(team_side)

func blur():
	home_selected=false
	if g.village and available(g.village.selected):g.village.selected=0

func home_at(screen):
	var me=g.local_team if g.mp_active else 0
	var hp_here=g.get_hp(me)
	var pos=g.get_home(me)
	if g.expedition or g.front or hp_here<=.0 or !g.visible_at(pos):return false
	if me==0 and g.sight and is_instance_valid(g.home_node) and g.sight.fraction(g.home_node)>.8:return false
	var top=w.spot(pos,2.18)
	if g.cam.is_position_behind(top):return false
	var peak=g.cam.unproject_position(top)
	var base=g.position2(pos,.12)
	var edge=g.cam.unproject_position(top+g.cam.basis.x*1.04)
	var near=Geometry2D.get_closest_point_to_segment(screen,base,peak)
	return near.distance_to(screen)<maxf(5.,peak.distance_to(edge))

func focus_home(screen):
	if !home_at(screen):return false
	home_selected=true
	g.chosen.clear()
	g.tracking=false
	g.mixbus.pick("site")
	return true

func is_reset(screen,p):
	var site=current()
	if !site:return false
	if p!=null and p.distance_squared_to(site.p)<=site.r*site.r:return true
	if !g.expedition:return home_at(screen)
	return g.hud.pick_site(screen,p)==site

func right(screen,p):
	if is_reset(screen,p):return clear()
	return send(p)

func send(p):
	var site=current()
	if !site:return false
	if !point_valid(p):
		g.reject("Set a rally point on land.")
		return false
	if p.distance_squared_to(site.p)<=site.r*site.r:return reset(site.id)
	return assign(site.id,p)

func clear():
	var site=current()
	return reset(site.id) if site else false

func lost(id):
	points.erase(id)
	if !g.expedition and id==(2 if g.mp_active and g.local_team==1 else HOME):home_selected=false
	if !display_key.is_empty() and display_key[0]==id:display_key.clear()
	last_hover.clear()

func reset(id):
	if g.get("journal_hook"):g.trace_intent("rally_clear",null,"",false,id)
	if !available(id):return false
	points.erase(id)
	display_key.clear()
	g.mixbus.pick("move")
	g.inform("Rally point cleared",1.65)
	return true

func point_valid(p):
	return p is Vector2 and p.is_finite() and absf(p.x)<=w.span*.5 and absf(p.y)<=w.latitude_cap

# The longhouse opening is really cut into the mesh on +Z. In GLB space
# the central arch spans x = -.116 to .116, its two posts reach z = .45.
# Route from the threshold to open ground, independently of camera culls,
# damage shake or a construction animation's current transform.
func threshold(site):
	var scale_xz=1.44 if site.kind=="hall" else site.r/.91*1.13
	var forward=w.frame(site.p).rotated(w.up(site.p),site.angle).z
	return w.coords(w.spot(site.p)+forward*(.415*scale_xz))

# Clear the posts before fanning out into a crowded yard. Both ends are
# saved. Recompute the same fillet from the producer centre on restore.
func porch(center,first,outside):
	return first+center.direction_to(first)*minf(.42,.52*first.distance_to(outside))

func stride_out(step):
	# Out of a prison: a road of its own, through the gate.
	if step.has("way"):return Prison.along(step.way,float(step.tick)/step.total)
	var center
	if g.expedition:center=g.village.registry[step.id].p
	else:center=g.BASE if step.id==HOME else g.RED
	var a:Vector2=step.from
	var b:Vector2=step.to
	var corner=porch(center,a,b)
	var first=a.distance_to(corner)
	var last=corner.distance_to(b)
	var radius=minf(.164,minf(first,last)*.5)
	var at=(first+last)*step.tick/step.total
	if at<=first-radius:return a.move_toward(corner,at)
	if at>=first+radius:return corner.move_toward(b,at-first)
	var t=(at-first+radius)/(2.*radius)
	var left=corner.move_toward(a,radius)
	var right=corner.move_toward(b,radius)
	return left.lerp(corner,t).lerp(corner.lerp(right,t),t)

func approach(site,front,p):
	# A producer's own solid navigation cells extend past the doorway.
	# Exempt that footprint only. Never exit through the next house.
	for other in w.occupied:
		if other[0]==site.p or other[0].distance_squared_to(site.p)>36.:continue
		var closest=Geometry2D.get_closest_point_to_segment(other[0],porch(site.p,front,p),p)
		if closest.distance_squared_to(other[0])<pow(other[1]+.063,2):return false
	for i in 4:
		if w.altitude(front.lerp(p,(i+1.)*.2))<.035:return false
	return true

func exit_at(site,spread=false):
	var front=threshold(site)
	var forward=site.p.direction_to(front)
	var first=null
	for offset in [.37,.76,1.19]:
		for i in SIDES:
			var p=site.p+forward.rotated(i*.154)*(site.r+offset)
			if !w.passable(p) or w.altitude(p)<.13 or !approach(site,front,p):continue
			if !spread:return p
			if first==null:first=p
			var open=true
			for actor in g.units:
				if actor.ship or actor.garrison or actor.hp<=.0:continue
				if departure(actor).distance_squared_to(p)<.38:
					open=false
					break
			if open:return p
	return first

func departure(u):
	return u.egress.to if u.get("egress") else u.p

func open_door(site,role,fallback):
	if !site:return g.spawn(fallback,0,false,role)
	var first=threshold(site)
	var outside=exit_at(site,true)
	if outside==null:
		# A new fortification or sink can block the whole porch. Release
		# the paid recruit onto the porch itself; no teleport across water.
		outside=first+site.p.direction_to(first)*.38
	var u=g.spawn(outside,site.team,false,role)
	if !u:return null
	var period=.99 if site.team else 1.10
	var corner=porch(site.p,first,outside)
	var distance=first.distance_to(corner)+corner.distance_to(outside)
	var ticks=clampi(roundi(distance*40./period),1,200)
	var wait=0
	for other in g.units:
		var step=other.get("egress")
		if !step or step.id!=site.id:continue
		wait=maxi(wait,23-step.tick)
	u.egress={"id":site.id,"from":first,"to":outside,"total":ticks,"tick":-mini(320,wait)}
	u.p=first
	u.goal=outside
	u.anchor=outside
	u.goal_home=outside
	u.leash=outside
	u.yaw=PI*.5-site.p.angle_to_point(first)
	u.speed=period
	u.moving=true
	u.anim.play("Running",.0,preload("res://stride.gd").pace(u))
	u.anim.seek(.0,true)
	g.place_unit(u)
	refresh_egress(u)
	return u

func red(role,fallback):
	var site=null
	if g.expedition:
		var home=null
		var hall=null
		var vats=null
		for s in g.village.sites:
			if s.team!=1 or s.state!="ready" or g.village.health(s)<=.0:continue
			if s.kind=="hall" and (!hall or s.id<hall.id):hall=s
			if s.kind=="hearth":home=s
			if s.kind=="dyehouse" and (!vats or s.id<vats.id):vats=s
		site=hall if hall and role in ["slinger","mender"] else home
		if vats and role=="turncoat":site=vats
	else:
		site={"id":2,"team":1,"kind":"hearth","p":g.RED,"r":1.28*.91,"angle":.28}
	return open_door(site,role,fallback) if site else g.spawn(fallback,1,false,role)

func reveal(u,amount):
	# The body, clothes, weapon and the occluded silhouette must disappear
	# together. Stop touching the material as soon as the arch is clear.
	for mesh in u.node.find_children("*","MeshInstance3D",true,false):
		if mesh==u.halo:continue
		mesh.transparency=amount
	u.body.set_instance_shader_parameter("fall_visibility",1.-amount)

func refresh_egress(u):
	if !u.get("egress"):return
	if u.egress.has("road"):
		if u.egress.door:reveal(u,1.-smoothstep(.0,12.,float(u.egress.tick)))
		return
	if u.egress.has("way"):
		Prison.dress(g,u)
		return
	reveal(u,1.-smoothstep(.0,13.,float(u.egress.tick)))

func cancel(u,transfer=false):
	if !u.get("egress"):return
	if u.egress.has("road"):
		if !transfer and u.egress.door and u.egress.tick<13:reveal(u,.0)
	elif u.egress.has("way"):
		Prison.joined(g,u)
	elif !transfer and u.egress.tick<13:reveal(u,.0)
	u.egress={}

func walk_out(u,dt):
	if !u.get("egress"):return false
	var road=u.egress.has("road")
	var freed=u.egress.has("way") and !road
	# Nobody runs back through the stakes in fear.
	if u.air>.0 or u.ragdoll or u.drown>.0 or u.home_phase or (u.panic and !freed):
		cancel(u)
		return false
	if dt<=.0:return true
	var step=u.egress
	step.tick+=1
	if step.tick<=0:
		if freed and !g.combat.idling(u):g.combat.idle(u)
		return true
	if freed and !u.moving:
		u.moving=true
		u.speed=Prison.PACE
		u.anim.play("Running",.16,preload("res://stride.gd").pace(u))
	var next_point=stride_out(step)
	u.yaw=rotate_toward(u.yaw,PI*.5-u.p.angle_to_point(next_point),dt*12.5)
	u.p=next_point
	g.place_unit(u)
	if !freed and step.tick<=13:refresh_egress(u)
	if freed:Prison.dress(g,u)
	if step.tick>=5 and g.mixbus.has_method("foot"):g.mixbus.foot(u)
	if step.tick>=step.total:
		cancel(u)
		if !w.passable(u.p) or w.altitude(u.p)<.13:
			u.route=PackedVector2Array()
			u.index=0
			u.order=false
	return true

func destination(p):
	if !point_valid(p) or g.basin.close(p):return null
	for gate in g.gates:
		if p.distance_squared_to(gate.p)<=2.7*2.7:
			# Gate centers are occupied by the shrine itself.
			return w.nearest(gate.p,5)
	if !w.passable(p) or w.altitude(p)<.13:return null
	return p

func preview(p):
	var site=current()
	if !site or !point_valid(p):return "Choose dry land."
	if p.distance_squared_to(site.p)<=site.r*site.r:return ""
	var goal=destination(p)
	if goal==null:return "Choose open land."
	# Don't spend an A* query on every pixel while terrain is moving.
	if w.probing or !w.edits.is_empty():return ""
	var key=[site.id,w.revision,Vector2i((goal*2.).round())]
	if key==last_hover:return hover_result
	last_hover=key
	var origin=exit_at(site)
	hover_result="" if origin!=null and w.reachable(origin,goal) else "No route from this building."
	return hover_result

func assign(id,p,side=-1):
	var team_side=side if side>=0 else g.local_team
	if g.get("journal_hook"):g.trace_intent("rally",p,"",false,id)
	var site=producer(id,team_side)
	if !site:return false
	var goal=destination(p)
	if goal==null:
		if team_side==g.local_team:g.reject("Rally on open land. Raise a crossing with Upwell.")
		return false
	var origin=exit_at(site)
	if origin==null:
		if team_side==g.local_team:g.reject("Clear a path out of this building.")
		return false
	goal=g.waypoints.stance(goal)
	var path=w.path(origin,goal)
	if path.is_empty():
		if team_side==g.local_team:g.reject("No route from this building. Try Upwell.")
		return false
	points[id]=goal
	if team_side==g.local_team:
		set_trail(site,origin,goal,path)
		g.mixbus.pick("move")
		g.inform("Rally point set. New recruits will march here.",2.35)
	return true

func recruit(role,id=0,side=0):
	# Preserve a queued order's identity even when the Hall is lost.
	# A paid job still completes at the hearth in that case.
	var site=producer(id,side) if id else null
	if !site:site=producer(hearth_id(side),side)
	var u=open_door(site,role,g.get_home(side)+EXIT)
	if !u or !site or !points.has(site.id):return u
	if role=="hand":u.auto_work=false
	var goal=points[site.id]
	var origin=departure(u)
	if w.passable(origin) and w.passable(goal) and w.altitude(goal)>=.13:
		var to=formation(goal,u)
		if g.order(u,to,role=="hand") or (to!=goal and g.order(u,goal,role=="hand")):
			u.anchor=u.goal
			return u
	if side==g.local_team and g.elapsed>=warning:
		warning=g.elapsed+5.
		g.inform("Rally route blocked. Select the building to move its flag.",3.5)
	return u

func vacant(p,u):
	for other in g.units:
		if other==u or other.ship or other.garrison or other.hp<=.0:continue
		if p.distance_squared_to(other.p)<.38:return false
	return true

func formation(goal,u):
	if vacant(goal,u):return goal
	for r in [.74,1.26]:
		for i in 8:
			var q=goal+Vector2.from_angle((i+u.id)*TAU/8.)*r
			if w.passable(q) and vacant(q,u) and g.waypoints.same_bank(goal,q):return q
	return goal

func snapshot():
	var flags={}
	for id in points:
		if available(id):flags[id]=points[id]
	return {"schema":1,"home_selected":home_selected and !g.expedition,"points":flags}

static func valid_snapshot(row,span=256.,latitude_cap=57.):
	if !(row is Dictionary):return false
	if row.is_empty():return true
	if row.size()!=3 or row.get("schema")!=1 or !(row.get("home_selected") is bool) or !(row.get("points") is Dictionary):return false
	for id in row.points:
		var p=row.points[id]
		if !(id is int) or id<=0 or !(p is Vector2) or !p.is_finite() or absf(p.x)>span*.5 or absf(p.y)>latitude_cap:return false
	return true

func restore(row):
	if !valid_snapshot(row,w.span,w.latitude_cap):return false
	home_selected=row.get("home_selected",false) and !g.expedition
	points=row.get("points",{}).duplicate()
	last_hover.clear()
	display_key.clear()
	trail.clear()
	blocked=false
	return true


# Only the selected producer pays for a route preview. The world points
# follow the actual navigation turns and terrain, then project through the
# match camera. No animated geometry or view data enters the save.
func set_trail(site,origin,goal,path):
	display_key=[site.id,goal,w.revision]
	trail.clear()
	blocked=path.is_empty()
	if blocked:return
	var prev:Vector2=origin
	trail.append(w.spot(prev,.086))
	for step in path:
		var pieces=maxi(1,ceili(prev.distance_to(step)*1.8))
		for i in range(1,pieces+1):
			trail.append(w.spot(prev.lerp(step,float(i)/pieces),.086))
		prev=step

func refresh(site,goal):
	if w.probing or !w.edits.is_empty():return
	if display_key==[site.id,goal,w.revision]:return
	var path=PackedVector2Array()
	var origin=exit_at(site)
	if origin!=null and w.passable(goal) and w.altitude(goal)>=.13:path=w.path(origin,goal)
	set_trail(site,origin,goal,path)

func route(h,view):
	var strokes=PackedVector2Array()
	var phase=fposmod(g.elapsed*14.,13.)
	var last=null
	var cam:Camera3D=g.cam
	for spot in trail:
		if spot.normalized().dot(cam.position)<=w.R-.1 or cam.is_position_behind(spot):
			last=null
			continue
		var point=cam.unproject_position(spot)
		if last!=null:
			var length0=last.distance_to(point)
			if length0>.05 and length0<view.size.length()*2.:
				var dir=last.direction_to(point)
				while phase<length0:
					var dash=last+dir*phase
					var end=dash+dir*5.
					if view.has_point(dash) and view.has_point(end):
						strokes.append(dash)
						strokes.append(end)
					phase+=13.
				phase-=length0
		last=point
	if !strokes.is_empty():
		h.brush.draw_multiline(strokes,Color("112e3ab0"),3.25,true)
		h.brush.draw_multiline(strokes,Color("95ffeacb"),1.46,true)

func pennant(h,foot,k):
	var ink=Color("281432")
	var brass=Color("f7bb45")
	var silk=Color("fff1aa")
	var sky=Color("ff9060") if blocked else Color("69eeff")
	var shade=Color("9e2544") if blocked else Color("1748ab")
	var mast=foot-Vector2(0,32)*k
	var edge=PackedVector2Array()
	var cloth=PackedColorArray()
	# The leading seam stays fixed to the shaft. The two tails lag it
	# by a fraction of a wave and shade as the fabric folds over itself.
	var t=g.elapsed*3.6
	for i in range(9):
		var x=float(i)/8.
		var wave=sin(x*5.2-t)
		edge.append(mast+Vector2(x*23.,2.+x*wave*2.35)*k)
		cloth.append(sky.lerp(shade,.21+.17*wave))
	edge.append(mast+Vector2(17.,8.5+sin(4.4-t)*1.8)*k)
	cloth.append(shade)
	for i in range(8,-1,-1):
		var x=float(i)/8.
		var wave=sin(x*5.2-t-.31)
		edge.append(mast+Vector2(x*23.,15.4+x*wave*2.2)*k)
		cloth.append(shade.lerp(sky,.16-.105*wave))
	h.brush.draw_line(foot,mast,ink,4.7*k,true)
	h.brush.draw_line(foot,mast,brass,2.1*k,true)
	h.brush.draw_polygon(edge,cloth)
	edge.append(edge[0])
	h.brush.draw_polyline(edge,ink,3.8*k,true)
	h.brush.draw_polyline(edge,brass,1.8*k,true)
	var star=mast+Vector2(8.7,8.5+.7*sin(1.9-t))*k
	h.pip(star,1.32*k,ink)
	h.pip(star,1.02*k,silk)
	h.brush.draw_circle(mast,3.5*k,ink,true,-1.,true)
	h.brush.draw_circle(mast,2.25*k,brass,true,-1.,true)
	h.brush.draw_circle(mast-Vector2(.5,.8)*k,.99*k,silk,true,-1.,true)
	h.brush.draw_circle(foot,3.7*k,ink,true,-1.,true)
	h.brush.draw_circle(foot,2.15*k,sky,true,-1.,true)

func draw(h):
	if g.state!="play" or g.photo or g.armed!="" or g.front:return
	var site=current()
	if !site:return
	var view=Rect2(Vector2(h.RAIL_WIDTH+3.,4.),h.size-Vector2(h.RAIL_WIDTH+8.,41.))
	if !g.expedition and g.visible_at(site.p):
		var outline=PackedVector2Array()
		for i in 41:
			var v=g.position2(site.p+Vector2.from_angle(i*TAU/40.)*(site.r+.27),.06)
			if !view.has_point(v):
				outline.clear()
				break
			outline.append(v)
		if !outline.is_empty():
			h.brush.draw_polyline(outline,Color("3023337f"),2.9,true)
			h.brush.draw_polyline(outline,Color("ffe193d1"),1.26,true)
	if !points.has(site.id):return
	var goal=points[site.id]
	refresh(site,goal)
	if !blocked:route(h,view)
	if !g.visible_at(goal):return
	var foot=g.position2(goal,.103)
	var k=clampf(1.25-g.distance*.009,.74,1.16)
	if view.has_point(foot) and view.has_point(foot+Vector2(26.,-36.)*k):
		pennant(h,foot,k)

func chart(h):
	if g.state!="play" or g.photo or g.armed!="" or g.front:return
	var site=current()
	if !site or !points.has(site.id):return
	var at=h.mapbox.get_center()+points[site.id]/Vector2(120.,88.)*h.mapbox.size
	var frame=h.mapbox.grow(-5.)
	at=at.clamp(frame.position,frame.end)
	h.brush.draw_circle(at,4.55,h.SHADE,true,-1.,true)
	h.brush.draw_circle(at,3.36,h.RED if blocked else h.JADE,true,-1.,true)
	h.pip(at,.52,h.PALE)
