extends Node3D
# One shared stage for every spell: smoke, dust, water and flame cards, thrown
# debris, trails, eight lamps and twenty-four ground decals. Nothing here is saved,
# nothing reads or moves the match's random stream, no rule depends on it.
#
# A spell look is res://spells/<id>_look.gd with the flag look_<id> in looks.gd:
#   func setup(kit,c)          impact. c={id,p,dir,r,side,age,life,zone,token}
#   func windup(kit,c)         optional. chant started. c={id,p,origin,seconds,side}
#   func gather(now,dt)        optional. every drawn frame while the chant runs
#   func step(age,dt)          optional. every drawn frame, on the match clock
#   func finish()              optional. remove nodes the look made itself
#   var life=6.                seconds the look is stepped
# Times are match seconds, so a pause freezes everything and slow motion slows it.
const Looks=preload("res://looks.gd")
const CARDS=preload("res://spells/cards.gdshader")
const DEBRIS=preload("res://spells/debris.gdshader")
const TRAILS=preload("res://spells/trails.gdshader")
const COILS=preload("res://spells/coil.gdshader")
const ATLAS=preload("res://spells/smoke.png")
# The other spells of the book have their own stage (b_stage.gd).
const MINE=["upwell","undertow","skyfire","bloom","gale","ward","firestorm","earthquake","miasma","shove","kinship"]
const DUST=0
const SOOT=1
const FIRE=2
const WATER=3
const FOG=4
const SPARK=5
const GLOW=6
const ORBIT=7
const STONE=0
const LEAF=1
const DIVE=2
const RISE=3
const WHIRL=4
const CARD_CAP=190
const SPARK_CAP=420
const BIT_CAP=420
const TRAIL_CAP=30
const COIL_CAP=56
const LAMPS=8
const DECALS=24
const GROUND_LAYER=1<<14
const ART={
	"star":[preload("res://spells/star.png"),preload("res://spells/star_n.png"),preload("res://spells/star_e.png")],
	"crater":[preload("res://spells/crater.png"),preload("res://spells/crater_n.png"),preload("res://spells/crater_e.png")],
	"fault":[preload("res://spells/fault.png"),preload("res://spells/fault_n.png"),preload("res://spells/fault_e.png")],
	"foam":[preload("res://spells/foam.png"),null,null],
	"swept":[preload("res://spells/swept.png"),preload("res://spells/swept_n.png"),null],
	"sour":[preload("res://spells/sour.png"),preload("res://spells/sour_n.png"),preload("res://spells/sour_e.png")],
	"lush":[preload("res://spells/lush.png"),preload("res://spells/lush_n.png"),null],
	"pressed":[preload("res://spells/pressed.png"),preload("res://spells/pressed_n.png"),null],
	"glow":[null,null,preload("res://spells/glow.png")],
	"ring":[null,null,preload("res://spells/ring.png")],
	# Signals. The spell radius lies at .90 of half the picture: see edge().
	"blight":[null,null,preload("res://spells/blight_e.png")],
	"roots":[null,null,preload("res://spells/roots_e.png")],
	"shock":[null,null,preload("res://spells/shock_e.png")],
	"arcs":[null,null,preload("res://spells/arcs_e.png")],
	"wind":[null,null,preload("res://spells/wind_e.png")],
	"plait":[null,null,preload("res://spells/plait_e.png")],
	"bond":[null,null,preload("res://spells/bond_e.png")],
	"eddy":[preload("res://spells/eddy.png"),null,preload("res://spells/eddy_e.png")],
}
var g
var w
var rng=RandomNumberGenerator.new()
var pools={}
var mats=[]
var requests=[]
var lamps=[]
var marks=[]
var tasks=[]
var acts=[]
var chant=null
var now=.0
var tail=.0
var last=-1.
var wind=Vector3.ZERO
var winding=false
var thrift=1.
var warmers=[]
var warm_frames=0
static var tune={}   # test knobs, empty in play
static var scripts={}
static var chunk

static func active()->bool:
	return Looks.on("spell_kit")

