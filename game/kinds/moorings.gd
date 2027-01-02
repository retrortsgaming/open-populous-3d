extends "res://kinds/errands.gd"

# Three crews shut up beside their own boats. Any order, and more than one
# way in: hands at the gate, a Priest who talks the guards home, somebody in
# a red coat, or an Earthquake for the one set in rock. Dead guards are
# missed after a while; talked-round ones are not.
# How a prison works is in prison.gd: a gate with a bar, the door swings in,
# they walk out one by one, the empty ring sinks.
# aux: g<i><j> guards, w<i> work, s<i> sermon, won<i>, open<i>, c<i><j> crew,
# out<i> ticks from open<i> until the last one is out, split<i> an Earthquake
# threw the walls down.
const Shore=preload("res://m08_shore.gd")
const Prison=preload("res://prison.gd")
const Ring=preload("res://prison_ring.gd")
const Gate=preload("res://prison_gate.gd")
# Metres from the middle: the stakes, where feet stay out, the closed cells.
const R=1.66
const WALL=1.96
const PLOT=1.9
const NEAR=3.6
const WORK=[8*HZ,8*HZ,26*HZ]
const SERMON=6*HZ
const ALARM=10*HZ
const BAND=6
# The stakes are as high as ever, but those towards the opening view are driven
# in SUNK deeper, or they would hide the crew.
const SUNK=.42
const Soil=preload("res://foot_soil.gd")
const Lanterns=preload("res://sky_lanterns.gd")
var cages=[]

func pen(i):
	var it=Prison.pen(w,Shore.CELLS[i],Shore.FACES[i],R,WALL,PLOT)
	it.more=[[POST,.34]]
	# The crew leaves for its boats.
	it.side=1. if Prison.local(it,Shore.DOCKS[i]).x>=.0 else -1.
	it.span=RUIN
	return it
# What an Earthquake leaves standing, from the lamp to the right post of the
# gate, and for how many ticks after the last one is out: it stands, it fades.
const RUIN=[Vector2(-1.35,1.25),Vector2(.36,1.66),.44]
const RUIN_STAND=80
const RUIN_FADE=128
# Only where it is drawn: a loaded story shows no ruin.
var ruins={}
func ruined(i):return ruins.has(i) and s().clock<aux("open%d"%i)+aux("out%d"%i)+RUIN_STAND+RUIN_FADE

func enter():
	for i in 3:
		# They stand on both sides of the gate and leave the way to it open.
		var ids=[]
		for j in 2:
			var at=w.nearest(Prison.at(pen(i),1.05*(1-2*j),WALL+.5),4)
			if at!=null:ids.append_array(v.front.raid(at,at,1))
		s().foes.append_array(ids)
		for j in ids.size():s().aux["g%d%d"%[i,j]]=ids[j]
	if g.mana<33.:g.mana=33.

# Ticks after open<i> at which the ring is gone from the ground.
func gone_at(i):return aux("open%d"%i)+(0 if aux("split%d"%i)>0 else aux("out%d"%i)+Prison.STAND+Prison.SINK)
# A crew that was freed before there were gates left no ring behind.
func standing(i):return closed(i) or (aux("out%d"%i)>0 and s().clock<gone_at(i))

func wake():
	for i in 3:
		for pair in w.occupied.duplicate():
			if pair[0]==Shore.OLD_CELLS[i] and is_equal_approx(pair[1],1.3):w.unblock(pair[0])
		if standing(i):Prison.shut(w,pen(i))

func close():
	# Only a beat that is over for good leaves this scene; the cells are open.
	super.close()
	for i in cages.size():
		# What was just fading goes on fading by itself.
		if cages[i]!=null and cages[i].has("lying") and is_instance_valid(cages[i].root):
			var o=cages[i]
			var t=o.root.create_tween()
			t.tween_method(_fade.bind(o.root,o.lying,o.at),clampf(o.get("k",.0),.0,1.),1.,2.)
			t.tween_callback(o.root.queue_free)
	cages.clear()
	for i in 3:
		Prison.clear(w,pen(i))
		_ruin_gone(i)

func closed(i):return !s().aux.has("open%d"%i)
func index_of(id):return names().find(id)
func spot(id):return Shore.CELLS[index_of(id)]

