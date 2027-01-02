extends RefCounted

# Coastal wildlife is scenery. Each square has one independent stream seeded
# by the map. Only nearby squares are surveyed, and moving the camera never
# restarts a path, changes the gameplay RNG, or advances a second clock.
const TILE=10
const MAX_CRABS=8
const MAX_FISH=3
const WAVE_TIME=.82
const SUNKEN=.235

# Fish keep the existing caudal bend. Shore crabs use the textured
# imported animal and its own joint weights, independent of this stream.
const ShoreCrab=preload("res://shore_crab.gd")
const SKIN="""
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://land_air.gdshaderinc"
varying float gleam;
void vertex(){
	float weight=UV.y;
	float t=INSTANCE_CUSTOM.b*6.2831853;
	float bend=sin(t-4.1*weight);
	float angle=(.03+.49*weight)*bend;
	VERTEX.z+=.076*weight*weight*bend;
	VERTEX.y+=.013*weight*weight*cos(t-4.1*weight);
	NORMAL.xz=normalize(vec2(1.,angle)).x*vec2(NORMAL.x+angle*NORMAL.z,NORMAL.z-angle*NORMAL.x);
	COLOR.rgb*=mix(vec3(.84,.94,1.08),vec3(1.09,1.05,.82),INSTANCE_CUSTOM.a);
	gleam=.5+.5*INSTANCE_CUSTOM.g;
}
void fragment(){
	ALBEDO=COLOR.rgb;
	ROUGHNESS=mix(.53,.19,gleam);
	SPECULAR=.36+.39*gleam;
	EMISSION=COLOR.rgb*(.034+.087*gleam*gleam)+land_air(VERTEX,VIEW,VIEW_MATRIX);
}
"""
# Two soft, broken wave fronts and a short crown of separate drops. Depth
# testing stays on. Both circles sit on the moving local water tangent.
const WASH="""
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
varying float strength;
void vertex(){
	float age=INSTANCE_CUSTOM.r;
	float gain=INSTANCE_CUSTOM.g;
	if(UV.x<1.5){
		float k=clamp((age-UV.x*.126)*1.03,.0,1.);
		VERTEX.xz*=.065+gain*(.53*k-.12*k*k);
		VERTEX.y-=.013*dot(VERTEX.xz,VERTEX.xz);
		strength=smoothstep(.0,.076,k)*(1.-smoothstep(.14,.87,k))*(1.-UV.x*.45);
	}else{
		float k=clamp(age/UV.y,.0,1.);
		VERTEX*=gain*(1.-smoothstep(.69,1.,k));
		VERTEX.xz+=UV2*(.035+.31*gain*k);
		VERTEX.y+=gain*UV.y*1.58*k*(1.-k);
		strength=smoothstep(.0,.047,k)*(1.-smoothstep(.64,1.,k));
	}
	strength*=gain*INSTANCE_CUSTOM.a;
	COLOR.rgb*=mix(vec3(1.),vec3(.29,.41,.69),INSTANCE_CUSTOM.b);
}
void fragment(){
	ALBEDO=COLOR.rgb;
	ALPHA=COLOR.a*strength;
}
"""

