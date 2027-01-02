extends RefCounted

# Small fittings share real meshes. Coordinates for worn equipment are
# metres in the rig's space before the unit's world scale is applied.
const WOOD=Color("805037")
const DARK=Color("3d261d")
const LIGHT=Color("bf8651")
const BIND=Color("d5984f")
const LINEN=Color("eac988")
const BONE=Color("f7dea0")
const IRON=Color("546476")
const FLINT=Color("98a3a2")
const JADE=Color("4eaf8c")
const SEAL=Color("d84223")
var meshes={}
var material=ShaderMaterial.new()
var builder
var rng=RandomNumberGenerator.new()
func _init():
	material.shader=preload("res://timber.gdshader")
# Worn and carried pieces share the light of the people. Lumber, frames
# and annexes stay on the plain timber material.
const Looks=preload("res://looks.gd")
const WORN=["axe","mallet","wand","fronds","flask","quiver","bundle","shaft"]
var worn
func coat(key):
	if !Looks.on("unit_read") or !(key in WORN or key.begins_with("colors") or key.begins_with("wraps")):return material
	if !worn:
		worn=ShaderMaterial.new()
		worn.shader=preload("res://gear.gdshader")
	if key=="shaft":
		var arrow=worn.duplicate()
		arrow.set_shader_parameter("flying",true)
		return arrow
	return worn
func start(key):
	builder=SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(coat(key))
	rng.seed=hash(key)
func done(key):
	meshes[key]=builder.commit()
	builder=null
	return meshes[key]
func face(a,b,c,tone):
	var normal=(b-a).cross(c-a)
	if normal.length_squared()<1.e-13:return
	builder.set_normal(normal.normalized())
	builder.set_color(tone.srgb_to_linear())
	flex(a)
	flex(c)
	flex(b)
func stick(a,b,r,tone,end=-1.,sides=7):
	var dir=a.direction_to(b)
	if dir==Vector3.ZERO:return
	var right=dir.cross(Vector3.UP if absf(dir.y)<.92 else Vector3.RIGHT).normalized()
	var up=dir.cross(right)
	if end<0:end=r
	for j in sides:
		var f=j*TAU/sides
		var l=cos(f)*right+sin(f)*up
		f+=TAU/sides
		var n=cos(f)*right+sin(f)*up
		var shade=tone.lerp(DARK,rng.randf_range(.0,.13))
		face(a+l*r,a+n*r,b+l*end,shade)
		face(a+n*r,b+n*end,b+l*end,shade)
		face(a,a+n*r,a+l*r,tone.darkened(.11))
		face(b,b+l*end,b+n*end,tone.lightened(.041))
func hoop(center,right,up,r,rod,tone,num=14):
	for j in num:
		var a=j*TAU/num
		var b=(j+1)*TAU/num
		stick(center+r*(cos(a)*right+sin(a)*up),center+r*(cos(b)*right+sin(b)*up),rod,tone,rod,5)
func spawn(parent,key,point=Vector3.ZERO):
	var m=MeshInstance3D.new()
	m.mesh=meshes[key]
	parent.add_child(m)
	m.position=point
	return m
func socket(skel,name0,key,point):
	var attach=BoneAttachment3D.new()
	attach.bone_name="mixamorig_"+name0
	skel.add_child(attach)
	var fitting=spawn(attach,key,point)
	# The hand and head directly beneath these thin wrappings already cast
	# their silhouette. Avoid three extra shadow submissions per guardian.
	if key.begins_with("colors") or key.begins_with("wraps"):
		fitting.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return fitting
class Blossom extends MeshInstance3D:
	var player
	var charge=-1.
	func _process(_delta):
		if !is_instance_valid(player):return
		var t=player.current_animation_position if player.current_animation=="renew" else .0
		var pulse=smoothstep(.031,.307,t)*(1.-smoothstep(.333,.632,t))
		if absf(pulse-charge)<.002:return
		charge=pulse
		set_instance_shader_parameter("reach",charge)

func feather(foot,tip,edge,tone):
	var ridge=foot.lerp(tip,.595)+edge.cross(tip-foot).normalized()*.022
	var c=foot.lerp(tip,.546)
	var light=tone.lerp(LINEN,.25)
	face(foot,c+edge,ridge,tone)
	face(ridge,c+edge,tip,light)
	face(c-edge,foot,ridge,tone.darkened(.16))
	face(c-edge,ridge,tip,tone)
	stick(foot,ridge,.012,BONE,.006,4)
	stick(ridge,tip,.007,BONE,.001,4)

