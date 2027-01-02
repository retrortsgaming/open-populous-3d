extends RefCounted

# A single painted hide with 24 independently posed bones. Art reads fixed
# distances, time and contact from ForestPack and never changes the animals.
const HIDE=preload("res://grey_wolf.gdshader")
const PAINTED=preload("res://grey_wolf_painted.gdshader")
const TRACE=preload("res://wolf_trace.gdshader")
const HIPS=0
const CHEST=1
const SKULL=2
const JAW=3
const BRUSH=6
const TIP=7
const MAX_PACK=12
const MARKS=9
const BITE_POINT=Vector3(.039,.37,.559)
const NECK=Vector3(.0,.437,.272)
const CHIN=Vector3(.0,.395,.421)
const RUMP=Vector3(.0,.387,-.282)
const SWISH=Vector3(.0,.263,-.483)
const CENTRE=Vector3(.0,.361,.0)
const PAWS=[Vector3(-.092,.0,.227),Vector3(.092,.0,.227),Vector3(-.089,.0,-.212),Vector3(.089,.0,-.212)]
const HUE=[Vector3(.96,1.,1.05),Vector3(1.11,.94,.79),Vector3(.80,.86,.92),Vector3(1.02,1.04,1.11)]
# Where each joint sits, in metres: the code wolf, and the painted wolf of
# wolf.glb, which holds its head higher and hangs its tail. legs: shoulder,
# elbow, wrist, pad as painted. paws: where those pads stand in the game.
# drop: how far the trunk falls to lie on its flank. crouch: how much it
# lowers itself to stride. reach: a lying leg. wag and flat: tail lift.
# gape: how far the jaw hangs at rest. eye: where the night glow sits.
# size: drawn at this scale, so that a soldier looks down on the back of the
# wolf. fang: how far before its middle the teeth of a wolf close when the body
# itself stays; the lunge makes up the rest of the way to the one it bites.
const CODED={"size":1.,"centre":CENTRE,"neck":NECK,"chin":CHIN,"rump":RUMP,"swish":SWISH,"bite":BITE_POINT,
	"tip":Vector3(.0,.129,-.681),"ear":Vector3(.08,.542,.332),"breath":Vector3(.0,.421,.6),"pad":.058,
	"drop":.235,"crouch":.0,"reach":1.,"wag":1.,"flat":.19,"gape":.035,"eye":Vector3(.064,.486,.478),"fang":.73,"paws":PAWS,"legs":[]}
const PAINTED_FORM={"size":.44,"centre":Vector3(.0,.475,.0),"neck":Vector3(.0,.6,.33),"chin":Vector3(.0,.606,.5),
	"rump":Vector3(.0,.54,-.455),"swish":Vector3(.0,.32,-.58),"bite":Vector3(.02,.598,.555),
	"tip":Vector3(.0,.1,-.63),"ear":Vector3(.08,.745,.42),"breath":Vector3(.0,.61,.605),"pad":.05,
	"drop":.335,"crouch":.036,"reach":1.36,"wag":1.45,"flat":.72,"gape":.0,"eye":Vector3(.042,.692,.52),"fang":.64,
	"paws":[Vector3(-.105,.0,.247),Vector3(.105,.0,.247),Vector3(-.098,.0,-.362),Vector3(.098,.0,-.362)],
	"legs":[
		[Vector3(-.085,.53,.27),Vector3(-.1,.36,.2),Vector3(-.103,.105,.243),Vector3(-.108,.05,.252)],
		[Vector3(.085,.53,.265),Vector3(.1,.36,.195),Vector3(.103,.105,.235),Vector3(.11,.05,.243)],
		[Vector3(-.075,.54,-.34),Vector3(-.085,.37,-.285),Vector3(-.088,.195,-.385),Vector3(-.104,.05,-.352)],
		[Vector3(.075,.54,-.35),Vector3(.082,.37,-.295),Vector3(.076,.2,-.425),Vector3(.092,.05,-.42)]]}
# Three ways to bite, so that a pack never moves as one. Seconds from the start
# of the attack; the simulation closes the teeth at HIT. low: how deep it
# crouches. rear: nose up, front paws off the ground. swing, roll: it cuts in
# from the side with a turned head. shake: the head thrashes with the teeth
# shut. rip: it drags the head down and back. free: when it lets go. nose: how
# much farther its teeth come than form.fang. part: where it bites, see
# combat.bite_mark. pull: how far it drags the victim along.
const HIT=.325
const MOVES=[
	{"low":.115,"rear":.0,"swing":.0,"roll":.0,"dip":.2,"shake":.30,"rip":.12,"free":.80,"nose":.15,"part":0,"pull":.40},
	{"low":.07,"rear":.38,"swing":.0,"roll":.0,"dip":-.06,"shake":.10,"rip":.42,"free":.72,"nose":.08,"part":1,"pull":.46},
	{"low":.09,"rear":.07,"swing":.5,"roll":.62,"dip":.06,"shake":.0,"rip":.2,"free":.62,"nose":.14,"part":2,"pull":.44}]
const WAG=4.5        # shakes a second, for the wolf and for the one it holds
const HEAD=Vector3(.0,.67,.4) # the middle of the skull
const HOLD=.62        # where the clock of a bite stands still while it eats
const LETGO=.42      # seconds from letting go to standing as before
const THROAT=.4      # seconds from lifting the head to the first note of a howl
const NAMES=["Spine","Shoulders","Head","Jaw","EarL","EarR","Brush","Tail"]
var g
var w
var parent
var hide
var material
var skin
var animals={}
var traces
var stamps=0
var snow=.0
var base=Transform3D.IDENTITY
var rest=[]
var form=CODED
var order=[]
var lengths=[]
var rig
var head_pose=Transform3D.IDENTITY
var sole=Vector3.ZERO # where the last leg solved put its paw, and how high
var lifted=.0
var since=.0          # seconds since the picture before

# Smooth closed cross sections. Rows specify the centre, two radii and
# the attachment; a second joint and blend weight are optional. The
# throat, shoulders, ridge, mask and socks use different paint layouts.
var vertices=PackedVector3Array()
var normals=PackedVector3Array()
var paint=PackedColorArray()
var flow=PackedVector2Array()
var fibre=PackedVector2Array()
var bones=PackedInt32Array()
var weights=PackedFloat32Array()
var indices=PackedInt32Array()
const INK=Color(.023,.018,.016)
const ASH=Color(.082,.078,.073)
const BACK=Color(.134,.131,.127)
const SABLE=Color(.264,.209,.154)
const FLINT=Color(.34,.308,.264)
const SAND=Color(.546,.435,.307)
const IVORY=Color(.741,.652,.483)
const PALE=Color(.814,.758,.632)
const GULLET=Color(.099,.032,.029)
const LINING=Color(.379,.152,.092)
const AMBER=Color(.98,.489,.071)

func _init(game):
	g=game
	w=g.world
	parent=Node3D.new()
	parent.name="Woodland"
	g.board.add_child(parent)

func warm():
	if !hide:_prepare()

func node(id):
	return animals[id].root if animals.has(id) else null

func dispose():
	animals.clear()
	if is_instance_valid(parent):parent.queue_free()
	parent=null
	g=null
	w=null

