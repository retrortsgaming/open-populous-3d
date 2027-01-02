extends Node3D
signal changed_land(area)
var long_map=false
const Maps=preload("res://campaign_planets.gd")
const SharedMaps=preload("res://net/shared_maps.gd")
var span=256
var latitude_cap=57.
var profile={}
var stage_index=-1
const DEFAULT_CROWN=Vector2(-3,0)
var CROWN=DEFAULT_CROWN
const DEFAULT_REACH=Vector2(-10,30)
var REACH=DEFAULT_REACH
const W=512
const H=256
const DEFAULT_R=256.0/TAU
var R:float=DEFAULT_R
const DEFAULT_BASE=Vector2(-34,14)
var BASE=DEFAULT_BASE
const DEFAULT_RED=Vector2(32,-22)
var RED=DEFAULT_RED
const DEFAULT_VENT=Vector2(-40,3)
var VENT=DEFAULT_VENT
const DEFAULT_BASIN=Vector2(92,0)
var BASIN=DEFAULT_BASIN
const DEFAULT_ISLET=Vector2(-71,-20)
var ISLET=DEFAULT_ISLET
var plant_mats={}
const DEFAULT_GATES=[Vector2(-15,-17),Vector2(22,14)]
var GATES=DEFAULT_GATES
const DEFAULT_BRIDGES=[Vector2(-25,0),Vector2(-16.5,14)]
var BRIDGES=DEFAULT_BRIDGES
# One hearth for every tribe, by row. In a shared match the map says where.
var homes:Array[Vector2]=[DEFAULT_BASE,DEFAULT_RED]
# How much of the planet the small map shows, in metres.
const DEFAULT_VIEW=Vector2(120,88)
var view=DEFAULT_VIEW
var lava:Array[Vector2i]=[] # cells full of molten rock, only on shared maps
var match_map={} # the map of a shared match, see net/shared_maps.gd
var heights:Image=Image.create_empty(W,H,false,Image.FORMAT_RF)
# Renderer and saves keep the RF image. Movement reads the same float32
# samples without four Image calls for every foot, hit and projectile.
var _samples:=PackedFloat32Array()
# The C++ army keeps a copy: single changes go through put(), a wholesale
# replacement raises the stamp.
var army=null
var relief=0
# The same army once its copy is up to date: it answers height questions.
var quick=null
# Bounded cache of turns, never shared with a unit's mutable route.
const PATH_LIMIT=1024
var _turns:Dictionary={}
var tex:ImageTexture
var noise=FastNoiseLite.new()
var nav:AStarGrid2D=AStarGrid2D.new()
const Plots=preload("res://plots.gd")
var foot_cost
var routes=preload("res://island_paths.gd").new()
var probing=false
var edits=[]
var occupied=[]
var props=[]
var clusters={}
var close_props=[]
# What Flatten Land has cleared for good: [middle, radius, w.phase at the cast]. Saved.
# Trees and stones carry "cleared" themselves, this is for the plants that are only drawn.
var clearings=[]
var sinking=[]   # what goes into the ground right now, see sink(). Only the picture
var cells={}
var revision=0
var chart=Image.create_empty(240,176,false,Image.FORMAT_RGB8)
var map_tex:ImageTexture
var sea_mat:ShaderMaterial
const Horizon=preload("res://atmosphere.gd")
const Looks=preload("res://looks.gd")
const Groves=preload("res://groves.gd")
var groves
var flora # plants for the eye alone, only on shared maps
var mirrors=Horizon.new()
var oak=preload("res://models/oak.glb")
var trees=preload("res://models/tree.glb")
var rocks=preload("res://models/spire.glb")
var fern=preload("res://models/fern.glb")
var stones=preload("res://models/stones.glb")
var layout=562
var rng=RandomNumberGenerator.new()
var ground:MeshInstance3D
var phase=0.0
var fault_glow=1. # 0 when the new earthquake look draws the crack
# One RGBA record per quarter metre, 2 MiB. R and G are one number: where the
# print lies round the grid point (30 steps each way, 17 to a cell, 15 mm apart),
# its bearing (36 steps) and which foot it was. B is the second it was made, A the
# kind of foot (3 bits) and how trodden the cell is (5 bits). Reaching beyond its
# own cell, a print finds a free place next door: two feet stand side by side.
# The first pixel is never stamped: it keeps the clock, so a save needs no more,
# and in A the way of writing: 1 = four bits an offset, eight the bearing.
enum {BARE,BOOT,HERO,SMALL,PAWS,OLD,TALE_SMALL,TALE_PAW}
const PRINT_LIFE=150. # seconds in still weather
const PRINT_CAP=60000
const PRINT_WAY=2
const PRINT_REACH=15./17. # 17 steps a cell: a record may change its cell exactly
const FRESH=20. # seconds in which a print may still change its cell
const PRINT_SIZE=[.0,.088,.114,.062,.056,.088,.080,.056] # as in boot_mark: a sole and a finger's breadth
var trail=Image.create_empty(1024,512,false,Image.FORMAT_RGBA8)
var trail_tex:ImageTexture
var dirty=false
var timer=0.
var print_clock=.0
var snowing=.0
var print_log=PackedInt32Array()
var print_head=0
var print_sweep=.0
# Tracks that belong to a story stay as long as their owner: id -> {cell: colour}
var tale_ways={} # the ways of those tracks: snow_lay.gd presses them in softly
var tales={}
var treads # finds the drawn sole for each step, see treads.gd
func press(p:Vector2,bearing:float,kind:int,tale=0,side=0):
	var grid=p*4.+Vector2(512.,256.)
	var cell=Vector2i(grid.round())
	if cell.x<1 or cell.x>=1023 or cell.y<1 or cell.y>=511:return
	cell=_room(grid,cell,bearing,kind)
	var offset=grid-Vector2(cell)
	var was=trail.get_pixelv(cell)
	var old=was.a8>>5
	var wear=was.a8&31
	if tale==0 and old>=TALE_SMALL:
		if kind>=PAWS:return
		trail.set_pixelv(cell,Color8(was.r8,was.g8,was.b8,old<<5|mini(31,wear+1)))
		_log(cell)
		dirty=true
		return
	if tale!=0 and old>=TALE_SMALL and kind==TALE_PAW:return
	# What a scene lays out never covers a print that was there.
	if tale<0 and old>0:return
	var code=_code(offset,bearing,side)
	var ink=Color8(code>>8,code&255,int(print_clock),kind<<5|mini(31,wear+(1 if kind<PAWS else (4 if kind==TALE_SMALL else 0))))
	trail.set_pixelv(cell,ink)
	if tale!=0:tales[tale][cell]=ink
	elif kind<=PAWS:_log(cell)
	trail.set_pixel(0,0,Color8(int(print_clock),0,0,PRINT_WAY))
	dirty=true

static func _code(offset:Vector2,bearing:float,side:int)->int:
	var x:int=clampi(floori((offset.x/PRINT_REACH*.5+.5)*30.),0,29)
	var y:int=clampi(floori((offset.y/PRINT_REACH*.5+.5)*30.),0,29)
	return ((x*30+y)*36+posmod(roundi(bearing/TAU*36.),36))*2+(1 if side else 0)

# What lies in a cell: [place, bearing, kind, right foot], or [] for nothing.
func print_at(cell:Vector2i)->Array:
	var c=trail.get_pixelv(cell)
	var kind:int=c.a8>>5
	if kind==0:return []
	var code:int=c.r8<<8|c.g8
	var lies=(Vector2(code/2160,code/72%30)+Vector2(.5,.5))/30.*2.*PRINT_REACH-Vector2.ONE*PRINT_REACH
	return [(Vector2(cell)-Vector2(512.,256.)+lies)*.25,(code/2%36)*TAU/36.,kind,code&1]

# The nearest grid point, or a free one next to it that the whole print can still
# be read from: the ground looks at the four round every spot. Where all are taken
# the oldest print goes.
func _room(grid:Vector2,near:Vector2i,bearing:float,kind:int)->Vector2i:
	var size:float=PRINT_SIZE[kind]
	var most=_most(grid,bearing,kind)
	var base=Vector2i(grid.floor())
	var best=near
	var score=-INF
	for i in 4:
		var cell=base+Vector2i(i&1,i>>1)
		var off=(grid-Vector2(cell)).abs()
		if cell!=near and (off.x>most.x or off.y>most.y):continue
		if cell.x<1 or cell.x>=1023 or cell.y<1 or cell.y>=511:continue
		var c=trail.get_pixelv(cell)
		var there:int=c.a8>>5
		var worth:float
		if there==0:worth=1000.-off.length()
		elif there>=OLD:worth=-1. if cell==near else -2.
		else:
			var gap=(print_at(cell)[0]-grid*.25+Vector2(128.,64.)).length()
			# Its own print again, or almost: that one is trodden over.
			worth=2000. if gap<size*.36 else posmod(int(print_clock)-c.b8,255)+gap*2.
		if worth>score:
			score=worth
			best=cell
	if score<.0 or score>=FRESH:return best
	# Only fresh ones all round: perhaps one of them can lie in another cell.
	# If need be 2 cm aside: better than to lose the step.
	for slack in [.0,.09]:
		for i in 4:
			var cell=base+Vector2i(i&1,i>>1)
			var off=(grid-Vector2(cell)).abs()
			if (cell==near or (off.x<=most.x and off.y<=most.y)) and _give_way(cell,slack):return cell
	return best

# How far from a grid point a print may lie and still be read whole.
func _most(grid:Vector2,bearing:float,kind:int)->Vector2:
	var size:float=PRINT_SIZE[kind]
	var long=Vector2(absf(cos(bearing)),absf(sin(bearing)))*.56*size+Vector2(absf(sin(bearing)),absf(cos(bearing)))*.30*size
	var span_x=.25*maxf(.44,cos((grid.y-256.)*.25/R))
	return Vector2(minf(PRINT_REACH,1.-long.x/span_x),minf(PRINT_REACH,1.-long.y*4.))

