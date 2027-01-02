extends RefCounted
# What people, fires and wind have done to the ground, on one soft map.
# It is derived from the village, its fires, its trees and the scene on stage,
# so nothing of it is saved: a load simply works it out again.
#   R  ways: doors, fires, wood pile and boats, trodden all winter
#   G  fire: 1 at the hearth, 0 where its warmth ends (snow, grass and sand)
#   B  wind: .5 level snow, above it heaped, below it blown or sheltered thin
# Four texels a metre and no detail at all in here. Ragged edges, mud, ash and
# grit come from the ground's own textures in ground_look.gdshaderinc.
# The slow part runs on a worker, the map goes to the card only when it changed.
const WIDTH=1024
const HEIGHT=512
const WIND=Vector2(.743,.671)
const EMPTY=Color8(0,0,128,0)
const HEAT=1.02 # metres from a hearth to the last soft snow
const GROW=6. # seconds a new fire needs to melt its place
const STAGE=-77 # whose the prints are that a scene lays out
const DUG=.62 # who lays a hearth clears the snow first
const COOL=150. # seconds a dead one stays to be seen
var g
var w
var tex:ImageTexture
var base:PackedByteArray
var drawn:PackedByteArray # the map as it is on the card
var body:=.0 # how much of its height is drawn from this far off
var job=-1
var made:Array=[PackedByteArray()]
var mark=0
var wait=.0
var fires={}
var shown=0
var stage_seen=0
var stage_props=[]
var seen={}
var walked={}
var strewn={}
var wiped=-1
var cast_seen=0
var lit_seen=0
var uploads=0

func _init(climate):
	g=climate.g
	w=climate.w
	var blank=Image.create_empty(WIDTH,HEIGHT,false,Image.FORMAT_RGBA8)
	blank.fill(EMPTY)
	base=blank.get_data()
	tex=ImageTexture.create_from_image(blank)
	w.sea_mat.set_shader_parameter("lay_map",tex)
	for mat in w.plant_mats.values():mat.set_shader_parameter("lay_map",tex)
	w.treads=preload("res://treads.gd").new(g,w)

func finish():
	if job>=0:WorkerThreadPool.wait_for_task_completion(job)
	job=-1
	if w.treads:w.treads.finish()
	w.treads=null

# --- what there is ------------------------------------------------------------------
func on_stage()->bool:
	return g.get("cinema")!=null and g.cinema.stage!=null and is_instance_valid(g.cinema.stage)

func hearths()->Dictionary:
	var out={}
	for a in g.climate.lamps:
		# A scene can shrink a brazier away: then there is no fire.
		if a.burn and !a.has("tower") and a.height<.8 and a.node.basis.x.length_squared()>.01:out[a.p]=[.86,!a.get("doused",false) and a.get("wet",.0)<=.0]
	if g.get("council"):
		for z in g.council.circles.values():
			if z.lit>=0:out[z.p]=[1.,true]
	if on_stage():
		for f in g.cinema.fires:out[f.p]=[1.,f.power>.02]
	if g.is_inside_tree():
		for o in g.get_tree().get_nodes_in_group("ground_fire"):
			if o.is_visible_in_tree():out[o.get_meta("at")]=[o.get_meta("reach",.7),true,true]
	return out

# The things a scene puts down: benches, posts, crates and whole houses.
func furniture():
	stage_props.clear()
	var people={}
	for a in g.cinema.actors:
		if is_instance_valid(a.node):people[a.node]=true
	for f in g.cinema.fires:
		if f.view and is_instance_valid(f.view.node):people[f.view.node]=true
	var open=[g.cinema.stage]
	var budget=700
	while !open.is_empty() and budget>0:
		var o=open.pop_back()
		budget-=1
		if people.has(o):continue
		if o is MeshInstance3D and o.mesh:
			var box=o.global_transform*o.get_aabb()
			var mid=box.get_center()
			var p=w.coords(mid.normalized())
			var up=w.up(p)
			var size=o.get_aabb().size*o.global_basis.get_scale()
			var tall=.0
			for axis in 3:tall=maxf(tall,absf(o.global_basis.orthonormalized()[axis].dot(up))*size[axis])
			var r=.25*(size.x+size.y+size.z-tall)
			var foot=mid.length()-tall*.5-w.R-maxf(.0,w.altitude(p))
			if r>.05 and r<2.6 and tall>.12 and absf(foot)<.22:stage_props.append([p,r,tall])
		for child in o.get_children():
			if child is Node3D and child.visible:open.append(child)