# True when the new look of a spell is switched on and present.
static func takes(id:String)->bool:
	if id not in MINE or !Looks.on("spell_kit") or !Looks.on("look_"+id):return false
	return script_of(id)!=null

static func script_of(id:String):
	# The whirlpool from before the stirred sea is kept whole, shader and all.
	if id=="gale" and Looks.on("look_tornado"):id="tornado"
	var part=id+("_44" if id=="undertow" and !Looks.on("undertow_sea") else "_look")
	if !scripts.has(part):
		var path="res://spells/"+part+".gd"
		scripts[part]=load(path) if ResourceLoader.exists(path) else null
	return scripts[part]

func _init(game):
	g=game
	w=g.world
	name="SpellKit"
	w.soil_moved.connect(reseat)

func _ready():
	if DisplayServer.get_name()=="headless" and !OS.get_cmdline_user_args().has("kit_live"):thrift=.0
	var sheet=QuadMesh.new()
	sheet.size=Vector2.ONE
	pools.soot=pool(sheet,CARDS,CARD_CAP,2)
	pools.spark=pool(sheet,CARDS,SPARK_CAP,3)
	pools.bits=pool(rock_mesh(),DEBRIS,BIT_CAP,0)
	pools.bits.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	pools.trail=pool(ribbon_mesh(),TRAILS,TRAIL_CAP,1)
	pools.coil=pool(coil_mesh(),COILS,COIL_CAP,4)
	for i in LAMPS:
		var lamp=OmniLight3D.new()
		lamp.shadow_enabled=false
		lamp.visible=false
		lamp.light_specular=.35
		add_child(lamp)
		lamps.append({"node":lamp,"owner":null,"gain":.0})
	for i in DECALS:
		var d=Decal.new()
		d.visible=false
		d.cull_mask=GROUND_LAYER
		d.upper_fade=.25
		d.lower_fade=.25
		d.distance_fade_enabled=true
		d.distance_fade_begin=70.
		d.distance_fade_length=25.
		add_child(d)
		marks.append({"node":d,"end":-1.})
	# Every picture stays in the decal atlas from the start. The first cast of a spell
	# would otherwise rebuild the atlas in the middle of a fight.
	for art in ART.values():
		var d=Decal.new()
		d.visible=false
		d.texture_albedo=art[0]
		d.texture_normal=art[1]
		d.texture_emission=art[2]
		add_child(d)
	# The planet may be cut into tiles (ground_tiles.gd): each tile must take the marks too.
	if w.ground:
		w.ground.layers|=GROUND_LAYER
		for tile in w.ground.get_children():
			if tile is VisualInstance3D:tile.layers|=GROUND_LAYER
	if thrift<=.0:return
	# Scripts, shaders and pipelines of every look are made while the world loads. Left to
	# the first cast they cost up to two seconds in the middle of a fight.
	for id in MINE:
		if !takes(id):continue
		var s=script_of(id)
		if s.get_script_method_list().any(func(f):return f.name=="warm"):
			for o in s.warm(self):
				add_child(o)
				warmers.append(o)

# Each look is drawn a few times at the size of a grain of sand, then let go.
func _warm():
	warm_frames+=1
	for o in warmers:
		if warm_frames>8:o.queue_free()
		else:o.transform=Transform3D(w.frame(g.centre).scaled_local(Vector3.ONE*.002),at(g.centre,.5))
	if warm_frames>8:warmers.clear()

static func knob(id:String,value:float)->float:return float(tune.get(id,value))
func grain():return preload("res://storm_art.gd").noise_map

