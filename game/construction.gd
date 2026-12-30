extends RefCounted

# Twin Gates civilian carpenters. Their posts, motion and work clock are
# ordinary fixed-step lodge data. They are never added to military orders,
# housing, gate capture or the combat roster.
# Contact at frame 20 on the .492 s maul stroke after the hip and
# spine correction. Use the actual socket for visible splinters.
const GEAR_TIP=Vector3(-.150462,.274515,.321137)
const STRIKE=Vector3(.66,-.213,0)
const CONTACT=20
const CYCLE=49
const JOIN=22
const BED=4
const RETRY=28
const GAP=1.045*.91
const BUILD_TIME=36.
const QUICK=8.6       # in test mode, with carpenters or without
const OFFSET=[-.16,-.25,.19,.28]
const STEPS=["wait","out","work","back","fade","gone"]
var g
var w
var gear
var views={}
var retiring=[]
var previous=Vector2.INF
var version=-1
var old_sites=-1
var old_lodges=-1
var advice=""
var side=0 # twin_crew.gd builds for the other hearth with the same people

func _init(game,team_side:int=0):
	g=game
	w=g.world
	gear=g.craft
	side=team_side

func hearth()->Vector2:
	return g.RED if side else g.BASE

func rows()->Array:
	return g.team_lodges[side] if g.get("team_lodges") else g.lodges

func door_open()->bool:
	return true

static func point(p):
	return p is Vector2 and p.is_finite() and absf(p.x)<=128.1 and absf(p.y)<=64.1

static func valid_crew(lodge):
	if !lodge.has("crew"):return true
	var c=lodge.crew
	if !(c is Dictionary):return false
	for k in ["site","age","done","idle","phase","sill"]:
		if !(c.get(k) is int):return false
	if c.site<1 or c.site>10000000 or c.age<0 or c.age>10000000 or c.done< -1 or c.done>10000000:return false
	if c.sill<0 or c.sill>14:return false
	if c.idle<0 or c.idle>10000000 or c.phase<0 or c.phase>3:return false
	if (c.done<0)!=(lodge.time>.0):return false
	if !(c.get("instant") is bool) or !(c.get("hands") is Array) or c.hands.size()>2:return false
	for j in c.hands.size():
		var h=c.hands[j]
		if !(h is Dictionary) or h.get("state","") not in STEPS:return false
		for k in ["id","age","swing","index","rev","hits","delay","appear","load_ticks"]:
			if !(h.get(k) is int):return false
		if h.id!=50000+2*c.site+j or h.age<0 or h.age>10000000 or h.rev< -1:return false
		if h.swing<0 or h.swing>62 or h.hits<0 or h.hits>1000000 or h.delay<0 or h.delay>40:return false
		if h.appear<0 or h.appear>48 or h.load_ticks<0 or h.load_ticks>11:return false
		for k in ["p","foot","peg","home"]:
			if !point(h.get(k)):return false
		if absf(h.peg.x)!=1. or absf(h.peg.y)!=1.:return false
		for k in ["clip","before"]:
			if h.get(k,"") not in ["idle","Running","hew"]:return false
		if !(h.get("blend") is int) or h.blend<0 or h.blend>6:return false
		for k in ["walk","yaw","cursor","earlier"]:
			if !(h.get(k) is float) or !is_finite(h[k]) or absf(h[k])>1000000.:return false
		if !(h.get("route") is PackedVector2Array) or h.route.size()>8192 or h.index<0 or h.index>h.route.size():return false
		for q in h.route:
			if !point(q):return false
	return true

func angle(p):
	return PI*.5-(hearth()-p).angle()

func dry(p):
	return w.passable(p) and w.altitude(p)>=.13

# Do not route a carpenter over a shoreline between two cell centres.
# Preserve the grid's cardinal corner rule through diagonal turns.
func walk_path(a:Vector2,b:Vector2)->PackedVector2Array:
	var route=PackedVector2Array()
	if !dry(a) or !dry(b):return route
	var origin=Vector2i((a*2.).round())
	var target=Vector2i((b*2.).round())
	var stable=w.edits.is_empty() and !w.probing
	if stable and w.routes.blocked(origin,target):return route
	var ids=w.nav.get_id_path(origin,target)
	if ids.is_empty():
		# This cache reads the permanent shore bitmap only. The preview
		# footprint can remove a path but can never create one.
		if stable:w.routes.remember(origin)
		return route
	var grid=Vector2(origin)*.5
	if grid.distance_squared_to(a)>.0025:route.append(grid)
	for j in range(1,ids.size()):
		if j+1<ids.size() and ids[j]-ids[j-1]==ids[j+1]-ids[j]:continue
		route.append(Vector2(ids[j])*.5)
	if route.is_empty() or route[-1]!=b:route.append(b)
	var p=a
	for q in route:
		var n=maxi(1,ceili(p.distance_to(q)*5.))
		for j in n:
			if !dry(p.lerp(q,(j+1.)/n)):return PackedVector2Array()
		p=q
	return route

