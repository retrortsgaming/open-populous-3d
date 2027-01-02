extends RefCounted
# Every shader that first appears in the middle of a fight, drawn once behind
# the loading screen with the vertex layout and pass it has in play. The
# pipelines belong to the shader, so the nodes can go again after one frame.
#
# One row for each pairing of shader and layout that a spell brings in fresh.
const KIT=preload("res://spells/spell_kit.gd")
# Layouts, as bits of Mesh.ArrayFormat. CARD is an engine primitive.
const CARD=0
const PLAIN=Mesh.ARRAY_FORMAT_VERTEX
const SHELL=Mesh.ARRAY_FORMAT_VERTEX|Mesh.ARRAY_FORMAT_NORMAL|Mesh.ARRAY_FORMAT_TANGENT|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2
const DYED=Mesh.ARRAY_FORMAT_VERTEX|Mesh.ARRAY_FORMAT_NORMAL|Mesh.ARRAY_FORMAT_TANGENT|Mesh.ARRAY_FORMAT_COLOR|Mesh.ARRAY_FORMAT_TEX_UV
const LEAF=Mesh.ARRAY_FORMAT_VERTEX|Mesh.ARRAY_FORMAT_TEX_UV
const HERB=Mesh.ARRAY_FORMAT_VERTEX|Mesh.ARRAY_FORMAT_NORMAL|Mesh.ARRAY_FORMAT_TEX_UV
const FORK=HERB|Mesh.ARRAY_FORMAT_TEX_UV2
# Instancing: none, own data, colour and own data, or places only.
const ONE=0
const DATA=1
const BOTH=2
const MANY=3
const ROWS=[
	[preload("res://ember.gdshader"),CARD,DATA],
	[preload("res://glint.gdshader"),CARD,ONE],
	[preload("res://ritual.gdshader"),PLAIN,ONE],
	[preload("res://invocation.gdshader"),PLAIN,ONE],
	[preload("res://renewal.gdshader"),PLAIN,ONE],
	[preload("res://pressure_front.gdshader"),PLAIN,ONE],
	[preload("res://vow.gdshader"),PLAIN,ONE],
	[preload("res://spell_haze.gdshader"),CARD,MANY],
	[preload("res://storm_shade.gdshader"),PLAIN,ONE],
	[preload("res://funnel.gdshader"),PLAIN,ONE],
	[preload("res://spindrift.gdshader"),PLAIN,ONE],
	[preload("res://storm.gdshader"),CARD,MANY],
	[preload("res://tempest_glow.gdshader"),PLAIN,ONE],
	[preload("res://breaker.gdshader"),PLAIN,ONE],
	[preload("res://collapse_skin.gdshader"),SHELL,ONE],
	[preload("res://osprey_wake.gdshader"),CARD,MANY],
	[preload("res://shimmer.gdshader"),LEAF,ONE],
	[preload("res://bolt_thread.gdshader"),DYED,ONE],
	[preload("res://spells/b_puff.gdshader"),CARD,BOTH],
	[preload("res://spells/b_spark.gdshader"),CARD,BOTH],
	[preload("res://spells/b_home.gdshader"),CARD,BOTH],
	[preload("res://spells/b_rock.gdshader"),PLAIN,BOTH],
	[preload("res://spells/b_ground.gdshader"),PLAIN,ONE],
	[preload("res://spells/b_cone.gdshader"),PLAIN,ONE],
	[preload("res://spells/b_bolt.gdshader"),DYED,ONE],
	[preload("res://spells/b_flag.gdshader"),PLAIN,ONE],
	[preload("res://spells/b_swarm.gdshader"),CARD,MANY],
	[preload("res://spells/whirl.gdshader"),CARD,ONE],
	# First used by a caldera, a casting hand, a swarm, a healer, a gate, a vigil or a fire.
	[preload("res://vent_fury.gdshader"),PLAIN,ONE],
	[preload("res://palm_arc.gdshader"),PLAIN,ONE],
	[preload("res://meteor.gdshader"),CARD,ONE],
	[preload("res://omen_motes.gdshader"),CARD,MANY],
	[preload("res://hornets.gdshader"),CARD,MANY],
	[preload("res://salve.gdshader"),CARD,ONE],
	[preload("res://beacon.gdshader"),CARD,ONE],
	[preload("res://slack_wall.gdshader"),LEAF,ONE],
	[preload("res://vigil_beam.gdshader"),CARD,ONE],
	[preload("res://vigil_mote.gdshader"),CARD,MANY],
	[preload("res://embers.gdshader"),CARD,MANY],
	[preload("res://flame_tongue.gdshader"),CARD,MANY],
	[preload("res://smoke_column.gdshader"),CARD,MANY],
	# A dye house a player builds in the middle of a match.
	[preload("res://dye_cloth.gdshader"),SHELL,ONE],
	[preload("res://dye_bath.gdshader"),SHELL,ONE],
	# The first lodge that is expanded, and the washing of a new house.
	[preload("res://house_cloth.gdshader"),FORK,ONE],
]
# Only for looks that are switched on. The other spells of the book warm
# themselves (warm() in spells/b_stage.gd).
const LOOKS=[
	["gale",preload("res://spells/gale_funnel.gdshader"),CARD,ONE],
	["gale",preload("res://spells/gale_shadow.gdshader"),LEAF,ONE],
	["gale",preload("res://spells/gale_lens.gdshader"),LEAF,ONE],
	["gale",preload("res://spells/gale_bits.gdshader"),HERB,BOTH],
	["bloom",preload("res://spells/plants.gdshader"),HERB,BOTH],
	["ward",preload("res://spells/shell.gdshader"),CARD,ONE],
	["skyfire",preload("res://spells/bolt.gdshader"),FORK,ONE],
]
static var plates={}
# The engine writes one shader for every set of switches of its own material
# and drops it with the last user. Rally's flag pole cost 1.2 s on its first
# cast. One of each stays for good.
static var kept=[]