# Meshes are constructed once per board. All surfaces use smooth normals,
# indexed geometry, and per-vertex pigments. +X runs along the beach or
# along the fish's spine.
class Form:
	var pos=PackedVector3Array()
	var normal=PackedVector3Array()
	var dye=PackedColorArray()
	var uv=PackedVector2Array()
	var axis=PackedVector2Array()
	var tag=.0
	var weight=.0
	var extra=Vector2.ZERO

	func push(p:Vector3,n:Vector3,c:Color,k:float):
		pos.append(p)
		normal.append(n)
		dye.append(c)
		uv.append(Vector2(tag,k))
		axis.append(extra)

	var indices=PackedInt32Array()
	func tri(a:int,b:int,c:int):
		var face=(pos[b]-pos[a]).cross(pos[c]-pos[a])
		if face.length_squared()<1.e-19:return
		indices.append(a)
		if face.dot(normal[a])>.0:
			indices.append(c)
			indices.append(b)
		else:
			indices.append(b)
			indices.append(c)

	func join(a:int,b:int,n:int):
		for j in n:
			var k=(j+1)%n
			tri(a+j,b+j,a+k)
			tri(a+k,b+j,b+k)

	func pebble(mid:Vector3,r:Vector3,paint:Color,sides=8,steps=4):
		var tone=paint.srgb_to_linear()
		for j in steps+1:
			var phi=PI*(float(j)/steps-.5)
			var start=pos.size()
			for i in sides:
				var turn=TAU*i/sides
				var d=Vector3(cos(phi)*cos(turn),sin(phi),cos(phi)*sin(turn))
				push(mid+d*r,(d/r).normalized(),tone,weight)
			if j>0:join(start-sides,start,sides)

	func stem(a:Vector3,b:Vector3,r:float,end:float,c:Color,from_weight:float,to_weight:float):
		var along=a.direction_to(b)
		var left=along.cross(Vector3.UP if absf(along.y)<.85 else Vector3.RIGHT).normalized()
		var right=along.cross(left)
		var lean=(r-end)/maxf(.001,a.distance_to(b))
		var tone=c.srgb_to_linear()
		var start=pos.size()
		for j in 2:
			for i in 6:
				var u=TAU*i/6.
				var d=left*cos(u)+right*sin(u)
				push((b if j else a)+d*(end if j else r),(d+along*lean).normalized(),tone,to_weight if j else from_weight)
		join(start,start+6,6)
		for j in range(1,5):
			tri(start,start+j,start+j+1)
			tri(start+6,start+6+j,start+7+j)

	func flex(x:float)->float:
		return clampf((.086-x)*2.97,.0,1.)

	func fin(a:Vector3,b:Vector3,c:Vector3,paint:Color):
		# Different normals on the two faces preserve the glint when the
		# body rolls through the light and the thin fin turns edge on.
		var n=(b-a).cross(c-a).normalized()
		for side in [1.,-1.]:
			var start=pos.size()
			push(a,side*n,Color("27708b").srgb_to_linear(),flex(a.x))
			push(b,side*n,paint.srgb_to_linear(),flex(b.x))
			push(c,side*n,paint.lightened(.11).srgb_to_linear(),flex(c.x))
			tri(start,start+1,start+2)

	func minnow():
		tag=8.
		# Each station is x, centre height, vertical and lateral radius.
		# Thick shoulders, a narrow peduncle and an asymmetric forked tail.
		var spine=[Vector4(.201,.003,.001,.001),Vector4(.176,.003,.035,.023),
			Vector4(.124,.003,.057,.040),Vector4(.072,.004,.067,.048),
			Vector4(.023,.002,.064,.043),Vector4(-.033,.0,.054,.034),
			Vector4(-.089,.001,.036,.023),Vector4(-.135,.002,.019,.011),
			Vector4(-.159,.006,.014,.006)]
		var palette=[]
		for dye0 in ["11455a","168491","65c9c4","fff2c6","f8dfa7","e9f4e3","fff4d5","e9f4e3","f8dfa7","fff2c6","65c9c4","168491"]:
			palette.append(Color(dye0).srgb_to_linear())
		for j in spine.size():
			var base=pos.size()
			var s=spine[j]
			var a=spine[maxi(0,j-1)]
			var b=spine[mini(spine.size()-1,j+1)]
			for i in 12:
				var u=TAU*i/12.
				var c=cos(u)
				var d=sin(u)
				var lean=((b.z-a.z)*c*c+(b.w-a.w)*d*d)/(a.x-b.x)
				var n=Vector3(lean,c*.80,d).normalized()
				var tone=palette[i]
				if (i==2 or i==10) and (j==2 or j==5 or j==6):tone=tone.darkened(.44)
				push(Vector3(s.x,s.y+c*s.z,d*s.w),n,tone,flex(s.x))
			if j>0:join(base-12,base,12)
		var rear=Vector3(-.125,.002,.0)
		var notch=Vector3(-.201,.008,.0)
		fin(rear,Vector3(-.254,.088,.0),notch,Color("ffb64b"))
		fin(rear,Vector3(-.240,-.067,.0),notch,Color("e58738"))
		fin(Vector3(.080,.044,.0),Vector3(-.007,.111,.0),Vector3(-.087,.024,.0),Color("54b4a1"))
		fin(Vector3(-.012,-.037,.0),Vector3(-.085,-.067,.0),Vector3(-.088,-.024,.0),Color("f7b348"))
		for side in [-1.,1.]:
			var eye=Vector3(.145,.012,side*.034)
			pebble(eye,Vector3(.014,.014,.006),Color("ffd491"),7,4)
			pebble(eye+Vector3(.002,.0,side*.004),Vector3(.010,.010,.005),Color("102432"),7,4)
			fin(Vector3(.102,-.006,side*.045),Vector3(.036,-.018,side*.103),Vector3(.034,-.020,side*.036),Color("ffcd75"))
			stem(Vector3(.113,.025,side*.037),Vector3(.104,-.027,side*.040),.003,.002,Color("276570"),.0,.0)

	func splash():
		for j in 2:
			tag=float(j)
			var start=pos.size()
			for i in 48:
				var u=TAU*i/48.
				var d=Vector3(cos(u),.0,sin(u))
				var r=1.+.026*sin(3.*u)+.036*sin(7.*u+j)
				var strength=.30+.47*smoothstep(-.49,.62,cos(5.*u+j)+.5*sin(9.*u))
				for k in 3:
					push(d*(r+(k-1)*.067),Vector3.UP,Color(.76,.97,1.,strength if k==1 else 0.),.0)
			for i in 48:
				var a=start+3*i
				var b=start+3*((i+1)%48)
				for k in 2:
					tri(a+k,b+k,a+k+1)
					tri(a+k+1,b+k,b+k+1)
		tag=2.
		for i in 8:
			var u=i*2.39
			weight=.23+.28*absf(sin(i*1.17))
			extra=Vector2(cos(u),sin(u))*(.55+.41*cos(i*.89))
			var r=.006+.005*absf(sin(1.63*i+.35))
			pebble(Vector3.ZERO,Vector3(r,r*1.67,r),Color("cdfaff"),5,3)

	func build(kind:int,paint:ShaderMaterial)->ArrayMesh:
		match kind:
			1:minnow()
			2:splash()
		var a=[]
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=pos
		a[Mesh.ARRAY_NORMAL]=normal
		a[Mesh.ARRAY_COLOR]=dye
		a[Mesh.ARRAY_TEX_UV]=uv
		if kind==2:a[Mesh.ARRAY_TEX_UV2]=axis
		a[Mesh.ARRAY_INDEX]=indices
		var result=ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		result.surface_set_material(0,paint)
		return result