func door_of(s)->Vector2:
	# The doors of the models look along +z.
	var node=g.village.visuals.get(s.id,{}).get("node") if g.get("village") else null
	if !is_instance_valid(node):return Vector2.ZERO
	var front=(node.global_basis.z).normalized()
	var frame:Basis=w.frame(s.p)
	return Vector2(front.dot(frame.x),front.dot(frame.z)).normalized()

func survey(burning:Dictionary)->Dictionary:
	var houses=[]
	var posts=[]
	var rails=[]
	var ways=[]
	var done={}
	var doors=[]
	if g.get("village"):
		for s in g.village.sites:
			if s.state=="ruin":continue
			if s.kind in ["lookout"]:
				posts.append([s.p,.5,1.])
				continue
			var d=door_of(s)
			var r=s.r*1.02
			houses.append([s.p,r,d])
			done[s.p]=true
			if d!=Vector2.ZERO:doors.append([s.p+d*r*1.02,s.p,r,s.team])
		for q in g.village.piles:
			posts.append([q,.42,1.])
			done[q]=true
	for b in w.occupied:
		if done.has(b[0]):continue
		if b[1]<.62:posts.append([b[0],b[1]*.9,1.])
		elif b[1]<2.6:houses.append([b[0],b[1]*.9,Vector2.ZERO])
	for o in w.props:
		if o.small or o.get("cleared",false):continue
		posts.append([o.p,(.13 if o.kind in [w.oak,w.trees] else .55)*o.size,.8])
	for o in g.climate.woods:
		if o.get("cleared",false) or o.kind!="stockade":continue
		var edge=Vector2.from_angle(-o.angle)*clampf(o.scale*1.38,.36,1.56)
		rails.append([o.p-edge,o.p+edge])
	# Where people sit, kneel and stand the snow is pressed flat, never heaped.
	var flats=[]
	for q in stands():
		flats.append([q[0],.62,.66])
		if q.size()>1:ways.append([q[0]-q[1]*2.3,q[0],.02,.34])
	var spots=burning.keys()
	var heads=w.occupied.filter(func(b):return b[1]>=.9 and !done.has(b[0])).map(func(b):return b[0])
	for q in stage_props:
		if q[1]>.68 and q[2]>.8:
			houses.append([q[0],q[1]*.92,Vector2.ZERO])
		elif q[2]<.52 and q[1]>.16:flats.append([q[0],q[1]+.42,.40])
		else:posts.append([q[0],q[1],1.])
	# Every door leads to the nearest fire, every fire to the next one or home.
	for h in houses:
		if h[2]!=Vector2.ZERO:continue
		var near0=nearest(h[0],spots,7.5)
		if near0!=null:
			h[2]=(near0-h[0]).normalized()
			doors.append([h[0]+h[2]*h[1]*1.02,h[0],h[1],-1])
	for team in g.tribes.n:
		var home=g.world.homes[team]
		var hub=null
		for d in doors:
			if d[1]==home:hub=d[0]+(d[0]-d[1]).normalized()*.5
		if hub==null:continue
		for d in doors:
			if d[3]==team and d[1]!=home and d[0].distance_to(hub)<16.:ways.append([d[0],hub,.20,.74])
		if g.get("village") and g.village.piles.size()>team:ways.append([g.village.piles[team],hub,.16,.62])
		for p in spots:
			if p.distance_to(hub)<18. and p.distance_to(hub)>1.:ways.append([p,hub,.22,.76])
		var sea=landing(hub,team)
		if sea!=null:ways.append([sea,hub,.22,.74])
		# Up to the lookouts, where the crew climbs.
		for t in g.climate.towers:
			var foot=t.get("hatch_p",t.p)
			if (t.get("dye",0)==team if g.shared else t.get("red",false)==(team==1)) and foot.distance_to(hub)<14. and foot!=t.p:ways.append([foot,hub,.14,.66])
	# From one fire to the next, and from a fire down to the boat beside it.
	for i in spots.size():
		var next=nearest(spots[i],spots.slice(i+1),12.)
		if next!=null and next.distance_to(spots[i])>2.4:ways.append([spots[i],next,.20,.72])
		var near_ship=null
		var far=17.
		for u in g.units:
			if u.ship and u.p.distance_to(spots[i])<far:
				far=u.p.distance_to(spots[i])
				near_ship=u.p
		if near_ship==null:continue
		for n in range(1,ceili(far/.3)):
			var q=spots[i].lerp(near_ship,n*.3/far)
			if w.altitude(q)<.26:
				ways.append([spots[i],q,.20,.74])
				break
	# The steps of a Reach lie between its two fires.
	for i in spots.size():
		for k in range(i+1,spots.size()):
			var wide=spots[i].distance_to(spots[k])
			if wide<1.3 or wide>3.2:continue
			var mid=(spots[i]+spots[k])*.5
			var core=nearest(mid,heads,3.2)
			if core==null or core.distance_to(mid)<.5:continue
			var down=(mid-core).normalized()
			var foot=mid+down*.62
			flats.append([foot,.62,.66])
			ways.append([foot,mid+down*4.6,.24,.70])
			for t in g.climate.towers:
				var ladder=t.get("hatch_p",t.p)
				if ladder==t.p or ladder.distance_to(foot)>8.:continue
				flats.append([ladder,.46,.60])
				# Round the platform, not through it.
				var beside=mid+down*.35+down.orthogonal()*signf(down.orthogonal().dot(ladder-mid))*1.75
				ways.append([foot,beside,.16,.68])
				ways.append([beside,ladder,.16,.68])
	# Somebody came by before us: a narrow line in deep snow.
	for line in w.tale_ways.values():
		for i in range(0,line.size()-3,3):ways.append([line[i],line[mini(i+3,line.size()-1)],.04,.36])
	# Where a boat of a scene lies at the beach, its people walked down to it.
	if on_stage():
		for b in g.cinema.boats:
			var high=.32
			var dir=null
			for k in 16:
				var h=w.altitude(b.p+Vector2.from_angle(k*TAU/16.)*3.6)
				if h>high:
					high=h
					dir=Vector2.from_angle(k*TAU/16.)
			if dir==null:continue
			for n in range(2,14):
				var q=b.p+dir*n*.25
				if w.altitude(q)<.29:continue
				ways.append([q,q+dir*3.4,.20,.70])
				break
	# Boats of a mission: from the beach to the fire beside them, or home.
	for q in shores():
		var goal=nearest(q,spots,14.)
		if goal==null:goal=nearest(q,doors.map(func(d):return d[0]),26.)
		if goal!=null:ways.append([q,goal,.22,.76])
	for d in doors:
		var near0=nearest(d[0],spots,7.5)
		if near0!=null and near0.distance_to(d[0])>.8:ways.append([d[0],near0,.18,.72])
	return {"houses":houses,"posts":posts,"rails":rails,"ways":ways,"doors":doors,"flats":flats,"heights":w._samples.duplicate(),"r":w.R}

