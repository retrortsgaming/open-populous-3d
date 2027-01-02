extends RefCounted

# The body and the clips of the Mage. His own model is res://models/mage.glb on the man's
# skeleton (models/_tools/folk_rig.py). Until it is there he is the man, a little taller. His
# clips are the man's: the run, the breathing with a flame on his open right hand, and one
# clip that is only his: both feet planted, the hand rises, the flame grows, he throws.
const People=preload("res://people.gd")
const TALL=1.15                       # against a fighter
# Where the ball leaves his hand, in the model's own metres, z ahead. Tick 28 of the clip.
const HAND=Vector3(-.15,1.66,.56)
const AT=[.0,.10,.22,.36,.50,.60,.66,.70,.76,.84,.95,1.08,1.22,1.36]
# One column for each time above.
const HOLD=[.0,.34,.82,1.,1.,1.,1.,1.,1.,1.,1.,.80,.36,.0]         # how much of the pose counts
const TURN=[.0,-.06,-.22,-.44,-.58,-.63,-.30,.10,.40,.50,.42,.24,.08,.0]
const LEAN=[.0,-.02,-.06,-.11,-.14,-.13,-.01,.12,.23,.27,.20,.10,.03,.0]
const SINK=[.0,.03,.06,.07,.065,.06,.07,.085,.10,.105,.08,.05,.02,.0]
const PUSH=[.0,-.02,-.05,-.075,-.085,-.08,-.01,.07,.12,.135,.11,.06,.02,.0]
const STEP=[.0,.10,.42,.82,1.,1.,1.,1.,1.,1.,1.,.74,.28,.0]
const LIFT=[.0,.05,.09,.03,.0,.0,.0,.0,.0,.0,.03,.06,.03,.0]
const RIGHT=[Vector3(-.30,1.02,.20),Vector3(-.36,1.16,.26),Vector3(-.43,1.42,.20),Vector3(-.44,1.72,.02),Vector3(-.40,1.90,-.10),
	Vector3(-.38,1.93,-.14),Vector3(-.30,1.88,.16),Vector3(-.15,1.66,.56),Vector3(-.02,1.38,.70),Vector3(.08,1.14,.64),
	Vector3(.05,1.06,.52),Vector3(-.10,1.05,.38),Vector3(-.24,1.06,.28),Vector3(-.30,1.06,.24)]
const FINGERS=[Vector3(0,.4,1),Vector3(0,.6,.8),Vector3(-.1,.9,.4),Vector3(-.1,1,.1),Vector3(-.1,1,-.15),
	Vector3(-.1,1,-.2),Vector3(0,.9,.5),Vector3(0,.35,1),Vector3(.1,-.3,1),Vector3(.2,-.6,.8),
	Vector3(.2,-.5,.8),Vector3(0,-.1,1),Vector3(0,.2,1),Vector3(0,.4,1)]
# The left arm points the way, then comes back to the side as the right one goes.
const LEFT=[Vector3(.30,1.00,.14),Vector3(.30,1.10,.28),Vector3(.26,1.30,.46),Vector3(.20,1.42,.58),Vector3(.17,1.45,.62),
	Vector3(.18,1.44,.60),Vector3(.26,1.34,.44),Vector3(.34,1.18,.22),Vector3(.38,1.06,.02),Vector3(.38,1.00,-.06),
	Vector3(.36,.98,.0),Vector3(.33,.98,.08),Vector3(.31,.99,.12),Vector3(.30,1.00,.14)]
# The hand that carries the flame while he stands.
const PALM=Vector3(-.33,1.13,.36)
static var libs={}

static func size()->float:return People.SCALE*TALL
static func own()->bool:return People.has("mage")

# After the spawn has given him the man's body, his cloth and his clips.
static func dress(g,u):
	var key="mage:"+("own" if own() else "man")
	var row=People.info(g,"mage")
	# The crown of his head, not the tip of a hood, makes him 1.15 fighters tall.
	var scale0=size()*People.HIM.crown/row.crown
	if !libs.has(key) or g.clips.get(key)!=libs[key]:
		var stock=AnimationLibrary.new()
		var his=u.anim.get_animation_library("")
		for name0 in his.get_animation_list():stock.add_animation(name0,his.get_animation(name0))
		g.combat.equipment.roll(stock,false)
		if own():stock=People.mirror(g,"mage",stock)
		libs[key]=clips(People.gait(stock,row.leg*scale0/People.SCALE),u)
		g.clips[key]=libs[key]
	if own():change(g,u)
	u.model.scale=Vector3.ONE*scale0
	u.model.set_meta("size",scale0)
	u.anim.stop(true)
	u.anim.remove_animation_library("")
	u.anim.add_animation_library("",libs[key])

static func change(g,u):
	u.form="mage"
	var old=u.model
	var o=People._raise(g,"mage")
	u.node.add_child(o)
	u.node.move_child(o,old.get_index())
	var player:AnimationPlayer=o.get_node("AnimationPlayer")
	player.speed_scale=u.anim.speed_scale
	player.callback_mode_process=u.anim.callback_mode_process
	player.active=u.anim.active
	u.model=o
	u.anim=player
	u.body=o.find_children("*","MeshInstance3D",true,false)[0]
	People.paint(g,u.body,"mage",u.team)
	u.body.set_instance_shader_parameter("person",fposmod(u.id*.61803399,1.))
	u.node.remove_child(old)
	old.queue_free()

