extends RefCounted
# While a building or a craft is in hand, the ground where it may stand is drawn
# like a projection: a fine outline and a light pattern, and the ring of the piece
# itself at the pointer (build_shape.gd, build_light.gdshaderinc). It is only a
# picture for the player at this screen: it reads the match and never writes to
# it, draws no random numbers and is not saved.
#
# The answer is worked out on worker threads from a copy of the heights, with
# the very functions the click asks (plots.gd holds and level), for the middle of
# the building, every quarter metre. What only the game itself can answer, a
# berth or the way of a carpenter, is asked a little each frame.
const A=preload("res://catalogue.gd")
const Plots=preload("res://plots.gd")
const Links=preload("res://island_paths.gd")
const Village=preload("res://village.gd")
const Shape=preload("res://build_shape.gd")
const Looks=preload("res://looks.gd")
const N=256          # cells of the picture, a quarter metre each
const VIEW=18.       # how far round the camera, where a building may stand anywhere
const PAUSE=.3       # seconds between two looks at what has changed
const FADE_IN=.35
const FADE_OUT=.32
const BLEND=.4
const HARBOUR=Vector2i(9999,9999)
const BUDGET=300     # microseconds a frame for questions to the game
var g
var w
var mat
var holo=true        # look build_holo; off, the soft glow of before
var job=null
var task=-1
var crew=-1
var ground={}        # kind -> 1024x512 bytes: 0 not known, 1 good, 2 bad
var wipes={}         # kind -> changed areas its next job has to forget
var seen_occupied={}
var seen_many=-1
var seen_soil=-1
var seen_relief=-1
var moved=[]
var asked={}         # cell -> answer of the game itself
var asked_key=null
var fresh={}         # answers that still hold, the others are asked again
var queue=[]
var asked_new=0
var wait=.0
var last=null
var art=[null,null]  # the picture that goes and the one that comes
var origin=[Vector2.ZERO,Vector2.ZERO]
var front=1
var blend=1.
var alpha=.0
var open=99.         # seconds since the light began to open
var from=Vector2.ZERO
var hand=null        # the pointer, a little behind
var ring=null        # what waymarks.gd wants this frame: [place, radius, allowed]
var ring_at=[Vector2.ZERO,1.]
var ring_alpha=.0
var ring_yes=1.
var drawing:Image
var draw_us=0
var shown=""         # what the picture on the ground is about
var complete=false
var spots=PackedVector2Array()
var tip=[null,""]
var tick_us=0
var look_us=0
var debt=0           # time spent on questions, paid back over the next frames
var berths=[null,[]]
var scrub=[null,[]]

func _init(game):
	holo=Looks.on("build_holo")
	g=game
	w=g.world
	mat=w.sea_mat
	warm(w)
	w.changed_land.connect(func(area):moved.append(area))

# Once through everything the threads share while there is only one of them.
static var warmed=false
static func warm(world):
	if warmed:return
	warmed=true
	for kind in ["lodge","lookout"]:
		var j=Job.new()
		j.id=kind
		j.land=Plots.Land.new(world)
		j.origin=Vector2i((world.BASE*4.).round())-Vector2i(N/2,N/2)
		j.open.resize(N*N)
		j.found.resize(1)
		for i in 24:
			var c=Vector2i((Vector2.from_angle(i*2.4)*(12.+i*1.2)).round())+Vector2i(N/2,N/2)
			j.open[c.y*N+c.x]=2 if i%2 and kind=="lookout" else 1
			j.todo.append(c.y*N+c.x)
		j.measure(0)

func _notification(what):
	if what==NOTIFICATION_PREDELETE:
		if job:job.stop=true
		if task>=0:WorkerThreadPool.wait_for_task_completion(task)
		if crew>=0:WorkerThreadPool.wait_for_group_task_completion(crew)

static func fits(id)->bool:
	return A.ACTIONS.has(id) and A.ACTIONS[id].kind in ["build","lab","boat"]

# A scene begins: nothing of this may stay on the ground.
func drop():
	alpha=.0
	ring_alpha=.0
	ring=null
	if mat:
		mat.set_shader_parameter("plots_level",.0)
		mat.set_shader_parameter("plots_ring",Vector4.ZERO)