func pool(mesh,shader,cap,order):
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=true
	mm.mesh=mesh
	mm.instance_count=cap
	mm.custom_aabb=AABB(Vector3.ONE*-64.,Vector3.ONE*128.)
	var never=Transform3D(Basis(Vector3.ZERO,Vector3.ONE,Vector3.ZERO),Vector3.UP)
	for i in cap:
		mm.set_instance_transform(i,never)
		mm.set_instance_custom_data(i,Color(-9999.,.01,.0,.0))
	var m=ShaderMaterial.new()
	m.shader=shader
	m.render_priority=order
	m.set_shader_parameter("grain",grain())
	m.set_shader_parameter("atlas",ATLAS)
	mats.append(m)
	var o=MultiMeshInstance3D.new()
	o.multimesh=mm
	o.material_override=m
	o.custom_aabb=mm.custom_aabb
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.visible=false
	add_child(o)
	var ends=PackedFloat32Array()
	ends.resize(cap)
	ends.fill(-1.)
	return {"mm":mm,"node":o,"mat":m,"cap":cap,"ends":ends,"at":0,"last":-1.}

static func rock_mesh():
	if chunk:return chunk
	# A chipped lump: a coarse ball with fixed dents and flat faces.
	var ball=SphereMesh.new()
	ball.radius=.5
	ball.height=1.
	ball.radial_segments=7
	ball.rings=3
	var arr=ball.get_mesh_arrays()
	var v=arr[Mesh.ARRAY_VERTEX]
	var idx=arr[Mesh.ARRAY_INDEX]
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in idx:
		var p:Vector3=v[i]
		var k=.78+.34*absf(sin(p.x*9.1+p.y*5.3+p.z*7.7))
		st.add_vertex(p*k)
	st.generate_normals()
	chunk=st.commit()
	return chunk

static func ribbon_mesh():
	var v=PackedVector3Array()
	var idx=PackedInt32Array()
	for i in 23:
		for s in [-1.,1.]:v.append(Vector3(s,i/22.,.0))
		if i<22:
			var n=i*2
			idx.append_array(PackedInt32Array([n,n+1,n+2,n+2,n+1,n+3]))
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v
	arr[Mesh.ARRAY_INDEX]=idx
	var m=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return m

# Two bands of 26 steps: across -1..1, along 0..1, band 0 or 1.
static func coil_mesh():
	var v=PackedVector3Array()
	var idx=PackedInt32Array()
	for band in 2:
		for i in 27:
			for s in [-1.,1.]:v.append(Vector3(s,i/26.,band))
			if i<26:
				var n=band*54+i*2
				idx.append_array(PackedInt32Array([n,n+1,n+2,n+2,n+1,n+3]))
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v
	arr[Mesh.ARRAY_INDEX]=idx
	var m=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return m

# --- world helpers. q is a map point, dirs are map vectors (x east, y south) plus height.
func at(q:Vector2,h=.0)->Vector3:return w.spot(q,h)
func dir(q:Vector2,v:Vector2,up=.0)->Vector3:return w.frame(q)*Vector3(v.x,up,v.y)
func near(q:Vector2)->bool:
	return thrift>.0 and g.distance_gain(q)>.02 and g.cam.position.dot(w.up(q))>w.R-7.
func rnd(a:float,b:float)->float:return rng.randf_range(a,b)
func disc(r:float)->Vector2:return Vector2.from_angle(rng.randf()*TAU)*r*sqrt(rng.randf())
func many(n:int)->int:return ceili(n*thrift)
# 0 at noon, 1 at night: lamps on the ground may be quieter in the dark.
func dark()->float:return clampf(g.climate.state.x,.0,1.) if g.climate else .0

func slot(pl,life:float,born:float)->int:
	var ends=pl.ends
	var n=pl.cap
	var pick=-1
	var soon=INF
	for k in n:
		var i=(pl.at+k)%n
		if ends[i]<now:
			pick=i
			break
		if k<24 and ends[i]<soon:
			soon=ends[i]
			pick=i
	pl.at=(pick+1)%n
	ends[pick]=born+life
	pl.last=maxf(pl.last,born+life)
	pl.node.visible=true
	return pick

