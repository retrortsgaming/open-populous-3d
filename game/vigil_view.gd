extends Node3D

# Everything a player sees at a stone. Built from the rows in vigils.gd and
# safe to drop at any time: after a load, reset() starts over.
const RING=preload("res://vigil_ring.gdshader")
const GLOW=preload("res://vigil_glow.gdshader")
const BEAM=preload("res://vigil_beam.gdshader")
const MOTE=preload("res://vigil_mote.gdshader")
const Hands=preload("res://watchfire.gd").WarmHands
const Faces=preload("res://vigil_faces.gd")
const Soil=preload("res://foot_soil.gd")
const Landmarks=preload("res://net/landmarks.gd")
# New art drops in by name. The second model is what build 44 already had.
const ART={
	"tide":["stonehead","tidestone",1.95,.10,.91,.07],
	"weather":["totem","spire",1.5,.10,1.12,.06],
	"needle":["needle","spire",1.15,.12,1.,.1],
	"song":["songhouse","sanctum",2.15,.06,.78,.05],
	"raven":["ravenstone","spire",1.1,.10,1.14,.08]
}
# How each model takes the light: the low fire in front of its face by day and
# by night, moonlight on its outline, and how high soil and moss climb its foot.
const LIGHT={
	"stonehead":[Vector2(.42,.60),.10,.30],
	"totem":[Vector2(.22,.34),.05,.24],
	"ravenstone":[Vector2(.70,.95),.20,.22],
	"needle":[Vector2(.25,.35),.10,.22],
	"songhouse":[Vector2(.0,.05),.0,.20]
}
const BLUE=Color("79b8ff")
const RED=Color("ff6b4a")
const GOLD=Color("ffc05a")
const ANSWER=190
var g
var w
var o
var rows={}
var gestures={}
# What the player has been told once. Not part of the match record.
var told={}
var tell_at=0
var ring_mat
var beam_mat
var card=QuadMesh.new()
var gifts=[]

func _init(game,owner_ref):
	g=game
	o=owner_ref
	w=g.world
	name="Vigils"
	ring_mat=ShaderMaterial.new()
	ring_mat.shader=RING
	ring_mat.set_shader_parameter("field",w.tex)
	beam_mat=ShaderMaterial.new()
	beam_mat.shader=BEAM
	card.size=Vector2.ONE

func reset():
	tell_at=0
	for id in rows:_free(rows[id])
	rows={}
	for id in gestures:
		if is_instance_valid(gestures[id]):gestures[id].queue_free()
	gestures={}
	for f in gifts:
		if is_instance_valid(f.node):f.node.queue_free()
	gifts=[]

func _free(v):
	for key in ["root","ring","art","beam","soil"]:
		if v.has(key) and is_instance_valid(v[key]):v[key].queue_free()

func tint(side):
	if g.shared:return GOLD if side<0 else g.tribes.color(side)
	return GOLD if side<0 else (BLUE if side==0 else RED)

# What the stone itself glows in: gold, or the colour of somebody else who prays.
func ember(side):
	if g.shared:return GOLD if side<0 or side==g.me else g.tribes.color(side)
	return Color("ff5a34") if side==1 else GOLD