func salve_gear():
	start("wand")
	stick(Vector3(-.566,.0,.0),Vector3(.653,.0,.0),.027,WOOD,.046,8)
	stick(Vector3(-.61,.0,.0),Vector3(-.484,.0,.0),.027,BIND,.039,6)
	for i in 4:
		var x=.223+i*.081
		stick(Vector3(x,.0,.0),Vector3(x+.044,.0,.0),.043+i*.003,JADE)
	for x in [-.48,-.132,.132,.52,.587]:
		stick(Vector3(x,.0,.0),Vector3(x+.042,.0,.0),.051,BIND,.052,8)
	for side in [-1,1]:
		var base=Vector3(.559,.0,.0)
		var arc=Vector3(.751,.14*side,.0)
		var stem=Vector3(.939,.136*side,.0)
		stick(base,arc,.036,WOOD,.035)
		stick(arc,stem,.035,LIGHT,.022)
		stick(stem,Vector3(1.047,.062*side,.0),.025,BONE,.013)
		feather(base,Vector3(.797,.318*side,.0),Vector3(.056,-.043*side,.0),JADE)
		feather(base,Vector3(.531,.284*side,.026),Vector3(.049,.009*side,.011),Color("267f61"))
	var gem=solve.PETAL
	stick(gem-Vector3.RIGHT*.173,gem,.021,Color("3dc58a"),.103,7)
	stick(gem,gem+Vector3.RIGHT*.151,.103,Color("8cf0bf"),.009,7)
	hoop(gem,Vector3.BACK,Vector3.UP,.099,.009,BIND,9)
	done("wand")
	start("fronds")
	for side in [-1,1]:
		for i in 4:
			var a=i*.56-.488
			var foot=Vector3(side*.104*cos(a)-.007,.019,.119*sin(a)+.002)
			var tip=foot+Vector3(.061*side,.204+i*.036,-.159+.027*i)
			feather(foot,tip,Vector3(-.018*side,.023,.037),Color("4fc797") if i%2 else Color("378563"))
		stick(Vector3(side*.086,.083,.086),Vector3(side*.095,.018,.052),.018,BIND,.019,6)
		stick(Vector3(.0,.056,.127),Vector3(.075*side,.028,.092),.012,BONE,.011,6)
	done("fronds")
	var bloom=ShaderMaterial.new()
	bloom.shader=preload("res://salve.gdshader")
	bloom.set_shader_parameter("quiet",Looks.on("priest_light"))
	var flare=QuadMesh.new()
	flare.size=Vector2.ONE*1.52
	flare.material=bloom
	meshes.dew=flare

# Measured in the supplied head joint's bind frame. A soft woven strip
# follows the forehead above the eyes. Two short ends hang from the knot.
func cloth_point(angle,level):
	var x=sin(angle)
	var z=cos(angle)
	var lift=.012+.014*z+.006*x
	var height=lift+.022*level
	return Vector3(-.007+x*(.106-.004*level),height,.003+z*(.126-.005*level))

func head_wrap(cloth):
	var seams=[-1.,-.763,.776,1.]
	var count=22
	for i in count:
		var a=i*TAU/count
		var b=(i+1)*TAU/count
		for j in 3:
			var p=cloth_point(a,seams[j])
			var q=cloth_point(b,seams[j])
			var r=cloth_point(a,seams[j+1])
			var s=cloth_point(b,seams[j+1])
			var shade=cloth.lerp(DARK,.313) if j==0 else (BIND if j==2 else cloth)
			if j==1:shade=shade.lightened(.034*(i%3))
			face(p,q,r,shade)
			face(q,s,r,shade)
		var upper=cloth_point(a,1.)
		var next=cloth_point(b,1.)
		var seam=Vector3(.848,1.,.839)
		face(upper,next,upper*seam,cloth)
		face(next,next*seam,upper*seam,cloth)
	var knot=cloth_point(2.72,.0)
	var curl=knot+Vector3(.008,-.014,-.018)
	stick(knot,curl,.026,cloth,.022,6)
	for i in 2:
		var side=Vector3(1.,.0,.38)
		var drift=Vector3(.039+.04*i,-.102+.046*i,-.038-.035*i)
		var middle=curl+drift*.51+Vector3(.016,.004,-.025)
		var tail=curl+drift
		var a=curl-side*.014
		var b=curl+side*.014
		var c=middle-side*.019
		var d=middle+side*.019
		var f=tail-side*.018
		var h=tail+side*.014+Vector3.UP*.009
		face(a,c,b,cloth)
		face(b,c,d,cloth)
		face(c,f,d,cloth)
		face(f,h,d,cloth.darkened(.12))
		stick(f,h,.0038,BIND,.0038,4)
	var eye=cloth_point(.0,.0)
	var axis=Vector3(.0,.0,.009)
	stick(eye,eye+axis,.019,BIND,.013,6)
	stick(eye+axis,eye+axis*1.22,.009,LINEN,.007,6)

func fittings():
	if meshes.has("axe"):return
	start("axe")
	stick(Vector3(-.26,0,0),Vector3(.78,0,0),.043,LIGHT,.039)
	for x in [-.15,-.095,-.041,.014,.647,.705]:stick(Vector3(x,0,0),Vector3(x+.037,0,0),.048,DARK)
	stick(Vector3(.667,.09,0),Vector3(.667,-.163,0),.082,IRON,.124,5)
	stick(Vector3(.667,-.158,0),Vector3(.66,-.213,0),.128,FLINT,.103,5)
	stick(Vector3(.667,.053,0),Vector3(.667,.114,0),.086,BIND)
	done("axe")
	# Carpenter's maul. The striking face is fitted to the same contact
	# point and wrist as the edge of the felling axe.
	start("mallet")
	stick(Vector3(-.26,0,0),Vector3(.78,0,0),.043,LIGHT,.039)
	for x in [-.15,-.095,-.041,.014,.489,.536]:stick(Vector3(x,0,0),Vector3(x+.037,0,0),.048,DARK)
	stick(Vector3(.66,.16,0),Vector3(.66,-.213,0),.122,WOOD,.128,9)
	for t in [.14,-.146]:stick(Vector3(.66,t,0),Vector3(.66,t-.049,0),.134,IRON,.135,9)
	stick(Vector3(.66,-.205,0),Vector3(.66,-.2135,0),.128,LIGHT,.122,9)
	stick(Vector3(.66,0,-.126),Vector3(.66,0,.126),.034,BIND,.034,8)
	done("mallet")
	start("bundle")
	for j in 4:
		var x=(j%2-.5)*.177
		var y=(floor(j/2.)-.5)*.15
		var o=Vector3(x,y,-.15*floor(j/2.))
		stick(o+Vector3(-.09,-.34,0),o+Vector3(.08,.38+j*.031,0),.101,WOOD,.077,8)
		stick(o+Vector3(.08,.38+j*.031,0),o+Vector3(.081,.396+j*.031,0),.078,LIGHT)
	for side in [-1,1]:
		hoop(Vector3(side*.044,side*.18,-.072),Vector3.RIGHT,Vector3.BACK,.257,.025,BIND,9)
	done("bundle")
	start("flask")
	stick(Vector3(0,-.129,0),Vector3(0,.154,0),.175,LINEN,.128,9)
	stick(Vector3(0,.14,0),Vector3(0,.24,0),.086,DARK,.069)
	stick(Vector3(0,-.04,0),Vector3(0,.037,0),.17,JADE,.151,9)
	stick(Vector3(0,.172,0),Vector3(0,.235,0),.079,BIND)
	done("flask")
	salve_gear()
	for team in 4:
		var cloth=[Color("2358a5"),Color("9d3524"),Color("239543"),Color("e9ab18")][team]
		if Looks.on("unit_read"):cloth=[Color("2f7bff"),Color("ff4a2b"),Color("2fbf58"),Color("ffc12a")][team]
		var key="colors"+str(team)
		start(key)
		head_wrap(cloth)
		done(key)