# One card. v in world metres a second. heat>0 glows for that many seconds.
func card(kind:int,pos:Vector3,v:Vector3,size0:float,size1:float,life:float,tint:Color,opacity=1.,drag=1.5,lift=.0,spin=.0,heat=.0,wait=.0):
	if thrift<=.0:return
	var pl=pools.spark if kind==SPARK or kind==GLOW else pools.soot
	var born=now+wait
	var i=slot(pl,life,born)
	pl.mm.set_instance_transform(i,Transform3D(Basis(v,Vector3(size0,size1,life),Vector3(drag,lift,spin)),pos))
	pl.mm.set_instance_custom_data(i,Color(born,rng.randf(),float(kind),opacity))
	pl.mm.set_instance_color(i,Color(tint.r,tint.g,tint.b,heat))

func orbit(pos:Vector3,radius:float,rate:float,climb:float,widen:float,size0:float,size1:float,life:float,tint:Color,opacity=1.,wait=.0):
	card(ORBIT,pos,Vector3(radius,rate,climb),size0,size1,life,tint,opacity,.05,widen,rnd(-.8,.8),.0,wait)

# A thrown piece. Landing is solved once against the real ground.
func throw(q:Vector2,h:float,v:Vector3,size:Vector3,life:float,tint:Color,heat=.0,wait=.0):
	if thrift<=.0:return
	var p0=at(q,h)
	var up=w.up(q)
	var T=.1
	var p=p0
	while T<3.2:
		p=p0+v*T-up*4.6*T*T
		if p.length()<w.R+maxf(-.1,w.altitude(w.coords(p)))+size.y*.3:break
		T+=.07
	put(STONE,p0,v,size,life+T,T,.0,rnd(-9.,9.),tint,heat,wait)

func leaf(q:Vector2,h:float,v:Vector3,size:float,tint:Color,life=4.,wait=.0):
	if thrift<=.0:return
	put(LEAF,at(q,h),v,Vector3(size,size*.09,size*.6),life,life*.72,1.1,rnd(-7.,7.),tint,.0,wait)

# A clod, plank or leaf that rides round a whirlwind.
func whirl(pos:Vector3,radius:float,rate:float,climb:float,widen:float,size:Vector3,life:float,tint:Color,wait=.0):
	if thrift<=.0:return
	put(WHIRL,pos,Vector3(radius,rate,climb),size,life,widen,.0,rnd(-9.,9.),tint,.0,wait)

# A boulder or plate pushed out of the soil: shift is its final offset, tilt in radians.
func rise(q:Vector2,shift:Vector3,size:Vector3,life:float,delay:float,secs:float,tilt:float,tint:Color,heat=.0):
	if thrift<=.0:return
	put(RISE,at(q,.0),shift,size,life,delay,secs,tilt,tint,heat,.0)

func put(kind:int,pos:Vector3,v:Vector3,size:Vector3,life:float,a:float,b:float,c:float,tint:Color,heat=.0,wait=.0):
	var pl=pools.bits
	var born=now+wait
	var i=slot(pl,life,born)
	pl.mm.set_instance_transform(i,Transform3D(Basis(v,size,Vector3(a,b,c)),pos))
	pl.mm.set_instance_custom_data(i,Color(born,life,rng.randf(),float(kind)))
	var soil=tint.srgb_to_linear()
	pl.mm.set_instance_color(i,Color(soil.r,soil.g,soil.b,heat))

# Two bands of light that wind up a body once. Returns its slot, so a look can carry it along.
func coil(pos:Vector3,radius:float,height:float,turns:float,life:float,width:float,tint:Color,opacity=1.,span=.6,wait=.0)->int:
	if thrift<=.0:return -1
	var pl=pools.coil
	var i=slot(pl,life,now+wait)
	pl.mm.set_instance_transform(i,Transform3D(Basis(Vector3(radius,height,turns),Vector3(life,width,.0),Vector3.ZERO),pos))
	pl.mm.set_instance_custom_data(i,Color(now+wait,rng.randf(),opacity,span))
	pl.mm.set_instance_color(i,tint)
	return i

func carry(i:int,pos:Vector3):
	if i<0:return
	var t=pools.coil.mm.get_instance_transform(i)
	t.origin=pos
	pools.coil.mm.set_instance_transform(i,t)