func _build(s):
	var land=Landmarks.art(g,s) if s.kind=="landmark" else []
	var spec=ART[s.kind] if land.is_empty() else [land[0],land[0],land[1],land[2],land[1],land[2]]
	var fresh_art=ResourceLoader.exists("res://models/"+spec[0]+".glb")
	var model=spec[0] if fresh_art else spec[1]
	var v={"tone":GOLD,"core":GOLD,"lift":.0,"heat":.0,"last":-1}
	var facing=PI*.5-s.face if s.angle==.0 else s.angle
	var size0=spec[4] if fresh_art else spec[2]
	var foot=spec[5] if fresh_art else spec[3]
	var art=g.climate.draw_asset(model,s.p,size0,facing,false,foot)
	v.art=art
	v.rest=art.transform
	var mesh=art.get_child(0)
	var skin=mesh.material_override.duplicate()
	var glow=ShaderMaterial.new()
	glow.shader=GLOW
	# On climate's list, or the stone would keep the hour it was built in.
	g.climate.materials["vigil_skin%d"%s.id]=skin
	g.climate.materials["vigil_glow%d"%s.id]=glow
	glow.set_shader_parameter("climate",g.climate.state)
	var look=LIGHT.get(model,[Vector2.ZERO,.0,.0])
	glow.set_shader_parameter("fill",look[0])
	glow.set_shader_parameter("moon",look[1])
	Soil.root(g.climate,skin,look[2])
	var box=mesh.get_aabb()
	glow.set_shader_parameter("top",box.end.y)
	glow.set_shader_parameter("map",mesh.get_active_material(0).get_shader_parameter("map"))
	glow.set_shader_parameter("cracks",.3 if fresh_art else 1.)
	var eyes=Faces.eyes(model,box.size)
	glow.set_shader_parameter("eye_count",eyes.size())
	eyes.resize(Faces.MOST)
	glow.set_shader_parameter("eyes",eyes)
	skin.next_pass=glow
	mesh.material_override=skin
	v.mesh=mesh
	v.tall=(box.size.y-foot)*size0*mesh.scale.y
	v.girth=Faces.girth(model,mesh)*size0
	v.soil=Soil.lay(g,self,s.p,v.girth+.10,.62,v.girth-.04)
	v.ring=g.marks.create(self,o.vigils.radius_of(s)+1.1,1)
	v.ring.material_override=ring_mat
	v.ring.position=w.spot(s.p)
	v.ring.visible=true
	var root=Node3D.new()
	add_child(root)
	root.transform=Transform3D(w.frame(s.p),w.spot(s.p))
	v.root=root
	v.lamp=g.fx.radiance(root,GOLD,5.2,v.tall*.62,.0,1.3)
	# A lamp burns in the doorway of the Song House, whoever comes or not.
	var door=Faces.DOOR.get(model)
	if door!=null and Faces.fits(model,box.size):
		glow.set_shader_parameter("door",door)
		skin.set_shader_parameter("room",door)
		v.porch=g.fx.radiance(root,Color("ff9a3c"),3.4,.0,.0,1.5)
		v.porch.position=root.transform.affine_inverse()*(art.transform*(mesh.transform*Faces.PORCH[model]))
	v.halo=g.fx.flame(root,GOLD,2.6,2.6,.0)
	v.halo.position.y=v.tall*.74
	var motes=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=card
	mm.instance_count=72
	for i in 72:mm.set_instance_transform(i,Transform3D.IDENTITY)
	mm.custom_aabb=AABB(Vector3(-5,-2,-5),Vector3(10,9,10))
	motes.multimesh=mm
	motes.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat=ShaderMaterial.new()
	mat.shader=MOTE
	motes.material_override=mat
	root.add_child(motes)
	v.motes=motes
	v.beam=MeshInstance3D.new()
	v.beam.mesh=card
	v.beam.material_override=beam_mat
	v.beam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.beam.custom_aabb=AABB(Vector3(-3,-1,-3),Vector3(6,26,6))
	v.beam.visible=false
	root.add_child(v.beam)
	rows[s.id]=v
	return v

# How far a stone stands out of the ground, 0 buried to 1 upright.
func _height(s,now):
	var age=now-s.at*.025
	match s.state:
		"rising":return smoothstep(.0,1.,age/3.75)
		"sinking":return 1.-smoothstep(.9,3.3,age)
		"sunk":return .0
	return 1.

func render(dt):
	var now=g.tick_count*.025+(g.final_t if g.state!="play" else minf(.025,g.step_bank))
	var near=1.-smoothstep(46.,66.,g.distance)
	for s in o.vigils.stones:
		var v=rows.get(s.id)
		if v==null:v=_build(s)
		_stone(s,v,now,near,dt)
	_kneelers(now,dt)
	_gifts(now)
	_hint()

# The first time somebody walks up to a stone, say what it is for.
func _hint():
	if g.tick_count<tell_at or g.state!="play" or g.front or g.photo or g.elapsed<20.:return
	tell_at=g.tick_count+40
	if g.shared and !told.has("early"):
		# After the goal of the match has been read.
		if g.elapsed<26. or g.expiry>.0:return
		told.early=true
		var line=Landmarks.hint(g) if g.elapsed<150. and g.tribes.alive(g.me) else ""
		if line!="":
			g.inform(line,9.)
			tell_at=g.tick_count+600
			return
	for s in o.vigils.stones:
		if told.has(s.kind) or s.state!="open" or (s.kind=="needle" and s.get("hint","")!=""):continue
		for u in g.units:
			if u.team!=g.me or u.ship or u.hp<=.0 or u.p.distance_squared_to(s.p)>64.:continue
			told[s.kind]=true
			tell_at=g.tick_count+400
			if s.done[g.me]==0 and o.vigils.at_stone(s.id,g.me).is_empty():g.inform(o.vigils.tip(s),8.)
			return