func tick(dt,on=true):
	var began=Time.get_ticks_usec()
	var id=g.armed if on and fits(g.armed) else ""
	poll()
	# While a spell moves the earth every place is refused, so the light goes too.
	var still:bool=w.edits.is_empty()
	if id!="":
		wait-=dt
		# A new building or new ground is looked at without a pause.
		if !moved.is_empty() or w.occupied.size()!=seen_many:wait=.0
		# One picture has settled before the next one comes.
		if wait<=.0 and job==null and still and !w.stale and (blend>=1. or shown!=id or alpha<=.0):
			if !survey(id):
				wait=PAUSE
				look(id)
			look_us=Time.get_ticks_usec()-began
		else:ask(id)
	else:wait=.0
	blend=minf(1.,blend+dt/BLEND)
	var goal=1. if id!="" and still and shown==id and g.can_arm(id)=="" else .0
	var old=alpha
	alpha=move_toward(alpha,goal,dt/(FADE_IN if goal>alpha else FADE_OUT))
	point(dt)
	if alpha>.0 or old>.0:
		if old<=.0:
			open=.0
			from=hand if hand!=null else g.focus
			mat.set_shader_parameter("plots_wet",1. if id=="skiff" else .0)
		else:open+=dt
		mat.set_shader_parameter("plots_front",Vector3(from.x,from.y,minf(99.,4.*open+30.*open*open)))
		mat.set_shader_parameter("plots_level",smoothstep(.0,1.,alpha))
		mat.set_shader_parameter("plots_blend",smoothstep(.0,1.,blend))
	elif id=="" and shown!="":shown=""
	tick_us=Time.get_ticks_usec()-began

# The pointer and the ring of the piece in hand.
func point(dt):
	if g.pointed!=null and (alpha>.0 or ring!=null):
		var far=(g.pointed-hand).length() if hand!=null else 99.
		hand=hand.lerp(g.pointed,1.-exp(-dt*14.)) if far<12. else g.pointed
		mat.set_shader_parameter("plots_hand",hand)
	elif alpha<=.0:hand=null
	if ring==null and ring_alpha<=.0:return
	if ring!=null:
		if ring_alpha<=.0:ring_yes=float(ring[2])
		ring_at=[ring[0],ring[1]]
		ring_yes=move_toward(ring_yes,float(ring[2]),dt*9.)
	ring_alpha=move_toward(ring_alpha,.0 if ring==null else 1.,dt*7.)
	ring=null
	var grown=smoothstep(.0,1.,ring_alpha)
	mat.set_shader_parameter("plots_ring",Vector4(ring_at[0].x,ring_at[0].y,ring_at[1]*(.86+.14*grown),grown))
	mat.set_shader_parameter("plots_yes",smoothstep(.0,1.,ring_yes))

# --- what has changed ---------------------------------------------------------

func forget(area:Rect2i):
	for kind in ground:
		if !wipes.has(kind):wipes[kind]=[]
		wipes[kind].append(area)

func compare():
	if seen_relief!=w.relief or (seen_soil!=w.soil and moved.is_empty()):
		ground.clear()
		wipes.clear()
	for area in moved:forget(Rect2i(area.position*2,area.size*2).grow(16))
	moved.clear()
	seen_relief=w.relief
	seen_soil=w.soil
	# The ground near a building does not give way when the next one is levelled.
	var now={}
	for pair in w.occupied:now[pair[0]]=pair[1]
	for p in now:
		if seen_occupied.get(p)!=now[p]:forget(around(p,now[p]+5.))
	for p in seen_occupied:
		if !now.has(p):forget(around(p,seen_occupied[p]+5.))
	seen_occupied=now
	seen_many=w.occupied.size()

static func around(p:Vector2,r:float)->Rect2i:
	var a=Vector2i(((p-Vector2(r,r))*4.).floor())
	return Rect2i(a,Vector2i.ONE*ceili(r*8.+1.))

# The berths round the camera, the plants of the quick match. Long lists take a
# frame of their own: true if this was it.
func survey(id)->bool:
	if id=="lodge" and !g.expedition and !g.testing:
		var here=[(g.BASE*.5).round()*2.,w.soil]
		if scrub[0]==here:return false
		scrub=[here,[]]
		for o in w.props:
			if !o.get("cleared",false) and absf(o.p.x-here[0].x)<36. and absf(o.p.y-here[0].y)<36.:scrub[1].append([o.p,1.3,.0])
		return true
	if id not in ["skiff","boatyard"]:return false
	var deep=g.fleet.deep
	var middle:Vector2=g.focus if id=="skiff" or g.testing or !g.village else g.village.homes[g.me]
	var now=[(middle*.5).round()*2.,deep.pressure]
	if berths[0]==now:return false
	berths=[now,[]]
	for k in deep.port_keys(now[0],42.,true):berths[1].append([deep.ports[k].sea,deep.ports[k].land,k])
	return true