var g
var w
var crabs:MultiMesh
var crab_art
var beds=[]          # [crabs, their look], eight in each
var rich=false       # the shared maps have more of everything, and it is seen from further away
var fish:MultiMesh
var foam:MultiMesh
var crab_count=0
var fish_count=0
var ring_count=0
var last_time=-1.
var last_splash=-10.
var cache={}
var near=[]
var anchor=Vector2i(-200,-200)
var stream=RandomNumberGenerator.new()

func _material(code:String)->ShaderMaterial:
	var paint=ShaderMaterial.new()
	paint.shader=Shader.new()
	paint.shader.code=code
	return paint

func _batch(form:Mesh,capacity:int,label:String,surface:Material=null)->MultiMesh:
	var pool=MultiMesh.new()
	pool.transform_format=MultiMesh.TRANSFORM_3D
	pool.use_custom_data=true
	pool.mesh=form
	pool.instance_count=capacity
	pool.visible_instance_count=0
	var node=MultiMeshInstance3D.new()
	node.name=label
	node.multimesh=pool
	if surface:node.material_override=surface
	node.extra_cull_margin=.58
	if label=="Water crowns":node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.board.add_child(node)
	return pool

func _init(game):
	g=game
	w=g.world
	rich=!w.match_map.is_empty()
	var paint=_material(SKIN)
	crab_art=ShoreCrab.new(g)
	crabs=_batch(crab_art.mesh,MAX_CRABS,"Sand crabs",crab_art.paint)
	beds=[[crabs,crab_art]]
	for i in 2 if rich else 0:
		var art=ShoreCrab.new(g)
		beds.append([_batch(art.mesh,MAX_CRABS,"Sand crabs",art.paint),art])
	fish=_batch(Form.new().build(1,paint),fish_room(),"Leaping fish")
	foam=_batch(Form.new().build(2,_material(WASH)),fish_room()*2,"Water crowns")
	w.changed_land.connect(_reshaped)