func shores()->Array:
	var out=[]
	var m=g.get("mission")
	if g.state!="play" or !m:return out
	# Only what the mission has already opened: looking must not start anything.
	var job=m.get("job")
	if !job:return out
	if job.get("berth"):out.append(job.berth[0])
	if job.has_method("s"):
		for a in job.s().get("marks",[]):
			if str(a.get("id","")).begins_with("boat") and a.get("done",0) and a.has("p"):out.append(a.p)
	return out

func nearest(p,list,reach):
	var best=reach
	var out=null
	for q in list:
		var d=p.distance_to(q)
		if d<best:
			best=d
			out=q
	return out

# Where the boats of a village lie, or the easiest way down to the water.
func landing(hub,team):
	var goals=[]
	for u in g.units:
		if u.ship and u.team==team and u.p.distance_to(hub)<24.:goals.append(u.p)
	var best=INF
	var out=null
	for k in 40:
		var dir=Vector2.from_angle(k*TAU/40.)
		if !goals.is_empty():
			if k>=goals.size():break
			dir=(goals[k]-hub).normalized()
		var before=w.altitude(hub)
		var cost=.0
		for n in range(1,56):
			var q=hub+dir*n*.4
			var h=w.altitude(q)
			cost+=.4+maxf(.0,absf(h-before)-.11)*22.
			before=h
			if cost>best or cost>34.:break
			if h<.26:
				best=cost
				out=q
				break
	return out