# Everything the rules look at, copied. Discs are [middle, radius].
func look(id):
	compare()
	var item=A.ACTIONS[id]
	var lab:bool=g.testing
	var j=Job.new()
	j.id=id
	j.lab=lab
	j.holo=holo
	j.rule="lab" if item.kind=="lab" or (lab and id=="lodge" and !g.expedition) else ("quick" if item.kind=="build" and !g.expedition else item.kind)
	j.r=[.0,item.radius,Village.OUTPOST_RADIUS]
	var home:Vector2=g.village.homes[g.me] if g.village else g.BASE
	var middle:Vector2=home
	if j.rule=="lab" or lab:
		middle=g.focus
		j.zones=[[g.focus.snappedf(2.),.0,VIEW]]
	elif j.rule=="quick":j.zones=[[g.BASE,.0,11.]]
	elif id=="skiff":
		middle=g.focus
		j.zones=[[g.fleet.home[g.me],.0,21.]]
		for gate in g.gates:
			if g.tribes.holds(g.me,gate):j.zones.append([gate.p,.0,12.]) # not at the gate of an ally
	elif id=="airship":j.zones=[[g.fleet.home[g.me],.0,12.]]
	elif id=="lookout":
		j.zones=[[home,5.4,13.]]
		if home.distance_to(g.focus)>19.:middle=g.focus
	else:j.zones=[[home,.0,13. if id=="boatyard" else 11.]]
	if id=="lookout":
		j.room=g.village.lookout_count(g.me)<Village.LOOKOUT_LIMIT
		for i in g.gates.size():
			var free=g.tribes.holds(g.me,g.gates[i]) and !g.village.gate_post(i)
			j.gates.append([g.gates[i].p,free])
			if free:j.zones.append([g.gates[i].p,4.5,8.6])
	j.origin=Vector2i((middle*.5).round())*8-Vector2i(N/2,N/2)
	var centre=Vector2(j.origin+Vector2i(N/2,N/2))*.25
	var near=func(p):return absf(p.x-centre.x)<36. and absf(p.y-centre.y)<36.
	var gap={"build":.17,"lab":.07,"quick":1.5,"boat":1.02}[j.rule]
	# radius that goes with the building, or not
	var own=0. if j.rule in ["quick","boat"] else 1.
	for pair in w.occupied:
		if near.call(pair[0]):j.discs.append([pair[0],pair[1]+gap,own])
	if j.rule!="lab":
		for t in g.climate.woods:
			if j.rule!="quick" and !t.get("cleared",false) and near.call(t.p):j.discs.append([t.p,.25 if j.rule=="build" else sqrt(1.9),own])
	if j.rule=="quick":j.discs.append_array(scrub[1])
	if j.rule=="build":
		for lot in g.village.groves:
			if lot.reserve and near.call(lot.p):j.discs.append([lot.p,.57,1.])
	# Whoever only walks through is gone before the first post stands. Without
	# this rule every step in the village would crawl over the ground as a hole.
	var clear={"build":.13,"lab":.23,"quick":1.15,"boat":sqrt(1.32)}[j.rule]
	if id!="skiff":
		for u in g.units:
			if !u.ship and !walking(u) and near.call(u.p):j.discs.append([u.p,clear,own])
	for s in g.omens.settlers if g.omens else []:
		if s.state=="free" and near.call(s.p):j.discs.append([s.p,.29+(item.radius if own==.0 else .0),own])
	if id=="airship":
		for c in g.fleet.items:
			if near.call(c.p):j.discs.append([c.p,1.86,.0])
	j.land=Plots.Land.new(w)
	j.land.occupied=w.occupied.duplicate()
	j.shore=w.routes.shore
	if !lab and j.rule=="build":
		j.walkers=[home]
		for u in g.units:
			if u.team==g.me and u.role=="hand" and !u.ship:j.walkers.append(u.p)
	if id in ["skiff","boatyard"]:
		var deep=g.fleet.deep
		j.water=deep.wet_links.shore
		j.ports=berths[1]
	if id=="skiff" or j.rule=="quick":
		j.step=0 if id=="skiff" else 2
		var key=[id,w.revision,w.occupied.size(),seen_soil,g.fleet.deep.pressure if g.fleet else 0,w.lanes.size(),g.gates.map(g.tribes.gate_owner),
			g.fleet.items.filter(func(c):return c.phase=="idle").map(func(c):return Vector2i((c.p*2.).round())) if id=="skiff" else 0,lab]
		if key!=asked_key:
			if asked_key==null or asked_key[0]!=id or asked_key[-1]!=lab:asked.clear()
			asked_key=key
			fresh.clear()
		j.asked=asked.duplicate()
		if id=="skiff":
			# A boat needs a berth, one it can lie at, and a way home on foot.
			j.taken=[g.fleet.nearby_ports(0,true),g.fleet.nearby_ports(0,false)]
			var book=g.fleet.passage.ledger()
			j.ferry=book!=null and (book.is_empty() or book.boats.is_empty())
			j.slips=g.fleet.slips!=null
			# A click near the harbour of the story means the harbour.
			if book!=null:j.always=[[w.profile.cove,3.],[w.profile.harbour,2.]]
	var stamp=[id,lab,j.rule,j.zones,j.origin,j.gates,j.room,j.discs,w.revision,seen_soil,seen_relief,j.walkers.size(),asked_new,asked_key]
	if stamp==last and shown==id:return
	last=stamp
	# The array goes along and comes back with the job, so it is never copied.
	for kind in [id,"outpost"] if id=="lookout" else [id]:
		if ground.has(kind):
			j.ground[kind]=ground[kind]
			ground.erase(kind)
			j.wipes[kind]=wipes.get(kind,[])
			wipes.erase(kind)
		else:j.ground[kind]=PackedByteArray()
	job=j
	task=WorkerThreadPool.add_task(j.sift,false,"build glow")