func _stone(s,v,now,near,dt):
	var up=_height(s,now)
	var shaking=s.state in ["rising","sinking"] and up>.01 and up<.99
	v.art.visible=up>.004
	var jolt=Vector3.ZERO
	if shaking:
		jolt=Vector3(sin(now*61.),.0,cos(now*53.))*.017
		if int(now*9.)!=v.last:
			v.last=int(now*9.)
			g.fx.burst(s.p+Vector2.from_angle(now*7.)*.7,Color("c9b08a"),.5,5,.1)
			if v.last%5==0:g.aftermath.mark(s.p,"quake",1.05)
	v.art.transform=v.rest.translated_local(Vector3(0,-(1.-up)*v.tall*1.12/maxf(.01,v.rest.basis.y.length()),0)+jolt)
	if near<=.0 or !g.visible_at(s.p):
		v.ring.visible=false
		v.root.visible=false
		v.soil.visible=false
		return
	v.root.visible=true
	v.soil.visible=up>.3 or s.state=="sunk"
	if v.has("porch"):v.porch.light_energy=g.fx.test_gain*near*up*(.25+.75*g.climate.state.x)*(.94+.06*sin(now*3.1)*sin(now*1.7))
	var share=clampf(s.progress/float(s.ticks),.0,1.)
	var folk=[]
	for uid in o.vigils.members:
		if o.vigils.members[uid]!=s.id:continue
		var u=g.by_id(uid)
		if u and u.kneel==s.id and folk.size()<8:folk.append(u.node.position)
	var alive=s.state=="open" and s.rest<=0
	v.heat=move_toward(v.heat,minf(1.,folk.size()/float(s.need)) if alive else .0,dt*1.3)
	v.lift=lerpf(v.lift,share,1.-exp(-dt*5.))
	v.tone=v.tone.lerp(tint(s.side),1.-exp(-dt*3.))
	var age=now-s.at*.025
	var times=0
	for k in s.done:times+=k
	var answered=times>0 and s.state!="rising"
	var flare=exp(-1.15*maxf(.0,age-.15))*smoothstep(.0,.15,age) if answered else .0
	var spent=1. if s.state=="spent" else .0
	var asleep=.35 if s.rest>0 else 1.
	# The stone itself always wakes in old gold. Only a rival prayer turns
	# it red. The ring on the ground carries the colour of the side.
	var c=v.tone.srgb_to_linear()
	var core=v.core
	core=core.lerp(ember(s.side),1.-exp(-dt*3.))
	v.core=core
	core=core.srgb_to_linear()
	var answer=ember(s.get("last",0)).srgb_to_linear()
	v.mesh.set_instance_shader_parameter("heart",Vector4(core.r,core.g,core.b,near*asleep) if flare<.02 else Vector4(answer.r,answer.g,answer.b,near))
	v.mesh.set_instance_shader_parameter("pulse",Vector4(maxf(v.lift,.34*spent),v.heat,now,flare))
	ring_mat.set_shader_parameter("snow",g.climate.state.z)
	v.ring.visible=up>.5 or flare>.02
	v.ring.set_instance_shader_parameter("paint",Vector4(c.r,c.g,c.b,near*asleep*smoothstep(.4,1.,up)))
	v.ring.set_instance_shader_parameter("state",Vector4(o.vigils.radius_of(s)+.46,v.lift,v.heat,now))
	var swell=.88+.12*sin(now*2.4)
	v.lamp.light_color=v.core
	# The lamp hangs inside the Song House, close behind white walls.
	v.lamp.light_energy=(.25 if s.kind=="song" else 1.)*g.fx.test_gain*near*((.22+1.1*v.heat*swell+1.2*v.lift)*asleep*up+4.5*flare)
	v.lamp.omni_range=5.2+4.5*flare
	var h=answer if flare>.02 else core
	v.halo.set_instance_shader_parameter("glaze",Vector4(h.r,h.g,h.b,near*(.04*v.heat+.06*v.lift*v.lift+.26*flare)))
	# Stay above the turf while the stone goes under, or the glow is cut flat.
	v.halo.position.y=maxf(v.tall*(.74 if s.kind!="song" else .82),1.)+.6*flare
	v.halo.scale=Vector3.ONE*(1.9+.9*v.lift+2.4*flare)
	var mat=v.motes.material_override
	v.motes.visible=v.heat>.01 and !folk.is_empty()
	if v.motes.visible:
		var list=PackedVector3Array(folk)
		list.resize(8)
		mat.set_shader_parameter("folk",list)
		mat.set_shader_parameter("people",folk.size())
		mat.set_shader_parameter("base",v.root.position)
		mat.set_shader_parameter("girth",v.girth)
		mat.set_shader_parameter("tall",v.tall*.96)
		mat.set_shader_parameter("up",w.up(s.p))
		mat.set_shader_parameter("clock",now)
		mat.set_shader_parameter("paint",v.core)
		mat.set_shader_parameter("power",v.heat*near)
	var t=age/(ANSWER*.025)
	v.beam.visible=answered and t<1.
	if v.beam.visible:
		v.beam.set_instance_shader_parameter("paint",Vector4(answer.r,answer.g,answer.b,near))
		v.beam.set_instance_shader_parameter("beam",Vector4(t,.62,19.,float(s.id)))
	if answered and s.kind in ["tide","song","landmark"] and age<3.2 and !v.has("sent"+str(times)):
		v["sent"+str(times)]=true
		_send_gift(s,v)

