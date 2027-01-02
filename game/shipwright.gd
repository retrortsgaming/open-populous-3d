extends RefCounted
# How a skiff comes into the world. In a finished boatyard close by it is built on
# the cradle, keel first, and runs down the way into the water. Without a yard it
# takes shape on skids on the sand, as near to its berth as the shore allows, and is
# pushed in. Where no beach will do, it is put together in the shallows of its berth.
#
# To the rules the boat stands where it is built (c.p) and has its berth as goal (c.dst)
# until it slides. Then it lies at the berth. How far the work is stands in c.raise, see
# raising.gd: a match saved in between goes on building at the same place, one saved on
# the short way to the berth has the boat there. Until it floats fleet.afloat() is false
# and nobody boards or sails it. The hull moves on the 40 Hz clock of the match, so a
# launch is the same on every machine.
# The paints that let it grow are in launch_paint.gd, the line over the water in
# launch_course.gd, splash in launch_wash.gd, foam along her and behind in boat_wake.gd.
const Yard=preload("res://boatyard.gd")
const S=Yard.HULL
const G_PULL=5.6           # weight of the hull on the way, metres a second squared
const RUB=.055             # tallow on the skids
const TALL=.62
const SWELL=.13           # a moored hull goes this much lower in the trough of a wave
const Paint=preload("res://launch_paint.gd")
const Course=preload("res://launch_course.gd")
const Wash=preload("res://launch_wash.gd")
const HALF=Course.HALF
const SLAM=3.              # a plank that comes down on the water is thrown back this hard
# The lines of the skiff, measured on models/skiff.glb: along the file's x the keel,
# the rail, and the half beam at eight heights between them (FS). The carved end comes
# first there and leads at sea: girth() and the stations are told places on the boat.
const XS=[-.775,-.725,-.675,-.625,-.575,-.525,-.475,-.425,-.325,-.225,-.125,.025,.175,.275,.375,.475,.575,.675,.725,.775,.825,.875,.925]
const KEEL=[-.558,-.593,-.615,-.627,-.635,-.64,-.642,-.644,-.647,-.648,-.649,-.649,-.649,-.647,-.642,-.633,-.619,-.595,-.577,-.555,-.53,-.485,-.414]
const RAIL=[-.238,-.268,-.313,-.343,-.367,-.382,-.393,-.401,-.411,-.416,-.419,-.421,-.419,-.417,-.415,-.411,-.405,-.394,-.383,-.364,-.339,-.306,-.24]
const BEAM=[.043,.058,.080,.094,.107,.119,.128,.135,.148,.156,.161,.161,.158,.152,.143,.131,.113,.091,.078,.063,.047,.028,.015]
const FS=[.0,.1,.25,.5,.75,1.]
const FULL=[.18,.62,.81,.945,.99,1.]
const LONG=10.5           # further than this from the berth no beach is used
const RIGGED=3.45         # everything aloft is up this long after the hull floats
const STAGES={
	# begin and end of each job. The steps are told in seconds of a fast build; how long
	# it really takes is in raising.gd, and rate below is one over the other.
	"yard":{"cloth":[.1,1.05],"ribs":[.0,.9],"stem":[.5,1.35],"planks":[.8,3.35],"floor":[2.5,3.1],"seats":[2.9,3.65],"rail":[3.25,3.95],"fit":[3.6,4.2],"go":4.5},
	"sand":{"cloth":[.0,.1],"skids":[.0,.62],"ribs":[.42,1.5],"stem":[1.15,1.85],"planks":[1.35,3.05],"floor":[2.45,2.9],"seats":[2.7,3.2],"rail":[2.9,3.4],"fit":[3.1,3.55],"go":3.85}}

var fleet
var g
var w
var live={}       # craft id -> everything about its launch
var yards={}      # site id -> a shed that is not at rest
var course        # finds the line over the water
var wash          # splash and foam
var known={}      # yard id -> which berths its way serves
var firm={}       # port -> whether a hull lies well there
var ghosts=[]     # people who step back from a boat they were called away from
var strokes=0     # blows of the villagers, and how far off the planks the worst was
var miss=.0
static var hull_mesh
static var programs={}
static var loud=OS.get_cmdline_user_args().has("lost")
var stations=[]   # [along, below the water line, weight] of the keel, in metres
var trim=.0
var carried=.0    # how much of the keel is wet when the hull lies still
var sand_id=-1
var paid=0

static func wanted()->bool:
	return Yard.boats_built() and ResourceLoader.exists("res://models/skiff_build.glb")

func _init(system):
	fleet=system
	g=fleet.g
	w=g.world
	Paint.boot(g)
	hull_mesh=Paint.hull_mesh
	programs=Paint.programs
	course=Course.new(self)
	wash=Wash.new(g)
	var load0=.0
	for i in range(XS.size()-1,-1,-1):
		var row=[(Yard.AHEAD-XS[i])*S.x,(KEEL[i]+Yard.LIFT)*S.y,BEAM[i]]
		stations.append(row)
		load0+=maxf(.0,-row[1])*row[2]
	for row in stations:
		row[2]*=G_PULL/load0
		trim+=maxf(.0,-row[1])*row[2]*row[0]
		if row[1]<.0:carried+=row[2]

static func prime(game,stack):
	if !wanted():return
	Paint.prime(game,stack)
	Wash.prime(stack)

# Half beam and height over the keel, metres, at one spot of the hull.
static func girth(x:float,f:float)->Vector2:
	x=Yard.AHEAD-x
	var i=0
	while i<XS.size()-2 and x>XS[i+1]:i+=1
	var t=clampf((x-XS[i])/(XS[i+1]-XS[i]),.0,1.)
	var j=0
	while j<FS.size()-2 and f>FS[j+1]:j+=1
	var u=clampf((f-FS[j])/(FS[j+1]-FS[j]),.0,1.)
	var keel=lerpf(KEEL[i],KEEL[i+1],t)
	var rail=lerpf(RAIL[i],RAIL[i+1],t)
	return Vector2(lerpf(BEAM[i],BEAM[i+1],t)*lerpf(FULL[j],FULL[j+1],u)*S.z,(lerpf(keel,rail,f)-KEEL[11])*S.y)

# ---- the order -----------------------------------------------------------

var only_sea=false     # film and trials: look at that way in alone
func begin(c)->bool:
	if !g.craft.meshes.has("keel_ribs"):return false
	var clock=Time.get_ticks_usec()
	var looks=course.tried
	var L=from_yard(c) if !only_sea else null
	if L==null and !only_sea:L=from_sand(c,9.)
	if L==null and !only_sea:L=from_sand(c,16.)
	if only_sea:L=from_sea(c)
	if L==null and near_boats(c):
		# Between boats that lie close together: slowly past them, but never through one.
		course.apart=.84
		L=from_sand(c,9.)
		course.apart=Course.APART
	if L==null:L=at_berth(c)
	fleet.art.create(c,L.mode=="come")
	enter(c,L)
	# Trials: which way each boat came and what the order cost.
	if loud:print("LAUNCH side ",c.team," ",L.mode," at ",c.p," over ",snappedf(L.course.length,.1) if L.has("course") else 0," m, ms ",(Time.get_ticks_usec()-clock)/1000," looks ",course.tried-looks)
	return true

func enter(c,L):
	if L.mode!="come":dress(c,L)
	live[c.id]=L
	L.berth=c.p
	L.spot=c.p
	L.last=pose_of(L)
	L.now=L.last
	if L.mode!="come":
		if !c.has("raise"):fleet.raising.order(c)
		stand(c,L)
		if L.mode!="berth":
			hands(c,L)
			step_aside(L)
		paint(L,.0)
	else:c.erase("raise")
	fleet.art.display(c)

# From now on she is hit, repaired and looked for where she stands.
func stand(c,L):
	L.t=c.raise.t*L.plan.go
	c.raise.way=L.mode
	c.raise.site=L.site
	for key in ["foot","dir"]:
		if L.has(key):c.raise[key]=L[key]
	c.dst=L.berth
	c.p=L.now.p
	c.alt=maxf(.0,L.now.lift)
	L.spot=c.p

# The last blow is struck: she is on her way to the berth.
func leave_stocks(c,L):
	c.erase("raise")
	c.p=L.berth
	c.dst=null
	c.alt=.0
	L.spot=c.p

# A loaded match: the same boat on the same stocks, as far as she was.
func again(c):
	var r=c.raise
	c.p=c.dst
	c.dst=null
	var L=null
	if r.way=="yard":L=from_yard(c,r.site)
	elif r.way=="sand" and r.has("foot"):
		var spot=try_beach(c,r.foot,r.dir,[],[])
		if spot!=null:
			spot.foot=r.foot
			spot.dir=r.dir
			L=on_sand(c,spot)
			if L.weeds:mow(L.weeds,.0,true)
	if L==null and r.way!="berth":L=from_sand(c,9.)
	if L==null:L=at_berth(c)
	enter(c,L)

func near_boats(c)->bool:
	return fleet.items.any(func(o):return o.id!=c.id and !o.air and o.p.distance_squared_to(c.p)<200.)

func blank(c,mode)->Dictionary:
	var plan=STAGES.get(mode,STAGES.sand)
	return {"id":c.id,"mode":mode,"plan":plan,"phase":"build","t":.0,"float_t":-1.,"side":c.team,"crew":[],"beat":.35,"strokes":0,
		"z":.0,"y":.0,"a":.0,"vz":.0,"vy":.0,"va":.0,"s":.0,"v":.0,"turn":.0,"wet":.0,"calm":.0,"splash":0,"site":0,"rate":1.,"span":.0,"held":.0,"low":.0}

# ---- 1. on the cradle of a yard ------------------------------------------------