func _colour(part,p,v):
	if typeof(part)==TYPE_COLOR:return part
	var side=absf(p.x)
	if part=="mantle":
		var belly=smoothstep(-.93,-.33,v)
		var ridge=smoothstep(.03,.81,v+.14*sin(p.z*17.+3.))
		var collar=smoothstep(.045,.23,p.z)*(1.-smoothstep(-.19,.51,v))
		var shade=IVORY.lerp(FLINT,belly).lerp(BACK,ridge)
		return shade.lerp(PALE,.84*collar).lerp(ASH,.43*smoothstep(.62,.95,v))
	if part=="mask":
		var band=smoothstep(.013,.072,side)
		var muzzle=smoothstep(.431,.515,p.z)
		var beard=1.-smoothstep(-.63,.02,v)
		var pale=FLINT.lerp(PALE,beard).lerp(SAND,.44*muzzle)
		var blaze=(1.-band)*smoothstep(.415,.51,p.z)
		return pale.lerp(BACK,smoothstep(.05,.81,v)*(.9-.67*blaze))
	if part=="stocking":
		return SAND.lerp(FLINT,smoothstep(.13,.29,p.y)).lerp(IVORY,.67*(1.-smoothstep(.048,.118,p.y)))
	if part=="tail":
		var brush=SAND.lerp(BACK,smoothstep(-.84,.85,v))
		return brush.lerp(ASH,smoothstep(.503,.624,-p.z))
	return part

func _vertex(pos,normal,colour,uv,fur,row):
	vertices.append(pos)
	normals.append(normal)
	paint.append(colour)
	flow.append(uv)
	fibre.append(Vector2(fur,.0))
	bones.append(row[5])
	bones.append(row[6] if row.size()>6 else 0)
	bones.append(0)
	bones.append(0)
	var ratio=row[7] if row.size()>7 else .0
	weights.append(1.-ratio)
	weights.append(ratio)
	weights.append(.0)
	weights.append(.0)

func _section(rows,part,n=10,vertical=false,fur=1.):
	var at=vertices.size()
	var width=n+1
	var centres=[]
	var left=Vector3.RIGHT
	var top=Vector3.BACK if vertical else Vector3.UP
	var span=.0
	for r in rows:
		centres.append(Vector3(r[0],r[1],r[2]))
		span+=r[3]+r[4]
	span*=PI/rows.size()
	var length=.0
	for i in rows.size():
		var r=rows[i]
		var lo=maxi(0,i-1)
		var hi=mini(rows.size()-1,i+1)
		if i:length+=centres[i].distance_to(centres[i-1])
		for j in width:
			var u=float(j)/n
			var x=sin(TAU*u)
			var y=-cos(TAU*u)
			var p=centres[i]+left*(r[3]*x)+top*(r[4]*y)
			var tangent=left*(-y*r[3])+top*(x*r[4])
			var along=centres[hi]-centres[lo]+left*((rows[hi][3]-rows[lo][3])*x)+top*((rows[hi][4]-rows[lo][4])*y)
			var normal=tangent.cross(along).normalized()
			var c=_colour(part,p,y)
			_vertex(p,normal,c,Vector2(u*span,length),fur,r)
			if i>0 and j>0:
				var a=at+(i-1)*width+j-1
				indices.append_array(PackedInt32Array([a,a+width,a+1,a+1,a+width,a+width+1]))
	# Face the caps away from the tube. No coincident open rims inside
	# the jaw or wrists as they flex, including during the final roll.
	for i in [0,rows.size()-1]:
		var apex=vertices.size()
		var normal=top.cross(left) if i==0 else left.cross(top)
		_vertex(centres[i],normal,_colour(part,centres[i],.0),Vector2(.5*span,.0 if i==0 else length),fur,rows[i])
		for j in n:
			var v=at+i*width+j
			if i==0:indices.append_array(PackedInt32Array([apex,v,v+1]))
			else:indices.append_array(PackedInt32Array([apex,v+1,v]))

func _coat():
	# Rising shoulder ruff, deep ribs and a tucked waist before the hip.
	_section([
		[0,.356,-.337,.017,.041,HIPS],
		[0,.339,-.302,.083,.101,HIPS],
		[0,.342,-.233,.112,.131,HIPS],
		[0,.353,-.153,.103,.119,HIPS,CHEST,.09],
		[0,.359,-.083,.092,.102,HIPS,CHEST,.22],
		[0,.356,-.012,.104,.121,HIPS,CHEST,.44],
		[0,.350,.068,.134,.15,HIPS,CHEST,.71],
		[0,.352,.149,.143,.161,CHEST],
		[0,.366,.216,.135,.153,CHEST],
		[0,.393,.264,.117,.144,CHEST,SKULL,.15],
		[0,.422,.318,.106,.112,CHEST,SKULL,.53],
		[0,.434,.355,.079,.08,CHEST,SKULL,.78],
		[0,.448,.399,.028,.049,SKULL]],"mantle",18)
	# Cheeks widen under the eyes then taper into a long square muzzle.
	_section([
		[0,.46,.248,.057,.063,CHEST,SKULL,.44],
		[0,.473,.315,.103,.112,SKULL],
		[0,.461,.366,.122,.119,SKULL],
		[0,.45,.403,.108,.103,SKULL],
		[0,.453,.441,.088,.074,SKULL],
		[0,.438,.474,.068,.048,SKULL],
		[0,.428,.52,.057,.033,SKULL],
		[0,.423,.577,.046,.026,SKULL],
		[0,.423,.599,.037,.021,SKULL]],"mask",16)
	# Lip, gum line, chin and separate opening jaw.
	_section([[0,.395,.405,.06,.021,JAW],[0,.375,.457,.063,.029,JAW],[0,.379,.533,.048,.02,JAW],[0,.38,.558,.043,.018,JAW],[0,.383,.584,.034,.013,JAW]],IVORY,12)
	_section([[0,.407,.411,.077,.019,SKULL],[0,.397,.475,.065,.012,SKULL],[0,.395,.547,.051,.007,SKULL],[0,.401,.591,.039,.005,SKULL]],INK,12,false,.0)
	_section([[0,.397,.427,.068,.017,JAW],[0,.392,.489,.055,.009,JAW],[0,.392,.562,.041,.006,JAW],[0,.392,.587,.027,.004,JAW]],GULLET,10,false,.0)
	_section([[0,.399,.437,.025,.008,JAW],[0,.401,.508,.038,.007,JAW],[0,.4,.551,.015,.006,JAW]],Color(.418,.095,.086),8,false,.0)
	_section([[0,.434,.566,.028,.014,SKULL],[0,.43,.587,.049,.025,SKULL],[0,.43,.606,.043,.023,SKULL],[0,.435,.612,.027,.014,SKULL]],INK,12,false,.0)
	for side in [-1,1]:
		_face(side)
	# Heavy brush hangs low at rest, never the tight curl of a dog.
	_section([
		[0,.129,-.697,.002,.006,TIP],
		[0,.138,-.664,.032,.039,TIP],
		[0,.157,-.618,.048,.069,TIP],
		[0,.189,-.558,.062,.083,TIP,BRUSH,.15],
		[0,.241,-.49,.065,.088,BRUSH,TIP,.5],
		[0,.301,-.427,.057,.079,BRUSH,TIP,.13],
		[0,.362,-.359,.051,.073,BRUSH],
		[0,.383,-.312,.044,.052,BRUSH,HIPS,.56],
		[0,.38,-.264,.023,.032,HIPS]],"tail",12)
	for i in 4:_leg(i)

