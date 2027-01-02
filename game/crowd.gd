extends RefCounted
# The army as an instanced crowd. Every clip of a role is sampled once from
# the real rig into a texture of joint matrices. Body, hat, wraps, bow and
# quiver become one mesh per role and banner, and one row of a table places,
# poses, blends and pushes each soldier. A few draws replace five per person
# and no skeleton, player or attachment runs for them.
#
# Rules, targets, sounds and saves keep reading the same unit. Anyone who
# falls, boards, climbs, works, is enchanted or stands right in front of the
# camera gets the real rig back in the pose that was on screen.
const Looks=preload("res://looks.gd")
const ROLES=["guardian","archer"]
const SLOTS=352
# Time one tick may spend on newcomers. A person on the real rig costs about
# 60 us in every frame, so waiting longer is dearer than letting them in.
const JOIN_US=2500
const TEXELS=10
# Rows for bodies on their way down, on the ground or getting up.
const PITS=128
const WIDE=TEXELS*4
const EXTRA=90
const BOW=28
const SHAFT=29
# World distance where the coarser body takes over, with a margin back.
const NEAR=11.5
const FAR=22.
const REAL=8.
const REAL_MAX=16
const BLENDS={"Running":.139,"idle":.17,"guard":.184,"bow":.184,"jab":.107,"hook":.107,"loose":.107}
const TINTS=[Color("48d9ff"),Color("ff7043"),Color("66ef92"),Color("ffc44d")]

class Rec:
	var u
	var node:Node3D
	var rig:Skeleton3D
	var anim:AnimationPlayer
	var driver
	var slot:=0
	var role:=0
	var team:=0
	var lod:=-1
	var seen:=false
	var label:=""
	var clip
	var loop:=0
	var length:=1.
	var cloth
	var t0:=.0
	var rate:=1.
	var fps:=30.
	var began:=-9.
	var fade:=.0
	var old
	var old0:=.0
	var old_rate:=1.
	var pose:=Transform3D.IDENTITY
	var rest:=Transform3D.IDENTITY
	var turn:=.0
	var hits:=0
	var stamp:=-1.
	var step:=-1.
	var moving:=false
	var children:=0
	var spots=[]
	# A fallen body: its row of joint matrices, its solver, how far it has
	# faded out and how strongly it still shows behind an obstacle.
	var pit:=-1
	var body
	var veil:=.0
	var hint:=1.
	var gone:=false
	var dipped:=false

class Batch:
	var mm:MultiMesh
	var node:MultiMeshInstance3D
	var crew=[]
	var line=false

var g
var w
var on=false
var ready=false
var recs:Array[Rec]=[]
var touched={}
var by_id={}
var free=[]
var wait={}
var clock=.0
var tick=-1
var table:=PackedFloat32Array()
var image:Image
var sheet:ImageTexture
var dirty=true
var banks=[null,null]
var baking=null
var batches={}
var cloths={}
var falling=false
var fallen={}
var pits=[]
var falls:=PackedFloat32Array()
var falls_image:Image
var falls_sheet:ImageTexture
var stirred=false
var taught=[false,false]
var soon=[]
var unseen=[]
var drops=0
# measurement, read by tests
var spent=0
var steps=0
var why={}
var baked_ms=.0
var joins=0
var leaves=0

func _init(game):
	g=game
	w=g.world
	on=Looks.on("crowd_draw") and !OS.get_cmdline_user_args().has("no_crowd")
	table.resize(SLOTS*WIDE)
	for i in SLOTS:free.append(SLOTS-1-i)
	image=Image.create_from_data(TEXELS,SLOTS,false,Image.FORMAT_RGBAF,table.to_byte_array())
	sheet=ImageTexture.create_from_image(image)
	falls.resize(PITS*EXTRA*4)
	for i in PITS:pits.append(PITS-1-i)
	falls_image=Image.create_from_data(EXTRA,PITS,false,Image.FORMAT_RGBAF,falls.to_byte_array())
	falls_sheet=ImageTexture.create_from_image(falls_image)
	falling=on and Looks.on("crowd_fall")
	if on:warm()

# The woven shaders compile while the board is still being built, not on the
# frame the first soldier joins.
func warm():
	for path in ["res://team.gdshader","res://gear.gdshader"]:
		weave(load(path))
		if falling:weave(load(path),false,true)
	weave(load("res://hidden.gdshader"),true)

# ---- baking
func dummy(role:int):
	var root=Node3D.new()
	root.visible=false
	g.board.add_child(root)
	var model=g.asset("guardrun")
	root.add_child(model)
	return [root,model]

func prepare(u,role:int):
	# A private rig of the same role, dressed by the same tailor.
	var began=Time.get_ticks_usec()
	var set0=dummy(role)
	var root=set0[0]
	var model=set0[1]
	var player:AnimationPlayer=model.get_node("AnimationPlayer")
	player.remove_animation_library("")
	player.add_animation_library("",u.anim.get_animation_library(""))
	var o={"hero":false,"role":u.role,"team":0,"model":model,"anim":player,"node":root,"attack_style":u.attack_style}
	o.body=model.find_children("*","MeshInstance3D",true,false)[0]
	var stock=o.body.mesh
	g.craft.equip(o,!g.expedition)
	var rig:Skeleton3D=model.find_children("*","Skeleton3D",true,false)[0]
	player.process_mode=Node.PROCESS_MODE_DISABLED
	rig.process_mode=Node.PROCESS_MODE_DISABLED
	var names=[]
	for key in player.get_animation_list():
		if key=="Running" or (key.begins_with("idle_")):names.append(key)
		elif role==0 and key in ["jab","hook","guard_left","guard_right"]:names.append(key)
		elif role==1 and (key=="bow_ready" or key.begins_with("loose")):names.append(key)
	var bank={"root":root,"o":o,"rig":rig,"player":player,"stock":stock,"names":names,"clips":{},"rows":0,"data":PackedFloat32Array(),"at":0,"row":0,"inverse":[],"role":role,"ready":false,"children":0}
	var skin:Skin=o.body.skin
	bank.inverse.resize(rig.get_bone_count())
	bank.inverse.fill(Transform3D.IDENTITY)
	bank.bind_bone=PackedInt32Array()
	for i in skin.get_bind_count():
		var b=skin.get_bind_bone(i)
		if b<0:b=rig.find_bone(skin.get_bind_name(i))
		bank.bind_bone.append(b)
		bank.inverse[b]=skin.get_bind_pose(i)
	baked_ms+=(Time.get_ticks_usec()-began)*.001
	return bank

func strike_time(label:String)->float:
	if label in ["jab","hook"]:return .4
	return .575 if label.begins_with("loose") else -1.