func from_yard(c,only=0):
	var best=null
	for s in Yard.yards(g,c.team):
		if only and s.id!=only:continue
		if s.has("frame_done") or yards.has(s.id) and yards[s.id].busy:continue
		var v=g.village.visuals.get(s.id)
		if !v or !is_instance_valid(v.node) or !v.node.has_meta("way") or !v.node.has_node("Ribs"):continue
		if s.p.distance_to(c.p)>17.:continue
		var pose=v.node.transform
		var way=v.node.get_meta("way")
		var out=way.far+2.1
		var line=course.plan(c,pose,out)
		if line==null:
			if loud:print("GLIDE ",course.lost)
			continue
		if best==null or line.length<best.course.length:best={"site":s,"node":v.node,"way":way,"out":out,"course":line,"pose":pose}
	if best==null:return null
	var L=blank(c,"yard")
	L.site=best.site.id
	L.frame=best.pose
	L.tops=best.way.tops
	L.edge=best.way.far
	L.out=best.out
	L.course=best.course
	survey(L,-2.4,L.out+2.6)
	L.z=Yard.CRADLE
	L.y=Yard.KEEL+.012+.098*S.y
	var y=yard_of(best.site,best.node)
	y.busy=true
	L.ribs_there=y.grown>=1.
	y.grown=0.
	y.ribs.visible=false
	best.node.set_meta("drawn",true)
	return L

func yard_of(s,node)->Dictionary:
	if !yards.has(s.id):
		yards[s.id]={"node":node,"busy":false,"grown":1.,"drawn":.0,"wait":.0,"lean":.0,"lean_goal":.0,"p":s.p,"side":s.team,
			"awning":node.get_node("Awning"),"hang":node.get_node("Awning").position.y,"ribs":node.get_node("Ribs"),"shores":Yard.SHORES.size()}
	return yards[s.id]

# Heights along the middle of the way, sampled once: the sea and the bed.
func survey(L,from,to):
	L.z0=from
	L.sea=PackedFloat32Array()
	L.bed=PackedFloat32Array()
	var back=L.frame.affine_inverse()
	var n=int((to-from)/.125)+2
	for i in n:
		var p=Yard.over_sea(w,L.frame,back,.0,from+i*.125)
		var up=w.up(p)
		L.sea.append((back*(up*w.R)).y)
		L.bed.append((back*(up*(w.R+w.altitude(p)))).y)

static func sample(row:PackedFloat32Array,z:float,from:float)->float:
	var k=clampf((z-from)*8.,.0,row.size()-1.001)
	var i=int(k)
	return lerpf(row[i],row[i+1],k-i)

# The line the keel runs on: straight from skid to skid. Beyond its end, nothing.
static func top_at(tops:PackedVector2Array,z:float,slope=false)->float:
	if z>tops[-1].x:return -99. if !slope else .0
	var i=1
	while i<tops.size()-1 and z>tops[i].x:i+=1
	var a=tops[i-1]
	var b=tops[i]
	if slope:return (b.y-a.y)/maxf(b.x-a.x,.001)
	return lerpf(a.y,b.y,clampf((z-a.x)/maxf(b.x-a.x,.001),.0,1.))

# ---- 2. on the sand -----------------------------------------------------------

# The shore side of a berth where the hull, lying along it, is clear of the bed.
func clear_dock(sea,land):
	var least=grounded(sea,land)
	if least<=-SWELL:return land
	var best=land
	for n in fleet.deep.reach:
		var other=sea+Vector2(n)*.5
		var h=w.altitude(other)
		if h<.14 or h>.82 or !w.passable(other):continue
		var deep=grounded(sea,other)
		if deep<least-.01:
			least=deep
			best=other
		if deep<=-SWELL:break
	return best

# Where a new boat is to lie: well off the bed and off the ways, a hull's length
# from every other, and where a yard stands near, one that its way serves. The
# nearest such place to where the player points. If there is none, the rules of
# before hold: any berth is better than none.
func berth(p,first,side:int,walk):
	var taken=fleet.nearby_ports()
	# The first boat of a crossing has its place in the story, later ones do not.
	var book=fleet.passage.ledger() if !side else null
	var ferry=book!=null and (book.is_empty() or book.boats.is_empty())
	var row=[]
	for s in Yard.yards(g,side):
		if s.p.distance_to(first.sea)>17.:continue
		var v=g.village.visuals.get(s.id)
		if v and is_instance_valid(v.node) and v.node.has_meta("way") and v.node.has_node("Ribs"):row.append([s.p.distance_squared_to(first.sea),s,v.node])
	row.sort_custom(func(a,b):return a[0]<b[0])
	var boats=course.others(-1)
	var good=func(port):return sound(port) and roomy(port,boats)
	for one in row.slice(0,2):
		# Where the yard also mends her, if there is such a place.
		for reach in [Yard.REACH-.05,99.]:
			for r in ([3.8] if ferry else [3.8,8.]):
				var port=fleet.deep.shore(p,r,null,true,walk,taken,false,func(port):return (reach>90. or Yard.near(g,one[1],port.sea,reach)) and good.call(port) and serves(port,one[1],one[2]))
				if port!=null:return port
	if good.call(first):return first
	for r in ([3.8] if ferry else [3.8,6.,9.]):
		var port=fleet.deep.shore(p,r,null,true,walk,taken,false,good)
		if port!=null:return port
	# No free place for a whole new course: at least never inside a boat that lies there.
	var bare=func(port):return bare_berth(port,boats)
	if bare.call(first):return first
	for r in ([3.8] if ferry else [3.8,9.]):
		var port=fleet.deep.shore(p,r,null,true,walk,taken,false,bare)
		if port!=null:return port
	return first if ferry and !crosses(first) else null

func bare_berth(port,boats)->bool:
	var h=fleet.dock_angle({"air":false,"dock":clear_dock(port.sea,port.land),"p":port.sea})
	return sound(port) and course.free_of(boats,port.sea,h,.84) and unpassed(port,h,.84) and (boats.is_empty() or course.leads_out(port.sea,boats))
# Whether berth() can end here, for the green water (build_glow.gd).
func usable(port)->bool:
	if !sound(port):return false
	var boats=course.others(-1)
	return roomy(port,boats) or bare_berth(port,boats)

# These two answer the same until the ground or a building changes.
func fresh(port,shelf:Dictionary):
	var now=[w.revision,w.lanes.size(),fleet.deep.pressure]
	if shelf.get("now")!=now:
		shelf.clear()
		shelf.now=now
	return shelf.get(port.key)

func serves(port,s,node)->bool:
	if !known.has(s.id):known[s.id]={}
	var shelf=known[s.id]
	var yes=fresh(port,shelf)
	if yes==null:
		var c={"id":-9,"p":port.sea,"dock":clear_dock(port.sea,port.land),"air":false,"heading":.0,"team":s.team}
		yes=course.plan(c,node.transform,node.get_meta("way").far+2.1,[])!=null
		shelf[port.key]=yes
	return yes

# A berth no new boat could be brought to while the others lie as they do.
var shunned={}
func shun(sea):
	shunned[Vector2i((sea*2.).round())]=g.elapsed

func sound(port)->bool:
	if !shunned.is_empty():
		var since=shunned.get(Vector2i((port.sea*2.).round()))
		if since!=null and g.elapsed-since<25. and g.elapsed>=since:return false
	var yes=fresh(port,firm)
	if yes==null:
		var land=clear_dock(port.sea,port.land)
		yes=grounded(port.sea,land)<=-SWELL and !crosses(port) and course.approach(port.sea,fleet.dock_angle({"air":false,"dock":land,"p":port.sea}))
		firm[port.key]=yes
	return yes

# A whole hull at this berth touches no other, and none that is still on its way
# has to pass through it.
func roomy(port,boats)->bool:
	var h=fleet.dock_angle({"air":false,"dock":clear_dock(port.sea,port.land),"p":port.sea})
	if !course.free_of(boats,port.sea,h,1.02):return false
	var near=boats.filter(func(o):return o[0].distance_squared_to(port.sea)<36.)
	if !near.is_empty() and !(course.approach(port.sea,h,near) and course.leads_out(port.sea,boats)):return false
	return unpassed(port,h,Course.APART)

# No boat that is still on her way has to go through this place.
func unpassed(port,h:float,room:float)->bool:
	for L in live.values():
		if L.mode=="berth":continue
		var s=L.s
		while s<L.course.length:
			var at=course.along(L.course,s)
			if at[0].distance_squared_to(port.sea)<18. and course.gap(port.sea,h,at[0],-at[1].angle(),w.R)<room:return false
			s+=.5
		# Nor be struck by her while she is swung round at her own berth.
		var end=L.course.line[-1]
		if end.distance_squared_to(port.sea)>28.:continue
		var arrive=course.heading(L.course,L.course.length)
		for k in 7:
			if course.gap(port.sea,h,end,arrive-L.course.swing*k/6.,w.R)<room+.25:return false
	return true

# A moored hull that would lie across the way of a yard.
func crosses(port)->bool:
	var land=clear_dock(port.sea,port.land)
	for s in g.village.sites:
		if s.kind!=Yard.KIND or s.p.distance_squared_to(port.sea)>110.:continue
		var v=g.village.visuals.get(s.id)
		if !v or !is_instance_valid(v.node) or !v.node.has_meta("way"):continue
		var back=v.node.transform.affine_inverse()
		var far=v.node.get_meta("way").far
		var h=fleet.dock_angle({"air":false,"dock":land,"p":port.sea})
		var pose=Transform3D(w.frame(port.sea).rotated(w.up(port.sea),h),w.up(port.sea)*w.R)
		for i in 9:
			var q=back*(pose*Vector3((i-4)*.46+Yard.AHEAD*S.x,.0,.0))
			if absf(q.x)<1.05 and q.z<far+.5:return true
	return false

func grounded(sea,land)->float:
	return aground(sea,fleet.dock_angle({"air":false,"dock":land,"p":sea}))