func _face(s):
	var ear=4 if s<0 else 5
	# Broad dark ear rims and a recessed warm inner plane.
	_section([
		[.107*s,.705,.302,.003,.004,ear],
		[.1*s,.678,.31,.019,.018,ear],
		[.089*s,.626,.319,.035,.034,ear],
		[.08*s,.567,.329,.046,.048,ear],
		[.074*s,.515,.341,.05,.046,SKULL,ear,.22]],BACK,10,true)
	_section([
		[.101*s,.675,.328,.002,.003,ear],
		[.091*s,.627,.351,.019,.007,ear],
		[.081*s,.579,.374,.03,.008,ear],
		[.081*s,.55,.375,.017,.005,ear,SKULL,.45]],LINING,8,true)
	_section([[.08*s,.598,.369,.008,.005,ear],[.073*s,.568,.384,.023,.009,ear],[.072*s,.542,.39,.032,.006,ear,SKULL,.7]],SAND,7,true)
	# Tilted orbital stripe, gold iris, pupil, brow and point of reflected sky.
	_section([[.082*s,.495,.4,.037,.026,SKULL],[.067*s,.49,.431,.031,.023,SKULL],[.057*s,.482,.455,.024,.016,SKULL],[.046*s,.479,.469,.015,.008,SKULL]],ASH,10)
	_section([[.082*s,.503,.407,.025,.014,SKULL],[.068*s,.505,.435,.023,.01,SKULL],[.046*s,.501,.456,.013,.006,SKULL]],FLINT,8)
	_section([[.075*s,.483,.425,.026,.017,SKULL],[.064*s,.485,.451,.023,.014,SKULL],[.055*s,.482,.466,.013,.008,SKULL]],INK,10,false,.0)
	_section([[.071*s,.485,.447,.016,.011,SKULL],[.064*s,.486,.462,.013,.011,SKULL],[.059*s,.486,.467,.009,.008,SKULL]],AMBER,10,false,-1.)
	_section([[.069*s,.486,.461,.009,.008,SKULL],[.064*s,.486,.469,.007,.008,SKULL],[.061*s,.486,.47,.004,.006,SKULL]],INK,8,false,.0)
	_section([[.066*s,.49,.467,.004,.004,SKULL],[.066*s,.49,.471,.003,.003,SKULL]],PALE,6,false,-1.)
	_section([[.029*s,.432,.605,.011,.008,SKULL],[.028*s,.431,.614,.007,.006,SKULL]],Color(.003,.003,.004),8,false,.0)
	_section([[.039*s,.398,.563,.007,.008,SKULL],[.039*s,.39,.563,.007,.008,SKULL],[.039*s,.37,.559,.001,.001,SKULL]],PALE,7,true,.0)
	# Swept guard hairs at the cheek and two staggered shoulder layers.
	_section([[.142*s,.399,.287,.003,.006,SKULL],[.118*s,.423,.334,.026,.049,SKULL],[.095*s,.441,.387,.036,.055,SKULL],[.075*s,.436,.433,.026,.021,SKULL],[.053*s,.432,.467,.01,.01,SKULL]],IVORY,9)
	_section([[.147*s,.44,.274,.002,.005,SKULL],[.119*s,.466,.321,.023,.035,SKULL],[.098*s,.464,.379,.029,.037,SKULL],[.077*s,.465,.418,.016,.021,SKULL]],FLINT,9)
	_section([[.11*s,.458,.088,.004,.006,CHEST],[.119*s,.454,.126,.015,.028,CHEST],[.116*s,.45,.16,.03,.053,CHEST],[.101*s,.442,.222,.037,.064,CHEST],[.078*s,.468,.282,.024,.046,CHEST,SKULL,.22]],BACK,8)
	_section([[.153*s,.337,.113,.004,.006,CHEST],[.146*s,.35,.139,.014,.026,CHEST],[.135*s,.362,.165,.025,.057,CHEST],[.113*s,.368,.216,.038,.071,CHEST],[.091*s,.382,.272,.025,.048,CHEST]],FLINT,9)

# Rest joints of one leg: hip, knee, ankle, pad.
func _joints(i):
	var front=i<2
	var x=PAWS[i].x
	var z=PAWS[i].z
	var b=8+4*i
	if form.legs:return _bind(b,form.legs[i])
	var a=Vector3(x,.369 if front else .362,z)
	var k=Vector3(x,.224,.151) if front else Vector3(x,.243,-.101)
	var h=Vector3(x,.079,.226) if front else Vector3(x,.149,-.269)
	var f=Vector3(x,.058,z)
	_bind(b,[a,k,h,f])

func _bind(b,limb):
	rest.append(limb)
	for j in 3:
		var direction=limb[j+1]-limb[j]
		var local=Transform3D(_axis(direction),limb[j])
		skin.set_bind_pose(b+j,local.affine_inverse())
		lengths[b+j]=direction.length()

func _leg(i):
	var front=i<2
	var x=PAWS[i].x
	var z=PAWS[i].z
	var b=8+4*i
	var root=CHEST if front else HIPS
	if front:
		_section([
			[x*.9,.476,.201,.031,.051,root],
			[x,.396,.211,.06,.086,root,b,.2],
			[x,.315,.205,.064,.08,b,root,.4],
			[x,.266,.17,.052,.059,b],
			[x,.222,.156,.037,.044,b,b+1,.49],
			[x,.181,.18,.029,.037,b+1],
			[x,.126,.205,.026,.026,b+1],
			[x,.082,.223,.026,.028,b+1,b+2,.5],
			[x,.058,z,.025,.029,b+2,b+3,.41],
			[x,.029,z,.025,.027,b+3]],"stocking",11,true)
	else:
		_section([
			[x*.91,.441,-.247,.037,.058,root],
			[x,.373,-.223,.051,.089,root,b,.31],
			[x,.308,-.199,.062,.109,b,root,.25],
			[x,.268,-.165,.058,.096,b],
			[x,.24,-.144,.049,.075,b,b+1,.36],
			[x,.22,-.156,.044,.068,b,b+1,.71],
			[x,.196,-.19,.038,.06,b+1],
			[x,.174,-.234,.032,.055,b+1],
			[x,.156,-.259,.029,.041,b+1,b+2,.21],
			[x,.143,-.265,.027,.029,b+1,b+2,.68],
			[x,.108,-.244,.023,.027,b+2],
			[x,.056,z,.027,.028,b+2,b+3,.43],
			[x,.029,z,.028,.028,b+3]],"stocking",11,true)
	_section([[x,.032,z-.034,.015,.021,b+3],[x,.035,z-.009,.03,.032,b+3],[x,.025,z+.026,.036,.025,b+3],[x,.024,z+.062,.024,.02,b+3]],SAND,9)
	for t in [-1,0,1]:
		var toe=x+.021*t
		_section([[toe,.023,z+.032,.014,.017,b+3],[toe,.021,z+.057,.016,.021,b+3],[toe,.018,z+.079-.007*abs(t),.01,.013,b+3]],IVORY,7)

func _prepare():
	var ready=_model()
	skin=Skin.new()
	for i in 24:
		skin.add_bind(i,Transform3D.IDENTITY)
		lengths.append(.0)
	for i in 4:_joints(i)
	if !ready:_knit()
	elif order!=range(24):
		var own=skin
		skin=Skin.new()
		for bone in order:skin.add_bind(bone,own.get_bind_pose(bone))
	_wisps()

# The painted wolf keeps its own build: its joints are in PAINTED_FORM and
# its bones are named like _bone(). Only their order in the file may
# differ, so the binds follow the names.
func _model():
	if !ResourceLoader.exists("res://models/wolf.glb"):return false
	var scene=g.asset("wolf")
	var found=scene.find_children("*","MeshInstance3D",true,false)
	var pelt=found[0] if found.size()==1 else null
	var paint0=pelt.mesh.surface_get_material(0) if pelt else null
	order=[]
	if pelt and pelt.skin and paint0:
		var names=range(24).map(_bone)
		for i in pelt.skin.get_bind_count():order.append(names.find(String(pelt.skin.get_bind_name(i))))
	if order.is_empty() or -1 in order:
		push_warning("wolf.glb is not rigged, the code wolf stays")
		scene.free()
		return false
	hide=pelt.mesh
	# The mesh stays loaded between matches: from the second one on it
	# already wears this material.
	material=paint0 as ShaderMaterial
	if !material:
		material=ShaderMaterial.new()
		material.shader=PAINTED
		material.set_shader_parameter("pelt",paint0.albedo_texture)
		hide.surface_set_material(0,material)
	form=PAINTED_FORM
	scene.free()
	return true

