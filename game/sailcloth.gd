extends RefCounted
# A sail that can be rolled up. The flat sail faces of the skiff are taken out of its
# mesh and the same triangle comes back as cloth in fine rows, in the same surface, so
# paint, light and shadow stay those of canvas.gdshader. The rows run from the yard rope
# (masthead to the end of the boom) down to the boom: canvas.gdshader rolls them up along
# the rope when "furl" goes to 1 and lets them drop when it goes back to 0.
const HEAD=Vector2(-.3257,.6029)
const CLEW=Vector2(.7298,-.2099)
const TACK=Vector2(-.528,-.269)
const TIES=[.09,.25,.41,.57,.73,.88]   # canvas.gdshader has them too
const ROPE=Vector2(.08488,.7024)        # a spot of plain rope in the painted skin
const DOWN=49

# How far inside the sail a point of the model lies, the same sum as panel() in the shader.
static func hem(p:Vector3)->float:
	return minf((p.x+.528-(p.y+.269)*.232)*.973,minf(p.y+.269-(p.x+.528)*.047,(.600-(p.x+.322)*.77-p.y)*.792))

static func rows()->PackedFloat32Array:
	var out=PackedFloat32Array([.0,.045])
	for i in TIES.size():
		var next=TIES[i+1] if i<TIES.size()-1 else 1.04
		out.append_array([TIES[i]-.016,TIES[i],TIES[i]+.016])
		for k in [.36,.68]:
			var s=lerpf(TIES[i],next,k)
			if s<.985:out.append(s)
	out.append(.992)
	return out

static func weave(source:ArrayMesh)->ArrayMesh:
	if source==null or source.get_surface_count()!=1:return source
	var raw=source.get("_surfaces")
	if !(raw is Array) or raw.size()!=1:return source
	var a=source.surface_get_arrays(0)
	var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var n=points.size()
	# Tangents are left out: the paint of the boat has no normal map.
	if n==0 or a[Mesh.ARRAY_COLOR]==null or a[Mesh.ARRAY_TEX_UV]==null:return source
	var depth=PackedFloat32Array()
	depth.resize(n)
	for i in n:depth[i]=hem(points[i])
	var face=func(i,j,k):
		return minf(depth[i],minf(depth[j],depth[k]))>-.045 and depth[i]+depth[j]+depth[k]>.036 and maxf(absf(points[i].z),maxf(absf(points[j].z),absf(points[k].z)))<.035
	var cut=[]
	var strip=func(list):
		var kept=PackedInt32Array()
		for i in range(0,list.size()-2,3):
			if face.call(list[i],list[i+1],list[i+2]):cut.append([list[i],list[i+1],list[i+2]])
			else:kept.append_array([list[i],list[i+1],list[i+2]])
		return kept
	var whole:PackedInt32Array=strip.call(a[Mesh.ARRAY_INDEX])
	# Another skiff than the one this was measured on keeps its own sail.
	if cut.size()<300 or cut.size()>800:
		push_warning("Another skiff: its sail cannot be rolled up (%d faces)"%cut.size())
		return source
	var hoist=cut.duplicate()
	var across=rows()
	var wide=across.size()
	var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var tints:PackedColorArray=a[Mesh.ARRAY_COLOR]
	var uv2=PackedVector2Array()
	uv2.resize(n)
	uv2.fill(Vector2(.0,1.))
	var lift=lifts(points,tints,hoist,across)
	plane(points,whole)
	for i in wide:
		for j in DOWN:
			var t=float(j)/(DOWN-1)
			var p=HEAD.lerp(CLEW,across[i]).lerp(TACK.lerp(CLEW,across[i]),t)
			points.append(Vector3(p.x,p.y,.0))
			normals.append(Vector3.BACK)
			uv.append(ROPE)
			tints.append(Color(1.,1.,1.,lift[i*DOWN+j]))
			uv2.append(Vector2(2.+across[i],t))
	var bank=[]
	bank.resize(Mesh.ARRAY_MAX)
	bank[Mesh.ARRAY_VERTEX]=points
	bank[Mesh.ARRAY_NORMAL]=normals
	bank[Mesh.ARRAY_TEX_UV]=uv
	bank[Mesh.ARRAY_TEX_UV2]=uv2
	bank[Mesh.ARRAY_COLOR]=tints
	whole.append_array(sheet(n,wide,1))
	bank[Mesh.ARRAY_INDEX]=whole
	var far={}
	var lods=raw[0].get("lods",[])
	for i in range(0,lods.size()-1,2):
		var bytes:PackedByteArray=lods[i+1]
		var list=PackedInt32Array()
		list.resize(bytes.size()/2)
		for k in list.size():list[k]=bytes.decode_u16(k*2)
		var less:PackedInt32Array=strip.call(list)
		less.append_array(sheet(n,wide,1 if lods[i]<.006 else 2 if lods[i]<.03 else 4))
		far[lods[i]]=less
	var out=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,bank,[],far)
	out.resource_name=source.resource_name
	return out