# --- the slow part, on a worker ------------------------------------------------------
static func draw(plan:Dictionary,blank:PackedByteArray,out:Array):
	var map=blank
	var heights:PackedFloat32Array=plan.heights
	var radius:float=plan.r
	for r in plan.rails:_rail(map,r[0],r[1],radius)
	for o in plan.posts:_heap(map,o[0],maxf(.05,o[1]),clampf(.26+o[1]*.55,.26,.72),o[2],false,radius)
	for o in plan.houses:_heap(map,o[0],o[1],.85,1.,true,radius)
	for o in plan.ways:_way(map,heights,o[0],o[1],o[2],o[3],radius)
	for d in plan.doors:
		_disc(map,heights,d[0],.52,.94,radius)
		_disc(map,heights,d[0]+(d[0]-d[1]).normalized()*.30,.62,.60,radius)
	for q in plan.flats:_disc(map,heights,q[0],q[1],q[2],radius)
	for o in plan.houses:_inside(map,o[0],o[1]*.76,radius)
	out[0]=map

# A house covers this ground: nothing grows in there and no snow lies (channel A).
static func _inside(map:PackedByteArray,p:Vector2,r:float,radius:float):
	var c=_cell(p)
	var squeeze=maxf(.44,cos(p.y/radius))
	var n=ceili((r+.3)*4.)
	var nx=ceili(n/squeeze)
	for y in range(maxi(1,roundi(c.y)-n),mini(HEIGHT-1,roundi(c.y)+n+1)):
		for x in range(maxi(1,roundi(c.x)-nx),mini(WIDTH-1,roundi(c.x)+nx+1)):
			var d=Vector2((x-c.x)*.25*squeeze,(y-c.y)*.25).length()
			var i=(y*WIDTH+x)*4+3
			map[i]=maxi(map[i],roundi(clampf((r+.12-d)*4.,.0,1.)*255.))

static func _cell(p:Vector2)->Vector2:
	return p*4.+Vector2(512.,256.)

static func _heap(map:PackedByteArray,p:Vector2,r:float,reach:float,amount:float,roof:bool,radius:float):
	var c=_cell(p)
	var squeeze=maxf(.44,cos(p.y/radius))
	var n=ceili((r+reach*1.7)*4.)
	var nx=ceili(n/squeeze)
	for y in range(maxi(1,roundi(c.y)-n),mini(HEIGHT-1,roundi(c.y)+n+1)):
		for x in range(maxi(1,roundi(c.x)-nx),mini(WIDTH-1,roundi(c.x)+nx+1)):
			var d=Vector2((x-c.x)*.25*squeeze,(y-c.y)*.25)
			var long=d.length()
			var lee=d.dot(WIND)/maxf(.02,long)
			var v=.0
			if long<r:
				# Dry under the eaves; round a post the snow simply goes on.
				v=-.95 if roof else .5
			else:
				var e=(long-r)/reach
				v=maxf(.0,1.-e)*maxf(.0,1.-e)*(.72-.50*lee)
				if lee>.0:v-=maxf(.0,1.-absf(e-.55)/1.15)*lee*.62
			var i=(y*WIDTH+x)*4+2
			map[i]=clampi(roundi(map[i]+v*amount*120.),4,251)