func bake(limit:int):
	var began=Time.get_ticks_usec()
	var b=baking
	var rig:Skeleton3D=b.rig
	var player:AnimationPlayer=b.player
	var bow=b.o.grip if b.role==1 else null
	var row:=PackedFloat32Array()
	row.resize((EXTRA+1)*4)
	var bones=rig.get_bone_count()
	while b.at<b.names.size():
		var label:String=b.names[b.at]
		var a:Animation=player.get_animation(label)
		var info=b.clips.get(label)
		if !info:
			var fps=15. if label.begins_with("idle") else (72. if strike_time(label)>.0 else 40.)
			var count=maxi(2,ceili(a.length*fps)+1)
			var mode=.0 if a.loop_mode==Animation.LOOP_NONE else (.25 if a.loop_mode==Animation.LOOP_LINEAR else .5)
			info={"start":b.rows,"count":count,"fps":(count-1)/a.length,"mode":mode,"length":a.length,"loop":a.loop_mode}
			b.clips[label]=info
			player.play(label,.0)
			if bow:
				bow.set_process(false)
				bow.aim=.0
				bow.drawn=.0
				bow.previous=.0
				bow.released=false
				bow.stow=.0
				var slot0=int(label.substr(5,1)) if label.begins_with("loose") else 2
				bow.tip_pitch=g.craft.solve.BINS[slot0]
		var hit=strike_time(label)
		while b.row<info.count:
			var t:float=minf(a.length-.0001,b.row/info.fps)
			player.seek(t,true)
			rig.force_update_all_bone_transforms()
			for i in bones:
				var m:Transform3D=rig.get_bone_global_pose(i)*b.inverse[i]
				var k:int=i*12
				var mb:Basis=m.basis
				row[k]=mb.x.x
				row[k+1]=mb.y.x
				row[k+2]=mb.z.x
				row[k+3]=m.origin.x
				row[k+4]=mb.x.y
				row[k+5]=mb.y.y
				row[k+6]=mb.z.y
				row[k+7]=m.origin.y
				row[k+8]=mb.x.z
				row[k+9]=mb.y.z
				row[k+10]=mb.z.z
				row[k+11]=m.origin.z
			if bow:
				bow.frame_id=Engine.get_process_frames()
				bow.sync()
				var hold:Transform3D=bow.transform
				var arrow:Transform3D=bow.transform*bow.arrow.transform
				if !bow.arrow.visible:arrow=Transform3D(Basis.from_scale(Vector3.ONE*.0001),bow.transform.origin)
				for pair in [[BOW,hold],[SHAFT,arrow]]:
					var k:int=pair[0]*12
					var m:Transform3D=pair[1]
					var mb:Basis=m.basis
					row[k]=mb.x.x
					row[k+1]=mb.y.x
					row[k+2]=mb.z.x
					row[k+3]=m.origin.x
					row[k+4]=mb.x.y
					row[k+5]=mb.y.y
					row[k+6]=mb.z.y
					row[k+7]=m.origin.y
					row[k+8]=mb.x.z
					row[k+9]=mb.y.z
					row[k+10]=mb.z.z
					row[k+11]=m.origin.z
			row[EXTRA*4]=bow.drawn if bow else .0
			row[EXTRA*4+1]=1. if hit<.0 else (smoothstep(.025,.14,hit-t) if t<hit else smoothstep(.004,.097,t-hit))
			b.data.append_array(row)
			b.row+=1
			b.rows+=1
			if Time.get_ticks_usec()-began>limit:
				baked_ms+=(Time.get_ticks_usec()-began)*.001
				return
		b.row=0
		b.at+=1
	if _meshes(b,began,limit):_finish(b)
	baked_ms+=(Time.get_ticks_usec()-began)*.001

func _finish(b):
	b.sheet=ImageTexture.create_from_image(Image.create_from_data(EXTRA+1,b.rows,false,Image.FORMAT_RGBAF,b.data.to_byte_array()))
	b.soles=preload("res://treads.gd").strip(b)
	b.copy=b.data if OS.get_cmdline_user_args().has("mode=crowd_trial") else null
	_teach(b)
	b.data=PackedFloat32Array()
	b.children=b.rig.get_child_count()
	b.root.queue_free()
	for key in ["root","o","rig","player","stock","source","work","parts"]:b.erase(key)
	banks[b.role]=b
	b.ready=true
	baking=null
	if falling and taught[b.role]:
		for i in 4:
			if g.mats.has("guard"+str(i)):soon.append([b.role,i])

# The solver in C++ needs the clips, the binds and the family tree of the rig.
func _teach(b):
	var army=g.combat.army if g.combat else null
	if !falling or !army:return
	var rig:Skeleton3D=b.rig
	if rig.get_bone_count()!=BOW:return
	var parents:=PackedInt32Array()
	var tie:=PackedFloat32Array()
	var part:=PackedFloat32Array()
	for i in BOW:
		parents.append(rig.get_bone_parent(i))
		var m:Transform3D=b.inverse[i]
		var mb:Basis=m.basis
		tie.append_array(PackedFloat32Array([mb.x.x,mb.y.x,mb.z.x,m.origin.x,mb.x.y,mb.y.y,mb.z.y,m.origin.y,mb.x.z,mb.y.z,mb.z.z,m.origin.z]))
		var p:Vector3=b.parts[i]
		part.append_array(PackedFloat32Array([p.x,p.y,p.z]))
	var joints:=PackedInt32Array()
	for label in preload("res://ragdoll.gd").RIG_NAMES:joints.append(rig.find_bone(label))
	taught[b.role]=army.fall_rig(b.role,parents,tie,joints,part,b.data,b.role==1,rig.find_bone("mixamorig_LeftHand"))==1

# ---- one mesh per role, banner and distance
func _part(b,bone:int)->Vector3:
	var rig:Skeleton3D=b.rig
	var out=Vector3.ZERO
	while bone>=0:
		match String(rig.get_bone_name(bone)).trim_prefix("mixamorig_"):
			"Spine":out.x=1.
			"Spine2":out.y=1.
			"Neck":out.z=1.
		bone=rig.get_bone_parent(bone)
	return out