# How deep the keel of a floating hull reaches into the bed, negative in free water.
func aground(sea,h:float,step=1)->float:
	var up=w.up(sea)
	var pose=Transform3D(w.frame(sea).rotated(up,h),up*w.R)
	var deep=-9.
	for i in range(0,9,step):
		var x=lerpf(-.81,.87,i/8.)
		var p=pose*Vector3(x*S.x,girth(x,.0).y-.098*S.y,.0)
		deep=maxf(deep,w.R+w.altitude(w.coords(p))-p.length())
	if step==1:
		# And the turn of the bilge, where the beach comes up beside the hull.
		for x in [-.5,-.2,.1,.4,.7]:
			var at=girth(x,.25)
			for side in [-1.,1.]:
				var p=pose*Vector3(x*S.x,at.y-.098*S.y,at.x*side)
				deep=maxf(deep,w.R+w.altitude(w.coords(p))-p.length())
	return deep

var courses=0
var looked=0
func from_sand(c,reach:float):
	if c.dock==null:return null
	var near=reach<10.
	var others=[]
	for u in g.units:
		if !u.ship and u.hp>0 and u.p.distance_squared_to(c.p)<(reach+4.)*(reach+4.):others.append(u.p)
	# Trees and rocks stand in the way, as wide as the crown and not as the trunk.
	# Ferns and bushes are cut back, see mow().
	var woods=[]
	for o in w.props:
		if o.kind==w.fern or o.p.distance_squared_to(c.p)>(reach+6.)*(reach+6.) or !o.has("view_pose") or o.view_pose.basis.x.length()<.02:continue
		woods.append([o.p,Yard.crown(w,o)])
	# Along the whole shore round the berth, the nearest and straightest places first.
	var rows=[]
	for k in fleet.deep.port_keys(c.p,reach,true):
		var port=fleet.deep.ports[k]
		var d=port.sea.distance_to(c.p)
		if d>reach or d<1.6 or !near and (d<8. or (k.x+k.y)%2):continue
		var dir=(port.sea-port.land).normalized()
		for turn in ([.0,.4,-.4,.8,-.8] if near else [.0,.5,-.5]):
			rows.append([d*.35+absf(turn)*1.2,port.land,dir.rotated(turn),k])
	rows.sort_custom(func(a,b):return a[0]<b[0] if a[0]!=b[0] else (a[3].y<b[3].y if a[3].y!=b[3].y else (a[3].x<b[3].x if a[3].x!=b[3].x else a[2].x<b[2].x)))
	var best=null
	courses=5
	looked=0
	why={}
	var tried={}
	for row in rows:
		if best!=null and row[0]>=best.cost or courses<=0 or looked>=260:break
		var line=row[1]
		var dir=row[2]
		# Where this line meets the sea.
		var k=-1.5
		while k<3.5 and w.altitude(line+dir*k)>-.02:k+=.25
		if k<=-1.5 or k>=3.5:continue
		var foot=line+dir*(k-1.62)
		var cell=[Vector2i((foot*2.).round()),roundi(dir.angle()*3.)]
		if tried.has(cell):continue
		tried[cell]=true
		if !near and !w.reachable(c.dock,foot):continue
		looked+=1
		var spot=try_beach(c,foot,dir,others,woods)
		if spot==null:continue
		spot.foot=foot
		spot.dir=dir
		spot.cost=row[0]+spot.steep*5.+spot.high*3.+(.0 if within_reach(c,spot) else 5.)
		if best==null or spot.cost<best.cost:best=spot
	if best==null or best.course.length>LONG:return null
	return on_sand(c,best)

func on_sand(c,best)->Dictionary:
	var L=blank(c,"sand")
	for key in ["frame","tops","edge","out","course","foot","dir"]:L[key]=best[key]
	survey(L,-2.4,L.out+2.6)
	settle(L)
	sand_id-=1
	L.lane=sand_id
	var cells={}
	for i in range(-8,17):
		for x in [-.45,-.15,.15,.45]:
			var q=w.coords(L.frame*Vector3(x,.0,i*.25))
			var cell=Vector2i((q*2.).round())
			if cell!=Vector2i((c.dock*2.).round()):cells[cell]=true
	w.reserve_lane(L.lane,cells.keys())
	L.weeds=weeds(L)
	return L

# Somebody can stand beside her there and reach the planks with his mallet.
func within_reach(c,spot)->bool:
	var L={"mode":"sand","frame":spot.frame,"z":.0,"a":atan2(top_at(spot.tops,.9)-top_at(spot.tops,-.9),1.8)}
	L.y=top_at(spot.tops,.0)+.17/cos(L.a)
	for row in STANDS:
		if beside(L,row[0],row[1])!=null:return true
	return false

# What grows low where the boat will stand and slide.
func weeds(L)->Array:
	var out=[]
	var back=L.frame.affine_inverse()
	var here=w.coords(L.frame.origin)
	for list in [w.props,w.groves.brush if w.groves else []]:
		var low=list==w.props
		for o in list:
			if low and o.kind!=w.fern or o.p.distance_squared_to(here)>81.:continue
			var q=back*w.spot(o.p)
			if absf(q.x)<.5+.6*o.size and q.z>-2.2-.5*o.size and q.z<L.out+2.:out.append([o,low,L.lane])
	for row in out:row[0].cutter=L.lane
	return out

# Cut before the keel lies there, grown again when the boat has long gone.
func mow(rows,k:float,cutting=false):
	for row in rows:
		var o=row[0]
		if o.get("cutter",0)!=row[2]:continue
		o.trim=minf(k,o.get("trim",1.)) if cutting else k
		if row[1]:w.position_prop(o)
		elif w.groves:w.groves.seat(o)

var why={}
func no(what):
	if loud:why[what]=why.get(what,0)+1
	return null

func try_beach(c,p,dir,others,woods):
	if w.altitude(p)<.02 or w.altitude(p)>1.35:return no("height")
	# A quick look along the keel before anything is worked out.
	if w.altitude(p+dir*2.9)>-.18 or w.altitude(p-dir*1.4)>1.75 or w.altitude(p-dir*1.4)<.0:return no("grade")
	var heading=-dir.angle()
	var up=w.up(p)
	# Bow to the sea: +z of this frame is ahead.
	var fore=(w.frame(p)*Vector3(dir.x,.0,dir.y)).normalized()
	var frame=Transform3D(Basis(up.cross(fore).normalized(),up,fore),w.spot(p))
	var back=frame.affine_inverse()
	var mark=back*w.spot(c.dock)
	if absf(mark.x)<.95 and mark.z>-2.3 and mark.z<3.:return no("dock")
	for b in others:
		var q=back*w.spot(b)
		if absf(q.x)<.85 and q.z>-2.3 and q.z<3.4:return no("people")
	for row in woods:
		var q=back*w.spot(row[0])
		if absf(q.x)<.48+row[1] and q.z>-2.1-row[1] and q.z<4.5:return no("woods")
	for pair in w.occupied:
		var q=back*w.spot(pair[0])
		var d=Vector2(maxf(.0,absf(q.x)-.45),maxf(.0,absf(q.z)-1.95)).length()
		if d<pair[1]+.15:return no("house")
	for other in fleet.items:
		if other.id==c.id or other.air:continue
		var q=back*w.spot(other.p)
		if absf(q.x)<2.1 and q.z>-1. and q.z<5.5:return no("boat")
	# Nor beside another that is still on her skids, or on her way down from them.
	for M in live.values():
		if !(M.phase in ["build","slide"]):continue
		var from:Vector3=back*M.frame.origin
		var way:Vector3=back.basis*M.frame.basis.z
		for i in 11:
			var q=from+way*(-2.+.7*i)
			if absf(q.x)<1.75 and q.z>-3.4 and q.z<6.4:return no("another")
	var points=[]
	var lows=[]
	for i in range(-8,19):
		var z=i*.25
		var h=-99.
		var low=99.
		for x in ([-.6,-.30,.0,.30,.6] if z<1.8 else [-.30,.0,.30]):
			var q=w.coords(frame*Vector3(x,.0,z))
			var y=(back*(w.up(q)*(w.R+w.altitude(q)))).y
			if absf(x)<.5:h=maxf(h,y)
			low=minf(low,y)
			if x==.0 and z<1. and w.altitude(q)>1.6:return no("wall")
		points.append(Vector2(z,h+.075))
		lows.append(low)
	# The skids carry the keel over every hump: the line is the upper hull.
	var hull=[]
	for q in points:
		while hull.size()>1 and (hull[-1]-hull[-2]).cross(q-hull[-2])>=.0:hull.pop_back()
		hull.append(q)
	var tops=PackedVector2Array(hull)
	var steep=.0
	for i in range(1,tops.size()):
		var slope=(tops[i].y-tops[i-1].y)/(tops[i].x-tops[i-1].x)
		if tops[i].x>.15 and tops[i-1].x<1.6 and slope>.02:return no("uphill")
		if tops[i-1].x<1.9:steep=maxf(steep,-slope)
	if steep>.78:return no("steep")
	# Skids may stand on stakes over a hollow or along a slope, but no higher than
	# a man can work on her.
	var high=.0
	for i in points.size():
		var q=points[i]
		if q.x>=1.7:continue
		high=maxf(high,maxf(top_at(tops,q.x)-q.y,top_at(tops,q.x)-lows[i]-.35))
	if high>.60:return no("stakes")
	# Deep enough to float, and from there a free course to the berth.
	var out=.0
	for i in 30:
		var z=2.4+.15*i
		var fine=true
		for k in [-1.5,-1.,-.5,.0,.6,1.2]:
			var q=Yard.over_sea(w,frame,back,.0,z+k)
			if w.altitude(q)>-.27 or z+k<3.2 and top_at(tops,z+k)>(back*(w.up(q)*w.R)).y-.20:
				fine=false
				break
		if fine:
			out=z
			break
	if out==.0:return no("shoal")
	var there=fleet.deep.nearby(Yard.over_sea(w,frame,back,.0,out+.8),2.)
	if there==null or !fleet.deep.connected(there,c.p):return no("cut off")
	courses-=1
	var line=course.plan(c,frame,out)
	if line==null:return no("course")
	if line.length>38.:return no("far")
	# The skids end where the water carries.
	var edge=out
	var cut=PackedVector2Array()
	for q in tops:
		if q.x<edge:cut.append(q)
	cut.append(Vector2(edge,top_at(tops,edge)))
	return {"frame":frame,"tops":cut,"edge":edge,"out":out,"course":line,"steep":steep,"high":high,"heading":heading}