func fish_room()->int:return 9 if rich else MAX_FISH

func prime(stack:Node3D):
	# Borrow the same meshes for the hidden loading-frame pass. Do not
	# change visible counts or clocks on the real batches.
	_survey(Vector2i((w.BASE/TILE).round()))
	for pool in [crabs,fish,foam]:
		var probe=MultiMesh.new()
		probe.transform_format=MultiMesh.TRANSFORM_3D
		probe.use_custom_data=true
		probe.mesh=pool.mesh
		probe.instance_count=1
		probe.set_instance_transform(0,Transform3D.IDENTITY)
		probe.set_instance_custom_data(0,Color(.14,ShoreCrab.STRIDE if pool==crabs else .46,.38,.84))
		var node=MultiMeshInstance3D.new()
		node.multimesh=probe
		if pool==crabs:node.material_override=crab_art.paint
		node.position=Vector3(.0,.13,-2.16)
		if pool==foam:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stack.add_child(node)

# Terrain samples use the same half-metre chart as the rendered globe.
# Beach positions follow the exposed vertices (underwater terrain is
# clipped to sea level in the vertex shader). Each pair of triangles
# shares its northeast to southwest edge. A bilinear height would leave
# the toes floating above the sloping bank at its waterline.
func _ground(p:Vector2)->Vector3:
	var x=floori(p.x*2.)
	var y=floori(p.y*2.)
	var fx=p.x*2.-x
	var fy=p.y*2.-y
	var a=maxf(.0,w.raw(x,y))
	var b=maxf(.0,w.raw(x+1,y))
	var c=maxf(.0,w.raw(x,y+1))
	var d=maxf(.0,w.raw(x+1,y+1))
	var h=a+(b-a)*fx+(c-a)*fy if fx+fy<=1. else d+(b-d)*(1.-fy)+(c-d)*(1.-fx)
	return Vector3(h,2.*lerpf(b-a,d-c,fy),2.*lerpf(c-a,d-b,fx))