func guards(i):
	var found=[]
	for j in 2:
		var u=g.by_id(aux("g%d%d"%[i,j]))
		if u and u.team==1 and u.hp>.0:found.append(u)
	return found

# Someone they will listen to: no weapon near, only a voice.
func preached(i,gs):
	var p=Shore.CELLS[i]
	var priest=false
	for u in near(p,8.):
		if u.role=="mender":priest=priest or u.p.distance_to(p)<6.5
		elif u.role not in ["hand","turncoat"]:return false
	return priest and gs.all(func(u):return u.hp>u.max*.7)

func still(u,ticks):
	if u.delay>.0 or u.foe:g.combat.stop_attack(u)
	g.combat.unpin(u)
	u.panic=ticks

func _ruin_gone(i):
	if !ruins.has(i):return
	ruins.erase(i)
	for p in Prison.ruin_plots(pen(i)):w.unblock(p)

var near_cache=[{},{},{}]
# Where each crew is in its pull, how fast the work goes, and who does it.
var beats=[{},{},{}]
var paces=[0,0,0]
var crews=[[],[],[]]
func step():
	_walk_away()
	for i in 3:
		if standing(i):
			var since=-1 if closed(i) else s().clock-aux("open%d"%i)
			var last=Prison.hold_off(g,pen(i),near_cache[i],since,aux("out%d"%i)+Prison.STAND)
			if last>0:s().aux["out%d"%i]=maxi(aux("out%d"%i),last)
		elif ruined(i):Prison.hold_ruin(g,pen(i),near_cache[i])
		elif ruins.has(i):_ruin_gone(i)
		Prison.lay_off(g,beats[i])
		if !closed(i):_empty(i)
		elif busy[i]:
			Prison.beat(beats[i],(WORK[i]-aux("w%d"%i))*4./paces[i]-s().clock%4)
			Prison.labour(g,pen(i),crews[i],beats[i])
			if beats[i].hit:g.mixbus.spot("cell_work",Prison.at(pen(i),.0,R),.34,.5,7600+i)
	if s().clock%4:return
	var a=s().aux
	for i in 3:
		if !closed(i):
			Shore.hurry(v,"c%d"%i,4,Shore.DOCKS[i],a["open%d"%i]+aux("out%d"%i))
			continue
		var p=Shore.CELLS[i]
		var id=names()[i]
		var gs=guards(i)
		if near(p,6.).size()>0 and !a.has("met_"+id):
			a["met_"+id]=s().clock
			fire(id,"arrive")
		if !gs.is_empty() and preached(i,gs):
			for u in gs:
				u.route=PackedVector2Array()
				u.index=0
				still(u,12)
			a["s%d"%i]=aux("s%d"%i)+4
			if a["s%d"%i]==4:g.inform("They're listening to him. Keep everyone else back.",3.)
			if a["s%d"%i]>=SERMON:
				a["won%d"%i]=s().clock
				for u in gs:
					v.front._row().orders.erase(u.id)
					u.panic=0
					g.order(u,w.nearest(g.RED,8))
				g.inform("The guards have gone home. They left the gate open.",3.5)
				_open(i)
			continue
		var pace=0
		var hands=_hands(i)
		if hands.any(func(u):return u.role=="turncoat"):pace=8
		elif watchers(i)==0 and hands.size()>=Prison.NEED:pace=4
		busy[i]=pace>0
		paces[i]=pace
		crews[i]=hands
		if pace:
			a["w%d"%i]=aux("w%d"%i)+pace
			if a["w%d"%i]>=WORK[i]:_open(i)
	if aux("alarm_at")>0 and s().clock>=aux("alarm_at") and aux("alarmed")==0:
		a.alarmed=s().clock
		if s().sub.size()<3:_alarm()

# Enemies near the gate. Whoever is shut up in there themselves guards nothing.
func watchers(i):
	var n=0
	for u in g.units:
		if u.team and u.hp>.0 and !u.trance and !u.ragdoll and u.p.distance_squared_to(Shore.CELLS[i])<24.01 and Prison.local(pen(i),u.p).length()>R:n+=1
	return n