static func _rail(map:PackedByteArray,a:Vector2,b:Vector2,radius:float):
	var low=_cell(a).min(_cell(b)).floor()-Vector2(4,4)
	var high=_cell(a).max(_cell(b)).ceil()+Vector2(4,4)
	for y in range(maxi(1,int(low.y)),mini(HEIGHT-1,int(high.y))):
		for x in range(maxi(1,int(low.x)),mini(WIDTH-1,int(high.x))):
			var p=Vector2(x-512,y-256)*.25
			var d=p-Geometry2D.get_closest_point_to_segment(p,a,b)
			var far=d.length()
			if far>.7:continue
			var lee=d.dot(WIND)/maxf(.05,far)
			var i=(y*WIDTH+x)*4+2
			map[i]=clampi(roundi(map[i]+(1.-far/.7)*(.44-.42*lee)*90.),4,251)

static func _disc(map:PackedByteArray,heights:PackedFloat32Array,p:Vector2,r:float,v:float,radius:float):
	var c=_cell(p)
	var squeeze=maxf(.44,cos(p.y/radius))
	var n=ceili(r*4.)+1
	var nx=ceili(n/squeeze)
	for y in range(maxi(1,roundi(c.y)-n),mini(HEIGHT-1,roundi(c.y)+n+1)):
		for x in range(maxi(1,roundi(c.x)-nx),mini(WIDTH-1,roundi(c.x)+nx+1)):
			var d=Vector2((x-c.x)*.25*squeeze,(y-c.y)*.25).length()
			if d>=r or heights[clampi(y>>1,0,255)*512+clampi(x>>1,0,511)]<.12:continue
			var i=(y*WIDTH+x)*4
			var k=1.-smoothstep(r*.25,r,d)
			map[i]=maxi(map[i],roundi(k*v*255.))
			# Feet keep a heap from growing in the way.
			map[i+2]=roundi(lerpf(map[i+2],minf(map[i+2],120.),k))

# Nobody walks a ruled line: two slow bends, never the same.
static func _way(map,heights,a:Vector2,b:Vector2,half:float,v:float,radius:float):
	var long=a.distance_to(b)
	if long<.2:return
	var side=(b-a).orthogonal()/long
	var turn=sin(a.x*3.1+b.y*1.7)*TAU
	var bow=minf(.9,long*.09)
	var n=ceili(long/.2)
	for i in n+1:
		var k=float(i)/n
		var hold=smoothstep(.0,.2,k)*(1.-smoothstep(.8,1.,k))
		var q=a.lerp(b,k)+side*hold*bow*(sin(k*4.1+turn)+.45*sin(k*9.7+turn*2.))
		_disc(map,heights,q,half+.22,v*(.90+.10*sin(k*13.+turn)),radius)

static func way_point(a:Vector2,b:Vector2,k:float)->Vector2:
	var long=a.distance_to(b)
	var side=(b-a).orthogonal()/maxf(.01,long)
	var turn=sin(a.x*3.1+b.y*1.7)*TAU
	var hold=smoothstep(.0,.2,k)*(1.-smoothstep(.8,1.,k))
	return a.lerp(b,k)+side*hold*minf(.9,long*.09)*(sin(k*4.1+turn)+.45*sin(k*9.7+turn*2.))