# A fresh print moves its record to another of its own four cells, if one is free.
# It stays where it lies on the ground; only so do four paws on one spot all fit.
func _give_way(cell:Vector2i,slack:float)->bool:
	if cell.x<1 or cell.x>=1023 or cell.y<1 or cell.y>=511:return false
	var lies=print_at(cell)
	if lies.is_empty() or lies[2]>PAWS or posmod(int(print_clock)-trail.get_pixelv(cell).b8,255)>FRESH:return false
	var grid:Vector2=lies[0]*4.+Vector2(512.,256.)
	var most=_most(grid,lies[1],lies[2])
	var base=Vector2i(grid.floor())
	for i in 4:
		var to=base+Vector2i(i&1,i>>1)
		if to==cell or to.x<1 or to.x>=1023 or to.y<1 or to.y>=511:continue
		var off=(grid-Vector2(to)).abs()
		if off.x>most.x+slack or off.y>most.y+slack:continue
		var there=trail.get_pixelv(to)
		if there.a8>>5!=0:continue
		var c=trail.get_pixelv(cell)
		var code=_code((grid-Vector2(to)).clamp(-most,most),lies[1],lies[3])
		trail.set_pixelv(to,Color8(code>>8,code&255,c.b8,lies[2]<<5|(there.a8&31)))
		trail.set_pixelv(cell,Color8(0,0,0,c.a8&31))
		# It fades at its own time: the queue finds it by the second it was made.
		print_log.append((to.y*1024+to.x)<<8|c.b8)
		return true
	return false

func _log(cell:Vector2i):
	print_log.append((cell.y*1024+cell.x)<<8|int(print_clock))

func stamp_print(p:Vector2,bearing:float,large:bool):
	press(p,bearing,HERO if large else BOOT)

func pressed(p:Vector2)->bool:
	var cell=Vector2i((p*4.+Vector2(512.,256.)).round())
	return cell.x<1 or cell.x>=1023 or cell.y<1 or cell.y>=511 or trail.get_pixelv(cell).a8>>5>0

# A mission lays the tracks of somebody who passed before. They go with the
# node it gets back, as its other clues do.
func tell(steps:Array,kind:int)->Node3D:
	var node=Node3D.new()
	var id=node.get_instance_id()
	tales[id]={}
	for s in steps:press(s[0],s[1],kind,id,s[2] if s.size()>2 else false)
	if kind==TALE_SMALL:tale_ways[id]=steps.map(func(s):return s[0])
	node.tree_exiting.connect(forget.bind(id))
	return node

func forget(id):
	for cell in tales.get(id,{}):
		if trail.get_pixelv(cell).a8>>5>=OLD:trail.set_pixelv(cell,Color8(0,0,0,0))
	tales.erase(id)
	tale_ways.erase(id)
	dirty=true

# Prints are gone from sight before they leave the record, so this can wait
# for a quiet moment. A trodden cell gets one step cleaner with each.
func _sweep():
	var now=int(print_clock)
	var end=print_log.size()
	while print_head<end:
		var v=print_log[print_head]
		var birth=v&255
		if posmod(now-birth,255)<PRINT_LIFE and end-print_head<PRINT_CAP:break
		print_head+=1
		var cell=Vector2i((v>>8)&1023,v>>18)
		var c=trail.get_pixelv(cell)
		var kind=c.a8>>5
		var wear=maxi(0,(c.a8&31)-1)
		if kind>=BOOT and kind<=PAWS and c.b8==birth:
			c=Color8(0,0,0,0)
			kind=BARE
		trail.set_pixelv(cell,Color8(c.r8,c.g8,c.b8,kind<<5|wear))
		dirty=true
	if print_head>8192:
		print_log=print_log.slice(print_head)
		print_head=0

func foot(u):
	var stride=.597 if u.hero else .461
	var dv:Vector2=u.p-u.get("last_step",u.p)
	if u.has("last_step") and dv.length_squared()<stride*stride:return
	var forward=dv.normalized() if dv.length_squared()>.0001 and dv.length_squared()<1. else Vector2(sin(u.yaw),cos(u.yaw))
	u.last_step=u.p
	if !u.has("heel"):u.heel=1
	# The frame that shows this foot on the ground says where it stands.
	if treads and treads.ask(u):return
	u.heel=-u.heel
	var side=forward.orthogonal()*u.heel*(.048 if u.hero else .032)
	press(u.p+side,forward.angle()-u.heel*.065,HERO if u.hero else BOOT,0,u.heel<0)

var wiped=0 # how often fresh snow began
func clear_snow():
	wiped+=1
	trail.fill(Color(0,0,0,0))
	print_log.clear()
	print_head=0
	trail.set_pixel(0,0,Color8(int(print_clock),0,0,PRINT_WAY))
	for id in tales:
		for cell in tales[id]:trail.set_pixelv(cell,tales[id][cell])
	dirty=true

func restore_trail(data):
	print_clock=.0
	clear_snow()
	if data.get("sole_records",false) and data.trail[3] in [1,PRINT_WAY]:
		trail.set_data(1024,512,false,Image.FORMAT_RGBA8,data.trail if data.trail[3]==PRINT_WAY else _rewrite(data.trail))
		print_clock=float(data.trail[0])
		_recall(data.trail)
	elif data.get("sole_records",false):
		# Build 45 before the snow was worked over: full offsets, bearing, size.
		var words:PackedInt32Array=data.trail.to_int32_array()
		for i in words.size():
			if words[i]==0:continue
			var v=words[i]
			var at=Vector2(i%1024-512,(i>>10)-256)+Vector2(v&255,(v>>8)&255)/255.-Vector2(.5,.5)
			press(at*.25,((v>>16)&255)/255.*TAU,HERO if ((v>>24)&255)>200 else BOOT)
	else:
		# Older saves used one dark heel and a half-strength adjacent toe.
		var old:PackedByteArray=data.trail
		for i in old.size():
			if old[i]<179:continue
			var pt=Vector2(i%2048-1024,(i>>11)-512)*.125
			var direction=.0
			for d in [1,-1,2048,-2048,2049,-2049,2047,-2047]:
				var k=i+d
				if k>=0 and k<old.size() and old[k]>=120 and old[k]<=130:
					direction=Vector2((k%2048)-(i%2048),(k>>11)-(i>>11)).angle()
					break
			stamp_print(pt,direction,false)
	dirty=false

# Prints of a save from before each foot had its exact place.
static func _rewrite(bytes:PackedByteArray)->PackedByteArray:
	var out=bytes.duplicate()
	var words:PackedInt32Array=bytes.to_int32_array()
	for i in range(1,words.size()):
		var v=words[i]
		if v==0 or ((v>>29)&7)==0:continue
		var code=_code(Vector2(((v>>4)&15)+.5,(v&15)+.5)/16.-Vector2(.5,.5),((v>>8)&255)/255.*TAU,(i^(i>>10))&1)
		out[i*4]=code>>8
		out[i*4+1]=code&255
	out[3]=PRINT_WAY
	return out

# The queue in which prints fade is worked out again from the prints.
func _recall(bytes:PackedByteArray):
	var words:PackedInt32Array=bytes.to_int32_array()
	var ages=[]
	ages.resize(256)
	for i in 256:ages[i]=PackedInt32Array()
	var now=int(print_clock)
	for i in words.size():
		var v=words[i]
		if v==0 or i==0:continue
		var top=(v>>24)&255
		var kind=top>>5
		var birth=(v>>16)&255
		var age=posmod(now-birth,255)
		if kind>=BOOT and kind<=PAWS:ages[age].append(i<<8|birth)
		# The rest of the wear came from steps since covered by others.
		for n in (top&31)-(1 if kind>=BOOT and kind<PAWS else 0):
			var then=posmod(i*7+n*37,int(PRINT_LIFE))
			ages[then].append(i<<8|posmod(now-then,255))
	print_log.clear()
	print_head=0
	for age in range(255,-1,-1):print_log.append_array(ages[age])

const ISLES=[
	[-34,14,16.3,12.7],[-31,8,9.5,8.5],[-40,7,10.4,8.2],[-41,22,10,8],[-29,24,7,5],
	[-43,-16,10,9],[-37,-23,14,10],[-23,-21,14,9],[-15,-17,13,12],[-20,-10,8.6,9.0],
	[-3,-11,11,8],[-3,0,6.6,9.5],[1,8,8,6.6],[-1,15,15,7],[13,13,11,9],
	[22,14,11,11],[29,7,8,12],[30,-5,6.3,11],[34,-16,11,9],[32,-22,14,10],
	[18,-19,12,8],[6,-17,9,8],[16,-6,5.4,4.6],[18,26,6.8,5],[45,2,4,8],
	[-10,29,8,4],[-21,38,10,8],[-52,-3,3,7],[54,-12,6,9],[1,-28,6,3],
	[-60,18,4,7],[-51,38,12,6],[1,35,5,6],[42,26,5,8]]
const PEAKS=[
	[-44,11,5.8,5.4],[-40,3,5.,3.8],[-36,23,4.8,4.7],[-25,19,3.8,2.7],[-19,-19,5.,2.8],
	[-36,-24,8.,6.],[-30,-20,5.,3.6],[-11,-10,3.8,2.3],[5,-17,6.6,4.4],[32,-14,5.,4.7],
	[19,-20,5.,3.8],[29,12,5.,4.],[-2,17,5.,3.6],[13,8,4.6,3.1],[-3,-2,2.5,2.4]]
func configure_campaign(index:int):
	profile=Maps.profile(index)
	stage_index=index if !profile.is_empty() else -1
	span=profile.get("span",256)
	latitude_cap=span*.25-7.
	R=span/TAU
	BASE=profile.get("base",DEFAULT_BASE)
	RED=profile.get("red",DEFAULT_RED)
	VENT=profile.get("vent",DEFAULT_VENT)
	ISLET=profile.get("islet",DEFAULT_ISLET)
	BASIN=profile.get("basin",DEFAULT_BASIN)
	CROWN=profile.get("crown",DEFAULT_CROWN)
	REACH=profile.get("reach",DEFAULT_REACH)
	GATES=profile.get("gates",DEFAULT_GATES)
	BRIDGES=profile.get("bridges",DEFAULT_BRIDGES)
	if !profile.is_empty():
		layout=profile.seed
		long_map=true
	homes=[BASE,RED]