var busy=[false,false,false]
# Who stands at the gate and is not on the way anywhere. Others who rest close
# to the ring walk up to it: three of ours, or the one in the red coat.
func _hands(i):
	var door=pen(i)
	var crew=[]
	var idlers=[]
	for u in near(Shore.CELLS[i],NEAR):
		if !Prison.free_hand(u) or !Prison.idle(u):continue
		if Prison.at_gate(door,u):crew.append(u)
		elif !u.kneel and !u.transport:idlers.append(u)
	var spy=idlers.filter(func(u):return u.role=="turncoat")
	if (s().clock+i*8)%20<4:
		if !spy.is_empty() and !crew.any(func(u):return u.role=="turncoat"):Prison.lead(g,door,spy.slice(0,1),0,1)
		elif crew.size()<Prison.NEED and watchers(i)==0:Prison.lead(g,door,idlers,crew.size(),Prison.NEED)
	return crew

# A prison under p that is still shut, or -1.
func prison_at(p):
	for i in 3:
		if closed(i) and Prison.local(pen(i),p).length()<WALL+.3:return i
	return -1

# An order to a prison is an order to its gate.
func send(p):
	var i=prison_at(p)
	if i<0:return false
	var door=pen(i)
	var step=Prison.doorstep(w,door)
	var people=g.chosen.filter(func(u):return !u.team and !u.ship and !u.garrison and u.hp>.0 and u.role!="echo" and !v.is_guest(u) and w.reachable(u.p,step))
	for u in people:
		g.waypoints.cancel(u)
		g.combat.unpin(u)
		if g.fleet:g.fleet.release(u)
		if g.village and u.role=="hand":
			g.village.clear_job(u)
			u.auto_work=false
		if u.has("front") and v.get("front"):v.front.player_order(u)
	if people.is_empty() or !Prison.gather(g,door,people):return false
	g.clickmark=step
	g.marking=1.25
	g.mixbus.say("move")
	g.mixbus.pick("move")
	g.inform("To the prison gate   /   Three people break the lock in %d seconds"%(WORK[i]/HZ),3.2)
	return true

# The bar is down: the door swings, they come out, the empty ring sinks.
func _empty(i):
	if aux("out%d"%i)==0:return
	var t=s().clock-aux("open%d"%i)
	var end=aux("out%d"%i)
	if t>end+Prison.STAND+Prison.SINK:return
	var door=pen(i)
	Prison.step_back(g,door,t)
	if t==Prison.SWING[0]:g.mixbus.spot("door_open",Prison.at(door,.0,R),.55,.4,7640+i)
	if t<end and t>=24 and t%8==0:Prison.make_way(g,door)
	if aux("split%d"%i)>0:return
	if t==end+Prison.STAND:g.mixbus.spot("collapse",door.c,.34,.4,7680+i,"sx_framefall")
	if t==end+Prison.STAND+Prison.SINK:Prison.clear(w,door)

# Talked round, they walk past us with their eyes on the road.
func _walk_away():
	for i in 3:
		var since=aux("won%d"%i)
		if since==0 or s().clock-since>24*HZ or s().clock%8:continue
		for u in guards(i):
			if u.p.distance_to(g.RED)>5.:still(u,40)

func _alarm():
	v.tale.event("alarm")
	var p=Shore.CELLS[aux("alarm_cell")]
	var from=v._approach(p,1)
	s().foes.append_array(v.front.raid(from,p,maxi(3,roundi(BAND*v.tale.raid_scale()))))
	s().wave+=1
	g.mixbus.spot("horn",p,.36,9.,861)
	v.trace(["alarm",p])