# --- the clock -------------------------------------------------------------------------
func step(dt:float,instant=false):
	wait-=dt
	if job>=0 and (instant or WorkerThreadPool.is_task_completed(job)):
		WorkerThreadPool.wait_for_task_completion(job)
		job=-1
		base=made[0]
		shown=0
	var snow=g.climate.state.z>.32
	var high=g.cam.global_position.length()-w.R if g.get("cam") and g.cam.is_inside_tree() else 99.
	body=1.-smoothstep(9.,14.,high)
	w.sea_mat.set_shader_parameter("lay_body",body)
	if on_stage():w.show_prints(dt)
	if on_stage() and g.cinema.actors.size()!=cast_seen:
		# A new cast: its tracks are there with the first picture.
		cast_seen=g.cinema.actors.size()
		wait=.0
	if g.get("council"):
		# A fire just lit melts its place at once, not half a second later.
		var lit=0
		for z in g.council.circles.values():
			if z.lit>=0:lit+=1
		if lit>lit_seen:wait=.0
		lit_seen=lit
	if wait>.0 and !instant:return
	wait=.5
	var staged=on_stage()
	if staged:
		var n=g.cinema.stage.get_child_count()*1000+g.cinema.actors.size()+g.cinema.fires.size()*31
		if n!=stage_seen:
			stage_seen=n
			furniture()
	elif stage_seen!=0:
		stage_seen=0
		stage_props.clear()
		if w.tales.has(STAGE):w.forget(STAGE)
	if snow:_arrive()
	var burning=hearths()
	var moving=_warm(burning,.5 if !instant else 99.)
	var mark0=_mark(burning)
	if mark0!=mark and job<0:
		mark=mark0
		_clear_plants(burning)
		var blank=Image.create_empty(WIDTH,HEIGHT,false,Image.FORMAT_RGBA8)
		blank.fill(EMPTY)
		var plan=survey(burning)
		_clear_rooms(plan.houses)
		if snow:_strew(plan)
		if instant:
			draw(plan,blank.get_data(),made)
			base=made[0]
			shown=0
		else:job=WorkerThreadPool.add_task(draw.bind(plan,blank.get_data(),made))
	if moving or shown==0:_show()

func _mark(burning)->int:
	var n=(g.cinema.boats.size()*86028121 if on_stage() else 0)+stage_props.size()*7919+burning.size()*104729+w.occupied.size()*1299709+w.clearings.size()*32452843+g.climate.woods.size()*31+w.tale_ways.size()*7433+shores().size()*15485863
	if g.get("village"):
		for s in g.village.sites:n+=s.id*(3 if s.state=="ruin" else 1)*613
	for p in burning:n+=roundi(p.x*37.)+roundi(p.y*53.)*401
	for q in stands():n+=roundi(q[0].x*4.)*7001+roundi(q[0].y*4.)*3307
	return n+1+(1 if g.climate.state.z>.32 else 0)

func _warm(burning,dt)->bool:
	var changed=false
	for p in burning:
		if !fires.has(p):fires[p]={"reach":burning[p][0],"level":DUG,"cold":.0,"was":-1.}
		var f=fires[p]
		f.reach=burning[p][0]
		# A cold hearth that was laid here burned yesterday: its place is bare already.
		f.level=minf(1.,f.level+dt/(GROW if burning[p][1] and burning[p].size()<3 and !on_stage() and g.elapsed>3. else .01))
		f.cold=.0
	for p in fires.keys():
		var f=fires[p]
		if !burning.has(p):
			f.cold+=dt
			if f.cold>COOL or on_stage():f.level-=dt/40. if !on_stage() else 1.
			if f.level<=.0:
				fires.erase(p)
				changed=true
				continue
		if absf(f.level-f.was)>.004:
			f.was=f.level
			changed=true
	return changed

func _show():
	shown=1
	var map=base.duplicate()
	for p in fires:
		var f=fires[p]
		var r=HEAT*f.reach*(.55+.45*f.level)
		var c=_cell(p)
		var squeeze=maxf(.44,cos(p.y/w.R))
		var n=ceili(r*4.)+1
		var nx=ceili(n/squeeze)
		for y in range(maxi(1,roundi(c.y)-n),mini(HEIGHT-1,roundi(c.y)+n+1)):
			for x in range(maxi(1,roundi(c.x)-nx),mini(WIDTH-1,roundi(c.x)+nx+1)):
				var d=Vector2((x-c.x)*.25*squeeze,(y-c.y)*.25).length()
				if d>r*1.5:continue
				var i=(y*WIDTH+x)*4
				map[i+1]=maxi(map[i+1],roundi(maxf(.0,1.-d/r)*minf(1.,f.level*1.4)*255.))
				# People stand round it: a trodden belt that runs out softly.
				map[i]=maxi(map[i],roundi((1.-smoothstep(r*.55,r*1.5,d))*.62*f.level*255.))
	# A place somebody sweeps in a scene brings its own ground (stage_drawing.gd)
	# and wants level snow under it, or a drift stands through the earth.
	if g.is_inside_tree():
		for o in g.get_tree().get_nodes_in_group("swept_ground"):o.get_meta("level").call(map)
	drawn=map
	tex.update(Image.create_from_data(WIDTH,HEIGHT,false,Image.FORMAT_RGBA8,map))
	w.sea_mat.set_shader_parameter("lay_live",true)
	uploads+=1