# Done in slices like the poses, so the first archer of a match never hitches.
# True when nothing is left to do.
func _meshes(b,began:int,limit:int)->bool:
	if !b.has("work"):
		var rig:Skeleton3D=b.rig
		var list=[]
		for i in rig.get_bone_count():list.append(_part(b,i))
		list.append(_part(b,rig.find_bone("mixamorig_LeftHand")))
		list.append(list[BOW])
		b.parts=list
		b.source=b.o.body.mesh.surface_get_arrays(0)
		b.work=[PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array(),0,0]
		b.gear=[]
	while b.work[4]<7:
		match b.work[4]:
			0:
				if _weights(b,began,limit):b.work[4]=1
			1:
				_levels(b)
				b.work[4]=2
			2:
				b.gear.append(_gear(b,b.parts,b.gear.size()))
				if b.gear.size()==4:b.work[4]=3
			3:
				b.shell=_gear(b,b.parts,0,true)
				b.work[4]=4
			4:
				b.plain=[_plain(b,b.shell,3)]
				b.erase("shell")
				b.work[4]=5
			5:
				b.plain.append(_plain(b,null,2))
				b.work[4]=6
			6:
				b.work[4]=7
				return true
		if Time.get_ticks_usec()-began>limit:return false
	return true

func _weights(b,began:int,limit:int)->bool:
	var parts=b.parts
	var source=b.source
	var count:int=source[Mesh.ARRAY_VERTEX].size()
	var stride=int(source[Mesh.ARRAY_BONES].size()/count)
	var links:PackedFloat32Array=b.work[0]
	var loads:PackedFloat32Array=b.work[1]
	var bits:PackedFloat32Array=b.work[2]
	for i in range(b.work[3],count):
		if (i&31)==31 and Time.get_ticks_usec()-began>limit:
			b.work[0]=links
			b.work[1]=loads
			b.work[2]=bits
			b.work[3]=i
			return false
		var best=[]
		for j in stride:
			var amount:float=source[Mesh.ARRAY_WEIGHTS][i*stride+j]
			if amount>.0:best.append([amount,b.bind_bone[source[Mesh.ARRAY_BONES][i*stride+j]]])
		best.sort_custom(func(p,q):return p[0]>q[0])
		best.resize(mini(4,best.size()))
		var sum=.0
		for pair in best:sum+=pair[0]
		var part=Vector3.ZERO
		for j in 4:
			links.append(best[j][1] if j<best.size() else 0)
			var share=best[j][0]/sum if j<best.size() else .0
			loads.append(share)
			if j<best.size():part+=parts[best[j][1]]*share
		bits.append_array(PackedFloat32Array([part.x,part.y,part.z,1. if source[Mesh.ARRAY_VERTEX][i].x>.0 else -1.]))
	b.work[0]=links
	b.work[1]=loads
	b.work[2]=bits
	return true

func _levels(b):
	var source=b.source
	var links=b.work[0]
	var loads=b.work[1]
	var bits=b.work[2]
	var body=[]
	body.resize(Mesh.ARRAY_MAX)
	for k in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV]:body[k]=source[k]
	body[Mesh.ARRAY_CUSTOM0]=links
	body[Mesh.ARRAY_CUSTOM1]=loads
	body[Mesh.ARRAY_CUSTOM2]=bits
	# The importer already measured coarser index lists for this body. The
	# fist only moves vertices, so they fit it as well.
	var indices=[source[Mesh.ARRAY_INDEX]]
	var native=RenderingServer.mesh_get_surface(b.stock.get_rid(),0)
	for lod in native.get("lods",[]):
		var raw:PackedByteArray=lod.index_data
		var list=PackedInt32Array()
		var wide=native.vertex_count>65536
		list.resize(raw.size()/(4 if wide else 2))
		for i in list.size():list[i]=raw.decode_u32(i*4) if wide else raw.decode_u16(i*2)
		indices.append(list)
	b.levels=[]
	for limit in [21600,10800,5400,2700]:
		var pick=indices[0]
		for list in indices:
			if list.size()<=limit*1.05 and list.size()>limit*.6:pick=list
		b.levels.append(pick)
	b.body=body
	# Two joints per vertex are plenty beyond a few metres.
	var pair=loads.duplicate()
	for i in range(0,pair.size(),4):
		var sum=pair[i]+pair[i+1]
		pair[i]/=sum
		pair[i+1]/=sum
		pair[i+2]=.0
		pair[i+3]=.0
	b.pair=pair

func _gear(b,parts,team:int,shadow=false):
	var rig:Skeleton3D=b.rig
	var out=[]
	out.resize(Mesh.ARRAY_MAX)
	var vs=PackedVector3Array()
	var ns=PackedVector3Array()
	var cs=PackedColorArray()
	var links=PackedFloat32Array()
	var loads=PackedFloat32Array()
	var bits=PackedFloat32Array()
	var list=PackedInt32Array()
	var known={}
	if !shadow:b.gear_mat=null
	for item in b.o.model.find_children("*","MeshInstance3D",true,false):
		if item==b.o.body:continue
		var bone=-1
		var local=Transform3D.IDENTITY
		var mesh:Mesh=item.mesh
		var key=item.get_meta("livery","")
		if key!="":mesh=g.craft.meshes[key+str(team)]
		if b.role==1 and item==b.o.grip:bone=BOW
		elif b.role==1 and item==b.o.grip.arrow:bone=SHAFT
		else:
			var hold=item.get_parent()
			if !(hold is BoneAttachment3D):continue
			bone=rig.find_bone(hold.bone_name)
			# Joint matrices carry the bind of the skin. Undo it once here.
			local=b.inverse[bone].affine_inverse()*item.transform
		# Hat and wraps lie inside the shadow of the head and the hands.
		if shadow and (key!="" or bone==SHAFT):continue
		for s in mesh.get_surface_count():
			var data=mesh.surface_get_arrays(s)
			if !b.gear_mat and bone!=BOW and bone!=SHAFT:b.gear_mat=mesh.surface_get_material(s)
			var order=data[Mesh.ARRAY_INDEX]
			var n:int=order.size() if order else data[Mesh.ARRAY_VERTEX].size()
			var normal=local.basis.orthonormalized()
			if shadow and bone!=BOW:
				_block(mesh.get_aabb(),local,parts[bone],bone,vs,ns,cs,links,loads,bits,list)
				continue
			for j in n:
				var i:int=order[j] if order else j
				var mark=[data[Mesh.ARRAY_VERTEX][i],data[Mesh.ARRAY_NORMAL][i],data[Mesh.ARRAY_COLOR][i] if data[Mesh.ARRAY_COLOR] else 0,bone]
				if known.has(mark):
					list.append(known[mark])
					continue
				known[mark]=vs.size()
				list.append(vs.size())
				vs.append(local*data[Mesh.ARRAY_VERTEX][i])
				ns.append(normal*data[Mesh.ARRAY_NORMAL][i])
				cs.append(data[Mesh.ARRAY_COLOR][i] if data[Mesh.ARRAY_COLOR] else Color.WHITE)
				links.append_array(PackedFloat32Array([bone,0,0,0]))
				loads.append_array(PackedFloat32Array([1,0,0,0]))
				var p:Vector3=parts[bone]
				bits.append_array(PackedFloat32Array([p.x,p.y,p.z,data[Mesh.ARRAY_TEX_UV][i].x if bone==BOW and data[Mesh.ARRAY_TEX_UV] else .0]))
	out[Mesh.ARRAY_VERTEX]=vs
	out[Mesh.ARRAY_NORMAL]=ns
	out[Mesh.ARRAY_COLOR]=cs
	out[Mesh.ARRAY_CUSTOM0]=links
	out[Mesh.ARRAY_CUSTOM1]=loads
	out[Mesh.ARRAY_CUSTOM2]=bits
	out[Mesh.ARRAY_INDEX]=list
	return out