# Two bands of light that run along the ground, or over it when arch is above 0.
func streak(pos:Vector3,way:Vector3,life:float,width:float,tint:Color,opacity=1.,span=.6,arch=.0,wait=.0):
	if thrift<=.0:return
	var pl=pools.coil
	var i=slot(pl,life,now+wait)
	pl.mm.set_instance_transform(i,Transform3D(Basis(way,Vector3(life,width,arch),Vector3(1.,.0,.0)),pos))
	pl.mm.set_instance_custom_data(i,Color(now+wait,rng.randf(),opacity,span))
	pl.mm.set_instance_color(i,tint)

func trail(from:Vector3,to:Vector3,secs:float,width:float,smoke:float,stay:float,elapsed=.0):
	if thrift<=.0:return
	var pl=pools.trail
	var born=now-elapsed
	var i=slot(pl,secs+stay,born)
	pl.mm.set_instance_transform(i,Transform3D(Basis((to-from)/secs,Vector3(width,.0,smoke),Vector3.ZERO),from))
	pl.mm.set_instance_custom_data(i,Color(born,secs,rng.randf(),stay))

# --- light. Eight lamps for every spell on the map: the strongest near ones win.
func light(pos:Vector3,color:Color,reach:float,energy:float,attack:float,hold:float,decay:float,wait=.0):
	if thrift<=.0:return {}
	var r={"p":pos,"c":color,"range":reach,"e":energy,"t":now+wait,"a":maxf(.001,attack),"h":hold,"d":maxf(.01,decay),"v":.0,"k":1.,"flick":.0,"chant":winding,"seed":rng.randf()*40.}
	requests.append(r)
	return r

func _light(dt):
	for i in range(requests.size()-1,-1,-1):
		var r=requests[i]
		var t=now-r.t
		if t>r.a+r.h+r.d:
			requests.remove_at(i)
			for l in lamps:
				if l.owner==r:l.owner=null
			continue
		var v=.0
		if t>=.0:
			v=t/r.a if t<r.a else (1. if t<r.a+r.h else pow(1.-(t-r.a-r.h)/r.d,2.))
		if r.flick>.0:v*=1.-r.flick*(.5+.25*sin(now*17.+r.seed)+.25*sin(now*41.+r.seed*2.))
		r.v=v*r.e*r.k
	if requests.size()>1:requests.sort_custom(func(a,b):return a.v>b.v)
	for l in lamps:
		if l.owner and requests.find(l.owner)>=LAMPS:l.gain-=dt/.15
		elif l.owner:l.gain=minf(1.,l.gain+dt/.05)
		if l.gain<=.0:l.owner=null
	for j in mini(LAMPS,requests.size()):
		var r=requests[j]
		if r.v<=.001:continue
		var held=false
		for l in lamps:
			if l.owner==r:held=true
		if held:continue
		for l in lamps:
			if l.owner==null:
				l.owner=r
				l.gain=1. if r.a<.05 else .3
				break
	var where=[]
	var tint=[]
	for l in lamps:
		var r=l.owner
		var on=r!=null and r.v>.003
		l.node.visible=on
		if on:
			l.node.position=r.p
			l.node.light_color=r.c
			l.node.omni_range=r.range
			l.node.omni_attenuation=1.15
			l.node.light_energy=r.v*l.gain*g.fx.test_gain
			where.append(Vector4(r.p.x,r.p.y,r.p.z,r.range*.85))
			var c=r.c.srgb_to_linear()*r.v*l.gain*.20
			tint.append(Vector3(c.r,c.g,c.b))
		else:
			where.append(Vector4(.0,.0,.0,.01))
			tint.append(Vector3.ZERO)
	pools.soot.mat.set_shader_parameter("lamp_at",PackedVector4Array(where))
	pools.soot.mat.set_shader_parameter("lamp_col",PackedVector3Array(tint))