func _beach(a:Vector2,b:Vector2,ha:float,hb:float,aim:float):
	if ha>hb:return _beach(b,a,hb,ha,aim)
	var p=a.lerp(b,clampf((aim-ha)/(hb-ha),.0,1.))
	for i in 4:
		var h:float=w.altitude(p)
		if absf(h-aim)<.034:break
		if h>aim:b=p
		else:a=p
		p=(b+a)*.5
	var mid=_ground(p)
	var front=Vector2(mid.y,mid.z)
	var grade=front.length()
	if grade<.086 or grade>.89 or mid.x<.117 or mid.x>.40:return null
	var dry=front/grade
	if w.altitude(p-dry*1.22)>.045:return null
	var axis=Vector2(dry.y,-dry.x)
	var reach=stream.randf_range(.57,1.15)
	# Fit two ends to the same contour. Test the interior too so the
	# animal never sidesteps over a dry spur or through the inlet.
	for attempt in 2:
		var first=p-axis*reach
		var last=p+axis*reach
		first+=dry*clampf((aim-w.altitude(first))/grade,-.27,.27)
		last+=dry*clampf((aim-w.altitude(last))/grade,-.27,.27)
		var ctrl=2.*p-(first+last)*.5
		var valid=true
		for j in 7:
			var u=j/6.
			var check=first.lerp(ctrl,u).lerp(ctrl.lerp(last,u),u)
			var ground0=_ground(check)
			if ground0.x<.106 or ground0.x>.45 or w.altitude(check)<.086 or Vector2(ground0.y,ground0.z).length_squared()>1.05:
				valid=false
				break
		if valid:
			# Adult and younger shells use the same authored mesh.
			var scale0=stream.randf_range(.51,.705)
			var metric=Vector2(cos(p.y/w.R),1.)
			var length0=((first-p)*metric).length()+((last-p)*metric).length()
			# Complete stride cycles keep all eight tips down at rest.
			var strides=maxi(4,roundi(length0/(ShoreCrab.STRIDE*scale0)))
			var dash=maxf(strides/5.20,clampf(length0*stream.randf_range(2.45,3.10),1.81,6.52))
			var period=dash*2.+stream.randf_range(3.21,7.63)
			return {"p":p,"a":first,"b":last,"ctrl":ctrl,"period":period,"dash":dash,
				"rest":(period-dash*2.)*stream.randf_range(.24,.76),
				"offset":period*stream.randf(),"strides":strides,"stride":length0/strides/scale0,
				"size":scale0,"pigment":stream.randf(),"rate":stream.randf_range(.24,.49)}
		reach*=.62
	return null

func _leap(p:Vector2,period:float,offset:float):
	var course=Vector2.from_angle(stream.randf_range(.0,TAU))
	var span=stream.randf_range(1.12,1.84)
	var step0=course*span
	step0.x/=cos(p.y/w.R)
	if absf(p.x)+absf(step0.x)*.83>w.span*.5-.5:return null
	var a=p-step0*.5
	var b=p+step0*.5
	for u in [-.14,.20,.5,.80,1.14]:
		if w.altitude(a.lerp(b,u))>-.67:return null
	var height=stream.randf_range(.32,.68)
	return {"p":p,"a":a,"b":b,"course":course,"span":span,"period":period,
		"offset":offset,"height":height,"duration":sqrt(8.*height/9.81),
		"size":stream.randf_range(.58,.82),"pigment":stream.randf(),
		"roll":stream.randf_range(-.59,.59)}

func sample(cell:Vector2i)->Dictionary:
	# A fixed order per cell keeps this independent of how fast the camera
	# arrived. Distant sea gets a lower rate than waters around the village.
	var key=Vector2(cell)*TILE
	var result={"anchor":key,"crab":null,"fish":[],"more":[]}
	if absf(key.x)>w.span*.5-6. or absf(key.y)>w.latitude_cap-2.:return result
	stream.seed=hash(Vector3i(cell.x,cell.y,w.layout))
	var base=cell*TILE-Vector2i(4,4)
	var deep=[]
	var land=[]
	var row=PackedFloat32Array()
	row.resize(5)
	var prior=.0
	for j in 5:
		for i in 5:
			var p=base+2*Vector2i(i,j)
			var h:float=w.raw(p.x*2,p.y*2)
			if h<-.84:deep.append(Vector2(p))
			if i>0 and minf(prior,h)<.095 and maxf(prior,h)>.213:
				land.append([Vector2(p)-Vector2(2.,.0),Vector2(p),prior,h])
			if j>0 and minf(row[i],h)<.095 and maxf(row[i],h)>.213:
				land.append([Vector2(p)-Vector2(.0,2.),Vector2(p),row[i],h])
			row[i]=h
			prior=h
	if !land.is_empty():
		var start=stream.randi_range(0,land.size()-1)
		for j in mini(land.size(),6):
			var edge=land[(j+start)%land.size()]
			var walk=_beach(edge[0],edge[1],edge[2],edge[3],stream.randf_range(.173,.258))
			if walk!=null:
				result.crab=walk
				break
	if !deep.is_empty():
		var period=stream.randf_range(31.,49.) if !land.is_empty() else stream.randf_range(49.,72.)
		var offset=stream.randf()*period
		var first=stream.randi_range(0,deep.size()-1)
		for i in mini(deep.size(),6):
			var where=deep[(first+i)%deep.size()]
			var leap=_leap(where,period,offset)
			if leap!=null:
				result.fish.append(leap)
				if result.fish.size()>=2:break
				offset=fposmod(offset+stream.randf_range(.34,.67)*period,period)
	if rich:crowd(result,land,deep)
	return result