# Let the hull come to rest on its skids before anyone sees it.
func settle(L):
	L.z=.0
	L.a=atan2(top_at(L.tops,.9)-top_at(L.tops,-.9),1.8)
	L.y=top_at(L.tops,.0)+.17/cos(L.a)
	for i in 160:
		var y=L.y
		var a=L.a
		push(L,.0125,true)
		L.vy*=.9
		L.va*=.86
		if i>8 and absf(L.y-y)<.00004 and absf(L.a-a)<.00004:break
	L.vy=.0
	L.va=.0
	L.vz=.0

# ---- 3. over the water ---------------------------------------------------------

# No yard and no beach anywhere near: a boat that was built further up the coast
# comes in under sail and lies down at the berth.
func from_sea(c):
	var rows=[]
	for r in [17.,13.,10.,7.]:
		for i in 16:
			var p=c.p+Vector2.from_angle(i*TAU/16.)*r
			if w.altitude(p)<-.42 and fleet.deep.connected(p,c.p):rows.append([-r+.4*i/16.,p])
	rows.sort_custom(func(a,b):return a[0]<b[0])
	for row in rows.slice(0,6):
		var p=row[1]
		var ids=fleet.deep.wet.get_id_path(Vector2i((p*2.).round()),Vector2i((c.p*2.).round()))
		if ids.size()<8:continue
		var way=(Vector2(ids[6])*.5-p).normalized()
		var up=w.up(p)
		var fore=(w.frame(p)*Vector3(way.x,.0,way.y)).normalized()
		var frame=Transform3D(Basis(up.cross(fore).normalized(),up,fore),up*w.R)
		var line=course.plan(c,frame,.0)
		if line==null:continue
		var L=blank(c,"come")
		L.frame=frame
		L.course=line
		L.phase="glide"
		L.float_t=20.
		L.t=20.
		L.calm=1.
		L.p=line.line[0]
		L.heading=heading_on(L,.0)
		L.gap=Vector2.ZERO
		L.off=.0
		L.v=1.6
		L.splash=9
		return L
	return null

# No yard, no beach: she is put together in the shallows where she is to lie.
func at_berth(c)->Dictionary:
	var L=blank(c,"berth")
	var h=fleet.dock_angle(c)
	var up=w.up(c.p)
	var b=w.frame(c.p).rotated(up,h)
	L.frame=Transform3D(Basis(up.cross(b.x).normalized(),up,b.x),up*w.R)
	L.p=c.p
	L.heading=h
	L.calm=1.
	return L

# ---- the clock -------------------------------------------------------------------

func step(dt):
	if !ghosts.is_empty():fade_ghosts(dt)
	if live.is_empty() and yards.is_empty():return
	for id in live.keys():
		var c=fleet.registry.get(id)
		if !c:
			drop(id)
			continue
		var L=live[id]
		# A trial or a script that puts the craft somewhere else wants it there.
		if c.phase=="moving" or c.p!=L.spot:
			finish(c,L)
			continue
		tick(c,L,dt)
	for id in yards.keys():tend(id,dt)

func tick(c,L,real):
	# The way to the berth and the rigging go on a little faster than the way was drawn,
	# in test mode more so. The slide keeps the time that weight and water give it.
	var dt=real
	if L.phase in ["glide","moor"] and c.kind=="skiff" and L.mode!="come":
		L.rate=1.8 if g.testing and !c.team else 1.3
		dt*=L.rate
	elif L.phase!="build":L.rate=1.
	if L.phase!="build":L.t+=dt
	if L.has("weeds") and L.t<.5:mow(L.weeds,1.-smoothstep(.0,.3,L.t),true)
	L.last=L.now
	match L.phase:
		"build":
			if L.mode=="yard" and !standing(L):
				# The yard is gone and the half built boat with it. The order stands:
				# the village starts over at the berth.
				lose_yard(c,L)
				return
			L.rate=L.plan.go/fleet.raising.seconds(c)
			if held(c,L):
				L.held+=dt
				L.rate=.0
			else:L.t=fleet.raising.grow(c,dt)*L.plan.go
			hammer(c,L,dt)
			if c.raise.t>=1.:
				L.t=L.plan.go
				leave_stocks(c,L)
				g.mixbus.work_hit(place(L),c.id,"lift")
				L.phase="slide" if L.mode!="berth" else "moor"
				if L.mode=="berth":L.float_t=.0
		"slide":
			for i in 3:push(L,dt/3.)
			L.turn=.0
			water_marks(c,L)
			if L.z>=L.out:cast_off(c,L)
			elif L.t>L.plan.go+9.:
				print("LAUNCH stuck ",L.mode," z ",snappedf(L.z,.01)," of ",snappedf(L.out,.01))
				finish(c,L)
				return
		"glide":
			sail_on(c,L,dt)
		"moor":
			L.v*=exp(-3.*dt)
			steer(L,fleet.dock_angle(c),dt)
			bob(L,dt)
	if L.float_t>=.0:
		L.float_t+=dt
		if L.phase!="slide":L.calm=minf(1.,L.calm+dt*.8)
	if L.phase!="slide" and L.calm>.0:over_bed(L,dt)
	L.now=pose_of(L)
	for m in L.crew.duplicate():work(L,m,real)
	if L.phase=="moor" and L.float_t>RIGGED and L.calm>=1. and absf(L.y)<.004 and L.get("over",.0)<.002 and absf(L.a)<.004 and absf(L.turn)<.002 and absf(angle_difference(L.now.h,fleet.dock_angle(c)))<.003:finish(c,L)

func place(L)->Vector2:return L.now.p

# Planking waits a moment for the first man who is on his way to her, and a boat
# that is ready waits on her blocks while another runs past.
func held(c,L)->bool:
	if L.held<2.6 and !L.crew.is_empty() and L.t>=L.plan.planks[0] and L.t<L.plan.planks[0]+.05 and !L.crew.any(func(m):return m.state=="work"):return true
	if L.t<L.plan.go-.55 or L.t>L.plan.go-.5 or L.held>14.:return false
	for M in live.values():
		if M.id==L.id or !(M.phase in ["slide","glide"]) or L.mode=="berth":continue
		var s=M.s
		while s<M.course.length:
			var a=course.along(M.course,s)[0]
			var k=.0
			if a.distance_squared_to(L.now.p)<7.:return true
			while k<L.course.length:
				if a.distance_squared_to(course.along(L.course,k)[0])<5.5:return true
				k+=1.
			s+=1.
	return false

# Seven beats of the mallet a boat, and each throws a few chips off the plank
# that is going on. A hand of the village who works beside it adds his own.
func hammer(c,L,dt):
	L.beat-=dt
	if L.beat>.0 or L.t>L.plan.planks[1]+.5:return
	L.strokes+=1
	L.beat=.40+.07*(L.strokes*7%4)
	var going=clampf((L.t-L.plan.planks[0])/(L.plan.planks[1]-L.plan.planks[0]),.0,1.)
	var side=1. if L.strokes%2 else -1.
	var along=lerpf(-1.05,1.15,fposmod(L.strokes*.382,1.))
	var at=girth(along/S.x,clampf(going,.1,.95))
	var f=pose_transform(L,L.now)
	var spot=f*Vector3(along,at.y-.098*S.y,side*at.x)
	var p=w.coords(spot)
	if L.t<L.plan.ribs[1] or L.strokes%4==0:g.mixbus.work_hit(p,c.id,"beam",.8)
	else:g.mixbus.work_hit(p,c.id,"hammer")
	var way=(f.basis.z*side)
	var q=w.coords(spot+way*.3)
	var high=clampf(spot.length()-w.R-w.altitude(p),.04,1.1)
	if g.visible_at(p):g.contact(p,"timber",(q-p).normalized(),.30,high)

# One small step of a stiff hull in the plane of the way: weight, water under
# each part of the keel, and skids that hold but do not pull.
func push(L,dt,held=false):
	var c0=cos(L.a)
	var s0=sin(L.a)
	var ay=-G_PULL
	var aa=.0
	var az=.0
	var wet=.0
	for row in stations:
		var rz=row[0]*c0-row[1]*s0
		var ry=row[0]*s0+row[1]*c0
		var deep=sample(L.sea,L.z+rz,L.z0)-L.y-ry
		if deep<=.0:continue
		var lift=row[2]*(minf(deep,.42)+(SLAM*maxf(.0,-L.vy-L.va*rz)*minf(1.,deep/.06) if !held else .0))
		ay+=lift
		aa+=lift*rz
		wet+=row[2]
	var afloat=clampf(wet/carried,.0,1.)
	aa=(aa-trim*afloat)/TALL
	L.vy+=ay*dt
	L.va+=aa*dt
	var hold=exp(-2.7*afloat*dt)
	L.vy*=hold
	L.va*=hold*exp(-.35*dt)
	if !held:
		# Hands and the last wedge give the first shove, the slope does the rest.
		var shove=1.15*(1.-smoothstep(.25,.95,L.vz))*(1.-afloat)
		if L.mode=="sand":shove=2.3*(1.-smoothstep(.7,1.9,L.vz))*(1.-smoothstep(.45,.9,afloat))
		if L.t>L.plan.go+3.5:shove+=2.
		az+=shove*smoothstep(.0,.35,L.t-L.plan.go)
		L.vz+=az*dt
		if L.vz>.0:L.vz=maxf(.55*afloat if L.vz>.55 else .0,L.vz-(afloat*(.30+.42*L.vz*L.vz))*dt)
	var z=L.z
	var y=L.y
	var a=L.a
	if !held:L.z+=L.vz*dt
	L.y+=L.vy*dt
	L.a+=L.va*dt
	var touching=false
	for turn in 3:
		for row in stations:
			var c1=cos(L.a)
			var s1=sin(L.a)
			var rz=row[0]*c1-row[1]*s1
			var ry=row[0]*s1+row[1]*c1
			var at=L.z+rz
			var pen=top_at(L.tops,at)-L.y-ry
			if pen<=.0:continue
			touching=true
			var slope=top_at(L.tops,at,true)
			var n=Vector2(-slope,1.).normalized()
			if held:n=Vector2(.0,1.)
			var arm=rz*n.y-ry*n.x
			var push0=pen*n.y/(1.+arm*arm/TALL)
			L.z+=n.x*push0
			L.y+=n.y*push0
			L.a+=arm*push0/TALL
	if touching:
		L.vy=(L.y-y)/dt
		L.va=(L.a-a)/dt
		if !held:L.vz=maxf(.0,(L.z-z)/dt-RUB*G_PULL*dt*(1.-afloat))
	if held:L.z=z

