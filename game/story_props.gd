extends RefCounted

# Pictures the campaign rules only describe with ticks: red sails steering
# for a light, a ferryman's boat, skiffs seen by lightning, fishing boats
# finding a gap, the blue flag on Crown. Nothing here is a unit. Every pose
# is a function of the saved clock, so a load shows the same picture.
const HZ=40
const Kit=preload("res://m08_shore.gd")
const Art=preload("res://prop_art.gd")
# Models each mission shows sooner or later, read while the island opens and
# not in the middle of play.
const MODELS={2:["flag_pole","flag_cloth","flag_furled"],3:["flag_pole","white_shirt","red_scarf","lamp_post","hand_lantern"],4:["coat_grave","hollow_mast","wreck_hull","hand_lantern"],7:["bell_frame","bell","bell_tackle","fire_raft"]}
const HULL=Vector3(1.94,1.71,2.5)
var owner_ref
var v:
	get:return owner_ref.get_ref()
var g
var w
var pool=[]
var used=0
var flag={}
var hoist=1.
var struck=-1
var aloft   # mission 6
var inlet   # mission 7
var far=null

func _init(mission):
	owner_ref=weakref(mission)
	g=mission.g
	w=g.world
	for id in MODELS.get(mission.index,[]):
		var one=Kit.model(g,id,1,1.)
		if one:one.free()

# The same picture stays the same boat: whoever was nearest to p last time.
func hull(red,p):
	var pick=-1
	var near=6.25
	for i in range(used,pool.size()):
		if pool[i].red!=red or !pool[i].live:continue
		var d=pool[i].p.distance_squared_to(p)
		if d<near:
			near=d
			pick=i
	if pick<0:
		for i in range(used,pool.size()):
			if pool[i].red==red and !pool[i].live:
				pick=i
				break
	if pick>=0:
		var b=pool[pick]
		pool[pick]=pool[used]
		pool[used]=b
		used+=1
		return b
	if pool.size()>=24:return null
	var node=Node3D.new()
	node.name="StorySail"
	g.board.add_child(node)
	var art=g.climate.draw_asset("skiff",Vector2.ZERO,1.,.0,red,.098)
	art.reparent(node,false)
	art.transform=Transform3D(Basis.IDENTITY.scaled(HULL),Vector3.ZERO)
	art.get_child(0).set_instance_shader_parameter("reef",.0)
	var lamp=OmniLight3D.new()
	lamp.light_color=Color("ffb05c")
	lamp.omni_range=3.2
	lamp.shadow_enabled=false
	lamp.position=Vector3(1.47,.62,.0)
	node.add_child(lamp)
	var b={"node":node,"red":red,"lamp":lamp,"art":art,"p":p,"live":false,"yaw":0.,"way":[],"left":0.,"chase":false,"deep":0.,"quick":4.}
	node.visible=false
	pool.append(b)
	pool[pool.size()-1]=pool[used]
	pool[used]=b
	used+=1
	return b

# Three people on the seats of the hull, seated as fleet passengers are. Only a boat
# that is looked at from close by gets them, and she keeps them.
func _crew(b):
	b.crew=[]
	for i in 3:
		var one=g.asset("guardrun")
		b.node.add_child(one)
		one.scale=Vector3.ONE*.299
		g.skin(one.find_children("*","MeshInstance3D")[0],"guard",1 if b.red else 0)
		var player=one.get_node("AnimationPlayer")
		var lib=player.get_animation_library("")
		if !lib.has_animation("idle"):lib.add_animation("idle",g.clips.guard.get_animation("idle"))
		g.fleet.art.sit({"model":one,"anim":player})
		player.play("aboard",0.)
		player.seek(.5*i,true)
		player.process_mode=Node.PROCESS_MODE_DISABLED
		one.transform=Transform3D(Basis(Vector3.UP,PI*.5+[.1,-.14,.05][i]).scaled(Vector3.ONE*.299),Vector3([-.76,.15,.97][i],[.2,.187,.204][i],[.12,-.15,.13][i]))
		b.crew.append(one)