# How the snow lies at p, as globe.gdshader raises it: x times the even blanket, plus y
# metres of heaped snow. A paw stands on this, not on the even snow.
func depth(p:Vector2)->Vector2:
	if drawn.is_empty() or body<=.0:return Vector2(1.,.0)
	var c:Vector2=_cell(p)
	var x:int=clampi(floori(c.x),0,WIDTH-2)
	var y:int=clampi(floori(c.y),0,HEIGHT-2)
	var i:int=(y*WIDTH+x)*4
	var fx:float=c.x-x
	var fy:float=c.y-y
	var a:float=(1.-fx)*(1.-fy)/255.
	var b:float=fx*(1.-fy)/255.
	var d:float=(1.-fx)*fy/255.
	var e:float=fx*fy/255.
	var j:int=i+WIDTH*4
	var way:float=drawn[i]*a+drawn[i+4]*b+drawn[j]*d+drawn[j+4]*e
	var fire:float=drawn[i+1]*a+drawn[i+5]*b+drawn[j+1]*d+drawn[j+5]*e
	var wind:float=drawn[i+2]*a+drawn[i+6]*b+drawn[j+2]*d+drawn[j+6]*e
	return Vector2(lerpf(1.,(1.-.62*way)*(1.-smoothstep(.12,.42,fire)),body),
		body*(maxf(.0,wind-.502)*.150+minf(.0,wind-.502)*.036)*(1.-way)*(1.-smoothstep(.05,.3,fire)))

# --- prints nobody was seen making -------------------------------------------------------
# Old prints along the ways, so the first look at a village shows people live in it.
func _strew(plan):
	if wiped!=w.wiped:
		wiped=w.wiped
		strewn.clear()
	var rng=RandomNumberGenerator.new()
	var left=1300
	# Those of a scene leave with it.
	var tale=_tale()
	for way in plan.ways:
		var key=str(way[0].snapped(Vector2(.5,.5)))+str(way[1].snapped(Vector2(.5,.5)))
		if strewn.has(key) or way[2]<.1:continue
		strewn[key]=true
		rng.seed=hash(key)
		var long=way[0].distance_to(way[1])
		for lane in 3:
			# Two keep to the way, the third walks beside it.
			var gap=rng.randf_range(-.16,.16) if lane<2 else (way[2]+rng.randf_range(.20,.34))*(1. if rng.randf()<.5 else -1.)
			var foot=1.
			var from=rng.randf_range(.3,.8)
			while from<long-.3 and left>0:
				var k=from/long
				var q=way_point(way[0],way[1],k)
				var dir=(way_point(way[0],way[1],k+.02)-q).normalized()*(1. if lane%2 else -1.)
				var at=q+dir.orthogonal()*(gap+foot*.034+.05*sin(from*2.3))
				if rng.randf()<.86 and w.altitude(at)>.3 and !w.pressed(at):w.press(at,dir.angle()-foot*.07,w.OLD,tale,foot<.0)
				foot=-foot
				from+=.46
				left-=1

# Whoever is put down by a mission or a scene came from somewhere.
func _arrive():
	var staged=on_stage()
	var list=g.cinema.actors if staged else g.units
	if staged:
		for a in list:
			var id=a.get_instance_id()
			if a.get("boat")!=null or a.get("lift")>.05:continue
			if walked.has(id) and walked[id][0].distance_to(a.p)<1.7:
				walked[id][0]=a.p
				continue
			walked[id]=[a.p,Vector2(sin(a.yaw),cos(a.yaw))]
			_come(a.p,a.yaw,a.size>.38,a.size<.27,id,15)
		return
	if walked.size()>0:walked.clear()
	if g.state!="play" or seen.size()>4000:return
	for u in list:
		if seen.has(u.id):continue
		seen[u.id]=true
		if u.ship or u.garrison or u.moving or u.has("last_step") or u.air>.0:continue
		_come(u.p,u.yaw,u.hero,false,u.id)