func _knit():
	_coat()
	var data=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=vertices
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_TEX_UV]=flow
	data[Mesh.ARRAY_TEX_UV2]=fibre
	data[Mesh.ARRAY_COLOR]=paint
	data[Mesh.ARRAY_BONES]=bones
	data[Mesh.ARRAY_WEIGHTS]=weights
	data[Mesh.ARRAY_INDEX]=indices
	hide=ArrayMesh.new()
	hide.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	material=ShaderMaterial.new()
	material.shader=HIDE
	hide.surface_set_material(0,material)
	vertices.clear()
	normals.clear()
	paint.clear()
	flow.clear()
	fibre.clear()
	bones.clear()
	weights.clear()
	indices.clear()

func _wisps():
	# Four paw contacts, one chest shadow, two breath wisps and two eyes per wolf.
	var plane=PlaneMesh.new()
	plane.size=Vector2.ONE
	plane.subdivide_depth=4
	plane.subdivide_width=4
	var vapour=ShaderMaterial.new()
	vapour.shader=TRACE
	vapour.set_shader_parameter("field",w.tex)
	plane.material=vapour
	traces=MultiMeshInstance3D.new()
	traces.name="BreathAndTracks"
	var batch=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=plane
	batch.instance_count=MAX_PACK*MARKS
	batch.visible_instance_count=0
	traces.multimesh=batch
	traces.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	traces.extra_cull_margin=.46
	parent.add_child(traces)

func _bone(j):
	return NAMES[j] if j<8 else ["Thigh","Shin","Hock","Foot"][(j-8)%4]+str(floori((j-8)/4.))

func _make(animal):
	var root=Node3D.new()
	root.name="GreyWolf"+str(animal.id)
	parent.add_child(root)
	var skeleton=Skeleton3D.new()
	skeleton.name="Rig"
	root.add_child(skeleton)
	for j in 24:
		skeleton.add_bone(_bone(j))
	var mesh=MeshInstance3D.new()
	mesh.name="Pelt"
	mesh.mesh=hide
	mesh.skin=skin
	mesh.skeleton=NodePath("..")
	mesh.custom_aabb=AABB(Vector3(-1.1,-.6,-1.3),Vector3(2.2,2.2,3.2))
	mesh.set_instance_shader_parameter("coat",HUE[posmod(animal.id+animal.slot*2,4)])
	skeleton.add_child(mesh)
	var result={"root":root,"rig":skeleton,"mesh":mesh,"elapsed":-1.,"speed":.0,"alert":.0,
		"strike":-1.,"force":1.,"move":posmod(animal.id,MOVES.size()),"bites":animal.id,"prey":0,"mark":null,"free":.6,"held":false,"yaw":animal.yaw,"turn":.0,"twist":.0,"side":.0,"swing":.0,"menace":.0,
		"stood":[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO],"pressed":[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO],
		"cycle":.0,"gait":.0,"slide":.0,"song":-1.,"span":.0,"sung":false,"story":false,"howl":.0,"shown":1.,"joint":-1,"stoop":.0,"eats":.0}
	animals[animal.id]=result
	return result

# Rigs in the pack share immutable bind poses. A bone's +Y spans an
# anatomical segment; the remaining two axes stay stable straight down.
func _axis(d):
	var along=d.normalized() if d.length_squared()>.000001 else Vector3.DOWN
	var side=Vector3.RIGHT.cross(along)
	if side.length_squared()<.0001:side=Vector3.BACK.cross(along)
	side=side.normalized()
	return Basis(along.cross(side),along,side)

func _span(index,a,b):
	var d=b-a
	var basis=_axis(d)
	basis.y*=maxf(.003,d.length())/lengths[index]
	rig.set_bone_pose(index,Transform3D(basis,a))

func _swing(pivot,angles,translation=Vector3.ZERO):
	var r=Basis.from_euler(angles)
	return Transform3D(r,pivot+translation-r*pivot)

# Lets a limp part sink about its joint until `point` lies this high.
func _drop(part,joint,point,high,much):
	var at=part*joint
	var tip=part*point
	var arm=tip-at
	var flat=Vector2(arm.x,arm.z).length()
	var l=arm.length()
	if flat<.02:return part
	var goal=_ground(tip.x,tip.z)+high
	var now=asin(clampf(arm.y/l,-1.,1.))
	var turn=(asin(clampf((goal-at.y)/l,-1.,1.))-now)*much
	var r=Basis(Vector3(-arm.z,.0,arm.x)/flat,turn)
	return Transform3D(r,at-r*at)*part

func _ground(x,z):
	# Walkability is bilinear. Visible triangles share the other diagonal,
	# so sample the actual facet under each toe and allow for globe curvature.
	var q=w.coords(base*Vector3(x,.0,z))*2.
	var a=floori(q.x)
	var b=floori(q.y)
	var dx=q.x-a
	var dy=q.y-b
	var h10=w.raw(a+1,b)
	var h01=w.raw(a,b+1)
	var h
	var slope
	if dx+dy<1.:
		var h00=w.raw(a,b)
		h=h00+(h10-h00)*dx+(h01-h00)*dy
		slope=Vector2(h10-h00,h01-h00).length()*2.
	else:
		var h11=w.raw(a+1,b+1)
		h=h11+(h01-h11)*(1.-dx)+(h10-h11)*(1.-dy)
		slope=Vector2(h11-h01,h11-h10).length()*2.
	var blanket=snow*.033*smoothstep(.04,.55,h)*(1.-smoothstep(.2,.82,slope))
	if snow>.02 and h>.05 and g.climate.lay:
		var lies:Vector2=g.climate.lay.depth(q*.5)
		blanket=blanket*lies.x+snow*(1.-smoothstep(.5,1.,slope))*lies.y
	var r=w.R+maxf(.0,h)+blanket
	return (sqrt(r*r-(x*x+z*z)*form.size*form.size)-base.origin.length()-.001)/form.size

func _stamp(t,size,alpha,type,phase=.0):
	if alpha<.003 or stamps>=MAX_PACK*MARKS:return
	var batch=traces.multimesh
	batch.set_instance_transform(stamps,t.scaled_local(Vector3(size.x,1.,size.y)))
	batch.set_instance_custom_data(stamps,Color(alpha,type,phase,snow))
	stamps+=1

# One pace over the ground for a whole round of the legs: a walk, or a gallop
# with a moment in the air.
func _pace(run):return lerpf(.812,1.42,run)*form.size

func _bump(a,b,t):return sin(PI*clampf((t-a)/(b-a),.0,1.))