var clips={}
var solve=preload("res://bow_clips.gd").new()
var shaping=false
var cord=false
var prod=false
var arm_flex=false

func flex(v):
	if prod:
		var outer=clampf(absf(v.x)/.392,.0,1.)
		var flexion=1.-outer*.776 if cord else (.224*outer*outer if arm_flex else .0)
		builder.set_uv(Vector2(flexion,.0))
	elif shaping:
		var pull=(1.-clampf(absf(v.y-.044)/(.754 if v.y>.044 else .842),.0,1.))*.862+.138 if cord else .138*pow(clampf(absf(v.y)/.798,.0,1.),1.8)
		builder.set_uv(Vector2(pull,.0))
	builder.add_vertex(v)

func shaft():
	start("shaft")
	stick(Vector3.ZERO,Vector3(.0,.0,.836),.0165,LIGHT,.0145,6)
	for i in 3:
		var dir=Vector3(cos(i*TAU/3.),sin(i*TAU/3.),.0)
		var a=Vector3(0,0,.074)
		var b=Vector3(0,0,.22)
		var c=Vector3(0,0,.089)+dir*.061
		var d=Vector3(0,0,.186)+dir*.044
		var hue=SEAL if i==0 else BONE
		face(a,c,d,hue)
		face(d,b,a,hue)
	stick(Vector3(0,0,.767),Vector3(0,0,.827),.022,BIND,.021,5)
	stick(Vector3(0,0,.826),Vector3(0,0,.944),.044,FLINT,.002,5)
	for sign0 in [-1,1]:
		face(Vector3(0,0,.941),Vector3(.059*sign0,0,.792),Vector3(0,.026,.841),IRON)
		face(Vector3(0,0,.941),Vector3(0,-.026,.841),Vector3(.059*sign0,0,.792),FLINT)
		face(Vector3(0,.026,.841),Vector3(.059*sign0,0,.792),Vector3(0,-.026,.841),IRON)
	done("shaft")

# The two leather hangers are part of the quiver mesh. Their inner
# edges are fitted to the upper and lower back in the Spine1 bind frame.
# Keeping them here avoids another bone attachment and draw call.
const BAG_PIN=Vector3(-.058,.022,-.257)
const BAG_ROLL=.49

func sling(path,width):
	for j in range(1,path.size()):
		var a=path[j-1]
		var b=path[j]
		var run=a.direction_to(b)
		var edge=Vector3(.948,.318,.0)
		var thick=run.cross(edge).normalized()*.009
		var span=edge*width
		for sign0 in [-1,1]:
			var along=span*sign0
			var rise=thick*sign0
			face(a+along+rise,a-along+rise,b+along+rise,WOOD)
			face(a-along+rise,b-along+rise,b+along+rise,WOOD)
			face(a+along+rise,b+along+rise,b+along-rise,DARK)
			face(a+along+rise,b+along-rise,a+along-rise,DARK)
		# One waxed thread along the visible leather edge.
		stick(a+span,b+span,.0042,BIND,.0042,3)