static func stock()->Array:
	if !kept.is_empty():return kept
	var pole=StandardMaterial3D.new()
	pole.emission_enabled=true
	kept.append([pole,ONE])
	var drift=StandardMaterial3D.new()
	drift.vertex_color_use_as_albedo=true
	kept.append([drift,BOTH])
	var bead=StandardMaterial3D.new()
	bead.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	bead.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	bead.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	kept.append([bead,ONE])
	kept.append([StandardMaterial3D.new(),ONE])
	# The ribbon between two priests who talk each other round (covenant.gd).
	var silk=StandardMaterial3D.new()
	silk.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	silk.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	silk.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	silk.cull_mode=BaseMaterial3D.CULL_DISABLED
	silk.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	silk.vertex_color_use_as_albedo=true
	kept.append([silk,ONE])
	# Story scenes: a paper lantern, its halo with and without a fixed size, wet
	# ground under a lamp and a two-sided stain.
	var paper=StandardMaterial3D.new()
	paper.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	kept.append([paper,ONE])
	for deep in [false,true]:
		var halo=StandardMaterial3D.new()
		halo.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		halo.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		halo.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
		halo.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
		halo.disable_fog=true
		if deep:halo.billboard_keep_scale=true
		else:halo.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
		kept.append([halo,ONE])
	# The haze round the light in the fog of mission 9 (oracle.gd).
	var haze=StandardMaterial3D.new()
	haze.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	haze.billboard_keep_scale=true
	haze.disable_fog=true
	kept.append([haze,ONE])
	for flat in [false,true]:
		var wet=StandardMaterial3D.new()
		wet.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		if flat:wet.cull_mode=BaseMaterial3D.CULL_DISABLED
		kept.append([wet,ONE])
	return kept

static func plate(layout:int)->Mesh:
	if plates.has(layout):return plates[layout]
	if layout==CARD:
		plates[layout]=QuadMesh.new()
		return plates[layout]
	var data=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3.ZERO,Vector3(.01,.0,.0),Vector3(.0,.01,.0)])
	data[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2])
	if layout&Mesh.ARRAY_FORMAT_NORMAL:data[Mesh.ARRAY_NORMAL]=PackedVector3Array([Vector3.BACK,Vector3.BACK,Vector3.BACK])
	if layout&Mesh.ARRAY_FORMAT_TANGENT:data[Mesh.ARRAY_TANGENT]=PackedFloat32Array([1.,0.,0.,1.,1.,0.,0.,1.,1.,0.,0.,1.])
	if layout&Mesh.ARRAY_FORMAT_COLOR:data[Mesh.ARRAY_COLOR]=PackedColorArray([Color.BLACK,Color.BLACK,Color.BLACK])
	if layout&Mesh.ARRAY_FORMAT_TEX_UV:data[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN])
	if layout&Mesh.ARRAY_FORMAT_TEX_UV2:data[Mesh.ARRAY_TEX_UV2]=PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN])
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	plates[layout]=mesh
	return mesh

# Without this, the first cast of some spells stalls while its pipelines are built.
const ON=true

static func fill(stack:Node3D):
	var words=OS.get_cmdline_user_args()
	if words.has("no_prewarm") or !(ON or words.has("prewarm")):return
	# The scripts and pictures of the spell looks load here, not on a cast.
	var more=[]
	for id in KIT.MINE:
		if !KIT.takes(id):continue
		for row in LOOKS:
			if row[0]==id:more.append(row.slice(1))
	var n=0
	for row in ROWS+more+stock().map(func(pair):return [pair[0],CARD,pair[1]]):
		var node:GeometryInstance3D
		if row[2]==ONE:
			node=MeshInstance3D.new()
			node.mesh=plate(row[1])
		else:
			var many=MultiMesh.new()
			many.transform_format=MultiMesh.TRANSFORM_3D
			many.use_colors=row[2]==BOTH
			many.use_custom_data=row[2]!=MANY
			many.mesh=plate(row[1])
			many.instance_count=1
			many.set_instance_transform(0,Transform3D.IDENTITY)
			node=MultiMeshInstance3D.new()
			node.multimesh=many
		var paint=row[0]
		if paint is Shader:
			paint=ShaderMaterial.new()
			paint.shader=row[0]
		node.material_override=paint
		node.custom_aabb=AABB(Vector3.ONE*-2.,Vector3.ONE*4.)
		stack.add_child(node)
		node.position=Vector3((n%9-4)*.2,-.4,-2.)
		node.scale=Vector3.ONE*.01
		n+=1