# leap: how far the lunge carries the feet with it, strike: its clock, free: when
# the teeth let go, rear: front paws off the ground, kick: the last twitch.
# turning: how much it steps round on the spot, twist: radians for a whole round
# of the legs.
func _stance(i,cycle,moving,run,fall,side,act,ground):
	var front=i<2
	var out=-1. if i%2==0 else 1.
	var phase=fposmod(cycle+((.0 if i%2==0 else lerpf(.5,.86,run)) if front else (lerpf(.742,.42,run) if i%2==0 else lerpf(.242,.30,run))),1.)
	var contact=lerpf(.46,.29,run)
	var step=clampf((phase-contact)/(1.-contact),.0,1.)
	var air=sin(PI*step)
	# In stance, every centre metre cancels exactly one metre of toe
	# travel. The return arc uses a separate rising and falling stroke.
	var sweep=.5*contact-minf(contact,phase)+contact*smoothstep(.0,1.,step)
	var reach=_pace(run)/form.size*sweep
	var point=form.paws[i]
	var round_x=sweep*act.twist*point.z
	var round_z=-sweep*act.twist*point.x
	point.z+=reach*moving+out*.019*(1.-moving)+round_z
	point.x+=out*(.01+.016*air)*moving+out*.02*act.menace+round_x
	var raise=air*maxf(moving*lerpf(.068,.125,run),.06*act.turning)
	if act.strike>=.0:
		# The hind legs push first and follow, the front paws land with the teeth.
		var t=act.strike+out*.012
		# On the way back the hind legs step first.
		var go=smoothstep(.17,HIT+.01,t) if front else smoothstep(.235,HIT+.07,t)
		var back=smoothstep(act.free+.06,act.free+.30,t) if front else smoothstep(act.free-.02,act.free+.2,t)
		point.z+=act.leap*(1. if front else .86)*go*(1.-back)*act.force
		raise+=((.10 if front else .06)*_bump(.17 if front else .235,HIT+(.02 if front else .07),t)
			+.055*_bump(act.free+(.06 if front else -.02),act.free+(.30 if front else .2),t))*act.force
	# Limp: the legs lie half folded, the upper one off the lower one. Stretched
	# out side by side they would look like legs that stand.
	point.x=lerpf(point.x,side*(.235 if front else .25)*form.reach+out*side*(.05 if front else -.045),fall)
	point.z=lerpf(point.z,(.11 if front else -.13)+out*side*(.12 if front else .1),fall)
	point.z+=act.kick*(.09 if front else -.13)*(.6+.4*out)
	raise*=1.-fall
	point=ground*point
	point.y=_ground(point.x,point.z)
	point+=ground.y*(raise+fall*(.004+.022*maxf(.0,side*out)))
	# Reared up: the front paws are braced against the body of the victim.
	if front and act.brace>.0:
		var hold=Vector3(act.at.x+out*.075,act.at.y-.27+out*.03,act.at.z-.045)
		point=point.lerp(hold,act.brace)
	return point

func _solve(i,body,foot,fall,side,shade,ground,brace,open0):
	var front=i<2
	var out=-1. if i%2==0 else 1.
	var b=8+4*i
	var limb=rest[i]
	var hip=body*limb[0]
	# A dead leg lies as the body does: it turns over with it, and the paw no
	# longer stands on anything but hangs from the ankle.
	var lay=ground*Basis(Vector3.BACK,side*1.452*fall)
	var pad=foot+ground.y*form.pad*(1.-.35*fall)
	var ankle=pad+lay*Vector3(.0,limb[2].y-limb[3].y,limb[2].z-limb[3].z)
	var run=ankle-hip
	var reach=maxf(.007,run.length())
	var a=lengths[b]
	var c=lengths[b+1]
	# Nor does a leg fold up shorter than its two bones allow.
	var least1=absf(a-c)*1.03
	if reach<least1:
		var longer=(run/reach if run.length()>.007 else -ground.y)*(least1-reach)
		ankle+=longer
		pad+=longer
		foot+=longer
		run+=longer
		reach=least1
	# In the leap the front legs reach out. Folded up under the chest the elbow
	# would come out through the coat.
	if front and open0>.0:
		var least=(a+c)*.86
		var ahead0=run.dot(ground.z)
		var rest0=run.length_squared()-ahead0*ahead0
		if reach<least and rest0<least*least:
			var out0=ground.z*((sqrt(least*least-rest0)-ahead0)*open0)
			ankle+=out0
			pad+=out0
			foot+=out0
			run+=out0
			reach=run.length()
	# Bones do not stretch: a paw that cannot reach its place comes along.
	var most=(a+c)*.992
	if reach>most:
		var short=run*(most/reach-1.)
		ankle+=short
		pad+=short
		foot+=short
		run+=short
		reach=most
	var part=clampf((a*a+reach*reach-c*c)/(2.*reach),-a,a)
	var height=sqrt(maxf(.00012,a*a-part*part))
	var bend=run.cross(lay.x).normalized()
	var knee=hip+run*(part/reach)+bend*height*(-1. if front else 1.)
	_span(b,hip,knee)
	_span(b+1,knee,ankle)
	_span(b+2,ankle,pad)
	# Tilt pads to the local facet, but allow a lifted paw to curl.
	var ahead=foot+ground.z*.074
	var lift=maxf(.0,foot.y-_ground(foot.x,foot.z))
	var forward=clampf((ahead.y-_ground(ahead.x,ahead.z)-lift)/.074+lift*ground.y.y*2.7,-.48,.65)
	var rot=lay*Basis.from_euler(Vector3(lerpf(lerpf(forward,-.95,brace if front else .0),.75,fall),.075*out,.0))
	rig.set_bone_pose(b+3,Transform3D(rot,pad-rot*limb[3]))
	sole=foot
	lifted=lift
	_stamp(base*Transform3D(Basis.IDENTITY,foot+Vector3(.0,.0,.019)),Vector2(.14,.205),shade*(1.-smoothstep(.0,.09,lift))*.46,.0)

# Every paw that comes to stand presses its own place into the snow: walking,
# running, turning on the spot and landing after a jump.
func _print(actor,i,ground):
	var at:Vector3=base*(sole+ground.z*.019)
	var before:Vector3=actor.stood[i]
	actor.stood[i]=at
	if lifted>.02 or since<=.0 or at.distance_to(before)>.3*since or at.distance_to(actor.pressed[i])<.045:return
	actor.pressed[i]=at
	var p:Vector2=w.coords(at)
	if w.altitude(p)<.28:return
	var ahead:Vector3=base.basis*ground.z
	var flat:Basis=w.frame(p)
	w.press(p,atan2(ahead.dot(flat.z),ahead.dot(flat.x)),w.PAWS)

func _puff(t,seed,shade):
	if snow<.025 or shade<.01:return
	var muzzle=base*(head_pose*form.breath)
	for i in 2:
		var u=fposmod((t+seed)*.72-i*.16,1.)
		if u>.63:continue
		u/=.63
		var point=muzzle+head_pose.basis.z.y*base.basis.y*.12*u+base.basis*Vector3(.03*sin(u*5.+seed),.025+.102*u*u,.05+.156*u)
		var size=(.079+.221*u)*form.size/.54
		var alpha=snow*shade*(.128 if i==0 else .087)*sin(PI*u)
		_stamp(Transform3D(Basis.IDENTITY,point),Vector2(size*1.35,size),alpha,1.,u)

# At night an eye that looks at the camera gives the light back. From the
# side or from behind there is nothing to see.
func _glow(shade):
	var night=smoothstep(.3,.85,g.climate.state.x)*shade
	if night<.02:return
	var eye=g.cam.global_position
	var turn=(base.basis*head_pose.basis).orthonormalized()
	for s in [-1.,1.]:
		var at=base*(head_pose*(form.eye*Vector3(s,1.,1.)))
		var away=eye-at
		var reach=away.length()
		if reach<.1:continue
		away/=reach
		var facing=smoothstep(.3,.82,(turn*Vector3(s*.42,.08,.9)).normalized().dot(away))
		var size=(.026+.0021*minf(reach,22.))*form.size/.54
		_stamp(Transform3D(Basis.IDENTITY,at+away*.026),Vector2(size,size),night*facing*.68,2.)