func obstacles(p):
	var near=[]
	for obj in w.props:
		if obj.p.distance_squared_to(p)>5.29 or obj.get("cleared",false):continue
		if obj.kind==w.trees or obj.kind==w.oak or obj.kind==w.rocks:near.append([obj.p,.32])
	for obj in g.climate.woods:
		if obj.p.distance_squared_to(p)>6.25 or obj.get("cleared",false):continue
		near.append([obj.p,.69 if obj.kind=="stockade" else .28])
	for obj in g.climate.lamps:
		if obj.get("height",2.)<.2 and obj.p.distance_squared_to(p)<6.25:near.append([obj.p,.33])
	return near

func peg_at(p,side):
	var span=gear.frame_size("lodge")
	return w.spot(p)+w.frame(p).rotated(w.up(p),angle(p))*Vector3(span.x*side.x,.0,span.z*side.y)

func stations(p):
	var ports=[]
	var basis=w.frame(p).rotated(w.up(p),angle(p))
	var near=obstacles(p)
	for side in [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
		var peg=peg_at(p,side)
		var heading=peg-w.spot(p)
		var best=null
		var cost=INF
		for turn in [.0,.48,-.48,.81,-.81]:
			var foot=w.coords(peg+heading.normalized().rotated(basis.y,turn)*.415)
			if !dry(foot):continue
			var reach=basis.y.dot(w.spot(foot,.012+GEAR_TIP.y)-peg)
			if reach<-.47 or reach>.51:continue
			var clear=true
			for ob in near:
				if foot.distance_squared_to(ob[0])<ob[1]*ob[1]:
					clear=false
					break
			if !clear:continue
			var key=absf(turn)+.83*absf(reach-.29)
			if key<cost:
				cost=key
				best={"foot":foot,"peg":side,"range":foot.distance_squared_to(hearth()),"order":ports.size()}
		if best:ports.append(best)
	ports.sort_custom(func(a,b):return a.range<b.range or (a.range==b.range and a.order<b.order))
	return ports

func doors(p):
	var choices=[]
	var homes=[[hearth(),1.61]] if door_open() else []
	for l in rows():
		if l.time<=.0 and l.p!=p:homes.append([l.p,1.28])
	for house in homes:
		var heading=house[0].angle_to_point(p)
		var added=0
		for turn in [.0,-.47,.47,-.94,.94,-1.42,1.42,PI]:
			var from=house[0]+Vector2.from_angle(heading+turn)*house[1]
			if !dry(from) or from.distance_squared_to(p)<2.57:continue
			choices.append(from)
			added+=1
			if added==2:break
		if choices.size()>=8:break
	return choices

func pair_hands(p):
	var sites=stations(p)
	if sites.is_empty():return []
	var exits=doors(p)
	var picks=[]
	for site in sites:
		if !picks.is_empty() and picks[0].foot.distance_squared_to(site.foot)<.8:continue
		for i in exits.size():
			var base=exits[i^1] if !picks.is_empty() and (i^1)<exits.size() else exits[i]
			var route=walk_path(base,site.foot)
			if route.is_empty():continue
			picks.append({"home":base,"route":route,"foot":site.foot,"peg":site.peg})
			break
		if picks.size()==2:break
	return picks

# Simulate the future lodge footprint synchronously. Only raw grid paths
# are read while these cells are hidden. The passability tags, weights and
# map revision are unchanged before any real command can run.
func plan(p):
	var center=Vector2i((p*2.).round())
	var marked=[]
	for y in range(-2,3):
		for x in range(-2,3):
			var cell=center+Vector2i(x,y)
			if w.nav.is_in_boundsv(cell) and Vector2(cell).distance_to(p*2.)<GAP*2. and !w.nav.is_point_solid(cell):
				marked.append(cell)
				w.nav.set_point_solid(cell,true)
	var result=pair_hands(p)
	for cell in marked:w.nav.set_point_solid(cell,false)
	return result

func preview(p):
	var list=rows()
	for l in list:
		if !l.has("crew"):continue
		for h in l.crew.hands:
			if h.state!="gone" and (h.p.distance_squared_to(p)<1.51 or h.foot.distance_squared_to(p)<1.51):
				return "Leave room around the carpenters."
	if p!=previous or version!=w.revision or old_sites!=w.occupied.size() or old_lodges!=list.size():
		previous=p
		version=w.revision
		old_sites=w.occupied.size()
		old_lodges=list.size()
		advice="Choose a site the carpenters can reach on foot." if plan(p).is_empty() else ""
	return advice

func status(l):
	if !l.has("crew") or l.time<=.0:return ""
	if l.crew.idle>40 and !l.crew.instant:return "Path blocked"
	if l.crew.instant:return ["Laying sills","Raising posts","Fitting braces","Tying rafters"][l.crew.phase]
	for h in l.crew.hands:
		if h.state=="work" and h.hits>0:
			return ["Laying sills","Raising posts","Fitting braces","Tying rafters"][l.crew.phase]
	return "Carpenters on the way"

# The imported body, hand socket and authored swing are shared with the
# Long Tide crew. Only equipment, meshes and the skeleton live in a view.
func make_hand():
	var node=Node3D.new()
	g.board.add_child(node)
	var model=g.asset("guardrun")
	node.add_child(model)
	model.scale=Vector3.ONE*.299
	var body=model.find_children("*","MeshInstance3D")[0]
	g.skin(body,"guard",side)
	var player=model.get_node("AnimationPlayer")
	var lib=player.get_animation_library("")
	if !lib.has_animation("idle"):lib.add_animation("idle",g.clips.guard.get_animation("idle"))
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.speed_scale=1.
	var actor={"team":side,"role":"hand","hero":false,"node":node,"anim":player,"model":model,"body":body}
	gear.equip(actor,true)
	actor.grip.mesh=gear.meshes.mallet
	actor.rig=model.find_children("*","Skeleton3D")[0]
	actor.meshes=node.find_children("*","MeshInstance3D",true,false)
	actor.opacity=-1.
	actor.burden=-1.
	return actor

func phase(h):
	var label="idle"
	var cursor=1.98+.11*sin(.057*h.age)
	if h.state in ["out","back"]:
		label="Running"
		cursor=h.walk*.527
	elif h.state=="work" and h.swing>0:
		label="hew"
		cursor=minf(.867,.0246*h.swing)
	if h.clip!=label:
		h.before=h.clip
		h.earlier=h.cursor
		h.clip=label
		h.blend=0
	else:h.blend=mini(6,h.blend+1)
	h.cursor=cursor

func sample(actor,label,cursor):
	# Idle clips may omit rest channels written by the previous stride.
	# Start each independent sample from the imported rest pose, including
	# both endpoints of a blend. A fresh worker has no earlier stride.
	actor.rig.reset_bone_poses()
	var player=actor.anim
	var length=player.get_animation(label).length
	var t=fposmod(cursor,length) if label=="Running" else minf(cursor,length-.00001)
	if player.current_animation!=label:player.play(label,.0)
	player.seek(t,true)

func pose(actor,h):
	var rig=actor.rig
	if h.blend<6:
		# Explicit six-tick crossfade. A save between running and the
		# first strike reconstructs both clips at precisely these times.
		sample(actor,h.before,h.earlier)
		var frames=[]
		for j in rig.get_bone_count():
			frames.append([rig.get_bone_pose_position(j),rig.get_bone_pose_rotation(j),rig.get_bone_pose_scale(j)])
		sample(actor,h.clip,h.cursor)
		var amount=smoothstep(.0,6.,h.blend)
		for j in frames.size():
			rig.set_bone_pose_position(j,frames[j][0].lerp(rig.get_bone_pose_position(j),amount))
			rig.set_bone_pose_rotation(j,frames[j][1].slerp(rig.get_bone_pose_rotation(j),amount).normalized())
			rig.set_bone_pose_scale(j,frames[j][2].lerp(rig.get_bone_pose_scale(j),amount))
	else:sample(actor,h.clip,h.cursor)
	rig.force_update_all_bone_transforms()
	# Bond sockets before contact sampling, including on an accelerated fixed tick.
	for holder in [actor.grip.get_parent(),actor.pack.get_parent()]:
		holder.transform=rig.get_bone_global_pose(holder.bone_idx)

func fade_hand(actor,gain,load0):
	if gain==actor.opacity and load0==actor.burden:return
	actor.opacity=gain
	actor.burden=load0
	actor.node.visible=gain>.0001
	actor.pack.visible=load0>.0001
	for part in actor.meshes:
		part.transparency=clampf(1.-gain*(load0 if part==actor.pack else 1.),.0,1.)

func show_hand(h,actor):
	actor.node.transform=Transform3D(w.frame(h.p).rotated(w.up(h.p),h.yaw),w.spot(h.p,.012))
	fade_hand(actor,smoothstep(.0,48.,h.appear),smoothstep(.0,11.,h.load_ticks))
	pose(actor,h)

func make_view(l):
	var site=l.crew.site
	var root=Node3D.new()
	l.node.add_child(root)
	root.name="Joinery"
	root.scale=Vector3.ONE/1.045
	var v={"root":root,"node":l.node,"shell":l.node.get_child(0),"frame":gear.frame(root,"lodge",1.,side),"hands":[],"shown":[-1.,-1.,-1.,-1.,-1.]}
	v.survey=gear.survey(root,w)
	v.shown.append(-1.)
	views[site]=v
	for h in l.crew.hands:
		var actor=make_hand()
		v.hands.append(actor)
		show_hand(h,actor)
	assemble(l,v)

func panel(v,mesh,i,gain):
	if v.shown[i]==gain:return
	v.shown[i]=gain
	mesh.visible=gain>.0001
	if i<4:
		mesh.position.y=OFFSET[i]*(1.-gain)
		mesh.rotation.y=(.036 if i%2 else -.033)*(1.-gain)
	if g.sight:g.sight.panel(v.node,mesh,1.-gain)
	else:mesh.transparency=1.-gain

func assemble(l,v):
	var c=l.crew
	var ratio=1.-clampf(l.time/BUILD_TIME,.0,1.)
	var finish=clampf(float(c.done)/JOIN,.0,1.)
	var stakes=smoothstep(.0,10.,c.age)*(1.-smoothstep(4.,14.,c.sill))
	panel(v,v.survey,5,stakes)
	for i in 4:
		var gain=smoothstep(.0,14.,c.sill) if i==0 else smoothstep(.25*i-.029,.25*i+.029,ratio)
		var lag=(3-i)*.063
		gain*=1.-smoothstep(.052+lag,.8+lag,finish)
		panel(v,v.frame[i],i,gain)
	panel(v,v.shell,4,smoothstep(.0,.88,finish))
	preload("res://interiors.gd").empty(g,l.node,finish<.6,finish>.0 or c.instant or c.sill>3)

func restore():
	for l in rows():
		if !l.has("crew"):
			if l.time<=.0:continue
			# Earlier builds saved only a timer. Keep all paid progress
			# and dispatch the carpenters from a real occupied doorway.
			begin(l,pair_hands(l.p),false)
		else:make_view(l)

func begin(l,plan0,instant):
	var record=g.outposts.post(l.p,side)
	var site=record.id
	var c={"site":site,"age":0,"done":-1,"idle":0,"sill":14 if l.time<BUILD_TIME-.001 else 0,"phase":clampi(floori(4.*(1.-l.time/BUILD_TIME)),0,3),"hands":[],"instant":instant}
	if l.time<BUILD_TIME-.001:c.age=14
	l.crew=c
	for pick in plan0:c.hands.append(make_ticket(c,pick,c.hands.size()))
	make_view(l)

func make_ticket(c,pick,i):
	var turn=PI*.5-(pick.route[0]-pick.home).angle()
	return {"id":50000+2*c.site+i,"home":pick.home,"foot":pick.foot,"peg":pick.peg,"p":pick.home,"yaw":turn,"route":pick.route,"index":0,"rev":w.revision,
		"state":"wait","age":0,"delay":1+14*i,"swing":0,"hits":0,"walk":.0,"appear":0,"load_ticks":11,"clip":"idle","cursor":1.98,"before":"idle","earlier":1.98,"blend":6}

func place(p,duration,instant):
	if !w.build_ground(p,"lodge"):
		g.reject("Find flatter ground.")
		return false
	var plans=plan(p)
	if plans.is_empty() and !instant:
		g.reject("Choose a site the carpenters can reach on foot.")
		return false
	var node=g.building("house",p,1.045,side,angle(p))
	var l={"p":p,"node":node,"time":float(duration)}
	rows().append(l)
	w.revision+=1
	begin(l,plans,instant)
	previous=Vector2.INF
	if !g.mp_active or side==g.local_team:
		g.mixbus.fx("click",.33)
		g.inform("Lodge   /   Quick build, with carpenters or without" if instant else "Carpenters on the way.   /   36 seconds of work.")
	return true

func enter(h,mode):
	h.state=mode
	h.age=0
	h.swing=0

func guide(h,back):
	h.rev=w.revision
	h.index=0
	h.route=walk_path(h.p,h.home if back else h.foot)
	if h.route.is_empty():
		# Terrain can be unmade while a crew is travelling. Walk back
		# from the last safe step if possible. No order crosses water.
		if back:enter(h,"fade")
		else:guide(h,true)
		return
	if back and h.state!="back":enter(h,"back")

func arrive(h):
	enter(h,"fade" if h.state=="back" else "work")

func walk(h,dt):
	if h.rev!=w.revision:guide(h,h.state=="back")
	if h.state not in ["out","back"]:return
	while h.index<h.route.size() and h.p==h.route[h.index]:h.index+=1
	if h.index>=h.route.size():
		arrive(h)
		return
	var q=h.route[h.index]
	var target=PI*.5-(q-h.p).angle()
	h.yaw=rotate_toward(h.yaw,target,dt*11.)
	var speed=1.39*clampf(cos(h.yaw-target),.0,1.)
	if speed<.02:return
	var p=h.p.move_toward(q,speed*dt)
	if !dry(p):
		guide(h,h.state=="back")
		return
	var last=floori(h.walk/.49)
	h.walk+=p.distance_to(h.p)
	h.p=p
	if last!=floori(h.walk/.49):
		var cue="walk"
		if g.mixbus.snowbank>.38:cue="trudge"
		elif w.altitude(p)<.187 or g.climate.state.w>.62:cue="paddle"
		g.mixbus.spot(cue,p,.13,.35,h.id)
	if p==q:
		h.index+=1
		if h.index==h.route.size():arrive(h)

func hammer(l,h,dt):
	if l.crew.done>=0 and h.swing>=34:
		guide(h,true)
		return
	var peg=peg_at(l.p,h.peg)
	var base=w.spot(h.p)
	var reach=w.up(l.p).dot(base-peg)+GEAR_TIP.y+.012
	if !dry(h.p) or reach<-.47 or reach>.51:
		guide(h,true)
		return
	var d=w.frame(h.p).transposed()*(peg-base)
	var heading=atan2(d.x,d.z)-atan2(GEAR_TIP.x,GEAR_TIP.z)
	h.yaw=rotate_toward(h.yaw,heading,dt*9.5)
	if h.age<=6 or absf(angle_difference(h.yaw,heading))>.095:return
	h.swing+=1
	if h.swing>CYCLE+2*(h.id%5):h.swing=1
	if h.swing!=CONTACT:return
	h.hits+=1
	g.mixbus.work_hit(h.p,h.id,"hammer")

func impact(l,h,a):
	var edge=a.grip.to_global(STRIKE)
	a.contact=edge
	var point=w.coords(edge)
	var height=clampf(edge.length()-w.R-w.altitude(point),.04,.68)
	g.contact(point,"timber",l.p.direction_to(h.p),.36,height)

func tick_hand(l,h,dt):
	h.age+=1
	match h.state:
		"wait":
			if l.crew.done>=0:enter(h,"gone")
			elif h.age>=h.delay:enter(h,"out")
		"out","back":
			if l.crew.done>=0 and h.state=="out":guide(h,true)
			if h.state in ["out","back"]:walk(h,dt)
		"work":hammer(l,h,dt)
		"fade":
			if h.age>=16:enter(h,"gone")
	# Continue the entrance fade even when a bridge changes the route
	# during the first steps. Unload the timber at a real post.
	if h.state in ["wait","gone"]:h.appear=0
	elif h.state=="fade":h.appear=maxi(0,h.appear-3)
	else:h.appear=mini(48,h.appear+4)
	if h.state not in ["wait","out"]:h.load_ticks=maxi(0,h.load_ticks-1)
	phase(h)

func construct(l,dt):
	var c=l.crew
	l.time=maxf(.0,l.time-dt*(BUILD_TIME/QUICK if c.instant else 1.))
	var stage=clampi(floori(4.*(1.-l.time/BUILD_TIME)),0,3)
	if stage>c.phase:
		c.phase=stage
		g.mixbus.work_hit(l.p,c.site,"lift" if stage==3 else "beam")
	if l.time>.00001:return
	l.time=.0
	c.done=0
	g.mixbus.work_hit(l.p,c.site,"finish")
	complete(l)

func complete(_l):
	if g.mp_active:g.team_limit[side]+=BED
	else:g.limit+=BED
	if side==(g.local_team if g.mp_active else 0):
		g.mixbus.say("camp")
		g.inform("Lodge complete   /   Four new beds")
	previous=Vector2.INF

func retry(l,v):
	var c=l.crew
	c.idle+=1
	if c.idle%RETRY==0 and w.edits.is_empty():
		var pair=pair_hands(l.p)
		if !pair.is_empty():
			for a in v.hands:a.node.queue_free()
			v.hands.clear()
			c.hands.clear()
			for pick in pair:
				var h=make_ticket(c,pick,c.hands.size())
				var actor=make_hand()
				c.hands.append(h)
				v.hands.append(actor)
				show_hand(h,actor)
			c.idle=0
			return true
	if c.idle<320 or (!w.edits.is_empty() and c.idle<480):return true
	# A broken path cannot trap a paid, unfinishable house forever.
	give_up(l)
	return false

func give_up(l):
	var cur_mana:float=g.get_mana(side)
	var refund=mini(floori(150.-cur_mana),floori(g.A.ACTIONS.lodge.light*l.time/BUILD_TIME))
	g.set_mana(side,cur_mana+maxi(0,refund))
	g.outposts.break_up(g.outposts.post(l.p,side),Vector2.ZERO,false,"withdrawn")
	if side==(g.local_team if g.mp_active else 0):
		g.inform("No dry route. Lodge cancelled.   /   %d Light returned."%maxi(0,refund),4.3)

func advance(l,dt):
	var c=l.crew
	var v=views[c.site]
	c.age+=1
	if c.done>=0:c.done+=1
	var progress=c.instant
	var arrived=false
	var away=true
	for i in c.hands.size():
		var h=c.hands[i]
		if h.state=="gone":continue
		var earlier=h.hits
		tick_hand(l,h,dt)
		show_hand(h,v.hands[i])
		if h.hits>earlier:impact(l,h,v.hands[i])
		if h.state!="gone":away=false
		if h.state=="work":
			arrived=true
			if h.hits>0:progress=true
	if (arrived or c.instant) and c.sill<14:c.sill+=1
	if c.done<0:
		if progress:construct(l,dt)
		elif away and !retry(l,v):return
	assemble(l,v)
	if c.done<JOIN or !away:return
	for mesh in v.frame:
		if g.sight:g.sight.release_coat(mesh)
	if g.sight:g.sight.release_coat(v.survey)
	v.root.queue_free()
	for a in v.hands:a.node.queue_free()
	views.erase(c.site)
	l.erase("crew")

func demolish(l,silent=false):
	if !l.has("crew"):return
	var c=l.crew
	var v=views.get(c.site)
	if !v:return
	for i in c.hands.size():
		var actor=v.hands[i]
		if silent or actor.opacity<=.001:
			actor.node.queue_free()
			continue
		var h=c.hands[i]
		enter(h,"back")
		retiring.append({"actor":actor,"hand":h,"away":l.p.direction_to(h.p),"alpha":actor.opacity,"pack":actor.burden})
	# The scaffold remains under l.node. Debris takes over that whole
	# assembly at its current opacity and retires it only once.
	views.erase(c.site)
	previous=Vector2.INF

func escape(dt):
	for i in range(retiring.size()-1,-1,-1):
		var x=retiring[i]
		var h=x.hand
		h.age+=1
		var angle0=PI*.5-x.away.angle()
		h.yaw=rotate_toward(h.yaw,angle0,dt*14.)
		var dest=h.p+x.away*dt*1.65*clampf(cos(h.yaw-angle0),.0,1.)
		if dry(dest):
			h.walk+=h.p.distance_to(dest)
			h.p=dest
		phase(h)
		show_hand(h,x.actor)
		fade_hand(x.actor,x.alpha*(1.-smoothstep(6.,26.,h.age)),x.pack)
		if h.age>=26:
			x.actor.node.queue_free()
			retiring.remove_at(i)

func step(dt):
	if !retiring.is_empty():escape(dt)
	if views.is_empty():return
	for l in rows().duplicate():
		if l.has("crew"):advance(l,dt)