func _open(i,split=false):
	var p=Shore.CELLS[i]
	var a=s().aux
	var id=names()[i]
	var killed=a.has("g%d0"%i) and guards(i).size()<2 and !a.has("won%d"%i)
	a["open%d"%i]=s().clock
	busy[i]=false
	var door=pen(i)
	var lock=Prison.at(door,.36,R)
	s().sub.append(id)
	s().count=s().sub.size()
	g.fx.burst(lock,g.GOLD,.9,12,.6)
	g.shake.hit("crack",lock,.45)
	g.mixbus.spot("ropes",lock,.6,.2)
	g.mixbus.spot("hut",lock,.5,.2,7620+i)
	g.mixbus.spot("capture",p,.4,.4)
	# When the rock splits, the walls lie down before anybody walks.
	if split:
		a["split%d"%i]=1
		g.mixbus.spot("collapse",p,.6,.2)
		Prison.clear(w,door)
		ruins[i]=true
		for q in Prison.ruin_plots(door):w.block(q,.45)
	Prison.let_go(g,door)
	# The four who were locked in, from where they stood, the nearest first. One
	# of them would rather have a bow than an oar.
	var out=Prison.SWING[1]
	var row=inmates(i)
	var bow=false
	for j in 4:
		var u=null
		if j==3 and g.omens.places()>0:
			u=g.spawn(p,0,false,"slinger")
			bow=u!=null
		if u==null:
			u=v.guest(p,j==2,"",false)
			if u:a["c%d%d"%[i,j]]=u.id
		if u==null:continue
		u.yaw=row[j][1]
		out=maxi(out,Prison.send_out(g,door,u,row[j][0],Prison.FIRST+Prison.GAP*j))
		if j==3 and bow:Prison.spread(g,door,u)
	a["out%d"%i]=out
	if bow:g.inform("The crew is out. One of them wants a bow instead of an oar.",3.5)
	else:g.inform("The gate is open. The crew is on its way to the boats.",3.5)
	if killed and aux("alarm_at")==0 and s().sub.size()<3:
		a.alarm_at=s().clock+ALARM
		a.alarm_cell=i
	v.tale.event("open%d"%s().sub.size())
	fire(id,"done")
	v.trace(["cell",id,s().sub.size(),"killed",killed])

func _splits(i,p):return closed(i) and Shore.CELLS[i].distance_to(p)<4.3
func wants(id,p):
	return Keepout.NEAR if id=="earthquake" and range(3).any(func(i):return _splits(i,p)) else 0

func power(id,p):
	if id!="earthquake":return
	for i in 3:
		if _splits(i,p):
			_open(i,true)
			g.inform("The rock has split and the walls are down. They're coming out.",3.)

func aboard():
	for i in 3:
		for j in 4:
			if aux("c%d%d"%[i,j])>0:return false
	return true

# The story goes on when the last crew sits in its boats and no ring stands.
func done():return s().sub.size()==3 and aboard() and !range(3).any(func(i):return standing(i) or ruined(i))
func working():
	for i in 3:
		if closed(i) and (aux("w%d"%i)>0 or aux("s%d"%i)>0) and near(Shore.CELLS[i],NEAR+3.).size()>0:return true
	return false

func calls():
	var list=[]
	for i in 3:
		if closed(i):list.append({"p":Prison.at(pen(i),.0,R),"h":1.6})
	return list

# Too few of ours over here for a gate, and nobody who can do it another way.
func lacking():
	var id=current()
	return id!=null and v.short_handed(spot(id),Prison.NEED) and !near(spot(id),9.).any(func(u):return u.role in ["turncoat","mender"])

func hint():
	var id=current()
	if id==null:return "They're running for their boats."
	var i=index_of(id)
	var p=spot(id)
	if lacking():return v.more_over()
	if aux("s%d"%i)>0:return "The Priest has their ear. Keep fighters back."
	# One thing at a time: first go there, then the soldiers, then the gate.
	if near(p,9.).is_empty():
		return ("Go to the marked prison. %d %s left to open."%[3-s().sub.size(),"is" if s().sub.size()==2 else "are"])+(" First beat the soldiers at its gate." if watchers(i)>0 else "")
	if watchers(i)>0:return "First beat the soldiers at this gate. It opens only when none of them is left."
	if i==2:return "Keep three people at this gate until it opens. Earthquake opens it at once."
	return "Keep three people at this gate for eight seconds, until it opens."

# Nothing has moved for a while: the one thing to do now stays on the bottom line.
func banner():return hint() if v.tale.help_text()!="" else ""

func progress():
	var i=index_of(current()) if current()!=null else -1
	if i>=0 and aux("w%d"%i)>0:return "%d of 3 free, gate %d of %d s"%[s().sub.size(),aux("w%d"%i)/HZ,WORK[i]/HZ]
	return "%d of 3 crews free"%s().sub.size()
func ratio():
	var part=.0
	for i in 3:
		if closed(i):part=maxf(part,maxf(float(aux("w%d"%i))/WORK[i],float(aux("s%d"%i))/SERMON))
	return (s().sub.size()+clampf(part,0.,.99))/3. if s().sub.size()<3 else 1.