# A quiver casts the shadow of a box.
func _block(box:AABB,local:Transform3D,part:Vector3,bone:int,vs,ns,cs,links,loads,bits,list):
	var base=vs.size()
	box=box.grow(-.03)
	for i in 8:
		vs.append(local*box.get_endpoint(i))
		ns.append(Vector3.UP)
		cs.append(Color.WHITE)
		links.append_array(PackedFloat32Array([bone,0,0,0]))
		loads.append_array(PackedFloat32Array([1,0,0,0]))
		bits.append_array(PackedFloat32Array([part.x,part.y,part.z,0]))
	for i in [0,1,3,0,3,2,4,6,7,4,7,5,0,4,5,0,5,1,2,3,7,2,7,6,0,2,6,0,6,4,1,5,7,1,7,3]:list.append(base+i)

const FORMAT=(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)|(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)|(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)

# Shadow and outline need no colours: body and gear in a single surface.
func _plain(b,gear,level:int)->ArrayMesh:
	var out=[]
	out.resize(Mesh.ARRAY_MAX)
	for k in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_CUSTOM0,Mesh.ARRAY_CUSTOM1,Mesh.ARRAY_CUSTOM2]:
		out[k]=(b.pair if k==Mesh.ARRAY_CUSTOM1 else b.body[k]).duplicate()
		if gear:out[k].append_array(gear[k])
	# The bare body also swims (underwater.gd) and brings its cloth along.
	if !gear:out[Mesh.ARRAY_TEX_UV]=b.body[Mesh.ARRAY_TEX_UV]
	var list:PackedInt32Array=b.levels[level].duplicate()
	if gear:
		var base:int=b.body[Mesh.ARRAY_VERTEX].size()
		for i in gear[Mesh.ARRAY_INDEX]:list.append(base+i)
	out[Mesh.ARRAY_INDEX]=list
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,out,[],{},FORMAT)
	return mesh

func _mesh(b,team:int,level:int,gone=false)->ArrayMesh:
	var out=b.body.duplicate()
	out[Mesh.ARRAY_INDEX]=b.levels[level]
	if level>0:out[Mesh.ARRAY_CUSTOM1]=b.pair
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,out,[],{},FORMAT)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,b.gear[team],[],{},FORMAT)
	mesh.surface_set_material(0,_cloth(b,team,gone))
	mesh.surface_set_material(1,_worn(b,gone))
	return mesh

# ---- materials. The crowd wears the very same shaders as a single unit, with
# the pose woven into their vertex stage, so any later change of the look
# reaches both paths.
static var woven={}
static func weave(source:Shader,tint=false,gone=false)->Shader:
	var key=source.resource_path+str(tint)+("gone" if gone else "")
	if woven.has(key):return woven[key]
	var code=source.code
	var r=RegEx.new()
	r.compile("instance\\s+uniform\\s+float\\s+person[^;]*;")
	code=r.sub(code,"varying float person;",true)
	if tint:code=code.replace("instance uniform float fall_visibility=1.;","varying float fall_visibility;")
	r.compile("instance\\s+uniform\\s+(\\w+)\\s+(\\w+)\\s*(:[^=;]*)?(=[^;]*)?;")
	for m in r.search_all(code):
		var value=m.get_string(4)
		code=code.replace(m.get_string(0),"const "+m.get_string(1)+" "+m.get_string(2)+(value if value!="" else "="+m.get_string(1)+"(0)")+";")
	if tint:
		r.compile("uniform\\s+vec3\\s+color[^;]*;")
		code=r.sub(code,"uniform vec4 crowd_tints[4]:source_color;\nvarying vec3 color;")
	var lead="const int CROWD_EXTRA=%d;\n#include \"res://crowd_pose.gdshaderinc\"\n"%EXTRA
	var begin="\n\tmat4 crowd_model;\n\tfloat crowd_who;\n\tcrowd_apply(INSTANCE_CUSTOM.x,CUSTOM0,CUSTOM1,CUSTOM2,VERTEX,NORMAL,crowd_model,crowd_who);\n"
	if "varying float person;" in code:begin+="\tperson=crowd_who;\n"
	if tint:begin+="\tcolor=crowd_tints[int(INSTANCE_CUSTOM.y+.5)].rgb;\n"
	if "varying float fall_visibility;" in code:begin+="\tfall_visibility=1.-INSTANCE_CUSTOM.z;\n"
	if gone:
		# The last second of a body: the very fade its meshes had, per person.
		lead="varying float crowd_veil;\n"+lead
		begin+="\tcrowd_veil=INSTANCE_CUSTOM.z;\n"
	var end="\n\tVERTEX=(crowd_model*vec4(VERTEX,1.)).xyz;\n\tNORMAL=normalize(mat3(crowd_model)*NORMAL);\n"
	r.compile("void\\s+vertex\\s*\\(\\s*\\)\\s*\\{")
	var v=r.search(code)
	if v:
		var depth=1
		var i=v.get_end()
		while i<code.length() and depth:
			if code[i]=="{":depth+=1
			elif code[i]=="}":depth-=1
			i+=1
		var body=code.substr(v.get_end(),i-1-v.get_end())
		r.compile("\\bMODEL_NORMAL_MATRIX\\b")
		body=r.sub(body,"mat3(crowd_model)",true)
		r.compile("\\bMODELVIEW_MATRIX\\b")
		body=r.sub(body,"(VIEW_MATRIX*crowd_model)",true)
		r.compile("\\bMODEL_MATRIX\\b")
		body=r.sub(body,"crowd_model",true)
		code=code.substr(0,v.get_start())+lead+"void vertex(){"+begin+"\t{\n"+body+"\n\t}"+end+"}"+code.substr(i)
	else:
		r.compile("void\\s+fragment\\s*\\(")
		var f=r.search(code)
		code=code.substr(0,f.get_start())+lead+"void vertex(){"+begin+end+"}\n"+code.substr(f.get_start())
	if gone:
		r.compile("void\\s+fragment\\s*\\(\\s*\\)\\s*\\{")
		var f=r.search(code)
		var depth=1
		var i=f.get_end()
		while i<code.length() and depth:
			if code[i]=="{":depth+=1
			elif code[i]=="}":depth-=1
			i+=1
		code=code.substr(0,i-1)+"\n\tALPHA=1.-crowd_veil;\n}"+code.substr(i)
	var out=Shader.new()
	out.code=code
	woven[key]=out
	return out