# A fair map for 2 to 4 tribes. BASE and RED stay the first two homes for what
# only looks; rules read homes[row].
func configure_shared(id:String,seed0:int)->bool:
	match_map=SharedMaps.find(id)
	if match_map.is_empty():return false
	layout=seed0
	long_map=true
	homes=match_map.homes
	BASE=homes[0]
	RED=homes[1]
	GATES=match_map.gates
	CROWN=GATES[-1]
	REACH=GATES[0]
	# No channel to bridge: the two marks lie in open sea.
	BRIDGES=[Vector2(0,61),Vector2(0,-61)]
	if match_map.large:view=DEFAULT_VIEW*(1.62 if match_map.wide else 1.25)
	BASIN=SharedMaps.BASIN
	ISLET=SharedMaps.ISLET
	VENT=Vector2.ZERO if match_map.get("fire",false) else SharedMaps.VENT
	if match_map.wide:
		# Far behind the last home, where the two ends of the chart meet.
		BASIN=Vector2(-118,0)
		ISLET=Vector2(114,30)
		VENT=Vector2(116,-28)
	return true
func _ready():
	RenderingServer.global_shader_parameter_set("tide_radius",float(R))
	if stage_index>=0:
		build_islands()
		if !valid_layout():push_error("Disconnected campaign stage "+str(stage_index))
	for attempt in (0 if stage_index>=0 else 9):
		build_islands()
		if valid_layout():break
		print("Reroll disconnected or bypassed crossings ",layout)
		layout=(match_map.seed_base if !match_map.is_empty() else 562) if attempt>=7 else 100000+posmod(layout*47+22861,900000)
	# Install after all temporary bridge probes and layout rerolls.
	foot_cost=preload("res://terrain_weights.gd").new(self)
	create_surface()
func valid_layout():
	probing=true
	var accepted=_test_crossings()
	probing=false
	return accepted
func _test_crossings():
	if stage_index>=0:return Maps.validate(self)
	if !match_map.is_empty():return SharedMaps.valid(self)
	# Probe the route on a temporary navigation mask, leaving the height map intact.
	for i in 2:
		if !path(BASE,GATES[i]).is_empty() or path(RED,GATES[i]).is_empty():return false
		reshape(BRIDGES[i],true,BASE)
		var edit=edits.pop_back()
		for q in edit[1]:nav.set_point_solid(Vector2i(q[0],q[1]),q[3]<.13)
		var crossed=!path(BASE,GATES[i]).is_empty()
		for q in edit[1]:nav.set_point_solid(Vector2i(q[0],q[1]),q[2]<.13)
		if !crossed:return false
	if long_map:
		if path(RED,CROWN).is_empty() or !path(RED,REACH).is_empty() or !path(BASE,REACH).is_empty():return false
	return true
func build_islands():
	# Layout generators and their temporary bridge probes own the grid.
	_samples.clear()
	invalidate_paths()
	rng.seed=layout
	noise.seed=layout+213
	noise.frequency=.135
	noise.fractal_octaves=4
	nav.region=Rect2i(-254,-124,508,248)
	nav.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	nav.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	nav.update()
	if stage_index>=0:
		Maps.build(self)
		_far_side()
		return
	if !match_map.is_empty():
		SharedMaps.build(self)
		return
	var islands=ISLES.duplicate(true)
	for j in islands.size():
		var island=islands[j]
		var d=.49 if j<21 else 2.85
		island[0]+=rng.randf_range(-d,d)
		island[1]+=rng.randf_range(-d,d)
		island[2]*=rng.randf_range(.96,1.04) if j<21 else rng.randf_range(.68,1.19)
		island[3]*=rng.randf_range(.96,1.04) if j<21 else rng.randf_range(.65,1.27)
	islands.append([-71,-20,8.5,7.])
	for i in 52:
		var x=rng.randf_range(-112,112)
		var y=rng.randf_range(-51,51)
		if (abs(x)>69 or abs(y)>47) and Vector2(x,y).distance_to(ISLET)>20:islands.append([x,y,rng.randf_range(3,14),rng.randf_range(3,9)])
	heights.fill(Color(-2.2,0,0))
	nav.fill_solid_region(nav.region,true)
	routes.reset()
	for island in islands:
		var cx=float(island[0])
		var cy=float(island[1])
		var ax=float(island[2])
		var ay=float(island[3])
		for y in range(maxi(-124,int((cy-ay-3)*2)),mini(124,int((cy+ay+3)*2))):
			for x in range(maxi(-254,int((cx-ax-3)*2)),mini(254,int((cx+ax+3)*2))):
				var u=x*.5
				var v=y*.5
				var d=Vector2((u-cx)/ax,(v-cy)/ay).length()
				var n=noise.get_noise_2d(u,v)
				var h=minf((1.0-d)*6.8,1.08)+n*.79+noise.get_noise_2d(u*3.4,v*3.4)*.1
				if h>.25:
					h+=smoothstep(.25,1.3,h)*maxf(0.,noise.get_noise_2d(u*.47,v*.47))*.84
				if h>raw(x,y):put(x,y,h)
	for peak in PEAKS.duplicate(true):
		peak[0]+=rng.randf_range(-1.6,1.6)
		peak[1]+=rng.randf_range(-1.6,1.6)
		peak[3]*=rng.randf_range(.69,1.26)
		var r=ceili(peak[2]*2.)
		for y in range(-r,r+1):
			for x in range(-r,r+1):
				var a=int(peak[0]*2)+x
				var b=int(peak[1]*2)+y
				var f=smoothstep(1.,.04,Vector2(x,y).length()/(peak[2]*2.))
				var h=raw(a,b)
				if h>.22:put(a,b,h+f*peak[3]*(.85+noise.get_noise_2d(a*.72,b*.72)*.43))
	# A fixed rim, cone and lake keep the crater visible from the village.
	for y in range(-13,14):
		for x in range(-13,14):
			var q=Vector2(x,y)*.5
			var d=q.length()+noise.get_noise_2d(x*1.65,y*1.65)*.32
			var top=2.41+smoothstep(1.48,2.95,d)*1.46+noise.get_noise_2d(x,y)*.38
			var a=int(VENT.x*2)+x
			var b=int(VENT.y*2)+y
			put(a,b,lerpf(top,raw(a,b),smoothstep(2.85,6.35,d)))
	for p in [BASE,RED,ISLET]+GATES:
		for y in range(-10,11):
			for x in range(-10,11):
				var a=int(p.x*2)+x
				var b=int(p.y*2)+y
				put(a,b,lerpf(1.02,raw(a,b),smoothstep(2.6,5.1,Vector2(x,y).length()*.5)))
	if long_map:
		# The Crown has a raised central dais and ridged approaches. The
		# last beacon sits behind a ring of navigable open water. There is
		# space to land from either direction or raise a causeway.
		for gate in [CROWN,REACH]:
			for y in range(-23,24):
				for x in range(-28,29):
					var delta=Vector2(x,y)*.5
					var k=Vector2i(gate*2.)+Vector2i(x,y)
					var v=raw(k.x,k.y)
					var grit=noise.get_noise_2d(k.x*.83,k.y*.83)
					if gate==CROWN:
						var d=delta.length()+grit*.33
						if d>4.7:continue
						v=lerpf(1.47+.086*grit,v,smoothstep(2.5,4.7,d))
					else:
						var angle=delta.angle()
						var d=(delta/Vector2(1.27,.91)).length()+.23*sin(angle*5.2)+grit*.7
						var shore=6.01+.41*cos(angle*3.)
						var desired=minf(1.03+grit*.37,(shore-d)*.91)
						desired=lerpf(1.02,desired,smoothstep(2.44,4.,d))
						v=lerpf(maxf(-2.2,desired),v,smoothstep(8.11,10.43,d))
					put(k.x,k.y,v)
	# Clear both starting channels, keeping two distinct ways to invade.
	for k in 2:
		var s=BRIDGES[k]
		for y in range(-13,14):
			for x in range(-13,14):
				var p=Vector2(x,y)*.5
				var a=int(round(s.x*2))+x
				var b=int(round(s.y*2))+y
				var dir=(GATES[k]-BASE).normalized()
				var cut=Vector2(p.dot(dir)/2.86,p.dot(dir.orthogonal())/6.4).length()
				var bank=1.-smoothstep(2.1,4.7,absf(p.dot(dir.orthogonal())))
				var edge=smoothstep(2.45,4.0,absf(p.dot(dir)))*bank
				var h=maxf(raw(a,b),lerpf(-2.2,1.1,edge))
				put(a,b,minf(h,(cut-1)*1.95))
	_far_side()
func _far_side():
	var east=roundi(BASIN.x*2.)
	for y in range(-59,60):
		for x in range(-59,60):
			var q=Vector2(x,y)*.5
			var r=q.length()
			if r>29.:continue
			var theta=q.angle()
			var n=noise.get_noise_2d(x*.84+31,y*.84)
			var shore=20.15+1.62*sin(theta*5.)+.96*cos(theta*7.)+n*1.14
			var rim=smoothstep(6.45,12.85,r)
			var cliff=smoothstep(-.42,.58,sin(3.*theta+.94))
			var h=.58+.16*n+rim*(2.18+.63*n+.43*cos(theta*4.))
			h+=.46*(1.-smoothstep(.71,2.4,r))
			h+=smoothstep(15.,18.,r)*cliff*(1.+n)
			h=minf(h,(shore-r)*(.6+cliff*1.67))
			var channel=minf(absf(q.x),absf(q.y))+.16*n
			var mouth=maxf(0.,r-8.5)
			var inlet=(channel-.84-.088*mouth)*1.59
			h=lerpf(h,minf(h,inlet),smoothstep(8.7,11.4,r))
			h=lerpf(maxf(-2.2,h),raw(east+x,y),smoothstep(26.,29.,r))
			put(east+x,y,h)
func bind_sky(mat:ShaderMaterial):
	Horizon.bind(mat,true)
func reflect_fleet(game,extra=null):
	mirrors.reflect_scene(game,extra)
	if DisplayServer.get_name()!="headless":wind_frame(game)