# Mast, boom and yard reach into the sail with a rough edge that the old cloth covered.
# Beside a rolled sail it stood there like torn wood: it is planed down to the line of the cloth.
static func plane(points:PackedVector3Array,faces:PackedInt32Array):
	var done={}
	for i in faces:
		if done.has(i):continue
		done[i]=true
		var p=points[i]
		var deep=hem(p)
		if deep<=.004 or deep>.06 or absf(p.z)>.035:continue
		for turn in 3:
			var luff=(p.x+.528-(p.y+.269)*.232)*.973
			var foot=p.y+.269-(p.x+.528)*.047
			var leech=(.600-(p.x+.322)*.77-p.y)*.792
			var least=minf(luff,minf(foot,leech))
			if least<=.0045:break
			var way=Vector2(.973,-.226) if least==luff else Vector2(-.047,.999) if least==foot else Vector2(-.610,-.792)
			p-=Vector3(way.x,way.y,.0)*(least-.004)
		points[i]=p

# Both ends of a row and both edges of the sail are in every distance.
static func sheet(from:int,wide:int,step:int)->PackedInt32Array:
	var columns=[]
	for i in range(0,wide,step):columns.append(i)
	if columns[-1]!=wide-1:columns.append(wide-1)
	var out=PackedInt32Array()
	for c in columns.size()-1:
		for j in range(0,DOWN-1,step):
			var p=from+columns[c]*DOWN+j
			var q=from+columns[c+1]*DOWN+j
			out.append_array([p,q,q+step,p,q+step,p+step])
	return out

# reef_weights.gd has solved how the old faces rise with the boom: the cloth reads it there.
static func lifts(points,tints,faces,across)->PackedFloat32Array:
	var out=PackedFloat32Array()
	out.resize(across.size()*DOWN)
	out.fill(-1.)
	var spots=[]
	for i in across.size():
		for j in DOWN:spots.append(HEAD.lerp(CLEW,across[i]).lerp(TACK.lerp(CLEW,across[i]),float(j)/(DOWN-1)))
	for f in faces:
		var a=Vector2(points[f[0]].x,points[f[0]].y)
		var b=Vector2(points[f[1]].x,points[f[1]].y)
		var c=Vector2(points[f[2]].x,points[f[2]].y)
		var area=(b-a).cross(c-a)
		if absf(area)<.00001:continue
		var low=a.min(b).min(c)-Vector2(.002,.002)
		var top=a.max(b).max(c)+Vector2(.002,.002)
		for i in across.size():
			# A row is a straight line: skip the ones that pass beside this face.
			var head=spots[i*DOWN]
			var foot=spots[i*DOWN+DOWN-1]
			if head.x<low.x or foot.x>top.x or head.y<low.y or foot.y>top.y:continue
			for j in DOWN:
				var k=i*DOWN+j
				if out[k]>=.0:continue
				var p:Vector2=spots[k]
				if p.x<low.x or p.y<low.y or p.x>top.x or p.y>top.y:continue
				var v=(p-a).cross(c-a)/area
				var w=(b-a).cross(p-a)/area
				if v<-.02 or w<-.02 or v+w>1.02:continue
				out[k]=clampf(tints[f[0]].a*(1.-v-w)+tints[f[1]].a*v+tints[f[2]].a*w,.0,1.)
	# The edge between the faces and the ropes takes the value beside it.
	for i in across.size():
		for turn in 2:
			var last=-1.
			for j0 in DOWN:
				var k=i*DOWN+(j0 if turn==0 else DOWN-1-j0)
				if out[k]<.0:out[k]=last
				else:last=out[k]
		for j in DOWN:
			if out[i*DOWN+j]<.0:out[i*DOWN+j]=out[(i-1)*DOWN+j] if i>0 else 1.
	# No corner of the cloth goes up past the masthead when the boom is hauled up (.449).
	for k in out.size():out[k]=maxf(out[k],1.-maxf(.0,HEAD.y-spots[k].y)/.449)
	return out

# How much of the sail a boat shows, for everybody who used to set "reef" alone.
# open 1: all of it. Down to .4 the boom comes up and the sail is shortened, as before.
# Below that the cloth is rolled up along its rope, and at 0 it is a tied bundle.
static func show(sheet0:GeometryInstance3D,open:float):
	if !ready(sheet0):
		sheet0.set_instance_shader_parameter("reef",1.-open)
		return
	var rolled=1.-clampf(open/.4,.0,1.)
	sheet0.set_instance_shader_parameter("reef",(1.-open)*(1.-rolled) if open<.4 else 1.-open)
	sheet0.set_instance_shader_parameter("furl",rolled)

static func ready(sheet0)->bool:
	return sheet0 is MeshInstance3D and sheet0.mesh!=null and sheet0.mesh.has_meta("furls")

# A mast with nothing on it: no roll of cloth and hardly any sail.
static func bare(sheet)->bool:
	if !is_instance_valid(sheet) or !sheet.is_visible_in_tree():return false
	if !ready(sheet):return true
	var lift=sheet.get_instance_shader_parameter("reef")
	var roll=sheet.get_instance_shader_parameter("furl")
	return (lift if lift!=null else .0)>.6 and (roll if roll!=null else .0)<.05

# 1 while nothing of the sail is to be seen from afar, for the mirror of the sea.
static func taken_in(sheet0)->float:
	if !(sheet0 is GeometryInstance3D):return .0
	var a=sheet0.get_instance_shader_parameter("reef")
	var b=sheet0.get_instance_shader_parameter("furl") if ready(sheet0) else null
	return maxf(a if a!=null else .0,b if b!=null else .0)

# One even count from 1 (tied) to 0 (open, with wind in it), or back.
static func furl(sheet0,amount:float):
	if ready(sheet0):sheet0.set_instance_shader_parameter("furl",amount)
	else:sheet0.set_instance_shader_parameter("reef",amount)