static func walking(u)->bool:
	return u.moving or u.speed>.05

func poll():
	if job==null:return
	if task>=0:
		if !WorkerThreadPool.is_task_completed(task):return
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
		if job.stage==1:
			crew=WorkerThreadPool.add_group_task(job.measure,job.hands,job.hands,false,"build glow ground")
			return
		finish()
	elif crew>=0:
		if !WorkerThreadPool.is_group_task_completed(crew):return
		WorkerThreadPool.wait_for_group_task_completion(crew)
		crew=-1
		task=WorkerThreadPool.add_task(job.gather,false,"build glow picture")

func finish():
	var j=job
	job=null
	for kind in j.ground:ground[kind]=j.ground[kind]
	if j.id!=g.armed:
		last=null
		return
	queue=[]
	for at in j.ask:
		if !fresh.has(at) or !asked.has(at):queue.append(at)
	complete=queue.is_empty()
	# The nearest to the pointer is asked last out of the back of the list.
	if !queue.is_empty():
		var from=(g.pointed if g.pointed!=null else g.focus)*4.
		queue.sort_custom(func(a,b):return from.distance_squared_to(Vector2(a))>from.distance_squared_to(Vector2(b)))
	if j.id=="skiff":
		for at in asked:
			if !fresh.has(at) and at not in queue:queue.append(at)
	spots=j.spots
	tip=[null,""]
	var here=Vector2(j.origin)*.25
	draw_us=j.draw_us
	if art[front] and shown==j.id and origin[front]==here and art[front].get_meta("bytes")==j.picture:return
	front=1-front
	var image=j.drawing if holo else Image.create_from_data(N,N,false,Image.FORMAT_R8,j.picture)
	if art[front]:art[front].update(image)
	else:art[front]=ImageTexture.create_from_image(image)
	art[front].set_meta("bytes",j.picture)
	drawing=image
	origin[front]=here
	# From one picture to the next, unless there is none to see.
	blend=.0 if alpha>.0 else 1.
	shown=j.id
	mat.set_shader_parameter("plots_new",art[front])
	mat.set_shader_parameter("plots_old",art[1-front] if art[1-front] else art[front])
	mat.set_shader_parameter("plots_at",Vector4(origin[1-front].x,origin[1-front].y,here.x,here.y))
	mat.set_shader_parameter("plots_span",float(w.span))
	mat.set_shader_parameter("plots_blend",blend)
	mat.set_shader_parameter("plots_wet",1. if j.id=="skiff" else .0)