# --- pictures --------------------------------------------------------------------
# Where the four of them stand, away from the door: [chart place, yaw].
const STOOD=[Vector2(-.62,-.35),Vector2(.55,-.75),Vector2(.80,.05),Vector2(-.22,-.98)]
func inmates(i):
	var door=pen(i)
	var list=[]
	for k in 4:
		var q=STOOD[k].rotated(.4*(i-1))
		var p=Prison.at(door,q.x,q.y)
		var d=Prison.at(door,.25*sin(i*2.+k),R)-p
		list.append([p,PI*.5-d.angle()])
	list.sort_custom(func(a,b):return a[0].distance_squared_to(Prison.at(door,.0,R))<b[0].distance_squared_to(Prison.at(door,.0,R)))
	return list

func _cage(i):
	var p=Shore.CELLS[i]
	var root=Node3D.new()
	root.name="Mooring%d"%i
	g.board.add_child(root)
	nodes.append(root)
	Shore.stand(v,root,p)
	var gate_mesh=_walls(root,i)
	# No palm grows through the prison or in front of its gate.
	for tree in w.props:
		var q=Prison.local(pen(i),tree.p)
		if (q.length()<WALL+.35 or (absf(q.x)<1.6 and q.y>.0 and q.y<WALL+1.9)) and !tree.get("site_hush",false):
			tree.site_hush=true
			w.position_prop(tree)
	_light(root,i)
	Soil.lay(g,root,p,R+.30,.8,R)
	var folk=[]
	var row=inmates(i)
	for k in 4:
		# Families: a woman in every cage and a child.
		var form="woman" if k==1 else ("child" if k==2 else "")
		var o=People.figure(g,form)
		root.add_child(o)
		o.global_transform=Transform3D(w.frame(row[k][0]).rotated(w.up(row[k][0]),row[k][1]).scaled_local(o.scale),w.spot(row[k][0],.012))
		var mesh=o.find_children("*","MeshInstance3D",true,false)[0]
		if People.has(form):People.paint(g,mesh,form,0)
		mesh.material_override=Prison.linen(g,0,form if People.has(form) else "guard")
		var anim=o.get_node_or_null("AnimationPlayer")
		if anim:
			var name0=anim.get_animation_list()[0]
			anim.get_animation(name0).loop_mode=Animation.LOOP_PINGPONG
			anim.play(name0,-1,.72+.13*k)
			anim.advance(k*.7)
		folk.append(o)
	return {"root":root,"gate":gate_mesh,"folk":folk}

const People=preload("res://people.gd")
# Pale shirts, like everybody on these islands who belongs to no side yet.
func _linen():return Prison.linen(g,0)

# Somebody hung a lamp for them. The post stands outside the ring, left of the
# gate where nobody walks, and its arm reaches in front of the bar.
const POST=Vector2(-1.42,1.42)
func _light(root,i):
	var stand=Node3D.new()
	stand.name="Lamp"
	stand.set_meta("stay",true)
	root.add_child(stand)
	var f:Vector2=Shore.FACES[i]
	var at=Vector3(f.y*POST.x+f.x*POST.y,.0,-f.x*POST.x+f.y*POST.y)
	at.y=_level(root,at)
	stand.position=at
	var to=Vector2(POST.x+.9,POST.y+.75)
	at=Vector3(f.y*to.x+f.x*to.y,.0,-f.x*to.x+f.y*to.y)-at
	stand.rotation.y=atan2(at.x,at.z)
	var hang=Vector3(.0,1.42,.5)
	var post=Shore.model(g,"lamp_post",1,1.62,-.12)
	if post:
		var box=post.transform*(post.get_child(0).transform*post.get_child(0).get_aabb())
		stand.add_child(post)
		var tip=box.end.z-.05
		var low=Shore.span(post,Vector2(.0,tip),.09,.9,1.9)
		hang=Vector3(.0,low.x+.02 if low!=null else 1.5,tip)
	# The same paper lantern the villages send up, tied to the hook.
	var paper=MultiMesh.new()
	paper.transform_format=MultiMesh.TRANSFORM_3D
	paper.use_custom_data=true
	paper.mesh=Lanterns.geometry()
	paper.instance_count=1
	paper.set_instance_transform(0,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.58),hang-Vector3(.0,.265*.58,.0)))
	paper.set_instance_custom_data(0,Color(1.7,.62,1.,1.))
	var lantern=MultiMeshInstance3D.new()
	lantern.multimesh=paper
	lantern.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(lantern)
	var lamp=OmniLight3D.new()
	lamp.light_color=Color("ffb35a")
	lamp.omni_range=3.4
	lamp.omni_attenuation=1.1
	lamp.light_energy=1.9
	lamp.shadow_enabled=false
	lamp.position=hang-Vector3(.0,.3,.0)
	stand.add_child(lamp)