func _dress(m:ShaderMaterial,b):
	m.set_shader_parameter("crowd_poses",b.sheet)
	m.set_shader_parameter("crowd_table",sheet)
	m.set_shader_parameter("crowd_falls",falls_sheet)
	return m

func _copy(from:ShaderMaterial,tint=false,gone=false)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=weave(from.shader,tint,gone)
	for p in from.shader.get_shader_uniform_list():
		var value=from.get_shader_parameter(p.name)
		if value!=null:m.set_shader_parameter(p.name,value)
	m.render_priority=from.render_priority
	return m

func _cloth(b,team:int,gone=false):
	var key="crowd%d_%d"%[b.role,team]+("_gone" if gone else "")
	if !cloths.has(key):
		cloths[key]=_dress(_copy(g.mats["guard"+str(team)],false,gone),b)
		g.mats[key]=cloths[key]
	return cloths[key]

const PLAIN_GEAR="shader_type spatial;\nrender_mode cull_disabled;\n#include \"res://land_air.gdshaderinc\"\nvoid fragment(){\n\tALBEDO=COLOR.rgb;\n\tROUGHNESS=.86;\n\tEMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);\n}\n"
static var plain_gear:Shader
func _worn(b,gone=false):
	var key="worn_gone" if gone else "worn"
	if b.has(key):return b[key]
	var from=b.gear_mat
	if !(from is ShaderMaterial):
		if !plain_gear:
			plain_gear=Shader.new()
			plain_gear.code=PLAIN_GEAR
			plain_gear.resource_path="crowd://gear"
		from=ShaderMaterial.new()
		from.shader=plain_gear
	b[key]=_dress(_copy(from,false,gone),b)
	return b[key]

func batch(kind:String,role:int,team:int,lod:int)->Batch:
	var key=kind+str(role*100+team*10+lod)
	if batches.has(key):return batches[key]
	var b=banks[role]
	var o=Batch.new()
	o.mm=MultiMesh.new()
	o.mm.transform_format=MultiMesh.TRANSFORM_3D
	o.mm.use_custom_data=true
	o.node=MultiMeshInstance3D.new()
	o.node.name="Crowd_"+key
	o.line=kind=="line"
	match kind:
		"main":
			o.mm.mesh=_mesh(b,team,lod)
			o.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"gone":
			o.mm.mesh=_mesh(b,team,lod,true)
			o.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"shade":
			o.mm.mesh=b.plain[0]
			var m=ShaderMaterial.new()
			m.shader=preload("res://crowd_shade.gdshader")
			o.node.material_override=_dress(m,b)
			o.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		"line":
			o.mm.mesh=b.plain[1]
			var from=g.mats.guard0.next_pass
			var m=_dress(_copy(from,true),b)
			var tints=PackedColorArray()
			for i in 4:
				var pass0=g.mats["guard"+str(i)].next_pass if g.mats.has("guard"+str(i)) else null
				tints.append(pass0.get_shader_parameter("color") if pass0 else TINTS[i])
			m.set_shader_parameter("crowd_tints",tints)
			o.node.material_override=m
			o.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			o.node.set_meta("crowd_line",true)
		"dip":
			o.mm.mesh=b.plain[1]
			o.node.material_override=_dress(w.mirrors.below.crew(w,weave(preload("res://underwater.gdshader")),_cloth(b,team).get_shader_parameter("dye")),b)
			o.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.mm.instance_count=SLOTS
	for i in SLOTS:o.mm.set_instance_transform(i,Transform3D.IDENTITY)
	o.mm.visible_instance_count=0
	o.node.multimesh=o.mm
	o.node.custom_aabb=AABB(-Vector3.ONE*(w.R+6.),Vector3.ONE*(w.R+6.)*2.)
	o.node.visible=false
	g.board.add_child(o.node)
	batches[key]=o
	return o

func _tag(o:Batch,r:Rec)->Color:
	return Color(r.slot,r.team,1.-r.hint if o.line else r.veil,0)

func enter(o:Batch,r:Rec):
	var i=o.crew.size()
	o.crew.append(r)
	r.spots.append([o,i])
	o.mm.set_instance_custom_data(i,_tag(o,r))
	o.mm.visible_instance_count=i+1
	if i==0:o.node.visible=true

func clear_spots(r:Rec):
	for spot in r.spots:
		var o:Batch=spot[0]
		var i:int=spot[1]
		var last:Rec=o.crew.pop_back()
		if last!=r:
			o.crew[i]=last
			o.mm.set_instance_custom_data(i,_tag(o,last))
			for other in last.spots:
				if other[0]==o:other[1]=i
		o.mm.visible_instance_count=o.crew.size()
		if o.crew.is_empty():o.node.visible=false
	r.spots.clear()

func place(r:Rec,lod:int):
	clear_spots(r)
	r.lod=lod
	if lod<0:return
	if r.gone:enter(batch("gone",r.role,r.team,1),r)
	else:enter(batch("main",r.role,r.team,lod),r)
	enter(batch("shade",r.role,0,0),r)
	if r.dipped:enter(batch("dip",r.role,r.team,0),r)
	if !g.photo and r.hint>.0 and !(g.cinema and g.cinema.on_stage()):enter(batch("line",r.role,0,0),r)

# ---- membership
func banner(u)->int:
	var m=u.body.material_override
	for i in 4:
		if g.mats.get("guard"+str(i))==m:return i
	return -1

func fits(u)->bool:
	if u.hero or u.ragdoll or u.ship or u.garrison or u.hp<=.0 or u.role=="echo" or u.home_phase:return false
	if u.air>.0 or u.debark>.0 or u.drown>.0 or u.get("egress"):return false
	# Whoever a wolf has by the coat is dragged and shaken on his own rig.
	if u.model.has_meta("hit_pose") and u.model.get_meta("hit_pose").bitten>g.elapsed:return false
	# People praying at a stone are posed by hand, on their own rig.
	if u.get("kneel",0) or u.get("at_rest",false):return false
	return is_instance_valid(u.node) and is_instance_valid(u.model) and u.model.visible and u.node.visible