# One shared weather state keeps the standing, occluded and falling versions
# of each tree in phase. Moving Gusts follow the same world centre as Gale.
var meadow
func wind_frame(game):
	var now:float=game.flytime if game.front else game.elapsed+game.step_bank
	var dir=Vector2.from_angle(.36+.24*sin(.095*now)+.11*sin(.274*now))
	var force:float=clampf(game.climate.state.w,.0,1.)
	var air=game.climate.hour()
	if air!=null:force=maxf(force,air.wind)
	RenderingServer.global_shader_parameter_set("forest_weather",Vector4(now,force,dir.x,dir.y))
	if game.settings and !(match_map.has("country") and match_map.country.has("bare")) and (meadow or game.settings.meadow!="Off"):
		if !meadow:meadow=preload("res://meadow.gd").new()
		meadow.sync(self,game,now)
	var influence=Vector4.ZERO
	if game.rites!=null and !game.front:
		for zone in game.rites.zones:
			if zone.id!="gale":continue
			var power:float=smoothstep(.04,.77,zone.age)*smoothstep(.0,.97,zone.life-zone.age)
			if power<=influence.w:continue
			var eye=up(zone.p)*R
			influence=Vector4(eye.x,eye.y,eye.z,power)
	RenderingServer.global_shader_parameter_set("forest_gale",influence)
	if flora:flora.sync(game)
# Passages of globe.gdshader that are switched on, by look.
static func surface_looks()->Array:
	var out=[]
	for pair in [["swell","SEA_SWELL"],["sea_moods","SEA_MOODS"],["night_side","NIGHT_SIDE"],["wet_weather","WET_LAND"]]:
		if Looks.on(pair[0]):out.append(pair[1])
	if !Looks.on("build_holo"):out.append("PLOT_GLAZE")
	return out
func create_surface():
	trail.set_pixel(0,0,Color8(0,0,0,PRINT_WAY))
	_samples=heights.get_data().to_float32_array()
	relief+=1
	quick=null
	tex=ImageTexture.create_from_image(heights)
	sea_mat=ShaderMaterial.new()
	sea_mat.shader=preload("res://shader_variant.gd").pick("res://globe.gdshader",surface_looks())
	sea_mat.set_shader_parameter("field",tex)
	for pair in [["look_ground","ground_material"],["look_shore","wet_sand"],["look_rock","rock_strata"],["look_snow","winter_ground"]]:
		sea_mat.set_shader_parameter(pair[0],Looks.on(pair[1]))
	sea_mat.set_shader_parameter("domain",span/256.)
	sea_mat.set_shader_parameter("villages",Vector4(BASE.x+2.,BASE.y+1.15,RED.x-2.,RED.y+1.5))
	sea_mat.set_shader_parameter("landmarks",Vector4(VENT.x,VENT.y,BASIN.x,BASIN.y))
	if match_map.has("lift"):sea_mat.set_shader_parameter("crater_lift",match_map.lift)
	sea_mat.set_shader_parameter("reflection_curve",.0118*256./span)
	if stage_index>=0:
		var tint=profile.ecology
		sea_mat.set_shader_parameter("turf_tint",Vector3(tint[0],tint[1],tint[2]))
	elif !match_map.is_empty():sea_mat.set_shader_parameter("turf_tint",Vector3(match_map.tint[0],match_map.tint[1],match_map.tint[2]))
	Horizon.bind(sea_mat,false)
	trail_tex=ImageTexture.create_from_image(trail)
	sea_mat.set_shader_parameter("tracks",trail_tex)
	var mesh=SphereMesh.new()
	mesh.radius=R
	mesh.height=2*R
	# Double the shoreline tessellation. Land follows the same bilinear
	# half-metre elevation samples used by the navigation and foot solver.
	mesh.radial_segments=span*4
	mesh.rings=span*2-1
	ground=MeshInstance3D.new()
	ground.material_override=sea_mat
	ground.extra_cull_margin=6
	if !preload("res://looks.gd").on("ground_tiles") or !preload("res://ground_tiles.gd").cut(ground,mesh):ground.mesh=mesh
	add_child(ground)
	refresh_chart()
# Trodden ground in a shared match: every tribe gets its share of the twenty
# places the ground can show, and each way leads to the nearest hearth.
func tread_yards():
	if match_map.is_empty():return
	var own=homes.map(func(_home):return [])
	for o in occupied:
		if o[0] in GATES:continue
		for i in homes.size():
			if o[0].distance_to(homes[i])<13.:own[i].append(o[0])
	var sites=PackedVector2Array()
	var yards=PackedVector2Array()
	for k in 20:
		for i in homes.size():
			if k>=own[i].size() or sites.size()>=20:continue
			sites.append(own[i][k])
			yards.append(homes[i]+Vector2(2.,1.15))
	var count=sites.size()
	sites.resize(20)
	yards.resize(20)
	for pair in [["sites",sites],["site_count",count],["yards",yards],["yard_ways",true]]:sea_mat.set_shader_parameter(pair[0],pair[1])
func load_heights(bytes:PackedByteArray):
	# A checkpoint can restore a bridge mid-rise, before prop placement.
	heights.set_data(W,H,false,Image.FORMAT_RF,bytes)
	_samples=bytes.to_float32_array()
	easing.clear()
	relief+=1
	quick=null
	invalidate_paths()

func invalidate_paths():
	_turns.clear()

func put(x:int,y:int,h:float):
	var col:int=(x+256)&(W-1)
	var row:int=clampi(y+128,0,H-1)
	heights.set_pixel(col,row,Color(h,0,0))
	if !_samples.is_empty():_samples[row*W+col]=h
	if army:army.raise(row*W+col,h)
	if !_turns.is_empty():invalidate_paths()
	if nav.is_in_bounds(x,y):
		nav.set_point_solid(Vector2i(x,y),h<.13)
		routes.stamp(x,y,h<.13)
# A height a story scene borrows (stage_ground.gd). The walking grid is not told:
# the same scene puts the old height back before anybody takes a step.
func lend(x:int,y:int,h:float):
	var col:int=(x+256)&(W-1)
	var row:int=clampi(y+128,0,H-1)
	heights.set_pixel(col,row,Color(h,0,0))
	if !_samples.is_empty():_samples[row*W+col]=h
	if army:army.raise(row*W+col,h)
func raw(x:int,y:int)->float:
	return heights.get_pixel(posmod(x+256,W),clampi(y+128,0,255)).r
func altitude(p:Vector2)->float:
	if quick:return quick.height(p)
	var a:Vector2=p*2
	var x:int=floori(a.x)
	var y:int=floori(a.y)
	var fx:float=a.x-x
	# Before create_surface(), generation writes directly to heights.
	if _samples.is_empty():
		return lerpf(lerpf(raw(x,y),raw(x+1,y),fx),lerpf(raw(x,y+1),raw(x+1,y+1),fx),a.y-y)
	# Wrap at the longitude seam and clamp both rows at the poles.
	var left:int=(x+256)&(W-1)
	var right:int=(x+257)&(W-1)
	var top:int=clampi(y+128,0,H-1)*W
	var bottom:int=clampi(y+129,0,H-1)*W
	var first:float=lerpf(_samples[top+left],_samples[top+right],fx)
	var second:float=lerpf(_samples[bottom+left],_samples[bottom+right],fx)
	return lerpf(first,second,a.y-y)

func up(p:Vector2)->Vector3:
	var t:float=p.x/R
	var l:float=p.y/R
	var c:float=cos(l)
	return Vector3(sin(t)*c,-sin(l),cos(t)*c)

func frame(p:Vector2)->Basis:
	var t:float=p.x/R
	var l:float=p.y/R
	var st:float=sin(t)
	var ct:float=cos(t)
	var cl:float=cos(l)
	var u:=Vector3(st*cl,-sin(l),ct*cl)
	var right:=Vector3(ct,0,-st)
	return Basis(right,u,right.cross(u))

func spot(p:Vector2,h=0.0)->Vector3:
	if quick:return quick.spot(p,h)
	return up(p)*(R+maxf(0,altitude(p))+h)
func coords(v:Vector3)->Vector2:
	return Vector2(atan2(v.x,v.z),-asin(clampf(v.normalized().y,-1,1)))*R
func pick(cam:Camera3D,s:Vector2):
	var o=cam.project_ray_origin(s)
	var d=cam.project_ray_normal(s)
	var t=-o.dot(d)
	if t<=0:return null
	var near2=o.length_squared()-t*t
	if near2>pow(R+4,2):return null
	var a=maxf(.1,t-sqrt(maxf(0,pow(R+7.5,2)-near2)))
	var b=t-sqrt(maxf(0,R*R-near2))
	for j in 28:
		var v=o+d*a
		var p=coords(v)
		var dif=v.length()-R-maxf(0,altitude(p))
		if dif<.016:return p
		a+=maxf(.03,dif*.69)
		if a>=b:return coords(o+d*b) if near2<R*R else null
	return coords(o+d*a) if near2<R*R else null
# Model-space footprint of the flared lookout roots at 2.18 scale and
# 1.10 width. Navigation radii describe paths, not the mesh in contact.
const ROOT_RADIUS=.88
func firm_ground(p:Vector2,radius:float,drop:float,rise:float)->bool:
	return Plots.firm(self,p,radius,drop,rise)

func tower_ground(p:Vector2,factor=1.)->bool:
	# Leave room for curvature and the small movement on a shot. The
	# lowest root is buried 0.135 m in level ground on a full-size post.
	return firm_ground(p,ROOT_RADIUS*factor,.102*factor,.125*factor)

func build_ground(p:Vector2,kind:String,factor=1.)->bool:
	return edits.is_empty() and Plots.holds(self,p,kind,factor)

# Small bumps are no reason to refuse: the builders level them (plots.gd).
# The answer is kept until something changes, the pointer asks many times.
var _bed=[null,[]]
func levelling(p:Vector2,kind:String,factor=1.)->Array:
	if !edits.is_empty() or !Plots.SHAPES.has(kind):return []
	var now=[p,kind,factor,revision,occupied.size(),soil,relief]
	if _bed[0]!=now:_bed=[now,Plots.level(Plots.Land.new(self),p,kind,factor)]
	return _bed[1]
func plot_ground(p:Vector2,kind:String,factor=1.)->bool:
	return build_ground(p,kind,factor) or !levelling(p,kind,factor).is_empty()
