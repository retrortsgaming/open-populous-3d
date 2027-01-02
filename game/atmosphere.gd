extends RefCounted

# One tiny repeatable field for microrelief, cloud erosion and capillary waves.
# The separate 48-slice field stores density and integrated self-shading.
# Share them between the title flyby, both modes and successive worlds.
static var currents:ImageTexture
static var atmosphere:ImageTexture3D
static var overcast:ImageTexture
static var grain_table:ImageTexture
# Share material maps across worlds. Rock RG stores two height scales,
# B is horizon occlusion and A carries iron and mineral distribution.
static var relief_maps:Dictionary={}
const MATERIALS=["escarpment","scree","riverpath","grassland","seabed","ocean"]

static func crown_light()->ImageTexture:
	if DisplayServer.get_name()=="headless":return null
	if !relief_maps.has("copse"):
		relief_maps["copse"]=ImageTexture.create_from_image(preload("res://detail_copse.res"))
	return relief_maps["copse"]

static func bind(mat:ShaderMaterial,sky:bool):
	if DisplayServer.get_name()=="headless":return
	if currents==null:
		var tile:Image=load("res://atmo_currents.res")
		currents=ImageTexture.create_from_image(tile)
	mat.set_shader_parameter("currents",currents)
	if !sky:
		for id in MATERIALS:
			if !relief_maps.has(id):
				var tile_data:Image=load("res://detail_"+id+".res")
				relief_maps[id]=ImageTexture.create_from_image(tile_data)
			mat.set_shader_parameter("map_"+id,relief_maps[id])
		if overcast==null:
			var cover:Image=load("res://atmo_overcast.res")
			overcast=ImageTexture.create_from_image(cover)
		mat.set_shader_parameter("overcast",overcast)
		if grain_table==null:
			var details:Image=load("res://atmo_grain.res")
			grain_table=ImageTexture.create_from_image(details)
		mat.set_shader_parameter("grain_table",grain_table)
		return
	if atmosphere==null:
		var stack:Image=load("res://atmo_weather.res")
		var n=stack.get_width()
		var count=stack.get_height()/n
		var layers:Array[Image]=[]
		for i in count:
			layers.append(stack.get_region(Rect2i(0,n*i,n,n)))
		atmosphere=ImageTexture3D.new()
		if atmosphere.create(stack.get_format(),n,n,count,false,layers)!=OK:
			push_error("Weather volume upload failed")
			atmosphere=null
			return
	mat.set_shader_parameter("cumulus",atmosphere)

# Only the reflected scene needs this cache. Gameplay uses the native
# full precision field and the existing navigation and occupancy data.
const LIMIT=12
var leaf:Image
var crowns:ImageTexture
var changed=false
var centres=PackedVector4Array()
var axes=PackedVector4Array()
var frames=PackedVector4Array()
var dyes=PackedVector3Array() # the sail of the third and fourth tribe, else zero
var ranges=PackedFloat32Array()
# The same hulls, once more under the surface.
var below=preload("res://underwater.gd").new()
var poses=[]
var shown=PackedFloat32Array()
var view:Basis
var span=Vector2.ONE
var visible_count=0
var sent=-1
func _init():
	if DisplayServer.get_name()=="headless":return
	leaf=Image.create_empty(512,256,false,Image.FORMAT_R8)
	crowns=ImageTexture.create_from_image(leaf)
	centres.resize(LIMIT)
	axes.resize(LIMIT)
	frames.resize(LIMIT)
	dyes.resize(LIMIT)
	ranges.resize(LIMIT)
	poses.resize(LIMIT)
	shown.resize(LIMIT)
const Sailcloth=preload("res://sailcloth.gd")
func plant(pt:Vector2,scale_value:float):
	if leaf==null:return
	var xy=Vector2i((pt*2).round())+Vector2i(256,128)
	if xy.x<1 or xy.y<1 or xy.x>510 or xy.y>254:return
	leaf.set_pixelv(xy,Color(clampf(.82*scale_value,0.,1.),0.,0.))
	changed=true