static func clips(stock:AnimationLibrary,u)->AnimationLibrary:
	# The solver reads the bones in his quiet stance, as craft.gd does for the other trades.
	var solver=preload("res://bow_clips.gd").new()
	var rig:Skeleton3D=u.model.find_children("*","Skeleton3D",true,false)[0]
	u.anim.play("idle",.0)
	u.anim.seek(1.98,true)
	rig.force_update_all_bone_transforms()
	solver.read_rig(rig)
	var out=AnimationLibrary.new()
	for name0 in stock.get_animation_list():
		var clip:Animation=stock.get_animation(name0)
		out.add_animation(name0,carry(solver,clip) if name0.begins_with("idle") else clip)
	out.add_animation("mage_throw",cast(solver,stock.get_animation("idle")))
	solver.rig=null
	u.anim.stop(true)
	return out

static func bone_of(rig,clip,t)->int:
	var path:NodePath=clip.track_get_path(t)
	return rig.find_bone(String(path.get_subname(0))) if path.get_subname_count() else -1

# The same quiet breathing with the right hand held out, open, at the height of the ribs.
static func carry(solver,source:Animation)->Animation:
	var clip:Animation=source.duplicate(true)
	var pose={}
	solver.arm(pose,Transform3D.IDENTITY,"Right",PALM,Vector3(-.75,-.9,-.3),Vector3(.06,.30,.95).normalized(),1.)
	for t in clip.get_track_count():
		if clip.track_get_type(t)!=Animation.TYPE_ROTATION_3D:continue
		var i=bone_of(solver.rig,clip,t)
		if !pose.has(i):continue
		# A little of his breath stays in the arm.
		var first:Quaternion=clip.track_get_key_value(t,0)
		for k in clip.track_get_key_count(t):
			var breath:Quaternion=first.inverse()*clip.track_get_key_value(t,k)
			clip.track_set_key_value(t,k,(pose[i]*Quaternion.IDENTITY.slerp(breath.normalized(),.35)).normalized())
	return clip

static func pose(solver,j)->Dictionary:
	var out={}
	var bone=solver.bone
	var fixed=solver.fixed
	var hold:float=HOLD[j]
	# The hips sink and lean into the throw. The left foot has stepped ahead, the right one stays.
	var shift=Vector3(.0,-SINK[j],PUSH[j])
	var rot=Basis(Vector3.UP,TURN[j]*.40)
	var hip=fixed[bone.Hips]
	var parent=solver.parents[bone.Hips]
	var ground=fixed[parent].basis if parent>=0 else Basis.IDENTITY
	var pivot=Transform3D(rot,hip.origin+shift-rot*hip.origin)
	out.transfer=ground.inverse()*shift
	out[bone.Hips]=((ground.inverse()*rot*ground).get_rotation_quaternion()*solver.bases[bone.Hips]).normalized()
	solver.step_leg(out,"Left",pivot,Vector3(.03*STEP[j],LIFT[j],.27*STEP[j]),clampf(hold*1.4,.0,1.))
	solver.step_leg(out,"Right",pivot,Vector3(-.03*STEP[j],.0,-.05*STEP[j]),clampf(hold*1.4,.0,1.))
	var s=bone.Spine
	var pos=fixed[s].origin
	var r=Basis(Vector3.RIGHT,LEAN[j])*Basis(Vector3.UP,TURN[j])
	var delta=Transform3D(r,pivot*pos-r*pos)
	var own_r=rot.inverse()*r
	var torso=fixed[solver.parents[s]].basis
	out[s]=((torso.inverse()*own_r*torso).get_rotation_quaternion()*solver.bases[s]).normalized()
	# His eyes stay on the target.
	var neck=fixed[solver.parents[bone.Head]].basis
	out[bone.Head]=((neck.inverse()*Basis(Vector3.UP,-TURN[j]*.86)*Basis(Vector3.RIGHT,-LEAN[j]*.8)*neck).get_rotation_quaternion()*solver.bases[bone.Head]).normalized()
	solver.arm(out,delta,"Right",RIGHT[j],Vector3(-.95,-.35,-.55) if j<6 else Vector3(-.9,-.2,-.5),FINGERS[j].normalized(),hold)
	solver.arm(out,delta,"Left",LEFT[j],Vector3(.5,-.95,-.2),Vector3(-.05,.25,1.).normalized(),hold)
	return out

static func cast(solver,idle:Animation)->Animation:
	var anim=Animation.new()
	anim.length=AT.back()
	var keys=[]
	for j in AT.size():keys.append(pose(solver,j))
	for t in idle.get_track_count():
		var type=idle.track_get_type(t)
		if type not in [Animation.TYPE_POSITION_3D,Animation.TYPE_ROTATION_3D,Animation.TYPE_SCALE_3D]:continue
		var i=bone_of(solver.rig,idle,t)
		if i<0:continue
		var chan=anim.add_track(type)
		anim.track_set_path(chan,idle.track_get_path(t))
		match type:
			Animation.TYPE_POSITION_3D:
				if i==solver.bone.Hips:
					for j in AT.size():anim.position_track_insert_key(chan,AT[j],solver.initial[i]+keys[j].transfer)
				else:anim.position_track_insert_key(chan,.0,solver.initial[i])
			Animation.TYPE_SCALE_3D:anim.scale_track_insert_key(chan,.0,solver.rig.get_bone_pose_scale(i))
			_:
				if !keys[0].has(i):anim.rotation_track_insert_key(chan,.0,solver.bases[i])
				else:
					for j in AT.size():anim.rotation_track_insert_key(chan,AT[j],keys[j][i].normalized())
	return anim