# Before the new building is entered in occupied. For the rules the plot is level
# at once, so nobody has to wait for it; only the eye sees the earth move (_ease).
func prepare_plot(p:Vector2,kind:String,factor=1.):
	if build_ground(p,kind,factor):return
	var points=levelling(p,kind,factor)
	if points.is_empty():return
	var plants=props.filter(func(o):return p.distance_to(o.p)<4.5).map(func(o):return [o,altitude(o.p)])
	var gone=[]
	for c in points:
		gone.append([(c[0]+256)&(W-1),clampi(c[1]+128,0,H-1),raw(c[0],c[1])-c[2]])
		put(c[0],c[1],c[2])
	for row in plants:row[1]-=altitude(row[0].p)
	easing.append([.0,gone,plants.filter(func(row):return absf(row[1])>.004)])
	revision+=1
	lock_sites()
	var cell=Vector2i((p*2).round())
	charts.append(cell)
	changed_land.emit(Rect2i(cell-Vector2i(13,13),Vector2i(27,27)))
	for row in plants:position_prop(row[0])
	if groves:groves.disturb(p,7.)
	stale=true
	if !lazy:dress()

# What still shows of the old ground: [age, [column, row, metres], [plant, metres]].
# Only the picture, never the rules and never saved.
const EASE=.55
var easing=[]
func _surface()->Image:
	if easing.is_empty():return heights
	var view:Image=heights.duplicate()
	for e in easing:
		var left=1.-smoothstep(.0,EASE,e[0])
		for c in e[1]:view.set_pixel(c[0],c[1],Color(view.get_pixel(c[0],c[1]).r+c[2]*left,0,0))
	return view
func _ease(dt:float):
	for e in easing:
		e[0]+=dt
		var left=1.-smoothstep(.0,EASE,e[0])
		for row in e[2]:
			var o=row[0]
			if !o.has("staged"):o.mm.set_instance_transform(o.id,o.view_pose.translated(up(o.p)*row[1]*left))
	easing=easing.filter(func(e):return e[0]<EASE)
	tex.update(_surface())

func watch_plot(anchor:Vector2,offset:Vector2,near:float,far:float,avoid:Array,blocks=occupied):
	# Search by distance from the design point, without consuming map RNG.
	# Do not flatten a cliff or move the guard out of its own district.
	var hit=watch_ring(anchor,offset,near,far,avoid,blocks,.24,0,11)
	if hit!=null:return hit
	# A narrow flat shelf may fall between samples. Check the same
	# side of the camp closely before displacing a guard across a road.
	if near>=3.:
		hit=watch_ring(anchor,offset,maxf(near,offset.length()-.26),far,avoid,blocks,.06,1,39)
		if hit!=null:return hit
	return watch_ring(anchor,offset,near,far,avoid,blocks,.24,11,27)

func watch_ring(anchor:Vector2,offset:Vector2,near:float,far:float,avoid:Array,blocks:Array,spacing:float,first:int,limit:int):
	var target=anchor+offset
	for ring in range(first,limit):
		var points=maxi(1,ring*7)
		for j in points:
			var p=target+Vector2.from_angle((j+.5*(ring%2))*TAU/points)*(spacing*ring)
			var extent=p.distance_to(anchor)
			if extent<near or extent>far or !tower_ground(p):continue
			var clear=true
			for pair in blocks:
				if p.distance_to(pair[0])<pair[1]+.94:
					clear=false
					break
			if !clear:continue
			for obstacle in avoid:
				if p.distance_to(obstacle)<1.02:
					clear=false
					break
			if clear:return p
	return null

# Leave the small pathfinding footprint unchanged. Freeze the terrain
# samples supporting the wider roots, including the interpolation cells
# just outside them. Demolition releases both with a single unblock().
func earth_weight(q:Vector2,pair:Array,start:float,end:float)->float:
	return Plots.weight(q,pair,start,end,R)

func block(p:Vector2,rad:float,root_radius=.0):
	occupied.append([p,rad,root_radius] if root_radius>.0 else [p,rad])
	if Plots.watching:Plots.report(self,p,rad)
	lock_sites()
	if groves:groves.disturb(p,rad+1.)
func unblock(p):
	for pair in occupied.duplicate():
		if pair[0]!=p:continue
		occupied.erase(pair)
		var radius=ceili(pair[1]*2)+1
		var cell=Vector2i((p*2).round())
		for y in range(cell.y-radius,cell.y+radius+1):
			for x in range(cell.x-radius,cell.x+radius+1):
				if nav.is_in_bounds(x,y):
					var closed=raw(x,y)<.13
					nav.set_point_solid(Vector2i(x,y),closed)
					routes.stamp(x,y,closed)
		lock_sites()
		revision+=1
		if groves:groves.disturb(p,pair[1]+1.)
		return
# The way down from a boatyard, and the sand a boat is built on right now: no
# walking there. [cells, points no boat may lie at, whether the sea part counts].
# Never saved, the owner puts it back.
var lanes={}
func reserve_lane(id,cells,front=[]):
	lanes[id]=[cells,front,false]
	lock_sites()
func release_lane(id):
	if !lanes.has(id):return null
	var row=lanes[id]
	lanes.erase(id)
	for cell in row[0]:
		if !nav.is_in_boundsv(cell):continue
		var closed=raw(cell.x,cell.y)<.13
		nav.set_point_solid(cell,closed)
		routes.stamp(cell.x,cell.y,closed)
	lock_sites()
	return lane_box(row[0]) if row[2] else null
static func lane_box(cells)->Rect2i:
	var box=Rect2i(cells[0],Vector2i.ONE)
	for cell in cells:box=box.expand(cell)
	return box.grow(1)

func lock_sites():
	invalidate_paths()
	for row in lanes.values():
		for cell in row[0]:
			if !nav.is_in_boundsv(cell):continue
			nav.set_point_solid(cell,true)
			routes.stamp(cell.x,cell.y,true)
	for pair in occupied:
		var r=ceili(pair[1]*2)
		for y in range(-r,r+1):
			for x in range(-r,r+1):
				var cell=Vector2i((pair[0]*2).round())+Vector2i(x,y)
				if nav.is_in_boundsv(cell) and Vector2(cell).distance_to(pair[0]*2)<pair[1]*2:
					nav.set_point_solid(cell,true)
					routes.stamp(cell.x,cell.y,true)
func passable(p:Vector2)->bool:
	var cell:=Vector2i((p*2).round())
	return nav.is_in_boundsv(cell) and !nav.is_point_solid(cell)
func nearest(p:Vector2,rad=12):
	var origin:=Vector2i((p*2).round())
	if nav.is_in_boundsv(origin) and !nav.is_point_solid(origin):return p
	var best:=Vector2i.ZERO
	var dist:=999.0
	# A complete ring can only tie earlier candidates on y, then x.
	# Half a cell of rounding slack keeps the bound safe at exact corners.
	for r in range(1,rad+1):
		for y in range(-r,r+1):
			for x in range(-r,r+1,1 if absi(y)==r else r*2):
				var cell:Vector2i=origin+Vector2i(x,y)
				var d:float=p.distance_squared_to(Vector2(cell)*.5)
				if d>dist or (d==dist and (dist==999.0 or cell.y>best.y or (cell.y==best.y and cell.x>=best.x))):continue
				if nav.is_in_boundsv(cell) and !nav.is_point_solid(cell):
					best=cell
					dist=d
		var outside:float=.5*r+.25
		if dist<outside*outside:break
	return Vector2(best)*.5 if dist<999.0 else null
func reachable(a:Vector2,b:Vector2)->bool:
	var start=nearest(a)
	var target=nearest(b,5)
	if start==null or target==null:return false
	var origin=Vector2i((start*2).round())
	var finish=Vector2i((target*2).round())
	if probing:return !nav.get_id_path(origin,finish).is_empty()
	# The same answer as a search of the whole grid, for a fraction of its time,
	# and also right while the ground moves: every cell that opens or closes is
	# stamped in the same step. A search each time stopped the match for 0.7 s.
	routes.remember(origin)
	return !routes.blocked(origin,finish)
func path(a:Vector2,b:Vector2)->PackedVector2Array:
	var route:=PackedVector2Array()
	var origin:=Vector2i((a*2).round())
	var finish:=Vector2i((b*2).round())
	var target:Vector2=b
	# Regular orders already start and end on dry cells. Only a blocked
	# endpoint needs the nearest-cell search and its deterministic ties.
	if !nav.is_in_boundsv(origin) or nav.is_point_solid(origin):
		var source=nearest(a)
		if source==null:return route
		origin=Vector2i((source*2).round())
	if !nav.is_in_boundsv(finish) or nav.is_point_solid(finish):
		var destination=nearest(b,5)
		if destination==null:return route
		target=destination
		finish=Vector2i((target*2).round())
	var stable:bool=!probing and edits.is_empty()
	if !probing and routes.blocked(origin,finish):return route
	if origin==finish:
		route.append(target)
		return route
	# Adjacent cardinal cells always have a unique cheapest edge. Keep
	# the cell centre as well as the exact target, even if they coincide.
	if absi(origin.x-finish.x)+absi(origin.y-finish.y)==1:
		route.append(Vector2(finish)*.5)
		route.append(target)
		return route
	# A* and its tie order remain authoritative. Two destinations in one
	# grid cell can have different final sub-cell positions. On cache hits
	# keep all turns, even the last cell, then replace only that final point.
	var cacheable:bool=stable and foot_cost!=null
	var key:=Vector4i(origin.x,origin.y,finish.x,finish.y)
	if cacheable and _turns.has(key):
		route=_turns[key].duplicate()
		route[-1]=target
		return route
	var ids:=nav.get_id_path(origin,finish)
	var count:int=ids.size()
	if count==0:
		if !probing:routes.remember(origin)
		return route
	var last:Vector2i=ids[0]
	var direction:=Vector2i.ZERO
	for i in range(1,count):
		var next:Vector2i=ids[i]
		var step:Vector2i=next-last
		if i>1 and step!=direction:route.append(Vector2(last)*.5)
		direction=step
		last=next
	if count>1:route.append(Vector2(last)*.5)
	route.append(target)
	if cacheable and route.size()<=128:
		if _turns.size()>=PATH_LIMIT:_turns.clear()
		_turns[key]=route.duplicate()
	return route
