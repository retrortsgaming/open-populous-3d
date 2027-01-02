extends RefCounted

# The women and the children: bodies of their own on the man's skeleton.
# Every number that differs from him comes from the model file, so a new
# model needs no change here. Without the file everything
# falls back to the man's body, as it was before.
# A unit remembers who it is in u.form ("woman", "child"), also in a save.
const HIM={"crown":1.867,"leg":1.,"lift":.0,"arm_out":.0,"easy":.17,
	"cap":[1.669,-.041,.124,.223,.130,.244],"cape":[1.257,-.042,.418,.270,.278]}
const SCALE=.299
# A dress is a larger patch of cloth than his tunic: a calmer green than his.
const GREEN=Vector3(.03,.175,.05)
const FORMS=["woman","child"]
# The Mage has a body of his own too (mage_body.gd), on the same skeleton.
const BODIES=["woman","child","mage"]
const Looks=preload("res://looks.gd")
static var there={}

static func has(form)->bool:
	if form not in BODIES:return false
	if !there.has(form):there[form]=Looks.on("own_bodies") and ResourceLoader.exists("res://models/"+form+".glb")
	return there[form]

# "guard" for everybody who wears his body: the first half of every cloth key.
static func key(u)->String:
	var form=u.get("form","")
	return form if form!="" and has(form) else "guard"

static func file(form,clip="run")->String:
	if has(form):return form
	return ("guard" if form in FORMS else str(form))+clip

static var known={}
static func info(g,form)->Dictionary:
	if !has(form):return HIM
	if !known.has(form):
		var o=g.asset(form)
		var row=HIM.duplicate()
		for n in o.find_children("*","",true,false):
			if n.has_meta("extras"):row.merge(n.get_meta("extras"),true)
		var rig:Skeleton3D=o.find_children("*","Skeleton3D",true,false)[0]
		# Which way an upper arm turns to stand off the body.
		for side in ["Left","Right"]:
			var b=rig.get_bone_global_rest(rig.find_bone("mixamorig_"+side+"Shoulder")).basis.orthonormalized()
			row[side]=(b.transposed()*Vector3(.0,.0,1. if side=="Left" else -1.)).normalized()
		o.free()
		known[form]=row
	return known[form]

# His finished clips on this body: the same turns, the hips as high as these legs are
# long, the arms as far out as the skirt needs.
static func mirror(g,form,stock:AnimationLibrary)->AnimationLibrary:
	var row=info(g,form)
	var out=AnimationLibrary.new()
	for name0 in stock.get_animation_list():
		var clip:Animation=stock.get_animation(name0).duplicate(true)
		var calm=name0=="Running" or name0=="stroll" or name0.begins_with("idle")
		for j in range(clip.get_track_count()-1,-1,-1):
			var bone=String(clip.track_get_path(j).get_concatenated_subnames()).trim_prefix("mixamorig_")
			match clip.track_get_type(j):
				Animation.TYPE_POSITION_3D:
					if bone!="Hips":
						clip.remove_track(j)
						continue
					for k in clip.track_get_key_count(j):clip.track_set_key_value(j,k,clip.track_get_key_value(j,k)*row.leg+Vector3(.0,row.lift,.0))
				Animation.TYPE_ROTATION_3D:
					if !calm or bone not in ["LeftArm","RightArm"] or row.arm_out<=.0:continue
					var off=Quaternion(row[bone.trim_suffix("Arm")],deg_to_rad(row.arm_out))
					for k in clip.track_get_key_count(j):clip.track_set_key_value(j,k,(off*clip.track_get_key_value(j,k)).normalized())
		out.add_animation(name0,clip)
	return out

# The same clips with a run for shorter legs: a cycle covers less ground, so it is
# over sooner. pace: one step against his.
static func gait(stock:AnimationLibrary,pace:float)->AnimationLibrary:
	var out=AnimationLibrary.new()
	for name0 in stock.get_animation_list():out.add_animation(name0,stock.get_animation(name0))
	var run:Animation=stock.get_animation("Running").duplicate(true)
	for j in run.get_track_count():
		var n=run.track_get_key_count(j)
		# Key by key without one ever passing its neighbour.
		for i in n:
			var k=i if pace<1. else n-1-i
			run.track_set_key_time(j,k,run.track_get_key_time(j,k)*pace)
	run.length*=pace
	out.remove_animation("Running")
	out.add_animation("Running",run)
	return out

static func clips(g,form)->AnimationLibrary:
	if !has(form):return g.clips.get("guard" if form=="" or form in FORMS else form)
	if !g.clips.has(form) and g.clips.has("guard"):g.clips[form]=mirror(g,form,g.clips.guard)
	return g.clips.get(form)

static func _raise(g,form)->Node3D:
	var o=g.asset(form)
	o.set_meta("form",form)
	o.find_children("*","Skeleton3D",true,false)[0].set_meta("leg",info(g,form).leg)
	return o

