extends RefCounted

# Screen-door opacity for opaque, multi-part foreground objects. All
# surfaces in the silhouette share one screen-space sample, so a fading
# roof cannot accidentally expose all the internal framing underneath.
# Retain the depth of the surviving pixels, including lens defocus.
# This shader variant only draws on the brief transition. Ordinary
# scenery, full clears, particles and bloom keep their own render paths.
const OPEN="""instance uniform float sight_cut : instance_index(12) = 0.0;
void fragment(){
	vec2 cut_pixel=floor(FRAGCOORD.xy);
	// Keep one threshold per screen pixel across all meshes. Stagger
	// the phase in small cells, so the half-size focus pass does not
	// resolve a repeating grid in the translucent sail.
	vec2 cut_tile=floor(cut_pixel/3.0);
	vec3 cut_seed=fract(cut_tile.xyx*.1031);
	cut_seed+=dot(cut_seed,cut_seed.yzx+33.33);
	float cut_phase=fract((cut_seed.x+cut_seed.y)*cut_seed.z);
	float cut_mask=fract(52.982*fract(dot(cut_pixel,vec2(.06711056,.00583715)))+.49*cut_phase);
	// Negative coverage affects only the orthographic sun cascades.
	// The game camera is perspective; it keeps native translucent
	// blending where a protected actor prevents lens defocus.
	if(cut_mask<abs(sight_cut) && (sight_cut>0.0 || PROJECTION_MATRIX[3].w>0.5))discard;
"""
const TIMBER="""shader_type spatial;
render_mode cull_disabled;
#include "res://land_air.gdshaderinc"
void fragment(){
	ALBEDO=COLOR.rgb;
	ROUGHNESS=.86;
	EMISSION+=land_air(VERTEX,VIEW,VIEW_MATRIX);
}
"""
const PARAMS=["map","dye","detail","peak_stone","leaf","sight_mask","red","banner","hull","yard","structure","mineral","species","look_groves","look_snow","echo","rich","climate","time","read","crowd","tall","lived","alive"]
var shaders={}
var paints={}

func make(paint):
	if paints.has(paint):return paints[paint]
	var source
	var text
	if paint is ShaderMaterial:
		source=paint.shader
		if !source:return null
		var shader_name=source.resource_path.get_file()
		if shader_name not in ["landscape.gdshader","canopy.gdshader","team.gdshader","canvas.gdshader","lookout_wood.gdshader","bow_stave.gdshader","scaffold.gdshader","gear.gdshader","dye_cloth.gdshader","house_cloth.gdshader","pennon.gdshader","dye_bath.gdshader","room.gdshader","timber.gdshader"]:return null
		text=source.code
	elif paint is StandardMaterial3D and paint.vertex_color_use_as_albedo:
		text=TIMBER
	else:return null
	if !shaders.has(source):
		# Derive only from this project's known opaque shaders. Keep
		# their wind, deformation, lighting and texture paths identical.
		var opening=text.find("void fragment()")
		if opening<0:return null
		var body=text.find("{",opening)
		if body<0:return null
		var shader=Shader.new()
		shader.code=text.left(opening)+OPEN+text.substr(body+1)
		shaders[source]=shader
	var coat=ShaderMaterial.new()
	coat.shader=shaders[source]
	var climate=false
	var clock=false
	if source:
		coat.next_pass=paint.next_pass
		# Crown controls are declared in the shared wind include.
		if (source.resource_path.ends_with("landscape.gdshader") or source.resource_path.ends_with("canopy.gdshader")) and paint.get_shader_parameter("leaf"):
			var shape=paint.get_shader_parameter("crown_shape")
			if shape!=null:coat.set_shader_parameter("crown_shape",shape)
		for p in PARAMS:
			if text.find(" "+p+";")<0 and text.find(" "+p+":")<0 and text.find(" "+p+"=")<0:continue
			var data=paint.get_shader_parameter(p)
			if data!=null:coat.set_shader_parameter(p,data)
			if p=="climate":climate=true
			if p=="time":clock=true
	var result=[coat,paint,climate,clock]
	paints[paint]=result
	return result

func remove(mesh):
	if !mesh.has_meta("sight_switch"):return
	var saved=mesh.get_meta("sight_switch")
	if mesh.material_override==saved[1][0]:
		mesh.set_instance_shader_parameter("sight_cut",null)
		mesh.material_override=saved[0]
	mesh.remove_meta("sight_switch")

func apply(mesh,amount,base=.0,shadows=false):
	if amount<=.0001 or amount>=.9999 or !(mesh is MeshInstance3D) or !mesh.mesh or mesh.mesh.get_surface_count()!=1:
		remove(mesh)
		mesh.transparency=lerpf(base,1.,amount)
		return
	var current=null
	if mesh.has_meta("sight_switch"):
		current=mesh.get_meta("sight_switch")[1]
		if mesh.material_override!=current[0]:
			mesh.remove_meta("sight_switch")
			current=null
	if !current:
		current=make(mesh.get_active_material(0))
		if !current:
			mesh.transparency=lerpf(base,1.,amount)
			return
		mesh.set_meta("sight_switch",[mesh.material_override,current,.0 if shadows else amount])
		mesh.material_override=current[0]
	else:mesh.get_meta("sight_switch")[2]=.0 if shadows else amount
	if current[2]:current[0].set_shader_parameter("climate",current[1].get_shader_parameter("climate"))
	if current[3]:current[0].set_shader_parameter("time",current[1].get_shader_parameter("time"))
	mesh.transparency=lerpf(base,1.,amount) if shadows else base
	mesh.set_instance_shader_parameter("sight_cut",-amount if shadows else amount)

# Bring the same opaque and shadow paths on screen while the loading
# picture covers the viewport. Keep the shaders, never the temporary mesh
# or its paint, between boards. This performs no simulation.
func preview(frame,source):
	var input
	if source=="timber":
		input=StandardMaterial3D.new()
		input.vertex_color_use_as_albedo=true
	else:
		input=ShaderMaterial.new()
		input.shader=load("res://"+source+".gdshader")
	var sample=make(input)
	paints.erase(input)
	if !sample:return null
	var panel=MeshInstance3D.new()
	var cube=BoxMesh.new()
	cube.size=Vector3.ONE*.2
	panel.mesh=cube
	panel.material_override=sample[0]
	frame.add_child(panel)
	panel.position=Vector3(0,0,-2.)
	panel.set_instance_shader_parameter("sight_cut",.61)
	var native=MeshInstance3D.new()
	native.mesh=cube
	native.material_override=input
	native.position.y=.36
	panel.add_child(native)
	native.transparency=.4
	return panel