func quiver_case():
	start("quiver")
	var leather=Color("633521")
	var rings=[[-.379,.101],[-.302,.122],[-.053,.14],[.174,.154],[.273,.163],[.294,.158]]
	for j in 12:
		var phi=TAU*j/12.
		var next=phi+TAU/12.
		var edge=Vector3(cos(phi),.0,sin(phi))
		var step=Vector3(cos(next),.0,sin(next))
		var tone=leather.lerp(LIGHT,rng.randf_range(.0,.161))
		for r in range(1,rings.size()):
			var foot=Vector3.UP*rings[r-1][0]
			var top=Vector3.UP*rings[r][0]
			var low=rings[r-1][1]
			var high=rings[r][1]
			var skin=tone.darkened(.22 if r<2 else .0)
			face(foot+edge*low,top+edge*high,foot+step*low,skin)
			face(foot+step*low,top+edge*high,top+step*high,skin)
			if j in [5,8,11]:
				stick(foot+edge*low,top+edge*high,.006,WOOD,.007,4)
		face(Vector3.DOWN*.379,Vector3.DOWN*.379+edge*.101,Vector3.DOWN*.379+step*.101,DARK)
		var trim=Vector3.UP*.295
		face(trim+edge*.158,trim+step*.158,trim+edge*.128,BIND)
		face(trim+step*.158,trim+step*.128,trim+edge*.128,LIGHT)
		face(trim+edge*.128,trim+step*.128,Vector3.UP*.253,Color("22171e"))
	for y in [-.27,.147,.259]:
		var width=.129 if y<0 else (.162 if y<.2 else .168)
		stick(Vector3(.0,y,.0),Vector3(.0,y+.031,.0),width,BIND,width+.003,12)
		stick(Vector3(.0,y+.005,.0),Vector3(.0,y+.018,.0),width+.002,WOOD,width+.004,12)
	# Cross-stitch on the outward face is readable from the strategy view.
	for k in 6:
		var y=-.231+.062*k
		var front=Vector3(.0,y,-.132-.005*k)
		for sign0 in [-1.,1.]:
			stick(front+Vector3(.029*sign0,.0,.0),front+Vector3(-.029*sign0,.047,-.004),.0062,LINEN,.0059,3)
	var inverse=Transform3D(Basis(Vector3.BACK,BAG_ROLL),BAG_PIN).affine_inverse()
	sling([Vector3(.0,.164,.113),inverse*Vector3(-.142,.194,-.127),inverse*Vector3(-.127,.268,-.07),inverse*Vector3(-.125,.272,.008),inverse*Vector3(-.121,.197,.052)],.041)
	sling([Vector3(0,-.243,.094),inverse*Vector3(.086,-.175,-.137),inverse*Vector3(.105,-.145,-.057)],.052)
func archery():
	if meshes.has("yew"):return
	shaft()
	start("yew")
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://bow_stave.gdshader")
	builder.set_material(mat)
	shaping=true
	for i in [-1,1]:
		var a=Vector3.ZERO
		for j in 13:
			var f=(j+1)/13.
			var z=.019*sin(f*PI*2.)-.212*pow(f,2.4)+.055*smoothstep(.835,1.,f)
			var b=Vector3(0,.798*f*i,z)
			var tone=DARK if j<2 else (BIND if j in [2,3,8,11,12] else LIGHT)
			stick(a,b,.032-.019*(j/13.),tone,.031-.019*f,5)
			a=b
		cord=true
		var nock=Vector3(-.059,.044,-.157)
		stick(a,nock,.0076,LINEN,.0084,4)
		cord=false
	done("yew")
	shaping=false
	quiver_case()
	for j in 6:
		var a=Vector3(cos(j*1.04),0,sin(j*1.04))
		var b=Vector3(.0,.47+.091*rng.randf(),.0)+a*.104
		stick(Vector3(0,-.22,0),b,.014,LIGHT,.013,4)
		var c=b-Vector3.UP*.138
		var fin=BONE if j%2 else SEAL
		var edge=b-Vector3.UP*.028+a*.048
		face(c,b-Vector3.UP*.016,edge,fin)
		face(c,edge,b-Vector3.UP*.105+a*.029,fin)
		face(c,b-Vector3.UP*.013,b-Vector3.UP*.038+a.cross(Vector3.UP)*.039,BONE)
		stick(b-Vector3.UP*.024,b,.017,IRON,.016,4)
	done("quiver")
	for team in 4:
		var id="wraps"+str(team)
		start(id)
		# Close the binding on the forearm. The curled fingers and thumb
		# remain visible beyond it, without a solid wooden sleeve.
		var cloth=[Color("284b83"),Color("973723"),Color("237339"),Color("bd8414")][team]
		if Looks.on("unit_read"):cloth=[Color("2c6fe6"),Color("ee4327"),Color("2bab4e"),Color("efb022")][team]
		for j in 5:
			var p=Vector3(.0,-.097+.029*j,.0)
			var dye0=BIND if j==1 else (cloth if j<4 else LINEN)
			var width=.052+.0026*j
			stick(p,p+Vector3.UP*.031,width,dye0,width+.0019,9)
		var seam=Vector3(.0,-.017,.063)
		stick(seam+Vector3(-.031,-.007,-.009),seam+Vector3(.033,.023,-.01),.0064,BIND,.0052,6)
		stick(seam+Vector3(-.031,.023,-.009),seam+Vector3(.033,-.007,-.01),.0064,BONE,.0052,6)
		done(id)
	make_crossbow()