# --- ground. size in metres, glow = emission at birth, cool = seconds until it is dark.
func mark(art:String,q:Vector2,angle:float,size:Vector2,life:float,rise0=.12,fall=12.,tint=Color.WHITE,opacity=1.,glow=.0,cool=1.,wait=.0,depth=2.6):
	if thrift<=.0:return {}
	var m=null
	for e in marks:
		if e.end<now:
			m=e
			break
		if m==null or e.end<m.end:m=e
	var d=m.node
	var set0=ART[art]
	d.texture_albedo=set0[0]
	d.texture_normal=set0[1]
	d.texture_emission=set0[2]
	d.albedo_mix=1. if set0[0] else .0
	d.normal_fade=.35
	d.size=Vector3(size.x,depth,size.y)
	d.transform=Transform3D(w.frame(q)*Basis(Vector3.UP,-angle),w.spot(q))
	d.modulate=Color(tint.r,tint.g,tint.b,.0)
	d.emission_energy=.0
	d.visible=false
	m.merge({"t":now+wait,"end":now+wait+life,"rise":maxf(.001,rise0),"fall":fall,"a":opacity,"glow":glow,"cool":cool,"tint":tint,"grow":Vector2.ONE,"size":size,"depth":depth,"span":.4,"turn":.0},true)
	return m

# The sign a player reads: where a spell lands and how far it reaches. r is the rule's own
# radius. glow stays for the whole life when cool is 0. turn = radians a second.
func edge(art:String,q:Vector2,r:float,life:float,glow:float,cool=.0,rise0=.08,fall=.5,tint=Color.WHITE,wait=.0,angle=.0,turn=.0):
	var m=mark(art,q,angle,Vector2.ONE*r*2./.90,life,rise0,fall,tint,1.,glow*knob("ink",1.),cool if cool>.0 else 9999.,wait,4.)
	if turn!=.0 and !m.is_empty():m.merge({"turn":turn,"q":q,"angle":angle},true)
	return m

func _marks():
	for m in marks:
		if m.end<.0:continue
		var d=m.node
		if now>=m.end:
			d.visible=false
			m.end=-1.
			continue
		var t=now-m.t
		if t<.0:continue
		d.visible=true
		var a=m.a*smoothstep(.0,m.rise,t)*smoothstep(.0,m.fall,m.end-now)
		d.modulate=Color(m.tint.r,m.tint.g,m.tint.b,a)
		if m.glow>.0:
			d.emission_energy=m.glow*smoothstep(.0,m.rise,t)*exp(-t/m.cool*1.7)*smoothstep(.0,minf(m.fall,.6),m.end-now)
		if m.grow!=Vector2.ONE:
			var k=1.-pow(1.-clampf(t/m.span,.0,1.),3.)
			d.size=Vector3(m.size.x*lerpf(m.grow.x,1.,k),m.depth,m.size.y*lerpf(m.grow.y,1.,k))
		if m.turn!=.0:d.basis=w.frame(m.q)*Basis(Vector3.UP,-m.angle-m.turn*t)

# Call each(k) rate times a second for some seconds, k running 0..1.
func task(secs:float,rate:float,each:Callable,wait=.0,back=.0):
	if thrift<=.0:return
	tasks.append({"chant":winding,"t":now+wait-back,"s":secs,"gap":1./(rate*maxf(.35,thrift)),"n":now+wait,"f":each})

func _tasks():
	for i in range(tasks.size()-1,-1,-1):
		var k=tasks[i]
		if now>=k.t+k.s:
			tasks.remove_at(i)
			continue
		var guard=0
		while k.n<=now and guard<6:
			k.f.call(clampf((now-k.t)/k.s,.0,1.))
			k.n+=k.gap
			guard+=1
		if k.n<now:k.n=now

# --- life of a spell
func windup(pending):
	if chant:cancel()
	var id=pending.id
	if !takes(id) or thrift<=.0:return
	refresh()
	var secs=(pending.impact-g.tick_count)*.025
	if secs<=.05:return
	var c={"id":id,"p":pending.p,"origin":pending.origin,"seconds":secs,"side":0,"dir":(pending.p-pending.origin).normalized()}
	winding=true
	caster(c,(pending.release-g.tick_count)*.025)
	if !near(pending.p):
		winding=false
		return
	var l=script_of(id).new()
	if l.has_method("windup"):
		chant=l
		l.windup(self,c)
	winding=false