func _ease(actor,a,dt):
	# A final bite may remove its own target. Let the jaw follow through.
	# Smooth changes in gait by simulation time, never from camera range.
	var span=a.elapsed-actor.elapsed
	var guard=dt<=.0 or actor.elapsed<.0 or span<.0 or span>.25
	var ear=1. if a.mode=="alert" else .0
	actor.alert=ear if guard else move_toward(actor.alert,ear,span*6.)
	if a.hp<=.0:
		if a.death<=.03 and actor.speed>.3:actor.slide=actor.speed*.16
	else:actor.slide=.0
	actor.speed=a.speed if guard else move_toward(actor.speed,a.speed,span*7.9)
	var run=smoothstep(.8,1.57,actor.speed)
	var round0=.0
	if guard:
		actor.cycle=a.gait/_pace(run)
		actor.turn=.0
		actor.twist=.0
	else:
		# Backwards when it drags somebody.
		actor.cycle+=(a.gait-actor.gait)/_pace(run)
		# It turns on the spot in steps, one round of the legs for every 50 degrees.
		round0=angle_difference(actor.yaw,a.yaw)
		var pace=round0/span if span>.0 else .0
		var want=smoothstep(.35,1.6,absf(pace))*(1.-smoothstep(.2,.8,actor.speed)) if a.hp>.0 and a.attack<.0 else .0
		if span>.0:
			actor.turn=move_toward(actor.turn,want,span*7.)
			actor.twist=move_toward(actor.twist,signf(pace)*.88*actor.turn,span*8.)
		actor.cycle+=absf(round0)/.88*(1.-smoothstep(.2,.8,actor.speed))
	actor.yaw=a.yaw
	actor.gait=a.gait
	# Standing before its prey, waiting for the next opening.
	var tense=1. if a.mode=="bite" or a.mode=="chase" and a.speed<.45 else (.55 if a.mode=="alert" else (.35 if a.get("ring",0)>0 else .0))
	actor.menace=tense if guard else move_toward(actor.menace,tense,span*4.)
	var clock=a.attack*.5 if a.attack>=.0 else -1.
	var meal=a.get("meal",0) if a.mode=="feed" and a.hp>.0 else 0
	actor.eats=(1. if meal else .0) if guard else move_toward(actor.eats,1. if meal and actor.strike>=HOLD else .0,span*3.)
	if !meal and actor.free>90.:
		# Up again: it opens its jaws and lifts its head.
		actor.free=maxf(HIT,actor.strike)
	if guard:
		actor.strike=HOLD if meal else clock
		actor.force=1.
		if meal:
			actor.free=99.
			actor.prey=meal
			actor.move=0
	elif meal and (actor.strike<.0 or actor.prey==meal):
		if actor.strike<.0:
			actor.bites+=1
			actor.move=0
			actor.strike=.0
			actor.mark=null
			actor.joint=-1
			actor.prey=meal
		actor.held=false
		actor.force=1.
		actor.free=99.
		actor.strike=minf(maxf(HOLD,actor.strike),actor.strike+span)
	elif clock>=.0:
		if actor.strike<.0 or actor.strike>clock+.06 or actor.force<1.:
			actor.bites+=1
			actor.move=posmod(actor.bites,MOVES.size())
			actor.force=1.
			actor.mark=null
			actor.joint=-1
			actor.held=false
			actor.free=MOVES[actor.move].free
			actor.prey=a.target
		actor.strike=clock
	elif actor.strike>=.0:
		# Called off before the teeth closed: the body goes back softly.
		if actor.strike<HIT-.01 or a.hp<=.0:actor.force=move_toward(actor.force,.0,span*7.)
		actor.strike+=span*(1.+1.4*smoothstep(.3,1.2,actor.speed))
		if actor.force<=.0 or actor.strike>=actor.free+LETGO:
			actor.strike=-1.
			actor.force=1.
	if a.hp<=.0 and actor.held:_release(actor)
	_aim(actor,a)
	_sing(actor,a)
	actor.elapsed=a.elapsed

# Where the teeth go: a point on the coat of the victim. Up to the bite it is
# looked for, while the jaws are shut the head goes with it. Only a bite that
# landed holds on, and only as long as there is somebody.
func _aim(actor,a):
	if actor.strike<.0:return
	var m=MOVES[actor.move]
	var u=g.by_id(actor.prey) if actor.prey else null
	# Somebody on the ground: the teeth go to the nearest limb and stay with it.
	if actor.prey and (actor.free>90. or !u or u.hp<=.0 or u.get("ragdoll",false)) and g.bodies.fallen_body(actor.prey):
		var hold=g.bodies.lying(actor.prey,w.spot(a.p+Vector2(sin(a.yaw),cos(a.yaw))*.3,.05),actor.joint)
		if hold!=null:
			if actor.held:_release(actor)
			if actor.free<90.:actor.free=m.free
			actor.joint=hold[0]
			actor.mark=hold[1] if actor.mark==null else actor.mark.lerp(hold[1],1.-exp(-maxf(.0,since)*16.))
			return
	if u and u.hp<=.0:u=null
	if actor.strike>=HIT-.001 and !actor.held and actor.free>=m.free:
		var driver=u.model.get_meta("hit_pose") if u and u.model.has_meta("hit_pose") else null
		if driver and driver.clutch_from>=.0 and g.elapsed-driver.clutch_from<.13:
			actor.held=true
			driver.clutch_end=driver.clutch_from+m.free-HIT
			driver.clutch_pull=m.pull
			driver.clutch_shake=m.shake
			driver.clutch_part=m.part
		else:actor.free=HIT+.09
	if !u or (actor.held and a.p.distance_squared_to(u.p)>1.):
		if actor.strike>HIT:_release(actor)
	elif actor.strike<=HIT or (actor.held and actor.strike<actor.free):
		var mark=g.combat.bite_mark(u,w.spot(a.p,.3),m.part,a.id,actor.held)
		if mark==null:_release(actor)
		else:actor.mark=mark

# The teeth open, and whoever they held is free in the same moment.
func _release(actor):
	actor.free=minf(actor.free,maxf(HIT,actor.strike))
	if !actor.held:return
	actor.held=false
	var u=g.by_id(actor.prey)
	if u and u.model.has_meta("hit_pose"):
		var driver=u.model.get_meta("hit_pose")
		driver.clutch_end=minf(driver.clutch_end,g.elapsed)

# For the sparks of a bite that lands in this tick.
func teeth(id):
	var actor=animals.get(id)
	return actor.mark if actor else null

# Nose up, and the first note when the throat is open. The head stays up for as
# long as the recording lasts, however long that is.
func howl(id,story=false):
	var actor=animals.get(id)
	if !actor or actor.song>=.0:return
	actor.song=actor.elapsed
	actor.span=1.2
	actor.sung=false
	actor.story=story

func _sing(actor,a):
	actor.howl=.0
	if actor.song<.0:return
	var t=a.elapsed-actor.song
	if t<.0 or t>12.:
		actor.song=-1.
		return
	if a.hp<=.0 or a.target or a.hit>.0 or a.mode=="return":
		if actor.sung and actor.span>t:g.mixbus.hush_wolf(a.id)
		actor.span=minf(actor.span,t)
	elif !actor.sung and t>=THROAT:
		actor.sung=true
		if g.mixbus.wolf(a.p,a.id,"call",actor.story):actor.span=THROAT+g.mixbus.howl_heard
	actor.howl=smoothstep(.0,THROAT+.15,t)*(1.-smoothstep(actor.span-.35,actor.span+.3,t))
	if t>actor.span+.5:actor.song=-1.