# After the stern has cleared the way only the height over the calm sea and the
# pitch are left of all that.
func cast_off(c,L):
	var P=pose_of(L)
	L.phase="glide"
	L.float_t=maxf(L.float_t,.0)
	L.s=.0
	L.v=L.vz
	L.p=P.p
	L.y=P.lift
	L.a=P.tilt
	L.heading=P.h
	L.s=clampf(L.z-L.out,.0,.2)
	L.gap=P.p-course.along(L.course,L.s)[0]
	L.off=angle_difference(heading_on(L,.0),P.h)
	if L.course.pivot!=.0:
		L.s=.0
		L.gap=P.p-L.course.line[0]
		L.pivot=.0
		L.brake=clampf(L.vz/maxf((L.gap*Vector2(cos(P.p.y/w.R),1.)).length(),.2),1.2,4.)
	for m in L.crew:m.state="leave"
	if L.mode=="sand":clear_sand(L)
	if L.site and yards.has(L.site):yards[L.site].wait=2.2
	g.mixbus.spot("ropes",P.p,.34,.5,c.id)

func bob(L,dt):
	L.vy+=(-46.*L.y-3.4*L.vy)*dt
	L.va+=(-38.*L.a-3.*L.va)*dt
	L.y+=L.vy*dt
	L.a+=L.va*dt

func sail_on(c,L,dt):
	bob(L,dt)
	if L.get("pivot",1.)<1.:
		# Swung on the spot first, slow at both ends.
		L.pivot=minf(1.,L.pivot+dt/(.7+absf(L.off)/.78))
		L.gap*=exp(-dt*L.brake)
		L.p=L.course.line[0]+L.gap
		var h0=heading_on(L,.0)+L.off*(1.-smoothstep(.0,1.,L.pivot))
		steer(L,h0,dt)
		L.v=L.gap.length()*L.brake
		if L.pivot>=1.:
			L.off=angle_difference(heading_on(L,.0),L.heading)
			L.v=.12
		return
	var left=L.course.length-L.s
	# The way she has on runs out to a walking pace, then she is brought up.
	var cruise=course.along(L.course,L.s)[2]
	L.v=lerpf(L.v,cruise,1.-exp(-dt*(.95 if L.v<cruise else 5.)))
	L.v=minf(L.v,sqrt(2.*.85*maxf(left,.0))+.035)
	# Behind her helm she loses way until the bow has come round.
	L.v*=1.-(1.-exp(-dt*6.))*smoothstep(.06,.35,L.get("lag",.0))
	L.s=minf(L.course.length,L.s+L.v*dt)
	var at=course.along(L.course,L.s)
	L.gap*=exp(-dt*3.)
	L.p=at[0]+L.gap
	var h=heading_on(L,L.s)
	if L.course.length-L.s<1.1 or L.span>.0:
		L.span=minf(1.,L.span+dt/(.8+absf(L.course.swing)/.80))
	L.off*=exp(-dt*2.5)
	var target=h+L.off-L.course.swing*smoothstep(.0,1.,L.span)
	L.lag=steer(L,target,dt)
	if L.s>=L.course.length-.0005 and L.span>=1. and L.lag<.012 and absf(L.spin)<.06:
		L.phase="moor"
		L.v=.0
		L.p=c.p

func heading_on(L,s)->float:
	return course.heading(L.course,s)

# A hull has weight: she is swung no faster than this and takes a moment to begin.
const SWING_RATE=1.45
const SWING_GAIN=4.5
func steer(L,target:float,dt:float)->float:
	var off=angle_difference(L.heading,target)
	# The turn the line itself asks for, and what she lags behind it.
	var ask=clampf(angle_difference(L.get("aim",target),target)/dt,-SWING_RATE,SWING_RATE)
	L.aim=target
	var want=clampf(ask+off*3.4,-SWING_RATE,SWING_RATE)
	L.spin=move_toward(L.get("spin",.0),want,SWING_GAIN*dt)
	L.heading+=L.spin*dt
	L.turn=lerpf(L.turn,clampf(L.spin,-1.2,1.2),1.-exp(-dt*3.5))
	return absf(angle_difference(L.heading,target))

# ---- where the hull is ---------------------------------------------------------

func pose_of(L)->Dictionary:
	if L.phase in ["glide","moor"] or L.mode=="berth":
		return {"p":L.p,"h":L.heading,"lift":L.y+L.get("over",.0),"tilt":L.a,"calm":smoothstep(.0,1.,L.calm),"turn":L.turn,"v":L.v*(L.rate if L.phase!="build" else 1.)}
	var o=L.frame*Vector3(.0,L.y,L.z)
	var p=w.coords(o)
	var ahead=L.frame.basis*Vector3(.0,sin(L.a),cos(L.a))
	return {"p":p,"h":course.bearing(p,ahead),"lift":o.length()-w.R,"tilt":asin(clampf(ahead.dot(w.up(p)),-1.,1.)),"calm":.0,"turn":.0,"v":L.vz}

# Over a shallow the trough of a wave would set her on the bed while she comes
# round: there she goes down with the swell only as far as the water under her
# allows. A berth is deep enough, so nothing of it is left once she lies there.
func over_bed(L,dt:float):
	var had=L.get("over",.0)
	var need=.0
	if L.phase=="glide":
		var level=pose_transform(L,{"p":L.p,"h":L.heading,"lift":L.y,"tilt":L.a,"calm":smoothstep(.0,1.,L.calm),"turn":L.turn},L.get("riding",.0)).origin.length()-w.R
		need=clampf(aground(L.p,L.heading)+.11-level,.0,.18)
	L.over=move_toward(had,need,.25*dt)

func blend(L)->Dictionary:
	var t=clampf(g.step_bank/.025,.0,1.)
	var a=L.last
	var b=L.now
	var out={}
	for key in ["lift","tilt","calm","turn","v"]:out[key]=lerpf(a[key],b[key],t)
	out.p=a.p.lerp(b.p,t)
	out.h=lerp_angle(a.h,b.h,t)
	return out

func pose_transform(L,P,riding=.0)->Transform3D:
	var normal=w.up(P.p)
	var basis=w.frame(P.p).rotated(normal,P.h)
	var high=P.lift
	if P.calm>.0:
		# The same swell, sway and roll as every moored boat, let in by degrees.
		var wave=g.water.hull(P.p,basis,S.x,g.elapsed)
		var full=wave.basis.rotated(wave.basis.x,sin(riding*1.23)*.016-P.turn*.10)
		full=full.rotated(full.z,.009*cos(riding*1.63))
		high+=P.calm*(wave.origin.length()-w.R-maxf(.0,w.altitude(P.p))+sin(riding*1.86)*.007)
		basis=Basis(basis.get_rotation_quaternion().slerp(full.get_rotation_quaternion(),P.calm))
	return Transform3D(basis.rotated(basis.z,P.tilt),normal*(w.R+high))

func show(c,v,riding):
	var L=live[c.id]
	var P=blend(L)
	L.riding=riding
	v.node.transform=pose_transform(L,P,riding)
	v.flag.rotation.y=.118*sin(riding*1.68)*P.calm
	v.rudder.rotation.y=(clampf(-P.turn*.5,-.42,.42)+.04*sin(riding*.74))*P.calm
	v.ramp.visible=false

# ---- what is finished so far -----------------------------------------------------

func dress(c,L):
	var v=fleet.art.frames[c.id]
	L.sheet=v.sheet
	L.whole=[v.sheet.mesh,v.sheet.material_override]
	L.paint=Paint.coat("hull",v.sheet.material_override)
	v.sheet.mesh=hull_mesh
	v.sheet.material_override=L.paint
	v.sheet.set_instance_shader_parameter("reef",.0)
	v.sheet.set_instance_shader_parameter("furl",.0)
	L.floor=v.sheet.get_child(0)
	L.wood=Paint.coat("floor",L.floor.mesh.surface_get_material(0))
	L.floor.material_override=L.wood
	L.dyes=g.craft.meshes.slipway0.get_meta("paints")[c.team]
	L.grain=Paint.coat("ribs",L.dyes)
	L.ribs=g.craft.spawn(v.sheet,"keel_ribs")
	L.ribs.material_override=L.grain
	v.flag.visible=false
	v.rudder.visible=false
	L.oar=v.rudder.scale
	L.tilt_oar=v.rudder.rotation.z
	if L.mode=="sand":lay_sand(L)

func progress(L,job)->float:
	var span=L.plan[job]
	return clampf((L.t+(clampf(g.step_bank,.0,.025)*L.rate if L.phase!="build" or L.t<L.plan.go-.02 else .0)-span[0])/(span[1]-span[0]),.0,1.)