func show(p,dir,red,light,tilt=0.,manned=false):
	if absf(p.x)>w.span*.5:return null
	var b=hull(red,p)
	if !b:return null
	if !b.live:
		_arrive(b,p)
		b.fresh=true
	b.live=true
	b.p=p
	b.deep=tilt
	# On her way in from outside the picture to where the story has her.
	if b.left>0.:
		# Hurrying is only for where nobody looks.
		b.left=maxf(0.,b.left-(minf(b.quick,5.5) if g.porter.seen(b.at,Gate.OFF,Gate.MAST) else b.quick*1.6)*frame)
		var total=Gate.long(b.way)
		var at=Gate.on(b.way,total-b.left)
		var ahead=Gate.on(b.way,total-b.left+.6)
		if ahead.distance_to(at)>.05:dir=ahead-at
		p=at
		b.chase=b.left<3.
		if b.chase:b.left=0.
	elif b.chase:
		# The story went on meanwhile: after it, no faster than a boat can.
		var to=p-b.at
		p=b.at.move_toward(p,(5.5 if g.porter.seen(b.at,Gate.OFF,Gate.MAST) else 20.)*frame)
		b.chase=to.length()>.12
		if b.chase:dir=to.normalized().lerp(dir.normalized(),clampf(1.-to.length()/3.,0.,1.))
	b.at=p
	# Painted boats turn as softly as the real ones.
	var yaw=-dir.angle()
	if b.get("fresh",true) or frame<=.0:
		if b.get("fresh",true):b.yaw=yaw
		b.fresh=false
		b.spin=0.
	else:
		var off=angle_difference(b.yaw,yaw)
		b.spin=move_toward(b.get("spin",0.),signf(off)*minf(2.6,sqrt(6.*absf(off))),5.*frame)
		b.yaw=yaw if b.spin*off>=0. and absf(b.spin*frame)>=absf(off) else b.yaw+b.spin*frame
	b.node.visible=g.visible_at(p)
	if !b.node.visible:return b
	if manned and !b.has("crew"):_crew(b)
	for one in b.get("crew",[]):one.visible=manned
	var basis=w.frame(p)
	basis=basis.rotated(basis.y,b.yaw)
	var wave=g.water.hull(p,basis,1.94,g.elapsed)
	var turn=wave.basis
	if tilt>0.:turn=turn.rotated(turn.x.normalized(),tilt)
	b.node.transform=Transform3D(turn,wave.origin-basis.y*tilt*.42)
	b.lamp.light_energy=light
	b.lamp.visible=light>.01
	return b

const Gate=preload("res://arrivals_gate.gd")
# A boat the story needs from now on, in plain sight: she comes from the horizon.
func _arrive(b,p):
	b.left=0.
	b.chase=false
	b.way=[]
	b.at=p
	if !_warm() or !g.porter.seen(p,Gate.OFF,Gate.MAST):return
	var start=g.fleet.deep.nearby(p,3.)
	var from=g.porter.offing(start,9.) if start!=null else null
	if from==null:return
	b.way=[from[0]]+Array(from[1])+[p]
	b.at=from[0]
	b.left=Gate.long(b.way)
	b.quick=maxf(3.6,b.left/7.)
	g.porter.note(-1,"sails",p)

# Not in the first pictures of a match or after a load.
func _warm():return g.fleet!=null and g.porter.frames>6 and !(g.cinema and g.cinema.playing)

# After everything has been shown. What was there a moment ago and is not
# needed any more does not go out like a lamp: it sails.
func settle():
	for i in range(pool.size()-1,used-1,-1):
		var b=pool[i]
		if !b.live:continue
		b.live=false
		for one in b.get("riders",[]):
			if b.deep>.3 and is_instance_valid(one):one.queue_free()
		if b.deep>.3 or !_warm() or !g.porter.seen(b.at,Gate.OFF,Gate.MAST):
			b.node.visible=false
			_empty(b)
			continue
		pool.remove_at(i)
		b.p=b.at
		b.lamp.light_energy=minf(b.lamp.light_energy,1.2)
		g.porter.sail_on(b)

func _empty(b):
	for one in b.get("riders",[]):
		if is_instance_valid(one):one.queue_free()
	b.erase("riders")
	b.erase("seats")