# A whole family on every beach, and a shoal that leaps one after the other.
func crowd(result,land,deep):
	for j in 14 if !land.is_empty() else 0:
		if result.more.size()>=5:break
		var edge=land[stream.randi_range(0,land.size()-1)]
		var walk=_beach(edge[0],edge[1],edge[2],edge[3],stream.randf_range(.165,.30))
		if walk!=null and result.more.all(func(c):return c.p.distance_squared_to(walk.p)>.30):
			walk.size*=stream.randf_range(1.,1.14)
			result.more.append(walk)
	if deep.is_empty() or stream.randf()<.35:return
	var where=deep[stream.randi_range(0,deep.size()-1)]
	var period=stream.randf_range(17.,29.)
	var offset=stream.randf()*period
	for j in 9:
		if result.fish.size()>=6:break
		var leap=_leap(where+Vector2(stream.randf_range(-1.5,1.5),stream.randf_range(-1.5,1.5)),period,fposmod(offset+j*.46,period))
		if leap==null:continue
		leap.height*=1.5
		leap.duration=sqrt(8.*leap.height/9.81)
		leap.size*=1.3
		result.fish.append(leap)

func _reshaped(area:Rect2i):
	# Edit bounds are in half-metre cells. Keep unaffected coastal paths.
	var changed=Rect2(Vector2(area.position)*.5,Vector2(area.size)*.5).grow(6.6)
	for cell in cache.keys():
		if changed.has_point(Vector2(cell)*TILE):
			cache.erase(cell)
			anchor=Vector2i(-200,-200)

func _survey(cell:Vector2i):
	if cell==anchor:return
	anchor=cell
	near.clear()
	# Bound retained coast data even during long, free-camera games.
	for old in cache.keys():
		if maxi(absi(old.x-cell.x),absi(old.y-cell.y))>4:cache.erase(old)
	for ring in 3:
		for i in range(-ring,ring+1):
			for j in range(-ring,ring+1):
				if maxi(absi(i),absi(j))!=ring:continue
				var at=cell+Vector2i(i,j)
				if !cache.has(at):cache[at]=sample(at)
				var info=cache[at]
				if info.crab!=null or !info.fish.is_empty() or !info.more.is_empty():near.append(info)