func _pose(a,actor,shade):
	rig=actor.rig
	var seed=fposmod(float(a.id)*2.399963,TAU)
	var t=a.elapsed
	var cycle=fposmod(actor.cycle+seed,1.)
	var beat=cycle*TAU
	var moving=smoothstep(.02,.76,actor.speed)
	var run=smoothstep(.8,1.57,actor.speed)
	var side=actor.side if actor.side!=.0 else (-1. if a.id%2 else 1.)
	# Death, in the order of the weight: the blow, the front legs, the hind
	# legs, over on the flank faster and faster, a short rebound, the head last.
	var dead=a.death
	var jolt=_bump(.0,.24,dead) if dead>=.0 else .0
	var kneel=smoothstep(.04,.3,dead)
	var sag=smoothstep(.12,.42,dead)
	var over=pow(clampf((dead-.1)/.5,.0,1.),1.75)
	var nod=pow(clampf((dead-.3)/.45,.0,1.),2.)
	var after=maxf(.0,dead-.6)
	var settle=exp(-9.*after)*absf(sin(15.*after)) if after>.0 else .0
	var late=maxf(.0,dead-.75)
	var bounce=exp(-11.*late)*absf(sin(17.*late)) if late>.0 else .0
	var fall=over
	var alive=1.-smoothstep(.0,.3,dead)
	var gasp=_bump(1.05,1.75,dead) if dead>=.0 else .0
	var kick=exp(-2.6*maxf(.0,dead-.8))*sin(19.*(dead-.8))*.55 if dead>.8 else .0
	var breathe=sin(t*3.085+seed)*alive
	var hit=clampf(a.hit,.0,1.)
	var flinch=smoothstep(.0,.37,hit)*(1.-smoothstep(.69,1.,hit))*alive
	var menace=actor.menace*alive
	var howl=actor.howl*alive
	# The attack.
	var m=MOVES[actor.move]
	var free=actor.free
	var s=actor.strike
	var on=s>=.0
	var force=actor.force*alive if on else .0
	var turn=side if actor.bites%2 else -side
	var coil=smoothstep(.0,.13,s)*(1.-smoothstep(.2,HIT-.01,s))*force
	var drive=(pow(clampf((s-.17)/(HIT-.17),.0,1.),1.7)*(1.-smoothstep(free,free+.27,s)))*force
	# The teeth close on the near side of the one it bites.
	var to=base.affine_inverse()*actor.mark if on and actor.mark!=null else null
	# Over somebody who lies there: head down, elbows bent.
	actor.stoop=move_toward(actor.stoop,1.-smoothstep(.30,.52,to.y-_ground(to.x,to.z)) if to!=null else .0,maxf(since,.0)*6.)
	var stoop=actor.stoop*smoothstep(.04,HIT-.03,s)*(1.-smoothstep(free,free+.32,s))*force
	var eats=actor.eats*alive*force
	var tear=eats*pow(maxf(.0,sin(t*2.3+seed)),5.)
	var rear=(1.-actor.stoop)*m.rear*smoothstep(.16,HIT-.02,s)*(1.-smoothstep(HIT+.06,free,s))*force
	var grip=smoothstep(HIT,HIT+.14,s)*(1.-smoothstep(free-.06,free+.06,s))*force
	var shake=m.shake*sin(TAU*WAG*(s-HIT if free<90. else t))*grip*(1. if free<90. else .75*tear)
	var rip=m.rip*smoothstep(HIT+.05,free-.06,s)*(1.-smoothstep(free+.02,free+.3,s))*force+.16*tear
	var cut=(smoothstep(.04,.2,s)-1.55*smoothstep(.2,HIT+.03,s)+.55*smoothstep(HIT+.1,free+.2,s))*force
	var jaws=(.72*smoothstep(.07,.25,s)*(1.-smoothstep(HIT-.045,HIT+.003,s))
		+.24*smoothstep(free-.02,free+.07,s)*(1.-smoothstep(free+.16,free+.36,s)))*force
	var leap=clampf((to.z if to!=null else 1.07)-form.fang-m.nose,-.12,.72)
	var alert=actor.alert
	var glance=sin(t*1.139+seed)*(.115+alert*.11)*(1.-moving)*(1.-menace*.8)*(1.-howl)*(1.-force)*alive
	# The body lies on the plane between its own four paws, so a wolf across
	# the lip of a slope leans with it and does not hang two legs in the air.
	var ahead=form.paws[0].z
	var behind=form.paws[2].z
	var left=_ground(-.114,ahead)
	var right=_ground(.114,ahead)
	var rear_l=_ground(-.114,behind)
	var rear_r=_ground(.114,behind)
	var rise=clampf((left+right-rear_l-rear_r)*.5/(ahead-behind),-.78,.78)
	var bank=clampf((right+rear_r-left-rear_l)/.456,-.72,.72)
	var ground=Basis(Quaternion(Vector3.UP,Vector3(-bank,1.,-rise).normalized()))
	var platform=maxf((left+right+rear_l+rear_r)*.25-rise*(ahead+behind)*.5,_ground(.0,.0)-.035)
	var roll=side*(1.53*over-.12*settle-.16*jolt)+sin(beat)*.037*moving*(1.-run)*alive+m.roll*.3*turn*cut
	var bob=alive*moving*(.013+.017*run)*sin(2.*beat-1.6)
	# A gallop rocks: down on the front paws, then up from the hind ones.
	var rock=run*moving*alive
	var pitch=.023*moving*(1.-run)*cos(beat)*alive+.085*rock*cos(beat-.45)+.10*coil-rear+.05*menace-.09*howl+.40*(kneel-sag)*(1.-over)-.075*over+.17*stoop
	# Tilt the legs and the torso about the soil together. Rotating only
	# the spine leaves the leading leg hanging away from steep ridges.
	var low=form.drop*(.34*kneel+.16*sag)*(1.-over)+form.drop*over
	var anchor=ground*Vector3(
		.012*sin(beat)*moving*alive+side*(.047*over+.05*jolt)+.014*menace*sin(t*2.3+seed)*(1.-force)+.10*m.swing*turn*cut,
		form.centre.y+bob-form.crouch*moving*alive-.05*stoop-m.low*coil-.03*menace-.028*flinch-low+.02*settle+.40*sin(rear)+.006*gasp,
		leap*drive-.10*coil-.30*(rip-.35*m.rip*grip)-.05*rear+.03*jolt)
	anchor.y+=platform
	var spin=ground*Basis.from_euler(Vector3(pitch,.027*sin(beat)*moving*alive+.45*m.swing*turn*cut+.22*shake,roll))
	var body=Transform3D(spin,anchor-spin*form.centre)
	var chest=body*_swing(form.centre,Vector3(.035*coil-.026*drive-.19*howl+.20*nod+.13*rock*cos(beat-2.3)+.16*kneel*(1.-over)+.30*stoop,.046*flinch*side+.25*shake,.019*breathe),
		Vector3(.0,.006*breathe+.01*bob+.012*gasp,.05*drive-.02*coil-.032*flinch))
	var dip=.128*moving*alive*(1.-drive)-.07*rock*cos(beat-.45)+.093*over-.097*alert*alive*(1.-menace)+.142*flinch
	dip+=.17*menace*(1.-drive)-.10*coil+m.dip*drive+.62*rear+(.3 if m.part==1 else .75)*rip-.98*howl+.72*stoop
	dip+=-.45*jolt+.38*kneel*(1.-nod)-.62*over-.10*bounce
	var head_rot=Vector3(dip+.029*breathe+.02*howl*sin(t*5.1),
		glance-.185*side*flinch+shake+m.swing*turn*cut*.8+.35*side*jolt-.40*side*nod,
		glance*.24+.45*shake+m.roll*turn*drive-side*(1.2*(over-nod)+.10*bounce))
	head_pose=chest*_swing(form.neck,head_rot,Vector3(.0,-.018*coil+.03*howl,.12*drive-.05*coil-.10*rip+.02*menace))
	var muzzle=head_pose*form.bite
	# The whole animal turns about its hind end and shifts until the teeth are on
	# the mark, uphill, downhill or reared up, and stays on it while they hold.
	if to!=null:
		var sure=smoothstep(.16,HIT-.005,s)*(1.-smoothstep(free,free+.22,s))*force
		var hind=body*form.rump
		var arm=muzzle-hind
		var way=to-muzzle
		var far=maxf(.3,Vector2(arm.x,arm.z).length())
		var bend=Basis.from_euler(Vector3(clampf(-way.y/far,-.32,.32)*sure,clampf(way.x/far,-.5,.5)*sure,.0))
		var fix=Transform3D(bend,hind-bend*hind)
		way=to-fix*muzzle
		var most=way.clamp(Vector3(-.34,-.26,-.4),Vector3(.34,.26,.55))
		# Dragged farther than it can reach: it lets go, and never bites the air.
		if actor.held and most.distance_squared_to(way)>.0001:_release(actor)
		way=most*sure
		fix.origin+=way
		body=fix*body
		chest=fix*chest
		head_pose=fix*head_pose
		muzzle=fix*muzzle
		leap+=way.z
		if on and actor.prey:
			var near=.0 if actor.stoop>.2 else smoothstep(.13,.29,s)*(1.-smoothstep(free+.02,free+.34,s))*force
			var u=g.by_id(actor.prey)
			if near>.0 and u and u.hp>.0 and u.model.has_meta("hit_pose"):
				u.model.get_meta("hit_pose").beware(a.id,base*(head_pose*HEAD),base*(head_pose*form.bite),.13*form.size,near)
	rig.set_bone_pose(HIPS,body)
	rig.set_bone_pose(CHEST,chest)
	head_pose.origin.y+=maxf(.0,_ground(muzzle.x,muzzle.z)+.058-muzzle.y)
	rig.set_bone_pose(SKULL,head_pose)
	var opening=form.gape+jaws+(.027*run+.017*breathe)*(1.-drive)+menace*(.085+.025*sin(t*31.))*(1.-coil)*(1.-drive)+over*.13+.17*grip+.11*eats*sin(t*9.+seed)*(1.-tear)+.30*jolt+.10*gasp
	opening=maxf(opening,howl*(.74+.05*sin(t*7.3)))
	rig.set_bone_pose(JAW,head_pose*_swing(form.chin,Vector3(opening,.0,.0)))
	for j in 2:
		var e=-1. if !j else 1.
		var flick=pow(maxf(.0,sin(t*3.82+seed+2.9*j)),14.)*alive*(1.-menace)
		var swivel=.165*run+.48*flinch+.43*over+.143*flick+.42*maxf(menace,maxf(drive,coil))+.38*howl
		rig.set_bone_pose(4+j,head_pose*_swing(form.ear*Vector3(e,1.,1.),Vector3(-swivel,e*.28*flick,-e*(.212*flick+.327*over))))
	var wave=sin(t*2.09+seed)*.173*(1.-.6*menace)+moving*sin(beat-.4)*.114
	var tail_angle=alive*(.089+.387*moving+.234*alert+.092*drive+.16*menace)*form.wag+over*form.flat
	var tail=body*_swing(form.rump,Vector3(tail_angle,wave*alive+.218*over-.5*shake,.0))
	var arc=tail*form.swish
	tail.origin.y+=maxf(.0,_ground(arc.x,arc.z)+.068-arc.y)*(1.-over)
	if over>.0:tail=_drop(tail,form.rump,form.swish,.05,over)
	var end=tail*_swing(form.swish,Vector3(.089*sin(beat)*moving*alive+.082,alive*(.256*sin(t*2.09+seed-.68))+.291*over,.0))
	var tip=end*form.tip
	end.origin.y+=maxf(.0,_ground(tip.x,tip.z)+.047-tip.y)*(1.-over)
	if over>.0:end=_drop(end,form.swish,form.tip,.035,over)
	rig.set_bone_pose(BRUSH,tail)
	rig.set_bone_pose(TIP,end)
	var act={"strike":s if on else -1.,"force":force,"free":free,"leap":leap,"menace":menace,"kick":kick,"turning":actor.turn*alive,"twist":actor.twist*alive,
		"brace":clampf(rear/.3,.0,1.) if m.rear>.2 and to!=null and actor.stoop<.1 else .0,"at":to}
	var opened=smoothstep(.15,.2,s)*(1.-smoothstep(HIT+.02,HIT+.12,s))*force*(1.-act.brace)
	for i in 4:
		var foot=_stance(i,cycle,moving*alive,run,fall,side,act,ground)
		_solve(i,chest if i<2 else body,foot,fall,side,shade,ground,act.brace,opened)
		if snow>.32 and shade>.5 and a.hp>.0:_print(actor,i,ground)
	_stamp(base*Transform3D(Basis.IDENTITY,Vector3(anchor.x,platform,anchor.z)),Vector2(.565+.125*over,1.06),shade*(.32+.14*over),.3)
	# It holds its breath while it jumps and bites, and close to somebody only a
	# little of it shows: the mist would lie over the one it stands before.
	var busy=smoothstep(.0,.1,s)*(1.-smoothstep(free+.2,free+.4,s)) if on else .0
	_puff(t,seed,shade*alive*(1.+.8*howl)*(1.-busy)*(1.-.75*menace))
	_glow(shade*alive)
	actor.mesh.set_instance_shader_parameter("weather",Vector4(snow,flinch,smoothstep(.35,.9,dead),g.climate.state.x))