# What of her is there, as the paints want to hear it.
func paint(L,_dt):
	if L.mode=="come":return
	var v=fleet.art.frames[L.id]
	var base=L.whole[1]
	L.paint.set_shader_parameter("climate",base.get_shader_parameter("climate"))
	L.paint.set_shader_parameter("time",base.get_shader_parameter("time"))
	L.grain.set_shader_parameter("climate",L.dyes.get_shader_parameter("climate"))
	L.grain.set_shader_parameter("raised",3. if L.mode=="yard" and L.get("ribs_there",true) else progress(L,"ribs")*3.)
	var laid=lerpf(-.80,.94,smoothstep(.0,1.,progress(L,"floor")))
	L.wood.set_shader_parameter("laid",laid)
	L.floor.visible=laid>-.795
	var stem=progress(L,"stem")
	L.paint.set_shader_parameter("keel",smoothstep(.0,1.,stem)*1.02-.01)
	L.paint.set_shader_parameter("stem",stem)
	L.paint.set_shader_parameter("planks",progress(L,"planks")*16.7)
	L.paint.set_shader_parameter("seats",progress(L,"seats")*4.)
	L.paint.set_shader_parameter("rail",progress(L,"rail")*3.)
	var fit=progress(L,"fit")
	L.paint.set_shader_parameter("gear",smoothstep(.0,1.,fit))
	# The mast lies in the boat until she floats. Then the stay is made fast at its
	# head and hauled in: it rises slowly, settles, and the sail falls open from it.
	var f=-1. if L.float_t<.0 else L.float_t+clampf(g.step_bank,.0,.025)*L.rate-.25
	L.paint.set_shader_parameter("stay",clampf(f/.35,.0,1.)*1.01)
	var rise=clampf((f-.32)/1.42,.0,1.)
	var up=pow(smoothstep(.0,1.,rise),1.2)
	L.paint.set_shader_parameter("swing",1.17*(1.-up)-.022*sin(clampf((rise-.8)/.2,.0,1.)*PI))
	var fan=clampf((f-1.68)/1.15,.0,1.)
	L.paint.set_shader_parameter("fan",fan*fan*(3.-2.*fan))
	L.paint.set_shader_parameter("haul",clampf((f-2.55)/.45,.0,1.)*1.01)
	var gear=smoothstep(.35,1.,fit)
	# The steering oar would drag over the way: it is put out once she floats.
	var oar=smoothstep(.0,1.,(f-.05)/.9)
	v.rudder.visible=oar>.01
	v.rudder.scale=L.oar*maxf(oar,.01)
	v.rudder.rotation.z=L.tilt_oar-1.1*(1.-oar)
	v.flag.visible=gear>.01
	v.flag.scale=Vector3(1.,maxf(gear,.01),1.)
	# The water round her, for the paint that keeps it out of the open hull.
	if L.phase=="build" and L.mode!="berth":return
	var at=L.sheet.global_transform
	var n=w.up(L.now.p)
	var high=-9.
	for x in [-1.3,.0,1.5]:
		var q=w.coords(v.node.transform*Vector3(x,.0,.0))
		high=maxf(high,g.water.level(q,g.elapsed))
	var plane=at.basis.transposed()*n
	var sea=Vector4(plane.x,plane.y,plane.z,n.dot(n*(w.R+high+.04))-n.dot(at.origin))
	for mat in [L.paint,L.wood,L.grain]:mat.set_shader_parameter("sea",sea)

func draw(dt):
	for id in live:paint(live[id],dt)
	for id in yards:pose_yard(yards[id])
	for L in live.values():
		if L.has("props"):pose_sand(L)
		for m in L.crew:pose_hand(L,m)
	for one in ghosts:
		var u=one.u
		if u.hp>0 and !u.ship:u.node.position=w.spot(u.p,.012)+one.off*(1.-smoothstep(.0,1.,one.t))
	wash.draw()

# How fast she moves just now, for the foam along her and behind her.
func pace(L)->float:
	return .0 if L.phase=="build" else maxf(.0,blend(L).v)

func finish(c,L):
	live.erase(c.id)
	if c.has("raise"):
		# Taken elsewhere by a script: whole at once.
		c.hp=minf(c.max,c.hp+.72*c.max*(1.-c.raise.t))
		c.erase("raise")
		c.dst=null
		if c.p==L.spot:c.p=L.berth
	for m in L.crew.duplicate():dismiss(L,m)
	if L.mode=="sand":clear_sand(L)
	if L.site and yards.has(L.site) and yards[L.site].busy:
		yards[L.site].busy=false
		yards[L.site].wait=maxf(yards[L.site].wait,1.)
	var v=fleet.art.frames.get(c.id)
	if v:
		if L.mode!="come" and is_instance_valid(L.sheet):
			L.sheet.mesh=L.whole[0]
			L.sheet.material_override=L.whole[1]
			L.floor.material_override=null
			L.floor.visible=true
			L.ribs.queue_free()
			v.flag.visible=true
			v.rudder.visible=true
			v.flag.scale=Vector3.ONE
			v.rudder.scale=L.oar
			v.rudder.rotation.z=L.tilt_oar
		c.bank=.0
		fleet.art.display(c)
	if c.phase!="moving":fleet.reroute(c)
	if L.mode!="come":fleet.raising.ready(c)

# Given up before she was ready. raising.gd lets her come apart.
func take_apart(id):
	var L=live.get(id)
	if !L:return null
	live.erase(id)
	for m in L.crew.duplicate():dismiss(L,m)
	if L.site and yards.has(L.site):
		yards[L.site].busy=false
		yards[L.site].wait=1.4
	return L

func drop(id):
	var L=live[id]
	live.erase(id)
	for m in L.crew.duplicate():dismiss(L,m)
	if L.mode=="sand":clear_sand(L)
	if L.site and yards.has(L.site):yards[L.site].busy=false

# A loaded match knows no launches: every boat in it lies at its berth.
func forget():
	for id in live.keys():
		live[id].crew.clear()
		drop(id)
	ghosts.clear()
	known.clear()
	firm.clear()
	wash.clear()
	for y in yards.values():
		y.drawn=.0
		y.lean=.0
		y.grown=1.
		y.busy=false
		y.erase("was")
		if is_instance_valid(y.node):
			y.node.remove_meta("drawn")
			pose_yard(y,true)
	yards.clear()

func standing(L)->bool:
	var s=g.village.registry.get(L.site)
	return s!=null and s.state=="ready" and yards.has(L.site) and is_instance_valid(yards[L.site].node)

# She burns with the yard. The order stands: the village starts over on the beach.
func lose_yard(c,L):
	for m in L.crew.duplicate():dismiss(L,m)
	var p=place(L)
	for i in 5:g.contact(p+Vector2.from_angle(i*1.26)*(.3+.2*(i%3)),"timber",Vector2.from_angle(i*1.26),.9,.4)
	c.p=L.berth
	c.dst=null
	var fresh0=from_sand(c,9.)
	if fresh0==null:fresh0=from_sand(c,16.)
	if fresh0==null:fresh0=at_berth(c)
	for key in ["berth","sheet","whole","paint","floor","wood","dyes","grain","ribs","oar","tilt_oar"]:fresh0[key]=L[key]
	live[c.id]=fresh0
	if fresh0.mode=="sand":
		lay_sand(fresh0)
		hands(c,fresh0)
	fresh0.last=pose_of(fresh0)
	fresh0.now=fresh0.last
	c.raise.t=.0
	for key in ["foot","dir"]:c.raise.erase(key)
	stand(c,fresh0)

# ---- splash ---------------------------------------------------------------------

# The bow cuts in and throws water to both sides as long as she drives down, the
# hull lands on it once, and the stern drops off the end of the way.
func water_marks(c,L):
	var bow=null
	var last=null
	var c0=cos(L.a)
	var s0=sin(L.a)
	for row in stations:
		var rz=row[0]*c0-row[1]*s0
		if sample(L.sea,L.z+rz,L.z0)<=L.y+row[0]*s0+row[1]*c0:continue
		if last==null:last=row[0]
		bow=row[0]
	if bow==null:return
	var pose=pose_transform(L,L.now)
	var ahead=pose.basis.x*L.vz
	# Where the ramp ends, on the chart, and the way that leads off it.
	var rim=Vector4.ZERO
	if L.mode!="sand":
		var tip=w.coords(pose*Vector3(L.edge-L.z,.0,.0))
		var off=(w.coords(pose*Vector3(L.edge-L.z+.5,.0,.0))-tip).normalized()
		rim=Vector4(tip.x,tip.y,off.x,off.y)
	var beam=func(x):return girth(clampf(x/S.x,-.74,.90),.45).x
	if L.splash==0:
		L.splash=1
		wash.churn(pose*Vector3(bow-.25,.0,.0),1.25,rim)
		g.mixbus.spot("splash",w.coords(pose*Vector3(bow,.0,.0)),.45,.27)
		wash.burst(pose,bow-.05,beam.call(bow),6,.55+.22*L.vz,ahead)
	# How hard the forefoot presses the water away just now.
	var press=clampf(-(L.vy+L.va*bow),.0,1.6)*L.vz
	L.low+=press*.9
	while L.low>1.:
		L.low-=1.
		wash.churn(pose*Vector3(minf(bow,1.62)-.3,.0,.0),.85,rim)
		wash.burst(pose,minf(bow,1.62)-.12,beam.call(minf(bow,1.62)-.12),1,.40+.24*L.vz,ahead)
	if L.splash==1 and L.va>.15 and last<.4:
		L.splash=2
		g.mixbus.spot("splash",w.coords(pose*Vector3(.6,.0,.0)),.40,.24)
		wash.churn(pose*Vector3(.6,.0,.0),1.45,rim)
		wash.burst(pose,.75,beam.call(.75),6,.62+.20*L.vz,ahead)
	elif L.splash==2 and L.z>L.edge+.7:
		L.splash=3
		wash.churn(pose*Vector3(-1.1,.0,.0),1.15,rim)
		wash.burst(pose,-1.05,beam.call(-1.05),4,.55,ahead)
	if L.float_t<.0 and L.splash>=1 and L.z>L.edge-.35:L.float_t=.0