# Who stands, kneels or sits in a scene, and the way each came from.
func stands()->Array:
	var out=[]
	if !on_stage():return out
	for a in g.cinema.actors:
		if a.moving or a.get("boat")!=null or a.get("lift")>.05 or w.altitude(a.p)<.28:continue
		var from=walked.get(a.get_instance_id())
		out.append([a.p,from[1]] if from and from[0].distance_to(a.p)<.1 else [a.p])
	return out

# Low plants and pebbles do not grow in a fire. They come back when it is gone.
var cleared={}
func _clear_plants(burning):
	for p in cleared.keys():
		if burning.has(p):continue
		var back=cleared[p]
		cleared.erase(p)
		for i in back:
			if i>=w.props.size() or cleared.values().any(func(x):return i in x):continue
			w.props[i].erase("scorched")
			w.position_prop(w.props[i])
	for p in burning:
		if cleared.has(p):continue
		var gone=[]
		var reach=HEAT*burning[p][0]*.92
		for i in w.props.size():
			var o=w.props[i]
			if absf(o.p.x-p.x)>2. or absf(o.p.y-p.y)>2. or !(o.small or o.kind==w.fern):continue
			if o.p.distance_to(p)<reach+.30*o.size:
				gone.append(i)
				o.scorched=true
				w.position_prop(o)
		cleared[p]=gone

# Pebbles and ferns do not stand on the floor of a house either (interiors.gd).
var roofed={}
func _clear_rooms(houses):
	var now={}
	for h in houses:now[h[0]]=h[1]*.72
	for p in roofed.keys():
		if now.has(p):continue
		for i in roofed[p]:
			if i<w.props.size() and w.props[i].erase("indoors"):w.position_prop(w.props[i])
		roofed.erase(p)
	for p in now:
		if roofed.has(p):continue
		var gone=[]
		for i in w.props.size():
			var o=w.props[i]
			if absf(o.p.x-p.x)>2. or absf(o.p.y-p.y)>2. or !(o.small or o.kind==w.fern):continue
			if o.p.distance_to(p)<now[p]+.12*o.size:
				gone.append(i)
				o.indoors=true
				w.position_prop(o)
		roofed[p]=gone

func _tale()->int:
	if !on_stage():return 0
	if !w.tales.has(STAGE):w.tales[STAGE]={}
	return STAGE

func _come(p,yaw,hero,small,id,steps=7):
	if w.altitude(p)<.28:return
	var tale=_tale() if !small and !hero else 0
	var kind=w.SMALL if small else (w.HERO if hero else (w.OLD if tale else w.BOOT))
	var wide=.026 if small else (.060 if hero else .040)
	# Nobody stands quite still in the cold: twice before, both feet stood elsewhere.
	# The prints under the feet themselves come from the feet (treads.gd).
	for i in 2:
		var turn=id*1.7+i*2.4
		var spot=p+Vector2.from_angle(turn)*(.25+.12*i)
		var ahead=Vector2.from_angle(PI*.5-yaw+.6*sin(turn*3.))
		for foot in [1.,-1.]:
			var at=spot+ahead.orthogonal()*foot*wide+ahead*foot*.02
			if w.altitude(at)>.28:w.press(at,ahead.angle()-foot*.12,kind,tale,foot<.0)
	var dir=Vector2(sin(yaw),cos(yaw))
	var gap=.22 if small else .31
	var bend=.16*sin(id*2.7)
	var at=p
	for i in steps:
		if i>0:
			var foot=1. if (i+id)%2 else -1.
			w.press(at+dir.orthogonal()*foot*wide*.8,dir.angle()-foot*.09,kind,tale,foot<.0)
			dir=dir.rotated(bend)
		at-=dir*gap
		if w.altitude(at)<.28:return