# A shallow knee bracket leaves the walkway clear for a sentry drawing
# steeply uphill underneath the rotating crossbow.
const KNEE_FOOT=Vector3(.103,-.126,.223)
const KNEE_TOP=Vector3(.127,.019,.846)
const KNEE_RADIUS=.043
func make_crossbow():
	start("drum")
	hoop(Vector3.ZERO,Vector3.RIGHT,Vector3.BACK,.377,.039,DARK,22)
	hoop(Vector3.ZERO,Vector3.RIGHT,Vector3.BACK,.725,.046,WOOD,22)
	hoop(Vector3.UP*.062,Vector3.RIGHT,Vector3.BACK,.741,.026,BIND,24)
	for j in 12:
		var p=Vector3(cos(j*TAU/12.),.037,sin(j*TAU/12.))
		stick(p*.267,p*.795,.034,DARK,.036,5)
	for i in [-1,1]:
		var side=Vector3(i,1.,1.)
		stick(KNEE_FOOT*side,KNEE_TOP*side,KNEE_RADIUS,WOOD,.042)
		stick(Vector3(.134*i,.006,.617),Vector3(.134*i,.0,1.22),.049,LIGHT,.048,6)
		stick(Vector3(.127*i,.0,1.099),Vector3(.068*i,.214,1.122),.043,DARK,.041,6)
	stick(Vector3(-.159,.199,1.122),Vector3(.159,.199,1.122),.035,BIND,.035,6)
	done("drum")
	start("ballista")
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://bow_stave.gdshader")
	builder.set_material(mat)
	prod=true
	for i in [-1,1]:
		stick(Vector3(.033*i,.0,-.237),Vector3(.033*i,.0,.379),.037,WOOD,.033,6)
		arm_flex=true
		var edge=Vector3(.0,.017,.19)
		for j in 7:
			var f=(j+1)/7.
			var tip=Vector3(i*.392*f,.017,.19-.154*pow(f,1.62))
			stick(edge,tip,.037-f*.016,BIND if j in [1,5,6] else LIGHT,.031-f*.014,6)
			edge=tip
		arm_flex=false
		cord=true
		stick(edge,Vector3(.0,.052,.036),.009,LINEN,.009,4)
		cord=false
		stick(Vector3(.034*i,.03,-.21),Vector3(.034*i,.111,-.221),.025,IRON,.016,5)
	stick(Vector3(.0,-.057,-.188),Vector3(.0,-.019,-.23),.038,DARK,.028)
	done("ballista")
	prod=false

func style(u,short_game=false):
	# A Spy walks and works exactly like a Builder. The coat depends on it.
	if u.role=="turncoat":return "hand"
	if u.role=="slinger" or (u.role=="guardian" and short_game):return "archer"
	return u.role

# A Trance can reverse a livery while the rig is already posing. Reuse
# the existing sockets. Re-equipping would add a second bow or pair of hands.
func recolor(u,palette=-1):
	if u.team<0 or u.hero or u.role=="echo" or !u.has("model") or !is_instance_valid(u.model):return
	var team=str(palette if palette in [2,3] else (1-u.team if u.get("coat",false) else u.team))
	for item in u.model.find_children("*","MeshInstance3D",true,false):
		var key=item.get_meta("livery","")
		if key!="":item.mesh=meshes[key+team]


# The guide hand mesh has no individual finger bones. Bend the free ends
# of the fingers around a closing knuckle arc in the hand's bind frame.
# Preserve the supplied rig, topology and UVs. Archers and workers keep
# the unmodified, open hand. Each distinct skin is baked once.
var hands={}
var bent_vertices=0
var max_knuckle=.0
func fist_shape(body):
	var source=body.mesh
	if hands.has(source):
		body.mesh=hands[source]
		return
	var skin=body.skin
	if !skin or source.get_surface_count()!=1:return
	var links={}
	for i in skin.get_bind_count():
		var label=String(skin.get_bind_name(i))
		if label.ends_with("LeftHand") or label.ends_with("RightHand"):
			var pose=skin.get_bind_pose(i)
			links[i]=[pose,pose.affine_inverse(),1. if label.ends_with("LeftHand") else -1.]
	if links.size()!=2:return
	var data=source.surface_get_arrays(0)
	var positions=data[Mesh.ARRAY_VERTEX]
	var normals=data[Mesh.ARRAY_NORMAL]
	var tangents=data[Mesh.ARRAY_TANGENT]
	var bones=data[Mesh.ARRAY_BONES]
	var weights=data[Mesh.ARRAY_WEIGHTS]
	var stride=int(bones.size()/positions.size())
	if stride not in [4,8]:return
	var altered=0
	for i in positions.size():
		var index=i*stride
		for j in stride:
			if weights[index+j]<.38 or !links.has(bones[index+j]):continue
			var bind=links[bones[index+j]]
			var local=bind[0]*positions[i]
			if local.y<=.1:break
			var angle=(local.y-.1)/.054
			var side=bind[2]
			var radius=.054-local.x*side*(1.-.21*minf(1.,angle))
			local.x=side*(.054-radius*cos(angle))
			local.y=.1+radius*sin(angle)
			max_knuckle=maxf(max_knuckle,local.y)
			positions[i]=bind[1]*local
			var turn=bind[1].basis*Basis(Vector3.BACK,-angle*side)*bind[0].basis
			normals[i]=(turn*normals[i]).normalized()
			if tangents and tangents.size()>4*i+2:
				var vec=turn*Vector3(tangents[4*i],tangents[4*i+1],tangents[4*i+2])
				tangents[4*i]=vec.x
				tangents[4*i+1]=vec.y
				tangents[4*i+2]=vec.z
			altered+=1
			break
	if !altered:return
	bent_vertices+=altered
	data[Mesh.ARRAY_VERTEX]=positions
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_TANGENT]=tangents
	var mesh=ArrayMesh.new()
	var flags=Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if stride==8 else 0
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},flags)
	mesh.surface_set_material(0,source.surface_get_material(0))
	hands[source]=mesh
	body.mesh=mesh