# A small frustum margin admits the whole animal before any limbs are
# visible. Depth testing handles nearer banks, crew and objects.
func _scuttle(c,t:float,weight:float):
	if crab_count>=MAX_CRABS*beds.size():return
	var age=fposmod(t+c.offset,c.period)
	var u=smoothstep(.0,c.dash,age)-smoothstep(c.dash+c.rest,2.*c.dash+c.rest,age)
	var s:Vector2=c.a.lerp(c.ctrl,u)
	var e:Vector2=c.ctrl.lerp(c.b,u)
	var p=s.lerp(e,u)
	var b:Basis=w.frame(p)
	if !g.cam.is_position_in_frustum(b.y*(w.R+.23)-g.cam.global_basis.z*.78):return
	var ground0=_ground(p)
	var dry=smoothstep(.047,.105,w.altitude(p))*(1.-smoothstep(.42,.64,ground0.x))
	var alive=weight*dry
	if alive<.003:return
	var k=cos(p.y/w.R)
	# Average across the spread of the feet instead of tipping the
	# shell abruptly whenever its centre passes a grid line.
	var dx=Vector2(.162*c.size/k,.0)
	var dz=Vector2(.0,.113*c.size)
	var east=_ground(p+dx).x
	var west=_ground(p-dx).x
	var south=_ground(p+dz).x
	var north=_ground(p-dz).x
	var gx=(east-west)/(.324*c.size)
	var gz=(south-north)/(.226*c.size)
	var support=clampf((east+west+south+north)*.25-ground0.x,-.018,.018)
	var up=(b.y-b.x*gx-b.z*gz).normalized()
	var along=e-s
	var right=(b.x*(along.x*k)+b.z*along.y).slide(up).normalized()
	var basis=Basis(right,up,right.cross(up)).scaled_local(Vector3.ONE*c.size)
	var anchor0=b.y*(w.R+ground0.x+.68*support)
	var root=anchor0-b.y*(.0011+SUNKEN*c.size*(1.-alive))
	var gait=fposmod(u*c.strides,1.)
	var bed=beds[crab_count/MAX_CRABS]
	bed[0].set_instance_transform(crab_count%MAX_CRABS,Transform3D(basis,root))
	bed[1].pose(self,bed[0],crab_count%MAX_CRABS,c,age,t,gait,anchor0,basis,up)
	crab_count+=1

func _crown(p:Vector2,age:float,t:float,gain:float,strength:float):
	if age<.0 or age>=WAVE_TIME or ring_count>=foam.instance_count:return
	var b:Basis=w.frame(p)
	var v=b.y*w.R
	var h:float=w.altitude(p)
	if h>-.26:return
	var centre:float=g.water.surface(v,h,t)
	var x=b.x*.19
	var z=b.z*.19
	var dx:float=g.water.surface(v+x,h,t)-g.water.surface(v-x,h,t)
	var dz:float=g.water.surface(v+z,h,t)-g.water.surface(v-z,h,t)
	var up=(b.y-(b.x*dx+b.z*dz)/.38).normalized()
	var right=b.x.slide(up).normalized()
	var stance=Basis(right,up,right.cross(up))
	foam.set_instance_transform(ring_count,Transform3D(stance,v+b.y*(centre+.011)))
	foam.set_instance_custom_data(ring_count,Color(age/WAVE_TIME,gain,g.climate.state.x,strength))
	ring_count+=1