var fault_age=20.0
func fracture(p:Vector2,heading:float):
	var axis=Vector2.from_angle(heading+PI*.5)
	var points=[]
	for y in range(-12,13):
		for x in range(-12,13):
			var a=roundi(p.x*2)+x
			var b=roundi(p.y*2)+y
			var q=Vector2(a,b)*.5
			var along=(q-p).dot(axis)
			var cross=(q-p).dot(axis.orthogonal())+.28*sin(along*2.7)+.15*sin(along*6.)
			var f=(1.-smoothstep(3.65,5.25,absf(along)))*(1.-smoothstep(.42,1.66,absf(cross)))
			var h=raw(a,b)
			if f<.01 or h<.26:continue
			for pair in occupied:f*=earth_weight(q,pair,.14,.71)
			f*=smoothstep(3.2,4.2,q.distance_to(VENT))
			var to=maxf(.21,h+f*lerpf(-.81,.59,smoothstep(.22,.91,absf(cross))))
			points.append([a,b,h,to,absf(along)/5.25])
	edits.append([0.,points,Vector2i((p*2).round()),.74])
	if foot_cost:foot_cost.neutral()
	follow_props(p,7.)
	fault_age=0.
	sea_mat.set_shader_parameter("fault_axis",Vector4(p.x,p.y,axis.x,axis.y))
	sea_mat.set_shader_parameter("heat",.01)
	return axis

# Only plots within reach can weigh on a circle of changed ground. The rest multiply by one.
func plots_near(p:Vector2,radius:float,fade:float)->Array:
	return occupied.filter(func(pair):
		var gap:Vector2=p-pair[0]
		var reach:float=pair[1]+fade
		if pair.size()==3 and typeof(pair[2])==TYPE_FLOAT:
			gap.x*=cos(pair[0].y/R)
			reach=clampf(pair[2],.0,ROOT_RADIUS)+1.29
		return gap.length()<reach+radius+.01)

# What reshape() will do, without doing it: [points, axis or null].
func reshape_plan(p:Vector2,raise_land:bool,source:Vector2)->Array:
	var bridge=raise_land and altitude(p)<.12
	var axis=(p-source).normalized()
	for i in 2:
		if p==BRIDGES[i]:
			axis=(GATES[i]-BASE).normalized()
			if (p-source).dot(axis)<0:axis=-axis
	if axis.length_squared()<.2:axis=Vector2.RIGHT
	var points=[]
	var radius=6.1 if raise_land else 4.3
	var near=plots_near(p,radius,1.5)
	for y in range(-13,14):
		for x in range(-13,14):
			var a=roundi(p.x*2)+x
			var b=roundi(p.y*2)+y
			var q=Vector2(a,b)*.5
			var d=p.distance_to(q)
			if d>radius:continue
			var factor=1.0-smoothstep(radius*.4,radius,d)
			var delay=d/radius
			if bridge:
				var along=(q-p).dot(axis)
				var side=absf((q-p).dot(axis.orthogonal())+.137*sin(1.48*along))
				factor=(1.-smoothstep(.67,1.64,side))*(1.-smoothstep(4.44,6.,absf(along)))
				delay=clampf((along+5.)*.1,0.,1.)
			factor*=smoothstep(3.1,4.,q.distance_to(VENT))
			for pair in near:
				factor*=earth_weight(q,pair,.5,1.5)
			var h=raw(a,b)
			var to=maxf(h,minf(3.55,maxf(.84,h+.82))) if raise_land else maxf(-2.2,minf(-.75,h-1.6))
			if bridge:to=maxf(h,.44+.15*noise.get_noise_2d(a*2.,b*2.))
			if factor>.001:points.append([a,b,h,lerpf(h,to,factor),delay])
	return [points,axis if bridge else null]

func reshape(p:Vector2,raise_land:bool,source=null):
	var plan=reshape_plan(p,raise_land,BASE if source==null else source)
	var points=plan[0]
	var axis=plan[1]
	var bridge=axis!=null
	edits.append([0.0,points,Vector2i((p*2).round()),1.38 if bridge else .35])
	if foot_cost:foot_cost.neutral()
	follow_props(p,(7.1 if raise_land else 5.3))
	if bridge and sea_mat != null:
		sea_mat.set_shader_parameter("bridge_axis",Vector4(p.x,p.y,axis.x,axis.y))
		sea_mat.set_shader_parameter("formed",phase)
	return axis

func sculpt(p:Vector2,volcano:bool):
	var points=[]
	var radius=5.2 if volcano else 4.
	var level=clampf(altitude(p),.62,1.55)
	var near=plots_near(p,radius,.98)
	for y in range(-11,12):
		for x in range(-11,12):
			var a=roundi(p.x*2)+x
			var b=roundi(p.y*2)+y
			var q=Vector2(a,b)*.5
			var d=p.distance_to(q)
			if d>radius:continue
			var h=raw(a,b)
			if h<.16:continue
			var f=(1.-smoothstep(radius*.56,radius,d))*smoothstep(.16,.53,h)
			for pair in near:f*=earth_weight(q,pair,.14,.98)
			f*=smoothstep(3.2,4.2,q.distance_to(VENT))
			var to=level
			if volcano:
				var crest=smoothstep(.35,1.99,d)*(1.-smoothstep(1.86,4.52,d))
				to=maxf(h,minf(4.2,h+.49+1.86*crest+.19*noise.get_noise_2d(a,b)))
			if f>.001:points.append([a,b,h,lerpf(h,to,f),d/radius])
	edits.append([0.,points,Vector2i((p*2).round()),.96 if volcano else .49])
	if foot_cost:foot_cost.neutral()
	follow_props(p,radius+1.)

# Also called while a scene plays, when the world itself stands still.
func show_prints(dt:float):
	timer-=dt
	if print_head<print_log.size():
		# Falling snow fills a print in less than half the time.
		print_clock=fposmod(print_clock+dt*(1.+1.6*snowing),255.)
		print_sweep-=dt
		if print_sweep<=.0:
			print_sweep=2.3
			_sweep()
	if dirty and timer<=0.:
		timer=.17
		dirty=false
		trail_tex.update(trail)
	sea_mat.set_shader_parameter("print_now",print_clock)

func tick(dt:float):
	if fault_age<12.:
		fault_age+=dt
		sea_mat.set_shader_parameter("heat",fault_glow*smoothstep(0.,.67,fault_age)*(1.-smoothstep(5.,11.9,fault_age)))
	phase+=dt
	show_prints(dt)
	if !sinking.is_empty():_sink(dt)
	sea_mat.set_shader_parameter("clock",phase)
	if !easing.is_empty():_ease(dt)
	if edits.is_empty():return
	for e in edits.duplicate():
		e[0]+=dt
		for c in e[1]:
			put(c[0],c[1],lerpf(c[2],c[3],smoothstep(0,.66,e[0]-c[4]*e[3])))
		if e[0]>=.67+e[3]:
			edits.erase(e)
			revision+=1
			charts.append(e[2])
			changed_land.emit(Rect2i(e[2]-Vector2i(13,13),Vector2i(27,27)))
	lock_sites()
	stale=true
	if !lazy:dress()

# What moving ground looks like: its texture, its plants and stones and the
# small map. Rules never read it. The game loop sets "lazy" and calls this on
# a frame without a battle step.
var lazy=false
var stale=false
var charts=[]
var soil=0   # goes up with every change of the ground that can be seen
signal soil_moved
# The one way to show changed heights: whatever stands there is told.
func shown():
	soil+=1
	tex.update(_surface())
	soil_moved.emit()
# A second spell while the ground still moves must not leave the plants of the first
# one hanging where they were at that moment.
func follow_props(p:Vector2,r:float):
	var before=close_props if edits.size()>1 else []
	close_props=props.filter(func(o):return p.distance_to(o.p)<r)
	for o in before:
		if p.distance_to(o.p)>=r:close_props.append(o)

func dress():
	stale=false
	shown()
	for obj in close_props:position_prop(obj)
	for at in charts:refresh_chart(at)
	charts.clear()
	if groves:
		for e in edits:groves.disturb(Vector2(e[2])*.5,7.)
func refresh_chart(changed=null):
	var area=Rect2i(0,0,240,176)
	# Large shared maps show more land on the same picture.
	var zoom=view.x/DEFAULT_VIEW.x
	if changed!=null and zoom>1.:
		area=area.intersection(Rect2i(Vector2i((Vector2(changed)/zoom).floor())+Vector2i(106,74),Vector2i(29,29)))
		if !area.has_area():return
	elif changed!=null:
		area=area.intersection(Rect2i(changed+Vector2i(107,75),Vector2i(27,27)))
		if !area.has_area():return
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var h=raw(x-120,y-88) if zoom==1. else raw(roundi((x-120)*zoom),roundi((y-88)*zoom))
			chart.set_pixel(x,y,Color("122539").lerp(Color("256478"),clampf(1+h*.5,0,1)) if h<0 else (Color("cf9054") if h<.45 else Color("556425").lerp(Color("ac9954"),clampf((h-.7)*.62,0,1))))
	if map_tex==null:map_tex=ImageTexture.create_from_image(chart)
	else:map_tex.update(chart)
# Sculpt the underlying heightfield after the seeded forest is laid out.
# The resulting metres (not just colour) are shared by the feet, sculpting
# spells, camera clearance, shadows, surface mesh and saves. No water cell
# may become land and never cut beneath a settlement or a bridge entrance.
func _cut_rock_shelves():
	var cut=_rock_shelves()
	heights.set_data(W,H,false,Image.FORMAT_RF,cut.to_byte_array())
	_samples=cut
	relief+=1
	quick=null
	invalidate_paths()
	level_plots()
	tex.update(heights)
	foot_cost.paint(nav.region)
	refresh_chart()