# A real boat of the fleet takes over from the picture at p, and starts where
# that was.
func give_up(p)->Variant:
	for b in pool:
		if b.live and b.p.distance_squared_to(p)<9.:
			b.live=false
			b.node.visible=false
			_empty(b)
			return b.at
	return null

# The painted boat closest to p, for somebody who climbs into it.
func nearest(p,r=5.)->Variant:
	var best=null
	for b in pool:
		if b.live and b.p.distance_to(p)<r:
			r=b.p.distance_to(p)
			best=b
	return best

# Coming from the sea at b towards a: the last place where a hull floats.
func landing(a,b):
	var n=maxi(1,ceili(a.distance_to(b)/.35))
	for i in n+1:
		if w.altitude(b.lerp(a,float(i)/n))>-.14:return b.lerp(a,maxf(0.,float(i-3)/n))
	return a

func course(a,b,t,bend=0.):
	var side=(b-a).orthogonal()*bend
	return a.lerp(b,t)+side*sin(t*PI)

func now():
	return float(v.state.clock)+minf(1.,g.step_bank/.025)

var coasts={}
func _coast(p):
	if coasts.has(p):return coasts[p]
	var best=p
	var room=-INF
	for i in 24:
		for r in [5.,7.5,10.,13.]:
			var q=p+Vector2.from_angle(TAU*i/24.)*r
			if w.altitude(q)<.08:break
			var lane=v.sea_lane(q)
			var value=lane[0].distance_to(lane[1])-r*.4
			if value>room:
				room=value
				best=q
	coasts[p]=best
	return best

# The ferryman crosses under fire while East is held, or brings the girl.
func _ferry():
	var s=v.state
	if v.index!=1:return
	var ford=w.BRIDGES[1]
	if v.page()=="v2e":
		var lane=v.sea_lane(_coast(v.locate("east")))
		var t=clampf((now()-s.phase_at)/(75.*HZ),0.,1.)
		var from=lane[1].lerp(ford,.0)
		show(course(from,lane[0].lerp(lane[1],.12),t,.12),lane[0]-lane[1],false,1.3)
	elif s.aux.get("ferried",0)>0:
		var home=w.nearest(g.BASE+g.BASE.direction_to(ford)*4.4,8)
		if home==null:return
		var t=clampf((now()-s.aux.ferried)/(10.*HZ),0.,1.)
		var edge=ford.lerp(home,.62)
		show(course(ford,edge,smoothstep(.0,1.,t),.18),edge-ford,false,1.4)

func _skiffs():
	if !v.task_row().get("dark",false):return
	var s=v.state
	var beat=int(s.clock)%(v.FLASH*HZ)
	var atsea=false
	for m in s.marks:
		if !m.id.begins_with("skiff") or m.done==1 or now()<m.at:continue # ashore: a real boat now
		if m.done==0:atsea=true
		var p=v.skiff_at(m,now() if m.done==0 else float(s.aux.get(m.id,m.at)))
		if m.done==2:
			var t=(now()-s.aux.get(m.id,0))/HZ
			if t<5.:show(p,m.p-p,true,.0,t*.34)
		else:
			# Black hulls on black water, but always there. The flash only shows them.
			show(p,m.p-v.sea_lane(m.p)[1],true,.0)
	if atsea and beat<4 and struck!=int(s.clock/(v.FLASH*HZ)):
		struck=int(s.clock/(v.FLASH*HZ))
		g.climate.flash=.95
		var p=s.head.lerp(v.sea_lane(s.head)[1],.7)
		g.mixbus.spot("storm",p,.42,.8,890+struck%7)