func consider(u):
	if by_id.has(u.id) or fallen.has(u.id) or !u.has("attack_style"):return
	var role=ROLES.find(u.attack_style)
	if role<0 or !fits(u):
		wait.erase(u.id)
		return
	if !banks[role]:
		if !baking:baking=prepare(u,role)
		return
	var label:String=u.anim.current_animation
	var b=banks[role]
	if !b.clips.has(label) or free.is_empty() or !u.anim.is_playing():
		wait.erase(u.id)
		return
	# Let a running blend end on the rig before the crowd takes over.
	var seen=wait.get(u.id)
	if !seen or seen[0]!=label:
		wait[u.id]=[label,clock]
		return
	if clock-seen[1]<.2:return
	var team=banner(u)
	if team<0 or u.body.transparency>.0:return
	var shade=u.body.get_instance_shader_parameter("fall_visibility")
	if shade!=null and shade<.999:return
	if role==1 and (u.grip.stow>.0 or u.grip.carried or u.grip.settled or u.grip.lay_down or u.grip.fallen):return
	var rig:Skeleton3D=u.body.get_parent()
	var driver=u.model.get_meta("hit_pose") if u.model.has_meta("hit_pose") else null
	if rig.get_child_count()!=b.children+(1 if driver else 0):return
	if keep_real(u):return
	wait.erase(u.id)
	var r=Rec.new()
	r.u=u
	r.node=u.node
	r.rig=rig
	r.anim=u.anim
	r.driver=driver
	r.slot=free.pop_back()
	r.role=role
	r.team=team
	r.label=label
	r.clip=b.clips[label]
	r.loop=r.clip.loop
	r.length=r.clip.length
	r.cloth=u.body.material_override
	r.rate=_rate(r.anim)
	r.t0=clock-r.anim.current_animation_position/maxf(.001,r.rate)
	r.pose=r.node.transform
	r.stamp=-1.
	by_id[u.id]=r
	recs.append(r)
	_write_all(r)
	_seat(u,r.slot)
	u.model.visible=false
	u.model.process_mode=Node.PROCESS_MODE_DISABLED
	# A hidden rig has some fifteen nodes. Cut loose, they are not told about
	# every step their owner takes. pose() and wake() put it back in place.
	r.rest=u.model.transform
	u.model.top_level=true
	place(r,_level(r))
	joins+=1

func _rate(anim:AnimationPlayer)->float:
	return absf(anim.get_playing_speed())/maxf(absf(anim.speed_scale),.0001)

# The few people right in front of the lens keep the full rig.
var near_ones={}
func keep_real(u)->bool:
	if u.node.position.distance_squared_to(g.cam.position)>=REAL*REAL:
		near_ones.erase(u.id)
		return false
	if near_ones.has(u.id):return true
	if near_ones.size()>=REAL_MAX:
		for id in near_ones.keys():
			var o=g.roster.get(id)
			if !o or !is_instance_valid(o.node) or o.node.position.distance_squared_to(g.cam.position)>=REAL*REAL:near_ones.erase(id)
		if near_ones.size()>=REAL_MAX:return false
	near_ones[u.id]=true
	return true

# Where the clip stands on the crowd clock.
func moment(r:Rec)->float:
	var t=(clock-r.t0)*r.rate
	var n:float=r.clip.length
	match r.clip.loop:
		Animation.LOOP_NONE:return clampf(t,.0,n)
		Animation.LOOP_LINEAR:return fposmod(t,n)
	t=fposmod(t,n*2.)
	return t if t<=n else n*2.-t

# Phase from 0 to 1 for the footsteps, or -1 when the rig is live.
func phase(u)->float:
	var r=by_id.get(u.id)
	return moment(r)/r.clip.length if r else -1.

# Give the real player the time that was on screen, without moving a bone.
func sync(r:Rec,update=false):
	if !is_instance_valid(r.anim):return
	if r.anim.current_animation!=r.label or r.label=="":return
	if update:
		# The idle player still holds the blend its last play() asked for.
		var rate=r.rate
		r.anim.stop(true)
		r.anim.play(r.label,.0,rate)
	r.anim.seek(moment(r),update)
func sync_all():
	for r in recs:sync(r)

# Read a joint of a crowd member: pose the hidden rig for one moment.
func pose(u):
	var r=by_id.get(u.id)
	if !r or !is_instance_valid(r.node):return
	u.model.transform=r.node.global_transform*r.rest
	sync(r,true)

# The real rig comes back, in the pose the crowd was showing.
func wake(u,falling=false):
	if !u:return
	var r=by_id.get(u.id)
	if !r:return
	by_id.erase(u.id)
	recs.erase(r)
	touched.erase(r)
	clear_spots(r)
	free.append(r.slot)
	_seat(u,-1)
	leaves+=1
	if !is_instance_valid(u.model):return
	u.model.top_level=false
	u.model.transform=r.rest
	u.model.process_mode=Node.PROCESS_MODE_INHERIT
	u.model.visible=true
	if r.label!="" and r.anim.current_animation==r.label:sync(r,true)
	elif r.anim.current_animation!="":r.anim.seek(r.anim.current_animation_position,true)
	elif r.clip:
		# Finished clip: hold its last frame.
		r.anim.play(r.label,.0,r.rate)
		r.anim.seek(r.clip.length-.0001,true)
	var driver=r.driver
	if driver and is_instance_valid(driver) and (!driver.pulses.is_empty() or driver.course>=.0 or driver.step_last>=.0):
		driver.active=true
		if falling:driver._process_modification_with_delta(.0)

func release_all():
	for r in fallen.values():
		if r.body and !r.body.dropped:g.bodies.thaw(r.body)
		else:bury(r)
	if recs.is_empty():return
	for r in recs.duplicate():wake(r.u)

# ---- falling inside the crowd
func now()->float:return g.elapsed+clampf(g.step_bank,.0,.0249)

func fall(u):
	if !falling or g.state!="play" or !g.combat.army:return null
	var r=fallen.get(u.id)
	if r:return r
	r=by_id.get(u.id)
	if !r or pits.is_empty() or !taught[r.role] or u.hero or r.cloth!=g.combat.uniform_material(u) or absf(u.model.scale.x-.299)>.0005:return null
	by_id.erase(u.id)
	recs.erase(r)
	touched.erase(r)
	_seat(u,-1)
	r.pit=pits.pop_back()
	r.veil=.0
	r.hint=1.
	fallen[u.id]=r
	drops+=1
	return r