# Somebody who only stands or sits in a picture. He may stand in for them.
static func figure(g,form,clip="idle")->Node3D:
	if !has(form) or clips(g,form)==null:
		var him=g.asset("guard"+clip)
		him.scale=Vector3.ONE*SCALE*(.685 if form=="child" else 1.)
		return him
	var o=_raise(g,form)
	o.scale=Vector3.ONE*SCALE
	var own=AnimationLibrary.new()
	for name0 in (["idle"] if clip=="idle" else ["idle","Running"]):own.add_animation(name0,clips(g,form).get_animation(name0).duplicate())
	var player=o.get_node("AnimationPlayer")
	player.remove_animation_library("")
	player.add_animation_library("",own)
	return o

# The cloth with this number (0 blue, 1 red, 2 green, 3 gold) for this unit's body.
static func cloth(g,u,number)->Material:
	var name0=key(u)
	if name0!="guard" and !g.mats.has(name0+str(number)):paint(g,u.body,name0,number)
	return g.mats.get(name0+str(number))

static func paint(g,mesh,form,number):
	if number<2 or !g.mats.has("guard"+str(number)):
		# skin() takes the picture from the file's own material, not from a cloth worn before.
		if !g.mats.has(form+str(number&1)):mesh.material_override=null
		g.skin(mesh,form,number&1)
		if has(form):g.mats[form+str(number&1)].set_shader_parameter("tall",.52*info(g,form).crown/HIM.crown)
		return
	var dye=g.mats["guard"+str(number)].duplicate()
	dye.set_shader_parameter("tall",.52*info(g,form).crown/HIM.crown)
	dye.set_shader_parameter("dye",mesh.get_active_material(0).albedo_texture if !mesh.material_override else mesh.material_override.get_shader_parameter("dye"))
	if number==2:dye.set_shader_parameter("banner",GREEN)
	g.mats[form+str(number)]=dye
	mesh.material_override=dye

# Without the outline behind hills: passengers, people in a picture. banner: another colour.
static func plain(g,mesh,form,side=0,banner=null):
	var name0=form if has(form) else "guard"
	var id="plain"+name0+str(side)+str(banner)
	if !g.mats.has(id):
		paint(g,mesh,name0,side)
		var dye=g.mats[name0+str(side)].duplicate()
		dye.next_pass=null
		if banner!=null:dye.set_shader_parameter("banner",banner)
		g.mats[id]=dye
	mesh.material_override=g.mats[id]

# Their clips are copied from his once, which takes a tenth of a second. That
# belongs to the loading of a chapter, not to the moment somebody walks up.
static func warm(g):
	for u in g.units:
		if u.hero or u.team!=g.me or u.role!="guardian" or !is_instance_valid(u.anim) or u.model.get_meta("form","")!="":continue
		if g.combat:g.combat.rest_library(u)
		for form in FORMS:
			var stock=form+":"+str(u.get("attack_style",""))
			if has(form) and !g.clips.has(stock):g.clips[stock]=mirror(g,form,u.anim.get_animation_library(""))
		return

# Give a guest a body of their own, right after the spawn or after a load. They carry
# no gear. True when the unit now has it.
static func body(g,u,form)->bool:
	if form!="":u.form=form
	if !has(form) or u.hero or u.role!="guardian" or !u.node:return false
	if u.model.get_meta("form","")==form:return true
	if g.combat:g.combat.rest_library(u)
	# One of five sizes, always the same one for the same person. The steps last as
	# long as these legs need for the ground they cover, whoever sets the pace
	# (unit_motion.gd or the C++ army).
	var tall=int(fposmod(u.id*.7548777,1.)*5.)
	var size=SCALE*(1.+(tall*.25-.5)*(.16 if form=="child" else .07))
	var stock=form+":"+str(u.get("attack_style",""))
	var name0=stock+str(tall)
	if !g.clips.has(stock):g.clips[stock]=mirror(g,form,u.anim.get_animation_library(""))
	if !g.clips.has(name0):g.clips[name0]=gait(g.clips[stock],info(g,form).leg*size/SCALE)
	var old=u.model
	var o=_raise(g,form)
	o.scale=Vector3.ONE*size
	o.set_meta("size",size)
	u.node.add_child(o)
	u.node.move_child(o,old.get_index())
	var player:AnimationPlayer=o.get_node("AnimationPlayer")
	player.remove_animation_library("")
	player.add_animation_library("",g.clips[name0])
	player.speed_scale=u.anim.speed_scale
	player.callback_mode_process=u.anim.callback_mode_process
	player.active=u.anim.active
	player.play("idle")
	u.model=o
	u.anim=player
	u.body=o.find_children("*","MeshInstance3D",true,false)[0]
	paint(g,u.body,form,u.team)
	u.body.set_instance_shader_parameter("person",fposmod(u.id*.61803399,1.))
	u.node.remove_child(old)
	old.queue_free()
	return true