const HUE={"upwell":"e0b060","undertow":"3fb4c4","skyfire":"bfd4ff","bloom":"a8d85c","gale":"dfe6e0","ward":"f3e3be","firestorm":"ff7a22","earthquake":"d99a4a","miasma":"9c9a3e","shove":"ffd9a0","kinship":"ffc46a"}

# The caster's own ground answers too: light at the hands, dust that lifts in a ring.
func caster(c,secs):
	if !near(c.origin):return
	var hue=Color(HUE.get(c.id,"ffd9a0"))
	var l=light(at(c.origin,.75),hue,3.1,2.3,secs*.8,.12,.35)
	l.flick=.22
	var q=c.origin
	task(maxf(.1,secs-.1),9.,func(k):
		var a=rng.randf()*TAU
		var o=Vector2.from_angle(a)*rnd(.45,.75)
		card(ORBIT,at(q,.06),Vector3(rnd(.35,.62),2.2+2.*k,.22+.5*k),.12,.34,rnd(.6,.95),Color("b8a27c"),.34,.05,.02,rnd(-1.,1.))
		if rng.randf()<.55:card(SPARK,at(q+o,.05),dir(q,-o*.25,.8+.9*k),.026,.012,rnd(.4,.75),hue.srgb_to_linear()*2.6,.8,.8,.6))

func cancel():
	if chant and chant.has_method("finish"):chant.finish()
	chant=null
	tasks=tasks.filter(func(k):return !k.chant)
	for r in requests:
		if r.chant and now<r.t+r.a+r.h:
			r.e*=clampf((now-r.t)/r.a,.0,1.)
			r.t=now
			r.a=.001
			r.h=.0
			r.d=.3

# Returns true when the new look has taken this cast.
func cast(id,p,heading=Vector2.RIGHT,side=0,zone=null,extra={})->bool:
	if !takes(id):return false
	refresh()
	if chant:
		if chant.has_method("finish"):chant.finish()
		chant=null
	var life0=float(zone.life) if zone else .0
	var c={"id":id,"p":p,"dir":heading if heading.length_squared()>.01 else Vector2.RIGHT,"r":g.A.ACTIONS[id].radius,"side":side,"age":zone.age if zone else .0,"life":life0,"zone":zone,"token":zone.token if zone else 0}
	c.merge(extra,true)
	if thrift<=.0 or (zone==null and !near(p)):return true
	var l=script_of(id).new()
	l.set_meta("t",now-c.age)
	l.set_meta("token",c.token)
	acts.append(l)
	l.setup(self,c)
	return true

# A field ended early or by time: its look may still play out its own tail.
func release(token):
	for l in acts:
		if l.get_meta("token",0)==token and l.has_method("release"):l.release()

# A blow on somebody a ward protects.
func struck(q):
	for l in acts:
		if l.has_method("struck"):l.struck(q)

# What a spell left standing goes with the ground when that has moved.
func reseat():
	for l in acts:
		if l.has_method("reseat"):l.reseat()

func refresh():
	now=g.elapsed+clampf(g.step_bank,.0,.02499)+tail
	if last<.0:last=now

func render(extra=.0):
	tail=extra
	refresh()
	if thrift<=.0:return
	if !warmers.is_empty():_warm()
	var dt=clampf(now-last,.0,.25)
	last=now
	var busy=false
	for pl in pools.values():
		if pl.node.visible and pl.last<now:pl.node.visible=false
		if pl.node.visible:busy=true
	if !tasks.is_empty():_tasks()
	for i in range(acts.size()-1,-1,-1):
		var l=acts[i]
		var age=now-l.get_meta("t")
		if age>l.life:
			if l.has_method("finish"):l.finish()
			acts.remove_at(i)
			continue
		if l.has_method("step"):l.step(age,dt)
	if chant and chant.has_method("gather"):chant.gather(now,dt)
	_marks()
	if busy or !requests.is_empty() or !acts.is_empty():
		_light(dt)
		_air()