# The same metres without laying them: SharedMaps.ways_of() measures on them.
func _rock_shelves()->PackedFloat32Array:
	var old=heights.get_data().to_float32_array()
	var cut=old.duplicate()
	var plate:Image=preload("res://detail_escarpment.res")
	var talus:Image=preload("res://detail_scree.res")
	var seats=[BASE,RED,ISLET,CROWN,REACH]+GATES
	var fair=!match_map.is_empty()
	if fair:seats=[ISLET]+homes+GATES
	for y in range(-mini(span/2-2,124),mini(span/2-1,125)):
		var row=(y+128)*W+256
		for x in range(-mini(span-2,254),mini(span-1,255)):
			var index=row+x
			var h=old[index]
			if h<=.2:continue
			var slope=Vector2(old[index+1]-old[index-1],old[index+W]-old[index-W]).length()
			if slope<=.26:continue
			var p=Vector2(x,y)*.5
			var strength=smoothstep(.26,.9,slope)*smoothstep(.20,.68,h)
			strength*=smoothstep(2.48,3.52,p.distance_to(VENT))
			for anchor in seats:
				strength*=smoothstep(2.93,4.27,p.distance_to(anchor))
			if fair:
				# The same ledges for every tribe, none across a border.
				var place=SharedMaps.fold(match_map,p)
				p=place[0]
				strength*=smoothstep(.0,1.6,place[1])
			if strength<.001:continue
			var u=p.dot(Vector2(.823,.568))
			var v=p.dot(Vector2(-.568,.823))
			var a=plate.get_pixel(floori(65.6*u+13.2*h)&1023,floori(77.7*v-65.*h)&1023).r
			var b=talus.get_pixel(floori(112.6*v-18.6*u)&1023,floori(136.7*u+60.6*h)&1023).r
			var fork=noise.get_noise_2d(p.x*.48+45.2,p.y*.46-79.)
			var rise=h+.28*fork+.041*u+.049*v
			var seam=roundf(rise*1.89)*.5291-rise
			var ledge=.86*(a-.47)+.43*(b-.48)+.81*seam+fork*.23
			cut[index]=maxf(.195,h+clampf(ledge,-.37,.51)*strength)
			if fair:cut[index]=snappedf(cut[index],1./1024.)
	return cut

# Even ground for what the design builds, see plots.gd. An older save brings its
# own hills: it only gets the villages of the oracle put right, far from play.
var basin_plots=[]
func level_plots(restored=false):
	var rows=Plots.basin(self) if !restored else basin_plots.duplicate(true)
	if !restored or rows.any(func(o):return !Plots.good(self,o.p,o.r)):
		rows=Plots.seat(self,rows,2.4 if !restored else .0,true)
		if !restored:basin_plots=rows
	if restored:return
	# A plot that was put right can lift the edge of its neighbour a little.
	for turn in 3:Plots.seat(self,Plots.homes(self,long_map))
	if match_map.is_empty():return
	# Rounded once more, so that the last bit is the same on every PC.
	for i in _samples.size():_samples[i]=snappedf(_samples[i],1./1024.)
	heights.set_data(W,H,false,Image.FORMAT_RF,_samples.to_byte_array())
	relief+=1
	quick=null

# One more plot after the map is made, for a stone of a free match.
func level_plot(p:Vector2,r:float):
	if Plots.good(self,p,r):return
	Plots.seat(self,[{"p":p,"r":r,"gate":.3}])
	tex.update(heights)
	# Level ground is easy to walk on: the paths have to know.
	var wide:int=ceili((r+3.)*2./maxf(.16,cos(p.y/R)))
	foot_cost.paint(Rect2i(Vector2i((p*2.).round())-Vector2i(wide,wide),Vector2i(wide*2+1,wide*2+1)).intersection(nav.region))

func _scatter(grown:bool):
	var oak_line=float(profile.ecology[3]) if stage_index>=0 else .08
	for i in 3150:
		var p=Vector2(rng.randf_range(-57,51),rng.randf_range(-35,34))
		var h=altitude(p)
		if h<.4:continue
		var wild=p.distance_to(BASE)>8 and p.distance_to(RED)>7 and p.distance_to(GATES[0])>5.5 and p.distance_to(GATES[1])>5
		if !wild and (p.distance_to(BASE)<4.65 or p.distance_to(RED)<4 or p.distance_to(GATES[0])<3.6 or p.distance_to(GATES[1])<3.6 or rng.randf()<.35):continue
		if long_map and minf(p.distance_to(CROWN),p.distance_to(REACH))<3.41:continue
		if p.distance_to(VENT)<3.54:continue
		var rock=h>2.05 or rng.randf()<.12
		var size=rng.randf_range(.5,1.2) if !rock else rng.randf_range(.28,.65)*(1.85 if h>1.6 else 1)*.68
		if p.distance_to(BASE)<5. and p.x>BASE.x:continue
		var cell=Vector2i((p/1.35).floor())
		if cells.has(cell):continue
		cells[cell]=true
		var tall=rock and h>3.1 and rng.randf()<.085
		var broad=(Groves.broad(self,p,h,oak_line) if grown else sin(p.x*3.1+p.y*.8)>oak_line) if !rock else false
		var kind=rocks if tall else (stones if rock else (oak if broad else trees))
		add_prop(p,size,kind,false)
	for obj in props.duplicate():
		if rng.randf()>.72:continue
		for j in rng.randi_range(1,3):
			var q=obj.p+Vector2.from_angle(rng.randf_range(0,TAU))*rng.randf_range(.43,1.32)
			if altitude(q)<.28 or q.distance_to(BASE)<4.35 or q.distance_to(GATES[0])<3. or q.distance_to(GATES[1])<3.:continue
			var sz=rng.randf_range(.18,.48)
			add_prop(q,sz,fern if rng.randf()<.73 else stones,true)
	# Clumps of tide-worn rock only along exposed portions of the coast.
	for j in 1310:
		var q=Vector2(rng.randf_range(-57.,51.),rng.randf_range(-34.,34.))
		if absf(altitude(q)-.18)>.43 or noise.get_noise_2d(q.x*.64,q.y*.64)<.11:continue
		for i in 5:
			var p=q+Vector2.from_angle(2.4*i)*(.23*i)
			if absf(altitude(p)-.14)<.46:add_prop(p,rng.randf_range(.27,.75),stones,true)

func decorate():
	var grown=Looks.on("groves")
	if match_map.is_empty():_scatter(grown)
	else:SharedMaps.plant(self)
	var wears=(func(o):return SharedMaps.crown(self,o.p)) if !match_map.is_empty() and match_map.country.has("trees") else func(o):return "fir" if Groves.alpine(self,o.p,altitude(o.p)) else ""
	_cut_rock_shelves()
	# Cluster trees for render culling independently of the placement
	# grid. Keep the original iteration for colors and reflection stamps.
	var meshes={}
	var plants=[[],[],[]]
	var special={"fir":[],"shrub":[]}
	var kinds=[trees,oak,fern]
	var lanes=[0,0,0]
	var groups=[]
	for key in clusters:
		var list=clusters[key]
		var art=list[0].kind
		var index=kinds.find(art)
		var leaf=index>=0
		if leaf:
			if grown and index>0:
				# Firs on the heights, leafy bushes between the flowers.
				for o in list:
					var skin=wears.call(o) if index==1 else ("" if Groves.meadow_flower(self,o.p) else "shrub")
					if skin=="":plants[index].append(o)
					else:
						o.skin=skin
						special[skin].append(o)
			else:plants[index].append_array(list)
			lanes[index]+=1
		else:groups.append(list)
		if meshes.has(art):continue
		var kind=art.resource_path
		var item=art.instantiate()
		var model=item.get_child(0)
		var mesh=model.mesh
		if leaf:mesh=preload("res://prop_lod.gd").lighten(mesh,.35)
		meshes[art]=mesh
		if !plant_mats.has(kind) and model.get_active_material(0)!=null:
			var mat=ShaderMaterial.new()
			mat.shader=load("res://landscape.gdshader")
			mat.set_shader_parameter("map",model.get_active_material(0).albedo_texture)
			mat.set_shader_parameter("leaf",leaf)
			if leaf:
				var box=mesh.get_aabb()
				var flex=1. if art==trees else (.81 if art==fern else .72)
				var crown_width=maxf(box.size.x,box.size.z)
				mat.set_shader_parameter("crown_shape",Vector4(box.position.y,1./maxf(.01,box.size.y),flex,2./maxf(.01,crown_width)))
			mat.set_shader_parameter("look_groves",grown and leaf)
			mat.set_shader_parameter("look_snow",Looks.on("winter_ground") and leaf)
			if art==oak:
				mat.set_shader_parameter("detail",4)
				mat.set_shader_parameter("mineral",Horizon.crown_light())
			if art==stones or art==rocks:
				mat.set_shader_parameter("detail",6)
				mat.set_shader_parameter("mineral",sea_mat.get_shader_parameter("map_scree"))
			plant_mats[kind]=mat
			if grown and art==oak:
				mesh=Groves.OAK
				meshes[art]=mesh
				plant_mats[kind]=Groves.paint(0,mesh,model.get_active_material(0).albedo_texture)
		item.free()
	# Split the existing budget in proportion to the square root of
	# per-species input geometry. Foliage remains at full detail.
	var budget=lanes[0]+lanes[1]+lanes[2]
	var weights=Vector3.ZERO
	for i in 3:
		if !plants[i].is_empty():weights[i]=sqrt(float(plants[i].size())*meshes[kinds[i]].surface_get_array_len(0))
	var total=weights.x+weights.y+weights.z
	if total>.0:
		lanes[0]=roundi(budget*weights.x/total)
		lanes[1]=roundi(budget*weights.y/total)
		lanes[2]=budget-lanes[0]-lanes[1]
	for i in 3:
		if !plants[i].is_empty():_pack_plants(plants[i],clampi(lanes[i],1,plants[i].size()),groups)
	if grown:
		for skin in special:
			if special[skin].is_empty():continue
			_pack_plants(special[skin],clampi(roundi(special[skin].size()/26.),1,14),groups)
			plant_mats[skin]=Groves.paint(1 if skin=="fir" else 2,Groves.FIR if skin=="fir" else Groves.SHRUB)
	for batch in groups:
		var art=batch[0].kind
		var mesh=meshes[art]
		var kind=art.resource_path
		if batch[0].has("skin"):
			kind=batch[0].skin
			mesh=Groves.FIR if kind=="fir" else Groves.SHRUB
		var leaf=art in [trees,oak,fern]
		var instance=MultiMeshInstance3D.new()
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=mesh
		mm.instance_count=batch.size()
		instance.multimesh=mm
		instance.material_override=plant_mats.get(kind)
		if leaf:instance.extra_cull_margin=.68 if art==trees else (.60 if art==oak else .28)
		add_child(instance)
		if leaf and preload("res://looks.gd").on("leaf_shadow"):
			# The soft shadow of a crown needs far fewer leaves than its picture.
			# Same placements, so felling, wind and hiding reach both.
			var shade=MultiMeshInstance3D.new()
			shade.name="Leaf_shade%d"%get_child_count()
			shade.multimesh=mm
			shade.material_override=instance.material_override
			shade.extra_cull_margin=instance.extra_cull_margin
			shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			shade.lod_bias=.3
			instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(shade)
		for j in batch.size():
			batch[j].mm=mm
			batch[j].id=j
	for key in clusters:
		var list=clusters[key]
		# Use the original walk for tint generation and reflection ownership.
		for prop in list:
			var shade=rng.randf_range(.49,.79)
			var tint=Color(.42,.64,.78) if prop.kind==stones else Color(.79,.74,.62)
			prop.tint=Color(tint.r*shade,tint.g*shade,tint.b*shade)
			prop.mm.set_instance_color(prop.id,prop.tint)
			position_prop(prop)
	if !match_map.is_empty():SharedMaps.dress(self)