# The ring in parts of three stakes that can fall by themselves, and the gate.
func _walls(root,i):
	var f:Vector2=Shore.FACES[i]
	var low=func(x,z):return -_level(root,Vector3(x,.0,z)*R)+SUNK*smoothstep(-.85,.85,z)
	if Ring.ready():
		var art=g.climate.draw_asset("sea_cell",Shore.CELLS[i],1.)
		var paint=_bark(art.get_child(0).material_override)
		art.free()
		for part in Ring.parts(g,"cell",R,f,low,i):Shore.part(root,part.mesh,paint,part.at).set_meta("half",part.half)
	var at=Vector3(f.x*R,.0,f.y*R)
	at.y=_level(root,at)
	var o=Gate.build(g,root,at,f,1,"cell",R)
	if !o.is_empty():
		o.root.name="Gate"
		o.root.set_meta("stay",true)
	return o

# Tarred wood goes black in this light, so it is painted a step lighter here.
func _bark(source):
	if !g.climate.materials.has("cage_bark"):
		var mat=source.duplicate()
		Soil.root(g.climate,mat,.22)
		mat.set_shader_parameter("brighter",Vector3(1.55,1.42,1.28))
		mat.set_shader_parameter("rim",.16)
		g.climate.materials.cage_bark=mat
	return g.climate.materials.cage_bark

func render(dt):
	if Shore.blind():return
	# One prison a frame.
	if cages.size()<3:
		var i=cages.size()
		cages.append(_cage(i) if closed(i) or (standing(i) and aux("split%d"%i)==0) else null)
	var now=s().clock+(minf(.025,g.step_bank)*HZ if g.state=="play" else .0)
	for i in cages.size():
		var o=cages[i]
		if o==null:continue
		o.root.visible=g.visible_at(Shore.CELLS[i])
		var share=clampf(aux("w%d"%i)/float(WORK[i]),.0,1.)
		if closed(i):
			o.force=move_toward(o.get("force",.0),1. if busy[i] else .0,dt*6.)
			Gate.pose(o.gate,-1.,share,Prison.beat_now(beats[i],now-s().clock),o.force)
			continue
		# From here on they are people of the game, in the very same pose.
		for one in o.folk:
			if is_instance_valid(one):
				_same_pose(one)
				one.queue_free()
		o.folk=[]
		var t=now-aux("open%d"%i)
		Gate.pose(o.gate,t,share,Prison.Clips.PEAK,1.)
		if aux("split%d"%i)>0:
			if !o.has("fell"):
				o.fell=true
				o.at=o.root.position
				o.lying=_fall(o.root)
				nodes.erase(o.root)
			# It lies there for a while, and then the grass closes over it.
			o.k=(t-aux("out%d"%i)-RUIN_STAND)/float(RUIN_FADE)
			if o.k>.0:_fade(minf(o.k,1.),o.root,o.lying,o.at)
			if o.k>=1.:
				o.root.queue_free()
				cages[i]=null
			continue
		_sink(o,(t-aux("out%d"%i)-Prison.STAND)/float(Prison.SINK))
		if s().clock>=gone_at(i):
			nodes.erase(o.root)
			o.root.queue_free()
			cages[i]=null

func _same_pose(one):
	var old=one.get_node_or_null("AnimationPlayer")
	if old==null:return
	for u in g.units:
		if !u.get("egress",{}).has("way") or u.node.global_position.distance_squared_to(one.global_position)>.02 or !u.anim.has_animation("idle"):continue
		u.anim.play("idle",.0,.8)
		u.anim.seek(minf(old.current_animation_position,u.anim.get_animation("idle").length),true)
		return