# Questions only the game can answer, a few each frame. The same ones the
# pointer asks when it is there.
func ask(id):
	debt=maxi(0,debt-BUDGET)
	if debt>0 or queue.is_empty() or shown!=id or !w.edits.is_empty():return
	var began=Time.get_ticks_usec()
	var most=0
	while !queue.is_empty():
		var t=Time.get_ticks_usec()
		if t-began+most>BUDGET:break
		var at=queue.pop_back()
		if id!="skiff":asked[at]=g.construction==null or g.construction.preview(Vector2(at)*.25)==""
		elif at==HARBOUR:asked[at]=g.fleet.plan(w.profile.harbour,id)[0]!=null
		else:
			# Cells of the picture are twice as fine as those of the sea chart.
			var port=g.fleet.deep.ports.get(at/2)
			asked[at]=port!=null and g.fleet.slips.usable(port)
			# The next picture tells whether its neighbours still matter.
			if asked[at]:queue=queue.filter(func(k):return Vector2(k-at).length_squared()>400.)
		fresh[at]=true
		asked_new+=1
		most=maxi(most,Time.get_ticks_usec()-t)
	debt=Time.get_ticks_usec()-began

# --- the line of text ---------------------------------------------------------

# Where nothing near the pointer is free, say where it is.
func hint(p,why:String)->String:
	var id=g.armed
	if why=="" or p==null or shown!=id or !fits(id) or !w.edits.is_empty() or g.can_arm(id)!="":return why
	var key=[id,Vector2i((p*2.).round()),why,spots.size(),complete,snappedf(g.bearing,.2)]
	if tip[0]==key:return tip[1]
	tip=[key,why]
	var best=null
	var d=INF
	for q in spots:
		var far=p.distance_squared_to(q)
		if far<d:
			d=far
			best=q
	var sea:bool=id=="skiff"
	if best==null:
		if !complete:return why
		if g.testing:tip[1]="Nothing in view fits it. Move the camera."
		elif sea:tip[1]="No free beach for a boat near the village."
		elif id=="boatyard":tip[1]="No free beach for a boatyard near the hearth."
		elif g.expedition and A.allowed("terrace") and !(g.get("mission") and g.mission.why("terrace")!=""):tip[1]="No free level ground in reach. Flatten Land makes some."
		else:tip[1]="No free level ground in reach."
	elif d>16.:
		var way=g.cam.global_basis.inverse()*(w.spot(best)-w.spot(p))
		var where=("to the right" if way.x>.0 else "to the left") if absf(way.x)>absf(way.y)+absf(way.z)*.5 else ("further up" if way.y-way.z>.0 else "further down")
		tip[1]="Not here. Free %s %d steps %s."%["water" if sea else "ground",roundi(sqrt(d)),where]
	return tip[1]

# --- off the main thread ------------------------------------------------------