# It falls with its belly to the one who looks on, for from behind a wolf on its
# flank is a grey log, and swings round while it falls until its back points at
# the eye or away from it: legs below a back that lies across the picture would
# look like legs that run.
const LYING=.6          # radians from the line of sight at most
func _topple(a,actor,at):
	if a.hp>.0:
		actor.side=.0
		actor.swing=.0
		return .0
	if actor.side==.0:
		var here=w.frame(at).rotated(w.up(at),a.yaw)
		var eye=here.inverse()*(g.cam.global_position-w.spot(at))
		var angle=atan2(eye.x,eye.z)
		actor.side=1. if eye.x>.0 else -1.
		var line=.0 if absf(angle)<PI*.5 else PI*actor.side
		actor.swing=clampf(angle-line-clampf(angle-line,-LYING,LYING),-1.1,1.1)
	return actor.swing*smoothstep(.06,.66,a.death)

# A wolf killed in full run is carried on a little by its own weight.
func _place(a,actor):
	if a.hp>.0 or actor.slide<=.0:return a.p
	var p=a.p+Vector2(sin(a.yaw),cos(a.yaw))*actor.slide*(1.-exp(-5.*a.death))
	return p if w.passable(p) and w.altitude(p)>.16 else a.p

func render(wolves,dt):
	if wolves.is_empty() and animals.is_empty():return
	if !hide:_prepare()
	stamps=0
	since=dt*g.settings.speed
	var live={}
	for a in wolves:
		live[a.id]=true
		var actor=animals.get(a.id)
		if !actor:actor=_make(a)
		_ease(actor,a,dt)
		var opacity=clampf(a.fade,.0,1.)
		var root=actor.root
		var at=_place(a,actor)
		base=Transform3D(w.frame(at).rotated(w.up(at),a.yaw+_topple(a,actor,at))*form.size,w.spot(at,-.075*(1.-opacity) if a.hp<=.0 else .0))
		if a.get("toss",0)>0:
			# Thrown: up in a flat arc, once over its own side.
			var up=w.up(at)
			var turn=TAU*(1.-float(a.toss)/g.wildlife.FLIGHT)
			root.transform=Transform3D(base.basis.rotated(base.basis.z.normalized(),turn),base.origin+up*(g.wildlife.lift(a)+.16*sin(turn*.5)))
		else:root.transform=base
		root.visible=opacity>.001
		if !root.visible:continue
		# The coat stays solid while it goes: the shader leaves out more and more
		# points of it, and the body sinks a little into the ground.
		if actor.shown!=opacity:
			actor.shown=opacity
			actor.mesh.set_instance_shader_parameter("solid",opacity)
		snow=g.climate.state.z
		_pose(a,actor,opacity)
	for id in animals.keys():
		if live.has(id):continue
		animals[id].root.queue_free()
		animals.erase(id)
	if traces.multimesh.visible_instance_count!=stamps:traces.multimesh.visible_instance_count=stamps