# The solver has written this row. From now on the shader reads the joints there.
func mark(r:Rec):
	var i=r.slot*WIDE+12
	if table[i]>=.0:
		table[i]=-1.-r.pit
		table[i+11]=-99.
		dirty=true
	# In the sea he goes on below the surface (underwater.gd).
	if r.body and r.body.wet!=r.dipped:
		r.dipped=r.body.wet
		place(r,r.lod)
		return
	if r.veil>.0 and !r.gone or r.hint<=.0 and r.spots.size()>2:
		r.gone=r.veil>.0
		place(r,r.lod)
		return
	for spot in r.spots:spot[0].mm.set_instance_custom_data(spot[1],_tag(spot[0],r))

func bury(r:Rec,back=false):
	if r.pit<0:return
	fallen.erase(r.u.id)
	clear_spots(r)
	pits.append(r.pit)
	free.append(r.slot)
	r.pit=-1
	r.body=null
	if !back or !is_instance_valid(r.u.model):return
	var u=r.u
	u.model.top_level=false
	u.model.transform=r.rest
	u.model.process_mode=Node.PROCESS_MODE_INHERIT
	u.model.visible=true

# On both feet again: the clip carries on from the very pose just drawn.
func rise(r:Rec,label:String,at:float,rate:float):
	pits.append(r.pit)
	fallen.erase(r.u.id)
	r.pit=-1
	r.body=null
	r.veil=.0
	r.gone=false
	r.dipped=false
	r.label=label
	r.clip=banks[r.role].clips[label]
	r.loop=r.clip.loop
	r.length=r.clip.length
	r.rate=rate
	r.t0=clock-at/rate
	r.old=null
	r.fade=.0
	r.began=-9.
	r.turn=.0
	r.stamp=-1.
	r.step=-1.
	r.pose=r.node.transform
	r.hint=1.
	by_id[r.u.id]=r
	recs.append(r)
	_write_all(r)
	g.place_unit(r.u)
	_seat(r.u,r.slot)
	place(r,_level(r))

# The match is over: let go of bodies still lying about.
func forget():
	for r in fallen.values():r.body=null
	fallen.clear()

# ---- table
func _write_pose(r:Rec):
	var i=r.slot*WIDE
	var t:=r.pose
	var s:=.299
	var b:=t.basis
	if absf(r.turn)>.0001:b=b*Basis(Vector3.UP,r.turn)
	table[i]=b.x.x*s
	table[i+1]=b.y.x*s
	table[i+2]=b.z.x*s
	table[i+3]=t.origin.x
	table[i+4]=b.x.y*s
	table[i+5]=b.y.y*s
	table[i+6]=b.z.y*s
	table[i+7]=t.origin.y
	table[i+8]=b.x.z*s
	table[i+9]=b.y.z*s
	table[i+10]=b.z.z*s
	table[i+11]=t.origin.z
	dirty=true

func _write_clip(r:Rec):
	var i=r.slot*WIDE+12
	table[i]=r.clip.start+r.clip.mode
	table[i+1]=r.clip.count
	table[i+2]=r.t0
	table[i+3]=r.rate*r.clip.fps
	if r.old:
		table[i+4]=r.old.start+r.old.mode
		table[i+5]=r.old.count
		table[i+6]=r.old0
		table[i+7]=r.old_rate*r.old.fps
	table[i+8]=r.began
	table[i+9]=r.fade
	table[i+10]=fposmod(r.u.id*.61803399,1.)
	dirty=true

func _write_hits(r:Rec):
	var i=r.slot*WIDE+24
	var list=r.driver.pulses if r.driver else []
	for k in 2:
		var hit=list[-1-k] if list.size()>k else null
		var j=i+k*4
		if hit:
			table[j]=hit[1].x
			table[j+1]=hit[1].y
			table[j+2]=hit[2]
			table[j+3]=hit[0]
			table[i+12+k]=hit[3]
		else:table[j+3]=-99.
	table[i+14]=.353 if r.moving else 1.
	table[i+15]=r.u.yaw
	_deadline(r)
	dirty=true

# Past this moment the shader skips the reaction altogether.
func _deadline(r:Rec):
	var until:=-99.
	if r.driver:
		for hit in r.driver.pulses:until=maxf(until,hit[0]+hit[3]*1.1)
		until=maxf(until,r.driver.step_last+.182)
	table[r.slot*WIDE+23]=until

func _write_step(r:Rec):
	var i=r.slot*WIDE+32
	var d=r.driver
	table[i]=d.step_vector.x if d else .0
	table[i+1]=d.step_vector.y if d else .0
	table[i+2]=fposmod(d.step_phase,TAU) if d else .0
	table[i+3]=d.step_last if d else -99.
	table[i+7]=r.u.yaw
	_deadline(r)
	dirty=true

func _write_all(r:Rec):
	r.moving=r.u.moving
	_write_pose(r)
	_write_clip(r)
	_write_hits(r)
	_write_step(r)

# ---- per tick
func _level(r:Rec)->int:
	var at:Vector3=r.pose.origin
	var eye:Vector3=g.cam.position
	# Everybody well beyond the curve of the world stays out of the draw.
	if at.dot(eye)<at.length()*(w.R-3.5):return -1
	var d=at.distance_to(eye)
	if d<NEAR-(.8 if r.lod>0 else .0):return 0
	return 1 if d<FAR+(1.5 if r.lod==1 else .0) else 2

func _change(r:Rec,label:String)->bool:
	if label=="":return true
	var next=banks[r.role].clips.get(label)
	if !next:return false
	var half=r.fade>.0 and r.old and clock-r.began<r.fade*.5
	if !half:
		r.old=r.clip
		r.old0=r.t0
		r.old_rate=r.rate
	r.fade=.15
	for key in BLENDS:
		if label.begins_with(key):
			r.fade=BLENDS[key]
			break
	r.began=clock
	r.label=label
	r.clip=next
	r.loop=next.loop
	r.length=next.length
	r.rate=_rate(r.anim)
	# Seen up to one tick after it began.
	r.t0=clock-.0125*g.settings.speed-r.anim.current_animation_position/maxf(.001,r.rate)
	_write_clip(r)
	return true

# A blow, a recoil, a shove or a change of course reports here once, so
# nobody has to ask every soldier about it on every tick.
func touch(u):
	var r=by_id.get(u.id)
	if r:touched[r]=true