class Job extends RefCounted:
	var id:String=""
	var rule=""
	var lab=false
	var holo=true
	var stop:bool=false
	var stage=0
	var r=[]
	var zones=[]
	var gates=[]
	var room=true
	var discs=[]
	var walkers=[]
	var always=[]
	var ports=[]
	var asked={}
	var taken=[]
	var ferry=false
	var slips=true
	var step=0
	var origin:Vector2i=Vector2i.ZERO
	var land:Plots.Land
	var shore
	var water
	var ground={}
	var wipes={}
	var open:PackedByteArray=PackedByteArray()   # 0 no, 1 may be, 2 may be as an outpost
	var todo:PackedInt32Array=PackedInt32Array()
	var found:Array=[]
	var hands:int=1
	var box=Rect2i()
	var picture=PackedByteArray()  # the answer, for the tests and the line of text
	var drawing:Image              # what is seen of it
	var draw_us=0
	var spots=PackedVector2Array()
	var ask=[]

	static func slot(x:int,y:int)->int:
		return (clampi(y+256,0,511)<<10)+((x+512)&1023)

	# First what costs little: distance, buildings, trees, people.
	func sift():
		open.resize(N*N)
		for zone in zones:
			var a=((zone[0]-Vector2.ONE*zone[2])*4.).ceil()
			var b=((zone[0]+Vector2.ONE*zone[2])*4.).floor()
			var area=Rect2i(Vector2i(a)-origin,Vector2i(b-a)+Vector2i.ONE).intersection(Rect2i(0,0,N,N))
			if !area.has_area():continue
			box=box.merge(area) if box.has_area() else area
			var small:float=zone[1]*zone[1]
			var large:float=zone[2]*zone[2]
			for y in range(area.position.y,area.end.y):
				for x in range(area.position.x,area.end.x):
					var d=(Vector2(origin.x+x,origin.y+y)*.25).distance_squared_to(zone[0])
					if d>=small and d<=large:open[y*N+x]=1
		if id=="lookout":posts()
		for disc in discs:
			var reach:float=disc[1]+disc[2]*r[1]
			var lim=[.0,reach*reach,pow(disc[1]+disc[2]*r[2],2.)]
			var mid:Vector2=disc[0]*4.-Vector2(origin)
			for y in range(maxi(box.position.y,ceili(mid.y-reach*4.)),mini(box.end.y,floori(mid.y+reach*4.)+1)):
				for x in range(maxi(box.position.x,ceili(mid.x-reach*4.)),mini(box.end.x,floori(mid.x+reach*4.)+1)):
					var i=y*N+x
					if open[i] and Vector2(x,y).distance_squared_to(mid)*.0625<lim[open[i]]:open[i]=0
		for kind in ground:
			var bank=ground[kind]
			ground[kind]=null
			if bank.is_empty():bank.resize(1024*512)
			for area in wipes.get(kind,[]):
				for y in range(area.position.y,area.end.y):
					for x in range(area.position.x,area.end.x):bank[slot(x,y)]=0
			ground[kind]=bank
		if id=="skiff":pass
		elif id=="airship":
			for i in cells():
				if open[i] and !basket(at(i)):open[i]=0
		else:
			for i in cells():
				if open[i] and ground[name_of(i)][slot(origin.x+i%N,origin.y+i/N)]==0:todo.append(i)
		if todo.is_empty() or stop:
			gather()
			return
		hands=clampi(OS.get_processor_count()/4,1,4)
		found.resize(hands)
		stage=1

	func cells()->Array:
		var out=[]
		for y in range(box.position.y,box.end.y):
			for x in range(box.position.x,box.end.x):
				if open[y*N+x]:out.append(y*N+x)
		return out

	func at(i:int)->Vector2:
		return Vector2(origin.x+i%N,origin.y+i/N)*.25

	func name_of(i:int)->String:
		return "outpost" if open[i]==2 else id

	# village.outpost_gate and lookout_room.
	func posts():
		for i in cells():
			var p=at(i)
			var best=null
			var radius=8.6
			for gate in gates:
				var d=p.distance_to(gate[0])
				if d>=4.5 and d<=radius:
					best=gate
					radius=d
			if best==null:open[i]=int(room)
			else:open[i]=2 if best[1] else 0

	# The ground itself, shared out among a few threads. Types everywhere, see plots.gd.
	func measure(part:int)->void:
		var mine:Plots.Land=Plots.Land.new(Copy.new(land))
		var out:PackedByteArray=PackedByteArray()
		var i:int=part
		var count:int=todo.size()
		while i<count and !stop:
			var c:int=todo[i]
			var small:bool=open[c]==2
			var kind:String="lookout" if small else id
			var size:float=Village.OUTPOST_SCALE if small else 1.
			var p:Vector2=Vector2(origin.x+c%N,origin.y+c/N)*.25
			out.append(1 if Plots.holds(mine,p,kind,size) or !Plots.level(mine,p,kind,size).is_empty() else 2)
			i+=hands
		found[part]=out

	func gather():
		stage=2
		if stop:return
		for part in found.size():
			var out=found[part]
			for n in out.size():
				var c=todo[part+n*hands]
				ground[name_of(c)][slot(origin.x+c%N,origin.y+c/N)]=out[n]
		var links=Links.new()
		links.shore=shore
		var starts=[]
		for p in walkers:
			var cell=near_open(links,p,12)
			if cell!=null:links.remember(cell)
		var berths=ports.filter(func(port):return links.open(Vector2i((port[1]*2.).round())) and floats(port[2])) if id=="boatyard" else []
		if id=="skiff":beaches(links)
		for c in cells():
			var p=at(c)
			if id not in ["skiff","airship"] and ground[name_of(c)][slot(origin.x+c%N,origin.y+c/N)]!=1:open[c]=0
			elif rule=="quick" and land.altitude(p)<.52:open[c]=0
			elif rule=="build" and !lab and !reached(links,p):open[c]=0
			elif id=="boatyard" and !berth(p,berths):open[c]=0
		if step:lattice()
		paint()
		var began=Time.get_ticks_usec()
		if holo:drawing=Shape.field(open,N,box)
		draw_us=Time.get_ticks_usec()-began

	# Globe.nearest.
	func near_open(links,p:Vector2,most:int):
		var from=Vector2i((p*2.).round())
		if links.open(from):return from
		var best=null
		var dist=INF
		for y in range(-most,most+1):
			for x in range(-most,most+1):
				var cell=from+Vector2i(x,y)
				if cell.y<-124 or cell.y>123 or cell.x<-254 or cell.x>253 or !links.open(cell):continue
				var d=p.distance_squared_to(Vector2(cell)*.5)
				if d<=dist:
					dist=d
					best=cell
		return best

	func reached(links,p:Vector2)->bool:
		var cell=near_open(links,p,5)
		if cell==null:return false
		var i=links.packet(cell.x,cell.y)
		var bit=1<<(cell.x&31)
		for region in links.components:
			if region[i]&bit:return true
		return false

	# Waters.launchable: no pocket behind a causeway.
	func floats(k:Vector2i)->bool:
		var seen={k:true}
		var edge=[k]
		var next=0
		while next<edge.size():
			var p=edge[next]
			next+=1
			for o in [Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0),Vector2i(0,-1)]:
				var n=p+o
				if seen.has(n) or water[((n.y+128)<<4)+((n.x+256)>>5)]&(1<<(n.x&31))==0:continue
				seen[n]=true
				edge.append(n)
				if edge.size()>=12:return true
		return false

	# Boatyard.shore.
	func berth(p:Vector2,berths:Array)->bool:
		for i in 12:
			var way=Vector2.from_angle(i*TAU/12.)
			var q=p+way*3.4
			if land.altitude(q)<-.05 and land.altitude(p+way*2.4)<.35:
				for port in berths:
					if q.distance_squared_to(port[0])<=3.8*3.8:return true
				return false
		return false

	# Fleet.dry, what is left of it after the discs.
	func basket(p:Vector2)->bool:
		var h:float=land.altitude(p)
		if h<.33 or !dry(p):return false
		for i in 8:
			var q=p+Vector2.from_angle(i*PI*.25)*.66
			if !dry(q) or absf(land.altitude(q)-h)>.38:return false
		return true

	func dry(p:Vector2)->bool:
		var c=Vector2i((p*2.).round())
		return shore[((c.y+128)<<4)+((c.x+256)>>5)]&(1<<(c.x&31))!=0

	# Fleet.plan for a boat, seen from the berths: which of them would do, and from
	# how far each can be ordered.
	func beaches(links):
		var dry0=ports.filter(func(port):return links.open(Vector2i((port[1]*2.).round())))
		var free=dry0.filter(func(port):return floats(port[2]))
		# Waters.shore looks at the 32 nearest that are not taken, no further.
		var row=[]
		var clear=[]
		for list in taken:
			var not_taken=func(port):return !list.any(func(q):return q.distance_squared_to(port[0])<3.05)
			row.append(dry0.filter(not_taken))
			clear.append(free.filter(not_taken))
		var close0=reach(free,3.8)
		var out=PackedByteArray()
		out.resize(N*N)
		for n in zones.size():
			var one=clear[0]
			var two=clear[1]
			if !lab:
				# The crew walks there from the hearth, or from a gate that is held.
				var home=near_open(links,zones[n][0],5)
				links.components.clear()
				if home!=null:links.remember(home)
				var walk=func(port):return home!=null and reached(links,port[1])
				one=one.filter(walk)
				two=two.filter(walk)
			var kept={}
			for port in one:kept[port[2]]=true
			var bad=reach(row[0].filter(func(port):return !kept.has(port[2])),3.8)
			var good=one.filter(func(port):return !slips or asked.get(port[2]*2)==true)
			var first=reach(two,3.8)
			var berths0=first if ferry or !slips else reach(good,9.)
			var bare=[]
			for i in cells():
				if out[i]:continue
				var p=at(i)
				if supply(p)!=n or land.altitude(p)>.42:continue
				var yes=first[i]>0
				if yes and bad[i]>=32:yes=among(p,row[0],one,3.8) or among(p,row[1],two,3.8)
				if !yes and !(close0[i] and among(p,row[0],one,9.)):continue
				if berths0[i]:out[i]=1
				elif posmod(i%N,4)==0 and posmod(i/N,4)==0:bare.append(p)
			# One good berth serves all the water round it, so only ask where none is known.
			if slips and !ferry:
				for port in one:
					var k=port[2]*2
					if !asked.has(k) and bare.any(func(p):return p.distance_squared_to(port[0])<=81.):ask.append(k)
		for disc in always:
			if HARBOUR not in ask:ask.append(HARBOUR)
			var there=reach([disc],disc[1],true)
			for i in cells():
				if there[i]:out[i]=int(asked.get(HARBOUR)==true)
		for i in N*N:
			if !out[i]:open[i]=0

	func among(p:Vector2,row:Array,good:Array,most:float)->bool:
		var near=row.filter(func(port):return p.distance_squared_to(port[0])<=most*most)
		near.sort_custom(func(a,b):
			var x=p.distance_squared_to(a[0])
			var y=p.distance_squared_to(b[0])
			return x<y if x!=y else (a[2].y<b[2].y if a[2].y!=b[2].y else a[2].x<b[2].x))
		return near.slice(0,32).any(func(port):return port in good)

	func supply(p:Vector2)->int:
		for n in zones.size():
			if p.distance_to(zones[n][0])<=zones[n][2]:return n
		return -1

	func reach(list:Array,most:float,inside=false)->PackedByteArray:
		var out=PackedByteArray()
		out.resize(N*N)
		var lim=most*most*16.-(.001 if inside else .0)
		for one in list:
			var mid:Vector2=one[0]*4.-Vector2(origin)
			for y in range(maxi(box.position.y,ceili(mid.y-most*4.)),mini(box.end.y,floori(mid.y+most*4.)+1)):
				# A row of a disc is one run.
				var half=sqrt(maxf(.0,lim-(y-mid.y)*(y-mid.y)))
				for x in range(maxi(box.position.x,ceili(mid.x-half)),mini(box.end.x,floori(mid.x+half)+1)):out[y*N+x]=mini(255,out[y*N+x]+1)
		return out

	# The game answers every half metre. It hardly ever says no here, so a place is
	# green until it does.
	func lattice():
		var before=open.duplicate()
		for y in range(box.position.y,box.end.y):
			for x in range(box.position.x,box.end.x):
				var i=y*N+x
				if !before[i]:continue
				var gx=origin.x+x
				var gy=origin.y+y
				var x0=gx-posmod(gx,step)
				var y0=gy-posmod(gy,step)
				var good=true
				for cy in [y0] if y0==gy else [y0,y0+step]:
					for cx in [x0] if x0==gx else [x0,x0+step]:
						if asked.get(Vector2i(cx,cy))==false:good=false
				if !good:open[i]=0
				if x0==gx and y0==gy:ask.append(Vector2i(gx,gy))

	# Full in the middle of a free place, less towards its edge, nothing at all
	# where the answer would be no.
	func paint():
		var far=PackedByteArray()
		far.resize(N*N)
		var edge=8 if id=="skiff" else (6 if lab else 4)
		var least=.10 if id=="skiff" else .34
		var most=edge+2
		for y in range(maxi(1,box.position.y),mini(N-1,box.end.y)):
			for x in range(maxi(1,box.position.x),mini(N-1,box.end.x)):
				var i=y*N+x
				if open[i]:far[i]=mini(most,1+mini(mini(far[i-1],far[i-N]),mini(far[i-N-1],far[i-N+1])))
		for y in range(mini(N-1,box.end.y)-1,maxi(1,box.position.y)-1,-1):
			for x in range(mini(N-1,box.end.x)-1,maxi(1,box.position.x)-1,-1):
				var i=y*N+x
				if open[i]:far[i]=mini(far[i],1+mini(mini(far[i+1],far[i+N]),mini(far[i+N+1],far[i+N-1])))
		picture.resize(N*N)
		var best={}
		for i in N*N:
			if !far[i]:continue
			picture[i]=roundi(255.*lerpf(least,1.,smoothstep(.0,float(edge),far[i]-.5)))
			var block=(i/N/6)*100+(i%N)/6
			if far[i]>best.get(block,[0,0])[0]:best[block]=[far[i],i]
		for block in best:spots.append(at(best[block][1]))

# Plots.Land reads these names from the world.
class Copy extends RefCounted:
	var R:float
	var latitude_cap:float
	var occupied:Array
	var _samples:PackedFloat32Array
	func _init(l):
		R=l.R
		latitude_cap=l.latitude_cap
		occupied=l.occupied
		_samples=l.samples