func _pack_plants(points:Array,budget:int,out:Array):
	if budget<=1:
		out.append(points)
		return
	var lo:Vector2=points[0].p
	var hi:Vector2=lo
	for o in points:
		lo=lo.min(o.p)
		hi=hi.max(o.p)
	var width=(hi-lo)*Vector2(.94,1.)
	var axis=width.max_axis_index()
	var cut=.5*(lo[axis]+hi[axis])
	var left=[]
	var right=[]
	var n=points.size()
	if width[axis]<.0001:
		left=points.slice(0,n>>1)
		right=points.slice(n>>1)
	else:
		# Search a short central band for a gap in the foliage. This
		# avoids splitting a close stand over a boundary when possible.
		var bins=PackedInt32Array()
		bins.resize(13)
		var step0=(hi[axis]-lo[axis])/32.
		for o in points:
			var k=floori((o.p[axis]-lo[axis])/step0)-10
			if k>=0 and k<13:bins[k]+=1
		var score=999999.
		for k in 12:
			var value=absf(k-5.)*.32+bins[k]+bins[k+1]
			if value<score:
				score=value
				cut=lo[axis]+(11.+k)*step0
		for o in points:
			if o.p[axis]<cut:left.append(o)
			else:right.append(o)
	var ratio=float(left.size())/n
	var first=clampi(roundi(budget*ratio),maxi(1,budget-right.size()),mini(budget-1,left.size()))
	_pack_plants(left,first,out)
	_pack_plants(right,budget-first,out)

func add_prop(p,size,kind,small):
	if stage_index>=0 and Maps.clear_plot(profile,p,small):return
	var k=str(Vector2i((p/16).floor()))+kind.resource_path
	if !clusters.has(k):clusters[k]=[]
	var prop={"p":p,"size":size,"kind":kind,"small":small,"spin":rng.randf_range(0,TAU)}
	props.append(prop)
	clusters[k].append(prop)
# Flower clusters may form around high crags, but cannot root into a
# near-vertical face. Use the local bilinear gradient and surface metric.
# Do not remove save entries, skip samples or affect timber-bearing trees.
func fern_cover(p:Vector2,h:float)->float:
	var a=p*2.
	var x=floori(a.x)
	var y=floori(a.y)
	var tl=raw(x,y)
	var tr=raw(x+1,y)
	var bl=raw(x,y+1)
	var br=raw(x+1,y+1)
	var dx=lerpf(tr-tl,br-bl,a.y-y)/maxf(.1,cos(p.y/R))
	var dy=lerpf(bl-tl,br-tr,a.x-x)
	var grade=Vector2(dx,dy)*(2.*R/(R+h))
	return 1.-smoothstep(.42,.91,grade.length_squared())

# Starter dwellings predate the forest. Guard their roofs and +Z exits once
# all fixed sites have been placed. Keep every seed draw, prop index, saved
# size, timber lot and navigation cell. The mask survives terrain refreshes
# and old saves which restore .cleared independently of the scene layout.
func shelter_yards(homes:Array,posts:Array):
	var yards=[]
	for home in homes:
		var big=self.homes.has(home.p)
		var bounds=Vector2(1.08,.57) if big else Vector2(.96,.78)
		var walk=home.scale*.91+(1.19 if big else .85)
		yards.append([home.p,home.angle,cos(home.p.y/R),bounds*home.scale,walk])
	var relics=[]
	for post in posts:
		if post.kind in ["mooring","tidestone"]:
			var reach=1.07 if post.kind=="mooring" else .71
			relics.append([post.p,reach*reach])
	for o in props:
		var nearest=INF
		for hearth in self.homes:nearest=minf(nearest,o.p.distance_squared_to(hearth))
		if nearest<6.45*6.45:
			for yard in yards:
				if o.p.distance_squared_to(yard[0])>18.:continue
				var offset:Vector2=o.p-yard[0]
				offset.x*=yard[2]
				var local=offset.rotated(yard[1])
				var overhang=o.size*(.98 if o.kind==oak else (.72 if o.kind==trees else .46))
				var edge=(local.abs()-yard[3]).max(Vector2.ZERO)
				var porch=Vector2(local.x,local.y-clampf(local.y,.0,yard[4]))
				if edge.length()<overhang+.105 or porch.length()<.39+overhang:
					o.site_hush=true
					position_prop(o)
					break
		if relics.is_empty() or o.get("site_hush",false):continue
		for site in relics:
			if o.p.distance_squared_to(site[0])>site[1]:continue
			# A passable tree by the old ferry can already have a cutter in
			# transit on a restored voyage. Never hide a harvestable tree.
			if long_map and !o.small and o.size>=.57 and o.kind in [oak,trees]:
				if nearest>=6.45*6.45 and nearest<=441. and passable(o.p) and altitude(o.p)>=.39:break
			o.site_hush=true
			position_prop(o)
			break
	if Looks.on("groves") and !groves:
		groves=Groves.new()
		add_child(groves)
		groves.setup(self)
	if !match_map.is_empty() and !flora:
		flora=preload("res://net/shared_flora.gd").new()
		add_child(flora)
		flora.setup(self)

func prop_factor(o,h:float)->float:
	if o.get("site_hush",false) or o.get("scorched",false) or o.get("indoors",false):return .001
	var factor=maxf(.001,o.size*smoothstep(-.05,.42,h))
	if o.get("cleared",false):factor=.001
	if o.kind in [trees,oak,rocks,stones]:
		for i in 2:
			var dir=(GATES[i]-BASE).normalized()
			var line=o.p-BRIDGES[i]
			if absf(line.dot(dir.orthogonal()))<2.66 and absf(line.dot(dir))<10.5:factor*=.001
		if match_map.is_empty() and o.p.distance_to(BASE)<6.2:factor*=.33
	if o.kind==stones:
		# Vary the exposed mass while retaining placement, IDs and save order.
		var border=smoothstep(.30,.87,h)
		factor*=.69+.38*border*absf(sin(o.spin*1.5))
	# "trim": cut back for a while where a boat is built (shipwright.gd).
	if o.kind==fern and factor>.001:factor=maxf(.001,factor*fern_cover(o.p,h)*o.get("trim",1.))
	return factor
func position_prop(o):
	var h=altitude(o.p)
	var factor=prop_factor(o,h)
	if o.kind in [trees,oak]:mirrors.plant(o.p,factor)
	var offset=(.37 if o.kind in [fern,stones] else .9)*factor-(.06 if o.small else .13)
	var axes=frame(o.p)
	var b=axes.rotated(axes.y,o.spin).scaled(Vector3.ONE*factor)
	if o.kind==stones:
		# Follow the cut face. A free-standing sphere on a cliff looks
		# airborne even if one of its back vertices touches the ground.
		var step=Vector2(.33,0.)
		var grad=Vector2(altitude(o.p+step)-altitude(o.p-step),altitude(o.p+Vector2(0.,step.x))-altitude(o.p-Vector2(0.,step.x)))/.66
		var wall=smoothstep(.15,.83,grad.length())
		var n=(axes.y-axes.x*grad.x-axes.z*grad.y).normalized()
		var tilt=Quaternion(axes.y,n)
		b=Basis(tilt)*b
		b.x*=.93+.54*wall+.13*sin(o.spin*5.)
		b.z*=.84+.43*wall-.1*sin(o.spin*4.)
		b.y*=.9-.24*wall
		# Sheer rock is one continuous exposure. Fade out round
		# talus in the last stretch instead of studding an upright wall.
		var grade=grad.length()
		var bed=1.-smoothstep(.59,1.04,grade)
		b=b.scaled(Vector3.ONE*maxf(.001,bed))
		offset=(.19-.53*wall)*factor-(.052 if o.small else .077)
	# Camera and culling read this copy, avoiding GPU synchronization.
	o.view_pose=Transform3D(b,up(o.p)*(R+h+offset))
	# A story scene has taken it off its set: it comes back with the end of the scene,
	# whoever else asks for it before. (A fire that went out had put one bush in the air.)
	if o.has("staged") or o.has("sinks"):return
	o.mm.set_instance_transform(o.id,o.view_pose)

# ---- cleared ground ------------------------------------------------------------
# A stone or a plant that is gone for the rules sinks away before the eye. o is a row of
# props or a bush of groves.gd, from: how it stood, wait: seconds until it starts.
const SINK=.95
func sink(o,from:Transform3D,wait:float):
	if from.basis.y.length()<.03 or o.has("staged") or !o.has("mm"):return
	o.sinks=true
	sinking.append([o,from,-wait,altitude(o.p)])
	o.mm.set_instance_transform(o.id,from)

func _sink(dt:float):
	var left=[]
	for row in sinking:
		row[2]+=dt
		var o=row[0]
		if row[2]>=SINK or o.has("staged"):
			o.erase("sinks")
			if o.has("kind"):position_prop(o)
			else:groves.seat(o)
			continue
		left.append(row)
		var from:Transform3D=row[1]
		var k=clampf(row[2]/SINK,.0,1.)
		var tall=from.basis.y.length()
		# It settles slowly, tips a little and goes faster. The ground below may move as well.
		var down=altitude(o.p)-row[3]-(2.1*tall+.1)*k*k*(1.6-.6*k)
		var lean=from.basis.x.normalized()
		var turn=Basis(lean,(.5 if o.spin>PI else -.5)*k*k)
		o.mm.set_instance_transform(o.id,Transform3D(turn*from.basis,from.origin+up(o.p)*down))
	sinking=left

func stop_sinking():
	for row in sinking:row[0].erase("sinks")
	sinking.clear()

func bare(p:Vector2)->bool:
	return clearings.any(func(c):return c[0].distance_squared_to(p)<=c[1]*c[1])