# ---- the shed --------------------------------------------------------------------

func tend(id,dt):
	var y=yards[id]
	var s=g.village.registry.get(id)
	if !s or s.state!="ready" or !is_instance_valid(y.node):
		yards.erase(id)
		return
	var L=null
	for one in live.values():
		if one.site==id:L=one
	y.was=[y.drawn,y.lean,y.grown]
	if L and L.phase=="build":
		y.drawn=clampf((L.t-L.plan.cloth[0])/(L.plan.cloth[1]-L.plan.cloth[0]),.0,1.)
		y.lean=clampf((L.t-L.plan.go+.55)/.5,.0,1.)
		y.grown=.0
		return
	if L and L.phase=="slide":return
	y.busy=false
	y.wait-=dt
	if y.wait>.0:return
	# The cloth comes forward again, and some time later the next keel is laid.
	y.drawn=maxf(.0,y.drawn-dt/1.5)
	if y.drawn<=.0 and y.node.has_meta("drawn"):y.node.remove_meta("drawn")
	if y.wait>-5.:return
	if y.grown==.0:g.mixbus.work_hit(y.p,id,"beam",.7)
	y.grown=minf(1.,y.grown+dt/2.6)
	y.lean=maxf(.0,1.-maxf(.0,y.grown-.55)/.45)
	if y.grown>=1. and y.drawn<=.0 and y.lean<=.0:
		pose_yard(y,true)
		yards.erase(id)

func pose_yard(y,rest=false):
	if !is_instance_valid(y.node):return
	var t=clampf(g.step_bank/.025,.0,1.)
	var was=y.get("was",[y.drawn,y.lean,y.grown])
	var drawn=.0 if rest else lerpf(was[0],y.drawn,t)
	var lean=.0 if rest else lerpf(was[1],y.lean,t)
	y.awning.set_blend_shape_value(0,smoothstep(.0,1.,drawn))
	# Gathered, the cloth hangs a hand higher, clear of the stern post.
	y.awning.position.y=y.hang+.035*smoothstep(.0,1.,drawn)
	var grown=1. if rest else lerpf(was[2],y.grown,t)
	if grown<=.0:y.ribs.visible=false
	elif grown<1.:
		if !y.has("grain"):
			y.grain=Paint.coat("ribs",y.ribs.material_override)
			y.dyes=y.ribs.material_override
			y.ribs.material_override=y.grain
		y.grain.set_shader_parameter("raised",grown*3.)
		y.grain.set_shader_parameter("climate",y.dyes.get_shader_parameter("climate"))
		y.ribs.visible=true
	else:
		if y.has("grain"):
			y.ribs.material_override=y.dyes
			y.erase("grain")
		y.ribs.visible=!y.busy
	var deck=Yard.KEEL-.085
	for i in y.shores:
		var row=Yard.SHORES[i]
		var prop=y.node.get_node_or_null("Shore%d"%i)
		if prop:prop.transform=Yard.shore_pose(Vector3(row[0],deck,row[1]),Yard.shore_top(row[0],row[1]-Yard.CRADLE,Yard.KEEL),ease_drop(lean))

# A prop knocked away: slow at first, then it falls and lies still.
static func ease_drop(k:float)->float:
	return k*k*(1.7-.7*k)

# ---- skids and props on the sand -------------------------------------------------

func lay_sand(L):
	var bank=g.craft.meshes.slipway0.get_meta("timber")
	var root=Node3D.new()
	fleet.add_child(root)
	root.transform=L.frame
	var back=L.frame.affine_inverse()
	var under=func(x,z):
		var p=w.coords(L.frame*Vector3(x,.0,z))
		return (back*(w.up(p)*(w.R+w.altitude(p)))).y
	var rows=[]
	var skids=[]
	var out=[PackedVector3Array(),PackedVector3Array(),PackedVector2Array(),PackedColorArray(),PackedInt32Array()]
	var z=-1.25
	while z<minf(L.edge,2.9):
		var slope=top_at(L.tops,z,true)
		var top=top_at(L.tops,z)
		Yard.cross(out,bank.beam,z,top,.40,.72,Vector3(.0,1.,-slope).normalized())
		for x in [-.33,.33]:
			var low=under.call(x,z)
			if top-.10-low>.07:Yard.span(out,bank.leg,Vector3(x*1.1,low-.14,z+.02),Vector3(x,top-.05,z),.8,z*7.+x,.8)
		var one=MeshInstance3D.new()
		one.mesh=Yard.solid(out)
		one.material_override=bank.paints[L.side]
		root.add_child(one)
		skids.append([one,Vector3(.0,top,z)])
		out=[PackedVector3Array(),PackedVector3Array(),PackedVector2Array(),PackedColorArray(),PackedInt32Array()]
		z+=.52
	var c0=cos(L.a)
	var s0=sin(L.a)
	for row in [[-1.,-.85],[1.,-.80],[-1.,.75],[1.,.80]]:
		var foot=Vector3(row[0]*.64,.0,row[1])
		foot.y=under.call(foot.x,foot.z)-.015
		var at=girth(row[1]/S.x,.46)
		var y=at.y-.098*S.y
		var top=Vector3(row[0]*(at.x+.035),L.y+row[1]*s0+y*c0,L.z+row[1]*c0-y*s0)
		var prop=g.craft.spawn(root,"shore")
		prop.material_override=bank.paints[L.side]
		rows.append([prop,foot,top])
	L.props={"root":root,"skids":skids,"shores":rows}
	pose_sand(L)

# One skid after the other is laid from the head of the slip to the water, the
# props are set when her ribs stand.
func pose_sand(L):
	var t=L.t+clampf(g.step_bank,.0,.025)*L.rate
	var n=L.props.skids.size()
	var span=L.plan.skids
	for i in n:
		var one=L.props.skids[i]
		var k=clampf((t-lerpf(span[0],span[1]-.22,float(i)/maxi(1,n-1)))/.22,.0,1.)
		one[0].visible=k>.0
		if k<=.0:continue
		var size=lerpf(.12,1.,smoothstep(.0,.6,k))
		one[0].transform=Transform3D(Basis.IDENTITY.scaled(Vector3(size,1.,size)),Vector3(.0,.20*(1.-k)*(1.-k),one[1].z*(1.-size)))
	var up=smoothstep(.95,1.5,t)
	var fall=ease_drop(clampf((t-L.plan.go+.45)/.5,.0,1.))
	for row in L.props.shores:
		row[0].visible=t>.85
		row[0].transform=Yard.shore_pose(row[1],row[2],maxf(1.-up,fall),smoothstep(.85,1.1,t))