func equip(u,short_game=false,arena=false):
	if u.hero or u.role=="echo":return
	if !arena:fittings()
	archery()
	var rig=u.model.find_children("*","Skeleton3D")[0]
	var role=style(u,short_game)
	match role:
		"hand":
			u.grip=socket(rig,"RightHand","axe",Vector3(.0,.102,.013))
			u.grip.rotation.z=.27
			u.pack=socket(rig,"Spine1","bundle",Vector3(0,-.08,-.29))
			u.pack.visible=false
		"archer":
			u.grip=preload("res://bow.gd").new()
			rig.add_child(u.grip)
			u.grip.rig_up(rig,u.anim,self)
			var bag=socket(rig,"Spine1","quiver",BAG_PIN)
			bag.rotation.z=BAG_ROLL
		"mender":
			u.grip=socket(rig,"RightHand","wand",Vector3(.0,.109,.0))
			var aura=Blossom.new()
			aura.player=u.anim
			aura.mesh=meshes.dew
			aura.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			u.grip.add_child(aura)
			aura.position=solve.PETAL
			socket(rig,"Head","fronds",Vector3(.0,.166,.017))
			socket(rig,"Spine1","flask",Vector3(.05,-.13,-.234))
		"guardian":
			fist_shape(u.body)
			for side in ["Left","Right"]:socket(rig,side+"Hand","wraps"+str(u.team),Vector3.ZERO).set_meta("livery","wraps")
	if !arena:socket(rig,"Head","colors"+str(u.team),Vector3(0,.166,.017)).set_meta("livery","colors")
	if u.role=="turncoat" and !arena:
		preload("res://turncoat_kit.gd").equip(u,self)
		preload("res://turncoat_kit.gd").wear(u)
	var lib=u.anim.get_animation_library("")
	if clips.is_empty():
		u.anim.play("idle",.0)
		u.anim.seek(1.98,true)
		rig.force_update_all_bone_transforms()
		solve.read_rig(rig)
		var idle=lib.get_animation("idle")
		clips.hew=action("hew",idle,rig)
		clips.hook=solve.bake(idle,false,.0,-1.)
		clips.jab=solve.bake(idle,false,.0,1.)
		clips.ladder=solve.bake(idle,false,.0,1.,true)
		clips.renew=solve.bake(idle,false,.0,1.,false,true)
		for label in preload("res://gate_clips.gd").labels():clips[label]=preload("res://gate_clips.gd").bake(solve,idle,label)
		for i in solve.BINS.size():clips["loose"+str(i)]=solve.bake(idle,true,solve.BINS[i])
		solve.rig=null
		u.anim.play("idle",.0)
		u.anim.seek(.4,true)
	for key in clips:
		if !lib.has_animation(key):lib.add_animation(key,clips[key])

func action(kind,idle,rig):
	# Fit the working swing to the actual imported shoulder and wrist
	# bases. Only the striking limb, spine and counterarm change rest pose.
	var anim=Animation.new()
	anim.length=.868
	var keys=[.0,.13,.31,.392,.492,.577,.75,.868]
	var arm=[.06,.79,1.81,1.69,.75,.51,.31,.02]
	var elbow=[.02,.37,.71,.64,.27,.12,.02,.0]
	var hand=[.0,.06,.12,-.29,-1.27,-1.13,-.49,.0]
	var lean=[.0,-.106,-.26,-.216,.201,.291,.147,.0]
	var axis=Vector3(1.,-.16,.11).normalized()
	for t in idle.get_track_count():
		var type=idle.track_get_type(t)
		if type not in [Animation.TYPE_POSITION_3D,Animation.TYPE_ROTATION_3D,Animation.TYPE_SCALE_3D]:continue
		var path=idle.track_get_path(t)
		var channel=anim.add_track(type)
		anim.track_set_path(channel,path)
		var bone=String(path.get_subname(0)) if path.get_subname_count() else ""
		var index=rig.find_bone(bone)
		if index<0:continue
		if type==Animation.TYPE_POSITION_3D:
			anim.position_track_insert_key(channel,0.,rig.get_bone_pose_position(index))
		elif type==Animation.TYPE_SCALE_3D:
			anim.scale_track_insert_key(channel,0.,rig.get_bone_pose_scale(index))
		else:
			var neutral=rig.get_bone_pose_rotation(index)
			var name0=bone.trim_prefix("mixamorig_")
			if name0 not in ["RightArm","RightForeArm","RightHand","Spine","LeftArm","Head"]:
				anim.rotation_track_insert_key(channel,0.,neutral)
				continue
			var parent=rig.get_bone_parent(index)
			var b=rig.get_bone_global_pose(parent).basis.orthonormalized().inverse()
			var local=(b*axis).normalized()
			for j in keys.size():
				var angle=-arm[j]
				match name0:
					"RightForeArm":angle=-elbow[j]
					"RightHand":angle=-hand[j]
					"Spine":angle=lean[j]
					"LeftArm":angle=.24*arm[j]
					"Head":angle=-lean[j]*.64
				anim.rotation_track_insert_key(channel,keys[j],(Quaternion(local,angle)*neutral).normalized())
	return anim

# Completed posts, braces and tie beams appear in the order they are built.
# The shared foundation stays in place. Nothing grows out of a tiny house.
# Scaffold grain follows the timber even as the rafters move. Each
# construction phase stays one opaque draw with its own local UVs.
var scaffold_paint
func frame_facet(a,b,c,ta,tb,tc,tone,pair):
	var n=(b-a).cross(c-a)
	if n.length_squared()<1.e-13:return
	builder.set_normal(n.normalized())
	builder.set_color(tone.srgb_to_linear())
	builder.set_uv2(pair)
	builder.set_uv(ta)
	builder.add_vertex(a)
	builder.set_uv(tc)
	builder.add_vertex(c)
	builder.set_uv(tb)
	builder.add_vertex(b)

