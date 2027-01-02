extends RefCounted

# Build 45, look "grass_far". No per-frame work beyond a few uniforms: the vertex
# shader places, bends, colours and culls every tuft. Follows the meadow setting.
const SHADER=preload("res://turf_rings.gdshader")
const RINGS=[
	{"stride":.40,"side":124,"band":Vector2(0.,25.),"size":1.,"blades":8},
	{"stride":.86,"side":108,"band":Vector2(23.,46.),"size":1.75,"blades":7}]
const SHARED=["spring","turf_sun","sites","site_count","yards","yard_ways","aftermath_map","aftermath_live","aftermath_fade","trample","lay_map"]
var rings=[]

func setup(w):
	for ring in RINGS:
		var surface=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in ring.blades:
			for v in [Vector2(-1.,0.),Vector2(1.,0.),Vector2(.12,1.)]:surface.add_vertex(Vector3(v.x,v.y,k))
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=surface.commit()
		mm.instance_count=ring.side*ring.side
		var buf=PackedFloat32Array()
		buf.resize(mm.instance_count*12)
		for i in mm.instance_count:
			buf[i*12]=1.;buf[i*12+5]=1.;buf[i*12+10]=1.
		mm.buffer=buf
		var mat=ShaderMaterial.new()
		mat.shader=SHADER
		for key in ["field","grain_table","currents","map_grassland"]:mat.set_shader_parameter(key,w.sea_mat.get_shader_parameter(key))
		mat.set_shader_parameter("villages",Vector4(w.BASE.x+2.,w.BASE.y+1.15,w.RED.x-2.,w.RED.y+1.5))
		mat.set_shader_parameter("basin",w.BASIN)
		if w.stage_index>=0 or !w.match_map.is_empty():
			var tint=w.profile.ecology if w.stage_index>=0 else w.match_map.tint
			mat.set_shader_parameter("tint",Vector3(tint[0],tint[1],tint[2]))
		mat.set_shader_parameter("stride",ring.stride)
		mat.set_shader_parameter("side_count",ring.side)
		mat.set_shader_parameter("band",ring.band)
		mat.set_shader_parameter("size",ring.size)
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.material_override=mat
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb=AABB(Vector3(-60,-60,-60),Vector3(120,120,120))
		node.visible=false
		w.add_child(node)
		rings.append([node,mat])

# Where the lens really looks. In play that is the map centre. A scene camera
# leaves the map centre behind, and the grass has to go with the picture.
static func subject(w,g)->Array:
	var home:Vector2=g.centre
	var lens=g.get_viewport().get_camera_3d() if g.is_inside_tree() else null
	if !lens or g.front:return [home,g.distance]
	var eye:Vector3=lens.global_position
	var ray:Vector3=-lens.global_basis.z
	var r:float=w.R+maxf(.3,w.altitude(home))
	var b=eye.dot(ray)
	var gap=b*b-eye.length_squared()+r*r
	var reach=-b-sqrt(gap) if gap>0. else -b
	reach=clampf(reach,2.,34.)
	var p:Vector2=w.coords(eye+ray*reach)
	if p.distance_squared_to(home)<49.:return [home,g.distance]
	return [p,reach]

func sync(w,g,near_blades:float):
	var touring=g.front and g.overflight!=null and g.sight!=null and g.sight.last.is_finite()
	var where=subject(w,g)
	var distance=g.sight.previous_distance if touring else where[1]
	var high=g.settings.video.quality=="High"
	var shown=high and distance<60. and g.climate.state.z<.40 and (touring or !g.front)
	if shown and rings.is_empty():setup(w)
	for ring in rings:
		ring[0].visible=shown
		if !shown:continue
		ring[1].set_shader_parameter("centre",g.sight.last if touring else where[0])
		ring[1].set_shader_parameter("climate",g.climate.state)
		ring[1].set_shader_parameter("near_blades",near_blades)
		for key in SHARED:
			var x=w.sea_mat.get_shader_parameter(key)
			if x!=null:ring[1].set_shader_parameter(key,x)