func _air():
	var sun=g.sun
	var toward=sun.global_transform.basis.z
	var s=sun.light_color.srgb_to_linear()*sun.light_energy*.62
	var env=g.sky.environment
	var a=env.ambient_light_color.srgb_to_linear()*env.ambient_light_energy*1.05
	# Moonlit dust is grey-blue, dust at dusk is brown: neither is lilac.
	var grey=a.r*.25+a.g*.6+a.b*.15
	a=a.lerp(Color(grey*.95,grey*1.02,grey*1.12),maxf(.42,.65*dark()))
	grey=s.r*.25+s.g*.6+s.b*.15
	s=s.lerp(Color(grey*.96,grey*1.02,grey*1.08),.85*dark())
	var blow=w.frame(g.centre)*Vector3(.62,.05,-.24)
	wind=wind.lerp(blow,.2) if wind!=Vector3.ZERO else blow
	for m in mats:
		m.set_shader_parameter("clock",now)
		m.set_shader_parameter("wind",wind)
		m.set_shader_parameter("sun_dir",toward)
		m.set_shader_parameter("sun_col",Vector3(s.r,s.g,s.b))
		m.set_shader_parameter("sky_col",Vector3(a.r,a.g,a.b))

func clear():
	cancel()
	tasks.clear()
	for l in acts:
		if l.has_method("finish"):l.finish()
	acts.clear()
	requests.clear()
	for l in lamps:
		l.owner=null
		l.node.visible=false
	for m in marks:
		m.end=-1.
		m.node.visible=false
	for pl in pools.values():
		for i in pl.cap:pl.mm.set_instance_custom_data(i,Color(-9999.,.01,.0,.0))
		pl.ends.fill(-1.)
		pl.last=-1.
		pl.node.visible=false
	last=-1.

# --- shared phrases, so spells speak one language
# A ring of dust leaving a point along the ground.
func dust_ring(q:Vector2,n:int,r0:float,speed:float,size:float,life:float,tint:Color,opacity=.75,wait=.0):
	for j in many(n):
		var a=(j+rng.randf()*.7)*TAU/n
		var d=Vector2.from_angle(a)
		card(DUST,at(q+d*r0,.10+size*.16),dir(q,d*speed*rnd(.75,1.2),rnd(.15,.6)),size*rnd(.4,.6),size*rnd(1.1,1.6),life*rnd(.75,1.2),tint,opacity,2.6,.25,rnd(-.7,.7),.0,wait+rng.randf()*.04)

# Earth thrown up in a cone with clods in it.
func earth_fan(q:Vector2,n:int,power:float,size:float,tint:Color,heat=.0,lean=Vector2.ZERO):
	for j in many(n):
		var d=Vector2.from_angle(rng.randf()*TAU)*rnd(.25,1.)+lean
		var v=dir(q,d*power*.52,power*rnd(.55,1.15))
		var s=size*rnd(.45,1.25)
		throw(q+d*.16,.06,v,Vector3(s,s*rnd(.55,.9),s*rnd(.7,1.1)),rnd(5.,11.),tint.lightened(rnd(-.0,.14)) if rng.randf()<.5 else tint.darkened(rnd(.0,.3)),heat*rnd(.5,1.2))

func sparks(q:Vector2,h:float,n:int,power:float,tint:Color,size=.035,life=.8,wait=.0):
	var hot=tint.srgb_to_linear()*4.2
	for j in many(n):
		var d=Vector2.from_angle(rng.randf()*TAU)*rnd(.2,1.)
		card(SPARK,at(q,h),dir(q,d*power*.7,power*rnd(.25,1.)),size*rnd(.7,1.5),size*.35,life*rnd(.5,1.3),hot,1.,1.1,-3.4,.0,.0,wait)