func frame_post(a,b,r,tone,end=-1.,sides=8,cord=false):
	var dir=a.direction_to(b)
	if dir==Vector3.ZERO:return
	var right=dir.cross(Vector3.UP if absf(dir.y)<.92 else Vector3.RIGHT).normalized()
	var up=dir.cross(right)
	if end<0:end=r
	var extent=a.distance_to(b)
	var seed0=rng.randf()
	var body=Vector2(seed0,1. if cord else .0)
	var cap=Vector2(seed0,-1.)
	var offset=seed0*.28
	for j in sides:
		var low=float(j)/sides
		var high=float(j+1)/sides
		var f=low*TAU+offset
		var l=cos(f)*right+sin(f)*up
		var p=Vector2(cos(f),sin(f))
		f=high*TAU+offset
		var n=cos(f)*right+sin(f)*up
		var q=Vector2(cos(f),sin(f))
		var aa=a+l*r
		var ab=a+n*r
		var ba=b+l*end
		var bb=b+n*end
		var shade=tone.lerp(DARK,rng.randf_range(.02,.127))
		frame_facet(aa,ab,ba,Vector2(.0,low),Vector2(.0,high),Vector2(extent,low),shade,body)
		frame_facet(ab,bb,ba,Vector2(.0,high),Vector2(extent,high),Vector2(extent,low),shade,body)
		frame_facet(a,ab,aa,Vector2.ZERO,q,p,tone.darkened(.105),cap)
		frame_facet(b,ba,bb,Vector2.ZERO,p,q,tone.lightened(.112),cap)

func frame_size(kind):
	if kind=="lookout":return Vector3(.53,1.86,.55)
	if kind=="hall":return Vector3(1.29,.9,.71)
	return Vector3(.79,.9,.69)

# A surveyor's cord marks this exact plot while materials arrive.
# Each knot and the midpoint of each run follow the actual terrain.
# One local mesh, same grain material as the timber, no global mesh key.
func survey(parent,w):
	start("survey")
	builder.set_material(scaffold_paint)
	var span=frame_size("lodge")
	var corners=[]
	for side in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var post=Vector3(span.x*side.x,.0,span.z*side.y)
		post.y=parent.to_local(w.spot(w.coords(parent.to_global(post)))).y
		corners.append(post)
		frame_post(post-Vector3.UP*.135,post+Vector3.UP*.222,.042,WOOD,.033,7)
		frame_post(post+Vector3.UP*.139,post+Vector3.UP*.176,.042,BIND,.042,7,true)
		frame_post(post+Vector3.UP*.185,post+Vector3.UP*.211,.036,Color("214fb1"),.036,7,true)
	for j in 4:
		var a=corners[j]
		var b=corners[(j+1)%4]
		var mid=a.lerp(b,.5)
		var beneath=parent.to_local(w.spot(w.coords(parent.to_global(mid)))).y
		mid.y=maxf(mid.y+.118,beneath+.04)
		frame_post(a+Vector3.UP*.153,mid,.011,BIND,.011,4,true)
		frame_post(mid,b+Vector3.UP*.153,.011,BIND,.011,4,true)
	var line=MeshInstance3D.new()
	line.mesh=builder.commit()
	builder=null
	parent.add_child(line)
	return line

const DYED=[Color("19499f"),Color("983220"),Color("2a8a46"),Color("c08a1c")] # painted wood, by row
const FLAGS=[Color("1e4996"),Color("b63620"),Color("23934a"),Color("dba02a")]
func frame(parent,kind,scale0,team):
	var pieces=[]
	var col=DYED[maxi(0,team)]
	var span=frame_size(kind)
	var x=span.x
	var z=span.z
	var y=span.y
	if !scaffold_paint:
		scaffold_paint=ShaderMaterial.new()
		scaffold_paint.shader=preload("res://scaffold.gdshader")
	for phase in 4:
		var id=kind+str(phase)+str(team)
		if !meshes.has(id):
			start(id)
			builder.set_material(scaffold_paint)
			for a in [-1,1]:
				var front=Vector3(x*a,.08,z)
				var rear=Vector3(x*a,.08,-z)
				if phase==0:
					# Load the sill onto driven posts. Their footings reach
					# down through uneven ground and stay put until handoff.
					for at in [front,rear]:
						frame_post(at-Vector3.UP*.69,at+Vector3.UP*.453,.112,WOOD,.091,9)
						frame_post(at+Vector3.UP*.337,at+Vector3.UP*.406,.102,BIND,.103,9,true)
					for j in 3:
						var d=Vector3(0,j*.113-.126,0)
						frame_post(front+d,rear+d,.074,WOOD)
						frame_post(Vector3(x,.08,z*a)+d,Vector3(-x,.08,z*a)+d,.079,LIGHT)
				elif phase==1:
					for at in [front,rear]:
						frame_post(at+Vector3.UP*.426,at+Vector3.UP*(y+.156),.084,WOOD,.071)
						frame_post(at+Vector3.UP*(y-.025),at+Vector3.UP*(y+.087),.095,BIND,.097,9,true)
					frame_post(front,rear+Vector3.UP*y,.038,LIGHT)
				elif phase==2:
					frame_post(front+Vector3.UP*y,rear+Vector3.UP*y,.062,LIGHT)
					frame_post(Vector3(x,y,z*a),Vector3(-x,y,z*a),.063,LIGHT)
					frame_post(Vector3(x,y*.28,z*a),Vector3(-x,y*.68,z*a),.051,WOOD)
					for j in 5:
						var l=Vector3(a*x*.84,y*(.13*j+.16),-z)
						frame_post(l,l+Vector3(a*.19,0,0),.031,BIND)
				else:
					for j in 5:
						var at=front.lerp(rear,j/4.)+Vector3.UP*y
						frame_post(at,Vector3(0,y+.61,at.z*.71),.038,LIGHT)
					if a==1:frame_post(Vector3(0,y+.61,-z),Vector3(0,y+.61,z),.059,WOOD)
					frame_post(front+Vector3.UP*(y-.205),front+Vector3.UP*(y-.043),.111,col,.109,10,true)
			done(id)
		var v=spawn(parent,id)
		v.scale=Vector3.ONE*scale0
		pieces.append(v)
	return pieces