# A gift leaves the stone as a lit globe, hangs a moment over the people who
# asked for it, then flies to their Navigator.
func _send_gift(s,v):
	var node=Node3D.new()
	add_child(node)
	var tone=Color(g.fx.casting.STYLE.get(s.teach if s.kind=="song" else s.gift,"ffd98a"))
	var orb=g.fx.flame(node,tone,1.5,1.5,.95)
	var heart=g.fx.flame(node,Color("fff6df"),.62,.62,1.)
	var lamp=g.fx.radiance(node,tone,4.6,.0,.0,1.2)
	gifts.append({"node":node,"orb":orb,"heart":heart,"lamp":lamp,"born":s.at*.025,"side":s.get("last",0),
		"from":v.root.transform*Vector3(0,v.tall*.8,0),"p":s.p,"tone":tone,"hit":false})

func _gifts(now):
	for i in range(gifts.size()-1,-1,-1):
		var f=gifts[i]
		var t=now-f.born
		var hero=g.leader if !f.side else g.by_id(g.tide.rival.s.hero if g.tide and g.tide.rival else 0)
		if g.shared:hero=g.tribes.list[f.side].leader
		var end=w.spot(g.tribes.list[f.side].home if g.shared else g.BASE if !f.side else g.RED,2.2)
		if hero and hero.hp>.0 and !hero.ship:end=hero.node.position+w.up(hero.p)*.55
		var up=f.from.normalized()
		var hang=f.from+up*(1.5*smoothstep(.25,1.2,t)+.09*sin(t*5.))
		var fly=clampf((t-1.55)/1.5,.0,1.)
		fly=fly*fly*(3.-2.*fly)
		var pos=hang.lerp(end,fly)
		pos=pos.normalized()*(lerpf(hang.length(),end.length(),fly)+sin(PI*fly)*minf(5.,hang.distance_to(end)*.22))
		f.node.position=pos
		var alpha=smoothstep(.2,.7,t)*(1.-smoothstep(3.05,3.3,t))
		f.orb.scale=Vector3.ONE*(1.5+.16*sin(t*9.))*maxf(.05,alpha)
		f.heart.scale=Vector3.ONE*.62*maxf(.05,alpha)
		f.lamp.light_energy=g.fx.test_gain*3.6*alpha
		if t>=3.05 and !f.hit:
			f.hit=true
			if hero and hero.hp>.0:
				g.fx.casting.grace(g.fx,hero,f.tone,2)
				g.fx.burst(hero.p,f.tone,1.1,14)
				g.mixbus.spot("heal",hero.p,.5,.3)
		if t>3.35:
			f.node.queue_free()
			gifts.remove_at(i)

func _kneelers(now,dt):
	if o.vigils.members.is_empty() and gestures.is_empty():return
	for uid in o.vigils.members:
		var u=g.by_id(uid)
		if u==null or !u.kneel or u.ragdoll:continue
		if !gestures.has(uid):
			var rigs=u.model.find_children("*","Skeleton3D",true,false)
			if rigs.is_empty():continue
			var driver=Hands.new()
			driver.bind(rigs[0],u)
			gestures[uid]=driver
		var hand=gestures[uid]
		if !is_instance_valid(hand):
			gestures.erase(uid)
			continue
		hand.wanted=true
		hand.pray=true
		hand.ground(w,u,o.vigils.metric(u.p))
	for uid in gestures.keys():
		var driver=gestures[uid]
		if !is_instance_valid(driver):
			gestures.erase(uid)
			continue
		driver.update(now,dt,g.state=="play")
		if !driver.active and !driver.wanted:
			driver.queue_free()
			gestures.erase(uid)

func pick(screen):
	var best=null
	var d=INF
	for s in o.vigils.stones:
		if s.state in ["sunk","sinking"] or !g.visible_at(s.p):continue
		var v=rows.get(s.id)
		if v==null:continue
		var foot=g.position2(s.p,.05)
		var head=g.position2(s.p,v.tall)
		var gap=Geometry2D.get_closest_point_to_segment(screen,foot,head).distance_to(screen)
		if gap<maxf(15.,560./g.distance) and gap<d:
			d=gap
			best=s
	return best