func hull(t:Transform3D,red:bool,eye:Vector3,reef=.0,opacity=1.,scenic=false,dye=Vector3.ZERO):
	if opacity<.005:return
	var delta=t.origin-eye
	var dist=delta.length_squared()
	var length=t.basis.x.length()
	if dist>1936. or length<.001:return
	# Cull the base plane rather than the sail. A reflected mast may
	# still be visible below a boat that has just left the upper edge.
	var rel=view*delta
	if rel.z>4.6 or absf(rel.x)>4.8-rel.z*span.x or absf(rel.y)>5.6-rel.z*span.y:return
	var index=visible_count
	if index==LIMIT:
		# Prefer a nearer hull when more than twelve occupy the frustum.
		var furthest=dist
		for i in LIMIT:
			if ranges[i]>furthest:
				index=i
				furthest=ranges[i]
		if index==LIMIT:return
	else:visible_count+=1
	var p=t.origin
	if scenic:p-=t.basis.y*.012
	var r=t.basis.x.normalized()*(t.basis.z.length()/length)
	var u=t.basis.y.normalized()*opacity
	centres.set(index,Vector4(p.x,p.y,p.z,length))
	axes.set(index,Vector4(r.x,r.y,r.z,t.basis.y.length()*(-1. if red else 1.)))
	frames.set(index,Vector4(u.x,u.y,u.z,reef))
	dyes.set(index,dye)
	ranges.set(index,dist)
	poses[index]=t
	shown[index]=opacity
func reflect_scene(g,extra=null):
	if leaf==null:return
	var sea=g.world.sea_mat
	if changed:
		changed=false
		crowns.update(leaf)
		sea.set_shader_parameter("crowns",crowns)
	visible_count=0
	var eye=g.cam.position
	if eye.length_squared()<8464.:
		view=g.cam.global_transform.basis.transposed()
		var dims=g.get_viewport().get_visible_rect().size
		var fov=tan(deg_to_rad(g.cam.fov)*.5)
		span=Vector2(dims.x/maxf(1.,dims.y),1.)*fov
		if extra!=null and extra.visible:hull(extra.global_transform,false,eye)
		if g.cinema and g.cinema.on_stage():
			for node in g.cinema.hulls():hull(node.global_transform,false,eye,Sailcloth.taken_in(node.get_child(0) if node.get_child_count()>0 else null))
		for boat in g.climate.boats:
			if boat.get("lost",false) or !boat.node.visible:continue
			var lens=boat.get("lens")
			var visibility=1.-clampf(lens.shown,.0,1.) if lens else 1.
			hull(boat.node.global_transform,boat.red,eye,.0,visibility,true)
		if g.fleet!=null:
			for c in g.fleet.items:
				if c.air:continue
				var frame=g.fleet.art.frames.get(c.id)
				if frame==null or !frame.node.visible or !frame.node.get_child_count():continue
				# The depth-writing cutaway does not change mesh transparency.
				var cut=g.sight.opacity(frame.sheet) if g.sight else frame.sheet.transparency
				hull(frame.node.get_child(0).global_transform,c.team==1,eye,smoothstep(.0,1.,c.reef),1.-cut,false,g.tribes.BANNER[c.team])
		if g.water!=null:
			for wreck in g.water.wrecks:
				if wreck.air or wreck.age>1.66:continue
				var body=g.water.by_id.get(wreck.id)
				if !is_instance_valid(body) or !body.visible:continue
				var scenic=wreck.island>=0
				var art=body if scenic else body.get_child(0)
				var fade=(1.-smoothstep(.1,1.66,wreck.age))*(1.-wreck.get("fade",.0))
				hull(art.global_transform,wreck.team==1,eye,wreck.get("reef",.0),fade,scenic,g.tribes.BANNER[wreck.team])
	if visible_count>0:
		sea.set_shader_parameter("hull_core",centres)
		sea.set_shader_parameter("hull_axis",axes)
		sea.set_shader_parameter("hull_frame",frames)
		sea.set_shader_parameter("hull_dye",dyes)
	if sent!=visible_count:
		sent=visible_count
		sea.set_shader_parameter("hull_count",sent)
	below.fleet(g,poses,shown,visible_count)