# k 0 to 1: the empty ring goes down into the soft ground, slowly at first.
func _sink(o,k):
	if k<=.0:return
	k=clampf(k,.0,1.)
	if !o.has("at"):o.at=o.root.position
	o.root.position=o.at-o.root.basis.y.normalized()*1.75*k*k*(2.-k)
	for n in o.root.get_children():
		if n.name=="FootSoil":
			# The bare ground stays where it is and grows over.
			if !n.has_meta("rest"):n.set_meta("rest",n.position)
			n.position=n.get_meta("rest")+Vector3.UP*(o.at-o.root.position).length()
			n.set_instance_shader_parameter("ground",Vector4(R+.30,.8,1.-smoothstep(.35,1.,k),-9.))
		elif n.name=="Lamp":
			for m in n.get_children():
				if m is OmniLight3D:m.light_energy=1.9*(1.-smoothstep(.0,.6,k))
				elif m is MultiMeshInstance3D:m.multimesh.set_instance_custom_data(0,Color(1.7,.62,1.-smoothstep(.0,.5,k),1.-smoothstep(.0,.5,k)))

# Height of the ground under a point of the cage, seen from its middle.
func _level(root,off):
	var up=root.basis.y.normalized()
	var at=root.position+root.basis*Vector3(off.x,.0,off.z)
	var p=w.coords(at)
	return (up*(at.normalized().dot(up))).length()*(w.R+w.altitude(p))-root.position.length()

# The stakes go over outwards and the ropes with them. Lamp and gate stay, the
# part behind the lamp with them. Returns what lies or stands there.
func _fall(root):
	var t=root.create_tween().set_parallel(true)
	var n=0
	var rng=RandomNumberGenerator.new()
	rng.seed=roundi(root.position.x*37.)
	var lying=[]
	for o in root.get_children():
		if o.has_meta("stay") or o.name=="FootSoil":continue
		if o is MeshInstance3D and Vector2(o.position.x,o.position.z).length()>R*.6:
			n+=1
			lying.append(o)
			var lamp=root.get_node("Lamp").position
			if Vector2(o.position.x,o.position.z).normalized().dot(Vector2(lamp.x,lamp.z).normalized())>.93:continue
			# Each one a little askew, in its own time.
			var half=o.get_meta("half",.75*o.scale.y)
			var straight=Vector3(o.position.x,.0,o.position.z).normalized()
			var skew=rng.randf_range(-.26,.26)
			var out=straight.rotated(Vector3.UP,skew)
			# It lies on the ground that is really out there: two points of it
			# give the height and the slope. The foot stays where it stood, so
			# nothing lies across the people inside.
			var near=straight*(R+.12)
			var from=_level(root,near)
			var to=_level(root,near+out*half*2.)
			var slope=clampf(atan2(to-from,half*2.),-1.1,.9)
			var middle=near+out*half*cos(slope)
			middle.y=maxf((from+to)*.5,_level(root,middle)-.05)+.10
			var wait=rng.randf_range(.0,.26)
			var long=.56+rng.randf_range(.0,.2)+.12*clampf(-to,.0,3.)
			var turn=Quaternion(Vector3(out.z,.0,-out.x).normalized(),PI*.5-slope)*Quaternion(Vector3.UP,skew)*o.quaternion
			t.tween_property(o,"position",middle,long).set_delay(wait).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			t.tween_property(o,"quaternion",turn,long).set_delay(wait).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			var dust=w.coords(root.to_global(near+out*half))
			t.tween_callback(func():g.fx.burst(dust,Color("b99a72"),.6,6,.1)).set_delay(wait+long)
	return lying

# k 0 to 1: wood, post, light and bare ground go together, and slowly.
func _fade(k,root,lying,from):
	for o in lying:
		if !is_instance_valid(o):continue
		o.transparency=k
		if k>.55:o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for o in root.get_children():
		if o.name=="FootSoil":o.set_instance_shader_parameter("ground",Vector4(R+.30,.8,1.-k,-9.))
		if !o.has_meta("stay"):continue
		for m in o.find_children("*","GeometryInstance3D",true,false):
			if m is MultiMeshInstance3D:
				m.multimesh.set_instance_custom_data(0,Color(1.7,.62,1.-k,1.-k))
				continue
			m.transparency=k
			if k>.55:m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for m in o.get_children():
			if m is OmniLight3D:m.light_energy=1.9*(1.-smoothstep(.0,.7,k))
	root.position=from-root.basis.y*.14*k

# Four hulls at each mooring. Manned ones show a lamp.
func boats(_now):
	return Shore.lying(v,range(3).map(func(i):return .0 if closed(i) else .8))