func clear_sand(L):
	if L.has("lane"):
		w.release_lane(L.lane)
		L.erase("lane")
	if L.has("weeds") and !L.weeds.is_empty():
		var rows=L.weeds
		var grow=fleet.create_tween()
		grow.tween_interval(4.)
		grow.tween_method(func(k):mow(rows,k),.0,1.,5.).set_trans(Tween.TRANS_SINE)
		L.erase("weeds")
	if !L.has("props"):return
	# The skids and props are dug out: they go down into the sand together.
	var root=L.props.root
	L.erase("props")
	if !is_instance_valid(root):return
	var away=fleet.create_tween()
	away.tween_interval(1.4)
	away.tween_property(root,"position",root.position-root.transform.basis.y*.24,1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	away.tween_callback(root.queue_free)

# ---- people ------------------------------------------------------------------------

# One or two hands with nothing to do come over, step up to her and hammer, and lean
# on her stern when she goes. Any order, any job and any danger takes them away at
# once. To the rules they stand on open ground beside the place; the last step or two
# from there to the planks is only drawn.
const PACE=1.15
const BLOW=Vector3(-.146603,.303536,.328261)      # head of the mallet as it lands
const STANDS=[[1.,.05],[-1.,.05],[1.,-.35],[-1.,-.35],[1.,.42],[-1.,.42],[1.,.8],[-1.,.8]]
func hands(c,L):
	var near=[]
	var middle=w.coords(L.frame*Vector3(.0,.0,L.z))
	for u in g.units:
		if u.team!=c.team or u.role!="hand" or u.p.distance_squared_to(middle)>46.:continue
		if !g.village.accepts_work(u) or u.task!="" or u.order or u.cargo or u.index<u.route.size() or u.garrison or u.stun>.0:continue
		if !u.get("after_delivery",{}).is_empty() or !u.auto_work or g.orders.waiting(u.id):continue
		near.append(u)
	near.sort_custom(func(a,b):return a.p.distance_squared_to(middle)<b.p.distance_squared_to(middle))
	var back=L.frame.affine_inverse()
	# Working places beside her: on the deck between the props, or on the sand.
	var free=[[1.,.45],[-1.,.45]] if L.mode=="yard" else STANDS.duplicate()
	if loud and near.is_empty():
		for u in g.units:
			if u.team==c.team and u.role=="hand" and u.p.distance_squared_to(middle)<9.:print("IDLE hand at ",u.p," accepts ",g.village.accepts_work(u)," task ",u.task," order ",u.order," cargo ",u.cargo," route ",u.index,"/",u.route.size()," auto ",u.auto_work," chosen ",u in g.chosen)
	for u in near.slice(0,5):
		if L.crew.size()==2:break
		var best=null
		for row in free:
			var stand=beside(L,row[0],row[1])
			if stand==null:continue
			for wide in ([1.35,1.6,1.9] if L.mode=="yard" else [absf(stand.x),1.0,1.2,1.45]):
				var spot=w.coords(L.frame*Vector3(row[0]*wide,.0,row[1]))
				if !w.passable(spot) or w.altitude(spot)<.10 or absf((back*w.spot(spot)).y-stand.y)>.62:continue
				var route=w.path(u.p,spot)
				if route.is_empty() and u.p.distance_to(spot)>.3:break
				var long=.0
				var from=u.p
				for q in route:
					long+=from.distance_to(q)
					from=q
				long+=absf(wide-absf(stand.x))
				if long<7.5 and (best==null or long<best[0]):best=[long,spot,stand,row]
				break
		if loud and best==null:print("NOSTAND ",L.mode," ",L.frame.origin.normalized()," hand ",u.p.distance_to(middle)," stands ",free.map(func(row):return beside(L,row[0],row[1])))
		if best==null or !(u.p.distance_to(best[1])<.12 or g.order(u,best[1])):continue
		u.order=false
		if u.p.distance_to(best[1])<.12:u.goal=best[1]
		# Nobody works across from an empty side at the same rib.
		free=free.filter(func(row):return row[0]!=best[3][0])
		u.next_job=2.
		var at=back*w.spot(best[1])
		L.crew.append({"u":u,"spot":best[1],"at":at,"was":at,"stand":best[2],"side":best[3][0],"state":"walk","way":[],"lean":.0,"swing":.3,"face":Vector3(-best[3][0],.0,.0)})

# Where a man stands so that his mallet meets the planks at this place of the cradle.
func beside(L,side:float,z:float):
	var hull=Transform3D(Basis(Vector3(.0,sin(L.a),cos(L.a)),Vector3(.0,cos(L.a),-sin(L.a)),Vector3(-1.,.0,.0)),Vector3(.0,L.y,L.z)).affine_inverse()
	var x=.38
	while x<1.0:
		var y=Yard.KEEL-.085 if L.mode=="yard" else ground_at(L,side*x,z)
		# He faces her: his right is along the hull.
		var q=hull*(Vector3(side*x,y+.012+BLOW.y,z)+Vector3(-side*BLOW.z,.0,side*BLOW.x))
		var u=q.x/S.x
		if u<-.74 or u>.88:return null
		var keel=girth(u,.0).y-.098*S.y
		var rail=girth(u,1.).y-.098*S.y
		var f=(q.y-keel)/(rail-keel)
		if f<-.1 or f>1.02:
			if L.mode=="yard":return null
			x+=.04
			continue
		if absf(q.z)>=girth(u,clampf(f,.0,1.)).x+.004:return Vector3(side*x,y,z)
		x+=.01
	return null

func ground_at(L,x:float,z:float)->float:
	var p=w.coords(L.frame*Vector3(x,.0,z))
	return (L.frame.affine_inverse()*w.spot(p)).y

func work(L,m,dt):
	var u=m.u
	if u.hp<=0 or !g.village.accepts_work(u) or u.task!="" or u.order or u.transport or u.stun>.0 or u.goal!=m.spot:
		dismiss(L,m,"called")
		return
	u.next_job=2.
	m.was=m.at
	if m.state=="walk":
		if u.index<u.route.size():return
		if u.p.distance_squared_to(m.spot)>.2:
			dismiss(L,m,"stuck")
			return
		if is_instance_valid(u.get("grip")):u.grip.mesh=g.craft.meshes.mallet
		m.state="come"
		m.way=[m.stand]
	# From here on he is ours: the walking pose of the rules has a rest.
	u.cast=maxf(u.cast,.1)
	var left=L.plan.go-L.t if L.phase=="build" else -1.
	if m.state=="work" and left<1.0 and u.contact<=.0:
		# Down with the mallet, round to the stern, both hands on her.
		var stern=L.z-1.60
		var round=m.side*.62
		if L.mode=="yard" and m.side<.0:m.state="watch"      # the barrel stands there
		else:
			m.state="push"
			m.way=[Vector3(round,.0,minf(m.at.z,L.z-1.0)),Vector3(m.side*.30,.0,stern)]
			g.village.fit_tool(u)
	if m.state=="leave":
		m.way=[Vector3(m.side*.74,.0,clampf(m.at.z,.0,.45)),L.frame.affine_inverse()*w.spot(m.spot)]
		m.state="back"
	var pushing=false
	if m.state=="push" and m.way.is_empty():
		if !m.has("from"):m.from=m.at.z
		if L.phase=="slide" and L.z-1.60-m.from<.85:
			pushing=true
			m.at.z=maxf(m.at.z,L.z-1.60)
		m.face=Vector3(-m.side*.12,.0,1.)
	m.lean=move_toward(m.lean,.36 if m.state=="push" and m.way.is_empty() and (pushing or L.phase=="build") else .0,dt*1.6)
	var going=!m.way.is_empty()
	if going:
		var to=m.way[0]-m.at
		to.y=.0
		var step=PACE*dt
		if to.length()<=step:
			m.at.x=m.way[0].x
			m.at.z=m.way[0].z
			m.way.pop_front()
			if m.way.is_empty() and m.state=="come":
				m.state="work"
				m.face=Vector3(-m.side,.0,.0)
				u.swing=.12
			elif m.way.is_empty() and m.state=="back":
				dismiss(L,m)
				return
		else:
			m.at+=to.normalized()*step
			m.face=to.normalized()
	# The deck is a step up from the grass.
	var level=ground_at(L,m.at.x,m.at.z)
	if L.mode=="yard" and absf(m.at.x)<1.0 and m.at.z>-1.1 and m.at.z<1.2:level=Yard.KEEL-.085
	m.at.y=move_toward(m.at.y,level,dt*1.5)
	var way=L.frame.basis*m.face
	var here=w.frame(u.p)
	u.yaw=rotate_toward(u.yaw,atan2(way.dot(here.x),way.dot(here.z)),dt*(9. if going else 7.))
	if going or pushing:
		var pace=.9 if going else clampf(L.vz*.8,.25,.9)
		if u.anim.current_animation!="Running":u.anim.play("Running",.12,pace)
		u.anim.speed_scale=1.
	elif m.state!="work" and u.anim.current_animation!="idle":u.anim.play("idle",.2,.74)
	if m.state!="work":return
	u.swing-=dt
	if L.phase=="build" and left>1.15 and u.swing<=.0 and L.t>=L.plan.ribs[0]+.3:
		u.swing=.80+.061*(u.id%5)
		u.cast=.7
		u.anim.play("hew",.116,g.village.HEW_RATE)
		u.contact=g.village.HEW_STROKE
	elif u.contact<=.0 and u.cast<=.11 and u.anim.current_animation!="idle":u.anim.play("idle",.2,.74)
	if u.contact>.0:
		u.contact-=dt
		if u.contact<=.0:
			strokes+=1
			g.mixbus.work_hit(u.p,u.id,"hammer")
			var hit=hand_pose(L,m,m.at)*BLOW
			var q=pose_transform(L,L.now).affine_inverse()*hit
			var along=clampf(q.x/S.x,-.77,.92)
			var keel=girth(along,.0).y-.098*S.y
			var high=clampf((q.y-keel)/(girth(along,1.).y-.098*S.y-keel),.0,1.)
			var off=absf(absf(q.z)-girth(along,high).x)
			if loud and off>.06:print("MISS ",L.mode," side ",m.side," at ",m.at," stand ",m.stand," head ",q," off ",snappedf(off,.001)," yaw ",snappedf(u.yaw,.01))
			miss=maxf(miss,off)
			var p=w.coords(hit)
			if g.visible_at(p):g.contact(p,"timber",(w.coords(hit-L.frame.basis*m.face*.3)-p).normalized(),.36,clampf(hit.length()-w.R-w.altitude(p),.04,1.2))

func hand_pose(L,m,at:Vector3)->Transform3D:
	var o=L.frame*at
	var p=w.coords(o)
	var basis=w.frame(p).rotated(w.up(p),m.u.yaw)
	if m.lean>.001:basis=basis.rotated(basis.x.normalized(),m.lean)
	return Transform3D(basis,o+w.up(p)*.012)

func pose_hand(L,m):
	if m.state=="walk" or m.u.hp<=0:return
	m.u.node.transform=hand_pose(L,m,m.was.lerp(m.at,clampf(g.step_bank/.025,.0,1.)))

func dismiss(L,m,why=""):
	if loud and why!="":print("SENT AWAY ",L.mode," t ",snappedf(L.t,.01)," ",m.state," ",why," task ",m.u.task," order ",m.u.order," p ",m.u.p," spot ",m.spot," goal ",m.u.goal)
	L.crew.erase(m)
	var u=m.u
	if u.hp<=0:return
	u.contact=.0
	u.cast=minf(u.cast,.05)
	g.village.fit_tool(u)
	if m.state!="walk":
		# He walks the step or two back while he already does what he was told.
		var off=L.frame*m.at-w.spot(u.p)
		if off.length()>.03 and off.length()<3.:ghosts.append({"u":u,"off":off,"t":.0,"long":maxf(.2,off.length()/1.6)})
	if u.task=="":u.next_job=.4

func fade_ghosts(dt):
	for one in ghosts.duplicate():
		one.t+=dt/one.long
		if one.t>=1. or one.u.hp<=0 or one.u.ship:ghosts.erase(one)

# Whoever is on a walk across the place where the boat now stands walks round it.
func step_aside(L):
	var back=L.frame.affine_inverse()
	var far=minf(L.edge,3.)
	for u in g.units:
		if u.ship or u.index>=u.route.size():continue
		var p=back*w.spot(u.p)
		if p.length_squared()>90.:continue
		var from=Vector2(p.x,p.z)
		var crosses=false
		for i in range(u.index,mini(u.route.size(),u.index+14)):
			var q=back*w.spot(u.route[i])
			var to=Vector2(q.x,q.z)
			for k in 5:
				var m=from.lerp(to,k*.25)
				if absf(m.x)<.6 and m.y>L.z-2. and m.y<far:crosses=true
			from=to
		if crosses:g.order(u,u.goal,u.order)