func lumber(parent):
	# A shared timber surface for the cut ends, split bark and lashings.
	# Each tier is one mesh regardless of the visible log count.
	if !scaffold_paint:
		scaffold_paint=ShaderMaterial.new()
		scaffold_paint.shader=preload("res://scaffold.gdshader")
	for tier in 5:
		var key="rack"+str(tier)
		if meshes.has(key):continue
		start(key)
		builder.set_material(scaffold_paint)
		if tier==0:
			for side in [-1,1]:
				var x=.351*side
				frame_post(Vector3(x,.042,.349),Vector3(x,.042,-.345),.047,WOOD,.046,8)
				for cross in [-1,1]:
					var foot=Vector3(x,-.151,.305*cross)
					var top=Vector3(x+.012*side,.386+.013*rng.randf(),.312*cross)
					frame_post(foot,top,.038,DARK.lerp(WOOD,.55),.033,8)
					frame_post(foot.lerp(top,.405),foot.lerp(top,.482),.043,BIND,.042,8,true)
					frame_post(foot.lerp(top,.843),foot.lerp(top,.923),.04,BIND,.039,8,true)
		else:
			var y=.15+.11*(tier-1)
			for i in 5-tier:
				var z=.131*(i-(4.-tier)*.5)
				var a=Vector3(-.535-.09*rng.randf(),y,z)
				var b=Vector3(.531+.087*rng.randf(),y,z)
				var colour=WOOD.lerp(LIGHT,rng.randf_range(.04,.47))
				var end0=LIGHT.lerp(LINEN,rng.randf_range(.21,.56))
				var width=rng.randf_range(.064,.066)
				frame_post(a,b,width,colour,.063,10)
				# Extend just past each end of the bark. The two outside
				# cut surfaces never occupy the same plane as the log.
				frame_post(b-Vector3.RIGHT*.004,b+Vector3.RIGHT*.008,.056,end0,.055,10)
				frame_post(a+Vector3.RIGHT*.004,a-Vector3.RIGHT*.009,width-.006,end0,width-.008,10)
		done(key)
	var pieces=[]
	for tier in 5:pieces.append(spawn(parent,"rack"+str(tier)))
	return pieces

# One paint for the flags of the lodges and the washing of all houses.
var cloth_paint
func house_cloth()->ShaderMaterial:
	if !cloth_paint:
		cloth_paint=ShaderMaterial.new()
		cloth_paint.shader=preload("res://house_cloth.gdshader")
	return cloth_paint

# points: a place for every corner. kind: who it belongs to, see house_cloth.gdshader.
func sheet(points:PackedVector3Array,uv:PackedVector2Array,kind:PackedVector2Array,idx:PackedInt32Array,room:AABB)->ArrayMesh:
	var n=PackedVector3Array()
	n.resize(points.size())
	n.fill(Vector3.BACK)
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=points
	arr[Mesh.ARRAY_NORMAL]=n
	arr[Mesh.ARRAY_TEX_UV]=uv
	arr[Mesh.ARRAY_TEX_UV2]=kind
	arr[Mesh.ARRAY_INDEX]=idx
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	mesh.surface_set_material(0,house_cloth())
	# The wind carries it further than it lies here.
	mesh.custom_aabb=room
	return mesh

# The cloth on the pole of an expanded lodge, .57 long and .34 high.
func weave_flag(team:int):
	var idx=PackedInt32Array()
	var uv=preload("res://pennons.gd").spread(.20,idx)
	var points=PackedVector3Array()
	var kind=PackedVector2Array()
	for p in uv:
		points.append(Vector3(.79+p.x*.57,1.684+p.y*.171,.2))
		kind.append(Vector2(team,0))
	meshes["lodge_flag"+str(team)]=sheet(points,uv,kind,idx,AABB(Vector3(.06,.9,-.5),Vector3(1.4,1.1,1.4)))

func annex(parent,team):
	var id="annex"+str(team)
	if !meshes.has(id):
		start(id)
		for j in 16:
			var a=j*TAU/16.
			var b=(j+1)*TAU/16.
			var d=Vector3(cos(a),0,sin(a))
			var e=Vector3(cos(b),0,sin(b))
			# No post in front of the door.
			if j!=4:stick(d*.84-Vector3.UP*.23,d*.84+Vector3.UP*.63,.049,WOOD,.054)
			for k in 3:
				var dy=Vector3.UP*(.16+.144*k)
				if j in [3,4]:continue
				stick(d*.84+dy,e*.84+dy,.077,LIGHT if k==1 else WOOD)
			stick(d*.86+Vector3.UP*.63,e*.86+Vector3.UP*.63,.041,BIND)
		stick(Vector3(.76,.67,.2),Vector3(.76,1.88,.2),.034,LIGHT)
		done(id)
		weave_flag(maxi(0,team))
	var wall=spawn(parent,id)
	var flag=spawn(wall,"lodge_flag"+str(maxi(0,team)))
	flag.name="Flag"
	return wall