# The rock she waited on. It goes under with the road.
var rock=null
var rock_low=0.
func _rock(dt):
	if v.index!=1 or v.state.phase<v.route.find("v2h"):return
	var p=v.girl_spot() if rock==null else rock.p
	if rock==null:
		# Wet stone like the island's own: same mesh, same material, same tint.
		var model=g.asset("stones")
		var mesh=model.get_child(0).mesh
		var foot=mesh.get_aabb()
		model.free()
		var node=MultiMeshInstance3D.new()
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=mesh
		mm.instance_count=1
		node.multimesh=mm
		node.material_override=w.plant_mats.get("res://models/stones.glb")
		mm.set_instance_color(0,Color(.25,.36,.42))
		g.board.add_child(node)
		var at=p+Vector2(.12,-.62)
		var b=w.frame(at)
		b=b.rotated(b.y,.7).scaled(Vector3.ONE*.52)
		mm.set_instance_transform(0,Transform3D(b,-b.y*(foot.position.y+foot.size.y*.16)))
		rock={"p":p,"node":node,"at":at}
		rock_low=w.altitude(rock.at)
	rock_low=lerpf(rock_low,w.altitude(rock.at),1.-exp(-dt*2.2))
	rock.node.position=w.up(rock.at)*(w.R+rock_low)

# Out past the reef, one after another, hugging the light of the flag.
func _strait():
	var lane=v.sea_lane(_coast(w.CROWN))
	var out=(lane[1]-lane[0]).normalized()
	var mid=lane[0].lerp(lane[1],.55)
	return [mid-out.orthogonal()*9.+out*3.,mid+out.orthogonal()*9.]

# Their way as a row of [place, heading]: nobody moors there (arrivals_gate.gd).
func strait():
	if v.action()!="vigil":return []
	var ends=_strait()
	return range(10).map(func(i):return [course(ends[0],ends[1],i/9.,.14),-(ends[1]-ends[0]).angle()])

func _passage():
	if v.action()!="vigil":return
	var ends=_strait()
	var a=ends[0]
	var b=ends[1]
	for m in v.state.marks:
		if !m.id.begins_with("boat"):continue
		var t=(now()-m.at)/(15.*HZ)
		if t<0. or t>1.:continue
		if m.done==2:
			# This one comes as far as the gap and goes about.
			var k=sin(t*PI)*.55
			show(course(a,b,k),(b-a)*(1. if t<.5 else -1.),false,1.2*(1.-t))
		else:show(course(a,b,t,.14),b-a,false,3.2*sin(t*PI))

var was_up=null
func _flag(dt):
	if v.index!=2:return
	var on=v.route.find("v3h")
	if v.state.phase<on:return
	if flag.is_empty():_hoist()
	var up=v.state.flag if v.state.phase==on else true
	hoist=move_toward(hoist,1. if up else 0.,dt*.8)
	var p=v.pole_spot()
	if was_up!=null and was_up!=up:g.mixbus.spot("flag_up" if up else "flag_down",p,.85,.5,75)
	was_up=up
	var b=w.frame(p)
	# The wind has the last word on which way she flies.
	flag.pole.transform=Transform3D(b.rotated(b.y,-.35),w.up(p)*(w.R+w.altitude(p)))
	var high=smoothstep(0.,1.,hoist)
	# Coming down she is gathered to the wood, and then she is a tied bundle.
	flag.cloth.visible=high>.16
	flag.furled.visible=high<=.16
	# Her lower edge stays off the ground: the ropes bring the upper corner down
	# and she bunches up between them, to where the bundle is tied.
	var slack=1.-smoothstep(.16,1.,high)
	var short=lerpf(1.,.52,slack)
	flag.cloth.scale.y=short
	flag.cloth.position.y=2.543*(1.-short)-.9*slack
	flag.furled.position.y=-.3
	var gale=lerpf(.75,1.25,clampf(g.climate.state.w*1.6,0.,1.)) if v.state.phase==on else .7
	for shade in flag.folds:shade.set_shader_parameter("gather",Vector4(1.-smoothstep(.1,.95,high),.10,0.,0.))
	for shade in flag.shades:
		shade.set_shader_parameter("now",now()*.025)
		shade.set_shader_parameter("gale",gale)
		shade.set_shader_parameter("night",g.climate.state.x)