func _jump(j,t:float,weight:float):
	var dt=fposmod(t+j.offset+.31,j.period)-.31
	if dt>j.duration+WAVE_TIME or dt<-.30:return
	if !g.cam.is_position_in_frustum(w.up(j.p)*(w.R+.27)-g.cam.global_basis.z*2.7):return
	# The two ends must still be deep enough after a bridge or a spell.
	var h0:float=w.altitude(j.a)
	var h1:float=w.altitude(j.b)
	var depth=-maxf(maxf(h0,h1),w.altitude(j.p))
	var amount=weight*smoothstep(.19,.62,depth)
	if amount<.002:return
	var u:float=dt/j.duration
	if u>-.32 and u<1.32:
		if fish_count>=fish.instance_count:return
		var p:Vector2=j.a.lerp(j.b,u)
		var b:Basis=w.frame(p)
		var y0:float=g.water.level(j.a,t-dt)
		var y1:float=g.water.level(j.b,t-dt+j.duration)
		# Ballistic arc between the moving surfaces. The fish follows
		# the derivative nose first, including its submerged lead-in.
		var y=lerpf(y0,y1,u)+4.*j.height*u*(1.-u)
		var velocity=(y1-y0+4.*j.height*(1.-2.*u))/j.span
		var forward=(b.x*j.course.x+b.z*j.course.y+b.y*velocity).normalized()
		var side=forward.cross(b.y).normalized()
		var turn=Basis(forward,side.cross(forward),side).rotated(forward,j.roll*sin(u*PI))
		var pos=b.y*(w.R+y-.78*(1.-amount))
		var highlight=smoothstep(-.05,.32,u)*(1.-smoothstep(.64,1.05,u))
		fish.set_instance_transform(fish_count,Transform3D(turn.scaled_local(Vector3.ONE*j.size),pos))
		fish.set_instance_custom_data(fish_count,Color(.0,highlight,fposmod(dt*5.25+j.pigment,1.),j.pigment))
		fish_count+=1
	var spray=smoothstep(.70,1.,amount)
	if spray<.001:return
	_crown(j.a,dt+.03,t,.66,spray)
	var landing=dt-j.duration+.041
	_crown(j.b,landing,t,.98,spray)
	if landing<.0 or landing>=.18 or amount<.91 or g.front or g.state!="play":return
	if last_time<.0 or t-last_time<=landing or t-last_time>.21 or t-last_splash<10.:return
	var point=w.up(j.b)*w.R
	if point.distance_squared_to(g.cam.position)>174. or !g.cam.is_position_in_frustum(point):return
	last_splash=t
	g.mixbus.spot("minnow",j.b,.113,2.4,-8844)

func render():
	var t:float=g.flytime if g.front else g.elapsed+clampf(g.step_bank,.0,.024999)
	var eye:Vector3=g.cam.position
	var cold:float=g.climate.state.z
	var rain:float=g.climate.state.w
	crab_count=0
	fish_count=0
	ring_count=0
	if (cold<.81 or rich) and eye.length()<w.R+(46. if rich else 30.):
		var ray:Vector3=-g.cam.global_basis.z
		var closest=-eye.dot(ray)
		var disc=w.R*w.R-eye.length_squared()+closest*closest
		var pt:Vector2=w.coords(eye+ray*(closest-sqrt(maxf(.0,disc))))
		_survey(Vector2i((pt/TILE).round()))
		var fair=1.-smoothstep(.44,.81,cold)
		var storm=smoothstep(.53,1.,rain)
		for info in near:
			var d2=pt.distance_squared_to(info.anchor)
			if d2>=400.:continue
			var centre=w.up(info.anchor)*w.R
			var range2=eye.distance_squared_to(centre)
			if range2>(2200. if rich else 961.) or (centre-eye).dot(ray)<-6.:continue
			var weight=wariness(d2,range2)
			# Fish leap in a cold sea too, on these maps.
			var alive=weight if rich else weight*fair
			weight*=fair
			if alive<.002:continue
			if info.crab!=null and storm<.999:
				_scuttle(info.crab,t,weight*(1.-storm))
			for c in info.more:
				if weight>.02 and storm<.999:_scuttle(c,t,weight*(1.-storm))
			for leap in info.fish:
				_jump(leap,t,alive*(1.-storm*smoothstep(.28,.65,leap.pigment)))
	for i in beds.size():
		var here=clampi(crab_count-i*MAX_CRABS,0,MAX_CRABS)
		if here>0:beds[i][1].submit()
		if beds[i][0].visible_instance_count!=here:beds[i][0].visible_instance_count=here
	if fish.visible_instance_count!=fish_count:fish.visible_instance_count=fish_count
	if foam.visible_instance_count!=ring_count:foam.visible_instance_count=ring_count
	last_time=t

func wariness(d2:float,range2:float)->float:
	if rich:return (1.-smoothstep(300.,400.,d2))*(1.-smoothstep(1300.,2200.,range2))
	return (1.-smoothstep(220.,400.,d2))*(1.-smoothstep(506.,961.,range2))