func _react(r:Rec):
	if !r.driver:
		if !r.u.model.has_meta("hit_pose"):
			touched.erase(r)
			return
		r.driver=r.u.model.get_meta("hit_pose")
	var d=r.driver
	var turning:=.0
	if d.course>=.0:
		turning=d.course_angle(g.elapsed)
		if g.elapsed-d.course>.149:
			d.course=-1.
			turning=.0
	if turning!=r.turn:
		r.turn=turning
		_write_pose(r)
		# A body turned off its course is posed here, tick by tick.
		_seat(r.u,r.slot if turning==.0 else -1)
	if d.step_last!=r.step:
		r.step=d.step_last
		_write_step(r)
	var newest:float=d.pulses[-1][0]+d.pulses[-1][3] if !d.pulses.is_empty() else -1.
	if newest!=r.stamp:
		r.stamp=newest
		_write_hits(r)
	if d.course<.0:touched.erase(r)

func _watch(r:Rec)->bool:
	var u:Dictionary=r.u
	if u.ragdoll or u.ship or u.garrison or u.hp<=.0 or u.air>.0:return false
	var label:=r.anim.current_animation
	if label!=r.label:
		if !_change(r,label):return false
	elif r.loop==0:
		if (clock-r.t0)*r.rate>=r.length:
			r.anim.seek(r.length,false)
			r.anim.pause()
	elif label=="Running":
		var rate:=_rate(r.anim)
		if rate!=r.rate:
			# Keep the stride where it is and change only its pace.
			var now:=moment(r)
			r.rate=rate
			r.t0=clock-now/maxf(.001,rate)
			_write_clip(r)
	if r.moving!=u.moving:
		r.moving=u.moving
		_write_hits(r)
	return true

var owed=0
var beat=0
func step():
	var half:int=beat&1
	# The C++ army writes every place it chose itself, on every frame. Only a
	# person moved by a script is still copied here, and every second tick does.
	var painted:bool=g.combat.army!=null and Looks.on("smooth_walk")
	for i in range(recs.size()-1,-1,-1):
		var r:Rec=recs[i]
		if !is_instance_valid(r.node):
			wake(r.u)
			continue
		if (r.slot&1)==half:
			if !_watch(r):
				_note("clip "+r.anim.current_animation if r.u.hp>.0 and !r.u.ragdoll else "fell")
				wake(r.u)
				continue
		elif painted and r.turn==.0:continue
		var at:=r.node.transform
		if at!=r.pose:
			r.pose=at
			_write_pose(r)
	for r in touched.keys():_react(r)
	# Slow questions in eighths: costume, visibility, distance.
	var turn8:int=beat&7
	for i in range(recs.size()-1,-1,-1):
		var r:Rec=recs[i]
		if (r.slot&7)!=turn8:continue
		var u:Dictionary=r.u
		if !fits_inside(u) or (r.role==1 and (u.grip.carried or u.grip.lay_down)) or r.cloth!=u.body.material_override or r.rig.get_child_count()!=banks[r.role].children+(1 if u.model.has_meta("hit_pose") else 0):
			_note("costume")
			wake(u)
			continue
		var lod=_level(r)
		if lod!=r.lod:place(r,lod)
		if lod==0 and keep_real(u) and clock-r.began>.25:
			_note("near")
			wake(u)
	for r in fallen.values():
		if (r.slot&7)!=turn8 or !r.body:continue
		r.pose.origin=r.body.points[0]
		var lod=_level(r)
		if lod!=r.lod:
			var hidden=r.lod<0
			place(r,lod)
			if hidden:
				r.body.dirty=true
				r.body.render(clampf(g.step_bank/.025,.0,1.))
	# Newcomers and people whose rig is free again.
	var units:Array=g.units
	var before:int=joins
	var began:=Time.get_ticks_usec()
	for i in range(beat&3,units.size(),4):
		var u=units[i]
		if !by_id.has(u.id):
			consider(u)
			# A whole army that qualifies at once files in over a few ticks.
			if joins>before and g.elapsed>1. and Time.get_ticks_usec()-began>JOIN_US:break

func _note(reason:String):why[reason]=why.get(reason,0)+1

func fits_inside(u)->bool:
	return is_instance_valid(u.model) and !u.model.visible and u.node.visible and !u.get("kneel",0) and !u.get("at_rest",false) and u.debark<=.0 and u.drown<=.0 and !u.home_phase and !u.get("egress") and g.roster.get(u.id)==u

# With smooth_walk the C++ army writes the poses between two ticks straight
# into the table, so the crowd walks on every frame like the real rigs.
func _seat(u,slot:int):
	var army=g.combat.army if g.combat else null
	if army and Looks.on("smooth_walk"):army.seat(u,slot)

func frame(dt:float):
	if !on:return
	if g.state=="pause":return
	if g.state!="play" or !g.board or !g.combat:
		if !recs.is_empty() or !fallen.is_empty():release_all()
		return
	var began=Time.get_ticks_usec()
	clock+=dt*g.settings.speed
	if baking:bake((2500 if g.units.size()<120 else 6000) if g.elapsed>1. else 60000)
	if g.tick_count!=tick:
		owed=mini(owed+g.tick_count-tick,2)
		tick=g.tick_count
	# Half of the people are looked over per battle step, in a frame without
	# one where there is any. At most one half in a frame.
	if owed>0 and (g.calm or owed>1 or !g.evening):
		owed=owed-1 if g.evening else 0
		steps+=1
		beat=beat+1 if g.evening else tick
		step()
	if g.combat.army and Looks.on("smooth_walk") and g.combat.army.paint(table,.299)>0:dirty=true
	if !soon.is_empty():
		# The fading batches are made and drawn once, unseen, while the army
		# files in. Their pipelines would otherwise compile in mid-battle.
		var pair=soon.pop_back()
		var o:Batch=batch("gone",pair[0],pair[1],1)
		if o.crew.is_empty():
			o.mm.set_instance_custom_data(0,Color(recs[0].slot if !recs.is_empty() else 0,pair[1],.9999,0))
			o.mm.visible_instance_count=1
			o.node.visible=true
			unseen.append([o,4])
	for i in range(unseen.size()-1,-1,-1):
		unseen[i][1]-=1
		if unseen[i][1]>0:continue
		var o:Batch=unseen[i][0]
		unseen.remove_at(i)
		o.mm.visible_instance_count=o.crew.size()
		o.node.visible=!o.crew.is_empty()
	flush()
	spent+=Time.get_ticks_usec()-began

func flush():
	RenderingServer.global_shader_parameter_set("crowd_clock",Vector4(clock,g.elapsed+clampf(g.step_bank,.0,.0249),.0,.0))
	if dirty:
		dirty=false
		image.set_data(TEXELS,SLOTS,false,Image.FORMAT_RGBAF,table.to_byte_array())
		sheet.update(image)
	if stirred:
		stirred=false
		falls_image.set_data(EXTRA,PITS,false,Image.FORMAT_RGBAF,falls.to_byte_array())
		falls_sheet.update(falls_image)