# Pole, flag and bundle share one measure: the metres of flag_pole.glb. The pole
# stands nearly three and a half grown-ups high, lower than the trees round it.
# scenes/end_m03.gd and open_m03.gd show the same one.
const POLE=1.92
const CLOTH=.79   # metres drawn for one metre of the flag's own file
func _hoist():
	var root=Node3D.new()
	root.name="BlueFlag"
	g.board.add_child(root)
	var pole=Kit.model(g,"flag_pole",1,POLE+.05,-.05)
	root.add_child(Art.weather(g,pole,"flag_pole",.3))
	Art.open_view(w,v.pole_spot(),.5,2.2)
	var cloth=g.asset("flag_cloth")
	pole.add_child(cloth)
	var furled=g.asset("flag_furled")
	pole.add_child(furled)
	var grow=CLOTH/pole.scale.y
	_larger(cloth,grow,2.543)
	_larger(furled,grow,1.745)
	var folds=Art.cloth(cloth,{"waves":6.2,"speed":6.4,"reach":.115})
	var shades=folds.duplicate()
	shades.append_array(Art.cloth(furled,{"along":Vector3(0.,-1.,0.),"across":Vector3(.8,0.,.6),"waves":4.,"speed":2.2,"reach":.05}))
	flag={"pole":root,"cloth":cloth,"furled":furled,"shades":shades,"folds":folds}

# The cloth grows from its upper corner at the wood, its ropes only along it.
static func _larger(art,k,top):
	for part0 in art.find_children("*","MeshInstance3D",true,false):
		var ropes=String(part0.name).ends_with("ties")
		var size=Vector3(1.,k,1.) if ropes else Vector3.ONE*k
		var corner=Vector3(0. if ropes else .137,top,0.)
		part0.transform=Transform3D(Basis.from_scale(size),corner-size*corner)*part0.transform

# Mission 7. The families' boats come in one by one and stay on the sand for
# the rest of the winter.
const ROWED=13.
# Where family boat k lies: [hull, beach, open sea].
static func family_shore(v0,k):
	var lane=v0.sea_lane(v0.open_beach(v0.g.BASE,k%3))
	var side=(lane[0]-lane[1]).orthogonal().normalized()*(float(k/3)-.8)*2.3
	return [lane[0].lerp(lane[1],clampf(2.6/maxf(2.7,lane[0].distance_to(lane[1])),0.,1.))+side,lane[0],lane[1]]

# Every family boat that has come in or is coming: [place, heading]. By the clock of
# the rules, for the boats that have to keep clear of them.
static func families(v0)->Array:
	var list=[]
	var on=v0.route.find("v7b")
	if v0.state.phase<on:return list
	for k in 7:
		var t=1.
		if v0.state.phase==on:
			var m=null
			for row in v0.state.marks:
				if row.id=="boat%d"%(k+1):m=row
			if m==null:continue
			t=clampf((float(v0.state.clock)-m.at)/(ROWED*HZ),0.,1.)
		var berth=family_shore(v0,k)
		list.append([berth[2].lerp(berth[0],1.-pow(1.-t,1.7)),-(berth[1]-berth[2]).angle()])
	return list

func _families():
	if v.index!=6:return
	var on=v.route.find("v7b")
	if v.state.phase<on:return
	for k in 7:
		var t=1.
		if v.state.phase==on:
			var m=null
			for row in v.state.marks:
				if row.id=="boat%d"%(k+1):m=row
			if m==null:continue
			t=clampf((now()-m.at)/(ROWED*HZ),0.,1.)
		var berth=family_shore(v,k)
		show(berth[2].lerp(berth[0],1.-pow(1.-t,1.7)),berth[1]-berth[2],false,2.2 if t<1. else 0.)

var frame=.016  # length of this picture
func render(dt):
	if Kit.blind():return
	frame=dt if g.state!="pause" else 0.
	used=0
	if v.valley:v.valley.boats(self)
	_ferry()
	_skiffs()
	_passage()
	if v.index==5:
		if !aloft:aloft=preload("res://story_aloft.gd").new(self)
		aloft.render(dt)
	_families()
	if v.index==6:
		if !inlet:inlet=preload("res://story_ice.gd").new(self)
		inlet.render(dt)
	if v.index==7:
		if !far:far=preload("res://m08_props.gd").new(v)
		far.render(dt,self)
	settle()
	_rock(dt)
	_flag(dt)
